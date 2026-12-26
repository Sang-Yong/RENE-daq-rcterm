#!/usr/bin/env bash
# minerwatch.sh -- DAQ PC 에 채굴기·위장 프로세스가 또 생기면 책임자에게 알린다. cron 이 10 분마다 부른다 (2026-10-09, CLAUDE.md §11.210).
#   읽기 전용. root 가 아니라서 세우지는 못한다 -- 징후를 잡아 메일을 보내고 /Data_ssd/LOG/minerwatch.log 에 남긴다.
#     minerwatch.sh              검사 + (징후가 있으면) 메일
#     minerwatch.sh --status     지금 징후만 찍는다 (메일 없음, 상태·기준선 파일 안 건드림)
#     minerwatch.sh --dry-run    검사 + 메일 본문을 찍되 보내지 않는다 (로그·상태·기준선 안 건드림)
#     minerwatch.sh --seed-weak  지금 보이는 약 항목을 '알린 것' 으로 기억만 한다 (메일 없음. 배포 첫 회차의 참고 메일을 피할 때)
#     minerwatch.sh --install-cron
#   강 메일 억제 : 같은 서명은 6 시간에 한 번. 단 강한 징후가 없는 회차가 2 번(MINERWATCH_REARM_RUNS) 이상 이어진 뒤 같은 서명이
#     다시 나타나면 6 시간 안이라도 '[보안] … 징후 재발' 로 보낸다 (정리 뒤 cron·watchdog 가 되살린 꼴). 한 회차만 빠졌다 돌아온 것은 생략.
#   징후 -- 강(strong) 은 [보안] 메일을 같은 징후 6 시간마다, 약(weak) 은 [보안·참고] 메일을 새 경로·새 접속이 생길 때만 (2026-12-14, §11.249) :
#     A  (강) 명령줄이 ./sshd ./rcu-sched ./kworker 처럼 상대 경로로 뜬 시스템 이름 (진짜는 /usr/sbin/sshd, 커널 스레드는 [rcu_sched])
#     B  /dev/shm · /tmp/.* · /var/tmp/.* 안의 실행 권한 파일. 파일마다 '소유자 크기 mtime 종류 경로' 와 판정 이유를 싣는다
#          강 : 경로에 숨은 성분(/.x/) · 시스템 이름 꼴(sshd rcu-sched kworker xmrig ...) · 실행 ELF(interpreter/statically linked/executable)
#               · 내용에 채굴 문자열(stratum+ xmrig randomx cryptonight supportxmr nanopool minexmr donate-level, 앞 SCAN_MB 만)
#               · 스크립트가 숨은 임시 경로(/dev/shm/. /tmp/. /var/tmp/.)를 참조하거나 curl|sh · wget|sh · base64 -d 꼴
#               · ELF 인데 어떤 프로세스 명령줄의 인자 하나가 그 경로와 같다 (스크립트는 'bash 경로' 로 돌아도 약, 이 스크립트의 조상은 뺀다)
#               · 실행 비트가 있는데 내용을 못 읽는 파일 (남이 못 읽게 막아 둔 실행 파일 -- 판정 불가) · stat 실패
#          약 : 나머지 (인터프리터 없는 공유 객체 · 평범한 스크립트 · 데이터). find 뒤에 사라진 파일은 그 회차에서 뺀다
#          약 메일은 알린 적 없는 경로가 생길 때만 ($LOGDIR/minerwatch.weak, 안 보인 지 7 일 지나면 잊는다)
#     C  (강) 채굴 풀 포트(3333 3334 4444 5555 14444 45700. 7777 은 store ssh 라 제외)로 맺힌 TCP 연결
#     D  (참고) frontend·root 가 아닌 계정의 프로세스가 300 % CPU 넘게 10 분 이상. 메일 서명에 안 들어가고 로그만(바뀔 때)
#     N  (강) /dev/shm 이 noexec 로 마운트돼 있지 않다 (10-09 방어가 풀렸다)
#     L  ssh 로그인 (journalctl _UID=0 _COMM=sshd-session|sshd 의 Accepted -- logger 로 넣은 거짓 줄은 _COMM 이 달라 안 걸린다). config/notify.params 의 minerwatch_login_users 가 있을 때만
#          강 : 허용 목록 밖 계정의 로그인.  약 : (계정, 주소 앞 두 옥텟) 짝이 처음 보임 -> 기준선 $LOGDIR/minerwatch.logins 에 더한다
#          기준선이 없으면 첫 회차는 journal 전체로 기준선만 만들고 알리지 않는다
#   시험 : MINERWATCH_PS · _SS · _FIND(줄마다) · _FIND0(NUL) · _MOUNT · _JOURNAL 로 ps/ss/find/findmnt/journalctl 출력을, MINERWATCH_MAIL 로 send_mail,
#          MINERWATCH_PARAMS 로 notify.params 를 갈아끼운다.
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
#  감시의 감시 : 회차를 끝까지 돌면 성공 표식 (scripts/watchdog-lib.sh, 2026-12-27). 없어도 죽지 않는다
# shellcheck source=/dev/null
. "$DIR/scripts/watchdog-lib.sh" 2>/dev/null; type wd_stamp >/dev/null 2>&1 || wd_stamp() { :; }
LOGDIR=${MINERWATCH_LOGDIR:-/Data_ssd/LOG}; LOG=$LOGDIR/minerwatch.log; STATE=$LOGDIR/minerwatch.state; LOGINS=$LOGDIR/minerwatch.logins; WEAKF=$LOGDIR/minerwatch.weak
MAIL=${MINERWATCH_MAIL:-$DIR/tools/notify/send_mail.py}; PARAMS=${MINERWATCH_PARAMS:-$DIR/config/notify.params}
EVERY=${MINERWATCH_MAIL_EVERY:-21600}; CPU_HI=${MINERWATCH_CPU_HI:-300}; SCAN_MB=${MINERWATCH_SCAN_MB:-16}; WEAK_FORGET_D=${MINERWATCH_WEAK_FORGET_D:-7}
PORTS='3333|3334|4444|5555|14444|45700'   # 7777 은 저장소 서버 ssh 포트라 뺀다
SYSNAMES='sshd|rcu[-_]sched|kworker.*|kthreadd|kswapd.*|crond|systemd.*|ksoftirqd.*|migration.*|xmrig.*|xmr-stak.*|minerd|cpuminer.*|kdevtmpfsi|kinsing'
MINE_RE='stratum\+|xmrig|randomx|cryptonight|supportxmr|nanopool|minexmr|donate-level'
SCRIPT_RE='(/dev/shm|/tmp|/var/tmp)/\.|(curl|wget)[^|]*\|[[:space:]]*(ba)?sh|base64[[:space:]]+(-d|--decode)'
DOCS="/Data_ssd/LOG/security-20261213/ (README) · CLAUDE.md §11.249"
TAB=$'\t'
MODE=run
case "${1:-}" in --status) MODE=status;; --dry-run) MODE=dry;; --seed-weak) MODE=seed;; "") ;;
   --install-cron)
      cur=$(crontab -l 2>/dev/null); printf '%s\n' "$cur" | grep -q 'minerwatch.sh' && { echo "이미 등록돼 있다"; exit 0; }
      cp <(printf '%s\n' "$cur") "$HOME/crontab.bak-$(date +%Y%m%d%H%M%S)" 2>/dev/null
      { printf '%s\n' "$cur"; printf '# 채굴기·위장 프로세스 감시 (CLAUDE.md 11.210). 상태 : scripts/minerwatch.sh --status\n*/10 * * * * %s/scripts/minerwatch.sh >/dev/null 2>&1\n' "$DIR"; } | crontab - && echo "등록했다 (*/10)"; exit $? ;;
   -h|--help) sed -n '2,32p' "$0"; exit 0;; *) echo "모르는 옵션 : $1"; exit 1;; esac
