#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  dqwatch.sh - 자료 품질 감시 (PRD 의 채널별 원시 관측량을 기준과 견준다). 읽기 전용.
#
#  왜 : 2026-06-14 부터 PMT A(FADC ch0) 파형이 일그러졌는데 195 일 동안 분석에서야 알았다. 그 밖의 사건
#       (지연 채널 · 입력 뒤바뀜 · 접촉 잡음 · 신호 감소 · 트리거 고장)도 전부 사람이 우연히 찾았다.
#       설계 docs/superpowers/specs/2026-12-27-dqwatch-design.md · 운용 docs/DQWATCH.md
#
#  사용
#     dqwatch.sh                      cron 회차 (*/5). heartbeat 의 런에서 PRD 가 닫힌 묶음만 증분으로 판정한다
#     dqwatch.sh --status             읽기 전용. 판정 범위(coverage) · 알림 중 · 판정 못 함 · 기준 상태
#     dqwatch.sh --dry-run            회차를 계산만 한다. 상태 · 표 · 알림 무접촉 (임시 사본에서 돈다)
#     dqwatch.sh --no-notify          회차는 그대로, 알림만 로그로 대신한다
#     dqwatch.sh --digest             일일 요약 (dq_digest, cron 09:07 -- */5 회차와 겹치지 않게. 잠금은 최대 10 분 기다린다)
#     dqwatch.sh --bless --run R --from S --to E --part fadc|sadc|glob|cfg|all|ped --reason "…" [--confirmed]
#                                     기준 승인 (bless.log 에 남는다). --confirmed 면 기준 상태를 confirmed(확정)로
#                                     ped = 그 런 TCB 로그의 런 시작 pedestal 만 (지문 없이 된다). ★ glob · all 도 pedestal 을 같이 다시 승인한다
#     dqwatch.sh --ack <열쇠> --until YYYY-MM-DD --reason "…"     알려진 문제를 접어 둔다 (메일만 멈춘다)
#     dqwatch.sh --unack <열쇠>
#     dqwatch.sh --replay --run R [--from S] [--to E] --out DIR [--group N]
#                                     손 실행 되돌려 보기. DIR 이 작업 폴더가 된다 (운영 상태 · 알림 무접촉)
#     dqwatch.sh --seed --run R [--from S --to E] [--group N]
#                                     기준 승인(bless) 전에 지난 런의 지문만 운영 작업 폴더에 뽑는다
#                                     (판정 · 사건 · 상태 무변경, 이미 있는 묶음은 건너뜀, 지금 판정 중인 런은 거부)
#     dqwatch.sh --daqscan --from R1 --to R2
#                                     읽기 전용 : 런 범위의 TCB 로그에서 DRAM 정렬 · USB 오류 · 런 시작 pedestal 표
#     dqwatch.sh --install-cron       운영 디렉터리에서만. '*/5' 회차 + '7 9 * * *' 요약
#
#  ★ 죽지 않는다. 종료코드는 언제나 0. 알림을 부를 때는 잠금 fd 9 를 닫는다 (12-24 faultwatch 사고).
#  ★ PRD · DB · 설정 사본은 읽기만 한다. ROOT 는 nice 15 · ionice · 주소공간 상한(ulimit -v) 안에서 돈다.
#  ★ 회차를 정상으로 마치면 ${WATCHDOG_DIR:-/Data_ssd/LOG/watchdog}/dqwatch.ok 를 남긴다 (감시의 감시 :
#    scripts/watchdog-lib.sh 가 있으면 wd_stamp dqwatch, 없으면 touch). 판정기가 실패한 회차는 남기지 않는다.
#  ★ 확인 런(run >= 900000, usb-recover 등)은 런 전환으로 보지 않는다.
# ---------------------------------------------------------------------
set -u
ORIGARGS=("$@")
DIR=$(cd "$(dirname "$0")/.." && pwd)
PARAMS=${DQWATCH_PARAMS:-$DIR/config/notify.params}
HB=${DQWATCH_HB:-/Data/LOG/rcterm.hb}
NOTIFY=${DQWATCH_NOTIFY:-$DIR/scripts/daq-notify.sh}
DB=${DQWATCH_DB:-/Data_ssd/runcatalog.db}
MACRO=$DIR/tools/dqwatch/DqExtract.C
WFMEAN=$DIR/tools/dqwatch/DqWfMean.C
JUDGE=$DIR/tools/dqwatch/dqjudge.py
METRICS=${DQWATCH_METRICS:-$DIR/tools/dqwatch/metrics.tsv}
ROOTENV=${DQWATCH_ROOTENV:-/usr/local/bin/thisroot.sh}
EXTRACT=${DQWATCH_EXTRACT:-}           # 시험용 : ROOT 대신 추출기 줄을 찍는 명령 (인자는 추출기와 같다)
NOW_OVERRIDE=${DQWATCH_NOW:-}
WATCHDOG_DIR=${WATCHDOG_DIR:-/Data_ssd/LOG/watchdog}
OPS_DIR=${DQWATCH_OPS_DIR:-/home/frontend/DAQ/RENE-daq-rcterm}

