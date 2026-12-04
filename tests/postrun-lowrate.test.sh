#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  scripts/postrun.sh 저계수율 시험 (2026-12-04) -- 늦게 쓰인 SADC · 부풀린 carry · 런 끝 · 좀비
#
#  가짜 root(tests/fixtures/postrun-lowrate/fake_root.py)가 merge 매크로를 흉내 낸다. 매크로처럼
#  트리거 번호로만 짝짓고, SADC 번호가 max 를 넘으면 final SADC 를 부풀려 rc 0 으로 끝낸다.
#  수집을 흉내 내려고 heartbeat 의 subrun 을 하나씩 올리며 파일 자리표시를 만들고 postrun --once 를 부른다.
#  ★ 실데이터 · ROOT · 운영 heartbeat · 운영 로그 · 메일 무접촉. 모든 경로는 mktemp 아래.
#
#  사용 : tests/postrun-lowrate.test.sh
# ---------------------------------------------------------------------
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
FX=$REPO/tests/fixtures/postrun-lowrate
T=${KEEP_T:-$(mktemp -d)}; [ -n "${KEEP_T:-}" ] || trap 'rm -rf "${T:?}"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# ---- 가짜 도구 --------------------------------------------------------
mkdir -p "$T/bin"
cp "$FX/fake_root.py" "$T/bin/root"; chmod +x "$T/bin/root"
#  가짜 pgrep : $T/daq_alive 가 있으면 daq 가 산다 (진짜 pgrep 은 지금 운영 수집을 잡는다)
printf '#!/bin/bash\necho "$*" >> "%s/pgrep.calls"\n[ -e "%s/daq_alive" ]\n' "$T" "$T" > "$T/bin/pgrep"
chmod +x "$T/bin/pgrep"
export PATH="$T/bin:$PATH" ROOTSYS=/fake NKHOME=/fake ONLDAQ_DIR=/fake
export POSTRUN_PGREP=$T/bin/pgrep POSTRUN_PARAMS=/dev/null

#  production 트리 (가짜) : Code 의 매크로는 이름만, Shell 의 production 은 Merged 가 있으면 PRD 를 만든다
mkprod() {               # dir
   mkdir -p "$1/Code" "$1/Shell" "$1/LOG/Merge_log" "$1/LOG/RAW_log"
   : > "$1/Code/merge_FADC_SADC_v3_5v.cc"
   cat > "$1/Shell/production_from_merged_v3_5v.sh" <<'PS'
#!/bin/bash
rp=$1; n=$(printf '%05d' "$2"); dd=$3
[ -s "$dd/Merged/MERGED_$rp.root.$n" ] || exit 1
mkdir -p "$dd/PRD"; cp "$dd/Merged/MERGED_$rp.root.$n" "$dd/PRD/PRD_$rp.$n.root"
PS
   chmod +x "$1/Shell/production_from_merged_v3_5v.sh"
}

#  세계 만들기 : 서브런 N 개, 서브런당 사건 K 개 (트리거 번호 1..N*K 연속).
#  FADC 서브런 n 의 사건은 SADC 파일 n+d(n) (앞 절반) · n+d(n)+1 (뒤 절반) 에 쓰인다.
#    mode=outdoor : d=0, 둘 다 n 에 (야외 423 Hz 처럼 늦지 않다)
#    mode=cave    : d(n)=min(int(sqrt(2n)), dmax) (동굴처럼 √t 로 는다)
#  끝 : flush=1 이면 N 이상으로 갈 사건을 마지막 파일 N-1 에 (ENDRUN 때 다 쓰인다), 0 이면 버린다
#  drop : 짝 SADC 가 영영 없는 트리거 번호들 (쉼표)
mkworld() {              # world mode N K dmax flush drop
   python3 - "$@" <<'PY'
import math, os, sys
w, mode, N, K, dmax, flush, drop = sys.argv[1], sys.argv[2], int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5]), int(sys.argv[6]), sys.argv[7]
drop = {int(x) for x in drop.split(",") if x}
os.makedirs(w + "/fadc", exist_ok=True); os.makedirs(w + "/sadc", exist_ok=True)
sadc = {k: [] for k in range(N)}
t = 0
for n in range(N):
    trg = list(range(t + 1, t + K + 1)); t += K
    open("%s/fadc/%d" % (w, n), "w").write("\n".join(map(str, trg)) + "\n")
    d = 0 if mode == "outdoor" else min(int(math.sqrt(2 * n)), dmax)
    for j, x in enumerate(trg):
        if x in drop: continue
        k = n + d + (0 if mode == "outdoor" or j < K // 2 else 1)
        if k >= N:
            if not flush: continue
            k = N - 1
        sadc[k].append(x)
for k in range(N):
    open("%s/sadc/%d" % (w, k), "w").write("\n".join(map(str, sadc[k])) + ("\n" if sadc[k] else ""))
PY
}

