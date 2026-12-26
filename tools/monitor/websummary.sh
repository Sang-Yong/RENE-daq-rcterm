#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  websummary.sh - 런 서머리 웹 발행 오케스트레이터. cron 매시 27분.
#
#    완결(FADC==PRD)된 새 런이 있을 때만 일한다. /scratch 가 없으면 조용히
#    물러난다 -- 감시·발행이 스스로 죽어 사고가 되지 않게 (chainwatch 원칙,
#    CLAUDE.md §11.138).
#
#  사용 :
#      websummary.sh [--params <파일>] [--dry-run] [--status] [--force]
#
#      --params   기본 <저장소>/config/websummary.params
#      --dry-run  무엇을 할지 목록만 찍고 아무것도 바꾸지 않는다
#      --status   지금 상태를 읽기만 한다 (잠금을 잡지 않는다)
#      --force    last_run 을 무시하고 start_run 부터 다시 훑는다.
#                 이미 처리된 런은 각 단계 스크립트가 알아서 건너뛰므로
#                 (already 관용구) 다시 돌려도 안전하다
#
#  순서 : 게이트(완결 런 목록, start_run 부터 연속으로 완결된 것까지만)
#      -> run-summary.sh -> dst-build.sh -> metrics.sh(빌드)
#      -> metrics.sh --verify (legacy 인 동안은 불일치해도 경고만. metrics_dst_subdir 이 dst 가 아니면 대조 자체를 건너뛴다)
#      -> ibd-summary.sh -> rate-trend.sh
#      -> veto-summary.sh (VETO 패널 반응·veto 계수율. 실패해도 WARN 뿐, 2026-09-09)
#      -> bg-trend.sh   (실패해도 WARN 뿐)
#      -> gen-runclass.sh (type 열 분류, 컨트롤러 판정 R9. 실패해도 WARN 뿐 --
#         type='-' 로 계속) -> gen-summary-html.sh
#      -> NN_*.png 31개 (01~17 rate/evt · 18~28 bg · 29~31 veto, 채널별 쪽) + summary.html 을 webroot 로 rsync 복사
#
#  ★ 부팅 실패 런 (2026-09-09, §11.173 개선 4) -- FADC 파일이 min_subruns(기본 2)개
#      미만인 런은 표에 싣지 않고 건너뛴다(게이트도 막지 않는다). run 4335 처럼
#      서브런 하나 남기고 죽은 런이 'test' 행으로 들어가던 것을 막는다. 3분 확인 런
#      (서브런 3)은 그대로 실린다(§11.5 의 4300 처럼 사용자가 싣기로 한 것).
#      ★ 2026-09-11 확장 -- 완결 여부와 무관하게 건너뛴다. run 4342 는 FADC 1(8 kB 빈 파일) ·
#      PRD 0 이라 영영 '미완결' 이고 그 뒤 런을 전부 막았다(§11.179). 단 **heartbeat 가 가리키는
#      수집 중인 런은 제외** -- 막 시작한 런도 FADC 가 1개라서다. 그 런은 언제나 게이트를 막는다.
#         (publish_google.py 는 webroot 만 읽는다 -- 컨트롤러 판정 R2)
#      -> publish_google.py (publish=1 일 때만). 시트 쓰기 실패는 발행을 막고,
#         드라이브 그림 교체 실패는 WARN + 책임자 경고 한 번뿐이다 (2026-10-10, §11.212)
#
#  상태 : <WEBSUMMARY_STATE> 에 'last_run=N' 한 줄. 모든 단계(발행 포함)가
#      성공한 뒤에만 전진한다. publish=0 이면 로컬 생성까지만 마치고
#      전진한다. 어느 단계든 실패하면 로그만 남기고 exit 1 -- 상태는
#      그대로라 다음 회차가 같은 런부터 다시 시도한다.
#
#  cron (매시 27분, 배포는 Task 10 몫) :
#      27 * * * * <저장소>/tools/monitor/websummary.sh >/dev/null 2>&1
#
#  환경 (전부 선택. 기본은 운영값 그대로) --------------------------------
#      WEBSUMMARY_ROOTS    완결 게이트가 훑을 RAW 루트들 (공백 구분).
#                          기본 "/Data_ssd/RAW /data/RAW /scratch/RAW".
#                          시험이 픽스처 트리로 갈아끼우는 자리다.
#      WEBSUMMARY_LOCK     잠금 파일. 기본 /tmp/websummary.lock.
#                          ★ 운영 중인 것과 시험이 같은 잠금을 잡으면
#                          시험이 조용히 exit 0 으로 끝난다 (dataflow.sh
#                          DATAFLOW_LOCK 의 교훈, CLAUDE.md §11.150).
#                          시험은 반드시 갈아끼울 것.
#      WEBSUMMARY_STATE    상태 파일. 기본 /Data_ssd/LOG/websummary.state
#      WEBSUMMARY_LOG      로그 파일. 기본 /Data_ssd/LOG/websummary.log
#      WEBSUMMARY_MON_DIR  다섯 단계 스크립트 + gen-summary-html.sh +
#                          publish_google.py 를 부를 디렉터리. 기본은 이
#                          스크립트 자신이 있는 tools/monitor.
#                          ★ 시험 전용. 가짜 스테이지로 publish=1 성공/실패
#                          경로를 시험할 때만 갈아끼운다. 기본과 다르면
#                          실행마다 [TEST] 로 크게 알린다(운영에서 켜져
#                          있으면 바로 눈에 띄어야 한다). 운영에서는
#                          절대 쓰지 말 것.
#      WEBSUMMARY_STAGES_DISABLED=1
#                          ★ 시험 전용. 다섯 단계 스크립트 + html 생성 +
#                          webroot 복사 + 발행을 전부 건너뛰고 게이트/
#                          상태/잠금/마운트/dry-run 로직만 시험한다.
#                          운영에서는 절대 쓰지 말 것.
# ---------------------------------------------------------------------
set -u

