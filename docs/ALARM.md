# 알람 · 메일 · 자동 USB 복구

DAQ 가 멈췄을 때 **현장에서 소리로 알리고, 책임자에게 메일을 보내고,
USB 보드 문제라면 스스로 되살리는** 장치다.

2026-08-20 의 장애가 이 문서의 출발점이다 — run 4294 가 24시간을 정상으로
채운 직후 FADC USB 보드가 걸려 뒤따른 다섯 런이 모두 실패했고, 감시자가
포기한 뒤 **두 시간 넘게 아무도 몰랐다.** 사람이 손으로 밟은 복구 절차
(진단 → `usbreset` → 짧은 확인 런)를 그대로 코드로 옮긴 것이 이 장치다.
경위는 `CLAUDE.md` §11.49~11.51.

---

## 1. 무엇이 언제 일어나는가

```
   런 하나 실패
        │
        ├─ 감시자가 새 번호로 재시작            ──► 알림 : restart
        │
   (연속 실패가 max-consec-fail = 5 에 닿으면)
        │
        ▼
   scripts/usb-recover.sh
        │
        ├─ [1] 안전 확인 ─ 수집이 살아 있으면 아무것도 안 한다  (exit 3)
        ├─ [2] 진단     ─ USB 오류의 근거가 없으면 손대지 않는다 (exit 1)
        ├─ [3] usbreset ─ 최대 3회. 매번 고아 정리(killdaq) + usbreset 2 회 연속 + 3분 확인 런
        │        │
        │        └─ 통과 ──► exit 0 ──► 감시자가 실패 카운터를 0 으로 되돌리고
        │                               수집을 이어간다     ──► 알림 : recovered
        ├─ [4] 전원 재투입 (recover_power_cycle = 1, 6 h 에 2 회까지)  ★ 2026-11-05
        │        killdaq -> pdu-power.sh cycle --allow-supervisor (TCB 먼저, 30 s 뒤 FADC·SADC)
        │        -> 보드 3 종 90 s -> NOTICE_CODE_RUN.sh (120 s 제한) -> usbreset 2 회
        │        -> 10 s 더미 런 -> 확인 런 (실패 시 usbreset 1 회 + 확인 런 2 회 더)
        │        ├─ 통과 ──► exit 0                                  ──► 알림 : recovered
        │        └─ 실패 ──► exit 2 ──► 알람 + 전문가 메일            ──► 알림 : recovery_failed
        │
        └─ (자동 복구가 꺼져 있으면 바로)                    ──► 알림 : fatal
```

`stale`(런이 쓰기 도중 heartbeat 가 멎음)은 위와 별개로 감지될 때마다 알린다.

### 감시자가 못 보는 것 — `scripts/chainwatch.sh` (2026-09-01 추가)

위 흐름은 전부 **감시자가 보는 것**, 즉 rcterm 이 실패하거나 heartbeat 가 멎는
경우다. 2026-09-01 에 그 그물 밖으로 두 가지가 빠져나갔다.

```
① /scratch 가 빠지자 postrun 이 죽었다        -> 아무 알림도 없었다
     수집은 /Data_ssd 라 멀쩡했고 heartbeat 도 정상이라 감시자는 조용했다
     사람이 pane 을 들여다보기 전까지 몇 시간을 몰랐다

② PMT HV 가 내려가 계수가 0 이 됐다           -> 아무 알림도 없었다
     rcterm 은 '정상 실행 중' 이다. 감시자의 stall 검사는 재시작만 되풀이해
     런 번호만 태운다 (4319 · 4320 이 그렇게 없어졌다)
```

`chainwatch.sh` 가 이 둘을 본다. cron 이 5분마다 부른다.

```
chain_down   /scratch 마운트 · postrun · dataflow 중 하나가 없다
rate_low     수집은 도는데 ADC 별 계수율 최솟값이 문턱 아래다
```

```bash
scripts/chainwatch.sh --status      # 읽기 전용. 지금 무엇이 빠졌는지 한 눈에
scripts/chainwatch.sh --dry-run     # 알림을 실제로 보내지 않고 판정만
```

**★ 합이나 평균이 아니라 ADC 별 최솟값을 본다.** 한 보드만 죽으면 합·평균은
멀쩡해 보인다 — `usb-recover.sh` 가 같은 이유로 같은 방식을 쓴다(§5 아래).

**★ 운용 중일 때만 본다.** tmux 세션 `daq` 도 없고 감시자도 없으면 사람이
일부러 세운 것이므로 아무 말도 하지 않는다. 정비하는 사람에게 알람을 울리는
감시는 곧 꺼지게 된다.

**★ 연속 2회여야 알리고, 이어지는 동안은 1시간에 한 번만 알린다.** 5분마다
같은 메일이 오면 사람이 필터를 만들고, 그러면 감시가 없는 것과 같아진다.

### 알리기만 하지 않고 손을 쓴다 — 2026-11-05 추가 (감사 D-1~D-4)

Claude 세션도 바깥 망도 없을 때 스스로 버티게 하려고 넣었다. 키는 전부 `config/notify.params`
(설명은 `config/notify.params.example` 의 '후처리 사슬 감시' 절).

| 사건 | 언제 | 무엇을 하나 | 끄는 키 |
|---|---|---|---|
| `rate_high` | ADC 별 **순간 계수율 `sr=`** 최댓값 ≥ 30 kHz (예전엔 누적 평균 `ar=` 이라 11-03 의 41.7 kHz 를 놓쳤다) | 알람 + 메일, 그리고 감시자에 `SIGUSR1` = 현재 런 정상 마감 뒤 cooldown 재기동. **런당 한 번.** `/proc/<pid>/status` 의 `SigCgt` 에 SIGUSR1 이 없으면(옛 감시자) 보내지 않는다 — 옛 판은 받는 즉시 죽는다 | `chain_rate_stop = 0` |
| `disk_low` · `mid_disk_low` | `/Data_ssd` 여유 < 700 GB (메일) · < 200 GB (알람 + 메일). `/data` 는 3000 / 500 GB (사건명 `mid_disk_low` -- 둘이 같은 이름이면 300 초 도배 방지에 둘째가 먹힌다) | 알림. 수준이 오르면 즉시, 같으면 1시간에 한 번 | 문턱 키 |
| `supervisor_down` | tmux `daq` 는 있는데 감시자가 없고(대기 standby 도 아니고), 감시자 로그의 마지막 `[SUP]` 줄이 `FATAL` 이거나 **stop 줄 없이 끊겼다**(OOM·kill -9, §11.208) | 알람 + 메일(전문가 목록 + 책임자), 그리고 supervisor pane 에 `daq-tmux.sh --print-cmd supervisor` 의 줄을 쳐서 다시 띄운다. **마지막 `[SUP]` 줄에서 30 분이 지난 뒤에만 · 시간당 1 회 · 하루 3 회.** `rcterm.params` 가 없거나 고아 `rcterm/daq/tcb/merger` 가 있거나 pane 에 무언가 돌고 있거나 멈춤 파일이 있으면 손대지 않는다. ★ `rcsupervisor stop` 또는 최근 5 줄에 `stop requested` 가 있으면(사람이 세움) 조용하다 | `chain_sup_autorestart = 0` |
| `chain_down` | postrun · dataflow 가 없다 (연속 2 회) | 그 pane 이 셸만 남아 있으면 `--print-cmd postrun|dataflow` 의 줄로 다시 띄운다. 시간당 1 회. **postrun 은 `/scratch` 가 빠져 있으면 띄우지 않고** 본문에 '저장소 서버의 10.0.0.11 프로파일을 지워 달라' 를 싣는다 (§10). dataflow 는 `/scratch` 와 무관하게 띄운다 (자체 마운트 가드, SSD 를 비우는 유일한 길) | `chain_autorestart = 0` |

