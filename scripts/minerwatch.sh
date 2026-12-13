#!/usr/bin/env bash
# minerwatch.sh -- DAQ PC 에 채굴기·위장 프로세스가 또 생기면 책임자에게 알린다. cron 이 10 분마다 부른다 (2026-10-09, CLAUDE.md §11.210).
#   읽기 전용. root 가 아니라서 세우지는 못한다 -- 징후를 잡아 메일을 보내고 /Data_ssd/LOG/minerwatch.log 에 남긴다.
#     minerwatch.sh              검사 + (징후가 있으면) 메일
#     minerwatch.sh --status     지금 징후만 찍는다 (메일 없음, 상태·기준선 파일 안 건드림)
#     minerwatch.sh --dry-run    검사 + 메일 본문을 찍되 보내지 않는다 (로그·상태·기준선 안 건드림)
#     minerwatch.sh --install-cron
#   징후 -- 강(strong) 은 [보안] 메일을 같은 징후 6 시간마다, 약(weak) 은 [보안·참고] 메일을 서명당 한 번만 (2026-12-14, §11.249) :
#     A  (강) 명령줄이 ./sshd ./rcu-sched ./kworker 처럼 상대 경로로 뜬 시스템 이름 (진짜는 /usr/sbin/sshd, 커널 스레드는 [rcu_sched])
#     B  /dev/shm · /tmp/.* · /var/tmp/.* 안의 실행 권한 파일. 파일마다 '소유자 크기 mtime 종류 경로' 와 판정 이유를 싣는다
#          강 : 경로에 숨은 성분(/.x/) · 시스템 이름 꼴(sshd rcu-sched kworker xmrig ...) · 실행 ELF(interpreter/statically linked/executable)
#               · 내용에 채굴 문자열(stratum+ xmrig randomx cryptonight supportxmr nanopool minexmr donate-level, 앞 SCAN_MB 만)
#               · 스크립트가 숨은 임시 경로(/dev/shm/. /tmp/. /var/tmp/.)를 참조하거나 curl|sh · wget|sh · base64 -d 꼴
#               · 어떤 프로세스 명령줄에 그 경로가 들어 있다 (이 스크립트의 조상은 뺀다)
#          약 : 나머지 (인터프리터 없는 공유 객체 · 평범한 스크립트 · 데이터). stat/file 이 실패하면 '확인 불가' 로 약에 싣는다
#     C  (강) 채굴 풀 포트(3333 3334 4444 5555 14444 45700. 7777 은 store ssh 라 제외)로 맺힌 TCP 연결
#     D  (참고) frontend·root 가 아닌 계정의 프로세스가 300 % CPU 넘게 10 분 이상. 메일 서명에 안 들어가고 로그만(바뀔 때)
#     N  (강) /dev/shm 이 noexec 로 마운트돼 있지 않다 (10-09 방어가 풀렸다)
#     L  ssh 로그인 (journalctl -t sshd -t sshd-session 의 Accepted). config/notify.params 의 minerwatch_login_users 가 있을 때만
#          강 : 허용 목록 밖 계정의 로그인.  약 : (계정, 주소 앞 두 옥텟) 짝이 처음 보임 -> 기준선 $LOGDIR/minerwatch.logins 에 더한다
#          기준선이 없으면 첫 회차는 journal 전체로 기준선만 만들고 알리지 않는다
#   시험 : MINERWATCH_PS · _SS · _FIND · _MOUNT · _JOURNAL 로 ps/ss/find/findmnt/journalctl 출력을, MINERWATCH_MAIL 로 send_mail,
#          MINERWATCH_PARAMS 로 notify.params 를 갈아끼운다.
set -u
DIR=$(cd "$(dirname "$0")/.." && pwd)
LOGDIR=${MINERWATCH_LOGDIR:-/Data_ssd/LOG}; LOG=$LOGDIR/minerwatch.log; STATE=$LOGDIR/minerwatch.state; LOGINS=$LOGDIR/minerwatch.logins
MAIL=${MINERWATCH_MAIL:-$DIR/tools/notify/send_mail.py}; PARAMS=${MINERWATCH_PARAMS:-$DIR/config/notify.params}
EVERY=${MINERWATCH_MAIL_EVERY:-21600}; CPU_HI=${MINERWATCH_CPU_HI:-300}; SCAN_MB=${MINERWATCH_SCAN_MB:-16}
PORTS='3333|3334|4444|5555|14444|45700'   # 7777 은 저장소 서버 ssh 포트라 뺀다
SYSNAMES='sshd|rcu[-_]sched|kworker.*|kthreadd|kswapd.*|crond|systemd.*|ksoftirqd.*|migration.*|xmrig.*|xmr-stak.*|minerd|cpuminer.*|kdevtmpfsi|kinsing'
MINE_RE='stratum\+|xmrig|randomx|cryptonight|supportxmr|nanopool|minexmr|donate-level'
SCRIPT_RE='(/dev/shm|/tmp|/var/tmp)/\.|(curl|wget)[^|]*\|[[:space:]]*(ba)?sh|base64[[:space:]]+(-d|--decode)'
DOCS="/Data_ssd/LOG/security-20261213/ (README) · CLAUDE.md §11.249"
TAB=$'\t'
MODE=run
case "${1:-}" in --status) MODE=status;; --dry-run) MODE=dry;; "") ;;
   --install-cron)
      cur=$(crontab -l 2>/dev/null); printf '%s\n' "$cur" | grep -q 'minerwatch.sh' && { echo "이미 등록돼 있다"; exit 0; }
      cp <(printf '%s\n' "$cur") "$HOME/crontab.bak-$(date +%Y%m%d%H%M%S)" 2>/dev/null
      { printf '%s\n' "$cur"; printf '# 채굴기·위장 프로세스 감시 (CLAUDE.md 11.210). 상태 : scripts/minerwatch.sh --status\n*/10 * * * * %s/scripts/minerwatch.sh >/dev/null 2>&1\n' "$DIR"; } | crontab - && echo "등록했다 (*/10)"; exit $? ;;
   -h|--help) sed -n '2,26p' "$0"; exit 0;; *) echo "모르는 옵션 : $1"; exit 1;; esac
