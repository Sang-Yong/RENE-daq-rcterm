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

LIB=$T/lib; mkdir -p "$LIB"
cp "$DIR/tools/monitor/ana-header.sh" "$DIR/tools/monitor/ana-header.md5" "$LIB/"
#  기본 폴더만 시험용 ops 로 바꾼 사본 (운영 기본값 /home/frontend/DAQ/ana-frozen/essential-8b15280-ops 는 아직 없을 수 있다)
sed -i "s|^RENE_ANA_DEFAULT_DIR=.*|RENE_ANA_DEFAULT_DIR=$OPS|" "$LIB/ana-header.sh"
chk "운영 기본값은 ops 폴더" 'grep -q "^RENE_ANA_DEFAULT_DIR=/home/frontend/DAQ/ana-frozen/essential-8b15280-ops/essential" "$DIR/tools/monitor/ana-header.sh"'
G=$LIB/ReneAnaPaths.gen.h
run_guard() { ( unset RENE_ANA_DIR RENE_ANA_HELPERS RENE_COND RENE_ANA_ALLOW_OTHER RENE_ANA_PROFILE; for kv in "$@"; do export "$kv"; done
               . "$LIB/ana-header.sh"; rene_ana_guard ) ; }

echo "[1] 기본값 = 운영 판(ops), 동결본(frozen)도 등록돼 통과"
out=$(run_guard 2>&1); rc=$?
chk "rc 0" '[ $rc -eq 0 ]'
chk "로그 한 줄 (폴더 · 프로필 · md5 앞 8 자)" 'printf "%s" "$out" | grep -F "분석 헤더 : $OPS" | grep -F "[ops]" | grep -qF "cond 2cba2a1a"'
chk "생성 헤더에 ops cond 경로 + 프로필" 'grep -qF "#define RENE_COND_HEADER \"$OPS/AnalysisCondition.h\"" "$G" && grep -qF "profile=ops" "$G"'
out=$(run_guard RENE_ANA_DIR=$FROZEN 2>&1); rc=$?
chk "동결본 폴더 -> [frozen] 으로 통과" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -qF "[frozen]" && grep -qF "\"$FROZEN/helper_functions.cc\"" "$G"'
chk "RENE_ANA_PROFILE=ops 면 동결본을 거부" '! run_guard RENE_ANA_DIR=$FROZEN RENE_ANA_PROFILE=ops > /dev/null 2>&1'
chk "없는 프로필 이름은 거부" '! run_guard RENE_ANA_PROFILE=nope > /dev/null 2>&1'
run_guard > /dev/null 2>&1
m1=$(stat -c %Y.%i "$G"); sleep 1
run_guard > /dev/null 2>&1
chk "같은 판이면 생성 헤더를 다시 쓰지 않는다 (mtime·inode 그대로)" '[ "$(stat -c %Y.%i "$G")" = "$m1" ]'

echo "[2] 폴더 없음 -> 분명한 실패"
out=$(run_guard RENE_ANA_DIR=$T/nope 2>&1); rc=$?
chk "rc 1" '[ $rc -eq 1 ]'
chk "읽을 수 없다 + 경로" 'printf "%s" "$out" | grep -F "읽을 수 없다" | grep -qF "$T/nope/helper_functions.cc"'
chk "우회 변수로도 폴더 없음은 못 넘긴다" '! run_guard RENE_ANA_DIR=$T/nope RENE_ANA_ALLOW_OTHER=1 > /dev/null 2>&1'
chk "실패해도 생성 헤더는 그대로" '[ "$(stat -c %Y.%i "$G")" = "$m1" ]'

