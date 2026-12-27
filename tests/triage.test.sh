#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  scripts/triage.sh (1 차 진단) 와 daq-notify.sh 의 연결 시험.
#  ★ 실제 Claude · 메일 · 알람은 하나도 부르지 않는다 : Claude 는 가짜 CLI(인자 · cwd · stdin 크기를 기록),
#    메일은 가짜 발송기, 알람은 가짜. 운영 로그(/Data/LOG/daq-notify.log) · 큐(/Data_ssd/LOG/MAILQ) ·
#    산출 폴더(/Data_ssd/LOG/triage)에 닿지 않는다 -- 전부 mktemp 아래로 갈아끼운다.
#    첫 실행에서 가짜가 불렸는지 기록으로 확인한 뒤 나머지를 본다 (CLAUDE.md 8, 2026-12-27 규칙).
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
TR=$DIR/scripts/triage.sh
NT=$DIR/scripts/daq-notify.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }

export DAQ_OPS_MARK="$T/ops-mark.none"          # 운영 표식 판정이 결과를 가르지 않게 (없는 파일 = 예전 동작)
export WATCHDOG_DIR="$T/watchdog"
export DRILL_FLAG="$T/drill.active"
export NETSYNC_STATE="$T/netsync.state"

# ---- 가짜들 -----------------------------------------------------------
mkdir -p "$T/bin" "$T/status" "$T/log" "$T/raw" "$T/usbrec" "$T/fl"
#  가짜 Claude : 인자 한 줄 · cwd · stdin 바이트 · 환경의 CLAUDECODE 를 기록. FAKE_CLAUDE_MODE 로 실패 모양을 고른다
cat > "$T/bin/claude" <<'SH'
#!/bin/bash
n=$(wc -c)
{ printf 'ARGS'; for a in "$@"; do printf ' [%s]' "$a"; done; echo; echo "CWD $PWD"; echo "STDIN $n"; echo "CC ${CLAUDECODE:-unset}"; } >> "$CLAUDE_CALLS"
case "${FAKE_CLAUDE_MODE:-ok}" in
   ok)      printf '{"type":"result","is_error":false,"subtype":"success","result":"한 줄 결론 : PMT 33 케이블 접촉이 가장 유력합니다\\n\\n가장 유력한 원인과 근거\\n- 접촉 (추정)","total_cost_usd":0.123,"duration_ms":4567,"usage":{"input_tokens":3,"output_tokens":400,"cache_creation_input_tokens":12000,"cache_read_input_tokens":0},"modelUsage":{"fake-model":{}}}\n' ;;
   sleep)   sleep 30 ;;
   fail)    echo "boom" >&2; exit 3 ;;
   empty)   exit 0 ;;
   iserror) printf '{"type":"result","is_error":true,"result":"Not logged in · Please run /login","total_cost_usd":0,"usage":{}}\n'; exit 1 ;;
esac
SH
chmod +x "$T/bin/claude"
cat > "$T/fake_mail.py" <<'PY'
import os, sys
a = sys.argv[1:]
body = a[a.index("--body-file") + 1] if "--body-file" in a else ""
with open(os.environ["MAIL_CALLS"], "a") as f:
    f.write("CALL " + " | ".join(a) + "\n")
    if body:
        f.write("BODY " + open(body).read().replace("\n", "\\n") + "\n")
sys.exit(int(os.environ.get("FAKE_MAIL_RC", "0")))
PY
#  가짜 상태 스크립트 : 주소와 비밀 줄을 일부러 섞어 거르기를 본다
for s in chainwatch dqwatch faultwatch mailq-send; do
   printf '#!/bin/bash\necho "%s 상태 : 정상"\necho "수신 boss@example.org 와 a.b-c@lab.example.ac.kr"\necho "smtp_pass = hunter2secret"\necho "Password: x"\necho "api_key=AAAA"\n' "$s" > "$T/status/$s.sh"
   chmod +x "$T/status/$s.sh"
