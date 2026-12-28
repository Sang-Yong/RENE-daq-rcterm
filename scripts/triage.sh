#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  triage.sh - 알림 하나에 1 차 진단을 붙인다 (2026-12-27 사용자 결정 "7. 1차 진단으로 붙여줘").
#
#  사용 :
#     triage.sh --event E [--run R] [--msg M] [--detail-file F [--detail-owned]]
#               [--params P] [--out DIR] [--dry-run] [--no-claude] [--no-mail]
#     triage.sh --status
#
#  하는 일 (★ 진단만 한다 -- 어떤 복구 · 하드웨어 동작도 하지 않는다)
#     1 증거 묶음 evidence.txt : 읽기 전용 명령만 (heartbeat · 감시자/rcterm 로그 꼬리 · 지금 런의 TCB/FADCDAQ/SADCDAQ
#       오류 수 · dmesg · 각 감시의 --status · usb-recover 로그 · df/findmnt · 부하/메모리 · 현장 작업 기록 · 문턱 변경
#       기록 · daq-notify.log · runcatalog 최근 5 런 · 넘겨받은 상세). 절마다 크기 상한, 전체 상한, 명령마다 timeout.
#       메일 주소는 <주소> 로, 비밀(password · token · secret ...)이 든 줄은 버린다. notify.params · pdu.params ·
#       HV 계정 파일은 읽지 않는다. HV 크레이트에 접속하지 않는다.
#     2 규칙 요약 rules.txt : tools/triage/rules.tsv (사건 글롭 · 증거 정규식 · 문장)
#     3 Claude 서술 claude.txt : Claude Code CLI 를 도구 없이 (--tools "" --safe-mode), 저장소 밖 cwd(산출 폴더)에서,
#       세션 저장 없이, 비용 상한 · timeout. 실패하면 규칙 요약만으로 간다
#     4 뒤따르는 메일 mail.txt : 책임자에게만(triage_mail_to, 기본 routine). SMTP 실패면 daq-notify 와 같은 로컬 큐
#
#  막는 것 : 같은 (사건, 런/열쇠) triage_dedupe_h(6) 시간 안 재실행 없음 · 하루 triage_daily_max(12) · 한 번에 하나
#            (flock -n, 바쁘면 건너뜀) · 자율 복구 드릴 중(drill.active)이면 건너뜀
#
#  설정 (config/notify.params, 없으면 기본값)
#     triage_dir              /Data_ssd/LOG/triage        산출 폴더 · 상태 · 로그
#     triage_claude           $HOME/.local/bin/claude     ★ 절대 경로 (cron PATH 에 없다)
#     triage_claude_enable    1                           0 이면 규칙 요약만
#     triage_model            sonnet                      비우면 CLI 기본 (2026-12-27 : fable-5-2, 생각 토큰이 많아 한 번 1 달러 넘음)
#     triage_effort           low                         --effort (비우면 CLI 기본)
#     triage_timeout          300                         Claude 호출 전체 [s]
#     triage_max_budget_usd   0.50                        --max-budget-usd (★ 사후 상한 : 넘으면 CLI 가 결과를 버린다. sonnet+low 실측 0.13~0.14 달러)
#     triage_evidence_timeout 90                          증거 수집 전체 [s] (/scratch NFS 가 멎어도 잠금을 쥔 채 매달리지 않게)
#     triage_daily_max        12
#     triage_dedupe_h         6
#     triage_mail_to          routine                     routine | expert | both
#     triage_evidence_max_kb  120
#     triage_db               /Data_ssd/runcatalog.db
#     fieldlog_file           /Data_ssd/LOG/fieldlog/fieldlog.tsv
#     mail_queue · drill_flag  daq-notify 와 같은 키
#  daq-notify.sh 가 부르는 조건(triage_enable · triage_events)은 daq-notify.sh 쪽에 있다.
#
#  운영 표식 : scripts/ops-guard-lib.sh 가 '운영 사본 아님' 이라 하면 첫머리에서 아무것도 쓰지 않고 끝난다
#            (잠금 · state.tsv · Claude · 메일 전부 없음). 시험용 우회는 DAQ_ALLOW_NONOPS=1 하나뿐 (ops-guard 와 같은 변수)
#  --dry-run : 산출 폴더 · 잠금 · 상태를 만들지 않는다. 증거는 ${TMPDIR:-/tmp}/triage-dry-* 에 모았다가 끝에 지운다
#  --scrub   : 표준 입력을 증거와 같은 거르기(주소 · 비밀 줄 · 홈 경로의 계정 · 호스트 이름 · 사설 주소)로 걸러 낸다 (시험 · 점검용)
#
#  종료코드 : 언제나 0 (알림 사슬을 끌고 내려가지 않는다). 무슨 일이 있었는지는 triage.log 와 산출 폴더의 meta
# ---------------------------------------------------------------------
set -u
umask 022

DIR=$(cd "$(dirname "$0")/.." && pwd)
PARAMS=$DIR/config/notify.params
TDATA=$DIR/tools/triage
MAILER=${TRIAGE_MAILER:-$DIR/tools/notify/send_mail.py}

#  증거의 자리 (시험은 환경변수로 갈아끼운다)
HB=${TRIAGE_HB:-/Data/LOG/rcterm.hb}
SUPLOG=${TRIAGE_SUPLOG:-/Data/LOG/rcsupervisor.log}
RCLOG=${TRIAGE_RCLOG:-/Data/LOG/rcterm.log}
DAQLOG=${TRIAGE_DAQLOG:-/Data_ssd/LOG}
RAWLOG=${TRIAGE_RAWLOG:-/scratch/DAQ_LOG/RAW_log}
USBREC_DIR=${TRIAGE_USBREC_DIR:-/Data/LOG}
NOTIFY_LOG_SRC=${TRIAGE_NOTIFY_LOG:-/Data/LOG/daq-notify.log}
THRLOG=${TRIAGE_THRLOG:-/Data_ssd/LOG/threshold-changes.log}
STATUS_DIR=${TRIAGE_STATUS_DIR:-$DIR/scripts}
DMESG_CMD=${TRIAGE_DMESG_CMD:-dmesg -T}
DMESG_RECENT_CMD=${TRIAGE_DMESG_RECENT_CMD:-dmesg -T --since -6hours}   # 판정용 : 최근 6 시간만 (옛 OOM 이 버퍼에 남아 있다)
STORAGE_IP=${TRIAGE_STORAGE_IP:-10.0.0.10}
SCRATCH=${TRIAGE_SCRATCH:-/scratch}