DQDIR=/Data_ssd/LOG/dqwatch
LAG=2; MAXGROUPS=60; NMAXF=20000; RATE_GROUP_HZ=200; GROUP_LOW=10; PRD_AGE=180; GAP_SKIP=30
NOPROG_MAX=6; LOCK_STUCK_MIN=30; VMEM_KB=6000000; FDIST_CUT=0.45; WF_CHUNKS=50
CONFIG_DIRS="/Data_ssd/CONFIG:/data/CONFIG:/scratch/CONFIG"
RAW_ROOTS="/Data_ssd/RAW:/data/RAW:/scratch/RAW"
TCBLOG_DIRS="/Data_ssd/LOG:/scratch/DAQ_LOG/RAW_log"
DEF_PIDS="38,27,9,24,15,30,4,5,2,18,1,3,12,33,7,10,19,8,29,28,11,26,23,25,13,21,17,16,6,20"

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
         dqwatch_dir)            DQDIR=$v ;;
         dqwatch_lag_subruns)    LAG=$v ;;
         dqwatch_max_groups)     MAXGROUPS=$v ;;
         dqwatch_nmax_fadc)      NMAXF=$v ;;
         dqwatch_rate_group_hz)  RATE_GROUP_HZ=$v ;;
         dqwatch_group_low)      GROUP_LOW=$v ;;
         dqwatch_prd_age_s)      PRD_AGE=$v ;;
         dqwatch_noprog_max)     NOPROG_MAX=$v ;;
         dqwatch_lock_stuck_min) LOCK_STUCK_MIN=$v ;;
         dqwatch_vmem_kb)        VMEM_KB=$v ;;
         dqwatch_fdist_cut)      FDIST_CUT=$v ;;
         dqwatch_wf_chunks)      WF_CHUNKS=$v ;;
         dqwatch_config_dirs)    CONFIG_DIRS=$v ;;
         dqwatch_raw_roots)      RAW_ROOTS=$v ;;
         *) : ;;
      esac
   done < "$f"
}
load_params "$PARAMS"
[ -n "${DQWATCH_WORK:-}" ] && DQDIR=$DQWATCH_WORK
[ -n "${DQWATCH_CONFIG_DIRS:-}" ] && CONFIG_DIRS=$DQWATCH_CONFIG_DIRS
[ -n "${DQWATCH_RAW_ROOTS:-}" ] && RAW_ROOTS=$DQWATCH_RAW_ROOTS
[ -n "${DQWATCH_TCBLOG_DIRS:-}" ] && TCBLOG_DIRS=$DQWATCH_TCBLOG_DIRS
[ -n "${DQWATCH_FDIST_CUT:-}" ] && FDIST_CUT=$DQWATCH_FDIST_CUT
printf '%s' "$FDIST_CUT" | grep -qE '^0?\.[0-9]+$' || FDIST_CUT=0.45
[ -n "${DQWATCH_WF_CHUNKS:-}" ] && WF_CHUNKS=$DQWATCH_WF_CHUNKS
printf "%s" "$WF_CHUNKS" | grep -qE "^[1-9][0-9]*$" || WF_CHUNKS=50

need() {
   if [ $# -lt 2 ] || [ -z "$2" ] || [ "${2#--}" != "$2" ]; then echo "옵션 $1 에 값이 필요하다" >&2; exit 0; fi
}
MODE=cron; DRY=0; NONOTIFY=0; INSTALL=0; FORCE_DIR=0; A_CONFIRMED=0
A_RUN=""; A_FROM=""; A_TO=""; A_OUT=""; A_GROUP=""; A_PART=""; A_REASON=""; A_KEY=""; A_UNTIL=""
while [ $# -gt 0 ]; do
   case "$1" in
      --status)    MODE=status; shift ;;
      --dry-run)   DRY=1; shift ;;
      --no-notify) NONOTIFY=1; shift ;;
      --digest)    MODE=digest; shift ;;
      --bless)     MODE=bless; shift ;;
      --ack)       need "$@"; MODE=ack; A_KEY=$2; shift 2 ;;
      --unack)     need "$@"; MODE=unack; A_KEY=$2; shift 2 ;;
      --until)     need "$@"; A_UNTIL=$2; shift 2 ;;
      --reason)    need "$@"; A_REASON=$2; shift 2 ;;
      --part)      need "$@"; A_PART=$2; shift 2 ;;
      --confirmed) A_CONFIRMED=1; shift ;;
      --replay)    MODE=replay; shift ;;
      --seed)      MODE=seed; shift ;;
      --daqscan)   MODE=daqscan; shift ;;
      --run)       need "$@"; A_RUN=$2; shift 2 ;;
      --from)      need "$@"; A_FROM=$2; shift 2 ;;
      --to)        need "$@"; A_TO=$2; shift 2 ;;
      --out)       need "$@"; A_OUT=$2; shift 2 ;;
      --group)     need "$@"; A_GROUP=$2; shift 2 ;;
      --install-cron) INSTALL=1; shift ;;
      --force-dir) FORCE_DIR=1; shift ;;
      -h|--help)   sed -n '2,29p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *)           echo "모르는 옵션 : $1" >&2; exit 0 ;;
   esac
done

if [ "$INSTALL" -eq 1 ]; then
   if [ "$DIR" != "$OPS_DIR" ] && [ "$FORCE_DIR" -ne 1 ]; then
      echo "거부 : 이 판은 $DIR 이다. cron 은 운영 디렉터리($OPS_DIR)에서 등록한다 (다른 곳에 일부러 걸려면 --force-dir)" >&2
      exit 0
   fi
   cur=$(crontab -l 2>/dev/null)
   printf '%s\n' "$cur" | grep -v '^[[:space:]]*#' | grep -q 'scripts/dqwatch\.sh' && { echo "이미 등록돼 있다"; exit 0; }
   printf '%s\n' "$cur" > "$HOME/crontab.bak-$(date +%Y%m%d%H%M%S)" 2>/dev/null
   { [ -n "$cur" ] && printf '%s\n' "$cur"
     printf '# 자료 품질 감시 (dqwatch). 상태 : scripts/dqwatch.sh --status\n'
     printf '*/5 * * * * %s/scripts/dqwatch.sh >/dev/null 2>&1\n' "$DIR"
     printf '7 9 * * * %s/scripts/dqwatch.sh --digest >/dev/null 2>&1\n' "$DIR"; } | crontab - && echo "등록했다 (*/5 + 09:07 요약, $DIR)"
   exit 0
fi

