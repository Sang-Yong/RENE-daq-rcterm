# dqwatch — 자료 품질 감시 운용

설계와 근거 : `docs/superpowers/specs/2026-12-27-dqwatch-design.md`. 이 문서는 돌리는 법만 적는다.

## 1. 무엇을 하나

2026-06-14 부터 PMT A(FADC ch0) 파형이 일그러졌는데 192 일 뒤 분석에서야 알았다. dqwatch 는 **채널마다 원시 신호(파형 모양 · 기준선 · 전하 · 시각 · 비트)가 사람이 승인한 기준과 같은가**를 PRD 가 닫히는 대로 판정해, 다르면 바로 알린다.

```
PRD (postrun) ── tools/dqwatch/DqExtract.C ──> /Data_ssd/LOG/dqwatch/fp/<런>.tsv  (묶음마다 채널별 지표)
                                           └─> wf/<런>/g<묶음>.root             (평균 규격화 파형)
               tools/dqwatch/dqjudge.py ───> 지표별 OK/WARN/ALARM -> 상태 기계 -> 사건
                                           ├─> scripts/daq-notify.sh  dq_alarm · dq_resolved · dq_intermittent · dq_digest · dqwatch_stuck
                                           ├─> dq_flags.tsv   (경고 · 알람 창 : 런 · 서브런 · 채널 · 지표, 분석이 가를 때 쓴다)
                                           ├─> runqa.tsv      (새 런의 첫 3 묶음 판정 한 줄)
                                           └─> evidence/<시각>_<사건>_run<런>/  (본문 · 그 묶음 지문 · 기준 · 평균 파형 현재/기준)
scripts/dqwatch.sh   cron */5 진입점 + 09:07 요약.  회차를 정상으로 마치면 /Data_ssd/LOG/watchdog/dqwatch.ok (감시의 감시,
                     scripts/watchdog-lib.sh 가 있으면 wd_stamp dqwatch). 판정기가 실패한 회차는 남기지 않는다
```

읽기 전용이다. PRD · DB · 설정 사본은 읽기만 하고, ROOT 는 nice 15 · ionice · `ulimit -v`(6 GB) 안에서 돈다. 종료코드는 언제나 0.

**닫힌 서브런 (읽는 때)** : PRD 파일이 있고 `dqwatch_prd_age_s`(180 초) 넘게 안 바뀌었을 때만 읽는다 — 다음 PRD 가 있어도 마찬가지다
(postrun 은 production 을 `--jobs 3` 으로 최종 이름에 바로 쓰므로 i+1 이 i 보다 먼저 생길 수 있다). 한 번 읽은 서브런은 다시 읽지 않는다 —
동굴 저계수율에서 postrun 이 [미룸] 뒤 PRD 를 늦게 다시 만들면 그 새 판은 보지 않는다(드물다, 처음 판이 '못 읽음' 이면 g_unread 에 남는다).
추출기는 묶음마다 끝 표식(E 줄)을 찍고, 표식이 없는 묶음(출력이 도중에 잘림)은 버리고 다음 회차에 다시 읽는다.
**확인 런**(run ≥ 900000, usb-recover · 손 확인 런)은 런 전환으로 보지 않는다.

## 2. 지표 (허용폭 표 `tools/dqwatch/metrics.tsv`)

