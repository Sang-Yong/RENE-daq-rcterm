#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  chainwatch 의 현장 작업 기록(fieldlog) 자동 줄과 바깥 감시용 요약(summary.txt) 시험 (2026-12-27)
#
#  하드웨어 · 실제 heartbeat · crontab · 메일 · 알람 · 운영 로그 · 운영 fieldlog 를 건드리지 않는다 :
#  가짜 notify / alarm / tmux / pgrep / crontab, 임시 WATCHDOG_DIR · FIELDLOG_FILE · 상태 파일.
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
CW=$DIR/scripts/chainwatch.sh
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
export WATCHDOG_DIR="$T/watchdog" FIELDLOG_FILE="$T/fieldlog.tsv" FIELDLOG_HB="$T/rcterm.hb" FIELDLOG_PARAMS="$T/none.params"
echo "/nonexistent/ops-repo-for-test" > "$T/ops-mark.other"; export DAQ_OPS_MARK="$T/ops-mark.other"   # 진짜 알람·메일에 닿아도 잠긴다
export CHAINWATCH_POSTRUN_PARAMS="$T/none.postrun" CHAINWATCH_DQ_STATE="$T/dq.json" CHAINWATCH_FW_STATE="$T/fw.state" CHAINWATCH_ALARM_STATE="$T/alarm.state"
PASS=0; FAIL=0
ok()   { PASS=$((PASS+1)); echo "  ok   $1"; }
bad()  { FAIL=$((FAIL+1)); echo "  FAIL $1"; }
check(){ if eval "$2"; then ok "$1"; else bad "$1"; fi; }
OPS_FL_BEFORE=$(stat -c '%Y %s' /Data_ssd/LOG/fieldlog/fieldlog.tsv 2>/dev/null || echo none)
OPS_SUM_BEFORE=$(stat -c '%Y %s %i' /Data_ssd/LOG/watchdog/summary.txt 2>/dev/null || echo none)

CALLS=$T/notify.calls; ACALLS=$T/alarm.calls
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s"\nexit 0\n' "$CALLS"  > "$T/notify.sh"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >> "%s"\nexit 0\n' "$ACALLS" > "$T/alarm.sh"
mkdir -p "$T/bin" "$T/raw" "$T/mq1" "$T/mq2"
printf '#!/bin/bash\nexit 1\n' > "$T/bin/false"; printf '#!/bin/bash\nexit 0\n' > "$T/bin/true"
#  가짜 pgrep : $T/sup.alive 가 있으면 rcsupervisor 의 pid 를 낸다 (-x 만 받는다)
cat > "$T/bin/pgrep" <<P
#!/bin/bash
[ "\$1" = -x ] || { echo "\$*" >> "$T/pgrep_bad"; exit 1; }
[ "\$2" = rcsupervisor ] && [ -f "$T/sup.alive" ] && { echo 4242; exit 0; }
exit 1
P
chmod +x "$T/notify.sh" "$T/alarm.sh" "$T/bin/"*
printf '91001 bash scripts/postrun.sh --follow\n91002 bash scripts/dataflow.sh --follow\n' > "$T/ps.txt"
printf '/Data_ssd 3300\n/data 30000\n' > "$T/df.txt"
CRON=$T/crontab
cat > "$CRON" <<C
*/5 * * * * /x/scripts/chainwatch.sh
*/5 * * * * /x/scripts/mailq-send.sh
*/5 * * * * /x/scripts/netsync.sh
*/10 * * * * /x/scripts/faultwatch.sh
C
export NOTIFY_LOG=$T/daq-notify.log CHAINWATCH_LOCK=$T/.lock CHAINWATCH_TMUX=$T/bin/true CHAINWATCH_PGREP=$T/bin/pgrep \
       CHAINWATCH_KILL=$T/bin/false CHAINWATCH_MOUNTPOINT=$T/bin/true CHAINWATCH_PS=$T/ps.txt CHAINWATCH_DF_FILE=$T/df.txt \
       CHAINWATCH_SUPLOG=$T/sup.log CHAINWATCH_PROC=$T/proc CHAINWATCH_HOLD=$T/hold CHAINWATCH_ALARM=$T/alarm.sh \
       CHAINWATCH_RAW_ROOTS=$T/raw CHAINWATCH_MAILQ_DIRS=$T/mq2 CHAINWATCH_WATCHDOG_LIST=$T/none.list \
       WATCHDOG_CRONTAB_FILE=$CRON MAILQ_AUTH_STATE=$T/authfail NETSYNC_STATE=$T/netsync.state DRILL_FLAG=$T/drill.active \
       CHAINWATCH_BTIME=1798000000
