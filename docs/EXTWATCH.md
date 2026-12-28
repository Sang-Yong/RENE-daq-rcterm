# PC 밖에서 보는 장치 (extwatch) — DAQ PC 가 조용해지면 구글이 직접 메일

2026-12-28 사용자 승인("승인할께, 배포해주고 외부감시도 같이 진행해줘"). 제안서 `/Data_ssd/LOG/harness/20261227_orchestrator_external-liveness-proposal.md`.
코드 `scripts/extwatch.sh` · `tools/extwatch/extwatch_push.py` · `tools/extwatch/heartbeat_watch.gs`, 시험 `tests/extwatch.test.sh`.

## 1. 무엇을 막나

PC 안의 감시(chainwatch · dqwatch · 감시의 감시 …)는 PC 가 살아 있고 메일이 나갈 때만 사람에게 닿는다.
아래 넷은 PC 안에서는 알릴 수 없다.

| 상황 | 실제로 있었던 일 |
|---|---|
| PC 전원이 꺼짐 (정전 · 쇼트) | 2026-11-01 14:49 ~ 11-02 00:02, 9 시간 13 분 침묵 (CLAUDE.md §11.225) |
| 사이트 망이 끊김 | 2026-11-06 케이블 작업 (§11.229) — 메일은 큐에 쌓여 망이 돌아와야 나감 |
| PC 의 cron 이 멎음 | 감시 전체가 같이 멎는다 |
| 메일 계정이 막힘 | 2026-11-27 ~ 12-08, 11 일 (§11.247) — 실험실 소리 알람뿐 |

넷 다 결과가 같다 — **PC 가 5 분마다 쓰던 시트 한 칸이 바뀌지 않는다.** 그 칸을 구글 서버가 본다.

## 2. 구조

```
DAQ PC  (cron 2-59/5)  scripts/extwatch.sh  ──▶  전용 스프레드시트 · 탭 DAQ_heartbeat 의 A1:H2 를 덮어쓴다 (쓰기 1 · 읽기 1)
구글   (트리거 10 분) heartbeat_watch.gs checkHeartbeat()
          A2 가 20 분 넘게 안 바뀜          ──▶  '소식이 없습니다' 메일 (이어지면 6 시간마다), 다시 바뀌면 '돌아왔습니다'
          소식은 오는데 E2 가 blocked… 또는 F2 ≥ 30 분  ──▶  'PC 는 살아 있으나 메일이 막혀 있습니다 / 감시 요약이 낡았습니다'
          확인할 때마다 J2:L2 에 확인 시각 · 상태
서로 감시  PC 는 J2 를 읽어 40 분 넘게 안 바뀌면 책임자에게 extwatch_gs_stale (24 시간마다), 다시 바뀌면 extwatch_gs_ok
```

| 칸 | 쓰는 쪽 | 내용 |
|---|---|---|
| A2 pc_epoch | PC | 정수 epoch 초 (구글은 **값이 바뀌었는가** 만 본다 — 두 시계 차이에 기대지 않는다) |
| B2 pc_time | PC | `YYYY-MM-DD HH:MM:SS KST` |
| C2 acq | PC | 예 `run 4503 · running · sub 12 · 23.1 Hz · ssd 3400G` (+ `hold(사유)` · `standby:…` · `gate off`) |
| D2 alerts | PC | 지금 켜진 것의 토큰 : `alarm(사유)` `dq:<n>` `fw` `wd_stale:<이름>` `supervisor_down` `postrun_down` `dataflow_down` `scratch_unmounted` `mail_auth`. 없으면 `-` |
| E2 mail | PC | `ok` · `blocked:auth` · `blocked:queue <n> · <분> min` (큐 최고령이 `extwatch_mail_block_min` 이상) |
| F2 summary_age_min | PC | chainwatch 요약(`summary.txt`)의 나이 분. 없으면 -1 |
| G2 seq · H2 schema | PC | 회차 번호 · 1 |
| J2 gs_check_ms · K2 gs_check_time · L2 gs_state | 구글 | 확인 시각(ms) · 문자열 · `ok` / `stale` / `relay` / `paused` / `empty` |
| N2 pause | 사람 | 사유를 적으면 구글의 '소식이 없습니다' 메일이 멎는다 |