| 부분 | 지표 | 뜻 |
|---|---|---|
| FADC 채널 | `f_base` `f_base_w` `f_brms` | 처음 20 표본 평균의 중앙값 · 10~90 % 폭 · 처음 100 표본 RMS (앞 사건과 12 µs 넘게 떨어진 사건) |
| | `f_es` `f_tail` `f_pkd` `f_w50` | pulse(진폭 300~2500) 사건의 끝−처음 기준선 · 꼬리 몫 · 앞 가장자리→봉우리 · 절반 높이 폭 |
| | `f_shape` | 평균 규격화 파형과 기준 파형(`ref/wf.root`)의 최대 차 |
| | `f_sat` `f_lowbase` `f_pulse_hz` `f_amp_q50` | 포화 몫 · 기준선 낮은 사건 몫 · pulse 율 · 진폭 중앙값 |
| 전체 | `f_echo` `f_bal` | 메아리(앞 사건 뒤 1.5~3 µs) 몫 · 타겟 전하 몫 A/(A+B) |
| SADC 채널 | `s_off_med` `s_off50` | 비트 꺼진 사건의 S_ADC 중앙값 · S_ADC>50 몫 (접촉 잡음 · 빛샘) |
| | `s_tag_med` `s_ineff` | 짝 비트 + 나머지 ≥ MTHRSM 표본의 S_ADC 중앙값(MIP) · 자기 비트 꺼짐 몫 |
| | `s_tofs` | n≥7 사건에서 자기 피크 시각 − 켜진 채널 중앙값 |
| | `s_pair` `s_swap` `s_bit_hz` | 자기 켜질 때 짝도 켜진 몫 · 가장 자주 같이 켜지는 채널이 짝이 아님 · 비트 율 |
| 전체 | `g_rate` `g_nlow` `g_gap` `g_evt1..3` `g_empty` `g_fmt` | 사건 율 · n<MTHRSM 몫(SADC 트리거 사건 중) · 최대 사건 간격 · EventType 몫 · 사건 0 인 PRD 파일 몫 · 형식 변화/TrgNum 역행 |

현장 값은 `config/notify.params` 의 `dqwatch_<지표>_<열>` 로 덮는다 (예 `dqwatch_s_tag_med_warn = 0.15`).

### 적응 집계 (표본이 모자라면 묶음을 잇는다)

묶음은 계수율로 정한다 (런 평균 ≥ 200 Hz 면 서브런 1 개, 아니면 10 개). 그러나 **판정 창은 지표마다 따로** 다 — 지표의 표본 수(`minn`)가 찰 때까지 다음 묶음을 이어 붙여 하나의 창으로 판정한다. 율이 높으면 묶음 1 개가 한 창, 동굴처럼 낮으면 여러 묶음이 한 창이다. 상한 `dqwatch_window_h`(6 시간) 안에 못 채우면 그 창은 **NA(판정 못 함)** 이고, `--status` 와 일일 요약에 "판정 못 함 : <부분> <지표> (<채널>) N 시간째" 로 보인다. 판정 범위(coverage) = 최근 9 시간 안에 판정된 열쇠의 몫. **침묵은 '보고 정상' 이어야 하고 '못 봄' 이면 그렇게 적힌다.**

창을 이을 때 몫(fraction)은 표본 가중 평균(정확), 율은 합/시간 합(정확), 중앙값은 표본 가중 평균(근사 — 분포가 안정하면 맞다).

## 3. 기준 (reference)

- `ref/persistent.tsv` — 설정과 무관한 지표. 런 · 설정이 바뀌어도 이어진다. SADC 는 PMT ID 로 열쇠를 잡는다(설정의 PID 순서) — 케이블 순서가 바뀌면 PMT 를 따라간다.
- `ref/cfg-<cfgid>.tsv` — 설정에 매달리는 지표 (율 · 비트율 · EventType · 진폭 · g_nlow). cfgid = 설정 사본(주석 뺀)의 해시 앞 8 자. 새 cfgid 는 첫 30 묶음의 중앙값으로 **잠정** 기준을 스스로 만든다. 잠정 기준으로도 **알람 · 메일은 나간다** — 본문 줄 끝에
  `(잠정 기준 — 이 설정의 첫 30 묶음, 사람 승인 전)` 이 붙고, `--status` · 일일 요약에 "잠정 기준 N 개 : `--bless --part cfg …` 로 승인" 이 보인다.
  잠정 값은 한 번 정해지면 사람이 승인할 때까지 안 바뀐다. (문턱 하나만 바꿔도 cfgid 가 새로 생긴다 — 그 첫 30 묶음은 기준이 없어 판정 못 함이다.)
- `ref/wf.root` — FADC 기준 평균 파형.
- **기준은 사람이 승인할 때만 바뀐다.** 승인은 `ref/bless.log` 에 누가 · 언제 · 무엇을 · 옛 값 · 사유가 남는다 (append-only).

