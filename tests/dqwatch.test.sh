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
trap '[ -n "${KEEP:-}" ] || rm -rf "$T"' EXIT INT TERM
PASS=0; FAIL=0
# 런 QA 의 바깥 자료(운영 DB · DAQ 로그 · 현장 기록 · 부팅 시각)는 읽지 않는다
export DQWATCH_DB=$T/none.db DQWATCH_DAQLOG_ROOTS=none FIELDLOG_FILE=$T/none.fieldlog DQWATCH_BTIME=0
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
# 진짜 추출기처럼 묶음마다 끝 표식(E run grp a0 a1)을 붙인다. FAKE_TRUNC=1 이면 마지막 묶음의 표식을 빼고 줄을 자른다
awk -F'\t' -v A="\$2" -v B="\$3" -v G="\$5" -v TR="\${FAKE_TRUNC:-0}" '
  BEGIN { cur = -1 }
  function fl() { if (cur >= 0) print "E\t" run "\t" cur "\t" cur * G "\t" (cur + 1) * G - 1 }
  \$1 ~ /^[BFSG]\$/ { g = \$3; if (g * G >= A && (g + 1) * G - 1 <= B) { if (g != cur) { fl(); cur = g } run = \$2; print } }
  END { if (TR == 1 && cur >= 0) print "F\t" run "\t" cur "\t0\tf_tail\t0.31\t"; else fl() }' "$FX/fp_7001.tsv"
EOF
chmod +x "$T/extract"
hb() { printf 'time=%s\npid=1\nphase=running\nrun=7001\nsubrun=%s\ndaqtime=50000\ndaq0=FADCDAQ n=1 sr=1.4 ar=1.4\n' "$(date +%s)" "$1" > "$T/hb"; }
prd_upto() { local i; for ((i=0;i<=$1;i++)); do f=$(printf '%s/PRD_007001.%05d.root' "$T/raw/007001/PRD" $i); [ -e "$f" ] || { : > "$f"; touch -d '1 hour ago' "$f"; }; done; }
export DQWATCH_WORK=$W DQWATCH_PARAMS=/dev/null DQWATCH_HB=$T/hb DQWATCH_NOTIFY=$T/notify DQWATCH_DB=$T/none.db \
       DQWATCH_EXTRACT=$T/extract DQWATCH_CONFIG_DIRS=$T/cfg DQWATCH_RAW_ROOTS=$T/raw WATCHDOG_DIR=$T/wd \
       DQWATCH_OPS_DIR=/nonexistent-ops NOTIFY_CALLS NOTIFY_LOG=$T/notify.log
# 운영 표식(/Data/LOG/ops-repo.path)이 있으면 daq-notify 가 '운영 사본 아님' 으로 메일 · 알람을 잠근다 -- 시험은 임시 표식으로
export DAQ_OPS_MARK="$T/ops-mark.none"
md5w() { find "$W" -type f ! -name '*.log' -print0 2>/dev/null | sort -z | xargs -0 md5sum 2>/dev/null | md5sum; }

echo "[1] 문법"
chk "bash -n dqwatch.sh"            "bash -n $S"
chk "bash -n daq-notify.sh"         "bash -n $REPO/scripts/daq-notify.sh"
chk "python 문법"                   "python3 -c 'import ast,sys; ast.parse(open(\"$J\").read())'"
chk "metrics.tsv 32 지표 (f_dist 포함)"  "[ \$(grep -vc '^#' $REPO/tools/dqwatch/metrics.tsv) -eq 32 ] && grep -qP '^f_dist\tF\tabs\tup\t0.02\t0.05\t500\t' $REPO/tools/dqwatch/metrics.tsv"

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

# ---- 2 회전 : 검토 지적 M1~M3 · 보강 B ----------------------------------
# 새 샌드박스 하나 (run 7001 픽스처). nsb <이름> 으로 작업 폴더를 새로 만든다
nsb() {
   W=$T/$1; mkdir -p "$W"; export DQWATCH_WORK=$W
   : > "$NOTIFY_CALLS"
}

