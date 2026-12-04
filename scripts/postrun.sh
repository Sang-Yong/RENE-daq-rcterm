#!/usr/bin/env bash
# =====================================================================
#  postrun.sh - DAQ 수집 뒤에 붙는 merge + production 파이프라인 드라이버
#
#  DAQ_cup/production 의 merge_FADC_SADC_v3_5v.cc 와
#  production_from_merged_v3_5v.cc 를 그대로 호출한다.
#  물리 코드는 한 줄도 복제하지 않는다. 이 스크립트가 하는 일은 세 가지다:
#    1) 어떤 서브런을 처리해도 안전한지 판단하고 (수집 중인 파일은 건드리지 않음)
#    2) merge 를 직렬로 돌리며 SADC 위치 상태를 다음 서브런에 넘기고
#    3) production 을 병렬로 돌린다
#
#  왜 이렇게 나누는가 (실측 33,357 서브런, run 4238/4239/4240):
#      merge      28초  <- SADC 위치를 다음 서브런에 넘기므로 직렬일 수밖에 없다
#      production 15초  <- 서브런마다 완전 독립. 병렬 가능
#      합계       43초  <- 서브런 1개가 60초 분량이니 여유 28%
#  production 을 병렬로 빼면 임계경로가 merge 28초로 내려가 여유가 2.1배가 된다.
#  경합이 생기면 43초가 86초까지 늘어지는 것을 실측했으므로(run 4287),
#  이 여유는 선택이 아니라 필수다.
#
#  사용 :
#    postrun.sh --follow              수집을 뒤따라가며 계속 처리 (기본)
#    postrun.sh 4288                  run 4288 을 한 번만 처리
#    postrun.sh 4288 --from 100 --to 200
#    postrun.sh --follow --jobs 4 --lag 3
#
#  기존 로그 파일명을 그대로 쓰므로 production/Shell/audit_run.sh 가
#  이 스크립트의 결과에도 그대로 동작한다.
# =====================================================================
set -u

# ---- 기본값 ---------------------------------------------------------
PRODDIR=${POSTRUN_PRODDIR:-/home/frontend/DAQ/DAQ_cup/production}
LOGFALLBACK=${POSTRUN_LOG_FALLBACK:-}
# 수집이 로컬 NVMe 로 옮겨졌다(rcterm.params 의 rawdatadir = /Data_ssd).
# 끝난 런을 /data 와 /scratch 로 넘기는 것은 scripts/dataflow.sh 가 한다.
RAWROOT=${POSTRUN_RAWROOT:-/Data_ssd/RAW}
# 산출물(Merged/PRD)을 RAW 와 다른 저장소에 두고 싶을 때. 비우면 RAW 안에 만든다.
#  병목이 NFS I/O 이므로 로컬 디스크를 지정하면 눈에 띄게 빨라진다(실측 41초 -> 28초).
#  RAW 쪽에는 심볼릭 링크를 걸어 두므로 매크로와 기존 도구는 경로를 그대로 쓴다.
OUTROOT=${POSTRUN_OUTROOT:-}
OUTROOT_WARN=0                 # --outroot 는 폐기됐다. 쓰면 알린다
HB=${POSTRUN_HEARTBEAT:-/Data/LOG/rcterm.hb}
JOBS=3                 # production 동시 실행 개수
# 기록 중인 서브런에서 몇 개 뒤까지만 손대는가.
#  3 = 실시간 수집보다 약 3분 뒤에서 따라간다(서브런 1개 = 1분).
#  이 여유가 필요한 이유:
#   - heartbeat 의 subrun 은 '지금 기록 중인' 파일이다. 그 파일은 아직 안 닫혔다.
#   - NFS 서버 시계가 로컬보다 약 28초 앞선다(실측). mtime 만으로는 완료를 못 믿는다.
#   - merger/DAQ 가 파일을 닫고 flush 하는 시간이 필요하다.
LAG=3
POLL=20                # --follow 에서 heartbeat 확인 주기 [초]
ROTEVERY=15            # 몇 주기마다 로그 폴더 상한을 볼지 (15 x 20초 = 5분)
NICE=10                # 수집을 방해하지 않도록 낮은 우선순위
MAXRETRY=2             # 좀비 파일 재시도 (원본은 5회 x 60초 = 5분 낭비)
RETRY_WAIT=10
# --outroot(로컬 디스크)에 최근 몇 개 런의 산출물을 남길지. 0 = 정리하지 않음.
#  로컬은 빠르지만 좁다 — 런당 산출물이 217 GB 이고 여유가 1.5 TB 라 약 7일이면 찬다.
#  끝나고 검증된 런은 RAW 트리(NFS)로 되돌린다.
KEEPLOCAL=0
RUNARG=""; FOLLOW=0; FROM=-1; TO=-1; DRYRUN=0; ONCE=0; ARCHNOW=0; NORSYNC=0
# 늦게 쓰인 SADC 를 얼마나 기다릴지 [분] (2026-12-04).
#  동굴 1.3 Hz 런에서는 CUPDAQ 의 SADC 읽기 잠이 상한 없이 늘어 SADC 사건이 트리거 뒤
#  최대 약 17 분(서브런 16 개) 늦게 파일에 쓰였다 (run 4470, 24 h 째 읽기 간격 410 s).
#  수집 중인 런에서 merge 가 'final SADC > max' 로 끝나면 그 결과를 버리고 기다렸다 다시 한다.
#  이만큼 기다려도 안 오면 그때의 max 로 받아들이고 빠진 사건 수를 로그에 남긴다.
#  60 분 = 24 h 런의 최대 실측 지연 17 분의 3.5 배. 런이 길어지면 지연은 √t 로 는다.
LATEWAIT=60
PGREP=${POSTRUN_PGREP:-pgrep}   # 수집이 끝났는지(daq·tcb·merger) -- pgrep -x 만 쓴다
DIR=$(cd "$(dirname "$0")/.." && pwd)
# 운영에서 lag · late-wait 를 한 자리에서 바꾸는 곳. CLI 가 이긴다. 없으면 기본값
PARAMS=${POSTRUN_PARAMS:-$DIR/config/postrun.params}
for (( _i = 1; _i <= $#; _i++ )); do
   if [ "${!_i}" = "--params" ]; then _j=$(( _i + 1 )); PARAMS=${!_j:-$PARAMS}; fi
done
if [ -r "$PARAMS" ]; then
   while IFS= read -r _line || [ -n "$_line" ]; do
      _line=${_line%%#*}
      case "$_line" in *=*) ;; *) continue ;; esac
      _k=$(printf '%s' "${_line%%=*}" | tr -d ' \t' | tr 'A-Z-' 'a-z_')
      _v=$(printf '%s' "${_line#*=}" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
      case "$_v" in ''|*[!0-9]*) continue ;; esac        # 숫자만 받는다
      case "$_k" in
         lag)            LAG=$_v ;;
         late_wait_min)  LATEWAIT=$_v ;;
         jobs)           JOBS=$_v ;;
         poll)           POLL=$_v ;;
      esac
   done < "$PARAMS"
fi

