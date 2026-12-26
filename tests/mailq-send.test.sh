#!/bin/bash
# =====================================================================
#  mailq-send.sh 시험.
#  ★ 실제 메일은 한 통도 나가지 않는다 — 가짜 발송기로 갈아끼운다.
#    (남의 메일함으로 나가는 것이라 시험 발송을 하지 않는다는 규칙, §11.128)
# =====================================================================
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
export NETSYNC_STATE=/nonexistent/netsync.state   # 운영 netsync 의 net=down 이 시험을 막지 않게
SUT="$HERE/../scripts/mailq-send.sh"
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); printf '  ✅ %s\n' "$1"; }
bad() { FAIL=$((FAIL+1)); printf '  ❌ %s\n' "$1"; [ $# -gt 1 ] && printf '       %s\n' "$2"; }
chk() { if [ "$2" = "$3" ]; then ok "$1"; else bad "$1" "기대 '$3' / 실제 '$2'"; fi; }

setup() {                 # $1 = 가짜 발송기의 종료코드
	T=$(mktemp -d); Q="$T/MAILQ"; mkdir -p "$Q"
	export WATCHDOG_DIR="$T/watchdog"   # ★ 감시의 감시 성공 표식을 운영 자리(/Data_ssd/LOG/watchdog)에 남기지 않는다 (2026-12-27)
	export DAQ_OPS_MARK="$T/ops-mark.none"   # ★ 운영 표식(/Data/LOG/ops-repo.path)에 따라 결과가 갈리지 않게 : 없는 파일 = 예전 동작 (2026-12-27)
	export MAILQ_AUTH_STATE="$T/authfail"      # ★ 운영 /Data_ssd/LOG/mailq-send.authfail 에 닿지 않게
	export MAILQ_ALARM="$T/fake_alarm.sh"        # ★ 운영 알람에 닿지 않게
	printf '#!/bin/bash\necho "ALARM $*" >> "%s/alarm.calls"\nexit 0\n' "$T" > "$T/fake_alarm.sh"; chmod +x "$T/fake_alarm.sh"
	cat > "$T/fake_send.py" <<FAKE
#!/bin/bash
rc=$1
subj=""; to=""; bf=""
while [ \$# -gt 0 ]; do
  case "\$1" in
    --subject) subj=\$2; shift 2 ;;
    --to)      to=\$2;   shift 2 ;;
    --body-file) bf=\$2; shift 2 ;;
    *) shift ;;
  esac
done
{ echo "CALL to=\$to subject=\$subj"; echo "--body--"; cat "\$bf" 2>/dev/null; echo "--end--"; } >> "$T/calls.txt"
[ -n "\${FAKE_SLOW:-}" ] && sleep 3
exit \$rc
FAKE
	chmod +x "$T/fake_send.py"
	: > "$T/params"          # 존재하고 읽히기만 하면 된다
	touch -d '1 hour ago' "$T/params"   # 마지막 시도보다 새로우면 인증 재시도 간격을 건너뛴다 (15e)
	: > "$T/calls.txt"
}
teardown() { [ -n "${T:-}" ] && rm -rf "$T"; }

mkmail() {                # 이름  제목  수신자  본문...
	local n=$1 s=$2 w=$3; shift 3
	{ echo "subject: $s"; echo "to: $w"; echo "body:"; printf '%s\n' "$@"; } > "$Q/$n.mail"
}

run_sut() {
	MAILQ_DIR="$Q" MAILQ_PARAMS="$T/params" MAILQ_SENDER="$T/fake_send.py" \
	MAILQ_LOG="$T/mailq.log" MAILQ_LOCK="$T/.mailq.lock" MAILQ_REQUIRE_MOUNT="${REQ:-}" \
	bash "$SUT" "$@" > "$T/out.txt" 2>&1
	RC=$?
}
nq()   { find "$Q" -maxdepth 1 -name '*.mail'    2>/dev/null | wc -l; }
nsent(){ find "$Q/sent"   -maxdepth 1 -name '*.mail' 2>/dev/null | wc -l; }
nfail(){ find "$Q/failed" -maxdepth 1 -name '*.mail' 2>/dev/null | wc -l; }
ncall(){ grep -c '^CALL ' "$T/calls.txt" 2>/dev/null || true; }

echo "=========================================================="
echo "  mailq-send.sh 시험"
echo "=========================================================="

