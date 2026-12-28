#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  chainwatch.sh - 수집 뒤쪽 사슬이 조용히 멈춘 것을 사람에게 알린다.
#
#  사용 :
#     chainwatch.sh [--params <파일>] [--min-rate HZ] [--consecutive N]
#                   [--warmup SEC] [--realert-min M] [--rotate-gap SEC]
#                   [--status] [--dry-run] [--no-notify]
#
#  왜 필요한가 (2026-09-01 에 두 번 다 아팠다)
#     1) /scratch 가 빠지자 postrun 이 죽었는데 아무 알림이 없었다.
#        사람이 pane 을 들여다보기 전까지 몇 시간을 몰랐다.
#     2) PMT HV 가 내려가 계수가 0 이 됐는데 알림이 없었다. 감시자의
#        stall 검사는 재시작만 되풀이해 런 번호만 태운다 (4319 · 4320).
#
#  무엇을 보는가
#     chain_down   /scratch 마운트 · postrun · dataflow 중 하나가 없다
#     rate_low     수집은 도는데 ADC 별 계수율 최솟값이 문턱 아래다
#     rate_high    ★ 비정상 기준 (2026-09-14 사용자 지시) : ADC 별 계수율 최댓값이 chain_alarm_rate(30,000 Hz) 이상이면
#                  그 자리에서 알람 + 책임자 메일. chain_warn_rate(20,000 Hz) 이상이면 경고 문구만 (로그·--status). 잡음 트리거
#                  (전원 재투입 뒤 설정 소실 = 23,527 Hz, §11.119) 이 그 모양이다
#     rotate       런 번호가 바뀌었고 이전 런이 정상 마감(onlbit=1) + 간격이 짧다
#                  -> 책임자에게만 (정상 로테이션)
#     resumed      런 번호가 바뀌었는데 이전 런이 실패했거나 간격이 길다
#                  -> 문제 뒤 다시 정상 가동. 전문가 목록 + 책임자
#                  (2026-09-09 사용자 지시. 감시자는 실패만 알리고 정상 교체는
#                   알리지 않으므로 여기서 본다. 새 런이 warmup 을 넘겨 계수율이
#                   잡힌 뒤에만 판정하고, 그 전에는 다음 주기로 미룬다)
#
#  ★ 합이나 평균이 아니라 '최솟값' 을 본다. 한 보드만 죽으면 합·평균은
#    멀쩡해 보인다 (usb-recover.sh 와 같은 이유. §11.56)
#
#  ★ 운용 중일 때만 본다. tmux 세션 'daq' 도 없고 감시자도 없으면
#    사람이 일부러 세운 것이므로 아무 말도 하지 않는다.
#
#  ★ 이 스크립트는 실패로 죽지 않는다 (daq-notify.sh 와 같은 원칙).
#    감시가 스스로 넘어지면 없느니만 못하다. 종료코드는 언제나 0 이다.
#
#  ★ CLI 옵션이 params 파일보다 우선한다 (친 대로 동작한다).
#
#  현장 작업 기록 (scripts/fieldlog.sh, 2026-12-27) : 회차 사이의 변화를 한 줄씩 남긴다 (--status · --dry-run 은 안 남긴다)
#     hold_set / hold_clear   멈춤 파일이 생김 / 사라짐 (who = 파일 소유자, what = 파일 첫 줄 -- 사람이 사유를 적어 둔다)
#     reboot                  재부팅을 처음 본 회차
#     sup_stop / sup_start    감시자가 사람 손으로 섰다고(또는 --max-cycles · --dry-run 으로 스스로 끝났다고) 처음 판정한 회차 / 감시자가 다시 보인 회차
#
#  바깥 감시용 한 파일 요약 (2026-12-27) : 실제 회차마다 $WATCHDOG_DIR/summary.txt (key=value, 임시 파일 + rename).
#     PC 밖에서 이 파일 하나만 읽어 판단한다 (규칙은 docs/ALARM.md '바깥에서 보는 법'). --status · --dry-run 은 안 쓴다.
#     ★ 주소 · 자격증명 · 망 주소를 싣지 않는다 (파일 경로 · 이름 · 숫자만)
#
#  cron 예 (5분마다 점검. 조건이 이어지면 realert-min 간격으로만 알린다) :
#     */5 * * * * <저장소>/scripts/chainwatch.sh >/dev/null 2>&1
# ---------------------------------------------------------------------
set -u

DIR=$(cd "$(dirname "$0")/.." && pwd)
NOTIFY=$DIR/scripts/daq-notify.sh
PARAMS=$DIR/config/notify.params
#  메일 인증 실패(mailq-send.authfail) 를 --status 에 ★ 한 줄로 (2026-12-08). 없으면 조용히 넘어간다
# shellcheck source=/dev/null
. "$DIR/scripts/mailauth-lib.sh" 2>/dev/null || mailauth_status_line() { return 1; }
#  감시의 감시 : 회차를 제대로 마치면 성공 표식 (scripts/watchdog-lib.sh, 2026-12-27). 없어도 죽지 않는다
# shellcheck source=/dev/null
. "$DIR/scripts/watchdog-lib.sh" 2>/dev/null; type wd_stamp >/dev/null 2>&1 || wd_stamp() { :; }
type wd_dur >/dev/null 2>&1 || wd_dur() { local s=${1:-0}; case "$s" in ''|*[!0-9]*) echo "?"; return 0 ;; esac; printf '%d시간 %02d분' $(( s / 3600 )) $(( s % 3600 / 60 )); }   # H1 이 쓴다 (watchdog-lib 없을 때)
#  망 단절 · 드릴 (감시의 감시 판정 보류용). 없으면 '아님' (보류하지 않는다)
# shellcheck source=/dev/null
. "$DIR/scripts/netsync-lib.sh" 2>/dev/null || { netsync_is_down() { return 1; }; drill_active() { return 1; }; }
type drill_active >/dev/null 2>&1 || drill_active() { return 1; }
#  운영 표식 (--status 에 한 줄, scripts/ops-guard-lib.sh)
# shellcheck source=/dev/null
. "$DIR/scripts/ops-guard-lib.sh" 2>/dev/null || ops_guard_line() { echo "운영 표식 : (ops-guard-lib.sh 없음)"; }

STATE=${CHAINWATCH_STATE:-/Data_ssd/LOG/chainwatch.state}
LOG=${CHAINWATCH_LOG:-/Data_ssd/LOG/chainwatch.log}
#  ★ 시험은 갈아끼운다. 고정 경로면 운영 cron 과 잠금이 겹쳐 시험의 한 회차가
#    '이미 실행 중' 으로 조용히 빠지고 시험이 들쭉날쭉 깨진다 (2026-11-05 실측 4/41)
LOCK=${CHAINWATCH_LOCK:-/Data_ssd/LOG/.chainwatch.lock}

#  바깥 명령. 시험은 전부 가짜로 갈아끼운다 (tmux send-keys · kill 이 진짜로 나가지 않게)
TMUX_BIN=${CHAINWATCH_TMUX:-tmux}
PGREP_BIN=${CHAINWATCH_PGREP:-pgrep}
KILL_BIN=${CHAINWATCH_KILL:-kill}
MOUNTPOINT_BIN=${CHAINWATCH_MOUNTPOINT:-mountpoint}
PROC_ROOT=${CHAINWATCH_PROC:-/proc}
PS_FILE=${CHAINWATCH_PS:-}            # 'pid args' 줄. 비면 진짜 ps
DF_FILE=${CHAINWATCH_DF_FILE:-}       # '경로 여유GB' 줄. 비면 진짜 df
IDLE_PIDS=${CHAINWATCH_IDLE_PIDS-unset}   # pane 셸이 놀고 있다고 볼 pid 목록 (시험용)
SUPLOG=${CHAINWATCH_SUPLOG:-/Data/LOG/rcsupervisor.log}
DAQTMUX=${CHAINWATCH_DAQTMUX:-$DIR/scripts/daq-tmux.sh}
RCTERM_PARAMS=${CHAINWATCH_RCTERM_PARAMS:-$DIR/config/rcterm.params}
SESSION=${CHAINWATCH_SESSION:-daq}
#  ★ 멈춤 파일. 사람이 손으로 작업하는 동안 이것을 만들어 두면 pane 자동 재기동(D-3 · D-4)을 하지 않는다.
#    알림은 그대로 나간다.   touch /Data_ssd/LOG/chainwatch.hold   ...   rm /Data_ssd/LOG/chainwatch.hold
HOLD=${CHAINWATCH_HOLD:-/Data_ssd/LOG/chainwatch.hold}
FIELDLOG=${CHAINWATCH_FIELDLOG:-$DIR/scripts/fieldlog.sh}   # 현장 작업 기록 (2026-12-27). 없어도 죽지 않는다
#  바깥 감시용 요약 (2026-12-27). 비면 $WATCHDOG_DIR/summary.txt
SUMMARY_FILE=${CHAINWATCH_SUMMARY:-}
ALARM_STATE_FILE=${CHAINWATCH_ALARM_STATE:-/Data/LOG/daq-alarm.state}   # daq-alarm.sh 가 울리는 동안 있는 파일
DQ_STATE=${CHAINWATCH_DQ_STATE:-/Data_ssd/LOG/dqwatch/state.json}
FW_STATE=${CHAINWATCH_FW_STATE:-/Data_ssd/LOG/faultwatch/state}
#  이번 부팅 시각. 감시자가 이보다 먼저 끝났으면 정전·재부팅으로 끝난 것이다 -> 다시 띄우지 않는다 (CLAUDE.md 10, 11.225)
BOOT_EPOCH=${CHAINWATCH_BTIME:-$(awk '$1 == "btime" { print $2 }' /proc/stat 2>/dev/null)}
SUP_HB=${CHAINWATCH_SUP_HB:-}         # 감시자 대기 상태 파일. 비면 <heartbeat>.sup
#  pane 의 마지막 줄이 '맨 프롬프트' 인가 (끝이 $ # > 이고 그 뒤에 친 글자가 없다)
PROMPT_RE=${CHAINWATCH_PROMPT_RE:-'[$#>]$'}

HB=/Data/LOG/rcterm.hb
NFS_ROOT=/scratch
MINRATE=400          # ADC 별 계수율 최솟값의 문턱 [Hz]. (2026-09-14 veto 문턱 조정 뒤 정상은 ~300 Hz — params 에서 100)
WARNRATE=20000       # ADC 별 계수율 최댓값이 이 이상이면 경고 문구 (알림 없음)
ALARMRATE=30000      # 이 이상이면 rate_high 알림 = 알람 + 책임자 메일 (연속 조건 없이 즉시)
CONSEC=2             # 이만큼 연속으로 이상이어야 알린다 (일시적 흔들림 무시)
WARMUP=180           # 런 시작 후 이 시간[초] 안에는 계수율을 판정하지 않는다
REALERT_MIN=60       # 이상이 이어질 때 다시 알리는 간격 [분]
HB_MAX_AGE=120       # heartbeat 가 이보다 오래되면 '수집 중이 아니다'
DBFILE=/Data_ssd/runcatalog.db   # 런 교체 판정에 이전 런의 onlbit·etime 을 읽는다
ROTATE_GAP=600       # 이전 런 종료 -> 새 런 시작 간격이 이보다 길면 '사람이 세웠다 올린 것'
RATE_STOP=1          # rate_high 때 감시자에 SIGUSR1 (현재 런 정상 마감 뒤 cooldown 재기동). 런당 한 번
SSD_ROOT=/Data_ssd; MID_ROOT=/data
SSD_MIN_GB=700       # /Data_ssd 여유가 이보다 적으면 disk_low 메일 (dataflow 의 min_free_gb 와 같은 뜻)
SSD_ALARM_GB=200     # 이보다 적으면 알람 + 메일
MID_MIN_GB=3000      # /data 여유 문턱 (메일)
MID_ALARM_GB=500     # /data 알람 문턱
SUP_AUTORESTART=1    # 감시자가 FATAL 로 끝났으면 pane 에서 다시 띄운다 (시간당 1 회, 하루 상한)
SUP_RESTART_DAILY=3  # 하루 상한 -- 보드가 정말 죽었으면 매시 런 번호 5 개씩 태운다
AUTORESTART=1        # postrun · dataflow 가 죽었으면 pane 에서 다시 띄운다 (시간당 1 회)
SUP_RESTART_AFTER_MIN=30   # 감시자가 끝난 뒤(마지막 [SUP] 줄) 이만큼 지나야 다시 띄운다 -- 사람이 손대는 중일 수 있다
SUP_MAX_AGE=900      # 감시자 대기 상태 파일(time=)이 이보다 오래되면 믿지 않는다
TAIL_FINISH=0        # 1 이면 비정상으로 끝난 런의 꼬리를 scripts/tailfinish.sh 로 자동 마감한다 (params chain_tailfinish)
TAILFINISH=${CHAINWATCH_TAILFINISH:-$DIR/scripts/tailfinish.sh}
SUP_RESTART_MANUAL=0 # 1 이면 사람이 'rcsupervisor stop' 으로 세운 감시자도 SUP_RESTART_AFTER_MIN 뒤 다시 띄운다 (세워 두려면 멈춤 파일)
#  ---- 감시의 감시 (watchdog, 2026-12-27) ----
WATCHDOG_LIST=${CHAINWATCH_WATCHDOG_LIST:-$DIR/config/watchdog.list}   # 없으면 아래 내장 표
POSTRUN_LAG_MAX=30   # 수집 중 heartbeat 서브런 - 그 런의 PRD 개수가 이보다 크면 (연속 2 회) watchdog_stale postrun_lag
MAIL_STALL_MIN=120   # 메일 큐의 가장 오래된 메일 · 인증 실패 상태가 이 분을 넘으면 소리 알람 (메일로는 알릴 수 없다)
IDLE_MIN=60               # 수집이 돌지 않는데 멈춤 파일(hold)도 없이 이 분을 넘으면 daq_idle (2026-12-27 H1)
MAIL_FAILED_WINDOW_H=24   # 두 큐의 failed/ 에 이 시간 안에 새로 들어온 메일이 있으면 같은 소리 알람 한 번 (mailq-send 가 5 회 뒤 포기한 것)
POSTRUN_PARAMS=${CHAINWATCH_POSTRUN_PARAMS:-$DIR/config/postrun.params}   # late_wait_min + lag + 5 가 postrun_lag 문턱의 아래 한계
MAIL_QUEUE=/Data_ssd/LOG/MAILQ                       # daq-notify 가 못 보낸 것 (notify.params 의 mail_queue)
MAILQ_EXTRA=${CHAINWATCH_MAILQ_DIRS:-/scratch/MAILQ}   # 저장소 서버가 떨군 것. NFS 밑이면 마운트돼 있을 때만 본다
ALARM_BIN=${CHAINWATCH_ALARM:-$DIR/scripts/daq-alarm.sh}
RAW_ROOTS=${CHAINWATCH_RAW_ROOTS:-/Data_ssd/RAW /data/RAW /scratch/RAW}
STATUS=0; DRY=0; NONOTIFY=0
GATE=auto            # auto | on | off   (off/on 은 시험용 강제)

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
         heartbeat)          HB=$v ;;
         chain_nfs_root)     NFS_ROOT=$v ;;
         chain_min_rate)     MINRATE=$v ;;
         chain_warn_rate)    WARNRATE=$v ;;
         chain_alarm_rate)   ALARMRATE=$v ;;
         chain_consecutive)  CONSEC=$v ;;
         chain_warmup_sec)   WARMUP=$v ;;
         chain_realert_min)  REALERT_MIN=$v ;;
         chain_hb_max_age)   HB_MAX_AGE=$v ;;
         chain_dbfile)       DBFILE=$v ;;
         chain_rotate_gap_sec) ROTATE_GAP=$v ;;
         chain_rate_stop)    RATE_STOP=$v ;;
         chain_ssd_root)     SSD_ROOT=$v ;;
         chain_mid_root)     MID_ROOT=$v ;;
         chain_min_free_gb)  SSD_MIN_GB=$v ;;
         chain_disk_alarm_gb) SSD_ALARM_GB=$v ;;
         chain_mid_min_free_gb) MID_MIN_GB=$v ;;
         chain_mid_alarm_gb) MID_ALARM_GB=$v ;;
         chain_sup_autorestart) SUP_AUTORESTART=$v ;;
         chain_sup_autorestart_daily) SUP_RESTART_DAILY=$v ;;
         chain_autorestart)  AUTORESTART=$v ;;
         chain_sup_restart_after_min) SUP_RESTART_AFTER_MIN=$v ;;
         chain_sup_standby_max_age) SUP_MAX_AGE=$v ;;
         chain_sup_restart_manual) SUP_RESTART_MANUAL=$v ;;
         chain_hold_file)    HOLD=$v ;;
         chain_tailfinish)   TAIL_FINISH=$v ;;
         chain_watchdog_list) WATCHDOG_LIST=$v ;;
         chain_postrun_lag_max) POSTRUN_LAG_MAX=$v ;;
         mail_stall_alarm_min) MAIL_STALL_MIN=$v ;;
         mail_failed_window_h) case "$v" in ''|*[!0-9]*) ;; *) MAIL_FAILED_WINDOW_H=$v ;; esac ;;
         chain_idle_alarm_min) case "$v" in ''|*[!0-9]*) ;; *) IDLE_MIN=$v ;; esac ;;
         mail_queue)         MAIL_QUEUE=$v ;;
         alarm_state)        ALARM_STATE_FILE=$v ;;
         chain_summary_file) SUMMARY_FILE=$v ;;
      esac
   done < "$f"
}

