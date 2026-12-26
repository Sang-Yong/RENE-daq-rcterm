#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  backup-sheetlog.sh - 저장소 서버의 외장하드 백업 기록을 구글시트 back_up_hdd_log 탭에 자동 등재한다.
#
#  사용 :
#     backup-sheetlog.sh [--dry-run] [--status] [--no-notify] [--fill-labels]
#
#  어떻게 (2026-09-12, 사용자 지시)
#     저장소 서버에는 인터넷이 없다 (§11.144). 그래서 메일 큐와 같은 방향으로, 이 PC 가
#     ssh store 로 서버의 backup_log/parts_index.txt 와 backup_log.txt 를 받아
#     tools/sheetlog/append_backup_rows.py 로 등재한다. cron 이 매시 37분에 부른다.
#
#     * 시트의 마지막 (날짜, 시각) 뒤의 기록만 뒤에 붙인다. 기존 행은 절대 손대지 않는다.
#     * 쓴 것이 있으면 daq-notify 의 sheetlog 사건으로 책임자에게 메일 한 통.
#     * ssh 가 안 되면 (서버 다운·링크 끊김) 조용히 물러난다. 다음 시각에 다시 한다.
#     * 실패로 죽지 않는다. 종료코드는 언제나 0.
#
#  ★ 로컬 우선 등재 (2026-11-09) : append_backup_rows.py 가 로컬 원장(/Data_ssd/LOG/sheetledger/back_up_hdd_log.tsv)에
#    먼저 적고(=등재) 시트로 민다. 망이 없으면 원장에만 적고 '[SHEET] 보류' -- 등재 실패가 아니다. 원장의 pending 은
#    매 회차(등재할 것이 없어도) 도구가 다시 민다.
#  ★ 이 스크립트의 명령줄과 안의 명령 어디에도 백업 스크립트 이름을 넣지 말 것 —
#    저장소 서버의 other_backup() 이 pgrep -f 로 그 이름을 찾는다 (§11.183).
#  ★ 세션이 끝났을 때 '종료 code=' 줄은 그 세션이 시작한 뒤에 찍힌 것만 인용한다 (2026-09-12).
#    09-11 23:39 세션이 마무리 코드에서 죽어(제자리 덮어쓰기, §11.186) code= 줄을 못 남겼는데,
#    09-10 의 옛 줄을 그대로 인용해 '정상 종료' 처럼 읽히는 메일이 나갔다. 없으면 없다고 말한다.
# ---------------------------------------------------------------------
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
TOOL=$DIR/tools/sheetlog/append_backup_rows.py
#  감시의 감시 : 회차를 제대로 마치면 성공 표식 (scripts/watchdog-lib.sh, 2026-12-27). 없어도 죽지 않는다
#  ★ 저장소 서버에 못 닿음 · 등재 실패 · 잠금에 막힘 · --dry-run · --status 는 남기지 않는다
# shellcheck source=/dev/null
. "$DIR/scripts/watchdog-lib.sh" 2>/dev/null; type wd_stamp >/dev/null 2>&1 || wd_stamp() { :; }
NOTIFY=${BACKUP_SHEETLOG_NOTIFY:-$DIR/scripts/daq-notify.sh}   # 시험은 가짜로 갈아끼운다
PARAMS=$DIR/config/notify.params
LOG=${BACKUP_SHEETLOG_LOG:-/Data_ssd/LOG/backup-sheetlog.log}
LOCK=${BACKUP_SHEETLOG_LOCK:-/Data_ssd/LOG/.backup-sheetlog.lock}
STATE=${BACKUP_SHEETLOG_STATE:-/Data_ssd/LOG/backup-sheetlog.state}
STORE=${BACKUP_SHEETLOG_STORE:-store}
REMOTE_DIR=${BACKUP_SHEETLOG_REMOTE_DIR:-'~/sykim/backup_log'}
#  메일 본문에 넣는 기록 시트 (back_up_hdd_log 탭). storage-backup.sh 의 SHEET_URL 과 같은 곳
SHEET_URL=${BACKUP_SHEET_URL:-https://docs.google.com/spreadsheets/d/1-8wPIg-Q-DpgsyBeSiwHezxM6QlcqhZ3qspAFGusqD0/edit?gid=219954027#gid=219954027}
DRY=0; STATUS=0; NONOTIFY=0
while [ $# -gt 0 ]; do
   case "$1" in
      --dry-run)   DRY=1; shift ;;
      --status)    STATUS=1; shift ;;
      --no-notify) NONOTIFY=1; shift ;;
      --fill-labels) FILL=1; shift ;;      # 이미 있는 행의 빈 Disk Label 을 라벨 정본으로 채운다 (2026-09-16)
      -h|--help)   sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
      *) echo "모르는 옵션 : $1" >&2; exit 0 ;;
   esac