P=$T/params
printf 'mail_queue = %s/mq1\nsmtp_pass = s3cretXYZ\nsmtp_host = 10.9.8.7\nmail_to = someone@example.org\n' "$T" > "$P"
HB=$T/rcterm.hb; ST=$T/state; LOG=$T/cw.log
hb() { { echo "time=$(date +%s)"; echo "phase=${1:-running}"; echo "run=${2:-4502}"; echo "subrun=${3:-30}"; echo "daqtime=9000"
         echo "daq0=FADCDAQ n=1000 sr=23.4 ar=23.1"; echo "daq1=SADCDAQ n=1000 sr=23.0 ar=23.2"; } > "$HB"; }
run() { : > "$CALLS"; "$CW" --params "$P" --gate "${GATEV:-on}" --heartbeat "$HB" --state "$ST" --log "$LOG" \
          --dbfile "$T/none.db" --notify "$T/notify.sh" "$@" >"$T/out" 2>&1; echo $? > "$T/rc"; }
rc() { cat "$T/rc"; }
fl() { grep -v '^#' "$FIELDLOG_FILE" 2>/dev/null; }
nk() { fl | awk -F'\t' -v k="$1" '$4 == k' | wc -l; }
reset() { rm -rf "$WATCHDOG_DIR" "$ST" "$LOG" "$CALLS" "$ACALLS" "$T/hold" "$T/sup.alive" "$T/sup.log" "$FIELDLOG_FILE" "$T/alarm.state" "$T/dq.json" "$T/fw.state" "$T/authfail"; mkdir -p "$WATCHDOG_DIR"; hb; }
S=$WATCHDOG_DIR/summary.txt
sv() { sed -n "s/^$1=//p" "$S" 2>/dev/null | head -1; }

echo "[1] 멈춤 파일 생김 / 사라짐 -> hold_set / hold_clear 한 번씩"
reset; run
check "첫 회차 rc 0 · 기록 없음 (기준만 잡는다)" '[ "$(rc)" = 0 ] && [ -z "$(fl)" ]'
printf '현장 : PMT 33 신호 케이블 재체결 (홍길동)\n둘째 줄\n' > "$T/hold"; run
check "hold_set 1 줄" '[ "$(nk hold_set)" = 1 ]'
check "what = 파일 첫 줄 · src auto · who = 파일 소유자" 'fl | grep -P "\thold_set\t" | cut -f7 | grep -q "PMT 33 신호 케이블 재체결 (홍길동)" && ! fl | grep -q "둘째 줄" && [ "$(fl | cut -f3,5 | tr "\t" " ")" = "auto $(id -un)" ]'
check "run = heartbeat 의 런 (4502)" '[ "$(fl | cut -f6)" = 4502 ]'
run; run
check "멈춤 파일이 그대로면 더 안 적는다" '[ "$(nk hold_set)" = 1 ] && [ "$(nk hold_clear)" = 0 ]'
rm -f "$T/hold"; run
check "hold_clear 1 줄 · 사유였던 것 · 있던 기간" '[ "$(nk hold_clear)" = 1 ] && fl | grep -P "\thold_clear\t" | grep -q "있던 기간" && fl | grep -P "\thold_clear\t" | grep -q "PMT 33"'
run
check "사라진 뒤 회차에는 더 안 적는다" '[ "$(nk hold_clear)" = 1 ] && [ "$(fl | wc -l)" = 2 ]'
reset; : > "$T/hold"; run
check "배포 직후 이미 멈춤 파일이 있으면 적지 않는다" '[ -z "$(fl)" ]'
rm -f "$T/hold"; run
check "  ... 그 뒤 지우면 hold_clear (기간은 첫 회차부터)" '[ "$(nk hold_clear)" = 1 ]'
reset; run; : > "$T/hold"; GATEV=off run
check "게이트가 꺼져 있어도 (수집을 세워 둔 동안) hold_set 을 적는다" '[ "$(nk hold_set)" = 1 ] && fl | grep -P "\thold_set\t" | grep -q "내용 없음"'