#  ★ params 파일을 먼저 읽고, 그 다음 CLI 가 덮어쓴다 -- 친 대로 동작한다.
#    (usb-recover.sh 는 반대 순서다. 여기서는 --min-rate 를 손으로 주고
#     시험하는 일이 잦아 CLI 가 이기게 했다.)
for i in $(seq 1 $#); do
   eval "a=\${$i}"
   if [ "$a" = "--params" ]; then j=$(( i + 1 )); eval "PARAMS=\${$j:-$PARAMS}"; fi
done
load_params "$PARAMS"
#  시험용 : 운영 큐 자리를 읽지 않게 (params 의 mail_queue 보다 이긴다)
[ -n "${CHAINWATCH_MAILQ:-}" ] && MAIL_QUEUE=$CHAINWATCH_MAILQ

while [ $# -gt 0 ]; do
   case "$1" in
      --params)       shift 2 ;;
      --min-rate)     MINRATE=$2; shift 2 ;;
      --warn-rate)    WARNRATE=$2; shift 2 ;;
      --alarm-rate)   ALARMRATE=$2; shift 2 ;;
      --consecutive)  CONSEC=$2; shift 2 ;;
      --warmup)       WARMUP=$2; shift 2 ;;
      --realert-min)  REALERT_MIN=$2; shift 2 ;;
      --heartbeat)    HB=$2; shift 2 ;;
      --state)        STATE=$2; shift 2 ;;
      --log)          LOG=$2; shift 2 ;;
      --gate)         GATE=$2; shift 2 ;;      # auto|on|off  (시험용)
      --dbfile)       DBFILE=$2; shift 2 ;;
      --rotate-gap)   ROTATE_GAP=$2; shift 2 ;;
      --notify)       NOTIFY=$2; shift 2 ;;    # 시험용 : 가짜 알림기
      --alarm)        ALARM_BIN=$2; shift 2 ;; # 시험용 : 가짜 소리 알람 (메일 막힘). --no-notify 면 이것도 안 부른다
      --status)       STATUS=1; shift ;;
      --dry-run)      DRY=1; shift ;;
      --no-notify)    NONOTIFY=1; shift ;;
      -h|--help)      sed -n '2,34p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *) echo "모르는 옵션 : $1" >&2; exit 2 ;;
   esac
done

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG" 2>/dev/null; }
say() { [ "$STATUS" -eq 1 ] || [ "$DRY" -eq 1 ] && printf '%s\n' "$*"; return 0; }

# ---- 프로세스 확인 ---------------------------------------------------
#  ★ pgrep -f 를 그대로 쓰지 말 것. 저장소 경로에 'rcterm' 이 들어 있어
#    자기 셸과 조상까지 잡힌다 (§11.67 · §11.119). 조상을 빼고 센다.
proc_alive() {           # $1 = 확장정규식
   local pat=$1 mine=" $$ $PPID " p=$PPID i
   for i in 1 2 3 4 5 6; do
      p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' ')
      { [ -n "$p" ] && [ "$p" != 0 ]; } || break
      mine="$mine$p "
   done
   ps_lines | while read -r pid args; do
      case "$mine" in *" $pid "*) continue ;; esac
      printf '%s\n' "$args"
   done | grep -Eq "$pat"
}

ps_lines() { if [ -n "$PS_FILE" ]; then cat "$PS_FILE" 2>/dev/null; else ps -eo pid=,args= 2>/dev/null; fi; }
is_mounted() { "$MOUNTPOINT_BIN" -q "$1" 2>/dev/null; }

hb_field() { sed -n "s/^$1=//p" "$HB" 2>/dev/null | head -1; }
#  ADC 별 계수율. ★ 순간값 sr= 을 먼저 본다 (2026-11-03 사고 : 누적 평균 ar= 은 17 시간을 7 kHz 로
#  돈 런에서 순간 41.7 kHz 에도 7.6 k 에 머물러 30 kHz 가드가 침묵했다, CLAUDE.md 11.227).
#  sr= 이 없는 옛 heartbeat 만 ar= 로 물러난다.
hb_rates() {
   sed -n 's/^daq[0-9]*=//p' "$HB" 2>/dev/null | awk '{
      v = ""; a = ""
      for (i = 1; i <= NF; i++) { if ($i ~ /^sr=/) v = substr($i, 4); if ($i ~ /^ar=/) a = substr($i, 4) }
      if (v == "") v = a
      if (v != "") print v
   }'
}
hb_rate_kind() { grep -q '^daq[0-9]*=.* sr=' "$HB" 2>/dev/null && echo "순간 sr" || echo "평균 ar"; }
hb_age()   { local t; t=$(stat -c %Y "$HB" 2>/dev/null) || return 1
             echo $(( $(date +%s) - ${t:-0} )); }

# ---- 상태 파일 -------------------------------------------------------
st_get() { [ -r "$STATE" ] && sed -n "s/^$1=//p" "$STATE" 2>/dev/null | head -1; }
st_set() {                                  # 키=값 을 갈아끼운다
   local k=$1 v=$2 tmp
   tmp=$(mktemp "${STATE}.XXXXXX" 2>/dev/null) || return 0
   { [ -r "$STATE" ] && grep -v "^$k=" "$STATE" 2>/dev/null; echo "$k=$v"; } > "$tmp" 2>/dev/null
   mv -f "$tmp" "$STATE" 2>/dev/null || rm -f "$tmp"
}

# ---- warmup (벽시계 + daqtime) ---------------------------------------
#  ★ warmup 은 daqtime 만으로 재지 않는다 (2026-11-08 run 4441~4445 : 사건이 0 인 런은 DAQ 의
#    경과시간(QUERYTRGINFO m2)도 0 에 머물러 daqtime=0 -> 5 시간 동안 영원히 warmup 으로 읽혀
#    rate_low 도 런 교체 판정도 돌지 않았다). 런 번호를 처음 본 시각을 상태 파일에 남기고
#    (run_first_seen=<run> <epoch>), daqtime 과 벽시계 중 하나라도 WARMUP 을 넘으면 판정한다.
RUN_SEEN=""
note_run_seen() {
   local cur pr pt now
   cur=$(hb_field run); case "$cur" in ''|*[!0-9]*) RUN_SEEN=""; return 0 ;; esac
   now=$(date +%s)
   read -r pr pt <<< "$(st_get run_first_seen)"
   if [ "${pr:-}" = "$cur" ] && [ -n "${pt:-}" ]; then RUN_SEEN=$pt; return 0; fi
   RUN_SEEN=$now
   [ "$DRY" -eq 1 ] || st_set run_first_seen "$cur $now"
   return 0
}
warm_enough() {
   local d; d=$(hb_field daqtime)
   awk -v d="${d:-0}" -v w="$WARMUP" 'BEGIN{ exit !(d+0 >= w+0) }' && return 0
   [ -n "$RUN_SEEN" ] || return 1
   [ $(( $(date +%s) - RUN_SEEN )) -ge "$WARMUP" ]
}

# ---- 운용 중인가 -----------------------------------------------------
#  tmux 세션도 없고 감시자도 없으면 사람이 일부러 세운 것이다. 조용히 있는다.
gate_on() {
   case "$GATE" in on) return 0 ;; off) return 1 ;; esac
   "$TMUX_BIN" has-session -t "$SESSION" 2>/dev/null && return 0
   "$PGREP_BIN" -x rcsupervisor >/dev/null 2>&1 && return 0
   return 1
}

# =====================================================================
#  점검
# =====================================================================
DOWN=""       # chain_down 사유
RATE_MSG=""   # rate_low 사유
HIGH_MSG=""   # rate_high 사유
WARN_MSG=""   # 20,000 이상 경고 문구 (알림 없음)

check_chain() {
   local miss=""
   is_mounted "$NFS_ROOT" || miss="$miss $NFS_ROOT(마운트 안 됨)"
   proc_alive 'scripts/postrun\.sh'  || miss="$miss postrun(없음)"
   proc_alive 'scripts/dataflow\.sh' || miss="$miss dataflow(없음)"
   DOWN=$(printf '%s' "$miss" | sed 's/^ //')
   [ -z "$DOWN" ]
}

check_rate() {
   local age phase minrate
   in_standby && { RATE_MSG=""; return 0; }          # 감시자 대기 중 -- 수집 중이 아니다
   age=$(hb_age) || { RATE_MSG=""; return 0; }          # heartbeat 없음 -> 판정 안 함
   [ "$age" -le "$HB_MAX_AGE" ] || { RATE_MSG=""; return 0; }   # 수집 중이 아니다
   phase=$(hb_field phase)
   [ "$phase" = "running" ] || { RATE_MSG=""; return 0; }
   #  런이 막 떴을 때는 계수율이 0 으로 나온다. warmup 동안은 보지 않는다 (daqtime 또는 벽시계).
   warm_enough || { RATE_MSG=""; return 0; }
   #  ★ 합·평균이 아니라 ADC 별 최솟값. 한 보드만 죽으면 합은 멀쩡해 보인다.
   minrate=$(hb_rates | awk 'NR==1||$1<m{m=$1} END{ if (NR) printf "%.1f", m; }')
   [ -n "${minrate:-}" ] || { RATE_MSG=""; return 0; }
   if awk -v r="$minrate" -v m="$MINRATE" 'BEGIN{ exit !(r+0 < m+0) }'; then
      RATE_MSG="ADC 별 계수율($(hb_rate_kind)) 최솟값 ${minrate} Hz (문턱 ${MINRATE} Hz), run $(hb_field run) sub $(hb_field subrun)"
      #  모든 ADC 가 0 이면 트리거가 없다 -- HV 를 먼저, 그다음 보드 상태 (CLAUDE.md 11.131 · 11.225 · 2026-11-08)
      if hb_rates | awk '$1+0 != 0 { nz=1 } END{ exit (NR > 0 && !nz) ? 0 : 1 }'; then
         RATE_MSG="$RATE_MSG ; ★ FADC·SADC 모두 0 Hz (daqtime=$(hb_field daqtime) totev=$(hb_field totev)) -- 트리거 0 : PMT HV(GECO) 를 보고, HV 가 켜져 있으면 보드가 트리거를 못 내는 상태일 수 있다 (2026-11-08 은 두 번째 전원 재투입이 풀었다, CLAUDE.md 11.131)"
      fi
      return 1
   fi
   RATE_MSG=""; return 0
}

#  ★ 계수율 높음 (2026-09-14 사용자 지시). 합이 아니라 ADC 별 최댓값. 30,000 이상 = 이상(알람+메일), 20,000 이상 = 경고 문구
check_rate_high() {
   local age phase maxrate run sub
   HIGH_MSG=""; WARN_MSG=""
   in_standby && return 0
   age=$(hb_age) || return 0
   [ "$age" -le "$HB_MAX_AGE" ] || return 0
   phase=$(hb_field phase); [ "$phase" = "running" ] || return 0
   warm_enough || return 0
   maxrate=$(hb_rates | awk 'NR==1||$1>m{m=$1} END{ if (NR) printf "%.0f", m; }')
   [ -n "${maxrate:-}" ] || return 0
   run=$(hb_field run); sub=$(hb_field subrun)
   if awk -v r="$maxrate" -v m="$ALARMRATE" 'BEGIN{ exit !(r+0 >= m+0) }'; then
      HIGH_MSG="★ 계수율 비정상 : ADC 별 계수율($(hb_rate_kind)) 최댓값 ${maxrate} Hz 가 알람 기준 ${ALARMRATE} Hz 이상입니다 (run $run sub $sub). 잡음 트리거를 의심할 것"
      return 1
   fi
   if awk -v r="$maxrate" -v m="$WARNRATE" 'BEGIN{ exit !(r+0 >= m+0) }'; then
      WARN_MSG="경고 : 계수율이 높습니다 — ADC 별($(hb_rate_kind)) 최댓값 ${maxrate} Hz (경고 기준 ${WARNRATE} Hz, 알람 기준 ${ALARMRATE} Hz), run $run sub $sub"
   fi
   return 0
}

# ---- 런 교체 -----------------------------------------------------------
db_q() { [ -r "$DBFILE" ] || return 1; sqlite3 -batch "$DBFILE" "$1" 2>/dev/null; }
#  runcatalog 의 stime/etime 은 epoch 가 아니라 'YYYY-MM-DD HH:MM:SS' 텍스트다 (실측 2026-09-10 --
#  이것을 몰라 첫 실전에서 정상 교체를 resumed 로 오판해 전문가 11명에게 오보를 냈다).
#  둘 다 받아 epoch 로 돌려준다. 못 읽으면 빈 문자열.
to_epoch() {
   local v=$1
   case "$v" in
      '') echo "" ;;
      *[!0-9]*) date -d "$v" +%s 2>/dev/null || echo "" ;;
      *) echo "$v" ;;
   esac
}