usage() {
   cat <<EOF
postrun.sh - DAQ 수집 뒤에 붙는 merge + production 파이프라인 드라이버

  DAQ_cup/production 의 merge_FADC_SADC_v3_5v.cc 와
  production_from_merged_v3_5v.cc 를 그대로 호출한다. 물리 코드는 복제하지 않는다.
  merge 는 직렬(SADC 위치를 다음 서브런에 넘겨야 한다), production 은 병렬.

사용
  postrun.sh --follow                 수집을 뒤따라가며 계속 처리
  postrun.sh 4288                     run 4288 을 한 번만 처리
  postrun.sh 4288 --from 100 --to 200
  postrun.sh --once --dry-run         지금 무엇을 처리할지만 확인

옵션
  --follow            heartbeat 를 읽어 수집을 뒤따라가며 계속 처리
  --once              --follow 없이 한 바퀴만 (추적 모드의 1회 실행)
  --jobs N            production 병렬 개수                (${JOBS})
  --lag N             기록 중인 서브런에서 N 개 뒤까지만  (${LAG})
                      3 이면 실시간 수집보다 약 3분 뒤를 따라간다
  --poll SEC          heartbeat 확인 주기                 (${POLL})
  --nice N            처리 프로세스 nice 값               (${NICE})
  --from N --to N     서브런 범위 지정 (일회 처리용)
  --max-retry N       좀비 파일 재시도 횟수               (${MAXRETRY})
  --late-wait MIN     수집 중인 런에서 늦게 쓰인 SADC 를 기다리는 상한 [분] (${LATEWAIT})
                      merge 가 'final SADC > max' 로 끝나면 그 결과를 버리고 기다렸다
                      다시 한다. 상한을 넘으면 그때의 max 로 받아들이고 빠진 수를 남긴다
  --params FILE       lag · late_wait_min · jobs · poll 을 읽는다 (CLI 가 이긴다)
                      (기본 : <저장소>/config/postrun.params, 없으면 기본값)
  --prod-dir DIR      production 트리                     (${PRODDIR})
  --log-fallback DIR  carry 를 못 찾으면 여기도 본다. 로그 디렉터리를 갈아끼운
                      뒤 그 이전 런을 재처리할 때 쓴다 (기본 : 안 봄)
  --rawroot DIR       RAW 상위 디렉터리                   (${RAWROOT})
  --outroot DIR       ★폐기됨★ Merged/PRD 를 여기에 두고 RAW 에는 심볼릭 링크를 건다.
                      병목이 NFS 이므로 로컬 디스크를 주면 빨라진다
                      (예: --outroot /Data_ssd/RAW)
  --keep-local N      --outroot 에 최근 N 개 런만 남기고 나머지 산출물을
                      RAW 트리로 되돌린다. 0 = 정리하지 않음        (${KEEPLOCAL})
                      완료·검증된 런만, 수집 중이 아닐 때만 옮긴다
  --archive-now       정리만 한 번 수행하고 끝낸다 (처리는 하지 않음)
                      수백 GB 를 옮기므로 시간이 걸린다. ionice 로 우선순위를
                      낮출 때 -c3(유휴)까지 내리면 후처리에 밀려 굶는다.
                      낮추려면 -c2 -n7 정도가 적당하다
  --no-rsync          rsync 대신 mv 로 옮긴다 (기본은 rsync 가 있으면 rsync)
  --heartbeat FILE    rcterm heartbeat                    (${HB})
  --dry-run           무엇을 할지만 출력
  -h, --help
EOF
}

while [ $# -gt 0 ]; do
   case "$1" in
      --follow)     FOLLOW=1; shift ;;
      --once)       ONCE=1; shift ;;
      --jobs)       JOBS=$2; shift 2 ;;
      --lag)        LAG=$2; shift 2 ;;
      --poll)       POLL=$2; shift 2 ;;
      --nice)       NICE=$2; shift 2 ;;
      --from)       FROM=$2; shift 2 ;;
      --to)         TO=$2; shift 2 ;;
      --max-retry)  MAXRETRY=$2; shift 2 ;;
      --late-wait)  LATEWAIT=$2; shift 2 ;;
      --params)     shift 2 ;;
      --prod-dir)   PRODDIR=$2; shift 2 ;;
      --log-fallback) LOGFALLBACK=$2; shift 2 ;;
      --rawroot)    RAWROOT=$2; shift 2 ;;
      --outroot)    OUTROOT=$2; OUTROOT_WARN=1; shift 2 ;;
      --keep-local) KEEPLOCAL=$2; shift 2 ;;
      --archive-now) ARCHNOW=1; shift ;;
      --no-rsync)   NORSYNC=1; shift ;;
      --heartbeat)  HB=$2; shift 2 ;;
      --dry-run)    DRYRUN=1; shift ;;
      -h|--help)    usage; exit 0 ;;
      -*)           echo "unknown option : $1" >&2; usage; exit 1 ;;
      *)            RUNARG=$1; shift ;;
   esac
done

# 산출물 이동에 rsync 를 쓴다. 없으면 mv 로 떨어진다(--no-rsync 로 강제 가능).
USE_RSYNC=0
if [ "${NORSYNC:-0}" -eq 0 ] && command -v rsync >/dev/null 2>&1; then USE_RSYNC=1; fi

CODEDIR=$PRODDIR/Code
SHELLDIR=$PRODDIR/Shell
LOGDIR=$PRODDIR/LOG                 # 로그 루트. 껍데기는 여기 평면에 쓴다
MERGEDIR=$LOGDIR/Merge_log          # merge 로그는 종류별 폴더에 (§11.103)

# ---------------------------------------------------------------------
#  DAQ 의 TCB 로그를 찾는다. production 매크로가 읽는 Run<런>_DLY_THR.log 를
#  이것으로 만든다.
#
#  ★ 2026-09-01 에 고쳤다. 예전에는 `$RAWROOT/../LOG/TCB_<런>.log` 한 자리만
#    봤는데, §11.103 에서 DAQ 로그를 `<로그루트>/RAW_log/` 로 옮긴 뒤로 그 자리에
#    아무것도 없다. 그래서 옛 런을 재처리하면 DLY_THR 이 안 만들어지고
#    production 이 런 전체에 걸쳐 2초 만에 실패한다 -- merge 는 멀쩡히 되므로
#    원인이 잘 보이지 않는다. run 4241~4246 · 4280 이 그렇게 막혀 있었다 (§11.139).
# ---------------------------------------------------------------------
find_tcblog() {          # run_pad  ->  경로를 낸다. 못 찾으면 rc=1
   #  ★ `local rp=$1 base="TCB_${rp}.log"` 로 한 줄에 쓰면 안 된다.
   #    bash 는 local 의 낱말을 assignment 전에 전부 전개하므로 base 가
   #    'TCB_.log' 가 된다. 2026-09-01 에 시험에서 잡았다.
   local rp=$1
   local base="TCB_${rp}.log" d
   [ -r "$LOGDIR/RAW_log/$base" ] && { echo "$LOGDIR/RAW_log/$base"; return 0; }
   for d in $(ls -dU "$LOGDIR/RAW_log".old* 2>/dev/null | sort -r); do
      [ -r "$d/$base" ] && { echo "$d/$base"; return 0; }
   done
   [ -r "$LOGDIR/$base" ]         && { echo "$LOGDIR/$base"; return 0; }
   [ -r "$RAWROOT/../LOG/$base" ] && { echo "$RAWROOT/../LOG/$base"; return 0; }
   [ -r "/Data_ssd/LOG/$base" ]   && { echo "/Data_ssd/LOG/$base"; return 0; }
   return 1
}
LOGROTATE=${POSTRUN_LOGROTATE:-$(dirname "$0")/logrotate-daq.sh}
# carry 를 '믿을 수 있는가' 로 가려 읽는 공통 함수 (runcheck · tailfinish 와 같은 규칙)
# shellcheck source=merge-carry-lib.sh
. "$(dirname "$0")/merge-carry-lib.sh" || { echo "merge-carry-lib.sh 를 읽지 못했다" >&2; exit 1; }

#  직전 서브런의 merge 로그를 찾는다.
#  ★ 못 찾으면 호출자가 carry 를 0 으로 초기화하는데, 그러면 개수는 맞아도
#    내용이 조용히 부족할 수 있다 (CLAUDE.md §11.68). 로그 디렉터리를 새것으로
#    갈아끼운 뒤에는 그 이전 런의 로그가 옛 디렉터리에 남으므로 거기까지 본다.
find_prevlog() {          # run_num subrun  ->  경로를 낸다. 없으면 rc=1
   local base f d
   #  ★ 옛 런은 매크로 판이 달라 로그 이름에 _v3_5v 가 없다 (§11.107).
   #    4240 은 새 이름, 4138·4219·4221·4224 는 옛 이름이다. 둘 다 본다 —
   #    안에 담긴 carry 세 줄(final SADC / SADC_evt / before_SADC_trgnum)은 같다
   for base in "log_merge_FADC_SADC_v3_5v_run${1}_subrun${2}.txt" \
               "log_merge_FADC_SADC_run${1}_subrun${2}.txt"; do
      f="$MERGEDIR/$base";        [ -f "$f" ] && { echo "$f"; return 0; }
      #  상한에 이르러 빼낸 폴더들. 최신 번호부터 본다 (§11.103)
      for d in $(ls -dU "$MERGEDIR".old* 2>/dev/null | sort -r); do
         [ -f "$d/$base" ] && { echo "$d/$base"; return 0; }
      done
      f="$LOGDIR/$base";          [ -f "$f" ] && { echo "$f"; return 0; }   # 옛 평면 배치
      [ -n "$LOGFALLBACK" ] && [ -f "$LOGFALLBACK/$base" ] && { echo "$LOGFALLBACK/$base"; return 0; }
   done
   return 1
}

