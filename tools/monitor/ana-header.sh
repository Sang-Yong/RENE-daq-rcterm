# shellcheck shell=bash
# ---------------------------------------------------------------------
#  ana-header.sh  -  분석 헤더(파형->NPE · 컷 상수) 경로를 한 곳에서 정하고 대조하고, 판마다 따로 빌드한다
#
#  source 해서 쓴다 (dst-build · metrics · daily · ibd-summary · rate-trend · psd-scan · psd-source-scan).
#
#     . "$DIR/ana-header.sh"
#     rene_ana_guard || exit 1                     # 경로 결정 + 있는지 + md5 대조 + 판 빌드 자리 준비
#     rene_ana_build "$DIR/X.C" || exit 1          # 그 판의 자리에서 잠금 아래 ACLiC 빌드 (실행 안 함)
#     rene_ana_root  "$DIR/X.C" "<인자>"           # 같은 자리의 .so 로 실행 (= root -l -b -q 'X.C+(<인자>)')
#
#  왜 있나 (CLAUDE.md §11.247 · §11.250)
#     매크로는 분석 쪽 helper_functions.cc · AnalysisCondition.h 를 컴파일 시점에 include 한다.
#     2026-12-08 에 다른 계정의 분석 트리가 이름(essential -> Essential)과 상수를 바꿔
#     모니터링이 'file not found' 로 멈췄다. 경로만 고치면 컷이 조용히 달라지므로 md5 로 판을 못박는다.
#
#  경로 (앞이 이긴다)
#     RENE_ANA_HELPERS   helper_functions.cc 의 전체 경로
#     RENE_COND          AnalysisCondition.h 의 전체 경로
#     RENE_ANA_DIR       위 둘이 없을 때 쓰는 폴더
#     RENE_ANA_PROFILE   RENE_ANA_DIR 이 없을 때 그 프로필의 기본 폴더를 쓰고, 그 프로필만 받는다
#                          ops    /home/frontend/DAQ/ana-frozen/essential-8b15280-ops/essential  (기본, 운영 표)
#                          frozen /home/frontend/DAQ/ana-frozen/essential-8b15280/essential      (메인 분석 기준선)
#     helper 가 include 하는 variables_for_production.hh 는 helper 와 같은 폴더,
#     AnalysisCondition.h 가 include 하는 PathCondition.h 는 cond 와 같은 폴더에서 찾는다.
#
#  대조
#     네 파일(helpers · cond · vars · path) md5 가 tools/monitor/ana-header.md5 의 한 프로필과 모두 같아야 한다.
#     다르면 멈춘다. 일부러 등록 안 된 판을 쓰려면 RENE_ANA_ALLOW_OTHER=1 (경고만 남기고 진행).
#     ops 는 2026-10~12-08 운영 표를 만든 판을 동결본 두 줄 수정으로 재구성한 것이다 (§11.250 이어서).
#
#  판 빌드 자리  tools/monitor/.aclic/<id>/   (추적하지 않는다)
#     id = 생성 헤더 내용(경로 · 프로필 · md5)의 md5 앞 12 자. 내용이 곧 이름이라 한 번 만든 자리는 바뀌지 않는다.
#     그 안에 ReneAnaId.gen.h (#define RENE_ANA_HELPERS / RENE_COND_HEADER) 와 그 판의 ACLiC 산출물(.so · .d · .pcm).
#     ROOT 에 gSystem->SetBuildDir(<자리>) 와 -I<자리> 를 주고 실행하므로, 판이 다른 두 실행이 어떤 순서로
#     겹쳐도 각자 자기 판의 헤더로 컴파일된 .so 를 쓴다. 같은 판 병렬 워커는 그 자리의 잠금으로 한 번만 컴파일한다.
#     매크로는 이 헤더를 __has_include 로 읽는다 -- 래퍼 없이 root 로 직접 돌리면(-I 없음) 매크로 안의
#     frozen 기본값으로 컴파일된다 (래퍼의 기본 ops 와 다르다).
# ---------------------------------------------------------------------

RENE_ANA_DEFAULT_DIR=/home/frontend/DAQ/ana-frozen/essential-8b15280-ops/essential   # 운영 판 ops (ana-header-mkops.sh 가 만든다)
RENE_ANA_FROZEN_DIR=/home/frontend/DAQ/ana-frozen/essential-8b15280/essential

rene_ana__md5() { md5sum "$1" 2>/dev/null | awk '{print $1}'; }
rene_ana__want() { awk -v p="$2" -v r="$3" '!/^#/ && $1==p && $3==r {print $2; exit}' "$1"; }

