---
name: daq-status-check
description: "RENE DAQ PC 와 저장소 서버의 지금 상태를 읽기 전용으로 모아 한 표로 만든다. 수집(heartbeat·감시자·계수율·DRAM·USB) · 후처리 사슬(postrun·dataflow·/scratch) · cron 감시(chainwatch·netsync·faultwatch·dqwatch·extwatch·mpvwatch·sheetlog·websummary·backup-sheetlog·minerwatch·reactor-power)와 그 감시들이 도는지 보는 감시의 감시(성공 표식·메일 정체·운영 표식) · 자료 품질(dqwatch : 채널별 원시 신호를 기준과 견준 결과 · 새 런 QA) · PC 밖 감시(extwatch : 구글 시트 heartbeat) · 알림 1 차 진단(triage) · 현장 작업 기록(fieldlog) · 외장하드 백업 세션 · 용량(/Data_ssd · /data · /scratch · 경희대) · 보안 징후를 다룬다. '상태', '점검', '이상 없어?', '어디까지 됐어' 같은 현황 질문과, 사건 대응·변경 작업의 전후 기준선을 잡을 때 쓴다. 상태를 바꾸는 작업에는 쓰지 않는다."
---

# DAQ 상태 점검 — 명령 목록과 정상 범위

이 스킬은 `daq-status-inspector` 가 따른다. 명령은 전부 읽기 전용이다. 왜 목록을 고정하나: 매번 다른 명령으로 보면 두 보고를 비교할 수 없고, 자리를 헷갈려(`/Data/LOG` 대 `/Data_ssd/LOG`) "없다" 고 오판한 적이 있다.

## 한 번에 모으기

`scripts/status.sh` 를 돌리면 아래 전 항목을 순서대로 찍는다. 개별 항목만 볼 때는 해당 명령을 쓴다.

```bash
bash .claude/skills/daq-status-check/scripts/status.sh          # 저장소 루트에서
```

## 항목별 명령과 정상 범위