echo "[12] M1 : 실제 daq-notify (기록기 mailer) -- 300 초 안 서로 다른 dq_alarm 둘 다 나간다"
DN=$T/dn; mkdir -p "$DN"
cat > "$DN/mailer.py" <<'EOF'
import sys, os
open(os.environ['DN_REC'], 'a').write(' '.join(sys.argv[1:]) + '\n')
EOF
printf '#!/bin/bash\necho "$*" >> "$DN_ALARM_REC"\nexit 0\n' > "$DN/alarm.sh"; chmod +x "$DN/alarm.sh"
echo "d" > "$DN/d.txt"
dnrun() { DN_REC=$DN/mail.rec DN_ALARM_REC=$DN/alarm.rec NOTIFY_LOG=$DN/nl.log NOTIFY_MAILQ=$DN/q NOTIFY_MAILER=$DN/mailer.py \
          NOTIFY_ALARM=$DN/alarm.sh NOTIFY_ALARM_STATE=$DN/alarm.state NETSYNC_STATE=$DN/netsync.state DRILL_FLAG=$DN/drill \
          bash "$REPO/scripts/daq-notify.sh" --params /dev/null "$@" >/dev/null 2>&1; }
dnrun dq_alarm --run 7001 --msg A1 --detail-file "$DN/d.txt"
chk "첫 실행 뒤 가짜 mailer 가 불렸다" "[ -s $DN/mail.rec ]"
dnrun dq_alarm --run 7001 --msg B2-other --detail-file "$DN/d.txt"
dnrun dq_resolved --run 7001 --msg R1 --detail-file "$DN/d.txt"
dnrun dq_resolved --run 7001 --msg R2 --detail-file "$DN/d.txt"
chk "dq_alarm 두 통 (도배 방지 밖)" "[ \$(grep -c 'dq_alarm' $DN/mail.rec) -eq 2 ]"
chk "dq_resolved 두 통" "[ \$(grep -c 'dq_resolved' $DN/mail.rec) -eq 2 ]"
dnrun rotate --run 7001 --msg r1; dnrun rotate --run 7001 --msg r2
chk "대조 : rotate 는 여전히 300 초 도배 방지 (한 통)" "[ \$(grep -c 'rotate' $DN/mail.rec) -eq 1 ]"
chk "가짜 알람만 (dq 는 알람 없음)" "[ ! -s $DN/alarm.rec ]"

echo "[13] 알림 실패는 다음 회차에 다시 (events.pending)"
nsb w13; hb 205; prd_upto 210
bash "$S" >/dev/null 2>&1
for p in fadc sadc glob cfg; do bash "$S" --bless --run 7001 --from 0 --to 199 --part $p --reason t >/dev/null 2>&1; done
cat > "$T/notify_fail" <<'EOF'
#!/bin/bash
printf '%s\n' "$*" >> "$NOTIFY_CALLS"
[ -e "$NOTIFY_FAIL_FLAG" ] && { rm -f "$NOTIFY_FAIL_FLAG"; exit 1; }
exit 0
EOF
chmod +x "$T/notify_fail"
touch "$T/fail.flag"
hb 405; prd_upto 410
NOTIFY_FAIL_FLAG=$T/fail.flag DQWATCH_NOTIFY=$T/notify_fail bash "$S"
chk "첫 시도 실패 -> events.pending 에 남음" "[ -s $W/events.pending ]"
chk "로그 : ★ 알림 실패" "grep -qF '★ 알림 실패' $W/dqwatch.log"
NOTIFY_FAIL_FLAG=$T/fail.flag DQWATCH_NOTIFY=$T/notify_fail bash "$S"
chk "다음 회차에 다시 보냄 (dq_alarm 두 번 시도), pending 비움" "[ \$(grep -c '^dq_alarm' $NOTIFY_CALLS) -ge 2 ] && [ ! -s $W/events.pending ]"