check_runchange() {
   local age phase daqtime cur prev ev gap detail msg p_onl p_st p_et p_n p_t c_st c_desc p_desc rate between
   in_standby && return 0
   age=$(hb_age) || return 0
   [ "$age" -le "$HB_MAX_AGE" ] || return 0
   phase=$(hb_field phase); [ "$phase" = "running" ] || return 0
   cur=$(hb_field run)
   case "$cur" in ''|*[!0-9]*) return 0 ;; esac         # 숫자가 아니면 보지 않는다
   daqtime=$(hb_field daqtime)
   #  새 런이 warmup 을 넘겨 계수율이 잡힌 뒤에 판정한다 (daqtime 또는 벽시계). 그 전에는 다음 주기로.
   warm_enough || return 0
   prev=$(st_get last_run)
   if [ -z "$prev" ]; then
      [ "$DRY" -eq 1 ] || st_set last_run "$cur"
      log "런 추적 시작 : run $cur"; say "  런 추적 시작 : run $cur"
      return 0
   fi
   [ "$cur" != "$prev" ] || return 0
   case "$prev" in *[!0-9]*) prev=0 ;; esac

   rate=$(sed -n 's/^daq[0-9]*=//p' "$HB" 2>/dev/null | tr '\n' ' ')
   ev=resumed; gap=""
   if [ -r "$DBFILE" ]; then
      p_onl=$(db_q "select onlbit from runcatalog where runnum=$prev")
      p_st=$(db_q "select stime from runcatalog where runnum=$prev")
      p_et=$(to_epoch "$(db_q "select etime from runcatalog where runnum=$prev")")
      p_st=$(to_epoch "$p_st")
      p_n=$(db_q "select nfadc from runcatalog where runnum=$prev")
      p_t=$(db_q "select tfadc from runcatalog where runnum=$prev")
      p_desc=$(db_q "select rundesc from runcatalog where runnum=$prev")
      #  ★ 수집 중인 런의 stime 은 DB 에 아직 없다 (rcterm 이 마감 때 채운다). heartbeat 의
      #    time - daqtime 이 시작 시각이다. DB 에 있으면 그것을 쓴다.
      c_st=$(to_epoch "$(db_q "select stime from runcatalog where runnum=$cur")")
      if [ -z "$c_st" ]; then
         local hbt; hbt=$(hb_field time)
         c_st=$(awk -v t="${hbt:-0}" -v d="${daqtime:-0}" 'BEGIN{ if (t>0 && d+0 > 0) printf "%d", t-d; }')
         #  daqtime 이 0 이면 (사건 0 인 런) 시작 시각을 알 수 없다 -- 처음 본 시각으로 갈음한다
         [ -z "$c_st" ] && c_st=$RUN_SEEN
      fi
      c_desc=$(db_q "select rundesc from runcatalog where runnum=$cur")
      #  ★ 사이에 다른 런 번호가 있으면(부팅 실패로 warmup 도 못 넘긴 런) 문제가 있었던 것이다.
      #    그런 런은 heartbeat 에 잠깐만 보여 last_run 에 안 잡히므로 DB 로 센다.
      between=$(db_q "select count(*) from runcatalog where runnum>$prev and runnum<$cur")
      if [ "${between:-0}" = 0 ] && [ "$p_onl" = 1 ] && [ -n "$p_et" ] && [ -n "$c_st" ]; then
         gap=$(( c_st - p_et ))
         [ "$gap" -ge 0 ] && [ "$gap" -le "$ROTATE_GAP" ] && ev=rotate
      fi
   else
      #  DB 를 못 읽으면 판정할 수 없다. 전문가 11명에게 오보를 내느니 책임자에게만.
      ev=rotate
   fi

   detail=$(mktemp "${STATE}.detail.XXXXXX" 2>/dev/null) || detail=/dev/null
   {
      if [ -r "$DBFILE" ]; then
         echo "이전 런 $prev : onlbit=${p_onl:-NULL}  시작 $( [ -n "$p_st" ] && date -d @"$p_st" '+%F %T' )  종료 $( [ -n "$p_et" ] && date -d @"$p_et" '+%F %T' || echo '(없음)')"
         [ -n "$p_st" ] && [ -n "$p_et" ] && echo "            길이 $(awk -v a="$p_st" -v b="$p_et" 'BEGIN{printf "%.2f", (b-a)/3600}') h  이벤트 ${p_n:-?}  평균 $( [ -n "$p_n" ] && [ -n "$p_t" ] && awk -v n="$p_n" -v t="$p_t" 'BEGIN{ if (t>0) printf "%.1f Hz", n/t }' )"
         echo "새 런   $cur : 시작 $( [ -n "$c_st" ] && date -d @"$c_st" '+%F %T' || echo '(DB 에 없음)')  지금 daqtime ${daqtime}s  sub $(hb_field subrun)"
         [ -n "$gap" ] && echo "간격        : ${gap} 초 (문턱 ${ROTATE_GAP} 초)"
         [ "${between:-0}" != 0 ] && echo "★ 사이에 런 ${between} 개가 더 있었다 (부팅 실패 등) : $(db_q "select group_concat(runnum||'(onlbit='||ifnull(onlbit,'NULL')||')',' ') from runcatalog where runnum>$prev and runnum<$cur")"
         if [ -n "$p_desc" ] && [ -n "$c_desc" ]; then
            [ "$p_desc" = "$c_desc" ] && echo "rundesc     : 이전 런과 같다" || echo "rundesc     : ★ 이전 런과 다르다 -> '$c_desc'"
         fi
      else
         echo "★ runcatalog DB 를 읽지 못했다 ($DBFILE). 이전 런 $prev 의 마감 상태를 알 수 없어"
         echo "  정상 교체로 간주하고 책임자에게만 보낸다. 실제로는 문제 뒤 재개일 수 있다."
         echo "새 런   $cur : 지금 daqtime ${daqtime}s  sub $(hb_field subrun)"
      fi
      echo "계수율      : $rate"
      echo "판정        : $ev"
   } > "$detail" 2>/dev/null

   case "$ev" in
      rotate)  msg="정상 런 교체 $prev -> $cur (간격 ${gap:-?}초) · $rate" ;;
      resumed) msg="문제 뒤 수집 재개 run $cur (이전 run $prev onlbit=${p_onl:-?}${gap:+, 간격 ${gap}초}) · $rate" ;;
   esac
   log "런 교체 $prev -> $cur : $ev : $msg"
   say "  런 교체 $prev -> $cur : $ev"
   if [ "$NONOTIFY" -eq 1 ] || [ "$STATUS" -eq 1 ]; then
      say "  -> 알림 생략 (--no-notify/--status)"
   elif [ "$DRY" -eq 1 ]; then
      say "  -> [DRY] $NOTIFY $ev --run $cur --msg '$msg'"
   else
      "$NOTIFY" --params "$PARAMS" "$ev" --run "$cur" --msg "$msg" --detail-file "$detail" >/dev/null 2>&1 \
         || log "WARN 알림을 보내지 못했다 ($ev)"
   fi
   [ "$DRY" -eq 1 ] || st_set last_run "$cur"
   [ "$detail" != /dev/null ] && rm -f "$detail"
   return 0
}

# ---- 알림 한 번 (handle 을 거치지 않는 새 사건들이 쓴다) ------------------
notify_ev() {            # $1=이벤트 $2=사유 [그 밖의 daq-notify 인자...]
   local ev=$1 msg=$2; shift 2
   if [ "$NONOTIFY" -eq 1 ] || [ "$STATUS" -eq 1 ]; then say "  -> 알림 생략 (--no-notify/--status)"; return 0; fi
   if [ "$DRY" -eq 1 ]; then say "  -> [DRY] $NOTIFY $ev --msg '$msg' $*"; return 0; fi
   "$NOTIFY" --params "$PARAMS" "$ev" --msg "$msg" "$@" >/dev/null 2>&1 \
      || log "WARN 알림을 보내지 못했다 ($ev)"
   return 0
}

# ---- tmux pane 되살리기 (D-3 · D-4) -------------------------------------
#  pane 은 제목의 열쇠말로 찾는다 (daq-layout.sh 와 같은 방식). 번호는 레이아웃마다 바뀐다.
pane_of() {              # $1 = 열쇠말  ->  'pane_id pane_pid'
   "$TMUX_BIN" list-panes -s -t "$SESSION" -F '#{pane_id} #{pane_pid} #{pane_title}' 2>/dev/null \
      | awk -v k="$1" 'index(substr($0, length($1) + length($2) + 3), k) { print $1, $2; exit }'
}
#  pane 의 셸이 놀고 있는가 = 앞에 도는 명령이 없다 (셸 자신이 터미널의 전경 그룹이다)
pane_idle() {
   local pid=$1 t
   if [ "$IDLE_PIDS" != unset ]; then
      case " $IDLE_PIDS " in *" $pid "*) return 0 ;; esac; return 1
   fi
   t=$(ps -o tpgid= -p "$pid" 2>/dev/null | tr -d ' ')
   [ -n "$t" ] && [ "$t" = "$pid" ]
}
#  pane 에 명령 한 줄을 친다. ★ send-keys "<명령>" Enter 는 'not in a mode' 만 내고
#    아무것도 안 칠 때가 있어 -l 로 글자를 넣고 Enter 를 따로 보낸다 (CLAUDE.md 10)
#  ★ 먼저 C-a C-k 로 줄을 비운다. 사람이 쳐 두고 Enter 를 안 친 글자가 있으면 그 뒤에 명령이
#    이어 붙는다 (리뷰 재현 : 'ran.txtecho RUN-supervisor'). 그래서 그런 글자가 보이면 아예 손대지 않는다
#    (pane_bare_prompt), 보이지 않아도 한 번 더 비운다.
PANE_LAST=""
pane_bare_prompt() {     # $1 = pane_id.  마지막 내용 줄이 맨 프롬프트면 0
   PANE_LAST=$("$TMUX_BIN" capture-pane -p -t "$1" 2>/dev/null | sed 's/[[:space:]]*$//' | grep -v '^$' | tail -1)
   [ -n "$PANE_LAST" ] && printf '%s\n' "$PANE_LAST" | grep -Eq "$PROMPT_RE"
}
pane_type() {            # $1 = pane_id  $2 = 명령
   "$TMUX_BIN" send-keys -t "$1" C-a C-k 2>/dev/null || return 1
   "$TMUX_BIN" send-keys -t "$1" -l "$2" 2>/dev/null && "$TMUX_BIN" send-keys -t "$1" Enter 2>/dev/null
}
#  pane 하나를 다시 띄운다. 결과 문구를 RESTART_MSG 에 남긴다.  $1=열쇠말(postrun|dataflow|supervisor)
revive_pane() {
   local key=$1 pp id pid cmd
   RESTART_MSG=""
   pp=$(pane_of "$key")
   [ -n "$pp" ] || { RESTART_MSG="$key pane 을 tmux 세션 $SESSION 에서 못 찾았다 -- 다시 띄우지 않았다"; return 1; }
   id=${pp% *}; pid=${pp#* }
   pane_idle "$pid" || { RESTART_MSG="$key pane($id) 에 무언가 돌고 있다 -- 손대지 않았다"; return 1; }
   pane_bare_prompt "$id" || { RESTART_MSG="$key pane($id) 의 마지막 줄이 맨 프롬프트가 아니다 (사람이 친 글자? '$(printf '%s' "$PANE_LAST" | tail -c 60)') -- 손대지 않았다"; return 1; }
   cmd=$(bash "$DAQTMUX" --print-cmd "$key" 2>/dev/null)
   [ -n "$cmd" ] || { RESTART_MSG="$key 명령 줄을 daq-tmux.sh --print-cmd 로 못 얻었다 -- 다시 띄우지 않았다"; return 1; }
   if [ "$DRY" -eq 1 ]; then RESTART_MSG="[DRY] $key pane($id) 에 쳤을 것 : $cmd"; return 0; fi
   if pane_type "$id" "$cmd"; then
      RESTART_MSG="$key 를 pane($id) 에서 다시 띄웠다 : $cmd"; log "자동 재기동 : $RESTART_MSG"; return 0
   fi
   RESTART_MSG="$key pane($id) 에 send-keys 실패"; return 1
}
#  시간당 1 회 상한.  $1 = 상태 키
restart_allowed() {
   local last now; now=$(date +%s); last=$(st_get "$1"); last=${last:-0}
   [ $(( now - last )) -ge 3600 ]
}

# ---- D-1 : 계수율 비정상 -> 감시자에 현재 런 정상 마감 요청 (SIGUSR1) ------
#  감시자는 SIGUSR1 을 받으면 지금 런을 정상 마감하고 cooldown 뒤 다시 띄운다(새 판).
#  ★ 옛 판은 SIGUSR1 을 처리하지 않아 받는 즉시 죽는다(기본 동작 = 종료). 그래서
#    /proc/<pid>/status 의 SigCgt 에 SIGUSR1(10번 = 0x200) 비트가 있을 때만 보낸다.
STOP_MSG=""
rate_stop() {
   local run pid cgt
   STOP_MSG=""
   [ "$RATE_STOP" = 1 ] || return 0
   run=$(hb_field run)
   if [ "$(st_get rate_stop_run)" = "$run" ]; then STOP_MSG="(run $run 은 이미 마감 요청을 보냈다)"; return 0; fi
   pid=$("$PGREP_BIN" -x rcsupervisor 2>/dev/null | head -1)
   [ -n "$pid" ] || { STOP_MSG="(감시자가 없어 마감 요청은 못 보냈다)"; return 0; }
   cgt=$(sed -n 's/^SigCgt:[[:space:]]*//p' "$PROC_ROOT/$pid/status" 2>/dev/null | head -1)
   case "$cgt" in ''|*[!0-9a-fA-F]*) cgt=0 ;; esac
   if [ $(( 0x$cgt & 0x200 )) -eq 0 ]; then
      STOP_MSG="(★ 감시자 pid $pid 가 SIGUSR1 을 처리하지 않는 판이라 마감 요청을 보내지 않았다 -- 보내면 감시자가 죽는다. 사람이 세울 것)"
      log "rate_stop : $STOP_MSG"; return 0
   fi
   if [ "$DRY" -eq 1 ]; then STOP_MSG="([DRY] 감시자 pid $pid 에 SIGUSR1 을 보냈을 것)"; return 0; fi
   if "$KILL_BIN" -USR1 "$pid" 2>/dev/null; then
      st_set rate_stop_run "$run"
      STOP_MSG="(감시자 pid $pid 에 SIGUSR1 = run $run 정상 마감 뒤 cooldown 재기동을 요청했다)"
   else
      STOP_MSG="(감시자 pid $pid 에 SIGUSR1 을 보내지 못했다)"
   fi
   log "rate_stop : $STOP_MSG"
   return 0
}

# ---- D-2 : 디스크 여유 ---------------------------------------------------
df_avail_gb() {
   if [ -n "$DF_FILE" ]; then awk -v p="$1" '$1 == p { print $2; exit }' "$DF_FILE" 2>/dev/null; return 0; fi
   df -BG --output=avail "$1" 2>/dev/null | awk 'NR == 2 { gsub(/G/, ""); print $1 + 0 }'
}
#  수준 0 정상 · 1 메일 문턱 아래 · 2 알람 문턱 아래.  수준이 오르면 즉시, 같으면 재알림 간격으로.
#  ★ 사건명을 경로마다 나눈다 (/Data_ssd = disk_low, /data = mid_disk_low). 같은 이름이면 둘째가
#    daq-notify 의 300 초 도배 방지에 먹힌다.
check_disk_one() {       # $1=키 $2=경로 $3=메일 문턱 GB $4=알람 문턱 GB $5=사건명
   local key=$1 root=$2 min=$3 alarm=$4 ev=$5 av lvl prev last now msg
   [ -d "$root" ] || return 0
   av=$(df_avail_gb "$root"); case "$av" in ''|*[!0-9]*) return 0 ;; esac
   lvl=0; [ "$av" -lt "$min" ] && lvl=1; [ "$av" -lt "$alarm" ] && lvl=2
   prev=$(st_get "disk_level_$key"); prev=${prev:-0}
   if [ "$lvl" -eq 0 ]; then
      [ "$prev" -gt 0 ] && { log "disk_low $root 해소됨 (여유 ${av} GB)"; say "  disk_low $root : 해소됨"; }
      [ "$DRY" -eq 1 ] || st_set "disk_level_$key" 0
      return 0
   fi
   msg="$root 여유 ${av} GB (메일 문턱 ${min} GB · 알람 문턱 ${alarm} GB)"
   [ "$lvl" -eq 2 ] && msg="★ $msg -- 곧 가득 찬다"
   say "  disk_low : $msg"
   now=$(date +%s); last=$(st_get "disk_alert_$key"); last=${last:-0}
   if [ "$lvl" -le "$prev" ] && [ $(( now - last )) -lt $(( REALERT_MIN * 60 )) ]; then
      log "disk_low 이어짐 (알림 생략, ${REALERT_MIN}분 이내) : $msg"
      return 0
   fi
   log "disk_low 알림 (수준 $lvl) : $msg"
   if [ "$lvl" -eq 2 ]; then notify_ev "$ev" "$msg" --force-alarm; else notify_ev "$ev" "$msg"; fi
   [ "$DRY" -eq 1 ] || { st_set "disk_level_$key" "$lvl"; st_set "disk_alert_$key" "$now"; }
   return 0
}
check_disk() {
   check_disk_one ssd "$SSD_ROOT" "$SSD_MIN_GB" "$SSD_ALARM_GB" disk_low
   check_disk_one mid "$MID_ROOT" "$MID_MIN_GB" "$MID_ALARM_GB" mid_disk_low
}

# ---- 감시자 대기(standby) 상태 ------------------------------------------
#  새 감시자는 대기 상태를 rcterm.hb 가 아니라 <heartbeat>.sup 에 쓴다 (time= pid= phase=standby
#  standby=<config|hardware|rate> run=…). rcterm.hb 는 직전 런 그대로라 소비자들이 붙잡지 않는다.
#  그 파일이 없으면(옛 판·과도기) rcterm.hb 의 phase=standby 도 받아들인다.
STANDBY_REASON=""; STANDBY_RUN=""; STANDBY_FROM=""
in_standby() {
   local f t ph now
   STANDBY_REASON=""; STANDBY_RUN=""; STANDBY_FROM=""
   f=${SUP_HB:-$HB.sup}; now=$(date +%s)
   if [ -e "$f" ]; then
      ph=$(sed -n 's/^phase=//p' "$f" 2>/dev/null | head -1)
      [ "$ph" = standby ] || return 1
      t=$(sed -n 's/^time=//p' "$f" 2>/dev/null | head -1)
      case "$t" in ''|*[!0-9]*) t=$(stat -c %Y "$f" 2>/dev/null || echo 0) ;; esac
      [ $(( now - t )) -le "$SUP_MAX_AGE" ] || return 1
      STANDBY_REASON=$(sed -n 's/^standby=//p' "$f" 2>/dev/null | head -1)
      STANDBY_RUN=$(sed -n 's/^run=//p' "$f" 2>/dev/null | head -1); STANDBY_FROM=$f
      return 0
   fi
   [ "$(hb_field phase)" = standby ] || return 1
   t=$(hb_age) || return 1
   [ "$t" -le "$SUP_MAX_AGE" ] || return 1
   STANDBY_REASON=$(hb_field standby); STANDBY_RUN=$(hb_field run); STANDBY_FROM=$HB
   return 0
}

