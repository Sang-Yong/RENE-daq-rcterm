#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  extwatch.sh -- PC 밖에서 보는 장치(외부 감시)의 PC 쪽 래퍼 (2026-12-28). 문서 docs/EXTWATCH.md
#
#     extwatch.sh                 cron 회차 (flock -n). 전용 구글 시트 탭 DAQ_heartbeat 의 2 행을 덮어쓴다
#     extwatch.sh --status        켜짐 여부 · 마지막 성공 · 연속 실패 · 구글 쪽 확인 · cron 줄 (읽기 전용, 망에 안 닿음)
#     extwatch.sh --dry-run       이번에 쓸 줄을 화면에만 (망에 안 닿고 상태도 안 쓴다)
#     extwatch.sh --init          탭이 없으면 만들고 머리 행을 쓴다. 스프레드시트 제목과 탭 목록을 찍는다
#                                 ★ 제목에 'heartbeat'(대소문자 무시)가 없으면 멈춘다 (잘못된 id 로 남의 문서에 탭을 만들지 않게).
#                                   맞는 문서인데 제목이 다르면 --init --force-title
#     extwatch.sh --install-cron  운영 디렉터리에서만. '2-59/5 * * * *' 한 줄 (기존 crontab 은 ~/crontab.bak-<시각>)
#     extwatch.sh --no-notify     이번 회차 알림을 보내지 않는다
#
#  설정 (config/notify.params 의 extwatch_* 키, 예시 config/notify.params.example)
#     extwatch_enable(0) · extwatch_sheet_id · extwatch_tab(DAQ_heartbeat) · extwatch_summary(/Data_ssd/LOG/watchdog/summary.txt)
#     extwatch_mail_block_min(60) · extwatch_gs_stale_min(40) · extwatch_gs_realert_h(24) · extwatch_push_fail_min(30)
#     extwatch_dir(/Data_ssd/LOG/extwatch)
#  ★ cron 회차는 어떤 실패에도 rc 0 (사유는 extwatch.log 한 줄). 손 명령(--init · --dry-run · --status)만 종료코드를 그대로 낸다.
#  ★ 시간 : 파이썬 회차 전체 timeout 100 초 (= extwatch_push.py 의 WRAPPER_TIMEOUT_S, 구글 45 + 알림 35 + 여유).
#    시간 초과(124 · 137)면 망에 닿지 않는 짧은 호출(--mode count-timeout)로 실패 한 번을 센다.
#  ★ 꺼져 있거나(extwatch_enable != 1) sheet_id 가 없으면 cron 회차는 아무 일 없이 rc 0 -- pull 만으로 바깥에 쓰기 시작하지 않는다.
#  ★ 운영 표식(scripts/ops-guard-lib.sh)이 가리키는 저장소가 아니면 실제 구글 쓰기를 거부한다 (시험용 가짜 백엔드 EXTWATCH_FAKE_SHEET 는 허용).
#  ★ config/watchdog.list 에 넣지 않는다 -- 올리는 쪽이 멎으면 구글 쪽이 '무소식' 으로 알리는 것이 이 장치의 일이다.
#    감시의 감시에 넣으면 구글 · 망 장애 때 실험실 소리 알람이 울린다.
#  ★ 로컬 원장(sheet_ledger)을 쓰지 않는다 -- 덮어쓰는 한 줄은 쌓아 두었다 나중에 보내면 뜻이 없다 (extwatch_push.py 머리 주석).
#
#  알림 (scripts/daq-notify.sh, 책임자만 · 소리 없음)
#     extwatch_gs_stale   구글 쪽 확인(J2)이 extwatch_gs_stale_min 분 넘게 안 바뀐다 (이어지면 extwatch_gs_realert_h 마다).
#                         한 번도 본 적이 없으면(Apps Script 를 아직 안 깔았으면) 알리지 않는다
#     extwatch_gs_ok      다시 바뀌기 시작했다
#     extwatch_push_fail  쓰기 실패가 extwatch_push_fail_min 분을 넘었다 (망 단절로 알려져 있으면 보내지 않는다)
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
PARAMS=${EXTWATCH_PARAMS:-$DIR/config/notify.params}
NOTIFY=${EXTWATCH_NOTIFY:-$DIR/scripts/daq-notify.sh}
PY=$DIR/tools/extwatch/extwatch_push.py
OPS_DIR=${EXTWATCH_OPS_DIR:-/home/frontend/DAQ/RENE-daq-rcterm}
[ -n "${HOME:-}" ] || HOME=$(getent passwd "$(id -u)" 2>/dev/null | cut -d: -f6)
export HOME
export PATH=${PATH:-/usr/bin:/bin}
# shellcheck source=/dev/null
. "$DIR/scripts/netsync-lib.sh" 2>/dev/null || netsync_is_down() { return 1; }
# shellcheck source=/dev/null
. "$DIR/scripts/ops-guard-lib.sh" 2>/dev/null || { ops_guard_blocked() { return 1; }; ops_guard_line() { echo "운영 표식 : (ops-guard-lib.sh 없음)"; }; }

