#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  faultwatch.sh - 트리거 다중도 판단 고장(2026-12-05 동굴, CLAUDE.md 11.246) 재발 감시. 읽기 전용.
#
#  왜 : 12-05 13:43 ~ 12-06 22:16 에 SADC->TCB 트리거 경로가 MTHRSM 6 이면 받을 수 없는 2~3 채널 일치를
#       받기 시작해 계수율이 1.4 -> 30~50 Hz 로 올랐고 32 시간 동안 아무 경보도 없었다 (chainwatch 는 0.3 Hz
#       하한 · 20 kHz 상한만 본다). 같은 고장의 흔적은 SADC 원시 파일에서 싸게 보인다. 이것이 그 감시다.
#
#  사용
#     faultwatch.sh                      cron 회차 (기본). heartbeat 의 수집 중 런에서 닫힌 서브런만 증분으로 읽는다
#     faultwatch.sh --status [--groups N]   읽기 전용. 최근 N 묶음(기본 12) 표와 지금 판정
#     faultwatch.sh --dry-run            회차를 계산만 한다. 상태·표·알림 무접촉 (임시 사본에서 돈다)
#     faultwatch.sh --no-notify          회차는 그대로, 알림만 로그로 대신한다
#     faultwatch.sh --install-cron       crontab 에 '*/10' 한 줄 (기존은 ~/crontab.bak-<시각>)
#     손 실행 (상태·알림 무접촉, 표를 화면에) :
#     faultwatch.sh --run R [--rawdir D] [--start 'YYYY-MM-DD HH:MM:SS'] [--from S] [--to E] [--group N] [--mthrsm M]
#     faultwatch.sh R D 'YYYY-MM-DD HH:MM:SS' [N]     옛 fault-watch.sh 와 같은 꼴
#
#  지표 (묶음 = 서브런 N 개, 기본 10 = 약 10 분. 정본 보고서 /Data_ssd/LOG/harness/20261206_monitor-analyst_rate-rise.md)
#     low    켜진 SADC 채널 수 n < MTHRSM 인 사건율 [Hz]. 트리거 조건상 0 이어야 한다
#            m4 정상 0 (run 4477·4478 237 묶음 최대 0) · m6 정상 4476 0.002, 고장 직전 4474 오전 0.03~0.30, 4475 9~54
#     early  n<=5 이면서 켜진 채널 피크가 450 ns 앞인 사건율 [Hz] (트리거가 펄스보다 늦게 남)
#            m6 정상 4476 ~0.0008, 4474 오전 0.01~0.18, 4475 4.5~25 · m4 정상 1.36~1.62 (n=4,5 의 약 12 % 가 원래 그렇다)
#     late   n>=8 사건 중 켜진 채널 피크 중앙값 >= 648 ns 비율 (뮤온 트리거 시각 밀림, 지연 채널 ch15·22·25 제외)
#            정상 0.75 % (m4 237 묶음 최대 1.9 %) · 4474 오전 1~4 % · 4475 17~28 %
#     문턱은 MTHRSM 별 표 (notify.params 의 faultwatch_low_hz · faultwatch_early_hz, 'M:경고:알람' 을 빈칸으로)
#     표에 없는 MTHRSM 은 그 지표를 판정하지 않는다 (late 는 MTHRSM 과 무관)
#
#  판정 · 알림
#     묶음 수준 = 판정한 지표 중 가장 나쁜 것 (OK / WARN / ALARM, 통계 부족이면 NA -- 연속 셈에 안 들어간다)
#     WARN  로그와 --status 에만
#     ALARM 이 연속 faultwatch_consec(기본 2) 묶음  -> daq-notify trigger_fault (알람 + 메일, 기본 전문가 목록+책임자)
#           이어지는 동안 faultwatch_realert_h(기본 6) 시간에 한 번 다시
#     알린 뒤 OK 가 연속 2 묶음 -> trigger_fault_resolved (메일 한 번)
#     잠금에 막혀 회차가 못 돌고 마지막 회차가 faultwatch_lock_stuck_min(기본 30) 분보다 오래면
#           -> faultwatch_stuck 한 번 (책임자만, 본문에 잠금 보유 프로세스). 정상 회차가 끝나면 표식을 지운다
#     ★ 자동 복구 동작은 없다. 알리기만 한다.
#
#  파일 (faultwatch_dir, 기본 /Data_ssd/LOG/faultwatch)
#     subruns.tsv  서브런 한 줄 (추출기 출력)       groups.tsv  묶음 한 줄 (지표 · 수준 · 사유)
#     state        런 · 마지막 서브런 · 알림 상태     faultwatch.log   build/  (ACLiC 산출물. 저장소 밖)
#
#  ★ 죽지 않는다. 종료코드는 언제나 0 (감시가 스스로 넘어지면 없느니만 못하다).
#  ★ 원시 파일·DB·런 디렉터리는 읽기만 한다. cron 환경에 ROOT 가 없어 thisroot.sh · cupdaq_env.sh 를 직접 source 한다.
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
PARAMS=${FAULTWATCH_PARAMS:-$DIR/config/notify.params}
HB=${FAULTWATCH_HB:-/Data/LOG/rcterm.hb}
NOTIFY=${FAULTWATCH_NOTIFY:-$DIR/scripts/daq-notify.sh}
DB=${FAULTWATCH_DB:-/Data_ssd/runcatalog.db}
MACRO=$DIR/tools/faultwatch/FwExtract.C
ROOTENV=${FAULTWATCH_ROOTENV:-/usr/local/bin/thisroot.sh}
CUPENV=${FAULTWATCH_CUPENV:-/home/frontend/DAQ/DAQ_cup/cupdaq_env.sh}
INCDIR=${FAULTWATCH_INCDIR:-/home/frontend/DAQ/DAQ_cup/install/include}
EXTRACT=${FAULTWATCH_EXTRACT:-}          # 시험용 : ROOT 대신 SUB 줄을 찍는 명령 (인자는 추출기와 같다)
NOW_OVERRIDE=${FAULTWATCH_NOW:-}
#  감시의 감시 : cron 회차를 끝까지 돌면 성공 표식 (scripts/watchdog-lib.sh, 2026-12-27). 없어도 죽지 않는다
# shellcheck source=/dev/null
. "$DIR/scripts/watchdog-lib.sh" 2>/dev/null; type wd_stamp >/dev/null 2>&1 || wd_stamp() { :; }