#  설정 기본값
TRIAGE_ROOT=/Data_ssd/LOG/triage
CLAUDE_BIN=$HOME/.local/bin/claude
CLAUDE_EN=1
MODEL=sonnet
EFFORT=low
CL_TIMEOUT=300
BUDGET=0.50
EV_TIMEOUT=90
DAILY_MAX=12
DEDUPE_H=6
MAIL_TO=routine
EV_MAX_KB=120
DB=/Data_ssd/runcatalog.db
FIELDLOG=/Data_ssd/LOG/fieldlog/fieldlog.tsv
MAILQ=/Data_ssd/LOG/MAILQ

# shellcheck source=/dev/null
. "$DIR/scripts/netsync-lib.sh" 2>/dev/null || true
type drill_active >/dev/null 2>&1 || { drill_active() { return 1; }; drill_flag_param() { :; }; }
# shellcheck source=/dev/null
. "$DIR/scripts/ops-guard-lib.sh" 2>/dev/null || { ops_guard_blocked() { return 1; }; ops_guard_line() { echo "운영 표식 : (ops-guard-lib.sh 없음)"; }; }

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
         triage_dir)             TRIAGE_ROOT=$v ;;
         triage_claude)          CLAUDE_BIN=$v ;;
         triage_claude_enable)   CLAUDE_EN=$v ;;
         triage_model)           MODEL=$v ;;
         triage_effort)          EFFORT=$v ;;
         triage_timeout)         CL_TIMEOUT=$v ;;
         triage_max_budget_usd)  BUDGET=$v ;;
         triage_daily_max)       DAILY_MAX=$v ;;
         triage_dedupe_h)        DEDUPE_H=$v ;;
         triage_mail_to)         MAIL_TO=$v ;;
         triage_evidence_max_kb) EV_MAX_KB=$v ;;
         triage_evidence_timeout) EV_TIMEOUT=$v ;;
         triage_db)              DB=$v ;;
         fieldlog_file)          FIELDLOG=$v ;;
         mail_queue)             MAILQ=$v ;;
         drill_flag)             drill_flag_param "$v" ;;
         *) : ;;
      esac
   done < "$f"
}

# ---- 거르기 ---------------------------------------------------------
#  메일 주소 -> <주소>, 비밀이 든 줄은 버린다. 증거는 바깥(Claude API)으로 나가므로 홈 경로의 계정 이름 -> ~,
#  이 PC · 저장소 서버의 호스트 이름 -> <host>, 사설 주소(10.x · 192.168.x · 172.16~31.x · fe80::) -> <addr>.
#  런 번호 · 오류 문자열 · 수치는 그대로. 모든 절이 이것을 지난다
ME_USER=$(id -un 2>/dev/null)
REDACT_HOSTS="$(hostname 2>/dev/null) $(hostname -s 2>/dev/null) ${TRIAGE_REDACT_HOSTS:-nfs-server}"
SCRUB_ARGS=(-e '/[Pp][Aa][Ss][Ss][Ww]|[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]|smtp_pass|[Tt][Oo][Kk][Ee][Nn]|[Ss][Ee][Cc][Rr][Ee][Tt]|[Aa][Pp][Ii][_-]?[Kk][Ee][Yy]|[Aa]uthorization:|BEGIN [A-Z ]*PRIVATE KEY/d'
            -e 's/[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}/<주소>/g'
            -e 's#/home/[A-Za-z0-9._-]+#~#g'
            -e 's/(^|[^0-9.])(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3})([^0-9]|$)/\1<addr>\4/g'
            -e 's/(^|[^0-9.])(10\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}|192\.168\.[0-9]{1,3}\.[0-9]{1,3}|172\.(1[6-9]|2[0-9]|3[01])\.[0-9]{1,3}\.[0-9]{1,3})([^0-9]|$)/\1<addr>\4/g'
            -e 's/[Ff][Ee]80:[0-9A-Fa-f:]*(%[A-Za-z0-9_.-]+)?/<addr>/g')
for h in $REDACT_HOSTS; do
   case "$h" in ''|*[!A-Za-z0-9.-]*) continue ;; esac
   [ "${#h}" -ge 3 ] || continue
   SCRUB_ARGS+=(-e "s/(^|[^A-Za-z0-9_.-])${h//./\\.}([^A-Za-z0-9_-]|\$)/\\1<host>\\2/g")
   SCRUB_ARGS+=(-e "s/(^|[^A-Za-z0-9_.-])${h//./\\.}([^A-Za-z0-9_-]|\$)/\\1<host>\\2/g")
done
case "$ME_USER" in ''|*[!A-Za-z0-9._-]*) ;; *) [ "${#ME_USER}" -ge 3 ] && SCRUB_ARGS+=(-e "s/(^|[^A-Za-z0-9_])${ME_USER//./\\.}([^A-Za-z0-9_]|\$)/\\1<user>\\2/g") ;; esac
scrub() { LC_ALL=C sed -E "${SCRUB_ARGS[@]}"; }

# ---- 인자 ------------------------------------------------------------
EVENT=""; RUN=""; MSG=""; DETAIL=""; DETAIL_OWNED=0; OUT=""; DRY=0; NOCLAUDE=0; NOMAIL=0; STATUS=0; SCRUBONLY=0
while [ $# -gt 0 ]; do
   case "$1" in
      --event)        EVENT=$2; shift 2 ;;
      --run)          RUN=$2; shift 2 ;;
      --msg)          MSG=$2; shift 2 ;;
      --detail-file)  DETAIL=$2; shift 2 ;;
      --detail-owned) DETAIL_OWNED=1; shift ;;
      --params)       PARAMS=$2; shift 2 ;;
      --out)          OUT=$2; shift 2 ;;
      --dry-run)      DRY=1; shift ;;
      --no-claude)    NOCLAUDE=1; shift ;;
      --no-mail)      NOMAIL=1; shift ;;
      --status)       STATUS=1; shift ;;
      --scrub)        SCRUBONLY=1; shift ;;
      -h|--help)      sed -n '2,50p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *)              echo "모르는 인자 : $1" >&2; exit 0 ;;
   esac
done
if [ "$SCRUBONLY" -eq 1 ]; then scrub; exit 0; fi
load_params "$PARAMS"
#  환경변수가 params 를 이긴다 (시험용)
[ -n "${TRIAGE_DIR:-}" ] && TRIAGE_ROOT=$TRIAGE_DIR
[ -n "${TRIAGE_CLAUDE:-}" ] && CLAUDE_BIN=$TRIAGE_CLAUDE
[ -n "${TRIAGE_DB:-}" ] && DB=$TRIAGE_DB
[ -n "${FIELDLOG_FILE:-}" ] && FIELDLOG=$FIELDLOG_FILE
[ -n "${TRIAGE_MAILQ:-}" ] && MAILQ=$TRIAGE_MAILQ
STATE=$TRIAGE_ROOT/state.tsv
LOCK=$TRIAGE_ROOT/.lock
TLOG=$TRIAGE_ROOT/triage.log

