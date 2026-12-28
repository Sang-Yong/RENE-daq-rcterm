---
name: daq-incident-playbook
description: "RENE DAQ 사건의 증상→원인→복구 절차 분기표. 런 중단(exit 2 · aborted), 감시자 restart/FATAL, FADC·TCB LIBUSB_ERROR, DRAM 정렬 실패(Fail to align), 계수율 0 또는 비정상(20 k 이상), OOM, /scratch 마운트 빠짐, postrun·dataflow 죽음(chain_down), rate_low, 보드 전원 재투입 뒤 설정 소실(23 kHz), 감시가 멎었다는 알림(watchdog_stale), PC 재부팅(host_rebooted), 멈춤 파일 없이 수집이 서 있음(daq_idle), 메일 없이 울리는 소리 알람(메일 정체), 자료 품질 알림(dq_alarm · dq_intermittent — 채널의 파형 · 기준선 · 시각 · 신호 크기 · 짝이 기준과 다르다) · 개입 뒤 첫 런의 보고(dq_runqa)와 그 감시의 정지(dqwatch_stuck), PC 밖 감시의 알림(구글이 보낸 '소식이 없습니다' 메일 · extwatch_push_fail · extwatch_gs_stale), 알림 뒤에 따라오는 1 차 진단 메일을 읽는 법을 다룬다. 런 파일 복구(ZOMBIE·PRD 결손)는 recovering-aborted-daq-runs 와 같이 쓴다. 정상 로테이션·정상 상태 점검에는 쓰지 않는다."
---

# DAQ 사건 플레이북 — 먼저 볼 것, 그 다음 할 것

이 스킬은 `daq-incident-responder` 가 따른다. 2026-08~12 의 사건 기록(CLAUDE.md §11.49 · 11.119 · 11.130 · 11.131 · 11.169 · 11.171 · 11.179 · 11.208 · 11.225 · 11.251)에서 뽑았다. 왜 분기표인가: 같은 증상(계수 0, exit 2)이 서로 다른 원인에서 나고, 보드를 파기 전에 HV 를 봤어야 한 날이 있었다(30 분 손실).

## 0. 사건을 받으면 먼저 (5 분, 읽기 전용)

```bash
cat /Data/LOG/rcterm.hb                                   # phase · run · error · ar
tail -40 /Data/LOG/rcsupervisor.log                       # restart / FATAL / exit 코드
R=<런>; for f in TCB FADCDAQ SADCDAQ; do grep -cE 'LIBUSB|TIMEOUT|OVERFLOW|falied|Fail to align' /Data_ssd/LOG/${f}_00$R.log; done
dmesg -T | grep -iE 'usb disconnect|Out of memory|oom-kill|device offline' | tail -5
pgrep -x rcsupervisor; pgrep -x rcterm; pgrep -x daq | wc -l; pgrep -x tcb; ss -ltn | grep -E ':780[9]|:781[45]'
```
로그가 `/Data_ssd/LOG` 에 없으면 postrun 이 `/scratch/DAQ_LOG/RAW_log/` 로 옮긴 것이다. 거기서 찾는다.

## 1. 분기표

