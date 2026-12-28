#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  daq-notify.sh - DAQ 사건 하나를 알람과 메일로 내보내는 단일 진입점.
#
#  사용 :
#     daq-notify.sh [--params <파일>] <이벤트> [--run N] [--msg '...']
#                   [--detail-file <파일>] [--dry-run]
#
#  이벤트 (config/notify.params 의 on_<이벤트> 가 무엇을 할지 정한다)
#     restart          런 하나가 실패해 감시자가 재시작했다
#     stale            런이 쓰기 도중 멈춰 감시자가 개입했다
#     recovered        연속 실패 뒤 usbreset 자동 복구에 성공했다
#     recovery_failed  자동 복구가 끝내 안 됐다. ★ 사람이 현장에 가야 한다
#     fatal            감시자가 포기하고 종료한다
#     backup_audit     로컬과 경희대를 대조한 결과 (scripts/backup-audit.sh)
#     sheetlog         구글시트 런 로그에 등재했다 (scripts/sheetlog-auto.sh)
#     chain_down       후처리 사슬이 끊겼다 -- /scratch·postrun·dataflow 중 하나가 없다
#     rate_low         수집은 도는데 ADC 별 계수율이 문턱 아래다 (HV 를 먼저 의심)
#     rate_high        ★ ADC 별 계수율이 30,000 Hz 이상 (잡음 트리거). 알람 + 책임자 메일 (2026-09-14 사용자 지시)
#     rotate           정상 런 교체 (이전 런 정상 마감, 간격 짧음). ★ 책임자에게만
#     resumed          문제(실패·정지) 뒤 새 런이 warmup 을 넘겨 정상 가동에 들어갔다
#                      위 넷은 scripts/chainwatch.sh 가 보낸다
#     backup_session   저장소 서버의 외장하드 백업 세션이 시작/종료됐다 (새 판인지 포함). scripts/backup-sheetlog.sh
#     websummary       런 서머리 웹 발행이 막혔다 (단계 실패·대조 불일치). tools/monitor/websummary.sh. 같은 사유로는 한 번만
#     supervisor_down  ★ 감시자가 FATAL 로 끝나 수집이 멎었다 (chainwatch). 알람 + 메일. 자동 재기동 결과를 함께 싣는다
#     disk_low         /Data_ssd 여유가 문턱 아래다 (chainwatch). 알람 문턱 아래면 --force-alarm 으로 온다
#     mid_disk_low     /data 여유가 문턱 아래다 (같은 규칙). 사건명을 나눈 것은 도배 방지(300 초)에 서로 먹히지 않게
#     standby_retry    감시자가 대기(standby) 중 재시도했다 (시간당 1 회, 하루 24 통 가능). ★ 기본은 로그만(none) --
#                      대기에 들어간 사건(fatal)은 이미 한 번 나간다. 메일로 받으려면 on_standby_retry = mail
#     net_down         바깥 망(메일·시트)이 끊겼다 (scripts/netsync.sh). 큐에 들어가 망이 돌아올 때 나간다
#     net_restored     바깥 망이 돌아왔다 -- 밀린 메일·시트를 내보낸 결과
#     no_events        ★ 부팅·DRAM 은 정상인데 사건 0 인 런(totev 가 시작부터 0)이 연속 (감시자 --no-events-limit).
#                      감시자는 곧바로 usb-recover --no-events (전원 재투입까지) 를 부른다. 기본 both, 전문가 목록
#                      (2026-11-08 run 4441~4445 : 전원 재투입 뒤 보드가 트리거를 못 내는 상태로 올라왔다)
#     tail_finish      비정상으로 끝난 런의 꼬리를 자동 마감했다 (scripts/tailfinish.sh). 책임자만
#     tail_finish_failed  꼬리 자동 마감이 시도 상한까지 안 됐다. 사람이 볼 것. 책임자만
#     trigger_fault    ★ 트리거 다중도 판단 고장 의심 (scripts/faultwatch.sh, 2026-12-05 동굴 사건 11.246 의 재발 감시).
#                      알람 + 메일, 기본 전문가 목록 (params 에 mail_expert_events 가 있으면 거기에 넣을 것)
#     trigger_fault_resolved  위 지표가 정상으로 돌아왔다. 메일 한 번
#     faultwatch_stuck faultwatch 가 여러 회차 연속 서브런을 못 읽어 감시가 멎었다. 책임자만 (전문가 목록에 넣지 말 것)
#     watchdog_stale   ★ 감시의 감시 (2026-12-27) : cron 감시 스크립트의 성공 표식(/Data_ssd/LOG/watchdog/<이름>.ok)이
#                      허용 나이보다 낡았다 -- 그 감시가 조용히 멎었다. 또는 postrun 이 수집보다 크게 뒤처졌다(postrun_lag).
#                      chainwatch 가 보내고, chainwatch 자신이 멎은 것은 netsync 가 보낸다. 기본 both(알람+메일), 책임자만
#                      (전문가 목록에 넣지 말 것). 한 회차에 여럿이 낡으면 한 통으로 묶는다 (위 300 초 도배 방지)
#     host_rebooted    ★ (2026-12-27 H1) PC 가 다시 켜졌다 (chainwatch 가 부팅 시각 변화로 본다, 부팅 한 번에 한 통).
#                      기본 both. 문제 -> 전문가 목록 + 책임자가 정책이라 mail_expert_events 에 넣는 것이 맞다
#     host_rebooted_hold  재부팅을 봤는데 멈춤 파일(chainwatch.hold)이 있다 = 계획된 작업. 기본 mail(알람 없음), 책임자만
#                      (전문가 목록에 넣지 말 것)
#     daq_idle         ★ (2026-12-27 H1) 수집이 chain_idle_alarm_min(60) 분 넘게 서 있는데 멈춤 파일(chainwatch.hold)이 없다
#                      (tmux 가 닫혔거나 재부팅 뒤). 6 시간에 한 번. 기본 both. mail_expert_events 에 넣는 것이 맞다
#     dq_alarm         ★ 자료 품질 이상 -- 채널별 원시 관측량(파형 모양·기준선·전하·시각·비트)이 기준과 다르다 (scripts/dqwatch.sh).
#                      설계상 전문가 목록 + 책임자이나 시운전(처음 7 일)은 책임자만 : mail_expert_events 에 넣지 않는다
#     dq_resolved      위 지표가 기준으로 돌아왔다. 메일 한 번
#     dq_intermittent  짧은 이상 구간(알람 1~2 창)이 24 시간에 여러 번. 책임자만
#     dq_digest        자료 품질 일일 요약 (09:07). 책임자만. ★ 오지 않는 날은 감시가 멎은 것
#     dqwatch_stuck    dqwatch 가 잠금 · 추출기 문제로 멎었다. 책임자만
#     dq_runqa         개입(현장 작업 · 설정 변경 · 긴 공백 · 비정상 종료 · 재부팅) 뒤 첫 런의 런 QA 보고 -- OK 여도 보낸다.
#                      DAQ 로그(DRAM 정렬 · USB 오류 · pedestal)가 기준과 달라도 보낸다. 책임자만, 소리 없음
#     extwatch_gs_stale  PC 밖에서 보는 장치(scripts/extwatch.sh, 2026-12-28) : 구글 쪽 Apps Script 의 확인 시각(J2)이
#                      오래 안 바뀐다 -- 구글 쪽 감시가 멎었다. 책임자만, 소리 없음 (mail_expert_events 에 넣지 말 것)
#     extwatch_gs_ok   위가 다시 바뀌기 시작했다. 책임자만
#     extwatch_push_fail  PC 가 heartbeat 를 구글 시트에 못 쓴 지 오래다 (망은 살아 있다). 책임자만, 소리 없음
#
#  ★ 메일이 안 나가면 버리지 않는다 (2026-11-05). /Data_ssd/LOG/MAILQ 에 mailq-send.sh 와 같은 형식으로
#    적재하고, mailq-send(cron 5분) · netsync(망 복귀 때) 가 내보낸다. netsync 가 망 단절(net=down)이라고
#    적어 두었으면 30 초 타임아웃을 기다리지 않고 곧바로 적재한다. 알람(소리)은 메일과 무관하게 먼저 울린다.
#
#  옵션 --force-alarm : 그 사건의 on_<이벤트> 가 mail 이어도 이번에는 알람까지 (disk_low 알람 문턱)
#
#  ★ 자율 복구 드릴 중이면 (drill_flag, 기본 /Data_ssd/LOG/drill.active, 2026-11-06)
#    모든 사건을 책임자(routine)에게만, 제목 앞에 [DRILL], 본문 머리에 '드릴 중 발생', 알람(소리)은 울리지 않는다.
#    11-05 드릴이 망이 산 채로 돌아 전문가 13 명에게 2 시간 동안 메일 10 통이 나갔다.
#
#  누구에게 가나 (config/notify.params 의 mail_expert_events, 2026-09-09 사용자 지시)
#     목록에 있는 사건  -> 전문가 목록 + 책임자   (문제가 생겼거나, 해결돼 다시 정상 가동)
#     그 밖의 사건      -> 책임자만               (정상 런 교체 rotate 가 대표)
#     비어 있으면 예전 규칙 : recovery_failed · fatal 만 전문가
#
#  rcsupervisor 가 이것을 부른다 :
#     rcsupervisor --notify-cmd <이 스크립트>
#
#  ★ 이 스크립트는 절대 실패로 죽지 않는다. 알림이 감시자를 끌고 내려가면
#    안 되기 때문이다. 문제가 있으면 로그에 적고 종료코드 0 으로 돌아간다.
#
#  ★ 메일 본문에 진단을 담는다. 새벽에 전화를 받은 사람이 메일만 보고
#    "가야 하는가"를 판단할 수 있어야 한다.
# ---------------------------------------------------------------------
set -u

