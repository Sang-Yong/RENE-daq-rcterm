#!/usr/bin/env bash
# tests/dqwatch.test.sh -- 자료 품질 감시 (scripts/dqwatch.sh · tools/dqwatch/*) 시험.
#   가짜 notify · 임시 작업 폴더 · NOTIFY_LOG 갈아끼움. 운영 로그 · 메일 · /Data_ssd/LOG/dqwatch · crontab 무접촉.
#   판정 픽스처 tests/fixtures/dqwatch/fp_7001.tsv 는 실제 추출기 출력(run 4474)을 옮긴 것이다.
#   추출기 단위 시험은 합성 PRD (tests/fixtures/dqwatch/MakePrd.C) 로 -- ROOT 가 없으면 건너뛴다.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
S=$REPO/scripts/dqwatch.sh
J=$REPO/tools/dqwatch/dqjudge.py
FX=$REPO/tests/fixtures/dqwatch
T=$(mktemp -d "${TMPDIR:-/tmp}/dqwatch-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
chk()  { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

# ---- 공통 샌드박스 ----------------------------------------------------
W=$T/work; mkdir -p "$W" "$T/raw/007001/PRD" "$T/cfg" "$T/wd"
cp "$FX/007001.config" "$T/cfg/"
NOTIFY_CALLS=$T/notify.calls
cat > "$T/notify" <<'EOF'
#!/bin/bash
# 가짜 알림 : 인자와 열린 fd 목록을 남긴다 (잠금 fd 9 가 넘어오면 안 된다)
fds=$(ls /proc/$$/fd | tr '\n' ' ')
det=""; a=("$@"); for ((i=0;i<${#a[@]};i++)); do [ "${a[$i]}" = "--detail-file" ] && det=${a[$((i+1))]}; done
printf '%s\tFDS %s\tDETAIL %s\n' "$*" "$fds" "$(tr '\n' ' ' < "$det" 2>/dev/null | cut -c1-4000)" >> "$NOTIFY_CALLS"
exit 0
EOF
chmod +x "$T/notify"
# 가짜 추출기 : 픽스처에서 요청 서브런 범위의 묶음만 낸다 (인자는 진짜 추출기와 같다)
cat > "$T/extract" <<EOF
#!/bin/bash
awk -F'\t' -v A="\$2" -v B="\$3" -v G="\$5" '\$1 ~ /^[BFSG]\$/ { g = \$3; if (g * G >= A && (g + 1) * G - 1 <= B) print }' "$FX/fp_7001.tsv"
EOF
chmod +x "$T/extract"
hb() { printf 'time=%s\npid=1\nphase=running\nrun=7001\nsubrun=%s\ndaqtime=50000\ndaq0=FADCDAQ n=1 sr=1.4 ar=1.4\n' "$(date +%s)" "$1" > "$T/hb"; }
prd_upto() { local i; for ((i=0;i<=$1;i++)); do f=$(printf '%s/PRD_007001.%05d.root' "$T/raw/007001/PRD" $i); [ -e "$f" ] || { : > "$f"; touch -d '1 hour ago' "$f"; }; done; }
export DQWATCH_WORK=$W DQWATCH_PARAMS=/dev/null DQWATCH_HB=$T/hb DQWATCH_NOTIFY=$T/notify DQWATCH_DB=$T/none.db \
       DQWATCH_EXTRACT=$T/extract DQWATCH_CONFIG_DIRS=$T/cfg DQWATCH_RAW_ROOTS=$T/raw WATCHDOG_DIR=$T/wd \
       DQWATCH_OPS_DIR=/nonexistent-ops NOTIFY_CALLS NOTIFY_LOG=$T/notify.log
md5w() { find "$W" -type f ! -name '*.log' -print0 2>/dev/null | sort -z | xargs -0 md5sum 2>/dev/null | md5sum; }

echo "[1] 문법"
chk "bash -n dqwatch.sh"            "bash -n $S"
chk "bash -n daq-notify.sh"         "bash -n $REPO/scripts/daq-notify.sh"
chk "python 문법"                   "python3 -c 'import ast,sys; ast.parse(open(\"$J\").read())'"
chk "metrics.tsv 30 지표"           "[ \$(grep -vc '^#' $REPO/tools/dqwatch/metrics.tsv) -eq 30 ]"

echo "[2] daq-notify 의 dq 사건 (dry-run, 책임자만 = routine)"
for ev in dq_alarm dq_resolved dq_intermittent dq_digest dqwatch_stuck; do
   echo "detail line" > "$T/d.txt"
   out=$(NOTIFY_LOG=$T/nl.log bash "$REPO/scripts/daq-notify.sh" --params /dev/null "$ev" --run 7001 --msg m --detail-file "$T/d.txt" --dry-run 2>&1)
   chk "$ev : 메일 routine" "printf '%s' \"\$out\" | grep -qF '[DRY] 메일 -> routine'"
   chk "$ev : 자료 품질 머리" "printf '%s' \"\$out\" | grep -qF '== 자료 품질 (dqwatch) =='"
   chk "$ev : 무엇을 하면 되나 문장" "printf '%s' \"\$out\" | grep -A5 -F -- '-- 무엇을 하면 되나 --' | grep -qF 'dqwatch'"
done
chk "dq_alarm 알람 없음(mail)" "! NOTIFY_LOG=$T/nl.log bash $REPO/scripts/daq-notify.sh --params /dev/null dq_alarm --msg m --dry-run 2>&1 | grep -qF '[DRY] 알람'"

echo "[3] cron 회차 1 : 기준 없음 -> 판정 못 함, 알림 없음"
hb 205; prd_upto 210
bash "$S"; rc=$?
chk "종료코드 0" "[ $rc -eq 0 ]"
chk "fp 에 묶음 0~19" "[ \$(grep -c '^B' $W/fp/7001.tsv) -eq 20 ]"
chk "runinfo : 묶음 10 (계수율 1.4 Hz)" "grep -qx 'group=10' $W/runinfo/7001.env"
chk "runinfo : MTHRSM 6" "grep -qx 'mthrsm=6' $W/runinfo/7001.env"
chk "runinfo : cfgid 8 자" "grep -qE '^cfgid=[0-9a-f]{8}$' $W/runinfo/7001.env"
chk "알림 없음" "[ ! -s $NOTIFY_CALLS ]"
chk "감시의 감시 dqwatch.ok" "[ -e $T/wd/dqwatch.ok ]"
st=$(bash "$S" --status 2>&1)
chk "status : 기준 없음 ★" "printf '%s' \"\$st\" | grep -qF '기준(persistent) : ★ 없음'"
chk "status : 판정 못 함 줄" "printf '%s' \"\$st\" | grep -qF '판정 못 함'"
chk "status : coverage 줄" "printf '%s' \"\$st\" | grep -qF '판정 범위(coverage)'"

echo "[4] 기준 승인 (bless)"
out=$(bash "$S" --bless --run 7001 --from 0 --to 199 --part sadc --reason "test ref" 2>&1)
chk "sadc 열쇠를 만들었다" "printf '%s' \"\$out\" | grep -qE 'BLESS sadc persistent : 열쇠 [1-9]'"
for p in fadc glob cfg; do bash "$S" --bless --run 7001 --from 0 --to 199 --part $p --reason "test ref" >/dev/null 2>&1; done
chk "bless.log 에 사유" "grep -qF 'test ref' $W/ref/bless.log"
chk "cfg 기준 blessed" "grep -q 'blessed' $W/ref/cfg-*.tsv"
chk "사유 없는 bless 는 거부" "bash $S --bless --run 7001 --from 0 --to 9 --part sadc 2>&1 | grep -qF 'reason'"
before=$(md5w); bash "$S" --status >/dev/null 2>&1; after=$(md5w)
chk "--status 는 작업 폴더를 바꾸지 않는다" "[ '$before' = '$after' ]"

echo "[5] 접어 두기 + cron 회차 2 : 고장 묶음 -> dq_alarm (잠금 fd 없이)"
bash "$S" --ack G:-:g_rate --until 2099-01-01 --reason "test ack" >/dev/null 2>&1
hb 405; prd_upto 410
before=$(md5w)
dry=$(bash "$S" --dry-run 2>&1)
after=$(md5w)
chk "dry-run : [DRY] 알림을 보인다" "printf '%s' \"\$dry\" | grep -qF '[DRY] 알림 dq_alarm'"
chk "dry-run : 작업 폴더 불변" "[ '$before' = '$after' ]"
chk "dry-run : 알림 호출 없음" "[ ! -s $NOTIFY_CALLS ]"
bash "$S"
chk "dq_alarm 한 통" "[ \$(grep -c '^dq_alarm' $NOTIFY_CALLS) -eq 1 ]"
chk "알림에 잠금 fd 9 없음" "! grep '^dq_alarm' $NOTIFY_CALLS | grep -qE 'FDS ([0-9]+ )*9 '"
chk "본문 : g_nlow 또는 s_bit_hz" "grep '^dq_alarm' $NOTIFY_CALLS | grep -qE 'g_nlow|s_bit_hz'"
chk "빈 PRD 묶음 -> g_empty" "grep '^dq_alarm' $NOTIFY_CALLS | grep -qF 'g_empty'"
chk "접어 둔 g_rate 는 본문에 없다" "! grep '^dq_alarm' $NOTIFY_CALLS | grep -qF 'G:-:g_rate'"
chk "dq_flags.tsv 에 ALARM 줄" "grep -qP '\tALARM\t' $W/dq_flags.tsv"
chk "증거 폴더 detail.txt" "ls $W/evidence/*dq_alarm*/detail.txt >/dev/null 2>&1"
st=$(bash "$S" --status 2>&1)
chk "status : ★ 알림 중" "printf '%s' \"\$st\" | grep -qF '★ 알림 중'"
chk "status : 접어 둔 것" "printf '%s' \"\$st\" | grep -qF 'test ack'"
chk "회차 2 다음 회차는 같은 알림을 다시 안 보낸다" "bash $S; [ \$(grep -c '^dq_alarm' $NOTIFY_CALLS) -eq 1 ]"

echo "[6] cron 회차 3 : 정상으로 돌아옴 -> dq_resolved"
hb 605; prd_upto 610
bash "$S"
chk "dq_resolved" "grep -q '^dq_resolved' $NOTIFY_CALLS"

echo "[7] 일일 요약"
bash "$S" --digest
chk "dq_digest 한 통" "[ \$(grep -c '^dq_digest' $NOTIFY_CALLS) -eq 1 ]"
chk "요약에 coverage" "grep '^dq_digest' $NOTIFY_CALLS | grep -qF 'coverage'"

echo "[8] 잠금에 막힘 -> dqwatch_stuck 한 번"
python3 - "$W/state" <<'EOF'
import sys
p = sys.argv[1]; L = [l for l in open(p) if not l.startswith('checked=')]
L.append('checked=1000\n'); open(p, 'w').writelines(L)
EOF
python3 -c 'import fcntl,sys,time; f=open(sys.argv[1],"w"); fcntl.flock(f,fcntl.LOCK_EX); time.sleep(20)' "$W/.lock" &
holder=$!
sleep 0.5
bash "$S"; bash "$S"
chk "dqwatch_stuck 한 번" "[ \$(grep -c '^dqwatch_stuck' $NOTIFY_CALLS) -eq 1 ]"
kill "$holder" 2>/dev/null; wait "$holder" 2>/dev/null
bash "$S"
chk "잠금 풀린 뒤 표식 지움" "[ ! -e $W/lock_stuck_sent ]"

echo "[9] 거부와 cron 환경"
chk "작업 클론에서 --install-cron 거부" "bash $S --install-cron 2>&1 | grep -qF '거부'"
chk "운영 폴더로 되돌려 보기 거부" "bash $S --replay --run 7001 --out /Data_ssd/LOG/dqwatch 2>&1 | grep -qF '거부'"
out=$(cd / && env -i PATH=/usr/bin:/bin HOME=$HOME DQWATCH_WORK=$W DQWATCH_PARAMS=/dev/null DQWATCH_HB=$T/hb bash "$S" --status 2>&1)
chk "cron 환경(env -i)에서 --status" "printf '%s' \"\$out\" | grep -qF '판정 범위(coverage)'"

echo "[10] 적응 집계 : 표본이 모자라면 묶음을 이어 판정, 상한을 넘으면 NA"
A=$T/adapt; mkdir -p "$A/fp" "$A/runinfo"
printf 'start=1800000000\ncfgid=\nmthrsm=4\npids=38,27\ngroup=10\n' > "$A/runinfo/9.env"
printf '#part\tid\tmetric\tref\tngroups\tstatus\tsource\nS\tP38\ts_tag_med\t600\t1\tblessed\tt\n' > "$A/ref_p.tsv"
mkdir -p "$A/ref"; cp "$A/ref_p.tsv" "$A/ref/persistent.tsv"
for g in $(seq 0 39); do
   printf 'B\t9\t%d\t%d\t%d\t10\t500\t600\nS\t9\t%d\t0\ts_tag_med\t610\t60\nS\t9\t%d\t1\ts_tag_med\t610\t5\n' $g $((g*10)) $((g*10+9)) $g $g >> "$A/fp/9.tsv"
done
python3 "$J" judge --work "$A" --run 9 >/dev/null
chk "ch0 (60/묶음, minn 500) : 9 묶음을 이어 첫 판정" "grep -P '^9\tS:P38:s_tag_med\t' $A/firstjudge.tsv | awk -F'\\t' '\$5==9' | grep -q ."
chk "ch1 (5/묶음, 기준 없음) : 판정 못 함" "! grep -qP '^9\tS:P27:s_tag_med' $A/firstjudge.tsv"
chk "상한 6 시간을 넘긴 창은 NA 줄" "grep -P '\tS:P27:s_tag_med\t' $A/judged.tsv | grep -qP '\tNA\t'"

echo "[11] 추출기 (진짜 ROOT, 합성 PRD)"
if command -v root >/dev/null 2>&1 || [ -f /usr/local/bin/thisroot.sh ]; then
   R=$T/root; mkdir -p "$R/raw/008001/PRD" "$R/cfg"
   cp "$FX/007001.config" "$R/cfg/008001.config"
   ( set +u; . /usr/local/bin/thisroot.sh >/dev/null 2>&1; cd "$R" && cp "$FX/MakePrd.C" . && \
     for s in 0 1 2 3 4 5 6 7 8; do m=0; [ $s -ge 3 ] && m=1; [ $s -ge 6 ] && m=2
        root -l -b -q "MakePrd.C+(\"$R/raw/008001/PRD/PRD_008001.$(printf %05d $s).root\",$s,$m)" >/dev/null 2>&1; done )
   unset DQWATCH_EXTRACT
   export DQWATCH_RAW_ROOTS=$R/raw DQWATCH_CONFIG_DIRS=$R/cfg
   RW=$R/work
   bash "$S" --replay --run 8001 --from 0 --to 2 --out "$RW" --group 1 > "$R/r1.out" 2>&1
   chk "추출기 : 묶음 3 개" "[ \$(grep -c '^B' $RW/fp/8001.tsv 2>/dev/null) -eq 3 ]"
   tail0=$(awk -F'\t' '$1=="F" && $3==0 && $4==0 && $5=="f_tail" {print $6}' "$RW/fp/8001.tsv")
   chk "정상 합성 ch0 f_tail 0.1~0.45 ($tail0)" "awk -v x='$tail0' 'BEGIN{exit !(x>0.1 && x<0.45)}'"
   chk "평균 파형 파일" "[ -s $RW/wf/8001/g00000.root ]"
   for p in fadc sadc glob; do DQWATCH_WORK=$RW bash "$S" --bless --run 8001 --from 0 --to 2 --part $p --reason t >/dev/null 2>&1; done
   chk "기준 파형 ref/wf.root" "[ -s $RW/ref/wf.root ]"
   bash "$S" --replay --run 8001 --from 3 --to 8 --out "$RW" > "$R/r2.out" 2>&1
   tail3=$(awk -F'\t' '$1=="F" && $3==3 && $4==0 && $5=="f_tail" {print $6}' "$RW/fp/8001.tsv")
   chk "일그러진 합성 ch0 f_tail 이 0.08 넘게 큼 ($tail0 -> $tail3)" "awk -v a='$tail0' -v b='$tail3' 'BEGIN{exit !(b-a>0.08)}'"
   chk "일그러진 합성 ch0 f_shape 계산됨" "awk -F'\t' '\$1==\"F\" && \$3==3 && \$4==0 && \$5==\"f_shape\" && \$6>0.1' $RW/fp/8001.tsv | grep -q ."
   chk "일그러짐 -> dq_alarm (f_tail 등)" "grep '^dq_alarm' $RW/events.tsv | grep -q ."
   chk "뒤바뀜 합성 ch10 s_swap = 1" "awk -F'\t' '\$1==\"S\" && \$3==6 && \$4==10 && \$5==\"s_swap\" && \$6==1' $RW/fp/8001.tsv | grep -q ."
   chk "ch1 은 일그러짐 묶음에서도 그대로" "awk -F'\t' '\$1==\"F\" && \$3==3 && \$4==1 && \$5==\"f_tail\" {d=\$6-$tail0; if(d<0)d=-d; exit !(d<0.06)}' $RW/fp/8001.tsv"
else
   echo "  skip (ROOT 없음)"
fi

echo
echo "통과 $PASS / 실패 $FAIL"
[ "$FAIL" -eq 0 ]
