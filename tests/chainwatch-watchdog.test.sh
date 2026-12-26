#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  감시의 감시 (watchdog, 2026-12-27) 시험 -- scripts/watchdog-lib.sh · chainwatch.sh(check_watchdog ·
#  check_mail_stall · --status) · netsync.sh(chainwatch 자신) · daq-notify.sh(watchdog_stale) · rcmon.sh(★ 줄)
#
#  하드웨어 · 실제 heartbeat · 실제 crontab · 실제 메일 · 실제 알람 · 운영 로그를 전혀 건드리지 않는다.
#  가짜 notify / 가짜 alarm / 가짜 crontab(WATCHDOG_CRONTAB_FILE) / 임시 표식 폴더(WATCHDOG_DIR) 를 mktemp 안에 만든다.
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
CW=$DIR/scripts/chainwatch.sh
NS=$DIR/scripts/netsync.sh
NT=$DIR/scripts/daq-notify.sh
LIB=$DIR/scripts/watchdog-lib.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export WATCHDOG_DIR="$T/watchdog"   # ★ 운영 /Data_ssd/LOG/watchdog 에 닿지 않게
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }

#  운영 자리가 시험 전후로 그대로인지 (§11.231 의 사고)
PROD_WD_BEFORE=$( [ -e /Data_ssd/LOG/watchdog ] && ls -la --time-style=+%s /Data_ssd/LOG/watchdog 2>/dev/null | md5sum || echo none)
#  daq-notify.log · chainwatch.state 는 운영 cron 이 시험 중에도 쓰므로 크기·시각이 아니라 '이 시험의 흔적(임시 경로)이 없는가' 를 본다