echo ""; echo "[1] 큐를 비우고 sent/ 로 옮긴다"
setup 0
mkmail a "백업 완료" routine "본문 첫 줄" "둘째 줄"
mkmail b "하드 교체" routine "다른 본문"
run_sut
chk "종료코드 0" "$RC" "0"
chk "발송 호출 2회" "$(ncall)" "2"
chk "큐가 비었다" "$(nq)" "0"
chk "sent/ 에 2 통" "$(nsent)" "2"
teardown

echo ""; echo "[2] 제목·수신자·본문을 정확히 갈라 넘긴다 (본문에 subject:/body: 가 있어도)"
setup 0
mkmail a "제목 한 줄" expert "본문 시작" "subject: 이건 본문이다" "body:" "끝 줄"
run_sut
if grep -q '^CALL to=expert subject=제목 한 줄$' "$T/calls.txt"; then ok "제목과 수신자"
else bad "제목/수신자가 어긋났다" "$(head -1 "$T/calls.txt")"; fi
BODY=$(sed -n '/^--body--$/,/^--end--$/p' "$T/calls.txt" | sed '1d;$d')
EXP=$(printf '본문 시작\nsubject: 이건 본문이다\nbody:\n끝 줄')
if [ "$BODY" = "$EXP" ]; then ok "본문이 한 글자도 다르지 않다"
else bad "본문이 어긋났다" "$(echo "$BODY" | tr '\n' '|')"; fi
teardown

echo ""; echo "[3] 발송 실패는 큐에 남기고 다음 회차에 다시 시도한다"
setup 6   # ★ 7 은 2026-12-27 부터 "운영 사본 아님" (세지 않음). 세는 실패는 6
mkmail a "실패할 것" routine "본문"
run_sut
chk "종료코드 0 (죽지 않는다)" "$RC" "0"
chk "큐에 그대로" "$(nq)" "1"
chk "sent 없음" "$(nsent)" "0"
chk "시도 횟수 1" "$(cat "$Q"/a.try 2>/dev/null || echo -)" "1"
run_sut; run_sut
chk "시도 횟수 3" "$(cat "$Q"/a.try 2>/dev/null || echo -)" "3"
chk "아직 포기하지 않았다" "$(nq)" "1"
run_sut; run_sut
chk "5회에서 failed/ 로" "$(nfail)" "1"
chk "큐에서 빠졌다" "$(nq)" "0"
teardown

echo ""; echo "[4] 실패했다가 성공하면 sent/ 로 간다"
setup 6   # (7 -> 6, 위와 같은 이유)
mkmail a "나중에 성공" routine "본문"
run_sut
chk "일단 실패로 남았다" "$(nq)" "1"
rm -f "$T/fake_send.py"; setup_rc=0
printf '#!/bin/bash\nexit 0\n' > "$T/fake_send.py"; chmod +x "$T/fake_send.py"
run_sut
chk "이번엔 보냈다" "$(nsent)" "1"
chk "큐가 비었다" "$(nq)" "0"
teardown

echo ""; echo "[5] 보내다 죽어 남은 .sending 을 되살린다"
setup 0
mkmail a "되살릴 것" routine "본문"
mv "$Q/a.mail" "$Q/a.sending"
touch -d '2 hours ago' "$Q/a.sending"
run_sut
chk "되살려 보냈다" "$(nsent)" "1"
if grep -q '되살림' "$T/mailq.log"; then ok "되살렸다고 로그에 남긴다"
else bad "로그가 없다"; fi
teardown

echo ""; echo "[6] 갓 만들어진 .sending 은 건드리지 않는다 (다른 회차가 보내는 중)"
setup 0
mkmail a "보내는 중" routine "본문"
mv "$Q/a.mail" "$Q/a.sending"      # mtime = 지금
run_sut
chk "손대지 않았다" "$(ncall)" "0"
chk ".sending 그대로" "$(find "$Q" -maxdepth 1 -name '*.sending' | wc -l)" "1"
teardown

echo ""; echo "[7] 요구한 마운트가 없으면 조용히 물러난다 (큐를 건드리지 않는다)"
setup 0
mkmail a "나중에" routine "본문"
REQ="/definitely/not/a/mountpoint" run_sut
chk "종료코드 0" "$RC" "0"
chk "보내지 않았다" "$(ncall)" "0"
chk "큐 그대로" "$(nq)" "1"
chk "화면에 아무 말도 없다" "$(wc -c < "$T/out.txt")" "0"
teardown

echo ""; echo "[8] 큐가 아예 없어도 죽지 않는다"
setup 0
rm -rf "$Q"
run_sut
chk "종료코드 0" "$RC" "0"
teardown