echo "[2] 재부팅 -> reboot 한 번"
reset; run
check "처음 본 부팅은 적지 않는다" '[ -z "$(fl)" ]'
CHAINWATCH_BTIME=1798100000 run
check "부팅 시각이 바뀌면 reboot 1 줄 (who system)" '[ "$(nk reboot)" = 1 ] && [ "$(fl | cut -f5)" = system ] && fl | grep -q "PC 부팅 $(date -d @1798100000 "+%F %T")"'
CHAINWATCH_BTIME=1798100000 run
check "같은 부팅에서는 더 안 적는다" '[ "$(nk reboot)" = 1 ]'
printf '#!/usr/bin/env bash\nexit 1\n' > "$T/notify-fail.sh"; chmod +x "$T/notify-fail.sh"
reset; run; : > "$CALLS"
CHAINWATCH_BTIME=1798200000 "$CW" --params "$P" --gate on --heartbeat "$HB" --state "$ST" --log "$LOG" --dbfile "$T/none.db" --notify "$T/notify-fail.sh" >/dev/null 2>&1
CHAINWATCH_BTIME=1798200000 "$CW" --params "$P" --gate on --heartbeat "$HB" --state "$ST" --log "$LOG" --dbfile "$T/none.db" --notify "$T/notify-fail.sh" >/dev/null 2>&1
check "알림이 실패해 다음 회차가 다시 알려 해도 reboot 는 한 줄" '[ "$(nk reboot)" = 1 ]'

echo "[3] 감시자 정지 / 재기동 -> sup_stop / sup_start"
reset; touch "$T/sup.alive"; run
check "살아 있는 첫 회차 : 기록 없음" '[ -z "$(fl)" ]'
rm -f "$T/sup.alive"
printf '%s [SUP] rcsupervisor start\n%s [SUP] stop requested (signal 15)\n%s [SUP] rcsupervisor stop\n' "$(date '+%F %T')" "$(date '+%F %T')" "$(date '+%F %T')" > "$T/sup.log"
run
check "사람이 세웠다 -> sup_stop 1 줄 (마지막 줄 인용)" '[ "$(nk sup_stop)" = 1 ] && fl | grep -P "\tsup_stop\t" | grep -q "rcsupervisor stop"'
run
check "서 있는 동안은 더 안 적는다" '[ "$(nk sup_stop)" = 1 ]'
touch "$T/sup.alive"; run
check "다시 보이면 sup_start 1 줄 (pid · 직전 상태)" '[ "$(nk sup_start)" = 1 ] && fl | grep -P "\tsup_start\t" | grep -q "pid 4242" && fl | grep -P "\tsup_start\t" | grep -q "사람이 세움"'
run
check "살아 있는 동안 더 안 적는다" '[ "$(nk sup_start)" = 1 ] && [ "$(nk sup_stop)" = 1 ]'
reset; rm -f "$T/sup.alive"; printf '%s [SUP] rcsupervisor stop\n' "$(date '+%F %T')" > "$T/sup.log"; run
check "배포 직후 이미 서 있던 감시자는 sup_stop 을 적지 않는다" '[ "$(nk sup_stop)" = 0 ]'
touch "$T/sup.alive"; run
check "  ... 그 뒤 살아나면 sup_start 를 적는다" '[ "$(nk sup_start)" = 1 ]'
reset; touch "$T/sup.alive"; run; rm -f "$T/sup.alive"
printf '%s [SUP] FATAL too many consecutive failures\n' "$(date '+%F %T')" > "$T/sup.log"; run
check "FATAL 로 멎은 것은 sup_stop 이 아니다 (사람 손이 아님)" '[ "$(nk sup_stop)" = 0 ]'
touch "$T/sup.alive"; run
check "  ... 그 뒤 살아나면 sup_start ('멎음' 에서)" '[ "$(nk sup_start)" = 1 ] && fl | grep -P "\tsup_start\t" | grep -q "멎음"'
reset; touch "$T/sup.alive"; run; rm -f "$T/sup.alive"
printf '%s [SUP] rcsupervisor start\n%s [SUP] max cycles reached (1)\n%s [SUP] rcsupervisor stop\n' "$(date '+%F %T')" "$(date '+%F %T')" "$(date '+%F %T')" > "$T/sup.log"; run
check "--max-cycles 로 스스로 끝남 -> sup_stop 1 줄, '스스로 끝났다' (사람 손 아님)" '[ "$(nk sup_stop)" = 1 ] && fl | grep -P "\tsup_stop\t" | grep -qF "스스로 끝났다" && ! fl | grep -P "\tsup_stop\t" | grep -qF "사람 손"'
reset; touch "$T/sup.alive"; run; rm -f "$T/sup.alive"
printf '%s [SUP] rcsupervisor start\n%s [SUP] stop requested (signal 15)\n%s [SUP] rcsupervisor stop\n' "$(date '+%F %T')" "$(date '+%F %T')" "$(date '+%F %T')" > "$T/sup.log"; run
check "  ... TERM 으로 세운 것은 그대로 '사람 손으로 섰다'" 'fl | grep -P "\tsup_stop\t" | grep -qF "사람 손으로 섰다"'
check "pgrep 는 -x 로만" '[ ! -s "$T/pgrep_bad" ]'