FWDIR=/Data_ssd/LOG/faultwatch
GROUP=10; LAG=2; SKIP=1; WARMUP=300; MAXPER=300; MINLIVE=300; MINMU=200; CONSEC=2; REALERT_H=6
STALL_MAX=6; HB_FRESH=300; NOPROG_MAX=6; LOCK_STUCK_MIN=30
LOW_TAB="4:0.02:0.1 6:0.1:0.4"
EARLY_TAB="4:2.5:5 6:0.05:0.2"
LATE_WARN=0.02; LATE_ALARM=0.04
EARLY_NS=450; LATE_NS=648; SKIPCH="15,22,25"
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
         faultwatch_dir)            FWDIR=$v ;;
         faultwatch_group_subruns)  GROUP=$v ;;
         faultwatch_lag_subruns)    LAG=$v ;;
         faultwatch_skip_subruns)   SKIP=$v ;;
         faultwatch_warmup_s)       WARMUP=$v ;;
         faultwatch_max_subruns)    MAXPER=$v ;;
         faultwatch_min_live_s)     MINLIVE=$v ;;
         faultwatch_min_muons)      MINMU=$v ;;
         faultwatch_consec)         CONSEC=$v ;;
         faultwatch_realert_h)      REALERT_H=$v ;;
         faultwatch_low_hz)         LOW_TAB=$v ;;
         faultwatch_early_hz)       EARLY_TAB=$v ;;
         faultwatch_late_frac)      LATE_WARN=${v%%:*}; LATE_ALARM=${v#*:} ;;
         faultwatch_early_ns)       EARLY_NS=$v ;;
         faultwatch_late_ns)        LATE_NS=$v ;;
         faultwatch_skip_channels)  SKIPCH=$v ;;
         faultwatch_noprog_max)     NOPROG_MAX=$v ;;
         faultwatch_lock_stuck_min) LOCK_STUCK_MIN=$v ;;
         faultwatch_config_dirs)    CONFIG_DIRS=$v ;;
         faultwatch_raw_roots)      RAW_ROOTS=$v ;;
         *) : ;;
      esac
   done < "$f"
}
load_params "$PARAMS"
[ -n "${FAULTWATCH_DIR:-}" ] && FWDIR=$FAULTWATCH_DIR
[ -n "${FAULTWATCH_CONFIG_DIRS:-}" ] && CONFIG_DIRS=$FAULTWATCH_CONFIG_DIRS
[ -n "${FAULTWATCH_RAW_ROOTS:-}" ] && RAW_ROOTS=$FAULTWATCH_RAW_ROOTS
[ -n "${FAULTWATCH_TCBLOG_DIRS:-}" ] && TCBLOG_DIRS=$FAULTWATCH_TCBLOG_DIRS

MODE=cron; DRY=0; NONOTIFY=0; NGROUPS=12
M_RUN=""; M_RAW=""; M_START=""; M_FROM=""; M_TO=""; M_MTHRSM=""
if [ $# -ge 3 ] && printf '%s' "$1" | grep -qE '^[0-9]+$'; then      # 옛 fault-watch.sh 꼴
   MODE=manual; M_RUN=$1; M_RAW=$2; M_START=$3; [ -n "${4:-}" ] && GROUP=$4; shift $#
fi
need() {   # 값이 필요한 옵션 : 값이 없거나 다음 옵션이면 멈춘다 (shift 2 실패로 도는 일을 막는다)
   if [ $# -lt 2 ] || [ -z "$2" ] || [ "${2#--}" != "$2" ]; then echo "옵션 $1 에 값이 필요하다" >&2; exit 0; fi
}
INSTALL=0; FORCE_DIR=0
OPS_DIR=${FAULTWATCH_OPS_DIR:-/home/frontend/DAQ/RENE-daq-rcterm}
while [ $# -gt 0 ]; do
   case "$1" in
      --status)    MODE=status; shift ;;
      --groups)    need "$@"; NGROUPS=$2; shift 2 ;;
      --dry-run)   DRY=1; shift ;;
      --no-notify) NONOTIFY=1; shift ;;
      --run)       need "$@"; MODE=manual; M_RUN=$2; shift 2 ;;
      --rawdir)    need "$@"; M_RAW=$2; shift 2 ;;
      --start)     need "$@"; M_START=$2; shift 2 ;;
      --from)      need "$@"; M_FROM=$2; shift 2 ;;
      --to)        need "$@"; M_TO=$2; shift 2 ;;
      --group)     need "$@"; GROUP=$2; shift 2 ;;
      --mthrsm)    need "$@"; M_MTHRSM=$2; shift 2 ;;
      --install-cron) INSTALL=1; shift ;;
      --force-dir) FORCE_DIR=1; shift ;;
      -h|--help)   sed -n '2,45p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *)           echo "모르는 옵션 : $1" >&2; exit 0 ;;
   esac