| 증상 | 먼저 볼 것 | 원인 후보 (순서대로) | 절차 |
|---|---|---|---|
| 계수율 0, 전자계 로그 깨끗 | PMT HV | ① HV 꺼짐 ② DRAM 미정렬 ③ 신호 케이블 | HV 는 사용자 확인. DRAM 은 §3 |
| 계수율 20,000 이상 | 직전에 전원 작업이 있었나 | 보드 트리거 설정 소실 | `src/NOTICE_CODE_RUN.sh` 로 재설정(수집 중 금지) → usbreset → 확인 런 |
| 런 exit 2, DAQ 로그 USB 오류 0 | `dmesg` 의 OOM / 스왑 | 다른 계정 프로세스의 메모리 고갈 → rcterm 이 소켓을 잃음 | §4 뒷정리 + 새 런 DRAM 검사(감시자 pkill 뒤 보드가 비정상으로 남는다) |
| 새 런 `Fail to align DRAM` 8/8, 계수는 나옴 | TCB 로그 `is aligned` 개수 | pkill 복구 또는 전원 재투입 뒤 보드 상태 | §3 (usbreset 1~2 회) |
| FADC `LIBUSB_ERROR_TIMEOUT → OVERFLOW/IO`, 로테이션 직후 | lsusb 에 NKFADC500 이 있나 | USB 링크 꼬임(보통) / 보드 떨어짐(가끔) | 있으면 §3. 없으면 보드 전원 재투입(사용자) → NOTICE_CODE_RUN → usbreset ×2 |
| TCB `USB3TCBWrite LIBUSB_ERROR_TIMEOUT` ×N, 부팅 5 회 실패 | — | 보드 내부 상태 (usbreset 으로 안 풀림) | 보드 전원 재투입(사용자) → NOTICE_CODE_RUN → usbreset ×2 → 확인 런 |
| chainwatch `chain_down` | `mountpoint /scratch`, pane 의 postrun·dataflow | /scratch 빠짐 / 스크립트 죽음 | 마운트는 root(사용자). 스크립트는 pane 에서 재기동 |
| `rate_low` (하한 `chain_min_rate` 미만 — 동굴 0.3 Hz · 메인 검출기 100 Hz) | HV, 문턱 변경 이력 | HV / 문턱을 너무 올림 | HV 사용자. 문턱은 `threshold-change-operator` |
| postrun `ZOMBIE FILE` / `Producing FAILED (0초)` | merge 로그 끝 3 줄, `/scratch/LOG` 쓰기 시험 | 잘린 SADC / 깨진 로그 dirent | `recovering-aborted-daq-runs` 스킬 |
| `watchdog_stale <이름>` (감시가 멎었다) | `scripts/chainwatch.sh --status` 의 감시의 감시 표, 그 스크립트 로그 끝, `fuser -v <잠금 파일>`, `crontab -l` | ① 잠금 fd 를 물려받은 장수 자식(알람 루프 등, §11.251) ② cron 환경에서만 죽음(ROOT 환경 · PATH, §11.219 · §11.245) ③ 기대는 것이 빠짐(망 · `/scratch`) ④ 한 단계가 매번 실패(§11.190 · §11.212) | 잠금 보유자가 알람 루프면 `daq-alarm.sh --silence` 뒤 같은 사유로 `--raise`. 그 밖은 `cd / && env -i HOME=$HOME PATH=/usr/local/bin:/usr/bin:/bin <스크립트> --status` 로 cron 환경을 재현해 가른다. 코드 결함이면 코드 갈래로 넘긴다 |
| `watchdog_stale postrun_lag` (후처리가 뒤처졌다) | pane 의 postrun, `mountpoint /scratch`, merge 로그 끝 | postrun 죽음 / [미룸] 반복(SADC 가 늦게 쓰임, §11.245) / /scratch 빠짐 | pane 재기동은 chainwatch 가 한다(시간당 1 회). [기다림 상한] 이면 SADC DAQ 를 본다 |
| `host_rebooted` (PC 가 다시 켜졌다) | `last -x \| head`, heartbeat 가 0 바이트인가, dmesg 의 XFS recovery, 저장소 서버 · HV 망 · 보드 lsusb | 정전(§11.225) / 사람이 재부팅 / 커널 문제 | **수집은 저절로 안 뜬다.** 정전 뒤 복구 순서(§11.225 : 저장소 IPv4 → HV 망 → 보드 전원 → NOTICE → usbreset → 확인 런 → HV 채널 출력)를 밟고, 끊긴 런은 §4 로 마감한다. `host_rebooted_hold`(멈춤 파일이 있던 재부팅)는 계획된 작업으로 본다 |
| `daq_idle` (멈춤 파일 없이 60 분 넘게 섰다) | 감시자 로그 끝 5 줄, `tmux ls`, `ls /Data_ssd/LOG/chainwatch.hold` | 재부팅 뒤 방치 / tmux 닫힘 / `--max-cycles` 시험 런 뒤 방치 / 자동 재기동 상한 | 마감 로그의 USB 오류 · lsusb 로 보드 상태를 본 뒤 `scripts/daq-tmux.sh --start`. 일부러 세운 것이면 `touch /Data_ssd/LOG/chainwatch.hold` (알림이 멎는다, 다시 받을 때 `rm`) |
| 실험실 소리 알람이 울리는데 메일이 없다 | `scripts/daq-alarm.sh --status` 의 사유, `scripts/mailq-send.sh --status`, `scripts/netsync.sh --status` | 메일 정체 — 큐의 가장 오래된 메일이나 인증 실패가 `mail_stall_alarm_min`(120 분)을 넘었다. SMTP 인증 거부(§11.247) / 망 단절 | 새 앱 비밀번호는 사용자. 고친 뒤 `MAILQ_AUTH_RETRY_MIN=0 scripts/mailq-send.sh` 로 큐를 비우고 `daq-alarm.sh --silence`. 메일이 막힌 동안의 다른 알림은 큐에 쌓여 있다 |
| `dq_alarm` FADC 파형 (`f_tail` · `f_es` · `f_w50` · `f_shape` · `f_pkd` · `f_base` · `f_base_w` · `f_brms`) | 메일의 표, 증거 폴더 `/Data_ssd/LOG/dqwatch/evidence/<시각>_dq_alarm_run<런>/` 의 `wf_now.root` 대 `wf_ref.root`(채널 평균 파형), 그 시각의 현장 작업 | 신호 경로(커넥터 · 케이블 · 종단 · 분배기 · 스코프) / FADC 입력단 / PMT 베이스 | 현장(사용자). 가르는 법 : FADC 입력에서 두 PMT 케이블을 맞바꿔 일그러짐이 PMT 를 따라가는지. 고친 뒤 새 런의 런 QA 로 확인 (§11.259 · §11.262) |
| `dq_alarm` `s_off50` · `s_off_med` (한 채널) | 짝 PMT 는 정상인가, 낮밤 주기가 있나, 문턱을 방금 바꿨나 | 케이블 접촉(§11.248 · §11.250) / 빛샘(§11.226) / 기준선 이동 / 문턱 변경(의도한 변화) | 현장 재체결(먼저 hold). 빛이면 차광. 문턱 변경이면 사용자 확인 뒤 기준 승인(§2a) |
| `dq_alarm` `s_tofs` (한 채널이 늦다) | 크기도 0.3 배로 줄었나 (`s_tag_med`) | H7195 의 Dynode 단자에 꽂힘(§11.248) / 긴 케이블 | 현장 : 뒷면 가운데 BNC(A1) |
| `dq_alarm` `s_swap` · `s_pair` | 설정의 PID 순서 대 실제 배선, 짝 PMT 의 비트율(`s_bit_hz`) | 입력 뒤바뀜(§11.245) / 짝 PMT 한쪽의 잡음(짝 비율만 내려간다) | 현장 케이블 또는 설정 PID |
| `dq_alarm` `s_tag_med` · `s_ineff` (신호 크기 · 효율) | GECO 의 그 채널 HV 전압 · 전류, 온도, 짝 PMT 가 조용한가 | HV 저하 / 광결합(§11.238) / 짝 PMT 의 잡음이 표본을 흐림(11-19 PMT 17 의 알람은 짝 PMT 16 의 잡음이었다) | HV 는 사용자. 짝 쪽이 원인이면 그 채널의 행으로 |
| `dq_alarm` `g_nlow` · `g_rate`, faultwatch `trigger_fault` | n 분포, 뮤온형(n≥7) 율은 그대로인가 | 트리거 다중도 판단 고장(§11.246) / 문턱 · HV 변화 | 재초기화 전에 레지스터 · `--status` 저장 → usbreset 만 → NOTICE 만 (NOTICE 는 사용자 확인) |
| `dq_alarm` `g_unread` · `g_empty` · `g_fmt` | merge · production 로그 끝, `/scratch` | 후처리 실패 / 깨진 PRD / 런 도중 설정 변화 | `recovering-aborted-daq-runs` |
| `dq_intermittent` (짧은 이상이 하루 두 번 이상) | 그 시각의 현장 작업 기록, 증거 폴더 | 굳기 전의 접촉 불량 — 2026-06-14 PMT A 는 14:36 · 16:04 에 두 번 나타났다 사라진 뒤 19:41 런부터 굳었다 | 그날 안에 사용자에게 보고, 증거 폴더 보존 |
| `dqwatch_stuck` (자료 품질 감시가 멎었다) | `scripts/dqwatch.sh --status`, `/Data_ssd/LOG/dqwatch/build/extract.log`, `dqjudge.log` 끝 | ROOT 환경 · 매크로 컴파일 / PRD 폴더를 못 찾음(RAW 뿌리 · `/scratch`) / 잠금 보유자 / 판정기 예외 | 코드 결함이면 코드 갈래. 그동안 채널 이상을 못 본다는 것을 보고에 적는다 |
| `dq_runqa` (개입 뒤 첫 런의 보고 — 책임자, 소리 없음) | 본문의 개입 줄(현장 작업 기록 · 설정 변화 · 공백 · 직전 런 비정상 종료 · 재부팅) · 판정 · DAQ 로그 줄(DRAM · USB · pedestal) · 가장 많이 움직인 지표 | 현장 작업 · 설정 변경 · 10 분 넘는 공백 · 직전 런의 비정상 종료 · 재부팅 뒤의 첫 런이라는 뜻이지, 그 자체가 이상은 아니다 | 판정 OK · DAQ 로그 OK 면 할 일 없다(작업이 자료를 안 바꿨다는 확인이다). DRAM 0/8 이면 §3. 지표가 어긋났으면 위 dq 행으로. 새 설정이면 본문의 `--bless --part cfg` 안내는 사용자 확인 뒤(§2a). **보고가 안 왔다면** 현장 작업 기록 줄이 없었거나(§2a), 직전 런에 첫 판정 시각이 없어 개입 창이 런 시작 6 시간 전부터였던 것이다(새 판을 배포한 뒤의 첫 로테이션, 2026-12-28) |
| 구글이 보낸 `[RENE DAQ·구글] DAQ PC 에서 N 분째 소식이 없습니다` | 현장에서 PC 전원 · 사이트 망 · `crontab -l` 의 extwatch 줄 · `scripts/extwatch.sh --status` · 시트 N2(pause 사유) | PC 꺼짐 / 사이트 망 단절 / cron 정지 — 이 메일은 셋을 구별하지 못한다 | PC 가 꺼졌던 것이면 `host_rebooted` 행(정전 뒤 복구 순서). 망만 끊겼던 것이면 수집은 돌고 있다 — 망이 돌아오면 `netsync` 가 밀린 메일 · 시트를 밀어 준다. 일부러 끌 때는 미리 시트 N2 에 사유를 적고, 끝나면 지운다 |
| `extwatch_push_fail` · `extwatch_gs_stale` (PC 쪽, 책임자 · 소리 없음) | `scripts/extwatch.sh --status`, `tail /Data_ssd/LOG/extwatch/extwatch.log`, 시트 J2:L2 와 Apps Script 의 실행 기록 | PC 가 30 분 넘게 시트에 못 씀(구글 자격증명 · 망) / 구글 쪽 스크립트가 40 분 넘게 안 돎(트리거 실패 · 권한을 일부만 승인 · 하루 메일 상한) | 망 · 자격증명은 `scripts/netsync.sh --status` 와 로그의 사유로 가른다. 트리거 · 권한은 사용자(`docs/EXTWATCH.md` §3 — 승인 항목을 전부 고른다). 끌 때는 구글 `uninstall` 먼저, 그다음 `extwatch_enable = 0` (순서를 바꾸면 구글이 '소식이 없습니다' 를 낸다) |

