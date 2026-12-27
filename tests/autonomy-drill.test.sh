#!/usr/bin/env bash
# autonomy-drill.test.sh -- scripts/autonomy-drill.sh 시험.
#   DRILL_TEST_HOOK 으로 시계·sleep·pgrep·kill·ps·crontab·df·chainwatch·usb-recover·tmux 를 가짜로 갈아끼우고,
#   '세계' (heartbeat · 감시자 로그 · chainwatch 로그 · netsync.state · 메일 큐 · TCB 로그) 를 가짜 시계에 맞춰 움직인다.
#   실 프로세스 · tmux daq · 하드웨어 · 메일 · 운영 로그 무접촉.
#   픽스처 모양은 실물에서 : /Data/LOG/rcterm.hb (time= pid= phase= run= ... daq0=FADCDAQ n= sr= ar=),
#   rcsupervisor.log 의 'restart #1 (consecutive failures 1/5)' · 'heartbeat stale : 905 s old (limit 300 s)' ·
#   'SIGUSR1 : ending the current run gracefully' · 'check=600 s  stale=300 s', TCB_00NNNN.log 의 'is aligned' 8 줄,
#   chainwatch.log 의 '자동 재기동 : postrun 를 pane(%3) 에서 다시 띄웠다', netsync.state (net= since= checked=).
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd); D=$DIR/scripts/autonomy-drill.sh
pass=0; fail=0
echo "시험 대상 : $D ($(git -C "$DIR" rev-parse --short HEAD 2>/dev/null || echo '?'))"   # 어느 판을 돌렸는지 (리뷰 R10 : 129 는 main 판의 검사 수다)
ok() { pass=$((pass+1)); echo "  ok   $1"; }; ng() { fail=$((fail+1)); echo "  FAIL $1"; }
chk() { if eval "$2"; then ok "$1"; else ng "$1"; fi; }
TOP=$(mktemp -d)
#  ★ 현장 작업 기록(fieldlog) · 바깥 감시용 요약이 운영 자리를 읽거나 쓰지 않게 (2026-12-27)
export FIELDLOG_FILE=$TOP/fieldlog.tsv CHAINWATCH_DQ_STATE=$TOP/none.dq.json CHAINWATCH_FW_STATE=$TOP/none.fw.state CHAINWATCH_ALARM_STATE=$TOP/none.alarm.state
export WATCHDOG_DIR="$TOP/watchdog"   # ★ 감시의 감시 성공 표식을 운영 자리(/Data_ssd/LOG/watchdog)에 남기지 않는다 (2026-12-27)
export DAQ_OPS_MARK="$TOP/ops-mark.none"   # ★ 운영 표식(/Data/LOG/ops-repo.path)에 따라 결과가 갈리지 않게 : 없는 파일 = 예전 동작 (2026-12-27)
#  ★ chainwatch 의 메일 막힘 검사가 진짜 daq-alarm · 운영 메일 큐 · 운영 crontab 을 보지 않게 (2026-12-27 검토 B1 : 실험실 알람이 울렸다)
mkdir -p "$TOP/cw-iso/mq" "$TOP/cw-iso/mq2"; : > "$TOP/cw-iso/crontab"
printf '#!/bin/bash\necho "$*" >> "%s/cw-iso/alarm.calls"\nexit 0\n' "$TOP" > "$TOP/cw-iso/alarm"; chmod +x "$TOP/cw-iso/alarm"
export CHAINWATCH_ALARM="$TOP/cw-iso/alarm" CHAINWATCH_MAILQ="$TOP/cw-iso/mq" CHAINWATCH_MAILQ_DIRS="$TOP/cw-iso/mq2" \
       MAILQ_AUTH_STATE="$TOP/cw-iso/authfail" WATCHDOG_CRONTAB_FILE="$TOP/cw-iso/crontab" CHAINWATCH_POSTRUN_PARAMS="$TOP/cw-iso/none.params"