done
if [ "$INSTALL" -eq 1 ]; then
   #  ★ cron 은 운영 디렉터리의 판을 불러야 한다. 작업 클론(work-web 등)에서 돌리면 그 경로가 들어간다
   if [ "$DIR" != "$OPS_DIR" ] && [ "$FORCE_DIR" -ne 1 ]; then
      echo "거부 : 이 판은 $DIR 이다. cron 은 운영 디렉터리($OPS_DIR)에서 등록한다 (다른 곳에 일부러 걸려면 --force-dir)" >&2
      exit 0
   fi
   cur=$(crontab -l 2>/dev/null)
   printf '%s\n' "$cur" | grep -v '^[[:space:]]*#' | grep -q 'scripts/faultwatch\.sh' && { echo "이미 등록돼 있다"; exit 0; }
   printf '%s\n' "$cur" > "$HOME/crontab.bak-$(date +%Y%m%d%H%M%S)" 2>/dev/null
   { [ -n "$cur" ] && printf '%s\n' "$cur"
     printf '# 트리거 다중도 고장 재발 감시 (11.246). 상태 : scripts/faultwatch.sh --status\n'
     printf '*/10 * * * * %s/scripts/faultwatch.sh >/dev/null 2>&1\n' "$DIR"; } | crontab - && echo "등록했다 (*/10, $DIR)"
   exit 0
fi