```bash
scripts/dqwatch.sh --bless --run 4501 --from 0 --to 719 --part sadc --reason "동굴 실험실 케이블 수리 뒤 정상 구간"
#   part : fadc (FADC 지표 + 기준 파형) · sadc · glob (전체, 설정 무관) · cfg (설정 의존, 그 런의 cfgid) · all (fadc+sadc+glob)
#   그 구간 묶음의 지표 중앙값이 기준이 된다. 그 구간의 지문(fp)이 있어야 한다 -- 없으면 먼저 :
scripts/dqwatch.sh --seed --run 4500 --from 0 --to 719      # 지난 런의 지문만 뽑는다 (판정 · 사건 · 상태 무변경, 지금 판정 중인 런은 거부)
```

**처음 켤 때** 기준이 없으면 런을 넘는 지표는 판정하지 않고 `--status` 에 ★ 로 보인다. 가동 하루 안에 정상 구간을 골라 `--part sadc` · `--part glob` · `--part cfg` (메인 검출기를 다시 켜면 `--part fadc`) 를 승인할 것.

## 4. 운용 명령

```bash
scripts/dqwatch.sh --status                    # 읽기 전용. 런 · 기준 상태 · coverage · 알림 중 · 판정 못 함 · 런 QA
scripts/dqwatch.sh --dry-run                   # 회차를 계산만 (임시 사본, 알림은 [DRY] 줄)
scripts/dqwatch.sh --no-notify                 # 회차는 그대로, 알림만 로그로
scripts/dqwatch.sh --ack S:P33:s_off50 --until 2027-01-10 --reason "PMT 33 케이블 재체결 대기"   # 메일만 멈춘다
scripts/dqwatch.sh --unack S:P33:s_off50
scripts/dqwatch.sh --digest                    # 일일 요약 (cron 09:07, 잠금을 최대 10 분 기다린다)
scripts/dqwatch.sh --seed --run R [--from S --to E] [--group N]   # bless 전에 지난 런 지문만 뽑기
scripts/dqwatch.sh --replay --run 4478 --out /tmp/dq-4478 [--from S --to E] [--group N]   # 되돌려 보기 (운영 상태 · 알림 무접촉)
scripts/dqwatch.sh --install-cron              # 운영 디렉터리에서만 (작업 클론은 거부)
```

열쇠 = `부분:id:지표` — `F:c0:f_tail` (FADC ch0) · `S:P33:s_off50` (SADC, PMT 33) · `G:-:g_rate`.

파일 (`/Data_ssd/LOG/dqwatch/`, 다른 곳은 `DQWATCH_WORK` 또는 `dqwatch_dir`) : `fp/` · `wf/` · `ref/` · `runinfo/` · `state` · `state.json` · `dq_flags.tsv` · `judged.tsv`(OK 아닌 창) · `counts.tsv`(묶음마다 수준 수) · `firstjudge.tsv`(런에서 지표가 처음 판정된 시각) · `episodes.tsv` · `runqa.tsv` · `acks.tsv` · `evidence/` · `build/`(ACLiC) · `dqwatch.log`.

### 판정 규칙 몇 가지

- **연속** : 알람 창이 연속 3 개(경고폭 2.5 배를 넘으면 2 개, 새 런의 첫 3 묶음은 2 개)여야 `dq_alarm`. 그 사이의 **판정 못 함(NA · 기준 없음) 창은
  연속을 끊지 않는다.** 다만 알람 창 사이 공백이 `dqwatch_window_h`(6 시간)를 넘으면 끊는다 — 몇 시간 떨어진 알람 창을 이어 붙이지 않는다.
- **재알림 묶음** : 알림 중인(접지 않은) 열쇠 하나라도 6 시간이 되면 알림 중인 열쇠 전부를 한 통에 싣고 재알림 시각을 함께 맞춘다 (하루 최대 4 통).
- **못 읽은 PRD** : 없음 · 깨짐 · Event 트리 없음은 `g_unread`(묶음 안 몫, 경고 0.2 · 알람 0.5, 파일 5 개 이상)에 잡힌다. 한 회차의 묶음이 전부 못 읽은
  것이면 진전 없음으로 세어 6 회 연속이면 `dqwatch_stuck`.