#  ★ 자기발견 결함(리뷰 범위 밖, Finding 1·2 를 고치다 발견) -- websummary.sh
#  는 이 저장소의 다른 tools/monitor/*.sh 와 같은 깊이(tools/monitor/)에
#  있다. 그 형제들의 관용구(metrics.sh 의 DIR/REPO)와 다르게 애초
#  '..' 를 한 번만 올려 저장소 루트가 아니라 'tools' 를 가리켰다 --
#  MON_DEFAULT 가 tools/tools/monitor 로, PARAMS 가 tools/config/... 로
#  잘못 잡혀 있었다(실측: WEBSUMMARY_MON_DIR 을 넣어 보는 시험을 만들며
#  로그의 [TEST] 줄에서 드러났다). --params 도 WEBSUMMARY_MON_DIR 도
#  안 주는 것이 실제 cron 호출 그대로라, 고치지 않았으면 첫 배포마다
#  모든 단계가 '파일이 없다'로 즉시 실패했을 것이다.
DIR=$(cd "$(dirname "$0")" && pwd)
REPO=$(cd "$DIR/../.." && pwd)
#  감시의 감시 : 회차를 제대로 마치면 성공 표식 (scripts/watchdog-lib.sh, 2026-12-27). 없어도 죽지 않는다
#  ★ '새로 처리할 완결 런 없음' 과 [DONE] 만. 단계 실패 · /scratch 없음 · 잠금에 막힘 · --dry-run · --status 는 남기지 않는다
# shellcheck source=/dev/null
. "$REPO/scripts/watchdog-lib.sh" 2>/dev/null; type wd_stamp >/dev/null 2>&1 || wd_stamp() { :; }
MON_DEFAULT=$DIR
MON=${WEBSUMMARY_MON_DIR:-$MON_DEFAULT}
PARAMS=$REPO/config/websummary.params
DRY=0; FORCE=0; STATUS=0

while [ $# -gt 0 ]; do
   case "${1:-}" in
      --params)  [ $# -ge 2 ] || { echo "--params 뒤에 파일 경로가 필요하다" >&2; exit 2; }
                 PARAMS=$2; shift 2 ;;
      --dry-run) DRY=1; shift ;;
      --status)  STATUS=1; shift ;;
      --force)   FORCE=1; shift ;;
      -h|--help) sed -n '2,58p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *) echo "모르는 옵션 : $1" >&2; exit 2 ;;
   esac
done

LOG=${WEBSUMMARY_LOG:-/Data_ssd/LOG/websummary.log}
STATE=${WEBSUMMARY_STATE:-/Data_ssd/LOG/websummary.state}
LOCK=${WEBSUMMARY_LOCK:-/tmp/websummary.lock}
#  ★ 2026-10-10 : 이 두 기본값이 $DIR(= tools/monitor) 기준이라 tools/monitor/scripts/daq-notify.sh
#  를 가리켰다 -- 그런 파일이 없어 [ -x ] 가 거짓이 되고 알림이 조용히 지나갔다. 실측 : websummary.log
#  의 '[FAIL] publish' 585 회(2026-09-14 19:09 ~ 10-10 01:35) 동안 /Data/LOG/daq-notify.log 의
#  event=websummary 는 0 건이다(같은 로그에 sheetlog 153 · rotate 33 · restart 30 은 있다).
#  형제 스크립트의 관용구대로 $REPO 다. 시험은 늘 WEBSUMMARY_NOTIFY 를 가짜로 갈아끼우므로
#  기본값이 그 뒤에 숨는다 -- tests/websummary.test.sh 의 [17] 이 기본값 자체를 못 박는다.
NOTIFY=${WEBSUMMARY_NOTIFY:-$REPO/scripts/daq-notify.sh}          # 막혔을 때 책임자에게. 시험은 가짜로 갈아끼운다
NOTIFY_PARAMS=${WEBSUMMARY_NOTIFY_PARAMS:-$REPO/config/notify.params}
FAILSTATE=${WEBSUMMARY_FAILSTATE:-/Data_ssd/LOG/websummary.failstate}   # 마지막 실패 사유. 같은 사유로는 한 번만 알린다
#  ★ 2026-09-13 : 9-11 18:27 부터 이틀 동안 매시 회차가 옛 런(4341)의 대조 불일치에서 멈췄는데 아무도 몰랐다.
#    막히면 알리고(같은 사유 한 번), 옛 런의 불일치는 발행을 막지 않으며(새 런만 게이트), DST 가 낡은 것이면 스스로 다시 만든다.
notify_fail() {          # <사유 서명> <메시지> [상태파일]   같은 서명이면 조용. 막는 실패는 $FAILSTATE(DONE 에서 지움),
   local sig=$1 msg=$2 sf=${3:-$FAILSTATE} prev=""   # 막지 않는 경고는 $FAILSTATE.warn(전체 대조가 맞으면 지움) — 매시 다시 울리지 않게
   [ -r "$sf" ] && prev=$(cat "$sf" 2>/dev/null)
   [ "$prev" = "$sig" ] && return 0
   printf '%s\n' "$sig" > "$sf" 2>/dev/null
   [ -x "$NOTIFY" ] && "$NOTIFY" --params "$NOTIFY_PARAMS" websummary --msg "$msg" >/dev/null 2>&1
   return 0
}
clear_fail() { rm -f "$FAILSTATE" 2>/dev/null; }
STAGES_DISABLED=${WEBSUMMARY_STAGES_DISABLED:-0}
mkdir -p "$(dirname "$LOG")" "$(dirname "$STATE")" 2>/dev/null

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }

#  ★ 리뷰 지적 (Finding 2) -- WEBSUMMARY_MON_DIR 은 시험 전용이다. 운영에서
#  실수로 켜진 채 남으면 실제 단계 대신 아무것도 안 하는 스크립트를 부르게
#  되므로, 기본값과 다르면 회차마다 크게 알린다.
[ "$MON" = "$MON_DEFAULT" ] || \
   log "[TEST] WEBSUMMARY_MON_DIR=$MON (기본값 $MON_DEFAULT 아님) -- 시험 전용, 운영에서는 절대 쓰지 말 것"

#  'key = value' 한 줄을 읽는다 (metrics.sh 의 getp 와 같은 관용구 --
#  '#' 뒤는 주석, 앞뒤 공백은 버리고, 같은 키가 여러 번이면 나중 것이 이긴다).
#  ★ 앞 공백을 먼저 떼야 한다 (metrics.sh 가 실측으로 고친 순서).
getp() {          # getp <키> <기본값>
   local k=$1
   local d=$2
   [ -r "$PARAMS" ] || { printf '%s\n' "$d"; return; }
   awk -F= -v k="$k" '
      $1 ~ "^[ \t]*"k"[ \t]*$" {
         sub(/^[ \t]+/, "", $2); sub(/[ \t#].*$/, "", $2)
         if ($2 != "") { v = $2; f = 1 }
      }
      END { if (f) print v; else exit 1 }' "$PARAMS" 2>/dev/null || printf '%s\n' "$d"
}

TSVDIR=$(getp tsv_dir /scratch/RunSummary)
WEBROOT=$(getp webroot /scratch/RunSummary/web)
METRICS_SOURCE=$(getp metrics_source legacy)
REFRESH_S=$(getp refresh_s 600)
PUBLISH=$(getp publish 1)
START_RUN=$(getp start_run 4280)
case "$START_RUN" in ''|*[!0-9]*) START_RUN=4280 ;; esac
MIN_SUBRUNS=$(getp min_subruns 2)
case "$MIN_SUBRUNS" in ""|*[!0-9]*) MIN_SUBRUNS=2 ;; esac

# ---- 완결 게이트 : sheetlog-auto.sh 의 run_complete 와 같은 판정 -------
#      시험이 픽스처 트리를 끼울 수 있게 환경으로 뺀다
ROOTS=${WEBSUMMARY_ROOTS:-"/Data_ssd/RAW /data/RAW /scratch/RAW"}
RC_NF=0                       # run_complete 가 마지막으로 본 FADC 파일 수 (부팅 실패 런 판정용)
run_complete() {
   local rr d f p
   rr=$1; RC_NF=0
   for d in $ROOTS; do
      [ -d "$d/$rr" ] || continue
      f=$(ls -U "$d/$rr"     2>/dev/null | grep -c "^FADC_$rr\.root\.")
      p=$(ls -U "$d/$rr/PRD" 2>/dev/null | grep -c '\.root$')
      RC_NF=$f
      [ "$f" -gt 0 ] && [ "$p" -eq "$f" ] && return 0
      #  ★ 원시 파일이 **전부** badrun/ 으로 격리된 런(CLAUDE.md §5.9)은 FADC 가
      #    0 이라 위 판정으로는 영원히 '미완결' 이고, 연속 규칙이라 그 뒤 런까지
      #    통째로 막는다 (실측 : run 4324 가 4325~ 를 막았다). 더 기다릴 것이
      #    없는 런이므로 완결로 친다 -- 뒤 단계는 PRD 가 0~몇 개여도 죽지 않는다.
      [ "$f" -eq 0 ] && [ -d "$d/$rr/badrun" ] && return 0
   done
   return 1
}

#  ROOTS 아래 6자리 런 디렉터리 이름을 훑는다 (파일이 아니라 디렉터리 하나당
#  한 번의 readdir 이라 /scratch 에서도 가볍다 -- run-summary.sh 의
#  have_runs() 와 같은 값싼 관용구, CLAUDE.md §11.5).
discover_runs() {
   local d
   for d in $ROOTS; do
      d=${d%/}
      [ -d "$d" ] || continue
      ls -1U "$d" 2>/dev/null
   done | grep -E '^[0-9]{6}$' | sort -n -u
}

#  지금 수집 중인 런 (heartbeat 의 run=). 없으면 빈 문자열. 시험은 WEBSUMMARY_HB 로 갈아끼운다.
HBFILE=${WEBSUMMARY_HB:-/Data/LOG/rcterm.hb}
hb_run() { sed -n 's/^run=//p' "$HBFILE" 2>/dev/null | head -1 | sed 's/^0*//'; }

state_last_run() {
   [ -r "$STATE" ] || return 1
   awk -F= '$1=="last_run"{print $2; f=1} END{exit !f}' "$STATE" 2>/dev/null
}