# ---- D-3 : 감시자가 끝나 수집이 멎었다 ------------------------------------
#  tmux 세션은 있는데 감시자가 없고, 감시자 로그의 마지막 [SUP] 줄이
#     FATAL                      -> 감시자가 포기했다          (SUPKIND=fatal)
#     'rcsupervisor stop' 이 아님 -> stop 줄 없이 사라졌다      (SUPKIND=gone : kill -9 · OOM, §11.208)
#  ★ 사람이 세운 것('rcsupervisor stop' 으로 끝남)은 알리지 않는다. 대기(standby) 중이면 멎은 것이 아니다.
#  ★ chain_sup_restart_manual=1 이면 사람이 세운 것도 SUPKIND=manual 로 돌려 sup_autorestart 가 (멈춤 파일이 없을 때)
#    SUP_RESTART_AFTER_MIN 뒤 다시 띄운다 -- "수집은 언제나 돌아야 한다" (2026-11-05 사용자 지시). 알림은 내지 않는다 :
#    다시 뜨면 런 교체 추적이 resumed 를 낸다. 일부러 세워 두려면 touch $HOLD.
SUPDOWN=""; SUPKIND=""; SUPGONE=""; SUPSTOPPED=0; SUPSELFEND=0
check_supervisor() {
   local last
   SUPDOWN=""; SUPKIND=""; SUPGONE=""; SUPSTOPPED=0; SUPSELFEND=0
   "$TMUX_BIN" has-session -t "$SESSION" 2>/dev/null || return 0
   "$PGREP_BIN" -x rcsupervisor >/dev/null 2>&1 && return 0
   in_standby && return 0
   local recent
   #  마지막 감시자 세션('rcsupervisor start' 뒤)의 끝 5 줄만 본다 -- 앞 세션의 'stop requested' 가 이번 세션의 FATAL 을 가리면 안 된다 (리뷰 P2)
   recent=$(tail -n 400 "$SUPLOG" 2>/dev/null | grep -a '\[SUP\]' | awk '/rcsupervisor start/{n=0} {a[n++]=$0} END{for(i=(n>5?n-5:0);i<n;i++) print a[i]}')
   last=$(printf '%s\n' "$recent" | tail -1)
   [ -n "$last" ] || return 0
   #  사람이 TERM 을 보내면 'stop requested' -> … -> 'rcsupervisor stop' 이다. 그 사이에 죽었어도 사람이 세운 것
   if printf '%s\n' "$recent" | grep -q 'stop requested' || printf '%s\n' "$last" | grep -q 'rcsupervisor stop'; then
      SUPSTOPPED=1; SUPDOWN=$last          # 현장 작업 기록(sup_stop)용 -- 판정은 아래 그대로
      #  --max-cycles · --dry-run 으로 스스로 끝났는가 (현장 작업 기록 문구를 '사람 손' 으로 적지 않게)
      printf '%s\n' "$recent" | grep -qE 'max cycles reached|dry-run: stopping' && SUPSELFEND=1
      [ "$SUP_RESTART_MANUAL" = 1 ] || return 0
      #  --max-cycles · --dry-run 으로 스스로 끝난 감시자는 일부러 유한하게 띄운 것(시험 런, 11.213·11.217) -- 되살리지 않는다
      printf '%s\n' "$recent" | grep -qE 'max cycles reached|dry-run: stopping' && return 0
      SUPDOWN=$last; SUPKIND=manual; return 1
   fi
   case "$last" in
      *FATAL*) SUPDOWN=$last; SUPKIND=fatal; return 1 ;;
      *)       SUPDOWN=$last; SUPKIND=gone; SUPGONE=$last; return 1 ;;
   esac
}
#  마지막 [SUP] 줄의 시각 (줄 머리 'YYYY-MM-DD HH:MM:SS') -> epoch. 못 읽으면 빈 문자열
supline_epoch() { date -d "$(printf '%s' "$1" | cut -c1-19)" +%s 2>/dev/null; }
sup_autorestart() {
   local day cnt n t age
   RESTART_MSG=""
   [ "$SUP_AUTORESTART" = 1 ] || { RESTART_MSG="자동 재기동 꺼짐 (chain_sup_autorestart=0)"; return 0; }
   [ -e "$HOLD" ] && { RESTART_MSG="멈춤 파일이 있다 ($HOLD) -- 사람이 작업 중. 다시 띄우지 않았다"; return 0; }
   t=$(supline_epoch "$SUPDOWN")
   #  ★ 감시자가 이번 부팅 전에 끝났다 = 정전·재부팅. PC 만 켜졌다고 수집을 띄우지 않는다 -- 저장소 IPv4 ·
   #    HV 망 · 보드 전원(TCB TIMEOUT) · HV 채널이 따로 복구 대상이다 (§10, §11.225). FATAL 이든 사라짐이든 알림만
   case "$BOOT_EPOCH" in ''|*[!0-9]*) ;; *)
      if [ -n "$t" ] && [ "$t" -lt "$BOOT_EPOCH" ]; then
         RESTART_MSG="감시자가 이번 부팅($(date -d @"$BOOT_EPOCH" '+%F %T')) 전에 끝났다 -- 정전·재부팅 뒤라 다시 띄우지 않는다. 저장소·HV 망·보드 전원·HV 를 확인한 뒤 사람이 띄울 것 (CLAUDE.md 10)"
         return 0
      fi ;;
   esac
   if [ -n "$t" ]; then
      age=$(( $(date +%s) - t ))
      [ "$age" -ge $(( SUP_RESTART_AFTER_MIN * 60 )) ] || { RESTART_MSG="감시자가 끝난 지 $(( age / 60 ))분 -- ${SUP_RESTART_AFTER_MIN}분이 지나야 다시 띄운다 (사람이 손대는 중일 수 있다)"; return 0; }
   fi
   restart_allowed autorestart_supervisor || { RESTART_MSG="자동 재기동은 시간당 1 회 -- 이번에는 하지 않았다"; return 0; }
   day=$(date +%Y%m%d); cnt=$(st_get autorestart_supervisor_day)
   case "$cnt" in "$day":*) n=${cnt#*:} ;; *) n=0 ;; esac
   [ "$n" -lt "$SUP_RESTART_DAILY" ] || { RESTART_MSG="★ 오늘 자동 재기동을 이미 ${n} 회 했다 (상한 ${SUP_RESTART_DAILY}) -- 사람이 볼 것"; return 0; }
   [ -r "$RCTERM_PARAMS" ] || { RESTART_MSG="rcterm.params 가 없다 ($RCTERM_PARAMS) -- 다시 띄우지 않았다"; return 0; }
   local p
   for p in rcterm daq tcb merger; do
      "$PGREP_BIN" -x "$p" >/dev/null 2>&1 && { RESTART_MSG="$p 가 아직 살아 있다 (고아) -- scripts/killdaq.sh -b <bindir> 로 치운 뒤 사람이 띄울 것"; return 0; }
   done
   if revive_pane supervisor && [ "$DRY" -eq 0 ]; then
      st_set autorestart_supervisor "$(date +%s)"; st_set autorestart_supervisor_day "$day:$(( n + 1 ))"
   fi
   return 0
}

# ---- D-4 : 죽은 postrun · dataflow 를 다시 띄운다 ---------------------------
#  ★ postrun 은 /scratch 가 빠져 있으면 띄우지 않는다 (그 로그가 /scratch 밑이다).
#    dataflow 는 /scratch 와 무관하게 띄운다 -- 자체 마운트 가드(1·3 단계)가 있고 SSD 를 비우는 유일한 길이다.
NFS_HINT="★ /scratch 가 안 붙으면 저장소 서버에서 10.0.0.11 로 잘못 설정된 이더넷(카드) 프로파일을 지워 달라고 요청할 것 (CLAUDE.md 10, 11.225)"
CHAIN_RESTART=""
chain_autorestart() {
   local comp out=""
   CHAIN_RESTART=""
   [ "$AUTORESTART" = 1 ] || return 0
   for comp in postrun dataflow; do
      case " $DOWN " in *" $comp(없음)"*) ;; *) continue ;; esac
      [ -e "$HOLD" ] && { out="$out; $comp 는 멈춤 파일($HOLD)이 있어 다시 띄우지 않았다"; continue; }
      if [ "$comp" = postrun ] && ! is_mounted "$NFS_ROOT"; then out="$out; $comp 는 $NFS_ROOT 가 빠져 있어 다시 띄우지 않았다"; continue; fi
      restart_allowed "autorestart_$comp" || { out="$out; $comp 자동 재기동은 시간당 1 회"; continue; }
      if revive_pane "$comp"; then
         [ "$DRY" -eq 1 ] || st_set "autorestart_$comp" "$(date +%s)"
      fi
      out="$out; $RESTART_MSG"
   done
   CHAIN_RESTART=${out#; }
   return 0
}

# ---- 비정상 런 꼬리 자동 마감 -------------------------------------------
#  판정(읽기 전용)과 처리는 tailfinish.sh 가 한다. 대상이 있으면 그것이 스스로 뒤에서
#  일꾼을 띄우고 곧 돌아오므로 chainwatch 회차가 늘어지지 않는다. 멈춤 파일도 그쪽이 본다.
tail_kick() {
   [ "$TAIL_FINISH" = 1 ] || return 0
   [ -x "$TAILFINISH" ] || { log "WARN tailfinish 를 실행할 수 없다 ($TAILFINISH)"; return 0; }
   if [ "$DRY" -eq 1 ]; then
      say "  꼬리 마감 (tailfinish --dry-run) :"
      "$TAILFINISH" --params "$PARAMS" --dry-run 2>&1 | sed 's/^/    /'
      return 0
   fi
   #  ★ 9>&- : 우리 잠금(fd 9)을 물려주지 않는다. 뒤에 뜨는 일꾼이 그것을 쥐면 다음 회차들이
   #    '이미 실행 중' 으로 빠진다 -- 옛 dataflow 의 고아 rsync 가 그랬다 (CLAUDE.md 11.228)
   "$TAILFINISH" --params "$PARAMS" >/dev/null 2>&1 9>&- || log "WARN tailfinish rc=$?"
   return 0
}

# ---- 감시의 감시 (watchdog, 2026-12-27, dqwatch 설계 §2 P5 · §3.5) ------------------------------
#  cron 이 부르는 감시 스크립트들은 회차를 제대로 마칠 때마다 $WATCHDOG_DIR/<이름>.ok 를 touch 한다
#  (scripts/watchdog-lib.sh). 여기서 그 나이를 본다. 낡으면 watchdog_stale (알람 + 책임자 메일, 같은 이름 6 시간에 한 번).
#  ★ 이 검사는 '운용 중' 게이트와 멈춤 파일에 묶이지 않는다 -- 수집을 세워 둔 동안에도 cron 감시는 살아 있어야 한다.
#  ★ crontab 에 그 스크립트 줄이 없으면 판정하지 않는다 (일부러 뺀 것). chainwatch 자신은 netsync 가 본다.
#  ★ 원인이 이미 알려진 정지에서는 판정을 보류한다 (2 회전) : needs=net 은 netsync 가 망 단절(net=down)이라 할 때,
#    needs=nfs 는 /scratch 가 마운트돼 있지 않을 때. 드릴 중에는 전부 보류. 멈춤 파일(hold)은 보류 사유가 아니다.
#  표 : config/watchdog.list (없으면 아래 내장 표).  줄 = '이름  방식  허용나이분  [crontab 고정 문자열|-]  [needs]'
#       방식 stamp          = $WATCHDOG_DIR/<이름>.ok 의 mtime
#            mtime:<경로>   = 그 파일의 mtime (저장소 밖 감시, 예 mpvwatch)
#       crontab 문자열이 '-' 이거나 없으면 '/<이름>.sh' 를 찾는다
#       needs = net · nfs · net,nfs · - (없으면 -)
#  needs 근거 (코드 확인) : reactor-power-log 은 KHNP 웹 · 구글 시트 (성공 회차만 표식) = net ;
#    backup-sheetlog 은 ssh store(내부망, 저장소 서버) + 구글 시트 = net,nfs (저장소 서버가 서면 /scratch 도 빠진다) ;
#    websummary 는 /scratch/RunSummary 없으면 회차 실패 + 시트·드라이브 발행 = net,nfs ;
#    mailq-send(망 단절·인증 대기 회차도 표식) · sheetlog-auto(망 단절이면 --offline 로컬 등재 뒤 표식) · netsync ·
#    faultwatch · minerwatch · mpvwatch 는 그 정지에도 회차를 마친다 = -
wd_default_list() {
   cat <<'WDLIST'
mailq-send         stamp                                      20   -  -
netsync            stamp                                      20   -  -
faultwatch         stamp                                      40   -  -
dqwatch            stamp                                      40   -  -
minerwatch         stamp                                      40   -  -
sheetlog-auto      stamp                                      150  -  -
backup-sheetlog    stamp                                      150  -  net,nfs
reactor-power-log  stamp                                      150  -  net
mpvwatch           mtime:/Data_ssd/LOG/mpvwatch/mpvwatch.log  150  -  -
websummary         stamp                                      480  -  net,nfs
WDLIST
}
wd_list() {
   local f=$WATCHDOG_LIST
   case "$f" in /*) ;; *) f=$DIR/$f ;; esac
   if [ -r "$f" ]; then sed 's/#.*//' "$f" 2>/dev/null | awk 'NF >= 3'; else wd_default_list; fi
}
#  보류 사유 (원인이 이미 알려진 정지). 없으면 빈 문자열.  $1 = needs
WD_NET_DOWN=0; WD_NFS_DOWN=0; WD_DRILL=0
wd_hold_env() {          # 한 회차에 한 번 : 망 · NFS · 드릴 상태를 잰다
   WD_NET_DOWN=0; WD_NFS_DOWN=0; WD_DRILL=0
   netsync_is_down && WD_NET_DOWN=1
   is_mounted "$NFS_ROOT" || WD_NFS_DOWN=1
   drill_active && WD_DRILL=1
   return 0
}
wd_hold_reason() {
   local n=${1:--} r=""
   [ "$WD_DRILL" -eq 1 ] && { echo "드릴 중"; return 0; }
   case ",$n," in *,net,*) [ "$WD_NET_DOWN" -eq 1 ] && r="망 단절" ;; esac
   case ",$n," in *,nfs,*) [ "$WD_NFS_DOWN" -eq 1 ] && r="${r:+$r · }$NFS_ROOT 마운트 안 됨" ;; esac
   echo "$r"
}
#  crontab 을 읽을 수 있는가 (2 회전). 못 읽으면 모든 이름이 nocron 이 되어 그 회차는 아무것도 판정하지 않는다
WD_CRON_OK=1
wd_cron_probe() {
   WD_CRON_OK=1
   if [ -n "${WATCHDOG_CRONTAB_FILE:-}" ]; then [ -r "$WATCHDOG_CRONTAB_FILE" ] || WD_CRON_OK=0
   else crontab -l >/dev/null 2>&1 || WD_CRON_OK=0; fi
   return 0
}
#  한 줄을 판정해 WD_NAME WD_FILE WD_MAX WD_PAT WD_NEEDS WD_VERDICT WD_AGE WD_LAST WD_HOLD 를 채운다
#  WD_VERDICT 에 nocron · held · badline 이 더해진다
wd_judge_line() {        # $1 = 줄,  $2 = 1 이면 '처음 본 시각' 을 남긴다
   local name meth max pat needs
   read -r name meth max pat needs <<< "$1"
   WD_NAME=$name; WD_MAX=$max; WD_HOLD=""; WD_AGE=""; WD_LAST=""
   case "$meth" in
      stamp)    WD_FILE=$WATCHDOG_DIR/$name.ok ;;
      mtime:*)  WD_FILE=${meth#mtime:} ;;
      *)        WD_FILE=""; WD_VERDICT=badline; return 0 ;;
   esac
   case "$max" in ''|*[!0-9]*) WD_VERDICT=badline; return 0 ;; esac
   case "${pat:--}" in -) WD_PAT=/$name.sh ;; *) WD_PAT=$pat ;; esac
   WD_NEEDS=${needs:--}
   if ! wd_cron_has "$WD_PAT"; then WD_VERDICT=nocron; WD_LAST=$(wd_mtime "$WD_FILE"); return 0; fi
   [ "${2:-0}" = 1 ] && wd_note_seen "$name" "$WD_FILE"
   wd_eval "$name" "$WD_FILE" "$max"
   WD_HOLD=$(wd_hold_reason "$WD_NEEDS")
   if [ -n "$WD_HOLD" ] && [ "$WD_VERDICT" = stale ]; then WD_VERDICT=held; fi
   return 0
}
wd_logfile() {           # 이름 -> 볼 로그 (사람이 읽으라고)
   case "$1" in
      faultwatch) echo /Data_ssd/LOG/faultwatch/faultwatch.log ;;
      reactor-power-log) echo /Data_ssd/LOG/reactor-power/reactor-power-log.log ;;
      mpvwatch)   echo /Data_ssd/LOG/mpvwatch/mpvwatch.log ;;
      dqwatch)    echo /Data_ssd/LOG/dqwatch/dqwatch.log ;;
      postrun_lag) echo "tmux daq 의 postrun pane · /scratch/DAQ_LOG" ;;
      *)          echo "/Data_ssd/LOG/$1.log" ;;
   esac
}