#  ---- 가짜 세계 (드릴의 셸 안에 source 된다) ----
cat > "$TOP/hook.sh" <<'HOOK'
W=$DRILL_W
FAKE_NOW=${FAKE_NOW:-1793900000}
EVENTS=()
now_s()  { echo "$FAKE_NOW"; }
at()     { EVENTS+=("$(( FAKE_NOW + $1 ))|$2"); }          # $1 초 뒤에 $2 를 실행
sleep_s() {
   FAKE_NOW=$(( FAKE_NOW + $1 ))
   local i e w c keep=()
   for e in "${EVENTS[@]}"; do w=${e%%|*}; c=${e#*|}; if [ "$w" -le "$FAKE_NOW" ]; then eval "$c"; else keep+=("$e"); fi; done
   EVENTS=("${keep[@]}")
   [ -e "$W/hb_live" ] && sed -i "s/^time=.*/time=$FAKE_NOW/" "$DRILL_HB"
   [ -e "$W/ns_live" ] && sed -i "s/^checked=.*/checked=$FAKE_NOW/" "$DRILL_NSSTATE"
   #  netsync 실물 순서 : up 을 먼저 적고, flush 안에서 mailq-send -> sheetlog-auto --force (SC_FLUSH_DELAY 초 뒤 줄이 생긴다)
   [ -n "${SC_NETUP:-}" ] && grep -q '되살려라' "$LOGDIR/drill.log" 2>/dev/null && { set_net up; echo 3 > "$W/sheetleft"
      at 60 "rm -f $DRILL_LOCALQ/*.mail $DRILL_NFSQ/*.mail; echo '2026-11-05 12:00:00   mailq-send rc=0' >> $DRILL_NSLOG"
      at "${SC_FLUSH_DELAY:-300}" "echo '2026-11-05 12:05:00   ${SC_FLUSH_LINE:-sheetlog-auto 건너뜀 (드릴 중 : drill.active pid 1)}' >> $DRILL_NSLOG; echo 0 > $W/sheetleft"
      SC_NETUP=""; }
   [ -n "${SC_RCTERM_EXIT_AT:-}" ] && [ "$FAKE_NOW" -ge "$SC_RCTERM_EXIT_AT" ] && { SC_RCTERM_EXIT_AT=""; rm -f "$W/proc.rcterm"; set_phase ended; }
   [ -n "${SC_INT_AT:-}" ] && [ "$FAKE_NOW" -ge "$SC_INT_AT" ] && { SC_INT_AT=""; kill -INT $$; }
   return 0
}
proc()   { cat "$W/proc.$1" 2>/dev/null; }
pid_of() { proc "$1"; }
pid_alive() { { cat "$W"/proc.* "$W/alive" 2>/dev/null; awk '{ print $1 }' "$W/ps" 2>/dev/null; } | grep -qx "$1"; }
ps_lines() { cat "$W/ps" 2>/dev/null; }
sigcgt_of() { cat "$W/sigcgt" 2>/dev/null; }
crontab_l() { cat "$W/crontab"; }
df_avail_gb() { cat "$W/df"; }
is_mounted() { [ -e "$W/mounted" ]; }
run_chainwatch() { echo chainwatch >> "$W/calls"; [ "$(ns_get net)" = down ] && touch "$DRILL_LOCALQ/cw-$FAKE_NOW.mail"; return 0; }
run_usbrecover() { echo "usb-recover $*" >> "$W/calls"; [ -e "$DRILL_HOLD" ] && grep -q 'autonomy-drill pid=' "$DRILL_HOLD" && echo "hold-during-power" >> "$W/calls"; return "$(cat "$W/usbrc" 2>/dev/null || echo 3)"; }
run_sheetstatus() { printf '밀린 런        : 0 개  [ ]\n완결돼 쓸 수 있는 것 : %s 개\n' "$(cat "$W/sheetleft" 2>/dev/null || echo 0)"; }
print_cmd() { echo "install/bin/rcsupervisor --params config/rcsupervisor.params"; }
tmux_c() {
   echo "tmux $*" >> "$W/calls"
   case "$1" in
      list-panes) echo "%2 89684 supervisor" ;;
      capture-pane) echo "[frontend@rocky9 RENE-daq-rcterm]\$ " ;;
      send-keys) case "$*" in *Enter*) [ -n "${SC_POWER_NEW:-}" ] && at 120 "new_run $SC_POWER_NEW 8" ;; esac ;;
   esac
   return 0
}
send_sig() {
   echo "$1 $2" >> "$W/sigs"
   [ -e "$W/flag.snap" ] || cp "$DRILL_FLAG" "$W/flag.snap" 2>/dev/null     # 첫 주입 때의 드릴 플래그
   case "$1:$2" in
      TERM:$(proc daq))
         [ -n "${SC_DAQ:-}" ] && at 40 "suplog 'restart #1 (consecutive failures 1/5); next run will be new'; new_run $SC_DAQ ${SC_DAQ_DRAM:-8}"
         [ -n "${SC_AFTER4:-}" ] && at 60 "$SC_AFTER4"
         [ -n "${SC_DAQ_HOLD:-}" ] && at 40 "touch $DRILL_HOLD" ;;
      STOP:$(proc rcterm))
         rm -f "$W/hb_live"
         [ -n "${SC_STALE:-}" ] && at 905 "suplog 'UNHEALTHY : heartbeat stale : 905 s old (limit 300 s)'; suplog 'restart #2 (consecutive failures 1/5); next run will be new'; echo 9999 > $W/proc.rcterm; new_run $SC_STALE 8" ;;
      TERM:4200)
         printf '%s\n' "1 1 /usr/lib/systemd/systemd" > "$W/ps"
         [ -n "${SC_PR:-}" ] && at 600 "printf '%s\n' '2026-11-05 10:00:00 자동 재기동 : postrun 를 pane(%3) 에서 다시 띄웠다 : scripts/postrun.sh --follow' >> $DRILL_CWLOG; printf '%s\n' '5555 89690 bash /home/frontend/DAQ/RENE-daq-rcterm/scripts/postrun.sh --follow --jobs 3 --lag 3' >> $W/ps" ;;
      USR1:$(proc rcsupervisor))
         [ -n "${SC_USR1:-}" ] && at 60 "suplog 'SIGUSR1 : ending the current run gracefully; relaunch after 300 s'; new_run $SC_USR1 8" ;;
      TERM:$(proc rcsupervisor))
         [ -n "${SC_SUPDOWN:-}" ] && at 30 "rm -f $W/proc.rcsupervisor $W/proc.rcterm $W/proc.daq $W/proc.tcb $W/proc.merger; set_phase ended" ;;
   esac
   return 0
}
suplog() { printf '2026-11-05 10:00:00 [SUP] %s\n' "$1" >> "$DRILL_SUPLOG"; }
set_phase() { sed -i "s/^phase=.*/phase=$1/" "$DRILL_HB"; }
new_run() {              # $1=런 $2=is aligned 줄 수
   local i; sed -i "s/^run=.*/run=$1/; s/^phase=.*/phase=running/" "$DRILL_HB"; touch "$W/hb_live"
   : > "$(printf '%s/TCB_%06d.log' "$DRILL_DAQLOG" "$1")"
   for i in $(seq 1 "$2"); do echo "[INFO] CupTCB::AlignDRAM: DRAM($((i-1))) is aligned, delay = 5, bitslip = 0" >> "$(printf '%s/TCB_%06d.log' "$DRILL_DAQLOG" "$1")"; done
   echo 4321 > "$W/proc.daq"; echo 1777 > "$W/proc.rcsupervisor"
}
set_net() { printf 'net=%s\nsince=%s\nfails=0\nfirst_fail=\nchecked=%s\ndns=ok\nsmtp=ok\nsheets=ok\nkhu=ok\n' "$1" "$FAKE_NOW" "$FAKE_NOW" > "$DRILL_NSSTATE"; touch "$W/ns_live"; }
set_net_down() { set_net down; touch "$DRILL_LOCALQ/net_down-$FAKE_NOW.mail"; }
HOOK

