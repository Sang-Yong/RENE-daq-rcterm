---
name: rene-code-change
description: "RENE-daq-rcterm 저장소의 코드(bash 스크립트 · ROOT 매크로 · python 도구 · 시험)를 고치고 배포하는 순서와 금지 목록. 작업 클론 work-web 에서 고치기, 시험 먼저 돌리기, 픽스처는 실물 출력으로, 커밋 서식, 운영 디렉터리 pull, 저장소 서버 .new+mv 배포, 감시자가 부르는 파일의 배포 시점을 다룬다. '스크립트 고쳐', '기능 추가', '테스트', '배포' 에 쓴다. code-reviewer 의 검토 기준도 여기 있다."
---

# 코드 변경 — 어디서, 어떤 순서로, 무엇을 금지하나

`code-engineer` 와 `code-reviewer` 가 같이 따른다. 왜 이런 규칙인가: 운영 디렉터리에서 수집이 돌고 있고, cron 과 감시자가 그 파일을 매 분 읽는다. 돌고 있는 파일을 제자리에서 바꾸면 bash 가 어긋난 바이트를 읽어 죽는다(§11.185 · 11.186). 그래서 "다른 곳에서 고치고 새 inode 로 바꿔 끼운다" 가 전부다.

## 1. 작업 순서

```bash
cd /home/frontend/DAQ/work-web && git status --short && git log --oneline -1      # 깨끗한지, 운영과 같은 커밋인지
bash tests/<관련>.test.sh | tail -2          # 기준선. 없으면 새 시험을 만든다
# 고친다 (한 커밋에 한 가지)
bash -n <스크립트>; bash tests/<관련>.test.sh | tail -2
git add <파일>; git commit -m "<type>: <imperative English summary>

<why, one or two lines>

Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>"       # 서명 줄은 세션이 알려 주는 것을 그대로 쓴다 (이 예와 다르면 그쪽이 맞다)
cd /home/frontend/DAQ/RENE-daq-rcterm && git pull -q --ff-only /home/frontend/DAQ/work-web main && git log --oneline -1
```
`type` 은 `fix` `feat` `docs` `test` `refactor`. 운영 쪽에 미커밋 변경이 있어 pull 이 막히면 그 파일이 생성물(docs 사본·disks.tsv)인지 보고 work-web 에 복사한 뒤 `git checkout --`.

## 2. 배포 규칙

| 대상 | 방법 | 왜 |
|---|---|---|
| 운영 디렉터리 | `git pull --ff-only` | git 은 새 inode 로 만든다. 도는 bash 는 옛 파일을 붙든다 |
| 저장소 서버 (code9/code10) | `scp … .new` → `ssh store 'chmod +x … && mv -f …'` | `scp` 제자리 덮어쓰기는 같은 inode |
| 감시자가 부르는 `daq-notify.sh` `usb-recover.sh` | 알람이 울리지 않을 때 pull | 사건 순간과 겹치면 반쪽을 읽는다 |
| cron 이 부르는 스크립트 | pull 뒤 `cd / && env -i … <스크립트> --status` 로 한 번 | 환경변수·상대 경로 함정 |
| 도는 배치 | 다음 실행부터 적용된다. 지금 도는 것에는 반영 안 됨 | — |
| pull 시각 | 알람이 없고 도는 회차가 끝난 것을 본 뒤, 5 분 회차 경계(±40 초) · extwatch 가 도는 :x2 · :x7 분 · 로테이션 ±10 분을 피해서 | cron 이 그 파일을 읽는 순간과 겹치지 않게. 조건을 스크립트 하나로 묶어 하나라도 어긋나면 멈추게 한다 |
| 새 코드가 옛 상태를 이어받는 자리 | pull 뒤 첫 cron 회차와 첫 로테이션을 본다 (상태 파일 · 열려 있던 알림 · 기준 파일) | 옛 판이 쓴 상태에 새 판이 기대는 칸이 없을 수 있다 — 2026-12-28 에는 옛 판의 런 QA 에 첫 판정 시각이 없어 `dq_runqa` 보고가 하루 비었다 |
| 배포 기록 | `scripts/fieldlog.sh add --kind config --what '<무엇을 배포> (운영 <해시>)'` | 배포도 개입이다. 다음 런의 런 QA 보고와 나중의 원인 추적이 이 줄에 기댄다 |

## 3. 금지 목록 (리뷰어의 반려 기준)