rene_ana_guard() {
   local mondir expf adir h c v p
   mondir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
   expf=$mondir/ana-header.md5
   adir=${RENE_ANA_DIR:-}
   if [ -z "$adir" ]; then
      case "${RENE_ANA_PROFILE:-}" in
         frozen) adir=$RENE_ANA_FROZEN_DIR ;;
         *)      adir=$RENE_ANA_DEFAULT_DIR ;;
      esac
   fi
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
      echo "       다른 자리면 RENE_ANA_PROFILE=frozen · RENE_ANA_DIR=<폴더> · RENE_ANA_HELPERS=<파일> RENE_COND=<파일>"
      return 1
   fi
   case "$h$c$mondir" in
      *\"*|*\\*) echo "[FAIL] 경로에 따옴표나 역슬래시가 있다 : $h / $c / $mondir"; return 1 ;;
   esac

   local mh mc mv mp
   mh=$(rene_ana__md5 "$h"); mc=$(rene_ana__md5 "$c"); mv=$(rene_ana__md5 "$v"); mp=$(rene_ana__md5 "$p")
   if [ ! -r "$expf" ]; then
      echo "[FAIL] 기대 md5 목록이 없다 : $expf"
      return 1
   fi
   #  등록된 프로필 가운데 네 파일이 모두 맞는 것을 찾는다 (RENE_ANA_PROFILE 이 있으면 그것만)
   local prof="" pf profs r
   profs=$(awk '!/^#/ && NF>=4 && !s[$1]++ {print $1}' "$expf")
   if [ -n "${RENE_ANA_PROFILE:-}" ]; then
      printf '%s\n' "$profs" | grep -qxF "$RENE_ANA_PROFILE" || {
         echo "[FAIL] RENE_ANA_PROFILE=$RENE_ANA_PROFILE 은 $expf 에 없다 (있는 것 : $(echo $profs))"; return 1; }
      profs=$RENE_ANA_PROFILE
   fi
   for pf in $profs; do
      if [ "$mh" = "$(rene_ana__want "$expf" "$pf" helpers)" ] &&
         [ "$mc" = "$(rene_ana__want "$expf" "$pf" cond)" ] &&
         [ "$mv" = "$(rene_ana__want "$expf" "$pf" vars)" ] &&
         [ "$mp" = "$(rene_ana__want "$expf" "$pf" path)" ]; then prof=$pf; break; fi
   done
   if [ -z "$prof" ]; then
      if [ "${RENE_ANA_ALLOW_OTHER:-0}" = 1 ]; then
         echo "[WARN] 분석 헤더가 등록된 판(ana-header.md5)과 다르다 -- RENE_ANA_ALLOW_OTHER=1 이라 그대로 쓴다"
      else
         echo "[FAIL] 분석 헤더가 등록된 판(ana-header.md5)과 다르다. 컷·환산이 조용히 바뀔 수 있어 멈춘다"
      fi
      printf '       %-8s %s\n' helpers "$h" cond "$c" vars "$v" path "$p"
      printf '       %-8s 실제 %s\n' helpers "$mh" cond "$mc" vars "$mv" path "$mp"
      for pf in $profs; do
         printf '       기대(%s)' "$pf"
         for r in helpers cond vars path; do printf ' %s %s ' "$r" "$(rene_ana__want "$expf" "$pf" "$r")"; done
         echo
      done
      if [ "${RENE_ANA_ALLOW_OTHER:-0}" != 1 ]; then
         echo "       일부러 다른 판을 쓰려면 RENE_ANA_ALLOW_OTHER=1 을 붙여 실행한다 (그 판으로 만든 표는 기존 행과 섞지 말 것)"
         echo "       판을 등록하려면 $expf 를 고치는 커밋을 따로 만든다"
         return 1
      fi
      prof=unregistered
   fi

   #  판 빌드 자리 : 생성 헤더 내용으로 이름을 정한다. 이미 있으면 내용만 확인한다 (임시 파일 + mv)
   local content id idir gen tmp
   content=$(printf '%s\n' \
      "// 생성물 -- tools/monitor/ana-header.sh 가 쓴다. 손으로 고치지 말 것 (추적하지 않는다)" \
      "// profile=$prof helpers=$mh cond=$mc vars=$mv path=$mp" \
      "#define RENE_ANA_HELPERS \"$h\"" \
      "#define RENE_COND_HEADER \"$c\"")
   id=$(printf '%s\n' "$content" | md5sum | cut -c1-12)
   content="$content"$'\n'"#define RENE_ANA_ID \"$id\""
   idir=$mondir/.aclic/$id
   gen=$idir/ReneAnaId.gen.h
   mkdir -p "$idir" 2>/dev/null || { echo "[FAIL] 판 빌드 자리를 만들 수 없다 : $idir"; return 1; }
   if [ "$(cat "$gen" 2>/dev/null)" != "$content" ]; then
      tmp=$(mktemp "$idir/.gen.XXXXXX" 2>/dev/null) || { echo "[FAIL] 생성 헤더를 쓸 수 없다 : $idir"; return 1; }
      printf '%s\n' "$content" > "$tmp" && chmod 644 "$tmp" && mv -f "$tmp" "$gen" ||
         { rm -f "$tmp"; echo "[FAIL] 생성 헤더를 바꿔 끼울 수 없다 : $gen"; return 1; }
      echo "[INFO] 판 빌드 자리 준비 : $idir"
   fi

   local hd cdir
   hd=$(dirname "$h"); cdir=$(dirname "$c")
   if [ "$hd" = "$cdir" ]; then
      echo "분석 헤더 : $hd  [$prof]  (helpers ${mh:0:8} · cond ${mc:0:8} · vars ${mv:0:8} · path ${mp:0:8})  빌드 $id"
   else
      echo "분석 헤더 : helpers $h · cond $c  [$prof]  (helpers ${mh:0:8} · cond ${mc:0:8} · vars ${mv:0:8} · path ${mp:0:8})  빌드 $id"
   fi
   #  RENE_ANA_DIR 등은 내보내지 않는다 (같은 셸의 다음 호출을 가리면 안 된다). 빌드 자리만 내보낸다 --
   #  자식 셸(병렬 워커)이 같은 판 자리를 쓰게. 다음 rene_ana_guard 가 늘 덮어쓴다.
   RENE_ANA_HELPERS_USED=$h; RENE_ANA_COND_USED=$c; RENE_ANA_PROFILE_USED=$prof
   export RENE_ANA_BUILD_DIR=$idir
   return 0
}

