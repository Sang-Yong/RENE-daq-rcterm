# 경희대(khu) 백업 서버 정리 — 2026-11-12

경희대 `renecomm@hep.khu.ac.kr:/store/cpnr-data/RENE` 는 관리자가 따로 있는 남의 서버다 (CLAUDE.md §8).
용량이 147 G 로 바닥나 사용자 지시로 **조사 → 후보 목록 → 사용자 승인 → dry-run → 삭제** 순서로 정리했다.
후보 목록 정본은 `khu-cleanup-20261112-candidates.tsv` (du 10^12 바이트, 전부 renecomm 소유). 경희대에도 `~/survey-20261112/` 에 같은 사본과 원시 조사 결과가 있다.

## 지운 것 (사용자 승인 "A 에서 로그사본만", 11-12 21:05 ~ 21:42)

| 경로 | 파일 | 크기 | 내용 |
|---|---|---|---|
| `Data/Data/LOG/log_production/` | 87,495 | 2.278 TB | 옛 DAQ PC production 로그 `.txt.gz` |
| `Data/Data/production/LOG/` | 176,979 | 1.488 TB | production · merge · Realtime 로그 `.txt.gz` |

삭제 전 전수 dry-run(`~/survey-20261112/dryrun-logs-20261112-2104.txt`) : 두 곳 모두 하위 디렉터리 없음, 264,474 파일 전부 renecomm 소유 `.txt.gz`. `rm -rf` 로그 `~/survey-20261112/delete-logs-20261112.log`.
결과 : `/store/cpnr-data` 여유 **134 G → 3,871 G (+3.74 TB)**, 사용률 100 % → 98 %.

## 지우지 않은 것 (사용자 결정 대기)

- A 나머지 : PRD 중첩 중복 5 런 0.67 TB (지울 때 `rsync -c -n -i` 전수 대조 뒤) · `_transfer_/004238/PRD` 0.17 TB · `RAW/empty/` 빈 디렉터리 1,913 개 · `Data/Data/LOG/log_merge/` 0.009 TB
- B 시험 런 0.14 TB · C 사용자 판단 3.26 TB (4423 · 4437 · `RAW/broken/` 001729 유일본 가능 · 2025-02 페어링 · CAEN DAQ 자료) · 정책 : 저장소 서버와 이중 보관인 RAW 445 런 18.2 TB + PRD 1,093 런 15.9 TB
- 절대 안 지울 것 : 4291 4293 4318 4372 4416 (aborted 이지만 물리 자료), onlbit NULL 옛 런

## 방법 (다음에 또 할 때)

1. `ssh khu` 에서 nohup 조사 스크립트(`~/survey-20261112/run.sh` 참고)로 du · find 결과를 홈에 남긴다 — `RENE/` 안에 임시 파일을 만들지 말 것.
2. 후보를 등급(A 로그·중복 / B 시험 런 / C 판단 / 정책)으로 나눠 사용자에게 보고하고 승인을 받는다.
3. 승인된 항목만 `find -printf "%y\t%u\t%s\t%f"` 로 소유자·종류·개수를 전수 확인(dry-run)하고, 전부 renecomm 소유일 때만 `rm` 을 nohup 으로 건다. df 전후를 로그에 남긴다.
