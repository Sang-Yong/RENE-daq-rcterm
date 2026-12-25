#!/usr/bin/env bash
# monitor-ana-header.test.sh - tools/monitor/ana-header.sh (분석 헤더 경로·md5 대조 · 판 식별값 재빌드) 시험
#   실데이터·ROOT 무접촉. 동결본 폴더는 읽기만 하고, 다른 판은 mktemp 에 사본을 둔다.
#   라이브러리는 mktemp 로 복사해 source 하므로 생성 헤더도 거기 생긴다 (작업 트리를 더럽히지 않는다).
#   래퍼 시험은 실패 경로만 본다 (실패 경로는 생성 헤더를 쓰지 않는다).
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
FROZEN=/home/frontend/DAQ/ana-frozen/essential-8b15280/essential
[ -r "$FROZEN/helper_functions.cc" ] || { echo "SKIP: 동결본 없음 ($FROZEN)"; exit 0; }
T=$(mktemp -d); trap 'chmod -R u+w "$T" 2>/dev/null; rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS+1)); }
bad() { echo "  FAIL $1"; FAIL=$((FAIL+1)); }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

echo "[0] ana-header-mkops.sh : 운영 판(ops) 폴더 재구성"
MK=$DIR/tools/monitor/ana-header-mkops.sh
out=$("$MK" --dst "$T/ops" --dry-run 2>&1); rc=$?
chk "dry-run rc 0 + 아무것도 안 만든다" '[ $rc -eq 0 ] && [ ! -e "$T/ops" ]'
out=$("$MK" --dst "$T/ops" 2>&1); rc=$?
chk "만든다 rc 0" '[ $rc -eq 0 ] && [ -r "$T/ops/essential/AnalysisCondition.h" ]'
OPS=$T/ops/essential
chk "바뀐 줄은 정확히 둘 (S1_E_MAX_MEV 10 · n-Gd DT_MIN_US 2)" '[ "$(diff "$FROZEN/AnalysisCondition.h" "$OPS/AnalysisCondition.h" | grep -c "^>")" = 2 ] && grep -qF "const double S1_E_MAX_MEV = 10.0;" "$OPS/AnalysisCondition.h"'
chk "다른 파일은 동결본과 바이트 동일" 'for f in "$FROZEN"/*; do b=$(basename "$f"); [ "$b" = AnalysisCondition.h ] || cmp -s "$f" "$OPS/$b" || exit 1; done'
chk "읽기 전용 + PROVENANCE · MD5SUMS" '[ ! -w "$OPS/AnalysisCondition.h" ] && [ -r "$T/ops/PROVENANCE.txt" ] && grep -qF "표 재현으로 재구성" "$T/ops/PROVENANCE.txt" && [ -r "$T/ops/MD5SUMS" ]'
out=$("$MK" --dst "$T/ops" 2>&1); rc=$?
chk "다시 돌리면 확인만 (rc 0, 이미 있다)" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -qF "이미 있다"'
mkdir -p "$T/opsbad/essential"; cp "$FROZEN"/* "$T/opsbad/essential/"
out=$("$MK" --dst "$T/opsbad" 2>&1); rc=$?
chk "이미 있는데 md5 다르면 손대지 않고 rc 1" '[ $rc -eq 1 ] && cmp -s "$FROZEN/AnalysisCondition.h" "$T/opsbad/essential/AnalysisCondition.h"'

chk "mkops 가 PathCondition.h 도 대조한다" 'grep -qF "path:PathCondition.h" "$MK"'

LIB=$T/lib; mkdir -p "$LIB"
cp "$DIR/tools/monitor/ana-header.sh" "$DIR/tools/monitor/ana-header.md5" "$LIB/"
#  기본 폴더만 시험용 ops 로 바꾼 사본 (운영 기본값 /home/frontend/DAQ/ana-frozen/essential-8b15280-ops 는 아직 없을 수 있다)
sed -i "s|^RENE_ANA_DEFAULT_DIR=.*|RENE_ANA_DEFAULT_DIR=$OPS|" "$LIB/ana-header.sh"
chk "운영 기본값은 ops 폴더" 'grep -q "^RENE_ANA_DEFAULT_DIR=/home/frontend/DAQ/ana-frozen/essential-8b15280-ops/essential" "$DIR/tools/monitor/ana-header.sh"'
CLR='unset RENE_ANA_DIR RENE_ANA_HELPERS RENE_COND RENE_ANA_ALLOW_OTHER RENE_ANA_PROFILE RENE_ANA_BUILD_DIR'
run_guard() { ( eval "$CLR"; for kv in "$@"; do export "$kv"; done; . "$LIB/ana-header.sh"; rene_ana_guard ) ; }
#  가드가 고른 판 빌드 자리 (그 자리의 생성 헤더를 본다)
bdir()      { ( eval "$CLR"; for kv in "$@"; do export "$kv"; done; . "$LIB/ana-header.sh"; rene_ana_guard > /dev/null 2>&1 && echo "$RENE_ANA_BUILD_DIR" ) ; }

echo "[1] 기본값 = 운영 판(ops), 동결본(frozen)도 등록돼 통과"
out=$(run_guard 2>&1); rc=$?
chk "rc 0" '[ $rc -eq 0 ]'
chk "로그 한 줄 (폴더 · 프로필 · md5 앞 8 자 · 빌드 id)" 'printf "%s" "$out" | grep -F "분석 헤더 : $OPS" | grep -F "[ops]" | grep -F "cond 2cba2a1a" | grep -F "path 61a48532" | grep -qE "빌드 [0-9a-f]{12}$"'
BO=$(bdir); G=$BO/ReneAnaId.gen.h
chk "판 빌드 자리 = 라이브러리 옆 .aclic/<id>" '[ "$(dirname "$BO")" = "$LIB/.aclic" ] && [ -r "$G" ]'
chk "생성 헤더에 ops cond 경로 + 프로필" 'grep -qF "#define RENE_COND_HEADER \"$OPS/AnalysisCondition.h\"" "$G" && grep -qF "profile=ops" "$G"'
chk "라이브러리 폴더에는 생성 헤더를 두지 않는다 (직접 실행은 매크로 기본값)" '! ls "$LIB"/*.gen.h > /dev/null 2>&1'
out=$(run_guard RENE_ANA_PROFILE=frozen 2>&1); rc=$?
BF=$(bdir RENE_ANA_PROFILE=frozen)
chk "RENE_ANA_PROFILE=frozen 하나로 동결본 폴더 + [frozen]" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -F "분석 헤더 : $FROZEN" | grep -qF "[frozen]" && grep -qF "\"$FROZEN/helper_functions.cc\"" "$BF/ReneAnaId.gen.h"'
chk "판이 다르면 빌드 자리가 다르다" '[ -n "$BF" ] && [ "$BF" != "$BO" ]'
chk "RENE_ANA_DIR=동결본 -> [frozen]" 'run_guard RENE_ANA_DIR=$FROZEN 2>&1 | grep -qF "[frozen]"'
chk "RENE_ANA_PROFILE=ops 면 동결본 폴더를 거부" '! run_guard RENE_ANA_DIR=$FROZEN RENE_ANA_PROFILE=ops > /dev/null 2>&1'
chk "없는 프로필 이름은 거부" '! run_guard RENE_ANA_PROFILE=nope > /dev/null 2>&1'
m1=$(stat -c %Y.%i "$G"); sleep 1
run_guard > /dev/null 2>&1
chk "같은 판이면 생성 헤더를 다시 쓰지 않는다 (mtime·inode 그대로)" '[ "$(stat -c %Y.%i "$G")" = "$m1" ]'
chk "같은 판이면 같은 자리" '[ "$(bdir)" = "$BO" ]'

echo "[2] 폴더 없음 -> 분명한 실패"
nb=$(ls "$LIB/.aclic" | wc -l)
out=$(run_guard RENE_ANA_DIR=$T/nope 2>&1); rc=$?
chk "rc 1" '[ $rc -eq 1 ]'
chk "읽을 수 없다 + 경로" 'printf "%s" "$out" | grep -F "읽을 수 없다" | grep -qF "$T/nope/helper_functions.cc"'
chk "우회 변수로도 폴더 없음은 못 넘긴다" '! run_guard RENE_ANA_DIR=$T/nope RENE_ANA_ALLOW_OTHER=1 > /dev/null 2>&1'
chk "실패하면 빌드 자리를 만들지 않는다" '[ "$(ls "$LIB/.aclic" | wc -l)" = "$nb" ]'

echo "[3] md5 다름 -> 거부"
ALT=$T/alt; mkdir -p "$ALT"; cp "$FROZEN"/* "$ALT/"; chmod u+w "$ALT"/*
sed -i 's/^const double S1_E_MAX_MEV = 12.0;/const double S1_E_MAX_MEV = 10.5;/' "$ALT/AnalysisCondition.h"
out=$(run_guard RENE_ANA_DIR=$ALT 2>&1); rc=$?
chk "rc 1" '[ $rc -eq 1 ]'
chk "등록된 판과 다르다" 'printf "%s" "$out" | grep -qF "등록된 판(ana-header.md5)과 다르다"'
chk "실제 md5 와 프로필별 기대 md5 를 보인다" 'printf "%s" "$out" | grep -qF "실제 $(md5sum "$ALT/AnalysisCondition.h" | cut -d" " -f1)" && printf "%s" "$out" | grep -F "기대(frozen)" | grep -qF "cond 5658ecff566d5205d717398d4830a1f7" && printf "%s" "$out" | grep -F "기대(ops)" | grep -qF "cond 2cba2a1ae6e9fe5d60ab7a9540bf0d76"'
chk "우회 방법을 알린다" 'printf "%s" "$out" | grep -qF "RENE_ANA_ALLOW_OTHER=1"'
chk "거부되면 빌드 자리를 만들지 않는다" '[ "$(ls "$LIB/.aclic" | wc -l)" = "$nb" ]'
VD=$T/vd; mkdir -p "$VD"; cp "$FROZEN"/* "$VD/"; chmod u+w "$VD"/*; echo "// x" >> "$VD/variables_for_production.hh"
chk "helper 옆 variables_for_production.hh 만 달라도 거부" '! run_guard RENE_ANA_DIR=$VD > /dev/null 2>&1'
PD=$T/pd; mkdir -p "$PD"; cp "$FROZEN"/* "$PD/"; chmod u+w "$PD"/*; echo "// x" >> "$PD/PathCondition.h"
chk "cond 옆 PathCondition.h 만 달라도 거부 (md5 대조)" '! run_guard RENE_ANA_DIR=$PD > /dev/null 2>&1'

echo "[4] 우회 변수 -> 통과"
out=$(run_guard RENE_ANA_DIR=$ALT RENE_ANA_ALLOW_OTHER=1 2>&1); rc=$?
BA=$(bdir RENE_ANA_DIR=$ALT RENE_ANA_ALLOW_OTHER=1)
chk "rc 0 + 경고" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -qF "[WARN]"'
chk "자기 빌드 자리 + profile=unregistered" '[ "$BA" != "$BO" ] && grep -qF "\"$ALT/AnalysisCondition.h\"" "$BA/ReneAnaId.gen.h" && grep -qF "profile=unregistered" "$BA/ReneAnaId.gen.h"'
chk "다른 판의 가드가 ops 자리를 건드리지 않는다" 'grep -qF "\"$OPS/AnalysisCondition.h\"" "$G" && [ "$(stat -c %Y.%i "$G")" = "$m1" ]'

echo "[5] 파일별 지정 (RENE_ANA_HELPERS · RENE_COND)"
SP=$T/split; mkdir -p "$SP/h" "$SP/c"; cp "$FROZEN"/helper_functions.cc "$FROZEN"/variables_for_production.hh "$SP/h/"
cp "$FROZEN"/AnalysisCondition.h "$FROZEN"/PathCondition.h "$SP/c/"
BS=$(bdir RENE_ANA_HELPERS=$SP/h/helper_functions.cc RENE_COND=$SP/c/AnalysisCondition.h)
chk "같은 판이면 폴더가 달라도 된다 + 두 경로를 따로 적는다" '[ -n "$BS" ] && grep -qF "\"$SP/h/helper_functions.cc\"" "$BS/ReneAnaId.gen.h" && grep -qF "\"$SP/c/AnalysisCondition.h\"" "$BS/ReneAnaId.gen.h"'
rm "$SP/c/PathCondition.h"
chk "cond 옆 PathCondition.h 가 없으면 실패" '! run_guard RENE_ANA_HELPERS=$SP/h/helper_functions.cc RENE_COND=$SP/c/AnalysisCondition.h > /dev/null 2>&1'
chk "RENE_ANA_DIR 등을 내보내지 않아 다음 호출이 기본값으로 되돌아온다" '( eval "$CLR"; . "$LIB/ana-header.sh"; RENE_ANA_DIR=$FROZEN rene_ana_guard > /dev/null; rene_ana_guard | grep -qF "[ops]" )'

echo "[6] rene_ana_build / rene_ana_root (가짜 root = ACLiC 흉내)"
FB=$T/fakebin; mkdir -p "$FB"
#  가짜 root : SetBuildDir 이 있으면 그 자리, 없으면 매크로 폴더에 .so 를 둔다. '컴파일' = 그때 보이는 생성 헤더의
#  RENE_COND_HEADER 줄을 .so 에 적는 것 (컴파일러처럼 매크로 폴더 → -I 자리 순, 없으면 frozen-default). 실행 = .so 내용.
cat > "$FB/root" <<'EOF'
#!/usr/bin/env bash
expr=""; mac=""
while [ $# -gt 0 ]; do case "$1" in -e) expr=$2; shift 2 ;; -*) shift ;; *) mac=$1; shift ;; esac; done
printf '%s | %s\n' "$expr" "$mac" >> "$FAKEROOT_LOG"
bd=$(printf '%s' "$expr" | sed -n 's/.*SetBuildDir("\([^"]*\)".*/\1/p')
inc=$(printf '%s' "$expr" | sed -n 's/.*AddIncludePath("-I\([^"]*\)").*/\1/p')
cm=$(printf '%s' "$expr" | sed -n 's/.*CompileMacro("\([^"]*\)", "\([a-z]*\)").*/\1 \2/p')
if [ -n "$cm" ]; then src=${cm% *}; opt=${cm#* }; else src=${mac%%+(*}; opt=k; fi
[ -n "$bd" ] || bd=$(dirname "$src")
so=$bd/$(basename "$src" .C)_C.so
gen=""
for d in $(dirname "$src") $inc; do for n in ReneAnaId.gen.h ReneAnaPaths.gen.h; do
   [ -z "$gen" ] && [ -r "$d/$n" ] && gen=$d/$n; done; done
if [ "$opt" = kf ] || [ ! -e "$so" ]; then
   [ "${FAKEROOT_RC:-0}" = 0 ] || exit "$FAKEROOT_RC"
   sleep "${FAKEROOT_COMPILE_S:-0}"
   { grep -h RENE_COND_HEADER "$gen" 2>/dev/null || echo frozen-default; } > "$so"
fi
[ -n "$mac" ] && echo "RUN $(cat "$so")"
exit 0
EOF
chmod +x "$FB/root"
M=$LIB; echo 'void X(){}' > "$M/X.C"     # 실물처럼 매크로가 라이브러리(tools/monitor) 옆에 있다
blog=$T/root.log; : > "$blog"
export FAKEROOT_LOG=$blog
#  한 '실행' = 래퍼가 하는 일 (가드 -> 빌드 -> 실행). 옛 라이브러리(rene_ana_root 없음)는 root 'X.C+()' 를 그대로 부른다
actor() {   # actor <단계 guard|build|run|all> [VAR=값 ...]
   local step=$1; shift
   ( eval "$CLR"; export PATH="$FB:$PATH"; for kv in "$@"; do export "$kv"; done
     . "$LIB/ana-header.sh"
     [ -n "${ACTOR_BD:-}" ] && export RENE_ANA_BUILD_DIR=$ACTOR_BD
     case "$step" in
        guard) rene_ana_guard > /dev/null && echo "${RENE_ANA_BUILD_DIR:-}" ;;
        build) rene_ana_build "$M/X.C" > /dev/null ;;
        run)   if type rene_ana_root > /dev/null 2>&1; then rene_ana_root "$M/X.C" ""; else root -l -b -q "$M/X.C+()"; fi ;;
        all)   rene_ana_guard > /dev/null && rene_ana_build "$M/X.C" > /dev/null &&
               { if type rene_ana_root > /dev/null 2>&1; then rene_ana_root "$M/X.C" ""; else root -l -b -q "$M/X.C+()"; fi ; } ;;
     esac ) ; }
