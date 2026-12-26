#!/usr/bin/env bash
# monitor-publish.test.sh -- publish_google.py 의 --dry-run 경로만 시험한다
# (task-8-brief.md Step 2). 실 시트/드라이브 API 호출은 Task 10 통합에서
# 사용자 승인 후에 한다. 여기서 보는 것 일곱 가지:
#   ① --dry-run 이 네트워크를 전혀 건드리지 않고 rc=0 로 끝나는가
#      -- "이 환경에 네트워크가 없어서 우연히 통과"가 아니라, socket 의
#      연결·이름풀이 원시함수를 그 자리에서 예외로 바꿔친 채 실제로 돌려
#      "어떤 네트워크 호출을 하나라도 시도하면 그 자리에서 잡힌다"로 확인한다
#   ② 표에 실릴 런 목록이 start_run 필터 + join 규칙과 맞는가
#   ③ (dry) drive update 줄 수 == map_file 의 항목 수
#   ④ params 에 sheet_id 가 비면 --dry-run 이라도 명확한 [FATAL] 로 죽는가
#      (그 검사는 build_rows 보다 먼저라 dry-run 여부와 무관하다)
#   ⑤ --dry-run --init 도 ①과 같은 소켓 차단 하네스로 네트워크를 전혀
#      건드리지 않고 rc=0 로 끝나며, webroot 의 픽스처 png 들을 이름+크기로
#      찍는가 (컨트롤러 판정 R6 -- dry-run 은 --init 과 같이 있어도
#      find_creds/urllib/gspread 를 절대 건드리면 안 된다)
#   ⑥ Start 열이 UTC 가 아니라 로컬 시간인가 (리뷰 발견 1 -- TZ=Asia/Seoul
#      로 고정해 알려진 정답과 정확히 대조한다. 한국은 DST 가 없어 연중
#      +9시간 고정이다)
#   ⑦ fast-n 과 Li/He 가 서로 다른 조건으로 "독립" gate 되는가 (리뷰
#      발견 2 -- lihe_stat=ok 인데 n_fn_side_scaled<0 인 픽스처로, Li/He
#      는 값이 나오고 fast-n 은 em dash 로 남는지 본다. 옛 결합 gate 였으면
#      lihe_stat=ok 하나로 fast-n 도 같이 새 나왔을 것이다)
#   ⑧ type 이 정확히 2번째 자리(Run 다음)에 실리는가 -- runclass.tsv 에
#      있는 두 런(physics/calibration)과 없는 런('-') 을 함께 본다
#      (컨트롤러 판정 R9 -- 소비 쪽만 본다. 분류 규칙 자체는
#      tests/monitor-runclass.test.sh 의 몫이다)
#   ⑨ HEADER 상수에 "Type" 이 인덱스 1(Run 다음)에 있고 전체 20열인가
#   ⑪ 드라이브 교체가 일부/전부 실패해도 rc=0 이고, 실패 20줄이 아니라
#      '[WARN] drive N/M 교체 실패 (사유)' 한 줄로 사유별로 모여 나오는가
#      (2026-10-10 -- 그림 이름이 NN_*.png 로 바뀐 뒤 map_file 의 옛 20줄이
#      전부 '로컬 png 없음' 이 되어 매시 exit 1 이 났고, websummary.sh 가
#      그것을 막는 실패로 보아 last_run 이 4345 에 묶여 런 28 개가 발행
#      대기였다. 시트는 그 내내 정상으로 쓰이고 있었다)
#   ⑫ 시트 쓰기 실패(되대조 불일치)는 그대로 치명적이다 -- rc≠0, 드라이브로 안 간다
#   ⑬ sheet_backup_dir 도 map_file 과 같이 상대 경로면 저장소 루트 기준으로 풀린다
# 실데이터·실API·실디스크(/scratch, /Data_ssd)는 전혀 건드리지 않는다.
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
SUT="$DIR/tools/monitor/publish_google.py"

command -v python3 >/dev/null 2>&1 || { echo "SKIP: python3 없음"; exit 0; }
[ -r "$SUT" ] || { echo "FAIL: $SUT 없음"; exit 1; }

T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export WATCHDOG_DIR="$T/watchdog"   # ★ 감시의 감시 성공 표식을 운영 자리(/Data_ssd/LOG/watchdog)에 남기지 않는다 (2026-12-27)
export DAQ_OPS_MARK="$T/ops-mark.none"   # ★ 운영 표식(/Data/LOG/ops-repo.path)에 따라 결과가 갈리지 않게 : 없는 파일 = 예전 동작 (2026-12-27)
mkdir -p "$T/tsv" "$T/web" "$T/fake-home"