echo ""; echo "[9] 겹쳐 돌지 않는다 (cron 5분보다 오래 걸릴 때)"
setup 0
mkmail a "느린 것" routine "본문"
mkmail b "느린 것2" routine "본문"
( FAKE_SLOW=1 MAILQ_DIR="$Q" MAILQ_PARAMS="$T/params" MAILQ_SENDER="$T/fake_send.py" \
  MAILQ_LOG="$T/mailq.log" MAILQ_LOCK="$T/.mailq.lock" \
  bash "$SUT" >/dev/null 2>&1 ) &
BG=$!
sleep 1
run_sut
chk "둘째 회차는 종료코드 0" "$RC" "0"
chk "둘째 회차는 한 통도 안 보냈다" "$(grep -c '^CALL ' "$T/calls.txt")" "1"
wait $BG
chk "첫 회차가 둘 다 보냈다" "$(nsent)" "2"
teardown

echo ""; echo "[10] --status 는 읽기 전용이다"
setup 0
mkmail a "대기 중" routine "본문"
run_sut --status
chk "종료코드 0" "$RC" "0"
chk "보내지 않았다" "$(ncall)" "0"
chk "큐 그대로" "$(nq)" "1"
if grep -q '대기 중' "$T/out.txt"; then ok "대기 중인 제목을 보여준다"
else bad "제목이 안 보인다" "$(cat "$T/out.txt")"; fi
teardown

echo ""; echo "[11] --dry-run 은 큐를 비우지 않는다 (사람이 점검하다 알림을 지우면 안 된다)"
setup 0
mkmail a "미리보기" routine "본문"
run_sut --dry-run
chk "종료코드 0" "$RC" "0"
chk "발송기는 --dry-run 으로 호출됐다" "$(ncall)" "1"
chk "★ 큐에 그대로 남아 있다" "$(nq)" "1"
chk "sent/ 로 옮기지 않았다" "$(nsent)" "0"
chk "시도 횟수를 올리지도 않았다" "$(cat "$Q"/a.try 2>/dev/null || echo -)" "-"
teardown

echo ""; echo "[12] cron 환경(env -i)에서도 돈다"
setup 0
mkmail a "cron" routine "본문"
env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH=/usr/local/bin:/usr/bin:/bin HOME="$T" NETSYNC_STATE="$NETSYNC_STATE" \
	MAILQ_DIR="$Q" MAILQ_PARAMS="$T/params" MAILQ_SENDER="$T/fake_send.py" \
	MAILQ_LOG="$T/mailq.log" MAILQ_LOCK="$T/.mailq.lock" \
	bash "$SUT" > "$T/out.txt" 2>&1
chk "종료코드 0" "$?" "0"
chk "보냈다" "$(nsent)" "1"
teardown

echo ""; echo "[13] 한 회차 상한(--max)을 지킨다"
setup 0
for i in 1 2 3 4 5; do mkmail "m$i" "메일 $i" routine "본문"; done
run_sut --max 2
chk "2 통만 보냈다" "$(ncall)" "2"
chk "3 통이 남았다" "$(nq)" "3"
teardown

echo ""; echo "[14] 망 실패(rc 5)는 시도 횟수에 세지 않고, 그 회차는 거기서 멈춘다 (25 분 끊겨도 큐가 남는다)"
setup 5
mkmail a "망 실패 1" routine "본문"
mkmail b "망 실패 2" routine "본문"
for i in 1 2 3 4 5 6 7; do run_sut; done
chk "7 회차 뒤에도 큐에 2 통" "$(nq)" "2"
chk "failed/ 없음" "$(nfail)" "0"
chk "시도 횟수 파일 없음" "$(ls "$Q"/*.try 2>/dev/null | wc -l)" "0"
chk "회차마다 첫 통에서 멈춰 7 번만 불렀다" "$(ncall)" "7"
if grep -q '망 실패 (rc=5, 횟수에 세지 않음)' "$T/mailq.log"; then ok "로그에 망 실패라고 남긴다"; else bad "망 실패 로그 없음"; fi
teardown