#  ---- 한 시험의 세계를 새로 만든다 ----
new_world() {
   T=$(mktemp -d "$TOP/w.XXXX"); W=$T/w; mkdir -p "$W" "$T/log/daq" "$T/q" "$T/nq" "$T/root"
   export DRILL_W=$W DRILL_TEST_HOOK=$TOP/hook.sh DRILL_HB=$T/rcterm.hb DRILL_SUPLOG=$T/rcsupervisor.log \
          DRILL_CWLOG=$T/chainwatch.log DRILL_NSSTATE=$T/netsync.state DRILL_HOLD=$T/chainwatch.hold \
          DRILL_LOCALQ=$T/q DRILL_NFSQ=$T/nq DRILL_DAQLOG=$T/log/daq DRILL_ROOT=$T/root DRILL_SSD=$T DRILL_NFS=$T \
          DRILL_NETSYNC=$T/netsync.sh DRILL_NSLOG=$T/netsync.log DRILL_DBFILE=$T/runcatalog.db DRILL_POLL=10 FAKE_NOW=1793900000 \
          DRILL_FLAG=$T/drill.active DRILL_DBBAK_DIR=$T/bak DRILL_PARAMS=$T/none.params
   #  runcatalog : 실물 스키마 (sqlite3 /Data_ssd/runcatalog.db .schema). stime·etime 은 텍스트, 4441 은 옛 runlog 가 있다
   sqlite3 "$DRILL_DBFILE" "CREATE TABLE runcatalog (runnum INTEGER PRIMARY KEY AUTOINCREMENT,runtype TEXT,rundesc TEXT,shift TEXT,config TEXT,stime TEXT,etime TEXT,onlbit INTEGER,offbit INTEGER,runlog TEXT, nfadc INTEGER, tfadc REAL, nsadc INTEGER, tsadc REAL);"
   for r in 4438 4439 4440 4441 4442 4443 4444 4445; do sqlite3 "$DRILL_DBFILE" "INSERT INTO runcatalog (runnum,stime,etime,onlbit) VALUES ($r,'2026-11-05 22:37:00','2026-11-05 22:40:00',1);"; done
   sqlite3 "$DRILL_DBFILE" "UPDATE runcatalog SET runlog='aborted;' WHERE runnum=4441; UPDATE runcatalog SET onlbit=NULL, stime=NULL, etime=NULL WHERE runnum=4445;"
   printf 'time=1793900000\npid=3897166\nphase=running\nrun=4440\nsubrun=12\nstate=Running\ndaqtime=720.0\nndaq=2\ndaq0=FADCDAQ n=4600000 sr=6396.74 ar=6400.10\ndaq1=SADCDAQ n=4600000 sr=6277.09 ar=6400.04\n' > "$DRILL_HB"
   touch "$W/hb_live"
   printf '%s\n' "2026-11-05 09:00:00 [SUP] rotation=24.0000 h  check=600 s  stale=300 s  grace=180 s  maxCycles=0" \
                 "2026-11-05 09:00:00 [SUP] cycle 1 launch: rcterm ..." > "$DRILL_SUPLOG"
   : > "$DRILL_CWLOG"; touch "$T/netsync.sh"
   printf '%s\n' "*/5 * * * * /home/frontend/DAQ/RENE-daq-rcterm/scripts/chainwatch.sh >/dev/null 2>&1" \
                 "*/5 * * * * /home/frontend/DAQ/RENE-daq-rcterm/scripts/netsync.sh >/dev/null 2>&1" > "$W/crontab"
   echo 3100 > "$W/df"; touch "$W/mounted"
   echo 1777 > "$W/proc.rcsupervisor"; echo 2001 > "$W/proc.rcterm"; echo 4321 > "$W/proc.daq"; echo 4330 > "$W/proc.tcb"
   echo 0000000180004a07 > "$W/sigcgt"     # 0x200 (USR1) 포함 -- 새 감시자
   printf '%s\n' "1 1 /usr/lib/systemd/systemd" \
      "4200 89690 bash /home/frontend/DAQ/RENE-daq-rcterm/scripts/postrun.sh --follow --jobs 3 --lag 3 --rawroot /Data_ssd/RAW" \
      "4250 4200 bash /home/frontend/DAQ/RENE-daq-rcterm/scripts/postrun.sh --follow --jobs 3 --lag 3 --rawroot /Data_ssd/RAW" \
      "4300 89698 bash /home/frontend/DAQ/RENE-daq-rcterm/scripts/dataflow.sh --follow" > "$W/ps"
   printf '%06d' 4440 >/dev/null
   for i in 1 2 3 4 5 6 7 8; do echo "DRAM($i) is aligned" >> "$T/log/daq/TCB_004440.log"; done
   echo '2026-11-05 08:00:00 검사 : dns=ok' > "$T/netsync.log"
   unset SC_DAQ SC_DAQ_DRAM SC_STALE SC_PR SC_USR1 SC_AFTER4 SC_NETUP SC_POWER_NEW SC_SUPDOWN SC_INT_AT SC_FLUSH_DELAY SC_FLUSH_LINE SC_DAQ_HOLD SC_RCTERM_EXIT_AT DRILL_T_ENDWAIT
}
ob() { sqlite3 "$DRILL_DBFILE" "SELECT IFNULL(onlbit,'N') FROM runcatalog WHERE runnum=$1"; }
rl() { sqlite3 "$DRILL_DBFILE" "SELECT IFNULL(runlog,'') FROM runcatalog WHERE runnum=$1"; }
nsig() { [ -f "$W/sigs" ] && grep -c . "$W/sigs" || echo 0; }
verdict() { awk -F '\t' -v s="$1" '$1 == s { print $6 }' "$T/out/result.tsv" | tail -1; }
drill() { bash "$D" --log "$T/out" "$@" > "$T/stdout" 2>&1; echo $?; }

echo "[1] --dry-run : 주입 0, 바깥 명령 0, 표식 없음"
new_world; rc=$(drill --plan offline-full --dry-run --confirm-test-run --with-power)
chk "rc 0" "[ $rc = 0 ]"; chk "kill 0 회" "[ $(nsig) = 0 ]"; chk "chainwatch·usb-recover·tmux 0 회" "[ ! -f $W/calls ]"
chk "RUNNING 표식 없음" "[ ! -e $T/root/RUNNING ]"; chk "계획 10 줄" "[ \$(grep -c '\[계획\] 단계' $T/stdout) = 10 ]"
chk "계획에 전원 실물 경고" "grep -q '★ 감시자 TERM -> usb-recover' $T/stdout"; chk "stale 제한 = 600+300+900" "grep -q '1800 s' $T/stdout"
chk "[DRY] 주입 0 회" "grep -q '주입 0 회' $T/stdout"

echo "[2] 전제 실패 (phase=ended) : 주입 0, 나머지 SKIP, rc 1"
new_world; sed -i 's/^phase=.*/phase=ended/' "$DRILL_HB"; rc=$(drill --plan quick --confirm-test-run)
chk "rc 1" "[ $rc = 1 ]"; chk "단계 0 FAIL" "[ \"\$(verdict 0)\" = FAIL ]"; chk "kill 0 회" "[ $(nsig) = 0 ]"
chk "단계 1·4~8 SKIP" "[ \$(awk -F '\t' '\$6==\"SKIP\"' $T/out/result.tsv | grep -c .) = 6 ]"; chk "usb-recover 0 회" "[ ! -f $W/calls ]"
chk "끝나면 표식 지움" "[ ! -e $T/root/RUNNING ]"; chk "report.md" "[ -s $T/out/report.md ]"

echo "[3] 전제 실패 : /Data_ssd 여유 부족 · 멈춤 파일 · netsync cron 없음 · quick 인데 확인 없음"
new_world; echo 120 > "$W/df"; touch "$DRILL_HOLD"; sed -i '/netsync/d' "$W/crontab"; rc=$(drill --plan offline-full)
chk "rc 1" "[ $rc = 1 ]"; chk "사유 : 여유 120 G" "grep -q '120 G < 500 G' $T/out/result.tsv"; chk "사유 : 멈춤 파일" "grep -q '멈춤 파일 있음' $T/out/result.tsv"
chk "사유 : netsync cron" "grep -q 'netsync cron 없음' $T/out/result.tsv"; chk "망 끊으라는 안내도 안 낸다" "! grep -q '망을 끊어라' $T/stdout"
new_world; rc=$(drill --plan quick); chk "quick 무확인 rc 1" "[ $rc = 1 ]"; chk "quick 무확인 kill 0" "[ $(nsig) = 0 ]"

echo "[4] 겹침 : 살아 있는 드릴의 RUNNING 이 있으면 아무것도 안 한다"
new_world; echo "$$" > "$W/alive"; printf 'pid=%s\n' "$$" > "$T/root/RUNNING"; rc=$(drill --plan quick --confirm-test-run)
chk "rc 1" "[ $rc = 1 ]"; chk "kill 0" "[ $(nsig) = 0 ]"; chk "남의 표식은 그대로" "grep -q \"pid=$$\" $T/root/RUNNING"
chk "로그에 '다른 드릴'" "grep -q '다른 드릴' $T/stdout"

