#!/usr/bin/env bash
# fieldlog.test.sh -- scripts/fieldlog.sh 시험 (2026-12-27). 운영 기록(/Data_ssd/LOG/fieldlog)에 닿지 않는다 :
#   전부 mktemp 안의 FIELDLOG_FILE · 가짜 heartbeat. 운영 자리를 건드리지 않았는지 끝에서 확인한다.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd); S=$REPO/scripts/fieldlog.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
OPS_DIR=/Data_ssd/LOG/fieldlog
ops_before=$(stat -c '%Y %s' "$OPS_DIR/fieldlog.tsv" 2>/dev/null || echo none)

export FIELDLOG_FILE=$T/fl/fieldlog.tsv FIELDLOG_HB=$T/hb FIELDLOG_PARAMS=$T/none.params DAQ_OPS_MARK=$T/ops-mark.none
printf 'time=1\nphase=running\nrun=4502\nsubrun=10\n' > "$T/hb"
data() { grep -v '^#' "$FIELDLOG_FILE"; }
nf() { data | awk -F'\t' '{ print NF }' | sort -u | tr '\n' ' '; }

echo "[1] 형식"
out=$(bash "$S" add --kind cable --what "PMT 33 신호 케이블 재체결" --who tester 2>&1); rc=$?
chk "rc 0" '[ "$rc" = 0 ]'
chk "디렉터리 · 파일을 만들었다" '[ -f "$FIELDLOG_FILE" ]'
chk "머리줄이 # 로 두 줄" '[ "$(grep -c "^#" "$FIELDLOG_FILE")" = 2 ] && head -1 "$FIELDLOG_FILE" | grep -q "^# fieldlog"'
chk "자료 한 줄 · 7 열" '[ "$(data | wc -l)" = 1 ] && [ "$(nf)" = "7 " ]'
L=$(data | tail -1)
chk "epoch 숫자 · 시각 꼴" 'printf "%s" "$L" | awk -F"\t" "{ exit !(\$1 ~ /^[0-9]+\$/ && \$2 ~ /^20[0-9][0-9]-[0-9][0-9]-[0-9][0-9] [0-9][0-9]:[0-9][0-9]:[0-9][0-9]\$/) }"'
chk "epoch 과 시각 일치" '[ "$(printf "%s" "$L" | cut -f2)" = "$(date -d @"$(printf "%s" "$L" | cut -f1)" "+%F %T")" ]'
chk "src manual · kind cable · who tester · run 4502" '[ "$(printf "%s" "$L" | cut -f3-6 | tr "\t" " ")" = "manual cable tester 4502" ]'
chk "what 그대로" '[ "$(printf "%s" "$L" | cut -f7)" = "PMT 33 신호 케이블 재체결" ]'
bash "$S" add --kind power --what "auto 시험" --auto --quiet
chk "--auto -> src auto" '[ "$(data | tail -1 | cut -f3)" = auto ]'
printf 'run=\nphase=ended\n' > "$T/hb"
bash "$S" add --kind other --what "run 없음" --quiet
chk "heartbeat run 이 비면 -" '[ "$(data | tail -1 | cut -f6)" = - ]'
rm -f "$T/hb"; bash "$S" add --kind other --what "hb 없음" --quiet
chk "heartbeat 파일이 없으면 -" '[ "$(data | tail -1 | cut -f6)" = - ]'
printf 'run=4502\n' > "$T/hb"
bash "$S" add --kind hv --what "--run 지정" --run 4400 --quiet
chk "--run 이 heartbeat 를 이긴다" '[ "$(data | tail -1 | cut -f6)" = 4400 ]'
bash "$S" add --kind hv --what "과거" --when '2026-12-13 07:18' --quiet
chk "--when 은 그 시각 epoch" '[ "$(data | tail -1 | cut -f1)" = "$(date -d "2026-12-13 07:18" +%s)" ] && [ "$(data | tail -1 | cut -f2)" = "2026-12-13 07:18:00" ]'
FIELDLOG_WHO="park kim" bash "$S" add --kind hv --what "who 공백" --quiet
chk "who 의 공백은 _ (열이 안 늘어난다)" '[ "$(data | tail -1 | cut -f5)" = park_kim ] && [ "$(nf)" = "7 " ]'

