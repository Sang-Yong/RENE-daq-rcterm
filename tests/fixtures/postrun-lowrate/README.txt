실물 merge 로그 사본 (run 4470, 2026-12-03~04, /scratch/DAQ_LOG/Merge_log). tests/postrun-lowrate.test.sh 가 쓴다.
  subrun598  rc 0 이지만 final SADC 601 > max 600 (부풀림). 가운데 반복 줄은 잘랐다 (원본 80 kB)
  subrun600  rc 0, final SADC 601 <= max 602 (정상)
  subrun602  rc 1, 부풀린 carry(683) 가 가리킨 SADC 파일이 없다 -> Cannot open SADC file
  subrun1439 rc 1, 마지막 SADC 파일이 좀비 (로테이션 때 pkill)
