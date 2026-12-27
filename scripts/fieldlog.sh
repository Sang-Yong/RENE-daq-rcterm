#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  fieldlog.sh -- 현장 작업 · 개입 기록 (append-only, 2026-12-27)
#
#  왜 : PMT A 파형 일그러짐(195 일) · 동굴 단자(5 일) · PMT 33(11 일)은 모두 사람이 장비를 만진 직후 생겼는데,
#       누가 언제 무엇을 만졌는지가 런과 묶여 남아 있지 않았다 (CLAUDE.md 11.262). 손 작업은 사람이, 자동 복구 ·
#       멈춤 파일 · 재부팅 · 감시자 정지/재기동은 스크립트가 (--auto) 여기에 한 줄씩 남긴다.
#       dqwatch 의 런 QA(갈래 A)와 1 차 진단(갈래 C)이 이 파일을 읽는다 -- ★ 줄 형식을 바꾸지 말 것.
#
#  사용 :
#     fieldlog.sh add --kind K --what "무엇을" [--who W] [--when 'YYYY-MM-DD HH:MM'] [--run R] [--auto] [--quiet]
#     fieldlog.sh list [--since 'YYYY-MM-DD[ HH:MM]'] [--last N] [--kind K]
#     fieldlog.sh --status                       읽기 전용 : 파일 자리 · 줄 수 · 마지막 5 줄
#     공통 옵션 : --file F (기록 파일)  --params F (notify.params, 키 fieldlog_file · heartbeat)
#
#  파일  ${FIELDLOG_FILE} > params 의 fieldlog_file > /Data_ssd/LOG/fieldlog/fieldlog.tsv   (--file 이 가장 먼저)
#  한 줄 = epoch <TAB> YYYY-MM-DD HH:MM:SS <TAB> src <TAB> kind <TAB> who <TAB> run <TAB> what
#     src  = manual | auto (--auto)
#     kind = field hv cable power usbreset notice threshold config hold_set hold_clear reboot sup_stop sup_start recover other
#     run  = 그때 heartbeat(rcterm.hb) 의 run= (숫자가 아니면 -). --run 으로 줄 수 있다
#     what = 탭 · 줄바꿈을 공백으로 바꾸고 400 글자에서 자른다.  머리줄은 '#' 로 시작한다
#  ★ 한 줄은 O_APPEND 로 연 파일에 write 한 번이다 (여러 스크립트가 동시에 불러도 줄이 섞이지 않는다).
#  ★ 과거를 고치는 기능은 없다. 정정은 새 줄로 (예 : --kind other --what "위 14:02 줄 정정 : …").
#  ★ --quiet : 어떤 실패에도 종료 0 · 출력 없음. 다른 스크립트(chainwatch · usb-recover · pdu-power)가 이 꼴로 부른다 --
#    기록을 못 남겨도 그 스크립트를 죽이거나 늦추지 않는다.
#  ★ 운영 표식(scripts/ops-guard-lib.sh)이 이 저장소가 아니라고 하면, 기록 파일을 따로 주지 않은 한 (--file · FIELDLOG_FILE)
#    운영 기록 파일에 쓰지 않는다 -- 시험 · 검토 사본이 운영 기록을 더럽히지 않게. 풀기 DAQ_ALLOW_NONOPS=1.
#
#  종료코드 : 0 정상 · 1 쓰지 못함(운영 아님 · 권한) · 2 사용법
# ---------------------------------------------------------------------
set -u

DIR=$(cd "$(dirname "$0")/.." && pwd)
PARAMS=${FIELDLOG_PARAMS:-$DIR/config/notify.params}
DEFAULT_FILE=/Data_ssd/LOG/fieldlog/fieldlog.tsv
KINDS="field hv cable power usbreset notice threshold config hold_set hold_clear reboot sup_stop sup_start recover other"
WHAT_MAX=400

# shellcheck source=/dev/null
. "$DIR/scripts/ops-guard-lib.sh" 2>/dev/null || ops_guard_blocked() { return 1; }

CMD=""; KIND=""; WHAT=""; WHO=""; WHEN=""; RUN=""; AUTO=0; QUIET=0; FILE_CLI=""
SINCE=""; LAST=""; HAVE_WHAT=0

usage() { sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; }
#  --quiet 면 조용히 0 으로 끝낸다. 아니면 사유를 찍고 $1 로
fail() {
   local rc=$1; shift
   [ "$QUIET" -eq 1 ] && exit 0
   printf 'fieldlog: %s\n' "$*" >&2
   exit "$rc"
}