[ "$MODE" = run ] && mkdir -p "$LOGDIR" 2>/dev/null
log() { [ "$MODE" = run ] && printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; return 0; }
st() { sed -n "s/^$1=//p" "$STATE" 2>/dev/null | tail -1; }        # 상태 파일 읽기. 옛 형식(sig= last_mail= 두 줄)도 그대로 읽힌다
md8() { printf '%s' "$1" | md5sum | cut -c1-8; }

ps_lines() { if [ -n "${MINERWATCH_PS:-}" ]; then cat "$MINERWATCH_PS"; else ps -eo pid=,user=,pcpu=,etimes=,args= 2>/dev/null; fi; }
ss_lines() { if [ -n "${MINERWATCH_SS:-}" ]; then cat "$MINERWATCH_SS"; else ss -tnH state established 2>/dev/null; fi; }
find_exec() {   # NUL 로 끊어 낸다 (경로에 개행이 있어도 한 파일). 시험 픽스처는 줄마다 경로
   if [ -n "${MINERWATCH_FIND0:-}" ]; then cat "$MINERWATCH_FIND0"; elif [ -n "${MINERWATCH_FIND:-}" ]; then tr '\n' '\0' < "$MINERWATCH_FIND"; else
   find /dev/shm -maxdepth 3 -type f -perm /111 -print0 2>/dev/null
   find /tmp /var/tmp -maxdepth 1 -name '.*' -type d -print0 2>/dev/null | while IFS= read -r -d '' d; do find "$d" -maxdepth 2 -type f -perm /111 -print0 2>/dev/null; done; fi; }