#  postrun_lag 문턱 = max(chain_postrun_lag_max, postrun.params 의 late_wait_min + lag + 5) (2 회전).
#  저계수율(동굴)에서는 postrun 이 늦은 SADC 를 late_wait_min 분까지 [미룸] 으로 기다리는 것이 정상이다 (11.245)
LAG_LIMIT=""
postrun_lag_limit() {
   local lw="" lg="" line k v m
   LAG_LIMIT=$POSTRUN_LAG_MAX
   [ -r "$POSTRUN_PARAMS" ] || return 0
   while IFS= read -r line || [ -n "$line" ]; do
      line=${line%%#*}
      case "$line" in *=*) ;; *) continue ;; esac
      k=$(printf '%s' "${line%%=*}" | tr -d ' \t'); v=$(printf '%s' "${line#*=}" | tr -d ' \t')
      case "$k" in late_wait_min) lw=$v ;; lag) lg=$v ;; esac
   done < "$POSTRUN_PARAMS"
   case "$lw$lg" in ''|*[!0-9]*) return 0 ;; esac
   m=$(( lw + lg + 5 ))
   [ "$m" -gt "$LAG_LIMIT" ] && LAG_LIMIT=$m
   return 0
}
#  postrun 뒤처짐 : 수집 중 heartbeat 서브런 - 그 런의 PRD 개수.  LAG_NOW 에 값, LAG_MSG 에 사유
LAG_NOW=""; LAG_MSG=""
postrun_lag_now() {
   local age phase run sub rr d n
   LAG_NOW=""; LAG_MSG=""
   postrun_lag_limit
   age=$(hb_age) || return 0
   [ "$age" -le "$HB_MAX_AGE" ] || return 0
   phase=$(hb_field phase); [ "$phase" = running ] || return 0
   run=$(hb_field run); sub=$(hb_field subrun)
   case "$run$sub" in ''|*[!0-9]*) return 0 ;; esac
   rr=$(printf '%06d' "$run")
   for d in $RAW_ROOTS; do
      #  ★ NFS(/scratch) 밑 뿌리는 마운트돼 있을 때만 (hard 마운트가 굳으면 [ -d ] 에서 멎는다)
      case "$d" in "$NFS_ROOT"|"$NFS_ROOT"/*) is_mounted "$NFS_ROOT" || continue ;; esac
      [ -d "$d/$rr" ] || continue
      #  sheetlog-auto · websummary 와 같은 방식 : <루트>/<런6자리>/PRD 의 *.root 개수 (ls -U : stat 을 안 건다)
      n=$(ls -U "$d/$rr/PRD" 2>/dev/null | grep -c '\.root$')
      LAG_NOW=$(( sub - n ))
      LAG_MSG="postrun 뒤처짐 : run $run heartbeat 서브런 $sub 대 PRD $n 개 = $LAG_NOW (문턱 $LAG_LIMIT, $d/$rr/PRD)"
      return 0
   done
   return 0
}

#  메일 큐 최고령 : MQ_OLDEST(초) MQ_N(통) MQ_WHERE(큐) MQ_MSG.  failed/ 최근 : MF_N(통) MF_NEWEST(ctime) MF_SUBJ
MQ_OLDEST=""; MQ_N=0; MQ_WHERE=""; MQ_MSG=""; MF_N=0; MF_NEWEST=""; MF_SUBJ=""
mail_queue_scan() {
   local q now t n oldest="" where="" total=0 f c
   now=$(date +%s)
   MF_N=0; MF_NEWEST=""; MF_SUBJ=""
   for q in $MAIL_QUEUE $MAILQ_EXTRA; do
      #  ★ /scratch(NFS) 밑 큐는 마운트돼 있을 때만 -- 마운트 검사를 [ -d ] 보다 먼저 (hard 마운트가 굳으면 stat 이 멎는다)
      case "$q" in "$NFS_ROOT"/*) is_mounted "$NFS_ROOT" || continue ;; esac
      [ -d "$q" ] || continue
      n=0
      while read -r t; do
         t=${t%%.*}; case "$t" in ''|*[!0-9]*) continue ;; esac
         n=$(( n + 1 ))
         if [ -z "$oldest" ] || [ "$t" -lt "$oldest" ]; then oldest=$t; where=$q; fi
      done < <(timeout 20 find "$q" -maxdepth 1 -name '*.mail' -printf '%T@\n' 2>/dev/null)
      total=$(( total + n ))
      #  failed/ : mailq-send 가 5 회 실패 뒤 포기한 것. mv 는 mtime 을 지키므로 '들어온 시각' 은 ctime 으로 본다
      [ -d "$q/failed" ] || continue
      while read -r c f; do
         c=${c%%.*}; case "$c" in ''|*[!0-9]*) continue ;; esac
         MF_N=$(( MF_N + 1 ))
         if [ -z "$MF_NEWEST" ] || [ "$c" -gt "$MF_NEWEST" ]; then
            MF_NEWEST=$c; MF_SUBJ=$(sed -n '1s/^subject: *//p' "$f" 2>/dev/null | cut -c1-120)
         fi
      done < <(timeout 20 find "$q/failed" -maxdepth 1 -name '*.mail' -cmin -$(( MAIL_FAILED_WINDOW_H * 60 )) -printf '%C@ %p\n' 2>/dev/null)
   done
   MQ_N=$total; MQ_WHERE=$where
   if [ -n "$oldest" ]; then MQ_OLDEST=$(( now - oldest )); else MQ_OLDEST=""; fi
   if [ -n "$MQ_OLDEST" ]; then MQ_MSG="메일 큐 ${MQ_N} 통, 가장 오래된 것 $(wd_dur "$MQ_OLDEST") 전 ($MQ_WHERE)"
   else MQ_MSG="메일 큐 비어 있음"; fi
   return 0
}
#  메일이 막혔는가 : 큐 최고령 또는 인증 실패 상태가 MAIL_STALL_MIN 분을 넘었다.  MS_STALL=1 · MS_MSG
#  ★ 인증 실패도 즉시가 아니라 MAIL_STALL_MIN(120 분) 기준으로 울린다 (거짓 알람을 줄이는 쪽, 설계 문구와 다름 -- 리뷰 참고 3)
MS_STALL=0; MS_MSG=""
mail_stall_eval() {
   local first now auth=""
   MS_STALL=0; MS_MSG=""
   mail_queue_scan
   now=$(date +%s)
   if [ -n "$MQ_OLDEST" ] && [ "$MQ_OLDEST" -gt $(( MAIL_STALL_MIN * 60 )) ]; then MS_STALL=1; fi
   if [ -f "${MAILAUTH_STATE:-/nonexistent}" ]; then
      first=$(mailauth_get first 2>/dev/null)
      if type mailauth_sane >/dev/null 2>&1 && mailauth_sane "$first"; then
         auth="메일 인증 실패 $(wd_dur $(( now - first )))째"
         [ $(( now - first )) -gt $(( MAIL_STALL_MIN * 60 )) ] && MS_STALL=1
      else
         auth="메일 인증 실패 상태 파일 있음"
      fi
   fi
   MS_MSG="$MQ_MSG${auth:+ · $auth}"
   return 0
}

#  알림 한 통을 보낸다. 실제로 보냈을 때만 0 (2 회전 : --no-notify · 실패 때 표시를 남기지 않게)
wd_notify() {            # $1 = msg  $2 = 상세 파일
   if [ "$NONOTIFY" -eq 1 ] || [ "$STATUS" -eq 1 ]; then say "  -> 알림 생략 (--no-notify/--status)"; return 1; fi
   if [ "$DRY" -eq 1 ]; then say "  -> [DRY] $NOTIFY watchdog_stale --msg '$1'"; return 1; fi
   #  ★ 9>&- : 우리 잠금(fd 9)을 알림·알람 자식에게 물려주지 않는다 (11.251 ② -- 알람 루프가 잠금을 쥐어 9 시간 50 분)
   if "$NOTIFY" --params "$PARAMS" watchdog_stale --msg "$1" --detail-file "$2" >/dev/null 2>&1 9>&-; then return 0; fi
   log "WARN 알림을 보내지 못했다 (watchdog_stale) -- 표시를 남기지 않는다, 다음 회차가 다시 시도"
   return 1
}

#  한 회차의 감시의 감시. 낡은 것을 모아 알림 한 통 (daq-notify 의 300 초 도배 방지 때문에 이름마다 보내면 둘째부터 먹힌다)
WD_ALERT_LINES=""        # rcmon 용 ★ 줄 (alerts.txt)
WD_SUM=""; WD_SUM_STALE=""; WD_SUM_HELD=""   # 바깥 감시용 요약(summary.txt) 줄 -- 판정은 아래 그대로
check_watchdog() {
   local line stale="" due="" names="" held="" n det msg last
   WD_SUM=""; WD_SUM_STALE=""; WD_SUM_HELD=""
   type wd_eval >/dev/null 2>&1 || return 0          # watchdog-lib.sh 가 없다
   WD_ALERT_LINES=""
   wd_hold_env
   wd_cron_probe
   if [ "$WD_CRON_OK" -eq 0 ]; then
      WD_ALERT_LINES="$WD_ALERT_LINES★ 감시의 감시 : crontab 을 읽지 못했다 -- 이 회차는 판정하지 않았다"$'\n'
      last=$(st_get wd_cron_fail_logged); last=${last:-0}
      if [ "$DRY" -eq 0 ] && [ $(( $(date +%s) - last )) -ge 3600 ]; then
         log "WARN 감시의 감시 : crontab -l 이 실패했다 -- 모든 이름을 판정하지 않는다 (1 시간에 한 번 기록)"
         st_set wd_cron_fail_logged "$(date +%s)"
      fi
      say "  watchdog : crontab 을 읽지 못해 판정 안 함"
   fi
   while IFS= read -r line; do
      [ -n "$line" ] || continue
      wd_judge_line "$line" "$( [ "$DRY" -eq 1 ] && echo 0 || echo 1 )"
      WD_SUM="${WD_SUM}wd_${WD_NAME}=$( case "${WD_AGE:-}" in ''|*[!0-9]*) echo - ;; *) echo $(( WD_AGE / 60 )) ;; esac)/${WD_MAX:--}/${WD_VERDICT}"$'\n'
      case "$WD_VERDICT" in stale) WD_SUM_STALE="$WD_SUM_STALE${WD_SUM_STALE:+,}$WD_NAME" ;; held) WD_SUM_HELD="$WD_SUM_HELD${WD_SUM_HELD:+,}$WD_NAME" ;; esac
      case "$WD_VERDICT" in
         stale)
            msg="$WD_NAME : 마지막 성공 $( [ -n "$WD_LAST" ] && date -d @"$WD_LAST" '+%F %T' || echo '기록 없음 (배포 뒤 한 번도)') · 나이 $(wd_dur "$WD_AGE") (허용 ${WD_MAX}분) · 로그 $(wd_logfile "$WD_NAME")"
            stale="$stale$msg"$'\n'
            WD_ALERT_LINES="$WD_ALERT_LINES★ 감시 멎음 : $msg"$'\n'
            if wd_alert_due "$WD_NAME"; then due="$due$msg"$'\n'; names="$names $WD_NAME"; fi ;;
         held)
            held="$held $WD_NAME($WD_HOLD)" ;;
         ok)
            if [ "$DRY" -eq 0 ] && wd_alert_clear "$WD_NAME"; then
               log "watchdog $WD_NAME 해소 -- 성공 표식이 다시 갱신됐다 ($(date -d @"$WD_LAST" '+%F %T'))"; say "  watchdog $WD_NAME : 해소"
            fi ;;
      esac
   done < <(wd_list)
   if [ -n "$held" ]; then
      say "  watchdog 보류 :$held"
      [ "$DRY" -eq 0 ] && [ "$(st_get wd_held)" != "$held" ] && { log "watchdog 판정 보류 (원인이 이미 알려진 정지) :$held"; st_set wd_held "$held"; }
   elif [ -n "$(st_get wd_held)" ] && [ "$DRY" -eq 0 ]; then
      log "watchdog 보류 끝"; st_set wd_held ""
   fi

   #  postrun 뒤처짐 (연속 2 회). 드릴 중에는 보류
   postrun_lag_now
   n=$(st_get wd_fail_postrun_lag); n=${n:-0}
   if [ "$WD_DRILL" -eq 1 ]; then
      [ -n "$LAG_NOW" ] && say "  watchdog postrun_lag : 보류 (드릴 중) - $LAG_MSG"
   elif [ -n "$LAG_NOW" ] && [ "$LAG_NOW" -gt "$LAG_LIMIT" ]; then
      n=$(( n + 1 )); [ "$DRY" -eq 1 ] || st_set wd_fail_postrun_lag "$n"
      say "  watchdog postrun_lag : 이상 (연속 $n/2) - $LAG_MSG"
      if [ "$n" -ge 2 ]; then
         stale="$stale$LAG_MSG"$'\n'
         WD_ALERT_LINES="$WD_ALERT_LINES★ $LAG_MSG"$'\n'
         if wd_alert_due postrun_lag; then due="$due$LAG_MSG"$'\n'; names="$names postrun_lag"; fi
      else
         log "watchdog postrun_lag 이상 $n/2 : $LAG_MSG"
      fi
   else
      if [ "$n" -gt 0 ] && [ "$DRY" -eq 0 ]; then st_set wd_fail_postrun_lag 0; fi
      if [ -n "$LAG_NOW" ] && [ "$DRY" -eq 0 ] && wd_alert_clear postrun_lag; then
         log "watchdog postrun_lag 해소 -- $LAG_MSG"; say "  watchdog postrun_lag : 해소"
      fi
   fi

   if [ -n "$stale" ]; then
      say "  watchdog : 낡은 감시 $(printf '%s' "$stale" | grep -c .) 개"
      printf '%s' "$stale" | sed 's/^/    /' | while IFS= read -r l; do say "$l"; done
   fi
   if [ -n "$due" ]; then
      msg="감시의 감시 :$(printf '%s' "$names") 가 허용 나이 동안 회차를 마치지 못했다 -- 그 감시가 조용히 멎었다"
      log "watchdog_stale 알림 :$names"
      printf '%s' "$due" | while IFS= read -r l; do log "  $l"; done
      det=$(mktemp "${STATE}.wd.XXXXXX" 2>/dev/null) || det=/dev/null
      { printf '%s' "$due"
        echo
        echo "성공 표식 폴더 : $WATCHDOG_DIR   (각 스크립트가 회차를 마칠 때 <이름>.ok 를 touch 한다)"
        echo "표          : ${WATCHDOG_LIST} $( [ -r "$WATCHDOG_LIST" ] || echo '(없음 -- 내장 표)')"
        echo "crontab     :"; wd_crontab | sed 's/^/  /'
        echo "같은 이름은 6 시간에 한 번만 다시 알린다. 표식이 갱신되면 chainwatch 로그에 '해소' 가 남는다"
        echo "망 단절 · /scratch 빠짐 · 드릴 중에는 그것에 기대는 이름을 판정하지 않는다 (표의 needs 열)"
        echo "메일 막힘(큐 최고령 · 인증 실패 ${MAIL_STALL_MIN}분 넘음, 인증 실패도 즉시가 아니다)은 이 메일이 아니라 소리 알람으로 따로 알린다"; } > "$det" 2>/dev/null
      if wd_notify "$msg" "$det"; then
         for n in $names; do wd_alert_mark "$n"; done
      fi
      [ "$det" != /dev/null ] && rm -f "$det"
   elif [ -n "$stale" ]; then
      log "watchdog 낡음 이어짐 (알림 생략, 같은 이름 6 시간 안) : $(printf '%s' "$stale" | cut -d' ' -f1 | tr '\n' ' ')"
   fi
   return 0
}