**★ 사람이 손으로 작업할 때는 멈춤 파일을 만든다.** 이것이 있으면 D-3 · D-4 의 pane 재기동을 하지 않는다 (알림은 그대로 나간다).

```bash
touch /Data_ssd/LOG/chainwatch.hold      # 작업 시작
rm    /Data_ssd/LOG/chainwatch.hold      # 작업 끝 -- 잊으면 자동 재기동이 영영 꺼진 채다. --status 에 ★ 로 보인다
```

**★ 감시자가 이번 부팅 전에 끝났으면(정전·재부팅) FATAL 이든 사라짐이든 알림만 보내고 다시 띄우지 않는다** (`/proc/stat` 의 btime 과 마지막 `[SUP]` 줄 시각 비교). PC 만 켜졌다고 수집을 띄우지 말 것 — 저장소·HV 망·보드 전원·HV 가 따로 복구 대상이다 (CLAUDE.md §10 · §11.225).

**pane 에 명령을 치기 전에** 그 pane 의 마지막 줄이 맨 프롬프트(끝이 `$ # >`)인지 `capture-pane` 으로 본다. 사람이 쳐 두고
Enter 를 안 친 글자가 있으면 손대지 않는다 — 안 그러면 그 뒤에 명령이 이어 붙는다(리뷰 재현 `ran.txtecho …`). 맨 프롬프트여도
`C-a C-k` 로 줄을 한 번 비운 뒤 친다.

**감시자 대기(standby).** 새 감시자는 대기 상태를 `<heartbeat>.sup` (= `/Data/LOG/rcterm.hb.sup`; `time= pid= phase=standby
standby=<config|hardware|rate> run=`)에 쓰고 `rcterm.hb` 는 직전 런 그대로 둔다. chainwatch 는 그 파일이 15 분 안에 갱신됐고
`phase=standby` 면 대기로 본다 — supervisor_down 이 아니고 계수율·런 교체 판정도 하지 않는다. 그 파일이 없으면 `rcterm.hb` 의
`phase=standby` 도 받아들인다 (옛 판과의 호환).

pane 은 번호가 아니라 **제목의 열쇠말**(supervisor · postrun · dataflow)로 찾는다(`daq-layout.sh` 와 같다).
명령은 `send-keys -l` 로 글자를 넣고 Enter 를 따로 보낸다 — `send-keys "<명령>" Enter` 는 아무것도
안 칠 때가 있었다(CLAUDE.md §10). pane 이 '놀고 있다' 는 것은 그 셸이 터미널의 전경 그룹이라는 뜻이다
(`ps -o tpgid= -p <셸>` == 셸 pid).

`chainwatch.sh --status` 가 디스크·감시자 상태·자동 재기동 마지막 시각까지 보여 준다.

### 바깥 망이 끊겼을 때 — `scripts/netsync.sh` (2026-11-05 추가)

이 PC 의 바깥 출구는 `enp0s31f6` 하나다. 끊기면 메일·시트·웹 발행이 실패한다. 수집·후처리·저장소
링크(10.0.0.x)·PDU/HV(192.168.0.x)는 영향이 없다.

```
메일    daq-notify.sh 가 못 보낸 메일(망·인증 실패)을 /Data_ssd/LOG/MAILQ 에 쌓는다 (설정 오류 rc 2·3 은 쌓지 않는다)
        mailq-send.sh (cron 5분) 가 /scratch/MAILQ 와 함께 비운다.
        ★ 망 실패(send_mail rc 5)는 시도 횟수에 세지 않는다 -- 예전엔 25분 끊기면 큐가 통째로 failed/ 로 갔다
        ★ 인증 실패(send_mail rc 4 = 비밀번호 거부 535)도 세지 않는다 (2026-12-08). 그 회차를 멈추고
          /Data_ssd/LOG/mailq-send.authfail 에 처음·마지막 시각·횟수·서버 응답을 남긴다. 이어지는 동안은
          mail_auth_retry_min(기본 30 분)에 한 번만 다시 로그인한다. 성공하면 '인증 복구 (N 시간 M 분, 밀린 K 통)'
          mailq-send --status · chainwatch --status · rcmon 화면에 ★ '메일 인증 실패 N 시간째' 한 줄.
          mail_auth_alarm = 1 이면 그 구간에 알람 한 번 (기본 꺼짐)
          ★ config/notify.params 를 고치면(mtime 이 마지막 시도보다 새로우면) 간격을 기다리지 않고 다음 회차가 바로 시도한다.
            지금 당장 시도하려면 : MAILQ_AUTH_RETRY_MIN=0 scripts/mailq-send.sh  (손으로 돌려 물러날 때 stderr 에도 같은 안내)
          서버 응답이 4xx (454 Too many login attempts 등) 면 '일시 거부' 로 따로 찍는다 -- 비밀번호 문제가 아닐 수 있다
        큐 상한 500 통 (넘치면 오래된 것부터 failed/)
        도배 방지 표식은 보냈거나 쌓은 뒤에만 남긴다
netsync cron */5 :  dns · smtp:587 · sheets:443 · ssh khu 를 재고 /Data_ssd/LOG/netsync.state 에 net=up|down
        down 은 연속 2 회 실패에서. 그때 net_down 메일 한 통이 큐에 (복귀 뒤 나간다). 소리는 없다
        복귀하는 순간 : mailq-send · sheetlog-auto --force · backup-sheetlog · reactor-power-log · websummary(뒤에서)
                        + net_restored 메일 한 통 (단절 시간 · 밀린 메일 · 등재 런)
다른 cron  netsync_is_down (scripts/netsync-lib.sh) 이 참이면 daq-notify 는 곧바로 큐에 쌓고, mailq-send 는 보내지 않고,
        sheetlog-auto 는 건너뛴다. ★ 상태가 15분보다 오래되면 '모른다' 로 보고 그냥 시도한다 (netsync cron 이 죽었을 때)
sheetlog-auto  등재 실패 메일은 같은 사유로 한 번만 (/Data_ssd/LOG/sheetlog-auto.failstate). 성공하면 지운다
```

```bash
scripts/netsync.sh --status       # 읽기 전용. 망에 붙지도 않는다
scripts/netsync.sh --dry-run      # 재기는 하되 상태를 안 바꾸고 아무것도 안 내보낸다
scripts/netsync.sh --install-cron # crontab 에 */5 한 줄 (기존은 ~/crontab.bak-<시각>)
scripts/mailq-send.sh --status    # 두 큐를 다 보인다
```

### 감시가 멎은 것을 본다 — 감시의 감시 (watchdog, 2026-12-27 추가)

올해 사고의 절반은 고장이 아니라 **감시가 조용히 멎은 것**이었다 — 메일 인증 실패 11 일(§11.247), 웹 발행 27 일(§11.212),
faultwatch 9 시간 50 분(§11.251), tailfinish 한 달(§11.245). 감시는 이상이 있을 때만 말하므로 침묵이 정상처럼 보였다.