DIR=$(cd "$(dirname "$0")/.." && pwd)
PARAMS=$DIR/config/notify.params
ALARM=$DIR/scripts/daq-alarm.sh
MAILER=$DIR/tools/notify/send_mail.py

HB=/Data/LOG/rcterm.hb
SUPLOG=/Data/LOG/rcsupervisor.log
RCLOG=/Data/LOG/rcterm.log
DAQLOG=/Data_ssd/LOG
ALARM_STATE=/Data/LOG/daq-alarm.state
MAIL_MIN_INTERVAL=300
NOTIFY_LOG=${NOTIFY_LOG:-/Data/LOG/daq-notify.log}   # 시험은 갈아끼운다 -- 운영 로그를 더럽히지 않게
NOTIFY_MAILQ=${NOTIFY_MAILQ:-/Data_ssd/LOG/MAILQ}      # 못 보낸 메일을 쌓는 곳. mailq-send.sh 가 비운다
[ -n "${NOTIFY_MAILER:-}" ] && MAILER=$NOTIFY_MAILER   # 시험용 가짜 발송기
[ -n "${NOTIFY_ALARM:-}" ] && ALARM=$NOTIFY_ALARM      # 시험용 가짜 알람
# shellcheck source=/dev/null
. "$DIR/scripts/netsync-lib.sh" 2>/dev/null || netsync_is_down() { return 1; }
#  운영 사본이 아니면 메일을 보내지도 운영 큐에 쌓지도 않는다 (scripts/ops-guard-lib.sh, 2026-12-27). 없으면 예전처럼
# shellcheck source=/dev/null
. "$DIR/scripts/ops-guard-lib.sh" 2>/dev/null || { ops_guard_blocked() { return 1; }; ops_guard_line() { echo "운영 표식 : (ops-guard-lib.sh 없음)"; }; }
type drill_active >/dev/null 2>&1 || { drill_active() { return 1; }; drill_flag_param() { :; }; }

declare -A ON=( [restart]=mail [stale]=mail [recovered]=mail \
                [recovery_failed]=both [fatal]=both [backup_audit]=mail \
                [sheetlog]=mail [chain_down]=mail [rate_low]=mail [rate_high]=both \
                [rotate]=mail [resumed]=mail [backup_session]=mail [websummary]=mail \
                [supervisor_down]=both [disk_low]=mail [mid_disk_low]=mail [standby_retry]=none [net_down]=mail [net_restored]=mail \
                [tail_finish]=mail [tail_finish_failed]=mail [no_events]=both \
                [trigger_fault]=both [trigger_fault_resolved]=mail [faultwatch_stuck]=mail [watchdog_stale]=both \
                [host_rebooted]=both [host_rebooted_hold]=mail [daq_idle]=both \
                [dq_alarm]=mail [dq_resolved]=mail [dq_intermittent]=mail [dq_digest]=mail [dqwatch_stuck]=mail [dq_runqa]=mail \
                [extwatch_gs_stale]=mail [extwatch_gs_ok]=mail [extwatch_push_fail]=mail )
EXPERT_EVENTS="recovery_failed fatal"     # params 의 mail_expert_events 가 덮어쓴다 (없으면 no_events 도 expert, 아래)

log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$NOTIFY_LOG" 2>/dev/null; }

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
         alarm_state)        ALARM_STATE=$v ;;
         mail_min_interval)  MAIL_MIN_INTERVAL=$v ;;
         on_restart)         ON[restart]=$v ;;
         on_stale)           ON[stale]=$v ;;
         on_recovered)       ON[recovered]=$v ;;
         on_recovery_failed) ON[recovery_failed]=$v ;;
         on_fatal)           ON[fatal]=$v ;;
         on_backup_audit)    ON[backup_audit]=$v ;;
         on_sheetlog)        ON[sheetlog]=$v ;;
         on_chain_down)      ON[chain_down]=$v ;;
         on_rate_low)        ON[rate_low]=$v ;;
         on_rate_high)       ON[rate_high]=$v ;;
         on_rotate)          ON[rotate]=$v ;;
         on_resumed)         ON[resumed]=$v ;;
         on_backup_session)  ON[backup_session]=$v ;;
         on_websummary)      ON[websummary]=$v ;;
         on_supervisor_down) ON[supervisor_down]=$v ;;
         on_disk_low)        ON[disk_low]=$v ;;
         on_mid_disk_low)    ON[mid_disk_low]=$v ;;
         on_standby_retry)   ON[standby_retry]=$v ;;
         on_net_down)        ON[net_down]=$v ;;
         on_net_restored)    ON[net_restored]=$v ;;
         on_tail_finish)     ON[tail_finish]=$v ;;
         on_tail_finish_failed) ON[tail_finish_failed]=$v ;;
         on_no_events)       ON[no_events]=$v ;;
         on_trigger_fault)   ON[trigger_fault]=$v ;;
         on_trigger_fault_resolved) ON[trigger_fault_resolved]=$v ;;
         on_faultwatch_stuck) ON[faultwatch_stuck]=$v ;;
         on_watchdog_stale)  ON[watchdog_stale]=$v ;;
         on_host_rebooted)   ON[host_rebooted]=$v ;;
         on_host_rebooted_hold) ON[host_rebooted_hold]=$v ;;
         on_daq_idle)        ON[daq_idle]=$v ;;
         on_dq_alarm)        ON[dq_alarm]=$v ;;
         on_dq_resolved)     ON[dq_resolved]=$v ;;
         on_dq_intermittent) ON[dq_intermittent]=$v ;;
         on_dq_digest)       ON[dq_digest]=$v ;;
         on_dqwatch_stuck)   ON[dqwatch_stuck]=$v ;;
         on_dq_runqa)        ON[dq_runqa]=$v ;;
         on_extwatch_gs_stale)  ON[extwatch_gs_stale]=$v ;;
         on_extwatch_gs_ok)     ON[extwatch_gs_ok]=$v ;;
         on_extwatch_push_fail) ON[extwatch_push_fail]=$v ;;
         mail_queue)         NOTIFY_MAILQ=$v ;;
         mail_expert_events) EXPERT_EVENTS=$v ;;
         drill_flag)         drill_flag_param "$v" ;;
         *) : ;;
      esac
   done < "$f"
}