#  소리 알람 한 번. 실제로 켰을 때만 0
wd_raise() {             # $1 = 사유
   if [ "$NONOTIFY" -eq 1 ]; then log "알람 생략 (--no-notify) : $1"; return 1; fi
   if "$ALARM_BIN" --params "$PARAMS" --raise "$1" </dev/null >/dev/null 2>&1 9>&-; then
      log "소리 알람을 켰다 : $1"; return 0
   fi
   log "WARN 소리 알람을 켜지 못했다 ($ALARM_BIN) -- 표시를 남기지 않는다, 다음 회차가 다시 시도"
   return 1
}

#  메일이 막혔을 때는 메일로 알릴 수 없다 -> 소리 알람 한 번 (사람이 --silence). 큐가 비어도 스스로 끄지 않고 로그에 '해소' 만.
#  ★ mail_auth_alarm (mailq-send 의 인증 실패 알람) 과는 따로 돈다. 그 키의 동작은 바꾸지 않는다
#  ★ 드릴 중에는 소리를 내지 않는다 (daq-notify 의 드릴 억제와 같게)
check_mail_stall() {
   local was reason seen
   mail_stall_eval
   was=$(st_get mail_stall); was=${was:-0}
   if [ "$MS_STALL" -eq 1 ]; then
      WD_ALERT_LINES="$WD_ALERT_LINES★ 메일 막힘 : $MS_MSG (문턱 ${MAIL_STALL_MIN}분) -- 메일로는 알릴 수 없어 소리 알람"$'\n'
      say "  메일 막힘 : $MS_MSG (문턱 ${MAIL_STALL_MIN}분)"
      if [ "$DRY" -eq 1 ]; then say "  -> [DRY] $ALARM_BIN --raise 'mail_stall : …'"
      else
         [ "$was" = 1 ] || { log "메일 막힘 시작 : $MS_MSG (문턱 ${MAIL_STALL_MIN}분)"; st_set mail_stall 1; }
         if [ "$(st_get mail_stall_alarmed)" != 1 ]; then
            reason="mail_stall : $MS_MSG -- 메일이 ${MAIL_STALL_MIN}분 넘게 안 나간다 (인증 실패도 이 기준, scripts/mailq-send.sh --status)"
            if [ "$WD_DRILL" -eq 1 ]; then log "알람 보류 (드릴 중) : $reason"
            elif wd_raise "$reason"; then st_set mail_stall_alarmed 1; fi
         fi
      fi
   elif [ "$was" = 1 ] && [ "$DRY" -eq 0 ]; then
      log "메일 막힘 해소 : $MS_MSG -- 알람은 스스로 끄지 않는다 (사람이 scripts/daq-alarm.sh --silence)"
      say "  메일 막힘 : 해소"
      st_set mail_stall 0; st_set mail_stall_alarmed 0
   fi

   #  failed/ 에 최근 새로 들어온 메일 (mailq-send 가 포기한 것 -- 큐가 비어 위 검사로는 안 보인다, 리뷰 참고 1)
   if [ "$MF_N" -gt 0 ]; then
      WD_ALERT_LINES="$WD_ALERT_LINES★ 메일 포기 : 최근 ${MAIL_FAILED_WINDOW_H}시간 failed/ 에 ${MF_N} 통 (가장 최근 제목 : ${MF_SUBJ:-?}) -- 보내지 못한 알림이 있다"$'\n'
      say "  메일 포기 : 최근 ${MAIL_FAILED_WINDOW_H}시간 failed/ ${MF_N} 통 (최근 : ${MF_SUBJ:-?})"
      seen=$(st_get mail_failed_seen); seen=${seen:-0}
      if [ "$DRY" -eq 1 ]; then say "  -> [DRY] $ALARM_BIN --raise 'mail_failed : …'"
      elif [ "$MF_NEWEST" -gt "$seen" ]; then
         reason="mail_failed : 최근 ${MAIL_FAILED_WINDOW_H}시간 failed/ 에 ${MF_N} 통 -- 가장 최근 제목 '${MF_SUBJ:-?}' (scripts/mailq-send.sh --status)"
         if [ "$WD_DRILL" -eq 1 ]; then log "알람 보류 (드릴 중) : $reason"
         elif wd_raise "$reason"; then st_set mail_failed_seen "$MF_NEWEST"; fi
      fi
   fi
   return 0
}

#  rcmon 이 읽는 ★ 줄. 회차마다 갈아쓴다 (비면 빈 파일)
wd_write_alerts() {
   [ "$DRY" -eq 1 ] && return 0
   type wd_stamp >/dev/null 2>&1 || return 0
   mkdir -p "$WATCHDOG_DIR" 2>/dev/null
   printf '%s' "$WD_ALERT_LINES" > "$WATCHDOG_DIR/alerts.txt.tmp.$$" 2>/dev/null \
      && mv -f "$WATCHDOG_DIR/alerts.txt.tmp.$$" "$WATCHDOG_DIR/alerts.txt" 2>/dev/null
   rm -f "$WATCHDOG_DIR/alerts.txt.tmp.$$" 2>/dev/null
   return 0
}

# ---- H1 : 재부팅 · 수집이 서 있는데 아무도 모르는 경우 (2026-12-27) -------------------------
#  게이트(gate_on)는 tmux 도 감시자도 없으면 '사람이 세운 것' 으로 보고 아무것도 안 본다. 그런데 PC 가 예기치 않게
#  재부팅되거나 tmux 세션이 실수로 닫혀도 정확히 그 상태다 -> 수집이 서 있는데 알림 0. 11-05 부터 일부러 세울 때는
#  chainwatch.hold 를 남기는 것이 규칙(CLAUDE.md 10)이므로 '일부러' 인지는 hold 로 가린다. 게이트·hold 와 무관하게 매 회차.
REBOOT_HINT="PC 만 켜졌다고 수집을 띄우지 말 것 -- 복구 순서 : 저장소 IPv4 -> /scratch -> HV 망 -> 보드 전원(PDU, TCB 먼저) -> NOTICE -> usbreset 2 회 -> 확인 런 -> HV 채널 -> scripts/daq-tmux.sh (CLAUDE.md 11.225 · 11.244)"
#  알림 한 통. 실제로 보냈을 때만 0 (표시는 보낸 뒤에만 남긴다)
h1_notify() {            # $1=이벤트 $2=msg $3=상세 파일
   if [ "$NONOTIFY" -eq 1 ] || [ "$STATUS" -eq 1 ]; then say "  -> 알림 생략 (--no-notify/--status)"; return 1; fi
   if [ "$DRY" -eq 1 ]; then say "  -> [DRY] $NOTIFY $1 --msg '$2'"; return 1; fi
   if "$NOTIFY" --params "$PARAMS" "$1" --msg "$2" --detail-file "$3" >/dev/null 2>&1 9>&-; then return 0; fi
   log "WARN 알림을 보내지 못했다 ($1) -- 표시를 남기지 않는다, 다음 회차가 다시 시도"
   return 1
}
#  지금 수집 상태 한 줄 (본문용)
h1_state_lines() {
   local a
   echo "tmux 세션 $SESSION : $("$TMUX_BIN" has-session -t "$SESSION" 2>/dev/null && echo 있음 || echo 없음)"
   echo "감시자 rcsupervisor : $("$PGREP_BIN" -x rcsupervisor >/dev/null 2>&1 && echo 살아 있음 || echo 없음)"
   echo "멈춤 파일 $HOLD : $( [ -e "$HOLD" ] && echo "있음 ($(stat -c %y "$HOLD" 2>/dev/null | cut -c1-19))" || echo 없음)"
   echo "$NFS_ROOT : $(is_mounted "$NFS_ROOT" && echo 마운트됨 || echo '마운트 안 됨')"
   if a=$(hb_age); then
      echo "heartbeat : 마지막 갱신 $(date -d @"$(( $(date +%s) - a ))" '+%F %T') ($(wd_dur "$a") 전) · phase=$(hb_field phase) run=$(hb_field run) sub=$(hb_field subrun)"
   else
      echo "heartbeat : 파일 없음 ($HB)"
   fi
}
check_host_reboot() {
   [ "$DRY" -eq 1 ] && return 0
   case "$BOOT_EPOCH" in ''|*[!0-9]*) return 0 ;; esac
   local last d det
   last=$(st_get last_boot)
   case "$last" in
      ''|*[!0-9]*) st_set last_boot "$BOOT_EPOCH"; log "부팅 시각을 처음 남긴다 ($(date -d @"$BOOT_EPOCH" '+%F %T')) -- 알리지 않는다"; return 0 ;;
   esac
   d=$(( BOOT_EPOCH - last )); [ "$d" -lt 0 ] && d=$(( -d ))
   [ "$d" -le 2 ] && return 0
   #  현장 작업 기록 : 이 부팅을 처음 본 회차에 한 번 (알림이 실패해 다음 회차에 다시 와도 두 번 적지 않는다)
   if [ "$(st_get fl_boot)" != "$BOOT_EPOCH" ]; then
      fl_add reboot "PC 부팅 $(date -d @"$BOOT_EPOCH" '+%F %T') (직전에 본 부팅 $(date -d @"$last" '+%F %T')) · 멈춤 파일 $( [ -e "$HOLD" ] && echo 있음 || echo 없음)" system
      st_set fl_boot "$BOOT_EPOCH"
   fi
   det=$(mktemp "${TMPDIR:-/tmp}/chainwatch-boot.XXXXXX" 2>/dev/null) || det=/dev/null
   {
      echo "부팅 시각 : $(date -d @"$BOOT_EPOCH" '+%F %T')   (직전에 본 부팅 $(date -d @"$last" '+%F %T'))"
      h1_state_lines
      echo
      if [ -e "$HOLD" ]; then echo "멈춤 파일이 있어 계획된 작업으로 봅니다 (소리 알람 없이 책임자 메일만). 수집을 다시 받을 때 rm $HOLD"
      else echo "수집이 서 있으면 : 일부러면 touch $HOLD, 아니면 아래 순서로 다시 띄운다 (안 띄우면 ${IDLE_MIN}분 뒤 daq_idle 이 따로 온다)"; fi
      echo "$REBOOT_HINT"
   } > "$det" 2>/dev/null
   local ev=host_rebooted; [ -e "$HOLD" ] && ev=host_rebooted_hold
   local msg="PC 가 다시 켜졌다 ($(date -d @"$BOOT_EPOCH" '+%F %T')) -- 수집 상태를 확인할 것 : tmux $("$TMUX_BIN" has-session -t "$SESSION" 2>/dev/null && echo 있음 || echo 없음) · 감시자 $("$PGREP_BIN" -x rcsupervisor >/dev/null 2>&1 && echo 있음 || echo 없음) · hold $( [ -e "$HOLD" ] && echo 있음 || echo 없음)"
   log "$ev : $msg"
   say "  $ev : $msg"
   #  알린 회차에는 정지 시계를 지금으로 -- 같은 회차의 daq_idle 과 겹치지 않게 (본문에 다시 띄우는 법이 있다). 60 분 뒤에도 서 있으면 daq_idle
   if h1_notify "$ev" "$msg" "$det"; then st_set last_boot "$BOOT_EPOCH"; st_set idle_since "$(date +%s)"; fi
   [ "$det" != /dev/null ] && rm -f "$det"
   return 0
}
#  수집이 돌고 있나. 1 = 돌지 않음. standby(감시자가 스스로 재시도 중)는 '돌고 있음' 으로 본다
H1_COVERED=""
daq_running() {
   "$PGREP_BIN" -x rcsupervisor >/dev/null 2>&1 && return 0
   in_standby && return 0
   local a
   if [ "$(hb_field phase)" = running ] && a=$(hb_age) && [ "$a" -le "$HB_MAX_AGE" ]; then return 0; fi
   return 1
}
#  '돌지 않게 된 시각' : state 의 idle_since, 없으면 heartbeat mtime(마지막으로 살아 있던 때), 그것도 없으면 지금
idle_since_now() {
   local s t
   s=$(st_get idle_since)
   case "$s" in ''|*[!0-9]*) ;; *) echo "$s"; return 0 ;; esac
   t=$(stat -c %Y "$HB" 2>/dev/null)
   case "$t" in ''|*[!0-9]*) date +%s ;; *) echo "$t" ;; esac
}
#  감시자 부재를 이미 다른 사건이 맡고 있나 (gate on 일 때만) : FATAL · 사라짐은 supervisor_down, 하루 상한에 닿은 manual 도 그쪽
h1_covered() {
   H1_COVERED=""
   gate_on || return 1
   "$TMUX_BIN" has-session -t "$SESSION" 2>/dev/null || return 1
   check_supervisor && return 1
   case "$SUPKIND" in
      fatal|gone) H1_COVERED="supervisor_down ($SUPKIND) 이 알린다"; return 0 ;;
      manual)
         local day cnt n
         day=$(date +%Y%m%d); cnt=$(st_get autorestart_supervisor_day)
         case "$cnt" in "$day":*) n=${cnt#*:} ;; *) n=0 ;; esac
         [ "$n" -ge "$SUP_RESTART_DAILY" ] && { H1_COVERED="자동 재기동 하루 상한 -- supervisor_down 이 알린다"; return 0; }
         return 1 ;;
   esac
   return 1
}
#  운영이 잘못 잠긴 것을 드러낸다 (3 회전) : 표식이 있고 다른 경로를 가리키면 진짜 알람·메일이 전부 조용히 안 나간다.
#  chainwatch 자신이 '운영 아님' 이면 1 시간에 한 번 로그 ★ + 매 회차 alerts 줄(rcmon). 알림은 낼 수 없다(잠겨 있으므로)
check_ops_mark() {
   [ "$DRY" -eq 1 ] && return 0
   type ops_guard_eval >/dev/null 2>&1 || return 0
   ops_guard_eval "$DIR"
   local now last
   now=$(date +%s)
   if [ -n "${OPS_WARN:-}" ]; then
      last=$(st_get ops_warn_logged); case "$last" in ''|*[!0-9]*) last=0 ;; esac
      [ $(( now - last )) -ge 3600 ] && { log "★ $OPS_WARN ($OPS_MARK)"; st_set ops_warn_logged "$now"; }
   fi
   [ "$OPS_STATE" = nonops ] || return 0
   WD_ALERT_LINES="$WD_ALERT_LINES★ 운영 표식이 이 저장소가 아니다 -- 알람·메일이 잠겨 있다 ($OPS_MARK -> $OPS_MARK_REPO, 이 판 $OPS_SELF)"$'\n'
   last=$(st_get ops_mark_logged); case "$last" in ''|*[!0-9]*) last=0 ;; esac
   [ $(( now - last )) -ge 3600 ] || return 0
   log "★ 운영 표식이 이 저장소가 아니다 -- 알람·메일이 잠겨 있다 : $OPS_MARK -> $OPS_MARK_REPO (이 판 $OPS_SELF). 운영이면 표식을 고칠 것"
   st_set ops_mark_logged "$now"
   return 0
}
check_daq_idle() {
   [ "$DRY" -eq 1 ] && return 0
   if daq_running; then
      if [ -n "$(st_get idle_since)" ]; then
         log "수집 재개 -- 서 있던 상태 해소 (idle_since 지움)"; say "  daq_idle : 해소됨"
         st_set idle_since ""; st_set idle_alert ""; st_set idle_hold_since ""
      fi
      return 0
   fi
   local since now age last det why="" selfend="" hs
   now=$(date +%s)
   #  ★ hold · 드릴 동안은 정지 시계를 매 회차 지금으로 다시 심는다 -- hold 를 지운 때부터 잰다 (3 회전 B2 :
   #    72 시간 세워 둔 뒤 rm 하는 순간 72 시간짜리 daq_idle 이 나갔다). 세워 둔 기간은 idle_hold_since 로 따로 보인다
   if [ -e "$HOLD" ]; then
      hs=$(st_get idle_hold_since); case "$hs" in ''|*[!0-9]*) hs=$(idle_since_now); st_set idle_hold_since "$hs" ;; esac
      st_set idle_since "$now"
      say "  daq_idle : 세워 둠 (hold) $(wd_dur $(( now - hs )))째 -- 알리지 않는다"; return 0
   fi
   [ -n "$(st_get idle_hold_since)" ] && st_set idle_hold_since ""
   if drill_active; then st_set idle_since "$now"; log "daq_idle 보류 (드릴 중)"; return 0; fi
   since=$(idle_since_now)
   [ -n "$(st_get idle_since)" ] || st_set idle_since "$since"
   age=$(( now - since ))
   if h1_covered; then say "  daq_idle : $H1_COVERED -- 겹쳐 알리지 않는다"; return 0; fi
   [ "$age" -ge $(( IDLE_MIN * 60 )) ] || { say "  daq_idle : 서 있음 $(wd_dur "$age")째 (${IDLE_MIN}분 넘으면 알린다)"; return 0; }
   #  rcmon ★ 줄 : 문턱을 넘은 동안은 매 회차 (알림은 6 시간에 한 번)
   WD_ALERT_LINES="$WD_ALERT_LINES★ 수집 서 있음 : $(wd_dur "$age")째, 멈춤 파일 없음 -- 일부러면 touch $HOLD, 아니면 scripts/daq-tmux.sh --start"$'\n'
   last=$(st_get idle_alert)
   case "$last" in ''|*[!0-9]*) last=0 ;; esac
   if [ $(( now - last )) -lt ${WATCHDOG_REALERT_SEC:-21600} ]; then return 0; fi
   #  --max-cycles · --dry-run 으로 스스로 끝난 시험 런이면 문구로 남긴다 (대기 시간은 같다)
   tail -n 400 "$SUPLOG" 2>/dev/null | grep -a '\[SUP\]' | tail -5 | grep -qE 'max cycles reached|dry-run: stopping' \
      && selfend=" (감시자는 --max-cycles/--dry-run 시험 런으로 스스로 끝났다)"
   [ "$BOOT_EPOCH" -gt "$since" ] 2>/dev/null && why=" · 그 사이 PC 가 다시 켜졌다 ($(date -d @"$BOOT_EPOCH" '+%F %T'))"
   det=$(mktemp "${TMPDIR:-/tmp}/chainwatch-idle.XXXXXX" 2>/dev/null) || det=/dev/null
   {
      echo "서 있기 시작한 때 : $(date -d @"$since" '+%F %T') ($(wd_dur "$age")째)$why$selfend"
      h1_state_lines
      echo
      echo "일부러 세운 것이면 : touch $HOLD   (세워 둔 동안 이 알림이 멎는다. 다시 받을 때 rm)"
      echo "아니면 : scripts/daq-tmux.sh --start   (재부팅 뒤라면 아래 순서부터)"
      echo "$REBOOT_HINT"
   } > "$det" 2>/dev/null
   local msg="수집이 $(wd_dur "$age")째 서 있다 (멈춤 파일 없음) -- 마지막 run $(hb_field run | grep . || echo ?)${why}${selfend}"
   log "daq_idle : $msg"
   say "  daq_idle : $msg"
   if h1_notify daq_idle "$msg" "$det"; then st_set idle_alert "$now"; fi
   [ "$det" != /dev/null ] && rm -f "$det"
   return 0
}