```
성공 표식  cron 감시 스크립트가 회차를 제대로 마칠 때마다 /Data_ssd/LOG/watchdog/<이름>.ok 를 touch (scripts/watchdog-lib.sh)
           할 일이 없는 정상 회차도 남긴다. 잠금에 막힌 회차 · 실패한 회차 · --dry-run · --status 는 남기지 않는다
           chainwatch · mailq-send · netsync · faultwatch · minerwatch · sheetlog-auto · backup-sheetlog · reactor-power-log
           · websummary (dqwatch 는 그쪽이 남긴다)
판정       chainwatch (*/5) 가 표 config/watchdog.list (없으면 내장 표, 예시 config/watchdog.list.example) 의 나이를 본다
             mailq-send 20 · netsync 20 · faultwatch 40 · dqwatch 40 · minerwatch 40 · sheetlog-auto 150 · backup-sheetlog 150
             · reactor-power-log 150 · mpvwatch 150 (mtime:/Data_ssd/LOG/mpvwatch/mpvwatch.log) · websummary 480  [분]
           chainwatch 자신은 netsync 가 본다 (15 분, NETSYNC_CHAINWATCH_MAX_MIN)
           낡으면 watchdog_stale = 알람 + 책임자 메일. 같은 이름은 6 시간에 한 번, 한 회차의 여럿은 한 통.
           되살아나면 로그에 '해소'. crontab 에 그 줄이 없으면 판정하지 않는다 (일부러 뺀 것).
           표식이 처음부터 없으면 처음 본 시각(.seen.<이름>)부터 잰다 = 배포 뒤 유예
           ★ '운용 중' 게이트 · 멈춤 파일(chainwatch.hold)과 무관하게 언제나 본다
보류       표의 5 째 열 needs (net · nfs · -) : netsync 가 net=down 이면 needs=net 이, /scratch 가 빠지면 needs=nfs 가 '판정 보류'
           (원인이 이미 따로 알려진 정지 -- 망 단절 · chain_down). 드릴 플래그(drill.active)가 있으면 모두 보류. 멈춤 파일은 보류 사유가 아니다.
           로그에 '판정 보류' 한 줄, --status 에 '보류 : 망 단절'. 표 파일에 열이 없으면 이름으로 내장 기본값
           crontab -l 이 실패하면 그 회차는 판정하지 않고 로그는 1 시간에 한 번, --status 에 ★
postrun    수집 중 heartbeat 서브런 - 그 런의 PRD 개수 > 문턱 이 연속 2 회면 watchdog_stale postrun_lag.
           문턱 = max(chain_postrun_lag_max(30), config/postrun.params 의 late_wait_min + lag + 5) -- 운영(60, 6) 은 71.
           동굴 저계수율에서 SADC 를 60 분까지 기다리는 정상 지연을 고장으로 읽지 않으려는 것
메일 막힘  두 큐(mail_queue · /scratch/MAILQ)의 가장 오래된 메일이나 메일 인증 실패 상태가 mail_stall_alarm_min(120 분)을 넘으면
           소리 알람 한 번 (메일이 막혔으니 메일로는 못 알린다). 큐가 비어도 알람은 스스로 끄지 않는다 -- 로그에 '해소' 만.
           ★ 인증 실패(535)도 곧바로가 아니라 이 120 분 기준으로 울린다 (mail_auth_alarm = 1 이면 mailq-send 가 따로 먼저 울린다)
메일 포기  두 큐의 failed/ 에 mail_failed_window_h(24) 시간 안에 새로 들어온 메일(mailq-send 가 5 회 뒤 포기한 것)이 있으면
           소리 알람 한 번 (사유 : 개수 · 가장 최근 제목). 새 파일이 들어오면 다시. --status 에 ★
표시       알림·알람을 실제로 낸 회차에만 6 시간 표시(.alert.<이름>)와 '알람 냄' 표시를 남긴다 -- --no-notify 회차나
           알림·알람이 실패한 회차는 다음 회차가 다시 시도한다
화면       chainwatch --status 의 '감시의 감시' 표 + '메일 큐' 줄. rcmon 은 /Data_ssd/LOG/watchdog/alerts.txt 의 ★ 줄과
           chainwatch 표식이 15 분 넘게 낡았을 때 한 줄
```

### 수집이 서 있는데 아무도 모를 때 — 재부팅 · tmux 닫힘 (2026-12-27 추가, H1)

chainwatch 의 게이트는 tmux 세션 `daq` 도 감시자도 없으면 '사람이 일부러 세운 것' 으로 보고 아무것도 점검하지 않는다. 그런데
**PC 가 예기치 않게 재부팅되거나 tmux 세션이 실수로 닫혀도 정확히 그 상태**라 수집이 서 있는데 알림이 0 이었다. 11-05 부터
"일부러 세울 때는 `chainwatch.hold` 를 남긴다" 가 규칙(CLAUDE.md 10)이므로, 이제 '일부러' 인지는 멈춤 파일로 가린다.
게이트 · 멈춤 파일과 무관하게 매 회차 본다.

```
host_rebooted  부팅 시각(/proc/stat btime)이 state 의 last_boot 와 다르면 부팅 한 번에 한 통 (알람 + 메일, 기본 both)
               본문 : 부팅 시각 · 직전 heartbeat 의 런/서브런/시각 · hold · tmux · 감시자 · /scratch · 복구 순서 (11.225 · 11.244)
               배포 직후 첫 회차는 값만 심고 알리지 않는다. 알림이 실패하거나 --no-notify 면 last_boot 를 안 바꿔 다음 회차가 다시
               그 회차에는 daq_idle 을 내지 않는다 (본문에 다시 띄우는 법이 있다). 60 분 뒤에도 서 있으면 daq_idle
host_rebooted_hold  재부팅 때 멈춤 파일이 있으면 = 계획된 작업 : 소리 알람 없이 책임자 메일만 (기본 mail, 전문가 목록 밖)
daq_idle       수집이 돌지 않는다 = 감시자 없음 그리고 heartbeat 가 running 이 아니거나 낡음 (standby 신선은 '돈다' 로 본다)
               그 상태가 chain_idle_alarm_min(60) 분을 넘고 멈춤 파일이 없으면 알람 + 메일 (기본 both), 이어지면 6 시간에 한 번
               '서 있기 시작한 때' = state 의 idle_since, 처음 보면 heartbeat mtime(마지막으로 살아 있던 때)
               멈춤 파일이 있으면 알리지 않고 --status 에 '세워 둠 (hold) N 시간째' 만. 드릴 중이면 보류
               ★ hold · 드릴 동안은 정지 시계를 매 회차 지금으로 다시 심는다 -- hold 를 지운 때부터 60 분을 잰다
                 (오래 세워 둔 뒤 rm 하자마자 알림이 나가지 않게. 그 사이 감시자가 다시 뜨면 0 건)
               tmux 가 있고 감시자가 FATAL · 사라짐(supervisor_down 이 알림) · 자동 재기동 하루 상한이면 겹쳐 알리지 않는다
               --max-cycles · --dry-run 시험 런으로 스스로 끝난 뒤에도 60 분이 지나면 알린다 (문구에 그 사실)
화면           chainwatch --status 의 '수집 : 도는 중 / ★ 서 있음 N 분째 (hold 있음|없음)' · '부팅 : <시각> (N 시간 전)' 줄,
               rcmon 은 alerts.txt 의 '★ 수집 서 있음' 줄
```

메일이 오면 : 일부러 세운 것이면 `touch /Data_ssd/LOG/chainwatch.hold` (다시 받을 때 `rm`), 아니면 `scripts/daq-tmux.sh --start`.
재부팅 뒤라면 PC 만 켜졌다고 띄우지 말고 저장소 IPv4 → /scratch → HV 망 → 보드 전원(PDU, TCB 먼저) → NOTICE → usbreset 2 회 →
확인 런 → HV 채널 → `scripts/daq-tmux.sh` 순서로 (CLAUDE.md 11.225 · 11.244). `host_rebooted` · `daq_idle` 은 문제이므로
`mail_expert_events` 에 넣어 전문가 목록 + 책임자에게 가게 한다 (예시 파일에 넣어 두었다).

### 운영 표식 — 시험 사본이 진짜 알람·메일을 내지 못하게 (2026-12-27 추가)

시험·검토자가 가짜를 넘기는 이름을 틀리면(옵션 대신 없는 환경변수 등) 작업 클론에서 돈 스크립트가 **실험실의 진짜 알람을 울린다**
(§11.212 · §11.231 에 이어 12-27 검토 재현에서 세 번째). 그래서 소리와 메일을 내는 두 곳에 문을 달았다.

