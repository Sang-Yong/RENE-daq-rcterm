#!/usr/bin/env bash
# tests/daq-alarm-fd.test.sh - daq-alarm.sh 의 알람 루프가 호출한 쪽의 fd 를 물려받지 않는지 본다.
#  계기 : 2026-12-24 22:40 faultwatch 가 trigger_fault 를 알렸을 때 알람 루프가 faultwatch 의 잠금 fd 9 를
#         물려받아 다음 cron 58 회차가 '이전 회차가 아직 돈다' 로 빠졌다 (9 시간 50 분 감시 정지).
#  소리 none · 상태 파일은 mktemp 안. 운영 /Data/LOG/daq-alarm.state 무접촉. 실메일 없음.
set -u
HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/.." && pwd)
ALARM=$REPO/scripts/daq-alarm.sh
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL $1"; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

T=$(mktemp -d)
export DAQ_OPS_MARK="$T/ops-mark.none"   # ★ 운영 표식 없음 = 예전 동작 (2026-12-27 ops-guard). 아래 [5] 에서 다른 경로를 본다
LPID=""
cleanup() { [ -n "$LPID" ] && kill "$LPID" 2>/dev/null; rm -rf "$T"; }
trap cleanup EXIT
OPS_ST=/Data/LOG/daq-alarm.state
ops_sig() { stat -c '%n %Y %s %i' "$OPS_ST" 2>/dev/null | md5sum; }
OPS_BEFORE=$(ops_sig)

printf 'alarm_sound = none\nalarm_period = 1\nalarm_until_ack = 1\nalarm_state = %s\n' "$T/alarm.state" > "$T/p.params"

# [1] fd 9 (flock 잠금) 와 fd 7 (그냥 열린 파일) 을 쥔 호출자가 --raise
(
   exec 9> "$T/lock"; flock -n 9 || exit 3
   exec 7> "$T/other"
   "$ALARM" --params "$T/p.params" --raise "fd 시험" > "$T/raise.out" 2>&1
) ; rc=$?
chk "--raise rc 0" '[ $rc -eq 0 ]'
LPID=$(sed -n 's/^pid=//p' "$T/alarm.state" 2>/dev/null | head -1)
chk "상태 파일에 루프 pid" '[ -n "$LPID" ] && kill -0 "$LPID" 2>/dev/null'
sleep 0.5
fds() { ls -l "/proc/$LPID/fd" 2>/dev/null; }
fds > "$T/fds.txt"
chk "루프가 잠금 파일을 쥐지 않는다" '! grep -qF "$T/lock" "$T/fds.txt"'
chk "루프가 호출자의 다른 fd 도 안 쥔다" '! grep -qF "$T/other" "$T/fds.txt"'
chk "루프 fd 는 0 1 2 (와 bash 255) 뿐" '[ -z "$(ls "/proc/$LPID/fd" 2>/dev/null | grep -vxE "0|1|2|255")" ]'
#  루프의 자식(sleep) 도 같은지
kids=$(ps -o pid= --ppid "$LPID" 2>/dev/null | tr -d ' ')
kidbad=0; for k in $kids; do ls -l "/proc/$k/fd" 2>/dev/null | grep -qF "$T/lock" && kidbad=1; done
chk "루프의 자식도 잠금을 안 쥔다" '[ $kidbad -eq 0 ]'
chk "다른 프로세스가 잠금을 얻는다" 'flock -n "$T/lock" true'
chk "루프는 새 세션" '[ "$(ps -o sid= -p "$LPID" | tr -d " ")" = "$LPID" ]'

# [2] 이미 울리는 중이면 루프를 새로 안 띄운다 (회귀)
"$ALARM" --params "$T/p.params" --raise "둘째" > /dev/null 2>&1
chk "두 번째 raise 는 also 줄만" 'grep -q "^also=" "$T/alarm.state" && [ "$(grep -c "^pid=" "$T/alarm.state")" = 1 ]'

# [3] --silence 로 루프가 끝난다
"$ALARM" --params "$T/p.params" --silence > /dev/null 2>&1
for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$LPID" 2>/dev/null || break; sleep 0.3; done
chk "--silence 뒤 루프 종료" '! kill -0 "$LPID" 2>/dev/null'
chk "--silence 뒤 상태 파일 없음" '[ ! -e "$T/alarm.state" ]'
LPID=""

# [5] 운영 표식이 다른 저장소를 가리키면 (이 사본은 운영 아님) 소리 루프를 띄우지 않는다 (2026-12-27 ops-guard)
echo "/nonexistent/ops-repo" > "$T/ops-mark.other"
out=$(DAQ_OPS_MARK="$T/ops-mark.other" "$ALARM" --params "$T/p.params" --raise "운영 아님 시험" 2>&1); rc=$?
chk "운영 아님 : rc 0"                 '[ $rc -eq 0 ]'
chk "운영 아님 : 거부 문구"            'printf "%s" "$out" | grep -qF "운영 사본이 아니라 소리를 내지 않는다"'
chk "운영 아님 : 상태 파일 안 만듦"    '[ ! -e "$T/alarm.state" ]'
chk "운영 아님 : 거부 기록"            'grep -qF "daq-alarm 거부 (raise)" "$T/daq-alarm.nonops.log"'
out=$(DAQ_OPS_MARK="$T/ops-mark.other" "$ALARM" --params "$T/p.params" --status 2>&1)
chk "--status 에 운영 아님"            'printf "%s" "$out" | grep -qF "운영 아님 -- 실제 알람·메일 잠김"'
#  표식 = 이 저장소 -> 예전처럼 (소리는 alarm_sound = none 이라 나지 않는다)
echo "$REPO" > "$T/ops-mark.self"
DAQ_OPS_MARK="$T/ops-mark.self" "$ALARM" --params "$T/p.params" --raise "운영 시험" > /dev/null 2>&1
LPID=$(sed -n 's/^pid=//p' "$T/alarm.state" 2>/dev/null | head -1)
chk "표식 = 이 저장소 : 루프 뜸"       '[ -n "$LPID" ] && kill -0 "$LPID" 2>/dev/null'
"$ALARM" --params "$T/p.params" --silence > /dev/null 2>&1
for i in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$LPID" 2>/dev/null || break; sleep 0.3; done
LPID=""

# [4] 운영 상태 파일 불변
chk "운영 /Data/LOG/daq-alarm.state 불변" '[ "$OPS_BEFORE" = "$(ops_sig)" ]'

echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