## 2. 하드웨어 조치의 권한 (사용자 결정, 2026-10-10)

- **자동으로 한다**: 감시자 TERM 정상 종료, `killdaq.sh -b <bindir>` 로 고아 정리, `src/usbreset`, 확인 런, 감시자 재기동. 전부 §11.119 에 문서화된 절차다.
- **★ 감시자를 TERM 하기 전에 `touch /Data_ssd/LOG/chainwatch.hold`, 재기동한 뒤 `rm`** (2026-11-05). chainwatch 는 `chain_sup_restart_manual=1` 이라 사람이 세운 감시자도 30 분 뒤 다시 띄운다 -- usbreset·NOTICE·PDU·확인 런 도중에 끼어들면 안 된다. 세워 둔 채 끝내는 경우도 hold 를 남겨야 되살아나지 않는다(지우면 30 분 뒤 수집이 자동 재개된다).
- **사용자 확인 뒤에만**: 보드 크레이트 전원 재투입, HV 조작, `NOTICE_CODE_RUN.sh`(보드를 재설정하므로 수집 중이면 런이 깨진다), 설정 파일 변경, 다른 계정 프로세스 종료, root 가 필요한 모든 것.

## 2a. 하드웨어를 만진 뒤에는 첫 런의 런 QA 를 보고 끝낸다