[ "$MODE" = run ] && mkdir -p "$LOGDIR" 2>/dev/null
log() { [ "$MODE" = run ] && printf '%s %s\n' "$(date '+%F %T')" "$*" >> "$LOG"; return 0; }
st() { sed -n "s/^$1=//p" "$STATE" 2>/dev/null | tail -1; }        # 상태 파일 읽기. 옛 형식(sig= last_mail= 두 줄)도 그대로 읽힌다
md8() { printf '%s' "$1" | md5sum | cut -c1-8; }

ps_lines() { if [ -n "${MINERWATCH_PS:-}" ]; then cat "$MINERWATCH_PS"; else ps -eo pid=,user=,pcpu=,etimes=,args= 2>/dev/null; fi; }
ss_lines() { if [ -n "${MINERWATCH_SS:-}" ]; then cat "$MINERWATCH_SS"; else ss -tnH state established 2>/dev/null; fi; }
find_exec() { if [ -n "${MINERWATCH_FIND:-}" ]; then cat "$MINERWATCH_FIND"; else
   find /dev/shm -maxdepth 3 -type f -perm /111 2>/dev/null
   find /tmp /var/tmp -maxdepth 1 -name '.*' -type d 2>/dev/null | while read -r d; do find "$d" -maxdepth 2 -type f -perm /111 2>/dev/null; done; fi; }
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
classify() {   # $1 = 경로. 'S<TAB>줄' 또는 'W<TAB>줄' 을 낸다
   local f=$1 base=${1##*/} why="" owner="?" size="?" mt="?" typ="?" s
   case "$f" in */.*) why+="숨은 경로; ";; esac
   printf '%s' "$base" | grep -qxE "$SYSNAMES" && why+="시스템 이름 꼴; "
   if s=$(stat -c '%U %s %Y' -- "$f" 2>/dev/null); then
      read -r owner size mt <<< "$s"; mt=$(date -d "@$mt" '+%F %H:%M' 2>/dev/null || echo "$mt")
      typ=$(file -b -- "$f" 2>/dev/null)
      case "$typ" in ""|*"no read permission"*|*"cannot open"*) typ="확인 불가 (file 이 못 읽음)";; esac
      case "$typ" in ELF*) case "$typ" in *interpreter*|*"statically linked"*|*executable*) why+="실행 ELF; ";; esac;; esac
      if [ -r "$f" ]; then
         LC_ALL=C head -c $((SCAN_MB * 1048576)) -- "$f" 2>/dev/null | LC_ALL=C grep -aqiE "$MINE_RE" && why+="채굴 문자열; "
         case "$typ" in *script*|*text*) LC_ALL=C grep -aqE "$SCRIPT_RE" -- "$f" 2>/dev/null && why+="숨은 임시 경로·내려받아 실행 꼴; ";; esac
      fi
      typ=$(printf '%s' "$typ" | cut -d, -f1-2 | cut -c1-70)
   else typ="확인 불가 (stat 실패 -- 권한 또는 사라짐)"; fi
   printf '%s\n' "$PSOTHER" | grep -qF -- "$f" && why+="프로세스 명령줄에 있음; "
   if [ -n "$why" ]; then printf 'S\t  %s %s %s %s %s  (%s)\n' "$owner" "$size" "$mt" "$typ" "$f" "${why%; }"
   else printf 'W\t  %s %s %s %s %s\n' "$owner" "$size" "$mt" "$typ" "$f"; fi
}
BS=""; BW=""; BSP=""; BWP=""
while IFS= read -r f; do
   [ -n "$f" ] || continue
   out=$(classify "$f")
   case "$out" in S"$TAB"*) BS+="${out#S$TAB}"$'\n'; BSP+="$f"$'\n';; *) BW+="${out#W$TAB}"$'\n'; BWP+="$f"$'\n';; esac
