#!/usr/bin/env bash
# websummary.test.sh -- websummary.sh 오케스트레이터 9항목.
#
# bash/awk/flock 만 있으면 되므로 언제나 돈다 -- ROOT 도, 실 RAW 데이터도
# 필요 없다. 검사 ①~⑥은 WEBSUMMARY_STAGES_DISABLED=1 로 다섯 단계
# 스크립트(run-summary/dst-build/metrics/ibd-summary/rate-trend) + html
# 생성 + webroot 복사 + 발행을 통째로 건너뛰고 게이트/상태/잠금/마운트/
# dry-run 로직만 본다. 검사 ⑦·⑧은 반대로 그 다섯 + gen-runclass.sh +
# gen-summary-html.sh + publish_google.py 를 WEBSUMMARY_MON_DIR 로 전부
# 가짜(호출만 기록하고 즉시 종료)로 갈아끼워 publish=1 경로(성공/실패, R2
# 복사와의 순서)를 실제로 실행해서 본다 -- 둘 다 ROOT·구글 자격증명이
# 필요 없다 (task-9-brief 의 결정 + 리뷰 Finding 2). 검사 ⑨는 [8]이 만든
# calls 파일을 재사용해 gen-runclass.sh 가 gen-summary-html.sh 보다 먼저
# 불렸는지만 본다(type 열의 생산자가 소비자보다 먼저다, 컨트롤러 판정 R9).
#
# 실데이터·실디스크·운영 잠금/상태 파일은 절대 건드리지 않는다 --
# WEBSUMMARY_ROOTS/LOCK/STATE/LOG/MON_DIR 를 검사마다 새 mktemp -d
# 픽스처로 갈아끼운다(dataflow.sh 의 DATAFLOW_LOCK 과 같은 이유,
# CLAUDE.md §11.150). ⑦·⑧의 가짜 mountpoint 는 실 /scratch 마운트
# 여부에 기대지 않으려는 것이다 -- 검사 ⑥은 실 마운트에 기댄 채로
# 남겨 두었다(범위 밖: 이번 라운드는 Finding 1·2 만).
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
SUT="$DIR/tools/monitor/websummary.sh"
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export WATCHDOG_DIR="$T/watchdog"   # ★ 감시의 감시 성공 표식을 운영 자리(/Data_ssd/LOG/watchdog)에 남기지 않는다 (2026-12-27)
export DAQ_OPS_MARK="$T/ops-mark.none"   # ★ 운영 표식(/Data/LOG/ops-repo.path)에 따라 결과가 갈리지 않게 : 없는 파일 = 예전 동작 (2026-12-27)
#  ★ 어느 검사가 진짜 daq-notify.sh 로 빠져도 운영 로그·메일 큐·메일에 닿지 않게 (2026-11-05 : 검사 [7] 이
#    /Data/LOG/daq-notify.log 에 run 4300 가짜 사건을 남겼다. 메일은 work 클론에 params 가 없어 rc=2 로 안 나간 것뿐)
printf 'import sys\nsys.exit(0)\n' > "$T/fake_mail.py"
export NOTIFY_LOG="$T/daq-notify.log" NOTIFY_MAILQ="$T/MAILQ" NOTIFY_MAILER="$T/fake_mail.py" NOTIFY_ALARM=/bin/true NOTIFY_ALARM_STATE="$T/daq-alarm.state" NETSYNC_STATE="$T/netsync.state"

R=""   # CHK 이름=1/0 누적 (monitor-html.test.sh 와 같은 관용구)

# ---- 픽스처 헬퍼 ---------------------------------------------------------
#  mkrun <RAW루트> <6자리런> <FADC개수> <PRD개수>
#  badrun/ 안에 FADC_*.root.* 처럼 보이는 미끼 파일을 하나 심어 둔다 --
#  run_complete()(ls -U, 최상위만)가 이것까지 세면 완결 판정이 어긋나므로
#  §5.9 의 'badrun-safe' 를 이 픽스처 하나로 같이 확인한다.
mkrun() {
   local root=$1 rr=$2 nf=$3 np=$4 i
   mkdir -p "$root/$rr/PRD" "$root/$rr/badrun"
   for i in $(seq 1 "$nf"); do : > "$root/$rr/FADC_${rr}.root.$(printf '%05d' $((i-1)))"; done
   for i in $(seq 1 "$np"); do : > "$root/$rr/PRD/PRD_${rr}.$(printf '%05d' $((i-1))).root"; done
   : > "$root/$rr/badrun/FADC_${rr}.root.09999"
}
#  mkparams <파일> <tsv_dir> <start_run> [publish=0]
mkparams() {
   local pub=${4:-0}
   cat > "$1" <<EOF
tsv_dir        = $2
webroot        = $2/web
publish        = $pub
start_run      = $3
metrics_source = legacy
refresh_s      = 600
EOF
}

#  mk_fake_mon <몬디렉터리>
#  다섯 단계 스크립트 + gen-summary-html.sh + publish_google.py 를 전부
#  '호출을 기록하고 즉시 성공(또는 지정된 코드로) 종료'하는 가짜로 채운다.
#  파일은 한 번만 만들어 검사 ⑦·⑧이 공유한다 -- 동작은 매 실행마다 환경
#  변수로만 바뀐다 :
#    WS_TEST_CALLS      호출 기록을 남길 파일 (필수. 없으면 /dev/null)
#    WS_TEST_WEBROOT    publish_google.py 가짜가 summary.html 이 이미
#                        있는지 스스로 확인해 남길 webroot 경로
#                        (R2 rsync 복사가 발행보다 먼저 끝났는지를
#                        가짜 자신이 목격하게 하는 것 -- 시각차보다
#                        확실한 인과 증거다)
#    WS_TEST_PUBLISH_RC publish_google.py 가짜의 종료코드 (기본 0)
#    WS_TEST_PUBLISH_OUT publish_google.py 가짜가 stdout 에 낼 한 줄
#                        (드라이브 경고 '[WARN] drive N/M 교체 실패 ...' 재현용)
#    WS_TEST_PUBLISH_PIDFILE  가짜가 자기 pid 를 적을 파일 ([18] 이 치우는 데 쓴다)
#    WS_TEST_PUBLISH_HANG     가짜가 출력 뒤 잠들 초 ([18] 이 그 사이 SIGTERM 을 보낸다)
mk_fake_mon() {
   local mon=$1 s
   mkdir -p "$mon"
   for s in run-summary.sh dst-build.sh metrics.sh ibd-summary.sh rate-trend.sh bg-trend.sh; do
      cat > "$mon/$s" <<'FAKE'
#!/usr/bin/env bash
printf '%s %s %s\n' "$(date '+%s.%N')" "$(basename "$0")" "$*" >> "${WS_TEST_CALLS:-/dev/null}"
case " $* " in *" --muon-mode "*) exit "${WS_TEST_DSTM_RC:-0}" ;; esac
exit 0
FAKE
      chmod +x "$mon/$s"
   done
   #  metrics.sh 가짜 : --verify-runs 는 WS_TEST_VERIFY_RUNS_RC, --verify 는 WS_TEST_HEALED 파일이 있으면 0, 없으면
   #  WS_TEST_VERIFY_DIFF 를 찍고 WS_TEST_VERIFY_RC. '--list X --force'(자가 치유의 둘째 걸음) 가 WS_TEST_HEALED 를 만든다.
   cat > "$mon/metrics.sh" <<'FAKE'