echo "[3] md5 다름 -> 거부"
ALT=$T/alt; mkdir -p "$ALT"; cp "$FROZEN"/* "$ALT/"; chmod u+w "$ALT"/*
echo "// changed" >> "$ALT/AnalysisCondition.h"
out=$(run_guard RENE_ANA_DIR=$ALT 2>&1); rc=$?
chk "rc 1" '[ $rc -eq 1 ]'
chk "등록된 판과 다르다" 'printf "%s" "$out" | grep -qF "등록된 판(ana-header.md5)과 다르다"'
chk "실제 md5 와 프로필별 기대 md5 를 보인다" 'printf "%s" "$out" | grep -qF "실제 $(md5sum "$ALT/AnalysisCondition.h" | cut -d" " -f1)" && printf "%s" "$out" | grep -F "기대(frozen)" | grep -qF "cond 5658ecff566d5205d717398d4830a1f7" && printf "%s" "$out" | grep -F "기대(ops)" | grep -qF "cond 2cba2a1ae6e9fe5d60ab7a9540bf0d76"'
chk "우회 방법을 알린다" 'printf "%s" "$out" | grep -qF "RENE_ANA_ALLOW_OTHER=1"'
chk "거부되면 생성 헤더는 그대로" '[ "$(stat -c %Y.%i "$G")" = "$m1" ]'
cp "$FROZEN/variables_for_production.hh" "$ALT/v2"; chmod u+w "$ALT/v2"; echo "// x" >> "$ALT/v2"
VD=$T/vd; mkdir -p "$VD"; cp "$FROZEN"/* "$VD/"; chmod u+w "$VD"/*; cp "$ALT/v2" "$VD/variables_for_production.hh"
chk "helper 옆 variables_for_production.hh 만 달라도 거부" '! run_guard RENE_ANA_DIR=$VD > /dev/null 2>&1'

echo "[4] 우회 변수 -> 통과"
out=$(run_guard RENE_ANA_DIR=$ALT RENE_ANA_ALLOW_OTHER=1 2>&1); rc=$?
chk "rc 0" '[ $rc -eq 0 ]'
chk "경고를 남긴다" 'printf "%s" "$out" | grep -qF "[WARN]"'
chk "생성 헤더가 다른 판을 가리킨다" 'grep -qF "\"$ALT/AnalysisCondition.h\"" "$G"'
chk "식별값이 바뀐다 (profile=unregistered)" 'grep -qF "profile=unregistered" "$G"'

echo "[5] 파일별 지정 (RENE_ANA_HELPERS · RENE_COND)"
SP=$T/split; mkdir -p "$SP/h" "$SP/c"; cp "$FROZEN"/helper_functions.cc "$FROZEN"/variables_for_production.hh "$SP/h/"
cp "$FROZEN"/AnalysisCondition.h "$FROZEN"/PathCondition.h "$SP/c/"
out=$(run_guard RENE_ANA_HELPERS=$SP/h/helper_functions.cc RENE_COND=$SP/c/AnalysisCondition.h 2>&1); rc=$?
chk "rc 0 (같은 판이면 폴더가 달라도 된다)" '[ $rc -eq 0 ]'
chk "생성 헤더가 두 경로를 따로 적는다" 'grep -qF "\"$SP/h/helper_functions.cc\"" "$G" && grep -qF "\"$SP/c/AnalysisCondition.h\"" "$G"'
rm "$SP/c/PathCondition.h"
chk "cond 옆 PathCondition.h 가 없으면 실패" '! run_guard RENE_ANA_HELPERS=$SP/h/helper_functions.cc RENE_COND=$SP/c/AnalysisCondition.h > /dev/null 2>&1'
chk "변수를 내보내지 않아 다음 호출이 기본값으로 되돌아온다" 'run_guard > /dev/null 2>&1 && grep -qF "\"$OPS/AnalysisCondition.h\"" "$G"'

echo "[6] rene_ana_build : 판 식별값으로 강제 재빌드 + 잠금 (가짜 root)"
FB=$T/fakebin; mkdir -p "$FB"
cat > "$FB/root" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "$FAKEROOT_LOG"
exit "${FAKEROOT_RC:-0}"
EOF
chmod +x "$FB/root"
M=$T/mac; mkdir -p "$M"; echo 'void X(){}' > "$M/X.C"
blog=$T/root.log
build() { ( export PATH="$FB:$PATH" FAKEROOT_LOG=$blog; [ -n "${1:-}" ] && export FAKEROOT_RC=$1
            . "$LIB/ana-header.sh"; rene_ana_build "$M/X.C" ) ; }
run_guard > /dev/null 2>&1
: > "$blog"; build > /dev/null 2>&1; rc=$?
chk "첫 빌드는 강제 (kf)" '[ $rc -eq 0 ] && grep -qF "\"kf\"" "$blog"'
chk "식별값 기록 X_C.anaid" '[ "$(cat "$M/X_C.anaid")" = "$(md5sum "$G" | cut -d" " -f1)" ]'
: > "$blog"; build > /dev/null 2>&1
chk "같은 판이면 강제하지 않는다 (k)" 'grep -qF "\"k\")" "$blog" && ! grep -qF "\"kf\"" "$blog"'
run_guard RENE_ANA_DIR=$ALT RENE_ANA_ALLOW_OTHER=1 > /dev/null 2>&1
: > "$blog"; build > /dev/null 2>&1
chk "판이 바뀌면 다시 강제" 'grep -qF "\"kf\"" "$blog"'
run_guard > /dev/null 2>&1; old=$(cat "$M/X_C.anaid")
: > "$blog"; out=$(build 3 2>&1); rc=$?
chk "빌드 실패 -> rc≠0 + 메시지" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "ACLiC 빌드 실패"'
chk "빌드 실패면 식별값을 갱신하지 않는다" '[ "$(cat "$M/X_C.anaid")" = "$old" ]'
chk "잠금 파일 자리 = 라이브러리 폴더" '[ -e "$LIB/.aclic.lock" ]'
rm -f "$G"
chk "생성 헤더가 없으면 빌드하지 않는다" '! build > /dev/null 2>&1'

echo "[7] 래퍼 실패 경로 (ROOT 전에 멈춘다)"
OUT=$T/out; mkdir -p "$OUT"; : > "$OUT/run_summary.tsv"
md=$(stat -c %Y "$DIR/tools/monitor/ReneAnaPaths.gen.h" 2>/dev/null || echo none)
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
chk "실패 경로는 작업 트리 생성 헤더를 쓰지 않았다" '[ "$md" = "$(stat -c %Y "$DIR/tools/monitor/ReneAnaPaths.gen.h" 2>/dev/null || echo none)" ]'

echo "[8] cron 환경 (env -i, cd /)"
out=$(cd / && env -i PATH=/usr/bin:/bin HOME="$HOME" bash -c ". '$LIB/ana-header.sh'; rene_ana_guard" 2>&1); rc=$?
chk "rc 0 + ops" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -qF "$OPS"'

echo
echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