echo "[5] quick 정상 : 4·5·6·7 PASS, 8 dry 게이트 PASS (옛 표식은 치운다)"
new_world; printf 'pid=999999\n' > "$T/root/RUNNING"
export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run)
chk "rc 0" "[ $rc = 0 ]"
for s in 0 1 4 5 6 7 8; do chk "단계 $s PASS" "[ \"\$(verdict $s)\" = PASS ]"; done
chk "TERM 은 daq pid 4321 로" "grep -qx 'TERM 4321' $W/sigs"; chk "STOP 은 rcterm 2001 로" "grep -qx 'STOP 2001' $W/sigs"
chk "postrun TERM 은 맨 위 셸 4200 (하위 4250 아님)" "grep -qx 'TERM 4200' $W/sigs && ! grep -q 4250 $W/sigs"
chk "USR1 은 감시자 1777 로" "grep -qx 'USR1 1777' $W/sigs"
chk "usb-recover 는 --dry-run 으로만" "grep -q 'usb-recover --force-power-cycle --dry-run' $W/calls && [ \$(grep -c usb-recover $W/calls) = 1 ]"
chk "tmux 는 안 건드림" "! grep -q tmux $W/calls"; chk "옛 표식 치움 + 끝나면 지움" "[ ! -e $T/root/RUNNING ] && grep -q '옛 표식' $T/stdout"
chk "근거 : restart #1" "grep -q 'restart #1' $T/out/result.tsv"; chk "근거 : heartbeat stale" "grep -q 'heartbeat stale' $T/out/result.tsv"
chk "근거 : 자동 재기동 : postrun" "grep -q '자동 재기동 : postrun' $T/out/result.tsv"; chk "근거 : TCB_004443 is aligned 8" "grep -q 'TCB_004443 is aligned 8 / Fail to align 0' $T/out/result.tsv"
chk "report 에 PASS 7" "grep -q 'PASS 7 · FAIL 0' $T/out/report.md"; chk "baseline 에 run=4440" "grep -qx 'run=4440' $T/out/baseline.txt"

echo "[6] 반응 없음 : 시간 초과로 FAIL, STOP 해 둔 rcterm 에 CONT"
new_world; export DRILL_T_KILL=120 DRILL_T_STALE=200 DRILL_T_POSTRUN=100 DRILL_T_USR1=100
rc=$(drill --plan quick --confirm-test-run)
chk "rc 1" "[ $rc = 1 ]"; chk "단계 4 FAIL" "[ \"\$(verdict 4)\" = FAIL ]"; chk "단계 5 FAIL" "[ \"\$(verdict 5)\" = FAIL ]"
chk "rcterm 2001 에 CONT" "grep -qx 'CONT 2001' $W/sigs"; chk "단계 6 FAIL (postrun 안 돌아옴)" "[ \"\$(verdict 6)\" = FAIL ]"
unset DRILL_T_KILL DRILL_T_STALE DRILL_T_POSTRUN DRILL_T_USR1

echo "[7] 새 런은 떴으나 DRAM 7/8 : PASS 아님"
new_world; export SC_DAQ=4441 SC_DAQ_DRAM=7 DRILL_T_KILL=200
rc=$(drill --plan quick --confirm-test-run); chk "단계 4 FAIL" "[ \"\$(verdict 4)\" = FAIL ]"; chk "관측에 is aligned 7" "grep -q 'is aligned 7' $T/out/result.tsv"
unset DRILL_T_KILL

echo "[8] 옛 감시자 (SigCgt 에 USR1 없음) : USR1 을 보내지 않고 SKIP"
new_world; echo 0000000180004805 > "$W/sigcgt"; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1
rc=$(drill --plan quick --confirm-test-run); chk "단계 7 SKIP" "[ \"\$(verdict 7)\" = SKIP ]"; chk "USR1 0 회" "! grep -q '^USR1' $W/sigs"
chk "SKIP 만이면 rc 0" "[ $rc = 0 ]"

echo "[9] 주입 뒤 phase 가 ended 로 : 남은 주입 중단"
new_world; export SC_DAQ="" SC_AFTER4="set_phase ended; rm -f $W/hb_live" DRILL_T_KILL=100
rc=$(drill --plan quick --confirm-test-run)
chk "단계 5 FAIL (phase)" "[ \"\$(verdict 5)\" = FAIL ] && grep -q 'phase=ended, heartbeat' $T/out/result.tsv"
chk "STOP · postrun TERM · USR1 0 회" "! grep -qE '^(STOP|USR1)|TERM 4200' $W/sigs"; chk "단계 6·7 SKIP 중단" "[ \"\$(verdict 6)\" = SKIP ] && [ \"\$(verdict 7)\" = SKIP ]"
unset DRILL_T_KILL

echo "[10] postrun 뿌리가 둘 : 모호해서 손대지 않는다"
new_world; echo "4400 89691 bash /x/scripts/postrun.sh --follow --jobs 3" >> "$W/ps"; export SC_DAQ=4441 SC_STALE=4442 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run); chk "단계 6 FAIL" "[ \"\$(verdict 6)\" = FAIL ]"; chk "postrun TERM 0" "! grep -qE 'TERM (4200|4400)' $W/sigs"
new_world; rm -f "$W/mounted"; export SC_DAQ=4441 SC_STALE=4442 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run); chk "/scratch 없으면 6 SKIP" "[ \"\$(verdict 6)\" = SKIP ] && ! grep -q 'TERM 4200' $W/sigs"

echo "[11] offline-full 정상 : 망 끊김 -> 큐 적재 -> 주입 -> 망 복귀 -> 큐 0 · 시트 0"
new_world; set_net_up() { :; }
printf 'net=up\nsince=1793800000\nchecked=1793900000\n' > "$DRILL_NSSTATE"; touch "$W/ns_live"
export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443 SC_NETUP=1
echo 'set_net_down' > "$W/netdown_cmd"
#  사람이 망을 끊는 것 : 드릴이 '끊어라' 를 낸 뒤 300 s 에 net=down (+ netsync 의 net_down 메일 1 통)
export DRILL_TEST_HOOK2=1
cat > "$TOP/hook2.sh" <<'EOF'
. "$HOOK1"
_orig_sleep=$(declare -f sleep_s | sed '1s/sleep_s/_sleep0/'); eval "$_orig_sleep"
sleep_s() { _sleep0 "$1"; if [ -z "${_DOWNED:-}" ] && grep -q '망을 끊어라' "$LOGDIR/drill.log" 2>/dev/null; then _DOWNED=1; at 300 set_net_down; fi; }
EOF
HOOK1=$TOP/hook.sh DRILL_TEST_HOOK=$TOP/hook2.sh; export HOOK1 DRILL_TEST_HOOK
echo "x" > "$T/nq/old.mail"
rc=$(drill --plan offline-full --confirm-test-run)
chk "rc 0" "[ $rc = 0 ]"
for s in 0 1 2 3 4 5 6 7 8 9; do chk "단계 $s PASS" "[ \"\$(verdict $s)\" = PASS ]"; done
chk "chainwatch 1 회" "[ \$(grep -c '^chainwatch' $W/calls) = 1 ]"
chk "9 근거는 flush 의 '시트 건너뜀 (드릴 중)' 줄" "grep -q 'sheetlog-auto 건너뜀 (드릴 중' $T/out/result.tsv"
chk "사람 차례 1 (손으로 onlbit) 안내는 없다" "! grep -q '사람 차례 1' $T/stdout && ! grep -q 'before-drill' $T/stdout"
chk "자동 표시 : 4440·4441·4442 onlbit 0, 끝 런 4443 은 1" "[ \$(ob 4440)\$(ob 4441)\$(ob 4442)\$(ob 4443) = 0001 ]"
chk "report 에 runcatalog 표" "grep -q '## runcatalog 표시' $T/out/report.md && grep -q '| 4442 | 1 | 0 |' $T/out/report.md"
chk "사람 안내 두 번 (끊어라·되살려라)" "grep -q '끊어라' $T/stdout && grep -q '되살려라' $T/stdout"