# ---- 인자 ------------------------------------------------------------
EVENT=""; RUN=""; MSG=""; DETAIL=""; DRY=0; FORCE_ALARM=0
while [ $# -gt 0 ]; do
   case "$1" in
      --params)      PARAMS=$2; shift 2 ;;
      --run)         RUN=$2; shift 2 ;;
      --msg)         MSG=$2; shift 2 ;;
      --detail-file) DETAIL=$2; shift 2 ;;
      --dry-run)     DRY=1; shift ;;
      --force-alarm) FORCE_ALARM=1; shift ;;
      -h|--help)     sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      -*)            echo "모르는 인자 : $1" >&2; exit 0 ;;
      *)             EVENT=$1; shift ;;
   esac
done
if [ -z "$EVENT" ]; then sed -n '2,28p' "$0" | sed 's/^# \{0,1\}//'; exit 0; fi
load_params "$PARAMS"
#  시험용 : 도배 방지 표식(.notify-<사건>.last)이 운영 /Data/LOG 에 남지 않게. params 보다 이긴다
[ -n "${NOTIFY_ALARM_STATE:-}" ] && ALARM_STATE=$NOTIFY_ALARM_STATE

ACT=${ON[$EVENT]:-mail}
if [ "$FORCE_ALARM" -eq 1 ]; then
   case "$ACT" in mail) ACT=both ;; none) ACT=alarm ;; esac
fi
DRILL=0; drill_active && DRILL=1
if [ "$DRILL" -eq 1 ]; then         # 드릴 중 : 알람 없음
   case "$ACT" in both) ACT=mail ;; alarm) ACT=none ;; esac
   log "event=$EVENT run=${RUN:-?} act=$ACT drill=1 msg=${MSG:-}"
else
   log "event=$EVENT run=${RUN:-?} act=$ACT msg=${MSG:-}"
fi

# ---- 도배 방지 -------------------------------------------------------
#  놓치면 안 되는 둘은 제한하지 않는다.
#  dq_* 도 제한하지 않는다 : dqwatch 가 열쇠별로 이미 중복을 막고, 같은 사건 이름이라도 다른 열쇠(다른 채널 ·
#  지표)일 수 있다. 여기서 버리면 dqwatch 는 보낸 것으로 알고 6 시간 동안 다시 안 보낸다 (dq_resolved 는 영영).
#  ★ 표식은 메일을 보냈거나 큐에 쌓은 뒤에만 남긴다 (throttle_mark). 예전에는 보내기 전에 남겨
#    발송이 실패해도 MAIL_MIN_INTERVAL 동안 같은 사건을 다시 시도하지 않았다.
throttle_markfile() { echo "$(dirname "$ALARM_STATE")/.notify-$EVENT.last"; }
throttled() {
   case "$EVENT" in recovery_failed|fatal|dq_alarm|dq_resolved|dq_intermittent|dq_digest|dqwatch_stuck|dq_runqa) return 1 ;; esac
   local mark now last
   mark=$(throttle_markfile)
   now=$(date +%s)
   if [ -r "$mark" ]; then
      last=$(cat "$mark" 2>/dev/null || echo 0)
      if [ $(( now - ${last:-0} )) -lt "$MAIL_MIN_INTERVAL" ] 2>/dev/null; then return 0; fi
   fi
   return 1
}
throttle_mark() { date +%s > "$(throttle_markfile)" 2>/dev/null; return 0; }

#  못 보낸 메일을 mailq-send.sh 가 읽는 형식으로 쌓는다 (subject: / to: / body: / 본문).
#  .tmp 로 쓴 뒤 rename -- mailq-send 가 반쪽짜리를 집지 않게.
queue_mail() {           # $1=수신자 $2=제목 $3=본문 파일  -> 쌓은 경로를 찍는다
   local who=$1 subj=$2 body=$3 base tmp
   mkdir -p "$NOTIFY_MAILQ" 2>/dev/null || return 1
   base="$NOTIFY_MAILQ/$(date +%Y%m%d%H%M%S)-$$-$RANDOM"
   tmp="$base.tmp"
   { printf 'subject: %s\n' "$(printf '%s' "$subj" | tr '\n' ' ')"; printf 'to: %s\n' "$who"; echo "body:"
     cat "$body" 2>/dev/null; } > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
   mv -f "$tmp" "$base.mail" 2>/dev/null || { rm -f "$tmp"; return 1; }
   echo "$base.mail"
}

