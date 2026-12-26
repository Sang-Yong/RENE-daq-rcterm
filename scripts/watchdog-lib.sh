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

# ---- 판정 (chainwatch 의 표 · netsync 의 chainwatch 검사가 같이 쓴다) ------------------------------
#  같은 이름은 WATCHDOG_REALERT_SEC(기본 6 시간)에 한 번만 알린다. 상태는 $WATCHDOG_DIR/.alert.<이름> · .seen.<이름>
WATCHDOG_REALERT_SEC=${WATCHDOG_REALERT_SEC:-21600}

#  wd_eval <이름> <파일> <허용분>  -- 읽기만 한다. 결과를 변수로 :
#     WD_VERDICT  ok | stale | grace (표식이 아직 없지만 처음 본 지 허용 나이 안) | new (표식이 없고 처음 본 기록도 없음)
#     WD_AGE      초 (표식 나이, 표식이 없으면 처음 본 뒤 지난 시간)   WD_LAST  표식 epoch (없으면 빈 값)
wd_eval() {
	local n=$1 f=$2 max=$3 now seen
	now=$(date +%s); WD_LAST=$(wd_mtime "$f"); WD_AGE=""; WD_VERDICT=new
	case "$max" in ''|*[!0-9]*) max=60 ;; esac
	if [ -n "$WD_LAST" ]; then
		WD_AGE=$(( now - WD_LAST ))
	else
		seen=$(cat "$WATCHDOG_DIR/.seen.$n" 2>/dev/null)
		case "$seen" in ''|*[!0-9]*) return 0 ;; esac
		WD_AGE=$(( now - seen ))
	fi
	if [ "$WD_AGE" -gt $(( max * 60 )) ]; then WD_VERDICT=stale
	elif [ -z "$WD_LAST" ]; then WD_VERDICT=grace
	else WD_VERDICT=ok; fi
	return 0
}
#  표식이 없으면 '처음 본 시각' 을 한 번 남기고(배포 뒤 유예의 시작), 있으면 지운다
wd_note_seen() {         # $1=이름 $2=파일
	if [ -n "$(wd_mtime "$2")" ]; then rm -f "$WATCHDOG_DIR/.seen.$1" 2>/dev/null
	elif [ ! -s "$WATCHDOG_DIR/.seen.$1" ]; then mkdir -p "$WATCHDOG_DIR" 2>/dev/null; date +%s > "$WATCHDOG_DIR/.seen.$1" 2>/dev/null; fi
	return 0
}
#  알림 때가 됐는가 (마지막 알림에서 WATCHDOG_REALERT_SEC 이 지났나)
wd_alert_due() {
	local last; last=$(cat "$WATCHDOG_DIR/.alert.$1" 2>/dev/null)
	case "$last" in ''|*[!0-9]*) return 0 ;; esac
	[ $(( $(date +%s) - last )) -ge "$WATCHDOG_REALERT_SEC" ]
}
wd_alert_mark() { mkdir -p "$WATCHDOG_DIR" 2>/dev/null; date +%s > "$WATCHDOG_DIR/.alert.$1" 2>/dev/null; return 0; }
#  알렸던 이름이 되살아났으면 표식을 지우고 0 (부르는 쪽이 '해소' 를 남긴다), 아니면 1
wd_alert_clear() { [ -e "$WATCHDOG_DIR/.alert.$1" ] || return 1; rm -f "$WATCHDOG_DIR/.alert.$1" 2>/dev/null; return 0; }
#  사람이 읽는 나이 ('2시간 05분')
wd_dur() { local s=${1:-0}; case "$s" in ''|*[!0-9]*) echo "?"; return 0 ;; esac; printf '%d시간 %02d분' $(( s / 3600 )) $(( s % 3600 / 60 )); }