# ---------------------------------------------------------------- 픽스처 ----
#  run_summary.tsv (schema 2, 13열). 열 순서는 BuildRunSummary.C::WriteTsv
#  실측 그대로(task-7 픽스처와 같은 관례) : run n_subrun n_bad epoch_start
#  epoch_end wall_s span_s live_s dead_s n_type1 n_type2 n_type3 source.
#  4279 는 start_run(아래 params 의 4280) 미만이라 걸러져야 한다.
cat > "$T/tsv/run_summary.tsv" <<'EOF'
# schema 2
#run	n_subrun	n_bad	epoch_start	epoch_end	wall_s	span_s	live_s	dead_s	n_type1	n_type2	n_type3	source
4279	10	0	1725000000	1725003600	3600.000	3600.000	3550.000	50.000	1000	200	50	prd
4280	1440	0	1725100000	1725186400	86400.000	86400.000	82800.000	3600.000	900000	15000	450000	prd
4281	1440	1	1725200000	1725286400	86400.000	86400.000	86000.000	400.000	950000	16000	470000	prd
4282	100	0	1725300000	1725303600	3600.000	3600.000	3550.000	50.000	100000	2000	50000	prd
EOF

#  pair_summary.tsv (schema 2, 18열, metrics_source=legacy 조인용). 4282 는
#  일부러 짝이 되는 행이 없다 -- IBD/acci/R_LL/선원 이 '-' 로 내려가는
#  경로를 시험한다(monitor-html.test.sh 의 4308 과 같은 관례). 4279 는
#  애초에 필터로 빠지므로 행을 두지 않는다.
cat > "$T/tsv/pair_summary.tsv" <<'EOF'
# schema 2
#run	tag	src	live_s	n_paired	n_paired_acci	n_ibd	n_ibd_acci	dt_min	dt_max	dt_acci	s2_lo	s2_hi	iso_pre	iso_post	n_single	r_ll	n_subrun
4280	_nGd	none	82800.000	500	50	82	8	0.0	100.0	400.0	5.0	12.0	0.0	400.0	123456	12.3400	1440
4280	_nH	none	82800.000	900	90	620	60	0.0	800.0	3200.0	1.5	5.5	0.0	3200.0	654321	45.6700	1440
4281	_nGd	AmBe	86000.000	520	45	90	7	0.0	100.0	400.0	5.0	12.0	0.0	400.0	130000	13.1000	1440
4281	_nH	AmBe	86000.000	950	88	640	55	0.0	800.0	3200.0	1.5	5.5	0.0	3200.0	660000	46.2000	1440
EOF

#  runclass.tsv (컨트롤러 판정 R9) -- 4280=physics, 4281=calibration.
#  4282 는 일부러 안 넣는다 -- '파일에 이 런이 없다' -> '-' 경로를 그
#  이미 있는 짝없는 런(위 ④의 4282, IBD 도 '-' 로 내려가는 그 런)으로
#  같이 시험한다.
cat > "$T/tsv/runclass.tsv" <<'EOF'
# schema 1
#run	type
4280	physics
4281	calibration
EOF

#  드라이브 매핑 -- 가짜 fileId 3개. dry-run 은 실제로 파일을 열어보지
#  않으므로 이름·fileId 값 자체는 아무 뜻이 없어도 된다.
cat > "$T/websummary.map" <<'EOF'
rate_trend_candidates	FAKE_ID_1
rate_trend_rll	FAKE_ID_2
rate_trend_cumulative	FAKE_ID_3
EOF

#  webroot 에는 map 보다 하나 더 많은 png 를 둔다 -- 3개는 map 과 이름이
#  같고 하나('orphan')는 map 에 없다. '그림 M/K' 표시가 map 개수(M)와
#  디스크 개수(K)를 실제로 따로 세는지까지 함께 본다. dry-run 은 내용을
#  읽지 않으므로 빈 파일로 충분하다.
for n in rate_trend_candidates rate_trend_rll rate_trend_cumulative orphan; do
   : > "$T/web/$n.png"
done

#  params -- sheet_id/drive_folder_id 는 dry-run 이 네트워크에 쓰지 않는
#  가짜 값으로 둔다. read_params 가 채우기만 하면 된다.
cat > "$T/websummary.params" <<EOF
sheet_id      = FAKE_SHEET_ID_FOR_TEST
sheet_gid     = 0
drive_folder_id = FAKE_FOLDER_ID
map_file      = $T/websummary.map
metrics_source = legacy
refresh_s     = 600
webroot       = $T/web
tsv_dir       = $T/tsv
publish       = 1
start_run     = 4280
EOF

#  ④용 변형 -- sheet_id 만 비운다.
sed 's/^sheet_id.*/sheet_id      =/' "$T/websummary.params" > "$T/websummary-nosheet.params"

