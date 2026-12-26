#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  운영 표식 (scripts/ops-guard-lib.sh · daq-alarm.sh · send_mail.py, 2026-12-27) 시험
#
#  표식 ${DAQ_OPS_MARK:-/Data/LOG/ops-repo.path} 이 있고 그 경로가 이 저장소가 아니면 '운영 아님' :
#  daq-alarm 은 소리 루프를 띄우지 않고 rc 0, send_mail 은 보내지 않고 rc 7. 표식이 없으면 예전처럼 (fail-open).
#  DAQ_ALLOW_NONOPS=1 이면 푼다.
#
#  ★ 이 시험 자체가 진짜 소리를 내거나 메일을 보내지 않는다 :
#    소리 = PATH 맨 앞의 가짜 pw-play · aplay · amixer (alarm_sound = card 라 PC 스피커는 안 쓴다),
#    메일 = 127.0.0.1 의 가짜 SMTP 서버(tests/fixtures/fake_smtp.py, TLS 없음, DATA 는 버린다).
#    두 가짜가 실제로 불렸는지를 먼저 확인한 뒤에 나머지를 본다.
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
ALARM=$DIR/scripts/daq-alarm.sh
SM=$DIR/tools/notify/send_mail.py
T=$(mktemp -d)
LPIDS=""
SPID=""
cleanup() {
   local p
   for p in $LPIDS; do kill "$p" 2>/dev/null; done
   [ -n "$SPID" ] && kill "$SPID" 2>/dev/null
   rm -rf "$T"
}
trap cleanup EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }

OPS_ST=/Data/LOG/daq-alarm.state
ops_sig() { stat -c '%n %Y %s %i' "$OPS_ST" 2>/dev/null | md5sum; }
OPS_BEFORE=$(ops_sig)

#  ---- 가짜 소리 ---------------------------------------------------------
mkdir -p "$T/bin"
for c in pw-play aplay amixer; do
   printf '#!/bin/bash\necho "%s $*" >> "%s/play.calls"\nexit 0\n' "$c" "$T" > "$T/bin/$c"; chmod +x "$T/bin/$c"
done
export PATH="$T/bin:$PATH"
printf 'alarm_sound = card\nalarm_period = 1\nalarm_until_ack = 1\nalarm_volume = 0\nalarm_state = %s\n' "$T/alarm.state" > "$T/alarm.params"

echo "/nonexistent/ops-repo-elsewhere" > "$T/mark.other"
echo "$DIR" > "$T/mark.self"
#  같은 저장소를 다른 이름(심볼릭 링크)으로 적어도 물리 경로로 같다고 본다
ln -s "$DIR" "$T/repo-link"; echo "$T/repo-link" > "$T/mark.link"

nplay() { grep -c '^pw-play ' "$T/play.calls" 2>/dev/null || true; }
#  raise -> 1.5 초 기다림 -> 루프 pid 를 기억하고 silence.  RAISE_OUT · LOOP_PID
raise_once() {      # 앞에 붙는 환경변수는 호출할 때 준다
   : > "$T/play.calls"; rm -f "$T/alarm.state"
   RAISE_OUT=$("$ALARM" --params "$T/alarm.params" --raise "ops-guard 시험" 2>&1); RAISE_RC=$?
   LOOP_PID=$(sed -n 's/^pid=//p' "$T/alarm.state" 2>/dev/null | head -1)
   [ -n "$LOOP_PID" ] && LPIDS="$LPIDS $LOOP_PID"
   sleep 1.5
   "$ALARM" --params "$T/alarm.params" --silence >/dev/null 2>&1
   local i; for i in 1 2 3 4 5 6 7 8 9 10; do [ -n "$LOOP_PID" ] && kill -0 "$LOOP_PID" 2>/dev/null || break; sleep 0.3; done
}

echo "[1] 표식 없음 -> 예전처럼 소리 루프 (가짜 재생기가 불린다)"
DAQ_OPS_MARK="$T/mark.none" raise_once
check "rc 0"                              '[ "$RAISE_RC" = 0 ]'
check "루프 pid 가 있었다"                '[ -n "$LOOP_PID" ]'
check "가짜 pw-play 가 불렸다 (소리 경로가 가짜임을 확인)" '[ "$(nplay)" -ge 1 ]'

echo "[2] 표식 = 이 저장소 -> 운영 (소리 루프)"
DAQ_OPS_MARK="$T/mark.self" raise_once
check "가짜 pw-play 불림"                 '[ "$(nplay)" -ge 1 ]'
DAQ_OPS_MARK="$T/mark.link" raise_once
check "심볼릭 링크로 적어도 운영"         '[ "$(nplay)" -ge 1 ]'