#!/usr/bin/env bash
printf '%s %s %s\n' "$(date '+%s.%N')" "metrics.sh" "$*" >> "${WS_TEST_CALLS:-/dev/null}"
case " $* " in
   *" --verify-runs "*) exit "${WS_TEST_VERIFY_RUNS_RC:-0}" ;;
   *" --verify "*) if [ -n "${WS_TEST_HEALED:-}" ] && [ -f "$WS_TEST_HEALED" ]; then echo "[VERIFY] 공통 2 행, 불일치 0"; exit 0; fi
                   [ -n "${WS_TEST_VERIFY_DIFF:-}" ] && printf '%s\n' "$WS_TEST_VERIFY_DIFF"; exit "${WS_TEST_VERIFY_RC:-0}" ;;
   *" --force "*) [ -n "${WS_TEST_HEALED:-}" ] && : > "$WS_TEST_HEALED"; exit 0 ;;
esac
exit 0
FAKE
   chmod +x "$mon/metrics.sh"
   cat > "$mon/notify.sh" <<'FAKE'
#!/usr/bin/env bash
printf '%s\n' "$*" >> "${WS_TEST_NOTIFY:-/dev/null}"
FAKE
   chmod +x "$mon/notify.sh"
   #  gen-runclass.sh <tsvdir> <out.tsv> -- out.tsv 를 실제로 만든다(비어 있어도
   #  된다. gen-summary-html.sh 가짜는 그 파일 내용을 안 읽는다). 호출 순서가
   #  gen-summary-html.sh 보다 먼저인지를 검사 [9]가 이 calls 파일로 본다.
   cat > "$mon/gen-runclass.sh" <<'FAKE'
#!/usr/bin/env bash
printf '%s %s %s\n' "$(date '+%s.%N')" "gen-runclass.sh" "$*" >> "${WS_TEST_CALLS:-/dev/null}"
: > "$2"
exit 0
FAKE
   chmod +x "$mon/gen-runclass.sh"
   #  gen-summary-html.sh <tsvdir> <out.html> <src> <refresh> -- out.html 을 실제로 만든다.
   #  뒤의 R2 rsync 는 가짜로 바꾸지 않는다 -- 진짜 rsync 가 이 파일과
   #  seed_pngs() 가 심은 png 를 옮기는 것까지 실측한다.
   cat > "$mon/gen-summary-html.sh" <<'FAKE'
#!/usr/bin/env bash
printf '%s %s %s\n' "$(date '+%s.%N')" "gen-summary-html.sh" "$*" >> "${WS_TEST_CALLS:-/dev/null}"
echo '<html></html>' > "$2"
exit 0
FAKE
   chmod +x "$mon/gen-summary-html.sh"
   cat > "$mon/publish_google.py" <<'FAKE'
#!/usr/bin/env bash
printf '%s %s %s\n' "$(date '+%s.%N')" "publish_google.py" "$*" >> "${WS_TEST_CALLS:-/dev/null}"
if [ -n "${WS_TEST_WEBROOT:-}" ] && [ -r "$WS_TEST_WEBROOT/summary.html" ]; then
   echo "webroot-ready" >> "${WS_TEST_CALLS:-/dev/null}"
else
   echo "webroot-NOT-ready" >> "${WS_TEST_CALLS:-/dev/null}"
fi
[ -n "${WS_TEST_PUBLISH_OUT:-}" ] && printf '%s\n' "$WS_TEST_PUBLISH_OUT"
[ -n "${WS_TEST_PUBLISH_PIDFILE:-}" ] && printf '%s\n' "$$" > "$WS_TEST_PUBLISH_PIDFILE"
[ -n "${WS_TEST_PUBLISH_HANG:-}" ] && sleep "$WS_TEST_PUBLISH_HANG"
exit "${WS_TEST_PUBLISH_RC:-0}"
FAKE
   chmod +x "$mon/publish_google.py"
}

#  seed_pngs <tsv_dir> -- R2 rsync 가 옮길 실 파일을 몇 개 심는다.
#  전부 mktemp 트리 안이라 /scratch 에는 닿지 않는다.
seed_pngs() {
   local d=$1 n
   mkdir -p "$d"
   for n in candidates rate_raw rate_corrected; do
      : > "$d/rate_trend_${n}.png"
   done
}

# ==== [1] 완결 게이트 -- FADC==PRD 만 통과, 첫 미완결에서 연속을 멈춘다 ===
mkdir -p "$T/1/tsv"
mkrun "$T/1/RAW" 004280 3 3      # 완결          -- NEWLIST 에 들어가야 한다
mkrun "$T/1/RAW" 004281 3 2      # 미완결        -- 여기서 막혀야 한다
mkrun "$T/1/RAW" 004282 3 3      # 완결이지만 4281 에 막혀 오면 안 된다
mkparams "$T/1/params" "$T/1/tsv" 4280

OUT1=$(WEBSUMMARY_ROOTS="$T/1/RAW" WEBSUMMARY_LOCK="$T/1/.lock" \
       WEBSUMMARY_STATE="$T/1/state" WEBSUMMARY_LOG="$T/1/log" \
       WEBSUMMARY_STAGES_DISABLED=1 \
       "$SUT" --params "$T/1/params" 2>&1)
RC1=$?
SLR1=$(awk -F= '$1=="last_run"{print $2}' "$T/1/state" 2>/dev/null)
if [ "$RC1" -eq 0 ] && [ "$SLR1" = "4280" ]; then
   R="$R
CHK gate=1"
else
   R="$R
CHK gate=0"
   echo "[1] 진단 : rc=$RC1 last_run=[$SLR1] (기대 4280 -- 4281 미완결에 막혀야 함)"
   echo "$OUT1"; cat "$T/1/log" 2>&1
fi

# ==== [1b] 원시 파일이 전부 badrun/ 으로 격리된 런은 막지 않는다 (CLAUDE.md §5.9) ==
#     실측 : run 4324 가 FADC 0 / PRD 1 / badrun 있음 으로 4325~ 를 영영 막았다.
#     같은 모양이지만 badrun/ 이 없는 FADC 0 런(수집 전 자리)은 여전히 막아야 한다.
mkdir -p "$T/1b/tsv" "$T/1c/tsv"
mkrun "$T/1b/RAW" 004280 3 3     # 완결
mkrun "$T/1b/RAW" 004281 0 1     # 격리된 런 : FADC 0, PRD 1, badrun/ 있음 -> 완결로 친다
mkrun "$T/1b/RAW" 004282 3 3     # 완결 -- 4281 이 막지 않았으면 여기까지 온다
mkparams "$T/1b/params" "$T/1b/tsv" 4280
OUT1b=$(WEBSUMMARY_ROOTS="$T/1b/RAW" WEBSUMMARY_LOCK="$T/1b/.lock" \
        WEBSUMMARY_STATE="$T/1b/state" WEBSUMMARY_LOG="$T/1b/log" \
        WEBSUMMARY_STAGES_DISABLED=1 \
        "$SUT" --params "$T/1b/params" 2>&1)
RC1b=$?
SLR1b=$(awk -F= '$1=="last_run"{print $2}' "$T/1b/state" 2>/dev/null)
mkrun "$T/1c/RAW" 004280 3 3
mkrun "$T/1c/RAW" 004281 0 0; rm -rf "$T/1c/RAW/004281/badrun"
mkrun "$T/1c/RAW" 004282 3 3
mkparams "$T/1c/params" "$T/1c/tsv" 4280
WEBSUMMARY_ROOTS="$T/1c/RAW" WEBSUMMARY_LOCK="$T/1c/.lock" WEBSUMMARY_STATE="$T/1c/state" \
   WEBSUMMARY_LOG="$T/1c/log" WEBSUMMARY_STAGES_DISABLED=1 "$SUT" --params "$T/1c/params" >/dev/null 2>&1