C2 · D2 는 chainwatch 가 회차마다 쓰는 `/Data_ssd/LOG/watchdog/summary.txt`(ALARM.md §7)의 **허용 목록 키만** 옮긴다.
PC 쪽에서 문턱 판단을 다시 하지 않는다 (감시자 · postrun 토큰만 `gate=on` 일 때로 한정).

## 3. 사용자가 한 번 할 일

1. 전용 구글 스프레드시트를 하나 만든다 (기존 GoodRuns 문서에 섞지 않는다). 서비스 계정(런 로그 시트를 쓰는 그 계정)에 **편집** 권한을 준다.
2. PC 의 운영 `config/notify.params` 에 `extwatch_enable = 1` · `extwatch_sheet_id = <id>` (오케스트레이터가 배포 때) →
   `scripts/extwatch.sh --init` 으로 탭 `DAQ_heartbeat` 와 머리 행을 만든다 → `scripts/extwatch.sh --install-cron` (운영 디렉터리에서만).
3. 그 스프레드시트에서 **확장 프로그램 → Apps Script** 를 열고 `tools/extwatch/heartbeat_watch.gs` 를 통째로 붙여 넣고 저장한다.
4. (선택) 프로젝트 설정 → 스크립트 속성 `MAIL_TO` 에 받을 주소(쉼표로 여러 명). 없으면 실행 계정 주소로 간다. **주소를 저장소 · 기록에 적지 않는다.**
5. 편집기에서 함수 `setup` 을 골라 실행 → 권한 승인. **동의 화면에서 모든 항목을 선택(전체 선택)한다** — 일부만 승인하면 트리거 실행이 'Authorization is required to perform that action.' 으로 실패한다 (`setup()` 은 맨 앞에서 `ScriptApp.requireAllScopes` 로 전부를 요구한다).
6. '설치했습니다' 메일이 오면 끝. 견본을 보려면 `sendTestMails` 를 실행한다.

TODO(오케스트레이터 확인) : 승인 화면 · 실행 한도(메일 수신자 수 · 트리거 실행 시간) · 트리거 간격 허용값 · 트리거 실패 알림의 구글 쪽 사실.

## 4. 오는 메일

| 보내는 쪽 | 제목 (예) | 언제 |
|---|---|---|
| 구글 | `[RENE DAQ·구글] DAQ PC 에서 25 분째 소식이 없습니다` | A2 가 20 분 넘게 안 바뀜. 이어지면 6 시간마다 `(계속)` |
| 구글 | `[RENE DAQ·구글] DAQ PC 소식이 돌아왔습니다` | 다시 바뀜 |
| 구글 | `[RENE DAQ·구글] PC 는 살아 있으나 메일이 막혀 있습니다` | 소식은 오는데 E2 = `blocked…` |
| 구글 | `[RENE DAQ·구글] PC 는 살아 있으나 감시 요약이 낡았습니다` | F2 ≥ 30 분 |
| 구글 | `[RENE DAQ·구글] PC 의 메일 · 감시 요약이 정상으로 돌아왔습니다` | 위 둘이 풀림 |
| PC | `[RENE DAQ] extwatch_gs_stale - 구글 쪽 감시(Apps Script) 확인이 41 분째 안 바뀐다` | J2 가 `extwatch_gs_stale_min`(40) 분 넘게 안 바뀜. 한 번도 본 적 없으면 안 보냄. 24 시간마다 재알림 |
| PC | `[RENE DAQ] extwatch_gs_ok - …` | 다시 바뀜 |
| PC | `[RENE DAQ] extwatch_push_fail - heartbeat 쓰기가 31 분째 실패 (RuntimeError HTTP 503)` | 쓰기 실패가 `extwatch_push_fail_min`(30) 분 넘음. 실패가 이어지는 동안 한 번만. 망 단절로 알려져 있으면 안 보냄 |

PC 쪽 세 사건은 책임자만 · 소리 없음 (`mail_expert_events` 에 넣지 않는다). 무소식 메일 본문에는 마지막으로 받은 C2 · D2 · E2 가 실린다.

## 5. 일부러 PC 를 끌 때

그 스프레드시트 `N2` 칸에 사유를 적는다 (예 `정전 작업 12-30 09~12시`). 구글은 상태만 `paused` 로 적고 메일을 보내지 않는다.
다시 켠 뒤 `N2` 를 비운다. 비우는 순간까지 소식이 없으면 그때 한 통 간다. PC 쪽 `chainwatch.hold` 와는 별개다 (PC 가 꺼지면 hold 를 읽을 수 없다).