```
표식      ${DAQ_OPS_MARK:-/Data/LOG/ops-repo.path} 한 줄 = 운영 저장소의 절대 경로
판정      표식이 있고 그 경로(readlink -f)가 지금 도는 스크립트의 저장소가 아니면 '운영 아님'
           표식이 없거나 비었거나 못 읽으면 예전처럼 (fail-open -- 표식을 안 만든 PC 에서 알람이 사라지지 않게)
잠그는 것  scripts/daq-alarm.sh --raise · --loop  -> 소리 루프를 띄우지 않고 rc 0, 사유 한 줄 (상태 파일 옆 daq-alarm.nonops.log)
           tools/notify/send_mail.py 실제 발송   -> 보내지 않고 rc 7 (--dry-run 은 그대로)
           mailq-send.sh 는 rc 7 을 횟수에 세지 않고 큐에 둔 채 그 회차를 끝낸다 · daq-notify.sh 는 큐에도 쌓지 않고 로그만
풀기      DAQ_ALLOW_NONOPS=1 (시험 전용 -- 같은 시험이 소리·SMTP 가 가짜인지 먼저 확인할 것)
화면      daq-alarm.sh --status · chainwatch.sh --status 의 '운영 표식 : <경로> (이 판은 운영 | 운영 아님 -- 실제 알람·메일 잠김 | 표식 없음)'
           표식 내용이 절대 경로가 아니면 cwd 에 따라 판정이 갈리므로 '표식 없음' 으로 보고(잠그지 않음) 경고 한 줄
드러내기  cron 이 부른 chainwatch 가 자신을 '운영 아님' 으로 보면 chainwatch.log 에 1 시간에 한 번 ★, rcmon alerts 줄
           '★ 운영 표식이 이 저장소가 아니다 -- 알람·메일이 잠겨 있다', --status ★. 표식이 낡으면 진짜 알람·메일이 전부 조용히 안 나간다
```

새 PC · 운영 디렉터리를 옮겼을 때 한 번 :

```bash
echo /home/frontend/DAQ/RENE-daq-rcterm > /Data/LOG/ops-repo.path      # 운영 저장소 경로로
scripts/daq-alarm.sh --status | head -1                                   # '이 판은 운영' 이어야 한다
```

알림이 오면 : `scripts/<이름>.sh --status` → 로그 끝 → `fuser -v <잠금 파일>` (알람 루프가 잠금을 물려받은 12-25 사고) →
`crontab -l | grep <이름>`. 고치면 다음 회차에 표식이 갱신되고 '해소' 가 남는다. 알람은 `scripts/daq-alarm.sh --silence`.

---

## 2. 구성 요소

| 파일 | 하는 일 |
|---|---|
| `scripts/daq-alarm.sh` | 소리를 켜고 끈다. 사람이 끌 때까지 반복한다 |
| `scripts/daq-notify.sh` | 사건 하나를 알람과 메일로 내보내는 **단일 진입점** |
| `tools/notify/send_mail.py` | SMTP 발송 |
| `scripts/usb-recover.sh` | 진단 + `usbreset` + 확인 런 |
| `scripts/chainwatch.sh` | 후처리 사슬과 계수율을 5분마다 본다 (cron). 감시자 밖의 그물 |
| `config/notify.params` | 위 다섯이 함께 읽는 설정. **`.gitignore` 대상** |

**감시자는 이것들을 '바깥 프로그램'으로만 다룬다.** 알림이나 복구 로직이
감시자 안에 들어오면 그것이 죽을 때 감시자까지 끌고 내려간다.
`rcsupervisor` 가 `RunControl.cc` 를 링크하지 않는 것과 같은 이유다(§5).

---

## 3. 처음 설정할 때

```bash
cp config/notify.params.example config/notify.params
chmod 600 config/notify.params
vi config/notify.params        # smtp_user / smtp_pass / mail_to / mail_to_expert

**★ 수신자 목록은 둘이고 서로 독립이다.** 전문가는 일상 알림을 받지 않는다.

| 설정 | 받는 사건 | 성격 |
|---|---|---|
| `mail_to` (책임자) | restart · stale · recovered · backup_audit · sheetlog | 일상. 하루 여러 통 |
| `mail_to_expert` (전문가) | recovery_failed · fatal | **사람이 현장에 가야 할 때만** |

`mail_to_expert` 가 비어 있으면 `mail_to` 로 간다(`send_mail.py:36`). 바꾼 뒤에는
발송하지 말고 확인할 것 — **`--dry-run` 이 실제 수신자를 그대로 찍는다.**

```bash
python3 tools/notify/send_mail.py --params config/notify.params --to expert \
        --subject '수신자 확인' --dry-run
```

```

**Gmail 을 쓴다면 계정 비밀번호가 아니라 '앱 비밀번호'여야 한다.**
2단계 인증을 켠 뒤 Google 계정 > 보안 > 앱 비밀번호에서 발급받는다.
16자 소문자이고 계정 비밀번호와 전혀 다르게 생겼다.

계정 비밀번호를 넣으면 Gmail 이 이렇게 거절한다(2026-08-20 실측) :

```
535 5.7.8 Username and Password not accepted.
https://support.google.com/mail/?p=BadCredentials
```

★ send_mail.py 는 이 거부를 **rc 4 `SMTP 인증 실패 (로그인 거부, rc 4) : 서버 응답 '535 5.7.8 …'`** 로 찍는다
(2026-12-08 부터). 그 전에는 파이썬 `smtplib.login()` 이 PLAIN 535 뒤 같은 연결에서 LOGIN 을 또 시도하고
Gmail 이 그 두 번째 AUTH 에서 끊어, `SMTP 발송 실패 (연결) … Connection unexpectedly closed` / rc 5 로
가려졌다 (11-27 ~ 12-08 의 11 일). 지금은 광고된 방식 하나로 한 번만 로그인한다.
`SMTP 발송 실패 (연결, 로그인 단계에서 끊김 …)` 이면 535 없이 로그인 도중 끊긴 것이다 — 망일 수도,
거부일 수도 있다.

**메일이 실패해도 알람은 울린다.** 일부러 그렇게 나눠 두었다 —
소리는 소리대로 나야 한다. 실측으로 확인했다.

**값 안에 `#` 을 쓰지 말 것.** 파서가 주석으로 보고 잘라낸다.

확인 :

```bash
scripts/daq-alarm.sh --test                     # 소리가 나는가
scripts/daq-notify.sh --dry-run restart         # 메일 본문이 어떻게 생겼나
python3 tools/notify/send_mail.py --params config/notify.params \
        --to routine --subject '시험' --dry-run
scripts/usb-recover.sh --diagnose               # 지금 USB 문제로 보이는가 (읽기 전용)
```

### PC 스피커는 root 조치가 한 번 필요하다 — ★ `usermod` 로는 안 된다

케이스 내부 비프는 `/dev/input/...` 쓰기 권한이 있어야 한다. 없으면
`daq-alarm.sh` 가 한 줄 알리고 **사운드카드만** 쓴다(동작은 한다).

**`sudo usermod -aG input <계정>` 은 이 상황에서 통하지 않는다.** 알람을
띄우는 것은 감시자이고, 감시자는 tmux 서버에서 뻗어나온다. 이미 떠 있는
tmux 서버는 `usermod` 이전의 보조그룹을 그대로 붙들고 있어서, **재로그인을
해도 tmux 서버를 다시 띄우지 않는 한(= 수집 중단) 적용되지 않는다.**
2026-08-20 에 실측으로 확인했다 — 계정에는 `input` 이 들어갔는데
tmux 서버와 감시자의 `/proc/<pid>/status` 는 여전히 `Groups: 18 1001` 이었다.

**그룹이 아니라 '소유자'를 주면 그 문제가 사라진다.** uid 로 판정되므로
보조그룹과 무관하고, 재로그인도 DAQ 중단도 필요 없으며 재부팅에도 남는다.