echo "[2] kind 거부 · 사용법"
n0=$(data | wc -l)
out=$(bash "$S" add --kind bogus --what x 2>&1); rc=$?
chk "모르는 kind -> rc 2 · 쓰지 않음" '[ "$rc" = 2 ] && [ "$(data | wc -l)" = "$n0" ] && printf "%s" "$out" | grep -q "모르는 kind"'
for k in field hv cable power usbreset notice threshold config hold_set hold_clear reboot sup_stop sup_start recover other; do
   bash "$S" add --kind "$k" --what "kind $k" --quiet || bad "kind $k 거부됨"
done
chk "허용 kind 15 개 전부 기록" '[ "$(data | wc -l)" = $(( n0 + 15 )) ]'
out=$(bash "$S" add --kind hv 2>&1); rc=$?
chk "--what 없음 -> rc 2" '[ "$rc" = 2 ]'
out=$(bash "$S" add --kind hv --what "   " 2>&1); rc=$?
chk "공백뿐인 what -> rc 2" '[ "$rc" = 2 ]'
out=$(bash "$S" add --kind hv --what x --when 'not a date' 2>&1); rc=$?
chk "읽을 수 없는 --when -> rc 2" '[ "$rc" = 2 ]'
out=$(bash "$S" add --kind hv --what x --run abc 2>&1); rc=$?
chk "숫자 아닌 --run -> rc 2" '[ "$rc" = 2 ]'
chk "--quiet 면 거부도 rc 0 · 출력 없음" '[ -z "$(bash "$S" add --kind bogus --what x --quiet 2>&1)" ] && bash "$S" add --kind bogus --what x --quiet'
out=$(bash "$S" frob 2>&1); rc=$?
chk "모르는 인자 -> rc 2" '[ "$rc" = 2 ]'

echo "[3] 탭 · 줄바꿈 정리 · 400 글자"
bash "$S" add --kind field --what $'앞\t탭\n줄바꿈\r\n끝  ' --quiet
chk "탭/CR/LF 가 공백, 열 7 그대로" '[ "$(data | tail -1 | cut -f7)" = "앞 탭 줄바꿈  끝" ] && [ "$(nf)" = "7 " ]'
long=$(printf '가%.0s' $(seq 500))
bash "$S" add --kind field --what "$long" --quiet
chk "한글 500 글자 -> 400 글자 (UTF-8 글자 단위)" '[ "$(data | tail -1 | cut -f7 | LC_ALL=C.UTF-8 awk "{ print length(\$0) }")" = 400 ]'
chk "잘린 끝이 깨진 바이트가 아니다" 'data | tail -1 | cut -f7 | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1'
bash "$S" add --kind field --what $'who\ttab' --who $'a\tb' --quiet
chk "who 의 탭도 정리" '[ "$(nf)" = "7 " ]'

echo "[4] 동시 20 개 add 에 줄이 안 섞인다"
rm -rf "$T/c"; export FIELDLOG_FILE=$T/c/fieldlog.tsv
for i in $(seq 1 20); do
   bash "$S" add --kind other --what "동시 $i $(printf 'x%.0s' $(seq 300))" --auto --quiet &
done
wait
chk "자료 20 줄" '[ "$(data | wc -l)" = 20 ]'
chk "전부 7 열" '[ "$(nf)" = "7 " ]'
chk "번호 1..20 이 한 번씩" '[ "$(data | cut -f7 | awk "{ print \$2 }" | sort -n | tr "\n" " ")" = "$(seq 1 20 | tr "\n" " ")" ]'
chk "머리줄은 정확히 한 번 (동시 생성)" '[ "$(grep -c "^# fieldlog" "$FIELDLOG_FILE")" = 1 ] && head -1 "$FIELDLOG_FILE" | grep -q "^# fieldlog"'
chk "임시 파일이 남지 않았다" '[ "$(ls "$T/c" | wc -l)" = 1 ]'