mount_opts() { if [ -n "${MINERWATCH_MOUNT:-}" ]; then cat "$MINERWATCH_MOUNT" 2>/dev/null; else findmnt -no OPTIONS /dev/shm 2>/dev/null; fi; }

PSOUT=$(ps_lines)
# 내 조상(cron 의 sh, 사람이 띄운 셸)의 명령줄에 경로가 들어 있어도 '실행 중' 으로 읽지 않게 뺀다
anc=" "; p=$$; while [ -n "$p" ] && [ "$p" -gt 1 ] 2>/dev/null; do anc+="$p "; p=$(ps -o ppid= -p "$p" 2>/dev/null | tr -d ' '); done
PSOTHER=$(printf '%s\n' "$PSOUT" | awk -v a="$anc" 'index(a, " "$1" ") == 0')

A=$(printf '%s\n' "$PSOUT" | awk '{cmd=$5; if (cmd ~ /^\.\/(sshd|rcu[-_]sched|kworker|kthreadd|kswapd|crond|systemd|ksoftirqd|migration)$/) print "  pid "$1" "$2" cpu "$3"% up "$4"s : "$5" "$6}')
C=$(ss_lines | awk -v P="^($PORTS)$" '{n=split($4,r,":"); if (r[n] ~ P) print "  -> "$4}' | sort | uniq -c | sed 's/^ *\([0-9]*\) /  x\1 /')
D=$(printf '%s\n' "$PSOUT" | awk -v hi="$CPU_HI" '$2!="frontend" && $2!="root" && $3+0>=hi && $4+0>=600 {print "  pid "$1" "$2" cpu "$3"% up "int($4/60)"m : "$5" "$6}')
opts=$(mount_opts | head -1); N=""
[ -n "$opts" ] && case ",$opts," in *,noexec,*) ;; *) N="  /dev/shm 마운트 옵션 : $opts  (noexec 가 없다 -- 임시 폴더의 파일을 실행할 수 있다)";; esac

# ---- B : 파일마다 강/약 판정 ----
dispof() { local d=${1//\\/\\\\}; printf '%s' "${d//$'\n'/\\\\n}"; }   # 본문은 printf %b 로 찍히므로 \ 와 개행을 한 번 더 감싼다 (찍히면 '\n')
# 그 경로가 실행 중인가 : 명령(첫 인자)이 그 경로이거나, 동적 로더(ld-linux · ld.so · ld-musl)가 그 경로를 인자로 띄웠을 때만.
#   'file · md5sum · ldd 경로' 처럼 잠깐 들여다보는 명령은 실행이 아니다 (그 회차에만 강이 되어 [보안] 메일이 나가는 것을 막는다)
inps() { P=$1 awk 'BEGIN { p = ENVIRON["P"] } { if ($5 == p) { f = 1; exit }
   if ($5 ~ /(^|\/)(ld-linux[^\/]*|ld\.so[^\/]*|ld-musl[^\/]*)$/) for (i = 6; i <= NF; i++) if ($i == p) { f = 1; exit } } END { exit !f }' <<< "$PSOTHER"; }
classify() {   # $1 = 경로. 'S<TAB>줄' · 'W<TAB>줄' · 'X'(find 뒤에 사라짐 -- 이번 회차에서 빼고 다음 회차에 다시 본다)
   local f=$1 base=${1##*/} disp; disp=$(dispof "$1"); local why="" owner="?" size="?" mt="?" typ="?" s elf=0
   case "$f" in */.*) why+="숨은 경로; ";; esac
   printf '%s' "$base" | grep -qxE "$SYSNAMES" && why+="시스템 이름 꼴; "
   if s=$(stat -c '%U %s %Y' -- "$f" 2>/dev/null); then
      read -r owner size mt <<< "$s"; mt=$(date -d "@$mt" '+%F %H:%M' 2>/dev/null || echo "$mt")
      if [ -r "$f" ]; then
         typ=$(file -b -- "$f" 2>/dev/null)
         case "$typ" in ""|*"no read permission"*|*"cannot open"*) typ="판정 불가 (file 이 못 읽음)"; why+="내용을 판정할 수 없음 (file 실패); ";; esac
         LC_ALL=C head -c $((SCAN_MB * 1048576)) -- "$f" 2>/dev/null | LC_ALL=C grep -aqiE "$MINE_RE" && why+="채굴 문자열; "
         case "$typ" in *script*|*text*) LC_ALL=C grep -aqE "$SCRIPT_RE" -- "$f" 2>/dev/null && why+="숨은 임시 경로·내려받아 실행 꼴; ";; esac
      else typ="읽기 권한 없음"; why+="내용을 읽을 수 없어 판정 불가 -- 남이 못 읽게 막아 둔 실행 파일; "; fi
      case "$typ" in ELF*) elf=1; case "$typ" in *interpreter*|*"statically linked"*|*static-pie*|*executable*) why+="실행 ELF; ";; esac;; esac
      typ=$(printf '%s' "$typ" | cut -d, -f1-2 | cut -c1-70)
   elif [ ! -e "$f" ] && [ ! -L "$f" ]; then
      [ -n "$why" ] || { echo X; return 0; }        # 이름·경로 규칙에 안 걸린 사라진 파일은 싣지 않는다
      typ="사라짐 (find 뒤에 없어짐)"
   else typ="판정 불가 (stat 실패)"; why+="stat 실패 -- 판정 불가; "; fi
   # 명령줄 규칙은 ELF 만 (noexec 인 /dev/shm 의 스크립트는 'bash 경로' 로만 돌 수 있어 그것만으로는 수상하지 않다 -- 스크립트는 내용 규칙이 판정)
   [ $elf = 1 ] && inps "$f" && why+="프로세스 명령줄에 있음; "
   if [ -n "$why" ]; then printf 'S\t  %s %s %s %s %s  (%s)\n' "$owner" "$size" "$mt" "$typ" "$disp" "${why%; }"
   else printf 'W\t  %s %s %s %s %s\n' "$owner" "$size" "$mt" "$typ" "$disp"; fi
}
BS=""; BSP=""; WP=(); WL=()          # 약은 경로(WP)·줄(WL) 을 짝으로 둔다 -- 알린 적 있는 경로만 거르려고
while IFS= read -r -d '' f; do
   [ -n "$f" ] || continue
   out=$(classify "$f"); disp=$(dispof "$f")
   case "$out" in X) ;; S"$TAB"*) BS+="${out#S$TAB}"$'\n'; BSP+="$disp"$'\n';; *) WP+=("$disp"); WL+=("${out#W$TAB}");; esac
