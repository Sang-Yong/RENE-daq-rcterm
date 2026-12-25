# shellcheck shell=bash
# ---------------------------------------------------------------------
#  ana-header.sh  -  분석 헤더(파형->NPE · 컷 상수) 경로를 한 곳에서 정하고 대조한다
#
#  source 해서 쓴다 (dst-build · metrics · daily · ibd-summary · rate-trend · psd-source-scan).
#
#     . "$DIR/ana-header.sh"
#     rene_ana_guard || exit 1          # 경로 결정 + 있는지 + md5 대조 + 생성 헤더 갱신
#     rene_ana_build "$DIR/X.C" || exit 1   # 잠금 아래에서 ACLiC 미리 빌드 (병렬 워커가 서로 지우지 않게)
#
#  왜 있나 (CLAUDE.md §11.247 · §11.250)
#     매크로는 분석 쪽 helper_functions.cc · AnalysisCondition.h 를 컴파일 시점에 include 한다.
#     2026-12-08 에 다른 계정의 분석 트리가 이름(essential -> Essential)과 상수를 바꿔
#     모니터링이 'file not found' 로 멈췄다. 경로만 고치면 컷이 조용히 달라지므로
#     md5 로 판을 못박는다.
#
#  경로 (앞이 이긴다)
#     RENE_ANA_HELPERS   helper_functions.cc 의 전체 경로
#     RENE_COND          AnalysisCondition.h 의 전체 경로
#     RENE_ANA_DIR       위 둘이 없을 때 쓰는 폴더
#                        기본 /home/frontend/DAQ/ana-frozen/essential-8b15280-ops/essential  (운영 판 ops)
#                        동결본(frozen, 메인 분석 기준선) 은 …/essential-8b15280/essential
#     helper 가 include 하는 variables_for_production.hh 는 helper 와 같은 폴더,
#     AnalysisCondition.h 가 include 하는 PathCondition.h 는 cond 와 같은 폴더에서 찾는다.
#
#  대조
#     세 파일 md5 가 tools/monitor/ana-header.md5 에 등록된 프로필(ops · frozen) 중 하나와 모두 같아야 한다.
#     다르면 멈춘다. RENE_ANA_PROFILE=<이름> 이면 그 프로필만 받는다.
#     일부러 등록 안 된 판을 쓰려면 RENE_ANA_ALLOW_OTHER=1 (경고만 남기고 진행).
#     ops 는 2026-10~12-08 운영 표를 만든 판을 동결본 두 줄 수정으로 재구성한 것이다 (§11.250 이어서).
#
#  생성 헤더 tools/monitor/ReneAnaPaths.gen.h  (추적하지 않는다)
#     #define RENE_ANA_HELPERS / RENE_COND_HEADER 와 판 식별값(md5) 을 적는다.
#     RenePrdSingles.h · BuildRateTrend.C · PsdAnalyze.C 가 include 한다 (없으면 동결본 기본값).
#     내용이 같으면 손대지 않는다. 내용(경로나 md5)이 바뀌면 rene_ana_build 가 .so 를 강제로 다시 빌드한다
#     (<매크로>_C.anaid 식별값 비교. ACLiC 자체 의존 검사로는 이 헤더 변화가 안 잡힌다).
# ---------------------------------------------------------------------

RENE_ANA_DEFAULT_DIR=/home/frontend/DAQ/ana-frozen/essential-8b15280-ops/essential   # 운영 판 (ana-header-mkops.sh 가 만든다)

rene_ana__md5() { md5sum "$1" 2>/dev/null | awk '{print $1}'; }
rene_ana__want() { awk -v p="$2" -v r="$3" '!/^#/ && $1==p && $3==r {print $2; exit}' "$1"; }