now() { if [ -n "$NOW_OVERRIDE" ]; then echo "$NOW_OVERRIDE"; else date +%s; fi; }
WORK=$DQDIR
LOG=$WORK/dqwatch.log
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG" 2>/dev/null; }
st_get() { [ -r "$WORK/state" ] && sed -n "s/^$1=//p" "$WORK/state" 2>/dev/null | head -1; }
st_set() {
   local k=$1 v=$2 tmp="$WORK/state.tmp.$$"
   { [ -r "$WORK/state" ] && grep -v "^$k=" "$WORK/state"; printf '%s=%s\n' "$k" "$v"; } > "$tmp" 2>/dev/null && mv -f "$tmp" "$WORK/state" 2>/dev/null
   rm -f "$tmp" 2>/dev/null; return 0
}
hb_get() { sed -n "s/^$1=//p" "$HB" 2>/dev/null | head -1; }
is_int() { printf '%s' "${1:-}" | grep -qE '^-?[0-9]+$'; }
judge() { python3 "$JUDGE" "$@" --work "$WORK" --params "$PARAMS" --metrics "$METRICS"; }
close_extra_fds() {
   local f n
   for f in /proc/$BASHPID/fd/*; do
      n=${f##*/}
      case "$n" in 0|1|2|255|*[!0-9]*) continue ;; esac
      eval "exec $n>&-" 2>/dev/null
   done
   return 0
}
lock_holders() {
   local lk=$1 p f
   [ -e "$lk" ] || return 0
   for p in /proc/[0-9]*; do
      [ "${p#/proc/}" = "$$" ] && continue
      for f in "$p"/fd/*; do
         [ "$(readlink "$f" 2>/dev/null)" = "$lk" ] || continue
         ps -o pid=,lstart=,args= -p "${p#/proc/}" 2>/dev/null
         break
      done
   done
   return 0
}

# ---- 런 정보 (faultwatch 와 같은 방식) -----------------------------------
#  /scratch 는 hard NFS 다. 마운트가 끊겼으면 stat 이 D 상태로 멎으므로 mountpoint 로 먼저 본다
#  hard NFS 가 멎으면 mountpoint 자체가 stat 에서 멎는다 -- 5 초 안에 답이 없으면 마운트 아님으로 본다
dir_ok() { case "$1" in /scratch|/scratch/*) timeout 5 mountpoint -q /scratch 2>/dev/null ;; *) return 0 ;; esac; }
find_file() { local d IFS=:; for d in $1; do dir_ok "$d" || continue; [ -r "$d/$2" ] && { echo "$d/$2"; return 0; }; done; return 1; }
run_config() { find_file "$CONFIG_DIRS" "$(printf '%06d' "$1").config"; }
run_mthrsm() {
   local f m
   if f=$(run_config "$1"); then
      m=$(sed 's/#.*//' "$f" | awk '$1=="MTHRSM" {print $2; exit}')
      is_int "$m" && { echo "$m"; return 0; }
   fi
   if f=$(find_file "$TCBLOG_DIRS" "TCB_$(printf '%06d' "$1").log"); then
      m=$(grep -m1 -oE 'MTHRSM\([0-9]+\)' "$f" | tr -dc '0-9')
      is_int "$m" && { echo "$m"; return 0; }
   fi
   echo 0
}
run_pids() {
   local f p
   if f=$(run_config "$1"); then
      p=$(sed 's/#.*//' "$f" | awk '$1=="SADCT" {s=1; next} s && $1=="PID" {for(i=2;i<=NF;i++) printf "%s%s", (i>2?",":""), $i; print ""; exit}')
      [ "$(printf '%s' "$p" | tr ',' '\n' | grep -c .)" -ge 2 ] && { echo "$p"; return 0; }
   fi
   echo "$DEF_PIDS"
}
run_cfgid() {   # 설정 사본(주석 · 빈 줄 · 공백 차이 뺀 것)의 해시 앞 8 자. 없으면 빈칸
   local f
   f=$(run_config "$1") || { echo ""; return 0; }
   sed 's/#.*//' "$f" | awk 'NF {$1=$1; print}' | sha1sum | cut -c1-8
}
run_prddir() {
   local r6 d IFS=:
   r6=$(printf '%06d' "$1")
   for d in $RAW_ROOTS; do dir_ok "$d" || continue; [ -d "$d/$r6/PRD" ] && { echo "$d/$r6/PRD"; return 0; }; done
   return 1
}
run_start() {
   local s t d
   if command -v sqlite3 >/dev/null 2>&1 && [ -r "$DB" ]; then
      s=$(sqlite3 "$DB" "select stime from runcatalog where runnum=$1" 2>/dev/null)
      [ -n "$s" ] && t=$(date -d "$s" +%s 2>/dev/null) && { echo "$t"; return 0; }
   fi
   if [ "$(hb_get run)" = "$1" ]; then
      t=$(hb_get time); d=$(hb_get daqtime)
      is_int "$t" && [ -n "$d" ] && { awk -v a="$t" -v b="$d" 'BEGIN{printf "%d\n", a-b}'; return 0; }
   fi
   echo 0
}
run_rate() {    # 평균 계수율 [Hz] : heartbeat (수집 중) -> DB nfadc/tfadc -> 0
   local r
   if [ "$(hb_get run)" = "$1" ]; then
      r=$(hb_get daq0 | sed -n 's/.* ar=\([0-9.]*\).*/\1/p'); [ -n "$r" ] && { echo "$r"; return 0; }
   fi
   if command -v sqlite3 >/dev/null 2>&1 && [ -r "$DB" ]; then
      r=$(sqlite3 "$DB" "select case when tfadc>0 then 1.0*nfadc/tfadc else 0 end from runcatalog where runnum=$1" 2>/dev/null)
      [ -n "$r" ] && { echo "$r"; return 0; }
   fi
   echo 0
}
write_runinfo() {   # $1=run $2=그룹 크기(빈칸이면 계수율로)  -> runinfo/<run>.env
   local run=$1 g=$2 rate
   mkdir -p "$WORK/runinfo" 2>/dev/null
   if [ -z "$g" ]; then
      rate=$(run_rate "$run")
      if awk -v r="$rate" -v t="$RATE_GROUP_HZ" 'BEGIN{exit !(r+0 >= t+0)}'; then g=1; else g=$GROUP_LOW; fi
   fi
   { echo "run=$run"; echo "start=$(run_start "$run")"; echo "cfgid=$(run_cfgid "$run")"; echo "mthrsm=$(run_mthrsm "$run")"
     echo "pids=$(run_pids "$run")"; echo "group=$g"; echo "prddir=$(run_prddir "$run" || true)"; echo "config=$(run_config "$run" || true)"; } \
     > "$WORK/runinfo/$run.env.tmp.$$" && mv -f "$WORK/runinfo/$run.env.tmp.$$" "$WORK/runinfo/$run.env"
}
ri_get() { sed -n "s/^$2=//p" "$WORK/runinfo/$1.env" 2>/dev/null | head -1; }