cleanup_detail() { [ "$DETAIL_OWNED" -eq 1 ] && [ -n "$DETAIL" ] && rm -f "$DETAIL" 2>/dev/null; return 0; }
tlog() { [ "$DRY" -eq 1 ] && { echo "[triage] $*"; return 0; }; mkdir -p "$TRIAGE_ROOT" 2>/dev/null; printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$TLOG" 2>/dev/null; return 0; }
isint() { case "$1" in ''|*[!0-9]*) return 1 ;; esac; return 0; }

if [ "$STATUS" -eq 1 ]; then
   echo "1 차 진단 (scripts/triage.sh) -- 읽기 전용"
   echo "  산출 폴더   : $TRIAGE_ROOT"
   echo "  Claude CLI  : $CLAUDE_BIN $( [ -x "$CLAUDE_BIN" ] && echo '(있음)' || echo '★ 실행 불가')  enable=$CLAUDE_EN model=${MODEL:-CLI 기본} effort=${EFFORT:-CLI 기본} timeout=${CL_TIMEOUT}s budget=\$$BUDGET"
   echo "  상한        : 같은 열쇠 ${DEDUPE_H} 시간 · 하루 ${DAILY_MAX} 회 · 수신 $MAIL_TO · 증거 수집 ${EV_TIMEOUT}s"
   echo "  $(ops_guard_line "$DIR")"
   if [ -e "$LOCK" ]; then
      #  fuser 는 /usr/sbin 에 있어 cron PATH 에 없다 -- 없으면 /proc/*/fd 를 직접 훑는다 (이 계정 프로세스만 보인다)
      FUSER=$(command -v fuser 2>/dev/null || { [ -x /usr/sbin/fuser ] && echo /usr/sbin/fuser; })
      if [ -n "$FUSER" ]; then
         holders=$("$FUSER" "$LOCK" 2>/dev/null | tr -s ' ' '\n' | grep -E '^[0-9]+$' | tr '\n' ' ')
      else
         lk=$(readlink -f "$LOCK"); holders=""
         for fd in /proc/[0-9]*/fd/*; do [ "$(readlink "$fd" 2>/dev/null)" = "$lk" ] && { hp=${fd#/proc/}; holders="$holders ${hp%%/*}"; }; done
         holders=$(printf '%s\n' $holders | sort -u | tr '\n' ' ')
      fi
      if [ -n "$holders" ]; then
         echo "  잠금 쥔 것  :"
         for hp in $holders; do
            echo "    pid $hp · $(ps -o etimes= -p "$hp" 2>/dev/null | tr -d ' ') 초째 · $(ps -o args= -p "$hp" 2>/dev/null | cut -c1-150)"
         done
         st=$(grep -F ' 시작 event=' "$TLOG" 2>/dev/null | tail -1 | cut -c1-19)
         [ -n "$st" ] && echo "    (마지막 '시작' 기록 : $st)"
      else
         echo "  잠금 쥔 것  : 없음"
      fi
   fi
   if [ -r "$STATE" ]; then
      now=$(date +%s)
      echo "  지난 24 시간 : $(awk -F'\t' -v t=$((now-86400)) '$1>=t' "$STATE" | wc -l) 회"
   fi
   echo "  최근 산출 :"; ls -1dt "$TRIAGE_ROOT"/2*_* 2>/dev/null | head -5 | sed 's/^/    /'
   echo "  로그 끝 :"; tail -5 "$TLOG" 2>/dev/null | sed 's/^/    /'
   exit 0
fi
if [ -z "$EVENT" ]; then echo "사건이 없다 (--event)" >&2; cleanup_detail; exit 0; fi
case "$EVENT" in *[!a-z0-9_]*) echo "사건 이름이 이상하다 : $EVENT" >&2; cleanup_detail; exit 0 ;; esac

# ---- 운영 표식 (첫머리) -------------------------------------------------
#  ★ 운영 사본이 아니면 여기서 끝난다 -- 잠금 · state.tsv · triage.log · Claude(비용) · 메일 어느 것도 하지 않는다.
#    운영 params(triage_dir = 운영 자리)를 가리키는 시험 · probe 가 작업 클론에서 돌아도 운영 상한을 소모하지 않게 (검토 B2).
#    표식이 없으면 잠그지 않는다 (ops-guard 와 같은 규칙). 시험용 우회 = DAQ_ALLOW_NONOPS=1
if ops_guard_blocked "$DIR"; then
   echo "운영 사본이 아니다 -- 1 차 진단을 하지 않는다 : $(ops_guard_line "$DIR")" >&2
   cleanup_detail; exit 0
fi

# ---- 드릴 · 잠금 · 중복 · 하루 상한 ------------------------------------
if drill_active; then tlog "건너뜀 (드릴 중) event=$EVENT run=${RUN:-?}"; cleanup_detail; exit 0; fi
if [ "$DRY" -ne 1 ]; then
   #  --dry-run 은 운영 자리에 아무것도 만들지 않는다 (폴더 · 잠금 · 상태 모두)
   mkdir -p "$TRIAGE_ROOT" 2>/dev/null || { echo "산출 폴더를 못 만든다 : $TRIAGE_ROOT" >&2; cleanup_detail; exit 0; }
   exec 8> "$LOCK" 2>/dev/null || { tlog "잠금 파일을 못 연다 : $LOCK"; cleanup_detail; exit 0; }
   if ! flock -n 8; then tlog "건너뜀 (다른 진단이 도는 중) event=$EVENT run=${RUN:-?}"; cleanup_detail; exit 0; fi
fi

#  열쇠 : dqwatch 상세의 '열쇠 : X' 가 있으면 그것, 없으면 런
DQKEY=""
[ -n "$DETAIL" ] && [ -r "$DETAIL" ] && DQKEY=$(sed -n 's/^[[:space:]]*열쇠[[:space:]]*:[[:space:]]*\([^[:space:]]*\).*/\1/p' "$DETAIL" 2>/dev/null | head -1)
KEY="$EVENT|${DQKEY:-run${RUN:--}}"
NOW=$(date +%s)
if [ "$DRY" -ne 1 ] && [ -r "$STATE" ]; then
   isint "$DEDUPE_H" || DEDUPE_H=6; isint "$DAILY_MAX" || DAILY_MAX=12
   last=$(awk -F'\t' -v k="$KEY" '$2==k {t=$1} END {print t+0}' "$STATE")
   if [ $(( NOW - last )) -lt $(( DEDUPE_H * 3600 )) ]; then
      tlog "건너뜀 (같은 열쇠 ${DEDUPE_H} 시간 안) key=$KEY"; cleanup_detail; exit 0
   fi
   nday=$(awk -F'\t' -v t=$((NOW-86400)) '$1>=t' "$STATE" | wc -l)
   if [ "$nday" -ge "$DAILY_MAX" ]; then
      tlog "건너뜀 (하루 상한 $DAILY_MAX) key=$KEY"; cleanup_detail; exit 0
   fi