echo "[3] 표식 = 다른 저장소 -> 운영 아님 : 루프 0, 상태 파일 없음, rc 0"
DAQ_OPS_MARK="$T/mark.other" raise_once
check "rc 0"                              '[ "$RAISE_RC" = 0 ]'
check "루프 없음"                         '[ -z "$LOOP_PID" ]'
check "재생 0 회"                         '[ "$(nplay)" = 0 ]'
check "거부 문구"                         'printf "%s" "$RAISE_OUT" | grep -qF "운영 사본이 아니라 소리를 내지 않는다"'
check "거부 기록 (상태 파일 옆)"          'grep -qF "daq-alarm 거부 (raise)" "$T/daq-alarm.nonops.log"'
: > "$T/play.calls"
DAQ_OPS_MARK="$T/mark.other" "$ALARM" --params "$T/alarm.params" --loop >/dev/null 2>&1 &
lp=$!; LPIDS="$LPIDS $lp"; touch "$T/alarm.state"; sleep 1.2
check "--loop 를 직접 불러도 소리 없음"   '[ "$(nplay)" = 0 ] && ! kill -0 "$lp" 2>/dev/null'
rm -f "$T/alarm.state"
out=$(DAQ_OPS_MARK="$T/mark.other" "$ALARM" --params "$T/alarm.params" --status 2>&1)
check "--status 한 줄 (운영 아님)"        'printf "%s" "$out" | grep -qF "운영 아님 -- 실제 알람·메일 잠김"'
out=$(DAQ_OPS_MARK="$T/mark.self" "$ALARM" --params "$T/alarm.params" --status 2>&1)
check "--status 한 줄 (운영)"             'printf "%s" "$out" | grep -qF "이 판은 운영"'
out=$(DAQ_OPS_MARK="$T/mark.none" "$ALARM" --params "$T/alarm.params" --status 2>&1)
check "--status 한 줄 (표식 없음)"        'printf "%s" "$out" | grep -qF "표식 없음"'

echo "[4] DAQ_ALLOW_NONOPS=1 -> 운영 아님이어도 소리 루프 (가짜 재생기)"
DAQ_OPS_MARK="$T/mark.other" DAQ_ALLOW_NONOPS=1 raise_once
check "가짜 pw-play 불림"                 '[ "$(nplay)" -ge 1 ]'

echo "[5] 빈 표식 · 못 읽는 표식 -> 예전처럼 (fail-open)"
: > "$T/mark.empty"
DAQ_OPS_MARK="$T/mark.empty" raise_once
check "빈 표식 : 소리"                    '[ "$(nplay)" -ge 1 ]'
DAQ_OPS_MARK="$T" raise_once
check "디렉터리를 가리킴 : 소리"          '[ "$(nplay)" -ge 1 ]'

#  ---- 가짜 SMTP -------------------------------------------------------
echo "[6] send_mail : 가짜 SMTP 서버로 (먼저 서버가 실제로 메일을 받는지 확인)"
mkdir -p "$T/srv"
python3 "$DIR/tests/fixtures/fake_smtp.py" ok "$T/srv/port" "$T/srv/log" &
SPID=$!
for i in $(seq 1 50); do [ -s "$T/srv/port" ] && break; sleep 0.1; done
port=$(cat "$T/srv/port" 2>/dev/null)
printf 'smtp_host = 127.0.0.1\nsmtp_port = %s\nsmtp_security = plain\nsmtp_user = u@example.org\nsmtp_pass = pw\nmail_to = boss@example.org\n' "$port" > "$T/mail.params"
check "가짜 SMTP 포트"                    '[ -n "$port" ] && [ "$port" -gt 0 ]'
ndata() { grep -c '^DATA' "$T/srv/log" 2>/dev/null || true; }
sm() { timeout 30 python3 "$SM" --params "$T/mail.params" --to routine --subject "ops-guard 시험" > "$T/sm.out" 2>&1; SMRC=$?; }
DAQ_OPS_MARK="$T/mark.none" sm
check "표식 없음 : rc 0"                  '[ "$SMRC" = 0 ]'
check "가짜 서버가 DATA 를 받았다 (메일 경로가 가짜임을 확인)" '[ "$(ndata)" -ge 1 ]'
d0=$(ndata)
DAQ_OPS_MARK="$T/mark.self" sm
check "표식 = 이 저장소 : rc 0, 보냄"     '[ "$SMRC" = 0 ] && [ "$(ndata)" -gt "$d0" ]'
d0=$(ndata)
DAQ_OPS_MARK="$T/mark.other" sm
check "표식 = 다른 저장소 : rc 7"         '[ "$SMRC" = 7 ]'
check "서버에 붙지도 않았다"              '[ "$(ndata)" = "$d0" ]'
check "사유를 찍는다"                     'grep -qF "운영 사본이 아니라 보내지 않는다 (rc 7)" "$T/sm.out"'
DAQ_OPS_MARK="$T/mark.other" DAQ_ALLOW_NONOPS=1 sm
check "DAQ_ALLOW_NONOPS=1 : rc 0, 보냄"   '[ "$SMRC" = 0 ] && [ "$(ndata)" -gt "$d0" ]'
out=$(DAQ_OPS_MARK="$T/mark.other" python3 "$SM" --params "$T/mail.params" --to routine --subject x --dry-run 2>&1); rc=$?
check "--dry-run 은 운영 아님이어도 rc 0 (어디에도 안 붙는다)" '[ $rc = 0 ] && printf "%s" "$out" | grep -q "^\[DRY\]"'