done < <(find_exec)
BS=${BS%$'\n'}
BW=""; for i in "${!WL[@]}"; do BW+="${WL[$i]}"$'\n'; done; BW=${BW%$'\n'}

# ---- L : ssh 로그인 ----
LKEY=0; ALLOWED=""
if [ -f "$PARAMS" ] && grep -qE '^[[:space:]]*minerwatch_login_users[[:space:]]*=' "$PARAMS" 2>/dev/null; then
   ALLOWED=$(sed -n 's/^[[:space:]]*minerwatch_login_users[[:space:]]*=//p' "$PARAMS" | tail -1 | sed 's/#.*//' | xargs)
   [ -n "$ALLOWED" ] && LKEY=1
fi
LS=""; LW=""; LNEW=""; LFIRST=0; LCUR_NEW=""; JERR=""; LS_SIG=""; LS0=""
journal_lines() {   # $1 = --since 값 (빈 값이면 전체). 실패하면 '__JERR__ 사유' 한 줄을 내고 1 (서브셸이라 변수로 못 돌려준다)
   if [ -n "${MINERWATCH_JOURNAL:-}" ]; then
      [ -f "$MINERWATCH_JOURNAL" ] || { echo "__JERR__ MINERWATCH_JOURNAL 파일 없음"; return 1; }; cat "$MINERWATCH_JOURNAL"; return 0; fi
   command -v journalctl >/dev/null 2>&1 || { echo "__JERR__ journalctl 명령 없음"; return 1; }
   local ef out rc; ef=$(mktemp 2>/dev/null) || { echo "__JERR__ mktemp 실패"; return 1; }
   if [ -n "$1" ]; then out=$(journalctl -q -o short-iso _UID=0 _COMM=sshd-session _COMM=sshd --since "$1" 2>"$ef"); rc=$?
   else out=$(journalctl -q -o short-iso _UID=0 _COMM=sshd-session _COMM=sshd 2>"$ef"); rc=$?; fi
   if [ $rc -ne 0 ] || grep -qiE 'insufficient permissions|no journal files' "$ef"; then
      echo "__JERR__ journalctl 실패 (rc $rc) : $(head -c 160 "$ef" | tr '\n' ' ')"; rm -f "$ef"; return 1; fi
   rm -f "$ef"; printf '%s\n' "$out"
}
if [ $LKEY = 1 ]; then
   cur=$(st login_cursor); since=""
   if [ -f "$LOGINS" ]; then
      if [ -n "$cur" ] && e=$(date -d "$cur" +%s 2>/dev/null); then since=$(date -d "@$((e - 60))" '+%F %T'); else since="1 hour ago"; fi
   else LFIRST=1; cur=""; fi
   jl=$(journal_lines "$since"); jrc=$?
   if [ $jrc -ne 0 ]; then JERR=$(printf '%s\n' "$jl" | sed -n 's/^__JERR__ //p' | head -1); JERR=${JERR:-"journal 을 못 읽음 (rc $jrc)"}; fi
   if [ -z "$JERR" ]; then
      # 'ts user ip method' 로 줄이고, 커서보다 늦은 줄만 (커서를 1 분 겹쳐 읽으므로 여기서 중복을 거른다)
      acc=$(printf '%s\n' "$jl" | grep -a ' Accepted ' | sed -nE 's/^([^ ]+) .* Accepted ([^ ]+) for ([^ ]+) from ([^ ]+) port .*/\1 \3 \4 \2/p' \
            | awk -v c="$cur" 'c == "" || $1 > c')
      if [ -n "$acc" ]; then
         LCUR_NEW=$(printf '%s\n' "$acc" | awk '{print $1}' | sort | tail -1)
         rows=$(printf '%s\n' "$acc" | awk -v al=" $ALLOWED " -v bf="$LOGINS" '
            BEGIN { while ((getline l < bf) > 0) { split(l, x, " "); known[x[1]" "x[2]] = 1 } }
            { ip=$3; if (ip ~ /:/) { n=split(ip, h, ":"); net=h[1]":"h[2] } else { split(ip, o, "."); net=o[1]"."o[2] }
              k=$2" "net; line="  계정 "$2" 주소 "ip" ("net") 방법 "$4" 시각 "$1
              if (index(al, " "$2" ") == 0) { print "S\t"line"\t"k" "$4; if (!(k in known)) { known[k]=1; print "N\t"k" "$1" "$4 } }
              else if (!(k in known)) { known[k]=1; print "W\t"line; print "N\t"k" "$1" "$4 } }')
         LS=$(printf '%s\n' "$rows" | awk -F'\t' '$1=="S"{print $2}')
         LS_SIG=$(printf '%s\n' "$rows" | awk -F'\t' '$1=="S"{print $3}' | sort -u)
         LW=$(printf '%s\n' "$rows" | awk -F'\t' '$1=="W"{print $2}')
         LNEW=$(printf '%s\n' "$rows" | awk -F'\t' '$1=="N"{print $2}')
      fi
      if [ $LFIRST = 1 ]; then LS0=$LS; LS=""; LS_SIG=""; LW=""; fi     # 첫 회차는 기준선만 만들고 알리지 않는다
   fi
fi

# ---- 약 : 알린 적 있는 경로 집합 ($WEAKF, 줄마다 '마지막으로 본 epoch<TAB>경로') ----
#   새 경로가 생길 때만 참고 메일. 크기·mtime 이 바뀌어도 같은 경로면 다시 보내지 않는다. 안 보인 지 WEAK_FORGET_D 일 지난 경로는 잊는다.
now=$(date +%s)
declare -A KNOWN=()
if [ -f "$WEAKF" ]; then while IFS="$TAB" read -r t pth; do [[ "$t" =~ ^[0-9]+$ ]] && [ -n "$pth" ] && KNOWN["$pth"]=$t; done < "$WEAKF"   # 시각 칸이 숫자가 아닌 줄은 버린다
elif [ ${#WP[@]} -gt 0 ] && [ -n "$(st weak_mailed)" ] && \
     [ "$(st weak_mailed)" = "W$(md8 "$(printf '%s\n' "${WP[@]}" | sort)")" ]; then   # 1 라운드 형식 상태 : 그때 알린 목록이 지금과 같으면 알린 것으로 친다
   for pth in "${WP[@]}"; do KNOWN["$pth"]=$now; done; WEAK_MIGRATED=1
fi
WNEWP=(); BWNEW=""
for i in "${!WP[@]}"; do [ -n "${KNOWN[${WP[$i]}]+x}" ] || { WNEWP+=("${WP[$i]}"); BWNEW+="${WL[$i]}"$'\n'; }; done
BWNEW=${BWNEW%$'\n'}
mark_weak() { for pth in "$@"; do KNOWN["$pth"]=$now; done; }    # 알렸다 / 지금 보인다
save_weak() { [ "$MODE" = run ] || [ "$MODE" = seed ] || return 0
   local tmp="$WEAKF.tmp.$$" k
   { for k in "${!KNOWN[@]}"; do [ $((now - ${KNOWN[$k]:-0})) -lt $((WEAK_FORGET_D * 86400)) ] && printf '%s\t%s\n' "${KNOWN[$k]}" "$k"; done; } | sort -k2 > "$tmp" && mv -f "$tmp" "$WEAKF"; }

if [ "$MODE" = seed ]; then
   mkdir -p "$LOGDIR"; mark_weak "${WP[@]}"; save_weak
   echo "지금 보이는 약 항목 ${#WP[@]} 개를 '알린 것' 으로 심었다 -> $WEAKF (메일 없음)"; printf '%s\n' "$BW"
   [ -n "$A$BS$C$N" ] && echo "★ 강한 징후가 있다 -- 이것은 심지 않는다 (다음 회차에 [보안] 메일이 나간다). scripts/minerwatch.sh --status 로 볼 것"
   exit 0
fi

# ---- 본문과 서명 ----
body=""; sig=""
[ -n "$A" ]  && { body+="[A] 상대 경로로 뜬 시스템 이름 프로세스 (위장 의심)\n$A\n"; sig+="A$(md8 "$A")"; }
[ -n "$BS" ] && { body+="[B] /dev/shm · /tmp/.* 안의 수상한 실행 파일 (소유자 크기 mtime 종류 경로 (이유))\n$BS\n"; sig+="B$(md8 "$(printf '%s' "$BSP" | sort)")"; }
[ -n "$C" ]  && { body+="[C] 채굴 풀 포트($PORTS)로 맺힌 연결\n$C\n"; sig+="C$(printf '%s' "$C" | sed 's/.*://' | sort -u | md5sum | cut -c1-8)"; }
[ -n "$N" ]  && { body+="[N] /dev/shm 이 noexec 가 아니다\n$N\n"; sig+="N"; }
[ -n "$LS" ] && { body+="[L] 허용 목록($ALLOWED) 밖 계정의 ssh 로그인\n$LS\n"; sig+="L$(md8 "$LS_SIG")"; }
WHEAD="[B·참고] 임시 폴더의 실행 권한 파일 -- 실행 프로그램·채굴 문자열·숨은 경로 아님 (소유자 크기 mtime 종류 경로)"
wall=""; [ -n "$BW" ] && wall+="$WHEAD\n$BW\n"; [ -n "$LW" ] && wall+="[L·참고] 처음 보는 (계정, 주소 앞 두 옥텟) 의 ssh 로그인\n$LW\n"
wnewbody=""; [ -n "$BWNEW" ] && wnewbody+="$WHEAD\n$BWNEW\n"; [ -n "$LW" ] && wnewbody+="[L·참고] 처음 보는 (계정, 주소 앞 두 옥텟) 의 ssh 로그인\n$LW\n"
dbody=""; [ -n "$D" ] && dbody="[D] (참고) 다른 계정의 고 CPU 프로세스 (${CPU_HI}% 이상, 10 분 이상)\n$D\n"

if [ "$MODE" = status ]; then
   if [ -z "$body" ]; then echo "강한 징후 없음"; else echo "== 강한 징후 (채굴기·위장 의심) =="; printf '%b' "$body"; fi
   [ -n "$wall" ] && { echo "== 참고 (채굴기 징후 아님) -- 새 항목 ${#WNEWP[@]} 개 / 전체 ${#WP[@]} 개 =="; printf '%b' "$wall"; }
   [ -n "$dbody" ] && printf '%b' "$dbody"
   [ -z "$body$wall$dbody" ] && echo "징후 없음"
   if [ $LKEY = 0 ]; then echo "L : 꺼짐 (notify.params 에 minerwatch_login_users 없음)"
   elif [ -n "$JERR" ]; then echo "L : journal 을 못 읽음 -- $JERR"
   elif [ $LFIRST = 1 ]; then echo "L : 기준선 없음 (첫 회차에 journal 전체로 만들고 알리지 않는다). 허용 : $ALLOWED"
   else echo "L : 허용 계정 $ALLOWED · 기준선 $(wc -l < "$LOGINS") 짝 · 커서 $(st login_cursor)"; fi
   [ -f "$STATE" ] && echo "상태 : $(tr '\n' ' ' < "$STATE")"; exit 0
fi

# 상태 : sig = 지금 강 서명(없으면 빈 값) · last_sig/last_mail = 마지막으로 보낸 강 서명과 시각 (해소 뒤에도 남긴다)
prev=$(st sig); lastm=$(st last_mail); lastm=${lastm:-0}; lastsig=$(st last_sig)
[ -z "$lastsig" ] && [ "$lastm" != 0 ] && lastsig=$prev        # 옛 형식(sig= last_mail= 두 줄) : 그 sig 가 마지막으로 보낸 것
clr=$(st clear_runs); [[ "$clr" =~ ^[0-9]+$ ]] || clr=0          # 강한 징후가 없던 회차가 몇 번 이어졌나 (옛 형식·1·2 라운드 형식엔 없다 -> 0)
REARM=${MINERWATCH_REARM_RUNS:-2}   # 해소가 이만큼 회차 이어진 뒤 같은 서명이 다시 나타나면 6 시간 안이라도 '재발' 로 보낸다
wseen=$(st weak_seen); dseen=$(st d_seen); lcur=$(st login_cursor); lerr=$(st login_err)
login_ok=1      # 로그인 항목을 실은 메일이 실패하면 커서·기준선을 그대로 두어 다음 회차에 다시 잡는다
dsig=""; [ -n "$D" ] && dsig=$(md8 "$(printf '%s\n' "$D" | awk '{print $2, $3}')")
wsig=""; [ ${#WNEWP[@]} -gt 0 ] && wsig="W$(md8 "$(printf '%s\n' "${WNEWP[@]}" | sort)")"
save_state() { [ "$MODE" = run ] || return 0
   local c=0; [ -z "$sig" ] && c=$((clr + 1))
   printf 'sig=%s\nlast_mail=%s\nlast_sig=%s\nclear_runs=%s\nweak_seen=%s\nd_seen=%s\nlogin_cursor=%s\nlogin_err=%s\n' \
      "$sig" "$lastm" "$lastsig" "$c" "$wsig" "$dsig" "$lcur" "$lerr" > "$STATE.tmp.$$" && mv -f "$STATE.tmp.$$" "$STATE"; }
send() { python3 "$MAIL" --params "$PARAMS" --to routine --subject "$1" --body-file "$2" >> "$LOG" 2>&1; }   # $1 제목 $2 본문 파일

# 로그 : 강은 [WARN] 매 회차, 새 약 항목·D·journal 사유는 바뀔 때만 [INFO]
[ -n "$wsig" ] && [ "$wsig" != "$wseen" ] && log "[INFO] 참고 새 항목 $wsig : $(printf '%s' "$BWNEW" | tr '\n' ';' | cut -c1-400)"
[ -n "${WEAK_MIGRATED:-}" ] && log "[INFO] 1 라운드 상태(weak_mailed)에서 알린 약 목록을 옮겼다 (${#WP[@]} 개)"
[ -n "$dsig" ] && [ "$dsig" != "$dseen" ] && log "[INFO] 고 CPU 참고 : $(printf '%s' "$D" | tr '\n' ';')"
[ -n "$JERR" ] && [ "$JERR" != "$lerr" ] && log "[INFO] ssh 로그인 검사 건너뜀 : $JERR"
lerr=$JERR

# 지금 보이는 약 경로 중 이미 알린 것은 '마지막으로 본 시각' 만 갱신
for pth in "${WP[@]}"; do [ -n "${KNOWN[$pth]+x}" ] && KNOWN["$pth"]=$now; done

strong_sent=0
if [ -z "$sig" ]; then
   [ -n "$prev" ] && log "[OK  ] 강한 징후 해소 (이전 $prev)"
else
   log "[WARN] 징후 $sig : $(printf '%b' "$body" | tr '\n' ';' | cut -c1-400)"
   again=""; [ "$sig" = "$lastsig" ] && [ "$clr" -ge "$REARM" ] && again=" 재발"     # 정리 뒤 cron·watchdog 가 같은 자리에 되살린 꼴
   if [ "$sig" = "$lastsig" ] && [ $((now - lastm)) -lt "$EVERY" ] && [ -z "$again" ]; then log "[MAIL] 생략 (같은 징후, $(( (now - lastm) / 60 )) 분 전)"
   else
      text="DAQ PC 에서 채굴기·위장 프로세스 징후가 보입니다 ($(date '+%F %T')). minerwatch 는 frontend 권한이라 세우지 못합니다 -- root 로 확인하세요.

$(printf '%b' "$body")"
      [ -n "$wall" ] && text+="
(참고 -- 아래는 채굴기 징후가 아닙니다)
$(printf '%b' "$wall")"
      [ -n "$again" ] && text+="
★ 재발 : 같은 징후가 ${clr} 회차(약 $((clr * 10)) 분) 없다가 다시 나타났다 -- 정리 뒤 cron·watchdog 가 되살렸을 수 있다 (그 계정의 crontab · @reboot · systemd 사용자 타이머 · ~/.bashrc 를 볼 것)."
      text+="
무엇을 하면 되나 (root) :
  사건 기록·확인 순서 : $DOCS
  sudo bash /Data_ssd/LOG/security-20261009/cleanup-root.sh --dry-run   (대상 확인)  →  --dry-run 없이 실행
  정리 뒤 : sudo bash /Data_ssd/LOG/security-20261009/harden-root.sh --apply
지난 사례 : CLAUDE.md §11.209 (2026-09-10 sklee 계정 XMRig). 로그 : $LOG"
      if [ "$MODE" = dry ]; then printf '%s\n' "$text"; strong_sent=2
      elif send "[보안] 채굴기·위장 프로세스 징후$again ($sig)" <(printf '%s\n' "$text"); then
         log "[MAIL] 보냄$again $sig"; lastm=$now; lastsig=$sig; strong_sent=1; mark_weak "${WP[@]}"
         mapfile -t _sp < <(printf '%s' "$BSP"); mark_weak "${_sp[@]}"   # 강으로 알린 경로가 나중에 약으로 내려와도 다시 안 알린다
      else log "[WARN] 메일 실패"; [ -n "$LS$LW" ] && login_ok=0; fi
   fi
fi

# 약 : 강한 메일에 실리지 않았고, 알린 적 없는 경로 또는 처음 보는 접속이 있으면 한 번
if [ $strong_sent = 0 ] && { [ ${#WNEWP[@]} -gt 0 ] || [ -n "$LW" ]; }; then
   parts=""; [ ${#WNEWP[@]} -gt 0 ] && parts="임시 폴더의 실행 권한 파일"
   [ -n "$LW" ] && parts="${parts:+$parts · }처음 보는 ssh 접속"
   subj="[보안·참고] $parts (채굴기 징후 아님)"
   text="채굴기 징후가 아닙니다 ($(date '+%F %T')). 실행 프로그램·채굴 문자열·숨은 경로가 아닌 항목이라 참고로만 알립니다.
무엇이 보였나 : 아래 목록(새로 보인 것만). 임시 폴더(/dev/shm 등)의 파일은 소유자에게 /dev/shm 밖(자기 홈)으로 옮기라고 하면 됩니다.
처음 보는 접속은 그 계정 주인이 맞는지만 확인하면 됩니다. 같은 항목으로는 다시 메일을 보내지 않습니다."
   [ -n "$sig" ] && text+="
(따로 보낸 [보안] 메일의 징후는 이것과 별개입니다.)"
   text+="

$(printf '%b' "$wnewbody")
자세한 것 : $DOCS. 로그 : $LOG"
   if [ "$MODE" = dry ]; then printf '%s\n' "$text"
   elif send "$subj" <(printf '%s\n' "$text"); then log "[MAIL] 참고 보냄 ${wsig:-L}"; mark_weak "${WNEWP[@]}"
   else log "[WARN] 참고 메일 실패"; [ -n "$LW" ] && login_ok=0; fi
fi

# 로그인 기준선·커서 (메일이 실패하면 그대로 두어 다음 회차에 다시 잡는다)
if [ "$MODE" = run ] && [ $LKEY = 1 ] && [ -z "$JERR" ] && [ $login_ok = 1 ]; then
   if [ -n "$LNEW" ] || [ $LFIRST = 1 ]; then
      { cat "$LOGINS" 2>/dev/null; [ -n "$LNEW" ] && printf '%s\n' "$LNEW"; } > "$LOGINS.tmp.$$" && mv -f "$LOGINS.tmp.$$" "$LOGINS"; fi
   if [ $LFIRST = 1 ]; then
      if [ -n "$lcur" ]; then lv="[WARN]"; log "[WARN] ssh 로그인 기준선 파일($LOGINS)이 없어졌다 -- journal 로 다시 만든다 ($(wc -l < "$LOGINS") 짝, 알리지 않음)"
      else lv="[INFO]"; log "[INFO] ssh 로그인 기준선을 만들었다 ($(wc -l < "$LOGINS") 짝, 알리지 않음)"; fi
      [ -n "$LS0" ] && log "$lv 기준선에 들어간 허용 목록 밖 로그인 : $(printf '%s' "$LS0" | tr '\n' ';' | cut -c1-400)"
   fi
   [ -n "$LCUR_NEW" ] && lcur=$LCUR_NEW
   [ -z "$lcur" ] && lcur=$(date '+%Y-%m-%dT%H:%M:%S%z')
fi
save_weak
save_state
[ "$MODE" = run ] && wd_stamp minerwatch     # 검사 회차를 끝까지 돌았다 (--status · --dry-run · --seed-weak 은 남기지 않는다)
exit 0