#  ⑦용 dst 픽스처 -- fast-n 과 Li/He 를 독립 조건으로 gate 하는지 본다
#  (리뷰 발견 2). run 4290 하나만 : lihe_stat=ok(Li/He 는 나와야 한다)
#  인데 n_fn_side_scaled=-1(fast-n 은 숨어야 한다) 인 조합을 일부러
#  만든다. metrics_summary.tsv 32열은 BuildMetrics.C::WriteTsv 실측
#  그대로(task-7 픽스처와 같은 관례).
mkdir -p "$T/tsv_dst"
cat > "$T/tsv_dst/run_summary.tsv" <<'EOF'
#run	n_subrun	n_bad	epoch_start	epoch_end	wall_s	span_s	live_s	dead_s	n_type1	n_type2	n_type3	source
4290	1440	0	1725300000	1725386400	86400.000	86400.000	86000.000	400.000	950000	16000	470000	prd
EOF
cat > "$T/tsv_dst/metrics_summary.tsv" <<'EOF'
#run	tag	src	live_s	n_paired	n_paired_acci	n_ibd	n_ibd_acci	n_single	r_ll	n_subrun	n_mu	n_mu_shower	n_lihe	e_lihe	lihe_stat	n_fn_side	n_fn_side_scaled	n_fn_mutag	dt_min	dt_max	dt_acci	s2_lo	s2_hi	iso_pre	iso_post	mu_shower_npe	fn_e_lo	fn_e_hi	fn_tag_s	lihe_fit_lo	lihe_fit_hi
4290	_nGd	none	86000.000	520	45	90	7	130000	13.1000	1440	52000	95	800.500	40.200	ok	210	-1.000	33	0.0	100.0	400.0	5.0	12.0	0.0	400.0	5000	12.0	20.0	2.0	0.0	5.0
EOF
cat > "$T/websummary-dst.params" <<EOF
sheet_id      = FAKE_SHEET_ID_FOR_TEST
tsv_dir       = $T/tsv_dst
webroot       = $T/web
metrics_source = dst
start_run     = 0
EOF

# ----------------------------------------------------------- 네트워크 차단 ----
#  socket 의 연결·이름풀이 원시함수를 그 자리에서 예외로 바꿔치기한 채로
#  publish_google.py 를 실제 __main__ 으로 돌린다. 정적으로 코드만 읽고
#  "안전할 것 같다"고 판단하는 대신, 실행해서 확인한다 -- 네트워크를
#  하나라도 건드리면 RuntimeError 가 그 자리에서 나 rc!=0 이 되고 그
#  메시지가 stderr 에 고스란히 남는다.
cat > "$T/offline_run.py" <<'PYEOF'
import sys, socket, runpy
script = sys.argv[1]
sys.argv = [script] + sys.argv[2:]

def _blocked(*a, **k):
    raise RuntimeError("NETWORK ACCESS ATTEMPTED IN DRY-RUN")

socket.socket.connect = _blocked
socket.socket.connect_ex = _blocked
socket.create_connection = _blocked
socket.getaddrinfo = _blocked

try:
    runpy.run_path(script, run_name="__main__")
except SystemExit as e:
    code = e.code
    if code is None:
        sys.exit(0)
    if isinstance(code, int):
        sys.exit(code)
    print(code, file=sys.stderr)   # 실제 인터프리터가 sys.exit("문자열") 을 다루는 방식과 같다
    sys.exit(1)
PYEOF

run_offline() {   # $1=params파일  나머지=publish_google.py 에 넘길 인자
   local params="$1"; shift
   env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH="$PATH" HOME="$T/fake-home" \
      python3 "$T/offline_run.py" "$SUT" --params "$params" "$@"
}

OUT1=$(run_offline "$T/websummary.params" --dry-run 2>"$T/err1.txt")
RC1=$?

R=""

# ① rc=0, 네트워크 시도 흔적이 stderr 에 전혀 없다
if [ "$RC1" -eq 0 ] && ! grep -q "NETWORK ACCESS ATTEMPTED" "$T/err1.txt"; then
   R="$R
CHK offline_dry_run=1"
else
   R="$R
CHK offline_dry_run=0"
   echo "진단(①) : rc=$RC1"
fi

# ② 표에 실릴 런 목록 -- build_rows 는 run 오름차순으로 반환하고 dry-run
#    은 그 마지막 3개만 찍는다(rows[-3:]). start_run=4280 필터로 4279 가
#    빠지면 남는 게 정확히 3개(4280,4281,4282) 라 전부 찍혀야 한다.
RUNS_SEEN=$(printf '%s\n' "$OUT1" \
   | sed -n 's/^  (dry) sheet row: \[\([0-9]*\).*/\1/p' | tr '\n' ' ' | sed 's/ *$//')