OPSLINE="RUN #define RENE_COND_HEADER \"$OPS/AnalysisCondition.h\""
ALTLINE="RUN #define RENE_COND_HEADER \"$ALT/AnalysisCondition.h\""
out=$(actor all)
chk "기본 실행 = ops 헤더로 컴파일된 것" '[ "$out" = "$OPSLINE" ]'
chk "빌드·실행 모두 SetBuildDir + -I 판 자리" '[ "$(grep -cF "SetBuildDir(\"$BO\", kTRUE); gSystem->AddIncludePath(\"-I$BO\")" "$blog")" -ge 2 ]'
chk ".so 는 판 자리 안에 (매크로 폴더에 없다)" '[ -e "$BO/X_C.so" ] && [ ! -e "$M/X_C.so" ]'
out=$(actor all RENE_ANA_DIR=$ALT RENE_ANA_ALLOW_OTHER=1)
chk "다른 판 실행 = 다른 판 헤더" '[ "$out" = "$ALTLINE" ]'
chk "그 뒤 기본 실행도 ops 그대로 (재빌드 없이)" '[ "$(actor all)" = "$OPSLINE" ]'
( flock 9; sleep 4 ) 9>"$BO/.lock" &
sleep 0.5
t0=$(date +%s); out=$(actor build RENE_ANA_LOCK_WAIT=1 2>&1); rc=$?; t1=$(date +%s)
wait
chk "빌드 잠금 시간제한 -> rc≠0 + 메시지" '[ $rc -ne 0 ] && [ $((t1-t0)) -le 3 ]'
out=$( eval "$CLR"; export PATH="$FB:$PATH" RENE_ANA_LOCK_WAIT=1; . "$LIB/ana-header.sh"; rene_ana_guard > /dev/null
       ( flock 9; sleep 3 ) 9>"$RENE_ANA_BUILD_DIR/.lock" & sleep 0.5; rene_ana_build "$M/X.C"; echo "rc=$?"; wait )