#  start_run 부터 last(하한, 배타) 보다 큰 런을 훑어 -- 연속으로 완결된
#  접두만 NEWLIST_ARR 에 담는다. 처음 만나는 미완결 런에서 멈춘다
#  (sheetlog-auto.sh 와 같은 규칙 -- CONSECUTIVE, 건너뛰지 않는다).
NEWLIST_ARR=(); BLOCKED=""; SKIPPED_ARR=()
compute_gate() {
   local last=$1 rr n
   NEWLIST_ARR=(); BLOCKED=""; SKIPPED_ARR=()
   for rr in $(discover_runs); do
      n=$((10#$rr))
      [ "$n" -ge "$START_RUN" ] || continue
      [ "$n" -gt "$last" ] || continue
      if run_complete "$rr"; then
         #  완결이지만 서브런이 너무 적은 런 = 부팅 실패의 잔재. 표에 싣지 않고
         #  지나간다 (연속 규칙은 유지 -- 게이트를 막지 않는다).
         if [ "$RC_NF" -gt 0 ] && [ "$RC_NF" -lt "$MIN_SUBRUNS" ]; then
            SKIPPED_ARR+=("$n")
            continue
         fi
         NEWLIST_ARR+=("$n")
      elif [ "$RC_NF" -gt 0 ] && [ "$RC_NF" -lt "$MIN_SUBRUNS" ] && [ "$n" != "$(hb_run)" ]; then
         #  미완결이지만 FADC 파일이 기준 미만이고 지금 수집 중인 런도 아니다 = 부팅 실패의
         #  잔재가 PRD 를 영영 못 만드는 경우. 기다릴 것이 없으므로 건너뛴다.
         SKIPPED_ARR+=("$n")
         continue
      else
         BLOCKED=$n
         break
      fi
   done
}

run_stage() {          # run_stage <이름표> <명령...>
   local label=$1; shift
   log "[RUN ] $label"
   nice -n 15 ionice -c2 -n7 "$@" >>"$LOG" 2>&1
   local rc=$?
   if [ $rc -ne 0 ]; then log "[FAIL] $label (exit=$rc). 로그 : $LOG"; notify_fail "stage:$label" "런 서머리 발행이 막혔다 : 단계 $label 실패 (exit=$rc), run $NEWLIST. 로그 $LOG"
   else                   log "[OK  ] $label"
   fi
   return $rc
}

# ---- --status : 읽기 전용, 잠금을 잡지 않는다 (chainwatch.sh 와 같은 규칙) --
if [ "$STATUS" -eq 1 ]; then
   echo "websummary 상태  $(date '+%F %T')"
   echo "  params    : $PARAMS $( [ -r "$PARAMS" ] || echo '(없음 -- 기본값 사용)' )"
   echo "  tsv_dir   : $TSVDIR $( [ -d "$TSVDIR" ] || echo '★ 없음' )"
   echo "  webroot   : $WEBROOT"
   echo "  publish   : $PUBLISH   metrics_source : $METRICS_SOURCE   refresh_s : ${REFRESH_S}s"
   echo "  start_run : $START_RUN"
   #  ★ 알림 경로를 보여준다 -- 기본값이 $DIR 기준이던 탓에 585 회 막히는 동안 메일이 0 통이었고,
   #  그 사실이 어디에도 안 보였다(2026-10-10). 감시자 기동 로그의 'notify=' 줄과 같은 취지다.
   echo "  notify    : $NOTIFY$( [ -x "$NOTIFY" ] || echo '  ★ 실행할 수 없다 -- 알림이 조용히 빠진다' )"
   mountpoint -q /scratch 2>/dev/null && echo "  /scratch  : 마운트됨" || echo "  /scratch  : ★ 마운트 안 됨"
   SLR=$(state_last_run 2>/dev/null); case "$SLR" in ''|*[!0-9]*) SLR=0 ;; esac
   echo "  last_run  : $( [ "$SLR" -gt 0 ] && echo "$SLR" || echo '없음(0)' )  ($STATE)"
   #  ★ 잠금 파일은 열어 보지 않는다 -- exec N>"$LOCK" 은 없으면 만든다.
   #  --status 는 순수 읽기 전용이라야 한다(운영 요구사항). 잠금 상태가
   #  궁금하면 실행 자체를 한 번 걸어 보는 것으로 충분하다(즉시 물러난다).
   compute_gate "$SLR"
   if [ ${#NEWLIST_ARR[@]} -eq 0 ]; then
      echo "  새 완결 런 : 없음$( [ -n "$BLOCKED" ] && echo " (run $BLOCKED 에서 막힘 -- 후처리 미완)" )"
   else
      echo "  새 완결 런 : ${#NEWLIST_ARR[@]}개 (${NEWLIST_ARR[*]})$( [ -n "$BLOCKED" ] && echo "  다음은 run $BLOCKED 에서 막힘" )"
   fi
   [ ${#SKIPPED_ARR[@]} -gt 0 ] && echo "  건너뜀    : ${SKIPPED_ARR[*]} (FADC 파일 ${MIN_SUBRUNS}개 미만 -- 부팅 실패 런)"
   exit 0
fi

# ---- 두 번 겹쳐 돌지 않는다 --------------------------------------------
exec 9>"$LOCK" || exit 0
flock -n 9 || { log "이미 돌고 있다. 물러난다"; exit 0; }

mountpoint -q /scratch || { log "/scratch 가 없다. 이번 회차는 쉰다"; exit 0; }
[ -d "$TSVDIR" ] || { log "$TSVDIR 이 없다. 쉰다"; exit 0; }

export RUNSUM_OUT=$TSVDIR

LAST=0
if [ "$FORCE" -ne 1 ]; then
   t=$(state_last_run 2>/dev/null)
   case "$t" in ''|*[!0-9]*) : ;; *) LAST=$t ;; esac
fi
compute_gate "$LAST"
NEWLIST=$(IFS=,; echo "${NEWLIST_ARR[*]}")

# ---- --dry-run : 무엇을 할지만 찍고 아무것도 바꾸지 않는다 -------------
if [ "$DRY" -eq 1 ]; then
   [ ${#SKIPPED_ARR[@]} -gt 0 ] && log "[DRY] 건너뜀 : ${SKIPPED_ARR[*]} (FADC 파일 ${MIN_SUBRUNS}개 미만 -- 부팅 실패 런)"
   if [ ${#NEWLIST_ARR[@]} -eq 0 ]; then
      log "[DRY] 새로 처리할 완결 런이 없다 (start_run=$START_RUN, last_run=$LAST)"
      [ -n "$BLOCKED" ] && log "[DRY]   run $BLOCKED 에서 막혀 있다 (후처리 미완)"
   else
      log "[DRY] 처리했을 런 : $NEWLIST (${#NEWLIST_ARR[@]}개)"
      [ -n "$BLOCKED" ] && log "[DRY]   그 다음은 run $BLOCKED 에서 막혀 있다 (후처리 미완)"
      log "[DRY]   run-summary.sh --list $NEWLIST"
      log "[DRY]   dst-build.sh   --list $NEWLIST"
      log "[DRY]   metrics.sh     --list $NEWLIST  (+ ibd-summary 뒤 --verify-runs $NEWLIST 게이트, 전체 --verify 는 경고·자가치유)"
      log "[DRY]   ibd-summary.sh --list $NEWLIST"
      log "[DRY]   rate-trend.sh"
      log "[DRY]   veto-summary.sh --list $NEWLIST  (실패해도 WARN 뿐)"
      log "[DRY]   bg-trend.sh   (실패해도 WARN 뿐)"
      log "[DRY]   gen-runclass.sh $TSVDIR $TSVDIR/runclass.tsv  (실패해도 WARN 뿐, type='-' 로 계속)"
      log "[DRY]   gen-summary-html.sh $TSVDIR $TSVDIR/summary.html $METRICS_SOURCE $REFRESH_S"
      log "[DRY]   rsync [0-9][0-9]_*.png + summary.html -> $WEBROOT"
      if [ "$PUBLISH" = 1 ]; then log "[DRY]   publish_google.py --params $PARAMS"
      else                        log "[DRY]   (publish=0 이므로 로컬 생성까지만)"
      fi
   fi
   exit 0
fi

# ---- 시트 원장의 pending 을 먼저 민다 (2026-11-09 로컬 우선 등재) ---------------
#  망이 없던 동안 publish_google.py 가 원장(DAQ_runsummary)에만 적은 행을, 새 런이 없는 회차에도 시트로 보낸다.
#  ★ 시험(WEBSUMMARY_MON_DIR 이 기본값이 아님)에서는 실물 도구를 부르지 않는다 -- 운영 원장·구글에 닿는다.
if [ "$PUBLISH" = 1 ]; then
   LEDGER_TOOL=${WEBSUMMARY_LEDGER_TOOL:-}
   [ -z "$LEDGER_TOOL" ] && [ "$MON" = "$MON_DEFAULT" ] && LEDGER_TOOL=$REPO/tools/sheetlog/sheet_ledger.py
   LDIR=$(getp sheet_ledger_dir "")
   [ -n "$LDIR" ] && case "$LDIR" in /*) ;; *) LDIR=$REPO/$LDIR ;; esac
   if [ -n "$LEDGER_TOOL" ] && [ -r "$LEDGER_TOOL" ]; then
      fl=$(timeout 300 python3 "$LEDGER_TOOL" --flush --tab DAQ_runsummary ${LDIR:+--dir "$LDIR"} 2>&1 | grep -E '^(\[|기록함)' | grep -vE '^\[(OK|SKIP)\] DAQ_runsummary : (pending 0|원장 없음)')
      [ -n "$fl" ] && printf '%s\n' "$fl" | while read -r l; do log "원장 flush : $l"; done
   fi
fi

# ---- 새로 할 것이 없다 -- cron 이 시끄러우면 안 되므로 조용히 나간다 ---
if [ ${#NEWLIST_ARR[@]} -eq 0 ]; then
   [ "$FORCE" -eq 1 ] && log "[FORCE] 새로 처리할 완결 런이 없다 (start_run=$START_RUN)"
   if [ ${#SKIPPED_ARR[@]} -gt 0 ]; then
      #  건너뛴 런만 있다 -- 그 번호까지 상태를 전진시킨다 (매 회차 다시 훑지 않게)
      LAST_SKIP=${SKIPPED_ARR[$((${#SKIPPED_ARR[@]}-1))]}
      if [ "$LAST_SKIP" -gt "$LAST" ] && printf 'last_run=%s\n' "$LAST_SKIP" > "$STATE.tmp.$$" && mv -f "$STATE.tmp.$$" "$STATE"; then
         log "[SKIP] run ${SKIPPED_ARR[*]} : FADC 파일 ${MIN_SUBRUNS}개 미만(부팅 실패 런). 표에 싣지 않고 last_run=$LAST_SKIP"
      fi
   fi
   wd_stamp websummary
   exit 0
fi
[ ${#SKIPPED_ARR[@]} -gt 0 ] && log "[SKIP] run ${SKIPPED_ARR[*]} : FADC 파일 ${MIN_SUBRUNS}개 미만(부팅 실패 런). 표에 싣지 않는다"

# ---- 실행 ---------------------------------------------------------------
if [ "$STAGES_DISABLED" = 1 ]; then
   log "[TEST] WEBSUMMARY_STAGES_DISABLED=1 -- 단계 호출을 건너뛴다 (run $NEWLIST)"
else
   run_stage "run-summary"   "$MON/run-summary.sh"   --list "$NEWLIST" || exit 1
   run_stage "dst-build"     "$MON/dst-build.sh"     --list "$NEWLIST" || exit 1
   #  강한 veto DST(dst_m<N>/) : 날짜 기준 단계(dst_subdir) 와 런별 지표(metrics_dst_subdir, 2026-09-15) 가 읽는 판을 같이 만든다.
   #  런별 지표가 읽는 판은 실패하면 그 런의 지표 행이 영영 비므로 발행을 막는다(run_stage). daily 만 읽는 판은 WARN 만.
   CUTSFILE=${WEBSUMMARY_MONITORCUTS:-$REPO/config/monitorcuts.params}
   cutkey() { awk -F= -v k="$1" '$1 ~ "^[ \t]*"k"[ \t]*$" { sub(/^[ \t]+/, "", $2); sub(/[ \t#].*$/, "", $2); v = $2 } END { print v }' "$CUTSFILE" 2>/dev/null; }
   MSUB=$(cutkey dst_subdir); MMET=$(cutkey metrics_dst_subdir); MMET=${MMET:-dst}
   for SUB in $(printf '%s\n' "$MMET" "$MSUB" | grep -E '^dst_m[0-9]+$' | sort -u); do
      MM=${SUB#dst_m}
      if [ "$SUB" = "$MMET" ]; then
         run_stage "dst-build-m$MM" "$MON/dst-build.sh" --list "$NEWLIST" --muon-mode "$MM" || exit 1
      else
         log "[RUN ] dst-build --muon-mode $MM (run $NEWLIST, $SUB/)"
         nice -n 15 ionice -c2 -n7 "$MON/dst-build.sh" --list "$NEWLIST" --muon-mode "$MM" >>"$LOG" 2>&1 \
            && log "[OK  ] dst-build --muon-mode $MM" || log "[WARN] dst-build --muon-mode $MM 실패 -- daily 가 그 런을 건너뛴다"
      fi
   done
   run_stage "metrics-build" "$MON/metrics.sh"       --list "$NEWLIST" || exit 1
   run_stage "ibd-summary" "$MON/ibd-summary.sh" --list "$NEWLIST" || exit 1

   if [ "$MMET" != dst ]; then
      #  런별 지표가 강한 veto DST 를 읽으면 legacy(패널 AND veto, PRD 재독) 와는 뜻이 달라 대조할 수 없다 (2026-09-15)
      log "[SKIP] metrics-verify : metrics_dst_subdir=$MMET (legacy 페어링은 패널 AND veto 라 DST/legacy 대조가 뜻이 없다). 발행은 계속된다"
      rm -f "$FAILSTATE.warn" 2>/dev/null
   else
   #  ---- 게이트 : 이번에 싣는 런만 대조한다 (legacy 행은 방금 ibd-summary 가 만들었다) ----
   log "[RUN ] metrics-verify (run $NEWLIST)"
   nice -n 15 ionice -c2 -n7 "$MON/metrics.sh" --verify-runs "$NEWLIST" >>"$LOG" 2>&1
   vrc=$?
   if [ $vrc -ne 0 ]; then
      if [ "$METRICS_SOURCE" = legacy ]; then
         log "[WARN] metrics --verify 불일치 (run $NEWLIST) -- metrics_source=legacy 라 발행은 막지 않는다"
      else
         log "[FAIL] metrics --verify 불일치 (run $NEWLIST) -- metrics_source=$METRICS_SOURCE 라 발행을 막는다"
         notify_fail "verify:$NEWLIST" "런 서머리 발행이 막혔다 : run $NEWLIST 의 DST/legacy 대조 불일치 (metrics --verify-runs). 로그 $LOG"
         exit 1
      fi
   else
      log "[OK  ] metrics-verify (run $NEWLIST)"
   fi

   #  ---- 전체 대조 : 옛 런의 불일치는 발행을 막지 않는다. DST 쪽이 낡은 것(livetime 이 짧다)이면 한 번 스스로 다시 만든다 ----
   log "[RUN ] metrics-verify (전체)"
   VOUT=$(nice -n 15 ionice -c2 -n7 "$MON/metrics.sh" --verify 2>&1); vall=$?
   printf '%s\n' "$VOUT" >>"$LOG"
   if [ $vall -ne 0 ]; then
      STALE=$(printf '%s\n' "$VOUT" | awk '/\[DIFF\].*DST 쪽 livetime 이 짧다/ { sub(/^ *\[DIFF\] run /, ""); sub(/_.*/, ""); print }' | sort -u | paste -sd, -)
      if [ -n "$STALE" ]; then
         log "[HEAL] 옛 런 $STALE 의 DST 가 런이 덜 끝났을 때 만들어졌다 -- dst-build --force + metrics --force 로 다시 만든다"
         nice -n 15 ionice -c2 -n7 "$MON/dst-build.sh" --list "$STALE" --force >>"$LOG" 2>&1 \
            && nice -n 15 ionice -c2 -n7 "$MON/metrics.sh" --list "$STALE" --force >>"$LOG" 2>&1
         VOUT=$(nice -n 15 ionice -c2 -n7 "$MON/metrics.sh" --verify 2>&1); vall=$?
         printf '%s\n' "$VOUT" >>"$LOG"
      fi
      if [ $vall -ne 0 ]; then
         BADRUNS=$(printf '%s\n' "$VOUT" | awk '/\[DIFF\]/ { sub(/^ *\[DIFF\] run /, ""); sub(/_.*/, ""); print }' | sort -u | paste -sd, -)
         log "[WARN] 옛 런 $BADRUNS 의 DST/legacy 대조 불일치가 남아 있다 -- 발행은 막지 않는다. 한쪽을 다시 계산할 것 (DIFF 줄의 livetime 참조)"
         notify_fail "verify-old:$BADRUNS" "런 서머리 : 옛 런 $BADRUNS 의 DST/legacy 대조 불일치 (발행은 계속된다). 로그 $LOG 의 DIFF 줄을 볼 것" "$FAILSTATE.warn"
      else
         log "[OK  ] metrics-verify (전체)"; rm -f "$FAILSTATE.warn" 2>/dev/null
      fi
   else
      log "[OK  ] metrics-verify (전체)"; rm -f "$FAILSTATE.warn" 2>/dev/null
   fi
   fi   # MMET = dst
   run_stage "rate-trend"  "$MON/rate-trend.sh"                    || exit 1

   #  날짜 기준 계산 + 스펙트럼 (daily_summary.tsv · 32~40_*.png, 2026-09-14). 런별 표와 별개. 발행을 막지 않는다 (WARN 만) --
   #  전 런을 다시 세므로 10 분대가 든다. 실패해도 런별 표·시트는 그대로 나간다.
   log "[RUN ] daily"
   nice -n 15 ionice -c2 -n7 "$MON/daily.sh" >>"$LOG" 2>&1
   drc=$?
   if [ $drc -ne 0 ]; then log "[WARN] daily 실패 (exit=$drc) -- 날짜별 표·스펙트럼은 이번 회차에 갱신되지 않는다"; else log "[OK  ] daily"; fi

   #  VETO 패널 반응·veto 계수율 (veto_summary.tsv + 29~31_veto_*.png). 발행을 막지 않는다.
   log "[RUN ] veto-summary"
   nice -n 15 ionice -c2 -n7 "$MON/veto-summary.sh" --list "$NEWLIST" >>"$LOG" 2>&1
   vsrc=$?
   if [ $vsrc -ne 0 ]; then log "[WARN] veto-summary 실패 (exit=$vsrc) -- Panels 열과 veto 추이만 빠진다"
   else                     log "[OK  ] veto-summary"
   fi

   #  배경 지표 추이(18~28_bg_*.png, 배경 레시피 v2). 발행을 막지 않는다 --
   #  metrics_summary 가 schema 2 가 아니면 [SKIP] 을 찍고 0 으로 나온다.
   log "[RUN ] bg-trend"
   nice -n 15 ionice -c2 -n7 "$MON/bg-trend.sh" >>"$LOG" 2>&1
   bgrc=$?
   if [ $bgrc -ne 0 ]; then log "[WARN] bg-trend 실패 (exit=$bgrc) -- 배경 추이 그림만 빠진다"
   else                     log "[OK  ] bg-trend"
   fi

   #  type(physics/calibration/test) 열의 유일한 생산자(컨트롤러 판정 R9).
   #  실패해도 발행을 막지 않는다 -- WARN 만 남기고 지나가면 gen-summary-html.sh
   #  가 runclass.tsv 를 못 찾아 type 열을 전부 '-' 로 낸다(그 스크립트의
   #  키 조회 fallback). metrics-verify 와 같은 이유로 run_stage 를 안 쓴다 --
   #  실패를 곧장 exit 1 로 넘기지 않아야 해서다.
   log "[RUN ] gen-runclass"
   nice -n 15 ionice -c2 -n7 "$MON/gen-runclass.sh" "$TSVDIR" "$TSVDIR/runclass.tsv" >>"$LOG" 2>&1
   rcrc=$?
   if [ $rcrc -ne 0 ]; then
      log "[WARN] gen-runclass 실패 (exit=$rcrc) -- type 열은 이번 회차에 '-' 로 뜬다"
   else
      log "[OK  ] gen-runclass"
   fi

   run_stage "gen-summary-html" "$MON/gen-summary-html.sh" \
      "$TSVDIR" "$TSVDIR/summary.html" "$METRICS_SOURCE" "$REFRESH_S" || exit 1

   #  컨트롤러 판정 R2 -- publish_google.py 는 webroot 만 읽는다. 복사 없이는
   #  발행이 빈다. rsync -a, 로컬(같은 기계 안 두 경로).
   log "[RUN ] webroot 복사"
   mkdir -p "$WEBROOT" || { log "[FAIL] webroot 를 만들 수 없다 : $WEBROOT"; notify_fail "webroot" "런 서머리 발행이 막혔다 : webroot 를 만들 수 없다 ($WEBROOT)"; exit 1; }
   if [ ! -r "$TSVDIR/summary.html" ]; then
      log "[FAIL] $TSVDIR/summary.html 이 없다"; notify_fail "nohtml" "런 서머리 발행이 막혔다 : $TSVDIR/summary.html 이 없다"; exit 1
   fi
   pngs=("$TSVDIR"/[0-9][0-9]_*.png)          # 2026-09-14 : 번호 붙은 이름 (01~31). 옛 rate_trend_*/bg_trend_*/veto_* 는 안 실린다
   pngs=($(for f in "${pngs[@]}"; do [ -e "$f" ] && echo "$f"; done))
   nice -n 15 ionice -c2 -n7 rsync -a "${pngs[@]}" "$TSVDIR/summary.html" "$WEBROOT/" >>"$LOG" 2>&1
   rc=$?
   if [ $rc -ne 0 ]; then log "[FAIL] webroot 복사 (exit=$rc)"; notify_fail "rsync:$rc" "런 서머리 발행이 막혔다 : webroot 복사 실패 (rsync exit=$rc)"; exit 1; fi
   log "[OK  ] webroot 복사 (${#pngs[@]}개 png + summary.html)"

   if [ "$PUBLISH" = 1 ]; then
      #  ★ 2026-10-10 : run_stage 를 쓰지 않는다 -- 종료코드 하나로는 '시트가 막혔다' 와
      #  '그림만 못 바꿨다' 를 가를 수 없다. 시트 쓰기 실패(종료코드≠0)는 그대로 막고,
      #  드라이브 교체 실패는 publish_google.py 가 종료코드 0 + '[WARN] drive N/M 교체
      #  실패' 한 줄로 알려 오므로 여기서 경고로만 처리한다. 그림 이름이 NN_*.png 로
      #  바뀐 뒤 map_file 의 옛 이름이 전부 '로컬 png 없음' 이 되어 매시 발행 전체가
      #  막혔고 last_run 이 4345 에 묶였다 (§11.212. 그 내내 시트는 정상이었다).
      #  ★ 출력은 예전처럼 >>"$LOG" 로 흘린다 -- $( ) 로 받으면 publish 가 도중에 죽을 때
      #  그 단계 출력이 로그에 한 줄도 안 남고, 하필 잃는 줄이 '[SHEET] N 행 추가 + 되대조
      #  통과' 다. 이 스크립트의 되돌릴 수 없는 유일한 부작용의 감사 흔적이다. 그래서 단계
      #  전에 로그 크기를 재 두고 그 지점부터만 WARN 줄을 찾는다.
      log "[RUN ] publish"
      LOGPOS=$(wc -c < "$LOG" 2>/dev/null || echo 0)
      nice -n 15 ionice -c2 -n7 "$MON/publish_google.py" --params "$PARAMS" >>"$LOG" 2>&1; prc=$?
      if [ $prc -ne 0 ]; then
         log "[FAIL] publish (exit=$prc). 로그 : $LOG"
         notify_fail "stage:publish" "런 서머리 발행이 막혔다 : 단계 publish 실패 (exit=$prc), run $NEWLIST. 시트 쓰기가 실패한 것이다. 로그 $LOG"
         exit 1
      fi
      #  경고 상태는 $FAILSTATE.warn 과 따로 둔다 -- 그 파일은 metrics-verify(전체)가
      #  맞을 때마다 지워 버리므로, 같이 쓰면 매시 경고 메일이 다시 나간다.
      DWARN=$(tail -c "+$((LOGPOS + 1))" "$LOG" 2>/dev/null | grep -m1 '^\[WARN\] drive ')
      if [ -n "$DWARN" ]; then
         log "[WARN] publish : $DWARN -- 시트 발행은 성공했다. 발행을 막지 않는다"
         #  서명에서 개수·파일명을 뺀다 -- 사람이 그림을 몇 장씩 올리는 이행기에는
         #  '7/20 -> 9/20' 처럼 회차마다 숫자가 바뀌어 메일이 되풀이된다. 사유만 쓴다.
         DSIG=$(printf '%s\n' "$DWARN" | sed -e 's/^\[WARN\] drive [0-9]*\/[0-9]* 교체 실패 (//' -e 's/)$//' -e 's/[0-9]* : [^/]*//g')
         notify_fail "drive:$DSIG" "런 서머리 : 드라이브 그림 교체가 실패했다 ($DWARN). 시트 발행은 성공했고 다음 회차도 계속 발행한다. config/websummary.map 의 이름이 지금 그림 이름(NN_*.png)과 맞는지 볼 것 -- 새 그림을 드라이브 폴더에 올린 뒤 publish_google.py --params $PARAMS --init 으로 map 을 다시 만든다. 로그 $LOG" "$FAILSTATE.drive"
      else
         log "[OK  ] publish"
         rm -f "$FAILSTATE.drive" 2>/dev/null
      fi
      #  망이 없으면 publish_google.py 는 원장에만 적고 0 을 낸다 (2026-11-09). 막지 않고 한 줄 남긴다
      tail -c "+$((LOGPOS + 1))" "$LOG" 2>/dev/null | grep -q '^\[SHEET\].*보류' && \
         log "[WARN] publish : 시트 보류 (망 없음) -- 로컬 원장에 적혔다. 다음 회차·망 복귀 때 원장에서 민다"
   else
      log "[SKIP] publish=0 -- 로컬 생성까지만"
   fi
fi

# ---- 성공 -- 상태 전진 (임시파일 + rename 로 원자적으로) ----------------
#  ★ 리뷰 지적 (Finding 1) -- 이 대입 자체가 이 스크립트가 존재하는 이유다.
#  쓰기가 실패했는데도 [DONE]/exit 0 을 내면 다음 회차가 '이미 했다'고
#  믿고 건너뛴다. && 체인의 성공 여부로 반드시 분기할 것.
LAST_NEW=${NEWLIST_ARR[$((${#NEWLIST_ARR[@]}-1))]}
for sk in "${SKIPPED_ARR[@]}"; do [ "$sk" -gt "$LAST_NEW" ] && LAST_NEW=$sk; done
if printf 'last_run=%s\n' "$LAST_NEW" > "$STATE.tmp.$$" && mv -f "$STATE.tmp.$$" "$STATE"; then
   log "[DONE] run $NEWLIST 처리 완료. last_run=$LAST_NEW (publish=$PUBLISH)$( [ -n "$BLOCKED" ] && echo "  다음은 run $BLOCKED 에서 막힘")"
   clear_fail
   wd_stamp websummary
   exit 0
else
   log "[FAIL] 상태 파일을 쓰지 못했다 : $STATE -- run $NEWLIST 처리는 실제로 끝났으나 기록되지 않았다. 다음 회차가 같은 런부터 다시 시도한다"
   rm -f "$STATE.tmp.$$" 2>/dev/null
   exit 1
fi