**★ 한 줄씩 그대로 복사할 것.** 여러 줄짜리 heredoc 은 터미널에 붙여넣을 때
깨지기 쉽다 — 2026-08-20 에 실제로 깨져서, `tee` 가 규칙 내용을 파일 이름으로
받아 저장소에 root 소유 빈 파일 여섯 개를 만들고 규칙은 생기지 않았다.

```bash
echo 'SUBSYSTEM=="input", KERNEL=="event*", ATTRS{name}=="PC Speaker", OWNER="frontend", GROUP="input", MODE="0660"' | sudo tee /etc/udev/rules.d/99-rene-pcspkr.rules
sudo udevadm control --reload
sudo udevadm trigger --subsystem-match=input --action=change
```

확인 — **소유자가 `frontend` 로 바뀌었으면** 된 것이다. `root input` 그대로면
규칙이 안 걸린 것이니 위 첫 줄이 제대로 들어갔는지 다시 볼 것.

```bash
grep -rn 'PC Speaker' /etc/udev/rules.d/     # 규칙이 들어갔나 (파일명은 아무거나 된다)
ls -la $(readlink -f /dev/input/by-path/platform-pcspkr-event-spkr)
scripts/daq-alarm.sh --test        # 이제 '권한 없음' 경고가 안 나와야 한다
```

udev 는 **파일 이름을 따지지 않는다** — `.rules` 로 끝나기만 하면 된다.
이 사이트에는 `99-rene-pscpkr.rules` 로 들어갔고 그대로 잘 돈다.

### 감시자에 붙이기

`config/rcsupervisor.params` 에 세 줄을 넣는다(예시 파일에 이미 들어 있다).

```
notify-cmd    = /home/frontend/DAQ/RENE-daq-rcterm/scripts/daq-notify.sh
notify-params = /home/frontend/DAQ/RENE-daq-rcterm/config/notify.params
recover-cmd   = /home/frontend/DAQ/RENE-daq-rcterm/scripts/usb-recover.sh
```

넣지 않아도 `scripts/daq-tmux.sh --start` 로 띄우면 `config/notify.params` 가
있을 때 자동으로 붙여 준다. **기동 로그에서 실제로 걸렸는지 반드시 확인할 것** —
설정을 안 고쳐 조용히 꺼져 있는 것이 가장 위험한 실패 방식이다.

```
[SUP] notify=/.../daq-notify.sh  recover=/.../usb-recover.sh  (params set)
```

`(off)` 로 나오면 안 걸린 것이다.

---

## 4. 알람이 울렸을 때

```bash
scripts/daq-alarm.sh --status      # 왜 울리는가, 언제부터인가
scripts/daq-alarm.sh --silence     # 끈다. '사람이 인지했다'는 뜻이다
```

상태 화면(`scripts/rcmon.sh`, tmux 좌상단 pane)에도 붉은 배너로 뜬다.
**소리를 끄는 것과 문제를 고치는 것은 다르다.** 끄기 전에 메일 본문이나
`--status` 로 사유를 먼저 볼 것.

---

## 5. 설계에서 신경 쓴 것 ★ 되돌리기 전에 읽을 것

**5.1 안전 게이트를 없애지 말 것.** `usb-recover.sh` 는 맨 처음에
`rcterm`/`daq`/`tcb`/`merger` 프로세스와 7809·7814·7815 포트를 확인하고,
하나라도 살아 있으면 **종료코드 3 으로 즉시 물러난다.** `usbreset` 은 보드를
리셋하므로 진행 중인 런이 그 자리에서 깨진다. 실측으로 확인했다 — 수집 중에
돌리면 `rcterm daq tcb / 열린 포트 3개` 를 잡아내고 아무것도 하지 않는다.

**5.2 진단 없이 리셋하지 않는다.** USB 오류의 근거(`LIBUSB_ERROR_` 전부 ·
`Fail to align DRAM` · `no module linked` · `open falied` · dmesg 의
`device descriptor read`, 또는 보드가 `lsusb` 에서 사라짐)가 없으면 종료코드 1 로
물러난다. 원인이 다른데 보드를 흔들면 문제만 더 어려워진다. **`CupFADCT::Open`
만으로는 잡지 않는다** — 정상 로그에도 `CupFADCT::Open: ... opened` 가 있다.

**5.3 최근 실패 런의 로그를 본다 (2026-11-05 에 바꿨다).** 예전에는
`/Data_ssd/LOG` 에서 60분 안에 쓰인 파일만 봤는데, postrun 의 logrotate 가 실패 런
로그를 몇 분 안에 `/scratch/DAQ_LOG/RAW_log/` 로 옮겨 놓아 근거를 놓쳤다
(§11.169). 이제는 `rcterm.log` 의 최근 `recover_log_age_min` 분 안 `booting run`
줄과 감시자 heartbeat 의 run 으로 **런 번호**를 고르고, 그 런의 TCB · FADCDAQ ·
SADCDAQ 로그를 `/Data_ssd/LOG -> RAW_log -> RAW_log.old*` 순으로 찾는다(postrun 의
`find_tcblog` 와 같은 규칙). 사람이 손으로 돌릴 때는 `--runs 4424,4425`.

**5.4 계수율은 ADC 별 최솟값과 최댓값으로 본다.** 한 보드만 죽으면 합도
평균도 멀쩡해 보인다 (08-20 장애). 반대로 전원 재투입 뒤 트리거 설정이 날아가면
모든 ADC 가 20 배가 된다(23,527 Hz, §11.119) — `recover_max_rate`(20000) 위는 불합격.

**5.5 확인 런 없이 '복구됐다'고 하지 않는다.** 3분짜리 런을 실제로 돌려
① 종료코드 0 ② **TCB 로그 `is aligned` 8 줄 · `Fail to align` 0** ③ TCB·FADCDAQ·
SADCDAQ 로그에 LIBUSB·TIMEOUT·OVERFLOW 0 건 (**마감 읽기 포함** — 마감 TIMEOUT 뒤
다음 부팅은 OVERFLOW 로 죽는다, §11.223) ④ FADC 산출 1 MB 이상 ⑤ 계수율 범위 —
다섯을 다 통과해야 복구로 친다. 계수가 나와도 DRAM 이 안 맞은 채일 수 있다
(§11.171 · §11.208). 확인 런 로그 셋은 `/Data/LOG/usb-recover-<시각>.d/` 에 남는다.
확인 런은 `--no-db --run 999999` 로 돌아 **런 카탈로그를 더럽히지 않는다.**

**5.5a 시도 사이에 고아를 치운다.** 실패한 확인 런은 `daq`·`tcb` 를 남겨 포트를
잡는다. 치우지 않으면 다음 시도가 전부 포트 가드에 걸려 헛돈다. 시도마다
`scripts/killdaq.sh -b <bindir>` 뒤 프로세스·포트가 비었는지 다시 본다.

**5.5b 전원 재투입은 상한이 있다.** 복구 호출당 1 회, `recover_power_window_h`(6) 시간에
`recover_power_max`(2) 회. 기록은 `recover_power_state` 에 한 줄씩(시도 전에 적는다 —
도중에 실패해도 센다). 상한에 닿으면 `recovery_failed` 로 사람을 부른다. 감시자가
기다리는 중이므로 `pdu-power.sh` 에는 `--allow-supervisor` 를 준다 — rcsupervisor
만 예외이고 rcterm·daq·tcb·merger 가 살아 있으면 그대로 거부한다.
**키가 없으면 0(꺼짐)이다** — `git pull` 만으로 전원을 내리기 시작하면 안 된다.
**전원은 하드웨어성 불합격이 있을 때만 내린다.** 확인 런이 rcterm rc≠0 · DRAM · USB/TIMEOUT/OVERFLOW ·
산출 크기로 떨어졌거나 보드가 `lsusb` 에 없을 때만 전원 단계로 간다. **계수율 창만 어긋난 불합격**(하한·상한·미기록)은
설정 탓일 수 있으므로(typeB 40 Hz, 낮 thr100_m2 20 kHz 위) 전원 없이 exit 2 와 `recover_check_params` / `recover_min_rate`
확인 안내로 끝낸다. 상한 값(`recover_power_max` · `recover_power_window_h`)이 정수가 아니면 전원 단계를 막는다.
확인 런 999999 자신은 '실패 런' 으로 세지 않는다. 실패로 끝나기 전에 고아를 한 번 더 치운다.