chk "시간제한 메시지에 잠금 자리" 'printf "%s" "$out" | grep -qF "빌드 잠금을 1 초 안에 못 잡았다" && printf "%s" "$out" | grep -qE "rc=[1-9]"'
rm -f "$BO/X_C.so"
out=$(actor build FAKEROOT_RC=3 2>&1); rc=$?
chk "컴파일 실패 -> rc≠0, .so 없음" '[ $rc -ne 0 ] && [ ! -e "$BO/X_C.so" ]'
chk "가드 없이 빌드·실행하지 않는다" '! ( eval "$CLR"; . "$LIB/ana-header.sh"; rene_ana_build "$M/X.C" ) > /dev/null 2>&1 && ! ( eval "$CLR"; . "$LIB/ana-header.sh"; rene_ana_root "$M/X.C" "" ) > /dev/null 2>&1'

echo "[7] 판끼리의 경합 (B1) -- 각자 자기 판 헤더로 컴파일된 것을 실행한다"
rm -rf "$LIB/.aclic"; : > "$blog"
#  경합 1 : A(ops) 빌드 -> B(다른 판) 가드·빌드 -> A 본 실행
BDA=$(actor guard); actor build ACTOR_BD="$BDA" > /dev/null
actor all RENE_ANA_DIR=$ALT RENE_ANA_ALLOW_OTHER=1 > /dev/null
out=$(actor run ACTOR_BD="$BDA")
chk "경합 1 : A 의 본 실행은 ops 헤더" '[ "$out" = "$OPSLINE" ]'
#  경합 2 : A 가 빌드 잠금을 기다리는 동안 B 가 가드·빌드 -> A 빌드·실행, 그 뒤 기준 회차 셋
rm -rf "$LIB/.aclic"
BDA=$(actor guard)
( flock 9; sleep 2 ) 9>"$BDA/.lock" &
sleep 0.3
( actor build ACTOR_BD="$BDA" FAKEROOT_COMPILE_S=1 > /dev/null ) &
sleep 0.3
actor all RENE_ANA_DIR=$ALT RENE_ANA_ALLOW_OTHER=1 > /dev/null
wait
ok2=1
for i in 1 2 3; do [ "$(actor all)" = "$OPSLINE" ] || ok2=0; done
chk "경합 2 : 그 뒤 기준 회차 셋 모두 ops 헤더" '[ "$ok2" = 1 ]'
chk "경합 2 : 다른 판 실행도 자기 판" '[ "$(actor all RENE_ANA_DIR=$ALT RENE_ANA_ALLOW_OTHER=1)" = "$ALTLINE" ]'
#  같은 판 병렬 워커 셋 : 컴파일은 한 번
rm -rf "$LIB/.aclic"; : > "$blog"
BDA=$(actor guard)
for i in 1 2 3; do ( actor build ACTOR_BD="$BDA" FAKEROOT_COMPILE_S=1 > /dev/null ) & done
wait
chk "같은 판 병렬 빌드 셋 -> .so 하나, 모두 ops" '[ "$(cat "$BDA/X_C.so")" = "#define RENE_COND_HEADER \"$OPS/AnalysisCondition.h\"" ] && [ "$(grep -c CompileMacro "$blog")" = 3 ]'

