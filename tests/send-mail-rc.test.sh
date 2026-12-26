#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  send_mail.py 의 종료코드 : 연결 단계 실패 = 5 (mailq-send 가 세지 않음) · 서버 거부 = 6 (센다).
#  ★ 망에 붙지 않는다. smtplib.SMTP 를 예외를 던지는 가짜로 바꿔 main() 을 부른다.
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export DAQ_OPS_MARK="$T/ops-mark.none"   # ★ 운영 표식 없음 = 예전 동작 (2026-12-27 ops-guard). 아래 [운영 아님] 에서 다른 경로를 본다
printf 'smtp_host = smtp.invalid\nsmtp_user = u@example.org\nsmtp_pass = p\nmail_to = boss@example.org\n' > "$T/p"
PASS=0; FAIL=0
case_rc() {   # $1=이름 $2=기대 rc $3=단계(connect|send) $4=python 예외 식
   python3 - "$DIR/tools/notify" "$T/p" "$3" "$4" >/dev/null 2>&1 <<'PY'
import sys, smtplib, socket, ssl
sys.path.insert(0, sys.argv[1]); import send_mail
stage, expr = sys.argv[3], sys.argv[4]
class Fake:
    def __init__(self, *a, **k):
        if stage == "connect": raise eval(expr)
    def __enter__(self): return self
    def __exit__(self, *a): return False
    def ehlo(self): pass
    def has_extn(self, n): return False
    def starttls(self, **k): pass
    def login(self, u, p): pass
    def send_message(self, m):
        if stage == "send": raise eval(expr)
smtplib.SMTP = Fake
sys.argv = ["send_mail.py", "--params", sys.argv[2], "--to", "routine", "--subject", "s"]
sys.exit(send_mail.main())
PY
   local rc=$?
   if [ "$rc" = "$2" ]; then PASS=$((PASS+1)); echo "  ok   $1 -> $rc"; else FAIL=$((FAIL+1)); echo "  FAIL $1 -> $rc (기대 $2)"; fi
}
echo "[연결 단계 = 5]"
case_rc "DNS 실패 (gaierror)"          5 connect 'socket.gaierror(-2, "Name or service not known")'
case_rc "타임아웃 (socket.timeout)"    5 connect 'socket.timeout("timed out")'
case_rc "연결 거부 (OSError)"          5 connect 'ConnectionRefusedError(111, "refused")'
case_rc "SMTPConnectError 421"         5 connect 'smtplib.SMTPConnectError(421, b"busy")'
case_rc "SMTPServerDisconnected"       5 send    'smtplib.SMTPServerDisconnected("closed")'
case_rc "TLS 오류 (ssl.SSLError)"      5 connect 'ssl.SSLError("bad handshake")'
echo "[서버 거부 = 6]"
case_rc "SMTPDataError 550"            6 send    'smtplib.SMTPDataError(550, b"5.7.1 rejected")'
case_rc "SMTPRecipientsRefused"        6 send    'smtplib.SMTPRecipientsRefused({"x@y": (550, b"no such user")})'
case_rc "SMTPSenderRefused"            6 send    'smtplib.SMTPSenderRefused(553, b"bad sender", "u@example.org")'
echo "[그 밖]"
case_rc "인증 실패 = 4"                4 send    'smtplib.SMTPAuthenticationError(535, b"bad creds")'
case_rc "보냄 = 0"                     0 none    'None'
echo "[운영 아님 = 7 (2026-12-27 ops-guard) -- 위와 같은 가짜 SMTP 로]"
echo "/nonexistent/ops-repo" > "$T/ops-mark.other"; echo "$DIR" > "$T/ops-mark.self"
DAQ_OPS_MARK="$T/ops-mark.other" case_rc "표식 = 다른 저장소 -> 안 보냄"       7 none 'None'
DAQ_OPS_MARK="$T/ops-mark.self"  case_rc "표식 = 이 저장소 -> 보냄"            0 none 'None'
DAQ_OPS_MARK="$T/ops-mark.other" DAQ_ALLOW_NONOPS=1 case_rc "DAQ_ALLOW_NONOPS=1 -> 보냄 (가짜 SMTP)" 0 none 'None'
: > "$T/ops-mark.empty"
DAQ_OPS_MARK="$T/ops-mark.empty" case_rc "빈 표식 -> 예전처럼 (fail-open)"     0 none 'None'
echo "../relative" > "$T/ops-mark.rel"
DAQ_OPS_MARK="$T/ops-mark.rel" case_rc "상대 경로 표식 -> 표식 없음 (fail-open, 3 회전)" 0 none 'None'