done
#  heartbeat (실물 형식) · DAQ 로그 (실물 줄)
cat > "$T/log/rcterm.hb" <<'HB'
time=1798373947
pid=2003999
phase=running
run=4502
subrun=581
state=Running
daqtime=34901.9
totev=1668492
ndaq=2
daq0=FADCDAQ n=834252 sr=20.8346 ar=23.9028
daq1=SADCDAQ n=834240 sr=22.7715 ar=23.9028
HB
{ for i in 0 1 2 3 4 5 6 7; do echo "DRAM($i) is aligned, delay = 4, bitslip = 0"; done; echo "trigger started"; } > "$T/log/TCB_004502.log"
echo "2026-12-27 21:25:47 [STAT]   48 events triggered [  843548 |   843500 /  21.8( 23.9) Hz / 35303.6 s]" > "$T/log/FADCDAQ_004502.log"
cp "$T/log/FADCDAQ_004502.log" "$T/log/SADCDAQ_004502.log"
echo "2026-12-27 [SUP] health OK run=4502 contact me at x@y.org" > "$T/log/rcsupervisor.log"
echo "rcterm ok" > "$T/log/rcterm.log"
echo "2026-12-27 18:00:06 mail rc=0 보냄 : [RENE DAQ] dq_alarm  ->  sfc@gmail.com, q@w.kr" > "$T/log/daq-notify.log"
echo "2026-12-07 00:06 | 문턱 변경" > "$T/log/thr.log"
#  dqwatch 상세 (실물 꼴)
cat > "$T/detail.txt" <<'D'
자료 품질 이상 : SADC ch13 (PMT 33, 판 7)
SADC ch13 (PMT 33, 판 7)      SADC 비트 꺼짐 & S_ADC>50 몫 [s_off50]     0.04802     0.4161     x7.4
  열쇠 : S:P33:s_off50
D
printf '#!/bin/bash\necho "[Sat Dec 27 18:00:00 2026] usb 2-4: new SuperSpeed USB device"\n' > "$T/bin/dmesg_full"
printf '#!/bin/bash\n:\n' > "$T/bin/dmesg_recent"
chmod +x "$T/bin/dmesg_full" "$T/bin/dmesg_recent"

export TRIAGE_DIR="$T/triage" TRIAGE_CLAUDE="$T/bin/claude" TRIAGE_MAILER="$T/fake_mail.py" TRIAGE_MAILQ="$T/MAILQ" \
       TRIAGE_HB="$T/log/rcterm.hb" TRIAGE_SUPLOG="$T/log/rcsupervisor.log" TRIAGE_RCLOG="$T/log/rcterm.log" \
       TRIAGE_DAQLOG="$T/log" TRIAGE_RAWLOG="$T/raw/RAW_log" TRIAGE_USBREC_DIR="$T/usbrec" TRIAGE_NOTIFY_LOG="$T/log/daq-notify.log" \
       TRIAGE_THRLOG="$T/log/thr.log" TRIAGE_STATUS_DIR="$T/status" TRIAGE_DMESG_CMD="$T/bin/dmesg_full" \
       TRIAGE_DMESG_RECENT_CMD="$T/bin/dmesg_recent" TRIAGE_DB="$T/none.db" FIELDLOG_FILE="$T/fl/fieldlog.tsv" \
       TRIAGE_STORAGE_IP=127.0.0.1 TRIAGE_SCRATCH=/ \
       CLAUDE_CALLS="$T/claude.calls" MAIL_CALLS="$T/mail.calls"
P=$T/notify.params
cat > "$P" <<EOF
mail_to = boss@example.org
triage_timeout = 20
EOF
ncl()   { [ -r "$T/claude.calls" ] && grep -c '^ARGS' "$T/claude.calls" || echo 0; }
nml()   { [ -r "$T/mail.calls" ] && grep -c '^CALL' "$T/mail.calls" || echo 0; }
lastout(){ ls -1dt "$T/triage"/2*_* 2>/dev/null | head -1; }
reset() { rm -rf "$T/triage" "$T/claude.calls" "$T/mail.calls" "$T/MAILQ" "$T/drill.active"; }
run_tr(){ "$TR" --params "$P" --event "${EVN:-dq_alarm}" --run "${RUNN:-4502}" --msg "자료 품질 이상 : SADC ch13 (PMT 33, 판 7)" "$@" >/dev/null 2>&1; }