echo "[12] offline-full : 망이 안 끊김 -> 2 FAIL, 기본은 거기서 멈춘다 (주입 0)"
new_world; printf 'net=up\nsince=1793800000\nchecked=1793900000\n' > "$DRILL_NSSTATE"; touch "$W/ns_live"
export DRILL_TEST_HOOK=$TOP/hook.sh DRILL_T_NETDOWN=300 SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan offline-full --confirm-test-run)
chk "rc 1" "[ $rc = 1 ]"; chk "2 FAIL" "[ \"\$(verdict 2)\" = FAIL ]"; chk "3 SKIP" "[ \"\$(verdict 3)\" = SKIP ]"
chk "kill 0 회 (주입 0)" "[ $(nsig) = 0 ]"; chk "usb-recover 0 회" "! grep -q usb-recover $W/calls"
for s in 4 5 6 7 8 9; do chk "단계 $s SKIP" "[ \"\$(verdict $s)\" = SKIP ]"; done
chk "report : 망을 끊지 않아 중단" "grep -q '망을 끊지 않아 중단' $T/out/report.md"; chk "안내에 nmcli 권고 (4437)" "grep -q 'run 4437' $T/stdout"
chk "runcatalog 그대로 (주입 0)" "[ \$(ob 4440)\$(ob 4441) = 11 ] && grep -q '바꿀 런 없음' $T/out/report.md"
echo "[12b] --continue-online 이면 망이 산 채로 계속 (옛 동작)"
new_world; printf 'net=up\nsince=1793800000\nchecked=1793900000\n' > "$DRILL_NSSTATE"; touch "$W/ns_live"
export DRILL_TEST_HOOK=$TOP/hook.sh DRILL_T_NETDOWN=300 SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan offline-full --confirm-test-run --continue-online)
chk "rc 1" "[ $rc = 1 ]"; chk "2 FAIL" "[ \"\$(verdict 2)\" = FAIL ]"; chk "3 SKIP" "[ \"\$(verdict 3)\" = SKIP ]"
chk "4 는 그대로 진행 (PASS)" "[ \"\$(verdict 4)\" = PASS ]"; chk "9 안내" "grep -q '되살려라' $T/stdout"
unset DRILL_T_NETDOWN

echo "[13] 기다리는 동안 멈춤 파일이 생기면 중단"
new_world; export SC_DAQ="" SC_AFTER4="touch $DRILL_HOLD" DRILL_T_KILL=300
rc=$(drill --plan quick --confirm-test-run)
chk "rc 1" "[ $rc = 1 ]"; chk "로그에 사람이 작업 중" "grep -q '사람이 작업 중' $T/stdout"; chk "STOP 0" "! grep -q '^STOP' $W/sigs"
unset DRILL_T_KILL

echo "[14] --with-power 정상 : 감시자 TERM -> 전원 실물 -> pane 에 감시자 명령 -> 새 런"
new_world; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443 SC_SUPDOWN=1 SC_POWER_NEW=4444 DRILL_PANE_IDLE=1; echo 0 > "$W/usbrc"
rc=$(drill --plan quick --confirm-test-run --with-power)
chk "rc 0" "[ $rc = 0 ]"; chk "8 PASS" "[ \"\$(verdict 8)\" = PASS ]"
chk "usb-recover 실물 (dry-run 아님)" "grep -qx 'usb-recover --force-power-cycle' $W/calls"
chk "감시자 TERM 이 전원보다 먼저" "grep -qx 'TERM 1777' $W/sigs"
chk "pane 에 감시자 명령" "grep -q 'send-keys -t %2 -l install/bin/rcsupervisor' $W/calls"
chk "전원 작업 동안 자기 표식 hold 가 있다" "grep -qx 'hold-during-power' $W/calls"
chk "감시자 재기동 전에 hold 를 지웠다" "[ ! -e $DRILL_HOLD ]"

echo "[15] --with-power 실패 (usb-recover rc 2) : 감시자 안 띄움, 중단"
new_world; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443 SC_SUPDOWN=1 DRILL_PANE_IDLE=1; echo 2 > "$W/usbrc"
rc=$(drill --plan quick --confirm-test-run --with-power)
chk "rc 1" "[ $rc = 1 ]"; chk "8 FAIL" "[ \"\$(verdict 8)\" = FAIL ]"; chk "tmux send-keys 0" "! grep -q send-keys $W/calls"
chk "사람이 볼 것" "grep -q '사람이 볼 것' $T/out/result.tsv"
chk "실패해도 hold 는 지웠다 (chainwatch 가 30 분 뒤 되살리게)" "[ ! -e $DRILL_HOLD ]"
unset DRILL_PANE_IDLE

echo "[16] 중간에 INT : STOP 한 rcterm 에 CONT, 표식 지움, report 남김"
new_world; export SC_DAQ=4441 SC_INT_AT=1793900200
rc=$(drill --plan quick --confirm-test-run)
chk "rc 1" "[ $rc = 1 ]"; chk "CONT 2001" "grep -qx 'CONT 2001' $W/sigs"; chk "표식 지움" "[ ! -e $T/root/RUNNING ]"; chk "report.md" "[ -s $T/out/report.md ]"
unset SC_INT_AT

echo "[17] cron 환경 (env -i) 에서 --dry-run"
new_world
out=$(env -i FIELDLOG_FILE=$FIELDLOG_FILE CHAINWATCH_DQ_STATE=$CHAINWATCH_DQ_STATE CHAINWATCH_FW_STATE=$CHAINWATCH_FW_STATE CHAINWATCH_ALARM_STATE=$CHAINWATCH_ALARM_STATE WATCHDOG_DIR=$WATCHDOG_DIR DAQ_OPS_MARK=$DAQ_OPS_MARK CHAINWATCH_ALARM=$CHAINWATCH_ALARM CHAINWATCH_MAILQ=$CHAINWATCH_MAILQ CHAINWATCH_MAILQ_DIRS=$CHAINWATCH_MAILQ_DIRS MAILQ_AUTH_STATE=$MAILQ_AUTH_STATE WATCHDOG_CRONTAB_FILE=$WATCHDOG_CRONTAB_FILE CHAINWATCH_POSTRUN_PARAMS=$CHAINWATCH_POSTRUN_PARAMS PATH=/usr/bin:/bin HOME="$HOME" DRILL_TEST_HOOK=$TOP/hook.sh DRILL_W=$W DRILL_HB=$DRILL_HB DRILL_SUPLOG=$DRILL_SUPLOG \
      DRILL_ROOT=$T/root DRILL_SSD=$T DRILL_NSSTATE=$DRILL_NSSTATE DRILL_HOLD=$DRILL_HOLD DRILL_NETSYNC=$T/netsync.sh \
      bash -c "cd / && bash $D --plan quick --dry-run --confirm-test-run --log $T/out" 2>&1); rc=$?
