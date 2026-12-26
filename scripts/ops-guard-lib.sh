#!/usr/bin/env bash
# ---------------------------------------------------------------------
#  ops-guard-lib.sh -- 운영 디렉터리가 아닌 저장소 사본에서는 실제 알람·메일을 내지 않는다 (2026-12-27)
#
#  왜 : 시험·검토용 사본(work-web · worktree · scratchpad 사본)에서 돌린 스크립트가 진짜 daq-alarm 을 울리거나
#       진짜 메일을 보낸 일이 세 번 있었다 (CLAUDE.md 11.212 · 11.231 · 2026-12-27 05:04 검토 중 실험실 알람 1~2 분).
#
#  표식  ${DAQ_OPS_MARK:-/Data/LOG/ops-repo.path}  한 줄 = 운영 저장소의 절대 경로
#        표식이 있고, 그 경로(readlink -f)가 지금 스크립트의 저장소 뿌리(readlink -f)와 다르면 '운영 아님'.
#        ★ 표식이 없거나 비었거나 못 읽으면 예전처럼 동작한다 (fail-open -- 새 PC 에서 알람이 조용히 꺼지면 안 된다)
#  풀기  DAQ_ALLOW_NONOPS=1  (시험이 가짜 소리·가짜 SMTP 를 끼우고 진짜 논리를 볼 때만)
#
#  잠그는 곳은 물리적 부작용 두 곳뿐 : daq-alarm.sh --raise/--loop · send_mail.py 실제 발송 (같은 판정을 python 으로 따로 한다)
#  그리고 daq-notify.sh 가 망 단절이라 send_mail 을 거치지 않고 운영 큐에 바로 쌓는 길.
# ---------------------------------------------------------------------
OPS_STATE=nomark; OPS_MARK=""; OPS_MARK_REPO=""; OPS_SELF=""; OPS_WARN=""
ops_guard_eval() {        # $1 = 이 스크립트의 저장소 뿌리
   local r
   OPS_MARK=${DAQ_OPS_MARK:-/Data/LOG/ops-repo.path}
   OPS_STATE=nomark; OPS_MARK_REPO=""; OPS_WARN=""
   OPS_SELF=$(readlink -f "${1:-.}" 2>/dev/null) || OPS_SELF=${1:-.}
   [ -f "$OPS_MARK" ] && [ -r "$OPS_MARK" ] || return 0
   OPS_MARK_REPO=$(head -n 1 "$OPS_MARK" 2>/dev/null | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')
   [ -n "$OPS_MARK_REPO" ] || return 0
   #  ★ 절대 경로가 아니면 cwd 에 따라 판정이 갈린다 -- 표식 없음으로 보고(잠그지 않는다) 경고만 (3 회전)
   case "$OPS_MARK_REPO" in /*) ;; *) OPS_WARN="표식 내용이 절대 경로가 아니다 ('$OPS_MARK_REPO') -- 표식 없음으로 본다"; OPS_MARK_REPO=""; return 0 ;; esac
   r=$(readlink -f "$OPS_MARK_REPO" 2>/dev/null) || r=$OPS_MARK_REPO
   if [ "$r" = "$OPS_SELF" ]; then OPS_STATE=ops; else OPS_STATE=nonops; fi
   return 0
}
#  막아야 하면 0
ops_guard_blocked() {
   ops_guard_eval "$1"
   [ "$OPS_STATE" = nonops ] && [ "${DAQ_ALLOW_NONOPS:-0}" != 1 ]
}
#  --status 에 쓰는 한 줄
ops_guard_line() {        # $1 = 저장소 뿌리
   ops_guard_eval "$1"
   case "$OPS_STATE" in
      ops)    echo "운영 표식 : $OPS_MARK -> $OPS_MARK_REPO (이 판은 운영)" ;;
      nonops) echo "운영 표식 : $OPS_MARK -> $OPS_MARK_REPO (이 판 $OPS_SELF 은 운영 아님 -- 실제 알람·메일 잠김$( [ "${DAQ_ALLOW_NONOPS:-0}" = 1 ] && echo ', 단 DAQ_ALLOW_NONOPS=1 로 풀림'))" ;;
      *)      echo "운영 표식 : $OPS_MARK (표식 없음 -- 잠그지 않는다)${OPS_WARN:+  ★ $OPS_WARN}" ;;
   esac
}
