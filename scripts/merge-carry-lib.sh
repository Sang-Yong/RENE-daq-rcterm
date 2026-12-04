# shellcheck shell=bash
# =====================================================================
#  merge-carry-lib.sh - merge 매크로의 carry(다음 서브런에 넘길 SADC 위치)를
#  '믿을 수 있는가' 로 가려 읽는 공통 함수.  postrun · runcheck · tailfinish 가 source 한다.
#
#  왜 필요한가 (2026-12-04, 동굴 1.3 Hz 런 4470 · 4472)
#    merge_FADC_SADC_v3_5v.cc 는 SADC 번호가 max 를 넘으면 새 파일을 열지 않은 채
#    남은 FADC 사건마다 SADC 포인터만 올려 rc 0 으로 끝나고, 부풀린
#        final SADC = (max+1) + ...
#    를 찍는다. 그 값을 다음 서브런의 carry 로 쓰면 '없는 SADC 파일' 로 rc 1 이 나거나,
#    파일이 생긴 뒤에는 엉뚱한 자리에서 시작해 사건을 조용히 잃는다.
#    final SADC > max 이면 그 merge 에서 FADC 사건이 하나 이상 짝 없이 버려졌다는 뜻이다
#    (매크로 L342 · L357-361 을 읽어 확인. 4470 의 부풀림 571 건이 모두 이 식과 일치).
#
#  규칙
#    - 로그에 [POSTRUN] 표지 줄이 있으면(새 postrun · runcheck · tailfinish 가 남긴다)
#      그 줄의 next= 가 정본이다.
#    - 없는 옛 로그는 'Processing merge_...cc(run,max,n,S,E,T,"dir")' 줄에서 max 를 읽어
#      final SADC <= max 이면 믿는다. max 를 못 읽으면 예전처럼 믿는다.
#      final SADC > max (부풀림) 이거나 final 이 없으면(실패) 그보다 앞 로그로 거슬러 간다.
#      앞 로그가 부풀린 것이면 그 로그의 입력도 부풀린 값이었으므로 역시 거슬러 간다.
#    - 앞선(뒤처진) 포인터에서 시작하는 것은 안전하다 : 매크로는 트리거 번호로 맞추므로
#      FADC 보다 뒤에 있는 SADC 사건은 [CORRECTING] 으로 하나씩 넘기거나(차이 1000 이하)
#      이진 탐색으로 건너뛴다(1000 초과, 파일 밖이면 다음 SADC 파일). 앞지른 포인터만 위험하다.
# =====================================================================

MC_WINDOW=${MC_WINDOW:-30}      # 믿을 수 있는 로그를 찾아 거슬러 올라갈 서브런 상한