# ---- 추출 ---------------------------------------------------------------
root_env() {
   set +u
   if [ -z "${ROOTSYS:-}" ] && [ -f "$ROOTENV" ]; then . "$ROOTENV" >/dev/null 2>&1; fi
   set -u
}
extract() {     # run first last prddir group mthrsm  -> 추출기 줄
   local run=$1 f=$2 t=$3 pd=$4 g=$5 m=$6 wfd="$WORK/wf/$1" ref=""
   [ -r "$WORK/ref/wf.root" ] && ref="$WORK/ref/wf.root"
   mkdir -p "$WORK/build" "$wfd" 2>/dev/null || return 0
   if [ -n "$EXTRACT" ]; then $EXTRACT "$run" "$f" "$t" "$pd" "$g" "$m" "$wfd" "$ref" "$NMAXF" "$FDIST_CUT" "$WF_CHUNKS" 2> "$WORK/build/extract.log"; return 0; fi
   cmp -s "$MACRO" "$WORK/build/DqExtract.C" || cp -f "$MACRO" "$WORK/build/DqExtract.C" 2>/dev/null
   ( root_env; cd "$WORK/build" || exit 0
     ulimit -v "$VMEM_KB" 2>/dev/null
     nice -n 15 ionice -c2 -n7 root -l -b -q \
        "DqExtract.C+($run,$f,$t,\"$pd\",$g,$m,\"$wfd\",\"$ref\",$NMAXF,$FDIST_CUT,$WF_CHUNKS)" 2> "$WORK/build/extract.log" ) \
     | grep -E '^(B|F|S|G|E|MISSING|ZOMBIE|NOTREE)[[:space:]]'
   return 0
}
store_fp() {    # stdin = 추출기 줄 -> fp/<run>.tsv 에 끝 표식(E)이 있는 묶음의 B/F/S/G 만 붙인다
               # 출력 : "받은묶음 읽은묶음 마지막서브런"  (읽은묶음 = nfiles > 0, 마지막서브런 = 마지막 E 의 a1, 없으면 -1)
               # $2 = 1 이면 fp 에 이미 있는 묶음은 건너뛴다 (--seed)
   local run=$1 skipex=${2:-0} tmp="$WORK/build/fp.tmp.$$" out="$WORK/build/fp.add.$$" res
   mkdir -p "$WORK/fp" "$WORK/build" 2>/dev/null
   cat > "$tmp" 2>/dev/null
   res=$(awk -F'\t' -v OUT="$out" -v EX="$WORK/fp/$run.tsv" -v SKIPEX="$skipex" '
      BEGIN { if (SKIPEX == 1) while ((getline l < EX) > 0) { split(l, c, "\t"); if (c[1] == "B") have[c[3]] = 1 } }
      $1 ~ /^[BFSG]$/ { buf[$3] = buf[$3] $0 "\n"; if ($1 == "B") nf[$3] = $6; next }
      $1 == "E" {
         g = $3; last = $5
         if (g in buf && !(g in have)) { printf "%s", buf[g] > OUT; nb++; if (nf[g] + 0 > 0) nr++ }
         delete buf[g]; next }
      END { printf "%d %d %d\n", nb + 0, nr + 0, (last == "" ? -1 : last) }' "$tmp")
   [ -s "$out" ] && cat "$out" >> "$WORK/fp/$run.tsv" 2>/dev/null
   grep -E '^(MISSING|ZOMBIE|NOTREE)[[:space:]]' "$tmp" | head -5 | while read -r k sb; do log "run $run sub $sb : $k"; done
   n=$(grep -cE '^B[[:space:]]' "$tmp" 2>/dev/null); m=${res%% *}
   [ "${n:-0}" -gt "${m:-0}" ] && log "★ run $run : 끝 표식 없는 묶음 $(( n - m )) 개를 버렸다 (추출기 출력이 잘렸다) -- 다음 회차에 다시 읽는다"
   rm -f "$tmp" "$out"
   echo "${res:-0 0 -1}"
}
notify_events() {   # $1 = 사건 파일 (사건 \t 런 \t 내용 \t 상세). 못 보낸 것은 events.pending 에 남겨 다음 회차에 다시
   local ev run msg det rc src="$1" pend="$WORK/events.pending" all="$WORK/events.all.$$"
   { [ "$DRY" -ne 1 ] && [ -s "$pend" ] && cat "$pend"; [ -s "$src" ] && cat "$src"; } > "$all" 2>/dev/null
   [ "$DRY" -ne 1 ] && rm -f "$pend"
   [ -s "$all" ] || { rm -f "$all"; return 0; }
   while IFS=$'\t' read -r ev run msg det; do
      [ -n "$ev" ] || continue
      if [ "$DRY" -eq 1 ]; then echo "[DRY] 알림 $ev run $run : $msg"
      elif [ "$NONOTIFY" -eq 1 ]; then log "알림 생략(--no-notify) $ev run $run : $msg"
      elif [ -x "$NOTIFY" ]; then
         if [ "$run" = "-" ]; then "$NOTIFY" "$ev" --msg "$msg" --detail-file "$det" >/dev/null 2>&1 9>&-
         else "$NOTIFY" "$ev" --run "$run" --msg "$msg" --detail-file "$det" >/dev/null 2>&1 9>&-; fi
         rc=$?
         if [ "$rc" -eq 0 ]; then log "알림 $ev run $run : $msg (rc=0)"
         else
            log "★ 알림 실패 $ev run $run (rc=$rc) -- 다음 회차에 다시 : $msg"
            printf '%s\t%s\t%s\t%s\n' "$ev" "$run" "$msg" "$det" >> "$pend"
         fi
      else
         log "★ 알림 스크립트가 없다 ($NOTIFY) -- 다음 회차에 다시 : $ev run $run"
         printf '%s\t%s\t%s\t%s\n' "$ev" "$run" "$msg" "$det" >> "$pend"
      fi
   done < "$all"
   rm -f "$all"
   return 0
}

# ---- 되돌려 보기 (손 실행) ------------------------------------------------
if [ "$MODE" = replay ]; then
   is_int "$A_RUN" || { echo "--run 이 필요하다"; exit 0; }
   [ -n "$A_OUT" ] || { echo "--out 이 필요하다 (작업 폴더, 운영 폴더 금지)"; exit 0; }
   [ "$(readlink -f "$A_OUT" 2>/dev/null)" = "$(readlink -f /Data_ssd/LOG/dqwatch 2>/dev/null)" ] && { echo "거부 : 운영 작업 폴더에는 되돌려 보기를 쓰지 않는다"; exit 0; }
   WORK=$A_OUT; LOG=$WORK/dqwatch.log; NONOTIFY=1
   mkdir -p "$WORK" || exit 0
   [ -r "$WORK/runinfo/$A_RUN.env" ] && [ -z "$A_GROUP" ] || write_runinfo "$A_RUN" "$A_GROUP"
   PD=$(ri_get "$A_RUN" prddir); G=$(ri_get "$A_RUN" group); MT=$(ri_get "$A_RUN" mthrsm)
   [ -d "${PD:-/nonexistent}" ] || { echo "PRD 폴더를 못 찾았다 (run $A_RUN)"; exit 0; }
   r6=$(printf '%06d' "$A_RUN")
   FROM=${A_FROM:-0}
   LASTF=$(ls "$PD" 2>/dev/null | sed -n "s/^PRD_$r6\.\([0-9]*\)\.root$/\1/p" | sort -n | tail -1 | sed 's/^0*//')
   is_int "$LASTF" || LASTF=0
   TO=${A_TO:-$LASTF}
   is_int "$TO" || TO=0
   [ "$TO" -gt "$LASTF" ] && TO=$LASTF
   # 묶음 경계에 맞춘다
   FROM=$(( FROM / G * G ))
   echo "# replay run $A_RUN sub $FROM..$TO 묶음 $G MTHRSM $MT cfgid $(ri_get "$A_RUN" cfgid) -> $WORK"
   CH=$(( G * 60 )); [ "$CH" -lt 60 ] && CH=60
   s=$FROM
   while [ "$s" -le "$TO" ]; do
      e=$(( s + CH - 1 )); [ "$e" -gt "$TO" ] && e=$TO
      res=$(extract "$A_RUN" "$s" "$e" "$PD" "$G" "$MT" | store_fp "$A_RUN"); nb=${res%% *}
      judge judge --run "$A_RUN" --events "$WORK/events.tsv" | grep -E '^EVENT' | sed 's/^/   /'
      echo "#   sub $s..$e 묶음 $nb"
      s=$(( e + 1 ))
   done
   exit 0
fi

# ---- 상태 보기 -----------------------------------------------------------
if [ "$MODE" = daqscan ]; then
   is_int "${A_FROM:-x}" && is_int "${A_TO:-x}" || { echo "--daqscan 은 --from R1 --to R2 가 필요하다"; exit 0; }
   python3 "$JUDGE" daqscan --from "$A_FROM" --to "$A_TO"
   exit 0
fi
if [ "$MODE" = status ]; then
   echo "dqwatch 상태  $(date '+%F %T')   ($DQDIR)"
   if [ ! -r "$WORK/state" ]; then echo "  상태 파일 없음 -- 아직 한 번도 안 돌았다 (crontab -l 로 cron 확인)"; fi
   c=$(st_get checked); [ -n "$c" ] && echo "  마지막 회차 $(date -d @"$c" '+%F %T') · $(st_get note)"
   echo "  런 $(st_get run) · 마지막 서브런 $(st_get last_sub) · 묶음 크기 $(ri_get "$(st_get run)" group) · PRD $(ri_get "$(st_get run)" prddir)"
   hs=$(hb_get subrun); ls_=$(st_get last_sub)
   if [ "$(hb_get phase)" = running ] && [ "$(hb_get run)" = "$(st_get run)" ] && is_int "$hs" && is_int "$ls_" && [ $(( hs - ls_ )) -ge 40 ]; then
      echo "  ★ 판정한 서브런이 heartbeat 보다 $(( hs - ls_ )) 개 뒤처졌다 -- $WORK/dqwatch.log · build/extract.log"
   fi
   [ -n "$c" ] && [ "$(hb_get phase)" = running ] && [ $(( $(date +%s) - c )) -gt 1800 ] && echo "  ★ 30 분 넘게 회차가 없다 -- cron 이 사는지 (crontab -l), 잠금 보유 : $(lock_holders "$WORK/.lock" | head -2)"
   [ "$(st_get stuck_sent)" = 1 ] && echo "  ★ dqwatch_stuck 를 보냈다 (진전이 없어 감시가 멎어 있다)"
   [ -d "$WORK" ] && judge status 2>&1 | tail -n +2
   exit 0
fi

# ---- 잠금이 필요한 명령 · cron 회차 -----------------------------------
if [ "$DRY" -eq 1 ]; then
   #  판정에 필요한 작은 것만 임시 폴더로 (회전 없는 fp · wf · evidence 전체는 복사하지 않는다)
   SRC=$WORK
   WORK=$(mktemp -d "${TMPDIR:-/tmp}/dqwatch-dry.XXXXXX") || exit 0
   trap 'rm -rf "$WORK"' EXIT
   if [ -d "$SRC" ]; then
      for f in state state.json state.json.bak acks.tsv counts.tsv; do [ -e "$SRC/$f" ] && cp -p "$SRC/$f" "$WORK/" 2>/dev/null; done
      for d in ref runinfo; do [ -d "$SRC/$d" ] && cp -rp "$SRC/$d" "$WORK/" 2>/dev/null; done
      mkdir -p "$WORK/fp"
      for r in "$(sed -n 's/^run=//p' "$SRC/state" 2>/dev/null | head -1)" "$(hb_get run)"; do
         is_int "$r" && [ -e "$SRC/fp/$r.tsv" ] && cp -p "$SRC/fp/$r.tsv" "$WORK/fp/" 2>/dev/null
      done
   fi
   LOG=/dev/stdout
else
   mkdir -p "$WORK" 2>/dev/null || exit 0
fi
exec 9> "$WORK/.lock" 2>/dev/null || exit 0
#  cron 회차는 기다리지 않는다. 사람이 친 명령과 요약은 기다린다 (요약이 안 오는 날 = 감시가 멎은 날이므로)
case "$MODE" in cron) LKW="-n" ;; *) LKW="-w ${DQWATCH_LOCK_WAIT:-600}" ;; esac
if ! flock $LKW 9 2>/dev/null; then
   exec 9>&-; close_extra_fds
   log "이전 회차가 아직 돈다. 건너뛴다 ($MODE)"
   C=$(st_get checked); NOW=$(now)
   if [ "$MODE" = cron ] && is_int "$C" && is_int "$LOCK_STUCK_MIN" && [ $(( NOW - C )) -gt $(( LOCK_STUCK_MIN * 60 )) ] && [ "$DRY" -ne 1 ]; then
      MK="$WORK/lock_stuck_sent"
      if ( set -C; printf 'sent=%s\n' "$(date '+%F %T')" > "$MK" ) 2>/dev/null; then
         H=$(lock_holders "$WORK/.lock")
         STUCKMSG="dqwatch 회차가 잠금에 막혀 $(( (NOW - C) / 60 )) 분째 못 돈다 -- 자료 품질 감시가 멎어 있다"
         det="$WORK/detail.lock.$$"
         { echo "$STUCKMSG"; echo; echo "잠금 파일 : $WORK/.lock"; echo "보유 프로세스 :"; printf '%s\n' "${H:-  (찾지 못했다)}"
           echo; echo "로그 끝 :"; tail -10 "$LOG" 2>/dev/null; } > "$det" 2>/dev/null
         if [ "$NONOTIFY" -eq 1 ]; then log "알림 생략(--no-notify) dqwatch_stuck : $STUCKMSG"
         elif [ -x "$NOTIFY" ]; then "$NOTIFY" dqwatch_stuck --msg "$STUCKMSG" --detail-file "$det" >/dev/null 2>&1; log "알림 dqwatch_stuck (잠금, rc=$?)"; fi
         rm -f "$det"
      fi
   fi
   exit 0