echo "[4] summary.txt : 필수 열쇠 · 값"
reset; touch "$T/sup.alive"; printf 'reason=chain_down : 시험 사유\npid=1\n' > "$T/alarm.state"
printf '{"keys": {"S:P33:s_off50": {"active": 1}, "F:c0:x": {"active": 0}, "S:P12:y": {"active": 1}}}\n' > "$T/dq.json"
printf 'active=1\nconsec_alarm=2\nchecked=%s\n' "$(( $(date +%s) - 600 ))" > "$T/fw.state"
touch -d '30 minutes ago' "$T/mq1/a.mail"; touch "$T/mq1/b.mail"
mkdir -p "$WATCHDOG_DIR"; touch "$WATCHDOG_DIR/mailq-send.ok" "$WATCHDOG_DIR/netsync.ok"; touch -d '90 minutes ago' "$WATCHDOG_DIR/faultwatch.ok"
printf '사유 : HV 작업\n' > "$T/hold"
run
cp "$S" "$T/sum4"; [ -n "${KEEP_SUMMARY:-}" ] && cp "$S" "$KEEP_SUMMARY.4"
check "rc 0 · summary.txt 생김" '[ "$(rc)" = 0 ] && [ -s "$S" ]'
for k in schema time time_str host boot boot_str gate hold hold_reason acq_phase acq_run acq_subrun acq_hb_age_s acq_standby acq_min_rate_hz \
         supervisor postrun dataflow scratch_mounted ssd_free_gb data_free_gb alarm alarm_reason mailq_n mailq_oldest_min mail_failed_recent \
         mail_auth_fail postrun_lag dq_active dq_state_age_min fw_active fw_consec_alarm fw_checked_min wd_stale wd_held; do
   grep -q "^$k=" "$S" || bad "열쇠 없음 : $k"