#  로그 하나를 읽는다. 한 번의 awk 로 끝낸다 (로그가 NFS 에 있다)
#  결과 : MC_MAX MC_IN_S MC_IN_E MC_IN_T MC_FIN_S MC_FIN_E MC_FIN_T
#         MC_VERDICT MC_NX_S MC_NX_E MC_NX_T  (없는 것은 빈 문자열)
mc_parse() {             # 로그 파일
   MC_MAX=""; MC_IN_S=""; MC_IN_E=""; MC_IN_T=""
   MC_FIN_S=""; MC_FIN_E=""; MC_FIN_T=""
   MC_VERDICT=""; MC_NX_S=""; MC_NX_E=""; MC_NX_T=""
   [ -r "$1" ] || return 1
   local out
   out=$(awk '
      /merge_FADC_SADC[A-Za-z0-9_]*\.cc\(/ {
         s = $0; sub(/.*merge_FADC_SADC[A-Za-z0-9_]*\.cc\(/, "", s); sub(/\).*/, "", s)
         n = split(s, a, ",")
         if (n >= 6) { mx = a[2]; is = a[4]; ie = a[5]; it = a[6] }
      }
      /^final SADC = /                && fs == "" { fs = $4 }
      /^final SADC_evt = /            && fe == "" { fe = $4 }
      /^final before_SADC_trgnum = /  && ft == "" { ft = $4 }
      /^\[POSTRUN\] / {
         vd = ""; nx = ""
         for (i = 2; i <= NF; i++) {
            if ($i ~ /^verdict=/) { vd = substr($i, 9) }
            if ($i ~ /^next=/)    { nx = substr($i, 6) }
            if ($i ~ /^max=/)     { pmx = substr($i, 5) }
         }
         pv = vd; pn = nx
      }
      END {
         printf "MC_MAX=%s\nMC_IN_S=%s\nMC_IN_E=%s\nMC_IN_T=%s\n", mx, is, ie, it
         printf "MC_FIN_S=%s\nMC_FIN_E=%s\nMC_FIN_T=%s\n", fs, fe, ft
         printf "MC_VERDICT=%s\nMC_NEXT=%s\nMC_PMAX=%s\n", pv, pn, pmx
      }' "$1" 2>/dev/null)
   local line k v nx="" pmx=""
   while IFS= read -r line; do
      k=${line%%=*}; v=${line#*=}
      case "$v" in *[!0-9,a-z_-]*) v="" ;; esac       # 숫자 · 표지어 말고는 버린다
      case "$k" in
         MC_MAX)     MC_MAX=$v ;;
         MC_IN_S)    MC_IN_S=$v ;;
         MC_IN_E)    MC_IN_E=$v ;;
         MC_IN_T)    MC_IN_T=$v ;;
         MC_FIN_S)   MC_FIN_S=$v ;;
         MC_FIN_E)   MC_FIN_E=$v ;;
         MC_FIN_T)   MC_FIN_T=$v ;;
         MC_VERDICT) MC_VERDICT=$v ;;
         MC_NEXT)    nx=$v ;;
         MC_PMAX)    pmx=$v ;;
      esac
   done <<< "$out"
   [ -n "$pmx" ] && MC_MAX=$pmx                      # 표지 줄의 max 가 이긴다 (좀비 재시도는 max 가 다르다)
   if [ -n "$nx" ]; then
      IFS=, read -r MC_NX_S MC_NX_E MC_NX_T <<< "$nx"
   fi
   return 0
}

#  부풀린 merge 인가 (final SADC > max). max 를 모르면 아니라고 본다
mc_inflated() {          # (mc_parse 결과로)
   [ -n "$MC_FIN_S" ] && [ -n "$MC_MAX" ] && [ "$MC_FIN_S" -gt "$MC_MAX" ] 2>/dev/null
}

#  표지 줄 한 줄을 만든다
mc_marker() {            # verdict max S E T [덧붙일 말]
   printf '[POSTRUN] verdict=%s max=%s next=%s,%s,%s %s\n' "$1" "$2" "$3" "$4" "$5" "${6:-}"
}