fi

case "$MODE" in
   bless)
      is_int "$A_RUN" && is_int "${A_FROM:-x}" && is_int "${A_TO:-x}" && [ -n "$A_PART" ] && [ -n "$A_REASON" ] \
         || { echo "--bless 는 --run R --from S --to E --part fadc|sadc|glob|cfg|all|ped --reason \"…\" 가 필요하다"; exit 0; }
      [ -r "$WORK/runinfo/$A_RUN.env" ] || write_runinfo "$A_RUN" ""
      if [ "$A_CONFIRMED" -eq 1 ]; then judge bless --run "$A_RUN" --from "$A_FROM" --to "$A_TO" --part "$A_PART" --reason "$A_REASON" --status confirmed
      else judge bless --run "$A_RUN" --from "$A_FROM" --to "$A_TO" --part "$A_PART" --reason "$A_REASON"; fi
      if [ "$A_PART" = fadc ] || [ "$A_PART" = all ]; then
         G=$(ri_get "$A_RUN" group); is_int "$G" || G=1
         lst="$WORK/build/wflist.$$"; mkdir -p "$WORK/build" "$WORK/ref"
         for f in "$WORK/wf/$A_RUN"/g*.root; do
            [ -r "$f" ] || continue
            g=$(basename "$f" .root); g=$((10#${g#g}))
            [ $(( g * G )) -ge "$A_FROM" ] && [ $(( (g + 1) * G - 1 )) -le "$A_TO" ] && echo "$f"
         done > "$lst"
         if [ -s "$lst" ] && [ -z "$EXTRACT" ]; then
            [ -r "$WORK/ref/wf.root" ] && cp -p "$WORK/ref/wf.root" "$WORK/ref/wf.root.$(date +%Y%m%d%H%M%S)"
            ( root_env; ulimit -v "$VMEM_KB" 2>/dev/null; cd "$WORK/build" && root -l -b -q "$WFMEAN(\"$lst\",\"$WORK/ref/wf.root.new\")" 2>/dev/null | grep WFMEAN ) \
               && mv -f "$WORK/ref/wf.root.new" "$WORK/ref/wf.root" && echo "기준 파형 : $WORK/ref/wf.root ($(wc -l < "$lst") 묶음)"
         else echo "기준 파형 : 평균 파형 파일이 없다 (그 구간을 먼저 판정해야 한다) -- f_shape 는 판정하지 않는다"; fi
         rm -f "$lst"
      fi
      exit 0 ;;
   ack)
      [ -n "$A_UNTIL" ] && [ -n "$A_REASON" ] || { echo "--ack <열쇠> --until YYYY-MM-DD --reason \"…\""; exit 0; }
      judge ack --key "$A_KEY" --until "$A_UNTIL" --reason "$A_REASON"; exit 0 ;;
   unack)
      judge unack --key "$A_KEY"; exit 0 ;;
   digest)
      ev="$WORK/events.digest.$$"; : > "$ev"
      judge digest --events "$ev" --hb "$HB" >/dev/null 2>&1 || log "★ 요약 판정기가 실패했다 (rc=$?)"
      notify_events "$ev"; rm -f "$ev"; exit 0 ;;
   seed)
      is_int "$A_RUN" || { echo "--seed 는 --run R [--from S --to E] [--group N] 가 필요하다"; exit 0; }
      CUR=$(st_get run)
      if [ "$A_RUN" = "$CUR" ] || { [ "$(hb_get phase)" = running ] && [ "$(hb_get run)" = "$A_RUN" ]; }; then
         echo "거부 : run $A_RUN 은 지금 cron 이 판정하는 런이다 (--seed 는 지난 런만)"; exit 0
      fi
      [ -r "$WORK/runinfo/$A_RUN.env" ] && [ -z "$A_GROUP" ] || write_runinfo "$A_RUN" "$A_GROUP"
      PD=$(ri_get "$A_RUN" prddir); G=$(ri_get "$A_RUN" group); MT=$(ri_get "$A_RUN" mthrsm)
      is_int "$G" && [ "$G" -ge 1 ] || G=1; is_int "$MT" || MT=0
      [ -d "${PD:-/nonexistent}" ] || { echo "PRD 폴더를 못 찾았다 (run $A_RUN)"; exit 0; }
      r6=$(printf '%06d' "$A_RUN")
      LASTF=$(ls "$PD" 2>/dev/null | sed -n "s/^PRD_$r6\.\([0-9]*\)\.root$/\1/p" | sort -n | tail -1 | sed 's/^0*//')
      is_int "$LASTF" || LASTF=0
      FROM=${A_FROM:-0}; TO=${A_TO:-$LASTF}; is_int "$FROM" || FROM=0; is_int "$TO" || TO=$LASTF
      [ "$TO" -gt "$LASTF" ] && TO=$LASTF
      FROM=$(( FROM / G * G ))
      HAVE=" $(awk -F'\t' '$1=="B" {printf "%s ", $3}' "$WORK/fp/$A_RUN.tsv" 2>/dev/null)"
      echo "# seed run $A_RUN sub $FROM..$TO 묶음 $G -> $WORK (판정 안 함)"
      CH=$(( G * 60 )); TOT=0; s=$FROM
      while [ "$s" -le "$TO" ]; do
         e=$(( s + CH - 1 )); [ "$e" -gt "$TO" ] && e=$TO
         miss=0; g=$(( s / G ))
         while [ $(( g * G )) -le "$e" ]; do case "$HAVE" in *" $g "*) ;; *) miss=1 ;; esac; g=$(( g + 1 )); done
         if [ "$miss" -eq 1 ]; then
            res=$(extract "$A_RUN" "$s" "$e" "$PD" "$G" "$MT" | store_fp "$A_RUN" 1); TOT=$(( TOT + ${res%% *} ))
         fi
         s=$(( e + 1 ))
      done
      echo "# 새로 뽑은 묶음 $TOT. 다음 : scripts/dqwatch.sh --bless --run $A_RUN --from $FROM --to $TO --part <fadc|sadc|glob|cfg> --reason \"…\""
      exit 0 ;;