echo "[14] M2 : 요약은 잠금을 기다렸다 보낸다 (cron 줄 7 9 * * *)"
: > "$NOTIFY_CALLS"
python3 -c 'import fcntl,sys,time; f=open(sys.argv[1],"w"); fcntl.flock(f,fcntl.LOCK_EX); time.sleep(3)' "$W/.lock" &
holder=$!; sleep 0.5
t0=$(date +%s); bash "$S" --digest; t1=$(date +%s)
wait "$holder" 2>/dev/null
chk "잠금이 풀린 뒤 dq_digest 한 통" "[ \$(grep -c '^dq_digest' $NOTIFY_CALLS) -eq 1 ]"
chk "기다렸다 (2 초 이상)" "[ \$(( t1 - t0 )) -ge 2 ]"
chk "--install-cron 의 요약 줄은 '7 9 * * *'" "grep -qF \"printf '7 9 * * * \" $S"

echo "[15] M3 : 판정기가 실패하면 진전 없음으로 세고 dqwatch.ok 를 남기지 않는다"
nsb w15; hb 205; prd_upto 210; rm -f "$T/wd/dqwatch.ok"
DQWATCH_METRICS=$T/no-such-metrics.tsv bash "$S"
chk "판정기 실패 : dqwatch.ok 없음" "[ ! -e $T/wd/dqwatch.ok ]"
chk "판정기 실패 : noprog 1" "grep -qx 'noprog=1' $W/state"
chk "판정기 실패 : 종료코드 0 (다시 돌려도)" "DQWATCH_METRICS=$T/no-such-metrics.tsv bash $S; [ \$? -eq 0 ]"
for i in 3 4 5 6; do DQWATCH_METRICS=$T/no-such-metrics.tsv bash "$S"; done
chk "판정기 6 회 실패 -> dqwatch_stuck 한 번" "[ \$(grep -c '^dqwatch_stuck' $NOTIFY_CALLS) -eq 1 ]"
hb 305; prd_upto 310; bash "$S"
chk "판정기 회복 -> dqwatch.ok · noprog 0" "[ -e $T/wd/dqwatch.ok ] && grep -qx 'noprog=0' $W/state"

echo "[16] M3 : 추출기 출력이 묶음 도중 잘리면 그 묶음을 버리고 다음 회차에 다시 읽는다"
nsb w16; hb 205; prd_upto 210
FAKE_TRUNC=1 bash "$S"
chk "잘린 마지막 묶음(19)은 fp 에 없다" "[ \$(grep -c '^B' $W/fp/7001.tsv) -eq 19 ] && ! grep -qP '^B\t7001\t19\t' $W/fp/7001.tsv"
chk "last_sub = 받은 마지막 묶음 끝 (189)" "grep -qx 'last_sub=189' $W/state"
chk "로그 : 끝 표식 없는 묶음을 버렸다" "grep -qF '끝 표식 없는 묶음 1 개' $W/dqwatch.log"
chk "잘린 줄은 fp 에 들어가지 않는다" "! grep -qP '\t0.31\t\$' $W/fp/7001.tsv"
bash "$S"
chk "다음 회차에 묶음 19 를 한 번만 받는다" "[ \$(grep -cP '^B\t7001\t19\t' $W/fp/7001.tsv) -eq 1 ] && grep -qx 'last_sub=199' $W/state"

echo "[17] B-1 : 다음 PRD 가 있어도 아직 바뀌는 파일은 닫히지 않은 것으로 본다"
nsb w17; hb 205; prd_upto 210
touch "$T/raw/007001/PRD/PRD_007001.00105.root"      # 쓰는 중 (방금 바뀜)
bash "$S"
chk "새 파일(sub 105) 앞에서 멈춘다 -> last_sub 99" "grep -qx 'last_sub=99' $W/state"
touch -d '1 hour ago' "$T/raw/007001/PRD/PRD_007001.00105.root"

