#!/usr/bin/env bash
# tests/faultwatch.test.sh - scripts/faultwatch.sh 시험. ROOT·하드웨어·실메일·운영 경로 무접촉.
#  추출기(ROOT 매크로)는 FAULTWATCH_EXTRACT 로 가짜로 바꾼다. 가짜는 tests/fixtures/faultwatch/extract_<런>.txt
#  -- 실제 FwExtract.C 출력 (run 4478 정상 m4 · 4476 정상 m6 · 4475 고장 m6) -- 를 서브런 범위로 잘라 낸다.
#  알림은 가짜 notify 가 인자를 파일에 적는다. 상태·표는 mktemp 안에.
set -u
HERE=$(cd "$(dirname "$0")" && pwd); REPO=$(cd "$HERE/.." && pwd)
FW=$REPO/scripts/faultwatch.sh; FIX=$HERE/fixtures/faultwatch
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "FAIL $1"; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export WATCHDOG_DIR="$T/watchdog"   # ★ 감시의 감시 성공 표식을 운영 자리(/Data_ssd/LOG/watchdog)에 남기지 않는다 (2026-12-27)
export DAQ_OPS_MARK="$T/ops-mark.none"   # ★ 운영 표식(/Data/LOG/ops-repo.path)에 따라 결과가 갈리지 않게 : 없는 파일 = 예전 동작 (2026-12-27)
OPS_FW=/Data_ssd/LOG/faultwatch; OPS_NL=/Data/LOG/daq-notify.log
ops_sig() { { stat -c '%n %Y %s' "$OPS_FW" "$OPS_FW"/* 2>/dev/null; stat -c '%n %Y %s' "$OPS_NL" 2>/dev/null; } | md5sum; }
OPS_BEFORE=$(ops_sig)

mkdir -p "$T/cfg" "$T/raw" "$T/tcb" "$T/bin"
cp "$FIX/004478.config" "$T/cfg/004478.config"
cp "$FIX/004476.config" "$T/cfg/004476.config"
cp "$FIX/004476.config" "$T/cfg/009006.config"
cp "$FIX/TCB_004478.log.part" "$T/tcb/TCB_009004.log"
cp "$FIX/004476.config" "$T/cfg/009009.config"
sed 's/^\(  MTHRSM  \)4/\118/' "$FIX/004478.config" > "$T/cfg/009007.config"
for r in 004478 004476 004475 009006 009004 009007 009009; do mkdir -p "$T/raw/$r"; done
for k in $(seq 0 95); do : > "$T/raw/004476/SADC_004476.root.$(printf %05d $k)"; done

cat > "$T/bin/fake-extract.sh" <<'EOF'
#!/bin/bash
# 인자 : run first last dir pids mthrsm ...
run=$1; a=$2; b=$3
echo "$*" >> "$FW_ARGS"
src() { awk -F'\t' -v s="$2" -v k="$3" '$1=="SUB" && $2==s {OFS="\t"; $2=k; print}' "$FW_FIX/extract_$1.txt"; }
for ((k=a; k<=b; k++)); do
   [ -n "${FW_MISSING:-}" ] && [ "$k" = "$FW_MISSING" ] && { printf 'MISSING\t%d\n' "$k"; continue; }
   case $run in
      4478|4476|4475) src "$run" "$k" "$k" ;;
      9006) if [ $k -lt 30 ]; then src 4476 $k $k; elif [ $k -lt 70 ]; then src 4475 $k $k; else src 4476 $((k-60)) $k; fi ;;
      9004|9007) src 4478 "$k" "$k" ;;
      9009) if [ $k -lt 10 ] || [ $k -ge 20 ]; then src 4475 $k $k; else src 4476 95 $k; fi ;;   # 4476 sub 95 = 실물의 빈 서브런 줄
   esac
done
EOF
cat > "$T/bin/fake-notify.sh" <<'EOF'
#!/bin/bash
echo "$*" >> "$FW_NOTES"
d=""; while [ $# -gt 0 ]; do [ "$1" = --detail-file ] && d=$2; shift; done
[ -n "$d" ] && cp "$d" "$FW_NOTES.detail"
exit 0
EOF
cat > "$T/bin/crontab" <<'EOF'
#!/bin/bash
if [ "${1:-}" = -l ]; then cat "$FW_CRON" 2>/dev/null; else cat > "$FW_CRON"; fi
EOF
chmod +x "$T/bin/"*

export FAULTWATCH_PARAMS=$T/none.params FAULTWATCH_DB=$T/none.db FAULTWATCH_HB=$T/hb
export FAULTWATCH_CONFIG_DIRS=$T/cfg FAULTWATCH_RAW_ROOTS=$T/raw FAULTWATCH_TCBLOG_DIRS=$T/tcb
export FAULTWATCH_EXTRACT=$T/bin/fake-extract.sh FAULTWATCH_NOTIFY=$T/bin/fake-notify.sh
export FW_FIX=$FIX FW_ARGS=$T/args FW_NOTES=$T/notes
hb() {   # $1=run $2=subrun $3=phase $4=daqtime
   printf 'time=%s\npid=1\nphase=%s\nrun=%s\nsubrun=%s\nstate=Running\ndaqtime=%s\n' "$(date +%s)" "$3" "$1" "$2" "${4:-50000}" > "$T/hb"
}
newdir() { export FAULTWATCH_DIR=$T/fw$1; rm -f "$FW_NOTES" "$FW_NOTES.detail" "$FW_ARGS"; }
nnotes() { [ -r "$FW_NOTES" ] && grep -c "^$1 " "$FW_NOTES" || echo 0; }
stv() { sed -n "s/^$1=//p" "$FAULTWATCH_DIR/state" 2>/dev/null; }

# [1] heartbeat 없음 / phase != running / warmup -> 조용히, 추출 안 함
newdir 1; rm -f "$T/hb"
"$FW"; rc=$?
chk "hb 없음 rc 0" '[ $rc -eq 0 ]'
chk "hb 없음 추출 안 함" '[ ! -s "$FW_ARGS" ]'
hb 4478 100 ended; "$FW"
chk "phase=ended 추출 안 함" '[ ! -s "$FW_ARGS" ]'
chk "phase=ended 메모" 'grep -q "수집 안 함" "$FAULTWATCH_DIR/state"'
hb 4478 100 running 100; "$FW"
chk "warmup 추출 안 함" '[ ! -s "$FW_ARGS" ]'
hb 4478 100 running 50000; printf 'time=%s\n' $(( $(date +%s) - 900 )) > "$T/hb.old"; sed -i "s/^time=.*/time=$(( $(date +%s) - 900 ))/" "$T/hb"; "$FW"
chk "오래된 hb 추출 안 함" '[ ! -s "$FW_ARGS" ]'

# [2] 정상 m4 (run 4478 실물) : 서브런 1..closed, MTHRSM·PID 를 설정 사본에서, 묶음 OK, 알림 없음
newdir 2; hb 4478 52 running
"$FW"
chk "m4 MTHRSM 4 를 설정에서" '[ "$(stv mthrsm)" = 4 ]'
chk "PID 는 SADCT 블록 줄" '[ "$(stv pids)" = "38,27,9,24,15,30,4,5,2,18,1,3,12,33,7,10,19,8,29,28,11,26,23,25,13,21,17,16,6,20" ]'
chk "추출기에 mthrsm 4 전달" 'grep -q " 4$" "$FW_ARGS"'
chk "lag 2 : 서브런 50 까지 (hb 52)" '[ "$(stv last_sub)" = 50 ]'
chk "서브런 0 은 건너뜀" '! awk -F"\t" "\$2==0" "$FAULTWATCH_DIR/subruns.tsv" | grep -q .'
chk "묶음 0..4 (5 개)" '[ "$(grep -vc "^#" "$FAULTWATCH_DIR/groups.tsv")" = 5 ]'
chk "정상 m4 전부 OK" '[ "$(awk -F"\t" "!/^#/ && \$18!=\"OK\"" "$FAULTWATCH_DIR/groups.tsv" | wc -l)" = 0 ]'
chk "정상 m4 low 0" '[ "$(awk -F"\t" "!/^#/ && \$9+0>0" "$FAULTWATCH_DIR/groups.tsv" | wc -l)" = 0 ]'
chk "정상 m4 알림 없음" '[ ! -s "$FW_NOTES" ]'
hb 4478 63 running; : > "$FW_ARGS"; "$FW"
chk "증분 : 51..61 만" 'grep -q "^4478 51 61 " "$FW_ARGS"'
chk "증분 : 묶음 5 추가" '[ "$(grep -vc "^#" "$FAULTWATCH_DIR/groups.tsv")" = 6 ]'
: > "$FW_ARGS"; "$FW"
chk "새 서브런 없으면 추출 안 함" '[ ! -s "$FW_ARGS" ]'

# [3] MTHRSM 을 TCB 로그에서 (설정 사본 없음)
newdir 3; hb 9004 12 running; "$FW"
chk "TCB 로그 MTHRSM(4)" '[ "$(stv mthrsm)" = 4 ]'
chk "설정 없으면 기본 PID" '[ -n "$(stv pids)" ]'

# [4] 고장 순서 (m6) : 4476 정상 -> 4475 고장 -> 4476 정상
newdir 4; hb 9006 32 running; "$FW"
chk "m6 MTHRSM 6" '[ "$(stv mthrsm)" = 6 ]'
chk "정상 구간 알림 없음" '[ "$(nnotes trigger_fault)" = 0 ]'
hb 9006 42 running; "$FW"
chk "ALARM 1 묶음 : 아직 알림 없음" '[ "$(nnotes trigger_fault)" = 0 ]'
chk "ALARM 1 묶음 기록" '[ "$(awk -F"\t" "\$2==3 && \$18==\"ALARM\"" "$FAULTWATCH_DIR/groups.tsv" | wc -l)" = 1 ]'
hb 9006 52 running; "$FW"
chk "ALARM 2 묶음 연속 : trigger_fault 1 통" '[ "$(nnotes trigger_fault)" = 1 ]'
chk "알림에 런 · 사유" 'grep -q "^trigger_fault --run 9006 --msg .*low" "$FW_NOTES"'
chk "상세에 최근 묶음 표" 'grep -q "ALARM" "$FW_NOTES.detail" && grep -q "최근 묶음" "$FW_NOTES.detail"'
chk "state active=1" '[ "$(stv active)" = 1 ]'
hb 9006 72 running; "$FW"
chk "이어지는 동안 재알림 없음 (6 h 안)" '[ "$(nnotes trigger_fault)" = 1 ]'
FAULTWATCH_NOW=$(( $(date +%s) + 7*3600 )); export FAULTWATCH_NOW
sed -i "s/^time=.*/time=$FAULTWATCH_NOW/" "$T/hb"; sed -i "s/^subrun=.*/subrun=72/" "$T/hb"
sed -i 's/^last_sub=.*/last_sub=59/; s/^last_group=.*/last_group=5/' "$FAULTWATCH_DIR/state"
awk -F'\t' '!($2>=60)' "$FAULTWATCH_DIR/subruns.tsv" > "$T/s.tmp" && mv "$T/s.tmp" "$FAULTWATCH_DIR/subruns.tsv"
"$FW"
chk "6 h 뒤 재알림 1 통" '[ "$(nnotes trigger_fault)" = 2 ]'
unset FAULTWATCH_NOW
hb 9006 92 running; "$FW"
chk "OK 2 묶음 연속 : resolved 1 통" '[ "$(nnotes trigger_fault_resolved)" = 1 ]'
chk "state active=0" '[ "$(stv active)" = 0 ]'
hb 9006 97 running; "$FW"
chk "resolved 는 한 번만" '[ "$(nnotes trigger_fault_resolved)" = 1 ]'

# [5] 새 런 : 런 상태는 새로, 알림 상태는 이어간다
sed -i 's/^active=.*/active=1/; s/^consec_ok=.*/consec_ok=0/' "$FAULTWATCH_DIR/state"
hb 4478 12 running; "$FW"
chk "새 런 4478 last_sub 10" '[ "$(stv run)" = 4478 ] && [ "$(stv last_sub)" = 10 ]'
chk "새 런 MTHRSM 다시 읽음" '[ "$(stv mthrsm)" = 4 ]'
chk "알림 상태 유지" '[ "$(stv active)" = 1 ]'

# [6] 빠진 파일 : 그 앞에서 멈추고, STALL_MAX(6) 회째에 빈 서브런으로 넘긴다
newdir 6; export FW_MISSING=5; hb 4478 22 running
for i in 1 2 3 4 5 6; do "$FW"; done
chk "MISSING 앞에서 멈춤 (last_sub 4)" '[ "$(stv last_sub)" = 4 ]'
"$FW"
chk "7 회째 넘김 (last_sub 20)" '[ "$(stv last_sub)" = 20 ]'
chk "빈 서브런 줄 (nev -1)" '[ "$(awk -F"\t" "\$2==5 && \$3==-1" "$FAULTWATCH_DIR/subruns.tsv" | wc -l)" = 1 ]'
unset FW_MISSING

# [7] --dry-run : 상태·표·알림 무접촉
newdir 7; hb 9006 52 running
"$FW" --dry-run > "$T/dry.out" 2>&1
chk "dry-run 상태 파일 안 만듦" '[ ! -e "$FAULTWATCH_DIR/state" ]'
chk "dry-run 알림 안 부름" '[ ! -s "$FW_NOTES" ]'
chk "dry-run 은 알릴 것을 찍는다" 'grep -q "\[DRY\] 알림 trigger_fault" "$T/dry.out"'
"$FW" > /dev/null; S1=$(md5sum "$FAULTWATCH_DIR/state" "$FAULTWATCH_DIR/groups.tsv" "$FAULTWATCH_DIR/subruns.tsv")
hb 9006 92 running; "$FW" --dry-run > /dev/null 2>&1
chk "dry-run 은 있는 상태를 바꾸지 않음" '[ "$S1" = "$(md5sum "$FAULTWATCH_DIR/state" "$FAULTWATCH_DIR/groups.tsv" "$FAULTWATCH_DIR/subruns.tsv")" ]'

# [8] --status 는 읽기만
S1=$(md5sum "$FAULTWATCH_DIR/state" "$FAULTWATCH_DIR/groups.tsv")
"$FW" --status > "$T/st.out"
chk "--status 표" 'grep -q "ALARM" "$T/st.out" && grep -q "알림 중" "$T/st.out"'
chk "--status 상태 불변" '[ "$S1" = "$(md5sum "$FAULTWATCH_DIR/state" "$FAULTWATCH_DIR/groups.tsv")" ]'

# [9] --no-notify
newdir 9; hb 9006 52 running; "$FW" --no-notify
chk "--no-notify 알림 안 부름" '[ ! -s "$FW_NOTES" ]'
chk "--no-notify 로그" 'grep -q "알림 생략(--no-notify) trigger_fault" "$FAULTWATCH_DIR/faultwatch.log"'

# [10] 손 실행 : 표를 화면에, 상태 무접촉
newdir 10; "$FW" --run 4475 --from 0 --to 39 > "$T/man.out" 2>&1
chk "손 실행 ALARM 표" '[ "$(grep -c " ALARM " "$T/man.out")" = 4 ]'
chk "손 실행 상태 없음" '[ ! -e "$FAULTWATCH_DIR" ]'
"$FW" 4476 "$T/raw/004476" '2026-12-06 22:24:42' 10 > "$T/man2.out" 2>&1
chk "옛 꼴 인자 (정상 m6 OK)" 'grep -q "12-06_22:24" "$T/man2.out" && ! grep -q " ALARM " "$T/man2.out"'

# [11] cron 환경 (env -i, cd /)
newdir 11; hb 4478 32 running
( cd / && env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH=/usr/bin:/bin HOME="$HOME" FAULTWATCH_PARAMS="$FAULTWATCH_PARAMS" FAULTWATCH_DB="$FAULTWATCH_DB" \
    FAULTWATCH_HB="$T/hb" FAULTWATCH_CONFIG_DIRS="$T/cfg" FAULTWATCH_RAW_ROOTS="$T/raw" FAULTWATCH_TCBLOG_DIRS="$T/tcb" \
    FAULTWATCH_EXTRACT="$FAULTWATCH_EXTRACT" FAULTWATCH_NOTIFY="$FAULTWATCH_NOTIFY" FAULTWATCH_DIR="$FAULTWATCH_DIR" \
    FW_FIX="$FW_FIX" FW_ARGS="$FW_ARGS" FW_NOTES="$FW_NOTES" bash "$FW" ); rc=$?
chk "cron 환경 rc 0" '[ $rc -eq 0 ]'
chk "cron 환경 묶음 3 개" '[ "$(grep -vc "^#" "$FAULTWATCH_DIR/groups.tsv")" = 3 ]'

# [12] 동시 실행은 잠금으로 건너뜀
exec 8> "$FAULTWATCH_DIR/.lock"; flock -n 8
mkdir -p "$WATCHDOG_DIR"; touch -d '2 hours ago' "$WATCHDOG_DIR/faultwatch.ok"; WDM0=$(stat -c %Y "$WATCHDOG_DIR/faultwatch.ok")
hb 4478 52 running; : > "$FW_ARGS"; "$FW"
chk "잠금 중이면 건너뜀" '[ ! -s "$FW_ARGS" ]'
chk "잠금에 막힌 회차는 성공 표식을 안 바꾼다 (3 회전)" '[ "$(stat -c %Y "$WATCHDOG_DIR/faultwatch.ok")" = "$WDM0" ]'
exec 8>&-

# [13] --install-cron (가짜 crontab)
export FW_CRON=$T/cron; printf '7 * * * * something\n# old note scripts/faultwatch.sh\n' > "$FW_CRON"
PATH="$T/bin:$PATH" HOME="$T" FAULTWATCH_OPS_DIR=/somewhere/else "$FW" --install-cron > /dev/null 2> "$T/c0.err"
chk "운영 디렉터리 아니면 거부" 'grep -q "거부" "$T/c0.err" && ! grep -q "^\*/10" "$FW_CRON"'
PATH="$T/bin:$PATH" HOME="$T" FAULTWATCH_OPS_DIR="$REPO" "$FW" --install-cron > /dev/null
chk "주석 줄은 중복으로 안 봄 (운영 경로면 등록)" 'grep -q "^\*/10 .*scripts/faultwatch.sh" "$FW_CRON"'
: > "$FW_CRON"; printf '7 * * * * something\n' > "$FW_CRON"
PATH="$T/bin:$PATH" HOME="$T" FAULTWATCH_OPS_DIR=/somewhere/else "$FW" --install-cron --force-dir > /dev/null
chk "cron 한 줄 추가 · 기존 유지" 'grep -q "^\*/10 .*scripts/faultwatch.sh" "$FW_CRON" && grep -q something "$FW_CRON"'
PATH="$T/bin:$PATH" HOME="$T" "$FW" --install-cron --force-dir > "$T/c2.out"
chk "두 번째는 이미 등록" 'grep -q "이미" "$T/c2.out" && [ "$(grep -c "^\*/10 " "$FW_CRON")" = 1 ]'

# [16] B1 : 상태를 지우고 다시 돌려도 / 런이 왕복해도 같은 서브런이 두 번 쌓이지 않는다
newdir 16; hb 4478 52 running; "$FW"; G1=$(grep -v '^#' "$FAULTWATCH_DIR/groups.tsv" | cut -f1-17,18 | md5sum)
rm -f "$FAULTWATCH_DIR/state"; "$FW"
chk "state 삭제 뒤 서브런 줄 50 (중복 없음)" '[ "$(awk -F"\t" "\$1==4478" "$FAULTWATCH_DIR/subruns.tsv" | wc -l)" = 50 ]'
chk "state 삭제 뒤 묶음 값·수준 불변" '[ "$G1" = "$(grep -v "^#" "$FAULTWATCH_DIR/groups.tsv" | cut -f1-17,18 | md5sum)" ]'
for i in 1 2 3; do hb 4476 52 running; "$FW"; hb 4478 52 running; "$FW"; done
chk "런 왕복 3 회 뒤 알림 0" '[ ! -s "$FW_NOTES" ]'
chk "런 왕복 뒤 4478 줄 50" '[ "$(awk -F"\t" "\$1==4478" "$FAULTWATCH_DIR/subruns.tsv" | wc -l)" = 50 ]'
chk "런 왕복 뒤 묶음 불변" '[ "$G1" = "$(awk -F"\t" "!/^#/ && \$1==4478" "$FAULTWATCH_DIR/groups.tsv" | cut -f1-17,18 | md5sum)" ]'
printf '4478\t5\t1000\t300\t360\t0\t900\t900\t60\t0\t0\t0\t900\t40\t60\t4\n' >> "$FAULTWATCH_DIR/subruns.tsv"
sed -i 's/^last_group=.*/last_group=-1/' "$FAULTWATCH_DIR/state"; hb 4478 53 running; "$FW"
N0=$(awk -F"\t" '$1==4478 && $2==0' "$FAULTWATCH_DIR/groups.tsv" | head -1 | cut -f7)
chk "group_rows 는 (run,sub) 마지막 줄만 (nev = 이전 - 1024 + 1000)" '[ "$(awk -F"\t" "\$1==4478 && \$2==0" "$FAULTWATCH_DIR/groups.tsv" | tail -1 | cut -f7)" = $(( N0 - 24 )) ]'

# [17] 추출기가 죽으면 : --status 경고 · 6 회차 뒤 faultwatch_stuck 한 번 · 풀리면 지움
newdir 17; hb 4478 12 running; "$FW"
EX=$FAULTWATCH_EXTRACT; export FAULTWATCH_EXTRACT=/bin/true
hb 4478 52 running
for i in 1 2 3 4 5; do "$FW"; done
chk "5 회차는 아직 stuck 없음" '[ "$(nnotes faultwatch_stuck)" = 0 ]'
"$FW"
chk "6 회차 stuck 1 통" '[ "$(nnotes faultwatch_stuck)" = 1 ]'
"$FW"; "$FW"
chk "stuck 은 한 번만" '[ "$(nnotes faultwatch_stuck)" = 1 ]'
"$FW" --status > "$T/st17.out"
chk "--status 뒤처짐 경고" 'grep -q "뒤처졌다" "$T/st17.out" && grep -q "faultwatch_stuck 를 보냈다" "$T/st17.out"'
export FAULTWATCH_EXTRACT=$EX; "$FW"
chk "진전 회복 뒤 표식 지움" '[ "$(stv stuck_sent)" = 0 ] && [ "$(stv noprog)" = 0 ] && grep -q "진전 회복" "$FAULTWATCH_DIR/faultwatch.log"'

# [18] 값 없는 옵션은 멈춘다 (무한 루프 아님)
timeout 5 "$FW" --run > /dev/null 2>&1; rc=$?
chk "--run 값 없음 즉시 종료" '[ $rc -eq 0 ]'
timeout 5 "$FW" --status --groups > /dev/null 2>&1; rc=$?
chk "--groups 값 없음 즉시 종료" '[ $rc -eq 0 ]'

# [19] 뮤온 최소 수 경계 : low·early 표에 m6 를 빼서 late 만 판정. min_muons 10000 -> NA, 200 -> ALARM
printf 'faultwatch_low_hz = 4:0.02:0.1\nfaultwatch_early_hz = 4:2.5:5\nfaultwatch_min_muons = 10000\n' > "$T/mm.params"
FAULTWATCH_PARAMS=$T/mm.params "$FW" --run 4475 --from 0 --to 19 > "$T/mm1.out" 2>&1
chk "뮤온 < min : late 판정 안 함 (NA)" '[ "$(grep -c " NA " "$T/mm1.out")" = 2 ] && ! grep -q ALARM "$T/mm1.out"'
sed -i 's/10000/200/' "$T/mm.params"
FAULTWATCH_PARAMS=$T/mm.params "$FW" --run 4475 --from 0 --to 19 > "$T/mm2.out" 2>&1
chk "뮤온 >= min : late 만으로 ALARM" '[ "$(grep -c " ALARM " "$T/mm2.out")" = 2 ] && grep -q "late 2" "$T/mm2.out" && ! grep -q "low " "$T/mm2.out"'

# [20] NA 묶음은 연속 셈을 되돌리지 않는다 : ALARM, NA(빈 서브런), ALARM -> 알림
newdir 20; hb 9009 32 running; "$FW"
chk "가운데 묶음 NA" '[ "$(awk -F"\t" "\$2==1" "$FAULTWATCH_DIR/groups.tsv" | cut -f18)" = NA ]'
chk "ALARM·NA·ALARM 이면 알림 1 통" '[ "$(nnotes trigger_fault)" = 1 ]'

# [21] MTHRSM 이 표에 없으면 --status 가 알린다
newdir 21; hb 9007 22 running; "$FW"; "$FW" --status > "$T/st21.out"
chk "MTHRSM 18 : low·early 판정 안 함 표시" 'grep -q "low·early 판정 안 함 (MTHRSM=18" "$T/st21.out"'

# [22] 알림이 백그라운드 자식을 남겨도(알람 루프처럼) 다음 회차가 잠금에 안 막힌다 (12-24 사고)
cat > "$T/bin/fake-notify-bg.sh" <<'EOF'
#!/bin/bash
echo "$*" >> "$FW_NOTES"
sleep 60 >/dev/null 2>&1 &       # 부른 쪽 fd 를 그대로 물려받는 자식 (setsid · fd 닫기 없음)
echo $! >> "$FW_BGPIDS"
exit 0
EOF
chmod +x "$T/bin/fake-notify-bg.sh"
export FW_BGPIDS=$T/bgpids; : > "$FW_BGPIDS"
newdir 22; NF=$FAULTWATCH_NOTIFY; export FAULTWATCH_NOTIFY=$T/bin/fake-notify-bg.sh
hb 9006 32 running; "$FW"; hb 9006 42 running; "$FW"; hb 9006 52 running; "$FW"
chk "백그라운드 자식을 남긴 알림 1 통" '[ "$(nnotes trigger_fault)" = 1 ] && [ -s "$FW_BGPIDS" ]'
hb 9006 62 running; : > "$FW_ARGS"; "$FW"
chk "다음 회차가 잠금에 안 막힌다" '[ -s "$FW_ARGS" ] && ! grep -qF "건너뛴다" "$FAULTWATCH_DIR/faultwatch.log"'
bgheld=0; for p in $(cat "$FW_BGPIDS"); do ls -l "/proc/$p/fd" 2>/dev/null | grep -qF "$FAULTWATCH_DIR/.lock" && bgheld=1; done
chk "알림의 자식이 잠금 fd 를 안 쥔다" '[ $bgheld -eq 0 ]'
for p in $(cat "$FW_BGPIDS"); do kill "$p" 2>/dev/null; done
export FAULTWATCH_NOTIFY=$NF

# [23] 잠금에 막힌 채 faultwatch_lock_stuck_min(기본 30) 분이 지나면 faultwatch_stuck 한 번 · 풀리면 표식 지움
newdir 23; hb 4478 22 running; "$FW"
exec 8> "$FAULTWATCH_DIR/.lock"; flock -n 8
NOWS=$(date +%s); sed -i "s/^checked=.*/checked=$(( NOWS - 1000 ))/" "$FAULTWATCH_DIR/state"
SC=$(md5sum < "$FAULTWATCH_DIR/state")
hb 4478 32 running; "$FW"
chk "막힌 지 17 분 : 알림 없음" '[ "$(nnotes faultwatch_stuck)" = 0 ] && [ ! -e "$FAULTWATCH_DIR/lock_stuck_sent" ]'
chk "막힌 회차는 state 를 안 쓴다" '[ "$SC" = "$(md5sum < "$FAULTWATCH_DIR/state")" ]'
sed -i "s/^checked=.*/checked=$(( NOWS - 2000 ))/" "$FAULTWATCH_DIR/state"
printf 'faultwatch_lock_stuck_min = 60\n' > "$T/ls.params"
FAULTWATCH_PARAMS=$T/ls.params "$FW"
chk "키 60 분이면 33 분은 알림 없음" '[ "$(nnotes faultwatch_stuck)" = 0 ]'
"$FW"
chk "막힌 지 33 분 : faultwatch_stuck 1 통" '[ "$(nnotes faultwatch_stuck)" = 1 ] && [ -e "$FAULTWATCH_DIR/lock_stuck_sent" ]'
chk "본문에 잠금 보유 pid" 'grep -q "pid $$ " "$FW_NOTES.detail"'
"$FW"; "$FW"
chk "막힌 동안 한 번만" '[ "$(nnotes faultwatch_stuck)" = 1 ]'
"$FW" --status > "$T/st23.out"
chk "--status 잠금 경고" 'grep -qF "잠금이 풀리지 않는다" "$T/st23.out" && grep -q "pid $$ " "$T/st23.out"'
exec 8>&-
hb 4478 42 running; "$FW"
chk "정상 회차 뒤 표식 지움" '[ ! -e "$FAULTWATCH_DIR/lock_stuck_sent" ] && grep -qF "잠금 풀림" "$FAULTWATCH_DIR/faultwatch.log"'
"$FW" --status > "$T/st23b.out"
chk "--status 잠금 경고 사라짐" '! grep -qF "잠금이 풀리지 않는다" "$T/st23b.out"'

# [14] daq-notify : trigger_fault 는 알람+전문가 메일, resolved 는 메일 (dry-run, 운영 로그 무접촉)
export NOTIFY_LOG=$T/notify.log NOTIFY_ALARM_STATE=$T/alarm.state NOTIFY_MAILQ=$T/mailq
"$REPO/scripts/daq-notify.sh" --params "$T/none.params" trigger_fault --run 1 --msg x --dry-run > "$T/dn.out" 2>&1
chk "trigger_fault 알람" 'grep -q "\[DRY\] 알람 : trigger_fault" "$T/dn.out"'
chk "trigger_fault 전문가 메일" 'grep -q "\[DRY\] 메일 -> expert : trigger_fault" "$T/dn.out"'
chk "trigger_fault 할 일 안내" 'grep -q "usbreset 만" "$T/dn.out"'
"$REPO/scripts/daq-notify.sh" --params "$T/none.params" trigger_fault_resolved --run 1 --msg y --dry-run > "$T/dn2.out" 2>&1
chk "resolved 메일만" '! grep -q "알람 :" "$T/dn2.out" && grep -q "메일 -> expert : trigger_fault_resolved" "$T/dn2.out"'
printf 'mail_expert_events = restart fatal trigger_fault trigger_fault_resolved\n' > "$T/p.params"
"$REPO/scripts/daq-notify.sh" --params "$T/p.params" trigger_fault --run 1 --dry-run > "$T/dn3.out" 2>&1
chk "params 목록에 있으면 both" 'grep -q "메일 -> both : trigger_fault" "$T/dn3.out"'
"$REPO/scripts/daq-notify.sh" --params "$T/p.params" faultwatch_stuck --run 1 --dry-run > "$T/dn4.out" 2>&1
chk "faultwatch_stuck 는 책임자만 · 알람 없음" 'grep -q "메일 -> routine : faultwatch_stuck" "$T/dn4.out" && ! grep -q "알람 :" "$T/dn4.out"'

# [15] 운영 자리 불변
chk "운영 /Data_ssd/LOG/faultwatch · daq-notify.log 불변" '[ "$OPS_BEFORE" = "$(ops_sig)" ]'

echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