SLR1c=$(awk -F= '$1=="last_run"{print $2}' "$T/1c/state" 2>/dev/null)
if [ "$RC1b" -eq 0 ] && [ "$SLR1b" = "4282" ] && [ "$SLR1c" = "4280" ]; then
   R="$R
CHK gate_quarantined=1"
else
   R="$R
CHK gate_quarantined=0"
   echo "[1b] 진단 : rc=$RC1b last_run=[$SLR1b] (기대 4282)  /  badrun 없는 빈 런 last_run=[$SLR1c] (기대 4280)"
   echo "$OUT1b"; cat "$T/1b/log" 2>&1
fi

# ==== [2] 새 완결 런이 없다 -- 조용히 exit 0 (로그 한 줄도 안 남긴다) ====
mkdir -p "$T/2/RAW" "$T/2/tsv"          # RAW 루트는 있지만 런 디렉터리가 없다
mkparams "$T/2/params" "$T/2/tsv" 4280
echo "이전 회차 흔적" > "$T/2/log"       # 이 줄이 늘지 않아야 '조용히' 다.

OUT2=$(WEBSUMMARY_ROOTS="$T/2/RAW" WEBSUMMARY_LOCK="$T/2/.lock" \
       WEBSUMMARY_STATE="$T/2/state" WEBSUMMARY_LOG="$T/2/log" \
       WEBSUMMARY_STAGES_DISABLED=1 \
       "$SUT" --params "$T/2/params" 2>&1)
RC2=$?
LOGLINES2=$(wc -l < "$T/2/log")
if [ "$RC2" -eq 0 ] && [ -z "$OUT2" ] && [ "$LOGLINES2" -eq 1 ] && [ ! -e "$T/2/state" ]; then
   R="$R
CHK no_new_quiet=1"
else
   R="$R
CHK no_new_quiet=0"
   echo "[2] 진단 : rc=$RC2 stdout=[$OUT2] loglines=$LOGLINES2 state있음=$([ -e "$T/2/state" ] && echo yes || echo no)"
   cat "$T/2/log" 2>&1
fi

# ==== [3] --dry-run 은 아무것도 바꾸지 않는다 (STAGES_DISABLED 없이) ====
#     실제 --dry-run 자체가 단계를 안 부르는지까지 보려고 시험 훅을 안 쓴다.
#     RUNSUM_OUT 이 픽스처를 가리키므로 설사 새는 경로가 있어도 실 운영
#     데이터에는 닿지 않는다.
mkdir -p "$T/3/tsv"
mkrun "$T/3/RAW" 004290 2 2
mkparams "$T/3/params" "$T/3/tsv" 4290

OUT3=$(WEBSUMMARY_ROOTS="$T/3/RAW" WEBSUMMARY_LOCK="$T/3/.lock" \
       WEBSUMMARY_STATE="$T/3/state" WEBSUMMARY_LOG="$T/3/log" \
       "$SUT" --params "$T/3/params" --dry-run 2>&1)
RC3=$?
if [ "$RC3" -eq 0 ] && [ ! -e "$T/3/state" ] && [ ! -e "$T/3/tsv/summary.html" ] \
   && printf '%s' "$OUT3" | grep -q '4290'; then
   R="$R
CHK dry_run_noop=1"
else
   R="$R
CHK dry_run_noop=0"
   echo "[3] 진단 : rc=$RC3"; echo "$OUT3"; ls -la "$T/3" 2>&1
fi

# ==== [4] /scratch 가 없으면 조용히 물러난다 (가짜 mountpoint, PATH 로) ==
mkdir -p "$T/4/bin" "$T/4/tsv"
cat > "$T/4/bin/mountpoint" <<'FAKE'
#!/bin/bash
exit 1
FAKE
chmod +x "$T/4/bin/mountpoint"
mkrun "$T/4/RAW" 004291 1 1
mkparams "$T/4/params" "$T/4/tsv" 4291

OUT4=$(PATH="$T/4/bin:$PATH" \
       WEBSUMMARY_ROOTS="$T/4/RAW" WEBSUMMARY_LOCK="$T/4/.lock" \
       WEBSUMMARY_STATE="$T/4/state" WEBSUMMARY_LOG="$T/4/log" \
       WEBSUMMARY_STAGES_DISABLED=1 \
       "$SUT" --params "$T/4/params" 2>&1)
RC4=$?
LOGLINES4=$(wc -l < "$T/4/log" 2>/dev/null || echo 0)
if [ "$RC4" -eq 0 ] && [ "$LOGLINES4" -eq 1 ] && grep -q 'scratch' "$T/4/log" 2>/dev/null \
   && [ ! -e "$T/4/state" ]; then
   R="$R
CHK mount_missing=1"
else
   R="$R
CHK mount_missing=0"
   echo "[4] 진단 : rc=$RC4 loglines=$LOGLINES4"; echo "$OUT4"; cat "$T/4/log" 2>&1
fi

# ==== [5] 잠금 겹침 -- 둘째가 즉시 물러난다 ==============================
mkdir -p "$T/5/tsv"
mkrun "$T/5/RAW" 004292 1 1
mkparams "$T/5/params" "$T/5/tsv" 4292

( flock "$T/5/.lock" sleep 2 ) &
HOLDER=$!
sleep 0.3   # 첫 인스턴스가 잠금을 잡을 시간을 준다

T0=$(date +%s.%N)
OUT5=$(WEBSUMMARY_ROOTS="$T/5/RAW" WEBSUMMARY_LOCK="$T/5/.lock" \
       WEBSUMMARY_STATE="$T/5/state" WEBSUMMARY_LOG="$T/5/log" \
       WEBSUMMARY_STAGES_DISABLED=1 \
       "$SUT" --params "$T/5/params" 2>&1)
RC5=$?
T1=$(date +%s.%N)
wait "$HOLDER" 2>/dev/null
ELAPSED=$(awk -v a="$T0" -v b="$T1" 'BEGIN{printf "%.0f", (b-a)*1000}')

if [ "$RC5" -eq 0 ] && [ ! -e "$T/5/state" ] && grep -q '이미 돌고 있다' "$T/5/log" 2>/dev/null \
   && [ "$ELAPSED" -lt 1500 ]; then
   R="$R
CHK lock_contend=1"
else
   R="$R
CHK lock_contend=0"
   echo "[5] 진단 : rc=$RC5 elapsed=${ELAPSED}ms"; echo "$OUT5"; cat "$T/5/log" 2>&1
fi

# ==== [6] cron 환경(env -i) 에서도 처음부터 끝까지 돈다 ===================
mkdir -p "$T/6/tsv"
mkrun "$T/6/RAW" 004293 2 2
mkparams "$T/6/params" "$T/6/tsv" 4293

OUT6=$(env -i WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK PATH=/usr/local/bin:/usr/bin:/bin HOME="$T/6" \
       WEBSUMMARY_ROOTS="$T/6/RAW" WEBSUMMARY_LOCK="$T/6/.lock" \
       WEBSUMMARY_STATE="$T/6/state" WEBSUMMARY_LOG="$T/6/log" \
       WEBSUMMARY_STAGES_DISABLED=1 \
       bash "$SUT" --params "$T/6/params" 2>&1)
RC6=$?
SLR6=$(awk -F= '$1=="last_run"{print $2}' "$T/6/state" 2>/dev/null)
if [ "$RC6" -eq 0 ] && [ "$SLR6" = "4293" ]; then
   R="$R
CHK cron_env=1"
else
   R="$R
CHK cron_env=0"
   echo "[6] 진단 : rc=$RC6 last_run=[$SLR6]"; echo "$OUT6"