esac

NOW=$(now)
GOOD=1          # 0 이면 이번 회차는 '정상' 이 아니다 (판정기 실패 등) -- dqwatch.ok 를 남기지 않는다
stamp_ok() {
   [ "$DRY" -eq 1 ] && return 0
   if [ -r "$DIR/scripts/watchdog-lib.sh" ]; then
      # shellcheck source=/dev/null
      . "$DIR/scripts/watchdog-lib.sh" 2>/dev/null
      if type wd_stamp >/dev/null 2>&1; then wd_stamp dqwatch >/dev/null 2>&1; return 0; fi
   fi
   mkdir -p "$WATCHDOG_DIR" 2>/dev/null && touch "$WATCHDOG_DIR/dqwatch.ok" 2>/dev/null
   return 0
}
quit() {
   st_set checked "$NOW"; st_set note "$1"; [ -n "${2:-}" ] && log "$2"
   if [ -e "$WORK/lock_stuck_sent" ]; then rm -f "$WORK/lock_stuck_sent"; log "잠금 풀림 -- 회차가 다시 돈다"; fi
   [ "$GOOD" -eq 1 ] && stamp_ok
   exit 0
}
noprog() {      # $1 = 사유. 연속 NOPROG_MAX 회면 dqwatch_stuck 한 번
   local det
   NP=$(st_get noprog); is_int "$NP" || NP=0
   NP=$(( NP + 1 )); st_set noprog "$NP"
   log "진전 없음 ($NP 회째) : $1"
   if [ "$NP" -ge "$NOPROG_MAX" ] && [ "$(st_get stuck_sent)" != 1 ]; then
      STUCKMSG="dqwatch 가 $NP 회차 연속 진전이 없다 (run $RUN) -- 자료 품질 감시가 멎어 있다 : $1"
      det="$WORK/detail.$$"
      { echo "$STUCKMSG"; echo; echo "추출기 stderr 끝 :"; tail -20 "$WORK/build/extract.log" 2>/dev/null
        echo; echo "판정기 로그 끝 :"; tail -10 "$WORK/dqjudge.log" 2>/dev/null; } > "$det" 2>/dev/null
      if [ "$DRY" -eq 1 ]; then echo "[DRY] 알림 dqwatch_stuck : $STUCKMSG"
      elif [ "$NONOTIFY" -eq 1 ]; then log "알림 생략(--no-notify) dqwatch_stuck : $STUCKMSG"
      elif [ -x "$NOTIFY" ]; then "$NOTIFY" dqwatch_stuck --run "$RUN" --msg "$STUCKMSG" --detail-file "$det" >/dev/null 2>&1 9>&-; log "알림 dqwatch_stuck (rc=$?)"; fi
      rm -f "$det"; st_set stuck_sent 1
   fi
}