# ---- 메일 본문 : 받는 사람이 바로 판단할 수 있게 -----------------------
build_body() {
   local f=$1
   {
      [ "$DRILL" -eq 1 ] && { echo "★ 자율 복구 드릴 중 발생 (pid $(drill_flag_get pid) · plan $(drill_flag_get plan) · $DRILL_FLAG) -- 시험으로 일으킨 사건일 수 있다. 책임자에게만 보냈다"; echo; }
      echo "사건      : $EVENT"
      [ -n "$MSG" ] && echo "내용      : $MSG"
      [ -n "$RUN" ] && echo "런        : $RUN"
      echo "시각      : $(date '+%F %T %Z')"
      echo "호스트    : $(hostname)"
      echo

      echo "== 지금 수집이 돌고 있는가 =="
      if pgrep -x rcterm >/dev/null 2>&1; then echo "rcterm    : 살아 있음"; else echo "rcterm    : 없음"; fi
      if pgrep -x rcsupervisor >/dev/null 2>&1; then echo "감시자    : 살아 있음"; else echo "감시자    : 없음"; fi
      if [ -r "$HB" ]; then
         echo "heartbeat : $(( $(date +%s) - $(stat -c %Y "$HB" 2>/dev/null || echo 0) )) 초 전"
         sed -n 's/^\(phase\|run\|subrun\|state\|daqtime\|totev\|daq[01]\)=/  &/p' "$HB" 2>/dev/null | sed 's/^  /  /'
      else
         echo "heartbeat : 파일 없음 ($HB)"
      fi
      echo

      echo "== NOTICE 보드가 USB 에 보이는가 =="
      #  셋 다 보여야 정상이다. 빠진 것이 있으면 그 보드가 문제다.
      for id in 0547:1502@FADC 0547:1501@TCB 0547:1503@SADC; do
         v=${id%@*}; n=${id#*@}
         if lsusb -d "$v" >/dev/null 2>&1; then echo "  $n ($v) : 보임"; else echo "  $n ($v) : ★ 안 보임"; fi
      done
      echo

      echo "== 최근 DAQ 로그의 USB 오류 =="
      #  LIBUSB_ERROR_IO 가 보이면 보드가 걸린 것이다 (2026-08-20 장애와 같은 모양).
      local anyerr=0
      for f2 in $(ls -1t "$DAQLOG"/FADCDAQ_*.log "$DAQLOG"/SADCDAQ_*.log 2>/dev/null | head -6); do
         local n2
         #  grep -c 는 0건일 때도 '0' 을 찍고 종료코드 1 을 낸다. '|| echo 0' 을
         #  붙이면 '0' 이 두 줄 나와 뒤의 비교가 깨진다.
         n2=$(grep -c 'LIBUSB_ERROR\|USB3Read\|ReadBCount' "$f2" 2>/dev/null)
         if [ "${n2:-0}" -gt 0 ]; then
            anyerr=1
            echo "  $(basename "$f2") : $n2 건"
            grep -m2 'LIBUSB_ERROR' "$f2" 2>/dev/null | sed 's/^/      /'
         fi
      done
      [ "$anyerr" -eq 0 ] && echo "  (없음)"
      echo

      echo "== 감시자 로그 마지막 15줄 =="
      tail -15 "$SUPLOG" 2>/dev/null | sed 's/^/  /' || echo "  (읽을 수 없음)"
      echo

      echo "== 디스크 =="
      df -h /Data_ssd /data /scratch 2>/dev/null | sed 's/^/  /'

      if [ -n "$DETAIL" ] && [ -r "$DETAIL" ]; then
         echo
         case "$EVENT" in
            rotate|resumed) echo "== 런 교체 상세 ==" ;;
            trigger_fault|trigger_fault_resolved|faultwatch_stuck) echo "== 트리거 고장 지표 (faultwatch) ==" ;;
            watchdog_stale) echo "== 감시의 감시 (낡은 성공 표식) ==" ;;
            host_rebooted|host_rebooted_hold|daq_idle) echo "== 수집 상태 (chainwatch) ==" ;;
            dq_alarm|dq_resolved|dq_intermittent|dq_digest|dqwatch_stuck|dq_runqa) echo "== 자료 품질 (dqwatch) ==" ;;
            extwatch_gs_stale|extwatch_gs_ok|extwatch_push_fail) echo "== PC 밖에서 보는 장치 (extwatch) ==" ;;
            *)              echo "== 복구 시도 기록 ==" ;;
         esac
         sed 's/^/  /' "$DETAIL"
      fi

      echo
      echo "-- 무엇을 하면 되나 --"
      case "$EVENT" in
         recovery_failed)
            echo "  자동 복구(usbreset)가 실패했다. 사람이 현장에 가야 한다."
            echo "  ★ 위 '내용' 에 '전자계 정상·트리거 0' 이 있으면 전원 재투입 상한까지 썼는데도 사건이 0 이다 --"
            echo "     PMT HV(GECO 채널 출력) · 신호 케이블 · 앞단 전원을 볼 것 (11.131 · 11.225)"
            echo "  1) tmux attach -t daq   로 화면을 본다"
            echo "  2) 수집이 멎어 있는지 확인 :  pgrep -x rcterm ; ss -ltn | grep 7809"
            echo "  3) 보드 전원을 껐다 켜거나 USB 케이블을 다시 꽂는다"
            echo "  4) 복구 절차는 저장소 CLAUDE.md 11.50 에 순서대로 있다"
            echo "  5) 알람을 끄려면 :  scripts/daq-alarm.sh --silence" ;;
         no_events)
            echo "  ★ 부팅·DRAM·USB 는 정상인데 사건(트리거)이 하나도 안 들어오는 런이 이어졌다."
            echo "  감시자가 자동 복구(usb-recover --no-events)를 부른다 -- 확인 런이 또 사건 0 이면 보드 전원 재투입까지 한다"
            echo "  (6 h 에 2 회 상한). 2026-11-08 에는 첫 전원 재투입 뒤 보드가 트리거를 못 내는 상태로 올라왔고"
            echo "  두 번째 전원 재투입이 풀었다. 결과는 recovered 또는 recovery_failed 로 따로 온다."
            echo "  전원 재투입 상한을 다 쓰고도 0 이면 : PMT HV(GECO 채널 출력) · 신호 케이블 · 앞단 전원을 볼 것 (CLAUDE.md 11.131 · 11.225)"
            echo "  상태 :  scripts/chainwatch.sh --status   ·  scripts/usb-recover.sh --diagnose" ;;
         recovered)
            echo "  자동 복구에 성공해 수집이 이어지고 있다. 가지 않아도 된다."
            echo "  다만 보드가 걸리는 일이 잦아지면 보드/케이블/USB 허브를 의심할 것." ;;
         fatal)
            echo "  감시자가 종료했다. 수집이 멎어 있다."
            echo "  scripts/daq-tmux.sh --start 로 다시 세우기 전에 원인을 먼저 볼 것." ;;
         stale)
            echo "  런이 쓰기 도중 멈춰 감시자가 개입했다. 이어서 재시작할 것이다."
            echo "  반복되면 디스크와 NFS 링크를 볼 것." ;;
         restart)
            echo "  런 하나가 실패해 새 번호로 재시작했다. 한 번이면 대개 그냥 넘어간다."
            echo "  연속으로 쌓이면 자동 USB 복구가 돌고, 그것도 실패하면 다시 알린다." ;;
         backup_audit)
            echo "  로컬과 경희대 서버를 대조한 결과다. 아래 목록을 볼 것."
            echo "  '로컬에만 있다' 가 많으면 백업이 밀린 것이다 :"
            echo "     scripts/backup-trickle.sh --from <시작> --to <끝>"
            echo "  급한 상황은 아니다. 데이터는 로컬에 그대로 있다." ;;
         chain_down)
            echo "  수집은 돌고 있으나 뒤쪽 사슬이 끊겼다. 원시 데이터는 /Data_ssd 에"
            echo "  계속 쌓이므로 급히 뛰어갈 일은 아니다. 다만 며칠 두면 SSD 가 찬다."
            echo "  1) scripts/chainwatch.sh --status     무엇이 빠졌는지 한 줄로 나온다"
            echo "  2) /scratch 가 빠졌으면 저장소 서버부터 :  mountpoint /scratch"
            echo "     ping 10.0.0.10 · ssh store · ethtool -S <10G> 의 rx_unicast"
            echo "  3) 마운트한 뒤 pane 에서 다시 띄운다 :"
            echo "     postrun  : scripts/daq-tmux.sh --print-cmd postrun 가 찍는 명령 (lag·jobs 는 config/postrun.params)"
            echo "     dataflow : scripts/dataflow.sh --params config/dataflow.params --follow" ;;
         supervisor_down)
            echo "  ★ 감시자(rcsupervisor)가 FATAL 로 끝나 수집이 멎었다. chainwatch 가 pane 에서 다시 띄웠는지는 위 '내용' 의 자동 재기동 줄."
            echo "  1) 감시자 로그 마지막 줄(위)을 본다 -- 'too many consecutive failures' 면 보드를 의심 (CLAUDE.md 11.119 · 11.224)"
            echo "  2) 고아 daq/tcb 가 있으면 :  scripts/killdaq.sh -b /home/frontend/DAQ/DAQ_cup/install/bin"
            echo "  3) 손으로 띄우려면 tmux daq 의 supervisor pane 에서 scripts/daq-tmux.sh --print-cmd supervisor 가 찍는 줄"
            echo "  4) 알람을 끄려면 :  scripts/daq-alarm.sh --silence" ;;
         disk_low|mid_disk_low)
            echo "  디스크 여유가 문턱 아래다. /Data_ssd 가 차면 DAQ 가 쓰기를 못 해 멎는다."
            echo "  1) dataflow 가 도는지 :  scripts/chainwatch.sh --status  (dataflow 줄)"
            echo "  2) 무엇이 차지하나 :  du -sh /Data_ssd/RAW/* | sort -h | tail ;  scripts/dataflow.sh --params config/dataflow.params --once --dry-run"
            echo "  3) 경희대 서버의 데이터는 절대 임의로 지우지 않는다 (CLAUDE.md 8)" ;;
         net_down)
            echo "  바깥 망(smtp.gmail.com · sheets.googleapis.com)이 끊겼다. 수집·후처리는 영향이 없다."
            echo "  메일은 /Data_ssd/LOG/MAILQ 에 쌓였다가 망이 돌아오면 나간다. 이 메일도 그렇게 나온 것이다."
            echo "  상태 :  scripts/netsync.sh --status" ;;
         net_restored)
            echo "  바깥 망이 돌아왔다. 밀린 메일과 시트 등재를 내보냈다 (위 '내용')."
            echo "  상태 :  scripts/netsync.sh --status ;  scripts/mailq-send.sh --status" ;;
         tail_finish)
            echo "  비정상으로 끝난 런의 꼬리(lag 몫 + 잘린 마지막 파일)를 tailfinish.sh 가 마감했다. 할 일은 없다."
            echo "  격리한 원시 파일이 있으면 badrun 목록에 남는다 :  /Data_ssd/LOG/badrun_list.txt"
            echo "  이제 dataflow 가 그 런을 옮기고 websummary 게이트도 넘어간다." ;;
         tail_finish_failed)
            echo "  꼬리 자동 마감이 시도 상한까지 안 됐다. 그 런은 PRD != FADC 로 /Data_ssd 에 남고 websummary 가 막힌다."
            echo "  1) 상태 :  scripts/tailfinish.sh --status   (위 '복구 시도 기록' 에 마지막 시도의 꼬리 60 줄)"
            echo "  2) 대조 :  scripts/runcheck.sh --run <런> --heartbeat /dev/null"
            echo "  3) carry 를 못 구했으면 손으로 (CLAUDE.md 11.136) · 꼬리가 merge 불가면 badrun --quarantine (11.222)"
            echo "  4) 고친 뒤 다시 :  scripts/tailfinish.sh --run <런> --foreground --force" ;;
         trigger_fault)
            echo "  ★ SADC->TCB 트리거 다중도 판단이 흔들리는 모양이다 (2026-12-05 13:43 ~ 12-06 22:16 동굴 사건, CLAUDE.md 11.246)."
            echo "  그때는 MTHRSM 6 인데 2~3 채널 일치가 받아져 계수율이 1.4 -> 30~50 Hz 로 올랐고 SADC 가 못 따라와 PRD 가 비었다."
            echo "  지표 뜻 : low = 켜진 채널 수 n < MTHRSM 인 사건율(트리거 조건상 0 이어야 함) · early = n<=5 이면서 피크가 450 ns 앞"
            echo "           (트리거가 펄스보다 늦음) · late = 뮤온(n>=8) 트리거 시각이 밀린 비율 (정상 0.8 %)"
            echo "  1) 재초기화 전에 지금 상태를 남긴다 -- TCB·SADC 레지스터(TCB 로그의 config/register 줄, MTHRSM·TSWSM·THR),"
            echo "     계수율(heartbeat daq0/daq1), scripts/faultwatch.sh --status 출력"
            echo "  2) 좁혀 가며 푼다 : usbreset 만 -> 확인 런 -> 안 풀리면 src/NOTICE_CODE_RUN.sh 만 -> 확인 런"
            echo "     (감시자를 세우기 전 touch /Data_ssd/LOG/chainwatch.hold, 끝나면 rm -- CLAUDE.md 10)"
            echo "  3) 급하면 12-06 22:16 의 재초기화 그대로 : 감시자 TERM -> NOTICE_CODE_RUN.sh -> usbreset 2~3 회"
            echo "     -> 확인 런(TCB 로그 is aligned 8 줄) -> 감시자 재기동 (CLAUDE.md 11.246 표 5)"
            echo "  4) 이 구간의 n<=5 사건은 물리 분석에서 뺀다. 뮤온 시각 컷(S_VETO_DeltaT 등)을 쓰는 분석은 표시한다"
            echo "  5) 알람을 끄려면 :  scripts/daq-alarm.sh --silence   (지표가 돌아오면 trigger_fault_resolved 가 따로 온다)" ;;
         trigger_fault_resolved)
            echo "  트리거 고장 지표가 OK 로 연속 돌아왔다. 할 일은 없다."
            echo "  알람이 아직 울리면 :  scripts/daq-alarm.sh --silence ;  표 :  scripts/faultwatch.sh --status" ;;
         faultwatch_stuck)
            echo "  트리거 고장 감시(scripts/faultwatch.sh)가 서브런을 못 읽고 있다. 수집과는 별개지만 그동안 고장을 못 본다."
            echo "  1) scripts/faultwatch.sh --status   2) /Data_ssd/LOG/faultwatch/build/extract.log (ROOT·매크로 컴파일)"
            echo "  3) SADC 원시 파일이 늦게 쓰이는지 (ls -t /Data_ssd/RAW/<런>/SADC_* | head) -- 진전이 생기면 저절로 풀린다" ;;
         watchdog_stale)
            echo "  ★ cron 으로 도는 감시 스크립트가 허용 나이 동안 회차를 제대로 마치지 못했다 (위 '감시의 감시' 표의 이름)."
            echo "  침묵은 정상이 아니다 -- 그 감시가 지켜야 할 것(메일·시트·트리거 고장·보안·웹 발행)이 그동안 안 보인다."
            echo "  올해 이렇게 멎은 일 : 메일 인증 실패 11 일 · 웹 발행 27 일 · faultwatch 9 시간 50 분 · tailfinish 한 달 (CLAUDE.md 11.212 · 11.245 · 11.247 · 11.251)"
            echo "  1) 그 스크립트의 상태 :  scripts/<이름>.sh --status   (websummary 는 tools/monitor/websummary.sh --status)"
            echo "  2) 로그 끝 :  /Data_ssd/LOG/<이름>.log  (faultwatch 는 /Data_ssd/LOG/faultwatch/faultwatch.log, 위 표의 '로그')"
            echo "  3) 잠금에 막혔나 :  fuser -v <잠금 파일>   (알람 루프가 잠금 fd 를 물려받은 12-25 사고 -- 그 pid 를 보고 판단)"
            echo "  4) cron 이 사는지 :  crontab -l | grep <이름>   (줄을 일부러 뺐으면 이 알림은 다시 오지 않는다)"
            echo "  5) postrun_lag 이면 postrun pane 이 사는지 · /scratch 마운트 :  scripts/chainwatch.sh --status"
            echo "  ※ 망 단절 · /scratch 빠짐 · 드릴 중에는 그것에 기대는 이름(표의 needs)을 판정하지 않는다 -- 이 알림은 그 밖의 정지다"
            echo "  ※ 메일 막힘(큐 최고령 · 인증 실패가 ${MAIL_STALL_MIN:-120}분 넘음 -- 인증 실패도 즉시가 아니다)은 소리 알람으로 따로 온다"
            echo "  표 전체 :  scripts/chainwatch.sh --status  (감시의 감시 표).  고치면 다음 회차에 표식이 갱신되고 로그에 '해소' 가 남는다"
            echo "  알람을 끄려면 :  scripts/daq-alarm.sh --silence" ;;
         host_rebooted)
            echo "  ★ PC 가 다시 켜졌다 (정전 · 멀티탭 쇼트 · 커널 문제 · 사람이 재부팅). 감시자는 이번 부팅 전에 끝난 것을 스스로 다시 띄우지 않는다."
            echo "  PC 만 켜졌다고 수집을 띄우지 말 것 -- 저장소 IPv4 · HV 망 · 보드 크레이트 · HV 채널이 따로 복구 대상이다 (CLAUDE.md 10)."
            echo "  1) 저장소 : ping 10.0.0.10 · findmnt /scratch   (안 되면 서버에서 10.0.0.11 로 잘못 설정된 이더넷 프로파일을 지워 달라고)"
            echo "  2) HV 망 : nmcli connection up \"프로파일 1\" ifname enp0s20f0u1u4   3) 보드 전원 : scripts/pdu-power.sh status (TCB 먼저)"
            echo "  4) src/NOTICE_CODE_RUN.sh -> src/usbreset 2 회 -> 확인 런(TCB 로그 is aligned 8 줄) -> GECO 로 HV 채널 출력 ON"
            echo "  5) scripts/daq-tmux.sh --start   (CLAUDE.md 11.225 · 11.244 의 순서)"
            echo "  재부팅이 일부러였고 수집을 세워 둘 것이면 :  touch /Data_ssd/LOG/chainwatch.hold   (60 분 뒤 daq_idle 이 따로 온다)" ;;
         host_rebooted_hold)
            echo "  멈춤 파일이 있어 계획된 작업으로 봅니다 -- PC 가 다시 켜졌다 (소리 알람 없이 책임자에게만)."
            echo "  작업이 끝나 수집을 다시 받을 때 : 저장소 -> /scratch -> HV 망 -> 보드 전원 -> NOTICE -> usbreset 2 회 -> 확인 런 -> HV 채널 -> scripts/daq-tmux.sh --start"
            echo "  그리고 rm /Data_ssd/LOG/chainwatch.hold   (지운 뒤 60 분 넘게 서 있으면 daq_idle 이 온다)" ;;
         daq_idle)
            echo "  ★ 수집이 서 있는데 멈춤 파일이 없다 -- 사람이 일부러 세운 것인지 알 수 없다 (tmux 세션이 닫혔거나 재부팅 뒤)."
            echo "  일부러 세운 것이면 :  touch /Data_ssd/LOG/chainwatch.hold   (이 알림이 멎는다. 다시 받을 때 rm)"
            echo "  아니면 :  scripts/daq-tmux.sh --start   (재부팅 뒤라면 저장소 -> /scratch -> HV 망 -> 보드 전원 -> NOTICE -> usbreset 2 회 -> 확인 런 -> HV 채널 순서부터, CLAUDE.md 11.225)"
            echo "  상태 :  scripts/chainwatch.sh --status  ('수집' · '부팅' 줄).  이어지면 6 시간마다 다시 온다" ;;
         dq_alarm)
            echo "  ★ 채널의 원시 신호(파형 모양·기준선·전하·시각·비트)가 기준과 다르다. 수집은 계속된다 -- 고칠 것은 대개 현장이다."
            echo "  1) 위 '자료 품질' 표 : 어느 채널(PMT·판)의 무엇이 기준 얼마 -> 지금 얼마, 언제부터. '볼 곳' 문장대로 본다"
            echo "  2) 하드웨어를 방금 만졌으면(HV·케이블·전원·문턱) 그 작업이 바꾼 것이다. 의도한 변화면 기준을 승인한다 :"
            echo "     scripts/dqwatch.sh --bless --run <런> --from <S> --to <E> --part <fadc|sadc|glob|cfg> --reason \"<사유>\""
            echo "  3) 알려진 문제로 당분간 접어 두려면 : scripts/dqwatch.sh --ack <열쇠> --until <날짜> --reason \"<사유>\" (메일만 멈춘다)"
            echo "  4) 이 구간은 /Data_ssd/LOG/dqwatch/dq_flags.tsv 에 남아 분석에서 가를 수 있다. 고쳐지면 dq_resolved 가 스스로 온다"
            echo "  상태 :  scripts/dqwatch.sh --status   (2026-06-14 PMT A 파형 일그러짐을 195 일 동안 몰랐던 일의 재발 방지)" ;;
         dq_resolved)
            echo "  자료 품질 지표가 기준으로 돌아와 연속 판정 창이 OK 다. 할 일은 없다. 표 :  scripts/dqwatch.sh --status" ;;
         dq_intermittent)
            echo "  짧게 나타났다 사라지는 이상이 24 시간에 여러 번이다. 굳기 전의 간헐 고장일 수 있다 (2026-06-14 PMT A 는 굳기 전 다섯 시간 사이에 두 번 -- 14:36 · 16:04 -- 나타났다 사라졌다)."
            echo "  위 표의 채널·지표를 보고, 커넥터·케이블 접촉부터. 상태 :  scripts/dqwatch.sh --status" ;;
         dq_digest)
            echo "  자료 품질 일일 요약이다. '판정 못 함' 줄은 표본이 모자라거나 기준이 없어 보지 못한 것이다 (침묵 = 정상이 아니다)."
            echo "  ★ 이 메일이 오지 않는 날은 감시가 멎은 것이다 :  scripts/dqwatch.sh --status ;  crontab -l" ;;
         dq_runqa)
            echo "  하드웨어 · 설정 개입 뒤 첫 런의 런 QA 보고다 (판정이 OK 여도 온다). 위 '개입' 줄이 무엇을 보고 개입으로 읽었는지다."
            echo "  1) '판정' 줄이 OK 이고 움직인 지표 표에 큰 배수가 없으면 할 일은 없다 -- 개입이 신호를 바꾸지 않았다"
            echo "  2) DAQ 로그 줄 : DRAM 정렬이 8 이 아니면 usbreset 2 회 + 확인 런 (CLAUDE.md 10 · 11.171), USB 오류 · pedestal 차이는 그 보드부터"
            echo "  3) 새 설정(cfgid)이 잠정 기준으로 시작했으면 본문의 승인 명령으로 기준을 승인한다 (사유를 남긴다)"
            echo "  상태 :  scripts/dqwatch.sh --status   (하드웨어를 만진 뒤에는 첫 런의 런 QA 를 보고 끝낸다, 11.262)" ;;
         extwatch_gs_stale)
            echo "  구글 쪽 감시(Apps Script)가 시트의 확인 시각(J2)을 오래 안 바꿨다 -- PC 가 꺼져도 알려 줄 장치가 멎었다."
            echo "  수집과는 별개다. 구글 쪽에서 볼 것 : script.google.com 의 그 프로젝트 -> 실행 기록(오류) · 트리거(checkHeartbeat 10 분)가 남아 있는지,"
            echo "  구글 계정 보안 -> 제3자 앱 접근에서 그 스크립트의 권한이 철회되지 않았는지. 고치려면 그 시트에서 setup() 을 다시 실행한다."
            echo "  PC 쪽 :  scripts/extwatch.sh --status   (문서 docs/EXTWATCH.md)" ;;
         extwatch_gs_ok)
            echo "  구글 쪽 감시가 다시 돈다. 할 일은 없다. 상태 :  scripts/extwatch.sh --status" ;;
         extwatch_push_fail)
            echo "  PC 가 heartbeat 한 줄을 구글 시트에 못 쓴 지 오래다 -- 곧 구글 쪽에서 '무소식' 메일이 갈 수 있다(오보가 아니라 이 실패 때문)."
            echo "  1) scripts/extwatch.sh --status  ·  /Data_ssd/LOG/extwatch/extwatch.log 의 FAIL 줄(예외 종류 · HTTP 상태)"
            echo "  2) HTTP 403 이면 서비스 계정의 그 스프레드시트 편집 권한, 404 면 extwatch_sheet_id · 탭 이름(--init), 인증 오류면 자격증명 파일"
            echo "  3) 구글 쪽에서 무소식 메일을 멈추려면 그 시트 N2(pause) 칸에 사유를 적는다" ;;
         dqwatch_stuck)
            echo "  자료 품질 감시(scripts/dqwatch.sh)가 멎었다. 수집과는 별개지만 그동안 이상을 못 본다."
            echo "  1) scripts/dqwatch.sh --status   2) /Data_ssd/LOG/dqwatch/build/extract.log (ROOT·매크로)   3) 잠금 보유 프로세스는 위 본문" ;;
         rotate)
            echo "  정상적인 런 교체다. 할 일은 없다."
            echo "  계수율이 이전 런과 크게 다르면 그때만 볼 것 (위 '런 교체 상세')." ;;
         websummary)
            echo "  런 서머리 웹 발행(tools/monitor/websummary.sh, cron 매시 27분)이 막혔다. 같은 사유로는 한 번만 알린다."
            echo "  로그 : /Data_ssd/LOG/websummary.log   상태 : tools/monitor/websummary.sh --status"
            echo "  metrics --verify 불일치면 DIFF 줄의 livetime 을 볼 것 -- DST 쪽이 짧으면 dst-build --force, legacy 쪽이 짧으면 ibd-summary --force" ;;
         backup_session)
            echo "  저장소 서버의 외장하드 백업 세션이 바뀌었다. build=NEW 면 이탈 감지·시리얼·시트 링크가 든 판이다."
            echo "  build=OLD 면 옛 파일로 띄운 것 -- 세션을 끝내고 같은 명령으로 다시 띄우면 새 판이 된다." ;;
         resumed)
            echo "  문제(실패·정지) 뒤 새 런이 warmup 을 넘겨 정상 가동에 들어갔다."
            echo "  이전 런이 왜 끝났는지는 위 '런 교체 상세' 와 감시자 로그를 볼 것."
            echo "  이전 런의 산출물 개수 대조 :  scripts/runcheck.sh --run <이전 런>" ;;
         rate_high)
            echo "  ★ 계수율이 알람 기준(30,000 Hz)을 넘었다. 물리 사건이 아니라 잡음 트리거일 가능성이 높다."
            echo "  1) 보드 전원을 내렸다 올린 뒤라면 트리거 설정이 날아간 것이다 (실측 23,527 Hz, CLAUDE.md 11.119)"
            echo "     -> 수집을 세우고 src/NOTICE_CODE_RUN.sh 로 설정을 복원한 뒤 다시 띄운다"
            echo "  2) 아니면 SADC/FADC 문턱값이 바뀌었는지 :  설정 파일의 THR 줄과 TCB 로그의 'THR :' 를 대조"
            echo "     (설정 파일 /home/frontend/ConfigFiles/DataTaking_IBD_sykim_2026.config, 이력 docs/THRESHOLD-HISTORY.md)"
            echo "  3) HV·잡음원(조명·장비) 도 본다. 지금 값은 위 heartbeat 의 daq0/daq1 줄 (ar= 가 평균 계수율)"
            echo "  4) 알람을 끄려면 :  scripts/daq-alarm.sh --silence" ;;
         rate_low)
            echo "  ★ 보드보다 검출기를 먼저 의심할 것. 2026-09-01 에 계수가 0 이었던"
            echo "     원인은 PMT HV 였고, 보드 진단에 30분을 헛되이 썼다."
            echo "  ★ FADC·SADC 가 둘 다 0 (n=0 sr=0, daqtime=0) 이고 DRAM·USB 가 멀쩡하면 트리거가 하나도 없는 것이다 --"
            echo "     먼저 PMT HV 크레이트(GECO, SY4527) 의 채널 출력 (CLAUDE.md 11.131 · 11.225)."
            echo "     HV 가 켜져 있으면 보드가 트리거를 못 내는 상태일 수 있다 -- 2026-11-08 run 4441~4445 는 첫 전원 재투입 뒤"
            echo "     그렇게 올라왔고 두 번째 전원 재투입이 풀었다 (감시자가 no_events 로 usb-recover --no-events 를 부른다)"
            echo "  1) HV 를 본다 (rundesc 기준 PMT_A 1680V · PMT_B 1642V)"
            echo "  2) 그 다음 보드 :  DAQ 로그의 LIBUSB 오류, TCB 로그의 DRAM 정렬"
            echo "     'Fail to align DRAM' 이 보이면 usbreset 을 두 번 걸어 볼 것"
            echo "  3) 지금 값은 위 heartbeat 의 daq0/daq1 줄에 있다 (ar= 가 평균 계수율)" ;;
      esac
   } > "$f" 2>/dev/null
}