done < <(find_exec)
BS=${BS%$'\n'}; BW=${BW%$'\n'}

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
   if [ -n "$1" ]; then out=$(journalctl -q -o short-iso -t sshd -t sshd-session --since "$1" 2>"$ef"); rc=$?
   else out=$(journalctl -q -o short-iso -t sshd -t sshd-session 2>"$ef"); rc=$?; fi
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

# ---- 본문과 서명 ----
body=""; sig=""
[ -n "$A" ]  && { body+="[A] 상대 경로로 뜬 시스템 이름 프로세스 (위장 의심)\n$A\n"; sig+="A$(md8 "$A")"; }
[ -n "$BS" ] && { body+="[B] /dev/shm · /tmp/.* 안의 수상한 실행 파일 (소유자 크기 mtime 종류 경로 (이유))\n$BS\n"; sig+="B$(md8 "$(printf '%s' "$BSP" | sort)")"; }
[ -n "$C" ]  && { body+="[C] 채굴 풀 포트($PORTS)로 맺힌 연결\n$C\n"; sig+="C$(printf '%s' "$C" | sed 's/.*://' | sort -u | md5sum | cut -c1-8)"; }
[ -n "$N" ]  && { body+="[N] /dev/shm 이 noexec 가 아니다\n$N\n"; sig+="N"; }
[ -n "$LS" ] && { body+="[L] 허용 목록($ALLOWED) 밖 계정의 ssh 로그인\n$LS\n"; sig+="L$(md8 "$LS_SIG")"; }
wbody=""; wsig=""
[ -n "$BW" ] && { wbody+="[B·참고] 임시 폴더의 실행 권한 파일 -- 실행 프로그램·채굴 문자열·숨은 경로 아님 (소유자 크기 mtime 종류 경로)\n$BW\n"; wsig="W$(md8 "$(printf '%s' "$BWP" | sort)")"; }
[ -n "$LW" ] && wbody+="[L·참고] 처음 보는 (계정, 주소 앞 두 옥텟) 의 ssh 로그인\n$LW\n"
dbody=""; [ -n "$D" ] && dbody="[D] (참고) 다른 계정의 고 CPU 프로세스 (${CPU_HI}% 이상, 10 분 이상)\n$D\n"