1. 운영 디렉터리에서 소스 편집.
2. `pgrep -f` / `pkill -f`. 저장소 경로의 `rcterm`, `$( )` 서브셸, 조상 argv, 감시 명령줄의 대상 이름까지 다섯 가지로 오탐한다. `pgrep -x`, PID, 잠금 보유자(`fuser`)로.
3. `--dry-run` 이 메일·시트·하드·하드웨어에 닿는 것. 미리보기는 바깥에 흔적을 남기지 않는다. **시험 · probe · 재현도 같다** — §6 의 실행 격리를 거치지 않은 실행은 반려 사유다. 두 번 겪었다 : 알림 경로(`WEBSUMMARY_NOTIFY`·`NOTIFY_LOG` 류)를 갈아끼우지 않은 probe 가 운영 `daq-notify.sh` 를 불러 `/Data/LOG/daq-notify.log` 에 `run 4300` 가짜 사건을 남겼고(10-10 02:40, 메일은 params 가 없어 rc=2 로 안 나간 것뿐), 가짜 알림기를 **소스에 없는 환경변수 이름**으로 넘긴 검토 probe 가 실험실 알람을 실제로 울렸다(12-27 05:04).
4. 알림·감시 스크립트가 실패로 종료코드≠0 을 내는 것. 감시가 스스로 넘어지면 없느니만 못하다.
5. `mv` 로 파일시스템을 넘는 이동. rsync → `rsync -c -n -i` 대조 → 삭제. 같은 파일시스템의 `mv -T` 만 예외.
6. awk 프로그램 안 주석의 따옴표(한글 주석도 코드다). `local a=$1 b="${a}"` (b 가 빈다). `NR==FNR` 에 빈 첫 파일. `printf "$var"` (`%` 가 서식이 된다 → `printf '%s'`/`'%b'`).
7. 시험 픽스처를 추측으로 쓰는 것. 실제 명령 출력을 복사한다(`ss` 는 state 필터를 주면 열이 하나 줄고, runcatalog 시각은 텍스트, 수집 중 런은 stime NULL).
8. `--status` 가 상태 파일을 바꾸거나 큐를 소비하는 것.
9. 시트의 남의 행 수정, 경희대 서버 삭제, 자격증명을 저장소에 넣기.
10. 시험 스위트를 병렬로 돌리는 것(서버 쪽 `other_backup()` 이 서로 잡는다), heredoc 명령줄에 감시 대상 이름.
11. 방화벽·cron 제거·프로세스 종료·마운트처럼 **자기 코드 밖에 영향을 주는 규칙을 우리 의존 목록과 대조하지 않고 넣는 것.** 왜: 2026-10-09 에 채굴 풀 포트 목록에 7777 을 넣어 저장소 서버 ssh(10.0.0.10:7777)가 끊겼다. 대조할 목록 — ssh store 7777 · 이 PC sshd 50022 · NFS 2049/111/892 · DAQ 7809/7814/7815 · SMTP 465/587 · 경희대 ssh · 구글 API 443. 목록에 없는 값이라도 "지금 맺힌 연결(`ss -tn`)에 그 포트가 있는가" 를 한 번 본다.
12. 시험·스크립트의 grep 패턴에서 한글 사이에 `.` / `.*` 를 쓰는 것. GNU grep 3.6 이 UTF-8 로캘에서 `.` 로 일부 한글(횟·확·회)을 못 맞춘다(2026-12-08 mailq-send 시험). `grep -F` 를 여러 단으로 쓰거나 `LC_ALL=C`. 알람·메일을 띄우는 자식 프로세스는 잠금 fd 를 `9>&-` 로 닫는다(mailq-send 알람 자식이 잠금을 물려받은 사례).

## 4. 리뷰 산출물

```
판정: 승인 | 고치면 승인 | 반려
- <파일>:<줄> <문제> — 재현: <명령/입력> — 방향: <한 줄>
시험: <스위트> <통과/전체> (직접 돌림)
```

## 5. 시험 작성 요령