echo ""; echo "[15] 인증 실패(rc 4)는 세지 않는다 -- 큐는 그대로, 상태 파일, 재시도 간격, 복구"
setup 0
L="$T/LOCALQ"; mkdir -p "$L"
#  send_mail.py 의 실제 rc 4 문구 (2026-12-08 Gmail 응답)
cat > "$T/fake_send.py" <<FAKE
#!/bin/bash
echo "CALL \$*" >> "$T/calls.txt"
rc=\$(cat "$T/rc" 2>/dev/null || echo 0)
[ "\$rc" = 4 ] && echo "SMTP 인증 실패 (로그인 거부, rc 4) : 서버 응답 '535 5.7.8 Username and Password not accepted'. config/notify.params 의 smtp_user · smtp_pass 를 확인할 것" >&2
exit \$rc
FAKE
chmod +x "$T/fake_send.py"; echo 4 > "$T/rc"
mkmail a "인증 1" routine "본문"; mkmail b "인증 2" routine "본문"
{ echo "subject: 로컬"; echo "to: routine"; echo "body:"; echo "x"; } > "$L/l1.mail"
run2() { MAILQ_DIRS="$Q $L" MAILQ_PARAMS="$T/params" MAILQ_SENDER="$T/fake_send.py" \
         MAILQ_LOG="$T/mailq.log" MAILQ_LOCK="$T/.mailq.lock" bash "$SUT" "$@" > "$T/out.txt" 2>&1; }
age() { sed -i "s/^last=.*/last=$(( $(date +%s) - $1 ))/" "$MAILQ_AUTH_STATE"; }
run2
chk "한 통만 불렀다 (그 회차 멈춤)"            "$(ncall)" "1"
chk "큐 2 통 그대로"                            "$(nq)" "2"
chk "다른 큐도 시도하지 않았다"                 "$(ls "$L"/*.mail | wc -l)/$(find "$L/sent" -name '*.mail' 2>/dev/null | wc -l)" "1/0"
chk ".try 없음 (세지 않는다)"                   "$(ls "$Q"/*.try 2>/dev/null | wc -l)" "0"
chk "failed/ 없음"                              "$(nfail)" "0"
chk "상태 파일 count=1"                         "$(sed -n 's/^count=//p' "$MAILQ_AUTH_STATE" 2>/dev/null)" "1"
chk "상태 파일에 서버 응답 한 줄"               "$(sed -n 's/^reply=//p' "$MAILQ_AUTH_STATE" 2>/dev/null)" "535 5.7.8 Username and Password not accepted"
if grep -q '★ 인증 실패 시작' "$T/mailq.log"; then ok "로그 : 인증 실패 시작"; else bad "로그에 시작 줄 없음" "$(tail -3 "$T/mailq.log")"; fi
chk ".sending.out 찌꺼기 없음"                  "$(ls "$Q" | grep -c '\.out$')" "0"
nl=$(wc -l < "$T/mailq.log")
run2; run2
chk "30 분 안에는 다시 로그인하지 않는다"        "$(ncall)" "1"
chk "그동안 로그도 안 쌓는다 (5 분마다 같은 줄 금지)" "$(wc -l < "$T/mailq.log")" "$nl"
age 1900; run2
chk "30 분이 지나면 다시 시도"                  "$(ncall)" "2"
chk "count=2"                                   "$(sed -n 's/^count=//p' "$MAILQ_AUTH_STATE")" "2"
if grep -q '인증 실패 계속 (2회째' "$T/mailq.log"; then ok "로그 : 계속 (2회째)"; else bad "계속 줄 없음"; fi
for i in 1 2 3 4 5 6; do age 1900; run2; done
chk "8 회 실패 뒤에도 failed/ 0"                "$(nfail)" "0"
chk "8 회 실패 뒤에도 큐 2 통"                  "$(nq)" "2"
chk "알람은 기본 꺼짐"                          "$(cat "$T/alarm.calls" 2>/dev/null | wc -l)" "0"
sum=$(md5sum < "$MAILQ_AUTH_STATE")
out=$(MAILQ_DIRS="$Q $L" MAILQ_LOG="$T/mailq.log" bash "$SUT" --status 2>&1)
if printf '%s' "$out" | grep -q '★ 메일 인증 실패 .* 시간 .* 분째 — 알림 메일이 나가지 않는다. config/notify.params 의 smtp_pass(앱 비밀번호) 확인'; then ok "--status 에 ★ 줄"; else bad "--status ★ 줄 없음" "$out"; fi
chk "--status 는 상태 파일을 바꾸지 않는다"     "$(md5sum < "$MAILQ_AUTH_STATE")" "$sum"
#  --dry-run 은 상태 파일을 건드리지 않고 간격도 무시해 미리보기만
rm -f "$MAILQ_AUTH_STATE"; run2 --dry-run
chk "--dry-run 은 상태 파일을 만들지 않는다"    "$([ -e "$MAILQ_AUTH_STATE" ] && echo 있음 || echo 없음)" "없음"
chk "--dry-run 뒤 큐 그대로"                    "$(nq)" "2"
#  복구
echo 4 > "$T/rc"; run2; echo 0 > "$T/rc"; age 1900
run2
chk "복구 : 상태 파일이 지워졌다"               "$([ -e "$MAILQ_AUTH_STATE" ] && echo 있음 || echo 없음)" "없음"
chk "복구 : 두 큐 다 나갔다"                    "$(nsent)/$(find "$L/sent" -name '*.mail' | wc -l)" "2/1"
if grep -Eq '인증 복구 \([0-9]+ 시간 [0-9]+ 분, 밀린 3 통\)' "$T/mailq.log"; then ok "로그 : 인증 복구 (밀린 3 통)"; else bad "복구 줄" "$(grep 복구 "$T/mailq.log")"; fi
teardown