if [ "$MODE" = status ]; then
   if [ -z "$body" ]; then echo "강한 징후 없음"; else echo "== 강한 징후 (채굴기·위장 의심) =="; printf '%b' "$body"; fi
   [ -n "$wbody" ] && { echo "== 참고 (채굴기 징후 아님) =="; printf '%b' "$wbody"; }
   [ -n "$dbody" ] && printf '%b' "$dbody"
   [ -z "$body$wbody$dbody" ] && echo "징후 없음"
   if [ $LKEY = 0 ]; then echo "L : 꺼짐 (notify.params 에 minerwatch_login_users 없음)"
   elif [ -n "$JERR" ]; then echo "L : journal 을 못 읽음 -- $JERR"
   elif [ $LFIRST = 1 ]; then echo "L : 기준선 없음 (첫 회차에 journal 전체로 만들고 알리지 않는다). 허용 : $ALLOWED"
   else echo "L : 허용 계정 $ALLOWED · 기준선 $(wc -l < "$LOGINS") 짝 · 커서 $(st login_cursor)"; fi
   [ -f "$STATE" ] && echo "상태 : $(tr '\n' ' ' < "$STATE")"; exit 0
fi

prev=$(st sig); lastm=$(st last_mail); lastm=${lastm:-0}; wmailed=$(st weak_mailed); wseen=$(st weak_seen); dseen=$(st d_seen)
lcur=$(st login_cursor); lerr=$(st login_err); now=$(date +%s)
login_ok=1      # 로그인 항목을 실은 메일이 실패하면 커서·기준선을 그대로 두어 다음 회차에 다시 잡는다
dsig=""; [ -n "$D" ] && dsig=$(md8 "$(printf '%s\n' "$D" | awk '{print $2, $3}')")
save_state() { [ "$MODE" = run ] || return 0
   printf 'sig=%s\nlast_mail=%s\nweak_seen=%s\nweak_mailed=%s\nd_seen=%s\nlogin_cursor=%s\nlogin_err=%s\n' \
      "$1" "$2" "$wsig" "$wmailed" "$dsig" "$lcur" "$lerr" > "$STATE"; }
send() { python3 "$MAIL" --params "$PARAMS" --to routine --subject "$1" --body-file "$2" >> "$LOG" 2>&1; }   # $1 제목 $2 본문 파일

# 로그 : 강은 [WARN] 매 회차, 약·D·journal 사유는 바뀔 때만 [INFO]
if [ "$wsig" != "$wseen" ]; then
   if [ -n "$wsig" ]; then log "[INFO] 참고 $wsig : $(printf '%s' "$BW" | tr '\n' ';' | cut -c1-400)"
   elif [ -n "$wseen" ]; then log "[INFO] 참고 해소 (이전 $wseen)"; fi
fi
[ -n "$dsig" ] && [ "$dsig" != "$dseen" ] && log "[INFO] 고 CPU 참고 : $(printf '%s' "$D" | tr '\n' ';')"
[ -n "$JERR" ] && [ "$JERR" != "$lerr" ] && log "[INFO] ssh 로그인 검사 건너뜀 : $JERR"
lerr=$JERR

strong_sent=0; newsig=""; newlast=$lastm
if [ -z "$sig" ]; then
   [ -n "$prev" ] && log "[OK  ] 강한 징후 해소 (이전 $prev)"
else
   log "[WARN] 징후 $sig : $(printf '%b' "$body" | tr '\n' ';' | cut -c1-400)"
   newsig=$sig
   if [ "$sig" = "$prev" ] && [ $((now - lastm)) -lt "$EVERY" ]; then log "[MAIL] 생략 (같은 징후, $(( (now - lastm) / 60 )) 분 전)"
   else
      text="DAQ PC 에서 채굴기·위장 프로세스 징후가 보입니다 ($(date '+%F %T')). minerwatch 는 frontend 권한이라 세우지 못합니다 -- root 로 확인하세요.