now() { if [ -n "$NOW_OVERRIDE" ]; then echo "$NOW_OVERRIDE"; else date +%s; fi; }
WORK=$FWDIR
LOG=$WORK/faultwatch.log
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG" 2>/dev/null; }
st_get() { [ -r "$WORK/state" ] && sed -n "s/^$1=//p" "$WORK/state" 2>/dev/null | head -1; }
st_set() {   # 원자적으로 한 키를 바꾼다
   local k=$1 v=$2 tmp="$WORK/state.tmp.$$"
   { [ -r "$WORK/state" ] && grep -v "^$k=" "$WORK/state"; printf '%s=%s\n' "$k" "$v"; } > "$tmp" 2>/dev/null && mv -f "$tmp" "$WORK/state" 2>/dev/null
   rm -f "$tmp" 2>/dev/null; return 0
}
hb_get() { sed -n "s/^$1=//p" "$HB" 2>/dev/null | head -1; }
is_int() { printf '%s' "${1:-}" | grep -qE '^-?[0-9]+$'; }
close_extra_fds() {   # 0·1·2 밖의 fd 를 닫는다 (부른 쪽에서 물려받은 잠금 fd 가 보유자 목록에 섞이지 않게)
   local f n
   for f in /proc/$BASHPID/fd/*; do
      n=${f##*/}
      case "$n" in 0|1|2|255|*[!0-9]*) continue ;; esac
      eval "exec $n>&-" 2>/dev/null
   done
   return 0
}
lock_holders() {   # $1=잠금 파일 -> 그 파일을 열고 있는 프로세스 한 줄씩 (pid · 시작 · 명령). 자기 자신은 뺀다
   local lk=$1 p f
   [ -e "$lk" ] || return 0
   for p in /proc/[0-9]*; do
      [ "${p#/proc/}" = "$$" ] && continue
      for f in "$p"/fd/*; do
         [ "$(readlink "$f" 2>/dev/null)" = "$lk" ] || continue
         ps -o pid=,lstart=,args= -p "${p#/proc/}" 2>/dev/null | awk '{printf "pid %s 시작 %s %s %s %s %s 명령", $1, $2, $3, $4, $5, $6; for (i = 7; i <= NF; i++) printf " %s", $i; print ""}'
         break
      done
   done
   return 0
}

# ---- 런 정보 ------------------------------------------------------------
find_file() {   # $1=콜론 목록 $2=이름
   local d IFS=:
   for d in $1; do [ -r "$d/$2" ] && { echo "$d/$2"; return 0; }; done
   return 1
}
run_mthrsm() {  # 설정 사본의 TCB MTHRSM, 없으면 TCB 로그의 MTHRSM(N)
   local r6 f m
   r6=$(printf '%06d' "$1")
   if f=$(find_file "$CONFIG_DIRS" "$r6.config"); then
      m=$(sed 's/#.*//' "$f" | awk '$1=="MTHRSM" {print $2; exit}')
      is_int "$m" && { echo "$m"; return 0; }
   fi
   if f=$(find_file "$TCBLOG_DIRS" "TCB_$r6.log"); then
      m=$(grep -m1 -oE 'MTHRSM\([0-9]+\)' "$f" | tr -dc '0-9')
      is_int "$m" && { echo "$m"; return 0; }
   fi
   echo 0
}
run_pids() {    # 설정 사본 SADCT 블록의 PID 줄 (없으면 지금 케이블 순서)
   local r6 f p
   r6=$(printf '%06d' "$1")
   if f=$(find_file "$CONFIG_DIRS" "$r6.config"); then
      p=$(sed 's/#.*//' "$f" | awk '$1=="SADCT" {s=1; next} s && $1=="PID" {for(i=2;i<=NF;i++) printf "%s%s", (i>2?",":""), $i; print ""; exit}')
      [ "$(printf '%s' "$p" | tr ',' '\n' | grep -c .)" -ge 2 ] && { echo "$p"; return 0; }
   fi
   echo "$DEF_PIDS"
}
run_rawdir() {
   local r6 d IFS=:
   r6=$(printf '%06d' "$1")
   for d in $RAW_ROOTS; do [ -d "$d/$r6" ] && { echo "$d/$r6"; return 0; }; done
   return 1
}
run_start() {   # 런 시작 epoch : DB stime -> heartbeat (time - daqtime)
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

# ---- 추출 ---------------------------------------------------------------
root_env() {
   set +u
   if [ -z "${ROOTSYS:-}" ] && [ -f "$ROOTENV" ]; then . "$ROOTENV" >/dev/null 2>&1; fi
   if [ -z "${ONLDAQ_DIR:-}" ] && [ -z "${NKHOME:-}" ] && [ -f "$CUPENV" ]; then . "$CUPENV" >/dev/null 2>&1; fi
   export ROOT_INCLUDE_PATH=$INCDIR${ROOT_INCLUDE_PATH:+:$ROOT_INCLUDE_PATH}
   set -u
}
extract() {     # run first last rawdir pids mthrsm   -> SUB/MISSING/ZOMBIE 줄
   if [ -n "$EXTRACT" ]; then
      mkdir -p "$WORK/build" 2>/dev/null; $EXTRACT "$@" 2> "$WORK/build/extract.log"; return 0
   fi
   local b=$WORK/build
   mkdir -p "$b" 2>/dev/null || return 0
   cmp -s "$MACRO" "$b/FwExtract.C" || cp -f "$MACRO" "$b/FwExtract.C" 2>/dev/null
   ( root_env; cd "$b" || exit 0
     nice -n 15 ionice -c2 -n7 root -l -b -q \
        "FwExtract.C+($1,$2,$3,\"$4\",\"$5\",$6,$EARLY_NS,$LATE_NS,\"$SKIPCH\")" 2> "$b/extract.log" ) \
     | grep -E '^(SUB|MISSING|ZOMBIE|NOTREE|BADPID)'
   return 0
}

# ---- 묶음 지표 ----------------------------------------------------------
#  subruns.tsv : run sub nev t0 t1 nlo nle5 early mu late n01 n23 n45 n6 n7p mthrsm
#  groups.tsv  : run g sub0 sub1 start dur nev mthrsm low early late mu n01 n23 n45 n6 n7p level reason
lookup() {     # $1=표 $2=M -> "경고 알람" 또는 빈칸
   local e
   for e in $1; do
      [ "${e%%:*}" = "$2" ] && { e=${e#*:}; echo "${e%%:*} ${e#*:}"; return 0; }
   done
}
group_rows() {  # $1=subruns 파일 $2=run $3=g0 $4=g1 $5=start epoch  -> groups 줄들 (판정 포함)
   local lt et
   awk -F'\t' -v R="$2" -v G0="$3" -v G1="$4" -v N="$GROUP" -v ST="$5" -v ML="$MINLIVE" -v MM="$MINMU" \
       -v LW="$LATE_WARN" -v LA="$LATE_ALARM" -v LT="$LOW_TAB" -v ET="$EARLY_TAB" -v SK="$SKIP" '
   function lk(tab, m, which,   n, a, i, b) {
      n = split(tab, a, " ")
      for (i = 1; i <= n; i++) { split(a[i], b, ":"); if (b[1] + 0 == m + 0) return b[which] }
      return ""
   }
   function lev(x, w, al) { if (w == "" || al == "") return 0; if (x >= al + 0) return 3; if (x >= w + 0) return 2; return 1 }
   $1 == R && $2 + 0 >= SK + 0 && int($2 / N) >= G0 && int($2 / N) <= G1 { row[$2 + 0] = $0 }
   END {
      for (k in row) {
         split(row[k], f, "\t"); g = int(k / N)
         if (!(g in seen)) { seen[g] = 1; s0[g] = k; s1[g] = k; t0[g] = 1e18; t1[g] = -1 }
         if (k < s0[g]) s0[g] = k
         if (k > s1[g]) s1[g] = k
         m[g] = f[16]
         if (f[3] + 0 <= 0) continue
         if (f[4] + 0 < t0[g]) t0[g] = f[4] + 0
         if (f[5] + 0 > t1[g]) t1[g] = f[5] + 0
         nev[g] += f[3]; lo[g] += f[6]; ea[g] += f[8]; mu[g] += f[9]; la[g] += f[10]
         h1[g] += f[11]; h2[g] += f[12]; h3[g] += f[13]; h4[g] += f[14]; h5[g] += f[15]
      }
      for (g = G0; g <= G1; g++) {
         if (!(g in seen)) continue
         d = (t1[g] > t0[g]) ? t1[g] - t0[g] : 0
         st = (ST > 0 && t0[g] < 1e17) ? strftime("%m-%d_%H:%M", ST + t0[g]) : "-"
         if (d < ML) {
            printf "%s\t%d\t%d\t%d\t%s\t%.0f\t%d\t%s\t-\t-\t-\t%d\t-\t-\t-\t-\t-\tNA\tlive %.0f s\n", R, g, s0[g], s1[g], st, d, nev[g], m[g], mu[g], d
            continue
         }
         low = (m[g] + 0 > 0) ? lo[g] / d : -1; early = ea[g] / d; late = (mu[g] > 0) ? la[g] / mu[g] : -1
         L = 0; why = ""
         if (low >= 0) { x = lev(low, lk(LT, m[g], 2), lk(LT, m[g], 3)); if (x > L) L = x; if (x >= 2) why = why sprintf("low %.3fHz ", low) }
         x = lev(early, lk(ET, m[g], 2), lk(ET, m[g], 3)); if (x > L) L = x; if (x >= 2) why = why sprintf("early %.3fHz ", early)
         if (mu[g] >= MM) { x = lev(late, LW, LA); if (x > L) L = x; if (x >= 2) why = why sprintf("late %.1f%% ", 100 * late) }
         name = (L == 3) ? "ALARM" : (L == 2) ? "WARN" : (L == 1) ? "OK" : "NA"
         if (why == "") why = "-"
         printf "%s\t%d\t%d\t%d\t%s\t%.0f\t%d\t%s\t%.4f\t%.4f\t%.4f\t%d\t%.3f\t%.3f\t%.3f\t%.3f\t%.3f\t%s\t%s\n", \
            R, g, s0[g], s1[g], st, d, nev[g], m[g], low, early, late, mu[g], \
            h1[g] / d, h2[g] / d, h3[g] / d, h4[g] / d, h5[g] / d, name, why
      }
   }' "$1"
}
GHEAD="#run	grp	sub0	sub1	start	dur_s	nev	mthrsm	low_hz	early_hz	late_frac	muons	n01_hz	n23_hz	n45_hz	n6_hz	n7p_hz	level	reason"
pretty() {   # groups 줄 -> 사람이 읽는 표
   awk -F'\t' 'BEGIN { printf "%-6s %-4s %-9s %-12s %5s %3s %9s %9s %7s %5s  %-24s %-5s %s\n", "run", "grp", "sub", "start", "dur", "M", "low[Hz]", "early[Hz]", "late%", "mu", "n0-1/2-3/4-5/6/7+ [Hz]", "level", "reason" }
   !/^#/ { lt = ($11 == "-" || $11 < 0) ? "-" : sprintf("%.2f", 100 * $11)
      printf "%-6s %-4s %4s-%-4s %-12s %5s %3s %9s %9s %7s %5s  %-24s %-5s %s\n", $1, $2, $3, $4, $5, $6, $8, $9, $10, lt, $12, $13 "/" $14 "/" $15 "/" $16 "/" $17, $18, $19 }'
}

# ---- 손 실행 -------------------------------------------------------------
if [ "$MODE" = manual ]; then
   is_int "$M_RUN" || { echo "런 번호가 필요하다 (--run R)"; exit 0; }
   [ -z "$M_RAW" ] && M_RAW=$(run_rawdir "$M_RUN")
   [ -d "${M_RAW:-/nonexistent}" ] || { echo "원시 폴더를 못 찾았다 (--rawdir)"; exit 0; }
   ST=0
   if [ -n "$M_START" ]; then ST=$(date -d "$M_START" +%s 2>/dev/null || echo 0); else ST=$(run_start "$M_RUN"); fi
   MT=${M_MTHRSM:-$(run_mthrsm "$M_RUN")}
   PIDS=$(run_pids "$M_RUN")
   r6=$(printf '%06d' "$M_RUN")
   FROM=${M_FROM:-0}
   TO=${M_TO:-$(ls "$M_RAW" 2>/dev/null | sed -n "s/^SADC_$r6\.root\.\([0-9]*\)$/\1/p" | sort -n | tail -1 | sed 's/^0*//')}
   is_int "$TO" || TO=0
   WORK=$(mktemp -d "${TMPDIR:-/tmp}/faultwatch-manual.XXXXXX") || exit 0
   LOG=/dev/null
   echo "# run $M_RUN  $M_RAW  sub $FROM..$TO  MTHRSM $MT  start $( [ "$ST" -gt 0 ] && date -d @"$ST" '+%F %T' || echo '?')  묶음 $GROUP"
   extract "$M_RUN" "$FROM" "$TO" "$M_RAW" "$PIDS" "$MT" \
      | awk -F'\t' -v R="$M_RUN" -v M="$MT" '$1=="SUB" {printf "%s", R; for (i = 2; i <= NF; i++) printf "\t%s", $i; printf "\t%s\n", M}
                                             $1!="SUB" {print "# " $0 > "/dev/stderr"}' > "$WORK/subruns.tsv"
   SKIP=0
   group_rows "$WORK/subruns.tsv" "$M_RUN" $(( FROM / GROUP )) $(( TO / GROUP )) "$ST" | pretty
   rm -rf "$WORK"
   exit 0
fi

# ---- 상태 보기 -----------------------------------------------------------
if [ "$MODE" = status ]; then
   echo "faultwatch 상태  $(date '+%F %T')   ($FWDIR)"
   if [ ! -r "$FWDIR/state" ]; then echo "  상태 파일 없음 -- 아직 한 번도 안 돌았다 (crontab -l 로 cron 확인)"; fi
   WORK=$FWDIR
   echo "  런 $(st_get run) · 마지막 서브런 $(st_get last_sub) · 마지막 묶음 $(st_get last_group) · MTHRSM $(st_get mthrsm) · 원시 $(st_get rawdir)"
   c=$(st_get checked); [ -n "$c" ] && echo "  마지막 회차 $(date -d @"$c" '+%F %T') · $(st_get note)"
   if [ "$(st_get active)" = 1 ]; then
      echo "  ★ 알림 중 : $(date -d @"$(st_get since)" '+%F %T' 2>/dev/null) 부터 (마지막 통보 $(date -d @"$(st_get last_alert)" '+%F %T' 2>/dev/null))"
   else
      echo "  알림 없음 (연속 ALARM $(st_get consec_alarm)/$CONSEC)"
   fi
   echo "  문턱  low $LOW_TAB · early $EARLY_TAB · late $LATE_WARN:$LATE_ALARM (뮤온 $MINMU 이상) · 묶음 ${GROUP} 서브런"
   m=$(st_get mthrsm)
   if [ -n "$(st_get run)" ]; then
      lk_low=$(lookup "$LOW_TAB" "${m:-0}"); lk_early=$(lookup "$EARLY_TAB" "${m:-0}")
      [ -z "$lk_low" ] && [ -z "$lk_early" ] && echo "  ★ low·early 판정 안 함 (MTHRSM=${m:-?} 가 문턱 표에 없다) -- late 만 본다"
      [ -n "$lk_low" ] && [ -z "$lk_early" ] && echo "  ★ early 판정 안 함 (MTHRSM=$m 가 early 표에 없다)"
      [ -z "$lk_low" ] && [ -n "$lk_early" ] && echo "  ★ low 판정 안 함 (MTHRSM=${m:-?} 가 low 표에 없다)"
   fi
   hs=$(hb_get subrun); ls_=$(st_get last_sub)
   if [ "$(hb_get phase)" = running ] && [ "$(hb_get run)" = "$(st_get run)" ] && is_int "$hs" && is_int "$ls_" && [ $(( hs - ls_ )) -ge 30 ]; then
      echo "  ★ 읽은 서브런이 heartbeat 보다 $(( hs - ls_ )) 개 뒤처졌다 (진전 없는 회차 $(st_get noprog)) -- $FWDIR/faultwatch.log · build/extract.log 를 볼 것"
   fi
   [ "$(st_get stuck_sent)" = 1 ] && echo "  ★ faultwatch_stuck 를 보냈다 (진전이 없어 감시가 멎어 있다)"
   if [ -e "$FWDIR/lock_stuck_sent" ]; then
      echo "  ★ 잠금이 풀리지 않는다 -- faultwatch_stuck 를 보냈다 ($(sed -n 's/^sent=//p' "$FWDIR/lock_stuck_sent" 2>/dev/null))"
   fi
   if [ -n "$c" ] && [ $(( $(date +%s) - c )) -gt $(( LOCK_STUCK_MIN * 60 )) ]; then
      H=$(close_extra_fds; lock_holders "$FWDIR/.lock")
      [ -n "$H" ] && { echo "  ★ 잠금 보유 (마지막 회차가 $(( ($(date +%s) - c) / 60 )) 분 전) :"; printf '%s\n' "$H" | sed 's/^/      /'; }
   fi
   [ -n "$c" ] && [ "$(hb_get phase)" = running ] && [ $(( $(date +%s) - c )) -gt 1800 ] && echo "  ★ 30 분 넘게 회차가 없다 -- cron 이 사는지 볼 것 (crontab -l)"
   if [ -r "$FWDIR/groups.tsv" ]; then
      echo; grep -v '^#' "$FWDIR/groups.tsv" | tail -n "$NGROUPS" | pretty
   fi
   exit 0
fi

# ---- cron 회차 ----------------------------------------------------------
if [ "$DRY" -eq 1 ]; then
   WORK=$(mktemp -d "${TMPDIR:-/tmp}/faultwatch-dry.XXXXXX") || exit 0
   for f in state subruns.tsv groups.tsv; do [ -r "$FWDIR/$f" ] && cp -p "$FWDIR/$f" "$WORK/" 2>/dev/null; done
   [ -d "$FWDIR/build" ] && cp -rp "$FWDIR/build" "$WORK/" 2>/dev/null
   LOG=/dev/stdout
   trap 'rm -rf "$WORK"' EXIT
else
   mkdir -p "$FWDIR" 2>/dev/null || exit 0
fi
exec 9> "$WORK/.lock" 2>/dev/null || exit 0
if ! flock -n 9 2>/dev/null; then
   #  잠금을 못 얻었다. state 는 잠금 없이 쓰지 않는다 (읽기만). 마지막 회차가 오래면 표식 파일로 한 번만 알린다.
   #  ★ 잠금 보유자를 찾기 전에 자기 fd 9 (와 물려받은 다른 fd) 를 닫는다 (안 그러면 보유자 목록에 자기가 섞인다)
   exec 9>&-; close_extra_fds
   log "이전 회차가 아직 돈다. 건너뛴다"
   C=$(st_get checked); NOW=$(now)
   if is_int "$C" && is_int "$LOCK_STUCK_MIN" && [ $(( NOW - C )) -gt $(( LOCK_STUCK_MIN * 60 )) ] && [ "$DRY" -ne 1 ]; then
      H=$(lock_holders "$WORK/.lock")
      MK="$WORK/lock_stuck_sent"
      if ( set -C; printf 'sent=%s\n' "$(date '+%F %T')" > "$MK" ) 2>/dev/null; then
         STUCKMSG="faultwatch 회차가 잠금에 막혀 $(( (NOW - C) / 60 )) 분째 못 돈다 (마지막 회차 $(date -d @"$C" '+%F %T' 2>/dev/null)) -- 트리거 고장 감시가 멎어 있다"
         printf 'msg=%s\n' "$STUCKMSG" >> "$MK" 2>/dev/null
         if [ "$NONOTIFY" -eq 1 ]; then log "알림 생략(--no-notify) faultwatch_stuck : $STUCKMSG"
         elif [ -x "$NOTIFY" ]; then
            det="$WORK/detail.lock.$$"
            { echo "$STUCKMSG"; echo
              echo "잠금 파일 : $WORK/.lock"
              echo "잠금 보유 프로세스 :"; if [ -n "$H" ]; then printf '%s\n' "$H" | sed 's/^/  /'; else echo "  (찾지 못했다 -- 다른 사용자의 프로세스일 수 있다)"; fi
              echo; echo "할 일 : 보유 프로세스가 무엇인지 보고(알람 루프 · 멈춘 추출기 등), 필요하면 그 pid 에만 kill -TERM."
              echo "        알람 루프가 쥐고 있으면 scripts/daq-alarm.sh --silence 로 끝나지만 알람도 꺼진다 -- 사유를 먼저 볼 것"
              echo "상태 : scripts/faultwatch.sh --status"
              echo; echo "로그 끝 :"; tail -10 "$LOG" 2>/dev/null; } > "$det" 2>/dev/null
            "$NOTIFY" faultwatch_stuck --run "$(st_get run)" --msg "$STUCKMSG" --detail-file "$det" >/dev/null 2>&1
            log "알림 faultwatch_stuck (잠금, rc=$?)"; rm -f "$det"
         fi
      fi
   fi
   exit 0
fi

NOW=$(now)
quit() {
   st_set checked "$NOW"; st_set note "$1"; [ -n "${2:-}" ] && log "$2"
   if [ -e "$WORK/lock_stuck_sent" ]; then rm -f "$WORK/lock_stuck_sent"; log "잠금 풀림 -- 회차가 다시 돈다"; fi
   #  ★ quit 은 잠금을 쥔 cron 회차의 끝이다 ('수집 안 함' · '새 서브런 없음' 같은 할 일 없는 회차 포함). --dry-run 은 남기지 않는다
   [ "$DRY" -eq 1 ] || wd_stamp faultwatch
   exit 0
}

[ -r "$HB" ] || quit "heartbeat 없음"
PHASE=$(hb_get phase); RUN=$(hb_get run); HSUB=$(hb_get subrun); HT=$(hb_get time); DT=$(hb_get daqtime)
[ "$PHASE" = running ] || quit "수집 안 함 (phase=${PHASE:-?})"
is_int "$RUN" && is_int "$HSUB" || quit "heartbeat 해석 불가"
is_int "$HT" && [ $(( NOW - HT )) -gt "$HB_FRESH" ] && quit "heartbeat 가 $(( NOW - HT )) 초 전 것"
awk -v d="${DT:-0}" -v w="$WARMUP" 'BEGIN{exit !(d+0 < w+0)}' && quit "warmup (daqtime ${DT:-?} < $WARMUP)"
CLOSED=$(( HSUB - LAG ))
[ "$CLOSED" -ge "$SKIP" ] || quit "닫힌 서브런 없음"

if [ "$(st_get run)" != "$RUN" ]; then
   MT=$(run_mthrsm "$RUN"); PIDS=$(run_pids "$RUN"); RAWD=$(run_rawdir "$RUN" || true); ST=$(run_start "$RUN")
   st_set run "$RUN"; st_set last_sub $(( SKIP - 1 )); st_set last_group -1; st_set mthrsm "$MT"
   st_set pids "$PIDS"; st_set rawdir "$RAWD"; st_set start "$ST"; st_set stall 0; st_set noprog 0
   #  ★ 이 런을 처음부터 다시 읽으므로 전에 쌓인 그 런의 줄을 먼저 지운다 (상태를 지웠거나 런이 왕복하면
   #    같은 서브런이 두 번 쌓여 율이 배가 된다 -- 2 라운드 리뷰 B1). 임시 파일 + mv
   for f in subruns.tsv groups.tsv; do
      [ -r "$WORK/$f" ] || continue
      awk -F'\t' -v R="$RUN" '$1 != R' "$WORK/$f" > "$WORK/$f.tmp.$$" 2>/dev/null && mv -f "$WORK/$f.tmp.$$" "$WORK/$f" 2>/dev/null
      rm -f "$WORK/$f.tmp.$$" 2>/dev/null
   done
   log "새 런 $RUN : MTHRSM $MT · 원시 ${RAWD:-?} · 시작 $( [ "${ST:-0}" -gt 0 ] && date -d @"$ST" '+%F %T')"
fi
MT=$(st_get mthrsm); PIDS=$(st_get pids); RAWD=$(st_get rawdir); ST=$(st_get start)
if [ ! -d "${RAWD:-/nonexistent}" ]; then RAWD=$(run_rawdir "$RUN" || true); st_set rawdir "$RAWD"; fi
[ -d "${RAWD:-/nonexistent}" ] || quit "원시 폴더 없음 (run $RUN)" "원시 폴더를 못 찾았다 (run $RUN, $RAW_ROOTS)"
LAST=$(st_get last_sub); is_int "$LAST" || LAST=$(( SKIP - 1 ))
FROM=$(( LAST + 1 )); TO=$CLOSED
[ $(( TO - FROM + 1 )) -gt "$MAXPER" ] && TO=$(( FROM + MAXPER - 1 ))
[ "$FROM" -le "$TO" ] || quit "새 서브런 없음 (마지막 $LAST, 닫힌 $CLOSED)"

#  추출 : 빠진 파일(MISSING · ZOMBIE) 앞에서 멈춘다. 같은 자리에서 STALL_MAX 회 막히면 빈 줄로 넘긴다
OUT=$(extract "$RUN" "$FROM" "$TO" "$RAWD" "$PIDS" "$MT")
[ -n "$OUT" ] || log "추출기 출력 없음 (run $RUN sub $FROM-$TO) -- ROOT 환경·매크로 컴파일을 볼 것 ($WORK/build)"
NEWLAST=$LAST; STOP=0
while IFS=$'\t' read -r kind sub rest; do
   [ -n "$kind" ] || continue
   case "$kind" in
      SUB)
         [ "$sub" -eq $(( NEWLAST + 1 )) ] 2>/dev/null || { STOP=1; break; }
         printf '%s\t%s\t%s\t%s\n' "$RUN" "$sub" "$rest" "$MT" >> "$WORK/subruns.tsv"
         NEWLAST=$sub ;;
      MISSING|ZOMBIE|NOTREE)
         [ "$sub" -eq $(( NEWLAST + 1 )) ] 2>/dev/null || { STOP=1; break; }
         stall=$(st_get stall); ss=${stall%%:*}; sc=${stall#*:}
         [ "$ss" = "$sub" ] && is_int "$sc" || sc=0
         if [ "$sc" -ge "$STALL_MAX" ]; then
            log "run $RUN sub $sub : $kind 가 $STALL_MAX 회째 -- 빈 서브런으로 넘긴다"
            printf '%s\t%s\t-1\t-1\t-1\t0\t0\t0\t0\t0\t0\t0\t0\t0\t0\t%s\n' "$RUN" "$sub" "$MT" >> "$WORK/subruns.tsv"
            NEWLAST=$sub; st_set stall 0
         else
            st_set stall "$sub:$(( sc + 1 ))"; log "run $RUN sub $sub : $kind -- 다음 회차에 다시 ($(( sc + 1 ))/$STALL_MAX)"
            STOP=1; break
         fi ;;
      BADPID) log "PID 목록이 이상하다 ($PIDS)"; STOP=1; break ;;
   esac