echo "[5] --quiet 는 쓸 수 없는 경로에서도 rc 0"
mkdir -p "$T/ro"; chmod 555 "$T/ro"
out=$(FIELDLOG_FILE=$T/ro/sub/f.tsv bash "$S" add --kind hv --what x --auto --quiet 2>&1); rc=$?
chk "rc 0 · 출력 없음" '[ "$rc" = 0 ] && [ -z "$out" ]'
out=$(FIELDLOG_FILE=$T/ro/sub/f.tsv bash "$S" add --kind hv --what x 2>&1); rc=$?
chk "--quiet 없으면 rc 1 + 사유" '[ "$rc" = 1 ] && printf "%s" "$out" | grep -q "만들 수 없다"'
out=$(FIELDLOG_FILE=/proc/nonexistent/f.tsv bash "$S" add --kind hv --what x --quiet 2>&1); rc=$?
chk "/proc 밑도 rc 0" '[ "$rc" = 0 ] && [ -z "$out" ]'
chmod 755 "$T/ro"
s=$(date +%s%N); FIELDLOG_FILE=$T/ro/f.tsv bash "$S" add --kind hv --what x --auto --quiet; e=$(( ($(date +%s%N) - s) / 1000000 ))
chk "한 번 기록 1 초 안 (${e} ms)" '[ "$e" -lt 1000 ]'

echo "[6] list · since · kind · --status"
export FIELDLOG_FILE=$T/l.tsv
bash "$S" add --kind hv --what "옛것" --when '2026-12-01 10:00' --quiet
bash "$S" add --kind cable --what "가운데" --when '2026-12-13 07:00' --quiet
bash "$S" add --kind cable --what "새것" --when '2026-12-27 09:00' --quiet
out=$(bash "$S" list)
chk "list 3 줄" '[ "$(printf "%s\n" "$out" | grep -c .)" = 3 ]'
chk "list 가 머리줄을 안 보인다" '! printf "%s" "$out" | grep -q "^#"'
chk "--since 12-10 -> 2 줄" '[ "$(bash "$S" list --since 2026-12-10 | grep -c .)" = 2 ]'
chk "--since 시각까지" '[ "$(bash "$S" list --since "2026-12-27 08:59" | grep -c .)" = 1 ]'
chk "--kind cable --last 1 -> 새것" 'bash "$S" list --kind cable --last 1 | grep -q 새것 && [ "$(bash "$S" list --kind cable --last 1 | grep -c .)" = 1 ]'
chk "--since 못 읽으면 rc 2" '! bash "$S" list --since nonsense >/dev/null 2>&1'
before=$(stat -c '%Y %s' "$FIELDLOG_FILE")
st=$(bash "$S" --status)
chk "--status : 파일 · 줄 수 3 · 마지막 줄" 'printf "%s" "$st" | grep -q "$FIELDLOG_FILE" && printf "%s" "$st" | grep -q "줄 수  : 3" && printf "%s" "$st" | grep -q 새것'
chk "--status · list 는 쓰지 않는다" '[ "$(stat -c "%Y %s" "$FIELDLOG_FILE")" = "$before" ]'
chk "없는 파일의 list 는 rc 0" 'FIELDLOG_FILE=$T/nofile bash "$S" list | grep -q "기록 없음"'