# ---- 알람 ------------------------------------------------------------
case "$ACT" in
   alarm|both)
      if [ "$DRY" -eq 1 ]; then
         echo "[DRY] 알람 : $EVENT ${MSG:-}"
      else
         "$ALARM" --params "$PARAMS" --raise "$EVENT : ${MSG:-DAQ 이상}" >/dev/null 2>&1 \
            || log "WARN 알람을 켜지 못했다"
      fi ;;
esac

# ---- 메일 ------------------------------------------------------------
case "$ACT" in
   mail|both)
      if throttled; then
         log "메일 생략 (도배 방지, ${MAIL_MIN_INTERVAL}초 이내 같은 사건)"
         exit 0
      fi
      #  전문가 목록에는 책임자가 없으므로 'both' 로 보낸다 (send_mail.py 가 합친다).
      #  params 에 목록이 없으면 예전 규칙(recovery_failed·fatal 만 expert) 그대로.
      WHO=routine
      if [ "$EXPERT_EVENTS" = "recovery_failed fatal" ]; then
         case "$EVENT" in recovery_failed|fatal|no_events|trigger_fault|trigger_fault_resolved) WHO=expert ;; esac
      else
         case " $EXPERT_EVENTS " in *" $EVENT "*) WHO=both ;; esac
      fi
      BODY=$(mktemp /tmp/daq-notify-XXXXXX.txt) || exit 0
      build_body "$BODY"
      [ "$DRILL" -eq 1 ] && WHO=routine          # 드릴 중 : 전문가 목록 제외
      SUBJ="$EVENT"
      [ -n "$RUN" ] && SUBJ="$SUBJ run $RUN"
      [ -n "$MSG" ] && SUBJ="$SUBJ - $MSG"
      [ "$DRILL" -eq 1 ] && SUBJ="[DRILL] $SUBJ"
      if [ "$DRY" -eq 1 ]; then
         echo "[DRY] 메일 -> $WHO : $SUBJ"; echo "--- 본문 ---"; cat "$BODY"
      elif ops_guard_blocked "$DIR"; then
         #  ★ 운영 사본이 아니다 (2026-12-27 ops-guard). 보내지도, 운영 큐에 쌓지도 않는다 -- 쌓으면 운영 mailq-send 가 보낸다
         log "mail 안 보냄 (운영 사본 아님, 큐에도 안 쌓음) : $(ops_guard_line "$DIR")"
      elif netsync_is_down; then
         #  망이 끊긴 것을 이미 안다. 30 초 타임아웃을 기다리지 않고 곧바로 쌓는다.
         if q=$(queue_mail "$WHO" "$SUBJ" "$BODY"); then
            log "mail queued (net=down) -> $q"; throttle_mark
         else
            log "WARN 망 단절인데 큐에도 못 쌓았다 ($NOTIFY_MAILQ)"
         fi
      else
         out=$(python3 "$MAILER" --params "$PARAMS" --to "$WHO" \
                  --subject "$SUBJ" --body-file "$BODY" 2>&1)
         rc=$?
         log "mail rc=$rc $out"
         if [ $rc -eq 0 ]; then
            throttle_mark
         else
            echo "daq-notify: 메일 실패 -> $out" >&2
            #  설정을 못 읽거나(2) 필수값이 없으면(3) 몇 번을 다시 해도 안 나간다 -- 쌓지 않는다.
            #  망(5) · 인증(4) · 그 밖은 쌓는다. mailq-send 가 망 복귀 뒤 다시 보낸다.
            case "$rc" in
               2|3) : ;;
               7) log "mail 안 보냄 (send_mail rc 7 : 운영 사본 아님) -- 큐에도 쌓지 않는다" ;;
               *) if q=$(queue_mail "$WHO" "$SUBJ" "$BODY"); then
                     log "mail queued (rc=$rc) -> $q"; throttle_mark
                  else
                     log "WARN 큐에도 못 쌓았다 ($NOTIFY_MAILQ)"
                  fi ;;
            esac
         fi
      fi
      rm -f "$BODY" ;;