rene_ana_guard() {
   local mondir expf adir h c v p
   mondir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
   expf=$mondir/ana-header.md5
   adir=${RENE_ANA_DIR:-$RENE_ANA_DEFAULT_DIR}
   h=${RENE_ANA_HELPERS:-$adir/helper_functions.cc}
   c=${RENE_COND:-$adir/AnalysisCondition.h}
   v=$(dirname "$h")/variables_for_production.hh
   p=$(dirname "$c")/PathCondition.h

   local f miss=0
   for f in "$h" "$c" "$v" "$p"; do
      if [ ! -r "$f" ]; then
         echo "[FAIL] 분석 헤더를 읽을 수 없다 : $f"
         miss=1
      fi
   done
   if [ "$miss" = 1 ]; then
      echo "       기본 폴더 $RENE_ANA_DEFAULT_DIR (운영 판. 없으면 tools/monitor/ana-header-mkops.sh 로 만든다)"
      echo "       다른 자리면 RENE_ANA_DIR=<폴더> 또는 RENE_ANA_HELPERS=<파일> RENE_COND=<파일>"
      return 1
   fi
   case "$h$c" in
      *\"*|*\\*) echo "[FAIL] 분석 헤더 경로에 따옴표나 역슬래시가 있다 : $h / $c"; return 1 ;;
   esac

   local mh mc mv
   mh=$(rene_ana__md5 "$h"); mc=$(rene_ana__md5 "$c"); mv=$(rene_ana__md5 "$v")
   if [ ! -r "$expf" ]; then
      echo "[FAIL] 기대 md5 목록이 없다 : $expf"
      return 1
   fi
   #  등록된 프로필 가운데 세 파일이 모두 맞는 것을 찾는다 (RENE_ANA_PROFILE 이 있으면 그것만)
   local prof="" pf profs
   profs=$(awk '!/^#/ && NF>=4 && !s[$1]++ {print $1}' "$expf")
   if [ -n "${RENE_ANA_PROFILE:-}" ]; then
      printf '%s\n' "$profs" | grep -qxF "$RENE_ANA_PROFILE" || {
         echo "[FAIL] RENE_ANA_PROFILE=$RENE_ANA_PROFILE 은 $expf 에 없다 (있는 것 : $(echo $profs))"; return 1; }
      profs=$RENE_ANA_PROFILE
   fi
   for pf in $profs; do
      if [ "$mh" = "$(rene_ana__want "$expf" "$pf" helpers)" ] &&
         [ "$mc" = "$(rene_ana__want "$expf" "$pf" cond)" ] &&
         [ "$mv" = "$(rene_ana__want "$expf" "$pf" vars)" ]; then prof=$pf; break; fi
   done
   if [ -z "$prof" ]; then
      if [ "${RENE_ANA_ALLOW_OTHER:-0}" = 1 ]; then
         echo "[WARN] 분석 헤더가 등록된 판(ana-header.md5)과 다르다 -- RENE_ANA_ALLOW_OTHER=1 이라 그대로 쓴다"
      else
         echo "[FAIL] 분석 헤더가 등록된 판(ana-header.md5)과 다르다. 컷·환산이 조용히 바뀔 수 있어 멈춘다"
      fi
      printf '       %-8s %s\n' helpers "$h" cond "$c" vars "$v"
      printf '       %-8s 실제 %s\n' helpers "$mh" cond "$mc" vars "$mv"
      for pf in $profs; do
         printf '       기대(%s) helpers %s  cond %s  vars %s\n' "$pf" \
            "$(rene_ana__want "$expf" "$pf" helpers)" "$(rene_ana__want "$expf" "$pf" cond)" "$(rene_ana__want "$expf" "$pf" vars)"
      done
      if [ "${RENE_ANA_ALLOW_OTHER:-0}" != 1 ]; then
         echo "       일부러 다른 판을 쓰려면 RENE_ANA_ALLOW_OTHER=1 을 붙여 실행한다 (그 판으로 만든 표는 기존 행과 섞지 말 것)"
         echo "       판을 등록하려면 $expf 를 고치는 커밋을 따로 만든다"
         return 1
      fi
      prof=unregistered
   fi

   #  생성 헤더 : 내용이 다를 때만 바꿔 끼운다 (같은 폴더 임시 파일 + mv = 원자적)
   local gen tmp
   gen=$mondir/ReneAnaPaths.gen.h
   tmp=$(mktemp "$mondir/.ReneAnaPaths.gen.h.XXXXXX" 2>/dev/null) || {
      echo "[FAIL] 생성 헤더를 쓸 수 없다 : $mondir"; return 1; }
   {
      echo "// 생성물 -- tools/monitor/ana-header.sh 가 쓴다. 손으로 고치지 말 것 (추적하지 않는다)"
      echo "// id profile=$prof helpers=$mh cond=$mc vars=$mv"
      echo "#define RENE_ANA_HELPERS \"$h\""
      echo "#define RENE_COND_HEADER \"$c\""
      echo "#define RENE_ANA_ID \"${mh:0:8}-${mc:0:8}-${mv:0:8}\""
   } > "$tmp"
   if cmp -s "$tmp" "$gen"; then
      rm -f "$tmp"
   else
      chmod 644 "$tmp"
      mv -f "$tmp" "$gen" || { rm -f "$tmp"; echo "[FAIL] 생성 헤더를 바꿔 끼울 수 없다 : $gen"; return 1; }
      echo "[INFO] 생성 헤더 갱신 : $gen  (ACLiC 가 이 헤더를 쓰는 매크로를 다시 빌드한다)"
   fi

   local hd cdir
   hd=$(dirname "$h"); cdir=$(dirname "$c")
   if [ "$hd" = "$cdir" ]; then
      echo "분석 헤더 : $hd  [$prof]  (helpers ${mh:0:8} · cond ${mc:0:8} · vars ${mv:0:8})"
   else
      echo "분석 헤더 : helpers $h · cond $c  [$prof]  (helpers ${mh:0:8} · cond ${mc:0:8} · vars ${mv:0:8})"
   fi
   #  내보내지 않는다 (export 하면 같은 셸의 다음 호출에서 RENE_ANA_DIR 보다 앞서 버린다)
   RENE_ANA_HELPERS_USED=$h; RENE_ANA_COND_USED=$c
   return 0
}