fi

# ==== [7] publish=1 + 발행 실패 -- exit 1, 상태 전진 안 함, 발행이 불렸다 ==
#     WEBSUMMARY_MON_DIR 로 다섯 단계 + html + 발행을 전부 가짜로 갈아끼워
#     publish=1 경로를 ROOT·구글 자격증명 없이 실제로 실행해서 본다
#     (리뷰 Finding 2). 가짜 mountpoint 도 같이 써서 이 두 검사가 실
#     /scratch 마운트 여부에 기대지 않게 한다.
mkdir -p "$T/mon" "$T/78bin"
mk_fake_mon "$T/mon"
cat > "$T/78bin/mountpoint" <<'FAKE'
#!/bin/bash
exit 0
FAKE
chmod +x "$T/78bin/mountpoint"

mkdir -p "$T/7/tsv"
mkrun "$T/7/RAW" 004300 2 2
seed_pngs "$T/7/tsv"
mkparams "$T/7/params" "$T/7/tsv" 4300 1

OUT7=$(PATH="$T/78bin:$PATH" \
       WEBSUMMARY_ROOTS="$T/7/RAW" WEBSUMMARY_LOCK="$T/7/.lock" \
       WEBSUMMARY_STATE="$T/7/state" WEBSUMMARY_LOG="$T/7/log" \
       WEBSUMMARY_MON_DIR="$T/mon" \
       WS_TEST_CALLS="$T/7/calls" WS_TEST_WEBROOT="$T/7/tsv/web" WS_TEST_PUBLISH_RC=1 \
       "$SUT" --params "$T/7/params" 2>&1)
RC7=$?
if [ "$RC7" -eq 1 ] && [ ! -e "$T/7/state" ] \
   && grep -q 'publish_google.py'    "$T/7/calls" 2>/dev/null \
   && grep -q 'run-summary.sh'       "$T/7/calls" 2>/dev/null \
   && grep -q 'gen-summary-html.sh'  "$T/7/calls" 2>/dev/null; then
   R="$R
CHK publish_fail=1"
else
   R="$R
CHK publish_fail=0"
   echo "[7] 진단 : rc=$RC7"; echo "$OUT7"
   echo "-- calls --"; cat "$T/7/calls" 2>&1
   echo "-- log --";   cat "$T/7/log" 2>&1
fi

# ==== [8] publish=1 + 발행 성공 -- exit 0, 상태 전진, R2 복사가 발행보다 먼저 ====
#     같은 가짜 MON(공유)·가짜 mountpoint 를 다시 쓴다. WS_TEST_PUBLISH_RC=0
#     이라 이번엔 성공. publish_google.py 가짜가 자기가 불릴 때 이미
#     webroot/summary.html 이 있는지 스스로 확인해 남기므로, R2 rsync 복사가
#     정말로 발행보다 먼저 끝났는지를 실제 인과로 본다(타임스탬프 비교가
#     아니라 발행 가짜 자신의 목격 -- 시계 해상도 경합이 없다).
mkdir -p "$T/8/tsv"
mkrun "$T/8/RAW" 004301 2 2
seed_pngs "$T/8/tsv"
mkparams "$T/8/params" "$T/8/tsv" 4301 1

OUT8=$(PATH="$T/78bin:$PATH" \
       WEBSUMMARY_ROOTS="$T/8/RAW" WEBSUMMARY_LOCK="$T/8/.lock" \
       WEBSUMMARY_STATE="$T/8/state" WEBSUMMARY_LOG="$T/8/log" \
       WEBSUMMARY_MON_DIR="$T/mon" \
       WS_TEST_CALLS="$T/8/calls" WS_TEST_WEBROOT="$T/8/tsv/web" WS_TEST_PUBLISH_RC=0 \
       "$SUT" --params "$T/8/params" 2>&1)
RC8=$?
SLR8=$(awk -F= '$1=="last_run"{print $2}' "$T/8/state" 2>/dev/null)
if [ "$RC8" -eq 0 ] && [ "$SLR8" = "4301" ] \
   && grep -q 'webroot-ready' "$T/8/calls" 2>/dev/null \
   && ! grep -q 'webroot-NOT-ready' "$T/8/calls" 2>/dev/null; then
   R="$R
CHK publish_order=1"
else
   R="$R
CHK publish_order=0"
   echo "[8] 진단 : rc=$RC8 last_run=[$SLR8]"; echo "$OUT8"
   echo "-- calls --"; cat "$T/8/calls" 2>&1
fi

# ==== [9] gen-runclass.sh 가 gen-summary-html.sh 보다 먼저 불린다 ==========
#     [8]에서 이미 만든 calls 파일(성공한 전체 회차)을 재사용한다 -- calls
#     파일은 각 가짜 스크립트가 자기 차례에 한 줄씩 순서대로 append 하므로
#     (동기 실행이라 겹칠 수 없다) 줄 번호가 곧 호출 순서다.
RC_LINE=$(grep -n '^[0-9.]* gen-runclass.sh ' "$T/8/calls" 2>/dev/null | head -1 | cut -d: -f1)
HTML_LINE=$(grep -n '^[0-9.]* gen-summary-html.sh ' "$T/8/calls" 2>/dev/null | head -1 | cut -d: -f1)
if [ -n "$RC_LINE" ] && [ -n "$HTML_LINE" ] && [ "$RC_LINE" -lt "$HTML_LINE" ]; then
   R="$R
CHK runclass_before_html=1"
else
   R="$R
CHK runclass_before_html=0"
   echo "[9] 진단 : gen-runclass 줄=$RC_LINE gen-summary-html 줄=$HTML_LINE"
   echo "-- calls --"; cat "$T/8/calls" 2>&1
fi

# ==== [10] 부팅 실패 런(FADC 파일 < min_subruns)은 싣지 않고 지나간다 (2026-09-09) ==
#     4280 완결(3) · 4281 FADC 1/PRD 1 (부팅 실패 잔재, run 4335 모양) · 4282 완결(3)
#     -> NEWLIST 는 4280,4282 이고 4281 은 막지도 실리지도 않는다. last_run=4282.
#     그리고 새 런이 건너뛸 것뿐일 때(4283 FADC 1/PRD 1)도 last_run 이 4283 으로 전진한다.
mkdir -p "$T/10/tsv"
mkrun "$T/10/RAW" 004280 3 3
mkrun "$T/10/RAW" 004281 1 1
mkrun "$T/10/RAW" 004282 3 3
mkparams "$T/10/params" "$T/10/tsv" 4280
OUT10=$(WEBSUMMARY_ROOTS="$T/10/RAW" WEBSUMMARY_LOCK="$T/10/.lock" \
        WEBSUMMARY_STATE="$T/10/state" WEBSUMMARY_LOG="$T/10/log" \
        WEBSUMMARY_STAGES_DISABLED=1 \
        "$SUT" --params "$T/10/params" 2>&1)
RC10=$?
SLR10=$(awk -F= '$1=="last_run"{print $2}' "$T/10/state" 2>/dev/null)
ok10=1
[ "$RC10" -eq 0 ] || ok10=0
[ "$SLR10" = "4282" ] || ok10=0
grep -q 'run 4280,4282' "$T/10/log" || ok10=0          # 4281 이 목록에 없다
grep -q '\[SKIP\] run 4281' "$T/10/log" || ok10=0
mkrun "$T/10/RAW" 004283 1 1
WEBSUMMARY_ROOTS="$T/10/RAW" WEBSUMMARY_LOCK="$T/10/.lock" WEBSUMMARY_STATE="$T/10/state" \
   WEBSUMMARY_LOG="$T/10/log" WEBSUMMARY_STAGES_DISABLED=1 "$SUT" --params "$T/10/params" >/dev/null 2>&1
