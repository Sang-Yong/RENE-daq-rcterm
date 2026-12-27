#!/bin/bash 

SELFDIR=$(cd "$(dirname "$0")" 2>/dev/null && pwd)   # 현장 작업 기록용 (끝 줄)
NOTICEDIR="/home/frontend/DAQ/NOTICE/nkfadc500_CNU/notice"
FADCDIR="${NOTICEDIR}/test/nkfadc500"
SADCDIR="${NOTICEDIR}/test/m64adc"

cd ${NOTICEDIR}

source notice_env.sh 


# SADC
cd ${SADCDIR}
root -l -b -q sadc_.C

# FADC
cd ${FADCDIR}
root -l -b -q fadc_.C

# 현장 작업 기록 (scripts/fieldlog.sh, 2026-12-27, best-effort : 없거나 실패해도 무해, 종료코드는 위 그대로).
# usb-recover.sh 가 부를 때는 NOTICE_NO_FIELDLOG=1 (그쪽이 한 줄로 남긴다)
RC=$?; [ "${NOTICE_NO_FIELDLOG:-0}" = 1 ] || timeout 5 bash "$SELFDIR/../scripts/fieldlog.sh" add --kind notice --auto --quiet --what "src/NOTICE_CODE_RUN.sh 보드 재설정 (SADC sadc_.C -> FADC fadc_.C, 마지막 종료코드 $RC)" </dev/null >/dev/null 2>&1; exit $RC