done <<< "$OUT"
[ "$NEWLAST" -gt "$LAST" ] && st_set last_sub "$NEWLAST"

#  진전 없음 : 읽을 서브런이 있는데 하나도 못 나갔다 (추출기 죽음 · ROOT 환경 · 파일 없음).
#  NOPROG_MAX 회차 연속이면 책임자에게 한 번 (faultwatch_stuck, 전문가 목록 아님). 풀리면 표식을 지운다
NP=$(st_get noprog); is_int "$NP" || NP=0
if [ "$NEWLAST" -gt "$LAST" ]; then
   if [ "$(st_get stuck_sent)" = 1 ]; then log "진전 회복 (run $RUN sub ..$NEWLAST)"; st_set stuck_sent 0; fi
   NP=0
else
   NP=$(( NP + 1 ))
   if [ "$NP" -ge "$NOPROG_MAX" ] && [ "$(st_get stuck_sent)" != 1 ]; then
      STUCKMSG="faultwatch 가 $NP 회차 연속 서브런을 못 읽었다 (run $RUN, 마지막 $LAST, 닫힌 $CLOSED) -- 감시가 멎어 있다"
      if [ "$DRY" -eq 1 ]; then echo "[DRY] 알림 faultwatch_stuck : $STUCKMSG"
      elif [ "$NONOTIFY" -eq 1 ]; then log "알림 생략(--no-notify) faultwatch_stuck : $STUCKMSG"
      elif [ -x "$NOTIFY" ]; then
         det="$WORK/detail.$$"
         { echo "$STUCKMSG"; echo; echo "추출기 stderr 끝 ($WORK/build/extract.log) :"; tail -20 "$WORK/build/extract.log" 2>/dev/null
           echo; echo "로그 끝 :"; tail -10 "$LOG" 2>/dev/null; } > "$det" 2>/dev/null
         "$NOTIFY" faultwatch_stuck --run "$RUN" --msg "$STUCKMSG" --detail-file "$det" >/dev/null 2>&1 9>&-
         log "알림 faultwatch_stuck (rc=$?)"; rm -f "$det"
      fi
      st_set stuck_sent 1
   fi