- **같은 묶음 줄이 두 번** 들어가도 (묶음, 채널, 지표)마다 마지막 값 하나만 쓴다. fp 의 깨진 줄은 건너뛰고 `dqjudge.log` 에 남긴다.
- **상태 파일** : `state.json` 은 임시 파일 + 이름 바꾸기로 쓰고 직전 판을 `state.json.bak` 에 둔다. 둘 다 못 읽으면 `counts.tsv` 에 남은 묶음까지는
  조용히 다시 판정(상태만 되살림, 알림 · 표 없음)하고 그 뒤 묶음만 알린다.
- **알림이 실패하면**(알림 스크립트 rc≠0 · 없음) `events.pending` 에 남겨 다음 회차에 다시 보낸다.

## 5. 알림이 오면

| 사건 | 받는 이 (시운전 7 일) | 할 일 |
|---|---|---|
| `dq_alarm` | 책임자 | 본문 표 : 무엇이(채널 · PMT · 판) · 기준 → 지금 · 배수 · 언제부터. '볼 곳' 문장대로 현장. 하드웨어를 방금 만졌고 의도한 변화면 `--bless`. 알려진 문제면 `--ack` |
| `dq_resolved` | 책임자 | 없다 (기준으로 돌아와 OK 창이 연속 10 이고 마지막 비-OK 창에서 60 분 -- `dqwatch_resolve_min`) |
| `dq_intermittent` | 책임자 | 짧은 이상(알람 1~2 창)이 24 시간에 2 번. 굳기 전의 간헐 고장일 수 있다 — 커넥터 · 케이블 접촉부터 |
| `dq_digest` | 책임자 | 읽기. 첫 두 줄 = 수집 상태(heartbeat · 감시자, 멈춤 파일이 있으면 ★ 줄과 제목 '(수집 서 있음 · hold N 시간)'). 판정 못 함 줄이 길면 기준 승인 또는 허용폭 · minn 점검. **오지 않는 날은 감시가 멎은 것** |
| `dqwatch_stuck` | 책임자 | `--status` · `build/extract.log` · 잠금 보유 프로세스 |

시운전 뒤 `dq_alarm` · `dq_resolved` 를 전문가 목록에 넣으려면 `config/notify.params` 의 `mail_expert_events` 에 더한다 (사용자 결정).

**하드웨어를 만진 뒤(HV · 케이블 · 전원 · 문턱)는 첫 런의 런 QA 줄(`--status` 끝)을 본 뒤에 자리를 뜬다.** 바뀐 것이 의도한 변화면 `--bless` 로 사유를 남긴다.

## 6. 한계 (1 단계)

- 중앙값 지표를 이은 창은 가중 평균 근사다.
- 옛 런이 끝나고 새 런으로 넘어갈 때 아직 안 닫힌 꼬리 묶음(postrun 이 늦게 쓰는 것)은 판정하지 않고 넘어갈 수 있다.
- `fp/` · `wf/` · `judged.tsv` · `counts.tsv` 는 회전하지 않는다 (백로그). 실측 : 동굴 약 2 MB/일 (R6 8 일 fp 11 MB · wf 4.4 MB),
  메인 검출기 1 kHz(묶음 = 서브런 1 개) 약 25 MB/일 (재현 4231 21 묶음 fp 784 KB · wf 656 KB 에서 산술, 약 9 GB/년).
- **메인 검출기(MTHRSM 2)에서는 `s_tag_med` · `s_ineff` 가 판정되지 않는다.** 짝 태그 표본 조건(판 3 장 이상 관통)이 서브런당 0.5 ~ 7 개뿐이라
  `minn` 500 이 6 시간 안에 안 찬다 (run 4231 실측, NA 로 `--status` 에 보인다). 동굴(MTHRSM 4)은 묶음당 약 240 개라 판정된다. 메인 검출기를 다시
  켜면 표본 조건을 설정별로 정할 것.
- 감시의 감시(chainwatch 쪽)는 별도 작업이다. dqwatch 는 `dqwatch.ok` 만 남긴다.