echo "[0] 첫 실행 : 가짜 Claude 와 가짜 메일기가 불렸는가 (안 불렸으면 나머지는 뜻이 없다)"
reset; run_tr --detail-file "$T/detail.txt"
check "가짜 Claude 1 회"     '[ "$(ncl)" = 1 ]'
check "가짜 메일기 1 회"     '[ "$(nml)" = 1 ]'
[ "$(ncl)" = 1 ] && [ "$(nml)" = 1 ] || { echo "가짜가 안 불렸다 -- 중단"; exit 1; }
O=$(lastout)

echo "[1] 정상 경로 : 산출 · Claude 인자 · 메일"
check "산출 폴더가 triage_dir 아래"     '[ -n "$O" ] && [ "${O#$T/triage/}" != "$O" ]'
for f in evidence.txt rules.txt claude.txt mail.txt meta detail.in; do check "산출 $f" "[ -s \"$O/$f\" ]"; done
check "Claude 를 --safe-mode 로"        'grep -q "\[--safe-mode\]" "$T/claude.calls"'
check "도구 없음 (--tools \"\")"         'grep -q "\[--tools\] \[\]" "$T/claude.calls"'
check "세션 저장 없음"                  'grep -q "\[--no-session-persistence\]" "$T/claude.calls"'
check "json 출력 · 비용 상한"            'grep -q "\[--output-format\] \[json\]" "$T/claude.calls" && grep -q "\[--max-budget-usd\] \[1.00\]" "$T/claude.calls"'
check "cwd 가 산출 폴더 (저장소 밖)"      'grep -q "^CWD $O$" "$T/claude.calls"'
check "부모 세션 환경변수를 넘기지 않음"  'grep -q "^CC unset$" "$T/claude.calls"'
check "stdin 에 증거가 실림 (5 kB 넘음)"  '[ "$(sed -n "s/^STDIN //p" "$T/claude.calls" | head -1)" -gt 5000 ]'
check "claude.txt = Claude 결과"         'grep -q "한 줄 결론 : PMT 33 케이블 접촉" "$O/claude.txt"'
check "meta 에 비용 · 토큰"              'grep -q "^cost_usd=0.123" "$O/meta" && grep -q "^cache_creation_tokens=12000" "$O/meta"'
check "메일 수신 routine"                'grep -q "^CALL .*--to | routine" "$T/mail.calls"'
check "제목 = 1 차 진단 : 사건 run R — 결론" 'grep -q "1 차 진단 : dq_alarm run 4502 — PMT 33 케이블 접촉이 가장 유력합니다" "$T/mail.calls"'
check "본문 : 자동 작성 · 참고로만"       'grep -q "^BODY 자동 작성입니다. 사람 확인 전에는 참고로만" "$T/mail.calls"'
check "본문 : 증거 폴더 경로"             'grep -q "증거 폴더 : $O" "$T/mail.calls"'
check "규칙 : s_off50 처방"              'grep -q "케이블 접촉" "$O/rules.txt"'
check "규칙 : 열쇠로 dedupe 키"          'grep -q "^key=dq_alarm|S:P33:s_off50$" "$O/meta"'

echo "[2] 거르기 : 주소 · 비밀이 증거에 없다"
check "@ 없음"                 '! grep -q "@" "$O/evidence.txt"'
check "<주소> 로 바뀜"          'grep -q "<주소>" "$O/evidence.txt"'
check "smtp_pass 줄 없음"       '! grep -qi "smtp_pass\|hunter2" "$O/evidence.txt"'
check "password 줄 없음"        '! grep -qi "password" "$O/evidence.txt"'
check "api_key 줄 없음"         '! grep -qi "api_key" "$O/evidence.txt"'
check "메일 본문에도 @ 없음 (규칙·Claude 를 거친 뒤)" '! grep "^BODY" "$T/mail.calls" | grep -q "@"'