while [ $# -gt 0 ]; do
   case "$1" in
      add|list) [ -z "$CMD" ] && CMD=$1 || fail 2 "명령이 둘이다 : $CMD $1"; shift ;;
      --status) CMD=status; shift ;;
      --kind)   [ $# -ge 2 ] || fail 2 "--kind 에 값이 필요하다"; KIND=$2; shift 2 ;;
      --what)   [ $# -ge 2 ] || fail 2 "--what 에 값이 필요하다"; WHAT=$2; HAVE_WHAT=1; shift 2 ;;
      --who)    [ $# -ge 2 ] || fail 2 "--who 에 값이 필요하다"; WHO=$2; shift 2 ;;
      --when)   [ $# -ge 2 ] || fail 2 "--when 에 값이 필요하다"; WHEN=$2; shift 2 ;;
      --run)    [ $# -ge 2 ] || fail 2 "--run 에 값이 필요하다"; RUN=$2; shift 2 ;;
      --since)  [ $# -ge 2 ] || fail 2 "--since 에 값이 필요하다"; SINCE=$2; shift 2 ;;
      --last)   [ $# -ge 2 ] || fail 2 "--last 에 값이 필요하다"; LAST=$2; shift 2 ;;
      --file)   [ $# -ge 2 ] || fail 2 "--file 에 값이 필요하다"; FILE_CLI=$2; shift 2 ;;
      --params) [ $# -ge 2 ] || fail 2 "--params 에 값이 필요하다"; PARAMS=$2; shift 2 ;;
      --auto)   AUTO=1; shift ;;
      --quiet)  QUIET=1; shift ;;
      -h|--help) usage; exit 0 ;;
      *) fail 2 "모르는 인자 : $1" ;;
   esac
done
[ -n "$CMD" ] || { [ "$QUIET" -eq 1 ] && exit 0; usage >&2; exit 2; }

#  params 의 한 키 (없으면 빈 값). notify.params 는 자격증명이 있어 값을 화면에 찍지 않는다 -- 이 두 키만 읽는다
pget() { [ -r "$PARAMS" ] || return 0; sed -n "s/^[[:space:]]*$1[[:space:]]*=[[:space:]]*//p" "$PARAMS" 2>/dev/null | head -1 | sed 's/[[:space:]]*#.*$//; s/[[:space:]]*$//'; }

EXPLICIT=0
if [ -n "$FILE_CLI" ]; then FILE=$FILE_CLI; EXPLICIT=1
elif [ -n "${FIELDLOG_FILE:-}" ]; then FILE=$FIELDLOG_FILE; EXPLICIT=1
else FILE=$(pget fieldlog_file); FILE=${FILE:-$DEFAULT_FILE}; fi
HB=${FIELDLOG_HB:-$(pget heartbeat)}; HB=${HB:-/Data/LOG/rcterm.hb}

#  기록을 남겨도 되는가 (운영 표식). 막아야 하면 사유를 찍는다
write_blocked() {
   [ "$EXPLICIT" -eq 1 ] && return 1
   ops_guard_blocked "$DIR" || return 1
   WHY_BLOCKED="운영 표식(${OPS_MARK:-?})이 이 저장소($DIR)가 아니다 -- 운영 기록 파일 $FILE 에 쓰지 않는다 (시험이면 FIELDLOG_FILE 을 주고, 정말 운영이면 운영 디렉터리의 scripts/fieldlog.sh 로)"
   return 0
}