SLR10b=$(awk -F= '$1=="last_run"{print $2}' "$T/10/state" 2>/dev/null)
[ "$SLR10b" = "4283" ] || ok10=0
#  --status 도 건너뜀을 보여준다
mkrun "$T/10/RAW" 004284 1 1
ST10=$(WEBSUMMARY_ROOTS="$T/10/RAW" WEBSUMMARY_STATE="$T/10/state" "$SUT" --params "$T/10/params" --status 2>&1)
printf '%s' "$ST10" | grep -q '건너뜀.*4284' || ok10=0
if [ "$ok10" -eq 1 ]; then
   R="$R
CHK skip_bootfail=1"
else
   R="$R
CHK skip_bootfail=0"
   echo "[10] 진단 : rc=$RC10 last_run=[$SLR10] 다음=[$SLR10b]"; echo "$OUT10"; cat "$T/10/log" 2>&1; echo "$ST10"
fi

# ==== [11] 미완결인데 FADC 파일이 기준 미만인 런(부팅 실패, PRD 영영 없음)도 건너뛴다 (2026-09-11) ==
#     4280 완결(3) · 4281 FADC 1/PRD 0 (run 4342 모양) · 4282 완결(3)  -> 4281 은 막지 않는다
#     단 heartbeat 가 4281 을 가리키면(막 시작한 런) 막아야 한다.
mkdir -p "$T/11/tsv"
mkrun "$T/11/RAW" 004280 3 3
mkrun "$T/11/RAW" 004281 1 0
mkrun "$T/11/RAW" 004282 3 3
mkparams "$T/11/params" "$T/11/tsv" 4280
printf 'run=004299\nphase=running\n' > "$T/11/hb"
WEBSUMMARY_ROOTS="$T/11/RAW" WEBSUMMARY_LOCK="$T/11/.lock" WEBSUMMARY_STATE="$T/11/state" \
   WEBSUMMARY_LOG="$T/11/log" WEBSUMMARY_STAGES_DISABLED=1 WEBSUMMARY_HB="$T/11/hb" \
   "$SUT" --params "$T/11/params" >/dev/null 2>&1
SLR11=$(awk -F= '$1=="last_run"{print $2}' "$T/11/state" 2>/dev/null)
ok11=1
[ "$SLR11" = "4282" ] || ok11=0
grep -q 'run 4280,4282' "$T/11/log" || ok11=0
grep -q '\[SKIP\] run 4281' "$T/11/log" || ok11=0
#  같은 모양인데 heartbeat 가 4281 (수집 중) 이면 막힌다
mkdir -p "$T/11b/tsv"; cp -r "$T/11/RAW" "$T/11b/RAW"; mkparams "$T/11b/params" "$T/11b/tsv" 4280
printf 'run=004281\nphase=running\n' > "$T/11b/hb"
WEBSUMMARY_ROOTS="$T/11b/RAW" WEBSUMMARY_LOCK="$T/11b/.lock" WEBSUMMARY_STATE="$T/11b/state" \
   WEBSUMMARY_LOG="$T/11b/log" WEBSUMMARY_STAGES_DISABLED=1 WEBSUMMARY_HB="$T/11b/hb" \
   "$SUT" --params "$T/11b/params" >/dev/null 2>&1
SLR11b=$(awk -F= '$1=="last_run"{print $2}' "$T/11b/state" 2>/dev/null)
[ "$SLR11b" = "4280" ] || ok11=0
if [ "$ok11" -eq 1 ]; then R="$R
CHK skip_incomplete_tiny=1"; else R="$R
CHK skip_incomplete_tiny=0"; echo "[11] 진단 : last_run=[$SLR11] hb-blocked=[$SLR11b]"; cat "$T/11/log" "$T/11b/log" 2>&1; fi

# ---- 판정 -----------------------------------------------------------------

# ==== [12] 게이트는 새 런만 : --verify-runs 불일치 + metrics_source=dst -> FAIL + 알림 한 번 (같은 사유 두 번째는 조용) ===
mkdir -p "$T/12/tsv" "$T/12/mon"; mk_fake_mon "$T/12/mon"; seed_pngs "$T/12/tsv"
mkrun "$T/12/RAW" 004280 3 3
mkparams "$T/12/params" "$T/12/tsv" 4280 0; sed -i 's/metrics_source = legacy/metrics_source = dst/' "$T/12/params"
run12() { WEBSUMMARY_ROOTS="$T/12/RAW" WEBSUMMARY_LOCK="$T/12/.lock" WEBSUMMARY_STATE="$T/12/state" WEBSUMMARY_LOG="$T/12/log" \
          WEBSUMMARY_MON_DIR="$T/12/mon" WEBSUMMARY_NOTIFY="$T/12/mon/notify.sh" WEBSUMMARY_FAILSTATE="$T/12/failstate" \
          WS_TEST_CALLS="$T/12/calls" WS_TEST_NOTIFY="$T/12/notify" WS_TEST_VERIFY_RUNS_RC=1 "$SUT" --params "$T/12/params" >/dev/null 2>&1; }
run12; RC12a=$?; run12; RC12b=$?
N12=$(grep -c websummary "$T/12/notify" 2>/dev/null); F12=$(grep -c 'FAIL\] metrics --verify 불일치 (run 4280)' "$T/12/log")
ORD12=$(awk '/ibd-summary.sh|--verify-runs/ {print $2, $3}' "$T/12/calls" | head -2 | tr '\n' '|')
if [ "$RC12a" -eq 1 ] && [ "$RC12b" -eq 1 ] && [ "${N12:-0}" -eq 1 ] && [ "$F12" -eq 2 ] && [ ! -e "$T/12/state" ]; then R="$R
CHK gate_new_runs_notify_once=1"; else R="$R
CHK gate_new_runs_notify_once=0"; echo "[12] 진단 : rc=$RC12a/$RC12b notify=$N12 fail=$F12 order=$ORD12"; cat "$T/12/log"; fi
case "$ORD12" in "ibd-summary.sh --list|metrics.sh --verify-runs|") R="$R
CHK gate_after_ibd=1";; *) R="$R
CHK gate_after_ibd=0"; echo "[12b] 진단 : 순서=$ORD12";; esac

# ==== [13] 옛 런 불일치는 막지 않는다 : DST 쪽이 낡았으면 dst-build --force + metrics --force 로 고치고 진행 (DONE) ===
mkdir -p "$T/13/tsv" "$T/13/mon"; mk_fake_mon "$T/13/mon"; seed_pngs "$T/13/tsv"
mkrun "$T/13/RAW" 004280 3 3
mkparams "$T/13/params" "$T/13/tsv" 4280 0; sed -i 's/metrics_source = legacy/metrics_source = dst/' "$T/13/params"
DIFF13='  [DIFF] run 4200_nGd : metrics ibd=74 acci=26 live=83339 / legacy ibd=77 acci=26 live=86380   <- DST 쪽 livetime 이 짧다 : DST 가 런이 덜 끝났을 때 만들어졌다. dst-build --force
[VERIFY] 공통 80 행, 불일치 1'
WEBSUMMARY_ROOTS="$T/13/RAW" WEBSUMMARY_LOCK="$T/13/.lock" WEBSUMMARY_STATE="$T/13/state" WEBSUMMARY_LOG="$T/13/log" \
   WEBSUMMARY_MON_DIR="$T/13/mon" WEBSUMMARY_NOTIFY="$T/13/mon/notify.sh" WEBSUMMARY_FAILSTATE="$T/13/failstate" \
   WS_TEST_CALLS="$T/13/calls" WS_TEST_NOTIFY="$T/13/notify" WS_TEST_VERIFY_RC=1 WS_TEST_VERIFY_DIFF="$DIFF13" WS_TEST_HEALED="$T/13/healed" \
   "$SUT" --params "$T/13/params" >/dev/null 2>&1; RC13=$?