echo ""; echo "[15b] mail_auth_alarm = 1 이면 인증 실패 구간에 알람 한 번 · mail_auth_retry_min 은 params 에서"
setup 4
printf 'mail_auth_alarm = 1   # 시험\nmail_auth_retry_min = 5\n' > "$T/params"
touch -d '1 hour ago' "$T/params"          # 설정 변경으로 간격을 건너뛰는 규칙(15e)이 끼지 않게
mkmail a "인증" routine "본문"
run_sut
chk "알람 한 번"                                "$(grep -c '^ALARM --params .* --raise mail_auth' "$T/alarm.calls" 2>/dev/null)" "1"
sed -i "s/^last=.*/last=$(( $(date +%s) - 240 ))/" "$MAILQ_AUTH_STATE"; run_sut
chk "4 분 뒤 : 아직 (retry 5 분)"               "$(ncall)" "1"
sed -i "s/^last=.*/last=$(( $(date +%s) - 360 ))/" "$MAILQ_AUTH_STATE"; run_sut
chk "6 분 뒤 : 다시 시도"                       "$(ncall)" "2"
chk "그래도 알람은 한 번뿐"                     "$(wc -l < "$T/alarm.calls")" "1"
chk "상태 alarmed=1"                            "$(sed -n 's/^alarmed=//p' "$MAILQ_AUTH_STATE")" "1"
teardown

echo ""; echo "[15d] 알람이 백그라운드 자식을 남겨도 mailq-send 잠금을 쥐지 않는다 (실물 daq-alarm.sh 는 setsid --loop & 를 띄운다)"
setup 4
printf 'mail_auth_alarm = 1\n' > "$T/params"
touch -d '1 hour ago' "$T/params"
cat > "$T/fake_alarm.sh" <<FA
#!/bin/bash
echo "ALARM \$*" >> "$T/alarm.calls"
setsid sleep 20 >/dev/null 2>&1 &
echo \$! > "$T/alarm.child"
exit 0
FA
chmod +x "$T/fake_alarm.sh"
mkmail a "인증" routine "본문"
run_sut
chk "알람 불림" "$(wc -l < "$T/alarm.calls" 2>/dev/null)" "1"
cp "$T/fake_send.py" "$T/fs4"; sed -i 's/^rc=4$/rc=0/' "$T/fake_send.py"
rm -f "$MAILQ_AUTH_STATE"
run_sut
chk "알람 자식이 살아 있는 동안에도 다음 회차가 잠금을 얻어 보냈다" "$(nsent)" "1"
chk "그때 알람 자식은 아직 살아 있었다" "$(kill -0 "$(cat "$T/alarm.child" 2>/dev/null)" 2>/dev/null && echo 산다 || echo 죽음)" "산다"
kill "$(cat "$T/alarm.child" 2>/dev/null)" 2>/dev/null
teardown