fi
[ "$DRY" -ne 1 ] && printf '%s\t%s\n' "$NOW" "$KEY" >> "$STATE"

DRY_TMP=""
# ---- 산출 폴더 ------------------------------------------------------
if [ -z "$OUT" ]; then
   if [ "$DRY" -eq 1 ]; then OUT=$(mktemp -d "${TMPDIR:-/tmp}/triage-dry-XXXXXX") && DRY_TMP=$OUT
   else OUT=$TRIAGE_ROOT/$(date +%Y%m%d-%H%M%S)_$EVENT; [ -e "$OUT" ] && OUT="${OUT}_$$"; fi
fi
mkdir -p "$OUT" 2>/dev/null || { tlog "산출 폴더를 못 만든다 : $OUT"; cleanup_detail; exit 0; }
if [ -n "$DETAIL" ] && [ -r "$DETAIL" ]; then cp "$DETAIL" "$OUT/detail.in" 2>/dev/null; fi
cleanup_detail
EV=$OUT/evidence.txt
tlog "시작 event=$EVENT run=${RUN:-?} key=$KEY out=$OUT"
T0=$(date +%s)

#  절 하나 : 제목, 바이트 상한, 명령 (timeout 아래). 출력은 거르고 자른다
section() {
   local title=$1 cap=$2; shift 2
   {
      echo "== $title =="
      timeout -k 2 15 bash -c "$*" 2>&1 | scrub | head -c "$cap"
      echo
   } >> "$EV"
}
q() { printf '%q' "$1"; }

# ---- 사실 (규칙이 맞출 FACT 줄) ---------------------------------------
HBRUN=$(sed -n 's/^run=//p' "$HB" 2>/dev/null | head -1)
[ -z "$RUN" ] && RUN=$HBRUN
R6=""; isint "${RUN:-x}" && R6=$(printf '%06d' "$((10#$RUN))")
daqlog() {   # $1 = TCB|FADCDAQ|SADCDAQ  -> 지금 런의 로그 경로 (없으면 빈 줄)
   local f
   [ -n "$R6" ] || return 0
   #  옛 폴더(RAW_log.old*) 목록은 앞의 두 자리에 없을 때만 연다 -- /scratch 가 매달려도 지금 런은 /Data_ssd 에서 찾게
   for f in "$DAQLOG/${1}_$R6.log" "$RAWLOG/${1}_$R6.log"; do
      [ -r "$f" ] && { echo "$f"; return 0; }
   done
   for f in $(ls -1d "$RAWLOG".old* 2>/dev/null | sort -r | sed "s|\$|/${1}_$R6.log|"); do
      [ -r "$f" ] && { echo "$f"; return 0; }
   done
   return 0
}
cnt() { local n; n=$(grep -cE "$1" "$2" 2>/dev/null); echo "${n:-0}"; }
USBPAT='LIBUSB_ERROR|TIMEOUT|OVERFLOW'
facts_early() {
   #  /scratch 에 닿지 않는 사실 -- 증거 머리와 함께 먼저 쓴다 (저장소가 매달려도 scratch_mounted · storage_ping 이 남게)
   local now hbage fa sa al fl ut uf us tt ysec dm
   now=$(date +%s)
   echo "FACT event=$EVENT"
   echo "FACT run=${RUN:--}"
   if [ -r "$HB" ]; then
      hbage=$(( now - $(stat -c %Y "$HB" 2>/dev/null || echo 0) ))
      echo "FACT hb_age_s=$hbage"
      echo "FACT hb_phase=$(sed -n 's/^phase=//p' "$HB" | head -1)"
      fa=$(sed -n 's/^daq0=.* ar=\([0-9.eE+-]*\).*/\1/p' "$HB" | head -1)
      sa=$(sed -n 's/^daq1=.* ar=\([0-9.eE+-]*\).*/\1/p' "$HB" | head -1)
      echo "FACT fadc_ar=${fa:--}"; echo "FACT sadc_ar=${sa:--}"
      if [ -n "$fa$sa" ] && awk -v a="${fa:-0}" -v b="${sa:-0}" 'BEGIN{exit !(a+0<0.01 && b+0<0.01)}'; then echo "FACT rate_zero=yes"; else echo "FACT rate_zero=no"; fi
      ysec=$(sed -n 's/^daqtime=//p' "$HB" | head -1)
      if [ -n "$ysec" ] && awk -v d="$ysec" 'BEGIN{exit !(d+0<1800)}'; then echo "FACT run_young=yes"; else echo "FACT run_young=no"; fi
   else
      echo "FACT hb_age_s=-"; echo "FACT rate_zero=unknown"; echo "FACT run_young=unknown"
   fi
   for b in 0547:1502@fadc 0547:1501@tcb 0547:1503@sadc; do
      if timeout 5 lsusb -d "${b%@*}" >/dev/null 2>&1; then echo "FACT lsusb_${b#*@}=yes"; else echo "FACT lsusb_${b#*@}=no"; fi
   done
   dm=$(timeout 10 $DMESG_RECENT_CMD 2>/dev/null | tail -2000)
   #  전역 OOM 만 친다. 'Memory cgroup out of memory' 는 상한을 건 묶음 안에서 그 프로세스만 죽은 것 (수집 무관, 11.260)
   printf '%s\n' "$dm" | grep -iE 'Out of memory|oom-kill' | grep -qviE 'Memory cgroup|CONSTRAINT_MEMCG' && echo "FACT oom_in_dmesg=yes" || echo "FACT oom_in_dmesg=no"
   printf '%s\n' "$dm" | grep -qiE 'Memory cgroup out of memory' && echo "FACT oom_memcg_recent=yes" || echo "FACT oom_memcg_recent=no"
   printf '%s\n' "$dm" | grep -qiE 'usb .*disconnect' && echo "FACT usb_disconnect_in_dmesg=yes" || echo "FACT usb_disconnect_in_dmesg=no"
   if timeout 5 mountpoint -q "$SCRATCH" 2>/dev/null; then echo "FACT scratch_mounted=yes"; else echo "FACT scratch_mounted=no"; fi
   if timeout 4 ping -c1 -W2 "$STORAGE_IP" >/dev/null 2>&1; then echo "FACT storage_ping=yes"; else echo "FACT storage_ping=no"; fi
   #  전원 재투입이 최근 24 시간 안에 있었나 : usb-recover 로그의 전원 단계 또는 현장 작업 기록의 power
   local pr=no f
   for f in $(find "$USBREC_DIR" -maxdepth 1 -name 'usb-recover-*.log' -mmin -1440 2>/dev/null); do
      grep -qiE 'pdu|power' "$f" 2>/dev/null && pr=yes
   done
   if [ -r "$FIELDLOG" ] && awk -F'\t' -v t=$((now-86400)) '$1 !~ /^#/ && $1>=t && $4=="power"' "$FIELDLOG" 2>/dev/null | grep -q .; then pr=yes; fi
   echo "FACT power_recent=$pr"
   if [ -r "$FIELDLOG" ] && awk -F'\t' -v t=$((now-86400)) '$1 !~ /^#/ && $1>=t' "$FIELDLOG" 2>/dev/null | grep -q .; then echo "FACT fieldlog_recent=yes"; else echo "FACT fieldlog_recent=no"; fi
   if [ -r "$OUT/detail.in" ]; then
      local m ch
      m=$(grep -oE '\[[a-z]_[a-z0-9_]+\]' "$OUT/detail.in" | head -1 | tr -d '[]')
      [ -z "$m" ] && m=$(sed -n 's/^[[:space:]]*열쇠[[:space:]]*:[[:space:]]*[A-Z]:[^:]*:\([a-z0-9_]*\).*/\1/p' "$OUT/detail.in" | head -1)
      echo "FACT dq_metric=${m:--}"
      ch=$(grep -oE '(SADC|FADC) ch[0-9]+ \([^)]*\)' "$OUT/detail.in" | head -1)
      echo "FACT dq_channel=${ch:--}"
   fi
}
facts_daq() {
   #  DAQ 로그에 기대는 사실 (옛 로그는 /scratch 에 있을 수 있다 -- 머리 · 앞 사실 뒤에 쓴다)
   local ut uf us tt al fl
   if [ -n "$TCBL" ]; then
      al=$(cnt 'is aligned' "$TCBL"); fl=$(cnt 'Fail to align' "$TCBL"); tt=$(cnt 'USB3TCB(Write|Read).*TIMEOUT' "$TCBL")
      echo "FACT tcb_aligned=$al"; echo "FACT tcb_fail_align=$fl"
      if [ "$al" -ge 8 ] && [ "$fl" -eq 0 ]; then echo "FACT dram_ok=yes"; echo "FACT dram_fail=no"
      elif [ "$al" -gt 0 ] || [ "$fl" -gt 0 ]; then echo "FACT dram_ok=no"; echo "FACT dram_fail=yes"
      else echo "FACT dram_ok=unknown"; echo "FACT dram_fail=unknown"; fi
      [ "$tt" -ge 3 ] && echo "FACT tcb_timeout=yes" || echo "FACT tcb_timeout=no"
   else
      echo "FACT dram_ok=unknown"; echo "FACT dram_fail=unknown"; echo "FACT tcb_timeout=unknown"
   fi
   ut=0; uf=0; us=0
   [ -n "$TCBL" ] && ut=$(cnt "$USBPAT" "$TCBL"); [ -n "$FADL" ] && uf=$(cnt "$USBPAT" "$FADL"); [ -n "$SADL" ] && us=$(cnt "$USBPAT" "$SADL")
   echo "FACT usb_err_tcb=$ut"; echo "FACT usb_err_fadc=$uf"; echo "FACT usb_err_sadc=$us"
   [ $((ut+uf+us)) -gt 0 ] && echo "FACT usb_err_any=yes" || echo "FACT usb_err_any=no"
   [ "$uf" -gt 0 ] && echo "FACT usb_err_fadc_any=yes" || echo "FACT usb_err_fadc_any=no"
}