| 항목 | 명령 | 정상 | 어긋나면 |
|---|---|---|---|
| 수집 | `cat /Data/LOG/rcterm.hb` | `phase=running`, `error=0`, `time` 이 60 s 안, `ar` 이 하한(`config/notify.params` 의 `chain_min_rate` — 설정마다 다르다 : 동굴 0.3 Hz, 메인 검출기 100 Hz) ~ 20,000 Hz | phase=failed/ended → §11.208 식 사건. 하한 아래 → HV 부터(§11.131). >20,000 경고 >30,000 비정상(§11.198). 하한을 문서의 옛 숫자로 판정하지 않는다 — 계수율은 설정을 따른다 |
| 감시자 | `pgrep -x rcsupervisor`; `tail -3 /Data/LOG/rcsupervisor.log` | pid 1 개, `health OK` 10 분마다 | `restart #n`·`FATAL` → 사건 |
| DRAM·USB | `grep -c 'is aligned' /Data_ssd/LOG/TCB_00<런>.log`; `cat /Data_ssd/LOG/{TCB,FADCDAQ,SADCDAQ}_00<런>.log \| grep -c LIBUSB` | 8 / 0 | aligned≠8 → usbreset 절차(§11.171). LIBUSB>0 → §11.179 |
| 고아·포트 | `pgrep -x rcterm\|daq\|tcb\|merger \| wc -l`; `ss -ltn \| grep -cE ':780[9]\|:781[45]'` | rcterm 1 · daq 2 · tcb 1 · 포트 3 | 감시자 없는데 daq 가 있으면 고아(`killdaq.sh -b`) |
| 후처리 사슬 | `scripts/chainwatch.sh --status` | postrun·dataflow 살아 있고 /scratch 마운트 | chain_down → §11.138 |
| 감시의 감시 | 같은 출력의 '감시의 감시' 표 · '메일 큐' · '수집' · '부팅' · '운영 표식' 줄 ; `ls -la /Data_ssd/LOG/watchdog/` | 표의 판정이 전부 '정상'(성공 표식 나이 < 허용분) · 메일 큐 정체 없음 · postrun 뒤처짐 < 문턱 · '이 판은 운영' | '낡음' → 그 스크립트 로그 끝 · 잠금 보유자(`fuser <잠금 파일>`) · crontab 줄 (잠금 fd 상속 §11.251). '운영 아님' → 알람·메일이 잠겨 있다, `/Data/LOG/ops-repo.path` 내용을 본다. 수집이 hold 없이 서 있으면 `daq_idle` 이 이미 나갔다 |
| 자료 품질 | `scripts/dqwatch.sh --status` | '마지막 회차' 10 분 안 · '★ 알림 중' 줄 없음 · 끝의 '런 QA' 가 `OK` · '잠정 기준' 줄 없음 | 알림 중이면 열쇠(`부분:채널:지표`, 예 `S:P33:s_off50`) · 언제부터 · 배수를 그대로 옮기고 `daq-incident-playbook` 의 dq 행으로 넘긴다. 기준이 언제 무엇으로 승인됐는지(`/Data_ssd/LOG/dqwatch/ref/bless.log` 의 마지막 날짜와 사유)를 같이 적는다. '판정 못 함' 줄은 표본이 모자라거나 기준이 없어 **못 본 것**이다(동굴에서는 FADC 파형 지표가 늘 그렇다) — 정상으로 적지 않고 그대로 옮긴다. 접어 둔(ack) 열쇠는 메일만 멈춘 것이다 |
| PC 밖 감시 | `scripts/extwatch.sh --status` (상태 파일만 읽는다 — 망에 닿지 않는다) | '켜짐 : 예' · '마지막 성공' 10 분 안 · '연속 실패' 0 · '구글 쪽 확인 : 마지막으로 바뀐 것을 본 지 N 분' 이 40 분 안 · `pause(N2)` 가 `-` · 'cron : 등록됨' | '구글 쪽 확인 : 한 번도 못 봤다' 는 구글 쪽 Apps Script 를 아직 안 깐 것이다(`docs/EXTWATCH.md` §3, 사용자의 1 회 작업) — 고장으로 적지 않고 '구글 쪽 미설치' 로 옮긴다. 그동안은 PC 가 꺼져도 밖에서 알려 줄 것이 없다. 연속 실패 → `tail -5 /Data_ssd/LOG/extwatch/extwatch.log` 의 사유. 40 분 넘게 안 바뀜 → `extwatch_gs_stale` 이 이미 나갔다. pause 에 사유가 있으면 구글의 '소식이 없습니다' 메일이 멎어 있다 — 일부러 끈 것인지 확인한다 |
| 1 차 진단 | `scripts/triage.sh --status` | `enable=1`(꺼 두었으면 0) · '잠금 쥔 것 : 없음' · '지난 24 시간 : N 회' 가 하루 상한(12) 안 | 알림 뒤 진단 메일이 없으면 '로그 끝' 줄(같은 열쇠 재실행 간격 · 하루 상한 · 잠금으로 건너뜀이 적힌다)과, `/Data/LOG/daq-notify.log` 에서 본 알림 자체가 도배 방지로 생략됐는지를 본다. 진단문은 증거 묶음만 읽은 힌트다 — 이 점검의 판정에 쓰지 않는다 |
| 현장 작업 기록 | `scripts/fieldlog.sh list --last 5` | 최근 손 작업 · 배포(`manual`)와 자동 줄(복구 · 전원 · 재초기화 · hold · 감시자 정지/시작)이 시각순 | 하드웨어를 만졌거나 배포했는데 줄이 없으면 어긋남으로 적는다 — 줄이 없으면 다음 런이 '개입 뒤 첫 런' 으로 보고되지 않는다(`dq_runqa`) |
| tmux | `tmux list-panes -t daq:1 -F '#{pane_index} #{pane_current_command}'` | 5 pane | 세션 없음 → 재부팅 뒤 (`daq-tmux.sh --start`) |
| 런 완결 | `scripts/runcheck.sh --run <직전 런>` | FADC == PRD | 빈 서브런 → `--fix` (사건 대응자) |
| cron | `crontab -l \| grep -vE '^#' \| grep -c .` ; 각 로그 tail | chainwatch 5 분 · mailq 5 분 · netsync 5 분 · dqwatch 5 분 (+ 요약 09:07) · extwatch 5 분(`2-59/5` — 다른 회차와 2 분 어긋난다) · faultwatch */10 · minerwatch */10 · sheetlog :07 · mpvwatch :22 · websummary :27 · backup-sheetlog :37 · reactor :47 (+ `@reboot`) | 줄이 빠졌으면 어긋남. 도는지는 로그가 아니라 위 '감시의 감시' 표로 판정한다 |
| 웹 서머리 | `tools/monitor/websummary.sh --status` | last_run = 직전 완결 런 | 막힘 → §11.190 (게이트) |
| 백업 세션 | `ssh store 'fuser ~/sykim/backup_log/.backup.lock; tail -c 300 ~/sykim/backup_log/code9.log \| tr "\r" "\n" \| tail -2'` | 도는 중이면 pid, 아니면 마지막 `code=` | `ssh` 거부 → 방화벽 7777(§11.210) 또는 링크(§11.133) |
| 메일 큐 | `scripts/mailq-send.sh --status` | 대기 0 | 쌓이면 /scratch 또는 SMTP |
| 용량 | `df -h /Data_ssd /data /scratch \| tail -3`; `ssh khu 'df -h /store' 2>/dev/null \| tail -1` | §11.206 의 기준 (경희대 11 T 가 먼저 찬다) | 경희대 정리는 절대 제안만 (§8) |
| 보안 | `scripts/minerwatch.sh --status`; `cat /proc/loadavg`; `ps -eo user,pcpu,rss,comm --sort=-pcpu \| head -5` | '강한 징후 없음', load < 코어 수 (`[보안·참고]` 약 징후 절은 정상일 수 있음, 채굴기 아님) | 강한 징후 → 사용자에게 root 조치(§11.210 · §11.249) |
| 메모리 | `free -g \| head -2`; `dmesg -T 2>/dev/null \| grep -c 'Out of memory'` | available > 50 G, OOM 0 | OOM → 어느 계정의 무엇이었는지(§11.208) |
| 원자로 기록 | `scripts/reactor-power-log.sh --status` | fails=0, 마지막 1 시간 안 | 실패 2 회면 이미 메일이 갔다 |