# ---- 현장 작업 기록 (scripts/fieldlog.sh, 2026-12-27) ------------------------------------
#  ★ 어떤 실패에도 0 · 출력 없음 · 5 초 상한 -- 기록을 못 남겨도 회차를 실패시키거나 늘이지 않는다.
#    9>&- : 우리 잠금(fd 9)을 물려주지 않는다 (11.251 ②). --dry-run 은 안 남긴다 (--status 는 main 에 오지 않는다)
fl_add() {               # $1=kind $2=what [$3=who]
   [ "$DRY" -eq 1 ] && return 0
   [ -r "$FIELDLOG" ] || return 0
   local a=(add --kind "$1" --what "$2" --auto --quiet)
   [ -n "${3:-}" ] && a+=(--who "$3")
   timeout 5 bash "$FIELDLOG" "${a[@]}" </dev/null >/dev/null 2>&1 9>&-
   return 0
}
#  파일 첫 줄 앞 200 글자 (UTF-8 글자 단위, 탭은 공백)
fl_first200() { local LC_ALL=C.UTF-8 l; l=$(head -n 1 "$1" 2>/dev/null); l=${l//$'\t'/ }; l=${l//$'\r'/}; printf '%s' "${l:0:200}"; }
#  멈춤 파일의 생김 / 사라짐을 회차 사이 변화로 본다. 처음 보는 회차(배포 직후)는 상태만 남기고 기록하지 않는다
check_hold_change() {
   [ "$DRY" -eq 1 ] && return 0
   local cur=0 prev who why t
   [ -e "$HOLD" ] && cur=1
   prev=$(st_get hold_seen)
   case "$prev" in
      0|1) ;;
      *) st_set hold_seen "$cur"
         [ "$cur" = 1 ] && { st_set hold_info "$(date +%s) $(stat -c %U "$HOLD" 2>/dev/null || echo -)"; st_set hold_reason "$(fl_first200 "$HOLD" 2>/dev/null)"; }
         return 0 ;;
   esac
   [ "$cur" = "$prev" ] && return 0
   if [ "$cur" = 1 ]; then
      who=$(stat -c %U "$HOLD" 2>/dev/null); why=$(fl_first200 "$HOLD" 2>/dev/null)
      fl_add hold_set "멈춤 파일 생김 ($HOLD) : ${why:-(내용 없음)}" "${who:-}"
      st_set hold_info "$(date +%s) ${who:--}"; st_set hold_reason "$why"
      log "현장 작업 기록 : hold_set (소유자 ${who:-?}) ${why:+: $why}"
   else
      read -r t who <<< "$(st_get hold_info)"
      why=$(st_get hold_reason)
      case "$t" in ''|*[!0-9]*) t="" ;; esac
      fl_add hold_clear "멈춤 파일 지움 ($HOLD)$( [ -n "$t" ] && echo " -- 있던 기간 $(wd_dur $(( $(date +%s) - t )))")${why:+ (사유였던 것 : $why)}" "$( [ "${who:--}" != - ] && echo "$who")"
      st_set hold_info ""; st_set hold_reason ""
      log "현장 작업 기록 : hold_clear"
   fi
   st_set hold_seen "$cur"
   return 0
}
#  감시자 정지 / 재기동 (gate on 회차에서 check_supervisor 뒤에).  sup_seen = up | stopped(사람이 세움) | down(FATAL · 사라짐 · 게이트 꺼짐)
#  ★ sup_stop 은 직전 회차에 감시자가 살아 있던 때만 (배포 직후 이미 서 있던 것을 지금 시각으로 적지 않는다)
fl_sup_track() {
   [ "$DRY" -eq 1 ] && return 0
   local prev pid owner auto="" t
   prev=$(st_get sup_seen)
   pid=$("$PGREP_BIN" -x rcsupervisor 2>/dev/null | head -1)
   if [ -n "$pid" ]; then
      if [ "$prev" = stopped ] || [ "$prev" = down ]; then
         owner=$(ps -o user= -p "$pid" 2>/dev/null | tr -d ' ')
         t=$(st_get autorestart_supervisor); case "$t" in ''|*[!0-9]*) t=0 ;; esac
         [ $(( $(date +%s) - t )) -le 1800 ] && auto=" -- chainwatch 가 pane 에서 다시 띄운 것"
         fl_add sup_start "감시자 rcsupervisor 다시 보임 (pid $pid, 직전 상태 $( [ "$prev" = stopped ] && echo '사람이 세움' || echo '멎음/게이트 꺼짐'))$auto" "${owner:-}"
         log "현장 작업 기록 : sup_start (pid $pid)"
      fi
      [ "$prev" = up ] || st_set sup_seen up
   elif [ "$SUPSTOPPED" = 1 ]; then
      if [ "$prev" = up ]; then
         if [ "$SUPSELFEND" = 1 ]; then
            fl_add sup_stop "감시자 rcsupervisor 가 스스로 끝났다 (--max-cycles · --dry-run, 시험 런 -- rcsupervisor.log 마지막 줄 : $(printf '%s' "$SUPDOWN" | cut -c1-160))"
         else
            fl_add sup_stop "감시자 rcsupervisor 가 사람 손으로 섰다 (rcsupervisor.log 마지막 줄 : $(printf '%s' "$SUPDOWN" | cut -c1-180))"
         fi
         log "현장 작업 기록 : sup_stop"
      fi
      [ "$prev" = stopped ] || st_set sup_seen stopped
   elif [ -n "$SUPKIND" ]; then
      [ "$prev" = up ] && st_set sup_seen down
   fi
   return 0
}

# ---- 바깥 감시용 한 파일 요약 (2026-12-27) ---------------------------------------
#  이 회차가 이미 잰 값(WD_SUM · MQ_* · 상태 파일)을 key=value 로 한 번에 쓴다. 다른 스크립트의 --status 는 부르지 않는다.
#  ★ 실패해도 회차를 실패시키지 않는다. 쓰다 만 파일이 보이지 않게 임시 파일 + rename
sum_kv() { printf '%s=%s\n' "$1" "$(printf '%s' "${2:-}" | tr '\t\r\n' '   ')"; }
summary_dq_active() {    # dqwatch 알림 중 열쇠 수. 못 읽으면 ? (상태 파일 나이는 따로)
   [ -r "$DQ_STATE" ] || { echo -; return 0; }
   timeout 5 python3 -I - "$DQ_STATE" <<'PYEOF' 2>/dev/null || echo '?'
import json, sys
d = json.load(open(sys.argv[1]))
k = d.get("keys", {}) if isinstance(d, dict) else {}
print(sum(1 for v in k.values() if isinstance(v, dict) and v.get("active")))
PYEOF
}
write_summary() {
   [ "$DRY" -eq 1 ] && return 0
   local f d tmp now mins phase run sub age rmin ssd mid fwa fwc fwr dqa dqage authf
   d=${WATCHDOG_DIR:-/Data_ssd/LOG/watchdog}; f=${SUMMARY_FILE:-$d/summary.txt}
   mkdir -p "$(dirname "$f")" 2>/dev/null
   tmp=$(mktemp "$f.tmp.XXXXXX" 2>/dev/null) || return 0
   now=$(date +%s)
   phase=$(hb_field phase); run=$(hb_field run); sub=$(hb_field subrun); age=$(hb_age 2>/dev/null)
   rmin=$(hb_rates | awk 'NR==1||$1<m{m=$1} END{ if (NR) printf "%.1f", m; }')
   ssd=$(df_avail_gb "$SSD_ROOT"); mid=""
   [ -d "$MID_ROOT" ] && mid=$(df_avail_gb "$MID_ROOT")
   fwa=$(sed -n 's/^active=//p' "$FW_STATE" 2>/dev/null | head -1); fwc=$(sed -n 's/^consec_alarm=//p' "$FW_STATE" 2>/dev/null | head -1)
   fwr=$(sed -n 's/^checked=//p' "$FW_STATE" 2>/dev/null | head -1)
   dqa=$(summary_dq_active); dqage=$(stat -c %Y "$DQ_STATE" 2>/dev/null); [ -n "$dqage" ] && dqage=$(( (now - dqage) / 60 ))
   authf=0; [ -f "${MAILAUTH_STATE:-/nonexistent}" ] && authf=1
   {
      echo "# RENE DAQ 바깥 감시용 요약 -- chainwatch 가 회차마다 갈아쓴다. 규칙 : docs/ALARM.md '바깥에서 보는 법'"
      sum_kv schema 1
      sum_kv time "$now"
      sum_kv time_str "$(date -d @"$now" '+%F %T %z')"
      sum_kv host "$(hostname -s 2>/dev/null)"
      sum_kv boot "${BOOT_EPOCH:-}"
      sum_kv boot_str "$( [ -n "${BOOT_EPOCH:-}" ] && date -d @"$BOOT_EPOCH" '+%F %T' )"
      sum_kv gate "$(gate_on && echo on || echo off)"
      sum_kv hold "$( [ -e "$HOLD" ] && echo 1 || echo 0 )"
      sum_kv hold_reason "$( [ -e "$HOLD" ] && fl_first200 "$HOLD" 2>/dev/null )"
      sum_kv acq_phase "${phase:--}"
      sum_kv acq_run "${run:--}"
      sum_kv acq_subrun "${sub:--}"
      sum_kv acq_hb_age_s "${age:--}"
      sum_kv acq_standby "$(in_standby && echo "${STANDBY_REASON:-yes}" || echo 0)"
      sum_kv acq_min_rate_hz "${rmin:--}"
      sum_kv supervisor "$("$PGREP_BIN" -x rcsupervisor >/dev/null 2>&1 && echo 1 || echo 0)"
      sum_kv postrun "$(proc_alive 'scripts/postrun\.sh' && echo 1 || echo 0)"
      sum_kv dataflow "$(proc_alive 'scripts/dataflow\.sh' && echo 1 || echo 0)"
      sum_kv scratch_mounted "$(is_mounted "$NFS_ROOT" && echo 1 || echo 0)"
      sum_kv ssd_free_gb "${ssd:--}"
      sum_kv data_free_gb "${mid:--}"
      sum_kv alarm "$( [ -f "$ALARM_STATE_FILE" ] && echo 1 || echo 0 )"
      sum_kv alarm_reason "$( [ -f "$ALARM_STATE_FILE" ] && sed -n 's/^reason=//p' "$ALARM_STATE_FILE" 2>/dev/null | head -1 | cut -c1-200 )"
      sum_kv mailq_n "${MQ_N:-0}"
      sum_kv mailq_oldest_min "$( [ -n "${MQ_OLDEST:-}" ] && echo $(( MQ_OLDEST / 60 )) || echo - )"
      sum_kv mail_failed_recent "${MF_N:-0}"
      sum_kv mail_auth_fail "$authf"
      sum_kv postrun_lag "${LAG_NOW:--}"
      sum_kv dq_active "$dqa"
      sum_kv dq_state_age_min "${dqage:--}"
      sum_kv fw_active "${fwa:--}"
      sum_kv fw_consec_alarm "${fwc:--}"
      sum_kv fw_checked_min "$( case "${fwr:-}" in ''|*[!0-9]*) echo - ;; *) echo $(( (now - fwr) / 60 )) ;; esac )"
      printf '%s' "$WD_SUM"
      sum_kv wd_stale "${WD_SUM_STALE:-}"
      sum_kv wd_held "${WD_SUM_HELD:-}"
   } > "$tmp" 2>/dev/null && chmod 644 "$tmp" 2>/dev/null && mv -f "$tmp" "$f" 2>/dev/null
   rm -f "$tmp" 2>/dev/null
   return 0
}

# ---- 한 조건을 처리한다 ----------------------------------------------
#  연속 CONSEC 회여야 알리고, 이어지는 동안은 REALERT_MIN 간격으로만 알린다.
handle() {               # $1=이벤트  $2=이상이면 1  $3=사유  [$4=연속 문턱 (기본 CONSEC)]
   local ev=$1 bad=$2 msg=$3 n now last consec=${4:-$CONSEC}
   now=$(date +%s)
   n=$(st_get "fail_$ev"); n=${n:-0}
   if [ "$bad" -eq 0 ]; then
      if [ "$n" -gt 0 ]; then
         log "$ev 해소됨 (연속 $n 회 뒤)"
         say "  $ev : 해소됨"
      fi
      st_set "fail_$ev" 0
      return 0
   fi
   n=$(( n + 1 )); st_set "fail_$ev" "$n"
   say "  $ev : 이상 (연속 $n/$consec) - $msg"
   [ "$n" -ge "$consec" ] || { log "$ev 이상 $n/$consec : $msg"; return 0; }
   last=$(st_get "alert_$ev"); last=${last:-0}
   if [ $(( now - last )) -lt $(( REALERT_MIN * 60 )) ]; then
      log "$ev 이상 (알림 생략, ${REALERT_MIN}분 이내) : $msg"
      return 0
   fi
   log "$ev 알림 : $msg"
   if [ "$NONOTIFY" -eq 1 ] || [ "$STATUS" -eq 1 ]; then
      say "  -> 알림 생략 (--no-notify/--status)"
   elif [ "$DRY" -eq 1 ]; then
      say "  -> [DRY] $NOTIFY $ev --msg '$msg'"
   else
      "$NOTIFY" --params "$PARAMS" "$ev" --msg "$msg" >/dev/null 2>&1 \
         || log "WARN 알림을 보내지 못했다 ($ev)"
      st_set "alert_$ev" "$now"
   fi
   [ "$DRY" -eq 1 ] && st_set "alert_$ev" "$now"
   return 0
}