# ---------------------------------------------------------------------
#  가짜 SMTP 서버(127.0.0.1, TLS 없음)와 실제로 대화한다. 응답 문구는 12-08 Gmail 실측.
#  ★ Gmail 은 틀린 비밀번호에 535 를 주고, 같은 연결의 두 번째 AUTH 에서 끊는다.
#    smtplib.login() 은 PLAIN 535 뒤 LOGIN 을 또 시도해 535 가 '연결 끊김(rc 5)' 으로 가려졌다 (11-27~12-08).
# ---------------------------------------------------------------------
PW='S3cr3t-pw-zz9q'
PWB64=$(printf '%s' "$PW" | base64)
PLB64=$(printf '\0u@example.org\0%s' "$PW" | base64 -w0)
srv_case() {   # $1=이름 $2=모드 $3=기대 rc $4=출력에 있어야 할 정규식 $5=없어야 할 정규식(선택)
   local d="$T/srv-$2" port i out rc
   mkdir -p "$d"
   python3 "$DIR/tests/fixtures/fake_smtp.py" "$2" "$d/port" "$d/log" &
   local spid=$!
   for i in $(seq 1 50); do [ -s "$d/port" ] && break; sleep 0.1; done
   port=$(cat "$d/port" 2>/dev/null)
   printf 'smtp_host = 127.0.0.1\nsmtp_port = %s\nsmtp_security = plain\nsmtp_user = u@example.org\nsmtp_pass = %s\nmail_to = boss@example.org\n' "$port" "$PW" > "$d/p"
   out=$(timeout 40 python3 "$DIR/tools/notify/send_mail.py" --params "$d/p" --to routine --subject s 2>&1); rc=$?
   kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null
   local why=""
   [ "$rc" = "$3" ] || why="rc $rc (기대 $3)"
   printf '%s' "$out" | grep -Eq -- "$4" || why="$why / 문구에 '$4' 없음"
   [ -n "${5:-}" ] && printf '%s' "$out" | grep -Eq -- "$5" && why="$why / 문구에 '$5' 가 있다"
   case "$out" in *"$PW"*|*"$PWB64"*|*"$PLB64"*) why="$why / ★ 비밀번호가 출력에 보인다" ;; esac
   if [ -z "$why" ]; then PASS=$((PASS+1)); echo "  ok   $1 -> $rc"
   else FAIL=$((FAIL+1)); echo "  FAIL $1 :$why"; echo "       출력 : $out"; echo "       서버 : $(tr '\n' ' ' < "$d/log" 2>/dev/null)"; fi
}
echo "[가짜 SMTP 서버와 실제 대화]"
srv_case "① Gmail 형 (535 뒤 두 번째 AUTH 에서 끊음) = 인증 4"  gmail    4 '인증.*535 5\.7\.8 Username and Password not accepted'
srv_case "② 어느 AUTH 든 535 = 인증 4"                          deny     4 '인증.*535 5\.7\.8'
srv_case "③ 정상 수락 = 0"                                      ok       0 '^보냄'
srv_case "④a 접속 직후 끊김 = 연결 5 (로그인 단계 아님)"         dropconn 5 '연결'  '로그인 단계'
srv_case "④b EHLO 에서 끊김 = 연결 5 (로그인 단계 아님)"         dropehlo 5 '연결'  '로그인 단계'
srv_case "⑤ 535 없이 AUTH 도중 끊김 = 5, 로그인 단계라고 밝힌다" authdrop 5 '로그인 단계'
#  ①에서 AUTH 를 한 번만 보냈는가 (Gmail 이 두 번째에서 끊으므로)
n=$(grep -c '^AUTH' "$T/srv-gmail/log" 2>/dev/null || echo 0)
if [ "$n" = 1 ]; then PASS=$((PASS+1)); echo "  ok   ① AUTH 를 한 번만 보냈다"; else FAIL=$((FAIL+1)); echo "  FAIL ① AUTH $n 번"; fi
#  ③ 에서 실제로 DATA 까지 갔는가
if grep -q '^DATA-END' "$T/srv-ok/log" 2>/dev/null; then PASS=$((PASS+1)); echo "  ok   ③ 메일 본문까지 받았다"; else FAIL=$((FAIL+1)); echo "  FAIL ③ DATA 없음"; fi
#  --dry-run 은 접속하지 않는다
d="$T/srv-dry"; mkdir -p "$d"
python3 "$DIR/tests/fixtures/fake_smtp.py" ok "$d/port" "$d/log" & spid=$!
for i in $(seq 1 50); do [ -s "$d/port" ] && break; sleep 0.1; done
sed "s/^smtp_port = .*/smtp_port = $(cat "$d/port")/" "$T/srv-ok/p" > "$d/p"
python3 "$DIR/tools/notify/send_mail.py" --params "$d/p" --to both --subject s --dry-run >/dev/null 2>&1; rc=$?
sleep 0.3; kill "$spid" 2>/dev/null; wait "$spid" 2>/dev/null
if [ "$rc" = 0 ] && [ ! -s "$d/log" ]; then PASS=$((PASS+1)); echo "  ok   --dry-run 은 서버에 붙지 않는다"; else FAIL=$((FAIL+1)); echo "  FAIL --dry-run rc=$rc 서버 로그 : $(cat "$d/log" 2>/dev/null)"; fi
#  서버 응답에 비밀번호가 섞여 와도 지워서 찍는다
printf 'smtp_host = h.invalid\nsmtp_user = u@example.org\nsmtp_pass = %s\nmail_to = b@example.org\n' "$PW" > "$T/pw.p"
out=$(python3 - "$DIR/tools/notify" "$T/pw.p" "$PW" 2>&1 <<'PY2'
import sys, smtplib
sys.path.insert(0, sys.argv[1]); import send_mail
pw = sys.argv[3]
class Fake:
    def __init__(self, *a, **k): pass
    def __enter__(self): return self
    def __exit__(self, *a): return False
    def ehlo(self): pass
    def starttls(self, **k): pass
    def has_extn(self, n): return False
    def login(self, u, p): raise smtplib.SMTPAuthenticationError(535, ("bad " + pw).encode())
smtplib.SMTP = Fake
sys.argv = ["send_mail.py", "--params", sys.argv[2], "--subject", "s"]
sys.exit(send_mail.main())
PY2
); rc=$?
case "$out" in *"$PW"*) FAIL=$((FAIL+1)); echo "  FAIL 비밀번호가 문구에 남았다 : $out" ;;
   *) if [ "$rc" = 4 ]; then PASS=$((PASS+1)); echo "  ok   서버 응답 속 비밀번호를 *** 로 지운다 (rc 4)"; else FAIL=$((FAIL+1)); echo "  FAIL rc=$rc"; fi ;; esac

echo; echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