# ---- 증거 묶음 ------------------------------------------------------
#  ★ 이 함수 전체가 triage_evidence_timeout(90 s) 아래에서 돈다 (아래 timeout bash -c). /scratch 를 보는 ls · grep · [ -r ]
#    가 NFS hard 무응답에 매달려도 잠금을 쥔 채 영원히 서 있지 않는다 (검토 B3)
collect_evidence() {
{
   echo "# 1 차 진단 증거 묶음 (scripts/triage.sh, 읽기 전용으로 모음)"
   echo "사건 : $EVENT   런 : ${RUN:--}   시각 : $(date '+%F %T %Z')"
   [ -n "$MSG" ] && echo "알림 내용 : $MSG" | scrub
   echo
   echo "== 사실 (규칙 판정용) =="
   facts_early | scrub
} > "$EV"
TCBL=$(daqlog TCB); FADL=$(daqlog FADCDAQ); SADL=$(daqlog SADCDAQ)
{ facts_daq | scrub; echo; } >> "$EV"
if [ -r "$OUT/detail.in" ]; then
   section "알림에 붙은 상세" 12000 "cat $(q "$OUT/detail.in")"
fi
section "heartbeat ($HB)" 2000 "cat $(q "$HB")"
section "감시자 로그 끝 40 줄" 6000 "tail -40 $(q "$SUPLOG")"
section "rcterm 로그 끝 30 줄" 4000 "tail -c 200000 $(q "$RCLOG") | tail -30"
for k in TCB FADCDAQ SADCDAQ; do
   f=$(daqlog "$k")
   if [ -n "$f" ]; then
      section "$k 로그 $(basename "$f") : 오류 수와 끝 30 줄" 6000 \
         "f=$(q "$f"); for p in LIBUSB TIMEOUT OVERFLOW 'Fail to align' 'is aligned'; do printf '%-14s %s\n' \"\$p\" \"\$(grep -c \"\$p\" \"\$f\")\"; done; echo '--- 끝 30 줄 ---'; tail -30 \"\$f\""
   else
      echo "== $k 로그 == (런 ${RUN:--} 의 로그를 $DAQLOG · $RAWLOG 에서 못 찾음)" >> "$EV"; echo >> "$EV"
   fi
done
section "dmesg 전체 버퍼에서 usb · oom · EXT4 · nfs 끝 40 줄 (오래된 줄 포함 -- 시각을 볼 것, 판정은 최근 6 시간만)" 6000 "$DMESG_CMD | grep -iE 'usb|oom|out of memory|ext4|nfs' | tail -40"
for s in chainwatch dqwatch faultwatch mailq-send; do
   if [ -x "$STATUS_DIR/$s.sh" ]; then
      section "$s.sh --status" 6000 "$(q "$STATUS_DIR/$s.sh") --status"
   fi
done
section "최근 usb-recover 로그 끝 25 줄" 4000 "f=\$(ls -1t $(q "$USBREC_DIR")/usb-recover-*.log 2>/dev/null | head -1); [ -n \"\$f\" ] && { echo \"\$f\"; tail -25 \"\$f\"; } || echo '(없음)'"
section "디스크와 /scratch" 2000 "df -h /Data_ssd /data $(q "$SCRATCH") 2>&1; echo; findmnt $(q "$SCRATCH") || echo '/scratch : 마운트 아님'"
section "부하와 메모리 (프로세스는 소유(self = 이 계정 · root · other) · RSS · 이름만)" 3000 "uptime; free -m; echo; ps -eo uid=,rss=,comm= --sort=-rss | head -12 | awk -v me=\$(id -u) '{o=(\$1==me?\"self\":(\$1==0?\"root\":\"other\")); printf \"%-6s %10s %s\\n\", o, \$2, \$3}'"
if [ -r "$FIELDLOG" ]; then
   section "현장 작업 기록 마지막 20 줄 ($FIELDLOG)" 4000 "grep -v '^#' $(q "$FIELDLOG") | tail -20"
else
   echo "== 현장 작업 기록 == 없음 ($FIELDLOG)" >> "$EV"; echo >> "$EV"
fi
section "문턱 변경 기록 마지막 5 줄" 3000 "tail -5 $(q "$THRLOG") | cut -c1-400"
section "daq-notify.log 마지막 30 줄" 5000 "tail -30 $(q "$NOTIFY_LOG_SRC")"
if [ -r "$DB" ] && command -v sqlite3 >/dev/null 2>&1; then
   section "runcatalog 최근 5 런 (run | stime | etime | onlbit | nfadc | tfadc | 설정 | runlog)" 4000 \
      "sqlite3 -readonly -separator ' | ' $(q "$DB") \"SELECT runnum, stime, etime, onlbit, nfadc, tfadc, replace(config, rtrim(config, replace(config,'/','')), ''), substr(ifnull(runlog,''),1,200) FROM runcatalog ORDER BY runnum DESC LIMIT 5;\""
else
   echo "== runcatalog == 읽을 수 없음 ($DB)" >> "$EV"; echo >> "$EV"
fi
}
isint "$EV_TIMEOUT" || EV_TIMEOUT=90; [ "$EV_TIMEOUT" -ge 5 ] || EV_TIMEOUT=5
CENV=$OUT/.collect.env
{ declare -p EVENT RUN R6 MSG OUT EV HB SUPLOG RCLOG DAQLOG RAWLOG USBREC_DIR NOTIFY_LOG_SRC THRLOG STATUS_DIR DMESG_CMD \
             DMESG_RECENT_CMD STORAGE_IP SCRATCH FIELDLOG DB USBPAT SCRUB_ARGS
  declare -f scrub section q isint daqlog cnt facts_early facts_daq collect_evidence; } > "$CENV" 2>/dev/null
