#!/usr/bin/env bash
# tests/dqjudge-state.test.sh -- dqwatch 판정기(tools/dqwatch/dqjudge.py)의 상태 기계 단위 시험.
#   합성 지문(fp)과 --now 로 연속 조건 · 빠른 2 창 · 런 QA · 잠정 기준 · 재알림 묶음 · 해소 · 짧은 이상 · 기준 불변 ·
#   줄 중복 · NA 공백 · 상태 깨짐 · 접어 두기를 하나씩 본다. 파일은 전부 임시 폴더 안. 메일 · 운영 폴더 무접촉.
#   DQJUDGE=<다른 dqjudge.py> 로 변이(mutant) 판을 시험할 수 있다.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
J=${DQJUDGE:-$REPO/tools/dqwatch/dqjudge.py}
T=$(mktemp -d "${TMPDIR:-/tmp}/dqjudge-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
# 런 QA 의 바깥 자료는 기본으로 끈다 (운영 DB · DAQ 로그 · 현장 기록 · 부팅 시각을 읽지 않게). [22] 가 따로 켠다
export DQWATCH_DB=$T/none.db DQWATCH_DAQLOG_ROOTS=none FIELDLOG_FILE=$T/none.fieldlog DQWATCH_BTIME=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }

M=$T/metrics.tsv
printf '%s\n' '# metric part mode dir warn alarm minn consec cfgdep combine name hint' \
  "$(printf 'f_tail\tF\tabs\tboth\t0.015\t0.04\t50\t3\t0\tmean\t꼬리 몫\tfshape')" \
  "$(printf 'g_rate\tG\trel\tboth\t0.30\t1.0/0.5\t100\t3\t1\trate\t사건 율\tgrate')" \
  "$(printf 'g_unread\tG\tlevel\tup\t0.2\t0.5\t5\t2\t0\tmean\t못 읽은 몫\tgunread')" > "$M"
