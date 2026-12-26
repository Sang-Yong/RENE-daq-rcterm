#!/bin/bash
# =====================================================================
#  mailq-send.sh — 메일 큐를 비운다.  ★ 이 PC(DAQ PC)의 cron 이 부른다.
#
#  왜 있나
#    스토리지 서버(10.0.0.10)에는 인터넷으로 나가는 경로가 없다 (10.0.0.0/24
#    뿐이고 DNS 도 안 된다). 그래서 그 서버의 백업 스크립트는 메일을 직접
#    보내지 못하고 /data/MAILQ 에 파일로 떨군다. 그 자리는 이 PC 에서
#    /scratch/MAILQ 로 보이므로, 여기서 집어 tools/notify/send_mail.py 로 보낸다.
#
#    새 ssh 키도, 새 신뢰 방향도 필요 없다. 이미 마운트돼 있는 것만 쓴다.
#
#  큐 파일 형식 (스토리지 서버의 storage-backup.sh 가 쓴다)
#      subject: <한 줄>
#      to: routine | expert
#      body:
#      <나머지 전부>
#
#  큐는 둘이다 (2026-11-05)
#    /scratch/MAILQ        스토리지 서버가 떨군 것. /scratch 마운트를 요구한다
#    /Data_ssd/LOG/MAILQ   이 PC 의 daq-notify.sh 가 못 보낸 것 (망 단절). 로컬이라 마운트 무관
#
#  하는 일 (큐마다)
#    1) *.mail 을 오래된 것부터 (한 번에 최대 20통)
#    2) <이름>.sending 으로 rename 한 뒤 보낸다  <- 두 번 보내지 않기 위해
#    3) 성공하면 sent/ 로, 5회 실패하면 failed/ 로 옮긴다
#       실패는 그대로 두고 다음 회차에 다시 시도한다 (망 장애는 곧 낫는다)
#       ★ 망 실패(send_mail rc 5 = DNS·접속·타임아웃)는 시도 횟수에 세지 않는다.
#         예전에는 5 회 = 25 분 끊기면 큐가 통째로 failed/ 로 갔다. 망 실패를 만나면 그 회차는
#         거기서 멈춘다 (나머지도 어차피 30 초씩 기다리다 실패한다). 서버 거부(6) 등만 센다
#       ★ 인증 실패(send_mail rc 4 = 비밀번호 거부 535)도 세지 않는다 (2026-12-08). 메일 잘못이 아니다.
#         그 회차를 멈추고(두 큐 모두 같은 계정이다) 상태 파일 mailq-send.authfail 을 남긴다.
#         이어지는 동안은 mail_auth_retry_min(기본 30 분)에 한 번만 다시 로그인한다
#         (틀린 로그인 하루 576 회 -> 48 회). 다음 발송이 성공하면 '인증 복구' 를 남기고 지운다.
#         --status · chainwatch --status · rcmon 에 ★ 줄. mail_auth_alarm = 1 이면 그 구간에 알람 한 번.
#    4) 큐가 상한(기본 500 통)을 넘으면 오래된 것부터 failed/ 로 -- 망이 며칠 끊겨도 디스크를 안 먹게
#    netsync.sh 가 망 단절(net=down)이라고 적어 두었으면 보내지 않고 물러난다
#
#  ★ 죽지 않는다. 큐가 없어도, /scratch 가 빠져 있어도, 메일이 안 나가도
#    종료코드는 0 이다. 감시·알림이 스스로 넘어지면 없느니만 못하다
#    (daq-notify.sh · chainwatch.sh 와 같은 원칙).
#
#  옵션
#    --status     읽기 전용. 큐에 무엇이 몇 통 있는지만 본다
#    --dry-run    실제로 보내지 않는다 (send_mail.py --dry-run)
#    --queue DIR  이 큐 하나만 (기본은 위 둘, MAILQ_DIRS 로 갈아끼운다)
#                 큐가 /scratch 밑이면 그 마운트를 요구한다.
#                 MAILQ_REQUIRE_MOUNT 로 요구할 마운트를 직접 줄 수도 있다 (큐 하나일 때)
#    --max N      한 회차에 보낼 최대 통수 (기본 20)
# =====================================================================
set -u