SLR13=$(awk -F= '$1=="last_run"{print $2}' "$T/13/state" 2>/dev/null)
HEAL13=$(grep -c 'dst-build.sh --list 4200 --force' "$T/13/calls"); H13=$(grep -c '\[HEAL\]' "$T/13/log"); N13=$(grep -c . "$T/13/notify" 2>/dev/null || echo 0)
if [ "$RC13" -eq 0 ] && [ "$SLR13" = "4280" ] && [ "$HEAL13" -eq 1 ] && [ "$H13" -eq 1 ] && [ "${N13:-0}" -eq 0 ]; then R="$R
CHK old_run_selfheal_no_block=1"; else R="$R
CHK old_run_selfheal_no_block=0"; echo "[13] 진단 : rc=$RC13 last_run=[$SLR13] heal=$HEAL13/$H13 notify=$N13"; cat "$T/13/log"; fi

# ==== [13b] 고쳐도 남는 옛 런 불일치 : WARN + 알림 한 번, 발행은 계속 (DONE) ===
mkdir -p "$T/14/tsv" "$T/14/mon"; mk_fake_mon "$T/14/mon"; seed_pngs "$T/14/tsv"
mkrun "$T/14/RAW" 004280 3 3
mkparams "$T/14/params" "$T/14/tsv" 4280 0; sed -i 's/metrics_source = legacy/metrics_source = dst/' "$T/14/params"
DIFF14='  [DIFF] run 4200_nGd : metrics ibd=74 acci=26 live=86380 / legacy ibd=77 acci=26 live=83339   <- legacy 쪽 livetime 이 짧다 : ibd-summary --force
[VERIFY] 공통 80 행, 불일치 1'
run14() { WEBSUMMARY_ROOTS="$T/14/RAW" WEBSUMMARY_LOCK="$T/14/.lock" WEBSUMMARY_STATE="$T/14/state" WEBSUMMARY_LOG="$T/14/log" \
   WEBSUMMARY_MON_DIR="$T/14/mon" WEBSUMMARY_NOTIFY="$T/14/mon/notify.sh" WEBSUMMARY_FAILSTATE="$T/14/failstate" \
   WS_TEST_CALLS="$T/14/calls" WS_TEST_NOTIFY="$T/14/notify" WS_TEST_VERIFY_RC=1 WS_TEST_VERIFY_DIFF="$DIFF14" "$SUT" --params "$T/14/params" >/dev/null 2>&1; }
run14; RC14=$?; rm -f "$T/14/state"; run14
SLR14=$(awk -F= '$1=="last_run"{print $2}' "$T/14/state" 2>/dev/null)
W14=$(grep -c 'WARN\] 옛 런 4200' "$T/14/log"); N14=$(grep -c '옛 런 4200' "$T/14/notify" 2>/dev/null || echo 0); HL14=$(grep -c 'dst-build.sh --list 4200' "$T/14/calls")
if [ "$RC14" -eq 0 ] && [ "$SLR14" = "4280" ] && [ "$W14" -eq 2 ] && [ "${N14:-0}" -eq 1 ] && [ "$HL14" -eq 0 ]; then R="$R
CHK old_run_warn_notify_once=1"; else R="$R
CHK old_run_warn_notify_once=0"; echo "[13b] 진단 : rc=$RC14 last_run=[$SLR14] warn=$W14 notify=$N14 heal=$HL14"; cat "$T/14/log"; cat "$T/14/notify" 2>/dev/null; fi

# ==== [15] 런별 지표가 강한 veto DST 를 읽는다 (metrics_dst_subdir=dst_m2, 2026-09-15) : mode-2 빌드는 발행을 막는 단계,
#           legacy 대조(--verify-runs / --verify) 는 건너뛴다. 빌드가 실패하면 exit 1 + 알림 ===
mkdir -p "$T/15/tsv" "$T/15/mon"; mk_fake_mon "$T/15/mon"; seed_pngs "$T/15/tsv"
mkrun "$T/15/RAW" 004280 3 3
mkparams "$T/15/params" "$T/15/tsv" 4280 0; sed -i 's/metrics_source = legacy/metrics_source = dst/' "$T/15/params"
printf 'dst_subdir = dst_m2   # daily\nmetrics_dst_subdir = dst_m2\n' > "$T/15/cuts"
run15() { WEBSUMMARY_ROOTS="$T/15/RAW" WEBSUMMARY_LOCK="$T/15/.lock" WEBSUMMARY_STATE="$T/15/state" WEBSUMMARY_LOG="$T/15/log" \
   WEBSUMMARY_MON_DIR="$T/15/mon" WEBSUMMARY_NOTIFY="$T/15/mon/notify.sh" WEBSUMMARY_FAILSTATE="$T/15/failstate" WEBSUMMARY_MONITORCUTS="$T/15/cuts" \
   WS_TEST_CALLS="$T/15/calls" WS_TEST_NOTIFY="$T/15/notify" WS_TEST_VERIFY_RUNS_RC=1 WS_TEST_VERIFY_RC=1 "$@" "$SUT" --params "$T/15/params" >/dev/null 2>&1; }
run15 env; RC15=$?
SLR15=$(awk -F= '$1=="last_run"{print $2}' "$T/15/state" 2>/dev/null)
M15=$(grep -c 'dst-build.sh --list 4280 --muon-mode 2' "$T/15/calls"); V15=$(grep -c -- '--verify' "$T/15/calls"); S15=$(grep -c '\[SKIP\] metrics-verify' "$T/15/log")
MB15=$(grep -c 'metrics.sh --list 4280' "$T/15/calls")
if [ "$RC15" -eq 0 ] && [ "$SLR15" = "4280" ] && [ "$M15" -eq 1 ] && [ "$V15" -eq 0 ] && [ "$S15" -eq 1 ] && [ "$MB15" -eq 1 ]; then R="$R
CHK metrics_dst_m2_skips_verify=1"; else R="$R
CHK metrics_dst_m2_skips_verify=0"; echo "[15] 진단 : rc=$RC15 last_run=[$SLR15] m2build=$M15 verify=$V15 skip=$S15 metrics=$MB15"; cat "$T/15/log"; fi
rm -f "$T/15/state" "$T/15/calls" "$T/15/log" "$T/15/notify" "$T/15/failstate"
run15 env WS_TEST_DSTM_RC=3; RC15b=$?
SLR15b=$(awk -F= '$1=="last_run"{print $2}' "$T/15/state" 2>/dev/null); MB15b=$(grep -c 'metrics.sh --list' "$T/15/calls"); N15b=$(grep -c dst-build-m2 "$T/15/notify" 2>/dev/null || echo 0)
if [ "$RC15b" -ne 0 ] && [ -z "$SLR15b" ] && [ "$MB15b" -eq 0 ] && [ "${N15b:-0}" -ge 1 ]; then R="$R
CHK metrics_dst_m2_build_fail_blocks=1"; else R="$R
CHK metrics_dst_m2_build_fail_blocks=0"; echo "[15b] 진단 : rc=$RC15b last_run=[$SLR15b] metrics=$MB15b notify=$N15b"; cat "$T/15/log"; cat "$T/15/notify" 2>/dev/null; fi