if [ "$RUNS_SEEN" = "4280 4281 4282" ] && \
   printf '%s\n' "$OUT1" | grep -qxF '[INFO] 표 행 : 3 (출처 legacy)'; then
   R="$R
CHK row_listing=1"
else
   R="$R
CHK row_listing=0"
   echo "진단(②) : runs_seen='$RUNS_SEEN' (기대 '4280 4281 4282')"
fi

# ③ (dry) drive update 줄 수 == map_file 의 항목 수(3), 그리고 요약 줄의
#    분자(map 항목 수)/분모(웹루트 png 개수=4) 도 서로 다르게(3 vs 4) 맞아야
#    한다 -- 두 셈이 실제로 다른 것을 센다는 것을 함께 확인한다.
NDRIVE=$(printf '%s\n' "$OUT1" | grep -c '^  (dry) drive update ')
MAPLINES=$(wc -l < "$T/websummary.map")
if [ "$NDRIVE" -eq "$MAPLINES" ] && [ "$NDRIVE" -eq 3 ] && \
   printf '%s\n' "$OUT1" | grep -qxF '[DRY] 시트 3 행 후보, 그림 3/4 개 교체 예정'; then
   R="$R
CHK drive_update_count=1"
else
   R="$R
CHK drive_update_count=0"
   echo "진단(③) : ndrive=$NDRIVE maplines=$MAPLINES"
fi

# ④ sheet_id 가 비면 --dry-run 이라도 [FATAL] 로 죽는다 (그 검사가
#    build_rows/dry-run 분기보다 앞이라 dry-run 여부와 무관하게 걸린다).
OUT4=$(run_offline "$T/websummary-nosheet.params" --dry-run 2>"$T/err4.txt")
RC4=$?
if [ "$RC4" -ne 0 ] && grep -q '\[FATAL\].*sheet_id' "$T/err4.txt"; then
   R="$R
CHK missing_sheet_id_fatal=1"
else
   R="$R
CHK missing_sheet_id_fatal=0"
   echo "진단(④) : rc=$RC4"
fi

# ⑤ --dry-run --init -- find_creds/urllib/gspread 를 전혀 건드리지 않고
#    (①과 같은 소켓 차단 하네스로 돈다) webroot 의 픽스처 png 4개를
#    이름+크기로 나열하고, 갈 폴더·쓰일 map_file 을 찍고 rc=0 로 끝난다.
#    map_file 은 이미 존재하는 픽스처(위 ③에서도 쓴 파일)인데, dry-run
#    이므로 내용이 바뀌면 안 된다 -- 실행 전후 내용을 대조해 그것도 본다.
MAP_BEFORE=$(cat "$T/websummary.map")
OUT5=$(run_offline "$T/websummary.params" --dry-run --init 2>"$T/err5.txt")
RC5=$?
MAP_AFTER=$(cat "$T/websummary.map")
NCREATE=$(printf '%s\n' "$OUT5" | grep -c '^  (dry) drive create ')
ALL4=1
for n in rate_trend_candidates rate_trend_rll rate_trend_cumulative orphan; do
   printf '%s\n' "$OUT5" | grep -qF "drive create ${n}.png (" || ALL4=0
done
if [ "$RC5" -eq 0 ] && ! grep -q "NETWORK ACCESS ATTEMPTED" "$T/err5.txt" && \
   [ "$NCREATE" -eq 4 ] && [ "$ALL4" -eq 1 ] && \
   [ "$MAP_BEFORE" = "$MAP_AFTER" ] && \
   printf '%s\n' "$OUT5" | grep -qF "폴더 FAKE_FOLDER_ID" && \
   printf '%s\n' "$OUT5" | grep -qF "$T/websummary.map 에 4줄을 쓸 예정"; then
   R="$R
CHK dry_run_init=1"
else
   R="$R
CHK dry_run_init=0"
   echo "진단(⑤) : rc=$RC5 ncreate=$NCREATE all4=$ALL4 map_changed=$([ "$MAP_BEFORE" = "$MAP_AFTER" ] && echo no || echo YES)"
fi