ENABLE=0; SHEET=""; TAB=DAQ_heartbeat; SUMMARY=/Data_ssd/LOG/watchdog/summary.txt
MAILBLOCK=60; GSSTALE=40; GSREALERT=24; PUSHFAIL=30; XDIR=/Data_ssd/LOG/extwatch
load_params() {
   local f=$1 line k v
   [ -r "$f" ] || return 0
   while IFS= read -r line || [ -n "$line" ]; do
      line=${line%%#*}
      case "$line" in *=*) ;; *) continue ;; esac
      k=${line%%=*}; v=${line#*=}
      k=$(printf '%s' "$k" | tr -d ' \t' | tr 'A-Z-' 'a-z_')
      v=$(printf '%s' "$v" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
      case "$k" in
         extwatch_enable)         ENABLE=$v ;;
         extwatch_sheet_id)       SHEET=$v ;;
         extwatch_tab)            TAB=$v ;;
         extwatch_summary)        SUMMARY=$v ;;
         extwatch_mail_block_min) MAILBLOCK=$v ;;
         extwatch_gs_stale_min)   GSSTALE=$v ;;
         extwatch_gs_realert_h)   GSREALERT=$v ;;
         extwatch_push_fail_min)  PUSHFAIL=$v ;;
         extwatch_dir)            XDIR=$v ;;
         *) : ;;
      esac
   done < "$f"
}
load_params "$PARAMS"
[ -n "${EXTWATCH_DIR:-}" ] && XDIR=$EXTWATCH_DIR
[ -n "${EXTWATCH_SUMMARY:-}" ] && SUMMARY=$EXTWATCH_SUMMARY
#  숫자가 아니면 기본값 (잘못된 설정이 파이썬 인자 오류로 회차를 죽이지 않게)
isnum() { case "$1" in ''|*[!0-9.]*) return 1 ;; *) return 0 ;; esac; }
isnum "$MAILBLOCK" || MAILBLOCK=60; isnum "$GSSTALE" || GSSTALE=40
isnum "$GSREALERT" || GSREALERT=24; isnum "$PUSHFAIL" || PUSHFAIL=30
MAILBLOCK=${MAILBLOCK%.*}; GSSTALE=${GSSTALE%.*}; PUSHFAIL=${PUSHFAIL%.*}

MODE=run; NONOTIFY=0; INSTALL=0; FORCE_DIR=0; FORCE_TITLE=0
WRAPPER_TIMEOUT=${EXTWATCH_WRAPPER_TIMEOUT:-100}      # 시험만 줄인다.  # extwatch_push.py WRAPPER_TIMEOUT_S 와 같게 (시험이 대조)
while [ $# -gt 0 ]; do
   case "$1" in
      --status)       MODE=status; shift ;;
      --dry-run)      MODE=dry-run; shift ;;
      --init)         MODE=init; shift ;;
      --no-notify)    NONOTIFY=1; shift ;;
      --install-cron) INSTALL=1; shift ;;
      --force-dir)    FORCE_DIR=1; shift ;;
      --force-title)  FORCE_TITLE=1; shift ;;
      -h|--help)      sed -n '2,30p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *)              echo "모르는 옵션 : $1" >&2; exit 2 ;;
   esac
done

if [ "$INSTALL" -eq 1 ]; then
   #  ★ cron 은 운영 디렉터리의 판을 불러야 한다. 작업 클론에서 돌리면 그 경로가 들어간다
   if [ "$DIR" != "$OPS_DIR" ] && [ "$FORCE_DIR" -ne 1 ]; then
      echo "거부 : 이 판은 $DIR 이다. cron 은 운영 디렉터리($OPS_DIR)에서 등록한다 (다른 곳에 일부러 걸려면 --force-dir)" >&2
      exit 0
   fi
   cur=$(crontab -l 2>/dev/null)
   printf '%s\n' "$cur" | grep -v '^[[:space:]]*#' | grep -q 'scripts/extwatch\.sh' && { echo "이미 등록돼 있다"; exit 0; }
   printf '%s\n' "$cur" > "$HOME/crontab.bak-$(date +%Y%m%d%H%M%S)" 2>/dev/null
   { [ -n "$cur" ] && printf '%s\n' "$cur"
     printf '# PC 밖에서 보는 장치 -- 구글 시트 heartbeat 한 줄 (docs/EXTWATCH.md). 상태 : scripts/extwatch.sh --status\n'
     printf '2-59/5 * * * * %s/scripts/extwatch.sh >/dev/null 2>&1\n' "$DIR"; } | crontab - && echo "등록했다 (2-59/5, $DIR)"
   exit 0
fi