echo "[7] cron 환경 (cd / · env -i) 에서도 같다"
: > "$T/play.calls"; rm -f "$T/alarm.state"
( cd / && env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T" DAQ_OPS_MARK="$T/mark.other" \
     "$ALARM" --params "$T/alarm.params" --raise "env -i" > "$T/envi.out" 2>&1 )
check "env -i 운영 아님 : 루프 없음 · 소리 0" '[ ! -e "$T/alarm.state" ] && [ "$(nplay)" = 0 ]'
d0=$(ndata)
( cd / && env -i PATH="/usr/bin:/bin" HOME="$T" DAQ_OPS_MARK="$T/mark.other" \
     python3 "$SM" --params "$T/mail.params" --to routine --subject envi > /dev/null 2>&1; echo $? > "$T/envi.rc" )
check "env -i 운영 아님 : send_mail rc 7"  '[ "$(cat "$T/envi.rc")" = 7 ] && [ "$(ndata)" = "$d0" ]'
DAQ_OPS_MARK="$T/mark.none" raise_once >/dev/null 2>&1
( cd / && env -i PATH="$T/bin:/usr/bin:/bin" HOME="$T" DAQ_OPS_MARK="$T/mark.self" \
     "$ALARM" --params "$T/alarm.params" --raise "env -i 운영" > /dev/null 2>&1 )
lp=$(sed -n 's/^pid=//p' "$T/alarm.state" 2>/dev/null | head -1); [ -n "$lp" ] && LPIDS="$LPIDS $lp"
sleep 1.5
check "env -i 운영 : 소리 루프"           '[ -n "$lp" ] && [ "$(nplay)" -ge 1 ]'
"$ALARM" --params "$T/alarm.params" --silence >/dev/null 2>&1

echo "[7b] 표식 내용이 절대 경로가 아니면 '표식 없음' (잠그지 않음) + 경고 -- cwd 에 따라 갈리지 않게 (3 회전)"
#  cwd 를 이 저장소의 부모로 두면 상대 경로 'work…' 가 이 저장소로 풀린다. 그래도 운영으로 보면 안 되고, 다른 cwd 에서 운영 아님으로 보면 안 된다
echo "$(basename "$DIR")" > "$T/mark.rel"
out=$(cd "$(dirname "$DIR")" && DAQ_OPS_MARK="$T/mark.rel" "$ALARM" --params "$T/alarm.params" --status 2>&1 | head -1)
check "status (cwd=부모) : 표식 없음 + 경고"   'printf "%s" "$out" | grep -Fq "표식 없음" && printf "%s" "$out" | grep -Fq "절대 경로가 아니다"'
( cd / && DAQ_OPS_MARK="$T/mark.rel" raise_once )
check "cwd=/ 에서도 소리 루프 (잠그지 않음)"   '[ "$(nplay)" -ge 1 ]'
d0=$(ndata)
( cd / && DAQ_OPS_MARK="$T/mark.rel" timeout 30 python3 "$SM" --params "$T/mail.params" --to routine --subject rel > "$T/rel.out" 2>&1; echo $? > "$T/rel.rc" )
check "send_mail (cwd=/) : rc 0 · 보냄"       '[ "$(cat "$T/rel.rc")" = 0 ] && [ "$(ndata)" -gt "$d0" ]'
check "send_mail : 경고 한 줄"                'grep -Fq "절대 경로가 아니다" "$T/rel.out"'

echo "[8] 운영 상태 파일 무접촉"
check "/Data/LOG/daq-alarm.state 불변"   '[ "$OPS_BEFORE" = "$(ops_sig)" ]'

echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
