#!/usr/bin/env bash
# =====================================================================
#  runcheck.sh - 끝난 런의 산출물이 다 있는지 대조하고, 빈 것의 사유를 밝힌다.
#
#  왜 필요한가
#    /scratch/LOG 의 깨진 dirent 때문에 런마다 서브런 두어 개가 조용히 빈다
#    (CLAUDE.md §11.52 · §11.68 · §11.89 · §11.95 — 네 번 겪었다). 껍데기
#    스크립트가 `date > $LOG` 로 로그를 먼저 만드는데 그것이 EIO 로 실패하면
#    **매크로가 아예 실행되지 않는다.** postrun 은 `(0초)` 한 줄만 내고 넘어간다.
#    원본 데이터는 멀쩡하다.
#
#    그러면 그 런은 PRD 개수 != FADC 개수 가 되어 dataflow 의 is_processed()
#    를 통과하지 못하고 /Data_ssd 에 붙박이가 된다. 서버 쪽 fsck 가 되기
#    전까지는 **런이 끝날 때마다 사람이 대조하는 것이 가장 값싼 방어**다.
#    그 대조와 진단, 복구 명령 조립까지를 이 스크립트가 대신한다.
#
#  하는 일
#    1) FADC / SADC / Merged / PRD 개수를 센다 (ls -U = readdir 만. §11.5)
#    2) 빈 서브런을 찾아 사유를 가른다
#         no_merge    Merged 가 없다        -> merge 부터 다시
#         no_prd      Merged 는 있다        -> production 만 다시
#         empty_merged  Merged 파일은 있는데 AbsEvent 트리가 없다 (§11.85)
#                                            -> 껍데기다. merge 부터 다시
#    3) 로그 이름이 EIO 인지 본다. **이미 있는 로그는 절대 건드리지 않는다**
#       (§11.82 에서 성공한 merge 로그를 덮어써 carry 를 날릴 뻔했다)
#    4) 직전 서브런 merge 로그에서 carry 를 읽어 복구 명령을 그대로 찍는다
#
#  ★ 안전 규칙
#    - 기본이 읽기 전용이다. --fix 라야 매크로를 부른다
#    - carry 를 못 읽으면 --fix 도 그 서브런을 건너뛴다. carry 를 0 으로
#      초기화하면 개수는 맞는데 내용이 조용히 부족할 수 있다 (§11.68)
#    - 수집 중인 런은 대상이 아니다. postrun 이 --lag 만큼 뒤따라오므로
#      언제나 서너 개가 비어 보인다 (§5.9)
# =====================================================================
set -u

REPO=$(cd "$(dirname "$0")/.." && pwd)

ROOTS=${RUNCHECK_ROOTS:-/Data_ssd/RAW:/data/RAW:/scratch/RAW}
PRODDIR=${RUNCHECK_PRODDIR:-/home/frontend/DAQ/DAQ_cup/production}
DB=${RUNCHECK_DB:-/Data_ssd/runcatalog.db}
HB=${RUNCHECK_HEARTBEAT:-/Data/LOG/rcterm.hb}
RUNARG=""; DOFIX=0; QUIET=0; MAXFIX=20; MAXDIAG=40; PARAMS=""
LOGFALLBACK=${RUNCHECK_LOG_FALLBACK:-}