mkdir -p "$XDIR" 2>/dev/null
LOG=$XDIR/extwatch.log
COMMON=( --state-dir "$XDIR" --summary "$SUMMARY" --tab "$TAB" --mail-block-min "$MAILBLOCK"
         --gs-stale-min "$GSSTALE" --gs-realert-h "$GSREALERT" --push-fail-min "$PUSHFAIL" )
[ -n "${EXTWATCH_NOW:-}" ] && COMMON+=( --now "$EXTWATCH_NOW" )

if [ "$MODE" = status ]; then
   echo "외부 감시 (extwatch) -- 문서 docs/EXTWATCH.md"
   echo "켜짐        : $( [ "$ENABLE" = 1 ] && echo 예 || echo "아니오 (extwatch_enable=${ENABLE:-0})" )"
   echo "시트        : $( [ -n "$SHEET" ] && echo "${SHEET:0:6}… · 탭 $TAB" || echo '(sheet_id 없음)' )"
   echo "요약 파일   : $SUMMARY $( [ -r "$SUMMARY" ] && echo "($(( ( $(date +%s) - $(stat -c %Y "$SUMMARY") ) / 60 )) 분 전)" || echo '(없음)' )"
   echo "상태 폴더   : $XDIR"
   python3 "$PY" --mode status "${COMMON[@]}" 2>&1 | sed 's/^/  /'
   if crontab -l 2>/dev/null | grep -v '^[[:space:]]*#' | grep -q 'scripts/extwatch\.sh'; then echo "cron        : 등록됨"; else echo "cron        : ★ 등록 안 됨 (운영 디렉터리에서 --install-cron)"; fi
   ops_guard_line "$DIR"
   exit 0
fi

if [ "$MODE" = dry-run ]; then
   python3 "$PY" --mode dry-run "${COMMON[@]}" --sheet-id "$SHEET"
   exit 0
fi

#  cron 회차 · init : 꺼져 있거나 sheet_id 가 없으면 아무 일 없이 끝낸다 (init 은 sheet_id 만 본다)
if [ "$MODE" = run ] && { [ "$ENABLE" != 1 ] || [ -z "$SHEET" ]; }; then exit 0; fi
if [ "$MODE" = init ] && [ -z "$SHEET" ] && [ -z "${EXTWATCH_FAKE_SHEET:-}" ]; then
   echo "sheet_id 가 없다 (config/notify.params 의 extwatch_sheet_id)" >&2; exit 2
fi

#  잠금 파일을 못 열면 (폴더를 못 만듦) exec 리다이렉트 실패로 셸이 죽지 않게 먼저 본다
( : >> "$XDIR/.lock" ) 2>/dev/null || { [ "$MODE" = run ] && exit 0; echo "잠금 파일을 못 연다 : $XDIR/.lock" >&2; exit 2; }
exec 9>>"$XDIR/.lock"
flock -n 9 || { printf '%s %s\n' "$(date '+%F %T')" "[SKIP] 이전 회차가 아직 돈다" >> "$LOG" 2>/dev/null; exit 0; }

EXTRA=( --sheet-id "$SHEET" --notify "$NOTIFY" )
[ "$NONOTIFY" -eq 1 ] && EXTRA+=( --no-notify )
[ "$FORCE_TITLE" -eq 1 ] && EXTRA+=( --force-title )
netsync_is_down && EXTRA+=( --net-down )
if ops_guard_blocked "$DIR"; then
   [ -z "${EXTWATCH_FAKE_SHEET:-}" ] && printf '%s %s\n' "$(date '+%F %T')" "[REFUSE] 운영 사본이 아니라 실제 구글에 쓰지 않는다 : $(ops_guard_line "$DIR")" >> "$LOG" 2>/dev/null
else
   EXTRA+=( --allow-real )
fi
#  회차 전체 시간 상한 (파이썬 안에도 구글 구간 45 초 alarm · 알림 35 초 예산). 잠금 fd 는 자식에게 넘기지 않는다
timeout -k 5 "$WRAPPER_TIMEOUT" python3 "$PY" --mode "$MODE" "${COMMON[@]}" "${EXTRA[@]}" 9>&-
rc=$?
if [ "$MODE" = run ] && { [ "$rc" -eq 124 ] || [ "$rc" -eq 137 ]; }; then
   printf '%s %s\n' "$(date '+%F %T')" "[FAIL] 회차 시간 초과 (${WRAPPER_TIMEOUT} 초, rc $rc) -- 실패 한 번으로 센다" >> "$LOG" 2>/dev/null
   CT=( --sheet-id "$SHEET" --notify "$NOTIFY" ); [ "$NONOTIFY" -eq 1 ] && CT+=( --no-notify ); netsync_is_down && CT+=( --net-down )
   timeout -k 5 60 python3 "$PY" --mode count-timeout "${COMMON[@]}" "${CT[@]}" 9>&- >/dev/null 2>&1
fi
[ "$MODE" = run ] && exit 0          # cron 회차는 넘어지지 않는다 (사유는 로그에)
exit "$rc"