#  로그 폴더가 상한에 이르렀는지 보고, 이르렀으면 폴더째 빼낸다.
#  ★ 한 폴더에 계속 쌓으면 디렉터리 자신이 상한다 (§11.101)
log_rotate_check() {
   [ -x "$LOGROTATE" ] || return 0
   "$LOGROTATE" --root "$LOGDIR" --rotate -q 2>&1 | while IFS= read -r l; do
      [ -n "$l" ] && log "$l"
   done
   return 0
}

#  끝난 런의 DAQ 로그를 RAW_log 로. 수집 중인 런은 건드리지 않는다
log_collect_raw() {
   [ -x "$LOGROTATE" ] || return 0
   "$LOGROTATE" --root "$LOGDIR" --collect-raw --heartbeat "$HB" -q 2>&1 | while IFS= read -r l; do
      [ -n "$l" ] && log "$l"
   done
   return 0
}
MERGE_MACRO=merge_FADC_SADC_v3_5v.cc
PROD_SCRIPT=production_from_merged_v3_5v.sh

# 색상 코드는 원본 merge_FADC_SADC_v3_5v.sh 와 동일하게 맞춘다.
C_R='\033[1;31m'; C_G='\033[1;32m'; C_Y='\033[1;33m'
C_C='\033[1;36m'; C_P='\033[1;35m'; C_0='\033[0m'

ts()   { date '+%Y-%m-%d %H:%M:%S'; }
say()  { printf '%b\n' "$*"; }                       # 배너 (시각 없음)
sayt() { printf '[%s] %b\n' "$(ts)" "$*"; }          # 시각이 붙는 줄
log()  { sayt "$*"; }
die()  { sayt "${C_R}[FATAL ERROR]${C_0} $*"; exit 1; }

# 원본의 [Data Dashboard] / [Pre-Check] 블록. 런마다 한 번만 찍는다.
dashboard() {            # run_num data_dir run_pad from to
   local rn=$1 dd=$2 rp=$3 from=$4 to=$5 fc sc maxs empty n s f
   fc=$(find "$dd" -maxdepth 1 -name 'FADC*.root.*' 2>/dev/null | wc -l)
   sc=$(find "$dd" -maxdepth 1 -name 'SADC*.root.*' 2>/dev/null | wc -l)
   maxs=$(( fc - 1 )); [ "$maxs" -lt 0 ] && maxs=0
   say ""
   say "${C_C}==========================================================${C_0}"
   say "${C_C} [Data Dashboard] Scanning storage for Run ${rn}...${C_0}"
   say "  > 발견된 FADC 서브런 파일 : ${C_G}${fc} 개${C_0}"
   say "  > 발견된 SADC 서브런 파일 : ${C_G}${sc} 개${C_0}"
   say "  > Max 서브런 번호 (Max #) : ${C_Y}${maxs}${C_0}"
   [ "$fc" != "$sc" ] && \
      say "  ${C_R}[!] 주의: FADC와 SADC 파일 개수가 다릅니다! 데이터 누락 의심.${C_0}"
   say "${C_C}==========================================================${C_0}"
   say "${C_C} [Pre-Check] Checking for 0-byte (broken) files... (subrun ${from}..${to})${C_0}"
   #  ★ 0바이트 점검은 **이번에 처리할 범위만** 본다. 런 전체에 걸면
   #     -type f 와 -size 0 이 파일마다 stat 을 걸어, /scratch 의 100 Mb NFS
   #     에서는 그것만으로 몇 분~십수 분이 된다(CLAUDE.md §11.5 와 같은 함정).
   #     실측 run 4239, 26,040 파일 :
   #        find -maxdepth 1 -name 'FADC*.root.*'              0.40 초
   #        find -maxdepth 1 -type f -name '*.root.*' -size 0  300 초에도 안 끝남
   #     위 개수 세기 두 줄은 -name 뿐이라 stat 이 없고 그래서 싸다.
   #     읽을 파일만 보면 되고, 그 수는 어차피 처리할 서브런 수와 같다.
   empty=""
   n=$from
   while [ "$n" -le "$to" ]; do
      s=$(printf '%05d' "$n")
      for f in "$dd/FADC_$rp.root.$s" "$dd/SADC_$rp.root.$s"; do
         if [ -e "$f" ] && [ ! -s "$f" ]; then empty="$empty$f"$'\n'; fi
      done
      n=$(( n + 1 ))
   done
   empty=${empty%$'\n'}
   if [ -n "$empty" ]; then
      say "${C_Y} [WARNING] 0-byte (손상) 파일 발견됨!${C_0}"
      say "${C_Y}${empty}${C_0}"
   else
      say "${C_G} [Pre-Check] 0-byte 파일 없음. 양호.${C_0}"
   fi
   say "${C_C}==========================================================${C_0}"
}

# ---- 사전 점검 ------------------------------------------------------
#  --outroot 는 폐기됐다. 조용히 되살아나면 심볼릭 링크가 다시 생긴다.
if [ "$OUTROOT_WARN" -eq 1 ]; then
   log "${C_Y}[DEPRECATED]${C_0} --outroot 는 폐기된 옵션이다 (2026-08-19)."
   log "${C_Y}   RAW/Merged/PRD/PNG 는 전부 /Data_ssd 에 두고, 경희대 백업과 체크섬"
   log "   대조가 끝난 뒤에 scripts/relocate-run.sh 로 /scratch 로 옮긴다."
   log "   --outroot 를 주면 RAW 트리에 심볼릭 링크가 생겨 그 흐름이 깨진다.${C_0}"
fi

[ -d "$CODEDIR" ]  || die "Code 디렉터리 없음 : $CODEDIR"
[ -d "$SHELLDIR" ] || die "Shell 디렉터리 없음 : $SHELLDIR"
[ -f "$CODEDIR/$MERGE_MACRO" ]   || die "매크로 없음 : $CODEDIR/$MERGE_MACRO"
[ -x "$SHELLDIR/$PROD_SCRIPT" ]  || die "production 스크립트 없음 : $SHELLDIR/$PROD_SCRIPT"
mkdir -p "$LOGDIR" "$MERGEDIR" 2>/dev/null || true
[ -d "$LOGDIR" ] || die "LOG 디렉터리 없음 : $LOGDIR"
[ -d "$MERGEDIR" ] || die "merge 로그 디렉터리를 만들 수 없다 : $MERGEDIR"

# ROOT 환경. 이미 잡혀 있으면 건드리지 않는다.
#  ★ set -u 를 잠시 끈다. cupdaq_env.sh 는 ${LD_LIBRARY_PATH} 를 기본값 없이 읽어,
#    PATH 에 root 가 있는데 LD_LIBRARY_PATH 가 없는 환경(crontab 의 PATH=/usr/local/bin:...)에서
#    set -u 셸을 그 자리에서 죽인다. tailfinish 일꾼이 그렇게 한 달 동안 말없이 죽었다 (2026-12-04)
set +u
if ! command -v root >/dev/null 2>&1 || [ -z "${ROOTSYS:-}" ]; then
   [ -f /usr/local/bin/thisroot.sh ] && . /usr/local/bin/thisroot.sh
fi
if [ -z "${ONLDAQ_DIR:-}" ] && [ -z "${NKHOME:-}" ] && [ -f /home/frontend/DAQ/DAQ_cup/cupdaq_env.sh ]; then
   . /home/frontend/DAQ/DAQ_cup/cupdaq_env.sh
fi
set -u
command -v root >/dev/null 2>&1 || die "root 를 찾을 수 없다. thisroot.sh 를 source 할 것"

# ---- heartbeat ------------------------------------------------------
hb_field() { [ -r "$HB" ] && grep -m1 "^$1=" "$HB" 2>/dev/null | cut -d= -f2- ; }
#  DAQ 실행 파일이 아직 살아 있는가. ★ pgrep -f 금지 -- 저장소 경로에 rcterm 이 들어 있다 (§10)
daq_alive() { local p; for p in daq tcb merger; do "$PGREP" -x "$p" >/dev/null 2>&1 && return 0; done; return 1; }
hb_age()   { local t; t=$(hb_field time); [ -n "$t" ] && echo $(( $(date +%s) - t )) || echo 999999; }

# ---- 서브런 상태 ----------------------------------------------------
pad6() { printf '%06d' "$1"; }
pad5() { printf '%05d' "$1"; }