#  환경 파일은 export 하지 않는다 (상태 스크립트에 이 이름들이 새지 않게). 잠금 fd 8 도 넘기지 않는다
timeout -k 5 "$EV_TIMEOUT" bash -c '. "$1" && collect_evidence' _ "$CENV" </dev/null >/dev/null 2>&1 8>&-
EV_RC=$?
rm -f "$CENV"
EV_TIMED_OUT=no
if [ "$EV_RC" -eq 124 ] || [ "$EV_RC" -eq 137 ]; then
   EV_TIMED_OUT=yes
   printf '\n== 증거 수집 시간 초과 (%s s) -- 여기까지 모은 것만 싣는다 ==\nFACT evidence_timeout=yes\n' "$EV_TIMEOUT" >> "$EV"
   tlog "증거 수집 시간 초과 (${EV_TIMEOUT}s) -- 모은 것까지로 진행"
fi
[ -e "$EV" ] || : > "$EV"
#  전체 상한
isint "$EV_MAX_KB" || EV_MAX_KB=120
MAXB=$(( EV_MAX_KB * 1024 ))
if [ "$(stat -c %s "$EV")" -gt "$MAXB" ]; then
   head -c $(( MAXB - 200 )) "$EV" > "$EV.cut" && printf '\n\n(증거가 상한 %s kB 를 넘어 여기서 잘랐다)\n' "$EV_MAX_KB" >> "$EV.cut" && mv -f "$EV.cut" "$EV"
fi
EVB=$(stat -c %s "$EV")

# ---- 규칙 요약 ------------------------------------------------------
RULES=$OUT/rules.txt
#  규칙은 FACT 줄에만 맞춘다 (로그 본문에 'FACT …' 꼴 문자열이 있어도 판정이 흔들리지 않게)
FACTS=$OUT/facts.txt
grep '^FACT ' "$EV" > "$FACTS" 2>/dev/null
{
   echo "규칙 기반 요약 (tools/triage/rules.tsv, 위에 있을수록 유력)"
   n=0
   while IFS=$'\t' read -r glob conds text; do
      case "$glob" in ''|'#'*) continue ;; esac
      hit=0
      IFS='|' read -ra gs <<< "$glob"
      for g in "${gs[@]}"; do
         # shellcheck disable=SC2053
         [[ $EVENT == $g ]] && { hit=1; break; }
      done
      [ "$hit" -eq 1 ] || continue
      if [ "$conds" != "-" ]; then
         rest=$conds
         while [ -n "$rest" ]; do
            c=${rest%% && *}; [ "$c" = "$rest" ] && rest="" || rest=${rest#* && }
            if [ "${c:0:1}" = "!" ]; then grep -qE -- "${c:1}" "$FACTS" && { hit=0; break; }
            else grep -qE -- "$c" "$FACTS" || { hit=0; break; }; fi
         done
      fi
      [ "$hit" -eq 1 ] || continue
      n=$((n+1)); echo "$n. $text"
   done < "$TDATA/rules.tsv"
   [ "$n" -eq 0 ] && echo "(맞는 규칙 없음 -- 저장소 .claude/skills/daq-incident-playbook/SKILL.md 의 분기표를 볼 것)"
   echo
   echo "판정에 쓴 사실 :"
   sed 's/^FACT /  /' "$FACTS"
} > "$RULES"
NRULES=$(grep -cE '^[0-9]+\. ' "$RULES")