usage() {
cat <<EOF
사용
  scripts/runcheck.sh                    가장 최근에 끝난 런을 본다 (읽기 전용)
  scripts/runcheck.sh --run 4305         런을 지정한다
  scripts/runcheck.sh --run 4303,4304    여러 개
  scripts/runcheck.sh --last 5           최근에 끝난 런 5개
  scripts/runcheck.sh --run 4305 --fix   빈 것을 실제로 다시 만든다

옵션
  --run N[,N...]   대상 런
  --last N         최근에 끝난 런 N 개 (기본 1)
  --fix            빠진 Merged/PRD 를 실제로 만든다. carry 가 없으면 건너뛴다
  --max-fix N      --fix 로 한 번에 처리할 서브런 상한 (${MAXFIX})
  --max-diag N     한 런에서 사유를 밝힐 서브런 상한 (${MAXDIAG}).
                   결손이 수천 개인 옛 런을 상한 없이 훑으면 몇 시간이 걸린다
  --roots A:B:C    런 디렉터리 검색 경로 (${ROOTS})
  --prod-dir DIR   production 트리 (${PRODDIR})
  --log-fallback D carry 를 못 찾으면 여기도 본다. 로그 디렉터리를 갈아끼운 뒤
                   그 이전 런을 재처리할 때 쓴다
  --db FILE        런 카탈로그 (${DB})
  --heartbeat F    수집 중인 런을 알아내는 데 쓴다 (${HB})
  --params FILE    config/dataflow.params 에서 경로를 읽는다
  -q, --quiet
  -h, --help

종료코드
  0  대상 런이 전부 완결됐다
  1  빈 것이 있다 (또는 --fix 로 다 채우지 못했다)
  2  쓸 수 없는 인자 / 대상 런을 찾지 못했다
EOF
}

while [ $# -gt 0 ]; do
   case "$1" in
      --run)       RUNARG=$2; shift 2 ;;
      --last)      LASTN=$2; shift 2 ;;
      --fix)       DOFIX=1; shift ;;
      --max-fix)   MAXFIX=$2; shift 2 ;;
      --max-diag)  MAXDIAG=$2; shift 2 ;;
      --roots)     ROOTS=$2; shift 2 ;;
      --prod-dir)  PRODDIR=$2; shift 2 ;;
      --log-fallback) LOGFALLBACK=$2; shift 2 ;;
      --db)        DB=$2; shift 2 ;;
      --heartbeat) HB=$2; shift 2 ;;
      --params)    PARAMS=$2; shift 2 ;;
      -q|--quiet)  QUIET=1; shift ;;
      -h|--help)   usage; exit 0 ;;
      *)           echo "unknown option : $1" >&2; usage; exit 2 ;;
   esac
done
LASTN=${LASTN:-1}

# dataflow.params 에서 읽을 수 있는 것만 읽는다 (경로가 한 곳에서 나오게)
if [ -n "$PARAMS" ]; then
   [ -r "$PARAMS" ] || { echo "params 를 읽을 수 없다 : $PARAMS" >&2; exit 2; }
   while IFS= read -r line; do
      line=${line%%#*}
      key=$(echo "$line" | awk -F= '{gsub(/ /,"",$1); print $1}')
      val=$(echo "$line" | awk -F= '{sub(/^[^=]*=/,""); gsub(/^[ \t]+|[ \t]+$/,""); print}')
      [ -n "$key" ] || continue
      case "$key" in
         heartbeat)     HB=$val ;;
         backup_dbfile) DB=$val ;;
         ssd_root)      SSD=$val ;;
         mid_root)      MID=$val ;;
         nfs_root)      NFS=$val ;;
      esac
   done < "$PARAMS"
   [ -n "${SSD:-}" ] && ROOTS="${SSD}/RAW:${MID:-/data}/RAW:${NFS:-/scratch}/RAW"
fi

CODEDIR=$PRODDIR/Code
LOGDIR=$PRODDIR/LOG                 # 로그 루트
MERGEDIR=$LOGDIR/Merge_log          # 종류별 폴더 (§11.103)
PRDLOGDIR=$LOGDIR/PRD_log
MERGE_MACRO=merge_FADC_SADC_v3_5v.cc
PROD_MACRO=production_from_merged_v3_5v.cc