[ -r "$HB" ] || quit "heartbeat 없음"
PHASE=$(hb_get phase); HRUN=$(hb_get run); HSUB=$(hb_get subrun)
if is_int "$HRUN" && [ "$HRUN" -ge 900000 ]; then
   #  확인 런 (usb-recover · 손 확인 런) : 런 전환이 아니다. 지난 런 상태를 그대로 두고 남은 묶음만 본다
   [ "$(st_get confirm_run)" = "$HRUN" ] || { log "확인 런 $HRUN -- 런 전환으로 보지 않는다"; st_set confirm_run "$HRUN"; }
   PHASE=confirm-run; HRUN=""; HSUB=""
fi
RUN=$(st_get run)
OLD=0
if [ "$PHASE" = running ] && is_int "$HRUN" && [ "$HRUN" != "$RUN" ] && is_int "$RUN" && [ "${DQWATCH_SWITCHED:-}" != "$RUN" ]; then
   OLD=1      # 옛 런의 남은 묶음을 먼저 판정한다. 새 묶음이 없으면 아래에서 새 런으로 넘어간다
elif [ "$PHASE" = running ] && is_int "$HRUN" && [ "$HRUN" != "$RUN" ]; then
   write_runinfo "$HRUN" ""
   st_set run "$HRUN"; st_set last_sub -1; st_set noprog 0; RUN=$HRUN
   log "새 런 $RUN : 묶음 $(ri_get "$RUN" group) · MTHRSM $(ri_get "$RUN" mthrsm) · cfgid $(ri_get "$RUN" cfgid) · PRD $(ri_get "$RUN" prddir)"
