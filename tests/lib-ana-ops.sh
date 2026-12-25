# shellcheck shell=bash
# lib-ana-ops.sh - 모니터링 시험이 분석 헤더(운영 판 ops)를 찾게 한다. source 해서 쓴다.
#   RENE_ANA_DIR · RENE_ANA_HELPERS · RENE_COND 가 이미 있으면 그대로 둔다.
#   기본 ops 폴더(/home/frontend/DAQ/ana-frozen/essential-8b15280-ops) 가 없으면
#   tools/monitor/ana-header-mkops.sh 로 ${TMPDIR:-/tmp}/rene-ana-ops-<uid> 에 만들어 RENE_ANA_DIR 로 넘긴다
#   (동결본만 있으면 된다. 읽기 전용 폴더라 시험끼리 재사용하고, 다시 부르면 md5 만 확인한다).
#   만들 수 없으면 rene_ana_ops_ok=0 (호출한 시험이 SKIP 한다).
rene_ana_ops_ok=1
if [ -z "${RENE_ANA_DIR:-}${RENE_ANA_HELPERS:-}${RENE_COND:-}" ]; then
   _def=$(sed -n 's|^RENE_ANA_DEFAULT_DIR=\([^ ]*\).*|\1|p' "$DIR/tools/monitor/ana-header.sh")
   if [ ! -r "$_def/AnalysisCondition.h" ]; then
      _opst=${TMPDIR:-/tmp}/rene-ana-ops-$(id -u)
      if "$DIR/tools/monitor/ana-header-mkops.sh" --dst "$_opst" > /dev/null 2>&1; then
         export RENE_ANA_DIR=$_opst/essential
      else
         rene_ana_ops_ok=0
      fi
   fi
fi