SELF=$(readlink -f "$0")
REPO=$(dirname "$(dirname "$SELF")")
PARAMS="${MAILQ_PARAMS:-$REPO/config/notify.params}"
SENDER="${MAILQ_SENDER:-$REPO/tools/notify/send_mail.py}"
#  MAILQ_DIR(또는 --queue) 이 있으면 그 큐 하나만, 아니면 MAILQ_DIRS 의 둘
QUEUES="${MAILQ_DIR:-${MAILQ_DIRS:-/scratch/MAILQ /Data_ssd/LOG/MAILQ}}"
CAP="${MAILQ_CAP:-500}"
NETRC="${MAILQ_NET_RC:-5}"        # send_mail.py 의 망 실패 종료코드
MAXN="${MAILQ_MAX:-20}"
MAXTRY="${MAILQ_MAXTRY:-5}"
#  보내다 죽어 .sending 으로 남은 것을 이 시간[분] 뒤에 되살린다
STALE_MIN="${MAILQ_STALE_MIN:-30}"
LOG="${MAILQ_LOG:-/Data_ssd/LOG/mailq-send.log}"
LOCK="${MAILQ_LOCK:-/Data_ssd/LOG/.mailq-send.lock}"
AUTHRC="${MAILQ_AUTH_RC:-4}"      # send_mail.py 의 인증 실패 종료코드
ALARM="${MAILQ_ALARM:-$REPO/scripts/daq-alarm.sh}"
DRYRUN=0; STATUS=0

while [ $# -gt 0 ]; do
	case "$1" in
		--status)  STATUS=1; shift ;;
		--dry-run) DRYRUN=1; shift ;;
		--queue)   QUEUES=$2; shift 2 ;;
		--max)     MAXN=$2; shift 2 ;;
		--params)  PARAMS=$2; shift 2 ;;
		-h|--help) sed -n '2,33p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
		*) echo "모르는 옵션 : $1" >&2; exit 0 ;;
	esac