## 6. 상태 보기

```bash
scripts/extwatch.sh --status     # 켜짐 · sheet_id 앞 6 자 · 마지막 성공 · 연속 실패 · 구글 쪽 확인 · cron · 운영 표식 (망에 안 닿음)
scripts/extwatch.sh --dry-run    # 이번에 쓸 줄 (망에 안 닿고 상태도 안 씀)
tail /Data_ssd/LOG/extwatch/extwatch.log
```
구글 쪽 : 그 스프레드시트의 J2:L2, script.google.com 의 그 프로젝트 → 실행 기록 · 트리거.

## 7. 끄는 법

- PC 쪽 : `config/notify.params` 에서 `extwatch_enable = 0` (cron 줄이 남아도 아무 일 없이 끝난다). 완전히 빼려면 crontab 에서 그 줄을 지운다.
- 구글 쪽 : 편집기에서 `uninstall` 실행 (트리거 삭제). ★ PC 쪽만 끄면 구글이 '소식이 없습니다' 를 보내므로 **구글 쪽을 먼저** 끈다.

## 8. 한계

- 구글 계정 · 구글 서비스가 멎으면 이것도 멎는다. 그때는 PC 쪽이 `extwatch_gs_stale` 로 알린다 (서로 다른 고장에 기대는 두 길).
- PC 꺼짐 · 사이트 망 단절 · cron 정지를 서로 구별하지 못한다 — 결과가 같다. 현장에서 가른다.
- 지연 : 마지막 쓰기 뒤 20 분 + 트리거 간격(10 분) — 메일은 멎은 지 20~30 분 뒤.
- C2 · D2 는 chainwatch 요약에 기댄다. 요약이 낡으면 F2 가 커지고 구글이 대신 전한다.
- `config/watchdog.list` 에 넣지 않았다 — 올리는 쪽이 멎은 것은 구글이 알린다. 넣으면 구글 · 망 장애 때 실험실 소리 알람이 울린다.

## 9. 시트에 쓰는 것과 안 쓰는 것

쓰는 것 : 시각 · 런 번호 · 수집 단계 · 서브런 · 최저 계수율 · SSD 여유 GB · 알림 토큰 · 메일 경로 상태 · 요약 나이.
안 쓰는 것 : 메일 주소 · 자격증명 · 망 주소(IPv4/IPv6) · 계정 이름 · 호스트 이름 · 홈 경로. 자유 문자열(`alarm_reason` · `hold_reason`)은
메일 주소 → `<mail>`, IP → `<ip>`, `/home/<계정>` → `/home/<user>`, 호스트 이름 → `<host>` 로 가리고 60 자로 자른다 (시험 [4]).

## 10. 설계에서 신경 쓴 것 (되돌리기 전에)

- **로컬 원장(sheet_ledger)을 쓰지 않는다.** 원장은 행 '등재' 를 로컬에 먼저 적었다 나중에 보내는 것이다. heartbeat 는 덮어쓰는 한 줄이라
  쌓아 두었다 보내면 '살아 있다' 는 거짓 신호가 된다. 못 쓴 회차는 못 쓴 것이다 (CLAUDE.md §11.231 규칙의 의도된 예외).
- 무소식 판정은 구글 시계로 '마지막으로 바뀐 것을 본 시각' 을 스크립트 속성에 둔다 — PC 시계가 틀려도 오보 · 누락이 없다 (시험 [9]).
- PC 의 서로 감시도 J2 **값 비교** + PC 시계로 '바뀐 것을 본 시각' (두 시계의 차이에 기대지 않는다).
- 꺼져 있거나 `sheet_id` 가 없으면 cron 회차는 rc 0 으로 아무것도 안 한다 (`git pull` 만으로 바깥에 쓰기 시작하지 않는다).
- 운영 표식(`/Data/LOG/ops-repo.path`)이 가리키는 저장소가 아니면 실제 구글 쓰기를 거부한다 (rc 5). 시험은 가짜 백엔드 `EXTWATCH_FAKE_SHEET`.
- 회차 시간 상한 : 파이썬 안 55 초 alarm + 래퍼 `timeout 70`. 잠금 fd 는 파이썬 · 알림 자식에게 넘기지 않는다.
