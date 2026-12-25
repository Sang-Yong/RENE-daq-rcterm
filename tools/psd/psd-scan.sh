#!/usr/bin/env bash
# psd-scan.sh - 선원 런/물리 런의 파형 변수를 뽑는다 (PsdScan.C). 읽기 전용 입력.
#   사용 : psd-scan.sh <run> <sub0> <sub1> <pos_mm>     -> $PSD_OUT/psdscan_<run>.root
#   환경 : PSD_OUT (기본 /scratch/RunSummary/psd)
set -u
DIR=$(cd "$(dirname "$0")" && pwd)
OUT=${PSD_OUT:-/scratch/RunSummary/psd}
[ $# -ge 1 ] || { sed -n '2,5p' "$0"; exit 1; }
command -v root >/dev/null 2>&1 || . /usr/local/bin/thisroot.sh
mkdir -p "$OUT"
#  분석 헤더 대조 + 판 빌드 자리 (psd-source-scan 이 먼저 빌드해 두면 여기서는 '이미 최신' 으로 지나간다)
. "$DIR/../monitor/ana-header.sh"
rene_ana_guard > /dev/null || { rene_ana_guard; exit 1; }
rene_ana_build "$DIR/PsdScan.C" > /dev/null 2>&1 || { echo "[FAIL] PsdScan.C 빌드 실패"; exit 1; }
rene_ana_root "$DIR/PsdScan.C" "$1, \"$OUT/\", ${2:-0}, ${3:-99999}, ${4:--1}" 2>&1 | grep -v 'pragma\|^ *\^\|Warning in <TClass\|helper_functions.cc:3'