esac

# ---- 1 차 진단 (scripts/triage.sh, 2026-12-27) ----------------------
#  본 알림을 보내거나 큐에 넣은 '뒤에' 뒤에서 띄우고 곧바로 돌아온다 -- 본 알림을 한 순간도 늦추지 않는다.
#  triage_enable = 1 이고 사건이 triage_events 에 있을 때만. ★ 기본은 꺼짐 (pull 만으로 Claude 호출이 시작되면 안 된다).
#  자식은 이 스크립트를 부른 쪽의 fd(특히 flock 잠금)를 물려받지 않는다 -- daq-alarm.sh 의 close_inherited_fds 와 같은 방식
#  (12-25 faultwatch 가 알람 루프의 잠금 fd 상속으로 9 시간 50 분 멎었다). 상세 파일은 부른 쪽이 곧 지울 수 있어 사본을 넘긴다.
#  운영 표식(ops-guard)이 '운영 아님' 이면 띄우지 않는다 -- 우회는 DAQ_ALLOW_NONOPS=1 뿐.
#  키는 이 자리에서만 읽는다 (load_params 를 건드리지 않게). 도배 방지로 위에서 빠진 사건은 진단도 붙지 않는다.
TRIAGE=${NOTIFY_TRIAGE:-$DIR/scripts/triage.sh}
tg_param() { sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$PARAMS" 2>/dev/null | sed 's/#.*//; s/[[:space:]]*$//' | tail -1; }
TG_EN=$(tg_param triage_enable)
TG_EV=$(tg_param triage_events)
[ -n "$TG_EV" ] || TG_EV="restart stale fatal recovery_failed no_events rate_low rate_high chain_down supervisor_down trigger_fault dq_alarm dq_intermittent watchdog_stale host_rebooted daq_idle disk_low"
if [ "${TG_EN:-0}" = "1" ] && case " $TG_EV " in *" $EVENT "*) true ;; *) false ;; esac; then
   if ops_guard_blocked "$DIR"; then
      #  운영 사본이 아니면 진단도 띄우지 않는다 (진단은 Claude 비용 · 운영 상태를 쓴다, 검토 B2). 시험용 우회 DAQ_ALLOW_NONOPS=1
      if [ "$DRY" -eq 1 ]; then echo "[DRY] 1 차 진단 : 운영 사본이 아니라 띄우지 않음"
      else log "1 차 진단 안 띄움 (운영 사본 아님) : $(ops_guard_line "$DIR")"; fi
   elif [ "$DRY" -eq 1 ]; then
      echo "[DRY] 1 차 진단 : $TRIAGE --params $PARAMS --event $EVENT${RUN:+ --run $RUN}${MSG:+ --msg '$MSG'}${DETAIL:+ --detail-file <사본>}"
   elif [ -x "$TRIAGE" ]; then
      TG_DET=""
      if [ -n "$DETAIL" ] && [ -r "$DETAIL" ]; then
         TG_DET=$(mktemp "${TMPDIR:-/tmp}/daq-triage-detail-XXXXXX" 2>/dev/null) && cp "$DETAIL" "$TG_DET" 2>/dev/null || TG_DET=""
      fi
      TG_ARGS=(--params "$PARAMS" --event "$EVENT")
      [ -n "$RUN" ] && TG_ARGS+=(--run "$RUN")
      [ -n "$MSG" ] && TG_ARGS+=(--msg "$MSG")
      [ -n "$TG_DET" ] && TG_ARGS+=(--detail-file "$TG_DET" --detail-owned)
      (
         for f in /proc/$BASHPID/fd/*; do
            n=${f##*/}
            case "$n" in 0|1|2|255|*[!0-9]*) continue ;; esac
            eval "exec $n>&-" 2>/dev/null
         done
         exec setsid "$TRIAGE" "${TG_ARGS[@]}"
      ) </dev/null >/dev/null 2>&1 &
      log "1 차 진단 띄움 (pid $!) event=$EVENT run=${RUN:-?}"
   else
      log "WARN 1 차 진단 스크립트가 없다 ($TRIAGE)"
   fi
fi

exit 0