chk "rc 0" "[ $rc = 0 ]"; chk "계획 7 줄" "[ \$(printf '%s\n' \"\$out\" | grep -c '\[계획\] 단계') = 7 ]"

echo "[18] 사용법 오류"
rc=$(bash "$D" --plan nope >/dev/null 2>&1; echo $?); chk "--plan nope rc 2" "[ $rc = 2 ]"
rc=$(bash "$D" --bogus >/dev/null 2>&1; echo $?); chk "--bogus rc 2" "[ $rc = 2 ]"
chk "bash -n" "bash -n $D"; chk "pgrep -f 없음" "! grep -nE 'pgrep[^|]*-f|pkill' $D | grep -v '^[0-9]*:#' | grep -v '금지' | grep -q ."

echo "[19] 리뷰 재현 : 새 런과 멈춤 파일이 같은 회차에 생기면 다음 주입을 하지 않는다"
new_world; export SC_DAQ=4441 SC_DAQ_HOLD=1 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run)
chk "rc 1" "[ $rc = 1 ]"; chk "STOP 0 (5 단계 주입 안 함)" "! grep -q '^STOP' $W/sigs"
chk "postrun·USR1 0" "! grep -qE '^USR1|TERM 4200' $W/sigs"; chk "5 SKIP" "[ \"\$(verdict 5)\" = SKIP ]"
echo "[19b] 단계 사이에 생긴 멈춤 파일은 guard 가 막는다"
new_world; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
#  wait_for 의 hold 검사가 지난 뒤 · 조건을 보는 순간(새 런 4441) 에 멈춤 파일이 생긴다 -> 4 는 PASS, 5 의 guard 가 막아야 한다
cat > "$T/hook4.sh" <<'H4'
. "$HOOK1"
now_s() { grep -q '^run=4441' "$DRILL_HB" 2>/dev/null && touch "$DRILL_HOLD"; echo "$FAKE_NOW"; }
H4
export HOOK1=$TOP/hook.sh DRILL_TEST_HOOK=$T/hook4.sh; rc=$(drill --plan quick --confirm-test-run); export DRILL_TEST_HOOK=$TOP/hook.sh
chk "4 PASS (멈춤 파일 전)" "[ \"\$(verdict 4)\" = PASS ]"; chk "5 SKIP 멈춤 파일" "[ \"\$(verdict 5)\" = SKIP ] && grep -q '멈춤 파일' $T/out/result.tsv"
chk "STOP 0" "! grep -q '^STOP' $W/sigs"

echo "[20] 리뷰 재현 : netsync flush 순서 (up 먼저, sheetlog 줄은 900 s 뒤) -> 거짓 FAIL 이 아니라 기다려 PASS"
nf() { new_world; printf 'net=up\nsince=1793800000\nchecked=1793900000\n' > "$DRILL_NSSTATE"; touch "$W/ns_live"
       export HOOK1=$TOP/hook.sh DRILL_TEST_HOOK=$TOP/hook2.sh SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443 SC_NETUP=1; }
nf; export SC_FLUSH_DELAY=900; rc=$(drill --plan offline-full --confirm-test-run)
chk "9 PASS" "[ \"\$(verdict 9)\" = PASS ]"; chk "rc 0" "[ $rc = 0 ]"
nf; export SC_FLUSH_LINE='sheetlog-auto rc=0 등재 2 런'; rc=$(drill --plan offline-full --confirm-test-run)
chk "드릴 중인데 flush 가 sheetlog 를 돌렸으면 9 FAIL" "[ \"\$(verdict 9)\" = FAIL ] && grep -q '드릴 플래그' $T/out/result.tsv"
nf; export SC_FLUSH_LINE='sheetlog-auto --force rc=0 등재 2 런'; rc=$(drill --plan offline-full --confirm-test-run)
chk "옛 netsync 의 --force 줄도 9 FAIL" "[ \"\$(verdict 9)\" = FAIL ]"; unset SC_FLUSH_LINE
nf; export SC_FLUSH_DELAY=99999 DRILL_T_SHEET=300; rc=$(drill --plan offline-full --confirm-test-run)
chk "flush 기록 없으면 9 FAIL" "[ \"\$(verdict 9)\" = FAIL ] && grep -q 'flush 기록 없음' $T/out/result.tsv"
unset DRILL_T_SHEET; export DRILL_TEST_HOOK=$TOP/hook.sh

echo "[21] 후속 : CONT 는 한 번만 · 주석 처리된 cron 은 없는 것 · dry-run 전제 실패 rc 1 · 판정 문구"
new_world; export DRILL_T_KILL=60 DRILL_T_STALE=100 DRILL_T_POSTRUN=60 DRILL_T_USR1=60
rc=$(drill --plan quick --confirm-test-run); chk "CONT 2001 정확히 1 번" "[ \$(grep -cx 'CONT 2001' $W/sigs) = 1 ]"
unset DRILL_T_KILL DRILL_T_STALE DRILL_T_POSTRUN DRILL_T_USR1
new_world; sed -i 's|^\*/5 \(.*chainwatch\)|#*/5 \1|' "$W/crontab"
rc=$(drill --plan quick --dry-run --confirm-test-run); chk "주석 cron -> chainwatch cron 없음, dry-run rc 1" "[ $rc = 1 ] && grep -q 'chainwatch cron 없음' $T/stdout"
chk "그래도 주입 0" "[ $(nsig) = 0 ]"
new_world; export SC_DAQ=4441 DRILL_T_STALE=1000 DRILL_T_POSTRUN=60 DRILL_T_USR1=60
cat > "$T/hook3.sh" <<'H3'
. "$HOOK1"
eval "$(declare -f send_sig | sed '1s/send_sig/_ss0/')"
send_sig() { _ss0 "$@"; [ "$1:$2" = "STOP:2001" ] && at 300 "suplog 'restart #2 notify: stale_config'; echo 9999 > $W/proc.rcterm; new_run 4442 8"; return 0; }
H3
export HOOK1=$TOP/hook.sh DRILL_TEST_HOOK=$T/hook3.sh; rc=$(drill --plan quick --confirm-test-run)
chk "'heartbeat stale' 없이 'stale' 글자만이면 5 FAIL" "[ \"\$(verdict 5)\" = FAIL ]"
unset DRILL_T_STALE DRILL_T_POSTRUN DRILL_T_USR1; export DRILL_TEST_HOOK=$TOP/hook.sh