echo "[18] B-4 : --seed (판정 · 사건 · 상태 무변경, 이미 있는 묶음 건너뜀)"
nsb w18; hb 205; prd_upto 210
bash "$S" >/dev/null 2>&1
mkdir -p "$T/raw/007003/PRD"; cp "$FX/007001.config" "$T/cfg/007003.config"
for i in $(seq 0 99); do f=$(printf '%s/PRD_007003.%05d.root' "$T/raw/007003/PRD" $i); : > "$f"; done
chk "지금 판정 중인 런(7001)은 거부" "bash $S --seed --run 7001 2>&1 | grep -qF '거부'"
chk "fp 없는 런의 bless 는 --seed 를 안내" "bash $S --bless --run 7003 --from 0 --to 99 --part sadc --reason t 2>&1 | grep -qF -- '--seed'"
sj=$(md5sum < "$W/state.json"); sc=$(md5sum < "$W/counts.tsv"); ns=$(wc -l < "$NOTIFY_CALLS")
bash "$S" --seed --run 7003 --group 10 >/dev/null 2>&1
chk "seed : fp/7003.tsv 묶음 10 개" "[ \$(grep -c '^B' $W/fp/7003.tsv) -eq 10 ]"
chk "seed : state.json · counts.tsv · 알림 무변경" "[ \"\$(md5sum < $W/state.json)\" = '$sj' ] && [ \"\$(md5sum < $W/counts.tsv)\" = '$sc' ] && [ \$(wc -l < $NOTIFY_CALLS) -eq $ns ]"
bash "$S" --seed --run 7003 --group 10 >/dev/null 2>&1
chk "seed 두 번 : 묶음이 늘지 않는다" "[ \$(grep -c '^B' $W/fp/7003.tsv) -eq 10 ]"
chk "seed 뒤 bless 가능" "bash $S --bless --run 7003 --from 0 --to 99 --part sadc --reason t 2>&1 | grep -qE 'BLESS sadc persistent : 열쇠 [1-9]'"

echo "[19] B-10 : 확인 런 (run >= 900000) 은 런 전환이 아니다"
printf 'time=%s\npid=1\nphase=running\nrun=999999\nsubrun=3\ndaqtime=200\n' "$(date +%s)" > "$T/hb"
bash "$S"
chk "state 의 런은 7001 그대로" "grep -qx 'run=7001' $W/state"
chk "로그 : 확인 런" "grep -qF '확인 런 999999' $W/dqwatch.log"

echo "[20] B-11 : --status 는 폴더를 만들지 않고, --dry-run 은 임시 폴더를 남기지 않는다"
chk "없는 작업 폴더 --status : 만들지 않는다" "DQWATCH_WORK=$T/nothere bash $S --status >/dev/null 2>&1; [ ! -e $T/nothere ]"
nsb w20; hb 205; prd_upto 210; bash "$S" >/dev/null 2>&1
before=$(ls -d "$T"/dqwatch-dry.* 2>/dev/null | wc -l)
hb 305; prd_upto 310; TMPDIR=$T bash "$S" --dry-run >/dev/null 2>&1
chk "dry-run 뒤 임시 폴더 없음" "[ \$(ls -d $T/dqwatch-dry.* 2>/dev/null | wc -l) -eq $before ]"
chk "dry-run 이 작업 폴더를 안 바꿈 (last_sub 199)" "grep -qx 'last_sub=199' $W/state"