#  서브런 N 에 쓸 믿을 수 있는 carry 를 찾는다.
#    finder : '찾기함수 run sub' 가 로그 경로를 찍는 함수 이름 (스크립트마다 찾는 자리가 다르다)
#  결과 : MC_S MC_E MC_T 와 MC_FROM (어디서 왔는지 한 줄), MC_K (carry 를 읽은 로그의 서브런, 없으면 -1)
#  반환 : 0 찾음 · 1 직전(N-1) 로그가 아예 없다 (예전 동작을 그대로 쓰라)
#         3 로그는 있으나 MC_WINDOW 안에 믿을 것이 없다 (MC_S..T 에 (N-1,0,0) 을 넣어 준다)
mc_trusted_carry() {     # run N finder
   local rn=$1 n=$2 finder=$3 k f g lo
   MC_S=""; MC_E=""; MC_T=""; MC_FROM=""; MC_K=-1
   [ "$n" -le 0 ] && { MC_S=0; MC_E=0; MC_T=0; MC_FROM="서브런 0 (0,0,0)"; return 0; }
   f=$("$finder" "$rn" "$(( n - 1 ))") || { MC_FROM="서브런 $((n-1)) 로그 없음"; return 1; }
   lo=$(( n - MC_WINDOW )); [ "$lo" -lt 0 ] && lo=0
   for (( k = n - 1; k >= lo; k-- )); do
      if [ "$k" -ne $(( n - 1 )) ]; then
         f=$("$finder" "$rn" "$k") || continue      # 가운데 로그가 없어도 더 앞은 뒤처진 쪽이라 안전하다
      fi
      mc_parse "$f" || continue
      if [ -n "$MC_VERDICT" ]; then
         if [ "$MC_VERDICT" != defer ] && [ -n "$MC_NX_S" ] && [ -n "$MC_NX_E" ] && [ -n "$MC_NX_T" ]; then
            MC_S=$MC_NX_S; MC_E=$MC_NX_E; MC_T=$MC_NX_T; MC_K=$k
            MC_FROM="서브런 $k 로그의 표지 (verdict=$MC_VERDICT)"
            return 0
         fi
         continue
      fi
      [ -n "$MC_FIN_S" ] && [ -n "$MC_FIN_E" ] && [ -n "$MC_FIN_T" ] || continue   # 실패한 merge
      mc_inflated && continue                                                     # 부풀림
      local fs=$MC_FIN_S fe=$MC_FIN_E ft=$MC_FIN_T
      #  옛 로그 : 앞 로그가 부풀린 것이면 이 로그의 입력도 부풀린 값이었다
      if [ "$k" -gt 0 ] && g=$("$finder" "$rn" "$(( k - 1 ))"); then
         mc_parse "$g"
         if [ -z "$MC_VERDICT" ] && mc_inflated; then continue; fi
      fi
      MC_S=$fs; MC_E=$fe; MC_T=$ft; MC_K=$k
      if [ "$k" -eq $(( n - 1 )) ]; then MC_FROM="서브런 $k 로그"
      else MC_FROM="서브런 $k 로그 (그 뒤 $(( n - 1 - k )) 개는 부풀었거나 실패해 건너뜀)"; fi
      return 0
   done
   MC_S=$(( n - 1 )); MC_E=0; MC_T=0
   MC_FROM="믿을 수 있는 로그가 서브런 $((n-1)) 부터 ${MC_WINDOW} 개 안에 없다 -> SADC 파일 $((n-1)) 처음부터 (뒤처진 쪽이라 안전)"
   return 3
}

#  merge 로그에서 FADC 사건 수를 추정한다 : 첫 FADC 트리거 ~ 마지막 FADC 트리거 폭.
#  매크로는 FADC 사건 수를 찍지 않는다. FADC 트리거가 빠짐없이 이어진다고 가정한 추정이다.
#  결과 : MC_EST_FADC MC_MERGED (모르면 빈 문자열)
mc_counts() {            # 로그 파일
   MC_EST_FADC=""; MC_MERGED=""
   local out
   out=$(awk '
      /^\[START\] / && f == "" { s = $0; if (sub(/.*FADC trg # = /, "", s)) { sub(/,.*/, "", s); f = s } }
      /^\[END\] fadc trg #= / { l = $NF }
      /^Total merged events = / { m = $NF }
      END { printf "%s %s %s\n", f, l, m }' "$1" 2>/dev/null)
   local f l m
   read -r f l m <<< "$out"
   case "$f$l" in ''|*[!0-9]*) ;; *) [ "$l" -ge "$f" ] && MC_EST_FADC=$(( l - f + 1 )) ;; esac
   case "$m" in ''|*[!0-9]*) ;; *) MC_MERGED=$m ;; esac
   return 0
}

#  로그에서 열지 못한 SADC 파일 번호 (없으면 빈 문자열)
mc_bad_sadc() {          # 로그 파일
   sed -n 's/.*Cannot open SADC file or ZOMBIE: SADC_[0-9]*\.root\.\([0-9]*\).*/\1/p' "$1" 2>/dev/null \
      | tail -1 | sed 's/^0*\([0-9]\)/\1/'
}