echo "[8] 래퍼 실패 경로 (ROOT 전에 멈춘다)"
OUT=$T/out; mkdir -p "$OUT"; : > "$OUT/run_summary.tsv"
md=$(ls -d "$DIR/tools/monitor/.aclic"/* 2>/dev/null | wc -l)
for w in dst-build.sh metrics.sh; do
   out=$(env RUNSUM_OUT="$OUT" RENE_ANA_DIR=$T/nope "$DIR/tools/monitor/$w" --list 4334 2>&1); rc=$?
   chk "$w 폴더 없음 -> rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "읽을 수 없다"'
   out=$(env RUNSUM_OUT="$OUT" RENE_ANA_DIR=$ALT "$DIR/tools/monitor/$w" --list 4334 --dry-run 2>&1); rc=$?
   chk "$w md5 다름 -> --dry-run 도 rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "등록된 판"'
done
out=$(env RUNSUM_OUT="$OUT" RENE_ANA_DIR=$ALT "$DIR/tools/monitor/daily.sh" --dry-run 2>&1); rc=$?
chk "daily.sh md5 다름 -> rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "등록된 판"'
: > "$OUT/metrics_summary.tsv"
out=$(env RUNSUM_OUT="$OUT" RENE_ANA_DIR=$T/nope "$DIR/tools/monitor/rate-trend.sh" 2>&1); rc=$?
chk "rate-trend.sh 폴더 없음 -> rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "읽을 수 없다"'
out=$(env RUNSUM_OUT="$OUT" RENE_ANA_DIR=$T/nope "$DIR/tools/monitor/ibd-summary.sh" --list 4334 --dry-run 2>&1); rc=$?
chk "ibd-summary.sh 폴더 없음 -> rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "읽을 수 없다"'
out=$(env PSD_OUT="$OUT/psd" RENE_ANA_DIR=$T/nope "$DIR/tools/psd/psd-scan.sh" 4334 0 0 2>&1); rc=$?
chk "psd-scan.sh 폴더 없음 -> rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "읽을 수 없다"'
chk "psd-source-scan.sh 는 스캔 전에 가드·빌드" '[ "$(grep -n "rene_ana_guard" "$DIR/tools/psd/psd-source-scan.sh" | head -1 | cut -d: -f1)" -lt "$(grep -n "xargs -P" "$DIR/tools/psd/psd-source-scan.sh" | cut -d: -f1)" ]'
chk "실패 경로는 작업 트리에 빌드 자리를 만들지 않았다" '[ "$md" = "$(ls -d "$DIR/tools/monitor/.aclic"/* 2>/dev/null | wc -l)" ]'

echo "[9] cron 환경 (env -i, cd /)"
out=$(cd / && env -i PATH=/usr/bin:/bin HOME="$HOME" bash -c ". '$LIB/ana-header.sh'; rene_ana_guard" 2>&1); rc=$?
chk "rc 0 + ops" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -F "$OPS" | grep -qF "[ops]"'
out=$(cd / && env -i PATH=/usr/bin:/bin HOME="$HOME" RENE_ANA_PROFILE=frozen bash -c ". '$LIB/ana-header.sh'; rene_ana_guard" 2>&1); rc=$?
chk "RENE_ANA_PROFILE=frozen 도 같다" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -F "$FROZEN" | grep -qF "[frozen]"'

echo
echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