echo "[21] B-15 : 요약 첫머리 '수집 상태'"
nsb w21; hb 205; prd_upto 210; bash "$S" >/dev/null 2>&1
printf 'time=%s\npid=1\nphase=running\nrun=7001\nsubrun=205\ndaqtime=500\ndaq0=FADCDAQ n=10 sr=23 ar=23.1\n' "$(date +%s)" > "$T/hb"
: > "$NOTIFY_CALLS"; DQWATCH_SUP_ALIVE=1 bash "$S" --digest
chk "running : '수집 : run 7001 running sub 205 · FADC 23.1 Hz · 감시자 살아 있음'" "grep '^dq_digest' $NOTIFY_CALLS | grep -qF '수집 : run 7001 running sub 205 · FADC 23.1 Hz · 감시자 살아 있음'"
chk "running : 제목에 '수집 서 있음' 없음" "! grep '^dq_digest' $NOTIFY_CALLS | grep -qF '수집 서 있음'"
printf 'time=%s\npid=1\nphase=ended\nrun=4450\nsubrun=10\n' $(( $(date +%s) - 17 * 3600 )) > "$T/hb"
printf 'hold by user test\n' > "$T/hold"; touch -d '5 hours ago' "$T/hold"
printf 'chain_hold_file = %s\n' "$T/hold" > "$T/p21.params"
: > "$NOTIFY_CALLS"; DQWATCH_PARAMS=$T/p21.params DQWATCH_SUP_ALIVE=0 bash "$S" --digest
chk "ended+hold : '서 있음 — heartbeat phase=ended run 4450 (17 시간 전) · 감시자 없음'" "grep '^dq_digest' $NOTIFY_CALLS | grep -qF '수집 : 서 있음 — heartbeat phase=ended run 4450 (17 시간 전) · 감시자 없음'"
chk "ended+hold : 멈춤 파일 줄" "grep '^dq_digest' $NOTIFY_CALLS | grep -qF '★ 멈춤 파일이 있습니다 (5 시간째)' && grep '^dq_digest' $NOTIFY_CALLS | grep -qF 'hold by user test'"
chk "ended+hold : 제목 '(수집 서 있음 · hold 5 시간)'" "grep '^dq_digest' $NOTIFY_CALLS | cut -f1 | grep -qF '(수집 서 있음 · hold 5 시간)'"
rm -f "$T/hb"
: > "$NOTIFY_CALLS"; DQWATCH_SUP_ALIVE=0 bash "$S" --digest
chk "heartbeat 없음 : 요약은 나간다, '읽지 못함'" "grep '^dq_digest' $NOTIFY_CALLS | grep -qF 'heartbeat 를 읽지 못함'"

echo "[22] cron 환경(env -i, cd /)에서 회차 한 번"
nsb w22; hb 205; prd_upto 210
out=$(cd / && env -i PATH=/usr/bin:/bin HOME=$HOME DQWATCH_WORK=$W DQWATCH_PARAMS=/dev/null DQWATCH_HB=$T/hb DQWATCH_NOTIFY=$T/notify \
      DQWATCH_DB=$T/none.db DQWATCH_EXTRACT=$T/extract DQWATCH_CONFIG_DIRS=$T/cfg DQWATCH_RAW_ROOTS=$T/raw WATCHDOG_DIR=$T/wd \
      DQWATCH_OPS_DIR=/nonexistent-ops NOTIFY_CALLS=$NOTIFY_CALLS bash "$S" 2>&1; echo "rc=$?")
chk "env -i 회차 : 종료 0, 묶음 20" "printf '%s' \"\$out\" | grep -qx 'rc=0' && [ \$(grep -c '^B' $W/fp/7001.tsv) -eq 20 ]"
export DQWATCH_WORK=$T/work