done
log() { printf '%s %s\n' "$(date '+%F %T')" "$*" | tee -a "$LOG"; }

if [ "$STATUS" -eq 1 ]; then
   echo "backup-sheetlog 상태  $(date '+%F %T')"
   echo "  마지막 : $(sed -n 's/^last=//p' "$STATE" 2>/dev/null)"
   echo "  세션   : pid $(sed -n 's/^session_pid=//p' "$STATE" 2>/dev/null)"
   echo "  로그   : $(tail -1 "$LOG" 2>/dev/null)"
   echo "  원장   : $(cd "$DIR" && python3 tools/sheetlog/sheet_ledger.py --status --tab back_up_hdd_log 2>/dev/null | sed -n '2p' | sed 's/^ *//')"
   exit 0
fi

exec 9>"$LOCK" 2>/dev/null || exec 9>/dev/null
flock -n 9 2>/dev/null || { log "이미 돌고 있다. 건너뛴다"; exit 0; }

T=$(mktemp -d) || exit 0
trap 'rm -rf "$T"' EXIT
#  ★ 원천을 통째로 받아 온다. 서버가 안 잡히면 조용히 물러난다.
if ! ssh -o ConnectTimeout=15 -o BatchMode=yes "$STORE" "cat $REMOTE_DIR/parts_index.txt" > "$T/index" 2>/dev/null; then
   log "저장소 서버에 닿지 않는다. 이번엔 쉰다"; exit 0
fi
ssh -o ConnectTimeout=15 -o BatchMode=yes "$STORE" "cat $REMOTE_DIR/backup_log.txt" > "$T/log" 2>/dev/null || : > "$T/log"
ssh -o ConnectTimeout=15 -o BatchMode=yes "$STORE" "lsblk -no UUID,MOUNTPOINT | awk 'NF==2 && \$2 ~ /backup/ {print \$1\"\t\"\$2}'" > "$T/mounts" 2>/dev/null || : > "$T/mounts"
ssh -o ConnectTimeout=15 -o BatchMode=yes "$STORE" "ls -1 /data/RAW" > "$T/srcdirs" 2>/dev/null || : > "$T/srcdirs"