# ⑥ Start 열이 로컬 시간인가(리뷰 발견 1) -- TZ 를 Asia/Seoul 로 고정해
#    돌리고, run 4280(epoch_start=1725100000) 의 Start 가 그 시간대의
#    알려진 정답('2024-08-31 19:26', 한국은 DST 없이 연중 UTC+9) 과
#    정확히 같은지 본다. UTC 로 찍혔다면 대신 '2024-08-31 10:26' 이
#    나왔을 것이다(9시간 차이) -- 그 값이 없는 것까지 함께 확인한다.
#    run_offline() 을 안 쓰고 TZ 를 직접 준다 -- 셸 함수 앞에 붙인
#    임시 대입이 실제로 전달되는지에 기대지 않기 위해서다.
OUT6=$(env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH="$PATH" HOME="$T/fake-home" TZ=Asia/Seoul \
   python3 "$T/offline_run.py" "$SUT" --params "$T/websummary.params" --dry-run 2>"$T/err6.txt")
RC6=$?
if [ "$RC6" -eq 0 ] && ! grep -q "NETWORK ACCESS ATTEMPTED" "$T/err6.txt" && \
   printf '%s\n' "$OUT6" | grep -qF "(dry) sheet row: [4280, 'physics', '2024-08-31 19:26'," && \
   ! printf '%s\n' "$OUT6" | grep -qF "2024-08-31 10:26"; then
   R="$R
CHK local_time_start=1"
else
   R="$R
CHK local_time_start=0"
   echo "진단(⑥) : rc=$RC6"
fi

# ⑦ fast-n 과 Li/He 가 독립 조건으로 gate 되는가(리뷰 발견 2) -- 위 dst
#    픽스처(run 4290, lihe_stat=ok · n_fn_side_scaled=-1) 에서 Li/He 는
#    '800.5(예비)' 로 나오고 fast-n 은 em dash('—') 로 남아야 한다.
#    옛 결합 gate 로 되돌려 실측 확인함 : 그때는 fast-n 도 '-1.0(예비)'
#    로 잘못 새 나왔다(수동 회귀 시험, 커밋 대상 아님).
OUT7=$(run_offline "$T/websummary-dst.params" --dry-run 2>"$T/err7.txt")
RC7=$?
if [ "$RC7" -eq 0 ] && ! grep -q "NETWORK ACCESS ATTEMPTED" "$T/err7.txt" && \
   printf '%s\n' "$OUT7" | grep -qF "'—', '800.5(예비)', 'none']"; then
   R="$R
CHK independent_gates=1"
else
   R="$R
CHK independent_gates=0"
   echo "진단(⑦) : rc=$RC7"
fi

# ⑧ type 이 정확히 2번째 자리에 실린다 -- OUT1(정상 params, 위 ①/②)을
#    재사용한다. runclass.tsv 에 있는 두 런(4280 physics, 4281 calibration)
#    과 없는 런(4282 -> '-') 을 함께 본다.
if printf '%s\n' "$OUT1" | grep -qF "(dry) sheet row: [4280, 'physics', " && \
   printf '%s\n' "$OUT1" | grep -qF "(dry) sheet row: [4281, 'calibration', " && \
   printf '%s\n' "$OUT1" | grep -qF "(dry) sheet row: [4282, '-', "; then
   R="$R
CHK type_position=1"
else
   R="$R
CHK type_position=0"
   echo "진단(⑧) : $(printf '%s\n' "$OUT1" | grep '(dry) sheet row:')"
fi

