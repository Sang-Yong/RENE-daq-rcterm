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

#  epoch 값이 그럴듯한가 : 숫자이고, 2026-01-01 뒤이고, 지금보다 5 분 넘게 미래가 아니다
mailauth_sane() {
	case "$1" in ''|*[!0-9]*) return 1 ;; esac
	[ "$1" -ge 1767193200 ] && [ "$1" -le $(( $(date +%s) + 300 )) ]
}

#  상태 파일이 있으면 ★ 한 줄을 찍고 0, 없으면 아무것도 안 찍고 1.
#  $1 = 줄 앞에 붙일 들여쓰기   $2 = 줄 끝에 덧붙일 것 (선택, 예 : 다음 재시도 시각)
mailauth_status_line() {
	[ -f "$MAILAUTH_STATE" ] || return 1
	local first now h m since reply
	first=$(mailauth_get first); now=$(date +%s); reply=$(mailauth_get reply)
	if mailauth_sane "$first"; then
		h=$(( (now - first) / 3600 )); m=$(( (now - first) % 3600 / 60 ))
		since="$h 시간 $m 분째"
	else
		since="(시작 시각 기록이 깨졌다)"
	fi
	case "$reply" in
		4[0-9][0-9]*) printf '%s★ 메일 로그인 일시 거부 %s — 서버가 잠시 받지 않는다 (%s). 알림 메일이 늦어진다%s\n' "${1:-}" "$since" "$reply" "${2:-}" ;;
		*)            printf '%s★ 메일 인증 실패 %s — 알림 메일이 나가지 않는다. config/notify.params 의 smtp_pass(앱 비밀번호) 확인%s\n' "${1:-}" "$since" "${2:-}" ;;
	esac
	return 0
}