HV · 케이블 · 전원 · 보드 재초기화 · 문턱 변경 뒤의 첫 런은 `scripts/dqwatch.sh --status` 끝의 '런 QA' 줄(새 런의 첫 3 묶음을 마지막으로 승인된 기준과 견준 결과 — 계수율 200 Hz 이상이면 런 시작 15 분쯤, 동굴처럼 낮으면 45 분쯤 뒤)이 `OK` 인 것을 본 뒤에 작업을 끝낸다. 어긋나면 : 의도한 변화(문턱 · HV 조정)라면 사용자 확인 뒤 사유를 적어 기준을 다시 승인하고(`scripts/dqwatch.sh --bless --run <R> --from <S> --to <E> --part <fadc|sadc|glob|cfg> --reason "…"`), 아니면 그 자리에서 사건이다.
왜 : 2026 년의 PMT A 파형 일그러짐(195 일) · PMT 10·23·21 단자(5 일) · PMT 33 접촉(11 일) · 입력 뒤바뀜(1.5 일)은 전부 사람이 하드웨어를 만진 직후에 생겼고, 첫 런을 기준과 견준 사람이 없었다. 계수율과 DRAM 정렬은 이 가운데 어느 것도 잡지 못한다.
손으로 만졌으면 그 자리에서 한 줄을 남긴다 : `scripts/fieldlog.sh add --kind <hv|cable|power|usbreset|notice|threshold|config|field> --what '<무엇을 어떻게>'` (운영 디렉터리의 판으로, append-only `/Data_ssd/LOG/fieldlog/fieldlog.tsv`). 이 줄이 있어야 다음 런이 '개입 뒤 첫 런' 으로 판정돼 런 QA 결과가 `dq_runqa` 로 보고된다 — 판정이 OK 여도 온다(작업이 자료를 안 바꿨다는 확인이다). 자동으로 남는 것은 usb-recover · PDU · NOTICE_CODE_RUN 의 실제 동작과, chainwatch 가 5 분 회차 사이의 변화로 본 hold 생김/사라짐 · 재부팅 · 감시자 정지/시작뿐이다. HV · 케이블 · 손으로 돌린 `src/usbreset` · 5 분 안에 끝난 손 재시작은 사람이 적는다. 왜 : 2026-06-14 의 PMT A 신호선 작업은 시트 · DB 어디에도 적혀 있지 않아 반년 뒤에 시각만으로 되짚어야 했다.