START=1800000000
R=8001
fresh() {    # $1 = params 줄들 (qa 끄기 · 해소 시간 0 이 기본, 뒤 줄이 이긴다)
   W=$T/w$((++NW)); mkdir -p "$W/fp" "$W/ref" "$W/runinfo"
   P=$W/p.params; printf 'dqwatch_qa_groups = 0\ndqwatch_resolve_min = 0\n%s\n' "${1:-}" > "$P"
   printf 'run=%s\nstart=%s\ncfgid=cf1\nmthrsm=4\npids=11,12\ngroup=1\n' $R $START > "$W/runinfo/$R.env"
   printf '#part\tid\tmetric\tref\tngroups\tstatus\tsource\nF\tc0\tf_tail\t0.30\t10\tblessed\tt\nF\tc1\tf_tail\t0.30\t10\tblessed\tt\n' > "$W/ref/persistent.tsv"
   EV=$W/events.tsv; : > "$EV"
}
NW=0
# grp GI SUB [ch=c0 f_tail value] ... : 묶음 하나 (B 줄 + 지표 줄들). 인자 "F:0:f_tail=0.36" "G:-1:g_rate=300:1000"
grp() {
   local gi=$1 sub=$2 nf=${NF_:-1} x part ch rest met val n; shift 2
   printf 'B\t%s\t%s\t%s\t%s\t%s\t1000\t60\n' $R "$gi" "$sub" "$sub" "$nf" >> "$W/fp/$R.tsv"
   for x in "$@"; do
      part=${x%%:*}; rest=${x#*:}; ch=${rest%%:*}; rest=${rest#*:}
      met=${rest%%=*}; rest=${rest#*=}; val=${rest%%:*}; n=100
      case "$rest" in *:*) n=${rest#*:} ;; esac
      printf '%s\t%s\t%s\t%s\t%s\t%s\t%s\n' "$part" $R "$gi" "$ch" "$met" "$val" "$n" >> "$W/fp/$R.tsv"
   done
}
jg() {      # 판정 한 번. 시각 = 마지막 묶음 끝
   python3 "$J" judge --work "$W" --params "$P" --metrics "$M" --run $R --events "$EV" --now "${1:-$START}" > "$W/out.txt" 2>&1
}
nev()  { grep -c "^$1	" "$EV" 2>/dev/null; }
lastdetail() { tail -1 "$EV" | cut -f4; }
A=0.36; BIG=0.50; OK=0.30

echo "[1] 연속 3 창 : 2 창으로는 알리지 않는다"
fresh
grp 0 0 F:0:f_tail=$A; jg; grp 1 1 F:0:f_tail=$A; jg
chk "알람 창 2 개 -> 알림 없음" "[ \$(nev dq_alarm) -eq 0 ]"
grp 2 2 F:0:f_tail=$A; jg
chk "3 째 창 -> dq_alarm 한 통" "[ \$(nev dq_alarm) -eq 1 ]"
chk "본문 : 시작 · 선언 서브런 (sub 0 시작 · 2 선언)" "grep -qF 'sub 0 시작 · 2 선언' \"\$(lastdetail)\""
chk "alerts.tsv 한 줄" "[ \$(wc -l < $W/alerts.tsv) -eq 1 ]"
md5p=$(md5sum < "$W/ref/persistent.tsv")
grp 3 3 F:1:f_tail=0.31; jg
chk "기준 없는 열쇠도, 판정도 persistent 기준을 바꾸지 않는다 (md5)" "[ \"\$(md5sum < $W/ref/persistent.tsv)\" = '$md5p' ]"
grp 4 4 F:9:f_tail=0.33; jg
chk "기준 없는 채널(c9)은 판정 못 함 (NA), 기준이 생기지 않는다" "! grep -q 'c9' $W/ref/persistent.tsv && [ \"\$(md5sum < $W/ref/persistent.tsv)\" = '$md5p' ]"
W1=$W

echo "[2] 빠른 2 창 (경고폭 2.5 배 넘음)"
fresh
grp 0 0 F:0:f_tail=$BIG; jg
chk "큰 창 1 개 -> 없음" "[ \$(nev dq_alarm) -eq 0 ]"
grp 1 1 F:0:f_tail=$BIG; jg
chk "큰 창 2 개 -> dq_alarm" "[ \$(nev dq_alarm) -eq 1 ]"

echo "[3] 런 QA : 새 런의 첫 3 묶음은 2 창이면 알린다"
fresh 'dqwatch_qa_groups = 3'
grp 0 0 F:0:f_tail=$A; jg
chk "QA 1 창 -> 없음" "[ \$(nev dq_alarm) -eq 0 ]"
grp 1 1 F:0:f_tail=$A; jg
chk "QA 2 창 -> dq_alarm" "[ \$(nev dq_alarm) -eq 1 ]"
chk "본문 : '새 런' 머리" "grep -qF '새 런 $R' \"\$(lastdetail)\""
chk "runqa.tsv 에 ALARM" "grep -qP '\tALARM\t' $W/runqa.tsv 2>/dev/null || (grp 2 2 F:0:f_tail=$OK; jg; grep -qP '\tALARM\t' $W/runqa.tsv)"

echo "[4] 잠정 기준 (설정 의존 지표) : 알람은 나가고 표시가 붙는다, 값은 bless 전까지 고정"
fresh 'dqwatch_provisional_groups = 5'
for i in 0 1 2 3 4; do grp $i $i G:-1:g_rate=100:1000; jg; done
chk "5 묶음 뒤 잠정 기준 provisional" "grep -qP '^G\t-\tg_rate\t100\t5\tprovisional' $W/ref/cfg-cf1.tsv"
md5c=$(md5sum < "$W/ref/cfg-cf1.tsv")
for i in 5 6; do grp $i $i G:-1:g_rate=300:1000; jg; done
chk "잠정 기준 대비 +200 % 2 창 -> 아직 없음" "[ \$(nev dq_alarm) -eq 0 ]"
grp 7 7 G:-1:g_rate=300:1000; jg
chk "3 창 -> dq_alarm (잠정 기준도 알람)" "[ \$(nev dq_alarm) -eq 1 ]"
chk "본문 : (잠정 기준 — 이 설정의 첫 5 묶음, 사람 승인 전)" "grep -qF '(잠정 기준 — 이 설정의 첫 5 묶음, 사람 승인 전)' \"\$(lastdetail)\""
chk "본문 : --bless --part cfg 안내" "grep -qF -- '--part cfg' \"\$(lastdetail)\""
chk "잠정 기준 값은 판정으로 안 바뀐다 (md5)" "[ \"\$(md5sum < $W/ref/cfg-cf1.tsv)\" = '$md5c' ]"
st=$(python3 "$J" status --work "$W" --params "$P" --metrics "$M" --now $START 2>&1)
chk "status : 잠정 기준 N 개 줄" "printf '%s' \"\$st\" | grep -qF '잠정 기준 1 개'"

echo "[5] 재알림 6 시간 · 묶어 보내기 (알림 중인 열쇠 전부 한 통)"
fresh
for i in 0 1 2; do grp $i $i F:0:f_tail=$A; jg; done
chk "c0 알림" "[ \$(nev dq_alarm) -eq 1 ]"
grp 3 180 F:0:f_tail=$A F:1:f_tail=$A; jg
grp 4 181 F:0:f_tail=$A F:1:f_tail=$A; jg
grp 5 182 F:0:f_tail=$A F:1:f_tail=$A; jg
chk "c1 새 알림 (3 시간 뒤) -> 2 통째, 재알림은 아직" "[ \$(nev dq_alarm) -eq 2 ] && ! grep -qF '6 시간 재알림' \"\$(lastdetail)\""
grp 6 300 F:0:f_tail=$A F:1:f_tail=$A; jg
chk "5 시간 : 재알림 없음" "[ \$(nev dq_alarm) -eq 2 ]"
grp 7 362 F:0:f_tail=$A F:1:f_tail=$A; jg
chk "6 시간 : 재알림 한 통" "[ \$(nev dq_alarm) -eq 3 ]"
chk "재알림 한 통에 c0 · c1 둘 다" "d=\$(lastdetail); grep -q 'F:c0:f_tail' \"\$d\" && grep -q 'F:c1:f_tail' \"\$d\" && grep -qF '6 시간 재알림' \"\$d\""
grp 8 545 F:0:f_tail=$A F:1:f_tail=$A; jg
chk "c1 의 원래 재알림 시각(9 시간)에 따로 안 나간다" "[ \$(nev dq_alarm) -eq 3 ]"
grp 9 725 F:0:f_tail=$A F:1:f_tail=$A; jg
chk "12 시간 : 다음 재알림 한 통" "[ \$(nev dq_alarm) -eq 4 ]"

echo "[6] 해소 : OK 10 창"
fresh
for i in 0 1 2; do grp $i $i F:0:f_tail=$A; jg; done
for i in $(seq 3 11); do grp $i $i F:0:f_tail=$OK; jg; done
chk "OK 9 창 -> 아직" "[ \$(nev dq_resolved) -eq 0 ]"
grp 12 12 F:0:f_tail=$OK; jg
chk "OK 10 창 -> dq_resolved" "[ \$(nev dq_resolved) -eq 1 ]"

echo "[7] 짧은 이상 2 번 / 24 시간 -> dq_intermittent"
fresh
grp 0 0 F:0:f_tail=$A; jg; grp 1 1 F:0:f_tail=$A; jg; grp 2 2 F:0:f_tail=$OK; jg
chk "짧은 구간 1 번 -> 없음" "[ \$(nev dq_intermittent) -eq 0 ]"
grp 3 100 F:0:f_tail=$A; jg; grp 4 101 F:0:f_tail=$A; jg; grp 5 102 F:0:f_tail=$OK; jg
chk "짧은 구간 2 번 -> dq_intermittent" "[ \$(nev dq_intermittent) -eq 1 ]"
chk "dq_alarm 은 없음" "[ \$(nev dq_alarm) -eq 0 ]"

echo "[8] 같은 묶음 줄이 두 번 들어가도 한 창"
fresh
grp 0 0 F:0:f_tail=$A
printf 'F\t%s\t0\t0\tf_tail\t%s\t100\n' $R $A >> "$W/fp/$R.tsv"
jg; grp 1 1 F:0:f_tail=$A; jg
chk "중복 줄 + 1 묶음 = 2 창 -> 없음" "[ \$(nev dq_alarm) -eq 0 ]"
grp 2 2 F:0:f_tail=$A; jg
chk "3 묶음 -> dq_alarm" "[ \$(nev dq_alarm) -eq 1 ]"

echo "[9] NA 창은 연속을 끊지 않는다 -- 다만 공백이 상한(6 시간)을 넘으면 끊는다"
fresh
grp 0 0 F:0:f_tail=$A; jg; grp 1 1 F:0:f_tail=NA; jg; grp 2 2 F:0:f_tail=$A; jg; grp 3 3 F:0:f_tail=$A; jg
chk "A NA A A (짧은 공백) -> dq_alarm" "[ \$(nev dq_alarm) -eq 1 ]"
fresh
grp 0 0 F:0:f_tail=$A; jg; grp 1 1 F:0:f_tail=NA; jg; grp 2 400 F:0:f_tail=$A; jg; grp 3 401 F:0:f_tail=$A; jg
chk "A [6.6 시간 공백] A A -> 없음" "[ \$(nev dq_alarm) -eq 0 ]"
grp 4 402 F:0:f_tail=$A; jg
chk "공백 뒤 3 창 -> dq_alarm" "[ \$(nev dq_alarm) -eq 1 ]"

echo "[10] 상태 깨짐 : .bak 로 잇고, 둘 다 없으면 조용히 다시 판정 (옛 알림을 다시 안 낸다)"
fresh
for i in 0 1 2; do grp $i $i F:0:f_tail=$A; jg; done
chk "준비 : 알림 1 통" "[ \$(nev dq_alarm) -eq 1 ]"
grp 3 3 F:0:f_tail=$A; jg
chk "state.json.bak 이 있다" "[ -s $W/state.json.bak ]"
echo '{broken' > "$W/state.json"
grp 4 4 F:0:f_tail=$A; jg; rc=$?
chk "깨진 state : 종료 0" "[ $rc -eq 0 ]"
chk "깨진 state : .bak 로 이어 알림 중 -> 새 알림 없음" "[ \$(nev dq_alarm) -eq 1 ]"
chk "로그 : .bak 으로 이어 간다" "grep -qF 'state.json.bak' $W/dqjudge.log"
rm -f "$W/state.json" "$W/state.json.bak"
grp 5 5 F:0:f_tail=$A; jg
chk "state 둘 다 없음 : 옛 묶음 조용히 -> 알림 다시 안 냄" "[ \$(nev dq_alarm) -eq 1 ]"
chk "alerts.tsv 중복 없음 (1 줄)" "[ \$(wc -l < $W/alerts.tsv) -eq 1 ]"
chk "로그 : 조용히 다시 판정" "grep -qF '조용히 다시 판정' $W/dqjudge.log"
chk "counts.tsv 에 묶음 0~5 각 한 줄" "[ \$(cut -f2 $W/counts.tsv | sort -u | wc -l) -eq 6 ] && [ \$(wc -l < $W/counts.tsv) -eq 6 ]"
#  state.json 만 지움 (.bak 은 한 판 뒤) -> .bak 경로도 조용한 재판정 (N1 고친 뒤에도 옛 알림 재발송 없음)
fresh
for i in 0 1 2 3; do grp $i $i F:0:f_tail=$A; jg; done
grp 4 4 F:0:f_tail=$A; jg
rm -f "$W/state.json"
grp 5 5 F:0:f_tail=$A; jg
chk "state.json 만 지움 : .bak(한 판 뒤)로 잇고 알림 다시 안 냄" "[ \$(nev dq_alarm) -eq 1 ] && [ \$(wc -l < $W/counts.tsv) -eq 6 ]"

echo "[11] 접어 둔 열쇠는 메일이 없다"
fresh
printf 'F:c0:f_tail\t%d\tt\ttest ack\n' $((START + 86400 * 30)) > "$W/acks.tsv"
for i in 0 1 2; do grp $i $i F:0:f_tail=$A; jg; done
chk "알림 없음" "[ \$(nev dq_alarm) -eq 0 ]"
chk "로그에 접어 둠" "grep -qF '접어 둠(ack) dq_alarm F:c0:f_tail' $W/dqjudge.log"

echo "[12] 나쁜 줄 · 못 읽은 묶음"
fresh
grp 0 0 F:0:f_tail=$A
printf 'F\t%s\t0\t0\tf_tail\t0.31\t\nF\t%s\t1\t0\tf_tail\t1e\nB\t%s\t1\n' $R $R $R >> "$W/fp/$R.tsv"
grp 1 1 F:0:f_tail=$A; grp 2 2 F:0:f_tail=$A; jg; rc=$?
chk "나쁜 줄이 있어도 종료 0" "[ $rc -eq 0 ]"
chk "나쁜 줄을 건너뛰고 판정 -> dq_alarm" "[ \$(nev dq_alarm) -eq 1 ]"
chk "로그 : 나쁜 줄 3 개" "grep -qF '나쁜 줄 3 개' $W/dqjudge.log"
fresh
NF_=0 grp 0 0 G:-1:g_unread=1.0:10; jg
NF_=0 grp 1 1 G:-1:g_unread=1.0:10; jg
chk "못 읽은 묶음 2 개 -> g_unread dq_alarm" "[ \$(nev dq_alarm) -eq 1 ] && grep -qF 'g_unread' \"\$(lastdetail)\""

echo "[13] 새 런 QA : 이미 알림 중인 열쇠도 새 런 머리로 한 번 다시 (재알림 묶음과 겹치지 않게)"
fresh 'dqwatch_qa_groups = 3'
for i in 0 1; do grp $i $i F:0:f_tail=$A; jg; done
chk "준비 : run 8001 알림" "[ \$(nev dq_alarm) -eq 1 ]"
R=8002; printf 'run=%s\nstart=%s\ncfgid=cf1\nmthrsm=4\npids=11,12\ngroup=1\n' $R $START > "$W/runinfo/$R.env"
grp 0 300 F:0:f_tail=$A; jg
chk "새 런 첫 묶음 : '새 런 8002' 머리로 한 통" "[ \$(nev dq_alarm) -eq 2 ] && grep -qF '새 런 8002' \"\$(lastdetail)\" && grep -qF '새 런 QA · 이미 알림 중' \"\$(lastdetail)\""
grp 1 301 F:0:f_tail=$A; jg
chk "같은 런 둘째 묶음 : 다시 안 보냄" "[ \$(nev dq_alarm) -eq 2 ]"
grp 2 662 F:0:f_tail=$A; jg
chk "그 뒤 6 시간 재알림은 QA 시각부터 (6 시간 뒤 한 통)" "[ \$(nev dq_alarm) -eq 3 ]"
R=8001

echo "[15] QA 창에서 선언한 열쇠는 같은 런 QA 창에서 다시 안 싣는다 (참고 1)"
fresh 'dqwatch_qa_groups = 4'
for i in 0 1 2 3; do grp $i $i F:0:f_tail=$A; jg; done
chk "QA 창 4 묶음 내내 ALARM -> dq_alarm 한 통" "[ \$(nev dq_alarm) -eq 1 ] && ! grep -qF '이미 알림 중' \"\$(lastdetail)\""

echo "[16] 변이를 잡는 시험 셋 (검토 참고 9)"
WN=0.32
#  WARN 은 해소 카운터를 끊는다
fresh
for i in 0 1 2; do grp $i $i F:0:f_tail=$A; jg; done
for i in $(seq 3 11); do grp $i $i F:0:f_tail=$OK; done; grp 12 12 F:0:f_tail=$WN
for i in $(seq 13 21); do grp $i $i F:0:f_tail=$OK; done; jg
chk "OK 9 · WARN 1 · OK 9 -> 해소 없음 (WARN 이 카운터를 끊는다)" "[ \$(nev dq_alarm) -eq 1 ] && [ \$(nev dq_resolved) -eq 0 ]"
grp 22 22 F:0:f_tail=$OK; jg
chk "OK 10 째 -> 해소" "[ \$(nev dq_resolved) -eq 1 ]"
#  못 읽은 묶음은 런 QA · 묶음 셈에 넣지 않는다
fresh 'dqwatch_qa_groups = 3'
for i in 0 1 2; do NF_=0 grp $i $i G:-1:g_unread=0.0:10; done
grp 3 3 F:0:f_tail=$A; grp 4 4 F:0:f_tail=$A; jg
chk "못 읽은 묶음 3 뒤 첫 진짜 묶음 2 창 -> 런 QA 로 dq_alarm" "[ \$(nev dq_alarm) -eq 1 ] && grep -qF 'f_tail' \"\$(lastdetail)\""
#  짧은 이상은 24 시간 창 안에서만 센다
fresh
grp 0 0 F:0:f_tail=$A; grp 1 1 F:0:f_tail=$OK
grp 2 1600 F:0:f_tail=$A; grp 3 1601 F:0:f_tail=$OK; jg $((START+1602*60))
chk "짧은 이상 둘이 26 시간 떨어짐 -> dq_intermittent 없음" "[ \$(nev dq_intermittent) -eq 0 ]"
grp 4 1700 F:0:f_tail=$A; grp 5 1701 F:0:f_tail=$OK; jg $((START+1702*60))
chk "24 시간 안 둘째 -> dq_intermittent 한 통" "[ \$(nev dq_intermittent) -eq 1 ]"

echo "[17] 해소에 시간 조건 (마지막 비-OK 창에서 dqwatch_resolve_min 분, 참고 2)"
fresh 'dqwatch_resolve_min = 60'
g=0; add() { local n=$1 v=$2 i; for ((i=0;i<n;i++)); do grp $g $g F:0:f_tail=$v; g=$((g+1)); done; jg $((START+60*g)); }
add 3 $A; add 15 $OK; add 3 $A
chk "ALARM 3 · OK 15 창 · ALARM 3 (1 분 묶음) -> 선언 1 · 해소 0" "[ \$(nev dq_alarm) -eq 1 ] && [ \$(nev dq_resolved) -eq 0 ]"
add 59 $OK
chk "OK 59 분 -> 아직 해소 없음" "[ \$(nev dq_resolved) -eq 0 ]"
add 11 $OK
chk "OK 70 창 -> 해소 1" "[ \$(nev dq_resolved) -eq 1 ]"

echo "[14] 한 회차 실패 (증거 쓰기 실패 · 사건 파일 실패) : 그 회차의 선언 · 해소는 다음 회차에 한 번만 (N1)"
fresh
grp 0 0 F:0:f_tail=$A; jg $((START+60)); grp 1 1 F:0:f_tail=$A; jg $((START+120))
grp 2 2 F:0:f_tail=$A
chmod 555 "$W/evidence" 2>/dev/null || { mkdir -p "$W/evidence"; chmod 555 "$W/evidence"; }
jg $((START+180)); rc=$?
chmod 755 "$W/evidence"
chk "선언 회차에 증거 쓰기 실패 -> rc!=0 · 알림 0" "[ $rc -ne 0 ] && [ \$(nev dq_alarm) -eq 0 ]"
grp 3 3 F:0:f_tail=$A; jg $((START+240))
chk "다음 회차에 dq_alarm 한 통 (6 시간 기다리지 않는다)" "[ \$(nev dq_alarm) -eq 1 ]"
for i in 4 5 6; do grp $i $i F:0:f_tail=$A; jg $((START+60*(i+1))); done
chk "그 뒤 같은 알림 중복 0" "[ \$(nev dq_alarm) -eq 1 ]"
chk "counts.tsv 묶음 2 줄이 하나 (겹치지 않음)" "[ \$(awk -F'\t' '\$2==2' $W/counts.tsv | wc -l) -eq 1 ]"
#  해소 쪽 : 알림 중 -> OK 10 창. 10 째 창 판정 때 증거 쓰기 실패
for i in $(seq 7 15); do grp $i $i F:0:f_tail=$OK; jg $((START+60*(i+1))); done
chk "준비 : OK 9 창 -> 아직 해소 없음" "[ \$(nev dq_resolved) -eq 0 ]"
grp 16 16 F:0:f_tail=$OK
chmod 555 "$W/evidence"; jg $((START+60*17)); rc=$?; chmod 755 "$W/evidence"
chk "해소 회차 실패 -> rc!=0 · 해소 0" "[ $rc -ne 0 ] && [ \$(nev dq_resolved) -eq 0 ]"
grp 17 17 F:0:f_tail=$OK; jg $((START+60*18))
chk "다음 회차에 dq_resolved 한 통" "[ \$(nev dq_resolved) -eq 1 ]"
grp 18 18 F:0:f_tail=$OK; jg $((START+60*19))
chk "그 뒤 해소 중복 0" "[ \$(nev dq_resolved) -eq 1 ]"
#  상태 저장 뒤 사건 파일로 못 넘김 (사건 파일 자리가 폴더) -> outbox 가 다음 회차에
fresh
grp 0 0 F:0:f_tail=$A; jg; grp 1 1 F:0:f_tail=$A; jg
grp 2 2 F:0:f_tail=$A
EVS=$EV; EV=$W/evdir; mkdir -p "$EV"; jg; rc=$?; EV=$EVS
chk "사건 파일 실패 -> rc!=0, 상태에 outbox" "[ $rc -ne 0 ] && grep -q outbox $W/state.json"
grp 3 3 F:0:f_tail=$A; jg
chk "다음 회차에 outbox 의 dq_alarm 한 통" "[ \$(nev dq_alarm) -eq 1 ] && ! grep -q outbox $W/state.json"
grp 4 4 F:0:f_tail=$A; jg
chk "outbox 중복 0" "[ \$(nev dq_alarm) -eq 1 ]"

echo "[18] 기준 = 판정과 같은 창으로 자른 창 값의 중앙값 (표본 가중 결합), sigma = 1.4826 MAD (D2)"
fresh
# 묶음 둘이 한 창 (n 10 + 40 = minn 50) : 창 값 = (0.30x10 + 0.40x40)/50 = 0.38. 묶음 중앙값들의 중앙값이면 0.35 였다
for i in $(seq 0 19); do if [ $((i % 2)) -eq 0 ]; then grp $i $i F:0:f_tail=0.30:10; else grp $i $i F:0:f_tail=0.40:40; fi; done
python3 "$J" bless --work "$W" --params "$P" --metrics "$M" --run $R --from 0 --to 19 --part fadc --reason t > /dev/null 2>&1
rv=$(awk -F'\t' '$1=="F" && $2=="c0" && $3=="f_tail" {print $4}' "$W/ref/persistent.tsv")
chk "bless 기준 0.38 (창 값), 0.35 아님 -- 지금 $rv" "[ \"$rv\" = 0.38 ]"
chk "창 10 개 · sigma 0" "awk -F'\t' '\$3==\"f_tail\" && \$2==\"c0\" {exit !(\$8==\"0\" && \$9==\"10\")}' $W/ref/persistent.tsv"
fresh
vals=(0.30 0.31 0.29 0.32 0.28 0.30 0.33 0.27 0.30 0.31)
for i in $(seq 0 9); do grp $i $i F:0:f_tail=${vals[$i]}:60; done
python3 "$J" bless --work "$W" --params "$P" --metrics "$M" --run $R --from 0 --to 9 --part fadc --reason t > $T/bw.out 2>&1
sg=$(awk -F'\t' '$1=="F" && $2=="c0" && $3=="f_tail" {print $8}' "$W/ref/persistent.tsv")
# 중앙값 0.30, |편차| 0 0.01 0.01 0.02 0.02 0 0.03 0.03 0 0.01 -> MAD 0.01 -> sigma 0.014826
chk "sigma = 1.4826 x MAD = 0.014826 -- 지금 $sg" "[ \"$sg\" = 0.014826 ]"
chk "bless 출력 : 바닥으로 넓어진 열쇠 목록 (f_tail 0.015 -> 0.04448)" "grep -qF '넓어진 열쇠 1 개' $T/bw.out && grep -qF 'F:c0:f_tail' $T/bw.out && grep -qF '0.015 -> 유효 0.04448' $T/bw.out"
chk "bless.log 에 widen 줄" "grep -P '\tF:c0:f_tail\twiden 0.015 -> 0.04448' $W/ref/bless.log | grep -q ."
st=$(python3 "$J" status --work "$W" --params "$P" --metrics "$M" --now $((START + 600)) 2>&1)
chk "status 에 넓어진 승인 열쇠 수" "printf '%s' \"\$st\" | grep -qF '폭을 넓힌 승인 열쇠 1 개'"
python3 "$J" bless --work "$W" --params "$P" --metrics "$M" --run $R --from 0 --to 9 --part fadc --reason t --status provisional > $T/bw2.out 2>&1
chk "잠정으로 찍으면 넓어진 열쇠 0 개" "grep -qF '넓어진 열쇠 0 개' $T/bw2.out"
fresh
for i in 0 1 2 3; do grp $i $i F:0:f_tail=0.30:60; done
python3 "$J" bless --work "$W" --params "$P" --metrics "$M" --run $R --from 0 --to 3 --part fadc --reason t > /dev/null 2>&1
chk "창 4 개 (< 5) -> sigma 없음 (-)" "awk -F'\t' '\$3==\"f_tail\" && \$2==\"c0\" {exit !(\$8==\"-\" && \$9==\"4\")}' $W/ref/persistent.tsv"
python3 "$J" bless --work "$W" --params "$P" --metrics "$M" --run $R --from 0 --to 3 --part fadc --reason t --status confirmed > /dev/null 2>&1
chk "--status confirmed 로 찍으면 상태 열 confirmed" "awk -F'\t' '\$3==\"f_tail\" && \$2==\"c0\" {exit !(\$6==\"confirmed\")}' $W/ref/persistent.tsv"

echo "[19] 정상 흔들림 바닥 : 유효 폭 = max(고유 폭, 3 sigma / 5 sigma) (D3)"
fresh
printf '#part\tid\tmetric\tref\tngroups\tstatus\tsource\tsigma\tnwin\nF\tc0\tf_tail\t0.30\t10\tblessed\tt\t0.01\t20\n' > "$W/ref/persistent.tsv"
# d = 0.045 : 고유 폭으로는 ALARM(0.04), 바닥(알람 0.05 · 경고 0.03)으로는 WARN
for i in 0 1 2 3; do grp $i $i F:0:f_tail=0.345; done; jg $((START + 300))
chk "sigma 0.01 : d 0.045 는 WARN -> 4 창에도 dq_alarm 없음" "[ \$(nev dq_alarm) -eq 0 ]"
chk "judged.tsv 에 유효 경고폭 0.03 · floor" "grep -P '\tF:c0:f_tail\t' $W/judged.tsv | head -1 | grep -qP '\tWARN\t.*\t0.03\tfloor$'"
for i in 4 5 6; do grp $i $i F:0:f_tail=0.36; done; jg $((START + 500))
chk "d 0.06 (> 5 sigma 0.05) 3 창 -> dq_alarm, 본문에 바닥 표시" "[ \$(nev dq_alarm) -eq 1 ] && grep -qF '정상 흔들림 바닥 : 경고폭 0.015 -> 0.03' \"\$(lastdetail)\""
st=$(python3 "$J" status --work "$W" --params "$P" --metrics "$M" --now $((START + 600)) 2>&1)
chk "status 에 유효 경고폭" "printf '%s' \"\$st\" | grep -qF '정상 흔들림 바닥 : 유효 경고폭 0.03'"
fresh 'dqwatch_sigma_warn = 1
dqwatch_sigma_alarm = 1'
printf '#part\tid\tmetric\tref\tngroups\tstatus\tsource\tsigma\tnwin\nF\tc0\tf_tail\t0.30\t10\tblessed\tt\t0.001\t20\n' > "$W/ref/persistent.tsv"
for i in 0 1 2; do grp $i $i F:0:f_tail=0.36; done; jg $((START + 200))
chk "sigma 가 작으면 고유 폭 그대로 (폭은 넓어지기만) -> dq_alarm" "[ \$(nev dq_alarm) -eq 1 ]"
fresh
printf '#part\tid\tmetric\tref\tngroups\tstatus\tsource\tsigma\tnwin\nF\tc0\tf_tail\t0.30\t10\tprovisional\tt\t0.05\t17\n' > "$W/ref/persistent.tsv"
for i in 0 1 2; do grp $i $i F:0:f_tail=0.36; done; jg $((START + 200))
chk "잠정 기준의 sigma 는 바닥으로 안 쓴다 (sigma 0.05 여도 d 0.06 -> dq_alarm, floor 표시 없음)" "[ \$(nev dq_alarm) -eq 1 ] && ! grep -qP '\tfloor\$' $W/judged.tsv"

echo "[20] 지속 이탈 대 간헐 : OK 로 돌아와야 구간이 닫힌다, 구간 안 ALARM 누적 3 이면 선언 (D4)"
fresh
W_=0.32
# PMT 17 (12-27 09:35) 의 창 판정 : W W W A W A A -- 한 번도 OK 로 안 돌아왔다
seq7=($W_ $W_ $W_ $A $W_ $A $A)
for i in $(seq 0 6); do grp $i $i F:0:f_tail=${seq7[$i]}; jg $((START + 60 * (i + 1))); done
chk "W W W A W A A -> dq_alarm 한 통 (누적 3), dq_intermittent 0" "[ \$(nev dq_alarm) -eq 1 ] && [ \$(nev dq_intermittent) -eq 0 ]"
chk "본문 : 경고~알림 경계 · ALARM 3 창 · WARN 4 창 · OK 0" "grep -qF 'ALARM 3 창 · WARN 4 창 · OK 0' \"\$(lastdetail)\""
chk "alerts.tsv 선언 규칙 cum3/4" "tail -1 $W/alerts.tsv | grep -qP '\tcum3/4$'"
chk "시작 = 구간 첫 창 (sub 0)" "grep -qF 'sub 0 시작' \"\$(lastdetail)\""
for i in 7 8 9 10; do grp $i $i F:0:f_tail=${seq7[$((i % 3 + 3))]}; jg $((START + 60 * (i + 1))); done
chk "알림 중 : 더 보내지 않음" "[ \$(nev dq_alarm) -eq 1 ] && [ \$(nev dq_intermittent) -eq 0 ]"
fresh
# 옛 규칙의 '짧은 구간' 오판 : A W W A W (OK 없음) 는 간헐이 아니다
for v in $A $W_ $W_ $A $W_ $W_; do grp $((g2=${g2:--1}+1)) $g2 F:0:f_tail=$v; jg $((START + 60 * (g2 + 1))); done; unset g2
chk "A W W A W W (누적 2, OK 없음) -> 알림 0 · 간헐 0" "[ \$(nev dq_alarm) -eq 0 ] && [ \$(nev dq_intermittent) -eq 0 ]"
fresh
for v in $A $W_ $OK $A $W_ $OK; do grp $((g2=${g2:--1}+1)) $g2 F:0:f_tail=$v; jg $((START + 60 * (g2 + 1))); done; unset g2
chk "A W OK · A W OK (OK 로 닫힌 구간 둘) -> dq_intermittent 한 통" "[ \$(nev dq_intermittent) -eq 1 ] && [ \$(nev dq_alarm) -eq 0 ]"
chk "본문 : ALARM 1 창 · WARN 1 창" "grep -qF '(ALARM 1 창 · WARN 1 창)' \"\$(lastdetail)\""
fresh
for v in $W_ $OK $W_ $OK $W_ $OK; do grp $((g2=${g2:--1}+1)) $g2 F:0:f_tail=$v; jg $((START + 60 * (g2 + 1))); done; unset g2
chk "WARN 만 있는 구간은 간헐로 세지 않는다" "[ \$(nev dq_intermittent) -eq 0 ]"

echo "[21] 옛 상태(413632a 판)에서 넘어올 때 알림 중인 열쇠가 끊기지 않는다"
OLDJ=$T/old_dqjudge.py
if git -C "$REPO" show 413632a:tools/dqwatch/dqjudge.py > "$OLDJ" 2>/dev/null; then
   fresh 'dqwatch_provisional_groups = 6'
   for i in 0 1 2; do grp $i $i F:0:f_tail=$A G:-1:g_rate=300:1000; python3 "$OLDJ" judge --work "$W" --params "$P" --metrics "$M" --run $R --events "$EV" --now $((START + 60 * (i + 1))) > /dev/null 2>&1; done
   chk "옛 판정기 : dq_alarm 한 통 · 잠정 기준 모으는 중 (prov 값 목록)" "[ \$(nev dq_alarm) -eq 1 ] && python3 -c 'import json,sys; st=json.load(open(sys.argv[1])); l=st[\"prov\"][\"cf1\"][\"G:-:g_rate\"]; sys.exit(0 if all(isinstance(x,float) for x in l) else 1)' $W/state.json"
   for i in 3 4 5 6; do grp $i $i F:0:f_tail=$A G:-1:g_rate=300:1000; jg $((START + 60 * (i + 1))); done
   chk "새 판정기 : 알림 중 그대로 (dq_alarm 더 없음)" "[ \$(nev dq_alarm) -eq 1 ] && python3 -c 'import json,sys; st=json.load(open(sys.argv[1])); sys.exit(0 if st[\"keys\"][\"F:c0:f_tail\"][\"active\"]==1 else 1)' $W/state.json"
   chk "옛 prov 값 + 새 항목으로 잠정 기준 (창 수 열)" "awk -F'\t' '\$3==\"g_rate\" {exit !(\$6==\"provisional\" && \$9!=\"\")}' $W/ref/cfg-cf1.tsv"
   grp 7 400 F:0:f_tail=$A; jg $((START + 401 * 60))      # 창 시각은 서브런으로 : sub 400 = 시작 + 6 시간 40 분
   chk "6 시간 재알림은 이어진다" "[ \$(nev dq_alarm) -eq 2 ]"
   for i in $(seq 8 20); do grp $i $((393 + i)) F:0:f_tail=$OK; jg $((START + 60 * (394 + i))); done
   chk "OK 10 창 뒤 dq_resolved 한 통" "[ \$(nev dq_resolved) -eq 1 ]"
else
   bad "413632a 판 dqjudge.py 를 못 꺼냈다"
fi

echo

echo "[22] 런 QA 보고 (dq_runqa) : 개입 뒤 첫 런이면 OK 여도 보낸다, DAQ 로그 줄 (D5 · D6)"
DL=$T/daqlog; mkdir -p "$DL/RAW_log" "$DL/RAW_log.old001" "$DL/flat"
tcblog() {   # tcblog 경로 aligned fail fadcped(4) sadcbase
   local f=$1 al=$2 fa=$3 i
   : > "$f"
   for ((i=0;i<al;i++)); do echo "DRAM($i) is aligned, delay = 5, bitslip = 0" >> "$f"; done
   for ((i=0;i<fa;i++)); do echo "Fail to align DRAM($i)!" >> "$f"; done
   printf '+++++++++++ FADC PEDESTALS ++++++++++++\n  [mid=3]  %s  \n+++++++++++ FADC PEDESTALS ++++++++++++\n' "$4" >> "$f"
   printf '+++++++++++ SADC PEDESTALS ++++++++++++\n  [mid=65]  \n' >> "$f"
   for i in $(seq 1 30); do printf 'ch%02d = %4d  ' $i $(( $5 + i )); [ $((i%8)) -eq 0 ] && echo; done >> "$f"
   printf '\n+++++++++++ SADC PEDESTALS ++++++++++++\n' >> "$f"
}
mkdb() {     # mkdb 경로 "runnum|stime|etime|onlbit" ...
   local db=$1; shift; rm -f "$db"
   sqlite3 "$db" 'create table runcatalog (runnum integer primary key, stime text, etime text, onlbit integer);'
   local r a b c d ce; for r in "$@"; do IFS='|' read -r a b c d <<< "$r"; ce=NULL; [ -n "$c" ] && ce="'$c'"
      sqlite3 "$db" "insert into runcatalog values ($a, '$b', $ce, $d);"; done
}
qafresh() {  # qafresh 런 시작 cfgid : QA 3 묶음, 새 W
   R=$1; fresh 'dqwatch_qa_groups = 3'
   printf 'run=%s\nstart=%s\ncfgid=%s\nmthrsm=4\npids=11,12\ngroup=1\nconfig=/x/%s.config\n' $R $2 $3 $3 > "$W/runinfo/$R.env"
}
rqd() { local d; d=$(grep '^dq_runqa' "$EV" | tail -1 | cut -f4); echo "${d:-/dev/null}"; }
okrun() { local i; for i in 0 1 2; do grp $i $i F:0:f_tail=$OK F:1:f_tail=$OK; done; jg "$((START+4000))"; }
FL=$T/fieldlog.tsv
tcblog "$DL/RAW_log/TCB_009001.log" 8 0 "3919  3942  3936  3911" 440
export DQWATCH_DAQLOG_ROOTS=$DL:$DL/flat DQWATCH_DB=$T/rc.db FIELDLOG_FILE=$FL
mkdb $T/rc.db "9000|2027-01-15 08:00:00|$(date -d @$((START-60)) '+%F %T')|1"
: > "$FL"
qafresh 9001 $START cfA; okrun
chk "개입 없음 · DAQ 로그 OK -> dq_runqa 없음" "[ \$(nev dq_runqa) -eq 0 ]"
chk "runqa.tsv : OK · DAQ 로그 NA:ped (pedestal 기준 없음) · 개입 -" "grep -qP '^9001\t.*\tOK\t-\tNA:ped\t-\$' $W/runqa.tsv"
# 현장 작업 기록 한 줄 (런 시작 30 분 전) -> OK 여도 보낸다
printf '%s\t%s\tfieldlog\tcable\tsykim\t9001\tPMT 33 케이블 재체결\n' $((START-1800)) "$(date -d @$((START-1800)) '+%F %T')" > "$FL"
qafresh 9001 $START cfA; okrun
chk "현장 작업 뒤 첫 런 -> dq_runqa 한 통 (판정 OK)" "[ \$(nev dq_runqa) -eq 1 ]"
chk "본문 : 개입 줄 · 판정 OK · DAQ 로그 줄 · 움직인 지표 표" "d=\$(rqd); grep -qF '[field]' \$d && grep -qF 'PMT 33 케이블 재체결' \$d && grep -qF '판정 : OK' \$d && grep -qF 'is aligned 8 / 8' \$d && grep -qF '가장 많이 움직인 지표' \$d"
chk "runqa.tsv 7 째 칸 = field" "grep -qP '\tfield\$' $W/runqa.tsv"
chk "사건 줄의 머리 : run 9001 런 QA : OK (개입 뒤 첫 런)" "grep -qF 'run 9001 런 QA : OK (개입 뒤 첫 런)' $EV"
: > "$FL"
# DRAM 미정렬 -> 개입 없어도 보낸다, ALARM
tcblog "$DL/RAW_log.old001/TCB_009002.log" 0 8 "3919  3942  3936  3911" 440
mkdb $T/rc.db "9001|x|$(date -d @$((START-60)) '+%F %T')|1"
qafresh 9002 $START cfA; okrun
chk "DRAM 0/8 (RAW_log.old001 에서 찾음) -> dq_runqa · ALARM · BAD:dram" "[ \$(nev dq_runqa) -eq 1 ] && grep -qP '^9002\t.*\tALARM\t-\tBAD:dram\t' $W/runqa.tsv"
chk "본문 : ★ 불합격" "grep -qF '★ 불합격' \$(rqd)"
# 로그 없음 -> 판정 못 함, 알림 없음
qafresh 9003 $START cfA; mkdb $T/rc.db "9002|x|$(date -d @$((START-60)) '+%F %T')|1"; okrun
chk "TCB 로그 없음 -> NA:log, 알림 없음" "[ \$(nev dq_runqa) -eq 0 ] && grep -qP '\tNA:log\t-\$' $W/runqa.tsv"
# 직전 런 비정상 (onlbit 0, etime 없음) · 40 분 공백 · 그 사이 재부팅
tcblog "$DL/flat/TCB_009004.log" 8 0 "3919  3942  3936  3911" 440
mkdb $T/rc.db "9003|$(date -d @$((START-7200)) '+%F %T')||0"
qafresh 9004 $START cfA; okrun
chk "직전 런 비정상 -> dq_runqa [abnormal]" "[ \$(nev dq_runqa) -eq 1 ] && grep -qF '[abnormal]' \$(rqd)"
mkdb $T/rc.db "9003|x|$(date -d @$((START-2400)) '+%F %T')|1"
DQWATCH_BTIME=$((START-1200)) bash -c 'true'
qafresh 9004 $START cfA; DQWATCH_BTIME=$((START-1200)); export DQWATCH_BTIME; okrun; export DQWATCH_BTIME=0
chk "40 분 공백 + 재부팅 -> [gap] 과 [reboot]" "d=\$(rqd); grep -qF '[gap]' \$d && grep -qF '공백 40 분' \$d && grep -qF '[reboot]' \$d"
mkdb $T/rc.db "9003|x|$(date -d @$((START-300)) '+%F %T')|1"
qafresh 9004 $START cfA; okrun
chk "5 분 공백 (문턱 10 분 아래) -> 알림 없음" "[ \$(nev dq_runqa) -eq 0 ]"
# 설정(cfgid)이 바뀐 런 : 같은 W 에서 앞 런 다음
tcblog "$DL/RAW_log/TCB_009010.log" 8 0 "3919  3942  3936  3911" 440
tcblog "$DL/RAW_log/TCB_009011.log" 8 0 "3919  3942  3936  3911" 440
mkdb $T/rc.db "9010|x|$(date -d @$((START-60)) '+%F %T')|1"
qafresh 9010 $START cfA; okrun
R=9011; printf 'run=9011\nstart=%s\ncfgid=cfB\nmthrsm=4\npids=11,12\ngroup=1\nconfig=/x/cfB.config\n' $((START+7200)) > "$W/runinfo/9011.env"
for i in 0 1 2; do grp $i $i F:0:f_tail=0.33 F:1:f_tail=$OK; done
python3 "$J" judge --work "$W" --params "$P" --metrics "$M" --run 9011 --events "$EV" --now $((START+12000)) > "$W/out.txt" 2>&1
chk "cfgid 가 바뀐 첫 런 -> dq_runqa [config] cfA -> cfB" "[ \$(nev dq_runqa) -eq 1 ] && grep -qF 'cfgid cfA -> run 9011 cfgid cfB' \$(rqd)"
chk "표에 '전 런 9010 끝' 값과 이번 런 값이 함께" "d=\$(rqd); grep -qF '전 런 9010 끝' \$d && grep -qE 'F:c0:f_tail +0.3 +0.3 \\(x0\\.0 O\\) +0.33 ' \$d"
# 짧은 런 (1 묶음에 끝남, DRAM 0/8) : 다음 런을 판정할 때 있는 묶음으로 런 QA 를 마감한다 (4499 가 그랬다)
tcblog "$DL/RAW_log/TCB_009030.log" 0 8 "3919  3942  3936  3911" 440
tcblog "$DL/RAW_log/TCB_009031.log" 8 0 "3919  3942  3936  3911" 440
mkdb $T/rc.db "9029|x|$(date -d @$((START-60)) '+%F %T')|1" "9030|x|$(date -d @$((START+300)) '+%F %T')|1"
qafresh 9030 $START cfA; grp 0 0 F:0:f_tail=$OK F:1:f_tail=$OK; jg "$((START+300))"
chk "1 묶음 런 : 아직 런 QA 줄 없음" "! grep -qP '^9030\t' $W/runqa.tsv"
R=9031; printf 'run=9031\nstart=%s\ncfgid=cfA\nmthrsm=4\npids=11,12\ngroup=1\n' $((START+360)) > "$W/runinfo/9031.env"
for i in 0 1 2; do grp $i $i F:0:f_tail=$OK F:1:f_tail=$OK; done; jg "$((START+4000))"
chk "다음 런 판정 때 9030 런 QA 마감 : BAD:dram · short:1" "grep -qP '^9030\t.*\tALARM\t-\tBAD:dram\t.*\tshort:1\$' $W/runqa.tsv"
chk "dq_runqa (9030) 본문 : 1 묶음만에 끝나" "grep '^dq_runqa' $EV | grep -qF 'run 9030 런 QA : ALARM' && grep -qF '1 묶음만에 끝나' \$(grep '^dq_runqa' $EV | grep -F 'run 9030' | tail -1 | cut -f4)"
chk "9030 은 한 번만 마감 (9031 다시 판정해도 줄 1 개)" "jg \"\$((START+4100))\"; [ \$(grep -cP '^9030\t' $W/runqa.tsv) -eq 1 ]"
# pedestal 기준 승인 -> 벗어난 런
tcblog "$DL/RAW_log/TCB_009020.log" 8 0 "3919  3942  3936  3911" 440
tcblog "$DL/RAW_log/TCB_009021.log" 8 0 "3931  3942  3936  3911" 440
qafresh 9020 $START cfA
python3 "$J" bless --work "$W" --params "$P" --metrics "$M" --run 9020 --from 0 --to 0 --part ped --reason t > $T/bp.out 2>&1
chk "bless --part ped : ref/ped.tsv 34 채널" "[ \$(grep -vc '^#' $W/ref/ped.tsv) -eq 34 ] && grep -qP '^ped_f0\t3919\t' $W/ref/ped.tsv && grep -qP '^ped_s30\t470\t' $W/ref/ped.tsv"
R=9021; printf 'run=9021\nstart=%s\ncfgid=cfA\nmthrsm=4\npids=11,12\ngroup=1\n' $START > "$W/runinfo/9021.env"
mkdb $T/rc.db "9020|x|$(date -d @$((START-60)) '+%F %T')|1"
for i in 0 1 2; do grp $i $i F:0:f_tail=$OK F:1:f_tail=$OK; done; jg "$((START+4000))"
chk "FADC ch0 pedestal +12 (허용 8) -> BAD:ped, 본문 F0 +12" "grep -qP '^9021\t.*\tBAD:ped\t' $W/runqa.tsv && grep -qF 'F0 +12' \$(rqd)"
python3 "$J" daqscan --daqlog-roots "$DL:$DL/flat" --from 9000 --to 9029 > $T/scan.tsv
chk "daqscan : 로그가 있는 런만 표로 (9001 9002 9004 9010 9011 9020 9021), 9002 aligned 0 fail 8" "[ \$(grep -vc '^#' $T/scan.tsv) -eq 7 ] && grep -qP '^9002\t[^\t]*\t0\t8\t' $T/scan.tsv && grep -qP '^9021\t[^\t]*\t8\t0\t0\t-\t-\t3931\t' $T/scan.tsv"
export DQWATCH_DB=$T/none.db DQWATCH_DAQLOG_ROOTS=none FIELDLOG_FILE=$T/none.fieldlog

echo "통과 $PASS / 실패 $FAIL"
[ "$FAIL" -eq 0 ]