#  수집 흉내 : 1..N 단계마다 heartbeat subrun=t, 파일 0..t 를 보이게 하고 postrun --once
#  끝나면 phase=ended (daq 없음) 로 두 번 더
RUN=4470; RP=004470
HB=$T/hb
hb() {                   # subrun phase
   printf 'time=%s\npid=1\nphase=%s\nrun=%s\nsubrun=%s\nstate=Running\n' "$(date +%s)" "$2" "$RUN" "$1" > "$HB"
}
simulate() {             # postrun-script world prod raw N [추가 인자...]
   local pr=$1 w=$2 prod=$3 raw=$4 N=$5 t; shift 5
   export FAKE_WORLD=$w
   mkdir -p "$raw/$RP"
   for (( t = 0; t < N; t++ )); do
      : > "$raw/$RP/FADC_$RP.root.$(printf '%05d' "$t")"
      : > "$raw/$RP/SADC_$RP.root.$(printf '%05d' "$t")"
      [ "$t" -eq 0 ] && continue
      hb "$t" running
      bash "$pr" --once --heartbeat "$HB" --rawroot "$raw" --prod-dir "$prod" --jobs 1 --max-retry 0 "$@" >> "$T/out.$(basename "$w")" 2>&1
   done
   hb $(( N - 1 )) ended
   bash "$pr" --once --heartbeat "$HB" --rawroot "$raw" --prod-dir "$prod" --jobs 1 --max-retry 0 "$@" >> "$T/out.$(basename "$w")" 2>&1
   bash "$pr" --once --heartbeat "$HB" --rawroot "$raw" --prod-dir "$prod" --jobs 1 --max-retry 0 "$@" >> "$T/out.$(basename "$w")" 2>&1
}
#  Merged 안의 사건 합 · 세계의 FADC 사건 합
merged_sum() { cat "$1/$RP/Merged/"MERGED_* 2>/dev/null | sed -n 's/^entries=//p' | awk '{s+=$1} END {print s+0}'; }
nmerged()    { ls "$1/$RP/Merged/" 2>/dev/null | grep -c '^MERGED_'; }
nprd()       { ls "$1/$RP/PRD/" 2>/dev/null | grep -c '^PRD_.*\.root$'; }
fadc_sum()   { cat "$1"/fadc/* | wc -l; }
ML() { echo "$1/LOG/Merge_log/log_merge_FADC_SADC_v3_5v_run${RUN}_subrun$2.txt"; }

NEW=$REPO/scripts/postrun.sh
#  고치기 전 postrun (git 의 main). 같은 세계에서 사건을 잃는 것을 보여 주어 시험이 변경을 잡는지 확인한다
OLD=$T/oldsrc/scripts/postrun.sh
mkdir -p "$T/oldsrc/scripts"
git -C "$REPO" show main:scripts/postrun.sh > "$OLD" 2>/dev/null || cp "$NEW" "$OLD"

echo "[0] 공통 함수가 실물 로그를 읽는다 (merge-carry-lib.sh, 픽스처 = run 4470 의 실제 merge 로그)"
. "$REPO/scripts/merge-carry-lib.sh"
mc_parse "$FX/log_merge_FADC_SADC_v3_5v_run4470_subrun598.txt"
check "598 : max 600 · final 601 · 부풀림"           '[ "$MC_MAX" = 600 ] && [ "$MC_FIN_S" = 601 ] && mc_inflated'
mc_counts "$FX/log_merge_FADC_SADC_v3_5v_run4470_subrun598.txt"
check "598 : FADC 약 56 · merged 0"                   '[ "$MC_EST_FADC" = 56 ] && [ "$MC_MERGED" = 0 ]'
mc_parse "$FX/log_merge_FADC_SADC_v3_5v_run4470_subrun600.txt"
check "600 : final 601 <= max 602 -> 정상"          '[ "$MC_FIN_S" = 601 ] && ! mc_inflated'
check "602 : 열지 못한 SADC = 683"                    '[ "$(mc_bad_sadc "$FX/log_merge_FADC_SADC_v3_5v_run4470_subrun602.txt")" = 683 ]'
check "1439 : 좀비 SADC = 1439"                        '[ "$(mc_bad_sadc "$FX/log_merge_FADC_SADC_v3_5v_run4470_subrun1439.txt")" = 1439 ]'
#  거슬러 가기 : 599 의 앞(598)이 부풀었으므로 600 의 carry 는 599 를 믿지 않고 더 앞으로
mkdir -p "$T/lib"; for s in 598 600 602; do cp "$FX/log_merge_FADC_SADC_v3_5v_run4470_subrun$s.txt" "$T/lib/"; done
sed 's/^final SADC = 601$/final SADC = 601/' "$FX/log_merge_FADC_SADC_v3_5v_run4470_subrun600.txt" \
   | sed 's/(4470,602,600,601,216,51482/(4470,601,599,601,56,50959/; s/^final SADC_evt = 273/final SADC_evt = 216/' > "$T/lib/log_merge_FADC_SADC_v3_5v_run4470_subrun599.txt"
libfind() { local f="$T/lib/log_merge_FADC_SADC_v3_5v_run$1_subrun$2.txt"; [ -f "$f" ] && echo "$f"; }
MC_WINDOW=5 mc_trusted_carry 4470 601 libfind; rc=$?
check "601 의 carry = 600 의 final (601,273,51539)"   '[ "$rc" = 0 ] && [ "$MC_S,$MC_E,$MC_T" = "601,273,51539" ]'
MC_WINDOW=5 mc_trusted_carry 4470 603 libfind; rc=$?
check "603 : 602 실패 -> 600 까지 거슬러 (부풀린 683 안 씀)" '[ "$rc" = 0 ] && [ "$MC_S" = 601 ] && [ "$MC_K" = 600 ]'
MC_WINDOW=5 mc_trusted_carry 4470 600 libfind; rc=$?
check "600 : 599 의 입력이 부풀린 598 에서 왔다 -> 믿을 것 없음 (rc 3, SADC 599 처음부터)" '[ "$rc" = 3 ] && [ "$MC_S,$MC_E,$MC_T" = "599,0,0" ]'
MC_WINDOW=5 mc_trusted_carry 4470 700 libfind; rc=$?
check "직전 로그가 아예 없으면 rc 1 (예전 동작)"       '[ "$rc" = 1 ]'

echo "[1] 야외형 (지연 0) : 미룸 0 · 실패 0 · 사건 전부 · carry 는 final 그대로"
W=$T/w_out; P=$T/p_out; R=$T/r_out; mkprod "$P"; mkworld "$W" outdoor 12 6 0 1 ""
simulate "$NEW" "$W" "$P" "$R" 12
check "Merged 12 = PRD 12"                             '[ "$(nmerged "$R")" = 12 ] && [ "$(nprd "$R")" = 12 ]'
check "사건 72 / 72"                                   '[ "$(merged_sum "$R")" = 72 ] && [ "$(fadc_sum "$W")" = 72 ]'
check "[미룸] 없음 · ZOMBIE 없음"                      '! grep -q "미룸\|ZOMBIE" "$T/out.w_out"'
check "표지 verdict=ok 12 개"                          '[ "$(cat "$P"/LOG/Merge_log/log_merge_FADC*_subrun*.txt | grep -c "^\[POSTRUN\] verdict=ok ")" = 12 ]'
check "수집 중 max = heartbeat subrun - 1 (서브런 1 은 max 3)" 'grep -q "^4470 3 1 " "$W/calls"'
check "닫힌 뒤 max = 마지막 SADC 11"                   'grep -q "^4470 11 11 " "$W/calls"'
check "merge 호출 = 서브런 수 12 (헛도는 재시도 없음)"   '[ "$(wc -l < "$W/calls")" = 12 ]'

echo "[2] 동굴형 (지연 √2n, 최대 6 서브런) : 미루고 기다려 사건을 다 건진다"
W=$T/w_cave; P=$T/p_cave; R=$T/r_cave; mkprod "$P"; mkworld "$W" cave 40 6 6 1 ""
simulate "$NEW" "$W" "$P" "$R" 40
check "Merged 40 = PRD 40"                             '[ "$(nmerged "$R")" = 40 ] && [ "$(nprd "$R")" = 40 ]'
check "사건 240 / 240 (잃은 것 0)"                     '[ "$(merged_sum "$R")" = 240 ]'
check "[미룸] 이 있었다"                               'grep -q "\[미룸\]" "$T/out.w_cave"'
check "ZOMBIE (Skip) 없음"                             '! grep -q "ZOMBIE" "$T/out.w_cave"'
check "verdict=defer 뒤에도 Merged 는 남지 않았다가 받아들일 때 생긴다" '! grep -q "^\[POSTRUN\] verdict=defer" "$(ML "$P" 30)"'
check "부풀린 final 을 carry 로 쓴 호출 없음 (모든 호출의 S <= max)" 'awk "\$4 > \$2 {bad=1} END {exit bad}" "$W/calls"'
check "모든 표지의 next SADC <= max"                   'cat "$P"/LOG/Merge_log/*.txt | sed -n "s/^\[POSTRUN\] verdict=[a-z]* max=\([0-9]*\) next=\([0-9]*\),.*/\1 \2/p" | awk "\$2 > \$1 {bad=1} END {exit bad}"'
W2=$T/w_cave_old; P2=$T/p_cave_old; R2=$T/r_cave_old; mkprod "$P2"; mkworld "$W2" cave 40 6 6 1 ""
simulate "$OLD" "$W2" "$P2" "$R2" 40
OLDSUM=$(merged_sum "$R2")
check "★ 고치기 전 postrun 은 같은 세계에서 사건을 잃는다 (지금 $OLDSUM / 240)" '[ "$OLDSUM" -lt 240 ]'
echo "     (참고 : 고치기 전 $OLDSUM / 240, 고친 뒤 $(merged_sum "$R") / 240)"

echo "[3] 런 끝 : 마지막 파일 뒤로 갈 사건을 버리는 세계 (flush=0) -> 꼬리는 받아들이고 수를 남긴다"
W=$T/w_end; P=$T/p_end; R=$T/r_end; mkprod "$P"; mkworld "$W" cave 20 6 4 0 ""
simulate "$NEW" "$W" "$P" "$R" 20
check "Merged 20 = PRD 20 (꼬리도 완결)"                '[ "$(nmerged "$R")" = 20 ] && [ "$(nprd "$R")" = 20 ]'
check "[런 끝] 줄에 짝 없는 수"                        'grep -q "런 끝.* sub=.*짝 없음 약 [0-9]" "$T/out.w_end"'
check "verdict=end 표지"                               'cat "$P"/LOG/Merge_log/*.txt | grep -q "^\[POSTRUN\] verdict=end "'
check "end 표지의 next 는 부풀지 않았다 (<= max)"      'cat "$P"/LOG/Merge_log/*.txt | sed -n "s/^\[POSTRUN\] verdict=end max=\([0-9]*\) next=\([0-9]*\),.*/\1 \2/p" | awk "\$2 > \$1 {bad=1} END {exit bad}"'
LOST=$(( $(fadc_sum "$W") - $(merged_sum "$R") ))
EXPECT=$(( $(fadc_sum "$W") - $(cat "$W"/sadc/* | wc -l) ))
check "잃은 사건 = SADC 가 영영 없는 사건 수 ($LOST = $EXPECT)" '[ "$LOST" = "$EXPECT" ]'

echo "[4] phase=ended 인데 daq 가 아직 산다 -> 수집 중으로 보고 꼬리를 미룬다. daq 가 끝나면 마무리"
W=$T/w_alive; P=$T/p_alive; R=$T/r_alive; mkprod "$P"; mkworld "$W" cave 12 6 3 1 ""
export FAKE_WORLD=$W; mkdir -p "$R/$RP"
for (( t = 0; t < 12; t++ )); do : > "$R/$RP/FADC_$RP.root.$(printf '%05d' "$t")"; : > "$R/$RP/SADC_$RP.root.$(printf '%05d' "$t")"; done
touch "$T/daq_alive"; hb 11 ended
bash "$NEW" --once --heartbeat "$HB" --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 > "$T/out.alive" 2>&1
check "daq 가 사는 동안 마지막 서브런(11)은 손대지 않는다" '! grep -q "^4470 [0-9]* 11 " "$W/calls"'
check "그동안 max 는 10 (= subrun - 1)"                'awk "\$2 > 10 {bad=1} END {exit bad}" "$W/calls"'
rm -f "$T/daq_alive"
bash "$NEW" --once --heartbeat "$HB" --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 >> "$T/out.alive" 2>&1
check "daq 가 끝나면 끝까지 (Merged 12)"                '[ "$(nmerged "$R")" = 12 ] && [ "$(merged_sum "$R")" = 72 ]'

echo "[5] 마지막 SADC 가 좀비 (로테이션 pkill) -> 그 앞까지만 맞추고 수를 남긴다"
W=$T/w_z; P=$T/p_z; R=$T/r_z; mkprod "$P"; mkworld "$W" cave 16 6 3 1 ""
echo 15 > "$W/zombie"
export FAKE_WORLD=$W; mkdir -p "$R/$RP"
for (( t = 0; t < 16; t++ )); do : > "$R/$RP/FADC_$RP.root.$(printf '%05d' "$t")"; : > "$R/$RP/SADC_$RP.root.$(printf '%05d' "$t")"; done
hb 15 ended
bash "$NEW" "$RUN" --heartbeat /dev/null --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 > "$T/out.z" 2>&1
check "[좀비 SADC 15] 로 max 14 를 써서 다시"           'grep -q "좀비 SADC 15" "$T/out.z" && grep -q "^4470 14 " "$W/calls"'
check "좀비 앞 서브런은 Merged 가 있다 (0..14)"         '[ "$(ls "$R/$RP/Merged" | grep -c MERGED_)" -ge 15 ]'
check "verdict=zombie 표지"                            'cat "$P"/LOG/Merge_log/*.txt | grep -q "^\[POSTRUN\] verdict=zombie "'
check "좀비 짝 없는 사건 외에는 다 건졌다 (SADC 15 의 사건만 빠짐)" '[ $(( $(fadc_sum "$W") - $(merged_sum "$R") )) -le $(wc -l < "$W/sadc/15") ]'

echo "[6] 짝이 영영 안 오는 사건 (수집 중) + --late-wait 0 -> 기다리지 않고 받아들인다, carry 는 입력"
W=$T/w_lw; P=$T/p_lw; R=$T/r_lw; mkprod "$P"; mkworld "$W" cave 12 6 4 1 ""
simulate "$NEW" "$W" "$P" "$R" 12 --late-wait 0
check "[기다림 상한] 줄"                               'grep -q "\[기다림 상한\]" "$T/out.w_lw"'
check "verdict=late 의 next 는 그 merge 의 입력"        'f=$(grep -l "^\[POSTRUN\] verdict=late" "$P"/LOG/Merge_log/*.txt | head -1); mc_parse "$f"; [ "$MC_NX_S,$MC_NX_E,$MC_NX_T" = "$MC_IN_S,$MC_IN_E,$MC_IN_T" ]'
check "부풀린 S 로 부른 호출 없음"                      'awk "\$4 > \$2 {bad=1} END {exit bad}" "$W/calls"'

echo "[6b] SADC 가 멎었다 (서브런 3 부터 짝 없음) + --follow --late-wait 1 -> 서브런마다 자기 나이로 판정, 이미 늙은 뒤 서브런은 곧바로 따라잡는다"
W=$T/w_stall; P=$T/p_stall; R=$T/r_stall; mkprod "$P"; mkworld "$W" outdoor 11 6 0 1 "$(seq -s, 19 66)"
export FAKE_WORLD=$W; mkdir -p "$R/$RP"
for (( t = 0; t < 11; t++ )); do : > "$R/$RP/FADC_$RP.root.$(printf '%05d' "$t")"; : > "$R/$RP/SADC_$RP.root.$(printf '%05d' "$t")"; done
hb 10 running
bash "$NEW" --follow --poll 1 --late-wait 1 --heartbeat "$HB" --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 > "$T/out.stall" 2>&1 &
FPID=$!
for i in $(seq 1 100); do [ -s "$R/$RP/Merged/MERGED_$RP.root.00007" ] && break; sleep 1; hb 10 running; done
kill -TERM "$FPID" 2>/dev/null; wait "$FPID" 2>/dev/null
check "서브런 0..7 모두 Merged (상한 7 = subrun 10 - lag 3)"   '[ "$(ls "$R/$RP/Merged" | grep -c MERGED_)" = 8 ]'
check "[기다림 상한] 이 서브런 3..7 다섯 번"                   '[ "$(grep -c "기다림 상한" "$T/out.stall")" = 5 ]'
t3=$(stat -c %Y "$R/$RP/Merged/MERGED_$RP.root.00003" 2>/dev/null || echo 0); t7=$(stat -c %Y "$R/$RP/Merged/MERGED_$RP.root.00007" 2>/dev/null || echo 999999)
check "★ 첫 상한 뒤 나머지는 곧바로 (3 -> 7 이 15 초 안 : $((t7 - t3)) 초)" '[ $(( t7 - t3 )) -le 15 ]'

echo "[6c] 상한을 한 번 넘긴 뒤에도 정상으로 늦게 오는 서브런은 다시 기다린다 (검토 1 회전 재현, --follow --late-wait 1)"
#  서브런 20 · 사건 6. sub 0 은 지연 0, 1..19 는 지연 4 (SADC n+4 · n+5). 파일은 '쓰인 때' 의 mtime 을 갖게
#  heartbeat 를 따라 하나씩 만든다. sub 0·1 은 2 분 전에 쓰인 것으로 (sub 1 만 상한을 넘는다).
#  고치기 전 판(공유 시계)은 이 세계에서 24/120 (검토자 재현과 같은 모양)
W=$T/w_streak; P=$T/p_streak; R=$T/r_streak; mkprod "$P"; mkdir -p "$W/fadc" "$W/sadc" "$R/$RP"
python3 - "$W" 20 6 <<'PY2'
import sys
w, N, K = sys.argv[1], int(sys.argv[2]), int(sys.argv[3])
s = {k: [] for k in range(N)}; t = 0
for n in range(N):
    trg = list(range(t + 1, t + K + 1)); t += K
    open("%s/fadc/%d" % (w, n), "w").write("\n".join(map(str, trg)) + "\n")
    d = 0 if n == 0 else 4
    for j, x in enumerate(trg):
        k = min(n + d + (0 if (d == 0 or j < K // 2) else 1), N - 1); s[k].append(x)
for k in range(N):
    s[k].sort(); open("%s/sadc/%d" % (w, k), "w").write("\n".join(map(str, s[k])) + ("\n" if s[k] else ""))
PY2
export FAKE_WORLD=$W
mkf() { : > "$R/$RP/FADC_$RP.root.$(printf '%05d' "$1")"; : > "$R/$RP/SADC_$RP.root.$(printf '%05d' "$1")"; }
for t in 0 1 2 3 4; do mkf "$t"; done
touch -d "@$(( $(date +%s) - 120 ))" "$R/$RP/FADC_$RP.root.00000" "$R/$RP/FADC_$RP.root.00001"
hb 4 running
bash "$NEW" --follow --poll 1 --late-wait 1 --heartbeat "$HB" --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 > "$T/out.streak" 2>&1 &
FPID=$!
#  65 초 묶는다 : 고치기 전 판은 sub 1 의 메모리 시계가 여기서 상한을 넘고, 그 시계를 뒤 서브런이 물려받았다
for i in $(seq 1 65); do sleep 1; hb 4 running; done
#  sub 2..4 는 방금 닫힌 것으로 (실물에서 heartbeat 4 일 때 2·3 은 1~2 분 전에 닫혔다. late-wait 1 분 축척에 맞춘다)
touch "$R/$RP/FADC_$RP.root.00002" "$R/$RP/FADC_$RP.root.00003" "$R/$RP/FADC_$RP.root.00004"
for s in $(seq 5 19); do mkf "$s"; for i in 1 2 3; do sleep 1; hb "$s" running; done; done
for i in $(seq 1 10); do sleep 1; hb 19 running; done
for i in $(seq 1 15); do sleep 1; hb 19 ended; [ "$(nmerged "$R")" = 20 ] && break; done
kill -TERM "$FPID" 2>/dev/null; wait "$FPID" 2>/dev/null
check "서브런 20 개 모두 Merged"                           '[ "$(nmerged "$R")" = 20 ]'
check "[기다림 상한] 은 sub 1 한 번뿐"                     '[ "$(grep -c "기다림 상한" "$T/out.streak")" = 1 ] && grep -q "기다림 상한.* sub=1 " "$T/out.streak"'
check "★ 사건 114 / 120 (sub 1 의 6 개만 잃는다 : $(merged_sum "$R"))" '[ "$(merged_sum "$R")" = 114 ]'
check "sub 2 이후 받아들인 merge 는 전부 verdict=ok"       '! grep -l "^\[POSTRUN\] verdict=late" "$P"/LOG/Merge_log/*subrun{2,3,4,5,6,7,8,9,1[0-8]}.txt 2>/dev/null | grep -q .'

echo "[7] 옛 로그(부풀림)가 남은 채 이어서 : 부풀린 carry 를 쓰지 않는다"
W=$T/w_old; P=$T/p_old; R=$T/r_old; mkprod "$P"; mkworld "$W" cave 12 6 4 1 ""
export FAKE_WORLD=$W; mkdir -p "$R/$RP/Merged" "$R/$RP/PRD"
for (( t = 0; t < 12; t++ )); do : > "$R/$RP/FADC_$RP.root.$(printf '%05d' "$t")"; : > "$R/$RP/SADC_$RP.root.$(printf '%05d' "$t")"; done
#  0..4 는 끝났고 4 의 로그가 옛 postrun 이 남긴 부풀린 꼴 (max 6, final 9)
for s in 0 1 2 3 4; do echo entries=6 > "$R/$RP/Merged/MERGED_$RP.root.0000$s"; echo entries=6 > "$R/$RP/PRD/PRD_$RP.0000$s.root"; done
printf 'Processing merge_FADC_SADC_v3_5v.cc(4470,3,1,0,0,0,"x")...\nfinal SADC = 2\nfinal SADC_evt = 3\nfinal before_SADC_trgnum = 9\n' > "$(ML "$P" 3)"
printf 'Processing merge_FADC_SADC_v3_5v.cc(4470,6,4,2,3,9,"x")...\nfinal SADC = 9\nfinal SADC_evt = 0\nfinal before_SADC_trgnum = 20\n' > "$(ML "$P" 4)"
hb 11 ended
bash "$NEW" "$RUN" --from 5 --to 11 --heartbeat /dev/null --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 > "$T/out.old" 2>&1
check "sub 5 는 부풀린 (9,0,20) 이 아니라 sub 3 의 (2,3,9) 에서" 'grep -q "^4470 11 5 2 3 9$" "$W/calls"'
check "carry 줄에 '건너뜀'"                             'LC_ALL=C grep -aq "carry.* sub=5 .*건너뜀" "$T/out.old"'
check "sub 5..11 사건 42 / 42"                          '[ $(( $(merged_sum "$R") - 30 )) = 42 ]'

echo "[8] 수집 중 'SADC 파일 없음' (rc 1) -> 건너뛰지 않고 미룬다"
W=$T/w_rc1; P=$T/p_rc1; R=$T/r_rc1; mkprod "$P"; mkworld "$W" outdoor 8 6 0 1 ""
export FAKE_WORLD=$W; mkdir -p "$R/$RP/Merged" "$R/$RP/PRD"
for (( t = 0; t < 8; t++ )); do : > "$R/$RP/FADC_$RP.root.$(printf '%05d' "$t")"; : > "$R/$RP/SADC_$RP.root.$(printf '%05d' "$t")"; done
rm -f "$R/$RP/SADC_$RP.root.00002"
hb 7 running
bash "$NEW" --once --heartbeat "$HB" --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 > "$T/out.rc1" 2>&1
check "[미룸] (SADC 2 을 열지 못함)"                    'grep -q "미룸.* sub=2 .*SADC 2 을 열지 못함" "$T/out.rc1"'
check "ZOMBIE (Skip) 없음 · sub 3 이후 손대지 않음"      '! grep -q ZOMBIE "$T/out.rc1" && ! grep -q "^4470 [0-9]* 3 " "$W/calls"'
check "sub 2 표지 verdict=defer"                       'grep -q "^\[POSTRUN\] verdict=defer " "$(ML "$P" 2)"'
: > "$R/$RP/SADC_$RP.root.00002"
bash "$NEW" --once --heartbeat "$HB" --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 >> "$T/out.rc1" 2>&1
check "파일이 생기면 이어서 (sub 2..4 merge)"            '[ -s "$R/$RP/Merged/MERGED_$RP.root.00002" ] && [ -s "$R/$RP/Merged/MERGED_$RP.root.00004" ]'

echo "[9] runcheck --fix 도 부풀린 carry 를 쓰지 않고 표지를 남긴다"
W=$T/w_rk; P=$T/p_rk; R=$T/r_rk; mkprod "$P"; mkworld "$W" cave 12 6 4 1 ""
export FAKE_WORLD=$W; mkdir -p "$R/$RP/Merged" "$R/$RP/PRD"
for (( t = 0; t < 12; t++ )); do : > "$R/$RP/FADC_$RP.root.$(printf '%05d' "$t")"; : > "$R/$RP/SADC_$RP.root.$(printf '%05d' "$t")"; done
for s in 0 1 2 3 4; do echo entries=6 > "$R/$RP/Merged/MERGED_$RP.root.0000$s"; echo entries=6 > "$R/$RP/PRD/PRD_$RP.0000$s.root"; done
printf 'Processing merge_FADC_SADC_v3_5v.cc(4470,3,1,0,0,0,"x")...\nfinal SADC = 2\nfinal SADC_evt = 3\nfinal before_SADC_trgnum = 9\n' > "$(ML "$P" 3)"
printf 'Processing merge_FADC_SADC_v3_5v.cc(4470,6,4,2,3,9,"x")...\nfinal SADC = 9\nfinal SADC_evt = 0\nfinal before_SADC_trgnum = 20\n' > "$(ML "$P" 4)"
echo "WJ dly" > "$R/$RP/PRD/Run${RP}_DLY_THR.log"
#  production 매크로 호출도 가짜 root 가 받는다 -- 'production_' 은 모르는 호출이라 rc 2. 그래서 PROD 를 흉내 내는 가짜를 앞에 둔다
cat > "$T/bin/root.rk" <<'RK'
#!/bin/bash
case "$*" in *production_from_merged*) a="$*"; a=${a#*(}; rn=${a%%,*}; a=${a#*,}; n=${a%%,*}; d=${a#*,\"}; d=${d%\"*}
   rp=$(printf '%06d' "$rn"); s=$(printf '%05d' "$n"); mkdir -p "$d/PRD"; cp "$d/Merged/MERGED_$rp.root.$s" "$d/PRD/PRD_$rp.$s.root"; exit 0;; esac
exec python3 "$(dirname "$0")/root" "$@"
RK
chmod +x "$T/bin/root.rk"
mkdir -p "$T/bin.rk"; cp "$T/bin/root.rk" "$T/bin.rk/root"; cp "$T/bin/root" "$T/bin.rk/root.py"
sed -i 's#exec python3 "$(dirname "$0")/root"#exec python3 "$(dirname "$0")/root.py"#' "$T/bin.rk/root"
PATH="$T/bin.rk:$PATH" bash "$REPO/scripts/runcheck.sh" --run "$RUN" --fix --max-fix 1 --roots "$R" --prod-dir "$P" --heartbeat /dev/null > "$T/out.rk" 2>&1
check "runcheck --fix : sub 5 는 sub 3 의 (2,3,9) 에서"   'grep -q "^4470 11 5 2 3 9$" "$W/calls"'
check "runcheck 이 남긴 로그에 표지"                    'grep -q "^\[POSTRUN\] verdict=" "$(ML "$P" 5)"'

echo "[10] params : lag · late_wait_min 을 config 한 자리에서, CLI 가 이긴다"
printf 'lag = 7\nlate_wait_min = 45\n' > "$T/pp.params"
bash "$NEW" --help > "$T/out.help" 2>&1
check "--help 에 --late-wait · --params"                'grep -q -- "--late-wait" "$T/out.help" && grep -q -- "--params FILE" "$T/out.help"'
POSTRUN_PARAMS=$T/pp.params bash "$NEW" --help > "$T/out.help2" 2>&1
check "params 의 lag 7 · late_wait 45 가 기본값 자리에"    'grep -q "(7)" "$T/out.help2" && grep -q "(45)" "$T/out.help2"'
POSTRUN_PARAMS=$T/pp.params bash "$NEW" --lag 2 --help > "$T/out.help3" 2>&1
check "CLI --lag 2 가 params 를 이긴다"                 'grep -q -- "--lag N .*(2)" "$T/out.help3"'

echo "[11] cron 환경 (env -i, cd /) 에서도 돈다"
W=$T/w_cron; P=$T/p_cron; R=$T/r_cron; mkprod "$P"; mkworld "$W" outdoor 4 3 0 1 ""
mkdir -p "$R/$RP"; for (( t = 0; t < 4; t++ )); do : > "$R/$RP/FADC_$RP.root.$(printf '%05d' "$t")"; : > "$R/$RP/SADC_$RP.root.$(printf '%05d' "$t")"; done
( cd / && env -i HOME="$HOME" PATH="$T/bin:/usr/bin:/bin" ROOTSYS=/fake NKHOME=/fake FAKE_WORLD="$W" POSTRUN_PARAMS=/dev/null POSTRUN_PGREP="$T/bin/pgrep" \
   bash "$NEW" "$RUN" --heartbeat /dev/null --rawroot "$R" --prod-dir "$P" --jobs 1 --max-retry 0 ) > "$T/out.cron" 2>&1
check "env -i 에서 Merged 4 = PRD 4"                    '[ "$(nmerged "$R")" = 4 ] && [ "$(nprd "$R")" = 4 ]'

echo
echo "결과 : $PASS 통과 / $FAIL 실패"
[ "$FAIL" = 0 ]