# ---- Claude 서술 ----------------------------------------------------
CL=$OUT/claude.txt; CLJ=$OUT/claude.json; CL_RC=-; CL_WHY=""; COST=-; TIN=-; TOUT=-; TCC=-; TCR=-; CDUR=-
if [ "$NOCLAUDE" -eq 1 ] || [ "$CLAUDE_EN" != "1" ]; then
   CL_WHY="Claude 호출을 끔 (--no-claude 또는 triage_claude_enable=0)"
elif [ "$DRY" -eq 1 ]; then
   CL_WHY="--dry-run : Claude 를 부르지 않음"
   echo "[DRY] Claude : $CLAUDE_BIN -p --safe-mode --tools '' ... (cwd $OUT, timeout ${CL_TIMEOUT}s, budget \$$BUDGET, model ${MODEL:-CLI 기본}, effort ${EFFORT:-CLI 기본})"
elif [ ! -x "$CLAUDE_BIN" ]; then
   CL_WHY="Claude CLI 가 없다 ($CLAUDE_BIN)"
else
   {
      echo "# (1) 처방 발췌"; cat "$TDATA/playbook.md"; echo
      echo "# (2) 규칙 기반 요약"; cat "$RULES"; echo
      echo "# (3) 증거 묶음"; cat "$EV"
   } | scrub > "$OUT/prompt.in"
   margs=(); [ -n "$MODEL" ] && margs=(--model "$MODEL"); [ -n "$EFFORT" ] && margs+=(--effort "$EFFORT")
   isint "$CL_TIMEOUT" || CL_TIMEOUT=300
   #  ★ --safe-mode : 사용자 설정의 CLAUDE.md · 스킬 · 플러그인 · 훅 · MCP 를 끈다. 없으면 저장소 밖 cwd 에서도
   #    약 34 만 토큰이 실려 한 번에 약 5 달러가 든다 (2026-12-27 실측). --bare 는 API 키 전용이라 이 PC(구독 로그인)에서 안 된다
   #  ★ 부모가 Claude 세션이면 그 세션의 환경변수(CLAUDECODE 등)를 넘기지 않는다
   ( cd "$OUT" && env -u CLAUDECODE -u CLAUDE_CODE_ENTRYPOINT -u CLAUDE_CODE_SESSION_ID -u CLAUDE_CODE_CHILD_SESSION \
        -u CLAUDE_CODE_MESSAGING_SOCKET -u CLAUDE_CODE_MESSAGING_TOKEN -u CLAUDE_CODE_CHILD_NOTES_DIR -u CLAUDE_CODE_EXECPATH \
        -u CLAUDE_CODE_SESSION_ATTENDED -u CLAUDE_PID -u CLAUDE_EFFORT -u AI_AGENT \
        timeout -k 10 "$CL_TIMEOUT" "$CLAUDE_BIN" -p --safe-mode --tools "" --strict-mcp-config --disable-slash-commands \
        --no-session-persistence --output-format json --max-budget-usd "$BUDGET" "${margs[@]}" \
        --system-prompt "$(cat "$TDATA/prompt.md")" < "$OUT/prompt.in" > "$CLJ" 2> "$OUT/claude.err" 8>&- )
   CL_RC=$?
   if [ "$CL_RC" -eq 124 ] || [ "$CL_RC" -eq 137 ]; then CL_WHY="시간 초과 (${CL_TIMEOUT}s)"
   elif [ ! -s "$CLJ" ]; then CL_WHY="빈 출력 (rc $CL_RC) $(head -c 200 "$OUT/claude.err" 2>/dev/null | tr '\n' ' ')"
   else
      python3 - "$CLJ" "$CL" "$OUT/claude.meta" <<'PY' 2>/dev/null
import json, sys
src, out, meta = sys.argv[1:4]
try:
    d = json.load(open(src))
except Exception as e:
    open(meta, "w").write("parse=fail\nwhy=%s\n" % str(e)[:200]); sys.exit(0)
res = d.get("result") or ""
u = d.get("usage") or {}
mu = d.get("modelUsage") or {}
def tok(key_u, key_m):
    # 결과가 버려진 경우(예산 초과) usage 는 0 이고 modelUsage 에만 실제 값이 남는다
    v = u.get(key_u) or 0
    w = sum((x or {}).get(key_m) or 0 for x in mu.values())
    return max(v, w)
m = {"is_error": d.get("is_error"), "subtype": d.get("subtype"),
     "cost_usd": d.get("total_cost_usd"), "duration_ms": d.get("duration_ms"),
     "input_tokens": tok("input_tokens", "inputTokens"), "output_tokens": tok("output_tokens", "outputTokens"),
     "cache_creation_tokens": tok("cache_creation_input_tokens", "cacheCreationInputTokens"),
     "cache_read_tokens": tok("cache_read_input_tokens", "cacheReadInputTokens"),
     "thinking_tokens": sum((x or {}).get("thinkingTokens") or 0 for x in mu.values()),
     "model": ",".join(mu.keys())}
with open(meta, "w") as f:
    for k, v in m.items():
        f.write("%s=%s\n" % (k, v))
if not d.get("is_error") and res.strip():
    res = res.replace("\r\n", "\n").replace("\r", "\n")
    open(out, "w").write(res.strip() + "\n")
else:
    why = res or "; ".join(map(str, d.get("errors") or [])) or str(d.get("subtype") or "")
    open(meta, "a").write("why=%s\n" % " ".join(str(why).split())[:200])
PY
      COST=$(sed -n 's/^cost_usd=//p' "$OUT/claude.meta" 2>/dev/null); TIN=$(sed -n 's/^input_tokens=//p' "$OUT/claude.meta" 2>/dev/null)
      TOUT=$(sed -n 's/^output_tokens=//p' "$OUT/claude.meta" 2>/dev/null); TCC=$(sed -n 's/^cache_creation_tokens=//p' "$OUT/claude.meta" 2>/dev/null)
      TCR=$(sed -n 's/^cache_read_tokens=//p' "$OUT/claude.meta" 2>/dev/null); CDUR=$(sed -n 's/^duration_ms=//p' "$OUT/claude.meta" 2>/dev/null)
      if [ ! -s "$CL" ]; then
         CL_WHY="Claude 오류 (rc $CL_RC) : $(sed -n 's/^why=//p' "$OUT/claude.meta" 2>/dev/null | head -1)"
         [ -z "$(sed -n 's/^why=//p' "$OUT/claude.meta" 2>/dev/null)" ] && CL_WHY="Claude 출력을 읽지 못함 (rc $CL_RC)"
      fi
   fi
   rm -f "$OUT/prompt.in"