**5.6 알림 실패가 감시자를 끌고 내려가면 안 된다.** `Notify()` 는 백그라운드로
던지고 결과를 보지 않는다. 메일이 안 나가는 것보다 수집이 멎는 것이 나쁘다.
반대로 `RunRecover()` 는 결과를 봐야 하므로 동기로 부른다.

**5.7 같은 사건을 두 번 알리지 않는다.** 복구 스크립트가 이미
`recovery_failed` 로 알렸으면 감시자는 `fatal` 을 보내지 않는다. 그쪽 메일이
시도 기록까지 담고 있어 훨씬 쓸모 있다.

**5.8 도배를 막되, 놓치면 안 되는 것은 막지 않는다.** `mail_min_interval`
(기본 5분)로 같은 사건의 반복 발송을 억제하지만 `recovery_failed` 와 `fatal`
은 이 제한을 받지 않는다.

---

## 6. 하드웨어 없이 시험한 것 (2026-08-20)

| 시험 | 결과 |
|---|---|
| 안전 게이트 (수집 중 실행) | `rcterm daq tcb` + 포트 3개 감지, exit 3, 무접촉 ✅ |
| 진단 — 장애 로그가 창 안에 있을 때 | `FADC` 를 정확히 지목 (사람의 판정과 일치) ✅ |
| 진단 — 보드가 정상일 때 | "USB 문제 아님" exit 1 ✅ |
| 알람 켜기/상태/끄기 | 상태 파일·좀비 프로세스 정리까지 확인 ✅ |
| 소리 경로 | `pw-play` OK / `aplay -D default` OK / `plughw:0,0` 실패(대체 경로) ✅ |
| 감시자 A — 복구 성공(0) | 실패 카운터 0 으로 되돌리고 수집 계속, exit 0 ✅ |
| 감시자 B — 복구 실패(2) | 포기, exit 2, `fatal` 중복 알림 없음 ✅ |
| 감시자 C — USB 문제 아님(1) | 위와 동일 ✅ |
| 감시자 D — `--no-auto-recover` | 복구 시도 0회, `fatal` 알림 발송 ✅ |
| 감시자 E — heartbeat 정지 | `stale` 로 런 번호와 사유까지 실어 알림 ✅ |

가짜 `rcterm`/복구 스크립트로 돌렸다. **하드웨어를 전혀 건드리지 않았다.**
`--bindir` 을 비워 두면 감시자의 `pkill` 정리가 통째로 생략되므로, 살아 있는
DAQ 옆에서 시험할 때는 반드시 그렇게 할 것.

**아직 실전에서 확인하지 못한 것** — 실제 보드가 걸린 상태에서의
`usbreset` 자동 복구. 다음에 같은 장애가 나야 확인된다.

### 2026-11-05 다시 짠 뒤의 시험

`tests/usb-recover.test.sh` (100 건) — `USBRECOVER_TEST_HOOK` 으로 usbreset · lsusb ·
rcterm · pdu-power · NOTICE · killdaq · sleep · pgrep · ss · dmesg 를 전부 갈아끼운다.
DAQ 로그 픽스처는 실물(`tests/fixtures/usb-recover/`). 옮겨진 로그 탐색 · 패턴 ·
고아 정리 · usbreset 횟수 · DRAM/마감 TIMEOUT/상한 불합격 · 전원 단계 순서 · 상한 state ·
`--dry-run` 무접촉 · `--force-power-cycle` · NOTICE timeout 중단. **실물 전원 단계는
아직 한 번도 돌지 않았다** — 수집 대기 중 사용자 승인 뒤 한 번 볼 것.

```bash
scripts/usb-recover.sh --diagnose --runs 4424,4427        # 읽기 전용
scripts/usb-recover.sh --dry-run --force-power-cycle      # 계획만. PDU·usbreset·rcterm 0 회
```

## 7. 바깥에서 보는 법 — `summary.txt` 한 파일 (2026-12-27)

PC 안의 감시(chainwatch · netsync · faultwatch · dqwatch …)가 멎었는지, 수집이 돌고 있는지를 **PC 밖에서
파일 하나만 읽어** 판단하려고 만들었다. chainwatch 가 실제 회차(5 분)마다
`/Data_ssd/LOG/watchdog/summary.txt` 를 임시 파일 + rename 으로 갈아쓴다 (읽는 쪽이 반쪽 파일을 보지 않는다).
`--status` · `--dry-run` 은 쓰지 않는다. 다른 스크립트의 `--status` 를 부르지 않고 chainwatch 가 그 회차에 이미
잰 값과 상태 파일만 옮긴다. **주소 · 자격증명 · 망 주소는 싣지 않는다.**

```bash
ssh <이 PC> cat /Data_ssd/LOG/watchdog/summary.txt      # 바깥에서 읽는 것은 이것 하나
```

**PC 가 꺼지거나 망이 끊겨 이 파일조차 못 읽을 때는** 구글 쪽이 대신 본다 — `scripts/extwatch.sh` 가 5 분마다 이 요약의
허용 목록 키를 전용 구글 시트 한 줄에 쓰고, 그 시트의 Apps Script 가 20 분 넘게 안 바뀌면 구글에서 직접 메일을 보낸다
(PC 전원 · 사이트 망 · cron · 우리 메일 경로와 무관). 설치 · 칸 배치 · 끄는 법은 [`docs/EXTWATCH.md`](EXTWATCH.md).

### 7.1 바깥 쪽의 판정 순서

| 순서 | 보는 것 | 뜻 | 할 일 |
|---|---|---|---|
| 1 | `ssh` 자체가 실패 | PC 가 꺼졌거나 망이 끊겼다 (PC 안 감시는 이것을 알릴 수 없다) | 현장 · 전원 · 망 확인 |
| 2 | 파일 mtime(또는 `time=`)이 지금보다 **15 분 넘게** 낡음 | PC 는 살아 있으나 chainwatch(= PC 안 감시의 뿌리)가 멎었다. 그 뒤의 값은 전부 믿지 말 것 | `crontab -l` · `/Data_ssd/LOG/chainwatch.log` · 잠금(`fuser -v /Data_ssd/LOG/.chainwatch.lock`) |
| 3 | `boot=` 이 전에 본 값과 다름 | 재부팅했다 | 아래 `acq_*` · `hold` 로 수집이 다시 섰는지 |
| 4 | `wd_stale=` 이 비어 있지 않음 | 그 이름의 cron 감시가 허용 나이를 넘겨 멎었다 (`wd_<이름>=` 줄에 나이/허용/판정) | 해당 스크립트 로그 (§11.262) |
| 5 | `acq_phase=running` 이 아님 · `acq_hb_age_s` 가 120 s 넘음 · `supervisor=0` · `acq_min_rate_hz` 가 평소보다 크게 낮음 | 수집이 서 있다 | `hold=1` 이면 계획된 정지(`hold_reason=`), 아니면 사건 |
| 6 | `alarm=1` | 실험실 소리 알람이 울리는 중 (`alarm_reason=`) | `scripts/daq-alarm.sh --status` |
| 7 | `mailq_n>0` 이고 `mailq_oldest_min` 이 크다 · `mail_auth_fail=1` · `mail_failed_recent>0` | 메일이 막혀 PC 안 알림이 사람에게 안 간다 | `scripts/mailq-send.sh --status` (§ 메일 인증 실패) |
| 8 | `dq_active>0` · `fw_active=1` | 자료 품질 · 트리거 고장 알림이 켜져 있다 | `scripts/dqwatch.sh --status` · `scripts/faultwatch.sh --status` |