C_R='\033[1;31m'; C_G='\033[1;32m'; C_Y='\033[1;33m'; C_C='\033[1;36m'; C_0='\033[0m'
# carry 를 '믿을 수 있는가' 로 가려 읽는다 (postrun · tailfinish 와 같은 규칙, 2026-12-04)
# shellcheck source=merge-carry-lib.sh
. "$(dirname "$0")/merge-carry-lib.sh" || { echo "merge-carry-lib.sh 를 읽지 못했다" >&2; exit 2; }
say()  { [ "$QUIET" -eq 1 ] || printf '%b\n' "$*"; }
warn() { printf '%b\n' "$*" >&2; }

# ---------------------------------------------------------------------
#  런 디렉터리 찾기 — 앞의 root 가 이긴다 (dataflow 가 옮기므로 한 곳만 보면 놓친다)
# ---------------------------------------------------------------------
run_dir() {              # run_num
   local rp; rp=$(printf '%06d' "$1")
   local IFS=:; local r
   for r in $ROOTS; do [ -d "$r/$rp" ] && { echo "$r/$rp"; return 0; }; done
   return 1
}

# 수집 중인 런 (heartbeat 의 run=)
running_run() {
   [ -r "$HB" ] || return 1
   local r; r=$(awk -F= '/^run=/{print $2+0; exit}' "$HB" 2>/dev/null)
   [ -n "$r" ] && [ "$r" -gt 0 ] && echo "$r"
}

# 대상 런 정하기
runs_to_check() {
   if [ -n "$RUNARG" ]; then echo "${RUNARG//,/ }"; return 0; fi
   [ -r "$DB" ] || { warn "런 카탈로그를 읽을 수 없다 : $DB"; return 1; }
   sqlite3 "$DB" "select runnum from runcatalog
                  where etime is not null and onlbit=1
                  order by runnum desc limit $LASTN;" 2>/dev/null | sort -n
}

# ---------------------------------------------------------------------
#  개수 세기 — ls -U(readdir) 만. /scratch 는 100 Mb NFS 라 stat 을 걸면 못 쓴다
# ---------------------------------------------------------------------
list_idx() {             # dir prefix suffix   ->  서브런 번호 목록
   ls -U "$1" 2>/dev/null | sed -n "s/^$2\([0-9]\{5\}\)$3\$/\1/p"
}

# ---------------------------------------------------------------------
#  로그 이름이 쓸 수 있는 이름인가
#    ★ 이미 있는 로그는 절대 건드리지 않는다. 그 안의 carry 가 다음 서브런의
#      재처리에 쓰인다 (§11.82 에서 한 번 날릴 뻔했다)
#    없는 이름만 실제로 만들어 보고, 만들어졌으면 흔적을 지운다
# ---------------------------------------------------------------------
#  로그 하나가 어디 있는지 찾는다.
#    지금 폴더 -> 상한에 이르러 빼낸 폴더들(최신부터) -> 옛 평면 배치 -> fallback
find_log() {             # 종류 파일이름  ->  경로를 낸다. 없으면 rc=1
   local kind=$1 base=$2 d
   [ -f "$LOGDIR/$kind/$base" ] && { echo "$LOGDIR/$kind/$base"; return 0; }
   for d in $(ls -dU "$LOGDIR/$kind".old* 2>/dev/null | sort -r); do
      [ -f "$d/$base" ] && { echo "$d/$base"; return 0; }
   done
   [ -f "$LOGDIR/$base" ] && { echo "$LOGDIR/$base"; return 0; }
   [ -n "$LOGFALLBACK" ] && [ -f "$LOGFALLBACK/$base" ] && { echo "$LOGFALLBACK/$base"; return 0; }
   return 1
}

log_state() {            # 종류 파일이름  ->  exists | ok | EIO:<사유>
   local kind=$1 base=$2 f err
   find_log "$kind" "$base" >/dev/null 2>&1 && { echo exists; return; }
   f="$LOGDIR/$kind/$base"
   mkdir -p "$LOGDIR/$kind" 2>/dev/null
   #  ★ 그룹으로 감싸야 리다이렉션 실패 메시지까지 잡힌다. `: > "$f" 2>&1` 로
   #    쓰면 `> "$f"` 가 먼저 실패하고 그때는 2>&1 이 아직 적용되기 전이라
   #    사유가 화면으로 새면서 EIO: 뒤는 비어 버린다
   if err=$( { : > "$f"; } 2>&1 ); then rm -f "$f" 2>/dev/null; echo ok
   else echo "EIO:$(echo "$err" | tail -1 | sed 's/.*: //')"; fi
}