# 서브런이 끝났는지 판정.
#
#  원본은 로그 두 개를 grep 한다(merge 로그의 final..., production 로그의 SUCCESS).
#  그런데 /scratch/LOG 에는 로그가 7만 개가 넘게 쌓여 있고 NFS 위에 있어서,
#  **400 서브런을 훑는 데 5분이 넘게 걸리는 것을 실측했다.** 재개 지점을 찾으려고
#  수백 번 grep 하면 스크립트가 시작조차 못 한다.
#
#  그래서 산출물 파일 stat 으로 판정한다. production_from_merged_v3_5v.sh 는
#  ROOT 종료코드가 0 이고 PRD 파일이 비어있지 않을 때만 SUCCESS 를 찍으므로,
#  'PRD 파일이 존재하고 크기가 0 이 아니다' 는 그 SUCCESS 와 같은 뜻이다.
#  MERGED 는 그보다 앞 단계이니 함께 확인한다. open+read 없이 stat 만 하므로
#  grep 대비 수십 배 빠르다.
subrun_done() {          # run_num subrun
   local rn=$1 n=$2 rp
   rp=$(printf '%06d' "$rn")
   local merged prd
   merged=$(printf '%s/%s/Merged/MERGED_%06d.root.%05d' "$RAWROOT" "$rp" "$rn" "$n")
   prd=$(printf    '%s/%s/PRD/PRD_%06d.%05d.root'       "$RAWROOT" "$rp" "$rn" "$n")
   [ -s "$merged" ] || return 1
   [ -s "$prd" ]    || return 1
   return 0
}

# merge 매크로가 다음 서브런에 넘기라고 찍어 주는 SADC 위치
ST_SADC=0; ST_EVT=0; ST_TRG=0
NEXT_RUN=""; NEXT_SUB=-1        # 추적 모드에서 재스캔을 피하기 위한 진행 지점
DASH_RUN=""                     # [Data Dashboard] 를 이미 찍은 런
CUR_ACTIVE=0                    # 지금 처리하는 런이 수집 중인가 (run_once 가 정한다)
# 늦은 SADC 를 기다리는 중인 서브런 (수집 중인 런에서만)
DEFER_KEY=""; DEFER_MAX=-1; DEFER_T0=0; DEFER_N=0
# ★ 기다림은 서브런 자신의 나이로 잰다 = 지금 − 그 서브런 FADC 파일의 mtime (subrun_age).
#  예전(d7dec85)에는 상한을 한 번 넘기면 시계를 다음 서브런들과 나눠 써서, 회복 뒤 정상으로 늦게
#  오는 서브런까지 두 번째 시도에 곧바로 받아들였다 (검토 1 회전, 재현 24/120). 나이로 재면
#   - SADC 가 멎으면 뒤 서브런도 이미 늙었으므로 저절로 따라잡고 (수집보다 late-wait 만큼 뒤에서 걷는다)
#   - 회복 뒤 갓 쓰인 서브런은 다시 온전히 기다리며
#   - postrun 을 다시 띄워도 (--once · 수동 포함) 시계가 이어진다
#  FADC 파일을 stat 하지 못하면 그 서브런만의 메모리 시계(DEFER_T0)로 물러난다.
# 열리지 않는 SADC 파일 (닫힌 런). 그 앞까지만 merge 한다
ZCAP_RUN=""; ZCAP=-1

#  서브런 n 에 쓸 carry 를 ST_* 에 넣는다. 부풀린 final 은 절대 쓰지 않는다 (merge-carry-lib.sh)
carry_for() {            # run_num subrun
   local rn=$1 n=$2 rc
   mc_trusted_carry "$rn" "$n" find_prevlog; rc=$?
   case $rc in
      0) ST_SADC=$MC_S; ST_EVT=$MC_E; ST_TRG=$MC_T
         case "$MC_FROM" in *건너뜀*) log "  ${C_Y}carry${C_0} sub=$n : $MC_FROM -> ($ST_SADC,$ST_EVT,$ST_TRG)" ;; esac ;;
      3) ST_SADC=$MC_S; ST_EVT=$MC_E; ST_TRG=$MC_T
         log "  ${C_Y}carry${C_0} sub=$n : $MC_FROM" ;;
      *) ST_SADC=$n; ST_EVT=0; ST_TRG=0
         log "  ${C_Y}직전 로그 없음 -> SADC 상태를 $n 부터 새로 시작${C_0}" ;;
   esac
}