#  ---- 가짜들 -------------------------------------------------------------
CALLS=$T/notify.calls; ACALLS=$T/alarm.calls
cat > "$T/notify.sh" <<'N'
#!/usr/bin/env bash
#  잠금 fd 9 를 물려받았는지 남긴다 (11.251 ② : 알람 자식이 잠금을 쥐면 다음 회차가 전부 빠진다)
if [ -e /proc/self/fd/9 ]; then fd=fd9open; else fd=fd9closed; fi
printf '%s %s\n' "$fd" "$*" >> "$CALLS"
while [ $# -gt 0 ]; do case "$1" in --detail-file) cat "$2" > "$CALLS.detail" 2>/dev/null; shift 2 ;; *) shift ;; esac; done
exit 0
N
cat > "$T/alarm.sh" <<'A'
#!/usr/bin/env bash
if [ -e /proc/self/fd/9 ]; then fd=fd9open; else fd=fd9closed; fi
printf '%s %s\n' "$fd" "$*" >> "$ACALLS"
exit 0
A
chmod +x "$T/notify.sh" "$T/alarm.sh"
export CALLS ACALLS NOTIFY_LOG=$T/daq-notify.log
mkdir -p "$T/bin" "$T/raw" "$T/mq1" "$T/mq2"
printf '#!/bin/bash\nexit 1\n' > "$T/bin/false"; chmod +x "$T/bin/false"
printf '#!/bin/bash\nexit 0\n' > "$T/bin/true";  chmod +x "$T/bin/true"
: > "$T/ps.txt"; : > "$T/df.txt"
CRON=$T/crontab
export CHAINWATCH_LOCK=$T/.lock CHAINWATCH_TMUX=$T/bin/false CHAINWATCH_PGREP=$T/bin/false \
       CHAINWATCH_KILL=$T/bin/false CHAINWATCH_MOUNTPOINT=$T/bin/true CHAINWATCH_PS=$T/ps.txt \
       CHAINWATCH_DF_FILE=$T/df.txt CHAINWATCH_SUPLOG=$T/sup.log CHAINWATCH_PROC=$T/proc \
       CHAINWATCH_HOLD=$T/hold CHAINWATCH_ALARM=$T/alarm.sh CHAINWATCH_RAW_ROOTS=$T/raw \
       CHAINWATCH_MAILQ_DIRS=$T/mq2 CHAINWATCH_WATCHDOG_LIST=$T/none.list \
       WATCHDOG_CRONTAB_FILE=$CRON MAILQ_AUTH_STATE=$T/authfail NETSYNC_STATE=$T/netsync.state \
       DRILL_FLAG=$T/drill.active
P=$T/params
cat > "$P" <<EOF2
mail_queue = $T/mq1    # 주석도 읽힌다
mail_stall_alarm_min = 120
chain_postrun_lag_max = 30
EOF2
HB=$T/rcterm.hb; ST=$T/state; LOG=$T/cw.log
hb() {  # phase run subrun
   { echo "time=$(date +%s)"; echo "pid=1"; echo "phase=${1:-ended}"; echo "run=${2:-4501}"; echo "subrun=${3:-3}"
     echo "state=Running"; echo "daqtime=9000"; echo "totev=100"; echo "ndaq=2"
     echo "daq0=FADCDAQ n=1000 sr=700.0 ar=712.0"; echo "daq1=SADCDAQ n=1000 sr=700.0 ar=711.5"; } > "$HB"
}
cron_all() {
   cat > "$CRON" <<C
# 주석 줄 : /mailq-send.sh 는 여기 있어도 세지 않는다
*/5 * * * * /x/scripts/chainwatch.sh >/dev/null 2>&1
*/5 * * * * /x/scripts/mailq-send.sh >/dev/null 2>&1
*/5 * * * * /x/scripts/netsync.sh >/dev/null 2>&1
*/10 * * * * /x/scripts/faultwatch.sh >/dev/null 2>&1
*/10 * * * * /x/scripts/minerwatch.sh >/dev/null 2>&1
7 * * * * /x/scripts/sheetlog-auto.sh >/dev/null 2>&1
37 * * * * /x/scripts/backup-sheetlog.sh >/dev/null 2>&1
47 * * * * /x/scripts/reactor-power-log.sh >/dev/null 2>&1
27 * * * * /x/tools/monitor/websummary.sh >/dev/null 2>&1
22 * * * * /Data_ssd/LOG/mpvwatch/mpvwatch.sh >/dev/null 2>&1
C
}
fresh_all() {   # 표의 stamp 전부를 지금으로
   mkdir -p "$WATCHDOG_DIR"
   for n in mailq-send netsync faultwatch minerwatch sheetlog-auto backup-sheetlog reactor-power-log websummary chainwatch; do touch "$WATCHDOG_DIR/$n.ok"; done
}
age() { touch -d "$2 minutes ago" "$WATCHDOG_DIR/$1.ok"; }    # 이름 분
run() { : > "$CALLS"; "$CW" --params "$P" --gate "${GATEV:-on}" --heartbeat "$HB" --state "$ST" --log "$LOG" \
          --dbfile "$T/none.db" --notify "$T/notify.sh" "$@" >"$T/out" 2>&1; echo $? > "$T/rc"; }
nwd() { grep -c ' watchdog_stale ' "$CALLS" 2>/dev/null || true; }
reset() { rm -rf "$WATCHDOG_DIR" "$ST" "$LOG" "$CALLS" "$CALLS.detail" "$ACALLS" "$T/mq1"/* "$T/mq2"/* "$T/authfail" "$T/raw"/* "$T/hold"; }

echo "[1] wd_stamp : 폴더를 만들고 표식을 남긴다, 못 써도 0"
( . "$LIB"; wd_stamp foo ); check "foo.ok 생김"               '[ -f "$WATCHDOG_DIR/foo.ok" ]'
( WATCHDOG_DIR=/proc/1/nope; . "$LIB"; wd_stamp foo; echo $? > "$T/rc1" ); check "쓸 수 없는 곳이어도 rc 0" '[ "$(cat "$T/rc1")" = 0 ]'
( . "$LIB"; wd_stamp ""; echo $? > "$T/rc1" ); check "빈 이름도 rc 0"            '[ "$(cat "$T/rc1")" = 0 ]'

echo "[2] 표식이 모두 싱싱하면 아무 일도 없다"
reset; cron_all; fresh_all; hb; run
check "rc 0"                       '[ "$(cat "$T/rc")" = 0 ]'
check "watchdog_stale 없음"        '[ "$(nwd)" = 0 ]'
check "알람 없음"                  '[ ! -s "$ACALLS" ]'
check "chainwatch.ok 남김"         '[ -f "$WATCHDOG_DIR/chainwatch.ok" ]'

echo "[3] 낡은 표식 하나 -> watchdog_stale 한 통 (이름 · 마지막 성공 · 로그)"
age mailq-send 45; run
check "watchdog_stale 1 통"        '[ "$(nwd)" = 1 ]'
check "사유에 mailq-send"          'grep " watchdog_stale " "$CALLS" | grep -q mailq-send'
check "상세에 허용 20분"           'grep -q "허용 20분" "$CALLS.detail"'
check "상세에 볼 로그"             'grep -q "/Data_ssd/LOG/mailq-send.log" "$CALLS.detail"'
check "알림 자식은 fd 9 를 닫고"   'grep " watchdog_stale " "$CALLS" | grep -q "^fd9closed"'
check "rcmon 용 alerts.txt 에 ★"   'grep -q "감시 멎음 : mailq-send" "$WATCHDOG_DIR/alerts.txt"'

echo "[4] 6 시간 안에는 같은 이름을 다시 알리지 않는다"
run
check "두 번째 회차 알림 없음"     '[ "$(nwd)" = 0 ]'
check "로그에 알림 생략"           'grep -Fq "알림 생략, 같은 이름 6 시간 안" "$LOG"'

echo "[5] 되살아나면 로그에 해소, 다시 낡으면 곧바로 알린다"
touch "$WATCHDOG_DIR/mailq-send.ok"; run
check "해소 로그"                  'grep -Fq "watchdog mailq-send 해소" "$LOG"'
check "알림 없음"                  '[ "$(nwd)" = 0 ]'
check "alerts.txt 비었다"          '[ ! -s "$WATCHDOG_DIR/alerts.txt" ]'
age mailq-send 45; run
check "다시 알림"                  '[ "$(nwd)" = 1 ]'

echo "[6] 한 회차에 여럿이 낡으면 한 통으로 묶는다"
reset; cron_all; fresh_all; age faultwatch 90; age websummary 600; hb; run
check "한 통"                      '[ "$(nwd)" = 1 ]'
check "faultwatch 와 websummary"   'grep " watchdog_stale " "$CALLS" | grep -q faultwatch && grep " watchdog_stale " "$CALLS" | grep -q websummary'
check "faultwatch 로그 경로"       'grep -q "/Data_ssd/LOG/faultwatch/faultwatch.log" "$CALLS.detail"'
check "싱싱한 것은 안 실린다"      '! grep -q "^minerwatch" "$CALLS.detail"'

echo "[7] crontab 에 없는 것은 판정하지 않는다 (일부러 뺀 것)"
reset; cron_all; sed -i '/faultwatch/d' "$CRON"; fresh_all; age faultwatch 600; hb; run
check "알림 없음"                  '[ "$(nwd)" = 0 ]'
run --status
check "--status 에 crontab 에 없음" 'grep faultwatch "$T/out" | grep -Fq "crontab 에 없음"'

echo "[8] 표식이 처음부터 없으면 처음 본 시각부터 잰다 (배포 뒤 유예)"
reset; cron_all; fresh_all; rm -f "$WATCHDOG_DIR/minerwatch.ok"; hb; run
check "첫 회차 알림 없음"          '[ "$(nwd)" = 0 ]'
check ".seen 남김"                 '[ -s "$WATCHDOG_DIR/.seen.minerwatch" ]'
echo $(( $(date +%s) - 41*60 )) > "$WATCHDOG_DIR/.seen.minerwatch"; run
check "허용 넘으면 알림"           'grep " watchdog_stale " "$CALLS" | grep -q minerwatch'
check "기록 없음이라 적는다"       'grep -Fq "기록 없음" "$CALLS.detail"'

echo "[9] 게이트가 꺼져도 · 멈춤 파일이 있어도 본다"
reset; cron_all; fresh_all; age netsync 30; touch "$T/hold"; hb; GATEV=off run
check "gate off · hold 에서도 알림" 'grep " watchdog_stale " "$CALLS" | grep -q netsync'

echo "[10] 표 파일 : mtime:<경로> 방식 · crontab 문자열 열 · 주석"
reset; cron_all; fresh_all; echo "x" > "$T/ext.log"; touch -d '3 hours ago' "$T/ext.log"
cat > "$T/my.list" <<L
# 주석
extwatch   mtime:$T/ext.log   60   /mpvwatch.sh
mailq-send stamp              20
L
hb; CHAINWATCH_WATCHDOG_LIST=$T/my.list run
check "extwatch 낡음 알림"         'grep " watchdog_stale " "$CALLS" | grep -q extwatch'
check "표에 없는 faultwatch 는 안 본다" '! grep -q "^faultwatch" "$CALLS.detail"'
check "표 경로가 상세에"           'grep -q "$T/my.list" "$CALLS.detail"'

echo "[11] postrun 뒤처짐 : 수집 중 서브런 - PRD > 30 이 연속 2 회"
reset; cron_all; fresh_all; mkdir -p "$T/raw/004501/PRD"
for i in $(seq 1 10); do : > "$T/raw/004501/PRD/PRD_004501.$i.root"; done
hb running 4501 100; run
check "1 회차 알림 없음"           '[ "$(nwd)" = 0 ]'
check "1/2 기록"                   'grep -Fq "postrun_lag 이상 1/2" "$LOG"'
run
check "2 회차 알림"                'grep " watchdog_stale " "$CALLS" | grep -q postrun_lag'
check "사유에 서브런 100 대 PRD 10" 'grep -Fq "서브런 100 대 PRD 10 개 = 90" "$CALLS.detail"'
for i in $(seq 11 95); do : > "$T/raw/004501/PRD/PRD_004501.$i.root"; done
run
check "따라잡으면 해소"            'grep -Fq "watchdog postrun_lag 해소" "$LOG"'
hb ended 4501 100; run
check "수집 중이 아니면 판정 안 함" '[ "$(nwd)" = 0 ]'

echo "[12] 메일 큐가 막히면 소리 알람 한 번 (스스로 끄지 않는다)"
reset; cron_all; fresh_all; hb
printf 'subject: a\nto: routine\nbody:\nx\n' > "$T/mq1/a.mail"; touch -d '3 hours ago' "$T/mq1/a.mail"
printf 'subject: b\nto: routine\nbody:\nx\n' > "$T/mq2/b.mail"
run
check "알람 --raise 1 번"          '[ "$(grep -c -- "--raise" "$ACALLS" 2>/dev/null)" = 1 ]'
check "사유에 큐 2 통"             'grep -Fq "메일 큐 2 통" "$ACALLS"'
check "알람 자식은 fd 9 를 닫고"   'grep -q "^fd9closed" "$ACALLS"'
check "alerts.txt 에 메일 막힘"    'grep -Fq "메일 막힘" "$WATCHDOG_DIR/alerts.txt"'
run
check "두 번째 회차는 다시 안 울림" '[ "$(grep -c -- "--raise" "$ACALLS")" = 1 ]'
rm -f "$T/mq1/a.mail"; run
check "비면 로그에 해소"           'grep -Fq "메일 막힘 해소" "$LOG"'
check "--silence 를 부르지 않는다" '! grep -q -- "--silence" "$ACALLS"'
check "새로 쌓인 한 통(최근)은 막힘 아님" '[ "$(grep -c -- "--raise" "$ACALLS")" = 1 ]'

echo "[13] 인증 실패 상태가 오래되면 큐가 비어도 알람"
reset; cron_all; fresh_all; hb
printf 'first=%s\nlast=%s\ncount=9\nalarmed=0\nreply=535 5.7.8 no\n' $(( $(date +%s) - 3*3600 )) "$(date +%s)" > "$T/authfail"
run
check "알람 --raise"               'grep -q -- "--raise" "$ACALLS"'
check "사유에 인증 실패"           'grep -Fq "메일 인증 실패" "$ACALLS"'

echo "[14] /scratch(NFS) 밑 큐는 마운트돼 있을 때만 본다"
reset; cron_all; fresh_all; hb; mkdir -p "$T/nfs/MAILQ"
printf 'subject: a\nto: routine\nbody:\nx\n' > "$T/nfs/MAILQ/a.mail"; touch -d '3 hours ago' "$T/nfs/MAILQ/a.mail"
printf 'chain_nfs_root = %s/nfs\n' "$T" >> "$P"
CHAINWATCH_MAILQ_DIRS=$T/nfs/MAILQ CHAINWATCH_MOUNTPOINT=$T/bin/false run
check "마운트 안 됐으면 안 본다"   '[ ! -s "$ACALLS" ]'
CHAINWATCH_MAILQ_DIRS=$T/nfs/MAILQ run
check "마운트됐으면 본다"          'grep -q -- "--raise" "$ACALLS"'
sed -i '/chain_nfs_root/d' "$P"

echo "[15] --status : 표와 메일 큐 줄, 그리고 아무것도 안 바꾼다"
reset; cron_all; fresh_all; age sheetlog-auto 200; rm -f "$WATCHDOG_DIR/backup-sheetlog.ok"; hb
printf 'subject: a\nto: routine\nbody:\nx\n' > "$T/mq1/a.mail"; touch -d '3 hours ago' "$T/mq1/a.mail"
before=$(ls -la --time-style=+%s "$WATCHDOG_DIR" | md5sum)
run --status
check "rc 0"                       '[ "$(cat "$T/rc")" = 0 ]'
check "표 머리"                    'grep -Fq "감시의 감시 :" "$T/out"'
check "sheetlog-auto 낡음 ★"       'grep sheetlog-auto "$T/out" | grep -Fq "★ 낡음"'
check "backup-sheetlog 표식 없음"  'grep backup-sheetlog "$T/out" | grep -Fq "표식 없음"'
check "chainwatch(netsync) 줄"     'grep -Fq "chainwatch(netsync)" "$T/out"'
check "메일 큐 줄 ★"               'grep "메일 큐     :" "$T/out" | grep -Fq "★"'
check "알림·알람 없음"             '[ "$(nwd)" = 0 ] && [ ! -s "$ACALLS" ]'
check "표식 폴더 그대로 (.seen 안 만듦)" '[ "$before" = "$(ls -la --time-style=+%s "$WATCHDOG_DIR" | md5sum)" ]'
check "상태 파일 안 만듦"          '[ ! -e "$ST" ]'

echo "[16] --dry-run : 알림·알람·alerts.txt·표식 없음"
reset; cron_all; fresh_all; rm -f "$WATCHDOG_DIR/chainwatch.ok"; age faultwatch 90; hb
printf 'subject: a\nto: routine\nbody:\nx\n' > "$T/mq1/a.mail"; touch -d '3 hours ago' "$T/mq1/a.mail"
run --dry-run
check "알림 없음"                  '[ "$(nwd)" = 0 ]'
check "알람 없음"                  '[ ! -s "$ACALLS" ]'
check "[DRY] 를 찍는다"            'grep -Fq "[DRY] $T/notify.sh watchdog_stale" "$T/out"'
check "alerts.txt 안 씀"           '[ ! -e "$WATCHDOG_DIR/alerts.txt" ]'
check "chainwatch.ok 안 남김"      '[ ! -e "$WATCHDOG_DIR/chainwatch.ok" ]'

echo "[17] 잠금에 막힌 회차는 성공 표식을 남기지 않는다"
reset; cron_all; hb
( exec 8>"$T/.lock"; flock -n 8; "$CW" --params "$P" --gate on --heartbeat "$HB" --state "$ST" --log "$LOG" --dbfile "$T/none.db" --notify "$T/notify.sh" >/dev/null 2>&1 )
check "chainwatch.ok 없음"         '[ ! -e "$WATCHDOG_DIR/chainwatch.ok" ]'

echo "[18] watchdog-lib 이 없어도 chainwatch 는 죽지 않는다"
mkdir -p "$T/repo/scripts"; cp "$CW" "$T/repo/scripts/"
"$T/repo/scripts/chainwatch.sh" --params "$P" --gate on --heartbeat "$HB" --state "$T/st2" --log "$T/log2" --dbfile "$T/none.db" --notify "$T/notify.sh" >/dev/null 2>&1
check "회차 rc 0"                  '[ $? = 0 ]'
"$T/repo/scripts/chainwatch.sh" --params "$P" --status >/dev/null 2>&1
check "--status rc 0"              '[ $? = 0 ]'

echo "[19] netsync 가 chainwatch 자신을 본다"
mkdir -p "$T/ns"; printf '#!/bin/bash\nexit 0\n' > "$T/ns/probe"; chmod +x "$T/ns/probe"
for c in mailq sheet back reactor web ledger; do printf '#!/bin/bash\nexit 0\n' > "$T/ns/$c"; chmod +x "$T/ns/$c"; done
ns() { : > "$CALLS"; NETSYNC_PROBE=$T/ns/probe NETSYNC_STATE=$T/ns/state NETSYNC_LOG=$T/ns/log NETSYNC_LOCK=$T/ns/.lock \
       NETSYNC_PARAMS=/nonexistent NETSYNC_NOTIFY=$T/notify.sh NETSYNC_MAILQ_CMD=$T/ns/mailq NETSYNC_SHEETLOG_CMD=$T/ns/sheet \
       NETSYNC_BACKUPSHEET_CMD=$T/ns/back NETSYNC_REACTOR_CMD=$T/ns/reactor NETSYNC_WEBSUMMARY_CMD=$T/ns/web \
       NETSYNC_LEDGER_CMD=$T/ns/ledger NETSYNC_QUEUES=$T/mq1 NETSYNC_BG=0 NETSYNC_KHU_EVERY=999999 "$NS" "$@" >"$T/ns/out" 2>&1; echo $? > "$T/ns/rc"; }
reset; cron_all; mkdir -p "$WATCHDOG_DIR"; age chainwatch 30 2>/dev/null || { touch "$WATCHDOG_DIR/chainwatch.ok"; age chainwatch 30; }
ns
check "rc 0"                       '[ "$(cat "$T/ns/rc")" = 0 ]'
check "watchdog_stale chainwatch"  'grep " watchdog_stale " "$CALLS" | grep -q "chainwatch 가"'
check "알림 자식은 fd 9 를 닫고"   'grep " watchdog_stale " "$CALLS" | grep -q "^fd9closed"'
check "상세에 chainwatch 잠금"     'grep -q "/Data_ssd/LOG/.chainwatch.lock" "$CALLS.detail"'
check "netsync.ok 남김"            '[ -f "$WATCHDOG_DIR/netsync.ok" ]'
ns
check "6 시간 안에는 다시 안 보냄" '[ "$(nwd)" = 0 ]'
touch "$WATCHDOG_DIR/chainwatch.ok"; ns
check "되살아나면 해소 로그"       'grep -Fq "watchdog chainwatch 해소" "$T/ns/log"'
age chainwatch 30; sed -i '/chainwatch/d' "$CRON"; rm -f "$WATCHDOG_DIR/.alert.chainwatch"; ns
check "crontab 에 없으면 안 본다"  '[ "$(nwd)" = 0 ]'
cron_all; rm -f "$WATCHDOG_DIR/netsync.ok"; ns --dry-run
check "--dry-run 은 알림·표식 없음" '[ "$(nwd)" = 0 ] && [ ! -e "$WATCHDOG_DIR/netsync.ok" ]'
ns --status
check "--status 에 chainwatch 줄"  'grep -Fq "chainwatch 성공 표식" "$T/ns/out"'

echo "[20] daq-notify : watchdog_stale 은 알람 + 책임자 메일, 본문에 할 일"
P2=$T/notify2.params
cat > "$P2" <<E
heartbeat = $T/none.hb
alarm_state = $T/daq-alarm.state
mail_to = boss@example.org
mail_to_expert = a@example.org
mail_expert_events = restart chain_down
E
out=$(NOTIFY_MAILQ=$T/nq NOTIFY_ALARM=$T/alarm.sh NOTIFY_MAILER=$T/bin/true "$NT" --params "$P2" watchdog_stale --msg "감시의 감시 : faultwatch" --detail-file "$CALLS.detail" --dry-run 2>&1)
check "[DRY] 알람"                 'printf "%s" "$out" | grep -Fq "[DRY] 알람 : watchdog_stale"'
check "메일 -> routine (책임자)"   'printf "%s" "$out" | grep -Fq "[DRY] 메일 -> routine"'
check "본문에 fuser -v"            'printf "%s" "$out" | grep -Fq "fuser -v"'
check "본문에 감시의 감시 머리"    'printf "%s" "$out" | grep -Fq "감시의 감시 (낡은 성공 표식)"'
printf 'on_watchdog_stale = mail\n' >> "$P2"
out=$(NOTIFY_MAILQ=$T/nq NOTIFY_ALARM=$T/alarm.sh NOTIFY_MAILER=$T/bin/true "$NT" --params "$P2" watchdog_stale --msg x --dry-run 2>&1)
check "on_watchdog_stale = mail 이면 알람 없음" '! printf "%s" "$out" | grep -Fq "[DRY] 알람"'

echo "[21] rcmon : alerts.txt 의 ★ 줄과 낡은 chainwatch 표식"
mkdir -p "$WATCHDOG_DIR"; printf '★ 감시 멎음 : faultwatch : 시험\n' > "$WATCHDOG_DIR/alerts.txt"; touch "$WATCHDOG_DIR/chainwatch.ok"; hb running
out=$(RCMON_ALARM_STATE=$T/none timeout 3 bash "$DIR/scripts/rcmon.sh" "$HB" 1 2>/dev/null | head -c 20000)
check "alerts.txt 줄이 화면에"     'printf "%s" "$out" | grep -Fq "감시 멎음 : faultwatch"'
touch -d '30 minutes ago' "$WATCHDOG_DIR/chainwatch.ok"
out=$(RCMON_ALARM_STATE=$T/none timeout 3 bash "$DIR/scripts/rcmon.sh" "$HB" 1 2>/dev/null | head -c 20000)
check "chainwatch 멎음이 화면에"   'printf "%s" "$out" | grep -Fq "chainwatch 가"'

echo "[22] cron 환경 (cd / · env -i)"
reset; cron_all; fresh_all; age reactor-power-log 200; hb
( cd / && env -i PATH=/usr/bin:/bin HOME="$T" WATCHDOG_DIR=$WATCHDOG_DIR WATCHDOG_CRONTAB_FILE=$CRON CALLS=$CALLS ACALLS=$ACALLS \
     CHAINWATCH_LOCK=$T/.lock CHAINWATCH_TMUX=$T/bin/false CHAINWATCH_PGREP=$T/bin/false CHAINWATCH_KILL=$T/bin/false \
     CHAINWATCH_MOUNTPOINT=$T/bin/true CHAINWATCH_PS=$T/ps.txt CHAINWATCH_DF_FILE=$T/df.txt CHAINWATCH_SUPLOG=$T/sup.log \
     CHAINWATCH_HOLD=$T/hold CHAINWATCH_ALARM=$T/alarm.sh CHAINWATCH_RAW_ROOTS=$T/raw CHAINWATCH_MAILQ_DIRS=$T/mq2 \
     CHAINWATCH_WATCHDOG_LIST=$T/none.list MAILQ_AUTH_STATE=$T/authfail NETSYNC_STATE=$T/netsync.state DRILL_FLAG=$T/drill.active \
     NOTIFY_LOG=$T/daq-notify.log \
     "$CW" --params "$P" --gate on --heartbeat "$HB" --state "$ST" --log "$LOG" --dbfile "$T/none.db" --notify "$T/notify.sh" >/dev/null 2>&1 )
check "env -i 에서도 알림"         'grep " watchdog_stale " "$CALLS" | grep -q reactor-power-log'

echo "[23] 운영 자리 무접촉"
check "/Data_ssd/LOG/watchdog 그대로" '[ "$PROD_WD_BEFORE" = "$( [ -e /Data_ssd/LOG/watchdog ] && ls -la --time-style=+%s /Data_ssd/LOG/watchdog 2>/dev/null | md5sum || echo none)" ]'
check "/Data/LOG/daq-notify.log 에 시험 흔적 없음" '! grep -qF "$T" /Data/LOG/daq-notify.log 2>/dev/null'
check "/Data_ssd/LOG/chainwatch.log 에 시험 흔적 없음" '! grep -qF "$T" /Data_ssd/LOG/chainwatch.log 2>/dev/null'
check "/Data/LOG/daq-alarm.state 에 시험 사유 없음" '! grep -qF "mail_stall" /Data/LOG/daq-alarm.state 2>/dev/null'

echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
