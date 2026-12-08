# ---------------------------------------------------------------------
#  mailauth-lib.sh -- 메일 인증 실패 상태 파일을 읽는 공통 함수 (2026-12-08).
#  source 해서 쓴다 : mailq-send.sh · chainwatch.sh · rcmon.sh
#
#  상태 파일은 mailq-send.sh 가 send_mail.py rc 4 (로그인 거부)를 보면 만들고,
#  다음 발송이 성공하면 지운다.  key=value 줄 :
#      first=<epoch>  last=<epoch>  count=<N>  alarmed=0|1  reply=<서버 응답 한 줄>
#  ★ 읽기만 한다. 이 파일의 함수는 상태 파일을 바꾸지 않는다.
# ---------------------------------------------------------------------
MAILAUTH_STATE="${MAILQ_AUTH_STATE:-/Data_ssd/LOG/mailq-send.authfail}"

mailauth_get() {          # $1=key  -> 값 (없으면 빈 문자열)
	sed -n "s/^$1=//p" "$MAILAUTH_STATE" 2>/dev/null | head -1
}

#  상태 파일이 있으면 ★ 한 줄을 찍고 0, 없으면 아무것도 안 찍고 1.  $1 = 줄 앞에 붙일 들여쓰기
mailauth_status_line() {
	[ -f "$MAILAUTH_STATE" ] || return 1
	local first now h m
	first=$(mailauth_get first); now=$(date +%s)
	case "$first" in ''|*[!0-9]*) first=$now ;; esac
	h=$(( (now - first) / 3600 )); m=$(( (now - first) % 3600 / 60 ))
	printf '%s★ 메일 인증 실패 %d 시간 %d 분째 — 알림 메일이 나가지 않는다. config/notify.params 의 smtp_pass(앱 비밀번호) 확인\n' "${1:-}" "$h" "$m"
	return 0
}