echo "[3] 같은 열쇠 6 시간 안 재실행 없음 · 다른 열쇠는 돈다"
run_tr --detail-file "$T/detail.txt"
check "같은 열쇠 : Claude 그대로 1"     '[ "$(ncl)" = 1 ]'
check "건너뜀이 로그에"                  'grep -q "같은 열쇠" "$T/triage/triage.log"'
EVN=rate_low run_tr
check "다른 열쇠 : Claude 2"            '[ "$(ncl)" = 2 ]'

echo "[4] 하루 상한"
reset; printf 'mail_to = x@y.z\ntriage_daily_max = 2\n' > "$T/p2"
for r in 1 2 3; do "$TR" --params "$T/p2" --event restart --run 90$r >/dev/null 2>&1; done
check "세 번째는 건너뜀 (Claude 2)"     '[ "$(ncl)" = 2 ]'
check "하루 상한 로그"                  'grep -q "하루 상한 2" "$T/triage/triage.log"'

echo "[5] --dry-run 은 Claude 도 메일도 안 부르고 상태도 안 남긴다"
reset; out=$("$TR" --params "$P" --event dq_alarm --run 4502 --detail-file "$T/detail.txt" --dry-run 2>&1)
check "Claude 0"            '[ "$(ncl)" = 0 ]'
check "메일 0"              '[ "$(nml)" = 0 ]'
check "[DRY] 줄"            'printf "%s" "$out" | grep -q "\[DRY\] 메일 -> routine"'
check "상태 파일 없음"       '[ ! -s "$T/triage/state.tsv" ]'
d=$(printf "%s" "$out" | sed -n "s/^\[DRY\] 산출 : //p"); check "dry 증거는 임시 폴더에" '[ -s "$d/evidence.txt" ]'; rm -rf "$d"

echo "[6] Claude 실패 -> 규칙 요약만으로 메일이 나간다"
for m in fail empty iserror sleep; do
   reset; printf 'mail_to = x@y.z\ntriage_timeout = 2\n' > "$T/p3"
   t0=$(date +%s); FAKE_CLAUDE_MODE=$m "$TR" --params "$T/p3" --event restart --run 4502 >/dev/null 2>&1; dt=$(( $(date +%s) - t0 ))
   O=$(lastout)
   check "$m : 메일 1"                         '[ "$(nml)" = 1 ]'
   check "$m : 본문에 '규칙 요약만'"            'grep -q "규칙 요약만 싣습니다" "$T/mail.calls"'
   check "$m : meta claude_why 비지 않음"       '[ -n "$(sed -n "s/^claude_why=//p" "$O/meta")" ]'
   [ "$m" = sleep ] && check "sleep : timeout 이 끊음 (< 20 s)" '[ "$dt" -lt 20 ] && grep -q "시간 초과" "$O/meta"'
done
reset; TRIAGE_CLAUDE=$T/bin/none "$TR" --params "$P" --event restart --run 4502 >/dev/null 2>&1
check "CLI 없음 : 메일 1, 사유 'CLI 가 없다'" '[ "$(nml)" = 1 ] && grep -q "CLI 가 없다" "$(lastout)/meta"'
reset; "$TR" --params "$P" --event restart --run 4502 --no-claude >/dev/null 2>&1
check "--no-claude : Claude 0 · 메일 1" '[ "$(ncl)" = 0 ] && [ "$(nml)" = 1 ]'
reset; printf 'mail_to = x@y.z\ntriage_claude_enable = 0\n' > "$T/p4"; "$TR" --params "$T/p4" --event restart --run 4502 >/dev/null 2>&1
check "triage_claude_enable=0 : Claude 0" '[ "$(ncl)" = 0 ]'