echo "[22] 후속 : --with-power 에서 all_down 시간 초과 -> 중단 + 손으로 띄울 명령"
new_world; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443 DRILL_PANE_IDLE=1; echo 0 > "$W/usbrc"
rc=$(drill --plan quick --confirm-test-run --with-power)
chk "8 FAIL" "[ \"\$(verdict 8)\" = FAIL ]"; chk "손으로 띄울 명령" "grep -q '손으로 띄울 것 : install/bin/rcsupervisor' $T/out/result.tsv"
chk "usb-recover 실물 0" "! grep -qx 'usb-recover --force-power-cycle' $W/calls"; chk "send-keys 0" "! grep -q send-keys $W/calls"
unset DRILL_PANE_IDLE

echo "[23] 드릴 플래그 : 전제 뒤에 만들고 끝에 지운다 · dry-run 은 안 만든다 · 죽은 것은 치우고 산 것이면 멈춘다"
new_world; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run)
chk "첫 주입 때 플래그가 있었다 (pid·pstart·run·plan)" "grep -q '^pid=[0-9]' $W/flag.snap && grep -q '^pstart=[0-9]' $W/flag.snap && grep -qx 'run=4440' $W/flag.snap && grep -qx 'plan=quick' $W/flag.snap && grep -q '^start=1793900' $W/flag.snap"
chk "끝나면 지웠다" "[ ! -e $DRILL_FLAG ]"; chk "운영 자리에 안 썼다" "! grep -q '/Data_ssd/LOG/drill.active' $T/out/drill.log"
new_world; rc=$(drill --plan quick --dry-run --confirm-test-run); chk "dry-run : 플래그 없음" "[ ! -e $DRILL_FLAG ] && ! grep -q '드릴 플래그를 만들었다' $T/stdout"
new_world; printf 'pid=999999\nrun=4400\n' > "$DRILL_FLAG"; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run); chk "죽은 플래그는 지우고 진행 (rc 0)" "[ $rc = 0 ] && grep -q '죽은 드릴 플래그' $T/stdout && [ ! -e $DRILL_FLAG ]"
new_world; echo 777777 > "$W/alive"; printf 'pid=777777\nrun=4400\n' > "$DRILL_FLAG"; export SC_DAQ=4441
rc=$(drill --plan quick --confirm-test-run)
chk "산 남의 플래그면 rc 1 · 주입 0 · 플래그 그대로" "[ $rc = 1 ] && [ $(nsig) = 0 ] && grep -qx 'pid=777777' $DRILL_FLAG"
chk "남의 플래그면 runcatalog 무접촉" "[ \$(ob 4440) = 1 ] && [ ! -d $T/bak ]"
new_world; unset DRILL_FLAG; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run); chk "시험 훅인데 DRILL_FLAG 없으면 ROOT 밑에" "grep -q '$T/root/drill.active' $T/out/drill.log && ! grep -q '/Data_ssd/LOG' $T/out/drill.log"