fi
[ -s "$CL" ] || { [ -n "$CL_WHY" ] && printf '(Claude 서술 없음 : %s)\n' "$CL_WHY" > "$CL"; }

# ---- 뒤따르는 메일 --------------------------------------------------
HAVE_CL=0; [ -s "$CL" ] && ! grep -q '^(Claude 서술 없음' "$CL" && HAVE_CL=1
CONCL=""
if [ "$HAVE_CL" -eq 1 ]; then
   CONCL=$(sed -n 's/^[[:space:]]*한 줄 결론[[:space:]]*:[[:space:]]*//p' "$CL" | head -1)
fi
[ -z "$CONCL" ] && CONCL=$(sed -n 's/^1\. //p' "$RULES" | head -1 | sed 's/ -- .*//')
[ -z "$CONCL" ] && CONCL="맞는 규칙 없음 -- 증거 폴더를 볼 것"
#  ★ 제목은 문자 단위로 자르고 제어 문자(CR 포함)를 모두 지운다 -- 로캘에 기대지 않는다 (검토 B1 : cron 의 C 로캘에서
#    cut -c 가 바이트로 잘라 한글이 깨진 제목 -> send_mail 실패 -> 큐 -> failed/ -> 메일 정체 소리 알람으로 갈 수 있었다)
clean_line() {   # $1 = 최대 글자 수. 표준 입력 -> 한 줄
   python3 -c '
import sys, unicodedata
n = int(sys.argv[1])
s = sys.stdin.buffer.read().decode("utf-8", "replace")
s = "".join(" " if unicodedata.category(c) in ("Cc", "Cf", "Zl", "Zp", "Cs") else c for c in s)
s = " ".join(s.split())
if len(s) > n:
    s = s[:n - 1].rstrip() + "…"
sys.stdout.buffer.write(s.encode("utf-8"))' "$1" 2>/dev/null || LC_ALL=C tr -cd '\040-\176' | LC_ALL=C cut -c1-"$1"
}
CONCL=$(printf '%s' "$CONCL" | clean_line 60)
SUBJ="1 차 진단 : $EVENT"
[ -n "${RUN:-}" ] && SUBJ="$SUBJ run $RUN"
SUBJ=$(printf '%s — %s' "$SUBJ" "$CONCL" | clean_line 110)
MAILF=$OUT/mail.txt
{
   echo "자동 작성입니다. 사람 확인 전에는 참고로만 쓰십시오. 이 메일은 앞서 나간 '$EVENT' 알림의 뒤를 잇는 1 차 진단입니다."
   echo "어떤 복구나 하드웨어 동작도 하지 않았습니다."
   echo
   if [ "$HAVE_CL" -eq 1 ]; then
      echo "== 진단 (Claude, 증거 묶음만 읽고 씀) =="; cat "$CL"
   else
      echo "== 진단 == Claude 서술이 없어 규칙 요약만 싣습니다 ($CL_WHY)"
   fi
   echo
   echo "== 규칙 기반 요약 =="; cat "$RULES"
   echo
   echo "증거 폴더 : $OUT  (evidence.txt · rules.txt · claude.txt · meta)"
   echo "증거 크기 : $EVB 바이트"
   [ "$COST" != "-" ] && [ -n "$COST" ] && echo "Claude 비용 : \$$COST · 입력 토큰 ${TIN} (+캐시 생성 ${TCC} · 읽기 ${TCR}) · 출력 ${TOUT} · ${CDUR} ms"
} > "$MAILF"

MAIL_RC=-
if [ "$NOMAIL" -eq 1 ]; then
   MAIL_RC=skip
elif [ "$DRY" -eq 1 ]; then
   MAIL_RC=dry; echo "[DRY] 메일 -> $MAIL_TO : $SUBJ"
elif ops_guard_blocked "$DIR"; then
   MAIL_RC=guard; tlog "mail 안 보냄 (운영 사본 아님) : $(ops_guard_line "$DIR")"
else
   mo=$(timeout 90 python3 "$MAILER" --params "$PARAMS" --to "$MAIL_TO" --subject "$SUBJ" --body-file "$MAILF" 2>&1 8>&-)
   MAIL_RC=$?
   tlog "mail rc=$MAIL_RC $(printf '%s' "$mo" | scrub | tr '\n' ' ' | cut -c1-300)"
   case "$MAIL_RC" in
      0|2|3|7) : ;;
      *) if mkdir -p "$MAILQ" 2>/dev/null; then
            base="$MAILQ/$(date +%Y%m%d%H%M%S)-$$-$RANDOM"
            { printf 'subject: %s\n' "$SUBJ"; printf 'to: %s\n' "$MAIL_TO"; echo "body:"; cat "$MAILF"; } > "$base.tmp" 2>/dev/null \
               && command mv -f "$base.tmp" "$base.mail" && tlog "mail queued (rc=$MAIL_RC) -> $base.mail"
         fi ;;
   esac
fi

T1=$(date +%s)
{
   echo "event=$EVENT"; echo "run=${RUN:--}"; echo "key=$KEY"; echo "start=$T0"; echo "end=$T1"
   echo "evidence_bytes=$EVB"; echo "evidence_timeout=$EV_TIMED_OUT"; echo "rules=$NRULES"; echo "claude_rc=$CL_RC"; echo "claude_why=$CL_WHY"
   echo "cost_usd=$COST"; echo "input_tokens=$TIN"; echo "cache_creation_tokens=$TCC"; echo "cache_read_tokens=$TCR"
   echo "output_tokens=$TOUT"; echo "thinking_tokens=$(sed -n 's/^thinking_tokens=//p' "$OUT/claude.meta" 2>/dev/null)"; echo "claude_ms=$CDUR"; echo "mail_rc=$MAIL_RC"; echo "subject=$SUBJ"
} > "$OUT/meta"
tlog "끝 event=$EVENT run=${RUN:-?} 규칙 $NRULES 개 · Claude ${CL_WHY:-ok}(rc $CL_RC, \$$COST) · mail $MAIL_RC · $((T1-T0)) s · $OUT"
if [ "$DRY" -eq 1 ]; then
   echo "[DRY] 증거 $EVB 바이트 · 수집 시간 초과 $EV_TIMED_OUT"; cat "$RULES"
   if [ -n "$DRY_TMP" ]; then rm -rf "$DRY_TMP"; echo "[DRY] 임시 산출을 지웠다 ($DRY_TMP)"; else echo "[DRY] 산출 : $OUT"; fi
fi
exit 0