# =====================================================================
main() {
   #  ★ 감시의 감시와 메일 막힘은 게이트·멈춤 파일과 무관하게 언제나 본다 (수집을 세워 둔 동안에도 cron 감시는 살아 있어야 한다)
   check_watchdog
   check_mail_stall
   check_ops_mark
   check_host_reboot
   check_hold_change
   check_daq_idle
   wd_write_alerts
   if ! gate_on; then
      say "운용 중이 아니다 (tmux 세션 daq 도 없고 감시자도 없다). 점검하지 않는다."
      #  세워 둔 동안 카운터가 남아 있으면 다음 기동 때 곧바로 알림이 나간다.
      st_set fail_chain_down 0; st_set fail_rate_low 0; st_set fail_rate_high 0; st_set fail_supervisor_down 0
      #  현장 작업 기록 : 감시자가 살아 있다가 게이트가 꺼졌으면 (tmux 도 감시자도 없음) 다시 보일 때 sup_start 를 남기려고
      [ "$(st_get sup_seen)" = up ] && ! "$PGREP_BIN" -x rcsupervisor >/dev/null 2>&1 && st_set sup_seen down
      return 0
   fi
   say "운용 중 (gate on).  heartbeat=$HB"

   check_chain; local c=$? cmsg n
   cmsg="후처리 사슬이 끊겼다 :${DOWN:+ }$DOWN"
   if [ "$c" -ne 0 ]; then
      n=$(st_get fail_chain_down); n=${n:-0}
      #  연속 문턱에 닿았을 때만 다시 띄운다 (handle 이 알리는 그 회차)
      if [ $(( n + 1 )) -ge "$CONSEC" ]; then
         chain_autorestart
         [ -n "$CHAIN_RESTART" ] && cmsg="$cmsg ; 자동 재기동 : $CHAIN_RESTART"
      fi
      is_mounted "$NFS_ROOT" || cmsg="$cmsg ; $NFS_HINT"
   fi
   handle chain_down "$c" "$cmsg"

   check_supervisor; local sd=$?
   fl_sup_track
   if [ "$sd" -ne 0 ] && [ "$SUPKIND" = manual ]; then
      #  사람이 세운 감시자 : 사건이 아니다. 재기동만 하고(상한·멈춤 파일·30 분 유예는 sup_autorestart 그대로) 로그는 사유가 바뀔 때만
      sup_autorestart
      local mm="감시자 없음 (사람이 세웠다, chain_sup_restart_manual=1) -- 자동 재기동 : ${RESTART_MSG:-다시 띄웠다 (supervisor pane)}"
      if [ "$(st_get manual_restart_msg)" != "$mm" ]; then log "$mm"; [ "$DRY" -eq 1 ] || st_set manual_restart_msg "$mm"; fi
      say "  supervisor : $mm"
      #  하루 상한에 닿아 못 띄우면 조용히 멎은 채 남는다 -- 그때는 한 번 알린다 (리뷰 지적 2)
      case "$RESTART_MSG" in *'오늘 자동 재기동을 이미'*) handle supervisor_down 1 "감시자가 서 있고 자동 재기동 상한에 닿았다 -- 사람이 볼 것 : $RESTART_MSG" 1 ;;
                             *) handle supervisor_down 0 "" ;; esac
   elif [ "$sd" -ne 0 ]; then
      sup_autorestart
      if [ "$SUPKIND" = fatal ]; then
         handle supervisor_down 1 "감시자가 FATAL 로 끝나 수집이 멎었다 : ${SUPDOWN#* \[SUP\] } ; 자동 재기동 : ${RESTART_MSG:-없음}" 1
      else
         handle supervisor_down 1 "★ 감시자가 'stop' 줄 없이 사라졌다 (kill -9 · OOM?) -- 마지막 줄 : ${SUPDOWN} ; 자동 재기동 : ${RESTART_MSG:-없음}" 1
      fi
   else
      handle supervisor_down 0 ""
   fi

   check_disk

   note_run_seen
   check_rate;  local r=$?
   handle rate_low "$r" "$RATE_MSG"

   #  ★ 비정상 기준 = 30,000 Hz 이상 (연속 조건 없이 즉시). 20,000 이상은 경고 문구만
   check_rate_high; local h=$?
   if [ -n "$WARN_MSG" ]; then log "$WARN_MSG"; say "  $WARN_MSG"; st_set warn_rate_high "$(date '+%F %T') $WARN_MSG"; else st_set warn_rate_high ""; fi
   if [ "$h" -ne 0 ]; then rate_stop; [ -n "$STOP_MSG" ] && HIGH_MSG="$HIGH_MSG $STOP_MSG"; fi
   handle rate_high "$h" "$HIGH_MSG" 1

   check_runchange
   tail_kick
   return 0
}

if [ "$STATUS" -eq 1 ]; then
   echo "chainwatch 상태  $(date '+%F %T')"
   echo "  문턱      : 계수율 하한 ${MINRATE} Hz (연속 ${CONSEC} 회) · ★ 경고 ${WARNRATE} Hz 이상 · 알람+메일 ${ALARMRATE} Hz 이상 (즉시) · warmup ${WARMUP}s · 재알림 ${REALERT_MIN}분"
   if gate_on; then echo "  운용      : 중 (gate on)"; else echo "  운용      : 아님 (gate off)"; fi
   is_mounted "$NFS_ROOT" && echo "  $NFS_ROOT  : 마운트됨" || echo "  $NFS_ROOT  : ★ 마운트 안 됨"
   proc_alive 'scripts/postrun\.sh'  && echo "  postrun   : 살아 있음" || echo "  postrun   : ★ 없음"
   proc_alive 'scripts/dataflow\.sh' && echo "  dataflow  : 살아 있음" || echo "  dataflow  : ★ 없음"
   if a=$(hb_age); then
      echo "  heartbeat : ${a}초 전 · phase=$(hb_field phase) run=$(hb_field run) sub=$(hb_field subrun)"
      echo "  계수율    : $(sed -n 's/^daq[0-9]*=//p' "$HB" 2>/dev/null | tr '\n' ' ')"
   else
      echo "  heartbeat : 파일 없음 ($HB)"
   fi
   cd=$(st_get fail_chain_down); rl=$(st_get fail_rate_low); rh=$(st_get fail_rate_high)
   echo "  연속 카운터 : chain_down=${cd:-0} rate_low=${rl:-0} rate_high=${rh:-0} supervisor_down=$(st_get fail_supervisor_down | grep . || echo 0)  (문턱 $CONSEC, rate_high·supervisor_down 은 1)"
   echo "  계수율 기준 : $(hb_rate_kind)"
   w=$(st_get warn_rate_high); [ -n "$w" ] && echo "  ★ 경고     : $w"
   echo "  런 추적     : last_run=$(st_get last_run)  처음 본 런/시각=$(st_get run_first_seen | awk '{ if ($2 != "") printf "%s %s", $1, strftime("%m-%d %H:%M:%S", $2); else print "-" }')  (교체 간격 문턱 ${ROTATE_GAP}s · DB $DBFILE · warmup 은 daqtime 또는 벽시계)"
   for d in "$SSD_ROOT:$SSD_MIN_GB:$SSD_ALARM_GB" "$MID_ROOT:$MID_MIN_GB:$MID_ALARM_GB"; do
      IFS=: read -r dr dm da <<< "$d"
      [ -d "$dr" ] && echo "  디스크      : $dr 여유 $(df_avail_gb "$dr") GB  (메일 < $dm · 알람 < $da)"
   done
   if in_standby; then echo "  감시자      : 대기 (standby=${STANDBY_REASON:-?} run=${STANDBY_RUN:-?}, $STANDBY_FROM) -- 계수율·런 교체 판정 안 함"
   elif "$PGREP_BIN" -x rcsupervisor >/dev/null 2>&1; then echo "  감시자      : 살아 있음  (rate_high 마감 요청 chain_rate_stop=$RATE_STOP)"
   else
      check_supervisor
      if [ "$SUPKIND" = fatal ]; then echo "  감시자      : ★ FATAL 로 끝났다 -- $SUPDOWN"
      elif [ "$SUPKIND" = gone ]; then echo "  감시자      : ★ 'stop' 줄 없이 사라졌다 (kill -9 · OOM?) -- 마지막 줄 : $SUPGONE"
      elif [ "$SUPKIND" = manual ]; then echo "  감시자      : 없음 (사람이 세웠다) -- chain_sup_restart_manual=1 : 멈춤 파일이 없으면 ${SUP_RESTART_AFTER_MIN}분 뒤 다시 띄운다 ($(st_get manual_restart_msg | sed 's/.*자동 재기동 : //' | grep . || echo "아직 회차 전"))"
      else echo "  감시자      : 없음 (사람이 세웠다 -- chain_sup_restart_manual=0 이라 다시 띄우지 않는다)"; fi
   fi
   mailauth_status_line "  " || true
   #  ---- 감시의 감시 (읽기 전용 : '처음 본 시각' 도 남기지 않는다) ----
   if type wd_eval >/dev/null 2>&1; then
      echo "  감시의 감시 : 성공 표식 $WATCHDOG_DIR · 표 $WATCHDOG_LIST$( [ -r "$WATCHDOG_LIST" ] || echo ' (없음 -- 내장 표)')"
      wd_hold_env; wd_cron_probe
      [ "$WD_CRON_OK" -eq 0 ] && echo "    ★ crontab 을 읽지 못했다 -- cron 회차는 아무것도 판정하지 않는다"
      [ "$WD_DRILL" -eq 1 ] && echo "    ★ 드릴 중 -- 전부 보류"
      [ "$WD_NET_DOWN" -eq 1 ] && echo "    망 단절 (netsync net=down) -- needs=net 인 이름 보류"
      [ "$WD_NFS_DOWN" -eq 1 ] && echo "    $NFS_ROOT 마운트 안 됨 -- needs=nfs 인 이름 보류"
      printf '    %-18s %-19s %-14s %-7s %s\n' 이름 마지막성공 나이 허용분 판정
      wd_row() {   # 이름 판정변수들
         local v
         case "$WD_VERDICT" in
            ok) v="정상" ;; stale) v="★ 낡음 -- 감시가 멎었다" ;; grace) v="유예 (표식 아직 없음, 처음 본 뒤 잰다)" ;;
            new) v="표식 없음 (다음 회차부터 잰다)" ;; nocron) v="crontab 에 없음 -- 판정 안 함" ;; badline) v="★ 표 줄 오류" ;;
            held) v="보류 : $WD_HOLD (낡았으나 원인이 이미 알려졌다)" ;; *) v=$WD_VERDICT ;;
         esac
         printf '    %-18s %-19s %-14s %-7s %s\n' "$1" "$( [ -n "$WD_LAST" ] && date -d @"$WD_LAST" '+%m-%d %H:%M:%S' || echo -)" "$( [ -n "$WD_AGE" ] && wd_dur "$WD_AGE" || echo -)" "${WD_MAX:-?}" "$v"
      }
      while IFS= read -r line; do [ -n "$line" ] || continue; wd_judge_line "$line" 0; wd_row "$WD_NAME"; done < <(wd_list)
      #  chainwatch 자신은 netsync 가 판정한다 (허용 15 분). 여기서는 보여만 준다
      WD_MAX=${NETSYNC_CHAINWATCH_MAX_MIN:-15}
      if wd_cron_has /chainwatch.sh; then wd_eval chainwatch "$WATCHDOG_DIR/chainwatch.ok" "$WD_MAX"; else WD_VERDICT=nocron; WD_LAST=$(wd_mtime "$WATCHDOG_DIR/chainwatch.ok"); WD_AGE=""; fi
      wd_row "chainwatch(netsync)"
      postrun_lag_now
      if [ -n "$LAG_NOW" ]; then
         echo "    postrun_lag        $LAG_MSG$( [ "$LAG_NOW" -gt "$LAG_LIMIT" ] && echo "  ★ (연속 $(st_get wd_fail_postrun_lag | grep . || echo 0)/2)" )"
      else
         echo "    postrun_lag        수집 중이 아니다 -- 판정 안 함 (문턱 $LAG_LIMIT)"
      fi
   fi
   mail_stall_eval
   echo "  메일 큐     : $MS_MSG$( [ "$MS_STALL" -eq 1 ] && echo "  ★ ${MAIL_STALL_MIN}분 넘게 막혔다 -- 메일로는 알릴 수 없어 소리 알람 (알람 켬 $(st_get mail_stall_alarmed | grep . || echo 0))" )"
   [ "$MF_N" -gt 0 ] && echo "  ★ 메일 포기 : 최근 ${MAIL_FAILED_WINDOW_H}시간 failed/ 에 ${MF_N} 통 (가장 최근 제목 : ${MF_SUBJ:-?})"
   #  H1 (읽기 전용 : idle_since 를 심지 않는다)
   if daq_running; then echo "  수집        : 도는 중"
   else
      _s=$(idle_since_now); _a=$(( $(date +%s) - _s ))
      _h=$(st_get idle_hold_since); case "$_h" in ''|*[!0-9]*) ;; *) _a=$(( $(date +%s) - _h )) ;; esac
      if [ -e "$HOLD" ]; then echo "  수집        : 서 있음 $(wd_dur "$_a")째 (hold 있음 -- 세워 둠, hold 를 지우면 그때부터 ${IDLE_MIN}분을 잰다)"
      else echo "  수집        : ★ 서 있음 $(wd_dur "$_a")째 (hold 없음 -- ${IDLE_MIN}분 넘으면 daq_idle$(h1_covered && echo ", 지금은 $H1_COVERED"))"; fi
   fi
   case "$BOOT_EPOCH" in ''|*[!0-9]*) ;; *) echo "  부팅        : $(date -d @"$BOOT_EPOCH" '+%F %T') ($(wd_dur $(( $(date +%s) - BOOT_EPOCH ))) 전)$( [ -n "$(st_get last_boot)" ] && [ "$(st_get last_boot)" != "$BOOT_EPOCH" ] && echo '  ★ 아직 알리지 않은 재부팅')" ;; esac
   echo "  $(ops_guard_line "$DIR")$( type ops_guard_eval >/dev/null 2>&1 && ops_guard_eval "$DIR" && [ "$OPS_STATE" = nonops ] && echo '  ★ 알람·메일이 잠겨 있다 -- 운영이면 표식을 고칠 것')"
   [ -e "$HOLD" ] && echo "  ★ 멈춤 파일 : $HOLD -- pane 자동 재기동을 하지 않는다 (알림은 나간다)"
   echo "  꼬리 마감   : chain_tailfinish=$TAIL_FINISH  (상세 : scripts/tailfinish.sh --status)"
   echo "  자동 재기동 : postrun/dataflow chain_autorestart=$AUTORESTART · 감시자 chain_sup_autorestart=$SUP_AUTORESTART (하루 ${SUP_RESTART_DAILY} 회, 끝난 뒤 ${SUP_RESTART_AFTER_MIN}분) · 마지막 $(for k in postrun dataflow supervisor; do t=$(st_get autorestart_$k); printf '%s=%s ' $k "$( [ -n "$t" ] && date -d @"$t" '+%m-%d %H:%M' || echo -)"; done)"
   exit 0
fi

#  두 번 겹쳐 돌지 않는다 (cron 이 5분마다 부른다)
exec 9>"$LOCK" 2>/dev/null || exec 9>/dev/null
flock -n 9 2>/dev/null || { log "이미 실행 중. 건너뛴다"; exit 0; }

main
write_summary
#  ★ 성공 표식은 잠금을 얻어 회차를 끝까지 돈 때만 (잠금에 막힌 회차 · --dry-run 은 남기지 않는다). netsync 가 이 나이를 본다
[ "$DRY" -eq 1 ] || wd_stamp chainwatch
exit 0