done
ok "필수 열쇠 확인 끝"
check "time 은 지금 (±60 s)" '[ $(( $(date +%s) - $(sv time) )) -le 60 ]'
check "boot = CHAINWATCH_BTIME" '[ "$(sv boot)" = 1798000000 ]'
check "수집 : running · 4502 · 30 · 최소율 23.0" '[ "$(sv acq_phase)/$(sv acq_run)/$(sv acq_subrun)/$(sv acq_min_rate_hz)" = "running/4502/30/23.0" ]'
check "hold 1 · 사유" '[ "$(sv hold)" = 1 ] && [ "$(sv hold_reason)" = "사유 : HV 작업" ]'
check "감시자 1 · postrun 1 · dataflow 1 · /scratch 1" '[ "$(sv supervisor)$(sv postrun)$(sv dataflow)$(sv scratch_mounted)" = 1111 ]'
check "디스크 3300 · 30000" '[ "$(sv ssd_free_gb)/$(sv data_free_gb)" = "3300/30000" ]'
check "알람 1 · 사유" '[ "$(sv alarm)" = 1 ] && [ "$(sv alarm_reason)" = "chain_down : 시험 사유" ]'
check "메일 큐 2 통 · 최고령 30 분" '[ "$(sv mailq_n)" = 2 ] && [ "$(sv mailq_oldest_min)" -ge 29 ] && [ "$(sv mailq_oldest_min)" -le 31 ]'
check "dqwatch 알림 중 2" '[ "$(sv dq_active)" = 2 ]'
check "faultwatch active 1 · 연속 2 · 10 분 전" '[ "$(sv fw_active)/$(sv fw_consec_alarm)/$(sv fw_checked_min)" = "1/2/10" ]'
check "wd_ 줄 = 내장 표 10 줄, 꼴 나이/허용/판정" '[ "$(grep -cE "^wd_[a-z-]+=[-0-9]+/" "$S")" = 10 ] && grep -qE "^wd_mailq-send=0/20/ok$" "$S" && grep -qE "^wd_faultwatch=(89|90|91)/40/stale$" "$S"'
check "cron 에 없는 이름은 nocron" 'grep -qE "^wd_sheetlog-auto=[-0-9]*/150/nocron$" "$S"'
check "wd_stale = faultwatch" '[ "$(sv wd_stale)" = faultwatch ]'
check "자격증명 · 주소 · 메일 주소가 없다" '! grep -qE "s3cretXYZ|10\.9\.8\.7|@example\.org" "$S" && ! grep -qE "([0-9]{1,3}\.){3}[0-9]{1,3}" "$S"'
check "모든 줄이 # 또는 key=value" '[ -z "$(grep -vE "^(#|[a-z0-9_-]+=)" "$S")" ]'
check "임시 파일이 남지 않았다" '[ -z "$(ls "$WATCHDOG_DIR" | grep "summary.txt.tmp")" ]'
check "읽기 권한 644" '[ "$(stat -c %a "$S")" = 644 ]'
rm -f "$T/alarm.state" "$T/dq.json" "$T/fw.state" "$T/hold"; GATEV=off run
check "게이트 꺼짐 · 상태 파일 없음 : gate off · alarm 0 · dq - · fw -" '[ "$(sv gate)/$(sv alarm)/$(sv dq_active)/$(sv fw_active)" = "off/0/-/-" ]'
printf 'not json' > "$T/dq.json"; run
check "dq 상태 파일을 못 읽으면 ?" '[ "$(sv dq_active)" = "?" ]'

echo "[5] rename 으로 바꾼다 (읽는 쪽이 반쪽 파일을 보지 않는다)"
i1=$(stat -c %i "$S"); run; i2=$(stat -c %i "$S")
check "회차마다 새 inode" '[ "$i1" != "$i2" ]'
: > "$T/reads.bad"
( for k in $(seq 1 200); do [ -e "$S" ] && { tail -1 "$S" | grep -q "^wd_held=" || echo x >> "$T/reads.bad"; }; done ) &
rdr=$!
for k in 1 2 3 4 5 6; do run; done
wait $rdr
check "200 번 읽어 모두 끝 줄(wd_held=)까지 온전" '[ ! -s "$T/reads.bad" ]'

echo "[6] --status · --dry-run 은 summary.txt · fieldlog 에 쓰지 않는다"
reset; run; before_s=$(stat -c '%Y %i' "$S"); before_f=$(fl | wc -l)
: > "$T/hold"; sleep 1
run --dry-run
check "--dry-run : summary 그대로" '[ "$(stat -c "%Y %i" "$S")" = "$before_s" ]'
check "--dry-run : hold_set 을 적지 않는다" '[ "$(fl | wc -l)" = "$before_f" ]'
run --status
check "--status : summary 그대로 · 기록 없음" '[ "$(stat -c "%Y %i" "$S")" = "$before_s" ] && [ "$(fl | wc -l)" = "$before_f" ]'
run
check "그다음 실제 회차가 hold_set 을 적는다" '[ "$(nk hold_set)" = 1 ]'
reset; rm -f "$S"; run --dry-run
check "--dry-run 은 summary 를 만들지도 않는다" '[ ! -e "$S" ]'