`postrun=0` · `dataflow=0` · `scratch_mounted=0` 은 후처리 사슬이 끊긴 것(chain_down), `ssd_free_gb` · `data_free_gb`
는 디스크 여유 GB, `postrun_lag` 은 수집 중 heartbeat 서브런 − PRD 개수다. 값을 못 잰 칸은 `-`, 읽다 실패한 칸은 `?`.

### 7.2 열쇠

```
schema time time_str host boot boot_str gate hold hold_reason
acq_phase acq_run acq_subrun acq_hb_age_s acq_standby acq_min_rate_hz
supervisor postrun dataflow scratch_mounted ssd_free_gb data_free_gb
alarm alarm_reason mailq_n mailq_oldest_min mail_failed_recent mail_auth_fail postrun_lag
dq_active dq_state_age_min fw_active fw_consec_alarm fw_checked_min
wd_<이름>=<나이 분>/<허용 분>/<판정>   (판정 ok · stale · new · held · nocron · badline, 나이를 모르면 -)
wd_stale=<이름,…>   wd_held=<이름,…>
```

### 7.3 허용 나이 (chainwatch 내장 표와 같다, `config/watchdog.list` 로 바꿀 수 있다)

| 이름 | 허용 (분) | 판정을 미루는 조건 |
|---|---|---|
| mailq-send | 20 | - |
| netsync | 20 | - |
| faultwatch | 40 | - |
| dqwatch | 40 | - |
| minerwatch | 40 | - |
| sheetlog-auto | 150 | 망 · /scratch · 드릴 |
| backup-sheetlog | 150 | 망 · /scratch |
| reactor-power-log | 150 | 망 |
| mpvwatch | 150 (로그 mtime) | - |
| websummary | 480 | 망 · /scratch |
| chainwatch 자신 | 15 | netsync 가 판정한다 (바깥에서는 이 파일의 mtime 으로) |

### 7.4 상태 파일의 갱신 주기 (바깥에서 직접 볼 때)

| 파일 | 쓰는 것 · 주기 | 비고 |
|---|---|---|
| `/Data_ssd/LOG/watchdog/summary.txt` | chainwatch, 5 분 | 이 절의 정본. 644 |
| `/Data_ssd/LOG/chainwatch.state` | chainwatch, 5 분 | key=value, 0600 |
| `/Data_ssd/LOG/netsync.state` | netsync, 5 분 | net= since= fails= checked= … 0600 |
| `/Data_ssd/LOG/faultwatch/state` | faultwatch, 10 분 | active= consec_alarm= checked= … |
| `/Data_ssd/LOG/mpvwatch/mpvwatch.state` | mpvwatch, 매시 22 분 | JSON |
| `/Data_ssd/LOG/dqwatch/state.json` | dqwatch, 5 분 (+ 09:07 요약) | JSON, `keys.*.active` |

## 8. 현장 작업 기록 — `scripts/fieldlog.sh` (2026-12-27)

사람이 현장에서 한 일(HV · 케이블 · 전원 · 재초기화 · 문턱)과 감시가 스스로 한 개입을 **런 번호와 함께 한 줄씩**
남기는 append-only 기록이다. 몇 달 뒤 자료에 이상이 보였을 때 "그때 누가 무엇을 만졌나" 를 여기서 찾는다
(PMT A 일그러짐 195 일 · PMT 33 재발은 그 기록이 없어 시각을 자료로 거꾸로 찾아야 했다, §11.262).

```
파일   /Data_ssd/LOG/fieldlog/fieldlog.tsv   (FIELDLOG_FILE · notify.params 의 fieldlog_file 로 바꾼다)
줄     epoch  YYYY-MM-DD HH:MM:SS  src(manual|auto)  kind  who  run  what      (탭 7 열, # 은 머리줄)
kind   field hv cable power usbreset notice threshold config hold_set hold_clear reboot sup_stop sup_start recover other
```

```bash
scripts/fieldlog.sh add --kind cable --what "PMT 33 신호 케이블 재체결"          # 손으로 (run 은 heartbeat 에서)
scripts/fieldlog.sh add --kind hv --what "판 7 HV OFF" --when '2026-12-13 07:18'   # 지난 일
scripts/fieldlog.sh list --since 2026-12-01 --kind cable                             # 읽기
scripts/fieldlog.sh --status                                                          # 읽기 전용
```

**저절로 남는 줄 (src=auto)** — 실제로 한 동작만 (`--dry-run` · `--diagnose` · `--status` 는 안 남긴다) :

| 누가 | 언제 | kind |
|---|---|---|
| chainwatch | 멈춤 파일이 생김 / 사라짐 (who = 파일 소유자, what = 파일 첫 줄 — 사유를 첫 줄에 적어 둘 것) | hold_set / hold_clear |
| chainwatch | 재부팅을 처음 본 회차 | reboot |
| chainwatch | 감시자가 사람 손으로 섰다고(또는 --max-cycles · --dry-run 으로 스스로 끝났다고 — what 에 그렇게 적는다) 처음 판정 / 다시 보임 | sup_stop / sup_start |
| usb-recover | usbreset · PDU 전원 재투입 · NOTICE 재설정 · 최종 성공/실패 | usbreset · power · notice · recover |
| pdu-power | 손으로 부른 on / off / cycle (도중 실패도) | power |
| NOTICE_CODE_RUN.sh | 손으로 부른 보드 재설정 (끝에서, 종료코드 그대로) | notice |

usb-recover 가 pdu-power · NOTICE 를 부를 때는 `PDU_POWER_NO_FIELDLOG=1` · `NOTICE_NO_FIELDLOG=1` 을 넘겨 한 줄만 남긴다.
기록은 어떤 실패에도 부르는 쪽을 실패시키지 않고(5 초 상한, `--quiet` 는 늘 0), 운영 표식이 다른 저장소를 가리키는 사본은
기록 파일을 따로 주지 않으면 운영 기록에 쓰지 않는다. **지난 줄은 고치지 않는다** — 틀렸으면 정정 줄을 하나 더 쓴다.

**★ 손 작업의 정본은 hold 첫 줄의 사유 + `fieldlog.sh add` 다.** chainwatch 의 자동 줄은 그물일 뿐이다 — 5 분 회차로 보므로 한 회차 사이에 감시자를 세웠다 다시 띄우거나(문턱 변경의 보통 꼴) hold 를 5 분 안에 만들고 지우면 sup_stop/sup_start · hold_set/hold_clear 가 둘 다 안 남고, 게이트가 꺼진 동안 세운 감시자는 sup_stop 이 아니라 '멎음' 으로만 잡힌다. 기록 파일을 못 쓰면 그 회차의 자동 줄은 다시 시도하지 않는다. 손으로 만졌으면 직접 한 줄을 남길 것 (dqwatch 런 QA 가 그 줄로 '개입 뒤 첫 런' 을 안다, docs/DQWATCH.md).

**★ 사유 · what 에 개인정보(이름 · 연락처 · 주소)를 적지 말 것.** hold 첫 줄과 daq-alarm 사유는 `summary.txt`(644, 바깥에서 읽는 파일)의 `hold_reason` · `alarm_reason` 에 200 자까지 그대로 실리고, fieldlog 의 what 은 1 차 진단 증거로 바깥(Claude)에 나간다. 누가 했는지는 who 칸(계정 이름)으로 충분하다.

## 9. 1 차 진단 메일 (scripts/triage.sh, 2026-12-27)