echo "[23] N2 : PRD 폴더를 못 찾는 회차는 정상으로 끝나지 않는다 (표식 안 찍음 · noprog · 6 회째 dqwatch_stuck)"
nsb w23; hb 205
mkdir -p "$T/wd23"; touch -d '2 hours ago' "$T/wd23/dqwatch.ok"; okm=$(stat -c %Y "$T/wd23/dqwatch.ok")
for i in 1 2 3 4 5 6 7; do DQWATCH_RAW_ROOTS=$T/nonexistent1:$T/nonexistent2 WATCHDOG_DIR=$T/wd23 bash "$S"; done
chk "7 회차 : ok 표식 mtime 그대로" "[ \$(stat -c %Y $T/wd23/dqwatch.ok) -eq $okm ]"
chk "noprog 7" "grep -qx 'noprog=7' $W/state"
chk "dqwatch_stuck 한 통 (6 회째)" "[ \$(grep -c '^dqwatch_stuck' $NOTIFY_CALLS) -eq 1 ] && grep '^dqwatch_stuck' $NOTIFY_CALLS | grep -qF 'PRD 폴더 없음'"
chk "로그 : 진전 없음 PRD 폴더 없음" "grep -F '진전 없음' $W/dqwatch.log | grep -qF 'PRD 폴더 없음'"
nsb w23b; hb 205
DQWATCH_RAW_ROOTS=$T/nonexistent1 WATCHDOG_DIR=$T/wd23 bash "$S"
chk "런 시작 직후 한 회차 : 알림 없음 (noprog 1)" "[ ! -s $NOTIFY_CALLS ] && grep -qx 'noprog=1' $W/state"
prd_upto 210; mkdir -p "$T/raw23"; cp -a "$T/raw/007001" "$T/raw23/"; DQWATCH_RAW_ROOTS=$T/raw23 WATCHDOG_DIR=$T/wd23 bash "$S"
chk "PRD 가 생기면 진전 -> noprog 0 · ok 표식" "grep -qx 'noprog=0' $W/state && [ \$(stat -c %Y $T/wd23/dqwatch.ok) -gt $okm ]"
#  옛 런(7001)의 PRD 를 못 찾음 -> 새 런(7002)으로 넘어간다
printf 'time=%s\npid=1\nphase=running\nrun=7002\nsubrun=5\ndaqtime=300\ndaq0=FADCDAQ n=1 sr=1.4 ar=1.4\n' "$(date +%s)" > "$T/hb"
rm -rf "$T/raw23/007001"     # 옛 런이 옮겨짐
DQWATCH_RAW_ROOTS=$T/raw23 WATCHDOG_DIR=$T/wd23 bash "$S"
chk "옛 런 PRD 없음 -> 로그 남기고 새 런 7002 로" "grep -qF '옛 런 7001 의 PRD 폴더가 없다' $W/dqwatch.log && grep -qx 'run=7002' $W/state"
export DQWATCH_WORK=$T/work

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
   chk "추출기 : 묶음마다 g_unread 0" "[ \$(awk -F'\t' '\$5==\"g_unread\" && \$6==0' $RW/fp/8001.tsv | wc -l) -eq 3 ]"
   : > "$R/raw/008001/PRD/PRD_008001.00009.root"
   bash "$S" --replay --run 8001 --from 9 --to 9 --out "$R/wz" --group 1 > "$R/rz.out" 2>&1
   chk "깨진 PRD 만 있는 묶음 : B nfiles 0 + g_unread 1" "grep -qP '^B\t8001\t9\t9\t9\t0\t' $R/wz/fp/8001.tsv && awk -F'\t' '\$5==\"g_unread\" && \$6==1' $R/wz/fp/8001.tsv | grep -q ."
   for p in fadc sadc glob; do DQWATCH_WORK=$RW bash "$S" --bless --run 8001 --from 0 --to 2 --part $p --reason t >/dev/null 2>&1; done
   chk "기준 파형 ref/wf.root" "[ -s $RW/ref/wf.root ]"
   bash "$S" --replay --run 8001 --from 3 --to 8 --out "$RW" > "$R/r2.out" 2>&1
   tail3=$(awk -F'\t' '$1=="F" && $3==3 && $4==0 && $5=="f_tail" {print $6}' "$RW/fp/8001.tsv")
   chk "일그러진 합성 ch0 f_tail 이 0.08 넘게 큼 ($tail0 -> $tail3)" "awk -v a='$tail0' -v b='$tail3' 'BEGIN{exit !(b-a>0.08)}'"
   chk "일그러진 합성 ch0 f_shape 계산됨" "awk -F'\t' '\$1==\"F\" && \$3==3 && \$4==0 && \$5==\"f_shape\" && \$6>0.1' $RW/fp/8001.tsv | grep -q ."
   chk "일그러짐 -> dq_alarm (f_tail 등)" "grep '^dq_alarm' $RW/events.tsv | grep -q ."
   chk "뒤바뀜 합성 ch10 s_swap = 1" "awk -F'\t' '\$1==\"S\" && \$3==6 && \$4==10 && \$5==\"s_swap\" && \$6==1' $RW/fp/8001.tsv | grep -q ."
   chk "ch1 은 일그러짐 묶음에서도 그대로" "awk -F'\t' '\$1==\"F\" && \$3==3 && \$4==1 && \$5==\"f_tail\" {d=\$6-$tail0; if(d<0)d=-d; exit !(d<0.06)}' $RW/fp/8001.tsv"
   fd0=$(awk -F'\t' '$1=="F" && $3==0 && $4==0 && $5=="f_dist" {print $6}' "$RW/fp/8001.tsv")
   fd3=$(awk -F'\t' '$1=="F" && $3==3 && $4==0 && $5=="f_dist" {print $6}' "$RW/fp/8001.tsv")
   fd31=$(awk -F'\t' '$1=="F" && $3==3 && $4==1 && $5=="f_dist" {print $6}' "$RW/fp/8001.tsv")
   chk "f_dist : 정상 ch0 < 0.02 ($fd0), 일그러진 ch0 > 0.5 ($fd3), 일그러진 묶음의 ch1 < 0.05 ($fd31)" \
       "awk -v a='$fd0' -v b='$fd3' -v c='$fd31' 'BEGIN{exit !(a!=\"\" && a<0.02 && b>0.5 && c<0.05)}'"
   DQWATCH_FDIST_CUT=0.99 bash "$S" --replay --run 8001 --from 3 --to 3 --out "$R/wc" --group 1 > "$R/rc.out" 2>&1
   chk "DQWATCH_FDIST_CUT=0.99 -> 일그러진 ch0 f_dist 0" "awk -F'\t' '\$1==\"F\" && \$4==0 && \$5==\"f_dist\" && \$6==0' $R/wc/fp/8001.tsv | grep -q ."
   # 서브런 뒤쪽 1/3 만 일그러진 파일 : 파형 상한(600) 보다 사건(2000)이 많으면 파형을 서브런 전체에 고르게 뽑는다.
   #   옛 판은 앞 600 사건만 읽어 f_dist 0 이었다
   mkdir -p "$R/raw/008002/PRD"; cp "$FX/007001.config" "$R/cfg/008002.config"
   ( set +u; . /usr/local/bin/thisroot.sh >/dev/null 2>&1; cd "$R" && root -l -b -q "MakePrd.C+(\"$R/raw/008002/PRD/PRD_008002.00000.root\",0,3)" >/dev/null 2>&1 )
   printf 'dqwatch_nmax_fadc = 600\n' > "$R/p600.params"
   DQWATCH_PARAMS=$R/p600.params bash "$S" --replay --run 8002 --from 0 --to 0 --out "$R/wt" --group 1 > "$R/rt.out" 2>&1
   fdt=$(awk -F'\t' '$1=="F" && $3==0 && $4==0 && $5=="f_dist" {print $6}' "$R/wt/fp/8002.tsv")
   nt=$(awk -F'\t' '$1=="F" && $3==0 && $4==0 && $5=="f_dist" {print $7}' "$R/wt/fp/8002.tsv")
   chk "뒤쪽 1/3 일그러짐 · 파형 상한 600 : f_dist 0.28~0.39 ($fdt), 읽은 사건 600 ($nt)" "awk -v x='$fdt' -v n='$nt' 'BEGIN{exit !(x>0.28 && x<0.39 && n==600)}'"
   DQWATCH_PARAMS=/dev/null bash "$S" --replay --run 8002 --from 0 --to 0 --out "$R/wu" --group 1 > "$R/ru.out" 2>&1
   fdu=$(awk -F'\t' '$1=="F" && $3==0 && $4==0 && $5=="f_dist" {print $6}' "$R/wu/fp/8002.tsv")
   chk "사건이 상한 이하면 전부 읽음 : f_dist 0.33 근처 ($fdu)" "awk -v x='$fdu' 'BEGIN{exit !(x>0.32 && x<0.345)}'"
else
   echo "  skip (ROOT 없음)"
fi

echo
echo "통과 $PASS / 실패 $FAIL"
[ "$FAIL" -eq 0 ]
