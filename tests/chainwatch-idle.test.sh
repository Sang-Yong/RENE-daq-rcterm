#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  H1 (2026-12-27) : 재부팅 · 수집이 서 있는데 아무도 모르는 경우 -- chainwatch 의 host_rebooted · daq_idle
#
#  게이트(tmux 도 감시자도 없음 = '사람이 세운 것')는 PC 가 예기치 않게 재부팅되거나 tmux 가 닫혀도 같은 상태라
#  수집이 서 있는데 알림이 0 이었다. 이제 '일부러' 는 멈춤 파일(chainwatch.hold)로 가린다.
#
#  하드웨어 · 실제 heartbeat · 실제 crontab · 실제 메일 · 실제 알람 · 운영 state 를 건드리지 않는다.
#  가짜 notify(기록기) · 가짜 alarm · 빈 메일 큐 · 빈 crontab · 임시 state 를 mktemp 안에 만든다.
#  부팅 시각은 CHAINWATCH_BTIME 으로 준다.
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
CW=$DIR/scripts/chainwatch.sh
NT=$DIR/scripts/daq-notify.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }

#  ---- 가짜들 · 격리 -------------------------------------------------------
CALLS=$T/notify.calls; ACALLS=$T/alarm.calls
cat > "$T/notify.sh" <<'N'
#!/usr/bin/env bash
if [ -e /proc/self/fd/9 ]; then fd=fd9open; else fd=fd9closed; fi
printf '%s %s\n' "$fd" "$*" >> "$CALLS"
while [ $# -gt 0 ]; do case "$1" in --detail-file) cat "$2" > "$CALLS.detail" 2>/dev/null; shift 2 ;; *) shift ;; esac; done
exit "${FAKE_NOTIFY_RC:-0}"
N
printf '#!/bin/bash\necho "$*" >> "$ACALLS"\nexit 0\n' > "$T/alarm.sh"
chmod +x "$T/notify.sh" "$T/alarm.sh"
mkdir -p "$T/bin" "$T/raw" "$T/mq1" "$T/mq2" "$T/watchdog"
printf '#!/bin/bash\nexit 1\n' > "$T/bin/false"; chmod +x "$T/bin/false"
printf '#!/bin/bash\nexit 0\n' > "$T/bin/true";  chmod +x "$T/bin/true"
: > "$T/ps.txt"; : > "$T/df.txt"; : > "$T/crontab"
echo "/nonexistent/ops-repo-for-test" > "$T/ops-mark.other"
BOOT0=$(( $(date +%s) - 86400 ))
export CALLS ACALLS NOTIFY_LOG=$T/daq-notify.log WATCHDOG_DIR=$T/watchdog DAQ_OPS_MARK=$T/ops-mark.other \
       CHAINWATCH_LOCK=$T/.lock CHAINWATCH_TMUX=$T/bin/false CHAINWATCH_PGREP=$T/bin/false \
       CHAINWATCH_KILL=$T/bin/false CHAINWATCH_MOUNTPOINT=$T/bin/true CHAINWATCH_PS=$T/ps.txt \
       CHAINWATCH_DF_FILE=$T/df.txt CHAINWATCH_SUPLOG=$T/sup.log CHAINWATCH_PROC=$T/proc \
       CHAINWATCH_HOLD=$T/hold CHAINWATCH_ALARM=$T/alarm.sh CHAINWATCH_RAW_ROOTS=$T/raw \
       CHAINWATCH_MAILQ=$T/mq1 CHAINWATCH_MAILQ_DIRS=$T/mq2 CHAINWATCH_WATCHDOG_LIST=$T/none.list \
       CHAINWATCH_POSTRUN_PARAMS=$T/none.postrun WATCHDOG_CRONTAB_FILE=$T/crontab \
       MAILQ_AUTH_STATE=$T/authfail NETSYNC_STATE=$T/netsync.state DRILL_FLAG=$T/drill.active \
       CHAINWATCH_BTIME=$BOOT0
P=$T/params
printf 'mail_queue = %s/mq1\nchain_idle_alarm_min = 60\n' "$T" > "$P"
HB=$T/rcterm.hb; ST=$T/state; LOG=$T/cw.log
hb() {  # phase [나이(분)]
   { echo "time=$(date +%s)"; echo "pid=1"; echo "phase=${1:-ended}"; echo "run=4501"; echo "subrun=3"
     echo "state=Running"; echo "daqtime=9000"; echo "totev=100"; echo "ndaq=2"
     echo "daq0=FADCDAQ n=1000 sr=700.0 ar=712.0"; echo "daq1=SADCDAQ n=1000 sr=700.0 ar=711.5"; } > "$HB"
   [ -n "${2:-}" ] && touch -d "$2 minutes ago" "$HB"
   return 0
}
run() { : > "$CALLS"; "$CW" --params "$P" --gate "${GATEV:-off}" --heartbeat "$HB" --state "$ST" --log "$LOG" \
          --dbfile "$T/none.db" --notify "$T/notify.sh" "$@" >"$T/out" 2>&1; echo $? > "$T/rc"; }
nev() { grep -c " $1 " "$CALLS" 2>/dev/null || true; }
reset() { rm -f "$ST" "$LOG" "$CALLS" "$CALLS.detail" "$ACALLS" "$T/hold" "$HB" "$HB.sup" "$T/sup.log" "$T/drill.active"; }
seed() { printf 'last_boot=%s\n' "$BOOT0" > "$ST"; }        # 배포 뒤 첫 회차를 지난 상태
setst() { grep -v "^$1=" "$ST" > "$ST.n" 2>/dev/null; echo "$1=$2" >> "$ST.n"; mv "$ST.n" "$ST"; }

echo "[0] 가짜 notify 가 실제로 불리는지 먼저 확인 (재부팅 사건으로)"
reset; seed; hb running
CHAINWATCH_BTIME=$(( BOOT0 + 600 )) run
check "가짜 notify 기록 파일에 host_rebooted"  '[ "$(nev host_rebooted)" = 1 ]'
check "rc 0"                                 '[ "$(cat "$T/rc")" = 0 ]'
check "잠금 fd 9 를 물려주지 않는다"          '! grep -q fd9open "$CALLS"'

echo "[1] host_rebooted : 부팅 시각이 바뀌면 한 통, 다음 회차는 0"
check "상세에 복구 순서"                      'grep -Fq "저장소 IPv4 -> /scratch -> HV 망" "$CALLS.detail"'
check "상세에 heartbeat 마지막 런"            'grep -Fq "run=4501" "$CALLS.detail"'
check "상세에 hold · tmux · 감시자 · /scratch" 'grep -Fq "멈춤 파일" "$CALLS.detail" && grep -Fq "tmux 세션" "$CALLS.detail" && grep -Fq "감시자 rcsupervisor" "$CALLS.detail" && grep -Fq "마운트됨" "$CALLS.detail"'
check "state 의 last_boot 갱신"               'grep -q "^last_boot=$(( BOOT0 + 600 ))$" "$ST"'
CHAINWATCH_BTIME=$(( BOOT0 + 600 )) run
check "같은 부팅 다음 회차 : 0"              '[ "$(nev host_rebooted)" = 0 ]'
CHAINWATCH_BTIME=$(( BOOT0 + 601 )) run
check "±2 초 안의 흔들림은 같은 부팅"         '[ "$(nev host_rebooted)" = 0 ]'

echo "[2] state 에 last_boot 가 없던 첫 회차 (배포 직후) : 값만 심고 알리지 않는다"
reset; hb running; run
check "알림 0"                               '[ "$(nev host_rebooted)" = 0 ]'
check "last_boot 를 심었다"                  'grep -q "^last_boot=$BOOT0$" "$ST"'
check "로그에 처음 남긴다"                    'grep -Fq "부팅 시각을 처음 남긴다" "$LOG"'

echo "[3] --no-notify 는 표시만 : 재부팅 표시(last_boot)를 바꾸지 않아 다음 회차가 알린다"
reset; seed; hb running
CHAINWATCH_BTIME=$(( BOOT0 + 900 )) run --no-notify
check "알림 0"                               '[ "$(nev host_rebooted)" = 0 ]'
check "last_boot 그대로"                      'grep -q "^last_boot=$BOOT0$" "$ST"'
CHAINWATCH_BTIME=$(( BOOT0 + 900 )) run
check "다음 회차가 알림"                      '[ "$(nev host_rebooted)" = 1 ]'
reset; seed; hb running
FAKE_NOTIFY_RC=1 CHAINWATCH_BTIME=$(( BOOT0 + 900 )) run
check "알림 실패 : last_boot 그대로 (다음 회차가 다시)" 'grep -q "^last_boot=$BOOT0$" "$ST" && grep -Fq "표시를 남기지 않는다" "$LOG"'

echo "[4] daq_idle : gate off + hold 없음 + 61 분 -> 알림, 59 분 -> 없음"
reset; seed; hb ended 30; setst idle_since $(( $(date +%s) - 59*60 )); run
check "59 분 : 알림 없음"                     '[ "$(nev daq_idle)" = 0 ]'
setst idle_since $(( $(date +%s) - 61*60 )); run
check "61 분 : daq_idle 한 통"               '[ "$(nev daq_idle)" = 1 ]'
check "상세에 hold 안내 · daq-tmux"          'grep -Fq "touch $T/hold" "$CALLS.detail" && grep -Fq "scripts/daq-tmux.sh --start" "$CALLS.detail"'
check "사유에 마지막 run"                     'grep daq_idle "$CALLS" | grep -Fq "마지막 run 4501"'
check "rcmon 용 ★ 줄 (alerts.txt)"           'grep -Fq "★ 수집 서 있음" "$WATCHDOG_DIR/alerts.txt"'
run
check "이어지면 6 시간 안에는 다시 안 보냄"    '[ "$(nev daq_idle)" = 0 ]'
check "★ 줄은 매 회차"                        'grep -Fq "★ 수집 서 있음" "$WATCHDOG_DIR/alerts.txt"'
setst idle_alert $(( $(date +%s) - 7*3600 )); run
check "6 시간 지나면 다시"                    '[ "$(nev daq_idle)" = 1 ]'

echo "[5] idle_since 가 없으면 heartbeat mtime 을 쓴다 (재부팅 뒤 : 마지막으로 살아 있던 때)"
reset; seed; hb running 90; run
check "heartbeat 90 분 낡음 (running 이어도) -> daq_idle" '[ "$(nev daq_idle)" = 1 ]'
check "idle_since = heartbeat mtime"         '[ "$(sed -n s/^idle_since=//p "$ST")" = "$(stat -c %Y "$HB")" ]'
reset; seed; rm -f "$HB"; run
check "heartbeat 없음 -> 지금부터 잰다 (알림 0)"  '[ "$(nev daq_idle)" = 0 ] && grep -q "^idle_since=" "$ST"'

echo "[6] hold 가 있으면 알리지 않는다 (상태 줄만)"
reset; seed; hb ended 200; touch "$T/hold"; run
check "알림 0"                               '[ "$(nev daq_idle)" = 0 ]'
run --status
check "--status : 서 있음 · hold 있음"        'grep "수집 " "$T/out" | grep -Fq "hold 있음 -- 세워 둠"'

echo "[7] 수집이 다시 돌면 idle_since 를 지운다"
reset; seed; hb ended 200; run
check "알림 1"                               '[ "$(nev daq_idle)" = 1 ]'
hb running; run
check "idle_since 지움"                       '[ -z "$(sed -n s/^idle_since=//p "$ST")" ]'
check "로그에 해소"                           'grep -Fq "수집 재개 -- 서 있던 상태 해소" "$LOG"'
run --status
check "--status : 도는 중"                    'grep "수집 " "$T/out" | grep -Fq "도는 중"'
CHAINWATCH_PGREP=$T/bin/true run --status
check "감시자가 살아 있으면 도는 중"          'grep "수집 " "$T/out" | grep -Fq "도는 중"'

echo "[8] gate on + supervisor_down (FATAL) 과 겹치지 않는다"
reset; seed; hb ended 200
printf '2026-12-27 01:00:00 [SUP] rcsupervisor start\n2026-12-27 01:10:00 [SUP] FATAL too many consecutive failures\n' > "$T/sup.log"
GATEV=on CHAINWATCH_TMUX=$T/bin/true run
check "supervisor_down 은 나간다"              '[ "$(nev supervisor_down)" = 1 ]'
check "daq_idle 은 안 나간다"                  '[ "$(nev daq_idle)" = 0 ]'
GATEV=on CHAINWATCH_TMUX=$T/bin/true run --status
check "--status 에 supervisor_down 이 맡는다"  'grep "수집 " "$T/out" | grep -Fq "supervisor_down"'
#  gate on 이어도 사람이 세운(manual) 감시자 + hold 없음 -> 자동 재기동이 맡지만 60 분 넘으면 알린다
printf '2026-12-27 01:00:00 [SUP] rcsupervisor start\n2026-12-27 01:10:00 [SUP] stop requested\n2026-12-27 01:10:01 [SUP] rcsupervisor stop\n' > "$T/sup.log"
: > "$CALLS"; GATEV=on CHAINWATCH_TMUX=$T/bin/true run
check "manual 감시자 + 200 분 + hold 없음 -> daq_idle" '[ "$(nev daq_idle)" = 1 ]'
printf '2026-12-27 01:00:00 [SUP] rcsupervisor start\n2026-12-27 01:10:00 [SUP] max cycles reached\n2026-12-27 01:10:01 [SUP] rcsupervisor stop\n' > "$T/sup.log"
reset_sup() { rm -f "$ST"; seed; }
reset_sup; hb ended 200; printf '2026-12-27 01:00:00 [SUP] rcsupervisor start\n2026-12-27 01:10:00 [SUP] max cycles reached\n2026-12-27 01:10:01 [SUP] rcsupervisor stop\n' > "$T/sup.log"
run
check "시험 런(max cycles) 뒤에도 60 분 넘으면 알림 · 문구" 'grep daq_idle "$CALLS" | grep -Fq "시험 런으로 스스로 끝났다"'

echo "[9] 감시자 standby (rcterm.hb.sup 신선) 은 '돌지 않음' 으로 세지 않는다"
reset; seed; hb ended 200
printf 'time=%s\npid=1\nphase=standby\nstandby=hardware\nrun=4501\n' "$(date +%s)" > "$HB.sup"
run
check "알림 0"                               '[ "$(nev daq_idle)" = 0 ]'
check "idle_since 없음"                       '! grep -q "^idle_since=[0-9]" "$ST"'
printf 'time=%s\npid=1\nphase=standby\nstandby=hardware\nrun=4501\n' "$(( $(date +%s) - 7200 ))" > "$HB.sup"; run
check "standby 가 낡았으면 (2 시간) 돈다고 보지 않는다 -> 알림" '[ "$(nev daq_idle)" = 1 ]'

echo "[10] 드릴 중이면 보류"
reset; seed; hb ended 200
pst() { awk '{ sub(/.*\) /, ""); print $20 }' "/proc/$1/stat"; }
printf 'pid=%s\npstart=%s\n' "$$" "$(pst $$)" > "$T/drill.active"
run
check "알림 0 · 로그에 보류"                  '[ "$(nev daq_idle)" = 0 ] && grep -Fq "daq_idle 보류 (드릴 중)" "$LOG"'
rm -f "$T/drill.active"

echo "[11] --no-notify : 표시(idle_alert)를 남기지 않는다 · 실패해도 남기지 않는다"
reset; seed; hb ended 200; run --no-notify
check "알림 0 · idle_alert 없음"              '[ "$(nev daq_idle)" = 0 ] && [ -z "$(sed -n s/^idle_alert=//p "$ST")" ]'
run
check "다음 회차가 알림"                      '[ "$(nev daq_idle)" = 1 ]'
reset; seed; hb ended 200; FAKE_NOTIFY_RC=1 run
check "알림 실패 : idle_alert 없음"           '[ -z "$(sed -n s/^idle_alert=//p "$ST")" ]'

echo "[12] --dry-run 은 아무것도 안 바꾼다"
reset; seed; hb ended 200; cp "$ST" "$T/st.before"
CHAINWATCH_BTIME=$(( BOOT0 + 1200 )) run --dry-run
check "알림 0"                               '[ ! -s "$CALLS" ]'
check "H1 표시 그대로 (last_boot · idle_since · idle_alert)" '[ "$(grep -E "^(last_boot|idle_since|idle_alert)=" "$ST" | sort)" = "$(grep -E "^(last_boot|idle_since|idle_alert)=" "$T/st.before" | sort)" ]'

echo "[13] --status : 부팅 줄 · 아직 알리지 않은 재부팅 ★ · 읽기 전용"
reset; seed; hb ended 200; cp "$ST" "$T/st.before"
CHAINWATCH_BTIME=$(( BOOT0 + 1500 )) run --status
check "부팅 줄"                               'grep -Fq "부팅        : $(date -d @$(( BOOT0 + 1500 )) "+%F %T")" "$T/out"'
check "★ 아직 알리지 않은 재부팅"              'grep -Fq "★ 아직 알리지 않은 재부팅" "$T/out"'
check "★ 서 있음 · hold 없음"                  'grep "수집 " "$T/out" | grep -Fq "★ 서 있음" && grep "수집 " "$T/out" | grep -Fq "hold 없음"'
check "--status 는 state 를 바꾸지 않는다"     'cmp -s "$ST" "$T/st.before"'

echo "[14] daq-notify : host_rebooted · daq_idle 은 기본 알람 + 메일, 할 일 문단"
printf 'alarm_state = %s/daq-alarm.state\nmail_to = boss@example.org\n' "$T" > "$T/nt.params"
out=$("$NT" --params "$T/nt.params" host_rebooted --msg "재부팅 시험" --dry-run 2>&1)
check "host_rebooted : 알람"                   'printf "%s" "$out" | grep -q "\[DRY\] 알람 : host_rebooted"'
check "host_rebooted : 메일"                   'printf "%s" "$out" | grep -q "메일 -> .* : host_rebooted - 재부팅 시험"'
check "host_rebooted : 할 일에 NOTICE · daq-tmux" 'printf "%s" "$out" | grep -Fq "src/NOTICE_CODE_RUN.sh" && printf "%s" "$out" | grep -Fq "scripts/daq-tmux.sh --start"'
out=$("$NT" --params "$T/nt.params" daq_idle --msg "서 있음 시험" --dry-run 2>&1)
check "daq_idle : 알람 + 메일"                 'printf "%s" "$out" | grep -q "\[DRY\] 알람 : daq_idle" && printf "%s" "$out" | grep -q "메일 -> .* : daq_idle - 서 있음 시험"'
check "daq_idle : 할 일에 hold"                'printf "%s" "$out" | grep -Fq "touch /Data_ssd/LOG/chainwatch.hold"'
printf 'alarm_state = %s/daq-alarm.state\nmail_to = boss@example.org\nmail_to_expert = x@example.org\nmail_expert_events = host_rebooted daq_idle\non_daq_idle = mail\n' "$T" > "$T/nt2.params"
out=$("$NT" --params "$T/nt2.params" daq_idle --msg "목록" --dry-run 2>&1)
check "mail_expert_events 에 넣으면 both 수신 · on_daq_idle = mail 이면 알람 없음" 'printf "%s" "$out" | grep -q "메일 -> both : daq_idle" && ! printf "%s" "$out" | grep -q "\[DRY\] 알람 : daq_idle"'

echo "[15] cron 환경 (cd / · env -i)"
reset; seed; hb ended 200
( cd / && env -i PATH=/usr/bin:/bin HOME="$T" CALLS="$CALLS" ACALLS="$ACALLS" NOTIFY_LOG="$NOTIFY_LOG" WATCHDOG_DIR="$WATCHDOG_DIR" \
     DAQ_OPS_MARK="$DAQ_OPS_MARK" CHAINWATCH_LOCK="$CHAINWATCH_LOCK" CHAINWATCH_TMUX="$CHAINWATCH_TMUX" CHAINWATCH_PGREP="$CHAINWATCH_PGREP" \
     CHAINWATCH_KILL="$CHAINWATCH_KILL" CHAINWATCH_MOUNTPOINT="$CHAINWATCH_MOUNTPOINT" CHAINWATCH_PS="$CHAINWATCH_PS" CHAINWATCH_DF_FILE="$CHAINWATCH_DF_FILE" \
     CHAINWATCH_SUPLOG="$CHAINWATCH_SUPLOG" CHAINWATCH_PROC="$CHAINWATCH_PROC" CHAINWATCH_HOLD="$CHAINWATCH_HOLD" CHAINWATCH_ALARM="$CHAINWATCH_ALARM" \
     CHAINWATCH_RAW_ROOTS="$CHAINWATCH_RAW_ROOTS" CHAINWATCH_MAILQ="$CHAINWATCH_MAILQ" CHAINWATCH_MAILQ_DIRS="$CHAINWATCH_MAILQ_DIRS" \
     CHAINWATCH_WATCHDOG_LIST="$CHAINWATCH_WATCHDOG_LIST" CHAINWATCH_POSTRUN_PARAMS="$CHAINWATCH_POSTRUN_PARAMS" WATCHDOG_CRONTAB_FILE="$WATCHDOG_CRONTAB_FILE" \
     MAILQ_AUTH_STATE="$MAILQ_AUTH_STATE" NETSYNC_STATE="$NETSYNC_STATE" DRILL_FLAG="$DRILL_FLAG" CHAINWATCH_BTIME=$(( BOOT0 + 1800 )) \
     "$CW" --params "$P" --gate off --heartbeat "$HB" --state "$ST" --log "$LOG" --dbfile "$T/none.db" --notify "$T/notify.sh" > "$T/out" 2>&1 )
check "env -i : host_rebooted · daq_idle 둘 다"  '[ "$(nev host_rebooted)" = 1 ] && [ "$(nev daq_idle)" = 1 ]'

echo "[16] 운영 자리 무접촉"
check "/Data_ssd/LOG/chainwatch.log 에 시험 흔적 없음" '! grep -Fq "$T" /Data_ssd/LOG/chainwatch.log 2>/dev/null'
check "가짜 알람만 (진짜 알람 상태 파일에 흔적 없음)"   '! grep -Fq "$T" /Data/LOG/daq-alarm.state 2>/dev/null'

echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