## 보고 템플릿

```
# DAQ 상태  <YYYY-MM-DD HH:MM>  (읽기 전용 점검)
| 항목 | 값 | 판정 |
|---|---|---|
| 수집 | run 4374 · sub 612 · 477 Hz · DRAM 8/8 · LIBUSB 0 | ✅ |
| … | … | … |
## 어긋난 것
- ❌ <항목> : <무엇이 어긋났나 한 줄> — 같은 증상 §11.xxx. 추정 원인: … (추정)
## 다음에 부를 에이전트
- <없음 | daq-incident-responder | backup-operator | …> : 이유 한 줄
```

판정 기호 : ✅ 범위 안 · ⚠️ 범위 밖이지만 수집은 돈다 · ❌ 수집이 서거나 데이터를 잃는 중 · `?` 명령 실패 또는 값이 비어 판단 불가(원격은 붙었는데 autofs·placeholder 로 값이 없는 경우도 `?`).

## 읽을 때 조심할 것 (모의 실행 2026-10-10 에서 나온 것)
- **로그 꼬리는 과거 기록이다.** `code9.log` 같은 로그는 "메일을 큐에 넣었습니다" 처럼 현재형으로 적혀 있지만 이 점검이 한 일이 아니다. 보고에는 "마지막 기록 : …(시각)" 으로 옮긴다.
- **cron 로그는 종류가 둘이다.** 매 주기 한 줄을 남기는 것(backup-sheetlog · reactor · minerwatch)은 "1 시간 넘게 멈춤" 이 어긋남이지만, 사건이 있을 때만 적는 것(chainwatch · sheetlog-auto · websummary 의 일부)은 침묵이 정상이다. 침묵형은 `--status` 출력으로 판정한다.
- **'유예' · '표식 없음' 은 고장이 아니다.** 감시의 감시 표의 '유예 (표식 아직 없음, 처음 본 뒤 잰다)' · '표식 없음 (다음 회차부터 잰다)' 은 그 스크립트가 아직 한 번도 회차를 마치지 않았다는 뜻이고(처음 본 시각부터 허용분을 잰다), 'crontab 에 없음 -- 판정 안 함' 은 그 감시를 아직 안 건 것이다. 허용분을 넘긴 '낡음' 만 어긋남으로 적는다. 왜 표식으로 보나 : 2026 년에 감시가 조용히 멎은 것(메일 11 일 · 웹 발행 27 일 · faultwatch 9 시간 50 분)은 전부 로그가 멀쩡해 보였다.
- **dqwatch 의 ALARM 은 '기준과 다르다' 는 뜻이지 원인이 아니다.** 값 · 기준 · 배수 · 언제부터와 기준의 승인 기록을 옮기고, 원인은 사건 대응자가 가른다. '(잠정 기준 …)' 이 붙은 줄은 그 설정(cfgid)의 첫 30 묶음이 기준이라는 뜻이다 — 그 30 묶음이 이미 이상했다면 이상이 기준에 들어가 있다. 왜 이 항목을 보나 : 2026-06-14 의 PMT A 파형 일그러짐은 계수율 · DRAM · USB 가 전부 정상인 채 195 일 갔다. 위 표의 나머지가 전부 ✅ 여도 자료가 멀쩡하다는 뜻이 아니다.
- **한 값에서 원인을 단정하지 않는다.** 같은 시각대의 두 사건(예: OOM 과 런 중단)은 "시간상 근접(추정)" 으로만 적고, 인과는 사건 대응자가 가른다.

## 하지 않는 것
- 재시작·삭제·kill·마운트·메일. 보고에 "하면 된다" 를 적을 뿐 하지 않는다.
- 다른 계정의 `/proc/<pid>/` 안쪽 읽기 시도. 권한이 없고, 있어도 이 스킬의 일이 아니다.