#  ★ 백업 세션이 바뀌었는가 (2026-09-12, 사용자 지시 "새 세션 시작하면 새 판인지 확인").
#    잠금 파일 보유자(fuser)로 세션 pid 를 잡는다 -- 스크립트 이름을 명령줄에 넣으면 저쪽 other_backup() 에 걸린다(§11.183).
#    pid 가 바뀌면 그 프로세스가 붙든 스크립트에 새 판 표식(disk_alive · SHEET_URL)이 있는지 보고 로그 + 메일 한 통.
SESS_PID=$(ssh -o ConnectTimeout=15 -o BatchMode=yes "$STORE" "fuser $REMOTE_DIR/.backup.lock 2>/dev/null | tr -s ' ' '\n' | grep -E '^[0-9]+$' | sort -n | head -1" 2>/dev/null)
PREV_PID=$(sed -n 's/^session_pid=//p' "$STATE" 2>/dev/null)
if [ "${SESS_PID:-}" != "${PREV_PID:-}" ]; then
   if [ -n "$SESS_PID" ]; then
      #  ★ 판 판정 = 세션 시작 시각 vs 스크립트 파일 mtime. bash 는 시작 때 읽은 코드를 돈다. 경로를 읽으면 새로 배포된
      #    파일이, /proc/<pid>/fd/255 를 읽어도 scp 가 제자리 덮어쓰기(같은 inode)를 했으면 새 내용이 보여 옛 세션을 NEW 로
      #    오판한다 (2026-09-12 16:39 오보). 세션이 파일보다 늦게 시작했을 때만 NEW.
      SESS_INFO=$(ssh -o ConnectTimeout=15 -o BatchMode=yes "$STORE" "f=\$(readlink /proc/$SESS_PID/fd/255); st=\$(date -d \"\$(ps -o lstart= -p $SESS_PID)\" +%s); mt=\$(stat -c %Y \$f); echo \"started \$(ps -o lstart= -p $SESS_PID) script \$f (mtime \$(date -d @\$mt '+%F %T')) build=\$( [ \$st -ge \$mt ] && echo NEW || echo OLD )\"" 2>/dev/null)
      log "백업 세션 바뀜 : pid ${PREV_PID:-없음} -> $SESS_PID  $SESS_INFO"
      SESS_START=$(date -d "$(printf '%s' "$SESS_INFO" | sed -n 's/^started \(.*\) script .*/\1/p')" +%s 2>/dev/null || :)
      [ "$NONOTIFY" -eq 1 ] || "$NOTIFY" --params "$PARAMS" backup_session --msg "저장소 백업 세션 시작 pid $SESS_PID : $SESS_INFO · 기록 시트 : $SHEET_URL" >/dev/null 2>&1
   else
      #  ★ 그 세션이 남긴 종료 줄인지 본다. 세션 시작보다 앞선 code= 줄은 지난 세션 것이다.
      SESS_START=$(sed -n 's/^session_start=//p' "$STATE" 2>/dev/null)
      END_LINE=$(grep -E 'code=' "$T/log" | tail -1)
      END_T=$(date -d "$(printf '%s' "$END_LINE" | sed -n 's/^\[\([^]]*\)\].*/\1/p')" +%s 2>/dev/null || echo 0)
      if [ -n "$END_LINE" ] && { [ -z "${SESS_START:-}" ] || [ "$END_T" -ge "$SESS_START" ]; }; then
         END_MSG="종료 : $(printf '%s' "$END_LINE" | cut -c1-90)"
      else
         END_MSG="★ 종료 기록 없음 -- 세션이 시작한 뒤 'code=' 줄이 없다. 스크립트가 마무리(종합 메일)를 못 남기고 죽은 것. 마지막 기록 : $(tail -1 "$T/log" | cut -c1-90)"
      fi
      log "백업 세션 끝남 : pid ${PREV_PID:-?} 사라짐. $END_MSG"
      [ "$NONOTIFY" -eq 1 ] || "$NOTIFY" --params "$PARAMS" backup_session --msg "저장소 백업 세션 끝남 (pid ${PREV_PID:-?}) : $END_MSG · 기록 시트 : $SHEET_URL" >/dev/null 2>&1
      SESS_START=
   fi
   [ "$DRY" -eq 1 ] || { grep -vE '^session_(pid|start)=' "$STATE" 2>/dev/null > "$STATE.tmp"; echo "session_pid=$SESS_PID" >> "$STATE.tmp"; echo "session_start=${SESS_START:-}" >> "$STATE.tmp"; mv -f "$STATE.tmp" "$STATE"; }
fi

ARGS=(--index "$T/index" --log "$T/log" --mounts "$T/mounts" --source-dirs "$T/srcdirs")
[ "${FILL:-0}" -eq 1 ] && ARGS+=(--fill-labels)
[ "$DRY" -eq 1 ] || ARGS+=(--commit)
out=$(cd "$DIR" && timeout 600 python3 "$TOOL" "${ARGS[@]}" 2>&1); rc=$?
printf '%s\n' "$out" | grep -E '^\[' | while read -r l; do log "$l"; done
n=$(printf '%s\n' "$out" | sed -n 's/.*새 행 \([0-9]*\).*/\1/p' | head -1)
if [ "$rc" -ne 0 ]; then log "등재 실패 rc=$rc"; exit 0; fi
if [ "$DRY" -eq 1 ]; then exit 0; fi
{ grep -E '^session_(pid|start)=' "$STATE" 2>/dev/null; printf 'last=%s rows=%s\n' "$(date '+%F %T')" "${n:-0}"; } > "$STATE.tmp" 2>/dev/null && mv -f "$STATE.tmp" "$STATE"
if [ "${n:-0}" -gt 0 ] && [ "$NONOTIFY" -eq 0 ]; then
   D=$(mktemp /tmp/backup-sheetlog-XXXXXX)
   printf '%s\n' "$out" > "$D"
   if printf '%s\n' "$out" | grep -q '^\[SHEET\].*보류.*망 없음'; then
      m="백업 하드 기록 원장에 ${n}행 등재 (back_up_hdd_log) -- 시트 전송은 보류 (망 없음), 망이 돌아오면 원장 값으로 동기화"
   else
      m="백업 하드 기록 시트에 ${n}행 등재 (back_up_hdd_log)"
   fi
   "$NOTIFY" --params "$PARAMS" sheetlog --msg "$m" --detail-file "$D" >/dev/null 2>&1
   rm -f "$D"
fi
wd_stamp backup-sheetlog     # 여기까지 오면 원천을 받아 도구가 rc 0 으로 끝난 회차다 (DRY 는 위에서 빠졌다)
exit 0