#  탭 · CR · LF 를 공백으로, 앞뒤 공백 정리, $2 글자에서 자른다 (UTF-8 글자 단위)
clean() {
   local LC_ALL=C.UTF-8 s=$1 n=$2
   s=${s//$'\t'/ }; s=${s//$'\r'/ }; s=${s//$'\n'/ }
   s="${s#"${s%%[![:space:]]*}"}"; s="${s%"${s##*[![:space:]]}"}"
   [ "${#s}" -gt "$n" ] && s=${s:0:$n}
   printf '%s' "$s"
}

hb_run() {
   local r
   r=$(sed -n 's/^run=//p' "$HB" 2>/dev/null | head -1 | tr -d ' \r')
   case "$r" in ''|*[!0-9]*) echo -; return 0 ;; esac
   echo "$r"
}

#  머리줄. 파일이 없을 때만 임시 파일 + link 로 한 번에 만든다 (O_EXCL 과 같다 -- 둘이 동시에 만들어도 머리줄은 하나)
HEADER="# fieldlog -- RENE DAQ 현장 작업 · 개입 기록 (scripts/fieldlog.sh, append-only, 정정은 새 줄로)
# epoch	time	src	kind	who	run	what"
ensure_file() {
   local d tmp
   [ -e "$FILE" ] && return 0
   d=$(dirname "$FILE")
   mkdir -p "$d" 2>/dev/null || return 1
   tmp=$(mktemp "$FILE.XXXXXX" 2>/dev/null) || return 1
   printf '%s\n' "$HEADER" > "$tmp" 2>/dev/null || { rm -f "$tmp"; return 1; }
   chmod 644 "$tmp" 2>/dev/null
   ln "$tmp" "$FILE" 2>/dev/null       # 이미 있으면 실패 -- 괜찮다
   rm -f "$tmp"
   [ -e "$FILE" ]
}

do_add() {
   local k ok=0 epoch ts src who run what line
   [ -n "$KIND" ] || fail 2 "--kind 가 필요하다 ($KINDS)"
   for k in $KINDS; do [ "$k" = "$KIND" ] && ok=1; done
   [ "$ok" -eq 1 ] || fail 2 "모르는 kind : '$KIND' (허용 : $KINDS)"
   [ "$HAVE_WHAT" -eq 1 ] || fail 2 "--what 이 필요하다"
   what=$(clean "$WHAT" "$WHAT_MAX" 2>/dev/null); [ -n "$what" ] || fail 2 "--what 이 비었다"
   if [ -n "$WHEN" ]; then
      epoch=$(date -d "$WHEN" +%s 2>/dev/null) || fail 2 "--when 을 읽지 못했다 : '$WHEN' (예 '2026-12-27 14:30')"
   else
      epoch=$(date +%s)
   fi
   ts=$(date -d "@$epoch" '+%F %T')
   src=manual; [ "$AUTO" -eq 1 ] && src=auto
   who=${WHO:-${FIELDLOG_WHO:-$(id -un 2>/dev/null)}}; who=$(clean "${who:--}" 64 2>/dev/null); who=${who// /_}; who=${who:--}
   if [ -n "$RUN" ]; then
      case "$RUN" in -) run=- ;; *[!0-9]*) fail 2 "--run 은 숫자 또는 - : '$RUN'" ;; *) run=$RUN ;; esac
   else
      run=$(hb_run)
   fi
   if write_blocked; then fail 1 "$WHY_BLOCKED"; fi
   ensure_file || fail 1 "기록 파일을 만들 수 없다 : $FILE"
   line=$(printf '%s\t%s\t%s\t%s\t%s\t%s\t%s' "$epoch" "$ts" "$src" "$KIND" "$who" "$run" "$what")
   #  ★ 한 번의 write : 줄 전체를 printf 한 번으로 O_APPEND 파일에 (줄 길이 < 4 kB 라 stdio 가 한 번에 내보낸다)
   { printf '%s\n' "$line"; } >> "$FILE" 2>/dev/null || fail 1 "기록 파일에 쓸 수 없다 : $FILE"
   [ "$QUIET" -eq 1 ] || printf '%s\n' "기록함 : $ts $src $KIND who=$who run=$run -- $what ($FILE)"
   return 0
}

#  사람이 읽는 꼴로 한 줄씩
show_lines() { awk -F'\t' '/^#/ || NF < 7 { next } { printf "%s  %-6s %-10s %-12s %-6s %s\n", $2, $3, $4, $5, $6, $7 }'; }

do_list() {
   local since=0 k ok=0
   if [ -n "$SINCE" ]; then since=$(date -d "$SINCE" +%s 2>/dev/null) || fail 2 "--since 를 읽지 못했다 : '$SINCE'"; fi
   if [ -n "$KIND" ]; then for k in $KINDS; do [ "$k" = "$KIND" ] && ok=1; done; [ "$ok" -eq 1 ] || fail 2 "모르는 kind : '$KIND'"; fi
   case "$LAST" in ''|*[!0-9]*) [ -z "$LAST" ] || fail 2 "--last 는 양의 정수 : '$LAST'" ;; esac
   [ -r "$FILE" ] || { [ "$QUIET" -eq 1 ] || echo "기록 없음 ($FILE)"; return 0; }
   awk -F'\t' -v s="$since" -v k="$KIND" '/^#/ || NF < 7 { next } $1+0 >= s+0 && (k == "" || $4 == k)' "$FILE" \
      | { if [ -n "$LAST" ]; then tail -n "$LAST"; else cat; fi; } | show_lines
   return 0
}

do_status() {
   local n=0 sz=0
   echo "fieldlog 상태  $(date '+%F %T')"
   echo "  파일   : $FILE$( [ "$EXPLICIT" -eq 1 ] && echo '  (FIELDLOG_FILE/--file 로 지정)')"
   if write_blocked; then echo "  쓰기   : ★ 막힘 -- $WHY_BLOCKED"; else echo "  쓰기   : 가능 (자동 기록 --auto 도 여기로 간다)"; fi
   echo "  heartbeat : $HB (지금 run $(hb_run))"
   if [ -r "$FILE" ]; then
      n=$(grep -vc '^#' "$FILE" 2>/dev/null); sz=$(stat -c %s "$FILE" 2>/dev/null)
      echo "  줄 수  : ${n:-0} (머리줄 제외) · ${sz:-0} 바이트 · 마지막 수정 $(stat -c %y "$FILE" 2>/dev/null | cut -c1-19)"
      echo "  마지막 5 줄 :"
      grep -v '^#' "$FILE" 2>/dev/null | tail -n 5 | show_lines | sed 's/^/    /'
   else
      echo "  줄 수  : 0 (파일 없음 -- 첫 기록 때 만든다)"
   fi
   echo "  손으로 남기기 : scripts/fieldlog.sh add --kind cable --what 'PMT 33 신호 케이블 재체결 (현장)'"
   return 0
}

case "$CMD" in
   add)    do_add ;;
   list)   do_list ;;
   status) do_status ;;
esac
exit 0