사용자 결정 2026-12-27 "7. 1차 진단으로 붙여줘". 알림 메일은 사건 이름과 상태 표까지만 싣는다. 그 뒤에 **'1 차 진단'
메일이 따라와** 새벽에 메일만 보고도 "무엇이 가장 유력하고 무엇부터 볼지" 를 알게 한다.
**진단만 한다 — 어떤 복구 · 하드웨어 동작도 하지 않는다.** 본 알림은 한 순간도 늦어지지 않는다.

```
daq-notify.sh <사건>  ->  알람 · 메일(또는 큐)  ->  (triage_enable = 1 이고 사건이 triage_events 에 있으면)
                          setsid scripts/triage.sh 를 뒤에서 띄우고 곧바로 돌아온다 (부른 쪽의 잠금 fd 를 넘기지 않는다)
triage.sh  0 운영 표식          운영 사본이 아니면(ops-guard) 첫머리에서 끝 -- 잠금 · state.tsv · Claude · 메일 전부 없음
                                  (daq-notify 도 그 사본에서는 띄우지 않는다). 시험용 우회는 DAQ_ALLOW_NONOPS=1 하나뿐
           1 증거 evidence.txt   읽기 전용 명령만 · 절마다 크기 상한 · 전체 120 kB · 명령마다 timeout ·
                                  ★ 수집 전체 triage_evidence_timeout(90 s) -- 넘으면 모은 것까지 + '증거 수집 시간 초과'
                                  메일 주소 -> <주소>, 비밀(password · token · secret ...) 줄은 버림. 바깥(Claude)으로 나가므로
                                  홈 경로의 계정 -> ~, 호스트 이름 -> <host>, 사설 주소(10.x · 192.168.x · 172.16~31.x · fe80::) -> <addr>,
                                  ps 의 계정 열은 self · root · other 로만. 런 번호 · 오류 문자열 · 수치는 그대로
                                  notify.params · pdu.params · HV 계정 파일은 읽지 않는다. HV 크레이트에 접속하지 않는다
           2 규칙 rules.txt      tools/triage/rules.tsv (사건 글롭 · 증거 정규식 · 문장). 처방은 플레이북 · CLAUDE.md 10 에 있는 것만
           3 서술 claude.txt     Claude Code CLI : -p --safe-mode --tools "" --strict-mcp-config --disable-slash-commands
                                  --no-session-persistence --output-format json --max-budget-usd 0.50 --model sonnet --effort low,
                                  cwd = 산출 폴더(저장소 밖)
                                  프롬프트 = tools/triage/prompt.md(역할 · 형식) + playbook.md(처방 발췌) + 규칙 + 증거
           4 메일 mail.txt       책임자에게만. 제목 "1 차 진단 : <사건> run <R> — <한 줄 결론>" -- 결론은 60 자 · 제목 110 자에서
                                  문자 단위로 자르고 제어 문자(CR 포함)를 지운다 (로캘 무관). SMTP 실패면 로컬 큐
```

**왜 이 옵션인가 (2026-12-27 실측, CLI 2.1.339, 구독 로그인)**

| 옵션 | 실측 |
|---|---|
| `--safe-mode` 없이 (저장소 밖 cwd 라도) | 입력 341,355 토큰 · 5.46 달러 · 4.6 s (사용자 설정의 CLAUDE.md · 메모리 · 스킬 · 플러그인이 실린다) |
| `--safe-mode --tools ""` | 입력 616 토큰 · 0.01 달러 · 0.8 s (같은 한 줄 질문) |
| `--bare` | `Not logged in · Please run /login` (API 키 전용이라 이 PC 의 구독 로그인으로는 안 된다) |
| `env -i HOME=… PATH=/usr/bin:/bin` | 인증되어 돈다 (cron 과 같은 환경) |
| 모델 기본(fable-5-2), 실물 증거 44 kB | 생각 토큰 16,912 · 출력 19,240 · 179 s · 1.27 달러 -> `--max-budget-usd 1` 에 걸려 결과가 버려짐 |
| `--model sonnet --effort low`, 같은 증거 | 입력 약 3.1 만 토큰(캐시 생성) · 출력 1,875 · 14.5 s · 0.14 달러 |

**막는 것** : 같은 (사건, 런 또는 dqwatch 열쇠) 6 시간 안 재실행 없음(`triage_dedupe_h`, 운영은 23) · 하루 12 회 · 한 번에 하나(flock -n, 바쁘면 건너뜀) ·
자율 복구 드릴 중(drill.active)이면 건너뜀 · Claude 가 실패(비제로 · 시간 초과 · 빈 출력 · CLI 없음 · 인증 만료 · 예산 초과)하면
규칙 요약만으로 메일. 그래도 메일 본문 첫 줄은 언제나 "자동 작성입니다. 사람 확인 전에는 참고로만".

**켜기 (운영 반영은 사용자 승인 뒤)** : `config/notify.params` 에 `triage_enable = 1` (나머지는 기본값, 예시는 `notify.params.example` 끝).
★ 운영 반영 : 2026-12-28 13:24 사용자 승인으로 켰다 — `triage_enable = 1` · `triage_dedupe_h = 23`. 23 인 까닭 : 기본 6 시간이면 며칠씩 이어지는 알림(PMT 33)의 6 시간 재알림마다 진단이 한 통씩 따라가 하루 4 통이 된다. 끄려면 `triage_enable` 줄을 지운다.
먼저 손으로 한 번 :

```bash
scripts/triage.sh --event dq_alarm --run <R> --dry-run          # 증거 · 규칙만 (Claude · 메일 0 회. 운영 자리에 폴더 · 잠금 · 상태를 안 만들고, 임시 증거는 끝에 지움)
scripts/triage.sh --event dq_alarm --run <R> --no-mail          # Claude 까지, 메일은 안 보냄
scripts/daq-notify.sh dq_alarm --run <R> --msg 시험 --dry-run    # '[DRY] 1 차 진단 : …' 줄이 보이면 연결된 것
scripts/triage.sh --status                                       # 잠금을 쥔 프로세스와 쥔 시간도 보인다
some-command | scripts/triage.sh --scrub                         # 증거와 같은 거르기만 (점검용)
```

**예산 기본 0.50 달러의 근거** : `--max-budget-usd` 는 사후 상한이다 -- 넘는 순간 CLI 가 결과를 버리고, 이미 쓴 돈은 그대로다
(표본 1a : 예산 1.00 에 실제 1.27 달러). 그래서 '이 값까지만 쓴다' 가 아니라 '이 값을 넘으면 결과를 버린다' 로 읽는다.
sonnet + low 의 실측이 0.13~0.14 달러라 0.50 은 3.5 배 여유이고, 모델 기본(생각 토큰이 많은 판)으로 잘못 바뀌었을 때
1 달러를 넘기 전에 끊는다. 하루 비용 상한 산술은 '12 회 × 실제 비용(예산 초과면 그 초과분까지)' 으로 볼 것.

**알려진 한계 (2026-12-27 검토)**
- 진단이 도는 동안 온 두 번째 사건(예 : restart 직후 recovery_failed)은 잠금(flock -n)에 막혀 진단 없이 지나간다(triage.log 에 '건너뜀' 한 줄).
  본 알림은 그대로 나간다.
- `triage_mail_to` 를 expert 나 both 로 바꾸면 전문가 목록으로도 간다. 기본은 routine(책임자만)이고 운영 값도 그렇게 둔다.
- 예산은 사후 상한이다 (위).
- 증거 수집이 시간 초과로 끊기면 그 뒤 절은 없다 -- 메일 본문의 증거 폴더에서 '증거 수집 시간 초과' 줄을 볼 것.

시험 `tests/triage.test.sh` (가짜 Claude · 가짜 메일기 · 가짜 알람, 운영 로그 · 큐 · 산출 폴더 무접촉).
