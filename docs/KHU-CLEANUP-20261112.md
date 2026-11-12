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

## 2 차 후보 — 전수 대조 결과 (11-12 23:0x~23:3x, 읽기 전용)

사용자 지시 "PRD 중첩 중복도 전수 대조하고 지워도 되는 것들에 대해 리스트를 만들어줘 내가 확인한 뒤에 지우자". 목록은 `docs/khu-cleanup-20261112-round2.tsv`, md5 원본은 `docs/khu-cleanup-20261112-md5-{khu,scratch}.txt` (khu 쪽은 `~/survey-20261112/md5-khu-B.{sh,txt}`).

| 판정 | 무엇 | 크기 | 근거 |
|---|---|---|---|
| 지워도 됨 | `Data/Data/LOG/log_merge/` | 8.67 GB (147,561 개) | 1 차에 지운 것과 같은 옛 merge 로그 사본, 전부 renecomm |
| 지워도 됨 | 시험 런 30 개 (드릴 4433~4436 · 빛샘 4406~4414 4418~4422 · 기록 제외 4428 4430 4373 4378 4271 4273 4274 4276 4277 4279 4281 4284) RAW+PRD | 138.7 GB | `/scratch/RAW` 와 **md5 전수 일치 1,032 파일, 다른 것 0, khu 에만 있는 것 0** (/scratch 쪽에만 `.backup_done` 28 개와 4281·4284 의 PRD 가 더 있음) |
| 지워도 됨 (크기 대조만) | `RAW/broken/002140` · `RAW/broken/001410` | 14.5 GB · 0.2 MB | 외장하드 RENE-ALL-008 · RENE-ALL-001 기록과 파일 수·바이트 일치. 하드가 없어 md5 는 못 함 |
| 정리만 (용량 0) | PRD 중첩 8 개 = **전부 심볼릭 링크** (`PRD -> .` 5 개 · 끊어진 링크 3 개) · `PRD/00313-/` 빈 디렉터리 · `RAW/empty/` 3 MB | 0 | ★ 1 차 조사의 "PRD 중첩 중복 0.67 TB" 는 자기 자신을 가리키는 링크를 따라 두 번 센 오류다. 실제 중복 파일은 없다 (`du -s` 와 `du -sL` 이 같음) |
| 지우지 않음 | 중첩이지만 부모가 빈 `PRD/003014·004230·004231·004232·004234·004237/PRD/` · `RAW/broken/001729` (256 GB, 유일본) | — | |
| 이미 사라짐 | `_transfer_/004238/PRD` 171 GB | 0 | 11-12 17:07:42 에 비워져 있었다. 우리 스크립트(run.sh · delete-logs.sh)에는 `_transfer_` 를 지우는 줄이 없고, 그 시각 root 세션(192.168.0.4, 15:26~19:54)이 열려 있었다 → 관리자 작업으로 추정 |

합계 : 지워도 됨 **약 162 GB** (log_merge 8.7 + 시험 런 138.7 + broken 14.5). 큰 몫은 여전히 '정책' 항목(저장소 서버와 이중 보관인 RAW 445 런 18.2 TB · PRD 1,093 런 15.9 TB)이다.

**방법.** 심볼릭 링크는 `find -printf %y` 와 `readlink` 로, 시험 런은 khu 와 /scratch 양쪽에서 `md5sum` 목록을 만들어 경로로 join (`cmp-md5.sh`), broken 둘은 `docs/backup-disks/*.tsv` 의 파일 수·바이트와 대조. 교훈 : 디렉터리 안을 셀 때 `-type l` 을 따로 세지 않으면 자기 링크가 중복으로 보인다.