#  ACLiC 미리 빌드 (실행하지 않고 컴파일·적재만, CompileMacro).
#   - 판 식별값(생성 헤더 내용의 md5)을 .so 옆 <매크로>_C.anaid 에 적어 두고, 다르거나 없으면 강제로 다시 빌드한다.
#     ACLiC 의 의존 검사(rmkdepend)는 __has_include 로 감싼 생성 헤더를 .d 에 넣지 못해
#     헤더 판이 바뀌어도 낡은 .so 를 그대로 쓴다 (2026-12-25 실측). 그래서 식별값으로 따로 본다.
#   - 잠금을 쥔 하나만 빌드한다. 병렬 워커가 같은 .C 를 동시에 컴파일하면 _dict.cxx 를 서로 지운다 (§11.200).
#     나머지는 잠금이 풀린 뒤 식별값이 같음을 보고 '이미 최신' 으로 지나간다.
#   - 뒤이은 'X.C+(...)' 는 .so 가 최신이라 다시 빌드하지 않는다.
rene_ana_build() {
   local macro=$1
   local mondir lock gen id stamp
   mondir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
   lock=$mondir/.aclic.lock
   gen=$mondir/ReneAnaPaths.gen.h
   [ -r "$macro" ] || { echo "[FAIL] 매크로가 없다 : $macro"; return 1; }
   case "$macro" in *\"*|*\\*) echo "[FAIL] 매크로 경로에 따옴표가 있다 : $macro"; return 1 ;; esac
   [ -r "$gen" ] || { echo "[FAIL] 생성 헤더가 없다 : $gen (rene_ana_guard 를 먼저)"; return 1; }
   id=$(rene_ana__md5 "$gen")
   stamp=${macro%.C}_C.anaid
   (
      command -v flock >/dev/null 2>&1 && flock 9
      opt=k
      if [ "$(cat "$stamp" 2>/dev/null)" != "$id" ]; then
         opt=kf
         echo "[INFO] 분석 헤더 판이 바뀌었거나 처음이다 -- $(basename "$macro") 를 다시 빌드한다"
      fi
      root -l -b -q -e "if (gSystem->CompileMacro(\"$macro\", \"$opt\") == 0) gSystem->Exit(1);" 9>&- || exit 1
      [ "$opt" = k ] || { printf '%s\n' "$id" > "$stamp.tmp" && mv -f "$stamp.tmp" "$stamp"; }
      exit 0
   ) 9>"$lock"
   local rc=$?
   [ $rc -eq 0 ] || echo "[FAIL] ACLiC 빌드 실패 : $macro (rc=$rc)"
   return $rc
}