echo "[7] params 의 fieldlog_file"
printf 'smtp_pass = secret\nfieldlog_file = %s/from-params.tsv   # 주석\nheartbeat = %s/hb\n' "$T" "$T" > "$T/p.params"
( unset FIELDLOG_FILE FIELDLOG_HB; FIELDLOG_PARAMS=$T/p.params bash "$S" add --kind hv --what "params" --quiet )
chk "params 의 자리에 썼다" '[ -f "$T/from-params.tsv" ] && grep -q params "$T/from-params.tsv"'
chk "params 의 heartbeat 로 run" '[ "$(grep -v "^#" "$T/from-params.tsv" | cut -f6)" = 4502 ]'
chk "--status 가 자격증명을 안 보인다" '! ( unset FIELDLOG_FILE; FIELDLOG_PARAMS=$T/p.params bash "$S" --status ) | grep -q secret'
( FIELDLOG_PARAMS=$T/p.params bash "$S" add --kind hv --what "--file" --file "$T/cli.tsv" --quiet )
chk "--file 이 FIELDLOG_FILE · params 를 이긴다" '[ -f "$T/cli.tsv" ]'

echo "[8] 운영 표식이 다른 저장소를 가리키면 운영 기록에 쓰지 않는다"
echo /nonexistent/ops-repo > "$T/ops-mark.other"
out=$( unset FIELDLOG_FILE; DAQ_OPS_MARK=$T/ops-mark.other FIELDLOG_PARAMS=$T/none.params bash "$S" add --kind hv --what x 2>&1 ); rc=$?
chk "기록 파일을 안 주면 rc 1 + 사유" '[ "$rc" = 1 ] && printf "%s" "$out" | grep -q "운영 표식"'
out=$( unset FIELDLOG_FILE; DAQ_OPS_MARK=$T/ops-mark.other FIELDLOG_PARAMS=$T/none.params bash "$S" add --kind hv --what x --auto --quiet 2>&1 ); rc=$?
chk "--auto --quiet 는 조용히 0" '[ "$rc" = 0 ] && [ -z "$out" ]'
out=$( DAQ_OPS_MARK=$T/ops-mark.other FIELDLOG_FILE=$T/given.tsv bash "$S" add --kind hv --what x 2>&1 ); rc=$?
chk "FIELDLOG_FILE 을 주면 운영 아님이어도 쓴다" '[ "$rc" = 0 ] && [ -f "$T/given.tsv" ]'
st=$( unset FIELDLOG_FILE; DAQ_OPS_MARK=$T/ops-mark.other FIELDLOG_PARAMS=$T/none.params bash "$S" --status )
chk "--status 에 '막힘'" 'printf "%s" "$st" | grep -q "막힘"'

echo "[9] cron 환경 (cd / · env -i)"
out=$(cd / && env -i PATH=/usr/bin:/bin HOME="$T" FIELDLOG_FILE="$T/env.tsv" FIELDLOG_HB="$T/hb" FIELDLOG_PARAMS="$T/none.params" DAQ_OPS_MARK="$T/ops-mark.none" \
      bash "$S" add --kind reboot --what "env -i 한글 $(printf '나%.0s' $(seq 450))" --auto 2>&1); rc=$?
chk "rc 0" '[ "$rc" = 0 ]'
chk "7 열 · run 4502 · src auto" '[ "$(grep -v "^#" "$T/env.tsv" | awk -F"\t" "{ print NF, \$3, \$6 }")" = "7 auto 4502" ]'
chk "env -i 에서도 UTF-8 글자 단위로 자른다" 'grep -v "^#" "$T/env.tsv" | cut -f7 | iconv -f UTF-8 -t UTF-8 >/dev/null 2>&1 && [ "$(grep -v "^#" "$T/env.tsv" | cut -f7 | LC_ALL=C.UTF-8 awk "{ print length(\$0) }")" = 400 ]'
out=$(cd / && env -i PATH=/usr/bin:/bin HOME="$T" FIELDLOG_FILE="$T/env.tsv" bash "$S" --status 2>&1); rc=$?
chk "env -i --status rc 0" '[ "$rc" = 0 ]'

