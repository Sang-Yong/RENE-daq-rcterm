#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  PC 밖에서 보는 장치(scripts/extwatch.sh · tools/extwatch/*) 시험 (2026-12-28)
#
#  구글 · 메일 · 알람 · crontab · 운영 상태 폴더에 닿지 않는다 :
#    가짜 시트 백엔드 EXTWATCH_FAKE_SHEET (JSON 한 파일, 부른 기록 calls 를 남긴다)
#    가짜 gspread 모듈 (PYTHONPATH 앞에. import 되면 표식 파일을 만든다 -- 망에 닿는 길이 열렸는지 본다)
#    알림 자리는 기록기 (EXTWATCH_NOTIFY) · crontab 은 가짜 (PATH 앞) · 운영 표식은 남의 저장소를 가리킨다
#  Apps Script 판단(decide)은 google-chrome --headless 로 돌린다 (node 가 없다). chrome 이 없으면 그 부분만 SKIP.
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
EW=$DIR/scripts/extwatch.sh
PY=$DIR/tools/extwatch/extwatch_push.py
GS=$DIR/tools/extwatch/heartbeat_watch.gs
FIX=$DIR/tests/fixtures/extwatch/summary-chainwatch.txt
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0; SKIP=0
ok()   { PASS=$((PASS+1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }
OPS_X_BEFORE=$(ls -la --time-style=+%s /Data_ssd/LOG/extwatch 2>/dev/null | md5sum)
OPS_NL_BEFORE=$(grep -c extwatch /Data/LOG/daq-notify.log 2>/dev/null || echo none)   # 수집이 돌아 다른 사건 줄은 생길 수 있다 (런 교체)
OPS_CRON_BEFORE=$(crontab -l 2>/dev/null | md5sum)

echo "/nonexistent/ops-repo-for-test" > "$T/ops-mark.other"; export DAQ_OPS_MARK="$T/ops-mark.other"
export NETSYNC_STATE=$T/netsync.state NOTIFY_LOG=$T/daq-notify.log DRILL_FLAG=$T/drill.active
CALLS=$T/notify.calls
printf '#!/usr/bin/env bash\n[ -n "${NOTIFY_SLEEP:-}" ] && sleep "$NOTIFY_SLEEP"\nprintf "%%s\\n" "$*" >> "%s"\nexit "${NOTIFY_RC:-0}"\n' "$CALLS" > "$T/notify.sh"
mkdir -p "$T/bin" "$T/fakepy/gspread"
printf '#!/usr/bin/env bash\ncase "$1" in -l) cat "%s/cron.txt" 2>/dev/null ;; -) cat > "%s/cron.txt" ;; esac\nexit 0\n' "$T" "$T" > "$T/bin/crontab"
printf 'import os\nopen(os.environ.get("FAKE_GSPREAD_MARK","/dev/null"),"a").write("imported\\n")\nraise ImportError("fake gspread for tests")\n' > "$T/fakepy/gspread/__init__.py"
chmod +x "$T/notify.sh" "$T/bin/crontab"
export PATH="$T/bin:$PATH" PYTHONPATH="$T/fakepy" FAKE_GSPREAD_MARK=$T/gspread.imported
export EXTWATCH_NOTIFY=$T/notify.sh EXTWATCH_DIR=$T/x EXTWATCH_PARAMS=$T/params EXTWATCH_SUMMARY=$T/summary.txt
SHEET=$T/sheet.json
P=$T/params
params() { printf 'extwatch_enable = %s\nextwatch_sheet_id = %s\nextwatch_push_fail_min = 30\nextwatch_gs_stale_min = 40\nextwatch_gs_realert_h = 24\nsmtp_pass = s3cretXYZ\n' "${1:-1}" "${2-1AbCdEfGhIjK}" > "$P"; }
fresh_sheet() { printf '{"title":"heartbeat-test","tabs":{"DAQ_heartbeat":{}},"calls":[]}\n' > "$SHEET"; }
summ() { sed "s/^time=.*/time=${1:-$(date +%s)}/" "$FIX" > "$T/summary.txt"; }
cell() { python3 -c 'import json,sys;print(json.load(open(sys.argv[1]))["tabs"]["DAQ_heartbeat"].get(sys.argv[2],""))' "$SHEET" "$1"; }
setcell() { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["tabs"]["DAQ_heartbeat"][sys.argv[2]]=sys.argv[3];json.dump(d,open(sys.argv[1],"w"))' "$SHEET" "$1" "$2"; }
setfail() { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["fail"]=sys.argv[2];json.dump(d,open(sys.argv[1],"w"))' "$SHEET" "$1"; }
ncalls() { python3 -c 'import json,sys;print(len(json.load(open(sys.argv[1])).get("calls",[])))' "$SHEET"; }
run() { EXTWATCH_FAKE_SHEET=$SHEET "$EW" "$@" > "$T/out" 2>&1; echo $? > "$T/rc"; }
rc() { cat "$T/rc"; }
nev() { grep -c "^$1 " "$CALLS" 2>/dev/null; }
reset() { rm -rf "$T/x" "$CALLS" "$T/gspread.imported" "$T/netsync.state"; fresh_sheet; summ; params 1; }

echo "[1] 꺼짐 · sheet_id 없음 -> 아무 일 없이 rc 0"
reset; params 0; run
check "enable 0 : rc 0 · 시트 호출 0 · 상태 없음" '[ "$(rc)" = 0 ] && [ "$(ncalls)" = 0 ] && [ ! -e "$T/x/state" ]'
params 1 ""; run
check "sheet_id 빈 값 : rc 0 · 시트 호출 0" '[ "$(rc)" = 0 ] && [ "$(ncalls)" = 0 ] && [ ! -e "$T/x/state" ]'
rm -f "$P"; run
check "params 파일 없음 : rc 0 · 호출 0" '[ "$(rc)" = 0 ] && [ "$(ncalls)" = 0 ]'

echo "[2] --dry-run · --status 는 쓰지 않고 망에 닿지 않는다"
reset; "$EW" --dry-run > "$T/out" 2>&1; echo $? > "$T/rc"     # ★ 가짜 백엔드 없이 (진짜 길) 돌린다
check "--dry-run rc 0 · 줄을 보인다" '[ "$(rc)" = 0 ] && grep -q "run 4502 · running · sub 30" "$T/out"'
check "--dry-run : gspread 를 import 하지 않았다 · 상태 없음" '[ ! -e "$T/gspread.imported" ] && [ ! -e "$T/x/state" ] && [ ! -e "$T/x/extwatch.log" ]'
run; s1=$(md5sum < "$T/x/state")
"$EW" --status > "$T/out" 2>&1; echo $? > "$T/rc"
check "--status rc 0 · 켜짐 · sheet_id 앞 6 자만" '[ "$(rc)" = 0 ] && grep -qF "켜짐        : 예" "$T/out" && grep -qF "1AbCdE…" "$T/out" && ! grep -qF "1AbCdEfGhIjK" "$T/out"'
check "--status : gspread import 없음 · 상태 그대로" '[ ! -e "$T/gspread.imported" ] && [ "$(md5sum < "$T/x/state")" = "$s1" ]'
check "--status : cron 등록 안 됨 표시 · 운영 표식 줄" 'grep -qF "등록 안 됨" "$T/out" && grep -qF "운영 아님" "$T/out"'

echo "[3] 요약 -> 줄 (실물 형식 픽스처)"
reset; run
check "rc 0 · 쓰기 1 · 읽기 1 (원시 값으로)" '[ "$(rc)" = 0 ] && python3 -c "import json;c=json.load(open(\"$SHEET\"))[\"calls\"];assert c==[\"write A1:H2\",\"read J2:N2 UNFORMATTED_VALUE\"],c"'
check "머리 행" '[ "$(cell A1)" = pc_epoch ] && [ "$(cell H1)" = schema ]'
check "A2 = 정수 epoch · B2 KST · H2 = 1" '[[ "$(cell A2)" =~ ^[0-9]{10}$ ]] && cell B2 | grep -q "KST$" && [ "$(cell H2)" = 1 ]'
check "C2 : run · phase · sub · Hz · hold(사유) · ssd" '[ "$(cell C2)" = "run 4502 · running · sub 30 · 23.0 Hz · hold(사유 : HV 작업) · ssd 3300G" ]'
check "D2 : alarm(사유) dq:2 fw wd_stale:faultwatch" '[ "$(cell D2)" = "alarm(chain_down : 시험 사유) dq:2 fw wd_stale:faultwatch" ]'
check "E2 ok (큐 30 분 < 60) · F2 0 · G2 1" '[ "$(cell E2)" = ok ] && [ "$(cell F2)" = 0 ] && [ "$(cell G2)" = 1 ]'
check "호스트 이름이 시트에 없다" '! grep -q rocky9 "$SHEET"'
run
check "두 번째 회차 G2 = 2 · A2 갱신" '[ "$(cell G2)" = 2 ]'
check "알림 없음 (기록기 안 불림)" '[ ! -s "$CALLS" ]'

echo "[4] 가리기 : 메일 주소 · IP · 홈 경로 · 호스트"
reset
sed -i 's|^alarm_reason=.*|alarm_reason=mail fail to boss@example.org via 10.0.0.10 user /home/frontend/x on rocky9 fe80::6d1:5790:50e6:201c%enp3s0f1|; s|^hold_reason=.*|hold_reason=작업자 kim@lab.kr 192.168.0.39|' "$T/summary.txt"
run
check "메일 주소 없음" '! grep -qE "@example.org|kim@lab.kr" "$SHEET"'
check "IPv4 · IPv6 없음" '! grep -qE "10\.0\.0\.10|192\.168\.0\.39|fe80::" "$SHEET"'
check "홈 경로 · 호스트 이름 없음" '! grep -qE "/home/frontend|rocky9" "$SHEET"'
check "대신 표식이 남는다" 'cell D2 | grep -qF "<mail>" && cell D2 | grep -qF "<ip>" && cell D2 | grep -qF "/home/<user>"'
reset; sed -i 's|^alarm_reason=.*|alarm_reason=at 11:31:41 frontend@store rocky9.khu.ac.kr|; s|^hold_reason=.*|hold_reason=rcterm.hb foo.sh 5.14.0 run 4502 sub 1043|' "$T/summary.txt"; run
check "시각 hh:mm:ss 는 그대로 (IP 로 가리지 않는다)" 'cell D2 | grep -qF "at 11:31:41" && ! cell D2 | grep -qF "<ip>"'
check "계정@호스트(점 없음) 가림 · 도메인 꼬리 안 남음" '! grep -qE "frontend@store|khu\.ac\.kr" "$SHEET" && cell D2 | grep -qF "<mail>" && cell D2 | grep -qF "<host>"'
check "파일 이름 · 판 번호 · 런/서브런 번호는 그대로" 'cell C2 | grep -qF "hold(rcterm.hb foo.sh 5.14.0 run 4502 sub 1043)"'
reset; sed -i 's|^alarm_reason=.*|alarm_reason=mail fail to boss@example.org via 10.0.0.10 user /home/frontend/x on rocky9 fe80::6d1:5790:50e6:201c%enp3s0f1|' "$T/summary.txt"; run
check "자유 문자열은 잘린다 (60 자)" '[ "$(cell D2 | sed -n "s/^alarm(\(.*\)).*/\1/p" | cut -d")" -f1 | wc -m)" -le 61 ]'

echo "[5] 요약 없음 · 낡음 · 메일 막힘"
reset; rm -f "$T/summary.txt"; run
check "요약 없음 : rc 0 · heartbeat 는 보낸다 · C2 에 사실 · F2 -1" '[ "$(rc)" = 0 ] && cell C2 | grep -q "summary missing" && [ "$(cell F2)" = -1 ] && [[ "$(cell A2)" =~ ^[0-9]+$ ]]'
reset; summ $(( $(date +%s) - 3000 )); run
check "요약 50 분 전 -> F2 50" '[ "$(cell F2)" = 50 ]'
reset; sed -i 's/^mailq_oldest_min=.*/mailq_oldest_min=75/' "$T/summary.txt"; run
check "큐 75 분 -> E2 blocked:queue 2 · 75 min" '[ "$(cell E2)" = "blocked:queue 2 · 75 min" ]'
reset; sed -i 's/^mail_auth_fail=.*/mail_auth_fail=1/' "$T/summary.txt"; run
check "인증 실패 -> E2 blocked:auth · D2 mail_auth" '[ "$(cell E2)" = blocked:auth ] && cell D2 | grep -q mail_auth'
reset; sed -i 's/^supervisor=.*/supervisor=0/; s/^scratch_mounted=.*/scratch_mounted=0/' "$T/summary.txt"; run
check "게이트 on 에서 감시자 · /scratch 빠짐 -> 토큰" 'cell D2 | grep -q supervisor_down && cell D2 | grep -q scratch_unmounted'
reset; sed -i 's/^supervisor=.*/supervisor=0/; s/^gate=.*/gate=off/' "$T/summary.txt"; run
check "게이트 off 면 감시자 토큰 없음 · C2 'gate off'" '! cell D2 | grep -q supervisor_down && cell C2 | grep -q "gate off"'

echo "[6] 쓰기 실패 -> cron 회차는 rc 0 (사유는 로그), 알림은 시간이 지나야 한 번"
reset; setfail "APIError: {'code': 503, 'message': 'backendError long body ...'}"
NOW0=$(date +%s)
EXTWATCH_NOW=$NOW0 run
check "rc 0 · 알림 없음 · 연속 1 · 로그에 사유" '[ "$(rc)" = 0 ] && grep -q "FAIL seq 1 : RuntimeError HTTP 503" "$T/x/extwatch.log" && [ ! -s "$CALLS" ] && grep -q "^fail_count=1$" "$T/x/state"'
check "사유는 예외 종류와 HTTP 상태만" 'grep -q "^fail_reason=RuntimeError HTTP 503$" "$T/x/state" && ! grep -q backendError "$T/x/state"'
EXTWATCH_NOW=$((NOW0+1200)) run
check "20 분 : 아직 알림 없음" '[ ! -s "$CALLS" ]'
EXTWATCH_NOW=$((NOW0+1900)) run
check "31 분 : extwatch_push_fail 한 번" '[ "$(nev extwatch_push_fail)" = 1 ] && grep -q -- "--detail-file" "$CALLS"'
EXTWATCH_NOW=$((NOW0+2500)) run; EXTWATCH_NOW=$((NOW0+3600)) run
check "계속 실패해도 더 안 보낸다" '[ "$(nev extwatch_push_fail)" = 1 ]'
setfail ""; EXTWATCH_NOW=$((NOW0+3900)) run
check "성공 : rc 0 · 상태 정리 · 로그에 해소" '[ "$(rc)" = 0 ] && ! grep -q "^fail_" "$T/x/state" && grep -q "쓰기 실패 해소" "$T/x/extwatch.log"'
reset; printf 'net=down\n' > "$T/netsync.state"; setfail "ConnectionError"
EXTWATCH_NOW=$NOW0 run; EXTWATCH_NOW=$((NOW0+2400)) run
check "망 단절로 알려져 있으면 알리지 않는다" '[ "$(rc)" = 0 ] && grep -q "^fail_count=2$" "$T/x/state" && [ ! -s "$CALLS" ]'
reset; python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["tabs"]={};json.dump(d,open(sys.argv[1],"w"))' "$SHEET"; run
check "평소 회차는 탭이 없으면 만들지 않고 실패 (rc 0 · 실패로 셈)" '[ "$(rc)" = 0 ] && grep -q "^fail_count=1$" "$T/x/state" && [ "$(python3 -c "import json;print(len(json.load(open(\"$SHEET\"))[\"tabs\"]))")" = 0 ]'

echo "[6b] 알림이 실패하면 표식을 안 남기고 다음 회차에 다시 (N1) · 시간 초과도 실패로 센다 (N2)"
reset; setfail "ConnectionError"; NOW0=$(date +%s)
EXTWATCH_NOW=$NOW0 run; NOTIFY_RC=1 EXTWATCH_NOW=$((NOW0+1900)) run
check "알림 rc 1 : fail_notified 없음 · 카운터는 저장 · 로그에 '다음 회차에 다시'" '[ "$(nev extwatch_push_fail)" = 1 ] && ! grep -q "^fail_notified=" "$T/x/state" && grep -q "^fail_count=2$" "$T/x/state" && grep -qF "다음 회차에 다시" "$T/x/extwatch.log"'
EXTWATCH_NOW=$((NOW0+2200)) run
check "다음 회차 (알림 rc 0) : 다시 보내고 그때 표식" '[ "$(nev extwatch_push_fail)" = 2 ] && grep -q "^fail_notified=1$" "$T/x/state"'
EXTWATCH_NOW=$((NOW0+2500)) run
check "그 뒤 더 안 보냄" '[ "$(nev extwatch_push_fail)" = 2 ]'
check ".detail 파일이 안 남는다" '! ls "$T/x"/.detail.* >/dev/null 2>&1'
reset; setfail "ConnectionError"; NOW0=$(date +%s); EXTWATCH_NOW=$NOW0 run
EXTWATCH_NOW=$((NOW0+1900)) run --no-notify
check "--no-notify 회차 (실패 31 분) : 알림기 호출 0 · 표식 없음 · 로그에 생략" '[ ! -s "$CALLS" ] && ! grep -q "^fail_notified=" "$T/x/state" && grep -qF "알림 생략(--no-notify) extwatch_push_fail" "$T/x/extwatch.log"'
EXTWATCH_NOW=$((NOW0+2200)) run
check "다음 notify 회차 : push_fail 1 통 · 그때 표식" '[ "$(nev extwatch_push_fail)" = 1 ] && grep -q "^fail_notified=1$" "$T/x/state"'
reset; setcell J2 5; NOW0=$(date +%s); EXTWATCH_NOW=$NOW0 run
EXTWATCH_NOW=$((NOW0+2460)) run --no-notify
check "--no-notify 회차 (gs 41 분) : 호출 0 · gs_stale_active 없음" '[ ! -s "$CALLS" ] && ! grep -q "^gs_stale_active=1$" "$T/x/state"'
EXTWATCH_NOW=$((NOW0+2760)) run
check "다음 notify 회차 : gs_stale 1 통" '[ "$(nev extwatch_gs_stale)" = 1 ] && grep -q "^gs_stale_active=1$" "$T/x/state"'
reset; setcell J2 5; NOW0=$(date +%s); EXTWATCH_NOW=$NOW0 run
NOTIFY_RC=7 EXTWATCH_NOW=$((NOW0+2460)) run
check "gs_stale 알림 실패 : gs_stale_active 안 남김" '[ "$(nev extwatch_gs_stale)" = 1 ] && ! grep -q "^gs_stale_active=1$" "$T/x/state"'
EXTWATCH_NOW=$((NOW0+2760)) run
check "다음 회차 다시 · 그때 표식" '[ "$(nev extwatch_gs_stale)" = 2 ] && grep -q "^gs_stale_active=1$" "$T/x/state"'
check "시간 예산 : 구글 + 알림 < 래퍼 timeout (파이썬 상수 = 래퍼 값)" 'python3 -c "
import sys,re;sys.path.insert(0,\"$DIR/tools/extwatch\");import extwatch_push as e
w=int(re.search(r\"EXTWATCH_WRAPPER_TIMEOUT:-(\d+)\",open(\"$EW\").read()).group(1))
assert e.GOOGLE_BUDGET_S+e.NOTIFY_BUDGET_S+10<=e.WRAPPER_TIMEOUT_S==w,(e.GOOGLE_BUDGET_S,e.NOTIFY_BUDGET_S,e.WRAPPER_TIMEOUT_S,w)"'
reset; python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["sleep"]=30;json.dump(d,open(sys.argv[1],"w"))' "$SHEET"
EXTWATCH_WRAPPER_TIMEOUT=3 run
check "회차 시간 초과 (매달린 구글) : rc 0 · 실패 1 로 셈 · 로그 두 줄" '[ "$(rc)" = 0 ] && grep -q "^fail_count=1$" "$T/x/state" && grep -q "회차 시간 초과" "$T/x/extwatch.log" && grep -q "TimeoutError (래퍼" "$T/x/extwatch.log"'
python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["sleep"]=0;json.dump(d,open(sys.argv[1],"w"))' "$SHEET"
NOW0=$(date +%s); for i in 600 1200 1800 2400; do python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["sleep"]=30;json.dump(d,open(sys.argv[1],"w"))' "$SHEET"; EXTWATCH_NOW=$((NOW0+i)) EXTWATCH_WRAPPER_TIMEOUT=3 run; done
check "시간 초과가 30 분 넘게 이어지면 push_fail" '[ "$(nev extwatch_push_fail)" = 1 ] && grep -q "TimeoutError" "$CALLS"'

echo "[6c] 원시 값으로 읽는다 (B3) : 13 자리 ms 가 '화면 값' 으로는 지수 표기"
reset; NOW0=$(date +%s); G=1798000000000
for i in 0 600 1200 1800 2400 3000; do setcell J2 $((G+i*1000)); EXTWATCH_NOW=$((NOW0+i)) run; done
check "J2 가 10 분마다 바뀌면 50 분 동안 gs_stale 없음" '[ ! -s "$CALLS" ] && grep -q "^gs_seen_value=1798003000000$" "$T/x/state"'

echo "[7] 서로 감시 : 구글 쪽 확인(J2)"
reset; NOW0=$(date +%s)
EXTWATCH_NOW=$NOW0 run; EXTWATCH_NOW=$((NOW0+7200)) run
check "한 번도 못 봤으면 (J2 빈칸, 2 시간) 알리지 않는다" '[ ! -s "$CALLS" ]'
setcell J2 1000; EXTWATCH_NOW=$((NOW0+7500)) run
check "처음 본 값은 알림 없이 기억" '[ ! -s "$CALLS" ] && grep -q "^gs_seen_value=1000$" "$T/x/state"'
EXTWATCH_NOW=$((NOW0+7500+1800)) run
check "30 분 안 바뀜 : 아직 없음" '[ ! -s "$CALLS" ]'
EXTWATCH_NOW=$((NOW0+7500+2460)) run
check "41 분 : extwatch_gs_stale 한 번" '[ "$(nev extwatch_gs_stale)" = 1 ]'
EXTWATCH_NOW=$((NOW0+7500+3600*5)) run
check "5 시간 뒤 : 재알림 억제" '[ "$(nev extwatch_gs_stale)" = 1 ]'
EXTWATCH_NOW=$((NOW0+7500+3600*25)) run
check "25 시간 뒤 : 재알림 1 (합 2)" '[ "$(nev extwatch_gs_stale)" = 2 ]'
setcell J2 2000; EXTWATCH_NOW=$((NOW0+7500+3600*25+300)) run
check "다시 바뀜 : extwatch_gs_ok 한 번" '[ "$(nev extwatch_gs_ok)" = 1 ]'
EXTWATCH_NOW=$((NOW0+7500+3600*25+600)) run
check "그 뒤 조용" '[ "$(nev extwatch_gs_ok)" = 1 ] && [ "$(nev extwatch_gs_stale)" = 2 ]'
check "두 시계 차이에 안 기댄다 : J2 값이 PC 시각보다 1 년 뒤여도 바뀌기만 하면 정상" '
   setcell J2 99999999999999; EXTWATCH_NOW=$((NOW0+7500+3600*25+900)) run; [ "$(nev extwatch_gs_stale)" = 2 ]'
check "알림 자리가 기록기였다 (가짜가 불렸다)" '[ -s "$CALLS" ] && ! grep -q "extwatch" "$T/daq-notify.log" 2>/dev/null'
check "--no-notify : 기록기 안 불림 · 로그에 생략" '
   reset; setcell J2 5; EXTWATCH_NOW=$NOW0 run; EXTWATCH_NOW=$((NOW0+3000)) run --no-notify; [ ! -s "$CALLS" ] && grep -q "알림 생략" "$T/x/extwatch.log"'

echo "[8] 잠금 · cron 환경 · 실제 쓰기 거부 · --install-cron · --init"
reset; mkdir -p "$T/x"; exec 8>"$T/x/.lock"; flock -n 8
run
check "잠금이 잡혀 있으면 건너뛴다 (rc 0 · 호출 0)" '[ "$(rc)" = 0 ] && [ "$(ncalls)" = 0 ] && grep -q SKIP "$T/x/extwatch.log"'
exec 8>&-
env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin" PYTHONPATH="$T/fakepy" FAKE_GSPREAD_MARK="$T/gspread.imported" DAQ_OPS_MARK="$DAQ_OPS_MARK" \
   NETSYNC_STATE="$NETSYNC_STATE" EXTWATCH_NOTIFY="$EXTWATCH_NOTIFY" EXTWATCH_DIR="$EXTWATCH_DIR" EXTWATCH_PARAMS="$P" EXTWATCH_SUMMARY="$EXTWATCH_SUMMARY" \
   EXTWATCH_FAKE_SHEET="$SHEET" bash -c "cd / && $EW" > "$T/out" 2>&1; echo $? > "$T/rc"
check "env -i · cd / : rc 0 · 썼다" '[ "$(rc)" = 0 ] && [[ "$(cell A2)" =~ ^[0-9]+$ ]]'
env -i PATH="$T/bin:/usr/bin:/bin" DAQ_OPS_MARK="$DAQ_OPS_MARK" EXTWATCH_DIR="$EXTWATCH_DIR" EXTWATCH_PARAMS="$P" EXTWATCH_SUMMARY="$EXTWATCH_SUMMARY" \
   EXTWATCH_FAKE_SHEET="$SHEET" bash -c "cd / && $EW --status" > "$T/out" 2>&1; echo $? > "$T/rc"
check "HOME 도 없는 env -i --status : rc 0" '[ "$(rc)" = 0 ] && grep -qF "마지막 성공" "$T/out"'
reset; "$EW" > "$T/out" 2>&1; echo $? > "$T/rc"          # 가짜 백엔드 없음 + 운영 아님
check "운영 사본이 아니면 실제 구글 쓰기 거부 (cron 회차 rc 0 · gspread import 없음 · 로그)" '[ "$(rc)" = 0 ] && [ ! -e "$T/gspread.imported" ] && grep -q REFUSE "$T/x/extwatch.log"'
echo "$DIR" > "$T/ops-mark.self"
DAQ_OPS_MARK=$T/ops-mark.self RENE_SHEETS_SA=/nonexistent HOME=$T "$EW" > "$T/out" 2>&1; echo $? > "$T/rc"
check "운영 사본 · 자격증명 없음 (회차) : rc 0 · 실패로 셈 · 로그" '[ "$(rc)" = 0 ] && grep -q "^fail_count=1$" "$T/x/state" && grep -q "CredsMissing" "$T/x/extwatch.log"'
NOW0=$(date +%s); for i in 600 1200 1900; do DAQ_OPS_MARK=$T/ops-mark.self RENE_SHEETS_SA=/nonexistent HOME=$T EXTWATCH_NOW=$((NOW0+i)) "$EW" > "$T/out" 2>&1; done
check "자격증명 없음이 30 분 넘게 이어지면 push_fail (사유 CredsMissing)" '[ "$(nev extwatch_push_fail)" = 1 ] && grep -q "CredsMissing" "$CALLS"'
DAQ_OPS_MARK=$T/ops-mark.self RENE_SHEETS_SA=/nonexistent HOME=$T "$EW" --init > "$T/out" 2>&1; echo $? > "$T/rc"
check "--init 은 자격증명 없음 rc 4 · 사유를 찍는다" '[ "$(rc)" = 4 ] && grep -q "자격증명" "$T/out"'
rm -f "$T/cron.txt"; "$EW" --install-cron > "$T/out" 2>&1
check "--install-cron : 운영 밖에서 거부 · crontab 안 바뀜" 'grep -q "거부" "$T/out" && [ ! -e "$T/cron.txt" ]'
EXTWATCH_OPS_DIR=$DIR "$EW" --install-cron > "$T/out" 2>&1
check "--install-cron (운영 경로로 흉내) : 한 줄 2-59/5" 'grep -qE "^2-59/5 \* \* \* \* .*/scripts/extwatch\.sh" "$T/cron.txt" && [ "$(grep -v "^#" "$T/cron.txt" | grep -c extwatch.sh)" = 1 ]'
EXTWATCH_OPS_DIR=$DIR "$EW" --install-cron > "$T/out" 2>&1
check "두 번 해도 한 줄" 'grep -q "이미" "$T/out" && [ "$(grep -v "^#" "$T/cron.txt" | grep -c extwatch.sh)" = 1 ]'
reset; python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["tabs"]={"Other":{}};json.dump(d,open(sys.argv[1],"w"))' "$SHEET"
run --init
check "--init : 탭을 만들고 머리 · 제목 · 탭 목록" '[ "$(rc)" = 0 ] && [ "$(cell A1)" = pc_epoch ] && [ "$(cell N1)" = pause ] && grep -q "heartbeat-test" "$T/out" && grep -q "DAQ_heartbeat, Other\|Other, DAQ_heartbeat" "$T/out" && grep -q "새로 만들고" "$T/out"'
run --init
check "--init 두 번째 : 이미 있어" 'grep -q "이미 있어" "$T/out"'
reset; python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));d["title"]="RENE Offline Data GoodRuns";d["tabs"]={"Y2026B":{}};json.dump(d,open(sys.argv[1],"w"))' "$SHEET"
run --init
check "--init : 제목에 heartbeat 없으면 멈춘다 (rc 6 · 탭 안 만듦)" '[ "$(rc)" = 6 ] && grep -q REFUSE "$T/out" && [ "$(python3 -c "import json;print(\",\".join(sorted(json.load(open(\"$SHEET\"))[\"tabs\"])))")" = Y2026B ]'
run --init --force-title
check "--init --force-title : 만든다" '[ "$(rc)" = 0 ] && grep -q "새로 만들고" "$T/out"'

echo "[9] Apps Script decide() (google-chrome --headless)"
CHROME=$(command -v google-chrome || command -v chromium || true)
if [ -z "$CHROME" ]; then
   echo "  SKIP chrome 없음"; SKIP=$((SKIP+1))
else
   cp "$GS" "$T/hw.js"
   check "@OnlyCurrentDoc 가 맨 위" '[ "$(head -1 "$GS")" = "/** @OnlyCurrentDoc */" ]'
   check "주소가 코드에 없다" '! grep -qE "[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[a-z]" "$GS"'
   cat > "$T/t.html" <<'H'
<html><body><pre id="out">pending</pre><script src="hw.js"></script><script>
var R = {}, cfg = {}, k;
for (k in EXTWATCH_CFG) cfg[k] = EXTWATCH_CFG[k];
cfg.fmt = function (ms) { return 'T' + ms; };
var M = 60000, H = 3600000, t0 = 1798000000000;
function row(a, e, f, n) { return [a, 'b', 'run 1 · running', '-', e || 'ok', (f === undefined ? 0 : f), 1, 1, '', '', '', '', '', n || '']; }
function seq(steps) {   // [[ms, row], ...] -> 메일 종류 목록 (단계별 '|')
  var p = {}, out = [], st = [];
  for (var i = 0; i < steps.length; i++) {
    var r = decide(steps[i][0], steps[i][1], p, cfg); p = r.props;
    out.push(r.mails.map(function (m) { return m.kind; }).join(',')); st.push(r.cells[2]);
  }
  return out.join('|') + ' #' + st.join('|');
}
R.normal = seq([[t0, row('100')], [t0+10*M, row('400')], [t0+20*M, row('700')], [t0+30*M, row('1000')]]);
R.stale20 = seq([[t0, row('100')], [t0+10*M, row('100')], [t0+21*M, row('100')]]);
R.stale_cont = seq([[t0, row('100')], [t0+21*M, row('100')], [t0+21*M+5*H, row('100')], [t0+21*M+6*H, row('100')]]);
R.back = seq([[t0, row('100')], [t0+21*M, row('100')], [t0+31*M, row('200')], [t0+41*M, row('500')]]);
R.empty = seq([[t0, row('')], [t0+3*H, row('')], [t0+30*H, row('')]]);
R.pause = seq([[t0, row('100')], [t0+21*M, row('100','ok',0,'정비')], [t0+7*H, row('100','ok',0,'정비')]]);
R.pause_off = seq([[t0, row('100')], [t0+21*M, row('100','ok',0,'정비')], [t0+31*M, row('100')]]);
R.relay = seq([[t0, row('100','blocked:auth')], [t0+10*M, row('200','blocked:auth')], [t0+20*M, row('300','ok')], [t0+30*M, row('400','ok')]]);
R.relay_realert = seq([[t0, row('100','blocked:queue 3 · 75 min')], [t0+5*H, row('200','blocked:queue 3 · 375 min')], [t0+6*H, row('300','blocked:queue 4 · 435 min')]]);
R.summary_old = seq([[t0, row('100','ok',29)], [t0+10*M, row('200','ok',31)], [t0+20*M, row('300','ok',5)]]);
// PC 시계가 1 시간 틀림 : A2 값(PC epoch)이 구글 시각보다 1 시간 뒤 · 앞이어도 바뀌기만 하면 오보 없음
var e0 = Math.floor(t0 / 1000) - 3600;
R.clock_behind = seq([[t0, row(String(e0))], [t0+10*M, row(String(e0+600))], [t0+20*M, row(String(e0+1200))], [t0+30*M, row(String(e0+1800))]]);
var e1 = Math.floor(t0 / 1000) + 3600;
R.clock_ahead_stuck = seq([[t0, row(String(e1))], [t0+25*M, row(String(e1))]]);
var r1 = decide(t0, row('100'), {}, cfg); var r2 = decide(t0+25*M, row('100'), r1.props, cfg);
R.stale_text = r2.mails[0].subject + ' ## ' + (r2.mails[0].body.indexOf('구글에서 직접') >= 0 ? 'direct' : 'no');
R.cells = JSON.stringify(r2.cells);
// 하루 메일 상한 : 대신 전하기가 10 분마다 켜졌다 꺼짐 (매 확인 1 통) -- 하루(KST)에 20 통에서 멎고 다음 날 되살아난다
(function () {
  var p = {}, day1 = 0, note = '', after = 0, day2 = 0, st = [];
  //  ★ KST 로는 날짜가 바뀌고 UTC 로는 같은 날인 쌍 : 12-27 17:00~23:30 KST (UTC 08:00~14:30) 다음에 12-28 00:30 KST (UTC 12-27 15:30)
  var d0 = Date.UTC(2026, 11, 28, 0, 0, 0) - 9 * H;     // 2026-12-28 00:00 KST = 12-27 15:00 UTC
  for (var i = 0; i < 40; i++) {                           // 12-27 17:00 ~ 23:30 KST
    var r = decide(d0 - 7 * H + i * 10 * M, row(String(100 + i), i % 2 ? 'ok' : 'blocked:auth'), p, cfg); p = r.props;
    day1 += r.mails.length; if (day1 === 20 && r.mails.length && !note) note = r.mails[0].body;
    if (i >= 25) after += r.mails.length; st.push(r.cells[2]);
  }
  for (var j = 0; j < 4; j++) {                            // 다음 날(KST) 00:30 부터 -- UTC 로는 아직 같은 날
    var r2 = decide(d0 + 30 * M + j * 10 * M, row(String(500 + j), j % 2 ? 'ok' : 'blocked:auth'), p, cfg); p = r2.props;
    day2 += r2.mails.length;
  }
  R.cap = day1 + '|' + (note.indexOf('오늘은 더 보내지 않습니다') >= 0 && note.indexOf('L2') >= 0 ? 'note' : 'nonote') + '|' + after + '|' + day2 + '|' + st[39];
})();
// setup() 이 트리거를 만들기 전에 requireAllScopes(FULL) 를 부르는가 (구글 서비스 흉내)
var LOGC = [];
var ScriptApp = { AuthMode: { FULL: 'FULL' },
  requireAllScopes: function (m) { LOGC.push('requireAllScopes:' + m); },
  getProjectTriggers: function () { LOGC.push('getProjectTriggers'); return []; },
  deleteTrigger: function () { LOGC.push('deleteTrigger'); },
  newTrigger: function (f) { LOGC.push('newTrigger:' + f); var b = { timeBased: function () { return b; }, everyMinutes: function (n) { LOGC.push('every:' + n); return b; }, create: function () { LOGC.push('create'); } }; return b; } };
var STORE = {};
var PropertiesService = { getScriptProperties: function () { return {
  getProperty: function (k) { return STORE[k] || null; }, setProperty: function (k, v) { STORE[k] = String(v); },
  getProperties: function () { var o = {}; for (var q in STORE) o[q] = STORE[q]; return o; } }; } };
var Session = { getEffectiveUser: function () { return { getEmail: function () { return 'owner'; } }; } };
var MailApp = { sendEmail: function (to, sub) { LOGC.push('mail:' + to); } };
var Utilities = { formatDate: function () { return 'D'; } };
var SHEETROW = ['', '', '', '', '', '', '', '', '', '', '', '', '', ''];
var SpreadsheetApp = { getActiveSpreadsheet: function () { return { getSheetByName: function () { return {
  getRange: function (r) { return { getValues: function () { return [SHEETROW]; }, setValues: function (v) { LOGC.push('set:' + r); } }; } }; } }; } };
try { setup(); } catch (e) { LOGC.push('ERR:' + e); }
R.setup_calls = LOGC.join(' ');
// 탭이 없을 때 : 트리거를 만들기 전에 뜻이 분명한 오류
var NOTAB = true, _gs = SpreadsheetApp.getActiveSpreadsheet;
SpreadsheetApp.getActiveSpreadsheet = function () { return { getSheetByName: function () { return null; } }; };
LOGC = []; try { setup(); } catch (e) { LOGC.push('ERR:' + (String(e).indexOf('extwatch.sh --init') >= 0 ? 'init' : e)); }
R.setup_notab = LOGC.join(' ');
SpreadsheetApp.getActiveSpreadsheet = _gs;
// 받는 사람이 없을 때 (MAIL_TO 없고 실행 계정 주소 빈 값)
STORE = {}; Session = { getEffectiveUser: function () { return { getEmail: function () { return ''; } }; } };
LOGC = []; try { setup(); } catch (e) { LOGC.push('ERR:' + (String(e).indexOf('MAIL_TO') >= 0 ? 'mailto' : e)); }
R.setup_noto = LOGC.join(' ');
STORE = { A_SEEN: 'x' }; LOGC = []; try { checkHeartbeat(); } catch (e) { LOGC.push('ERR:' + (String(e).indexOf('MAIL_TO') >= 0 ? 'mailto' : e)); }
R.check_noto = LOGC.join(' ') + ' #' + JSON.stringify(STORE);
document.getElementById('out').textContent = 'RESULT' + encodeURIComponent(JSON.stringify(R)) + 'END';
</script></body></html>
H
   timeout 90 "$CHROME" --headless=new --disable-gpu --no-first-run --no-default-browser-check --user-data-dir="$T/chrome-prof" \
      --dump-dom "file://$T/t.html" 2>/dev/null > "$T/dom.html"
   python3 - "$T/dom.html" > "$T/gs.tsv" <<'PYEOF'
import sys, re, json, urllib.parse
s = open(sys.argv[1], encoding="utf-8", errors="replace").read()
m = re.search(r'<pre id="out">RESULT([^<]*?)END</pre>', s)
if not m:
    print("NORESULT\t" + s[:200].replace("\n", " ")); sys.exit(0)
for k, v in json.loads(urllib.parse.unquote(m.group(1))).items():
    print("%s\t%s" % (k, v))
PYEOF
   g() { awk -F'\t' -v k="$1" '$1==k{print $2}' "$T/gs.tsv"; }
   check "chrome 결과를 읽었다" '! grep -q NORESULT "$T/gs.tsv" && [ -n "$(g normal)" ]'
   check "정상 : 메일 0 · ok" '[ "$(g normal)" = "||| #ok|ok|ok|ok" ]'
   check "20 분 넘게 무소식 : 1 통" '[ "$(g stale20)" = "||stale #ok|ok|stale" ]'
   check "계속 무소식 : 6 시간 전 0 · 뒤 1" '[ "$(g stale_cont)" = "|stale||stale #ok|stale|stale|stale" ]'
   check "돌아옴 : 1 통" '[ "$(g back)" = "|stale|back| #ok|stale|ok|ok" ]'
   check "한 번도 안 채워짐 : 0 · empty" '[ "$(g empty)" = "|| #empty|empty|empty" ]'
   check "pause : 0 · paused" '[ "$(g pause)" = "|| #ok|paused|paused" ]'
   check "pause 를 지우면 그때 1 통" '[ "$(g pause_off)" = "||stale #ok|paused|stale" ]'
   check "메일 막힘 대신 전하기 : 1 통 · 풀리면 1 통" '[ "$(g relay)" = "relay||relay_clear| #relay|relay|ok|ok" ]'
   check "대신 전하기 재알림 : 6 시간 뒤" '[ "$(g relay_realert)" = "relay||relay #relay|relay|relay" ]'
   check "요약 낡음(30 분 이상) : 1 통 · 풀리면 1 통" '[ "$(g summary_old)" = "|relay|relay_clear #ok|relay|ok" ]'
   check "PC 시계 1 시간 뒤짐 : 오보 없음" '[ "$(g clock_behind)" = "||| #ok|ok|ok|ok" ]'
   check "PC 시계 1 시간 앞섬 + 멎음 : 25 분 뒤 알린다" '[ "$(g clock_ahead_stuck)" = "|stale #ok|stale" ]'
   check "무소식 제목 접두어 · '구글에서 직접'" 'g stale_text | grep -qF "[RENE DAQ·구글] DAQ PC 에서 25 분째 소식이 없습니다 ## direct"'
   check "setup() : requireAllScopes(FULL) 가 맨 먼저 · 그 뒤 트리거 10 분 · 확인 메일 · 첫 확인" '[ "$(g setup_calls)" = "requireAllScopes:FULL getProjectTriggers newTrigger:checkHeartbeat every:10 create set:J1:N1 mail:owner set:J2:L2" ]'
   check "setup() : 탭 없음 -> 트리거 만들기 전 오류 ('--init 먼저')" '[ "$(g setup_notab)" = "requireAllScopes:FULL ERR:init" ]'
   check "setup() : 받는 사람 없음 -> 트리거 만들기 전 오류 (MAIL_TO)" '[ "$(g setup_noto)" = "requireAllScopes:FULL ERR:mailto" ]'
   check "checkHeartbeat : 받는 사람 없음 -> 오류 · 상태 안 바뀜 · 시트 안 씀" '[ "$(g check_noto)" = "ERR:mailto #{\"A_SEEN\":\"x\"}" ]'
   check "하루 메일 상한 20 : 20 통째에 안내 · 그 뒤 0 · 상태 전이는 계속 · 다음 날 되살아남" '[ "$(g cap)" = "20|note|0|4|ok" ]'
   check "checkHeartbeat 에는 requireAllScopes 가 없다" '[ "$(sed -n "/^function checkHeartbeat/,/^}/p" "$GS" | grep -c requireAllScopes)" = 0 ]'
   check "J2:L2 = [ms, 시각, 상태]" '[ "$(g cells)" = "[1798001500000,\"T1798001500000\",\"stale\"]" ]'
fi

echo "[10] 운영 자리 무접촉"
check "/Data_ssd/LOG/extwatch 그대로" '[ "$(ls -la --time-style=+%s /Data_ssd/LOG/extwatch 2>/dev/null | md5sum)" = "$OPS_X_BEFORE" ]'
check "/Data/LOG/daq-notify.log 에 extwatch 줄이 안 생겼다" '[ "$(grep -c extwatch /Data/LOG/daq-notify.log 2>/dev/null || echo none)" = "$OPS_NL_BEFORE" ]'
check "진짜 crontab 그대로" '[ "$(command crontab -l 2>/dev/null | md5sum)" != x ] && [ "$(PATH=/usr/bin:/bin crontab -l 2>/dev/null | md5sum)" = "$OPS_CRON_BEFORE" ]'
echo "PASS $PASS  FAIL $FAIL  SKIP $SKIP"
[ "$FAIL" -eq 0 ]