#  ROOT 에 판 빌드 자리를 알리는 앞머리
rene_ana__setup() {
   printf 'gSystem->SetBuildDir("%s", kTRUE); gSystem->AddIncludePath("-I%s");' "$RENE_ANA_BUILD_DIR" "$RENE_ANA_BUILD_DIR"
}

#  판 자리에서 ACLiC 빌드 (실행하지 않고 컴파일·적재만, CompileMacro).
#   - 같은 판 병렬 워커는 <자리>/.lock 으로 하나만 컴파일한다 (§11.200). 기다림 상한 RENE_ANA_LOCK_WAIT 초 (기본 1800).
#   - 컴파일이 실패하면 .so 가 생기지 않거나 옛 .so 가 .C 보다 오래돼 뒤이은 'X.C+' 가 다시 컴파일을 시도한다 --
#     낡은 산출물로 조용히 통과하지 않는다. 자리 안의 헤더는 판 이름과 함께 고정이라 다른 판이 덮어쓸 수 없다.
rene_ana_build() {
   local macro=$1
   [ -n "${RENE_ANA_BUILD_DIR:-}" ] && [ -r "$RENE_ANA_BUILD_DIR/ReneAnaId.gen.h" ] ||
      { echo "[FAIL] 판 빌드 자리가 없다 (rene_ana_guard 를 먼저) : ${RENE_ANA_BUILD_DIR:-}"; return 1; }
   [ -r "$macro" ] || { echo "[FAIL] 매크로가 없다 : $macro"; return 1; }
   case "$macro" in *\"*|*\\*) echo "[FAIL] 매크로 경로에 따옴표가 있다 : $macro"; return 1 ;; esac
   local wait=${RENE_ANA_LOCK_WAIT:-1800} rc
   (
      if command -v flock >/dev/null 2>&1; then
         flock -w "$wait" 9 || { echo "[FAIL] 빌드 잠금을 ${wait} 초 안에 못 잡았다 : $RENE_ANA_BUILD_DIR/.lock (다른 빌드가 멎었나)"; exit 75; }
      fi
      root -l -b -q -e "$(rene_ana__setup) if (gSystem->CompileMacro(\"$macro\", \"k\") == 0) gSystem->Exit(1);" 9>&-
   ) 9>"$RENE_ANA_BUILD_DIR/.lock"
   rc=$?
   [ $rc -eq 0 ] || echo "[FAIL] ACLiC 빌드 실패 : $macro (rc=$rc)"
   return $rc
}

#  판 자리의 .so 로 실행. 인자 문자열은 'X.C+(...)' 의 괄호 안 그대로.
rene_ana_root() {
   local macro=$1 args=${2:-}
   [ -n "${RENE_ANA_BUILD_DIR:-}" ] || { echo "[FAIL] 판 빌드 자리가 없다 (rene_ana_guard 를 먼저)"; return 1; }
   root -l -b -q -e "$(rene_ana__setup)" "$macro+($args)"
}