done

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >> "$LOG" 2>/dev/null; }
# shellcheck source=/dev/null
. "$REPO/scripts/mailauth-lib.sh" 2>/dev/null || { MAILAUTH_STATE="${MAILQ_AUTH_STATE:-/Data_ssd/LOG/mailq-send.authfail}"; mailauth_status_line() { return 1; }; mailauth_get() { :; }; mailauth_sane() { case "$1" in ""|*[!0-9]*) return 1 ;; esac; }; }
pget() {                  # $1=key $2=기본값  -- notify.params 에서 ('#' 뒤는 주석, 셸·send_mail.py 와 같은 해석)
	local v
	v=$(sed -e 's/#.*//' "$PARAMS" 2>/dev/null | awk -F= -v k="$1" '{ key=$1; gsub(/[ \t]/, "", key) } key==k { sub(/^[^=]*=[ \t]*/, ""); sub(/[ \t]+$/, ""); print; exit }')
	[ -n "$v" ] && echo "$v" || echo "$2"
}
# shellcheck source=/dev/null
. "$REPO/scripts/netsync-lib.sh" 2>/dev/null || netsync_is_down() { return 1; }
#  감시의 감시 : 회차를 제대로 마치면 성공 표식 (scripts/watchdog-lib.sh, 2026-12-27). 없어도 죽지 않는다
# shellcheck source=/dev/null
. "$REPO/scripts/watchdog-lib.sh" 2>/dev/null; type wd_stamp >/dev/null 2>&1 || wd_stamp() { :; }
#  ★ 망 단절로 미룬 회차 · 인증 재시도 간격을 기다린 회차도 '제대로 마친 회차' 다 (일부러 쉰 것). 잠금에 막힌 회차 ·
#    발송기/설정이 없는 회차 · --dry-run 은 남기지 않는다. 메일이 실제로 막힌 것은 chainwatch 의 '메일 큐 최고령' 이 본다
wd_ok() { [ "$DRYRUN" -eq 0 ] && wd_stamp mailq-send; return 0; }
NQUEUE=$(set -- $QUEUES; echo $#)
req_mount_of() {          # 큐가 요구하는 마운트 (없으면 빈 문자열)
	if [ "$NQUEUE" -eq 1 ] && [ -n "${MAILQ_REQUIRE_MOUNT-}" ]; then echo "$MAILQ_REQUIRE_MOUNT"; return; fi
	case "$1" in /scratch/*) echo /scratch ;; esac
}

# --- 상태 보기 (읽기 전용) -------------------------------------------
status_one() {
	local QUEUE=$1 req
	echo "큐      : $QUEUE"
	if [ ! -d "$QUEUE" ]; then
		req=$(req_mount_of "$QUEUE")
		if [ -n "$req" ] && ! mountpoint -q "$req" 2>/dev/null; then
			echo "상태    : $req 가 마운트되어 있지 않습니다 (큐를 볼 수 없음)"
		else
			echo "상태    : 큐 디렉터리가 없습니다 (보낼 것이 없다는 뜻입니다)"
		fi
		return 0
	fi
	printf '대기    : %s 통\n' "$(find "$QUEUE" -maxdepth 1 -name '*.mail'    2>/dev/null | wc -l)"
	printf '보내는중: %s 통\n' "$(find "$QUEUE" -maxdepth 1 -name '*.sending' 2>/dev/null | wc -l)"
	printf '보냄    : %s 통\n' "$(find "$QUEUE/sent"   -maxdepth 1 -name '*.mail' 2>/dev/null | wc -l)"
	printf '실패    : %s 통\n' "$(find "$QUEUE/failed" -maxdepth 1 -name '*.mail' 2>/dev/null | wc -l)"
	echo ""
	echo "대기 중인 것 (앞 10 통) :"
	find "$QUEUE" -maxdepth 1 -name '*.mail' 2>/dev/null | sort | head -10 | while read -r f; do
		printf '  %s\n     %s\n' "$(basename "$f")" "$(head -1 "$f" | sed 's/^subject: //')"
	done
	echo ""
}
if [ "$STATUS" -eq 1 ]; then
	last=$(mailauth_get last); mailauth_sane "$last" || last=$(date +%s)
	AUTH_RETRY_MIN="${MAILQ_AUTH_RETRY_MIN:-$(pget mail_auth_retry_min 30)}"; case "$AUTH_RETRY_MIN" in ''|*[!0-9]*) AUTH_RETRY_MIN=30 ;; esac
	if mailauth_status_line "인증    : " " · 다음 자동 재시도 $(date -d @$(( last + AUTH_RETRY_MIN * 60 )) '+%m-%d %H:%M')"; then
		echo "          서버 응답 : $(mailauth_get reply)"
		echo "          실패 $(mailauth_get count) 회 · 마지막 시도 $(date -d @"$(mailauth_get last)" '+%m-%d %H:%M' 2>/dev/null) · 메일은 큐에 그대로 (세지 않는다)"
		echo "          지금 시도하려면 : MAILQ_AUTH_RETRY_MIN=0 scripts/mailq-send.sh   (config/notify.params 를 고치면 다음 회차가 바로 시도한다)"
		echo ""
	fi
	for q in $QUEUES; do status_one "$q"; done
	netsync_is_down && echo "망      : ★ netsync 가 단절(net=down)이라고 적어 두었다 -- 망이 돌아올 때까지 보내지 않는다"
	[ -s "$LOG" ] && { echo "최근 로그 :"; tail -5 "$LOG" | sed 's/^/  /'; }
	exit 0
fi

# --- 보낼 수 있는 상황인가 -------------------------------------------
#  ★ 망이 끊긴 것을 netsync 가 이미 안다면 보내지 않는다. 한 통에 30 초씩 타임아웃을 기다리면
#    한 회차가 cron 5 분을 넘는다. 큐는 그대로 남고 망이 돌아오면 netsync 가 이것을 부른다.
#    (상태 파일이 오래됐으면 모르는 것으로 보고 그냥 시도한다 -- netsync-lib.sh)
if [ "$DRYRUN" -eq 0 ] && netsync_is_down; then NET_DOWN_SKIP=1; else NET_DOWN_SKIP=0; fi
[ -x "$SENDER" ] || { log "발송기가 없다 : $SENDER"; exit 0; }
[ -r "$PARAMS" ] || { log "설정을 읽을 수 없다 : $PARAMS"; exit 0; }

mkdir -p "$(dirname "$LOG")" "$(dirname "$LOCK")" 2>/dev/null

#  ★ cron 이 5분마다 부르는데 한 회차가 5분을 넘길 수 있다 (망이 느릴 때).
#    겹쳐 돌면 같은 메일을 두 번 보낸다. 잠금으로 막는다.
{ exec 9>"$LOCK"; } 2>/dev/null || exit 0     # ★ { } 로 감싼다 : 맨 exec 의 2>/dev/null 은 스크립트 전체의 stderr 를 지운다
flock -n 9 2>/dev/null || exit 0
#  망 단절이면 보내지 않고 끝 -- 성공 표식은 잠금을 얻은 뒤에만 (멎은 인스턴스가 잠금을 쥔 채여도 표식이 찍히면 안 된다, 3 회전)
[ "$NET_DOWN_SKIP" -eq 1 ] && { wd_ok; exit 0; }

#  ★ 인증 실패가 이어지는 중이면 mail_auth_retry_min 분에 한 번만 다시 로그인한다.
#    틀린 로그인을 5 분마다 되풀이하면 계정이 더 의심받는다(추정). 조용히 물러난다 (로그도 안 남긴다).
AUTH_RETRY_MIN="${MAILQ_AUTH_RETRY_MIN:-$(pget mail_auth_retry_min 30)}"
case "$AUTH_RETRY_MIN" in ''|*[!0-9]*) AUTH_RETRY_MIN=30 ;; esac
AUTH_ALARM="${MAILQ_AUTH_ALARM:-$(pget mail_auth_alarm 0)}"
#    ★ 설정 파일(smtp_pass)이 마지막 시도 뒤에 바뀌었으면 기다리지 않는다 -- 비밀번호를 고친 직후다.
#    손으로 돌렸을 때(stderr 가 tty)만 물러나는 이유를 한 줄 알린다. cron 에서는 조용하다.
if [ "$DRYRUN" -eq 0 ] && [ -f "$MAILAUTH_STATE" ]; then
	last=$(mailauth_get last); nowg=$(date +%s)
	mailauth_sane "$last" || last=0           # 깨진 값(미래·2026 이전)이면 막지 않는다
	pm=$(stat -c %Y "$PARAMS" 2>/dev/null || echo 0)
	if [ "$pm" -gt "$last" ]; then
		log "설정 파일이 마지막 시도 뒤에 바뀌었다 -- 인증 재시도 간격을 기다리지 않고 바로 시도한다"
	elif [ $(( nowg - last )) -lt $(( AUTH_RETRY_MIN * 60 )) ]; then
		if [ -t 2 ]; then
			echo "mailq-send : 인증 실패 대기 중 — 다음 시도 $(date -d @$(( last + AUTH_RETRY_MIN * 60 )) '+%H:%M'). 지금 시도하려면 MAILQ_AUTH_RETRY_MIN=0 $0" >&2
		fi
		wd_ok; exit 0
	fi
fi

auth_set() {             # 상태 파일을 통째로 다시 쓴다 (임시 파일 + mv)
	local tmp="$MAILAUTH_STATE.tmp.$$"
	printf 'first=%s\nlast=%s\ncount=%s\nalarmed=%s\nreply=%s\n' "$1" "$2" "$3" "$4" "$5" > "$tmp" 2>/dev/null \
		&& mv -f "$tmp" "$MAILAUTH_STATE" 2>/dev/null || rm -f "$tmp" 2>/dev/null
}
auth_fail() {            # $1 = send_mail.py 의 출력 파일
	local now first count alarmed reply h m kind
	now=$(date +%s)
	#  서버 응답 한 줄 ('535 5.7.8 ...'). 없으면 send_mail 의 첫 줄
	reply=$(grep -o "서버 응답 '[^']*'" "$1" 2>/dev/null | head -1 | sed "s/^서버 응답 '//; s/'\$//")
	[ -n "$reply" ] || reply=$(grep -m1 . "$1" 2>/dev/null)
	reply=$(printf '%s' "$reply" | tr -d '\r\n' | cut -c1-200)
	#  4xx (454 Too many login attempts 등) 는 일시 거부다 -- 'smtp_pass 확인' 은 5xx 일 때만
	case "$reply" in 4[0-9][0-9]*) kind="메일 로그인 일시 거부 (서버가 잠시 받지 않는다, 비밀번호 문제가 아닐 수 있다)" ;;
	                 *) kind="메일 로그인 거부 -- config/notify.params 의 smtp_pass(앱 비밀번호) 확인" ;; esac
	if [ -f "$MAILAUTH_STATE" ] && mailauth_sane "$(mailauth_get first)" && mailauth_sane "$(mailauth_get last)"; then
		first=$(mailauth_get first); count=$(mailauth_get count); alarmed=$(mailauth_get alarmed)
		case "$first" in ''|*[!0-9]*) first=$now ;; esac
		case "$count" in ''|*[!0-9]*) count=0 ;; esac
		count=$((count+1))
		h=$(( (now - first) / 3600 )); m=$(( (now - first) % 3600 / 60 ))
		log "인증 실패 계속 (${count}회째, ${h} 시간 ${m} 분째) : $reply -- $kind. 다음 시도는 ${AUTH_RETRY_MIN} 분 뒤"
	else
		[ -f "$MAILAUTH_STATE" ] && log "상태 파일의 시각이 깨져 있어 새로 쓴다 ($MAILAUTH_STATE)"
		first=$now; count=1; alarmed=0
		log "★ 인증 실패 시작 (rc=$AUTHRC, 횟수에 세지 않음) : $reply -- $kind. 메일은 큐에 둔다. 다음 시도는 ${AUTH_RETRY_MIN} 분 뒤"
	fi
	#  메일이 아닌 길로 한 번 알린다 (기본 꺼짐). 실패해도 이 스크립트는 계속한다
	if [ "$AUTH_ALARM" = 1 ] && [ "$alarmed" != 1 ]; then
		#  ★ 9>&- : 실물 daq-alarm.sh 는 setsid --loop & 로 사람이 끌 때까지 사는 루프를 띄운다.
		#    잠금 fd 9 를 물려주면 그 루프가 mailq-send 잠금을 쥐어 두 큐가 조용히 멈춘다 (§11.228 의 고아 rsync 와 같다)
		if "$ALARM" --params "$PARAMS" --raise "mail_auth : $kind ($reply)" </dev/null >/dev/null 2>&1 9>&-; then
			log "알람을 켰다 (mail_auth_alarm=1, 이 인증 실패 구간에 한 번)"
		else
			log "WARN 알람을 켜지 못했다 ($ALARM)"
		fi
		alarmed=1
	fi
	auth_set "$first" "$now" "$count" "$alarmed" "$reply"
}
auth_ok() {              # 인증이 다시 된다 -- 상태 파일이 있으면 복구 한 줄을 남기고 지운다
	[ -f "$MAILAUTH_STATE" ] || return 0
	local first now k q
	first=$(mailauth_get first); now=$(date +%s)
	case "$first" in ''|*[!0-9]*) first=$now ;; esac
	k=1                  # 방금 보낸 것
	for q in $QUEUES; do k=$(( k + $(find "$q" -maxdepth 1 -name '*.mail' 2>/dev/null | wc -l) )); done
	log "인증 복구 ($(( (now - first) / 3600 )) 시간 $(( (now - first) % 3600 / 60 )) 분, 밀린 ${k} 통)"
	rm -f "$MAILAUTH_STATE" 2>/dev/null
}

NETFAIL=0            # 이 회차에 망 실패·인증 실패를 만났다 -> 나머지 큐도 건너뛴다
process_queue() {
	local QUEUE=$1 REQ_MOUNT n over
	#  ★ /scratch 가 빠져 있으면 조용히 물러난다. 큐는 스토리지 서버에 그대로
	#    남아 있으므로, 마운트가 돌아오면 다음 회차에 나간다. 여기서 시끄럽게
	#    굴면 5분마다 로그가 쌓이기만 한다 (2026-09-01 에 하루 종일 빠져 있었다).
	REQ_MOUNT=$(req_mount_of "$QUEUE")
	if [ -n "$REQ_MOUNT" ] && ! mountpoint -q "$REQ_MOUNT" 2>/dev/null; then return 0; fi
	[ -d "$QUEUE" ] || return 0
	mkdir -p "$QUEUE/sent" "$QUEUE/failed" 2>/dev/null

	# --- 보내다 죽어 남은 것을 되살린다 ----------------------------------
	#  .sending 인 채로 STALE_MIN 분이 지났으면 그 프로세스는 죽은 것이다.
	#  ★ 되살리는 쪽이 두 번 보내는 것보다 낫다 — 안 온 메일은 아무도 모른다.
	while IFS= read -r s; do
		[ -n "$s" ] || continue
		mv -f "$s" "${s%.sending}.mail" 2>/dev/null && log "되살림 : $(basename "$s")"
	done < <(find "$QUEUE" -maxdepth 1 -name '*.sending' -mmin "+$STALE_MIN" 2>/dev/null)

	# --- 상한 : 오래된 것부터 failed/ 로 ---------------------------------
	n=$(find "$QUEUE" -maxdepth 1 -name '*.mail' 2>/dev/null | wc -l)
	if [ "$DRYRUN" -eq 0 ] && [ "$n" -gt "$CAP" ]; then
		over=$(( n - CAP ))
		find "$QUEUE" -maxdepth 1 -name '*.mail' 2>/dev/null | sort | head -n "$over" | while IFS= read -r f; do
			mv -f "$f" "$QUEUE/failed/" 2>/dev/null; rm -f "${f%.mail}.try" 2>/dev/null
		done
		log "상한 ${CAP} 통 초과 : 오래된 ${over} 통을 failed/ 로 ($QUEUE)"
	fi

	# --- 큐를 비운다 ------------------------------------------------------
	local SENT=0 FAILED=0 N=0 f snd subj who body rc tryf t
	while IFS= read -r f; do
		[ -n "$f" ] || continue
		N=$((N+1)); [ "$N" -gt "$MAXN" ] && break

		snd="${f%.mail}.sending"
		mv -f "$f" "$snd" 2>/dev/null || continue     # 다른 손이 먼저 집었다

		subj=$(head -1 "$snd" | sed 's/^subject: *//')
		who=$(sed -n '2p'  "$snd" | sed 's/^to: *//')
		case "$who" in routine|expert|both) : ;; *) who=routine ;; esac
		#  3번째 줄이 'body:' 이고 그 뒤가 전부 본문이다
		body="$snd.body"
		tail -n +4 "$snd" > "$body" 2>/dev/null
		[ -n "$subj" ] || subj="스토리지 백업 알림"

		if [ "$DRYRUN" -eq 1 ]; then
			"$SENDER" --params "$PARAMS" --to "$who" --subject "$subj" --body-file "$body" --dry-run 9>&-
			rc=$?
		else
			"$SENDER" --params "$PARAMS" --to "$who" --subject "$subj" --body-file "$body" </dev/null >"$snd.out" 2>&1 9>&-
			rc=$?
			cat "$snd.out" >> "$LOG" 2>/dev/null
		fi
		rm -f "$body" 2>/dev/null

		if [ "$DRYRUN" -eq 1 ]; then
			#  ★ 미리보기는 큐를 소비하지 않는다. 사람이 설정을 점검하려고 돌렸다가
			#    아직 안 나간 알림을 지워 버리면, 그 알림은 아무도 못 본다.
			mv -f "$snd" "${snd%.sending}.mail" 2>/dev/null
		elif [ "$rc" -eq 0 ]; then
			mv -f "$snd" "$QUEUE/sent/$(basename "${snd%.sending}").mail" 2>/dev/null
			rm -f "${snd%.sending}.try" 2>/dev/null
			SENT=$((SENT+1)); log "보냄 : $subj"
			auth_ok
		elif [ "$rc" -eq "$NETRC" ]; then
			#  ★ 망 실패는 세지 않는다. 메일 탓이 아니다. 이 회차는 여기서 멈춘다.
			mv -f "$snd" "${snd%.sending}.mail" 2>/dev/null
			log "망 실패 (rc=$rc, 횟수에 세지 않음) : $subj -- 이 회차는 여기서 멈춘다"
			FAILED=$((FAILED+1)); NETFAIL=1
			rm -f "$snd.out" 2>/dev/null
			break
		elif [ "$rc" -eq 7 ]; then
			#  ★ 운영 사본이 아니라 send_mail 이 보내지 않았다 (rc 7, 2026-12-27 ops-guard). 메일 잘못이 아니다 --
			#    세지 않고 큐에 둔 채 이 회차를 끝낸다 (운영 사본의 mailq-send 가 보낸다)
			mv -f "$snd" "${snd%.sending}.mail" 2>/dev/null
			log "운영 사본이 아니라 보내지 않음 (rc=7, 횟수에 세지 않음) : $subj -- 이 회차는 여기서 멈춘다"
			NETFAIL=1
			rm -f "$snd.out" 2>/dev/null
			break
		elif [ "$rc" -eq "$AUTHRC" ]; then
			#  ★ 인증 실패(비밀번호 거부)도 세지 않는다. 메일 잘못이 아니다 -- failed/ 로 보내면 큐가 통째로 사라진다.
			#    두 큐가 같은 계정이므로 다른 큐도 이 회차는 시도하지 않는다.
			mv -f "$snd" "${snd%.sending}.mail" 2>/dev/null
			auth_fail "$snd.out"
			FAILED=$((FAILED+1)); NETFAIL=1
			rm -f "$snd.out" 2>/dev/null
			break
		else
			#  ★ 시도 횟수를 파일 이름이 아니라 곁 파일에 센다. 이름을 바꾸면
			#    정렬 순서(=오래된 것 먼저)가 무너진다.
			tryf="${snd%.sending}.try"
			t=$(cat "$tryf" 2>/dev/null || echo 0); t=$((t+1))
			echo "$t" > "$tryf" 2>/dev/null
			if [ "$t" -ge "$MAXTRY" ]; then
				mv -f "$snd" "$QUEUE/failed/$(basename "${snd%.sending}").mail" 2>/dev/null
				rm -f "$tryf" 2>/dev/null
				log "포기 (${t}회 실패) : $subj"
			else
				mv -f "$snd" "${snd%.sending}.mail" 2>/dev/null
				log "실패 ${t}/${MAXTRY} (rc=$rc) : $subj"
			fi
			FAILED=$((FAILED+1))
		fi
		rm -f "$snd.out" 2>/dev/null
	done < <(find "$QUEUE" -maxdepth 1 -name '*.mail' 2>/dev/null | sort)

	{ [ "$SENT" -gt 0 ] || [ "$FAILED" -gt 0 ]; } && log "회차 종료 ($QUEUE) : 보냄 $SENT · 실패 $FAILED"
	return 0
}

for q in $QUEUES; do
	[ "$NETFAIL" -eq 1 ] && break
	process_queue "$q"
done
wd_ok
exit 0
