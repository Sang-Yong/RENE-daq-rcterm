#!/usr/bin/env bash
# tests/dq-fieldlog-integ.test.sh -- 갈래 사이 연결 시험 (2026-12-27 통합).
#   scripts/fieldlog.sh (갈래 B) 가 실제로 쓴 줄을 dqwatch 판정기 tools/dqwatch/dqjudge.py (갈래 A) 가 읽어
#   다음 런을 '개입 뒤 첫 런' 으로 보는가. 픽스처 줄을 손으로 쓰지 않고 fieldlog.sh 가 쓰게 한다.
#   파일은 전부 임시 폴더 안. 운영 기록(/Data_ssd/LOG/fieldlog) · 운영 DB · DAQ 로그 · 메일 무접촉.
set -u
REPO=$(cd "$(dirname "$0")/.." && pwd)
J=${DQJUDGE:-$REPO/tools/dqwatch/dqjudge.py}
FLS=$REPO/scripts/fieldlog.sh
T=$(mktemp -d "${TMPDIR:-/tmp}/dqfl-test.XXXXXX")
trap 'rm -rf "$T"' EXIT
PASS=0; FAIL=0
ok()  { PASS=$((PASS+1)); echo "  ok   $1"; }
bad() { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
chk() { if eval "$2"; then ok "$1"; else bad "$1"; fi; }
OPS_FL=/Data_ssd/LOG/fieldlog
ops_before=$(ls -la --time-style=full-iso "$OPS_FL" 2>&1 | md5sum)

FL=$T/fl/fieldlog.tsv
#  판정기는 운영 DB · DAQ 로그 · 부팅 시각을 읽지 않게, fieldlog.sh 는 운영 표식에 막히지 않게(명시 파일) 한다
export DQWATCH_DB=$T/none.db DQWATCH_DAQLOG_ROOTS=none DQWATCH_BTIME=0 FIELDLOG_FILE=$FL \
       FIELDLOG_HB=$T/none.hb FIELDLOG_PARAMS=$T/none.params DAQ_OPS_MARK=$T/ops-mark.none

M=$T/metrics.tsv
printf '%s\n' '# metric part mode dir warn alarm minn consec cfgdep combine name hint' \
  "$(printf 'f_tail\tF\tabs\tboth\t0.015\t0.04\t50\t3\t0\tmean\t꼬리 몫\tfshape')" > "$M"
START=1800000000; OK=0.30; NW=0
fresh() {   # fresh 런 : QA 3 묶음짜리 새 작업 폴더
   R=$1; W=$T/w$((++NW)); mkdir -p "$W/fp" "$W/ref" "$W/runinfo"
   P=$W/p.params; printf 'dqwatch_qa_groups = 3\ndqwatch_resolve_min = 0\n' > "$P"
   printf 'run=%s\nstart=%s\ncfgid=cfA\nmthrsm=4\npids=11,12\ngroup=1\nconfig=/x/cfA.config\n' $R $START > "$W/runinfo/$R.env"
   printf '#part\tid\tmetric\tref\tngroups\tstatus\tsource\nF\tc0\tf_tail\t0.30\t10\tblessed\tt\nF\tc1\tf_tail\t0.30\t10\tblessed\tt\n' > "$W/ref/persistent.tsv"
   EV=$W/events.tsv; : > "$EV"
}
okrun() {   # 정상 묶음 셋 + 판정
   local i
   for i in 0 1 2; do
      printf 'B\t%s\t%s\t%s\t%s\t1\t1000\t60\n' $R $i $i $i >> "$W/fp/$R.tsv"
      printf 'F\t%s\t%s\tc0\tf_tail\t%s\t100\nF\t%s\t%s\tc1\tf_tail\t%s\t100\n' $R $i $OK $R $i $OK >> "$W/fp/$R.tsv"
   done
   python3 "$J" judge --work "$W" --params "$P" --metrics "$M" --run $R --events "$EV" --now $((START+4000)) > "$W/out.txt" 2>&1
}
nev() { grep -c "^$1	" "$EV" 2>/dev/null; }
rqd() { local d; d=$(grep '^dq_runqa' "$EV" | tail -1 | cut -f4); echo "${d:-/dev/null}"; }
whenstr() { date -d "@$1" '+%F %T'; }

echo "[1] 기록 없음 -> 개입 아님 (대조)"
fresh 9101; okrun
chk "dq_runqa 없음" '[ "$(nev dq_runqa)" -eq 0 ]'

echo "[2] fieldlog.sh add (사람 손, 런 시작 30 분 전, 런 번호 지정) -> 다음 런이 '개입 뒤 첫 런'"
bash "$FLS" add --kind cable --what "PMT 33 신호 케이블 재체결" --who tester --run 9102 --when "$(whenstr $((START-1800)))" --quiet
rc=$?
chk "fieldlog.sh rc 0 · 기록 파일 생김 (7 열)" '[ "$rc" = 0 ] && [ "$(grep -v "^#" "$FL" | awk -F"\t" "{print NF}" | sort -u)" = 7 ]'
fresh 9102; okrun
chk "dq_runqa 한 통 (판정 OK 여도)" '[ "$(nev dq_runqa)" -eq 1 ]'
chk "본문에 [field] · 내용 · manual/cable" 'd=$(rqd); grep -qF "[field]" "$d" && grep -qF "PMT 33 신호 케이블 재체결" "$d" && grep -qF "manual/cable" "$d"'
chk "runqa.tsv 7 째 칸 = field" 'grep -qP "^9102\t.*\tfield\$" "$W/runqa.tsv"'

echo "[3] 자동 줄(--auto, 런 번호 모름 '-')도 시간 창 안이면 개입"
: > "$FL"; rm -f "$FL"
bash "$FLS" add --kind power --auto --what "pdu-power.sh cycle (시험)" --run - --when "$(whenstr $((START-600)))" --quiet
fresh 9103; okrun
chk "dq_runqa 한 통 · auto/power" '[ "$(nev dq_runqa)" -eq 1 ] && grep -qF "auto/power" "$(rqd)"'

echo "[4] 시간 창 밖(7 시간 전) · 다른 런 번호 -> 개입 아님"
rm -f "$FL"
bash "$FLS" add --kind hv --what "옛 HV 작업" --run 9000 --when "$(whenstr $((START-7*3600)))" --quiet
fresh 9104; okrun
chk "dq_runqa 없음" '[ "$(nev dq_runqa)" -eq 0 ]'

echo "[5] 운영 기록 자리를 건드리지 않음"
chk "/Data_ssd/LOG/fieldlog 그대로" '[ "$(ls -la --time-style=full-iso "$OPS_FL" 2>&1 | md5sum)" = "$ops_before" ]'

echo "통과 $PASS / 실패 $FAIL"
[ "$FAIL" -eq 0 ]