echo ""; echo "[15e] 설정 파일을 고치면 간격을 기다리지 않는다 · 손으로 돌리면 물러나는 이유를 stderr 에 · --status 에 다음 재시도"
setup 4
mkmail a "인증" routine "본문"
touch -d '1 hour ago' "$T/params"
run_sut
chk "첫 시도" "$(ncall)" "1"
run_sut
chk "간격 안 : 다시 안 한다" "$(ncall)" "1"
out=$(MAILQ_DIR="$Q" MAILQ_LOG="$T/mailq.log" bash "$SUT" --status 2>&1)
nx=$(date -d @$(( $(sed -n 's/^last=//p' "$MAILQ_AUTH_STATE") + 1800 )) '+%m-%d %H:%M')
if printf '%s' "$out" | grep -F '★ 메일 인증 실패' | grep -qF "· 다음 자동 재시도 $nx"; then ok "--status ★ 줄에 다음 재시도 $nx"; else bad "--status 다음 재시도" "$out"; fi
if printf '%s' "$out" | grep -q 'MAILQ_AUTH_RETRY_MIN=0 scripts/mailq-send.sh'; then ok "--status 에 지금 시도하는 법"; else bad "지금 시도 안내 없음"; fi
#  tty 에서 손으로 : stderr 에 한 줄 (script 로 가짜 tty)
tt=$(MAILQ_DIR="$Q" MAILQ_PARAMS="$T/params" MAILQ_SENDER="$T/fake_send.py" MAILQ_LOG="$T/mailq.log" MAILQ_LOCK="$T/.mailq.lock" \
     MAILQ_AUTH_STATE="$MAILQ_AUTH_STATE" script -qec "bash $SUT" /dev/null 2>&1)
if printf '%s' "$tt" | grep -q '인증 실패 대기 중 — 다음 시도 [0-9][0-9]:[0-9][0-9]. 지금 시도하려면 MAILQ_AUTH_RETRY_MIN=0'; then ok "tty : 대기 이유 한 줄"; else bad "tty 안내 없음" "$tt"; fi
chk "그래도 보내지는 않았다" "$(ncall)" "1"
#  cron(tty 아님) 은 조용
run_sut
chk "tty 아니면 출력 없음" "$(wc -c < "$T/out.txt")" "0"
#  비밀번호를 고쳤다 (params mtime 이 마지막 시도보다 새롭다)
sleep 1; touch "$T/params"; sed -i 's/^rc=4$/rc=0/' "$T/fake_send.py"
run_sut
chk "설정을 고치면 바로 다시 시도해 보냈다" "$(nsent)" "1"
chk "상태 파일 지워짐" "$([ -e "$MAILQ_AUTH_STATE" ] && echo 있음 || echo 없음)" "없음"
if grep -q '설정 파일이 마지막 시도 뒤에 바뀌었다' "$T/mailq.log"; then ok "로그 : 설정 변경으로 바로 시도"; else bad "설정 변경 로그 없음"; fi
teardown

echo ""; echo "[15f] 4xx(454) 는 일시 거부로 가른다 · 깨진 시각은 새로 쓴다"
setup 0
cat > "$T/fake_send.py" <<FAKE
#!/bin/bash
echo "CALL 454" >> "$T/calls.txt"
echo "SMTP 인증 실패 (로그인 거부, rc 4) : 서버 응답 '454 4.7.0 Too many login attempts, please try again later'." >&2
exit 4
FAKE
chmod +x "$T/fake_send.py"
mkmail a "인증" routine "본문"
run_sut
if grep -F '★ 인증 실패 시작' "$T/mailq.log" | grep -F '454 4.7.0' | grep -qF '일시 거부'; then ok "로그 : 454 는 일시 거부"; else bad "454 로그" "$(tail -2 "$T/mailq.log")"; fi
if grep -q '454.*smtp_pass' "$T/mailq.log"; then bad "454 인데 smtp_pass 확인 문구"; else ok "454 에는 smtp_pass 확인 문구가 없다"; fi
out=$(MAILQ_DIR="$Q" MAILQ_LOG="$T/mailq.log" bash "$SUT" --status 2>&1)
if printf '%s' "$out" | grep -q '★ 메일 로그인 일시 거부 0 시간 0 분째 — 서버가 잠시 받지 않는다'; then ok "--status : 일시 거부"; else bad "--status 454" "$out"; fi
#  깨진 시각 : first 가 1970, last 가 미래
printf 'first=5\nlast=%s\ncount=9\nalarmed=0\nreply=535 x\n' "$(( $(date +%s) + 86400 ))" > "$MAILQ_AUTH_STATE"
out=$(MAILQ_DIR="$Q" MAILQ_LOG="$T/mailq.log" bash "$SUT" --status 2>&1)
if printf '%s' "$out" | grep -q '시작 시각 기록이 깨졌다'; then ok "--status : 깨진 시각을 수십 년으로 찍지 않는다"; else bad "깨진 시각 status" "$out"; fi
run_sut
chk "미래 last 에 막히지 않고 시도했다" "$(ncall)" "2"
chk "새로 썼다 count=1" "$(sed -n 's/^count=//p' "$MAILQ_AUTH_STATE")" "1"
f=$(sed -n 's/^first=//p' "$MAILQ_AUTH_STATE"); chk "first 가 지금 근처" "$(( $(date +%s) - f < 60 ))" "1"
teardown