- `mktemp -d` 샌드박스, 실데이터·실메일·구글·하드웨어 무접촉. 외부 명령은 환경변수로 갈아끼운다(`*_PS` `*_SS` `*_MAIL` 같은 식).
- `env -i PATH=… HOME=…` 로 cron 환경 한 번.
- 깨졌을 때 왜인지 한 줄을 시험 이름에 담는다(`"C 3333 연결 x2"`).
- 시험이 고치려는 결함을 실제로 지키는지 본다 : 고치기 전 코드(또는 결함을 되살린 변이)에 돌리면 실패해야 한다. 통과 수만 맞는 시험은 상태 기계를 지키지 못한다(12-27 dqwatch 검토에서 변이 셋이 68/68 로 통과했다).
- git 이력을 읽는 시험(`dqjudge-state` · `autonomy-drill` · `postrun-lowrate` 처럼 옛 커밋의 파일을 꺼내 견주는 것)은 `git archive` 사본에서 돌리면 그 칸만 실패한다 — 이력이 있는 clone(`git clone -q --no-hardlinks <작업 클론> <스크래치>`)에서 돌린다 (2026-12-28 : 사본 121/1 → clone 126/0).
- `$HOME` 이나 crontab 에 쓰는 명령(`--install-cron` 류)을 부르는 시험은 가짜 `crontab` 만이 아니라 `HOME=$T` 까지 격리한다 (2026-12-28 : extwatch 시험이 실제 홈에 1 바이트 `crontab.bak-*` 37 개를 남겼다).

## 6. 실행 격리 — 시험 · probe · 재현을 돌리기 전에

왜 : 알림 스크립트는 '실패해도 조용히 rc 0' 이 원칙(금지 4)이라, 가짜를 잘못 넘겨도 아무 오류 없이 진짜가 불린다. 옵션 · 환경변수 이름은 틀릴 수 있으므로 **이름에 기대지 말고 바깥으로 나가는 끝을 파일째 바꾼다.**

1. 구현자가 아닌 실행(검토 · 재현 · 오케스트레이터의 확인)은 격리 사본에서만 한다 : `git archive <커밋> | tar -x -C <스크래치>/<이름>` (git 이력을 읽는 시험만은 이력이 있는 clone 에서, §5). worktree · 운영 디렉터리에서는 읽기만. 구현자가 자기 worktree 에서 돌리는 시험 스위트는 스위트가 아래 2~4 를 스스로 지킬 때만 예외다.
2. 사본에서 무엇이든 돌리기 **전에** `scripts/daq-alarm.sh` 와 `tools/notify/send_mail.py` 를 '불린 사실만 파일에 적고 rc 0' 인 기록기로 바꾼다. 시트 · 드라이브 · crontab · ssh 를 부르는 것도 같은 식으로. 기록기는 `--dry-run` · `--status` 호출만은 원본으로 넘긴다 — 보내지 않는 호출이고 시험이 그 출력을 읽으므로, 삼키면 통과하던 시험이 실패한다(2026-12-27 : 기록기가 `send_mail.py --dry-run` 을 삼켜 스위트 하나가 54/2 로 보였다).
3. 가짜를 옵션 · 환경변수로 넘길 때는 소스에서 그 이름을 grep 으로 확인하고, **첫 실행 직후 가짜가 불렸는지(기록 파일)와 운영 흔적이 그대로인지**를 본다. 운영 흔적 = `/Data/LOG/daq-notify.log` 줄 수 · `scripts/daq-alarm.sh --status` · 메일 큐 대기 수 · `crontab -l | md5sum` · 감시 작업 폴더의 mtime. 끝날 때 한 번 더 재서 보고에 전후를 적는다. 운영 로그는 크기 · mtime 이 아니라 **관련 사건 줄 수**로 견준다 — 실제 사건 줄(정상 런 교체 등)이 그 사이에 끼어든다(2026-12-28 11:45). 빈 값(`X=`)은 `${X:-기본}` 을 끄지 못한다 — 가짜는 빈 값이 아니라 기록기 경로로 넘긴다(2026-12-28 검토 probe 가 빈 `EXTWATCH_NOTIFY=` 로 사본의 진짜 `daq-notify.sh` 를 불렀고, 운영 표식이 메일 · 알람을 막았다).
4. 사본 안의 운영 절대 경로(`/Data/LOG` · `/Data_ssd/LOG` · `/scratch`)는 grep 으로 찾아 임시 경로로 넘긴다. 실제 crontab 을 바꾸는 명령(`--install-cron` 류)은 돌리지 않는다.
5. 마지막 그물 : 운영 표식(`/Data/LOG/ops-repo.path`)이 가리키는 저장소가 아니면 `daq-alarm.sh` 는 소리를 내지 않고(`daq-alarm.nonops.log` 에만 적는다) `send_mail.py` 는 rc 7 로 보내지 않는다. **표식이 없거나 절대 경로가 아니면 잠기지 않으므로(fail-open) 이것만 믿지 않는다** — 1 ~ 4 를 먼저 지킨다. 운영 디렉터리를 옮기면 표식도 고친다(`scripts/chainwatch.sh --status` 의 '운영 표식' 줄이 '이 판은 운영' 이어야 알람 · 메일이 나간다).