fi
st_set noprog "$NP"

#  다 찬 묶음
LG=$(st_get last_group); is_int "$LG" || LG=-1
G1=$(( (NEWLAST + 1) / GROUP - 1 ))
[ -r "$WORK/groups.tsv" ] || printf '%s\n' "$GHEAD" > "$WORK/groups.tsv"
NEWG=""
if [ "$G1" -gt "$LG" ]; then
   NEWG=$(group_rows "$WORK/subruns.tsv" "$RUN" $(( LG + 1 )) "$G1" "${ST:-0}")
   [ -n "$NEWG" ] && printf '%s\n' "$NEWG" >> "$WORK/groups.tsv"
   st_set last_group "$G1"
fi

#  알림 판정 (묶음 순서대로)
notify() {   # $1=사건 $2=내용
   local det="$WORK/detail.$$"
   { echo "런 $RUN · MTHRSM $MT · 묶음 = 서브런 $GROUP 개 · 원시 $RAWD"
     echo "문턱 : low(n<MTHRSM) $LOW_TAB · early(n<=5 이른 피크) $EARLY_TAB · late(뮤온 시각 밀림) $LATE_WARN:$LATE_ALARM  [M:경고:알람]"
     echo "정상 : m4 low 0 · early ~1.5 Hz · late ~0.8 %  /  m6 low ~0.002 · early ~0.001 Hz · late ~0.8 %"
     echo "고장(12-06 run 4475, m6) : low 9~54 Hz · early 4~25 Hz · late 17~28 %"
     echo; echo "최근 묶음 :"; grep -v '^#' "$WORK/groups.tsv" | tail -8 | pretty
     echo; echo "상태 : scripts/faultwatch.sh --status   · 손으로 : scripts/faultwatch.sh --run $RUN --from <S> --to <E>"; } > "$det" 2>/dev/null
   if [ "$DRY" -eq 1 ]; then
      echo "[DRY] 알림 $1 : $2"
   elif [ "$NONOTIFY" -eq 1 ]; then
      log "알림 생략(--no-notify) $1 : $2"
   elif [ -x "$NOTIFY" ]; then
      #  ★ 잠금 fd 9 를 닫고 부른다 -- 알림이 띄우는 알람 루프가 몇 시간 잠금을 쥐면 다음 회차가 전부 빠진다 (12-24)
      "$NOTIFY" "$1" --run "$RUN" --msg "$2" --detail-file "$det" >/dev/null 2>&1 9>&-
      log "알림 $1 : $2 (rc=$?)"
   else
      log "WARN 알림 스크립트가 없다 ($NOTIFY)"
   fi
   rm -f "$det"
   return 0
}
ACTIVE=$(st_get active); ACTIVE=${ACTIVE:-0}
CA=$(st_get consec_alarm); is_int "$CA" || CA=0
CO=$(st_get consec_ok); is_int "$CO" || CO=0
LASTAL=$(st_get last_alert); is_int "$LASTAL" || LASTAL=0
if [ -n "$NEWG" ]; then
   while IFS=$'\t' read -r r g s0 s1 gst d nev m low early late mu x1 x2 x3 x4 x5 level reason; do
      [ -n "$level" ] || continue
      case "$level" in
         NA) log "run $r 묶음 $g (sub $s0-$s1) NA : $reason"; continue ;;
         ALARM) CA=$(( CA + 1 )); CO=0 ;;
         WARN)  CA=0; CO=0 ;;
         OK)    CA=0; CO=$(( CO + 1 )) ;;
      esac
      [ "$level" != OK ] && log "run $r 묶음 $g (sub $s0-$s1, $gst) $level : $reason"
      if [ "$level" = ALARM ] && [ "$CA" -ge "$CONSEC" ]; then
         if [ "$ACTIVE" != 1 ]; then
            notify trigger_fault "트리거 다중도 고장 의심 -- 묶음 $CA 개 연속 ($gst 부터 무렵) : $reason"
            ACTIVE=1; LASTAL=$NOW; st_set since "$NOW"
         elif [ $(( NOW - LASTAL )) -ge $(( REALERT_H * 3600 )) ]; then
            notify trigger_fault "트리거 다중도 고장 계속 (since $(date -d @"$(st_get since)" '+%m-%d %H:%M' 2>/dev/null)) : $reason"
            LASTAL=$NOW
         fi
      fi
      if [ "$ACTIVE" = 1 ] && [ "$CO" -ge "$CONSEC" ]; then
         notify trigger_fault_resolved "트리거 지표가 정상으로 돌아왔다 -- OK 묶음 $CO 개 연속 ($gst)"
         ACTIVE=0
      fi
   done <<< "$NEWG"
fi
st_set active "$ACTIVE"; st_set consec_alarm "$CA"; st_set consec_ok "$CO"; st_set last_alert "$LASTAL"
[ "$STOP" -eq 1 ] && NOTE="run $RUN sub $(( NEWLAST + 1 )) 에서 멈춤" || NOTE="run $RUN sub ..$NEWLAST"
quit "$NOTE"