# 현재 파일 개수 기준 마지막 서브런 번호
max_file_index() {       # run_pad [FADC|SADC]
   local d="$RAWROOT/$1" last
   last=$(find "$d" -maxdepth 1 -name "${2:-FADC}_*.root.*" -printf '%f\n' 2>/dev/null \
          | sed 's/.*\.//' | sort -n | tail -1)
   [ -n "$last" ] && echo $((10#$last)) || echo -1
}

# 산출물 디렉터리 준비.
#  --outroot 가 있으면 거기에 만들고 RAW 쪽에는 심볼릭 링크를 건다.
#  매크로는 "$DataDir/Merged/..." 를 그대로 쓰므로 코드를 고칠 필요가 없고,
#  audit_run.sh 같은 기존 도구도 경로가 그대로다.
#
#  ★ --outroot 는 폐기됐다. 쓰지 말 것. (2026-08-19)
#     이것이 있었던 이유는 오직 하나 — 예전에는 RAW 가 /scratch 에 있어서
#     산출물만이라도 로컬 NVMe 에 만들려 했기 때문이다(서브런당 41.0 -> 27.7초,
#     CLAUDE.md §5.8). 매크로가 "$DataDir/Merged/..." 를 경로로 박아 쓰므로
#     매크로를 고치지 않으려고 기대하는 자리에 링크를 걸었다.
#
#     2026-08-17 (§11.13) 부터 수집 자체가 /Data_ssd 로 오면서 그 이유가
#     사라졌다. 지금 설계는 이렇다 :
#         /Data_ssd 에서 수집하고 후처리한다 (RAW · Merged · PRD · PNG 전부)
#            -> 경희대 백업, 체크섬 대조
#               -> 대조를 통과한 것만 /scratch 로 옮긴다
#     어느 단계에도 심볼릭 링크가 낄 자리가 없다.
ensure_outdirs() {       # data_dir run_pad
   local dd=$1 rp=$2 sub
   # dry-run 은 파일시스템을 건드리지 않는다. 예전에는 여기서 빈 디렉터리를
   # 만들어 두어, 나중에 정리 기능이 그것을 '미완료 런'으로 보고했다.
   [ "$DRYRUN" -eq 1 ] && return 0
   mkdir -p "$dd/PNG" 2>/dev/null
   for sub in Merged PRD; do
      if [ -z "$OUTROOT" ]; then
         mkdir -p "$dd/$sub" 2>/dev/null
         continue
      fi
      mkdir -p "$OUTROOT/$rp/$sub" 2>/dev/null
      if [ -L "$dd/$sub" ]; then
         :                                    # 이미 링크. 그대로 둔다
      elif [ -d "$dd/$sub" ]; then
         # 실제 디렉터리가 이미 있다. 데이터를 임의로 옮기지 않고 알리기만 한다.
         log "${C_Y}[WARN]${C_0} $dd/$sub 이 실제 디렉터리다. --outroot 를 적용하려면"
         log "        먼저 mv 로 옮기고 심볼릭 링크를 걸 것 (docs/POSTRUN.md 참조)"
      else
         ln -s "$OUTROOT/$rp/$sub" "$dd/$sub" && \
            log "  $sub -> $OUTROOT/$rp/$sub (심볼릭 링크 생성)"
      fi
   done
}

# =====================================================================
#  산출물 정리 — 로컬 디스크(--outroot)에서 RAW 트리로 되돌린다
#
#  물리 데이터를 옮기는 작업이므로 다음 조건을 모두 만족할 때만 손댄다.
#   1) --outroot 와 --keep-local 이 둘 다 설정돼 있다
#   2) 그 런이 수집 중이 아니다 (heartbeat 의 run 과 다르다)
#   3) 처리가 완료됐다 — PRD 개수 == FADC 개수 이고 0 이 아니다
#   4) RAW 쪽이 심볼릭 링크다 (이미 실제 디렉터리면 건드릴 것이 없다)
#   5) 목적지에 충분한 여유가 있다
#
#  옮기는 방법 : 파일 단위 mv 로 임시 디렉터리에 모은 뒤, 개수를 확인하고
#  링크를 치우고 이름을 바꾼다. mv 는 파일마다 복사 후 원본을 지우므로
#  중간에 끊겨도 파일이 사라지는 구간이 없고, 다시 실행하면 이어서 된다.
# =====================================================================
archive_one() {          # run_num  ->  0 정리함 / 1 건너뜀
   local rn=$1 rp sub src dst tmp n_src n_dst need avail
   rp=$(pad6 "$rn")
   local raw="$RAWROOT/$rp"
   local out="$OUTROOT/$rp"

   [ -d "$out" ] || return 1

   # (2) 수집 중인 런은 손대지 않는다
   local hbrun; hbrun=$(hb_field run)
   if [ -n "$hbrun" ] && [ "$hbrun" = "$rn" ] && [ "$(hb_age)" -lt 120 ]; then
      return 1
   fi

   # 파일이 하나도 없는 껍데기면 조용히 치운다 (예전 dry-run 이 남긴 것 등)
   if [ -z "$(find "$out" -type f -print -quit 2>/dev/null)" ]; then
      [ "$DRYRUN" -eq 1 ] || { rmdir "$out"/* "$out" 2>/dev/null; }
      return 1
   fi

   # (3) 완료 확인. 하나라도 모자라면 아직 옮길 때가 아니다.
   #  중단된 정리를 다시 돌릴 때를 위해 staging(.arch_PRD)에 이미 옮겨진 것도
   #  함께 센다. 로컬만 세면 중간에 끊긴 정리는 '미완료'로 판정되어
   #  영영 재개할 수 없다(실측으로 겪었다).
   local n_fadc n_prd
   n_fadc=$(find "$raw" -maxdepth 1 -name 'FADC_*.root.*' 2>/dev/null | wc -l)
   n_prd=$( { ls "$out/PRD"/*.root 2>/dev/null; ls "$raw/.arch_PRD"/*.root 2>/dev/null; } \
            | sed 's#.*/##' | sort -u | wc -l )
   if [ "$n_fadc" -eq 0 ] || [ "$n_prd" -ne "$n_fadc" ]; then
      log "${C_Y}[정리 보류]${C_0} run=$rn 미완료 (FADC $n_fadc / PRD $n_prd)"
      return 1
   fi

   # (5) 여유 공간
   need=$(du -s -BM "$out" 2>/dev/null | cut -f1 | tr -dc '0-9')
   avail=$(df --output=avail -BM "$raw" 2>/dev/null | tail -1 | tr -dc '0-9')
   if [ -n "$need" ] && [ -n "$avail" ] && [ "$avail" -lt "$((need + 10240))" ]; then
      log "${C_R}[정리 중단]${C_0} run=$rn 목적지 여유 부족 (필요 ${need}M / 여유 ${avail}M)"
      return 1
   fi

   log "${C_C}[정리]${C_0} run=$rn 산출물을 $raw 로 되돌린다 (약 $((need/1024)) GB)"
   [ "$DRYRUN" -eq 1 ] && { log "  ${C_C}[DRY]${C_0} mv $out/{Merged,PRD} -> $raw/"; return 0; }

   for sub in Merged PRD; do
      src="$out/$sub"; dst="$raw/$sub"; tmp="$raw/.arch_$sub"
      [ -d "$src" ] || continue
      # (4) RAW 쪽이 심볼릭 링크가 아니면 이미 실제 데이터가 있다는 뜻이다. 덮지 않는다.
      if [ -e "$dst" ] && [ ! -L "$dst" ]; then
         log "${C_Y}  $dst 이 실제 디렉터리다. 건너뛴다${C_0}"
         continue
      fi
      mkdir -p "$tmp" || { log "${C_R}  $tmp 생성 실패${C_0}"; return 1; }

      n_src=$(ls -1 "$src" 2>/dev/null | wc -l)

      if [ "$USE_RSYNC" -eq 1 ]; then
         # rsync 는 임시 이름(.파일명.XXXXXX)으로 받아 다 받은 뒤에 최종 이름으로
         # rename 한다. 그래서 중간에 끊겨도 **잘린 파일이 최종 이름을 차지하는
         # 일이 없다.** 파일마다 전송 후 체크섬을 검증하고, 통과한 것만
         # --remove-source-files 로 원본을 지운다. 다시 실행하면 크기·시각이
         # 다른 것만 골라 재전송하므로, 예전에 mv 로 옮기다 남은 잘린 파일도
         # 알아서 고쳐진다.
         rsync -a --remove-source-files --info=progress2 "$src"/ "$tmp"/ 2>&1 \
            | tail -1 | sed 's/^/    /'
      else
         # rsync 가 없을 때의 대안. mv 는 최종 이름으로 바로 쓰므로 끊기면
         # 잘린 파일이 남을 수 있어, 양쪽에 다 있는 파일을 끊긴 복사로 보고 버린다.
         local f b dropped=0
         for f in "$tmp"/*; do
            [ -f "$f" ] || continue
            b=$(basename "$f")
            if [ -f "$src/$b" ]; then rm -f "$f"; dropped=$((dropped+1)); fi
         done
         [ "$dropped" -gt 0 ] && log "  ${C_Y}끊긴 복사 $dropped 개를 버리고 다시 옮긴다${C_0}"
         find "$src" -maxdepth 1 -type f -exec mv -n -t "$tmp" {} + 2>/dev/null
      fi
      n_dst=$(ls -1 "$tmp" 2>/dev/null | wc -l)
      if [ "$n_dst" -lt "$n_src" ]; then
         log "${C_R}  $sub 이동 불완전 ($n_dst / $n_src). 링크를 그대로 둔다${C_0}"
         return 1
      fi
      rmdir "$src" 2>/dev/null
      rm -f "$dst"                       # 심볼릭 링크 제거
      mv "$tmp" "$dst"                   # 같은 파일시스템이라 원자적
      log "  ${C_G}$sub${C_0} $n_dst 개 이동 완료"
   done

   rmdir "$out" 2>/dev/null && log "  ${C_G}run=$rn 정리 끝${C_0}"
   return 0
}

# --keep-local N : outroot 에 최근 N 개 런만 남기고 나머지를 되돌린다
archive_sweep() {
   [ -n "$OUTROOT" ] || return 0
   [ "$KEEPLOCAL" -gt 0 ] || return 0
   [ -d "$OUTROOT" ] || return 0

   local runs keep r
   runs=$(ls -1 "$OUTROOT" 2>/dev/null | grep -E '^[0-9]{6}$' | sort -n)
   [ -z "$runs" ] && return 0
   keep=$(echo "$runs" | tail -n "$KEEPLOCAL")

   for r in $runs; do
      echo "$keep" | grep -qx "$r" && continue
      archive_one "$((10#$r))"
   done
   return 0
}

# ---- production 병렬 풀 ---------------------------------------------
NRUNNING=0
prod_launch() {          # run_pad subrun data_dir
   local rp=$1 n=$2 dd=$3
   while [ "$NRUNNING" -ge "$JOBS" ]; do wait -n 2>/dev/null || break; NRUNNING=$((NRUNNING-1)); done
   # 원본은 production 을 직렬로 돌리고 끝난 뒤 결과를 찍는다. 여기서는 병렬이므로
   # 자식이 스스로 시작/종료 줄을 찍는다. 형식과 색은 원본과 같다.
   (
      local t0 rc el
      t0=$(date +%s)
      sayt "${C_P} -> Producing Subrun ${n} (병렬 슬롯 최대 ${JOBS})${C_0}"
      cd "$SHELLDIR" && nice -n "$NICE" ./"$PROD_SCRIPT" "$rp" "$n" "$dd" >/dev/null 2>&1
      rc=$?; el=$(( $(date +%s) - t0 ))
      if [ $rc -eq 0 ]; then
         sayt "${C_G} [OK] Producing Done : Subrun ${n} (총 처리시간: ${el}초)${C_0}"
      else
         sayt "${C_R} [FAIL] Producing FAILED : Subrun ${n} (총 처리시간: ${el}초)${C_0}"
      fi
   ) &
   NRUNNING=$((NRUNNING+1))
}
prod_drain() { while [ "$NRUNNING" -gt 0 ]; do wait -n 2>/dev/null || break; NRUNNING=$((NRUNNING-1)); done; }

# 서브런 n 의 나이 [초] = now − FADC n 의 mtime. 못 읽으면 그 서브런만의 메모리 시계
subrun_age() {           # data_dir run_pad subrun now key
   local f mt
   f=$(printf '%s/FADC_%s.root.%05d' "$1" "$2" "$3")
   mt=$(stat -c %Y "$f" 2>/dev/null)
   if [ -n "$mt" ]; then
      [ "$mt" -gt "$4" ] && mt=$4
      echo $(( $4 - mt ))
   elif [ "$DEFER_KEY" = "$5" ]; then
      echo $(( $4 - DEFER_T0 ))
   else
      echo 0
   fi
}

# =====================================================================
#  한 서브런 처리
# =====================================================================
do_subrun() {            # run_pad run_num subrun maxarg data_dir  ->  0 받아들임 / 1 실패 / 2 미룸
   local rp=$1 rn=$2 n=$3 maxarg=$4 dd=$5
   local ml="$MERGEDIR/log_merge_FADC_SADC_v3_5v_run${rn}_subrun${n}.txt"
   local rl="$MERGEDIR/log_merge_prod_v3_5v_run${rn}_subrun${n}.txt"
   local mfile; mfile=$(printf '%s/Merged/MERGED_%s.root.%05d' "$dd" "$rp" "$n")
   local key="$rn:$n" now waited effmax in_s in_e in_t

   # ---- 열리지 않는 SADC 가 있는 닫힌 런 : 그 앞까지만 (좀비 SADC k) ----
   effmax=$maxarg
   if [ "$ZCAP_RUN" = "$rn" ] && [ "$ZCAP" -ge 0 ] && [ "$ST_SADC" -lt "$ZCAP" ]; then
      if [ "$n" -le $(( ZCAP - 1 )) ]; then
         effmax=$(( ZCAP - 1 ))
      elif [ $(( ZCAP + 1 )) -le "$maxarg" ]; then
         log "  ${C_Y}좀비 SADC $ZCAP${C_0} : sub=$n 은 그 뒤 SADC $((ZCAP+1)) 부터 맞춘다"
         ST_SADC=$(( ZCAP + 1 )); ST_EVT=0; ST_TRG=0
      fi
   fi
   in_s=$ST_SADC; in_e=$ST_EVT; in_t=$ST_TRG

   # ---- 늦은 SADC 를 기다리는 중 : max 가 늘지 않았으면 매크로를 다시 돌리지 않는다 ----
   now=$(date +%s)
   if [ "$CUR_ACTIVE" -eq 1 ] && [ "$DEFER_KEY" = "$key" ]; then
      waited=$(subrun_age "$dd" "$rp" "$n" "$now" "$key")
      if [ "$effmax" -le "$DEFER_MAX" ] && [ "$waited" -lt $(( LATEWAIT * 60 )) ]; then
         return 2
      fi
   fi

   if [ "$DRYRUN" -eq 1 ]; then
      log "${C_C}[DRY]${C_0} merge run=$rn sub=$n max=$effmax state=($ST_SADC,$ST_EVT,$ST_TRG)"
      return 0
   fi

   #  폴더를 막 빼낸 직후일 수 있다. 없으면 매크로 출력이 갈 곳이 없어
   #  merge 가 아예 안 돈다 — §11.68 이 겪은 그 모양이다
   mkdir -p "$MERGEDIR" 2>/dev/null
   date > "$rl"; date > "$ml"

   sayt "${C_C}Merging FADC Subrun ${n} ...${C_0}"

   local try=0 rc=1 bad=""
   while [ $try -le "$MAXRETRY" ]; do
      ( cd "$CODEDIR" && nice -n "$NICE" root -l -b -q \
          "$MERGE_MACRO($rn,$effmax,$n,$ST_SADC,$ST_EVT,$ST_TRG,\"$dd\")" ) >> "$ml" 2>&1
      rc=$?
      [ $rc -eq 0 ] && break
      bad=$(mc_bad_sadc "$ml")
      #  SADC 파일을 못 연 것은 곧바로 다시 해도 같다. 기다리거나(수집 중) 좀비 규칙으로(닫힌 런) 간다
      [ -n "$bad" ] && break
      try=$((try+1))
      [ $try -le "$MAXRETRY" ] && { log "${C_Y}[RETRY]${C_0} sub=$n merge 실패(rc=$rc) ${try}/${MAXRETRY}"; sleep "$RETRY_WAIT"; }
   done

   if [ "$CUR_ACTIVE" -eq 1 ] && [ "$DEFER_KEY" != "$key" ]; then
      DEFER_T0=$now; DEFER_N=0
   fi
   waited=$(subrun_age "$dd" "$rp" "$n" "$now" "$key")

   if [ $rc -ne 0 ]; then
      # ---- 수집 중 : 손상으로 보고 건너뛰지 않는다. 믿을 수 있는 carry 에서 다음 주기에 다시 ----
      if [ "$CUR_ACTIVE" -eq 1 ] && [ "$waited" -lt $(( LATEWAIT * 60 )) ]; then
         DEFER_KEY=$key; DEFER_MAX=$effmax; DEFER_N=$((DEFER_N+1))
         rm -f "$mfile"
         mc_marker defer "$effmax" "" "" "" "rc=$rc sadc_open_fail=${bad:--}" >> "$ml"
         carry_for "$rn" "$n"
         log "${C_Y}[미룸]${C_0} sub=$n merge rc=$rc${bad:+ (SADC $bad 을 열지 못함)} -- 건너뛰지 않고 다음 주기에 carry ($ST_SADC,$ST_EVT,$ST_TRG) 로 다시 (기다림 $((waited/60))/${LATEWAIT} 분)"
         return 2
      fi
      # ---- 닫힌 런 (또는 기다림 상한) : 열리지 않는 SADC k 의 앞까지만 맞춘다 ----
      if [ -n "$bad" ] && [ "$n" -le $(( bad - 1 )) ] && [ "$in_s" -le $(( bad - 1 )) ]; then
         #  수집 중인 런(기다림 상한)에서는 이 서브런에만 쓴다 -- 파일 k 가 뒤늦게 생기면 뒤 서브런은 그것을 읽어야 한다
         [ "$CUR_ACTIVE" -eq 0 ] && { ZCAP_RUN=$rn; ZCAP=$bad; }
         effmax=$(( bad - 1 ))
         log "${C_Y}[좀비 SADC $bad]${C_0} sub=$n : SADC $bad 을 열 수 없다 -> max 를 $effmax 로 낮춰 그 앞까지만 merge"
         rm -f "$mfile"
         ST_SADC=$in_s; ST_EVT=$in_e; ST_TRG=$in_t
         ( cd "$CODEDIR" && nice -n "$NICE" root -l -b -q \
             "$MERGE_MACRO($rn,$effmax,$n,$ST_SADC,$ST_EVT,$ST_TRG,\"$dd\")" ) >> "$ml" 2>&1
         rc=$?
      elif [ -n "$bad" ] && [ $(( bad + 1 )) -le "$maxarg" ] && [ "$in_s" -le "$bad" ]; then
         log "${C_Y}[좀비 SADC $bad]${C_0} sub=$n : SADC $bad 을 열 수 없다 -> SADC $((bad+1)) 부터 맞춘다"
         rm -f "$mfile"
         ST_SADC=$(( bad + 1 )); ST_EVT=0; ST_TRG=0
         in_s=$ST_SADC; in_e=0; in_t=0
         ( cd "$CODEDIR" && nice -n "$NICE" root -l -b -q \
             "$MERGE_MACRO($rn,$effmax,$n,$ST_SADC,$ST_EVT,$ST_TRG,\"$dd\")" ) >> "$ml" 2>&1
         rc=$?
      fi
   fi

   if [ $rc -ne 0 ]; then
      say "${C_R} [CORRUPTION DETECTED] ZOMBIE FILE AT SUBRUN ${n} (Skip)${C_0}"
      echo " Skipped subrun $n due to corruption." >> "$rl"
      rm -f "$mfile"
      #  다음 서브런의 carry : 열지 못한 SADC 가 있으면 그 다음 파일부터, 아니면 이 서브런의 입력 그대로.
      #  ★ 예전에는 (n+1,0,0) 으로 건너뛰었다 -- 늦게 쓰인 SADC 를 영영 버리는 길이었다 (2026-12-04)
      bad=$(mc_bad_sadc "$ml")
      if [ -n "$bad" ] && [ "$in_s" -le "$bad" ]; then ST_SADC=$(( bad + 1 )); ST_EVT=0; ST_TRG=0
      else ST_SADC=$in_s; ST_EVT=$in_e; ST_TRG=$in_t; fi
      mc_marker fail "$effmax" "$ST_SADC" "$ST_EVT" "$ST_TRG" "rc=$rc sadc_open_fail=${bad:--}" >> "$ml"
      [ "$DEFER_KEY" = "$key" ] && DEFER_KEY=""
      return 1
   fi

   # ---- rc 0 : final SADC 가 max 를 넘었으면 FADC 사건이 짝 없이 버려졌다 ----
   mc_parse "$ml"
   local fs=$MC_FIN_S fe=$MC_FIN_E ft=$MC_FIN_T verdict=ok lostmsg=""
   if [ -n "$fs" ] && [ "$fs" -gt "$effmax" ] 2>/dev/null; then
      mc_counts "$ml"
      local lost="?"
      [ -n "$MC_EST_FADC" ] && [ -n "$MC_MERGED" ] && lost=$(( MC_EST_FADC - MC_MERGED ))
      lostmsg="merged ${MC_MERGED:-?} / FADC 약 ${MC_EST_FADC:-?} (짝 없음 약 $lost, 추정)"
      if [ "$CUR_ACTIVE" -eq 1 ] && [ "$waited" -lt $(( LATEWAIT * 60 )) ]; then
         #  받아들이지 않는다. Merged 는 재생 가능한 산출물이라 지우고, carry 는 입력 그대로
         rm -f "$mfile"
         DEFER_KEY=$key; DEFER_MAX=$effmax; DEFER_N=$((DEFER_N+1))
         mc_marker defer "$effmax" "" "" "" "final_sadc=$fs" >> "$ml"
         ST_SADC=$in_s; ST_EVT=$in_e; ST_TRG=$in_t
         if [ "$DEFER_N" -eq 1 ] || [ $(( DEFER_N % 10 )) -eq 0 ]; then
            log "${C_Y}[미룸]${C_0} sub=$n : final SADC $fs > max $effmax -- SADC 가 아직 안 왔다 ($lostmsg). 다음 주기에 다시 (기다림 $((waited/60))/${LATEWAIT} 분, ${DEFER_N} 번째)"
         fi
         return 2
      fi
      if [ "$CUR_ACTIVE" -eq 1 ]; then
         verdict=late
         log "${C_R}[기다림 상한]${C_0} sub=$n : 서브런이 쓰인 지 $((waited/60)) 분 (상한 ${LATEWAIT} 분), SADC 가 다 오지 않았다 -> max $effmax 로 받아들인다. $lostmsg"
      elif [ "$ZCAP_RUN" = "$rn" ] && [ "$effmax" -eq $(( ZCAP - 1 )) ]; then
         verdict=zombie
         log "${C_Y}[좀비 SADC $ZCAP 앞까지]${C_0} sub=$n : $lostmsg"
      else
         verdict=end
         log "${C_Y}[런 끝]${C_0} sub=$n : final SADC $fs > max $effmax (마지막 SADC 뒤의 짝 없는 꼬리). $lostmsg"
      fi
      #  부풀린 final 은 쓰지 않는다. 다음 서브런은 이 서브런의 입력에서 시작한다 (뒤처진 쪽이라 안전)
      ST_SADC=$in_s; ST_EVT=$in_e; ST_TRG=$in_t
   else
      [ -n "$fs" ] && ST_SADC=$fs; [ -n "$fe" ] && ST_EVT=$fe; [ -n "$ft" ] && ST_TRG=$ft
      if [ "$DEFER_KEY" = "$key" ] && [ "$DEFER_N" -gt 0 ]; then
         log "${C_G}[늦은 SADC 도착]${C_0} sub=$n : $((waited/60)) 분 ${DEFER_N} 번 미룬 뒤 max $effmax 로 온전히 맞췄다"
      fi
   fi
   mc_marker "$verdict" "$effmax" "$ST_SADC" "$ST_EVT" "$ST_TRG" >> "$ml"
   [ "$DEFER_KEY" = "$key" ] && DEFER_KEY=""
   echo " Merging Done : Run${rn}.${n}" >> "$rl"

   prod_launch "$rp" "$n" "$dd"
   return 0
}

# =====================================================================
#  한 런의 [from..to] 구간 처리
# =====================================================================
process_range() {        # run_pad run_num from to maxarg
   local rp=$1 rn=$2 from=$3 to=$4 maxarg=$5
   local dd="$RAWROOT/$rp"
   local n done_cnt=0 skip_cnt=0 fail_cnt=0 t0 el defer_at=-1

   [ "$from" -gt "$to" ] && return 0

   ensure_outdirs "$dd" "$rp"

   # [경쟁 상태 수정] production_from_merged_v3_5v.sh 는
   #   if [ ! -f "$UseLog" ]; then cat TCBLOG | grep WJ > $UseLog; fi
   # 을 하는데, 병렬로 돌리면 여러 프로세스가 동시에 이 파일을 쓴다.
   # 미리 한 번만 만들어 두면 그 창이 사라진다.
   local uselog="$dd/PRD/Run${rp}_DLY_THR.log" tcblog
   tcblog=$(find_tcblog "$rp") || tcblog=""
   if [ ! -s "$uselog" ] && [ -n "$tcblog" ] && [ "$DRYRUN" -eq 0 ]; then
      grep WJ "$tcblog" > "$uselog" 2>/dev/null && log "  DLY_THR 로그 생성 : $(basename "$uselog")  <- $tcblog"
   fi
   #  ★ 이것이 없으면 production 매크로가 std::out_of_range 로 죽는다. 조용히
   #    넘어가면 그 런 전체가 'Producing FAILED (2초)' 로 도배된다 (§11.139).
   if [ ! -s "$uselog" ] && [ "$DRYRUN" -eq 0 ]; then
      log "  PRD/Run${rp}_DLY_THR.log 이 없고 TCB 로그도 못 찾았다"
      log "     production 이 이것을 읽는다. 없으면 매크로가 std::out_of_range 로 죽는다"
      log "     찾아본 자리 : $LOGDIR/RAW_log{,.old*} · $LOGDIR · $RAWROOT/../LOG · /Data_ssd/LOG"
   fi

   t0=$(date +%s)
   local need_state=0
   for (( n=from; n<=to; n++ )); do
      if subrun_done "$rn" "$n"; then
         # 이미 끝난 것. 로그를 읽는 것은 NFS grep 이라 비싸므로 여기서는 건너뛰기만
         # 하고, 실제로 merge 를 돌리기 직전에 딱 한 번 직전 로그에서 상태를 읽는다.
         skip_cnt=$((skip_cnt+1)); need_state=1
         continue
      fi
      if [ "$need_state" -eq 1 ]; then
         need_state=0
         [ "$n" -gt 0 ] && carry_for "$rn" "$n"
      fi
      do_subrun "$rp" "$rn" "$n" "$maxarg" "$dd"
      case $? in
         0) done_cnt=$((done_cnt+1)) ;;
         2) defer_at=$n; break ;;      # 늦은 SADC : 뒤 서브런은 이 서브런의 carry 가 있어야 한다
         *) fail_cnt=$((fail_cnt+1)) ;;
      esac
   done
   el=$(( $(date +%s) - t0 ))

   # 다음 주기에 처음부터 다시 훑지 않도록 진행 지점을 기억한다.
   NEXT_RUN=$rn; NEXT_SUB=$((to+1))
   [ "$defer_at" -ge 0 ] && NEXT_SUB=$defer_at

   if [ $((done_cnt+fail_cnt)) -gt 0 ]; then
      say "${C_G}==========================================================${C_0}"
      say "${C_G} [완료] run ${rn} [${from}..${to}] : merge ${done_cnt} / 건너뜀 ${skip_cnt} / 실패 ${fail_cnt}$([ "$defer_at" -ge 0 ] && echo " / 미룸 sub ${defer_at} 부터")  (${el}초)${C_0}"
      say "${C_G}==========================================================${C_0}"
   fi
   return 0
}

# 재개 지점 : 앞에서부터 훑어 아직 안 끝난 첫 서브런을 찾는다.
#  원본은 이진 탐색을 쓰는데, 중간에 실패한 서브런이 있으면 단조성이 깨져
#  엉뚱한 지점에서 재개한다. 여기서는 선형으로 훑는다(파일 stat 뿐이라 충분히 빠르다).
resume_point() {         # run_num upto  -> 첫 미완료 서브런
   local rn=$1 upto=$2 n
   for (( n=0; n<=upto; n++ )); do
      subrun_done "$rn" "$n" || { echo "$n"; return; }
   done
   echo $((upto+1))
}

# =====================================================================
#  일회 처리
# =====================================================================
run_once() {             # run_num
   local rn=$1
   CUR_ACTIVE=0
   local rp; rp=$(pad6 "$rn")
   local dd="$RAWROOT/$rp"
   # 추적 모드에서는 die 하지 않는다. scripts/dataflow.sh 가 끝난 런을 다른
   # 저장소로 옮기고 나면 여기가 사라지는데, 그 때문에 후처리 전체가 죽으면
   # 수집을 뒤따라가던 것이 멈춰 버린다. 한 줄 알리고 다음 주기로 넘긴다.
   if [ ! -d "$dd" ]; then
      [ "$FOLLOW" -eq 1 ] && { log "${C_Y}[SKIP]${C_0} run=$rn : $dd 없음 (이미 옮겨졌나?)"; return 0; }
      die "데이터 디렉터리 없음 : $dd"
   fi

   local nf ns maxidx
   nf=$(find "$dd" -maxdepth 1 -name 'FADC_*.root.*' | wc -l)
   ns=$(find "$dd" -maxdepth 1 -name 'SADC_*.root.*' | wc -l)
   maxidx=$(max_file_index "$rp")
   if [ "$maxidx" -lt 0 ]; then
      [ "$FOLLOW" -eq 1 ] && { log "${C_Y}[SKIP]${C_0} run=$rn : FADC 파일 없음"; return 0; }
      die "FADC 파일이 없다 : $dd"
   fi
   [ "$nf" -ne "$ns" ] && log "${C_Y}[WARN]${C_0} FADC($nf) 와 SADC($ns) 개수가 다르다"

   # 이 런이 지금 수집 중인가?
   #  ★ phase=ended 라도 daq·tcb·merger 가 아직 살아 있으면 수집 중으로 본다. 저계수율 런에서는
   #    rcterm 이 끝난 뒤에도 SADC DAQ 가 2 분 넘게 마지막 파일을 쓴다 (2026-12-04 12:49, 2 분 35 초)
   local hbrun hbsub hbphase age active=0 lastc targetmax maxs
   hbrun=$(hb_field run); hbsub=$(hb_field subrun); hbphase=$(hb_field phase); age=$(hb_age)
   if [ -n "$hbrun" ] && [ "$hbrun" = "$rn" ] \
      && { { [ "$age" -lt 120 ] && [ "$hbphase" != ended ]; } || daq_alive; }; then
      active=1
      # heartbeat 의 subrun 은 '지금 기록 중인' 파일 번호다(실측 확인).
      #   완료된 마지막 서브런  lastc     = subrun - 1
      #   손대도 되는 마지막    targetmax = subrun - LAG
      # LAG=3 이면 기록 중인 것보다 3개(=약 3분) 뒤까지만 처리한다.
      lastc=$(( hbsub - 1 ))
      targetmax=$(( lastc - LAG + 1 ))
      [ "$lastc" -gt "$maxidx" ] && lastc=$maxidx
   else
      #  닫힌 런 : max = 마지막 SADC (FADC 보다 SADC 가 하나 더 있을 수 있다)
      maxs=$(max_file_index "$rp" SADC)
      lastc=$maxidx
      [ "$maxs" -gt "$lastc" ] && lastc=$maxs
      targetmax=$maxidx
   fi
   [ "$targetmax" -gt "$maxidx" ] && targetmax=$maxidx
   CUR_ACTIVE=$active
   if [ "$ZCAP_RUN" != "$rn" ]; then ZCAP_RUN=""; ZCAP=-1; fi

   # 재개 지점. 추적 모드에서 매 주기마다 전체를 다시 훑으면 NFS 에 수천 번
   # grep 하게 되므로, 같은 런을 계속 보는 동안에는 진행 지점을 이어 쓴다.
   local from to
   if   [ "$FROM" -ge 0 ]; then from=$FROM
   elif [ "$NEXT_RUN" = "$rn" ] && [ "$NEXT_SUB" -ge 0 ]; then from=$NEXT_SUB
   else from=$(resume_point "$rn" "$targetmax")
        log "  재개 지점 탐색 완료 -> subrun $from"
   fi
   if [ "$TO"   -ge 0 ]; then to=$TO;     else to=$targetmax; fi
   [ "$to" -gt "$targetmax" ] && to=$targetmax

   if [ "$from" -gt "$to" ]; then
      [ "$active" -eq 1 ] || log "run=$rn : 처리할 서브런 없음 (모두 완료)"
      return 0
   fi

   # [Data Dashboard] / [Pre-Check] 는 런마다 한 번만. 추적 모드에서 20초마다
   # 다시 찍으면 화면이 배너로 뒤덮인다.
   if [ "$DASH_RUN" != "$rn" ]; then
      dashboard "$rn" "$dd" "$rp" "$from" "$to"
      DASH_RUN=$rn
   fi
   say "${C_C} [Resume Check] Subrun ${from} 부터 이어서 처리합니다."\
"  (수집 $([ $active -eq 1 ] && echo '진행 중' || echo '종료') / 상한 ${to} / lag ${LAG} / jobs ${JOBS})${C_0}"

   # 재개일 때는 직전 서브런의 상태를 이어받는다 (부풀린 final 은 거른다, merge-carry-lib.sh)
   if [ "$from" -gt 0 ]; then
      carry_for "$rn" "$from"
   else
      ST_SADC=0; ST_EVT=0; ST_TRG=0
   fi

   process_range "$rp" "$rn" "$from" "$to" "$lastc"
}

# =====================================================================
#  추적 모드
# =====================================================================
follow_loop() {
   local cur="" rotn=0
   log "${C_C}추적 모드 시작${C_0}  heartbeat=$HB  lag=$LAG  jobs=$JOBS  poll=${POLL}초"
   while true; do
      local hbrun age
      hbrun=$(hb_field run); age=$(hb_age)

      if [ -z "$hbrun" ] || [ "$age" -ge 120 ]; then
         # DAQ 가 안 돌고 있다. 마지막으로 보던 런의 남은 것만 마저 끝낸다.
         if [ -n "$cur" ]; then
            [ "$CUR_ACTIVE" -eq 1 ] && log "heartbeat 정지(age=${age}s). run=$cur 잔여분 마무리"
            FROM=-1; TO=-1; run_once "$cur"; prod_drain
            #  DAQ 가 아직 마지막 파일을 쓰고 있으면(run_once 가 수집 중으로 봤으면) 다음 주기에 또 본다
            [ "$CUR_ACTIVE" -eq 0 ] && cur=""
         fi
         sleep "$POLL"; continue
      fi

      if [ -n "$cur" ] && [ "$cur" != "$hbrun" ]; then
         # 런이 넘어갔다. 이전 런은 이제 전부 완료된 상태이므로 끝까지 처리한다.
         log "${C_Y}런 전환 $cur -> $hbrun${C_0}. 이전 런 마무리"
         FROM=-1; TO=-1; run_once "$cur"; prod_drain
         # 처리가 끝난 뒤에 정리한다. 이 시점이 가장 안전하다 —
         # 직전 런은 완료됐고 새 런은 아직 산출물이 거의 없다.
         archive_sweep
         #  직전 런의 DAQ 로그를 RAW_log 로. 그 런은 이제 아무도 쓰지 않는다
         log_collect_raw
      fi
      cur=$hbrun

      #  로그 폴더 상한 검사. 매 주기마다 셀 것까지는 없다 —
      #  서브런 하나에 로그 3개라 상한까지 이틀이 넘게 걸린다
      rotn=$((rotn+1))
      if [ "$rotn" -ge "$ROTEVERY" ]; then rotn=0; log_rotate_check; fi

      FROM=-1; TO=-1
      run_once "$hbrun"
      sleep "$POLL"
   done
}

# =====================================================================
trap 'echo; log "중단 요청. 진행 중인 production 을 기다린다..."; prod_drain; exit 130' INT TERM

if [ "$ARCHNOW" -eq 1 ]; then
   [ -n "$OUTROOT" ] || die "--archive-now 는 --outroot 가 있어야 한다"
   if [ -n "$RUNARG" ]; then
      archive_one "$((10#$RUNARG))" && log "완료" || log "옮기지 않았다 (위 사유 참조)"
   else
      [ "$KEEPLOCAL" -gt 0 ] || die "--archive-now 에는 --keep-local N 또는 run 번호가 필요하다"
      archive_sweep; log "완료"
   fi
   exit 0
fi

if [ -n "$RUNARG" ]; then
   case "$RUNARG" in
      *[!0-9]*) die "run 번호가 숫자가 아니다 : $RUNARG" ;;
   esac
   run_once "$((10#$RUNARG))"      # 004288 / 4288 둘 다 받는다
   prod_drain
   log "완료"
elif [ "$ONCE" -eq 1 ]; then
   r=$(hb_field run); [ -n "$r" ] || die "heartbeat 에서 run 을 읽을 수 없다 : $HB"
   run_once "$r"; prod_drain; log "완료"
else
   FOLLOW=1
   follow_loop
fi
