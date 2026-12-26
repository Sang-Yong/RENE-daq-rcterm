# ---------------------------------------------------------------------
#  watchdog-lib.sh -- 감시의 감시 (watchdog) 공통 함수 (2026-12-27, dqwatch 설계 §2 P5 · §3.5).
#  source 해서 쓴다.
#
#  왜 : 올해 감시 자체가 조용히 멎은 일이 여럿이다 -- 메일 인증 실패 11 일(11.243 · 11.247) ·
#       웹 서머리 발행 정지 27 일(11.212) · faultwatch 9 시간 50 분 정지(11.251) ·
#       tailfinish 일꾼이 한 달 동안 한 번도 안 돎(11.245). 전부 '침묵 = 정상' 으로 읽혀 늦게 알았다.
#       그래서 cron 이 부르는 스크립트가 회차를 제대로 마칠 때마다 표식을 남기고, chainwatch(와
#       chainwatch 자신은 netsync)가 표식의 나이를 본다.
#
#  성공 표식 : wd_stamp <이름>  ->  ${WATCHDOG_DIR:-/Data_ssd/LOG/watchdog}/<이름>.ok 를 touch
#    회차를 제대로 마친 자리에서만 부른다 ('할 일 없음' 으로 끝난 정상 회차 포함).
#    잠금에 막혀 건너뛴 회차 · 실패한 회차 · --dry-run · --status 에서는 부르지 않는다.
#  ★ 이 파일의 함수는 어떤 실패에도 0 을 돌려준다 -- 표식을 못 남겨도 감시 대상 스크립트는 계속한다.
#  ★ 이 파일이 없어도 부르는 쪽이 죽지 않게, 부르는 쪽은
#       . "$DIR/scripts/watchdog-lib.sh" 2>/dev/null; type wd_stamp >/dev/null 2>&1 || wd_stamp() { :; }
#    꼴로 source 한다.
# ---------------------------------------------------------------------
WATCHDOG_DIR=${WATCHDOG_DIR:-/Data_ssd/LOG/watchdog}

wd_stamp() {             # $1 = 이름
	[ -n "${1:-}" ] || return 0
	mkdir -p "$WATCHDOG_DIR" 2>/dev/null
	touch "$WATCHDOG_DIR/$1.ok" 2>/dev/null
	return 0
}

#  표식 파일(또는 임의 파일)의 mtime epoch. 없으면 빈 문자열
wd_mtime() { stat -c %Y "$1" 2>/dev/null; return 0; }

#  crontab 의 주석 아닌 줄. 시험은 WATCHDOG_CRONTAB_FILE 로 갈아끼운다 (진짜 crontab 을 읽지 않게)
wd_crontab() {
	if [ -n "${WATCHDOG_CRONTAB_FILE:-}" ]; then cat "$WATCHDOG_CRONTAB_FILE" 2>/dev/null
	else crontab -l 2>/dev/null; fi | grep -v '^[[:space:]]*#'
	return 0
}

#  crontab 에 그 스크립트 줄이 있는가 ($1 = 고정 문자열, 예 '/mailq-send.sh'). 없으면 1 -- 일부러 뺀 것이라 판정하지 않는다
wd_cron_has() {
	[ -n "${1:-}" ] || return 1
	wd_crontab | grep -qF -- "$1"
}