$(printf '%b' "$body")"
      [ -n "$wbody" ] && text+="
(참고 -- 아래는 채굴기 징후가 아닙니다)
$(printf '%b' "$wbody")"
      text+="
무엇을 하면 되나 (root) :
  사건 기록·확인 순서 : $DOCS
  sudo bash /Data_ssd/LOG/security-20261009/cleanup-root.sh --dry-run   (대상 확인)  →  --dry-run 없이 실행
  정리 뒤 : sudo bash /Data_ssd/LOG/security-20261009/harden-root.sh --apply
지난 사례 : CLAUDE.md §11.209 (2026-09-10 sklee 계정 XMRig). 로그 : $LOG"
      if [ "$MODE" = dry ]; then printf '%s\n' "$text"; strong_sent=2
      elif send "[보안] 채굴기·위장 프로세스 징후 ($sig)" <(printf '%s\n' "$text"); then
         log "[MAIL] 보냄 $sig"; newlast=$now; strong_sent=1; [ -n "$wsig" ] && wmailed=$wsig
      else log "[WARN] 메일 실패"; [ -n "$LS$LW" ] && login_ok=0; fi
   fi
fi

# 약 : 강한 메일에 실리지 않았고, (파일 서명이 새것) 또는 (처음 보는 접속) 이면 한 번
wnew=0; [ -n "$wsig" ] && [ "$wsig" != "$wmailed" ] && wnew=1
if [ $strong_sent = 0 ] && { [ $wnew = 1 ] || [ -n "$LW" ]; }; then
   parts=""; [ $wnew = 1 ] && parts="임시 폴더의 실행 권한 파일"
   [ -n "$LW" ] && parts="${parts:+$parts · }처음 보는 ssh 접속"
   subj="[보안·참고] $parts (채굴기 징후 아님)"
   text="채굴기 징후가 아닙니다 ($(date '+%F %T')). 실행 프로그램·채굴 문자열·숨은 경로가 아닌 항목이라 참고로만 알립니다.
무엇이 보였나 : 아래 목록. 임시 폴더(/dev/shm 등)의 파일은 소유자에게 /dev/shm 밖(자기 홈)으로 옮기라고 하면 됩니다.
처음 보는 접속은 그 계정 주인이 맞는지만 확인하면 됩니다. 같은 항목으로는 다시 메일을 보내지 않습니다."
   [ -n "$sig" ] && text+="
(따로 보낸 [보안] 메일의 징후는 이것과 별개입니다.)"
   text+="

$(printf '%b' "$wbody")
자세한 것 : $DOCS. 로그 : $LOG"
   if [ "$MODE" = dry ]; then printf '%s\n' "$text"
   elif send "$subj" <(printf '%s\n' "$text"); then log "[MAIL] 참고 보냄 ${wsig:-L}"; [ -n "$wsig" ] && wmailed=$wsig
   else log "[WARN] 참고 메일 실패"; [ -n "$LW" ] && login_ok=0; fi
fi

# 로그인 기준선·커서 (메일이 실패하면 그대로 두어 다음 회차에 다시 잡는다)
if [ "$MODE" = run ] && [ $LKEY = 1 ] && [ -z "$JERR" ] && [ $login_ok = 1 ]; then
   [ -n "$LNEW" ] && printf '%s\n' "$LNEW" >> "$LOGINS"
   if [ $LFIRST = 1 ]; then touch "$LOGINS"; log "[INFO] ssh 로그인 기준선을 만들었다 ($(wc -l < "$LOGINS") 짝, 알리지 않음)"
      [ -n "$LS0" ] && log "[INFO] 기준선에 들어간 허용 목록 밖 로그인 : $(printf '%s' "$LS0" | tr '\n' ';' | cut -c1-400)"; fi
   [ -n "$LCUR_NEW" ] && lcur=$LCUR_NEW
   [ -z "$lcur" ] && lcur=$(date '+%Y-%m-%dT%H:%M:%S%z')
fi
save_state "$newsig" "$newlast"
exit 0