echo "[24] runcatalog 표시 범위 : 시작 런 포함(주입했으면) · 사이 런 · 끝 런(running) 제외 · 백업 먼저"
new_world; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run)
chk "4439 (드릴 전) 그대로" "[ \$(ob 4439) = 1 ]"; chk "4440 (시작 런, 주입으로 끝남) 0" "[ \$(ob 4440) = 0 ]"
chk "4441 4442 0" "[ \$(ob 4441)\$(ob 4442) = 00 ]"; chk "4443 (끝 런, running) 그대로 1" "[ \$(ob 4443) = 1 ]"; chk "4444 그대로" "[ \$(ob 4444) = 1 ]"
chk "runlog 앞에 태그, 옛 runlog 는 ' ; ' 뒤에" "rl 4441 | grep -q '^autonomy drill test run (.*), excluded from sheet ; aborted;\$'"
chk "옛 runlog 없으면 태그만" "rl 4440 | grep -q 'excluded from sheet\$'"
chk "백업 runcatalog.db.bak-*-drill (바꾸기 전 내용)" "f=\$(ls $T/bak/runcatalog.db.bak-*-drill) && [ \$(sqlite3 \$f 'select onlbit from runcatalog where runnum=4440') = 1 ]"
chk "db-mark.tsv 3 줄" "[ \$(tail -n +2 $T/out/db-mark.tsv | grep -c .) = 3 ]"; chk "drill.log 에 표" "grep -q 'run 4442  onlbit 1 -> 0' $T/out/drill.log"
echo "[24b] 끝 런의 rcterm 이 끝났고 phase=ended 이면 (주입 뒤 수집이 멎음) 끝 런도 넣는다"
new_world; export SC_DAQ="" SC_AFTER4="set_phase ended; rm -f $W/hb_live $W/proc.rcterm" DRILL_T_KILL=100
rc=$(drill --plan quick --confirm-test-run)
chk "4440 0 (시작=끝 런, 닫혔다)" "[ \$(ob 4440) = 0 ]"; chk "4441 은 그대로" "[ \$(ob 4441) = 1 ]"
chk "되읽기 줄" "grep -q '되읽기 : 1 개 모두 onlbit=0' $T/out/report.md"; unset DRILL_T_KILL
echo "[24e] 끝 런의 rcterm 이 살아 있으면 (phase=ended 여도) 표시하지 않고 report 에 손으로 칠 명령 (리뷰 M1)"
new_world; export SC_DAQ="" SC_AFTER4="set_phase ended; rm -f $W/hb_live" DRILL_T_KILL=100
rc=$(drill --plan quick --confirm-test-run)
chk "4440 그대로 1 (rcterm 이 나중에 onlbit 를 쓴다)" "[ \$(ob 4440) = 1 ]"
chk "기다렸다 (120 s)" "grep -q '최대 120 s 기다린다' $T/stdout"
chk "report 에 그 런만의 백업 + UPDATE 명령" "grep -q 'rcterm 이 아직 있다 -> 넣지 않았다' $T/out/report.md && grep -q '.backup' $T/out/report.md && grep -q 'WHERE runnum = 4440;' $T/out/report.md"
unset DRILL_T_KILL
echo "[24f] 기다리는 동안 rcterm 이 끝나면 넣는다"
new_world; export SC_DAQ="" SC_AFTER4="set_phase ending; rm -f $W/hb_live" DRILL_T_KILL=100 DRILL_T_ENDWAIT=900 SC_RCTERM_EXIT_AT=1793900400
rc=$(drill --plan quick --confirm-test-run)
chk "4440 0 (기다린 끝에 닫혔다)" "[ \$(ob 4440) = 0 ] && grep -q 'rcterm 이 닫았다 -> 넣었다' $T/out/report.md"; unset DRILL_T_KILL; unset DRILL_T_ENDWAIT
echo "[24c] --no-mark-db : 무접촉, report 에 손으로 칠 명령"
new_world; export SC_DAQ=4441 SC_STALE=4442 SC_PR=1 SC_USR1=4443
rc=$(drill --plan quick --confirm-test-run --no-mark-db)
chk "전부 그대로" "[ \$(ob 4440)\$(ob 4441)\$(ob 4442) = 111 ] && [ ! -d $T/bak ]"
chk "report 에 백업 + UPDATE 명령" "grep -q 'runcatalog.db.bak-' $T/out/report.md && grep -q 'UPDATE runcatalog SET onlbit=0' $T/out/report.md"
echo "[24d] STOP 중 INT : CONT 뒤 rcterm(가짜)이 살아 있으니 끝 런 4441 은 표시하지 않는다 (리뷰 M1 의 바로 그 경로)"
new_world; export SC_DAQ=4441 SC_INT_AT=1793900200
rc=$(drill --plan quick --confirm-test-run)
chk "4440 0 · 끝 런 4441 그대로 1 · 4442 그대로 · 플래그 지움" "[ \$(ob 4440)\$(ob 4441)\$(ob 4442) = 011 ] && [ ! -e $DRILL_FLAG ]"
chk "CONT 가 표시보다 먼저" "awk '/CONT/{c=NR} /runcatalog :/{if(!r)r=NR} END{exit !(c && r && c<r)}' $T/out/drill.log"
chk "report 에 4441 손 명령" "grep -q 'WHERE runnum = 4441;' $T/out/report.md"; unset SC_INT_AT
echo "[24h] 끝 런을 기다리는 동안 두 번째 INT : 정리가 끊기지 않는다 (리뷰 M3)"
new_world; export SC_DAQ=4441 SC_INT_AT=1793900200
cat > "$T/hook6.sh" <<'H6'
. "$HOOK1"
eval "$(declare -f sleep_s | sed '1s/sleep_s/_sleep6/')"
sleep_s() { _sleep6 "$1"; if [ -z "${_X2:-}" ] && grep -q 'runcatalog : 끝 런 .* 기다린다' "$LOGDIR/drill.log" 2>/dev/null; then _X2=1; kill -INT $$; fi; }
H6
export HOOK1=$TOP/hook.sh DRILL_TEST_HOOK=$T/hook6.sh; rc=$(drill --plan quick --confirm-test-run); export DRILL_TEST_HOOK=$TOP/hook.sh
chk "두 번째 INT 를 받았다 (무시 로그)" "grep -q '정리 중이라 신호를 무시한다' $T/out/drill.log"
chk "그래도 4440 0 · 끝 런 4441 그대로 1" "[ \$(ob 4440)\$(ob 4441) = 01 ]"
chk "닫힌 런은 기다리기 전에 표시" "awk '/onlbit=0 으로/{if(!m)m=NR} /끝 런 .* 기다린다/{if(!w)w=NR} END{exit !(m && w && m<w)}' $T/out/drill.log"
chk "report.md · db-mark.tsv 있음 · 플래그 지움" "[ -s $T/out/report.md ] && [ -s $T/out/db-mark.tsv ] && [ ! -e $DRILL_FLAG ]"
chk "report 에 4441 손 명령" "grep -q 'WHERE runnum = 4441;' $T/out/report.md"; unset SC_INT_AT
echo "[24i] 하한을 못 정하면 (heartbeat 런을 못 읽어 시작 런·주입 런 0) 표시하지 않는다 (리뷰 P2)"
new_world; export SC_DAQ="" DRILL_T_KILL=60 DRILL_T_STALE=60 DRILL_T_POSTRUN=60 DRILL_T_USR1=60
sed -i 's/^run=.*/run=?/' "$DRILL_HB"; rc=$(drill --plan quick --confirm-test-run)
chk "주입은 했다" "grep -q '주입 : daq pid' $T/stdout"
chk "아무 런도 0 이 아니다 · 백업 없음" "[ \$(ob 4439)\$(ob 4440)\$(ob 4441) = 111 ] && [ ! -d $T/bak ]"
chk "report 에 '하한을 정하지 못해'" "grep -q '표시 하한을 정하지 못해' $T/out/report.md"
unset DRILL_T_KILL DRILL_T_STALE DRILL_T_POSTRUN DRILL_T_USR1
echo "[24j] 끝 런이 주입(STOP)을 맞았으나 CONT 뒤 running : report 에 한 줄 (리뷰 P1)"
new_world; export SC_DAQ=4441 SC_INT_AT=1793900200
cat > "$T/hook7.sh" <<'H7'
. "$HOOK1"
eval "$(declare -f send_sig | sed '1s/send_sig/_ss7/')"
send_sig() { _ss7 "$@"; [ "$1" = CONT ] && touch "$W/hb_live" && sed -i 's/^phase=.*/phase=running/' "$DRILL_HB"; return 0; }
H7
export HOOK1=$TOP/hook.sh DRILL_TEST_HOOK=$T/hook7.sh; rc=$(drill --plan quick --confirm-test-run); export DRILL_TEST_HOOK=$TOP/hook.sh
chk "4440 0 · 4441 (running) 1" "[ \$(ob 4440)\$(ob 4441) = 01 ]"
chk "report 에 '주입을 맞았으나 … running'" "grep -q '끝 런 4441 은 주입을 맞았으나 CONT 뒤 running' $T/out/report.md"; unset SC_INT_AT
echo "[24g] 단계 2 대기 중 자연 로테이션 뒤 주입 : 24 h 를 완주한 시작 런은 빼지 않는다 (리뷰 M2)"
new_world; printf 'net=up\nsince=1793800000\nchecked=1793900000\n' > "$DRILL_NSSTATE"; touch "$W/ns_live"
cat > "$T/hook5.sh" <<'H5'
. "$HOOK1"
eval "$(declare -f sleep_s | sed '1s/sleep_s/_sleep5/')"
sleep_s() { _sleep5 "$1"; if [ -z "${_ROT:-}" ] && grep -q '망을 끊어라' "$LOGDIR/drill.log" 2>/dev/null; then _ROT=1; at 100 "new_run 4441 8"; at 300 set_net_down; fi; }
H5
export HOOK1=$TOP/hook.sh DRILL_TEST_HOOK=$T/hook5.sh SC_DAQ=4442 SC_STALE=4443 SC_PR=1 SC_USR1=4444 SC_NETUP=1
rc=$(drill --plan offline-full --confirm-test-run); export DRILL_TEST_HOOK=$TOP/hook.sh
chk "rc 0" "[ $rc = 0 ]"; chk "첫 주입은 로테이션 뒤의 4441" "grep -q '주입 : daq pid 4321 에 TERM (run 4441)' $T/stdout"
chk "4440 (플래그 런, 주입 전 정상 마감) 그대로 1" "[ \$(ob 4440) = 1 ]"
chk "4441 4442 4443 0 · 끝 런 4444 (running) 1" "[ \$(ob 4441)\$(ob 4442)\$(ob 4443)\$(ob 4444) = 0001 ]"
chk "report 에 첫 주입 런" "grep -q '첫 주입 런 4441' $T/out/report.md"
chk "운영 DB·로그 무접촉 (경로가 sandbox)" "! grep -rq '/Data_ssd/runcatalog.db' $T/out/drill.log"

if [ -n "${KEEP:-}" ]; then echo "남김 $TOP"; else rm -rf -- "${TOP:?}"; fi
echo "통과 $pass / 실패 $fail"
[ "$fail" -eq 0 ]