# ⑨ HEADER 상수 -- "Type" 이 인덱스 1(Run 다음)이고 전체 20열. main() 을
#    부르지 않으므로(모듈 import 뿐) 네트워크 차단 하네스가 필요 없다.
OUT9=$(env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH="$PATH" HOME="$T/fake-home" python3 -c "
import sys; sys.path.insert(0, '$DIR/tools/monitor')
import publish_google as m
print(m.HEADER[1])
print(len(m.HEADER))
" 2>"$T/err9.txt")
RC9=$?
HDR1=$(printf '%s\n' "$OUT9" | sed -n 1p)
HDRLEN=$(printf '%s\n' "$OUT9" | sed -n 2p)
#  ⑨b 행 길이도 HEADER 와 같아야 한다 -- 헤더만 늘리고 행을 안 늘리면 되대조가 [FATAL] 로 죽는다
ROWLEN=$(cd "$DIR" && python3 - "$T/websummary.params" <<'PY'
import sys, importlib.util
spec = importlib.util.spec_from_file_location("pg", "tools/monitor/publish_google.py"); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
p = m.read_params(sys.argv[1]); rows = m.build_rows(p)
print(len(rows[-1]) if rows else 0)
PY
)
[ "$ROWLEN" = "$HDRLEN" ] || { echo "[9b] 진단 : 행 길이 $ROWLEN != HEADER $HDRLEN"; HDRLEN=mismatch; }
if [ "$RC9" -eq 0 ] && [ "$HDR1" = "Type" ] && [ "$HDRLEN" = "20" ]; then
   R="$R
CHK header_has_type=1"
else
   R="$R
CHK header_has_type=0"
   echo "진단(⑨) : rc=$RC9 header[1]=$HDR1 len=$HDRLEN"
fi

# ⑩ map_file 상대 경로는 params 파일 기준 저장소 루트로 풀린다 (cron 은 홈에서 부른다)
mkdir -p "$T/repo/config"; printf 'map_file = config/websummary.map\ntsv_dir = x\nwebroot = y\n' > "$T/repo/config/p.params"
RES=$(cd / && python3 - "$T/repo/config/p.params" <<'PY'
import sys, importlib.util
spec = importlib.util.spec_from_file_location("pg", "/home/frontend/DAQ/work-web/tools/monitor/publish_google.py".replace("/home/frontend/DAQ/work-web", sys.argv[2] if len(sys.argv)>2 else "/home/frontend/DAQ/work-web")); m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(m.read_params(sys.argv[1])["map_file"])
PY
)
if [ "$RES" = "$T/repo/config/websummary.map" ]; then R="$R
CHK map_relative=1"; else R="$R
CHK map_relative=0"; echo "[10] 진단 : map_file=$RES"; fi

# ⑪⑫ 드라이브 교체 실패는 경고(rc=0 + 한 줄 요약), 시트 쓰기 실패는 치명적 ----
#    main() 의 드라이브 루프와 종료코드 판정을 *실제 코드로* 돌린다. 거기까지
#    들어가려면 자격증명·gspread·네트워크가 필요하므로 그 셋을 sys.modules 에
#    가짜로 꽂고 drive_update 만 갈아끼운다. 구글·네트워크·/Data_ssd 무접촉
#    (sheet_backup_dir 로 백업 자리를 샌드박스로 돌린다).
cat > "$T/drive_harness.py" <<'PYEOF'
import sys, os, types, importlib.util
SUT, PARAMS, MODE = sys.argv[1], sys.argv[2], sys.argv[3]

def _mod(name):
    m = types.ModuleType(name); m.__path__ = []; sys.modules[name] = m; return m

class _Creds:
    token = "FAKE_TOKEN"
    @staticmethod
    def from_service_account_file(path, scopes=None): return _Creds()
    def refresh(self, req): pass

g       = _mod("google")
oauth2  = _mod("google.oauth2")
sa      = _mod("google.oauth2.service_account"); sa.Credentials = _Creds
gauth   = _mod("google.auth")
gtrans  = _mod("google.auth.transport")
greq    = _mod("google.auth.transport.requests")
class _Req:
    def __init__(self, *a, **k): pass
greq.Request = _Req
g.oauth2, oauth2.service_account = oauth2, sa
g.auth, gauth.transport, gtrans.requests = gauth, gtrans, greq

#  시트에는 헤더 + run 4280 이 이미 있다 -> 새 행은 4281,4282 둘
GRID = [["Run"] + ["x"] * 19, ["4280"] + ["x"] * 19]
class _WS:
    def __init__(self): self.grid = [r[:] for r in GRID]
    def get_all_values(self): return [r[:] for r in self.grid]
    def append_row(self, row, value_input_option=None):
        self.grid.append([str(c) for c in row])
    def append_rows(self, rows, value_input_option=None):
        for r in rows:
            r = [str(c) for c in r]
            if MODE == "sheetbad":      # 되대조가 어긋나게 한 칸을 일부러 바꿔 쓴다
                r = r[:1] + ["TAMPERED"] + r[2:]
            self.grid.append(r)
    row_count = 1000
    def add_rows(self, n): self.row_count += n
    def update(self, values=None, range_name="A1", value_input_option=None):
        #  2026-11-09 원장 flush 는 범위 쓰기('A3:T4')로 붙인다 -- 실물 gspread 의 Worksheet.update 와 같은 인자
        import re
        r0 = int(re.match(r"[A-Z]+(\d+)", range_name).group(1)) - 1
        for k, r in enumerate(values or []):
            r = [str(c) for c in r]
            if MODE == "sheetbad":
                r = r[:1] + ["TAMPERED"] + r[2:]
            while len(self.grid) <= r0 + k: self.grid.append([""] * 20)
            self.grid[r0 + k] = r
class _SH:
    def __init__(self): self.ws = _WS()
    def get_worksheet_by_id(self, gid): return self.ws
gs = _mod("gspread"); gs.authorize = lambda cr: type("C", (), {"open_by_key": lambda s, k: _SH()})()

spec = importlib.util.spec_from_file_location("pg", SUT)
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
m.find_creds = lambda: PARAMS        # 있기만 하면 된다 -- 가짜 Credentials 는 읽지 않는다
GRID[0] = list(m.HEADER)             # 2026-11-09 : 원장이 시트 헤더를 대조한다 -- 실물 탭처럼 진짜 헤더

def fake_drive_update(token, fid, path, dry):
    n = os.path.basename(path)
    if n.startswith("02_"): return False                  # 드라이브가 200 이 아닌 응답
    if n.startswith("03_"): raise RuntimeError("boom")     # 개별 파일 예외
    return True
m.drive_update = fake_drive_update

sys.argv = [SUT, "--params", PARAMS]
try:
    m.main()
except SystemExit as e:
    code = e.code
    if code is None: sys.exit(0)
    if isinstance(code, int): sys.exit(code)
    print(code, file=sys.stderr); sys.exit(1)
PYEOF

mkdir -p "$T/web2" "$T/bak"
for n in 01_rate_candidates_nGd 02_rate_candidates_nH 03_rate_raw_nGd; do : > "$T/web2/$n.png"; done
#  map 넷 중 셋만 로컬에 있다. rate_trend_rll 은 '로컬 png 없음' 갈래다
printf '%s\n' \
   '01_rate_candidates_nGd	FAKE_1' \
   '02_rate_candidates_nH	FAKE_2' \
   '03_rate_raw_nGd	FAKE_3' \
   'rate_trend_rll	FAKE_4' > "$T/drive.map"
sed -e "s|^map_file.*|map_file = $T/drive.map|" -e "s|^webroot.*|webroot = $T/web2|" \
    "$T/websummary.params" > "$T/drive.params"
printf 'sheet_backup_dir = %s\n' "$T/bak" >> "$T/drive.params"

run_harness() {   # $1=params $2=mode   (★ 원장은 매번 새 샌드박스 -- 운영 /Data_ssd/LOG/sheetledger 무접촉)
   rm -rf "$T/hledger"
   env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH="$PATH" HOME="$T/fake-home" TZ=Asia/Seoul RENE_SHEET_LEDGER_DIR="$T/hledger" RENE_SHEET_BACKUP_DIR="$T/bak" DRILL_FLAG="$T/none" \
      python3 "$T/drive_harness.py" "$SUT" "$1" "$2"
}

OUT11=$(run_harness "$T/drive.params" drive 2>"$T/err11.txt"); RC11=$?
NW11=$(printf '%s\n' "$OUT11" | grep -c '^\[WARN\] drive ')
#  ⑪b 실제로 막혀 있던 그 상황 : map 은 옛 이름 20 줄, webroot 에는 하나도 없다
#  (config/websummary.map 의 실제 이름을 그대로 복사했다 -- gitignore 대상이라
#   저장소에는 없고, 2026-10-10 운영 파일에서 가져왔다)
: > "$T/empty.map"
for n in bg_trend_accidental bg_trend_fastn bg_trend_lihe bg_trend_multrej bg_trend_psd \
         bg_trend_psd_nlike rate_trend_accidental rate_trend_candidates rate_trend_cumulative \
         rate_trend_efficiency rate_trend_evt_coinc rate_trend_evt_target rate_trend_evt_total \
         rate_trend_evt_veto rate_trend_rate_corrected rate_trend_rate_raw rate_trend_rll \
         veto_panel1_pmts veto_panel_trend veto_rate_trend; do
   printf '%s\tFAKE_ID\n' "$n" >> "$T/empty.map"
done
sed "s|^map_file.*|map_file = $T/empty.map|" "$T/drive.params" > "$T/live.params"
OUT11b=$(run_harness "$T/live.params" drive 2>"$T/err11b.txt"); RC11b=$?
NW11b=$(printf '%s\n' "$OUT11b" | grep -c '^\[WARN\] drive ')
if [ "$RC11" -eq 0 ] && [ "$NW11" -eq 1 ] && \
   printf '%s\n' "$OUT11" | grep -qxF '[DRIVE] 1/4 개 교체' && \
   printf '%s\n' "$OUT11" | grep -q '^\[WARN\] drive 3/4 교체 실패 (' && \
   printf '%s\n' "$OUT11" | grep -qF '로컬 png 없음 1 : rate_trend_rll.png' && \
   printf '%s\n' "$OUT11" | grep -qF '02_rate_candidates_nH.png' && \
   printf '%s\n' "$OUT11" | grep -qF '03_rate_raw_nGd.png' && \
   [ "$RC11b" -eq 0 ] && [ "$NW11b" -eq 1 ] && \
   printf '%s\n' "$OUT11b" | grep -qF '[WARN] drive 20/20 교체 실패 (로컬 png 없음 20 : bg_trend_accidental.png, bg_trend_fastn.png, bg_trend_lihe.png …)'; then
   R="$R
CHK drive_fail_is_warning=1"
else
   R="$R
CHK drive_fail_is_warning=0"
   echo "진단(⑪) : rc=$RC11 warnlines=$NW11 / rc_live=$RC11b warnlines_live=$NW11b"
   printf '%s\n' "$OUT11"; cat "$T/err11.txt"; printf '%s\n' "$OUT11b"; cat "$T/err11b.txt"
fi

# ⑫ 시트 되대조 불일치는 그대로 치명적이다 -- rc≠0 이고 드라이브 루프에 가지도 않는다
OUT12=$(run_harness "$T/drive.params" sheetbad 2>"$T/err12.txt"); RC12=$?
if [ "$RC12" -ne 0 ] && grep -qF '[FATAL] 되대조 실패' "$T/err12.txt" && \
   ! printf '%s\n' "$OUT12" | grep -q '^\[DRIVE\]'; then
   R="$R
CHK sheet_mismatch_fatal=1"
else
   R="$R
CHK sheet_mismatch_fatal=0"
   echo "진단(⑫) : rc=$RC12"; printf '%s\n' "$OUT12"; cat "$T/err12.txt"
fi

# ⑬ sheet_backup_dir 도 상대 경로면 저장소 루트 기준으로 풀린다 (리뷰 지적 4) --
#    cwd 기준으로 풀리면 cron(홈 또는 /) 에서 돌 때 시트 백업이 엉뚱한 자리에
#    쌓인다. map_file 이 바로 그 함정을 한 번 겪었다(§11.176). 절대 경로는
#    그대로 두는 것과, 같은 리팩터로 map_file 이 깨지지 않은 것도 함께 본다.
mkdir -p "$T/repo2/config" "$T/cwdA"
printf 'map_file = config/websummary.map\nsheet_backup_dir = relbak\ntsv_dir = x\nwebroot = y\n' \
   > "$T/repo2/config/rel.params"
printf 'sheet_backup_dir = /Data_ssd/LOG/websummary\ntsv_dir = x\nwebroot = y\n' \
   > "$T/repo2/config/abs.params"
getkey() {   # getkey <params> <키>  -- cwd 를 저장소 밖으로 옮겨 놓고 읽는다
   (cd "$T/cwdA" && env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH="$PATH" HOME="$T/fake-home" python3 -c "
import sys, importlib.util
spec = importlib.util.spec_from_file_location('pg', sys.argv[1])
m = importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
print(m.read_params(sys.argv[2]).get(sys.argv[3], '<없음>'))
" "$SUT" "$1" "$2")
}
B13=$(getkey "$T/repo2/config/rel.params" sheet_backup_dir)
M13=$(getkey "$T/repo2/config/rel.params" map_file)
A13=$(getkey "$T/repo2/config/abs.params" sheet_backup_dir)
if [ "$B13" = "$T/repo2/relbak" ] && [ "$M13" = "$T/repo2/config/websummary.map" ] \
   && [ "$A13" = "/Data_ssd/LOG/websummary" ]; then
   R="$R
CHK backup_dir_relative=1"
else
   R="$R
CHK backup_dir_relative=0"
   echo "진단(⑬) : sheet_backup_dir=[$B13] (기대 $T/repo2/relbak)"
   echo "           map_file=[$M13] (기대 $T/repo2/config/websummary.map)"
   echo "           절대경로=[$A13] (기대 /Data_ssd/LOG/websummary)"
fi

FAILED=0
for k in map_relative offline_dry_run row_listing drive_update_count missing_sheet_id_fatal dry_run_init \
         local_time_start independent_gates type_position header_has_type \
         drive_fail_is_warning sheet_mismatch_fatal backup_dir_relative; do
   if echo "$R" | grep -q "CHK $k=1"; then
      :
   else
      echo "FAIL $k"
      FAILED=1
   fi
done
if [ "$FAILED" -ne 0 ]; then
   echo "-- run1(정상 params) stdout --"; echo "$OUT1"
   echo "-- run1 stderr --"; cat "$T/err1.txt"
   echo "-- run4(sheet_id 빈 params) stdout --"; echo "$OUT4"
   echo "-- run4 stderr --"; cat "$T/err4.txt"
   echo "-- run5(--dry-run --init) stdout --"; echo "$OUT5"
   echo "-- run5 stderr --"; cat "$T/err5.txt"
   echo "-- run6(TZ=Asia/Seoul) stdout --"; echo "$OUT6"
   echo "-- run6 stderr --"; cat "$T/err6.txt"
   echo "-- run7(dst 독립 gate) stdout --"; echo "$OUT7"
   echo "-- run7 stderr --"; cat "$T/err7.txt"
   exit 1
fi
echo "PASS monitor-publish (13/13)"