echo ""; echo "[15c] cron 환경 (env -i, cd /) 에서 --status · --dry-run"
setup 0
mkmail a "크론" routine "본문"
printf 'first=%s\nlast=%s\ncount=3\nalarmed=0\nreply=535 x\n' "$(( $(date +%s) - 7300 ))" "$(date +%s)" > "$MAILQ_AUTH_STATE"
out=$(cd / && env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH=/usr/bin:/bin HOME="$T" MAILQ_DIR="$Q" MAILQ_AUTH_STATE="$MAILQ_AUTH_STATE" MAILQ_LOG="$T/mailq.log" NETSYNC_STATE=/nonexistent bash "$SUT" --status 2>&1); rc=$?
chk "--status rc 0" "$rc" "0"
if printf '%s' "$out" | grep -q '★ 메일 인증 실패 2 시간 1 분째'; then ok "cron 환경 --status ★ 2 시간째"; else bad "cron --status" "$out"; fi
out=$(cd / && env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH=/usr/bin:/bin HOME="$T" MAILQ_DIR="$Q" MAILQ_PARAMS="$T/params" MAILQ_SENDER="$T/fake_send.py" MAILQ_AUTH_STATE="$MAILQ_AUTH_STATE" MAILQ_LOG="$T/mailq.log" MAILQ_LOCK="$T/.l" NETSYNC_STATE=/nonexistent bash "$SUT" --dry-run 2>&1); rc=$?
chk "--dry-run rc 0" "$rc" "0"
chk "cron 환경 --dry-run 이 발송기를 불렀다" "$(ncall)" "1"
teardown

echo ""; echo "[16] to: both 를 그대로 넘긴다 (daq-notify 의 로컬 큐가 쓴다)"
setup 0
mkmail a "둘 다" both "본문"
run_sut
if grep -q '^CALL to=both subject=둘 다$' "$T/calls.txt"; then ok "both 로 보냈다"; else bad "수신자" "$(head -1 "$T/calls.txt")"; fi
teardown

echo ""; echo "[17] 두 큐 : /scratch 쪽 큐가 없거나 빠져 있어도 로컬 큐는 보낸다"
setup 0
L="$T/LOCALQ"; mkdir -p "$L"
{ echo "subject: 로컬"; echo "to: routine"; echo "body:"; echo "x"; } > "$L/l1.mail"
mkmail a "원격" routine "본문"
MAILQ_DIRS="/scratch/__no_such__/MAILQ $L" MAILQ_PARAMS="$T/params" MAILQ_SENDER="$T/fake_send.py" \
MAILQ_LOG="$T/mailq.log" MAILQ_LOCK="$T/.mailq.lock" bash "$SUT" >/dev/null 2>&1
chk "로컬 큐를 보냈다" "$(find "$L/sent" -name '*.mail' | wc -l)" "1"
chk "한 통만 불렀다" "$(ncall)" "1"
MAILQ_DIRS="$Q $L" MAILQ_PARAMS="$T/params" MAILQ_SENDER="$T/fake_send.py" \
MAILQ_LOG="$T/mailq.log" MAILQ_LOCK="$T/.mailq.lock" bash "$SUT" >/dev/null 2>&1
chk "마운트 요구 없는 두 큐면 둘째 큐도 보낸다" "$(nsent)" "1"
out=$(MAILQ_DIRS="$Q $L" MAILQ_LOG="$T/mailq.log" bash "$SUT" --status 2>&1)
if printf '%s' "$out" | grep -q "큐      : $L"; then ok "--status 가 두 큐를 보인다"; else bad "--status" "$out"; fi
teardown

echo ""; echo "[18] 큐 상한 : 넘치면 오래된 것부터 failed/"
setup 0
for i in 01 02 03 04 05; do mkmail "m$i" "메일 $i" routine "본문"; done
MAILQ_CAP=3 run_sut --max 0
chk "넘친 2 통이 failed/" "$(nfail)" "2"
chk "오래된 것이 갔다" "$(ls "$Q/failed" | tr '\n' ' ')" "m01.mail m02.mail "
chk "3 통 남았다" "$(nq)" "3"
teardown