echo "[7] 증거 크기 상한"
reset; head -c 400000 /dev/urandom | base64 > "$T/log/rcterm.log"
for i in $(seq 1 3000); do echo "LIBUSB_ERROR_TIMEOUT line $i padding padding padding"; done >> "$T/log/FADCDAQ_004502.log"
printf 'mail_to = x@y.z\ntriage_evidence_max_kb = 4\n' > "$T/p5"
"$TR" --params "$T/p5" --event restart --run 4502 >/dev/null 2>&1
check "evidence ≤ 4 kB"     '[ "$(stat -c %s "$(lastout)/evidence.txt")" -le 4096 ]'
check "자른 표시"            'grep -aq "상한 4 kB" "$(lastout)/evidence.txt" || { tail -c 300 "$(lastout)/evidence.txt" | od -c | tail -5; false; }'
reset; "$TR" --params "$P" --event restart --run 4502 >/dev/null 2>&1
check "기본 상한 120 kB 안"  '[ "$(stat -c %s "$(lastout)/evidence.txt")" -le 122880 ]'
check "FADC 로그 절이 6 kB 로 잘림" '[ "$(awk "/^== FADCDAQ/{f=1;next} /^== /{f=0} f" "$(lastout)/evidence.txt" | wc -c)" -le 6200 ]'
echo "2026-12-27 21:25:47 [STAT]   48 events triggered" > "$T/log/FADCDAQ_004502.log"; echo "rcterm ok" > "$T/log/rcterm.log"

echo "[8] 드릴 중 건너뜀 · 잠금 바쁨 건너뜀"
reset; pst() { awk '{ sub(/.*\) /, ""); print $20 }' "/proc/$1/stat"; }
printf 'pid=%s\npstart=%s\nplan=test\n' "$$" "$(pst $$)" > "$T/drill.active"
run_tr; check "드릴 : Claude 0 · 메일 0" '[ "$(ncl)" = 0 ] && [ "$(nml)" = 0 ]'
check "드릴 로그" 'grep -q "드릴 중" "$T/triage/triage.log"'
reset; mkdir -p "$T/triage"; ( exec 7>"$T/triage/.lock"; flock 7; sleep 5 ) & hp=$!; sleep 0.5
run_tr; check "잠금 바쁨 : Claude 0" '[ "$(ncl)" = 0 ]'; check "잠금 로그" 'grep -q "다른 진단이 도는 중" "$T/triage/triage.log"'
wait "$hp" 2>/dev/null