## 3. 표준 복구 절차 (usbreset 경로)

```bash
# 1 감시자 정상 종료 — 런이 exit 0 으로 닫히고 DB 가 마감된다. TERM 한 번. 두 번째 TERM 은 즉시 탈출이다
kill -TERM $(pgrep -x rcsupervisor); until ! pgrep -x rcsupervisor >/dev/null; do sleep 3; done
grep -E 'phase=|run=' /Data/LOG/rcterm.hb; pgrep -x rcterm; pgrep -x daq; pgrep -x tcb; ss -ltn | grep -cE ':780[9]|:781[45]'
# 2 고아가 있으면 (daq·tcb 가 남고 포트가 잡혀 있으면)
scripts/killdaq.sh -b /home/frontend/DAQ/DAQ_cup/install/bin
# 3 usbreset → 확인 런 3 분 (DB 안 쓴다). 옛 999999 로그는 .old-<시각> 으로 비켜 둔다
src/usbreset; sleep 5; lsusb | grep -c Anchor          # 3 이어야 한다
install/bin/rcterm --params config/rcterm.params --no-db --run 999999 --max-runs 1 --run-length 0.05 --quiet
L=/Data_ssd/LOG/TCB_999999.log; grep -c 'is aligned' $L; grep -c 'Fail to align' $L; cat /Data_ssd/LOG/{TCB,FADCDAQ,SADCDAQ}_999999.log | grep -c LIBUSB
grep '\[STAT\]' /Data_ssd/LOG/FADCDAQ_999999.log | tail -1      # 계수율
# 합격 : exit 0 · aligned 8 · fail 0 · LIBUSB 0 · 계수율이 직전 정상 런의 ±20 %
# 불합격(aligned<8) : usbreset 한 번 더 → 확인 런 다시. 두 번째도 불합격이면 전원 재투입 — 사용자에게
# 4 감시자 재기동 (tmux pane daq:1.2, daq-tmux.sh 가 만드는 것과 같은 명령. notify/recover 는 params 에 있다)
rm -rf /Data_ssd/RAW/999999
DESC=$(grep -v '^[[:space:]]*#' config/rundesc.txt | grep -m1 '[^[:space:]]')
tmux send-keys -t daq:1.2 "/home/frontend/DAQ/RENE-daq-rcterm/install/bin/rcsupervisor --params '/home/frontend/DAQ/RENE-daq-rcterm/config/rcsupervisor.params' -- --desc '$DESC'" C-m
# 5 검증 (45 초 뒤) : 새 런 번호 · aligned 8 · LIBUSB 0 · ar · DB config 열 · notify= 줄이 (off) 가 아닌지 · 그리고 런 QA 줄(§2a) · 손으로 한 조치(usbreset 등)는 현장 작업 기록 한 줄(§2a)
```

