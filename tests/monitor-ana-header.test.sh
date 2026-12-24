#!/usr/bin/env bash
# monitor-ana-header.test.sh - tools/monitor/ana-header.sh (분석 헤더 경로·md5 대조 · 판 식별값 재빌드) 시험
#   실데이터·ROOT 무접촉. 동결본 폴더는 읽기만 하고, 다른 판은 mktemp 에 사본을 둔다.
#   라이브러리는 mktemp 로 복사해 source 하므로 생성 헤더도 거기 생긴다 (작업 트리를 더럽히지 않는다).
#   래퍼 시험은 실패 경로만 본다 (실패 경로는 생성 헤더를 쓰지 않는다).
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
FROZEN=/home/frontend/DAQ/ana-frozen/essential-8b15280/essential
[ -r "$FROZEN/helper_functions.cc" ] || { echo "SKIP: 동결본 없음 ($FROZEN)"; exit 0; }
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok()  { echo "  ok   $1"; PASS=$((PASS+1)); }
bad() { echo "  FAIL $1"; FAIL=$((FAIL+1)); }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

LIB=$T/lib; mkdir -p "$LIB"
cp "$DIR/tools/monitor/ana-header.sh" "$DIR/tools/monitor/ana-header.md5" "$LIB/"
G=$LIB/ReneAnaPaths.gen.h
run_guard() { ( unset RENE_ANA_DIR RENE_ANA_HELPERS RENE_COND RENE_ANA_ALLOW_OTHER; for kv in "$@"; do export "$kv"; done
               . "$LIB/ana-header.sh"; rene_ana_guard ) ; }

echo "[1] 기본값 = 동결본"
out=$(run_guard 2>&1); rc=$?
chk "rc 0" '[ $rc -eq 0 ]'
chk "로그 한 줄 (폴더 · md5 앞 8 자)" 'printf "%s" "$out" | grep -F "분석 헤더 : $FROZEN" | grep -qF "helpers 2ff6e8dc"'
chk "생성 헤더에 동결본 helper 경로" 'grep -qF "#define RENE_ANA_HELPERS \"$FROZEN/helper_functions.cc\"" "$G"'
chk "생성 헤더에 동결본 cond 경로" 'grep -qF "#define RENE_COND_HEADER \"$FROZEN/AnalysisCondition.h\"" "$G"'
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
chk "기준선과 다르다" 'printf "%s" "$out" | grep -qF "기준선(ana-header.md5)과 다르다"'
chk "기대·실제 md5 를 보인다" 'printf "%s" "$out" | grep -F "cond" | grep -F "기대 5658ecff566d5205d717398d4830a1f7" | grep -qvF "실제 5658ecff"'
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
chk "식별값이 바뀐다" '! grep -qF "cond=5658ecff566d5205d717398d4830a1f7" "$G"'

echo "[5] 파일별 지정 (RENE_ANA_HELPERS · RENE_COND)"
SP=$T/split; mkdir -p "$SP/h" "$SP/c"; cp "$FROZEN"/helper_functions.cc "$FROZEN"/variables_for_production.hh "$SP/h/"
cp "$FROZEN"/AnalysisCondition.h "$FROZEN"/PathCondition.h "$SP/c/"
out=$(run_guard RENE_ANA_HELPERS=$SP/h/helper_functions.cc RENE_COND=$SP/c/AnalysisCondition.h 2>&1); rc=$?
chk "rc 0 (같은 판이면 폴더가 달라도 된다)" '[ $rc -eq 0 ]'
chk "생성 헤더가 두 경로를 따로 적는다" 'grep -qF "\"$SP/h/helper_functions.cc\"" "$G" && grep -qF "\"$SP/c/AnalysisCondition.h\"" "$G"'
rm "$SP/c/PathCondition.h"
chk "cond 옆 PathCondition.h 가 없으면 실패" '! run_guard RENE_ANA_HELPERS=$SP/h/helper_functions.cc RENE_COND=$SP/c/AnalysisCondition.h > /dev/null 2>&1'
chk "RENE_ANA_DIR 을 내보내지 않아 다음 호출이 되돌아온다" 'run_guard > /dev/null 2>&1 && grep -qF "\"$FROZEN/AnalysisCondition.h\"" "$G"'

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
   chk "$w md5 다름 -> --dry-run 도 rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "기준선"'
done
out=$(env RUNSUM_OUT="$OUT" RENE_ANA_DIR=$ALT "$DIR/tools/monitor/daily.sh" --dry-run 2>&1); rc=$?
chk "daily.sh md5 다름 -> rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "기준선"'
: > "$OUT/metrics_summary.tsv"
out=$(env RUNSUM_OUT="$OUT" RENE_ANA_DIR=$T/nope "$DIR/tools/monitor/rate-trend.sh" 2>&1); rc=$?
chk "rate-trend.sh 폴더 없음 -> rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "읽을 수 없다"'
out=$(env RUNSUM_OUT="$OUT" RENE_ANA_DIR=$T/nope "$DIR/tools/monitor/ibd-summary.sh" --list 4334 --dry-run 2>&1); rc=$?
chk "ibd-summary.sh 폴더 없음 -> rc≠0" '[ $rc -ne 0 ] && printf "%s" "$out" | grep -qF "읽을 수 없다"'
chk "실패 경로는 작업 트리 생성 헤더를 쓰지 않았다" '[ "$md" = "$(stat -c %Y "$DIR/tools/monitor/ReneAnaPaths.gen.h" 2>/dev/null || echo none)" ]'

echo "[8] cron 환경 (env -i, cd /)"
out=$(cd / && env -i PATH=/usr/bin:/bin HOME="$HOME" bash -c ". '$LIB/ana-header.sh'; rene_ana_guard" 2>&1); rc=$?
chk "rc 0 + 동결본" '[ $rc -eq 0 ] && printf "%s" "$out" | grep -qF "$FROZEN"'

echo
echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