# ==== [16] 드라이브 그림 교체 실패는 발행을 막지 않는다 (2026-10-10, §11.212) ====
#     publish_google.py 가 rc=0 + '[WARN] drive N/M 교체 실패' 를 내는 상황.
#     보는 것 : exit 0 · last_run 전진 · 로그에 WARN 한 줄 · 책임자 알림은
#     두 회차에 걸쳐 딱 한 번. metrics_source=dst 로 두고 metrics --verify(전체)가
#     통과하게 해서 그 갈래가 매 회차 $FAILSTATE.warn 을 지우는데도 드라이브
#     경고가 다시 울리지 않는지(상태 파일이 따로인지) 함께 본다 -- 같은 파일을
#     썼으면 매시 메일이 다시 나갔을 것이다. 끝으로 경고가 사라진 회차에서
#     $FAILSTATE.drive 가 치워져 다음 재발 때 다시 알릴 수 있는지도 본다.
mkdir -p "$T/16/tsv" "$T/16/mon"; mk_fake_mon "$T/16/mon"; seed_pngs "$T/16/tsv"
mkrun "$T/16/RAW" 004346 3 3
mkparams "$T/16/params" "$T/16/tsv" 4346 1; sed -i 's/metrics_source = legacy/metrics_source = dst/' "$T/16/params"
#  운영 로그(2026-10-10 01:35) 의 문구를 그대로 쓴다 -- 개수와 이름이 실제 그 회차의 것이다
DW16='[WARN] drive 20/20 교체 실패 (로컬 png 없음 20 : bg_trend_accidental.png, bg_trend_fastn.png, bg_trend_lihe.png …)'
run16() { WEBSUMMARY_ROOTS="$T/16/RAW" WEBSUMMARY_LOCK="$T/16/.lock" WEBSUMMARY_STATE="$T/16/state" WEBSUMMARY_LOG="$T/16/log" \
   WEBSUMMARY_MON_DIR="$T/16/mon" WEBSUMMARY_NOTIFY="$T/16/mon/notify.sh" WEBSUMMARY_FAILSTATE="$T/16/failstate" \
   WS_TEST_CALLS="$T/16/calls" WS_TEST_NOTIFY="$T/16/notify" WS_TEST_PUBLISH_OUT="$1" \
   "$SUT" --params "$T/16/params" >/dev/null 2>&1; }
run16 "$DW16"; RC16=$?; rm -f "$T/16/state"; run16 "$DW16"; RC16b=$?
SLR16=$(awk -F= '$1=="last_run"{print $2}' "$T/16/state" 2>/dev/null)
W16=$(grep -c 'WARN\] publish : \[WARN\] drive 20/20' "$T/16/log")
N16=$(grep -c '드라이브 그림 교체' "$T/16/notify" 2>/dev/null || echo 0)
DF16=$([ -e "$T/16/failstate.drive" ] && echo yes || echo no)
#  세 번째 회차 -- 이번엔 경고가 없다. [OK ] publish 로 끝나고 상태 파일이 치워져야 한다
rm -f "$T/16/state"; run16 ""; RC16c=$?
OK16=$(grep -c 'OK  \] publish' "$T/16/log"); DF16c=$([ -e "$T/16/failstate.drive" ] && echo yes || echo no)
if [ "$RC16" -eq 0 ] && [ "$RC16b" -eq 0 ] && [ "$RC16c" -eq 0 ] && [ "$SLR16" = "4346" ] \
   && [ "$W16" -eq 2 ] && [ "${N16:-0}" -eq 1 ] && [ "$DF16" = yes ] \
   && [ "$OK16" -eq 1 ] && [ "$DF16c" = no ]; then
   R="$R
CHK drive_warn_no_block_notify_once=1"
else
   R="$R
CHK drive_warn_no_block_notify_once=0"
   echo "[16] 진단 : rc=$RC16/$RC16b/$RC16c last_run=[$SLR16] warn=$W16 notify=$N16 drivestate=$DF16/$DF16c ok=$OK16"
   cat "$T/16/log"; cat "$T/16/notify" 2>/dev/null
fi

# ==== [17] 환경변수를 안 주면 $NOTIFY 가 실제 실행 파일을 가리킨다 (2026-10-10) ====
#     ★ 다른 모든 검사는 WEBSUMMARY_NOTIFY 를 가짜로 갈아끼운다 -- 그래서 기본값이
#     시험 뒤에 숨어 있었다. 기본값이 $DIR(= tools/monitor) 기준이라
#     tools/monitor/scripts/daq-notify.sh 를 가리켰고, 그런 파일이 없어 [ -x ] 가
#     거짓이 되어 알림이 조용히 지나갔다 : websummary.log 의 '[FAIL] publish' 585 회
#     (2026-09-14 19:09 ~ 10-10 01:35) 동안 /Data/LOG/daq-notify.log 의
#     event=websummary 는 0 건이었다(같은 로그에 sheetlog 153 · rotate 33 · restart 30).
#     --status 가 그 경로를 찍으므로 거기서 본다(읽기 전용, 잠금을 잡지 않는다).
S17=$(WEBSUMMARY_STATE="$T/17/state" WEBSUMMARY_LOG="$T/17/log" WEBSUMMARY_ROOTS="$T/17/RAW" \
      "$SUT" --params "$T/nonexistent.params" --status 2>&1)
NP17=$(printf '%s\n' "$S17" | sed -n 's/^  notify    : \([^ ]*\).*/\1/p')
if [ "$NP17" = "$DIR/scripts/daq-notify.sh" ] && [ -x "$NP17" ] && \
   ! printf '%s\n' "$S17" | grep -qF '실행할 수 없다'; then
   R="$R
CHK notify_default_executable=1"
else
   R="$R
CHK notify_default_executable=0"
   echo "[17] 진단 : notify=[$NP17] (기대 $DIR/scripts/daq-notify.sh, -x 여야 한다)"; printf '%s\n' "$S17"
fi

# ==== [18] publish 도중에 죽어도 [SHEET] 감사 줄은 로그에 남는다 (2026-10-10) ====
#     출력을 $( ) 로 받으면 단계가 끝나야 로그에 붓는다 -- 그 사이 websummary.sh 가
#     SIGTERM 을 받으면 '[SHEET] N 행 추가 + 되대조 통과' 가 사라진다. 이 스크립트의
#     되돌릴 수 없는 유일한 부작용의 감사 흔적이라 그것만은 잃으면 안 된다.
mkdir -p "$T/18/tsv" "$T/18/mon"; mk_fake_mon "$T/18/mon"; seed_pngs "$T/18/tsv"
mkrun "$T/18/RAW" 004346 3 3
mkparams "$T/18/params" "$T/18/tsv" 4346 1
WEBSUMMARY_ROOTS="$T/18/RAW" WEBSUMMARY_LOCK="$T/18/.lock" WEBSUMMARY_STATE="$T/18/state" \
WEBSUMMARY_LOG="$T/18/log" WEBSUMMARY_MON_DIR="$T/18/mon" WEBSUMMARY_NOTIFY="$T/18/mon/notify.sh" \
WEBSUMMARY_FAILSTATE="$T/18/failstate" WS_TEST_CALLS="$T/18/calls" \
WS_TEST_PUBLISH_OUT='[SHEET] 2 행 추가 + 되대조 통과 (백업 /Data_ssd/LOG/websummary/sheet-backup-x.tsv)' \
WS_TEST_PUBLISH_PIDFILE="$T/18/pubpid" WS_TEST_PUBLISH_HANG=20 \
   "$SUT" --params "$T/18/params" >/dev/null 2>&1 &