# Merged 가 껍데기인지 — 파일이 있다고 온전한 것은 아니다 (§11.85)
merged_ok() {            # 파일 경로
   [ -s "$1" ] || return 1
   local n
   n=$(root -l -b -q -e "TFile*f=TFile::Open(\"$1\");
        if(!f||f->IsZombie()){printf(\"RC=-1\\n\");}else{
          TTree*t=(TTree*)f->Get(\"AbsEvent\");
          printf(\"RC=%lld\\n\", t? (long long)t->GetEntries() : -1LL);}" 2>/dev/null \
        | sed -n 's/^RC=//p' | tail -1)
   [ -n "$n" ] && [ "$n" -gt 0 ] 2>/dev/null
}

# production 매크로는 <런>/PRD/Run<런>_DLY_THR.log 를 읽는다
#   (variables_for_production.hh:98 reading_DLY_THR). 없으면 벡터가 비어
#   std::out_of_range 로 죽는데, 메시지만 봐서는 데이터 문제로 보인다.
#   postrun 은 구간 시작 전에 TCB 로그에서 한 번 만든다. 여기서도 같게 한다.
#  ★ TCB 로그를 여러 자리에서 찾는다. §11.103 에서 DAQ 로그를 RAW_log 로
#    옮긴 뒤로 옛 자리(`<런루트>/../LOG`) 에는 아무것도 없다. 한 자리만 보면
#    옛 런에서 DLY_THR 을 못 만들고, 그러면 production 이 매 서브런
#    std::out_of_range 로 죽는다 (§11.139).
find_tcblog() {          # run_pad  ->  경로를 낸다. 못 찾으면 rc=1
   #  ★ 한 줄에 몰아 쓰면 안 된다 -- bash 가 local 의 낱말을 assignment 전에
   #    전부 전개해 base 가 'TCB_.log' 가 된다 (2026-09-01 시험에서 잡았다).
   local rp=$1 dd=$2
   local base="TCB_${rp}.log" d
   [ -r "$LOGDIR/RAW_log/$base" ] && { echo "$LOGDIR/RAW_log/$base"; return 0; }
   for d in $(ls -dU "$LOGDIR/RAW_log".old* 2>/dev/null | sort -r); do
      [ -r "$d/$base" ] && { echo "$d/$base"; return 0; }
   done
   [ -r "$LOGDIR/$base" ]                     && { echo "$LOGDIR/$base"; return 0; }
   [ -r "$(dirname "$dd")/../LOG/$base" ]     && { echo "$(dirname "$dd")/../LOG/$base"; return 0; }
   [ -r "/Data_ssd/LOG/$base" ]               && { echo "/Data_ssd/LOG/$base"; return 0; }
   return 1
}

ensure_dly_thr() {       # 런 디렉터리 run_pad
   local dd=$1 rp=$2 tcblog
   local uselog="$dd/PRD/Run${rp}_DLY_THR.log"
   [ -s "$uselog" ] && return 0
   tcblog=$(find_tcblog "$rp" "$dd") || return 1
   mkdir -p "$dd/PRD"
   grep WJ "$tcblog" > "$uselog" 2>/dev/null
   [ -s "$uselog" ] && { say "      ${C_G}DLY_THR 로그 생성${C_0} : $tcblog"; return 0; }
   rm -f "$uselog"
   return 1
}

# 직전 서브런 merge 로그에서 carry 를 읽는다
#  ★ 2026-12-04 : 로그의 final SADC 가 그 merge 의 max 를 넘었으면(부풀림) 쓰지 않고
#    믿을 수 있는 앞 로그까지 거슬러 간다 (merge-carry-lib.sh). 부풀린 carry 로 다시 돌리면
#    엉뚱한 SADC 파일에서 시작해 'rc 0 · 0 사건 Merged' 가 완결로 찍힌다 (동굴 런 4470 에서 재현)
#  빼낸 폴더나 옛 디렉터리에 남아 있을 수 있다. 못 찾으면 손대지 않으므로
#  (§11.68) 찾는 자리를 늘리는 편이 언제나 안전하다
#  ★ 옛 런은 로그 이름에 _v3_5v 가 없다 (§11.107). 담긴 carry 는 같다
find_mlog() {            # run_num subrun -> 경로
   find_log Merge_log "log_merge_FADC_SADC_v3_5v_run${1}_subrun${2}.txt" \
     || find_log Merge_log "log_merge_FADC_SADC_run${1}_subrun${2}.txt"
}
CARRY_SADC=""; CARRY_EVT=""; CARRY_TRG=""; CARRY_FROM=""
load_carry() {           # run_num subrun
   CARRY_SADC=""; CARRY_EVT=""; CARRY_TRG=""; CARRY_FROM=""
   local rn=$1 n=$2 rc
   [ "$n" -eq 0 ] && { CARRY_SADC=0; CARRY_EVT=0; CARRY_TRG=0; return 0; }
   mc_trusted_carry "$rn" "$n" find_mlog; rc=$?
   CARRY_FROM=$MC_FROM
   #  1 = 직전 로그가 아예 없다 -> 예전처럼 손대지 않는다 (§11.68)
   [ "$rc" -eq 1 ] && return 1
   #  0 = 믿을 수 있는 로그 · 3 = 믿을 것이 없어 SADC 파일 n-1 처음부터 (뒤처진 쪽이라 안전)
   CARRY_SADC=$MC_S; CARRY_EVT=$MC_E; CARRY_TRG=$MC_T
   [ -n "$CARRY_SADC" ] && [ -n "$CARRY_EVT" ] && [ -n "$CARRY_TRG" ]
}

# ---------------------------------------------------------------------
#  ★ --fix 로 merge 를 다시 돌렸으면 그 출력을 껍데기와 같은 이름의 merge
#    로그로 남긴다.
#
#    왜 필요한가 : --fix 는 껍데기(merge_FADC_SADC_v3_5v.sh)를 건너뛰고
#    매크로를 직접 부른다(§11.52 이래의 우회법). 그러면 껍데기가 쓰던 로그가
#    안 남는데, 그 로그가 바로 **다음 서브런의 carry 원천**이다. 그래서 예전에는
#    서브런 N 을 고치는 순간 N+1 이 carry=no 로 손댈 수 없게 됐다.
#    2026-09-01 run 4318 에서 실제로 그랬다 (§11.136).
#
#    ★ 방금 우리가 성공시킨 그 서브런의 로그만 쓴다. 남의 로그는 건드리지 않는다.
# ---------------------------------------------------------------------
write_merge_log() {      # run_num subrun 원본출력파일 [max S E T (이번 merge 의 입력)]
   local rn=$1 idx=$2 src=$3 base f err
   base="log_merge_FADC_SADC_v3_5v_run${rn}_subrun${idx}.txt"
   f="$MERGEDIR/$base"
   mkdir -p "$MERGEDIR" 2>/dev/null
   #  ★ 그룹으로 감싸야 리다이렉션 실패 사유까지 잡힌다 (§11.99 에서 밟았다)
   if err=$( { printf '# runcheck.sh --fix 가 남긴 merge 로그 (%s)\n' "$(date '+%F %T')" > "$f"; } 2>&1 ); then
      cat "$src" >> "$f" 2>/dev/null
      #  다음 서브런의 carry 를 표지 줄로 못박는다. final SADC > max 이면 부풀린 값이라 쓰지 않고
      #  이번 입력을 물려준다 (닫힌 런의 꼬리라 받아들이되, 짝 없는 FADC 사건 수를 남긴다)
      if [ $# -ge 7 ]; then
         mc_parse "$f"
         if mc_inflated; then
            mc_counts "$f"
            mc_marker end "$4" "$5" "$6" "$7" "runcheck merged=${MC_MERGED:-?} fadc_est=${MC_EST_FADC:-?}" >> "$f"
            say "      ${C_Y}final SADC $MC_FIN_S > max $4${C_0} : 짝 없는 FADC 사건 약 $(( ${MC_EST_FADC:-0} - ${MC_MERGED:-0} )) 개 (추정). 다음 서브런은 이번 입력 carry 를 물려받는다"
         elif [ -n "$MC_FIN_S" ]; then
            mc_marker ok "$4" "$MC_FIN_S" "$MC_FIN_E" "$MC_FIN_T" "runcheck" >> "$f"
         fi
      fi
      if grep -q "final before_SADC_trgnum" "$f" 2>/dev/null; then
         say "      ${C_G}merge 로그 기록${C_0} : $f  (다음 서브런의 carry 가 이어진다)"
      else
         say "      ${C_Y}merge 로그를 남겼으나 carry 세 줄이 안 보인다${C_0} : $f"
      fi
   else
      say "      ${C_R}merge 로그를 쓰지 못했다${C_0} ($(echo "$err" | tail -1 | sed 's/.*: //'))"
      say "         다음 서브런은 carry 를 못 읽는다. 그때는 이 서브런의 merge 를"
      say "         한 번 더 돌려 출력에서 carry 를 읽을 것 (§11.136)"
   fi
}

# ---------------------------------------------------------------------
#  런 하나
# ---------------------------------------------------------------------
NGAP_TOTAL=0; NFIXED_TOTAL=0; NLEFT_TOTAL=0; NCMD_TOTAL=0
check_run() {            # run_num
   local rn=$1 rp dd
   rp=$(printf '%06d' "$rn")
   dd=$(run_dir "$rn") || { warn "run $rp : 런 디렉터리가 없다 ($ROOTS)"; return 2; }

   local cur; cur=$(running_run || true)
   if [ -n "$cur" ] && [ "$cur" -eq "$rn" ]; then
      say "${C_Y}run $rp : 수집 중이다. 대조하지 않는다${C_0} (postrun 이 --lag 만큼 뒤따른다)"
      return 0
   fi

   local tmp; tmp=$(mktemp -d); trap 'rm -rf "$tmp"' RETURN

   list_idx "$dd"          "FADC_${rp}\.root\."   ""       | sort > "$tmp/fadc"
   list_idx "$dd"          "SADC_${rp}\.root\."   ""       | sort > "$tmp/sadc"
   list_idx "$dd/Merged"   "MERGED_${rp}\.root\." ""       | sort > "$tmp/merged"
   list_idx "$dd/PRD"      "PRD_${rp}\."          "\.root" | sort > "$tmp/prd"
   local nf ns nm np nb
   nf=$(wc -l < "$tmp/fadc"); ns=$(wc -l < "$tmp/sadc")
   nm=$(wc -l < "$tmp/merged"); np=$(wc -l < "$tmp/prd")
   nb=$(ls -U "$dd/badrun" 2>/dev/null | grep -c '\.root\.') || true

   local head="run $rp  ($dd)"
   local counts="FADC $nf / SADC $ns / Merged $nm / PRD $np"
   [ "$nb" -gt 0 ] && counts="$counts / badrun $nb"

   if [ "$nf" -eq 0 ]; then
      say "${C_Y}$head${C_0}\n   $counts — 이 디스크에 원시 파일이 없다. 대조하지 않는다"
      return 0
   fi
   if [ "$np" -eq "$nf" ] && [ "$nm" -eq "$nf" ]; then
      say "${C_G}$head  완결${C_0}\n   $counts"
      return 0
   fi

   say "${C_R}$head  빈 곳이 있다${C_0}\n   $counts"

   # 빠진 서브런 = FADC 에는 있는데 PRD 나 Merged 에 없는 것
   comm -23 "$tmp/fadc" "$tmp/prd"    > "$tmp/miss_prd"
   comm -23 "$tmp/fadc" "$tmp/merged" > "$tmp/miss_merged"
   sort -u "$tmp/miss_prd" "$tmp/miss_merged" > "$tmp/miss"
   local nmiss; nmiss=$(wc -l < "$tmp/miss")
   NGAP_TOTAL=$((NGAP_TOTAL + nmiss))
   say "   빠진 서브런 $nmiss 개"

   #  ★ 서브런마다 로그 이름을 시험하고 carry 를 읽는다. /scratch 는 100 Mb NFS 라
   #    (§11.12) 그것이 서브런당 수십 초다. 결손이 수천 개인 옛 런에 상한 없이
   #    들어가면 몇 시간을 먹는다 — §5.9 에서 밟은 것과 같은 함정이다
   if [ "$nmiss" -gt "$MAXDIAG" ]; then
      say "   ${C_Y}앞 $MAXDIAG 개만 사유를 밝힌다${C_0} (나머지 $((nmiss - MAXDIAG)) 개는 보지 않았다. --max-diag 로 늘린다)"
      head -n "$MAXDIAG" "$tmp/miss" > "$tmp/miss.head" && mv "$tmp/miss.head" "$tmp/miss"
      NLEFT_TOTAL=$((NLEFT_TOTAL + nmiss - MAXDIAG))
   fi

   local n idx kind mlog plog ms ps carry cmd nfix=0
   while read -r n; do
      [ -n "$n" ] || continue
      idx=$((10#$n))
      mlog="log_merge_FADC_SADC_v3_5v_run${rn}_subrun${idx}.txt"
      plog="log_production_v3_5v_run${rn}_subrun${idx}.txt"
      local mfile="$dd/Merged/MERGED_${rp}.root.$n"

      if grep -qx "$n" "$tmp/miss_merged"; then kind=no_merge
      elif merged_ok "$mfile";              then kind=no_prd
      else                                       kind=empty_merged; fi

      ms=$(log_state Merge_log "$mlog"); ps=$(log_state PRD_log "$plog")
      carry=no; load_carry "$rn" "$idx" && carry=yes

      printf '   %b\n' "${C_C}sub $n${C_0}  $kind   merge로그=$ms  prod로그=$ps  carry=$carry"
      case "$CARRY_FROM" in *건너뜀*|*없다*) say "      carry : $CARRY_FROM" ;; esac

      #  닫힌 런이므로 max = 마지막 SADC (FADC 보다 하나 더 있을 수 있다)
      local mxf mxs mx
      mxf=$((10#$(tail -1 "$tmp/fadc"))); mxs=$(tail -1 "$tmp/sadc"); mxs=$((10#${mxs:-0}))
      mx=$mxf; [ "$mxs" -gt "$mx" ] && mx=$mxs
      if [ "$kind" = no_prd ]; then
         cmd="root -l -b -q '$PROD_MACRO($rn,$idx,\"$dd\")'"
      elif [ "$carry" = yes ]; then
         cmd="root -l -b -q '$MERGE_MACRO($rn,$mx,$idx,$CARRY_SADC,$CARRY_EVT,$CARRY_TRG,\"$dd\")' && \\
        root -l -b -q '$PROD_MACRO($rn,$idx,\"$dd\")'"
      else
         cmd=""
      fi

      if [ -z "$cmd" ]; then
         say "      ${C_Y}carry 를 못 읽는다. 손대지 않는다${C_0} (0 으로 초기화하면 내용이 조용히 부족할 수 있다 — §11.68)"
         NLEFT_TOTAL=$((NLEFT_TOTAL+1))
         continue
      fi

      if [ "$DOFIX" -eq 0 ]; then
         [ -s "$dd/PRD/Run${rp}_DLY_THR.log" ] || \
            say "      ${C_Y}PRD/Run${rp}_DLY_THR.log 이 없다${C_0} — production 이 이것을 읽는다. --fix 는 TCB 로그에서 만들어 준다"
         say "      (cd $CODEDIR && $cmd)"
         NCMD_TOTAL=$((NCMD_TOTAL+1)); NLEFT_TOTAL=$((NLEFT_TOTAL+1))
         continue
      fi

      if [ "$nfix" -ge "$MAXFIX" ]; then
         say "      ${C_Y}--max-fix $MAXFIX 에 걸려 여기서 멈춘다${C_0}"
         NLEFT_TOTAL=$((NLEFT_TOTAL+1))
         continue
      fi

      if ! ensure_dly_thr "$dd" "$rp"; then
         say "      ${C_R}PRD/Run${rp}_DLY_THR.log 이 없고 TCB 로그에서도 만들 수 없다${C_0}"
         say "         production 매크로가 이것을 읽는다. 없으면 std::out_of_range 로 죽는다"
         NLEFT_TOTAL=$((NLEFT_TOTAL+1))
         continue
      fi
      say "      ${C_C}복구 중 ...${C_0}"
      if ( cd "$CODEDIR" && eval "$cmd" ) >"$tmp/fixlog" 2>&1; then
         if [ -s "$dd/PRD/PRD_${rp}.$n.root" ]; then
            say "      ${C_G}복구 완료${C_0}"
            #  merge 를 다시 돌린 경우에만. no_prd 는 merge 로그가 이미 있다.
            [ "$kind" = no_prd ] || write_merge_log "$rn" "$idx" "$tmp/fixlog" "$mx" "$CARRY_SADC" "$CARRY_EVT" "$CARRY_TRG"
            nfix=$((nfix+1)); NFIXED_TOTAL=$((NFIXED_TOTAL+1))
         else
            say "      ${C_R}매크로는 끝났는데 PRD 가 없다${C_0}"; tail -5 "$tmp/fixlog" | sed 's/^/         /'
            NLEFT_TOTAL=$((NLEFT_TOTAL+1))
         fi
      else
         say "      ${C_R}실패${C_0}"; tail -5 "$tmp/fixlog" | sed 's/^/         /'
         NLEFT_TOTAL=$((NLEFT_TOTAL+1))
      fi
   done < "$tmp/miss"

   return 1
}

# ---------------------------------------------------------------------
RUNS=$(runs_to_check) || exit 2
[ -n "$RUNS" ] || { warn "대상 런이 없다"; exit 2; }

RC=0
for r in $RUNS; do
   check_run "$((10#$r))"
   case $? in
      0) ;;
      2) RC=2 ;;                                   # 대상을 찾지 못했다
      *) [ "$RC" -eq 0 ] && RC=1 ;;                # 빈 곳이 있다
   esac
done

if [ "$NGAP_TOTAL" -gt 0 ]; then
   say ""
   if [ "$DOFIX" -eq 1 ]; then
      say "빠진 서브런 $NGAP_TOTAL 개 : 복구 $NFIXED_TOTAL / 남음 $NLEFT_TOTAL"
      [ "$NLEFT_TOTAL" -eq 0 ] && RC=0
   else
      if [ "$NCMD_TOTAL" -gt 0 ]; then
         say "빠진 서브런 $NGAP_TOTAL 개 (복구 명령을 낸 것 $NCMD_TOTAL 개). 위 명령을 그대로 쓰거나 --fix 를 붙인다"
      else
         say "빠진 서브런 $NGAP_TOTAL 개. 전부 carry 를 못 읽어 손대지 않았다 (§11.68)"
      fi
   fi
fi
exit $RC