echo ""; echo "[19] netsync 가 망 단절이라고 적어 두었으면 보내지 않는다 · 상태가 오래됐으면 보낸다"
setup 0
mkmail a "단절 중" routine "본문"
echo "net=down" > "$T/netsync.state"
NETSYNC_STATE="$T/netsync.state" run_sut
chk "보내지 않았다" "$(ncall)" "0"
chk "큐 그대로" "$(nq)" "1"
touch -d '1 hour ago' "$T/netsync.state"
NETSYNC_STATE="$T/netsync.state" run_sut
chk "오래된 down 은 믿지 않고 보냈다" "$(nsent)" "1"
teardown

echo ""; echo "[20] 서버가 거부하는 메일(rc 6) 한 통이 큐를 막지 않는다 -- 뒤의 정상 3 통이 나가고, 그 한 통은 5 회 뒤 failed/"
setup 0
cat > "$T/fake_send.py" <<FAKE
#!/bin/bash
subj=""; while [ \$# -gt 0 ]; do case "\$1" in --subject) subj=\$2; shift 2 ;; *) shift ;; esac; done
echo "CALL subject=\$subj" >> "$T/calls.txt"
case "\$subj" in *poison*) exit 6 ;; esac
exit 0
FAKE
chmod +x "$T/fake_send.py"
mkmail a0 "poison 550" routine "본문"
mkmail a1 "정상 1" routine "본문"; mkmail a2 "정상 2" routine "본문"; mkmail a3 "정상 3" routine "본문"
run_sut
chk "첫 회차에 정상 3 통이 나갔다" "$(nsent)" "3"
chk "poison 은 큐에 남고 1 회로 셌다" "$(cat "$Q"/a0.try 2>/dev/null || echo -)" "1"
for i in 2 3 4 5; do run_sut; done
chk "5 회 뒤 poison 은 failed/" "$(nfail)" "1"
chk "큐가 비었다" "$(nq)" "0"
teardown

echo ""; echo "[wd] 성공 표식은 잠금을 얻은 회차에만 (망 단절 분기 포함, 3 회전)"
setup 0
mkmail w1 "잠금 시험" routine "본문"
mkdir -p "$WATCHDOG_DIR"; touch -d '2 hours ago' "$WATCHDOG_DIR/mailq-send.ok"; m0=$(stat -c %Y "$WATCHDOG_DIR/mailq-send.ok")
printf 'net=down\nnet_since=%s\nupdated=%s\n' "$(date +%s)" "$(date +%s)" > "$T/netsync.state"
exec 7>"$T/.mailq.lock"; flock -n 7
NETSYNC_STATE=$T/netsync.state run_sut
chk "잠금 중 (망 단절) : 표식 그대로"       "$(stat -c %Y "$WATCHDOG_DIR/mailq-send.ok")" "$m0"
run_sut
chk "잠금 중 (보통) : 표식 그대로"          "$(stat -c %Y "$WATCHDOG_DIR/mailq-send.ok")" "$m0"
chk "잠금 중 : 보내지 않았다"               "$(ncall)" "0"
exec 7>&-
NETSYNC_STATE=$T/netsync.state run_sut
chk "잠금 풀리면 (망 단절) : 표식 갱신"     "$( [ "$(stat -c %Y "$WATCHDOG_DIR/mailq-send.ok")" -gt "$m0" ] && echo y)" "y"
chk "망 단절 : 보내지 않았다"               "$(ncall)" "0"
teardown

echo ""; echo "[ops] send_mail rc 7 (운영 사본 아님, 2026-12-27) : 세지 않고 큐에 둔 채 그 회차를 끝낸다"
setup 7
mkmail b1 "운영 아님 1" routine "본문"; mkmail b2 "운영 아님 2" routine "본문"
run_sut
chk "rc 0"                               "$RC" "0"
chk "한 통만 시도하고 멈춘다"            "$(ncall)" "1"
chk "두 통 다 큐에 남는다"               "$(nq)" "2"
chk "시도 횟수에 안 센다 (.try 없음)"    "$(ls "$Q"/*.try 2>/dev/null | wc -l)" "0"
chk "failed/ 로 안 간다"                 "$(nfail)" "0"
chk "로그에 사유"                        "$(grep -c 'rc=7' "$T/mailq.log")" "1"
teardown

echo ""
echo "=========================================================="
printf "  통과 %d · 실패 %d\n" "$PASS" "$FAIL"
echo "=========================================================="
[ "$FAIL" -eq 0 ]
