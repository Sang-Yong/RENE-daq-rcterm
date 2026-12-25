#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  ana-header-mkops.sh  -  모니터링 운영 판 헤더 폴더를 동결본에서 다시 만든다 (한 번만)
#
#  왜 (CLAUDE.md §11.250 이어서, 2026-12-25)
#     2026-10 ~ 12-08 의 운영 모니터링 표(metrics_summary 전 행, pair_summary 4365~4379,
#     daily)는 분석 쪽 작업 트리의 **커밋되지 않은** 판으로 만들어졌다. 그 판은 어디에도
#     파일로 남아 있지 않다. 동결본(커밋 8b15280) 에 아래 두 줄만 바꾸면 운영 표가
#     전 열 그대로 재현된다는 것을 실측으로 확인했다 (metrics 163 런 × 2 채널).
#        S1_E_MAX_MEV        12.0 -> 10.0
#        SetChannel(CH_NGD)  DT_MIN_US 1.0 -> 2.0
#     교정 상수(_CAL_P0/_CAL_P1)는 동결본 값 그대로다 (운영 DST thr_npe 645.143, 12-08 까지).
#
#  하는 일
#     <동결본>/  ->  <출력>/essential/  복사, 위 두 줄을 바꾸고, 네 파일 md5 가
#     ana-header.md5 의 ops 항목과 같은지 보고, 읽기 전용으로 만들고 PROVENANCE.txt 를 쓴다.
#     출력 폴더가 이미 있으면 md5 만 확인하고 아무것도 바꾸지 않는다.
#
#  사용   tools/monitor/ana-header-mkops.sh [--src <동결본 essential>] [--dst <출력 상위 폴더>] [--dry-run]
#         기본 src /home/frontend/DAQ/ana-frozen/essential-8b15280/essential
#              dst /home/frontend/DAQ/ana-frozen/essential-8b15280-ops
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
SRC=/home/frontend/DAQ/ana-frozen/essential-8b15280/essential
DST=/home/frontend/DAQ/ana-frozen/essential-8b15280-ops
DRY=0
while [ $# -gt 0 ]; do
   case "$1" in
      --src) SRC=${2:-}; shift 2 ;;
      --dst) DST=${2:-}; shift 2 ;;
      --dry-run) DRY=1; shift ;;
      -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
      *) echo "모르는 옵션 : $1"; exit 1 ;;
   esac
done
EXP=$DIR/ana-header.md5
want() { awk -v p="$1" -v r="$2" '!/^#/ && $1==p && $3==r {print $2; exit}' "$EXP"; }
md5() { md5sum "$1" 2>/dev/null | awk '{print $1}'; }
check() {   # check <폴더> <프로필>
   local d=$1 p=$2 bad=0 f r
   for r in helpers:helper_functions.cc cond:AnalysisCondition.h vars:variables_for_production.hh path:PathCondition.h; do
      f=$d/${r#*:}
      if [ "$(md5 "$f")" != "$(want "$p" "${r%%:*}")" ]; then
         echo "  [md5] ${r#*:} : 기대 $(want "$p" "${r%%:*}")  실제 $(md5 "$f")"; bad=1
      fi
   done
   return $bad
}

[ -r "$SRC/AnalysisCondition.h" ] || { echo "[FAIL] 동결본을 읽을 수 없다 : $SRC"; exit 1; }
check "$SRC" frozen || { echo "[FAIL] 원본이 동결본(frozen) md5 와 다르다 : $SRC"; exit 1; }
OUT=$DST/essential
if [ -e "$OUT" ]; then
   if check "$OUT" ops; then echo "[OK  ] 이미 있다, md5 일치 : $OUT"; exit 0; fi
   echo "[FAIL] $OUT 이 이미 있는데 ops md5 와 다르다. 손대지 않는다"; exit 1
fi
[ "$DRY" = 1 ] && { echo "(dry-run) $SRC -> $OUT  (S1_E_MAX_MEV 10 · n-Gd DT_MIN_US 2)"; exit 0; }

TMP=$(mktemp -d "$DST.tmp.XXXXXX" 2>/dev/null || mktemp -d "${DST%/*}/.mkops.XXXXXX") || { echo "[FAIL] 임시 폴더"; exit 1; }
trap 'chmod -R u+w "$TMP" 2>/dev/null; rm -rf "$TMP"' EXIT
mkdir -p "$TMP/essential"
cp -p "$SRC"/* "$TMP/essential/" && chmod u+w "$TMP/essential"/*
A=$TMP/essential/AnalysisCondition.h
n1=$(grep -c '^const double S1_E_MAX_MEV = 12.0;' "$A")
n2=$(grep -c '^        DT_MIN_US = 1.0;  DT_MAX_US = 100.0;  DT_ACCI_US = 1000.0;' "$A")
[ "$n1" = 1 ] && [ "$n2" = 1 ] || { echo "[FAIL] 바꿀 줄을 정확히 하나씩 찾지 못했다 ($n1, $n2)"; exit 1; }
sed -i -e 's/^const double S1_E_MAX_MEV = 12.0;/const double S1_E_MAX_MEV = 10.0;/' \
       -e 's/^        DT_MIN_US = 1.0;  DT_MAX_US = 100.0;  DT_ACCI_US = 1000.0;/        DT_MIN_US = 2.0;  DT_MAX_US = 100.0;  DT_ACCI_US = 1000.0;/' "$A"
check "$TMP/essential" ops || { echo "[FAIL] 만든 사본이 ops md5 와 다르다"; exit 1; }
( cd "$TMP/essential" && md5sum ./* | sed 's| \./| |' ) > "$TMP/MD5SUMS"
cat > "$TMP/PROVENANCE.txt" <<EOF
RENE 모니터링 운영 판 분석 헤더 (2026-10 ~ 12-08 운영 표 재현용) — 표 재현으로 재구성한 것

원본   $SRC  (/home/ojk/analysis3 커밋 8b15280 의 essential/ 동결본)
바꾼 것 AnalysisCondition.h 두 줄
         S1_E_MAX_MEV        12.0 -> 10.0
         SetChannel(CH_NGD)  DT_MIN_US 1.0 -> 2.0
근거   이 판은 분석 쪽 작업 트리의 커밋되지 않은 상태라 파일로 남아 있지 않다.
       이 두 줄로 운영 metrics_summary.tsv 163 런 × 2 채널 전 열이 그대로 재현됐다 (2026-12-25 실측).
       교정 상수는 바꾸지 않았다 (운영 DST thr_npe 645.143, 12-08 까지).
만든 것 tools/monitor/ana-header-mkops.sh, $(date '+%F %T')
규칙   고치지 않는다 (읽기 전용). 메인 검출기 분석의 기준선은 별개다 (동결본 그대로).
기록   RENE-daq-rcterm CLAUDE.md §11.250 이어서
EOF
chmod 444 "$TMP/essential"/* "$TMP/MD5SUMS" "$TMP/PROVENANCE.txt"; chmod 555 "$TMP/essential"
mv -T "$TMP" "$DST" || { echo "[FAIL] 자리로 옮기지 못했다 : $DST"; exit 1; }
trap - EXIT
chmod 555 "$DST"
echo "[OK  ] 만들었다 : $OUT"