echo "[9] 메일 실패(rc 5) -> 로컬 큐 · 상세 사본(--detail-owned)은 지운다"
reset; cp "$T/detail.txt" "$T/det.copy"; FAKE_MAIL_RC=5 "$TR" --params "$P" --event dq_alarm --run 4502 --detail-file "$T/det.copy" --detail-owned >/dev/null 2>&1
q=$(ls "$T"/MAILQ/*.mail 2>/dev/null | head -1)
check "큐 1"                   '[ -n "$q" ]'
check "큐 형식 subject/to/body" '[ -n "$q" ] && head -1 "$q" | grep -q "^subject: 1 차 진단 : dq_alarm" && sed -n 2p "$q" | grep -q "^to: routine$" && sed -n 3p "$q" | grep -q "^body:$"'
check "사본을 지웠다"           '[ ! -e "$T/det.copy" ]'
check "산출에 detail.in 은 남음" '[ -s "$(lastout)/detail.in" ]'

echo "[10] 규칙 : 계수 0 · DRAM 8/8 · USB 0 -> HV 부터"
reset; sed -i 's/ar=23.9028/ar=0/' "$T/log/rcterm.hb"; EVN=rate_low run_tr --no-claude
check "HV 처방이 1 번"   'grep -q "^1\. 계수 0 인데 DRAM 8/8" "$(lastout)/rules.txt"'
sed -i 's/ar=0/ar=23.9028/' "$T/log/rcterm.hb"
reset; { for i in 0 1 2; do echo "DRAM($i) is aligned, delay = 4"; done; for i in 3 4 5 6 7; do echo "Fail to align DRAM($i)!"; done; } > "$T/log/TCB_004502.log"
EVN=restart run_tr --no-claude
check "DRAM 실패 처방"   'grep -q "DRAM 정렬 실패" "$(lastout)/rules.txt"'
{ for i in 0 1 2 3 4 5 6 7; do echo "DRAM($i) is aligned, delay = 4, bitslip = 0"; done; } > "$T/log/TCB_004502.log"

echo "[11] cd / && env -i 에서도 (cron 과 같은 환경)"
reset
( cd / && env -i HOME="$HOME" PATH=/usr/bin:/bin DAQ_OPS_MARK="$DAQ_OPS_MARK" DRILL_FLAG="$DRILL_FLAG" NETSYNC_STATE="$NETSYNC_STATE" \
     TRIAGE_DIR="$TRIAGE_DIR" TRIAGE_CLAUDE="$TRIAGE_CLAUDE" TRIAGE_MAILER="$TRIAGE_MAILER" TRIAGE_MAILQ="$TRIAGE_MAILQ" \
     TRIAGE_HB="$TRIAGE_HB" TRIAGE_SUPLOG="$TRIAGE_SUPLOG" TRIAGE_RCLOG="$TRIAGE_RCLOG" TRIAGE_DAQLOG="$TRIAGE_DAQLOG" \
     TRIAGE_RAWLOG="$TRIAGE_RAWLOG" TRIAGE_USBREC_DIR="$TRIAGE_USBREC_DIR" TRIAGE_NOTIFY_LOG="$TRIAGE_NOTIFY_LOG" \
     TRIAGE_THRLOG="$TRIAGE_THRLOG" TRIAGE_STATUS_DIR="$TRIAGE_STATUS_DIR" TRIAGE_DMESG_CMD="$TRIAGE_DMESG_CMD" \
     TRIAGE_DMESG_RECENT_CMD="$TRIAGE_DMESG_RECENT_CMD" TRIAGE_DB="$TRIAGE_DB" FIELDLOG_FILE="$FIELDLOG_FILE" \
     TRIAGE_STORAGE_IP=127.0.0.1 TRIAGE_SCRATCH=/ CLAUDE_CALLS="$CLAUDE_CALLS" MAIL_CALLS="$MAIL_CALLS" \
     "$TR" --params "$P" --event restart --run 4502 >/dev/null 2>&1 )
check "env -i : Claude 1 · 메일 1" '[ "$(ncl)" = 1 ] && [ "$(nml)" = 1 ]'

echo "[12] daq-notify 연결"
export NOTIFY_LOG=$T/notify.log NOTIFY_MAILQ=$T/NMAILQ NOTIFY_MAILER=$T/fake_mail.py NOTIFY_ALARM=$T/fake_alarm.sh NOTIFY_ALARM_STATE=$T/daq-alarm.state
printf '#!/bin/bash\nexit 0\n' > "$T/fake_alarm.sh"; chmod +x "$T/fake_alarm.sh"
#  가짜 진단 : 인자 · 열린 fd 를 기록하고 5 초 잔다 (느린 진단에도 daq-notify 가 바로 돌아오는지)
cat > "$T/fake_triage.sh" <<'SH'
#!/bin/bash
python3 -c "import os; print(\" \".join(sorted(os.listdir(\"/proc/%d/fd\" % os.getppid()), key=int)))" > "$TRIAGE_CALLS.fd.$$"   # 자식이 부모 fd 를 센다 (파이프 · 글롭 fd 가 안 끼게)
fds=$(cat "$TRIAGE_CALLS.fd.$$"); rm -f "$TRIAGE_CALLS.fd.$$"
{ printf 'TARGS'; for a in "$@"; do printf ' [%s]' "$a"; done; echo; echo "FDS $fds "; } >> "$TRIAGE_CALLS"
d=""; while [ $# -gt 0 ]; do [ "$1" = --detail-file ] && d=$2; shift; done
[ -n "$d" ] && [ -r "$d" ] && echo "DETAIL_OK" >> "$TRIAGE_CALLS"
sleep 5
SH
chmod +x "$T/fake_triage.sh"
export NOTIFY_TRIAGE=$T/fake_triage.sh TRIAGE_CALLS=$T/triage.calls
ntr() { [ -r "$T/triage.calls" ] && grep -c '^TARGS' "$T/triage.calls" || echo 0; }
printf 'mail_to = x@y.z\nalarm_state = %s/daq-alarm.state\n' "$T" > "$T/np0"
rm -f "$T/triage.calls"; "$NT" --params "$T/np0" dq_alarm --run 4502 --msg m >/dev/null 2>&1; sleep 1
check "기본(triage_enable 없음) : 진단 안 띄움" '[ "$(ntr)" = 0 ]'
printf 'mail_to = x@y.z\nalarm_state = %s/daq-alarm.state\ntriage_enable = 1\n' "$T" > "$T/np1"
rm -f "$T/triage.calls"; echo "상세" > "$T/ndetail"
t0=$(date +%s%N)
( exec 9>"$T/some.lock"; flock 9; "$NT" --params "$T/np1" dq_alarm --run 4502 --msg "m 1" --detail-file "$T/ndetail" >/dev/null 2>&1 )
ms=$(( ( $(date +%s%N) - t0 ) / 1000000 ))
check "느린 진단에도 2 초 안에 돌아옴 (${ms} ms)" '[ "$ms" -lt 2000 ]'
sleep 1
check "진단 1 회 띄움"                         '[ "$(ntr)" = 1 ]'
check "인자 : --event dq_alarm --run 4502"     'grep -q "\[--event\] \[dq_alarm\] \[--run\] \[4502\]" "$T/triage.calls"'
check "상세는 사본으로 (--detail-owned)"        'grep -q "\[--detail-owned\]" "$T/triage.calls" && grep -q "^DETAIL_OK" "$T/triage.calls" && ! grep -q "\[$T/ndetail\]" "$T/triage.calls"'
check "잠금 fd 9 를 물려받지 않음"              'grep "^FDS" "$T/triage.calls" | grep -qv " 9 "'
check "fd 는 0 1 2 (+스크립트 255) 만"          '[ -z "$(grep "^FDS" "$T/triage.calls" | sed "s/^FDS //" | tr " " "\n" | grep -vE "^(0|1|2|255|)$")" ] || { grep "^FDS" "$T/triage.calls"; false; }'
check "잠금이 곧바로 풀림 (부모가 끝난 뒤)"      'flock -n "$T/some.lock" true'
check "notify 로그에 '1 차 진단 띄움'"          'grep -q "1 차 진단 띄움" "$T/notify.log"'
rm -f "$T/triage.calls"; "$NT" --params "$T/np1" rotate --run 4502 --msg "r" >/dev/null 2>&1; sleep 1
check "목록 밖 사건(rotate) : 안 띄움"          '[ "$(ntr)" = 0 ]'
printf 'mail_to = x@y.z\nalarm_state = %s/daq-alarm.state\ntriage_enable = 1\ntriage_events = backup_audit\n' "$T" > "$T/np2"
rm -f "$T/triage.calls"; "$NT" --params "$T/np2" backup_audit --run 4503 --msg "r2" >/dev/null 2>&1; sleep 1
check "triage_events 를 params 가 덮어씀"       '[ "$(ntr)" = 1 ]'
rm -f "$T/triage.calls"; out=$("$NT" --params "$T/np1" restart --run 4504 --msg d --dry-run 2>&1); sleep 1
check "daq-notify --dry-run : 안 띄우고 [DRY] 줄" '[ "$(ntr)" = 0 ] && printf "%s" "$out" | grep -q "\[DRY\] 1 차 진단"'
printf 'mail_to = x@y.z\nalarm_state = %s/daq-alarm.state\ntriage_enable = 0\n' "$T" > "$T/np3"
rm -f "$T/triage.calls"; "$NT" --params "$T/np3" restart --run 4505 --msg e >/dev/null 2>&1; sleep 1
check "triage_enable = 0 : 안 띄움"              '[ "$(ntr)" = 0 ]'
sleep 4   # 가짜 진단들이 끝나길

echo
echo "결과 : 통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