WS18=$!
I=0; while [ $I -lt 200 ]; do grep -q 'RUN \] publish' "$T/18/log" 2>/dev/null && break; I=$((I+1)); sleep 0.1; done
#  가짜가 SHEET 줄을 찍고 자리를 잡을 틈
I=0; while [ $I -lt 100 ]; do [ -s "$T/18/pubpid" ] && break; I=$((I+1)); sleep 0.1; done
kill -TERM "$WS18" 2>/dev/null; wait "$WS18" 2>/dev/null; RC18=$?
[ -s "$T/18/pubpid" ] && kill -TERM "$(cat "$T/18/pubpid")" 2>/dev/null
SH18=$(grep -c 'SHEET\] 2 행 추가' "$T/18/log" 2>/dev/null || echo 0)
ST18=$([ -e "$T/18/state" ] && echo yes || echo no)
if [ "$SH18" -ge 1 ] && [ "$ST18" = no ]; then
   R="$R
CHK sheet_audit_line_survives_kill=1"
else
   R="$R
CHK sheet_audit_line_survives_kill=0"
   echo "[18] 진단 : sheet줄=$SH18 state=$ST18 rc=$RC18"; cat "$T/18/log"
fi

# ==== [19] 종료코드≠0 과 드라이브 WARN 이 동시에 나면 치명적 쪽이 이긴다 ====
#     시트가 막혔으면 그림이 몇 장 갔는지는 중요하지 않다 -- 막고, $FAILSTATE 로
#     알리고, 상태를 전진시키지 않는다. .drive 경고 파일은 만들지 않는다.
mkdir -p "$T/19/tsv" "$T/19/mon"; mk_fake_mon "$T/19/mon"; seed_pngs "$T/19/tsv"
mkrun "$T/19/RAW" 004346 3 3
mkparams "$T/19/params" "$T/19/tsv" 4346 1
WEBSUMMARY_ROOTS="$T/19/RAW" WEBSUMMARY_LOCK="$T/19/.lock" WEBSUMMARY_STATE="$T/19/state" \
WEBSUMMARY_LOG="$T/19/log" WEBSUMMARY_MON_DIR="$T/19/mon" WEBSUMMARY_NOTIFY="$T/19/mon/notify.sh" \
WEBSUMMARY_FAILSTATE="$T/19/failstate" WS_TEST_CALLS="$T/19/calls" WS_TEST_NOTIFY="$T/19/notify" \
WS_TEST_PUBLISH_RC=1 \
WS_TEST_PUBLISH_OUT='[WARN] drive 20/20 교체 실패 (로컬 png 없음 20 : bg_trend_accidental.png, bg_trend_fastn.png, bg_trend_lihe.png …)' \
   "$SUT" --params "$T/19/params" >/dev/null 2>&1; RC19=$?
FS19=$(cat "$T/19/failstate" 2>/dev/null); DR19=$([ -e "$T/19/failstate.drive" ] && echo yes || echo no)
N19=$(grep -c '시트 쓰기가 실패한 것이다' "$T/19/notify" 2>/dev/null || echo 0)
if [ "$RC19" -ne 0 ] && [ ! -e "$T/19/state" ] && [ "$FS19" = "stage:publish" ] \
   && [ "$DR19" = no ] && [ "${N19:-0}" -eq 1 ]; then
   R="$R
CHK sheet_fail_beats_drive_warn=1"
else
   R="$R
CHK sheet_fail_beats_drive_warn=0"
   echo "[19] 진단 : rc=$RC19 failstate=[$FS19] drive=$DR19 notify=$N19"; cat "$T/19/log"
fi

# ==== [20] 이행기에 개수가 바뀌어도 메일은 한 통 (서명은 사유만, 2026-10-10) ====
#     사람이 그림을 몇 장씩 드라이브에 올리는 동안 '20/20 -> 9/20 -> 7/20' 로 개수가
#     줄어든다. 서명이 WARN 줄 전체였으면 회차마다 다른 서명이 되어 매시 메일이
#     나갔다(리뷰 probe P6 : 세 회차에 2 통). 사유가 같으면 한 통이어야 한다.
mkdir -p "$T/20/tsv" "$T/20/mon"; mk_fake_mon "$T/20/mon"; seed_pngs "$T/20/tsv"
mkrun "$T/20/RAW" 004346 3 3
mkparams "$T/20/params" "$T/20/tsv" 4346 1
run20() { rm -f "$T/20/state"; WEBSUMMARY_ROOTS="$T/20/RAW" WEBSUMMARY_LOCK="$T/20/.lock" \
   WEBSUMMARY_STATE="$T/20/state" WEBSUMMARY_LOG="$T/20/log" WEBSUMMARY_MON_DIR="$T/20/mon" \
   WEBSUMMARY_NOTIFY="$T/20/mon/notify.sh" WEBSUMMARY_FAILSTATE="$T/20/failstate" \
   WS_TEST_CALLS="$T/20/calls" WS_TEST_NOTIFY="$T/20/notify" WS_TEST_PUBLISH_OUT="$1" \
   "$SUT" --params "$T/20/params" >/dev/null 2>&1; }
run20 '[WARN] drive 20/20 교체 실패 (로컬 png 없음 20 : bg_trend_accidental.png, bg_trend_fastn.png, bg_trend_lihe.png …)'
run20 '[WARN] drive 9/20 교체 실패 (로컬 png 없음 9 : bg_trend_fastn.png, bg_trend_lihe.png, bg_trend_psd.png …)'
run20 '[WARN] drive 7/20 교체 실패 (로컬 png 없음 7 : bg_trend_lihe.png, bg_trend_psd.png, rate_trend_rll.png …)'
N20=$(grep -c '드라이브 그림 교체' "$T/20/notify" 2>/dev/null || echo 0)
#  사유가 달라지면(새 문제) 다시 알린다 -- 그것까지 확인한다
run20 '[WARN] drive 2/20 교체 실패 (드라이브가 200 이 아닌 응답을 줬다 2 : bg_trend_psd.png, rate_trend_rll.png)'
N20b=$(grep -c '드라이브 그림 교체' "$T/20/notify" 2>/dev/null || echo 0)
SLR20=$(awk -F= '$1=="last_run"{print $2}' "$T/20/state" 2>/dev/null)
if [ "${N20:-0}" -eq 1 ] && [ "${N20b:-0}" -eq 2 ] && [ "$SLR20" = "4346" ]; then
   R="$R
CHK drive_warn_signature_is_reason_only=1"
else
   R="$R
CHK drive_warn_signature_is_reason_only=0"
   echo "[20] 진단 : 세 회차 notify=$N20 (기대 1), 사유 바뀐 뒤=$N20b (기대 2), last_run=[$SLR20]"
   cat "$T/20/notify" 2>/dev/null
fi

FAILED=0
for k in gate gate_quarantined no_new_quiet dry_run_noop mount_missing lock_contend cron_env \
         publish_fail publish_order runclass_before_html skip_bootfail skip_incomplete_tiny \
         gate_new_runs_notify_once gate_after_ibd old_run_selfheal_no_block old_run_warn_notify_once \
         metrics_dst_m2_skips_verify metrics_dst_m2_build_fail_blocks \
         drive_warn_no_block_notify_once notify_default_executable \
         sheet_audit_line_survives_kill sheet_fail_beats_drive_warn \
         drive_warn_signature_is_reason_only; do
   if echo "$R" | grep -q "CHK $k=1"; then
      :
   else
      echo "FAIL $k"
      FAILED=1
   fi
done
[ "$FAILED" -ne 0 ] && exit 1
echo "PASS websummary (23/23)"