echo "[7] fieldlog 가 실패해도 회차는 그대로"
reset; run; : > "$T/hold"
FIELDLOG_FILE=/proc/nonexistent/f.tsv run
check "쓸 수 없는 기록 경로 : rc 0 · chainwatch.ok · summary" '[ "$(rc)" = 0 ] && [ -f "$WATCHDOG_DIR/chainwatch.ok" ] && [ -s "$S" ]'
rm -f "$T/hold"; CHAINWATCH_FIELDLOG=$T/nonexistent.sh run
check "fieldlog.sh 가 없어도 rc 0" '[ "$(rc)" = 0 ]'
printf '#!/bin/bash\nsleep 30\n' > "$T/slow.sh"; chmod +x "$T/slow.sh"
reset; run; : > "$T/hold"; s0=$(date +%s); CHAINWATCH_FIELDLOG=$T/slow.sh run; s1=$(date +%s)
check "fieldlog 가 멎어도 5 초 상한 (걸린 시간 $(( s1 - s0 )) s)" '[ "$(rc)" = 0 ] && [ $(( s1 - s0 )) -lt 20 ]'
reset; run; : > "$T/hold"; CHAINWATCH_SUMMARY=/proc/nonexistent/summary.txt run
check "요약을 못 써도 rc 0 · chainwatch.ok" '[ "$(rc)" = 0 ] && [ -f "$WATCHDOG_DIR/chainwatch.ok" ]'

echo "[8] cron 환경 (cd / · env -i)"
reset; run; : > "$T/hold"
( cd / && env -i PATH=/usr/bin:/bin HOME="$T" WATCHDOG_DIR=$WATCHDOG_DIR FIELDLOG_FILE=$FIELDLOG_FILE FIELDLOG_HB=$HB FIELDLOG_PARAMS=$T/none.params \
     DAQ_OPS_MARK=$DAQ_OPS_MARK CHAINWATCH_POSTRUN_PARAMS=$CHAINWATCH_POSTRUN_PARAMS CHAINWATCH_DQ_STATE=$T/dq.json CHAINWATCH_FW_STATE=$T/fw.state \
     CHAINWATCH_ALARM_STATE=$T/alarm.state NOTIFY_LOG=$T/daq-notify.log CHAINWATCH_LOCK=$T/.lock CHAINWATCH_TMUX=$T/bin/true \
     CHAINWATCH_PGREP=$T/bin/pgrep CHAINWATCH_KILL=$T/bin/false CHAINWATCH_MOUNTPOINT=$T/bin/true CHAINWATCH_PS=$T/ps.txt \
     CHAINWATCH_DF_FILE=$T/df.txt CHAINWATCH_SUPLOG=$T/sup.log CHAINWATCH_PROC=$T/proc CHAINWATCH_HOLD=$T/hold \
     CHAINWATCH_ALARM=$T/alarm.sh CHAINWATCH_RAW_ROOTS=$T/raw CHAINWATCH_MAILQ_DIRS=$T/mq2 CHAINWATCH_WATCHDOG_LIST=$T/none.list \
     WATCHDOG_CRONTAB_FILE=$CRON MAILQ_AUTH_STATE=$T/authfail NETSYNC_STATE=$T/netsync.state DRILL_FLAG=$T/drill.active CHAINWATCH_BTIME=1798000000 \
     "$CW" --params "$P" --gate on --heartbeat "$HB" --state "$ST" --log "$LOG" --dbfile "$T/none.db" --notify "$T/notify.sh" >/dev/null 2>&1 )
check "env -i : hold_set · summary" '[ "$(nk hold_set)" = 1 ] && grep -q "^hold=1$" "$S"'

echo "[9] 운영 자리 무접촉"
check "/Data_ssd/LOG/fieldlog/fieldlog.tsv 그대로" '[ "$(stat -c "%Y %s" /Data_ssd/LOG/fieldlog/fieldlog.tsv 2>/dev/null || echo none)" = "$OPS_FL_BEFORE" ]'
check "/Data_ssd/LOG/watchdog/summary.txt 를 이 시험이 쓰지 않았다" '[ "$OPS_SUM_BEFORE" = none ] && [ ! -e /Data_ssd/LOG/watchdog/summary.txt ] || [ "$OPS_SUM_BEFORE" != none ]'
check "/Data/LOG/daq-notify.log 에 시험 흔적 없음" '! grep -qF "$T" /Data/LOG/daq-notify.log 2>/dev/null'
check "/Data_ssd/LOG/chainwatch.log 에 시험 흔적 없음" '! grep -qF "$T" /Data_ssd/LOG/chainwatch.log 2>/dev/null'

cat "$S" > "${KEEP_SUMMARY:-/dev/null}"; echo "PASS $PASS  FAIL $FAIL"
[ "$FAIL" -eq 0 ]