echo "[10] src/NOTICE_CODE_RUN.sh 끝 줄 (격리 사본 : NOTICEDIR 을 가짜 폴더로, root 는 가짜 -- 진짜 보드에 닿지 않는다)"
N=$T/notice; mkdir -p "$N/repo/src" "$N/repo/scripts" "$N/nd/test/nkfadc500" "$N/nd/test/m64adc" "$N/bin"
cp "$S" "$N/repo/scripts/fieldlog.sh"; cp "$REPO/scripts/ops-guard-lib.sh" "$N/repo/scripts/"
sed "s#^NOTICEDIR=.*#NOTICEDIR=\"$N/nd\"#" "$REPO/src/NOTICE_CODE_RUN.sh" > "$N/repo/src/NOTICE_CODE_RUN.sh"
chk "사본의 NOTICEDIR 이 가짜 폴더다 (진짜 경로가 안 남았다)" 'grep -q "^NOTICEDIR=\"$N/nd\"" "$N/repo/src/NOTICE_CODE_RUN.sh" && ! grep -q "/home/frontend/DAQ/NOTICE" "$N/repo/src/NOTICE_CODE_RUN.sh"'
#  ★ 사본에 진짜 NOTICE 경로가 남았으면 여기서 멈춘다 (진짜 notice_env.sh · root 매크로를 부르면 보드에 닿는다)
grep -q "/home/frontend/DAQ/NOTICE" "$N/repo/src/NOTICE_CODE_RUN.sh" && { echo "  FAIL 사본에 진짜 NOTICE 경로가 남았다 -- 중단"; exit 1; }
: > "$N/nd/notice_env.sh"
printf '#!/bin/bash\necho "ROOT $*" >> "%s/root.calls"; exit ${FAKE_ROOT_RC:-0}\n' "$N" > "$N/bin/root"; chmod +x "$N/bin/root"
export FIELDLOG_FILE=$T/notice.tsv
PATH="$N/bin:$PATH" bash "$N/repo/src/NOTICE_CODE_RUN.sh" >/dev/null 2>&1; rc=$?
chk "가짜 root 를 두 번 불렀다 (sadc_.C · fadc_.C)" '[ "$(grep -c "^ROOT" "$N/root.calls")" = 2 ]'
chk "종료코드 0 그대로 · notice 한 줄" '[ "$rc" = 0 ] && [ "$(grep -v "^#" "$FIELDLOG_FILE" | cut -f3,4 | tr "\t" " ")" = "auto notice" ]'
rm -f "$FIELDLOG_FILE"; FAKE_ROOT_RC=7 PATH="$N/bin:$PATH" bash "$N/repo/src/NOTICE_CODE_RUN.sh" >/dev/null 2>&1; rc=$?
chk "마지막 root 의 종료코드 7 을 그대로 돌려준다 (usb-recover 가 이것을 본다)" '[ "$rc" = 7 ] && grep -v "^#" "$FIELDLOG_FILE" | grep -q "마지막 종료코드 7"'
rm -f "$FIELDLOG_FILE"; NOTICE_NO_FIELDLOG=1 PATH="$N/bin:$PATH" bash "$N/repo/src/NOTICE_CODE_RUN.sh" >/dev/null 2>&1
chk "NOTICE_NO_FIELDLOG=1 이면 0 줄" '[ ! -s "$FIELDLOG_FILE" ]'
rm -f "$N/repo/scripts/fieldlog.sh"; FAKE_ROOT_RC=3 PATH="$N/bin:$PATH" bash "$N/repo/src/NOTICE_CODE_RUN.sh" >/dev/null 2>&1; rc=$?
chk "fieldlog.sh 가 없어도 종료코드 그대로 (3)" '[ "$rc" = 3 ]'

echo "[11] 운영 기록 자리 불변"
chk "/Data_ssd/LOG/fieldlog/fieldlog.tsv 를 건드리지 않았다" '[ "$(stat -c "%Y %s" "$OPS_DIR/fieldlog.tsv" 2>/dev/null || echo none)" = "$ops_before" ]'

echo
echo "결과 : 통과 $PASS · 실패 $FAIL"
[ "$FAIL" -eq 0 ]