## 4. 죽은 런의 뒷정리

1. `scripts/badrun.sh --scan --run <런>` (읽기 전용) → `truncated_tail` 이면 `--quarantine --update-list` 로 마지막 서브런 짝을 `badrun/` 으로.
2. `scripts/runcheck.sh --run <런>` → 빈 PRD 가 있으면 `--fix`. carry 를 못 읽으면 건너뛰므로 결과 줄을 읽는다.
3. `FADC == PRD` 가 되면 dataflow 가 옮긴다. 안 되면 `recovering-aborted-daq-runs` 로.
4. 물리 자료가 아닌 짧은 런(DRAM 미정렬 2 서브런 등)은 DB 의 `onlbit=0` 과 `runlog` 에 사유를 적어 시트 등재에서 뺀다.

## 5. 산출물 (오케스트레이터 → ops-scribe)

`_workspace/<YYYYMMDD>_incident_<런>.md` 에 타임라인(실측 시각) · 원인(근거 로그 줄) · 절차와 단계별 결과 · 검증 표 · 남은 것 · 메일 요약 5 줄. 메일 수신은 문제·복구 → 전문가 목록 + 책임자.

## 밟았던 함정
- `kill -TERM` 뒤 감시자가 바로 안 빠지면 backoff 중이거나 자식이 rsync 류를 기다리는 것이다. 두 번째 TERM 은 즉시 탈출이니 상태를 먼저 본다.
- 확인 런의 DRAM 실패를 계수가 나온다고 넘긴 날이 있다. 로그를 센다.
- restart 메일은 감시자가 자동으로 보낸다. 같은 사건을 손으로 또 보내지 않는다 — 원인·조치가 든 후속 메일 한 통이면 된다.
- 알림 뒤에 따라오는 1 차 진단 메일(제목 `1 차 진단 : <사건> run <런> — <한 줄 결론>`, 책임자만)은 힌트다. 스크립트가 모은 증거 묶음만 읽고 쓴 추정이라, 수치와 결론은 로그로 다시 확인한 뒤에만 쓴다 — 2026-12-28 시험 진단은 'SADC 계수 정체' 를 짚었으나 SADC 계수는 1,024 사건 묶음으로 올라가서(동굴 약 22 Hz 에서 묶음 사이 약 46 초) 정상이었다. 진단 메일이 안 왔으면 `scripts/triage.sh --status` 의 '로그 끝'(같은 열쇠 재실행 간격 · 하루 상한 · 잠금)과, 본 알림 자체가 도배 방지로 생략됐는지를 본다.