fi
is_int "$RUN" || quit "판정할 런이 없다 (phase=${PHASE:-?})"
PD=$(ri_get "$RUN" prddir)
if [ ! -d "${PD:-/nonexistent}" ]; then write_runinfo "$RUN" "$(ri_get "$RUN" group)"; PD=$(ri_get "$RUN" prddir); fi
if [ ! -d "${PD:-/nonexistent}" ]; then
   if [ "$OLD" -eq 1 ]; then
      #  옛 런의 PRD 를 못 찾는다 (옮겨졌거나 뿌리가 빠짐) : 그 런의 남은 묶음은 포기하고 새 런으로
      log "★ 옛 런 $RUN 의 PRD 폴더가 없다 (${PD:-?}) -- 남은 묶음(..$(st_get last_sub) 뒤)을 건너뛰고 새 런 $HRUN 으로"
      exec 9>&-
      [ "$DRY" -eq 1 ] && { trap - EXIT; rm -rf "$WORK"; }
      DQWATCH_SWITCHED=$RUN exec "$0" "${ORIGARGS[@]}"
   fi
   if [ "$PHASE" = running ]; then
      #  수집 중인데 PRD 폴더가 없다 : 런 시작 직후 몇 분은 정상 (noprog 가 다음 회차에 풀린다).
      #  계속이면 RAW 뿌리 오기 · /scratch 빠짐 -- 표식을 찍지 않고 NOPROG_MAX 회째에 dqwatch_stuck
      GOOD=0; noprog "PRD 폴더 없음 (run $RUN, ${PD:-?})"
   fi
   quit "PRD 폴더 없음 (run $RUN)"
fi
judge_pass() {      # 판정기 + 알림. JRC = 판정기 종료코드
   local ev="$WORK/events.pass.$$"; : > "$ev"
   judge judge --run "$RUN" --events "$ev" --now "$NOW" >> "$LOG" 2>&1
   JRC=$?
   notify_events "$ev"; rm -f "$ev"
}
G=$(ri_get "$RUN" group); is_int "$G" && [ "$G" -ge 1 ] || G=1
MT=$(ri_get "$RUN" mthrsm); is_int "$MT" || MT=0
LAST=$(st_get last_sub); is_int "$LAST" || LAST=-1
r6=$(printf '%06d' "$RUN")
CAP=999999
[ "$PHASE" = running ] && [ "$HRUN" = "$RUN" ] && is_int "$HSUB" && CAP=$(( HSUB - LAG ))
#  닫힌 서브런 : PRD 가 있고 PRD_AGE 초 넘게 안 바뀌었고 CAP 안. 다음 파일이 있어도 나이를 본다 --
#  postrun 은 production 을 --jobs 3 으로 최종 이름에 바로 쓰므로 i+1 이 먼저 생길 수 있다.
#  빠진 파일이 있어도 그 뒤 GAP_SKIP 개가 이미 있으면 빠진 것으로 보고 넘어간다 (g_unread 에 잡힌다).
K=$LAST; i=$(( LAST + 1 )); NOWS=$(date +%s)
while [ "$i" -le "$CAP" ]; do
   f=$(printf '%s/PRD_%s.%05d.root' "$PD" "$r6" "$i")
   if [ -e "$f" ]; then
      mt=$(stat -c %Y "$f" 2>/dev/null || echo "$NOWS")
      [ $(( NOWS - mt )) -ge "$PRD_AGE" ] || break
      K=$i
   else
      ahead=$(printf '%s/PRD_%s.%05d.root' "$PD" "$r6" $(( i + GAP_SKIP )))
      [ -e "$ahead" ] || break
      K=$i
   fi
   i=$(( i + 1 ))
   [ $(( i - LAST )) -gt $(( MAXGROUPS * G )) ] && break
done
FROM=$(( LAST + 1 ))
TO=$(( (K + 1) / G * G - 1 ))       # 다 찬 묶음까지만
if [ "$FROM" -gt "$TO" ]; then
   if [ "$OLD" -eq 1 ]; then
      #  옛 런은 다 판정했다 -> 잠금을 놓고 같은 회차를 새 런으로 다시 (잠금 fd 를 물려주지 않는다)
      log "런 $RUN 판정 끝 (..$LAST). 새 런 $HRUN 으로"
      exec 9>&-
      [ "$DRY" -eq 1 ] && { trap - EXIT; rm -rf "$WORK"; }     # exec 는 trap 을 돌리지 않는다
      DQWATCH_SWITCHED=$RUN exec "$0" "${ORIGARGS[@]}"
   fi
   #  새 묶음이 없어도 판정기는 돌린다 : 지난 회차에 판정기가 실패한 묶음 · 못 보낸 알림을 이어서 처리한다
   judge_pass
   if [ "$JRC" -ne 0 ]; then GOOD=0; noprog "판정기 실패 (rc=$JRC) -- $WORK/dqwatch.log 의 Traceback"; fi
   quit "새 묶음 없음 (run $RUN, 판정 ..$LAST, 닫힌 ..$K)"
fi

RES=$(extract "$RUN" "$FROM" "$TO" "$PD" "$G" "$MT" | store_fp "$RUN")
read -r NB NREAD LASTA <<< "$RES"
is_int "$NB" || NB=0; is_int "$NREAD" || NREAD=0; is_int "$LASTA" || LASTA=-1
#  last_sub 는 받은 (끝 표식이 있는) 마지막 묶음의 끝 서브런 -- 잘려 버린 묶음은 다음 회차에 다시 읽는다
[ "$NB" -gt 0 ] && [ "$LASTA" -ge "$FROM" ] && st_set last_sub "$LASTA"
judge_pass
if [ "$JRC" -ne 0 ]; then
   GOOD=0
   noprog "판정기 실패 (rc=$JRC) -- $WORK/dqwatch.log 의 Traceback"
elif [ "$NB" -eq 0 ]; then
   GOOD=0
   noprog "추출기 출력 없음 (run $RUN sub $FROM-$TO) -- ROOT 환경·매크로 컴파일을 볼 것 ($WORK/build/extract.log)"
elif [ "$NREAD" -eq 0 ]; then
   noprog "묶음 $NB 개 전부 PRD 를 못 읽었다 (run $RUN sub $FROM-$TO, g_unread)"
else
   st_set noprog 0
   [ "$(st_get stuck_sent)" = 1 ] && { log "진전 회복 (run $RUN ..$(st_get last_sub))"; st_set stuck_sent 0; }
fi
quit "run $RUN sub ..$(st_get last_sub) (묶음 $NB, 읽음 $NREAD)"
