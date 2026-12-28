# CLAUDE.md — RENE 실험 DAQ 프로그램 (RENE_DAQ_term) 작업 지침

이 파일은 Claude Code가 매 세션 자동으로 읽는다.
선행 세션(웹 챗)에서 확정된 사실과 잔여 작업이 전부 여기 있다.
**추측하지 말고 이 문서의 검증 상태를 신뢰하되, "미검증"으로 표시된 것은 반드시 실측하라.**

---

## 0.0 다른 PC 에서 이어받기 ★ 새 작업 PC 라면 여기부터

**이 저장소가 프로젝트의 정본이다.** 작업 PC 가 바뀌어도 아래만 하면 그대로 이어진다.
Claude Code 의 로컬 메모리는 PC 를 따라가지 않으므로 의존하지 말 것.

> **★ 지금 어디까지 했고 다음에 무엇을 하는지는 §11.142 '여기서 이어받는다' 에 있다.**
> 돌고 있는 것, 상태 보는 명령, 바로 다음에 할 일, 열려 있는 것 전부가 그 한 절에
> 모여 있다. 세션이 끊겨 이어받는 것이라면 **§0.0 다음에 바로 그리로 갈 것.**

```bash
git clone https://github.com/Sang-Yong/RENE-daq-rcterm.git
cd RENE-daq-rcterm

# 1) 이 문서를 처음부터 끝까지 읽는다. 특히 §4 검증 상태와 §6 잔여 작업 큐
# 2) 운용 환경(터미널·편집기·화면 배치)을 복원한다
config/dotfiles/install.sh --all

# 3) 사이트 전용 값 두 가지는 저장소에 없다. 새 PC 에 맞게 직접 넣는다
#      build.sh          thisroot.sh / cupdaq_env.sh 의 source 경로
#      src/OnlConsts.hh  RCTERM_DEF_RAWDATA_DIR / RCTERM_DEF_DBFILE
#      config/*.params   (.gitignore 대상. *.params.example 에서 복사해 수정)
#                        rcterm / rcsupervisor / dataflow / notify 네 개다
#      config/notify.params  ★ 알람·메일 자격증명. 비우면 소리만 나고
#                        메일이 안 간다. Gmail 은 '앱 비밀번호'여야 한다 (§11.55)
#      config/rundesc.txt  런 설명(HV 등). 없으면 daq-tmux.sh 가 --desc 를 안 넘겨
#                        rundesc 가 이전 런들과 달라진다 (§11.20)
#      ~/.ssh/config     백업 서버 별칭 'khu' + 키 교환 (docs/DATAFLOW.md §4)
#                        저장소 서버 별칭 'store' = 10.0.0.10:7777 (§11.118)
#      분석 헤더 폴더   /home/frontend/DAQ/ana-frozen/essential-8b15280{,-ops}/essential
#                        ★ 저장소 밖. 없으면 모니터링 2·3단계가 빌드 실패 ('분석 트리 의존' 참조)

# 4) 빌드
./build.sh

# 5) 화면 구성 (하드웨어는 건드리지 않는다)
scripts/daq-tmux.sh

# 6) 데이터 이동 체인이 도는지 확인. 이것이 멈추면 /Data_ssd 가 차고 DAQ 가 멈춘다
scripts/dataflow.sh --params config/dataflow.params --once --dry-run

# 7) 모니터링이 무엇을 고를지 확인 (아무것도 바꾸지 않는다)
tools/monitor/run-summary.sh --dry-run
tools/monitor/ibd-summary.sh --dry-run
```

**★ 새 서버에서 가장 먼저 깨지는 것 — 분석 트리 의존 (2026-12-25 개정, §11.251).**
2026-08-18 부터 `tools/monitor/RenePrdSingles.h` 가 분석 쪽 헤더 **두 개를
컴파일 시점에 include** 한다. 물리를 복제하지 않으려고 그렇게 했고(§11.30),
대가로 **그 헤더가 없으면 아예 빌드가 안 된다.** 12-08 에 ojk 의 분석 트리가
이름을 바꿔(`essential/` -> `Essential/`, 상수도 바뀜) 한 번 깨진 뒤(§11.247),
**지금은 ojk 트리가 아니라 우리가 동결한 사본을 읽는다.**

```
/home/frontend/DAQ/ana-frozen/essential-8b15280/essential/        frozen = 9 월 판 동결본 (ojk 커밋 8b15280, 읽기 전용)
/home/frontend/DAQ/ana-frozen/essential-8b15280-ops/essential/    ops    = 10~12 월 운영 판 (동결본 + 두 줄, 기본값)

저장소에는 헤더 파일이 없다.  tools/monitor/ana-header.md5 (프로필별 md5)  +  tools/monitor/ana-header-mkops.sh (ops 를 동결본에서 만든다)
가드 tools/monitor/ana-header.sh 가 매 실행에서 md5 를 대조한다 (불일치면 실행 거부)

프로필 고르기       RENE_ANA_PROFILE=frozen <래퍼>          (기본 ops)
다른 판             RENE_ANA_DIR=<폴더> RENE_ANA_ALLOW_OTHER=1
파일 직접 지정      RENE_ANA_HELPERS=<helper_functions.cc> RENE_COND=<AnalysisCondition.h>   (이제 실제로 매크로까지 전달된다)
새 PC 에서          frozen 폴더를 복사하거나 ojk 저장소 git 이력(커밋 8b15280)의 essential/ 을 꺼내 놓은 뒤
                    tools/monitor/ana-header-mkops.sh  (ops 폴더 생성). 그다음 --dry-run 으로 가드 출력 확인
```
★ ops 는 동결본에서 `AnalysisCondition.h` 두 줄(`S1_E_MAX_MEV` 12->10, n-Gd `DT_MIN_US` 1->2)만 다르다 -- 운영 표(10~12 월)의 컷을 재현으로 확정한 재구성이다(§11.251 ⑤). 경로만 바꾸지 말고 헤더 내용(상수)부터 대조할 것.

**rcterm · rcsupervisor · postrun · dataflow 는 이 의존이 없다.** 수집과 이동은
분석 트리가 없어도 그대로 돈다. 못 도는 것은 모니터링 2·3단계뿐이므로, 새 서버에
분석 트리가 없으면 그 둘은 미루고 수집부터 세우면 된다.

**읽는 순서**

| 문서 | 무엇이 있나 |
|---|---|
| `CLAUDE.md` (이 문서) | 확정된 사실, 설계 근거, 검증 상태, 잔여 작업, 세션 기록 |
| `docs/HISTORY-2026-08.md` | **옛 세션 기록 (2026-08-13 ~ 08-25).** §11.100 이하 참조는 여기서 찾는다 |
| `docs/PROGRESS.md` | **지금까지 진행한 사항 요약** — 경과 · 산출물 · 현재 상태 · 남은 것. 상세는 이 문서 §11 |
| `docs/MANUAL.md` | rcterm / rcsupervisor 운용 상세 |
| `docs/POSTRUN.md` | 병합·production 파이프라인의 구조와 성능 근거 |
| `docs/DATAFLOW.md` | 수집 -> 백업 -> 장기보관 데이터 이동의 구조와 실측 근거 |
| `docs/ALARM.md` | 알람·메일·자동 USB 복구. 설정법과 알람이 울렸을 때 할 일 |
| `.claude/skills/recovering-aborted-daq-runs/SKILL.md` | **런이 비정상 종료했을 때 무엇부터 하나.** Claude Code 가 증상을 보면 스스로 읽는다 |
| `docs/BACKUP-MANUAL.md` | **외장하드 백업 운용 매뉴얼 (다음 사람용)** — 하드 넣기 · 띄우기 · 메일 읽기 · 빼고 라벨 붙이기 · 문제 표. 절차만 |
| `.claude/skills/RENE_daq_data_backup_management_skill/SKILL.md` | **외장하드 백업 관리 방법론** — RAW/PRD 나눠 담기 · 라벨 · 시트 재작성 · 배포 · 밟은 함정. 백업·하드·시트 작업이면 스스로 읽는다 (§11.189) |
| `docs/RUN-CLASSIFICATION.md` | **전체 런(1~4497)을 실험·단계·목적으로 나눈 표** — 메인 검출기(영광) / 플라스틱 재배치(영광 · 동굴) / 전남대 황칠연구소, 굿런 판단의 입구. 전체 TSV 는 `docs/run-classification.tsv` (§11.250) |
| `docs/RUNSUMMARY.md` | **런 서머리 모니터링의 구조 지도** — 파일 목록(신설/수정) · 원칙 · 산출물 · 검증 · 밖에서 이어서 보는 법. 모니터링을 이어받으면 여기부터 |
| `tools/monitor/README.md` | 모니터링 5단계(2026-09-08~) — PRD/DST 에서 livetime·이벤트 수 -> DST(2차 프로덕션) -> IBD·Li/He·fast-n(예비) -> 효율 보정 rate 추이 -> 웹 표+발행 |
| `config/dotfiles/README.md` | 터미널·편집기 설정이 왜 그렇게 되어 있는가. `claude-transcript` 도 여기 |
| `docs/*.pptx` | 발표 자료 — 종합(한/영) · 운용자용(한). **저장소에 없다** — `.gitignore` 대상이라 `tools/slides/make_*.py` 로 만들어 쓴다 |
| `tools/slides/README.md` | 발표자료를 코드로 만드는 이유와 방법. `audit.py` 로 배치를 점검한다 |

### ★ 무엇이 스스로 돌고, 무엇이 Claude 세션이 있어야 하는가 (2026-09-12 확정)

사용자 지시 : "터미널이 다 꺼지고 연결이 끊겨도 자동으로 돌아가게." 실측으로 가른 표다.
**"여유런 3개마다 기록 페이지 자동 갱신" 같은 규칙은 없고 있을 수도 없다** — 기록 페이지(아티팩트)는
Claude 도구로만 쓰이므로 세션이 있어야 갱신된다. 런 단위 기록은 아래 cron 들이 시트로 자동 등재한다.

| 층 | 무엇 | 터미널 꺼짐 | PC 재부팅 |
|---|---|---|---|
| **cron** (crontab -l) | chainwatch 5분 · mailq-send 5분 · sheetlog-auto :07 · websummary :27 · backup-sheetlog :37 · faultwatch */10 · dqwatch */5 + 09:07 요약 · extwatch 2-59/5 (PC 밖 감시, 12-28) | 산다 | 산다 |
| **tmux `daq`** | rcsupervisor(수집) · postrun · dataflow · rcmon | 산다 (detach) | ★ 죽는다 → `scripts/daq-tmux.sh --start` |
| 저장소 서버 | code9 백업 세션 (nohup) | 산다 | ★ 죽는다 → 재마운트 뒤 같은 명령 |
| Claude 세션 | 이상 상황 문장 메일 · 기록 페이지(아티팩트) 갱신 · CLAUDE.md 기록 | ★ 죽는다 | ★ 죽는다 |

세션이 없을 때 빠지는 것은 **사람이 읽는 문장 메일**뿐이다. 자동 메일(감시자 restart/fatal · chainwatch
chain_down/rate_low/rotate/resumed · 백업 스크립트의 가득참/이탈/소진 · backup-sheetlog 의 세션 시작/종료·등재)은
(12-28 부터 : `dq_runqa`(개입 뒤 첫 런 보고) · PC 밖 감시의 `extwatch_push_fail` · `extwatch_gs_stale` · `extwatch_gs_ok`, 구글이 직접 보내는 `[RENE DAQ·구글]` '소식이 없습니다' 메일, 알림 뒤 1 차 진단 메일(책임자, 힌트)도 같다, §11.264.)
(12-27 부터 : 자료 품질 감시 dqwatch 의 dq_alarm · dq_resolved · dq_intermittent · dq_digest · dqwatch_stuck, 감시의 감시 watchdog_stale · host_rebooted · host_rebooted_hold · daq_idle 도 같다. chainwatch 가 각 cron 감시의 성공 표식 나이를 본다, §11.262.)
전부 cron/스크립트가 보낸다. **자동 메일이 오면 그때 세션을 열어 CLAUDE.md 와 기록 페이지를 갱신한다.**
재부팅 뒤 복구 순서는 §0.0 의 5)~7) 과 §11.119.

**작업을 마칠 때마다 해야 하는 것** — 이것을 빠뜨리면 다음 PC 에서 맥락이 끊긴다.
사용자와 **프로젝트 종료를 합의할 때까지** 계속한다.

1. §11 세션 기록에 **무엇을 왜 했는지** 추가. 결과 수치는 실측값만.
2. §4 검증 상태(✅ / ⚠️)와 §6 잔여 작업 큐를 현재에 맞게 갱신.
3. 프로젝트 기록 페이지를 **같은 주소로** 갱신 (아래).
4. 커밋하고 **`git push origin main`**. 푸시하지 않으면 저장한 것이 아니다.

### 프로젝트 기록 페이지 (= 인수인계 문서)

사용자 계정에 발행된 요약 페이지가 있다. 어느 PC·서버에서든 브라우저로 열 수 있고,
**2026-08-18 부터 인수인계 문서 구실을 하도록 구성했다** — 현재 상태, 데이터 흐름,
모니터링 파이프라인, 서버가 바뀔 때 다시 확인할 경로 표, 먼저 읽을 문서 순서,
놓치기 쉬운 것 넷.

```
https://claude.ai/code/artifact/dbc5ca50-0165-42f6-9bbc-2008f9a8ca67
```

Claude Code 로 갱신할 때는 Artifact 도구에 **`url` 로 위 주소를 넘겨야** 같은 페이지가
갱신된다. 넘기지 않으면 별개의 새 페이지가 생긴다.

**정본은 이 저장소다.** 저 페이지는 읽기용 요약이며, 이어받기에 필요한 것은 전부
저장소 안에 있어야 한다.

---

## 0. 이 프로젝트가 무엇인가

`RENE-daq/DAQ_cup/DAQRC/rc.py`(PyQt5 GUI 런컨트롤)를 **CERN ROOT 기반 C++17
텍스트 런컨트롤**로 재작성한 것. 저장소: `github.com/Sang-Yong/RENE-daq-rcterm`

**핵심 전제 — rc.py는 하드웨어를 직접 제어하지 않는다.** 하드웨어 제어는 CUPDAQ
바이너리(`daq`, `merger`, `tcb`)가 한다. rc.py가 한 일은 세 가지뿐이다:
config의 `SERVER` 라인 파싱 → 노드별 `executedaq.sh` 실행 / TCB 소켓에 32바이트
명령 전송 / 각 DAQ 소켓 폴링. **하드웨어 드라이버는 한 줄도 다시 쓰지 않았다.**

산출물 2개:
- `rcterm` — 런 1회 (boot → config → start → monitor → end)
- `rcsupervisor` — N시간(기본 24h) 로테이션 + 10분 주기 진단/자동 복구

대상: Rocky Linux 9.8 / GCC 11.5.0 / CMake 3.31.8 / **단일 PC**
(`kISREMOTEDAQ=False` 확인 → ssh/scp 코드 완전 제거, 로컬 `cp` + `gSystem->Exec`)

## 1. 빌드

```bash
source /usr/local/bin/thisroot.sh
source /home/frontend/DAQ/DAQ_cup/cupdaq_env.sh
./build.sh                       # → install/bin/{rcterm,rcsupervisor}
```
ROOT 컴포넌트는 **Core, RIO, Tree만**. Gui/Gpad/Graf 불필요(headless ROOT 충분).
런타임에 `sqlite3` CLI 필요(없으면 `--no-db --run N`).

CMake 없이:
```bash
g++ -std=c++17 -O2 -Wall -Isrc -o rcterm src/rcterm.cc src/RunControl.cc \
    $(root-config --cflags --libs)
g++ -std=c++17 -O2 -Wall -Isrc -o rcsupervisor src/rcsupervisor.cc \
    $(root-config --cflags --libs)
```

## 2. 파일 구성과 의존 관계

```
src/OnlConsts.hh    2.3k   프로토콜 상수 (onlconsts.py 미러)
src/OnlSocket.hh    4.7k   32바이트 소켓 클라이언트 (header-only)
src/RunControl.hh   4.7k
src/RunQuality.hh         0 사건 런 판정 순수 함수 (FinalizeRunInDB 가 부른다, §11.230)
src/RunControl.cc  39.5k   config파싱 / 상태머신 / DB / 화면출력 / TTree
src/rcterm.cc       8.0k
src/rcsupervisor.cc 23.9k
src/usbreset      20.0k   ★ 소스가 아니라 실행 파일이다. 아래 설명 참조
src/NOTICE_CODE_RUN.sh    ★ rcterm 과 무관한 보드 점검 스크립트. 아래 설명 참조
config/{rcterm.params.example, rcsupervisor.params.example, SERVER-block.example}
scripts/{killdaq.sh, rcsupervisor.service.example}
scripts/daq-alarm.sh     현장 알람 (사운드카드 + PC 스피커). 사람이 끌 때까지
scripts/daq-notify.sh    사건 -> 알람 + 메일. 감시자가 --notify-cmd 로 부른다
scripts/usb-recover.sh   USB 진단 + usbreset + 확인 런. --diagnose 는 읽기 전용
scripts/pdu-power.sh     NETIO PDU(192.168.0.3) 로 보드 전원 채널 1 FADC · 2 TCB · 3 SADC 를 status/on/off/cycle (§11.224)
                         ★ 수집 중이면 거부(--force). 자격증명 config/pdu.params (gitignore). --dry-run 은 HTTP 0 회
scripts/netcheck.sh      바깥 링크가 실제로 얼마를 내는지 잰다. 읽기 전용
                         ★ 대역은 실제로 쓴다. --local-only 는 안 쓴다 (§11.121)
tools/sheetlog/sheet_ledger.py  시트 등재 로컬 우선 원장. 먼저 로컬에 적고 망이 되면 동기화 (§11.231)
                         ★ --status 읽기 전용. 첫 설치는 --pull --tab X 씨앗
scripts/sheetlog-auto.sh 구글시트 런 로그 자동 등재. cron 이 부른다 (§11.126)
                         ★ 완결된 런까지만 쓴다. --status 는 읽기 전용
scripts/chainwatch.sh    후처리 사슬·계수율 감시. cron 이 5분마다 부른다 (§11.138)
                         ★ 읽기 전용. --status 로 지금 무엇이 빠졌는지 본다
scripts/tailfinish.sh    비정상 종료 런의 꼬리 서브런 자동 마감 (badrun 격리 + postrun + runcheck --fix). chainwatch 가 부른다
scripts/faultwatch.sh    트리거 다중도 고장 재발 감시 (11.246). cron */10, SADC 원시 파일 읽기 전용, 추출기 tools/faultwatch/FwExtract.C
                         ★ ALARM 2 묶음 연속이면 trigger_fault (알람+메일). --status · --dry-run · 손 실행 --run R
                         ★ 잠금에 막힌 채 30 분이 지나면 faultwatch_stuck (잠금 fd 를 알람 루프가 물려받은 12-25 사고의 수정, §11.251)
scripts/minerwatch.sh    채굴기·위장 프로세스 감시 (cron */10, 읽기 전용). 징후를 강/약으로 가름 : 강 = `[보안]` 메일 6 h 마다(정리 뒤 되살아나면 `재발`), 약 = `[보안·참고]` 새 경로일 때만. [N] /dev/shm noexec · [L] ssh 로그인 감시
                         ★ --status · --dry-run · --seed-weak. 기억 파일 /Data_ssd/LOG/minerwatch.weak · minerwatch.logins. 설정 minerwatch_login_users (§11.249)
                         ★ `chain_tailfinish` 기본 0, 운영은 11-06~12-04 1 이었으나 12-04 13:5x 부터 0 (§11.245). --status · --dry-run (§11.229)
scripts/dqwatch.sh      자료 품질 감시 (12-27, §11.262). cron */5 + 09:07 요약. 새로 닫힌 서브런의 PRD 에서 채널별 원시 관측량 지표 31 개를 뽑아 승인된 기준과 견준다
                         ★ tools/dqwatch/{DqExtract.C,DqWfMean.C,dqjudge.py,metrics.tsv}. 기준은 --bless 로만 바뀐다(--seed 로 옛 런 지문을 심은 뒤). --ack 는 메일만 멈춘다(사용자 결정)
                         ★ --status · --dry-run 은 읽기 전용. --install-cron 은 운영 디렉터리에서만. 작업 폴더 /Data_ssd/LOG/dqwatch/. 운용 docs/DQWATCH.md
scripts/fieldlog.sh     현장 작업 기록 (12-28, §11.264). 손으로 `add --kind … --what …` · `list --last N` · `--status`, 자동 줄은 chainwatch · usb-recover · pdu-power · NOTICE_CODE_RUN. `/Data_ssd/LOG/fieldlog/fieldlog.tsv` append-only
                         ★ 하드웨어 · 설정 · 배포를 만진 뒤 한 줄(안 남기면 다음 런 QA 가 '개입 뒤 첫 런' 으로 보고하지 않는다)
scripts/triage.sh       알림 뒤 1 차 진단 (12-28, §11.264). 증거는 스크립트가 모으고 Claude 는 그것만 읽어 진단문을 책임자에게. `tools/triage/{playbook.md,prompt.md,rules.tsv}`, 운영 `triage_enable = 1`
                         ★ 진단문은 힌트다 -- 정상 동작을 이상으로 읽은 적 있음. `--status` · `--dry-run` · `--no-mail`
scripts/extwatch.sh     PC 밖 감시 (12-28, §11.264). cron `2-59/5`, 구글 시트 탭 `DAQ_heartbeat` 에 5 분마다 2 행을 쓰고 구글 Apps Script 가 10 분마다 본다. `tools/extwatch/{extwatch_push.py,heartbeat_watch.gs}`, 운용 `docs/EXTWATCH.md`
                         ★ `--status`(망에 안 닿음) · `--init` · `--install-cron`(운영에서만). 일부러 끌 때는 시트 N2 에 사유, 끌 때는 구글 `uninstall` 먼저
tests/fieldlog.test.sh · chainwatch-fieldlog.test.sh · dq-fieldlog-integ.test.sh · triage.test.sh · extwatch.test.sh  새 시험 (63 · 63 · 8 · 121 · 104, §11.264). ★ git 이력을 읽는 시험은 clone 에서, `--install-cron` 류는 HOME 격리
scripts/watchdog-lib.sh  감시의 감시 (12-27). 각 cron 감시가 좋은 회차 끝에 wd_stamp 성공 표식, chainwatch 가 config/watchdog.list 의 허용 나이로 판정(watchdog_stale)
scripts/ops-guard-lib.sh 운영 표식 가드. /Data/LOG/ops-repo.path 가 가리키는 저장소가 아니면 daq-alarm.sh 는 소리 없이 rc 0, send_mail.py 는 rc 7
                         ★ 세션 메일은 운영 디렉터리의 send_mail.py 로 --dry-run 으로 수신자 확인 뒤. 표식이 없으면 잠그지 않는다(§11.262 ⑧)
scripts/merge-carry-lib.sh  merge carry 를 '믿을 수 있는가' 로 가려 읽는 공통 함수 (postrun · runcheck · tailfinish).
                         ★ merge 로그 끝 [POSTRUN] verdict=… next=S,E,T 표지가 정본 (§11.245)
config/postrun.params(.example)  postrun 의 lag · late_wait_min · jobs · poll. daq-tmux 와 chainwatch pane 재기동은 --lag 를 넘기지 않는다 (§11.245)
tests/daq-alarm-fd.test.sh       알람 루프가 잠금 fd 를 물려받지 않음 (§11.251)
tests/monitor-ana-header.test.sh 헤더 프로필 · 가드 · 판별 빌드 자리 · 경합 · 잠금 시간제한 (63건, §11.251)
tests/dqwatch.test.sh · dqjudge-state.test.sh · chainwatch-watchdog.test.sh · chainwatch-idle.test.sh · ops-guard.test.sh  새 감시 시험(117 · 76 · 128 · 84 · 34, §11.262). ★ 시험은 알람 · 메일 · 큐 · crontab 을 가짜로 갈아끼운 뒤에만
tests/postrun-lowrate.test.sh    가짜 merge 매크로로 늦은 SADC · 부풀린 carry · 런 끝 · 좀비 · 상한 뒤 회복 시험 (§11.245)
scripts/storage-backup.sh 스토리지 서버의 외장하드 아카이브. 하드 여러 개를 순서대로
                         ★ 이 PC 가 아니라 저장소 서버에서 돈다. 거기 배포 이름은
                           /home/frontend/data_backup_simple_code9.sh (§11.143)
                         ★ 기본이 --dry-run 이 아니다. 원본을 지운다. 먼저 --dry-run
scripts/storage-backup-mount.sh  새 외장하드를 by-id 인자로 마운트(fstab 무기록)하고 백업을 기동
                         ★ 저장소 서버에서 root 로. 배포 이름 /home/frontend/storage-backup-mount.sh (§11.221)
scripts/mailq-send.sh    위 스크립트가 /data/MAILQ 에 떨군 메일을 내보낸다
                         ★ 이 PC 의 cron 이 5분마다. --status 는 읽기 전용 (§11.144)
tests/storage-backup.test.sh   위 둘의 시험. 하드·자료·메일을 건드리지 않는다
tests/mailq-send.test.sh       (§11.146. BACKUP_TEST_HOOK 으로 용량 판정만 갈아끼운다)
scripts/badrun.sh        문제 런 판정 + 못 쓰는 원시 파일 격리 + 통합 목록
                         ★ 읽기 전용이 기본. --quarantine 이라야 파일을 옮긴다
scripts/runcheck.sh      끝난 런의 산출물 개수 대조 + 빈 것의 사유 + 복구
                         ★ 읽기 전용이 기본. --fix 라야 매크로를 부른다 (§11.99)
scripts/swap-logdir.sh   로그 루트를 통째로 갈아끼운다 (§11.101)
                         ★ 런 경계에서. 서브런 30 넘으면 스스로 멈춘다
scripts/logrotate-daq.sh 로그를 종류별 폴더로 나누고 한 폴더가 커지지 않게 한다
                         ★ 상한 1만. postrun 이 주기마다 부른다 (§11.103)
tools/notify/send_mail.py  SMTP 발송. ★ 인증 거부(535)는 rc 4 `SMTP 인증 실패 (로그인 거부, rc 4)`, 망 오류는 rc 5, 기타 6 (§11.248)
scripts/mailauth-lib.sh  메일 인증 실패 상태(`/Data_ssd/LOG/mailq-send.authfail`) · 재시도 간격 · params 변경 감지 공통 함수 (mailq-send · chainwatch · rcmon, §11.248)
config/notify.params(.example)   위 넷이 함께 읽는다. ★ 자격증명이 들어간다
tools/monitor/RenePrdSingles.h   PRD -> clean single (= 분석 Step1 + Step2)
tools/monitor/RenePairing.h      single -> 후보 수    (= 분석 Step3 + Step4)
   ★ 위 둘은 분석 쪽 essential 헤더를 include 한다. §0.0 의 경고 참조
tools/monitor/ana-header.sh      분석 헤더 프로필(ops · frozen) 고르기 + md5 가드 + 판(내용 md5)마다 따로인 ACLiC 자리 `.aclic/<id>/` (§11.251)
tools/monitor/ana-header.md5     프로필별 md5 목록 (헤더 파일 자체는 저장소에 없다)
tools/monitor/ana-header-mkops.sh  동결본에서 ops 헤더 폴더를 만든다 (읽기 전용으로)
docs/MANUAL.md      README.md(26k, 영)      README.ko.md(28k, 한)
```

**`src/usbreset` 는 이 프로젝트의 소스가 아니다.** NOTICE USB 보드(FADC/SADC)를
`USBDEVFS_RESET` 으로 되살리는 CUPDAQ 유틸리티이며, 원본은
`DAQ_cup/CUPDAQ/DAQ/test/usbreset.cc` 다. 2026-08-14 에 이 사이트에서 빌드한
것으로 `DAQ_cup/install/bin/usbreset`(2025-06, 56 kB) 과는 다른 바이너리다.
**사용자 요청으로 추적한다** — 보드가 먹통일 때 손에 잡히는 곳에 있어야 해서다.
소스는 CUPDAQ 쪽 것을 정본으로 두고 여기로 복제하지 않는다(§5.8 과 같은 이유).

> 실행하면 USB 보드가 리셋된다. **수집 중에는 절대 돌리지 말 것.**
> DAQ 를 먼저 내리고(`scripts/killdaq.sh`) 쓴다.
>
> **★ `--help` 가 없다. 인자 없이 실행하면 그 자리에서 보드 3개를 리셋한다.**
> 사용법을 보려는 목적으로도 실행하지 말 것 (2026-08-20 에 한 번 겪었다, §11.51).
> 언제 어떻게 쓰는지는 §11.50 의 복구 절차에 순서대로 적혀 있다.

**`src/NOTICE_CODE_RUN.sh` 도 rcterm 과 무관하다.** NOTICE 벤더 코드
(`~/DAQ/NOTICE/nkfadc500_CNU/notice`)의 보드 점검 매크로를 순서대로 부르는
얇은 래퍼다. 보드가 응답하는지 rcterm 밖에서 확인할 때 쓴다.

```
notice_env.sh 를 source 한 뒤
  SADC : set_M64ADC.C -> run_M64ADC.C -> tcb_test.C -> stop_M64ADC.C
  FADC : tcb_stop.C   -> tcb_test.C
```

> **하드웨어를 직접 건드린다. 수집 중에는 절대 돌리지 말 것.** 보드를 설정하고
> 돌렸다 세우므로 진행 중인 런이 깨진다.

두 파일 모두 **경로가 이 PC 에 하드코딩**되어 있다(`/home/frontend/DAQ/...`).
새 PC 에서는 §0.0 의 사이트 전용 값과 함께 고쳐야 한다. `src/` 에 있는 것은
원래 자리를 그대로 둔 것이고, 성격상으로는 `scripts/` 가 맞다.

```
OnlConsts.hh ← OnlSocket.hh ← RunControl.hh ← {RunControl.cc, rcterm.cc}
rcsupervisor.cc → OnlConsts.hh + OnlSocket.hh 만 include (RunControl.hh 제외)
```

**`rcsupervisor`는 `RunControl.cc`를 링크하지 않는다. 의도적이다.** 상태머신 버그가
감시자까지 끌고 내려가면 자동 복구라는 목적 자체가 무너진다. 이 분리를 깨지 말 것.

## 3. 프로토콜 — 소스 실측으로 확정. 수정 금지

- 메시지 = **32 byte = 8-byte little-endian unsigned × 4** (`m1~m4`)
- 명령: `CONFIGRUN=1 STARTRUN=2 ENDRUN=3 EXIT=4 QUERYDAQSTATUS=10
  QUERYRUNINFO=12 QUERYTRGINFO=14 QUERYMONITOR=21`
- **상태는 정수가 아니라 비트마스크**: `status & (1 << state)`
  `Down0 Booted1 Configured2 Running3 RunEnded4 ProcEnded5 Warning6 Error7`
- `QUERYRUNINFO` → `m2`=subrun `m3`=start `m4`=end
- `QUERYTRGINFO` → `m1`=이벤트수 `m2`=경과시간 **[ns]**
- 사이트 기본값: `localhost:7809`, `kONLDAQ_DIR=/home/frontend/DAQ/DAQ_cup/install`,
  `kRAWDATA_DIR=/Data`, `kSPLIT_TIME=180s`, `kRUNCATALOGDBFILE=/Data/runcatalog.db`

**실행 파일명은 `daq` / `merger` / `tcb`** (daqfadc 아님). `executedaq.sh`가
`-d/-m/-t`로 매핑. `killdaq.sh`와 supervisor `pkill` 패턴도 이 이름 기준.

**`tcb -p`(splitting-time)는 지원됨.** `daqopt.hh`에 `{"splitting-time",
required_argument, nullptr, 'p'}`, 기본 3600초, `tcb.cc`가
`SetOutputSplitTime(option.sptime)`. `--split-time <분>` → `-p <초>` 전달.
구버전 대비 탈출구로 `--no-tcb-split` 제공.

**DB**: `runnum INTEGER PRIMARY KEY AUTOINCREMENT` = rowid 별칭이므로
`INSERT ...; SELECT last_insert_rowid();` 가 pydblite `table.insert()` 반환값과
동일. 기동 시 `PRAGMA table_info(runcatalog)`로 존재하는 컬럼만 기록
(`-f/-s/-i` 없이 만든 DB에도 안전).

**숨은 함정**: `executedaq.sh`가 `${RAWDATA_DIR}/LOG/`로 리다이렉트한다.
**이 디렉터리가 없으면 DAQ가 조용히 죽는다.** rcterm이 부팅 전
`$RAWDATA_DIR/{LOG,CONFIG}`를 `mkdir -p` 한다.

## 4. 검증 상태 — 여기서부터 작업 시작

### 4.1 검증 완료 ✅ (재검증 불필요)

| 항목 | 결과 |
|---|---|
| 컴파일 g++14.2 `-Wall -Wextra` | 소스 경고 **0** (스텁 헤더 경고만 있었음) |
| 링크 | rcterm 158,896B / rcsupervisor 80,816B |
| 이중 머저 분기 | `FADCMERGER→-f`, `SADCMERGER→-s` |
| 부팅 순서 | `MERGER → ADC → TCB` |
| split time | `--split-time 1` → TCB `-p 60` |
| 방어로직 9종 | 전수 통과 (§4.2) |
| **`[FATAL]` 종료코드** | FATAL 11종 전부 `exit=1`, 사이클실패 `exit=2`, 정상 `0` (★ 이것은 **rcterm** 의 코드다. 2026-11-05 부터 감시자는 rcterm exit 1 을 재시작 없이 standby(config) 로, FATAL·한도 초과 뒤에도 종료하지 않고 대기-재시도하므로 감시자 자신의 exit 2 는 `--no-standby` 일 때만 나온다, §11.228) |
| **sqlite3 run 번호 발급** | seed DB에서 `run=2` 정상 발급 실측 |
| **heartbeat 파일** | `pid=` 포함 12줄, `.tmp`→`rename()` 원자적 확인 |
| **`--params` 로딩** | 동작 확인. 단 **위치 기반** (§5.6) |
| 라이브 부팅 경로 | LOG/CONFIG 자동생성, config→`CONFIG/000002.config` 복사 확인 |
| **실제 ROOT 6.28/04 빌드** | clean build 성공, 에러 0. §4.4 스텁결함 5종 전부 무관함 확인 (2026-08-13) |
| **rcterm 설정오류 종료코드** | `--config /nonexistent.config` → `exit=1` 실측 확인 |
| **rcsupervisor 테스트 H(로테이션)** | run=900 clean exit → run=901 재시작 → `exit=0`, SIGTERM 정상 전달, 좀비 없음 |
| **rcsupervisor 테스트 I(stale 복구)** | 12초에 stale 감지(기대 ~11초) → SIGTERM → clean exit → run=951 재시작. 좀비 없음 |
| **실 하드웨어 24h 로테이션 운용** | 2026-08-14~15 영광 사이트. run 4280~4287, 1시간 로테이션 정상 (§11 참조) |
| **SIGTERM 정상 마감 (수정 후)** | 가짜 TCB A/B 실측. 구버전=`phase=failed`/exit=2/DB 공백, 수정본=`phase=ended`/exit=0/stime·etime·nfadc·nsadc 전부 기록 |
| **2차 신호 즉시 탈출** | DAQ 가 RunEnded 로 안 갈 때 2번째 SIGTERM → 1초 내 종료 (운영자가 갇히지 않음) |
| **stale DAQ 가드** | 포트에 이미 DAQ 가 있으면 `[FATAL]` + exit=2, **run 번호 발급 전이라 번호 낭비 없음** 실측 |
| **부팅 실패 DB 표기** | 부팅 실패 시 `onlbit=0, runlog='boot failed; run never started'` 기록 실측 |
| **★ 실 하드웨어 24h 로테이션 (수정본)** | **2회 연속 무결** — 4288→4289(08-16), 4289→4290(08-17). 둘 다 `ENDED` + `exit=code 0` + DB 완전 마감. **§11.1 버그 A 수정 확정** (§11.8) |
| **후처리 실시간 추적** | run 4288·4289 모두 **PRD 1440개 전량 완료**, 좀비 0건. FADC=SADC=Merged=PRD 로 수가 정확히 일치 |
| **heartbeat 디렉터리 자가 복구** | 런 도중 `/Data/LOG` 삭제 재현 → 다음 갱신에 스스로 재생성, 런은 exit 0 (§11.10) |
| **데이터 이동 체인 (dataflow)** | 3단계 전부 `--dry-run` 실측. 수집 중/후처리 미완료 런을 정확히 건너뜀 (§11.13) |
| **경희대 백업 실전송** | run 4290 의 `config` + `DAQLOG` 3종 + `db` 를 **실제로 보내고 원격에서 확인**. 재실행 시 마커로 건너뜀 (§11.13) |
| **백업 계정 권한** | `renecomm`(별칭 `khu`, 키 인증) = 7개 카테고리 전부 쓰기 가능. `sykim` = `config`/`db`/`RAW` 만 (§11.14) |
| **경희대 링크 속도** | 500 MB 업로드 31.9초 = **15.7 MB/s**. `/scratch` 의 100 Mb 와 **다른 랜카드**라 서로 대역을 뺏지 않는다 (§11.14) |
| **모니터링 2단계 PRD 직독** | 재구성은 분석 Step2 와 single 목록이 **비트 단위로 동일**(run 4237 sub 100), 페어링은 Step3/Step4 와 **여덟 개 수 전부 일치**(run 4237 전체, single 7,266만) (§11.31) |
| **10G 스토리지 링크** | 2026-08-26 개통. `/scratch` 읽기 **838 MB/s** · 쓰기 **534 MB/s** (옛 7.7 MB/s), RTT 10.6 -> **0.31 ms**, 오류 0 (§11.115) |
| **저장소 서버 ssh** | `ssh store` (10.0.0.10:7777, 키 인증). §11.101 의 `No route to host` 는 방화벽 REJECT 였다 (§11.118) |
| **외장하드 2개 순차 백업** | `scripts/storage-backup.sh` 시험 57건 + `mailq-send.sh` 42건 전부 통과. 실서버 `--dry-run` 정상, 메일 경로는 실제 발송 rc=0 까지 확인 (§11.143~11.146) |
| **외장하드 순차 백업 실운용 1회차** | 09-03~09-09 하드 8장(A~H). 하드 전환 4회 · 소진 4회 · `code=1` 경로 1회 · 전송 실패 0 · 메일 15통 전부 발송. 50 MB/s 에서 전송 중 이탈 0 (§11.170) |

종료코드가 0/1/2 세 값으로 갈리는 것은 설계상 이상적이다 — supervisor가
"설정 오류(재시작 무의미)" / "런 실패(재시작 가치 있음)" / "정상"을 구분할 수 있다.
**이 구분을 깨는 변경을 하지 말 것.**
(2026-11-05 보강 : rcterm 의 0/1/2 는 그대로이고, 감시자가 1 을 "재시작 무의미 -> standby(config)", 2 를 "런 실패 -> 한도 전 조기 recover -> 한도 -> standby" 로 구분해 쓴다. §11.228)

### 4.2 방어로직 9종 (전부 실측 통과)

| 시나리오 | 기대 |
|---|---|
| 무종류 `MERGER` + ADC 2종 | `[FATAL] ... has no ADC kind ... 2 ADC kinds` |
| 위 + `--merger-type fadc` | `[INFO] forced to FADC` 후 정상 |
| 무종류 `MERGER` + ADC 1종 | `[INFO] inferred as FADC` |
| 동종 머저 2개 | `[FATAL] two mergers of the same kind` |
| `ip:port` 중복 | `[FATAL] duplicated endpoint` |
| 머저 포트 22 | `[WARN] port 22 is the SSH port` |
| 종류 불명 ADC | `[FATAL] cannot determine ADC type` |
| 대응 ADC 없는 머저 | `[WARN] no matching ADC` + **`-x` 미부착** |
| `--no-tcb-split` | `(TCB -p : DISABLED)`, `-p` 제거 |

### 4.3 잔여 작업 — 없음 ✅

착수 시점의 미검증 항목은 모두 닫혔다.

| # | 항목 | 결과 |
|---|---|---|
| 1 | 실 하드웨어 실행 | ✅ 2026-08-14~15 (§11) |
| 2 | 수정본의 첫 로테이션 관찰 | ✅ 2026-08-16, 이후 2회 연속 무결 (§11.5, §11.8) |
| 3 | DAQ 를 tmux 로 이관 | ✅ 2026-08-15. `tmux attach -t daq` |
| 4 | `/Data_ssd` 용량 | ✅ 2026-08-17 재설계. `scripts/dataflow.sh` 가 `/data` -> 백업 -> `/scratch` 로 흘려보낸다 (§11.13). `--keep-local` 은 더 이상 쓰지 않는다 |
| 5 | 외부(경희대) 백업 | ✅ `scripts/backup-khu.sh`. 성격별 카테고리 rsync + 검증 + 재개 (§11.13) |

다음에 손댈 것은 §6 작업 6 의 개선 백로그다(libsqlite3 링크, 모니터 소켓 재연결,
단위 테스트 등). 급한 것은 없다.

### 4.4 스텁 결함 5종 (오해 금지)

선행 세션은 ROOT 부재로 스텁 헤더 9종을 썼다. 컴파일이 막힌 API 5개는
**소스 결함이 아니라 스텁의 불완전함**이며, 전부 실제 ROOT에 존재한다:
`TString::operator const char*`, `EAccessMode`, `TSystem::WorkingDirectory`,
`TObject::Write() const` 오버로드, `TFile::Open()`.
**오히려 소스가 실제 ROOT API를 정확히 사용한다는 방증이다.**
실제 ROOT 빌드에서 이들 관련 에러가 나면 그때는 진짜 문제이므로 보고할 것.

## 5. 설계 판단과 근거 ★ 되돌리기 전에 반드시 읽을 것

**5.1 부팅 순서를 문자열 정렬이 아니라 노드 mode로 강제한다.**
rc.py의 `sortfunc(e)`는 `e[2]`를 반환하는데 이는 노드 이름이 아니라 `dopt`
문자열이다. TCB의 `dopt`는 `-d`로 시작해 `pop(0)`이 우연히 맨 뒤로 보내지만,
AMOREADC는 `-a`로 시작하고 `'a' < 'd'` 이므로 **TCB 대신 AADC가 마지막**이 된다.
그러면 TCB가 클라이언트보다 먼저 떠서 접속이 깨진다.

**5.2 ADC 종류를 `name[0]`이 아니라 부분문자열로 판정한다.**
rc.py는 `name[0].lower()`를 쓴다. 이름이 `MERGER`면 `m` → MADC로 오분류.
현재는 `FADC/SADC/IADC/GADC/AMOREADC/AADC/MADC` 부분문자열 탐색. 판정 불가 시
**조용히 넘기지 않고 에러로 정지**한다(잘못된 플래그가 하드웨어로 가는 것보다 낫다).

**5.3 SIGTERM은 프로세스 그룹이 아니라 rcterm PID에만 보낸다.**
`executedaq.sh`가 `daq/tcb/merger`를 백그라운드로 띄우므로 같은 그룹에 들어간다.
그룹에 SIGTERM을 보내면 **DAQ가 쓰기 도중 죽어 마지막 파일이 상한다.** 정상 경로는
rcterm이 `EXIT` 명령으로 DAQ를 얌전히 내리게 하는 것이고, 강제 종료(SIGKILL +
그룹 + `pkill`)는 **복구 경로에서만** 쓴다.

**5.4 pydblite 대신 sqlite3 CLI 서브프로세스.** C++에서 pydblite를 못 쓴다.
`libsqlite3` 링크가 정석이나 ROOT 빌드 구성에 따라 번거로워 CLI로 갔다. 개선 대상.

**5.5 런 로테이션 dead time(10~40초)은 0으로 만들 수 없다.** 프로토콜에 "실행 중
run number 변경" 명령이 **없다**. run number는 `executedaq.sh -r`로 프로세스 기동
시점에 고정된다. dead time 0이 필요하면 런을 나누지 말고 서브런만 쓸 것:
`--max-runs 1 --run-length 8760 --split-time 1`.

**5.6 `--params`는 위치 기반이다.** `--params` 파일 내용을 인자 배열의 그 위치에
펼치므로 **"뒤에 오는 것이 이긴다"**. `--shift A --params f` → 파일이 이김.
`--params f --shift A` → CLI가 이김. **`--params`는 항상 맨 앞에 둘 것.**
(README/MANUAL에 이 설명이 아직 없다 → §6 작업 3)

**5.7 dry-run은 heartbeat를 만들지 않는다.** 첫 기록이 `booting` 단계이고 dry-run은
그 전에 빠져나간다. 정상 동작이나 감시자 연동을 dry-run으로 테스트할 수 없다.

## 5.8 후처리 파이프라인 (merge + production) — 상세는 `docs/POSTRUN.md`

DAQ 수집 뒤에 `scripts/postrun.sh` 가 붙는다. `DAQ_cup/production` 의
`merge_FADC_SADC_v3_5v.cc` / `production_from_merged_v3_5v.cc` 를 **그대로 호출**하며
매크로를 이 저장소로 복제하지 않는다. 복제하면 두 벌이 갈라진다.

**핵심 사실 (실측)**

- 서브런 1개 = 60초 분량. 처리는 merge 28초 + production 15초 = **43초**
  (run 4238/4239/4240 의 서브런 로그 33,357개 기준)
- **merge 는 병렬화 불가** — 매크로가 서브런 끝에 찍는 `final SADC` /
  `final SADC_evt` / `final before_SADC_trgnum` 이 다음 서브런의 SADC 시작 위치다.
  이걸 넘겨받지 않으면 서브런 경계에서 이벤트를 잃는다.
  **production 은 서브런마다 독립이라 병렬 가능.**
- **heartbeat 의 `subrun` = 지금 기록 중인 파일 번호.** 실측 확인
  (`subrun=829` ↔ `FADC_004288.root.00829` 가 최대 번호). 완료된 것은 0..828.
  **`--lag` 기본값 3** — 서브런 1개가 1분이므로 실시간 수집보다 약 3분 뒤를
  따라간다. 처리 상한 = `heartbeat subrun - 3`. 이 여유가 필요한 이유:
  기록 중인 파일은 아직 안 닫혔고, **NFS 서버 시계가 로컬보다 약 28초 앞서며**
  (실측), DAQ 가 파일을 닫고 flush 할 시간이 필요하다. 덜 쓰인 파일을 열면
  merge 가 Zombie 로 판정해 재시도에 들어가 오히려 느려진다.
- **병목은 CPU 가 아니라 NFS I/O다.** 가동 중 실측 iowait 26~34%, CPU 유휴 61~88%.
  그래서 `--jobs` 를 올려도 크게 나아지지 않는다. 3~4 권장.
- **산출물을 로컬 NVMe 로 빼면 서브런당 41.0초 → 27.7초** (run 4288 실측).
  `--outroot /Data_ssd/RAW` 를 주면 `Merged`/`PRD` 를 거기 만들고 RAW 에는
  심볼릭 링크를 건다. 매크로와 기존 도구는 경로를 그대로 쓰므로 고칠 게 없다.
  단 `/Data_ssd` 는 여유 2.0TB 뿐이라 산출물 기준 **약 9일치**다(`/scratch` 는 48일치).
  주기적으로 옮기거나 지우는 운용이 필요하다.
- 용량: 서브런당 RAW 78MB + Merged 80MB + PRD 77MB. **24h 런 1회가 약 334GB.**

**원본 `merge_FADC_SADC_v3_5v.sh` 의 자동화 저해 요소** (원본은 수정하지 않았다)

1. 완전 대화형 (`read run`, 메뉴 1~4, 스킵 목록)
2. 재개 지점을 **이진 탐색**으로 찾는데, 중간에 실패한 서브런이 있으면 단조성이
   깨져 엉뚱한 곳에서 재개한다 → postrun.sh 는 선형 스캔
3. `Run<run>_DLY_THR.log` 를 `if [ ! -f ]` 후 생성 → **production 을 병렬화하면 레이스**.
   postrun.sh 는 구간 시작 전에 한 번만 만든다
4. 좀비 파일에 `sleep 1m` × 5회 = 5분 낭비
5. `pwd` 상대 경로 (`CodeDir=$pwDir/../Code`)

성공 판정(2PC)과 로그 파일명은 원본과 **동일하게** 유지했다. 따라서
`production/Shell/audit_run.sh` 가 postrun.sh 결과에도 그대로 동작한다.

## 5.9 badrun — 쓰기 도중 죽은 런을 어떻게 다루는가  ★ 2026-08-21

**문제.** 런이 쓰기 도중 죽으면 마지막 서브런 파일이 안 닫힌 채 남는다. ROOT 가
열지 못하므로(`no keys recovered`) merge 도 production 도 못 한다. 그러면 그 런은
**PRD 개수 == FADC 개수** 를 영원히 만족할 수 없고, `dataflow.sh:161` 의
`is_processed()` 가 통과시키지 않아 `/Data_ssd` 에 붙박이가 된다. 자동 이동 대상이
**절대** 되지 못한다는 뜻이라, 설계상의 구멍이었다.

**해법 — 못 쓰는 원시 파일을 `<런>/badrun/` 으로 옮긴다.**

```
/Data_ssd/RAW/004293/
   FADC_004293.root.00000 ~ .00090      91개 정상
   Merged/ 91  PRD/ 91                  부분 Merged 에서 살린 sub 90 포함
   badrun/
      FADC_004293.root.00091   5.1 MB   (정상 73 MB)
      SADC_004293.root.00091   0.67 MB  (정상 8.9 MB, keys 없음)
      README.txt               격리 사유
```

**★ 이동·백업 쪽은 한 줄도 고치지 않았다.** 셋이 저절로 맞아떨어진다.

| 곳 | 왜 그대로 되나 |
|---|---|
| `is_processed()` | `-maxdepth 1` 이라 하위 폴더를 안 센다 → 격리하는 순간 통과 |
| `move_dir` (`dataflow.sh:182`) | `find -type f` 가 재귀라 `badrun/` 이 함께 간다 |
| `bk_RAW` (`backup-khu.sh:292`) | `/Merged /PRD /PNG` 만 제외 → `khu:.../RAW/<런>/badrun/` |

개수 검증도 안전하다 — `n_src` 는 `-maxdepth 1` 로 세고 원격은 `ls -1` 이라
`badrun` 디렉터리 항목이 하나 더 잡힌다. 검사는 `n_dst < n_src` 이므로 통과하고,
`verify_dir` 의 `rsync -c` 는 재귀라 `badrun/` 안까지 대조한다.

**★ 안전 규칙 — 열리는 파일은 절대 격리하지 않는다.**
원본이 멀쩡한데 PRD 만 없는 것은 **다시 돌리면 되는 것**이지 badrun 이 아니다.
실제로 run 4291 서브런 30 이 그랬고, 격리했으면 멀쩡한 61,140 이벤트를 묻을
뻔했다. 서브런마다 판정을 셋으로 나눈다.

```
bad_raw   자기 FADC 또는 SADC 가 안 열린다        -> 격리. 짝은 함께 옮긴다
blocked   자기 원본은 멀쩡한데 다음 SADC 가 죽어  -> 격리하지 않는다.
          merge 를 끝낼 수 없다                       부분 Merged 에서 PRD 복구 가능
gap       전부 잘 열린다                          -> 격리하지 않는다. 재처리하면 된다
```

**짝은 함께 옮긴다.** 한쪽만 죽어도 그 서브런의 FADC·SADC 를 함께 격리한다.
짝 없는 FADC 는 혼자서는 merge 도 production 도 못 하므로 최상위에 남겨 두면
PRD 개수와 영원히 어긋나 런이 그대로 막힌다.

**이동은 같은 파일시스템 안 `mv -T` 다.** §8 이 명시한 예외(자료가 움직이지 않는
원자적 연산)라 rsync + 체크섬 절차가 필요 없다. `<런>/badrun/` 은 언제나 런
디렉터리 안이므로 파일시스템을 넘지 않는다.

**비용을 세 단계로 나눈 이유.** `/scratch` 는 100 Mb NFS 라(§11.12) 전 구간
1,972 개 런을 다 열어 보면 몇 시간이 된다.

```
1단계  런마다 readdir 로 개수만 센다                    (ls -U. find -printf 금지)
2단계  PRD == FADC 이고 FADC > 0 이면 정상. 끝           여기서 대부분이 걸러진다
3단계  나머지만 ROOT 로 열어 본다. 런당 상한 40개,       잘림은 언제나 런의 끝에서
       그것도 꼬리부터                                   일어나기 때문이다
```

`PRD` 가 하나도 없는 런은 서브런을 열어 보지 않는다(`not_processed`). 안 그러면
한 런에 수천 번 ROOT 를 띄운다.

**목록은 정본 하나 + 저장소 사본.** 정본은 `/Data_ssd/LOG/badrun_list.txt` 이고
`backup-khu` 가 db 옆으로 함께 보낸다. 사본은 `docs/BADRUNS.md` 로, 다른 PC 에서
`git clone` 만 해도 보이게 한다. **사본은 생성물이다** — 손으로 고치지 말 것.

**★ 격리를 마친 런도 목록에 영구히 남는다.** 격리하면 개수가 맞아떨어져 '정상'으로
보이는데, 그대로 떨어뜨리면 문제가 있었다는 사실 자체가 사라진다. 그래서
`badrun/` 이 있는 런은 개수와 무관하게 언제나 싣는다. 분류일시도 보존한다.

**onlbit 이 NULL 인 행은 싣지 않는다.** 약 1,000건이 있고 rc.py 시절의 역사적
정상이라(회귀가 아니다) 그것까지 실으면 목록이 쓸모없어진다. 디스크에 실제 결함이
있으면 개수 대조에서 따로 잡힌다.

**수집 중인 런은 절대 싣지 않는다.** postrun 이 `--lag 3` 으로 따라오므로 가동
중에는 언제나 PRD 가 서너 개 적고, 기록 중인 마지막 SADC 는 아직 안 닫혀 ROOT 가
열지 못한다. 그대로 두면 멀쩡한 런이 매 훑기마다 `prd_gap` 으로 잡힌다
(실측 : run 4302 가 `FADC 1263 / PRD 1260` 으로 걸렸다).

---

## 6. 잔여 작업 큐 (우선순위 순)

**작업 1~5 · 6.5 · 7 은 전부 끝났다.** 무엇을 어떻게 했는지는 세션 기록에 있다.

| 작업 | 결과 |
|---|---|
| 1. 실제 ROOT 빌드 검증 | ✅ 2026-08-13. ROOT 6.28/04 · GCC 11.5.0 clean build |
| 2. rcsupervisor 로테이션/복구 검증 | ✅ 2026-08-13. 가짜 rcterm 으로 테스트 H·I 통과 |
| 3. 한글 텍스트 깨짐 수정 | ✅ 2026-08-13·15. 보류 3건은 사용자 확인 대기 (아래) |
| 4. `--params` 위치 규칙 문서화 (§5.6) | ✅ 2026-08-15 |
| 5. 실패 런 DB 고아 행 표기 | ✅ 2026-08-15. `MarkFailedRunInDB()` |
| 6.5 데이터 흐름 구축 | ✅ 2026-08-17. `docs/DATAFLOW.md` |
| 7. 실 하드웨어 검증 | ✅ 2026-08-14 이후 상시 운용 중 |

**작업 3 의 보류 3건 — 추측으로 고치면 의미가 왜곡되므로 그대로 두었다.**
`src/rcsupervisor.cc:8` "자식이 버지면" · `docs/MANUAL.md:177` "단으로 감지하고
단으로 복구한다" · `config/rcsupervisor.params:26` "저리드 런".

### 작업 6 — 개선 백로그 (여유 있을 때)
- `libsqlite3` 링크 + prepared statement (현재는 임시파일 + 셸 호출, 이스케이프만)
- 모니터 소켓 런당 1회만 오픈 → 런 도중 끊기면 재연결 없음. 주기적 재연결 필요 **(★ 같은 약점으로 런을 잃은 것이 두 번째 -- 10-09 run 4372 · 12-25 run 4498, §11.252)**
- `OnlSocket::Connect()` 소켓 타임아웃 3초 하드코딩 → 옵션화
- heartbeat 락 없음. `rename()`은 원자적이나 두 rcterm이 같은 경로를 쓰는 걸 못 막음
  → PID 파일 + `flock`
- rate가 벽시계가 아니라 DAQ 보고 시간 기준 → ns 카운터 정지 시 순간 rate 미정의
- 단위 테스트 없음. config 파싱 / 머저 판정 / 비트마스크 디코딩은 순수 함수라 쉽다
- ~~`storage-backup.sh` 가 적는 시리얼이 하드 시리얼이 아니다~~ **2026-09-11 해결** — `udevadm` 의 `ID_SERIAL_SHORT` + `ID_WWN`
  으로 바꿨다 (§11.181). 메일에 '시리얼 : ZK206014' 처럼 제조사 값이 실린다
- ~~`storage-backup.sh` 가 유령 마운트를 감지하지 못한다~~ **2026-09-12 해결** — `disk_alive` 폴링 + 즉시 메일 (§11.182)
- ~~full 로 옮긴 조각이 `parts_index.txt` 에 안 남는다~~ **2026-09-12 해결** — 열 8~12 와 함께 full 도 남긴다 (§11.184)
- ~~dataflow 3단계가 `/scratch` 로 옮기는 데 12시간이 걸린다. 100 Mb 링크(§11.12)를
  고치는 것이 정답이고, 그 전까지는 `--drop-merged` 가 유일한 단축 수단이다~~
  **2026-08-26 해결 — 링크를 10 Gb 로 올렸다** (§11.115). 쓰기 7.7 -> 534 MB/s.
  `--drop-merged` 를 켤 이유가 사라졌다. **다만 3단계가 실제로 도는 것은 아직
  못 봤다** — 산술이 아니라 실측으로 §11.117 의 표를 채울 것
- ~~`backup-khu.sh` 는 원격 개수만 검증한다. 체크섬 검증은 너무 비싸다~~
  **2026-08-19 해결. 그리고 "너무 비싸다"는 판단이 틀렸다** — run 4290 PRD
  15.4 GB 기준 전송 17분 40초 대 대조 **1분 00초**다(§11.35). 양쪽이 각자
  계산해 결과만 주고받으므로 링크 부담이 거의 없다. 지금은 기본으로 켜져 있다
  **★ 단 이것은 ssh 전송에만 해당한다.** dataflow 3단계의 `/scratch` 는 NFS
  마운트라 rsync 에게는 로컬 경로이고, 클라이언트가 목적지 전량을 읽어야 해서
  **대조가 전송보다 비싸다** — run 4292 는 전송 10.3시간 대 대조 28시간+ (§11.63)
  **★ 이것도 100 Mb 전제다.** 2026-08-26 에 10 Gb 가 됐으므로 다시 재야 한다 (§11.117)
- `postrun`·`runcheck` 의 '수집 중' 게이트가 heartbeat 의 `run=` 만 보고
  `phase=ended` 를 무시한다. 런이 끝난 직후에는 언제나 그 런을 수집 중으로 읽어
  꼬리 서브런을 처리하지 못한다 (§11.111). 지금은 `--heartbeat` 를 비켜 주어 넘긴다
  **2026-11-06 부터 tailfinish 가 비정상 종료 런의 꼬리를 자동 마감한다 (§11.229)**
- **dataflow 이동 ↔ websummary dst-build 경합** — dataflow 1 단계가 런을 /data 로 옮기는 동안 websummary 가 같은 런을 읽어 dst-build 가 "새로 160 / 실패 419" 를 냈다 (11-06 run 4437, §11.229). websummary 가 이동 중인 런을 건너뛰거나 `/Data_ssd` → `/data` 두 자리를 다 찾게 해야 한다
- ~~**0 사건 런 대응 구멍 4 개**~~ **2026-11-08 해결 (§11.230, 34cbdbf)** -- chainwatch 벽시계 warmup · rcterm 0 사건 런 onlbit=0 + 시트 건너뜀 · 감시자 `no_events`(연속 2 회) · usb-recover 신호 없음 rc 5 + 전원 2 회째 재투입.
- **0 사건 대응 후속 (11-08 리뷰 참고, 막지 않음, §11.230)** : ④ HV 가 정말 꺼진 채면 6 h 2 회 전원 재투입이 계속됨(하루 8 회, 정책 상한 안) ⑤ 시트 게이트는 nfadc 만 보고 rcterm 은 ADC 합 ⑥ 모니터 소켓이 첫 조회 전에 끊긴 런은 n=0 으로 onlbit=0 될 수 있음(추정, 소켓 재연결 백로그와 연결) ⑦ 새 경로 실물 첫 동작 확인
- **시트 원장 후속 (11-09 리뷰 참고, 막지 않음, §11.231)** : ① pending 행은 사람이 시트에서 지워도 다시 붙는다 ③ 되대조 정규화가 못 맞추는 USER_ENTERED 값이면 rc 3 무한 반복 ⑤ KHNP sheet_only 가 reactor 래퍼 flock 밖(중복 가능, 추정) ⑥ ELIGIBLE 에 removed 런이 들어가 thr 접두어 비교가 어긋날 수 있음
- **rcterm.log 회전 없음** — 11-06 현재 948 MB (§11.229)
- **감시자가 고아 daq · tcb 를 pkill 하기 전에 TCB 소켓으로 ENDRUN · EXIT 를 보내 정상 마감을 시도** (12-25 run 4498 이 꼬리 잘림 + DRAM 미정렬 + 버리는 런 하나를 겪었다, §11.252). C++ 변경 + 감시자 재기동이 따른다(사용자 결정)
- **chainwatch `resumed` 시점 · DRAM 미정렬로 닫힌 런 뒤 교체의 `rotate` 분류** (12-25 11:30 오보 · 11:40 rotate, §11.252)
- **수집을 Claude 세션과 다른 cgroup 으로** -- tmux `daq` 를 별도 scope 로 띄우기(daq-tmux) 또는 systemd-oomd/earlyoom(root). 상한 규칙은 §8 에 넣었으나 사람 세션이 지키는 것에 의존한다 (§11.252)
- **상한을 거는 래퍼 `scripts/memcap.sh` 와 무거운 모니터링 단계(dst-build · metrics · daily)에 적용** (코드 갈래, §11.252)
- **runcheck 에 merge verdict 대조(부분 PRD)** -- 개수만 맞으면 '완결' 이라 run 4498 sub 629(104/1,372)를 못 잡았다 (§11.252)
- **websummary 의 빈 끝 PRD 경고** -- run 4479 sub 71 · run 4481 sub 51 · 52 (12-08 TERM 마감 런의 7,415 B 짜리 빈 끝 PRD, 무해, §11.252)
- **메인 분석 : 샤워링 문턱 20000 NPE 가 포화 봉우리에 걸려** Li/He · 샤워 veto 정의를 다시 잡아야 함(3 단계, §11.251 이어서)
- **CUPDAQ SADC 읽기 잠(PID 적분항 windup)이 실제 손실을 냈다 (2026-12-06, §11.246)** : 동굴에서 계수율이 1.4 -> 30~50 Hz 로 오르자 SADC 처리량이 ~3.4~4.6 Hz 에 묶여 run 4474 PRD sub 999~1439 가 비었다. `CupDAQManager::ThreadSleep`(`_utils.cc`) · `_read.cc:94` 의 상한/anti-windup 이 필요(바이너리 변경 + 시험 런, 사용자 결정)
- **동굴용 계수율 급증 일반 감시 없음 (2026-12-06, §11.246)** : chainwatch 하한 0.3 Hz · 상한 20 kHz 경고라 1 -> 50 Hz 급증이 32 시간 무경보였다. 트리거 고장 쪽은 12-08 faultwatch 로 덮였으나(§11.247) 상대 증가율 일반 감시는 여전히 없다
- **faultwatch 후속 (12-08 리뷰 참고, 막지 않음, §11.247)** : ① `subruns.tsv` · `groups.tsv` 회전 없음(1 년 약 50 MB) ② 따라잡기 회차에 여러 묶음이 한꺼번에 판정될 때의 다중 알림·throttle ③ SADC 가 크게 뒤처지면 MISSING 건너뛰기가 서브런당 6 회차라 따라잡지 못함, '뒤처짐' 자체 알림 없음 ④ 묶음 크기가 10 이 아니면 `--status` 의 sub 범위 표시가 틀림(판정은 맞음) ⑤ state 를 지우면 그 런 과거 묶음을 다시 판정 ⑥ ✅ late 설정(지연 채널 15·22·25 제외)은 12-08 21:23 단자 수리로 제외 해제 · early 문턱 잠정 `4:4.2:8.5` (§11.248, 하루 뒤 재확인) ⑦ `mail_expert_events` 없는 옛 규칙에서 resolved 는 expert 로만 ⑧ (12-25 검토 참고, 막지 않음, §11.251) `--no-notify` 회차나 NOTIFY 실행 불가일 때도 `lock_stuck_sent` 표식을 만든다 · 막힌 회차마다 /proc 전체 훑기(3.26 s)가 표식 확인보다 먼저 · `--status` 의 `faultwatch_lock_stuck_min` 정수 검사 없음 · (추정) close-on-exec 아닌 fd 255 · (추정) 같은 순간 막힌 다른 인스턴스가 보유자 목록에 끼일 수 있음 · 기존 시험 '런 왕복 뒤 묶음 불변' 이 옛 코드 사본에서 1 회 간헐 실패(원인 미확인)
- **✅ 모니터링 분석 헤더 경로/내용 변경 대응 — 2026-12-25 해결 (d7944c0, §11.251)** : 모니터링이 ojk 트리 대신 동결 프로필(`ana-frozen/essential-8b15280{,-ops}`, 기본 ops)을 읽고 md5 가드가 지킨다. 운영 판 = 동결본 + 두 줄을 표 326 행 전 열 재현으로 확정. 남은 것 : 4474 DST/metrics 재계산(ops 로 풀림, 아직 안 함) · legacy 4364 이전 pair 행은 동결 판, 4365 이후는 ops 판이라는 경계 · ojk 헤더 파일 자체를 git 에 넣을지(사용자 결정, 지금은 md5 와 스크립트만) · 옛 12-08 항목 : ojk 의 `essential/` -> `Essential/` · `helper_functions.cc` -> `HelperFunctions.cc`, 상수·환산 변경(§11.247)
- **메인 분석 : 시간 의존 이득 보정과 창 재정의 (2b 진행 중, 2026-12-25, §11.251 ⑦)** : 06-14 저녁 타겟 이득 +13 % 계단 · M4 안 약 7 % 변동 -> 하루 단위 이득 인자 g(t) 확정 · 닫힘 시험 · 보정 틀의 문턱/창 재정의 · 지표 세 가지 비교. 1 단계의 n-H 지표에는 창 수용률 변화가 들어 있다. 사용자 결정 대기 : 06-14 18:35~19:41 HV/케이블 변경 여부 · 쌍 선택 컷(동결 12 MeV·1 µs 대 운영 10 MeV·2 µs) · 보정 기준선 채택. 가드 이전 판 dst_m2 23 런 재생성 완료(12-25 13:19, 21 런 완전 일치 · 4313 · 4316 만 single +0.007~0.009 %, 링크 교체됨) ★ 4 단계 : 보정 틀 n-Gd 만 9~10 월에 5~13 % 낮다 -- 창 수용률 · 포화 제거 효율 · g_high 중 무엇인지 5 단계에서 가른다(§11.254) ★ 5 단계 결과 : n-Gd 상관 쌍의 28 µs 성분은 7~10 월 · T1/T5 에서 통계 안에서 평평(14.5~15.3 /일)하고 보정 틀의 9~10 월 감소는 늦은 dt 쪽에서 더 크다(구간 대조 2.6~4.1σ, 월 대조로는 가르지 못함). 원인(실제 율 변화 대 보정 틀의 눈금) 미해결(§11.255)
- **6 단계에서 잴 것 (§11.255)** : 선원 런 mode 2 DST 로 사건 단위 veto 의 쌍 생존율(쌍에 두 번 걸릴 수 있음, 추정) · 상관 쌍 delayed 의 포화 몫(T_Sat 에서 찾기) · 5 단계 임시 스크립트(`bkg_corr_dtbins` · `bkg_corr_dtfit` · `bkg_lihe` · `eff_window_monthly` 생성)를 `code/stage5/` 에 저장하고 재현 확인 ★ 12-26 결과(§11.256) : 쌍 생존 0.853 실측(AmBe 0.8532 ± 0.0005) · 포화 0.19 %(Cf 0.66~0.85 %) · 5 단계 스크립트 `code/stage5/` 저장 · 재현 완료.
- ✅ **7 단계에서 고칠 것 (§11.256)** -- 12-26 §11.257 로 닫음 : 효율 a 0.555 ± 0.026(합친 효율 0.430) · N_short 를 dt 1~100 µs 맞춤 기준 + 기대 분산 되풀이 가중으로 15.74 / 3.75 · 칸별 값 겹침 제거 · 7~12 MeV 띠의 빠른 dt 는 설명하지 못했고 다중 중성자 추정은 내림(→ 8 단계). `--adc-cut 120` 재생성(굿런 72 런 mode 2 DST, 약 11 h 추정)은 사용자 결정.
- ✅ **8 단계 진단 -- 12-26 §11.258 로 닫음** : 빠른 dt 성분 = 다중 중성자 사건이 multiplicity 를 새어 나온 것(DST 가 표식 뒤 150 µs 타겟 사건을 T_Singles 에서 빼서 multiplicity 가 그 구간을 비어 있다고 읽음, 5.9 MeV 이상 쌍의 40.9 % 뒤에 표식된 타겟 사건), X1 컷(delayed 뒤 400 µs 안 표식된 타겟 사건 · 포화 · 12 MeV 초과 single 없음) 효율 0.9959 ± 0.0005 로 3~7 MeV N_short 3.75 → 1.98 ± 0.35 /일. 8 단계 1 차 커널 결함(upper_bound, +24 쌍)은 고침, 7 단계 기준값 불변
- ✅ **9 단계 -- 12-26 §11.259 로 닫음** : 메아리(큰 사건 뒤 1.9 µs 의 가짜 single, PMT A 채널 파형 일그러짐 06-14 19:41~)가 표준 선택의 IBD 효율을 16~19 % 깎고 있었다 · 기대 관측 IBD 3~7 MeV 0.280 /일 · X1 효율 0.988 · 3~5.9 MeV 긴 성분은 순서가 있는 쌍
- ✅ **10 단계 -- 12-26 §11.260 으로 닫음** : 일그러짐은 M4 내내 일정 · 두 채널 합 PSD 는 망가졌고 PMT B 단독 PSD 는 살아 있다(γ 손실 2.7 % 에 다중 중성자 prompt 47 %, 합 t20 은 2.0 % 에 12.2 %) · ch0 국소 기준선 표식이 em1 대용보다 낫다 · DRAM 미정렬 4 런 영향 안 보임. 3~5.9 MeV X1 뒤 prompt 는 대부분 γ 꼴이라 PSD 로 더 줄일 것은 수 %. 다음 진단은 사용자 결정 뒤
- **메아리 제거를 선택 기준에 넣을지 (사용자 결정, §11.259)** : 지금 DST 로는 (1.5, 3.0] µs & E2/E1 < 0.6 형, 스키마 3 이후 ch0 국소 기준선. DST 스키마 3 요건 추가 : 채널별 국소 기준선(처음 · 마지막 20 표본 평균) · 채널별 전하 · 채널별 PSD(ch1 t30 = 피크+60 ns 뒤 꼬리 몫) ★ 12-26 10 단계 : ch0 국소 기준선이 메아리 표식으로 em1 대용보다 낫고 채널별 PSD 가 합보다 낫다는 근거 확보(§11.260)
- **9 단계 미해결 (§11.259)** : 3~5.9 MeV 긴 성분의 정체(순서 있는 쌍, 4.44 MeV 봉우리 없음) · 큰 사건 뒤 수 µs 안 진짜 사건의 전하 편향(미측정) · n-H 채널(지연 창 2~400 µs)에서 dt 2~3 µs 메아리가 쌍으로 잡히는지(미측정, 추정) · PMT A 신호 경로 현장 확인(검출기를 다시 쓸 때)
- **굿런 4 개(4237 · 4280 · 4292 · 4294)의 FADC DRAM 미정렬(0/8) -- 10 단계 P6 결과 영향 안 보임(§11.260)** : 4280 · 4292 · 4294 는 이웃 정렬 런과 구별 안 되고 4237 만 작은 차이(시기 효과와 구분 안 됨, 추정). 굿런 유지 권고, 결정은 사용자 ★ 12-27 사용자 결정 : 굿런 유지 (§11.261)
- **10 단계 후속 (§11.260)** : 전하 균형 컷(0.25 ≤ q0/(q0+q1) ≤ 0.75)과 한쪽 PMT 쏠림 single 의 정체(3~5.9 MeV clean single 의 48~66 %) · PSD 로 가른 dt 맞춤 정식 표(다음 진단 후보) · 메아리 가림 정의별 신호 효율 · 검출기를 다시 켜면 계단 뒤 상태에서 AmBe 선원 런(PMT B PSD 의 되튐 기준) · 운영 지표 `psd_mean` · `n_ibd_psd_nlike` 는 두 채널 합 PSD 라는 점 ★ 12-27 사용자 결정 : 추가 진단(PSD 로 가른 dt 맞춤 정식 표 · 전하 균형 컷 · 메아리 가림 정의별 신호 효율)은 진행하지 않는다. 검출기를 다시 켤 때의 항목은 그대로 (§11.261)
- **X1 채택 여부 · prompt 창 위 끝 5.9(또는 5) MeV · 긴 성분 원인 (§11.258)** : X1 은 DST 재생성 없이 선택 컷에 넣을 수 있다(사용자 결정). 창 위 끝을 낮추면 기대 IBD 7.0 % 만 잃고 28 µs 꼴 배경의 약 절반이 빠진다. 긴 성분(3~7 MeV 3.7 /일, 1.2~5.9 MeV 17.8 /일)은 X1 로 안 줄고 원인 미해결(표식 상관 몫은 약 1/6)
- **선원 → IBD 옮기기 (§11.257)** : 효율 범위 ×0.70~×1.05(0.301~0.452)를 ±5 % 로 줄이려면 검출기 MC(분석팀) 또는 중심 밖 선원 런(검출기 재가동 필요)
- **7 단계 보고서 마무리 (§11.257, 막지 않음)** : 종합 보고서에 옛 값 두 곳(10 절 3 번 · 6.3 절)과 그림 02 범례 겹침이 남음 · 5 단계 한 지수 자유 τ 를 가능도로 다시 (χ² 쪽이 길게 나옴, 7~12 MeV 21.8 대 20.2 ± 0.9)
- **운영 지표 표의 우발 추정 편향** -- `RenePairing.h` · BuildMetrics 의 off 창(+1000 µs) 우발 추정은 뮤온 veto 아래에서 우발을 덜 센다(k = L_on/L_off, T1 mode 2 에서 n-Gd 1.087 · n-H 1.024, §11.253). 메인 검출기 런 4280~4379 의 표 값이 해당(n-H 는 크게). off 쌍에 같은 veto 조건을 거는 수정은 코드 갈래 + 표 의미 변경이라 사용자 결정. 분석 코드(Step3/Step4)에도 같은 방식 -- 분석팀에 알릴지도 사용자 결정 ★ 4 단계 실측 : n-H 상관 율이 약 2.3 배(889 대 2,046 /일), 고치는 방법 후보 = 가상 prompt + 고립 보정(§11.254)
- **DST 스키마 3 제안** -- veto S_ADC 합 · 켜진 채널 수, q0 · q1 따로, 채널별 포화 폭, PSD 를 T_Sat 에도 (72 런 워커 4 로 약 11 h 추정, 상한 묶음 안에서, §11.253) ★ 12-26 요건 추가 : 표식 뒤 150 µs 안 타겟 사건을 표식을 달아 남겨 multiplicity 가 보게 하기(가림 제거, §11.258)
- **DAQ_runsummary 시트의 줄 순서** -- 12-25 발행에서 빛샘 런 5 개(4408 4414 4417 4421 4422)가 4477 과 4478 사이에 붙었다(append-only, 값은 맞음, 정렬은 사용자 판단, §11.251 이어서)
- **메인 분석 6 단계 입력** -- 호기 출력 기록(`/Data_ssd/LOG/reactor-power/reactor_power.tsv`)은 2026-09-15 19:25 부터다. 06-14 ~ 09-15 구간의 호기별 출력 이력은 KHNP 자료에서 따로 구해야 한다
- **12-08 HV 시험 후속 (§11.248)** : `hvctl`(`/Data_ssd/LOG/hv-20261208/`, 저장소 밖) 을 저장소로 옮길지(`scripts/pdu-power.sh` 처럼 안전 게이트 + 시험, 사용자 결정) · 판 7 PMT 33 쪽 차광(현장) · 동굴용 '비트 꺼짐 S_ADC>50' 비율 상시 감시(빛샘 지표) 여부
- **4474 DST·metrics 재계산 · 시트 Y2026B 4474 PRD(GB) 0.1 -> 약 0.25 (2026-12-08, §11.247)** : 재병합 뒤 캐시는 치웠으나 재계산이 위 결정에 막혀 있다
- **저계수율(동굴) 후처리 후속 (2026-12-04, §11.245)** : postrun 의 수집 중 게이트는 2026-12-04 부터 phase=ended + daq/tcb/merger 생존을 본다(runcheck 는 그대로 run= 만). `runcheck --fix` 는 믿을 carry 가 없으면(rc 3) (n−1,0,0) 으로 merge 한다(§11.68 의 '모르면 손대지 않는다' 에서 바뀜, 뒤처진 포인터라 안전). 런 시작 누수(4472 sub 0 의 52 사건)·파일 끝 carry 1 사건 누락은 매크로 쪽, CUPDAQ SADC 읽기 잠 상한은 사용자 결정. 4470·4472·4473 은 12-04 폐기(케이블 문제)라 재생본 교체는 무의미. 관찰(12-04 23:5x) : ① 런이 끝난 뒤에 띄운 `postrun --follow` 는 그 런을 처리하지 않는다(follow_loop 의 cur 가 비어 heartbeat 정지 분기에서 무처리) ② lag 동안 20 초마다 '재개 지점 탐색 완료 -> subrun -N' 음수 표시 ③ 서브런 0 merge 매크로 문제(4474 sub 0 PRD 0 / FADC 76, 4472 sub 0 의 52 사건과 같은 계열)
- **12-01 정지 때 찾은 작은 것 넷 (§11.244)** : ① dataflow 잠금 `/tmp/.dataflow.1001.lock` 을 systemd-tmpfiles(10 일)가 지워 두 번째 dataflow 를 못 막는다(추정) -> `/run/user/<uid>` 나 `/Data_ssd/LOG` 로 ② `backup_raw_then_prd.sh` 의 `rc=$?` 가 `$(date)` 뒤라 늘 0 -> rc 를 변수에 먼저 받기 ③ 저장소 서버 시계 +3 분 29 초 (NTP 없음 추정) ④ chainwatch `--status` 의 '감시자 없음' 줄이 gate off 때 'chain_sup_restart_manual=0' 이라 찍는다 (값 1, 문구만)
- **faultwatch / 동굴 후속 (12-08 저녁, §11.248)** : ① early 를 율 대신 early/n45 비(정상 0.12, 경고 ~0.2, 알람 ~0.3)로 판정 -- 코드 변경(code-engineer) ② run 4479 미상 +1.6 Hz(판 8·12·13 이 안 낀 n=4,5 11.93 -> 13.53 Hz, 오르는 중) 원인 ③ PMT 23·21 비트 비율(0.742 · 0.881)을 4479 더 쌓아 재확인 ④ 정식 동굴 MPV 를 4479 하루로 재측정 후 스택 컷 갱신 ⑤ `mail_auth_alarm`(기본 0)을 켤지
- **메일 발송 실패가 4 일간 조용했다 (§11.243 이어서)** — `netsync` smtp 검사를 EHLO·STARTTLS·AUTH(보내지 않음)까지로, 큐의 가장 오래된 메일이 N 시간을 넘으면 메일 말고 다른 길(알람·chainwatch `--status` ★)로 알리기 ★ 12-08 : `send_mail.py` 의 535 -> rc 5 오분류는 ✅ 21:28 해결 (rc 4 + 큐 유지 + 30 분 재시도, §11.248). 남은 것 : netsync smtp 검사를 AUTH 직전까지로 · 큐 최고령 알림
- ~~**`usb-recover.sh` 의 진단이 TCB 고장을 못 잡는다.** `FADCDAQ`·`SADCDAQ` 로그만
  훑고(`usb-recover.sh:148,152`), 오류 패턴도 `LIBUSB_ERROR_IO`·`read error` 계열
  뿐이라 `USB3TCBWrite: write error:LIBUSB_ERROR_TIMEOUT` 과 한 글자도 안 겹친다.
  실측 : 오류 43건짜리 로그를 0건으로 센다 (§11.120). **둘 다 고쳐야 잡힌다**~~
  **2026-11-05 해결 (§11.228)** -- TCB 로그 포함 · 런 번호로 RAW_log 까지 탐색 · LIBUSB_ERROR_ 전부·`open falied`·`Fail to align`·`no module linked` 패턴
- **`badrun.sh` 가 SADC entries 0 인 꼬리 서브런을 못 잡는다.** 열리기만 하면 `gap` 으로 분류해 영영 미완결로 둔다 (run 4392 00962, §11.220). 'SADC entries 0' 을 bad_raw 로 치는 보강이 필요하다
- **시트 그리드 확장 후속 넷** (2026-10-17 code-reviewer, 막지 않음, §11.220) : ① `sheetlog-auto.sh` 가 성공을 출력의
  '기록함' 으로만 보고 python 종료코드가 `$( | grep )` 에 묻혀 새 exit 3(되대조 어긋남)이 [OK] 로 읽힌다 -> 출력에 '확인 필요' 가
  있으면 실패 처리. ② `rebuild_backup_sheet.py` 의 `batch_clear A{n+2}:Z{old_n+5}` 가 꽉 찬 탭에서 행이 줄면 그리드를 넘을 수 있다 ->
  끝 행을 `min(old_n+5, ws.row_count)` 로. ③ 추가 경로에 '쓰기 전 시트 전체 백업'(§11.5 규칙 4)이 원래부터 없다. ④ 되대조의 Run 비교를 숫자 비교로
- **journald 를 영속으로** (`/etc/systemd/journald.conf` `Storage=persistent`, root) — 지금은 휘발성이라 비정상 종료(정전 등) 직전 로그가 없다 (§11.225) ★ 12-14 `harden2-root.sh` 5 번으로 준비(사용자 실행 대기, §11.249)
- **harden2-root.sh 적용 (사용자, 12-14)** : 04:04 `--apply all` 로 1·2·4·5 적용, 3 번(방화벽)은 NM/firewalld 존 불일치로 안전하게 멈춤 -> 고친 판으로 `--apply 3 4 --lock sklee` 재실행 대기. 적용 뒤 확인 넷 -- ① `fail2ban-regex` 가 sshd-session 줄을 맞추는지 ✅(200/200) ② NM "프로파일 1" 의 zone(hvnet) · interface-name (프로파일은 맞고 런타임 존이 public -- 재실행에서) ③ `ss -K` 전후 GECO 바깥 소켓 (재실행 뒤) ④ GECO 화면 HV 전압·전류 평소 값 (사용자). 열린 구멍 가~바 전체는 §11.249 (마 = 남의 키는 12-14 해소) ★ 12-14 04:50 재실행(`--apply 3 4 --lock sklee`) 결과 : ② ✅ 프로파일 zone hvnet · interface-name 고정, 런타임 hvnet(`nmcli device modify` 로 적용) ③ ✅ `ss -K` 전 16 -> 후 바깥 0 · 크레이트 1, 경희대 프로브 4527~4530 닫힘 · 50022 열림 ④ GECO 화면 HV 값은 사용자 확인 대기. sklee 잠금 완료(§11.249 이어서 04:50)
- **ssh 키 전용 전환 (harden2 6 번)** : ojk 가 키를 넣은 뒤 (12-14, §11.249)
- **minerwatch 알려진 한계 (12-14, §11.249)** : 채굴 문자열 앞 16 MB만 · 같은 초 커서 뒤 줄 · 강 메일 실패 뒤 재시도 · 공백 든 경로의 명령줄 규칙 · 0700 디렉터리 안 · LD_PRELOAD/python 으로 읽는 .so 는 '실행 중' 으로 안 봄 · IPv6(`::1`) 은 기준선에 `frontend :` 로 적힘(대역 키가 ':') · 세션 자신의 확인용 ssh 로그인도 `[보안·참고]` 참고 메일을 낸다(12-14 04:20)
- **monitor-daily 시험의 `[FN] 줄` 문구가 낡았다** (8.5-12 → 8.5-10) — 실패 1 건, 기능 문제 아님 (§11.222)
- **n-H 창 후보 −956 /day 검토** — fn_norm_mode 2 를 n-H 에도 쓴 결과로 추정, 별도 검토 필요 (§11.222)
- **뮤온 뒤 τ≈2 ms 성분(111 /day, 3~6 MeV, 역방향 없음) 원인** — 포화/비포화 뮤온으로 가르면 판별 가능 (§11.222)
- **4d 의 ¹²B 는 넣지 않기로** (사용자 결정 10-19). 3.1σ 징후·IBD 영향 없음 (§11.222)
- ~~**chainwatch `check_rate_high`·`check_rate_low` 가 heartbeat 의 `ar=`(누적 평균)을 읽는다 → `sr=`(순간) 기준으로.**~~ **2026-11-05 해결 (§11.228)** -- `sr=` 기준(없으면 `ar=`) + rate_high 때 감시자 SIGUSR1, 감시자 자신도 `sr` 30000 연속 3 회면 마감. (11-03 run 4423 사건 기록은 §11.227.)
- **manual 재기동 후속 (2026-11-05 리뷰 2 라운드 참고, 막지 않음, §11.228)** : ⓐ 하루 상한 뒤 1 시간 안 회차에 'supervisor_down 해소됨' 로그 한 줄 ⓑ `drill_hold_set` 이 printf 실패해도 '만들었다' 로그 (`&& { HOLD_MINE=1; log; }` 로) ⓒ 드릴이 만든 hold 를 사람이 touch 하면 `drill_hold_rm` 이 지울 수 있음(mtime 비교)
- **자율 복구 후속 (2026-11-05 리뷰, 막지 않음, §11.228)** : ① standby 판정 창 900 s 대 운영 `chain_sup_standby_max_age` 1800 의 정합 ② hardware standby 에서 recover 0 으로 재개할 때 restart 메일 ③ 감시자 `pendingRecov` ④ F-4 `backup_pending`(/data 부족 시 /scratch 로 먼저 보내고 백업 보류 목록, 설계 메모뿐 코드 없음) ⑤ 드릴 시험 런 onlbit 범위 상한(hi) ⑥ badrun 만 있는 런은 경희대로 안 감 ⑦ `.sup` 형식이 chainwatch 가 읽는 형식과 실물에서 맞는지 확인 ⑧ 전원 단계 실물·netsync 첫 회차·드릴 전체는 아직 실행 못 함
- **rcterm 에 `--no-quiet` 가 없다.** 감시자가 `--quiet` 를 무조건 붙이므로
  감시자 밑에서는 `PrintScreen()` 을 켤 수 없다. 지금은 `scripts/rcmon.sh` 로
  우회한다. 제대로 고치려면 감시자가 rcterm 출력을 **별도 pty/tmux pane 으로**
  보내야 한다. 단순히 `--no-quiet` 만 추가하면 화면 지우기가 감시자 로그를
  덮는 원래 문제가 되살아난다
- **TERM 마감 런의 꼬리 서브런을 `badrun.sh` 가 자동 분류하도록.** 두 모양 — (a) SADC 0 사건(run 4392) (b) 직전 merge 의 carry 가 존재하지 않는 다음 SADC 파일을 가리킴(run 4396, §11.222). 지금은 사람이 merge 로그를 읽고 `--quarantine` 한다

- **dqwatch · 감시의 감시 후속 (12-27, 막지 않음, §11.262)** : ① `s_tag_med` 허용폭(Type B, 표본 26~55 건 · 두 봉우리라 창마다 흔들림) ② 기준선 지표(`f_base` 등)만 따로 승인하는 `--part` (지금 `--part fadc` 는 파형 기준까지 한 런으로 바꾼다, FADC 기준은 6 개월 전 run 4230) ③ `--status` 의 "기준·표본 없음" 문구(따라잡는 도중에 맞지 않음) ④ 깜빡이는 열쇠 접기(묶음 1 서브런 설정에서 하루 9~16 통) · 런 끝 꼬리 묶음 · events.pending 상한 · 따라잡기 회차의 6 시간 재알림 ⑤ 잠정 기준이 이상 상태에서 잡혔는지 표시 · 요약의 '판정 못 함' 줄 묶기 ⑥ `s_ineff` · `s_tag_med` 알림에 짝 PMT 비트율 싣기(짝이 잡음이면 엉뚱한 PMT 가 가리켜짐, §11.262 ⑥) ⑦ 판 사이 동시율(배열 기하) 지표 = 2 단계(11-29 강풍 틀어짐은 못 잡는다) ⑧ 사이 상태(꼬리 몫 +0.01~0.03)는 WARN 까지만 ⑨ PC 밖에서 보는 장치(구글 시트 + Apps Script, 사용자 계정 승인 필요 — PC 꺼짐 · 망 단절 · 메일 고장을 한꺼번에 덮음, 제안서 `/Data_ssd/LOG/harness/20261227_orchestrator_external-liveness-proposal.md`) ⑩ 설정 파일이 달라졌다는 것 자체를 그 자리에서 알리지 않음 ⑪ 사건 파일 직후 · 상태 저장 직전에 죽으면 같은 알림이 한 번 더, 표 줄이 빠질 수 있음 ⑫ 동굴은 FADC 에 pulse 가 없어 파형 지표는 판정 못 함(다시 연결하는 순간 run 4230 기준으로 판정)
- **(배포 전 갈래의 열린 항목, 막지 않음, §11.263)** 새 규칙 : 누적 3 창 규칙에 시간 상한 없음(OK 창도 6 시간 공백도 없으면 47 시간에 걸친 ALARM 3 개로 선언) · 깜빡이는 열쇠에서 닫혔다 다시 선언(야외 PMT 17 1 번 → 3 번) · 멈춘 지 10 분 안의 손 재시작은 '개입 뒤 첫 런' 으로 안 잡힘 · 06-14 16:04 둘째 일그러짐이 따로 선언되지 않음 · 천천히 변하는 값(PMT 11 −17 % 류)을 보는 지표 없음(판 사이 동시율 등 배열 기하 지표, 위 ⑦ 과 같은 것) · 6 월 시기 S 기준 변형 미실행 · 1 차 진단 : 매달린 /scratch 에서 증거가 비어도 Claude 호출 · 죽지 않는 매달림이면 조용히 멎음 · 시간 초과 때 TERM 을 무시하는 손자 프로세스 · `#triage_events` 예시에 일부 사건 빠짐. 그리고 PMT 11 현장 확인(HV `#11-11` 기록 · 베이스 · 단자 · 케이블 · 광결합).
- **(통합 검토 2 라운드 · 사전 연습에서, 배포 뒤 고칠 것, 막지 않음, §11.263 이어서)** 상태 화면의 공통 기준 줄에 '확정' 표시 없음(설정별 줄에는 있음) · 일그러진 사건 몫 '판정 못 함' 사유 문구가 기준이 있는 ch0 · ch1 에도 '기준·표본 없음' · 운용 문서에 6 시간 대체 규칙 한 줄(직전 런에 첫 판정 시각이 없으면 개입 창은 이번 런 시작 6 시간 전부터) · 강제 다시 뽑기 옵션(옛 지문을 손으로 옮기지 않아도 되게) · 기준선 지표(`f_base` 등)만 따로 승인하는 `--part` 는 통합 판에도 없음(위 dqwatch 후속 ②).

- **(12-28 저녁 후속, 막지 않음, §11.264 이어서)** `heartbeat_watch.gs` 에서 `setup` 을 첫 함수로 옮기거나 `decide` 를 인자 없이 부르면 한글 안내를 내게(사용자의 재붙여넣기가 따른다) · 1 차 진단 플레이북에 '부터 시각은 감시 시작 시각일 수 있다' 한 줄.
- **(12-28 배포 뒤 후속, 막지 않음, §11.264)** 상태 화면 공통 기준 줄의 '확정' 표시 · f_dist '판정 못 함' 사유 문구 · `qa_t` 첫 배포 공백 메우기 · `daq-notify.sh --dry-run` 이 알림 로그에 event 줄을 남김 · `--no-mail` 시험 호출도 1 차 진단 중복 막기 줄을 남김 · triage 플레이북에 SADC 1,024 사건 묶음 읽기 사실 + dq 사건 규칙 · extwatch 검토 참고(알림 시간 초과 때 자식 메일러 · 하루 상한에 걸린 소식 없음 재알림 · 잠금 폴더 못 만드는 회차의 무로그 · 멈춤 사유의 사람 이름) · `tests/extwatch.test.sh` 의 HOME 격리 · 강제 다시 뽑기 옵션 · 기준선만 따로 승인하는 `--part`. (위 통합 검토 항목 중 6 시간 대체 규칙 한 줄은 `docs/DQWATCH.md` §4 에 들어갔다.)

- **PMT 33 잔여 (12-28 재체결 뒤 `s_off50` 0.12, 기준 0.048)** : 케이블 반대쪽 끝 재확인 또는 케이블 교체(다음 현장 방문, 사용자 판단) · 12-09 재체결 4 일 뒤 재발한 이력 (§11.265) ★ 12-29 새벽 0.23 안팎으로 다시 오름 (§11.265 이어서)

### 작업 7 — 실 하드웨어 검증 (사용자와 함께)
```
① install/bin/rcterm --params config/rcterm.params --dry-run
② rcterm --max-runs 1 --run-length 0.05        (단일 단축 런)
③ rcsupervisor --run-length 0.0833 --margin 2 --check-period 60 --max-cycles 2
④ tmux new -s daq && rcsupervisor --params config/rcsupervisor.params
```

## 7. rc.py 원본 버그 7종 (rcterm에서 수정됨 — 회귀시키지 말 것)

1. `SplitTimeConfig.setText(self.SplitTime)` — int 전달 → `TypeError`
2. AMOREADC 존재 시 부팅 순서 붕괴 (§5.1)
3. `MERGER`가 MADC로 오분류 (§5.2)
4. 기존 `rcterm.py`는 **실행 자체가 불가** — 존재하지 않는
   `onlutils.send_message()` / `onlconsts.kSOFTWARE_VER` 호출,
   `executenulldaq.sh` 실행, split time 미전달
5. 주석 `# WJ: [s] -> [m]`이 코드(`SplitTime * 60`, 분→초)와 반대
6. `$RAWDATA_DIR/LOG` 미생성 → DAQ 조용히 사망 (§3 숨은 함정)
7. `test_wj_merger.config`의 `MERGER` 포트가 **22(SSH)** 이고 이름에 ADC 종류 없음
   → 머저 쓰기 전에 `FADCMERGER`/`SADCMERGER`로 개명 + 포트 수정 필요

## 8. 작업 규칙 (Claude Code 준수 사항)

- **DAQ가 실행 중인 운영 디렉터리에서 소스를 수정하지 말 것.** 별도 클론에서
  수정·빌드·커밋하고, 운영 디렉터리는 `git pull`만 한다.
- 하드웨어를 건드리는 실행은 **반드시 `--dry-run`으로 먼저** 확인하고,
  실제 실행은 사용자 승인 후에만.
- `pkill`, `killall`, `kill -9`를 임의로 실행하지 말 것. 실행 중 DAQ가 죽으면
  데이터 파일이 손상된다. 필요하면 `scripts/killdaq.sh`를 사용자에게 안내할 것.
- **★ 파일 이동은 언제나 rsync 다. `mv` 를 쓰지 않는다.** (2026-08-19 사용자 지침,
  영구) 복사 -> **체크섬 대조** -> 통과한 것만 원본 삭제. 이 순서를 바꾸지 말 것.
  근거 : 옮기는 것이 되돌릴 수 없는 데이터이고, `/scratch` 가 100 Mb 링크에
  붙어 있어(§11.12) 전송이 길고 끊기기 쉽다. **개수만 맞추는 것으로는 부족하다** —
  예전에 끊긴 전송의 잔재를 성공으로 오인한다.
  ```
  전송   rsync -a --partial-dir=.rsync-partial      (--remove-source-files 금지)
  대조   rsync -c -n -i   -> '>f' / '<f' / '*deleting' 줄이 0 이어야 한다
  삭제   대조를 통과한 뒤에만
  ```
  같은 파일시스템 안의 **이름 바꾸기**(`mv -T stage dst`)는 예외다. 자료가
  움직이지 않는 원자적 연산이고, 스테이징을 제자리에 끼우는 데 필요하다.
- 프로토콜 상수(§3)와 설계 판단(§5)은 근거가 있다. 바꾸려면 먼저 이유를 설명할 것.
- **★ 도는 스크립트 위에 덮어쓰지 말 것 — 저장소 서버 배포는 임시 이름 + `mv`.** `scp a store:b` 는 b 를 제자리에서
  덮어써 inode 가 같다. 세션이 그 파일을 붙들고 있으면 루프 밖 최상위 코드가 어긋난 바이트를 읽는다 (§11.185).
  ```
  scp scripts/storage-backup.sh store:/home/frontend/data_backup_simple_code9.sh.new
  ssh store 'chmod +x …code9.sh.new && mv -f …code9.sh.new …code9.sh'     # rename = 새 inode, 도는 세션은 옛 것을 계속 붙든다
  ```
- **★ 메일 정책 (2026-09-09 사용자 지침, 영구).** 수집에 문제가 생기거나, 해결돼 다시 정상
  가동할 때는 **상황을 파악해 메일링리스트(전문가 목록) + 책임자**에게 보낸다. 정상적인 런 교체는
  **책임자에게만.** 자동은 §11.172 대로 돌고 있고, 세션에서 손으로 보낼 때는
  `tools/notify/send_mail.py --params config/notify.params --to both|routine --subject ... --body-file ...`
  (제목 접두어 `[RENE DAQ]` 는 스크립트가 붙인다). 본문에 원인·조치·현재 상태·남은 것을 적는다.
- **★ 경희대(khu) 서버는 관리자가 따로 있는 남의 서버다 (2026-09-29 사용자 지침, 영구).** 거기 데이터를 **절대 임의로 삭제·이동·정리하지 않는다** —
  용량이 차도 마찬가지. 필요하면 먼저 무엇을 얼마나 지울지 보고해 **사용자 승인**을 받고, 승인 뒤에도 우리 계정(renecomm) 파일만 `--dry-run` 으로 보인 뒤에.
- **★ 이 PC 에서 무거운 계산은 반드시 메모리 상한을 건 scope 안에서 (2026-12-25, 영구).** 큰 DST 여러 개 · 워커 여러 개 · 사건 목록을 메모리에 올리는 것이 해당한다.
  ```
  systemd-run --user --scope -q -p MemoryMax=<N>G -p MemorySwapMax=0 -- nice -n 15 <배치>     # 배치 전체를 한 scope, 기본 24~48 G
  ```
  큰 런은 서브런 묶음으로 나눠 읽고, 워커는 2 개부터, 가장 큰 런 하나로 최대 메모리(scope 의 memory.peak)를 먼저 잰 뒤 늘린다.
  이유 : 수집(daq · tcb · rcsupervisor)이 Claude 세션과 같은 cgroup 에 있어 상한 없는 계산 하나가 수집을 끊는다(2026-12-25 run 4498, 87~137 GB 짜리 root.exe 가 OOM 10 회, §11.252). 상한 안에서는 그 배치만 죽는다(실측 0.09 s).
- **★ 검토 · 시험 · 재현의 실행은 격리된 사본에서, 바깥으로 나가는 끝(알람 · 메일 · 시트 · crontab)을 기록기로 바꾼 뒤에만 (2026-12-27, 영구).** 가짜를 넘길 때는 그 스크립트의 실제 옵션 이름을 소스에서 확인하고 첫 실행에서 가짜가 불렸는지 기록으로 본 뒤 다음으로, 기록기는 `--dry-run` · `--status` 를 원본으로 넘긴다. 운영 표식 `/Data/LOG/ops-repo.path` 은 마지막 그물일 뿐이다. 근거 : 05:04 검토 probe 가 실험실 알람을 실제로 울림(§11.262 ⑧).
- 커밋 메시지는 기존 스타일을 따를 것(`docs:`, `fix:`, 영문, 명령형).
- 검증하지 않은 것을 "검증했다"고 쓰지 말 것. 이 문서의 ✅/⚠️ 구분을 유지하라.

## 9. 디버그 플레이북

```
1. install/bin/rcterm --help                 바이너리 정상?
2. rcterm --params ... --dry-run              명령 조립 정상?
3. dry-run 출력의 executedaq.sh 한 줄을 손으로 실행
4. ls -la $RAWDATA_DIR/LOG/                   DAQ 로그 생겼나?
5. cat $RAWDATA_DIR/LOG/TCB_*.log             TCB 살아있나?
6. ss -ltnp | grep 7809                       TCB listen 중인가?
7. rcterm 실전 1회 (--max-runs 1 --run-length 0.05)
8. rcsupervisor 2사이클 단축 테스트
9. 24h 로테이션 1회전 관찰
```

## 10. 운용 주의점

- **heartbeat 경로는 `rcterm.params`와 `rcsupervisor.params`에서 반드시 동일.**
  다르면 감시자가 영원히 stale로 보고 무한 재시작한다.
- **★ 로그·heartbeat 는 `rawdatadir` 밑이 아니다.** 이 사이트는 갈라져 있다 —
  RAW 는 `/Data_ssd`, heartbeat·로그는 **`/Data/LOG/`**
  (`rcterm.hb` · `rcterm.log` · `rcsupervisor.log`). `/Data_ssd/LOG/` 에는 DAQ
  자신의 로그(`TCB_*.log` 등)와 운용 스크립트 로그만 있다. 상태를 볼 때
  `/Data_ssd/LOG/rcterm.hb` 를 찾으면 없다(2026-08-19 에 한 번 헛짚었다).
- 배경/지리드 런처럼 이벤트가 드문 측정은 `--stall-grace`를 크게 하거나
  `--no-stall-check`. 안 그러면 정상 런을 이상으로 판정해 재시작한다.
- 장시간 운용은 `tmux` 또는 `nohup ... --quiet &`.
- Ctrl-C/SIGTERM 시 현재 런을 정상 종료하고 DB 기록 후 종료한다.
- **감시자가 `FATAL too many consecutive failures` 로 포기했으면 하드웨어를 의심할 것.**
  같은 노드가 같은 오류로 5번 연속 실패한 것이므로 재기동만 해서는 또 5개를 태운다.
  FADC USB 보드가 걸린 사례와 복구 절차는 §11.49~11.51.
  **2026-08-20 부터는 감시자가 포기하기 전에 `scripts/usb-recover.sh` 를 스스로
  부른다**(§11.55). 그래도 안 되면 알람이 울리고 전문가에게 메일이 간다.
  **2026-11-05 부터 감시자는 포기해도 종료하지 않고 standby(`rcterm.hb.sup`, 60 분마다 재시도)로 남고, 그 전에 USB 서명이 첫 실패부터
  보이면 조기 recover, recover 는 usbreset 2 회·전원 재투입(PDU, 6 h 에 2 회)까지 한다**(§11.228). standby 인지는 `chainwatch.sh --status` 로 본다.
- **★ 수동 작업 중 자동 재기동을 멈추려면 `touch /Data_ssd/LOG/chainwatch.hold`, 끝나면 rm** (2026-11-05, chainwatch 의 감시자·postrun·dataflow pane 자동 재기동만 멈춘다. 알림은 그대로, §11.228).
- **★★ 수집은 언제나 돌아야 한다 (2026-11-05 사용자 지시, 영구).** `chain_sup_restart_manual=1` 이라 사람이 TERM 으로 세운 감시자도 chainwatch 가 30 분 뒤 다시 띄운다. **감시자를 TERM 하는 손 작업(usbreset·NOTICE·PDU·문턱 변경·예약 정지)은 먼저 `touch chainwatch.hold`, 재기동 뒤 `rm`.** 세워 둘 때는 hold 를 남긴다. `--max-cycles`·`--dry-run` 으로 스스로 끝난 감시자(시험 런)는 되살리지 않는다. 11-05 12:00 예약 정지 뒤 10 시간을 놀린 것이 계기다 (§11.228 이어서).
- **감시자 기동 로그에서 `notify=` 줄을 확인할 것.** `(off)` 면 알람·메일이
  꺼진 채로 뜬 것이다. 설정을 안 고쳐 조용히 꺼져 있는 것이 가장 위험하다.
- **알람이 울리면** `scripts/daq-alarm.sh --status` 로 사유를 보고,
  조치한 뒤 `--silence` 로 끈다. 끄는 것과 고치는 것은 다르다.
- **postrun 의 `[FAIL] Producing FAILED (0초)` 는 데이터 문제가 아니다.**
  0초짜리 실패는 로그 파일을 못 열어 ROOT 매크로가 아예 안 돈 것이다 (§11.52).
  이 경우 PRD 가 조용히 하나 빈다. 런 끝에 FADC 개수와 PRD 개수를 대조할 것.
- **런이 비정상 종료했으면 `scripts/badrun.sh --scan` 을 돌릴 것.** 못 쓰는 원시
  파일을 `<런>/badrun/` 으로 격리해야 그 런이 자동 이동 대상이 된다(§5.9).
  격리 전까지는 `/Data_ssd` 에 붙박이로 남아 용량을 먹는다. 무엇이 문제였는지는
  `/Data_ssd/LOG/badrun_list.txt` (사본 `docs/BADRUNS.md`) 하나만 보면 된다.
- **`badrun.sh --scan` 에 `--run`/`--from` 을 주고 `--update-list` 를 함께 쓰면
  예전에는 목록이 그 몇 줄로 줄었다.** 2026-08-22 에 고쳐서 이제는 병합한다
  (§11.87). 정본이 상하면 `docs/BADRUNS.md` 의 코드 울타리 안이 그대로 사본이다.
- **★ 0초 만에 실패하면 데이터가 아니라 `/scratch/LOG` 를 의심할 것.** 그 이름의
  로그를 만들 수 있는지 `date > <로그경로>` 로 시험하라. EIO 면 깨진 dirent 이고
  매크로는 아예 실행되지 않은 것이다. merge·production 둘 다 이렇게 죽는다 (§11.68).
- **백업이 `원격 개수 부족` 으로 실패하면 괄호 안의 개수 자리를 볼 것.**
  `( / 8)` 처럼 **비어 있으면 데이터 문제가 아니라 일시적인 ssh 끊김**이다.
  2026-08-22 에 재시도를 넣어 고쳤으므로(§11.81) 이제는 다섯 번 붙어 본 뒤에만
  포기하고, 그때는 '원격 개수를 확인하지 못했다' 로 따로 낸다.
- **비정상 종료 런의 꼬리 서브런은 tailfinish 가 5 분 안에 자동 마감한다** (`chain_tailfinish = 1` — 2026-12-04 부터 0, §11.245 — chainwatch 회차에서). 상태는 `scripts/tailfinish.sh --status` (§11.229). 드릴 중에는 `/Data_ssd/LOG/drill.active` 플래그가 있어 메일은 책임자만, 시트·websummary 는 건너뛴다.
- **★ 동굴에서 계수율이 수십 배 오르고 n=2 같은 판 짝이 넘치면 보드 재초기화로 풀렸다** (12-06 : NOTICE_CODE_RUN.sh + usbreset, 확인 런에서 `is aligned` 8 줄 확인 -- 이번엔 usbreset 3 회째에 DRAM 정렬, PDU 전원 재투입 불필요) -- **런 교체(설정 재기록 · pedestal 재측정)만으로는 안 풀렸다** (§11.246). 12-08 22:3x 에도 NOTICE + usbreset 2 회 뒤 DRAM 0/8, 3 회째 8/8 (§11.248).
- **★ minerwatch 메일은 제목으로 가른다** (12-14 개정, §11.249) : `[보안]` = 강(확인 필요) · `[보안·참고]` = 약(채굴기 아님, 새 경로일 때 한 번) · `… 징후 재발` = 정리 뒤 되살아남. 상태 `scripts/minerwatch.sh --status`.
- **★ 채굴기 신고가 오면 볼 순서** : `minerwatch.sh --status` → 부하·`ps` → pcp 기록(`/var/log/pcp/pmlogger/rocky9`, `pmrep -a <날짜> kernel.all.load`)으로 과거 부하 → journal(frontend 가 읽는다)의 ssh Accepted → `/var/log/secure*` 는 root (§11.249).
- **★ 장비 망 어댑터(HV 등)를 public 존에 두지 말 것** -- GECO 포트 4527 이 인터넷에 열려 있었다(§11.249). 차단은 harden2 3 번. ★ 12-14 04:50 hvnet 존으로 분리 완료(크레이트 192.168.0.39 -> 4527-4530 만 허용, public 에서 4527 제거, 경희대 프로브로 닫힘 확인).
- **★ (harden2 적용 뒤) `firewall-cmd --reload` 를 하면 fail2ban 차단이 지워진다** -- 뒤에 `systemctl restart fail2ban`.
- **★ NM 이 관리하는 어댑터의 firewalld 존은 프로파일(`nmcli … connection.zone` · `firewall-cmd --permanent --change-interface`)만 바꿔서는 런타임이 안 바뀔 수 있다** (12-14 04:04, §11.249) -- `nmcli device modify <if> connection.zone <존>` 으로 적용 중인 설정을 고치고, reload 뒤에도 `firewall-cmd --get-zone-of-interface=<if>` 가 그대로인지 볼 것. 진단 `busctl call org.freedesktop.NetworkManager <장치 경로> org.freedesktop.NetworkManager.Device GetAppliedConnection u 0`.
- **★ fail2ban '10 분 5 번' 은 주소를 흩어서 두드리는 비밀번호 대입의 18 % 만 막는다** (12-01~14 로그 시뮬레이션, §11.249) -- 실질 방어는 `AllowUsers` + `PermitRootLogin no`(명단 밖 이름 99.99 %). 규칙을 바꾸기 전에 journal 로 시뮬레이션해 볼 것.
- **★ 트리거 고장 재발은 `scripts/faultwatch.sh` 가 10 분 묶음으로 본다** (`--status`). `trigger_fault` 메일이 오면 재초기화 전에 TCB·SADC 레지스터와 `--status` 를 남기고 usbreset 만 → NOTICE 만 순으로 좁힌다. m4 에서 early ~1.5 Hz 는 정상이다 (n=4,5 의 약 12 %). ★ 12-08 21:23 PMT 10·23·21 단자 수리 뒤 late 지표의 지연 채널 제외는 해제했고(`faultwatch_skip_channels` 비움, `faultwatch_late_ns` 648 그대로) early 문턱은 잠정 `faultwatch_early_hz = 4:4.2:8.5 6:0.05:0.2` 다 (n=4,5 가 14 -> 21 Hz 가 되어 기본 `4:2.5:5` 에서 WARN, early/n45 비 0.12 는 그대로) -- 하루 자료로 다시 볼 것 (§11.248). cron 은 운영 디렉터리에서 `--install-cron` (작업 클론에서는 거부).
- **★ flock 을 쥔 스크립트가 알람·메일을 띄우면 그 자식이 잠금 fd 를 물려받아 다음 회차를 막는다** (12-25 faultwatch 9 시간 50 분 정지, §11.251). 이제 `daq-alarm.sh` 가 0·1·2·255 밖 fd 를 스스로 닫고, 호출하는 쪽에도 `9>&-` 가 있다. 그래도 회차가 안 도는 것 같으면 `fuser -v <잠금 파일>` 로 보유자를 볼 것.
- **★ `faultwatch.sh --status` 에 "30 분 넘게 회차가 없다" 가 보이면 잠금이나 cron 을 의심할 것** (잠금에 30 분 막히면 `faultwatch_stuck` 메일 한 통, 책임자만). 12-25 에는 이 줄이 사고를 잡았다.
- **★ 무거운 계산(분석 배치)은 상한 scope 로** -- `systemd-run --user --scope -q -p MemoryMax=24G -p MemorySwapMax=0 -- nice -n 15 <배치>` (§8, §11.252). 안 걸면 이 세션과 같은 cgroup 의 수집이 OOM 으로 끊긴다.
- **★ rcterm 이 EXIT 없이 죽으면 daq · tcb 는 계속 받다가 감시자가 300 s 뒤 pkill 한다** -> 다음 런은 DRAM 미정렬(`is aligned 0/8`)일 수 있다. 지금은 감시자 DRAM 검사가 닫고 usb-recover 가 푼다(12-25 11:31 실물 첫 완주, 사람 손 없음, §11.252).
- **★ 꼬리 서브런을 격리하면 그 앞 서브런이 부분 PRD 일 수 있다** -- runcheck '완결' 은 개수만 본다(run 4498 sub 629 : 104 / 1,372, 짝 SADC 가 격리된 00630 에 있었다). merge 로그의 verdict 로 확인할 것(§11.252).
- **★ chainwatch `resumed` 는 감시자 DRAM 검사보다 먼저 나갈 수 있다**(11:30 run 4499 오보). DRAM 미정렬로 닫힌 런 뒤의 교체는 `rotate` 로 분류된다. 메일이 와도 첫 DRAM check 줄(부팅 뒤 300 s)을 본 뒤에 판단할 것.
- **★ 뮤온 veto 가 걸린 자료에서 off 창(+1000 µs) 우발 추정은 우발을 덜 센다** (k = L_on/L_off > 1 : T1 mode 2 에서 n-Gd 1.087 · n-H 1.024, T5 는 1.013 · 1.004). 운영 지표 표의 메인 검출기 런(4280~4379) n-H 값과 '문턱 구간 사이 차이' 는 이 편향을 먼저 볼 것 (§11.253).
- **★ 우발을 가상 prompt(시각을 옮긴 prompt)로 추정해도 0.15~0.37 % 과대다** -- 실제 prompt 는 상관된 이웃(2 µs 안 쌍둥이 사건 · 포획)을 달고 다녀 고립 조건에서 빠지는데 무작위 시각은 그렇지 않다. 곁띠 닫힘 비(관측/예측) 또는 실제/가상 고립 몫 비를 곱해 쓸 것. n-H 는 우발이 후보의 98 % 라 상관 율이 9~20 % 달라진다 (§11.254).
- **★ 운영 지표 표 · 분석 Step3/Step4 의 n-H '후보 − 우발' 은 참값의 약 2.3 배다** (off 창 방식이 우발을 2.6~2.8 % 덜 뺀다 : 굿런 72, 동결 틀 M150 옛 3,056.5 /일 대 1,337.6 /일, §11.254). n-Gd 는 1 % 안.
- **★ 가상 prompt 우발은 런별로 규격화할 것** -- 문턱 구간(뮤온율 · veto 율)이 다른 런을 섞은 전역 비는 n-H 상관 율(U150 ③ 2-400)을 889.4 대 816.8 /일로 약 73 /일 낮게 낸다 (§11.255).
- **★ 배치 스크립트의 `echo "$(date) … rc=$?"` 는 늘 0 이다** -- `$(date)` 가 먼저 돌아 `$?` 를 덮는다. rc 를 변수에 먼저 받고, 완결은 출력 표식 · 로그 검사로 볼 것 (§11.244 ② · §11.255).
- **★ n-Gd 상관 쌍의 '28 µs 성분' 은 약 14~15 /일(U150 ③)이고 통계 ±0.9 에 꼴 가정 ±1~3 이 붙는다** -- 기대 IBD(09-11 전 약 0.42 · 뒤 0.345 /일, 효율 0.29 포함 손 계산)의 수십 배라 상관 쌍을 IBD 로 읽지 말 것 (§11.255).
- **★ 선원 태그로 지연 효율을 잴 때 태그 띠가 n-Gd 포획 봉우리(6.5~8 MeV)와 겹치면 태그당 뒤따름이 낮게 나온다** -- 태그를 에너지로 나눠 볼 것(AmBe 4224 : 4~8 MeV 합 0.370 대 깨끗한 4.4~5.2 MeV 0.496, §11.256). ★ 12-26 최종 a = 0.555 ± 0.026 (고원 0.496 · 순도 0.902 · eps_src 0.991, §11.257).
- **★ dt 두 지수 맞춤의 짧은 성분은 맞춤 범위 · 칸 묶음에 달라진다** (3~7 MeV 3.3 대 4.1 /일 : 1 µs 칸 1~100 대 2 µs 묶음 2~100). 히스토를 묶으면 첫 칸이 빠지는지 볼 것(§11.256).
- **★ 칸당 수가 적은 히스토를 맞출 때 칸 분산을 관측 수로 잡지 말 것** -- 아래로 흔들린 칸이 더 큰 무게를 받아 맞춘 합이 칸당 약 −1 개 낮아지고 긴 성분이 낮게 나온다(U150 ③ n-Gd dt 1~100 µs : ALL −1.39 · T5 −4.69 · 10 월 −6.80 /일). 모형 기대 분산 되풀이 가중(IRLS)이나 포아송 가능도로 맞추고 모의 닫힘 · 맞춘 합 = 실제 합 확인 (§11.257).
- **★ 7 단계 최종 기준값 (12-26)** : N_short 15.74 ± 0.89 / 3.75 ± 0.39 /일(1.2~12 / 3~7 MeV, IRLS) · 기대 관측 IBD 0.593 / 0.345 /일(효율 0.430 ± 0.026) · 배수 26.6 / 10.9 -- 위 '14~15 /일' · '0.42 → 0.345' 줄은 5 · 6 단계 값이다 (§11.257). ★ 12-26 §11.259 로 갱신 : 기대 관측 IBD 0.495 / 0.280 /일(메아리 반영), 배수 31.8 / 13.4 (X1 17.9 / 7.1).
- **★ 상관 쌍 중 prompt 5.9 MeV 이상(7.77 /일, 25 %)은 단일 중성자 포획 꼴이 아니다** (한 지수 τ 17~25 µs, 선원 26.5~32 µs, prompt 는 봉우리가 아닌 연속) -- '다중 중성자 τ/(n−1)' 로 단정하지 말 것(multiplicity 아래서 성립 안 함). ★ 12-26 8 단계 결과 : 다중 중성자 사건이 veto 표식 가림으로 multiplicity 를 새어 나온 것(뒤에 표식된 타겟 사건이 따라오는 쌍이 41 %, 그 쌍만 dt 가 빠름), X1 컷으로 4.18 /일 · 남는 쌍은 선원 꼴(χ² 146 → 5.7) (§11.258).
- **★ multiplicity(고립) 검사는 T_Singles 만 본다** -- veto 표식된 타겟 사건과 표식 뒤 150 µs 의 사건은 거기 없다. 쌍 뒤에 표식이 따라오는지(X1 : delayed 뒤 400 µs 안 표식된 타겟 사건 · 포화 · 12 MeV 초과 single)를 따로 볼 것 (§11.258).
- **★ 새 분석 커널은 앞 단계 커널과 쌍 수 · Np · A · Riso · Viso 를 전 런 대조할 것** (8 단계 1 차 판 `vetoed()` 의 upper_bound 한 줄이 +24 쌍, §11.258).
- **★ 06-14 19:41(run 4234) 이후 M4 의 FADC ch0(PMT A) 파형은 일그러져 있다** -- 큰 pulse 뒤 기준선이 바닥(원시 값 4095 쪽 끝)까지 내려가고 약 1.9 µs 뒤에 가짜 사건(메아리)이 기록된다. 큰 single 뒤 1.75~2.0 µs(둘째 2.5~3.0 · 셋째 3.5~3.75 µs)에 오는 E2/E1 0.2~0.4 의 single 은 인공물이다 -- multiplicity 를 깨뜨려 진짜 쌍을 지운다(표준 선택 IBD 효율 −16~19 %). DAQ 설정 · 런 시작 pedestal 은 그대로였다 (§11.259). 계단 뒤 ch0 기준선 잡음도 10~90 % 폭 2 → 10~13 ADC 로 늘었고, 포화급 사건 뒤에는 기준선 회복에 6 µs 넘게 걸린다. PMT 쪽인지 FADC 입력단인지는 FADC 입력에서 A · B 케이블을 맞바꿔 가른다(검출기를 다시 켤 때). (처음 나타난 것은 06-14 14:36, §11.262)
- **★ 순서를 뒤집은 대조군의 우발은 거울 방식으로**(실제 G 첫 사건 + 가상 P 둘째) -- '가상 첫 사건' 방식은 상관 이웃을 모르는 G single 에서 1.5 배로 틀린다 (§11.259).
- **★ 효율을 잰 선원 런(AmBe 4224, 06-11)과 물리 런은 검출기 상태가 다르다**(메아리 · PMT A 파형) -- 효율 사슬에 선원 값을 쓸 때 시기를 확인할 것 (§11.259).
- **★ 감시자 DRAM 검사는 11-05 부터다** -- 그 전 런을 분석에 쓸 때는 TCB 로그의 `is aligned` 8 줄을 볼 것(굿런 v1 에 0/8 런 4 개 : 4237 · 4280 · 4292 · 4294, 합 10.9 일, §11.259).
- **★ M4(06-14 19:41~)의 PSD 는 PMT B(ch1) 단독으로 볼 것** -- DST psd(두 채널 합)는 PMT A 일그러짐으로 분리력이 절반(같은 다중 중성자 표본 FoM 합 t30 0.63~0.79 대 ch1 t30 1.27~1.44, γ 손실 2.7 % 에서 47 % 대 약 10 %). 옛 'PSD 효과 없음(FoM 0.5)' 기록(§11.193 ② · §11.165)은 합 PSD 기준이다 (§11.260).
- **★ PSD 의 γ 기준으로 clean single 을 그대로 쓰지 말 것** -- 3~5.9 MeV clean single 의 48~66 % 가 한쪽 PMT 쏠림, G 띠 4 % 가 메아리 꼴, 8.3 MeV 위는 되튐 꼴이라 같은 컷의 성능이 기준에 따라 두 배 달라진다. 쌍의 delayed(n-Gd γ, 늦은 dt) 또는 ch0 기준선 ≥ 150 · 전하 몫 0.25~0.75 로 정리한 표본을 쓰고 성능은 기준 표본과 함께 적을 것 (§11.260).
- **★ 메아리 표식은 ch0 처음 20 표본 평균 < 150 (정상 176)** -- em1 대용보다 많이 잡는다(4237 기준선만 595 대 em1 만 236). 스키마 3 전에는 PRD 재읽기로만 (§11.260).
- **★ 상한 묶음 안의 메모리 초과는 그 프로세스만 죽는다** (12-26 04:08, 16 G 묶음, 수집 무영향) -- 큰 DST 는 필요한 서브런만 읽을 것 (§11.260).
- **★ prompt 띠별 투영은 경계 칸이 이웃 두 띠에 겹치지 않는지 합으로 확인할 것** (칸별 tot 합 33.162 대 전체 31.232, +6 %, §11.256).
- **★ 묶음(scope)의 memory.peak · memory.current 는 파일 캐시를 포함한다** -- 상한에 닿은 것처럼 보여도 프로세스가 쥔 양은 memory.stat 의 anon 이다 (3 단계 배치 : peak 24 G = 상한, anon 최대 1.33 GB, §11.253).
- **★ OOM 흔적 보는 법** : `dmesg -T | grep -E 'Out of memory|oom-kill'` (anon-rss 로 누구인지) · pcp `pmrep -a <날짜> mem.util.available` (pmlogger 도 압박 중에는 자료를 못 남긴다). 런이 exit 2 로 죽고 USB 오류가 0 이면 먼저 이것.
- **★ 모니터링 분석 헤더는 프로필이다 (ops 기본, frozen 선택)** -- 폴더는 `/home/frontend/DAQ/ana-frozen/`, 가드가 md5 를 본다. 불일치 · 폴더 없음이면 실행이 거부된다. 고르는 법은 §0.0. ojk 트리를 직접 가리키지 말 것.
- **★ M4(run 4237~)의 에너지 눈금은 선원 런 교정보다 12~13 % 높고, 10 월에는 n-Gd 기준 23 % 높다** (06-14 저녁 타겟 이득 +13 % 계단 + M4 안 약 7 % 변동, §11.251 ⑦). 지금까지 §11 에 적힌 M4 의 'MeV' 값(창 3~7 MeV, 2.2 · 8.5 MeV 봉우리 등)은 그 눈금으로 읽을 것. 보정(g(t))은 2b 진행 중.
- **★ 운영 지표 표의 n-Gd 컷은 10 월 초부터 dt 2~100 µs · prompt 상한 10 MeV 다** (그 전 pair 행은 dt 1 µs · 12 MeV). prompt 창은 행에 기록되지 않는다 (§11.251 ⑤).
- **★ 모니터링 dst-build·metrics 가 'file not found … essential/helper_functions.cc' 로 rc 1 이면 분석 트리 이름 변경이다** (12-08 13:41 `essential` -> `Essential`, `HelperFunctions.cc`). 경로만 바꾸지 말고 `AnalysisCondition.h` 의 상수(`S1_E_MAX_MEV` 등)부터 옛 판과 대조할 것 -- 컷이 조용히 달라진다 (§11.247).
- **★ `send_mail.py` 가 `SMTP 인증 실패 (로그인 거부, rc 4)` 를 내면 비밀번호(앱 비밀번호) 거부다 -- 망이 아니다** (12-08 21:28 부터 분류 수정, 옛 도구는 같은 535 를 `SMTP 발송 실패 (연결) … Connection unexpectedly closed` rc 5 로 냈다, §11.247 · §11.248). 인증이 깨지면 메일은 큐에 남고(failed/ 로 안 감) 30 분(`mail_auth_retry_min`)마다 한 번만 재시도하며, `mailq-send.sh --status` · `chainwatch.sh --status` · rcmon 에 ★ 가 뜬다 (`mail_auth_alarm = 1` 이면 알람도, 기본 0). `config/notify.params` 를 고치면 다음 회차에 즉시 재시도하고, 지금 바로는 `MAILQ_AUTH_RETRY_MIN=0 scripts/mailq-send.sh`. 처방은 새 앱 비밀번호.
- **★ H7195 PMT 어셈블리의 뒷면 BNC 세 개 : 가운데가 Anode output 1(A1), 위가 Dynode 12(DY, 콘덴서 결합), 아래가 Anode output 2(A2)** (Hamamatsu 외형도, 사본 `/Data_ssd/LOG/cave-20261203/connfix-20261208/h7195/`). 신호가 ~210 ns 늦고 0.25~0.32 배로 작으면 DY 단자에 꽂힌 것을 의심할 것 (12-08 PMT 10·23·21, 가운데로 옮기자 지연 0 ± 3 ns · 크기 야외 0.97~1.12 배, §11.248).
- **★ 시험·스크립트의 grep 패턴에서 한글 사이에 `.` / `.*` 를 쓰지 말 것** -- GNU grep 3.6 이 UTF-8 로캘에서 `.` 로 일부 한글(횟 · 확 · 회)을 못 맞춘다. `grep -F` 를 여러 단으로 쓰거나 `LC_ALL=C` (§11.248).
- **★ 저계수율(동굴)에서 postrun 의 [미룸] 은 정상** — SADC 가 늦게 쓰여 final SADC > max 인 merge 를 버리고 max 가 늘면 다시 한다. [기다림 상한] 은 그 서브런이 쓰인 지(FADC mtime) late_wait_min(60 분)을 넘도록 SADC 가 안 온 것(SADC DAQ 확인) (§11.245).
- **★ postrun pane 재기동과 감시자 교체는 같은 때** — 옛 감시자 아래에서는 옛 SADC 가 쓰는 중에 꼬리를 런 끝으로 받아들일 수 있다 (§11.245).
- **★ 감시자는 다음 런 전에 옛 daq·tcb·merger 가 스스로 끝나길 기다린다** (`--settle-max` 300 s, 죽이지 않음, 기동 직후에도). 로그 'waiting for previous DAQ processes' · 'exited after N s' — **2026-12-04 23:37 배포** (새 감시자 run 4474 부터, 되돌리기 rollback/rcsupervisor.pre-lowrate.bin, §11.245).
- **★ tailfinish 일꾼은 11-06~12-04 한 번도 돌지 않았다** (crontab PATH=/usr/local/bin + set -u + cupdaq_env.sh). 고친 뒤 `chain_tailfinish` 를 켜면 실제로 돈다 — 현재 0, 4470·4472 는 12-04 폐기, 켤지는 사용자 결정 (§11.245).
- **★ 런이 끝나면 `scripts/runcheck.sh` 를 돌릴 것.** `/scratch/LOG` 의 깨진
  dirent 때문에 런마다 서브런 두어 개가 조용히 빈다(§11.52 · §11.68 · §11.89 ·
  §11.95 — 네 번 겪었다). 개수를 대조하고 사유까지 밝히며, 직전 merge 로그에서
  carry 를 읽어 복구 명령을 그대로 찍는다. `--fix` 를 붙이면 실행까지 한다 —
  **carry 를 못 읽으면 건너뛴다**(§11.68). 서버 쪽 fsck 가 되기 전까지 이 대조가
  가장 값싼 방어다 (§11.99).
- **★ 로그는 종류별 폴더에 쌓이고 1만 개에서 폴더째 빠진다** (§11.103).
  `scripts/logrotate-daq.sh --status` 로 본다. **루트에 production 로그가 몇 개
  보이는 것은 정상이다** — 껍데기가 거기 쓰고 postrun 이 5분마다 쓸어담는다.
  DAQ 로그는 런이 바뀔 때 `RAW_log/` 로 옮겨지므로 `/Data_ssd/LOG` 가 깨끗해진다.
- **★ 결손이 잦아지면 로그 디렉터리를 갈아끼운다.** 손상되는 것은 파일이 아니라
  **디렉터리 자신**이다 — 같은 이름이 새 디렉터리에서는 그냥 만들어진다(§11.101).
  `scripts/swap-logdir.sh --verify` 로 지금 막혀 있는지 보고, 막혔으면
  **postrun 을 먼저 멈춘 뒤** 갈아끼운다(§11.102). 로그 4,320 개/런이라 석 달쯤이
  주기다.
- **★ postrun 을 세울 때 pane 에서 `C-c` 를 누르지 말 것.** 포그라운드 프로세스
  그룹 전체에 SIGINT 라 매크로까지 죽고 **반쪽짜리 Merged 가 남는다.** 완료 판정이
  `[ -s ]` 뿐이라 그 반쪽을 완료로 읽는다(§11.85 의 `empty_merged`). 셸 PID 에만
  `kill -TERM <pid>` 를 보내면 진행 중인 merge 를 끝내고 스스로 빠진다 (§11.109).
- **★ 시트 등재는 로컬 원장에 먼저 적고 망이 되면 시트와 동기화한다** (§11.231). 망이 없으면 `[SHEET] 보류` 로 종료 0 이고 실패가 아니다. 보려면 `python3 tools/sheetlog/sheet_ledger.py --status`, 원장이 없는 첫 설치는 망이 있을 때 `--pull --tab X` 씨앗 (docs/MANUAL.md §8.2).
- **★ 시트 등재는 이제 cron 이 한다** (§11.126). `scripts/sheetlog-auto.sh --status`
  로 밀린 런을 본다. 쓸 때마다 메일이 오므로 **메일이 안 오는데 런이 쌓이면**
  후처리가 덜 끝났거나(완결 게이트가 미루는 중) cron 이 죽은 것이다.
  손으로 밀어 넣으려면 `--force`, 시험은 `--dry-run`.
- **시트에 범위 쓰기를 하는 코드는 쓰기 전에 그리드 행 수를 늘려야 한다** (`tools/sheetlog/sheet_grid.ensure_rows`) --
  2026-10-16 Y2026B 가 358 행에서 꽉 차 20 시간 동안 매시 `exceeds grid limits` 로 실패했다 (§11.220).
- **★ 감시자는 '수집이 도는가' 만 본다. 그 밖은 `scripts/chainwatch.sh` 가 본다.**
  후처리가 죽거나(`/scratch` 가 빠지면 그렇게 된다) 계수율이 떨어져도 감시자는
  조용하다. 2026-09-01 에 둘 다 겪었다 (§11.138). `--status` 로 언제든 볼 수 있다.
  **알림이 안 오는데 이상하다 싶으면 cron 이 사는지부터 볼 것** (`crontab -l`).
- **★ 계수율이 떨어지면 보드보다 HV 를 먼저 의심할 것.** 2026-09-01 에 0 Hz 의
  원인이 PMT HV 였는데 보드 진단에 30분을 헛되이 썼다 (§11.131).
- **★ MTHRSM 2 는 판 7(PMT12·PMT33) 차광 전·낮에는 쓰지 말 것** -- 판 하나의 두 PMT 만으로 트리거돼 낮 빛샘이 그대로 트리거율이 된다 (run 4419, ~109 kHz 로 15 초 만에 중단, §11.227 · §11.226). THR 200 이면 낮에도 ~2.9 kHz 로 안정 (run 4421, 판 7 몫은 ~30 % 남음). 16:25 이후(일몰 전 1 h)엔 THR 100 도 ~7 kHz, 판 7 몫 3.8 % (run 4423). 일몰 뒤엔 6.8 kHz · 판 7 2.4 % (run 4423 18:00~). 11-03: run 4423 은 일출 뒤 09:24 에 41.7 kHz 포화·10:29 FADC USB 이탈로 사망, 낮 THR 100 · m2 재기동(4428)은 99.6 kHz 라 1 초 만에 정지, THR 200 · MTHRSM 4 (run 4429) 는 ~666 Hz 안정 (§11.227); 11-03 저녁: 판 7 HV OFF 뒤 4431 은 일몰 전후 총율 변화 없고 판 7 외 28 채널에 빛샘 징후 없음 (§11.227); 11-04 아침: 판 7 HV OFF 뒤 일출 뒤 재상승 없음 (4431 ~6.5 kHz, §11.227); 11-04 낮: 판 7 HV OFF 뒤 10~13 시도 재상승 없음 (4431 낮/밤 0.993, §11.227). 11-15: 사용자가 차광 진행, run 4452 (THR 100 · MTHRSM 2, 판 7 HV ON) 로 효과 확인 중 (§11.234). 11-16 오전(07~10 시) 재상승 없음 (예비, 6.9~7.1 kHz, 채널별 판정 전, §11.235). **11-16 판정 : 판 7 차광 뒤 하루는 낮에도 6.5~7.8 kHz 로 안정 (낮 최고/밤 최저 1.104, 4423 은 5.157; 판 7 짝 몫 2.2~2.5 %) -- 이 줄의 '차광 전' 금지는 차광이 풀리거나 다른 판 빛샘이 의심될 때만 다시 적용 (§11.235). 남은 후보 판 5 PMT18 · 판 14 PMT16 오후 버스트.**
- **★ 문턱을 MPV 가까이 올리기 전에 시간별 MPV 를 볼 것** -- 11-19 22 시~11-20 10 시에 PMT 18 MPV −44 %·PMT 33 −28 % 로 내려갔는데 런 평균으로는 PMT 18 −8 % 로 가려졌다. 그때 제안 문턱이었다면 PMT 18 손실 1.9 -> 14.1 % (§11.238). 11-26 부터 PMT 18·33 은 /Data_ssd/LOG/mpvwatch 가 매시 본다 (§11.242).
- **★ 전 영역 적합의 MPV − 2σ_L 은 1부보다 Type A +40~82 높고 그 문턱의 PMT 효율은 93.2~97.9 %(판 89.2~95.0 %)** -- 놓치는 뮤온은 판 양 끝에 몰린다. 문턱은 효율 기준 줄과 나란히 볼 것 (§11.239).
- **★ 적합이 나쁘면 함수 꼴보다 먼저 모수가 범위 끝에 붙었는지(`at_limit`) 보고, 두 꼴을 χ² 로 견줄 때는 양쪽이 같은 깊이로 수렴했는지 볼 것** -- 11-22 에 '모형의 한계' 로 읽은 PMT 7·10(8.3·11.2)은 하한 탓이었고(→ 1.41·2.36), 덜 수렴한 후보와의 비교가 채택을 틀리게 했다 (§11.239).
- **★ 란다우를 메인으로 먼저 맞췄으면 그 값을 고정할 것** -- 11-23 3부에서 란다우를 (자료 − 다른 함수)에 다시 맞추면 8 회 동안 σ 가 0.3~16 % 좁아지고 문턱 후보가 +0.8~+13.2 올랐다(26/30 미수렴). 고정한 3부의 MPV − 2σ 는 1부와 25/30 이 ±10 ADC 안, PMT 효율 97.9~99.3 % (§11.240).
- **★ 판(PMT 짝)을 트리거에서 빼려면 HV OFF 에 더해 그 두 채널 SADCT THR 을 500000 으로** (2026-11-03 사용자 지침; `_thr100_m2_p7off` 꼴, 판 7 = CID 13·14 = PID 12·33, §11.227).
- **★ 저장소 링크가 IPv4 로만 죽고 IPv6 는 살아 있으면 서버에서 10.0.0.10 을 다른 인터페이스에도 할당한 중복을 먼저 의심할 것** (2026-10-17 사용자 지침). 이쪽 카운터는 ARP·ICMP 수신 0, 서버는 "ping 이 간다" 고 한다 (§11.220 · §11.133).
- **★★ `/scratch` NFS 마운트가 또 안 되면 사용자에게 "저장소 서버에서 10.0.0.11 로 잘못 설정된 이더넷(카드) 프로파일을 지워 달라" 고 요청할 것** (2026-11-02 사용자 지침, 영구). 11-01 정전 뒤 서버가 재부팅되며 예전에 지웠던 10.0.0.11 프로파일이 되살아나 이 PC(10.0.0.11)와 IP 가 충돌했고, 그 프로파일을 지우자 바로 통신이 됐다 (§11.225). 10.0.0.11 은 **이 PC 의 주소**다 — 서버에 있으면 안 된다.
- **/scratch 서버가 IPv4 로 안 잡혀도 IPv6 링크로컬로 NFS 가 열려 있으면 임시 마운트할 수 있다** (`ping -6 ff02::1%enp3s0f1` → `nmap -6` → `[fe80::…%enp3s0f1]:/data`). 정석 복구는 서버의 IPv4 복구 뒤 fstab 마운트 (§11.220).
- **★ `df` 가 멀쩡해 보여도 마운트가 유령일 수 있다** (§11.124). USB 디스크가
  떨어졌다 다른 이름으로 붙으면 `findmnt` 는 옛 장치를 가리키고 `df` 는 캐시된
  수치를 낸다. `ls /dev/sd*` 로 **그 장치가 실제로 있는지** 먼저 볼 것.
- **★ rsync 이 `Input/output error (5)` 로 무더기 실패하면 장치가 사라진 것이다.**
  "디스크 이름이 바뀌어서 끊긴다"는 인과가 반대다 — **끊겼기 때문에 다시 붙으면서
  다음 빈 이름을 받는 것**이다. `dmesg` 에서 `device offline` 과 곧이은
  `Attached SCSI disk` 를 찾을 것. 저장소 서버의 USB 백업 디스크에서 실제로 겪었다
  (§11.123). UUID 로 마운트하면 오인만 막을 뿐 **끊김 자체는 안 멎는다.**
- **★★ 보드가 `LIBUSB_ERROR_TIMEOUT` 으로 부팅 실패하면 `usbreset` 만으로 안 된다.**
  `usbreset` 은 USB 링크만 다시 맺고 보드 안의 FPGA·펌웨어 상태는 그대로다.
  **보드 크레이트 전원을 내렸다 올려야** 풀린다 — **PC 재부팅으로는 안 된다**
  (보드가 자체 전원을 쓴다). 그리고 전원을 내리면 트리거 설정이 날아가므로
  **`src/NOTICE_CODE_RUN.sh` 로 반드시 다시 설정할 것.** 안 하면 계수율이
  정상의 20배가 넘는다(실측 23,527 Hz). 전체 절차는 §11.119.
  **★ 전원 재투입 뒤 `usbreset` 은 두 번** — 첫 번째 뒤에는 FADC DRAM 이 8/8 정렬 실패한 채
  계수만 나온다. 확인 런의 TCB 로그에서 `is aligned` 8줄을 셀 것 (§11.130 · §11.171, 두 번 재현).
- **★ 전원 재투입 뒤 확인 런이 DRAM 8/8 · USB 0 인데 0 사건이면 HV 를 묻기 전에 전원 재투입을 한 번 더** (11-08, §11.230 : 첫 재투입 뒤 4440~4445 6 h 32 m 0 사건, 두 번째가 풀었고 HV 는 원인 아니었다).
- **★ HV 크레이트(SY4527, 192.168.0.39)는 USB 랜 어댑터 `enp0s20f0u1u4` 의 DHCP 프로파일 "프로파일 1" 로 붙는다.** interface-name 이 없으면 NM 이 다른 포트(특히 저장소 10G enp3s0f1)에 올려 GECO 가 접속을 못 한다 (§11.220). `nmcli connection modify "프로파일 1" connection.interface-name enp0s20f0u1u4`.
- **★ HV 크레이트는 GECO 없이 이 PC 의 CAENHVWrapper 로 읽고 켜고 끌 수 있다** (12-08 시험, §11.248) -- `/Data_ssd/LOG/hv-20261208/hvctl <params> status | pw <0|1> <slot> <ch>…` (저장소 밖, 계정은 `hv.params` 0600, 포트 2527/4527). ★ HV 조작은 사용자 지시가 있을 때만, 수집을 멈추고(`touch chainwatch.hold` 먼저) 할 것.
- **★ 현장 작업 뒤 계수율이 오르면 채널별 '비트 꺼짐 & S_ADC>50' 비율부터 볼 것** -- 12-08 은 ch13(판 7)이 1.4 -> 35 % 였고 케이블을 다시 끼우자 3 % 로 돌아왔다(접촉 문제로 추정, 빛 아님, §11.248). 도구 `/Data_ssd/LOG/cave-20261203/connfix-20261208/reinit/chan_cmp.py`. ★ 12-19 오후 ch13 재발(off50 49~51 %), 12-24 16 시부터 비트가 켜져 n=4,5 율 +6 Hz — 현장 작업이 없어도 같은 지표로 본다 (§11.250 이어서) ★ 12-27 정정 (§11.262) : PMT 33 의 첫 재발은 12-13 07 시 무렵이었다(§11.262 ③) -- 12-19 는 큰 계단이 난 날.
- **★ PMT 33(ch13) 은 12-28 21:25 경 신호 케이블 재체결로 비트 꺼짐 & S_ADC>50 몫이 0.48 → 0.12 (기준 0.048)** — 정상까지는 아니다. run 4503 서브런 587 은 작업 흔적, 588 부터 상태가 다르다. 재체결 뒤에는 10 분 묶음 하나가 아니라 30 분 이상을 보고, 12-09 의 값(전체 대비 3 %)과 견줄 것 (§11.265). ★ 12-29 새벽 다시 0.23 안팎으로 오름 — 재체결 뒤에는 몇 시간 단위 추이를 볼 것 (§11.265 이어서).
- **★ 수집 현황 보드 소급 읽기(12-29 03:26 ~, `/Data_ssd/LOG/daqboard-backfill/`, 표식 `DONE2`)가 도는 동안 외장하드 백업 회차를 띄우지 말 것** — 다음 회차는 run 4380 이후를 하드로 옮기고 서버에서 지운다 (§11.266).
- **★ 판 7·8·9 는 판 1~6 과 짝수/홀수 채널의 끝 방향이 반대다**(야외 4455 부터 같음, §11.248) -- 판의 양 끝을 채널 번호로 가르는 분석은 주의.
- **★ 설정 파일을 복사해 고칠 때 원본의 THR 줄이 주석으로 바뀌지 않았는지 run 사본(`/Data_ssd/CONFIG/<런>.config`)과 diff 할 것.** SADCT THR 줄이 없으면 CUPDAQ 가 전 채널 50 을 기본값으로 쓴다 (§11.220) (10-29 재발, §11.222).
- **★ tmux pane 에 명령을 칠 때 `send-keys -t daq:1.2 "<명령>" Enter` 는 'not in a mode' 만 내고 아무것도 안 칠 수 있다.** `send-keys -t %2 -l "<명령>"` 뒤 `send-keys -t %2 Enter` 로 칠 것 (10-17 · 10-20 두 번 겪음, §11.222).
- **★ 빈 트리거 폭주·FADC ~42 kHz 상한·마감 TIMEOUT → 다음 부팅 OVERFLOW.** 느슨한 MTHRSM(2) + 빛은 전하 없는 빈 트리거를 수십~수백 kHz 로 만들고 FADC 가 42 kHz 에서 포화한다. 마감 읽기의 FADC TIMEOUT 뒤 곧바로 부팅하면 STARTRUN 직후 OVERFLOW 로 실패한다 (§11.179 와 같은 모양). 마감 뒤 usbreset 을 먼저 걸고 확인 런에서 `is aligned` 8 줄과 TIMEOUT 0 을 볼 것 (§11.223).
- **★ 정전 뒤에는 PC 만 켜졌다고 수집을 띄우지 말 것** — 저장소 IPv4·HV 망·크레이트(TCB TIMEOUT)·HV 가 각각 따로 복구 대상이다 (§11.225).
- **★ 정전 뒤 SY4527 은 크레이트가 켜져 있어도 채널 출력이 OFF 다** — 확인 런 0 Hz 면 GECO 채널부터 (§11.225).
- **★ 보드 전원 재투입은 PDU(192.168.0.3)로 원격 가능** -- 켤 때 TCB(ch2) 먼저 30 s 뒤 FADC(ch1)·SADC(ch3), NOTICE 1 회 → usbreset 2 회 연속 → 10 s 더미 런 → 확인 런 (§11.224). 도구 `scripts/pdu-power.sh` (`status` · `cycle` · `--dry-run`, 자격증명 `config/pdu.params`; 옛 `/Data_ssd/LOG/pdu-20261101/pdu.sh` 를 옮긴 것).
- **★ 감시자 없이 `rcterm` 을 직접 돌리면 실패 시 `daq`·`tcb` 가 고아로 남는다.**
  포트 3개를 계속 잡아 다음 시도를 막는다. `scripts/killdaq.sh -b <bindir>` 로
  치울 것 — **인자 없이 부르면 `bin directory not found` 로 실패한다** (§11.119).
- **★ 살아 있는 DAQ 를 찾을 때 `pgrep -f` 를 쓰지 말 것.** 저장소 경로에
  `rcterm` 이 들어 있어(`RENE-daq-rcterm`) 자기 셸과 postrun·dataflow 까지
  잡힌다. `pgrep -x rcsupervisor|rcterm|daq|tcb|merger` 로 볼 것 (§11.67 · §11.119).
- **★ 전원을 내리기 전에 `sudo umount /scratch`.** `hard` 마운트라 스토리지가
  먼저 사라지면 종료가 그 자리에서 멎는다. fstab 에 `nofail` 이 없어 부팅도
  늘어질 수 있다 (§11.113).
- **★ TCB `MTHRSM N` = 문턱 넘은 SADC 채널 수 ≥ N** (데이터로 확정, §11.216; 소스엔 정의 없음, 문턱 단위 = S_ADC). 9layers 설정의 18 = 9 패널(18 채널) 전부 AND.
- **★ 저장소 서버 백업은 Merged 를 담지 않는다** (§11.152). 뺀 것은 원본에 남고
  `dataflow` 의 M단계가 지운다. Merged 까지 담으려면 `--no-skip`.
  **★ 청소를 켜기 전에 저장소 서버에서 백업이 도는지 볼 것** — 같은 트리라
  원본을 지워 rsync 를 죽인다 (§11.151 에서 7시간 38분을 날렸다).
- **★ Merged 는 물리 자료가 아니라 재처리 캐시다** (§11.149, 실측). 분석 입력은
  PRD 하나로 충분하다. `dataflow.sh --merged-keep N` 으로 최근 N 개 런만 남기고
  청소한다 (§11.150). **기본은 꺼져 있고**, `--dry-run` 으로 먼저 볼 것.
  **★ PRD 는 이 규칙의 대상이 아니다** — 지우지 말 것.
- **★ 저장소 서버의 외장하드 백업은 이제 하드 두 개를 순서대로 쓴다** (§11.143).
  `ssh store` 로 가서 `/home/frontend/data_backup_simple_code9.sh`. 하드 하나가
  차면 그 자리에서 다음 하드로 이어지고, **다음 하드가 없거나 가득 차면 멈추고
  메일이 온다.** 결과는 언제나 메일로 오므로(하드 UUID·시리얼 포함) 어느 하드를
  뽑을지 본문만 보면 된다. **띄우기 전에 이미 도는 것부터 볼 것** (§11.141).
  메일이 안 오면 `scripts/mailq-send.sh --status` 로 큐를 본다.
  **★ 새 하드를 끼웠으면 `sudo chown` 부터** — 갓 포맷한 하드의 루트는 root 소유라
  백업 폴더를 만들 수 없다. 기동 화면이 `쓰기 권한 없음` 으로 알려준다 (§11.148).
  **★ 뽑을 때는 `sudo umount` 부터** — 독은 한 USB 장치라 두 하드가 같이 떨어진다. 09-07 에
  마운트된 채 뽑혀 두 하드의 저널이 끊겼다. **full 로 옮긴 마지막 조각은 `parts_index` 에 없다** —
  어느 런이 어느 하드에 있는지는 §11.170 의 표(1회차 하드 8장 A~H)를 볼 것. 1회차는 09-09 에 끝났고
  런 1,681 개가 남았다 — 새 하드 두 장을 꽂고 같은 명령이면 002452 부터 이어진다.
- **★ cron 에서 rcterm 을 부르는 예약 스크립트는 ROOT 환경을 source 할 것** (`thisroot.sh` · `cupdaq_env.sh`). cron 환경에는 없어 rcterm dry-run 이 `libTree.so` 로드 실패(rc=127)로 빈 출력을 낸다 (§11.219, 10-16 07:17 예약 전환이 이렇게 실패했다).
- **절대 시각 예약 정지는 cron 대신 setsid 대기 스크립트로** (`stop-run-YYYYMMDD-HHMM.sh` 꼴, ROOT 환경을 직접 source). 10-22 15:00 예약이 이 방식으로 성공했다 (§11.222).
- **0 사건 런은 rcterm 이 onlbit=0 으로 마감하고, 감시자는 연속 2 회면 `no_events` 알림 + 전원 재투입 포함 복구** (`--no-events-limit`, 기본 2; usb-recover 는 신호 없음을 하드웨어성으로 보고 6 h 2 회 상한 안에서 전원을 두 번까지 재투입, §11.230). HV 가 꺼진 채면 하루 8 회까지 재투입될 수 있으니 `no_events` 메일이 오면 HV 부터 확인.
- **postrun 의 `[CORRUPTION DETECTED] ZOMBIE FILE` 도 진단명이 아니다.** merge
  매크로가 rc≠0 이면 무조건 붙는 이름이라 사유는 merge 로그를 봐야 한다
  (`/scratch/LOG/log_merge_FADC_SADC_v3_5v_run<런>_subrun<N>.txt` 의 끝 몇 줄).
  쓰기 도중 죽은 런에서는 거의 언제나 **마지막 SADC 가 안 닫힌 것**이고, 그때는
  부분 Merged 가 정상 ROOT 파일로 남아 있으므로 **PRD 는 살릴 수 있다** (§11.64).
- **★ 두 실험의 런 경계 — 메인 검출기 = run 3784~4379 (IBD 수집은 4237~), 플라스틱 재배치 = run 4380~**, 전남대 황칠연구소 = run 1~3783 (분류표 `docs/RUN-CLASSIFICATION.md`, §11.250).
- **★ 메인 검출기 IBD 자료의 원시·PRD 는 /scratch 가 분석용 자리이고 4237·4238·4239 RAW 와 4238~4246 PRD 는 한 벌뿐이다 — run 4222~4379 는 12-24 부터 제외 목록(`store:~/sykim/backup_log/backup_skip.txt`)에 있다 — 풀기 전에 분석이 끝났는지 볼 것. 다음 회차는 플라스틱 실험 런(run 4380~)을 옮긴다 — 서버에 남겨야 하면 목록에 더할 것** (§11.250).
- **★ 메인 검출기 분석 결과는 덱 세 벌로도 본다** (12-27, §11.261) : ① 과정편 https://claude.ai/artifact/TiGHdzHq7GwNTaBEF9HQBK · ② 주요사항편 https://claude.ai/artifact/78tYQ8EAE4QdJoEX5wa8u8 · ③ 수집·감시 중 발생한 사항 https://claude.ai/artifact/AUofmANGbyx1Tab5CtpfJ8 (비공개, 원본 `/Data_ssd/LOG/analysis/slides-20261227/`). 수치의 정본은 이 문서이고 덱과 다르면 이 문서가 옳다.
- **★ 기대 관측 IBD 의 3~7 MeV 값은 "1.2~12 MeV 값 × 0.582" 다** (0.582 = 0.578 ÷ 0.992, §11.261) -- "반응 수 × 0.578 × 효율" 로 곱하면 0.7 % 낮게 나온다(0.343 대 기록값 0.345).
- **★ 하드웨어 · 설정 · 배포를 만졌으면 `scripts/fieldlog.sh add --kind <종류> --what '…'` 한 줄** (12-28, §11.264). 자동 줄은 hold · 재부팅 · 감시자 정지/시작 · usb-recover · pdu-power · NOTICE 만 남기고 5 분 회차 사이에 끝난 짧은 손 작업은 안 남는다. 안 남기면 다음 런이 '개입 뒤 첫 런' 으로 보고되지 않는다.
- **★ `dq_runqa` 의 개입 창** : 직전 런의 첫 판정 시각(`qa_t`)부터, 없으면 이번 런 시작 6 시간 전부터. 현장 작업 기록 줄은 창 안이거나 run 열이 그 런이면 실린다. 12-29 run 4504 는 옛 판이 쓴 run 4503 이라 `qa_t` 가 없어 후자다 -- 그래서 run 열 4504 한 줄을 남겼다(§11.264 ④).
- **★ 1 차 진단 메일은 힌트다** (`triage_enable = 1`, 같은 열쇠 23 시간에 한 번, 책임자만). 정상 동작(SADC 는 1,024 사건 묶음으로 읽혀 heartbeat 카운터가 계단처럼 오른다)을 이상으로 읽은 적이 있다 -- 진단문을 사실로 옮기지 말고 증거를 직접 볼 것. 상태 `scripts/triage.sh --status`.
- **★ Apps Script(`heartbeat_watch.gs`)를 설치할 때 편집기의 함수 선택을 `setup` 으로 바꿀 것** -- 기본은 파일의 첫 함수 `decide` 이고 그대로 실행하면 TypeError 이며 아무것도 설치되지 않는다(12-28 17:21). 설치되면 구글이 '설치했습니다' 메일을 보낸다.
- **★ 자료 품질 알림 · 1 차 진단문의 '…부터' 시각은 감시가 그 상태를 보기 시작한 때일 수 있다** -- 사건 시작은 기록(§11.262 ③ 같은)으로 확인할 것(12-28 18:00 진단이 PMT 33 을 12-26 11:36 부터로 읽었으나 실제 재발은 12-13 아침 · 12-19 오후).
- **★ PC 밖 감시** : `scripts/extwatch.sh --status`(망에 안 닿음)로 '마지막 성공 · 연속 실패 · 구글 쪽 확인 N 분'. PC 를 일부러 끌 때는 시트 `N2` 에 사유, 감시를 끌 때는 구글 `uninstall` 먼저 그리고 40 분 안에 `extwatch_enable = 0`. 구글 쪽은 PC 꺼짐 · 사이트 망 단절 · cron 멎음을 서로 구별 못 한다.
- **★ 운영 pull 은 개입이다** -- 5 분 회차 경계(±40 초) · extwatch 분(분의 끝자리 2 · 7) · 로테이션 ±10 분 · 알림 뒤 1 차 진단이 도는 1~2 분을 피하고, 알람 · 잠금 · hold 를 먼저 본다. 새 코드가 옛 코드가 쓴 상태를 이어받는 첫 자리(첫 런 QA 등)를 본 뒤에 끝낸다.
- **★ 하드웨어를 만진 뒤(HV · 케이블 · 전원 · 재초기화 · 문턱)는 첫 런의 런 QA 줄을 보고 끝낸다** (`scripts/dqwatch.sh --status`). PMT A 일그러짐 195 일 · 단자 5 일 · PMT 33 11 일 모두 만진 직후 생겼고 첫 런을 기준과 견주지 않았다 (§11.262).
- **★ 자료 품질 알림(dq_alarm)은 '기준과 다르다' 는 뜻이지 원인이 아니다** -- 값 · 기준 · 배수 · 기준의 승인 기록을 볼 것. 기준은 `scripts/dqwatch.sh --bless` 로만 바뀌고(사유 필수) `--ack` 는 메일만 멈춘다(사용자 결정). 지금 기준은 전부 '잠정' (SADC · 전체 · 설정 = run 4483 서브런 0~1439, FADC = run 4230 서브런 0~599, §11.262 ⑦).
- **★ `s_ineff` · `s_tag_med` 알림은 짝 PMT 의 잡음일 수 있다** (짝 태그 표본이라, 11-19 PMT 17 알림은 짝 PMT 16 의 짧은 잡음이었다, §11.262 ⑥).
- **★ 감시가 살아 있는지는 `scripts/chainwatch.sh --status` 의 '감시의 감시' 표로 본다.** '유예 · 표식 없음' 은 고장이 아니다(첫 회차 전). 실험실 소리 알람이 울리는데 메일이 없으면 메일이 막힌 것(`mail_stall_alarm_min` 120 분).
- **★ `watchdog_stale` 은 12-27 21:08 부터 소리 알람까지 낸다**(운영 `on_watchdog_stale = both`, 사용자 결정, §11.263). 소급(되돌려 보기) 판정의 선언 시각은 자료 시각(선언 창의 끝)이라 실제 메일은 동굴에서 10~15 분 늦다(산술, 추정). 두 판 소급 비교는 같은 입력 · 판정기를 커밋에 고정한 사본 · 재추출이 끝난 지문 폴더로만 -- 지문 줄 수를 맞춰 볼 것.
- **★ 운영 표식 `/Data/LOG/ops-repo.path` : 이 파일이 가리키는 저장소가 아니면 알람 · 메일이 잠긴다(rc 7).** 운영 디렉터리를 옮기면 이 파일도 고칠 것. 세션 메일은 운영 디렉터리에서 보낼 것(작업 클론에서는 rc 7).
- **★ 기준을 다시 승인하기 전에 추출기가 바뀌었는지 볼 것** -- 바뀌었으면 옛 지문 · 파형을 옆으로 옮긴 뒤 `--seed`(안 옮기면 건너뜀), seed 는 200 서브런 조각으로 cron 회차 직후에(잠금 때문에 한 번에 18 분이면 감시의 감시 소리 알람 여유가 작다). 배포 순서 정본 `/Data_ssd/LOG/harness/20261228_orchestrator_dq-deploy-plan.md` (§11.263 이어서).
- **★ `host_rebooted` · `daq_idle` 메일이 오면 수집이 서 있다는 뜻이다.** 일부러 세워 둘 때는 `touch /Data_ssd/LOG/chainwatch.hold` (hold 가 있는 재부팅은 소리 없이 책임자 메일 `host_rebooted_hold`).
- **★ `daq-notify.sh` 의 사건 이름은 위치 인자다 (`--event` 옵션은 없다).** 모르는 옵션은 '모르는 인자' 로 아무 일 없이 끝난다 -- 시험 · 미리보기는 `--dry-run` 이 찍힌 줄을 확인할 것.
- **★ PMT A(ch0) 일그러짐이 처음 나타난 것은 06-14 14:36:41 이다** (48 분, 16:04:30 에 8 분, 19:41 부터 굳음). 06-14 19:41 이 아니다 -- 위 '06-14 19:41(run 4234) 이후' 줄과 §11.259 · §11.260 은 §11.262 ② 로 읽을 것. PMT 33 첫 재발은 12-13 07 시 무렵(분석 표시 구간 run 4486 sub ≈ 390 ~ run 4489 sub ≈ 240 추가).
- **★ PRD 의 `EventType`(1 타겟만 · 2 veto 만 · 3 둘 다)은 트리거 비트가 아니라 값으로 정해진다** (타겟 파형이 FADC 문턱을 넘으면 1, veto 채널 하나라도 `S_ADC` 가 그 채널 문턱값을 넘으면 +2) -- `EventType 1` 율은 veto 채널 기준선에 휘둘린다(run 4237 89.6 Hz · run 4239 76.7 Hz 는 타겟 감소가 아니라 type 3 몫 0.535 · 0.605, type 1 + 3 은 192.8 · 193.9 Hz 로 이웃과 같다). (§11.264)

## 하네스: RENE DAQ 운용 (Harness v2, 2026-10-10)

**목표:** 수집·후처리·백업·모니터링·코드 변경·기록을 전문 에이전트에 나눠 맡기되, 사고의 대부분이 "절차를 빠뜨림" 에서 났으므로 절차를 스킬에 박고 읽기 전용 검증자를 붙인다.

**호출 조건:** DAQ 운용 요청(상태 점검 · 사건 대응 · 문턱값 변경 · 모니터링 분석 · 외장하드 백업 · 저장소 코드 변경 · 기록과 메일)을 받으면 `rene-daq-orchestrator` 스킬을 사용한다. 단순 질문에는 직접 답해도 된다. 에이전트 정의는 `.claude/agents/`, 스킬은 `.claude/skills/`, 중간 산출물은 `/Data_ssd/LOG/harness/`.

**하드웨어 권한:** 문서화된 복구 절차(감시자 TERM · killdaq · usbreset · 확인 런 · 재기동)는 자동, HV · 설정 변경 · 다른 계정 · root 는 사용자 확인 (2026-10-10 사용자 결정). **보드 전원 재투입(PDU)은 2026-11-05 사용자 지시("PDU 프로세스까지 … 완전 자동화")로 `usb-recover.sh` 가 자동으로 한다 -- 상한: 복구 호출당 1 회, 6 h 에 2 회, 하드웨어성 불합격이 있을 때만(§11.228). 사람 세션이 직접 `pdu-power.sh cycle` 을 부를 때는 여전히 수집 중 거부 게이트가 있다.** (이전 규칙: 전원 재투입은 사용자 확인)

**변경 이력:**
| 날짜 | 변경 내용 | 대상 | 사유 |
| --- | --- | --- | --- |
| 2026-10-10 | Harness v2 로 처음 구성 — 에이전트 8 · 스킬 6 신규(+기존 2 연결) · 오케스트레이터 | 전체 | - |
| 2026-10-10 | 로그 꼬리는 과거 기록 · 침묵형 cron 로그는 --status 로 · 단일 값으로 인과 단정 금지 | skills/daq-status-check | 모의 실행 대역이 짚은 모호점 3 |
| 2026-10-10 | '보안' 갈래 추가 (status-inspector → code-engineer → ops-scribe, root 는 사용자) + description 트리거 | skills/rene-daq-orchestrator | 채굴기·OOM 사건이 분류표에 자리가 없어 오케스트레이터 밖에서 처리됨 |
| 2026-10-10 | 금지 11 : 바깥에 영향 주는 규칙(방화벽·cron·kill·마운트)은 우리 의존 포트 목록과 대조 | skills/rene-code-change | 채굴 풀 포트 목록에 7777(store ssh)을 넣어 ssh 가 끊긴 사고의 일반화 |
| 2026-10-10 | 새 에이전트 정의는 몇 분 뒤 같은 세션에서 보인다 — 그 사이 general-purpose 대역 | CLAUDE.md §11.211 · 메모리 | 첫 호출 'not found' |
| 2026-10-10 | 첫 실전 코드 갈래(구현→검토 2 라운드→배포) | skills/rene-daq-orchestrator (절차 변경 없음) | websummary 드라이브 실패 비치명화 |
| 2026-10-10 | 코드 갈래 중 오케스트레이터는 work-web 에 미커밋 변경을 두지 않는다 | skills/rene-daq-orchestrator | 구현자가 남의 미커밋 변경을 보고 멈춤(첫 실전) |
| 2026-10-10 | 금지 3 확장: probe·시험도 알림 경로를 가짜로 갈아끼운 뒤에만 | skills/rene-code-change | 검토자 probe 가 운영 daq-notify.log 에 가짜 사건을 남김(메일은 안 나감) |
| 2026-10-18 | 코드 갈래 3 회째(백업 마운트 스크립트) — 리뷰 3 라운드 + 설계 변경 1 회(사용자 지시로 fstab 판 → by-id 인자 판) | skills/rene-daq-orchestrator (절차 변경 없음) | root 로 /etc 를 고치는 코드는 실패 경로 재현이 필수라는 것을 리뷰가 확인 (§11.221) |
| 2026-10-17 | 코드 갈래 2 회째(시트 그리드 확장) -- 리뷰 1 라운드 승인 | skills/rene-daq-orchestrator (절차 변경 없음) | 시트 행 부족으로 20 시간 매시 실패 -> 18d9529 |
| 2026-10-18 | threshold-change-operator 가 pgrep -fa 를 1 회 사용(읽기 전용, 결과 무해) -- 프롬프트 금지 문구를 스킬에도 명시 | skills/veto-threshold-change | 에이전트 프롬프트에만 있던 `pgrep -f` 금지를 스킬 본문에 한 줄 추가 |
| 2026-11-01 | 코드 갈래 4 회째(pdu-power.sh) 리뷰 2 라운드 승인 | skills/rene-daq-orchestrator (절차 변경 없음) | 리뷰가 NETIO 오류 형식 미인식·비밀번호 추적 노출을 잡음 -> a9213f4 |
| 2026-11-05 | 코드 갈래 5 회째 -- 자율 복구 사슬 보강 5 갈래를 병렬 worktree 5 개로(dataflow 압박 모드 · usb-recover+PDU · 감시/오프라인/netsync · 감시자 standby · 드릴), 각 리뷰 2~3 회전 승인. **정책 개정: 보드 전원 재투입(PDU)을 usb-recover 가 자동(상한 6 h 2 회)** | CLAUDE.md 하네스 '하드웨어 권한' 줄 (skills/rene-daq-orchestrator 절차는 변경 없음) | 사용자 지시 "PDU 까지 제대로 되는지 점검·보완해 완전 자동화" -> §11.228 |
| 2026-11-05 | 코드 갈래 6 회째 -- chainwatch 가 사람이 세운 감시자도 되살림(`chain_sup_restart_manual`), 리뷰 2 라운드 승인. **정책: 수집은 언제나 돌아야 한다** (세워 둘 땐 chainwatch.hold) | 스킬 daq-incident-playbook / veto-threshold-change / rene-daq-orchestrator 에 hold 규칙, CLAUDE.md §10 | 12:00 예약 정지 뒤 9 h 54 m 공백, 사용자 "이런 일이 생기면 안 된다" -> §11.228 |
| 2026-11-06 | 코드 갈래 7 회째 -- worktree 2 개(tail-finish 리뷰 2 라운드 · drill-mode 리뷰 3 라운드) 승인, 머지 d30de30. 꼬리 자동 마감(`scripts/tailfinish.sh`) + 드릴 모드 플래그 | CLAUDE.md §2 · §6 · §10 (스킬 절차 변경 없음) | 11-05 드릴이 시트에 가짜 런 2 개·전문가 메일 10 통을 남기고 run 4434 꼬리가 게이트를 막음 -> §11.229 |
| 2026-11-08 | 코드 갈래 8 회째 -- worktree 1 개(zero-events) 리뷰 1 라운드 승인 + 참고 2 반영, 머지 34cbdbf. 0 사건 런 대응(chainwatch 벽시계 warmup · onlbit=0 · 감시자 no_events · usb-recover 신호 없음 전원 2 회째) | CLAUDE.md §2 · §6 · §10 (스킬 절차 변경 없음) | 11-08 전원 재투입 뒤 4440~4445 가 0 사건으로 6 h 32 m 공백, 시트 5 행 오염 -> §11.230 |
| 2026-11-09 | 코드 갈래 9 회째 -- worktree 1 개(sheet-ledger) 리뷰 2 라운드 + 오케스트레이터 한 줄 수정(d044c20, dry-run 가드), 머지 4951abf. 시트 등재 로컬 우선 원장. 시험 중 운영 경로 오염 사고 -> 격리 시험 | CLAUDE.md §2 · §6 · §10 · §11.5 (스킬 절차 변경 없음) | 사용자 지침 "시트 등재는 로컬 먼저, 망이 되면 동기화" -> §11.231 |
| 2026-12-08 | 코드 갈래 11 회째 -- faultwatch (구현 2 회전 · 검토 2 회전 승인, 6 커밋 ff41cd4~62461f8). 리뷰가 중복 (run, sub) 행에 의한 거짓 알람을 재현으로 잡음. 검토자가 보고서 파일을 못 써 오케스트레이터가 옮겨 적음 | CLAUDE.md §2 · §6 · §10 (스킬 절차 변경 없음) | 12-05 트리거 고장이 32 시간 무경보 -> §11.247 |
| 2026-12-08 | 코드 갈래 12 회째 -- 메일 인증 실패 분류(`send_mail.py` rc 4 · `mailq-send.sh` 큐 유지·30 분 재시도 · `scripts/mailauth-lib.sh`, 5 커밋 eb0bee6~25f29c1, 리뷰 2 라운드 승인). 리뷰가 잡은 것 : 알람 자식이 mailq-send 잠금 fd 9 를 물려받음, 비밀번호를 고친 직후에도 30 분을 기다림. 교훈 : GNU grep 3.6 이 한글 사이 `.` 를 못 맞춘다 | CLAUDE.md §2 · §6 · §10, skills/rene-code-change 금지 12 (절차 변경 없음) | 12-08 11 일 동안 메일 535 가 rc 5(망)로 찍혀 원인이 가려짐 -> §11.248 |
| 2026-12-14 | 코드 갈래 13 회째 -- minerwatch 강/약 분리 · [N] · [L] (4 커밋 f96059b~386683f, 검토 2 라운드 + 3 회전, 시험 22 -> 147). 보안 갈래 실전 2 회째 (+ harden2-root.sh 검토 2 라운드). 교훈 : 오케스트레이터가 요청한 억제가 다음 라운드에서 막는 지적(재발을 가림)이 됨 | CLAUDE.md §2 · §6 · §10, skills/daq-status-check (절차 변경 없음) | 채굴기 신고 13 통이 감시 오탐 -> §11.249 |
| 2026-12-14 | 보안 갈래 실전 3 회째 -- harden2-root.sh 첫 실물 실행(04:04)에서 3 번 방화벽이 안전장치로 멈춤 -> 3 번 수정 + 독립 검토 승인(승인 · 막는 지적 없음). 교훈 : root 스크립트의 가짜 명령 모의는 실물의 상태 구분(영구 / 런타임 / 장치에 적용 중인 설정)을 본떠야 한다 | CLAUDE.md §6 · §10 · §11.249 (스킬 절차 변경 없음) | 모의가 못 본 NM/firewalld 존 불일치 -> §11.249 이어서 |
| 2026-12-25 | 코드 갈래 14 회째 -- 알람 루프의 잠금 fd 상속 수정(`daq-alarm.sh` · `faultwatch.sh`, 2 커밋 c21cb23 · 1d8b0ce, 검토 1 라운드 승인). 교훈 : flock 을 쥔 스크립트가 띄우는 장수 자식(알람 루프)은 잠금 fd 를 물려받아 다음 회차를 막고, 멎은 것을 알릴 장치가 잠금 뒤에만 있으면 아무도 모른다 | CLAUDE.md §2 · §6 · §10 (스킬 절차 변경 없음) | 12-24 22:40 알림 뒤 faultwatch 가 9 시간 50 분 정지 -> §11.251 |
| 2026-12-25 | 코드 갈래 15 회째 -- 모니터링이 분석 헤더 프로필(ops · frozen)을 읽게(`ana-header.sh` · `ana-header.md5` · `ana-header-mkops.sh`, 검토 2 라운드 -- 1 라운드 '고치면 승인' 의 막는 지적 = 판이 다른 두 실행의 빌드 경합, d7944c0). 교훈 : 컴파일 산출물을 한 벌만 두면 환경이 다른 두 실행이 서로의 컷으로 컴파일된다(판마다 따로인 빌드 자리 + flock), 환경변수가 이름만 있고 전달되지 않을 수 있다 | CLAUDE.md §0.0 · §2 · §6 · §10 (스킬 절차 변경 없음) | 12-08 이름 변경 뒤 dst-build · metrics 불가, 운영 판 컷 확정 -> §11.251 |
| 2026-12-25 | 분석 갈래에 메모리 상한 규칙 (systemd-run scope) | agents/monitor-analyst · skills/run-summary-analysis · skills/rene-daq-orchestrator · CLAUDE.md §8 · §10 | 상한 없는 분석 배치가 메모리를 다 써 run 4498 이 끊김 -> §11.252 |
| 2026-12-27 | 코드 갈래 16 · 17 회째 -- dqwatch(자료 품질 감시) · 감시의 감시(+ 운영 표식 가드 · 재부팅/정지 알림). 검토 probe 가 실험실 알람을 실제로 울린 사고 → 실행 격리 규칙. 하드웨어 개입 뒤 런 QA 확인 규칙. 기록을 고치는 사실은 다른 도구로 대조. 상태 점검 · 사건 분기표에 새 감시 반영 | skills/rene-code-change · daq-status-check · daq-incident-playbook · veto-threshold-change · rene-daq-orchestrator · ops-record-and-notify, agents/code-reviewer · daq-incident-responder | PMT A 파형 일그러짐을 195 일 몰랐다 -> §11.262 |
| 2026-12-27 · 28 | 코드 갈래 18 · 19 · 20 회째 -- 병렬 worktree 셋(자료 품질 감시 개선 · 현장 작업 기록 · 알림 1 차 진단) + 통합 가지, **배포 전(사용자 승인 대기)**. 검토가 소급 증거의 입력 불일치를 막는 지적으로 잡았다(판정기를 커밋에 고정하고 재추출 뒤 같은 지문으로 재판정해 닫음) | CLAUDE.md §11.263 (스킬 절차 변경 없음) | Hermes 인수인계 반영 요청 -> §11.263 |
| 2026-12-28 | 통합 가지 `dq-integration` 검토 2 라운드 승인(HEAD 8de2c98, 22 스위트 실패 0) + 운영 폴더 사본에서 배포 절차 사전 연습, **배포 전(사용자 승인 대기)**. 교훈 : 배포 순서 초안도 검토 대상이다(막는 지적 둘이 코드가 아니라 순서에서 나왔다) · 재승인 같은 운영 절차는 운영 폴더 사본에서 끝까지 연습해 걸리는 시간과 잠금 영향을 잰 뒤 한다 | CLAUDE.md §11.263 (스킬 절차 변경 없음) | 배포 순서를 문서로 만들어 검토에 올림 -> §11.263 이어서 |
| 2026-12-28 | 코드 갈래 21 회째 -- PC 밖 감시 extwatch(검토 3 라운드 승인, bebe8af) + 통합 가지 `dq-integration` 배포(2f3caca), 새 도구 셋(현장 작업 기록 · 알림 1 차 진단 · PC 밖 감시)을 스킬 6 개와 에이전트 정의 2 개에 반영 | skills/daq-status-check(+scripts/status.sh) · daq-incident-playbook · veto-threshold-change · ops-record-and-notify · rene-code-change · rene-daq-orchestrator, agents/daq-incident-responder · threshold-change-operator | 운영 pull 도 개입이다(옛 판이 쓴 상태를 이어받는 첫 로테이션에서 `dq_runqa` 가 하루 비게 됨) · git 이력을 읽는 시험은 clone 에서 · `--install-cron` 시험은 HOME 격리 · 빈 환경변수는 기본값을 못 끈다 · 서명 줄은 세션이 알려 주는 것 -> §11.264 |

## 11.5 구글시트 런 로그 작성 규칙 ★ 사용자 지침 (2026-08-19, 영구)

대상 시트 — **RENE Offline Data GoodRuns**, 탭 `gid=0`

```
https://docs.google.com/spreadsheets/d/1-8wPIg-Q-DpgsyBeSiwHezxM6QlcqhZ3qspAFGusqD0/edit?gid=0#gid=0
```

### 절대 규칙 ★ 2026-08-20 개정 (사용자 지침)

**금지선은 '기존 행' 이 아니라 '남의 행' 이다.** 처음에는 시트 전체를 불가침으로
적었는데, 사용자가 뜻을 분명히 했다 — **지키라는 것은 다른 계정의 사람들이
써 놓은 행**이고, 우리가 쓴 행은 우리가 다시 고쳐도 된다.

**행 번호로 정하면 안 된다.** 중간에 끼워 넣으면 아래가 전부 밀린다. 실제로
2026-08-20 에 4208~4211 을 넣으면서 그 아래 행 번호가 4씩 밀렸다.
**런 번호로 정한다.**

```
남의 것   282개.  런 번호 4246 이하   (단, 아래 다섯은 제외)
우리 것    29개.  런 4280 이상  +  되메운 4208 4209 4210 4211 4276
```

우리가 쓴 것 : **런 4280 이상 전부** + 되메운 5개(4208 4209 4210 4211 4276).
(옛 29개 목록은 4314 까지였다. 그 뒤 cron 이 계속 써 왔고 2026-10-17 에 4379 4380 4381 4382 4383
4384 4385 4386 4387 4388 4390 4391 4392 13개가 더해졌다 -- §11.220. 개별 목록은 더 두지 않는다.)
코드에도 같은 경계가 `append_runs.py` 의 `OURS_MIN` · `OURS_EXTRA` 로 박혀 있다.

1. **남의 행은 내용도 위치도 건드리지 않는다.** 값이 틀려 보여도 손대지 않는다.
   순서를 맞추려고 그 사이에 끼워 넣는 것은 위치가 밀리므로 **사용자 승인이 필요**하다
   (2026-08-20 에 승인받고 4208~4211 을 257행에 넣었다).
2. **우리가 쓴 행은 고쳐도 된다.** 잘못 들어갔으면 그 행만 다시 쓴다.
   실제로 그날 순서가 뒤집혀 들어간 네 행을 그렇게 바로잡았다.
3. 이미 있는 Run 번호는 건너뛴다. **같은 런을 두 번 싣지 않는다.**
4. **쓰기 전에 시트 전체를 백업하고, 쓴 뒤 남의 행이 그대로인지 대조한다.**
   `append_runs.py --insert` 가 이것을 자동으로 한다.
5. 파일로 건네지 말고 시트에 직접 쓴다.

### 열별 채우는 법

| 열 | 출처 |
|---|---|
| `Run` | `runcatalog.db` 의 `runnum` |
| `Start Date` / `Start Time` | `stime` |
| `Duration` | `etime - stime` |
| **`Max subrun`** | **마지막 서브런 번호 = 개수 − 1.** 기준은 **RAW(FADC)** 서브런이다 (`FADC_<런>.root*` 개수 − 1). 예 : run 4085 은 47개 -> `46`. ★ 2026-08-20 에 기존 13개 런으로 실증했다 — 그 전까지 이 표는 '개수'라고 적고 있었으나 **틀렸다**. PRD 로 세면 후처리가 덜 끝난 런에서 어긋난다(run 4237 : FADC 12722 / PRD 12720, 시트는 12721). RAW 가 없고 PRD 만 있는 런은 PRD 개수 − 1 로 센다 |
| `Event Rate (kHz)` | `nfadc / tfadc` |
| **`RAW (GB)`** | `<런>` **바로 아래**(하위 폴더 제외)의 `FADC_<런>.root*` + `SADC_<런>.root*` 용량 합 |
| **`PRD (GB)`** | `<런>/PRD` 의 `PRD_<런>.*.root` 용량 합 |
| `Detector` `Source` `PMT-A HV (V)` `PMT-B HV (V)` `THR (mV)` `Coincidence (ns)` `Record length` `Time after HV ON` `TLT` | **비어 있는 런 바로 이전 행의 값을 그대로 복사**한다. 사용자가 나중에 직접 고치며, 고친 뒤에는 그 고친 값을 이어서 복사한다 |
| `Description` | `runcatalog.db` 의 `rundesc`. DAQ 수집 때 사용자가 입력한 것을 **그대로** 옮긴다. **★ 2026-09-14 부터 : 그 런의 veto(SADC) 문턱값이 직전 런과 다르면 서두에 `비토 문턱값 변경(증가) ` 또는 `(감소) ` 를 붙인다** (바뀐 채널 중 오른 것이 많으면 증가, 내린 것이 많으면 감소, 같으면 변경). 판정은 PRD 의 `S_THR`(`tools/sheetlog/thr_prefix.py`, 표 `thr_by_run.tsv`). 우리 행은 `append_runs.py --update-desc RUNS --commit` 으로 다시 쓸 수 있다 (남의 행은 안 건드린다). **★ 2026-10-16 부터 : 접두어에 설정 파일명과 채널별 전→후를 넣는다** — `비토 문턱값 변경(증가|감소|변경) [<파일명>: ch8(PMT18) 100→80] ` (9 채널 이상이면 `Nch 변경 → <새 30 값 압축> (이전 …)`, 덧붙임 `; PID 순서 변경` · `; FADC 문턱 …`, THR 같고 파일만 바뀌면 `설정 파일 변경 [<파일명>] `). 값의 정본은 런별 설정 사본 `<루트>/CONFIG/<런>.config`(`RENE_CONFIG_DIRS`, 기본 `/Data_ssd/CONFIG:/data/CONFIG:/scratch/CONFIG`) → `thr_by_run.tsv` → PRD 순. 직전 런은 시트에 있는(또는 함께 실릴) 직전 런. 소급은 `append_runs.py --update-desc ours`. 판정 불가 행은 그대로 둔다 |
| `Data issue` | postrun 또는 DAQ 의 **비정상 종료 메시지**. 없으면 **비워 둔다** (`onlbit=0` 이면 `runlog` 를 본다) |

런 디렉터리는 dataflow 가 옮기므로 **`/Data_ssd/RAW` -> `/data/RAW` ->
`/scratch/RAW` 순서로 찾는다**(앞이 이긴다). 한 곳만 보면 놓친다.

### 어느 런을 싣는가 — `onlbit=1` 만 ★ 실증으로 확정

**추측하지 말 것. 기존 시트를 세어서 나온 규칙이다** (2026-08-19).

```
시트에 있는 282개 :  onlbit=1 272,  null 10,  onlbit=0   0개
시트에 없는 180개 :  onlbit=0  67,  null 92,  onlbit=1  21개
```

**`onlbit=0` 인 런은 282행 중 단 하나도 없다.** `boot failed` / `aborted` 는
데이터가 일부 있어도 싣지 않는다. 시트 이름이 GoodRuns 인 것과 일치한다.
`stime` 이 없는 런(진행 중이거나 미마감)도 뺀다 — 기존 행은 Start Date 가
빈 것이 하나도 없다.

`Data issue` 는 **정상 런의 결함**을 적는 칸이다. 기존 25개 예 :
`subrun 00010 FADC RAW not properly closed but recoverable`. 데이터가 없는
런을 등재하는 칸이 아니다.

**수집 중인 런은 넣지 않는다.** 기존 행은 절대 수정할 수 없으므로, 끝나지 않은
런을 넣으면 그 행이 영영 틀린 채로 남는다. 런이 끝난 뒤에 넣는다.

### 쓰기 수단 ✅ (2026-08-19 구축)

```
자격증명   <저장소>/.config/rene/rene-daq-rundata-log-sheet-e8e035ac9d81.json  (gitignore 됨)
           서비스 계정 claude-json@rene-daq-rundata-log-sheet.iam.gserviceaccount.com
           ★ 홈(~/.config/rene) 이 아니라 저장소 안이다. append_runs.py 가
             $RENE_SHEETS_SA -> <저장소>/.config/rene/*.json -> ~/.config/rene/*.json
             순서로 스스로 찾으므로 보통은 --creds 를 줄 필요가 없다
라이브러리 gspread 6.2.1 + google-auth   (pip --user)
도구       tools/sheetlog/append_runs.py   기본이 미리보기. --commit 이라야 쓴다
자동       scripts/sheetlog-auto.sh        ★ 2026-08-28 부터 cron 이 매시 07분에
           부른다. 5개 이상 밀리면 즉시, 아니면 하루 한 번. 쓸 때마다 메일.
           후처리가 완결된(FADC==PRD) 런까지만 쓴다 (§11.126)
           tools/sheetlog/khu_scan.sh      로컬에 없는 런을 경희대에서 실측
원장       tools/sheetlog/sheet_ledger.py  ★ 2026-11-09 부터 쓰기는 먼저 /Data_ssd/LOG/sheetledger/<탭>.tsv 에 (pending), 망이 되면 flush (§11.231)
```

**대상 탭은 이름이 `Y2026B` 이고 gid=0 이다.** 문서에 탭이 10개 있으므로
이름으로 찾지 말고 gid 로 찾을 것. **마지막 Run 번호는 반드시 실행 시점에
읽어서 정한다** — 하드코딩하지 말 것. Drive 커넥터의 markdown 렌더링으로
읽으면 탭이 전부 이어붙어 나와 엉뚱한 탭의 마지막 행을 읽는다(2026-08-19 에
그렇게 '4037' 이라고 잘못 읽었다. 실제로는 4246 이었다).

안전장치 — 마지막 Run 행 **아래에 내용이 하나라도 있으면 멈추고** 아무것도
쓰지 않는다. 기존 행은 읽기만 한다.

### 실측이 느릴 때 ★ `find` 대신 `ls -l`

`/scratch` 는 100 Mb NFS 라(§11.12) **파일마다 stat 을 거는
`find -printf '%s'` 는 못 쓴다** — 5,769개짜리 런 하나에 15분이 지나도 안 끝난다
(`rpc_wait_bit_killable`). **`ls -lU` 는 readdirplus 로 이름과 크기를 한꺼번에
받아오므로 같은 런이 1분이면 끝난다.** 값은 동일함을 확인했다(run 4085 :
`47 / 1517150110 / 1467551134` 양쪽 일치).

---

## 11. 세션 기록 (Claude Code)

> **옛 기록은 `docs/HISTORY-2026-08.md` 에 있다.** 2026-08-13 ~ 08-25 분을
> 그리로 옮겼다 (절 번호 §11.x 는 그대로다). `CLAUDE.md` 는 매 세션 통째로
> 읽히므로 최근 것만 여기 둔다. **§11.100 이하를 가리키는 참조는 그 파일에서 찾는다.**

### 2026-12-29 — 수집 현황 보드(모니터링 페이지) 구현 · 소급 읽기 배치 가동(진행 중 · 배포 전) · PMT 33 재체결 효과가 줄어 다시 ALARM

#### 11.266 ★★ 12-28 22:2x 승인 -> 12-29 : 수집 현황 보드 구현 세 묶음 + 소급 읽기 배치 (★ 진행 중 · 배포 전, 운영 디렉터리는 아직 dd724e6) (사용자 요청 12-28 · 12-29, 코드 갈래 22 회째)

정본 : `/Data_ssd/LOG/harness/20261228_orchestrator_monitor-page-build.md`(0 ~ 7.6 절, ★ 뒤 절이 앞 절을 고친다 -- 7.5 · 7.6 이 최신) · 구현 `20261228_code-engineer_board-{data,plots,round}.md` · 검토 `20261228_code-reviewer_board-data.md` · `20261229_code-reviewer_board-{plots,round}.md` · 계획 `docs/superpowers/plans/2026-12-28-monitoring-page.md` · 설계 `docs/superpowers/specs/2026-12-28-monitoring-page-design.md`(둘 다 work-web, 커밋 `b3036a6`). 수치는 거기서, 추정은 '추정', 손 계산은 '(산술)'. 메일 · 기록 페이지 갱신 · 현장 작업 기록은 하지 않았다(배포가 아니다, 배포 때 한 번에).

사용자 원문 : (12-28 22:2x) "모니터링 페이지 승인할께, 진행해줘" · (12-29 03:2x) "continue"(두 번). 설계 문서 §13 의 질문 다섯에는 답이 없었다 -> **설계에 적힌 기본값으로 진행 중이다 -- 오케스트레이터 판단이고 사용자 결정이 아니다**(동굴 · 야외 배치는 약도 'not surveyed' 표시 / 메인 배치는 모양만 / 야외 이력은 오래 받은 설정 구간만 / 과거 현장 작업 표식 없음). 사용자가 답하면 반영한다.

**① 계획 · 구현 · 검토 상태.** 계획 `b3036a6`(태스크 11 개, 세 묶음 A 자료 · B 그림 · C 회차 + 통합, push 됨). **어느 가지도 push · 병합되지 않았다.**

| 묶음 | 가지 (worktree) | HEAD | 검토 | 상태 |
|---|---|---|---|---|
| A 자료 | `board-data` (`~/DAQ/work-board-data`) | `d340657` | 1 라운드 고치면 승인 -> 2 라운드 고치면 승인(막는 지적 1) | 3 회전에서 고침. 오케스트레이터가 시험 네 벌(memcap 16/0 · board-tables 51/0 · board-extract 71/0 · board-wave 36/0)과 변이(`RUNSTOP` 되돌림 -> 68/3 으로 잡힘)로 확인했고 **따로 재검토는 안 받음**(통합 가지의 전체 검토가 본다) |
| B 그림 | `board-plots` (`~/DAQ/work-board-plots`) | `9a746fb` + 미커밋 | 1 라운드 고치면 승인 -> 2 라운드 고치면 승인(막는 지적 둘) | **3 회전 수정 진행 중**(04:08 현재 보고서에 '3 회전' 절 없음) |
| C 회차 | `board-round` (`~/DAQ/work-board-round`) | `76c97d4` | 1 라운드 고치면 승인 -> 2 라운드 **승인**(막는 지적 없음) | 끝 |

막는 지적(사실 파일 7.3 ~ 7.5) :
- A 1 라운드 : B1 추출기가 죽어도 종료코드 0 · B2 깨진 PRD 가 '반쪽 줄' 로 정상처럼 쓰임 -> 서브런을 유효 줄 · SKIP · 버려진 줄 · 줄 없음(crash)으로 가르고 끝 줄에 개수를 찍게 고침. A 2 라운드 : B3 추출기가 연달아 3 번 죽으면 그 뒤 런 전부를 안 읽음 -> 회로 차단을 그 런으로만(3 회전).
- B 1 라운드 : B1 입력이 없거나 비어도 `ok` 로 빈 그림 · B2 열이 모자란 줄 / live 0 줄을 0 Hz 점으로 그림 · B3 그림 75 가 유효 조건과 무게를 무시 · B4 그림 66 이 달력 해로 ISO 주를 걸러 기준일 2027-01-01~03 에 빈 그림. B 2 라운드 : B5 hours.tsv 가 낡으면 수집한 날이 'No data taken' · B6 그림 72 에서 평소 도는 채널의 0 Hz 칸이 어둡게가 아니라 파랑.
- C 1 라운드 : ① 성공 표식을 깨끗한 회차에만 찍는데 허용 나이가 30 시간이라 단계 하나만 실패해도 다음 날 아침 감시의 감시가 소리 알람(운영 `on_watchdog_stale = both`) ② ROOT 환경을 안 읽어 cron 에서 그림 단계가 exit 127 ③ `board_sheet_gid` 무검증(0 = 남의 탭). -> 표식 뜻 · 허용 나이 3300 분 · ROOT 찾기 · gid 검사로 고침(2 라운드 승인).
- 곁에서 기록 : C 수정 커밋 셋의 꼬리 줄이 옛 서명이다(통합 때 그대로 둘지 정한다). `5779cf2` 만 단독으로는 시험 [31] 이 실패한다(3300 은 다음 커밋에).

**② 소급 읽기 배치 (지금 도는 것).**
- 스크립트 `/Data_ssd/LOG/daqboard-backfill/backfill.sh`(+ `stepcheck.py`). **도는 스크립트를 건드리지 않으려고 검토본 `b09d93a` 의 동결 사본 `~/DAQ/work-board-frozen`(detached)에서 돈다.** 8 G 메모리 상한 묶음 · nice 15 · ionice 2/7, PRD 읽기 전용. 단계 완결은 종료코드만이 아니라 단계 로그의 `run R : 새 줄 N · SKIP M (고른 것 K)` 줄과 끝 줄(crash · badrow · 실패) 개수로 판정한다(검토가 '추출기가 죽어도 rc 0' 을 잡은 결과) · 단계 앞뒤로 /scratch 마운트를 다시 본다.
- **03:26:40 시작**(01:11 에 알린 것보다 약 2 시간 15 분 늦음 -- 세션이 01:11 ~ 03:24 에 멈춰 있었다, 자료 영향 없음).
- 단계 순서 : 동굴 전부(cave-all) -> 야외 10 분에 1 개(outdoor-10min) -> 메인 1 시간에 1 개(main-60min) -> 파형 표본 둘(wave-source · wave-main) -> 표 -> 표식 `DONE1` -> 야외 전체(outdoor-full, 2 차) -> 표 -> 표식 `DONE2`. 읽을 양(plan, 00:54) : 동굴 29 런 33,770 · 야외 10 분 84 런 5,597 · 메인 92 런 2,744 · 야외 전체 84 런 55,709 · 파형 선원 6 런 17 서브런 · 메인 75 런 462 서브런. run 4324 는 '런 시작 시각을 모른다' 로 건너뜀(§11.163).
- 지금까지 : 동굴 03:26:40 -> 03:43:44(1,024 s) 끝, 런 29 · 고른 것 33,770 = 새 줄 33,770 · SKIP 0 · crash 0 · badrow 0 · 최대 RSS 508,492 kB. 야외 10 분 단계는 04:09:37 에 5,597 중 3,283(SKIP 26 건 전부 `notree` = run 4409 · 4441~4445, DB onlbit 0 인 부팅 실패 · 0 사건 런, 기대한 건너뜀), 04:13 로그 끝 run 4453. 속도는 이 구간에서 서브런당 약 0.87 s(산술) -- 동굴은 0.03 s. 예상 종료 : 1 차 합 약 2.5 ~ 3.5 시간 · 2 차(야외 전부) 약 7 ~ 9 시간 (산술, 추정).
- 출력 `/scratch/RunSummary/board/`(서브런 표 `subruns/<런>.tsv` 등) · 로그 `/Data_ssd/LOG/daqboard-backfill/backfill.log` · 단계 로그 `steps/` · 표식 `DONE1` · `DONE2`.
- 수집 영향 없음 : 03:54 · 04:13 heartbeat run 4503 정상(sub 995, ar 22.32 Hz), 가용 메모리 약 238 G, 알림 로그 1551 줄 그대로.
- **지금 도는 판은 고치기 전 판(`b09d93a`)이다** : 한 런이 추출기를 연달아 죽이면 그 단계의 뒤 런이 안 읽히고 rc 1 · 표식 없음으로 드러난다 -- 그때 범위를 나눠 같은 스크립트로 다시 돈다(이미 읽은 서브런은 건너뜀).

**③ 승인 전에 미리 해 둔 것(운영 무영향).** 사용자 구글 드라이브의 기존 그림 폴더에 이름만 맞춘 자리 파일 14 개(12-28 22:36, `64_board_layout.png` ~ `77_board_panel_rate_B_hist.png`, 1×1 흰 PNG 69 B -- 설계는 이것을 배포 단계에 뒀으나 먼저 만들었다, 무해: map 에 없어 아무것도 읽지 않는다. 폴더 · 파일 id 는 사실 파일 6 절) · 사이트 삽입 블록 생성기 `/Data_ssd/LOG/daqboard-embed/make_embed_v7.py`(v6 + '수집 현황' 탭, 임시 map 으로 시험 -- 그림 14 장 · 탭 9 개 · 새 주소 28 개 모두 http 200).

**④ 운영에서 바뀐 것 / 안 바뀐 것.** 무변경 : 운영 디렉터리(`dd724e6`) · crontab(15 줄) · `config/*.params` · `config/websummary.map`(63 줄) · 시트 · dqwatch 상태 · DAQ. 새로 생긴 것 : `/scratch/RunSummary/board/` 폴더 · 배경 배치 하나 · `/Data_ssd/LOG/daqboard-backfill/` · `/Data_ssd/LOG/daqboard-embed/` · 드라이브 자리 파일 14 개 · origin 에 계획 커밋 `b3036a6`. 매시 발행(websummary)은 `board/` 를 훑지 않는다(읽어 확인).
★ **소급이 끝날 때(표식 `DONE2`)까지 외장하드 백업 회차를 띄우지 말 것** -- 서버에 백업 세션 · 하드가 없는 것은 12-28 22:32 에 확인했으나, 다음 회차는 run 4380 이후(플라스틱 런)를 하드로 옮기고 서버에서 지운다(§11.250). 소급이 PRD 를 읽는 도중에 그것이 지워지면 안 된다.

**⑤ 이어받는 법.**
```
tail -5 /Data_ssd/LOG/daqboard-backfill/backfill.log
ls /Data_ssd/LOG/daqboard-backfill/DONE1 /Data_ssd/LOG/daqboard-backfill/DONE2     # 있으면 그 단계까지 끝
ls /Data_ssd/LOG/daqboard-backfill/steps/                                          # 단계별 로그 (rc · 새 줄 · SKIP · crash)
# 실패한 단계가 있으면 잠금이 풀린 뒤 범위를 나눠 같은 backfill.sh 를 다시 (읽은 서브런은 건너뜀)
# 다 끝나면 : git -C /home/frontend/DAQ/work-web worktree remove /home/frontend/DAQ/work-board-frozen
```

**⑥ 남은 것.** 그림 묶음 3 회전 결과 확인 · 재검토 -> 통합 가지 `board-integration`(실제 소급 표로 그림 14 장 · 수치 대조) -> 전체 검토(A 의 3 회전 수정도 여기서) -> 배포 : 병합 · push · 운영 pull -> 회차 1 회 -> `--init` 으로 map 77 줄 -> 시트 탭 `DAQ_daily` -> cron `13 2 * * *`(5 분 회차 · extwatch 분과 겹치지 않음) -> 현장 작업 기록 한 줄 -> 사용자 몫 둘(새 탭 웹 게시 1 회 · 사이트 삽입 상자 교체 1 회). 통합 때 확인할 것 : 서브런 0 의 `t_mid` 가 `run_summary` 의 `epoch_start` 보다 30 s 앞선 것(정의 차인지) · C 의 옛 서명 커밋 · 상한 래퍼 `DAQBOARD_MEMCAP` 이 cron 환경에서 도는지(`XDG_RUNTIME_DIR` 필요, Linger=no 라 재부팅 뒤 사용자 매니저가 없을 수 있음 -> `prlimit --as` 로 물러남, 추정).

**교훈.** ① 검토가 '추출기가 죽어도 rc 0' 을 잡았다 -- 긴 배치의 단계 판정은 종료코드 하나에 맡기지 말고 출력의 개수 줄로 대조한다. ② 도는 스크립트를 고치지 않으려고 검토본의 동결 사본(별도 worktree)에서 돌린다(§8 의 같은 이유). ③ 예고한 시작 시각이 2 시간 넘게 밀렸다 -- 시각은 '다음 확인 시각' 으로 적고 시작은 로그로 확인한다. ④ 검토 지적을 고친 판은 고치기 전 판으로 이미 도는 작업과 달라지므로 어느 판이 도는지를 기록에 남긴다.

### 2026-12-28 — Hermes 인수인계 반영 배포(자료 품질 감시 개선 · 현장 작업 기록 · 알림 1 차 진단) · 기준 재승인 '확정' · PC 밖 감시(extwatch) 구축 · 하네스 스킬 반영 · PMT 33 신호 케이블 재체결(부분 개선)

#### 11.265 ★★ 12-28 21:25 경 PMT 33(SADC ch13, 판 7) 신호 케이블 재체결 — 문턱 아래 신호 몫 0.48 → 0.12, 감시 판정 ALARM → WARN, 정상까지는 아님 (사용자 통보 12-28 21:27)

정본 : `/Data_ssd/LOG/harness/20261228_orchestrator_pmt33-cable-reseat.md`(서브런별 표 · 분포 · 방법 전문, ★ 이쪽이 우선). 수집 · HV · 설정 · crontab · 기준(dqwatch ref) 무변경, `--ack` 안 함, 메일 없음. 수치는 실측, 해석은 '추정', 손 계산은 '(산술)'.
사용자 원문 (21:27 경) : "pmt 33번 시그널 케이블만 재체결했어" -- 작업 시각 · HV · 다른 채널 · 수집 정지 여부에 대한 말은 없었다. 수집은 run 4503 그대로 이어졌다(감시자 health OK, hold · 알람 없음, USB 0 · 0 · 0).

| 시각 (12-28) | 사건 |
|---|---|
| 21:24:53 ~ 21:25:53 | run 4503 서브런 587 : 작업 흔적(ch13 비트율 9.33 Hz, 짝 ch12 4.23 Hz, 전체 28.5 Hz) |
| 21:25:53 ~ | 서브런 588 부터 ch13 문턱 아래 신호 몫이 내려감 |
| 21:27 경 | 책임자 통보 |
| 21:40 · 21:50 · 22:00 | dqwatch `S:P33:s_off50` "지금 ALARM (x7.2)" → "WARN (x1.8)" → "WARN (x1.2)" |

**전후 (독립 매크로 : PRD 의 `S_Triggered` · `S_ADC` 만 읽음). a = 전체 사건 대비 '비트 꺼짐 & S_ADC>50' 몫, b = 비트 꺼진 사건 대비(= dqwatch `s_off50`).**

| 창 | 사건 | ch13 a | ch13 b | ch13 비트율 | 전체 사건율 |
|---|---|---|---|---|---|
| 전 584~586 | 4,404 | 38.65 ± 0.73 % | 0.4757 | 4.59 Hz | 24.47 Hz |
| 작업 587 | 1,712 | 24.94 % | 0.3707 | 9.33 Hz | 28.53 Hz |
| 후 589~601 (21:26:53~21:39:53) | 17,840 | 11.54 ± 0.24 % | 0.1387 | 3.84 Hz | 22.87 Hz |
| 후 602~616 (21:39:53~21:54:53) | 20,188 | 9.64 ± 0.21 % | 0.1158 | 3.77 Hz | 22.43 Hz |

- 기준(승인값, run 4483) b = 0.0480. 12-09 재체결 직후(run 4482 서브런 1~8)는 a = 3.00 ± 0.17 %, 비트율 3.48 Hz(§11.248). 비트 꺼진 사건 S_ADC 중앙 50 → 36 ADC(12-09 뒤 25).
- 뒤 15 분이 앞 13 분보다 조금 낮다(서브런 사이 흩어짐 기준 1.87 ± 0.74 %p, 2.5σ, 산술). 더 내려가는 중인지는 밤사이 자료로(추정).
- dqwatch 지문 묶음 54~57 대 59 : `s_off50` 0.4736 → 0.1387. 알림은 닫히지 않았고(OK 아님, 해소 메일 없음) faultwatch 는 전부 OK.
- 다른 채널 : 짝 ch12 비트율 0.97 배 · `s_off50` 0.0092 → 0.0084, 나머지 28 채널 비트율 0.91~1.04 배 · `s_off50` 변화 0.018 이하 · 지연 변화 16 ns 이하. `s_tag_med` 가 1.2 배를 넘은 Type B 셋(ch23 · 27 · 25)은 이 지표가 창마다 흔들리고 재체결 전에도 경고가 있어 작업 영향으로 읽지 않는다(추정).

**현장 작업 기록(`/Data_ssd/LOG/fieldlog/fieldlog.tsv`) 두 줄.** 21:27:00 `cable`(run 4503, 시각은 통보 시각이고 실제 작업은 그 직전) · 21:51:16 `other`(**run 4504 표시, 새 작업이 아니다**). 둘째 줄은 **오케스트레이터 판단이고 사용자 지시가 아니다** : run 4503 에 `qa_t` 가 없어 run 4504 의 개입 창이 12-29 05:37 경부터라(산술) 21:27 줄이 창 밖이므로, run 열이 4504 인 줄을 남겨 내일 `dq_runqa` 에 실리게 했다. 첫 줄의 '서브런 589 경' 은 통보 시각 기준이고 자료로 본 흔적은 서브런 587 -- 둘째 줄이 정정을 겸한다.

**읽기.** 사실 : 초과분(기준 0.048 대비)의 79~84 % 가 없어졌다(산술) · 정상(기준 0.048, 12-09 의 3 %)까지는 아니고 dqwatch 는 WARN. 추정 : 접촉이 나아졌으나 완전하지 않다 -- 후보는 케이블 반대쪽 끝(PMT 베이스 가운데 BNC 또는 SADC 입력 쪽) · 케이블/커넥터 열화(12-09 재체결 4 일 뒤 재발한 이력) · 시간에 따라 더 가라앉는 중. 자료로는 못 가른다.
**분석 표시 구간.** run 4503 서브런 587(여유를 두면 586~588)은 작업 흔적, 588 부터 ch13 상태가 다르다. 그 전의 표시 구간은 §11.262 ③ · §11.250 그대로.
**하지 않은 것.** `--ack` · 기준 변경 · 문턱/HV/설정 · 메일(완전 해소가 아니라 '복구' 통보 조건이 아니다. **오케스트레이터 판단** : 12-29 11:37 경 로테이션 뒤 run 4504 첫 판정을 본 뒤 전문가 목록 + 책임자에게 한 통으로 정리, 사용자가 원하면 그때 보냄).
**남은 것.** 12-29 로테이션 약 45 분 뒤 run 4504 의 `S:P33:s_off50` 첫 판정(새 런은 pedestal 을 다시 잰다 -- 값이 달라지는지 미확인) · 밤사이 추이는 dqwatch 5 분 회차와 6 시간 재알림 · 다음 현장 방문 때 케이블 양 끝 재확인 또는 교체(사용자 판단).

**이어서 (12-29 04:1x) -- 재체결 효과가 줄고 있다 : 여섯 시간째 `s_off50` 이 다시 오르고 dqwatch 는 ALARM(x4.2).** 정본 `/Data_ssd/LOG/harness/20261228_orchestrator_pmt33-cable-reseat.md` 끝 '추가 (12-29 03:3x)'. 위 본문의 "ALARM → WARN(x1.2)" 는 재체결 직후 시점의 판정이고, 이 단락이 바로잡는다. 수집 · HV · 설정 · crontab · 기준 무변경, `--ack` 안 함, **이 건으로 보낸 메일 없음.**
- 지문 `fp/4503.tsv` `s_off50` 시간 평균(묶음 중간 시각 = 런 시작 11:37:57 + 60 s × 서브런) : 12-28 21 시 0.122 → 22 시 0.140 → 23 시 0.153 → 12-29 00 시 0.160 → 01 시 0.193 → 02 시 0.227 → 03 시 0.231(기준 0.048, 재체결 전 0.476). 묶음 59 ~ 93(35 개) 평균 0.1742. ch13 비트율은 재체결 직후와 같다(3.58 ~ 3.85 Hz) -- 비트율은 그대로인데 '비트 꺼진 사건의 신호 몫' 만 오른다.
- dqwatch `--status`(03:32) : `S:P33:s_off50` 12-26 11:36 부터 지금 ALARM(x4.2). 알림 로그 02:00:03 `dq_alarm` 6 시간 재알림 → 02:00:07 메일 rc=0(책임자 1 명) → '1 차 진단 띄움'이나 진단 메일은 따라 나가지 않았다(산출 폴더 · 로그 줄 없음 -- 추정 : 같은 열쇠 23 시간 중복 막기, 중복 막기가 로그를 안 남기는지는 소스로 확인 안 함).
- 읽기(사실, 산술) : 재체결로 줄었던 초과분의 약 36 % 를 되돌렸다((0.248 − 0.122) ÷ (0.476 − 0.122), 사실 파일 값). 12-28 23:42 의 '오르내리는 중' 이라는 말은 그 시점 10 분 묶음 몇 개로는 맞았고, 시간 평균으로 여섯 시간을 보면 오르는 중이다.
- 읽기(추정) : 접촉이 완전하지 않다(12-09 재체결 4 일 뒤 재발한 이력과 같은 방향) -- 케이블 반대쪽 끝(PMT 베이스 가운데 BNC 또는 SADC 입력 쪽) 또는 케이블 자체. 이대로 이어질지 · 밤 기온과 관계가 있는지는 이 자료로 말할 수 없다. **원인 미확인.**
- 곁들여 : 같은 시각 경고 열쇠 `S:P11:s_tag_med`(03:32 에는 `S:P11:s_ineff` 도)가 떠 있으나 조사하지 않았다.
- 다음 : 낮 동안의 시간 평균 · 12-29 로테이션(11:37 경) 뒤 run 4504 의 첫 판정 · 케이블 반대쪽 끝 재확인 또는 교체(현장, 사용자 판단).

#### 11.264 ★★★ 12-28 10:5x~17:1x : 승인 -> 통합 가지 배포 두 번(운영 2f3caca · bebe8af) · 기준 276 개 전부 확정 · 1 차 진단 켬 · PC 밖 감시 PC 쪽 가동(구글 쪽 1 회 설치는 사용자) (사용자 요청 12-28, 코드 갈래 21 회째)

정본 : `/Data_ssd/LOG/harness/20261228_orchestrator_deploy-and-extwatch.md`(§0~§10, ★ 이쪽이 우선) · 배포 순서 `20261228_orchestrator_dq-deploy-plan.md` · `20261228_code-engineer_extwatch.md` · `20261228_code-reviewer_extwatch.md` · 운용 `docs/EXTWATCH.md` · `docs/ALARM.md` §7~§9 · `docs/DQWATCH.md` §4. 수치는 거기서, 해석은 '추정', 손 계산은 '(산술)'. 메일 없음(배포는 사건이 아니고 책임자가 세션에 있다). 수집 · 하드웨어 · DAQ 설정은 건드리지 않았다.

사용자 원문 (12-28 10:5x) : "승인할께, 배포해주고 외부감시도 같이 진행해줘."
**오케스트레이터 해석(사용자가 항목별로 말한 것이 아니다)** : A 통합 가지 배포 · B 기준 재승인 '확정' 표기(넓어지는 열쇠 19 개 포함) · C 1 차 진단 켜기 · D 배포를 현장 작업 기록 한 줄로 · PC 밖 감시 구축. 하지 않은 것(결정 그대로) : PMT 33 알림 `--ack` 안 함 · 자료 품질 알림은 책임자만 · PMT A 신호선 작업 여부(사용자가 확인 중).

**① 시각표** (KST, 12-28)

| 시각 | 한 것 | 결과 |
|---|---|---|
| 10:59 ~ 11:06 | 되돌릴 기준 기록 · 병합 `--no-ff` (`dq-integration` 8de2c98) · 시험 9 벌 · push | 병합 커밋 **2f3caca**, 충돌 0 |
| 11:37:57 | (평소) run 4502 → 4503 로테이션, 간격 42 초 | 11:45 rotate 메일 책임자 rc 0, 4502 완결 1440/1440 |
| 12:00 ~ 12:20 | (옛 코드) run 4503 새 런 알림(PMT 33) · 런 QA 줄 | mail rc 0, 책임자 1 명 |
| **12:20:41** | **운영 pull fcf2f8e → 2f3caca** | rc 0 · 34 파일 +3,351 −116. 옛 코드가 run 4503 런 QA 를 쓴 뒤로 일부러 미룸 |
| 12:25 ~ 12:30 | 새 코드 첫 5 분 회차 · 새 추출기 첫 회차 | `summary.txt` 생김, 알림 0, 추출기 매크로 다시 컴파일(116,872 → 116,976 B) |
| 12:32 ~ 13:06 | 기준 · 상태 사본 → 옛 지문 옆으로 → run 4230 서브런 0~599 다시 뽑기(조각 셋 356 · 365 · 345 초) → 재승인 네 번(`--confirmed`) | ② |
| 13:24:18 | 운영 params 에 `triage_enable = 1` · `triage_dedupe_h = 23` | 168 → 171 줄, 사본 `.bak-20261228-triage` |
| 13:35:44 ~ 13:36:10 | extwatch 병합 **bebe8af** push · **운영 pull 2f3caca → bebe8af** | rc 0 · 9 파일 +1,602 −1 |
| 13:49 ~ 13:51 | extwatch `--init` · `extwatch_enable = 1` · 손 회차 · `--install-cron` | crontab 주석 아닌 줄 14 → 15 (`2-59/5`), 사본 `~/crontab.bak-20261228135106` |
| 13:35 · 15:52 · 17:08 | 현장 작업 기록 세 줄 | ④ |
| 16:08 | 운영 점검(읽기 전용) | 운영 HEAD bebe8af · run 4503 sub 270 · 알람 없음 · 알림 로그 새 줄 0 · 메일 큐 0 |

배포 두 번의 시험 근거 : 병합 커밋을 `git archive` 사본(8 G 상한 묶음, 한 번에 하나)에서 dqjudge-state 121 / **1** · dqwatch 121 · dq-fieldlog-integ 8 · triage 121 · fieldlog 63 · chainwatch-fieldlog 63 · chainwatch-watchdog 128 · daq-notify-queue 58 · websummary 23/23, 실패한 한 건은 시험 [21]이 `git show 413632a:…` 로 옛 판정기를 꺼내는데 사본에 이력이 없어서였다(코드 결함 아님) -> 이력 있는 clone 에서 **126 / 0**(11:05:54). extwatch 는 코드 갈래에서 `tests/extwatch.test.sh` 104 / 0 · daq-notify-queue 58 / 0 · 변이 9 종 전부 잡힘, 검토 3 라운드 승인(막는 지적 : 자격증명 없는 회차의 흔적 · 감시 스크립트의 종료코드 · `--no-notify` 회차가 알림 표식을 남김 -- 전부 고침).

**② 기준 재승인 '확정'** (13:05:35 ~ 13:06:21)
- 네 호출 : `--bless --part fadc --confirmed`(run 4230 서브런 0~599, 새 추출기 · 열쇠 30 · 기준 파형 600 묶음) · `--part sadc`(run 4483 서브런 0~1439 · 열쇠 210 · **넓어진 열쇠 19 개 = 미리 보인 목록과 같음**, Type B 17 + Type A 2) · `--part glob`(열쇠 1 + `ref/ped.tsv` 34 채널) · `--part cfg`(cfgid 793d6264 · 열쇠 35).
- 결과 : `ref/persistent.tsv` 241 줄 · `ref/cfg-793d6264.tsv` 35 줄 **전부 `confirmed`**. 기준이 있는 열쇠 **274 → 276**(+ `F:c0:f_dist` 0.00395228 · `F:c1:f_dist` 0.00259087). 옛 기준은 `/Data_ssd/LOG/harness/dqwatch-before-rebless-20261228/`, 옛 run 4230 지문은 `/Data_ssd/LOG/dqwatch/old-extractor-20261228/`. 새 지문 합 200,400 줄(F 31,200 · S 162,000 · G 6,600 · B 600) = 사전 연습과 같음.
- 기준값 이동(견줄 수 있는 274 개) : 경고 폭의 5 % 안 251 · 10 % 넘음 15(전부 판 검출기 Type B 의 신호 크기 · 놓친 몫) · 기준값 자체가 3 % 넘게 바뀐 것 17. 큰 것 `S:P17:s_tag_med` 861.5 → 932.327.
- 재승인 뒤(14:08:59) : 열쇠 303 · 기준 있음 276 · **판정 범위 270 / 303 (89 %)** · **알림 중 1 = `S:P33:s_off50`**(12-26 11:36 부터, 값 0.4637 대 기준 0.0480, ×8.3) · **경고 1 = `S:P11:s_tag_med`**(452.55 대 기준 525.441, −13.9 % (산술), 고유 폭 ±12 %) · 판정 못 함 33(동굴은 타겟 pulse 가 없어 파형 지표 7 × 4 + f_dist 4 + f_bal 1). 재승인 전에 PMT 17 등에서 나던 경고는 사라졌고 남은 경고는 PMT 11 의 실제 감소 하나.
- 화면 표시 둘은 남아 있다(막지 않음) : 공통 기준 줄에 '확정' 표시 없음 · f_dist '판정 못 함' 사유 문구.

**③ 알림 1 차 진단(triage)** — 13:24:18 부터 켜짐
- 설정 : `triage_enable = 1` · `triage_dedupe_h = 23`(같은 열쇠는 23 시간에 한 번 — **오케스트레이터 판단**, 기본 6 시간이면 PMT 33 재알림마다 하루 4 통). 나머지 기본값(sonnet · low · 300 s · 호출당 0.50 달러 · 하루 12 회 · 책임자만).
- 동작(운영 소스 `scripts/daq-notify.sh` · `scripts/triage.sh` 로 확인) : 본 알림을 큐에 넣은 **뒤에** `setsid` 로 뒤에서 띄운다. 도배 방지로 빠진 알림에는 진단도 안 붙는다.
- 시험 호출 1 회 `--no-mail`(13:25:46 ~ 13:26:24) : 38 초 · 0.167904 달러 · Claude rc 0 · 메일 안 보냄. 진단문은 런 QA 줄을 맞게 인용했으나 'SADC 계수 정체' 를 의심 항목으로 적었는데 **정상**이다 : SADC 는 1,024 사건 묶음으로 읽혀 heartbeat 의 `SADCDAQ n=` 이 계단처럼 오른다(13:27 ~ 13:28 실측 145,344 → 146,368 → 146,368). **1 차 진단문은 힌트이고 사실로 옮기지 않는다.**
- 관찰 : `--no-mail` 시험 호출도 중복 막기 줄을 남기고, `daq-notify.sh --dry-run` 이 알림 로그에 event 줄(1543 번째)을 남긴다(메일 없음) -- 후속.

**④ 현장 작업 기록(fieldlog)** — `/Data_ssd/LOG/fieldlog/fieldlog.tsv`(append-only, 머리 2 줄 + 3 줄)
- 손으로 : `scripts/fieldlog.sh add --kind <field|hv|cable|power|usbreset|notice|threshold|config|…> --what '<무엇을>'`(런은 heartbeat, 지난 일은 `--when`), 읽기 `list --last N` · `--status`. 자동 줄 : chainwatch(hold · 재부팅 · 감시자 정지/시작) · usb-recover · pdu-power · NOTICE_CODE_RUN. 5 분 회차 사이에 끝난 짧은 손 작업은 자동 줄이 안 남는다 -> 손 한 줄이 정본.
- 오늘 세 줄 : 13:35:37 `manual · config · 4503`(배포) · 15:52:36(extwatch 배포) · 17:08:08 `manual · config · 4504`.
- ★ **첫 배포의 하루 공백** : `dq_runqa` 는 직전 런의 런 QA 시각(`qa_t`)부터의 개입을 센다(`tools/dqwatch/dqjudge.py` `interventions()`). run 4503 의 런 QA 는 옛 코드가 12:20:01 에 써서 `qa_t` 가 없다(17:06 `state.json` 항목 키 last_group · lastv · ngroups · qa_bad · qa_done) -> run 4504 의 개입 창은 '런 시작 6 시간 전부터'(12-29 05:37 경, 산술)가 되어 앞의 두 줄(run 열 4503)은 창 밖이다. 그래서 **세 번째 줄을 run 4504 로 표시해 남겼다 — 오케스트레이터 판단이다, 사용자 지시가 아니다**(run 열이 그 런이면 창과 무관하게 실린다). 기대(추정) : 12-29 11:37 경 로테이션 뒤 약 45 분에 책임자에게 `dq_runqa` 한 통(소리 없음) + 평소의 PMT 33 새 런 알림. **12-29 에 왔는지 확인할 것.** `state.json` 은 손으로 고치지 않았다.

**⑤ PC 밖 감시(extwatch)** — PC 쪽 완료, 구글 쪽 1 회 설치는 사용자
- 구성 : 전용 구글 스프레드시트의 탭 `DAQ_heartbeat`(소유 = 사용자, 프로젝트 서비스 계정이 편집자). PC 가 5 분마다(`2-59/5`) `A1:H2` 를 쓰고, 구글 Apps Script 가 10 분마다 A2 가 바뀌는지 보고 `J2:L2` 에 적는다. 사람은 `N2` 에 일시 정지 사유. 시트 id 는 어디에도 적지 않는다.
- 코드(병합 bebe8af, 9 파일) : `scripts/extwatch.sh` · `tools/extwatch/extwatch_push.py` · `tools/extwatch/heartbeat_watch.gs` · `docs/EXTWATCH.md` · `tests/extwatch.test.sh` · `scripts/daq-notify.sh`(사건 셋) · `config/notify.params.example` · `docs/ALARM.md` §7.
- PC 쪽 알림 셋(책임자만 · 소리 없음, `mail_expert_events` 에 안 넣음) : `extwatch_push_fail`(쓰기 실패 30 분 넘음, 망 단절로 알려져 있으면 안 보냄) · `extwatch_gs_stale`(구글 쪽 확인 칸이 40 분 넘게 안 바뀜, 한 번도 본 적 없으면 안 보냄, 24 시간마다) · `extwatch_gs_ok`. 구글 쪽 메일(제목 `[RENE DAQ·구글] …`) : A2 가 20 분 넘게 안 바뀌면 '소식이 없습니다'(6 시간마다 '(계속)') · 돌아오면 '돌아왔습니다' · 하루 20 통 상한(KST).
- 시트에 실리는 것 : 시각 · 런 · 단계 · 서브런 · 가장 낮은 계수율 · SSD 여유 · 알림 토큰 · 메일 길 상태 · 요약 나이. **안 실리는 것** : 메일 주소 · 자격증명 · IP · 계정 이름 · 호스트 이름 · 홈 경로(13:50:49 실제 줄로 확인 : 행 수 2, 그런 꼴 0 건).
- 상태(17:06 `scripts/extwatch.sh --status`, 망에 닿지 않고 자기 상태 파일만 읽는다) : 켜짐 예 · 마지막 성공 17:02:02(seq 40) · 연속 실패 0 · 구글 쪽 확인 **'한 번도 못 봤다'** · pause(N2) 없음 · cron 등록됨 · 운영 표식 '이 판은 운영'. 13:52:03 부터 회차 전부 OK(seq 2 ~ 41 확인).
- **사용자가 할 것(1 회, `docs/EXTWATCH.md` §3)** : 그 시트 → 확장 프로그램 → Apps Script → `tools/extwatch/heartbeat_watch.gs` 전체 붙여넣기 → 저장 → (선택) 스크립트 속성 `MAIL_TO` → `setup` 실행 → '확인되지 않은 앱' → 고급 → 프로젝트로 이동 → 동의 화면의 항목을 **전부 선택** → '설치했습니다' 메일. 그 뒤 PC 에서 `--status` 의 '구글 쪽 확인 : 마지막으로 바뀐 것을 본 지 N 분' 으로 확인.
- 못 가르는 것 : PC 꺼짐 · 사이트 망 단절 · cron 멎음은 구글 쪽에서 서로 구별 못 한다. 일부러 PC 를 끌 때는 시트 `N2` 에 사유(구글이 메일을 안 보냄), 켠 뒤 비움. **끄는 순서** : 구글 `uninstall` 먼저, 40 분 안에 PC `extwatch_enable = 0`(구글이 서면 이것도 선다).
- 검토 참고(막지 않음) : 알림 시간 초과 때 자식 메일러가 남아 메일이 겹칠 수 있음(추정) · 하루 상한에 걸린 '소식 없음' 은 다음 날 6 시간 재알림까지 미뤄짐 · 잠금 폴더를 못 만드는 회차는 로그 없이 rc 0 · 멈춤 파일 사유의 사람 이름은 가리지 않음.

**⑥ 운영에서 바뀐 것 (전부)**

| 무엇 | 전 → 후 |
|---|---|
| 운영 저장소 | fcf2f8e → 2f3caca(12:20:41) → bebe8af(13:36:10). 사이트 전용 미커밋 4 · 추적 안 됨 7 그대로. 이 기록 커밋의 pull 은 아래 '운영 pull' 줄 |
| `config/notify.params` | 168 → 174 줄(triage 3 줄 · extwatch 3 줄), 0600, 사본 `.bak-20261228-{triage,extwatch-a,extwatch-b}` |
| crontab | 주석 아닌 줄 14 → 15(extwatch `2-59/5`) |
| `/Data_ssd/LOG/dqwatch/ref/` · `fp/4230.tsv` · `wf/4230/` | 기준 네 파일 재승인(274 → 276 열쇠, 전부 confirmed) · run 4230 지문을 새 추출기 것으로 |
| 새 폴더 | `/Data_ssd/LOG/{fieldlog,triage,extwatch}/` · `/Data_ssd/LOG/watchdog/summary.txt` |
| 알림 로그 | 미리보기 한 줄(1543 번째, 메일 없음) |
| 사용자 구글 드라이브 | 스프레드시트에 탭 `DAQ_heartbeat`(5 분마다 2 행 갱신) |
| 사용자 홈 | 시험 찌꺼기 1 바이트 파일 `crontab.bak-*` 37 개 삭제(하나하나 1 바이트임을 확인한 뒤, extwatch 시험이 HOME 을 안 바꾸고 `--install-cron` 을 부른 것) |
| 기준 덱 | https://claude.ai/artifact/9TDHvHtXBesHaJUTSu723d Version 22 → 23(26 장, 비공개) |

오래 도는 운영 스크립트 셋(rcmon · dataflow · postrun)은 옛 inode 를 붙들고 있다 -- 새 코드는 다음 기동 때. 되돌리기 : 코드는 work-web 에서 `git revert -m 1 <병합 커밋>` → push → 운영 pull(운영에서 `git reset` 금지) · 기준은 `dqwatch-before-rebless-20261228/ref/` 를 되돌림 · 지문은 `old-extractor-20261228/` · 1 차 진단은 `triage_enable` 줄을 지움 · PC 밖 감시는 구글 `uninstall` 뒤 `extwatch_enable = 0`.

**⑦ 하네스 반영** (커밋 `aa8dd0f` · `8a43543`) : 스킬 여섯(daq-status-check + `scripts/status.sh` 세 절 · daq-incident-playbook · veto-threshold-change · ops-record-and-notify · rene-code-change · rene-daq-orchestrator)과 에이전트 정의 둘(daq-incident-responder · threshold-change-operator)에 현장 작업 기록 · 1 차 진단 · PC 밖 감시와 '운영 pull 도 개입이다' 를 넣었다. `docs/DQWATCH.md` §4(qa_t 가 없을 때의 6 시간 대체 규칙) · `docs/ALARM.md` §9(운영 반영).

**⑧ 교훈**
1. **배포도 개입이다.** 새 코드가 만든 첫 산출(첫 회차 · 첫 런 QA · 첫 알림 · 첫 진단)을 본 뒤에 끝낸다. 새 코드의 상태 칸을 옛 코드가 쓴 상태로 넘겨받는 첫 주기를 순서 문서에서 따로 볼 것(이번에 `qa_t` 공백).
2. git 이력을 읽는 시험(dqjudge-state [21] · autonomy-drill · postrun-lowrate)은 `git archive` 사본이 아니라 clone 에서.
3. 시험이 `$HOME` · crontab 에 쓰는 명령(`--install-cron`)을 부르면 HOME 도 격리한다.
4. 빈 환경변수는 `${X:-기본}` 을 끄지 못한다 -- 가짜 알림기는 기록기 경로로 넘긴다(검토 3 라운드 probe 가 사본의 진짜 `daq-notify.sh` 를 불렀고 운영 표식 가드가 막아 메일 · 큐 0).
5. 운영 알림 로그를 크기 · mtime 으로 견주는 시험은 진짜 줄(11:45 rotate)에 깨진다 -- 관련 사건 줄 수로 센다.
6. 운영 폴더 사본에서의 사전 연습이 값을 미리 정했다(지문 md5 · 넓어진 열쇠 19 개 · 조각당 6 분 안팎 모두 같음).
7. 1 차 진단문은 '추정' 으로 읽는다(정상 동작을 이상으로 읽었다).
8. 운영 pull · 설정 편집은 5 분 회차 경계와 extwatch 분(:x2 · :x7)을 피한다.

**⑨ 남은 것**

| 누가 | 무엇 |
|---|---|
| ✅ 사용자 | 구글 Apps Script 1 회 설치(⑤) -- 12-28 17:24 `setup` 실행, 17:27 PC 가 확인(§11.264 이어서) |
| 사용자 · 현장 | PMT 33 신호 케이블 재체결(이번 주), 뒤에 `scripts/fieldlog.sh add --kind cable --what 'PMT 33 신호 케이블 재체결 (현장)'` 과 첫 런의 런 QA 확인 ★ 12-28 21:25 경 재체결함 → §11.265 |
| 사용자 | PMT A 신호선 작업 여부 답(확인 중) · PMT 11 현장 확인(HV `#11-11` · 베이스 · 단자 · 케이블 · 광결합) |
| 세션 | 12-29 11:37 경 로테이션 뒤 `dq_runqa` 가 왔는지 · 18:00 뒤 첫 실제 1 차 진단 · Apps Script 설치 뒤 J2 가 바뀌는지 |
| 후속(막지 않음) | 상태 화면 '확정' 표시 · f_dist 사유 문구 · `qa_t` 첫 배포 공백 메우기 · `daq-notify.sh --dry-run` 의 event 줄 · `--no-mail` 시험 호출의 중복 막기 줄 · triage 플레이북(SADC 묶음 읽기) + dq 사건 규칙 · extwatch 검토 참고 넷 · `tests/extwatch.test.sh` 의 HOME 격리 · 강제 다시 뽑기 옵션 · 기준선만 따로 승인하는 `--part` |
| 설계 초안 · 승인 대기 | 시간에 따라 갱신되는 모니터링 페이지(이벤트 레이트 날짜 추이 · 비토 패널별 레이트 · 3차원 구조 채널별 일평균 레이트, 사용자 12-28 요청) -- 설계 `docs/superpowers/specs/2026-12-28-monitoring-page-design.md`, 시제품 진행 중, 운영 설치 없음, 사용자 승인 전 (§11.264 이어서) |

**⑩ 18 시대 관찰** : 첫 실제 1 차 진단은 18:00 경 PMT 33 6 시간 재알림 뒤에 돌 것으로 본다(추정 : 실제 dq 알림은 상세 파일의 '열쇠 :' 줄로 열쇠 `dq_alarm|S:P33:s_off50` 를 만들어 시험 호출의 `dq_alarm|run4503` 와 다르다). 관찰은 사실 파일 §10.5 에 아직 없다 -- 관찰 대기(추정).

**이어서 (12-28 17:2x~18:0x) — PC 밖 감시 양쪽 확인 · 첫 실제 1 차 진단 · 모니터링 페이지 설계 초안.** 정본 `/Data_ssd/LOG/harness/20261228_orchestrator_deploy-and-extwatch.md` §10.5 · §10.6. 메일 없음(자동 메일 둘이 이미 갔다). 수집 · 설정 · crontab · 시트 무접촉. 해석은 '추정' · '오케스트레이터 판단'.
- **구글 쪽 설치(⑤ 의 사용자 몫) 완료.** 17:21:49 첫 실행이 `TypeError: Cannot read properties of undefined (reading 'fmt')` · `decide @ Code.gs:44` 로 실패 -- 편집기의 함수 선택 목록이 파일의 첫 함수 `decide`(`tools/extwatch/heartbeat_watch.gs` 40 행)를 기본으로 잡아 값을 넘겨받는 판단 함수를 인자 없이 실행한 것(트리거 · 메일 · 시트 쓰기 없음 = 아무것도 설치되지 않음). 17:24 `setup` 실행 → 구글이 '[RENE DAQ·구글] PC 밖에서 보는 장치를 설치했습니다' 메일을 책임자 1 명에게. 설명서 `docs/EXTWATCH.md` §3 5 번 아래에 한 줄 보강(커밋 `406bd9f`).
- **양쪽 확인.** 17:27:01 PC 회차(seq 45)가 구글 쪽 확인을 처음 읽음(값 1798446280288 = 17:24:40 KST) · `scripts/extwatch.sh --status` '구글 쪽 확인 0 분'. 구글의 10 분 주기 확인 값 17:37:42 (PC 가 17:42:01 에 봄) · 17:47:41 (18:01 에 '9 분 전에 바뀐 것을 봄') → 구글 쪽 주기 트리거가 실제로 돈다. PC 쪽 회차 seq 2~51 (13:52~17:57) 전부 OK, 연속 실패 0, pause(N2) 없음. 아직 못 본 것 : '소식 없음' 메일이 실제로 가는 경로(일부러 끊어 보지 않았다) · `sendTestMails` 는 실행하지 않음.
- **첫 실제 1 차 진단.** 18:00:03 dq_alarm 6 시간 재알림(PMT 33, 열쇠 `S:P33:s_off50`, run 4503) → 18:00:09 메일 rc=0(책임자 1 명) → 같은 시각 진단 시작(열쇠 `dq_alarm|S:P33:s_off50`) → 18:00:32 진단 메일 rc 0, 제목 '1 차 진단 : dq_alarm run 4503 — DAQ는 정상이고 PMT 33 한 채널의 접촉·빛샘 이상이 유력합니다.'. 23 초(Claude 17.6 초) · 0.152516 달러 · 걸린 규칙 2 개 · 증거 44,818 B · 출력 2,418 토큰 · Claude rc 0, 산출 `/Data_ssd/LOG/triage/20261228-180009_dq_alarm`. 인용한 값 : s_off50 기준 0.04802 → 0.4512 (×8.1) · fadc_ar 22.1792 · sadc_ar 22.1774 · TCB `is aligned` 8 · LIBUSB 0. `scripts/triage.sh --status` 지난 24 시간 2 회(13:25 시험 + 이번).
- **오케스트레이터 판단** : 결론은 기록과 맞다(DAQ 정상, PMT 33 접촉 문제 쪽). 다만 '12-26 11:36 전후에 누가 무엇을 했는지 확인' 하라는 대목은 dqwatch 가 그 상태를 보기 시작한 시각을 사건 시작으로 읽은 것이다 -- 실제 재발은 12-13 아침 · 12-19 오후(§11.262 ③). 진단문은 힌트라는 규칙 그대로. 같은 열쇠는 23 시간에 한 번이라 다음 PMT 33 재알림(00:00 · 06:00 · 12:00)에는 진단이 안 붙고 12-29 17:00 이후 재알림부터다(산술).
- **정정** : §11.142 '★ 2026-12-28 17:1x 기준' 의 'ar 19.5 Hz 안팎' 은 순간값(PC 밖 감시 줄의 값)이었다. 평균은 22.2 Hz(17:25 heartbeat FADC ar 22.1894).
- **모니터링 페이지(진행, 배포 전).** 사용자 12-28 저녁 원문 : "모니터링 페이지는 권고대로 진행해줘, 다만 이벤트 레이트를 파악할수있는 그림들이 있었으면 좋겠어. 메인타겟에서 비토 트리거를 제외한 이벤트들의 레이트를 날짜에따라 양상이 얼마나 바뀌는지,  비토 검출기도 각 패널마다 이벤트 레이트가 어떻게 되는지.  조금더 욕심내자면, 검출기 3차원 구조를 이미지로 띄워서 각 채널마다 일일 이벤트 평균 레이트가 어떻게 되는지 날마다 업데이트 될수있도록 보여주는 것도 있으면 좋을것 같아. 다른 클로드에서 검출기 모양을 캐드로 만든 자료를 참고해도 좋을것 같아 https://github.com/cpnr/renecad 여기야". 사전 조사 `/Data_ssd/LOG/harness/20261228_monitor-analyst_monitor-page-recon.md`(CAD 상자 표 `/Data_ssd/LOG/harness/20261228_monitor-page-recon/cad_boxes.tsv`) · 설계 초안 `docs/superpowers/specs/2026-12-28-monitoring-page-design.md`(커밋 `a65aeb1`). 확인된 것 : CAD 저장소는 메인 검출기 하나만 담고 판 이름과 DAQ 판 번호 · 채널 · PMT ID 의 대응이 없다 · 새 그림은 64 번부터 · 날짜 × 채널 율은 메인 4238~4379 와 야외 대부분에 없어 한 번 소급 읽기가 필요하다 · 이 PC 의 ROOT 에는 opengl 이 없어 3차원 그림은 직접 투영으로 그린다. 설계 문서 독립 검토와 새 그림 세 가지의 예시(시제품) 진행 중. **사용자 승인 전 -- 운영에는 아무것도 설치하지 않았다.**

**이어서 (12-28 18:1x~18:3x) — 모니터링 페이지 설계 문서 갱신 · 예시 그림 페이지 · 사건 종류(EventType) 정의 확인 (★ 여전히 승인 전, 운영 설치 없음).** 정본 `/Data_ssd/LOG/harness/20261228_orchestrator_monitor-page-design-update.md`. 메일 없음. 수집 · 설정 · crontab · 시트 · 드라이브 무접촉. 앞 단락의 "독립 검토와 예시 진행 중" 은 시간순 기록으로 두고 결과는 여기.
- **설계 문서 갱신** 커밋 `d1bdea3`(162 → 173 줄, 한 파일 +28 −17, 상태는 그대로 '사용자 승인 전'). 예시 그림 10 장(n1 타겟 율 · n2 판별 율 런 단위 6 장 · n3 동굴 판별 율 일별 · n4 동굴 배치 약도 + 채널 율 · n5 메인 배치) 원본 `/Data_ssd/LOG/harness/20261228_daqboard-proto2/png/`, 비공개 예시 페이지 `https://claude.ai/artifact/STL2b6bF3rCdY5PDwc8Ey7` Version 2(Version 1 은 run 4237 · 4239 의 낮은 점을 '기존 표가 낡았을 수 있다(추정)' 로 적었으나 틀려 정정, 소급 시간 문구도 '먼저 재서 알린다' 로). 첫 예시 묶음 주소는 앞 단락 기록 그대로. 시제품 값 : 판 AND 를 PRD 에서 직접 센 값이 dqwatch 지문의 `s_pair × n` 과 28,716 사건 · 30 채널 모두 차이 0, 그림 한 장 다시 그리기 1.2~1.9 s · ROOT 최대 RSS 550~570 MB.
- **`EventType` 은 트리거 비트가 아니라 값으로 정해진다** (`DAQ_cup/production/Code/production_from_merged_v3_5v.cc` 153 · 208 행, 읽기만) : 타겟 파형 − pedestal 이 `Fthr` 를 넘으면 1, veto 채널 하나라도 `S_ADC` 가 그 채널 문턱값을 넘으면 +2(1 타겟만 · 2 veto 만 · 3 둘 다). 메인 기간(run 4237~4379) 1 시간 이상 런 75 개의 율 [Hz] 최소 / 중앙 / 최대 : type 1 76.7 / 181.3 / 187.7 · type 1 + 3 180.5 / 187.4 / 194.6 · type 3 몫 중앙 0.035. 0.15 를 넘는 런은 둘뿐 : run 4237 type 1 89.6 · type 1 + 3 192.8 · 몫 0.535 · veto 만 894 / run 4239 76.7 · 193.9 · 0.605 · 792 (이웃 4238 · 4240 · 4244 는 type 1 184~188, 몫 0.035~0.036). 두 런은 타겟 감소가 아니라 type 3 쪽으로 옮겨 간 것이다. 원인은 mode 2 가드가 veto 채널을 뺀 런(4237 은 7,382 서브런에서 ch 2·3·7·13·16·20, 4239 는 7,701 서브런 59 % 에서 ch 2·7 — §11.200 · §11.251)이라 기준선이 문턱 위로 올라간 채널이 사건마다 veto 표시를 붙인 것으로 본다(추정, 서브런 단위로 대조 안 함). 운영 표 run_summary 의 run 4240 행은 낡았고 4241~4246 행이 없다(§11.250 기록 그대로).
- **독립 검토가 남긴 사용자 질문 둘** : ① 소급 읽기는 PRD 를 읽는데 다음 외장하드 백업 회차가 run 4380 이후를 하드로 옮기고 서버에서 지운다(4222~4379 는 제외 목록) — 백업 회차를 소급 뒤로 미룰 수 있는가, 소급 밀도 ② 야외 기간(run 4380~4469, ok 56 런 · 설정 18 종 · 계수율 11.7 Hz~8.4 kHz, 일부 런은 Type A 나 B 를 문턱 500000 으로 뺌)의 판별 율 이력이 필요한가, 필요하면 설정 구간별로 끊을지. 프로젝트 파일이 답한 것 넷(설계에 반영) : 파형 지표 이력에 선원 런 4223~4234 포함 · clean single 의 run 4237~4246 은 분석 작업 자리 표에서 한 번 읽기 · 기간 경계는 배치 색인에서 · 이력의 현장 작업 표식은 12-28 이후만.
- **설계에서 바뀐 결정(오케스트레이터 판단, 사용자 확인 대상)** : 타겟 율에 type 1 + 3 병기 · 소급을 승인 뒤 맨 먼저 하고 서버를 떠날 런(run 4380 이후)은 촘촘히(동굴 전 서브런, 야외 10 분에 1 개), 남는 메인 기간은 1 시간에 1 개, 걸리는 시간은 런 하나로 먼저 재서 알린다 · 하드로 나가는 런의 서브런 표 · 일별 표 사본을 `/Data_ssd/LOG/` 아래에 보존 · 일별 표의 열쇠는 날짜 × 설정 · 야외 이력은 오래 받은 설정 구간만 세로축을 따로, 트리거에서 뺀 판은 '제외' 표시.
- **남은 것** : 사용자 설계 승인 + 질문 다섯(백업 회차 시점 · 야외 이력 · 동굴 배치 · 메인 검출기 판 ↔ CAD 자리 · (선택) 과거 현장 작업 표식). 승인 전에는 crontab · 드라이브 자리표시 파일 · 시트 탭 · 백업 제외 목록 어느 것도 바꾸지 않는다.


### 2026-12-27 — Hermes 인수인계 반영(자료 품질 감시 개선 · 현장 작업 기록 · 알림 1 차 진단, 배포 전) · 메인 검출기 분석 마감(10 단계, 사용자 결정 둘) · 분석 덱 세 벌(과정편 · 주요사항편 · 수집·감시 발생 사항) · 기대 관측 IBD 3~7 MeV 창 몫 표기 0.582 · 자료 품질 감시(dqwatch) · 감시의 감시 배포 · PMT A 시작 시각 정정(06-14 14:36) · PMT 33 재발 시점 정정(12-13)

#### 11.263 ★★ 12-27 20:5x~12-28 00:1x : Hermes 인수인계를 모니터링 설계에 반영 -- 자료 품질 감시 개선 · 현장 작업 기록 · 알림 1 차 진단 세 갈래와 통합 가지, 소급 시험 결과 (★ 배포 전 -- 코드는 worktree 에만 있고 운영은 413632a 그대로, 사용자 승인 대기) (사용자 요청 12-27, 코드 갈래 18 · 19 · 20 회째)

정본 : `/Data_ssd/LOG/harness/20261227_orchestrator_hermes-handover.md`(★ 이쪽이 우선, 뒤 절이 앞 절을 고친다 -- 소급 시험 수치는 §8.25 · §8.26 이 최종) · 구현 · 검토 보고 `20261227_code-engineer_{dqwatch-handover,fieldlog,alert-triage}.md` · `20261227_code-reviewer_{dqwatch-handover,fieldlog,alert-triage}.md` · 소급 시험 틀 `20261227_dqwatch-retro2/` · 덱 원본 `/Data_ssd/LOG/analysis/slides-20261227/d4/`. 통합 가지의 구현 · 검토 보고는 아직 없다. **수집 무접촉(run 4502), 메일 없음(사건이 아니고 책임자가 세션에 있다).** 수치는 정본 그대로, 해석은 '추정', 손 계산은 '(산술)'.

사용자 원문 (12-27) : "계속 진행해줘/scratch/Analysis/main-v1/hermes-20261227/HANDOVER.md 를 읽고 모니터링 설계에 반영해줘. 운영 배포 전에 소급 시험 결과를 먼저 보고해줘." · "1. 케이블작업은 이번주중에 진행할께 일단 재체결전까지 그대로 두자" · "2.잠정기준으로 잡은것을 확정하자, 기준안에 대해서 명확하게 정의내리고 기준을 기준으로 구별짓는 것들에대한  관련한 내용들을  예시안들로 정리해서 슬라이드로 만들어 정리해줘.   3. 지금은 책임자에게만 알리도록 그대로 유지해줘.  4. 아직 확인중이야. 조금만 더 기다려줘.  5. 컴퓨터 밖에서 보는 장치에 대해서 조금더 설명을 해줘, 하드웨어는 어떤게 좋은지 프로그램 알고리즘은 어떻게 되는지, 현재의 하드웨어 구성을 바꾸지 않고도 모니터링이 가능한지, 구글 계정은 상시 접속이 가능해서 내가 구태여 로그인 승인작업을 할 필요는 없는지, 다 설명해주면 내가 승인해줄께. 6. 소리알람까지 확장해줘. 7. 1차 진단으로 붙여줘."

**① 인수인계 문서.** `/scratch/Analysis/main-v1/hermes-20261227/HANDOVER.md`(31 줄, 교수님 Mac 쪽 다른 에이전트 Hermes 가 12-27 04:38 에 쓴 것 -- dqwatch · 감시의 감시 배포 전). 요구 일곱 : 서브런마다 채널별 지문(일그러진 사건 몫 포함) · 기준은 고정되고 사람 승인으로만 바뀜 · 문턱 근거(정상 흩어짐) · **소급 시험이 합격 조건** · 조치 등급(자동은 문서화된 복구만) · 미확인 알림 재상기와 현장 작업 기록을 런과 묶기 · 바깥(Mac)에서 감시 생존 확인용 상태 파일 갱신. 문서 안 "사용자 답 : 직접 만진 적 없음 …" 류 문장은 Hermes 파일이 출처이고 이 세션이 사용자에게 직접 들은 것이 아니다(결정 4 = 확인 중).

**② 사용자 결정 1~7 과 처리.**

| # | 결정 | 처리 |
|---|---|---|
| 1 | PMT 33 알림은 접지 않는다, 케이블 재체결은 이번 주 중 | `--ack` 하지 않음. 6 시간 재알림 계속(12-28 00:00:03 재알림 mail rc 0, 책임자 1 명) |
| 2 | 잠정 기준을 확정, 기준의 정의와 예시를 슬라이드로 | 덱 작성(⑦). **'확정' 표시는 아직 안 찍었다** -- 새 판은 기준 계산법이 바뀌므로(판정 창 값의 중앙값 + 흔들림 σ) 배포 때 같은 두 구간(run 4483 서브런 0~1439 · run 4230 서브런 0~599)을 새 판으로 다시 승인하며 `--confirmed` 로 찍는다. 지금 운영 기준 파일은 `blessed`(사유 '사용자 확인 전') 그대로 |
| 3 | 자료 품질 알림은 책임자에게만 | 변경 없음 |
| 4 | PMT A 신호선 작업 여부 | 사용자가 확인 중, 대기 |
| 5 | PC 밖 감시 장치 | 설명 전달(구글 시트 + Apps Script 방식, 하드웨어 추가 없이 가능, 계정 승인은 처음 한 번). 사용자 승인 대기, 만든 것 없음. 바깥에서 읽을 `summary.txt` 는 PC 쪽 파일일 뿐(갈래 B) |
| 6 | 감시의 감시 알림을 소리 알람까지 | ✅ **12-27 21:08 운영 `config/notify.params` 의 `on_watchdog_stale = mail → both`**(그 한 줄만, 백업 `config/notify.params.bak-20261227-wdsound`, 0600 유지, 미리보기로 알람 + 메일 1 종 확인). 이것이 이 작업에서 **운영에 실제로 바뀐 유일한 것** |
| 7 | 알림 때 자동 1 차 진단 | 구현 · 검토 끝(갈래 C), 기본 꺼짐 `triage_enable = 0`. 켜는 것은 배포 승인 뒤. 자동 재초기화 · HV 읽기 전용 감시는 선택하지 않음 |

**③ 세 갈래와 통합 가지 -- 전부 worktree, 배포 전.** work-web `main` = origin/main = 운영 디렉터리 = `413632a`.

| 갈래 | worktree · 가지 | 커밋 | 시험 | 검토 |
|---|---|---|---|---|
| A 자료 품질 감시 개선 | `~/DAQ/work-dq2` · `dqwatch-handover` | 413632a..e1575c6 열 개(6839288 b06820b 4247816 d0004a1 257c172 ac1a319 cdccd5a d81a231 2e0914c e1575c6) : 일그러진 사건 몫 `f_dist`(고정 컷 0.45) · 기준 = 판정과 같은 창으로 자른 값의 중앙값 + 흔들림 σ(1.4826 × MAD) · 유효 폭 = max(고유 폭, 3σ 경고 · 5σ 알림), 흩어짐 바닥은 **승인한 기준에만**(잠정 기준에는 안 건다) · 연속 이상 구간은 OK 로 돌아와야 닫힘, 선언 = 연속 ALARM 또는 한 구간 안 ALARM 누적 3 · 런 QA 에 DAQ 로그 줄(DRAM · USB · pedestal) · 개입 뒤 첫 런은 OK 여도 보고 · 파형 표본을 서브런 전체에 고르게(블록 50 개) · 새 설정 '승인 필요' 문구 | dqjudge-state 76 → 126/0 · dqwatch 117 → 121/0 | **고치면 승인** -- 코드에서 막는 결함 없음, 막는 지적은 소급 증거의 입력 불일치(M1, ⑥에서 닫음) |
| B 현장 작업 기록 · 바깥 요약 | `~/DAQ/work-fieldlog` · `fieldlog` | 413632a..bc037b6 여섯 개(77a5c0a fieldlog.sh · a7a9f50 usb-recover · 89fd710 pdu-power · d80c117 NOTICE_CODE_RUN · b49936b chainwatch 가 hold · 재부팅 · 감시자 정지/시작을 기록하고 `summary.txt` 작성 · bc037b6 문서) : `/Data_ssd/LOG/fieldlog/fieldlog.tsv`(append-only, 손 + 자동), 바깥 감시용 `/Data_ssd/LOG/watchdog/summary.txt` | fieldlog 63/0 · chainwatch-fieldlog 61/0 | **승인**(막는 지적 없음, 참고 9 건 -- 병합 때 ① · ② · ⑥ 반영) |
| C 알림 1 차 진단 | `~/DAQ/work-triage` · `alert-triage` | 413632a..6ad78e4 여덟 개(a647111 8510fee 4eb81df b26ff24 + 2 회전 63bc819 ead7caa 9f87f2b 6ad78e4) : `scripts/triage.sh` -- 증거 묶음은 스크립트가 모으고(자격증명 · 주소 · 계정 제외) Claude 는 도구 없이 그 묶음만 읽어 진단, 뒤따르는 메일은 책임자만, 시간 · 비용(호출당 상한 0.50 달러) · 하루 횟수 상한 | triage 84 → 116(옛 코드에 돌리면 24 실패) | 1 라운드 고치면 승인(제목 바이트 절단 · 작업 사본에서도 돎 · 증거 수집 시간 상한 없음) → 2 라운드 **승인**. 실제 Claude 호출 1 회 : sonnet · low · 0.1664 달러 · 32.8 초 |
| 통합 | `~/DAQ/work-integ` · `dq-integration` | 병합 3(ce94802 ef12e69 1b1141a) + 추가 7(7276214 cab005d 2588a1d f84d3fe `0b6f520` · a5961c6 · 1ac2e51), 12-28 00:01 HEAD `1ac2e51`, `tools/dqwatch/` 는 e1575c6 과 diff 없음 ; ★ 12-28 정정 : 2 회전 커밋 둘(`f7f0bc4` · `8de2c98`)로 HEAD `8de2c98` | 전 스위트 도는 중 ; ★ 12-28 정정 : 22 스위트 실패 0 | **검토 전**(보고서 없음) ; ★ 12-28 정정 : 검토 2 라운드 승인(막는 지적 없음) |

세 가지의 충돌은 `config/notify.params.example` · `docs/ALARM.md` 뿐이다(병합 시험 `git merge-tree`). 하드웨어 쪽 스크립트 세 개(`src/NOTICE_CODE_RUN.sh` · `scripts/pdu-power.sh` · `scripts/usb-recover.sh`)에는 현장 작업 기록 한 줄씩만 더한다.

**④ ★ 소급 시험 결과(합격 조건) -- 운영 판 판정기(옛 규칙, 413632a)와 고친 판(새 규칙, e1575c6)을 같은 지문 파일에 각각 돌린 것(격리 폴더, 알림 · 메일 무발송).** 선언 시각은 자료 시각(선언 창의 끝)이고 실제 메일은 후처리 · 5 분 회차를 지나 동굴에서 10~15 분쯤 늦다(산술, 추정) -- 두 판에 똑같이 걸린다.

| 사건 | 자료에 나타난 때 | 실제로 안 때 | 옛 규칙 선언 | 새 규칙 선언 |
|---|---|---|---|---|
| PMT A 파형 일그러짐 (run 4231) | 06-14 14:36 | 12-26 (195 일 뒤) | 14:38 | 14:37(`f_dist`), 나머지 14:38~14:39. 다음 런(4232)의 새 런 알림 · 첫 판정 줄에 FADC ch0 표시(옛 규칙의 4232 줄에는 FADC 없음) |
| 같은 날 굳음 (run 4234) | 19:41 | -- | 19:43 | 19:43 |
| PMT 18 · 33 신호 감소 (야외 run 4458) | 11-19 22 시 | 11-21 | PMT 18 23:06 · PMT 33 11-20 06:26 | 같음 |
| PMT 1 ↔ 11 입력 뒤바뀜 (run 4470) | 12-03 06:51 | 12-04 | 07:11 | 같음 |
| PMT 10 · 21 · 23 단자 (약 210 ns) | 12-03 06:51 | 12-08 | 07:41 · 09:01 · 10:11 | 같음 |
| 트리거 다중도 고장 (run 4474) | 12-05 12:57 부터 오름 | 12-06 21 시 | 13:37(계수율 15:47), 새벽 약한 흔적 03:57 선언 | 13:37(계수율 15:27), 새벽은 선언 없이 짧은 이상 메일 줄만 |
| PMT 33 접촉 문제 | 12-08 · 12-13 · 12-19 · 12-24 | 12-08 밤 / 12-24 | 21:43 · 13:08 · 14:21 · 12:24 | 21:43 · 12:58 · 14:21 · 12:14 |
| FADC DRAM 정렬 실패 | 런 시작 | 12-26 | 볼 수 없음 | 첫 판정 줄에 `BAD:dram`(4223 · 4234 · 4237 · 4499) ; `--daqscan` run 4200~4502 280 런 중 0/8 34 런 = 오케스트레이터 표와 런 단위로 일치 |

메일 줄 수(소급은 런마다 종류별 한 줄이라 실제 통수의 아래쪽 값, 두 판 비교용) :
- 야외 2 일(run 4457 · 4458) : 4(알림 1 · 해소 1 · 짧은 이상 2) → 3(알림 1 · 해소 1 · 짧은 이상 1). 선언 줄 14 → 16(PMT 17 이 11-20 02:57 · 03:43 에 다시 선언).
- 동굴 12-03 ~ 12-09(9 런 : 4470 4472 4473 4474 4478 ~ 4482) : 17 → 20(알림 8 · 해소 5 · 짧은 이상 1 · 첫 판정 보고 6). 선언 줄 80 → 76.
- 동굴 12-09 ~ 12-27(run 4482 ~ 4502, 21 런, 18.9 일) : 29(알림 15 · 해소 3 · 짧은 이상 11) → 22(알림 15 · 해소 3 · 짧은 이상 2 · 첫 판정 보고 2). 선언 줄 8 → 8. PMT 17 · 16 의 정상 흔들림으로 나간 짧은 이상 메일 9 줄(하루 0.48) → 0 줄.
- 선언이 생긴 감시 회차(5 분 칸) : 야외 9 → 11 · 동굴 1 41 → 39 · 동굴 2 7 → 8.
- 6 월 구간(run 4223 ~ 4237)은 파형 모양 열쇠만 뜻이 있다 : 06-14 14:36 이전 5,362 서브런(3.9 일)의 모양 열쇠 알림 창 옛 0 / 새 1(14:35~14:36 서브런, 일그러진 사건 몫 0.188 = 실제 시작 구간), 선언 0 / 0. S · G 열쇠는 그 시기 기준이 없어(동굴 기준으로 돌림) 판정 대상이 아니다.

새 규칙이 치르는 값 · 한계 : ① 12-05 새벽 약한 흔적이 알림(03:57)에서 짧은 이상 메일로 내려감 ② PMT 17 · 16 신호 크기 경고 폭 ±12 % → ±54 % · ±40 %(정상 흔들림 3σ 바닥) ③ 깜빡이는 잡음에서 닫혔다 다시 선언(야외 PMT 17 1 번 → 3 번) ④ 멈춘 지 10 분 안의 손 재시작(4480 · 4481 · 4482)은 '개입 뒤 첫 런' 으로 안 잡힘 ⑤ 누적 3 창 규칙에 시간 상한 없음 ⑥ 고계수율 서브런 추출 1.87 s · 621 MB → 3.08 s · 727 MB(run 4231, 검토 측정 ; 동굴은 차이 없음) ⑦ 천천히 변하는 값은 두 판 모두 못 잡음 ⑧ run 4232 첫 판정 줄의 `BAD:usb` 는 소급 판정의 산물(런 마감 때의 USB 줄을 세어서).
읽는 법 : 여섯 사건 가운데 다섯은 **운영 판도 같은 시각에 잡았다.** 새 규칙이 더하는 것은 DRAM 줄 · 부분 일그러짐 서브런 · PMT 17 · 16 오경보 제거 · 개입 뒤 전후 보고이고, 사건 감지 자체가 앞당겨지는 것은 12-13(10 분) · 12-24(10 분) · 계수율 지표(20 분)뿐이다.

**⑤ 소급 증거를 만드는 과정에서 찾아 고친 것.** (a) 12-05 `g_nlow` 선언이 14:27 로 50 분 밀림 -- 설정 지문 8c913c46 의 기준은 run 4473 첫 30 묶음에서 **자동으로 잡힌 잠정 기준**인데 그 구간에 고장이 이미 낮게 있어 흩어짐 0.047 이 '평소' 로 받아들여졌고 새 규칙이 폭을 70 배로 넓혔다(내 설계 결정의 구멍) → 흩어짐 바닥은 승인한 기준에만(`cdccd5a`), 허용폭을 넓히는 것도 기준을 바꾸는 일이라 승인 때 넓어진 열쇠 목록을 보인다(지금 기준으로 19 열쇠, 18 개가 Type B : P17 `s_tag_med` 0.12 → 0.536 · P16 0.402 · P13 0.226 · P26 0.173 · P23 0.161 · `S:P5:s_tofs` 30 → 35.6 ns ; ★ 12-28 정정 : Type B 17 개 + Type A 2 개(PMT 19 신호 크기 · PMT 5 시각 오프셋)가 맞다, 위 '이어서' 참조). (b) 파형 지표가 서브런의 앞 2 만 사건만 읽었다(`nmaxF = 20000`) -- 높은 계수율에서 부분 일그러짐 서브런을 못 보았다(4232 sub 0 · 2 · 6 · 9 를 옛 표본은 0.004~0.005 로, 전 사건 기준 0.07~0.30) → 서브런 전체에 고르게 블록 50 개(`ac1a319` · `d81a231`), 이 방식에서 같은 서브런이 0.085~0.319 로 맞는다. 운영 판은 아직 옛 방식이다. (c) PMT 17 `s_tag_med` 09:35 `dq_intermittent` 는 오경보 -- 기준값(묶음 중앙값의 중앙값)과 판정 창 값(표본 가중 평균)의 계산이 달라 Type B 에서 기준이 3~7 % 낮고(P17 비 1.072) 창 값 자체가 12 % 흔들리며, 한 번도 OK 로 돌아오지 않은 지속 이탈을 '짧은 이상 여러 번' 으로 셌다 → 기준 계산 통일 · 구간 규칙(D4). 지금 운영의 P17 은 실제로도 기준의 +25 %(1.082 × 1.156)이나 새 규칙에서는 알리지 않는다(느린 변화).

**⑥ 검토 지적 M1 과 닫은 방법.** 검토가 소급 폴더의 새 판 판정이 입력이 같지 않다고 지적(FADC 기준이 180 묶음 대 1339 묶음, 재추출 도중 지문 복사, 새 판 판정기가 커밋에 고정되지 않음, 옛 판도 새 추출기 지문). 오케스트레이터가 판정기 두 개를 커밋에 고정(옛 413632a · 새 e1575c6 = `dqjudge.py` md5 앞 12 자 `4124ff0a6571`, `metrics.tsv` `d11047c5a00e`)하고 재추출 완료(23:52:01) 뒤 같은 지문으로 네 구간을 다시 판정 : 동굴 두 구간은 선언 · 사건 · 첫 판정 줄이 앞선 산출물과 0 줄 차이(판정 창은 수집 중인 run 4502 의 시각 열만 다름), 야외는 선언 줄 0 줄 차이, 6 월은 이 재판정이 정본. **M1 닫음.** 검토자의 배포 관련 확인 : 배포 직후 첫 cron 회차 메일 0 통(운영 폴더 사본에 옛 판 · 새 판을 붙여 한 회차씩, 기록기 호출 0), 열려 있는 PMT 33 알림은 다시 선언되지 않고 이어짐, 12-28 11:35 교체에서는 지금과 같은 PMT 33 새 런 알림 1 통 · `dq_runqa` 0 통 예상.

**⑦ 덱.** `https://claude.ai/artifact/9TDHvHtXBesHaJUTSu723d` (비공개, Slides, **26 장, Version 19**(★ 12-28 정정 : Version 22), 원본 보관 `/Data_ssd/LOG/analysis/slides-20261227/d4/`) -- 기준의 정의(어느 런 · 어느 구간 · 어떤 계산) · 판정 예시(PMT 33 · PMT 11 경고 · PMT 17 등) · 소급 시험 결과 · 정상 흔들림으로 나가던 메일이 18.9 일에 9 통에서 0 통 · 기록 위치. 미리보기 점검 '26 장 · 넘침 없음 · 문제 줄 0', 줄 갈림 0, 주소 · 경로 문자열 0. 수치의 정본은 이 문서다.

**⑧ 곁들여 찾은 것 -- PMT 11(판 11) 한쪽의 신호 저하.** 정본 §8.13 · §8.14. 짝 태그 표본의 PMT 11 중앙값 524 → 430(12-10 → 12-27, 약 −18 %) 은 감시 지표 값이고, 판 10 · 11 · 12 여섯 채널이 모두 켜진 사건(B1 스택을 지난 뮤온, 런당 3,2xx~3,3xx 건, 파일당 건수는 ±2 % 안에서 같다)으로 따로 재면 **PMT 11 쪽만 12-10 → 12-26 에 −17 ± 2 %, PMT 26 쪽은 ±2 % 안에서 그대로**이고(PMT 26 쪽 +1.7 ± 1.7 %), PMT 11 쪽 피크 시각만 −2.1 ± 0.23 ns(9σ), 신호 감소로 설명되는 몫은 −0.8 ns 뿐이라 남는 −1.3 ns 는 펄스 꼴이나 경로 지연 변화로 본다(추정). 뮤온이 지나는 자리가 옮겨 갔다면 두 끝이 반대 방향으로 움직여야 하는데 그렇지 않아 **자리 이동이 아니다**(정본 §8.11 의 자리 이동 쪽 읽기는 §8.13 이 거둠). 판 12(PMT 23 / 25)는 같은 꼴(−9 % / +6 %)이나 시각 변화가 없고 원인은 가르지 못했다. 이전에도 PMT 11 은 야외에서 신호가 줄었다 돌아온 적이 있다(§11.243 E1 · E6). 직선으로 이어지면 알림 폭(−25 %)에 닿는 것은 1 월 첫째~둘째 주(산술, 운영 기준 516 의 알림선 387 까지 9.2~13.9 일). **현장 확인 항목 : HV 채널 `#11-11` 의 전압 · 전류 기록(HV 읽기는 사용자 지시가 있을 때만 -- 이번에는 읽지 않았다), PMT 11 의 베이스 · 신호 단자 · 신호 케이블 · 광결합.** 지금 규칙에는 느린 변화만 보는 지표가 없어 경고 폭을 넘을 때까지 드러나지 않는다.

**⑨ 배포 때 할 것(전부 사용자 승인 뒤, 아직 안 함).** (1) 통합 가지 검토 → work-web main 병합 · push · 운영 `git pull --ff-only`(알람 없을 때, cron 5 분 경계 · 11:35 로테이션 피해서) (2) run 4230 서브런 0~599 를 새 추출기로 다시 뽑아 `--seed` 뒤 `--bless --part fadc`, run 4483 으로 `--part sadc · glob · cfg · ped` 재승인(`--confirmed`, 넓어지는 열쇠 19 개 목록을 사용자에게 먼저 보인 뒤) (3) 운영 `config/notify.params` 에 `on_dq_runqa = mail`(없어도 책임자 메일은 감) (4) 승인 시에만 `triage_enable = 1` (5) `cd / && env -i` 로 `--status` · 첫 회차 메일 0 통 확인. 되돌리기 : 운영 `git reset` 이 아니라 새 커밋으로(운영은 pull 만). ★ 12-28 정정 : 이 순서는 낡았다 -- 정본은 `/Data_ssd/LOG/harness/20261228_orchestrator_dq-deploy-plan.md`(`merge --no-ff` · 재승인 전 `ref/` 사본 · 옛 지문을 옆으로 · seed 는 200 서브런 조각 셋, 위 '이어서').

**교훈.** ① 소급 비교는 **같은 입력 · 고정한 판 · 재추출이 끝난 폴더**로만 한다(검토가 입력 불일치를 막는 지적으로 잡았다) ; 지문 줄 수(B 줄)를 확인할 것. ② 소급 판정은 끝난 런의 로그 전체를 읽으므로 런 마감 줄(USB TIMEOUT)이 첫 판정에 섞인다. ③ 새 감시가 '잡는다' 는 주장은 운영 판과 나란히 재야 무엇이 실제로 더해지는지 보인다 -- 여섯 사건 가운데 다섯은 운영 판도 같은 시각에 잡았다. ④ 문턱 근거를 정상 흔들림에서 가져오면 잠정 기준에서는 고장이 섞인 구간이 '평소' 가 된다 -- 허용폭 확대는 기준과 같은 승인 대상. ⑤ 한 PMT 의 신호 변화는 같은 스택의 판이 함께 켜진 표본에서 두 끝을 따로(크기 · 시각) 볼 것 -- 문턱에 걸린 사건이 섞인 표본의 비 · 중앙값으로 이득과 자리를 가르지 말 것.

**남은 것(막지 않음, §6 에도).** 통합 가지 검토 · 전 스위트 · 배포 승인 · 기준 재승인 · 1 차 진단 켜기 · 넓어지는 열쇠 19 개 수용 여부 · PMT 11 현장 확인 · 구글 시트 방식 PC 밖 감시 승인 · 느린 변화 지표(판 사이 동시율 등 배열 기하 지표 -- §6 dqwatch 후속 ⑦ 과 같은 것) · 새 규칙 열린 항목(누적 규칙 시간 상한 · 깜빡이는 열쇠 재선언 · 10 분 안 손 재시작 · 06-14 16:04 둘째 구간이 따로 선언되지 않음 · 6 월 시기 S 기준 변형 미실행 · triage 2 라운드 참고(매달린 /scratch 에서 증거가 비어도 Claude 호출 · 죽지 않는 매달림이면 조용히 멎음 · TERM 을 무시하는 손자 프로세스 · `#triage_events` 예시에 일부 사건 빠짐)).

**이어서 (12-28 00:2x ~ 05:1x) -- 통합 가지 검토 2 라운드 승인 · 운영 폴더 사본에서 배포 절차 사전 연습 · 고친 배포 순서 · 덱 Version 22 (★ 여전히 배포 전, 사용자 승인 대기).** 정본 `/Data_ssd/LOG/harness/20261227_orchestrator_hermes-handover.md` §8.27 ~ §8.34 · 배포 순서 `/Data_ssd/LOG/harness/20261228_orchestrator_dq-deploy-plan.md` · 검토 `20261228_code-reviewer_dq-integration.md`(끝의 '## 8. 2 라운드') · 구현 `20261227_code-engineer_dq-integration.md`(끝의 '## 8. 2 회전'). 메일 없음(사건이 아니다). 수집 무접촉(run 4502, 05:05 sub 1048, 다음 교체 11:35 경). 운영에서 바뀐 것 없음(12-27 21:08 의 `on_watchdog_stale = both` 뒤로).
- **통합 가지** `dq-integration`(`~/DAQ/work-integ`) HEAD `8de2c98` = 1ac2e51 + 2 회전 커밋 둘(`f7f0bc4` `tests/triage.test.sh` 한 줄 · `8de2c98` `docs/DQWATCH.md` +4 줄, scripts · tools · src 무변경). work-web main = origin/main = 운영 = `5266526` 그대로. main 이 문서 커밋으로 앞서 있어 병합은 `--ff-only` 가 아니라 `--no-ff`(`git merge-tree` 충돌 없음).
- **시험** 22 스위트 실패 0 (dqjudge-state 126 · dqwatch 121 · dq-fieldlog-integ 8 · daq-notify-queue 58 · faultwatch 95 · fieldlog 63 · chainwatch-fieldlog 63 · chainwatch-autonomy 90 · chainwatch-idle 84 · chainwatch-pane-tmux 8 · chainwatch-runchange 56 · chainwatch-watchdog 128 · triage 121 · pdu-power 90 · usb-recover 128 · tailfinish 68 · autonomy-drill 190 · mailq-send 126 · send-mail-rc 26 · ops-guard 34 · netsync 49 · daq-alarm-fd 18) + websummary 23/23(오케스트레이터가 격리 사본에서 실행). 2 회전 뒤 triage 121/0, 변이(보고성 사건을 기본 목록에 넣음) 120/1.
- **검토** 1 라운드 '고치면 승인' : 코드에서 막는 결함 없음, 막는 지적 둘은 **배포 순서 초안**이었다. B1 `--seed` 가 이미 있는 묶음을 건너뛰어 옛 추출기 지문(운영 `fp/4230.tsv` 195,600 줄, f_dist 0 줄)이 그대로 남는다 → 옛 지문 · 파형을 옆으로 옮긴 뒤 seed · B2 main 이 문서 커밋으로 앞서 `--ff-only` 가 안 된다 → `merge --no-ff`. 2 라운드 **승인**. 확인된 것 : `on_dq_runqa` 키가 없으면 책임자 메일(소리 없음) · 평범한 24 시간 로테이션에는 fieldlog 자동 줄 0 이라 `dq_runqa` 가 매일 나가지 않음.
- **사전 연습** (운영 작업 폴더 복사본 · 알림은 기록기 · 통합 판 스크립트, 12-28 00:35 ~ 01:13 ; 운영 폴더 · 알림 로그 1,532 줄 · 메일 큐 · crontab 전후 동일) : seed run 4230 서브런 0~599 를 한 번에 18 분 11 초(프로세스 메모리 최대 405 MiB), 200 서브런 조각 셋은 5 분 54 초 · 6 분 01 초 · 5 분 57 초이고 지문 파일이 한 번에 돌린 것과 바이트까지 같음. 새 지문 B 600 · F 31,200 줄, f_dist 2,400 줄 중 값 있는 것 ch0 600 · ch1 600. 재승인 fadc 열쇠 30(28 → 30) · 새 기준 `F:c0:f_dist` 0.00395228(σ 0.000791301) · `F:c1:f_dist` 0.00259087(σ 0.000654019) · sadc 210 · glob 1(+ `ref/ped.tsv` 34 채널) · cfg 35. 기준 파일 둘 다 전부 confirmed(공통 241 줄 · 설정 35 줄). 그 뒤 판정 회차 2 번 알림 0, PMT 33 알림은 12-26 11:36 부터 그대로(마지막 창 ALARM ×8.15, 기준 0.0480219). 옛 판정기(413632a)가 새 기준 파일을 그대로 읽음(종료코드 0 · 알림 0).
- **넓어지는 열쇠 19 개 = Type B 17 + Type A 2** (전부 sadc 재승인에서, 오케스트레이터 미리보기와 열쇠 · 값 동일 ; 열쇠 수 274 → 276) : 신호 크기(±12 %) PMT 17 ±53.6 % · 16 ±40.2 % · 13 ±22.6 % · 26 ±17.3 % · 23 ±16.1 % · 25 ±14.7 % · 28 ±14.1 % · 29 ±12.7 % · 6 ±12.4 % · 19 ±12.3 % · 21 ±12.0 % / 놓친 몫(+0.03) PMT 23 +0.0659 · 20 +0.0647 · 16 +0.0599 · 21 +0.0475 · 29 +0.0453 · 11 +0.0337 · 13 +0.0308 / 시각 오프셋(±30 ns) PMT 5 ±35.6 ns. PMT 19 는 판 9(Type A)다.
- **고친 배포 순서**(정본은 배포 순서 문서) : `merge --no-ff` · 운영 pull 뒤 첫 회차 확인 · 재승인 전에 `ref/` 와 상태 사본 · 옛 지문을 옆으로 · **seed 는 200 서브런 조각 셋으로 cron 회차 직후에**(seed 가 잠금을 쥐는 동안 5 분 회차가 건너뛰고 성공 표식이 안 찍힌다. 한 번에 돌리면 표식 나이 최대 약 28 분(산술)이라 정지 알림 30 분 · 감시의 감시 40 분(12-27 21:08 부터 소리 알람)까지 여유가 작다) · `--part ped` 단계는 따로 없음(glob 이 함께 씀) · `config/notify.params` 는 1 차 진단을 켤 때 말고는 손댈 것 없음 · crontab 변경 없음.
- **예상과 달랐던 출력 둘**(막지 않음, 배포 뒤 고칠 것) : 상태 화면의 공통 기준 줄에 '확정' 표시가 안 보인다(설정별 줄에는 보임, 확인은 기준 파일의 상태 열로) · 일그러진 사건 몫의 '판정 못 함' 사유가 기준이 있는 ch0 · ch1 에도 '기준·표본 없음'. 문서에 보탤 것 하나 : 직전 런에 첫 판정 시각이 없으면 개입 창은 이번 런 시작 6 시간 전부터.
- **소스에서 직접 확인한 것** : 기준선 지표만 따로 승인하는 기능은 통합 판에도 **없다**(`--part` = fadc · sadc · glob · cfg · all · ped ; ped 는 런 시작 pedestal 대조용 기준이고 glob · all 승인이 함께 쓴다) · chainwatch 는 멈춤 파일의 생김 · 사라짐을 5 분 회차 사이 변화로만 적는다(회차 사이에 끝난 손 재시작은 손으로 한 줄 -- run 4482 는 멈춤 파일이 1 분 32 초(산술)).
- **덱** `https://claude.ai/artifact/9TDHvHtXBesHaJUTSu723d` **Version 22**, 26 장(비공개). 12-28 에 고친 문장 : 폭 · 확정 장(Version 20 · 21), 기준선 장("기준선만 따로 승인하는 기능을 넣었다" → 그런 기능은 아직 없다)과 메일 수 장(멈춘 지 10 분 안 손 재시작의 설명)(Version 22). 보관 사본 `/Data_ssd/LOG/analysis/slides-20261227/d4/` 대조 다른 파일 0.
- **정정 넷**(본문 문장은 그대로 두고 자리에 붙임) : ⑤ Type B 17 + Type A 2 · ③ 표 통합 행 HEAD `8de2c98` · 22 스위트 실패 0 · 검토 2 라운드 승인 · ⑦ 덱 Version 22 · ⑨ 배포 순서는 위 정본.
- 별건(12-28 새벽 사용자 요청, 제안 단계) : 정상 현황과 문제 사건을 매일 · 매주 그림으로 보는 '수집 일지' 화면 -- 만든 것 없음.
- **결정 대기** : 배포 승인(A) · 기준 재승인 '확정' 표기와 넓어지는 열쇠 19 개 수용(B) · 1 차 진단 켜기(C) · 배포 기록 한 줄(D) · PC 밖 감시 장치 · PMT 11 현장 확인 · PMT A 신호선 작업(사용자가 확인 중). 전부 **승인 대기**다.

★ 12-28 : 배포 완료 → §11.264.

#### 11.262 ★★★ 12-27 04:2x~07:45 : PMT A 파형 일그러짐을 195 일 몰랐던 원인과 대책 — 자료 품질 감시(dqwatch) · 감시의 감시(운영 표식 · 재부팅/정지 알림) 구축·배포 · PMT A 시작 시각 정정(06-14 14:36) · PMT 33 재발 시점 정정(12-13 아침) (사용자 요청 12-27, 코드 갈래 16 · 17 회째)

정본 : `/Data_ssd/LOG/harness/20261227_orchestrator_dqwatch-and-onset.md`(사실 파일, ★ 이쪽이 우선) · 구현 · 검토 보고 `20261227_code-engineer_dqwatch.md` · `…_code-reviewer_dqwatch.md` · `…_code-engineer_watchdog.md` · `…_code-reviewer_watchdog.md` · 설계 `docs/superpowers/specs/2026-12-27-dqwatch-design.md` · 운용 `docs/DQWATCH.md` · `docs/ALARM.md` · 산출물 `/Data_ssd/LOG/harness/20261227_dq-retro/`(소급 훑기 · 그림) · `…_dqwatch-replay/`(되돌려 보기 R1~R7). 수집 · 하드웨어 무접촉(run 4501 내내 23 Hz). 수치는 사실 파일 그대로, 해석은 '추정', 손 계산은 '(산술)'.

사용자 원문 (12-27) : "끝나면 슬라이드 링크 세 개 알려줘, 그리고 지금 분석을 하면서 PMT A waveform distortion 을 발견했는데, 거의 6개월동안 모르고 방치했다는게 가장 치명적이고 큰 문제라고 생각해. 이런 문제가 없도록 모니터링 시스템을 보완해야할 것 같아 니가 가장 효율적인  방안을 마련해봐, 이러한 문제외에도 발생할수있는  데이터 수집간 문제를 바로바로 확인하고 즉각적으로 보고하고 해결할 수 있는 시스템을 만들어보자"

**① 왜 몰랐나 (오케스트레이터 판단).** 감시는 (가) 수집이 도는가(감시자 · chainwatch) 와 (나) 사고 뒤 그 사고 하나를 겨냥해 붙인 지표(faultwatch = 트리거 다중도, mpvwatch = PMT 18 · 33 의 MIP 봉우리)뿐이었다. 공통 원인 셋 : ① 채널별 원시 신호(파형 · 전하 · 시각 · 비트)를 기준과 견주는 자동 판정이 없다 ② 하드웨어를 만진 뒤 첫 런이 '전과 같은가' 를 확인하는 절차가 없어 새 런이 조용히 새 정상이 된다 ③ 감시 자체가 멎어도 알리는 장치가 없다(메일 인증 실패 11 일 §11.247 · 웹 발행 27 일 §11.212 · faultwatch 9 시간 50 분 §11.251 · tailfinish 일꾼 한 달 §11.245). 곁들여 : mpvwatch 는 동굴 계수율(23 Hz)에서 매 시간 `PMT18 mpv -1.0 · PMT33 mpv -1.0`(적합 실패)라 12-03 이사 뒤로 판정을 못 하는 눈먼 상태였다(12-27 04:22 로그).

**② ★ PMT A 일그러짐의 시작 시각 정정 — 06-14 19:41 이 아니라 14:36:41.** 소급 훑기 : 선원 런 4223 · 4224 · 4228 · 4230 · 4231 · 4232 · 4234 의 PRD 전 서브런 5,658 개(PRD 파형만 읽는 매크로, 분석 헤더 무의존, 5 워커 · 8 G 상한 묶음). 서브런 시각 = DB stime + 60 s × 번호(±1 분). 정상 : 꼬리 몫 0.304~0.317 · 끝−처음 +1.1~+1.6 ADC · 봉우리 폭 23 표본 · 기준선 폭 0.8~1.7(AmBe 런 4.4~4.8) ; 일그러짐 : 0.581~0.628 · −82~−164 · 34~51 · 12.0~13.5. PMT B 는 어느 상태에서도 같다(꼬리 몫 0.291~0.293).

| 구간 (06-14, 앞은 날짜 명시) | 런 · 서브런 | 서브런 수 | PMT A 꼬리 몫 | 끝−처음 [ADC] | 기준선 폭 | 상태 |
|---|---|---|---|---|---|---|
| 06-10 16:54 ~ 06-14 14:36 | 4223 · 4224 · 4228 · 4230 전부 + 4231 sub 0~1248 | 5,362 | 0.304~0.316 | +1.5 | 0.8~1.7 (AmBe 4.4) | 정상 |
| **14:36:41 ~ 15:24:41** | 4231 sub 1249~1296 | 48 (연속) | **0.5812** | −155.4 | 12.16 | **일그러짐** |
| 15:25 ~ 16:04 | 4231 sub 1297~1322 · 4232 sub 0~9 | 36 | 0.32~0.34 (사이 1 개 0.43) | +1.4 | 1.8~2.1 | 어중간(꼬리 +0.01~0.03) |
| **16:04:30 ~ 16:12:30** | 4232 sub 10~17 | 8 (연속) | **0.5873** | −160.4 | 12.11 | **일그러짐** |
| 16:13:30 ~ 18:35 | 4232 sub 19~160 | 142 | 0.3079 | +1.5 | 1.06 | 정상 (2 시간 22 분) |
| 18:35 ~ 19:41 | (run 4233 은 6 초, PRD 없음) | — | — | — | — | 자료 없음 · HV 내렸다 올림(시트 Time after HV ON 4232 46h → 4234 1m) |
| **19:41:07 ~** | 4234 전부 | 61 | **0.6267** | −137.2 | 13.10 | **굳음 (이후 계속)** |

- 켜짐 · 꺼짐이 서브런 경계 1 분 안에서 깨끗하고 두 구간의 값이 거의 같다. §11.259 ④ 의 "4232 에는 없고 4234 부터" 와 §11.260 ③ 표의 4232 = '전' 은 정정 대상(9 · 10 단계가 읽은 4232 sub 5~7 은 어중간 구간). AmBe 4223 · 4224 는 전 서브런 정상이라 효율 a 를 잰 4224 가 일그러짐 없는 상태였다는 §11.259 ⑥ 은 그대로다.
- 그날 오후 운용 기록(시트 로컬 사본 · DB, 읽기만) : run 4231 → **15:50:48~15:54:30 에 문턱을 '전 채널 100' 으로 바꿔** run 4232 → 18:35~19:40 HV 재인가 → 4233(6 초) → 4234(Data issue 'Crashed') → 4235 · 4236 → 4237(물리 런 시작). rundesc 날짜 문구도 4232 까지 '26.06.12.', 4233 부터 '26.06.14.' = 오후에 사람이 장비를 계속 만졌다. 첫 구간은 문턱 변경 앞(4231 안), 둘째는 뒤(4232 안). **시트 · DB 어디에도 PMT A 신호선 작업은 적혀 있지 않다.**
- 해석(추정) : 흔들리는 접촉 불량의 꼴이 아니라 누군가 14:36~16:13 에 PMT A 신호선에 무언가를 연결했다 뗐다를 두 번 하고(분배기 · T 커넥터 · 스코프 · 추가 케이블 따위), 18:35~19:41 에 HV 를 내린 채 다시 연결해 그대로 둔 모양에 가깝다. 혹 간격 약 60 ns = 6 m 쯤 케이블 왕복(5 ns/m 가정, 산술). 확인은 현장 기록과 사람 기억뿐.
- **M4 전체(run 4237~4379)**: 런마다 서브런 0~2 + 번호 끝자리 5(10 개 중 1 개) 목록 16,579 개를 45 분에 훑음 → **86 런 16,573 서브런 전부 일그러짐 상태, 정상으로 읽힌 서브런 0**(열기 실패 0 ; 결과 없는 6 개는 547 B 빈 PRD = 부팅 실패 잔재 서브런 0). 꼬리 몫 0.618~0.638 · 끝−처음 −99.1~−64.8 · 기준선 폭 9.2~16.7, 월별 평균 0.628(7 · 8 월)→0.635(10 월). 표본 간격이 10 분이라 M4 안의 10 분 미만 정상 구간은 배제 못 한다. 그림 `20261227_dq-retro/onset_0614.png` · `history_0610_1013.png`.

**③ ★ PMT 33(SADC ch13, 판 7) 재발 시점 정정 — 12-19 가 아니라 12-13 아침.** dqwatch 되돌려 보기가 '정상 런' 으로 준 4482~4487 · 4500 · 4501 에서 PMT 33 만 알람이 났고(4486, 12-13 13:08 선언), 오케스트레이터가 dqwatch 와 무관한 별도 매크로(PRD 의 `S_Triggered` · `S_ADC` 만 읽음)로 run 4485~4492 를 서브런 30 개마다 1 개(384 파일)씩 직접 세어 확인(12-27 05:33). 지표 a = 전체 사건 중 'ch13 비트 꺼짐 & S_ADC>50' 몫(12-24 분석자 정의), 4 시간 구간 6 개 :

| 날 (런) | a [%] | 읽기 |
|---|---|---|
| 12-12 (4485) | 2.2~4.3 | 평소 |
| **12-13 (4486)** | 3.4 · 6.2 · **11.9 · 19.4 · 19.3 · 17.8** | 07 시 무렵부터 오름(sub 390 = 07:18 에 8.0 %, sub 660 = 11:48 에 20.2 %) |
| 12-14 · 12-15 (4487 · 4488) | 14.9~20.2 · 15.6~19.5 | 이어짐(12-24 분석자가 본 '12~20 %') |
| 12-16 (4489) | 11.7 → 4.6~8.3 | 새벽에 내려옴, 덜 회복 |
| 12-17 · 12-18 (4490 · 4491) | 3.6~8.4 · 2.3~6.3 | 12-18 저녁에 평소 값 |
| 12-19 (4492) | 2.3~2.9 → **32.9 · 48.1 · 46.0** | 12:51 구간부터 큰 계단(기록된 '12-19 오후') |

- 'S_ADC>75' 몫은 첫 구간 내내 0.65~0.95 %(평소 0.53~0.71 %)로 작은 이동, 12-19 계단 뒤 3.96~10.99 % 로 큰 이동. ch13 비트율 3.74~4.09 Hz(평소 3.55~3.76)라 계수율 · faultwatch 에 안 보였다. 짝 ch12 는 내내 0.6~0.9 %. 12-09 00:45 케이블 재체결 4 일 뒤 한 번 재발해 3 일 이어진 뒤 반쯤 가라앉았다가 12-19 에 더 크게 났다 = 같은 접촉 문제가 드나든 것(추정).
- **지금 상태** (같은 매크로, 12-27 06:2x, 서브런 11 개) : run 4500 a = 43.0~50.4 %, run 4501 32.6~41.8 %(b 0.41~0.61, ch13 비트 켜짐 17.7~20.9 %, 짝 ch12 0.47~1.43 %). **faultwatch 지표는 12-25 06 시대부터 OK 로 돌아왔지만(§11.251) 비트 꺼진 사건의 41~61 % 가 S_ADC 50 초과(평소 3~5 %)인 기준선 이상은 그대로** — 케이블 재체결 전까지 이어지는 것으로 본다.
- **분석 표시 구간 추가** : run 4486 sub ≈ 390 (12-13 07:18) ~ run 4489 sub ≈ 240 (12-16 04:49) 의 ch13 S_ADC(판 7 의 S_ADC 기반 '판 켜짐' · PMT 33 MPV 는 따로), 4489~4491 은 약하게. 한계 : 30 서브런마다 1 개 표본, 12-13 시작 ±30 분, 4493~4499 는 다시 안 셈.

**④ 만든 것.**
- **dqwatch (자료 품질 감시)** — `scripts/dqwatch.sh`(cron `*/5` + 매일 09:07 요약) · `tools/dqwatch/{DqExtract.C, DqWfMean.C, dqjudge.py, metrics.tsv}` · `docs/DQWATCH.md`. 새로 닫힌 서브런(mtime 180 s 이상)의 PRD 에서 채널별 원시 관측량 **지표 31 개**(FADC 파형 · 기준선, SADC 비트 · S_ADC · 신호 크기 · 시각 · 짝, 전체 계수율 · 간격 · 읽기 실패 `g_unread`)의 지문을 뽑아 **런을 넘어 이어지는 기준**과 견준다. 기준은 사람이 사유를 적어 `--bless` 로 승인할 때만 바뀐다(잠정 기준에서도 알람은 나가고 본문에 '잠정 기준' 표시). 새 런의 첫 구간은 반드시 판정(런 QA, `runqa.tsv`), 짧게 나타났다 사라진 이상은 `dq_intermittent`, 사건 다섯 : `dq_alarm` · `dq_resolved` · `dq_intermittent` · `dq_digest`(09:07) · `dqwatch_stuck`. 판정은 서브런 단위 표(`dq_flags.tsv`)로 남겨 분석의 굿런 선택에 쓴다. 작업 폴더 `/Data_ssd/LOG/dqwatch/`. 상태 `scripts/dqwatch.sh --status`.
- **감시의 감시** — `scripts/watchdog-lib.sh`(`wd_stamp` 성공 표식) · 각 cron 감시가 좋은 회차 끝에 표식 · chainwatch 가 `config/watchdog.list`(허용 나이 표)로 표식 나이 판정 · netsync 가 chainwatch 를 봄 · postrun 뒤처짐 · **메일 정체(`mail_stall_alarm_min` 120 분)는 소리 알람** · 사건 `watchdog_stale` · `host_rebooted`(부팅 뒤 첫 회차) · `host_rebooted_hold`(hold 가 있는 재부팅은 소리 없이 책임자 메일) · `daq_idle`(수집이 60 분 넘게 서 있는데 hold 없음) · rcmon ★ 줄 · **운영 표식 가드** `scripts/ops-guard-lib.sh` + `/Data/LOG/ops-repo.path`(그 경로가 아닌 저장소의 `daq-alarm.sh` 는 소리 없이 rc 0, `send_mail.py` 는 rc 7 ; 표식 없으면 잠그지 않음).

| 갈래 | 커밋 | 검토 | 시험(구현자 보고) |
|---|---|---|---|
| dqwatch | 1 회전 `8091830..1d19071` · 2 회전 7 개 `..f83e5b4` · 3 회전 8 개 `..cf1e9d9` · 병합 `15138a9` · 문구 `59fb8e8` | 1 회전 '고치면 승인'(막는 지적 M1~M4) → 2 회전 '고치면 승인'(N1 상태 저장 순서 · N2 PRD 폴더 없음이 정상 표식 · N3 시험이 운영 표식에 잠김) → 3 회전은 오케스트레이터가 격리 사본으로 N1 재현 확인(실패한 회차 다음에 dq_alarm 1 통 ; 고치기 전 0 통) | dqwatch 117/0 · dqjudge-state 76/0(신설) · daq-notify-queue 58/0 · 새 시험을 1 회전 코드에 돌리면 dqwatch 30 · dqjudge-state 22 실패 |
| 감시의 감시 | 12 커밋 `8091830..97a4055` + 3 회전 `ea0ca33 ef95625 87e824f` · 병합 `c716889` | 1 회전 '고치면 승인'(B1 시험이 진짜 알람 · 메일에 닿음) → 2 회전 '고치면 승인'(B2 hold 를 지운 회차에 곧바로 daq_idle) → 3 회전 수정 + 오케스트레이터 격리 확인 | chainwatch-watchdog 128/0 · chainwatch-idle 84/0 · ops-guard 34/0 · send-mail-rc 26/0 · mailq-send 126/0 · faultwatch 95/0 · runchange 56 · autonomy 90 · pane-tmux 8 · 기존 스위트 전부 통과 |

**⑤ 되돌려 보기 — 지난 사건을 새 감시가 언제 알렸을까** (구현자 R1~R7 + 오케스트레이터 대조).

| 2026 년 사건 | 자료에 나타난 때 | 실제로 안 때 | 새 감시의 알림 | 지표 |
|---|---|---|---|---|
| PMT A 파형 일그러짐 | 06-14 14:36:41 | 12-26 (195 일 뒤) | **14:38** (2 서브런 뒤) · 둘째 구간 16:06 · 4234 sub 1 | f_tail ×17.9 · f_es ×19.8 · f_w50 ×6.8 · f_shape ×10.9 |
| 동굴 PMT 10 · 23 · 21 단자 | 12-03 | 12-08 (5 일 뒤) | 런 시작 20 분 뒤(런 QA) | s_tofs +216 ns ×6.9~7.5 |
| 동굴 PMT 1 ↔ 11 입력 뒤바뀜 | 12-03 06:51 | 12-04 (1.5 일 뒤) | 07:11 | s_swap · s_pair |
| PMT 33 접촉 (12-08 현장 작업 뒤) | 12-08 21:23 | 몇 시간 뒤 | 21:43, 재체결 뒤 '해소' 자동 | s_off50 ×7.6 |
| PMT 33 재발 | 12-13 07 시 무렵 | 12-24 (11 일 뒤) | 12-13 13:08 | s_off50 ×3.6 |
| PMT 33 비트 상승 | 12-24 11:54 · 16:03 | 12-24 저녁 | 12:44 | s_bit_hz ×2.4 · s_pair |
| 동굴 트리거 다중도 고장 | 12-05 13:43 | 12-06 21 시 (32 시간 뒤) | 15:07 (84 분 뒤), 약한 흔적 00:57 | g_rate ×7.8 · g_nlow ×15.9 |
| veto PMT 18 · 33 신호 감소 | 11-19 22 시 | 11-21 (2 일 뒤) | 23:06 (같은 밤) | s_tag_med ×2.7 |
| PMT 7 기준선 드나듦 | 11-19 17:45 | 몰랐다 | 17:45 부터 | s_off50 ×5.7~12.9 |
| 메일 인증 실패 · 웹 발행 정지 · faultwatch 정지 · tailfinish 미동작 | — | 11 일 · 27 일 · 9 h 50 m · 한 달 | 표식이 허용 나이를 넘으면 메일, 메일 정체는 120 분 뒤 소리 | 감시의 감시 |
| **강풍 배열 틀어짐 (11-29)** | 01:08 | 11-30 | **못 잡는다** (판 사이 동시율은 2 단계) | — |
| **PC 꺼짐 · 사이트 망 단절** | — | — | **못 알린다** (PC 밖 장치 필요) | — |

정상 8 일(run 4482~4487 · 4500 · 4501) 거짓 경보 : 창 OK 245,093 · WARN 670 · ALARM 444 · NA 870, 선언 2 건 = 둘 다 PMT 33(실제 문제), **PMT 33 을 빼면 선언 0 · ALARM 창 2 · WARN 333(0.14 %)**. 되돌려 보기 R4 의 PMT 7 · PMT 17 알람은 거짓이 아니었다(⑥).

**⑥ 곁들여 찾은 것.** (가) PMT 7(ch14) 기준선이 11-19 17:43 부터 수십 분~몇 시간 단위로 오갔다(run 4458, 비트 꺼진 사건 S_ADC 중앙 16~19 ↔ 38~43, 11-20 11:5x~12:2x 에는 73~172, 짝 PMT 10 은 0.011~0.018 불변) — 실제 기준선 불안정(원인은 접촉 · 빛 · 전기를 못 가름, 추정 접촉), 그때까지 어느 감시도 몰랐다. 대신 이렇게 깜빡이는 문제는 선언 · 해소 메일을 여러 번 만든다(18 시간 7 번). (나) PMT 17 의 `s_ineff` · `s_tag_med` 알림(11-19 22:28)은 PMT 17 이 아니라 **짝 PMT 16 이 22:28~22:33 에 잡음으로 켜져**(비트 몫 13.1 → 15.9 %) 짝 태그 표본이 오염된 것 — 짝의 비트율을 알림에 싣는 보강이 필요(백로그). (다) 동굴에서는 FADC 네 채널에 신호가 없다(run 4501 sub 900 : 1,364 사건 전부 EventType 2, 채널별 최댓값−기준선 5 ADC 이하) → FADC 파형 지표는 '판정 못 함', 기준선 지표만 판정. (라) FADC ch0 기준선 RMS 가 런마다 한 값(4470~4500 : 1.92~2.39)인데 **run 4501 만 1.21**, 네 채널 기준선은 12-10 → 12-26 에 2.1~2.7 ADC 같이 내려옴 — 원인 미확인, 허용폭 안.

**⑦ 배포.**
- 감시의 감시 : 06:32:40 push · **06:33:07 운영 pull**(e8c219a → c716889, 알람 없음 · cron 회차 사이) · **06:34:01 운영 표식** `/Data/LOG/ops-repo.path` 생성(운영 판 '운영', 작업 클론 '운영 아님 -- 잠김') · 06:35 운영 `config/notify.params` 에 `on_watchdog_stale = mail` · `on_host_rebooted = both` · `on_host_rebooted_hold = mail` · `on_daq_idle = both` · `mail_expert_events` 끝에 `host_rebooted daq_idle` · `chain_postrun_lag_max = 30` · `mail_stall_alarm_min = 120` · `mail_failed_window_h = 24` · `chain_idle_alarm_min = 60`(백업 `config/notify.params.bak-20261227-watchdog`, 151 → 163 줄, 자격증명 줄 md5 동일) · 06:35:01 첫 cron 회차에 표식 셋 · 06:37 rcmon pane 재시작(수집 무접촉). ★ **`on_watchdog_stale` 은 예시 기본값(both)이 아니라 mail** 로 넣었다 — 오케스트레이터 선택, 사용자 확인 대상.
- dqwatch : 07:13 병합 → 07:15 push `c716889..59fb8e8` · **07:15:42 운영 pull**(알람 없음) · 07:16 운영 params 에 `on_dq_alarm` · `on_dq_resolved` · `on_dq_intermittent` · `on_dq_digest` · `on_dqwatch_stuck` = `mail`, **`mail_expert_events` 에 안 넣음 = 책임자만**(7 일 시운전), 문턱 키 `dqwatch_*` 는 전부 내장 기본값(백업 `config/notify.params.bak-20261227-dqwatch`, 0600 유지) · 07:16 미리보기 보낸 것 없음 · **기준 승인(잠정, 사유에 '사용자 확인 전')** : `--seed --run 4483`(144 묶음 · 56 s) → `--bless` sadc 210 · glob 1 · cfg 793d6264 35 열쇠 = **run 4483 (12-10) 서브런 0~1439**(12-08 단자 수리 · 12-09 케이블 재체결 뒤, 12-13 PMT 33 재발 앞의 마지막 정상 하루 ; PMT 33 s_off50 중앙 0.048 은 평소의 약 1.7 배지만 재발 0.15~0.60 과 뚜렷이 다름) · `--seed --run 4230 --from 0 --to 599`(600 묶음 · 10 분 54 초) → `--bless --part fadc` 28 열쇠 + 기준 파형 = **run 4230 서브런 0~599**(Cf 선원, 06-12~13, 14:36 앞) · 07:29 `--dry-run` 알림 한 줄(PMT 33) · **07:30:20 `--install-cron`**(crontab 백업 `~/crontab.bak-20261227073020`, 주석 아닌 줄 12 → 14).
- 첫 실제 회차 둘 : **07:35:01~25** `dq_alarm`(새 런 4501, PMT 33 `S:P33:s_off50` 기준 0.04802 → 0.4994 ×9.0) mail rc=0 · **07:40:01~24** `dq_alarm`(6 시간 재알림) mail rc=0 · 둘 다 수신 1 명(책임자), 소리 알람 없음. 07:40 `--status` : 판정한 묶음 119 · **판정 범위 270 / 299 열쇠(90 %)** · 알림 중 1(PMT 33, 12-26 11:36 부터) · 경고 4 · 판정 못 함 29(FADC pulse 지표 7 × 4 + `f_bal`) · FADC 기준선 판정되고 OK(`f_base` ch2 · ch3 배수 0.88 · 0.81 로 경고 폭에 가까움). 감시의 감시 표 열한 줄 전부 정상 · `watchdog_stale` 0 · 09:07 에 첫 요약. 하네스 커밋 열 개(⑨).
- 알려 둘 것 : 기준은 전부 **잠정**이고, FADC 기준 `--part fadc` 는 파형 기준까지 한 런으로 바꾸므로 기준선만 최근 런으로 따로 승인하는 수단이 없다(백로그). `/Data_ssd/LOG/dqwatch/` 의 첫 폴더는 `--status` 로 생겼다.

**⑧ 사고 — 05:04 검토 probe 가 실험실 알람을 실제로 울렸다.** 감시의 감시 1 회전을 검토하던 code-reviewer 가 재현 probe 에서 없는 환경변수 `CHAINWATCH_NOTIFY`(실제 통로는 `--notify` 옵션)를 써서 작업 클론의 진짜 `daq-notify.sh` → `daq-alarm.sh --raise` 가 불렸고 알람 루프가 떴다(05:04:31, 호출 두 번). 검토자가 스스로 알아차려 운영 `--silence` 로 껐다(약 2 분). 오케스트레이터 확인 05:11 : 알람 없음 · daq-notify.log 무접촉 · 큐 0 · 수집 무영향. 메일은 임시 params 라 발송 0. 시험 · probe 가 운영 경로로 샌 세 번째(§11.212 · §11.231). **조치** : 검토 · 시험 · 재현은 격리 사본 + 바깥으로 나가는 끝(알람 · 메일 · 시트 · crontab)을 기록기로 바꾼 뒤에만(`rene-code-change` · `code-reviewer` · 오케스트레이터 프롬프트 필수 항목), 가짜를 넘길 때는 소스에서 옵션 이름을 확인하고 첫 실행에서 가짜가 불렸는지 기록으로 확인, 기록기는 `--dry-run` · `--status` 를 원본으로 넘길 것, 그래도 새면 운영 표식 가드가 마지막 그물.

**⑨ 하네스 (work-web main).** `bcac524`(검토 · 재현 실행 격리 규칙 + 시험은 변이로 확인) · `94bda74`(기록을 고치는 새 사실은 다른 도구로 한 번 더 재서 기록) · `9bffc4e`(daq-status-check : 감시의 감시 표 · cron 목록 · 계수율 하한은 `chain_min_rate`) · `f9ffd01`(incident-playbook : watchdog_stale · host_rebooted · daq_idle · 메일 정체 행) · `8e9e5b9` · `d7ba8ed`(세션 메일은 운영 디렉터리의 `send_mail.py` 로, 기록기는 `--dry-run` 을 원본으로) · `0da4696`(status-check 에 자료 품질 행) · `cd108c8`(incident-playbook 에 dq 행 아홉 + 새 절 §2a '하드웨어를 만진 뒤에는 첫 런의 런 QA 를 보고 끝낸다') · `a28707c`(incident-responder) · `bd8cb3c`(veto-threshold-change · orchestrator : 문턱 변경 뒤 새 cfgid 는 첫 30 묶음이 잠정 기준, 감시 알림 메일로 연 세션은 사건 갈래). 하드웨어 권한 줄은 바꾸지 않았다.

**교훈.** ① 사고 뒤 그 사고 하나를 겨냥한 지표만 붙이면 같은 종류의 다음 사고는 또 몇 달을 모른다 — 원시 신호 전체를 기준과 견주는 일반 감시가 필요. ② 하드웨어를 만진 뒤 첫 런을 기준과 견주지 않으면 새 런이 새 정상이 된다(PMT A 195 일 · 단자 5 일 · PMT 33 11 일, 전부 만진 직후). ③ 감시가 멎으면 알리는 장치(성공 표식)가 감시 자체에도 있어야 한다. ④ 검토 · 시험 probe 는 격리 사본 + 기록기에서만 — 가짜 알림기를 넘기기 전에 옵션 이름을 소스에서 확인. ⑤ 소급 훑기는 표본 간격에 따라 시작 시각을 놓친다(30 서브런마다 1 개 표본으로는 06-14 14:36 의 두 구간을 못 봤고, 전수로 훑자 보였다).

**한계 · 남은 것.** (가) 어중간 상태(꼬리 몫 +0.01~0.03)는 경고까지만 · 모든 채널이 함께 천천히 변하는 것은 기준 대비 30 % 전에 안 울림 · `s_ineff` · `s_tag_med` 는 짝 PMT 잡음에 휘둘림 · 메인 검출기 설정에서는 veto 짝 태그 표본이 작아 두 지표가 판정되지 않음 · 소리 알람은 현장에 사람이 있어야 들림 · 설정 파일이 달라졌다는 것 자체는 그 자리에서 알리지 않음(새 cfgid 는 잠정 기준으로 조용히 시작) · Type B `s_tag_med` 는 표본이 작고 분포가 두 봉우리라 거짓 알림 후보 · FADC 기준(6 개월 전 런)의 `f_base` 가 경고 폭에 가까움 · PC 가 꺼져 있는 동안과 사이트 망 단절은 아무것도 못 알림(제안서 `20261227_orchestrator_external-liveness-proposal.md`, 만들지 않음). (나) **사용자 결정 대기** : ① PMT 33 알림을 케이블 재체결 전까지 접어 둘지(안 접으면 하루 최대 6 통쯤, `scripts/dqwatch.sh --ack S:P33:s_off50 --until <날짜> --reason …`) ② 기준 확정(run 4483 서브런 0~1439 · run 4230 서브런 0~599, 지금 잠정) ③ 7 일 시험 운용 뒤 자료 품질 알림을 전문가 목록으로 넓힐지 ④ 06-14 14:36 · 16:04 · 19:40 무렵 PMT A 신호선에 무엇을 연결했다 뗐는지 · 지금도 붙어 있는지 ⑤ PC 밖 장치(구글 시트 + Apps Script, 사용자 계정 승인 필요) ⑥ `watchdog_stale` 을 소리 알람까지 할지(운영 값 mail) ⑦ 트리거 고장 때 자동 재초기화 · HV 읽기 전용 감시 · 알림 때 Claude 자동 1 차 진단 각각. (다) 백로그(막지 않음) : `s_tag_med` 허용폭 · 기준선 지표만 따로 승인하는 `--part` · `--status` 의 '기준·표본 없음' 문구 · 깜빡이는 열쇠 접기 · 런 끝 꼬리 묶음 · events.pending 상한 · 따라잡기 회차의 6 시간 재알림 · 잠정 기준이 이상 상태에서 잡혔는지 표시 · 요약의 '판정 못 함' 줄 묶기 · s_ineff/s_tag_med 알림에 짝 PMT 비트율 · 판 사이 동시율(배열 기하) 지표 · 사이 상태는 WARN 까지만(§6 에도 올림).

**정정 (12-27 08:0x, 같은 날).** 이 절과 관련 문서의 처음 판(커밋 `e515540` 까지)에 '192 일' 로 적은 날수는 산술 착오였다 — 첫 출현 06-14 → 분석에서 안 12-26 은 **195 일**(산술 ; 06-14 14:36 → 12-26 03 시로는 194.5 일). 이 절 · §10 · 하네스 변경 이력 · §11.142 · 스킬 셋 · 에이전트 정의 하나 · `docs/DQWATCH.md` · 설계 문서 · `scripts/dqwatch.sh` 주석 · `scripts/daq-notify.sh` 의 dq 알림 안내 줄을 195 로 고쳤다. 07:35 · 07:40 에 책임자에게 나간 dq_alarm 메일 두 통의 안내 줄에는 192 로 찍혀 나갔다(전문가 목록 + 책임자 메일 07:49 에는 이 숫자가 없다). 같은 표의 다른 기간(단자 5 일 · PMT 33 11 일)은 다시 세어 맞았다. 곁들여 확인 : 09:07 요약 경로를 07:52 에 미리보기(`--digest --dry-run`, 임시 사본)로 돌려 `일일 요약 : WARN 63 · ALARM 123 · 알림 중 1 · coverage 90 %` rc 0 — 운영 상태 · 알림 로그 불변.

**덱 반영 (12-27 05:20 · 08:1x).** 위 ② ③ 의 정정을 덱 세 벌에도 반영했다(주소는 §11.261 그대로, 전부 비공개). 덱 ① ② 는 05:20 에 PMT A 시작 시각을 고친 판이 게시돼 있다 — ① 은 gain · echo · decide 세 장, ② 는 k1 · open 과 새 장 k1b('일그러짐은 06-14 14:36 에 처음 나타났고 19:41 부터 굳었습니다')라 ② 는 18 장이 됐다(§11.261 의 17 장은 그 전 값). 08:1x 에 게시본 목록의 sha256 을 보관본과 대조해 그 여섯 장과 두 deck.json 이 일치함을 확인했다. 덱 ③ 은 08:1x 에 여덟 장(summary · timeline · pmt33a · pmt33b · flags · result · now · refs)의 PMT 33 서술을 고쳐 Version 12 로 게시했다 : 첫 재발 12-13 아침 · 12-19 오후는 큰 계단 · '재발 없음' 을 '계수율과 시각 지표는 정상, 문턱 바로 아래 신호는 12-27 아침에도 사건의 33~50 %(run 4501 33~42 %)' 로 · 표시 구간에 run 4486 sub ≈ 390 ~ run 4489 sub ≈ 240 추가 · 상태 명령에 dqwatch. 점검 '16 장 · 넘침 없음 · 문제 줄 0' · 낱말 안 줄 갈림 0, 게시본 pmt33b.html 의 sha256 이 보관본과 일치. 옛 판 여덟 장은 `/Data_ssd/LOG/analysis/slides-20261227/d3/old-v11/slides/`, 고친 스크립트는 세션 임시 폴더에만 있다(문자열 치환이라 다시 만들 수 있다). 수집 무접촉, 메일 없음.

#### 11.261 ★ 12-27 03:5x~04:1x : "권고대로 진행" 으로 분석을 10 단계에서 마감 · 슬라이드 덱 세 벌 작성 · 12-26 ~ 12-27 운영 상태 (사용자 요청 12-27, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261227_orchestrator_slides-and-decisions.md`(오케스트레이터 사실 정리, ★ 이쪽이 우선) · 덱 원본 `/Data_ssd/LOG/analysis/slides-20261227/`. 수집 · 하드웨어 · 설정 · crontab · 운영 표 · 굿런 DST 무접촉, 분석 배치 없음, 메일 없음(사건 아님, 책임자가 세션에 있음). 수치는 §11.250~§11.260 의 값 그대로이고 추정은 '추정', 손 계산은 '(산술)'.

사용자 원문 (12-27) : "권고대로 진행해줘 , 위 과정과 주요사항들을 구분해서 슬라이드로 만들어줘, 데이터분석에대한 슬라인드1, 2, 버전으로 따로 진행해주고 모니터링간 발생한 사항도 따로 슬라이드로 만들어줘"

**① 사용자 결정 둘 — "권고대로" 의 범위.** 10 단계 보고(§11.260 끝 '남은 것')에서 권고를 명시한 것은 두 항목뿐이라 그 둘을 결정으로 반영했다(오케스트레이터 해석, 최종 보고에서 사용자에게 한 줄로 밝힘).

| # | 결정 (12-27) | 근거 (§11.260) | 따르는 것 |
|---|---|---|---|
| 1 | 추가 진단(PSD 로 가른 dt 맞춤 정식 표 · 전하 균형 컷 · 메아리 가림 정의별 신호 효율)은 진행하지 않는다. 메인 검출기 자료 분석은 10 단계에서 마감 | 후보를 다 합친 어림 약 1.0σ / 99.4 일(산술 · 추정) -- 판정이 바뀌지 않는다 | 분석 배치 없음. 판정 "M4 자료 99.4 일로는 상관 쌍에서 원자로 IBD 를 가를 수 없다" 그대로 |
| 2 | DRAM 미정렬(0/8)로 시작한 굿런 4 개(run 4237 · 4280 · 4292 · 4294, 합 10.9 일)는 굿런에 둔다 | 4280 · 4292 · 4294 는 이웃 정렬 런과 구별되지 않음, 4237 만 작은 차이(시기 효과와 구분 안 됨, 추정) | 굿런 v1 = 72 런 · live 109.83 일 · 보정 99.41 일 불변, `goodruns_v1.tsv` 무변경 |

권고를 명시하지 않았던 것은 **결정 대기 그대로**다(§11.142 표) : DST 스키마 3 재생성(72 런 약 11 h, 추정) · X1 컷 채택 · prompt 창 위 끝 5.9 MeV · 메아리 제거 채택 · PMT B 단독 PSD 후보 컷 · `--adc-cut 120` · 우발 추정법(운영 지표 표 · 분석팀 통보) · n-H 지연 창 · n-Gd DT_MIN · 쌍 선택 컷(동결 대 운영) · 이득 보정 기준선 · 기준 veto U150 · 06-14 18:35~19:41 PMT A 신호 경로 질문 · PMT 33 케이블 재체결 · rcterm 재연결/감시자 정상 마감 · 수집 별도 scope. 오케스트레이터 의견(추정) : 스키마 3 재생성은 판정이 바뀌지 않으므로(표준 0.72σ → 후보 합 약 1.0σ) 급하지 않다. 검출기를 다시 쓰거나 분석팀이 채널별 값을 요구할 때 하면 된다.

**② 슬라이드 덱 세 벌** (Artifact 'Slides' 타입, 전부 비공개 -- 다른 사람이 보려면 사용자가 공유 설정).

| 덱 | 주소 | 장 수 | 버전(작성 시점) | 원본 보관 |
|---|---|---|---|---|
| ① 메인 검출기 자료 분석 · 과정편 (0~10 단계) | https://claude.ai/artifact/TiGHdzHq7GwNTaBEF9HQBK | 24 | 18 | `/Data_ssd/LOG/analysis/slides-20261227/d1/` |
| ② 메인 검출기 자료 분석 · 주요사항편 | https://claude.ai/artifact/78tYQ8EAE4QdJoEX5wa8u8 | 17 | 12 | `/Data_ssd/LOG/analysis/slides-20261227/d2/` |
| ③ 수집 · 감시 중 발생한 사항 (12-24 ~ 12-27) | https://claude.ai/artifact/AUofmANGbyx1Tab5CtpfJ8 | 16 | 11 | `/Data_ssd/LOG/analysis/slides-20261227/d3/` |

- 형식 : 사용자 선호대로 정석 보고 형식(실제 용어, 조치 전후 · 과정 · 결과를 표와 시각표로, 비유 없음, 그림은 선형축 원본). 수치는 전부 §11.250~§11.260 의 값이고 덱과 기록이 다르면 기록이 옳다(덱 ① refs 장 노트에 적음). 세 덱의 마지막 장(refs)은 나머지 두 덱을 링크로 가리킨다.
- 덱 ① 구성(24 장) : cover · map / data · base · gain · gaincorr / veto · kbias · acc · comp · spec / expect · result7 / leak · echo · echoeff · psd · marker / verify · fixes · resource · flow · decide · refs. 그림 17 장(`/scratch/Analysis/main-v1/plots/stage2~stage10/` 의 것을 그대로 올림).
- 덱 ② 구성(17 장) : cover · verdict(결론) · numbers(기준 선택과 최종 수치 10 행) / k1 PMT A 파형 일그러짐 · k2 메아리 · k3 상관 쌍의 구성 · k4 다중 중성자 누출과 X1 컷 · k5 우발 추정법 · k6 기대 신호와 효율 · k7 민감도 · k8 PSD · k9 남는 배경 / method(방법에서 얻은 일곱 가지 규칙) · decided(12-27 결정 둘 + 분석 기준선 상태 5 행) · open(결정 대기 8 행) · next · refs. 그림 5 장(`plots/stage7/01` · `03`, `stage9/01` · `06`, `stage10/01`, 원본과 md5 동일). 조정 요청 다섯(창 몫 0.582 와 그 설명 · k7 '후보 합' 배수 "약 3.4" · k8 에 PMT B 단독은 피크 60 ns 뒤, 두 PMT 합은 지금 DST 정의인 40 ns 뒤 · refs 의 덱 ① ③ 링크 · keep-all) 반영 확인.
- 덱 ③ 구성(16 장, 그림 없음 -- 표 · 막대 · 카드) : cover · summary · timeline / pmt33a · pmt33b(사건 1 PMT 33 신호 이상) / fw(사건 2 재발 감시 정지) / oom1 · oom2 · oom3(사건 3 메모리 폭주로 run 4498 중단) / web(사건 4 런 서머리 발행 정지) / mail(사건 5 자동 알림 오분류) / flags(자료에 남긴 표시) · result(조치 전후 9 행 : 완료 6 · 남음 3) · todo(현장 작업 1 · 결정 4) · now(12-27 03:11~03:16 상태) · refs. 수치 출처 §11.250(이어서) · §11.251 · §11.252 · §11.260 ① 와 사건 보고서, 12-27 03:1x 읽기 전용 상태 점검(faultwatch 묶음 수는 `groups.tsv` 에서 따로 셈 : run 4500 143 묶음 OK 142 · WARN 1, run 4501 03:10 까지 93 묶음 전부 OK).
- 도구 : `/Data_ssd/LOG/analysis/slides-20261227/preview.py` · `check.sh`(google-chrome headless 로 1920×1080 미리보기를 만들고 여백 밖 · 글자 넘침 · 흐름 끝 y>952 를 찾는다. `./check.sh d1` · `./check.sh d1 shot <장>`) · `brk.py <덱 뿌리> <출력 폴더>`('/' · '-' 바로 뒤에서 줄이 갈린 곳을 찾는다, 덱 폴더에는 쓰지 않는다). 그림 원본 `…/figs/`. 덱 ② 의 만든 쪽 도구 사본은 `d2/tools/`(`check_ka.sh` · `preview_ka.py` · `linebreaks.py`), 덱 ③ 은 `d3/tools/`.
- 검사 결과(각 덱의 마지막 수정 뒤, 12-27 03:5x ~ 04:08) : `./check.sh d1` → "24 slides · 넘침 없음 · 문제 줄 0", `d2` → "17 slides · …", `d3` → "16 slides · …" 모두 넘침 없음 · 문제 줄 0. 낱말 안 줄 갈림(`brk.py`) 세 덱 모두 0.
- 게시본 대조(12-27 04:10) : 세 덱의 게시본 파일 목록(sha256)과 로컬 원본 · 보관본 -- 다른 것 0(프로젝트 파일 덱 ① 26 · 덱 ② 19 · 덱 ③ 18 개). 덱 ② ③ 보관본은 rsync 체크섬 대조 다른 파일 0. 덱 ① ② 의 `deck.css` 는 바이트 동일(6,505 B, `.nb` 포함), 덱 ③ 은 `.nb` 를 쓰지 않아 그 전 판(6,421 B) 그대로.
- 민감 정보 검사(12-27 04:04) : 세 덱의 본문 · 발표자 노트에 메일 주소 · 계정 이름 · 자격증명 · 내부 망 주소 문자열 0 건(grep).
- 한글 줄바꿈 : 세 덱의 `deck.css` 끝에 `section { word-break: keep-all; }` 를 넣었다(넣기 전에는 "끊겼습니 / 다" 처럼 낱말이 갈렸다, 넣은 뒤에도 넘침 0). keep-all 뒤에도 덱 ① 두 곳("31.6 / | 일의" · "0.30~0.35 / | 일로만")과 덱 ③ 한 장(긴 파일 이름)이 걸려, 덱 ① 은 `.nb { white-space: nowrap; }` 로 값과 단위를 묶고 덱 ③ 은 파일 이름마다 줄을 나눴다.

**③ 덱을 만들며 바로잡은 표기 하나 (기록의 수치는 그대로).** 기대 관측 IBD 의 3~7 MeV 값 0.345 /일은 "1.2~12 MeV 값 0.593 × 0.582" 다. 0.582 = 0.57780 ÷ 0.99206(기대 prompt 스펙트럼에서 3~7 MeV 에 드는 몫 ÷ 1.2~12 MeV 에 드는 몫, §11.256 ③). 1.2~12 MeV 값 0.593 은 1.3785 × 0.430 으로 창 몫 0.992 를 따로 곱하지 않은 값이다(§11.256 ⑤ 의 0.4136 = 1.3785 × 0.3001 과 같은 방식). 따라서 "반응 수 × 0.578 × 효율" 로 곱하면 0.343(메아리 반영 0.278)이 나와 기록값 0.345(0.280)와 0.7 % 어긋나 보인다. 덱에는 0.582 로 적었다. (산술 확인 : 1.3785 × 0.5824 × 0.555 × 0.970 × 0.938 × 0.853 × 0.998 × 0.812 = 0.2802.)

**④ 12-26 ~ 12-27 운영 상태 (12-27 03:42 실측, 읽기 전용).**

| 항목 | 실측 |
|---|---|
| run 4500 | DB 2026-12-25 11:35:57 ~ 12-26 11:35:45, onlbit 1, nfadc 1,972,944 / tfadc 86,384.1 s = 22.84 Hz, nsadc 1,972,736. `/scratch/RAW/004500` FADC 1440 = PRD 1440 |
| 로테이션 | 12-26 11:35 run 4500 → 4501 정상(간격 61 초). chainwatch `rotate` 메일 11:40:06 rc=0, 책임자만 |
| run 4501 | 12-27 03:42 phase=running sub 965, FADC ar 22.96 Hz · SADC ar 22.96 Hz, 감시자 health OK 03:36. 04:04 sub 987 · ar 22.98 Hz, chainwatch 카운터 0, 새 OOM 없음. 다음 교체 12-27 11:35 경 |
| chainwatch | 운용 중, /scratch 마운트, postrun · dataflow · 감시자 살아 있음, 카운터 chain_down 0 · rate_low 0 · rate_high 0 · supervisor_down 0 |
| faultwatch | run 4500 : 143 묶음 중 OK 142 · WARN 1(late 2.2 %, 12-25 15:55 경). run 4501 : 96 묶음 전부 OK(03:40 회차까지). 알림 없음(연속 ALARM 0/2). n=4,5 율 21~22 Hz, low 0.0000 Hz |
| 알림 로그 (12-26 ~ 12-27) | sheetlog 2 통(12-26 02:07 A455 · 12-27 02:07 A456, 각 1 런) · rotate 1 통 -- 전부 책임자, rc=0. 경보(restart · fatal · rate · trigger_fault) 0 건 |
| OOM | 새 전역 OOM 없음. 마지막 줄은 12-26 04:08 의 상한 묶음(16 G) 안 종료 1 건(§11.260 ①) |
| 용량 | /Data_ssd 여유 3.4 T · /data 31 T · /scratch 94 T(30 % 사용) |
| 발행 · 시트 | websummary last_run 4500. sheetlog 밀린 런 0, 원장 Y2026B pending 0 · sent 173 |
| 저장소 | work-web `main` = `origin/main`(3b99d3e), 운영 디렉터리 3b99d3e → **GitHub push 는 반영돼 있다**(§11.142 표의 'GitHub push (사용자)' 행은 완료로) |
| PMT 33 (ch13) | 12-25 06 시대 이후 재발 없음(위 faultwatch). 케이블 재체결은 여전히 현장 몫 |

**교훈 (덱 작업에서 얻은 것, 메모리 `slides-deck-local-preview.md` 에도).** ① padding 이 있는 상자는 `box-sizing: border-box` 로 폭을 잡아야 열 폭 계산이 맞는다. ② 그림 캡션(24 px)은 그림 폭에서 두 줄 이하로 -- 세 줄이 되면 끝 글자만 다음 줄로 넘어간다. ③ 올린 그림(asset)은 덱마다 따로 올려야 한다(다른 덱의 `/_blob/<id>` 는 못 쓴다). ④ 띠 경계가 다른 값(예 : 창 몫 0.578 대 0.582)은 표의 곱이 결과와 맞는지 손으로 곱해 본 뒤 싣는다. ⑤ 덱 세 벌을 나눠 쓸 때 두 벌은 배경 작업으로 돌리고, 쓰는 동안 그 폴더는 건드리지 않는다(읽기만). ⑥ 한글 덱은 `deck.css` 에 `word-break: keep-all` 을 처음부터 넣는다(기본값이면 브라우저가 한글을 음절 단위로 끊는다). ⑦ keep-all 을 넣어도 '/' 뒤에서는 줄이 갈린다 -- 값과 단위는 `white-space: nowrap` 인 span 으로 묶고 `brk.py` 로 확인한다.

**남은 것.** 위 결정 대기 목록(§11.142 표) 그대로 -- 이 절이 닫은 것은 결정 둘뿐이다. 덱은 비공개라 공유는 사용자 몫. 12-26 ~ 12-27 사이 새 사건 없음(위 ④). 다음 교체 run 4501 → 4502 는 12-27 11:35 경.

### 2026-12-26 — 메인 검출기 분석 6 · 7 · 8 단계(기대 신호 · 효율 · 계통 · 민감도, 결과 정리) : IBD 를 n-Gd 상관 쌍에서 가를 수 없다, 28 µs 꼴 성분은 기대 관측의 11~27 배(7 단계 최종), dt 맞춤 가중 치우침 교체 · 다중 중성자 해석 내림 · 8 단계 진단 : 빠른 dt 성분은 multiplicity 를 새어 나온 다중 중성자 사건(veto 표식 가림), X1 컷으로 3~7 MeV 28 µs 꼴 배경 절반 · 9 단계(배경 예산) : '메아리'(PMT A 파형 일그러짐 인공물)가 IBD 효율을 16~19 % 깎고 있었다, 기대 관측 IBD 3~7 MeV 0.345 → 0.280 /일, X1 효율 0.988 · 10 단계(진단) : PMT A 파형 일그러짐은 M4 내내 일정, 두 채널 합 PSD 는 망가졌고 PMT B 단독 PSD 는 살아 있다(γ 손실 2.7 % 에 다중 중성자 prompt 47 %), ch0 국소 기준선 표식이 em1 보다 나음, DRAM 미정렬 4 런 영향 안 보임

#### 11.260 ★★ 12-26 04:0x~05:1x : 메인 분석 10 단계(진단) — PMT A 파형 일그러짐은 M4 내내 일정 · 그 때문에 두 채널 합 PSD 가 망가졌고 PMT B 단독 PSD 는 살아 있다(같은 γ 손실에서 약 4 배) · ch0 국소 기준선이 메아리 표식으로 em1 대용보다 낫다 · DRAM 미정렬 4 런에 영향 안 보임 · 3~5 MeV 쌍의 prompt 는 γ 꼴이라 PSD 로 더 줄일 것은 수 % (사용자 요청 12-24, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261226_orchestrator_day3-facts.md` 7 절(7.1~7.10, 오케스트레이터 검증, ★ 이쪽이 우선) · 분석자 보고 `20261226_monitor-analyst_main-stage10-pmtA-distortion-psd.md`(178 줄, Q1~Q3 · P1~P6 원 수치) · 오케스트레이터 확인 `20261226_orchestrator_stage10-check/`(`PsdChk.C` · `psdchk.tsv` · `DumpPa.C` · `pa_dump.tsv` · `mklist.py` · `psd_fom` · `psd_low` · `psd_full` · `psd_abs` 각 `.py`/`.out`). 분석 자리 `/scratch/Analysis/main-v1/` : 코드 `code/stage10/`(`PaScan.C` · `build_list.py` · `ana10*.py` · `p34b.py` · `p6_dst.py` · `plot10.py`) · 출력 `stage10/{scan,src,list}/` · 표 `tables/pa_*.tsv` 14 개 · 그림 `plots/stage10/` 10 장. 입력 = 굿런 v1 · 물리 런 16 개의 서브런 표본 · 선원 4224 · 4232 · 4234 · 9 단계 쌍 목록(3,799 쌍) 중 1,805 쌍. 수집 · 운영 디렉터리 · 설정 · crontab · 메일 무접촉(메일 없음, 분석 결과). 굿런 DST 재생성 없음, 기준선 불변(X1 · 메아리 제거 · PSD 는 후보로만). 수치는 정본 그대로, 해석에는 '추정'. 분석자 값과 오케스트레이터 값이 다르면 오케스트레이터 값을 쓰고 분석자 값은 '분석자 값' 으로 병기.

**① 방법 · 완결 · 메모리 (7.1).** 완결 표식 : 쌍 목록 재읽기 70/70 · 표본 스캔 18/18 · 선원 3/3, 로그의 오류 문자열 0 파일. 묶음 anon 최대 : 스캔 1.09 GB · 목록 재읽기 1.60 GB · 목록 만들기 1.28 GB(고친 뒤) · 집계 5.86 GB. ★ **12-26 04:08:18 에 16 G 상한 묶음 안에서 메모리 초과 종료 1 건**(dmesg `Memory cgroup out of memory`, python3 anon-rss 16.7 GB — 분석자의 첫 `build_list.py` 가 run 4237 DST 를 통째로 올림). 그 프로세스만 죽었고 수집은 영향 없음(전역 OOM 아님). 분석자가 필요한 서브런만 읽게 고쳐 1.28 GB → §8 상한 규칙이 설계대로 작동한 첫 실례. 분석자 자진 보고 : 대기 루프에서 읽기 전용 `pgrep -f` 1 회(무해, 즉시 중단, 규칙 위반이라 기록만). 수집 : run 4500 정상(05:03 sub 1047, 감시자 health OK 04:55), 12-26 전역 OOM 0, 남은 묶음 0.

**② 사건 단위 대조 (7.2).** 분석 헤더를 include 하지 않는 오케스트레이터 매크로 `PsdChk.C` 로 PRD 원시 파형을 다시 읽었다(정의만 같게 : ped = 처음 100 표본 평균, 문턱 = (w − ped) > F_THR 인 첫 표본, 창 [문턱−10, 문턱+240), 피크 = 창 안 최대, tN = (피크+N 표본 ~ 창 끝)/창 전체 ; t20 = 피크+40 ns 뒤, t30 = 피크+60 ns 뒤 — ★ 이 '꼬리 몫' 이 PSD 변수다). 대상 12,618 사건(839 서브런 파일). 분석자 `pa_list_<run>.root` 와 (run, sub, evt) 로 맞춘 **12,607 사건에서 ch0 t20 · t30 |차| 최대 1.2×10⁻⁵ · 0.9×10⁻⁵, ch1 은 |차| > 10⁻⁴ 가 5 사건뿐**(전부 문턱 표본이 0~94 인 병적 기준 single, 비가 정의되지 않는 사건, 부동소수 차이). 잘 정의된 사건은 전부 일치. 분석자 트리의 role 열은 쌍 구성원이 기준 single 과 겹치면 기준 쪽 값이 들어간다 → 쌍 구성원은 `pairs.tsv` 의 (run, sub, evt) 로 찾아야 한다(트리 48,916 사건 = 목록 51,515 줄 − 겹침).

**③ Q3 — 일그러짐은 M4 내내 일정 (7.9 · 분석자 Q3).** 평균 파형 : 계단 전(4224 · 4232)에는 ch0 이 ch1 과 같은 한 봉우리, 계단 뒤(4234 · 4237 · 4370)에는 봉우리(~410 ns) 뒤 약 60 ns 간격 혹(약 400 · 460 · 520 · 580 ns)과 730~860 ns 의 넓은 혹, 기록 끝에서 기준선 아래로 내려간다(둘째 혹이 첫 혹보다 크다). ch1 은 다섯 런 전부 같은 단일 봉우리. 4237(06-14)과 4370(10-07)의 ch0 꼴이 거의 같다. 보통 사건, 합 NPE(측정) 600~1500 구간 :

| run | 날 | ch0 t20 | ch1 t20 | ch0 끝−처음 [ADC] | q0/(q0+q1) 중앙 | q0/q1 중앙 |
|---|---|---|---|---|---|---|
| 4224 AmBe | 06-11 (전) | 0.312 | 0.289 | +1.05 | 0.401 | 0.670 |
| 4232 Cf | 06-14 (전) | 0.314 | 0.292 | +1.05 | 0.416 | 0.712 |
| 4234 Cf | 06-14 (후) | 0.552 | 0.294 | −55.7 | 0.484 | 0.937 |
| 4237 | 06-14 | 0.549 | 0.287 | −47.6 | 0.478 | 0.917 |
| 4246 | 08-11 | 0.540 | 0.281 | −40.9 | 0.459 | 0.847 |
| 4302 | 08-20 | 0.541 | 0.278 | −41.4 | 0.466 | 0.872 |
| 4350 | 09-17 | 0.543 | 0.286 | −39.0 | 0.461 | 0.854 |
| 4370 | 10-07 | 0.546 | 0.294 | −38.7 | 0.456 | 0.840 |

★ 12-27 정정 (§11.262) : 위 표의 4232 = '전' 은 어중간 구간(서브런 5~7)을 읽은 값이다. 4232 는 sub 10~17(16:04:30~16:12:30)에 일그러짐이 한 번 났다 사라졌고 같은 꼴이 4231 sub 1249~1296(14:36:41~15:24:41)에도 있었다. 정상(0.304~0.317) · 일그러짐(0.581~0.628)은 전수 훑기에서 서브런 단위로 갈렸다.

ch0 꼬리 몫(합 600~1500 NPE) 06-14 0.549 → 10-07 0.546, 06-23 이후 0.538~0.546 ; ch0 끝−처음 −47.6 → −38.7 ADC(조금 줄어듦) ; ch1 t20 0.281~0.290 (4280 재기동 직후만 0.302 · 4281 0.299). 추세 둘 : ch0 끝−처음이 −48 → −39 ADC 로 줄고 q0/q1 이 −8 %(PMT A 상대 신호 감소, §11.251 의 q1/q0 +4.7 % 와 같은 방향). 2b 의 스케일 s 약 7 % · ρ 1.00~1.037 에 비해 일그러짐 지표는 ±1 % · ±10 ADC 안 → 일그러짐이 2b 드리프트를 만든다고 보기 어렵다(추정, 정량 상관은 안 냄). 전하 몫 bal = q0/(q0+q1) 이 ch1 NPE 구간에 따라 0.55 → 0.46 → 0.31 → 0.21 로 내려가는 것은 '한쪽 쏠림 사건' 과 구간 정의(ch1 NPE 로 묶음)가 섞인 값이라 ch0 비선형의 증거로 읽지 않는다(오케스트레이터).

**④ Q1 — PMT B 단독 PSD 가 두 채널 합(DST psd)보다 낫다 (7.3 · 분석자 Q1 · P2).** FoM = |중앙 차| / √(σn² + σγ²), σ = 1.4826 MAD(분석자 정의 그대로 — 흔히 쓰는 Δ/(FWHM 합)이 아니다, 같은 자료 안 비교용 ; §11.165 의 FoM 과 같은 정의라고 분석자가 적음). n_mid = prompt 가 G 띠(5.888~8.26 MeV)이고 delayed 뒤 400 µs 안에 표식된 타겟 사건이 따르는 쌍(다중 중성자 사건)의 prompt, 분석자 N = 157(오케스트레이터 재읽기는 쌍 156).

| 변수 | 분석자 (γ = G 띠 clean single 4,239) | 내 재읽기 (같은 서브런 G 띠 single 885) | 내 재읽기 (γ = delayed n-Gd γ 842) | 전 표본 (γ = delayed 1,805, 분석자 사건값) |
|---|---|---|---|---|
| 합 t20 (= DST psd) | 0.74 | 0.76 ± 0.11 | 0.89 ± 0.11 | — |
| ch0 t20 | 0.99 | 1.11 | 1.12 | 1.09 |
| ch1 t20 | 0.99 | 1.05 | 1.10 | 1.12 |
| 합 t30 | 0.63 | 0.65 | 0.79 | — |
| ch0 t30 | 0.90 | 1.02 | 1.04 | 0.99 |
| **ch1 t30** | **1.27** | **1.35** | **1.43** | **1.44** |
| 두 채널 규격화 결합 t30 | 1.24 | 1.39 | 1.37 | — |

중앙값(내 재읽기) : n_mid 합 t20 0.4384 · ch0 t20 0.5541 · ch1 t20 0.3276 · ch1 t30 0.2209(σ 0.0187) / delayed γ 0.4167 · 0.5387 · 0.2953 · 0.1859(σ 0.0157) — 분석자 표(0.4383 · 0.5541 · 0.3277 · 0.2212 / γ 기준 0.4193 · 0.5393 · 0.2960 · 0.1872)와 같다. 닫힘 : delayed γ 대 G 띠 기준 single FoM 0.04~0.12(분석자 0.02~0.10). 분석자 Q1 결론 확인. 합 PSD 가 나쁜 까닭(분석자 추정)은 ch0 꼬리 몫 0.54 와 ch1 0.30 이 사건마다 다른 전하 몫으로 섞이기 때문 — 3~5.888 MeV 기준 single 에서 합 t20 의 σ 가 0.074(G 띠 0.021)로 넓어지는 것으로 확인된다(⑥ 의 한쪽 쏠림 사건 때문). 선원 런(P2, `pa_p2_source_psd.tsv`) : 정의 n = 뒤 (1,100] µs 안 n-Gd 포획(G 창)이 따르는 사건, γ = n-H 포획 창 사건으로 앞 (1,400] µs 에 사건이 있는 것(2.2 MeV 포획 γ). AmBe 4224(계단 전) FoM t20 합 1.02 · ch0 0.73 · ch1 0.83, t30 합 1.14 · 0.86 · 0.96(계단 전에는 두 채널 꼬리 기준선이 같아 합이 가장 좋다) ; Cf 4232(전) · 4234(후)는 모든 변수 0.01~0.09(Cf 는 분열 γ 가 prompt 를 지배해 참조 불가, §11.165 와 같음). 계단 전후 같은 γ(Cf 2.2 MeV 포획)의 채널별 꼬리 몫 : ch1 중앙 0.291 → 0.292 · 폭 0.027 → 0.028(불변), ch0 0.313 → 0.549 · 폭 0.033 → 0.019. 계단 뒤 중성자 선원(AmBe) 런이 없어 '계단 뒤 ch1 이 버티는가' 는 선원으로는 못 보고 물리 런으로 대신했다.

**⑤ ★ 분석자 보고와 다르게 읽는 것 — γ 기준(clean single)이 오염돼 있어 성능 수치가 기준에 따라 두 배 달라진다 (7.4).** 분석자의 'γ 기준 99 % 등가 컷(중앙 + 2.326σ) 위 몫 : ch1 t30 n_mid 0.236 · γ 0.053' 은 γ 기준을 같은 띠 clean single 로 잡은 값이다(꼬리가 무겁다는 것은 분석자도 적음). 원인 = 기준 표본에 γ 가 아닌 사건이 섞여 있다(분석자 사건값 전수, NPE 몫 sh = q0/(q0+q1)) :

| 기준 single 띠 (보정) | N | ch0 국소 기준선 < 150 (메아리 꼴) | sh > 0.75 (PMT A 쏠림) | sh < 0.25 (PMT B 쏠림) | sh 16/50/84 % |
|---|---|---|---|---|---|
| 1.32~3.02 MeV (726~1816 NPE) | 19,379 | 0.20 % | 12.7 % | 15.6 % | 0.253 / 0.453 / 0.703 |
| 3.02~4.00 | 18,101 | 0.33 % | 21.5 % | 26.9 % | 0.212 / 0.465 / 0.788 |
| 4.00~5.00 | 2,307 | 3.99 % | 51.9 % | 9.7 % | 0.284 / 0.756 / 0.832 |
| 5~5.888 | 183 | 25.7 % | 64.5 % | 1.6 % | 0.541 / 0.782 / 0.944 |
| 5.888~8.26 (G) | 4,220 | 4.41 % | 5.4 % | 0.0 % | 0.415 / 0.508 / 0.583 |
| 8.26~12 | 701 | 2.00 % | 0.7 % | 0.0 % | 0.493 / 0.552 / 0.598 |
| (대조) 쌍의 delayed | 1,805 | 2.27 % | 1.2 % | 0.1 % | 0.417 / 0.502 / 0.567 |
| (대조) prompt 3.02~5.888 | 527 | 0.57 % | 3.2 % | 1.7 % | 0.374 / 0.454 / 0.566 |
| (대조) prompt G 띠 | 448 | 0.22 % | 0.0 % | 0.0 % | 0.394 / 0.469 / 0.558 |

같은 n_mid 표본을 γ 기준만 바꿔 보면(ch1 t30, 분석자 사건값 전수) :

| γ 기준 | 중앙 / σ | 컷 | 기준 자신 컷 위 | delayed γ 컷 위 | n_mid FoM | n_mid 컷 위 | G 띠 prompt 중 X1 통과 257 쌍 컷 위 |
|---|---|---|---|---|---|---|---|
| G 띠 clean single 그대로 (4,216) | 0.1872 / 0.0194 | 0.2324 | 5.3 % | 0.9 % | 1.25 | 23.7 % | 15.6 % |
| 〃 정리 뒤 (기준선 ≥ 150 · sh 0.25~0.75, 3,930) | 0.1874 / 0.0188 | 0.2312 | 4.6 % | 1.0 % | 1.26 | 26.3 % | 16.3 % |
| **delayed n-Gd γ (1,805)** | **0.1853 / 0.0161** | **0.2227** | **2.7 %** | 2.7 % | **1.44** | **47.4 %** | 27.2 % |

→ **가장 깨끗한 γ 표본(쌍의 delayed)을 기준으로 하면 γ 손실 2.7 % 에서 다중 중성자 prompt 의 47 % 를 가른다**(같은 조건에서 DST 꼴 합 t20 은 γ 손실 2.0 % 에 12.2 %, 합 t30 은 2.3 % 에 9.6 %). n_mid 의 절반을 버리는 컷에서 γ 손실 : ch1 t30 2.3 %(delayed γ) 대 합 t20 11.3 %. n_mid 의 ch1 t30 분포는 두 봉우리가 아니다 : [0.17,0.20) 에 11.5 %(delayed γ 는 65.1 %), 최빈 [0.22,0.23) → γ 꼴 몫은 많아야 약 18 %, n_mid 는 80 % 이상이 되튐 꼴. 되튐 꼴 0.2209(σ 0.0187) 대 γ 0.1853(σ 0.0161)이므로 되튐 80 % 를 버리려면 γ 손실 약 11 %, 90 % 면 약 23 %(가우스 어림) → **쓸 만하지만 깨끗이 가르는 도구는 아니다.** delayed γ 의 ch1 t30 은 dt 에 달라진다 : dt [1,30) 0.1889 ± 0.0006 · [50,100) 0.1822 ± 0.0009(차 6σ), n_mid 쌍의 delayed 0.1920 ± 0.0013 — 다중 중성자 사건의 delayed 기록 안에 다른 신호가 겹친 것으로 본다(추정) ; 포획 하나짜리 γ 의 값은 0.182 쪽. 고에너지 clean single 은 γ 가 아니다 : 정리한 기준 single 의 ch1 t30 평균 3~4 MeV 0.1787 · 4~5 0.1809 · G 아래쪽 0.1875 · G 위쪽 0.1932 · 8.26~9.9 MeV 0.2057 · 9.9 MeV 위 0.2191 — 8.3 MeV 위 clean single 은 되튐 꼴(빠른 중성자, 추정). 분석자의 n_hi(≥ 8.3 MeV, N = 158) FoM 0.22~0.47(합 0.26 · ch0 0.36 · ch1 0.47, ±0.11)이 낮은 까닭이다(기준 자체가 되튐 꼴).

**⑥ ★ 새로 본 것 — 3~5.9 MeV clean single 의 절반 가까이가 한쪽 PMT 에 쏠린 사건이다 (7.5).** ⑤ 첫 표 : sh < 0.25 또는 > 0.75 인 몫이 1.2~3 MeV 28 % · 3~4 MeV 48 % · 4~5 MeV 62 % · 5~5.888 MeV 66 % · G 띠 5 %. 쌍의 prompt 는 3~5.888 MeV 에서 4.9 %, G 띠 0 %, delayed 1.3 %. 3~7 MeV 쌍의 우발 몫이 약 6 %(0.43 / 6.93 /일)이므로 prompt 의 쏠림 4.9 % 는 우발만으로 설명되는 크기다(6 % × 약 0.5 ≈ 3 %) → 상관 쌍의 prompt 는 거의 쏠리지 않는다. 4~5.9 MeV 의 PMT A 쏠림(52~65 %) 가운데 기준선이 낮은 것(4 % · 26 %)은 표식 안 된 큰 사건의 메아리다. 나머지(기준선 정상)의 정체는 미확인 — PMT 가까이에서 난 빛(PMT 유리 방사능 · PMT 창/끝 완충부를 지나는 뮤온의 체렌코프 등)으로 본다(추정). 쓸모(후보, 미적용) : 전하 균형 컷(0.25 ≤ sh ≤ 0.75)은 3~5.9 MeV single 을 절반쯤 줄이고 상관 쌍 prompt 는 거의 잃지 않는다. n-Gd 는 우발이 원래 작아 이득이 작고, n-H 는 우발이 98 % 라 절반으로 줄어도 판정이 바뀌지 않는다. γ 기준 표본을 고를 때는 반드시 걸어야 한다. 메모 : 쌍의 delayed 2.27 %(41 / 1,805)는 ch0 국소 기준선이 150 아래다 — 큰 사건 바로 뒤(수 µs)에 온 delayed 라 ch0 전하가 틀리게 재진다(⑧ 의 '회복 6 µs 넘음' 과 같은 현상).

**⑦ 띠 × X1 × dt 별 prompt 의 ch1 t30 꼬리 몫 — 절대값, 기준 표본에 기대지 않음 (7.6, `psd_abs.out`).** γ 값 0.182~0.185(delayed), 저에너지 clean single(정리 뒤) 0.179~0.181, 되튐 값 0.222~0.226(X1 탈락 쌍).

| prompt 띠 [MeV] | X1 통과 이른 [1,30) | X1 통과 늦은 [50,100) | X1 통과 전체 | X1 탈락 전체 |
|---|---|---|---|---|
| 1.32~2.06 | 0.2000 ± 0.0045 (101) | 0.1860 ± 0.0039 (105) | 0.1930 ± 0.0026 (258) | — |
| 2.06~3.02 | 0.1900 ± 0.0043 (71) | 0.1801 ± 0.0033 (74) | 0.1848 ± 0.0023 (186) | — |
| 3.02~4.00 | 0.1922 ± 0.0035 (113) | 0.1825 ± 0.0025 (100) | 0.1871 ± 0.0018 (272) | 0.1967 ± 0.0103 (9) |
| 4.00~5.00 | 0.1821 ± 0.0032 (41) | 0.1847 ± 0.0026 (55) | 0.1863 ± 0.0032 (129) | 0.1926 ± 0.0087 (7) |
| 5.00~5.888 | 0.1999 ± 0.0050 (39) | 0.1838 ± 0.0047 (29) | 0.1929 ± 0.0032 (82) | 0.2220 ± 0.0081 (28) |
| 5.888~7 | 0.2072 ± 0.0029 (76) | 0.2051 ± 0.0091 (22) | 0.2070 ± 0.0027 (116) | 0.2240 ± 0.0036 (78) |
| 7.00~8.26 | 0.2140 ± 0.0025 (97) | 0.1971 ± 0.0056 (21) | 0.2110 ± 0.0021 (141) | 0.2243 ± 0.0019 (113) |
| 8.26~12 | 0.2240 ± 0.0030 (101) | 0.2138 ± 0.0041 (20) | 0.2229 ± 0.0024 (157) | 0.2257 ± 0.0017 (165) |

(괄호 = 쌍 수, 원수 · 우발 포함. 띠 경계는 보정 NPE 726 · 1210 · 1816 · 2420 · 3027 · 3564.2 · 4237 · 5000.14 = 동결 환산으로 1.32 · 2.06 · 3.02 · 4.00 · 5.00 · 5.888 · 7.00 · 8.259 MeV. 분석자 쌍 목록 1,805 쌍 = 표준 쌍 3,799 가운데 prompt 3 MeV 이상 전부 1,305 + 3 MeV 아래 무작위 500 쌍 ; γ 기준 single = 쌍이 있는 서브런마다 띠별 최대 12 개.) 읽기 : ① X1 에 걸린 쌍(뒤에 표식 · 포화 · 12 MeV 초과가 따름)의 prompt 는 5~12 MeV 어디서나 0.222~0.226 = 되튐 꼴 — 8 단계의 '다중 중성자 사건' 이 파형으로 확인된다. ② X1 을 통과한 쌍도 5.888 MeV 위에서는 되튐 꼴이 다수 : 5.888~7 0.207 · 7~8.26 0.211 · 8.26~12 0.223 → 되튐 몫 약 0.6 · 0.7 · 1.0(추정 : γ 0.184 · 되튐 0.224 사이 선형 보간). 8 단계에서 '빠른 중성자(되튐 prompt + 포획 하나)로 본다' 고 한 것의 직접 증거. ③ **3~5 MeV 는 γ 꼴** : 4~5 MeV 는 이른 · 늦은 모두 γ 값, 3~4 MeV 는 이른 쪽만 +0.0135(3.9σ). ④ 1.2~3 MeV 도 이른 쪽이 늦은 쪽보다 높다(+0.014 · +0.010) — 저에너지 되튐 prompt. 3~5.888 MeV X1 통과 쌍의 되튐 몫(추정, 되튐−γ 차 0.040 이 이 띠에도 같다고 둠, 띠별 γ 값 0.1787 · 0.1809 · 0.1861) : 이른 [1,30) **0.27 ± 0.07**(193 쌍) · 늦은 [50,100) **0.07 ± 0.06**(184 쌍). 분석자 P4(3~7 MeV, 컷 위 몫 방식, `pa_p4b_window_recoil.tsv`) X1 이른 0.24 ± 0.08 · 늦은 0.08 ± 0.07 과 같은 크기 → P4 는 방법이 달라도 재현된다(분석자 P4 의 X0 값 — ch1 t30 이른 0.55 · 결합 t30 이른 0.84 등 — 은 5.888~7 MeV 의 되튐 쌍이 끌어올린 값이라 3~5.9 MeV 에는 쓰지 않는다). 뜻 : X1 뒤 3~5.9 MeV 쌍의 prompt 는 대부분 γ 꼴이다 → PSD 로 더 줄일 수 있는 것은 이른 쌍의 약 1/4 가운데 절반(γ 손실 2.7 % 컷이면 약 13 %)뿐. ★ 직접 세면 3.02~5.888 MeV X1 통과 쌍의 컷 위 몫은 전체 7.0 ± 1.2 % · 이른 쌍 8.3 ± 2.0 % · 늦은 쌍 6.0 ± 1.7 % (γ 자체 2.7 %) — '약 13 %' 어림보다 작다, 아래 보충. 긴 성분(3.5 /일)은 γ 꼴 prompt 라 PSD 로 안 줄어든다.

**⑧ P5 — 메아리 가림을 ch0 기준선으로 (7.7 · 분석자 Q2/P5, `pa_p5_*.tsv`, 그림 05).** ch0 처음 20 표본 평균(b20) 분포 : 정상 사건 중앙 175~178, 1 % 분위 164~167(T1). b20 < 150 인 사건은 FADC 사건의 0.32~0.54 %(T1, 분석자) · 1.2 %(T5, veto 사건이 적어 분모가 다름) ; 오케스트레이터 재측정(내 9 단계 파형 추출 `ew_<run>.tsv`) 4244 0.388 % · 4305 0.518 %, Cf 4234 1.72 %. 그 사건들의 앞 사건까지 시간 : (1.75, 2.25] µs 에 61~69 %(분석자 64~70 %), (2.25, 3.25] 10~17 %, 12 µs 뒤 0.0~0.1 %. 98 % 가 문턱 넘은 신호 사건, 기록 면적의 95 %(중앙)가 ch0. 2×2(em1 대용 = 앞 사건까지 (1.5, 3.0] µs & 기록 면적비 < 0.6 ; 9 단계 em1 은 single 목록 · 에너지비라 대용) :

| run (예) | 기준선 낮음 ∩ em1 | 기준선 낮음만 | em1 만 | 둘 다 아님 |
|---|---|---|---|---|
| 4237 | 665 | 595 | 236 | 251,743 |
| 4292 | 744 | 444 | 212 | 239,145 |
| 4370 | 551 | 361 | 33 | 73,769 |

16 런 모두 같은 꼴(기준선만 239~595 · em1 만 26~236) → **기준선 표식은 em1 대용이 놓치는 메아리를 그만큼 더 잡고, em1 만 걸리는 것(보통 사건을 메아리로 잘못 가리는 것, 추정)은 3 분의 1 수준.** 스키마 3 에서 ch0 국소 기준선을 담아야 한다는 요건을 뒷받침한다. 큰 앞 사건(기록 면적 > 6×10⁴ ADC·표본) 뒤 보통 신호 사건(두 채널 · 포화 없음), 16 런 합 :

| dt [µs] | N | 신호 사건 대비 몫 | ch0 b20 차 중앙 [ADC] | 합 NPE 편향 중앙 (16~84 %) |
|---|---|---|---|---|
| (0.5,1.5] | 18 | 2.6×10⁻⁵ | −71 | +4 % (−27 ~ +129 %) |
| (1.5,3] | 3,436 | 5.0×10⁻³ | −176 | +565 % (메아리 자체) |
| (3,5] | 142 | 2.1×10⁻⁴ | −92 | **+161 %** (+1 ~ +368 %) |
| (5,8] | 111 | 1.6×10⁻⁴ | −8 | **+32 %** (−16 ~ +191 %) |
| (8,12] | 92 | 1.3×10⁻⁴ | −1 | −3 % (−18 ~ +50 %) |
| (12,20] | 180 | 2.6×10⁻⁴ | +1 | −1 % |
| (20,50] | 653 | 9.5×10⁻⁴ | 0 | +2 % (−20 ~ +46 %, 위치로 인한 자연 폭) |

편향은 ch0 쪽으로만 생긴다(ch1 은 큰 사건 뒤에도 평소와 같음, 추정 — ch0 의 기준선이 바닥에서 돌아오는 중이라 창 안 적분이 커진다). 큰 사건 뒤 8 µs 까지는 ch0 전하를 믿기 어렵다. 오케스트레이터 대조(`pa_p5_charge_bias.tsv` · `pa_p5_bias_dt.tsv`) : 기록 면적 > 12 만인 부모 뒤 (3,12] µs 사건은 런마다 4~12 건, ch0 기준선 −82 ~ −176 ADC, 합 NPE 편향 중앙 +140 ~ +360 %, 해당 사건은 신호 사건의 1~3×10⁻⁴. 제안(추정) : 메아리 · 큰 사건 뒤 잘못된 전하는 'ch0 b20 < 150 이거나 면적 6×10⁴ 넘는 사건 뒤 8 µs 안' 으로 표시할 수 있다. 정의에 따라 지워지는 몫 · 신호 효율은 재지 않았다.

**⑨ P6 — DRAM 미정렬 4 런 (7.8 · 분석자 P6, `pa_p6_dram.tsv` · `pa_p6_waveform_cmp.tsv` · `pa_p6_dst.tsv`, 그림 06).** 원시 파형 표본 단위(18 런, 서브런 표본 7.3~27.7 만 사건) : 튀는 표본 있는 사건 몫 ch0 0.02~0.04 % · ch1 0.12~0.16 %(T5 표본 4350 · 4370 은 0.14 % · 0.47~0.50 % — single 몫이 0.58 로 커서), 0 표본 0, 4095 표본 0.15~0.17 % · 0.23~0.27 %, 기준선 RMS ch0 3.62~4.09 · ch1 0.86~1.15, 문턱 표본 평균 ch0 203.5~204.3 · ch1 195.4~195.6. 대표 런 :

| run | DRAM | 튀는 표본 사건 몫 ch0 / ch1 | 4095 표본 ch0 / ch1 | 기준선 RMS ch0 / ch1 | 문턱 자리 평균 ± RMS ch0 / ch1 [표본] |
|---|---|---|---|---|---|
| 4237 | 0/8 | 0.00041 / 0.00124 | 0.00161 / 0.00228 | 3.75 / 0.94 | 203.5 ± 13.8 / 195.5 ± 3.9 |
| 4238 | 8/8 | 0.00041 / 0.00133 | 0.00162 / 0.00246 | 3.76 / 1.07 | 204.2 ± 14.3 / 195.5 ± 4.0 |
| 4280 | 0/8 | 0.00027 / 0.00146 | 0.00167 / 0.00233 | 3.71 / 0.97 | 204.1 ± 14.3 / 195.6 ± 4.0 |
| 4285 | 8/8 | 0.00022 / 0.00137 | 0.00161 / 0.00236 | 3.69 / 1.07 | 204.0 ± 14.3 / 195.5 ± 4.3 |
| 4292 | 0/8 | 0.00039 / 0.00140 | 0.00160 / 0.00261 | 3.67 / 0.91 | 204.1 ± 14.3 / 195.5 ± 4.4 |
| 4293 | 8/8 | 0.00033 / 0.00139 | 0.00169 / 0.00266 | 3.73 / 0.88 | 204.0 ± 14.3 / 195.6 ± 4.3 |
| 4294 | 0/8 | 0.00032 / 0.00139 | 0.00167 / 0.00271 | 3.74 / 0.86 | 204.2 ± 14.4 / 195.6 ± 4.4 |
| 4302 | 8/8 | 0.00032 / 0.00133 | 0.00158 / 0.00249 | 3.62 / 0.91 | 204.0 ± 14.3 / 195.6 ± 4.5 |

DST 수준(`pa_p6_dst.tsv`) : 4292 single 율 79.07 Hz · 표준 쌍 44.2 ± 7.1 /일, 4294 79.32 Hz · 48.7 ± 7.4 대 정렬 4288 79.27 Hz · 44.3 ± 7.1, 4302 79.29 Hz · 37.4 ± 6.5. **미정렬 4280 · 4292 · 4294 는 이웃 정렬 런과 구별되지 않는다.** 4237 만 조금 다르다 : ch0 문턱 표본 평균 203.54(다른 런 203.93~204.32, −0.4~−0.8 표본 — 분석자의 '0.3 표본 안' 은 4237 ch0 에는 맞지 않는다), 메아리 확률 0.080 ± 0.003 대 4238 0.100 ± 0.003, single 율 81.69 대 83.30 Hz, 표준 쌍 43.4 ± 2.4 대 46.4 ± 2.6 /일 — 4237 은 계단 직후 9 일(06-14~06-23)이고 pedestal 문제 구간을 포함하므로 시기 효과와 구분되지 않는다(추정). 4280 의 ch1 은 봉우리 높이 −2 % · 꼬리 몫 +0.013(300~800 구간 0.313 대 0.300)이나 바로 뒤 정렬 런 4281 은 0.304, 4282 부터 0.300 → 재기동(08-14 밤) 뒤 몇 시간 데워짐으로 본다(추정, DRAM 무관). **판정(분석자와 같음) : DRAM 미정렬이 자료에 준 영향은 이 지표들에서 보이지 않는다. 굿런에서 뺄 근거 없음(결정은 사용자).**

**⑩ 판정과 어림 (7.10).** 확인된 것 : ① 06-14 19:41 부터의 PMT A 파형 일그러짐은 M4 내내 일정하다. ② 그 때문에 두 채널 합 PSD(DST psd)가 망가졌고 **PMT B 단독 PSD 는 살아 있다**(같은 다중 중성자 표본 · 같은 γ 손실에서 가르는 몫이 약 4 배 : 합 t20 γ 손실 2.0 % 에 12.2 % 대 ch1 t30 2.7 % 에 47.4 %, 'n_mid 절반 컷' 의 γ 손실 11.3 % 대 2.3 %). ③ ch0 국소 기준선은 메아리 표식으로 em1 대용보다 낫다. ④ DRAM 미정렬 4 런에 눈에 띄는 영향 없음. ⑤ X1 에 걸린 쌍과 5.9 MeV 위 X1 통과 쌍의 prompt 는 되튐 꼴(빠른 중성자), 3~5 MeV 쌍의 prompt 는 γ 꼴. PSD 가 줄 수 있는 것은 제한적이다 : 3~5.9 MeV · X1 에서 PSD 로 더 빠지는 것은 쌍의 수 %(직접 센 값 : 3.02~5.888 MeV X1 통과 쌍의 7.0 ± 1.2 %, 이른 쌍 8.3 ± 2.0 %, γ 자체 2.7 % ; 처음 적은 '이른 쌍의 약 13 %' 는 어림이었다), 5.9~7 MeV 는 γ 손실 2.7 % 에 28.4 ± 4.2 %(처음 적은 27 % 는 5.9~8.3 MeV 전체 27.2 ± 2.8 % 값), 긴 성분에는 듣지 않는다. **후보를 다 합친 어림(산술, 추정 — 정식 값 아님)** : 3~5.9 MeV · X1 · 메아리 제거(em1)이면 기대 관측 IBD 약 0.32 /일(9 단계 표의 메아리 반영 전 값 0.319), N_short 약 0.94 × 1.148 ≈ 1.08 ± 0.33 /일 → 99.4 일 율 유의도 약 1.0σ(통계만), 3σ 까지 약 950 일. 표준 선택(3~7 MeV · X0 · 메아리 반영) 0.72σ 에서 1.0σ 로 — **판정('M4 자료로는 IBD 를 가를 수 없다')은 그대로.** 남는 배경의 이름(3~5.9 MeV, X1 뒤) : 긴 성분 3.56 /일(순서 있는 쌍, γ 꼴 prompt, τ 약 200 µs — 검출기 밖에서 열화돼 들어오는 중성자로 본다, 추정) · 28 µs 꼴 0.94 ± 0.30 /일(기대 IBD 0.26 포함 ; 나머지는 포획 둘짜리 쌍과 저에너지 되튐, 추정) · 우발 약 0.35 /일.

**교훈.** ① PSD 는 채널별로 볼 것 — 한 채널이 일그러지면 합이 망가진다(합 t30 FoM 0.63~0.79 대 ch1 t30 1.27~1.44). ② γ 기준 표본은 clean single 을 그대로 쓰지 말 것 — 3~5.9 MeV clean single 의 48~66 % 가 한쪽 PMT 쏠림, G 띠의 4 % 가 메아리 꼴, 8.3 MeV 위는 되튐 꼴이라 같은 컷의 성능이 기준에 따라 두 배 달라진다(n_mid 컷 위 몫 0.237 ↔ 0.474). 쌍의 delayed 나 ch0 기준선 · 전하 몫으로 정리한 표본을 쓰고, 성능 수치는 기준 표본과 함께 적을 것. ③ 큰 DST 는 필요한 서브런만 읽을 것 — 통째로 올린 첫 판이 16 G 상한 안에서 그 프로세스만 죽었다(수집 무영향, 상한 규칙의 첫 실례). ④ 분석자 값은 사건 단위로 대조하면 빠르고 확실하다(12,607 사건 |차| ≤ 1.2×10⁻⁵). ⑤ 분석자 트리 · 목록을 쌍과 맞출 때는 role 열이 아니라 (run, sub, evt) 로.

**남은 것.** 사용자 결정 대기(추가) : ① PMT B 단독 PSD 를 후보 컷으로 쓸지(γ 손실 2.7 % 에 되튐 47 %, 3~5.9 MeV · X1 에서는 쌍의 7.0 ± 1.2 % 가 걸림(γ 자체 2.7 %), 5.9~7 MeV 는 28.4 ± 4.2 %) ② 다음 진단(PSD 로 가른 dt 맞춤 정식 표 · 전하 균형 컷 · 메아리 가림 정의별 신호 효율)을 진행할지 — 판정은 바뀌지 않을 것으로 본다(후보 합 어림 약 1.0σ/99.4 일, 추정) ③ DRAM 미정렬 굿런 4 개 유지(영향 안 보임 — 유지 권고) ④ 스키마 3 요건에 채널별 PSD(ch1 t30 = 피크+60 ns 뒤 꼬리 몫) · ch0 국소 기준선 근거 확보 ⑤ 메아리 제거 채택(ch0 국소 기준선 표식이 em1 보다 나음, 스키마 3 필요). 못 한 것 : 계단 뒤 선원(AmBe) 런이 없어 PMT B PSD 의 되튐 기준을 선원으로 못 잡음 · ch0 60 ns 혹의 원인(케이블 반사/접지, 현장) · 2b 이득 드리프트와 일그러짐의 정량 관계 · 메아리 가림 정의별 신호 효율 · 3~5.9 MeV 에서 되튐−γ 차가 G 띠와 같은지 · 한쪽 쏠림 사건의 정체 · PSD 로 가른 dt 맞춤(정식 표). ★ 다음 진단은 사용자 결정 뒤에 시작한다(분석 배치 없음). 기존 대기(`--adc-cut 120` · X1 채택 · prompt 창 위 끝 · n-H 지연 창 · n-Gd DT_MIN · 우발 추정법 · PMT A 신호 경로 질문 외)는 그대로.

**보충 (12-26 05:2x) — 같은 PSD 컷을 prompt 띠별로 직접 센 값 (정본 7.11).** 컷 = ch1 t30 > 0.2227 (쌍의 delayed 1,805 개 중앙 0.1853 + 2.326 × σ 0.0161). delayed γ 자신의 컷 위 몫 2.71 % (= γ 손실), 대조 n_mid 47.4 ± 4.0 % (156). 컷 위 몫 ± 이항 오차 (쌍 수), 원수 · 우발 포함, 띠 경계는 ⑦ 표와 같다.

| prompt 띠 [MeV] | X1 통과 전체 | X1 통과 이른 [1,30) µs | X1 통과 늦은 [50,100] µs | X1 탈락 전체 |
|---|---|---|---|---|
| 1.32~2.06 | 14.0 ± 2.2 % (258) | 16.8 ± 3.7 % (101) | 9.5 ± 2.9 % (105) | 30.0 ± 14.5 % (10) |
| 2.06~3.02 | 10.2 ± 2.2 % (186) | 16.9 ± 4.4 % (71) | 8.1 ± 3.2 % (74) | 0 / 6 |
| 3.02~4.00 | 6.2 ± 1.5 % (272) | 7.1 ± 2.4 % (113) | 5.0 ± 2.2 % (100) | 22.2 ± 13.9 % (9) |
| 4.00~5.00 | 6.2 ± 2.1 % (129) | 4.9 ± 3.4 % (41) | 7.3 ± 3.5 % (55) | 14.3 ± 13.2 % (7) |
| 5.00~5.888 | 11.0 ± 3.5 % (82) | 15.4 ± 5.8 % (39) | 6.9 ± 4.7 % (29) | 39.3 ± 9.2 % (28) |
| 5.888~7.00 | 28.4 ± 4.2 % (116) | 28.9 ± 5.2 % (76) | 22.7 ± 8.9 % (22) | 46.2 ± 5.6 % (78) |
| 7.00~8.26 | 26.2 ± 3.7 % (141) | 25.8 ± 4.4 % (97) | 14.3 ± 7.6 % (21) | 54.9 ± 4.7 % (113) |
| 8.26~12 | 36.9 ± 3.9 % (157) | 38.6 ± 4.8 % (101) | 35.0 ± 10.7 % (20) | 51.5 ± 3.9 % (165) |
| **3.02~5.888 합** | **7.0 ± 1.2 % (483)** | **8.3 ± 2.0 % (193)** | **6.0 ± 1.7 % (184)** | 31.8 ± 7.0 % (44) |
| 3.02~7.00 합 | 11.2 ± 1.3 % (599) | 14.1 ± 2.1 % (269) | 7.8 ± 1.9 % (206) | 41.0 ± 4.5 % (122) |
| 5.888~8.26 합 (G) | 27.2 ± 2.8 % (257) | 27.2 ± 3.4 % (173) | 18.6 ± 5.9 % (43) | 51.3 ± 3.6 % (191) |

읽기 : 1. **'27 %' 의 출처** — ④ 표의 27.2 % 는 G 띠 전체(5.888~8.26 MeV, X1 통과 257 쌍) 값이다. '5.9~7 MeV 는 27 %' 라고 적은 것은 띠 이름이 부정확했다. 5.888~7.00 MeV 만 따로 세면 28.4 ± 4.2 % (116 쌍)로 같은 크기다. 2. **'이른 쌍의 약 13 %' 는 직접 센 값보다 크다** — 그 값은 평균 이동에서 낸 되튐 몫 0.27 에 n_mid 의 컷 위 몫 0.47 을 곱한 어림(추정)이었다. 직접 세면 3.02~5.888 MeV X1 통과 쌍 가운데 컷 위는 전체 7.0 ± 1.2 %, 이른 쌍 8.3 ± 2.0 %, 늦은 쌍 6.0 ± 1.7 % 다. γ 자체가 2.7 % 새므로 PSD 가 더 거르는 것은 전체 4.3 ± 1.2 %p · 이른 쌍 5.6 ± 2.0 %p. **앞으로는 직접 센 값을 쓴다.** 3. 컷 위 몫으로 다시 낸 되튐 몫 (f − 0.027)/(0.474 − 0.027) (추정 : 되튐 꼴이 n_mid 와 같다고 둠) : 3.02~5.888 MeV 전체 0.10 ± 0.03 · 이른 0.12 ± 0.05 · 늦은 0.07 ± 0.04 ; 3.02~7.00 MeV 이른 0.26 ± 0.05 · 늦은 0.11 ± 0.04 (분석자 P4b 의 0.24 ± 0.08 · 0.08 ± 0.07 과 같다) ; 5.888~7.00 0.57 ± 0.09 · 7.00~8.26 0.53 ± 0.08 · 8.26~12 0.77 ± 0.09 ; X1 탈락 G 띠 1.09 ± 0.08. 평균 이동으로 낸 ⑦ 의 값(3.02~5.888 이른 0.27 ± 0.07 · 늦은 0.07 ± 0.06 ; 5.888 위 0.6 · 0.7 · 1.0)과는 3.02~5.888 이른 쌍에서 1.7σ, 7.00~8.26 에서 약 2σ 다르다 — 평균 이동에는 되튐이 아닌 것(분포 전체의 작은 이동)도 섞였을 수 있다(추정). 두 방법 모두 '5.9 MeV 위는 되튐 꼴이 절반 이상, 3~5.9 MeV 는 대부분 γ 꼴' 이라는 결론은 같다. 4. 판정 불변 : 3~5.9 MeV · X1 에서 이 PSD 컷(γ 손실 2.7 %)이 지우는 쌍은 7 % — '수 %' 그대로이고, 후보를 다 합친 어림(약 1.0σ/99.4 일)에는 PSD 가 들어 있지 않았으므로 그대로다. 5. 한계 : 'γ 손실 2.7 %' 는 쌍의 delayed(n-Gd 포획 γ, 5.9~8.3 MeV)를 기준으로 한 값이다. IBD prompt 가 오는 3~5 MeV 에서 γ 꼴 사건이 이 컷에 얼마나 걸리는지는 따로 재지 않았다 — 그 띠의 X1 통과 쌍 전체(γ 꼴 + 되튐 꼴 + 우발)가 6.2 ± 1.5 % (3.02~4.00) · 6.2 ± 2.1 % (4.00~5.00) 걸리므로 신호 손실은 그 이하다(상한). 정리한 기준 single 의 ch1 t30 평균은 3~5 MeV 에서 0.179~0.181 로 delayed γ(0.185)보다 낮다(⑤).

#### 11.259 ★★★ 12-26 02:40~04:0x : 메인 분석 9 단계(배경 예산) — '메아리'(큰 사건 뒤 1.9 µs 의 가짜 single)가 표준 선택의 IBD 효율을 16~19 % 깎고 있었다 · 원인은 06-14 19:41 부터의 PMT A 채널 파형 일그러짐 · 기대 관측 IBD 3~7 MeV 0.345 → 0.280 /일 · X1 효율 0.988 · 3~5.9 MeV 긴 성분은 순서가 있는 쌍 (사용자 요청 12-24, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261226_orchestrator_day3-facts.md` 5 절(5.1~5.9)과 6 절(오케스트레이터 검증, ★ 이쪽이 우선) · 분석자 보고 `20261226_monitor-analyst_main-stage9-background-budget.md`(283 줄) · 오케스트레이터 확인 `/Data_ssd/LOG/harness/20261226_orchestrator_stage9-check/`(`echo_*.py` · `accsym.py` · `chk9b.py` · `agg9b_check.py` · `ew_slots.py` · `ew_solo.py` · `dram_scan.out` · `EchoWave.C` · 출력 · 그림 `fig_echo_waveform.png`). 분석 자리 `/scratch/Analysis/main-v1/` : 코드 `code/stage9/`(커널 `PairStage9b.C`) · 출력 `stage9/outb/`(72 런, 쌍 목록 `pl9S_*` · `pl9W_*`) · `stage9/srcb/` · 표 `tables/bb_*.tsv` · 그림 `plots/stage9/` 01~09. 입력 = 굿런 v1 72 런 · dst_m2 · veto U150 · 틀 ③ · n-Gd 동결 컷(6~8 단계와 같은 쌍). 수집 · 운영 디렉터리 · 설정 · crontab · 메일 무접촉(메일 없음, 분석 결과). 수치는 정본 그대로, 해석에는 '추정'. 분석자 값과 오케스트레이터 값이 다르면 오케스트레이터 값을 쓰고 분석자 값은 '분석자 값' 으로 병기.

**① 방법 · 완결 · 메모리.** 두 갈래를 같은 쌍 선택으로 셌다 : S = 낮은 띠(P) 사건 먼저 → n-Gd 창(G, 3564~5000 NPE) 사건 나중(표준), W = G 먼저 → 낮은 띠 나중(순서를 뒤집은 대조). 배치(24 G 묶음, 워커 3, 02:40 시작) : 첫 커널 PairStage9 72 런 anon 최대 2.19 GB, 고친 커널 PairStage9b 72 런 **anon 최대 2.56 GB**(03:08~03:33, `#S9 … done` 72/72, 오케스트레이터가 03:34 에 셈), 선원 run 4224 · 4232 · 4234 0.715 GB, error · segmentation · bad_alloc · killed 0 건. **표준 선택 대조 합격** : `bb_std_check.tsv` 에서 PairStage9b 대 8 단계 out2 를 72 런 전부 비교, 다른 런 0 (Np 692,117,297 · A 1,883,391,515 · Riso 675,407,023 · Viso 1,840,580,399 · 실제/가상 X0 3,799 / 1,780 · X1 3,306 / 1,728). 오케스트레이터 독립 재집계(`chk9b.py`, run 4350 · 4305 통째, 커널과 무관하게 DST 에서)도 표준 실제 X0 28 / 29 · 가상 14 / 18 · Np 6,780,089 / 6,060,777 로 같고 띠별 S · W 거울 수 16 칸 × 2 런이 커널 히스토 합과 같다. 03:3x 이후 남은 묶음 0.

**② 오케스트레이터 지시의 결함 둘과 수정 (5.1).** 순서를 뒤집은 쌍 W 의 우발을 '첫 사건을 옮긴 가상' 으로 내라고 지시했고 커널(PairStage9.C)이 그대로 했다. 끝난 28 런(띠 1.2~5.888 MeV, dt 1~100 µs, `accsym_first.out`)에서 S on 2,063 · W on 7,123 · 가상 S 440.8 대 가상 W 679.8(13 옮김, 3 옮김 686.8) → **가상 W / 가상 S = 1.542(1.558)**. 서로 무관한 (P, G) 두 single 의 우발은 순서를 바꿔도 금지 구간 길이(200 + dt + 400 µs)가 같아 거의 같아야 하는데, G single 은 상관된 이웃(어떤 쌍의 delayed · 아래 ③ 의 메아리)을 달고 다니는 몫이 커서 가상 G 첫 사건은 그것을 모르고 우발을 1.5 배로 낸다. 수정 = **거울 방식**(실제 G 첫 사건 + 가상 P 둘째, 표준 S 의 시간 거울, 규격화 Np/A 런별, ρ 는 둘째 쪽 고립 비 띠별). 닫힘(합격, 분석자 PairStage9b) : 거울/S 우발 dt 5~100 ALL — 1.2~2 MeV X0 0.995 ± 0.043 · X1 1.015 ± 0.045 · 2~3 0.983 · 1.010 · 3~5 1.056 ± 0.138 · 1.086 ± 0.144 · **1.2~5.888 0.9945 ± 0.034 · 1.018 ± 0.035**(옛 방식 1.54 · 1.54 · 1.32 · 1.53). 오케스트레이터 거울 대칭(dt 1~100, 28 런이 아니라 72 런 합) : 1.2~2 MeV 403.3 ± 12.2 대 402.2 ± 12.2(0.997) · 2~3 203.2 대 200.4(0.986) · 3~5 42.4 대 45.4(1.071 ± 0.139) · **1.2~5.888 649.3 ± 15.5 대 648.1 ± 15.5(0.998 ± 0.034)**. 띠별 ρ : 첫째 쪽 0.99900 · 0.99907 · 0.99239(3~5) · 0.92923(5~5.888), 둘째 쪽 0.99896 · 0.99892 · 0.99175 · 0.92486 — 5 MeV 위 띠의 ρ 가 0.92 대인 것이 메아리(그 띠 single 의 약 8 % 가 고립 조건에서 빠진다). ★ 오케스트레이터 지시 3 의 처음 해석 'S − W = IBD + 되튐의 상한' 은 거둔다(아래 ⑦).

**③ ★ 메아리 — 큰 사건 약 1.9 µs 뒤에 작은 single 이 한 번 더 기록된다 (5.2 · 5.5).** 발견 경로 : W 의 dt [1,3) µs 가 거의 전부였다(첫 5 런 W on 3,142 가운데 [1,2) 2,397 · [2,3) 709, S 는 17 · 15).
- 확률(굿런 72, 앞 사건 띠별 뒤 (1.25, 3.0] µs 에 다음 single(보정 > 1.2 MeV)이 있는 몫, 대조 창 (51.25, 53.0] µs 를 뺌, `echo_agg.out`, 무작위 기대 약 0.015 %) :

| 앞 사건 [MeV] | ALL | P1 | P2 | 앞 사건 수 (ALL) |
|---|---|---|---|---|
| 1.2~2 | 0.008 % | 0.011 | 0.001 | 429,190,105 |
| 2~3 | 0.053 % | 0.061 | 0.035 | 218,924,919 |
| 3~4 | 0.656 ± 0.001 % | 0.641 | 0.695 | 39,666,953 |
| 4~5 | 5.190 ± 0.010 % | 4.577 | 6.944 | 4,986,592 |
| 5~5.888 | 20.592 ± 0.071 % | 21.868 | 15.652 | 407,568 |
| 5.888~8.259 | 13.387 ± 0.096 % | 13.929 | 11.872 | 155,545 |
| 8.259~12 | 17.068 ± 0.235 % | 16.990 | 17.310 | 34,157 |

  G 띠(정확한 경계 3564~5000 NPE) : ALL 23,849 / 166,106 = 14.36 ± 0.09 %(앞 200 µs 고립 13.76 ± 0.11 %) · P1 15.06 % · P2 12.37 %. 분석자 E1(뒤 (1,3] µs) 값 : 3~4 0.76 % · 4~5 5.74 %(P1 5.07 · P2 7.68) · 5~5.888 21.2 %(22.7 · 15.1) · G 14.4 %(15.1 · 12.4) · 8.3~12 18.2 % — 오케스트레이터 값과 정의(창 · 대조 창 뺌)만 다르다. 셋째 자리 (3.25, 4.0] : G 1.57 %(분석자) 대 1.56 %(오케스트레이터).
- 시간 구조 (run 4305 에서 G 뒤 0.25 µs 칸 : 1.25 µs 전 0 · [1.25,1.5) 3 · [1.5,1.75) 4 · **[1.75,2.0) 114** · [2.0,2.25) 30 …. 7 런 4237 4244 4305 4321 4350 4360 4370, G 부모 39,585 개, 0.125 µs 칸) : (1.5,1.75] 0.520 % · (1.75,1.875] 4.300 % · (1.875,2.0] 6.763 % · (2.0,2.25] 0.874 % · (2.25,2.5] 0.157 % · (2.5,2.75] 1.382 % · (2.75,3.0] 2.554 % · (3.0,3.5] 0.402 % · **(3.5,3.75] 1.559 %**. 누적 (1.25,3.0] 16.645 % · (1.25,4.0] 19.007 %. 72 런 합 G 뒤 0.25 µs 칸(0~4 µs) : 0 0 0 0 27 207 605 **16,235** 2,515 286 1,352 2,627 389 333 1,722 575. → 약 0.9 µs 간격의 세 자리(1.75~2.25 · 2.5~3.0 · 3.5~3.75 µs)이고 고정 지연이다. E2/E1(둘째 single 에너지 / 앞 사건 에너지) 중앙 : 자리별 0.284 · 0.307 · 0.254, 3~5.9 MeV 부모 0.35, 분석자 값 3-4 0.38 · 4-5 0.40 · 5-5.888 0.41 · G 0.26 · 8.3-12 0.23. 4 µs 뒤에 이어지는 약 0.7 %/µs(G 부모)는 E2/E1 중앙 0.8 인 물리 상관(같은 사건의 다른 포획 등, 추정)이다. 부모가 약 3.4 MeV 아래면 메아리가 single 문턱(보정 1.2 MeV) 아래라 목록에 없다.
- 0.25 MeV 칸으로 보면 단조 증가가 아니다 : 3.95~4.2 MeV 2.97 % → 4.95~5.2 18.66 % → 5.7~5.95 23.60 %(P1 27.46 % · P2 6.28 %) → 6.45~6.7 10.47 % → 7.2~7.45 12.71 % → 7.95~8.2 14.02 % → 10 MeV 위 20 % 안팎. 5~6.5 MeV 에 혹이 있다. 시기 의존(런 묶음 × 0.5 MeV 칸, %) : 4237~4238(06-14~07-01) 5.5~6 16.7 · 6~6.5 6.3 / 4239(07-01~07-10) 24.2 · 17.5 / **4240~4244(07-12~08-03) 43.4 · 31.1** / 4245~4246 9.3 · 7.8 / 4280~4307 7.6 · 7.8 / 4313~4333 5.6 · 7.2 / 4344~4376 6.8 · 8.7. 런별 G 몫 : 4237 8.4 % · 4238 10.4 · 4239 14.7 · 4240 23.6 · 4242 22.8 · 4243 20.7 · 4244 23.8 · 4245 10.5 · 4246 10.4 · 4288 11.6 · T5 런 10.6~13.3 %. 7 월(run 4239~4244)에 5.5~6.5 MeV 혹이 특히 큰 원인은 미확인(추정 : 한쪽 PMT 가 포화 가까이 간 사건의 꼬리, 시기 의존은 온도 · PMT 상태).
- 왜 중요한가 : 표준 쌍 선택은 'delayed 뒤 400 µs 안 single 없음' 과 'prompt 뒤 창 안에 delayed 말고 single 없음' 을 요구하는데 메아리가 이 둘을 깬다. 7 단계 효율 사슬에는 이 손실이 없다(⑤ 의 g_echo).

**④ ★★ 메아리의 정체 — 06-14 저녁부터 PMT A(ch0) 채널 파형이 일그러졌다 (오케스트레이터가 PRD 원시 파형을 직접 봄, 5.7).** 방법 : `EchoWave.C`(읽기 전용, 6 G 상한 묶음)로 PRD 의 `F_Waveform_0`(ch0 = PMT A) · `F_Waveform_1`(ch1 = PMT B)을 읽었다. 기록 길이 496 표본 = 992 ns, pulse 는 + 방향, 기준선은 ch0 176 · ch1 154 ADC, 포화는 약 3,920~3,940. 사건마다 처음 20 표본 평균(국소 기준선) · 마지막 20 표본 평균 · 면적 · 봉우리 높이/위치를 내고 바로 앞 사건과의 시간차(TCBTRGTime)로 '뒤따름' 을 골랐다. 읽은 것 : AmBe run 4224 서브런 5~7(06-11) · Cf 4232 서브런 5~7(06-14 15:54~, 계단 전) · Cf 4234 서브런 5~7(06-14 19:41~, 계단 뒤) · 물리 run 4244 서브런 5000~5009 · run 4305 서브런 700~709.
- **계단 전 (4224 · 4232)** : ch0 와 ch1 이 같은 꼴의 깨끗한 한 봉우리 pulse. 큰 사건(면적합 > 150,000) 평균 ch0 : 표본 200 1,855~1,980 → 205 2,544~2,607(봉우리) → 240 907~977 → 280 334~357 → 360 이후 172~190(기준선). 기록 끝 − 처음 ch0 +1~+9 ADC, ch1 +1~+7. 봉우리 표본 ch0 203~207 · ch1 205~208. ch0 면적 몫 0.40~0.42.
- **계단 뒤 (4234 · 4244 · 4305)** : ch1 은 그대로인데 **ch0 파형이 여러 혹으로 갈라지고 기록 끝에서 기준선 아래 ADC 바닥까지 내려간다.** 4234 큰 사건 평균 ch0 : 200 996 → 205 1,063 → 220 867 → **240 1,659 → 260 1,499** → 280 869 → 320 336 → 360 392 → **400 665** → 440 417 → **470 80 → 490 12**(기준선 176). 같은 사건의 ch1 : 205 3,482 → 210 3,600 → 240 1,325 → 320 214 → 490 176. 4244 · 4305 큰 사건 평균 ch0 : 200 1,670~1,887 → 205 2,104~2,209 → 240 3,495~3,671 → 280 3,245~3,396 → 320 1,826~1,878 → 360 531~561 → 400 1,407~1,457 → 440 1,532~1,607 → 470 687~721 → 490 4~13. 보통 사건(뒤따름 아닌 FADC 사건)의 '기록 끝 − 처음' ch0 중앙값(면적 20k~60k / 60k~120k / 120k~233k) : 4234 −46 / −95 / −170 · 4244 −37 / −77 / −163 · 4305 −35 / −62 / −50(표본 19), ch1 은 +1~+7. 봉우리 표본은 ch0 232~239 · ch1 203~208(ch0 주 봉우리가 약 56 ns 늦다). 같은 면적 구간(120k~233k)에서 ch0 봉우리 높이 / ch1 봉우리 높이 = 계단 전 2,192/2,765 · 2,313/3,046(0.76~0.79) → 계단 뒤 1,190/2,918(0.41). ch0 면적 몫 0.42 → 0.47~0.50.
- **메아리 사건 = 큰 사건 뒤 (1.75, 2.25] µs 에 기록된 사건** : 그 사건의 ch0 국소 기준선(처음 20 표본 평균) 분위 10/50/90 % — 4234 1 / 59 / 129 · 4244 1 / 1 / 1 · 4305 1 / 1 / 57 ADC(정상 176), 앞 사건이 남긴 언더슈트에서 아직 못 돌아온 상태다. 기록 안에서 ch0 가 바닥에서 올라갔다 다시 내려온다(4305 평균 표본 5 7 → 190 175 → 240 549 → 280 768 → 320 726 → 360 447 → 400 134 → 440 39 → 490 26 · 4244 320 에서 818 · 4234 5 36 → 260 431 → 490 118). 같은 사건의 ch1 은 4244 · 4305 에서 평평(219~267, 기준선 +70~90), 4234 에서 작은 혹(210 에서 342, 부모 3,481 의 약 5 %). 사건 면적의 ch0 몫 중앙 4234 0.96 · 4244 0.95 · 4305 0.91(보통 사건 0.41~0.50), 면적합/부모 중앙 0.274 · 0.187 · 0.167. 수 : 4234 서브런 3 개에서 큰 부모(> 120,000) 뒤 (1.75, 2.25] 6,885 건 대 대조 창 (6, 6.5] 767 건 · 4244 117 대 0 · 4305 103 대 0.
- 계단 전 : 4224 는 41 건 대 대조 창 33 건(초과 없음, 뒤따름의 ch0 국소 기준선 173/175/184, 면적비 0.028). 4232 는 382 대 277 건이지만 뒤따름이 보통 사건이다(ch0 국소 기준선 175/177/179, 면적비 0.79, ch0 몫 0.41 = Cf 분열의 물리적 동시 사건).
- **판정(사실)** : 메아리는 둘째 빛 신호가 아니다. 큰 pulse 뒤 PMT A 채널(ch0)의 기준선이 바닥까지 내려갔다가 되돌아 올라오는 출렁임이 DAQ 에 별도 사건으로 다시 잡힌 것이다(면적의 91~96 % 가 ch0, ch1 에는 pulse 가 없다). 이 일그러짐은 Cf run 4232(06-14 18:35 종료)에는 없고 run 4234(06-14 19:41 시작)부터 있다 = 2 단계 후속(2b)의 'PMT A 만 +35 %' 계단(§11.251 ⑦)과 같은 시각이다. ★ 12-27 정정 (§11.262) : 이 일그러짐은 run 4232 에 "없다" 가 아니라, 06-14 14:36:41~15:24:41(run 4231 sub 1249~1296, 48 서브런)과 16:04:30~16:12:30(run 4232 sub 10~17, 8 서브런)에 같은 꼴이 먼저 나타났다 사라졌고 19:41 부터 굳었다. 9 · 10 단계가 읽은 4232 서브런 5~7 은 그 사이의 어중간 구간(꼬리 몫 +0.01~0.03)이라 정상으로 보였다. 전 서브런 5,658 개 훑기 결과는 §11.262 ②.
- **추정** : ① 시각이 고정(1.9 · 2.8 · 3.6 µs)인 것은 출렁임의 주기(약 0.9 µs)와 맞는다 — 둘째 · 셋째 자리의 파형은 직접 보지 않았다 (→ 자리별 값으로 확인, 아래 5.9). ② 06-14 18:35~19:41 에 바뀐 것은 HV 이득만이 아니라 PMT A 의 신호 경로(커넥터 · 케이블 · 종단 · 베이스) — FADC ch0 입력단일 수도 있다(5.9) — 일 가능성이 크다 — HV 설정값은 시트 · rundesc 모두 1680 / 1642 V 그대로이고 시트 4234 행에 'Crashed' · 'Time after HV ON 1m' 이 있다. 'PMT A 이득 +35 %' 는 일그러진 파형의 면적이 늘어난 것일 수 있다. 무엇이 바뀌었는지는 현장 확인 필요(사용자). ③ 2b 에서 본 에너지 의존 드리프트(n-Gd +8.9 % 대 single +6.2 %)와 M4 안 약 7 % 변동, 그리고 M4 의 PSD 분리력이 6 월 선원 런보다 나쁜 것(§11.161 : 꼬리 비율 4221 0.29 대 4332 0.40)은 ch0 의 늦은 혹 · 언더슈트 때문일 수 있다 → PMT B 단독으로 PSD · 에너지를 다시 내면 나아지는지 10 단계에서 시험한다. (분석팀 새 헤더의 `ECHO_DT_MIN_US 1.8 · ECHO_DT_MAX_US 3.0 · ECHO_FRAC 0.4` 가 이것으로 보인다 — 추정.)
- **분석에 주는 것** : (가) 메아리는 인공물이라 사건 목록에서 빼는 것이 맞다. 가장 정확한 판별은 '(dt, E2/E1)' 이 아니라 **ch0 의 국소 기준선이 정상(176)보다 훨씬 낮은가** 다 — 지금 DST(스키마 2)에는 그 값이 없어 스키마 3 요건에 넣는다(채널별 처음 · 마지막 20 표본 평균). (나) 큰 사건 뒤 수 µs 안에 온 진짜 사건도 ch0 기준선이 내려가 있어 전하가 틀리게 재진다(크기 미측정). (다) 06-14 19:41 이후 M4 전 기간의 ch0 전하는 일그러진 파형의 1 µs 적분이다. 그림 `/Data_ssd/LOG/harness/20261226_orchestrator_stage9-check/fig_echo_waveform.png`(4 칸 : 4232 계단 전 · 4234 계단 뒤 · 4305 큰 사건 · 4305 메아리 사건).

- **06-14 저녁에 설정은 바뀌지 않았다 (5.8)** : (가) run 4232 · 4233 · 4234 의 DAQ 설정 사본(`/scratch/CONFIG/00423{2,3,4}.config`) md5 가 같다(920982f6d33e…, 59 줄, diff 없음 ; 4234 대 4237 의 주석 제외 차이는 SADC THR 한 줄뿐, DB config 경로도 4224~4237 모두 같다) → 설정 변경이 아니다. (나) 런 시작 FADC pedestal 도 전 기간 같다(TCB 로그 `FADC PEDESTALS` 원시 ADC 3917 3940 3933 3908 ±2 : 4237 · 4246 · 4293 · 4314 · 4330 · 4349 · 4358 · 4367 ; PRD 파형은 4095 − 원시 값이라 기준선이 ch0 178 · ch1 155 로 보이고, ④ 의 'ADC 바닥(0)' 은 원시 값으로는 위쪽 끝 4095 다 — 기준선에서 178 counts 밖에 여유가 없다). (다) **FADC DRAM 정렬** : 06-14 저녁 run 4233(19:38:00, 6 초짜리) 8/8 → **4234(19:40:48) 0/8** → 4236(20:56:36, 2 초) 8/8 → **4237(20:57:41) 0/8**. 표본 : 4221 · 4224 · 4228 · 4230 · 4231 · 4232 8/8, 4223(06-10) 0/8, 4238~4246 8/8. **굿런 v1 72 런 전수**(`dram_scan.out`, TCB 로그 72/72) : 8/8 정렬 68 런, **0/8 로 시작한 런 4 개 = 4237(06-14 20:57 ~ 06-23, 9 일짜리 M4 첫 런) · 4280(08-14 23:31) · 4292(08-18 01:43) · 4294, 합 939,920 s = 10.9 일**. 감시자 DRAM 검사(§11.228)는 11-05 부터라 그때는 걸러지지 않았다. ch0 파형 일그러짐은 DRAM 정렬과 별개다(정렬된 4244 · 4305 에도 있다). DRAM 미정렬이 자료에 주는 영향은 아직 모른다 — 4234 의 ch1 평균 파형은 4232 와 같은 깨끗한 꼴이라 눈에 띄는 깨짐은 없으나 표본 단위 오류 · 에너지 · PSD · 계수율은 이웃 런과 견줘야 한다(10 단계 P6). 2b 의 기준 주 W25 와 3 · 4 단계의 '06-18~19 낮은 single 율' 은 모두 run 4237 안이다.

- **자리별 값과 PMT A 기준선 잡음 (5.9)** : 5.7 에서 뽑아 둔 값만 다시 집계(PRD 를 새로 읽지 않음, `ew_slots.out` · `ew_solo.out`). 큰 부모 뒤 dt 구간별 뒤따름 사건, ch0 국소 기준선 = 처음 20 표본 평균(정상 176~178).

| 런 | dt [µs] | n | ch0 국소 기준선 10/50/90 % | 기준선 < 150 몫 | ch0 면적 몫 중앙 | ch1 봉우리 중앙 [ADC] |
|---|---|---|---|---|---|---|
| 4232 (계단 전, 부모 > 150k) | (1.25,1.75] ~ (6,12] 전 구간 | 구간당 166~2,752 (µs 당 459~760 으로 평평) | 174~175 / 175~177 / 177~179 | 0.000 | 0.405~0.422 | 2,440~2,983 (보통 pulse) |
| 4234 (계단 뒤, 부모 > 233k) | (1.75,2.00] | 1,984 | 1 / 7 / 55 | 0.989 | 0.961 | 120 |
| 〃 | (2.00,2.25] | 557 | 15 / 104 / 133 | 0.937 | 0.964 | 112 |
| 〃 | (2.25,2.50] | 227 | 84 / 238 / 368 | 0.233 | 0.552 | 1,167 |
| 〃 | (2.75,3.00] | 314 | 1 / 112 / 132 | 0.968 | 0.729 | 766 |
| 〃 | (3.00,3.25] | 693 | 90 / 126 / 173 | 0.775 | 0.887 | 116 |
| 〃 | (3.75,4.00] | 198 | 104 / 140 / 158 | 0.778 | 0.582 | 1,047 |
| 〃 | (4.50,6.00] | 908 | 138 / 164 / 211 | 0.292 | 0.504 | 2,893 |
| 〃 | (6.00,12.00] | 2,552 | 165 / 177 / 190 | 0.016 | 0.486 | 2,982 |
| 4244 (부모 > 150k) | (1.75,2.00] · (2.75,3.00] · (3.50,3.75] · (4.50,6.00] | 100 · 14 · 4 · 8 | 1/1/1 · 1/1/1 · 15/46/65 · 1/19/106 | 1.000 · 1.000 · 1.000 · 0.875 | 0.945 · 0.924 · 1.082 · 1.133 | 202 · 193 · 149 · 199 |
| 4305 (부모 > 150k) | (1.75,2.00] · (2.75,3.00] · (3.75,4.00] · (4.50,6.00] · (6,12] | 76 · 27 · 5 · 18 · 4 | 1/1/20 · 1/1/94 · 13/33/62 · 50/76/137 · 51/64/71 | 1.000 · 1.000 · 1.000 · 0.889 · 1.000 | 0.904 · 0.972 · 1.017 · 1.025 · (2.7) | 230 · 205 · 237 · 202 · 126 |

  읽기 : ① 계단 전에는 큰 사건 뒤 1.25 µs 부터 ch0 기준선이 정상이고 뒤따름은 전부 보통 사건이다. ② 계단 뒤에는 **뒤따름 사건 대부분이 ch0 기준선이 내려간 채 기록된다.** 자리(1.75~2.0 · 2.75~3.0 · 3.0~3.25 또는 3.5~4.0 µs)마다 ch1 에 pulse 가 없는 사건(ch1 봉우리 ≈ 112~240 = 기준선 근처)이 몰린다 — 둘째 · 셋째 자리도 같은 종류(ch0 출렁임)임을 값으로 확인. ③ 포화급 부모(물리 런의 면적합 > 150k) 뒤에는 **4.5~12 µs 에 기록된 사건도 ch0 기준선이 50~140 으로 내려가 있다**(4305 : (4.5,6] 18 건 중 89 %, (6,12] 4 건 전부) — 큰 사건 뒤 ch0 기준선 회복에 6 µs 넘게 걸린다(표본이 작다). ④ 4234 의 (2.25,2.5] 는 기준선이 정상보다 높은 쪽(90 % 분위 368)으로도 벗어난다 — 출렁임이 양쪽으로 넘나든다.

  보통 사건의 ch0 기준선 폭(앞 사건과 12 µs 넘게 떨어진 사건, 7 개 중 1 개 표본) — 국소 기준선 1/10/50/90/99 % :

| 런 | ch0 | ch1 | ch0 < 165 몫 | ch0 > 190 몫 |
|---|---|---|---|---|
| 4224 (06-11) | 174 / 174 / 175 / 179 / 191 | 151 / 151 / 152 / 158 / 176 | 0.0000 | 0.0125 |
| 4232 (06-14 15:54) | 176 / 177 / 178 / 179 / 180 | 153 / 155 / 156 / 156 / 158 | 0.0000 | 0.0001 |
| 4234 (06-14 19:41) | 166 / 171 / 178 / 184 / 189 | 152 / 155 / 155 / 156 / 157 | 0.0051 | 0.0051 |
| 4244 (07-27 경) | 167 / 171 / 176 / 181 / 186 | 153 / 153 / 154 / 154 / 156 | 0.0039 | 0.0011 |
| 4305 (08-23) | 166 / 171 / 177 / 183 / 188 | 154 / 154 / 154 / 155 / 156 | 0.0047 | 0.0025 |

  **계단 뒤에는 ch0 기준선의 10~90 % 폭이 2 → 10~13 ADC 로 넓어졌다**(ch1 은 1~3 그대로). 앞 사건까지 시간(12 µs ~ 10 ms)과 무관하다(4234 : 12~20 µs 에서 < 165 몫 0.0074, 300 µs~1 ms 에서 0.0048) → 큰 사건 뒤 꼬리가 아니라 ch0 에 늘 얹혀 있는 저주파 잡음이다. 12 µs 뒤에는 '기준선 < 150' 이 사실상 없다(4234 12~20 µs 0.0002, 그 뒤 0). 읽기(추정) : 파형 일그러짐 · 큰 사건 뒤 출렁임 · 상시 기준선 잡음이 한꺼번에 생겼으므로 PMT A 신호 경로의 접지/차폐/종단 쪽 문제로 보는 것이 자연스럽다. FADC ch0 입력단 자체의 문제일 수도 있다 — 가르는 법 : FADC 입력에서 PMT A · B 케이블을 맞바꿔 일그러짐이 PMT 를 따라가는지(ch1 로 옮겨 가는지) 본다.

**⑤ 메아리를 뺀 선택과 상관 쌍 (5.6, 분석자 E2).** em1 = 앞 single 뒤 (1.5, 3.0] µs & E2/E1 < 0.6 인 single 을 목록에서 뺌 · em2 = (1.8, 3.0] & < 0.4(분석팀 헤더 값). 상관 쌍 /일 :

| 창 (prompt MeV) | X0 기준 | X0 em1 | X0 em2 | X1 기준 | X1 em1 |
|---|---|---|---|---|---|
| 1.2~12 | 31.635 (on 3,799) | 37.397 (on 4,438, ×1.182) | 37.011 (×1.170) | 26.869 (on 3,306) | 31.254 (×1.163) |
| 1.2~3 | 18.815 | 20.938 (×1.113) | 20.863 | 18.060 | 20.120 (×1.114) |
| 3~7 | 6.930 (on 732) | 8.270 (on 866, ×1.193) | 8.159 (×1.177) | 5.698 (on 608) | 6.686 (on 707, ×1.173) |
| 3~5.9 | 4.922 | 5.658 (×1.150) | 5.598 | 4.494 | 5.160 (×1.148) |
| 3~5 | 3.869 | 4.385 (×1.133) | 4.365 | 3.714 | 4.209 (×1.133) |
| 5~5.9 | 1.052 | 1.274 (×1.210) | 1.234 | 0.781 | 0.952 (×1.219) |
| 5.9~12 | 7.768 | 10.676 (×1.374) | 10.424 (×1.342) | 4.181 | 5.841 (×1.397) |

표준 기준 재현(on 3,799 · 우발 6.581 /일 · 상관 31.635 ± 0.639 /일 · ρ 0.998532 = 7 단계 값). 시기별 X0 em1 배수 : 1.2~12 MeV P1 ×1.196(32.719 → 39.143) · P2 ×1.143(28.973 → 33.109) ; 3~7 MeV P1 ×1.214(7.358 → 8.932) · P2 ×1.130(5.879 → 6.643) ; 5.9~12 MeV P1 ×1.382 · P2 ×1.347. ρ 는 기준 0.998532 → em1 0.999512(메아리를 빼면 실제/가상 고립 몫 차이가 1/3 로 준다 = 4 단계 '쌍둥이 사건' 의 대부분이 메아리였다). N_short(IRLS, 분석자 값) 1.2~12 MeV 15.74 → 20.69(em2 20.08) · 3~7 MeV 3.75 → 4.94(4.81) · 긴 성분 15.90 → 16.72 — 오케스트레이터가 따로 맞추지는 않았다. em1 쌍의 원래 목록 메아리 분류(1.2~12 X0, /일) : 없음 31.62 · prompt 쪽 1.52 · delayed 쪽 4.01 · 둘 다 0.25. 읽기 : 표준 선택은 메아리 때문에 관측 상관 쌍의 15.4 %(3~7 MeV 16.2 %, P1 17.6 % · P2 11.5 %)를 잃고 있었다. em1 은 셋째 자리(3.5~3.75 µs)와 E2/E1 ≥ 0.6(첫 자리의 약 3 %)을 안 빼므로 실제 손실은 이보다 1~2 %p 크다(추정). em1 과 em2 의 차이(1.2~12 에서 0.39 /일)가 분석팀 정의가 놓치는 몫이다(주 봉우리 앞부분과 r 0.4~0.6).

**g_echo 와 고친 기대 IBD (분석자 E3, 오케스트레이터가 정의 · 값 확인).** g_echo = (1 − L_d − p3_d)(1 − L_p − p3_p). L_d = 물리 런 em1 쌍 중 delayed 메아리가 있던 몫 ALL 11.39 % · P1 12.13 % · P2 9.25 % ; p3_d = G 부모 셋째 자리 × r<0.6 몫 0.785 : 1.23 % · 1.45 % · 0.61 % ; L_p = 0.25 MeV 칸별 확률(오케스트레이터 `echo_agg`) × 기대 IBD prompt 스펙트럼 : 3~7 MeV 6.76 %(P1 6.84 · P2 6.02), 1.2~12 MeV 4.04 % ; p3_p 3~7 MeV 0.33 %. (오케스트레이터 어림 : 3~7 MeV 손실 약 19~21 %, 기대 약 0.28 /일 = 분석자 18.8 % · 0.280 /일과 같다. 한계 : 셋째 자리 r<0.6 몫 0.785 는 7 런 값, 셋째 자리 확률은 '다음 single' 기준이라 조금 낮다.)

| 창 | X | g_echo | 기대 관측 IBD 전 → 후 [/일] | N_short [/일] | 배수 전 → 후 | 99.4 일 유의도 전 → 후 | 3σ 일수 전 → 후 |
|---|---|---|---|---|---|---|---|
| 1.2~12 | X0 | 0.837 | 0.592 → 0.495 | 15.74 ± 0.89 | 26.6 → 31.8 | 0.663 → 0.555 | 2,036 → 2,907 |
| 1.2~12 | X1 | 0.837 | 0.590 → 0.489 | 8.75 ± 0.82 | 14.8 → 17.9 | 0.723 → 0.600 | 1,714 → 2,487 |
| 3~7 | X0 | 0.812 | 0.345 → 0.280 | 3.75 ± 0.39 | 10.9 → 13.4 | 0.888 → 0.721 | 1,136 → 1,723 |
| 3~7 | X1 | 0.812 | 0.344 → 0.277 | 1.98 ± 0.35 | 5.8 → 7.1 | 0.991 → 0.798 | 911 → 1,405 |
| 3~5.9 | X0 | 0.818 | 0.321 → 0.262 | 1.42 ± 0.32 | 4.4 → 5.4 | 0.996 → 0.815 | 903 → 1,348 |
| 3~5.9 | X1 | 0.818 | 0.319 → 0.259 | 0.94 ± 0.30 | 2.9 → 3.6 | 1.050 → 0.852 | 811 → 1,231 |
| 3~5 | X0 | 0.845 | 0.270 → 0.228 | 0.75 ± 0.28 | 2.8 → 3.3 | 0.951 → 0.804 | 989 → 1,385 |
| 3~5 | X1 | 0.845 | 0.269 → 0.226 | 0.67 ± 0.28 | 2.5 → 3.0 | 0.968 → 0.811 | 955 → 1,359 |

기간별 3~7 MeV g_echo : P1 0.802 · P2 0.846. 합친 효율 0.430 → 1.2~12 MeV 0.360 · 3~7 MeV 0.349. 7 단계의 효율 a 를 잰 AmBe 4224 는 메아리가 없던 06-11 이라 겹쳐 세지 않는다. 첫 반영(분석자 보고 A4 표의 '반영 전' 값)과 7 단계 값은 같다. 못 한 것 : 메아리 '빼기' 를 기준선으로 바꾼 표준 표 전체(후보로만).

**⑥ X1 정식 값과 선원 런 직접 확인 (분석자 A · A5, 오케스트레이터 일치).** N_short ± 통계 [/일, ALL] X0 / X1 : 1.2~12 15.740 ± 0.893 / 8.746 ± 0.816 · 3~7 3.748 ± 0.389 / 1.980 ± 0.347 · 3~5.9 1.424 ± 0.322 / 0.940 ± 0.304 · 3~5 0.748 ± 0.284 / 0.668 ± 0.278 ; 긴 성분 3~5.9 MeV 3.50 → 3.56 ; X1 5.9~12 MeV 띠 5.9~7 1.017 · 7~8.3 1.389 · 8.3~12 1.714. 띠 합 점검 3,799 = 3,799 = 3,799(X1 3,306, P1 2,794/2,416, P2 1,005/890). 계통(X1) 맞춤 2~100 / 칸 5 µs / 10 µs / 두 구간 / τ 넓게 ± / 선원 꼴 : 3~7 MeV 2.199 / 2.019 / 2.083 / 2.149 / 0.769 / 2.144 · 3~5.9 1.065 / 0.977 / 0.988 / 1.022 / 0.627 / 0.961 · 3~5 0.744 / 0.705 / 0.708 / 0.718 / 0.498 / 0.525(선원 꼴 = AmBe 4224, 같은 쌍 선택, 고원 태그 상관 183,092 쌍). P1 − P2(X1) 3~7 MeV 1.86 ± 0.42 − 2.27 ± 0.61 = −0.41 ± 0.74(기대 차 0.064) · 3~5.9 0.74 − 1.46 = −0.72 ± 0.65(기대 0.059).
- **X1 신호 효율 0.9959 → 0.988** : 표준 쌍 3,799 가운데 delayed 뒤 첫 표식된 타겟 사건이 (1.25, 3] µs 인 것 100(대조 창 2) → 2.58 ± 0.27 % ; prompt < 5.888 MeV 쌍 26 / 3,029(대조 2) → 0.79 ± 0.17 %(P1 0.87 · P2 0.60) ; ≥ 5.888 MeV 74 / 770 → 9.6 %. 0.9959 × (1 − 0.0079) = **0.988**.
- **AmBe 4224(06-11) 직접 확인** : 고원 태그 4.4~5.2 MeV 뒤 400 µs 안 표식된 타겟 사건 0.0071 대 옮긴 자리 0.0084(초과 −0.0013) · X1 직접 생존 0.9928 ± 0.0002(고원 · 전 prompt) 대 옮긴 자리 0.9914 · dt 꼴 늦은/이른 0.2418 대 0.2415 · 메아리 손실 L_d 0.02 % · L_p 0.02 % · g_echo 0.9997. 오케스트레이터가 예상한 '약 0.9 % 초과' 는 이 런에서 나오지 않았다 — 그날에는 메아리 자체가 없었다. 효율을 잰 선원 런과 물리 런의 검출기 상태가 다르다는 뜻이다.
- **Cf 4232 · 4234** : 고원 띠 뒤 b 0.458 · 0.485(옮긴 자리 0.034 · 0.029), X1 생존 0.522 · 0.498. 늦은/이른 비 : 표식 쌍 0.0004 · 0.0036 대 X1 생존 쌍 0.076 · 0.077 = 분열 다중 중성자에서 8 단계와 같은 현상. g_echo(분석자 E3 정의) 4232 0.953(L_d 2.2 % · L_p 2.5 %) · 4234 0.852(L_d 9.3 % · L_p 2.1 %). ★ 4232 의 2 % 대는 메아리가 아니라 Cf 분열의 물리적 동시 사건이 '(1.5, 3.0] & r < 0.6' 정의에 걸린 것이다(4232 의 뒤따름 dt 분포는 1.25~3.5 µs 에서 평평 : G 부모 (1.25,1.75] 2.20 % · (1.75,2.25] 2.33 % · (2.5,3.0] 2.19 %, `echo_src.out`). 4232 에서 메아리 꼴 초과는 8.26~12 MeV 부모뿐((1.75,2.25] 3.74 % 대 이웃 2.06 · 2.39 %, E2/E1 중앙 0.24). 4234 는 G 부모 (1.75,2.25] 9.75 % 대 이웃 1.56 · 2.11 % 로 뚜렷하다.

**⑦ S 대 W 와 읽기 (B · C, 5.6).** S(P 먼저 → G) 대 W(G 먼저 → P), 상관 /일, 거울 우발 · 띠별 ρ, ALL, X0 :

| 띠 (P 의 MeV) | [1,5) S / W | [5,10) | [10,20) | [20,30) | [30,50) | [50,100) | [5,100) S / W |
|---|---|---|---|---|---|---|---|
| 1.2~2 | 0.68 / **57.79** | 0.86 / 0.57 | 1.24 / 0.59 | 1.38 / 0.58 | 2.03 / 0.97 | 3.68 / 1.79 | **9.19 ± 0.38 / 4.49 ± 0.31** |
| 2~3 | 0.62 / **24.58** | 0.57 / 0.97 | 1.31 / 1.42 | 1.08 / 1.26 | 1.82 / 2.27 | 3.55 / 4.16 | **8.32 ± 0.33 / 10.08 ± 0.36** |
| 3~5 | 0.32 / 0.22 | 0.26 / 0.42 | 0.52 / 0.42 | 0.44 / 0.29 | 0.88 / 0.31 | 1.45 / 0.41 | **3.55 ± 0.20 / 1.85 ± 0.16** |
| 5~5.888 | 0.06 / 0.13 | 0.09 / 0.22 | 0.32 / 0.36 | 0.11 / 0.12 | 0.19 / 0.09 | 0.28 / 0.20 | 0.99 ± 0.10 / 1.00 ± 0.10 |
| 1.2~5.888 | 1.69 / 82.72 | 1.79 / 2.19 | 3.39 / 2.79 | 3.01 / 2.24 | 4.91 / 3.64 | 8.95 / 6.56 | **22.05 ± 0.55 / 17.43 ± 0.51** |

X1 을 걸면 [5,100) : 1.2~2 MeV 8.82 / 4.14 · 2~3 MeV 8.02 / 9.03 · 3~5 MeV 3.41 / 1.25 · 5~5.888 MeV 0.76 / 0.54 · 합 21.01 ± 0.54 / 14.97 ± 0.49. 분석자 표(ALL, dt 5~100, `bb_b_order.tsv`) : 3~5 X0 S 3.55 ± 0.20 · W 1.85 ± 0.16 · S−W +1.69 ± 0.26 / **3~5.888 X0 4.54 ± 0.23 / 2.85 ± 0.19 / +1.69 ± 0.29, S N_long 3.34 ± 0.36 대 W 0.19 ± 0.24** / 3~5.888 X1 4.17 ± 0.22 / 1.80 ± 0.16 / +2.37 ± 0.27, N_long 3.41 ± 0.35 대 0.84 ± 0.24 / 1.2~5.888 X0 22.05 / 17.43 / +4.62 ± 0.75. 긴 성분(5~100 맞춤 N_long) 1.2~3 MeV S 13.72 대 W 11.17.
- W 의 dt [1,5) 82.7 /일은 G 첫 사건의 메아리가 '둘째' 로 잡힌 것이다(메아리 E2/E1 0.25~0.3 × G 에너지 = 1.5~2.5 MeV 라 1.2~3 MeV 띠에 든다). 그래서 W 는 dt ≥ 5 µs 로만 읽는다.
- 읽기(해석은 추정) : ① dt 5~100 µs 에서 순서가 뒤집힌 쌍이 17.4 /일로 표준 쌍 22.1 /일의 79 % → 1.2~5.9 MeV 상관 쌍의 대부분은 '포획 둘' 성분이다(둘 가운데 하나가 G 창, 하나가 그 아래로 새어 나온 것 또는 n-H 2.2 MeV). ② 3~5.888 MeV 의 긴 성분(S N_long 3.34 ± 0.36)은 W 에 거의 없다(0.19 ± 0.24) → **순서가 있는 쌍**(먼저 3~5.9 MeV 사건, 그 뒤 느린 Gd 포획 τ 약 210 µs)이다. 그 3~5 MeV 사건의 PSD 는 γ 쪽이다(S 낮은 사건 0.408~0.411, 되튐 아님). 3~5 MeV 의 S − W 는 늦은 구간 [50,100) 에 몰려 있다(S 1.45 대 W 0.41, 이른 [5,30) 은 1.22 대 1.13). ③ 2~3 MeV 의 W 가 더 많다(S−W −1.76 ± 0.49)는 것은 G 에너지 사건 먼저 → 2.2 MeV 포획 γ 가 나중인 n-H 포획 성분으로 본다(W 의 둘째가 1200~1300 NPE n-H 봉우리). 첫 G 사건의 에너지는 G 안에서 줄어드는 꼴(포획 봉우리 꼴 아님), PSD 0.416~0.419(γ 쪽). W(3~5.888 이른)의 첫 G 사건은 평평한 에너지에 PSD 0.428, 되튐 PSD > 0.43 몫 47~49 %. 그래서 처음 해석 'S − W = IBD + 되튐의 상한' 은 쓰지 않는다 — W 는 '같은 종류 포획 둘' 성분의 위 한계로만 읽는다. ④ 쌍 목록 요약(`bb_b_pairlist.tsv`, 우발 포함 원수) : S 의 둘째(G)는 포획 봉우리 꼴, PSD 0.413~0.417 ; S 의 낮은 사건 PSD 1.2~3 early 0.413~0.418 · late 0.405~0.410, 3~5 early 0.411 · late 0.408 ; 쌍 수 S 3,799 · W(dt ≥ 3) 2,969.
- C2 : 늦은 prompt 스펙트럼(`bb_c2_spectrum.tsv`, X0 [50,100) µs)은 1,700 NPE 0.25 → 2,900 NPE 0.06 /일/100 NPE 로 매끄럽게 줄고 4.44 MeV(2,685 NPE) 자리에 봉우리가 없다 → 긴 성분의 정체는 미해결. X1 에서 1,200~1,400 NPE 칸이 이웃보다 조금 높다(이른 0.71~0.75, 늦은 0.95, 1~2σ 수준, 추정). C3 : dt 1~400 µs 변형(multiplicity 가 더 엄격)의 긴 성분 τ2 = 1.2~12 MeV 180(170~190) µs · 1.2~5.888 155(150~160) · 3~7 210(190~240) · 3~5.888 180(165~200), 3~5.888 에서 N_short 1.90 · N_long 2.79.

**⑧ 8 단계 기록의 보충 (5.3).** delayed 뒤 400 µs 안 표식된 타겟 사건(b)이 있는 439 쌍 가운데 **100 쌍은 첫 b 가 (1.25, 3] µs**(0.5 µs 칸 [1.5,2.0) 58 · [2.0,2.5) 15 · [2.5,3.0) 24), pe 비(첫 b 측정 pe / delayed 보정 pe) 분위 10/50/90 % 0.190 / 0.285 / 1.235 → 대부분 delayed 의 메아리가 veto 표식을 받은 것이다. 띠별 : 5.9 MeV 이상 314 중 73 · 5.9 미만 125 중 27(1.2~3 MeV 87 중 20 · 3~5.9 MeV 38 중 7). 5.9 미만의 27 / 3,032 = 0.9 % 는 '메아리 확률 약 11.5 % × 표식 확률 약 7 %' 로 맞고, 5.9 이상의 73 / 767 = 9.5 % 는 그 10 배 — 표식된 메아리가 뒤 150 µs 를 가려 준 다중 중성자 사건이 골라져 들어온 것으로 본다(추정). dt 꼴(5.9 MeV 이상 767 쌍) : (가) 첫 T_Muons 가 메아리 시각 103 쌍 — 이른 99 · 늦은 1 · 늦은/이른 **0.010 ± 0.010** · 평균 dt 12.9 µs / (나) 그 밖에 150 µs 안 T_Muons 314 쌍 — 271 · 15 · 0.055 ± 0.015 · 16.8 µs / (다) 없음 350 쌍 — 231 · 54 · 0.234 ± 0.035 · 27.6 µs. 3~7 MeV 729 쌍 : (가) 33 쌍 이른 31 · 늦은 0 / (나) 135 쌍 0.261 ± 0.060 / (다) 561 쌍 0.765 ± 0.073. 뒤따르는 첫 b 의 측정 pe(5.9 MeV 이상) : 메아리 시각 73 쌍 = <900 10 · 900~1800 38 · 1800~3500 9 · 3500~6000 12 · ≥6000 4 / 그 밖(3~400 µs) 240 쌍 = 6 · 66 · 36 · 123 · 9 → 메아리를 빼면 n-H 부근 66 · n-Gd 부근 123(79 % 가 두 포획 구간). §11.258 ④ 의 '900~1800 NPE 105' 가운데 약 38 은 메아리였다. **8 단계 결론은 그대로다** : 빠른 dt 는 '표식이 뒤따르는 쌍' 에 있고 표식이 뒤 150 µs 를 가려 다중 중성자 사건이 multiplicity 를 통과한다. 달라지는 것은 (i) 그 표식의 약 1/4 은 다른 포획이 아니라 delayed 자신의 메아리다 (ii) X1 은 표식된 메아리가 따라온 진짜 쌍도 버리므로 신호 효율이 0.9959 → 0.988. X1 을 '메아리 시각의 b 는 봐주는' 식으로 바꾸면(쌍별 어림) 통과 쌍이 3,306 → 3,408 로 늘지만 늘어나는 쌍이 dt 가 가장 빠른 쌍들이라 봐주지 않는 쪽이 맞다.

**⑨ 분석자 보고와 다르게 읽은 것.** ① Cf 4232 의 g_echo 0.953(L 2 % 대)은 메아리가 아니라 분열 동시 사건이다(⑥). ② 분석자 '메아리 = 06-14 HV 변경과 함께(추정 : PMT 후펄스 계열)' → 파형을 직접 보고 'PMT A 채널 기준선이 바닥까지 내려갔다 올라오는 파형 일그러짐' 으로 정체를 확정했다(④). ③ G 분할 '108 대 90(오케스트레이터 89), 1 쌍 차이 원인 미확인' — 두 커널(out · outb) 72 런 합이 모두 p0_d1 108 · p1_d0 90 · p0_d0 87 · p1_d1 163(X1 63 · 48 · 53 · 93)이다. 오케스트레이터가 전에 적은 89 가 틀린 값(일부 런만 더한 수)이고 커널 사이 차이는 없다. 합 448 = 8 단계의 'G 창에 든 prompt 쌍 448(X1 257)'. ④ 거울 가상 '독립 재계산 안 함' → 오케스트레이터 `chk9b.py` 가 두 런에서 띠별 W 거울 수를 커널과 맞춰 닫는다.

**교훈.** ① 대조군(순서를 뒤집은 쌍)을 만들 때는 우발 추정이 대조군에서도 성립하는지 먼저 닫아 볼 것 — 가상 첫 사건 방식은 상관 이웃을 모르는 G single 에서 1.5 배로 틀렸다. 거울 방식은 S 와 1~2 % 안에서 맞았다(오케스트레이터 지시의 결함이었다). ② 고정 시간차로 따라오는 사건은 물리 상관으로 읽기 전에 원시 파형부터 볼 것 — 메아리는 둘째 신호가 아니라 PMT A 기준선 출렁임이었다. ③ 효율을 잰 선원 런과 물리 런의 검출기 상태가 같은지 확인할 것 — AmBe 4224(06-11)에는 메아리가 없어 7 단계 효율 a 가 메아리 손실을 안 담았다. ④ 검증자가 적은 수도 틀릴 수 있다 — G 분할 89 가 오기였다. ⑤ 선택 기준 하나(multiplicity · 고립)가 인공물 하나로 진짜 쌍을 16~19 % 지운다 — 8 단계 가림과 9 단계 메아리는 같은 종류의 문제다.

**남은 것.** 10 단계(분석자에게 12-26 04:0x 지시, 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage10-pmtA-distortion-psd.md`) : PMT A 파형 일그러짐의 영향과 PMT B 단독 PSD · 에너지 시험. 사용자 결정 대기(추가) : ① 메아리를 사건 목록에서 빼는 것을 선택 기준에 넣을지(정의 = 지금 DST 로는 (1.5, 3.0] µs & E2/E1 < 0.6 형, 스키마 3 이후 ch0 국소 기준선) ② DST 스키마 3 요건에 채널별 국소 기준선(처음 · 마지막 20 표본 평균) · 채널별 전하 · 채널별 PSD 추가 ③ 06-14 18:35~19:41 에 PMT A 쪽 신호 경로(커넥터 · 케이블 · 종단 · 베이스)에서 무엇을 했는지(기존 질문, 이제 신호 경로가 핵심). 미해결 : 3~5.9 MeV 긴 성분의 정체(순서 있는 쌍, 4.44 MeV 봉우리 없음) · 큰 사건 뒤 수 µs 안 진짜 사건의 전하 편향(미측정) · n-H 채널(지연 창 2~400 µs)에서 dt 2~3 µs 메아리가 쌍으로 잡히는지(미측정, 추정). 기존 대기(`--adc-cut 120` · X1 채택 · prompt 창 위 끝 · n-H 지연 창 · n-Gd DT_MIN · 우발 추정법 외)는 그대로.

★ 12-26 (§11.260) : 10 단계 결과 — 일그러짐은 M4 내내 일정, PMT B 단독 PSD 유효, ch0 국소 기준선 표식이 em1 보다 나음, DRAM 미정렬 4 런 영향 안 보임. (위 5.9 의 'ch0 기준선 10~90 % 폭 2 → 12~13 ADC' 는 10~13 ADC 가 맞다 : 4234 13 · 4244 10 · 4305 12.)

#### 11.258 ★★ 12-26 01:0x~02:3x : 메인 분석 8 단계(진단) — 빠른 dt 성분은 multiplicity 를 새어 나온 다중 중성자 사건(veto 표식 뒤 150 µs 가림), X1 컷으로 3~7 MeV 28 µs 꼴 배경 3.75 → 1.98 /일(신호 효율 0.9959) · 8 단계 1 차 커널의 결함(+24 쌍)은 6 단계가 정의대로 (사용자 요청 12-24, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261226_orchestrator_day3-facts.md` 4 절(오케스트레이터 검증, ★ 이쪽이 우선 ; 4.1~4.6 은 1 차 목록 3,823 쌍 값이라 **기록의 값은 4.8 의 기준 목록 3,799 쌍 재집계**) · `20261226_monitor-analyst_main-stage8-pair-neighbours.md`(분석자 보고 213 줄) · 오케스트레이터 재집계 `20261226_orchestrator_stage8-check/`(`nbverify2.py` · `nbreport2.py` · `nbcuts.py` · 출력 `*_base.out` · 쌍별 값 `base_{0,1,2}.npz`). 분석 자리 `/scratch/Analysis/main-v1/` : 코드 `code/stage8/` · 기준판 출력 `stage8/out2/` · 1 차 판 `stage8/out/` · 표 `tables/nb_{d1_excess,d2_variants,d2_eff,d2_fastshape,d3_psd,d4_delayedE,mucount}.tsv` · 그림 `plots/stage8/` 01~06. 입력 = 굿런 v1 72 런 · dst_m2 · veto U150 · 틀 ③ · n-Gd 동결 컷(6 · 7 단계와 같은 쌍). 수집 · 운영 디렉터리 · 설정 · 메일 무접촉(메일 없음, 분석 결과). 수치는 정본 그대로, 해석에는 '추정'. 분석자 값과 오케스트레이터 값이 다르면 오케스트레이터 쪽을 쓰고 분석자 값은 '분석자 값' 으로 병기.

**① 방법과 완결 · 메모리.** 쌍 목록(`pairs_<run>.tsv`)을 낸 뒤 쌍마다 prompt 앞 · delayed 뒤 0~1000 µs 둘레의 mode 2 표식을 종류별로 셌다 : **a** = 모든 T_Muons · **b** = 표식된 타겟 사건(T_Muons 중 타겟 측정 pe ≥ 645.14 NPE) · **v** = veto 만(pe < 645.14) · **c** = 포화(T_Sat) · d = 12 MeV 초과 single. 무작위 기준 = 같은 쌍을 +2 · +8 · +34 ms 옮긴 자리(옮긴 prompt · delayed 자리 둘 다 앞 150 µs 안에 표식이 없을 때만 인정, 기준 목록 10,061 자리). P1 = run ≤ 4333 (2,794 쌍) · P2 = run ≥ 4344 (1,005 쌍). 오케스트레이터는 커널과 무관하게 DST 에서 쌍 둘레를 직접 다시 셌다(분석자 목록의 '다음 T_Muons 까지 시간 · pe' 와 2,021 쌍 대조, 불일치 0). 배치 72 런 `#S8 <run> done` 72/72, 오류 문자열 0 파일, **anon 최대 2,195,795,968 B (2.20 GB, 고친 판 24 G 묶음)** · 1 차 판 2,227,437,568 B (2.23 GB). 가장 큰 런 4244 시험 anon 최대 655,732,736 B. 02:19 에 남은 묶음은 오케스트레이터 재집계(16 G) 하나뿐, 끝난 뒤 0.

**② ★ 8 단계 1 차 커널의 결함과 6 단계 대조.** 1 차 판 쌍 수가 6 단계보다 많았다 : U150 ③ n-Gd 3,823 대 3,799 (+24, 15 런) · U150 ① 5,910 대 5,885 (+25) · U150 ③ n-H 4,435,227 대 4,435,210 (+17), M150 ③ n-Gd 는 5,438 = 5,438. 분석자가 찾아 고친 원인 = `PairStage8.C` 116 행 `vetoed()` 의 `std::upper_bound` → `std::lower_bound` 한 줄(오케스트레이터가 `.v1` 대 현재 diff 로 확인). 1 차 판은 U150 타겟 표식(보정 single > 12 MeV)이 **자기 자신까지** veto 해 그 single 이 사건 목록에서 빠졌고, delayed 바로 뒤에 그런 사건이 있는 쌍이 multiplicity 를 통과했다. 6 단계 `in5()` 는 표식 시각 '뒤' 만 덮으므로 그 single 이 목록에 남아 multiplicity 를 막는다 → **6 단계가 정의대로**. 고친 판(out2)은 72 런 × 4 cfg 전수 대조에서 6 단계와 **불일치 0**(Rm_on · Vm_on · Np · A · Riso · Viso), 쌍 목록 줄 수 합 3,799(out/ 3,823). **7 단계 기준값은 그대로**(3,799 쌍 · 31.635 /일 · N_short 15.74 / 3.75). 1 차 판에만 있던 run 4237 의 5 쌍은 전부 delayed 뒤 5.7~17.6 µs 에 보정 8,180~8,555 NPE(12 MeV 초과) single 이 있는 쌍이다. 오케스트레이터의 첫 재집계도 1 차 목록을 입력으로 써서 3,823 쌍 값을 냈고, 쌍 수 불일치를 본 뒤 기준 목록으로 다시 돌려 **4.8 값을 기록에 쓴다**(차이 24 쌍이라 통계 안에서 같고 결론도 같다).

**③ delayed 뒤에 따라오는 사건 — 실제 대 옮긴 자리** (기준 3,799 쌍, 원수 · 우발 포함, 괄호 = 초과 ± 오차).

| prompt 띠 [MeV] | 쌍 | 뒤 20 µs 안 T_Muons | 뒤 150 µs 안 T_Muons (초과) | 뒤 400 µs 안 표식된 타겟 사건 (초과) | 뒤 150 µs 안 포화 |
|---|---|---|---|---|---|
| 1.2~3 | 2,494 | 3.6 % 대 1.2 % | 13.4 % 대 9.1 % (+4.3 ± 0.8) | 3.5 % 대 0.3 % (+3.2 ± 0.4) | 0.1 % |
| 3~5 | 425 | 3.3 % 대 1.2 % | 11.3 % 대 9.4 % (+1.9 ± 1.8) | 3.8 % 대 0.3 % (+3.5 ± 0.9) | 0.2 % |
| 5~5.9 | 113 | 13.3 % 대 1.4 % | 31.0 % 대 10.8 % (+20.2 ± 4.7) | 19.5 % 대 1.4 % (+18.1 ± 3.8) | 8.0 % |
| 5.9~7 | 191 | 28.3 % 대 1.6 % | 44.5 % 대 10.4 % (+34.1 ± 3.9) | 28.8 % 대 0.0 % | 11.5 % |
| 7~8.3 | 258 | 36.1 % 대 1.0 % | 53.5 % 대 8.8 % (+44.7 ± 3.3) | 39.2 % 대 0.3 % | 6.2 % |
| 8.3~12 | 318 | 40.3 % 대 1.3 % | 61.0 % 대 9.3 % (+51.7 ± 2.9) | 49.7 % 대 0.5 % | 2.2 % |
| **5.9 이상** | 767 | **35.9 % 대 1.3 %** | **54.4 % 대 9.4 % (+45.0 ± 1.9)** | **40.9 % 대 0.3 % (+40.6 ± 1.8)** | 5.9 % |
| 5.9 미만 | 3,032 | 3.9 % 대 1.2 % | 13.8 % 대 9.2 % (+4.5 ± 0.7) | 4.1 % 대 0.3 % (+3.8 ± 0.4) | 0.4 % |
| 3~7 | 729 | 11.4 % 대 1.3 % | 23.0 % 대 9.9 % (+13.1 ± 1.7) | 12.8 % 대 0.4 % (+12.4 ± 1.2) | 4.4 % |
| 전체 | 3,799 | 10.3 % 대 1.2 % | 22.0 % 대 9.3 % (+12.7 ± 0.7) | 11.6 % 대 0.3 % (+11.2 ± 0.5) | 1.5 % |

분석자 D1(우발을 뺀 상관 쌍 772.2 개 기준, 5.9~12 MeV)과 같은 양에서 맞는다 : b · 400 µs 0.407 ± 0.018 (오케스트레이터 0.409) · b · 20 µs 0.275 · a · 150 µs 0.541 · a · 400 µs 0.643 ± 0.017 (옮긴 자리 0.242) · c · 150 µs 0.060 · 띠별 b · 400 µs 1.2~2 0.039 · 2~3 0.037 · 3~5 0.038 · 5~5.9 0.201 · 5.9~8.3 0.346 · 8.3~12 0.494 (옮긴 자리 ≤ 0.011). P1 0.416 ± 0.020 · P2(T5) 0.402 ± 0.042 — 5.9 MeV 이상 b · 400 µs P1 41.8 % (251/600) · P2 37.7 % (63/167)로 문턱 구간 무관(타겟 사건이 표식을 받을 확률이 하드웨어 문턱과 무관한 것과 맞는다). veto 만 켜진 표식(v) : 5.9 MeV 이상 뒤 150 µs 안 20.7 % 대 9.4 % (+11.4 ± 1.6) · 5.9 미만 +2.0 ± 0.7. delayed 뒤 첫 T_Muons 까지 시간(5.9 이상 767 쌍) 0~10 µs 25.8 % · 10~20 µs 10.0 % · 20~50 µs 10.6 %(옮긴 자리 0.7 · 0.6 · 2.7 %). 뒤따르는 첫 '표식된 타겟 사건'(5.9 이상, 400 µs 안 314 개)의 측정 pe : 900 미만 16 · **900~1800(n-H 포획 부근) 105** · 1800~3500 45 · **3500~6000(n-Gd 포획 부근) 135** · 6000 이상 13 → 두 포획 구간이 76 %(옮긴 자리 6/2,030). prompt 뒤 1 ms 안 T_Muons 개수 평균 5.9 이상 1.31 대 0.70(표식된 타겟 0.485 대 0.007) · 5.9 미만 0.68 대 0.61(0.056 대 0.010).

**④ 빠른 dt 는 '표식이 뒤따르는 쌍' 에 있다** (delayed 뒤 150 µs 안 T_Muons 있음/없음 ; 5.9 MeV 이상은 우발 0.8 쌍이라 on = 상관).

| prompt 띠 | 뒤 표식 | 쌍 (/일) | 이른 [1,30) | 늦은 [50,100] | 늦은/이른 | 평균 dt [µs] |
|---|---|---|---|---|---|---|
| 5.9 이상 | 있음 | 417 (4.20) | 370 | 16 | **0.043 ± 0.011** | 15.8 |
| 5.9 이상 | 없음 | 350 (3.52) | 231 | 54 | **0.234 ± 0.035** | 27.6 |
| 5.9 이상 | 전부 | 767 (7.72) | 601 | 70 | 0.116 ± 0.015 | 21.2 |
| 5.9~7 | 있음 / 없음 | 85 / 106 | 75 / 71 | 4 / 19 | 0.053 / 0.268 ± 0.069 | 17.0 / 28.4 |
| 7~8.3 | 있음 / 없음 | 138 / 120 | 121 / 81 | 6 / 18 | 0.050 / 0.222 ± 0.058 | 15.2 / 26.7 |
| 8.3~12 | 있음 / 없음 | 194 / 124 | 174 / 79 | 6 / 17 | 0.034 / 0.215 ± 0.058 | 15.7 / 27.6 |
| 5~5.9 | 있음 / 없음 | 35 / 78 | 26 / 37 | 2 / 29 | 0.077 / 0.784 | 19.3 / 39.4 |
| 3~7 (우발 포함) | 있음 / 없음 / 전부 | 168 / 561 / 729 | 123 / 251 / 374 | 24 / 192 / 216 | 0.195 ± 0.044 / 0.765 ± 0.073 / 0.578 | 24.0 / 40.1 / 36.4 |
| 선원 AmBe 4224 고원 태그(단일 중성자, 같은 정의) | | | | | 0.2458 ± 0.0015 | |

5.9 MeV 이상에서 '뒤에 표식 없음' 쌍의 dt 꼴은 선원과 같고(0.234 ± 0.035 대 0.246), 빠른 것은 '표식이 뒤따르는' 54 %(0.043, 평균 15.8 µs)다. 7 단계 ⑥ 의 '7~12 MeV 띠 늦은/이른 0.103' 은 이 둘의 섞임이다. 5 MeV 아래 띠에는 이 빠른 성분이 거의 없다(뒤 표식 초과 2~4 %).

**⑤ 기전과 판정 (오케스트레이터).** DST(스키마 2)는 mode 2 표식 뒤 150 µs 의 타겟 사건을 `T_Singles` 에서 뺀다. multiplicity(고립) 검사는 `T_Singles` 만 보므로 **표식 하나가 그 뒤 150 µs 를 통째로 가린다.** 중성자가 여럿인 사건(prompt = 빠른 중성자 되튐 등, 포획 n 개)에서 첫 포획(delayed) 다음 사건이 표식을 받으면(타겟 사건이 표식 받을 확률 약 7.6 %, 또는 veto 만 켜진 사건이 먼저 옴) 나머지 포획이 전부 가려져 쌍이 multiplicity 를 통과한다. 이때 delayed 는 n 개 포획 중 **첫 번째** 라 dt 가 짧다. → **빠른 dt 성분의 정체 = 다중 중성자 사건이 multiplicity 를 새어 나온 것.** 7 단계 ⑦ 에서 내린 것은 'τ/(n−1)' 이라는 설명이고, 그 자리에 적어 둔 '표식 가림' 가설이 이번에 확인됐다. 기전 자체는 자료와 맞는 설명이지만 **가려진 사건을 직접 본 것은 아니다**(스키마 2 DST 에 그 사건이 없다, 추정). 분석자 판정도 같은 방향('가림 기전은 맞는 방향, 직접 증명 아님'). prompt 파형(PSD 꼬리 몫 평균, 낱개 표준편차 0.023) : delayed(n-Gd γ, 보정 3564~5000 NPE) 0.4160 ± 0.0004 대 prompt 1.2~3 0.4113 ± 0.0009 · 3~5 0.4090 ± 0.0017 · 5~5.9 0.4142 ± 0.0028 · 5.9~7 0.4281 ± 0.0019 · 7~8.3 0.4348 ± 0.0012 · 8.3~12 0.4545 ± 0.0010 → 5.9 MeV 이상 prompt 는 γ 보다 중성자(양성자 되튐) 쪽이고, 뒤 표식 있음 0.4436 ± 0.0011 · 없음 0.4385 ± 0.0013 으로 표식 없는 쌍도 같다(분석자 D3 와 같은 값).

**⑥ 넓힌 고립 변형 X0~X4 (분석자 D2, 오케스트레이터가 표 대조).** U150 ③ n-Gd 동결, ALL, IRLS 1 µs · 1~100.

| 변형 | 신호 효율 (옮긴 자리) | 상관 쌍 1.2~12 [/일] | N_short 1.2~12 | N_short 3~7 | 긴 성분 3~7 | 5.9~12 상관 쌍 | N_short 3~7 ÷ 효율 | 기대 대비 (3~7) | 99.4 일 유의도 | 3σ 일수 |
|---|---|---|---|---|---|---|---|---|---|---|
| X0 기준 | 1 | 31.51 | 15.74 ± 0.89 | 3.75 ± 0.39 | 3.18 | 7.77 | 3.748 | 10.9 | 0.89σ | 1,140 |
| **X1** delayed 뒤 400 µs 안 b∪c∪d 없음 | **0.9959 ± 0.0005** | 26.74 | 8.74 ± 0.81 | **1.98 ± 0.35** | 3.72 | **4.18** | 1.988 | **5.8** | 0.99σ | 915 |
| X2 delayed 뒤 150 µs 안 T_Muons 없음 | 0.9061 | 23.91 | 7.70 ± 0.77 | 1.80 ± 0.33 | 3.48 | 3.57 | 1.982 | 5.7 | 0.94σ | 1,021 |
| X3 delayed 뒤 400 µs 안 T_Muons 없음 | 0.7769 | 20.31 | 6.46 ± 0.71 | 1.41 ± 0.31 | 3.03 | 2.77 | 1.821 | 5.3 | 0.88σ | 1,158 |
| X4 = X1 + prompt 앞 200 µs | 0.9948 | 25.63 | 8.51 ± 0.80 | 1.98 ± 0.34 | 3.59 | 4.08 | 1.993 | 5.8 | 1.00σ | 899 |

X1 효율 구간별 T1 0.9955 · T4 0.997 · T5 0.9978 · T6 0.989 ; X3 는 T1 0.718 · T5 0.949. **효율로 나눈 3~7 MeV N_short 는 X1 · X2 · X4 가 같다(1.98~1.99)** → 표식된 타겟 사건 · 포화만 보면(X1) 충분하고, veto 만 켜진 표식까지 보는 것(X2 · X3)은 효율만 잃는다. 유의도(7 단계 정의와 같음)는 통계 오차가 0.389 → 0.347 로만 줄어 거의 그대로이고, 기대 대비 배수는 10.9 → 5.8, S/B 0.10 → 0.21. X1 뒤 dt 꼴(`nb_d2_fastshape.tsv`, 선원 T_src 6 칸 대비 χ²) : 5.9~12 MeV 146.4 → 5.7 · 8.3~12 63.7 → 2.5 · 5.9~8.3 92.9 → 11.1 · 한 지수 τ 22.4 → 32.2 µs(선원 26.5~32.2) · 늦은/이른 0.118 → 0.231(선원 0.246) ; **1.2~5.9 MeV 는 χ² 509.5 → 509.8 로 그대로**, 상관 쌍 23.87 → 22.69 /일, 긴 성분 18.1 → 17.8 /일. D4 delayed 에너지 : 모든 띠 · dt 구간에서 보정 NPE 평균 4,194~4,356(n-Gd 봉우리 약 4,435) → delayed 는 n-Gd 포획. 분석자 조정 요청 변형(선원 꼴 맞춤, 변형으로만) : U150 ③ 16.02 ± 0.93 (1.2~12) · 3.92 ± 0.40 (3~7).

**⑦ X1 뒤에 남는 것 (오케스트레이터).** 3~7 MeV : ① 28 µs 꼴 성분 1.98 ± 0.35 /일 — 5.9~7 MeV 구간이 약 절반(어림 1.16 ± 0.18), 3~5.9 MeV 는 어림 1.1 ± 0.3 /일(기대 관측 IBD 약 0.32 /일 포함) ; prompt 가 연속 꼴이고 PSD 가 되튐 쪽이라 **빠른 중성자(되튐 prompt + 포획 하나)** 로 본다(추정). ② **긴 성분 3.7 /일**(X1 로 줄지 않음 ; 1.2~5.9 MeV 전체로는 17.8 /일) — 원인 미해결, prompt 앞 1 ms 안 표식과 상관된 몫은 약 1/6(⑧). ③ 우발 약 0.43 /일. n-Gd 창(보정 3564~5000 NPE)에 든 prompt 쌍 448 개(X1 통과 257 개)의 에너지 꼴 : X1 통과 쌍 prompt 7 칸 몫 0.117 0.167 0.136 0.109 0.163 0.156 0.152 는 **평평한 꼴과 χ² 8.5(6 자유도)**, 같은 쌍 delayed(포획 봉우리 꼴 0.132 0.132 0.101 0.187 0.191 0.152 0.105)의 꼴과는 43.0 (X0 전체는 16.6 대 92.2) → 5.9~8.3 MeV prompt 는 Gd 포획 γ 봉우리가 아니라 **연속 꼴**이다(7 단계 '연속' 의 쌍 단위 재확인). 99.4 일 율 유의도는 0.89σ → 0.99σ 로 거의 그대로(긴 성분과 우발이 통계 오차를 정한다) — **IBD 를 가를 수 없다는 7 단계 판정은 그대로이되, 28 µs 꼴 배경은 절반으로 줄일 수 있고 남은 것의 이름(빠른 중성자 · 긴 성분)이 붙었다.** 고치는 길(정식 값은 9 단계 : X1 후보) : (a) X1 을 선택 컷에 넣는다(DST 재생성 불필요, 사용자 결정) (b) prompt 창 위 끝을 5.9(또는 5) MeV 로 낮춘다 — 3~7 MeV 창의 5.9~7 MeV 는 기대 IBD 의 7.0 % 뿐인데(기대 관측 IBD /일 3~7 MeV 0.345 · 3~5.9 0.321 · 3~5 0.270 · 5.9~7 0.024) X1 뒤 28 µs 꼴 배경의 약 절반이 거기 있다 (c) DST 스키마 3 에서 표식 뒤 150 µs 안의 타겟 사건을 표식을 달아 남겨 multiplicity 가 보게 한다(가림 자체를 없앰 ; IBD 창에서의 추가 이득은 X2 수준이라 작다) (d) 긴 성분 진단. **오케스트레이터 어림**(정식 값 아님, 우발 = 7 단계 띠별 값 × 무작위 생존 몫, 짧은 · 긴 성분은 이른/늦은 수에서 풂 ; 기준 S0 에서 짧은 17.2 로 정식 맞춤 15.74 보다 크게 나오는 거친 값) : S0 상관 31.69 · 짧은 3~7 4.18 → S1(≈ X1) 26.85 · 2.30 ± 0.38 · S2(≈ X2) 25.89 · 1.88 ± 0.39 · S3(≈ X3) 25.74 · 1.81 ± 0.42 · S4(prompt 앞 350 µs 안 T_Muons 없음) 28.80 · 4.19 ± 0.45 · S5(= S3 + S4) 23.14 · 1.79 ± 0.43 ; 3~5.9 MeV 짧은 성분은 S0 1.65 ± 0.35 → S1 1.14 ± 0.33 ; 긴 성분은 어느 조건에서도 그대로(3~5.9 MeV 약 3.3~3.5 /일, 1.2~3 MeV 약 13~14 /일) ; 5.9 이상 상관 7.71 → S5 2.90 (dt 꼴 선원과 같음).

**⑧ prompt 앞 표식과 5 단계 'veto 를 늘려도 율이 그대로' 의 장부 (오케스트레이터, 산술 · 추정).** prompt 앞 (150, 300] µs 안에 T_Muons 가 있는 쌍 603 / 3,799 = 15.9 %(옮긴 자리 9.2 %) → **초과 279.8 ± 27.9 쌍 = 2.82 ± 0.28 /일**(띠별 1.2~3 MeV 2.15 ± 0.23 · 3~5.9 0.30 ± 0.11 · 5.9 이상 0.36 ± 0.12). (150, 400] 로 넓혀도 2.66 ± 0.34 /일, **(400, 1000] 에는 초과가 없다(−0.89 ± 0.42 /일).** 표식 뒤 150~400 µs 에 따라오는 쌍이 약 2.7 /일 있고 긴 성분(15.9 /일)의 약 1/6 일 뿐이다. 5 단계 U150 → U300 에서 빠지는 쌍 = prompt 앞 150~300 µs 에 표식이 있는 쌍 603 개 이상 ; U300 on 3,328 = 3,799 − 471 이므로 **새로 들어온 쌍이 약 130 개(3.5 %)** 여야 맞는다 — 표식 뒤 가림이 150 → 300 µs 로 늘면서 multiplicity 를 새로 통과한 다중 중성자 사건(⑤ 의 기전). 율로는 빠지는 몫 −2.6 /일(31.64 → 29.0)과 들어오는 몫 +1.5 /일이 겹쳐 30.50 /일 : **'veto 를 늘려도 율이 그대로' 는 두 효과의 상쇄였다**(들어온 쌍 수는 쌍 목록으로 직접 세지 않았다).

**⑨ 함께 처리된 것 · 못 한 것.** 분석자가 7 단계 종합 보고서 끝에 '정정 (12-26, 8 단계 뒤)' 절을 덧붙였고(본문은 그대로, 145 · 296 행의 옛 문구 유지 확인), 5 · 6 단계 보고서 정정 절의 시각 '01:3x' 를 00:5x 로(각 245 · 121 행), 7 단계 그림 02 범례 겹침을 고쳐 다시 그렸다(01:15). 오케스트레이터가 그림 01 · 02 · 03 을 열어 봄(03 의 범례에는 X0 · X3 · X4 만 있고 X1 은 표에만, 01 의 y 축 제목이 왼쪽에서 잘림 — 모양만). 못 한 것(분석자 8 절) : 표식된 사건의 veto 채널 정보(스키마 3 필요) · X1 기준 IRLS · 선원 꼴 N_short · P1/P2 나눔 · 계통 정리 · 선원 런(AmBe 4224 mode 2 DST)으로 X1 효율을 직접 재기(가능) · 옮긴 자리 고립 조건은 veto · 앞 200 µs 만 맞췄고 multiplicity 뒤쪽 조건은 안 맞춤(MuCount8 은 1 차 목록에서 돌고 기준 3,799 쌍만 남겨 집계, 결과 같음, 행 15,196 · 뺀 실제 쌍 24).

**교훈.** ① 새 분석 커널은 앞 단계 커널과 쌍 수 · Np · A · Riso · Viso 를 전 런 대조할 것 — 부등호 하나(upper_bound / lower_bound)가 24 쌍을 만들었고 대조가 그것을 잡았다. ② 검증자도 결함 있는 목록을 그대로 쓸 수 있다 — 입력 목록의 총수를 기준값(3,799)과 먼저 맞출 것. ③ multiplicity 가 보는 목록에서 무엇이 빠져 있는지(표식된 사건 · 표식 뒤 150 µs 의 사건)를 먼저 확인할 것 — 고립 조건이 가려진 구간을 '비어 있음' 으로 읽는다. ④ 'veto 를 늘려도 그대로' 같은 결과는 빠지는 몫과 들어오는 몫의 상쇄일 수 있다.

**남은 것.** 9 단계(배경 예산 — X1 후보 정식 값 · 순서 뒤집기 대조 · 선원 런으로 기전 직접 확인 · 긴 성분)가 12-26 02:3x 에 같은 분석자에게 지시돼 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage9-background-budget.md`. 사용자 결정 대기(추가) : ① X1 을 선택 컷에 넣을지(효율 0.9959, DST 재생성 불필요, 3~7 MeV N_short 3.75 → 1.98 /일) ② prompt 창 위 끝을 5.9(또는 5) MeV 로 낮출지 ③ DST 스키마 3 요건에 '표식 뒤 150 µs 안 타겟 사건을 표식 달아 남기기' 추가. 기존 대기(`--adc-cut 120` · n-H 지연 창 · n-Gd DT_MIN · 사건 단위 veto 손실 · 우발 추정법 · 기준선 veto · DST 스키마 3 외)는 그대로.

★ 12-26 정정 (§11.259) : 위 ④ 의 '표식된 뒤따름 439 쌍' 중 100 쌍은 delayed 의 메아리(PMT A 파형 일그러짐 인공물)가 veto 표식을 받은 것이다(5.9 MeV 이상 73 · 미만 27), '900~1800 NPE 105' 군의 약 38 은 메아리, X1 신호 효율 0.9959 → 0.988, 기대 대비 배수 5.8 → 7.1. 결론(표식 가림, X1 로 제거)은 불변. 9 단계는 끝났다(§11.259).

#### 11.257 ★★ 12-26 00:2x~01:1x : 메인 분석 7 단계(결과 정리) — 최종값 N_short 15.74 ± 0.89 / 3.75 ± 0.39 /일(3~7 MeV) 대 기대 관측 IBD 0.593 / 0.345 /일(효율 0.430), 배수 26.6 · 10.9, 99.4 일 유의도 0.66σ · 0.89σ. ★ dt 두 지수 맞춤의 관측 수 분산 가중이 합을 낮게 치우치게 한다(오케스트레이터 쪽 결함, 기대 분산 되풀이 가중으로 교체) · ★ '빠른 dt = 다중 중성자' 해석은 multiplicity 아래서 성립하지 않아 내림, prompt 5.9 MeV 이상 쌍(25 %)은 단일 중성자 포획 꼴이 아니다 — 8 단계(진단) 진행 중 (사용자 요청 12-24, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261226_orchestrator_day3-facts.md` 3 절(3.1~3.10, 오케스트레이터 검증, ★ 이쪽이 우선) · `20261226_monitor-analyst_main-stage7-summary.md`(분석자 종합 보고 12 절, 356 줄 — 한 장 요약 · 10 절 결정 대기 14 행 · 11 절 다음 후보 · 12 절 산출물 지도) · 오케스트레이터 확인 `20261226_orchestrator_stage6-check/`(`fitbias_check.py` · `.out`) · `20261226_orchestrator_stage7-check/`(`srctemplate_check` · `bandsplit_check`). 표 `/scratch/Analysis/main-v1/tables/` · 그림 `plots/stage7/` · 코드 `code/stage7/`(`src_tagband.py` · `bkg_band_phys.py` · `agg_stage7.py` · `eff7.py` · `plot_stage7.py` · `dtfit.py` · `fitsim.py`) · 출력 `stage7/`. 입력 = 굿런 v1 72 런(dst_m2, 살아 있는 U150 99.407 일) · veto U150 · 틀 ③ · 우발 = 가상 prompt × ρ 런별 규격화. 수집 · 운영 디렉터리 · 설정 · 메일 무접촉(메일 없음, 분석 결과). 수치는 정본 그대로, 해석에는 '추정'.

**① 시간 순서(12-26).** 00:2x 7 단계 지시 → 00:39 분석자 1 차 보고(효율 a 다시 냄 · 띠 겹침 제거 · 종합 보고서) → 00:41~00:46 오케스트레이터 검증에서 dt 맞춤 가중의 치우침 발견 → 00:46 수정(A5) 지시 → 00:57 수정본 보고(오케스트레이터 값과 일치) → 01:0x 선원 꼴 · 띠 세분 추가 확인과 해석 정정 → 01:0x 8 단계(진단) 지시, 진행 중(상한 묶음 안).

**② 효율 a = 0.555 ± 0.026 (분석자 값을 내역 확인 뒤 받아들임).** 고원 태그 4.4~5.2 MeV(AmBe 4224, 고립 태그 459,643 개 · 19.152 Hz) 뒤 n-Gd ③ 뒤따름 초과 0.49619 ± 0.00105 /태그. 순도 보정 : 자연 배경 1.44 %(6,621 태그 — 물리 런 mode 0 같은 띠 율 4241(T1) 0.3115 Hz · 4350(T5) 0.4192 Hz × 선원 런 살아 있는 몫 0.9494 × 고립 몫 0.7954, 다른 시기 런이라 추정) · 부분 에너지 포획 γ 8.35 %(6.5~8.0 MeV 고립 태그 249,540 개 × 비 0.154 = 38,395 태그, ±50 % 로 둠, 추정) → 순도 0.9021, eps_src 0.99142(선원 런 뮤온 346.4 Hz 의 150 µs 데드, 항목 d 와 두 번 세지 않게 나눔). a = 0.49619 / 0.9021 / 0.99142 = 0.5548, 오차 통계 0.0012 · 자연 배경 0.0013 · 부분 포획 0.0257 · 띠 선택 ±0.004(4.4~4.8 0.5584 · 4.8~5.2 0.5520 · 4.0~5.6 0.5509 · 4.4~5.888 0.5505). 부분 포획 보정을 빼면 0.508 이 하한. Cf 4232 · 4234 는 태그당 뒤따름이 0.72~1.39 로 태그 에너지와 함께 올라 쓸 수 없다(분열당 중성자 여럿, 뮤온율 4.5~4.7 kHz).
합친 효율 = 0.555 × 0.970 × 0.938 × 0.853 × 0.998 = **0.430 ± 0.026**(P1 0.4285 · P2 0.4345). 선원 → IBD 옮기기 ×0.70~×1.05 는 추정(MC · 중심 밖 선원 런 없음) → 0.301~0.452.

**③ ★ dt 두 지수 맞춤의 가중 치우침 — 오케스트레이터가 5 단계 검증 스크립트(`dtfit_check.py`)에서 들여온 방식의 결함이고 분석자가 따랐다.** 칸 분산을 관측 수로 잡는 가중(`max(R,1) + ρ² w̄ V`)은 칸당 수가 적으면 아래로 흔들린 칸이 더 큰 무게를 받아 맞춘 합(짧은 + 긴)이 실제 상관 쌍 합보다 칸당 약 −1 개 낮고, 주로 긴 성분을 낮게 낸다. 자료 합 − tot(/일) : ALL −1.39 · T5 −4.69 · 06 월 −7.19 · 10 월 −6.80 (= '99 칸 ÷ 살아 있는 일수' 와 같은 크기). 모의(되풀이 가중 결과를 참값으로, 400 회) 긴 성분 평균 치우침 [/일] :

| 표본 | 관측 분산 가중 1 µs | 모형 기대 분산 되풀이 가중(IRLS) | 두 구간 풀기 |
|---|---|---|---|
| ALL 1.2~12 | −1.058 (분석자 모의 −1.060) | −0.044 | −0.050 |
| ALL 3~7 | −1.186 (−1.280) | +0.019 | +0.033 |
| P2 3~7 | −0.704 (짧은 −1.027) | +0.012 | +0.027 |
| 10 월 1.2~12 | −6.908 (−6.760) | −0.075 | −0.020 |
| T5 1.2~12 | −4.693 (−4.681) | +0.019 | −0.020 |

관측 분산 가중은 5 µs 칸으로 묶어도 −0.2~−2.2 가 남는다. IRLS 와 두 구간 풀기는 |0.08| 이하(분석자 모의 pull RMS 0.95~1.09). 처방 = IRLS 로 모든 표 · 그림 다시(분석자 A5, 옛 판은 `*.v2.tsv` · 6 단계 판 `*.v1.tsv`, 그림 옛 판 `plots/stage7/v2/`).

**④ 7 단계 최종값 (U150 ③ n-Gd, 1 µs 칸 · 1~100, IRLS).**

| | 1.2~12 MeV | 3~7 MeV |
|---|---|---|
| N_short [/일] | 15.740 ± 0.893 | 3.748 ± 0.389 |
| 긴 성분 [/일] | 15.903 ± 0.960 | 3.182 ± 0.393 |
| 꼴 계통 : 맞춤 범위(2~100) · 칸 너비(5 · 10 µs) · 두 구간 · τ 좁게 · τ 넓게 | ±0.93 (16.668) · ±0.08 (15.818 · 15.904) · ±0.19 (15.553) · ±1.06 · ±3.89 | ±0.30 (4.045) · ±0.06 (3.800 · 3.862) · ±0.17 (3.924) · ±0.23 · ±0.82 |
| 기대 관측 IBD [/일] (효율 0.430 ± 0.026) | 0.593 ± 0.036 (옮기기 범위 0.411~0.639) | 0.345 (0.240~0.372) |
| 배수 N_short / 기대 | 26.6 (25.3~37.9) | 10.9 (10.3~15.5) |
| S/B = 기대 / (N_short − 기대) | 0.039 | 0.10 |
| 99.4 일 율만 유의도(통계만, 배경을 완전히 안다고 할 때) | 0.66σ (0.46~0.70) | 0.89σ (0.62~0.93) |
| 3σ 까지 일수(같은 조건) | 2,030 (1,841~4,143) | 1,136 (1,030~2,318) |
| 99.4 일 안 3σ 에 필요한 배경(분산) 감소 | 20.4 배 (18.5~41.7) | 11.4 배 (10.4~23.3) |
| P1 − P2 : 기대 차 / 관측 차 / 유의도 | 0.110 / +0.08 ± 1.92 / 0.06σ | 0.064 / +0.18 ± 0.83 / 0.08σ |

손 검산 : 3.748 / 0.3453 = 10.86 · 0.3453 / 0.389 = 0.888 · 99.407 × (3 / 0.888)² = 1,135 일 · (3 / 0.888)² = 11.4. 운영 컷(2~100, prompt 10 MeV) N_short 14.861 ± 0.883 / 3.899 ± 0.391 · ① U150 19.231 ± 1.115 / 3.347 ± 0.466 · ③ M150 33.494 ± 1.082 / 9.377 ± 0.520. 3σ 에는 상관 쌍 안에서 11~20 배의 배경 감소가 더 필요하다.

**⑤ 선원의 실제 포획 시간 꼴로 본 확인(`srctemplate_check`).** AmBe 4224 고원 태그 뒤 n-Gd ③ 뒤따름 230,413 개(우발 2,344.8)의 dt 분포를 꼴 T_src 로 삼음 : 구간 몫 [1,5) [5,10) [10,20) [20,30) [30,50) [50,100) = 0.055 · 0.131 · 0.257 · 0.187 · 0.214 · 0.155, 첫 칸들(×1000) 5.84 · 11.91 · 16.83 · 20.69 · 22.89 · 25.53 · 26.83 · 27.53 · 28.50 · 27.94 — **약 9~10 µs 까지 오른 뒤 내려간다(열화 오름을 선원에서 직접 봄).** 물리 런 (실제 − ρ·가상) = A·T_src + B·exp(−t/213) 로 맞추면 N_short 1.2~12 MeV **16.024 ± 0.930**(1~100) / 16.143(2~100) / 15.583(5~100), 3~7 MeV **3.923 ± 0.402** / 3.911 / 3.720 — 순수 지수(15.7~17.5 · 3.7~4.2)보다 맞춤 범위에 덜 흔들린다. 기준값(지수, 1~100)과는 통계 오차의 1/3~1/2 안. 다만 1.2~12 MeV 전체에서 χ²/ndf 는 선원 꼴 쪽이 나쁘다(1.57 대 1.31) — 7 MeV 위 띠가 선원 꼴보다 빨라서다(⑥).

**⑥ prompt 띠 세분(`bandsplit_check`, U150 ③, 살아 있는 99.407 일, 한 지수 자유 τ 는 포아송 가능도).**

| prompt 띠 [MeV] | on | 상관 [/일] | τ [1,100) µs | τ [10,100) µs |
|---|---|---|---|---|
| 1.2~2.0 | 1384 | 9.871 ± 0.394 | 77.6 | 81.9 |
| 2.0~3.0 | 1092 | 8.944 ± 0.344 | 91.5 | 90.5 |
| 3.0~4.0 | 281 | 2.437 ± 0.173 | 85.1 | 93.5 |
| 4.0~5.0 | 146 | 1.432 ± 0.122 | ≥ 91 | ≥ 89 |
| 5.0~5.9 | 105 | 1.052 ± 0.103 | 43.2 −6.2/+8.5 | 34.9 −5.0/+6.8 |
| 5.9~6.5 | 102 | 1.026 ± 0.102 | 24.9 −2.6/+3.3 | 25.2 −3.4/+4.5 |
| 6.5~7.0 | 98 | 0.982 ± 0.100 | 23.4 −2.5/+3.1 | 23.8 −3.3/+4.2 |
| 7.0~7.5 | 86 | 0.861 ± 0.093 | 21.5 −2.3/+2.9 | 21.8 −3.0/+4.0 |
| 7.5~8.3 | 165 | 1.660 ± 0.129 | 19.4 −1.5/+1.7 | 17.4 −1.7/+1.9 |
| 8.3~9.5 | 180 | 1.811 ± 0.135 | 19.2 −1.4/+1.6 | 16.9 −1.5/+1.7 |
| 9.5~12.0 | 142 | 1.428 ± 0.120 | 21.5 −1.8/+2.2 | 17.5 −1.7/+1.9 |
| 7.0~12.0 | 573 | 5.760 ± 0.241 | 20.2 ± 0.9 | 17.8 −0.9/+1.0 |
| 선원 T_src(같은 정의) | | | 32.2 | 26.5 |

(칸 구간 몫 열은 정본 3.9 의 표.) **prompt 5.9 MeV 이상(상관 쌍 4.529 + 3.239 = 7.77 /일 = 전체의 25 %)은 전부 빠르다** — 한 지수 τ 17~25 µs, 선원 26.5~32 µs(같은 정의). 30 µs 뒤 몫이 0.21 ± 0.02(7~12 MeV)로 '단일 중성자 포획'(0.37)과 '두 포획 사이 간격'(0.32)보다 작다(5σ 이상). M150 ③(7~12 : 22.2 / 20.4) · U150 ①(8.3~12 : 20.2 / 17.6)도 같다. 그 띠의 prompt 스펙트럼은 봉우리가 아니라 연속이다(5.9~6.5 1.71 · 6.5~7.0 1.96 · 7.0~7.5 1.72 · 7.5~8.3 2.08 · 8.3~9.5 1.51 · 9.5~12 0.57 /일/MeV) — Gd 포획 봉우리(7.2~7.4 MeV, σ 약 0.3) 위인 8.3~9.5 MeV 에도 1.81 /일이 있어 prompt 가 'Gd 포획 한 개' 인 쌍으로는 설명되지 않는다. 5 MeV 아래 띠는 느리다(τ 77 µs 이상, 긴 성분 지배), 5.0~5.9 MeV 가 경계. 7~12 MeV 띠 늦은/이른 비 0.469 / 4.547 = 0.103, 같은 정의의 선원 AmBe 4224 고원 0.2458 ± 0.0015(유효 τ 29.37 µs, 모든 태그 띠 0.242~0.250) · Cf 0.199~0.237 → 선원보다 뚜렷이 빠르다(7σ 이상). 3~7 MeV 띠 비 0.537 ± 0.050, 1.2~3 MeV 0.936 ± 0.058.

**⑦ ★ 해석 정정 — '빠른 dt = 다중 중성자 τ/(n−1)' 은 multiplicity 조건 아래서 그대로는 성립하지 않는다(오케스트레이터).** 6 단계 기록(§11.256 ⑥ · ⑦)과 분석자 보고서 1 · 6.4 · 8 · 10 절 12 번의 그 추정을 내린다. 근거(논리) : multiplicity 는 창 안의 다른 clean single 을 전부 거른다. 중성자 n 개의 포획 시각이 독립이고 각 포획이 clean single 로 보일 확률이 시각과 무관하면 통과한 쌍은 'clean single 이 정확히 prompt · delayed 둘뿐' 인 사건이다. prompt 가 사건 시작 시각의 에너지이면 보이는 포획은 n 개 가운데 무작위 하나라 그 시각 분포는 단일 중성자 꼴(T_src)이고, prompt · delayed 가 둘 다 포획이면 무작위 두 개의 간격이라 n 과 무관하게 exp(τ) 다(오름 없음). 어느 쪽도 τ 보다 빨라지지 않는다. 빨라지려면 뒤의 포획이 multiplicity 에 안 보이고 그 가림이 시간 순서에 매달리거나 늦은 delayed 가 더 많이 사라져야 한다. **가설(추정, 미확인)** : 같은 사건의 2 차 입자가 mode 2 표식(veto 채널 S_ADC > 50, 또는 가짜 표식이 붙은 타겟 사건 — 보통 사건의 약 7.6 %)을 만들면 그 뒤 150 µs 가 죽는다 → ① 표식 뒤의 포획들이 clean single 목록에서 빠져 multiplicity 를 통과하고(첫 포획만 남음 → n 개 중 최솟값이라 빠름) ② 늦은 delayed 도 지워진다. P1 → P2(veto 문턱을 올려 표식율 830 → 140 Hz)에서 7~12 MeV 띠 율이 6.41 → 4.17 /일로 준 것은 같은 방향이나 근거로는 약하다. 다른 후보(추정) : delayed 가 포획이 아닌 것(검출기 · PMT 유래 연속 신호), prompt 가 12 MeV 위로 이어지는 연속 스펙트럼의 아래 꼬리(12 MeV 위와 포화는 U150 타겟 표식이 이미 지운다 — M150 → U150 에서 n-Gd 상관 쌍 47.9 → 31.6 /일). 분석팀 새 헤더(`/home/ojk/analysis3/Essential/AnalysisCondition.h`, 읽기만) : `ECHO_DT_MIN_US 1.8 · ECHO_DT_MAX_US 3.0 · ECHO_FRAC 0.4` · `FLASHER_E_MAX_MEV 6.0`('PMT B flasher: B-only saturation below this, no VETO panel hit') · `MUON_VETO_US 500` · `SADC_MU_ADC 1000` — echo 는 1.8~3 µs 라 5~30 µs 성분과 다르고 flasher 는 포화 사건이라 U150 타겟 표식에 걸린다.

★ 12-26 02:3x (§11.258) : 위 ⑦ 에서 '가설(추정, 미확인)' 으로 적은 '표식 뒤 150 µs 가림'이 8 단계 진단에서 확인됐다 -- 빠른 dt 성분 = 다중 중성자 사건이 multiplicity 를 새어 나온 것, delayed 뒤에 표식된 타겟 사건이 따라오는 쌍(5.9 MeV 이상의 41 %)에 있고 나머지는 선원 꼴. 원문은 그대로 둔다.
**판정 문장** : M4 자료로는 상관 쌍에서 원자로 IBD 를 가를 수 없다 · 28 µs 꼴 성분은 기대의 11~27 배 · 그 상당 부분(5.9 MeV 이상 prompt)은 단일 중성자 포획 꼴이 아니다 · 무엇인지는 8 단계에서 진단 중.

**⑧ 앞 단계 기록에서 고쳐 읽을 것.**
- 5 단계(§11.255) : 월별 · 구간별 '맞춤' 긴 성분(12.22 · 12.46 · 13.21 · 9.51 · 6.71, T1 16.20 · T5 7.87)은 치우침으로 낮게 나온 값 → 치우침 없는 값 월 19.46 · 15.06 · 18.59 · 13.65 · 13.07(± 1.8~2.8) · T1 16.97 ± 1.16 · T5 11.91 ± 1.82. 'T1 대 T5 긴 성분 차 −8.3 ± 2.0(4.1σ)' → −5.06 ± 2.16(**2.3σ**, 두 구간 −6.1 ± 2.4 2.6σ 그대로). 짧은 성분은 T1 15.758 · T5 15.753 으로 같고, 상관 쌍 합의 차 32.72 − 27.66 = 5.06 ± 1.45(3.5σ)는 중심값으로 전부 긴 성분에 있다. 월별 짧은 성분 18.55 · 16.14 · 14.42 · 14.12 · 17.40(± 1.7~2.7) — '28 µs 성분은 달마다 통계 안에서 평평' 은 그대로, 7~8 월 대 9~10 월 긴 성분 16.58 ± 1.39 대 13.48 ± 1.51(−3.1 ± 2.1, 1.5σ). N28 15.09 ± 0.87 · 긴 15.15 ± 0.93 → 15.74 · 15.90. Li/He 90 % 상한 2.26~2.80 → **2.64~3.18 /일**. (월 나눔은 6 단계 정의 — 런 시작 시각의 달, 5 단계 표의 09 · 10 월과 런 하나가 다르다.)
- 6 단계(§11.256) : 효율 a 0.387~0.496 → **0.555**, 합친 효율 0.30~0.38 → **0.430**, 기대 관측 0.41~0.53 → **0.593 /일**(3~7 MeV 0.24~0.31 → 0.345), N_short 15.1~16.7 / 3.3~4.1 → **15.74 / 3.75**(맞춤 범위 · 가중을 하나로 정함), 배수 28~40 · 11~17 → **26.6 · 10.9**, 'P1 − P2 3~7 MeV +1.38 ± 0.72(1.9σ)' 는 P2 짧은 기간의 치우침(모의 짧은 성분 −1.12)이 만든 것이었음 → +0.18 ± 0.83.
- 종합 보고서에 남은 옛 값 : 10 절 3 번 'N_short 15.09 대 14.91' → 15.74 대 14.86 · 6.3 절의 '(6.4)' 는 7~12 MeV 짧은 성분 6.46 · 5 · 6 단계 보고서 정정 절의 시각 '01:3x' 는 실제 00:5x(표 파일 00:52~00:56) · 그림 02 범례 글자가 겹침(모양만) · 한 지수 자유 τ(7~12 MeV) 분석자 21.8(+0.8 −0.6)은 되풀이 가중 χ², 오케스트레이터 포아송 가능도 20.2 ± 0.9(칸당 수가 적으면 χ² 쪽이 길게 나온다).

**⑨ 메모리 · 무접촉.** 7 단계 묶음 anon 최대 764,035,072 B(선원 띠 12 G 묶음, 00:33:25) · 173,056,000 B(집계 8 G) · 176,701,440 B(모의 8 G). 오케스트레이터 확인은 4~6 G 묶음. 굿런 DST · `/scratch/RunSummary` 변경 0, `calib-src*` 00:20 이후 새 파일 0. 01:03 수집 run 4500 sub 807 · FADC ar 22.97 Hz · 감시자 health OK 00:55, dmesg 메모리 초과 종료 줄 그대로(10 + 1 건), 00:00 이후 `/Data/LOG/daq-notify.log` 새 줄 없음, 남은 묶음 0.

**교훈.** ① 칸당 수가 적은 히스토는 관측 수 분산 가중으로 맞추지 말 것 — 맞춘 합이 칸당 약 −1 개 낮아지고 주로 긴 성분을 낮춘다. 기대 분산 되풀이 가중(IRLS)이나 포아송 가능도로 맞추고 모의 닫힘으로 확인하며, 맞춘 합 = 실제 합인지 볼 것 ② 검증자가 쓴 방법도 검증 대상이다 — 오케스트레이터의 확인 스크립트가 치우친 방식을 5 단계에서 7 단계까지 퍼뜨렸다 ③ 해석 문장(다중 중성자)은 선택 조건(multiplicity)을 넣어 논리로 한 번 더 따질 것 ④ 선원에서 잰 실제 꼴(열화 오름 포함)을 쓰면 맞춤 범위 계통이 준다 ⑤ 띠를 잘게 나눠 봐야 25 % 의 이상 몫이 보였다 — 통째 맞춤은 평균을 가린다.

**남은 것.** 8 단계(진단)를 12-26 01:0x 에 같은 분석자에게 지시, 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage8-pair-neighbours.md` : 상관 쌍 둘레(prompt 앞 · delayed 뒤 0~1000 µs)의 mode 2 표식 · 표식된 타겟 사건 · 포화 · 12 MeV 초과 사건 시간 분포를 실제 쌍 대 '같은 쌍을 2 · 8 · 34 ms 옮긴 자리' 로 비교(D1), 넓힌 고립 변형 X1~X4 의 율 · N_short · 신호 효율(D2), prompt · delayed PSD(D3), delayed 에너지(D4). 굿런 DST 재생성 없음 · 기준선 불변. 사용자 결정 대기 : `--adc-cut 120`(쌍 생존 0.853 → 0.952, 재생성 약 11 h 추정, 배경 증가 미측정) · 배경 감소 방향(3~7 MeV 에서 11.4 배(10.4~23.3), 8 단계 진단이 먼저) · 원자로 on/off 시험은 메인 검출기로는 불가로 정리 · 분석자 보고 10 절의 14 행 중 표에 없는 것(06-14 HV 변경 여부 · 이득 보정 채택 · 쌍 선택 컷 · 기준선 veto · 우발 추정법 · 운영 표 편향 통보 · DST 스키마 3 · ojk 헤더 git 포함 · 시트 줄 순서)은 기존 행 그대로. 선택 후속 : 선원 → IBD 옮기기(MC · 중심 밖 선원 런, 효율 범위 ×0.70~×1.05 를 ±5 % 로) · 원자로 출력 이력(KHNP 일별, 06-14~09-15) · 결과 공유(분석팀에 우발 편향 · 효율 a · 8 단계 결과).

★ 12-26 02:3x (§11.258) : 위 8 단계 진단은 끝났다(빠른 dt = 표식 가림으로 새어 나온 다중 중성자 사건, X1 컷 3~7 MeV 3.75 → 1.98 /일). 9 단계(배경 예산)가 진행 중, 새 결정 대기 셋은 §11.258 남은 것.

★ 12-26 정정 (§11.259) : 7 단계 효율 사슬에는 메아리 손실이 빠져 있었다(효율 a 를 잰 AmBe 4224 는 메아리가 없던 06-11) → 기대 관측 IBD 0.593 / 0.345 → 0.495 / 0.280 /일, 배수 26.6 · 10.9 → 31.8 · 13.4, 99.4 일 유의도 0.66σ · 0.89σ → 0.56σ · 0.72σ, 합친 효율 0.430 → 0.360 / 0.349(1.2~12 / 3~7 MeV).

#### 11.256 ★★ 12-25 22:15~12-26 00:2x : 메인 분석 6 단계(기대 신호 · 효율 · 계통 · 민감도) — 기대 관측 IBD 0.41~0.53 /일(3~7 MeV 0.24~0.31) 대 28 µs 꼴 성분 N_short 15.1~16.7 /일(3~7 MeV 3.3~4.1), 배수 28~40 · 11~17, 99.4 일 유의도 0.45~0.9σ — 지금 배경 · 효율로는 원자로 IBD 를 상관 쌍에서 가를 수 없다 (사용자 요청 12-24, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261226_orchestrator_day3-facts.md` 1 절(오케스트레이터 검증, ★ 이쪽이 우선) · `20261225_monitor-analyst_main-stage6-expected-signal.md`(분석자 보고, 111 줄) · 오케스트레이터 확인 `20261226_orchestrator_stage6-check/`(`nshort_check.py` · `.out` = dt 가름 독립 확인, `tagband_check.py` · `tagband_4224.out` = AmBe 태그 띠별 뒤따름). 표 `/scratch/Analysis/main-v1/tables/` 의 `exp_{ibd_daily,ibd_summary,ibd_observed,prompt_spectrum,prompt_window}` · `eff_ibd_{delayed_source,pairveto_source,satfrac,table}` · `sig_{corr_rates_p6,nshort_spectrum,vs_expected,sensitivity}` · `syst_table`(.tsv) · 그림 `plots/stage6/` 9 장 · 코드 `code/stage6/` · 커널 출력 `stage6/out/`(72 런) · `p6_sum.root` · 선원 mode 2 DST `calib-src/` · `calib-src2/` · `calib-src-c120/`(전부 작업 자리 안). 기준 = 굿런 v1 72 런 · dst_m2 · veto U150 · 틀 ③ · 동결 쌍 컷 · n-Gd dt 1~100 µs · 우발 = (iii) × ρ 런별 규격화. 수집 · 운영 디렉터리 · `/scratch/RunSummary` · crontab · 설정 · 메일 무접촉. 수치는 정본 그대로, 해석에는 '추정'. ★ 분석자 보고의 다섯 대목은 오케스트레이터 검증에서 고쳐 읽었다(아래 ⑧) — 본문은 고친 판이고 분석자 원래 값은 '분석자 값' 으로 병기한다.

**① 메모리 · 완결성.** PairStage6 72 런 배치(24 G 묶음 · 워커 3) 22:23:21 `start 4244` ~ 00:02:52 `done 72`, **anon 최대 3,012,227,072 B (3.01 GB, 22:37:21)**. 선원 mode 2 DST 배치(16 G 묶음) 여섯 작업(4224 · 4232 · 4234 × adc-cut 50 · 120) 전부 rc 0, 23:20:36 `done`, anon 최대 1,457,020,928 B (22:43:05). 완결 : `stage6/out/log_*.txt` 72 개 전부 `#S6 <run> done` · `p6_*.tsv` 72 개 전부 `#K` · 로그에 `error|segmentation|bad_alloc|killed|terminate` 0 파일. 배치 스크립트는 rc 를 변수에 먼저 받고 `#S6` 표식으로 판정한다(5 단계 함정 수정, `batch-p5/f5/s5.sh` 도 같이 고침). 00:08 dmesg 의 메모리 초과 종료 줄은 10 + 1 건 그대로, 남은 묶음 0, 가용 메모리 242 G, 수집 run 4500 sub 752 · FADC ar 23.00 Hz · 감시자 health OK 00:05, 22:00 이후 `/Data/LOG/daq-notify.log` 새 줄 없음.

**② 5 단계 대조.** 6 단계 커널로 다시 낸 U150 ③ 율 = 5 단계 값 : n-Gd 31.635 ± 0.639 · n-H 2-400 889.392 ± 24.704 · 2-100 416.284 ± 12.691 /일. 오케스트레이터가 런별 tsv 에서 다시 낸 n-Gd : on 3799 · P 655.2 · ρ 0.998532 · 31.635. P1(run ≤ 4333, T1 40 런, 70.648 일) 32.719 ± 0.772 · P2(run ≥ 4344, T4~T6 32 런, 28.759 일) 28.973 ± 1.134 /일.

**③ 기대 IBD (효율 전 반응 수).** `expected.py` 는 운영 `tools/reactor/expected_ibd.py` 의 상수 · `expected()` 만 import(망 접속 없음). 가정 : 1 호기 0 % · 2 호기 09-11 전 100 %, 뒤 0 % · 3~6 호기 100 %.

| | 살아 있는 일 (U150) | 반응 수 /일 (효율 전) | 합 |
|---|---|---|---|
| 전체 | 99.409 | 1.3785 | 137.03 |
| P1 (09-11 전) | 70.649 | 1.4577 | 102.99 |
| P2 (09-11 부터) | 28.760 | 1.1837 | 34.04 |
| 06 · 07 · 08 월 | 14.047 · 25.003 · 24.499 | 1.4577 | |
| 09 월 · 10 월 | 25.737 · 10.123 | 1.2593 · 1.1837 | |

- 호기별(100 % 일 때, /일) : 1 호기 0.2392 · 2 호기 0.2741 · 3 호기 0.3037 · 4 호기 0.3115 · 5 호기 0.2987 · 6 호기 0.2698. 오케스트레이터 손 계산(N_p 1.71×10²⁸ · σ_f 5.9×10⁻⁴³ cm² · 3.05×10¹⁹ fission/s/GWth) : 4 호기 0.3127 · 2 호기 0.2751 /일 → 표와 0.4 % 안. 살아 있는 일 가중 1.3784.
- 변형 : 2 호기 정지일 09-10 → 1.3785 · 09-12 → 1.3793 · 09-11 절반 → 1.3789. 출력 기록 대조(09-15~10-11, 27 일) 가정 1.1837 대 기록 1.1836(비 0.99997).
- 기대 prompt 창 몫(σ = 0.08√E) : 1.2~12 MeV 0.99206 · 3~7 0.57780 · 1.2~3 0.40773 · 7~12 0.00654. 눈금 ±2.3 % → 3~7 몫 0.5589~0.5961.
- 한계 : 06-14 ~ 09-15 의 3~6 호기 100 % 는 공개 게시 목록에 정지 · 감발 글이 없다는 것에 기댄 가정(일별 출력 이력 미확인), 2 호기 정지 직전 감발 여부 미확인.

**④ 효율 — ★ 항목 a 를 고쳐 읽는다.** 분석자 표(`eff_ibd_table.tsv`, ALL, n-Gd ③ U150, 동결 쌍 컷, dt 1~100) : a 0.3871 ± 0.1003 · b 0.970 ± 0.020 · c (a 에 포함) ±0.0095 · d 0.9383 ± 0.005 (P1 0.9350 · P2 0.9480) · e 0.8532 ± 0.0253 · f 0.9981 ± 0.0065 → 합 0.3001 ± 0.0786 (P1 0.2990 · P2 0.3032). 오케스트레이터 검산 0.3871 × 0.970 × 0.9383 × 0.8532 × 0.9981 = 0.3000.
- a 의 출처 : AmBe run 4224(mode 0 DST, 서브런 0~399, 23,999 s)에서 태그 prompt(측정 4.0~8.0 MeV = 2417~4843 NPE, 뮤온 뒤 150 µs 밖, 앞 200 µs 고립) 1,221,308 개(50.889 Hz) 뒤 (1,100] µs 의 n-Gd ③ 띠(3564~5000 NPE) 뒤따름 초과 0.36964 ± 0.00056 /태그. 분석자는 자연 배경 prompt 몫 4.5 %(추정)만 보정해 0.3871, 오차 대부분은 IBD 로 옮기는 범위 0.30~0.50(추정).
- ★ 태그 띠(4~8 MeV)가 n-Gd 포획 봉우리(6.5~8 MeV)를 포함한다 — 봉우리 쪽 태그는 '앞선 prompt 를 못 본 포획 γ' 라 뒤따름이 없어 태그당 몫이 낮게 나온다. 오케스트레이터가 같은 DST · 같은 정의로 태그를 에너지로 나눠 잰 것(`tagband_4224.out`, 합 0.36964 = 분석자 값 재현) :

| 태그 띠 [MeV] | 고립 태그 수 | 율 [Hz] | n-Gd ③ 뒤따름 초과 /태그 | 비고 |
|---|---|---|---|---|
| 4.0~4.4 | 102,122 | 4.255 | 0.42278 ± 0.00205 | |
| 4.4~4.8 | 203,275 | 8.470 | **0.49550 ± 0.00157** | 4.44 MeV γ 봉우리 |
| 4.8~5.2 | 256,368 | 10.682 | **0.49673 ± 0.00140** | |
| 5.2~5.6 | 195,865 | 8.161 | 0.47266 ± 0.00156 | |
| 5.6~5.888 | 96,577 | 4.024 | 0.43707 ± 0.00214 | |
| 5.888~6.5 | 117,560 | 4.898 | 0.32393 ± 0.00168 | 포획 γ 섞이기 시작 |
| 6.5~7.0 | 77,857 | 3.244 | 0.06722 ± 0.00098 | n-Gd 포획 봉우리 |
| 7.0~7.5 | 131,562 | 5.482 | 0.00735 ± 0.00033 | 봉우리 중심 |
| 7.5~8.0 | 40,121 | 1.672 | 0.02820 ± 0.00094 | |
| 4.0~8.0 합 | 1,221,307 | | 0.36964 | 분석자 값 |

  (참고 : 1.2~2.0 MeV 0.0600 · 2.0~3.0 0.1281 · 3.0~4.0 0.2842 ; 앞 고립을 1000 µs 로 늘려도 같다(4.4~4.8 0.49593 · 4.8~5.2 0.49701). run 4224 mode 0 : single 5,607,103 개 233.6 Hz · 뮤온 8,314,059 개 346.4 Hz.) 6.5~8.0 MeV 태그 249,540 개(고립 태그의 20.4 %)는 뒤따름이 0.7~6.7 % 뿐이다. **포획 봉우리를 뺀 4.4~5.2 MeV 태그로는 0.496**(하한에 가깝다 — 그 띠의 자연 배경 · 부분 에너지 포획 γ 를 안 뺐다, 자연 배경 4 % 면 0.52 쯤, 추정). 분석자 값 0.387 은 낮게 치우친 값이다.
- a = 0.496 이면 합친 효율 0.3001 × 0.496 / 0.3871 = **0.3845** (P1 0.3831 · P2 0.3884). IBD(부피 고름 · 저에너지 중성자)로 옮기는 보정은 재지 못했다 — 가장자리 γ 새어나감(낮추는 쪽)과 선원 중성자가 더 멀리 가는 것(선원 값이 낮은 쪽) 둘 다 있다(추정). 논문 역산 0.2912 는 다른 검출기(NEOS 율)에서 온 값이라 0.300 과 맞는 것은 확인이 못 된다(우연).
- e (mode 2 사건 veto 의 쌍 생존) : AmBe 4224 쌍 실측 0.8532 ± 0.0005 (prompt 3.84~8.0 MeV, 상관 쌍 6,137) · 0.8530 ± 0.0004 (1.2~12 MeV, 14,792), single 생존 곱 0.8447. Cf 4232 0.8026 · Cf 4234 0.8005(분열 사건은 veto 채널에 더 걸린다 — 추정). 물리 런 사건 단위 0.92398² = 0.8537 과 같다 → 5 단계의 '쌍에 두 번 걸린다' 추정 확인(독립 가설이 맞다 : prompt 가 뮤온으로 분류되면 delayed 가 그 dead 창에 들어간다). `--adc-cut 120` 이면 AmBe 0.9517 · Cf 0.9321 · 0.9088.
- f (포화) : AmBe 태그 뒤 T_Sat 초과 0.00069 /태그 대 Gd3 0.36964 → 0.19 %, Cf 4232 0.85 % · Cf 4234 0.66 %(계단 뒤가 더 크지 않다). 물리 런 U150 ③ delayed 포화 몫 −0.81 ± 0.56 %(0 과 일치), M150 4.1~4.9 %(뮤온 관련 사건 섞임, 효율로 안 씀). d : 5 단계 값 그대로. b 0.97 ± 0.02 는 추정(소멸 γ 새어나감).

**⑤ 기대 관측 IBD /일 — 두 판.**

| | 분석자 (a 0.387, 합 0.300) | a 0.496 (합 0.3845, 오케스트레이터) | 논문 역산 효율 0.2912 |
|---|---|---|---|
| 전체 1.2~12 MeV | 0.4136 ± 0.1084 | 0.530 | 0.4014 |
| 전체 3~7 MeV | 0.2409 | 0.309 | |
| P1 | 0.4359 | 0.558 | 0.4245 |
| P2 | 0.3589 | 0.460 | 0.3447 |
| P1 − P2 | 0.077 | 0.099 | |

**⑥ 관측 28 µs 꼴 성분 N_short — ★ 맞춤 범위에 따라 달라진다.** 분석자 방법(`agg_stage6.py fit_proj`) : prompt NPE(50 NPE 칸) × dt(1 µs 칸) 2 차원 히스토의 (실제 − ρ·가상)을 dt 로 투영 → **2 µs 로 묶음** → τ1 28 · τ2 213 두 지수 가중 선형 최소제곱 → 창 1~100 µs 적분. 묶음으로 첫 칸 [0,2) 이 빠져 실제 맞춤 범위는 2~100 µs(tot 31.232 = 31.635 − dt 1~2 µs 의 0.40 /일). 오케스트레이터가 같은 히스토 · 런별 tsv 로 다시 낸 것(`nshort_check.out`, U150 ③ n-Gd ALL, /일) :

| prompt 띠 | 상관 쌍 합 (1~100) | 맞춤 1~100 · 1 µs (5 단계 정의) | 맞춤 2~100 · 2 µs (분석자) | 두 구간 풀기 | 이른 1~30 | 늦은 50~100 |
|---|---|---|---|---|---|---|
| 1.2~12 MeV | 31.635 | 15.094 ± 0.871 (긴 15.150 ± 0.932, χ²/ndf 1.46) | **16.713 ± 0.928** (긴 14.651 ± 0.955, 1.49) | 15.553 ± 0.949 | 16.014 ± 0.436 | 9.735 ± 0.376 |
| 3~7 MeV | 6.930 | **3.277 ± 0.345** (긴 2.364 ± 0.340, 1.31) | **4.100 ± 0.394** (긴 2.358 ± 0.371, 1.25) | 3.924 ± 0.414 | 3.668 ± 0.196 | 1.971 ± 0.150 |
| 1.2~3 MeV | 18.945 | 4.700 ± 0.687 (긴 13.313 ± 0.811, 1.03) | 4.693 ± 0.721 | 4.020 ± 0.755 | 7.799 ± 0.325 | 7.296 ± 0.338 |
| 7~12 MeV | 5.760 | 4.347 ± 0.294 (긴 **−0.680 ± 0.218**, 2.27) | 6.073 ± 0.331 (긴 −1.228 ± 0.188, 2.34) | 7.610 ± 0.400 (긴 −1.487) | 4.547 ± 0.214 | 0.469 ± 0.069 |

- 분석자 표의 두 값(16.713 · 4.100)은 재현된다. **1~100 µs 로 맞추면 15.09 · 3.28**(1~2 µs 칸이 지수 꼴보다 비어 있어 — 5 단계의 열화 오름 꼴 — 넣으면 짧은 성분이 내려간다). N_short(1.2~12) = 15.1~16.7, **N_short(3~7 MeV) = 3.3~4.1 /일**(통계 ±0.35~0.39, τ 가정 넓게 ±0.69).
- 칸별 행은 띠 경계가 든 50 NPE 칸을 이웃 두 띠가 함께 센다 : 칸별 tot 합 33.162 대 전체 31.232(+6 %). 겹침 없이 나누면 tot 합 31.232, N_short 합 13.523(겹침판 14.368). 통째 띠(1.2~12 · 3~7)는 겹침 문제가 없다(3~7 띠 = 1800~4250 NPE = 2.997~7.02 MeV). 구성(겹침 없이, dt 1~100) : 1.2~3 MeV 18.9 (60 %) · 3~7 MeV 6.9 (22 %) · 7~12 MeV 5.8 (18 %).
- ★ **7~12 MeV 띠의 dt 는 단일 중성자 포획보다 빠르다** : 늦은/이른 비 0.469 / 4.547 = 0.103 ± 0.016. 순수 지수면 τ 28 µs 에서 0.224, τ 20 µs 에서 0.104 → 유효 τ ≈ 20 ± 1 µs (선원 실측 Cf 25.2 · AmBe 28.0 µs). 두 지수 맞춤의 긴 성분이 모든 변형에서 음수(−0.7~−1.5, 3~6σ), χ²/ndf 2.3 — 이 띠는 두 지수 꼴이 맞지 않는다. 측정 틀 ① U150 (6.244 대 0.813, 비 0.130) · ③ M150 (6.806 대 0.912, 0.134)도 같은 방향(유효 τ 약 22 µs). 해석(추정) : prompt 가 '앞선 Gd 포획' 인 다중 중성자 사건이면 세 개 이상일 때 첫 두 포획 사이 간격이 τ/(n−1) 로 짧아진다. 기대 IBD 의 7~12 MeV 몫은 0.65 %.
- 3~7 MeV 띠 : 늦은/이른 비 1.971 / 3.668 = 0.537 ± 0.050(순수 28 µs 면 0.224) → 느린 성분이 절반쯤 섞여 있다.
- 다른 변형(1.2~12 / 3~7, 맞춤 1~100 · 1 µs) : ① U150 18.891 ± 1.105 / 3.439 ± 0.439 · ③ M150 32.459 ± 1.067 / 8.987 ± 0.489 (분석자 2~100 방식 19.69 / 3.57 · 34.64 / 9.65). n-H ③ U150 2-400 69.1 ± 12.6 (꼴 넓게 ±128) / 9.4 · 2-100 75.3 ± 16.1 (±53) / 7.3 (분석자 값) — n-H 기대(추정, AmBe H 띠 초과 0.0816 /태그) 약 0.09 /일 → 관측의 약 800 배라 n-H 는 신호 채널로 못 쓴다.

**⑦ 기대 대비 배수 · P1 − P2 · 민감도 — 범위로 읽는다.**

| | 1.2~12 MeV | 3~7 MeV |
|---|---|---|
| N_short /일 | 15.1~16.7 | 3.3~4.1 |
| 기대 관측 /일 | 0.41~0.53 | 0.24~0.31 |
| 배수 | 28~40 | 11~17 |
| S/B | 0.025~0.036 | 0.06~0.10 |
| 99.4 일 유의도(통계만, 배경을 완전히 안다고 할 때) | 0.45~0.61σ | 0.61~0.89σ |
| 3σ 에 필요한 배경(분산) 감소 | 24~45 배 | 11~24 배 |

(분석자 값 : 배수 40 · 17, 유의도 0.45σ · 0.61σ, 3σ 까지 4,500 · 2,400 일, 필요한 감소 45 · 24 배. on/off(P1/P2 나눔) 유의도 0.04σ · 0.06σ, 3σ 까지 5.9×10⁵ · 2.9×10⁵ 일.)
- P1 − P2 (3~7 MeV N_short) : 분석자 방식 4.159 ± 0.472 − 3.687 ± 0.647 = +0.47 ± 0.80 · 맞춤 1~100 3.298 ± 0.412 − 1.921 ± 0.591 = +1.38 ± 0.72 (1.9σ) · 두 구간 3.888 ± 0.501 − 4.011 ± 0.727 = −0.12 ± 0.88. 방법에 따라 갈리고 전부 2σ 안, 기대 차 0.045~0.057 /일. 1.2~12 MeV : +0.14 ± 1.98 (분석자) · −1.15 ± 1.85 (1~100). ★ P1 = T1, P2 = T4~T6 이라 문턱 변경과 섞인다 — 원자로 on/off 시험이 못 된다.
- 꼴 계통(3~7 MeV : τ 가정 ±0.69, 맞춤 범위에 따른 차 0.82 /일)이 기대 신호(0.24~0.31)의 2~3 배다.
- 판정 : 지금 배경 · 효율로는 n-Gd 상관 쌍에서 원자로 IBD 를 가를 수 없다. 28 µs 꼴 성분은 기대의 11~40 배이고, 그 prompt 모양(2.2 MeV · 8 MeV 봉우리)과 7~12 MeV 띠의 빠른 dt 가 IBD 가 아닌 다중 중성자 사건을 가리킨다(추정).

**⑧ 분석자 보고와 다르게 읽은 것.** ① 효율 a 0.387 → 태그 띠에 n-Gd 포획 봉우리가 들어가 낮다. 깨끗한 띠 0.496(합친 효율 0.30 → 0.38, 기대 관측 0.41 → 0.53 /일) ② N_short 16.71 · 4.10 은 맞춤 범위 2~100 µs 값 — 1~100 이면 15.1 / 3.3. 보고서의 '칸 합 16.7 은 5 단계 15.1 보다 1.6 크다' 설명은 틀렸다(통째 띠를 맞춘 값이고 차는 맞춤 범위) ③ 칸별 값은 경계 칸 겹침으로 합이 6 % 크다(그림 02 도 해당), 1.2~3 MeV 는 19.96 이 아니라 18.6~18.9 ④ '합친 효율 0.300 이 논문 역산 0.291 과 맞는다' 는 확인이 아니다 ⑤ (새로 본 것) 7~12 MeV 띠의 유효 τ ≈ 20 µs. 그림 : 범례가 위 축선에 걸린다(모양만), 그림 06 은 a 0.387 판.
- 분석자 쪽에서 고친 것 : `eff_sens.py` 첫 판이 포화 효율에 물리 런 U150 음수 몫을 넣어 1.008(> 1)이 됐다 → AmBe 선원 값 0.998 로 바꿈(옛 판 `eff_sens.py.v1`) · `src_tag.py` 첫 판의 띠 하한 2320 NPE(3.84 MeV)를 4.0 MeV(2417 NPE)로 고침. 못 한 것 : 효율 a 의 IBD 중성자 보정(중심 밖 선원 런 · MC 없음) · 선원 mode 2 veto 는 중앙(350 mm) 하나뿐, 계단 뒤 AmBe 없음 · fast-n 표본(스키마 3 필요) · 4 단계 A1(커널 대 지표 표 n-H 1 쌍 차) 미해명 · P1/P2 에서 문턱 효과 떼어 내기.

**⑨ 5 단계 후속(E6) 확인.** 5 단계 보고서 끝(221 행~)에 '정정' 절이 덧붙었고 원문 그대로. `code/stage5/` 에 `corr_dtbins.py` · `corr_dtfit.py` · `corr_lihe.py` · `corr_prompt_bands.py` · `eff_window_monthly.py` 저장(22:30). 분석자 재현 : corr_dtbins 바이트 동일 · corr_dtfit(가상 분산 w̄ × 내용으로 고침) n-Gd N28 15.09 ± 0.87 · n-H 69.5 ± 18.0 · Li/He 90 % 상한 2.26~2.80 /일 · eff_window_monthly 값 동일. §11.255 ④ 의 '스크립트가 code/stage5/ 에 없다' 는 해소.

**교훈.** ① 선원 태그로 지연 효율을 잴 때 태그 띠가 포획 봉우리와 겹치면 태그당 몫이 낮게 나온다 — 태그를 에너지로 나눠 볼 것 ② dt 두 지수 맞춤의 짧은 성분은 맞춤 범위(첫 칸 1~2 µs 포함 여부) · 칸 묶음에 따라 3.3 ↔ 4.1 로 달라진다 — 히스토를 묶으면 첫 칸이 빠지는지 볼 것 ③ 띠별 투영은 경계 칸이 이웃 두 띠에 겹치지 않는지 합으로 확인(33.162 대 31.232) ④ 분석자 보고의 설명 문장(어느 값이 무엇의 합인가)도 정의대로 다시 낸 값으로 확인한 뒤 적는다.

**남은 것.** 7 단계(결과 정리)를 12-26 00:2x 에 같은 분석자에게 지시 : ⑧ 의 ①~③ 을 고친 표 · 그림 + 0~6 단계 종합 보고서, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage7-summary.md`. 사용자 결정 대기(6 단계에서 새로) : ① `--adc-cut 120` 채택 여부(쌍 생존 0.853 → 0.952, 굿런 72 런 mode 2 DST 재생성 약 11 h 추정 · 상한 묶음, veto 가 약해질 때의 배경 증가는 미측정) ② 배경을 줄일 방향 — 3~7 MeV 에서 11~24 배(분산 기준) 필요, 후보(추정) 다중 중성자 사건 꼬리표 · 더 긴 고립 창 · PSD(FoM 0.5 로 효과 작음), 5 단계에서 뮤온 뒤 veto 를 300~1000 µs 로 늘려도 n-Gd 율은 30.5 /일 그대로 ③ 원자로 on/off 시험 설계 — 같은 설정으로 2 호기 재가동 전후를 받는 것이 깨끗하다(추정, 메인 검출기는 10-13 에 수집을 마쳤다) ④ (기존) n-H 지연 창 · n-Gd DT_MIN · 우발 방법 채택 · 운영 표 · 분석팀 코드의 off 창 편향 · DST 스키마 3. 00:19 수집 run 4500 sub 763 정상(다음 교체 12-26 11:35 경).

★ 12-26 정정 (§11.257) : 위 ⑦ 의 '빠른 dt = 다중 중성자 τ/(n−1)' 추정은 multiplicity 아래서 성립하지 않아 내렸다. 효율 a 0.387~0.496 → 0.555, 합친 효율 → 0.430, 기대 관측 0.41~0.53 → 0.593 /일(3~7 MeV 0.345), N_short 15.1~16.7 / 3.3~4.1 → 15.74 / 3.75, 배수 → 26.6 · 10.9, 'P1 − P2 3~7 MeV +1.38 ± 0.72(1.9σ)' → +0.18 ± 0.83(P2 치우침이었음).

### 2026-12-25 — 재발 감시 정지와 복구 · 알람 fd 상속 수정 · 메인 분석 1 단계 마무리 · 분석 헤더 프로필 · 2 단계 교정(06-14 이득 계단) · 분석 배치의 메모리 폭주로 run 4498 중단 → 자동 복구 run 4500 · 2b 이득 보정 · 메인 분석 3 단계(뮤온·veto) : 우발 추정 편향 k 확정 · 메인 분석 4 단계(우발 추정법) : 가상 prompt + 고립 보정 · 메인 분석 5 단계(상관 쌍 · 배경 성분) : n-Gd 상관 쌍의 절반은 28 µs 포획 꼴 · 절반은 긴 성분, 런별 규격화 필수

#### 11.255 ★★ 12-25 18:0x~22:3x : 메인 분석 5 단계(상관 쌍 · 배경 성분 · 효율 조각) — n-Gd 상관 쌍의 절반은 28 µs 포획 꼴 · 절반은 긴 성분, 가상 prompt 우발은 런별 규격화 필수(전역 규격화는 n-H −73 /일), ρ 직접 측정으로 n-H 889.4 ± 24.7 /일 재확인 (사용자 요청 12-24, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261225_orchestrator_day2-facts.md` 22 절(오케스트레이터 검증) · `20261225_monitor-analyst_main-stage5-correlated-pairs.md`(분석자 보고, 219 줄) · 오케스트레이터 확인 스크립트 · 출력 `/Data_ssd/LOG/harness/20261225_orchestrator_stage5-check/`(`recalc.py` · `dtfit_check.py` · `dtscan.py`). 표 `/scratch/Analysis/main-v1/tables/` 의 `pairs_{rates,closure}` · `eff_{mult_eps,eventveto,satfollow,window_monthly,dtwin_source,sat_source}` · `bkg_{corr_components,corr_dtbins,corr_dtfit,multineutron,twins,fastn_tagged,lihe}`(.tsv) · 그림 `plots/stage5/` 26 장 · 코드 `code/stage5/` · 출력 `stage5/{out,side,fastn}`(각 72 런) · `p5_sum.root` · `s5_sum.root` · `f5_sum.root`. 입력 = 굿런 v1 72 런(dst_m2, 보정 살아 있는 시간 M150 99.418 일 · U150 99.407 일). 수집 · 운영 · 설정 · 메일 무접촉. 수치는 정본 그대로, 해석에는 '추정'. ★ 분석자 보고의 여섯 대목은 오케스트레이터 검증에서 낮추거나 고쳐 읽었다(아래 '보고서와 다르게 읽은 것' ; 분석자 원래 값은 '분석자 값').

**① 메모리 · 완결성.** 쌍 커널 배치(PairStage5.C, 24 G 묶음, 워커 3) 18:04:13 `start 4244` ~ 21:45:47 `done 72`, **anon 최대 3,017,261,056 B (3.02 GB, 18:33:43)**. Side · Fastn 배치(8 G 묶음, 워커 2)는 각 `done 72`. dmesg 에 새 메모리 초과 종료 줄 없음(전역 10 건 + 상한 시험 1 건 그대로), 21:58 가용 메모리 244 G, 남은 묶음 0. ★ 배치 스크립트의 `rc=$?` 는 같은 문자열 안의 `$(date +%T)` 뒤라 늘 0 이다(§11.244 ② 와 같은 함정) → 'rc 0 72/72' 는 증거가 아니다. 대신 확인한 것 : `stage5/out/p5_*.tsv` 72 개 전부 `#K` 표식 · 런별 로그 72 × 3 벌에 `error|segmentation|bad_alloc|killed|terminate` 0 건 · 각 로그 끝 `#S5 <run> done`.

**② 독립 재계산과 런별 규격화** (`recalc.py`, 런별 tsv 만 읽음). 우발 예측 P = Σ_run Np_r · V_r / A_r(런별 규격화) · mult on 창 ρ = ΣRiso / Σ(Np_r · Viso_r / A_r). (a) 분석자 방식 P × ρ_전체 · (b) 런별 ρ · (c) 전역 규격화 ΣNp · ΣV / ΣA × 전역 ρ. 단위 /일.

| 변형 | on | (iii) P | ρ | (a) | (b) | (c) 전역 | ρ 없이(런별) | 통계 오차 |
|---|---|---|---|---|---|---|---|---|
| U150 ③ n-Gd 1-100 | 3799 | 655.2 | 0.998532 | 31.64 | 31.64 | 31.65 | 31.63 | 0.64 |
| U150 ③ n-H 2-400 | 4,435,210 | 4,354,926.2 | 0.998134 | **889.39** | 889.36 | **816.76** | 807.62 | 24.70 |
| U150 ③ n-H 2-100 | 1,175,036 | 1,135,510.4 | 0.998365 | **416.28** | 416.28 | 409.00 | 397.61 | 12.69 |
| M150 ① n-Gd | 7843 | 1787.9 | 0.996879 | 60.96 | 60.96 | 60.90 | 60.91 | 0.93 |
| M150 ① n-H 2-400 | 6,230,365 | 6,121,773.0 | 0.996329 | 1318.33 | 1318.24 | 1179.18 | 1092.28 | 29.26 |
| U150 ① n-H 2-400 | 6,191,849 | 6,110,174.9 | 0.997562 | 971.49 | 971.37 | 832.54 | 821.61 | 29.20 |
| M150 ③ n-H 2-400 | 4,458,834 | 4,363,868.6 | 0.996823 | 1094.66 | 1094.66 | 1021.89 | 955.22 | 24.75 |
| U150 ③ n-Gd 운영 컷 | 3663 | 650.3 | 0.998537 | 30.32 | 30.32 | — | — | 0.63 |
| U150B1000 ③ n-Gd | 3603 | 636.5 | 0.998578 | 29.92 | 29.92 | — | — | 0.62 |

- (a) 와 (b) 가 같다(차 ≤ 0.12 /일) → ρ 를 전체로 주든 런별로 주든 결과가 같고, 표 `pairs_rates.tsv` 의 ALL 행과 전부 일치.
- ★ **(c) 전역 규격화는 구간을 섞은 ALL 에서만 크게 낮다**(n-H ③ U150 816.76 대 889.39 = −72.6 /일). T1 만 · T5 만 따로는 (a) 와 같다(875.44 대 876.03, 964.39 대 964.38). 문턱 구간마다 veto 율과 A/Np 가 달라서다. 분석자가 '처음 판' 에서 겪고 고친 것이 이것이다 → **가상 prompt 우발은 반드시 런별로 규격화한다.** 4 단계 집계(agg_stage4.py)도 런별이었으므로 4 단계 수치는 이 치우침과 무관하다.
- 4 단계 보정값(곁띠 닫힘 비 c)과의 대조 : n-H ③ U150 889.0 ± 23.6 대 889.4 ± 24.7, n-Gd 31.74 대 31.64. 오프셋이 8 개에서 3 개(2 · 8 · 34 ms)로 줄어 (iii) 의 통계 오차가 774.9 에서 1264.2 로 늘었다. ρ 0.998134 대 c 0.99826 의 차 1.3×10⁻⁴ 는 약 5.5 /일.
- n-H T5 − T1 : 2-400 +88.4 ± 59.0 (1.5σ), 2-100 +6.4 ± 29.9. 차이는 100~400 µs 쪽에 있다(T1 460.4 대 T5 542.4).
- 띠 경계를 동결 MeVToNpe 의 소수 여섯째 자리 값으로 바꾸자 M150 ① n-Gd on 이 7843 으로 지표 표와 같아졌다(4 단계 '1 쌍 차' 의 한 원인이 경계 반올림). n-H M150 ① on·mult 6,230,365 는 지표 표 6,230,364 와 1 차이가 남음(원인 미확인, 크기 1.6×10⁻⁷).

**③ 곁띠 닫힘** (`pairs_closure.tsv`, mult, ALL, 관측/예측). ρ 없이는 4 단계 닫힘 표와 통계 안에서 같다(f3 U150 sbA 0.99851 → 0.998655). ρ 를 넣으면 150 µs veto 변형은 전부 1 을 조금 넘는다 : sbA +3.3~6.0×10⁻⁴ · sbB +1.3~1.8×10⁻⁴ · 최대 +2.2σ(예 U150 ③ 2-400 sbA 1.000574 (+1.93σ) · sbB 1.000153 (+0.71σ), U150 ③ 2-100 sbA 1.000589 (+1.98σ), M150 ③ sbA 1.000568 (+1.91σ)). 같은 자료라 변형끼리는 독립이 아니므로 '약 2σ 의 과보정 기미' 한 건으로 읽는다. 분석자 계통 ±16 /일(n-H ③ U150 2-400 : sbA 25 · sbB 7 의 평균)은 이 크기를 덮는다. on 창이 sbA 보다 가까우므로 sbA 쪽(−25 /일)까지 가능하다고 본다(추정). U300 / U500 / U1000 ③ sbB : 0.999996 (−0.01σ) / 0.999702 (−1.10σ) / 0.999040 (−2.64σ). n-Gd 는 전부 ±1.6σ 안(0.991~1.039, U1000 sbA +1.51σ 가 최대).

**④ 변형별 상관 쌍 율** (`pairs_rates.tsv`, mult, ALL, /일).

| veto · 틀 | n-Gd 1-100 동결 | n-Gd 2-100 운영 | n-H 2-400 | n-H 2-100 |
|---|---|---|---|---|
| U150 ③ | 31.635 ± 0.639 | 30.316 ± 0.628 | 889.392 ± 24.710 | 416.284 ± 12.692 |
| U150 ② | 33.207 ± 0.656 | 31.780 ± 0.645 | 963.790 ± 26.551 | — |
| U150 ① | 42.023 ± 0.812 | 38.942 ± 0.791 | 971.494 ± 29.209 | 476.813 ± 15.000 |
| M150 ③ | 47.900 ± 0.759 | — | 1094.660 ± 24.753 | 613.403 ± 12.770 |
| M150 ② | 49.665 ± 0.774 | — | — | — |
| M150 ① | 60.962 ± 0.927 | — | 1318.332 ± 29.270 | 818.510 ± 15.114 |
| U150B1000 ③ | 29.916 ± 0.625 | — | 834.991 ± 24.727 | 391.970 ± 12.698 |
| U300 / U500 / U1000 ③ | 30.503 / 30.549 / 30.489 | — | 842.180 / 821.250 / 794.645 | — |

살아 있는 일수 : M150 99.418 · U150 99.407 · U150B1000 99.194 · U300 90.167 · U500 79.450 · U1000 58.999. (② n-H 는 명목 n-H 창이라 ③ 와 같은 창이라는 분석자 보고의 문구와 다르게 표에 963.79 로 따로 있다.)

**⑤ ★ n-Gd 상관 dt 의 두 성분 — 오케스트레이터 재맞춤과 판정.** 방법 : `p5_sum.root` 의 실제 · 가상 dt 히스토(1 µs 로 묶음)에서 (실제 − ρ·가상)을 τ1 = 28 µs · τ2 = 213 µs 고정 두 지수의 가중 선형 최소제곱으로 가르고(창 안 적분 /일), 맞춤과 무관한 교차 확인으로 이른 구간(1~30 µs) · 늦은 구간(50~100 µs) 수에서 두 성분을 푼다.

| U150 ③ n-Gd | 합 | N28 (맞춤) | 긴 성분 (맞춤) | χ²/ndf | N28 (두 구간) | 긴 성분 (두 구간) | 이른 1~30 | 늦은 50~100 |
|---|---|---|---|---|---|---|---|---|
| ALL | 31.64 | 15.09 ± 0.87 | 15.15 ± 0.93 | 1.46 | 15.55 ± 0.95 | 16.59 ± 1.05 | 16.01 ± 0.44 | 9.74 ± 0.38 |
| T1 | 32.72 | 14.79 ± 1.05 | 16.20 ± 1.12 | 1.32 | 15.30 ± 1.15 | 17.99 ± 1.28 | 16.32 ± 0.52 | 10.32 ± 0.46 |
| T5 | 27.66 | 15.11 ± 1.64 | 7.87 ± 1.70 | 1.27 | 16.10 ± 1.84 | 11.87 ± 1.99 | 14.76 ± 0.85 | 7.71 ± 0.71 |
| 06 월 | 38.01 | 18.59 ± 2.29 | 12.22 ± 2.34 | 1.08 | 18.73 ± 2.69 | 19.87 ± 2.97 | 19.25 ± 1.24 | 11.68 ± 1.06 |
| 07 월 | 31.17 | 15.27 ± 1.62 | 12.46 ± 1.72 | 1.08 | 15.45 ± 1.82 | 16.13 ± 2.02 | 15.78 ± 0.83 | 9.51 ± 0.72 |
| 08 월 | 33.02 | 15.08 ± 1.83 | 13.21 ± 1.91 | 1.18 | 14.18 ± 2.05 | 19.31 ± 2.29 | 16.04 ± 0.94 | 10.75 ± 0.82 |
| 09 월 | 27.99 | 14.54 ± 1.52 | 9.51 ± 1.61 | 1.11 | 15.03 ± 1.75 | 13.44 ± 1.94 | 14.59 ± 0.80 | 8.25 ± 0.70 |
| 10 월 | 30.14 | 15.21 ± 2.64 | 6.71 ± 2.67 | 1.00 | 15.62 ± 3.00 | 15.34 ± 3.29 | 15.63 ± 1.38 | 9.19 ± 1.18 |

- 분석자 표(`bkg_corr_dtfit.tsv`, ALL N28 15.0 ± 0.9 · 긴 성분 15.4 ± 1.0, 월별 N28 18.4 · 15.0 · 14.8 · 13.9 · 15.1, 긴 성분 13.0 · 13.2 · 14.2 · 10.7 · 7.8)와 맞춤 값이 통계 안에서 같다. 표의 N 은 창 안 적분이다(전 구간 적분이 아니다).
- 다른 변형 ALL (맞춤) : U150 ② N28 17.09 ± 0.90 · 긴 14.71 ± 0.95 / U150 ① 18.89 ± 1.10 · 22.14 ± 1.25 / M150 ③ 32.46 ± 1.07 · 13.84 ± 1.03 / M150 ① 38.93 ± 1.30 · 20.90 ± 1.36 / U150B1000 ③ 15.84 ± 0.85 · 12.44 ± 0.89. 타겟 표식 veto(U150)가 M150 의 28 µs 성분을 절반으로 줄이는 것(39 → 19, 32 → 15)은 확인.
- n-H U150 ③ 2-400 (이른 구간 2~60, 늦은 100~400) : N28 69.69 ± 12.64 · 긴 성분 817.04 ± 28.93 (χ²/ndf 1.16). 분석자 값 69.6 ± 21.6 · 818 ± 76 은 τ2 를 풀어 맞춘 것이라 오차가 크다(같은 중심값).
- ★ **N28 과 긴 성분은 맞춤에서 −0.76 으로 반상관이고, 두 지수 꼴은 자료를 완전히 설명하지 못한다**(ALL χ²/ndf 1.46, ndf 97). 잔차(자료 − 맞춤, /일) : 1~2 µs −0.33 ± 0.07 (−4.8σ) · 2~3 µs −0.15 ± 0.08 · 5~10 µs +0.55 ± 0.21 · 10~20 µs +0.62 ± 0.26 · 50~70 µs +0.68 ± 0.26. 1~3 µs 가 비고 5~20 µs 가 넘치는 모양 = 포획 전 열화 시간 때문에 생기는 오름 꼴로 본다(추정). 그림 09 에서도 1 → 6 µs 로 오른다.
- ★ **τ 가정에 따른 N28 의 계통** (U150 ③ ALL, /일) : τ1 25/28/31 × τ2 120/213/400/평평 에서 짧은 성분이 11.3~18.9 로 움직이고 χ²/ndf 는 1.44~1.58 로 가르지 못한다. τ1 을 선원 실측 범위 25~28 µs, τ2 를 213 ± 24 µs 로 좁히면 13.6~15.1 (± 0.4). → **'Gd 포획 꼴' 성분은 U150 ③ 에서 약 14~15 /일, 통계 ±0.9, 꼴 가정 ±1(좁게) ~ ±3(넓게).** 분석자 표는 통계 오차만 실었다.
- ★ **'9~10 월 하강은 긴 성분에서 온다' 는 단정하기 어렵다**(분석자 판정을 낮춤). 맞춤과 무관한 구간 수로 7~8 월 대 9~10 월 : 합 32.00 → 28.56 (−3.44 ± 1.34, 2.6σ) · 이른 구간 15.90 → 14.86 (−1.04 ± 0.93) · 늦은 구간 10.06 → 8.50 (−1.56 ± 0.81). '긴 성분만 줄었다'(예상 이른 −1.2 · 늦은 −1.56)와 '전체가 11 % 고르게 줄었다'(예상 이른 −1.71 · 늦은 −1.08) 둘 다 1σ 안에서 맞는다. 10 월 긴 성분은 맞춤 6.71 ± 2.67 대 두 구간 15.34 ± 3.29 로 방법에 따라 갈린다(9.5 일치 자료). 문턱 구간으로 보면 조금 더 뚜렷하다 : T1 대 T5 의 긴 성분 차가 맞춤 −8.3 ± 2.0 (4.1σ) · 두 구간 −6.1 ± 2.4 (2.6σ), N28 은 같다(14.79 대 15.11). → 적을 수 있는 말 : **28 µs 성분은 7~10 월 · T1/T5 에서 통계 안에서 평평하고(14.5~15.3), 보정 틀의 9~10 월(=T5) 감소는 늦은 dt 쪽에서 더 크다.** 원인(실제 율 변화인가 · 보정 틀의 눈금이 바깥에서 들어오는 사건에 맞지 않는가)은 미해결.
- 측정 틀(① U150)의 합은 49.8 · 39.5 · 42.2 · 39.5 · 43.9 로 9~10 월 하강이 없다. 보정 틀(③)만 31.2 · 33.0 → 28.0 · 30.1. 보정 n-Gd 창 수용률(포화 부모 뒤따름, 보정 분모)은 0.5133 · 0.5067 · 0.5103 · 0.4997 · 0.4992 (±0.005~0.008)로 −2.7 % 뿐이다.

**⑥ 효율 조각.**
- mult 생존 × eps(τ28) (`eff_mult_eps.tsv`, ALL) : n-Gd ③ U150 0.95423 × 0.98330 = 0.93830 · n-Gd ① U150 0.94836 × 0.98330 = 0.93253 · n-H ③ U150 2-400 0.88677 × 0.98089 = 0.86982 · 2-100 0.88696 × 0.98270 = 0.87162. 4 단계 손 계산(n-Gd 약 0.954 · n-H 약 0.886)과 같다.
- 사건 단위 veto (`eff_eventveto.tsv`, mode 0 single 가운데 dst_m2 에 남은 몫, 데드는 분모에서 뺌) : ALL 1.2~2 MeV 0.92398 · n-H 띠 0.92409 · 3~7 MeV 0.91192 · n-Gd 띠 0.47511 · 1.2~12 MeV 0.92272. T1 0.92069 · T5 0.92706. 월 0.91198 · 0.92407 · 0.92153 · 0.92680 · 0.92694. 06-15~22 : 0.91040 · 0.91633 · 0.91641 · **0.85597 (06-18) · 0.82700 (06-19)** · 0.91695 · 0.92354 · 0.92361. other 범주 0. 오케스트레이터 읽기(추정) : 저에너지 띠에서 손실이 에너지와 무관하게 7.6 % 로 같고 문턱 구간에도 거의 무관하다 → 타겟 사건과 상관없는 veto 채널의 S_ADC > 50 요동(§11.200 의 '보통 사건의 6 % 가짜 veto')이 대부분이다. 그렇다면 IBD 의 prompt · delayed **각각**에 걸리는 손실이고 쌍 효율은 0.923² ≈ 0.85 쯤이 된다(두 사건이 독립일 때). 선원 런을 mode 2 로 만들어 쌍 단위로 직접 재야 확정 → 6 단계.
- 선원 dt 창 수용률 (`eff_dtwin_source.tsv`) : Cf 4232 n-Gd 1-100 0.9825 · 2-100 0.9601 · n-H 2-400 0.9609 · 2-100 0.9015 (τ 25.20 / 27.87 µs) · AmBe 4224 0.9702 · 0.9642 · 0.9409 · 0.7852 (τ 28.02 / 36.69 µs). 0~1 µs 칸은 비어 있다. 손 계산 : 순수 τ 28 µs 지수면 n-H 2-100 은 2-400 의 0.970 (손실 3.0 %). 선원 실측은 Cf 0.938 · AmBe 0.835 로 더 잃는다 — 선원 중성자에는 100 µs 뒤 꼬리가 있다(타겟 밖으로 나간 중성자로 추정). 분석자의 'IBD 는 3.5 % 만 잃는다' 는 순수 지수 가정의 값이다.
- 포화 : 선원 n-Gd 봉우리 부근 포화 몫 AmBe 4224 0.0015 · Cf 4232 0.0050 (계단 전). M4 의 뮤온 유발 뒤따름 표본에서는 0.0873 (ALL), 월 0.0794 · 0.0844 · 0.0924 · 0.0914 · 0.0819 — 뮤온 관련 사건이 섞인 값. IBD 형 사건의 포화 손실은 이 사이 어딘가로 미정 → 6 단계에서 상관 쌍의 delayed 를 T_Sat 에서도 찾아 잰다.
- 뒤따름 표본의 n-Gd 봉우리 : 측정 5045 (6 월) → 5385 (10 월), 보정 4435 → 4425 (g_high 를 같은 표본에서 만들었으므로 독립 확인은 아니다).

**⑦ 배경 성분.**
- 상관 쌍 prompt 3~7 MeV 몫 (`bkg_corr_components.tsv`) : n-Gd ③ U150 686.9 / 3144.8 = 0.2184 (**6.9 /일**) · ① U150 878.8 / 4177.4 = 0.2104 (8.8 /일) · ① M150 1405.6 / 6060.7 = 0.2319 (14.1 /일). n-H ③ U150 0.2098. (같은 표의 dt 맞춤 열은 C 를 푼 처음 판이라 τ2 가 한계 60 에 붙거나 실패가 많다 — 쓰지 않는다. dt 값은 `bkg_corr_dtfit.tsv` 만.)
- 그림 05 (상관 쌍 prompt 스펙트럼, U150) : 문턱 쪽으로 오르는 저에너지 성분 + 보정 약 1250~1300 NPE(측정 1400~1450)의 봉우리 = 2.2 MeV 포획 γ + 4000~6000 NPE 의 넓은 혹 = Gd 포획. 즉 고립 조건을 통과한 n-Gd 상관 쌍의 상당 부분이 '앞 포획이 prompt, 뒤 포획이 delayed' 인 두 중성자 사건 꼴이다(§11.193 ④ 와 같은 모양, 해석은 추정). 3~7 MeV 는 두 봉우리 사이 골이다.
- 다중도 (`bkg_multineutron.tsv`, n-Gd ③ U150) : N0 3144.2 · N1 2101.6 · N2 3432.4 · N3 3367.0 · N4+ 10989.0, 걸러진 초과 19,890 (= 200 /일). N2 > N1 이라 한 평균값 포아송 외삽(643)은 거친 크기일 뿐이다.
- Li/He (`bkg_lihe.tsv`) : N_LiHe 141.1 ± 103.5 (③ U150) → 90 % 상한 273.6 = 2.75 /일. ① M150 2.61 · ① U150 2.48 · U150B1000 2.91. R 1.71~1.79 Hz, χ²/ndf 0.60~0.90. 태그 뮤온 뒤 1 ms 안 몫 0.0562 (③ U150).
- 쌍둥이 (`bkg_twins.tsv`, 측정 틀, prompt 당) : 0~1 µs 실제 5.1×10⁻⁹ (비어 있음, 가상 9.06×10⁻⁵) · 1~2 µs 실제 6.10×10⁻⁴ 대 가상 9.14×10⁻⁵ (초과 5.18×10⁻⁴) · 2~5 µs 초과 1.22×10⁻⁴ · 5~10 µs 0.32×10⁻⁴. n-Gd 상관 쌍 가운데 dt 1~2 µs 는 0.40 /일(전체의 1.3 %).
- fast-n 표식 (`bkg_fastn_tagged.tsv`) : prompt 당 n-Gd 뒤따름 초과 — mode 2 만 표식 1.712×10⁻⁴ 대 표식 안 됨 1.676×10⁻⁴.

**⑧ 원자로 가동 상태와 기대 크기 (6 단계 입력, 공개 자료).** 출처 : 한국수력원자력 '열린원전운영정보' 일반운영소식 목록 1136~1155 번(2026-04-10 ~ 12-22, 12-25 22:0x 열람). 그 구간의 한빛 게시물은 둘뿐 : 1140 번 '한빛 6호기 제16차 계획예방정비 후 발전재개' (2026-05-29) · 1147 번 '한빛 2호기 제28차 계획예방정비 착수' (2026-09-14 게시). 보도(검색 결과 요약) : 한빛 2호기는 설계수명 만료로 09-11 발전 정지 · 6호기는 05-29 발전 재개(06-01 전출력 도달 예정) · 4호기는 02-28 발전 재개 · 1호기는 2025-12-09 계획예방정비 착수. 따라서 굿런 기간(06-14 ~ 10-13) : 1호기 정지 · **2호기 09-11 까지 가동, 그 뒤 정지** · 3~6호기 가동(그 기간 한빛 3~6호기의 정지 · 출력 감소 게시 없음). 09-15 19:25 이후는 우리 시간별 기록(`/Data_ssd/LOG/reactor-power/reactor_power.tsv`)이 있다. 09-11 직전 2호기의 출력 감소 운전 여부는 미확인. 손 계산(§11.201 의 호기별 값에 P/L² 비를 적용, 효율 0.29 포함) : 3~6호기 0.345 /일, 2호기 약 0.079 /일, 1호기 약 0.069 /일 → **09-11 전 약 0.42 /일 · 뒤 0.345 /일**. 3~7 MeV 창 몫 0.576 을 곱하면 약 0.24 → 0.20 /일. 크기 비교 : n-Gd 상관 쌍의 28 µs 성분 약 15 /일(③ U150, prompt 1.2~12 MeV)은 기대 IBD 의 수십 배, prompt 3~7 MeV 상관 쌍 6.9 /일은 창 기대 약 0.2 /일의 약 30 배다.

**보고서와 다르게 읽은 것 · 빠진 것 (22.10).** ① '9~10 월 하강 = 긴 성분' 판정을 낮춤(⑤ : 구간 대조로는 2.6~4.1σ, 월 대조로는 가르지 못함) ② N28 오차에 꼴 가정 계통이 없다(⑤ : ±1~3 /일) ③ 사건 단위 veto 효율은 쌍에 두 번 걸릴 수 있다(⑥, 추정) ④ `bkg_corr_dtbins.tsv` · `bkg_corr_dtfit.tsv` · `bkg_lihe.tsv` · `eff_window_monthly.tsv`(21:56~21:59 생성)를 만든 스크립트가 `code/stage5/` 에 없다 → 6 단계에서 저장하고 다시 돌려 재현을 확인. n-H dt 맞춤의 가상 쪽 분산을 '내용' 으로 잡았다면 오차가 약 20 % 크게 나온다(런 가중 합의 분산은 약 w̄ × 내용, w̄ ≈ 0.37) ⑤ A1(4 단계 커널 대 지표 표 1 쌍 차 3 행) : n-Gd 쪽은 경계 반올림으로 설명되나 n-H 1 행은 남는다(크기 1.6×10⁻⁷, 우선순위 낮음) ⑥ 그림의 범례가 위 축선에 걸린다(모양만).

**교훈.** ① 가상 prompt 우발은 런별로 규격화한다 — 문턱 구간(뮤온율 · veto 율)이 다른 런을 섞은 전역 비는 n-H 상관 율을 약 73 /일 낮게 낸다(T1 만 · T5 만으로 따로 보면 같다). ② 배치 스크립트의 `echo "$(date) … rc=$?"` 는 늘 0 이다 — rc 를 변수에 먼저 받고 완결은 출력 표식 · 로그로 본다. ③ 두 지수 꼴의 두 성분은 반상관이고 꼴 가정에 따라 N28 이 11~19 로 움직인다 — 통계 오차만 적지 말고 τ 가정을 흔들어 계통을 함께 적는다. 구간 대조처럼 맞춤과 무관한 수로도 확인한다. ④ 분석자의 판정 문장(어느 성분이 줄었다)은 맞춤과 무관한 대조로 한 번 더 확인한 뒤 적는다. ⑤ 선원 런의 dt 창 수용률은 순수 지수 가정보다 낮다(100 µs 뒤 꼬리).

**남은 것.** 6 단계(기대 신호 · 효율 · 계통 · 민감도)가 22:15 에 같은 분석자에게 지시돼(→ 12-26 완료, §11.256) 상한 묶음 안에서 진행 중. 기본값 : 우발 = (iii) × ρ 런별 규격화 · veto U150 · 틀 ③ 기준에 ① 병기 · 쌍 컷 동결 기준에 운영 병기. 6 단계에서 잴 것 : 선원 런 mode 2 DST 로 사건 단위 veto 의 쌍 생존율 · 상관 쌍 delayed 의 포화 몫(T_Sat 에서 찾기) · 5 단계 임시 스크립트 저장과 재현 확인. 사용자 결정 대기(추가) : n-H 지연 창 2-100 µs 채택 여부 · n-Gd DT_MIN 1 대 2(쌍둥이 1~2 µs 는 0.40 /일 뿐이라 근거가 못 된다) · 사건 단위 veto 손실을 효율로 넣을지와 06-18~19 제외 여부 · (기존) 우발 방법 채택, 운영 표 · 분석팀 코드의 off 창 편향, DST 스키마 3. 22:11 수집 run 4500 sub 635 · FADC ar 23.07 Hz, 감시자 health OK 22:05, chainwatch 카운터 0, /Data_ssd 3441 GB · /data 30956 GB · /scratch 94 T 여유, 18:00 이후 `/Data/LOG/daq-notify.log` 새 줄 없음.

★ 12-26 정정 (§11.257) : 이 절의 dt 두 지수 맞춤 값은 관측 수 분산 가중이라 합이 낮게 치우쳤다 -- 긴 성분 월별 12.22 · 12.46 · 13.21 · 9.51 · 6.71 → 19.46 · 15.06 · 18.59 · 13.65 · 13.07, T1 16.20 · T5 7.87 → 16.97 · 11.91, 'T1 대 T5 긴 성분 차 4.1σ' → 2.3σ(두 구간 2.6σ), N28 15.09 · 긴 15.15 → 15.74 · 15.90, Li/He 90 % 상한 2.26~2.80 → 2.64~3.18 /일. '28 µs 성분은 달마다 평평' 은 그대로.

#### 11.254 ★★ 12-25 14:2x~18:1x : 메인 분석 4 단계(single 안정성 · 우발 추정법 · 효율 조각) — 우발은 가상 prompt 방식 + 실제 prompt 고립 보정, n-H 상관 율 889 /일(옛 off 방식의 1/2.3) · n-Gd 보정 틀 9~10 월 하강은 미해결 (사용자 요청 12-24, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261225_orchestrator_day2-facts.md` 19 절(오케스트레이터 검증) · `20261225_monitor-analyst_main-stage4-singles-accidentals.md`(분석자 보고, 211 줄) · 오케스트레이터 산출물 `20261225_orchestrator_stage4-closure-corrected.tsv`(보정 표 80 행) · `20261225_orchestrator_stage4-palmiso/`(직접 확인 매크로 `PalmIso.C` · 출력 `palm.out`). 표 `/scratch/Analysis/main-v1/tables/single_{rates_daily,rates_groups,rates_runs,trend_T1,edge_daily,src_tau}.tsv` · `acci_{methods,closure,offset_scan,corr_rates,corr_monthly,iso,eps}.tsv` · 그림 `plots/stage4/` 01~19(+`_log`) · 코드 `code/stage4/`(AccStage4.C · batch-a4.sh · agg_stage4.py · plot_stage4.py · src_tau.py) · 출력 `stage4/out/`(72 런 tsv · root) · `stage4/a4_sum.root`. 입력 = 굿런 v1 72 런 × mode 2(dst_m2), 살아 있는 시간 M150 99.418 일 · U150 99.407 일. 틀 f1 = 측정 NPE + 명목 창(변형 ①), f3 = 2b 이득 보정 NPE + 다시 잡은 창(변형 ③). veto M150 = mode 2 의 150 µs, U150 = M150 ∪ 타겟 표식 150 µs. 쌍 컷은 동결 판. 수집 · 운영 · 메일 무접촉. 수치는 정본 그대로, 추정은 '추정'. ★ 분석자 보고의 세 대목은 오케스트레이터 검증에서 고쳐졌다 : (가) 곁띠 부족 해석(dt 비례 아님)과 n-H 계통 ±22 /일 (나) n-H 상관 율(보정 전 값 812.8 /일 등) (다) '고립 생존율이 지수식보다 4.4 % 높다'. 아래는 고친 판이고 분석자 원래 값은 '분석자 값' 으로 병기한다.

**① 메모리 (상한 묶음 안).** 사전 측정 run 4244 · 워커 1 · 12 G 묶음 : anon 최대 681,250,816 B (14:55:25). 본 배치 24 G 묶음 · 워커 2 : 15:08:40 `start 4237` ~ 17:24:31 `done 72`, `rc=0` 71 줄(4244 는 측정 결과 사용 → 출력 72 런), **anon 최대 1,582,661,632 B (1.58 GB, 15:21:09)**. dmesg 의 메모리 초과 종료 줄은 11 건 그대로(오전 사고 10 건 + 상한 시험 1 건), 그 뒤 새 줄 없음. 17:33 에 남은 묶음 0, 가용 메모리 244 G. 수집 : 17:33 run 4500 sub 357, FADC ar 23.33 Hz.

**② 커널 전수 대조 (오케스트레이터가 72 런으로 넓힘).** 분석자는 run 4241 한 런의 16 값만 대조했다. 커널(v0_f0 = M150 · 측정 틀)의 런별 (on, off, on·mult, off·mult) 을 작업 자리 `metrics_summary.tsv`(동결 컷) 와 72 런 × 2 채널 = 144 행 전부 대조 : **141 행 완전 일치, 3 행이 1 쌍씩 다르다** (4245 n-Gd on 2386 대 2385 · on·mult 409 대 408 / 4329 n-Gd off 18 대 17 · off·mult 16 대 15 / 4356 n-H on·mult 66,594 대 66,593). 합 : n-Gd (50,563 · 2,941 · 7,844 · 1,829) 대 지표 표 (50,562 · 2,940 · 7,843 · 1,828), n-H (7,231,035 · 6,915,762 · 6,230,365 · 5,926,496) 대 (… · 6,230,364 · …). 원인은 확인하지 않았다(추정 : 띠 경계 상수를 소수 둘째 자리로 적은 것 · off 고리의 첫 사건 제외 규칙). 크기 1.3×10⁻⁴ 이하라 결론에 영향 없음.

**③ single 율** (분석자 수치, 표와 대조함. 살아 있는 single 수 / 살아 있는 시간, U150).

| 구간 | 런 | 측정 틀 >1.2 MeV [Hz] | 보정 틀 >1.2 MeV | 보정 3~7 MeV | 보정 n-H 창 | 보정 n-Gd 창 |
|---|---|---|---|---|---|---|
| T1 | 40 | 90.48 | 80.72 | 4.774 | 19.548 | 0.0161 |
| T4 | 3 | 91.56 | 80.21 | 4.563 | 19.630 | 0.0150 |
| T5 | 25 | 92.67 | 80.24 | 4.524 | 19.601 | 0.0144 |
| T6 | 4 | 94.06 | 80.45 | 4.490 | 19.662 | 0.0139 |

- 월별 보정 틀 >1.2 MeV (06~10 월) : 82.45 · 81.10 · 79.44 · 80.05 · 80.37 Hz.
- T1 안 날짜별 직선 맞춤(`single_trend_T1.tsv`, U150, 82 일) : 측정 틀 −0.325 ± 0.098 %/10일, 보정 틀 −0.593 ± 0.068 %/10일. 1 단계의 "T1 안 76 → 82 Hz 상승" 은 이 정의로는 없다(옛 값은 데드타임을 안 뺀 single/live_s 이고 가드 이전 판 4237 을 읽은 수 -- 분석자 추정).
- 그림 01 : 보정 틀 6 월 83.5 Hz → 7 월 중순 79.5 Hz(−4.5 %) → 이후 80.5 Hz 평탄. 측정 틀은 93 → 88 Hz(7 월 중순) → 8 월 말부터 다시 올라 94 Hz. 06-18 · 06-19 이틀은 보정 틀 76~78 Hz 로 낮다.
- 띠별 : 보정 틀 n-H 창 율은 구간 사이 19.55~19.66 Hz 로 평평. 보정 틀 n-Gd 창(5.888~8.259 MeV) single 율은 T1 0.0161 → T6 0.0139 Hz, T1 안 기울기 −2.15 ± 0.16 %/10일(처음 7 일 대 마지막 7 일 −16.4 %). 측정 틀 명목 n-Gd 창은 T1 0.0307 → T6 0.0354 Hz 로 반대 방향이다.
- ⁴⁰K 는 문턱 켜짐 구간에 묻혀 안 보인다. 2.2~2.6 MeV 혹 끝 위치는 보정 틀에서 ±0.5 % 안(측정 틀은 8 월 말부터 +1.6 → +2.7 %). g(t) 를 같은 스펙트럼에서 만들었으므로 독립 닫힘이 아니라 부분 확인이다(분석자).
- 오케스트레이터 메모(추정) : 06-18 · 06-19 의 낮은 율은 run 4237 의 pedestal 문제 구간(서브런 1440~7200 = 06-15 20 시 ~ 06-19 20 시, §11.200)과 겹친다 -- 가드 문턱(10 %) 바로 아래 채널이 사건의 몇 % 를 가짜 veto 하면 single 자체가 빠진다(사건 단위 손실). 5 단계에서 그 이틀의 mode 2 뮤온율 · 가드 기록으로 확인.

**④ 우발 네 방식** (`acci_methods.tsv`, 오케스트레이터가 행을 대조). (i) off 창 [1000, 1000+dt_max] 날것 · (ii) (i) × k_run · (iii) 가상 prompt(실제 prompt 시각 + 1 · 2 · 3 · 5 · 8 · 13 · 21 · 34 ms, 가상 시각이 veto 밖일 때만, 같은 쌍 규칙을 가상 시각 둘레에) · (iv) 율 곱 Σ r_d · L_on.

| 틀 · veto · 채널 · mult | on | (iii) | (i)/(iii) | (ii)/(iii) | (iv)/(iii) |
|---|---|---|---|---|---|
| f3 U150 n-Gd mult | 3,799 | 645.6 ± 9.4 | 1.004 | 1.062 | 1.168 |
| f3 U150 n-Gd nomult | 23,935 | 887.3 | 1.068 | 1.131 | 1.167 |
| f3 U150 n-H mult | 4,435,142 | 4,354,342 ± 775 | 0.9719 | 0.9848 | 1.0153 |
| f3 U150 n-H nomult | 5,049,556 | 4,906,085 ± 822 | 0.9873 | 1.0005 | 1.0153 |
| f1 M150 n-H mult | 6,230,365 | 6,119,403 ± 918 | 0.9685 | 0.9812 | 1.0176 |
| f1 M150 n-Gd mult | 7,844 | 1,800.2 ± 15.7 | 1.016 | 1.071 | 1.115 |

- 오프셋 스캔 1~34 ms 는 평탄하다(n-H ±0.1 % 안, 그림 09).
- 오케스트레이터 손 계산 : (iv)/(iii) = 1.015 는 (iv) 에 '가장 가까운 S1' 조건이 없어서다 -- exp(80.6 Hz × 190 µs) = 1.015. 곁띠에서 (iv) 가 0.946 · 0.897 로 어긋나는 것도 같은 인자다(exp(−80.6 Hz × 750 µs × 0.9) = 0.947, 1500 µs 면 0.897). (ii) 가 n-H mult 에서 1.5 % 낮은 것은 off 창 쌍이 on 창 쌍보다 약 200 µs 더 긴 빈 구간을 요구하기 때문이다(600 + 400 + 1000 µs 대 600 + dt + 1000 µs) -- exp(−80.6 Hz × 200 µs) = 0.984.

**⑤ ★★ 닫힘 시험 -- (iii) 은 우발을 조금 과대 추정한다 (분석자 결론을 고침).** 분석자 표 `acci_closure.tsv` 의 n-H 곁띠(sbA = dt 1.5~3 ms, sbB = 3~6 ms), 관측 / (iii) 예측, ALL :

| 틀 · veto | nomult sbA | nomult sbB | mult sbA | mult sbB |
|---|---|---|---|---|
| f1 M150 | 0.99833 | 0.99809 | 0.99659 | 0.99630 |
| f1 U150 | 0.99903 | 0.99879 | 0.99783 | 0.99753 |
| f3 M150 | 0.99869 | 0.99822 | 0.99720 | 0.99681 |
| f3 U150 | 0.99942 | 0.99896 | 0.99851 | 0.99813 |

- 분석자 해석(분석자 값) : "부족이 dt 에 비례하고 on 창으로 외삽하면 약 5×10⁻⁵" → n-H 우발 계통 ±5×10⁻⁴(±22 /일).
- **오케스트레이터 판정 : 그 외삽은 표와 맞지 않는다.** 통계가 큰 f1 행에서 sbA 와 sbB 의 부족이 거의 같다(f1 M150 mult 3.41×10⁻³ 대 3.70×10⁻³, 비 1.09 -- dt 비례라면 2). 그리고 네 조합 모두 mult 의 부족이 nomult 의 약 2 배다(2.0 · 2.2 · 2.1 · 2.6).
- 기전(오케스트레이터) : 실제 prompt 는 상관된 이웃(바로 뒤 2 µs 안의 쌍둥이 사건, 포획 등)을 달고 다닌다. 그런 prompt 는 고립 조건 때문에 우발 쌍을 만들지 못한다 -- nomult 에서는 한 무리가 한 번만 세어지고(부족 ε), mult 에서는 앞 사건 · 뒤 사건 둘 다 빠진다(부족 2ε). 가상 prompt 는 무작위 시각이라 이 손실을 모른다. 따라서 **on 창의 참 우발도 (iii) 보다 같은 몫만큼 적다**(dt 에 비례하지 않는다).
- **직접 확인 (17:5x, 4 G 상한 묶음 안, `PalmIso.C`)** : dst_m2 의 T_Singles(M150 · 측정 틀)에서 실제 S1 띠 single 둘레가 비어 있는 몫을, 같은 런 4 단계 출력의 가상 prompt 둘레 몫과 비교. n-H 조건(앞 600 µs · 뒤 1000 µs) '전부 비어 있음' :

| run (구간) | 실제 prompt | 가상 prompt | 실제/가상 | 부족 [10⁻³] |
|---|---|---|---|---|
| 4305 (T1) | 0.875988 | 0.879080 | 0.99648 | 3.52 ± 0.14 |
| 4321 (T1) | 0.872814 | 0.875736 | 0.99666 | 3.34 ± 0.14 |
| 4350 (T5) | 0.862895 | 0.866593 | 0.99573 | 4.27 ± 0.14 |
| 4360 (T5) | 0.860509 | 0.863594 | 0.99643 | 3.57 ± 0.14 |

  곁띠 닫힘의 f1 M150 mult 부족 3.4~3.7×10⁻³ 과 같은 크기다. 앞쪽만(600 µs) 1.75~2.12×10⁻³, 뒤쪽만(400 µs) 1.66~2.08×10⁻³. n-Gd 조건(앞 200 · 뒤 400 µs)도 3.1~3.7×10⁻³. 실제 prompt 다음 사건까지 간격(run 4305, prompt 6,889,280 개) : 0~2 µs 7,022 건 · 2~10 µs 7,814 건 · 10~30 µs 13,026 건 · 30~100 µs 42,540 건. 무작위 기대는 0~2 µs 약 1,250 건 · 2~10 µs 약 5,000 건이므로 2 µs 안 초과가 약 5,800 건(prompt 당 8.4×10⁻⁴)이다 -- DT_MIN 아래라 쌍으로는 안 세어지지만 고립 조건에는 걸린다. 정체는 미확인(5 단계 항목).
- **보정** : 우발 = (iii) × c, c = 곁띠 닫힘 비(sbA + sbB 합). 오케스트레이터가 분석자 표 두 개로 다시 낸 n-H 상관 쌍 율 [/일] (multiplicity 포함, 오차 = 통계, 괄호 = 분석자 값) :

| 틀 · veto | c | T1 | T5 | ALL | sbA 대 sbB 차의 절반 |
|---|---|---|---|---|---|
| f3 U150 | 0.99826 | 875.7 ± 27.8 (800.8) | 955.9 ± 49.3 (878.8) | **889.0 ± 23.6** (812.8) | ± 8.4 |
| f3 M150 | 0.99694 | 1045.2 ± 27.9 (912.9) | 1252.1 ± 49.4 (1115.2) | 1095.1 ± 23.7 (960.8) | ± 8.6 |
| f1 U150 | 0.99763 | 1014.3 ± 32.6 (873.7) | 947.5 ± 59.3 (794.2) | 991.0 ± 27.9 (845.5) | ± 9.0 |
| f1 M150 | 0.99640 | 1303.2 ± 32.7 (1087.9) | 1436.4 ± 59.5 (1203.4) | 1337.6 ± 28.0 (1116.1) | ± 8.9 |

  n-Gd 는 우발이 작아 그대로다(변화 ±0.05 /일 이하 : f3 U150 31.72 → 31.74, f1 M150 60.79 → 60.81).
- n-H T5 − T1 (보정 뒤) : f3 U150 +80 ± 57 (1.4σ) · f3 M150 +207 ± 57 (3.7σ) · f1 U150 −67 ± 68 (−1.0σ) · f1 M150 +133 ± 68 (2.0σ). 분석자 결론(U150 에서는 맞고 M150 · 변형 ③ 에서 3.7σ)은 그대로다.
- 옛 off 창 방식과의 비 : f3 U150 n-H 옛 2,045.9 /일 대 889.0 = **2.30 배**, f1 M150 옛 3,056.5 대 1,337.6 = **2.29 배**(분석자의 '2.5 배' 는 보정 전 값 기준).
- 남는 계통 : sbA 대 sbB 차의 절반(± 8~9 /일). c 의 통계(1.3~1.6×10⁻⁴ → 약 ± 7~8 /일)는 위 통계 오차에 넣었다. 5 단계에서 c 를 곁띠 대신 '실제 prompt 고립 몫 / 가상 prompt 고립 몫' 으로 직접 재면 통계가 10⁻⁵ 수준이 된다(틀 · veto · 채널별로 커널에 넣을 것).

**⑥ 상관 쌍 율 요약** (보정 뒤, 변형 ③ · U150 · multiplicity 포함이 기준선).
- n-Gd : T1 32.93 ± 0.76 · T5 27.63 ± 1.21 · ALL 31.72 ± 0.63 /일. T1 − T5 = +5.3 ± 1.4 (3.7σ). 동결 틀 M150 은 60.68 대 60.74 로 같다.
- n-H : T1 875.7 · T5 955.9 · ALL 889.0 ± 23.6 /일.
- 월별 n-Gd (06~10 월, `acci_corr_monthly.tsv`) : 변형 ③ U150 37.7 ± 1.8 · 31.4 ± 1.2 · 33.4 ± 1.4 · 28.3 ± 1.2 · 29.4 ± 2.0 / 변형 ③ M150 53.0 · 47.5 · 50.1 · 45.5 · 43.7 / 동결 틀 U150 48.8 · 39.6 · 42.3 · 39.6 · 43.5 / 동결 틀 M150 67.3 · 57.9 · 61.0 · 59.9 · 61.0.
- 월별 n-H (변형 ③ U150, (iii) 보정 전) : 868 ± 59 · 770 ± 43 · 799 ± 47 · 853 ± 44 · 771 ± 75 (옛 off 방식은 2366 · 2190 · 2225 · 1797 · 1421 로 내려갔다).
- 오케스트레이터 읽기 : 6 월이 높은 것은 네 조합 모두 같다(6 월/7 월 1.12~1.23 ; 6 월 = run 4237 · 4238 앞부분, 4237 은 가드가 채널을 뺀 서브런이 7,382 개라 veto 가 약했다 -- 추정). 7 월 이후는 동결 틀이 평평하고 보정 틀만 9~10 월에 5~13 % 낮다. 후보(전부 추정, 5 단계에서 확인) : ① 보정 틀의 좁은 n-Gd 창 위 가장자리(봉우리 +12 %)가 분해능 4~8 % 에서 봉우리 꼬리를 자른다 ② 포화 제거 효율 -- 측정 NPE 3000~5000 의 12 % · 7265 이상의 93 % 가 포화로 빠지는데(§11.161) n-Gd 봉우리가 측정 틀에서 5042 → 5372 NPE 로 올라갔다 ③ 이득 보정 고에너지 쪽(g_high · ρ).

**⑦ 고립 조건 생존율 -- '지수식 대비 +4.4 %' 는 정의가 어긋난 비교다.** `acci_iso.tsv` 의 p_all 은 코드(AccStage4.C 202~205 행)상 '가상 시각 앞 iso_pre 와 뒤 iso_post 가 모두 비어 있음' 이다(창은 뒤 구간에 들어 있다). 길이는 pre + post = n-H 1600 µs · n-Gd 600 µs 인데, 비교 열 expo 는 pre + dt_max + post = 2000 · 700 µs 로 계산했다. 오케스트레이터 대조 : p_all = p_pre × p_post (T5 U150 f3 n-H 0.95384 × 0.92436 = 0.88170 = 표 값). 조각별로 포아송과 맞는다 -- T5(veto 구멍 거의 없음) n-H : p_pre 0.95384 대 exp(−80.24 Hz × 600 µs) = 0.9530, p_post 0.92436 대 exp(−80.24 Hz × 1000 µs) = 0.9229. T1 은 veto 구멍을 넣은 손 계산과 맞는다(p_pre 0.95748 대 0.95748, p_post 0.93061 대 0.93057). 따라서 "single 이 무리지어 와서 지수식이 손실을 과대 추정"(분석자 값) 은 아니다 -- 무작위 시각 둘레의 single 은 veto 구멍을 넣으면 포아송과 0.1~0.3 % 안에서 맞고, 무리는 ⑤ 처럼 실제 prompt 둘레에만 10⁻³ 수준으로 있다. 상관 쌍(포획 시간 28 µs)의 multiplicity 생존 효율은 p_pre × P(뒤 dt + post 가 빔) 이라 p_all 보다 약 0.2 % 낮다 : U150 f3 ALL n-Gd 0.9560 → 약 0.954, n-H 0.8885 → 약 0.886 (손 계산, 추정 -- 5 단계에서 정의대로 다시 낼 값).

**⑧ 효율 조각.**
- delayed 생존 효율 eps (`acci_eps.tsv`, U150) : n-Gd 균등 0.9678 → τ28 0.9833 (T1 0.9790 · T5 0.9960), n-H 균등 0.9238 → τ28 0.9809 (T1 0.9759 · T5 0.9955). 손 계산 exp(−R·⟨dt⟩), R 830 Hz : n-Gd ⟨dt⟩ 26.0 µs → 0.9787, n-H ⟨dt⟩ 29.9 µs → 0.9755. 맞는다. τ34 로 바꾸면 0.2~0.5 % 낮다.
- 선원 런 포획 시간(`single_src_tau.tsv`, 한 지수 맞춤, χ²/ndf 4~45) : Cf 4232 n-H 27.9 ± 0.1 · n-Gd 25.2 µs, AmBe 4224 n-H 36.6 · n-Gd 28.0 µs. Gd-LS 라 n-H 띠 포획도 같은 시간이다.
- 3 단계 dt_fit 의 mu 행 τ 오차를 채움 : ALL m2 n-H 207.9 ± 2.7 · n-Gd 179.7 ± 3.3 µs, ALL m0 191.9 ± 2.5 · 171.6 ± 3.6 µs.
- 메모 : n-H 채널의 dt 창(2~400 µs)은 포획 시간 28 µs 에 비해 길다 -- 100 µs 뒤에는 신호가 2.8 % 뿐인데 우발은 창 길이에 비례한다. 5 단계에서 2~100 µs 변형을 같이 낼 것.

**교훈.** ① 가상 prompt 우발도 실제 prompt 의 상관 이웃(2 µs 안 쌍둥이 사건 · 포획)을 몰라 0.15~0.37 % 과대다 -- 우발이 후보의 98 % 인 n-H 에서는 상관 율이 9~20 % 달라진다. 곁띠 닫힘 비 또는 실제/가상 고립 몫 비로 보정한다. ② 닫힘 시험의 부족을 외삽하기 전에 통계가 큰 행에서 모양(상수인가 비례인가)과 mult/nomult 비를 본다. ③ 표의 비교 열(예 : expo)은 코드에서 길이 정의를 확인한 뒤 읽는다. ④ 검증은 한 런이 아니라 전 런으로 -- 144 행 대조가 1 쌍 차 3 행을 찾았다.

**남은 것.** 결정 대기 : ① 우발 추정법 채택(권고 : 가상 prompt + 고립 보정) · 운영 지표 표(BuildMetrics)와 분석 코드의 off 창 방식은 n-H 상관 율을 약 2.3 배로 낸다 -- 고칠지 · 분석팀에 알릴지(§11.253 항목과 같은 건) ② n-Gd 는 동결 틀과 보정 틀을 나란히 본다(보정 틀만 9~10 월 5~13 % 하강, T1 − T5 3.7σ) ③ n-H veto 기준선 U150(M150 에서는 T5 − T1 3.7σ). 5 단계(상관 쌍 · 배경 성분 · 효율 조각)가 18:0x 에 같은 분석자에게 지시돼 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/<작성일>_monitor-analyst_main-stage5-correlated-pairs.md`. 5 단계 항목 : 우발 보정 ρ 를 커널에서 직접 재기(실제 prompt 고립 몫 / 가상 prompt 고립 몫) · 쌍 컷 동결/운영 두 판 · n-Gd 틀 ① ② ③ 나란히 · 사건 단위 veto 손실(mode 2 가 타겟 사건 자체를 뮤온으로 분류하는 몫, m2/m0 single 비 0.907~0.912) · 포화 제거 효율 · delayed 창 수용률의 시간 의존(뮤온 유발 포획 표본) · 2 µs 안 쌍둥이 사건의 정체 · 06-18~19 · n-H dt 창 2~100 µs 변형.

#### 11.253 ★★ 12-25 12:1x~14:0x : 메인 분석 3 단계(뮤온·veto) — off 창 우발 추정의 편향 k 확정(n-H T1 대 T5 차이 해소) · 태깅 효율 · 직접 라이브타임 · veto 정의 권고 U150 · 메모리 상한 묶음 첫 실전 (사용자 요청 12-24, 분석만 · 수집 무접촉)

정본 : `/Data_ssd/LOG/harness/20261225_monitor-analyst_main-stage3-muon-veto.md`(분석자 보고) · `20261225_orchestrator_day2-facts.md` 16 절(오케스트레이터 검증). 표 `/scratch/Analysis/main-v1/tables/muon_{class,tageff,tageff_groups,live,live_groups,vetolen,nh_t1t5,kbias,kbias_runs,kbias_variants,dt_fit,def_compare,target_tag_runs,shower_proxy}.tsv` · 그림 `plots/stage3/` 01~12 · 코드 `code/stage3/`(`MuonStage3s.C` = 시간 묶음으로 나눠 읽는 판, `batch-s3s.sh`, `agg_stage3.py`, `apply_k.py`, `dt_fit.py`, `def_compare.py`) · 출력 `stage3/out3/`(본, `s3_lines.tsv` 144 줄) · `stage3/out4/`(4313 · 4316 재확인). 옛 `stage3/out` · `out2` 는 메모리 사고 때 버린 판. 입력 = 굿런 v1 72 런 × mode 0(dst, 패널 AND) · mode 2(dst_m2, 강한 veto), 에너지는 2b 이득 보정 틀. 수집 · 운영 · 메일 무접촉. 수치는 정본 그대로, 추정은 '추정'.

**① 메모리 (§11.252 상한 규칙의 첫 실전).** 사전 측정 run 4244 mode 2 · 워커 1 · 12 G 묶음 · rc 0 : anon 최대 0.62 GB. 본 배치는 24 G 묶음(memory.max 25,769,803,776 · swap.max 0), 워커 2, 12:24:04 ~ 14:01:42, 143/143 rc 0(4244 m2 는 측정 런 결과 사용 → 144 줄). **배치 전체 anon 최대 1,325,355,008 B (1.33 GB, 12:29)** — 오전 사고 때는 프로세스 하나가 87~137 GB. 읽는 법 = 3000 s 시간 묶음으로 세 트리를 읽고 veto 정의마다 구간을 그 묶음에서 만들고 버린다. memory.peak 는 상한 25,769,803,776 B = 파일 캐시가 상한까지 찬 것(그 시점 anon 0.76~1.07 GB). 11:35 이후 dmesg 의 OOM 줄은 11:51:13 의 상한 시험 한 건뿐, 14:11 에 남은 묶음 0.

**② 구간별 태깅 효율** (수 합, 이항 오차 ≤ 0.002, 태깅 = 타겟 뮤온형 사건이 그 모드 veto 에 걸린 몫)

| 구간 | 모드 | 런 | 3k~12 MeV | 12 MeV~15k | >15k | 포화(T_Sat 대비) | 3k 이상 전체 |
|---|---|---|---|---|---|---|---|
| T1 | 0 | 40 | 0.351 | 0.766 | 0.649 | 0.515 | 0.618 |
| T1 | 2 | 40 | 0.804 | 0.956 | 0.938 | 0.739 | 0.916 |
| T4 | 0 | 3 | 0.627 | 0.910 | 0.874 | 0.645 | 0.852 |
| T4 | 2 | 3 | 0.763 | 0.954 | 0.936 | 0.708 | 0.918 |
| T5 | 0 | 25 | 0.378 | 0.631 | 0.504 | 0.382 | 0.514 |
| T5 | 2 | 25 | 0.747 | 0.948 | 0.929 | 0.682 | 0.910 |
| T6 | 0 | 4 | 0.580 | 0.848 | 0.791 | 0.584 | 0.779 |
| T6 | 2 | 4 | 0.759 | 0.949 | 0.931 | 0.698 | 0.914 |

mode 0 은 문턱 구간에 매달리고(0.51~0.85), mode 2 는 0.91~0.92 로 평평하다.

**③ 직접 계산 라이브타임** (M150 = DST 의 150 µs veto)

| 구간 | 런 | live_s 합 [일] | 직접 m0 / m2 [일] | 근사 exp(−Rτ) m0 / m2 [일] | 차 m0 / m2 [s] | 죽은 몫 m0 / m2 |
|---|---|---|---|---|---|---|
| T1 | 40 | 80.097 | 71.157 / 70.654 | 71.167 / 70.651 | −810 / +220 | 0.112 / 0.118 |
| T4 | 3 | 2.999 | 2.638 / 2.626 | 2.638 / 2.626 | −33 / −23 | 0.120 / 0.125 |
| T5 | 25 | 24.311 | 23.885 / 23.818 | 23.885 / 23.816 | −6 / +108 | 0.018 / 0.020 |
| T6 | 4 | 2.426 | 2.324 / 2.317 | 2.324 / 2.317 | −3 / +9 | 0.042 / 0.045 |
| 합 | 72 | 109.832 | 100.004 / 99.414 | 100.014 / 99.411 | −852 / +314 | 0.089 / 0.095 |

근사와 직접 계산이 합에서 0.01 % 안 → 2b 의 데드타임 보정은 그대로 쓴다.

**④ ★★ 우발 편향 k — 가설 확정.** 정의 : 살아 있는 prompt(보정 1.2~12 MeV)마다 on 창 [t+dmin, t+dmax] 과 off 창 [t+1000 µs+dmin, t+1000 µs+dmax] 의 veto 밖 길이를 더해 k = L_on / L_off, eps = delayed 생존 효율 = L_on / (N_p · W) (창 안 균등 가중이라 추정). 뜻 : 뮤온 뒤 veto 는 시간적으로 몰려 있어, prompt 가 살아 있으면 바로 뒤(on 창)가 1 ms 뒤(off 창)보다 살아 있을 확률이 높다 → off 창 쌍이 우발을 **덜** 센다 → 지금까지의 (on − off) 는 우발을 덜 빼서 과대. 참 우발 = off 창 수 × k.

| 구간 | 모드 | k n-Gd | k n-H | eps n-Gd | eps n-H |
|---|---|---|---|---|---|
| T1 | 0 | 1.0829 | 1.0229 | 0.962 | 0.909 |
| T1 | 2 | 1.0870 | 1.0240 | 0.959 | 0.904 |
| T4 | 0 / 2 | 1.0902 / 1.0928 | 1.0249 / 1.0255 | 0.959 / 0.957 | 0.901 / 0.898 |
| T5 | 0 / 2 | 1.0119 / 1.0132 | 1.0033 / 1.0036 | 0.994 / 0.993 | 0.986 / 0.983 |
| T6 | 0 / 2 | 1.0293 / 1.0306 | 1.0081 / 1.0084 | 0.986 / 0.984 | 0.966 / 0.963 |

런별 k 는 뮤온율 R_D 에 비례(그림 06 · 07 : n-H 에서 R_D 120 Hz 1.003 → 850 Hz 1.025). **오케스트레이터 독립 검산(손 계산, 포아송 뮤온 가정)** : P(t+d 생존 | t 생존) = exp(−R·min(d, L)), L = 150 µs. R = 830 Hz(T1 mode 2)이면 off 창 생존 exp(−0.1245) = 0.883, n-Gd on 창(d 1~100 µs) 평균 0.959 → k = 1.086(표 1.0870), n-H on 창(d 2~400 µs) 평균 0.9040 → k = 1.0239(표 1.0240), eps 0.904(표 0.904). R = 140 Hz(T5)이면 n-Gd 1.014(표 1.0132) · n-H 1.0039(표 1.0036). veto 1000 µs 이면 n-H k = 0.8502 / 0.436 = 1.950(표 1.948). 표의 k · eps 는 해석식과 맞는다.

veto 길이에 따른 편향 (T1 · mode 2, 상관 쌍 초과 [/일], multiplicity 없음) :

| 정의 | k n-Gd | k n-H | n-H on−off (옛) | n-H on−off·k | n-H ÷eps | n-Gd on−off | n-Gd ÷eps |
|---|---|---|---|---|---|---|---|
| M150 | 1.087 | 1.024 | 3993 | 2661 | 2945 | 816 | 849 |
| M300 | 1.231 | 1.101 | 7311 | 2349 | 2738 | 804 | 836 |
| M500 | 1.454 | 1.288 | 14267 | 2294 | 2698 | 798 | 828 |
| M1000 | 2.198 | 1.948 | 28335 | 2235 | 2629 | 800 | 827 |

옛 방식에서 veto 를 늘릴수록 n-H 초과가 7 배로 부푼 것은 편향이었다. k 를 넣으면 2235~2661 로 평평하다(남은 −10 % 는 eps 균등 가중 근사로 본다, 추정). n-Gd 는 우발이 작아 영향 0.1~1 %.

**n-H T1 대 T5 — 사라진다**(오케스트레이터가 `muon_kbias.tsv` 로 유의도 재계산 : mode 2 (2852.54 − 2945.48) / √(45.21² + 74.10²) = −1.07σ · mode 0 (8776.93 − 8827.87) / √(49.90² + 81.93²) = −0.53σ)

| | T1 | T5 | T5/T1 | 차의 유의도 |
|---|---|---|---|---|
| mode 2 M150 상관 초과 (옛 on−off) | 3993 ± 40 | 3023 ± 73 | 0.757 | −11.7σ |
| mode 2 M150 k·eps 보정 | 2945 ± 45 | 2853 ± 74 | 0.969 | −1.1σ |
| mode 0 M150 옛 / 보정 | 9554 / 8828 | 8894 / 8777 | 0.931 / 0.994 | −7.2σ / −0.6σ |
| 2b 변형 ① n-H 후보율 (옛 / k / k÷eps) | 3260 / 1888 / 2090 | 2445 / 2211 / 2248 | — | 9.6σ → 1.8σ (반대 방향) |
| 2b 변형 ③ n-H (옛 / k÷eps) | 2375 / 1524 | 1790 / 1656 | — | 6.6σ → 1.6σ |

→ 2b 의 "n-H T1 대 T5 차이" 는 veto 정의 탓이 아니라 우발 추정의 편향이었다. T1 은 뮤온율 약 830 Hz(죽은 몫 11.8 %), T5 는 약 140 Hz(2 %)라 k 가 다르다.

2b 변형 ① · ③ 에 넣은 값(굿런 72, mode 2 보정 라이브 99.41 일 ; 오케스트레이터 검산 ① n-Gd (7843 − 1828)/99.41 = 60.51 · (7843 − 1947.0)/99.41 = 59.31 · ① n-H (6,230,364 − 5,926,496)/99.41 = 3056.7 · (6,230,364 − 6,034,227.2)/99.41 = 1973.0) :

| 변형 | 채널 | 2b 값 [/일] | k 보정 | k·eps 보정 (추정) |
|---|---|---|---|---|
| ① 동결 그대로 | n-Gd | 60.51 ± 0.99 | 59.31 ± 1.00 | 61.29 ± 1.04 |
| ① 동결 그대로 | n-H | 3056.7 ± 35.1 | 1973.0 ± 35.4 | 2135.5 ± 38.3 |
| ③ 보정 + 새 창 | n-Gd | 47.56 ± 0.79 | 47.07 ± 0.80 | 48.64 ± 0.82 |
| ③ 보정 + 새 창 | n-H | 2221.0 ± 29.7 | 1436.8 ± 29.9 | 1555.1 ± 32.4 |

n-Gd 후보율 변화 : k 로 −2.0 %(①) / −1.0 %(③), eps 로 +3.3 %. 구간별 n-Gd (③, k·eps) T1 50.0 · T4 46.5 · T5 44.5 · T6 52.0 /일. **n-H 는 k 만으로 −35 %**(우발이 후보의 95 % 라 1.8 % 편향이 순 후보의 1/3 이다).
★ 분석자 주의 : 지표의 우발 쌍에는 multiplicity(앞뒤 고립) 조건이 걸려 있고 k 는 multiplicity 없이 잰 생존 비라, multiplicity 창이 만드는 on/off 차이는 k 에 없다. 오케스트레이터 메모(추정) : eps 의 균등 가중은 n-Gd 에서 과하다 — 포획이 τ ≈ 34 µs 로 앞쪽에 몰리므로 τ 가중이면 T1 에서 eps ≈ 0.975 쯤(+2.5 %). 5 단계에서 τ 가중으로 다시 낼 값.
★ 운영 지표 표(웹 런 서머리 · `metrics_summary.tsv` · legacy `pair_summary.tsv`)와 분석 코드의 Step3/Step4 도 같은 off 창 방식이라 같은 편향을 갖는다(오케스트레이터 판단 — `RenePairing.h` 는 분석 Step3/Step4 와 같은 수를 내도록 만든 것, §11.31). 메인 검출기 런 4280~4379 의 표 값(n-H 는 크게, n-Gd 는 1~2 %)이 해당. 고칠지는 사용자 결정(코드 갈래).
5 단계 기준선 보정 제안(분석자) : ① off 창 쌍에 on 창과 같은 veto 조건을 다시 건다(prompt 시각 t 기준으로 t+dt 시점이 veto 밖인가를 요구) → k 가 정의상 1. ② 간단한 대안 acci × k_run(`tables/muon_kbias_runs.tsv`), 이 경우 k 를 multiplicity 조건 아래서 다시 잰다. ③ eps 는 τ 가중으로.

**⑤ 뮤온 뒤 Δt** (구간 ALL, 한 지수 + 평평 ; sat = 태그 안 된 포화(T_Sat) 뒤 10~3000 µs, mu = 태그된 큰 뮤온(보정 pe > 3000) 뒤 160~3000 µs — DST 는 150 µs 가 이미 빠짐)

| 모드 | 트리거 | 띠 | τ [µs] | 트리거당 성분 | 150 µs 뒤 남는 몫 |
|---|---|---|---|---|---|
| 0 | sat | n-Gd | 37.8 ± 0.3 | 0.0035 | 0.019 |
| 0 | sat | n-H | 141 ± 2 | 0.0058 | 0.35 |
| 0 | mu | n-Gd | 172 | 0.00084 | 0.42 |
| 0 | mu | n-H | 192 | 0.0125 | 0.46 |
| 2 | sat | n-Gd | 32.0 ± 0.3 | 0.0044 | 0.009 |
| 2 | sat | n-H | 97 ± 3 | 0.0031 | 0.21 |
| 2 | mu | n-Gd | 180 | 0.00064 | 0.43 |
| 2 | mu | n-H | 208 | 0.0089 | 0.49 |

태그 안 된 포화 뒤 n-Gd 띠 τ 32~38 µs = Gd 포획(AmBe 34 µs)과 같아 150 µs 로 98~99 % 지워진다. **태그된 큰 뮤온 뒤 160 µs 이후 꼬리는 n-Gd 띠에서도 τ ≈ 172~180 µs** — Gd 포획이 아니고 150 µs 뒤에 42~43 % 가 남는다. 1 단계 IBD Δt 의 긴 성분과 같은 종류로 본다(검출기 밖에서 열화돼 들어오는 중성자, 추정). χ²/ndf : sat n-Gd 4.7~11(mode 0 이 나쁨), mu 1.0~1.5. mu 행의 τ 오차는 표에 0.0 으로 찍혀 있다(오차 미산출, 값만 쓸 것). T4 의 mu n-Gd 는 246 건뿐(τ 277).

**⑥ veto 정의 후보 비교** (굿런 72 합, 상관 초과는 k·eps 보정, multiplicity 없음). 타겟 표식 = T_Sat ∪ 보정 single > 12 MeV(veto 패널과 무관하게 타겟이 본 큰 사건), 율 2.45~2.66 Hz. 그 가운데 그 모드 veto 가 못 잡은 몫 : mode 0 0.51 · mode 2 0.28(T1 0.26 · T5 0.32).

| 후보 | 죽은 몫 | n-Gd 초과 [/일] | n-H 초과 [/일] |
|---|---|---|---|
| mode 0 (M150) | 0.0895 | 1226.5 ± 3.7 | 8648 ± 42 |
| mode 0 ∪ 타겟 표식 (U150) | 0.0897 | 707.6 ± 2.8 | 3242 ± 40 |
| mode 2 (M150) | 0.0949 | 838.1 ± 3.0 | 2923 ± 38 |
| **mode 2 ∪ 타겟 표식 (U150)** | **0.0950** | **513.1 ± 2.4** | **2227 ± 37** |
| mode 2 ∪ 타겟, 큰 사건 1 ms (U150B1000) | 0.0969 | 501.1 ± 2.3 | 1869 ± 37 |

**분석자 권고 : 5 단계 기준선 = mode 2 ∪ 타겟 표식 150 µs (U150).** 죽은 시간 +0.0001 로 n-Gd 상관 배경 −39 %, n-H −24 %. 큰 사건만 1 ms 연장(U150B1000)은 죽은 시간 +0.2 %p 로 n-Gd −2 %, n-H −16 % 추가 — n-H 분석용 변형. veto 를 일괄로 300 µs 이상 늘리는 것은 k 보정 뒤 이득이 거의 없고 죽은 시간만 2~5 배라 권하지 않는다. ★ 위 '초과' 는 multiplicity 를 안 건 상관 쌍(뮤온 중성자가 대부분)이라 **IBD 수가 아니다** — 정의 사이 비교용. 오케스트레이터 판단 : 타겟 표식 veto 는 IBD 효율을 죽은 시간(0.04 %) 말고는 건드리지 않는다 — prompt · delayed 가 포화/12 MeV 초과이면 그 쌍은 어차피 single 목록에 없다. 사용자 결정 전까지 4 단계는 U150 을 기준선, mode 2 M150 을 대조로 둘 다 낸다.

**⑦ 샤워링 대리 지표 — 판정 불가, DST 추가 항목 제안.** 지금 DST(pe 1 µs 적분, 포화 표식) · PRD 표본(런당 5 서브런)으로는 불가 : 포화 표본 수 nsat 이 약 142(채널당 70~80)에서 평평해 동적 범위가 없고, 뮤온당 중성자 초과는 통계 부족(`tables/muon_shower_proxy.tsv`). DST 에 더 담을 항목(분석자 제안, 비용은 추정) : veto S_ADC 합 · 켜진 채널 수(T_Muons) / q0 · q1 따로(T_Singles · T_Sat · T_Muons) / 채널별 포화 표본 수 · 포화 폭 / 포화 뒤 기준선 회복 시간 / PSD 를 T_Sat · 큰 뮤온에도 — 전부 dst-build 재생성(스키마 3, 서브런당 약 1.4 s, 72 런 워커 4 로 약 11 h, 파형 항목은 +10~20 %). 뮤온 뒤 1 ms 안 single 수는 metrics 단계에서 DST 만으로 가능(재독 불필요). 분석자가 고친 것 둘 : `apply_k.py` 가 '#S3' 로 시작하는 줄을 주석으로 건너뛰던 것 · `dt_fit.py` 의 두 지수 적합이 τ 하한에 붙어 불안정하던 것(한 지수 + 평평 항으로).

**교훈.** ① 뮤온 veto 가 걸린 자료에서 off 창 우발 추정은 우발을 덜 센다 — prompt 가 살아 있다는 조건이 바로 뒤 창의 생존 확률을 올리기 때문. n-H 처럼 우발이 대부분인 채널은 1~2 % 편향이 순 후보의 1/3 이 된다. ② 구간(문턱)마다 뮤온율이 다르면 그 편향이 '구간 차이' 로 보인다 — veto 정의 탓으로 읽기 전에 우발 추정부터 의심할 것. ③ 묶음의 memory.peak 는 파일 캐시를 포함한다 — 프로세스가 쥔 양은 memory.stat 의 anon. ④ 큰 런을 시간 묶음으로 나눠 읽으니 같은 계산이 87~137 GB 에서 1.3 GB 로 내려갔다.

**남은 것.** 결정 대기 셋 : ① 기준선 veto 정의(권고 U150, n-H 용 변형 U150B1000) ② 우발 추정 고치기 — 분석 자리에서는 4 · 5 단계에서 'off 쌍에 같은 veto 조건' 으로(작업 자리 코드), 운영 지표 표(BuildMetrics)도 고칠지 · 분석팀에 알릴지 ③ DST 스키마 3 재생성(약 11 h, 상한 묶음 안에서). 4 단계(single 스펙트럼 · 우발 배경)는 12-25 14:2x 시작, 상한 묶음 안에서 진행 중이고 보고서 예정 `/Data_ssd/LOG/harness/20261225_monitor-analyst_main-stage4-singles-accidentals.md`.

#### 11.252 ★★★ 12-25 11:14~11:36 : 분석 배치의 메모리 폭주로 run 4498 중단 → 감시자 자동 복구로 run 4500 (공백 약 12 분) · 원인은 수집과 같은 cgroup 에서 상한 없이 돈 분석 계산 · 메모리 상한 규칙 신설

정본 : `/Data_ssd/LOG/harness/20261225_orchestrator_day2-facts.md` 13 절 · `20261225_daq-incident-responder_oom-run4498.md`(뒷정리, 시각표, 로그 인용, 검증 표) · `20261225_monitor-analyst_stage3-oom-incident.md`(분석자 사고 메모) · 메일 본문 `20261225_mail-oom-run4498-body.txt`. 수치는 거기서. 추정은 '추정' 그대로.

**① 시각표** (rcsupervisor.log · dmesg · daq-notify.log · usb-recover 로그)

| 시각 (12-25) | 사건 |
|---|---|
| 11:1x | 분석 3 단계 배치 `code/stage3/MuonStage3.C`(root.exe 워커 4 개, nice 15, 메모리 상한 없음)가 큰 런(4237~4240 · 4244 · 4245)의 T_Muons 6~10 억 개와 veto 정의 11 개의 구간 목록을 한꺼번에 메모리에 올림 |
| 11:14:36 | 감시자 마지막 `health OK run=4498 sub=619` |
| 11:14:49 ~ 11:31:20 | 커널 OOM 이 그 root.exe 를 10 번 죽임(11:14:49 · 11:16:16 · 11:18:02 · 11:20:19 · 11:22:12 · 11:23:52 · 11:27:07 · 11:29:03 · 11:29:44 · 11:31:20, anon-rss 87~137 GB, 전부 UID 1001) |
| 11:20:29 | `cycle 17 finished : exit=code 2` (run 4498 의 rcterm 종료). daq · tcb 는 살아서 계속 받음 |
| 11:20:29 ~ 11:25:29 | 감시자가 이전 daq · tcb 가 스스로 끝나길 300 s 기다림(안 끝남) -> pkill. run 4498 의 마지막 사건 11:25:28 (FADCDAQ 마지막 STAT 1,042,908 events / 37,843.4 s, 평균 27.6 Hz) |
| 11:25:40 · 11:25:46 | restart #1, 자동 메일(전문가 목록 + 책임자) |
| 11:26:10 | cycle 18 launch -> run 4499 (DB stime 11:26:24) |
| 11:30:02 · 11:30:08 | chainwatch 'resumed run 4499' 자동 메일(전문가 목록 + 책임자) -- DRAM 검사 전이라 결과적으로 틀린 알림 |
| 11:31:10 | 감시자 `DRAM check run=4499 : is aligned 0 / 8, Fail to align 8` -> UNHEALTHY -> 11:31:29 마감(exit 0, unhealthy). run 4499 = 11:26:24 ~ 11:31:10, nfadc 6,816 / 283.9 s |
| 11:31:41 | restart #2 + 자동 메일(DRAM not aligned) + usb-recover 호출 |
| 11:31:41 ~ 11:35:29 | usb-recover : usbreset 2 회 연속(rc 0 · 0) -> 확인 런 FADC 4,344 events 176.8 s 24.6 Hz · SADC 24.7 Hz · DRAM 8/0 · USB 오류 0 -> 복구 성공(전원 재투입 없음). 11:35:35 'recovered' 자동 메일(전문가 목록 + 책임자) |
| 11:35:45 | cycle 19 launch -> run 4500 (STARTED 11:35:57, 첫 사건 11:35:58) |
| 11:40:02 | chainwatch 'rotate 4499 -> 4500' 자동 메일(책임자만 -- 4499 가 onlbit 1 로 마감돼 정상 교체로 분류됨) |
| 11:40:45 · 11:45:45 | `DRAM check run=4500 : is aligned 8 / 8` · health OK |

**② 원인 사슬**
- 확인 : 수집 프로세스(daq · tcb · rcsupervisor)와 이 Claude 세션의 셸 및 그 자식(분석 배치)이 **같은 cgroup** 에 있다 -- `/user.slice/user-1001.slice/user@1001.service/app.slice/app-org.gnome.Terminal.slice/vte-spawn-c4bb3429-….scope` (tmux `daq` 세션을 이 세션이 띄웠기 때문). 분석 배치가 전체 메모리(250 G)를 넘겨 전역 OOM 이 반복됐다.
- 실측(대응자) : pcp 가용 메모리 11:11 244 GB -> 11:13 130 GB -> 11:14 6.6 GB, swap pagesout 55,284 /s, load 13.5. FADCDAQ · SADCDAQ 의 STAT 줄이 11:14:11~11:22 에 수 초~31 초씩 끊김(프로세스 정지). 그래도 사건 카운터와 DAQ 시각은 이어짐(11:15:20~11:25:28 벽시계 608 s 대 DAQ 시각 612 s). rcterm 은 11:19:19 이후 로그가 없고 11:19:31 TCB 소켓 · 11:20:28 DAQ 소켓을 닫고 exit 2. pmlogger 는 11:15~11:23 자료를 남기지 못함.
- **rcterm.log 에 오류 줄이 없어 종료 사유는 로그로 확정 못 함 -- 스래싱 중 소켓 시간초과로 본다(추정, §11.208 과 같은 모양).** rcterm 이 EXIT 를 못 보내 daq · tcb 는 11:25:28 까지 계속 수집 -> 감시자의 300 s 대기가 끝나지 않음 -> pkill -> 꼬리 파일 잘림 + 보드 DRAM 미정렬(run 4499 0/8, §11.208 의 4373 과 같은 모양).

**③ 자동 복구가 한 일** : 감시자 S-3(DRAM 검사 -> 마감 -> usb-recover)이 **사람 손 없이 끝까지 돈 것은 이번이 실물 첫 완주**다. 4499 를 5 분 만에 닫고 usbreset 2 회 + 확인 런으로 풀어 run 4500 이 DRAM 8/8 로 떴다(전원 재투입 불필요).

**④ 자료**
- run 4498 : 00:54:44 ~ 11:25:28. 꼬리 00630 짝(FADC 812,609 B · SADC 261,841 B, ROOT 로 안 열림)을 `badrun.sh` 가 `badrun/` 으로 격리(목록 633 런, `docs/BADRUNS.md` 재생성). runcheck 완결 FADC 630 = SADC 630 = Merged 630 = PRD 630. 메모리 압박 구간 sub 619~628 은 서브런마다 PRD == FADC(서브런 길이만 들쭉날쭉). **★ sub 629 는 부분 PRD -- 104 / 1,372 사건**(짝 SADC 가 격리된 00630 에 있었다). 잃은 것은 11:24~11:25:28 의 약 2,050 사건.
- run 4499 : 11:26:24 ~ 11:31:10, DRAM 0/8, 물리 자료 아님. dataflow 가 11:51 에 `/scratch/RAW/004499` 로 옮김, 5/5 열림, sub 4 PRD 908/1,132 부분(그대로 둠).
- 수집 공백 : 물리 자료 기준 4498 마지막 사건 11:25:28 -> 4500 첫 사건 11:35:58 = 10 분 30 초. 쓸 수 있는 자료 기준 약 12 분(11:24~11:35:58).
- run 4500 검증(대응자) : DRAM `is aligned` 8 · `Fail to align` 0 · 트리거/THR 줄이 TCB_004498.log 와 같음 · LIBUSB|TIMEOUT|OVERFLOW TCB · FADCDAQ · SADCDAQ 0 건 · `CONFIG/004500.config` 가 `_all30_thr100_m4.config` 와 cmp 동일 · FADC ar 23.40 · SADC ar 23.38 Hz · postrun PRD 15 / FADC 21(lag 6 정상). 12-25 12:0x heartbeat sub 25, ar 23.53 Hz.

**⑤ DB** (백업 `/Data_ssd/LOG/harness/runcatalog.db.bak-202612251154-before-4498-4499`)
- 4498 : 전 -- 마감 행 비어 있음. 후 -- stime 2026-12-25 00:54:44 · etime 11:25:28 · onlbit 1 · nfadc 1,042,908 / tfadc 37,843.4 · nsadc 1,042,816 / tsadc 37,840.0 · runlog 'aborted 11:20 rcterm exit 2 during host memory exhaustion (analysis batch OOM); DAQ ran until 11:25:28 then killed by supervisor; tail subrun 630 quarantined to badrun/ …; subrun 629 PRD partial 104/1372 events …'. 선례(§11.225 의 4416 · §11.227 의 4423)에 따라 채웠다 -- 사용자가 원치 않으면 onlbit 0 으로 되돌릴 수 있다.
- 4499 : onlbit 0 · runlog 'DRAM not aligned (is aligned 0/8) after supervisor pkill recovery; closed by supervisor DRAM check; not physics, excluded from sheet'. 4500 행은 건드리지 않음.

**⑥ 자동 메일 5 통과 정정** : 11:25:46 restart #1 · 11:30:08 resumed(run 4499) · 11:31:41 restart #2(DRAM) · 11:35:35 recovered -- 전부 전문가 목록 + 책임자 -- 그리고 11:40:02 rotate(책임자만). **11:30 의 '수집 재개 run 4499' 는 1 분 뒤 DRAM 검사로 틀린 알림이 됐고, 11:40 의 rotate 도 DRAM 미정렬로 닫힌 런 뒤의 교체라 정확한 분류가 아니다.** 정정과 경과는 책임자 + 전문가 목록에 한 통(`20261225_mail-oom-run4498-body.txt`)으로 보낸다.

**⑦ 재발 방지 -- 지금 한 것** : 문제의 배치는 멈춰 있고 다시 띄우지 않았다(상한을 건 뒤 따로 재개). 메모리 상한 방법을 실측으로 확인(오케스트레이터 11:50~11:51) : `systemd-run --user --scope -q -p MemoryMax=<N>G -p MemorySwapMax=0 -- <명령>`.
- 사용자 매니저에 memory · pids 컨트롤러가 위임돼 있다(`cgroup.controllers` = `memory pids`). scope 안에서 memory.max · memory.swap.max 0 확인.
- 시험 : 상한 300 MB scope 에서 800 MB 를 쓰려는 python3 -> **0.09 s 만에 rc 137**, dmesg `Memory cgroup out of memory: Killed process … (python3) … anon-rss:306364kB`. 그 프로세스만 죽고 전역 OOM 은 없다. 상한 4 G scope 에서 ROOT 6.28/04 기동 확인. 배치 전체를 scope 하나에 넣으면 워커 합에 상한이 걸리고 수집과는 다른 cgroup 이 된다.
- 규칙은 §8 · §10 · `agents/monitor-analyst` · `skills/run-summary-analysis` · `skills/rene-daq-orchestrator` 에 넣었다.

**⑧ 남는 약점**(백로그 §6)
1. rcterm 이 메모리 압박 수십 초에 exit 2 로 끝난다 -- 모니터 소켓 재연결. **같은 약점으로 런을 잃은 것이 두 번째**(10-09 run 4372 · 12-25 run 4498).
2. 감시자가 rcterm 없이 남은 daq · tcb 를 300 s 뒤 pkill -> 꼬리 파일 잘림 + 보드 DRAM 미정렬 -> 다음 런 하나를 버리고 usbreset. pkill 전에 TCB 소켓으로 ENDRUN · EXIT 를 보내 정상 마감을 시도하면 이 둘을 피할 수 있다(감시자는 OnlSocket 을 이미 쓴다).
3. chainwatch `resumed` 가 감시자 DRAM 검사(부팅 뒤 300 s)보다 먼저(warmup 180 s) 나간다. DRAM 미정렬로 닫힌 런 뒤의 교체가 `rotate` 로 분류된다.
4. 수집과 Claude 세션 · 분석이 같은 cgroup -- tmux `daq` 를 별도 scope 로 띄우거나 시스템 차원 압박 감시(systemd-oomd · earlyoom, root).
5. 상한을 거는 얇은 래퍼 `scripts/memcap.sh` 를 두고 무거운 모니터링 단계가 쓰게 하기(코드 갈래).
6. runcheck 는 개수만 맞으면 '완결' 을 낸다 -- sub 629 같은 부분 PRD 를 못 잡는다(merge verdict=zombie 를 대조에 넣는 보강 후보).
- 부수 : websummary 의 `[WARN] run 4479 sub 71 · run 4481 sub 51 · 52 읽기 실패` 는 사고 전에 난 것으로 메모리 압박과 무관 -- 12-08 에 TERM 으로 마감한 런의 7,415 B 짜리 빈 끝 PRD(무해). cron 회차는 모두 돎, tmux pane 5 개 정상, dst_m2 재생성 배치(워커 BuildMonitorDst 1.3~1.8 GB RSS)와 websummary 10:27 회차는 OOM 대상이 아니었다.

**교훈.** ① 수집과 같은 cgroup 에서 상한 없이 돈 분석 계산 하나가 수집을 끊는다 -- 무거운 계산은 항상 메모리 상한 scope 안에서, 큰 런은 나눠 읽고 워커는 2 개부터, 최대 메모리를 먼저 잰다. ② rcterm 이 EXIT 없이 죽으면 daq · tcb 가 계속 받다가 pkill 로 닫혀 다음 부팅의 DRAM 이 미정렬일 수 있다 -- 감시자 DRAM 검사가 이를 잡았다. ③ 자동 알림의 분류(`resumed` · `rotate`)는 건강 검사 전에 나가므로 사건 중에는 한 번 더 읽을 것. ④ runcheck '완결' 은 개수일 뿐 -- 격리된 꼬리 앞 서브런이 부분 PRD 일 수 있다.

**남은 것.** 사용자 결정 : run 4498 을 정상 런(onlbit 1)으로 채운 것이 맞는지 · rcterm 재연결 · 감시자의 정상 마감 시도(C++ 변경 + 감시자 재기동) · 수집을 별도 scope 로 띄우거나 systemd-oomd(root). 분석 3 단계는 상한을 건 뒤 재개. dst_m2 재생성 배치와 websummary 10:27 회차는 진행 중 -- 결과는 나중에 '이어서'.

#### 11.251 ★★★ 12-25 : faultwatch 가 알람 루프의 잠금 fd 상속으로 9 시간 50 분 멈춰 있었다(수정·배포, 코드 갈래 14 회째) · 메인 검출기 분석 1 단계 마무리(DST 18 개 검증, 굿런 v1 확정, 지표를 동결 컷으로 재계산) · ★ 10~12 월 운영 판의 컷 조합 확정 · 모니터링이 분석 헤더 프로필을 읽게(코드 갈래 15 회째, 배포) · ★★ 2 단계 : 06-14 저녁 타겟 이득 +13 % 계단 (사용자 요청 12-24 · 12-25)

정본 : `/Data_ssd/LOG/harness/20261225_orchestrator_day2-facts.md`(전체 사실 정리) · `20261225_code-engineer_alarm-fd-inherit.md` · `20261225_code-reviewer_alarm-fd-inherit.md` · `20261225_code-engineer_ana-frozen-default.md` · `20261225_code-reviewer_ana-frozen-default.md` · `20261225_monitor-analyst_main-stage1-wrapup.md` · `20261225_monitor-analyst_main-stage2-calibration.md` · 메일 본문 `20261225_mail-pmt33-followup-body.txt` · 분석 자리 `/scratch/Analysis/main-v1/`(그림 `plots/stage2/` 01~14, 표 `tables/calib_*.tsv`). 수집 · 하드웨어 · 설정은 건드리지 않았다. 수치는 거기서, 추정은 '추정' 그대로.

**① DST 배치 종료 (run 4238~4246).** `batch-dst.sh` 12-24 18:51:45 시작 -> 12-25 08:18:21 끝(13 시간 27 분), 18 작업(9 런 × mode 0·2) 전부 rc=0, `logs/DONE`. 캐시 `cache/` 68,488 · `cache_m2/` 68,488 (목표 같음).

**② ★ faultwatch 가 9 시간 50 분 멈췄다 — 알람 루프가 잠금 fd 를 물려받음.**

| 시각 | 사건 |
|---|---|
| 12-24 22:40:02 | cron `scripts/faultwatch.sh` 가 run 4497 묶음 128·129 (late 4.4 % · 4.9 %) 연속 ALARM 으로 `trigger_fault` 알림. 22:40:10 메일 rc=0, 전문가 목록 + 책임자 13 주소 (`/Data/LOG/daq-notify.log`). 알람 루프 pid 2788508 기동 (22:40:03) |
| 12-24 22:50 ~ 12-25 08:30 | cron 회차 59 번이 전부 "이전 회차가 아직 돈다. 건너뛴다" (`/Data_ssd/LOG/faultwatch/faultwatch.log`, 22:50:01 … 08:30:01). 감시 공백 약 9 시간 50 분, 알림 0 |
| 12-25 00:53~01:00 | 정상 로테이션 run 4497 -> 4498 (간격 54 초), chainwatch `rotate` 책임자만 rc=0. 02:07 sheetlog 1 런 등재 A454:S454 |
| 08:22~08:24 | 점검 : `--status` 가 "★ 30 분 넘게 회차가 없다". `ls -l /proc/2788508/fd` -> `9 -> /Data_ssd/LOG/faultwatch/.lock`, `fuser -v` 가 그 bash 와 자식 `sleep 20` 을 보유자로 |
| 08:30:50 | 알람은 유지한 채 루프만 다시 띄움 : `daq-alarm.sh --silence` 뒤 곧바로 같은 사유로 `--raise` (새 루프 pid 4083257, fd 0·1·2·255 뿐). 08:31:04 잠금 보유자 없음 |
| 08:40:01~08:40:08 | faultwatch 재개 : "새 런 4498", 서브런 1~300 (묶음 0~29) 판정, WARN 대부분 · ALARM 1(묶음 22), 알림 없음 |
| 08:47:22 | 수정본 배포(③). 운영 9926047 -> 1d8b0ce |
| 08:50:01~08:50:12 | 서브런 ~473 까지 따라잡음. 06:44 무렵부터 OK 묶음 연속 -> `trigger_fault_resolved` 자동 메일 rc=0, 전문가 목록 + 책임자 (08:50:12) |
| 08:58:47 | 감시가 해소로 판정(연속 OK 13)한 뒤에도 울리던 알람을 `daq-alarm.sh --silence` 로 끔 |

원인 : `scripts/faultwatch.sh` 362~363 행의 `exec 9> "$WORK/.lock"; flock -n 9` 가 쥔 fd 9 를, 475 행의 알림 호출(`>/dev/null 2>&1`, `9>&-` 없음) -> `daq-notify.sh` 409 행 -> `daq-alarm.sh` 221 행 `setsid "$0" --params "$PARAMS" --loop >/dev/null 2>&1 &` 의 알람 루프가 그대로 물려받았다. flock 은 열린 파일 기술자에 붙으므로 루프가 살아 있는 동안 잠금이 유지된다. `faultwatch_stuck` 판정은 잠금을 얻은 뒤에만 돌아서 이 정지를 알리지 못했다. 같은 종류 : mailq-send(a524a99) · dataflow(§11.228) · tailfinish.

밤사이 PMT 33(ch13) 영향 (run 4498, faultwatch 묶음의 시간대별 평균, `groups.tsv`) :

| 시 | 묶음 | n=4,5 [Hz] | n≥7 [Hz] | early [Hz] | late [%] | ALARM | OK |
|---|---|---|---|---|---|---|---|
| 00 | 1 | 30.33 | 1.214 | 3.25 | 3.44 | 0 | 0 |
| 01 | 6 | 29.95 | 1.131 | 3.92 | 3.11 | 1 | 0 |
| 02 | 6 | 29.51 | 1.130 | 4.29 | 3.30 | 0 | 0 |
| 03 | 6 | 28.65 | 1.114 | 4.84 | 2.99 | 0 | 0 |
| 04 | 6 | 29.73 | 1.146 | 3.77 | 3.28 | 1 | 0 |
| 05 | 6 | 28.34 | 1.126 | 3.93 | 2.92 | 0 | 0 |
| 06 | 6 | 24.03 | 1.110 | 3.66 | 1.71 | 0 | 3 |
| 07 | 6 | 21.85 | 1.093 | 2.59 | 0.98 | 0 | 6 |
| 08 | 4 | 21.92 | 1.077 | 2.53 | 1.21 | 0 | 4 |

읽기 : ch13 의 잡음 성분이 12-25 06 시대에 가라앉아 07 시부터 n=4,5 율 21.9 Hz · late 1 %(12-24 오전의 정상 수준)로 돌아왔다. **케이블은 손대지 않았다.** 12-24 에도 14:13~15:53 에 가라앉았다가 16:03 에 다시 올랐으므로 재발할 수 있다(추정). 재발해 ALARM 2 묶음 연속이면 `trigger_fault`, 가라앉아 OK 2 묶음 연속이면 `trigger_fault_resolved` 가 전문가 목록에 다시 간다. ★ 12-27 정정 (§11.262) : faultwatch 지표만 돌아온 것이고 비트 꺼진 사건의 S_ADC>50 몫은 12-27 에도 33~50 % 다(§11.262 ③ 지금 상태).

**소급 판정** (12-25 10:2x, 읽기 전용) : run 4498 은 08:40 · 08:50 회차가 서브런 1~473 을 따라잡아 판정(위 표). run 4497 끝부분은 손 실행 `scripts/faultwatch.sh --run 4497 --rawdir /scratch/RAW/004497 --start '2026-12-24 00:54:04' --from 1300 --to 1439` (상태·알림 무접촉) -- 묶음 130~143 (12-24 22:33 ~ 12-25 00:53) : low 0.0000 Hz 14 묶음 전부 · n=4,5 27.9~30.6 Hz · n≥7 1.11~1.23 Hz · early 3.04~4.73 Hz · late 2.7~4.6 % · WARN 12 · ALARM 2(묶음 132 late 4.3 % · 134 late 4.6 %, 연속 아님). **결론 : 감시가 멎어 있던 22:50 ~ 08:30 의 자료에 트리거 다중도 고장의 징후(문턱 미만 n<4 사건)는 없다.** 보인 것은 PMT 33(ch13) 영향뿐이다.

**하지 않은 것** : 오케스트레이터가 `config/notify.params` 에 `faultwatch_late_frac = 0.06:0.10`(기본 0.02:0.04)을 임시로 넣으려 했으나 세션 권한 검사(감독 약화)로 거부돼 넣지 않았다. 문턱은 그대로(0.02:0.04). 문턱을 올릴지는 사용자 결정.

**③ 코드 갈래 14 회째 — 알람 루프의 fd 상속 수정 (검토 1 라운드 승인, 배포 완료).** worktree `~/DAQ/work-alarmfd`, 브랜치 `alarm-fd-inherit`. 커밋 `c21cb23`(`daq-alarm.sh` : 0·1·2·255 밖 fd 를 닫고 루프를 띄움, `--loop` 시작에서도 한 번 더) · `1d8b0ce`(`faultwatch.sh` : 알림 호출 두 곳 `9>&-`, 잠금에 막힌 채 `faultwatch_lock_stuck_min`(기본 30 분)이 지나면 `faultwatch_stuck` 한 번 -- 표식 `lock_stuck_sent`, state 는 잠금 없이 안 씀, `--status` 에 표시).
- 시험(구현자) : faultwatch 82 -> 94/0 · daq-alarm-fd(신설) 12/0 · daq-notify-queue 52 · chainwatch-runchange 56 · chainwatch-autonomy 90 · mailq-send 115 · tailfinish 68. 새 시험을 고치기 전 코드에 돌리면 faultwatch 7 건 · daq-alarm-fd 5 건 실패.
- 검토 **승인(막는 지적 없음)**. cron 환경 재실행 daq-alarm-fd 12/0 · faultwatch 94/0 · daq-notify-queue 52/0. 참고(막지 않음) : ① `--no-notify` 회차나 NOTIFY 실행 불가일 때도 표식을 만든다 ② 막힌 회차마다 /proc 전체 훑기(3.26 s)가 표식 확인보다 먼저 ③ `--status` 의 `faultwatch_lock_stuck_min` 정수 검사 없음 ④ (추정) close-on-exec 아닌 fd 255 ⑤ (추정) 같은 순간 막힌 다른 faultwatch 인스턴스가 보유자 목록에 끼일 수 있음 ⑥ 기존 시험 '런 왕복 뒤 묶음 불변' 이 옛 코드 사본에서 1 회 간헐 실패(원인 미확인).
- 점검표 : flock 을 쥐고 daq-notify 를 부르는 chainwatch · backup-sheetlog · sheetlog-auto · netsync · websummary · tailfinish 는 daq-alarm 쪽 수정 하나로 덮인다(다른 파일은 안 고침).
- 배포 : 08:47:02 work-web main ff(9926047 -> 1d8b0ce) -> 08:47:22 운영 `git pull --ff-only ~/DAQ/work-web main`. `cd / && env -i` 로 `faultwatch.sh --status` 정상, `bash -n` 통과.

**④ 메인 검출기 분석 1 단계 마무리** (monitor-analyst, 작업 자리 `/scratch/Analysis/main-v1/`, 운영 디렉터리 · `/scratch/RunSummary` 무접촉).

*④-1 새 DST 18 개 검증 — 문제 없음* (`code/DstVerify.C`, `verify/summary.tsv`). 공통 : schema 2 · thr_npe 645.143 · veto 150 µs · adc_cut 50 · n_bad 0 · n_subrun = PRD 서브런 수 · single 0 인 서브런 0 · 10 s 넘는 single 간격 0 · 빌드 로그 실패 0.

| run | 서브런 | live DST [s] | m0 single / sat / 뮤온 (백만) | m2 single / sat / 뮤온 (백만) | m2 가드 |
|---|---|---|---|---|---|
| 4238 | 11,149 | 668,884 | 60.39 / 0.72 / 529.0 | 54.98 / 0.39 / 556.9 | 5 서브런, ch2 |
| 4239 | 13,020 | 781,181 | 70.51 / 0.93 / 601.3 | 64.17 / 0.48 / 633.3 | 7,701 서브런(59 %), ch2·7 |
| 4240 | 11,437 | 686,205 | 60.27 / 0.78 / 551.4 | 54.99 / 0.44 / 578.4 | 1, ch2 |
| 4241 | 804 | 48,204 | 4.16 / 0.055 / 38.7 | 3.79 / 0.031 / 40.5 | 0 |
| 4242 | 1,586 | 95,155 | 8.17 / 0.11 / 77.4 | 7.45 / 0.062 / 80.9 | 0 |
| 4243 | 1,782 | 106,914 | 9.16 / 0.12 / 86.8 | 8.34 / 0.070 / 90.9 | 0 |
| 4244 | 15,589 | 935,333 | 80.08 / 1.07 / 736.0 | 73.02 / 0.61 / 773.8 | 1, ch16 |
| 4245 | 8,017 | 480,983 | 41.22 / 0.52 / 379.3 | 37.40 / 0.28 / 399.3 | 0 |
| 4246 | 5,104 | 306,189 | 26.24 / 0.36 / 242.1 | 23.88 / 0.20 / 254.0 | 0 |

이웃 런과 이어진다 : m2 single 율 4237 80.1 -> 4238·4239 82.2 -> 4240 80.1 -> 4241~4246 77.8~78.7 -> 4280 77.5 Hz, m2/m0 single 비 0.907~0.912. mode 2 구멍(§11.200 종류) 없음(서브런별 m2/m0 비가 중앙값 절반 아래인 서브런 0, 최저 0.817). 표본 대조 : run 4244 서브런 0~9 를 임시 폴더에서 다시 만들어 DST 같은 구간과 비교, mode 0·2 모두 Singles · Sat · Muons 항목 불일치 0.
새 DST 크기(바이트) mode 0 / mode 2 : 4238 3,462,924,230 / 3,588,707,695 · 4239 3,978,432,880 / 4,122,362,848 · 4240 3,571,601,549 / 3,695,472,364 · 4241 255,087,350 / 263,670,608 · 4242 503,061,817 / 519,448,885 · 4243 563,300,227 / 582,105,864 · 4244 4,792,275,769 / 4,965,060,999 · 4245 2,440,910,509 / 2,532,892,870 · 4246 1,551,968,709 / 1,606,472,252.

*④-2 ★ 어제 표의 지표 열은 운영 판(10 월 컷) 값이었다 -> 동결 컷 한 벌로 다시 계산.* 코드 갈래 15 의 구현자가 찾았다 : 운영 `/scratch/RunSummary/metrics_summary.tsv` 의 163 행(run 4280~4477, 10-19 `--force` 재계산분)은 n-Gd dt_min = 2 µs 인데 동결본(8b15280)은 `SetChannel(CH_NGD)` 에서 DT_MIN_US = 1.0. 운영 `pair_summary.tsv` 는 4237~4364 가 dt_min 1, 4365~4379 가 2. ojk 작업 트리가 10 월 초부터 커밋하지 않은 수정을 갖고 있었던 것으로 보인다(추정). DST 는 영향 없음(동결본과 운영본 항목 단위 일치). 분석자가 DST 있는 M4 런 89 개 전부를 작업 자리에서 동결 컷으로 다시 계산(`metrics_summary.tsv` 178 행, dst_m2). 쓴 컷 : prompt 1.2~12 MeV 공통 · n-Gd delayed 6~10 MeV · dt 1~100 µs · 우발 off-window 1000 µs · multiplicity 200/400 µs · n-H delayed 1.87~2.59 MeV · dt 2~400 µs · multiplicity 600/1000 µs. 운영 값은 비교용으로 `m4_runs.tsv` 의 op_* 열, 런별 차이 `tables/metrics_ws_vs_op.tsv`. 공통 79 런 합 (동결 − 운영) : n-Gd paired +1,467 · ibd +182 · acci 0 / n-H paired +473 · ibd +167 · acci +47. 런 하나에서 n-Gd ibd 0~+9 (전부 0 이상). 굿런 중 운영 행이 있는 62 런 : n-Gd ibd 3,928 대 3,757 (+171).

*④-3 run_summary 다시 냄* (`runsum/merged_run_summary.tsv`, 워커 2, 47 분) : 4240 서브런 9,204 -> 11,437, live 552,242 -> 686,205 s (DST 와 일치). 4241~4246 새 행, live 가 DST 와 0.1 s 안.

*④-4 굿런 v1 확정 — 72 런 109.83 일* (4238~4246 전부 GOOD, 생성기 `code/make_goodruns.py`). 데드타임 보정 라이브 = live × exp(−R_μ × 150 µs), R_μ = T_Muons / live_s (모드별).

| 구간 | 런 | live [일] | 보정 m0 [일] | 보정 m2 [일] | n-Gd ibd / acci | n-Gd 순 [/일, m2 보정 기준] |
|---|---|---|---|---|---|---|
| T1 | 40 | 80.10 | 71.17 | 70.65 | 5,514 / 1,228 | 60.66 |
| T4 | 3 | 3.00 | 2.64 | 2.63 | 200 / 43 | 59.78 |
| T5 | 25 | 24.31 | 23.89 | 23.82 | 1,925 / 507 | 59.54 |
| T6 | 4 | 2.43 | 2.32 | 2.32 | 204 / 50 | 66.46 |
| 합 | 72 | 109.83 | 100.01 | 99.41 | 7,843 / 1,828 | 60.51 |

월별(live / 보정 m0 / 보정 m2, 일) : 06월 16.00 / 14.19 / 14.02 · 07월 28.33 / 25.17 / 25.02 · 08월 27.77 / 24.66 / 24.51 · 09월 27.32 / 25.82 / 25.72 · 10월 10.41 / 10.17 / 10.14. 어제(109.84 일)와 달라진 것 : 9 런의 live 를 DB tfadc 에서 DST live 로(합 −332 s), DST 대기 9 런 47.56 일 -> 0, 지표 열은 운영 판 -> 동결 판.

*④-5 가드 채널* (`tables/m2_guard_channels.tsv`, T_Info 비트마스크를 채널로 풂) : 4237 = ch 2·3·7·13·16·20 · 4280~4307 = ch29 (4288 은 ch2·29) · 새 런은 ④-1 표. 가드 표기는 가드가 채널을 뺀 28 런 전부 'GOOD + note(m2 가드 : 서브런 수·채널)' 로 통일(굿런 목록 불변, 남은 CAUTION 4 런은 DB 미마감 4291 · 4293 · 4318 · 4372, 그 stime/etime 은 run_summary epoch 로 채움).

*④-6 분석자가 짚은 것* : 4313~4346(4345 제외)의 dst_m2 는 가드 도입 전 판(adc_excl_subruns = −1, m2/m0 single 비 0.91~0.93 이라 손실 징후 없음) -> 작업 자리 `rebuild-m2/` 에서 지금 코드로 다시 만드는 배치 진행 중(⑦). mode 2 single 최대 간격 1.5~5.5 s(mode 0 은 0.2 s) = veto 한 채널(4239 sub 8916 은 ch2, 4244 sub 12885 는 ch0)의 S_ADC 기준선이 약 4 s 컷 위로 올라가 그동안 타겟 사건이 전부 mode 2 '뮤온' 이 됨, 크기는 런 시간의 0.14~2.2×10⁻⁴, mode 0 은 0.

**⑤ ★ 10~12 월 운영 판의 컷 조합 확정** (코드 갈래 15 의 구현자, 재현으로).
- **운영 판 = 동결본 8b15280 에서 두 줄만 바뀐 것** : `S1_E_MAX_MEV` 12 -> 10(prompt 상한) · n-Gd `DT_MIN_US` 1 -> 2. 교정 상수(`_CAL_P0/_CAL_P1`)는 동결본 그대로.
- 재현 : 변형마다 metrics(dst_m2, 운영 monitorcuts)를 돌려 운영 `metrics_summary.tsv` 와 모든 열을 문자열로 대조. 표본 9 런 18 행(4290 4305 4334 4346 4360 4370 4376 4379 4477) 중 전 열 일치 -- 동결본 그대로 1 · + DT_MIN 2 만 3 · **+ DT_MIN 2 + S1_E_MAX 10 은 18** · 거기에 새 교정 상수까지 5. 그 조합으로 운영 표 전체(163 런 × 2 채널 = 326 행, run 4280~4477)를 다시 내 **326/326 전 열 일치**.
- legacy `pair_summary` : 그 조합으로 낸 4373 · 4376 · 4379 -> 6/6 일치, 동결본으로 낸 4285 · 4300 · 4334 -> 6/6 일치(같은 런을 그 조합으로 내면 1/6). 즉 pair 4237~4364 = 동결본, 4365~4379 = 운영 판. 판은 10 월 초에 한 번 바뀌었고 중간 판 흔적 없음. `rate_trend.tsv` 는 그 조합으로 다시 내면 158 줄 동일.
- daily : 헤더 때문에 생기는 차이는 0. 다만 12-08 15:54 run-summary 가 빛샘 런 5 개(4408 4414 4417 4421 4422)를 되메웠고 4474 행이 재병합 뒤 다시 쓰여, 현재 입력으로 돌리면 수치가 조금 달라진다(12-08 당시 런 집합이면 228/232 줄 동일, 남은 4 줄은 12-04 · 12-05 의 4474 날 경계 라이브타임).
- 운영 행에 기록된 컷 열 : n-Gd (metrics 163 행 · pair 4365~4379) dt_min 2 · dt_max 100 · dt_acci 1000 · s2 6~10 · iso 200/400 / n-Gd (pair 4237~4364) dt_min 1 / n-H 전부 dt 2~400 · s2 1.87~2.59 · iso 600/1000. **prompt(S1) 창은 행에 기록되지 않는다** -- S1_E_MAX 변경이 표에서 안 보였던 이유. 운영 DST 의 `T_Info.thr_npe` 는 dst · dst_m2 모두 645.143(4290~4477 확인, 4474~4477 은 12-06~12-08 빌드; 새 교정이었다면 642.739).
- 덤 : §11.222 부터 남아 있던 monitor-daily 의 `[FN] 줄` 실패 1 건의 원인이 이 S1_E_MAX 10 이었다.
- 뜻 : (1) 운영(websummary)은 ops 프로필로 되살리면 12-08 이전과 같은 컷이 된다. (2) 사용자가 12-24 에 기준선으로 정한 '동결본(8b15280)' 은 9 월 판이고, 10~12 월 운영 표의 컷과는 prompt 상한(12 대 10 MeV)과 n-Gd dt 하한(1 대 2 µs)이 다르다 -- **메인 분석의 쌍 선택 컷을 어느 쪽으로 할지는 5 단계에서 사용자 결정.**

**⑥ 코드 갈래 15 회째 — 모니터링이 분석 헤더 프로필을 읽게 (검토 2 라운드 승인, 배포 완료, d7944c0).**
- 헤더 자리(오케스트레이터가 만듦, 읽기 전용) : `/home/frontend/DAQ/ana-frozen/essential-8b15280/essential/`(frozen = 9 월 동결본, 9 파일 + `MD5SUMS` · `PROVENANCE.txt`, `/scratch/Analysis/main-v1/frozen/essential-8b15280/essential/` 와 md5 9 개 일치) · `essential-8b15280-ops/essential`(ops = 10~12 월 운영 판, ⑤ 의 두 줄만 다름). ojk 헤더 파일은 git 저장소에 넣지 않았다 -- 저장소에는 md5 목록 `tools/monitor/ana-header.md5` 와 만드는 스크립트 `tools/monitor/ana-header-mkops.sh` 만 있다.
- worktree `~/DAQ/work-anafrozen`, 브랜치 `ana-frozen-default`. 1 라운드 커밋 `7af2374`(`tools/monitor/ana-header.sh` 의 `rene_ana_guard` · `rene_ana_build`, `ana-header.md5`, 생성 헤더 `ReneAnaPaths.gen.h` 를 `__has_include` 로, 래퍼 6 개 dst-build · metrics · daily · ibd-summary · rate-trend · psd-source-scan) · `a903612`(시험 40) · `fb8d62a`(docs). 구현자 실측 : 환경변수 RENE_ANA_HELPERS · RENE_COND 는 그동안 매크로까지 전달되지 않았다(#ifndef 기본값뿐, rate-trend · ibd-summary 는 파일 존재만 확인). 이제 우선순위 RENE_ANA_HELPERS/RENE_COND > RENE_ANA_DIR > 프로필, 우회 RENE_ANA_ALLOW_OTHER=1.
- 검토 1 라운드 **고치면 승인.** 막는 것 B1 : 생성 헤더 · .so · .anaid 가 저장소 폴더에 한 벌뿐이라 환경(헤더 판)이 다른 두 실행이 겹치면 기준 환경이 다른 판의 컷으로 컴파일된다(경합 1 재현, 경합 2 는 stamp 가 잘못 남아 다음 판 변경 때까지 지속 -- 재현). 참고 R1(주석·README 문구) · R2(psd-scan.sh 가 가드 밖) · R3(flock 시간제한 없음) · R4(PathCondition.h md5 미대조) · R5(매핑 중 .so 재빌드, 추정) · R6(`--show` · `--verify` 는 가드 밖, 적절).
- 수정(`0c986fd` · `9541f89` · `d8c7b13` · `ff92a73`) : 판마다 따로인 빌드 자리 `tools/monitor/.aclic/<id>/`(생성 헤더 내용 md5 앞 12 자가 id, 그 안에 `ReneAnaId.gen.h` 와 ACLiC 산출물), `rene_ana_build` 가 그 자리 `.lock` 을 `flock -w` 로 잡고 컴파일, `rene_ana_root` 가 실행, `.anaid` stamp 와 강제 재빌드 폐지, 잠금 시간제한 `RENE_ANA_LOCK_WAIT` 기본 1800 s(넘으면 rc 75), PathCondition.h md5 등록, `RENE_ANA_PROFILE=frozen`, PSD 매크로의 가드·빌드를 병렬 스캔 앞으로. 프로필 ops(cond 2cba2a1a…) · frozen(cond 5658ecff…) 은 `ana-header.md5` 에 등록, 래퍼 기본은 ops. `ana-header-mkops.sh` 가 ops 폴더를 동결본에서 만든다.
- 시험(구현자) 전(main 9926047) -> 후 : monitor-ana-header 신설 -> 63/63 (40 -> 50 -> 63) · monitor-bg 실패 -> 13/13 · monitor-daily 실패 -> 43/43 · monitor-muons 실패 -> 6/6 · monitor-pairing 실패 -> 4/4 · monitor-typetrend SKIP -> 통과 · metrics-stale 0/4 -> 4/4 · monitor-metrics 컴파일 실패 -> 통과(ops 판, run 4379 `[VERIFY] 공통 2 행, 불일치 0`) · websummary 23/23 · html 10 · publish 13 · runclass 6 · trend-xmin 14 · bgtrend 4 · veto 14 · monitor-dst SKIP(run 4220 PRD 없음). 실자료 : run 4334(32 서브런)를 임시 OUT 으로 다시 만들어 운영 DST 와 DstCmp.C 대조 -- mode 0 single 171,247 · T_Sat 2,406 · T_Muons 1,406,546 / mode 2 156,676 · 1,438 · 1,477,382, 항목 불일치 0, cron 환경 metrics rc 0.
- **2 라운드 검토 승인(막는 것 없음).** 실물 ROOT 로 경합 1 · 2 재실행 -- 판이 다른 두 실행이 겹쳐도 frozen 은 12.0/1.0, ops 는 10.0/2.0 으로 각자 자기 값. 같은 판 병렬 빌드 4 개는 컴파일 한 번. 컴파일 실패 뒤 낡은 .so 로 통과하지 않음. 잠금 시간제한 rc 75. mkops 폴더는 동결본과 `AnalysisCondition.h` 두 줄(74 행 S1_E_MAX_MEV 12->10, 125 행 CH_NGD 의 DT_MIN_US 1->2)만 다름. 임시 OUT 재현 : run 4379 metrics(ops)가 운영 두 행과 전 열 일치, frozen 이면 n-Gd n_ibd 169 -> 180 · n-H 31471 -> 31473. 참고 P1 배포 순서(ops 폴더를 먼저 만들 것 -- 지켰다) · P2 시험용 `/tmp/rene-ana-ops-<uid>` 가 tmpfiles 10 일 정리로 비면 ROOT 시험이 조용히 SKIP 될 수 있음(추정) · P3 탐침 매크로의 로컬 include 변경 때 재빌드 안 됨(미해명, 실제 매크로에선 미재현) · P4 `RENE_ANA_PROFILE=bogus` 의 메시지 순서. 못 가린 것 : 새 시험 [7] 이 고치기 전 코드에서 실패하는지(옛 라이브러리는 가드에서 먼저 실패) -- 실물 재현으로 대신.
- **배포 (12-25 10:15~10:16, 오케스트레이터)** : work-web main 에 `--no-ff` 머지 **d7944c0**(1d8b0ce 위) -> 10:15:44 `tools/monitor/ana-header-mkops.sh` 로 ops 폴더 생성(읽기 전용; `diff -r` 가 위 두 줄만; md5 helpers 2ff6e8dc… · cond 2cba2a1a… · vars f427142a… · path 61a48532… = `ana-header.md5` 의 ops 등록값) -> 10:16:10 운영 `git pull --ff-only ~/DAQ/work-web main`(운영 d7944c0). `cd / && env -i` 가드 : `분석 헤더 : …/essential-8b15280-ops/essential  [ops] … 빌드 8a7050265689`, rc 0. `dst-build.sh --list 4478 --dry-run` 정상. websummary `--status` : last_run 4477, 새 완결 런 20 개(4478~4497) 대기, 다음은 run 4498 에서 막힘. 배포 전 websummary 는 매시 dst-build 단계 exit 1(분석 트리 이름 변경, §11.247)이었다.
- frozen 으로 돌리는 법 `RENE_ANA_PROFILE=frozen <래퍼>`, 다른 판 `RENE_ANA_DIR=<폴더> RENE_ANA_ALLOW_OTHER=1`. 한계 : ops 는 결과로 확정한 재구성이지 원래 파일을 본 것이 아니다. PSD 분석(PsdAnalyze)이 그때 어느 판이었는지는 재지 않았다.

**⑦ ★★ 메인 분석 2 단계(검출기 응답 교정) — 06-14 저녁 타겟 이득 +13 % 계단** (monitor-analyst, 12-25 09:2x ~ 10:0x. 그림 `plots/stage2/` 01~14, 표 `tables/calib_*.tsv`, 코드 `code/stage2/`).
- **계단** : Cf252 run 4232(06-14 15:54~18:35) n-H 1311.8 · n-Gd 4461.5 NPE -> Cf252 run 4234(06-14 19:41~20:41) n-H 1481.2 · n-Gd 5053.9 NPE. 비 1.129 / 1.133(에너지 무관). AmBe 4224(06-11) n-H 1312.0 · n-Gd 4359.7. M4 첫 주(W25) n-Gd 5042.1 · n-H(뮤온 뒤) 1486.6 -- 계단 뒤 상태 그대로. 뮤온 봉우리 4224 16,062 · 4232 16,561 · 4237 첫 시간 20,976 NPE(4234 는 적합 실패).
- 오케스트레이터 확인 : 선원 위치는 rundesc 상 4221~4234 전부 'center point (=350 mm)'. 런 로그 시트(사본 `/Data_ssd/LOG/sheetledger/Y2026B.tsv`, 남이 적은 행)의 'Time after HV ON' 열이 run 4230 2h · 4231 22h · 4232 46h · **4234 1m**(Data issue 'Crashed') · 4237 1m -> 06-14 18:35~19:41 사이에 HV 를 내렸다 올렸다. HV 설정값은 시트·rundesc 모두 1680 / 1642 V(실제로 바뀌었는지 미확인). 그 앞의 HV 재인가(06-12 17 시 무렵) 전후로는 이득이 같았다(4224 1312.0 대 4232 1311.8). **원인 미확인 -- 사용자에게 물어 둠.** ★ 12-27 정정 (§11.262) : "06-14 18:35~19:41 사이에 HV 를 내렸다 올렸다" 는 그대로 맞다. 더할 것 : 14:36~16:13 의 두 일그러짐 구간은 HV 를 내리지 않은 채(시트 Time after HV ON 4231 22h · 4232 46h) 난 것이다 -- HV 만이 아니라 신호 경로 쪽에서 일어난 일이다(§11.262 ②).
- **동결 환산(MeVToNpe, P0 894.243 · P1 0.32298 · P2 1.375 · P3 0.0101)은 선원 런 상태에서만 맞다** : AmBe 4224 n-H 2.219 MeV(참값 2.223), Ge68 4228 1.004 MeV(1.022), n-Gd 7.20(AmBe) · 7.37(Cf 4232) MeV. 헤더 주석의 n-H 2.230 은 재현, n-Gd 8.567 은 재현 안 됨(4221 PRD 가 /scratch 에 없어 직접 확인 못 함).
- **M4 는 시작부터 같은 선이 +12~13 % 높게 읽힌다** : n-H 2.49 MeV, n-Gd 8.33 MeV(W25) -> 9.04 MeV(W40/41, 9-28~10-11).
- **M4 안의 상대 스케일**(single 1.3~3.5 MeV 모양 맞춤, 기준 run 4288, 24 h 묶음 123 개) : 06-15 1.0185 -> 06-21 1.0108 -> 08-12 1.0015 -> 08-15 0.998~1.000 -> 08-21 1.0145 -> 08-25 1.0322 -> 09-08 1.0513 -> 09-12(T4) 1.0340 -> 09-16(T5) 1.029 -> 10-01 1.0593 -> 10-11(T6) 1.0673. 범위 약 7 %. 8-26 전원 재투입 · 9-01 HV 사고 자리에 계단 없음(상승은 08-20 무렵부터 매끄럽게). 기준 창·런을 바꾸면 차이 ≤ 0.4 %(창 1.3~6 MeV 면 최대 1.45 %). n-Gd 봉우리(T_Sat 뒤 10~150 µs) : W25~W33 4913~4997 NPE -> W36 5250 -> W41 5372 NPE(8 월 -> 10 월 +8.9 %, single 은 +6.2 %).
- 분해능 σ/μ : 선원 n-H 5.0~5.6 % · n-Gd 4.0~4.6 %, M4 n-Gd 주별 W25~W34 4.4~6.2 % · W35~W41 3.9~7.9 %.
- PMT 균형 q0/(q0+q1)(1.5~3 MeV, PRD 표본, 점 오차 ±0.002) : 06-23 0.4766 -> 08-15 0.4734 -> 08-29 0.4686 -> 09-06 0.4645 -> T5 0.463~0.470 -> 10-09 0.4651(q1/q0 1.098 -> 1.150, +4.7 %).
- 문턱 근처 : 문턱 없는 스펙트럼의 최댓값 265~365 NPE(하드웨어 FADC THR 80 의 켜짐)로 single 문턱 645 NPE 보다 훨씬 아래. N(500~645)/N(645~900) = 0.63~0.67, 문턱 구간에 따른 경향 없음.
- **창 수용률**(M4 스펙트럼을 pe -> pe(1+δ) 로 늘렸을 때의 수 비) :

| 창 | δ −0.13 | −0.04 | −0.01 | +0.01 | +0.04 | +0.064 |
|---|---|---|---|---|---|---|
| prompt 1.2~12 MeV | 0.868 | 0.961 | 0.990 | 1.010 | 1.040 | 1.066 |
| prompt 3~7 MeV | 0.471 | 0.808 | 0.950 | 1.051 | 1.211 | 1.340 |
| delayed n-Gd 6~10 MeV | 0.828 | 0.960 | 0.992 | 1.009 | 1.024 | 1.025 |
| delayed n-H 1.87~2.59 MeV | 1.277 | 1.158 | 1.044 | 0.955 | 0.821 | 0.716 |

  M4 의 n-H 봉우리(1480~1570 NPE)가 n-H 창 상한(2.59 MeV = 1546 NPE)에 걸쳐 있다(오케스트레이터가 그림 11 로 확인 : 선원 런 봉우리는 ~1310 NPE 로 창 안, 4234 와 M4 는 ~1480~1500 NPE 로 창 상한 위에 걸침). **1 단계의 n-H 지표에는 시간에 따른 수용률 변화가 들어 있다.**
- 새 헤더(P0 903.445 · P1 0.329735)는 같은 곡선을 다시 적합한 것 : 창 경계 NPE 차이 1.2 MeV −0.37 % · 1.87 MeV −0.11 % · 3 MeV 이상 ≤ 0.02 %, 봉우리 읽기 차이 ≤ 0.4 %. 이득 계단·드리프트는 어느 헤더로도 안 풀린다.
- **분석자 권고 : 시간 의존 보정이 필요.** `tables/calib_correction.tsv`(측정 NPE × c = 선원 Cf 4232 틀) : k0 = 1.1301(AmBe 기준 1.157) · c_low(single 스케일 기반) 0.844~0.902 · c_high(n-Gd 기반) 0.831~0.908 · 둘의 차이 0.4~4.5 %(중앙값 2.1 %) · 기준 창·런 ±0.4 % · Cf 대 AmBe 2.3 %. 창은 보정한 틀에서 다시 정해야 한다.
- 하지 않은 것 : 4221 직접 확인 · Cf 4230 · AmBe 4223(중단) · 저에너지 선원(Cs137 · Zn65 · Co60, khu 에서 안 받아 옴) · 온도 기록 대조 · M4 n-H 의 깨끗한 시간 추이.
- **진행 중 (2b)** : 계단 전후 · 4237 첫 48 시간 · n-H/n-Gd 의 에너지 의존 · 하루 단위 이득 인자 g(t) 확정과 닫힘 시험 · 보정 틀의 문턱/창 수용률 · 지표 세 가지 비교 · 뮤온 문턱 영향. 보고서 예정 `/Data_ssd/LOG/harness/20261225_monitor-analyst_main-stage2b-gain-correction.md`. 가드 이전 판 dst_m2 23 런(4313~4346 중)의 `rebuild-m2/` 재생성 배치는 09:25 시작(약 28,000 서브런, 10:10 에 5,131); 완료 뒤 `code/after-rebuild-m2.sh` 가 운영본과 대조(`logs/rebuild-m2-cmp.txt`) · 링크 교체 · 표 갱신, 표식 `logs/SWAP_M2_DONE`. 결과는 이 절에 '이어서' 로 덧붙인다.

**⑧ 정정 · 메일.**
- 정정 : §11.250 의 PMT 33 메일 '수신 15 주소' 는 **13 주소**다(책임자 1 + 전문가 12; `send_mail.py --dry-run` 과 12-24 22:40 · 12-25 08:50 자동 메일의 수신자 13 명으로 확인). 오케스트레이터가 세션에서 '건너뛴 회차 58 개' 라고 한 것은 59 개.
- 메일 : 정책(문제·복구 -> 전문가 목록 + 책임자)대로 한 통 -- 12-24 22:40 자동 알림과 12-25 08:50 자동 '해소' 는 같은 PMT 33 접촉 문제의 켜짐·꺼짐, 케이블 미조치, 재발 가능, 감시 9 시간 50 분 공백과 수리, 수집은 영향 없음. 본문 `/Data_ssd/LOG/harness/20261225_mail-pmt33-followup-body.txt`(12-25 10:22:19 `send_mail.py --to both` rc=0, `--dry-run` 으로 수신자 13 주소 확인 뒤 한 번만 발송).
- websummary : 코드 갈래 15 배포 뒤 10:27 cron 회차부터 밀린 20 런(4478~4497)을 처리하기 시작한다(오래 걸림, 결과는 나중에 '이어서'). 배포 직전 09:27 회차는 dst-build exit 1 로 책임자에게 `websummary` 알림 1 통(`/Data/LOG/daq-notify.log`).

**교훈.**
① flock 을 쥔 스크립트가 알람·메일 같은 장수 자식을 띄우면 그 자식이 잠금 fd 를 물려받아 다음 회차를 영원히 막는다 -- `9>&-` 는 호출하는 쪽에서도, 장수 자식을 띄우는 쪽(daq-alarm)에서도 닫는다. 감시가 멎은 것을 알릴 장치(`faultwatch_stuck`)가 잠금 뒤에만 있으면 잠금이 막을 때 아무도 모른다 -- 잠금에 막힌 채 시간이 지나는 것 자체를 따로 센다(`lock_stuck`). 이번에 잡은 것은 `--status` 의 "30 분 넘게 회차가 없다" 줄이다.
② 같은 환경변수가 이름만 있고 실제로 전달되지 않을 수 있다(RENE_ANA_HELPERS · RENE_COND 가 그랬다) -- 설정이 먹는지는 실물 산출(생성 헤더)로 확인한다.
③ 컴파일 산출물을 저장소 폴더에 한 벌만 두면 환경이 다른 두 실행이 서로의 컷으로 컴파일된다 -- 판(내용 md5)마다 따로인 빌드 자리와 flock 으로. 검토가 경합을 실물 ROOT 로 재현해 잡았다.
④ 운영 표의 컷 조합을 '기억' 으로 믿지 말고 재현으로 확정한다 -- 이번에 표 326 행을 전 열 대조하자 헤더 두 줄이라는 사실이 나왔다. 행에 기록되지 않은 컷(prompt 창)은 변경이 표에서 안 보인다.
⑤ 선원 런으로 맞춘 에너지 눈금은 물리 런에 그대로 쓰면 12~13 % 어긋난다(06-14 저녁 이득 계단). M4 의 에너지 값(MeV)은 보정 전에는 눈금이 높게 읽힌 값이다.

**남은 것.** 사용자 결정 대기 ① faultwatch late 문턱을 케이블 재체결 전까지 올릴지(지금 0.02:0.04 그대로) ② 06-14 18:35~19:41 에 타겟 PMT HV 설정이나 케이블을 바꿨는지 ③ 메인 분석의 쌍 선택 컷(동결본 12 MeV · 1 µs 대 10 월 운영 판 10 MeV · 2 µs, 5 단계에서) ④ 시간 의존 이득 보정을 기준선으로 채택할지(기본안 채택, '보정 없음' 은 변형) ⑤ ojk 의 헤더 파일 자체를 git 에 넣을지 ⑥ PMT 33 케이블 재체결(현장) ⑦ `git -C ~/DAQ/work-web push origin main`. 진행 중 : 분석 2b · dst_m2 재생성 · websummary 20 런 처리. 4474 DST/metrics 재계산(ops 프로필로 풀림) · legacy 4364 이전 판(동결) 경계는 §6.

**이어서 (12-25 11:0x) -- 2 단계 후속(2b) : 이득 보정 확정 · 닫힘 시험 · 지표 세 변형.** 정본 `/Data_ssd/LOG/harness/20261225_monitor-analyst_main-stage2b-gain-correction.md` · 사실 정리 11 절. 그림 `/scratch/Analysis/main-v1/plots/stage2/` 15~23, 표 `tables/calib_{step_pmt,slice_4237_48h,slice_4237_2h,gain_daily,closure,window_candidates,shower_frac,metrics_variants}.tsv`, 변형 코드 `code-gain/`(동결 사본 · 운영 코드는 그대로).
- **계단은 PMT A(ch0) 만이다.** 분석자 확정 문장 : "PMT A 만 약 +31~37 %(대표 +35 %), PMT B 거의 그대로(−4~+1 %), 합 +12~13 %". 근거 -- 단일 PMT 전하 스펙트럼을 같은 Cf 선원 스펙트럼끼리 모양 맞춤하면 Cf 4232 끝 대비 Cf 4234 처음 PMT A 1.354 · PMT B 1.006 · 합 1.123(4231 끝 1.007 · 1.002 · 1.004), 균형 q0/(q0+q1) 0.4094 -> 0.5117(A/B 비 변화 ×1.425), 단일 PMT 스펙트럼 맞춤 ×1.346, 합의 눈금 1.123~1.133 이 가장 단단하다. n-H 1311.8 -> 1481.2 · n-Gd 4461.5 -> 5053.9 NPE. 뮤온 봉우리(약 23k NPE 에서 포화로 잘림)는 이득 지표로 못 쓴다. **HV 설정값은 시트 · rundesc 모두 1680 / 1642 V 그대로이고, 환산 +57~86 V 는 추정(PMT 이득 ∝ V^k, k≈7 가정, PMT 모델 미확인)이다.** 06-14 18:35~19:41 에 HV 를 내렸다 올렸다는 것까지만 확인(시트 'Time after HV ON' 4234 1m). 물리 런 직전 두 PMT 이득을 맞추려고 PMT A 쪽을 올렸을 가능성은 오케스트레이터 해석 -- 사용자 확인 대기.
- run 4237 처음 48 시간 : single 스케일 0~1 h 1.0225 · 1~2 h 1.0205, 그 뒤 1.015~1.021(통계 ±0.0012), 06-20 12~18 시 −0.4~0.8 % 계단(런 경계 아님, 원인 미상).
- **드리프트는 에너지에 따라 다르다**(T_Sat 뒤 10~150 µs 표본, 주별) : W26~W33 n-Gd/W25 0.983~0.998 · n-H 0.971~0.988 / W35 · W36 n-Gd 1.041 · 1.051 · n-H 1.019 · 1.013 / W39~W41 n-Gd 1.055~1.075 · n-H 1.012~1.049. n-H 는 single 스케일을 ±1.5 % 안에서 따라가고(W37 만 +3.6 %) n-Gd 는 8 월 말부터 2~4 % 더 오른다 -- 8 월 -> 10 월 'n-Gd +8.9 % 대 single +6.2 %' 는 실제 비선형.
- **보정 모형 g(t,E)** `tables/calib_gain_daily.tsv` : 측정 NPE 를 g 로 나누면 기준 틀(Cf 4232) NPE. g_low = 1.1291 · s/s_W25 · g_high = 1.1328 · s/s_W25 · ρ(t), 두 점(n-H · n-Gd) 사이는 pe 에 대해 선형. 범위 g_low 1.1075~1.1843 · g_high 1.1140~1.2223 · ρ 1.000~1.037. 불확도(1σ) : single 스케일 통계 0.03 % · 기준 창·런 선택 0.4 % · ρ 0.25~0.45 % · 기준 틀 Cf 대 AmBe n-Gd 2.3 % · 표본 차 n-H 3 % · n-Gd 1 % · 2.2~8 MeV 사이 보간은 시험 못 함.
- **닫힘 시험** `calib_closure.tsv` : n-H 주별 잔차 RMS 0.75 %(W37 제외, 범위 −1.37~+1.06 %), n-H 절대값은 Cf 대비 +2.7 %. n-Gd 같은 표본 잔차 0.26 % 는 독립 시험이 아님(ρ 를 같은 표본에서 만듦). 독립인 상관 쌍 n-Gd 는 W25 −0.2 % · W33 −0.1 % · W40/41 +1.2 %. 계통오차로 둘 값 : 시간 평평함 n-H 0.8 % · n-Gd 1.2 % / 절대값 n-H 3 % · n-Gd 2.3 %.
- **보정 틀의 문턱과 창** : single 문턱 보정 틀 1.2 MeV 는 측정 NPE 714~764 로 DST 문턱 645 위 -> DST 재생성 불필요. delayed 창 수용률(선원 쌍 delayed 기준, 상대 비교용, `calib_window_candidates.tsv`) -- n-H 명목 1.87~2.59 MeV : Cf 4232 0.771 · AmBe 4224 0.809, 명목을 측정 틀 그대로 쓰면 06 월 0.623/0.644 -> 10 월 0.459/0.468(06 -> 10 월 사이 n-H 수용률 26 % 감소) / ±2σ 2.01~2.43 0.634 · 0.667 / ±3σ 1.91~2.53 0.736 · 0.776. n-Gd 명목 6~10 0.798 · 0.775(측정 틀 그대로 06 -> 10 월 0.896 -> 0.919) / ±3σ 6.48~8.26 0.682 · 0.667 / −5σ/+3σ 5.89~8.26 0.790 · 0.795. 창은 확정하지 않음(후보).
- **지표 세 변형**(굿런 72, (ibd − acci) / 데드타임 보정 라이브 [/일]) :

| 변형 | n-Gd 전체 | T1 / T4 / T5 / T6 | 월별 n-Gd (06 -> 10) | n-H 전체 (T1 / T5) |
|---|---|---|---|---|
| ① 동결 그대로 | 60.51 ± 0.99 | 60.7 / 59.8 / 59.5 / 66.5 | 67.9 · 58.4 · 59.9 · 59.4 · 59.9 | 3057 (3261 / 2445) |
| ② 보정 + 명목 창 | 49.26 ± 0.81 | 50.3 / 47.2 / 46.3 / 50.1 | 55.4 · 48.5 · 51.1 · 46.0 · 46.5 | 2509 (2707 / 1939) |
| ③ 보정 + 다시 잡은 창 | 47.56 ± 0.79 | 48.6 / 44.9 / 44.3 / 51.4 | 52.8 · 47.2 · 49.4 · 44.7 · 44.3 | 2221 (2375 / 1790) |

  ③ 의 창 n-Gd 5.888~8.259 · n-H 1.909~2.533 MeV. 평평함(24 h 이상 런의 런별 율 χ²/ndf) n-Gd 36.0 · 42.1 · 40.6 / 34(셋 다 포아송 수준) · n-H 137.6 · 155.6 · 119.3 / 34. **판정 : 보정해도 더 평평해지지 않았다.** n-Gd 는 처음부터 통계 안, n-H 의 T1 대 T5 차이는 보정과 무관하게 남는다(veto 정의 탓으로 본다 -- 추정, 3 단계). 보정하면 후보율이 −19 % 바뀌고 우발 배경은 1828 -> 755 로 준다.
- **샤워링 뮤온 문턱 문제(3 단계로)** `calib_shower_frac.tsv`, 그림 21 : 문턱 20000 NPE 가 포화된 뮤온 봉우리(20.2~21.0k, 포화 끝 약 23k) 바로 아래에 걸쳐 있다. 지금 그대로 세면 샤워링 율 0.49~0.89 Hz, 문턱을 이득 보정하면(20000 × g_high = 22.3~24.4k) 포화 끝을 넘어 0.002~0.106 Hz 로 무너진다 -> 지금의 '샤워링' 은 에너지 의미 없이 이득과 포화에 매달린 양, **Li/He · 샤워 veto 는 다시 정의해야 한다.** pe > 3000 율(1.06~1.74 Hz)은 보정해도 약 2 % 만 바뀐다.
- dst_m2 재생성 배치(가드 이전 판 23 런) : 11:03 현재 13 런 완료, 표식 `logs/REBUILD_M2_DONE` · `logs/SWAP_M2_DONE` 아직 없음. 링크가 바뀌면 그 23 런은 변형 ②·③ 을 다시 돌려야 한다(`code-gain/run-variants.sh`).
- websummary(12 절) : 10:27:02 cron 회차 run-summary OK -> dst-build 진행 중, `/scratch/RunSummary/dst/` 에 DST_004478~004492 가 약 3 분에 하나씩 생김(11:05 에 4492, 끝 줄 [DONE]/[FAIL] 은 아직 없음). 11:22:35 dst-build OK · dst-build-m2 진행 중(OOM 사건 당시 확인). 결과는 나중에 '이어서'.

★ 12-26 정정 (§11.259) : 위 'PMT A 만 약 +31~37 %' 계단은 PMT A(FADC ch0) 채널 파형 일그러짐이 시작된 시각(run 4234, 06-14 19:41)과 같다 — DAQ 설정 사본은 4232 · 4233 · 4234 에서 같고 런 시작 pedestal 도 같다. HV 이득 변화가 아니라 신호 경로 변화일 수 있다(추정).

**이어서 (12-25 13:4x) -- websummary 첫 복구 회차 종료 · dst_m2 23 런 재생성 종료와 대조.** 정본 `/Data_ssd/LOG/harness/20261225_orchestrator_day2-facts.md` 12.1 · 14 절, 원천 `/Data_ssd/LOG/websummary.log` · `/scratch/Analysis/main-v1/logs/rebuild-m2-cmp.txt`. 읽기 전용 확인.
(가) websummary : 10:27:02 cron 회차가 13:38:57 `[DONE] last_run=4497` 로 끝났다(3 시간 12 분, 처리 런 4478~4497 20 개).

| 단계 | 시작 → 끝 | 결과 |
|---|---|---|
| run-summary | 10:27:02 | OK |
| dst-build | 10:27:02 → 11:22:35 (55 분) | OK. 경고 3 : run 4479 sub 71 · run 4481 sub 51 · 52 읽기 실패(12-08 TERM 마감 런의 빈 끝 PRD, 사고 전부터 있던 것) |
| dst-build-m2 | 11:22:35 → 12:31:11 (69 분) | OK. 같은 경고 3. 11:14~11:35 메모리 폭주 구간을 지나면서도 rc 0 |
| metrics-build | 12:31:11 → 12:31:27 | OK |
| ibd-summary (legacy) | 12:31:27 → 13:19:59 (49 분) | OK |
| metrics-verify | 13:19:59 | SKIP (metrics_dst_subdir=dst_m2 라 legacy 대조가 뜻이 없다, 설계대로) |
| rate-trend | 13:19:59 → 13:20:10 | OK |
| daily | 13:20:10 → 13:36:00 (16 분) | OK |
| veto-summary · bg-trend · gen-runclass · gen-summary-html | 13:36:00 → 13:36:15 | OK |
| webroot 복사 | 13:36:16 | OK (67 개 png + summary.html) |
| publish | 13:36:16 → 13:38:57 | OK. `[SHEET] DAQ_runsummary : 붙임 25 · 고침 0 · 이미 있음 0 -- 되대조 통과` (백업 `/Data_ssd/LOG/websummary/DAQ_runsummary-before-20261225133619.tsv`) · `[DRIVE] 63/63 개 교체` |

`websummary.sh --status` 13:39 : last_run 4497, 새 완결 런 2 개(4498 · 4499), 다음은 run 4500 에서 막힘 → 다음 cron 회차(14:27)가 4498 · 4499 를 처리한다. 4499 는 DB onlbit 0 이라 표에 Type = test 로 실릴 것(추정 — gen-runclass 규칙). 산출 : `dst/` · `dst_m2/` 에 DST_004478~004497 각 20 개 · `metrics_summary.tsv` 20 런 × 2 채널(전부 IBD 0 · single 0 — 동굴 런은 VETO 전용이라 기대대로) · `run_summary.tsv` 20 행 · 웹 표 `web/summary.html` 187 행(맨 위 4497, 4497 행 VETO 27.4 Hz · Panels 15/15). 시트 줄 순서 : 붙은 25 행 = 12-08 에 run-summary 가 되메운 빛샘 런 5 개(4408 4414 4417 4421 4422) + 새 20 런이고, 발행 도구가 append-only 라 그 5 행이 4477 뒤 · 4478 앞에 들어갔다(로그 `[WARN] run 4408 이 시트의 현재 최댓값 4477 보다 낮다 …` 5 줄). 값은 맞고 순서만 어긋남 — 우리 탭이라 정렬해도 되지만 손대지 않았다(사용자 판단). 파일 시각 메모 : `/scratch/RunSummary` 파일 mtime 이 로그 시각보다 약 3.5 분 늦게 찍힌다 — 저장소 서버 시계가 이 PC 보다 빠른 탓(§11.244 의 +3 분 29 초). 13:00 이후 `daq-notify.log` 에 새 줄 없음(실패 알림 없음).
(나) dst_m2 23 런 재생성 : 09:25 시작 → 마지막 `end 4346 rc=0` 13:19:27, 23 런 전부 rc 0, 표식 `logs/REBUILD_M2_DONE`(워커 RSS 1.3~2.4 GB, 메모리 폭주 구간을 지나도 안 죽음). 대조(운영본 대 재생성본, 항목 단위) : **21 런 완전 일치**(T_Singles · T_Sat · T_Muons 불일치 0), 2 런만 어긋남 — 둘 다 가드가 서브런 1 개에서 채널을 뺀 런(`adc_excl_subruns` 1).

| run | T_Singles 옛 → 새 | T_Sat 옛 → 새 | T_Muons 옛 → 새 | 첫 불일치 |
|---|---|---|---|---|
| 4313 | 7,007,908 → 7,008,417 (+509, +0.0073 %) | 60,368 → 60,376 (+8) | 70,192,313 → 70,191,205 (−1,108) | sub 456 |
| 4316 | 7,001,957 → 7,002,604 (+647, +0.0092 %) | 60,507 → 60,514 (+7) | 72,479,391 → 72,478,106 (−1,285) | sub 628 |

4325~4328 은 single 0(부팅 실패 잔재, 양쪽 같음). T_Info 는 thr_npe 645.143 · veto 150 µs · n_subrun · live_s · schema 2 · muon_mode 2 · adc_cut 50 이 양쪽 같고 새 판에만 `muon_adc_noise_frac 0.1` · `adc_excl_subruns` 가 있다. 읽기 : 가드 이전 판이 잃은 것은 두 런에서 single 0.007~0.009 % 뿐이다(1 단계의 "m2/m0 single 비 0.91~0.93 이라 손실 징후 없음" 이 항목 단위로 확인됨). 링크 교체 13:31:41(`logs/SWAP_M2_DONE`, 23 런의 `main-v1/dst_m2/DST_00NNNN.root` 가 `../rebuild-m2/dst_m2/` 를 가리킴, 옛 링크 목록 `logs/rebuild-m2-oldlinks.txt`). 지표 다시 계산(동결 컷) → 공통 79 런 합 (동결 − 운영) : n-Gd paired +1,467 · ibd +182 · acci 0 / n-H paired +485 · ibd +177 · acci +62 (재생성 전 n-H 는 +473 · +167 · +47 이라 n-H 만 +12 · +10 · +15). 변형 ②·③ 은 값이 바뀐 4313 · 4316 두 런만 다시 냈다(`code-gain/rerun-4313-4316.sh`, 변화 n-H +4~9 쌍/런 · n-Gd 0). 3 단계 배치의 두 줄은 런마다 대조 직후 링크가 바뀌므로 새 판을 읽었다(`stage3/out3/line_4313_m2.txt` · `line_4316_m2.txt` 의 T_Muons 가 새 판 값, 처음 적은 "교체 전에 읽었다" 는 14:1x 에 정정).

### 2026-12-24 — 본격 분석 착수 : 런 분류(메인 검출기 / 플라스틱 재배치) · 메인 검출기 분석 1 단계

#### 11.250 ★★ 12-24 18:35~19:0x : 두 실험의 자료를 런 단위로 분류(표 신설) · 메인 검출기 IBD 자료(run 4237~4379) 분석 1 단계 -- 분석 헤더 기준선 동결과 재현 시험, 굿런 v0, 빠진 DST 9 런 생성 배치 (사용자 요청 12-24)

정본 : `/Data_ssd/LOG/harness/20261224_orchestrator_analysis-kickoff.md`(전체 사실 정리) · `20261224_monitor-analyst_main-stage1.md`(1 단계 분석자 보고) · 분류 `/Data_ssd/LOG/analysis/run-classification-20261224/`(README.md · `runclass_all.tsv` · `classify_runs.py` 등, 저장소 사본 `docs/RUN-CLASSIFICATION.md` · `docs/run-classification.tsv`) · 작업 자리 `/scratch/Analysis/main-v1/`(README.txt). 수집·하드웨어·설정·운영 디렉터리·저장소 코드는 바꾸지 않았다. 메일은 보내지 않았다(분석 결과이고 책임자가 세션에 있다).

사용자 원문 (12-24) : "본격적인 데이터 분석을 수행하자, 현재 별도로 수행중인 플라스틱 검출기를 재배치하여 데이터를 받고 있는 분석과  기존 RENE 메인 검출기의 데이터 분석으로 두가지 다른 방식의 실험으로 수행한 데이터를 분류하고, 기존 메인 검출기 데이터부터 단계별로 분석에 들어가자."

**① 착수 때 상태 (12-14 05:10 기록 이후 열흘, 12-24 18:35 실측).**

| 항목 | 실측 |
|---|---|
| 수집 | run 4497 (12-24 00:53~, 동굴, `_all30_thr100_m4`), sub 1061, FADC ar 25.69 Hz · SADC ar 25.69 Hz, 감시자 health OK 10 분마다 |
| 12-14~12-23 | run 4487~4496 전부 24 h 로테이션 · onlbit 1 · nfadc 2,026,048~2,091,992 (23.5~24.2 Hz). 4482~4486 은 1,961,908~2,056,656 |
| 용량 | /Data_ssd 3.4 T 여유 · /data 31 T · /scratch 94 T 여유 (39 T 사용, 30 %) |
| chainwatch | 운용 중, /scratch 마운트, postrun · dataflow · 감시자 살아 있음, 카운터 0, hold 없음 |
| 외장하드 백업 | 세션 없음 · 하드 미마운트 (12-24 18:49). 마지막 회차는 12-09 16:18 종료 code=3 "런 196 개 남음" (RENE-RAW-016 · RENE-PRD-013, 서버 backup_log · 원장에서 확인, 하네스 기록은 없다). 원장 기준 RAW 는 run 4219~4230 full + 4231 part, PRD 는 4217~4221 full + 4222 part (1,995 개 옮김, 376 개 남음). `backup_skip.txt` 없음 |
| work-web | HEAD b0a2eb4, 미커밋 변경 없음 |

**② 런 분류 (오케스트레이터가 직접).** 입력(읽기 전용) : `/Data_ssd/runcatalog.db`(run 1~4497) · 로컬 런 폴더의 FADC/PRD 개수 · 경희대 `RAW/` `PRD/` 폴더 이름(ssh ls 1 회) · 외장하드 백업 원장(`/Data_ssd/LOG/sheetledger/back_up_hdd_log.tsv`, 4,460 행) · `/scratch/RunSummary/dst{,_m2}/` 목록.

| 구분 | 규칙 |
|---|---|
| MAIN (메인 검출기 = 타겟 + 내부 PMT 2 개 + veto) | 런 설명에 'Yeong-Gwang' 이 처음 나오는 run 3784 (2026-03-30) ~ run 4379 (2026-10-13). M3 = 설치·교정(~4236), M4 = 선원 없는 IBD 수집(4237~) |
| PLASTIC (플라스틱 재배치) | run 4380 (2026-10-15) 이후. P1 = 야외 개활지 스택(~4469), P2 = 동굴 실험실(4470~) |
| CNU (전남대 황칠연구소, run 1~3783) | 설정 파일 이름으로 T1 타겟 개발·시운전 / T2 선원 교정 캠페인(`OnlyLSFilling…`) / V veto 패널 시험 / X DAQ 시험 |
| purpose · source | 런 설명의 선원 이름(AmBe Cf252 Cs137 Co60 Na22 Zn65 Ge68 Th232) · No source · LED/laser · cosmic. PLASTIC 은 runlog 의 '빛샘테스트' · 'drill' · 'DISCARDED' |
| quality | ok = onlbit 1 이고 tfadc ≥ 600 s · short · failed(onlbit 0) · discarded · drill · noevents · unfinalized/nodata |

영광 이전 자료의 수집 장소 : 사용자 확인(12-24 19:2x) = 전남대 황칠연구소(분류 이름 `PRE`/영광 이전 -> `CNU`/전남대 황칠연구소로 고쳤다). CNU 의 V 를 플라스틱 실험의 참고 자료로, T1·T2 를 메인 분석의 교정 자료로 표시한 것은 오케스트레이터 해석이다(사용자 확인 대상).

| 실험 | 단계 | 런 | 기간(stime) | 런 수 | ok | 라이브 [일] |
|---|---|---|---|---|---|---|
| MAIN | M3 영광 설치·교정 | 3784~4236 | 2026-03-30 ~ 06-14 | 453 | 232 | 43.79 |
| MAIN | M4 영광 IBD 수집 | 4237~4379 | 2026-06-14 ~ 10-13 | 143 | 77 | 112.19 |
| PLASTIC | P1 야외 개활지 스택 | 4380~4469 | 2026-10-15 ~ 11-30 | 90 | 56 | 37.98 |
| PLASTIC | P2 동굴 실험실 | 4470~4497 | 2026-12-03 ~ (진행 중) | 28 | 23 | 19.00 |
| CNU | T1 타겟 개발·시운전(전남대 황칠연구소) | 3~3783 | 2024-07-30 ~ 2026-03-13 | 1,999 | 269 | 48.96 |
| CNU | T2 선원 교정 캠페인(전남대 황칠연구소) | 2439~3461 | 2025-08-31 ~ 2025-12-24 | 1,019 | 316 | 34.66 |
| CNU | V veto 패널 시험(전남대 황칠연구소) | 27~3526 | 2024-08-13 ~ 2026-02-26 | 714 | 305 | 98.82 |
| CNU | X DAQ 시험(전남대 황칠연구소) | 1~3558 | 2024-07-29 ~ 2026-03-03 | 51 | 3 | 0.05 |

M3 목적별 ok 런 · 라이브[일] : 배경(선원 없음) 31 · 15.20 / AmBe 10 · 8.61 / Co60 53 · 8.68 / Zn65 12 · 5.48 / 설정·시운전 24 · 2.58 / Cf252 15 · 2.26 / Cs137 63 · 0.69 / Th232 13 · 0.22 / Na22 10 · 0.08 / Ge68 1 · 0.01. PLASTIC 은 설정(트리거 다중도·문턱)별 37 구간(`plastic_settings.tsv`) : P1 우주선 뮤온 53 런 37.12 일 · 빛샘 시험 17 런(ok 3) · 드릴 5 런 / P2 우주선 뮤온 23 런 19.00 일 · 폐기 4 런(4470~4473).

**분류하면서 확인한 것 (메인 검출기 자료의 위치).**
- M4 원시·PRD 는 전부 `/scratch/RAW` 에 있고 FADC == PRD 완결이다(run 4237~4379).
- 2차 프로덕션(DST) : `/scratch/RunSummary/dst/` · `dst_m2/` 에 run 4237~4379 의 80 개 런(같은 폴더에 플라스틱 런 4380~4477 도 있다). M4 ok 77 런 가운데 DST 있음 68 런 64.62 일 / **없음 9 런 47.56 일 = run 4238~4246**(2026-06-23 ~ 08-14, PRD 11,149 · 13,020 · 11,437 · 804 · 1,586 · 1,782 · 15,589 · 8,017 · 5,104 = 68,488 서브런).
- 사본이 얇은 것 : run 4237 · 4238 · 4239 (· 4283 · 4287) 의 RAW 는 경희대에도 외장하드에도 없다(/scratch 한 벌). 경희대에 PRD 가 없는 M4 런 15 개 = 4238~4246 · 4280 · 4282 · 4283 · 4285 · 4286 · 4287.
- **다음 외장하드 백업 회차는 PRD run 4222 나머지와 RAW run 4231 부터, 곧 M4 구간을 서버에서 옮겨 간다**(스크립트는 옮긴 뒤 원본을 지운다).
- M3 선원 교정 자료의 PRD 가 로컬에 남은 것은 run 4223 4224 4228 4230 4231 4232 4234 뿐. 나머지는 외장하드(RENE-RAW-013~016 · RENE-PRD-011~013)와 경희대.

**③ 메인 검출기 분석 단계 (오케스트레이터 제안, 사용자에게 보고함).**

| 단계 | 내용 | 상태 |
|---|---|---|
| 0 | 분류·데이터셋 정의 | 완료 |
| 1 | 굿런·라이브타임·문턱/사건 구간 확정, 2차 프로덕션 기준 동결, 빠진 9 런 생성 | 진행 중(아래) |
| 2 | 검출기 응답 교정(PMT 이득, 선원별 에너지 스케일·분해능, 수집 기간 안정성) | 미착수 |
| 3 | 뮤온·veto(타겟 뮤온율, 태깅 효율의 시간 변화, 데드타임 보정) | 미착수 |
| 4 | single 스펙트럼과 우발 배경 | 미착수 |
| 5 | 상관 쌍(IBD 후보) 선택과 배경 성분 | 미착수 |
| 6 | 기대 신호(원자로 출력 기록)와 대조·계통오차 | 미착수 |
| 7 | 결과 정리 | 미착수 |

**④ 1 단계 결과 (monitor-analyst, 작업 자리 `/scratch/Analysis/main-v1/` -- `code/` · `code-newhdr/` · `frozen/` · `dst/` · `dst_m2/` · `cache/` · `cache_m2/` · `tables/` · `logs/` · `repro/`). `/scratch/RunSummary` 의 기존 산출물은 건드리지 않았다.**

*A. 분석 헤더 기준선 동결과 재현 시험 -- 완전 일치.*
- `/home/ojk/analysis3`(다른 계정, 읽기 전용, `git -c safe.directory=… show`)의 옛 `essential/` 을 두 커밋에서 꺼내 `frozen/essential-6776ac6/`(2026-09-12) · `frozen/essential-8b15280/`(2026-09-17, 12-08 커밋 6c48435 에서 삭제되기 직전 상태)에 두었다. DST 가 쓰는 파일은 두 커밋에서 같다 :

| 파일 | md5 |
|---|---|
| `helper_functions.cc` | 2ff6e8dc1d5720a65bdb2d562bd2112e |
| `AnalysisCondition.h` | 5658ecff566d5205d717398d4830a1f7 |
| `variables_for_production.hh` | f427142a9045e47134c07049ff5ab4ab |

- 코드 `code/monitor/` = work-web b0a2eb4 의 `tools/monitor` 사본, 바꾼 것은 `RenePrdSingles.h` 45·48 행의 두 경로뿐(→ `frozen/essential-8b15280`). **저장소의 코드는 아직 안 고쳤다.**
- 재현 : 동결 코드로 다시 만든 DST 를 기존 DST 와 항목 단위(sub_id · t_us · pe · psd · evt_id · sat)로 대조(`code/DstCmp.C`, `logs/repro-compare.txt`) -- **불일치 0**.

| 런 (서브런) | 기존 DST 만든 날 m0 / m2 | T_Singles (m0 · m2) | T_Sat | T_Muons | 판정 |
|---|---|---|---|---|---|
| 4334 (32) | 09-09 / 09-14 | 171,247 · 156,676 | 2,406 · 1,438 | 1,406,546 · 1,477,382 | 완전 일치 |
| 4376 (102) | 10-11 / 10-11 | 592,952 · 547,791 | 6,509 · 4,720 | 1,787,563 · 1,905,392 | 완전 일치 |
| 4290 (200) | 09-08 / 09-15 | 1,012,550 · 923,174 | 13,596 · 7,563 | 9,687,761 · 10,155,728 | 완전 일치 |

T_Info 의 thr_npe 645.143 · veto 150 µs · live_s · schema 2 동일(기존 파일에 없던 가지는 9-14·9-15 커밋 전 파일 탓), 4290 mode 2 의 pedestal 가드 제외 서브런 200/200 도 재현.
- 새 헤더(`Essential/`, 12-08 이후)로 run 4334 mode 0 : single 171,247 → 171,840 (**+593, +0.35 %**). 늘어난 593 개는 전부 pe 642.74~645.14 구간(보정 상수 _CAL_P0/P1 8.94243e+02/3.22980e-01 → 9.03445e+02/3.29735e-01 로 single 문턱이 645.143 → 642.739 NPE). 옛 문턱 위 사건은 집합·pe 동일, T_Sat · T_Muons 완전 일치. → **DST 단계는 헤더 선택에 거의 무관**하고 차이는 하류(MeV 환산 · S1_E_MAX 12 → 10 MeV · n-Gd Δt 하한 1 → 2 µs · MUON_VETO_US 500 신설)에서 난다. 하류 차이의 크기는 아직 재지 않았다.

*B. M4 런별 표와 굿런 v0* (`tables/m4_runs.tsv` 143 행 · `tables/m4_sums.txt`).

| 판정 | 런 수 | 라이브 [일] |
|---|---|---|
| GOOD | 58 | 52.33 |
| CAUTION | 26 | 61.00 (그중 DST 없는 4238~4246 이 47.56) |
| EXCLUDE | 59 | 0 |

- GOOD : 4280 4285 4286 4288 4289 4290 4292 4294 4302~4307 4313~4317 4321~4323 4329~4333 4344~4371 4374 4375 4376.
- CAUTION : 4237(pedestal 가드가 7,382 서브런에서 채널 제외) · 4238~4246(DST 생성 중) · 1 시간 미만 4281 4282 4283 4284 4287 4300 4301 4334 · DB 미마감이고 꼬리 격리 4291 4293 4318 4372 · 시험성 veto 문턱 4340 4341 4377 4379.
- EXCLUDE 중 파일이 남은 것 : PRD 0 인 4271 4273 4274 4276 4277 4279 4342 · 1 서브런 부팅 실패 잔재 4325~4328 4335 4343 · 4373(onlbit 0, DRAM 미정렬) · 4378(21 초).
- GOOD+CAUTION 84 런 113.33 일은 DB 기준 ok 77 런 112.19 일보다 1.13 일 많다 -- DB 가 미마감(aborted)이지만 자료가 완결된 런(4291 4293 4318 4372 등)의 몫이다.

| 문턱 구간 (GOOD+CAUTION 라이브) | 런 | 일 |
|---|---|---|
| T1 (50 %) | 4237~4334 | 80.20 |
| T2 | 4340 | 1.00 |
| T3 | 4341 | 1.00 |
| T4 | 4344~4346 | 3.00 |
| T5 (REF×0.8) | 4347~4371 | 24.32 |
| T6 (4067×0.8) | 4372~4376 | 2.43 |
| T7 (시험 30 값) | 4377 · 4379 | 1.37 |

경계마다 DAQ 계수율 약 1000 → 675 → 919 → 1055 → 305 → 477 → 236 Hz. 월별(GOOD+CAUTION / GOOD, 일) : 06월 16.00 / 0 · 07월 28.33 / 0 · 08월 27.08 / 14.94 · 09월 29.35 / 27.33 · 10월 11.43 / 10.06.
- 표에서 본 것 : single 율(mode 2)이 T1 안에서 76 → 82 Hz 로 오른다(원인은 2 단계에서, after-muon 데드타임 몫 추정). run 4240 의 run_summary 라이브 552,242 s 는 DB 686,259 s 보다 작다(낡은 행 추정). run 4241~4246 은 run_summary 행이 없다.

*C. run 4238~4246 DST 생성 (진행 중).*
- `code/batch-dst.sh`(setsid, flock `logs/batch.lock`, 워커 4, 9 런 × mode 0·2 = 18 작업, nice 15 · ionice c2 n7, `RENE_RAW_ROOTS=/scratch/RAW`, 재실행하면 캐시에서 이어 감). 시작 12-24 18:51:45, 배치 셸 **PGID 2280088**. 끝나면 `logs/DONE`.
- 사전 시험 run 4238 앞 10 서브런 : 서브런당 1.43 s, single 54,498. 실측 2.2~2.7 서브런/s → 14~17 시간, **12-25 09~12 시 종료 예상(추정)**. 예상 용량 약 85 GB.
- 기존 M4 DST 80 개(mode 0 · 2 각각)는 `main-v1/dst/` · `dst_m2/` 에 심볼릭 링크. 배치가 끝나면 89 런을 한 자리에서 읽는다.
- 오케스트레이터 확인(18:54) : 배치 프로세스 살아 있음, 캐시 238 / 228 개, load 4.7, 수집 ar 25.8 Hz 그대로. 진행 보기 `cat /scratch/Analysis/main-v1/logs/batch.log` · `ls -U /scratch/Analysis/main-v1/cache | wc -l` (목표 68,488).

**⑤ 곁들여 발견 -- run 4497 의 트리거 구성이 12-24 16 시 무렵부터 달라졌다 (진단 중).** `/Data_ssd/LOG/faultwatch/groups.tsv`(10 서브런 묶음) : run 4482~4496 은 n=4,5 율 20.9~22.4 Hz · early 2.34~2.58 Hz 로 안정. run 4497 은 00:54~15:53 n45 22~24 Hz · late 0.6~2.1 %, **16:03 묶음부터 올라 16:13 이후 n45 27~31 Hz · early 3.3~4.9 Hz · late 2~4.6 %**, n≥7 1.05~1.24 Hz(거의 그대로), n<4 는 0. 묶음 94(16:33) · 97(17:03) · 105(18:23) 가 ALARM 이나 연속 2 묶음이 아니어서 `trigger_fault` 알림은 나가지 않았다(daq-notify.log 에 0 건). USB 오류·restart 없음. 원인은 미확인 -- 읽기 전용 진단을 monitor-analyst 에 맡겼다. 결과는 이 절에 '이어서' 로 덧붙인다.

**교훈.** ① 2차 프로덕션(DST) 단계는 분석 헤더 판에 거의 무관했다(single +0.35 %, 문턱 NPE 차이뿐) -- 헤더가 바뀌면 경로만 바꾸지 말고 상수부터 대조하라는 §11.247 의 규칙은 그대로이되, 차이가 어디서 나는지는 재현 시험으로 먼저 가를 것. ② 다른 계정의 분석 트리에 컴파일 의존하지 말고 쓰는 판을 꺼내 동결해 둘 것(옛 판은 그 저장소 git 이력에 있었다). ③ 외장하드 백업은 옮기고 지우므로 분석 대상 구간이 다음 차례인지 회차를 띄우기 전에 볼 것. ④ 세션을 열흘 만에 열면 faultwatch `--status` 까지 볼 것(오늘 16 시부터 WARN/ALARM 이 섞여 있었는데 연속 2 묶음이 아니라 알림은 없었다).

**남은 것.**
- 사용자 결정 4 건 : ① 외장하드 백업 제외 목록 -- 분석이 끝날 때까지 run 4222~4379 를 `store:~/sykim/backup_log/backup_skip.txt` 에 넣을지(오케스트레이터 권고 : 넣는다, 저장소 여유 94 T) ② 분석 헤더 기준 -- 동결본(8b15280)을 기준선으로 쓰고 새 상수는 2 단계 이후 변형으로 비교할지(권고), 처음부터 새 트리를 따를지(§11.247 가/나/다 와 같은 건, 모니터링 websummary 의 dst-build 는 여전히 컴파일 불가) ③ 굿런 기준 -- 1 시간 미만 런 · T2/T3/T7 문턱 런 · aborted 4 런 · 4237 을 넣을지 ④ 영광 이전 자료의 수집 장소, CNU veto 패널 시험을 플라스틱 실험 참고 자료로 묶는 해석이 맞는지.
- 배치 완료 뒤 : 새 DST 9 런 검증 · run 4240~4246 run_summary 채우기(4241~4246 은 행 자체가 없다) · m4 표 갱신 · 2 단계 착수.
- 하지 못함 : m2 가드 제외 채널 이름(T_Info 문자열)의 런별 표기 · 새 헤더로 metrics/daily 수준 비교.
- ~~run 4497 진단 결과(위 ⑤) 덧붙이기.~~ 아래 '이어서 (12-24 19:3x)'.

**이어서 (12-24 19:3x) — run 4497 율 상승 진단 : ch13(PMT 33, 판 7) 한 채널의 접촉·잡음 문제, 트리거 다중도 고장 재발 아님.** 정본 `/Data_ssd/LOG/harness/20261224_monitor-analyst_run4497-rate-rise.md` · 산출물 `/Data_ssd/LOG/cave-20261203/rate-20261224/`(`report_ch13.txt` · `report_ana.txt` · `ch13_series.tsv` 등). 읽기 전용 진단이었고 DAQ·설정·HV 는 바꾸지 않았다. 메일은 보내지 않았다(전문가 목록에 알릴지는 사용자 결정 대기). 그림은 없다(matplotlib 없음).
- **시간 모양** : 계단이 아니라 켜졌다 꺼짐. 00:54~10:54 ch13 비트율 4.9~5.6 Hz 평탄 -> 11:54 첫 상승, 12:24 정점 -> 14:13~15:53 거의 가라앉음 -> 16:03 다시 시작, 17:34 부터 10~17 Hz. run 4496 은 같은 시각대에 오르지 않아 하루 주기 효과가 아니다.

| (Hz) | 4497 앞 (sub 800~909) | 4497 뒤 (sub 920~1076) | 4496 같은 시각 앞 → 뒤 |
|---|---|---|---|
| 전체 | 24.67 | 31.06 | 24.40 -> 24.86 |
| n<4 | 0 | 0 | 0 -> 0 |
| n=4 | 21.41 | 25.57 | 21.27 -> 21.60 |
| n=5 | 1.46 | 3.52 | 1.31 -> 1.39 |
| n≥7 | 1.06 | 1.14 | 1.07 -> 1.09 |
| ch13 비트율 | 5.56 | 13.85 (2.49 배) | 1.04 배 |
| 짝 ch12 비트율 | 2.97 | 2.71 | 1.01 배 |
| ch13 켜질 때 ch12 동반 [%] | 52.5 | 18.8 | 64~66 |
| n=4,5 에서 판 7 한쪽만 켜짐 | 2.61 | 11.00 | |

- ch13 이 꺼진 사건만 세면 19.1 -> 17.2 Hz 로 오히려 낮다(4496 은 19.8 -> 20.1). 늘어난 것은 'ch13 이 혼자 켜진 채 다른 판과 합쳐 n=4,5 가 된' 사건이다.
- **late · early 도 ch13 몫** : ch13 켜진 뮤온의 late 1.19 -> 3.82 %, 꺼진 뮤온은 0.86 %(4496 0.87 %). early 는 ch13 켜진 사건만 1.00 -> 2.42 Hz, 꺼진 사건은 1.84 -> 1.70 Hz.
- **뿌리는 12-19 오후** : ch13 '비트 꺼짐 & S_ADC>50' 비율 run 4482 3~4 % -> 4488(12-15) 하루 동안 12~20 % -> 4492 sub 700 5 % -> sub 900 48 %(12-19 12:30~15:50 사이) -> 4493~4497 내내 49~51 %. 비트 꺼진 사건의 S_ADC 가 문턱 100 아래 50~95 에 덩어리로 몰리고 시간이 갈수록 올라가(4496 50·70 -> 12-24 아침 60·80 -> 15 시 90 -> 16 시 뒤 100 위) 문턱에 닿으면서 비트가 켜지기 시작한다. 런 시작 pedestal(TCB ch14 448~450)은 그대로, 짝 ch12 off50 0.3~1.2 % 로 정상, 다른 채널 S_ADC 합과 상관 없음(혼선 아님). 기전(빛 대 전기)은 미확인 -- 전기·접촉 쪽으로 본다(추정). ★ 12-27 정정 (§11.262) : 첫 구간은 12-13 07 시 무렵 ~ 12-16 새벽(15~20 %), 12-16~18 은 덜 회복(4~8 %), 12-19 12:51 구간부터 큰 계단(46~48 %)이다. 분석 표시 구간 추가 : run 4486 sub ≈ 390 ~ run 4489 sub ≈ 240.
- **판정** : n<4 사건 0, ch13 이 꺼진 사건의 early · late 정상 -> 12-05 의 다중도 고장(§11.246)과 다르다. 12-08 에 케이블을 다시 끼워 고친 같은 채널(§11.248 이어서).
- **권고** : 현장에서 PMT 33 신호 케이블과 H7195 뒷면 가운데 BNC(A1) 재체결(작업 전 `touch /Data_ssd/LOG/chainwatch.hold`) -> 10 분 자료로 off50 이 3 % 대로 돌아오는지. 재초기화(NOTICE · usbreset)는 불필요해 보인다(추정). ch13 문턱만 올리는 임시 처방은 사용자 결정(문턱 변경 절차). faultwatch 가 연속 ALARM 이면 `trigger_fault` 메일이 전문가 목록에 갈 수 있고 그것은 ch13 탓으로 읽는다 -- ch13 이 일찍 켜져 사건 전체 시각이 밀리는 것이라 skip 채널 설정으로는 안 가려진다(오케스트레이터 판단, 추정).
- **분석 표시** : run 4492 sub ≈ 800(12-19 오후) 이후 ch13 S_ADC 에 +50~95 -- 판 7 의 S_ADC 기반 '판 켜짐'과 PMT 33 MPV 는 따로 볼 것. run 4497 sub ≥ 661(11:54~), 특히 sub ≥ 910(16:03~)의 n=4,5 율 · early · late · 판 7 짝 몫은 물리로 쓰지 말 것. n≥7 과 판 1~9 전부 켜짐 선택은 영향 작음. run 4488(12-15)도 표시 후보.
- **확인 못 한 것** : 기전, 오후마다 커지는 것과 온도의 관계, 12-19 시작 시각은 4492 sub 700~900(±1.7 h)까지만, 18:43 이후 자료.

**이어서 (12-24 19:2x~) — 사용자 결정 반영 : 백업 제외 목록 · 분류표 '전남대 황칠연구소' · 분석 헤더 기준 확정 · 굿런 v1 · PMT 33 메일.** 정본 `/Data_ssd/LOG/harness/20261224_orchestrator_analysis-kickoff.md` 7·8 절. 수집·하드웨어·설정·HV 는 바꾸지 않았다.

사용자 원문 : "권고대로 진행해줘, 백업 제외 목록도 넣어줘, 참고로 "영광 이전"  자료는 "전남대 황칠연구소" 라고 분류하면 돼."
'권고' = 직전 보고의 권고 다섯 : ① 분석 헤더는 동결본을 기준선으로, 새 상수는 2 단계부터 변형으로 비교 ② run 4222~4379 를 백업 제외 목록에 ③ 굿런은 1 시간 미만 런과 시험 문턱 런을 빼고 나머지는 넣는다 ④ PMT 33 문제를 전문가 목록에 알린다 ⑤ ch13 문턱은 올리지 않고 현장 확인을 먼저.

| 항목 | 조치 (실측) |
|---|---|
| 백업 제외 목록 | 저장소 서버 `~/sykim/backup_log/backup_skip.txt` 를 새로 만들었다(전에는 없었다). 159 줄 = 설명 주석 1 줄 + `004222`~`004379` 158 줄(.new 로 쓰고 mv). 배포본 `data_backup_simple_code9.sh` 는 저장소 `scripts/storage-backup.sh` 와 md5 동일(f3acb35d…)하고 `is_busy()` 가 `grep -qx "$F" "$SKIP_LIST"` 로 폴더 이름 한 줄 일치를 본다. 같은 grep 으로 확인 : 004222 · 004231 · 004237 · 004246 · 004379 = 제외, 004380 = 백업 대상. /data/RAW 의 6 자리 런 폴더 241 개 중 제외 115 개, 남는 백업 대상 126 개(002444 · 002918 · 002939 · 002940 … 004496). **다음 회차는 옛 잔여 런 몇 개와 플라스틱 실험 런(run 4380~)을 옮기게 된다** -- 그쪽도 서버에 남겨야 하면 목록에 더해야 한다. 실제 `--dry-run` 확인은 다음 회차에 하드를 꽂았을 때. 풀려면 해당 줄을 지운다 |
| 분류표 | `PRE`(영광 이전) -> `CNU`(전남대 황칠연구소), 단계 이름도 `T1 타겟 개발·시운전(전남대 황칠연구소)` 등으로. `site` 열 추가(전남대 황칠연구소 3,783 런 · 영광 사이트 596 · 영광 야외(A동 컨테이너 텐트) 90 · 영광 동굴 실험실 28). `classify_runs.py` 수정(옛 판 `.bak-pre-cnu`), README 생성기 `make_readme.py`. 저장소용 표는 `run-classification.docs.tsv`(앞 21 열, rundesc · runlog 제외) -> `docs/run-classification.tsv`. 수치는 그대로(라벨만 바뀜) |
| 분석 헤더 기준 | 동결본(ojk analysis3 커밋 8b15280 의 essential/, `/scratch/Analysis/main-v1/frozen/essential-8b15280/`)을 메인 분석의 기준선으로 확정(§11.247 ⑤ 의 (나)에 해당). 새 상수(`Essential/`)는 2 단계부터 변형으로 비교. **저장소 코드(`tools/monitor` 의 기본 경로)는 아직 고치지 않았다** -- 동결본을 가리키게 고치는 코드 갈래는 1 단계 마무리(배치 완료) 때 |
| 굿런 v1 | `/scratch/Analysis/main-v1/tables/goodruns_v1.tsv` : GOOD 58 + CAUTION 중 4237 · 4238~4246 · 4291 · 4293 · 4318 · 4372 = **72 런 109.84 일**. 뺀 것 12 런 3.48 일 : 1 시간 미만 4281 4282 4283 4284 4287 4300 4301 4334, 시험 문턱 4340 4341 4377 4379. 문턱 구간별 : T1 40 런 80.10 일(4237~4333) · T4 3 런 3.00 일(4344~4346) · T5 25 런 24.31 일(4347~4371) · T6 4 런 2.43 일(4372~4376). DST 준비됨 63 런 62.27 일 / 생성 중 9 런 47.56 일(DB tfadc 기준, 배치가 끝나면 DST 값으로 다시 만든다) |
| ch13 문턱 | 올리지 않았다(설정·수집 무변경). 현장 케이블 재체결 대기 |
| PMT 33 메일 | 2026-12-24 19:26:45~50 `send_mail.py --to both` rc=0, 수신 15 주소(전문가 목록 + 책임자)(12-25 정정 : 13 주소, §11.251), 제목 `[RENE DAQ] 동굴 플라스틱 실험 - PMT 33(판 7) 신호 이상 : 12-19 오후부터, 12-24 16시부터 계수율 약 +6 Hz (트리거 고장 아님, 수집 계속)`. 본문 `/Data_ssd/LOG/harness/20261224_mail-pmt33-body.txt` (무슨 일 · 원인 · 12-05 고장과 다른 점 · 현재 상태 · 조치 예정 · 자동 알림 읽는 법 · 표시할 구간 · 확인 못 한 것). `--dry-run` 으로 수신자를 먼저 확인하고 한 번만 보냈다 |

### 2026-12-13 ~ 12-14 — 채굴기 신고 전수 조사 : 채굴기 없음(감시 오탐), 열린 구멍 여섯, 감시 스크립트 강/약 분리, root 차단 스크립트 준비

#### 11.249 ★★★ 12-13 23:46 ~ 12-14 00:5x : '채굴기가 돈다' 신고 전수 조사 -- 채굴기는 없고 `minerwatch.sh` 오탐 메일이었다 · 그러나 인터넷에 열린 구멍 여섯 · 감시 수정 배포(코드 갈래 13 회째) · root 차단 스크립트 `harden2-root.sh` 준비(사용자 실행 대기) (사용자 요청 12-13 23:4x)

정본 : `/Data_ssd/LOG/security-20261213/README.txt`(조사 결론·근거·열린 구멍·조치) · `incident.log`(시각표) · `evidence/` · `harden2-root.sh`(271 행, sha256 35890ae60e31cf28…) · `sim/` · `/Data_ssd/LOG/harness/20261214_code-engineer_minerwatch-severity.md` · `20261214_code-reviewer_minerwatch-severity.md` · `20261214_code-reviewer_harden2-root.md` · 선례 §11.209 · §11.210(10 월 sklee XMRig, `/Data_ssd/LOG/security-20261009/`). 메모리 `security-audit-20261213.md`.

사용자 원문 (12-13 23:4x) : "채굴기 프로세스가 돈다는 리포트를 받았어 전수 조사 수행해줘, 도대체 어디에서 유입이 된 건지 철저하게 조사하고, 문제되는 사항들 모두 삭제한뒤, 다시는 이런일이 없도록 조치해줘!"

**A. 결론 : 채굴기는 없다** (이 PC · 저장소 서버 · 경희대 우리 계정). 받은 '리포트' 는 `scripts/minerwatch.sh` 가 12-11 11:10 부터 6 시간마다 보낸 메일 13 통(제목 `[보안] 채굴기·위장 프로세스 징후 (Ba984a1ce)`, 첫 통만 Bfd2f7b24)이고 징후는 [B] 뿐이다 : cheong 계정이 /dev/shm 에 둔 `run_codex_v6.sh`(11 줄 bash, 슬라이드 검토용 AI 도구 호출, 755) 와 `nst_exact/VetoPairTables_C.so`(ROOT ACLiC 공유 객체, 채굴 문자열 0, 755). /dev/shm 은 noexec 라 .so 는 로드 실패(`failed to map segment from shared object`). **삭제한 것 없음**(악성 파일이 없고 남의 계정 작업 파일).

**B. 근거** (README '무엇으로 확인했나' 그대로).
- 부하 0.24 · 숨은/위장 프로세스 없음 · pcp 기록 11-29~12-13 하루 평균 부하 0.19~1.56(12 코어), 오른 네 구간(11-30 09~12 시 최대 16.5 · 12-04 13 시 6.9 · 12-08 16~17 시 13.1 · 12-10 22 시 6.2)은 ROOT 분석·daq·세션 등 아는 프로세스
- 채굴 풀 포트 연결 0, 10-09 아웃바운드 차단 살아 있음
- 부팅(12-01 23:35) 뒤 cron 실행 계정은 frontend · cheong(veto_auto.py · veto_web.py) · root 뿐 · ssh 성공은 cheong(키) · ojk(비밀번호) · frontend(비밀번호)뿐, root · sklee · temp_id · hwpark · lwj1852 는 0 · su 2 회(12-02 frontend→root) · 패키지는 12-10 크롬 자동 갱신 1 건
- openssh·sudo·pam·cronie·coreutils·bash·systemd·glibc 실행 파일 변조 없음(rpm -V) · ld.so.preload 없음 · 10 월 잔재 없음 · GPU T400 21 % 는 화면용
- 저장소 서버 부하 0.08 · 경희대 우리 계정 프로세스·crontab 없음
- 한계 : journal 은 휘발성이라 12-01 이전 ssh 상세는 `/var/log/secure*`(root 전용)에만 있다 -- 그 구간은 wtmp 와 감시 로그(10-09 이후 A·C·D 징후 0)로만 봤다.

**C. 유입 경로** : 이번엔 유입 없음. 10 월의 진짜 채굴기는 sklee 비밀번호가 뚫려 해외 주소에서 ssh (§11.209).

**D. 열려 있는 구멍** (README 가~바)

| | 무엇 | 실측 |
|---|---|---|
| 가 | ssh 비밀번호 로그인이 인터넷에 열림 (포트 50022) | 12-01~12-13 비밀번호 실패 59,904 건 · 470 개 주소(실패 관련 줄 전체 162,055), root 6,083 번, 기존 계정 실패는 frontend 5 · cheong 2, fail2ban 없음 |
| 나 | HV 제어(GECO) 포트 4527 이 인터넷에 열림 | 경희대에서 찔러 50022 · 4527 만 OPEN, GECO 에 바깥 주소 소켓 15 개(ESTAB 1 = 193.176.31.245, 12-10 13:4x 부터 · CLOSE-WAIT 14). HV 망 어댑터 enp0s20f0u1u4 가 공인 쪽과 같은 public 존, NM "프로파일 1" 의 interface-name 이 비어 있음(§11.220 처방이 풀려 있다). 크레이트는 사설망이고 ip_forward 0. 그 포트로 HV 조작이 되는지는 확인 불가, HV 설정값 대조는 안 함 ★ 12-14 정정 : 바깥 소켓 15 개 중 1 개는 조사용 프로브(경희대 210.117.211.131), 낯선 주소는 14 개 · 12-14 04:50 hvnet 분리로 차단 완료 |
| 다 | 휴면 계정 temp_id(wheel) · hwpark · lwj1852 | 2025-06 이후 로그인 0. sklee 는 11-02 13:41 에 /etc/shadow 변경 + 13:42 캠퍼스 주소 로그인 1 회(누가 했는지 미확인) |
| 라 | RustDesk 1.4.0 | 고정 비밀번호 + 공용 중계(rs-ny.rustdesk.com) |
| 마 | frontend authorized_keys 에 남의 키 4 개 | phortion 2 · eungyu@clmaster3 2, 파일 mtime 2026-05-01 |
| 바 | journald 휘발성 | -- |

곁들여 : cheong 의 키 로그인이 한 주소(183.105.1.190)에서 12 일에 7,884 회(자동화, 침입 아님) · ojk 의 61.245.189.34 는 소재 미확인(ojk 본인 확인 권고).

**E. 코드 갈래 13 회째 -- minerwatch** (worktree `~/DAQ/work-minerwatch`, 머지 뒤 제거). 커밋 f96059b · 14b8b61 · de76158 · 386683f (9352831 위, work-web main 에 ff).
- 내용 : [B] 를 강/약으로(강 = 숨은 경로 · 시스템 이름 · 실행 ELF · 채굴 문자열 · 숨은 임시 경로/내려받아 실행 꼴 스크립트 · 명령 자체이거나 동적 로더 아래에서 도는 ELF · 못 읽는 실행 파일 ; 약 = 인터프리터 없는 공유 객체 · 평범한 스크립트) · 메일 심각도(강 = `[보안] 채굴기·위장 프로세스 징후` 6 시간마다, 2 회차 이상 해소 뒤 같은 서명이 되살아나면 `… 징후 재발` 을 곧바로 ; 약 = `[보안·참고] 임시 폴더의 실행 권한 파일 (채굴기 징후 아님)` 을 새 경로가 생길 때만, 기억 파일 `/Data_ssd/LOG/minerwatch.weak`, 7 일) · [N] /dev/shm noexec 풀림 = 강 · [L] ssh 로그인 감시(`config/notify.params` 의 `minerwatch_login_users` 밖 계정 = 강, 처음 보는 (계정, 주소 앞 두 옥텟) = 약, 기준선 `/Data_ssd/LOG/minerwatch.logins`, journal `_UID=0 _COMM=sshd-session|sshd`) · `--seed-weak`.
- 검토 1 라운드 '고치면 승인(막는 것 3 : M1 스크립트를 bash 로 돌리면 다시 강 · M2 약 메일 반복 · M3 못 읽는 실행 파일이 약)' → 2 라운드 '고치면 승인(막는 것 1 : R1 정리 뒤 재발을 6 시간 가림)' → 3 회전 수정 뒤 오케스트레이터 확인(시험 147/0, `cd / && env -i` 147/0, 같은 시험을 14b8b61 에 돌리면 11 건 실패, 재발 시나리오 7 단계 직접 재현 -- 메일 2 통, 둘째 제목에 '재발'). 시험 43 행 22 건 → 147 건.
- 알려진 한계 : 채굴 문자열은 앞 16 MB · 같은 초 커서 뒤 줄 · 강 메일 실패 뒤 재시도 · 공백 든 경로의 명령줄 규칙 · 0700 디렉터리 안 · LD_PRELOAD/python 으로 읽는 .so 는 '실행 중' 으로 안 봄.
- 배포 12-14 00:41 : `git push origin main` 은 자격증명 만료로 실패("could not read Username") → 운영 디렉터리는 `git pull --ff-only ~/DAQ/work-web main` 으로 386683f · 운영 `config/notify.params` 에 `minerwatch_login_users = frontend ojk cheong` (백업 `config/notify.params.bak-20261214-minerwatch`) · `scripts/minerwatch.sh --seed-weak`(약 2 개 심음, 메일 0). `cd / && env -i` `--status` = "강한 징후 없음". 첫 cron 회차 00:50:05 : `[OK  ] 강한 징후 해소 (이전 Ba984a1ce)` · `[INFO] ssh 로그인 기준선을 만들었다 (13 짝, 알리지 않음)`, 메일 0.

**F. root 차단 스크립트 `harden2-root.sh`** (저장소 밖, 기본 미리보기, `--apply <번호|all>`).

| 번호 | 내용 |
|---|---|
| 1 | fail2ban (10 분 5 회 → 1 시간, 최대 1 주, sshd 포트 50022, sshd-session 로그 필터를 실물 로그로 확인) |
| 2 | sshd (PermitRootLogin no · LoginGraceTime 30 · AllowUsers frontend ojk cheong, 비밀번호 로그인은 유지) |
| 3 | 방화벽 (HV 어댑터를 새 존 hvnet 으로, 크레이트 192.168.0.39 → 4527 만 허용, public 에서 4527 제거, 남은 바깥 소켓 `ss -K`, NM 프로파일 interface-name 고정, 런 교체 앞뒤는 스스로 건너뜀) |
| 4 | temp_id · hwpark · lwj1852 잠금 + temp_id wheel 제거 |
| 5 | journald 영속 |
| 6 | (선택) 키 전용 |

검토 1 라운드 '고치면 승인(B1 중간 실패에도 4527 을 닫음 · B2 열린 방식 미확인·맺힌 연결 · B3 interface-name · B4 reload 가 fail2ban 차단을 지움 · B5 `sshd -t | tee` 종료 상태)' → 반영 → 2 라운드 '승인(막는 것 없음)' → 참고 R1~R4 반영. 실패 경로는 가짜 firewall-cmd·nmcli·ss·systemctl·sshd 로 27 묶음 재현 통과. **실물 root 실행은 아직 없다 -- 사용자 몫.** 10 월 `harden-root.sh` 의 4(키 전용)·5(fail2ban)는 두 달 동안 미적용이었다.

**G. 수집** : 무접촉. run 4482~4486 은 24 h 로테이션 정상(DB 22.71 · 23.28 · 23.32 · 23.67 · 23.81 Hz, 4486 = 12-13 00:48:06 ~ 12-14 00:47:54, nfadc 2,056,656 / 86,387.3 s, onlbit 1). 12-14 00:48:28 run 4487 시작(감시자 `cycle 5 finished : exit=code 0 (rotation)`, `is aligned` 8, USB 오류 0·0·0, ~23.8 Hz, 다음 교체 12-15 00:48 경).

**H. 교훈.** ① "실행 비트가 선 파일" 만으로 '채굴기' 제목을 붙이면 오탐이 사람을 놀라게 한다 -- 징후는 강/약으로 가르고 약은 한 번만 ② 10 월 강화 중 ssh 쪽(4·5)이 미적용으로 남아 유입 경로가 두 달 열려 있었다 -- '남은 것' 은 날짜를 박아 다시 볼 것 ③ 장비 망 어댑터를 public 존에 두면 그 장비용 포트가 인터넷에 열린다(10-15 GECO 설치 때로 추정) ④ root 스크립트는 `cmd | tee` 의 종료 상태 · 방화벽 단계 순서 · reload 가 지우는 것(fail2ban 차단)을 실패 경로로 확인 ⑤ 검토가 권한 억제(강 서명 유지)가 다음 라운드에서 '재발을 가린다' 로 되돌아왔다 -- 억제는 깜빡임에만.

**I. 남은 것 (사용자).** `sudo bash /Data_ssd/LOG/security-20261213/harden2-root.sh`(미리보기 -- root 로 돌리면 [0] 이 `/var/log/secure*` 의 12-01 이전 ssh 성공 요약을 `harden2.log` 에 남긴다) → `--apply all` → Claude 세션이 `harden2.log` 를 읽고 경희대에서 4527 닫힘 확인 · GECO 화면에서 HV 전압·전류가 평소 값인지 · sklee 계정(11-02 재설정이 본인 것인지, 잠글지) · RustDesk 비밀번호/2 단계 인증 · frontend 의 남의 키 4 개 · cheong 에게 /dev/shm 밖으로 옮기라고 · ojk 에게 61.245.189.34 확인 · `git -C ~/DAQ/work-web push origin main`(4 커밋 + 이 기록) · 키 전용 전환(6 번)은 ojk 가 키를 넣은 뒤.

**이어서 (12-14 04:03 ~ 04:4x) -- 차단 스크립트 첫 실물 실행 : 1·2·4·5 적용, 3 번(HV 포트 4527 닫기)은 안전장치로 멈춤 · 남의 키 삭제 · 3 번 수정 후 재실행 대기** (사용자 요청 12-14 04:0x). 정본 `/Data_ssd/LOG/security-20261213/harden2.log`(root 실행 로그, 04:03:06 미리보기 · 04:04:27~04:04:52 `--apply all`) · `harden2-root.sh`(고친 판 298 행, sha256 af4af5564fcc64ac…; 이전 판 `harden2-root.sh.v1-20261214-0024` 35890ae60e31cf28…) · `/Data_ssd/LOG/harness/20261214_code-reviewer_harden2-root-fw3.md`(3 번 수정분 검토, 승인) · `evidence/authorized_keys.frontend.before-20261214`(0600) · `deck/`(슬라이드 원본).

사용자 원문 (04:0x) : "루트계정으로 적용 스크립트 실행했어 확인해줘 sklee 패스워드는 실제로 설정한거 맞아, 하지만 잠궈줘 안쓸꺼야, 러스트데스크 2단계 인증 방법 알려줘, frontend 계정 남의 ssh key 불필요해 지워줘 ... 이모든 작업에 대해 슬라이드로 만들어줘 초등학생도 알수있도록 ...".

| 단계 | 결과 (harden2.log · 04:12 실측) |
|---|---|
| [1] fail2ban | 1.1.0-6.el9 설치(EPEL), `jail.d/rene-sshd.local`, 필터 확인 "실패 로그 200 줄 중 200 줄을 맞춘다", enable + restart, 기동 5 초 뒤 Currently failed 42 · Total failed 84 · banned 0, 04:12 active |
| [2] sshd | `sshd_config.d/01-rene-hardening.conf` (PermitRootLogin no · LoginGraceTime 30 · AllowUsers frontend ojk cheong), reload, 적용 확인. 비밀번호 로그인은 유지 |
| [3] 방화벽 | ★ 멈춤. interface-name 고정 · 존 hvnet 생성 · 크레이트(192.168.0.39)->4527 rich rule · reload 는 성공, 그러나 `--permanent --zone=hvnet --change-interface` 뒤 reload 에도 enp0s20f0u1u4 가 런타임 public 에 남음 -> `3 번을 끝내지 못했다. public 의 4527 은 닫지 않았다` (설계한 안전장치대로, GECO 연결 유지). 04:12 경희대 프로브 : 50022 OPEN · **4527 OPEN** · 4528~4530 · 22 닫힘, GECO 바깥 소켓 15 개(ESTAB 1 = 193.176.31.245, CLOSE-WAIT 14) 그대로, 크레이트 ESTAB 1. 그때 public 포트는 `50022/tcp 4527-4530/tcp`(범위) |
| [4] 계정 | temp_id · hwpark · lwj1852 `usermod -L -e 1`, temp_id wheel 제거 (04:12 wheel = frontend 뿐) |
| [5] journald | /var/log/journal 생성 · flush, 04:12 372.7 M |
| [0] 요약 | `/var/log/secure*`(11-15~12-14) ssh 성공 : cheong 키 183.105 10,612 회 · 14.48 307 · 168.131 232 · 118.235 125 · 114.204 1 (비밀번호 14.48 2 회) · frontend 비밀번호 6 개 대역 17 회 · ojk 비밀번호 6 개 대역 161 회. **허용 계정 밖 로그인 0 건** (11-02 sklee 는 범위 밖) |

**3 번이 멈춘 원인 (검토자 실측 + 추정).** NM 이 그 장치에 '적용 중인 연결' 에는 zone 키가 없고 프로파일만 hvnet 이다(`busctl … GetAppliedConnection`). firewalld 는 reload 끝에 프로파일이 아니라 장치의 존을 다시 넣어 public 으로 돌아갔다. 왜 즉시 반영되지 않았는지는 추정 -- 직전에 interface-name 을 바꿔 프로파일과 적용된 설정이 달라져서. 가짜 명령 모의는 '영구 변경이 곧 런타임 변경' 으로 본떠 이 실패를 못 봤다. NM 1.54.3-3.el9_8 · firewalld 1.3.4-18.el9_7.

**3 번 수정 (오케스트레이터 04:2x) + 독립 검토(code-reviewer, 승인 · 막는 지적 없음).** ① 프로파일 zone 이 hvnet 인지 확인 -> 런타임이 hvnet 이 아니면 `nmcli device modify <if> connection.zone hvnet`(적용 중인 설정을 고침, 장치를 내렸다 올리지 않음) -> 6 초 폴링 -> reload -> 3 초 뒤에도 hvnet 인지 확인 -> 그 뒤에야 public 정리 ② public 의 `4527-4530/tcp` 범위를 지우고 hvnet 에 크레이트 전용 `4528-4530` 규칙 추가 ③ 마지막 reload 뒤 존 재확인 ④ 실패 갈래에서도 fail2ban 재시작 ⑤ [0] 에 어댑터 존 · hvnet · fail2ban 차단 현황 출력 ⑥ 되돌리기 문구. 모의(런타임/프로파일/적용 설정을 따로 가진 새 가짜) : 이전 판은 실물과 같은 ★ 두 줄로 멈춤(재현), 고친 판은 성공 2 · 실패 경로 8 · 재실행 1 -- 실패 경로 전부에서 public 의 4527-4530 이 남음. 검토 참고 R1~R5 중 R4(주석)만 반영. R1 = 비root 미리보기가 polkit 대기로 멈춤(root 경로 무관) -- 검토자 재현 때 실험실 화면(DISPLAY :1)에 polkit 인증 창이 떴을 수 있다(추정, 확인 못 함). ★ **실물 재실행은 사용자 몫(아직 안 함)** : `sudo bash /Data_ssd/LOG/security-20261213/harden2-root.sh --apply 3 4 --lock sklee` (3 = 방화벽, 4 = sklee 잠금). 런 교체(12-15 00:48 경) 10 분 전부터는 스크립트가 스스로 건너뛴다.

**sklee.** 11-02 비밀번호 설정은 책임자 본인이 한 것으로 확인. 쓰지 않으므로 잠그기로 함(위 명령의 4 번). 지금 프로세스 0, cron.deny 에 있음, AllowUsers 밖이라 ssh 는 이미 불가.

**frontend 의 남의 ssh 키 4 줄 삭제 (04:15, frontend 권한).** authorized_keys 5 줄 -> 1 줄. 지운 것 : phortion@naver.com(RSA 4096) · phortion@phortion-900X3N(RSA 3072) · eungyu@clmaster3(RSA 3072) 2 줄(같은 키 중복). 남긴 것 : frontend@rocky9(이 PC 자신의 키, 지문으로 골라 남김), 권한 0600, 사본은 evidence/. 12-01 부팅 뒤 frontend 로의 키 로그인 0 회였다. 확인용 `ssh -p 50022 frontend@localhost` 키 로그인 1 회(04:15:36) 성공. ★ 그 확인용 로그인을 minerwatch [L] 이 '처음 보는 (계정, 대역)' 으로 잡아 04:20:05 `[보안·참고] 처음 보는 ssh 접속 (채굴기 징후 아님)` 책임자 메일 1 통 -- 침입이 아니라 세션 자신의 확인이다. (IPv6 `::1` 은 기준선에 `frontend :` 로 적힌다 -- 대역 키가 ':' 가 되는 표시상의 한계, 안 고침.) [L] 의 실물 첫 동작이기도 하다. 00:41 배포 뒤 강한 징후 메일 · 같은 오탐 메일은 0 통.

**fail2ban 규칙의 한계 (journal 12-01 ~ 12-14 04:04 로 계산, 읽기 전용).** 비밀번호 실패 61,651 건 · 476 개 주소. 그중 명단(frontend ojk cheong) 밖 이름이 61,644 건(99.99 % -- 없는 계정 55,292 건, root 6,085 건 등), 명단 안 이름의 실패는 7 건. 476 개 주소 중 445 개는 10 분 창에 1 번을 넘긴 적이 없다(분포 1 번 445 · 2 번 26 · 3 번 2 · 10 번 이상 3). 같은 기록에 규칙을 대 보면(막혔을 시도 수) : 지금 설정(10 분 5 번, 1 시간~1 주) 11,097 건(18.0 %, 차단 주소 3 개) / '하루 5 번, 1 일~1 주' 57,514 건(93.3 %, 344 개) / '하루 3 번, 1 주' 60,381 건(97.9 %) / '1 주 5 번, 1 주' 59,683 건(96.8 %). **실질 방어는 AllowUsers + root 금지**(명단 밖 99.99 % 는 비밀번호가 맞아도 불가)이고 fail2ban 은 지금 설정으로는 큰 주소 몇 개만 막는다. 규칙을 '하루 5 번' 으로 바꿀지와 키 전용 전환(6 번)은 사용자 결정 대기. 04:04:45~04:30 의 새 실패 125 건은 전부 없는 계정 이름, 주소당 최대 2 건.

**RustDesk 2 단계 인증 안내** (이 PC rustdesk-1.4.0-0, 서비스 active; 출처 https://rustdesk.com/blog/rustdesk-and-remote-access-scams) : 제어받는 컴퓨터의 설정 -> 보안(잠금 해제) -> 2FA 켜기 -> 인증 앱으로 QR -> 6 자리 코드 확인. '신뢰하는 기기' 예외는 끄고, 주소가 정해져 있으면 IP 허용 목록. 켜는 것은 사용자가 화면에서 직접.

**슬라이드 19 장** (Slides 타입, 비공개) https://claude.ai/artifact/PYtzjSNhWCVvzidqRTv15X -- 쉬운 말(집 · 문 · 열쇠 비유), 도형 · 도착 애니메이션. 원본 `/Data_ssd/LOG/security-20261213/deck/`. 4527 닫기 · sklee 잠금 · RustDesk 는 '남음' 으로 표시, 재실행 뒤 고친다.

**수집 무접촉** : run 4487 (12-14 00:48~) 04:30 sub 221, FADC ar 23.60 Hz, 크레이트 <-> GECO ESTAB 1 유지.

**교훈.** ① root 스크립트를 가짜 명령으로 모의할 때는 실물의 상태 구분(영구 / 런타임 / 장치에 적용 중인 설정)을 본떠야 한다 -- 이번 모의는 그 구분이 없어 첫 실물 실행에서 3 번이 멈추고서야 드러났다(멈추게 설계한 것이 사고를 막았다) ② NM 이 관리하는 어댑터의 firewalld 존은 프로파일만 바꿔서는 런타임이 안 바뀔 수 있다 ③ fail2ban '10 분 5 번' 은 주소를 흩어서 두드리는 대입에 거의 소용없다 -- 로그로 규칙을 시뮬레이션해 볼 것.

**남은 것 (사용자).** `sudo bash /Data_ssd/LOG/security-20261213/harden2-root.sh --apply 3 4 --lock sklee` -> 세션이 harden2.log · 경희대 프로브(4527 닫힘, 50022 열림) · 크레이트 ESTAB 1 확인 · GECO 화면 HV 전압 · 전류 평소 값 · RustDesk 2FA · fail2ban 규칙 변경 여부 · 키 전용 전환(6 번) · 실험실 화면에 polkit 인증 창이 떠 있으면 취소 · `git -C ~/DAQ/work-web push origin main`.

**이어서 (12-14 04:50) -- 3 번 재적용으로 HV 포트 4527 차단 완료 · sklee 잠금 · 외부 소켓 수 정정 · 슬라이드 재작성.** 정본 `/Data_ssd/LOG/security-20261213/harden2.log` 371~572 행(사용자 root 재실행 04:49:53 ~ 04:50:06, 13 초, `harden2-root.sh --apply 3 4 --lock sklee`) · `incident.log` · `README.txt` '적용 결과' · 슬라이드 `deck/`(첫 판 `deck-v1-metaphor/`).

| 단계 | 결과 (harden2.log 실측) |
|---|---|
| [3] 방화벽 | hvnet 에 크레이트(192.168.0.39) 전용 rich rule `4528-4530` 추가 success -> reload -> `nmcli device modify enp0s20f0u1u4 connection.zone hvnet` = "Connection successfully reapplied to device" -> reload -> `enp0s20f0u1u4 -> hvnet (프로파일 zone='hvnet')` -> `--permanent --zone=public --remove-port=4527-4530/tcp` success -> reload. ★ 줄 없음. 적용 뒤 활성 존 : hvnet = enp0s20f0u1u4 (rich rule 둘 : 192.168.0.39 -> 4527 · -> 4528-4530) · public = enp0s31f6 (ports 50022/tcp, services cockpit dhcpv6-client ssh) · trusted = ens6f1 enp3s0f1 |
| 4527 소켓 | "4527 에 남은 바깥 소켓 16 개 -- 끊는다" -> "끊은 뒤 : 바깥 0 개 · 크레이트 1 개" -> fail2ban 재시작 |
| [4] sklee | `usermod -L -e 1 sklee` (프로세스 0 개). 같은 실행 [0] 의 계정 상태 : temp_id · hwpark · lwj1852 LK (wheel=n), sklee 는 실행 전 PS |
| [0] 확인 | sshd 유효 설정 permitrootlogin no · logingracetime 30 · allowusers frontend ojk cheong · passwordauthentication yes. fail2ban active, Currently banned 0 · Total banned 0 (04:04:39 기동 뒤 45 분 차단 0 건 -- 위 '한계' 와 맞는다). journald 영속 |

**세션 확인 (04:52).** `firewall-cmd --get-zone-of-interface=enp0s20f0u1u4` = hvnet, 프로파일 zone = hvnet. 경희대(hep.khu.ac.kr)에서 찌른 결과 **50022 OPEN · 4527 closed/filtered · 4528~4530 closed/filtered**(첫 프로브 한 번은 경희대 쪽 ssh 가 `kex_exchange_identification: Connection reset by peer` 로 끊겨 다시 찔렀다). 4527 소켓은 `ESTAB 192.168.0.149:4527 192.168.0.39:60564` 하나뿐 -- 04:04 로그의 크레이트 소켓과 같은 포트 번호(60564)라 크레이트 <-> GECO 연결은 끊기지 않았다. fail2ban · sshd · firewalld active. 수집 run 4487 sub 243 running (04:52, 무접촉).

**harden2 적용 뒤 확인 넷 결과.** ① fail2ban 필터가 sshd-session 줄을 맞춤(200/200) ✅ ② NM 프로파일 zone hvnet · interface-name 고정 ✅ ③ `ss -K` 전 16 -> 후 바깥 0 · 크레이트 1 ✅ ④ GECO 화면 HV 전압·전류 -- 사용자 확인 대기.

**★ 정정 -- '바깥 소켓 15 개' 중 1 개는 세션 자신의 프로브다.** 경희대 서버 주소가 210.117.211.131 이고, 04:04 로그의 4527 소켓 목록에 `CLOSE-WAIT … 210.117.211.131:48702` 가 들어 있다(조사 때 경희대에서 찔러 본 흔적, GECO 가 닫지 않아 남음). 따라서 낯선 주소의 소켓은 **14 개**(ESTAB 1 = 193.176.31.245, CLOSE-WAIT 13)다. 04:49 재실행 직전의 16 개는 낯선 주소 14 + 세션 프로브 2(48702 · 37046)다. 위 D 표 '15 개(ESTAB 1 · CLOSE-WAIT 14)', README.txt '소켓 15 개', §11.142 표의 같은 수치와 앞선 책임자 메일들의 '15 개' 는 이 정정으로 읽을 것(원문은 그대로 둔다).

**슬라이드 재작성 (사용자 지시 04:5x : "슬라이드 비유가 오히려 잘 이해가 안가, 그냥 너의 정석대로 현재 상황에대한 전후 처리상황, 과정, 조치결과에대해 슬라이드 다시 만들어줘").** 같은 주소 https://claude.ai/artifact/PYtzjSNhWCVvzidqRTv15X Version 5, 17 장, 비유 없이 실제 용어 : 표지 · 요약 · 경과(시각표) · 신고의 실체 · 조사 범위와 결과 · 발견한 노출 6 건 · 진행 방식 · 조치 1 감시 스크립트 · 조치 2 ssh · 효과 분석 · 조치 3 포트 4527(전/후) · 그 경과 · 조치 4 계정·키·로그 · 전후 종합 표 · 남은 일 · RustDesk 2FA 절차 · 기록 위치. 메모리 `slides-plain-report-style.md`.

**현황.** 발견한 노출 6 건 중 5 건 조치 완료(ssh 대입 -> 허용 계정 제한 + root 금지 + fail2ban / HV 포트 4527 / 휴면 계정 4 개 / 타인 키 / 로그). **남은 것 (사용자).** RustDesk 2 단계 인증(화면에서) · GECO 화면에서 HV 전압·전류와 화면 갱신 확인 · cheong 에게 /dev/shm 밖으로, ojk 에게 61.245.189.34 확인 · 결정 둘(fail2ban 규칙을 '하루 5 번' 으로 바꿀지 -- 같은 기록에서 93.3 % 차단 / ssh 키 전용 전환 6 번은 ojk 키 등록 뒤) · 실험실 화면에 polkit 인증 창이 떠 있으면 취소(추정).

**교훈.** ④ 가짜 명령 모의가 못 본 상태 구분을 고친 판이 실물에서 한 번에 통했다 -- `nmcli device modify` 가 적용 중인 설정을 고쳐 reload 뒤에도 hvnet 이 유지됨을 실물에서 확인 ⑤ 조사용 프로브가 남긴 소켓도 '바깥 소켓' 수에 들어간다 -- 세는 수에서 자기 주소부터 뺄 것.

**이어서 (12-14 05:10) — 슬라이드에 배경(9~10 월 채굴기 사건) 6 장 추가 · 10 월 접속 기록 재확인.** 사용자 원문 : "과거 상황에대한 내용이 없어, 과거에 어떤 경위로 채굴기가 들어와서 어떤 문제를 일으켰으며, 어떻게 조치했는지 그 내용도 슬라이드에 추가해줘". 덱 https://claude.ai/artifact/PYtzjSNhWCVvzidqRTv15X 23 장(Version 7) : 요약 뒤에 배경 구간 past(개요) · pastentry(유입 경위) · pastminer(구성) · pastimpact(문제) · pastfix(10-09 조치) · pastgap(그 뒤 경과 = 보류한 ssh 강화가 이번 조치 대상). 원본 `/Data_ssd/LOG/security-20261213/deck/`. 근거는 `/Data_ssd/LOG/security-20261009/` (incident.log · secure-sklee.txt · cleanup.log · harden.log · 감시 스크립트 사본). 그 기록을 다시 읽어 §11.209 · §11.210 에 없던 것을 적는다 :
- 09-10 11:47:26~28 에 206.189.3.86 에서 sklee 비밀번호 실패 4 건과 성공 1 건이 2 초 사이에 찍혔다 = 대입 공격이 맞힌 모양(추정, 비밀번호가 추측 가능했는지 다른 곳에서 샜는지는 미확인).
- 침입자는 09-10 20:12:08 (로그인 6 초 뒤) `sudo su` 를 시도했고 `user NOT in sudoers` 로 실패했다. sklee 는 sudo 권한이 없다(`id sklee` = 자기 그룹뿐).
- 로그인 4 회 중 09-10 11:47 · 09-23 04:25 · 10-04 10:57 은 1 초짜리 세션(비밀번호 확인), 설치는 09-10 20:12:02~20:15:59 (3 분 57 초) 한 번.
- 10-09 의 7777 차단은 18:17:53 추가 → 18:46:25 제거(약 28 분, harden.log).
수집·설정 무접촉(run 4487), 메일 없음.

### 2026-12-08 — 재발 감시(faultwatch) 가동 · run 4474 재병합 · 수직 스택 제안 · 지연 채널 현장 확인 슬라이드 · 분석 트리 이름 변경으로 모니터링 2·3 단계 컴파일 불가 · 저녁 : PMT 10·23·21 단자 수리 · run 4479 · 메일 인증 실패 분류 수정

#### 11.248 ★★ 12-08 저녁 : PMT 10·23·21 신호 단자(H7195 Anode output 1) 수리로 지연 해소 · run 4479 · 보류 메일 71 통 '지난 상황' 발송 · 재발 감시 공지 · 발송 도구 인증 실패 분류 수정 (코드 갈래 12 회째) (사용자 요청 12-08 20:5x · 21:2x)

정본 : `/Data_ssd/LOG/harness/20261208_monitor-analyst_connfix-4479.md` (산출물 `/Data_ssd/LOG/cave-20261203/connfix-20261208/`) · `…_code-engineer_mail-auth-rc.md` · `…_code-reviewer_mail-auth-rc.md` · `…_ops-scribe_faultwatch-announce.md` · `/Data_ssd/LOG/MAILQ/held-20261208/README.txt` 끝 절 · 메일 본문 `…_mail-connfix-body.txt`. 수치는 거기서. 메모리 `cave-delayed-channels.md` · `h7195-connectors.md` · `mail-auth-failure-handling.md` · `faultwatch-cron.md`.

사용자 원문 (12-08 20:5x) : "데이터 수집 잠시 정지해줘 문제가 되는 채널의 PMT 번호를 알려줘 케이블 바꿀께, 케이블 바꾸고난 뒤에 알려줄께, 그때 다시 데이터 수집 진행해줘. 그리고 보류사항들은 모두 되돌려 보내서 한꺼번에 발송해줘 다만 지나간 상황에대한 메일이라는 의미의 메모를 메일 제목과 메일 내용 서두에 발생일자 시간을 명시해서 보내줘, 발송 도구도 인증 실패로 제대로 찍히게 고쳐줘, 그리고 재발감시 공지도 전문가 목록으로 가도록 알려줘".
사용자 원문 (12-08 21:2x) : "케이블 교체 하지않았어, 확인해보니 2인치 피엠티의 메인 anode output 1 단자에 연결하지 않고 2단자 또는 dynode outout 단자에 연결한거 같아, 제대로 정가운데 단자에 연결했으니, 데이터 수집 다시 진행해주고 이전 결과과 비교, 확인해줘, 그리고 해당 PMT가 H7195 어셈블리 야 메뉴얼 확인해주고 아노드 아웃풋 1에 연결하는게 실제로 맞는 건지 크로스체크도 같이 진행해줘".

**① 정지 · 재개.**

| 시각 (12-08) | 일 |
|---|---|
| 20:55:43 | `chainwatch.hold` 생성 + 감시자 pid 3250424 TERM -> 20:56:05 `cycle 2 finished : exit=code 0` · `rcsupervisor stop`, daq·tcb 는 20:56:50 까지 스스로 닫힘, 포트 7809/7814/7815 비어 있음 |
| (사용자) | 세 PMT 신호를 뒷면 BNC 가운데(Anode output 1)로 옮김 (케이블은 안 바꿈) |
| 21:23:18 | tmux %2 에 평소 감시자 명령(`daq-tmux.sh --print-cmd supervisor`, `send-keys -l` + Enter) -> 21:23:32 **run 4479** Running (감시자 pid 967868) |
| 21:25:23 | hold 삭제 |

- run 4478 : DB 00:02:02 ~ 20:55:43, onlbit 1, nfadc 1,100,352 / tfadc 75,218.5 s (14.63 Hz), nsadc 1,099,840, 마감 로그 LIBUSB·TIMEOUT·OVERFLOW TCB 0 · FADCDAQ 0 · SADCDAQ 0, FADC 1254 = SADC 1254 = Merged 1254 = PRD 1254 완결(runcheck `--heartbeat /dev/null`). 문제 채널로 알린 것 : PMT 10 (ch15 · CID 16 · 판 8, 짝 PMT 7) · PMT 23 (ch22 · CID 23 · 판 12, 짝 PMT 25) · PMT 21 (ch25 · CID 26 · 판 13, 짝 PMT 13).
- run 4479 검증 : TCB `is aligned` 8 / Fail 0 (감시자 DRAM check 21:28:18 8/8) · MTHRF 4 · MTHRSM 4 · TSWF/TSWSM 0 1 0 0 · THR/PID/MTHR/TSW 줄이 TCB_004478.log 와 동일 · USB 오류 0·0·0 · `/Data_ssd/CONFIG/004479.config` 가 `_all30_thr100_m4` 와 cmp 동일 · DB config 같은 파일. usbreset · 확인 런 없음(전원·USB 무변화). 다음 로테이션 12-09 21:23 경. chainwatch 자동 `resumed` 메일 21:30:07 rc=0 (전문가 목록 + 책임자 13 명, 간격 1671 s).

**② H7195 단자 크로스체크.** Hamamatsu H7195 제품 페이지의 외형도(https://www.hamamatsu.com/jp/en/product/optical-sensors/pmt/pmt-assembly/head-on-type/H7195.html, 사본 `/Data_ssd/LOG/cave-20261203/connfix-20261208/h7195/` 의 h7195-outline.jpeg · rear.png · circuit-top.png) : 뒷면 BNC 세 개가 한쪽에 세로로 -- 위 `DY` = Dynode 12 output (DY12 에서 C7 0.01 µF 결합, R25 10 kΩ), **가운데 `A1` = Anode output 1**, 아래 `A2` = Anode output 2 (A1·A2 는 애노드 P 에 직결된 같은 점), 반대쪽 `-HV` SHV. PMT 는 R329(-02). **가운데 단자가 Anode output 1 이 맞다.** A2 였다면 지연·크기 감소가 안 생기므로 전에는 DY 단자였을 것으로 본다(추정 -- 다이노드 신호는 극성이 반대이고 콘덴서 결합이라 음극성을 보는 SADC 에는 뒤따르는 언더슈트만 잡힌다).

**③ 이전 결과와 비교 (run 4479 첫 51 분, 서브런 1~51, 야외 4455 -> 동굴 수리 전 4478 -> 수리 뒤 4479).**

| PMT | 지연 [ns] | S_ADC 중앙 (뮤온형) | 짝 켜짐 때 자기 비트 | 판정 |
|---|---|---|---|---|
| 10 (ch15, 판 8) | +0.7 -> +211.0 -> **+0.7 ± 0.4** | 601 -> 172 -> **673 ± 11** | 0.989 -> 0.879 -> **0.981 ± 0.003** | 세 기준 합격 |
| 23 (ch22, 판 12) | −3.0 -> +206.6 -> **−2.1 ± 1.5** | 292 -> 94 -> **282 ± 24** | 0.830 -> 0.470 -> **0.742 ± 0.026** | 지연·크기 합격, 비트 불합격 (기준 0.80, −2.2σ) |
| 21 (ch25, 판 13) | −1.0 -> +220.3 -> **−1.6 ± 0.7** | 844 -> 215 -> **850 ± 58** | 0.909 -> 0.705 -> **0.881 ± 0.017** | 지연·크기 합격, 비트 경계 (기준 0.90, −1.1σ) |

- 짝 대비 시각차 중앙 4479 : +4.2 · +1.9 · +3.4 ns (4478 +216 · +212 · +227, 야외 +4.2 · +1.0 · +4.0). +100 ns 넘는 사건 3/1821 · 3/216 · 0/326. 다른 27 채널 변화 없음.
- 비트 부족의 원인은 판별기가 아니라 S_ADC 100 아래 사건 몫이다 : PMT 23 25.8 % (야외 17.5 %, 4478 52.5 %), PMT 21 11.6 % (야외 9.4 %, 4478 29.2 %). 동굴에서 판 12·13 이 같은 스택의 다른 판과 반쯤 비껴 놓인 기하(§11.247 ③) 때문일 수 있다(추정). 표본이 216~361 사건이라 더 쌓아 다시 볼 것. 짝 PMT 25·13 의 S_ADC 중앙이 4478 대비 0.81 · 0.70 배(야외 대비 0.79 · 0.72 배)로 낮게 나온 것은 판정 대상 아님 · 미확인.
- 계수율 14.6 -> 약 23 Hz (4477 14.10 · 4478 14.50 · 4479 23.00 Hz) :

| n (켜진 SADC 비트) | 4478 | 4479 |
|---|---|---|
| 0 · 1~3 | 0 | 0 |
| 4 | 12.100 | 19.906 |
| 5 | 0.755 | 1.315 |
| 6 | 0.583 | 0.705 |
| ≥ 7 (뮤온형) | 1.063 | 1.078 (같음) |

  늘어난 8.5 Hz 의 약 80 % (+6.9 Hz : n=4,5 중 판 8·12·13 채널이 켜진 사건 0.92 -> 7.69 Hz) 는 이 세 PMT 가 정상 크기로 돌아와 §11.247 ③ 의 '뮤온 아닌 두 판 짝' 집단(n=4 √(A·B) 중앙 144~165, 판 8 n≥7 은 683)에 끼게 된 몫이다 -- 전에는 신호가 0.3 배라 문턱 100 을 못 넘었다. 빈 트리거 0 · n<4 0. **미상 +1.6 Hz** (판 8·12·13 이 안 낀 n=4,5 11.93 -> 13.53 Hz, 4479 안에서 10 서브런 블록 13.05 -> 14.12 로 오르는 중, 판 6 이 낀 짝이 가장 큼) 은 원인 미확인 -- 빛 · 온도 · 판 6 PMT 를 지금 자료로 못 가른다.
- 수직 스택(Type A 판 1~9 전부 켜짐, geo0.3) : 4477 164.5 ± 1.4 -> 4478 166.8 ± 1.7 -> **4479 164.4 ± 7.3 mHz** (503 사건). 비트 정의 142.7 -> 148.3 -> 162.7 mHz, 판 8 N-1 효율(비트 정의) 0.875 -> 0.892 -> **0.993 ± 0.004** (geo0.3 은 0.996 · 0.995 · 0.993). 판 1 의 N-1 0.86 은 그대로(끝판 기하).
- 동굴 MPV 재추정(4479, 거칠다) : PMT 10 550 (4477 150, 야외 490) · PMT 23 290 (150) · PMT 21 730 (190). 정식 값은 4479 하루 자료로 다시.

**④ faultwatch 문턱 잠정 조정 (오케스트레이터, 22:2x).** 운영 `config/notify.params` 끝에 `faultwatch_early_hz = 4:4.2:8.5 6:0.05:0.2` · `faultwatch_skip_channels =`(비움) 추가, 백업 `config/notify.params.bak-20261208-connfix`. `faultwatch_late_ns` 648 그대로. 근거 : early 는 n=4,5 율에 비례(early/n45 0.118 -> 0.121~0.126, 그대로)하는데 n45 가 13.8 -> 21 Hz 가 되어 기본값 `4:2.5:5` 에서 run 4479 5 묶음 중 4 묶음이 WARN. late 는 15·22·25 를 빼든 안 빼든 같다(0.79 % · 0.18 %). `env -i faultwatch.sh --status` 에 새 문턱 표시 확인. ★ 잠정값 -- 12 묶음(~2 시간) 뒤, 하루 자료로 다시 볼 것.

**⑤ 보류 메일 71 통 '지난 상황' 발송.** 정본 `held-20261208/README.txt` 끝 절. 제목 앞 `[지난 상황 · 발생 YYYY-MM-DD HH:MM]`, 본문 첫머리에 발생 일시 · 뒤늦은 발송 시각 · 사유 · '지금 조치하실 것은 없습니다'(전문가용 6 통엔 4470~4473 폐기 참고 한 줄). 21:00:41 큐로 rename -> `mailq-send.sh --queue /Data_ssd/LOG/MAILQ --max 100` 한 회차 21:00:45 ~ 21:04:52 **보냄 71 · 실패 0** (책임자용 65 · 전문가 목록+책임자 13 명용 6). 원본은 `held-20261208/orig/` (다시 넣지 말 것), 도구 사본 `/Data_ssd/LOG/harness/scratch-20261208/late_mail_rewrite.py`.
**재발 감시 공지** : 21:05:09~21:05:14 `--to both` 13 명 rc 0 (`…_ops-scribe_faultwatch-announce.md`, 본문 `…_mail-faultwatch-announce-body.txt`).
**이 기록의 메일** : '단자 수리 · 지연 해소 · 수집 재개 run 4479' 한 통 `--to both` (dry-run 수신 13 명) 22:27:15 rc=0.

**⑥ 코드 갈래 12 회째 -- 메일 인증 실패 분류 (worktree `~/DAQ/work-mailauth`, 브랜치 `mail-auth-rc`).** 커밋 eb0bee6 · bf541b4 · 95971da · a524a99 · 25f29c1 -> work-web main fast-forward, **push 완료 (e218014..25f29c1), 운영 pull 21:28 (운영 HEAD 25f29c1)**.
- 내용 : `send_mail.py` 가 AUTH 를 한 번만 보내 535 를 rc 4 `SMTP 인증 실패 (로그인 거부, rc 4)` 로, `mailq-send.sh` 가 rc 4 를 시도 수에 세지 않고 큐에 둠 · 상태 파일 `/Data_ssd/LOG/mailq-send.authfail` · 재시도 30 분(`mail_auth_retry_min`) · params 를 고치면 즉시 재시도 · `mailq-send.sh --status` · `chainwatch.sh --status` · rcmon 에 ★ · `mail_auth_alarm`(기본 0, 운영도 0) · 새 파일 `scripts/mailauth-lib.sh` · 시험 서버 `tests/fixtures/fake_smtp.py`.
- 시험(검토자 재실행) : send-mail-rc 21 · mailq-send 115 · chainwatch-runchange 56 · daq-notify-queue 52 · netsync 49 · chainwatch-autonomy 90. 배포 전 실제 Gmail 확인(오케스트레이터, 없는 가짜 계정) : 옛 도구 `SMTP 발송 실패 (연결) : SMTPServerDisconnected` rc 5 / 새 도구 `SMTP 인증 실패 (로그인 거부, rc 4) : 서버 응답 '535 5.7.8 Username and Password not accepted…'` rc 4. 정상 경로 : 새 도구로 책임자에게만 시험 메일 1 통 21:27:50 rc 0. 배포 뒤 `cd / && env -i` 로 `mailq-send.sh --status` · `--dry-run` · `chainwatch.sh --status` 정상, authfail 상태 파일 없음.
- 검토 1 라운드 '고치면 승인' : **B1 알람 자식이 mailq-send 잠금 fd 9 를 물려받음**(a524a99 로 닫음) · **R1 비밀번호를 고친 직후 30 분을 기다리게 됨**(params mtime 이 바뀌면 즉시 재시도) -> 2 라운드 승인.

**교훈.** ① 신호가 ~210 ns 늦고 0.25~0.32 배로 작으면 먼저 케이블이 아니라 **H7195 뒷면의 어느 BNC 인지**를 본다 (가운데 A1, 위 DY, 아래 A2). ② 수리 뒤 계수율이 오르는 것은 고장이 아니라 작던 채널이 문턱을 넘게 된 몫일 수 있다 -- n 분포별로 쪼개 뮤온형(n≥7)이 그대로인지 먼저 볼 것. ③ 상태 보고 문턱(faultwatch early)은 율이 아니라 비(early/n45)로 정하는 편이 판 상태 변화에 강하다(코드 변경 필요). ④ 알람을 띄우는 자식 프로세스는 잠금 fd 를 `9>&-` 로 닫을 것(§11.228 의 dataflow 와 같은 모양). ⑤ GNU grep 3.6 이 UTF-8 로캘에서 `.` 로 일부 한글(횟 · 확 · 회)을 못 맞춘다 -- 시험·스크립트에서 한글 사이 `.`/`.*` 를 쓰지 말고 `grep -F` 여러 단이나 `LC_ALL=C`.

**남은 것.** faultwatch 잠정 문턱 하루 뒤 재확인 · early 를 early/n45 비로 판정(코드) · 미상 +1.6 Hz 원인 · PMT 23·21 비트 비율(4479 를 더 쌓아) · 정식 동굴 MPV 재측정과 스택 컷 갱신 · 분석 헤더 가/나/다 결정 · 스택 정의 채택 · 4474 DST/시트 · 외장하드 독 · `mail_auth_alarm` 을 켤지 · netsync smtp 검사 강화와 큐 최고령 알림(§6).

**이어서 (12-08 22:34~23:05) — 보드 재초기화 전후 계수율 비교 : 내려가지 않았다 (run 4479 마감 · run 4480).** 정본 `/Data_ssd/LOG/harness/20261208_orchestrator_reinit.log` · 확인 런 `/Data_ssd/LOG/harness/confirm-20261208-{1,2}/` · 비교 `/Data_ssd/LOG/cave-20261203/connfix-20261208/reinit/reinit_cmp.out`. 메일은 보내지 않았다(문제 사건이 아니고 chainwatch 가 rotate 를 책임자에게 보냈다). 수집 외 무접촉.
사용자 원문 (12-08 22:3x) : "비교 결과 나오면 알려줘,  실제로 rate 가 올랐는지 하드웨어 메모리상의 뭔가 문제인지 확인해보려면 초기화후 다시 데이터 수집을 하면 바로 알수있겠지? 데이터 수집 종료하고 notice usb 리셋, 초기화한뒤 다시 데이터 수집 진행해서 rate 변화의 차이가 있는지 확인해줘".

| 시각 (12-08) | 단계 | 결과 |
|---|---|---|
| 22:34:41 | `chainwatch.hold` + 감시자 pid 967868 TERM | 22:34:58 `cycle 1 finished : exit=code 0`, 22:34:59 DAQ 프로세스 0, 포트 비어 있음 |
| — | run 4479 마감 | DB 21:23:31 ~ 22:34:41, onlbit 1, nfadc 98,404 / 4,269.46 s = 23.05 Hz, nsadc 97,600, 마감 USB 0·0·0, FADC 72 = PRD 72 |
| 22:35:07~14 | `src/NOTICE_CODE_RUN.sh` | rc 0 (7 s), 오류 0, SADC pedestal 439~467 |
| 22:35:24 | usbreset ×2 | rc 0 · 0, lsusb 3 종 |
| 22:35:24~22:38:51 | 확인 런 1 (`--no-db --run 999999`, 3 분) | rc 0, ★ DRAM `is aligned` 0 / Fail 8, USB 0·0·0, FADC 4,012 / 177.4 s = 22.6 Hz · SADC 22.6 Hz |
| 22:39:04 | usbreset 3 회째 | rc 0 |
| 22:39:04~22:42:30 | 확인 런 2 | rc 0, DRAM 8 / Fail 0 (delay 5 4 4 4 3 3 3 3), USB 0·0·0, FADC 4,148 / 178.6 s = 23.2 Hz |
| 22:42:40 → 22:42:52 | tmux %2 감시자 재기동 (pid 1150638) → **run 4480** | DRAM 8/8 (감시자 DRAM check 22:47:40) · MTHRF 4 · MTHRSM 4 · THR/PID/MTHR/TSW 줄이 4479 와 동일 · USB 0·0·0 · CONFIG 사본 동일 |
| 22:43:55 · 22:44:04 | hold 삭제 · `/Data_ssd/RAW/999999` 삭제 | |
| 22:50:02 | chainwatch `rotate` 4479 -> 4480 (간격 493 초) | 책임자만 메일 rc 0 |

전원 재투입(PDU)은 하지 않았다. DRAM 은 12-06 과 같이 usbreset 3 회째에 맞았다(NOTICE 뒤 첫 확인 런은 0/8 — 여섯 번째 재현).

| (Hz, n = 켜진 SADC 비트 수, 서브런 0 제외) | run 4478 (수리 전, 55,260 s) | run 4479 (수리 뒤 · 초기화 전, 4,200 s) | run 4480 (초기화 뒤, sub 1~16 = 960 s) |
|---|---|---|---|
| 전체 | 14.501 ± 0.016 | 22.934 ± 0.074 | 23.621 ± 0.157 (전체 3,720 s 로는 22.309 Hz, 아래 이어서) |
| n<4 | 0 | 0 | 0 |
| n=4 | 12.100 ± 0.015 | 19.868 ± 0.069 | 20.473 ± 0.146 |
| n=5 | 0.755 ± 0.004 | 1.291 ± 0.018 | 1.380 ± 0.038 |
| n=6 | 0.583 ± 0.003 | 0.692 ± 0.013 | 0.732 ± 0.028 |
| n≥7 (뮤온형) | 1.063 ± 0.004 | 1.083 ± 0.016 | 1.035 ± 0.033 |
| n=4,5 판 8·12·13 낌 | 0.924 ± 0.004 | 7.606 ± 0.043 | 7.808 ± 0.090 |
| n=4,5 판 8·12·13 안 낌 | 11.932 ± 0.015 | 13.553 ± 0.057 | 14.045 ± 0.121 |

- 10 서브런 블록의 '안 낌' 율 : 4479 13.04 · 12.96 · 14.05 · 13.72 · 13.82 · 13.95 · 13.33 (각 ± 0.15), 4480 13.69 (sub 1~10) · 14.63 ± 0.20 (sub 11~16). 블록 사이 흩어짐이 통계 오차보다 크다(4479 안에서 12.96~14.05).
- 4480 − 4479 마지막 20 서브런 : 전체 +0.844 ± 0.209 Hz, '낌' +0.412 ± 0.120, '안 낌' +0.407 ± 0.161, n≥7 −0.052 ± 0.045. 통계상 조금 높으나 4479 안의 블록 흩어짐 범위다.
- **판정** : NOTICE + usbreset 재초기화 전후로 율과 n 분포가 같다 -> 단자 수리 뒤의 14.5 -> 23 Hz 증가는 보드 상태(메모리) 탓이 아니라 실제 신호 변화다. 12-06 의 트리거 고장(재초기화로 37.6 -> 1.3 Hz, n<MTHRSM 사건 다수)과는 다른 모양이다 -- 지금은 n<4 사건이 전후 모두 0.
- '판 8·12·13 안 낌' 의 +1.6~2.1 Hz (11.93 -> 13.55 -> 14.05) 는 초기화 뒤에도 그대로라 역시 보드 상태가 아니다. 원인 미상 -- 후보(추정) : 작업 때 HV 를 내렸다 올렸다면 이득 변화, 실험실 온도. 사용자에게 HV 조작 여부를 물어 둔 상태(답 대기).
- faultwatch : 22:2x 에 넣은 잠정 문턱(`4:4.2:8.5`)에서 run 4480 첫 묶음(sub 1~9) early 2.559 Hz · n45 21.42 Hz -> OK.
- 남은 것 : HV 조작 여부 답 -> '안 낌' +1.6~2.1 Hz 원인 · run 4480 이 쌓이면 같은 비교를 큰 표본으로 · 위 §11.248 남은 것 그대로.

**이어서 (12-08 23:45 ~ 12-09 00:2x) — HV 30 채널 원격 off/on 시험 · run 4481 · ★ 미상 증가분은 PMT 33(판 7) 의 빛/잡음.** 정본 `/Data_ssd/LOG/harness/20261208_orchestrator_reinit.log` 끝 · HV `/Data_ssd/LOG/hv-20261208/` (`hv-cycle.log` · `status-{before,off,after}.tsv` · 도구 `hvctl.c`/`hvctl`) · 비교 `/Data_ssd/LOG/cave-20261203/connfix-20261208/reinit/` (`reinit_cmp_hv.out` · `bitoff_cmp.out` · `p7_cmp.out` · `p33_shape.out`). 메일은 보내지 않았다(원인 확인 전, 사용자가 현장을 확인한 뒤 따로 판단). 위 질문의 사용자 답 : 단자 작업 때 HV 는 건드리지 않았다.
사용자 원문 (12-08 23:4x) : "아직 안해봤어, 지금 HV는 내렸다가 다시 올려볼께, 데이터 수집 종료해줘" -> "니가 접속해서 HV 내렸다가 다시 올려볼래? 실행파일은 caengeco2020 인데, 결국 터미널 접속해서 각 채널 HV 를 PW on/off 하는거 거든? 접속 아이피는 192.168.0.39 이고 … 해보고 알려줘" (계정 문구는 적지 않는다).

| 시각 | 단계 | 결과 |
|---|---|---|
| 12-08 23:45:31 | `chainwatch.hold` + 감시자 pid 1150638 TERM | 23:45:53 exit 0, DAQ 프로세스 0, 포트 비어 있음. run 4480 : DB 22:42:51 ~ 23:45:31, onlbit 1, nfadc 84,568 / 3,758.61 s = 22.50 Hz, nsadc 84,288, 마감 USB 0·0·0, FADC 63 = SADC 63 = Merged 63 = PRD 63 |
| 23:48~23:49 | HV 크레이트 접속 확인 (SY4527 192.168.0.39, USB 랜 enp0s20f0u1u4) | 열린 포트 80 · 2527 · 4527 · 5064 · 5075 (22·23 닫힘). 이 PC 의 CAENHVWrapper v7.5 (`/usr/local/lib/libcaenhvwrapper.so`)로 TCP 접속 -- GECO GUI(sudo 필요)는 쓰지 않음. 슬롯 4 · 8 = A7435SN (24 ch, −3.5 kV) |
| 23:49 | 상태 스냅숏 (읽기 전용) | 켜진 채널 30 (슬롯 4 ch 1~14·16, 슬롯 8 ch 0~7·9~15 = 비토 PMT 30 개, 이름 `#판-PMT`), V0Set 1,663~2,212 V, IMon 703~1,006 µA, RUp/RDWn 50 V/s, Status 전부 0x1. 꺼진 채널 18 |
| 23:49:48 -> 23:50:35 | 그 30 채널 Pw off | 23:50:35 최대 VMon 3.9 V, 23:51:49 전 채널 0 V · Status 0x0 |
| 23:51:49 -> 23:52:42 | 같은 30 채널 Pw on | 23:52:42 전 채널 Status 0x1 · \|VMon − V0Set\| ≤ 2 V, 트립 없음. 전후 VMon·IMon 동일(예 #8-10 2167.9 V · 985.51 -> 985.40 µA), 원래 꺼져 있던 18 채널 불변. 전압 설정값은 건드리지 않음 |
| 23:52:56 | tmux %2 감시자 재기동 -> **run 4481** | DRAM 8/8 (감시자 DRAM check 23:57:56) · MTHRSM 4 · THR/PID/MTHR/TSW 줄이 4480 과 동일 · USB 0·0·0 · CONFIG 사본 동일 |
| 23:54:11 | hold 삭제 | |
| 12-09 00:00:02 | chainwatch `rotate` 4480 -> 4481 (간격 458 초) | 책임자만 메일 |

**결과 1 -- HV 조작 뒤 계수율** (Hz, n = 켜진 SADC 비트 수)

| | run 4478 (단자 수리 전) | run 4479 | run 4480 (전체 3,720 s) | run 4481 (HV 조작 뒤, sub 1~16 = 960 s) |
|---|---|---|---|---|
| 전체 | 14.501 ± 0.016 | 22.934 ± 0.074 | 22.309 ± 0.077 | 25.042 ± 0.162 |
| n=0~3 | 0 | 0 | 0 | 0 |
| n=4 | 12.100 | 19.868 | 19.334 ± 0.072 | 21.349 ± 0.149 |
| n=5 | 0.755 | 1.291 | 1.230 ± 0.018 | 1.855 ± 0.044 |
| n=6 | 0.583 | 0.692 | 0.702 ± 0.014 | 0.759 ± 0.028 |
| n≥7 (뮤온형) | 1.063 | 1.083 | 1.043 ± 0.017 | 1.078 ± 0.034 |
| n=4,5 판 8·12·13 낌 | 0.924 | 7.606 | 7.373 ± 0.045 | 8.382 ± 0.093 |
| n=4,5 안 낌 | 11.932 | 13.553 | 13.191 ± 0.060 | 14.822 ± 0.124 |

- run 4480 의 10 서브런 블록 전체율 : 23.31 · 23.82 · 22.08 · 22.20 · 21.57 · 22.11 (초기화 직후 16 분의 23.6 Hz 는 높은 구간이었다). run 4481 의 5 서브런 블록 : 24.24 · 25.77 · 24.91. 첫 1 분 heartbeat ar 28.8 Hz.
- 켜진 S_ADC 중앙값(뮤온형)의 30 채널 중앙 비 : 4480/4479 0.999 · 4481/4480 0.977 (4481 은 뮤온형 1,035 사건뿐 -- 채널별 값은 거칠다. ch19 PMT 28 988 -> 606 등 Type B 몇 채널이 낮게 나왔으나 표본이 작아 판정하지 않음).

**결과 2 -- ★ '원인 미상' 증가분의 정체 : PMT 33 (ch13, 판 7) 이 단자 작업 시각부터 빛(또는 잡음)을 보고 있다.**
- 기록된 전체 사건 중 ch13 이 '비트 꺼짐 & S_ADC > 50' 인 비율 : run 4478 **1.35 %** -> 4479 **35.18 %** -> 4480 **38.36 %** -> 4481 **30.25 %**. 뮤온형 사건만 봐도 1.58 -> 11.26 -> 13.69 -> 11.59 %. 다른 29 채널은 0.3~3 % 로 변화 없음(같은 판 짝 ch12 PMT 12 는 0.73~0.83 %).
- ch13 비트 꺼진 사건의 S_ADC 분포 : 4478 은 10~20 에 봉우리(0~40 언덕), 50 초과 1.6 %. 4479~4481 은 0~10 에 27~29 % + 30~100 에 넓게 퍼진 더미(75~100 구간 17~28 %), 평균 18.2 -> 43.7~45.6. 좁은 봉우리의 이동이 아니라 넓은 분포이고, 런 시작 pedestal 은 그대로다(TCB 로그 SADC ch14 = 449 : run 4475 · run 4481 같음) -> 기준선 이동이 아니라 빛(또는 잡음 펄스)형. 11-02 야외에서 본 판 7 PMT 33 쪽 빛샘(§11.226 '0~100 평평한 더미 + 100 위 꼬리, 짝 PMT 12 는 덜')과 같은 모양.
- 비트율 : ch13 PMT 33 2.489 -> 4.604 -> 4.547 -> **6.899 Hz**, 짝 ch12 PMT 12 2.167 -> 2.937 -> 2.888 -> 2.811 Hz.
- 'n=4,5 · 판 8·12·13 안 낌' 을 판 7 로 가르면 (Hz) :

| | 4478 | 4479 | 4480 | 4481 |
|---|---|---|---|---|
| 판 7 채널(ch12 또는 ch13) 낌 | 1.554 | 2.423 | 2.416 | **3.959** |
| 그중 판 7 두 PMT 모두 | 1.218 | 1.413 | 1.409 | 1.293 |
| 판 7 안 낌 | 10.378 | 11.130 | 10.775 | 10.863 |

  -> 늘어난 것은 'PMT 33 혼자 켜진 채 다른 3 비트와 합쳐 4 가 된' 사건이다. 단자 수리 뒤의 미상 +1.6 Hz 가운데 +0.87 Hz, HV 조작 뒤 +1.6 Hz 가운데 +1.54 Hz 가 이 몫.
- 시작 시각 : run 4478(12-08 20:55 까지)에는 없고 run 4479(21:23~) 첫 블록부터 35 % -> 사용자가 실험실에 들어가 단자 작업을 한 때와 겹친다. PMT 33 은 HV 채널 이름 `#7-33` 으로 PMT 10(`#8-10`) 바로 옆(같은 쪽).
- **해석(추정)** : 실험실 조명이 켜져 있거나, PMT 10 단자를 만지며 옆의 PMT 33 쪽 차광(11-15 에 사용자가 한 판 7 차광)이 흐트러졌다. 사용자 현장 확인 대기(조명 끄기 · 판 7 PMT 33 쪽 차광 확인 -> 10 분 자료로 ch13 비율이 1 % 대로 돌아오는지 본다). (→ 12-09 00:45 케이블을 다시 끼우자 해소, 아래 이어서)

**판정.** ① 초기화(NOTICE·usbreset)도 HV 조작도 계수율을 14.5 Hz 로 되돌리지 않는다 -- 증가의 큰 몫(+6.7 Hz)은 PMT 10·23·21 회복에 따른 실제 변화. ② '미상' 몫은 주로 PMT 33 의 빛/잡음. ③ HV 를 내렸다 올린 직후 PMT 33 비트율이 더 올랐다(4.5 -> 6.9 Hz).

**남은 것.** 사용자 현장 확인(실험실 조명 · 판 7 PMT 33 쪽 차광) -> 10 분 자료로 ch13 비트 꺼짐 & S_ADC>50 비율 재확인(`connfix-20261208/reinit/bitoff_cmp.py` 꼴) · 판 7 쪽을 막은 뒤 율이 14.5 Hz 쪽으로 내려오는지 · 위 §11.248 남은 것 그대로 · `hvctl` 저장소 이전과 빛샘 상시 감시(§6). run 4481 은 수집 중(다음 교체 12-09 23:52 경).


**이어서 (12-09 00:3x ~ 01:0x) — 채널 대응 재확인 · HV 상승은 40 분 만에 복귀 · 케이블을 다시 끼우자 ch13 이상 해소 (run 4482).** 정본 `/Data_ssd/LOG/harness/20261208_orchestrator_reinit.log` 끝 · `/Data_ssd/LOG/cave-20261203/connfix-20261208/reinit/` (`chan_cmp_4480_4482.out` · `chan_cmp_4480_4481.out` · `p33_4482.out` · `side_check.out`, 도구 `chan_cmp.py A B`). 메일은 보내지 않았다(사용자가 무엇을 다시 끼웠는지 아직 말하지 않음). 사용자 발언 : "PMT 33은 채널 13이 아니야 채널 12로 기록되어있거든? 패널 7번에 달린거라면 채널 12일텐데?" · "다시 케이블 끼웠어 데이터 수집 정지한뒤 다시 재개해서 확인해줘".

**A. 채널 ↔ PMT 대응 재확인.** 설정 파일 PID 줄(63 행, 10-16 '지금 케이블 순서') · TCB 로그 PID 블록 · PRD `S_PmtID` 세 곳이 같다 : 0 부터 센 ch12 = CID 13 = PMT 12, ch13 = CID 14 = PMT 33 (판 7), ch14·15 = PMT 7·10 (판 8), ch16·17 = PMT 19·8 (판 9). 즉 DAQ 기록상 PMT 33 은 0 부터 세면 13 번이다. 다만 이것은 설정에 적힌 이름표이고 사용자 기록에는 PMT 33 이 '채널 12' 라고 한다 -- **어느 번호 체계인지, 실제 배선이 이름표와 다른지는 미확정**(사용자 답 대기). 원격 확정 방법 : HV `#7-33`(슬롯 8 ch 6) 하나만 잠깐 껐다 켜서 DAQ ch12/ch13 중 어느 쪽이 조용해지는지 (HV 조작이라 사용자 승인 필요).
- ★ 새로 본 것 (`side_check.out`) : 뮤온형 사건에서 판마다 ln(A_짝수ch / A_홀수ch) 의 이웃 판 상관 -- 판 1-2 +0.87 · 2-3 +0.84 · 3-4 +0.83 · 4-5 +0.87 · 5-6 +0.85 · **6-7 −0.82** · 7-8 +0.81 · 8-9 +0.82 (수리 뒤 4479+4480+4481), 한 칸 건너 5-7 −0.82 · 6-8 −0.75 · 7-9 +0.80. 수리 전 4478 · 야외 4455 도 같은 부호(6-7 −0.83 · −0.84). -> **판 7·8·9 는 판 1~6 과 짝수/홀수 채널의 방향(어느 쪽 끝의 PMT 가 짝수 채널인가)이 반대다.** 야외에서도 같으므로 오래된 배선 상태다. 이름표가 뒤바뀐 것인지 실제로 반대쪽 끝에 달린 것인지는 이 자료로 못 가른다. ch13 은 ch15(12-08 에 단자를 옮긴 채널)와 같은 쪽 끝이다.

**B. HV 조작 뒤 상승은 일시적이었다 (run 4481 전체, sub 1~52).** DB : 12-08 23:53:08 ~ 12-09 00:45:16, onlbit 1, nfadc 77,436 / 3,125.4 s = 24.78 Hz. 10 서브런 블록 전체율 25.01 · 24.28 · 23.44 · 22.50 · **28.07** Hz, ch13 비트율 6.92 · 5.96 · 4.00 · 4.09 · 10.19 Hz, ch12 비트율 2.77 · 2.88 · 2.91 · 2.81 · 7.88 Hz. -> HV 를 올린 뒤 40 분 동안 HV 조작 전 수준(run 4480 22.3 Hz, ch13 4.5 Hz)으로 내려왔다. 마지막 블록(00:35~00:45 경)의 상승은 판 7 두 채널이 함께 오른 것으로, 사용자가 케이블을 다시 끼우던 시간으로 본다(추정). 4481 전체로 Type B 채널 S_ADC 중앙값은 4480 대비 0.86~1.18 (N 175~341) -- 앞서 16 분 자료에서 보인 ch19 0.61 등은 표본이 작아서였다.

**C. 케이블을 다시 끼운 뒤 (run 4482).** 00:45:16 hold + 감시자 pid 1280948 TERM -> 00:45:32 exit 0, 마감 USB 0·0·0 -> 00:45:33 재기동 -> run 4482 (DRAM 8/8, 감시자 DRAM check 00:50:33, MTHRSM 4, USB 0·0·0, CONFIG 사본 동일) -> 00:46:48 hold 삭제. NOTICE·usbreset 없음.

| ch13 (설정상 PMT 33, 판 7) | run 4478 (작업 전) | run 4480 | run 4481 | run 4482 (sub 1~8, 480 s) |
|---|---|---|---|---|
| 비트 꺼짐 & S_ADC>50, 전체 사건 [%] | 1.35 ± 0.01 | 38.36 ± 0.17 | 28.68 ± 0.17 | **3.00 ± 0.17** |
| 같은 것, 뮤온형(n≥7) [%] | 1.58 ± 0.05 | 13.69 ± 0.55 | 11.40 ± 0.56 | **1.79 ± 0.59** (N 503) |
| 비트 꺼진 사건 S_ADC p50 · p90 · p99 | 18 · 33 · 62 | 49 · 86 · 95 | 39 · 79 · 171 | 25 · 46 · 68 |
| 비트율 [Hz] | 2.49 | 4.55 | 6.23 | 3.48 |

- 서브런별(4482) 3.1 · 3.0 · 3.2 · 3.3 · 3.6 · 2.9 · 2.9 · 2.0 %. -> 큰 이상 성분은 사라졌다. 기준선 언덕이 조금 높은 것(중앙 18 -> 25)만 남았다.
- 전체 계수율 run 4482 21.26 Hz (480 s, 뮤온형 1.048 Hz) -- 4480 22.31 Hz · 4479 22.93 Hz 보다 약 1 Hz 낮다(ch13 몫이 빠진 크기). heartbeat ar 21.62 Hz (daqtime ~14 분).
- 나머지 29 채널 : 비트율 0.92~1.06 배(4480 대비), 지연 변화 없음. ch15·22·25 (PMT 10·23·21) 지연 0 유지.
- **해석(추정)** : 이상 신호는 빛이 아니라 그 채널의 케이블 접촉 문제였을 가능성이 크다 -- 사용자가 케이블을 다시 끼우자 사라졌다. 어느 케이블·단자를 다시 끼웠는지는 아직 듣지 못했다. 앞 단락의 "빛 또는 잡음 · 조명/차광" 추정은 이 결과로 '접촉 불량 쪽' 으로 기운다.

**D. 오늘 밤의 런.** 4478 (~20:55) -> 4479 (21:23~22:34, 23.05 Hz) -> 4480 (22:42~23:45, 22.50 Hz) -> 4481 (23:53~00:45, 24.78 Hz, HV 조작 뒤) -> 4482 (00:45:4x~, ~21.5 Hz, 수집 중, 다음 교체 12-10 00:45 경).

**남은 것.** 사용자 기록의 채널 번호 체계('채널 12' = 0 기준 ch12 인가, 1 기준인가) · 무엇을 다시 끼웠는지 · 판 7·8·9 방향이 판 1~6 과 반대인 것의 의미(위치 재구성·스택 분석에 영향) · PMT 23·21 비트 비율(0.742 · 0.881) 재확인 · faultwatch 잠정 문턱(early `4:4.2:8.5`) · 동굴 MPV 재측정 · 전문가 목록에 결과를 알릴지 · 자료의 4479~4481 은 ch13 이상 구간(분석에서 표시할 것).

#### 11.247 ★★ 12-08 오후 : faultwatch cron 가동 (코드 갈래 11 회째) · 4474 재병합 94,208 사건 · 스택 정의 제안(미채택) · PMT 10·23·21 슬라이드 · ★ 분석 트리 `essential/` -> `Essential/` 로 모니터링 DST·metrics 가 멈춤 (사용자 요청 12-08 15:2x)

정본 : `/Data_ssd/LOG/harness/20261208_code-engineer_faultwatch.md` · `…_code-reviewer_faultwatch.md` · `…_daq-incident-responder_remerge-4474.md` · `…_monitor-analyst_stack-definition.md` · `…_monitor-analyst_delayed-channels.md`. 수치는 거기서. 메모리 `faultwatch-cron.md` · `analysis-tree-dependency-break.md` · `cave-delayed-channels.md` · `cave-mthrsm4-vertical-selection.md` · `cave-lab-lowrate.md`.

사용자 원문 (12-08 15:2x) : "다음사항들을 진행해줘 1. 재발 감시(fault-watch.sh)를 정기적으로 돌리고 알람을 걸어줘 2. run 4474를 다시 병합해 94,209사건을 살려줘 3. MTHRSM 4 분석에 쓸 수직 스택 판과 '판이 켜짐' 기준에대해서 제안해줘 4. PMT 10·23·21 케이블 현장 확인(동굴에서만 약 210 ns 늦음)을 위한 문제점을 정리한 슬라이드를 만들어줘 5. GitHub push 완료했어 6. Gmail 앱 비밀번호 업데이트 하는 법 알려줘". 수집 run 4478 은 내내 무접촉.

**① faultwatch (§11.246 의 `fault-watch.sh` 를 정식화).** 구현 2 회전 -> 검토 2 회전 승인. 커밋 `ff41cd4` `373533d` `20dc42b` `7344c63` `f43ae52` `62461f8` (a040069 다음), push · 운영 pull 16:0x (알람 없을 때).
- `scripts/faultwatch.sh` + `tools/faultwatch/FwExtract.C` : SADC 원시 파일을 읽기 전용으로 서브런마다 세어 10 서브런 묶음의 low(n<MTHRSM) · early(n≤5 피크 <450 ns) · late(n≥8 피크 중앙 ≥648 ns) 로 OK/WARN/ALARM 판정. 문턱표(M4·M6)·근거는 구현 보고서. ALARM 연속 2 묶음 -> `trigger_fault`(알람+메일, 이어지면 6 h 마다), 알린 뒤 OK 연속 2 -> `trigger_fault_resolved`, 추출기가 6 회 연속 진전 없으면 `faultwatch_stuck`(책임자만). **자동 복구는 없다(알림만).** 상태·표 `/Data_ssd/LOG/faultwatch/`.
- 운영 `config/notify.params` : `mail_expert_events` 끝에 `trigger_fault trigger_fault_resolved` (백업 `.bak-20261208-faultwatch`). `faultwatch_stuck` 은 넣지 않음.
- 가동 : `cd / && env -i` 로 `--dry-run` -> `--no-notify` 따라잡기 -> `--status` : run 4478 sub 1~959, 96 묶음 전부 OK (low 0.0000 Hz · early 1.39~1.64 Hz · late 0~1.45 % · n4~5 12.6~13.3 Hz · n7+ 1.02~1.11 Hz), `build/extract.log` 0 바이트. 운영 디렉터리에서 `--install-cron` -> crontab `*/10 * * * * …/scripts/faultwatch.sh` (백업 `~/crontab.bak-20261208160336`).
- 시험 : faultwatch 82/82 · daq-notify-queue 52/52 · chainwatch-runchange 52/52. 실자료 재생 : 4475(고장) 136 묶음 전부 ALARM, 4474 첫 `trigger_fault` = 묶음 85 (12-05 13:42~13:53, 실제 상승 13:43 과 맞음), 4477·4478 전부 OK.
- ★ **실물 고장에서의 첫 동작은 아직 못 봤다** (재생·시험까지). m4 에서 고장이 어떻게 보일지는 실측이 없고 m4 early 문턱은 정상 분포에서 멀리 둔 값이다(추정).
- 리뷰 1 라운드가 재현으로 잡은 막는 지적 1 : state 를 지우거나 heartbeat 런이 4478 -> 4476 -> 4478 로 오가면 subruns.tsv 에 같은 (run, sub) 행이 두 번 들어가 율이 2~3 배로 부풀고 거짓 `trigger_fault` 가 전문가 목록으로 나간다 (early 1.39 -> 2.79 Hz, 왕복에서 5.5~5.95 Hz 로 알람 문턱 5 를 넘어 실제 호출됨). 새 런 시작 때 그 런의 줄을 지우고 묶음 합산은 마지막 줄만 쓰게 고쳤다. 검토자가 파일을 못 써서 오케스트레이터가 보고서를 옮겨 적었다.
- ★ late 의 지연 채널 15·22·25 제외와 648 ns 는 지금 동굴 배선(④)에 묶인 값 — PMT 10·23·21 케이블을 고치면 `faultwatch_skip_channels` · `faultwatch_late_ns` 를 다시 정할 것.

**② run 4474 재병합 (사용자 승인 사항, 15:37~15:44).** hold 없이 런 디렉터리 밖(`/Data_ssd/LOG/remerge-4474/`)에서 FADC sub 998~1133 을 sub 997 표지 carry(1052,696,107790)에서 다시 merge·production -> 검증 -> rsync + 체크섬 -> 스테이징 -> rename.
- PRD 109,043 -> **203,251 (+94,208)**. 목표 94,209 와의 차 1 은 sub 1097 의 FADC 사건 하나가 SADC 짝이 없어서. sub 1134~1439 는 SADC 가 없어(트리거 번호로 확인) 0 사건 그대로(영구 손실).
- 검증 합격 : merge·production 136 개 rc 0, 서브런별 PRD == Merged, 트리거 번호·시각·중복·순서 대조 전부 0, 12-06 cave-replay 산출물과 95,552 사건 일치(내용 다른 사건 0), 옛 PRD 0~998 도 같은 내용. 런 디렉터리 PRD·Merged·PNG 각 136 개와 로그 408 개 교체, 옛 파일 816 개 `old/` 보관(되돌리는 법은 보고서 8 절). runcheck 완결 1440/1440/1440/1440. DB 백업 `/Data_ssd/LOG/harness/runcatalog.db.bak-202612081544-before-4474-remerge` 뒤 runlog 한 줄.
- **뒤처리 미완** : `/scratch/RunSummary/cache{,_m2}/singles_004474_00998.root` 를 `…stale-4474-20261208/` 로 옮기고 `run-summary.sh --force --list 4474` 는 rc 0, **DST·metrics 재계산은 ⑤ 때문에 rc 1** -> 4474 의 DST/metrics 행은 옛 값 그대로. 시트 Y2026B 4474 행 PRD(GB) 칸(0.1)은 안 고쳤다(지금 약 0.25 GB). 동굴 비교 v3 보고의 4474 포함분은 다시 볼 것.

**③ 수직 스택·'판 켜짐' 제안 (분석만, ★ 사용자가 아직 채택하지 않았다).** 권고 1 안 : 스택 = Type A 판 1~9 (ch0~17), 판 켜짐 = √(A·B) ≥ 0.3·√(MPV_A·MPV_B) (동굴 MPV, 비트 안 씀), 9 장 전부 켜짐 -> run 4477 164.5 ± 1.4 mHz (24 h 14,203 사건). 근거 요지(수치는 보고서·`/Data_ssd/LOG/cave-20261203/stackdef-20261208/`) :
- 판 동시 행렬이 야외 4455 와 같은 꼴(P(2|1) 95 % 대 97 % 등), 비트 정의는 판 8 을 12 % 잃고(PMT 10 지연) geo 정의는 99.6 %. 끝판 1·9 의 ~85 % 는 기하(야외도 87 %).
- MTHRSM 4 가 더한 n=4 집단(11.7 Hz)은 **뮤온이 아니다** — √(A·B)/MPV 중앙 0.28(뮤온 ~1.0), 판 1~4 짝에 몰림, 시간별 율이 포아송보다 흩어짐(χ²/ndf 201/22). 정체(감마·상관 잡음)는 미확정. 9 장 전부 선택은 이를 다 뺀다.
- 율은 MTHRSM 4/6 과 12-05 고장 구간에 무관(4476 m6 163.2 · 4475 고장 20 서브런 169 ± 12 mHz). B 스택 3 장은 m6 에서 4~5 배 낮아 동굴 m6 런의 B 율은 쓰지 말 것. 동굴의 판 12·13 은 같은 스택의 다른 두 판이 켜진 사건 중 45.8 · 46.3 % 만 켜져 기하상 절반쯤 비껴 있는 것으로 보인다(추정, 현장 확인).
- 시각 컷은 채널 오프셋(PMT 10·23·21 +208~216 ns)을 빼고, 비트가 꺼진 채널은 피크 시각이 없다.
- **사용자에게 물을 것 5 개**(보고서 끝) : 판 1 이 위인지·판 간격 / B1·B2 위치와 판 12·13 비껴 놓임 / '모든 판' = A 9 장 전부냐 안쪽 2~8 이냐 / 판 1~4 쪽 방사선원 / PMT 10·23·21 케이블.

**④ 지연 채널 현장 확인 슬라이드 (→ 12-08 21:23 단자 수리로 해소, §11.248).** 덱 14 장(비공개, Slides, Version 7) `https://claude.ai/artifact/2eQZ7SnfH5MW7uarodW4ug`, 소스 `/Data_ssd/LOG/cave-20261203/chandelay-20261208/deck/` (미리보기 넘침 0), 근거 `…_monitor-analyst_delayed-channels.md`. 새로 확인된 것 :
- 지연은 야외 마지막 런 4469(11-30)까지 0(−3~+1 ns), 동굴 첫 런 4470(12-03)부터 4478 까지 +201~+222 ns (PMT 10 +211 · PMT 23 +207 · PMT 21 +220). 12-04 의 PMT 1/11/17 케이블 수리 전후 같다. 0 ns 성분 없음(고정 지연, 진폭 무관).
- S_ADC 중앙값 0.25~0.32 배(601 -> 172 · 292 -> 94 · 844 -> 215), 짝 PMT 는 그대로. 짝 켜졌을 때 자기 비트 0.989 -> 0.879 · 0.830 -> 0.470 · 0.909 -> 0.705 (판별기 곡선은 야외와 같고 크기가 문턱 100 근처로 내려온 탓).
- 입력 뒤바뀜·설정 배제(자기 판 짝과 0.994~0.999 동반, 설정은 MTHRSM 한 줄 차이, DLY 30 채널 944). 남는 가설 = 긴 케이블/중간 장치(208~224 ns ≈ 동축 41~44 m, 산술일 뿐). 크기 감소가 지연 탓인지 경로 감쇠 탓인지는 지금 못 가른다 -> 현장 확인 6 단계와 합격 기준(지연 0 ± 10 ns · S_ADC 야외 ±25 % · 비트 ≥ 0.95/0.80/0.90)은 보고서. 선을 건드리기 전 `touch /Data_ssd/LOG/chainwatch.hold`.

**⑤ ★ 분석 트리 이름 변경으로 모니터링 2·3 단계가 컴파일되지 않는다 (12-08 13:41 부터).** 다른 계정(ojk)의 `/home/ojk/analysis3/essential/` 이 `Essential/` 로, `helper_functions.cc` 가 `HelperFunctions.cc` 로 바뀌었다(폴더 mtime 13:41, CamelCase 재편). `tools/monitor/RenePrdSingles.h` · `BuildRateTrend.C` · `rate-trend.sh` · `ibd-summary.sh` 의 기본 경로가 옛 이름이라 `dst-build` · `metrics` 가 'file not found' 로 rc 1 (15:54 실측, `/Data_ssd/LOG/remerge-4474/monitor-refresh.log`). §0.0 '분석 트리 의존' 경고가 실제로 난 첫 사례다.
- 스크래치 사본에서 새 경로로 BuildMonitorDst · BuildMetrics · BuildDaily · BuildRateTrend 가 **컴파일되는 것**은 확인했다. **그러나 헤더 내용이 바뀌었다** — 09-10 사본(`/home/ojk/analysis3_refpair/essential/AnalysisCondition.h`)과 견주면 `S1_E_MAX_MEV` 12.0 -> 10.0, 새 상수 `MUON_VETO_US 500` · `SADC_MU_ADC 1000` · `ECHO_*` · `FLASHER_E_MAX_MEV` · `PSD_SHORT_*`, NPE↔MeV 환산이 조회표(npe_lut) 방식으로 바뀜. 09-10 사본이 오늘 직전 판과 같은지는 확인 못 함(ojk 저장소 git 기록은 읽지 않았다).
- 경로만 바꾸면 prompt 창과 환산이 조용히 달라지므로 **바꾸지 않았다. 사용자 결정 대기** : (가) 새 트리를 따른다 + 전 런 DST 재생성으로 일관성 / (나) 옛 판을 저장소에 동결 / (다) 분석 담당자와 협의.
- 영향 : 수집 · postrun · dataflow · faultwatch · chainwatch · GoodRuns 시트는 무관. websummary cron 은 새 완결 런이 생기는 12-09 00:3x(run 4478 마감 뒤)부터 dst-build 단계 [FAIL] 로 멈추고 책임자 알림 한 번(큐), 웹 표·DAQ_runsummary 시트가 4477 에서 멎는다. 동굴 런은 VETO 전용이라 IBD 지표 자체는 0 이다.

**⑥ GitHub push** : 사용자가 밀어 origin/main = a040069 확인(15:2x), 이후 62461f8 까지 Claude 가 push(캐시 유효). **⑦ Gmail 앱 비밀번호** : 방법을 안내했다(계정 보안 활동 승인 -> 2 단계 인증 -> myaccount.google.com/apppasswords 16 자리 -> `config/notify.params` 백업 뒤 `smtp_pass` 교체 -> `send_mail.py --to routine` 시험, 안 되면 DisplayUnlockCaptcha). 아직 안 바뀜. 큐 105 통 대기(`/Data_ssd/LOG/MAILQ` 97 = routine 89 + both 8, `/scratch/MAILQ` 8) — 풀리면 한꺼번에 나가므로 낡은 것 보류를 제안했고 사용자 답 대기. (→ 12-08 17:2x 보류 71 통, 원인은 535, 아래 이어서)

**교훈.** ① 감시 표에 같은 (run, sub) 행이 두 번 들어가면 율이 배가 된다 — 리뷰가 재현으로 잡았다(시험은 변이를 넣어 확인). ② 재병합은 런 디렉터리 밖에서 만들어 검증한 뒤 rename 으로 갈아끼운다(PRD 가 비는 순간이 없다). ③ '분석 트리 의존' 은 다른 계정이 이름만 바꿔도 깨지고, 경로만 고치면 컷이 조용히 바뀐다 — 헤더 내용 대조가 먼저. ④ 동굴 n=4 사건(11.7 Hz)은 뮤온이 아니다 — 수직 스택 선택은 이를 빼는 쪽이 맞다(정체 미확정).

**남은 것.** 분석 헤더 가/나/다 결정(사용자) · 4474 DST·metrics 재계산과 시트 PRD(GB) · 스택 정의 채택과 물을 것 5 개 · PMT 10·23·21 현장 확인 후 faultwatch late 설정 재조정 · Gmail 앱 비밀번호와 큐 105 통 정리 · 외장하드 독(12-06 부터 USB 끊김 반복, 그대로) · faultwatch 후속(§6).

**이어서 (12-08 17:2x) — 낡은 큐 메일 보류 · rc=5 의 실제 원인은 비밀번호 거부(535).** 정본 `/Data_ssd/LOG/harness/20261208_orchestrator_mailq-hold.md`. 수집·하드웨어 무접촉, 코드 변경 없음, 메일은 보내지 않았다.
사용자 원문 : "권고대로 낡은 메일 보류 폴더로 옮겨줘" + 붙여 준 출력 `SMTP 발송 실패 (연결) : SMTPServerDisconnected: Connection unexpectedly closed` / `rc=5`.
- 보류 : 전문가용 2 통(12-04 23:59 케이블 문제 해결 · 12-06 22:38 계수율 이상)만 남기고 낡은 전문가용 6 + 책임자용 시트 등재 65 를 `/Data_ssd/LOG/MAILQ/held-20261208/` (`*.mail` 71 + `manifest.tsv` + `README.txt`) 로. `mailq-send` 잠금을 쥔 채 같은 파일시스템 안 `mv -T`. 큐 바로 밑 `*.mail` 만 보는 스크립트들이라 하위 폴더는 발송·집계 대상이 아니다. 되돌리기 `mv held-20261208/<파일>.mail ../` , 삭제는 사용자 확인 뒤에만.

| | 전 | 보류 | 후 |
|---|---|---|---|
| `/Data_ssd/LOG/MAILQ` | 97 | 71 | 26 (전문가용 2 + 책임자용 24) |
| `/scratch/MAILQ` | 8 | 0 | 8 |
| 합 | 105 | 71 | 34 |

- 보류한 것 : 전문가+책임자용 6(resumed 999999 · 4470 · 4472 · 4474, restart 4471, 12-04 16:33 동굴 보고) · 책임자용 sheetlog 65(백업 시트 등재 57 + 런 시트 등재 8).
- ★ **rc=5 는 연결 문제가 아니었다 — Gmail 이 비밀번호를 거부(535)하고 있다.** 17:29 메일 없이 로그인 대화만 단계별로 본 실측 :

| 시험 | 결과 |
|---|---|
| 실제 계정, AUTH LOGIN 단계별 | EHLO 250 -> AUTH LOGIN 334 -> user 334 -> pass `535 5.7.8 Username and Password not accepted` |
| 없는 계정(대조), AUTH LOGIN 단계별 | 같은 순서로 535 |
| 없는 계정, AUTH PLAIN 뒤 같은 연결에서 AUTH LOGIN | 첫 AUTH 535 -> 두 번째 AUTH 에서 `SMTPServerDisconnected` |
| 없는 계정, `smtplib.login()` | `SMTPServerDisconnected: Connection unexpectedly closed` (535 가 아니다) |

  `config/notify.params` 는 12-08 16:03 이후 변경 없음(`smtp_pass` 는 옛 값 그대로, 형식 16 자 소문자 영문). `smtplib.login()` 이 PLAIN 535 뒤 같은 연결에서 LOGIN 을 또 시도하고 Gmail 이 그 두 번째 AUTH 에서 끊어 535 가 가려진다. `tools/notify/send_mail.py` 가 그것을 망 실패(rc 5)로 분류하므로 문구가 '연결' 로 나오고, `mailq-send.sh` 는 rc 5 를 시도 횟수에 안 세 두 큐가 5 분마다 영원히 틀린 로그인을 되풀이(하루 약 576 회)하며, `netsync.sh` 의 smtp 검사는 587 TCP 만 봐서 'smtp=ok' 다.
  **§11.243 의 "535 가 아니라 무응답 끊김 → 계정 차단(추정)" 과 12-08 낮에 안내한 "rc=5 면 DisplayUnlockCaptcha" 는 같은 오독이었다.** 왜 11-27 01:37 부터 거부됐는지(앱 비밀번호 폐기 등)는 확인 못 함(추정).
- 남은 것 : (사용자) 새 앱 비밀번호(myaccount.google.com/apppasswords, 2 단계 인증 필요)를 `config/notify.params` 의 `smtp_pass` 에 넣으면 5 분 안에 34 통이 나간다(전문가 목록으로는 2 통). (코드, 사용자 결정) `send_mail.py` 가 인증 거부를 rc 4 로 내도록 고치되, 그대로면 `mailq-send.sh` 가 rc 4 를 세어 5 회 뒤 큐를 `failed/` 로 보내므로 인증 실패 때는 그 회차를 멈추고 세지 않되 알람·chainwatch `--status` 로 한 번 알리는 처리가 같이 필요(§6). 보류 71 통은 Gmail 이 풀린 뒤 되돌릴지 버릴지 사용자 결정.

**이어서 (12-08 17:39~17:45) — 새 앱 비밀번호로 메일 복구, 밀린 34 통 발송.** 정본 `/Data_ssd/LOG/harness/20261208_orchestrator_mailq-hold.md` 4 절. 수집·하드웨어 무접촉, 코드 변경 없음. 사용자가 새 앱 비밀번호를 `config/notify.params` 에 넣었다(내용은 적지 않는다).

| 시각 (12-08) | 사건 (`/Data_ssd/LOG/mailq-send.log`) |
|---|---|
| 17:35:02 | 마지막 실패 회차 (rc=5) |
| 17:39 | `config/notify.params` 수정 · 시험 발송 rc=0 (책임자) |
| 17:40:28 | `/scratch/MAILQ` 회차 종료 : 보냄 8 · 실패 0 |
| 17:41:34 · 17:45:22 | `/Data_ssd/LOG/MAILQ` 회차 종료 : 보냄 20 · 6 · 실패 0 |

- 17:45:26 두 큐 대기 0 · sending 0 · failed 0. 큐에 남겼던 34 통 전부 발송. 전문가 목록 + 책임자 2 통(수신 13 명씩) : "동굴 실험실 케이블 문제 해결 — 수집 재개 run 4474, 런 4470~4473 폐기" · "동굴 계수율 이상(12-05 13:43~) · run 4474 PRD 일부 손실 · 12-06 22:16 보드 재초기화로 정상 복귀 · 00:00 MTHRSM 4 전환 예약". 나머지 32 통은 책임자 1 명.
- 보류 71 통은 `/Data_ssd/LOG/MAILQ/held-20261208/` 에 그대로(발송 안 됨). 메일 공백 : 마지막 성공 11-27 00:37:13 -> 12-08 17:39 (약 11 일 17 시간).
- 오후 작업 보고(16:xx 에 rc=5 로 못 보낸 것, 새 본문 `/Data_ssd/LOG/harness/20261208_mail-afternoon-body-v2.txt`)를 책임자 1 명에게 보냄 : `send_mail.py --to routine` rc=0 (`--dry-run` 으로 수신자 1 명 확인 뒤 한 번만).
- 남은 것(사용자 결정) : `send_mail.py` 의 535 -> rc 5 오분류 수정(§6 백로그 그대로) · 보류 71 통 처분 · 새 알림 `trigger_fault` 를 전문가 목록에 공지할지. **→ 전부 완료 (12-08 21:0x~21:28, §11.248 ⑤⑥ : 71 통 `[지난 상황 · 발생 …]` 로 발송 71/0, 공지 13 명 rc 0, 인증 실패 rc 4 분류 배포).**

### 2026-12-06 — 동굴 계수율 이상(12-05 13:43~) · run 4474 PRD 손실 · 보드 재초기화로 복귀 · 자정 MTHRSM 4 전환 예약

#### 11.246 ★★ 동굴 FADC 계수율이 1.4 Hz 에서 30~50 Hz 로 올랐다 (12-05 13:43 경~) — SADC 가 못 따라와 run 4474 PRD 일부 손실 · 12-06 22:16 보드 재초기화(NOTICE + usbreset ×3)로 정상 복귀 · 00:00 MTHRSM 4 전환 예약 (사용자 지시 12-06 21:xx ~ 22:3x)

정본: `/Data_ssd/LOG/harness/20261206_orchestrator_reinit.log` (재초기화 작업 로그) · 확인 런 로그 `/Data_ssd/LOG/harness/confirm-20261206-{1,2}/` · 원인 분석 보고서 `/Data_ssd/LOG/harness/20261206_monitor-analyst_rate-rise.md` (12-06 23:26 완성, 아래 "이어서"). 수치는 거기서. 메모리 `cave-lab-lowrate.md` · `cave-mthrsm4-vertical-selection.md`.

사용자 원문 : 12-06 21:xx "rate 가 1에서 37까지 올랐네? 언제부터 올랐던 건지 확인해줘" · 22:1x "데이터 수집을 정지하고 DAQ 장비들을 초기화한뒤 다시 데이터 수집을 재개해줘, 여기는 동굴 안이라서 낮밤 내내 빛이 들어올수가 없어. 참고해" · 22:3x "rate 변화가 아무래도 이상하네, 필시 분석해야할 영역인 것 같아, 그리고 SADC 가 손실되는 부분이 rate 가 낮아서 그런거니깐 MTHRSM 를 6에서 4로 바꿔서 rate 를 올려서 데이터를 받자 나중에 수직으로 나란히 설치된 각 패널들에게 모두 트리거된 데이터들만 골라서 분석할 수 있도록 하면되니깐, 이부분 기억해서 분석할때 적용해줘. 비교를 위해서 지금 받고 있는거는 2시간정도그대로 받고 자정부터 새로 적용해서 런을 바꿔서 데이터를 받아보자".

**① 언제부터 올랐나.** 시작은 **12-05 13:43 경 (run 4474 서브런 ~845)**. 서브런별 n<=5 사건(켜진 SADC 채널 5 개 이하)은 평소 ~13/서브런인데 sub 845~849(파일 시각 13:43~13:47)에서 ~44, sub 850~854 는 평소, sub 855(13:53)부터 계속 높았고 sub 875~879(14:13~14:17)는 ~186. FADC 1 시간 평균 계수율 (Hz) :

| 시각 | 계수율 | 시각 | 계수율 | 시각 | 계수율 |
|---|---|---|---|---|---|
| 12-05 00~12 시 | 1.32~1.47 | 12-05 20 시 | 7.02 | 12-06 07 시 | 28.99 |
| 13 시 | 1.63 | 21 시 | 26.76 | 08 시 | 18.73 |
| 14 시 | 3.17 | 22 시 | 30.01 | 09 시 | 27.40 |
| 15 시 | 4.37 | 12-06 00 시 | 37.66 | 10 시 | 43.58 |
| 16 시 | 16.60 | 01 시 | 31.39 | 11 시 | 36.65 |
| 17 시 | 7.47 | 02 시 | 33.47 | 12 시 | 36.93 |
| 18 시 | 12.44 | 03 시 | 45.20 | 13 시 | 37.37 |
| 19 시 | 11.89 | 04 시 | 38.78 | 14 시 | 46.78 |
| | | 05 시 | 29.72 | 15 시 | 35.47 |
| | | 06 시 | 30.91 | 16 시 | 41.48 |
| | | | | 17 시 | 40.62 |
| | | | | 18 시 | 45.56 |
| | | | | 19 시 | 45.12 |
| | | | | 20 시 | 52.62 |

**② 무엇이 늘었나 (PRD 비교).** 상승 전 run 4474 sub 700~849 (12-05 11:17~13:46, 150 파일, 13,124 사건, 1.458 Hz) 대 지금 run 4475 sub 1150~1299 (150 파일, 426,955 사건, 47.44 Hz). n = 켜진 SADC 채널 수. (Hz)

| n | 상승 전 | 상승 후 |
|---|---|---|
| >=7 | 1.03 | 1.02 |
| 6 | 0.287 | 0.437 |
| 5 | 0.019 | 0.37 |
| 4 | 0.040 | 2.38 |
| 3 | 0.012 | 7.22 |
| 2 | 0.069 | 34.38 |
| 1 | 0.001 | 0.29 |
| 0 | 0.001 | 1.35 |

- n>=7 은 그대로이고 **n<=5, 특히 n=2 가 500 배**다. n=2 의 같은 판 두 PMT 몫 91.0 % (상승 전 91.5 %). n=2 짝 상위(9000 s 사건 수) : 판 4 46,183 · 판 3 44,383 · 판 2 41,175 · 판 1 40,611 · 판 9 35,908 · 판 6 24,562 · 판 7 20,218 · 판 5 10,673 · 판 14 9,019 · 판 11 4,306 · 판 10 4,213.
- 채널별 비트율(후) : 판 1~4 (ch0~7) 7.3~8.8 Hz (x10~12) · 판 9 6.0~6.5 Hz (x11~12) · 판 6 4.9~5.3 (x6~7) · 판 7 3.9~4.7 (x6~7) · 판 8 PMT 7 1.57 (x2.7) · PMT 10 0.61 (x1.2) · Type B 판 10·11·13(PMT 13)·12(PMT 25)·14 는 x9~19 이나 2.1 Hz 이하 · 판 15 · PMT 23 · PMT 21 은 x2~3. 켜진 채널 평균 S_ADC ~950 -> ~250. n>=6 사건의 채널별 평균 S_ADC 비는 Type A 0.96~1.01 (이득 불변).
- 설정 파일·TCB MTHRF(4)/MTHRSM(6)/TSWF·TSWSM(0 1 0 0) 은 4474·4475 가 같다. MTHRSM 6 인데 n<6 사건이 기록되는 것은 상승 전에도 있었다(0.14 Hz) — 기전 미상.
- **경보는 나지 않았다** : 동굴 chainwatch 하한 0.3 Hz · 상한 20 kHz 경고/30 kHz 알람이라 1 -> 50 Hz 는 어느 쪽에도 안 걸린다.

**③ 부작용 — run 4474 의 PRD 손실.** SADC 처리량이 ~3.4~4.6 Hz 에 묶였다 (15:00~23:30 SADC 가 30 분마다 6,144~8,192 사건씩만 증가). SADC 지연 : 12:00 26 s · 14:00 124 s · 15:30 689 s · 16:00 1,242 s · 17:00 2,828 s · 18:00 5,920 s · 20:00 11,447 s · 22:00 16,123 s · 23:30 18,235 s. 마감 FADC 579,164 (86,384.9 s) 대 SADC 203,328 (SADC 시간 67,996.9 s = 트리거 기준 ~12-05 18:30).
- DB 4474 : 12-04 23:37:16 ~ 12-05 23:37:03, onlbit 1, nfadc 579,164, tfadc 86,386.1, nsadc 203,328. merge verdict : ok 998 (sub 0~997) · late 383 · end 59 ; sub 998 late 1,344 사건 ; **sub 999~1439 (16:17~23:37) 은 PRD 0 사건** (carry next=1052,696,107790 고정). 표본 : sub 700·840·860·900·950 PRD = FADC, sub 1000~1439 PRD 0 대 FADC 256~1,896.
- FADC 원시는 온전하다. 재병합으로 살릴 수 있는 범위는 sub 999~~1133 (추정 — SADC 파일에 ~18:30 트리거까지 있음), 그 뒤는 SADC 를 못 읽어 불가. 4474 는 `/scratch/RAW/004474`. **재병합은 하지 않았다 (사용자 결정 대기).**
- 기전(소스 읽기, 추정) : CUPDAQ `CupDAQManager::ThreadSleep` 은 PID 제어(`_utils.cc`), 읽기 스레드는 `ThreadSleep(fReadSleep,…, size, 16)` (`_read.cc:94`) — 버퍼가 목표 16 아래면 적분항이 0 아래로만 막혀 쌓여(windup) 저계수율 뒤 잠이 길어지고, 계수율이 오르면 처리량이 묶인다. §11.245 ④ 의 읽기 잠 상한 문제가 실제 손실을 낸 첫 실례다.

**④ run 4475.** 12-05 23:39:35 ~ 12-06 22:15:48, onlbit 1, nfadc 3,060,692 / 81,370.5 s = 37.6 Hz, nsadc 3,059,648, FADC = SADC = Merged = PRD 1357, 마감 USB 0. 계수율이 높았어도 SADC 는 따라왔다(4474 와 달리).

**⑤ 재초기화 (12-06, 사용자 지시 22:1x).**

| 시각 | 단계 | 결과 |
|---|---|---|
| 22:15:48 | `chainwatch.hold` + 감시자 pid 1844992 TERM | 22:16:03 cycle 2 exit 0 `rcsupervisor stop`, 22:16:04 DAQ 프로세스 0, 포트 비어 있음 |
| 22:16:14~21 | `src/NOTICE_CODE_RUN.sh` | rc 0 (7 s, 오류 0, SADC pedestal 442~466) |
| 22:16:26 · 22:16:32 | usbreset ×2 | rc 0 |
| 22:16:53~22:20:19 | 확인 런 1 (`--no-db --run 999999`, 별도 heartbeat `/Data/LOG/manual-check-20261206.hb`) | rc 0, FADC 204 사건 / 170.8 s = 1.2 Hz, SADC 192, USB 0, ★ DRAM 0/8 정렬 (Fail 8) |
| 22:20:42 | usbreset 3 회째 | |
| 22:20:57~22:24:23 | 확인 런 2 | rc 0, DRAM 8/8 (delay 5 4 4 4 3 3 3 3), USB 0, FADC 220 / 170.0 s = 1.3 Hz |
| 22:24:30 | tmux %2 감시자 재기동 | **run 4476** (같은 `_m6`, CONFIG/004476.config cmp 동일, MTHRSM(6), DRAM 8/8, USB 0 ; 감시자 DRAM check 22:29:30 8/8 ; daqtime 274 s FADC ar 1.30 Hz) |
| 22:26:30 | `rm chainwatch.hold` | |

전원 재투입(PDU)은 하지 않았다. `RAW/999999` 삭제. chainwatch 자동 rotate 메일(4475 -> 4476, 간격 554 s)은 22:30 큐 적재.

**⑥ 해석 (추정).** 넘친 트리거는 **보드 재초기화 직후 사라졌고, 12-05 23:37 런 교체(설정 다시 씀 · pedestal 재측정)로는 안 사라졌다** -> 물리(빛 · 뮤온)가 아니라 보드 상태 쪽으로 보인다. 빛은 사용자 확인(동굴이라 낮밤 내내 빛이 들어올 수 없다)으로 배제. 전원 재투입 없이 NOTICE + usbreset 으로 풀렸고 DRAM 정렬은 usbreset 3 회째에 맞았다 (§11.130 · §11.171 과 같은 모양). 정확한 원인은 monitor-analyst 가 분석 중이다. 재초기화 후 확인 런 계수율(1.2~1.3 Hz)이 상승 전(1.3~1.5 Hz)과 같다.

**⑦ 자정 예약 — MTHRSM 6 -> 4 (사용자 결정).** `/Data_ssd/LOG/switch-m4-20261207-0000.sh` (setsid pid 2922579, 로그 `/Data_ssd/LOG/switch-m4-20261207-0000.log`, dry-run 22:34 통과). 12-07 00:00 에 hold -> `rcterm.params` 백업 `.bak-20261207a` -> config 를 기존 11-02 파일 `VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m4.config` 로 (`_m6` 과 비주석 차이는 MTHRSM 한 줄) -> `rundesc.txt` 교체(백업 `.bak-20261207`, 새 문구 "RENE underground cave lab (moved 26.12, ~1 km from previous Yeong-Gwang outdoor site), all 30 SADC THR 100, MTHRSM 4 (changed from 6 on 2026-12-07 to raise the trigger rate), VETO detector only data taking for MIP") -> 감시자 TERM -> 마감 대기 -> (마감 USB 오류면 usbreset) -> %2 재기동 -> run >= 4477 검증 (MTHRSM(4) · THR 100x30 · DRAM 8/8 · USB 0 · CONFIG 사본 · DB config) -> hold 삭제 -> threshold-changes.log 한 행 -> 메일(합격 책임자 / 실패 전문가+책임자, 못 보내면 큐). 비교를 위해 4476(`_m6`)은 00:00 까지 ~2 시간 그대로 받는다. 결과는 아래 "이어서 (12-07 00:00)" 에 있다.

**⑧ 분석 규칙 (사용자, 영구).** MTHRSM 4 자료는 **수직으로 나란히 쌓인 모든 판이 켜진 사건만 골라** 분석한다. **어느 판들이 그 수직 스택인지, '판 켜짐' 의 정의(비트냐 S_ADC 컷이냐)는 아직 확정하지 않았다** — 사용자 확인 필요(§11.142 표). 메모리 `cave-mthrsm4-vertical-selection.md`.

**이어서 (12-06 23:26) — 원인 분석 결과 (monitor-analyst).** 정본 `/Data_ssd/LOG/harness/20261206_monitor-analyst_rate-rise.md` · 산출물 `/Data_ssd/LOG/cave-20261203/rise-20261205/` (그림 12 장 `png/` · 표 `tables/` · 매크로 `code/` 의 `fault-watch.sh` · 작은 트리 `ntp/` 571 MB). 읽기 전용 분석, 수집·하드웨어·DB·설정·런 디렉터리 무변경. 수치는 거기서.
- **늘어난 것은 전부 SADC 비트 5 개 이하(n≤5) 사건이다.** n≤5 율 : P0 run 4474 12-04 23:37~12-05 13:38 **0.088 Hz** → P1 4474 13:43~18:30 **6.29 Hz** → P2 4475 전체 **36.2 Hz** (10 분 빈 6.7~56.1) → P3 4476 22:24~23:21 **0.0029 Hz** (10 건, 0.94 h). n≥7(뮤온)은 내내 1.00~1.06 Hz.
- **넘친 사건 자체는 판 안의 실제 빛이다.** n≤5 의 75 % 가 n=2, 그중 91 % 가 같은 판 두 PMT (4474 오전 91.4 %). 짝 크기 √(A·B) 중앙 157 (뮤온 MIP ~750), 두 PMT 피크 시각 차가 뮤온 짝과 같다. 케이블이 뒤바뀐 4473 (ch10↔ch20)에서도 짝이 **물리 판을 따랐다** ((11,20) 651 · (10,21) 130 · 인접 (10,11)·(20,21) 0). 약한 PMT 가 낀 판(8·12·13·15)에는 짝이 거의 없고, 15 장 모두 비슷한 배수(510~861 배)로 늘었다 -> 국소 빛샘·방전이 아니다.
- **고장은 트리거 쪽(추정)이다.** MTHRSM 6 에서 2~3 채널 일치를 받았고 ('숨은 채널' 은 0.5~1.2 % 뿐), 트리거가 펄스보다 0~650 ns 늦었다 (n=2 히트의 41 % 가 이른 쪽 피크, 정당한 m2 인 야외 4452 는 4.9 %). n=0 은 그 지연의 꼬리(펄스가 게이트 맨 앞 0~24 ns). **뮤온 트리거 시각이 30~240 ns 앞당겨진 비율** : 4475 23.7 % · 야외 4455 0.78 % · 4476 0.83 % — 10 분 빈마다 n≤5 율과 함께 움직인다(n≤5 <0.2 Hz 에서 1.9 %, ≥30 Hz 에서 24.8 %).
- **다른 설명은 기각** : pedestal·ADC 정렬은 4474 시작 · 4475 시작 · NOTICE · 4476 시작 모두 ±1 로 같고, DAQ 로그 경고 0, dmesg 는 의도한 usbreset 뿐. 기전 추정 : SADC→TCB 다중도 값 또는 판단 시각의 간헐 고장 (n=2·3 ×666·×836 대 n=4·5 ×70·×25, n=1 은 안 받음, 지연 폭 ~ SADC CW 256 + TCB CW 400 ns). **펌웨어 문서가 없고 fTrgType 이 전부 0 이라 확정하지 못한다.**
- **시간 구조** : 갑작스럽지 않다. 동굴 첫 런 4470 부터 약하게(뮤온 시각 밀림 4470 7.0 % · 4473 3.7 % · 4474 오전 1.75 %) 있었고 12-05 13:00 무렵부터 불규칙하게 커졌다. 몰림은 수 초~수십 초 '켜짐' 구간(분산 지표 D : 1 초 빈 5.1 · 10 초 빈 34 · 10 ms 빈 1.06). CONFIGRUN(런 교체)으로 안 풀렸고 NOTICE+usbreset 직후 사라졌다. 4476 23:04~23:21 에 이른 피크 n≤5 가 3 건 있어 재발 여부는 판단 불가(작성 23:25, 00:00 까지는 확인 못 함).
- **4474 손실** : 병합(PRD) 109,043 사건. **재병합으로 살릴 수 있는 것 94,209 사건** (12-05 16:16:17~18:30:32, FADC sub 998~1133, 그중 n≥6 11,187 ; 재병합은 하지 않았다). **SADC 없는 영구 손실 375,835 사건** (18:30:33~23:37:02, 뮤온급 ~25,200 추정). (위 ③ 의 sub 999~~1133 은 분석 전 추정, 이 값이 정본.)
- **손잡이** : `code/fault-watch.sh <런> <원시폴더> '<시작시각>' [묶음 서브런 수]` (읽기 전용). 지표 ① 이른 피크 n≤5 율 — 정상 ≈ 0 (4476 0.0012 Hz ; P0 0.053 · P2 16.7 Hz) ② n≥8 중 피크 중앙값 ≥ 648 ns 비율 — 정상 0.8 %, **2 % 넘으면 고장 신호**. MTHRSM 4 에서는 같은 고장이 n=0·1 빈 트리거로 보일 수 있다. 재발하면 재초기화 전에 TCB·SADC 레지스터를 읽고 -> usbreset 만 -> NOTICE 만 순서로 좁힌다. **분석 규칙** : 4474 13:00 이후와 4475 의 n≤5 는 물리에서 빼고, 4475 뮤온의 24 % 는 시각이 밀려 있으므로 시각 컷(S_VETO_DeltaT 등)을 쓰는 분석은 표시한다.
- 한계 : 동굴 자연 짝율은 재지 않았다(동굴 m2 런 없음). 4476 은 0.94 h 표본.

**이어서 (12-07 00:00) — MTHRSM 4 전환 결과** (예약 스크립트 로그 `/Data_ssd/LOG/switch-m4-20261207-0000.log`).
- 00:00:00 시작 (hb run 4476 sub 95, 감시자 pid 2896560, config `_m6`) · 비주석 차이 2 줄 · `chainwatch.hold` 생성 · 00:00:02 `rcterm.params` -> `_m4` (백업 `config/rcterm.params.bak-20261207a`), dry-run cp 대상 `_m4` 확인 · `rundesc.txt` 교체 (백업 `config/rundesc.txt.bak-20261207`, 새 문구 "RENE underground cave lab (moved 26.12, ~1 km from previous Yeong-Gwang outdoor site), all 30 SADC THR 100, MTHRSM 4 (changed from 6 on 2026-12-07 to raise the trigger rate), VETO detector only data taking for MIP") · 00:00:02 TERM -> 00:00:24 cycle 1 exit 0 `rcsupervisor stop` · 00:01:03 DAQ 프로세스 0, 포트 비어 있음.
- **run 4476** (MTHRSM 6, 재초기화 뒤) : DB 2026-12-06 22:24:42 ~ 2026-12-07 00:00:02, onlbit 1, nfadc 7,544, 1.328 Hz, nsadc 7,488, 마감 USB 0, FADC = SADC = Merged = PRD 96.
- **run 4477** (00:01:03 %2 재기동) : 감시자 DRAM check 00:06:03 8/8, TCB MTHRSM(4) (config·register) · MTHRF(4) · TSWF/TSWSM 0 1 0 0 · SADC THR 100x30, USB 0, `CONFIG/004477.config` == `_m4`, DB config `_m4`. 00:06:04 hold 삭제 · `threshold-changes.log` 한 행 · 메일 rc 5 -> 큐 `/Data_ssd/LOG/MAILQ/20261207000605-2922579-16465.mail` (routine, Gmail 문제 §11.243).
- **계수율** : 00:06 daqtime 287 s FADC ar 14.04 Hz · SADC 13.95 ; 00:14 daqtime 767 s FADC ar 14.14 · SADC 14.16 Hz (MTHRSM 6 의 ~10.7 배 ; 야외 m4/m6 비는 ~2.1).
- **n 분포 (PRD, 오케스트레이터 ChanCmp, Hz)** : 4476 (m6, sub 1~95, 5,700 s, 1.300 Hz) n0~1 0.000 · n2~3 0.001 · n4~5 0.002 · n6 0.270 · n≥7 1.027 / 4477 (m4, sub 1~6, 360 s, 13.93 Hz) n0~1 0.000 · n2~3 0.000 · n4~5 12.333 (n=4 11.653, n=5 0.681) · n6 0.547 · n≥7 1.053. -> **4 비트 미만 사건 0 = 트리거가 설계대로 동작(고장 징후 없음, 이 짧은 표본 기준)**, 뮤온(n≥7) 그대로, 늘어난 ~12.6 Hz 는 4~5 채널(두 판 동시로 추정) 사건. 분석은 수직 스택의 모든 판이 켜진 사건만 고른다(⑧, 판 정의는 사용자 확인 대기).
- **결론 요약 : 분석 결론 = 트리거 다중도 판단 고장(추정), MTHRSM 4 전환 완료.** 남은 것 : ① 4474 재병합(sub 998~1133, 94,209 사건) 여부 ② 수직 스택 판 정의 ③ 경보 구멍 + fault-watch.sh 정기 실행·알람 여부 ④ SADC 읽기 잠 상한 ⑤ Gmail ⑥ GitHub push.

**이어서 (12-08) — 동굴에서 항상 늦게 들어오는 채널 셋 · 훅 오류 재조사** (사용자 질문 "동시에 들어오지만 항상 delay 된 상태로 들어오는 채널들이 있을까?" · "PostToolUse:Bash hook failed 이 에러 또 뜨네?", 읽기 전용 · 수집 무접촉). 도구·출력 `/Data_ssd/LOG/cave-20261203/chandelay-20261208/` (ChanDelay.C · delay44{55,76,78}.out · README.txt).
- 방법 : 뮤온형 사건(켜진 SADC 채널 n≥7)에서 채널별 S_PeakTime − (그 사건 켜진 채널의 중앙값). 단위는 S_PeakTime 단위(ns 로 봄, 8 단위 양자화). 동굴 run 4478 sub 100~700 (m4, 38,279 사건) · run 4476 (m6, 5,852 사건) · 야외 run 4455 sub 100~107 (m6, 140,068 사건).
- 동굴에서만 늦는 채널 : ch15 PMT 10 (판 8) +208 (68 % 반폭 36) · ch22 PMT 23 (판 12) +208 (20) · ch25 PMT 21 (판 13) +224 (24). 4476 과 4478 이 같고 야외 4455 에서는 셋 다 0 → 이사 뒤 생겼다. 야외·동굴 공통 : ch4 PMT 15 (판 3) +16 (야외 +24) · ch7 PMT 5 (판 4) −32 (분포 넓음, 중앙 ±30 안 37 %). 나머지 25 채널 0.
- 같은 세 PMT 가 동굴에서 덜 켜진다 (4478 n≥7, 짝 대비 켜짐 수 PMT10/PMT7 0.89 · PMT23/PMT25 0.53 · PMT21/PMT13 0.74). 케이블·커넥터·경로가 이사 때 바뀐 것으로 본다(추정, 현장 확인 필요). SADC CW 256 · TCB CW 400 이라 208~224 지연은 일치 창 가장자리이고, SADC 채널별 DLY 는 30 채널 모두 944 다.
- 분석에 미치는 것 : 시각 컷(S_PeakTime · S_VETO_DeltaT)은 채널별 오프셋을 먼저 뺄 것, MTHRSM 4 자료의 '판 켜짐' 을 두 PMT 모두로 정의하면 판 8·12·13 이 비효율적이다.
- 훅 : understand-anything 플러그인은 12-07 에 user scope 에서 꺼 두었고(`claude plugin list` disabled) 설정은 그대로였다. 메시지가 또 뜬 것은 그 세션(claude pid 45263)이 12-02 부터 재시작 없이 돌아 시작 때 읽은 훅을 계속 썼기 때문 — 사용자가 `/reload-plugins` 를 치거나 세션을 다시 시작해야 반영된다.

**남은 것.** ① 원인 분석 결과 (monitor-analyst 보고서) ② 4474 재병합(sub 999~~1133) 여부 ③ 수직 스택 판 정의 · '판 켜짐' 정의 ④ 동굴 계수율 급증 경보 구멍(하한 0.3 Hz · 상한 20 kHz 라 1 -> 50 Hz 를 못 잡음) ⑤ CUPDAQ SADC 읽기 잠 상한 ⑥ 자정 전환 결과 기록 + `docs/threshold-changes.log` 사본 동기화 + 기록 페이지(아티팩트) 갱신 ⑦ Gmail 앱 비밀번호 (§11.243) ⑧ GitHub push (사용자).

### 2026-12-04 — 동굴 실험실 이사 뒤 수집 · 야외와 같은 문턱(전 채널 100)으로 전환 · 저계수율 후처리 수리

#### 11.245 ★★ 동굴 실험실(산속, 야외에서 약 1 km) 수집 시작 — 야외 4454·4455 와 같은 설정으로 비교 · 저계수율(~1.2~1.7 Hz)에서 옛 postrun 이 사건을 잃어 고침 (사용자 지시 12-03 · 12-04, 코드 갈래 10 회째)

정본: `/Data_ssd/LOG/harness/` 의 `20261203_monitor-analyst_cave-vs-outdoor.md`(12-03 예비, 정정됨) · `20261204_threshold-change-operator_cave_all30_thr100_m6.md` · `20261204_monitor-analyst_cave-merge-failure.md` · `20261204_monitor-analyst_cave-vs-outdoor-v2.md`(끝의 '검토 반영' 포함) · `20261204_code-engineer_lowrate-postrun.md` · `20261204_code-reviewer_lowrate-postrun.md`. 문턱 대조 `/Data_ssd/LOG/thr-audit-20261204/`(adjudication.md · reference_sets.md · scout_4376_4472.psv · groups.psv). 도구·산출물 `/Data_ssd/LOG/cave-20261203/`(replay/ · v2/ · mergediag/). 수치는 거기서. 메일은 이 절 작성 때 보내지 않았다(배포 결정 뒤에 따로, Gmail 문제로 큐에만 쌓임 §11.243).

사용자 요청 (원문 요지) : 12-03 "채널 문제 없어 … 산속 동굴 안 실험실로 이사했으니 뮤온 신호가 극단적으로 낮을 수 있다. 이전에 야외에서 받은 데이터와 같은 세팅으로 받고, 데이터가 쌓이면 이사 전 데이터와 비교하는 프로젝트로" · 12-04 "이전 데이터와 똑같이 비교하려고 문턱값을 모두 100 으로 받아 줘, 야외 런 중 어떤 런이 100 이고 아닌 런은 무엇인지 확인" · "rate 가 너무 낮은데?" · "PostToolUse:Bash hook failed 가 자꾸 뜬다".

**① 이사 뒤 복구와 동굴 첫 런 (기록이 있는 것만).**

| 시각 | 사건 |
|---|---|
| 12-02 00:25~00:33 | `NOTICE_CODE_RUN.sh` (00:25) 뒤 확인 런 999999 두 번(각 3 분, 00:26~00:29 · 00:29~00:32) — 둘 다 FADC·SADC 0 사건 (로그 `confirm-20261202.log` · `-b.log`) |
| 12-02 16:19~16:22 | 확인 런 999999 한 번 더 (TCB `is aligned` 8, LIBUSB·TIMEOUT·OVERFLOW 0). 로그 마지막 STAT 줄에 '0 events triggered … 1.4 Hz' 라고만 있고 합격 판정 기록은 확인 못 함 |
| 12-03 06:50 | 커밋 0de03e4 (`usb-recover.sh` 확인 런 최소 산출 `recover_min_bytes`) |
| 12-03 06:51:00 | 감시자 기동 → run 4470 (DRAM 8/8 06:56). 운영 `config/notify.params` : `chain_min_rate` · `recover_min_rate` 100 → 0.3, `recover_min_bytes = 20000` (백업 `.bak-20261203-cave`) |

12-02 00:2x 의 0 사건이 HV 때문인지 이사 작업 중이라서인지, 12-02~12-03 06:50 사이 HV·보드 작업 내용은 하네스 기록이 없어 **확인 못 함**. 12-03 사용자 확인 : 채널 문제 없음, 율이 낮은 것은 동굴이라서.

| run | 시각 (stime ~ etime) | 설정 | 사건 / 율 |
|---|---|---|---|
| 4470 | 12-03 06:51:12 ~ 12-04 06:51:00 (24 h) | 사용자 지정 30 값 `_userthr20261125` | nfadc 111,592 / 86,380.4 s = 1.292 Hz, onlbit 1 |
| 4471 | 12-04 06:51:33 부팅 실패 | — | `socket bind failed on port 7814/7815` (4470 의 SADCDAQ 가 아직 살아 있음), onlbit 0 |
| 4472 | 12-04 06:53:58 ~ 12:49:49 | 같음 | 25,332 / 21,300.8 s = 1.19 Hz, onlbit 1 |
| 4473 | 12-04 12:53:08 ~ 수집 중 | `_all30_thr100_m6` (아래 ②) | 처음 8 분 ar ~2.3 Hz → 정착 ~1.4~1.7 Hz |

**② 문턱 전환 (12-04 12:49:49 TERM → 12:53:08 run 4473, threshold-change-operator).** 설정 = `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m6.config` (새 파일 없음, 야외 4416·4417·4454·4455 와 같은 파일, `/scratch/CONFIG/004455.config` 와 cmp 동일). SADCT THR 100×30 · MTHRSM 6 · MTHRF 4 · SWF/SWSM 0 1 0 0 · FADC THR 100×4 · PID pidfix. 검증 : TCB config·registered 100×30 · aligned 8 / Fail 0 (DRAM check 12:58:08) · USB 0 (daqtime 451 s) · PRD S_THR 100×30. rundesc 는 'RENE underground cave lab … same setting as outdoor run 4454-4455 …' (백업 `rundesc.txt.bak-20261204`). 백업 `config/rcterm.params.bak-20261204a`(= userthr). 4472 마감 USB 오류 0 → usbreset 불필요. **rcterm 종료 뒤 daq·tcb 가 2 분 35 초 더 남았다**(12:50:11 → 12:52:46, 스스로 닫힘) — 동굴 로테이션마다 4471 같은 부팅 실패가 날 수 있다(추정, 아래 ④·⑦). TCB 로그 설정 블록 끝의 '… 50 50' 은 안 쓰는 31·32 번 칸이고 설정 파일 68~71 행은 주석이다(사용자 질문 "thr 가 전부 100 이 아닌 것 같다" 확인 : TCB 등록값 · PRD S_THR · 설정 사본 셋 다 100×30).

**③ 야외 런의 문턱 대조 (사용자 질문의 답).** 세 출처(설정 사본 · TCB 되읽기 · PRD S_THR) 불일치 0, 93 런(4380~4472) 재판정에서 분류 틀린 런 없음(adjudication.md). PRD 의 S_THR 는 16 비트라 500000 이 41248 로 기록된다.

| 묶음 | 설정 | 런 |
|---|---|---|
| C1 | 30 채널 100 · MTHRSM 6 | 4416, 4417, 4454, 4455 |
| C2 | C1 에서 ch29(PMT 20)만 60 | 4456~4463 |
| C3 | 30 채널 100 · MTHRSM 2 (· 4418·4420 은 MTHRSM 4) | 4406, 4419, 4422~4428 (4424~4427 부팅 실패, 4428 은 1 초 · onlbit 0), 4430 (onlbit 0, 판 7 HV OFF), 4452, 4453 |
| C4 | 판 7(ch12·13) 500000 · MTHRSM 2 | 4431~4450 |
| C5 | Type A 18 채널만 100 | 4382~4386 · 4394~4396 · 4451 등 (4385 는 ch8 80, 4397~4402 는 ch8·9 도 꺼짐) |
| C6 | Type B 만 100 | 4388~4393 · 4403~4405 |
| C7 (100 아님) | 4067 값 · 500 · 200 · 사용자 지정 | 4380·4381 (run 4067 값), 4387, 4407~4414 (500), 4415·4421·4429 (200), **4464~4469 (사용자 지정 30 값, 야외 마지막 6 런)**, 동굴 4470~4472 |

야외 기준 : 전 채널 100 · m6 은 4454+4455 (4457~4463 은 ch29 를 S_ADC>100 으로 다시 매겨 더함), 사용자 문턱 기준은 4464~4466 + 4467 서브런 0~1201. 4416·4417 은 문턱은 같아도 차광 전이라 배열 상태가 다르다(Type A×Type B 판 동시율 ×1.2, 배열 지표 0.142~0.151 → 0.171~0.176) — 기준으로 합치지 않는다.

**④ 동굴 저계수율에서 옛 postrun 이 사건을 잃는다 (원시 자료는 온전).** 기전(monitor-analyst 실측) : CUPDAQ 가 SADC 를 64 사건 블록 단위로 읽고 잠(ThreadSleep)이 읽을 때마다 늘어 상한이 없어(소스 `CupDAQManager_utils.cc:91-122`) ~1.3 Hz 에서 SADC 가 트리거보다 최대 ~17 분 늦게 파일에 쓰인다. postrun `--lag 3` 이 merge 를 max = n+2 로 걸면 늦은 SADC 짝이 없는 FADC 사건을 버리고 SADC 포인터를 부풀려 다음 서브런이 rc 1 로 (n+1,0,0) 건너뜀. 야외(40~423 Hz)는 이 병이 안 드러났다(실측 무결 최저 40 Hz).
- run 4470 런 디렉터리 : Merged 868 · PRD 867 파일에 사건 26,805 / FADC 111,592 (24.0 %), merge 호출 실패 573 (39.8 %). 4472 : merged 15,158 = 59.8 %. 엇갈림·중복 0 (손실은 '빠짐'). 마지막 15.5 분 1,115 사건은 SADC_004470.root.01439 가 좀비라 짝 없음 : 4471 부팅 실패 → 감시자 pkill → SADC 좀비.
- 닫힌 런을 옛 로그 그대로 `--from` · `runcheck --fix` · tailfinish 로 다시 돌리면 부풀린 carry 가 없는 SADC 를 가리켜 rc 0 · 0 사건 Merged 가 '완결' 로 찍힌다(재현). 그래서 운영 `chain_tailfinish = 0` (아래 ⑧).
- 근본 처방 후보(라) CUPDAQ 읽기 잠 상한은 바이너리 변경이라 사용자 결정 + 시험 런 (설정 키 없음).

**⑤ 재생(복구)과 동굴 대 야외 비교 2 판.** 도구 `/Data_ssd/LOG/cave-20261203/replay/cave-replay.sh <런> [--upto N]` (README 같은 폴더) — 런 디렉터리 무접촉, 서브런 0 부터 max 를 끝까지 주고 순서대로 merge·production : 4470 110,476 / 111,592 (99.00 %) · 4472 25,279 / 25,332 (99.79 %) · 4473 서브런 0~112 99.99 %, 독립 검증 통과. 비교 도구 `/Data_ssd/LOG/cave-20261203/v2/`, 산출물 `v2/report_main/report.txt`.
- 선택 n≥6(켜진 채널 ≥ 6, S_ADC > T 로 양쪽 다시 매김). **U(사용자 문턱)** 동굴 4470+4472 1.1749 ± 0.0033 Hz 대 야외 4464~4466+4467s0~1201 423.05 ± 0.09 Hz = **0.00278** (약 1/360). **H(전 채널 100)** 4473 첫 2.0 h 1.396 ± 0.014 Hz 대 4454+4455 456.69 ± 0.13 Hz = **0.00306** — 첫 결과이고 시간 빈 1.35~1.51 Hz 로 ±5 % 흩어져 통계 ±1 % 로 읽지 않는다. **X** 4473 을 사용자 문턱으로 다시 매기면 1.183 ± 0.013 대 1.175 Hz = 1.007 ± 0.011 → U 와 H 의 비 차이는 시간 변화가 아니라 신호가 작아진 PMT 가 높은 문턱에서 더 빠지는 탓(추정). Type A 판 AND 율 비 0.0031~0.0037(판 8 제외).
- n≥6 선택율은 30 시간 내내 평평(χ²/ndf 20.4/29). 4470 처음 5 h 의 높은 전체율(1.5 → 1.2 Hz)은 n<6 사건(0.36 → 0.04 Hz, 런 시작 뒤 몰려 나와 줄어드는 묶음, 빈 트리거 아님, 원인 미상). 야외 EventType 2 의 n<6 도 0.106 Hz 있어 동굴 고유로 읽지 않는다.
- **채널 : ch10 ↔ ch20 이 뒤바뀌어 있다** (PMT 1 ↔ PMT 11 입력, 4470·4472·4473 세 런 재생 PRD 로 확인; 동굴 판 6 = ch20+ch11, 판 11 = ch10+ch21). 분석에서 바꿔 읽어야 한다 — 반영 안 하면 판 6 AND 가 0.0098 → 0.715 Hz 로 어긋난다. PMT 10(ch15) MPV 0.28 배, Type B PMT 21·23·6·25·16·26 MPV 0.26~0.82 배, 나머지 Type A 는 +5~17 %(HV·온도·입사각 후보, 추정), PMT 17(ch26) 은 문턱 100 에서 잡음(비트율 다른 채널의 1.5~3 배, 추정). 12-03 예비값(1.004 Hz, 비 0.00237)은 merge 손실로 낮았던 값이라 **정정**.
- 자동 재비교 `v2/wait-and-compare2.sh` (pid 3821210) — 4473 6 h · 12 h · 런 끝 +30 분 뒤 `report_H_<N>h/`, 같은 설정의 다음 런도 따라붙고 12-08 15:31 스스로 끝남. 옛 대기 스크립트(pid 3458519)는 12-04 13:5x 에 세움.

**⑥ "rate 가 너무 낮다" 에 대한 답 (오케스트레이터 실측, merge 손실 없는 4473 서브런 91 개 기준).** 전체 1.676 Hz = n≥6 1.399 + n<6 0.277 ; 야외 4454 10 서브런 452.3 · 452.2 · 0.088 Hz. Type A 판 AND 동굴 0.56~0.89 대 야외 172~229 Hz. 판 한 장 플럭스로 환산하면 0.4~0.6 /m²/s → Daya Bay EH2(265 m.w.e., 0.95)와 EH3(860, 0.056) 사이, RENO 원거리(450 m.w.e.)와 비슷, 대략 350~450 m.w.e.(추정 — 동굴 스택 기하 기록이 없어 플럭스 비로 단정 못 함). 깊이로 설명되는 값이고 고장이 아니다.

**⑦ 코드 갈래 (code-engineer 2 회전 → code-reviewer 2 회전 승인, 막는 것 0).** 12 커밋 1b47a4e 53a521f dc71b8b ae9e41f 2864137 b091c36 fc9201b d7dec85 52d5aba a53c754 778d7c2 4baa84a, work-web main 에 fast-forward, 운영 디렉터리 pull 완료, 운영 `./build.sh` 경고 0 (새 rcsupervisor, rcterm 은 그대로). 운영 `config/postrun.params` 를 example 에서 만들어 lag = 6 · late_wait_min 60 · jobs 3 · poll 20.
- postrun : 필요한 SADC 가 아직 없으면(final SADC > max) 그 merge 를 버리고 다음 주기에 다시([미룸]), 실패 때 (n+1,0,0) 건너뛰기 금지, 닫힌 런 꼬리·좀비 규칙, 수집 중 게이트 = phase=ended + daq/tcb/merger 생존. 기다림 상한은 **서브런 자신의 나이**(FADC mtime)로 `late_wait_min`(60 분) 넘기면 [기다림 상한] 로 받아들임(리뷰 1 회전 필수 지적: 공유 시계 → 서브런 나이). 공통 함수 `scripts/merge-carry-lib.sh`(merge 로그 끝 `[POSTRUN] verdict=… next=S,E,T` 표지가 정본, postrun · runcheck · tailfinish 공용). runcheck --fix 는 믿을 carry 가 없으면 (n−1,0,0) 으로 merge (§11.68 의 '모르면 손대지 않는다' 에서 바뀜, 뒤처진 포인터라 안전, 실측 지연 −1..16).
- rcsupervisor : 다음 런 전에 옛 daq·tcb·merger 가 스스로 끝나길 기다림(`--settle-max` 300 s, 죽이지 않음, 기동 직후 첫 런 전에도). tailfinish 일꾼이 11-06~12-04 **한 번도 돌지 않은 것**을 찾아 고침(crontab PATH=/usr/local/bin + set -u + cupdaq_env.sh, 사유 한 줄 로그).
- 시험 : postrun-lowrate 59/0 (신설, 동굴형 세계에서 새 postrun 240/240 사건 · main 의 postrun 42/240) · tailfinish 68/0 · rcsupervisor-autonomy 110/0 · badrun-tail 12 · daq-notify-queue 52 · chainwatch-runchange 52 · chainwatch-autonomy 90 · chainwatch-pane-tmux 8 · dataflow-merged 46 · dataflow-pressure 75 · autonomy-drill 190 전부 0 실패. 실자료 66 분 흉내는 안 돌림(추정 : 지연 최대 17 분 < 60 분이라 나이 시계로도 같은 결정).
- ★ **배포는 아직이다 — 돌고 있는 감시자(pid 27013)와 postrun(pid 784501)은 옛 코드.** postrun pane 재기동과 감시자 교체는 같은 때 해야 한다(옛 감시자 아래에서는 옛 SADC 가 쓰는 중에 꼬리를 런 끝으로 받아들일 수 있다). 시점은 사용자 결정. 그 전 임시 처방은 `--lag 20`.

**⑧ 운영 설정 변경 · 정리 (오케스트레이터).** `config/notify.params` `chain_tailfinish = 0` (12-04 13:5x, 백업 `.bak-20261204-tailfinish` — 오염 carry 로 4470·4472 를 '완결' 로 만들 위험). `/Data_ssd/RAW/999999`(12-02 확인 런 잔재) 삭제. `docs/threshold-changes.log` 12-04 12:53 행 추가(저장소 사본 맞춤).

**⑨ 곁들여 : `PostToolUse:Bash hook failed` 가 자꾸 뜨는 이유.** understand-anything 플러그인(user scope)의 PostToolUse(Bash) 훅이 `node …/post-tool-use-auto-update.mjs` 를 부르는데 이 PC 에 node 가 없다(exit 127). DAQ 와 무관. 사용자가 조치 질문을 닫아 **설정은 바꾸지 않았다**(끄려면 플러그인 비활성 또는 node 설치, 사용자 결정).

**남은 것 (사용자 결정 대기).** ① 배포 시점(postrun pane 재기동 + 감시자 교체 같은 때; **배포 전이면 다음 로테이션 12-05 12:53 경에 run 4471 같은 부팅 실패 + 꼬리 손실이 날 수 있다(추정)**; 되돌리기 rcterm.params.bak-20261204a) ② 4470·4472(·4473) 런 디렉터리의 Merged/PRD 를 재생본으로 바꿀지(런 디렉터리 변경이라 승인 필요, 그 전 분석은 replay/ 산출물로, chainwatch.hold 와 함께) ③ CUPDAQ SADC 읽기 잠 상한 여부 ④ `chain_tailfinish` 재활성 시점(4470·4472 방침 먼저) ⑤ ch10↔ch20 케이블, PMT 10(·Type B PMT 21·23 등) 점검, 동굴 스택 판 간격·정렬 기록 ⑥ Gmail 앱 비밀번호(§11.243) ⑦ GitHub push (work-web 이 origin 보다 앞선 커밋 수는 §11.142 참조) ⑧ 외장하드 14 회차 PRD 이어가기(§11.244 그대로).
상황 메일(전문가 목록 + 책임자, 원인·조치·현재 상태·남은 것) 12-04 발송 시도 : SMTP rc=5 (Gmail 연결 끊김, §11.243) → 큐 적재 `/Data_ssd/LOG/MAILQ/20261204163349-1017047-18510.mail` (to: both, mailq-send 가 로그인이 풀리면 내보냄). 배포 결과 메일은 나중에 책임자에게만.

**이어서 (12-04 22:59 ~ 23:5x) — PMT 1/11 입력 뒤바뀜 확인 · 정지 · 케이블 수리(PMT 1/11 + PMT 17) · run 4474 재개 · 4470~4473 폐기 · 저계수율 수정본 배포.**

사용자 원문 : 12-04 22:5x "PMT 1과 PMT 11 입력이 바뀐거확인했어 데이터 수집 정지해줘 HV 내린뒤 입력 바꾸고 다시 데이터 수집 진행하자" · 23:3x "PMT 17 신호 케이블도 교체했어. HV 도 올렸으니 데이터 수집 다시 진행해줘, 케이블 문제가 있었던 앞의 런 데이터들은 폐기해줘".

| 시각 | 일 |
|---|---|
| 22:59:17 | `chainwatch.hold` ("hold by user request (PMT 1/11 input cable swap, HV down) ..."), 옛 감시자 실행 파일 사본 `/Data_ssd/LOG/cave-20261203/rollback/rcsupervisor.pre-lowrate.bin` (md5 15389502b87694a4c046f266539002ae; 새 판 md5 0282632736d984a8091696bdebe83b72), 감시자 pid 27013 TERM |
| 22:59:40 | run 4473 `cycle 1 finished : exit=code 0`. DB 4473 : 12:53:19 ~ 22:59:17, nfadc 70,296 / tfadc 36,328.4 s, nsadc 69,952. 마감 로그 LIBUSB·TIMEOUT·OVERFLOW TCB 0 · FADCDAQ 0 · SADCDAQ 0 -> usbreset 불필요 |
| 23:00:22 | daq·tcb 가 rcterm 종료 41 초 뒤 스스로 끝남, 포트 7809/7814/7815 비어 있음 |
| 23:00:24 | 비교 대기자 v2 를 `--no-follow` 로 다시 띄움 (cave-compare2.sh 가 모든 동굴 런에 swap 1 = ch10↔ch20 소프트웨어 교정을 넣어서, 수리 뒤 런이 따라붙으면 틀리게 교정되기 때문) |
| 23:01:38~53 | 옛 postrun 셸(pid 784501, `--lag 3`) TERM -> exit 130. 옛 스크립트 사본 `rollback/postrun.sh.pre-lowrate` (md5 c54d94a3728b73882e3646cfba4857c0). tmux pane %3 에 `scripts/daq-tmux.sh --print-cmd postrun` 명령으로 새 postrun (lag 6 · jobs 3 · poll 20, config/postrun.params) |
| 23:35:49 | v2 대기자 end4473 -> `v2/report_H_10h` (폐기로 무효) |
| (사용자) | HV 내림 -> PMT 1/11 입력 원위치(SADC ch10 ↔ ch20) + PMT 17(SADC ch26, 판 14) 신호 케이블 교체 -> HV 올림 |
| 23:37:03 | pane %2 에 `--print-cmd supervisor` 명령 -> 새 감시자(로그에 settle-max=300 s · autonomy 줄) -> **run 4474** |
| 23:38 | v2 대기자 정지(sleep 자식까지, lock fd 상속 때문). 폐기 작업(아래) |
| 23:41:59 | 비교 대기자 v3 기동 (아래) |
| 23:42:03 | `[SUP] DRAM check run=4474 : is aligned 8 / 8, Fail to align 0` |
| 23:42:09 | hold 삭제 |

**run 4474 검증 (실측).**
- `/Data_ssd/CONFIG/004474.config` 가 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m6.config` 와 cmp 동일, DB config 같은 파일. 설정 변경 없음(설정의 PID 순서가 원래 ch10 = PMT 1, ch20 = PMT 11 이라 케이블만 바로잡으면 맞는다).
- TCB : MTHRF 4 · MTHRSM 6 · TSWF/TSWSM 0 1 0 0 (config·register), SADC THR 100x30, FADC THR 100x4. 링크 FADCT[mid=3] found @1 · SADCT[mid=65] found @2 -- 동굴 4470~4473 과 같다(야외 4464 무렵은 @3/@4). DRAM 8/8 (delay 5 5 4 4 3 3 3 3). LIBUSB·TIMEOUT·OVERFLOW 0 (23:56 까지).
- 계수율 : daqtime 274.5 s 에 FADC ar 1.355 Hz (4473 은 처음 8 분 ~2.3 Hz 였다), 23:56 daqtime 1129 s 에 FADC ar 1.449 · SADC ar 1.453 Hz. 감시자 health OK.

**배선이 바로잡혔는지 (PairMat.C, PRD S_Triggered, 채널 c 가 켜졌을 때 d 도 켜질 확률).** 수리 전은 폐기 자료의 재생 PRD 서브런 10~29 (1,988 사건, 진단용 읽기만), 수리 뒤는 4474 런 디렉터리 PRD 서브런 0~11 (967 사건).

| 채널 | 수리 전 (4473 재생) | 수리 뒤 (4474) |
|---|---|---|
| ch10 (PMT 1) | 켜짐 127 · 짝 ch11 0.173 · 최상위 ch21 0.945 | 켜짐 557 · 짝 ch11 0.973 |
| ch11 (PMT 3) | 짝 ch10 0.024 · 최상위 ch20 0.982 | 짝 ch10 0.987 |
| ch20 (PMT 11) | 켜짐 941 · 짝 ch21 0.024 · 최상위 ch11 0.965 | 켜짐 72 · 짝 ch21 0.958 |
| ch21 (PMT 26) | 짝 ch20 0.178 · 최상위 ch10 0.930 | 짝 ch20 0.945 |
| ch26 (PMT 17) | 켜짐 531 (사건의 26.7 %, 짝 ch27 164 의 3.2 배) · 짝 ch27 0.281 | 켜짐 69 (7.1 %, ch27 6.5 %) · 짝 ch27 0.826 |

판정 : 판 6 = ch10+ch11, 판 11 = ch20+ch21 로 돌아왔고, PMT 17 잡음이 사라졌다.

**새 postrun 실물 첫 동작.** 4474 서브런 0~11 (23:43~23:54) merge 실패 0 · 미룸 0. EvCount (PRD Event 대 FADC 원시 AbsEvent) : 서브런 1~11 PRD 967 / FADC 968 (서브런 1 에서 1 사건). 옛 postrun 은 같은 계수율에서 24~60 % 만 담았다. 서브런 0 은 PRD 0 / FADC 76 : merge 로그 `/scratch/DAQ_LOG/Merge_log/log_merge_FADC_SADC_v3_5v_run4474_subrun0.txt` 에서 SADC 파일 0 에 trg 0 사건 하나뿐, 그 뒤 FADC trg 2 대 SADC trg 1 로 하나 어긋난 채 파일 끝까지 -> Total merged events 0; 서브런 1 에서 [Missing]/[CORRECTING] 로 다시 맞춤. merge 매크로 쪽 런 시작 문제(4472 서브런 0 의 52 사건과 같은 계열, 추정)이고 postrun 수정과는 무관. 저계수율 수정본 배포 완료 : 새 postrun 23:01:53, 새 감시자 23:37:03 (사용자가 '원치 않으면 재시작 전에 말해 달라' 는 안내 뒤 재시작을 지시). 되돌리기는 rollback/ 의 두 사본.

**폐기 (사용자 지시 "폐기해줘").** 해석 : 되돌릴 수 있게 폐기 -- 자료 묶음에서 빼고(DB · 파이프라인 · 분석) 바이트는 폐기 폴더에 두었다. 완전 삭제(rm -rf)는 사용자 확인 뒤.
- DB 백업 `/Data_ssd/LOG/harness/runcatalog.db.bak-202612042338-before-discard-4470-4473` -> 4470 · 4471 · 4472 · 4473 onlbit=0, runlog 'DISCARDED by user 2026-12-04 (cable problem in cave runs 4470-4473: SADC ch10<->ch20 inputs swapped = PMT 1/PMT 11, PMT 17 ch26 signal cable faulty; cables fixed before run 4474); data moved to /Data_ssd/DISCARDED/20261204-cable-problem, not physics' (4471 은 기존 'boot failed; run never started' 뒤에 ' ; ' 로 덧붙임).
- 같은 파일시스템(/dev/nvme0n1) 안 `mv -T` (§8 예외 -- 자료가 움직이지 않는 이름 바꾸기)로 `/Data_ssd/DISCARDED/20261204-cable-problem/` 에 : RAW/004470 (5,483 파일 · 308,306,125 B) · RAW/004472 (1,538 · 101,110,608 B) · RAW/004473 (2,440 · 199,464,857 B) · replay/004470 (7,139 · 409,681,756 B) · replay/004472 (1,794 · 97,073,903 B) · replay/004473 (3,029 · 227,167,050 B). 전후 파일 수·바이트 동일, 합 1.3 G, README.txt(사유 · 되돌리기 · 삭제 조건). 4471 은 런 디렉터리가 없었다. 옮기기 전 열린 파일 없음(lsof) 확인.
- 다른 사본 없음 : /data · /scratch · 경희대(11-14 부터 백업 꺼짐) · 외장하드. GoodRuns 시트 원장(Y2026B) · RunSummary 표 · mpvwatch 표에도 없었다.
- 남긴 것(기록으로) : DAQ 로그(TCB/FADCDAQ/SADCDAQ_00447x.log), /Data_ssd/CONFIG/00447x.config, mergediag/, 비교 보고서. `v2/VOID-20261204.txt` · `replay/DISCARDED-20261204.txt` 에 무효 표시.
- websummary : 4470 미완결로 막혀 있던 게이트가 풀려 이제 4474(수집 중) 앞에서 대기 (last_run 4469).
- **그래서 위 ⑤⑥ 의 동굴 대 야외 비교 수치(U 0.00278 · H 0.00306 · X 1.007 등)와 PMT 별 MPV 관찰(PMT 10 0.28 배, Type B PMT 21·23·6·25·16·26 0.26~0.82 배, PMT 17 문턱 100 잡음 등), ch10↔ch20 소프트웨어 교정 전제는 폐기된 런(케이블 문제)에서 나온 것이다 -- 기록은 남기되 폐기 런 기준(무효)으로 읽을 것.** 같은 이유로 ⑦ 의 4470·4472·4473 재생본 교체 · 배포 시점 결정 · tailfinish 방침 문장도 지금은 해소됐다(아래).

**비교 v3 (수리 뒤 런용).** `/Data_ssd/LOG/cave-20261203/v3/` : Cave2.C · Cave2Cmp.C · report2.py (v2 복사), `cave-compare3.sh` (동굴 묶음 swap 0, U·X 없음 -- 사용자 문턱 동굴 런이 모두 폐기됨, H1 · H2 · XO 만, 야외 캐시는 v2/outdoor 재사용, 4473 이하 런을 주면 거부), `wait-and-compare3.sh` (v2 와 코드 같고 경로 · runs 4474 · REFCFG /Data_ssd/CONFIG/004474.config 만 다름; 6 h · 12 h · 런 끝 +30 분, 같은 설정 다음 런 따라붙음, 12-08 23:41:59 스스로 끝). pid 1854973, 로그 v3/wait-and-compare3.log. 첫 보고는 4474 자료 6 시간 뒤(12-05 05:4x 경, 추정).

**관찰 (백로그, 막지 않음).** ① 런이 끝난 뒤에 띄운 `postrun --follow` 는 그 런을 처리하지 않는다 -- follow_loop 의 cur 가 비어 있어 heartbeat 정지 분기에서 아무것도 안 한다. 이번엔 4473 이 폐기라 무해했으나, 정상 종료 런 뒤에 pane 을 다시 띄우면 꼬리가 남을 수 있다. ② lag 동안 20 초마다 '재개 지점 탐색 완료 -> subrun -N' (음수) 이 찍힌다(표시만). ③ 서브런 0 merge 매크로 문제(위, 런 시작 누수).

**남은 것.** ① 폐기 폴더 `/Data_ssd/DISCARDED/20261204-cable-problem` 완전 삭제 여부(사용자, 1.3 G, 다른 사본 없음) ② `chain_tailfinish` 를 켤지(4470·4472 폐기로 전제 충족, 사용자 결정) ③ CUPDAQ SADC 읽기 잠 상한 여부 ④ PMT 10 · Type B PMT 21·23 등 MPV 는 4474 자료로 다시 ⑤ Gmail 앱 비밀번호(§11.243) ⑥ GitHub push(사용자).
상황 메일(전문가 목록 + 책임자, 원인·조치·현재 상태·남은 것) 12-04 23:5x : SMTP rc=5 (Gmail 연결 끊김, §11.243) -> 큐 적재 `/Data_ssd/LOG/MAILQ/20261204235955-1886042-191.mail` (to: both).

### 2026-09-09 (저녁) — 크레이트 전원 재투입 뒤 수집 재개 : run 4340. usbreset 은 두 번이 필요했다

#### 11.244 ★★ 서버 이전으로 전원 내림 준비 — 14 회차 외장하드 백업 중단(004099), postrun·dataflow 정지, tmux daq 닫음, hold 유지 (사용자 지시 12-01 17:0x)

정본: `/Data_ssd/LOG/harness/20261201_orchestrator_power-down.md` (시각표 · 전원 내림/복구 순서 · 곁에서 찾은 것). 수치는 거기서.

사용자 원문 : "서버를 옮겨야하니 지금 백업중인거 잠깐 멈추고 모두 전원을 내리게 모든 작업들을 정리해줘"

**착수 때.** 수집은 11-30 22:28 부터 정지(§11.243, run 4469 FADC = PRD 1043, 시트 등재됨, hold 있음). 저장소 서버에서 **14 회차** 백업이 돌고 있었다 — 11-30 23:30 사용자가 `storage-backup-mount.sh` 로 Z4ZC59B7(/backup_hdd) · Z4ZCA0WG(/backup_hdd_2) 를 붙여 사슬을 띄웠고, RAW 세션은 12-01 09:54 에 code=3 (RAW-014 가득, 런 242 남음), PRD 세션(pid 489796)이 004099 를 옮기는 중이었다.

| 시각 (DAQ PC) | 한 것 | 결과 |
|---|---|---|
| 17:09:51 | PRD 세션 bash 에 TERM -> 그 rsync 셋에 TERM | 004099 는 파일 20,936 / 38,795 · 49.3 GB 에서 멈춤, 원본 무손실(대조 전엔 안 지운다). 마지막 완료 004098. 사슬 래퍼·mount 스크립트도 끝남, 잠금 해제 |
| 17:10:35 | postrun · dataflow 셸(+ sleep 자식)에 TERM | 둘 다 "중단 요청" 뒤 exit 130 (dataflow 는 M 단계 도중) |
| 17:11 | 서버 backup_log.txt 에 `종료 code=TERM …` 한 줄 · `daq-alarm.sh --silence` (11-08 부터 돌던 recovery_failed 루프) · 11-06 Claude 시험 루프 정리 · hold 에 사유 추가 · `backup-sheetlog.sh` 1 회 | 시트 back_up_hdd_log 29 행 추가(원장 경유, 되대조 통과). 라벨 RENE-RAW-014 (Z4ZC59B7, 런 91 · 56,061 파일 · 1865.7 GB, 가득) · RENE-PRD-011 (Z4ZCA0WG, 런 189 · 23,140 파일 · 1154.2 GB, 여유 약 635 G) |
| 17:12 | `tmux kill-session -t daq` | chainwatch `gate off` -> 거짓 chain_down 없음. /scratch 를 쓰는 프로세스 0 (`fuser -vm`) |

cron 은 그대로 둔다. hold 가 있고 tmux 가 없으니 chainwatch 는 아무것도 띄우지 않고, 재부팅 뒤 cron 이 저절로 살아나는 편이 끄고 잊는 것보다 안전하다.

**전원 내림 순서 (사용자).** ① (선택) GECO 로 HV 채널 OFF, 보드는 `scripts/pdu-power.sh off 1 2 3` 또는 크레이트 스위치 ② DAQ PC `sudo umount /scratch` ③ 저장소 서버 root : `umount /backup_hdd /backup_hdd_2` -> `shutdown -h now` ④ DAQ PC `sudo shutdown -h now`. ②가 ③보다 먼저여야 이 PC 가 hard NFS 에 매달리지 않는다 (§11.113).

**이전 뒤 복구 순서.** 정전 뒤 순서(§11.225)와 같다 : 서버 켜기 · 10.0.0.10 이 ens6f1 에만 있는지 (10.0.0.11 프로파일이 되살아나면 삭제) -> DAQ PC 켜기 · `findmnt /scratch` · HV 망 "프로파일 1" -> PDU 켜기(TCB 먼저, 30 s 뒤 FADC·SADC) -> `src/NOTICE_CODE_RUN.sh` -> `src/usbreset` 2 회 -> 확인 런 (`is aligned` 8 · LIBUSB 0) -> GECO 채널 출력 ON -> `scripts/daq-tmux.sh` (--start 없이) -> 배열 확인(§11.243, 지표 ≈ 0.155) 뒤 감시자 기동 + `rm /Data_ssd/LOG/chainwatch.hold`.
외장하드 : 베이 1 에 새 RAW 하드, 베이 2 는 PRD-011 그대로 -> 서버 root 로 `bash /home/frontend/storage-backup-mount.sh <새 RAW by-id> ata-ST2000DM006-2DM164_Z4ZCA0WG-part1`. PRD 는 004099 부터 이어진다. RAW 하드가 없으면 PRD-011 만 붙이고 `data_backup_simple_code9.sh --disks /backup_hdd_2 --only prd`.

**곁에서 찾은 것 (고치지 않음, §6).** ① dataflow 잠금 `/tmp/.dataflow.1001.lock` 이 지워진 채였다 (`/proc/<pid>/fd/9 … (deleted)`, systemd-tmpfiles 10 일 정리로 추정) — 그 뒤로는 두 번째 dataflow 를 못 막는다 ② `backup_raw_then_prd.sh` 의 `rc=$?` 는 `"[$(date)] …"` 의 `$(date)` 가 먼저 돌아 늘 0 (오늘 RAW 세션은 code=3 인데 chain.log 는 rc=0) ③ 저장소 서버 시계가 DAQ PC 보다 3 분 29 초 빠르다 (NTP 없음, 추정) ④ chainwatch `--status` 가 gate off 때 'chain_sup_restart_manual=0 이라 다시 띄우지 않는다' 라고 찍는다 (값은 1, 문구만). 메일은 여전히 실패 (16:37 rc 5, 큐 51 + 3 통, §11.243).

**남은 것.** GitHub push (work-web 24 커밋, 전원을 내리기 전에 사용자가 진짜 터미널에서) · 위 전원 내림/복구 순서 · 기록 페이지(아티팩트) 갱신.

#### 11.243 ★★ 강풍으로 VETO 배열이 틀어짐 — run 4469 마감·대기(hold), 판 사이 배열 변화는 11-29 01:08 (run 4467 sub 1203) 부터 (사용자 지시 11-30 22:2x, 분석만 · 하드웨어 무접촉)

정본: `/Data_ssd/LOG/harness/20261130_monitor-analyst_wind-array.md` (분석자 보고) · 산출물 `/Data_ssd/LOG/wind-20261130/` (README.txt · changepoints.tsv · events_summary.tsv · series_10min.tsv · WindCount2.C + wind-count2.sh · rate.py + rate_10min_all.txt = 전체 트리거율 10 분 빈 · png/). 정지 꼬리 후처리 로그 `/Data_ssd/LOG/harness/20261130_postrun-4469-tail.log`. 수치는 거기서.

사용자 원문 : "지금 바람이 너무 많이 불어서 검출기 어레이가 다 틀어졌어 지금 런과 이전 런 어디부터 틀어졌는지 모르겠어, 데이터모니터상에서 갑자기 뭔가 바뀐게 있는 부분이 있는지 확인해주고 데이터 수집은 잠깐 멈춰줘"

**정지 (22:28, 오케스트레이터가 직접).** `chainwatch.hold` 를 먼저 만들고(내용 "hold by user request (wind displaced detector array) 2026-11-30 22:28:31") 감시자 pid 3998487 에만 TERM -> 22:28:31 stop requested -> 22:28:36 `cycle 6 finished : exit=code 0` -> `rcsupervisor stop`. heartbeat phase=ended run=4469 subrun=1042. 고아 rcterm·daq·tcb·merger 0, 포트 7809/7814/7815 비어 있음. DB run 4469 : stime 11-30 05:06:00 ~ etime 22:28:31, onlbit 1, nfadc 26,020,512 / tfadc 62,550.4 s = 416.0 Hz, nsadc 26,019,904, 설정 `..._all30_m6_userthr20261125.config` (4464 부터 그대로). 마감 로그 LIBUSB|TIMEOUT|OVERFLOW TCB 0 · FADCDAQ 0 · SADCDAQ 0 -> 다음 기동 때 usbreset 불필요. 꼬리 `postrun.sh 4469 --from 1040 --to 1042 --heartbeat /dev/null --rawroot /Data_ssd/RAW --log-fallback /scratch/LOG --jobs 2` rc 0 -> FADC 1043 = SADC 1043 = Merged 1043 = PRD 1043, badrun 0. `chainwatch.sh --status` 22:3x : "멈춤 파일이 있다 ... 다시 띄우지 않았다". **hold 를 남겼다 -- 지우면 30 분 안에 자동 재개.** rcterm.params 는 그대로 `_userthr20261125`. 직전 런 DB : 4464 422.7 · 4465 422.6 · 4466 422.1 · 4467 423.8 · 4468 414.4 Hz (전부 24 h, onlbit 1).

**전체 트리거율 (FADCDAQ 로그 초 단위 [STAT] 누적, 10 분 빈).** 4466 : 11-27 05~11 시 422 Hz, 12~15 시 405~413 Hz 로 일시 하락, 17 시 이후 425~427. 4467 : 11-28 17 시까지 425~428, 그 뒤 11-29 05 시까지 서서히 415 (−3 %, 모든 판 공통 -> 기압 같은 공통 모드 추정, 기압 자료 없음). 4468 412~417, 4469 413~418 -- 단차 없음. 즉 전체율로는 배열 변화가 안 보인다.

**배열 변화 시점 (monitor-analyst).** 판 사이 배열이 처음 바뀐 것은 **2026-11-29 01:08 KST ±1 분, run 4467 서브런 1202->1203 경계**이고 정지까지 그대로다. 지금 런(4469)·이전 런(4468) 안에서는 1 분 단위로도 새 기하 단차가 없다(21:00~22:28 포함). 바뀐 판 : Type A 끝 판 1·2 (PMT 38/27, 9/24) 와 B1 판 11·12 (PMT 11/26, 23/25) 사이.
- (판1+판2)&판11 / 판11 AND 0.1554 -> 0.1236 (−20.4 %, 26.7σ), (판1+판2)&판12 −8.5 % (18.7σ), 판1·판2 AND −1.8 / −1.5 % (12~13σ), 판1&판3 −2.0 %, 7 장 사건 +6.3 %, 9 장 −1.8 %. 같은 판 MPV 는 ±3 % 안 -> 빛 수집 변화가 아니라 기하다. 판 1·2 가 한 덩어리로 밀린 것이 유력(추정), 크기는 수 cm(추정, MC 없음).
- 오케스트레이터 독립 재계산(cache2 의 P·X 줄) : run 4467 sub 1143~1202 판11 0.1559 ± 0.0010 -> sub 1203~1262 0.1250 ± 0.0009 ; 판12 0.3333 ± 0.0013 -> 0.3049 ± 0.0013 ; run 4469 마지막 60 서브런(983~1042) 0.1279 / 0.3093. 분석자 값과 일치.

**기하가 아닌 급변 (보고서 표 그대로, 유의도는 사건 창 안 국소값).**
| 사건 | 시각 · 런 · 서브런 | 내용 |
|---|---|---|
| E1 | 11-27 12:09~15:39 · 4466 · 424~634 | PMT 11 신호 −38 % (비트 꺼짐 8.9 -> 32.6 %), B1 3중/A −29 %. 15:37~16:10 회복. 11-26 15~16 h 에도 같은 꼴 -> 낮 시간 효과(추정) |
| E2 | 11-28 06:43:29 · 4467 · 98 | PMT 5 MPV 552 -> 622 (+12.6 %), 판 4 효율 0.9768 -> 0.9854, 정지까지 |
| E3 | 11-28 07:28:29 · 4467 · 143 | PMT 7 비트 꺼짐 4.06 -> 2.53 %, ch14·ch27 비트 꺼진 S_ADC>50 급감 |
| E3b | 11-28 07:45~11:40 · 4467 · 160~395 | PMT 18·20 들쭉날쭉(빛샘 추정). PMT 20 은 10:17~10:19 비트 0 |
| E4 | 11-28 22:05~22:35 · 4467 · 1020~1050 | 혼합(PMT 18 −2.7 %, PMT 33 비트 꺼짐 +24 %, PMT 25 S_ADC>50 8.8 -> 34 Hz, B1 3중/A −24~−29 % 4 분) |
| E5a | 11-29 01:04:34 · 4467 · 1199 | 비트 꺼진 S_ADC>50 이 ch23 (PMT 25)·ch27 (PMT 16)·ch14 (PMT 7) 에서 같은 분에 급증 -- **기하 변화 4 분 전, 밤이라 햇빛 아님**(달빛·바깥 조명·케이블 흔들림, 추정) |
| E5c | 11-29 01:33:35 · 4467 · 1228 | PMT 27 MPV 517 -> 544 (+5.3 %), 판 1 AND +1 % 일부 되돌림 |
| E6 | 11-30 13:29~13:31 · 4469 · 503~505 | PMT 11 비트 꺼짐 10.4 -> 15.0 %, B1 3중/A −7.4 %, 09:30 부터 B2 −5 % (PMT 13 −6 %). 일부 회복 |

**정상 구간 제안.** 기하만 보면 run 4464 sub 0 ~ **run 4467 sub 1201 (11-29 01:07)** ; 채널 상태까지 깨끗한 기준은 run 4466 sub 664 ~ run 4467 sub 97 (**11-27 16:10 ~ 11-28 06:42**, 약 14.5 h) ; B1 분석 제외 4466 sub 423~663 · 4467 sub 1047~1051 · 4469 sub 495 이후 ; 판 5·B2 제외 4467 sub 160~395. E2 이후 판 4 효율이 +0.9 % 바뀌었으므로 PMT 단위 비교는 11-28 06:43 을 경계로.

**복구 확인 지표.** 현장에서 배열을 바로잡은 뒤 30 분 런으로 (판1+판2)&판11 / 판11 AND 가 ≈ **0.155 (틀어지기 전 0.1554)** 로 돌아오는지 본다 (틀어진 뒤 0.1236~0.128). 도구 `/Data_ssd/LOG/wind-20261130/WindCount2.C` + `wind-count2.sh`.

**한계.** 비트 꺼진 S_ADC>50 급변(E3·E3b·E4·E5a)은 빛샘인지 기준선(전기) 변화인지 못 가른다. 낮 B1/B2 저하(E1·E6)는 바람 전(11-26)에도 있어 해·열 영향으로 본다(추정) -- 기하 변화와 겹치면 B1 의 기하 지표가 가려진다. 기상 자료(풍속·기압)는 영광 AWS 시간 자료가 기상자료개방포털 로그인/API 키를 요구해 못 구했다.

**남은 것.** ① 현장에서 판 1·2 와 판 11·12 위치 재고정 -> 30 분 런으로 지표 0.155 확인 ② 수집 재개(hold 삭제 또는 지시) ③ run 4467(01:08 이후)~4469 를 DB runlog 에 '배열 변화' 로 표시할지(사용자 결정, 아직 안 함) ④ PMT 5·27 광결합, PMT 11·13·18 차광·온도 점검. 책임자 메일 한 통은 **발송 실패(rc 5)** — 아래 '이어서'.

**이어서 (23:1x) — 메일이 11-27 01:37 부터 한 통도 안 나가고 있었다.** 마지막 성공 11-27 00:37:13 (sheetlog), 그 뒤 전부 `SMTPServerDisconnected: Connection unexpectedly closed` (rc 5).
- 막힌 것 : `/Data_ssd/LOG/MAILQ` 33 통 + `/scratch/MAILQ` 2 통 (11-30 23:12 `netsync.sh --status`). 전부 책임자용(routine) — sheetlog · rotate 4466~4469 · backup_session · ★ 저장소 백업 '하드를 다 썼습니다'(11-27 10:32 런 329 개 남음 · 23:45 런 469 개 남음 — 13 회차는 11-27 에 두 하드가 차서 끝났다). 전문가용 경보(restart · fatal · rate)는 그 사이 생기지 않았다. 이 기록의 책임자 메일 본문은 `/Data_ssd/LOG/harness/20261130_mail-wind-array-body.txt` (큐에 안 들어가 자동 재발송 없음).
- 좁힌 것 (메일 보내지 않고 시험) : smtp.gmail.com IPv4 587 인사말 · STARTTLS 정상, 465 TLS 인사말 정상, 그러나 **설정된 계정으로 login 하는 순간 587·465 둘 다 서버가 연결을 끊는다**. 535(비밀번호 거부)가 아니라 무응답 끊김 → 포트·망이 아니라 Google 계정 쪽 차단으로 본다(추정). ★ 12-08 정정 : 실제로는 535 였다 — smtplib 이 가렸다 (§11.247 이어서). ★ 12-08 17:39 새 앱 비밀번호로 복구 (§11.247 이어서). IPv6 는 경로가 없다(Network is unreachable, 원래 그렇다).
- 감시의 구멍 : `netsync.sh` 의 smtp 검사는 587 TCP 연결만 봐서 내내 'smtp=ok' 였고, `mailq-send.sh` 는 rc 5 를 망 실패로 보고 시도 횟수에 세지 않아 failed 로도 안 가 — 알림이 메일뿐이라 4 일 동안 아무도 몰랐다.
- 사람이 할 것 : `config/notify.params` 의 `smtp_user` 구글 계정에 로그인해 보안 알림·앱 비밀번호를 확인하고, 필요하면 새 앱 비밀번호를 `smtp_pass` 에. 그러면 5 분 안에 큐 35 통이 한꺼번에 나간다(오래된 sheetlog 들을 먼저 지울지는 선택). 그동안 5 분마다 두 큐가 로그인을 한 번씩 시도한다(계정이 계속 의심받을 수 있다, 추정).


#### 11.242 ★ PMT 18·33 시간별 MIP MPV 감시 — cron 매시 22 분, 기준의 0.85 배 아래 2 시간이면 책임자 메일 (사용자 지시 11-26 21:0x, 분석만 · 수집 무접촉)

정본: `/Data_ssd/LOG/harness/20261126_orchestrator_mpvwatch.md`. 수치는 거기서. 감시 파일은 저장소가 아니라 `/Data_ssd/LOG/mpvwatch/` (다른 임시 감시 veto-check · daqerr-watch · ratelog 와 같은 자리). 문턱·창은 `mpvwatch.py` 머리의 상수다.

사용자 지시 (원문) : "응, PMT 18·33 시간별 MPV 감시 걸어줘". §11.241 끝에서 제안한 것이다. 11-19 밤 PMT 18·33 신호 감소(§11.238)는 원인 미상이고, 새 문턱(167 · 221)에서는 이 두 채널 효율이 먼저 떨어질 수 있다. 수집·하드웨어·설정은 건드리지 않았고 cron 한 줄만 더했다. 메일은 보내지 않았다.

| 파일 (`/Data_ssd/LOG/mpvwatch/`) | 하는 일 |
|---|---|
| `MpvHour.C` | PRD 묶음 → 채널마다 표본의 S_ADC 히스토그램(10 ADC 빈) → 봉우리 창 란다우 적합. MPV(ROOT p1) · 오차 · σ · χ²/ndf · 5 빈 이동평균 봉우리 · 자기 비트 꺼짐 몫 |
| `mpvwatch.py` | 끝난 시각마다 서브런 6 개 중 1 개(≈ 10 파일)를 적합 → `mpv_hourly.tsv` 에 (런, 시각) × 30 채널 줄. 판정 · 메일 · 상태 |
| `mpvwatch.sh` | cron 진입점. flock · `thisroot.sh` · nice 15 / ionice 7. `--status`(읽기 전용) · `--no-mail` · `--runs R…`(되메움) |
| `mpv_hourly.tsv` · `mpvwatch.state` · `mpvwatch.log` · `replay-4457-4459/` | 표 · 경보 상태(JSON) · 로그 · 11-19 밤 되돌려 보기(메일 미리보기 포함) |

**표본을 바꾼 이유.** 11-21 의 `HourMpv.C` 는 판 AND(자기 비트 + 짝 비트) 표본이었다. 지금 PMT 18 문턱이 167, PMT 33 이 221 이라 자기 비트를 요구하면 분포가 그 문턱에서 잘려, 11-19 처럼 MPV 가 230 대로 내려가면 적합이 왜곡된다. 그래서 **짝 비트 ON + 다른 채널 비트 ≥ MTHRSM(6)** 표본을 쓴다. 자기 채널이 켜지든 안 켜지든 기록되는 사건이라 자기 문턱이 분포를 자르지 않고, 자기 비트 꺼짐 몫은 '이 판을 지난 뮤온에 대한 그 채널의 비효율'이 된다. 적합 창 규칙은 §11.240 3부와 같다(이동평균이 봉우리의 30 % ~ 50 % 가 되는 자리, 최대 6 회 되풀이, 봉우리는 100 ADC 위).

**설정 읽기 · 시각.** 채널↔PMT · 문턱 · MTHRSM 은 런마다 `CONFIG/<런>.config` 사본에서 읽는다(`/Data_ssd|/data|/scratch`, 없으면 DB 의 config 경로). 기준은 같은 `cfgid`(PID 순서 + THR 30 값 + MTHRSM 의 해시) 끼리만 섞으므로 문턱을 바꾸면 6 시간 동안 기준을 다시 쌓고 그동안 판정하지 않는다. 서브런 중간 시각 = 런 시작 + 60 s × 서브런 + 30 s 를 시계 시간으로 묶는다(런 시작은 DB stime, 없으면 heartbeat time − daqtime, 그것도 없으면 FADC 00000 mtime − 60 s). 시각이 끝나고 20 분 뒤에 처리하고, PRD 가 빠졌으면 6 시간까지 기다린 뒤 있는 파일로 처리한다. 유효한 시각 = 파일 6 개 이상 + 적합 성공.

**판정 (PMT 18 · PMT 33).**

| 항목 | 규칙 |
|---|---|
| 기준 | 같은 cfgid 의 지난 72 h MPV 중앙값 (유효 6 h 이상) |
| 저하 경보 | 0.85 배 아래가 유효 시간 2 개 연속. 이때 기준을 고정 |
| 회복 | 고정 기준의 0.92 배 이상이 2 개 연속 |
| 메일 | 상태가 바뀔 때만 한 통, 책임자만 (`send_mail.py --to routine`). 본문에 최근 10 시간 표(MPV · 기준 대비 · 자기 비트 꺼짐 % · 짝 PMT 비 · 다른 Type A 중앙 비)와 할 것(GECO 로 그 채널 HV 전압·전류, 텐트 온도·작업) |
| 오래된 사건 | 끝난 지 6 시간이 넘은 시각은 메일하지 않음 (되메움 보호) |
| 발송 실패 | state 에 두고 다음 회차에 다시 보냄 (48 h 까지) |

**검증 (실측, 정본 §3).**
① 11-19 밤 되돌려 보기 (run 4457~4459, 75 시간, `--no-mail`, 당시 문턱 100). MPV · 자기 비트 꺼짐 % :

| 시각 | PMT 18 | PMT 2 (짝) | PMT 33 | PMT 12 (짝) |
|---|---|---|---|---|
| 11-19 21 | 426 · 0.7 % | 344 | 508 · 0.7 % | 462 |
| 11-20 00 | 401 · 0.9 % | 342 | 480 · 0.8 % | 462 |
| 11-20 04 | 330 · 2.1 % | 341 | 430 · 1.2 % | 456 |
| 11-20 05 | 307 · 2.9 % | 341 | 416 · 1.3 % | 451 |
| 11-20 07 | 240 · 6.1 % | 325 | 364 · 2.2 % | 437 |
| 11-20 09 | 257 · 5.0 % | 327 | 373 · 2.0 % | 439 |
| 11-20 10 | 384 · 1.4 % | 346 | 469 · 0.8 % | 457 |
| 11-20 12 | 426 · 0.7 % | 351 | 500 · 0.8 % | 465 |

`[ALERT]` 는 PMT 18 · PMT 33 모두 11-20 05 시에 났다 (MPV 307 = 기준 426 의 0.72 배 · 416 = 519 의 0.80 배, 기준 35 h). 그때 감시가 돌았다면 06:22 에 메일 한 통이 나갔다. `[RECOVER]` 는 둘 다 12 시다. 저하는 두 PMT 고유다 (최저에서 짝 PMT 2 0.94, PMT 12 0.95, 다른 Type A 중앙값 0.965). 저하 창 밖 53 시간의 기준 대비는 PMT 18 0.954~1.017, PMT 33 0.944~1.014. 11-21 표와 같은 모양이다(07 시 HourMpv 231 · 371, 이번 240 · 364).
② 지금 설정 (run 4464 · 4465, 11-25 05 시 ~ 11-26 20 시, 40 시간) : PMT 18 MPV 411~441 (기준 423, 0.98~1.05, 자기 비트 꺼짐 1.47~2.49 % · 문턱 167) · PMT 33 MPV 504~531 (기준 513, 0.98~1.05, 꺼짐 1.23~2.14 % · 문턱 221). 짝 PMT 2 · 12 비 0.97~1.02, Type A 중앙 비 0.99~1.01. 낮(11~18 시)에 MPV 가 2~5 % 오르고 꺼짐 %가 내려간다 (온도 탓으로 본다, 추정). 문턱 100 이던 run 4458 평소 꺼짐은 PMT 18 0.7 % · PMT 33 0.6 % 라 지금 문턱에서 약 1~1.5 %p 늘었다 (문턱 차이 탓, 추정).
③ cron 환경 : `env -i` · `cd /` 에서 별도 폴더로 run 4465 를 처리해 rc 0, 16 시간, 본 표와 diff 0. `--status` 도 같은 환경에서 정상. 11-19 사례 본문을 미리 만들어 `send_mail.py --dry-run` 이 수신자를 책임자 한 명으로 풀었다 (보내지 않음).

**설치.** cron `22 * * * * /Data_ssd/LOG/mpvwatch/mpvwatch.sh >/dev/null 2>&1` (crontab 백업 `~/crontab.bak-20261126215059`). ✅ 첫 실제 회차 11-26 22:22:02~22:22:35 정상 : run 4465 21 시 PMT 18 MPV 431.5 · 꺼짐 1.77 % · PMT 33 528.1 · 1.28 %, 알림 0. 기본 창(heartbeat 런 − 2)이라 run 4463(문턱 100 설정)의 13 시간도 함께 채웠다 — cfgid 가 달라 기준에 섞이지 않고, 지난 시각이라 판정도 건너뛴다. 그 밤 시간의 꺼짐은 PMT 18 0.72~0.85 % · PMT 33 0.61~0.81 % 로, 문턱을 올린 뒤 같은 밤 시간(약 2.0 %)과 대조된다. run 4464 · 4465 의 40 시간은 `--no-mail` 로 되메웠다 (알림 0). 멈추기 : crontab 에서 그 줄을 지운다 (표 · 상태 · 로그는 남는다). 상태 : `/Data_ssd/LOG/mpvwatch/mpvwatch.sh --status [--hours N]`.

**한계.** 저장소 밖 파일이다. 0.85 × 2 h 는 11-19 에서 저하 시작(22 시) 7 시간 뒤, 최저(07 시) 2 시간 전에 울린다 (0.90 이면 1 시간 빨라지나 평소 최저 0.944 와의 여유가 좁다). HV 를 일부러 바꿔도 설정 파일이 그대로면 기준이 유지돼 경보가 난다. 시각 경계는 ±수 초(서브런 60 s 균등 가정). 메일은 책임자에게만 간다 (전문가 목록은 원인 확인 뒤 판단).

**남은 것.** 11-19 원인 확인(HV 전류 기록 · 온도 · PMT 고정, 사용자). 첫 회차 확인은 끝났다(위 설치 단락).

#### 11.241 ★★ run 4464 : SADCT THR 를 사용자 지정 30 값으로 (MTHRSM 6 그대로), 계수율 456 → 424 Hz (사용자 지시 11-25 05:0x, 경희대 백업은 계속 꺼짐)

정본: `/Data_ssd/LOG/harness/20261125_threshold-change-operator_userthr.md` (시각표 · CID 대조 표 30 행 · 검증 표 · 되돌리기). 수치는 거기서.

사용자 지시 (원문) : "THR 227 252 303 290 295 311 323 285 127 167 293 191 209 221 295 287 213 274 298 234 287 287 163 341 618 481 240 194 184 102 값으로 변경해서 데이터 받고 싶어".

**설정.** 새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_m6_userthr20261125.config` (md5 e2b73451…) = `_pidfix_all30_thr100_m6_pmt20thr60` 사본에서 SADCT 활성 THR 줄만 CID 1~30 = 위 30 값 (옛 줄은 주석). 비주석 diff 는 THR 한 줄 · MTHRSM 6 · MTHRF 4 · SWF/SWSM 0 1 0 0 · FADC THR 100x4 · PID pidfix 그대로. CID 1~29 는 100 → 127~618, CID 30 (PMT 20) 은 60 → 102 (11-18 의 THR 60 이 풀림). 값은 우리 분석 표(`veto-landau-20261121/`) 어느 열과도 일치하지 않아 '사용자 지정 30 값'. 3부 제안 줄(§11.240)과는 −8 ~ +82 (중앙 +11) 차이, 비교만이고 판단은 사용자 몫. `config/rcterm.params` 백업 `.bak-20261125a` (= `_pmt20thr60`).

| 시각 (11-25) | 사건 |
|---|---|
| 05:04:06 | `touch chainwatch.hold`, 감시자 pid 3116167 에만 TERM → run 4463 exit 0 (11-24 17:44:50 ~ 05:04:06, 11 h 19 m, nfadc 18,589,072 / 40,756.1 s = 456.1 Hz, onlbit 1) |
| 05:04:10 | 마감 USB 오류 TCB · FADCDAQ · SADCDAQ 0 → usbreset 불필요, 고아 0, 포트 비어 있음 |
| 05:04:31 | tmux %2 에서 평소 감시자 명령 (pid 3998487) |
| 05:04:43 | **run 4464 Running** (수집 공백 약 37 초) |
| 05:09:31 | 감시자 `DRAM check run=4464 : is aligned 8 / 8, Fail to align 0` |
| 05:10:01~07 | chainwatch `rotate` 4463 → 4464 (간격 36 초), 책임자만 메일 rc 0 |
| 05:11:23 | `rm chainwatch.hold` |

4463 후처리 : FADC = SADC = Merged = PRD 680, badrun 0 (꼬리 00679 도 postrun --follow 가 처리).

**run 4464 검증 (실측).**

| 항목 | 결과 |
|---|---|
| SADCT THR config · registered | 새 30 값과 글자 단위 일치 (미사용 슬롯 50 50 은 4463 도 같음) |
| PID | pidfix 순서 그대로 |
| TCB | MTHRF 4 · MTHRSM 6/6 · TSWF/TSWSM 0 1 0 0 · FADC THR 100x4 · FADCT mid 3 @3 · SADCT mid 65 @4 |
| DRAM · USB (daqtime 364 s) | is aligned 8 / Fail 0 · TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| `CONFIG/004464.config` · DB config | 새 파일과 cmp 동일 · `…_userthr20261125.config` |
| 4463 대 4464 TCB 로그 diff | THR 줄 · 소켓 포트 · ch2 calibration delay · pedestal ±1 뿐 |
| 계수율 (daqtime 364 s) | FADC ar 424.0 · SADC ar 424.0 Hz (4463 456.1 Hz 의 0.93 배) |
| PRD sub 0 (60 s) 사건 | 4463 27,392 → 4464 25,476 (0.930), 30 채널 전부 비트 있음 |
| 채널 비트 4464/4463 | Type A 0.92~0.98 (합 0.947) · B1 0.83~0.86 (0.838) · B2 0.82~0.88 (0.847), 오른 채널 없음 |

20 kHz 경고선과 350 Hz 아래 어느 쪽도 아님. 에뮬레이션 기대 3부 줄 430.2 Hz · 2부 줄 418.5 Hz (현재 459.3)와 같은 크기 (추정 : 새 줄이 3부 줄보다 대체로 조금 높아 그 사이).

**감시.** `/Data_ssd/LOG/veto-check-4464.sh` (pid 4015215, PRD 12 개 뒤 veto-history, 비교 4463 · 4462) — 기록 시점에 `veto-check-4464.log` 는 아직 없다 (대기, 패널 Hz 비교는 결과가 나온 뒤). daqerr-watch 는 걸지 않음. 메일은 chainwatch 자동 rotate 한 통뿐, 이 기록 작업은 보내지 않았다.

**되돌리기.** `touch /Data_ssd/LOG/chainwatch.hold` → `cp -p config/rcterm.params.bak-20261125a config/rcterm.params` (= `_pmt20thr60`) → 감시자 TERM → 마감 확인 뒤 tmux %2 에서 같은 명령 → `rm chainwatch.hold`. 다음 로테이션 11-26 05:04 경 (감시자 launch + 24 h).

**기록.** `docs/threshold-changes.log` 05:04 행 · `docs/THRESHOLD-HISTORY.md` 4464~ 행(PRD 의 S_THR 가 새 30 값) · 설정 파일 주석. 시트 Description 접두어는 `append_runs.py` 가 런 설정 사본으로 자동 (추정).

**남은 것.** veto-check-4464 결과(패널 Hz) · 새 문턱의 PMT 효율은 이 설정의 자료로 다시 볼 것(분석은 사용자 요청 시) · 경희대 백업 재개 여부(§11.233, 4450 이후 런은 경희대 사본 없음) · GitHub push 는 자격증명 만료 시 사용자 몫.

#### 11.240 ★★ VETO 30 채널 전하분포 란다우 메인 우선 적합 (3부) — 봉우리 창의 란다우를 먼저 맞춰 고정하고 둘레 함수는 그다음, MPV·THR 표, 효율 대조, 덱 109 장 (사용자 지시 11-23, 분석만 · 수집·하드웨어·설정 무접촉, 제안만 — 적용 안 함)

정본: `/Data_ssd/LOG/harness/20261123_orchestrator_veto-mainfirst-part3.md` · 산출물 `/Data_ssd/LOG/veto-landau-20261121/mainfirst/` (README.md = 함수·순서·재현 · mm_mpv_thr_table.tsv · mm_best_w0.tsv · mm_thr_line.txt · mm_tail_ratio.tsv · mm_s1_v1~v5.tsv · mm_all_alt8.tsv · mm_iter_alt8.tsv · png/ 69 장) · 효율 대조 `…/cmp/` (sets.tsv 의 `mm_main`) · 덱 소스 `…/deck/gen_part3.py`. 30 행 표 전문은 여기 싣지 않는다. 1부 §11.238, 2부 §11.239.

사용자 지시 (원문) : "멀티 펑션 피팅 결과가 너무 마음에 안들어, 일단 주요 메인 함수는 피크영역을 커버하는 란다우 함수가 메인이야. 먼저 란다우 메인함수로 피팅을 하고 피팅한 결과를 메인 파라매터로 넣고 이후에 다른 함수들을 적당히 피팅을해야해... 다시해줘"

**함수와 순서.** 자료는 1·2부와 같다(run 4454~4460, 11-19 밤 제외, ch29 는 THR 60 런만).
```
f(x) = LOW + MAIN·S + TAIL + BUMP        x ∈ [THR+20, max(q99.7, 6·peak)]
MAIN = A·Landau(MPV, σ)    1단계 : 봉우리 창에서만 맞추고 고정. 창 = 자료 높이 왼쪽 30 % ~ 오른쪽 50 % 에서 시작 → 맞춘 란다우의
                           같은 높이 자리로 되풀이(최대 40 회), 둘째 봉우리가 있으면 골에서 끊는다
S    = ½erfc((x−xs)/ws), xs = 창 끝 + 2ws + d      창 위에서 란다우의 무거운 꼬리를 끈다 (ws 0.5~8σ)
TAIL = At·exp(−(x−xs)/λ)·½(1+erf((x−xs)/ws))      꺼진 자리를 잇는 지수 꼬리
LOW  = 지수 | 1차·erfc 차단 | 0차·erfc 차단 (차단 ≤ 창 시작)      BUMP = 없음 | 가우스 | 둘째 란다우 (중심 ≥ 창 끝)
문턱 후보 = 1단계 란다우의 MPV − 2σ. 9 조합 가운데 봉우리 자리 란다우 몫 ≥ 0.90 · 창 안 다른 함수 ≤ 10 % 에서 BIC 최소
```

**결과.**
- 봉우리 자리 란다우 몫 ≥ 99.7 %(30 개), 창 안 다른 함수 ≤ 2 %. 고른 꼴 1차+L2 18 · 1차+G 5 · 0차+L2 5 · 지수+L2 1 · 0차+G 1.
- 문턱 후보 : 1부와 25/30 이 ±10 ADC 안(차이 중앙 +3; 다른 것 PMT 13 +78 첫 봉우리만 · 2 +20 · 12 +17 · 11 +16 · 21 +11). 2부보다 모든 PMT 에서 8~84 낮다(중앙 43).
- χ²/ndf 전 영역 2.9~83.2 (중앙 23; Type A 중앙 26.6 · B 6.8), 27/30 은 χ² 의 절반 넘게가 봉우리 창에서. 창 안 란다우 단독 5~997 (중앙 166). 모형 오차 f 중앙 2.7 %, 봉우리 빈 통계 오차 0.1~0.4 %.
- 꼬리 : Type A(PMT 2·18 제외) 자료/란다우 +10σ 0.45~0.72 · +20σ 0.17~0.28, 창 위 사건 수를 란다우가 1.01~1.35 배로 예측 → 꼬리를 끄는 항이 필요했다. Type B 는 9/12 가 반대(자료가 많다).

제안 줄 (CID 순, `mainfirst/mm_thr_line.txt`, 미적용, PMT 2 는 91.5 → 현재 100) :
`THR 212 253 292 278 292 290 318 276 100 162 288 178 193 219 284 280 188 247 279 242 255 274 127 340 536 458 241 202 183 95`

| 세트 | PMT 효율 A % | 판 효율 A % | 트리거율 Hz | 11-19 밤 PMT 18 · 33 % | 판 끝/가운데 % |
|---|---|---|---|---|---|
| 현재 | 99.3~100 | 97.9~100 | 459.3 | 97.7 · 99.3 | 99.2 / 99.7 |
| 1부 MPV−2σ | 97.8~99.3 | 95.3~98.2 | 431.0 | 93.1 · 93.4 | 95.3 / 98.6 |
| 2부 MPV−2σ_L | 93.2~97.9 | 89.2~95.0 | 418.5 | 87.9 · 85.9 | 87.3 / 95.5 |
| **3부 MPV−2σ** | **97.9~99.3** | **95.4~98.1** | **430.2** | **92.7 · 93.1** | **95.1 / 98.5** |
| 효율 기준 권고 | 99.1~99.9 | 97.3~99.3 | 442.1 | 97.7 · 98.1 | 97.7 / 99.3 |

**점검.** ① 창 변형 다섯(50/50 · 20/50 · 30/70 · 30/35 · 60/70) : ±(통계 ⊕ 창 변화 ½) 중앙 5.8 ADC, 크게 움직이는 것 PMT 25(281~351) · 2(58~106) · 13 · 8 · 6 · 26.
② 교대 재적합(란다우를 자료 − 다른 함수에 다시, 8 회, `alt8`) : THR +0.8~+13.2 (중앙 +4.4), σ 0.3~16 % 좁아지고 26 개는 수렴하지 않음 → 채택하지 않음(2부와 같은 방향의 표류).
③ 항 이름은 꼴일 뿐 : PMT 28 의 1,150 근처 둘째 봉우리는 둘째 란다우가 아니라 지수 꼬리 항(켜지는 가장자리)이 맡았다.

**조심할 PMT.** 2(창이 늘 문턱에서 시작, MPV−2σ 91.5 < 100) · 25(±35) · 13(첫 봉우리만) · 20(ADC 빗살, 창 χ²/ndf 499) · 11 · 12(1부는 넓은 범위 293~1,013 · 251~1,158 의 란다우) · 18 · 33(11-19 밤).

**덱.** `https://claude.ai/artifact/2DgZJZxmQWKZmcKi68hdwU` 버전 12 = 109 장 (3부 19 장 `p3title`~`p3end` 을 2부 뒤 · 백업 앞에, 11 은 그림 asset 만). 생성기 `deck/gen_part3.py` 는 문장 속 수치도 표에서 계산한다.

**교훈.** ① "메인 먼저" 를 지키려면 1단계 란다우를 고정할 것 — 다시 풀면 높은 쪽 함수가 봉우리 옆구리를 가져가 σ 가 계속 좁아지고 문턱이 오른다. ② 봉우리 폭(σ 115~180)에 맞춘 란다우는 꼬리가 자료보다 무겁다 — 폭의 대부분은 위치·각도·광전자 통계 퍼짐으로 본다(추정). ③ 덱 문장의 수치를 손으로 쓰면 표와 어긋난다 — 이번에 '1~3 %' · '모든 PMT' · '대부분 8 회 뒤에도' · '둘째 란다우가 맡는다' 를 게시 전에 표로 고쳤다.

**곁들여 (같은 세션 11-23) — 외장하드.**
- 11 회차는 11-14 01:51:58 종료 code=3 (RAW-011 WFL19BTF 가득, 런 108 · 5,907 파일 · 1,866.7 GB, 남은 런 1,249). 시트 `back_up_hdd_log` 108 행은 로컬 원장 먼저 → 시트 동기화 순서로 등재돼 있었다(원장 sent 2,383 · pending 0, 사용자 질문에 확인).
- 저녁 첫 확인 때 꽂힌 새 하드 Z4ZC0CM5 는 비어 있었고 RAW-011 은 유령 마운트였다(새 하드를 꽂을 때 2 베이 독이 다시 열거된 것으로 추정). 22:30:11 dmesg `Aborting journal on device sdd1` → **RAW-011 을 다시 꽂으면 `e2fsck -f` 먼저.**
- 22:33~22:36 사용자가 빈 하드 두 장을 마운트 : `/backup_hdd` = ST2000DM006-2DM164 **Z4ZBZE1E** ext3(2018 포맷) UUID bfa87b84-33a8-4bca-bb5f-e03851360b4f · `/backup_hdd_2` = ST2000DM006-2DM164 **Z4ZCAPYK** ext4(22:34 포맷) UUID 8118eec5-f39a-46d8-8409-ad309c70c195. 둘 다 `RENE_data_backup` frontend 소유, 1.7 T 여유, 세션 없음. **12 회차 시작은 사용자 지시 대기** (베이 1 `--only raw` → 베이 2 `--only prd`, 라벨은 cron 이 RENE-RAW-012 · RENE-PRD-009 로 줄 예정).
- 교훈(추정) : 하드를 꽂기 전에도 이미 마운트된 하드를 umount 할 것 — 꽂는 것도 독을 다시 열거한다.

**남은 것.** 문턱 줄 선택(3부 / 효율 기준 권고 / 그대로) · 11-19 밤 원인 확인 전 적용 여부 · Type B 절대 효율 런 · 12 회차 시작 지시 · GitHub push(사용자). 메일은 보내지 않았다.

#### 11.239 ★★ VETO 30 채널 전하분포 전 영역 다중 함수 적합 (2부) — 채널별 최선 MPV·THR 표, 효율/트리거율 대조, 위치 조각 분석, 덱 90 장 (사용자 지시 11-21 밤, 분석만 · 수집·하드웨어·설정 무접촉, 제안만 — 적용 안 함)

정본: `/Data_ssd/LOG/harness/20261122_orchestrator_veto-multifit-part2.md`(종합, **최종 결과는 그 §9**) · `20261121_monitor-analyst_veto-multifit.md`(universal function · 51 모형 비교) · `20261122_monitor-analyst_veto-multifit-best.md`(Type B 둘째 Landau hand-back 원문). 최종 수치는 `/Data_ssd/LOG/veto-landau-20261121/multifit/mf_best_{mpv_table,thr_table,select,fit,params,init,iter,sys,post}.tsv` · `mf_best_thr_line.txt` · `mf_box1_vs_box2.tsv`(첫 단계 대 최종, 첫 단계의 표는 `mf_box1_*.tsv` 에 동결) · `…/cmp/`(README §4, `sets.tsv`) · 그림 `multifit/png_best/` · 재현 `multifit/README.md`(box2 · box3 절) · 덱 소스 `…/deck/`. 30 행 표 전문은 여기 싣지 않는다. 1부는 §11.238.

사용자 지시 (원문 요지, 전문은 정본 §0) : "카이스퀘어 값이 별로 좋지 못하네, 제대로 피팅된 것 같지 않아 … 전 영역에서 피팅을 할때 어떤 함수를 넣으면 좋을지 … 멀티 함수 피팅 … 최적의 universal function 을 만들어서(초기파라매터도 구할것) 전 영역에서 1차 피팅을 하고, 피팅후 얻어지는 파라매터로 다시 2차 피팅 … 여러번의 피팅을 통해 카이스퀘어값이 제일 좋은 피팅 결과를 가지고 MPV 값과 thr 값을 다시 정리해서 테이블로 … 슬라이드 이후페이지로 추가 … 더 낫고 효율적인 방법을 찾아서 백업페이지에 추가적인 분석 방법을 제안 … 그 방법으로 수행했을때의 결과도 페이지로."

**자료.** 1부와 같은 run 4454~4460 (서브런 6 개마다 1 개), 판 AND 표본 2,924 만 사건, run 4458 의 11-19 22 시~11-20 10 시(130 파일) 제외. 전하 = PRD `S_ADC`, 20 ADC 빈. ch29(PMT 20)는 THR 60 런(4457~4460)만.

**함수 (자유 모수 16).**
```
f(x) = LOW + MAIN + HIGH + FAR      x ∈ [THR+20, max(q99.7, 6·peak)]
LOW  = max(0, A0 + (A1−A0)(x−THR)/(xc−THR)) · ½erfc((x−xc)/wc)
MAIN = N1·W·[Landau(MPV, σ_L) ⊗ Gauss(g)]                  MPV, σ_L 을 여기서 읽는다
HIGH = N2·W·Gauss(μ2, σ2)   또는   N2·W·Landau(k·MPV, σ2)   채널마다 고른다 (k ≤ 8)
FAR  = N3·exp(−(x−x3)/λ)·½[1+erf((x−x3)/(0.25 x3))]·½erfc((x−xe)/we)
문턱 후보 = MPV − 2σ_L (요청 정의) · 병기 = MAIN 의 누적 1.41 % 지점
```
뼈대는 후보 51 조합(문턱 쪽 3 × 봉우리 위 4 × 먼 꼬리 유무 2 × 문턱 처리 2 + Landau⊗Gauss 3)을 30 채널에 맞춰 비교해 골랐다(세 항만으로는 χ²/ndf 중앙값 66 이 한계).
**초기 모수** : 히스토그램에서 읽는 규칙(봉우리 = 5 빈 이동평균 최댓값, σ0 = FWHM/4.02, MPV0 = 봉우리 + 0.223σ0, HIGH = 봉우리의 2~4 배 구간, FAR = 6 배 위 로그 기울기, g0 = 0.5σ0), 값은 `mf_best_init.tsv`.
**반복** : 1 차 = 초기값에서, 2 차부터 직전 최선에서 다시 + 모수 ±15 %·±30 % 흔든 20 시작, 5 회 이상, 개선 < 0.01 % 면 정지(6~8 회). 첫 단계의 시작값 A(규칙)·B(란다우 봉우리 적합)·C(이웃 채널 최종값)·D,E(비교 단계 둘째 Landau 결과).
**세 단계 (11-22).**
① 첫 단계 (~03:4x, 덱 버전 7) : 위 반복. Type A 18 전부 Gauss · Type B 10 Landau2, χ²/ndf 중앙 2.35, PMT 7·10 이 8.31·11.17 — 이때는 '모형의 한계' 로 읽었다(틀렸다).
② 넓힌 범위 box2 (04:0x~05:4x, 버전 8) : 채택 적합 12 개(ch0 2 4 5 6 7 10 12 13 14 15 19)에서 FAR 의 켜짐 자리 x3 가 하한(봉우리의 2 배)에 붙어 있음을 찾음 → 하한 셋을 봉우리까지 내리고(x3 ≥ peak · Gauss μ2 ≥ MPV0 · Landau2 k ≥ 1; 전에는 2·peak · 1.2·MPV0 · 1.3) 두 꼴 모두 앞 단계의 답에서 이어 맞춤 → PMT 7 1.41 · PMT 10 2.36, 중앙 2.06, Type A 4 개가 Landau2 로.
③ 이웃 출발 box3 (06:0x~06:5x, 버전 9) : box2 에서 Type A 의 Landau2 후보 셋(ch7 12 14)이 비교 단계 값(53.6 · 15.2 · 60.5)에서 못 벗어난 채 Gauss 와 견줘진 것을 찾음 → Type A 18 채널을 두 꼴 모두 수렴한 이웃의 답(Gauss 판 = PMT 7, Landau2 판 = PMT 1)에서 한 번 더 출발 → 7 채널에서 더 낮은 답 채택(ch1 2.40→1.62 · ch9 1.09→1.00 = Gauss, ch5 2.13→1.44 · ch7 2.88→1.97 · ch11 2.73→1.40 · ch12 2.30→1.44 · ch13 2.04→1.20 = Landau2), 중앙 1.66. 여기서 멈춤.
**채택 규칙** (`MfSelect.C`) : 후보 = 두 꼴 × 최대 세 단계. (a) 주 성분 최댓값이 자료 봉우리에서 0.3 FWHM(주 성분) 이내, (b) 주 성분/전체 ≥ 0.5 를 **주 성분 최댓값 자리와 자료 봉우리 자리 둘 다에서**, (c) HIGH 위치가 한계에 안 붙음 — 을 만족하는 것 중 χ²/ndf 가 작은 쪽. 뒤 단계는 정말 낮을 때만(상대 1e-4) 앞 단계를 대신한다.

**결과 (최종).**
- 채택 `GGLGLLLLGGLLLLGGGGLLLLGLLLLLLG` : Type A 9 Gauss (PMT 38 27 24 2 18 7 10 19 8) + 9 Landau2 (PMT 9 15 30 4 5 1 3 12 33), Type B 10 Landau2 (PMT 29·28·11·26·25·13·21·17·16·6, k = 4.43·3.38·1.62·1.87·2.22·1.81·4.44·2.32·2.57·2.08), PMT 23(ch22)·PMT 20(ch29)은 Gauss.
- χ²/ndf (통계 오차만) : Type A 1.00~3.32 (중앙 1.52), Type B 1.29~3.01 (중앙 1.79), 전체 중앙 **1.66**, 4 이하 30/30 · 3 이하 27/30 · 2 이하 20/30 (최대 PMT 24 3.32). 같은 전 영역에 Landau 하나 = 125~6,989 (중앙 3,277).
- 빈별 모형 오차 f (χ²/ndf = 1 이 되는 값) : Type A 0.00~1.83 % (중앙 0.39), Type B 0.64~9.85 % (중앙 1.98). 1/100 이항 솎음 χ²/ndf 중앙 0.98, p > 0.05 27/30.
- MPV : Type A 280~488 (1부보다 −11~−28 %), Type B 164~830 (−22~+10 %; PMT 13 은 1,059 → 830 = 두 봉우리를 나눔). σ_L : Type A 38~97 (중앙 53), Type B 28~127.
- 문턱 후보 MPV − 2σ_L : Type A 138~376 (1부보다 +40~+82), Type B 109~577 (+1~+119). 추가 손실(짝 PMT 가 켜진 사건 중 현재 문턱~후보) Type A 1.7~7.0 %, Type B 2.4~7.7 %.
- 첫 단계 대비 : χ²/ndf 가 내려간 채널 18, 문턱 변화 −2.7~+36.2 (5 이내 24 채널; 10 넘는 것 PMT 9 +36 · PMT 3 +16 · PMT 12 +13 · PMT 33 +16), 1.41 % 지점 변화 −42~0.
- 독립 검산 `multifit/verify/verify_best.py` (Landau 함수만 ROOT 공유) : 30 채널 모두 χ² · ndf · 항별 몫 · MPV−2σ_L 이 표와 일치.

**제안 줄 (CID 순) — 제안만, 미적용.**
```
MPV − 2σ_L        THR 257 301 376 319 336 350 362 322 138 200 335 232 245 280 333 322 236 294 288 250 287 291 162 370 577 482 250 210 192 109
MAIN 1.41 % 지점  THR 191 233 244 279 273 260 303 260 113 175 274 155 178 191 247 245 206 269 278 232 281 288 162 369 577 470 250 210 191 109
(참고) 1부        THR 212 257 294 269 283 289 320 269 100 159 290 180 176 214 284 277 196 239 287 235 239 269 136 342 458 447 237 202 176 95
(참고) 효율 기준  THR 160 200 260 260 270 250 290 250 100 100 270 150 170 140 240 240 120 190 160 170 210 250 100 180 240 190 220 190 110 60
(참고) 첫 단계 MPV − 2σ_L  THR 258 296 340 319 335 347 364 320 138 201 331 216 232 264 329 322 237 294 288 242 287 291 164 370 577 482 250 210 192 109
```

**새 문턱을 기록된 사건에 걸어 보면** (`cmp/` README §4, 판 AND 표본).

| 세트 | PMT 효율 Type A % | Type B(상대) % | 판 효율 Type A % | 트리거율 Hz | 11-19 밤 PMT 18 · 33 % | Type A 판 효율 끝/가운데 % |
|---|---|---|---|---|---|---|
| 현재 | 99.26~99.99 | 100 | 97.92~99.96 | 459.3 | 97.7 · 99.3 | 99.2 / 99.7 |
| 1부 MPV−2σ | 97.75~99.27 | 95.73~99.32 | 95.31~98.21 | 431.0 | 93.1 · 93.4 | 95.3 / 98.6 |
| 2부 MPV−2σ_L | 93.18~97.89 | 94.79~99.11 | 89.17~94.98 | 418.5 | 87.9 · 85.9 | 87.3 / 95.5 |
| 2부 1.41 % 지점 | 97.48~99.60 | 94.79~99.11 | 94.28~98.56 | 429.0 | 91.3 · 95.4 | 96.3 / 98.9 |
| 효율 기준 권고 | 99.10~99.87 | 99.18~100 | 97.28~99.27 | 442.1 | 97.7 · 98.1 | 97.7 / 99.3 |

읽기 : 전 영역 적합은 σ_L 을 1부(112~175)의 절반 아래로 잡으므로 MPV − 2σ_L 이 봉우리 쪽으로 올라가고, 그 문턱은 PMT 하나에서 뮤온 2~7 %, 판(두 PMT)에서 5~11 % 를 놓친다. 놓치는 뮤온은 판의 양 끝(반대쪽 PMT 신호가 작은 곳)에 몰린다(판별 최저 79.8 %).

**위치 조각 분석 (백업 방법 ⑦).** 이웃 판 전하비로 뮤온이 지난 위치를 5 분위로 나눔(29,236,487 사건). 조각 봉우리의 최대/최소 비 Type A 1.77~2.65 (판 5 는 3.17·3.87), Type B 1.76~4.56. MAIN 의 MPV / 먼 쪽 조각 봉우리 = Type A 0.97~1.13 (중앙 1.01, 18 개 모두), Type B 1.02~1.29. Type B 둘째 Landau 의 k 는 10 채널 중 6 채널에서 조각 비와 0.35 안에서 일치(불일치 PMT 29·21·17·16). → PMT 하나의 분포는 위치마다 봉우리가 다른 분포들의 합이고, 2부의 MPV 는 '먼 쪽을 지난 뮤온의 봉우리' 에 해당한다(대응 관계는 실측, 원인이 빛 감쇠라는 것은 추정). 늦은 반사광은 별도 성분으로 보이지 않았다.

**읽을 때 주의 (분해가 하나로 정해지지 않는다).** Type A 에서 Landau2 를 채택한 9 개 가운데 8 개(PMT 15 30 4 5 1 3 12 33)는 FAR 가 새 하한인 봉우리 자리(x3 = peak)에서 켜지고, 자료 봉우리 자리의 MAIN 몫이 0.52~0.61 로 조건 (b)의 0.5 를 조금 넘는다(LOW 11~15 % · MAIN 31~37 % · HIGH 6~9 % · FAR 42~49 %). 같은 PMT 의 Gauss 판 최저 χ² 답(1.2~2.4)은 HIGH 가 봉우리 자리로 내려와 (c) 로 탈락했고 그 문턱은 15~28 낮다. 꼴·출발점에 따라 MPV 는 ~10 %, σ_L 은 ~40 % 달라지지만 MPV − 2σ_L 은 PMT 9 를 빼면 16 ADC 안에서 같다. PMT 9 는 Landau2 3.15 대 Gauss 3.37 로 문턱 376 대 336 (± 20), PMT 24 는 Gauss 3.32 대 Landau2 4.55 로 319 대 368 (± 25). PMT 23·20 은 Landau2 의 χ² 가 더 낮지만 조건 (b)(c) 로 Gauss.

**오케스트레이터가 분석자 결과에서 바꾼 것** (전부 `multifit/` 안, 원본은 `*.bak-agent-20261122` · `*.bak-box1` · `*.bak-box2`).
1. 독립 검산 `verify/verify_best.py`(Landau 함수만 ROOT 공유) : 첫 단계 13 채널, 최종 30 채널 모두 표와 일치.
2. **채택 조건 (b) 를 자료 봉우리 자리에서도 요구** — 분석자 판은 주 성분 최댓값 자리만 봤다. PMT 20(ch29)의 Landau2 판은 χ²/ndf 1.11 이지만 주 성분 몫이 자료 봉우리(170) 자리 0.46 이고 LOW 항이 몸통이 된다 → Gauss 판(2.73, 몫 0.71) 채택.
3. 문턱 불확도(덱의 ±, `deck/gen_part2.py` 의 `UNC`) : 통계 ⊕ 적합 범위 ⊕ 대안. 대안 = 대안 모형 행 + 같은 PMT 의 다른 후보(다른 꼴·다른 단계) 가운데 **조건 (a)(b)(c) 를 넘고 χ²/ndf 가 채택의 두 배 안**인 것. PMT 25(ch23)의 지수 꼴 대안(MPV 1,000)은 빠진다(±156 → ±1). 범위 변형 '상한 0.8 배' 는 7 개 PMT 에서 수렴하지 않아 뺐다. 표 파일의 `unc_*` 열은 분석자 정의 그대로다.
4. 그림 손질(수치 불변, `MfPlots.C`) : 모형 이름표·로그 격자 글자 겹침, 격자 잘림, 범례. 새 그림 `mf_48_box1_vs_box2.png`(`MfBoxPlot.C`), 38 번에 첫 단계의 답(네모).
5. Type A 의 Landau2 판을 같은 깊이로(`run_best.sh LAa/LAb`, 03:27) — ch0~4 · ch9~11 여덟 채널(χ²/ndf 4.96 · 10.48 · 40.52 · 29.63 · 55.60 · 1.54 · 20.81 · 2.12, 어느 것도 채택 안 됨)을 마치고 04:02 에 세움. x3 하한 문제를 찾아 box2 로 대체했다.
6. box2 · box3 : `MfCore.h` 의 하한 셋을 환경변수 기본값으로(`MF_X3LO` `MF_HILO` `MF_KMIN` `MF_KMAX`; box1 재현 = 2 · 1.2 · 1.3), `MfFinal.C` 에 `MF_ONLY_DONOR` `MF_SKIP_AB` `MF_NORANGE` `MF_DONOR="<file>:self|<ch>"`, `run_box2.sh`/`chain_box2.sh`/`rebuild_box2.sh`, `run_box3.sh`/`chain_box3.sh`/`rebuild_box3.sh`, `MfSelect.C`(여섯 후보), `merge_best.py`, `mf_box_compare.py`. ROOT 는 2 병렬 · nice 15.

**덱.** `https://claude.ai/artifact/2DgZJZxmQWKZmcKi68hdwU` (비공개, Slides, **버전 10, 90 장**) : 1부 26 장 + 2부 39 장(결론 · χ² 가 나빴던 이유 · 51 모형 비교 · 함수 · 채택 규칙 · 초기 모수 · 반복 · **한 번 더 반복: 모수의 하한을 풀자 덜 맞던 PMT가 맞았다** · **같은 분포를 여러 꼴이 비슷하게 맞춘다** · 격자 · 표 D(MPV)·E(문턱) · 30 값 두 줄 · 효율/트리거율 · 위치별 효율 · 안정성 · 조심해서 읽을 PMT 1/2·2/2 · 한계 · 권고) + 백업 25 장(방법 ①~⑦ · 방법 비교 · 권고 · 부록 표 F 초기 모수·G 최종 모수). 버전 7 = 첫 단계(87 장), 8 = box2, 9 = box3, 10 = ‘PMT 38의 모수 16 개’ 장의 최종값을 채택한 답으로 바로잡음(8·9 에는 첫 단계 값이 남아 있었다). 2부·백업 추가 장은 `deck/gen_part2.py` 가 표에서 숫자를 읽어 생성한다. 버전 8 의 백업 장 `bpos2` 에는 Type B 의 k 비교에 Type A 채널이 섞인 문장이 있었고(생성기가 목록을 자리로 잘랐다) 버전 9 에서 고쳤다.

**한계.** 분해가 하나로 정해지지 않는다(항의 이름은 함수 꼴일 뿐; 위 '읽을 때 주의'. PMT 2·18 은 LOW 가 넓은 혹, PMT 13 은 FAR 가 봉우리 아래 평평한 부분까지 맡음). 2부의 MPV 는 1부와 뜻이 다르다(먼 쪽 뮤온의 봉우리). MPV − 2σ_L 은 효율을 보장하지 않는다. 문턱 + 20 아래는 못 본다. 출발점을 더 늘리면 χ²/ndf 가 0.x 더 내려가는 답이 또 나올 수 있다(문턱 후보의 변화는 지금의 ± 안).

**교훈.** ① 적합이 나쁠 때는 함수 꼴보다 먼저 모수가 범위 끝에 붙어 있는지 본다(`at_limit`) — '여러 출발점이 같은 자리로 모였다' 는 한계에 함께 붙은 것일 수 있다. ② 두 꼴을 χ² 로 견줄 때는 양쪽이 같은 깊이로 수렴했는지 먼저 본다. 같은 Type 의 수렴한 이웃 답이 좋은 시작값이다. ③ 전 영역 적합은 χ² 만 보고 고르면 봉우리 항이 봉우리를 가리키지 않는 답이 나온다 — 식별 조건이 필요하다. ④ 적합이 좋아질수록 MPV − 2σ_L 은 봉우리로 올라가 효율이 떨어진다 — 문턱은 효율로 다시 확인한다. ⑤ 표에서 문장을 만드는 생성기는 채택이 바뀌면 조용히 틀릴 수 있다 — 게시 전에 장마다 문장을 표와 대조한다.

**남은 것 (사용자 결정 대기).** ① 문턱 줄을 무엇으로(MPV−2σ_L / 1.41 % 지점 / 효율 기준 권고) ② 11-19 밤 PMT 18·33 원인 확인 전에 올릴지 ③ Type B 절대 효율용 짧은 런(B 만 MTHRSM 4, 30 분~1 시간; 설정 변경). 메일은 보내지 않았다.

#### 11.238 ★★ VETO 30 채널 란다우 재적합 v2 (run 4454~4460) — THR = MPV − 2σ_L 표 + 보완점 실측, 11-19 밤 PMT 18·33 신호 감소 발견, 덱 26 장 (사용자 지시 11-21 저녁, 분석만 · 수집·하드웨어·설정 무접촉, 제안만 — 적용 안 함)

정본: `/Data_ssd/LOG/harness/20261121_monitor-analyst_veto-landau-v2.md` (분석자 보고 + 끝의 오케스트레이터 추가 점검) · 산출물 `/Data_ssd/LOG/veto-landau-20261121/` (README.md · mpv_table.tsv · thr_table.tsv · thr_line.txt · thr_unc.tsv · sys_range.tsv · model_cmp.tsv · run_stability.tsv · bias_cmp.tsv · loss_cdf.tsv · hour_44{57,58,59,60}.tsv · hour_dip.tsv · quant_4458.tsv · png/ 90 장 · deck/ = 덱 소스). 표 A(MPV)·표 B(THR) 30 행 전문과 수치는 거기서. 11-19 판은 §11.237.

사용자 지시 (원문) : "최근 데이터까지 포함해서 VETO 검출기 데이터에 대해 charge 분포를 각 PMT 별로 히스토그램으로 그려서 각각을 란다우 피팅을 통해 MPV 값을 정해서 테이블로 정리해줘, 그리고 각 pmt 채널의 thr 기준을 잡기위해 피팅한뒤 피팅 파라매터에서 시그마값을 불러들여서 MPV 지점으로 부터 2시그마 앞의 지점에대한 thr 값을 잡을수있도록 해당 값들을 테이블로 정리해줘. 이 모든것을 슬라이드로 작성해서 정리해주고 니가 스스로 보완할 점들을 분석해서 제시해줘"

**자료.** run 4454·4455 (30 ch THR 100 · MTHRSM 6) + 4457·4458·4459·4460 (같되 PMT 20 = ch29 만 THR 60), 서브런 6 개마다 1 개 = 1,193 파일, 사건 32,826,114. 4456 제외, 4460 은 서브런 0~204 (수집 중). 표본 = 판 AND, 전하 = PRD `S_ADC`, 20 ADC 빈. ch29 정본은 THR 60 자료(4457~4460)만 (하한 80).
**정의 변경.** 사용자 정의대로 **THR = MPV − 2σ_L** (ROOT landau 위치 모수 p1, 폭 모수 p2). ROOT 의 MPV 모수는 곡선 최댓값(peak)보다 0.2228σ 오른쪽이라 11-19 판(peak − 2σ)보다 정의만으로 10~39 높다(PMT 13 은 67). 순수 란다우에서 MPV − 2σ_L 아래 면적 1.41 % (peak − 2σ 는 0.65 %). 적합 범위 규칙은 11-19 와 같다(반복 대 국소 중 χ²/ndf 작은 쪽, 국소 22 · 반복 8).

**결과.** 30 채널 모두 MIP 봉우리 확인. MPV : Type A 330~617 · Type B 180~1,059. 후보 : Type A 159~320 (ch8 PMT 2 는 71 -> 하한 100) · Type B 95~458. 제안 줄 (CID 순, 하한 100 적용판, ch29 는 60 하한) — **제안만, 미적용** :
`THR 212 257 294 269 283 289 320 269 100 159 290 180 176 214 284 277 196 239 287 235 239 269 136 342 458 447 237 202 176 95`
제안대로 올릴 때 짝이 켜진 사건 중 새로 놓치는 몫(손실 %, 추정) : Type A 1.5~3.6 %, Type B 2.1~6.4 % (최대 ch25 PMT21 6.4 · ch18 PMT29 5.1 · ch24 PMT13 4.5).

**보완점 (실측, 보고서 §3).**
① **적합 창 계통** : 5 변형(반복·국소·좁게·넓게·하한+40)에서 후보가 13~129 변하고 ch24 는 565. 통계를 5 배로 늘려도 ch8·ch9·ch16 은 반복 대 국소 차 ~35 그대로(분포 모양 문제). 불안정 표시 채널 19 개(폭 > 40 또는 > 25 %).
② **모형** : Landau⊗Gauss 는 22 채널에서 순수 란다우와 같다(가우스 σ 가 하한 1 ADC 에 붙음). erf 문턱 모형은 모든 채널에서 χ² 악화(왼쪽이 란다우가 아님). 모형 계통 < 범위 계통.
③ **불확도는 통계(0.2~0.7 ADC)가 아니라 계통** : 총 ±11~66, ch24 ±283 -> 제안값은 대부분 ±20~30 ADC 를 안고 있다.
④ **런 간** : 24 채널 4 % 이내. ch20 PMT11 은 411 -> 484 로 단조 증가(최대 편차 15.5 %), 낮/밤 MPV 비 0.930. ch26 5.0 % · ch21 4.5 % · ch24 4.0 % 증가.
⑤ ★ **run 4458 의 11-19 22 시 ~ 11-20 10 시(약 12 시간)에 Type A 일부 PMT 의 신호가 감소** : PMT 18(판 5) MPV 413 -> 231 (−44 %, 07 시 최저, 전하 중앙값 0.66 배), PMT 33(판 7) 507 -> 365 (−28 %), PMT 10·24·15 약 −10 %, PMT 30 −7.9 %, Type B 무변화. 런 시작 pedestal 은 6 런 ±1~3 ADC 로 동일하고 신호 없는 사건 평균도 불변(14.8 -> 13.8) -> 기준선이 아니라 **신호 크기 감소, 원인 미확인**. 런 평균 MPV 로는 PMT 18 −8 % 로 가려진다. 제안 문턱이었다면 그 창에서 PMT 18 손실 1.9 -> 14.1 %, PMT 33 2.6 -> 11.5 %; 현재 THR 100 에서도 PMT 18 0.7 -> 5.6 %. 4457·4459 밤에는 PMT 18 −3~−4 % 정도.
⑥ **표본 편향** : 자기 판 무관 표본 대비 MPV 차 ±1 % 이내(ch28 PMT6 −5.2 %). 판을 지난 궤적 중 자기 S_ADC 가 현재 THR 아래인 몫 0.12~2.4 % (ch29 는 100 아래 2.95 %). 후보 아래 손실은 Type A 2.3~4.5 % · Type B 2.8~8.6 % 로 란다우 예상 1.4 % 보다 크다.
⑦ **둘째 성분** : 1000~1500 ADC 초과 ch19 23.5 % · ch18 13.6 % · ch23 13.4 % · ch27 10.4 % 등 여전. ch24 는 800/1300 이중 봉우리 -> 단일 란다우는 MPV 1059 (χ²/ndf 538), 첫 봉우리만 적합하면 MPV 876 -> THR 523.
한계 : 하드웨어 THR 100 (ch29 는 60) 아래를 못 본다, χ²/ndf 8~1444, σ_L 은 가우스 σ 가 아니다(FWHM ≈ 4.02 σ_L), 4460 은 3.5 시간 부분 자료.

**오케스트레이터 권고 (덱 마지막 장).** 제안 30 값을 그대로 적용하지 말고 11-19 밤 원인을 먼저 확인할 것. 올린다면 불확도가 작은 PMT 부터 후보 − 불확도 값으로. 분석자 개선 제안 : 효율(ubp 분포에서 손실 1~2 % 가 되는 S_ADC) 기준 병행, 적합 창 문서로 고정, ch24 단일 란다우 금지, 이득 감시, 전 채널 THR 50~60 시험 런으로 왼쪽 꼬리 확인.

**덱.** 26 장 (비공개) `https://claude.ai/artifact/2DgZJZxmQWKZmcKi68hdwU` (Slides 타입, Version 4). 분석자의 요약 그림(47~58)은 축 제목 잘림·범례 겹침을 오케스트레이터가 `Summary2.C` 여백만 고쳐 다시 그림(수치 불변, 원본 `.bak-orig`). 덱 미리보기는 이 PC 에 node/playwright 가 없어 `google-chrome --headless=new --dump-dom/--screenshot` 로 로컬 HTML 을 만들어 넘침을 쟀다(`deck/preview/build.py`); 표 열 너비는 마지막 열에도 명시해야 남는 폭이 숫자 열로 새지 않는다.

**남은 것.** 사용자 결정 : 정의 고정(MPV−2σ 대 peak−2σ) · 적용 범위·시점 · 란다우가 안 맞는 PMT(13·2·20 등) 처리. **11-19 밤 PMT 18·33 신호 감소 원인 확인**(HV 전류 기록 · 그날 밤 기온/습도 · PMT 고정 상태 · 다른 날 밤 재현 여부). 메일은 보내지 않았다(분석 결과, 책임자가 세션에 있음).

#### 11.237 ★★ VETO 30 채널 전하분포 란다우 적합 -> peak − 2σ_L 문턱 후보 표 + 발표 덱 16 장 (사용자 지시 11-19 낮, 분석만 · 수집·하드웨어·설정 무접촉, 제안만 — 적용 안 함)

정본: `/Data_ssd/LOG/harness/20261119_monitor-analyst_veto-landau.md` · 산출물 `/Data_ssd/LOG/veto-landau-20261119/` (README.md · thr_landau.tsv · thr_line.txt · table.md · fit_m6.tsv · fit_m2e.tsv · fit_m2and.tsv · loss_m6.tsv · 스크립트 FillAdc.C FitLandau.C make_table.py loss.C SummaryPlot.C · png/ 79 장). 수치는 거기서. (번호 메모 : 오케스트레이터가 §11.236 으로 지시했으나 그 번호는 run 4457 PMT 20 THR 60 절이 이미 써서 §11.237 로 적는다.)

사용자 지시 (원문) : "현재까지 받은 데이터를 기준으로 각 검출기패널의 전하분포를 각각 그리고 란다우 피팅을 통해서 피크값과 피팅한 결과의 시그마값을 불러서 2시그마에 해당하는 지점을 thr. 값으로 설정할수있도록 구해서 테이블로 만들어줘. 모든 과정을 정리해서 발표할수있도록 슬라이드로 만들어줘"

**자료.** run 4454 + 4455 (THR 100 · MTHRSM 6, 11-16 21:53 ~ 11-18 17:37) 서브런 239 개(12 · 10 개마다 1 개), 656 만 사건. 대조 run 4452 (MTHRSM 2) 60 서브런 -- 판 AND 표본은 문턱 근처 사건이 44~56 % 라 MIP 가 묻혀 '켜진 비트 >= 6' 으로 MTHRSM 6 을 흉내. run 4456 · 4457 (PMT 20 THR 60) 은 쓰지 않았다.
**방법.** 전하 = PRD `S_ADC` (pedestal 뺀 값). 적합 표본 = 판 AND (그 채널 비트 ON + 짝 PMT 비트 ON), 채널당 82만 ~ 331만 사건. ROOT landau, 20 ADC 빈, 하한 >= 130, 반복([MPV−1.5σ, MPV+5σ] 수렴) · 국소([0.6 pk0, 1.6 pk0]) 중 χ²/ndf 가 작은 쪽 (국소 23 · 반복 7). peak = 함수 최댓값 위치 (ROOT MPV 모수보다 0.22σ 왼쪽), σ_L = 란다우 폭 모수 (FWHM ≈ 4.02 σ_L, 가우스 σ 아님). **THR 후보 = peak − 2σ_L, 100 미만이면 하한 100.** 손실 % = 짝 PMT 가 켜진 사건 중 100 <= S_ADC < 후보.

**결과 (보고서).** 30 채널 전부 MIP 봉우리가 보인다. peak : Type A 300~582 · B1 258~570 · B2 162~849. 후보 : Type A 130~286 (ch8 은 39 -> 하한 100) · B 77~472 (ch29 는 77 -> 하한 100). run 4452 대 4454+4455 peak 차는 27 채널이 ±1 % 안 (최대 ch20 −4.1 %). 손실 0~5.8 % (Type A 대개 1~2.6 %, 최대 ch25 5.8 · ch24 4.8). 판 7 PMT12 · PMT33 peak 419 · 489 (차광 뒤 정상 범위). χ²/ndf 4.5~160.
**제안 THR 줄 (CID 순, `thr_line.txt`) :**
`180 228 258 241 252 257 286 236 100 130 234 156 149 205 256 253 158 197 267 214 205 129 123 318 472 414 213 180 164 100`
**주의 채널.** 적합 범위에 따라 후보가 크게 바뀌는 8 채널 (반복/국소) : ch8 −5/39 · ch9 95/130 · ch16 124/158 · ch21 129/245 · ch22 102/123 · ch23 18/318 · ch24 306/472 · ch28 1/164 -- 이 채널의 후보는 믿기 어렵다. Type B 의 1,000~1,500 둘째 성분 (ch18·19·26 등) 원인 미상 (추정). PMT20 (CID 30) 은 이 자료에서 THR 100 에 잘려 peak 162 = 문턱 바로 위라 후보 77 -> 하한 100 으로 읽혔다 -- **THR 60 자료(run 4457 이후)로 다시 적합할 것.**
**한계.** THR 100 잘림 (ch8 · 22 · 28 · 29 는 적합 하한 130 에 붙음) · 시간 변화를 보지 않음 · pedestal 은 DAQ 값 · MTHRSM 6 표본 편향 (판 AND 로 선택).

**덱.** 16 장 (비공개) `https://claude.ai/artifact/LsSd5WPzzPtr61RALwpSCC` (Slides 타입, Version 8). 오케스트레이터가 그림 12 장 (격자 46 · 요약 47 · 48 · 채널 01 · 09 · 30 · 판 31 · 37 · 40 · 43 · 45) 을 그대로 올렸다.
**남은 것.** **제안 30 값을 적용할지는 사용자 결정 (설정 변경 없음, run 4457 수집 중 그대로).** 적용하면 새 설정 파일 + `veto-threshold-change` 절차, 적용 뒤 재적합 · PMT20 THR 60 자료 재적합 · 주의 8 채널은 더 긴 자료나 다른 적합으로 재확인. 메일은 보내지 않았고 기록 페이지도 갱신하지 않았다.

#### 11.236 ★★ run 4457 : 11-18 17:43 부터 m6 설정에서 Type B2 PMT 20 (CID 30 · ch29, 실제 판 15) 의 SADC 문턱만 100 -> 60 (사용자 지시 11-19, 이미 적용돼 있어 검증만 — 재시작 안 함, 경희대 백업은 계속 꺼짐)

정본: `/Data_ssd/LOG/harness/20261119_threshold-change-operator_pmt20thr60.md` (+ `/Data_ssd/LOG/harness/20261119_pmt20thr60/`). 수치는 거기서.

사용자 지시 (원문) : "현재 세팅에서 type-B의 PMT #20번 (channel이 아님)만 threshold 60으로 변해서 새로운 런 시작해줄 수 있을까?"

**경과.** 작업자가 11-19 에 착수했을 때 이 변경은 **이미 11-18 17:43 에 적용돼 run 4457 이 돌고 있었다.** 누가 적용했는지는 하네스 기록이 없어 미확인 (사용자가 직접 했거나 끊긴 세션 -- 추정). 같은 설정으로 런을 하나 더 끊을 이유가 없어 **재시작·새 파일·hold·usbreset·메일은 하지 않고 검증만** 했다 (전부 합격). 설정 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m6_pmt20thr60.config` (mtime 11-18 17:36) 는 `_all30_thr100_m6` 대비 비주석 diff 가 SADCT THR 30 번째 값 100 -> 60 한 줄뿐. PMT 번호 -> CID 는 PID 줄에서 센다 : PID 20 = 30 번째 = CID 30 = ch29 (판 15, 짝 PID 6 = ch28). 옛 `_m6` 파일은 무수정.

| 시각 (11-18) | 사건 |
|---|---|
| 17:37:26~27 | 감시자 stop requested -> run 4455 exit 0 (11-17 21:53:18 ~ 17:37:27, onlbit 1, 32,641,296 / 71,047.7 s = 459.4 Hz, `_m6`) |
| 17:42:49~57 | run 4456 (8 s, 3,744 사건, onlbit 1, pmt20thr60) -> stop requested |
| 17:43:08 | 감시자 기동 (평소 명령, 24 h) -> **run 4457** |
| 17:48:08 | `[SUP] DRAM check run=4457 : is aligned 8 / 8, Fail to align 0` |
| 17:50:02 | chainwatch `resumed` (4456 이 사이에 있어 간격 600 s 초과로 판정) -> 전문가 목록 + 책임자 메일 rc 0 |

**run 4457 검증 (TCB_004457.log · heartbeat 11-19 12:2x).**

| 항목 | 결과 (보고서) |
|---|---|
| SADC THR (config · registered) | 100 x29 + 60 (30 번째) |
| `PID : 20` 블록 | `PID : 13 21 17 16 6 20` / `THR : 100 100 100 100 100 60` |
| TCB | MTHRF 4 · MTHRSM 6 · TSWF/TSWSM 0 1 0 0 (config · register) |
| FADC THR · 링크 · DRAM | 100 x4 · FADCT mid 3 @3 · SADCT mid 65 @4 · is aligned 8 / Fail 0 (감시자 DRAM check 8/8) |
| USB (기동~11-19 12:23, 18.7 h) | LIBUSB·TIMEOUT·OVERFLOW TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| `/Data_ssd/CONFIG/004457.config` · DB config | 새 파일과 cmp 동일 · `...pmt20thr60.config` |
| 계수율 (12:24, daqtime 67,256 s) | FADC sr 478 / ar 459.1 Hz · SADC ar 459.1 Hz (4455 459.4 · 4454 456.0 Hz) |
| 감시자 · 후처리 | health OK 10 분마다, restart 0 · FADC 1122 = SADC 1122, Merged = PRD 1119 (lag 3 정상) |

**채널별 비교 (첫 20 서브런 = 1200 s, 4455 대 4457, 읽기 전용, `chanrate.sh --subruns 20` + `NDist.C`).** 4455 는 11-17 21:53 (밤), 4457 은 11-18 17:43 (저녁) 시작이라 **시각대가 다르다.**

| | 4455 (THR 100) | 4457 (ch29 THR 60) |
|---|---|---|
| 사건 / 율 | 551,170 / 459.35 Hz | 554,760 / 462.32 Hz |
| ch29 (PMT20) 비트 | 60.59 Hz | **63.80 Hz (x1.053)** |
| ch29 비트 켜짐 중 S_ADC<100 | 11 건 (0.009 Hz) | **2,922 건 (2.44 Hz)**, 그중 짝 ch28 동시 2,549 (87 %) |
| ch28 (PMT6) 비트 | 62.80 Hz | 64.69 Hz (x1.03) |
| 나머지 B2 (ch24~27) · Type A · B1 | | x1.02 · x1.00~1.01 |
| 빈 트리거 n=0 | 1,229 (0.22 %) | 0 |
| n 분포 | n6 35.9 % · n8 14.7 % · n10 10.6 % · n18 12.7 % | 36.0 / 14.8 / 10.5 / 12.7 % (같음) |

읽기 : 문턱이 ch29 에서 S_ADC 60 으로 날카롭게 내려왔다 (60 아래 비트 0). 60~99 구간에 새로 들어온 2.4 Hz 의 87 % 가 짝 PMT6 동시라 MIP 꼬리로 보인다 (추정). 그 밖 채널·n 분포·총율 변화(+0.6 %)는 시각대 차이 범위로 본다 (추정). 4455 의 빈 트리거 0.22 % 는 런 시작 무렵 몫으로 보이나 확인 안 함.

**11-16 21:52 이후 런.**

| run | 시각 | 설정 | 사건 / 율 | 후처리 |
|---|---|---|---|---|
| 4454 | 11-16 21:53:04 ~ 11-17 21:52:52 | `_m6` | 39,389,216 / 86,387.7 s = 456.0 Hz | 1440 완결, badrun 0 |
| 4455 | 11-17 21:53:18 ~ 11-18 17:37:27 | `_m6` | 32,641,296 / 71,047.7 s = 459.4 Hz | 1185 완결, badrun 0 |
| 4456 | 11-18 17:42:49 ~ 17:42:57 (8 s) | pmt20thr60 | 3,744 / 8.05 s | 1 완결 |
| 4457 | 11-18 17:43:08 ~ 수집 중 (다음 교체 11-19 17:43 경) | pmt20thr60 | 11-19 12:24 30.9 M, ar 459 Hz | PRD 1119/1122 |

restart · rate_high · standby · FATAL 없음. 메일은 rotate 만 (책임자만) + 11-18 17:50 resumed.

**한 것 (11-19).** `config/rcterm.params.bak-20261119a` (= 현재 pmt20thr60 판 사본; 11-18 당시 백업은 없다) · `/Data_ssd/LOG/veto-check-4457.sh` (pid 1959928, 비교 4455 · 4454, 결과 `/Data_ssd/LOG/veto-check-4457.log`) · `/Data_ssd/LOG/threshold-changes.log` 사후 1 행 (저장소 사본 `docs/threshold-changes.log` 동기화). `docs/THRESHOLD-HISTORY.md` 재생 : `tools/psd/thr-history.sh` 를 임시 경로로 돌려(11 분, 로컬 런 1153 개) 004347~004457 의 27 행을 옛 표 뒤에 이어 붙였다 -- 처음 두 줄은 옛 런 일부(002461~002940)가 /scratch 밖이라 통째 재생하면 빠져서 앞쪽은 09-14 판 그대로 둠. daqerr-watch 는 걸지 않음. 메일은 보내지 않음 (11-18 에 자동 resumed 가 나갔다).

**되돌리기.** `touch /Data_ssd/LOG/chainwatch.hold` -> `config/rcterm.params` 의 config= 를 `VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m6.config` 로 -> 감시자 TERM -> 마감 확인 뒤 pane %2 에서 평소 명령 -> hold 삭제.

**남은 것.** 사용자 결정 : run 4456 (8 s, onlbit 1) 을 시트에서 뺄지 (그대로 두면 11-19 16:07 경 회차에 등재) · daqerr-watch 를 걸지 · 누가 11-18 에 적용했는지 확인 · 지금 필요한 것이 새 런 번호인지(설정 변경 없이 끊을지). 다음 로테이션 11-19 17:43 경. GitHub push 는 자격증명 만료 시 사용자 몫.

#### 11.235 ★★ run 4453 마감 -> run 4454 : 30 채널 THR 100 그대로, MTHRSM 2 -> 6 (전 PMT HV ON), 판 7 차광 뒤 오전 폭주 재현 없음(예비) (사용자 지시 11-16 21:4x, 경희대 백업은 계속 꺼짐)

정본: `/Data_ssd/LOG/harness/20261116_threshold-change-operator_all30_thr100_m6.md`. 수치는 거기서.

사용자 지시 (원문) : "이번 run 종료하고 세팅 변경하려고 해. multiplicity 2에서 6으로. thr는 그대로. 30개의 PMT 모두 켜진 상태로."

**설정 대조.** `_all30_thr100_m2.config` 대 `_all30_thr100_m6.config` 비주석 diff 는 `MTHRSM 2 -> 6` 한 줄뿐. 새 파일 없이 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m6.config` 재사용 (11-01 run 4416 · 4417 과 같은 파일). `config/rcterm.params` 백업 `.bak-20261116a` (= `_thr100_m2`). notify.params 무변경 (하한 100).

```
21:48:52  touch chainwatch.hold, 감시자 pid 3382816 TERM -> 21:48:55 run 4453 exit 0 (cycle 2 finished)
          마감 읽기 FADCDAQ LIBUSB_ERROR_TIMEOUT 1 건 (21:48:53) -> usbreset 필요
21:49:12  usbreset 1 회 (rc 0) -> 확인 런 --no-db --run 999999 (m6, 3 분) : 합격 -> /Data_ssd/RAW/999999 삭제
21:52:52  pane %2 에서 감시자 재기동 (pid 3904503) -> run 4454, 21:53:19 hold 삭제
21:57:52  감시자 DRAM check run=4454 : is aligned 8 / 8, Fail to align 0
22:00:02  chainwatch rotate 4453 -> 4454 (간격 251 초) -> 책임자만 메일 rc 0
```

| 항목 | 실측 (보고서) |
|---|---|
| run 4452 (참고) | 11-15 15:57:35 ~ 11-16 15:57:23, nfadc 604,374,284 / 86,387.6 s = 6,996 Hz, 24 h 완주 |
| run 4453 마감 | 11-16 15:57:49 ~ 21:48:52 (5 h 51 m), onlbit 1, nfadc 145,514,292 / 21,063.1 s = 6,908.6 Hz, FADC = SADC = Merged = PRD 352 완결, badrun 없음 |
| 확인 런 | exit 0 · aligned 8 / Fail 0 · LIBUSB·TIMEOUT·OVERFLOW 0 · FADC ar 457.4 Hz · SADC ar 457.3 Hz |
| run 4454 설정 | THR 100x30 (config·register) · TCB MTHRF 4 · MTHRSM 6/6 · TSWF/TSWSM 0 1 0 0 · FADC THR 100x4 · FADCT mid 3 @3 · SADCT mid 65 @4 · CONFIG/004454.config 와 diff 없음 · DB config `...all30_thr100_m6.config` |
| USB (daqtime 292 s) | TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| 계수율 | heartbeat ar 452.7~456.6 Hz (292 s 에 FADC 453.9 · SADC 454.0). 4417 (같은 파일) DB 453.4 Hz |
| PRD 서브런 0 | 사건 27,381 (4417 sub 0 은 27,388), 빈 트리거 0, 판 7(ch12 또는 ch13) 비트 49.3 %, 30 채널 전부 비트율 0 아님 (최소 ch20 3,523 / 60 s), 4417 과 채널별 ±5 % 안 |

**차광 효과 (예비, 작업자 추정, 채널별 판정 전).** 판 7 HV ON · THR 100 · MTHRSM 2 로 11-16 일출 뒤 07~10 시 FADC sr 10 분 평균 6,941~7,134 Hz (10:00 최고). 밤 최저 6,766 Hz (11-15 23:30) 대비 낮 최고 7,795 Hz (15:30) = 1.15 배. 차광 전 run 4423 은 11-03 09:24 에 41.7 kHz 포화 (밤 대비 7.0 배) 였으므로 **오전 폭주는 재현되지 않았다.** 다만 13:50~15:40 의 +10~15 % 들쭉날쭉한 상승 (1 분 표본 최고 8,042 Hz, 15:36) 은 원인 미확인이고, 한낮 12 시 저하 (6,458 Hz) 는 Type B 한낮 저하와 같은 모양일 수 있다 (추정). **채널별 판정 (비트 꺼짐 S_ADC>50 밤/낮 비) 은 분석자가 4452 · 4453 으로 진행 중이며, 결과는 오케스트레이터가 이 절에 '이어서' 로 덧붙인다.** 판정 전이므로 §10 의 MTHRSM 2 금지 줄은 그대로 둔다.

**경희대 백업은 꺼진 채** (`backup_enable = 0`, 사용자 11-15 재확인). 4452 · 4453 도 경희대 사본 없이 `/scratch` 가 유일본.

**감시.** `/Data_ssd/LOG/veto-check-4454.sh` (pid 3906648, PRD 12 개 뒤 veto-history, 비교 4417 · 4453). 분 단위 기록기 `ratelog-4452.sh` (pid 3401500) 는 11-17 18:00 까지 그대로. daqerr-watch 는 걸지 않음. `threshold-changes.log` 21:52 행 추가 (저장소 사본도 맞춤).

**되돌리기.** `touch /Data_ssd/LOG/chainwatch.hold` -> `cp -p config/rcterm.params.bak-20261116a config/rcterm.params` (= `_thr100_m2`) -> 감시자 TERM -> 마감 확인 뒤 pane %2 에서 같은 명령 -> hold 삭제. 낮 MTHRSM 2 로 되돌릴 때는 §10 의 빛샘 주의 확인.

**남은 것.** 차광 채널별 판정 결과 반영 (오케스트레이터) · 다음 로테이션 11-17 21:52 경 · `THRESHOLD-HISTORY.md` 는 THR 불변이라 구간 변화 없음 예상 · GitHub push 는 자격증명이 없어 사용자 몫 (11-15 부터 누적). 기록 페이지(아티팩트) 갱신은 판정 뒤 오케스트레이터가.

**이어서 (11-16 밤) — 판 7 차광 효과 판정 : 차광 유효, 남은 후보는 판 5 PMT18 쪽 끝과 판 14 PMT16 버스트 (monitor-analyst, 분석만 · 수집 무접촉).** 정본 `/Data_ssd/LOG/harness/20261116_monitor-analyst_shield-4452.md` (분석자 handback 전문, 정본 표와 대조해 저장) · 표 `/Data_ssd/LOG/lightleak-20261031/shield_4452/` (`summary.txt` · `panel7_rep.tsv` · `rate_10min.tsv` · `chan_4452_day_vs_night.tsv` · `rise_decomp.tsv` · `r4452/chanmin_long.tsv` 등 10 개, png 22 장). 수치는 거기서.

런 : 4452 (11-15 15:57~11-16 15:57, 1440 서브런) · 4453 (15:57~21:48, 352) = 차광 뒤, 4423 (1084 서브런) = 차광 전. 셋 다 `_all30_thr100_m2` (30 ch THR 100 · MTHRSM 2 · 전 HV ON). 방법은 §11.226 · §11.227 · §11.232 와 같다 (비트 꺼짐 S_ADC>50/75/100, 같은 런 밤 02~05 시 기준, PRD live 10 분 빈).

| 시각 | 4423 (차광 전) 총 Hz | 판 7 짝 Hz (몫) | 4452 (차광 뒤) 총 Hz | 판 7 짝 Hz (몫) |
|---|---|---|---|---|
| 03:00 | 6,982 | 167.6 (2.40 %) | 7,184 | 159.4 (2.22 %) |
| 07:30 | 7,055 | 213.0 (3.02 %) | 7,068 | 169.8 (2.40 %) |
| 08:30 | 8,716 | 810.6 (9.30 %) | 6,969 | 172.4 (2.47 %) |
| 09:18 | 27,538 | 15,939 (57.9 %) | 6,973 | 173.7 (2.49 %) |
| 10:16 | 26,337 | 14,937 (56.7 %) | 7,005 | 161.8 (2.31 %) |
| 12:00 | - | - | 6,467 | 152.4 (2.36 %) |
| 15:30 | - | - | 7,750 | 133.6 (1.72 %) |

- 낮 최고 ÷ 밤 최저 (10 분 빈) : 4423 **5.157** (11-03 09:20 35,791 Hz), 4452 **1.104** (최고 7,787 Hz 15:30 -- 판 7 이 아니라 ch27 버스트, 아래). 4453 (16:00~21:48) 은 6,778~7,034 Hz.
- 4452 비트 꺼짐 낮 11~14 ÷ 밤 (각 180 서브런) : ch12 PMT12 >50 21.26 -> 21.26 Hz (1.00), >100 0.98 · ch13 PMT33 >50 29.75 -> 27.59 (0.93). 4423 아침/밤은 ch12 >75 x55, ch13 >75 x68. 밤 수준은 차광 전후 같다 (4423 23.8 / 31.8 Hz, 4452 21.3 / 29.8 Hz).
- 빛 모양 플래그 : 4423 아침은 30 채널 전부 (판 7 외 28 채널의 x1.7~2.9 는 총 트리거 5 배 탓), 4452 낮은 ch9 PMT18 하나.
- **ch9 PMT18 (실제 판 5) 미해결 그대로** : >50 63.5 -> 230.8 Hz (x3.64, z 37), >75 x1.56, >100 x1.32 (z 1), 평균 ADC 11.3 -> 21.3 (언덕 확장형, §11.232 ③ 과 같은 모양), 짝 ch8 x1.08.
- **새 항목 ch27 PMT16 (실제 판 14) 오후 버스트** : 11-16 13:50~15:45 에 단독으로 비트율 557~691 -> 2,000~2,500 Hz, 몇 분 단위로 켜졌다 꺼짐 (분 표본 14:47 836, 15:37 2,508 -- chanmin_long). 짝 ch26 불변, 같은 판 짝 증가 없음, 늘어난 것은 ch27 과 다른 채널의 우발 동시 (예 23+27 8.8 -> 83.8 Hz, 분석자 수치). n=3 288 -> 784 Hz, 총율 +844 Hz (상승 창 ÷ 11:00~13:30 = 1.128). 11-03~11-11 오후에는 650 Hz 를 넘은 적이 없다 (처음). 4453 은 590~683 Hz 로 안정. 원인은 이 자료로 못 가른다 (오후 빛 또는 PMT/HV 잡음, 하루 자료). ch27 밤 비트 꺼짐 >75 는 34.6 Hz (4423) -> 1,391 Hz (4452) = 언덕 이동 (기준선형, 빛 아님).
- Type B 한낮 저하 지속 : 판 11 밤 159 -> 11:00~13:30 46 Hz (두 PMT 같이).

**판정 : 판 7 차광 유효** -- 11-03 에 41.7 kHz 로 포화하던 같은 설정이 11-16 종일 6.5~7.8 kHz. **한계** : 차광 뒤 하루 (11-16) 뿐 · 4423 비교는 오전 (08~10 시) 만 · THR 100 아래 약한 빛은 언덕 이동과 구별 불가. 위 '차광 효과 (예비)' 단락의 '낮 최고 7,795 Hz (15:30), 1.15 배' 는 1 분 표본 기준이고, 이 표 (PRD 10 분 빈) 는 7,787 Hz · 1.104 이다 (어긋남이 아니라 집계 단위 차이).

**남은 것.** ① 4454/4455 (MTHRSM 6) 로 ch27 버스트가 다음 오후에 재현되는지 ② 현장에서 판 14 PMT16 쪽 끝 · 판 5 PMT18 쪽 끝 차광 확인 ③ 11-16 13:50 무렵 HV · 작업 기록 대조 (사용자) ④ §10 MTHRSM 2 줄은 '차광 뒤 하루 안정' 으로 갱신했다 (차광이 풀리거나 다른 판 빛샘이 의심되면 다시 금지). 메일은 보내지 않았다 (분석 결과, 책임자가 세션에 있음).

#### 11.234 ★★ run 4452 : A+B1+B2 30 채널 THR 100 · MTHRSM 2 (run 4423 과 동일 설정) 로 전환, 판 7 HV ON — 사용자 차광 작업의 효과 확인 시작 (사용자 지시 11-15 15:5x, 경희대 백업은 계속 안 함)

정본: `/Data_ssd/LOG/harness/20261115_threshold-change-operator_all30_thr100_m2.md`. 수치는 거기서.

사용자 지시 (원문 요지) : ① "예전처럼 A+B1+B2 세팅으로 갈 생각이고 모든 veto 의 HV 를 올린 상태. thr 는 모두 100, multiplicity 는 2. run #4423 와 동일 세팅이면 이 세팅으로 시작" ② 판 7 차광 여부를 묻자 "차광을 진행했고 그 작업의 영향에 대해 살펴보려고 해" (어느 판을 차광했는지는 특정하지 않았다) ③ "이번 런도 경희대로 백업은 하지 말아줘".

**설정 대조.** 4423 과 같은 설정이 맞다. 새 파일 없이 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m2.config` 를 재사용했고 `/scratch/CONFIG/004423.config` 와 cmp 바이트 동일. SADCT THR 30 값 전부 100 (판 7 CID 13·14 포함 = `_p7off` 아님) · MTHRF 4 · MTHRSM 2 · SWF/SWSM 0 1 0 0 · FADCT 3 · FADC THR 100x4.

```
15:56:52  touch chainwatch.hold, 감시자 pid 652003 TERM -> 15:57:07 run 4451 exit 0 (rcsupervisor stop)
15:57:23  pane %2 에서 감시자 재기동 (pid 3382816, 평소 명령) -> run 4452
16:00:09  chainwatch.hold 삭제 (계수율 안정 확인 뒤)
```

| 항목 | 실측 (보고서) |
|---|---|
| run 4451 마감 | 11-14 21:08:33 ~ 11-15 15:56:52 (18 h 48 m), onlbit 1, nfadc 4,033,720 / 67,697.5 s = 59.58 Hz, FADC = SADC = Merged = PRD 1129 완결, badrun 없음. 마감 USB 오류 0 -> usbreset 불필요 |
| run 4452 설정 | THR 100x30 (config·register) · MTHRSM 2/2 · TSWF/TSWSM 0 1 0 0 · FADC THR 100x4 · aligned 8 / Fail 0 · CONFIG/004452.config 바이트 동일 · 4423 TCB 로그와 PID/THR/MTHR/TSW 줄 diff 없음 |
| USB (daqtime 305 s) | TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| 계수율 | 10 s 표본 sr 7,019~7,470 Hz, daqtime 305 s FADC ar 7,229 · SADC ar 7,228 Hz. 20 kHz · 30 kHz 선과 멀다 |
| PRD 서브런 0 (일몰 전) | 431,860 사건, 빈 트리거 0, n=2 83.6 %, 판 7 짝 ch12+ch13 10,432 = **2.4 %** (4423 16:25 서브런 0 은 3.8 %, 4423 일몰 뒤 바닥 2.4~2.5 %). 30 채널 전부 반응 |

**해석 (작업자 추정, 미확정).** 판 7 몫 2.4 % 가 4423 의 일몰 뒤 바닥과 같은 크기이나, 해가 낮아서인지 차광이 나아져서인지는 지금 자료로 못 가른다.

**설정 바꿈 부수.** `config/rcterm.params` 백업 `.bak-20261115a` (= `_pidfix_all100`) · `config/notify.params` `chain_min_rate` · `recover_min_rate` 20 -> 100 (백업 `.bak-20261115-minrate20`) — §11.233 이 남긴 "설정을 다시 바꿀 때 100 으로 되돌릴 것" 은 이행됐다. `/Data_ssd/LOG/threshold-changes.log` 15:57 행 추가 (저장소 사본도 맞춤).

**경희대 백업은 꺼진 채.** `config/dataflow.params` `backup_enable = 0` (11-14), dataflow pid 665772 그대로 (16:02 확인). run 4452 도 경희대 사본 없이 `/scratch` 가 유일본 (4450 · 4451 도 같다).

**감시.** `/Data_ssd/LOG/veto-check-4452.sh` (pid 3393608, PRD 12 개 뒤 veto-history, 비교 4423 · 4450). 오케스트레이터가 분 단위 계수율 기록기 `/Data_ssd/LOG/ratelog-4452.sh` (출력 `/Data_ssd/LOG/lightleak-20261031/ratelog_4452.tsv`, 11-17 18:00 종료). daqerr-watch 는 지시대로 안 걸었다. 되돌리기는 정본의 명령 (rcterm.params · notify.params 백업 복원 -> hold -> 감시자 TERM -> 재기동 -> hold 삭제).

**★ 남은 위험.** 판 7 HV ON + THR 100 + MTHRSM 2 는 낮 빛샘 폭주 이력 (11-02 run 4419 109 kHz, 11-03 run 4423 09:24 41.7 kHz 포화 -> 10:29 FADC USB 이탈, §11.227). 위험 창은 내일(11-16) 일출(~06:5x) 뒤 07~10 시. 지금은 감시자 `max-rate 30000 Hz x3` 마감과 chainwatch sr 기준 `rate_high` (알람 + 책임자 메일, 감시자 SIGUSR1) 가 있다 (§11.228, 11-03 때는 없었다).

**남은 것.** 차광 효과 판정 — 오늘 일몰(17:3x) 전후 단차, 11-16 07~11 시 재상승 여부 (4423 은 09:24 41.7 kHz), 밤 02~05 / 낮 11~14 시 비트 꺼짐 S_ADC>50 비 (판 7 · 판 5 PMT18). 다음 로테이션 11-16 15:57 경. **기록 페이지(아티팩트) 갱신은 판정이 나온 뒤 오케스트레이터가 한 번에 한다.** 작업자가 `pgrep -fa` 를 읽기 전용으로 1 회 썼다고 자진 보고 (무해). GitHub push 는 자격증명 만료 시 사용자 몫.

#### 11.233 ★★ run 4451 : Type A 9 판(veto #1~9)만 MTHRSM 18 · THR 100 으로 수집 재개, 경희대 백업 중단 (dataflow backup_enable 0) (사용자 지시 11-14 저녁 "type-A veto (veto #1~9)만을 사용해서 multiplicity 18로, thr 은 전체 100, 용량 문제가 있으니 경희대 백업은 하지 말고 보관만")

정본: `/Data_ssd/LOG/harness/20261114_threshold-change-operator_all100.md`. 수치는 거기서.

**① 수집 재개 (11-12 16:24 부터의 대기 끝).** 11-14 21:08:22 감시자 기동(tmux %2) -> **run 4451**, 21:09:11 `chainwatch.hold` 제거.
설정은 새 파일 없이 기존 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all100.config` 재사용 (10-18 run 4394~4396 과 같은 파일): SADC THR 100x18 (CID 1~18 = ch0~17 = 판 1~9) + 500000x12 (Type B 제외), MTHRSM 18, MTHRF 4, SWF/SWSM 0 1 0 0, FADCT 3 THR 100x4, PID pidfix. "thr 전체 100" 은 Type A 18 채널 전부 100 으로 해석했고 Type B 는 트리거에서 빼므로 500000 (해석이므로 사용자 확인 대상). 직전 `_all30_thr100_m2_p7off` 대비 비주석 차이는 MTHRSM 2 -> 18, THR CID 13·14 500000 -> 100, CID 19~30 100 -> 500000.
`config/rcterm.params` 백업 `.bak-20261114a` (= p7off). `config/notify.params` 백업 `.bak-20261114-minrate` : `chain_min_rate` · `recover_min_rate` 100 -> 20 (기대 ~57 Hz 가 100 하한 아래라 rate_low 전문가 메일·usb-recover 확인 런 불합격을 막으려는 것). 작업자가 sed 치환이 공백 차이로 안 먹은 것을 python 으로 고치고 되읽어 확인했다.

| 항목 | 실측 (보고서) |
|---|---|
| 기동 전 | 고아 0 · 포트 7809/7814/7815 비어 있음 · lsusb 3 종 · 4450 마감 로그 USB 오류 0 -> usbreset 불필요 |
| SADC THR · PID | 100x18 + 500000x12 · pidfix 순서 -- 설정 파일과 글자 단위 일치 |
| TCB | MTHRF 4 · MTHRSM 18 (config·register) · TSWF/TSWSM 0 1 0 0 |
| FADC · SADC 링크 | FADCT[mid=3] @ 3, THR 100x4 · SADCT[mid=65] @ 4 |
| DRAM | 21:13:22 `[SUP] DRAM check run=4451 : is aligned 8 / 8, Fail to align 0` |
| USB (daqtime 288 s) | LIBUSB · TIMEOUT · OVERFLOW TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| CONFIG/004451.config | 설정 파일과 비주석 diff 없음, DB config = all100 |
| 계수율 (daqtime 288 s) | FADC ar 59.4 Hz (sr 65.2) · SADC ar 59.4 Hz (4394 는 56.9 Hz) |
| 자동 메일 | 21:15:02 chainwatch `resumed` run 4451 (이전 4450 onlbit=1, 간격 189863 초) -> 21:15:08 mail rc=0, 전문가 목록 + 책임자 (`/Data/LOG/daq-notify.log`) |

감시 `/Data_ssd/LOG/veto-check-4451.sh` (pid 655041, 비교 4396 · 4450). daqerr-watch 는 지시대로 걸지 않음. `/Data_ssd/LOG/threshold-changes.log` 21:08 행 있음 (저장소 사본 `docs/threshold-changes.log` 는 11-03 11:34 이후가 빠져 있어 빠진 4 행을 이 기록에서 채웠다). 다음 로테이션 11-15 21:08 경.
되돌리기: `cp -p config/rcterm.params.bak-20261114a config/rcterm.params` + `cp -p config/notify.params.bak-20261114-minrate config/notify.params`, 그 뒤 `touch /Data_ssd/LOG/chainwatch.hold` -> 감시자 TERM -> pane %2 에서 같은 명령 -> hold 삭제.
**설정을 다시 바꿀 때 `chain_min_rate` · `recover_min_rate` 를 100 으로 되돌릴 것** (하한 20 은 ~57 Hz 런 전용).

**② 경희대 백업 중단.** 용량 문제로 `config/dataflow.params` 의 `backup_enable = 0` (백업 `config/dataflow.params.bak-20261114-nokhu`, 운영 params 는 gitignore 라 저장소에 안 남는다). 옛 dataflow(pid 1454382, 11-05 22:33 기동, 자식은 `sleep 600` 뿐 -- rsync · backup-khu 없음)를 셸 PID + sleep 에 TERM -> 21:14:27 "중단 요청" 종료, `/tmp/.dataflow.1001.lock` 해제를 fuser 로 확인 -> 21:14:36 tmux pane %4 에서 `scripts/dataflow.sh --params config/dataflow.params --follow` 재기동 (pid 665772). 첫 로그 `dataflow 시작 … backup=off`, 여유 ssd 1701G / mid 30957G / nfs 80925G, 곧바로 `[1] run 004450 : /Data_ssd -> /data` (7156 파일, 약 1757G) 이동 시작.
흐름은 /Data_ssd -> /data -> /scratch(저장소 서버) 이고 경희대로는 아무것도 안 간다. 3 단계는 backup_enable=0 이면 `.backup_done` 마커 없이도 /scratch 로 옮긴다 (dataflow.sh stage3 코드 확인). chainwatch --status 21:14 : postrun · dataflow · 감시자 살아 있음, 하한 20 Hz, 계수율 sr 64/57 ar 59/59.
**★ run 4450 은 /data 에 간 적이 없어 경희대 사본이 없다** -- 경희대 백업 없이 /scratch 로 간다 (4450 의 유일한 사본은 저장소 서버 쪽이 된다). 경희대 여유는 11-12 기준 3.5 T (98 %), 2 차 정리 후보 162 GB 는 사용자 확인 대기 그대로 (§11.232).
재개: `config/dataflow.params` 의 `backup_enable = 1` + dataflow 재기동 (옛 판 세울 때 `fuser /tmp/.dataflow.1001.lock` 로 잠금 보유자까지 확인, §11.228). 재개하면 경희대에 없는 런이 밀려 한꺼번에 나가므로 용량부터 볼 것.

**남은 것.** ① 사용자: "thr 전체 100" 해석(Type A 18 채널만) 확인 ② 경희대 백업 재개 여부 · run 4450 사본 없음 수용 여부 ③ 11 회차 외장하드 세션은 별개로 진행 중 (§11.232 이어서 11-13), PRD 하드 1 장 준비 ④ PRD 확인 후 veto-check-4451.log ⑤ 설정 바꾸면 notify 하한 100 복귀 ⑥ GitHub push 는 자격증명 만료 시 사용자 몫.

#### 11.232 ★★ VETO 빛샘 시험 자료 점검 덱 + 판 7 OFF 뒤 일주일 추이 4419~4447 : 빛 모양은 돌아오지 않았다, ch9 PMT18(판 5)만 미확정 (사용자 지시 11-09 "make slides for checking light leakage test data" → "including data 4419~4447" → "4427 빼고", 분석만 · 수집 무접촉)

정본: `/Data_ssd/LOG/harness/20261109_monitor-analyst_lightleak-4419-4447.md`(monitor-analyst 보고 전문) · 산출물 `/Data_ssd/LOG/lightleak-20261031/daynight_trend/` (표 · `png/` 44 장 · `count_run.sh` · `trend_analyze.py` · `run.log`) + `daynight_{4432,4437,4438,4439,4447}/` · `daynight_trend/r4419~r4446/`. 덱 **`https://claude.ai/artifact/4owLP1wJ1gy2fggb27FDVk`** 18 장(비공개; 11-09 03:2x 14 장 → 12:4x 추이 4 장 추가 : trend_rate · trend_chan · trend_ch9 · trend_sym). 수치는 정본에서.

**런과 표본.** 판 7 켜짐 4416 · 4417(기존 캐시) · 4423(1084 전부) · 짧은 낮 런 4420 · 4421 · 4429(64 · 95 · 60) · 판 7 OFF 4431 · 4432 · 4437 · 4438 · 4439 · 4446 · 4447(1440 · 1373 · 579 · 1440 · 1440 · 42 · 1189, 4447 은 12:2x 까지). **4427 은 사용자 지시로 제외**(목록 · 캐시 · 표 · 그림 어디에도 없고 디렉터리도 안 읽음). 그 밖에 4424~4426 · 4428(부팅 실패 · 1 초) · 4430(기록 제외) · 4433~4436(드릴) · 4440~4445(0 사건) 제외, 4419 · 4422 는 캐시만. 정의는 §11.226 그대로(비트 꺼짐 S_ADC>50 · 75 · 100, 같은 런 밤 02~05 시 기준) + 새 정규화 '트리거 1 만 사건당'(4423 아침처럼 총 트리거율이 5 배가 되면 초당 비율은 전 채널이 같이 부푼다 — 사건당으로 보면 0.8~1.5). 새로 센 서브런 약 8,900 개, 10:53~12:27.

**① 날마다 낮 최고 ÷ 밤 02~05 시 최저 (PRD live 10 분 빈)** : 11-01 4416(m6) 1.016 · 11-03 4423(판 7 ON) 6,941 → 35,791 Hz(09:20) **5.16** · 11-04 4431 1.006 · 11-05 4432 1.011(밤 기준 부풀음, ④) · 11-06 4437/4438 1.058(16:40, 케이블 작업일) · 11-07 1.010 · 11-08 1.017 · 11-09 4447 1.057(12 시까지, 시간 단위 1.039). **판 7 OFF 뒤 이레 연속 1.06 배 아래.**
**② 30 채널 × 16 창 열지도** : 판 7 OFF 뒤 '빛 모양'(비트 꺼짐 >75 와 >100 둘 다 ≥1.5, z>5) 채널 **0**(판 7 은 11-01~03 에 19~160 배). 경고 셋 — ch13 PMT33(HV OFF) >50 최대 294 배이나 >75 0.01 Hz 그대로 = 기준선 · ch27 PMT16 11-06 05 시(밤) 334 → 1,383 Hz 계단, 11-08 전원 재투입 뒤 1,130 Hz = 해와 무관(케이블 작업 · 재투입 추정) · ch9 PMT18 은 ③. 4423 아침 전 채널 ×1.6~2.8 은 총 트리거율 탓(사건당 0.8~1.5, 판 7 짝만 23~28 배). 짧은 낮 런 4420 · 4421 · 4429 도 사건당 판 7 짝 21~109 배. ch29 PMT20 은 4417 낮 >75 1.6 배 · 4429 사건당 29 배였으나(THR 200 런은 직접 비교 불가) 판 7 OFF 뒤 0.95~1.06.
**③ ★ ch9 PMT18(판 5, 짝 PMT2)만 해를 따라 낮마다 오른다 — 미확정.** 비트 꺼짐 >50 밤 57~62 Hz, 낮 최고 11-03 97 · 11-04 72 · 11-05 96 · **11-06 212 · 11-07 367** · 11-08 156 · 11-09 98(12 시까지). 일출 뒤 올라 11~12 시 최고, 17 시 전 복귀, 짝 ch8 PMT2 는 16~18 Hz 불변(한쪽 끝만). 11-07 낮/밤 : 비트율 447 → 477 Hz(+6.7 %), 비트 꺼짐 평균 10.9 → 20.1 ADC, >75 2.4 배(사건당 2.0), >100 1.5 배, >200 그대로 — 0~20 ADC 언덕이 20~75 로 넓어진다(30~40 빈 58 → 817 Hz). 판 7(꼬리 19~35 배)과 모양이 다르다. 크기가 날마다 달라 기온보다는 약한 직류성 빛이 PMT18 쪽 끝으로 드는 것으로 본다(추정). 11-02 4417 1.59 배 의심(§11.226)이 11-06 부터 커졌다. 총 트리거율 영향 낮 최고 때 0.5 % 미만.
**④ 두 PMT 가 같이 움직이는 변동은 빛이 아니다.** Type B 판 11 한낮 저하 낮 최저/밤 11-03 0.25 · 11-04 0.34 · 11-05 0.42 · 11-06 0.80(`typeb_daily.tsv`). 판 1 · 13 대칭 상승 둘 — 11-05 밤 01~06 시 총율 6,600 → 7,806 Hz(+18 %, 밤), 11-09 낮 10~12 시 +3.9 %; 판 1(ch0/1, 밤 +29 % · 낮 +6.4 %) · 판 13(ch24/25, 밤 +22 % · 낮 +7.4 %) 이 가장 크고 판마다 두 PMT 같은 비율. 원인 미상(비 · 라돈 씻김 · 기온 추정, 날씨 자료 없음). 11-05 밤 창이 이 상승 가운데라 4432 낮/밤 비 0.8~0.9 쪽으로 치우침.

**한계.** 판 7 자체는 HV OFF 라 못 본다 · 문턱 100 아래 아주 약한 빛은 언덕 이동과 구별 불가 · 날씨 · 텐트 온도 없음 · 4437 stime NULL(서브런 0 시각 불명, 서브런 1 부터 RAW mtime) · 4446 41 분 · 11-09 는 12:2x 까지.
**덱 구성 (18 장).** cover · overview · method / 조명 illum · illum4408 / 태양빛 sun4416 · sun4417 · suntable / trigger / p7off · chan4431 · typeb / **trend_rate · trend_chan · trend_ch9 · trend_sym** / verdict · where. 그림 16 장은 전부 기존 산출물(`lightleak-20261031/`)을 그대로 올린 것, 수치는 §11.223~11.227 과 이 절의 실측값.
**남은 것.** 현장 판 7 차광 1 순위 · 2 순위 판 5 PMT18 쪽 끝 · 4447 오후~일몰 뒤 `count_run.sh 4447 …/daynight_4447` → `trend_analyze.py`(이미 센 서브런 건너뜀) · 판 1 · 13 상승을 비 기록(기상청)과 대조 · ch27 PMT16 계단을 HV · 작업 기록과 대조 · 덱 공유는 사용자 몫(비공개). 기록 페이지 갱신 완료(11-09 12:4x).

**이어서 (11-11 23:0x~23:5x) — 추이를 4449 까지 : 4447 오후 · 4448 · 4449 추가 (사용자 지시 "4447 나머지랑 4448~4449 더해서 갱신"), 분석만 · 수집 무접촉.** 정본 `/Data_ssd/LOG/harness/20261111_monitor-analyst_lightleak-4447-4449.md`(handback 전문 + 오케스트레이터 메모). 새로 센 서브런 251 + 1440 + 1440 = 3,131 (23:01~23:46, `daynight_trend/run_add_4447_4449.sh`, `run.log` 이어 적음). 4450 은 수집 중이라 제외, 4427 계속 제외. 고치기 전 상태 `daynight_trend/bak-20261111/`. `trend_analyze.py`·`hourly.py`·`draw_timeline.py` 에 4448·4449 를 넣고(4447 에 낮 창 추가), `trend_draw.py` 는 색 13 개 · 선형 스펙트럼 y 범위 40~250 ADC. png 56 장(새 `05_bitoff_spectra_{4448,4449}_{day,morning}_vs_night`, 다시 그린 01·02·03·04·07). 덱 Version 9(추이 4 장 + 표지·개요·결론·위치).
- ① 낮 최고/밤 최저(PRD live 10 분 빈) : 11-09(4447/4448, 하루 전체) 6,768 → 7,182 Hz(14:00) **1.061** · 11-10(4448/4449) 6,812 → 6,912(07:50) **1.015** · 11-11(4449, 16 시까지) 6,656 → 6,919(08:10) **1.040** → 11-04~11-11 여드레 연속 1.006~1.061. 낮 창 평균은 밤보다 낮다 : 4448 6,601 대 6,845(−3.6 %) · 4449 6,377 대 6,712(−5.0 %) = Type B 한낮 저하(낮 최저/밤 평균 11-10 판 14 0.73 · 판 6 0.81 · 판 11 0.80 ; 11-11 **판 11 0.28**(178.7 → 49.3 Hz, 14:00) · 판 14 0.70 · 판 13 0.76, 두 PMT 같은 비율). 셋 다 빈 트리거 0 · ch12·13 비트 0 · n≥6 412~413 Hz.
- ② ★ ch9 PMT18(판 5) 비트 꺼짐 >50 낮 최고 : 11-09 106 · **11-10 630(12 시)** · **11-11 413(10 시)** Hz(밤 57~74, 짝 ch8 15.6~18.6 불변). 11-10 은 08 시 상승 → 12 시 정점 → 16 시 74 복귀, 11-11 은 16 시에도 99. 4448 낮/밤 : >50 60 → 507 Hz 8.4 배(사건당 8.8) · >75 22.8 → 78.4 3.4 배 · **>100 2.15 → 1.69 0.79** · >200 0.57 → 0.23 · 비트율 439 → 492(+12 %, ch8 도 +7.6 %) · 평균 10.9 → 24.9 ADC ; 스펙트럼(Hz) 0~20 5,873 → 2,708 · 20~30 338 → 1,224 · 30~40 99 → 991 · 40~50 34 → 639 · 50~60 21 → 298 · 75~100 21 → 77 = 언덕이 오른쪽으로 넓어지고 100 위는 안 는다(판 7 꼬리 19~35 배와 다름). **단 4449 낮은 >75 1.78 · >100 1.65(1.24 → 2.04 Hz, z 30)로 '빛 모양' 두 기준을 수치상 넘었다**(summary.txt 플래그는 둘 다 'STRONG unclear'). 비트 꺼짐 스펙트럼은 문턱 100 에서 원래 잘리므로 '100 위 없음' 은 약한 증거 ; 크기가 날마다 3~9 배로 달라지는 것은 구름·날씨를 따르는 약한 빛과 맞는다(추정). 총 트리거율 영향 정점에서 0.5 Hz 남짓. **현장 판 5 PMT18 쪽 끝 차광이 이제 1 순위**(판 7 은 HV OFF 상태라 수리는 그대로).
- ③ ch27 PMT16 : 4448·4449 낮 >75 11.6 · 8.3 배로 걸리나 >50 0.94 · 1.13, >100 1.37 · 1.13, 비트율 0.94 · 0.98 — 밤 60~70 ADC 언덕이 낮에 70~90 으로 옮김(4448 60~70 936 → 284 Hz, 75~90 25 → 365 Hz), 시간당 >50 이 1,100~1,930 Hz 를 오감 = 기준선 이동형, 빛 아님(추정).
- 밟은 것 : 분석자가 보고서 파일을 쓰지 않아 handback 을 그대로 저장했다(11-09 와 같은 모양). 남은 것 : 11-10·11-11 날씨(기상청)와 ch9 대조 · 4450 끝나면 `count_run.sh 4450 …/daynight_4450` 뒤 세 스크립트 런 목록에 4450 추가·재실행 · 기록 페이지 갱신 완료(11-11 23:5x).
**이어서 (11-12 16:24) — run 4450 사용자 지시("run 종료")로 마감, 수집 대기 (chainwatch.hold 남김).** 16:24:10 감시자(pid 3981225) TERM → 16:24:14 `cycle 4 finished : exit=code 0` → `rcsupervisor stop`, 고아 0, 포트 7809/7814/7815 비어 있음 (로테이션 16:33 을 9 분 앞둔 마감). DB 4450 : 11-11 16:33:22 ~ 11-12 16:24:10 (23 h 51 m), onlbit 1, nfadc 573,083,580 / 85,846.9 s = **6,675.6 Hz**, nsadc 573,018,880, config `_all30_thr100_m2_p7off`. 마감 로그 LIBUSB·TIMEOUT·OVERFLOW TCB 0 · FADCDAQ 0 · SADCDAQ 0 → usbreset 불필요. 꼬리 `postrun.sh 4450 --from 1428 --to 1430 --heartbeat /dev/null --rawroot /Data_ssd/RAW --log-fallback /scratch/LOG --jobs 2` (merge 3 / 실패 0, 93 s, 로그 `/Data_ssd/LOG/harness/20261112_postrun-4450-tail.log`) → **FADC 1431 = SADC 1431 = Merged 1431 = PRD 1431 완결, badrun 0** (runcheck 완결, 시트 자동 등재 대상). 정책(§10 "수집은 언제나 돌아야 한다")대로 `touch /Data_ssd/LOG/chainwatch.hold` 를 먼저 하고 TERM 했으며 **hold 를 남겨 두었다 — 지우면 chainwatch 가 30 분 안에 감시자를 다시 띄운다.** 책임자 메일 1 통(routine, rc 0). rcterm.params 는 `_p7off` 그대로. 남은 것 : 다음 런 시각·설정(사용자) · 판 7 HV 켜면 THR 500000 → 100 · 빛샘 추이에 4450 추가(`count_run.sh 4450` 뒤 세 스크립트 런 목록).
**이어서 (11-12 16:3x~21:42) — 경희대 백업 서버 정리 1 차 : 옛 로그 사본 3.77 TB 삭제, 여유 134 G → 3.87 T (사용자 지시 "스토리지 용량이 얼마 남지 않았어 … 리스트 만들고 … 내가 승인하면 그때 지워줘" → 승인 "A 에서 로그사본만 2.28 TB + 1.49 TB 만").** 정본 `docs/KHU-CLEANUP-20261112.md` · 후보 목록 `docs/khu-cleanup-20261112-candidates.tsv` · 경희대 `~/survey-20261112/` (조사 스크립트 · du/find 결과 · dry-run · 삭제 로그). §8 의 khu 규칙대로 조사(읽기 전용) → 등급별 후보 보고 → 사용자 승인 → 전수 dry-run → 삭제. 조사 (16:3x~16:5x, khu 에서 nohup) : `/store/cpnr-data` 140 T 중 **147 G 남음(100 %)**, 안은 RENE 뿐 — RAW 2,384 런 78.3 TB · PRD 2,899 런 61.9 TB · Data/(2026-04 이전 옛 사본) 5.2 TB · 나머지 0.2 TB. **Merged 는 백업 트리에 없다**(bk_RAW 가 처음부터 제외, Data/ 안 16 파일 12 G 뿐). 후보 : A 분석 자료 아님 4.62 TB(로그 사본 3.77 · PRD 중첩 중복 5 런 0.67 · `_transfer_/004238/PRD` 0.17 · `RAW/empty/` 1,913 개) · B 시험 런 0.14 TB(드릴 4433~4436 · 기록 제외 런 · 빛샘 짧은 런 4406~4414 4418~4422) · C 사용자 판단 3.26 TB(4423 1.14 · 4437 0.50 · `RAW/broken/` 0.27 — 001729 는 유일본 가능 · 2025-02 페어링 0.42 · CAEN DAQ 0.46 · 선원/설정 백업 0.46) · 정책 34.1 TB(저장소 서버 `/scratch/RAW` 와 이중 보관인 RAW 445 런 18.2 + PRD 1,093 런 15.9). PRD 중첩 `004230/004231/004232/004234/004237` 은 부모가 비어 있어 중복이 아니다(유일본). 지우지 않을 것 : 4291 4293 4318 4372 4416 · onlbit NULL 옛 런. 조사 중 내 임시 파일이 잠깐 `RENE/` 바로 밑에 생겨 홈으로 옮겼다(트리 원상). 삭제 (21:05~21:42) : 승인 두 곳만 — `Data/Data/LOG/log_production/` 87,495 파일 2.278 TB · `Data/Data/production/LOG/` 176,979 파일 1.488 TB. 전수 dry-run(`dryrun-logs-20261112-2104.txt`) : 하위 디렉터리 없음, 264,474 파일 전부 renecomm 소유 `.txt.gz`(production · merge · Realtime 로그), 다른 소유자 0 → `rm -rf` nohup(`delete-logs-20261112.log`, rc 0 · 0). df 여유 **134,477,774,848 → 3,871,282,823,168 B (+3.74 TB)**, 98 %. 나머지 A·B·C·정책은 사용자 결정 대기(위 문서). 교훈 : khu 정리는 '승인 항목만 · 전수 dry-run 뒤 · nohup + df 전후 로그' 세 줄이면 안전하다.
**이어서 (11-12 23:0x~23:4x) — 경희대 정리 2 차 후보 : 전수 대조 (사용자 지시 "PRD 중첩 중복도 전수 대조하고 지워도 되는 것들 리스트, 내가 확인한 뒤에 지우자"), 읽기 전용 · 삭제 없음.** 목록 `docs/khu-cleanup-20261112-round2.tsv` · 정본 절 `docs/KHU-CLEANUP-20261112.md` '2 차 후보'. ★ **1 차 조사의 'PRD 중첩 중복 0.67 TB' 는 오류** — `PRD/<run>/PRD` 는 디렉터리가 아니라 심볼릭 링크(003207 003460 003461 004126 004216 은 `-> .` 자기 링크, 000680~000682 는 끊어진 링크)라 두 번 센 것, 실제 중복 파일 0 · 용량 0 (`du -s` = `du -sL`). 중첩이 진짜 디렉터리인 003014 · 004230~004237 은 부모가 비어 유일본 → 지우지 않음. 시험 런 30 개(드릴 4433~4436 · 빛샘 4406~4414 4418~4422 · 기록 제외 4428 4430 4373 4378 4271~4284 의 8 개) RAW+PRD 138.7 GB 는 khu 와 `/scratch/RAW` 양쪽 md5 목록을 join 해 **1,032 파일 전부 일치, 다름 0, khu 에만 있는 것 0** (`md5-khu-B.sh` 23:18~23:26 · 로컬 23:21~23:29). `Data/Data/LOG/log_merge/` 147,561 개 8.67 GB 는 1 차와 같은 종류의 옛 로그. `RAW/broken/002140`(14.5 GB) · `001410` 은 외장하드 RENE-ALL-008 · ALL-001 기록과 파일 수·바이트 일치(md5 는 하드가 없어 못 함), `001729` 256 GB 는 유일본. `RAW/empty/` 는 1,913 빈 런 디렉터리 + 3 MB(부팅 실패 잔재). **지워도 됨 합계 약 162 GB — 사용자 확인 대기.** ★ `_transfer_/004238/PRD` 171 GB 는 11-12 17:07:42 에 이미 비워져 있었다 — 우리 스크립트에는 그 경로를 지우는 줄이 없고 그 시각 root 세션(192.168.0.4)이 열려 있었다(관리자 작업 추정). khu 여유는 23:1x 3.5 T(98 %).
- 곁들여(사용자 질문) VPN 서버 203.230.111.2 포트 : 이 PC(203.230.111.71, enp0s31f6)에서 ping 0.6 ms 응답, MAC 00:90:7f:d6:b5:82(WatchGuard 제조사 대역), `nmap -sT -p-` 65,535 포트 **전부 filtered(열린 TCP 0)**. closed 로 나온 3333 3334 4444 5555 14444 45700 은 이 PC 의 firewalld 아웃바운드 REJECT(§11.210) 가 막은 것. UDP(IKEv2 500/4500 · L2TP 1701 · OpenVPN 1194)는 root 필요 → `sudo nmap -sU -Pn -p 500,4500,1701,1194,443,51820,53 203.230.111.2` 를 사용자에게 안내. 같은 서브넷 안쪽에서 잰 것이라 바깥 인터페이스의 VPN 리스너는 안 보일 수 있다.
**이어서 (11-13 10:4x~15:2x) — 외장하드 백업 11 회차(RAW 전용, 하드 WFL19BTF) 시작 (사용자 지시 "스토리지 서버에 새 외장하드 1개를 마운트해놨어, 데이터 백업 이어서 진행해줘" → "서버에서 다시 실행했어, 확인해줘" → "했어, 백업 시작됐는지 확인해줘"), 코드 변경 없음 · 수집 무접촉(11-12 16:24 부터 대기, chainwatch.hold).**
- 하드 : 10:40:03 dmesg `USB disconnect dev 3` → sdb 재열거. 1 장뿐(베이 2 비어 있음, /backup_hdd_2 마운트 없음, 9-21 의 빈 frontend 소유 `RENE_data_backup` 디렉터리만 남음). ST2000DM008-2FR102 시리얼 **WFL19BTF**, by-id `ata-ST2000DM008-2FR102_WFL19BTF-part1`, UUID a161ecca-2734-4be6-8a02-c779cca904cb, 라벨 없음. blkid/lsblk 는 **ext3**(2019-02-21 포맷, lost+found 만), findmnt 는 ext4 드라이버 rw 로 `/backup_hdd`. df 1.8T · 1.7T 여유. dmesg 에 "checktime reached, running e2fsck is recommended" 1 줄(지장 없음).
- 막힌 곳 : `/backup_hdd` 가 root:root 라 frontend 가 못 씀 — code9 `--dry-run` 이 "쓰기 권한 없음 … ❌ /backup_hdd 에 쓸 수 없습니다" 로 멈춤(§11.148 의 함정, frontend 는 store 에서 sudo 불가). 오케스트레이터가 대기 스크립트(60 s 폴링 · 8 h 상한 · 도는 세션 있으면 거부 · dry-run 통과 뒤 `ssh -f store 'setsid nohup code9 --disks /backup_hdd --only raw >> ~/sykim/backup_log/code9.log 2>&1 < /dev/null &'`)를 걸고 사용자에게 root 두 줄(`mkdir -p /backup_hdd/RENE_data_backup && chown frontend:frontend /backup_hdd/RENE_data_backup`)을 안내.
- ★ 밟은 것 : 사용자가 그 두 줄을 처음에 **이 PC(rocky9)** 에서 쳐 이 PC 에 `/backup_hdd/RENE_data_backup`(frontend 소유, 15:09)이 생겼다 — 하드 없는 빈 디렉터리, 무해, root 로 `rmdir` 하면 된다. 두 번째 시도도 서버에 반영 안 됨(`who` 비어 있음). `hostname`(rocky9 = DAQ PC, nfs-server = 저장소 서버)으로 가르는 법과 `ssh store` → `su -` → 두 줄 → `ls -ld` 절차를 안내해 성공. **교훈 : 저장소 서버 root 작업을 부탁할 때는 명령에 `hostname` 확인과 `ls -ld` 되읽기를 같이 넣을 것.**
- 시작 : 15:17:35 대기 스크립트가 writable 감지(사용자가 `/backup_hdd` 쪽을 먼저 열었고 `RENE_data_backup` 은 15:20~21 에 생김), **15:21:15 세션 시작 (pid 77880, bwlimit 50M, split always, only=raw)**, backup_log "=== 하드 /backup_hdd /dev/sdb1 UUID=a161ecca… 회차 시작 ===". dry-run 계획 : 런 108 개(전체 107 · 부분 1) · 파일 5,907 · 1.70 TB, 하드 1.79 TB 중 1.70 TB 담아 끝나면 여유 2.0 GB, 50M 예상 9 h 53 m(실제 진행 표시는 약 12 h 54 m). 담는 종류 RAW 만(PRD·PNG 는 남긴다).
- 첫 런 002938 : 15:21:17 전송 시작(full) → 15:21:47 "완료 및 서버에서 제거됨". parts_index 행 `002938 a161ecca… 2026-11-13 15:21:47 6 1205106378 SADC_002938.root.00024 SADC_002938.root.00029 full /backup_hdd ST2000DM008-2FR102 WFL19BTF 1922747760 raw` (10 회차에 두 하드에 나눠 담기고 남은 6 개 조각). 이어 다음 런 전송 중 3 % · 50 MB/s. `/data/RAW` 런 수 1,405 → 1,404 (10 회차 종료 때의 1,098 뒤 더 쌓였다; 이름이 이상한 디렉터리 `0026012` `0028435` 와 002444 Merged 잔재 포함).
- 라벨 · 메일 : cron backup-sheetlog :37 이 parts_index 로 **RENE-RAW-011** 을 자동 부여하고 "세션 시작 build=NEW" 책임자 메일을 냈다 — ✅ 15:37 실측 : `[LABEL] 새 하드 WFL19BTF -> RENE-RAW-011 (raw)` (disks.tsv 44 행, 스티커 RENE-RAW-011 / WFL19BTF), backup_session 메일 rc=0 (15:37:06) + 시트 `back_up_hdd_log` 2 행 등재(원장 경유, 되대조 통과) 메일 rc=0 (15:37:15). 15:39 진행 : 002941 부분백업 60 개(남은 25) → 002942 전송 중 62 %, 48.7 MB/s. 이 기록 작업은 메일을 보내지 않았다(정상 세션 기동). 하드가 가득 차면 code9 가 code=3 메일. PRD 는 다음 PRD 하드(RENE-PRD-009 예정)를 `/backup_hdd_2` 에 꽂고 `--only prd` 로.
- 선택(안 함) : ext4 재포맷 `mkfs.ext4 -F -L RENE-RAW-011 /dev/disk/by-id/ata-ST2000DM008-2FR102_WFL19BTF-part1`(umount 뒤, 서버 root) — ext3 그대로 써도 code9 는 동작한다. `storage-backup-mount.sh` 는 ext4 를 요구해 이번엔 못 썼다.
- 남은 것 : 15:37 cron 라벨·메일 확인 · 세션 종료(약 12~13 h 뒤, 11-14 새벽 추정) code=3 메일 · PRD 하드 1 장과 `--only prd` · 이 PC 의 빈 `/backup_hdd` rmdir(root) · GitHub push(아래 커밋 단계에서 시도 결과 기록).

#### 11.231 ★★ 시트 등재 로컬 우선 원장 (sheet_ledger) : 먼저 로컬에 적고, 망이 되면 로컬 기준으로 시트와 동기화 (사용자 지시 11-09 01:5x, 영구, 코드 갈래 9 회째)

정본: `/Data_ssd/LOG/harness/20261109_code-engineer_sheet-ledger.md` · `20261109_code-reviewer_sheet-ledger.md`. 메모리 `sheet-local-first.md`. 수치는 거기서.

**요청 (원문).** "기록 페이지도 갱신해 줘, 그리고 앞으로 모든 시트 등재할때 로컬을 우선으로 먼저 등재해서 우선적으로 저장하고 네트워크가 확인될때 로컬의 정보를 우선으로 등재 기록을 동기화해줘"

**01:44 운영 확인 (오케스트레이터).** 사용자가 d0890e8 push 완료. run 4447 sub 552, FADC·SADC sr 6.7 kHz, USB 오류 0, 감시자 health OK, chainwatch 카운터 0, hold 없음, 밤새 알림 0 (마지막은 16:40 rotate 책임자만), 시트 대기 런 4446 1 개, /Data_ssd 2.8 T · /data 28 T · /scratch 85 T.

**설계.** 공통 모듈 `tools/sheetlog/sheet_ledger.py`. 탭마다 원장 `/Data_ssd/LOG/sheetledger/<탭>.tsv` (상태 pending · sent · foreign · removed · failed).
- writer 는 원장에 먼저 적고 (그때 '등재됨') 곧바로 flush 를 시도한다. 망이 없으면 `[SHEET] 보류` 로 rc 0.
- 각 cron 회차가 pending 을 먼저 밀고, netsync 망 복귀 flush 가 전 탭 `--flush`. 망 단절 중 sheetlog-auto 는 `--offline` 으로 로컬 등재.
- flush : 시트에 없으면 끝에 추가 / 우리 행이 다르면 다른 칸만 로컬 값으로 (보호 열 : Y2026B carry 9 열, 백업 탭 Also at KHU · Storage Location) / 남의 행은 `failed:foreign` 으로 두고 손대지 않음. 쓰기 전 시트 백업, 되대조 뒤 sent.
- pull 은 시트 사본을 원장에 반영한다 (사람이 시트에서 고친 값이 이긴다, §11.5). 시트에서 사라진 우리 행은 `removed` 로 두고 다시 올리지 않는다 (11-06 · 11-08 삭제 선례 보호).
- 종료코드 0 · 3 되대조 어긋남 · 4 인증 · 5 망 · 6 기타. 드릴 플래그면 flush 도 건너뜀. `--drop KEY --tab X` 로 pending/failed 행 제거.
- 탭별: Y2026B (append_runs.py, 키 Run) · back_up_hdd_log (append_backup_rows.py, 키 Run+날짜+시각) · DAQ_runsummary (publish_google.py) · KHNP_daily_power (reactor_power_log.py, 자기 TSV 가 원장, 망 실패는 rc 0).

**코드 (worktree `~/DAQ/work-sheet-ledger`, 머지 4951abf).**

| 라운드 | 커밋 | 무엇 |
|---|---|---|
| 1 | 924062a f4ed9bf cdc6e38 b0abf5c d585f26 a4cdc4f efa6e5a d967afe c8f3b1d | 원장 모듈 · 네 탭 연결 · sheetlog-auto/netsync/websummary/backup-sheetlog 래퍼 · 시험 신설. d585f26 은 backup-rebuild [10] 이 docs/backup-disks 를 덮어쓰던 기존 누수 |
| 2 | dc7bf6b f0b6893 a654c71 9969f71 dfdeef7 747351a | 리뷰 필수 2 + 참고 ② ④ ⑨ : `--fill-labels` 키 보존, `--pull` 씨앗과 `--status` 의 원장 없음 표시, sheetlog-auto 미리보기 실패를 exit 1 로, `--drop`, MANUAL §8.2, backup-sheetlog 시험 누수 |
| 오케스트레이터 | d044c20 | a654c71 이 `--dry-run` 에서 메일·failstate 를 건드리던 것에 가드 + 시험 [14] |

리뷰 1 라운드 "고치면 승인" (필수 2 : fill-labels 가 같은 키 첫째 행을 둘째 행 값으로 덮음 · 원장이 없을 때 로컬 우선이 조용히 안 됨), 2 라운드 "고치면 승인" (필수 1 : dry-run 이 메일·failstate). d044c20 로 닫음 -- 가드 없이 [14] 2 건 실패를 실측, 가드 있으면 sheetlog-auto 50/50. 1 라운드 커밋 trailer 는 Opus 5.5 로 돼 있음 (기록만).

**시험 (머지 트리, 순서대로).** sheet-ledger 84 · sheetlog-auto 50 · netsync 49 · backup-sheetlog 60 · monitor-publish 13 · websummary 23 · reactor-power-log 17. 리뷰어 2 라운드 실측 14 스위트 전부 통과 (sheet-grid 9 · thr-prefix 28 · append-zero-events 7 · backup-rebuild 66 · autonomy-drill 190 · daq-notify-queue 52 · mailq-send 63 포함). 새 시험을 main 에 얹으면 sheet-ledger 55 · sheetlog-auto 13 실패 (변경을 잡는다).

**배포 02:49.** 운영 `git pull --ff-only` d0890e8 -> 4951abf (:47 reactor cron 끝난 뒤). 운영 params 변경 없음 (`sheet_ledger_dir` 선택).
씨앗 (시트 읽기만): Y2026B 405 행 -> sent 123 · foreign 282 (§11.5 의 '남의 것 282' 와 일치) · pending 0 / back_up_hdd_log 2275 행 sent / DAQ_runsummary 121 행 sent / KHNP_daily_power 는 로컬 TSV 1354 행이 원장.
`cd / && env -i` 로 `sheetlog-auto.sh --status` (밀린 런 4446 1 개, 원장 줄) · `netsync.sh --status` (시트 원장 4 줄) · `backup-sheetlog.sh --status` 정상.

**시험 중 사고 (격리로 막음).** 1 라운드에서 세 스위트가 운영 기본 경로 `/Data_ssd/LOG/sheetledger` 에 가짜 원장을 만들었다 지움 (02:11~02:13, 그 전엔 없던 디렉터리, 실제 시트 무접촉). 이후 세 스위트에 `RENE_SHEET_LEDGER_DIR` 격리, sheet-ledger [18] 이 운영 디렉터리 불변을 검사. 기존 누수 둘도 고침 (backup-rebuild [10] · backup-sheetlog 82 행).

**교훈.** ① 새 도구의 기본 경로가 운영 자리면 기존 시험도 그 자리를 오염시킨다 -- 기본 경로를 쓰는 모든 스위트에 격리를 넣고 불변 검사를 둘 것. ② 원장이 없는 첫 설치에서 '로컬 우선' 이 조용히 안 되는 것이 가장 위험했다 -- 씨앗(`--pull`)과 `--status` 의 표시로 드러낸다. ③ 리뷰 지적의 수정이 새 구멍(dry-run 부작용)을 만들 수 있다 -- 2 라운드가 필요했다.

**사용법.** `python3 tools/sheetlog/sheet_ledger.py --status` (읽기 전용) · 첫 설치/헤더 변경 뒤 `--pull --tab X` 씨앗 (망 있을 때 한 번) · 절차 docs/MANUAL.md §8.2.

**남은 것 (리뷰 참고 백로그, 막지 않음).** ① pending 행은 사람이 시트에서 지워도 다시 붙는다 ③ 되대조 정규화가 못 맞추는 USER_ENTERED 값이면 rc 3 무한 반복 ⑤ KHNP sheet_only 가 reactor 래퍼 flock 밖 (netsync 복귀 flush 와 :47 이 겹치면 중복 가능, 추정) ⑥ append_runs ELIGIBLE 에 removed 런 포함 -> thr 접두어 비교 어긋날 수 있음 ⑦ 오프라인 등재의 carry 값은 원장 마지막 행 기준 ⑧ 백업 탭 append 가 range write 로 바뀜 ⑨ 같은 배치 중복 키 둘째는 [WARN] 만. 실제 망 단절 중 오프라인 등재와 복귀 flush 의 실물 첫 동작은 아직 못 봤다. 머지된 worktree 9 개(auto-* 5 · drill-mode · tail-finish · zero-events · sheet-ledger)와 브랜치는 11-09 03:2x 에 정리했다 (work-web 하나만 남음; `~/DAQ/work-backup2` 는 별개 클론이라 둠).

#### 11.230 ★★ 11-08 전원 재투입 뒤 0 사건 : run 4440~4445 6 h 32 m 공백 → 두 번째 전원 재투입으로 run 4446 재개 · 시트 오염 5 행 · 자율 사슬의 구멍 4 개 (사용자 요청 11-08 15:3x)

정본: `/Data_ssd/LOG/harness/20261108_ops-scribe_zero-events.md` · `/Data/LOG/usb-recover-20261108-092004.log` · `/Data_ssd/LOG/harness/20261108_usb-recover-forcepower.log`. 수치는 거기서.

**요청 (원문).** "daq가 멈춘상태잖아 왜 자동으로 시작안해? 이런 일이생기면 안된다고" -> 진단·복구.

**타임라인 (11-08, 전부 실측).**

| 시각 | 사건 |
|---|---|
| 11-07 09:19 ~ 11-08 09:19 | run 4439 24 h 정상 완주 (6.7 kHz, 581,444,112 사건, PRD 1440 완결) |
| 09:19:52 | run 4440 부팅 중 FADC `USB3Read LIBUSB_ERROR_IO [sid=3]` -> exit 2 -> boot failed (onlbit 0) |
| 09:20:04 | 감시자 S-2 조기 복구로 usb-recover 시작 : usbreset 3 회 (첫 1/2 rc 1 ; dmesg `usb 2-4 descriptor read error -110`, 09:21:33 FADC USB disconnect) |
| 09:23:39 | PDU 전원 재투입 (자동, 1 회째) -> NOTICE rc 0 -> usbreset 2 회 -> 10 s 더미 런은 `[FATAL] run length is shorter than split time` 으로 안 돎 |
| 09:2x ~ 09:35 | 확인 런 #1 DRAM 0/8 · 0 사건 -> usbreset -> #2 DRAM 8/8 · USB 0 · **0 사건** -> #3 도 0 사건 -> rc 2 `recovery_failed` 메일 (both) |
| 09:36 ~ 14:50 | run 4441~4445 : 부팅 · DRAM 8/8 · USB 0 · TCB 설정 (THR · MTHRSM · PID · GW · DLY · pedestal) 이 4439 와 동일, 그러나 FADC · SADC 둘 다 **totev 0**. 각 2400 s 뒤 `UNHEALTHY (totev stuck at 0)` -> restart (메일 both 5 통) |
| 13:00 | 5/5 -> usb-recover rc 1 (not-usb) -> standby (hardware) -> 14:00 재시도 -> run 4445 가 DRAM 통과만으로 `recovered` 메일 (both, **오보**) -> 0 사건 -> 14:50 standby |
| 15:07 | rcterm 이 그 다섯 런을 onlbit=1 로 마감 -> sheetlog-auto 가 Y2026B **A407:S411** 에 등재 (Max subrun 49, rate 빈칸, RAW/PRD 0) |
| 15:3x | 사용자 질문 -> 진단. 사용자 확인 : HV ON. 로그 전수 diff (시각 제거) 로 설정 동일 확인. FADC bitslip 이 정상 런 `3 2 1 0` 대 오늘 `9 8 7 6` 이었으나 11-01 run 4410·4416 도 `9 8 7 6` 으로 정상 수집 -> 원인 아님 |
| 15:41 | `touch chainwatch.hold` + 감시자 TERM (standby 재시도 15:50 과 충돌 방지) |
| 15:42 ~ 15:50:46 | `usb-recover.sh --force-power-cycle --no-notify` (전원 재투입 2 회째, 6 h 상한 안) -> NOTICE rc 0 -> usbreset 2 -> 확인 런 #1 DRAM 0/8 -> usbreset -> #2 DRAM 8/8 · USB 0 · **6,788 Hz 합격** |
| 15:51:04 | 감시자 재기동 (tmux %2 평소 명령) -> run 4446 Running. hold 제거 15:51 |
| 15:55 ~ 15:56 | DRAM check 8/8, daqtime 288 s FADC sr 6748 / ar 6761 Hz, SADC 6737 / 6760, TCB · FADCDAQ · SADCDAQ LIBUSB · TIMEOUT · OVERFLOW 0. chainwatch `resumed` 메일 (both, rc 0) |

수집 공백 09:19:28 ~ 15:51:04 = **6 h 32 m**.

**원인 (실측 기반 판정).** 09:23 첫 전원 재투입 뒤 TCB/보드가 트리거를 못 내는 상태로 올라왔고 (로그로는 구분 불가), 두 번째 전원 재투입이 풀었다. **HV 는 원인이 아니다** (사용자 확인 + 설정 동일). DB 의 4441~4445 runlog 에 'suspected PMT HV off' 문구가 들어 있으나 그 문구는 정정한다 : HV 가 아니라 전원 재투입 상태였다.

**조치.** DB 백업 `/Data_ssd/LOG/harness/runcatalog.db.bak-202611081540-before-zero-runs` 뒤 4441~4445 를 onlbit=0 + runlog 'no events …' 로 표시. 후처리 : 4439 PRD 1440 완결, 4441~4445 는 빈 파일 50 개씩 (5.8 MB) PRD 51 -- 무해. **시트 A407:S411 (4441~4445) 삭제는 아직 안 됨** (세션 권한 분류기가 막음, 사용자 승인 대기). 메일 : 전문가 13 명이 오늘 restart / recovery_failed / recovered 메일 8 통을 받았으므로 정리 메일을 `--to both` 로 보냈다.

**드러난 구멍 4 개 (코드 갈래가 worktree `~/DAQ/work-zero-events` 에서 진행 중 -- 결과는 아래 "이어서").**
1. **chainwatch warmup 이 heartbeat daqtime 기준** -- 사건 0 이면 daqtime 도 0 에 머물러 영원히 warmup 으로 읽는다 (`scripts/chainwatch.sh` 261·282·320 행). rate_low 를 한 번도 안 냄 (fail_rate_low=0, chainwatch.log 마지막 줄 11-07 09:25).
2. **rcterm 이 0 사건 런을 onlbit=1 로 마감** -> 시트 오염 (Max subrun 49, rate 빈칸, RAW/PRD 0 인 5 행).
3. **감시자가 0 사건 런을 5 회 (4 h) 되풀이** + 4445 의 DRAM 통과만으로 `recovered` 오보.
4. **usb-recover** : 더미 런 FATAL (run length < split time) · 0 사건 확인 런을 '실패' 로만 두고 전원 재투입을 한 번 더 안 함 (상한 2 회 중 1 회만 씀 -- 사람이 `--force-power-cycle` 로 했다).

**교훈.**
- 전원 재투입 뒤 확인 런이 DRAM 8/8 · USB 0 인데 **0 사건이면 HV 를 묻기 전에 전원 재투입을 한 번 더** (이번엔 HV 가 아니었다). 사용자가 HV ON 을 확인해 준 뒤 두 번째 재투입이 풀었다.
- DRAM 정렬 통과는 건강의 증거가 아니다 -- 계수 (사건 수) 가 있어야 한다 (§11.171 의 '계수가 나와도 DRAM 이 안 맞을 수 있다' 와 반대 방향).
- 손으로 감시자를 TERM 하는 복구는 먼저 `touch chainwatch.hold` (standby 재시도와 충돌 방지, §10).
- FADC bitslip `3 2 1 0` 대 `9 8 7 6` 은 건강 지표가 아니다 (둘 다 정상 수집 이력).

**남은 것.** (시트 삭제·코드 갈래·배포는 아래에서 완료) 4441~4445 runlog 문구 정정은 선택 (기록에는 정정함).

**코드 갈래 결과 (구현 `/Data_ssd/LOG/harness/20261108_code-engineer_zero-events.md`, 리뷰 `20261108_code-reviewer_zero-events.md` -- 1 라운드 승인, 막는 것 0, 참고 7 중 2 반영).** worktree `~/DAQ/work-zero-events` 브랜치 zero-events, 머지 34cbdbf (main).

| 구멍 | 커밋 | 무엇 | 시험 |
|---|---|---|---|
| (시험) | 3c1dc2a | chainwatch-autonomy 의 `env -i` 회차가 운영 `chainwatch.hold` 를 보던 구멍 | chainwatch-autonomy 90 |
| 1 | 6c2d7cb · b533940 | chainwatch warmup = daqtime **또는** 벽시계 (state `run_first_seen=<run> <epoch>`), rate_low·rate_high·런 교체 모두. 모든 ADC 0 Hz 면 사유에 PMT HV·보드 트리거 상태 | chainwatch-runchange 52 (옛 코드 6 건 실패) |
| 2 | d404035 · 0df6a7a | `src/RunQuality.hh` + `FinalizeRunInDB` : ADC 이벤트 합 0 이면 onlbit=0, runlog 'no events …'. `append_runs.py` 는 nfadc==0 건너뜀, sheetlog-auto 가 그 줄을 로그·`--status` 에 | run-quality 9 · append-zero-events 7 · sheetlog-auto 25 |
| 3 | a35a293 · 864fa7e · 5f1a38e | 감시자 `--no-events-limit`(기본 2) : 시작부터 totev 0 인 런이 연속 2 회면 `no_events` 알림(연쇄당 1 회) + `recover --no-events`. `recovered` 는 totev>0 뒤에만. 리뷰 참고 1·2 반영(noEvProbe 소비, 시험 [20] 수정·[21] 추가). daq-notify 는 no_events 를 전문가 분기에 | rcsupervisor-autonomy 97 · daq-notify-queue 52 |
| 4 | 680b168 · 98cf0fa | usb-recover : 확인 런 '신호 없음'(rc0·DRAM·USB 0·사건 0) = rc 5 **하드웨어성** -> 전원 단계, 전원 뒤에도 0 이면 상한(6 h 2 회) 안에서 2 회째 재투입, `--no-events` 옵션, 더미 런 1 분 + `--split-time 1`. 시험 픽스처 `tests/fixtures/usb-recover/*.log` 가 `.gitignore` 로 한 번도 커밋되지 않아 모든 클론에서 시험이 실패하던 것을 `git add -f` (check-z-* = 11-08 확인 런 #3, 리뷰어가 실물과 바이트 동일 확인) | usb-recover 113 (옛 코드 103) |

기타 : sheet-grid 9 · thr-prefix 28 · chainwatch-pane-tmux 8 · `./build.sh` 경고 0.

**배포 (16:2x~16:37).** work-web 머지 뒤 빠른 스위트 3 종(52·25·7) 통과 -> 운영 `git pull --ff-only` 34cbdbf (pull 시점 phase=running, recover 없음 확인) -> 운영 `config/notify.params` 의 `mail_expert_events` 끝에 `no_events` 추가(백업 `.bak-20261108-noevents`; `on_no_events` 키 없음 -> 스크립트 기본 알람+메일) -> 운영 `./build.sh` 경고 0, rcterm·rcsupervisor 새 inode, 돌던 프로세스 무영향 -> 16:32 hold 걸고 감시자 TERM -> run 4446 정상 마감(exit 0, 15:51:16~16:32:21, nfadc 16,502,368, onlbit 1) -> 16:32:27 새 감시자 기동(pane %2, 기동 로그 `autonomy : … no-events-limit=2`) -> hold 제거 -> **run 4447**: 16:37:27 DRAM check 8/8, daqtime 288 s FADC sr 6407 / ar 6661 Hz, SADC 6412/6661, LIBUSB·TIMEOUT·OVERFLOW 0·0·0, MTHRSM 2. `cd / && env -i` 로 chainwatch --status(런 추적 "처음 본 런/시각=4447 16:35:02", state `run_first_seen`) · sheetlog --status(밀린 런 4446 1 개) · usb-recover --diagnose · tailfinish --status 정상. 다음 로테이션 11-09 16:32. 수집 공백은 재기동으로 16:32:21~16:32:27 약 6 초(+ 부팅 ~10 s).

**시트.** 사용자 승인 뒤 16:01 Y2026B 407~411 행(4441~4445) 삭제, 406 행, 마지막 Run 4439, 백업 `/Data_ssd/LOG/sheetlog-auto-backup/sheet-before-delete-20261108160112.tsv`, 되대조 통과.

**리뷰 참고 중 미반영(§6 백로그).** ④ HV 가 정말 꺼진 채면 6 h 2 회 전원 재투입이 계속됨(하루 8 회, 정책 상한 안 -- 사용자에게 알림) ⑤ 시트 게이트는 nfadc 만 보고 rcterm 은 ADC 합 ⑥ 모니터 소켓이 첫 조회 전에 끊긴 런은 n=0 으로 onlbit=0 될 수 있음(추정, 소켓 재연결 백로그와 연결) ⑦ 배포 순서(pull 먼저, 알람 없을 때). ③ 운영 params 의 `mail_expert_events` 는 배포 때 반영.

**남은 것.** GitHub push (자격증명 없음 -- 사용자가 직접) · 새 감시자의 no_events 경로·chainwatch 벽시계 warmup·전원 2 회째 재투입은 실물에서 아직 안 돌았다(다음 0 사건 때 확인) · HV 꺼짐 시 하루 8 회 재투입 주의.

#### 11.229 ★★ 11-05 밤 드릴 결과 · 11-06 케이블 작업으로 run 4437 USB 이탈 → 4438 자동 재개 · 드릴 런 시트 정정 · 꼬리 마감(tailfinish)·드릴 모드 배포 (사용자 요청 11-06, 코드 갈래 7 회째, worktree 2 개)

정본: `/Data_ssd/LOG/harness/20261106_daq-incident-responder_run4434-tail.md` · `20261106_code-engineer_tailfinish.md` · `20261106_code-reviewer_tailfinish.md` · `20261106_code-engineer_drill-mode.md` · `20261106_code-reviewer_drill-mode.md` · 드릴 `/Data_ssd/LOG/autonomy-drill/20261105-223712/report.md`. 수치는 거기서.

**요청 (원문).** "네트워크를 껐다가 다시 켰어 오프라인으로 데이터수집을 수행할때 자동화 문제가 없는지 보완해야할 점이 무엇인지 다시 분석해보고 개선방안을 모색해보자" -> 분석 보고 뒤 "셋 다 진행해 줘, enp1s0 는 내가 내릴게".

**① 11-05 밤 드릴 (22:37, 사용자가 `--plan offline-full --confirm-test-run` 실행).** 결과 7 PASS · 2 FAIL · 1 SKIP.

| 단계 | 실측 |
|---|---|
| 2 망 차단 | FAIL (15 분). dmesg 에 그 시간 링크 이벤트 없음 = 실제로 안 끊김. 그래도 주입 5 종은 진행됐다 |
| daq TERM (22:52) | 4433 exit 2 -> 감시자 restart #1 -> 4434 |
| rcterm STOP (22:53) | 23:03 stale 586 s -> kill -9 -> 4435 DRAM 0/8 -> usb-recover 자동(usbreset 1 회 성공) -> 4436 |
| postrun TERM (23:16) | chainwatch 가 23:25 pane 재기동 |
| 감시자 USR1 (23:25) | 4436 마감 -> recovery after stop(usbreset) -> cooldown 600 s -> 23:39 4437 |
| 8 전원 | 게이트 rc=3 (하드웨어 0, 전원 단계 미실행) |
| 9 망 복귀 | FAIL (flush 기록 없음 -- 망이 안 끊겼으므로) |

그동안 전문가 13 명에게 메일 10 통(restart · stale · restart · recovered · resumed · chain_down x2 · recovered · resumed · resumed, 22:00~23:45)이 나갔다 -- **전부 드릴 때문이었다.**

**② 11-06 09:18 케이블 작업 사고.**

| 시각 | 사건 |
|---|---|
| 09:18:05 | enp0s31f6 링크 다운 (사용자 케이블 작업) |
| 09:18:10 | usb 2-4 NKFADC500 disconnect -> daq segfault -> run 4437 exit 2 (9 h 38 m, 578 서브런) -> 감시자 restart #4 |
| 09:19 | run 4438 시작, DRAM 8/8, ~6.7 kHz. 공백 47 초. (09:18:23 10G 링크도 깜빡) |
| 09:18:50 | restart 메일 SMTP 실패(gaierror) -> `/Data_ssd/LOG/MAILQ` 적재 |
| 09:20 · 09:25 | netsync 1/2 -> net=down (net_down · resumed 메일 큐) |
| 09:30:45 · 09:30:57 · 09:32:07 | 케이블 100 Mb half -> enp1s0(옛 1G, 잘못된 포트) 1 분 -> enp0s31f6 1 Gb |
| 09:35:01 | netsync 복귀 flush : mailq 3 통 rc 0 · `sheetlog-auto --force` **2 런 등재 (A405:S406 = 드릴 런 4435·4436)** · backup-sheetlog 1 행 · reactor rc 0 · websummary. 단절 판정 14 분 |

실물에서 **오프라인 중 메일 큐 적재 -> 복귀 flush** 가 처음으로 동작했다. 동시에 아래 구멍이 드러났다.

**③ 드러난 구멍.** ① 드릴 런이 GoodRuns 에 올라감(드릴은 DB 무접촉 + netsync 가 `--force`) ② run 4434 PRD 3/13 이 websummary 게이트를 00:00 부터 막음(postrun `--follow` 가 heartbeat 런만 따름, §6 백로그) ③ 드릴이 전문가 메일 10 통 ④ 케이블 작업이 FADC USB 를 건드림, enp1s0 프로파일이 .71 로 활성(사용자가 내리기로) ⑤ rcterm.log 948 MB 미회전(백로그).

**④ 조치 (10:0x~10:2x).**
- DB 백업 `/Data_ssd/LOG/harness/runcatalog.db.bak-202611061007-before-drill` 뒤 4433~4437 `onlbit=0` + runlog "autonomy drill test run …" (4437 은 "started by drill step 7, ran 9.6 h with normal config, aborted 09:18 by FADC USB disconnect during LAN-cable work" 로 따로).
- 시트 Y2026B 405·406 행 삭제(우리 행, 마지막 두 줄, 백업 `/Data_ssd/LOG/sheetlog-auto-backup/sheet-before-delete-20261106100740.tsv`, 되대조 통과, 마지막 Run 4432, 404 행).
- run 4434 꼬리: 00012 짝 ROOT 열림(격리 안 함), `postrun.sh 4434 --from 3 --to 12 --heartbeat /dev/null … --jobs 2` rc 0 357 s -> FADC 13 = SADC 13 = Merged 13 = PRD 13, websummary 게이트 통과(새 완결 4434~4437, 10:27 회차 dst-build 가 11:08 에도 진행 중). 다만 dataflow 가 그 사이 4434~4437 을 /data 로 옮겨 4437 dst-build 가 "새로 160 / 실패 419" -- **dataflow 이동과 websummary 읽기의 경합**(§6 백로그).
- 11-03 10:36 부터 켜져 있던 `daq-alarm.sh --loop`(recovery_failed, pid 979192)를 11:07 `--silence` 로 껐다 (사유는 11-03 에 해소된 것).

**⑤ 코드 갈래 (worktree 둘, 각각 code-engineer -> code-reviewer).** 머지 d30de30 (main), 머지 트리에서 6 스위트 재실행 전부 통과, push 완료, 운영 pull 완료(11:0x).

| 갈래 | 커밋 | 무엇 | 시험 · 리뷰 |
|---|---|---|---|
| tail-finish | d509885 · 121c687 · 7f288b4 | badrun: 꼬리 서브런 FADC/SADC 0 사건 = bad_raw. 신설 `scripts/tailfinish.sh` : chainwatch 5 분 회차에서 호출, 비정상 종료 런의 꼬리를 badrun 격리 -> carry 확보(직전 merge 로그에 없으면 임시 심볼릭 링크 디렉터리에서 최대 30 서브런 되감아 merge) -> `postrun --from/--to --heartbeat /dev/null` -> `runcheck --fix` -> 책임자 메일(tail_finish / tail_finish_failed). quiet 600 s · 시도 2 회/60 분 · hold 존중 · FADC<2 제외 · `9>&-` · setsid · `chain_tailfinish` 기본 0. 리뷰 반영: dry-run 잠금 없음, DAQ 생존 가드 `pgrep -x`, 임시 디렉터리 trap 정리, PNG/, `--run` 비숫자 거부, docs/POSTRUN.md §7 | tailfinish 64 · badrun-tail 12 · chainwatch 3 스위트 139 · daq-notify-queue 37. 리뷰 1 라운드 "고치면 승인"(dry-run 잠금), 2 라운드 승인. 참고 미반영: heartbeat `run=` 비숫자면 그 회차 무처리(무해) |
| drill-mode | b605854 · 2be9280 · 8839869 · a9831ca · be7aa18 · c5e7d6f · 3ad23da | 드릴 플래그 `/Data_ssd/LOG/drill.active` (`netsync-lib.sh` `drill_active`), daq-notify 가 드릴 중 책임자만 + `[DRILL]` + 알람 억제. netsync flush 는 sheetlog-auto 를 `--force` 없이, 드릴 중 sheetlog·websummary 건너뜀. sheetlog-auto 드릴 중 SKIP. 드릴이 플래그 생성/삭제, 종료 때 DB 백업 뒤 드릴 런 `onlbit=0`, 단계 2 망 차단 미확인이면 중단(`--continue-online` 로 계속). 플래그 유효 = pid + /proc stat starttime. M1 끝 런은 rcterm 없고 phase ended/failed 일 때만(최대 120 s 대기 뒤 보류 + report 에 손 명령), M2 시작 하한 = 첫 주입 런, sqlite3 `.backup`, M3 정리 중 INT/TERM 무시 · 닫힌 런은 대기 전에 먼저 표시. docs/AUTONOMY-DRILL.md | autonomy-drill 190 x3 · daq-notify-queue 52 · netsync 46 · sheetlog-auto 22 · mailq-send 63 · chainwatch 131 · websummary 23. 리뷰 1 라운드 "고치면 승인"(M1 rcterm 덮어쓰기 · M2 자연 로테이션), 2 라운드 "고치면 승인"(M3 신호 중단), 3 라운드 승인 |

사고 1: drill-mode 첫 구현 시험이 `DRILL_FLAG` 미설정으로 운영 자리에 플래그를 몇 분 만들었다 지움(알림·DB 영향 0, 재발 방지 훅 추가).
배포: 운영 `config/notify.params` 에 `chain_tailfinish = 1` 추가(백업 `.bak-20261106-tailfinish`). `cd / && env -i` 로 tailfinish `--status`(4438 수집 중만) · `--dry-run`("대상 런 없음") · chainwatch `--status`(꼬리 마감 줄) · netsync `--status` · sheetlog-auto `--status` 정상. 드릴 `--dry-run` 정상, 플래그 없음.

**교훈.** ① 드릴 주입은 실제 사건과 구별되지 않아 메일·시트·DB 가 실제 사건처럼 처리된다 -- 드릴 모드 플래그로 한 곳에서 억제한다. ② 망 차단 단계는 "끊겼는지" 를 확인하고 아니면 중단해야 한다(이번엔 안 끊긴 채 주입 5 종이 진행). ③ 케이블 작업도 USB 보드를 건드린다 -- 수집 중 현장 작업은 감시자 hold 와 함께. ④ 비정상 종료 런의 꼬리는 사람이 `postrun --from/--to` 로 마감하던 것을 tailfinish 가 5 분 안에 맡는다(실물 첫 동작은 아직).

**남은 것.** 사용자 `sudo nmcli con down enp1s0` · 드릴을 실제 망 차단(nmcli, 케이블 금지)으로 재실행 · dataflow 이동 <-> websummary dst-build 경합(백로그) · rcterm.log 회전(백로그) · tailfinish 실물 첫 동작 확인(다음 비정상 종료 때) · 드릴 nmcli 자동 차단은 sudoers 필요라 미착수.

#### 11.228 ★★ 자율 복구 사슬 감사와 보강 — Claude·외부 망 없이 에러 복구·재수집·전원 재투입(PDU)·망 복귀 동기화 (사용자 지시 11-05 15:00 경, 코드 갈래 5 회째, 병렬 worktree 5 개)

정본: `/Data_ssd/LOG/harness/20261105_daq-status-inspector_autonomy-baseline.md` · `20261105_code-reviewer_autonomy-audit.md` · 구현 `20261105_code-engineer_{dataflow-pressure,usb-recover-power,watch-offline,supervisor-autonomy,autonomy-drill}.md`. 수치는 거기서.

**요청 (원문 요지).** ① "클로드 너 없이" DAQ 수집 중 에러가 나면 초기화하고 다시 받는 자동화가 잘 도는지, 최근 추가한 PDU 전원 재투입까지 제대로 되는지 점검·보완해 완전 자동화로 마침표 ② 이후 네트워크도 꺼질 것이므로 백업·기록 시트를 로컬로 돌리고 망이 복구되면 로컬 기록을 동기화하도록 ③ 점검 뒤 실제로 망을 끄고 에러 상황을 일으켜 복구·정상 수집을 시험 ④ "현재 용량 여유가 없으니 4431, 4432번 run 에 대해 작업" (아래 SSD 압박).

**감사 결과 (code-reviewer, 판정 '고치면 승인', 묶음 5).** 기존 시험은 pdu-power 71/71 · chainwatch-runchange 41/41 통과였다.

| 번호 | 핵심 발견 | 심각도 |
|---|---|---|
| S-1 | rcsupervisor 가 rcterm exit 1(설정 오류)을 exit 2 처럼 재시작 -> 런 번호 5 개 낭비 | ★★ |
| S-2 | 자동 복구를 5 번째 실패에서야 호출. USB 서명이 첫 실패부터 분명해도 런 4 개를 더 태움 (4424~4427, 4335~4339) | ★★ |
| S-3 | 재시작 뒤 DRAM 정렬(`is aligned` 8) 검사 없음 -> 미정렬 런이 24 h 돈다 (§11.208) | ★★★ |
| S-4 | 계수율 상한 검사 없음 (4423 은 41.7 kHz 포화 중에도 health OK) | ★★★ |
| S-5 | FATAL 뒤 return 2 로 감시자 종료 -- 재기동은 사람뿐 | ★★★ |
| U-1~U-7 | usb-recover 진단이 `/Data_ssd/LOG` 60 분만 봄(logrotate 가 실패 로그를 RAW_log 로 옮김) · 패턴에 `open falied` 없음 · 확인 런 실패 뒤 고아 daq/tcb 를 안 치움 · 시도당 usbreset 1 회 · 확인 런이 DRAM 미정렬도 합격 · 계수율 상한 없음 | ★★~★★★ |
| U-8 | **전원 재투입 경로 없음** -- 끝은 "사람이 현장에" + exit 2 | ★★★ |
| D-1 | chainwatch rate_low/high 가 `ar=`(누적 평균)을 읽음 (§11.227 의 4423 침묵 원인) | ★★★ |
| D-2·D-3 | 디스크 여유 검사 없음 · 감시자 FATAL 종료를 못 봄(tmux 가 있으면 gate on 이나 phase≠running 이라 판정 제외) | ★★★ |
| D-4 | chain_down 은 알리기만, postrun/dataflow 재기동 안 함 | ★★ |
| N-1~N-3·D-6 | SMTP 실패 시 큐 없이 버림 · throttle 이 보내기 전에 표시 · mailq-send 5 회(≈25 분) 실패 뒤 failed/ -> 망 단절 25 분이면 큐 소실 | ★★ |
| F-1·F-2 | dataflow keep_ssd=2 가 런 수 기준이라 6.8 kHz 런(1.7 T) 둘이 SSD 를 채움, min_free_gb 는 경고만 · one_pass 가 1->2->3 순차라 2 단계(경희대 백업)가 도는 동안 1 단계가 안 돈다 | ★★★ |
| F-3 | backup-khu rsync 에 `--timeout`·ServerAlive 없음 -> 망 끊기면 행(추정) | ★★★(추정) |
| F-4·F-5 | 망 장기 단절 시 /data 에 쌓임(31 T / 1.7 T/일 ≈ 18 일, 추정) · 부팅 실패 잔재 런(4324 4342 4389 4424 4425 4428)은 is_processed 영영 불통 | ★ |
| §6·§7 | 시트 넷은 이미 '로컬 정본 + 차분 동기화'(새 저널 불필요) 이나 망 없을 때 실패 메일이 매시 쏟아짐(§11.220 의 20 h 전례) · 망 복귀를 감지하는 것이 없음 | — |

**다섯 갈래 (각각 code-engineer -> code-reviewer 2~3 회전 뒤 승인, 머지 순서).**

| 갈래 | 머지 | 무엇 | 시험 (보고서 값) |
|---|---|---|---|
| auto-dataflow | 2532882 (18f4348 cc0b8ad 2ca5409 b44ceee) | **압박 모드**(/Data_ssd 여유 < min_free_gb 면 keep_ssd 보관 창 무시, 창 안 런은 옮기기 직전 여유를 다시 재 회복되면 해제) · 새 관문 `quiet_min`(최근 N 분 안 바뀐 런은 안 옮김 -- PRD 가 최종 이름으로 바로 쓰여 마지막 PRD 쓰는 도중에도 PRD==FADC 가 성립하므로) · **2 단계 분리**(`--follow` 에서 backup-khu 를 `flock -n -E 75 $LOCK2 … 9>&- &` 로 뒤에 띄워 백업 중에도 1·3 단계 진행, TERM 이 즉시 먹음) · 부팅 실패 잔재(FADC 2 개 미만) 이동 · backup-khu `ServerAliveInterval=30`·`--timeout=600`(대조 `-c` 는 timeout 없음) · backup-khu 자체 flock · example keep_ssd 2->1 | dataflow-merged 46/46 · dataflow-pressure 75/75 · backup-khu-timeout 18/18 |
| auto-recover | 2e2d05b (4f5a07b 31e1b2a 7a949c0) | usb-recover 강화 U-1~U-7·U-9: 런 번호로 로그 탐색(`/Data_ssd/LOG` -> RAW_log -> RAW_log.old*) · 패턴 확대(LIBUSB_ERROR_ 전부 · Fail to align · no module linked · open falied · dmesg descriptor read) · 시도마다 killdaq · 시도당 usbreset 2 회 · 확인 런 합격 = rc 0 · `is aligned` 8 · Fail 0 · USB 패턴 0 · 계수율 하한~상한(recover_max_rate 20000) · hook(`USBRECOVER_TEST_HOOK`). **전원 단계(U-8)**: killdaq -> state 기록(시도 전) -> `pdu-power.sh cycle --allow-supervisor` -> lsusb 3 종 최대 90 s -> `timeout 120 NOTICE_CODE_RUN.sh` -> usbreset 2 회 -> 10 s 더미 런 -> 확인 런(실패 시 usbreset + 확인 런 2 회 더). 복구 호출당 1 회, 6 h 에 2 회. `pdu-power.sh --allow-supervisor`(rcsupervisor 만 busy 에서 뺌) | usb-recover 100/100 · pdu-power 80/80 |
| auto-watch | a0f693f (15 커밋, 끝 34596ad) | chainwatch: D-1 `sr=` 기준(없으면 `ar=`) + rate_high 때 감시자 SIGUSR1(SigCgt 확인) · D-2 `disk_low`(/Data_ssd) · `mid_disk_low`(/data) · D-3 `supervisor_down` + 감시자 pane 재기동 · D-4 postrun/dataflow pane 재기동 · `chainwatch.hold` 멈춤 파일 · 부팅 이전에 끝난 감시자는 재기동 안 함(정전 뒤 자동 기동 방지). daq-notify: 실패 시 로컬 큐(`/Data_ssd/LOG/MAILQ`) 적재 · throttle 표식은 성공/적재 뒤. mailq-send: 두 큐 · rc 5(망)는 시도 수에 안 셈 · net=down 이면 안 보냄. send_mail.py rc 세분(4 인증 · 5 망 · 6 기타). sheetlog-auto: 실패 메일 같은 사유 1 회. **`scripts/netsync.sh`**(cron */5): dns·smtp 587·sheets 443·khu 도달성 -> net=up/down(down 은 연속 2 회) -> down 전환 `net_down` 1 통, down→up 때 mailq-send · sheetlog-auto --force · backup-sheetlog · reactor-power-log · websummary 를 밀어주고 `net_restored` 1 통. 시험 격리 hook (websummary.test 가 운영 daq-notify.log 에 안 닿게) | chainwatch-runchange 41/41 · chainwatch-autonomy 71/71 · chainwatch-pane-tmux 8/8 · mailq-send 63/63 · send-mail-rc 11/11 · daq-notify-queue 34/34 · netsync 36/36 · sheetlog-auto 16/16 · websummary 23/23 · backup-sheetlog 60/60 · reactor-power-log 17/17 · minerwatch 22/22 |
| auto-sup | 048a7f5 (b6704fe 231de78) | rcsupervisor(C++, RunControl.cc 비링크 유지): S-1 exit 1 은 재시작 없이 standby(config) · S-2 USB 서명이 첫 실패부터 보이면 한도 전에 recover(연쇄당 1 회) · S-3 `--boot-grace` 뒤 첫 phase=running heartbeat 에서 TCB `is aligned` 8·Fail 0 확인, 아니면 마감 + recover · S-4 `daqN= sr=` 최댓값 ≥ 30000 연속 3 회 -> TERM 마감 · `rate_high` · cooldown 600 s, 2 h 에 3 회면 standby(rate) · SIGUSR1 = 지금 런 정상 마감 · S-5 FATAL 뒤 종료하지 않고 **대기-재시도(standby)**: 60 분마다 재시도, 대기 상태는 `rcterm.hb.sup` 에 따로(마지막 런을 '수집 중' 으로 붙잡지 않음) · 새 알림 사건 `standby_retry`. 기존 옵션·params 호환, `--no-standby` 로 옛 동작 | rcsupervisor-autonomy 71/71 (2 회 연속), `./build.sh` 경고 0 |
| auto-drill | a82df5a (162ed05 b9ba030 0f65b88) | `scripts/autonomy-drill.sh --plan offline-full\|quick [--confirm-test-run] [--with-power] [--dry-run]`: 전제 -> 기준선 -> [사람] 망 차단 -> 로컬 큐 적재 -> daq TERM -> rcterm STOP(stale) -> postrun TERM(pane 재기동) -> 감시자 USR1 -> 전원 -> [사람] 망 복귀 -> report.md. 산출 `/Data_ssd/LOG/autonomy-drill/<시각>/`. 안전: 전제 실패면 주입 0 · hold 파일이 생기면 중단 · 전원 실물은 `--with-power` 에서만. `docs/AUTONOMY-DRILL.md` 신설 | autonomy-drill 126/126 |

**리뷰가 잡은 회귀 (각 보고서의 지적 요약).**
- 데이터 이동: backup-khu 대조(`rsync -c`) 중에는 keepalive 가 없어(리뷰어 재현) 첫 판의 대조 timeout 3600 이 거짓 중단을 낼 수 있음 -> 기본 0(끔). `--all` 이 1 단계가 옮기는 중인 런을 보내려던 것을 제외. backup-khu 자체 flock 추가.
- 전원 재투입: 계수율 창만 어긋난 확인 런 불합격(거짓 불합격)이 전원 단계를 부를 수 있었음 -> 불합격을 하드웨어성(rc≠0·DRAM·USB·산출 크기)과 계수율 창만(하한·상한·미기록)으로 나눠 전자만 전원 단계 허용. `--dry-run` 이 알림을 보낼 수 있었던 경로 차단. `recover_power_max` 가 정수가 아니면 fail-closed. recent_runs 가 확인 런 번호(999999)를 뺌.
- 감시: 첫 판 pane 재기동이 사전 입력이 있는 pane 에 명령을 덧붙일 수 있었음(`ran.txtecho` 꼴) -> 맨 프롬프트 검사 + `C-a C-k` 로 비운 뒤 입력, 진짜 tmux 시험(별도 서버) 8/8. 첫 판 send_mail.py 가 SMTPException(OSError 의 자식)을 OSError 보다 뒤에 두어 550 도 5 로 냄 -> 순서 수정(시험이 3/11 실패로 잡음). 3 라운드 회귀: 정전 뒤 부팅 이전에 끝난 감시자를 재기동할 수 있던 것 -> 부팅 시각(`/proc/stat btime`)보다 앞이면 알림만.
- 감시자: 대기 heartbeat 가 마지막 런을 '수집 중' 으로 붙잡던 것(dataflow is_acquiring 이 거짓이어야 함) -> `.sup` 별도 파일. SIGUSR1 이 rate 정지 횟수에 들어가던 것 · rate 재개 때 rateStops 를 비우던 것 · hardware 확인 런 실패 시 recover 3 연속 -> 모두 수정, 리뷰어 repro 를 새 바이너리로 확인.
- 드릴: 기다리는 중 hold 파일이 생겨도 주입하던 것 · 망 복귀 판정을 `--status` 로 하던 것(netsync.log 의 flush 줄로) · 시험 런 onlbit=0 명령 안내 누락.

**운영 사고 하나 (usb-recover 구현자).** websummary 시험 중 운영 `/Data/LOG/daq-notify.log` 에 가짜 줄 1 개(15:33, mail rc=2, 발송 없음)를 남겼다(기존 시험 구멍, §11.212 금지 3 과 같은 모양). 로그는 그대로 둠(891 줄). auto-watch 가 4fee86f·8c30022 로 websummary.test 를 격리했다.

**정책 결정 둘 (사용자 지시 "PDU 프로세스까지 제대로 되는지 … 완전 자동화" 에 근거, 보고 뒤 이의 없음).**
1. **보드 전원 재투입(PDU)을 usb-recover 가 자동으로 한다.** 2026-10-10 하네스 '하드웨어 권한' 줄("전원 재투입은 사용자 확인")을 2026-11-05 사용자 지시로 개정했다. 상한: 복구 호출당 1 회, 6 h 에 2 회(`/Data_ssd/LOG/usb-recover.power.state`), 하드웨어성 불합격이 있을 때만, 수집 중 오조작 거부(`pdu-power.sh` 안전 게이트) 유지. 켜는 키 `recover_power_cycle=1`.
2. **감시자는 FATAL 뒤 종료하지 않고 standby 로 무한 재시도.** 종료코드 의미는 보강(아래 §4.1·§10 보강 참조): rcterm exit 1 은 설정 오류라 재시작 없음(standby config) -- 기본값으로는 감시자 exit 2 가 더 나오지 않는다(`--no-standby` 일 때만 1·2).

**배포 (11-05 18:19~18:21, 운영 디렉터리).**

| 항목 | 결과 |
|---|---|
| `git pull --ff-only` | d40f8b2 -> a82df5a |
| `./build.sh` | 경고 0. rcsupervisor 130,864 B · rcterm 166,888 B |
| `config/notify.params` (백업 `.bak-20261105-autonomy`) | recover_max_try 2->3 · mail_expert_events 에 `supervisor_down disk_low mid_disk_low` 추가 · 새 키 블록: recover_max_rate 20000 · recover_power_cycle 1 · recover_power_max 2 · recover_power_window_h 6 · recover_power_state · recover_resets_per_try 2 · recover_notice_timeout 120 · recover_scan_runs 6 · recover_check_params(빈값) · on_disk_low/on_mid_disk_low mail · on_supervisor_down both · on_net_down/on_net_restored mail · on_standby_retry none · chain_min_free_gb 700 · chain_disk_alarm_gb 200 · chain_mid_min_free_gb 3000 · chain_mid_alarm_gb 500 · chain_rate_stop 1 · chain_sup_autorestart 1 · chain_sup_autorestart_daily 3 · chain_sup_restart_after_min 30 · chain_sup_standby_max_age 1800 · chain_autorestart 1 · chain_hold_file `/Data_ssd/LOG/chainwatch.hold` · mail_queue `/Data_ssd/LOG/MAILQ` |
| `config/dataflow.params` (백업 `.bak-20261105-autonomy`) | keep_ssd 2->1 |
| cron | `scripts/netsync.sh --install-cron` -> `*/5 netsync.sh` 추가 |
| `cd / && env -i` 확인 | chainwatch --status(디스크 두 줄 · 계수율 기준 sr · 감시자 '없음 (사람이 세웠다)' · 자동 재기동 표시) · netsync --status(상태 파일 없음, 첫 회차 전) · mailq-send --status · dataflow `--once --dry-run` 정상 · usb-recover 문법 OK |
| 드릴 `--plan offline-full --dry-run` | 계획 10 단계 출력, 전제 FAIL(수집 대기 중·감시자 없음) = 기대대로 주입 0 |

운영 디렉터리의 미커밋 site-local 변경 build.sh · src/OnlConsts.hh 는 그대로(충돌 없음).
감시자(rcsupervisor)는 수집 대기라 프로세스가 없어 다음 기동 때 새 바이너리가 쓰인다. 옛 dataflow(pid 90209, tmux daq:1.5)는 옛 inode 로 살아 있다 -- 새 코드로 다시 띄우는 것은 사용자 몫(아래).

**SSD 압박 사건 (사용자 지시 "4431, 4432번 run 에 대해 작업").** 15:0x /Data_ssd 100 %(여유 13 G) -- keep_ssd=2 가 런 수 기준이라 6.8 kHz 런 4431·4432(각 1.7 T)가 SSD 를 채웠다. 수집은 12:00 부터 대기라 별도 dataflow 인스턴스로 이동:
`scripts/dataflow.sh --params config/dataflow.params --once --stage 1 --keep-ssd 0` (pid 3517038, 15:03:50 시작, 로그 `/Data_ssd/LOG/dataflow-once-20261105.log`).
4431: 복사 15:03~16:25, 체크섬 대조 16:25~18:18, **18:18:25 완료(7201 파일, 체크섬 일치)**. 18:18:26 부터 4432(6866 파일, 약 1730 G) 이동 중. 18:23 /Data_ssd 3.7 T 중 1.8 T 사용, **여유 1.7 T**.
옛 dataflow(pid 90209, 옛 inode)는 2 단계에서 4431 RAW 를 경희대로 보내는 중(backup-khu 3542929 · rsync 3543133)이라 아직 세우지 않았다 -- 같은 런을 건드릴 수 있어 사용자가 정리한다.

**드릴 절차 (사용자 몫, `docs/AUTONOMY-DRILL.md`).**
1. 먼저 옛 dataflow 를 세우고 새 코드로 재기동(§11.135 순서: 셸 PID 에만 TERM -> 안 빠지면 그 자식 backup-khu·rsync 에 PID 로 TERM -> 마커 확인 -> tmux pane 에 평소 명령). 4431 경희대 백업이 끝났거나 중단돼도 되는 때.
2. 수집을 재기동(rcterm.params 가 `_all30_thr100_m2_p7off` 임을 확인) -> 감시자가 새 바이너리로 뜬 로그의 `autonomy :` 줄 · 첫 런 `DRAM check` 줄 확인 -> **시험 런**.
3. `scripts/autonomy-drill.sh --plan offline-full --dry-run` 로 계획·전제 확인. 전문가 목록에 사전 공지(드릴 동안 restart·stale·chain_down 메일이 큐에 쌓였다 망 복귀 때 나간다).
4. 콘솔에서 `setsid nohup scripts/autonomy-drill.sh --plan offline-full --confirm-test-run > /Data_ssd/LOG/autonomy-drill/console.log 2>&1 &`.
5. '망을 끊어라' 안내가 나오면 `sudo nmcli connection down enp0s31f6` (또는 벽 쪽 케이블). **★ `daq_gateway` 프로파일은 금지 -- enp3s0f0 에 묶여 있어 올리면 .71 이 충돌한다(§11.132).** 외부 출구는 enp0s31f6 한 개이고 저장소·PDU·HV·DAQ 소켓과 무관하다(기준선 B).
6. '되살려라' 안내가 나오면 `sudo nmcli connection up enp0s31f6`. 드릴이 netsync flush(netsync.log 의 sheetlog-auto --force rc= 줄)와 두 큐 0 으로 판정한다.
7. `/Data_ssd/LOG/autonomy-drill/<시각>/report.md` 읽기. 드릴이 만든 시험 런은 DB 백업 뒤 onlbit=0 으로(드릴이 명령을 찍어 준다, 드릴은 DB 무접촉). `--with-power`(전원 실물)는 사용자 승인 뒤에만. 실물 전원 단계는 한 번도 돌지 않았다 -- 대기 중 승인 뒤 `scripts/usb-recover.sh --force-power-cycle --no-notify` 1 회 권장(usb-recover 보고서).

**수집 중 수동 작업 때 자동 재기동을 멈추는 법.** `touch /Data_ssd/LOG/chainwatch.hold` (알림은 그대로, `--status` 에 ★), 끝나면 `rm`.

**남은 것 (리뷰 후속 · 열린 것).**
1. 사용자: 옛 dataflow 재기동 · 수집 재기동 뒤 드릴 · 4432 `Merged` 584 G 삭제 여부(재생 가능 캐시, §11.149) 결정.
2. 대기 중 새 알림 부작용: 배포 직후 /Data_ssd 가 200 GB 밑이었다면 첫 chainwatch 회차에 `disk_low` 알람+메일이 나갈 예정이었다(감사 §0, 실제 상황). 18:2x 현재 여유 1.7 T 라 문턱 위(회차 결과는 확인 못 함).
3. 리뷰 후속(막지 않음, 보고서에서): standby 900 s 창(`chain_sup_standby_max_age` 는 운영 값 1800) · hardware standby 에서 recover 0 으로 재개할 때 restart 메일 · `pendingRecov` · F-4 `backup_pending`(/data 부족 시 backup 대기 목록 -- 설계 메모뿐, 코드 없음) · 드릴 onlbit 범위 상한(hi) · badrun 만 있는 런은 경희대로 안 감 · `.sup` 형식과 chainwatch 가 읽는 형식이 합쳐진 뒤 실물과 맞는지 확인(watch 보고서는 픽스처로 만들었다고 적음).
4. 정책 밖: standby 가 길면 `standby_retry` 가 시간당 1 통 -- 기본 `on_standby_retry=none` 이라 로그만.
5. 실 시스템에서 확인 못 한 것: 감시자 새 바이너리의 실하드웨어 동작, usb-recover 전원 단계 실물, netsync 첫 cron 회차 결과, 드릴 전체.
6. GitHub push 는 origin/main 에 이미 올라가 있다(a82df5a). 이 기록 커밋 push 는 자격증명 만료 시 사용자가 한다.

**이어서 (21:5x~22:2x) — 12:00 예약 정지 뒤 수집 10 시간 공백 · run 4433 재기동 · chainwatch 가 사람이 세운 감시자도 되살리게 (`chain_sup_restart_manual`, 코드 갈래 6 회째).** 정본 `/Data_ssd/LOG/harness/20261105_code-reviewer_chainwatch-manual-restart.md`. 수치는 거기서.

사용자 21:5x 원문: "daq가 멈춘상태잖아 왜 자동으로 시작안해? 자동화 스크립트 배포하고 돌린다고 했잖아 1시간은 훨씬 지났는데 왜 안도는거야? 이런 일이생기면 안된다고".

| 항목 | 실측 |
|---|---|
| 원인 | 11-05 12:00:11 사용자 예약 지시("12시에 중단", §11.227 마지막 단락)로 감시자가 `stop requested` -> `cycle 2 finished : exit=code 0` -> `rcsupervisor stop` 으로 정상 종료. §11.228 로 배포된 chainwatch 는 사람이 세운 감시자('rcsupervisor stop'·'stop requested')를 일부러 되살리지 않는 설계(`--status` "감시자 : 없음 (사람이 세웠다)")라 12:00~21:54 약 9 h 54 m 수집 공백. 오케스트레이터가 §11.228 보고에서 "수집 재기동은 사용자 결정"으로 넘긴 것도 잘못 |
| 재기동 | 21:54:55 tmux daq pane %2 에서 `install/bin/rcsupervisor --params config/rcsupervisor.params -- --desc '<rundesc.txt>'`. 사전 확인: lsusb 3 종 · 고아 0 · 포트 7809/7814/7815 비어 있음 · 4432 마감 로그 LIBUSB/TIMEOUT/OVERFLOW 0·0·0 -> usbreset 불필요 |
| run 4433 | rcterm pid 1121556 (감시자 1121555). 새 감시자 첫 기동 로그 `autonomy : standby=on(retry 60.0 min) early-recover=on dram-check=on(8) max-rate=30000 Hz x3/30s cooldown=600 s rate-stops 3/7200 s` · 21:59:55 `[SUP] DRAM check run=4433 : is aligned 8 / 8, Fail to align 0` (새 S-3 검사의 첫 실물 동작) · TCB `is aligned` 8 / Fail 0 · USB 오류 0·0·0 · MTHRF 4 · MTHRSM 2 · TSWF/TSWSM 0 1 0 0 · `/Data_ssd/CONFIG/004433.config` 와 `_all30_thr100_m2_p7off.config` cmp 동일 · DB config 같은 파일 · 계수율 daqtime 48 s FADC sr 6622 / ar 6497, 300 s sr 6522 / ar 6531 Hz, 762 s ar 6535 · postrun 따라붙음 PRD 11/12 (22:0x) |
| 자동 메일 | chainwatch 22:00:02 런 교체 4432 -> 4433 `resumed` (간격 35695 초) -> daq-notify mail rc=0 (both). 이 단락 때문에 따로 메일은 보내지 않음 |
| 4432 이동 | one-shot dataflow(pid 3517038) 21:55:06 `run 004432 : 완료 (6866 파일, 체크섬 대조함)`, 부속 4 개. /Data_ssd 여유 3,458 GB. 옛 dataflow(pid 90209) + backup-khu(3542929, 4431 RAW -> khu, .backup_done 없음)는 아직 돈다 |

**코드 (work-web, code-reviewer 2 라운드).**
- 5feab39 `feat: chainwatch can restart a supervisor a person stopped (chain_sup_restart_manual)` : 키 `chain_sup_restart_manual`(기본 0). 1 이면 'stop requested'/'rcsupervisor stop' 으로 끝난 감시자를 SUPKIND=manual 로 돌려 `sup_autorestart` 가 멈춤 파일 없을 때 `chain_sup_restart_after_min`(운영 30 분) 뒤 supervisor pane 에서 다시 띄운다. 기존 상한(부팅 전 종료 제외 · 시간당 1 · 하루 3 · 고아 · rcterm.params · pane idle)은 그대로. supervisor_down 사건 없음(로그는 사유 바뀔 때만, state `manual_restart_msg`), `--status` 줄 갱신, notify.params.example 설명.
- 1 라운드 "고치면 승인" : ① 필수 -- 감시자를 TERM 하는 손 작업·드릴 8 단계가 hold 를 안 써 복구(usbreset -> NOTICE -> PDU -> 확인 런, 11-03 23 분 · 11-01 24 분) 도중 감시자가 끼어들 수 있음 ② 판정 창이 세션 경계를 넘음(앞 세션 stop 이 새 세션 FATAL 을 가림) + 하루 상한에 조용히 멎음 ③ max-cycles · dry-run 종료도 되살아남 ④ 시험 빈칸.
- 0fe6e4f `fix: scope manual-stop judgement to the last supervisor session, alert on daily cap, hold file in drill power step` : 판정 창을 마지막 'rcsupervisor start' 뒤 5 줄로(awk) · 'max cycles reached' · 'dry-run: stopping' 은 manual 제외 · 하루 상한이면 supervisor_down 1 통(재알림 60 분) · 드릴 `--with-power` 8 단계가 TERM 전 자기 표식(`autonomy-drill pid=`) hold 를 만들고 usb-recover 뒤 · cleanup 에서 지우며 `hold_new` 는 자기 표식 제외 · 스킬 daq-incident-playbook / veto-threshold-change / rene-daq-orchestrator + CLAUDE.md §10 에 "감시자 TERM 하는 손 작업은 먼저 touch hold, 재기동 뒤 rm; 세워 둘 땐 hold 를 남김" 규칙. 시험 chainwatch-autonomy 90/90 · runchange 41/41 · pane-tmux 8/8 · autonomy-drill 129/129.
- 2 라운드 **승인**. push origin/main a82df5a..0fe6e4f. 운영 `git pull --ff-only` -> 0fe6e4f. 운영 `config/notify.params`(백업 `.bak-20261105-manual`)에 `chain_sup_restart_manual = 1` 추가. `cd / && env -i` 로 `chainwatch.sh --status` 정상(감시자 살아 있음).

**정책 (사용자 지시, 영구) : 수집은 언제나 돌아야 한다.** 사람이 TERM 으로 세운 감시자도 chainwatch 가 30 분 뒤 다시 띄운다. 세워 두려면 `touch /Data_ssd/LOG/chainwatch.hold`. 앞으로 "런 정지" 지시만 있으면 오케스트레이터는 hold 를 남기고 "hold 를 지우면 30 분 뒤 자동 재개" 라고 보고한다. `--max-cycles` / `--dry-run` 종료(시험 런)는 되살리지 않는다.

**교훈.** ① "사람이 세운 것은 안 건드린다" 는 안전장치가 "수집은 늘 돌아야 한다" 와 충돌했고 사용자는 후자를 택했다. ② 오케스트레이터가 재기동을 사용자 결정으로 미룬 것이 공백을 9 h 54 m 로 늘렸다 -- 재기동 여부를 묻지 말고 hold 가 없으면 띄울 것.

**남은 것.** 리뷰 참고 ⓐⓑⓒ(§6 백로그) · manual 재기동 경로의 실물 동작은 수집 중이라 시험 못 했다(다음에 사람이 세우고 hold 없이 30 분 두면 확인됨) · 드릴 전체 · 전원 단계 실물 · 옛 dataflow 재기동(`! kill -TERM 90209 3542929` 하면 chainwatch D-4 가 5 분 안에 새 코드로 dataflow pane 을 되살린다, 시간당 1 회 상한).

**이어서 (22:1x~22:33) — 옛 dataflow 정지 · 고아 rsync 가 잠금을 물려받아 자동 재기동이 한 번 빠짐 · 22:33 새 dataflow.** 사용자가 22:1x `kill -TERM 90209 3542929` 로 옛 dataflow·backup-khu 를 세웠고, chainwatch 가 22:20:01 에 D-4 로 dataflow 를 pane(%4) 에 다시 띄웠으나 즉시 "이미 실행 중이다 (/tmp/.dataflow.1001.lock). 종료" 로 빠졌다. 원인: 옛 backup-khu 가 띄운 rsync(pid 883700, `/data/RAW/004431/PRD/ -> khu`, 파이프 tail 883701 · sed 883702)가 부모가 죽은 뒤 고아로 돌며 **옛 dataflow 의 flock fd 9 를 물려받아 쥐고 있었다** (`/proc/883700/fd/9 -> /tmp/.dataflow.1001.lock`, `fuser -v` 로 확인). 옛 코드(a82df5a 이전)는 2 단계 자식에게 잠금 fd 를 닫지 않았고 새 코드는 `9>&-` 로 닫는다(§11.228 auto-dataflow). PRD 560 GB · 15.7 MB/s 라 혼자 끝나려면 ~06 시. 사용자가 22:32 `kill -TERM 883700 883701 883702` -> 잠금 해제 -> 오케스트레이터 대기 스크립트가 22:33:00 pane %4 에 `scripts/dataflow.sh --params config/dataflow.params --follow` 를 쳐 새 dataflow(pid 1454382, 새 inode · 압박 모드 · 2 단계 분리) 기동, 곧바로 부팅 실패 잔재 런 4425 · 4428 백업(F-5 동작 확인). 22:33 chainwatch --status: postrun · dataflow 살아 있음, /Data_ssd 여유 3416 GB. run 4433 sub 38, 6.45 kHz, USB 0·0·0, PRD 36, 감시자 health OK x3. chainwatch 의 dataflow 자동 재기동 자체(22:20)는 실물에서 처음 동작 확인됨(잠금 때문에 결과만 못 냈을 뿐). 4431 PRD 경희대 전송은 `.rsync-partial` 에서 새 backup-khu 가 이어간다(마커 없음). **교훈:** 옛 판 dataflow 를 세울 때는 `fuser /tmp/.dataflow.1001.lock` 로 잠금 보유자(고아 rsync)까지 확인할 것; chainwatch 자동 재기동은 시간당 1 회라 잠금에 막히면 다음 회차는 1 시간 뒤다.

#### 11.225 ★★ 사이트 정전으로 PC·저장소 서버 다운 11-01 14:49 → 11-02 00:02 재부팅 (★ 원인 확정 : 비가 와 멀티탭에 달팽이가 들어가고 물방울이 튀어 쇼트, 사용자 현장 확인) · run 4416 마감 · TCB 응답 없음으로 대기 (사용자 질문 "컴퓨터가 꺼졌는데 왜, 언제" → "1번부터 5번까지 전부 대응", 11-02 00:0x ~ 00:3x)

정본: `/Data_ssd/LOG/harness/20261102_daq-incident-responder_power-loss.md`. 수치는 거기서.

**언제 · 왜 (오케스트레이터 실측).** PC 가 **2026-11-01 14:49:33~34 KST** 에 비정상 종료했고, 재부팅은 **11-02 00:02:07** (약 9 h 13 m 다운).
**★ 원인 확정 (사용자 현장 확인, 11-02 01:0x) : 비가 왔고 멀티탭(전원 분배기)에 달팽이가 들어간 데다 물방울까지 튀어 쇼트가 나 전원이 끊겼다.** 아래의 "정전 추정" 은 이것으로 닫힌다 — 사이트 전체 정전이 아니라 **그 멀티탭에 물린 장비(DAQ PC · 저장소 서버 · 크레이트 · HV 크레이트)가 함께 꺼진 것**이다 (연결 범위는 사용자 확인 그대로, 다른 장비는 미확인).
대책(사용자 결정 사항) : 멀티탭을 방수형·밀폐 위치로 옮기거나 케이스에 넣고, 컨테이너 텐트의 비 들이침 경로를 막을 것. UPS 는 쇼트로 차단된 뒤에도 하류 장비를 버티게 해 줄 뿐 멀티탭 쇼트 자체는 못 막는다.

| 근거 | 실측 |
|---|---|
| `last -x` | shutdown 기록 없음, 10-29 부터의 원격 세션이 `crash` |
| heartbeat | `/Data/LOG/rcterm.hb` 0 바이트 (14:49:28) -- 쓰는 도중 끊겨 빈 파일로 남음 |
| 로그 | rcterm.log 마지막 14:49:09, FADCDAQ_004416.log 마지막 STAT 14:49:31, `FADC_004416.root.00800` 14:49:33.79 에 6,205,440 B 로 잘림 |
| 부팅 dmesg | nvme1n1p2/p3/p5 · md126p1 XFS `Starting recovery`, nvme0n1 ext4 `recovery complete` |
| 배제 | MCE · thermal 기록 없음. 감시자 마지막 `health OK` 14:39:02 (run 4416 sub 789). cron reactor-power 14:47:09 가 마지막 정상 회차. chainwatch 는 다운 전 chain_down 없음 (= /scratch 정상이었음) |
| 못 본 것 | journal 이 휘발성(`/var/log/journal` 없음)이라 이전 부팅 로그가 없고, `/var/log/messages` 는 root 전용이라 못 읽음 |

**부팅 뒤 상태 (00:0x ~ 00:3x).**
- 저장소 서버 10.0.0.10 : IPv4 ARP 무응답, IPv6 링크로컬 `fe80::6d1:5790:50e6:201c` 로 rpcbind 111 · nfs 2049 열림, `showmount` `/data *`. ssh 22/7777 은 IPv6 에 없음. 서버도 재부팅돼 ens6f1 IPv4 프로파일이 안 올라온 §11.220 · §11.133 과 같은 모양 (추정, 서버 재부팅 시각은 확인 못 함). `/scratch` 미마운트.
- HV 망 USB 랜 `enp0s20f0u1u4` carrier 1 이나 NM "프로파일 1" 비활성 · interface-name 비어 있음 (§11.220 처방 미적용) -> PDU 192.168.0.3 · SY4527 192.168.0.39 접속 불가. 00:3x 에도 그대로.
- 보드 3 종 lsusb 정상 열거 (부팅 때 재열거).

**run 4416 마감 (대응자).**

| | 개수 | 범위 |
|---|---|---|
| FADC (최상위) | 800 | 00000~00799 |
| SADC (최상위) | 800 | 00000~00799 |
| Merged | 797 | 00000~00796 |
| PRD | 797 | 00000~00796 |
| badrun/ | FADC·SADC 00800 | 6,205,440 B · 942,080 B, 둘 다 ROOT `no keys recovered` Zombie |

- `badrun.sh --scan --run 4416` 판정 : 00800 격리 대상(truncated_tail), 00797·00798 gap, 00799 는 다음 SADC(00800)가 죽어 blocked (ROOT 로는 열림). 00:14:53 에 00800 짝을 `badrun/` 으로 격리 (README 작성), 목록 632 런, `docs/BADRUNS.md` 재생성.
- DB 4416 (백업 `/Data_ssd/LOG/harness/runcatalog.db.bak-20261102-before-4416`) : 전에는 stime · etime · onlbit · nfadc 등 전부 NULL -> 후 stime 2026-11-01 01:29:14 · etime 14:49:33 · onlbit 1 · nfadc 21,591,920 / tfadc 48017.5 · nsadc 21,591,232 / tsadc 48016.5 (449.7 Hz, FADCDAQ/SADCDAQ 마지막 STAT) · runlog `aborted by power loss …`. 13 h 20 m 분 자료 보존. onlbit 1 이라 FADC==PRD 가 되면 sheetlog 가 자동 등재한다.
- PRD 꼬리 00797~00799 는 `/scratch` 미마운트라 미룸 (postrun 로그 루트가 `/scratch/DAQ_LOG`). 마운트 뒤 :
```
scripts/postrun.sh 4416 --from 797 --to 799 --heartbeat /dev/null --rawroot /Data_ssd/RAW --log-fallback /scratch/LOG
scripts/runcheck.sh --run 4416          # FADC 800 = Merged 800 = PRD 800 확인
```
  00799 가 blocked 로 실패하면 §11.136 방법 (격리된 SADC 00800 을 cp 로 임시 복귀 -> 00798 carry 로 merge -> production -> 임시본 삭제). 단 00800 SADC 자체가 Zombie 라 앞부분도 못 읽을 수 있고, 그러면 부분 Merged 에서 PRD (§11.64).

**보드 재초기화 -- 불합격, 멈춘 자리.**

| 단계 | 결과 |
|---|---|
| 고아 확인 (`pgrep -x`) | 0, 포트 7809/7814/7815 비어 있음 |
| NOTICE_CODE_RUN.sh #1 (00:15:11) | 120 s 시간초과 rc 124, 첫 `Processing sadc_.C` 직후부터 `USB3TCBRead/Write … error = -7` (LIBUSB_ERROR_TIMEOUT) 119 줄 |
| usbreset #1 (00:17:33) | rc 0 (NOTICE 장치 3 개 리셋) |
| NOTICE_CODE_RUN.sh #2 (00:17:45) | 60 s 시간초과 rc 124, 같은 오류 59 줄 -> **중단** |
| usbreset #2 · 확인 런 · 감시자 | 하지 않음 (단계 실패 시 진행 금지) |

§11.119 와 같은 모양이다 -- TCB 보드 안이 멈췄고 usbreset 로 안 풀린다 (추정, 전원 재투입으로 풀릴지는 아직 확인 못 함). 로그 `/Data_ssd/LOG/harness/notice-20261102-001511.log` · `notice-20261102-001745.log` · `usbreset-20261102-001733.log`. 곁들여 dmesg 에 USB 랜 어댑터 2-1.4 가 00:16:55 · 00:17:16 에 disconnect/재연결 -- 사용자가 HV 망 작업 중인 것으로 보인다 (추정). **수집은 대기 상태**, `config/rcterm.params` = `_all30_thr100_m6` (확인).

**교훈**
1. 정전에는 PC · 저장소 서버 · 보드 크레이트 · HV 가 한꺼번에 간다. 되살아나는 순서와 방식이 각각 달라 PC 가 켜졌다고 수집을 띄우면 안 된다 (§10).
2. journal 이 휘발성이라 비정상 종료 직전 시스템 로그가 없다 -- 원인은 간접 근거 (`last -x`, 0 바이트 heartbeat, XFS recovery, 파일 잘림 시각) 로만 추정한다. `Storage=persistent` 검토는 §6 백로그.
3. 전원 상실 뒤 heartbeat 는 0 바이트로 남고, 런 DB 행(stime/etime/nfadc)은 NULL 이다 -- 손으로 채워야 시트 자동 등재가 돈다.

**남은 것 (사용자 몫 포함, 순서대로).**
1. 현장 정전 확인 (사이트 · 한전 · UPS 유무).
2. 저장소 서버 ens6f1 IPv4 복구 -> `sudo mount /scratch` (§11.220) -> 위 PRD 꼬리 명령.
3. HV 망 프로파일 (root) : `nmcli connection up "프로파일 1" ifname enp0s20f0u1u4` + `nmcli connection modify "프로파일 1" connection.interface-name enp0s20f0u1u4`.
4. 보드 전원 재투입 : `scripts/pdu-power.sh cycle` (TCB 먼저, 30 s 뒤 FADC · SADC; 수집 중이 아니라 --force 불필요) 또는 현장 크레이트 전원 -> NOTICE_CODE_RUN.sh 1 회 -> usbreset 연속 2 회 -> 10 s 더미 런 -> 확인 런 `--no-db --run 999999` (`is aligned` 8 · LIBUSB 0 · ~450 Hz) -> `scripts/daq-tmux.sh --start` (§11.224 순서).
5. HV(SY4527) 가 정전 뒤 켜져 있는지 확인 -- 꺼져 있으면 확인 런이 0 Hz (§11.131).
6. postrun 재기동 (`/scratch` 마운트 뒤, tmux daq:1.3).
7. 정전이 맞다면 UPS 도입 검토.
8. 이 사건의 기록 페이지(아티팩트) 갱신은 복구가 끝난 뒤 한 번에.

**이어서 (00:2x~00:56) -- 복구 경과 (run 4416 완결 · 보드 재초기화 · run 4417 수집 재개).** 정본 같은 보고서의 두 '이어서' 절. 수치는 거기서.

| 시각 (11-02) | 단계 | 결과 |
|---|---|---|
| 00:25:44 | HV 망 USB 랜 `enp0s20f0u1u4` (usb 2-1.4 r8152) 재열거 | NM "프로파일 1" 자동 활성화, DHCP 192.168.0.149 (사용자가 어댑터를 다시 꽂은 것으로 추정). PDU · SY4527 ping 회복 |
| (root 작업) | `nmcli connection modify "프로파일 1" connection.interface-name enp0s20f0u1u4` | 재발 방지 적용 (§11.220 처방) |
| 00:29 | `/scratch` IPv6 임시 마운트 (10.0.0.10 IPv4 는 여전히 무응답) | `mount -t nfs -o vers=4.2 '[fe80::6d1:5790:50e6:201c%enp3s0f1]:/data' /scratch` -> 140T, 44T 사용, 89T 여유. ★ 임시 |
| 00:30:38~51 | run 4416 PRD 꼬리 `postrun.sh 4416 --from 797 --to 799 --heartbeat /dev/null --rawroot /Data_ssd/RAW --log-fallback /scratch/LOG` | merge 3 / 실패 0 (10 초). **FADC 800 = SADC 800 = Merged 800 = PRD 800 완결**, badrun 2 (00800 짝). 00799 는 blocked 예측과 달리 그대로 merge 됨. 로그 `/Data_ssd/LOG/harness/20261102_postrun-4416-tail.log`, runcheck 완결 |
| 00:37:49~00:38:33 | 보드 PDU 전원 재투입 (사용자 승인 "예, PDU 로 지금", HV "켜져 있다" 확인) | off 1 2 3 -> TCB(ch2) on -> 30 s -> FADC(ch1)·SADC(ch3) on, 되읽기 1:1 2:1 3:1, lsusb 3 종 |
| 00:39 | `NOTICE_CODE_RUN.sh` 1 회 | rc 0, 7 s, 오류 0. FADC ped 3690~3717 |
| 00:39:12~00:43:14 | usbreset 연속 2 회 -> 확인 런 1 -> usbreset 1 회 더 | 확인 런 1 : DRAM **8/8 정렬 실패**, 0 사건. usbreset 세 번째 뒤 확인 런 2 : **is aligned 8 / Fail 0** (DRAM 은 usbreset 3 회째에 맞음 -- §11.224 와 같은 모양, 다섯 번째 재현) |
| 00:43:19~00:46:46 | 확인 런 2 | DRAM 8/8, USB 오류 0, 그러나 **FADC 0 · SADC 0 사건**. TCB 로그는 4416 과 링크·트리거 조건·pedestal 이 같다 (아날로그 입력 없음) |
| (사용자) | GECO 로 SY4527 **채널 출력 ON** ("HV 채널 다 켰어") | 전원 재투입·NOTICE 는 다시 하지 않음 |
| 00:50:50~00:54:07 | 확인 런 3 | exit 0 · aligned 8 / Fail 0 · LIBUSB·TIMEOUT·OVERFLOW 0 · FADC 81,876 / 180.4 s = **453.9 Hz** · SADC 81,600 / 179.8 s = **454.0 Hz** |
| 00:54:18 | `scripts/daq-tmux.sh --start` (tty 없음, `open terminal failed` 는 실패 아님) | rcsupervisor pid 90208, **run 4417** 시작 |

0 사건의 원인은 **SY4527 채널 출력 OFF** 로 확정 -- 사용자는 "HV 켜져 있음" 이라 했으나 크레이트 전원만이 켜진 것이었고(정전 뒤 크레이트가 채널 OFF 로 올라온 것으로 추정), 채널을 켜자 같은 보드 상태로 454 Hz 가 나왔다.

**run 4417 검증 (실측).**

| 항목 | 결과 |
|---|---|
| SADCT THR 30 ch | 100 x 30 (config · registered 모두) |
| FADC THR | 100 x 4 |
| TCB 트리거 | MTHRF 4 · MTHRSM 6 · TSWF/TSWSM 0 1 0 0 (config · register) |
| 링크 · DRAM | FADCT[mid=3] found @ 3 · SADCT[mid=65] found @ 4 · is aligned 8 / Fail 0 (delay 5 4 4 4 3 3 3 3) |
| `THR :` 줄 | TCB_004416.log 와 동일 |
| CONFIG/004417.config 대 `_all30_thr100_m6.config` | 비주석 diff 없음 |
| DB config | `...pidfix_all30_thr100_m6.config` |
| notify | rcsupervisor.log 00:54:18 `notify=... recover=...` 켜짐 |
| 계수율 (00:55~00:56) | FADC ar 456.4 -> 455.3 Hz · SADC 455.8 -> 454.8 Hz (4416 첫 88 s 447.2 와 같은 크기) |
| USB 오류 (daqtime 44~89 s) | TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| pane · 감시 | tmux `daq` 5 pane 살아 있음 (rcmon 90210 · supervisor · postrun --follow 90211 · work space · dataflow --follow 90209), chainwatch 운용 중 카운터 0. DISPLAY :1 에 `tmux attach -t daq` 창 (사용자 요청) |

**수집 공백** 11-01 14:49:33 ~ 11-02 00:54:18 (약 10 h 05 m). run 4416 은 13 h 20 m 분 자료 보존. 다음 로테이션 **11-03 00:54:18**.

**교훈 (추가)**
1. 정전 뒤 SY4527 은 크레이트가 켜져 있어도 채널 출력이 OFF 로 올라온다 -- 확인 런이 0 Hz 면 보드를 더 파기 전에 GECO 채널 출력부터 (§11.131 의 재확인).
2. 전원 재투입 뒤 DRAM 은 `usbreset` 을 맞을 때까지 건다 -- 이번엔 3 회째에 맞았다. 확인 런 TCB 로그의 `is aligned` 8 줄을 세는 것을 빼먹지 말 것.
3. HV 망 USB 랜 어댑터는 다시 꽂으면 DHCP 로 붙는다. interface-name 고정이 이제 적용돼 10G 포트로 새지 않는다.
4. 저장소 서버 IPv4 가 안 잡혀도 IPv6 링크로컬 임시 마운트로 후처리를 이어갈 수 있다 (§11.220 선례 재사용).

**남은 것.**
1. ~~저장소 서버 콘솔 `nmcli con up ens6f1` 로 10.0.0.10 IPv4 복구 -> 정식 마운트~~ **✅ 01:4x~02:0x 사용자가 해결.** ★ 서버 쪽 진짜 원인 : **서버에 10.0.0.11 로 설정된 이더넷 프로파일이 살아 있었다** — 이 PC 의 주소와 충돌해 10.0.0.10 이 IPv4 로 안 잡혔던 것. 예전에 지운 설정인데 정전으로 모든 전원이 내려갔다 올라오며 되살아난 것으로 보인다(사용자 추정). 그 프로파일을 지우자 바로 통신됐고, 사용자가 임시 IPv6 마운트를 풀고 fstab 로 정식 마운트했다. 02:03 실측 : `10.0.0.10:/data` nfs4.2 hard 마운트, 140T/44T, ping 0.31 ms, `ssh store` 정상, 서버 `uptime -s` **2026-11-01 14:56:16**(= 정전 뒤 재부팅 확정, PC 다운 7 분 뒤), 서버 `ip -br addr` 에 ens6f1 10.0.0.10 만. postrun · dataflow · rcsupervisor 모두 살아 있음(chainwatch gate on, 카운터 0), run 4417 sub 68 · PRD 66/69 · 453 Hz. **★ 사용자 지침(영구) : 다음에 또 `/scratch` NFS 가 안 붙으면 "서버의 10.0.0.11 이더넷 설정을 지워 달라" 고 요청할 것** (§10 · 메모리 `storage-link-duplicate-ip.md`).
2. run 4417 첫 PRD 확인 (`/Data_ssd/RAW/004417/PRD/`, 00:58~59 이후) · USB 오류 3 분 이상 재확인 (`grep -cE 'LIBUSB|TIMEOUT|OVERFLOW' /Data_ssd/LOG/{TCB,FADCDAQ,SADCDAQ}_004417.log`).
3. chainwatch 의 `resumed` 메일 (전문가 목록 + 책임자, 자동) 도착 확인 -- 4416 이 정전으로 끝나 간격이 크다.
4. veto-check / daqerr-watch 는 걸지 않았다 (필요하면 사용자 결정).
5. journald `Storage=persistent` 검토 (§6 백로그) · UPS 도입 검토 · 현장 정전 확인.
6. 4416 시트 자동 등재 확인 (FADC == PRD 가 됐으므로 다음 07분 회차).
7. GitHub push 는 자격증명 만료 시 사용자가 한다.

#### 11.227 ★★ SADC multiplicity(MTHRSM) 6 → 4 → 2 → 4 : run 4419(m2)가 판 7 빛샘으로 108 kHz 폭주해 15 초 만에 중단, run 4420(`_m4`)으로 재개 (사용자 지시, 11-02 13:2x ~ 13:4x)

정본: `/Data_ssd/LOG/harness/20261102_threshold-change-operator_m4.md` (검증 표 · 변천 · 되돌리기). 수치는 거기서.

사용자 순서 : "현재 run 정지하고 SADC multiplicity 4 로 재시작" -> run 4418 이 978 Hz 로 뜨자 "rate 가 기대보다 낮네, 2 로" -> run 4419(m2) 폭주로 중단 -> "4 로 재시작" -> run 4420.
바뀐 것은 TCB MTHRSM 한 줄뿐이다 (SADCT THR 100x30 · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · FADC THR 100x4 그대로). 새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m4.config` · `_m2.config` (각각 `_m6` 사본에서 MTHRSM 한 줄, 옛 파일 무수정).

| run | 시각 | 설정 | 결과 |
|---|---|---|---|
| 4417 | 00:54:30 ~ 13:22:30 (12 h 28 m) | `_m6` | 감시자 TERM, exit 0, nfadc 20,349,016 / 44,879.8 s = 453.4 Hz, onlbit 1, PRD 748/748 완결 |
| 4418 | 13:23:23 ~ 13:27:14 (3 m 51 s) | `_m4` | MTHRSM 4/4 · aligned 8 · USB 0 · ar 978 Hz (4417 의 2.16 배), onlbit 1, PRD 4/4. runlog "MTHRSM 4 test …" |
| 4419 | 13:27:40 ~ 13:28:17 (FADC daqtime 14.8 s) | `_m2` | ★ FADC ~109 kHz · SADC ~107 kHz (30 kHz 알람선 위) -> 작업자가 감시자 TERM, exit 0. 마감 FADC TIMEOUT 1 건. onlbit 1 그대로, runlog "… not physics", PRD 1/1 |
| 4420 | 13:38:05 ~ (24 h, 다음 교체 11-03 13:38:05) | `_m4` | MTHRSM 4/4 · THR 100x30 · aligned 8 / Fail 0 · USB 0 (197 s) · CONFIG/004420.config 동일 · DB config `…_m4.config` · FADC 961.7 · SADC 961.9 Hz |

설정 변천 : `_m6` (4416~4417) -> `_m4` (4418, 시험) -> `_m2` (4419, 15 초 중단) -> `_m4` (4420~). rcterm.params 백업 `.bak-20261102a`(=m6) · `b`(=m4) · `c-m2`(=m2). 되돌리려면 `cp -p config/rcterm.params.bak-20261102a config/rcterm.params` 뒤 감시자 TERM·재기동.

**★ 4419 폭주 원인 = 빈 트리거가 아니라 판 7 빛샘.** PRD 서브런 0 (690,661 사건) : n_bit 0 은 0 건, n=2 가 91.7 %, 그중 93.2 %(590,522 건 = 전체의 85 %)가 ch12 PMT12 + ch13 PMT33 짝(실제 판 7).
13:28 은 낮이고 §11.226 의 판 7 낮 빛샘과 같은 자리다 (원인은 추정). MTHRSM 2 는 판 하나의 두 PMT 만으로 트리거되므로 낮 빛샘이 그대로 트리거율이 된다. 4418 의 978 Hz 에도 낮 몫이 있을 수 있다 (추정, 밤 대조 없음).
**교훈** : ① MTHRSM 2 는 판 7 차광 전·낮에는 쓰지 말 것 (109 kHz). 기대 계수율이 낮다고 multiplicity 를 내리기 전에 빛샘 판을 먼저 볼 것. ② 폭주 마감의 FADC TIMEOUT 1 건은 usbreset **1 회 + 확인 런**(aligned 8, USB 0, 961 Hz)으로 다음 부팅 OVERFLOW 없이 합격했다 — §11.223 의 처방이 확인됐다.
**남은 것** : 4418 · 4419 의 시트 제외 여부 (onlbit 1, 사용자 결정 대기) · 판 7 PMT33 차광 (§11.226) · 4420 의 PRD 확인.

**이어서 (14:4x) — THR 200 · MTHRSM 2 : run 4421.** 정본 `/Data_ssd/LOG/harness/20261102_threshold-change-operator_thr200_m2.md`. 사용자 지시 14:40 "rate가 기대치보다 낮네 multiplicity 2로 바꾸고 문턱값을 100에서 200으로 바꿔서 돌려보자".
새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr200_m2.config` = `_all30_thr100_m4` 사본, 비주석 diff 는 MTHRSM 4→2 · SADCT THR 100×30→200×30 두 줄 (옛 파일 무수정). `config/rcterm.params` 백업 `.bak-20261102d` (=_m4).

| run | 시각 | 설정 | 결과 |
|---|---|---|---|
| 4420 | 13:38:17 ~ 14:41:59 (감시자 TERM, exit 0) | `_m4` | onlbit 1, nfadc 3,523,684 / 3822.67 s = 921.8 Hz, 마감 TIMEOUT·OVERFLOW·LIBUSB 0 -> usbreset 불필요, 고아 0 |
| 4421 | 14:42:28 ~ (감시자 pid 2328402, 24 h, 다음 교체 11-03 14:42) | `_all30_thr200_m2` | THR 200×30 (config·register) · MTHRSM 2/2 · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · FADC THR 100×4 · FADCT mid 3 · SADCT mid 65 · aligned 8 / Fail 0 · USB 0 (232 s) · CONFIG/004421.config 바이트 동일 · DB config 새 파일 |

계수율 daqtime 232.3 s : FADC·SADC ar 2,902 Hz (4420 의 3.1 배). 폭주 감시 3 분 (14:42:39~14:45:49, 10 s 간격 20 표본) : 최대 순간 3,234 Hz, ar 2,897~2,971 Hz -> 20 kHz 경고선의 1/6, 4419 의 109 kHz 와 대조.
첫 PRD 서브런 0 (175,131 사건) : n=2 69.1 % · n=3 7.5 % · n=4 6.8 %, 빈 트리거 0. n=2 중 70.4 % 가 같은 판 두 채널, ch12+ch13 (실제 판 7, PMT12+PMT33) 51,741 건 = n=2 의 42.7 %, 전체의 29.5 % (~860 Hz). 4419 (THR 100 m2) 는 85 %. 낮 빛샘 몫으로 추정 (§11.226, 밤 대조 없음).
설정 변천 : `_m6` (4416~4417) -> `_m4` (4418) -> `_m2` (4419, 15 s) -> `_m4` (4420, 1 h 04 m) -> `_all30_thr200_m2` (4421~). 되돌리려면 `cp -p config/rcterm.params.bak-20261102d config/rcterm.params` 뒤 감시자 TERM·재기동.
**남은 것** : veto-check · daqerr-watch 는 걸지 않음 (사용자 결정 대기) · 일몰 (17:39) 뒤 판 7 몫·총 계수율 하락 확인 (빛샘 확정) · 4418·4419 시트 제외 여부 · 판 7 PMT33 차광 · THRESHOLD-HISTORY.md 재생 (PRD 뒤).

**이어서 (16:1x~16:3x) — THR 100 · MTHRSM 2 : run 4422(4 분) → 4423.** 정본 `/Data_ssd/LOG/harness/20261102_threshold-change-operator_thr100_m2_1616.md`.
사용자 지시 순서 : ① 16:1x "multiplicity 2에 문턱값을 100으로 바꿔서 돌려보자" -> 13:27 의 `_all30_thr100_m2.config` 재사용, run 4422 기동 ② 16:2x "MTHRSM 2 에 Thr. 150으로" -> 작업자가 `_all30_thr150_m2.config` 작성, 16:21:51 4422 감시자 TERM
③ 16:21 "Thr. 100으로 다시" (번복) -> 취소 지시가 TERM 뒤에 도착. THR 150 파일은 확인 런 999999 에만 쓰이고(2.67 kHz) 적용 안 됨(파일 머리에 주석). ④ 16:2x "현재 run 계속 돌리고 일몰 뒤 rate 변화 알려줘" -> 분 단위 기록기 `scratchpad/ratelog-4422.sh` (pid 2552777, 출력 `/Data_ssd/LOG/lightleak-20261031/ratelog_4422.tsv`, 11-03 01:00 종료) + 세션 cron 18:37 보고.

| run | 시각 | 설정 | 결과 |
|---|---|---|---|
| 4421 | 14:42:28 ~ 16:17:20 (1 h 35 m) | `_thr200_m2` | 감시자 TERM, exit 0, onlbit 1, nfadc 11,071,188 / 5692.18 s = 1,945 Hz, 마감 TIMEOUT·OVERFLOW·LIBUSB 0 -> usbreset 불필요. 14:42 2.9 kHz -> 16:16 순간 1,550 Hz 로 내려가 있었다 (해가 기울며 판 7 빛 감소, 추정) |
| 4422 | 16:17:46 ~ 16:21:51 (4 m 5 s) | `_thr100_m2` | exit 0, onlbit 1, nfadc 1,754,488 / 244.8 s = 7.17 kHz, THR 100x30 · MTHRSM 2 · aligned 8 / Fail 0, 운용 중 USB 오류 0. 마감 읽기 FADC TIMEOUT 1 건 (16:21:52). PRD 5/5 (오케스트레이터 16:32 `postrun.sh 4422 --from 0 --to 4 --heartbeat /dev/null …` rc 0, FADC 5 = Merged 5 = PRD 5 완결) |
| 확인 런 999999 | 16:22:08 usbreset 1 회 뒤 | `_thr150_m2` (--no-db) | exit 0 · aligned 8 / Fail 0 · LIBUSB/TIMEOUT/OVERFLOW 0 · FADC 2,666 Hz (180 s) · SADC THR registered 150x30. `/Data_ssd/RAW/999999` 삭제 |
| 4423 | 16:25:44 ~ (감시자 pid 2558782, 24 h, 다음 교체 11-03 16:25:44 경) | `_thr100_m2` | SADC THR 100x30 (config·registered) · MTHRSM 2/2 · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · FADC THR 100x4 · FADCT mid 3 @3 · SADCT mid 65 @4 · aligned 8 / Fail 0 · LIBUSB·TIMEOUT·OVERFLOW 0 (203 s) · CONFIG/004423.config 동일 · DB config thr100_m2 · notify 켜짐 |

계수율 (heartbeat 10 s 표본) : 4422 ar 7,171~7,269 Hz (순간 최대 7,380) ; 4423 19 표본(daqtime 23~203 s) 순간 최대 7,186 Hz, ar 7,052~7,074 Hz. 20 kHz 경고선·30 kHz 알람선과 멀고 4419 의 109 kHz 와 달리 폭주 없음.
PRD 서브런 0 비교 (S_Triggered) :

| run | 설정 | 시각 | 사건 | n=2 | n=2 중 같은 판 | 판 7 짝(ch12+13) / 전체 |
|---|---|---|---|---|---|---|
| 4419 | THR 100 · m2 | 13:27 (낮) | 690,661 (15 s, ~109 kHz) | 91.7 % | — | 85 % |
| 4421 | THR 200 · m2 | 14:42 | 175,131 (~2.9 kHz) | 69.1 % | 70.4 % | 29.5 % |
| 4423 | THR 100 · m2 | 16:25 (일몰 17:39 전) | 423,659 (60 s, ~7.06 kHz) | 82.1 % | 88.5 % | **3.8 %** |

4423 n=2 상위 짝 : 판 13 (PMT13+21) 9.9 % · 판 8 8.0 % · 판 9 7.2 % · 판 4 7.0 % · 판 3 6.6 % · 판 2 6.4 % · 판 1 5.7 % · 판 6 4.5 % -> 여러 판에 고르게 퍼진 '같은 판 두 PMT' 동시, 뮤온 꼴 (추정). 같은 THR 100 · m2 가 13:27 에는 109 kHz (판 7 85 %), 16:25 에는 7 kHz (3.8 %) -> 낮 판 7 빛샘이 해가 기울며 줄어든 것으로 보인다 (추정, 해 위치와 대조하지 않음). 내일 낮 재상승 가능.
설정 변천 (오늘) : `_thr100_m6` (4416~4417) -> `_thr100_m4` (4418) -> `_thr100_m2` (4419, 15 s, 판 7 폭주) -> `_thr100_m4` (4420) -> `_thr200_m2` (4421) -> `_thr100_m2` (4422 4 분 ; 마감 TIMEOUT 1 -> usbreset 1 + 확인 런) -> `_thr100_m2` (4423~). rcterm.params 백업 `.bak-20261102e` (=thr200_m2) · `.bak-20261102f` (=thr100_m2). 되돌리려면 (THR 200 · m2) `cp -p config/rcterm.params.bak-20261102e config/rcterm.params` 뒤 감시자 TERM·재기동.
**교훈** : 지시가 빠르게 바뀔 때 감시자 TERM 은 되돌릴 수 없다 -- 번복 가능성이 보이면 TERM 전에 한 번 더 확인할 것 (이번에 THR 150 지시 뒤 TERM, 번복이 뒤에 도착해 4422 가 4 분에서 끝나고 usbreset 1 회가 더 들었다).
**남은 것** : 4422 (4 분, onlbit 1) 시트 등재 여부 -- 4418·4419 와 함께 사용자 결정 대기 · 일몰 뒤 18:37 보고 ✅(아래 18:37 단락) · 내일 낮 판 7 재상승 감시 (4419 수준이면 30 kHz 가드) · veto-check · daqerr-watch 는 걸지 않음.

**이어서 (18:37) — run 4423 일몰 뒤 계수율 : −1.5 %, 판 7 몫 3.8 → 2.4 %, 판 7 낮 빛샘 확정.** 정본 `/Data_ssd/LOG/harness/20261102_orchestrator_sunset-rate-4423.md` (원천 `/Data_ssd/LOG/lightleak-20261031/ratelog_4422.tsv` heartbeat 60 s 표본 + PRD 서브런 0·35·65·95·125). 수집·하드웨어 무접촉.
상태 (18:37) : heartbeat run 4423 sub 131 running, FADC ar 6,843.7 · SADC ar 6,842.9 Hz · TCB/FADCDAQ/SADCDAQ LIBUSB·TIMEOUT·OVERFLOW 0 · 감시자 health OK (18:35:44) · chainwatch gate on 카운터 0 · postrun·dataflow 살아 있음 · /scratch 마운트 · PRD 129 / FADC 132 (lag 3 정상).

10 분 평균 순간 계수율 (fadc_sr 평균, Hz; 괄호 = 표본 수가 10 이 아닌 빈) :

| 시각 | FADC | SADC |
|---|---|---|
| 16:20 (4) | 7,058 | 7,047 |
| 16:30 | 7,041 | 7,058 |
| 16:40 | 6,987 | 6,976 |
| 16:50 | 6,942 | 6,934 |
| 17:00 | 6,852 | 6,845 |
| 17:10 | 6,846 | 6,838 |
| 17:20 | 6,803 | 6,826 |
| 17:30 | 6,759 | 6,758 |
| 17:40 (일몰 17:39) | 6,749 | 6,740 |
| 17:50 | 6,798 | 6,791 |
| 18:00 | 6,847 | 6,837 |
| 18:10 | 6,785 | 6,793 |
| 18:20 | 6,798 | 6,802 |
| 18:30 (8) | 6,812 | 6,807 |

일몰 전 16:30~17:30 (6 빈) 평균 **6,912 Hz** / 일몰 뒤 18:00~18:30 (4 빈) 평균 **6,811 Hz** → 비 **0.985 (−1.5 %)**. 최고 16:2x 7,058 → 최저 17:40 6,749 (−4.4 %), 그 뒤 6,8xx 로 평탄. 20 kHz 경고선과 멀고 폭주 없음.

PRD 서브런별 (S_Triggered 비트, 사건 전체 대비) :

| sub | 시각 | 사건 (60 s) | Hz | n=2 | n=3 | n=2 중 같은 판 | 판 7 짝 ch12+ch13 (PMT12+PMT33) | 판 7 Hz |
|---|---|---|---|---|---|---|---|---|
| 0 | 16:25 | 423,659 | 7,061 | 82.1 % | 6.6 % | 88.5 % | 16,129 = **3.8 %** | 269 |
| 35 | 17:00 | 412,006 | 6,867 | 83.7 % | 4.9 % | 92.1 % | 12,731 = 3.1 % | 212 |
| 65 | 17:30 | 405,401 | 6,757 | 84.1 % | 4.4 % | 93.2 % | 10,399 = 2.6 % | 173 |
| 95 | 18:00 | 407,192 | 6,787 | 84.1 % | 4.3 % | 93.2 % | 9,768 = **2.4 %** | 163 |
| 125 | 18:30 | 411,384 | 6,856 | 84.2 % | 4.4 % | 93.2 % | 10,329 = 2.5 % | 172 |

n=2 상위 짝 (sub 0 → sub 125, 전체 대비) : 판 13 (PMT13+21) 9.9 → 11.1 % · 판 8 8.0 → 8.4 · 판 9 7.2 → 7.9 · 판 4 7.0 → 7.8 · 판 2 6.4 → 6.9 · 판 3 6.6 → 6.8 · 판 1 5.7 → 6.2 · 판 6 4.5 → 5.8. 판 7 은 상위 8 에 없음 (16:25 에도 없었음).
읽기 :
- 판 7 짝 269 → 163 Hz (−106 Hz, 16:25 → 18:00) 뒤 평탄. n=3 도 27,879 → 17,426 (−170 Hz) 로 같은 시간대에 줄었다 — 판 7 빛 + 다른 판 하나의 n=3 사건이 n=2 로 돌아간 것으로 추정 (n=2 중 같은 판 비율 88.5 → 93.2 % 와 맞는다). 둘을 합치면 ≈ 총 계수율 하락 (7,061 → 6,787, −274 Hz) 의 거의 전부.
- 일몰 뒤 판 7 몫 2.4~2.5 % (~165 Hz) 는 다른 판들(5.8~11.1 %)보다 낮다 → 어둠 바닥(추정). 16:25 의 3.8 % 중 약 1.3 %p 만이 남은 빛이었다.
- 같은 THR 100 · m2 : 13:27 (run 4419) 판 7 85 % · 109 kHz → 16:25 3.8 % · 7.06 kHz → 18:00 이후 2.4 % · 6.8 kHz. 해 높이에 따라 단조 감소하고 일몰 뒤 평탄 — §11.226 의 밤/낮 스펙트럼 판정과 합쳐 **판 7 (PMT12·PMT33) 낮 빛샘 확정**. 일몰 전후 단차가 작은 것은 16:25 에 이미 해가 낮아 빛이 거의 빠져 있었기 때문(추정).
- 4421 (THR 200 · m2, 14:42) 의 29.5 % 와 나란히 : 14:42 29.5 % → 16:25 3.8 % (THR 100 인데도) → 18:30 2.5 %.

**남은 것** : 내일 06:55 일출 뒤 판 7 재상승 감시 — 13:27 수준(109 kHz)이면 chainwatch 30 kHz 가드가 감시자 TERM · 4418·4419·4422 시트 제외 여부 · 판 7 차광 · veto-check/daqerr-watch 는 사용자 결정 대기 그대로. 기록기 pid 2552777 은 11-03 01:00 자동 종료.

**이어서 (11-03 09:14~11:45) — 일출 뒤 판 7 폭주로 4423 사망, PDU 복구, THR 200 · MTHRSM 4 : run 4429.** 정본 `/Data_ssd/LOG/harness/20261103_daq-incident-responder_pdu-recycle.md` (증거 `…/20261103-pdu-recycle/`) · `20261103_orchestrator_sunrise-rate-4423.md`.
- 일출(06:55) 뒤 run 4423(`_thr100_m2`) 의 순간 계수율(heartbeat sr, 10 분 평균): 06:50 6,998 → 07:50 7,476 → 08:30 8,468 → 09:00 12,156 → 09:10 21,773 → 09:20 34,581, 최고 09:24 41,663 Hz (FADC 포화 ~42 kHz). 1 분 표본으로 09:14 에 20 k, 09:18 에 30 k 통과.
  판 7 짝(ch12+ch13) PRD 몫: 06:30 2.4 %(168 Hz) → 08:00 5.2 % → 08:30 9.3 %(811 Hz) → 09:00 18.2 %(1,910 Hz) → 09:16 56.5 %(12,094 Hz) → 09:18 61.8 %(13,199 Hz). 총 증가(sub 844→1012, +14,324 Hz)의 91 %가 판 7 짝. 세 날(4416·4417·4423) 모두 07 시대 시작 → 09 시대 첫 최고 (§11.226).
  PRD 사건 Hz(09:16~18 21.3~21.4 kHz)가 heartbeat sr(25~32 kHz)보다 낮은 차이는 원인 미확인.
- ★ **chainwatch 30 kHz 가드는 침묵했다.** `check_rate_high()` 가 heartbeat 의 `ar=`(런 시작 이후 누적 평균)을 읽는다(`scripts/chainwatch.sh:214`, rate_low 도 `:195`). 17 시간을 7 kHz 로 돈 런은 순간 40 kHz 에서도 ar 이 7.6 k 에 머문다 → 알람·메일 0 (카운터 rate_high 0). 4419 때 잡힌 것은 런 시작 15 s 라 ar ≈ sr 이었기 때문.
- 10:29:48 ~48~50 kHz 포화 중 FADC 가 USB 에서 떨어짐 (FADCDAQ 마지막 STAT 549,186,524 사건 / 65,021.8 s, TCB `FADCDAQ connection down` 10:29:59, rcterm exit 2 10:30:22). 감시자가 4424~4427 연속 부팅 (4424·4425 OVERFLOW 계열, 4426·4427 `CupFADCT::Open: open falied` + DRAM 8/8 실패). 10:34 usb-recover → 2 (failed), dmesg `usb 2-4 device descriptor read/8, error -110`. 10:36:33 감시자 FATAL. lsusb 에 NKFADC500 없음.
  원인 (추정): 낮 판 7 빛샘으로 포화한 FADC 의 USB 링크 붕괴 (§11.169 · §11.223 과 같은 모양).
- 자동 메일 (`/Data/LOG/daq-notify.log` 실측): 10:30:40 restart #1, 10:36:33 recovery_failed — 둘 다 mail rc=0, 전문가 목록 + 책임자. restart #2~5 는 도배 방지로 생략. 11:40:07 resumed run 4429 rc=0.
- 사용자 지시 "pdu 전원 초기화 → usbreset 등 초기화 스크립트 → run 한 번 더, rate 30k 이상이면 바로 멈추고" 를 수행:

| 시각 | 단계 | 결과 |
|---|---|---|
| 11:18:38~11:19:19 | `scripts/pdu-power.sh cycle` | off 1 2 3 → 10 s → ch2 TCB on → 30 s → ch1 FADC · ch3 SADC on, 되읽기 1:1 2:1 3:1, lsusb 3 종 |
| 11:19:40~47 | `NOTICE_CODE_RUN.sh` | rc 0, 7 s, 오류 0, SADC ped 438~482 |
| 11:19:52 · 57 | usbreset 연속 2 회 | rc 0 × 2 |
| 11:20:31~57 | 10 s 더미 런 (thr200_m2, --no-db 999999) | exit 0, ~3.5 kHz, USB 0, ★ DRAM Fail 8/8 (11-01 과 같은 모양) |
| 11:21:16~24:29 | 확인 런 1 (thr200_m2) | aligned 8 / Fail 0, 마감 FADC `LIBUSB_ERROR_TIMEOUT` 1 건 → 불합격 |
| 11:24:44 → 11:24:50~28:04 | usbreset #3 → 확인 런 2 | aligned 8, LIBUSB·TIMEOUT·OVERFLOW 0, ~6.7 kHz → 합격 |
| 11:29:07 | 30 kHz 정지 감시 `/Data_ssd/LOG/ratestop-20261103.sh` (setsid, sr 기준 10 s, MINRUN 4428) | |
| 11:29:15 → 11:29:27 | 감시자 재기동 (thr100_m2, 원 지시) → run 4428 | 첫 표본 FADC sr 99,558 · SADC 93,915 Hz → 감시가 1 초 만에 TERM, exit 0, 책임자 메일 rc 0. DB 11:29:27~28, onlbit 1, nfadc 18,368 / 0.18 s. 마감 FADC TIMEOUT 1 건 (11:29:29) |
| 11:29:50 · 11:29:55~33:09 | usbreset #4 + 확인 런 3 (thr200_m2) | aligned 8, USB 0, ~7.0 kHz → 합격 |

확인 런·더미 런은 낮 포화를 피하려고 thr200_m2 로 돌렸다 (더미 런은 지시와 다른 점).
- 사용자 지시 "thr 200, multiplicity 4": 새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr200_m4.config` = `_all30_thr200_m2` 사본, 비주석 diff 는 MTHRSM 2→4 한 줄 (SADCT THR 200×30 활성 줄 그대로, 옛 파일 무수정). `config/rcterm.params` 백업 `.bak-20261103a` (= thr100_m2). threshold-changes.log 11:34 행. 정지 감시는 MINRUN 4429 로 재기동 (11:34:07).

| run | 시각 | 설정 | 결과 |
|---|---|---|---|
| 4423 | 11-02 16:25:44 ~ 11-03 10:29:48 (USB 이탈 사망) | `_thr100_m2` | DB 행 비어 있음 (onlbit 0 `aborted`, stime/etime/nfadc NULL). 꼬리 `postrun.sh 4423 --from 1079 --to 1083 --heartbeat /dev/null --rawroot /Data_ssd/RAW --log-fallback /scratch/LOG` 5 서브런 OK → FADC 1084 = Merged 1084 = PRD 1084 완결 (11:35~11:44) |
| 4424~4427 | 10:31~10:34 | 감시자 연속 부팅 | boot failed (onlbit 0). 4424·4425·4428 런 디렉터리에 서브런 1 개씩 남음, 4426·4427 은 디렉터리 없음 (격리·정리 안 함) |
| 4428 | 11:29:27~28 (1 초) | `_thr100_m2` | onlbit 1, 정지 감시가 TERM (위) |
| 4429 | 11:34:09 ~ (감시자 pid 1129204, pane %2, 24 h 로테이션, 다음 교체 11-04 11:34 경) | `_all30_thr200_m4` | 아래 |

run 4429 검증 (실측): SADCT THR config · registered 200×30 · MTHRSM 4/4 (config·register) · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · FADC THR 100×4 · FADCT mid 3 @3 · SADCT mid 65 @4 · is aligned 8 / Fail 0 · LIBUSB·TIMEOUT·OVERFLOW 10 분 동안 TCB 0 · FADCDAQ 0 · SADCDAQ 0 · CONFIG/004429.config 새 파일과 cmp 동일 · DB config `…_thr200_m4.config` · notify 켜짐.
계수율 (정지 감시 로그, 분당 첫 표본, sr): 11:35 658 / 670 → … → 11:44 632 / 641 Hz, 10 분 최대 731, 누적 평균 666 Hz. 11:45 heartbeat sr 618 / ar 666 Hz. 낮 thr200_m2 가 6.7~7 kHz 였던 것의 약 1/10 (추정: m4 는 판 7 두 PMT 만으론 트리거 안 됨). 4429 PRD 생성 중.
설정 변천: `_thr100_m2` (4423, 4428) → `_thr200_m4` (4429~). 되돌리려면 `cp -p config/rcterm.params.bak-20261103a config/rcterm.params` 뒤 감시자 PID 에 kill -TERM → pane %2 에서 재기동 (단 thr100_m2 는 낮에 포화하므로 일몰 뒤에만).
**교훈**: ① chainwatch `rate_high`·`rate_low` 가 `ar=`(누적 평균)을 읽어 긴 런의 순간 폭주를 못 잡는다 → `sr=` 기준으로 고쳐야 한다 (§6 백로그). 그 전까지 순간 감시는 ratestop 스크립트(16:00 까지). ② 낮 THR 100 · MTHRSM 2 는 포화 (4423 09:24 41.7 kHz, 4428 99.6 kHz) — §10 의 금지 재확인. ③ 포화 상태에서 USB 이탈하면 usbreset 으로 안 풀리고 PDU 재투입이 필요했다 (dmesg `descriptor read error -110`). 재투입 뒤 더미 런 DRAM 8/8 실패 → usbreset 추가로 정렬 (§11.224 와 같은 모양). ④ 포화 런을 마감하면 FADC TIMEOUT 이 따르므로 usbreset 1 회 + 확인 런을 거칠 것 (4428 이후 확인).
**남은 것**: 판 7 차광 (근본 대책, 16:00 뒤에는 순간 감시 없음) · chainwatch sr 수정 (코드 갈래) · 4423 DB 행 채우기 (4416 처럼 stime 11-02 16:25:44 · etime ~10:29:48 · nfadc 549,186,524 / 65,021.8 s, FADC == PRD 1084 완결 → 시트 자동 등재 대상) 여부 사용자 결정 · 4428 (1 초, onlbit 1) 을 4418·4419·4422 와 함께 시트에서 뺄지 사용자 결정 · veto-check · daqerr-watch 는 걸지 않음.

**일출 뒤 판 7 재상승 감시 3 회차(08:07 · 09:37 · 12:37) 결과 — 하루 곡선 (run 4423, THR 100 · MTHRSM 2).** 정본 `/Data_ssd/LOG/harness/20261103_orchestrator_sunrise-rate-4423.md` (회차 1~3 절). 수집·하드웨어 무접촉. 판 7 짝 = ch12+ch13 (PMT12+PMT33), 총 Hz = FADC 10 분 평균.

| 시각 | 판 7 짝 % | 판 7 Hz | 총 Hz |
|---|---|---|---|
| 11-02 18:00 (sub 95) | 2.4 | 163 | 6,847 |
| 11-02 18:30 (sub 125) | 2.5 | 172 | 6,812 |
| 11-03 06:30 (sub 844) | 2.4 | 168 | 6,9xx |
| 07:30 (sub 904) | 3.0 | 212 | 7,127 |
| 08:00 (sub 934) | 5.2 | 414 | 7,854 |
| 08:30 (sub 964) | 9.3 | 811 | 8,468 |
| 09:00 (sub 994) | 18.2 | 1,910 | 12,156 |
| 09:16 (sub 1010) | 56.5 | 12,094 | 21,773 |
| 09:18 (sub 1012) | 61.8 | 13,199 | — |
| 09:24 | — | — | 41,663 (1 분 최고) |
| 10:00 (sub 1054) | 36.0 | 5,656 | 21,174 |
| 10:16 (sub 1070) | 54.8 | 11,426 | 36,160 |
| 10:29 (sub 1083, 부분) | 66.2 | — | 47,667 (마지막 heartbeat) |

- 판정: 판 7 낮 빛샘 재상승 확정. 밤 바닥 6,811 Hz 대비 10:30 최고 47,667 Hz = 7.0 배. 07:40 부터 상승, 09:14 20 k · 09:18 30 k 통과, 09:24 41.7 k.
- 09:45~09:56 에 9.5~13 k 로 잠깐 내려왔다(구름 추정, 미확인) 10:10 부터 30 k 위, 10:26~10:30 45~48 k = FADC 포화선(42 k) 위에서 10:29:48 USB 이탈.
- 어제 4419 의 109 kHz 에 닿기 전에 보드가 먼저 죽었다. 어제 4416/4417 PMT33 곡선(09 시대 최고)과 같은 자리에서 오른다. 총 증가의 90 % 안팎이 판 7 짝.
- chainwatch rate_high 는 끝내 0 건(ar 기준) · 4423 의 TCB/FADCDAQ/SADCDAQ 로그 LIBUSB·TIMEOUT·OVERFLOW 는 0(이탈 증거는 dmesg). heartbeat sr 대 PRD Hz 차이 원인 미확인.

**이어서 (12:33) — run 4429 사용자 지시로 마감, 수집 대기. DB 빛샘테스트 표시.** 정본 `/Data_ssd/LOG/harness/20261103_orchestrator_sunrise-rate-4423.md` 뒤 절. 사용자 지시 "일단 run 정지해 줘".
- 12:33:41 감시자(pid 1129204) TERM -> 12:33:46 exit 0 (`rcsupervisor stop`), phase=ended, 고아 0, 포트 7809/7814/7815 비어 있음. DB 4429: 11:34:21 ~ 12:33:41, onlbit 1, nfadc 2,362,392 / 3,560.57 s = 663.5 Hz. 마감 로그 TCB·FADCDAQ·SADCDAQ LIBUSB·TIMEOUT·OVERFLOW 0·0·0 -> usbreset 불필요. **재기동 없음 -> 수집 대기.** `config/rcterm.params` = `_all30_thr200_m4` 그대로. 30 kHz 정지 감시 `ratestop-20261103.sh`(pid 1129130)는 16:00 까지 돌지만 할 일 없음(무해).
- 꼬리: `postrun.sh 4429 --from 58 --to 59 --heartbeat /dev/null` 뒤 서브런 57 이 no_merge(merge·prod 로그 ok, carry yes)로 비어 있어 `runcheck.sh --run 4429 --heartbeat /dev/null --fix` 로 복구 -> **FADC 60 = SADC 60 = Merged 60 = PRD 60 완결**. (57 결손 사유는 확인 못 함.)
- DB 표시 (사용자 지시 "4423 DB 행 채우고 4428 은 시트에서 빼줘, 빛샘 테스트한 데이터들은 모두 빛샘테스트 런이라고 DB에 기록"). 백업 `/Data_ssd/LOG/harness/runcatalog.db.bak-20261103-before-lightleak-tag`.

| 런 | onlbit | 변경 |
|---|---|---|
| 4423 | 1 | stime 2026-11-02 16:25:55 (rcsupervisor STARTED) · etime 11-03 10:29:48 (FADC 마지막 STAT = 파일 01083 mtime) · nfadc 549,186,524 / tfadc 65,021.8 · nsadc 549,976,320 / tsadc 65,042.6 (각 DAQ 로그 마지막 STAT, 평균 8,446 Hz) · runlog "빛샘테스트 런 (THR 100 x30, MTHRSM 2 ...) aborted 10:29:48 FADC USB lost". FADC 1084 = PRD 1084 라 sheetlog 자동 등재 대상 |
| 4428 | 0 | runlog "빛샘테스트 런 ... 1 s, 99.6 kHz, 30 kHz 가드 정지, excluded from sheet" -> 시트 제외 (시트에는 아직 없었음) |
| 4406 4407 4408 4409 4410~4414 4418 4419 4420 4421 4422 | 그대로 | runlog 에 '빛샘테스트 런 (조건)' 표시. 기존 runlog 가 있던 4409·4418·4419 는 앞에 붙이고 ' ; ' 로 이음 |
| 4416 4417 | 그대로 | '빛샘테스트 런' 이 아니라 "태양빛 빛샘 밤낮 비교 분석에 사용 (뮤온 데이터 런, THR 100 x30 MTHRSM 6)" 로만 덧붙임 |

- onlbit 은 4428 외 바꾸지 않았다 (4418·4419·4422 등은 1 그대로 -> sheetlog 등재 대상). 4423 등재는 11-04 07:07 쯤 또는 그 전 5 개 쌓이면 (`sheetlog-auto.sh --status`: 완결 1 개, 문턱 5/24 h).
- **사용자 확인 대기 둘**: (a) 4420·4421 을 빛샘테스트로 분류한 것은 오케스트레이터 해석(multiplicity 탐색 중 판 7 빛샘 자료)이고, 4416·4417 은 뮤온 데이터 런 표시만 했다 — 분류가 맞는지. (b) 4418·4419·4422 시트 제외 여부(onlbit 1).

**이어서 (12:5x~13:13) — 판 7 HV OFF, THR 100 · MTHRSM 2 복귀, 판 7 THR 500000 : run 4431.** 정본 `/Data_ssd/LOG/harness/20261103_threshold-change-operator_thr100_m2_p7off.md`. 사용자 지시 12:5x "veto #7 (PMT 33, 12) 의 HV 를 off 시켰어. 다시 thr 100, SADC multiplicity 2 로, test run 으로 empty trigger check 한 후 문제 없으면 run 시작" -> 판 7 THR 이 500000 인지 물음(아니었음: `_thr100_m2` 는 30 ch 전부 100) -> "아니라면 이번 run 중단하고 기록에서 뺀 후 다시 시작".

| run | 시각 | 설정 | 결과 |
|---|---|---|---|
| 4430 | 12:56:52 ~ 13:01:40 (4 m 48 s) | `_thr100_m2` (판 7 THR 100 인 채) | 사용자 지시로 TERM, exit 0, 마감 USB 0 -> usbreset 불필요. nfadc 1,709,428 / 287.65 s. **DB onlbit 0** + runlog "빛샘테스트 런 (판 7 THR 100 인 채 시작, 사용자 지시로 기록 제외)" (백업 `runcatalog.db.bak-20261103-before-4430`), 원시 파일 `/Data_ssd/RAW/004430` 은 남김 |
| 4431 | 13:06:40 ~ (24 h, 다음 교체 11-04 13:06) | `_all30_thr100_m2_p7off` | 아래 검증 표 |

새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m2_p7off.config` = `_thr100_m2` 사본에서 SADCT THR 활성 줄의 13·14 번째(CID 13·14 = PID 12·33 = ch12 PMT12 · ch13 PMT33 = 판 7)만 100 -> 500000, 비주석 diff 한 줄 (옛 파일 무수정). rcterm.params 백업 `.bak-20261103b` (= thr200_m4) · `.bak-20261103c` (= thr100_m2).

빈 트리거 검사 (thr100_m2, 판 7 HV OFF) : 확인 런 a sub 0·1 · run 4430 sub 0 모두 빈 트리거(n_bit 0) 0 · 판 7 짝(ch12+13) 0 · ch12·13 비트 켜진 사건 0 · n=2 83.3~83.4 % · n=2 중 같은 판 93.8~93.9 % · 상위 짝 판 13 · 8 · 9 · 4 · 2 · 3 · 1 · 6 이 5.7~10.8 % (뮤온 꼴). 판 7 의 HV OFF 는 트리거 비트로 확인했다.

thr100_m2 확인 런 경과 : 확인 런 a (12:43, aligned 8 · 5,953 Hz) 는 **마감 SADC `LIBUSB_ERROR_TIMEOUT` 1 건**으로 불합격 -> usbreset 1 회 뒤 확인 런 b 는 부팅 직후 SADC `LIBUSB_ERROR_OVERFLOW` rc 2 (고아 daq·tcb 는 `killdaq.sh -b` 로 정리) -> usbreset 2 회째 뒤 c 는 USB 0 이나 DRAM 8/8 `Fail to align` -> usbreset 3 회째 뒤 d 합격(aligned 8 / Fail 0, 마감 포함 USB 0, 5,949 Hz) (§11.223 의 모양이 6 kHz 에서도 재현).

run 4431 검증 (13:11~13:13 실측) :

| 항목 | 결과 |
|---|---|
| SADCT THR (config · register) | 100x12, 500000, 500000, 100x16 (CID 13·14 = PMT12·33) |
| TCB | MTHRF 4 · MTHRSM 2/2 · TSWF/TSWSM 0 1 0 0 · FADC THR 100x4 |
| 링크 · DRAM | FADCT mid 3 @3 · SADCT mid 65 @4 · is aligned 8 / Fail 0 |
| USB (285 s) | TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| CONFIG/004431.config · DB config | 새 파일과 바이트 동일 · `…_thr100_m2_p7off.config` |
| 계수율 | daqtime 285 s FADC ar 5,975 · SADC ar 5,974 Hz (순간 최대 6,115) ; 오케스트레이터 13:13 sub 6 에서 sr 6,042 / ar 5,974, USB 0·0·0 |
| PRD sub 0 | 357,803 사건 · 빈 트리거 0 · 판 7 짝 0 · ch12·13 비트 0 · n=2 83.4 % · 같은 판 93.7 % |

설정 변천 (11-03) : `_thr100_m2` (4423 ~10:29 USB 이탈) -> `_thr100_m2` (4428 1 s) -> `_all30_thr200_m4` (4429 11:34~12:33) -> `_thr100_m2` (4430 5 분, 기록 제외) -> **`_thr100_m2_p7off` (4431~)**. 30 kHz 순간 정지 감시 `ratestop-20261103b.sh` (pid 1341159, MINRUN 4430) 11-04 18:00 까지. threshold-changes.log 12:56 · 13:06 행. 되돌리기 : `cp -p config/rcterm.params.bak-20261103c config/rcterm.params` (thr100_m2 전 채널 100) 또는 `.bak-20261103b` (thr200_m4) 뒤 감시자 TERM·재기동.
관찰 (추정) : ch13 PMT33 은 HV OFF 인데 S_ADC 평균 ~24, 23 % 가 50 초과 -> pedestal 이동으로 보이며 THR 500000 이라 트리거 무관. 계수율 ~5.97 kHz 는 어젯밤 바닥 6.8 kHz 보다 낮다. chainwatch `resumed` 자동 메일은 4430 (13:00)·4431 (13:10) 모두 나갔다 (`daq-notify.log`, rc 0, 전문가 목록 + 책임자).
**교훈** : ① 판을 트리거에서 빼려면 HV OFF 만이 아니라 그 두 채널 SADCT THR 을 500000 으로 막을 것 (사용자 지침; 처음 4430 은 THR 100 인 채 시작해 기록에서 뺐다). ② 6 kHz 의 THR 100 · m2 확인 런에서도 마감 TIMEOUT -> 다음 부팅 OVERFLOW -> DRAM 미정렬이 났다 -- usbreset 를 DRAM 이 맞을 때까지 걸고 `is aligned` 8 줄을 셀 것.
**남은 것** : 11-04 낮 계수율 확인 (판 7 없이 낮 빛샘 재발 여부) · 4431 PRD 확인 · 판 7 HV 를 다시 켜면 THR 도 되돌릴 것 · 원시 파일 4430 삭제 여부(사용자) · 4418·4419·4422 시트 제외 여부 · 4416·4417·4420·4421 분류 확인 (사용자 확인 대기, 위).

**이어서 (20:1x~20:5x) — run 4431 낮→밤 채널별 분석: 총율 +9.2 % 는 Type B 회복, 판 7 외 빛샘 없음, 덱.** 사용자 20:16 "낮에서 밤으로 바뀌었는데 이벤트 변화가 눈에 띄게 보이질 않는다, 빛샘 효과가 없다는 뜻인지 분석해서 슬라이드로". 정본 `/Data_ssd/LOG/harness/20261103_monitor-analyst_daynight-4431.md`, 산출물 `/Data_ssd/LOG/lightleak-20261031/daynight_4431/` (PNG 01~06 + 04_log, 표 `chan_daynight_4431.tsv` · `spec_window_4431.tsv` · `pairs_window.tsv` · `nbit_window.tsv` · `prd_rate_10min.tsv`, 새 도구 `PairCount.C` · `dn4431_analyze.py` · `dn4431_spec.py` · `dn4431_draw.py`). 읽기 전용, 수집·하드웨어 무접촉. 메일은 보내지 않았다(분석 결과, 책임자가 세션에 있음).
창 평균 (PRD 사건/live, Hz; 4431 낮 13:10~16:00, 일몰 전 16:30~17:30, 밤 18:30~20:00; 일몰 17:39):

| | 낮 | 일몰 전 | 밤 | 밤/낮 | 밤/일몰 전 |
|---|---|---|---|---|---|
| 4431 (판 7 HV OFF) | 6,005.8 | 6,366.2 | 6,560.6 | 1.092 | 1.031 |
| 4423 (11-02, 판 7 ON) | — | 6,887.6 | 6,840.2 | — | 0.993 |
| 4423 − 판 7 짝 | — | 6,669 | 6,672 | — | 1.000 |

- 4431 곡선은 13:10~14:50 평탄(5.9~6.0 k) 뒤 14:50 부터 단조 증가해 18:00 이후 6.5~6.6 k. **일몰 17:39 전후 꺾임·단차 없음.** 어제 4423 의 일몰 전후 −0.7 %(창 평균) 는 판 7 짝을 빼면 0 — 일몰 효과는 전부 판 7 몫이었다.
- 판 7: 4431 전 서브런(0~425)에서 ch12·ch13 비트 0 · 빈 트리거 0. ch13(PMT33, HV OFF) 의 S_ADC 평균 낮 24.1 / 밤 21.9 는 기준선 위치 변화형(추정), 빛 아님.
- **판 7 외 28 채널에 빛 모양(낮에 75 위 꼬리 증가 + 비트율 증가)이 없다**: 비트꺼짐 S_ADC>75 밤/낮 0.94~1.48 (11-02 판 7 은 0.04~0.2, 꼬리 19~35 배, 비트율 +38~69 %). 낮이 조금 큰 ch0·1·9·14·7 (S_ADC>50 밤/낮 0.74~0.96)은 초과가 30~60 ADC 언덕 가장자리뿐이고 60~100 꼬리는 낮밤 같다 → 기준선 변화 추정(15~16 시에 끝나는 일과성). ch9 PMT18 은 11-02 4417 에서 1.59 배로 약한 빛 의심이었으나 이번 차이도 언덕 위치(평균 13.4→11.1 ADC)에 있다 — 약한 빛을 완전히 배제하진 못하나 증거 없음.
- **총율 +555 Hz 상승의 74 %(+410 Hz)는 빛과 반대 방향**: Type B 판 10·11·13·14 와 판 6 의 같은 판 짝(비트율 밤/낮 1.09~1.60; 판 11 ch20 173→281 Hz, 판 14 ch26 14:50~15:10 에 320→400 Hz 계단). n≥6(뮤온형) 412→413 Hz 그대로. 이 판들은 13~15 시에 낮았다가 18 시 이후 11-02 같은 시각 값으로 수렴. 원인 미확정(추정 후보: 오후 직사로 이득 저하 / 12:5x 판 7 HV OFF 작업 여파 / 직류광) — GECO HV 채널 기록과 텐트 온도로 확인할 것(사용자).
- **판정**: 총율로는 빛샘 유무를 못 가린다(빛과 무관한 Type B 상승이 덮음). 채널별 비트꺼짐 S_ADC 지표로는 판 7 외 빛샘 징후 없음 — "판 7 이 유일한 의미 있는 빛샘" 이라는 §11.226·§11.227 결론과 맞다.
- **한계**: 낮 창이 13:10~16:00 뿐이라 4423 에서 판 7 이 폭주한 09~11 시 자료가 없다 → 11-04 오전으로 재확인. 판 7 은 HV OFF 라 판 7 자체는 못 본다. 문턱 100 아래 아주 약한 빛은 언덕 가장자리 변화와 구별 못 한다. 4423 비교는 11-02 이고 날씨가 다르다.
- 슬라이드 덱 11 장(비공개 아티팩트) `https://claude.ai/artifact/9SpzJdZUQaSwQJpQ3uLVxz`. **11-09 종합 점검 덱 18 장 `https://claude.ai/artifact/4owLP1wJ1gy2fggb27FDVk`** — 조명 런 · 태양빛 4416/4417 · 트리거율 4419~4423 · 판 7 OFF 4431 네 갈래 + 판 7 OFF 뒤 일주일 추이 4431~4447 (§11.232) 를 한 자리에서 (그림 16 장은 lightleak-20261031 의 산출물 그대로). 세션 보고 cron 예약: 11-04 10:07(4431 일출 뒤 10 분 평균·PRD 판 짝·채널별 비교)·13:37(로테이션 뒤 run 4432, 하루 곡선). 세션이 끊기면 사라지므로 그때는 `ratestop-20261103b.log` 와 PRD 로 직접 볼 것.

**이어서 (11-04 10:07) — 판 7 없이 일출 뒤 재상승 없음: run 4431 아침 보고.** 사용자 11-03 20:16 지시 "내일 낮에 판 7 없이 rate 변화 보고해줘"의 10:07 예약 회차. 정본 `/Data_ssd/LOG/harness/20261104_monitor-analyst_morning-4431.md`, 산출물 `/Data_ssd/LOG/lightleak-20261031/daynight_4431/morning/`. 수집·하드웨어 무접촉, 분석만.
- 상태 (10:07) : run 4431 (`_all30_thr100_m2_p7off`) sub 1260 running, USB 오류 TCB·FADCDAQ·SADCDAQ 0·0·0, 감시자 health OK, chainwatch gate on 카운터 0, postrun·dataflow 생존, PRD 1259 / FADC 1262, 30 kHz 가드 `ratestop-20261103b.sh` pid 1341159 생존 (11-04 18:00 까지), /Data_ssd 1.9 T 여유.
- heartbeat sr 10 분 평균 (Hz) : 11-03 20:00 6,615 · 23:00 6,622 · 02:00 6,669 · 05:00 6,616 · 06:50 6,586 · 07:00 6,621 · 08:00 6,581 · 09:00 6,509 · 09:20 6,498 · 09:30 6,550 · 10:00 6,491, 10 분 최대 6,999 (01:00). 일출 (06:55) 전후 꺾임 없음.

| 시각 | 4431 (판 7 OFF, 11-04) | 4423 (판 7 ON, 11-03) |
|---|---|---|
| 06:50 | 6,586 | 6,998 |
| 07:50 / 08:00 | 6,581 | 7,476 |
| 08:30 | — | 8,468 |
| 09:00 | 6,509 | 12,156 |
| 09:10 | — | 21,773 |
| 09:20 | 6,498 | 34,581 |
| 09:24 | — | 41,663 |

- PRD (live 기준) : 밤 02~05 시 6,634.1 Hz → 아침 08~10 시 6,546.0 Hz, 아침/밤 0.987 (−1.3 %). 빈 트리거 0, 판 7 짝 0, ch12·ch13 비트 0 (서브런 577 개 전체), n=2 84.3 %, n≥6 413 Hz 그대로, 같은 판 짝 상위 순서 (판 13·8·9·4·2·3·1·6) 가 밤과 같다.
- 채널별 비트꺼짐 지표 아침/밤 : 28 채널 S_ADC>50 0.89~1.09 · >75 0.81~1.08 · 비트율 0.956~1.021. 기준 (≥1.5, z>5) 에 걸린 것은 ch13 (PMT33, HV OFF) >50 3.8 배뿐이고 >75 는 0.002 Hz 그대로 → 기준선 언덕 이동 (추정), 빛 아님. 정상 채널 중 가장 큰 것은 ch21 (PMT26, 판 11) >75 1.078. 11-02 판 7 의 빛은 >75 19~35 배 · 비트율 +38~69 % 였다.
- Type B 판 10·13 1.00, 판 11 1.01~1.02, 판 14 0.956, 판 6 0.98 — 오전에는 어제 오후 같은 저하가 없다. 판 11 짝 141→120 Hz, 판 6 388→355 Hz 로 09~10 시에 조금 내려가기 시작 (하루 주기 여부는 오후 자료로).
- **판정 : 판 7 (PMT12·PMT33) 없이 일출 뒤 재상승 없음. 어제 폭주는 전부 판 7 빛샘 몫이고 판 7 외 빛샘 징후는 없다.**
- 한계 : 판 7 자체는 못 본다 (HV OFF). 문턱 100 아래 약한 빛은 언덕 이동과 구별 불가. 창이 10:00 까지라 어제 4423 이 폭주한 10~10:30 은 없다. 날씨는 모름. 수치는 PRD live 기준 (heartbeat sr 과의 정의 차이는 미확인 그대로).
- 다음 : 13:37 회차 (로테이션 뒤 run 4432, 오후 자료·하루 곡선·Type B 오후 저하 재현 여부). 세션이 끊기면 `/Data_ssd/LOG/ratestop-20261103b.log` 와 PRD 로 직접 볼 것.

**이어서 (11-04 13:37) — 하루 곡선 완결: 판 7 없이 낮에도 재상승 없음, run 4431 완결 · run 4432.** 사용자 11-03 20:16 지시 "내일 낮에 판 7 없이 rate 변화 보고해줘"의 마지막 회차. 정본 `/Data_ssd/LOG/harness/20261104_monitor-analyst_noon-4431.md`, 산출물 `/Data_ssd/LOG/lightleak-20261031/daynight_4431/noon/` (그림 01_fullday_rate_4431_vs_4423 · 01b · 02_chan_noon_over_night · 03_bitoff_spectra_noon_night · 04_typeB_pair_rate_clock_yesterday_today, 표 chan_noon_4431 · nbit_noon · pairs_noon · hb_prd_10min_fullday · typeb_timeseries_10min .tsv, 스크립트 dn4431_noon.py · hb_curve.py · dn4431_noon_draw.py · run.sh). 수집·하드웨어 무접촉, 분석만.
- 상태 (13:37) : run 4431 (`_all30_thr100_m2_p7off`) 11-03 13:06:52 ~ 11-04 13:06:40 24 h 완주, 감시자 `exit=code 0 (rotation)`, DB onlbit 1, nfadc 560,218,484 / tfadc 86,388.4 s = 6,485 Hz. FADC 1440 = SADC 1440 = Merged 1440 = PRD 1440 완결, badrun 0 (꼬리 postrun 불필요). TCB_004431.log aligned 8 / Fail 0 / LIBUSB·TIMEOUT·OVERFLOW 0.
  run 4432 같은 설정, 13:06:54 기동 (감시자 pid 3897166 cycle 2, 24 h, 다음 교체 11-05 13:06), 13:37 sub 30, aligned 8 / Fail 0, TCB·FADCDAQ·SADCDAQ USB 0·0·0, FADC sr 6,329 / ar 6,322 Hz, SADC sr 6,364 / ar 6,322. CONFIG/004432 는 DB config `…_thr100_m2_p7off.config`. PRD 27 / FADC 31 (lag 정상). chainwatch gate on 카운터 0, postrun·dataflow 생존, /scratch 마운트, `rotate` 메일 13:15:01 책임자 rc 0. 30 kHz 가드 `ratestop-20261103b.sh` pid 1341159 생존 (18:00 종료). /Data_ssd 1.7 T · /scratch 88 T 여유.
- heartbeat sr 10 분 평균 (Hz), 오늘 run 4431 대 어제 run 4423 :

| 시각 | 오늘 4431 (판 7 OFF) | 어제 4423 (판 7 ON) |
|---|---|---|
| 09:50 | 6,509 | — |
| 10:00 | 6,469 | 21,174 |
| 10:10 | 6,485 | — |
| 10:16 | — | 36,160 |
| 10:20 | 6,528 | — |
| 10:29 | — | 47,667 (사망) |
| 10:30 | 6,512 (오늘 낮 10 분 최대 6,816) | — |
| 10:40 | 6,425 | — |
| 11:00 | 6,365 | — |
| 11:30 | 6,352 | — |
| 12:00 | 6,393 | — |
| 12:30 | 6,333 | — |
| 12:50 | 6,295 | — |
| 13:00 | 6,341 | — |
| 4432 13:10 / 13:20 / 13:30 | 6,309 / 6,343 / 6,328 | — |

- 낮 최고 (10:20 6,528) ÷ 밤 최저 (6,575) = **0.993** (어제 4423 은 7.0 배). 낮 평균 ÷ 밤 평균 (PRD live) 0.961 (6,375.3 / 6,634.1). heartbeat sr 와 PRD live 는 ±0.5 % 안에서 같다.
- 사건 구성 : 1,468 서브런 (4431 0~1439 + 4432 0~27) 전부 빈 트리거 0 · 판 7 짝 0 · ch12·ch13 비트 0. 같은 판 짝 상위 8 = 판 13·8·9·4·2·3·1·6 전 창 동일. n≥6 413 ± 2 Hz 하루 내내 그대로. 낮 감소는 n=2 (5,598 → 5,355 Hz); 같은 판 짝 합 −231 Hz = 총 하락 −259 Hz 의 89 %, 그중 판 6·10·11·13·14 몫 −163 Hz.
- 채널별 낮 (10:30~13:00, sub 1283~1432) 대 밤 (02~05, sub 773~952) : 기준 (≥1.5, z>5) 에 걸린 것은 ch13 (PMT33, HV OFF) 뿐 — >50 5.5 배이나 >75 는 0.002 → 0.003 Hz 그대로, 40~55 ADC 언덕 이동 = 기준선 이동형 (추정), 빛 아님. 나머지 28 채널 >50 0.65~1.16 · >75 0.62~1.04 · 비트율 0.725~1.001 (11-02 판 7 의 빛은 >75 19~35 배 · 비트율 +38~69 %). ch9 PMT18 >50 1.16 이나 >75 1.01; >200 0.22 → 0.75 Hz 는 단일 서브런 폭발 (12:47 sub 1420, 4,849 건)이 대부분이고 밤 05:39 에도 같은 폭발 → 해와 무관 (원인 미상). ch21 PMT26 낮 >75 0.89 · 비트율 0.78.
- Type B 한낮 저하 재현 여부 :

| 판 | 오늘 | 어제 같은 시각 | 판정 |
|---|---|---|---|
| 11 | 07~09 시 135~144 Hz → 10:30~11:10 106 → 57 → 12:30 48 → 13:07~13:34 51.2 Hz | 37.7 Hz | 재현. 두 PMT 함께, 비트율 ch20 0.72 · ch21 0.78, 비트꺼짐 >75 ch20 0.62 → 빛과 반대 방향, 해·온도 하루 주기 (추정) |
| 10 | 194~209 Hz 평탄, 13:07~13:34 193.8 | 128.8 | 미재현 |
| 14 | 300 → 256 Hz (−15 %) | 139.5 | 일부 |
| 13 · 6 | −5 % · −6 % | — | 작음 |

  어제 판 10·14 의 14:50 계단은 12:5x 판 7 HV OFF 작업 직후 일회성 가능성 (추정, GECO HV 기록 확인 필요).
- **판정 : 판 7 (PMT12·PMT33) 없이 낮 10~13 시에도 빛샘 재발 없음. 어제 폭주는 전부 판 7 몫이고 판 7 외 빛샘 징후는 없다.**
- 한계 : 판 7 자체는 못 본다 (HV OFF). 문턱 100 아래 약한 빛은 언덕 이동과 구별 불가. 날씨·텐트 온도 없음. 어제와 시계가 겹치는 것은 13:07~13:34 27 분뿐 (14~17 시 회복 비교는 4432 가 쌓인 뒤). 4432 stime NULL 이라 서브런 시각은 heartbeat time − daqtime.
- 남은 것 : 판 11 저하 원인 (텐트 온도, 4432 14~18 시 회복 시각) · 어제 판 10·14 계단 (GECO HV 로그) · 판 7 HV 를 다시 켜면 THR 500000 → 100 되돌릴 것 · 판 7 차광 근본 대책 · chainwatch sr 수정 (§6) · 4416·4417·4420·4421 분류 확인 · 4418·4419·4422 시트 제외 여부 · 4430 원시 파일 삭제 여부 (사용자).

**이어서 (11-05 12:00) — run 4432 예약 마감(사용자 지시 "현재 run 12시에 중단"), 수집 대기.** 사용자 11-05 11:12 지시. 수집·하드웨어 무접촉(예약 스크립트가 감시자 TERM 만 보냄), 재기동 없음. 예약 방식은 10-22 15:00 예약과 같은 판 (setsid 대기 스크립트, cron 아님, §11.222): `/Data_ssd/LOG/stop-run-20261105-1200.sh` (pid 2951647), 로그 `/Data_ssd/LOG/stop-run-20261105-1200.log`.

| 시각 | 단계 | 결과 |
|---|---|---|
| 11:13:11 | armed | `sleep 2809 s until 12:00:00` |
| 12:00:11 | fire | hb run=4432 subrun=1372, 감시자 pid 1362006 에 TERM |
| 12:00:16 | rcsupervisor.log | `cycle 2 finished : exit=code 0` -> `rcsupervisor stop` (다음 로테이션 13:06:54 전이라 겹침 없음) |
| 12:00:42 | 마감 확인 | supervisor 종료, phase=ended, 고아 rcterm·daq·tcb·merger 0, 포트 7809/7814/7815 비어 있음 |
| 12:00~12:03:09 | 꼬리 postrun (sub 1367~1372, `--heartbeat /dev/null`) | merge 3 / 건너뜀 3 / 실패 0, 99 초. 마지막 PRD_004432.01372.root 393 MB |
| 12:03:09 | 개수 대조 | **FADC 1373 = SADC 1373 = Merged 1373 = PRD 1373 완결, badrun 0** (꼬리 1372 가 정상 merge 돼 4396·4399 와 달리 격리 없음) |
| 12:03:13 | 책임자 메일 | `[RENE DAQ] 예약 실행 : run 4432 12:00 마감 · 수집 대기 상태 (사용자 지시, 재기동 안 함)` -> routine 1 통, 오류 없음. 정상 마감이라 전문가 목록에는 안 보냄 (§11.172) |

- heartbeat `/Data/LOG/rcterm.hb` : phase=ended run=4432 subrun=1372 state=RunEnd daqtime=82385.1, FADC n=561,934,224 sr=6396.74 ar=6820.82, SADC n=561,869,568 sr=6277.09 ar=6820.04.
- DB 4432 : onlbit 1, stime 2026-11-04 13:07:06, etime 2026-11-05 12:00:11 (22 h 53 m), nfadc 561,934,224 / tfadc 82,385.1 s = 6,820.8 Hz, nsadc 561,869,568 / tsadc 82,385.0, config `…_all30_thr100_m2_p7off.config`. 4431 과 같은 설정, 판 7 HV OFF 의 둘째 날. FADC == PRD 라 sheetlog 자동 등재 대상.
- 마감 USB 오류 (LIBUSB|TIMEOUT|OVERFLOW) TCB 0 · FADCDAQ 0 · SADCDAQ 0 -> usbreset 불필요.
- chainwatch --status 12:09 : 운용 중(gate on, tmux daq 살아 있음), /scratch 마운트, postrun·dataflow 생존, 카운터 chain_down 0 · rate_low 0 · rate_high 0, last_run 4432. 30 kHz 가드 `ratestop-20261103b.sh` 는 11-04 18:00 에 이미 종료.
- **수집은 11-05 12:00:11 부터 대기 상태.** `config/rcterm.params` config = `_all30_thr100_m2_p7off` 그대로 (재기동하면 이 설정으로 뜬다). 다음 런은 사용자 결정 — 재기동은 tmux daq:1.2 에서 §11.171 명령 (`send-keys -t %2 -l` 뒤 Enter 따로), 전에 rcterm.params 확인.
- 남은 것 : 다음 런·설정 결정(사용자) · 판 7 HV 를 다시 켜면 THR 500000 -> 100 되돌릴 것 · 4432 시트 자동 등재 확인 · 판 11 저하 원인 · 어제 판 10·14 계단 (GECO HV 로그) · chainwatch sr 수정 (§6) · 판 7 차광 · 4416·4417·4420·4421 분류 확인 · 4418·4419·4422 시트 제외 여부 · 4430 원시 파일 삭제 여부 (이상 기존 그대로).

#### 11.226 ★★ 태양빛으로 다시 본 VETO 빛샘 — run 4416 밤·낮 비교 : 판 7 PMT33 확정(24 배), 짝 PMT12 동반(4 배), 판 14 PMT16 은 기준선 이동형(미확정). run 4417 감시 중 (사용자 지시 "이전 분석 신뢰 어려움, 해 뜬 뒤 자료로 다시", 11-02 03:2x ~ 06:3x)

정본: `/Data_ssd/LOG/harness/20261102_monitor-analyst_lightleak-daynight.md`. 산출물 `/Data_ssd/LOG/lightleak-20261031/daynight_4416/` (ROOT 1 · PNG 472 · 표 7) · `daynight_4404/` · `daynight_4417/` · 도구 `daynight_tools/` (DNCount.C · dn-count.sh · dn_times.py · dn_compare.py · DNDraw.C · dn-run.sh · daynight-watch-4417.sh). 슬라이드 덱(16 장, PNG 19) `https://claude.ai/artifact/PXrDR2QAgELkxQuTjq4NQG` (비공개). 수치는 정본에서.

**방법.** 지표 = **비트 꺼진 채 S_ADC > 50 인 사건율** (문턱 100 아래 빛) + 비트 꺼진 사건의 S_ADC 스펙트럼 밤/낮 겹침. 밤 창 02:00~05:00, 낮 창 11:00~14:00 KST. 일출 11-01 06:54 / 일몰 17:40 (시민박명 06:28/18:06). 서브런 시각 = stime + 서브런 (mtime · 누적 live 와 최대 4.7 s 차). z 는 포아송·분 단위 흩어짐 중 보수적인 쪽. S_ADC 20~100 수·평균 ADC 는 pedestal 언덕(15~40 미차감분) 탓에 판정에서 뺌.

**run 4416 (11-01 01:29~14:49, `_all30_thr100_m6`).** 전체 사건율 밤 448.4 → 낮 451.3 Hz, 빈 트리거 0, 비트율은 PMT33 만 +5.7 %.

| ch | PMT | 판 | 비트꺼짐 ADC>50 밤→낮 Hz | 낮/밤 | z | ADC>75 낮/밤 | 판정 |
|---|---|---|---|---|---|---|---|
| 13 | 33 | 7 | 2.13 → 51.2 | **24.0** | 69 | 19.0 | ★ 빛샘 확정 — 07:40 부터 상승, 09:15 70 Hz 최고, 낮 스펙트럼 0~100 평평한 단일광자 더미 + 100 위 꼬리 |
| 12 | 12 | 7 | 1.58 → 6.24 | **3.95** | 22 | 2.32 | 같은 판 동반. 판 비 PMT12/PMT33 밤 0.74 → 낮 0.12 (PMT33 쪽 끝으로 추정) |
| 27 | 16 | 14 | 3.04 → 66.0 | 21.7 | 114 | 1.33 | 미확정 — pedestal 언덕이 ~40→~60 으로 밀려 50 을 넘은 모양(기준선 이동), 08:00 부터 계단식. 짝 PMT17 불변(비 0.84→0.044). 4417 밤에 이미 97.5 Hz |
| 9 | 18 | 5 | 4.59 → 5.26 | 1.15 | 10 | — | 08~09 시에만 1.5 배(4.7→9 Hz) 뒤 복귀. 아침 각도 약한 자리(추정) |
| 나머지 | | | | 0.98~1.30 | | 0.99~1.40 | 일출 무렵 최저·13 시 최고 느린 곡선, A/B 무관 → 기온(추정) |

4408(손전등)과 대조 : PMT33 32.7 → 24.0 (재확인), PMT12 1.7 → 3.95, PMT16 6.4 → 21.7(성격 다름), PMT18 5.0 → 1.15(아침만), PMT8·PMT6·PMT7 5.7·5.7·4.3 → 1.06·1.20·1.15, B 판 10~13 4.4~8.8 → 1.03~1.30 (손전등 방향 효과였던 것으로 추정).
**run 4404** (`_typeB_3`, ch0~17 ADC 0) 10-30 낮 대 10-31 밤 : B 12 채널 0.80~1.28, PMT16 0.80 → **10-30 에는 B 판 빛샘 징후 없음**. PMT16 변화는 10-31 점검 작업 또는 전원 재투입 뒤(추정).

**run 4417 감시.** `daynight-watch-4417.sh` pid 983947 (setsid, flock, 30 분 주기, 11-03 01:30 종료, heartbeat subrun−4 이후 무접촉). 상태 `/Data_ssd/LOG/lightleak-20261031/daynight_4417/STATUS.txt`, 로그 `daynight-watch-4417.log`. 첫 회차 06:05 : 서브런 0~305, 밤 기준 ch13 2.21 · ch12 1.83 (4416 과 같음), ch27 97.5 Hz, 05~06 시 1.5 배 채널 없음. 낮 창 60 분 뒤(12:00 이후) STRONG(≥1.5, z>5)/weak(≥1.1) 목록. 세션 예약 보고 09:27 · 12:37 · 15:07 (세션이 끊기면 STATUS 를 직접 볼 것).

**교훈.** ① 빛샘 판정은 트리거 비트가 아니라 **비트 꺼진 채널의 S_ADC 스펙트럼**으로 — 비트는 PMT33 조차 +5.7 % 뿐. ② 손전등 런은 광원 방향에 따라 엉뚱한 채널(B 판)을 가리킨다. 태양빛 하루 런이 판정에 낫다. ③ 큰 비라도 스펙트럼 모양(더미 + 꼬리 vs 언덕 이동)을 봐야 빛과 기준선 이동이 갈린다 (PMT16). ④ 전원 재투입 뒤 pedestal 자리가 바뀐다 — 밤 기준은 런마다 새로.

**이어서 (12:37, 덱 갱신 · run 4417 낮 창).** 4417 낮 창 11:00~12:15 : PMT12 33.6 배 (1.83 -> 61.9 Hz), PMT33 17.1 배 (2.21 -> 37.4 Hz), PMT18 1.64, PMT16 0.96 (밤낮 스펙트럼 겹침, 빛 아님 추정), 전체 452 -> 461 Hz, 비트율 PMT12 +35 %, PMT33 +65 %. 아침에는 PMT33, 11 시부터 PMT12 로 밝은 쪽이 옮겨 간다 (판 비 0.2 -> 1.9).
덱 `https://claude.ai/artifact/PXrDR2QAgELkxQuTjq4NQG` 를 18 장으로 갱신 (15 장 r4417 재작성, 16·17 장 4416 대 4417 비교 신설). ★ run 4417 이 13:22 에 끝나(§11.227) 낮 자료는 11:00~13:22 (142 분)에서 멈춘다 -- 감시 pid 983947 은 11-03 01:30 까지 돌지만 새 서브런이 없다. 최종 수치 절은 아래 15:07 단락.

**이어서 (15:07, 4417 낮 창 최종 · 덱 Version 6).** 낮 창 = 11:00~13:22 (142 분, 런 종료로 확정; 밤 02~05 180 분). 서브런 0~747 전부 처리(STATUS 14:50). 12:37 회차(71 분)와 방향 변화 없음.

| ch | PMT | 판 | 비트꺼짐 ADC>50 밤→낮 Hz | 낮/밤 | z(보수) | 비트율 낮/밤 | 4416 같은 창(11:00~13:22) 낮/밤 | 판정 |
|---|---|---|---|---|---|---|---|---|
| 12 | 12 | 7 | 1.83 → 62.0 | **33.8** | 187 | 1.38 | 3.27 | ★ 재현. 11~13 시 62 Hz 유지. ADC>75 꼬리 35 배 |
| 13 | 33 | 7 | 2.21 → 35.2 | **15.9** | 46 | 1.69 | 22.5 | ★ 재현. 09~10 시 65 Hz → 11 시 뒤 32~38 Hz. ADC>75 22 배 |
| 9 | 18 | 5 | 4.71 → 7.49 | 1.59 | 32 | 0.98 | 1.11 | 약한 빛(추정), 09~13 시 이어짐 |
| 27 | 16 | 14 | 97.4 → 89.6 | 0.92 | — | 1.03 | 21.5 | 빛 아님(추정) — 밤낮 스펙트럼 겹침, 언덕 35→31, ADC>75 25.5→10.7 Hz (0.42 배) |
| 나머지 26 | | | 1.6~4.8 → 1.6~5.6 | 0.85~1.35 | | 0.98~1.06 | 0.95~1.26 | 느린 곡선(기온 추정) |

전체 사건율 4417 밤 452.2 → 낮 462.0 Hz (+2.2 %), 4416 같은 창 448.4 → 450.9 (+0.6 %). 시간별 판 7 (Hz, 07~13 시) : 4416 PMT33 3.6/28.6/59.9/42.1/49.2/44.1/60.3 · PMT12 1.6/4.0/13.4/3.5/5.2/4.3/9.2 ; 4417 PMT33 16.6/55.1/65.6/65.2/38.1/33.4/32.5 · PMT12 3.2/23.3/51.7/44.8/61.7/62.1/62.6. 4416 은 PMT33 한쪽(PMT12 1/6), 4417 은 아침 PMT33 → 11 시부터 PMT12 가 2 배 — 직사광 각도 또는 정전 복구 작업으로 판 7 차광 변화(둘 다 추정).
덱 `https://claude.ai/artifact/PXrDR2QAgELkxQuTjq4NQG` Version 6 : 15·16·17 장 최종 수치('예비'·'15:07 에 최종' 문구 제거, 16 장에 13 시 열 추가, 두 런 같은 창 비), 18 장 결론에 4417 재현 한 줄. PNG 6 장 재업로드. (Version 5 는 files 경로를 `slides/` 로 잘못 넣어 곧바로 6 으로 정정 — 타입 덱의 파일은 `root=dnslides` + `project/slides/…` 키로 넘길 것.) 비교표 `scratchpad/dnslides/compare_4416_4417.tsv` (`dn_4416_vs_4417.sh 13:22 11:00`).
★ 일몰(17:39) 뒤 복귀는 4417 에서 볼 수 없다. 대신 run 4421 (THR 200 · MTHRSM 2, 판 7 짝 ch12+ch13 이 사건의 29.5 % ≈ 860 Hz, §11.227) 의 총 계수율(~2.9 kHz)과 판 7 짝 몫이 일몰 뒤 떨어지는지로 본다 — 18:37 회차 예약은 사용자 결정. 감시 pid 983947 은 11-03 01:30 까지 돌지만 할 일이 없다(세워도 무방).

**남은 것.** ① 현장 : 판 7 전체 차광 점검 1 순위(4416 은 PMT33 쪽, 4417 은 PMT12 쪽이 밝았다), 판 5 PMT18 쪽 함께 ② ~~4417 낮 자료로 PMT33 재현·PMT16 성격~~ ✅ 15:07 (재현 · PMT16 빛 아님 추정) — 일몰 뒤 복귀는 run 4421 계수율로 ③ 차광 수리 뒤 `dn-run.sh` 로 하루 전후 비교 ④ 텐트 안 조도·온도 기록.

#### 11.224 ★★ PDU 원격 전원 재투입으로 4409 사건 복구 · 빛샘 조명 런 4410~4414 (반응 PMT 없음) · 뮤온 데이터 런 4415 (`_all30_thr200_m6`, 24 h 로테이션) (사용자 지시, 11-01 00:3x ~ 01:2x)

정본: `/Data_ssd/LOG/harness/20261101_daq-incident-responder_pdu-powercycle.md` · `20261101_monitor-analyst_lightleak-4410-4411.md`. 수치는 거기서. PDU 도구 `/Data_ssd/LOG/pdu-20261101/pdu.sh` (+ `pdu.params` 0600, `pdu.log`) -- 저장소 반영은 아래 "pdu.sh 저장소 반영" 단락 (`scripts/pdu-power.sh`, a9213f4). 메모리 `pdu-board-power.md`.

**① PDU 로 보드 전원 재투입 (00:38 ~ 00:47).** 4409 사건(§11.223, FADC OVERFLOW)의 처방. 보드 전원이 NETIO PDU 192.168.0.3 (HV 망, USB 랜 어댑터 enp0s20f0u1u4) 에 있다. 채널 1 = FADC, 2 = TCB, 3 = SADC. 웹 API 계정은 `pdu.params` (0600) 에 있다 (사용자가 처음 적어 준 철자는 거부됐고 다른 값이 통했다). 자격증명은 문서에 적지 않는다.
```
00:38:16  off 1 2 3 (동시)         USB disconnect 00:38:22~23
00:38:49  on 2 (TCB)               재열거 00:39:01
00:39:19  on 1 3 (30 s 뒤)         재열거 00:39:28~29, lsusb 3/3
00:39:33  NOTICE_CODE_RUN #1       rc 0, 7 s, FADC ped 3693~3720, SADC ped 439~484
00:40:03  usbreset #1  -> 10 s 더미 런 920 Hz (수십 kHz 빈 트리거 미재현) -> NOTICE #2 -> usbreset #2 -> 확인 런 1: TCB DRAM 8/8 Fail
00:43:17  NOTICE #3 -> usbreset #3 -> 확인 런 2: DRAM 8/8 Fail (계수는 ~915 Hz, USB 오류 0)
00:46:12  usbreset #4 (NOTICE 없이, #3 에 연속) -> 확인 런 3: is aligned 8 / Fail 0, LIBUSB 0, 916 Hz = 합격
00:47:51  감시자 기동 (--run-length 0.0833 --max-cycles 1) -> run 4410
```

**② 조명 런 4410~4414** (설정 `_all30_thr500_m2` 그대로, SADC 30 채널 THR 500 · MTHRSM 2, 5 분 1 사이클). DB 실측 :

| run | 각도 | 시각 | nfadc / tfadc | nsadc | onlbit |
|---|---|---|---|---|---|
| 4410 | 2 | 00:48:02 ~ 00:52:51 | 264,796 / 288.4 s | 264,832 | 1 |
| 4411 | 3 | 00:55:11 ~ 00:59:59 | 263,888 / 288.2 s | 262,848 | 1 |
| 4412 | 4 | 01:02:03 ~ 01:06:52 | 264,092 / 288.3 s | 263,936 | 1 |
| 4413 | 5 | 01:07:28 ~ 01:12:16 | 264,404 / 288.2 s | 264,320 | 1 |
| 4414 | 6 | 01:13:28 ~ 01:18:16 | 264,644 / 288.4 s | 264,320 | 1 |

모두 약 915~921 Hz, PRD 5/5 (4414 포함). 4410 은 DB 계수율 918.2 Hz. 4414 는 분석 전에 사용자가 "해 뜬 뒤 태양빛으로 재점검" 으로 전환해 비교하지 않았다.

**분석 (4410~4413, 기준 = 4407 서브런 0~2 어둠, n≥2 사건만 비교)** : 네 각도 모두 ★(3 배 이상)도 약한 반응(2 배 이상)도 없다. 채널별 비트 Hz 조명/어둠 비율 0.909~1.032, 각도끼리 비교도 |pull| > 4σ 없음. 빈 트리거(n_bit 0)는 어둠 4407 의 16.3 % (186 Hz) 에서 0 % 로 사라졌다.
유일하게 유의한 것은 패널 6 (ch12 PMT 12 · ch13 PMT 33) 이 네 각도에서 같은 크기(−5~−9 %, −6~−14σ)로 **내려간** 것 -- 빛이 아니라 전원 재투입 뒤 기준 이동으로 보나(추정), 재초기화 뒤 어둠 기준 런이 없어 확정 못 함. 빛을 받은 PMT 목록 : 없음 (판별 불가).
권고(분석자) : 빛을 올리되 FADC 계수율이 10 kHz 아래에 머물게 할 것, 다음 조명 런 전에 재초기화 뒤 어둠 런 3 분 하나. 사용자 결정으로 해 뜬 뒤 태양빛으로 재점검 예정. 그림·표 `/Data_ssd/LOG/lightleak-20261031/out4410_4411/`.

**③ 뮤온 데이터 런 4415 (01:22:34 ~, 24 h 로테이션, 다음 교체 11-02 01:22).** 사용자 지시 : "Type A, type B_1, type_B_2 모든 경우를 합쳐서 받아보자, 모든 채널에 대해서 동시 신호가 채널 6개 이상인 경우와 thr 값이 200 으로 모두 설정해서 뮤온 데이터 런을 받자. 날짜별 뮤온 계수 변동을 봐야겠어."
새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr200_m6.config` = `_all30_thr500_m2` 사본에서 SADCT THR 30 채널 전부 200, MTHRSM 2 → 6 (비주석 diff 두 줄). `config/rcterm.params` 백업 `.bak-20261101a`. 감시자 tmux %2, 평소 24 h 로테이션.
검증(실측) : TCB THR 200×30 · MTHRSM(6) · FADC THR 100×4 · is aligned 8 / Fail 0 · LIBUSB/TIMEOUT/OVERFLOW 0 · CONFIG/004415.config 비주석 diff 없음 · DB config 새 파일. 계수율 첫 88 s FADC 408.3 · SADC 408.7 Hz (heartbeat 188 s 시점 ar 409.9 Hz).
감시 `/Data_ssd/LOG/veto-check-4415.sh` (pid 1561742, 비교 4405·4407). threshold-changes.log 01:22 행. `chain_min_rate` 는 100 으로 복귀 (백업 `config/notify.params.bak-20261101-minrate`).
설정 변천 : `_typeB_3` (4403~4405) → `_all30_m2` (4406) → `_all30_thr500_m2` (4407~4414, 빛샘) → `_all30_thr200_m6` (4415~, 뮤온 데이터). 되돌리려면 `cp -p config/rcterm.params.bak-20261101a config/rcterm.params` 뒤 감시자 TERM·재기동.

**교훈**
1. PDU 로 보드 전원 재투입을 원격으로 할 수 있게 됐다 -- §11.119 의 '보드 크레이트 전원 재투입' 단계를 PDU 로 대체한다 (켤 때 TCB 먼저 30 s 뒤 FADC·SADC).
2. 전원 재투입 뒤 DRAM 은 NOTICE 1 회 뒤 usbreset 을 **사이에 NOTICE 없이 두 번 연속** 걸어야 맞았다. NOTICE → usbreset 을 세 번 되풀이해도 안 맞았다 (§11.130 · §11.171 과 같은 모양, 다섯 번째).
3. 재초기화 뒤 빈 트리거(n_bit 0)가 0 % 로 사라졌다 -- 4406~4408 의 빈 트리거 버스트는 초기화 상태 문제였던 것으로 본다(추정).
4. 약한 빛으로는 빛샘 PMT 를 판별할 수 없다 -- 사용자 결정으로 해 뜬 뒤 태양빛 재점검.

**남은 것.** ① 해 뜬 뒤 태양빛 빛샘 재점검 (사용자 결정; 전에 재초기화 뒤 어둠 런 3 분) ② ~~`pdu.sh` 저장소 반영~~ 완료 (a9213f4, 아래) ③ rcterm.params 는 지금 `_all30_thr100_m6` (4416) 이므로 다른 설정은 새 파일 + 전환.

**이어서 (01:2x~01:29) — THR 100 으로 run 4416.** 사용자 : "레이트가 생각보다 높지 않은데? 죽은 채널이 없는지 확인해주고 죽은 채널이 없고 모든 채널의 신호가 정상적이라면 thr 값을 100 으로 낮춰서 데이터를 받자".
- 채널 점검 (읽기 전용, `/Data_ssd/LOG/lightleak-20261031/chanrate.sh --subruns 3 4415`, 표 `out4415/chanrate_4415.tsv`) : run 4415 첫 3 서브런 179.9 s, 73,786 사건 (410.1 Hz). 30 채널 전부 살아 있음 -- Type A ch0~17 비트율 165.6~220.8 Hz (끝 패널 0·8 이 166~172, 가운데 패널 2~5 가 213~221, 짝 PMT 차이 1 % 안), B1 ch18~23 47.7~55.0 Hz, B2 ch24~29 33.9~39.9 Hz. 0 Hz 채널 없음. 총 410 Hz 가 낮은 것은 MTHRSM 6 이 Type A 3 패널 이상 관통 궤적만 남기기 때문(추정).
- 새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all30_thr100_m6.config` = `_all30_thr200_m6` 사본에서 SADCT THR 30 채널 200→100 (비주석 diff 한 줄, MTHRSM 6 그대로). rcterm.params 백업 `.bak-20261101b`. dry-run 확인.
- 01:28:30 감시자 TERM -> run 4415 exit 0 (DB 01:22:46~01:28:30, 344.2 s, nfadc 141,516 · nsadc 141,184, onlbit 1), 고아 0, 포트 비어 있음. veto-check-4415 대기자(pid 1561742)는 4415 가 6 서브런뿐이라 세움.
- 01:29:02 감시자 재기동(tmux %2, 24 h 로테이션) -> run 4416. 검증 : TCB THR 100×30 · MTHRSM(6) · FADC THR 100×4 · is aligned 8 / Fail 0 · LIBUSB·TIMEOUT·OVERFLOW 0 · CONFIG/004416.config 비주석 diff 없음 · DB config 새 파일. 계수율 첫 88 s FADC 447.2 · SADC 446.9 Hz (THR 200 의 408 보다 +10 %). 감시 `veto-check-4416.sh` (비교 4415·4405·4407). threshold-changes.log 01:29 행. 다음 로테이션 11-02 01:29.
- 설정 변천 : `_all30_thr200_m6` (4415, 6 분) -> `_all30_thr100_m6` (4416~, 뮤온 데이터 런). 되돌리려면 `cp -p config/rcterm.params.bak-20261101b config/rcterm.params` 뒤 감시자 TERM·재기동.

**pdu.sh 저장소 반영 (사용자 지시 "pdu.sh 저장소에 넣어줘", 01:3x~01:44) -- 코드 갈래 2 라운드.** code-engineer 6076b41 (`scripts/pdu-power.sh` · `config/pdu.params.example` · `tests/pdu-power.test.sh` 64 · 픽스처 `tests/fixtures/pdu_status_20261101.json` · CLAUDE.md §2/§10 · docs/MANUAL.md §8.1) -> code-reviewer "고치면 승인" (① apierr 가 NETIO 실물 오류 형식 `{"errors":[{code,message,severity}]}` 를 못 봄 -- 거부돼도 로그에 ok · ② bash -x 추적에 비밀번호 노출) -> a9213f4 (errors[] 파싱, code 0·626 성공, fatal 실패, set +x, --noproxy '*', pgrep 없으면 거부, 시험 71/71; 옛 스크립트에 돌리면 7 건 실패) -> 2 라운드 **승인**. 보고서 `/Data_ssd/LOG/harness/20261101_code-engineer_pdu-power.md` · `20261101_code-reviewer_pdu-power.md`.
배포 : 운영 디렉터리 01:43 a9213f4 로 fast-forward, `config/pdu.params` 를 `/Data_ssd/LOG/pdu-20261101/pdu.params` 에서 0600 으로 복사(gitignore 확인). 실물 확인 : `scripts/pdu-power.sh status` -> ch1 FADC ON 53 W 277 mA · ch2 TCB ON 18 W 140 mA · ch3 SADC ON 35 W 250 mA · ch8 ON 3 W (용도 미상) · 4~7 off. `--dry-run cycle` 은 HTTP 0 회로 순서(1 2 3 끔 -> 10 s -> 2 켬 -> 30 s -> 1 3 켬)만 찍음. 수집 중 `off 1` 은 거부(rc 1, 로그 `REFUSED off 1 busy: rcsupervisor rcterm daq tcb`). 사용법 : `scripts/pdu-power.sh status | on N.. | off N.. | cycle [--wait 30] [--dry-run] [--force]`. 옛 `/Data_ssd/LOG/pdu-20261101/pdu.sh` 는 남겨 둠(더 쓰지 않음).

**빛샘 런 채널별 시간 히스토그램 (사용자 지시, 11-02 02:3x, monitor-analyst).** 런 4405(끝 5 서브런, 어둠 참고, 설정 `_typeB_3` 라 ch0~17 ADC 0) · 4406 · 4407 · 4408 · 4410~4414 (4409 는 Event 트리 없음, 제외)의 PRD 를 읽어 채널 30 개 × {트리거 비트 켜짐, pedestal 뺀 S_ADC>50} 의 **1 분 빈(TCB 시각, 런 이어붙임) 과 서브런별** 사건 수/분 히스토그램, 실제 판 1~15 의 두 채널 겹침 + 비(A/B) 캔버스, 요약(전체·빈 트리거·채널×시간 2D)을 **ROOT 파일 하나 + PNG 372 장**으로.
`/Data_ssd/LOG/lightleak-20261031/chanhist_4406-4414/` : `lightleak_chanhist_4406-4414.root`(TDirectory `bit/ adc/ panel/ summary/`, 히스토그램 440 · 캔버스 372) · `png/` · `chan_counts.tsv`(런×채널, 4407 기준 비) · `LLCount.C`(PRD→표) · `LLDraw.C`(표→ROOT+PNG) · `runs.tsv`/`files.txt`(런 추가 시 여기에) · README. 보고서 `/Data_ssd/LOG/harness/20261102_monitor-analyst_lightleak-chanhist.md`.
결과 : 약한 조명 4410~4414 는 4407 기준 비트 0.91~1.03 · ADC 0.94~1.01, 판마다 두 채널 비 0.94~1.05 (반응 채널 없음, §11.224 와 같음). 밝은 빛 4408 은 비트는 그대로(0.82~1.30)이고 ADC>50 만 오름 — **ch13 PMT33(판 7) 32.7 배, 짝 PMT12 는 1.7 배(판 7 두 채널 비 0.05)** = 판 7 의 PMT33 쪽 국소 빛샘 추정 ; PMT7(판 8) 4.3 배 ; Type B 판 10·12·13·14 는 두 채널 함께 6~9 배 ; 판 5(PMT18)·판 15(PMT6) 한쪽만. 빈 트리거 버스트는 4406 첫 분 1.4 M/분→5 분째 3.8 k, 4407 마지막 1 분 431 k, 4408 99 % ; 4405·4410~4414 는 0. 태양빛 재점검 런은 `runs.tsv`·`files.txt` 에 더하고 두 매크로 재실행(약 1 분). 현장 확인 대상 : 판 7 PMT33.
설명 슬라이드 (사용자 지시 "비교그림과 어떤 시간대·어떤 런·어떤 채널인지 슬라이드로", 11-02 03:1x) : 17 장, PNG 18 장 포함 — `https://claude.ai/artifact/KLdMkB227FJxAK844UPMCx` (비공개, 공유는 사용자 몫). 소스 사본 scratchpad `llslides/project/`. 요지 : 빛샘은 11-01 00:11:36 run 4408 의 PMT33(판 7) 32.7 배가 유일하게 뚜렷, PMT18·8·6·7 쪽 한쪽 반응은 2~3 배로 약함, Type B 판 10~14 는 판 단위 4~9 배, Type A 나머지 3 배 바닥, 약한 빛 5 런 반응 없음.

#### 11.223 ★★ VETO 빛샘 점검 세션 — 4405 마감, 4406~4409 (HV 켠 채 어둠·조명 시험), 4409 FADC OVERFLOW 로 대기 (사용자 지시, 10-31 21:49 ~ 11-01 00:31)

정본: `/Data_ssd/LOG/harness/20261031_threshold-change-operator_lightleak.md` (4406~4409 절) · `20261101_monitor-analyst_lightleak-4406.md` · `20261101_monitor-analyst_lightleak-4408.md` · `20261101_daq-incident-responder_fadc-overflow-4409.md` · 도구 `20261031_monitor-analyst_lightleak-tool.md`. 수치는 거기서. 산출물·도구 `/Data_ssd/LOG/lightleak-20261031/`.

**목적.** 사용자: "VETO 이상 점검" — HV 를 켠 채 빛샘을 보려고 MTHRSM 2 로, 모든 비토 채널을 켜고 어둠 10 분을 기준으로 잡고 불을 켠 상태 5 분씩을 받아 튀는 PMT 를 골라낸다.

| run | 시각 | 설정 / 조건 | 결과 |
|---|---|---|---|
| 4405 | ~ 10-31 21:49 | `_typeB_3` | 사용자 지시로 마감 (exit 0, 284.1 Hz, 14 h 14 m) |
| 4406 | 23:49 ~ 23:55 (6 분, 조기 마감) | `_all30_m2` (SADC 30 채널 THR 100, MTHRSM 2), 어둠 | 계수율 44 kHz → 7.5 kHz. PRD 완결. 사용자 "레이트 너무 높다" |
| 4407 | 23:57 ~ 00:02:41 | `_all30_thr500_m2` (THR 500 × 30, MTHRSM 2), 어둠 | 처음 3 분 ~1.1 kHz 안정 → 43.6 kHz 급등 → 30 kHz 가드로 감시자 TERM (exit 0, 345.6 s). PRD 6/6 |
| 4408 | 00:11:36 ~ 00:12:46 (70 s) | 같음, 조명 1 (밝은 빛) | SADC 130~200 kHz, FADC 42 kHz 에서 포화 → TERM. PRD 2/2 (앞 10 s 만, TrgNum 29.8 % 빠짐). 마감 ENDRUN 에 FADC TIMEOUT 1 건 |
| 4409 | 00:23 | 같음, 조명 2 (약한 빛) | STARTRUN 직후 FADC `LIBUSB_ERROR_OVERFLOW` → boot failed (onlbit 0), 자료 없음 |

설정 파일 (모두 `/home/frontend/ConfigFiles/`, 오케스트레이터 작성, 옛 파일 무수정): `VETO_test_9layers_v2_mid3_pidfix_all30_m2.config` — `_all30_m2`(THR 100 × 30, MTHRSM 2) · `…_all30_thr500_m2.config` — THR 500 × 30. 현재 `config/rcterm.params` = `_all30_thr500_m2` (★ 시험용).

**분석 결론 (4406·4407 채널 시계열 · 4408 채널별 비율)**
- 올라갔다 죽은 채널은 없다. SADC 30 채널 모두 정상, 요동은 전부 빈 트리거(n_bit 0, 전 채널 전하 없음) 버스트다. 4406 은 27 kHz → 15 Hz, 4407 은 12 Hz → 24 kHz. 진짜 동시 사건(n ≥ 2) 은 내내 일정 (4406 ~7 kHz, 4407 ~0.9 kHz). 전하가 없으니 빛이 아니라 전자/트리거 경로 잡음으로 추정 (미확정).
- 4405 때 ADC 0 이던 PMT 2·12·19 는 트리거에서 꺼져 있었을 뿐 정상이다. 단독 잡음이 큰 채널은 PMT 25 > 17 > 16.
- 4408 (밝은 빛): 146 kHz 의 99 % 가 빈 트리거. 채널별 비트율 비율 0.82~1.30 (★ 없음). 약한 반응 패널은 11 (PMT 25·23)·13 (PMT 17·16)·PMT 29. 빈 트리거 안 최대 ADC 채널이 PMT 33 (ch13)·PMT 7 (ch14) = 패널 6·7 — 빛이 그쪽으로 들어가되 적분 문턱은 못 넘기고 TCB 카운터 문턱만 넘기는 것으로 추정. 권고: 패널 6·7 (ch12~15) 을 끈 1 분 런으로 출처를 가른다.

**사건 4409 (복구 경과·불합격 사유).** 00:23:42 감시자 restart #1 (자동 메일 both 발송 완료, rc=0), 감시 스크립트가 TERM. 대응자: usbreset #1 → 확인 런 1 은 DRAM 0/8 정렬·포화 (SADC 77~158 kHz) → usbreset #2 → 확인 런 2 는 DRAM 8/8, FADC 50.7 · SADC 53.8 kHz (약한 빛인데도). 그러나 확인 런 ENDRUN 의 마지막 FADC 읽기에서 TIMEOUT 1 건이 나 USB 기준 불합격 → 재기동하지 않고 11-01 00:31 부터 대기. 판정(추정): 보드 고장이 아니라 포화 계수율 (FADC 40~50 kHz) 에서 마감 읽기 TIMEOUT → 다음 부팅 OVERFLOW 로 이어지는 §11.179 와 같은 모양이다. DRAM 은 usbreset 2 회로 풀렸다 (§11.130 · §11.171 에 이어 네 번째 재현).

**새 도구** (`/Data_ssd/LOG/lightleak-20261031/`): `chanrate.sh` (런 간 채널별 비율 · ★ 표시), `TimeChan*.C` (서브런·10 s 빈 채널 시계열), `ChanRate.C` · `PlotTime.C` 등.

**교훈**
1. MTHRSM 2 같은 느슨한 트리거 + 빛은 빈 트리거 폭주를 만들고 FADC ~42 kHz 상한에서 포화해 USB TIMEOUT/OVERFLOW 로 이어진다. 빛샘 시험은 FADC 10 kHz 아래로 빛을 조절하거나 패널 AND 조건으로 할 것.
2. 고계수 런을 마감한 뒤 다음 부팅 전에 usbreset 을 예방으로 걸 것.
3. 10 분·5 분 런은 감시자 `--run-length N --max-cycles 1` 방법이 그대로 유효하다. 30 kHz 가드(§11.198)가 폭주 런을 70 s 만에 끊은 것도 실전 확인.

**남은 것 (사용자 결정).** ① 빛을 FADC 수 kHz 로 줄여 재시도 ② 패널 6·7 을 끈 설정으로 출처 가르기 ③ 보드 전원 재투입 여부 (§11.119). ★ 어느 쪽이든 물리 런 전에 `rcterm.params` 를 시험 설정에서 교체할 것.

#### 11.222 ★★ 그림 45~48 로그판 · 그림 x 축 8-15 시작 · Li/He 끔 · NEOS 의 C-12(¹²B) 배경 조사 · run 4389 격리 (사용자 지시 3 건 + 결정 1 건, 10-18 ~ 10-19 03:2x)

정본: `/Data_ssd/LOG/harness/20261018_monitor-analyst_decomp-log.md` · `20261018_monitor-analyst_xmin0815.md` · `20261018_monitor-analyst_lihe-off-b12.md`. 수치는 거기서.

- **그림 45~48 에 `_log` 판 (y 축만 로그)** — `BuildDaily.C` `DrawDecomposition(logy)`, 선형 판은 바이트 동일. 커밋 7dcbc39. 로그로 보인 것 : 원자로 창 3~7 MeV 는 거의 fast-n(742/914), 배경 뺀 신호 −9 ;
  신호가 음수인 빈 11 개가 3.4~6 MeV 에 몰림(fast-n 지수 모양이 그 구간에서 약간 큼) ; 남는 신호는 n-H 2.2 MeV 와 n-Gd 8 MeV 두 덩이(두 중성자 사건 모양).
- **그림 1~36 의 x 축을 8-15 부터** — 키 `trend_xmin_date`(01~31·59) · `daily_xmin_date`(32~36·62/63, 없으면 trend 값). 자료는 버리지 않고 축만 바꾼다. inset·범례 자리 계산도 새 범위로.
  키가 없으면 산출 바이트 동일(77 파일 cmp 0). 새 `tools/monitor/trend-xmin.sh`, 시험 `tests/monitor-trend-xmin.test.sh` 14. 커밋 58288f7.
  주의 : run 4280(8-14 23:34)이 축 밖, 누적 12/13 은 8-15 에서 누적값부터, 30 번 범례 겹침은 원본부터. 키 설명은 `tools/monitor/README.md`.
- **Li/He 끄기 (사용자 : "이 검출기에서는 검출이 힘들다")** — 스위치 `lihe_enable`(기본 1). 0 이면 daily·metrics 에서 적합·빼기 없음, 신호 = 전체 − 우발 − fast-n, 표 열 0/−1/off,
  웹·시트 `(끔)`, 그림 37~48·51·52·60~63 범례에서 제외, bg-trend 22/23 점 없음. 커밋 b07c38a. 실자료(dst_m2 85 런, 61.2 라이브 일 n-Gd) : 창 3~7 MeV 후보 −0.18 ± 0.53 → **0.63 ± 0.53 /day** (기대 0.20, 0.8σ).
- **NEOS 의 C-12 배경 = ¹²B** (고영주 2017 §5.1 : n+¹²C→p+¹²B, 반감기 20.2 ms, Q 13.37 MeV ; NEOS 는 β 에너지 응답 보정용, IBD 배경 목록 아님, 율 미보고).
  우리 자료(66.3 라이브 일) : 타겟 관통 뮤온(pe>3k) 뒤 6~13 MeV single 의 Δt 에 τ 29.1 ms 고정 성분 **783 ± 253 (3.1σ)**, 역방향 102 ± 225, 전 에너지 환산 21 ± 7 /day, β 스펙트럼 모양 일치(χ²/ndf 25/13),
  13.5~25 MeV 초과 없음 ; τ 를 풀면 7.8 ± 3.9 ms 라 **확정 아님**. IBD 영향 없음(중성자 없고 29 ms ≫ 100 µs, prompt 대 뮤온 29 ms 성분 −0.50 ± 0.43 /day).
  곁들여 : 뮤온 뒤 τ≈2 ms 짧은 성분 111 /day(3~6 MeV, 역방향 없음, 원인 미상 — 포화 뮤온 뒤 회복 또는 지연 중성자 추정) ; n-H 창 후보 −956 /day(fn_norm_mode 2 를 n-H 에 쓴 결과로 추정, 별도 검토 필요) ;
  직전 뮤온 Eq.2 적합은 이 사이트에서 역방향에도 같은 크기의 가짜 성분(모든 쌍 방법이 맞음). 그림 `/Data_ssd/LOG/plots-20261018/b12/`, 스크립트 B12Scan/Fit/Fit2.C.
  **사용자 결정 (10-19 02:5x) : "둘 다 반영, ¹²B 는 아직 프로세스(4d)에 넣지 않는다."**
- **반영 (10-19 02:56~03:19)** — 시험(daily 42/43 — 실패 1 은 기존 `[FN] 줄` 문구 낡음, xmin 14, html 10, publish 13, bgtrend 4, veto 14) → push 998c79b..b07c38a → 운영 pull →
  `config/monitorcuts.params` 에 `trend_xmin_date = 2026-08-15` · `lihe_enable = 0` (백업 `.bak-20261019-xmin-lihe`) → 운영 tools/monitor 의 낡은 ACLiC 산출물(BuildDaily/Metrics/RateTrend/BgTrend `_C.so`·`.d`·`.pcm`, 9-15 임시 dict) 삭제 →
  `/Data_ssd/LOG/apply-xmin-lihe-20261019.sh`(로그 `.log`) : `metrics.sh --list <88 런> --force` → `websummary.sh --force` 03:04~03:15:51 DONE rc 0, `[DRIVE] 63/63`, `[SHEET] 새 행 없음` ;
  웹 폴더 png 65 장 갱신, `45/46_*_log.png` 생성, summary.html `(끔)` 84 칸, daily_summary lihe_stat 전부 off.
  **밟은 것** : 작업 클론 daily.sh 를 운영 디렉터리 cwd 로 부르면 옛 `BuildDaily_C.so` 를 집어 "requires at most 20 arguments" 로 죽는다 — 그래서 운영 .so 를 지웠다. 헤더/코드를 바꾼 뒤엔 운영 쪽 ACLiC 산출물도 의심할 것.
- **run 4389 격리 (websummary 정체 해소)** — 4389 는 HV 미인가로 0 사건(FADC 7 파일 8 kB·entries 0, PRD 영영 불가)이라 게이트가 막아 4390~4393 이 표에 못 오르고 있었다(last_run 4388).
  14 파일을 `badrun/` 으로 격리(README), `badrun.sh --scan --run 4389 --update-list` → 목록 629 런, 범주 aborted. dry-run 게이트가 4389~4393 통과, 다음 막힘은 4394(수집 중). 03:27 cron 회차가 처리할 것.
- **남은 것** : 드라이브 map 에 `_log` 4 장이 없어 구글 사이트에는 아직 안 실린다(자리표시 → `--init` 은 사용자 몫, §11.212) ; 03:27 회차 결과 확인.

- **이어서 (10-19~10-20) — 로테이션 2 회 · run 4396 마감 · 꼬리 격리 · 백업 9 회차 종료.** 사용자 지시 10-20 13:36 "현재 run 중단 부탁해".
  - 10-18 03:37 기동 뒤 로테이션 2 회 모두 정상(10-19 03:37 4394→4395, 10-20 03:38 4395→4396), restart/FATAL 0, USB 오류 0.
  - 13:36:40 감시자(pid 3997349) TERM → 13:36:46 run 4396 exit 0 (cycle 3), daq·tcb 스스로 닫힘, 고아 0, 포트 비어 있음. **재기동 없음 → 수집 대기 상태.** `config/rcterm.params` 는 `_pidfix_all100` (Type A ch0~17 THR 100, MTHRSM 18) 그대로.

| run | 시각 | 사건 / 계수율 | 후처리 |
|---|---|---|---|
| 4394 | 10-18 03:37:49 ~ 10-19 03:37:37 (24 h) | 4,919,480 / 56.9 Hz | FADC 1440 = PRD 1440 (/scratch 로 이동됨) |
| 4395 | 10-19 03:38:04 ~ 10-20 03:37:52 (24 h) | 4,823,204 / 55.8 Hz | FADC 1440 = PRD 1440 (/Data_ssd) |
| 4396 | 10-20 03:38:24 ~ 13:36:40 (9 h 58 m) | 2,012,996 / 35,895.1 s = 56.1 Hz | 꼬리 00598 격리 뒤 FADC 598 = Merged 598 = PRD 598 완결 |

  - **4396 꼬리 00598 (14 초, FADC 652 · SADC 960 사건, 둘 다 열림) 격리** — 4392 때와 다른 이유로 merge 불가: 직전 597 의 carry 가 "다음 SADC 파일 = 00599"(SADC 스트림이 FADC 보다 앞서 00598 을 이미 소비)인데 00599 가 없어 `SADC_004396.root.00599 does not exist` rc=1.
    §5.9 규칙대로 짝 격리(README), `badrun.sh --scan --run 4396 --update-list` → 목록 630 런, 범주 truncated_tail. 손실 14 초.
    **TERM 으로 닫은 런의 꼬리 서브런은 두 모양으로 merge 가 안 된다** — (a) SADC 0 사건(4392) (b) carry 가 존재하지 않는 다음 SADC 파일을 가리킴(4396). 둘 다 처방은 badrun 격리. 자연 로테이션(4394·4395)에서는 안 난다.
  - websummary: last_run 4395 (10-20 04:47 회차), 4396 은 다음 27분 회차가 처리할 것. sheetlog 밀린 런 4396 1 개(완결됐으니 다음 07분 회차).
  - **저장소 서버 백업 9 회차 종료**: 10-18 11:57 RAW 세션 rc 0 → PRD 세션 → 10-18 22:05 종료 code=3 "하드를 다 썼습니다 (런 1,236 개 남음)". 하드 ZK206HAY(/backup_hdd, RENE-RAW-009) · Z4ZBZE0A(/backup_hdd_2, RENE-PRD-007) 모두 100 %(여유 2.0/2.1 G), 실패 0, 이탈 없음(dmesg 마지막 disconnect 10-17 23:32 는 꽂기 전).
    라벨·시트는 cron 이 부여(`docs/BACKUP-DISKS.md` 39 장, RAW-009 19,271 파일 / PRD-007 23,191 파일, 각 1865.6~1865.7 GB). 새 하드 2 장 + `scripts/storage-backup-mount.sh` 로 이어간다.
  - **남은 것**: 다음 런은 사용자 결정(재기동 시 rcterm.params 가 `_pidfix_all100` 임을 확인) · 새 하드 2 장 교체 · 4396 시트 등재/발행 확인.

- **이어서 (10-20 13:4x) — run 4397 = `_all100_noveto5` (Type A 8 패널 AND).** 사용자 지시 10-20 13:4x "VETO_test_9layers_v2_mid3_pidfix_all100_noveto5.config 로 변경해서 run 시작". 정본 `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB.md` 끝 절.
  - 새 파일(사용자 작성 13:41)과 `_all100` 의 비주석 차이는 두 줄 : MTHRSM 18→16, SADCT THR 의 CID 9·10 (ch8·9, PMT 2·18, 패널 4) 100→500000. 즉 패널 4 를 뺀 Type A 8 패널 16 채널 AND. 설정 파일 무수정, `config/rcterm.params` 백업 `.bak-20261020a`(=_all100).
  - 13:43:14 감시자 기동(tmux %2, 24 h 로테이션). 검증 전부 합격 : THR 30 값·PID 설정과 일치, MTHRSM 16/16 · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · CW 400, FADCT 3 · SADCT 65 found, is aligned 8/Fail 0, USB 오류 0 (181 s), CONFIG/004397.config 설정과 diff 없음, DB config `…_all100_noveto5.config`.

| run | 시각 | 설정 | 계수율 |
|---|---|---|---|
| 4397 | 10-20 13:43:14 ~ (24 h, 다음 교체 10-21 13:43) | `_all100_noveto5` (MTHRSM 16) | 첫 181 s FADC 57.9 · SADC 57.9 Hz (4396 평균 56.1 보다 3 % 높음; 끝 패널이 그대로라 기하 수용이 거의 같은 것으로 본다 — 추정, 이상 아님) |

  - 감시 : `/Data_ssd/LOG/veto-check-4397.sh` (pid 510999, 비교 대상 4396). daqerr-watch 는 걸지 않았다(사용자 결정 대기). threshold-changes.log 행 있음.
  - 되돌리려면 `cp -p config/rcterm.params.bak-20261020a config/rcterm.params` 뒤 감시자 TERM·재기동.

- **이어서 (10-21 ~ 10-22) — 로테이션·15:00 예약 정지·run 4400 (`_noveto5_m12`).** 정본 `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB.md` 끝 "이어서 (10-22 17:0x~)" · `/Data_ssd/LOG/stop-run-20261022-1500.log`.
  - run 4397 → 4398(10-21 13:43:45 ~ 10-22 13:43:34, 24 h, nfadc 4,765,172, 55.2 Hz, PRD 1440/1440 완결) → 4399(13:44:05 ~) 로테이션 정상, restart·USB 오류 0.
  - **15:00 예약 정지 (사용자 10-22 08:4x "오후 3시에 run 정지").** 대기 스크립트 `/Data_ssd/LOG/stop-run-20261022-1500.sh`(setsid, cron 아님 — §11.219 의 ROOT 환경 함정 회피) : 15:00 감시자 TERM → 마감 확인 → 꼬리 서브런 postrun → 재기동 없음 → 책임자 메일.
    15:00:08 TERM → 15:00:47 exit 0, 고아 0, 포트 0. DB 4399 : 13:44:05 ~ 15:00:08, 1 h 16 m, nfadc 214,252, 47.0 Hz(4398 보다 15 % 낮음 — 짧은 런·시간 요동으로 추정, 단정 안 함), USB 오류 0. 메일 rc 0(15:01, 스크립트 자동).
  - **4399 꼬리 00076 격리** (FADC 184 · SADC 0 entries). carry 가 존재하지 않는 `SADC_004399.root.00703??` 를 가리켜(로그 "SADC_004399.root.00703 does not exist") merge 불가 — 4396 과 같은 모양. §5.9 대로 짝 격리 → FADC 76 = PRD 76 완결, badrun 목록 631 런.
  - **run 4400 = `_noveto5_m12`.** 사용자 17:03 새 파일 `VETO_test_9layers_v2_mid3_pidfix_all100_noveto5_m12.config` = `_noveto5` 에서 MTHRSM 16 → 12 한 줄(켜진 16 채널 중 12 이상 = Type A 8 패널 중 6 패널 관통). SADC THR 은 noveto5 그대로, 설정 파일 무수정. `config/rcterm.params` 백업 `.bak-20261022a`(=_noveto5).
    17:06:56 기동(24 h, 다음 교체 10-23 17:06). 검증 전부 합격 : THR 30 값·PID 설정과 일치, MTHRSM 12/12 · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · CW 400, FADCT 3 · SADCT 65 found, aligned 8/Fail 0, USB 오류 0 (182 s), CONFIG/004400.config 동일, DB config `…_m12.config`.

| run | 시각 | 설정 | 계수율 |
|---|---|---|---|
| 4398 | 10-21 13:43:45 ~ 10-22 13:43:34 (24 h) | `_noveto5` (MTHRSM 16) | 55.2 Hz (nfadc 4,765,172), 완결 |
| 4399 | 10-22 13:44:05 ~ 15:00:08 (1 h 16 m, 예약 정지) | `_noveto5` | 47.0 Hz (nfadc 214,252), 꼬리 00076 격리 |
| 4400 | 10-22 17:06:56 ~ (24 h, 다음 교체 10-23 17:06) | `_noveto5_m12` (MTHRSM 12) | 첫 182 s FADC 101.8 · SADC 101.9 Hz (4397·4398 의 약 1.8 배 — 끝 패널 한두 장 빠진 궤적이 더해진 것으로 추정, §11.217 과 같은 방향; 기대 범위 안, 이상 아님) |

  - 감시 : `/Data_ssd/LOG/veto-check-4400.sh`(pid 4127350, 비교 대상 4398). daqerr-watch 는 걸지 않았다(사용자 결정 대기). threshold-changes.log 17:11 행. chain_min_rate 는 1 그대로라 rate_low 알림 없음.
  - 되돌리려면 `cp -p config/rcterm.params.bak-20261022a config/rcterm.params` 뒤 감시자 TERM·재기동.
  - 설정 변천 : `_all100` (4394~4396) → `_all100_noveto5` (4397~4399, MTHRSM 16) → `_all100_noveto5_m12` (4400~, MTHRSM 12).
  - ★ tmux `send-keys -t daq:1.2 "<명령>" Enter` 가 'not in a mode' 만 내고 아무것도 안 쳤다 → `send-keys -t %2 -l "<명령>"` 뒤 `send-keys -t %2 Enter` (§10).

**이어서 (10-23~10-25) — 로테이션 2 회 · run 4402 마감 · 백업 10 회차 종료.** 오케스트레이터 실측.
  - 10-22 17:07 기동 뒤 로테이션 2 회 정상(10-23 17:07 4400→4401, 10-24 17:07 4401→4402), restart · USB 오류 0.
  - 사용자 지시 10-25 16:10 "run 종료" : 16:10:18 감시자(pid 4119706) TERM → 16:10:25 run 4402 exit 0 (cycle 3), 고아 0, 포트 0. **재기동 없음 → 수집 대기 상태.** `config/rcterm.params` 는 `_all100_noveto5_m12` (MTHRSM 12) 그대로.

| run | 시각 | 사건 / 계수율 | 후처리 |
|---|---|---|---|
| 4400 | 10-22 17:07:08 ~ 10-23 17:06:56 (24 h) | 8,654,564 / 100.2 Hz | 1440/1440 (/scratch 로 이동됨) |
| 4401 | 10-23 17:07:24 ~ 10-24 17:07:13 (24 h) | 8,850,112 / 102.4 Hz | 1440/1440 (/Data_ssd) |
| 4402 | 10-24 17:07:46 ~ 10-25 16:10:18 (23 h 3 m) | 8,468,884 / 102.1 Hz | 꼬리 `postrun 4402 --from 1378 --to 1382 --heartbeat /dev/null` 로 FADC 1383 = Merged 1383 = PRD 1383 완결 (사건이 있어 격리 없음) |

  - websummary last_run 4401 (4402 는 다음 27분 회차), sheetlog 밀린 런 4402 1 개.
  - 저장소 서버 백업 10 회차 : 10-20 14:49 RAW 세션 → 10-21 01:22 rc 0 → PRD 세션 → **10-21 11:53:49 종료 code=3 "하드를 다 썼습니다 (런 1,098 개 남음)"**. RAW-010(ZK206K3B) · PRD-008(Z4ZCA14T) 둘 다 100 % (여유 2.0 / 2.1 G). 이 회차 전송 실패 · 이탈 0 (dmesg 의 I/O 오류는 10-17 21:54, 9 회차 전 포맷 때). 라벨 · 시트는 cron 이 부여 (`docs/BACKUP-DISKS.md` 41 장, RAW-010 · PRD-008 추가).
  - 남은 것 : 다음 런은 사용자 결정 (재기동 시 rcterm.params 가 m12 임을 확인) · 새 하드 2 장 교체 (뽑기 전 `sudo umount`; ext4 가 아니면 서버 root 에서 mkfs 먼저, 그 뒤 `scripts/storage-backup-mount.sh`).

**이어서 (10-29) — run 4403 (`_typeB_3`, B1+B2 12 채널 MTHRSM 4).** 정본 `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB.md` 끝 "이어서 (10-29 07:3x~)". 10-25 16:10 ~ 10-29 07:35 은 수집 대기(나흘).
  - 사용자 지시 10-29 06:4x "VETO_test_9layers_v2_mid3_pidfix_typeB_3.config 로 run 시작". **오케스트레이터 점검이 SADCT THR 줄이 전부 주석(활성 0 줄)임을 잡아 기동 전에 멈췄다** — 그대로면 CUPDAQ 기본값(THR 50 ×30) + MTHRSM 4 의 잡음 런이었다(10-16 pidfix 때와 같은 실수, 두 번째 재현). 사용자가 07:33 주석을 풀었고 재점검 통과.
  - 새 파일과 `_typeB_2` 의 비주석 차이 : MTHRSM 6→4, SADCT THR CID 19~30(ch18~29, B1 PMT 29 28 11 26 23 25 + B2 PMT 13 21 17 16 6 20) 열두 채널 100, CID 1~18 은 500000. 설정 파일 무수정. `config/rcterm.params` 백업 `.bak-20261029a`(=_noveto5_m12).
  - 07:35:10 감시자 기동(tmux %2, `send-keys -l` + Enter 따로, 24 h 로테이션). 기동 전 lsusb 에 TCB · NKFADC500 · M64ADC 셋 확인, 고아 0, 포트 비어 있음. 검증 전부 합격 : THR 30 값 · PID(pidfix) 설정과 일치, MTHRSM 4/4 · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · CW 400, FADCT 3 · SADCT 65 found, is aligned 8 (delay 5 5 4 5 3 3 3 3) · Fail 0, USB 오류 0 (190 s), CONFIG/004403.config 가 설정과 diff 없음, DB config `…_typeB_3.config`.

| run | 시각 | 설정 | 계수율 |
|---|---|---|---|
| 4403 | 10-29 07:35:10 ~ (24 h, 다음 교체 10-30 07:35) | `_typeB_3` (B1+B2 ch18~29 THR 100 · MTHRSM 4) | daqtime 190.2 s FADC 284.3 · SADC 284.3 Hz (54,056 / 54,016 사건). B1 6 채널 AND(4388, 42.9 Hz) · B2 AND(4391, ~40 Hz) 의 약 7 배 — 12 채널 중 4 이상이라 조건이 훨씬 느슨해서로 추정, 20,000 Hz 경고선과 거리가 멀고 0 도 아니라 이상으로 판정하지 않음 |

  - 감시 : `/Data_ssd/LOG/veto-check-4403.sh`(pid 1370355, 비교 대상 4391 · 4388). daqerr-watch 는 걸지 않았다. threshold-changes.log 07:39 행. 되돌리려면 `cp -p config/rcterm.params.bak-20261029a config/rcterm.params` 뒤 감시자 TERM·재기동.
  - 설정 변천 : `_noveto5_m12` (4400~4402) → 대기 → `_typeB_3` (4403~).

**이어서 (10-30~10-31) — 로테이션 2 회 · run 4405 마감(VETO 점검 위해).** 오케스트레이터 실측.
  - 10-29 07:35 기동 뒤 로테이션 2 회 정상(10-30·10-31 07:35), restart · USB 오류 0.
  - 사용자 지시 10-31 21:49 "veto 이상으로 check 작업 해야하니 현재 run 종료" : 21:49:42 감시자(pid 1368949) TERM → 21:49:46 run 4405 exit 0 (cycle 3), 고아 0, 포트 0. **재기동 없음 → 수집 대기 상태.** `config/rcterm.params` 는 `_typeB_3` (B1+B2 ch18~29 THR 100, MTHRSM 4) 그대로. 정지 사유 : VETO 검출기 이상 점검(현장 작업).

| run | 시각 | 사건 / 계수율 | 후처리 |
|---|---|---|---|
| 4403 | 10-29 07:35:21 ~ 10-30 07:35:10 (24 h) | 25,029,868 / 289.7 Hz | 1440/1440 (/scratch 로 이동됨) |
| 4404 | 10-30 07:35:37 ~ 10-31 07:35:25 (24 h) | 24,977,508 / 289.1 Hz | 1440/1440 (/Data_ssd) |
| 4405 | 10-31 07:35:52 ~ 21:49:42 (14 h 14 m) | 14,552,508 / 284.1 Hz | 꼬리 `postrun 4405 --from 849 --to 853 --heartbeat /dev/null` → FADC 854 = Merged 854 = PRD 854 완결 (격리 없음) |

  - websummary last_run 4404 (4405 는 다음 27분 회차), sheetlog 밀린 런 4405 1 개. 용량 /Data_ssd 3.3 T 여유 · /data 31 T · /scratch 90 T.
  - 사용자에게 안내한 것 : VETO 점검에서 보드 크레이트 전원을 내리면 재기동 전에 `NOTICE_CODE_RUN.sh` → `usbreset` ×2 → 확인 런(`is aligned` 8 줄) 필요(§11.119 · §11.171) ; HV 를 내렸다 올리면 재기동 뒤 계수율로 확인 ; 케이블을 바꾸면 PID 순서(pidfix)가 실제 배선과 맞는지 새 런 TCB 로그로 확인.

#### 11.221 ★★ 백업 9 회차 준비 — 하드 2 장 꽂힘, 마운트+기동을 한 번에 하는 root 스크립트 `scripts/storage-backup-mount.sh` (사용자 지시, 10-17 23:0x ~ 10-18 01:2x)

정본: `/Data_ssd/LOG/harness/20261017_backup-operator_round9.md` · `20261018_code-engineer_backup-mount.md` (1~4 라운드) · `20261018_code-reviewer_backup-mount.md` (1~3 라운드). 수치·판정은 거기서.

**상황.** 사용자 : "서버에 백업하드 2 개 연결했어, 자주 끊기니 끊겨도 마운트 에러 안 나게 마운트해서 백업 돌려줘."
backup-operator 의 서버 읽기 전용 점검 : sdb ST2000DM008 ZK206HAY · sdc ST2000DM006 Z4ZBZE0A, 둘 다 ext4 이고 미마운트, 도는 세션 없음,
code9 배포본 md5 가 저장소와 일치, dmesg 에 `xhci bad transfer trb length` 2 회. root 가 없어 수동 명령 블록을 넘겼고, 사용자가 "그 명령을 자동으로 하는 root 스크립트를 만들어 달라, 단계마다 출력" 으로 이어졌다.
이번 라벨 예상 RAW-009 · PRD-007 (cron 이 자동 부여, §11.204).

**설계 변천 (code-engineer 구현 → code-reviewer 검토 3 라운드 + 설계 변경 1 회).**

| 판 | 커밋 | 내용 | 시험 |
|---|---|---|---|
| 1 | ed69c7b | fstab 에 by-id + `nofail` 로 적고 마운트 | 56 |
| 리뷰 1 | — | "고치면 승인" : ★ `mktemp` 가 실패하면 `cat > /etc/fstab` 이 fstab 을 **비우는** 경로를 재현. 그 밖에 `nofail` 없는 옛 줄, 지난 회차 하드 순서 | — |
| 2 | 6f14e4a | 스테이징 파일 + 검증 + `mv` 로 fstab 갱신, 우리 마운트 지점에 이미 마운트된 하드가 있으면 멈춤 | 73 |
| 리뷰 2 | — | 승인 | — |
| 설계 변경 | — | **사용자 지시 : "fstab 에 적고 재부팅하는 절차 필요 없다, by-id 를 인자로 받아 바로 mount 해라"** | — |
| 3 | 332761c | fstab 기록 전부 제거. 인자 없으면 후보 표 + 복사용 명령, 인자 1~2 개면 `mount -t ext4 /dev/disk/by-id/<이름> /backup_hdd[_2]` 를 직접 | 55 |
| 리뷰 3 | — | "고치면 승인" : 떨어졌을 때 안내에 `e2fsck -f` 가 빠짐 | — |
| 4 | ee1c10c | e2fsck 복원 + 파티션 이름 힌트 | 58 |

오케스트레이터가 diff 를 확인한 뒤 10-18 01:2x 에 push (45fbedc..ee1c10c) · 운영 디렉터리 pull · 저장소 서버에 `.new` + `mv` 로 배포(md5 38fd6a2f 일치, §8). 서버에서 인자 없이 실행해 후보 표와 명령 출력을 확인했다.

**★ 교훈 둘.**
1. root 로 /etc 파일을 고치는 스크립트는 "새 내용을 만들다 실패하면 원본을 비우는" 경로가 가장 위험하다 — 스테이징 파일에 완성한 뒤 검증하고 `mv` 로만 바꾼다. 이번엔 그 설계 자체를 사용자 지시로 없앴으므로(fstab 무기록) 그 위험도 사라졌다.
2. fstab 무기록은 의도다. 하드가 자주 떨어지는 독에서는 부팅 시 자동 마운트가 오히려 유령 마운트(§11.124)의 원인이 되므로, 매번 사람이 by-id 인자로 마운트한다. 재부팅 뒤에도 같은 명령이다.

**사용법 (저장소 서버에서 root 로).**
```
sudo bash /home/frontend/storage-backup-mount.sh                                   # 인자 없음 : 후보 표 + 복사용 명령만 보인다
sudo bash /home/frontend/storage-backup-mount.sh ata-ST2000DM008-2FR102_ZK206HAY-part1 ata-ST2000DM006-2DM164_Z4ZBZE0A-part1
옵션  --dry-run (아무것도 안 바꿈) · --no-start (마운트까지만)
```
단계 [1/7]~[7/7] : 전제(세션 중복 검사, `pgrep -f` 안 씀) · 하드 확인 · 마운트(findmnt 대조) · 권한(chown frontend) · 내용(`ls -A`) · code9 `--only raw/prd --dry-run` · `backup_raw_then_prd.sh` 기동.
마운트 지점은 인자 첫째가 `/backup_hdd`(RAW), 둘째가 `/backup_hdd_2`(PRD). 떨어지면 umount → `e2fsck -f` → by-id 재확인 → 같은 인자로 재실행.
시험 `tests/storage-backup-mount.test.sh` 58 (하드·fstab·자료 무접촉).

**남은 것.**
- **실제 root 실행과 백업 기동은 아직 사용자 몫**이다 (위 명령). 이 기록 시점에 실행 여부는 확인 못 함.
- 기동 뒤 확인 : `ssh store 'tail -c 400 ~/sykim/backup_log/code9.log'` · 메일(세션 시작 알림은 cron 이 낸다, build=NEW) · 시트 `back_up_hdd_log` 새 행과 Disk Label 자동 부여.
- xhci 오류 징후(`bad transfer trb length`)가 보이므로 독이 계속 떨어지면 USB 허브를 거치지 않고 서버 뒷면 포트에 독을 직결할 것을 권고 (§11.123 A, §11.180).
- 메일은 보내지 않았다 (세션 기동 뒤 cron 이 낸다).

**이어서 (10-20) — 9 회차 하드 umount·라벨, 10 회차 시작 (포맷 포함).**
- 14:38 사용자 지시로 9 회차 하드 2 장(RAW-009 ZK206HAY · PRD-007 Z4ZBZE0A, 둘 다 100 %)을 서버 root 셸(tmux 1.4 work space 의 `[root@nfs-server]`)에서 `sync; umount` (rc 0). 담긴 것 : RAW-009 = 002740(서브런 389~)~002787(FADC 0~840 일부) 46 런 19,271 파일, PRD-007 = 002736(PRD 151~)~002790(일부) 50 런 23,191 파일 (상세는 서버 parts_index · .part_manifest).
- 14:42 새 하드 2 장 장착 : sdb ZK206K3B (ST2000DM008) **exFAT**, sdc Z4ZCA14T (ST2000DM006) **ext3**. 읽기 전용 마운트로 확인하니 둘 다 파일 0 (빈 폴더만, 2022~2026 흔적). `storage-backup-mount.sh` 는 ext4 가 아니라서 "쓸 수 있는 하드가 없습니다" 로 정지했다 (설계대로).
- 사용자가 포맷 명령을 이 PC(rocky9) root 에서 쳐서 "does not exist" 로 무해하게 실패 (이 PC 에는 그 장치가 없다). 오케스트레이터가 서버 root 셸에서 `mkfs.ext4 -F -L RENE-RAW-010 …ZK206K3B-part1` · `-L RENE-PRD-008 …Z4ZCA14T-part1` 실행 (사용자가 포맷 의사를 명령 실행으로 표명). mkfs 경고 : Z4ZCA14T 파티션이 512 B 어긋난 정렬 ("very poor performance, (re)-partitioning suggested") — 50 MB/s 상한이라 당장 영향은 작을 것으로 본다(추정), 다음 포맷 때 파티션부터 다시 만들 것.
- 14:49:16 사용자가 서버에서 `bash /home/frontend/storage-backup-mount.sh ata-ST2000DM008-2FR102_ZK206K3B-part1 ata-ST2000DM006-2DM164_Z4ZCA14T-part1` 실행 → 7 단계 전부 OK, `/backup_hdd`=sdb1(RAW-010) · `/backup_hdd_2`=sdc1(PRD-008) 마운트. 14:49:49 RAW 세션(code9 `--only raw`, bwlimit 50M) 시작, 첫 런 002787(full, 서버에 남아 있던 나머지) 전송 중, 사슬이 끝나면 PRD 세션. 로그 `~/sykim/backup_log/mount-and-backup-20261020-144916.log`. **10 회차.** 라벨 RENE-RAW-010 · RENE-PRD-008 은 cron(:37)이 parts_index 로 자동 부여할 예정 (mkfs 라벨과 같게 지었다).
- 꽂을 때 dmesg 에 `xhci bad transfer trb length 112` 1 회 (9 회차와 같은 징후, 그때는 이탈 없이 완주).
- GitHub push 는 자격증명 만료로 막혀 있는지 이 기록 커밋에서 시도 (결과는 보고).

#### 11.220 ★★ GECO(HV 제어) 접속 불가 점검 · typeB 설정 점검 · run 4388 = `_mid3_pidfix_typeB` 24 h 로테이션 (10-16 15:0x ~ 15:3x)

정본: `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB.md`.

**GECO 접속 불가 (읽기 전용 점검, 오케스트레이터).** 원인은 GECO 가 아니라 HV 크레이트(SY4527, 192.168.0.39)로 가는 USB 랜 어댑터 `enp0s20f0u1u4` 의 NetworkManager 프로파일 "프로파일 1"(DHCP, 192.168.0.4 받던 것)이 떨어진 것.
```
NM 로그  11:00:59 root nmtui 가 내림 -> 11:23:34 GUI 로 복귀 -> 11:24:12·11:24:22 frontend 의 nmcli 가 다시 활성화
         프로파일에 interface-name 이 없어 NM 이 저장소 10G 포트 enp3s0f1 에 올리며 USB 어댑터에서 떨어짐
         -> 11:24:24 storage10g 가 되찾음, 이후 프로파일은 어디에도 안 붙음
GECO     15:05:59·15:06:29 두 번 실행 모두 로그인 창 뒤 12~15 s 만에 종료 (연결 실패 추정)
         실행 스크립트 /usr/local/bin/CAENGECO2020 = `xhost +; sudo snap run caengeco2020` (비밀번호는 sudo 의 것)
처방     (사용자, root) nmcli connection up "프로파일 1" ifname enp0s20f0u1u4
재발 방지 nmcli connection modify "프로파일 1" connection.interface-name enp0s20f0u1u4
```
★ 사용자가 두 줄을 실행했는지는 아직 확인 못 함. 곁들여 enp3s0f1 가 14:26~14:56 에 "carrier: link connected" 를 30 회쯤 반복했고 10.0.0.10 은 여전히 ping 불가.

**설정 파일 점검.** 사용자가 만든 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_typeB.config` = pidfix 에서 MTHRSM 18→6, SADCT THR 500000×18 + 100×6 (CID 19~24 = ch18~23, PMT 29 28 11 26 23 25) + 500000×6.
첫 점검에서 **원본 pidfix 의 활성 THR 줄이 15:24 편집 때 주석 처리돼** run 4387 사본과 `#` 한 글자가 달랐다 — 그대로 띄우면 CUPDAQ `SADCTConf` 기본값(fTHR 50 ×30)으로 돌 뻔했다. 사용자가 15:3x 에 주석을 풀었고(이후 004387.config 과 동일 확인), typeB 주석 초안 줄의 `50000` 오타도 고쳤다. rcterm dry-run 통과.

**run 4388 (15:32:48, threshold-change-operator).** rcterm.params 백업 `.bak-20261016g`(= pidfix), 감시자는 평소 명령(24 h 로테이션). 검증(실측):
| 항목 | 결과 |
|---|---|
| TCB SADC THR 30 값 | 500000×18 + 100×6 (ch18~23) + 500000×6, _typeB 와 글자 단위 일치 |
| SADC PID 30 값 | pidfix 와 일치. 100 인 채널 = PMT 29 28 11 26 23 25 |
| TCB config / register | CW 400 · MTHRF 4 · MTHRSM 6 / 6 · TSWF 0 1 0 0 · TSWSM 0 1 0 0 |
| FADC / DRAM | FADCT[mid=3] found @ 3, THR 100×4 / is aligned 8, Fail to align 0 |
| LIBUSB·TIMEOUT·OVERFLOW (첫 3 분) | TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| CONFIG/004388.config · DB config | _typeB 와 diff 없음 · …_pidfix_typeB.config |
| 계수율 (daqtime 184 s, 사건 14,972) | FADC 42.7 Hz · SADC 42.6 Hz |
42.7 Hz 는 Type B 3 장 6 채널 AND 라 4387(Type A, 46.9 Hz)과 비교 대상이 아니다 — 이상으로 판정하지 않음.
감시: `veto-check-4388.sh`(pid 2187629, ★ /scratch 미마운트라 PRD 가 안 생겨 마운트 + postrun 재기동 뒤에야 돈다) · `daqerr-watch-4380.sh` 가 4388 을 따라간다 · 옛 `veto-check-4387.sh`(pid 1352413)는 PRD 를 기다리며 남아 있다(해롭지 않음) · threshold-changes.log 15:33:45 행.
다음 로테이션 10-17 15:32:48. 되돌리려면 `cp -p config/rcterm.params.bak-20261016g config/rcterm.params` 뒤 감시자 TERM·재기동.
**남은 것.** ① 사용자의 HV 망 프로파일 복구 확인 ② /scratch 마운트 + postrun 재기동 ③ chain_min_rate 100 복귀 · 물리 설정 복귀는 시험 뒤 사용자 결정 ④ THRESHOLD-HISTORY.md 는 PRD 뒤 재생.

**이어서 (15:5x~16:1x) — `_typeB_2`(ch24~29) 전환, run 4389 는 0 사건, 16:12 부터 대기.** 정본: `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB2.md` · `/Data_ssd/LOG/harness/20261016_monitor-analyst_ch24-29-4388.md` (산출물 `/Data_ssd/LOG/cosmic-check-4388/`, PRD 작업 폴더 `prd_work*` 는 지워도 된다).
사용자가 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_typeB_2.config` 를 만들었다 (= `_typeB` 에서 SADCT THR 활성 줄만 ch24~29 = CID 25~30, PMT 13 21 17 16 6 20 이 100, 나머지 500000, MTHRSM 6 그대로). 오케스트레이터 점검 통과. 지시 "subrun 30 까지 받아지면 _typeB_2 로 변경해서 받아줘".

| run | 시각 | 설정 | 결과 |
|---|---|---|---|
| 4388 | 15:32:59 ~ 16:04:23 (heartbeat subrun 31 확인 뒤 TERM 16:04:23, exit 0 16:04:45) | `_typeB` / MTHRSM 6 | onlbit 1, nfadc 80,704 / 1881.93 s = 42.9 Hz, nsadc 80,512 / 1877.66 s, FADC·SADC 각 32 파일 (00000~00031), 고아 0, 포트 비어 있음 |
| 4389 | 16:05:24 Running ~ 16:11:54 (TERM, exit 0 16:12:15) | `_typeB_2` (ch24~29) / MTHRSM 6 | **FADC 0 · SADC 0 사건 6.5 분 내내** (daqtime 0, 서브런 7 개 00000~00006 각 8 kB 빈 파일). DB onlbit 0, nfadc 0, runlog `no trigger: typeB_2 (ch24-29 only, MTHRSM 6) gave 0 events in 6.5 min; stopped by user 16:11:54, not physics` |

rcterm.params 백업 `.bak-20261016h`(= `_typeB`) → `_typeB_2`, dry-run 에서 INSERT config · cp 대상 확인, 16:05:13 tmux daq:1.2 (%2) 에서 평소 명령으로 재기동.

**run 4389 검증 (실측) — DAQ 쪽은 정상.**
| 항목 | 결과 |
|---|---|
| SADCT THR (config · register) | 500000×24 + 100×6, 100 = CID 25~30 / PMT 13 21 17 16 6 20, 파일과 일치 |
| PID 30 값 | pidfix 그대로 (38 27 9 24 15 30 4 5 2 18 1 3 12 33 7 10 19 8 29 28 11 26 23 25 13 21 17 16 6 20) |
| TCB MTHRSM / MTHRF / TSWF / TSWSM / CW | 6/6 · 4 · 0 1 0 0 · 0 1 0 0 · 400 (config = register) |
| FADCT / SADCT | mid 3 found @ 3 / mid 65 found @ 4 |
| DRAM | is aligned 8 / Fail 0 |
| LIBUSB · TIMEOUT · OVERFLOW · ERROR | TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| SADC pedestal ch25~30 | 485 457 461 455 451 461 (다른 채널과 같은 범위) |
| CONFIG/004389.config | 새 파일과 diff 없음 |
| 4388 대비 TCB 로그 diff | THR 여섯 자리 이동 + 보정 delay 1 틱뿐 |

**정지.** 사용자 지시 "지금 run 은 일단 멈춰줘" → 오케스트레이터가 16:11:54 감시자 TERM → 16:12:15 run 4389 exit 0, 고아 0, 포트 비어 있음, **재기동 없음 → 수집 대기 상태**. DB 4389 를 onlbit 0 + 위 runlog 로 표시 (시트 제외). veto-check-4389 는 걸지 않음 (자료 없음), `veto-check-4388.sh`(pid 2187629) · `daqerr-watch-4380.sh` 는 그대로. threshold-changes.log 에 4389 행은 작업자가 적음.
★ **rcterm.params 는 지금 `_typeB_2` 를 가리킨다.** 재기동하면 같은 0 사건 설정으로 뜬다. 되돌리기: `cp -p config/rcterm.params.bak-20261016h config/rcterm.params` (= `_typeB`).

**ch24~29 (B2) 신호 분석 (monitor-analyst, run 4388 서브런 0~5, 15,716 사건, 약 360 s, 43.6 Hz + 대조 run 4380 서브런 0~1, 123,602 사건).**
| 묶음 | 채널 | S_ADC 평균 | 최대 | >50 | >100 | 비트 켜짐 |
|---|---|---|---|---|---|---|
| B1 (트리거, 4388) | ch18~23 (PMT 29 28 11 26 23 25) | 391~1,158 (중앙값 251~821) | 15,702~26,100 | 95.9~98.0 % | 95.4~97.9 % | 95.3~97.9 % (6 비트 모두 켜짐 14,371 / 15,716 = 91 %) |
| B2 (질문, 4388) | ch24~29 (PMT 13 21 17 16 6 20) | 0.1~19.8 | 16~37 | 0 | 0 | 0 |
| Type A (4388) | ch0~17 | 0~21 (ch13 만 57.6) | 24~55 (ch13 124) | 0 (ch10 0.24 %, ch13 62.9 %) | 0 (ch13 8.8 %) | 0 |
| 대조 4380 Type A | ch0~17 | — | 11,625~65,592 | — | 23~32 % | 12~31 % |
| 대조 4380 B1 | ch18~23 | — | 28~38 | — | 0 | 0 |
| 대조 4380 B2 | ch24~29 | — | 20~50 (≥50 은 123,602 중 1 건, ch27) | — | 0 | 0 |

B2 여섯 채널 모두 ≥100 인 사건 0, 한 채널이라도 ≥50 인 사건 0. 짝(24·25 / 26·27 / 28·29) 모두 신호 없음이라 'PMT 하나 죽음' 과 '패널째 없음' 을 가를 수 없다.
**판정: 판정 불가 (B1 과의 동시 사건으로는).** 대조 run 4380 에서 B1 은 4388 에서 MIP 봉우리를 냈는데도 Type A 트리거 사건에서 0 이었으므로 '다른 묶음 트리거에서 0' 은 죽음의 증거가 아니다 (세 묶음이 서로의 뮤온 경로에 없거나 4380 때 B1 이 연결·HV 전이었을 수 있음, 추정). ch25 중앙값 0 도 ch8·12·16 처럼 '0 아래 잘림' 꼴이라 죽음의 증거가 아니다 (추정).
**run 4389 의 0 사건 원인 후보 (4388 자료로는 셋을 못 가른다)**: (a) 한 채널 이상이 문턱 100 을 못 넘음 (HV · 케이블 · PMT), (b) B2 세 장이 안 겹쳐 6 채널 AND 가 기하적으로 불가, (c) B2 신호 케이블이 다른 채널에 꽂힘. FADC 는 SWF 0 1 0 0 이라 자체 트리거가 없어 같이 0 이 된다.
**제안 (분석자)**: ① B2 만 THR 100 + MTHRSM 1 (또는 2 = 패널별) 로 1~2 분 받아 채널별 단독 계수율과 S_ADC 를 본다. ② 현장에서 B2 HV · SADC ch24~29 케이블 · 세 장의 적층 확인. 표본은 '0' 판정에는 충분하나 효율 같은 정량은 아니다.
**후속 (16:4x, 사용자 확인):** "방금 run 은 HV 를 조정하지 않은 run 이어서 잘못된 run 이었다. HV 를 조정했으니 다시 시작해 달라" — 원인 후보 (a) HV 미인가가 맞았다 (위 '판정 불가' 는 분석 시점의 판정). `_typeB_2` 그대로 감시자 재기동 (새 런 ≥ 4390, 검증은 후속 기록).
**남은 것.** ① B2 확인 뒤 `_typeB_2` 재시도 또는 `_typeB` 복귀 결정 (사용자) ② HV 망 프로파일 복구 확인 (미확인 유지) ③ /scratch 미마운트 지속 (postrun 정지, veto-check-4388 은 PRD 대기) ④ 16:11:54 TERM 은 사용자 지시로 오케스트레이터가 보냄.
**이어서 (16:1x~, HV 조정 뒤 재기동) — run 4390.** 정본: `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB2.md` 끝 "이어서 (16:1x~, HV 조정 뒤 재기동) — run 4390" 절. 사용자가 ch24~29 PMT(13 21 17 16 6 20) 의 HV 를 조정한 뒤 재시작을 지시했다.

| run | 시각 | 설정 / MTHRSM | 결과 |
|---|---|---|---|
| 4390 | 16:16:28 ~ 16:47:43 (사용자 지시로 subrun 30 까지 받고 16:48:06 종료, 아래 마감 단락) | `_typeB_2` (파일 무변경, ch24~29 만 THR 100) / MTHRSM 6 | 검증 전부 합격 : THR 30 값 · MTHRSM 6/6 · FADCT 3 · SADCT 65 · is aligned 8 · USB 오류 0 · CONFIG/004390.config diff 없음 · DB config `…_typeB_2.config`. 계수율 daqtime 182.9 s 에 FADC 40.2 Hz (7,356 사건) · SADC 40.3 Hz (6,784 사건), 4388(`_typeB`) 42.9 Hz 와 비슷 |  ★ 사용자 확인(16:5x) : ch18~29 HV 가 전부 켜진 채 받은 잘못된 런 (B1 ch18~23 포함). DB runlog 에 HV 메모 덧붙임
| 4391 | 16:51:19 ~ 20:13:55 (사용자 지시로 감시자 TERM 20:13:54, exit 0 20:14:15) | `_typeB_2` (파일 무변경) / MTHRSM 6 | 검증 전부 합격. onlbit 1, nfadc 487,136 / 12,157.6 s = 40.1 Hz, nsadc 486,656, FADC 203 파일, USB 오류 0, PRD 203/203 완결 (꼬리 200~202 는 postrun.sh 수동) |
| 4392 | 20:16:16 ~ 10-17 12:18:34 (사용자 지시로 감시자 TERM, exit 0, 16 h 2 m, 40.9 Hz, onlbit 1; 이후 대기) | `_typeB` (B1, ch18~23) / MTHRSM 6 | 검증 전부 합격 (아래 4392 단락). FADC 40.08 · SADC 40.12 Hz (192 s) |
| 4393 | 12:23:19 ~ 10-18 03:33:09 (사용자 지시로 감시자 TERM, exit 0, 15 h 10 m, 40.1 Hz, onlbit 1; 이후 대기) | `_typeB_2` (B2, ch24~29) / MTHRSM 6 | 검증 전부 합격 (아래 4393 단락). FADC 40.2 · SADC 40.4 Hz (181 s) |

run 4389 의 0 사건 원인은 HV 미인가로 확정(사용자 확인). 감시 `veto-check-4390.sh`(pid 2287851, 4388 과 패널 비교, PRD 는 /scratch 마운트 뒤) · `daqerr-watch-4380.sh` 가 4390 을 따라감. threshold-changes.log 16:21 행(설정 변경 없음·HV 조정 뒤 재시작). 메일은 정상 재기동이라 책임자에게만.

**run 4390 마감 (16:47~16:48, 사용자 지시 "subrun 을 30 까지만 받고 이번 run 종료시켜줘").** 16:47:43 heartbeat subrun 31 확인 → 감시자(pid 2281020)에 TERM 1 회 → 16:48:06 run 4390 exit 0, phase=ended. daq·tcb 는 16:48:09 스스로 닫힘(TCB 로그 "all ADCs are closed"), 고아 0, 7809/7814/7815 비어 있음.
DB 4390 : 16:16:39 ~ 16:47:43, onlbit 1, nfadc 75,120 / 1,863.89 s = 40.3 Hz, nsadc 75,008. FADC·SADC 파일 각 32 (00000~00031). TCB·FADCDAQ·SADCDAQ 로그 LIBUSB/TIMEOUT/OVERFLOW 0.
★ **재기동 없음 → 수집 대기 상태.** `config/rcterm.params` 는 `_typeB_2` 그대로 (백업 `.bak-20261016h` = _typeB) — 다음 런은 사용자 결정, 재기동 시 설정 확인. veto-check-4390(pid 2287851)·4388·4387 대기자와 daqerr-watch-4380 은 그대로.
오늘 Type B 시험 자료 : run 4388 (B1, ch18~23, 31.4 분, 42.9 Hz) + run 4390 (B2, ch24~29, 31.1 분, 40.3 Hz). 4389 는 HV 미인가 0 사건(onlbit 0). /scratch 미마운트라 후처리·veto 비교는 마운트 뒤.

**이어서 (16:5x~, ch18~23 HV 끈 뒤 재기동) — run 4391.** 정본: `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB2.md` 끝 "이어서 (16:5x~, ch18~23 HV 끈 뒤 재기동) — run 4391". 사용자 16:5x : "방금 run(4390) 은 ch18~29 HV 가 모두 켜져 있었다(잘못 받은 run). ch18~23 은 이제 껐다. 기록하고 다시 시작해 달라." 설정 파일은 바꾸지 않았다.
- DB 4390 runlog 에 HV 메모("ch18-29 PMT HV were all ON …")를 덧붙였다. onlbit 은 1 그대로 → 시트 자동 등재 대상이다. 시트에서 뺄지(onlbit 0 으로) 는 사용자 결정 대기.
- 16:51:05 tmux daq:1.2 에서 평소 명령으로 감시자 기동(24 h 로테이션, notify/recover 켜짐), 16:51:19 run 4391 Running (rcterm pid 2352975).
- 검증 전부 합격 : SADCT THR 500000×24 + 100×6 (CID 25~30) 파일과 일치 · MTHRSM 6/6 · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · FADCT mid 3 · SADCT mid 65 · is aligned 8 / Fail 0 · LIBUSB·TIMEOUT·OVERFLOW 180 s 동안 0 · CONFIG/004391.config 와 파일 비주석 diff 없음 · DB config `…_pidfix_typeB_2.config`.
- 계수율 daqtime 180.1 s : FADC 7,324 사건 40.7 Hz · SADC 6,848 사건 40.7 Hz. 4390 의 40.3 Hz 와 1 % 차 — 트리거가 ch24~29 만 쓰므로 B1 HV 유무가 계수율에 안 나타난 것과 맞는다(추정).
- 감시 : `veto-check-4391.sh`(pid 2359818, 비교 대상 4390, PRD 는 /scratch 마운트 뒤) · `daqerr-watch-4380.sh` 가 4391 을 따라감. threshold-changes.log 16:55 행(설정 변경 없음, 4390 이 HV 전부 켜진 채였음 명시).
- 오늘 Type B 런 : 4388 = B1 (ch18~23 트리거, 42.9 Hz, 31 분) · 4389 = HV 미인가 0 사건(onlbit 0) · 4390 = B2 트리거이나 ch18~29 HV 전부 켜짐(잘못 받은 런, 40.3 Hz, 31 분) · 4391 = B2 (ch24~29 만 HV, 40.7 Hz, 진행 중).
- 남은 것 : run 4390 시트 제외 여부 결정 · /scratch 마운트 뒤 postrun → veto-check-4391 이 4390 과 비교.

**이어서 (16:5x~17:1x) — /scratch IPv6 임시 마운트 · postrun 재기동 · 4380~4390 재처리.**
- 진단 : 저장소 서버 10G 포트는 살아 있었다. IPv6 이웃 탐색(`ping -6 ff02::1%enp3s0f1`)에 fe80::6d1:5790:50e6:201c (MAC 44:49:88:0d:5c:25)가 0.05 ms 로 응답, `nmap -6` 로 111 rpcbind · 2049 NFS 열림(syn-ack), ssh 22/7777 은 IPv6 에 없음(conn-refused), `showmount -e` 가 `/data *`.
  반면 IPv4 10.0.0.10 은 ARP INCOMPLETE, port.rx_unicast 0~2 — §11.133 과 같은 모양(서버 ens6f1 의 IPv4 프로파일이 안 올라온 것으로 보임, 추정). enp3s0f1 carrier 가 14:26~14:56 에 31 회 "link connected" 반복(서버 쪽 작업 흔적, 추정). 이 PC 설정은 손대지 않았다.
- 사용자가 17:03 에 `sudo mount /scratch`(IPv4)를 쳤으나 굳어 Ctrl-C 로 빠졌고, 17:0x 에 **IPv6 링크로컬로 임시 마운트** 성공 :
  `sudo mount -t nfs -o vers=4.2 '[fe80::6d1:5790:50e6:201c%enp3s0f1]:/data' /scratch` → 140T, 사용 51T, 여유 83T (38 %).
  ★ 임시다 — 서버 재부팅 시 링크로컬 주소가 바뀔 수 있다. 정석은 서버 콘솔에서 `nmcli con up ens6f1` 로 10.0.0.10 을 복구한 뒤 `umount` → fstab 마운트. fstab 의 /scratch 줄은 여전히 `nofail` 이 없다(§11.133 에서 넣은 것이 되돌아간 상태) — 수정 명령을 사용자에게 안내했고 실행 여부는 확인 못 함.
- 17:07:00 postrun 을 tmux daq:1.3(%3) 에 평소 명령으로 재기동(`scripts/postrun.sh --follow --jobs 3 --lag 3 --rawroot /Data_ssd/RAW --log-fallback /scratch/LOG`, pid 2386789). run 4391 서브런 0 부터 따라붙어 서브런당 1 초(40 Hz 라 파일이 작음).
  chainwatch --status 17:07:55 : /scratch 마운트됨 · postrun · dataflow 살아 있음, chain_down 카운터 216(해소되면 자동으로 '해소' 로그).
- `--follow` 는 heartbeat 의 런만 따르므로 /scratch 가 없던 동안의 런(4380~4390, FADC 합 786 파일, PRD 0)은 별도 : `/Data_ssd/LOG/reprocess-4380-4390.sh`(setsid, 로그 `.log`)가 작은 런부터 순서대로
  `postrun.sh R --from 0 --to N --rawroot /Data_ssd/RAW --log-fallback /scratch/LOG --jobs 2 --nice 15`(nice 15 · ionice -c2 -n7). 4389 는 HV 미인가 빈 런(8 kB 파일)이라 제외. 17:08 시작, 4380 서브런당 ~6 s.
  끝나면 websummary(:27) · sheetlog(:07) · veto-check 대기자(4387 · 4388 · 4390 · 4391)가 차례로 돈다.
- 메일 : chain_down 은 15:15 와 16:20 에 전문가 목록 + 책임자로 나갔고(rc=0), resumed(run 4388 15:40, run 4390 16:20)도 나갔다. 17:0x~17:2x 의 chain_down 해소/resumed 는 `/Data/LOG/daq-notify.log` 에 기록이 **없다**(확인 시점 마지막 기록이 16:20) — 이 세션은 메일을 보내지 않았다.
- **곁들여 확인 : GoodRuns 시트 Y2026B 탭이 358 행으로 꽉 차**, `append_runs.py` 가 359 행 쓰기에서 `exceeds grid limits` 로 매시 07분 실패 메일(13:07 · 14:07 · 15:07 …)을 낸다. 원인 확정, 조치(시트에 빈 행 추가 또는 코드 수정)는 사용자 결정 대기.

**이어서 (17:2x~20:2x) — 재처리 완료 · run 4391 마감 · run 4392 (`_typeB` 재개).** 정본: `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB.md` 끝 "이어서 (20:1x~) — run 4392".
- 재처리 : `reprocess-4380-4390.sh` 가 17:27:54 에 전부 끝(rc 0). 4380~4388 전 런 FADC = PRD, dataflow 가 이미 `/scratch/RAW` 로 옮김. 4390 은 PRD 32/32 (`/Data_ssd`).
- 사용자 지시 "지금 받고 있는 런 종료" → 20:13:54 감시자 TERM → 20:14:15 run 4391 exit 0. DB 16:51:17~20:13:55, onlbit 1, nfadc 487,136 / 12,157.6 s = 40.1 Hz, nsadc 486,656, FADC 203 파일, USB 오류 0.
  `postrun --follow` 는 `--lag 3` 이라 꼬리 200~202 를 못 하므로(§6 백로그 그대로) `postrun.sh 4391 --from 200 --to 202 --heartbeat /dev/null` 로 마무리 → PRD 203/203 완결. `runcheck.sh` 는 heartbeat `run=` 만 봐서 "수집 중" 으로 답함(같은 백로그). 이로써 **4380~4391 전부 PRD 완결.**
- 10.0.0.10 점검 : 17:24~17:26 arpwatch(`/Data_ssd/LOG/arpwatch-20261016.log`) — 이 포트(enp3s0f1)로 들어온 ARP 브로드캐스트 0, 10.0.0.10 이웃 60 회 모두 FAILED. 사용자는 서버 콘솔에서 `nmcli con up ens6f1` 을 쳤고 "서버에서 10.0.0.11 로 ping 이 간다" 고 하나, 이쪽에서는 서버의 ARP 요청·응답이 전혀 안 보임 → 10.0.0.10 이 이 케이블의 포트가 아닌 다른 포트에 붙어 있을 가능성(추정, 확인 못 함). 서버의 `ip -br addr` · `ip route get 10.0.0.11` 출력 대기. `/scratch` 는 IPv6 임시 마운트 그대로.
- 사용자 지시 "다시 `_typeB` 로 변경해서 run 시작" → `rcterm.params` 백업 `.bak-20261016i`(= `_typeB_2`), config= `_typeB`(결과가 `.bak-20261016h` 와 바이트 동일), 20:16:16 감시자 기동(tmux %2, 24 h 로테이션) → **run 4392**.
  검증(실측) : SADCT THR CID 19~24 (PMT 29 28 11 26 23 25) = 100 · 나머지 500000 파일과 일치 · PID pidfix 순서 · MTHRSM 6/6 · MTHRF 4 · TSWF/TSWSM 0 1 0 0 · CW 400 · FADCT mid 3 · SADCT mid 65 · is aligned 8 / Fail 0 · LIBUSB·TIMEOUT·OVERFLOW 192 s 동안 0 · CONFIG/004392.config 동일 · DB config `…_pidfix_typeB.config`.
  계수율 daqtime 192.3 s : FADC 40.08 Hz · SADC 40.12 Hz (7,708 / 7,488 사건). 4388(`_typeB`)의 42.9 Hz 보다 7 % 낮으나 0 이 아니므로 B1 HV 는 걸린 것으로 본다(추정, HV 직접 확인 안 함).
- 감시 : `veto-check-4392.sh`(pid 3019903, 비교 대상 4388, 출력 `veto-check-4392.log`) · `daqerr-watch-4380.sh` 가 20:16:22 에 4392 를 잡음. threshold-changes.log 20:20 행. 다음 로테이션 10-17 20:16:16. 되돌리려면 `cp -p config/rcterm.params.bak-20261016i config/rcterm.params` 뒤 감시자 TERM·재기동.
- 오늘 런 : 4388 B1 15:32~16:04 (42.9 Hz) · 4389 HV 미인가 0 사건 · 4390 잘못 받은 런(HV 전부 켜짐) 16:16~16:47 · 4391 B2 16:51~20:13 (40.1 Hz) · 4392 B1 20:16~ (40.1 Hz).
- 남은 것 : 서버 `ip -br addr` 출력 → 10.0.0.10 복구 후 정식 마운트 · 시트 Y2026B 행 부족(sheetlog 매시 실패 메일) · run 4390 시트 제외 여부 · 4392 의 PRD 뒤 veto-check-4392 비교.

**이어서 (10-17 12:1x) — run 4392 마감 · 꼬리 00962 격리.** 사용자 지시 "현재 run 종료시켜줘".
- 12:18:34 감시자(pid 3017456) TERM → 12:18:42 run 4392 exit 0, daq·tcb 스스로 닫힘, 고아 0, 포트 비어 있음. **재기동 없음 → 수집 대기 상태.** `config/rcterm.params` 는 `_typeB`(B1 ch18~23) 그대로 — 다음 런은 사용자 결정.
- DB 4392 : 10-16 20:16:27 ~ 10-17 12:18:34 (16 h 2 m), onlbit 1, nfadc 2,359,908 / 57,725.5 s = 40.9 Hz, nsadc 2,359,104. TCB·FADCDAQ·SADCDAQ USB 오류 0. 어제 밤 이후 rcsupervisor.log 에 restart 없음.
- 후처리 : postrun --follow 가 PRD 960 까지. 꼬리 `postrun.sh 4392 --from 958 --to 962 --heartbeat /dev/null` → 960·961 완료, **962 는 merge rc=1 (ZOMBIE 표시)**. 진단 : 00962 는 TERM 때 생긴 3 초 꼬리(FADCDAQ 로그 12:18:33 opened → 12:18:36 closed).
  FADC 00962 = AbsEvent 100 개(110,587 B), SADC 00962 = AbsEvent **0 개**(7,958 B, 헤더뿐). 둘 다 ROOT 로 열림(zombie 0, keys 1)이나 SADC 에 사건이 없어 merge 가 구조적으로 불가 → PRD 를 만들 수 없음.
  §5.9 대로 짝을 함께 `badrun/` 으로 격리(`mv -T`, 같은 파일시스템, README.txt 작성) → **FADC 962 = SADC 962 = Merged 962 = PRD 962 완결.** `badrun.sh --scan --run 4392 --update-list` → 범주 `truncated_tail`, 목록 628 런(사본 `docs/BADRUNS.md` 는 `--export` 로 재생성). 물리 손실은 마지막 3 초의 FADC 100 사건뿐(SADC 가 없어 분석 불가였음).
- ★ 교훈 후보 : §5.9 의 '열리는 파일은 격리하지 않는다' 는 재처리 가능성을 전제한 규칙인데, SADC 가 0 사건인 꼬리는 열려도 merge 가 안 된다. badrun.sh 의 3 단계 판정은 '열리는가' 만 보므로 이런 꼬리를 `gap` 으로 분류해 영영 미완결로 둔다 — 'SADC entries 0' 을 bad_raw 로 치는 보강이 백로그(§6). run 4391 의 꼬리(1 분 남짓)는 사건이 있어 정상 처리됐다.
- 시트 행 부족 수정은 아래 '이어서 (10-17 12:2x)' 로 완료

**이어서 (10-17 12:2x) — 시트 행 부족 수정·배포·13 런 등재.** 정본 `/Data_ssd/LOG/harness/20261017_code-engineer_sheet-rowlimit.md` · `20261017_code-reviewer_sheet-rowlimit.md`.
- 원인 : Y2026B 그리드가 358 행에서 꽉 찬 채 `append_runs.py` 가 범위(A359:…)를 써서 `exceeds grid limits` (400). 10-16 13:07 부터 매시 실패 메일.
- 수정 : 사용자 지시 "코드 고쳐서 해결" -> code-engineer 커밋 **18d9529** (`tools/sheetlog/sheet_grid.py` `ensure_rows(ws,last_row,commit,margin=20)`; `append_runs.py` 추가 경로에 범위 쓰기 전 호출 + 되대조(기존 행 불변 · 새 행 Run 셀, 어긋나면 exit 3);
  `rebuild_backup_sheet.py` A1 통째 쓰기 앞에도. `--insert`/`publish_google.py`/`append_backup_rows.py` 는 insert_row/append_rows 라 API 가 그리드를 늘려 미수정). 시험 `tests/sheet-grid.test.sh` 9 신설, thr-prefix 28 · backup-sheetlog 60 · backup-rebuild 66 통과.
- 검토 : code-reviewer **승인**(막는 지적 없음). 고치기 전 코드로 시험이 운영과 같은 400 으로 실패함을 재현, 실제 Y2026B 를 읽기 전용으로 확인(row_count 358 · col_count 21).
- 배포 : 12:24 work-web push(b4f4686..8c28012) -> 운영 `git pull --ff-only` 성공. 등재 : `sheetlog-auto.sh --dry-run` 13 런 미리보기 -> `--force` 12:24:52 **[OK] 13 런 -> A359:S371** (되대조 통과).
  런 : 4379 4380 4381 4382 4383 4384 4385 4386 4387 4388 4390 4391 4392 (4389 는 onlbit 0 으로 제외, 4390 은 사용자 "일단 놔둬" 로 onlbit 1 그대로 등재). `--status` 밀린 런 0. Description 접두어는 규칙대로 붙음.
- 메일 : `/Data/LOG/daq-notify.log` 12:24:52 sheetlog 사건 `시트에 13 런 등재 -- A359:S371`, 12:24:56 **mail rc=0** (책임자). 마지막 실패 메일은 12:07:10. 이 기록 작업에서 메일은 따로 보내지 않았다.
- 리뷰 후속 4 건(막지 않음)은 §6 작업 6 백로그에 올렸다.

**이어서 (10-17 12:2x~) — run 4393 (`_typeB_2` 재개).** 정본 `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB2.md` 끝 "이어서 (10-17 12:2x~) — run 4393 (_typeB_2 재개)". 사용자 지시 "4392 가 _typeB 였다면 _typeB_2 로 변경해서 run 시작".
- `rcterm.params` 백업 `.bak-20261017a`(= `_typeB`) -> config= `_typeB_2` -> dry-run 확인 -> 12:23:19 run 4393 기동 (24 h 로테이션, 다음 교체 10-18 12:23).
- 검증(실측) : SADCT THR CID 25~30 (PMT 13 21 17 16 6 20) = 100 · MTHRSM 6/6 · FADCT mid 3 · SADCT mid 65 · is aligned 8 · USB 오류 0 (181 s) · CONFIG/004393.config 동일 · DB config `…_pidfix_typeB_2.config`.
- 계수율 daqtime 180.8 s : FADC 40.2 Hz · SADC 40.4 Hz. 4391(같은 설정) 40.7 Hz 와 1 % 차 -- HV ch24~29 인가로 보임(추정, 계수율로만).
- 감시 : `veto-check-4393.sh`(pid 1456665, 4391 과 비교; PRD 는 postrun 이 따라온 뒤) · `daqerr-watch-4380.sh` 가 4393 을 따라가나 48 h 상한이라 10-17 23:08 경 스스로 끝난다(추정) -- 이후 새 감시 여부는 결정 필요. threshold-changes.log 12:27 행.
- 시트 : 13 런(4379~4392, 4389 제외) 등재 완료 (위 12:2x 단락).
- 오늘 런 : ... 4392 B1 20:16~10-17 12:18 (40.9 Hz) · 4393 B2 12:23~ (40.2 Hz).

**이어서 (10-17 22:1x~22:50) — 10.0.0.10 원인 = 서버 IP 중복 할당, 정식 마운트 복귀.**
- 22:14 사용자 "서버 10.0.0.10 에서 ping 을 계속 보내는데 왜 여기선 안 가나, 네트워크 카드 이상 없나". 10 초 창 실측(이 PC) :

| 항목 | 실측 |
|---|---|
| IcmpInEchos 변화 | 0 (어느 인터페이스로도 안 들어옴) |
| enp3s0f1 rx 프레임 | 0 |
| port.rx_broadcast 누적 | 8 그대로 (서버의 ARP 요청 없음) |
| 우리 tx_broadcast | 991 → 997 (송신 정상) |
| arping 3 회 | 응답 0 |
| 링크 | 10 Gb Full, 오류 0 |
| IPv6 피어 44:49:88:0d:5c:25 | 응답, NFS 흐름 |

  결론 보고 : "10.0.0.10 이 이 케이블 반대편 포트에 없다" → 서버 `ip -br link/addr` · `ip route get 10.0.0.11` 요청.
- 22:3x 사용자 확인 : **서버에서 10.0.0.10 을 다른 네트워크(다른 인터페이스)에도 할당해 충돌**하고 있었다. 사용자 지침(영구) : 같은 질문이 또 나오면 서버에 동일 IP 를 할당한 실수가 있는지 확인하라고 조언할 것 (메모리 `storage-link-duplicate-ip.md`). ★ 저장소 링크가 IPv4 로만 죽고 IPv6 는 살아 있으면 서버의 같은 IP 중복 할당부터 확인.
- 22:40 10.0.0.10 ping 0.33 ms 복귀, ARP 44:49:88:0d:5c:25, showmount `/data *`.
- 정식 마운트 교체 : 22:41 postrun(pid 2386789)·dataflow(pid 140204)를 셸 PID TERM 으로 세움(dataflow 는 `sleep 600` 자식 때문에 trap 이 안 돌아 그 sleep 만 TERM → 즉시 종료), `fuser -vm /scratch` 비어 있음 확인 → 사용자(root)가 `umount /scratch` → fstab 줄을 `defaults,nofail,x-systemd.mount-timeout=30` 으로 → `mount /scratch` (10.0.0.10:/data, nfs4.2, 140T/51T 사용).
  22:48 postrun(pid 3095497)·22:49 dataflow(pid 3100104)를 tmux 1.3/1.5 에 평소 명령으로 재기동, 4393 서브런 즉시 따라붙음(FADC 626/PRD 623), chainwatch 셋 다 살아 있음. 수집 run 4393 은 무영향.
- tmux : 어제 nmtui 종료로 사라졌던 "work space" pane 을 13:5x 에 다시 만들어(`split-window -v -b -p 70`, `daq-layout.sh` 정규화) 원래 5 pane 배치(1.4 work space, 1.5 dataflow) 복구.
- 메일 : 보내지 않음 (복구 완료, chainwatch 자동 메일로 충분).

**이어서 (10-18 03:3x) — run 4393 마감.** 사용자 지시 10-18 03:33 "현재 run 종료 시켜줘".
- 03:33:09 감시자(pid 1455485) TERM -> 03:33:20 run 4393 exit 0, daq·tcb 스스로 닫힘, 고아 0, 포트 비어 있음. **재기동 없음 -> 수집 대기 상태.** `config/rcterm.params` 는 `_typeB_2` (B2 ch24~29) 그대로.
- DB 4393 : 2026-10-17 12:23:30 ~ 10-18 03:33:09 (15 h 10 m), onlbit 1, nfadc 2,189,616 / 54,577.0 s = 40.1 Hz, nsadc 2,188,800. TCB·FADCDAQ·SADCDAQ USB 오류 0.
- 후처리 : postrun --follow 907 까지, 꼬리 `postrun.sh 4393 --from 905 --to 909 --heartbeat /dev/null` 로 **FADC 910 = Merged 910 = PRD 910 완결**. 마지막 파일 00909 는 사건이 있어(FADC 1,420 · SADC 2,048 entries) 4392 때와 달리 정상 처리됨 -- 꼬리 문제는 TERM 순간 파일이 몇 초짜리로 잘릴 때만 난다.
- 서버 백업 9 회차 RAW 세션(01:51 시작, §11.221)은 그대로 도는 중(수집과 무관). 그 밖에 오늘 밤 사건 없음.

**이어서 (10-18 03:3x~) — run 4394 (`_pidfix_all100`).** 정본: `/Data_ssd/LOG/harness/20261016_threshold-change-operator_typeB.md` 끝 "이어서 (10-18 03:4x~) — run 4394 (_all100)". 사용자 지시 10-18 03:3x "VETO_test_9layers_v2_mid3_pidfix_all100.config 으로 변경해서 다시 run 시작".
- 새 파일(사용자 작성 03:32) `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_pidfix_all100.config` = `_pidfix` 에서 SADC THR 활성 줄만 `100×18 (ch0~17 Type A) + 500000×12` 로 (옛 266 201… 줄은 주석). MTHRSM 18 · MTHRF 4 · SWF/SWSM 0 1 0 0 · CW 400 · FADCT 3 · PID 는 pidfix 순서 그대로. 즉 10-15 run 4382~4386 의 `VETO_test_9layers_v2_mid3` 과 THR·트리거가 같고 PID 순서만 pidfix 다.
- 작업: rcterm.params 백업 `.bak-20261018a`(= `_typeB_2`) -> `_all100` -> dry-run 통과 -> 03:37:37 run 4394 기동 (감시자 평소 명령, 24 h 로테이션).
| 항목 | 결과 (실측) |
|---|---|
| SADCT THR | 100 ×18 (CID 1~18) + 500000 ×12, 설정 파일과 일치 |
| PID | pidfix 순서와 일치 |
| TCB config / register | CW 400 · MTHRF 4 · MTHRSM 18/18 · TSWF 0 1 0 0 · TSWSM 0 1 0 0 |
| FADC / SADC 링크 / DRAM | FADCT[mid=3] found @ 3, THR 100×4 / SADCT[mid=65] found @ 4 / is aligned 8 · Fail 0 |
| USB 오류 (182 s) | TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| CONFIG/004394.config · DB config | 설정 파일과 diff 없음 · `…_pidfix_all100.config` |
| 계수율 (daqtime 182.1 s) | FADC 56.9 Hz · SADC 57.0 Hz (10,364 / 10,048 사건) |
계수율 ~57 Hz 는 같은 THR·MTHRSM 의 4382~4386 (~57.6 Hz) 과 같은 크기라 Type A ch0~17 의 HV 가 걸려 있는 것으로 본다 (추정, HV 직접 확인 안 함). PID 순서 변경의 영향은 계수율에서 보이지 않는다.
- 설정 파일 변천(10-16 이후): `_pidfix`(run 4387, 2 h) -> `_pidfix_typeB`(4388·4392, ch18~23, ~40 Hz) -> `_pidfix_typeB_2`(4390·4391·4393, ch24~29, ~40 Hz) -> **`_pidfix_all100`(4394~, ch0~17 THR 100, ~57 Hz)**. 오늘 런: 4393 B2 12:23~03:33 (40.1 Hz) · 4394 03:37~ (56.9 Hz).
- 감시: `/Data_ssd/LOG/veto-check-4394.sh` (pid 3998214, 비교 대상 4386). `daqerr-watch-4380.sh` 는 10-17 23:08:47 에 48 h 상한으로 종료됐고 새 감시는 걸지 않았다 (사용자 결정 대기). threshold-changes.log 03:42 행.
- 다음 로테이션 10-19 03:37:37. 되돌리려면 `cp -p config/rcterm.params.bak-20261018a config/rcterm.params` 뒤 감시자 TERM·재기동.
- 작업자가 `pgrep -fa` 를 읽기 전용으로 한 번 썼다고 자진 보고했다 (결과 무해, §10 의 `pgrep -f` 금지 위반 -- 하네스 이력 참조).

#### 11.219 ★★ 07:17 예약 전환 실패(cron 에 ROOT 환경 없음) · run 4387 `_mid3_pidfix` 2 h 런 · 시트 Description 에 THR 세부 기록 (10-16 07:17 ~ 10:xx)

정본: `/Data_ssd/LOG/harness/20261015_threshold-change-operator_thr4067-cosmic.md` 끝 "pidfix 설정으로 2 h 런" · `20261016_code-engineer_sheet-thr-detail.md` · `20261016_code-reviewer_sheet-thr-detail.md`.

**07:17 예약(§11.218) 실패.** cron 환경에 ROOT 환경이 없어 rcterm dry-run 이 `libTree.so` 로드 실패(rc=127)로 빈 출력 → 스크립트가 rcterm.params 를 되돌리고 실패 메일(책임자) 후 crontab 줄을 스스로 지웠다. 감시자 무접촉, run 4386 은 그대로 돌았다.
**교훈** : cron 이 rcterm 을 부르는 예약 스크립트는 `thisroot.sh` · `cupdaq_env.sh` 를 source 해야 한다 (§10). ch8 THR 80 고정 계획은 사용자의 pidfix 지시로 대체됐다.

| run | 시각 | 설정 | 결과 |
|---|---|---|---|
| 4386 | 01:53 ~ 09:03:40 (TERM 1 회, exit 0) | `_mid3` / MTHRSM 18 | onlbit 1, FADC 1,477,584 / 25,813.7 s = 57.24 Hz, SADC 1,477,056, 고아 0 |
| 4387 | 09:04:13 ~ (예정 11:04) | `VETO_test_9layers_v2_mid3_pidfix.config` | 감시자 pid 1338808 `--run-length 2 --max-cycles 1`, 재기동 없음 → 11:04 뒤 대기 |

pidfix 설정(사용자가 08:51 작성) : `_mid3` 대비 SADCT PID 줄을 물리 런 순서 `38 27 9 24 15 30 4 5 2 18 1 3 12 33 7 10 19 8 29 28 11 26 23 25 13 21 17 16 6 20` 로, THR 을 `266 201 131 300 146 150 234 289 120 160 268 210 206 164 298 179 160 172` + 500000×12 로. MTHRF 4 · MTHRSM 18 · SWF/SWSM 0 1 0 0 · CW 400 · FADCT 3 그대로. rcterm.params 백업 `.bak-20261016f`.
검증(실측) : TCB THR 30 값·PID 30 값 pidfix 와 일치, MTHRSM 18/18, FADCT mid 3, is aligned 8 / Fail 0, LIBUSB·TIMEOUT·OVERFLOW 0, CONFIG/004387.config diff 없음, DB config pidfix.
계수율 첫 169 s : FADC 46.88 · SADC 46.88 Hz (4386 의 57.2 보다 18 % 낮음, 문턱 상승 방향과 일치 — 이상으로 단정하지 않음). 감시 : `veto-check-4387.sh`(pid 1352413) · daqerr-watch-4380 그대로 · 대기자 `after-run-4387.sh`(pid 1352414)가 종료 뒤 DB·고아·원시 파일·USB 오류 확인 + 책임자 메일, rcterm.params 는 pidfix 그대로 둠.
★ 11:04 뒤 수집은 대기 상태이고 rcterm.params 는 pidfix 를 가리킨다. 재기동하면 pidfix 설정으로 24 h 런이 돈다.

**시트 Description 규칙 변경** (사용자 지시 09:1x, work-web 커밋 39b71dc → d5cdab0, code-reviewer 2 라운드 승인, 시험 thr-prefix 8 → 28). 규칙은 §11.5 Description 행.
소급 미리보기(시트 읽기만) : 바뀌는 우리 행 6 개 = 4340 · 4341 · 4344 · 4347 · 4374 · 4377. 판정 불가 11 행 = 4276 4280 4282~4290 (설정 사본이 /scratch/CONFIG 에만 있을 것으로 추정 — 확인 못 함; /scratch 마운트 뒤 다시 `--update-desc ours`). 4380 이후는 cron 등재 때 자동.
미리보기 재현 시 /Data_ssd/CONFIG·/data/CONFIG 만으로는 6 행이 아니라 0 행이다 — 경희대 config/ 의 읽기 전용 사본을 `RENE_CONFIG_DIRS` 에 더해야 한다(4288 부터만 있음).
✅ **시트 소급 쓰기 완료 (10-16 09:3x, 오케스트레이터가 직접)** — `RENE_CONFIG_DIRS=/Data_ssd/CONFIG:/data/CONFIG:<경희대 config 읽기 전용 사본> … --update-desc ours --commit` : 4340(R325) · 4341(R326) · 4344(R327) · 4347(R330) · 4374(R355) · 4377(R358) 여섯 행만 씀, 되대조 "358행 중 Description 밖의 어긋남 0건". 4276 · 4280 · 4282~4290 열한 행은 설정 사본이 없어 그대로(/scratch 마운트 뒤 같은 명령으로 다시). ★ 4340 등 옛 런의 설정 사본은 `/Data_ssd/CONFIG`·`/data/CONFIG` 에 없어 경희대 `config/` 사본을 `RENE_CONFIG_DIRS` 에 더해야 판정된다 — cron 기본값에는 없으므로 소급은 수동.
**남은 것** : ① 시트 `--update-desc ours --commit` ② /scratch 마운트 뒤 postrun 재기동 · THRESHOLD-HISTORY 재생 · 건너뛴 11 행 재시도 ③ 11:04 뒤 대기 상태에서 다음 설정 결정.

#### 11.218 ★★ ch8(PMT 18) 문턱 80 10 분 런(4385) — ε 0.9938 → 0.9961 (4.3σ), 부작용 없음, 80 고정 권고. chain_down 메일 12 h 휴지 (오케스트레이터 지시, 10-16 01:4x ~ 02:2x)

정본 보고서 : 수집 `/Data_ssd/LOG/harness/20261015_threshold-change-operator_thr4067-cosmic.md` 끝 "이어서 (01:4x~)" · 분석 `/Data_ssd/LOG/harness/20261016_monitor-analyst_n-1-efficiency-4385.md`.
산출물 `/Data_ssd/LOG/cosmic-check-4385/` (그림 `01_nm1_eff_4383_vs_4385.png` · `02_ch8_off_adc_4383_vs_4385.png` · `03_ch8_threshold_emulation.png` + 4385 단독 `01_nm1_efficiency.png` · `02_off_channel_adc.png` · `03_n_on_distribution(_log).png`,
표 `nm1_4383_vs_4385.tsv` · `nm1_channel.tsv` · `nm1_panel.tsv` · `nm1_output.txt` · `ch8_study_both.txt`, 스크립트 `NM1Eff.C` · `Ch8Study.C` · `Compare.C`, PRD 작업 폴더 `prd_work/` 는 지워도 된다). 원시 파일 `/Data_ssd/RAW/004385/` (FADC/SADC .00000~.00009).

**한 것.** 새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_mthrsm16_ch8thr80.config` (= `_mid3_mthrsm16` 사본, 비주석 차이는 SADCT THR 9 번째 한 줄 100→80). 0 부터 센 분석 ch8 = CID 9 = PID 18 = 패널 4 (TCB 로그 CID 9 블록 `PID : 18` · `THR : 80`).

| run | 시각 | 설정 / MTHRSM | 결과 |
|---|---|---|---|
| 4384 | 01:09:47 ~ 01:42:21 (감시자 TERM, exit 0) | `_mid3` / 18 | onlbit=1, nfadc 112,668 / 1954.5 s = 57.6 Hz, nsadc 112,064, 고아 0, 포트 비어 있음 |
| 4385 | 01:42:45 ~ 01:52:35 (10 분, `--run-length 0.1667 --max-cycles 1`, tfadc 589.25 s) | `_mid3_mthrsm16_ch8thr80` / 16 | FADC 45,632 · SADC 44,800 = 77.4 Hz, THR CID 9 = 80 · 나머지 100×17 + 500000×12, DRAM 8/8, LIBUSB·TIMEOUT·OVERFLOW 0, exit 0. rcterm.params 백업 `.bak-20261016c` |
| 4386 | 01:53:13 ~ (24 h 로테이션) | `_mid3` / 18 (원복, 백업 `.bak-20261016d`) | THR 100×18 + 500000×12, DRAM 8/8, LIBUSB 0, 첫 2 분 FADC 57.8 Hz · SADC 57.9 Hz |

감시 : `veto-check-4384.sh` 종료 → `/Data_ssd/LOG/veto-check-4386.sh`. 4385 용은 걸지 않음. `daqerr-watch-4380.sh` 그대로. threshold-changes.log 두 행(01:42 ch8 80 = 문턱 변경 / 01:53 원복).

**ch8 전후 (다른 17 채널이 전부 켜진 사건 기준 N−1 효율, 4383 대 4385 모두 MTHRSM 16)**

| | 4383 (THR 100) | 4385 (ch8 80) | 차 |
|---|---|---|---|
| ε_ch8 | 0.99375 ± 0.00043 | 0.99613 ± 0.00034 | +0.00238 (+4.3σ) |
| ch8 비효율 | 0.625 % (꺼진 사건 209) | 0.387 % (130) | −38 % |
| 패널 4 AND | 0.98845 | 0.99003 ± 0.00054 | |
| ∏ε (18 채널) | 0.9746 ± 0.0009 | 0.9764 ± 0.0008 | |
| 계수율 전체 | 76.10 ± 0.36 Hz | 77.42 ± 0.37 | +1.32 ± 0.51 |
| n=18 | 33,219 · 56.59 ± 0.31 Hz | 33,468 · 57.84 ± 0.32 | +1.25 ± 0.44 (2.8σ) |
| n=17 / n=16 | 856 · 1.46 / 10,344 · 17.62 Hz | 802 · 1.39 / 10,477 · 18.11 | |
| n=14·15 | 253 · 0.43 Hz | 53 · 0.09 | −0.34 ± 0.03 (원인 미상) |
| 효율 보정 9 장 관통율 n18/∏ε | 58.06 Hz | 59.24 Hz | |

n=18 증가 +1.25 Hz 중 ch8 몫은 +0.14 Hz (56.59 × (0.99613/0.99375 − 1)). 나머지 약 +1.1 Hz 는 런 사이 시간 요동으로 본다(추정; 4382 의 분 단위 범위가 55.7~59.5 Hz, 기압은 안 봄).

**ch8 이 꺼진 사건(다른 17 채널 켜짐)의 S_ADC**

| ADC | <20 | 20~50 | 50~80 | 80~100 | ≥100 | 합 |
|---|---|---|---|---|---|---|
| 4383 (THR 100) | 12 | 18 | 68 | **106** | 5 | 209 |
| 4385 (THR 80) | 24 | 21 | 78 | **5** | 2 | 130 |

80~100 구간이 회복된다(106 → 5). 비트 켜짐은 S_ADC 80 에서 날카롭다(4385 : 80 아래 0 %, [80,85) 17/22, 85 이상 100 %; 4383 은 100 아래가 전부 0 %). <20 이 12 → 24 로 는 것은 건수가 적어 통계 범위로 본다(추정).
S_ADC 에뮬레이션(추정) ε_ch8(T) : T 70 0.99738 · 60 0.99792 · 50 0.99866 · 40 0.99899 · 30 0.99914 · 20 0.99929 (80 대비 +0.10 · 0.16 · 0.23 · 0.27 · 0.28 · 0.30 %). 에뮬레이션 @80 0.99634 대 실측 0.99613, @100 0.99390 대 실측 0.99375 로 맞는다. 0~20 의 0.07 % 는 문턱으로 회복되지 않는 '빛 없음' 형.

**부작용.**
- 4385 에서 ch8 이 켜졌고 ADC 80~100 인 사건(다른 17 채널 켜짐) 111 건은 **전부 짝 ch9 비트 켜짐 · ADC ≥ 200, ch9 ADC 중앙값 928 (MIP)** 이고 잡음 사건은 0 이다.
- ch8 만 켜지고 ch9 는 꺼진 사건은 30 → 50 건, 그중 ch9 ADC < 50 은 5 → 12 건 (0.02 Hz) — ch9 비효율 증가와 같은 크기라 잡음 증가의 증거로는 약하다.
- 한계 : 트리거가 16 채널 이상을 요구하므로 ch8 혼자 내는 잡음 트리거는 이 자료로 볼 수 없다 (ch8 이 켜진 사건 중 n ≤ 2 는 두 런 모두 0 건). 잡음율 자체는 ch8 단독(또는 낮은 MTHRSM) 시험이 필요하다.

**대조군과 남은 의문.** 대조군 17 채널 χ² = 31.9 / 17 (P 0.016) — 기여는 두 채널. ch7 꺼짐 19 → 3 (+3.5σ; 4383 의 15/19 가 ADC 0~20 '빛 없음' 형이 4385 에서 사라짐, 문턱과 무관). ch9(ch8 의 짝) 27 → 50 (−2.6σ; 50 건 중 ch8 ADC 80~100 은 2 건뿐, 38 건은 ch8 ADC ≥ 300 이라 ch8 문턱의 짝 상관 아님). 건수가 수십이라 통계 요동 + 미상(추정), 더 긴 런으로 다시 볼 것.
n=14·15 감소(253 → 53)는 원인 미상 (꺼진 채널이 주로 끝 두 패널씩 ch0~3·14~17 이고 ADC 는 전부 100 미만; ch8 이 꺼진 경우는 17 → 3 이라 설명되지 않음). 이제 가장 약한 채널은 ch16 (패널 8, 0.9924, '빛 없음' 형이라 문턱으로 안 고쳐짐), 그다음 ch8 0.9961.

**권고 (분석자).** ① ch8 문턱 80 유지할 만함 — 비효율 −38 % (4.3σ), ∏ε +0.18 %, 새 켜짐 111 건 전부 MIP 뮤온 신호, 잡음 흔적 없음. ② 50~60 으로 더 내리는 이득은 +0.16~0.23 % (추정)로 작고, 내리려면 낮은 MTHRSM 시험이 먼저. ③ ∏ε 를 더 올리는 손잡이는 ch8 이 아니라 끝 패널 (ch16 빛 없음, ch0·1·17).
★ **지금 수집은 4386 = ch8 THR 100 (원복) 이다.** 80 을 고정하려면 설정 파일 변경 + 감시자 재시작이 필요하고 그 결정은 사용자 몫이다.

**chain_down 메일 12 h 휴지 (사용자 지시 01:4x).** /scratch 미마운트로 chainwatch chain_down 이 1 h 마다 나가므로 `config/notify.params` 에 `chain_realert_min = 720` (백업 `config/notify.params.bak-20261016-realert`; chain_down 마지막 발송 01:15 → 다음은 13:15 이후).
1 회성 crontab `50 13 16 10 * /Data_ssd/LOG/restore-realert-20261016.sh` 가 13:50 에 60 으로 되돌리고 자기 줄을 지운다 (로그 `/Data_ssd/LOG/restore-realert-20261016.log`). 사용자는 10-16 낮에 현장에서 /scratch 를 마운트할 예정.

**예약 (사용자 지시 02:17 "5시간뒤에 ch8 문턱 80으로 고정해서 다시 돌려줘", 02:2x).** 새 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_ch8thr80.config` (= `_mid3` 에서 THR 의 9 번째 값 CID 9/PMT 18 만 100→80, MTHRSM 18 그대로, diff 한 줄).
예약 스크립트 `/Data_ssd/LOG/switch-ch8thr80-20261016.sh` (로그 `.log`) 를 crontab `17 7 16 10 *` 에 걸었다 (백업 `~/crontab.bak-20261016021859`, 13:50 restore-realert 줄은 유지). 순서 : tmux daq pane %2 확인 → rcterm.params 백업 `.bak-20261016e` + 전환 + dry-run 검증 →
감시자 TERM (최대 5 분 대기, 강제 종료 없음) → DB 에서 4386 etime 확인 → send-keys 로 평소 감시자 재기동 → 새 런 (≥ 4387) 검증 : THR 9 번째 = 80 · MTHRSM 18 · `is aligned` 8 · USB 오류 0 · CONFIG 사본 · 계수율 → veto-check 교체 → threshold-changes.log → 책임자 메일 (검증이 실패해도 보냄) → crontab 자기 줄 삭제.
dry-run 02:18:45 통과 (감시자 pid 496489, pane %2, 파서가 TCB_004385 THR9=80/MTHRSM 16 · TCB_004386 THR9=100/MTHRSM 18 로 맞게 읽음). 로테이션 10-17 01:53 과는 겹치지 않는다. 결과 메일·로그는 07:2x 에 확인 (아직 실행 전이라 결과는 없다).
→ **실패 (§11.219)** — cron 에 ROOT 환경이 없어 dry-run 이 rc=127, 롤백·실패 메일 후 자기 줄 삭제. 4386 은 그대로 돌았다.
rundesc 는 사용자가 10-15 23:54 에 `Yeong-Gwang site at A dong container tent 26.10.15., VETO detector only data taking for MIP` 로 바꿔 두었다 (run 4383 부터 적용).

#### 11.217 ★★ MTHRSM 16 10 분 런(4383)으로 N−1 채널 효율 — ∏ε 0.975, 끝 패널 손실은 기하, 패널 4 정렬 의심 (오케스트레이터 지시, 10-16 00:4x ~ 01:3x)

정본 보고서 : 수집 `/Data_ssd/LOG/harness/20261015_threshold-change-operator_thr4067-cosmic.md` 끝 "이어서 (00:4x~)" · 분석 `/Data_ssd/LOG/harness/20261016_monitor-analyst_n-1-efficiency-4383.md`.
산출물 `/Data_ssd/LOG/cosmic-check-4383/` (그림 `01_nm1_efficiency.png` · `02_off_channel_adc.png` · `03_n_on_distribution.png`(+ `_log`), 표 `nm1_channel.tsv` · `nm1_panel.tsv` · `nm1_channel_vs4382.tsv`, 스크립트 `NM1Eff.C`).
새 설정 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3_mthrsm16.config` (= `_mid3` 사본, 비주석 차이는 `MTHRSM 18 → 16` 한 줄뿐).

| run | 시각 | 설정 / MTHRSM | 결과 |
|---|---|---|---|
| 4382 | 23:53:38 ~ 00:58:36 | `_mid3` / 18 | 00:58:36 감시자 TERM → 00:58:52 exit 0, 고아 0, 포트 비어 있음. onlbit=1, FADC 224,532 / 3897.1 s = 57.6 Hz, SADC 224,192 |
| 4383 | 00:59:09 ~ 01:08:59 (10 분) | `_mid3_mthrsm16` / 16 | 감시자 `--run-length 0.1667 --max-cycles 1`, 01:09:14 `exit=code 0 (rotation)` 뒤 max cycles 로 자동 정지. TCB MTHRSM(16) 되읽기, DRAM 8/8, LIBUSB 0. FADC 44,848 / 589.2 s = **76.1 Hz**, SADC 44,672 / 587.0 s. 서브런 0~9 전부 열림 |
| 4384 | 01:09:35 ~ | `_mid3` / 18 (원복, 평소 24 h 로테이션) | MTHRSM(18), DRAM 8/8, LIBUSB 0, 첫 2 분 FADC 57.5 Hz · SADC 57.3 Hz. rcterm.params 백업 `.bak-20261016a`(→16) · `.bak-20261016b`(→원복). veto-check-4384.sh(pid 414848), daqerr-watch-4380 그대로 |

**사건당 켜진 채널 수 n (ch0~17, 4383, 율은 DB 시간 76.10 Hz 기준 — TCBTRGTime 은 16.8 s 마다 되감겨 시간 폭으로 못 쓴다)**

| n | 사건 | 비율 | Hz |
|---|---|---|---|
| 18 | 33,219 | 74.36 % | **56.59 ± 0.31** |
| 17 | 856 | 1.92 % | 1.46 |
| 16 | 10,344 | 23.16 % | 17.62 (거의 전부 끝 패널 하나의 두 PMT 가 함께 빠진 8 장 궤적) |
| 14·15 | 253 | 0.57 % | 0.43 (비트/TCB 판별 차이, 4382 에도 0.35 %) |

**채널 N−1 효율 ε_i = N18 / (N18 + 17 채널 켜짐·i 만 꺼짐)** : ch2~15 는 ch8 을 빼면 전부 ≥ 0.9992. 끝 패널 ch0 0.9972 · ch1 0.9979 · ch17 0.9966.

| 채널 | 패널 / PMT | ε | 꺼짐 | 꺼진 사건의 성격 |
|---|---|---|---|---|
| ch16 (최저) | 8 / 8 | 0.99256 ± 0.00047 | 249 | 99 건이 ADC 0~20 (빛 없음형) — 짝 PMT 는 MIP |
| ch8 | 4 / 18 | 0.99375 ± 0.00043 | 209 | 174 건이 ADC 50~100 (문턱 바로 아래형). 4382 Landau MPV 355 · σ 200 으로 가장 낮고 넓음 |

**∏ε (18 채널) = 0.9746 ± 0.0009** — 4382 보고의 추정 0.96 (0.93~0.99) 의 위쪽 (ch2~15 만 곱하면 0.9901). n=18 / ∏ε = 58.06 Hz = 9 장을 모두 지나는 궤적의 효율 보정 율, 4382 보고의 사례 A 기대 53.2~62.3 Hz 안.

**패널 AND ε (분모 = 다른 8 패널 두 PMT 다 켜짐)** : 가운데 패널 1~7 은 0.98845~0.99955 (최저 패널 4 = 0.98845 ± 0.00058). 끝 패널 0 = 0.8655 ± 0.0017, 패널 8 = 0.8622 ± 0.0018 — 이것은 효율이 아니라 **기하**다 :
두 PMT 가 함께 꺼진 ~5,000 건씩의 97 % 가 max ADC < 50, 즉 궤적이 그 패널을 지나지 않았다 (끝 패널 하나만 빠진 8 장 궤적 ≈ 16.95 Hz).

**대조** : n=18 56.59 ± 0.31 Hz 대 4382 의 57.41 ± 0.12 Hz (18 비트 다 켜짐 몫 99.65 %) = −0.82 ± 0.33 Hz (−1.4 %, 2.5σ). 4382 분 단위 요동이 55.7~59.5 Hz 였고 4383 은 10 분 표본이라 요동 안으로 본다 (분석자 추정). MTHRSM 16 이 76.1 Hz 로 오른 것은 끝 패널 누락 궤적이 더해진 것이다.

**패널 4 정렬 의심 (분석자 추정, 확정 아님)** : 가운데 패널 중 '두 PMT 모두 빛 없음' 이 패널 4 에서 152 건(0.26 Hz)으로 다른 가운데 패널(1 : 60 · 7 : 71 · 나머지 10~30)보다 많다. 맨 위·아래를 지나고 가운데 한 장을 빼먹는 궤적은 정렬이 맞으면 거의 없어야 한다. 채널 효율도 패널 4 가 가운데 중 최저.

**제안 (분석자)** : ch8 (PMT 18) 문턱 100 → 70~80 이면 문턱 아래형 174 건 대부분 회복 (추정, 문턱 에뮬레이션은 비트 정보가 없어 S_ADC 로만 가능) · 패널 4 의 위치·정렬 현장 확인 · ch16 의 ADC 0 사건이 진짜 무광인지 읽기 0 인지 peak time 과 대조.
표본이 10 분(33 k 사건)이라 채널 ε 의 통계 오차는 0.0001~0.0005 — 더 줄이려면 긴 런. DB 는 `/Data_ssd/runcatalog.db`. PRD 는 /scratch 가 없어 런 디렉터리 밖 `cosmic-check-4383/prd_work/` 에서 만들었다(필요 없으면 지워도 된다).
10 분 시험 런은 감시자 `--run-length 0.1667 --max-cycles 1` 이 깔끔하다 (§11.213 의 `--run-length 10 --max-cycles 1` 과 같은 방법 — 종료 시각을 셀 필요가 없다).

#### 11.216 ★★ 개활지 9 층 스택 계수율 대 이론값 — 58 Hz 는 기대 51~100 Hz 안. TCB MTHRSM 의 뜻을 데이터로 확정 (사용자 질문, 10-16 00:0x ~ 00:3x, 분석만 · 수집 무접촉)

사용자 질문 : VETO Type A 9 장을 10 cm 간격으로 샌드위치처럼 쌓아(위에서 보면 1 장 모양) 수집 중인데 수집량이 이론값과 얼마나 다르고 왜 그런가.
정본 보고서 `/Data_ssd/LOG/harness/20261016_monitor-analyst_cosmic-stack-rate.md`, 그림 01~06 · 표 · 스크립트 `/Data_ssd/LOG/cosmic-check-4382/`
(`stack_mc.tsv` · `chan_table.tsv` · `rate_series.tsv` · `stack_mc.py` · `ChanScan.C` · `ThrEmul.C` · `RatePlot.C`, 서브런 0~4 임시 PRD 는 런 디렉터리 밖 `prd_work/`).

**실측** : run 4382 = 58.0 Hz (FADC 58,168 / 1,003 s). 분당 55.7~59.5 Hz (포아송 안, 추세 없음). 사건 간격 지수 τ 16.9 ms → 데드타임 · 이중 트리거 없음.

**MC** (Type A 2500×600×30 mm, PTEP 2025 §2.4 · cos²θ · 600 만 방향)
| | 유효면적 | I_v 70 | 82 | 106 |
|---|---|---|---|---|
| 패널 1 장 | — | 175 Hz | 205 | 265 |
| 9 장 AND, 면 사이 10 cm (높이 107 cm) | 0.484 m² | 53.2 | 62.3 | 80.5 |
| 9 장 AND, 중심 간격 10 cm (높이 83 cm) | 0.624 m² | 68.7 | 80.4 | 104 |

**실측 / 기대** (기대 = 기하 × 채널 효율 ~0.96)
| | I_v 70 | 82 | 106 |
|---|---|---|---|
| 면 사이 10 cm | 1.13 | 0.97 | 0.75 |
| 중심 간격 10 cm | 0.88 | 0.75 | 0.58 |

→ 58 Hz 는 이론 범위 51~100 Hz 안이다. 적게 받는다는 근거는 없다. 패널 1 장 175~265 Hz 보다 낮은 것은 9 장 AND 의 기하 수용(단일의 30~39 %) 때문.

**문턱 에뮬레이션** (기록된 사건에서 18 채널 전부 ≥ THR)
| THR | 100 | 120 | 150 | 200 | 300 |
|---|---|---|---|---|---|
| Hz | 57.8 | 57.1 | 55.3 | 48.9 | 23.1 |

100 근처가 평탄 → 18 채널 효율 곱 ~0.96 (0.93~0.99, 추정). Landau MPV 355~575 (문턱 100 의 3.6~5.7 배), 최약 ch8(패널 4, PMT 18) 봉우리 ~250.
맨 위·아래 패널 ln(A_L/A_R) 상관 −0.625 (직선 관통 궤적). 민감도 : 정렬 σ 2 cm −3 % · 5 cm −14 %, cos^1.8~2.2 ±3 %, 모서리 스침 0.85 %.

**★ MTHRSM 18 의 뜻을 데이터로 확정.** 사건의 99.65 % 에서 ch0~17 의 S_Triggered 가 전부 켜짐(ch18~29 는 한 번도 안 켜짐, S_ADC 평균 3~18). 4382 사건에 run 4067 문턱을 소프트웨어로 걸면
11.46 Hz = run 4381 실측 11.70 / 11.54 Hz → **MTHRSM = '문턱 넘은 SADC 채널 수 ≥ N'** (그룹 수가 아니다), **TCB 문턱 단위 = S_ADC 단위.** CUPDAQ 소스(AbsTCB.cc)·NOTICE 문서에는 정의가 없어 소스로는 미확정 — 이 재현이 근거.
run 4380 의 941 Hz 는 FADC 자체 트리거 + SADC 아무 2 채널이라 비교 대상이 아니다.

**원인 순위** : ① 기하 수용(주원인) ② '10 cm 간격' 해석 ±25 % · 플럭스 문헌값 ±20 % ③ 채널 효율 −4 % ④ 정렬 수 %.
**제안 (사용자 결정, 아직 안 함)** : 적층 간격·정렬을 줄자로 실측(비용 0, 기대 폭 반감) / MTHRSM 16 으로 10 분(채널별 N−1 효율, 특히 ch8) / THR 50 으로 10 분(100 아래 꼬리) / 맨 위·아래 2 장만 AND 10 분(I_v 직접 정규화).
표본이 서브런 5 개(300 s)라 채널 꼬리 수치는 거칠다. 메일은 보내지 않았다(분석 결과는 사용자에게 보고).

#### 11.215 ★★ 개활지 우주선 시험 — 문턱값을 run 4067 원래 값(100 %)으로, run 4380 (사용자 지시, 10-15 22:57 ~ 23:10)

사용자 : "검출기에서 동굴밖 개활지에서 우주선을 측정해보기 위해 VETO Type A, B1, B2 로 나눠서 샌드위치처럼 쌓아서 데이터를 받으려고 해. 일단 VETO 검출기의 threshold 값을 원래 설정값(런 4067 기준)으로 되돌려서 데이터를 받아줘."
기본 설정 파일은 사용자가 **DataTaking_IBD 계열(물리 런 파일, FADC+SADC 트리거)** 로 골랐다. **§11.214 의 VETO_test_9layers_v2 계획은 쓰지 않는다 (이 지시로 대체).** 상세 `/Data_ssd/LOG/harness/20261015_threshold-change-operator_thr4067-cosmic.md`.

```
새 파일   /home/frontend/ConfigFiles/DataTaking_IBD_sykim_2026_thr4067.config  (= _thr4067x80 사본, SADCT THR 한 줄만 100 % 값. 옛 파일 무수정)
THR       356 251 164 384 182 187 293 454 245 200 335 505 257 205 443 224 200 215 1992 1032 877 125 1762 1963 1192 1237 857 295 597 1228
          직전 _thr4067x80 줄의 ÷0.8 과 30/30 일치(비율 0.797~0.802), PRD S_THR(THRESHOLD-HISTORY run 3909~4169)과 글자 단위 일치. FADC THR(80 80 5000000 5000000)·TCB 조건 그대로
전환      config/rcterm.params config= 새 파일 (백업 config/rcterm.params.bak-20261015b = VETO_test_9layers_v2_mid3 을 가리키던 것). dry-run 에서 INSERT·cp 대상이 새 파일임 확인
```
사전 : PC 20:13 재부팅, 보드 3 종이 **허브 없이 PC 직결**(Bus 002 Port 4/5/6). 고아 0, 포트 7809/7814/7815 비어 있음.

| 확인 런 f (--no-db 999999) | 값 |
|---|---|
| 시각 | 23:03:44 ~ 23:06:44 (3 분) |
| exit / is aligned / Fail to align | 0 / 8 / 0 |
| LIBUSB (TCB·FADC·SADC) | 0 |
| 계수율 | FADC 1134.1 Hz · SADC 1133.7 Hz |
| FADC pedestal | 3917 3939 3934 3909 |

usbreset · NOTICE_CODE_RUN 은 필요 없었다. 18:19~18:24 의 a~e(허브 밑)는 전부 USB TIMEOUT 이었는데 직결에서는 3 분 오류 0 — 허브 제거가 처방이었던 것으로 보인다(추정, 1 회 관측).

| run 4380 (감시자 23:07:06, `scripts/daq-tmux.sh --start`, pid 140205) | 결과 |
|---|---|
| TCB SADCT THR 30 값 | 새 파일과 글자 단위 일치 |
| FADCT mid / DRAM | 3 (found @ 3) / is aligned 8 · Fail 0 |
| LIBUSB·TIMEOUT | 0 |
| CONFIG/004380.config · DB config | 새 파일과 동일 · …_thr4067.config |
| 계수율 첫 50 s | FADC 955.7 Hz · SADC 954.4 Hz (첫 12 s 1037/1051) |
| notify | 켜짐 |

4376(지하, 80 %) 485 Hz 와는 장소가 달라 직접 비교 불가 — 값만 기록. 4067 시절과 지금은 채널→PMT 배치가 다를 수 있다(§11.207 과 같은 방식으로 채널 k 값을 채널 k 에). ch18·19·22·23·24·25·29 는 1,000 이상 — 지하 기준으로는 MIP 위였다(§11.195). 개활지 샌드위치 해석은 데이터로.
감시 : `/Data_ssd/LOG/daqerr-watch-4380.sh` (pid 143345, 48 h) · `/Data_ssd/LOG/veto-check-4380.sh` (pid 143344, 출력 /Data_ssd/LOG/psd-check4380).

**★ /scratch 미마운트.** 저장소 서버 10.0.0.10 ping 실패 (enp3s0f1 carrier=1, 10.0.0.11/24 UP — §11.133 과 같은 모양). postrun pane 은 "LOG 디렉터리 없음" 으로 즉시 종료, dataflow 는 3단계 가드(§11.135)로 건너뛰며 돈다. 수집은 /Data_ssd 라 무관. chainwatch 가 chain_down(전문가+책임자)·resumed 를 자동으로 낼 것 — 실제 상황이라 맞는 알림.
**남은 것.** ① 서버가 살아난 뒤 `sudo mount /scratch` + postrun pane 재기동 (root, 사용자) ② rundesc 는 지하 시절 문구 그대로 — 개활지 시험임을 남기려면 `config/rundesc.txt` 수정(다음 런부터) ③ `docs/THRESHOLD-HISTORY.md` 재생과 veto-check 비교표(4376·4377·4379 대비, 배치가 달라 참고용)는 PRD 가 생긴 뒤 ④ threshold-changes.log 의 이 행 시각은 23:10:00 으로 적혔으나 실제 적용은 23:03 경(append-only 라 그대로).

**이어서 (23:1x ~ 23:22) — 트리거 조건 네 값만 VETO_test_9layers_v2 값으로, run 4381.** 사용자 : "설정 파일에서 MTHRF, MTHRSM, SWF, SWSM 값을 VETO_test_9layers_v2.config 의 설정파일에 있는 값과 동일한 값으로 수정해서 다시 돌려줘". 상세 같은 보고서 끝의 '이어서' 절.

| 키 | _thr4067 (옛) | 9layers 원본 | 새 런 TCB 되읽기 (config / register) |
|---|---|---|---|
| MTHRF | 1 | 4 | 4 / 4 |
| MTHRSM | 2 | 18 | 18 / 18 |
| SWF | 1 1 0 0 | 0 1 0 0 | 0 1 0 0 / 0 1 0 0 |
| SWSM | 1 1 0 0 | 0 1 0 0 | 0 1 0 0 / 0 1 0 0 |

새 파일 `/home/frontend/ConfigFiles/DataTaking_IBD_sykim_2026_thr4067_trg9L.config` = `_thr4067` 사본에 위 네 값만 바꾼 것 (SADC THR 4067 값 · FADC · CW 100 그대로, diff 는 네 줄 + 머리 주석 두 줄). 옛 파일 무수정. `rcterm.params` 백업 `.bak-20261015c`.
설정 파일은 이제 `_thr4067x80`(4067×0.8) · `_thr4067`(4067×1.0, run 4380) · `_thr4067_trg9L`(4067×1.0 + 트리거 조건, run 4381~) 셋이다 — §11.207 식으로 바꿀 때마다 새 파일.

| run | 결과 |
|---|---|
| 4380 | 23:18:40 감시자 TERM, exit 0, phase=ended, 고아 0, 포트 비어 있음. DB 23:07:18~23:18:40, onlbit=1, nfadc 642,172 / 682.5 s (941 Hz), nsadc 641,728 |
| 4381 | 23:18:52 시작 (tmux daq:1.2). TCB 네 값 위 표대로 · SADCT THR 30 값 4067 그대로 · DRAM is aligned 8 / 실패 0 · LIBUSB·TIMEOUT·OVERFLOW 첫 3 분 TCB 0 · FADC 0 · SADC 0 · CONFIG/004381.config 와 DB config 가 새 파일 |

★ **계수율이 ~940 Hz → FADC 11.22 Hz · SADC 11.21 Hz** (daqtime 180 s, 사건 2,028 / 1,920). FADC 자체 트리거(SWF)가 빠지고 SADC 조건(MTHRSM 18)만 남은 결과로 보이나 이상 여부는 단정하지 않는다(추정 — 샌드위치 관통 우주선만 남긴 조건이면 그럴 수 있다).
따라오는 것 : chainwatch `rate_low` 문턱 100 Hz(`chain_min_rate`, 연속 2 회)라 약 10 분 안에 전문가 목록 + 책임자에게 자동 메일 가능 — → **23:2x 사용자 지시로 `chain_min_rate` 를 1 로 내렸다** (`config/notify.params`, 백업 `.bak-20261015-minrate`; rate_low 카운터 1 에서 잡아 전문가 메일은 안 나갔다. ★ 시험이 끝나면 100 으로 되돌릴 것). 이력상 저계수율에서 USB 오류가 났으므로(§11.197) `daqerr-watch-4380.sh`(heartbeat 를 따라 4381 기록) 가 48 h 본다. 감시 `veto-check-4381.sh`(PRD 는 /scratch 가 붙어야 생김). chain_down 메일은 23:15 에 이미 나갔다(/scratch 미마운트 · postrun 없음).
**남은 것.** ① ~~`chain_min_rate` 결정~~ (1 로 내림, 시험 뒤 100 복귀) ② 저장소 서버 복구 뒤 `sudo mount /scratch` + postrun pane 재기동 ③ `config/rundesc.txt` 가 지하 시절 문구 그대로 ④ `docs/THRESHOLD-HISTORY.md` 재생·veto 비교는 PRD 가 생긴 뒤.

**이어서 (23:3x ~ 23:57) — 설정 파일을 VETO_test_9layers_v2 와 똑같이, run 4382.** 사용자 : "설정 파일을 그냥 VETO_test_9layers_v2.config 의 설정파일과 똑같이 해서 다시 돌려줘". 상세 같은 보고서 끝 '이어서 (23:3x~)' 절.
- 쓴 파일 `/home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3.config` (18:08 사본). 원본 그대로는 FADCT 1 인데 지금 FADC 보드는 mid=3 이라 'enabled but not linked' 로 부팅 실패(§11.214) → 사본. 주석 뺀 diff 는 19 행 `FADCT 1 4 4 → 3 4 4` 한 줄뿐. 새 파일은 만들지 않았다. `config/rcterm.params` 백업 `.bak-20261015d`.
- run 4381 마감 : 23:52:42 감시자 TERM → 23:53:04 exit 0 phase=ended, daq·tcb 23:53:19 스스로 닫힘, 고아 0, 포트 비어 있음. DB 23:19:03~23:52:42 onlbit=1, nfadc 23,620 / 2018 s (11.7 Hz), nsadc 23,232.

| run 4382 (23:53:26, tmux %2) 검증 | 결과 |
|---|---|
| SADCT THR 30 값 | 100 ×18 + 500000 ×12, 사본과 글자 단위 일치 |
| FADC THR / FADC TLT / SADC TLT | 100 100 100 100 / EEEE (1+2) / config F888 (1x2+3x4), register 0 은 원래 그렇다(§11.130) |
| TCB (config·register 둘 다) | CW 400 · MTHRF 4 · MTHRSM 18 · TSWF 0 1 0 0 · TSWSM 0 1 0 0 |
| FADCT mid / DRAM | 3 (found @ 3) / is aligned 8 · Fail 0 |
| LIBUSB·TIMEOUT·OVERFLOW (첫 3 분) | TCB 0 · FADCDAQ 0 · SADCDAQ 0 |
| CONFIG/004382.config · DB config | 사본과 동일 · …/VETO_test_9layers_v2_mid3.config |
| 계수율 (daqtime 183 s) | FADC 56.9 Hz · SADC 56.9 Hz (10,428 / 10,432 사건) |

★ 18:19~18:24 의 확인 런 a~e(같은 설정, 허브 밑)는 STARTRUN 뒤 수 초 만에 USB TIMEOUT 으로 죽었는데 직결 뒤 이번엔 3 분 오류 0 — 허브가 원인이었다는 추정을 보강한다(1 회 관측 더, 단정 아님, 48 h 감시 중).
감시 : `veto-check-4381.sh` 종료 → `/Data_ssd/LOG/veto-check-4382.sh` (pid 248665, 출력 psd-check4382). `daqerr-watch-4380.sh` (pid 143345) 는 heartbeat 를 따라 4382 를 rate 56.3 으로 기록 중. threshold-changes.log 23:53 행(문턱 변경 명시).

| 오늘 런 | 시각 | 설정 | 계수율 |
|---|---|---|---|
| 4380 | 23:07~23:18 | _thr4067 (4067 ×1.0, 물리 런 파일) | ~941 Hz |
| 4381 | 23:19~23:52 | _thr4067_trg9L (+ TCB 트리거 네 값) | 11.7 Hz |
| 4382 | 23:53~00:58 | VETO_test_9layers_v2_mid3 (통째) | 57.6 Hz |
| 4383 | 00:59~01:08 (10 분) | _mid3_mthrsm16 (MTHRSM 16, §11.217) | 76.1 Hz |
| 4384 | 01:09~01:42 | VETO_test_9layers_v2_mid3 (MTHRSM 18 원복) | 57.6 Hz |
| 4385 | 01:42~01:52 (10 분) | _mid3_mthrsm16_ch8thr80 (ch8 THR 80, MTHRSM 16, §11.218) | 77.4 Hz |
| 4386 | 01:53~ | VETO_test_9layers_v2_mid3 (원복) | ~57.8 Hz |

**남은 것.** ① 시험이 끝나면 `chain_min_rate` 를 100 으로(백업 `config/notify.params.bak-20261015-minrate`) 되돌리고 물리 설정 `_thr4067x80` 으로 복귀 ② 저장소 서버 복구 뒤 `sudo mount /scratch` + postrun pane 재기동 ③ `config/rundesc.txt` 가 지하 시절 문구 그대로 ④ THRESHOLD-HISTORY 재생·veto 비교는 PRD 가 생긴 뒤.

#### 11.214 ★★ VETO_test_9layers_v2 설정으로 run 준비 — 보드가 USB 에 없어 확인 런 전에 멈춤 (사용자 지시, 10-15 18:0x)

사용자 : "VETO_test_9layers_v2.config 를 config 파일로 적용해서 run 돌려줄래?" + "run 현황 볼 수 있게 controller 창 띄워줄 수 있어?" 상세 `/Data_ssd/LOG/harness/20261015_threshold-change-operator_veto9layers.md`.

```
PC          10-15 15:29 재부팅 (15:24 · 15:27 에도 기록). tmux daq · postrun · dataflow 가 죽어 있었다. 수집은 10-13 09:44 부터 대기 그대로 (§11.213)
요청 파일    /home/frontend/ConfigFiles/VETO_test_9layers_v2.config (mtime 2026-03-03) : FADCT 1 4 4.  지금 FADC 보드 MID 는 3 (TCB_004379.log FADCT[mid= 3] found @ 3)
            같은 FADCT 1 이 2026-04-14 run 3895 에서 'ConfigFADC: FADCT[mid= 1] is enabled but not linked' 로 실패 (/scratch/DAQ_LOG/RAW_log.old001/TCB_003895.log).
            2026-03-03 의 run 3566~3571 때는 하드웨어도 mid=1 이었고, 2025-07 의 run 2170·2171(같은 파일 이름, 13~16 h 완주)은 설정 사본이 FADCT 3
사본        /home/frontend/ConfigFiles/VETO_test_9layers_v2_mid3.config = 원본에서 FADCT 3 한 줄만 고침 (머리 유래 주석 9 줄). 사용자 원본은 손대지 않음.
            그 외 값은 원본 그대로 : TCB CW 400 · MTHRF 4 · MTHRSM 18 · SWF/SWSM 0 1 0 0 · FADC THR 100×4 TLT 1+2 · SADC THR 100×18 + 500000×12 ("A type only" 9 층) ·
            TLT1~8 1x2+3x4 · PID 순서 38 27 24 9 15 30 4 5 18 2 1 3 22 12 10 7 8 19 28 29 26 11 23 25 20 6 16 17 21 13
전환        config/rcterm.params 백업 .bak-20261015, config= 를 사본으로. dry-run 으로 INSERT·cp 대상이 사본임을 확인. threshold-changes.log 에 '준비만, 미적용' 한 행
```

**★★ 확인 런 전에 멈췄다.** `lsusb` 에 TCB · NKFADC500 · M64ADC 가 하나도 없다 (Realtek 허브 2 · 키보드 · 마우스 · Realtek RTL8153 USB LAN 어댑터뿐).
이번 부팅 dmesg 에 보드가 잡힌 기록이 없다. 15:30:50 에 RTL8153 이 usb 2-1.4(예전 FADC 자리)에 붙었고 인터페이스 enp0s20f0u1u4 가 UP.
원인은 추정(크레이트 전원 · USB 케이블 · 허브 포트) — **현장 확인 필요.** 확인 런 · 감시자 기동 · 감시 스크립트는 하지 않았다. 지금 수집은 대기 상태이고 rcterm.params 만 사본을 가리킨다.

**controller 창.** `scripts/daq-tmux.sh`(--start 없이)로 tmux `daq` 세션을 세웠다 — rcmon · postrun(--follow, pid 108867) · dataflow(--follow, pid 108866)는 살아 있다.
감시자 pane 의 미리 타이핑된 명령은 사고 방지로 지웠다(C-u). DISPLAY=:1 의 gnome-terminal 에 `tmux attach -t daq` 창을 띄웠다. postrun 은 4379 가 완결이라 할 일 없고, dataflow M 단계가 /scratch 의 옛 런 Merged 를 훑는 중.

**→ 이 계획은 당시에는 §11.215 로 대체됐으나, 4380·4381 을 거쳐 결국 run 4382 부터 이 사본(VETO_test_9layers_v2_mid3)으로 수집하게 됐다 (§11.215 세 번째 "이어서").** (아래는 당시 계획)
**다음.** 사용자가 보드를 USB 에 되살리면(전원 재투입이면 `NOTICE_CODE_RUN.sh` → `usbreset` ×2, §11.119 · §11.171) 확인 런(--no-db 999999, TCB 로그 `is aligned` 8 줄) →
합격 시 감시자를 tmux daq:1.2 에서 시험용 desc 로 기동 → 새 런 TCB 로그의 THR · FADCT mid 검증 → daqerr-watch · veto-check → 기록.
되돌리려면 `cp -p config/rcterm.params.bak-20261015 config/rcterm.params`. 메일은 보내지 않았다(책임자가 세션에 있음).

#### 11.213 ★★ 문턱값을 사용자 지정 30 값으로 — 새 파일 DataTaking_test_2026.config, run 4377 부터 (사용자 지시, 10-11 10:0x)

사용자 : "현재 run 중단. 복사해 둔 `/home/frontend/ConfigFiles/DataTaking_test_2026.config` 의 THR 을 `274 288 355 306 361 400 315 296 125 216 303 220 281 323 303 316 243 299 136 171 180 266 139 342 558 363 114 126 129 105` 로 바꾸고 새 run 시작."
사용자가 복사해 둔 파일은 지금 설정(`_thr4067x80`)과 주석 외 차이 0 이었다. SADC THR 활성 줄만 교체(옛 줄은 주석 + 적용 런 구간), `rcterm.params` 전환(백업 `.bak-20261011`, 파일 백업 `.bak-202610111010`), dry-run 으로 INSERT·cp 대상 확인.
```
10:11:17  감시자 TERM → run 4376 정상 마감 (exit 0, 1 h 42 m, 484.6 Hz, onlbit=1, 고아 0, 포트 0)
10:11:41  재기동 → run 4377 Running.  TCB SADCT THR 30 값 = 새 값 글자 단위 일치 · DRAM 8/8 · LIBUSB 0 · DB config = DataTaking_test_2026.config · notify 켜짐
계수율    4376 485 Hz → 4377 ~237 Hz (첫 40 s, FADC 238 · SADC 237).  FADC 는 그대로이므로 veto 트리거가 ~290 → ~50 Hz 로 줄어든 것 (추정, veto-check 가 확정)
```
**값의 성격 (직전 4067×0.8 대비)** : 중앙값 0.91 이지만 채널마다 0.09~2.7 배. 문턱이 1,400~1,600 이던 ch18·22·23·29 와 700~1,000 이던 ch19·20·25·26 을 100~360 으로 **크게 내렸고**(패널 9·10·11·12·13·14 가 처음으로 MIP 아래 문턱을 받는다),
ch2·4·5·21 은 2.5~2.7 배 **올렸다**(패널 1·2 의 잡음 몫). 사용자가 '시험 설정' 으로 준 값이라 근거는 묻지 않고 적용했다. 계수율이 100 Hz 하한 위라 chainwatch 알림은 없다.
감시 : `veto-check-4377.sh` (PRD 12 개 뒤 패널 Hz → 4376 과 비교표는 서브런 100 뒤) · `daqerr-watch-4377.sh` (48 h). 옛 4372/4374 감시는 종료. 기록 : threshold-changes.log(사본 docs) · 설정 파일 주석 · THRESHOLD-HISTORY.md 는 PRD 뒤 재생. 시트 접두어 자동. 메일은 정상 교체 → 책임자(ops 규칙).

**예약 종료 + 원상복귀, 재기동 없음 (사용자 지시 10-11 19:2x → 19:3x → 19:4x 최종 "원상복귀 뒤 자동 시작 말고 대기 상태로")** — cron 1 회성 `12 10 12 10 *` → `/Data_ssd/LOG/stop-run-4377.sh`
(30 s 대기 = **10-12 10:12:30**, 로테이션 10:12:41 보다 11 초 앞) : 감시자 TERM → 4377 정상 마감 확인(고아·포트·DB 행) → `rcterm.params` 를 `_thr4067x80.config` 로 되돌림(백업 `.bak-20261012-before-restore`) → threshold-changes.log 행 →
**재기동하지 않음** → 책임자 메일(로그 전문 + 재기동 명령 안내) → crontab 줄 자기 삭제. 로그 `stop-run-4377.log`. 처음 걸었던 systemd 사용자 타이머는 Linger=no 라 세션이 끊기면 죽을 수 있어 cron 으로 바꿨다.
★ **10-12 10:13 부터 수집은 대기 상태다.** 다시 받으려면 tmux daq:1.2 에서 감시자 재기동(§11.171 명령) — 그때 THR 이 4067×0.8 값(285 201 131 …)인지 확인. 시험 문턱은 run 4377 하루만. chainwatch 는 tmux `daq` 가 있어 gate 가 켜져 있지만 rate·런 교체 판정은 `phase=running` 일 때만 하므로 대기 중엔 조용하다(chain_down 은 postrun·dataflow·/scratch 만 본다 — 그대로 돈다). ★ 다음에 사람이 재기동하면 직전 런과의 간격이 600 s 를 넘어 `resumed` 로 분류돼 **전문가 목록 + 책임자**에게 간다(§11.172) — 정상이니 놀라지 말 것.

**✅ 예약 실행 결과 (10-12 10:12)** — ★ 로테이션 시각을 **1 분 잘못 셌다** : 감시자는 자기 기동(10:11:41)부터 24.0000 h 를 재므로 10:11:41 에 4377 을 닫고 4378 을 띄웠고(나는 rcterm 의 run-length 24.016667 로 10:12:41 로 계산),
예약 스크립트는 10:12:31 에 그 **21 초짜리 4378** 을 닫았다. 4377 은 24 h 완주(exit 0, 20.48 M 사건, 237.1 Hz, onlbit=1, FADC==PRD 확인). 4378 은 DB 에 `onlbit=0` + 사유로 표시(시트 제외).
설정은 `_thr4067x80.config` 로 복귀(확인), 고아 0, 포트 0, crontab 줄 자기 삭제, 책임자 메일 rc=0. **수집은 대기 상태.** 교훈 : 로테이션 시각 = `rcsupervisor.log` 의 `cycle N launch` 시각 + `rotation=` 값 — rcterm 의 run-length 가 아니다.

**10 h 추가 시험 런 (사용자 지시 10-13 00:4x "4377 run 세팅으로 10시간만 더")** — rcterm.params 를 다시 `DataTaking_test_2026.config` 로(백업 `.bak-20261013`), 감시자를 **`--run-length 10 --max-cycles 1`** 로 띄움
(`--params` 뒤라 CLI 가 이긴다, §5.6) → run 4379 00:43:44 시작, THR 30 값 4377 과 일치 · DRAM 8/8 · LIBUSB 0 · ~234 Hz. 감시자는 **10:43:44 에 4379 를 닫고 스스로 멎는다**(새 런 없음). 대기자 `/Data_ssd/LOG/after-run-4379.sh`(setsid)가
감시자 종료를 기다려 설정을 `_thr4067x80` 으로 되돌리고 DB·고아 확인 뒤 책임자 메일(로그 `after-run-4379.log`). 재기동은 안 한다. ★ 이 방법(감시자 옵션)이 cron 예약보다 낫다 — 로테이션 시각을 셀 필요가 없다.

**✅ run 4379 수동 마감 (사용자 "daq run stop", 10-13 09:43)** — 10 h 예정보다 1 h 앞서 감시자 TERM → exit 0, 9 h 0 m, 7.62 M 사건, 235.2 Hz, onlbit=1, 고아 0. 대기자가 09:44:02 에 설정을 `_thr4067x80` 으로 되돌리고 책임자 메일(rc=0). **수집 대기 상태.**
시험값 30 개 자료 = run 4377 (24 h) + 4379 (9 h). 다음 런은 사람이 감시자를 띄울 때 4067×0.8 로 시작된다.

#### 11.212 ★★ 웹 서머리 발행이 27일 묶여 있었다 — 드라이브 실패를 치명적으로 읽던 버그와, 알림이 애초에 못 나가던 결함 (사용자 지시 "웹 서머리 드라이브 실패 치명적이지 않게 하네스로 고쳐줘", 10-10)

**하네스 첫 실전 코드 갈래** — code-engineer(구현, 2 라운드) → code-reviewer(검토, 2 라운드, 승인) → ops-scribe(이 절). 산출물
`/Data_ssd/LOG/harness/20261010_code-engineer_websummary-drive.md` · `20261010_code-reviewer_websummary-drive.md`.
증상을 처음 잡은 것은 §11.211 의 모의 실행 보고 `20261010_daq-status-inspector_smoke.md` 다.

**원인 (실측)** — `tools/monitor/publish_google.py` 가 드라이브 PNG 교체를 하나라도 실패하면 `sys.exit(1)` 을
냈고, `websummary.sh` 는 `run_stage` 관용구로 그 1 을 '단계 실패' 로 읽어 발행 전체를 막았다. 2026-09-14 부터
`[FAIL] publish` **585 회**, `last_run` 이 **4345 에 고정**, 완결 런 **28 개(4346~4373)가 대기**. **시트 쓰기
자체는 매시 정상이었다** — 01:35 회차 로그가 `[SHEET] 새 행 없음`(성공) 과 `[DRIVE] 0/20 개 교체` +
`[WARN] drive update 실패 … 로컬 png 없음` × 20 줄을 같이 찍고 `[FAIL] publish (exit=1)` 로 끝난다.
§11.191 에서 그림 파일 이름을 `NN_*.png` 번호순(지금 63 장)으로 바꾼 뒤 `config/websummary.map` 은 옛 이름
20 개(`bg_trend_*`·`rate_trend_*`·`veto_*`) 그대로였고, 지금 그림 63 장과 겹치는 이름이 0 개다.

**★ 알림이 한 번도 안 나간 이유** — `websummary.sh` 의 `NOTIFY` 기본값이 `$DIR/scripts/daq-notify.sh` 인데
`$DIR` 이 저장소 루트가 아니라 **`tools/monitor`** 였다. `tools/monitor/scripts/daq-notify.sh` 는 존재하지
않아 `[ -x ]` 가 거짓이 되고 알림이 조용히 빠졌다. `/Data/LOG/daq-notify.log` 에서 `event=websummary` 성공
기록이 **0 건**(실측, 같은 로그의 sheetlog 153·rotate 33·restart 30 과 대조) — 585 번 막히는 동안 아무도
몰랐던 이유다.

**고친 것 (커밋 `35d246f` 1 라운드 → 리뷰 반영 `9711963` 2 라운드, 승인)**
```
드라이브 교체 실패   WARN 요약 한 줄(사유별로 모음, 이름은 3개까지) + rc=0 로.  시트 쓰기 실패만 치명적(rc≠0, 그대로 유지)
알림 경로            NOTIFY/NOTIFY_PARAMS 기본값을 $DIR(tools/monitor) → $REPO(저장소 루트) 로. --status 에 notify 줄,
                    실행 불가면 ★ 표시 — 585 회 동안 이것이 보였으면 바로 잡혔을 결함이다
알림 중복 방지       드라이브 경고는 $FAILSTATE.drive 로 한 번만. 서명은 N/M·파일명을 뺀 "사유만" — 안 그러면
                    사람이 그림을 몇 장씩 올리는 동안 개수가 바뀔 때마다 다시 메일이 간다
출력 보존            $( ) 로 받지 않고 >>$LOG 로 흘리고 LOGPOS(단계 전 바이트 수)로 그 회차분만 WARN 을 찾는다
                    — 안 그러면 publish 도중 죽을 때 [SHEET] 감사 줄이 로그에서 통째로 사라진다
sheet_backup_dir     map_file 과 같은 규칙(저장소 루트 기준)으로 상대 경로를 푼다. config/websummary.params.example 에 문서화
```

**확인한 것 (실측)**
| 스위트 | 전 | 후 |
|---|---|---|
| tests/monitor-publish.test.sh | 10/10 | **13/13** |
| tests/websummary.test.sh | 18/18 | **23/23** |

리뷰 1 라운드가 지적 5 건(알림 경로 · §11.211 번호 충돌 · README 거짓 문장 · `sheet_backup_dir` 상대경로 ·
publish 도중 죽으면 SHEET 줄 소실)을 들어 "고치면 승인" 으로 반려했고, 2 라운드 재검토에서 다섯 건 전부를
재현으로 닫혔음을 확인하고 **승인**했다. 운영 디렉터리는 02:45 에 `9711963` 로 fast-forward, `--status` 가
notify 경로를 저장소 루트의 `scripts/daq-notify.sh` 로 보인다.

**남은 것**
- 리뷰 2 라운드가 남긴 후속 둘(발행을 막지 않음, 이 파일을 다음에 만질 때) : `sheet_backup_dir` 를 빈 값으로
  두면 `os.makedirs('')` 로 죽어 '시트 실패' 로 잘못 보고될 수 있다 → `p.get(...) or 기본값` 으로. `LOGPOS`
  가 0 으로 떨어지면(wc -c 실패) 이번 회차가 아니라 지난 회차의 WARN 을 다시 집을 수 있다 → 실패 시 WARN
  탐색을 건너뛰도록.
- **첫 회차는 28 런(4346~4373)을 한 번에 돈다** — 게이트에 회차 상한이 없고 legacy `ibd-summary` 가
  2 런에 1h35m(§11.190)이라 반나절~하루 flock 을 쥘 수 있다(예상, 실측 아님). 다음 cron 회차는 03:27.
- **그림 63 장을 드라이브에 올리고 `--init` 으로 map 을 다시 만드는 것은 여전히 사용자 몫** (§11.176·§11.191
  — 서비스 계정은 드라이브에 파일을 만들 수 없다). 그때까지는 매시 경고 한 줄만 로그에 남고 메일은
  사유가 바뀔 때만 다시 간다.

**✅ 첫 회차 (03:27 cron, 새 코드)** — 28 런(4346~4373)을 **8 분** 만에 처리해 03:35:09 `[DONE] last_run=4373`. 시트는 이미 최신이라 새 행 0, 드라이브는 `[WARN] drive 20/20 (로컬 png 없음)` 으로 경고만 내고 발행을 막지 않았다. legacy 페어링이 반나절 걸릴 것이라던 예상은 틀렸다 — 그 런들의 pair_summary 가 이미 있었다(추정).

**✅ 드라이브 그림 63 장 (04:3x, 사용자 "니가 올려")** — 서비스 계정은 파일을 못 만들지만(§11.176) 이 세션의 **사용자 계정 드라이브 도구**는 만들 수 있다. 다만 63 장을 base64 로 넘기면 수 MB 의 컨텍스트라,
**이름만 맞춘 1×1 자리표시 PNG(69 B) 63 장**을 공유 폴더 `rene-runsummary-png-20`(1IdUJ…)에 만들고(분류기가 두 번 무작위로 막아 재시도), `publish_google.py --init` 이 이름으로 찾아 map 63 줄,
이어서 publish 한 번으로 서비스 계정이 내용을 교체했다 : `[DRIVE] 63/63 개 교체`, rc=0. 옛 map 은 `websummary.map.bak-20261010`. 새 파일 id 로 만든 사이트 퍼가기 블록 v5 :
`/Data_ssd/LOG/rene-runsummary-sites-embed-v5.html` (시트 iframe + 7 절 63 장) — 사이트의 삽입 상자를 이것으로 갈아 끼우는 것만 사용자 몫. 옛 20 장은 폴더에 그대로(지워도 map 과 무관).
★ 다음에 그림 이름이 또 바뀌면 같은 방법 : 자리표시 → --init → publish.
**v6 블록 (05:xx)** — 사용자 : "화면이 다 보이지 않고 보기가 안 좋다 → 니가 직접 갈아 끼우고 깔끔하게". 63 장을 한 줄로 늘어놓은 v5 가 삽입 상자 높이에 잘렸다. v6 = 탭 8 개(런 표 + 그림 7 묶음) · 카드 격자 · 한글 캡션 ·
클릭 시 원본 · lazy 로딩. `/Data_ssd/LOG/rene-runsummary-sites-embed-v6.html` (드라이브 폴더 RENE_DAQ 에도 사본). ★ 첫 판은 map 의 fileId 뒤 줄바꿈과 시트 URL 의 `&amp;amp;` 이중 이스케이프로 링크가 깨져 있었다 —
삽입 블록을 만들면 **시트·썸네일 URL 을 익명 curl 로 200 확인**할 것(§11.176 의 사고와 같은 종류). **크롬 확장은 이 서버 세션에 안 붙는다** — Claude in Chrome 은 확장이 설치된 그 PC 에서 도는 Claude Code 와만 연결되므로, 사이트 편집은
사용자 PC 의 Claude Code 세션에서 `/chrome` 을 켜고 해야 한다(그 세션은 이 저장소를 clone 하거나 드라이브의 v6 사본을 읽으면 된다).

#### 11.211 ★ 하네스 v2 구성 — 에이전트 8 · 스킬 6 + 오케스트레이터 (사용자 지시 '하네스 구성해줘', 10-10)

`harness` 플러그인(revfactory/harness 2.1.0)의 절차로 만들었다. 범위는 사용자 선택(전체 7 역할), 하드웨어 권한은 "문서화된 복구 절차는 자동, 그 외 확인".
에이전트(`.claude/agents/`) : daq-status-inspector(sonnet, 읽기 전용) · daq-incident-responder(opus) · threshold-change-operator(opus) · monitor-analyst(opus) · backup-operator(sonnet) ·
code-engineer(opus) · code-reviewer(opus, 읽기 전용) · ops-scribe(sonnet). 스킬(`.claude/skills/`) : daq-status-check(+scripts/status.sh) · daq-incident-playbook · veto-threshold-change ·
run-summary-analysis · rene-code-change · ops-record-and-notify · **rene-daq-orchestrator**(혼합 : 서브에이전트 위임 + 코드는 생성·검증 쌍, Workflow 는 안 쓴다). 기존 스킬 둘은 그대로 연결.
스킬 본문은 §11 의 사건 기록에서 뽑은 분기표·금지 목록·정상 범위다 — 새 규칙을 만든 것이 아니라 흩어진 규칙을 한 자리에 모았다. 호출 조건·이력은 위 '## 하네스' 절, 회고·개선은 `harness:evolve`.
**모의 실행 (01:52)** — `.claude/agents/` 의 새 정의는 만든 직후 몇 분은 `subagent_type` 이 'not found' 라 general-purpose 에 정의·스킬 경로를 읽혀 대역했다(약 10 분 뒤 같은 세션에서 8 개가 올라왔다).
보고서 `/Data_ssd/LOG/harness/20261010_daq-status-inspector_smoke.md` 가 템플릿대로 나왔고 ⚠️ 둘을 잡았다 : ① **websummary 가 09-13(last_run 4345) 이후 매시 publish 단계에서 exit 1** —
드라이브 map 의 옛 그림 20 장이 로컬에 없다(§11.191 의 이름 변경, 사용자가 새 그림을 올리고 `--init` 하는 일이 밀려 있음). 발행 대기 28 런. ② 외장하드 백업 정지(하드 없음, §11.206).
대역이 짚은 스킬의 모호점 셋(로그 꼬리는 과거 · 침묵형 cron 로그 · 단일 값으로 인과 단정 금지)을 `daq-status-check` 에 원칙으로 넣었다.

#### 11.210 ★★ [보안] 채굴기 제거·재발 방지 — root 스크립트 둘(사용자 실행) + frontend 감시 cron (사용자 지시, 10-09 18:1x)

사용자 : "sklee 와 ojk 프로세스 모두 죽이고 관련 파일을 다 지우고, 로그에 기록하고, 다시는 이런 문제가 없도록 보안을 강화하라."
**frontend 에는 root 가 없다** (`sudo -n` 은 암호 요구, /dev/shm 은 sticky 라 남의 파일을 못 지운다). 그래서 root 몫은 스크립트로 만들어 사용자가 한 줄로 돌리고, 감시는 내 권한으로 cron 에 넣었다.

| 무엇 | 어디 | 하는 일 |
|---|---|---|
| 사건 기록 | `/Data_ssd/LOG/security-20261009/incident.log` | 09-10 접속 → 채굴기 기동 → crontab → 10-09 확정까지 시간순 (append-only) |
| **`cleanup-root.sh`** | 같은 폴더 (`sudo bash … [--dry-run] [--ojk]`) | sklee 의 /dev/shm·/tmp 실행 프로세스 kill -9 → sklee 전 프로세스 종료 → crontab 보관 후 제거 → `/dev/shm/.ICE-unix` `/dev/shm/sshd` `/tmp/.ICE-Unix` 삭제 → 09-10 이후 sklee 파일 목록 → `passwd -l sklee` + authorized_keys 보관 후 비움 → last/secure 발췌 → 3333 연결 재확인. `--ojk` 를 주면 ojk 계정 프로세스도 전부 종료 (★ 동료의 분석·Claude 세션이 끊기므로 따로 뺐다 — OOM 을 낸 grep 은 이미 죽었고 남은 것은 대기 루프뿐이라 기본에는 안 넣었다). 전부 `cleanup.log` 에 |
| **`harden-root.sh`** | 같은 폴더 (`sudo bash … [--apply] [1-6]`) | ① /dev/shm·/tmp noexec (fstab + remount) ② cron.deny sklee ③ firewalld 아웃바운드 3333/3334/4444/5555/7777/14444/45700 + 141.94.96.71 REJECT ④ sshd 키 전용·root 금지·MaxAuthTries 3 (★ 비밀번호만 쓰는 사용자가 있으면 먼저 키부터) ⑤ fail2ban ⑥ 분석 계정(1004·1005·1006) user slice MemoryMax 120 G (10-09 OOM 재발 방지, frontend 는 제외). 기본은 미리보기 |
| **`scripts/minerwatch.sh`** | 저장소 (cron `*/10`) | 읽기 전용 징후 : A 상대 경로로 뜬 ./sshd ./rcu-sched 류 · B /dev/shm·/tmp/.* 의 실행 파일 · C 채굴 풀 포트 연결 · D (참고) 다른 계정 300 % 이상 10 분. 징후가 있으면 책임자 메일(같은 징후 6 h 에 한 번), 해소되면 로그. `--status` `--dry-run` `--install-cron`. 시험 `tests/minerwatch.test.sh` 22 |

**밟은 것** — ① `printf "$body"` 가 본문의 `%` 를 서식으로 읽어 "300% 이상" 에서 깨졌다 → `printf '%b'`. ② `ss -tnH state established` 는 **state 필터를 주면 State 열이 빠져 4 열**(`0 0 local peer`)이다 — 픽스처를 5 열로 썼다가 C 가 안 잡혔다. 실물 출력을 복사해 픽스처를 만들 것(§11.177 의 교훈 그대로).
지금 `minerwatch.sh --status` 는 A(./sshd ./rcu-sched) · B(두 파일) · C(141.94.96.71 · .195 :3333) 를 잡는다. 첫 cron 이 같은 사건으로 또 메일을 내지 않게 상태 파일에 현재 서명을 심어 두었다 (6 h 뒤에도 남아 있으면 다시 알린다).

**✅ 결과 (사용자가 root 로 실행, 18:17~18:20)** — frontend 를 wheel 에 넣었지만 이 세션의 셸은 그 전에 떠서 sudo 가 안 됐고(`sg wheel` 은 분류기가 막음), 사용자가 직접 돌렸다.
```
cleanup --ojk   sklee 프로세스 96 → 0 (채굴기 2 + 날마다 쌓인 sh -c /dev/shm/sshd) · crontab 제거 (@reboot/@daily/@monthly /dev/shm/sshd, 사본) · 채굴 파일 삭제 · passwd -l sklee · 키 보관
                ojk 프로세스 전부 종료 → 18:17:27 ojk 가 재접속, Claude 원격 서버 6 개만 (무해). 3333 연결 0
secure 로그     sklee 비밀번호 로그인 4 회, 전부 해외 VPS : 09-10 11:47 206.189.3.86 (DigitalOcean NL) · 09-10 20:12 151.241.154.243 (FR) · 09-23 172.239.6.132 (Akamai FR) · 10-04 94.154.43.21 (NL) — ★ 비밀번호 유출 확정. 잠금이 맞다
harden 1 2 3 6  /dev/shm noexec (fstab+remount 확인) · cron.deny sklee · firewalld OUTPUT 3333/3334/4444/5555/7777/14444/45700 + 141.94.96.0/24 REJECT (success) ·
                user-1004/1005/1006.slice MemoryMax=120G MemoryHigh=100G (daemon-reload). ④ sshd 키 전용 · ⑤ fail2ban 은 아직 (fail2ban inactive)
결과            load 32 → 1.4 · minerwatch 18:20 '징후 해소' · DAQ run 4374 그대로 477 Hz (서브런 602)
```
**남은 것** — ④ `harden-root.sh --apply 4` 는 ojk·cheong 이 키로 접속하는지 확인한 뒤(비밀번호만 쓰면 잠긴다). ⑤ `--apply 5` 는 망이 되는 때. sklee 본인 확인 뒤 비밀번호 교체·`passwd -u`. 대화에 올린 root 비밀번호 교체.
**사용자가 한 것 (이 순서로, 모두 root)**
```
sudo bash /Data_ssd/LOG/security-20261009/cleanup-root.sh --dry-run     # 대상 확인
sudo bash /Data_ssd/LOG/security-20261009/cleanup-root.sh               # (ojk 까지 세우려면 --ojk)
sudo bash /Data_ssd/LOG/security-20261009/harden-root.sh                # 미리보기
sudo bash /Data_ssd/LOG/security-20261009/harden-root.sh --apply 1 2 3 6   # ④⑤ 는 키 확인·망 확인 뒤
scripts/minerwatch.sh --status                                          # '징후 없음' 이어야 한다
```

#### 11.209 ★★★ [보안] sklee 계정의 ./sshd · ./rcu-sched 는 모네로 채굴기(XMRig) — 9/10 프랑스 IP 접속 직후부터 11 코어 점유 (사용자 질문, 10-09 17:4x)

사용자 : "sklee 와 ojk 세션의 grep 이 뭘 돌리던 건지, 아직 도는지, 파일이 생기는 위치를 확인하라." **전부 읽기 전용** (남의 /proc 안쪽은 권한이 없어 명령줄·status·세계 읽기 파일만).

**sklee — 채굴기다 (§11.194 의 의심이 확정).**
```
pid 227242 ./sshd · 227835 ./rcu-sched   09-10 20:15 시작 · 각 535 % CPU · 18 스레드 · 2.1 GB · ppid 1 · 아직 돈다
실체      /dev/shm/.ICE-unix/rcu-sched (9.4 MB ELF stripped, md5 738339bd…) — 문자열에 XMRig 설정 : "algo": "rx/0", pool-{de,fr,hk,nyc}.supportxmr.com:3333/443/80, cryptonight
연결      141.94.96.71:3333 (OVH, 프랑스) 2 개  ← 채굴 풀 포트
지속화    /dev/shm/sshd (1.4 KB bash) : 2 분마다 rcu-sched 가 없으면 /dev/shm/.ICE-unix 또는 /tmp/.ICE-Unix 에서 재기동.
          sklee crontab 이 매일 00:00 에 이것을 띄운다 (root CROND 자식 sh -c /dev/shm/sshd 가 09-12 · 09-13 · 09-28 · 10-03 … 날마다 남아 있음)
침입      09-10 20:12~20:15 sklee 가 151.241.154.243(파리, AS399486) 에서 ssh 3 분 접속 → 직후 두 프로세스. 그 뒤 sklee 로그인 없음 → 계정 유출 의심
영향      load 26~32 (12 코어 중 11), 메모리 4.3 GB. 수집은 돌지만 배치가 2 배 느리다. 오늘 OOM 과는 별개
```
증거 사본 `/Data_ssd/LOG/security-20261009/` (watchdog 스크립트 · 바이너리 · 문자열 · ps · ss · dmesg). **책임자에게 긴급 메일(권고 : kill → crontab 제거 → 파일 삭제 → 계정 잠금·키 점검 → secure 로그 · 방화벽). 다른 계정이라 세션은 손대지 않았다.**

**ojk — OOM 을 낸 grep 은 ojk 의 Claude Code 원격 세션이 돌린 것이고 이미 죽었다.**
```
명령      grep -v "^Info\|Processing\|^$" <scratchpad>/psd/align.log | head -30   (PSDAlign.C 가 끝나길 기다리던 bash 래퍼 709714 · 723699 의 일부)
          = /home/ojk/analysis3 의 PSD 정렬 매크로 로그를 훑던 것. 245 GB 가 된 이유는 로그가 개행 없는 거대한 한 줄(ROOT 진행 표시 \r)이었을 가능성 — 스크래치(700)는 못 읽어 확인 못 함
지금      grep 1719105 는 OOM 뒤 reaped. PSDAlign.C · find / -maxdepth 4 도 끝났다. 남은 것은 sleep 루프 bash 래퍼 넷(무해)과 ccd-cli 세션 5 개(ojk RSS 합 1.3 GB), refpair 파이프라인 대기 루프
파일 위치 /home/ojk/analysis3 (results/*.pdf, 10-09 17:11) · /home/ojk/analysis3_refpair/SampleFiles/Step3 · /scratch/junkyo (2.2 T, SampleFiles 10-09 01:41). /scratch/RunSummary 에는 ojk 파일 없음
```

#### 11.208 ★★ run 4372 가 다른 계정의 OOM 으로 중단 — 4373 은 DRAM 미정렬, usbreset 1 회로 run 4374 재개 (10-09 08:22 ~ 08:29)

```
08:21:41  run 4372 정상 (서브런 512, 480 Hz, DAQ 로그 USB 오류 0)
08:22:01  rcterm 이 TCB 모니터 소켓을 잃음 (TCB 로그 host disconnected)        ← 시스템이 스왑 스래싱 중
08:22:14  커널 OOM : ojk(uid 1004) 세션(session-8918, 9/16 부터 열린 Claude Code 원격 scope)의 grep 이 anon-rss 245 GB / 250 GB
          → 'Out of memory: Killed process (grep)'. DAQ 프로세스는 안 죽었다
08:22:23  rcterm exit 2 → 감시자 restart #1 : daq·tcb·merger pkill → run 4372 는 'aborted' (DB), 4373 부팅. restart 메일(both) 자동 발송
08:23:17  run 4373 Running 477 Hz — ★ 그러나 TCB 로그 Fail to align DRAM 8/8 (pkill 로 죽인 뒤 보드 상태가 남음. §11.171 의 그 모양 — 계수는 나온다)
08:25:04  감시자 kill -TERM → 4373 정상 마감(exit 0, 서브런 2). DB 를 onlbit=0 + runlog 로 표시 (물리 자료 아님, 시트 등재 제외)
08:25:26  usbreset #1 → 확인 런(--no-db 999999, 3 분) : DRAM 8/8 정렬(delay 5 4 4 4 3 3 3 3) · LIBUSB 0 · 475 Hz  — 한 번으로 풀렸다 (전원 재투입 뒤와 달리)
08:29:02  감시자 재기동 → run 4374 Running · DRAM 8/8 · LIBUSB 0 · ~480 Hz · THR 4067×0.8 그대로
```
**뒷정리** — `badrun.sh --scan --run 4372 --quarantine --update-list` : 서브런 00513 (FADC 5.1 MB · SADC 0.87 MB, ROOT 로 안 열림) → `badrun/` (목록 627 런).
Merged 는 postrun 이 00512 까지 이미 만들어 두었고(잘린 SADC 의 앞부분은 읽힌다, §11.136) `runcheck.sh --run 4372 --fix` 로 PRD 00512 복구 → **FADC 513 = PRD 513 완결**, 자동 이동 대상.
veto-check : 4372 는 서브런 10·100 으로 다시 재어 4371 비교표 갱신(아래), 서브런 600 감시는 `veto-check-4374-s600.sh` 로 옮겼다. daqerr-watch-4372 는 heartbeat 의 런을 따라가므로 4374 도 본다 (4373 의 DRAM 8 건을 잡아 책임자 메일 1 통 + `daqerr-004373-*/`).
메일 : 원인·조치·남은 것을 전문가 목록 + 책임자에게 (08:3x, `--to both`).

**★ 교훈** — ① **이 PC 는 공용이다.** 다른 계정 프로세스 하나가 메모리를 다 쓰면 수집이 선다. DAQ 쪽에서 막을 방법이 없다 — cgroup 상한이나 분석 작업 분리는 책임자 몫.
sklee 의 ./sshd · ./rcu-sched (§11.194, 9/10 부터 11 코어, load 32) 도 그대로다. ② **감시자의 pkill 복구 뒤에는 TCB 로그의 `is aligned` 8 줄을 세어야 한다** — restart 가 성공한 것처럼 보여도
DRAM 이 안 맞은 채 24 h 가 돈다. 세션 모니터가 'USB/DRAM 오류 8 건' 으로 잡아 준 덕에 2 분 만에 알았다. 감시자 자체에 'Fail to align' 검사를 넣는 것이 백로그.
③ rcterm 은 소켓을 잃으면 곧바로 exit 2 다 — 스래싱 40 초를 못 버틴다. 모니터 소켓 재연결(§6 백로그)이 있었으면 4372 는 살았다.

**4371 대 4372 패널 비교 (veto-history, 각 서브런 10·100, % × 합계 = Hz)** — 4372 합계 482 Hz 중 늘어난 170 Hz 는 패널 2 (+134) · 8 (+49) 가 대부분
(문턱이 196/268→146/150, 307/150→160/172 로 내려가 문턱 바로 위 잡음), 패널 4·6 은 한쪽 1,400 이상→160 대로 내려와 처음 AND 가 걸림(12.5 · 19.9 Hz, 뮤온율의 10 배),
패널 9·11 은 160~360→1,400~1,600 으로 올라가 0 (4371 에선 0.4 · 2.1 Hz 로 뮤온율 수준). 패널 0·1 은 절반 이하, 12~14 는 같은 문턱이라 그대로. 표 전체는 `/Data_ssd/LOG/veto-check-4372-s100.log` 뒤 python 출력과 세션 기록.

#### 11.207 ★★ 문턱값을 run 4067 설정값의 80 % 로 — 새 설정 파일로 수집 재시작, run 4372 부터 (사용자 지시, 10-08 23:4x)

사용자 : "지금 veto 문턱이 run 4067 기준 설정값보다 얼마나 낮은지, 그리고 현재의 2 배로 올리면 4067 과 차이가 얼마인지 확인하라" →
"각 설정값의 80 % 로 설정해 수집을 다시 시작하자. 새 설정 파일은 기존 파일을 덮어쓰지 말고, 그 파일로 수집을 다시 시작하라."

**대조 (PRD S_THR, `psd/thr_by_run.tsv`)** — 현재(4347~4371) = REF(4183~4221)×0.8. run 4067(2026-04-30) 은 같은 값들이 **다른 채널 순서**로
있던 때라(2026-04-14 · 05-28 재배치, §11.197) 채널별 비율은 중앙값 0.80 이되 0.09~8 배로 흩어진다. 2 배로 올리면 중앙값 1.60. 사용자가 '4067 값의 80 %' 를 골랐다.

**한 것**
```
설정   새 파일 /home/frontend/ConfigFiles/DataTaking_IBD_sykim_2026_thr4067x80.config  (옛 파일은 그대로. 머리에 유래 주석, THR 옛 줄 2 개는 주석)
       SADCT THR = 285 201 131 307 146 150 234 363 196 160 268 404 206 164 354 179 160 172 1594 826 702 100 1410 1570 954 990 686 236 478 982
       config/rcterm.params 의 config= 가 새 파일을 가리킨다 (백업 rcterm.params.bak-20261008). dry-run 으로 INSERT·cp 대상이 새 파일임을 확인
재시작 23:46:01 kill -TERM <rcsupervisor> → run 4371 정상 마감 (exit 0, phase=ended, DB etime 기록, 고아 0, 7809 비어 있음)
       23:48:56 tmux daq:1.2 에서 같은 명령(rcsupervisor --params … -- --desc '<rundesc.txt 첫 줄>') → run 4372 Running
확인   TCB_004372.log SADCT THR = 위 값 그대로 · DRAM 8/8 정렬 · LIBUSB 0 (TCB·FADC·SADC) · DB 4372 config = …_thr4067x80.config
       계수율 4371 309.5 Hz → 4372 ~478 Hz (처음 40 s, FADC 477 · SADC 485). chainwatch 문턱(100 Hz 하한 · 20 k 경고) 안
감시   /Data_ssd/LOG/veto-check-4372.sh (PRD 12 개 뒤 veto-history → veto-check-4372.log) · /Data_ssd/LOG/daqerr-watch-4372.sh (48 h, 로그 daqerr-watch-4372.log,
       오류가 늘면 daqerr-004372-<시각>/ 에 증거 + 책임자 메일 런당 1 통)
기록   /Data_ssd/LOG/threshold-changes.log (사본 docs/) 에 10-08 23:45 행. 시트 Description 접두어 '비토 문턱값 변경' 은 append_runs.py 가 PRD S_THR 로 자동.
       docs/THRESHOLD-HISTORY.md 는 PRD 가 생긴 뒤 tools/psd/thr-history.sh 로 재생할 것
```
**★ 기억할 것** — 설정 파일은 이제 **두 개**다. 옛 `DataTaking_IBD_sykim_2026.config` 는 run 4371 까지의 기록이고 수집은 `_thr4067x80` 을 읽는다.
문턱을 또 바꿀 때도 **새 파일을 만들고 rcterm.params 만 바꾼다** (사용자 지시 : 덮어쓰기 금지). daq-tmux.sh 는 rcterm.params 를 그대로 쓰므로 재부팅 복구에 손댈 것 없다.

#### 11.206 ★ 외장하드 없이 버틸 수 있는 기간 (사용자 질문, 09-28) — 저장소 3 년, 경희대 2027-02 말

외장하드 8 회차 : RAW-008 (Z4ZBZE5Q) 09-22 가득 · PRD 세션은 베이 2 미장착으로 실패(code=1). 이후 하드가 없어 하드 백업 정지 (서버에 미이관 런 1,509 개 47 T).
경희대 자동 백업(dataflow 2 단계)은 정상 — 4358 까지 RAW 2,880 + PRD 1,441 파일. 80 % 문턱(~300 Hz) 뒤 24 h 런 = **RAW 38 G + PRD 36 G = 74 G/일**
(옛 1 kHz 는 ~300 G/일). 용량 : /Data_ssd 3.2 T · /data 31 T · 저장소 84 T · 경희대 **11 T (93 %)**.
→ 저장소 84 T = 1,130 일(3 년) · **경희대 11 T = 150 일 = 2027-02 하순** 이 먼저 찬다. 경희대가 차면 dataflow 2·3 단계가 막혀 /data 에 쌓인다(31 T, 1 년 더).
대책 후보 : RAW 만 보내기(38 G/일 → 290 일), 새 하드. ★ 경희대 쪽 정리는 관리자·사용자 승인 없이는 절대 안 한다 (§8). 하드 백업은 장기 보관용이라 급하지 않으나 옛 런 47 T 는 유일본.

#### 11.205 ★ 타겟 뮤온 NPE 스펙트럼을 veto 태그 유무 · 기간별로 (사용자 지시, 09-18 06:2x) — `tools/monitor/MuonSpec.C` · `muon-spec.sh`

사용자 : "4237~4348 데이터로 검출기 안 뮤온 에너지 스펙트럼을 veto 태그 유무에 따라, 런 전체와 월·주·런별로 따로 그려 태깅에 따라 타겟 스펙트럼이
어떻게 바뀌는지 보고 싶다." commit 3b88d97. 산출 `/scratch/RunSummary/muspec/<dst|dst_m2>/` : `muspec_all_all` · `muspec_month_<YYYY-MM>` ·
`muspec_week_<YYYY-Www>` · `muspec_run_<런>` (위 스펙트럼 태그/미태그/합, 아래 빈별 태그 비율) · `muspec_overlay_{months,weeks}` · `muspec_trend`(주별·런별
태그 비율 > 3000 / > 20000 NPE, 문턱 표식) · `muspec_summary.tsv` · `muspec.root`. 64 장 × 2 벌, zip `/Data_ssd/LOG/muspec-20260918.zip`.
정의 : 태그됨 = T_Muons 의 pe > 0(veto 가 걸리고 타겟에도 신호), 미태그 = T_Sat ∪ T_Singles. 둘 다 620 NPE(single 문턱 610.6) 위만. 기간은 서브런 중간 시각(지역시),
라이브타임은 서브런 등분. x = 두 PMT NPE 합(1 µs 적분, ~3.5×10⁴ 에서 포화 상한). 전 런 46 개 · 39.6 라이브 일, 두 벌 각 5 분.
```
                            패널 AND (dst)                              강한 veto (dst_m2)
전체    >3k  태그 59.1 %  (11.7 만/일 대 8.1 만/일)    >20k 71.7 %       >3k 83.7 %   >20k 93.7 %
2026-06 (4237)  >3k 72.0 %  >20k '100 %' ★                               85.3 %  /  94.7 %
2026-08         54.8 %  /  64.2 %                                        84.5 %  /  93.5 %
2026-09         58.1 %  /  69.3 %  (W37 66/79 % = 4344~4346 ch2 100 되돌림 · W38 49/58 % = 4347~ 80 % 문턱)   82.0 %  /  93.4 %
빈별 비율 (dst) : 3,000 NPE 아래 0 → 3~5k 에서 60 % 로 급등 → 1~2×10⁴ 에서 80 % 최대 → 포화 영역(>2.5×10⁴) 에서 55~65 % 로 다시 내려온다
빈별 비율 (dst_m2) : 620~3k 에서도 8~15 % (γ·잡음까지 veto) → 3k 위 75 % → 1~2×10⁴ 96 % → 포화 영역 90 %
```
**★ 사용자가 보려던 그림 (두 번째 지시, 07:2x)** — 위아래 두 패널이 아니라 **한 캔버스에 veto 컷 전(태그 무관 전체) 과 컷 뒤(태그 안 된 것만) 스펙트럼**을
같이 : `muspec_cut_<kind>_<key>[_log].png` · `muspec_cut_overlay_{months,weeks}[_log].png` (실선 = 컷 전, 점선 = 컷 뒤, 색 = 기간). 기본 선형(5,000 NPE 아래
γ 는 위로 잘림), 로그는 `_log`. 사용자는 **선형축을 선호**한다 — 앞으로 기본은 선형, 로그는 따로 (메모리 plot-rules 에 적음). commit b2e0d0b · c7bd0c0.
```
컷 뒤 남는 뮤온 (>3k / >20k NPE, 하루)   패널 AND (dst)                       강한 veto (dst_m2)
2026-06 (4237)     10.2만 (48 %) / 3.5만 (40 %) [재생성 뒤]   3.3만 (15 %) / 4.9천 (5 %)
2026-08            9.5만 (45 %) / 3.0만 (36 %)              3.5만 (16 %) / 5.6천 (6 %)
2026-09            8.9만 (42 %) / 2.7만 (31 %)              3.9만 (18 %) / 6.0천 (7 %)
```
즉 패널 AND 컷은 관통 뮤온 봉우리(2.2×10⁴)를 1/3 로만 줄이고, 강한 veto 는 1/15 로 줄인다. 봉우리 모양은 컷 뒤에도 같다 (새는 것은 에너지에 무관).

**읽는 법.** ① 스펙트럼 모양은 기간에 무관하게 같다 (2×10³ 아래 γ 배경, 5×10³~10⁴ 골, 1.5~2.5×10⁴ 의 관통 뮤온 봉우리, 3.5×10⁴ 포화). 태깅이 바꾸는 것은
**비율**뿐이고 그 비율은 문턱·HV 이력을 그대로 따른다 (trend 의 계단 = THR 4340/4341/4344/4347). ② 패널 AND 는 봉우리에서도 80 % 를 못 넘고
포화 영역에서 더 떨어진다 — 큰 샤워는 옆면(살아 있는 패널이 적은 쪽)으로 새거나 SADC 가 함께 포화·오버플로한다. 강한 veto 는 96 % 까지 올린다.
③ dst/ 의 4237 은 **스키마 1(T_Sat 없음)** 이라 6 월의 '미태그 포화 뮤온' 이 빠져 >20k 100 % 로 나왔다 → `/Data_ssd/LOG/dst4237-rebuild.sh` 로 파형부터
다시 만들었다(8.2 h, sat 832,337, 옛 캐시는 `cache.schema1-4237/`). ✅ 재생성 뒤 6 월 : >3k 태그 51.7 % · >20k 59.7 % (8·9 월보다 낮다 = 옛 '50 %' 문턱 시절),
전체 55.4 / 65.1 %. 6 월의 봉우리가 8·9 월보다 35 % 높다(하루 8.8 만 대 8.3~8.9 만은 같으니 모양 차이 — 그때 PMT 이득/HV 가 달랐다).

#### 11.204 ★★ 백업 5 회차 시작 + 라벨이 자동으로 안 붙던 이유와 수정 (사용자 지시, 09-16 16:0x)

사용자 : "새 하드 두 장 마운트했다. 백업 시작. 백업 로그를 확인·갱신하고, 라벨이 제대로 안 적힌 것 같으니 기록을 면밀히 검토해 통합적·체계적으로
라벨링하라 — 그 기록대로 스티커를 붙이겠다. 자동 기록이 안 된 이유도 파악해 고쳐라."

**상태 (16:0x)** — 4 회차(09-15 00:17 ~ 20:48)는 RAW 하드 Z4ZBZE7F · PRD 하드 Z4ZBZEBA 가 가득 차 code=3 으로 끝났고(남은 런 RAW 1,630 · PRD 1,378),
시트에는 그 회차의 108 행이 **Disk Label 이 빈 채** 붙어 있었다. 새 하드 : /backup_hdd = Z4ZBZE3M (sdb1) · /backup_hdd_2 = Z4ZBXG5Y (sdc1), 둘 다 비어 있고
`RENE_data_backup` 이 frontend 소유(쓰기 가능). 5 회차를 같은 사슬로 띄웠다 : `backup_raw_then_prd.sh` (16:13, RAW → 끝나면 PRD), 첫 런 002529 부터 50 MB/s.

**★ 라벨이 안 붙은 이유** — 라벨을 주는 코드가 `rebuild_backup_sheet.py --scan` 에만 있었다. 매시 cron(`append_backup_rows.py`)은 행을 붙이면서
'Disk Label' 을 사람 열로 보고 비워 두었고, 하드를 꽂을 때마다 사람이 `--scan` 을 돌려야만 정본(`disks.tsv`)에 번호가 생겼다. 09-15 의 두 장은 아무도
스캔하지 않았다. 즉 **기록은 자동이었지만 라벨은 수동이었다.**
**고침 (commit aa59486 · a309e19 + 후속)** — `tools/sheetlog/backup_labels.py`(정본 읽기 · `ensure_label` 자동 부여 · `--reserve` 예약 · `update_stats` ·
`regen_md`) 를 두고, `append_backup_rows.py` 가 새 시리얼을 보면 parts_index 의 종류(raw/prd)로 **그 자리에서 다음 번호를 주고** Disk Label 에 싣는다
(`[LABEL]` 줄 → cron 로그·메일). UUID 만 아는 옛 기록에는 새 번호를 주지 않는다(스캔 때 시리얼로). `--fill-labels` 가 이미 있는 행의 빈 칸을 정본으로
채운다(우리 탭, 그 칸만 batch_update, 되대조). 정본의 런 수·파일·GB·마지막 시각도 기록 합으로 채운다. 시험 backup-sheetlog 45 → 60.
실행 : `backup-sheetlog.sh --fill-labels` → 정본에 RAW-004 (Z4ZBZE7F) · PRD-003 (Z4ZBZEBA) · RAW-005 (Z4ZBZE3M, 5 회차 첫 행) 추가, 시트 108 칸 채움 + 1 행.
`--reserve Z4ZBXG5Y … prd` → **PRD-004** (베이 2, PRD 세션이 시작되면 그대로 쓴다).
**★ 밟은 것** — `--dry-run` 은 정본을 안 쓰므로 새 하드 셋이 전부 '다음 번호'로 같게 보인다(RAW-004 가 둘). 실제 실행은 시간순으로 번호가 갈린다.
그리고 fill 모드에서 옛 기록의 하드를 새 행보다 **먼저** 올려야 번호가 처음 담은 순서가 된다 (첫 판은 오늘 하드가 RAW-004 를 받을 뻔했다).

**라벨 체계 (스티커, 정본 `docs/BACKUP-DISKS.md` 32 장)** — `RENE-<종류>-NNN` + 시리얼. 종류는 담은 것(RAW / PRD / MERGED / ALL), 번호는 종류별 처음 담은 순서.
```
RAW  001 ZK206JXR (05-11) · 002 ZK2060HX (08-27) · 003 Z4ZBXG5B (09-13) · 004 Z4ZBZE7F (09-15) · 005 Z4ZBZE3M (09-16, 지금 베이 1)
PRD  001 ZK206L7N (08-26) · 002 Z4ZBZE6T (09-13) · 003 Z4ZBZEBA (09-15) · 004 Z4ZBXG5Y (09-16 예약, 지금 베이 2)
MERGED 001 ZK205ZZF · ALL 001~022 (§11.188 표 그대로)
```
정본은 운영 디렉터리의 파일이 바뀌므로 work 클론에 복사해 커밋했다(운영 쪽 `git checkout -- docs` 뒤 pull). 라벨을 손으로 바꾸려면 `disks.tsv` 만 고친다 — 도구는 있는 라벨을 지킨다.

#### 11.203 ★ fast-n prompt 모양을 평평 대신 지수로 (fn_norm_mode 2, 사용자 지시, 09-16 03:3x)

사용자 : "fast-n 모양 지수 적합으로 바꿔서 다시 그려 달라" (§11.200 재생성 뒤 판정의 다음 손잡이 ①). commit 49f85b0.
`BuildDaily.C` 의 `fn_norm_mode = 2` : on − 우발 prompt 를 두 대조 구간(`fn_fit_ranges_mev = 4.2,7.0,9.6,12.0` — IBD 봉우리 3~4 와 n-Gd 8 MeV
언덕 7.6~9.4 를 피한다)에서 A·exp(−E/λ) 로 적합(빈 오차 √(on + s²·off))해 신호창 1.2~12 전체에 편다. 모양 히스토그램 `hFnShape` 하나를 표(창 몫)·
그림 37~48·60/61 이 같이 쓴다. 대조 구간의 기대 IBD(~4 개)는 fast-n(~250)의 2 % 라 무시. 시험 monitor-daily 28 → 32. 운영 monitorcuts 를 2 로 (백업 `.bak-20260916-fn2`).
```
n-Gd, 43 일 (34.2 라이브 일)     평평 (모드 1, 8.5~12 꼬리)      지수 (모드 2)
적합                              —                              λ = 7.08 ± 1.04 MeV, A 36.0, χ²/ndf 26.5/24 (26 점)
fast-n 총량 (신호창)              846                            842        ← 총량은 같다. 모양만 낮은 에너지로 기운다
창 3~7 MeV fast-n 몫              313 (0.370)                    360 (0.428)
창 후보                           115 ± 24 = 3.36 ± 0.69 /day    68 ± 24 = 1.99 ± 0.69 /day
창 / 기대(0.20 /day, 6.8 개)      17                             10
잔여 모양 (그림 60)               3~4 MeV +25/빈, 5~6 MeV −5/빈   3~4 MeV +10/빈, 4~7 MeV ≈ 0
```
**읽는 법.** 지수 모양이 4~7 MeV 의 잔여를 0 으로 맞추고 창 후보를 절반으로 내렸다(2.9σ). 남은 것은 3.0~3.8 MeV 의 ~60 개 — 원자로 템플릿이 최대인 자리이지만
2.2 MeV(n-H γ) 언덕의 꼬리가 3 MeV 위로 새는 것(예 : 포획 γ 두 개가 겹친 사건)과 통계로는 못 가른다. 기대(6.8)의 10 배이므로 여전히 배경이 주도한다.
남은 손잡이 : 원자로 on/off 대조(§11.201)와 통계. 그림 41 이 지수 fast-n 성분을, 60/62 가 창 검수·창 rate 를 보인다 (웹 폴더 동기화 03:4x).

#### 11.202 ★★ 한빛 호기별 출력을 시간마다 기록 — cron 47 분 + @reboot, 로컬 TSV 정본 + 구글 시트 KHNP_daily_power 탭 (사용자 지시, 09-15 19:0x)

사용자 : "1·2 호기는 예방정비로 출력이 없고 3~6 호기는 ~1 GW 발전기 출력이 실시간으로 갱신된다. 필요한 것은 발전기 출력이 아니라 핵분열 열출력이니
환산하고, 한 시간마다 사이트에서 값을 불러와 일일 단위로 기록해 두어 나중에 기대 중성미자와 비교할 수 있게 하라. 새 구글 시트 탭(gid 748730312)에
기록하고, 24 시간 백그라운드로, 재부팅 뒤 망이 붙으면 자동으로, 안 되면 책임자에게 메일, 수동 실행 매뉴얼도."

| 파일 | 하는 일 |
|---|---|
| `tools/reactor/expected_ibd.py` | KHNP `POST /branch-operation-info-by-plant`(branchCd BR0303 · 2311~2336) 읽기 · 좌표/열출력/타겟 상수 · `expected(pct)` |
| `tools/reactor/reactor_power_log.py` | 한 줄 기록기. 26 열(시트 탭 폭) : 호기별 status/원자로 출력 %/발전기 MW · **열출력 합 = % × 정격**(1·2 호기 2,775, 3~6 호기 2,815 MWth) · 발전기 환산 열출력(대조) · flux · 기대 IBD/day · 3~7 MeV 창 몫. 날짜가 바뀌면 지난 날짜의 **일일 평균 행**(type=day). 정본은 로컬 TSV, 시트는 (datetime,type) 짝으로 빠진 행을 메우며 되읽어 대조. rc 0/2/3/4 |
| `scripts/reactor-power-log.sh` | cron 래퍼 : flock · 망 대기(최대 20 분, @reboot 용) · 연속 2 회 실패 → 책임자 메일(같은 사유 6 h 에 한 번) · 복구 메일 · `--dry-run/--status/--install-cron/--no-notify` |
| `docs/REACTOR-POWER-LOG.md` | 운용 매뉴얼 (수동 실행 · rc 표 · cron 재설치) |
| `tests/reactor-power-log.test.sh` | 17 건 (fixture JSON `tests/fixtures/khnp_hanbit_20260915.json` · TSV 시트 대역 · 가짜 메일) : 26 열·환산값·일일 행·dry-run·실패/복구 메일·시트 막힘 뒤 메움·잠금·cron 환경 |

★ 원자로 출력 % 가 곧 열출력 비율이라 그것이 정본이고, 발전기 MW 는 정격 발전 효율(1,040 MWe/2,815 MWth)로 나눈 대조 열이다 (정상이면 1 % 안에서 같다).
crontab : `47 * * * *` + `@reboot` (`--install-cron`, 옛 crontab 은 `~/crontab.bak-<시각>`). 시트 열은 자동 갱신되고, 기대 IBD 는 `monitorcuts` 의
`daily_expected_ibd_per_day` 에 손으로 옮긴다 (호기 상태가 바뀔 때). 밟은 것 : 래퍼가 `REACTOR_PY_ARGS` 를 낱말로 나눠 `--now 'YYYY-MM-DD HH:MM'` 의
공백이 깨졌다 → `T` 구분도 받는다.

#### 11.201 ★★ 이 자리에서 기대되는 원자로 ν̄ flux 와 IBD 수 — 한빛 1·2 호기가 정지 중이라 하루 0.35 (사용자 지시, 09-15 18:4x)

사용자 : "검출기와 발전소의 상대 좌표(vDet · vRct[0..5], rct[0] = 1 호기)로 KHNP 사이트의 호기별 출력에 따른 중성미자 방출·flux·검출 기대량을
계산하라. 검출기는 RENE PTEP 논문(doi 10.1093/ptep/ptaf101 = arXiv:2507.22376) 참고, NEOS 타겟의 1/4 쯤." → `tools/reactor/expected_ibd.py`.

```
거리(m)  1 호기 1563.8 · 2 호기 1460.8 · 3 호기 1397.8 · 4 호기 1380.1 · 5 호기 1409.4 · 6 호기 1483.0      (좌표는 m 단위, 호기 간격 256 m)
열출력   1·2 호기 2,775 MWth (WH 3-loop) · 3~6 호기 2,815 MWth (OPR-1000) = 16.8 GWth (논문 평균 16.4)
타겟     Gd-LAB 270 L (논문 Table, 1200 mm × ⌀534 mm) ≈ 232 kg → 양성자 1.71×10²⁸ (NEOS 1,008 L 의 27 % — 사용자 짐작 1/4 과 같다)
ν̄ 방출   3.05×10¹⁹ fission/s/GWth × 6 ν̄ = 1.8×10²⁰ ν̄/s/GWth.  σ_f = 5.9×10⁻⁴³ cm²/fission (Daya Bay)
효율     논문 "24 m 에서 하루 ~300 IBD" 를 같은 식(효율 없이 1,030/day)으로 역산 → 0.29 (NEOS 관측률로 맞춘 선택 효율)
KHNP 실시간 (18:48, POST /branch-operation-info-by-plant, branchCd BR0303 · 2311~2336)
        1 호기 정지 (28 차 계획예방정비 2025-12-09 ~ 2027-03-31, 계속운전 설비개선) · 2 호기 정지 (28 차, 2026-09-11 ~ 2027-03-25)
        3·4·5·6 호기 원자로 출력 100 %, 발전기 1,034~1,041 MW
결과     flux 8.2×10⁹ ν̄/cm²/s (6 호기 전부면 1.17×10¹⁰) · IBD 효율 전 1.18 /day (1.70) · ★ 효율 후 0.35 /day (0.49)
        호기별(효율 후) : 3 호기 0.088 · 4 호기 0.091 · 5 호기 0.087 · 6 호기 0.079 /day
```
즉 사용자의 "하루 1 개 있을까 말까" 는 지금 원자로 상태에서는 **하루 0.35** 이고, 3~7 MeV 창(효율 0.58)에서는 **0.20 /day = 33 일에 6.6 개** 다.
§11.200 ③ 의 1.8 ± 0.6 /day 는 그 9 배 — 남는 것이 배경이라는 판정이 더 강해진다 (재생성 뒤 값으로 다시 볼 것).
4d 의 기대치를 상수 1.0 에서 monitorcuts `daily_expected_ibd_per_day`(운영 0.345, 백업 `.bak-20260915-exp`) 로 바꿨다 — 호기 상태가 바뀌면 이 도구를 다시 돌려 갱신.
계통 : σ_f ±3 % · 타겟 밀도/H 분율 ±5 % · 효율은 NEOS 선택 기준을 그대로 옮긴 것이라 우리 컷(강한 veto −12 %, multiplicity, 3~7 MeV 창)과는 별도로 곱해야 한다.

#### 11.200 ★★ 런별 파이프라인도 mode 2 · 원자로 스펙트럼을 기준으로 한 prompt 창 · 통계 검수 — 하루 1.8 ± 0.6 대 기대 0.6 (사용자 지시, 09-15 13:0x ~ 14:xx)

사용자 : "런별 파이프라인 veto 도 mode 2 로. prompt 스펙트럼의 2.2 · 8 MeV 언덕은 두 중성자 사건일 가능성이 매우 크다. 원자로 실험들이 보고한
중성미자 검출 신호의 에너지 스펙트럼을 레퍼런스로 페어링 기준을 삼아라. 원자로에서 멀어 하루 1 개 있을까 말까 하니 페어링 뒤 통계를 검수하고
과하면 컷을 더 걸어라." (commit d46d634 + 후속)

**① 런별 지표 → dst_m2.** `metrics.sh` 가 monitorcuts 의 새 키 `metrics_dst_subdir`(운영 = dst_m2) 로 DST 폴더를 고른다(`BuildMetrics(…, dstSub)`).
legacy(ibd-summary, PRD 재독)는 분석 코드의 패널 AND veto 라 뜻이 달라 **`--verify` 대조를 건너뛴다** — websummary 는 `[SKIP] metrics-verify` 를 찍고
게이트·자가치유를 지나가며, metrics 가 읽는 mode-N 빌드는 실패하면 발행을 막는 단계(run_stage) 로 올렸다 (daily 만 읽는 판은 WARN). 시험 websummary 16 → 18.
운영 : 47 런 `metrics.sh --force` 재계산(13:49) → bg-trend · rate-trend 재생성. 4325~4328 은 서브런 0 하나가 깨진 빈 런(live 0)이라 mode-2 DST 가 없고 행은 0 그대로.
mode 2 로 바꾸며 `VetoAdcEff.C`(scratchpad) 로 S_ADC 컷을 다시 쟀다 (run 4347, 80 % 문턱) : 타겟 관통 뮤온(>20000 NPE) 태깅 패널 AND 50 % · 비트 84 % ·
S_ADC>50 94 % (>20 이면 98 % 이지만 타겟만 있는 보통 사건의 74 % 를 가짜 veto — 50 은 6 %, 120 은 1.4 %/92 %). **50 을 그대로 둔다.**

**② 원자로 참조 신호창 (4d).** 문헌 — Daya Bay PRL 116 061801 · RENO PRL 116 211801 : IBD prompt(가시 에너지)는 ~1.5 MeV 에서 시작해 **3~4 MeV 최대,
8 MeV 위는 ~1 %** (4~6 MeV 에 ~10 % 의 '5 MeV 초과'). 코드에 참조 모양을 넣었다 — `ReactorPromptShape()` : Mueller et al. PRC 83 054615 (2011) Table VI 의
exp(Σα_p E^(p−1)) (pdftotext 로 원문 표에서 대조) × Vogel–Beacom σ ∝ E_e p_e, E_vis = E_ν − 0.782, 핵분열 분율 0.564/0.076/0.304/0.056, σ_E = 0.12√E
(AmBe n-H 봉우리 σ 0.179 @2.23). 실측 잔여(42 일, dst_m2) 는 **1.2~2.8 MeV(n-H 2.2 MeV γ + Compton) 와 7.6~9.4 MeV(n-Gd 8 MeV) 에만 있고 3~7 MeV 는 비어 있다**
— 사용자 진단대로 두 중성자 가족이다. 그래서 `daily_prompt_lo_mev = 3.0` · `daily_prompt_hi_mev = 7.0` 창으로 후보를 센다(표 열 `n_on_win … rate_win`, 그림 60/61
검수 · 62/63 창 rate). 창 밖 스펙트럼은 37~58 에 그대로 남는다. 템플릿 효율 : 창 0.576 · S1 창(1.2~12) 0.991.

**③ 통계 검수 (n-Gd, 33.0 라이브 일, 44 런)** — 그림 60.
```
창 3~7 MeV : on 361 · 우발 49.5 · fast-n 244.4 (평평, 8.5~12 MeV 꼬리 규격화의 창 몫 0.37) · Li/He 7.9  →  후보 59 ± 20 = 1.79 ± 0.61 /day
기대        하루 1 IBD × 창 효율 0.576 = 0.58 /day (33 일에 19.0)  →  창/기대 = 3.1 (통계 ±1.1)
창 안 쌍 Δt (우발 바닥 고정 + τ=34 µs 고정) : 상관 쌍 293 = fast-n + IBD 가 같은 포획 시간이라 Δt 로는 못 가른다
fast-n 규격화 의존 : 꼬리를 9.5~12 로 하면 fast-n 163 → 후보 141 ± 20 (4.3 /day). 4.2~7 MeV 잔여가 8.5 꼬리로는 0 근처, 9.5 꼬리로는 +4/빈 → 8.5 가 맞다
multiplicity 창 1000/1000 µs : on 361 → 322 (−11 % = single 80 Hz × 1.6 ms 의 무작위 손실), 후보 70 ± 19 (2.1 /day) — 배경은 그대로, 효과 없음
남는 초과는 3.0~4.0 MeV 에 몰려 있다 (53 ± 15, 1.6 /day) = 원자로 스펙트럼이 최대인 자리.  통계로는 아직 못 가른다
```
**판정.** 강한 veto + multiplicity + 원자로 창 뒤의 후보는 하루 1.8 ± 0.6 (fast-n 규격화 계통 ~±1.3) 로 기대 0.6 의 3 배 안팎이고, 남는 것은 에너지에
평평한 상관 성분(fast-n 꼴)이다. Δt(포획 34 µs)·PSD(FoM 0.5)·다중도 창·veto 늘리기로는 더 못 깎는다 — **컷이 아니라 fast-n 뺄셈의 정확도 문제**다.
하루 ≲1 과 모순되지는 않는다(2σ 안). 다음 손잡이는 (a) fast-n 규격화를 창 밖 두 구간(4.2~7 의 평평함 + 9.6~12)으로 동시에 맞추는 것, (b) 통계 —
한 달 더 쌓으면 3~4 MeV 초과의 유의도가 갈린다. 변형 세 벌은 `/scratch/RunSummary/winstudy/{v2_fn95,v3_iso1000,v4_both}/` 에 남겼다.
**★★ 그림 62 가 잡은 mode 2 의 구멍 — pedestal 이 컷 위로 올라간 채널이 single 을 통째로 지운다.** 6 월(run 4237) 의 06-16~19 가 −7 /day 였다 :
그 날들의 on 쌍이 0 — dst_m2 의 4237 은 서브런 1440~7200 에 **single 이 0 개** (뮤온은 mode 0 의 1.3~1.9 배). `AdcFrac.C`(scratchpad) 로 재니 그 서브런들은
**ch7 의 S_ADC 가 사건의 100 %** 에서 50 을 넘고(pedestal 이 컷 위), ch13 도 42 %. 전 런을 대조하니 **4237~4307 의 24 런이 mode 2 에서 single 을 15~81 % 잃고
있었다** (4286·4288 ch29 82 % · 4302 ch29 21 % · 4237 ch3/7/13). 4313 이후는 멀쩡(≥ 85 %). 즉 09-14 의 "mode 2 는 −7 %" 는 run 4345 만 본 값이었다.
**가드 (commit 아래)** — `ReneScanAdcNoise()` : 서브런마다 S_ADC·S_Triggered 만 먼저 읽어 채널별로 '비트 꺼진 사건 중 S_ADC > 컷 비율' 을 재고
`gReneAdcNoiseFrac`(0.10) 을 넘는 채널은 그 서브런의 ADC 판정에서 뺀다 (비트 판정은 그대로). T_Info 에 `muon_adc_noise_frac · adc_excl_subruns ·
adc_excl_channels`, `[ADC ]` 로그 줄. 실측 4237 sub 3000 : mode 0 single 5,635 · mode 2 가드 없이 0 · 가드 5,101 (ch7·13 제외). 시험 monitor-dst 8 → 9.
재생성 `/Data_ssd/LOG/m2-rebuild.sh` (24 런 + 대조 4345, 3 병렬 `--force`, 약 9 h) → 끝나면 metrics·bg/rate-trend·daily 를 다시 만들고 웹에 복사한다.
**그 전까지 위 ③ 의 수치(1.8 ± 0.6 /day 등)는 4313 이후 런이 주도한 값이고, 6~8 월 런의 몫은 과소다** — 재생성 뒤 다시 읽을 것 (`m2-rebuild.log` 의 [WIN] 줄).
시험 : websummary 18 · monitor-daily 28 · monitor-metrics(4346) · monitor-dst 9.
**✅ 재생성 결과 (09-16 03:00, `m2-rebuild.log`)** — 24 런의 서브런 28,117 개를 파형부터 다시 만들었다 (16:00 → 02:37, 3 병렬). 가드가 뺀 채널 :
4237 은 서브런 7,382 개에서 ch 2·3·7·13·16·20, 4280~4307 은 전 서브런에서 **ch29** (09-01 HV 사고 뒤 08~09 월 초 내내 pedestal 이 컷 위였다), 4345 는 0.
```
                       재생성 전 (가드 없음)          재생성 뒤 (pedestal 가드)
4237 single (mode 0 69.4 M)   29.1 M (42 %)              61.2 M (88 %)
4288 nGd  ibd / acci / single  44 / 9 / 4.10 M            67 / 12 / 6.68 M     (mode 0 single 7.33 M)
4305                           46 / 6 / 5.31 M            70 / 11 / 6.89 M
4291                           18 / 2 / 2.00 M            44 / 9 / 3.96 M
4345 (가드 안 걸림)            77 / 19 / 6.94 M           77 / 19 / 6.94 M     ← 그대로
날짜별 n-Gd (43 일, 34.2 라이브 일)  on 1,994 · 우발 452 · fast-n 660 · Li/He 23 → 858     on 2,656 · 우발 605 · fast-n 846 · Li/He 39 → 1,166
창 3~7 MeV                     on 361 · 우발 49.5 · fast-n 244 · Li/He 7.9 → 59 ± 20 = 1.8 ± 0.6 /day (33.0 d)
                                                          on 503 · 우발 61.4 · fast-n 313 · Li/He 13.4 → 115 ± 24 = 3.36 ± 0.69 /day (34.2 d)
기대 (§11.201, 0.345 × 창 효율 0.576)                    0.20 /day = 34.2 일에 6.8  →  창/기대 = 17
창 안 쌍 Δt (우발 고정 + τ=34 µs 고정) 상관 293           상관 416 (= 창 on 의 83 %, IBD 기대 6.8 은 그 2 %)
6 월(4237) 날짜별 창 rate      −7 /day 로 4 일 (single 0)  2~14 /day, 음수 없음 (그림 62)
```
**판정 (재생성 뒤).** 창 안 쌍의 83 % 가 τ = 34 µs 의 상관 쌍이고 기대 IBD 는 그 2 % 다 — 남는 3.4 /day 는 fast-n 뺄셈의 모양 오차다 : 그림 60 에서 잔여가
3~4 MeV 에 +25/빈, 5~6 MeV 에 −5/빈 이라 fast-n prompt 는 평평하지 않고 에너지가 낮을수록 많다(양성자 되튐 스펙트럼). 8.5~12 MeV 꼬리로 규격화한
평평 모양은 3~4 MeV 를 덜 빼고 5~6 MeV 를 더 뺀다. **다음 손잡이** : ① fast-n 모양을 평평 대신 지수(4.2~7 + 9.6~12 MeV 에서 기울기 적합)로,
② 원자로 on/off 대조 — 2 호기가 09-11 에 섰고(0.08 /day 몫) 1 호기는 2027-03 까지 서 있어 6 호기 전부일 때(0.49)와 비교할 자료가 쌓인다,
③ 통계 — 이 S/B(2 %) 로는 창 후보의 통계 오차(±0.7 /day) 가 기대(0.2 /day) 보다 커서 하루 단위 검증은 불가능하고 달 단위 합만 뜻이 있다.

**밟은 것 둘 (재생성 배치)** — ① 병렬 워커 셋이 같은 `BuildMonitorDst.C` 를 동시에 ACLiC 컴파일해 `_dict.cxx` 를 서로 지워 셋 다 4 초 만에 죽었다 →
**병렬로 띄우기 전에 `dst-build.sh --list 999999 --muon-mode 2` 한 번으로 .so 를 먼저 만들 것.** ② `dst-build.sh --force` 는 DST 만 다시 쓰고
**서브런 캐시(cache_m<N>/)는 그대로 읽는다** (`캐시 1440 / 새로 0`). 파형부터 다시 만들려면 그 런의 캐시 파일을 치워야 한다 —
24 런 28,117 개(9.7 GB)를 `/scratch/RunSummary/cache_m2.noguard-20260915/` 로 옮겨 두고 다시 띄웠다 (15:5x). 확인이 끝나면 지워도 된다.

#### 11.199 ★★ 문턱 80 % 데이터(run 4347)로 그림 58 장을 다 그려 본 결과와 코드 개선 (사용자 지시, 09-15 04:1x ~ 05:xx)

사용자 : "문턱을 낮춘 데이터로 그림들을 한 번씩 다 그려 보고 코드 개선안을 찾자." run 4347 은 수집 중(12 h, PRD 733 개)이라 운영 표를 안 건드리고
`/scratch/RunSummary/thr80/` (dst·cache·psd 는 심볼릭 링크, 표는 복사) 에서 전 단계를 돌렸다 (`/Data_ssd/LOG/thr80-chain.sh`, 58 장, zip 을 사용자에게 보냄).
run-summary 는 `RUNSUM_PRD_QUIET=0 --allow-acquiring --force` 로 부분 런을 넣었다.

**80 % 문턱이 데이터에 한 일 (run 4347 앞 12 h 대 4346)**
```
DAQ 총 계수율 1052 → 306 Hz · veto-only 868 → 121 Hz · ★ VETO+Target 동시 6.3 → 4.1 Hz (그림 17)
★ veto 태깅 효율 (타겟 관통 뮤온 = T_Muons 대 T_Sat, > 20000 NPE) : 패널 AND 86.8 % → 48.6 %   /  오프라인 S_ADC>50 (dst_m2) : 93.4 % → 92.7 %
fast-n 사이드밴드 87 → 300 /day (그림 20) · n-Gd on-window 쌍(dst) 91 → 120 /day · n-H 후보 3,707 → 6,460 /day · 우발 25 → 13 /day
```
즉 하드웨어 문턱을 올리면 패널 AND 태깅이 절반으로 떨어지지만, **S_ADC 는 사건마다 기록되므로 오프라인 veto(mode 2)는 문턱과 무관하게 93 % 를 유지한다** —
날짜 기준 단계(dst_m2)의 후보율은 거의 안 변한다 (그림 35). 런별 파이프라인(dst, 패널 AND)의 배경은 늘어난다.

**코드 개선 (commit 016fc73 · ed051f1)**
| | 무엇 | 왜 |
|---|---|---|
| rate-trend | pair_summary(legacy)에 없는 (run,tag) 를 metrics_summary(DST) 행으로 보탠다. `rate-trend.sh` 는 pair_summary 없이도 돈다 | legacy 페어링이 런당 1 h+ 라 매시 회차의 대부분을 먹는다. 이제 DST 만 있어도 그림 01~13 에 곧바로 실린다 |
| ReneTrendPlot | `TrendMarker` — `psd/thr_by_run.tsv` 에서 S_THR 이 바뀐 런에 세로 점선 `THR <런>` (rate · bg · veto 전부) | 문턱 변경이 추이의 꺾임과 같은 자리인지 한눈에 |
| metrics + bg-trend | 열 `n_tag_3k n_untag_3k n_untag_20k` (뒤에 붙임) + **그림 59 veto 태깅 효율** | 이 지표가 있었다면 09-09 의 오독도 09-14 의 80 % 문턱의 대가도 그 자리에서 보였다 |
| daily 57/58 | Δt **2-성분 적합** (34 µs 고정 + 긴 성분 + 평평 고정) → N(34 µs) 를 IBD 다운 몫으로 | §11.194 의 제안. 상수 `kDailyTauGdUs = 34` (AmBe 4221) |
| ibd-summary | 빈 목록 보충 경로에서 `--force` 를 끈다 | `--list 4347 --force` 가 수집 중 런을 걸러낸 뒤 표의 첫 런 4237(12,722 서브런)을 5 시간 재계산으로 보냈다 (오늘 겪음, 죽였다) |
| daily 53/54 | 포아송 외삽에서 N(1)·N(2) 가 양수가 아니면 n/a | n-H 는 우발이 커서 N(1) 이 음수로 나온다 |
**밟은 것** — `pgrep -f 'BuildPairSummary' | xargs kill` 이 제 셸을 죽였다 (§11.142 의 4 번, 여섯 번째). 그리고 ACLiC 는 include 한 헤더가 바뀌어도
`.so` 를 다시 만들지 않는다 — 헤더를 고치면 `.C` 를 touch 할 것. 시험 : typetrend · bgtrend 4 · veto 14 · bg 12 · metrics(4346) · daily 통과.
운영 metrics_summary 는 새 열을 채우려고 전 런 `--force` 재계산 (05:0x, websummary 잠금을 쥐고).

**아직 안 한 것 (제안)** — ① veto-summary 를 별도 OUT 에서 `--force --list` 로 돌리면 `veto/thr_history.tsv` 가 그 런만으로 새로 생겨 표가 1 행이 된다
(운영에서는 안 일어난다). ② 수집 중인 런의 미리보기(`live/`) 단계 — 오늘처럼 손으로 안 해도 되게. ③ 런별 파이프라인의 veto 정의를 mode 2 로 바꿀지는
사용자 결정("기존 방식은 그대로" 지시가 있었다).

#### 11.198 ★ 계수율 비정상 기준을 '30,000 Hz 이상' 으로 — 20,000 이상 경고, 30,000 이상 알람 + 책임자 메일. 감시 문구 한글화 (사용자 지시, 09-14 17:2x)

사용자 : "수집 이벤트 모니터링에서 경고성 메시지가 계속 뜬다. 메시지를 전부 한글로. 비정상 기준은 30 kHz 이상으로 바꿔 20,000 이상이면 경고,
30,000 이상이면 알람 실행 + 책임자 메일." — 계속 뜨던 것은 이 세션의 모니터가 영어로 내던 `LOW RATE` (기준 400/100 Hz, 문턱 조정 뒤 309 Hz 라 매분).

| 곳 | 무엇 |
|---|---|
| `scripts/chainwatch.sh` | `check_rate_high` : ADC 별 계수율 **최댓값** ≥ `chain_alarm_rate`(30,000) → 사건 `rate_high` **즉시**(연속 조건 1) · ≥ `chain_warn_rate`(20,000) → 경고 문구만 로그·`--status`. `--warn-rate/--alarm-rate`. rate_low(하한 100 Hz, 연속 2)는 HV 꺼짐 감지용으로 남긴다 |
| `scripts/daq-notify.sh` | 사건 `rate_high` = **알람 + 메일(책임자만)**, `on_rate_high` 키. 본문 '무엇을 하면 되나' : 전원 재투입 뒤 설정 소실(23,527 Hz) → NOTICE_CODE_RUN.sh, 문턱 대조, HV·잡음원 |
| `scripts/rcmon.sh` | 화면에 ADC 별 최댓값이 20,000 이상이면 `★ 경고`, 30,000 이상이면 `★★ 계수율 비정상` 한 줄 (RCMON_WARN_RATE/RCMON_ALARM_RATE) |
| `config/notify.params(.example)` | `on_rate_high = both` · `chain_warn_rate = 20000` · `chain_alarm_rate = 30000` (전문가 목록에는 넣지 않는다 — 책임자만). 백업 `.bak-20260914-ratehigh` |
| 세션 모니터 | 한글로 다시 띄움 : 런 교체 · 단계 · 계수율 20k 경고/30k 비정상(상태가 바뀔 때만 한 번) · USB/DRAM 오류 · 감시자 restart/FATAL |

시험 `tests/chainwatch-runchange.test.sh` 에 rate_high 4 건 (25,000 → 경고만 · 35,000 → 즉시 알림 · 300 → 없음 · daq-notify dry-run 이 알람+메일). 감시자(rcsupervisor)는 계수율 상한을 보지 않는다(stall 만) — 그대로.

#### 11.197 ★★ 문턱값을 '기준값의 80 %' 로 전면 수정 — 기준값 = run 4222 이전(4183~4221)의 원래 값 (사용자 지시, 09-14 11:5x) — run 4347 부터

사용자 : "run 4222 이전 설정이 비토 원래 문턱값이다. 확인·기록하고 PMT 별 기준값으로 잡아 그 80 % 로 전면 수정해 데이터를 받아라. 전에 기준값보다
조금 높였을 때 이벤트가 너무 적어 DAQ 장치들이 오류를 냈다 — 이번에도 나는지 염두에 두고 나면 정밀 조사할 수 있게 하라."
**§11.196 의 10:3x 줄(550 500 …)은 적용되기 전에 대체됐다** — 어느 런에도 기록되지 않는다 (설정 파일에 '적용 안 됨' 으로 남김).

**확인 (PRD 의 S_THR · S_PmtID, `docs/THRESHOLD-HISTORY.md`)** — run 4222 직전 구간 **4183~4221 (2026-05-28 ~ 06-10)** 의 값이
`356 164 182 293 245 335 257 443 200 1992 1032 877 125 1762 1963 251 384 187 454 200 505 205 224 215 1192 1237 857 295 597 1228` 이고, 이것을 **기준값(REF)** 으로
잡았다. 채널→PMT ID 는 2025-10 (run 2461) 부터 지금까지 같다 (`38 27 9 24 15 30 4 5 2 18 1 3 12 33 7 10 19 8 29 28 11 26 23 25 13 21 17 16 6 20`). 2025-10 ~ 2026-05 에는
같은 값들이 다른 채널 순서로 있었다 (2026-04-14 · 05-28 에 재배치). 표는 **`docs/VETO-THRESHOLD-REFERENCE.md`** (ch · PMT ID · REF · 옛 순서 · 50 % · MIP/2 · 80 %).

**설정** — `DataTaking_IBD_sykim_2026.config` SADCT THR = REF × 0.8 (반올림) :
```
285 131 146 234 196 268 206 354 160 1594 826 702 100 1410 1570 201 307 150 363 160 404 164 179 172 954 990 686 236 478 982
```
적용 run 4347 (15:56). `veto-check-4347.sh` 가 패널 반응을 남기고, 시트 Description 은 `비토 문턱값 변경(증가)` 가 붙는다 (직전 4346 대비 오른 채널 24 · 내린 6).

**★ 물리적 결과를 미리 적어 둔다 (§11.195 실측 근거).** REF 가 1000 을 넘는 채널(ch9·10·13·14·24·25·29)은 80 % 에서도 MIP(S_ADC 300~800)보다 높아
그 패널(4·5·6·7·12·14)은 뮤온도 거의 못 세고, REF 가 200 안팎인 채널은 MIP/2 아래라 γ·잡음을 채널당 100 Hz 넘게 센다 — 즉 4183~4221 시절의 모습으로
돌아간다. 사용자가 DAQ 안정성(이벤트가 적으면 오류)을 우선해 고른 값이므로 그대로 적용한다.

**DAQ 오류 감시** — `/Data_ssd/LOG/daqerr-watch.sh` (setsid, 48 h). 60 s 마다 heartbeat 와 그 런의 TCB/FADCDAQ/SADCDAQ 로그에서 `LIBUSB_ERROR ·
TIMEOUT · OVERFLOW · open falied · Fail to align · read/write error` 를 세고, 늘면 그 순간의 증거(세 로그 · heartbeat · rcsupervisor 끝 · dmesg · lsusb · 포트 ·
설정 파일)를 `/Data_ssd/LOG/daqerr-<run>-<시각>/` 에 복사하고 책임자에게 런당 한 번 메일. 로그 `daqerr-watch.log`. 감시자·chainwatch 는 그대로 돈다.
`chain_min_rate`·`recover_min_rate` 100 Hz 는 그대로 둔다 (계수율이 다시 1 kHz 대가 되면 더 안전한 쪽).

#### 11.196 ★★ '산' 패널 16 채널의 SADC 문턱을 뮤온율로 올렸다 (사용자 지시, 09-14 10:3x) — run 4347 부터

`/home/frontend/ConfigFiles/DataTaking_IBD_sykim_2026.config` SADCT THR (백업 `.bak-20260914`, 옛 줄은 주석으로). 적용은 다음 로테이션 **run 4347 (09-14 15:56)**.
```
새  550 500 550 550 500 550 500 500 230 300 500 400 250 280 280 300 600 450 200 200 300 300 500 450 700 900 280 280 200 180
옛  180 100 100 150 150 150 200 200 230 300 220 180 250 280 280 300 220 100 200 200 300 300 100 100 150 150 280 280 200 180
```
**값을 정한 법 (run 4345 sub 100~104, 300 s, `scratchpad/VetoThr.C`)** — THR 은 S_ADC 단위다(트리거된 사건의 S_ADC 1 % 분위수 = THR, `VetoThrUnit.C`).
채널마다 '트리거된 사건의 S_ADC 가 T 를 넘는 수' 를 300 s 로 나눠 **1~2 Hz 가 되는 T** 를 고르되, 타겟 관통 뮤온(>3000 NPE) 동시 사건의
S_ADC 25 % 분위수(MIP 분포의 아래쪽)를 넘지 않게 했다 — 뮤온의 75 % 이상은 남긴다. 예 : ch0 >500 630 (2.1 Hz) · >600 227 (0.8 Hz), MIP p25 638 → 550.
ch24·25 는 이득이 높아(MIP p50 1400 · 1156) 700 · 900. **패널 4·6·7·9·10·13·14 의 14 채널은 그대로** — 이미 뮤온만 센다 (§11.195).
기대 : veto 패널 AND 율 채널당 1~2 Hz, veto 전체 ~10 Hz 안팎, **DAQ 총 계수율 1055 → ~200 Hz** (FADC 185 + 뮤온). 확인은 `/Data_ssd/LOG/veto-check-4347.sh`
가 PRD 12 개 뒤 `veto-check-4347.log` 에 남긴다. 판정 기준은 이제 '패널 % 가 얼마나 높은가' 가 아니라 **'Hz 가 뮤온율에 가까운가'** 다.

**곁들여 고친 것 — 계수율 문턱.** 총 계수율이 400 Hz 아래로 내려가면 chainwatch 가 `rate_low` 를 전문가 목록에 보내고, usb-recover 의 확인 런이 500 Hz
미만이라 실패로 판정한다. `config/notify.params` 에 `chain_min_rate = 100` 을 넣고 `recover_min_rate` 를 500 → 100 으로 (백업 `.bak-20260914-thr`).
**★ 앞으로 '정상 계수율 ~1000 Hz' 라고 적힌 곳(§10 · usb-recover 합격선 · 이 문서 여러 곳)은 ~200 Hz 로 읽을 것.**

**★ 구글 시트 런 로그의 Description 에도 (사용자 지시, 11:3x).** veto 문턱값이 직전 런과 다른 런은 서두에 `비토 문턱값 변경(증가|감소) ` — `tools/sheetlog/thr_prefix.py`
(PRD 의 S_THR 표로 판정, 표에 없는 런은 첫 PRD 를 그 자리에서 읽는다). `append_runs.py` 가 새 행에 자동으로 붙이고, 우리 행 4340(증가)·4341(감소)·4344(감소)는
`--update-desc 4340,4341,4344 --commit` 으로 고쳤다. 남의 행(≤4246)의 문턱 변경(4222~4237)은 규칙대로 손대지 않는다. 시험 `tests/thr-prefix.test.sh` 8.

**★ 문턱값 변경 이력 (사용자 지시, 10:4x) — 세 곳에 남긴다.** ① `docs/THRESHOLD-HISTORY.md` : `tools/psd/thr-history.sh` 가 PRD 가 있는 모든 런의 첫 PRD 에서
`S_THR`·`F_THR` 를 읽어 값이 바뀐 구간마다 한 행 — **데이터가 정본**. 원본 표 `/scratch/RunSummary/psd/thr_by_run.tsv`. ② `/Data_ssd/LOG/threshold-changes.log` :
날짜·누가·적용 런·왜·근거·백업 — append-only, 2026-04-17(run 3950) 부터 오늘까지 8 건. ③ 설정 파일의 SADCT THR 주석 줄(옛 줄을 지우지 않고 주석으로 남기며
적용 런 구간을 적는다). **문턱을 바꾸면 셋 다.** (§11.167 의 4,213 개 설정 파일 대조 표 `thr_history.tsv` 는 3950~3980 · 4200~4334 만 덮는 부분 표였다.)

#### 11.195 ★★★ "죽은 veto 패널 7 개" 는 틀렸다 — 그 일곱이 유일하게 뮤온을 세고 있다 (사용자 질문, 09-14 05:0x)

사용자 : "검출기가 동굴(RENO 원거리 터널, 450 m.w.e.) 안이라 우주선이 적을 수밖에 없다. RENO 논문의 뮤온율을 찾아 적용하거나 450 m 물 아래로
환산해 지금 트리거보다 높은지 계산하고, veto 가 죽은 게 맞는지 확신할 증거를 가져와라."

**문헌** — RENO ⁹Li/⁸He 논문 (PRD 106, 012005 (2022) · arXiv:2204.09215) : 뮤온율 **near 117.5 Hz (120 m.w.e.) · far 13.1 Hz (450 m.w.e.)**, 평균 에너지 33.1 / 73.6 GeV.
RENO 검출기 내부(buffer 5.4 m 지름 × 5.8 m) 단면 ≈ 25~30 m² 이므로 far 의 뮤온 플럭스 ≈ **0.4~0.5 /m²/s**. RENE veto 패널은 Type A 2.5 × 0.6 m (1.5 m²,
위·긴 옆면) · Type B 1.66 × 0.6 m (1.0 m², 앞·뒤) (RENE PTEP 2025, arXiv:2507.22376). **→ 패널 하나에 기대되는 뮤온율은 0.3~0.7 Hz, veto 전체 5~8 Hz, 타겟 몇 Hz.**

**실측 (run 4345 서브런 100~104, 300 s, 322,409 사건, 읽기 전용 `scratchpad/VetoAlive.C` · `VetoPanel.C`)**
```
타겟 > 3000 NPE (타겟 관통 뮤온) 951 = 3.2 Hz · > 20000 NPE (샤워) 331 = 1.1 Hz          ← 450 m.w.e. 기대와 같은 크기

패널(채널 짝 AND)      AND 수 / 300 s    Hz     그중 타겟 > 3000 NPE 동시   트리거 때 S_ADC 중앙값
 '살아 있다' 던 8 개    5,371 ~ 81,970   18~273     0.1 ~ 0.8 %              130 ~ 280  (문턱 바로 위)
 '죽었다' 던 7 개
   4 (ch8,9 · PMT 2,18)       294        0.98      30 %                      389 / 446
   6 (ch12,13 · 12,33)        444        1.48      21 %                      339 / 372
   7 (ch14,15 · 7,10)         280        0.93      31 %                      526 / 593
   9 (ch18,19 · 29,28)        127        0.42       7 %                      482 / 373
  10 (ch20,21 · 11,26)         82        0.27       7 %                      674 / 814
  13 (ch26,27 · 17,16)        132        0.44      13 %                      636 / 518
  14 (ch28,29 · 6,20)          88        0.29      16 %                      474 / 321
타겟 샤워(>20000 NPE) 331 건에서 켜진 비율 : 패널 4 · 6 · 7 의 채널 11~18 %  =  '살아 있다' 던 패널 0 · 1 · 5 (10~18 %) 와 같다.  9·10·13·14 는 0.3~4 %
'죽은' 패널만 켜진 사건 977 (3.3 Hz) 중 타겟 뮤온 동시 164 (17 %)  ↔  '산' 패널만 켜진 사건 260,573 (869 Hz) 중 269 (0.1 %)
```
**결론.** ① 일곱 패널은 죽지 않았다. 450 m.w.e. 에서 기대되는 그 값(0.3~1.5 Hz)으로 트리거되고, 신호가 MIP 크기(ADC 300~800)이며,
트리거의 7~31 % 가 타겟 관통 뮤온과 동시다. 타겟 샤워에 대한 반응도 다른 패널과 같다. **이것이 제대로 된 뮤온 카운터의 모습이다.**
② 반대로 '살아 있다' 던 여덟 패널은 뮤온율의 **100 배**(18~273 Hz)로 트리거되고 그 99.9 % 가 타겟 뮤온과 무관하며 ADC 가 문턱 바로 위다 —
γ 배경·잡음·빛샘 같은 **뮤온이 아닌 것**이다. 864 Hz 의 'veto 뮤온율' 은 99 % 가 이것이고, 150 µs after-muon 컷은 그 위에 12 % 라이브타임을
버리고 있었다. ③ §11.166~11.178 의 "패널 7 개가 죽었다 · MIP/2 문턱이 패널을 죽였다 · 문턱을 100 으로 되돌려라" 는 전부 이 오독에서 나왔다.
MIP/2 로 올렸을 때 패널 11 이 0.7 Hz 가 된 것은 죽은 것이 아니라 **비로소 뮤온만 세기 시작한 것**이었다. **되돌린 다섯 채널(1·2·17·22·23)의 문턱은
다시 올려야 한다** — 기준은 '패널 AND 율이 0.3~1.5 Hz 로 내려오는 값'. ④ 강한 veto 배치(mode 2, §11.194)는 그 잡음까지 더 잡는 쪽이라 라이브타임만
더 잃는다(사용자가 감수한다고 했으므로 그대로 두되, 결과 해석에 이 사실을 넣을 것). 물리적으로 맞는 오프라인 veto 는 **채널마다 MIP/2 이상의 S_ADC**
(mode 3 후보)다. ⑤ 사용자 질문 그대로 답하면 : RENO far 13.1 Hz 를 RENE 로 환산한 기대 트리거는 패널당 1 Hz 안팎이고, 지금 '살아 있다' 는
패널의 트리거는 그보다 100 배 높다 — 즉 우주선이 아니다.

#### 11.194 ★★ 강한 뮤온 veto 로 다시 — "라이브타임을 잃어도 좋다. PMT 하나라도 신호가 있으면 150 µs 데드" (사용자 지시, 09-14 03:4x ~)

사용자 : "뮤온 검출기 PMT 1 개의 신호라도 검출된 순간 veto — 150 µs 데드를 주고 다 버리고, 타겟 신호로만 살아남은 것에서 페어링(multiplicity 포함)을
다시 수행해 그림을 업데이트하라. 그리고 효과적인 컷을 고민해 의견을 내라."

**먼저 잰 것 (run 4345 sub 100, 60 s, 읽기 전용)** — 이 검출기의 SADC 트리거가 이미 패널 AND 라서 '비트 하나라도' 는 거의 같다.
```
사건 63,997   패널 AND(분석 코드) 51,869 = 864 Hz   비트 하나라도 53,086 = 885 Hz (+2.3 %)   비트 하나만 120   비트 3 개 이상 676
타겟만 남는 10,911 (182 Hz) 중 어느 veto 채널의 S_ADC 가 > 50 인 것 617 (5.7 %) · > 100 160 · > 200 19    (S_ADC 는 ped 뺀 값, 잡음 바닥 ~30)
```
그래서 **muon-mode 2 = 비트 하나라도 OR 어느 채널 S_ADC > 50** 을 '강한 veto' 로 정했다 (사용자 문구의 가장 센 해석). 5 서브런 시험 :
single 26,178 → 24,312 (−7.1 %), 뮤온 254,671 → 263,817 (+3.6 %).

**코드 (commit e5f42f9 + 후속)** — 런별 파이프라인은 그대로다 (mode 0 은 바이트 단위로 같다. monitor-dst 8/8).
```
RenePrdSingles.h   gReneMuonMode 0/1/2 · ReneIsMuonVetoMode(Sbit, Sadc)   (mode 2 는 S_ADC 브랜치를 켠다)
BuildMonitorDst.C  muonMode·adcCut 인자 → dst_m<N>/ · cache_m<N>/ 따로.  T_Info 에 muon_mode · muon_adc_cut
dst-build.sh       --muon-mode N [--adc-cut 50]
BuildDaily.C       dstSub 인자 (daily.sh 키 dst_subdir) · ★ 라이브타임에 exp(−R_μ·veto_us) 를 곱한다 — DST 의 live_s 는 벽시계 합이라
                   after-muon 데드타임이 안 빠져 있었다 (패널 AND 864 Hz × 150 µs = −12 %). 4d 만. 런별 표는 그대로
websummary.sh      monitorcuts 의 dst_subdir 가 dst_m<N> 이면 새 런마다 그 판도 만든다 (실패해도 발행은 막지 않음)
그림 53/54         다중도 분포(창 안 다른 single 수 n_extra, on·off·초과분) + 포아송 외삽 N(1)²/(2N(2)) 대 남는 '신호'
그림 55/56         남는 '신호' 의 prompt 모양 대 n_extra=1 · ≥2 가족의 모양 (같은 면적으로)
```
**배치** `/Data_ssd/LOG/dstbuild-m2.sh` (03:54 시작, 4237 먼저 + 3 병렬, nice 15, 로그 `dstbuild-m2-<run>.log`, 진행은 `cache_m2/` 파일 수) —
daily 가 쓰는 43 런 52,767 서브런. **실측 속도 4~5 s/서브런/워커 → 13~18 시간** (아래 CPU 점유 탓). 끝나면 `/Data_ssd/LOG/after-dstm2.sh` 가
`config/monitorcuts.params` 에 `dst_subdir = dst_m2` 를 넣고 daily.sh 를 한 번 돌려 웹 폴더에 32~56 을 넣는다 (`after-dstm2.log`).

**배치를 기다리는 동안 현재(패널 AND) DST 로 잰 진단 셋 (04:0x ~ 04:3x, 그림 53~58)**
```
다중도  창 안 다른 single 수 n 의 on−acc 초과분 (n-Gd) : N(0)=2,250 · N(1)=1,769 · N(2)=3,543 · N(3~4)≈3,300~3,700 → 뮤온 파쇄 다발이 평균 4 개쯤(포아송 μ≈4).
        외삽 N(0) 의 다중중성자 몫 = N(1)²/(2N(2)) = 441 ± 27  ↔ 남는 '신호' 1,572.  즉 다중중성자 가족은 남는 것의 1/4~1/3 이다
모양    n_extra=1 · ≥2 가족의 prompt 는 2.2 MeV(n-H 포획) + 8.5 MeV(n-Gd 포획) 봉우리.  남는 '신호' 는 2.2 봉우리를 갖되 1.2~2 MeV 가 더 크다(문턱 쪽으로 오른다)
창 확대 multiplicity 창 200/400 → 1000/1000 µs : on 3,182 → 2,708 (−15 %), 남는 것 1,572 → 1,350 (−14 %), 외삽 441 → 460.  = 무작위 손실만큼만 줄고 배경은 그대로 → 효과 없음
Δt      ★ 결정적.  AmBe run 4221 (41 서브런) 의 n-Gd 창 쌍 Δt 는 τ = 34 µs.  물리 런의 on-window 쌍은 우발 바닥(off-window)을 고정하고 적합하면
        τ = 56 µs (전체) · 70 µs (prompt < 3 MeV) 인 단일 성분이고, 34 µs 성분은 0 ± 1,575 (축퇴). 즉 후보의 Δt 모양이 Gd 포획이 아니다 —
        IBD 라면 34 µs 여야 한다. 6~10 MeV 'delayed' 가 100 µs 넘게 이어지는 것은 검출기 밖(구조물·완충재)에서 열화돼 되돌아오는 중성자나
        철 포획(7.6 MeV γ) 같은 것을 의심하게 한다. 가설이다 — 위치·PSD 정보가 없어 여기서는 못 가른다
```
**컷에 대한 의견 (사용자 질문)** — ① 강한 veto 는 태그된 뮤온에만 듣는다. 실측으로 +2~6 % 뿐이라 큰 개선을 기대하기 어렵다. 배경의 뿌리는
**veto 패널 15 개 중 7 개(4·6·7·9·10·13·14)가 죽어 있는 것**(§11.178)이므로 가장 효과적인 '컷' 은 패널 수리다. ② multiplicity 창 확대는 무효(위).
③ PSD 무효(§11.193). ④ **Δt 가 유일하게 IBD 를 가르는 축** — 34 µs 성분과 ~60 µs 성분의 2-성분 적합으로 IBD 몫을 뽑거나, Δt < 40 µs 로
자르면 IBD 69 % 를 남기고 긴 성분을 절반 넘게 뺀다. 이것을 4d 에 '2-성분 Δt 적합' 지표로 넣는 것을 제안한다 (분석팀 판단).
⑤ 다중중성자 가족의 n_extra=0 몫(441)은 표에 실어 빼는 항목으로 둘 수 있다 [prelim].

**✅ 배치 결과 (15:20 끝, 43 런 · 11 h 26 m. 15:34 daily 가 dst_m2 로 돌아 그림 32~58 을 웹에 넣었다, `daily-m2-first.log`)** — 지금부터 4d 는 dst_m2 를 읽는다.
```
                  패널 AND (dst)      강한 veto mode 2 (dst_m2)
뮤온 (run 4345)   853 Hz              884 Hz (+3.6 %)          live 계수 ×0.880 → ×0.876
on-window 쌍      3,182               1,929  (−39 %)
우발 / fast-n / Li/He   932 / 618 / 119     442 / 642 / 26
남는 것           1,572               819
우발 뺀 후보 rate  61 /day             46 /day   (live 36.6 d → 32.1 d)
Δt 적합 τ (우발 바닥 고정)  56 µs (E<3 : 70)   47 µs (E<3 : 49)   — AmBe 의 34 µs 쪽으로 다가갔으나 아직 위
다중도 외삽 N0    441                 350
```
남는 819 의 prompt 는 여전히 1.2~3 MeV 에 몰리고 8 MeV 봉우리도 작게 남는다. n-H 의 다중도 표는 off-window 규격화가 커서 N(1) 이 음수로 나온다(진단용, 무시).

**★★ 곁들여 본 것 — 이 PC 의 CPU 를 다른 계정의 프로세스 둘이 11 코어 가까이 쓰고 있다 (09-10 20:15 부터).**
```
pid 227242  sklee  ./sshd        537 % CPU  3 일 7 시간   ppid 1   RSS 2.4 GB   스레드 18
pid 227835  sklee  ./rcu-sched   537 % CPU  3 일 7 시간   ppid 1   RSS 2.4 GB   스레드 18
로그인 : sklee pts/12 151.241.154.243  09-10 20:12 ~ 20:15 (3 분) 뒤 두 프로세스가 떴다.  load average 26 (12 코어)
```
진짜 sshd 는 `/usr/sbin/sshd` 이고 `rcu_sched` 는 커널 스레드(`[rcu_sched]`)다 — 상대 경로 `./` 로 뜬 같은 이름의 사용자 프로세스는 위장이다.
exe·cwd 는 권한이 없어 못 읽었고 더 파지 않았다 (남의 계정). **수집·후처리는 돌고 있으나 배치가 두 배 느리고, 보안 문제일 수 있으므로 책임자가 판단할 것.**

#### 11.193 ★★ 배경 성분별 스펙트럼 · 컷 조건 · 추가 컷 시험 — "신호 스펙트럼이 이상하다" 의 원인 (사용자 지시, 09-14 03:0x ~ 04:4x)

사용자 : "근본이 되는 그림이 다 빠졌다. 배경마다 전체 양의 에너지 스펙트럼이 있어야 한다. 배경 조건을 알려 달라. 컷이 더 많아야 할 것 같다 —
중성미자 신호 스펙트럼이 너무 이상하다." **런별 파이프라인은 그대로 두고 4d(BuildDaily) 에만 더했다.**

**그림 12 장 추가 (41~52, `tools/monitor/README.md` 표)** — 41/43 prompt · 42/44 delayed 의 **배경 성분별 스펙트럼** (우발 · fast-n · Li/He 템플릿 ·
multiplicity 기각 초과분 · (켜면) PSD/뮤온 veto 로 버린 것 · 사이드밴드 원 prompt 0~50 MeV), 45~48 **신호창 분해** (전체 = 신호 + 배경 쌓기),
49/50 prompt **p_psd** on 대 off, 51/52 **샤워링 뮤온 뒤 Δt** (직전 · 직후 대조 · 합의 Eq.2 적합). 히스토그램은 전부 `daily_spectra.root` 에.

**배경 조건 (정본 `/home/ojk/analysis3/essential/AnalysisCondition.h`, DST 단계는 `dst-build.sh`)** — README 4d 절에 표로 적었다.
```
DST 단계   muon veto = SADC 패널 위/아래 동시 · after-muon 150 µs · 포화 제거(T_Sat 에 따로 보관) · single = q0+q1 > 1.2 MeV
쌍         prompt 1.2–12 MeV · delayed n-Gd 6–10 / n-H 1.87–2.59 MeV · Δt n-Gd [1,100] / n-H [2,400] µs
multiplicity  prompt 앞 200(600) µs · delayed 뒤 400(1000) µs 에 1.2 MeV 넘는 single 없음 + 창 안에 다른 single 없음   (괄호 = n-H)
우발       off-window [1000, 1000+Δt_max] µs 쌍 × (Δt_max−Δt_min)/Δt_max
fast-n     사이드밴드 prompt 12–50 MeV (single ∪ 포화) 쌍 × 신호창 폭/사이드밴드 폭, 평평
Li/He      직전 샤워링 뮤온(> 20000 NPE)까지 Δt 를 Daya Bay Eq.2 로 날짜별 적합 (R_μ 고정, Li 분율 1)
```

**★ 실측이 가른 것 (43 런 · 41 일, n-Gd)**

| | 사이드밴드 평평(기존) | + 꼬리 규격화 + PSD 3σ | + 300 µs 뮤온 veto |
|---|---|---|---|
| on-window 쌍 | 3,182 | 3,175 | 2,744 (live −11 %) |
| 우발 | 931.6 | 931.6 | 819.7 |
| fast-n | **921.4** | **618.0** | 519.0 |
| Li/He (날짜별 합) | 119.0 | 118.0 | 43.4 |
| 남는 것 | 1,210 | 1,507 | 1,362 |
| 우발 뺀 후보 rate | 61.4 /day | 61.2 /day | 59.0 /day |

```
① fast-n 사이드밴드는 못 쓴다.  사이드밴드 쌍 3,242 개의 prompt 가 전부 30 MeV 한 빈 = 포화 사건(NpeToMeV 상한) 이다. 새는 뮤온·샤워라
   신호창으로 평평하게 외삽하면 4 MeV 위 꼬리(빈당 ~8) 보다 큰 값(빈당 ~17)을 빼 스펙트럼이 4 MeV 위에서 사라졌다 — 그것이 '이상한' 모양의 첫째 원인.
   → fn_norm_mode 1 : 신호창 안 8.5–12 MeV 꼬리(우발 뺀 on 쌍)로 평평한 높이를 정한다. 921 → 618. 사이드밴드는 그림 41/43 에 대조용으로만
② PSD 컷은 이 분리력(FoM 0.5)으로는 효과가 없다. 3σ 에서 3,175 중 7 쌍 (n-H 110/2.4 M). 그림 49/50 의 on/off 분포가 겹친다
③ 뮤온 veto 를 150 → 300 µs 로 늘려도 후보 rate 는 61.2 → 59.0 /day 로 거의 그대로(줄어든 것은 Li/He 몫)이고 라이브타임 11 % 를 잃는다. 안 켠다
④ ★ 남는 스펙트럼의 모양 자체가 문제다.  우발·fast-n·Li/He 를 빼고 남는 1,507 쌍의 prompt 는 1.2–3 MeV 에 몰려 있고(1,100), 7.5–9.5 MeV 에
   **n-Gd 포획 γ 봉우리(~100)** 가 있다. IBD prompt 는 3–4 MeV 에서 봉우리를 이루고 8 MeV 위는 거의 없어야 한다. 그리고 multiplicity 가 걸러낸
   초과분 19,708 쌍(그림 41 주황)이 **정확히 같은 두 봉우리(2.2 MeV n-H 포획 · 8.5 MeV n-Gd 포획)** 를 보인다 — 뮤온 파쇄 중성자 여럿이 잇달아
   포획되는 사건(첫 포획이 prompt, 다음 포획이 delayed). 중성자 셋 이상이면 multiplicity 가 잡지만 **둘이면 그대로 통과**해 남는 스펙트럼을 채운다.
   즉 지금 '신호' 의 대부분은 2-중성자 상관 배경이다. 이것은 컷으로 못 빼고(IBD 와 구별 불가) **multiplicity 기각 표본(3-중성자 이상)에서
   포아송 다중도로 2-중성자 몫을 외삽해 빼야 한다** — 분석팀 몫으로 넘긴다. 반대로 n-H 는 우발이 92 % 라 남는 195 k 도 우발 통계 오차 안이다
```

**손잡이 (monitorcuts.params, 4d 만 읽는다)** — `daily_psd_nsig`(−1 끔) · `fn_norm_mode`(0/1) · `fn_norm_lo_mev`(8.5) · `mu_veto_us`(0) · `shower_veto_ms`(0).
운영 디렉터리에 `config/monitorcuts.params` 를 처음 만들어 **`fn_norm_mode = 1` 만 켰다** (나머지는 기본값 = metrics 와 같다). 표에 `n_psd_rej` · `fn_mode` · `n_mu_rej` 열.
시험 `tests/monitor-daily.test.sh` 10 → **20** (그림 21 장 · 열 · 컷 회계 on = 남은 것 + 버린 것 · 라이브타임 보정). 실자료 세 벌은 scratchpad 의 plot-try{,2,3}.

#### 11.192 ★★ 날짜 기준 신호 계산 + 전체 사건 스펙트럼 — 새 단계 4d `daily.sh` (사용자 지시, 09-14 01:3x ~ 02:4x)

사용자 : "신호 분석 코드를 전면 개선. IBD 후보는 런별이 아니라 날짜별로. 기존 방식은 그대로 두고 측정 기준을 날짜로 — 라이브타임을 먼저
구하고 모든 런 자료를 시간에 대한 사건 수로 다시 계산. 최종 확인 그림은 누적 개수가 아니라 전체 사건 에너지 스펙트럼 : prompt · delayed
두 캔버스, 각각 배경 빼기 전과 모든 배경을 뺀 뒤를 함께."

**런별 파이프라인(BuildMetrics · RenePairing)은 한 줄도 안 건드렸다.** 별도 단계를 붙였다 (commit 아래).

| 파일 | 하는 일 |
|---|---|
| `tools/monitor/ReneDailyCore.h` | `PairListW` — RenePairing.h 의 PairAndCountW 와 **같은 루프**로 쌍을 세는 대신 모은다(prompt 시각·NPE, delayed NPE, on/off, multiplicity). LoadDst·ShowerTimes·FitLiHe 사본 |
| `tools/monitor/BuildDaily.C` | 런마다 DST 를 읽어 ① 라이브타임을 서브런 등분으로 날짜에 붙이고(서브런 중간 시각 기준, 지역시 자정) ② 쌍을 prompt 시각의 날짜로 센다 ③ 날짜마다 우발(off-window × 창 비율) · fast-n(사이드밴드 0차) · Li/He(직전 샤워링 뮤온 dt 를 Daya Bay Eq.2 로 날짜별 적합, 표본 50 미만 lowstat) ④ 전 기간 prompt/delayed 스펙트럼 : on − 우발(off 모양) − fast-n(prompt 는 신호창 안 평평, delayed 는 사이드밴드 쌍의 delayed 모양) − Li/He(직전 3τ 안 쌍 − 직후 3τ 안 쌍의 초과분 템플릿을 적합값으로 규격화) |
| `tools/monitor/daily.sh` | 래퍼. monitorcuts.params 의 같은 키. 매번 전 런 (실측 43 런 12 분) |
| `websummary.sh` | rate-trend 뒤 `daily` 단계. **발행을 막지 않는다** (WARN 만) |
| `tests/monitor-daily.test.sh` | 합성 DST 두 런(자정에 걸침) 10 건 : 라이브타임 분배 · **날짜별 IBD/우발 합 = PairAndCountW 값(쌍 단위 판본의 동치)** · 그림 9 장 · Li/He 적합 ≈ 심은 값 · 배경 뺀 적분 |

**산출물** `daily_summary.tsv`(날짜·채널 : live_s · n_run · n_ibd · n_ibd_acci · n_cand±err · rate[/day] · n_fn_side · fn_flat · n_shower · n_lihe±e · lihe_stat · runs) ·
`daily_spectra.root` · 그림 32 라이브타임/일 · 33/34 후보/일 · 35/36 rate · 37/38 prompt·delayed n-Gd · 39/40 n-H.

**실자료 (43 런, 41 일, 09-14 02:3x)** — n-Gd : 하루 라이브 86,380 s, 후보 45~70 /day (rate 그림 35). 스펙트럼 : on 3,182 쌍 − 우발 931.6 − fast-n 921.4 −
Li/He 119.0 → **1,210**. n-H : on 2,411,303 − 우발 2,210,455 − fast-n 16,859 − Li/He 3,464 → 180,524. **★예비** — fast-n 평평 외삽·Li/He 템플릿은 분석팀 검증 전.
delayed n-Gd 의 6.0~6.4 MeV 는 우발·fast-n 모양을 빼면 음수라 0 으로 보인다 — 빼는 모양이 거친 탓이며 실제 결손이 아니다.
**근사 둘** : 라이브타임을 서브런 등분으로 나눈다(하루 경계 오차 ≤ 1 분) · 사건 시각 = 런 시작 epoch + t_us.

#### 11.191 ★★ 추이 그림 전면 수정 — 채널별 쪽 · 선형축 + 로그 inset · 번호 붙은 파일 이름 (사용자 지시, 09-14 00:xx)

사용자 : "런 서머리 그림 코드를 전부 고쳐라. nGd·nH 를 같은 캔버스에 그리지 말고, 기본은 선형축이되 로그에서만 보이는 값은 선형 그림 안에
inset 으로 넣되 범례·히스토그램과 겹치지 않는 자리에. 웹에 순서대로 올릴 수 있게 파일 이름을 단순·순차적으로."

**한 곳에서 그린다 — `tools/monitor/ReneTrendPlot.h` (commit 749be7b).** `BuildRateTrend.C` · `BuildBgTrend.C` · `tools/psd/VetoHistoryPlot.C` 가 include.
```
DrawTrendPage(pdf, dir, "NN_이름", 제목, y축, 계열들, pdfMode, opt)
  · 채널마다 쪽 하나 (rate 7 종 → 13 장, bg 6 종 → 11 장, veto 3 장 = 31 장).  n-Gd 빨강 · n-H 파랑 으로 통일
  · y 축 선형, 값이 0 이상이면 0 부터 · 위 15 % 여유.  opt.logInset 이고 양수 값의 최대/최소 > 10 이면 로그축 inset
  · 자리 : 네 구석에 든 점 수를 '그려질 축 범위' 로 세어(자료 범위로 재면 효율 그림에서 범례가 선 위에 앉았다) 가장 빈 구석에 inset,
    다음 구석에 범례 (불투명 흰 바탕, 폭은 라벨 길이에 맞춰)
  · 파일 : 01~17 rate/evt (01·02 후보 nGd/nH … 11 rll … 14~17 evt) · 18~28 bg · 29~31 veto.  새 그림은 32 부터
```
websummary 는 `[0-9][0-9]_*.png` 만 웹에 싣는다. 옛 이름 그림은 `/scratch/RunSummary/old-png-20260914/` 로 치웠고 웹 폴더는 새 31 장으로 바꿨다.
시험 typetrend(픽스처는 nGd 만이라 nH 쪽이 안 나오는 것까지 확인) · bgtrend 10 · veto 14 · html 9 · publish 10 통과. 실자료 31 장을 눈으로 확인했다.
**★ 드라이브 그림은 아직 옛 20 장** — 서비스 계정은 파일을 못 만든다(§11.176). 새 31 장 zip 을 사용자에게 보냈고, 올리면 `publish_google.py --init`
→ `config/websummary.map` 갱신 → 사이트 퍼가기 블록 v4. 그 전까지 발행은 `[DRIVE] 0/31` 로 경고만 낸다(시트는 계속).
그림 보는 법 : `tools/monitor/{rate-trend,bg-trend,veto-summary}.sh` (표만 읽어 몇 초) → `/scratch/RunSummary/NN_*.png` + `rate_trend.pdf` · `bg_trend.pdf`.

**백업 매뉴얼 메일** — 사용자 승인 뒤 madjjang150@naver.com 을 전문가 목록에 더해 12 명에게 발송 (01:1x, rc=0). `notify.params` 백업 사본 있음.

#### 11.190 ★★ 런 서머리 자동화 재점검 — 이틀 동안 조용히 막혀 있었다 (사용자 지시, 09-13 23:2x)

사용자 : "백업은 원하는 대로 됐다. 이제 DAQ runsummary 자동화를 다시 점검하고 개선하자." 상태를 보니 **9-11 18:27 부터 매시 회차가
같은 자리에서 멈추고 있었다** — `last_run=4343`, 4344·4345 완결인데 표·시트·그림이 9-11 17:55 그대로.

```
websummary.log   2026-09-13 22:27:07 [FAIL] metrics --verify 불일치 -- metrics_source=dst 라 발행을 막는다
                 [DIFF] run 4341_nGd : metrics ibd=74 acci=26 / legacy ibd=77 acci=26        ← 옛 런 하나가 전체를 막았다
원인             4341 의 DST 가 런이 덜 끝났을 때(1,389/1,440 서브런, livetime 83,339 s 대 86,380 s) 만들어진 캐시였다.
                 legacy(pair_summary)는 완결 뒤 계산돼 둘이 다르다. --verify 가 표 전체의 공통 행을 보므로 옛 런의 불일치가
                 새 런의 발행을 영원히 막고, 실패 경로에 알림이 없어 **50 회차 동안 아무도 몰랐다.**
조치             dst-build --list 4341 --force (새 서브런 51 개, 142 s) → metrics --force → [VERIFY] 공통 80 행, 불일치 0
```

**고친 것 (commit 232419e, websummary 시험 12 → 16)**

| 무엇 | 어떻게 |
|---|---|
| 게이트 범위 | `metrics.sh --verify-runs <이번 런>` — **이번에 싣는 런만** 막는다. `ibd-summary` 뒤로 옮겨 legacy 행이 생긴 뒤 대조한다 (그 전엔 공통 행이 0 이라 뜻이 없었다). 공통 행이 없으면 '아직 대조 불가' = 통과 |
| 옛 런 불일치 | 전체 `--verify` 는 경고. DIFF 줄에 livetime 을 찍어 어느 쪽이 낡았는지 보이고, **DST 쪽이 짧으면 그 자리에서 `dst-build --force` + `metrics --force` 로 한 번 자가 치유**한 뒤 다시 대조. 그래도 남으면 WARN + 알림(한 번), 발행은 계속 |
| 알림 | 새 사건 `websummary` (daq-notify, 책임자). 단계 실패 · 게이트 불일치 · webroot · 복사 실패 전부. **같은 사유로는 한 번만** (`websummary.failstate`, DONE 에서 지움. 옛 런 경고는 `.warn` 에 따로, 전체 대조가 맞으면 지움) |
| awk 함정 | verify 의 한글 주석에 작은따옴표가 들어가 awk 가 죽었다 — §11.174 ⓐ 와 같은 것. **awk 프로그램 안 주석에 따옴표 금지** |

**결과** — 23:27 회차(옛 코드지만 4341 은 이미 고쳐진 뒤)가 4344·4345 의 ibd-summary 로 넘어가 **01:03 [DONE] last_run=4345**, 시트 2 행 추가 ·
드라이브 20/20 교체(옛 이름 그림). legacy 페어링 두 런에 1 시간 35 분 — 매시 회차의 시간 대부분이다 (제안 : legacy 는 하루 한 번 별도 cron 으로, 사용자 판단 대기).
**곁들여 : `metrics.sh --list` 가 표에 행이 있으면 건너뛰는 것이 낡은 행의 뿌리였다** → BuildMetrics 가 DST 의 `live_s` 와 행의 live 를 대조해 다르면
다시 계산한다 (commit 6cb8395, `tests/metrics-stale.test.sh` 4 — 실 DST 4305 로 재현). 마지막 두 항목이 §11.190 의 자가 치유와 짝이다.

#### 11.189 ★★ 새 하드 두 장으로 RAW/PRD 백업 시작 준비 — 메일에 '담긴 것' 요약, 시트 점검, 스킬화 (사용자 지시, 09-13 01:1x)

사용자 : "새 하드 두 장 ext4 로 포맷해 마운트했다. RAW/PRD 백업 시작. 시트 다시 점검. 메일에 시트 링크와 하드에 담긴 런 번호·RAW/PRD 요약을
꼭 넣어라. 이 경험을 스킬로 만들어 두어라 (RENE_daq_data_backup_management_skill)."

**새 하드 상태 (01:1x, 읽기 전용)** — `/backup_hdd` = Z4ZBXG5B (ext4, UUID 97b26e2e, 비어 있음) 이지만 **root 소유**, `/backup_hdd_2` 는
**마운트돼 있지 않았다** (df 가 루트 디스크 886 G 를 보여줌). 둘 다 root 가 필요해 사용자에게 `chown` · 마운트를 부탁했다 (§11.148 의 그 함정).

**메일 본문에 '담긴 것' 절 (한/영 같은 패치)** — `disk_contents()` 가 `parts_index` 에서 그 하드(UUID, 없으면 마운트지점)의 줄을 모아
런마다 `런  part/full  RAW/PRD/ALL  개수  GB  서브런 범위  (시각)` 한 줄씩(최근 40 건) + 기록 시트 링크. 모든 메일의 하드 블록 뒤에 붙는다.
시험 `storage-backup-only` 에 4 건 추가(요약 · 런 줄 · 서브런 · 링크). **★ 시험 도중에 스크립트를 고치면 안 된다** — 패리티가 한/영을 서로 다른
시점에 읽어 2 건이 어긋났다(가짜 실패). 최종은 아무것도 안 고치는 상태에서 여섯 벌을 순서대로 다시 돌린 값 : **only 58 · 패리티 27 · 시트링크 10 · 이탈 32 · KR 107 · EN 107 전부 통과** (01:49).
**배포 (01:49)** — code9 · code10 을 `.new` + `mv` 로 (md5 f3acb35d / 8bcdbbe6, inode 1610622041, 도는 세션 없음). 이전 판 `.bak-202609130149`.

**시트 점검 (01:22)** — 헤더 25 열 · 1,426 행 · No 1~1426 연속 · (런, 시각) 정렬 · 라벨/시리얼 빈 칸 0 · Type = log-only 617 · full 463 ·
full·RAW 323 · full·MERGED 3 · full·PRD 3 · part 17 · Notes 최대 456 자 · cron append dry-run 새 행 0.

**스킬** `.claude/skills/RENE_daq_data_backup_management_skill/SKILL.md` — 어디에 무엇이 있나 · 라벨 규칙 · 백업 돌리기(RAW/PRD 순서) ·
시트 · 하드 꽂고 빼기 · 배포 · 시험 · 밟았던 것 10 · 인수인계 순서. 백업/하드/시트/메일 일이면 자동으로 읽히고 `/RENE_daq_data_backup_management_skill` 로도 부른다.

**✅ 시작 (01:50)** — 사용자가 두 하드에 `RENE_data_backup` 을 frontend 소유로 만들어 두어(마운트 루트는 root 그대로) 기동 화면이 '쓰기 가능'.
`--dry-run` 둘 다 정상 : RAW 는 002458(FADC 854 서브런 609~1462 + SADC 1463)·002459·002460·002461… , PRD 는 002458·002459·002460·002461(부분).
`store:/home/frontend/backup_raw_then_prd.sh` (setsid nohup) 가 **RAW 세션(베이 1, pid 856095) → 끝나면 30 초 뒤 PRD 세션(베이 2)** 을 차례로 돈다.
로그 `~/sykim/backup_log/{code9.log, code9-prd.log, chain.log}`. 새 하드 : /backup_hdd = **Z4ZBXG5B** (UUID 97b26e2e) → RENE-RAW-003 예정,
/backup_hdd_2 = **Z4ZBZE6T** (UUID 7bb59870) → RENE-PRD-002 예정 (라벨은 시트 재작성 때 스캔이 종류를 가려 준다).
★ `ssh store '… setsid nohup … &'` 은 ssh 가 120 초 안에 안 돌아왔다(백그라운드가 세션을 붙든다). 다음부터는 `ssh -f` 나 `> /dev/null 2>&1 < /dev/null` 뒤 즉시 `exit`.
02:37 의 cron(backup-sheetlog) 이 '세션 시작 … build=NEW' 메일을 보내야 한다 — 확인할 것.

#### 11.188 ★★ 라벨을 RENE-<종류>-NNN 으로, 백업도 RAW 하드·PRD 하드로 나눠 담는다 (사용자 지시, 09-13 00:xx)

사용자 : "라벨을 더 체계적으로 — 예를 들어 RENE-PRD-00? · RENE-RAW-00? 로 백업을 수행하고 라벨도 그렇게." 그리고 옛 하드 두 장을 더 꽂았다.

**꽂힌 두 장 (스캔, 읽기 전용)** — 사용자가 2026-05 에 이미 손으로 RAW 와 PRD 를 나눠 담아 두었다.

```
/backup_hdd    ZK206JXR (ST2000DM008)  UUID 6667eb2b  포맷 05-08  폴더 001742_1 하나 : FADC·SADC 2,102 + PNG 1,612 = 5,816 파일 · 1.71 TB  → RAW 쪽
/backup_hdd_2  ZK206KFR (ST2000DM008)  UUID dabbd4ca  포맷 05-11  001742_2 (PRD 1,615 · 1.24 TB) + 001743~001764 의 18 런 (FADC·SADC 만) · 합 1.85 TB
★ run 001742 는 사용자가 _1(RAW+PNG) · _2(PRD) 로 갈라 두 하드에 담았다. 폴더 이름의 _1/_2 는 그대로 Run 열에 실린다 (001742 뒤에 정렬)
```

**라벨 규칙 (§11.187 의 날짜 규칙을 대체)** — `RENE-<종류>-NNN`. 종류는 그 하드가 담은 것 : **RAW** (최상위 FADC·SADC 만) ·
**PRD** (PRD 만) · **ALL** (둘 다 — 나누기 전의 옛 하드). PNG 는 어느 쪽에도 세지 않는다(05 월의 손 분할이 PNG 를 RAW 쪽에 뒀다).
번호는 종류별로 처음 담은 순서. 한 번 준 라벨은 `docs/backup-disks/disks.tsv` 에 남아 바뀌지 않는다. 지금 15 장 (`docs/BACKUP-DISKS.md`) :

```
RENE-ALL-001 Z4ZBZE87 (04-17)   RENE-ALL-002 Z4ZBXG6X (05-01)   RENE-RAW-001 ZK206JXR (05-11, 001742_1)   RENE-ALL-003 ZK206KFR (05-14)
RENE-ALL-004 ? (834a597b, 09-01)   RENE-ALL-005 ZK206K95 (C)   RENE-ALL-006 ZFL3GHHS (D)   RENE-ALL-007 ? (E)   RENE-ALL-008 ? (F)
RENE-ALL-009 ZK206APL (G)   RENE-ALL-010 ZK2060CP (H)   RENE-ALL-011 ? (d215edd1)   RENE-ALL-012 ? (73329c97)
RENE-ALL-013 ZK206014   RENE-ALL-014 Z4ZBXGAA          ← 앞으로 새로 채우는 하드는 RENE-RAW-002 · RENE-PRD-001 부터
```

시트의 Type 열도 `part·RAW` · `full·PRD` 처럼 종류가 붙는다 (전부 담은 것은 `part`/`full` 그대로).

**백업 스크립트 `--only raw|prd` (한/영 두 판 같은 패치)** — 담을 종류를 고른다.

```
--only raw   최상위 FADC·SADC 만 (PRD·PNG 는 SKIP_DIRS 에 얹어 남긴다 → PRD 하드가 따로 담는다). Merged 는 여전히 안 담는다
--only prd   PRD·PNG 폴더만 (RAW 는 남긴다)
(없음)       예전과 같다 = 전부 (Merged 제외).  색인 13 열 = all
★ 크기 판단은 폴더 전체(du 캐시)가 아니라 담을 부분의 합으로 한다 — 안 그러면 PRD 만 담는데 RAW 크기로 '안 들어간다' 고 쪼갠다
★ 한 종류만 담으면 런 폴더는 남는다 ('부분백업' 으로 기록). 다른 종류 하드가 마저 담아 폴더가 비면 그때 제거된다
색인 parts_index 13 열 · 매니페스트 머리 only= · 세션 시작 로그 줄 only= · 기동 화면 '담는 종류' 에 남는다
```

**운용 순서 (독은 2 베이)** — 베이 1 = RAW 하드, 베이 2 = PRD 하드.

```bash
ssh store
/home/frontend/data_backup_simple_code9.sh --disks /backup_hdd   --only raw --dry-run    # 계획 확인
/home/frontend/data_backup_simple_code9.sh --disks /backup_hdd   --only raw              # RAW 하드가 찰 때까지 (code=3 메일)
/home/frontend/data_backup_simple_code9.sh --disks /backup_hdd_2 --only prd              # 같은 런들의 PRD·PNG 를 PRD 하드에
#  ★ 두 세션을 동시에 띄울 수 없다 (잠금 + other_backup). 차례로. 한 장이 차면 그 베이만 갈아 끼우고 같은 명령
```

RAW 는 서브런당 87 MB, PRD 는 77 MB 라 RAW 하드가 약 1.1 배 빨리 찬다. 하드를 꽂을 때마다 `scripts/backup-sheet-rebuild.sh --scan --commit`
이 스캔 결과로 종류를 가려 RAW-/PRD- 라벨을 준다.

**결과** — 시트 818 행 · 하드 15 (되읽어 대조 통과, 백업 `sheet-before-rebuild-20260913000044.tsv`). 시험 : `tests/backup-rebuild.test.sh` 53 ·
`tests/storage-backup-only.test.sh` **50** · 기존 스위트 전부 통과(KR/EN 107 · 패리티 27 · 이탈 32 · 시리얼 10 · 시트링크 10 · sheetlog 45).
**배포 (00:20)** — code9(한) · code10(영) 을 `.new` + `mv` 로 (§8, 새 inode 1610622031, md5 edb5931e / 7ef5bc99, 도는 세션 없음 확인). 이전 판은 `.bak-202609130020`.

**이어서 꽂은 하드 (00:06 · 00:18 스캔)** — 시트 961 행 · 하드 19 :
```
RENE-ALL-015 ZK206K89 (포맷 05-15) 001742 의 PRD 1,613 개 (1.31 TB) + 001765~001864 RAW 17 런 · 로그만 75 폴더
RENE-ALL-016 ZK206KLK (05-20)      001865~001894 RAW 22 런 · 1.78 TB
RENE-ALL-017 ZK205Z8S (05-25)      001902~001920 18 런 · 1.77 TB      RENE-ALL-018 ZFL3GKA0 (05-28)  001921~001930 10 런 · 1.77 TB
★ 001742 의 PRD 는 두 벌이다 — ZK206KFR 의 001742_2 (1,615 개) 와 ZK206K89 의 001742 (1,613 개). 사용자 확인 (00:2x, 서브런 수로 안다).
  docs/backup-disks/run-notes.tsv 에 (런, uuid8) 손 메모로 적어 두면 재작성 때 Notes 열에 ★ 로 붙는다
RENE-ALL-019 ZFL3GKNN (06-06)      001931~002406 의 런 422 개 · 137,929 파일 · 1.78 TB (2026-06 한 달치. 서브런 0 이 아닌 곳에서 시작하는 런 다수)
RENE-PRD-001 ZK206L7N (08-26)      ★ 런 폴더 없이 RENE_data_backup 바로 밑에 PRD/ (002442 의 PRD 8,285 개 · 1.79 TB) 와 Merged/ (338 개, 0 바이트 25
                                   = §11.123 의 08-27 이탈 잔재). 스캐너가 이 '느슨한 배치' 를 파일 이름에서 런을 읽어 한 줄(layout=loose)로 낸다.
                                   PRD 만 담았으므로 첫 PRD 하드 라벨. 시리얼이 §11.124 의 ZK2060HX 와 다르다 — 그때 값은 lsblk 였을 수 있다
★ 밟은 것 : 첫 스캔이 Merged/PRD 를 런 이름으로 냈고, 그 잘못된 행이 다음 재작성에서 '옮긴 옛 행' 으로 살아남아 라벨을 ALL 로 만들었다.
  → 옛 스캔이 만든 행(Notes 'from disk scan')은 다시 못 만들면 옮기지 않는다 (시험 54). disks.tsv 의 그 줄을 지우고 다시 돌려 PRD-001 로
```
**시트 1,386 행 · 하드 21 장 (00:27).**

**00:31 두 장 더 — 둘 다 002442 (§11.123 의 그 하드들). 종류 MERGED 를 추가했다.**
```
RENE-MERGED-001 ZK205ZZF (UUID ad07fc77 = §11.123, 포맷 08-17)  002442 의 Merged 8,183 개 · 1.84 TB (08-17~26, --remove-source-files 로 옮긴 것). 캐시 (§11.149)
RENE-RAW-002    ZK2060HX (UUID 26f4448e = §11.124, 포맷 08-27)  002442 의 FADC 8,546 (서브런 3~8548) + SADC 537 개 = 1.87 TB.  ★ SADC 가 일부뿐 — RAW 전체(17,098)는 KHU 에
→ 002442 는 하드 세 장에 걸쳐 Merged(ZK205ZZF) · RAW(ZK2060HX, 불완전) · PRD(ZK206L7N 8,285 / KHU 8,548) 로 나뉘어 있다. run-notes.tsv 에 적었다.
   09-01 의 '002442 완료' 기록(UUID 834a597b) 하드는 아직 안 꽂혔다
```
**★★ 사고 — 시트가 통째로 비었다 (00:32).** 재작성이 `ws.clear()` 뒤 `ws.update()` 를 하는데, 1,388 행 쓰기가 API 오류로 실패해 빈 시트만 남았다
(다음 실행이 `[FATAL] 헤더가 기대와 다르다 : []`). 손 열(KHU · 메모)은 시트에만 있었으므로 **쓰기 직전에 남긴 백업 TSV** 가 유일한 원본이었다.
→ 도구를 **먼저 쓰고 남는 아랫줄만 지우는** 순서로 바꿨고(`batch_clear`), 시트가 비어 있으면 `--old-sheet-tsv <백업>` 에서 옛 행을 살린다.
`sheet-before-rebuild-20260913003108.tsv` 로 복구 → 1,388 행 · 하드 23 · 되읽어 대조 통과 · 손 열 확인. 시험 60. **백업 TSV 를 지우지 말 것.**
시리얼 `?` 는 여섯 장 그대로 (834a597b · E · F · d215edd1 · 73329c97 · 0b455e98…).

**00:41 두 장 더 — ★★ §11.170 의 A·B 가 실물로 있었다. '재포맷됐다' 는 시트 메모(09-05)가 틀렸다.**
```
RENE-ALL-020 ZK20691W  UUID e39bd49a (A)  포맷 09-03 00:18  002443 조각 1 : 8,696 개 (FADC 8,537 · PNG 156 · Merged 2 · 서브런 0~10536) · 1.87 TB  = parts_index 그대로
RENE-ALL-021 ZK206KGB  UUID 09387574 (B)  포맷 09-03 00:19  002443 조각 2 : 8,061 개 (FADC 2,106 · Merged 5,952 (§11.152 전이라 Merged 포함) · 서브런 8534~10642) · 1.87 TB = parts_index 그대로
→ C(ZK206K95) · D(ZFL3GHHS) 는 별개 하드다. 002443 은 A·B·C·D 네 장에 온전히 있고 KHU 로 되살릴 필요가 없다.
   aliases.tsv 의 두 줄을 지웠고(파일은 형식만 남김), run-notes.tsv 에 '메모가 틀렸다' 를 적어 시트 Notes 에 붙였다. §11.187 의 'A·B 는 재포맷' 문단은 이것으로 정정
```
**★★ 사고 둘째 — Notes 가 재작성마다 두 배로 자랐다.** 손 열 보존이 옛 Notes 전체를 `hand:` 로 다시 붙여, 여덟 번 재작성 뒤 한 칸이 50,000 자를 넘겨
`APIError 400` (쓰기 전에 거부돼 시트는 무사). → 옛 Notes 에서 **사람이 적은 조각만**(자동 문구 접두어 제외, `hand:` 겹침 벗김) 한 번 붙이고,
'옮긴 행' 표시도 한 번만. 시험 62 (세 번 재작성해도 바이트 동일). 시트 1,388 행 · 하드 25.

**00:43 두 장 더 (시트 1,425 행 · 하드 26)**
```
RENE-ALL-022 ZFL3GH36  UUID 71e20b6e  포맷 08-06  002407~002440 의 런 34 개 (RAW+PRD+Merged+PNG, 08-06~17 복사) + 느슨한 Merged/ 에 002444 의 Merged 1,850 개
RENE-ALL-004 ZK206L1T  UUID 834a597b  포맷 09-01  = 시트 1~29 행의 그 하드 (code7/8 시절). 002442 의 SADC 8,019 + PNG 8,547 + PRD 263 (09-01 'full')
                                                   + 09-02 의 작은 런 28 개 + ★ 002456 통째 7,646 개 (사용자의 09-02 code8 세션) + ★ 002443 FADC 126 개 (내 09-02 시험 세션, §11.141)
★ 002456 은 09-12 에 서버에서 다시 옮겨졌으므로(ZK206014 조각 + Z4ZBXGAA full) 두 벌이고, 002443 서브런 0~125 도 A 와 겹친다. run-notes.tsv 에 적었다
★ 밟은 것 : UUID 로만 알던 하드를 스캔해 시리얼을 알게 되면 물리키가 바뀌어 새 라벨(ALL-023)을 받았고 옛 ALL-004 는 정본에서 사라졌다.
  → 라벨 물려받기(UUID 키 → 시리얼 키) + 표에 없는 키의 라벨도 정본에 남긴다. ZK206L1T 는 ALL-004 로 되돌렸다. 시험 66
```
**00:48 두 장 더 — C·D (시리얼은 이미 알던 값). 기록과 실물이 맞는다 (시트 1,425 행 · 하드 26 그대로)**
```
RENE-ALL-005 ZK206K95 (C, 937a91bc, 포맷 09-04 00:12)  002443 : 18,817 개 · 1.87 TB (색인 4 조각 16,066 + rc=24 세션의 Merged 2,751, 시트 33 행 메모대로)
RENE-ALL-006 ZFL3GHHS (D, 27fe8b47, 포맷 09-04 00:13)  002443 : 15,700 개 · 1.32 TB (시트 34 행) + 002444 조각 2,929 개 · 542 GB (색인 그대로)
→ 002443 은 A·B·C·D + (ZK206L1T 의 앞 126 개) 에 있다. 이제 시리얼 모르는 하드는 E · F · d215edd1 · 73329c97 네 장
```
**00:54 두 장 더 — E·F. 색인과 일치, 라벨은 UUID 때 것을 물려받았다 (시트 1,426 행 · 하드 26)**
```
RENE-ALL-007 ZK2060L8 (E, 0b455e98, 포맷 09-06 16:20)  002444 조각 14,258 개 · 서브런 2381~5303 · 1.87 TB  = 색인 그대로
RENE-ALL-008 ZK2068YX (F, a7bb5f16, 포맷 09-06 16:21)  002444 마지막 조각(full) 4,026 개 (SADC 만, 79 GB) + 002447 조각 5,535 개 · 1.79 TB = §11.170 표 그대로
→ 시리얼 모르는 하드는 d215edd1 · 73329c97 두 장 (09-09~10 의 2회차 첫 세션)
```
**00:58 두 장 더 — G·H (시리얼은 알던 값). §11.170 표 그대로 (시트 1,426 행 · 하드 26)**
```
RENE-ALL-009 ZK206APL (G, 75a4957f, 포맷 09-08 14:50)  002447 마지막 조각(full) 3,830 개 · 970 GB + 002451 조각 3,086 개 · 896 GB
RENE-ALL-010 ZK2060CP (H, 5c136765, 포맷 09-08 14:50)  002451 마지막 조각(full) 2,683 개 · 771 GB + 002452 조각 4,066 개 · 1.10 TB
```
**01:02 마지막 두 장 — 2회차 첫 세션(09-09~10)의 하드. ★ 이로써 26 장 전부 시리얼 확인. 시트 1,426 행 · 하드 26**
```
RENE-ALL-011 ZK206ATM (d215edd1, 포맷 09-09 22:36)  002452 마지막 조각(full) 1,828 개 · 212 GB + 002453 full 5,777 개 · 1.44 TB + 002454 조각 1,868 개 · 215 GB
RENE-ALL-012 ZFL3GJKH (73329c97, 포맷 09-09 22:36)  002454 마지막 조각(full) 3,977 개 · 1.43 TB + 002455 조각 3,363 개 · 436 GB
```
**재정비 결과 (09-12 23:2x ~ 09-13 01:02, 하드 13 쌍)** — `docs/BACKUP-DISKS.md` 가 스티커용 표다. RAW 2 · PRD 1 · MERGED 1 · ALL 22.
두 벌 : 001742 PRD (KFR·K89) · 002456 (L1T 와 09-12 두 장) · 002443 앞 126 (L1T 와 A). 002442 는 다섯 장에 흩어져 있고(RAW 는 KHU 가 온전).
런 001742~002406 사이의 옛 런은 04~06 월 하드 8 장에, 002407 부터는 8~9 월 하드에. 서버 /data/RAW 에 남은 것은 002444 · 002458 이후.
**★ 01:03 라벨 번호를 날짜순으로 한 번 다시 매겼다** (스티커를 붙이기 전이라 가능했다. `disks-before-renumber-*.tsv` 에 옛 번호).
위 §11.188 본문의 ALL-0xx 번호는 그 전 것이다 — **정본은 언제나 `docs/BACKUP-DISKS.md`.** 지금부터는 번호가 바뀌지 않는다.
```
ALL-001 Z4ZBZE87 (04-17)  ALL-002 Z4ZBXG6X  RAW-001 ZK206JXR  ALL-003 ZK206KFR  ALL-004 ZK206K89  ALL-005 ZK206KLK  ALL-006 ZK205Z8S
ALL-007 ZFL3GKA0  ALL-008 ZFL3GKNN (06월 422런)  ALL-009 ZFL3GH36 (08-06)  MERGED-001 ZK205ZZF  PRD-001 ZK206L7N  RAW-002 ZK2060HX
ALL-010 ZK206L1T (09-01)  ALL-011 ZK20691W (A)  ALL-012 ZK206KGB (B)  ALL-013 ZK206K95 (C)  ALL-014 ZFL3GHHS (D)  ALL-015 ZK2060L8 (E)
ALL-016 ZK2068YX (F)  ALL-017 ZK206APL (G)  ALL-018 ZK2060CP (H)  ALL-019 ZK206ATM  ALL-020 ZFL3GJKH  ALL-021 ZK206014  ALL-022 Z4ZBXGAA
```
**01:09 마지막 쌍 (2회차의 두 장, ALL-021 · ALL-022) 도 스캔 — ★ 26 장 전부 실물 스캔 완료.** 색인과 일치 :
ZK206014 = 002455 마지막 조각(full) 5,947 + 002456 조각 3,196 · Z4ZBXGAA = 002456 마지막 조각 2,921 + 002457 full 5,825 + 002458 조각 1,171 (서브런 0~608).
시트 1,426 행. 이제 서버에 남은 백업 대상은 002458 의 나머지 4,682 개부터 런 1,681 개다 — 새 하드는 RAW/PRD 로 나눠 담는다 (§11.188 운용 순서).
**★ 밟은 것 (여섯 번째)** — 시험 파일을 heredoc 으로 쓰면서 같은 명령줄에서 바로 돌렸더니, 그 명령줄에 든 `storage-backup.sh` 글자를
스크립트의 `other_backup()` 이 '도는 백업' 으로 잡아 40 건이 깨졌다. **시험은 파일로 쓴 뒤 별도 명령으로, 그리고 스위트는 한 번에 하나만.**

#### 11.187 ★★ 백업 기록 시트 전면 재작성 — 하드를 꽂아 훑고, (런, 시각) 순으로, 라벨 부여 (사용자 지시, 09-12 밤)

사용자 : "새 하드를 꽂기 전에 기존 백업 하드를 차례로 끼워 로그 시트를 총체적으로 재정비하자. 런 번호·시간순 정렬, 하드마다 제조사
시리얼, 실물에 붙일 라벨 이름. 제일 앞의 두 장을 마운트했다." **꽂힌 두 장은 §11.170 의 A·B 가 아니라 2026-04 의 첫 백업이었다.**

```
/backup_hdd    sdb1  ST2000DM006-2DM164  SN Z4ZBZE87  UUID 590a79bc  포맷 04-15, 복사 04-17~04-20  런 폴더 753 (자료 있는 런 203 · 로그 파일만 539 · 빈 11)
                     16,424 파일 · 1.496 TB · run 000938~001740.  큰 런 : 001077(6,463 · 서브런 02169~05399) · 001092 · 001093 · 001326 · 001503
/backup_hdd_2  sdc1  ST2000DM006-2DM164  SN Z4ZBXG6X  UUID bf560411  포맷 04-28, 복사 04-28 22:25 ~ 05-01 10:26  run 001741 만 (3,548 파일 · 서브런 0~769 · 1.697 TB)
★ 이 런들은 서버 /data/RAW 에 하나도 없다 (최소 런 002444) — 이 두 장이 유일본.  로그가 없어 백업 시각은 파일 ctime 으로 되찾았다
  (rsync -a 는 mtime 만 보존하고 ctime 은 복사 시각이다).  '로그 파일만 있는 런' 539 개는 PRD/Run_DLY_THR.log 1 kB 하나뿐 = 자료가 이 하드에 없다
```

**도구 셋 (commit 아래)** — 하드를 꽂을 때마다 `scripts/backup-sheet-rebuild.sh --scan --commit` 한 줄이면 된다.

| 무엇 | 하는 일 |
|---|---|
| `tools/sheetlog/disk-inventory-remote.sh` | 저장소 서버에서 돈다. 꽂힌 하드의 시리얼·모델·WWN·용량·포맷 시각 + 런마다 개수·바이트·서브런 범위·복사 시각(ctime)·매니페스트·종류별 개수. 읽기 전용 |
| `scripts/backup-disk-inventory.sh` | 위를 ssh 로 돌려 `/Data_ssd/LOG/backup-inventory/<시리얼>_<UUID8>.tsv` 로 남긴다 (하드마다 한 파일, 재스캔이 이긴다). 사본은 `docs/backup-disks/` 에 커밋 — **하드가 유일본이라 목록도 저장소에 있어야 한다** |
| `tools/sheetlog/rebuild_backup_sheet.py` | 스캔 + 서버 기록(parts_index · backup_log, code7 시절 `탐색된 외장하드 UUID:` 줄도 하드 경계로) + 기존 시트의 손 열(KHU · 보관 위치 · 메모, 빈 개수/용량)을 합쳐 **(런, 시각) 정렬** 25 열 표로 다시 쓴다. 기록에도 스캔에도 없는 옛 행은 그대로 옮긴다(행이 사라지지 않는다). 쓰기 전 백업 · 쓴 뒤 되읽어 대조. `--sheet-tsv` 는 시험용 |
| `scripts/backup-sheet-rebuild.sh` | 서버 기록을 받아 위를 부른다. `--scan` 이면 스캔부터. 기본 미리보기, `--commit` 라야 쓴다 |
| `docs/backup-disks/aliases.tsv` | 재포맷으로 UUID 가 바뀐 관계 (A→C · B→D, 시트 30·31 행 메모 근거). 옛 UUID 기록은 새 하드 라벨 + `WIPED` |
| `docs/backup-disks/known-serials.tsv` | 안 꽂힌 하드의 시리얼 출처 (시트 메모 · §11.170 · udevadm). 스캔 파일이 생기면 그것이 이긴다 |
| `docs/backup-disks/disks.tsv` · `docs/BACKUP-DISKS.md` | **라벨 정본 + 사람용 표.** 도구가 갱신. 한 번 준 라벨은 다시 바뀌지 않는다 |

**라벨 규칙 : `RENE-BK-<처음 담은 날짜 YYYYMMDD>`, 같은 날 두 장이면 `-A`/`-B`.** 나중에 하드가 더 발견돼도 앞 번호가 밀리지 않고,
스티커만 봐도 어느 시기 자료인지 안다. 시리얼(udevadm `ID_SERIAL_SHORT`)을 병기한다. 지금 13 장 (§BACKUP-DISKS.md) :

```
RENE-BK-20260417  Z4ZBZE87 (스캔)   RENE-BK-20260501  Z4ZBXG6X (스캔)   RENE-BK-20260901  ? (834a597b, code7/8 시절 29 런)
RENE-BK-20260903-A  ZK206K95 (C, 옛 A 재포맷)   RENE-BK-20260903-B  ZFL3GHHS (D, 옛 B 재포맷)
RENE-BK-20260907-A  ? (E)   RENE-BK-20260907-B  ? (F)   RENE-BK-20260908  ZK206APL (G)   RENE-BK-20260909-A  ZK2060CP (H)
RENE-BK-20260909-B  ? (d215edd1)   RENE-BK-20260910  ? (73329c97)   RENE-BK-20260912-A  ZK206014   RENE-BK-20260912-B  Z4ZBXGAA
```

**★ (09-13 00:41 정정 : 아래 문단은 틀렸다. A·B 는 실물로 있었다 — §11.188 끝.) §11.170 의 표를 고친다 — A·B 는 별개 하드가 아닐 가능성이 크다.** 시트 30·31 행 메모(09-05, udevadm)에 "A(e39bd49a)는 09-04 00:12 에
재포맷돼 C(937a91bc)가 됐고 B(09387574)도 00:13 에 D(27fe8b47)가 됐다. 그 파일들은 어느 하드에도 없고 KHU 에서 복구 가능" 이라 적혀 있다.
즉 **002443 의 첫 두 조각(8,696 + 8,061 개, 3.73 TB)은 외장하드에 없다** — KHU 의 RAW/PRD/PNG 가 사본이다. 새 표는 그 두 기록을
`WIPED — disk reformatted` 로 실었다. 실물을 꽂아 확정되면 `aliases.tsv` 의 note 를 갱신할 것.

**결과 (09-12 23:34)** — 시트 53 행 → **798 행** (스캔 744 + 기록 55 − 겹침), 하드 13, 되읽어 대조 통과. 쓰기 전 백업
`/Data_ssd/LOG/backup-sheetlog/sheet-before-rebuild-20260912233432.tsv`. 매시 37분의 `append_backup_rows.py` 는 최대 시각·최대 No 기준이라 이
표 위에 그대로 붙는다 (dry-run 으로 확인). 시험 `tests/backup-rebuild.test.sh` **50 건** (정렬 · 라벨 안정성 · WIPED · 손 열 보존 · 옮김 ·
스캔 대조 · log-only · 헤더 검사 · append 호환).

**다음** — 사용자가 다음 하드 두 장을 꽂을 때마다 `scripts/backup-sheet-rebuild.sh --scan --commit`. 시리얼 `?` 인 여섯 장(834a597b · E · F ·
d215edd1 · 73329c97 · 그리고 08-27 의 ZK2060HX 가 어느 것인지)이 그때 채워진다. 라벨은 그 뒤에 인쇄해 붙인다.

#### 11.186 ★★ 2회차 백업 세션이 마무리 코드에서 죽었다 — 하드 2장 가득, 종료 메일 누락, cron 메일은 옛 줄을 인용 (09-12 저녁)

사용자 : "백업 세션 끝나면 종료 메일 제대로 왔는지 확인. 시트 링크가 없는 것 같다. 시트 자동 기록은 어떻게 설정하나, 니가 해라."
**전부 실측 (읽기 전용) 으로 확인한 뒤 코드 한 곳을 고쳤고, 책임자에게 정정 보고 메일을 보냈다.**

```
세션         09-11 23:39:45 시작 (pid 735666, 옛 판) → 09-12 17:06:58 마지막 기록.  실패 0
옮긴 것      002455 full → /backup_hdd · 002456 part 1681 + 1515 (07:04 /backup_hdd 가득) + full 나머지 → /backup_hdd_2
             002457 full → /backup_hdd_2 · 002458 part 1171 개 → /backup_hdd_2 (17:06)  ★ 마지막 조각
             하드의 002458 = 1171 개 (재귀) = 색인 1171 = 매니페스트, 원본에 그 파일 0 → 대조·삭제까지 정상
하드         /backup_hdd sdc ST2000DM008 ZK206014 (UUID 2879e725…) · /backup_hdd_2 sdd ST2000DM006 Z4ZBXGAA (UUID e84db00d…)
             둘 다 여유 2.1 G (100 %).  남은 런 1,681 개 (002458 의 나머지 4,682 개부터)
code9.log 끝  "📦 /backup_hdd_2 가 가득 찼습니다 … 1681 개 런 남았습니다"
             /home/frontend/data_backup_simple_code9.sh: line 1097: syntax error near unexpected token `)'   ← ★ 여기서 죽었다
backup_log   이 세션의 '종료 code=' 줄이 없다. 마지막 code= 줄은 09-10 18:52 (지난 세션)
```

**① 종료 메일은 오지 않았다 — 원인은 §11.185 가 짚은 제자리 덮어쓰기다.** 세션이 도는 동안 새 판을 `scp` 로 같은
파일(inode)에 네 번 덮어썼고, bash 가 루프 밖 최상위 코드(하드 소진 → `finish`)를 파일 오프셋으로 읽는 순간 어긋난
바이트를 읽어 문법 오류로 죽었다. 배포본 자체는 멀쩡하다(`bash -n` OK, md5 = 저장소 `c139ea0f`). 회차 결과 · 개수/바이트
대조 · 원본 삭제 · `parts_index` 기록(7 열, 옛 판)은 그 전에 끝났으므로 **자료 손실은 없다.** 잃은 것은 종합 메일 한 통과
`code=3` 로그 줄뿐이다. **§8 의 '`.new` + `mv`' 규칙이 바로 이 사고의 재발 방지다.**

**② cron 이 대신 보낸 '세션 끝남' 메일(17:37)은 틀린 문구를 실었다.** `backup-sheetlog.sh` 가 `backup_log.txt` 의
마지막 `code=` 줄을 무조건 인용해 `[Thu Sep 10 06:52:05 PM] 종료 code=3 : 하드를 다 썼습니다` 가 붙었다 — 지난 세션 것인데
정상 종료처럼 읽힌다. **고침** : 세션을 발견할 때 시작 시각을 state 에 `session_start=` 로 남기고, 끝날 때는 그 뒤에 찍힌
`code=` 줄만 인용한다. 없으면 **"★ 종료 기록 없음 — 스크립트가 마무리(종합 메일)를 못 남기고 죽은 것"** + 로그 마지막 줄.
시작/종료 알림 둘 다에 기록 시트 링크(`SHEET_URL`, `BACKUP_SHEET_URL` 로 갈아끼움)를 넣었다. 시험 40 → **45 통과**.

**③ 메일에 시트 링크가 없던 이유 — 이번 세션의 메일은 전부 옛 판이 보낸 것이다.** 07:04 '가득 참' 메일도 옛 판이라
`SHEET_URL` 이 없다. 새 판은 다음 세션부터 모든 본문에 넣는다(§11.183). cron 알림에도 ②로 넣었으니 이제 세션 시작 알림부터 링크가 있다.

**④ 시트 자동 등재는 이미 돌고 있다 — 설정할 것이 없다.** `crontab` `37 * * * * scripts/backup-sheetlog.sh` (§11.184).
이번 세션의 조각·완료가 전부 올라가 있다 : 시트 53 행, 마지막 `2026-09-12 17:06:13 · 002458 · 1171 개 · /backup_hdd_2`.
18:37 · 19:37 · 20:37 은 "새 행 0" — 새 기록이 없으니 정상이다. 사람이 할 것은 `Disk Label` · `Storage Location` 두 열뿐.

**책임자 메일** `[RENE DAQ] 저장소 백업 세션 종료 보고 — 하드 2장 가득, 스크립트 종료 메일 누락 원인과 정정` (routine, rc=0) —
위 ①~④ 와 이어가는 순서(umount → 하드 교체 → by-id 마운트 → chown → `--dry-run` → 같은 명령 → cron 이 `build=NEW` 알림).

#### 11.185 ★ 세션 없이도 도는가 — 점검과 마무리 (사용자 지시, 09-12 오후)

사용자 : "여유런 3개 남겼을 때마다 기록 페이지를 자동 갱신하라고 했을 텐데 잘 되고 있나. 터미널이 꺼져도 돌게." **그런 규칙은
문서에도 코드에도 없다** — 있는 것은 dataflow 의 `keep_ssd`(최근 런을 SSD 에 남김)와 postrun 의 `--lag 3`(서브런 3개 뒤따름)이고,
기록 페이지는 Claude 세션이 있어야만 갱신된다. 런 단위 기록의 자동 등재는 이미 cron 이 한다(시트 3종 + HTML). §0.0 에 표로 못박았다.

세션에 매여 있던 것 중 값어치 있는 하나를 cron 으로 옮겼다 — **백업 세션 시작/종료 + 새 판 판정** (`backup-sheetlog.sh`,
잠금 파일 보유자로 pid 를 잡고 바뀌면 `backup_session` 사건으로 책임자 메일, build=NEW/OLD). 시험 39 건. 나머지 세션 감시
(DAQ 이상 문장 메일)는 자동 메일이 이미 같은 사건을 보내므로 세션이 죽어도 빠지는 것은 문장뿐이다.

로테이션 4344→4345 는 websummary :27 회차가 세션과 무관하게 처리했다(16:27 시작, dst-build 진행 확인).
backup-sheetlog 도 07:37 · 10:37 · 15:37 회차가 세션 없이 스스로 행을 붙였다(시트 52 행).

**★ 오보 하나와 그 뿌리 — scp 는 제자리 덮어쓰기다 (같은 inode).** 첫 실행이 현재 백업 세션(09-11 23:39 시작, 옛 판)을
`build=NEW` 로 알렸다. 경로를 읽어도, `/proc/<pid>/fd/255` 를 읽어도 새 내용이 보였다 — **scp 가 파일을 제자리에서 덮어써
inode 가 그대로**(1610622041)라서다. 즉 09-12 에 code9 를 네 번 배포하는 동안 **도는 세션이 붙든 파일의 내용이 네 번 바뀌었다.**
bash 는 시작 때 파싱한 함수와 실행 중인 루프는 메모리에서 돌지만, 루프를 빠져나온 뒤의 최상위 코드는 파일의 바이트 오프셋으로
읽으므로 **세션 끝의 `case OUTCOME`/finish 가 어긋난 자리를 읽을 수 있다** (§11.42 의 그 위험). 원본 삭제는 run_pass 안(메모리)
이라 자료는 안전하다. 세션이 끝날 때 종료 메일이 제대로 오는지 볼 것.
→ 판정을 **세션 시작 시각 ≥ 파일 mtime 이면 NEW** 로 바꿨고(40 건), 정정 메일을 책임자에게 보냈다.
→ **§8 규칙 추가 : 저장소 서버 배포는 `scp … code9.sh.new` 뒤 `mv -f`** (새 inode. git pull 이 안전한 것과 같은 이유, §11.139).

#### 11.184 ★★ 백업 하드 기록 시트 자동 등재 (사용자 지시, 09-12) — 그리고 full 도 색인에

```
원천     저장소 서버 ~/sykim/backup_log/parts_index.txt   (열 1~7 그대로. ★ 09-12 판부터 열 8~12 : mode · 마운트 · 모델 · 시리얼 · 용량KB,
                                                       그리고 full 전송도 남긴다 — §6 백로그 해결)
         backup_log.txt 의 '=== 하드 … UUID=… 회차 시작 ===' (UUID→마운트) 와 '<런> 완료 및 서버에서 제거됨' (색인에 full 행이
         없는 런의 되메움 — 옛 판 세션의 full 이 여기서만 잡힌다. 런은 한 번만 제거되므로 런이 열쇠)
경로     서버엔 인터넷이 없다(§11.144). 이 PC 의 cron 이 ssh store 로 두 파일 + lsblk(붙은 UUID) + ls /data/RAW 를 받아
         tools/sheetlog/append_backup_rows.py 로 back_up_hdd_log 탭(gid 219954027, 25 열)에 붙인다
규칙     시트의 마지막 (Backup Date, Time) 뒤의 기록만 뒤에 append. 기존 행 불변. 쓰기 전 백업(/Data_ssd/LOG/backup-sheetlog/)
         + 되읽어 대조. 기본 미리보기, --commit 라야 쓴다. --sheet-tsv 는 시험용(구글 무접촉)
열       No·Date·Time·Run·Type(part/full)·Files·GB·Subrun Range(최소~최대)·First/Last·Files Left·Status(붙어 있으면 attached)·
         Mount·UUID·Model·Serial·Capacity·Dest·Verified(count+bytes)·Source Deleted(full=Y, part=moved files only, 런 폴더가
         사라졌으면 Y (run complete across disks))·Script(code9)·Notes(auto). Disk Label·KHU·Storage Location 은 사람 몫(빈칸)
cron     scripts/backup-sheetlog.sh  매시 37분. 쓴 것이 있으면 sheetlog 사건으로 책임자 메일. ssh 가 안 되면 조용히 쉰다
시험     tests/backup-sheetlog.test.sh 29 건 (변환·중복·순서·되메움·헤더 검사·ssh 실패 회피)
```

**✅ 09-12 05:16 첫 등재 — 14 행 추가, 되대조 통과, 책임자 메일. cron 37분 등록. 저장소 서버 code9 배포(색인 열 추가판).**
실 기록 미리보기 : 시트 35 행(09-05) 뒤에 **14 행** — 하드 E~H 의 조각 + full 완료(002447·002451·002452·002453·002454·002455)
+ 2회차의 002455·002456. §11.170 표와 일치. ★ 시험이 잡은 것 : 첫/끝 파일이 이름순이라 서브런 범위가 `02381~01277` 로 뒤집혔다
→ 최소~최대. 그리고 되메움을 날짜로 끊으면 **옛 판 세션이 아직 도는 동안의 full(002455, 09-12 04:10)** 을 놓친다 → 색인 유무로.

#### 11.183 ★ 백업 메일에 기록 시트 링크 (사용자 지시, 09-12 새벽) — 그리고 내 감시가 시험을 깨뜨린 것

`body_tail()` 에 **'백업 하드 기록'** 절 : GoodRuns 문서의 `back_up_hdd_log` 탭(gid 219954027) 링크 + 서버의
`parts_index.txt` · `backup_log.txt` 경로. 모든 백업 메일 공통. `BACKUP_SHEET_URL` 로 갈아끼운다. 한/영 같은 패치,
시험 `tests/storage-backup-sheetlink.test.sh` 10 건. **그 시트 탭은 사람이 손으로 채우는 곳이라 09-05(35 행)에서
멈춰 있다** — 1회차 후반과 2회차는 §11.170 표와 서버 `backup_log.txt` 에만 있다. 자동 등재는 별도 작업.

**★ 밟은 것 — `pgrep -f` 다섯 번째.** 새 세션 감지용 세션 모니터가 `ssh store 'pgrep -f "…data_backup_simple_code9.sh"'`
를 5분마다 돌렸는데, 그 **명령줄 자체에 스크립트 이름이 들어 있어** 스크립트의 `other_backup()`(`pgrep -f
'data_backup_simple_code[0-9]*\.sh|storage-backup\.sh'`)이 내 모니터 셸을 '이미 도는 백업' 으로 잡았다. 순서대로 돌린
시험 스위트 셋이 통째로 실패(38/107 등)했고, 처음엔 병렬 간섭으로 오인했다. **감시 명령줄에 감시 대상의 이름을 넣지 말 것.**
세션 pid 는 잠금 파일 보유자(`fuser ~/sykim/backup_log/.backup.lock`)로 잡는다 — 이름이 명령줄에 안 들어간다.

#### 11.182 ★★ 백업 하드 이탈 감지 + 즉시 메일 · 시리얼(by-id) 마운트 (사용자 지시, 09-12 새벽)

**재개 확인 (09-11 23:39)** — 사용자가 umount·e2fsck·재마운트 뒤 같은 명령으로 띄웠다. `/backup_hdd` = sdc1(ZK206014,
실재), 002455 를 이어서 전송 중(50 MB/s), 21:03 이후 dmesg 에 이탈 없음.

**이탈 감지 (commit caa34ee, code9 로 배포)** — §11.180 의 백로그 둘을 한 번에.
```
disk_alive()   마운트돼 있고 · findmnt 의 장치가 /dev 에 실재하고 · ro 로 강제되지 않았을 때만 0
전송 중        rsync 를 뒤에 두고 ALIVE_POLL(기본 30 s)마다 disk_alive. 죽으면 rsync 를 세우고 그 자리에서
               '전송 도중 떨어졌습니다' 메일(findmnt·/dev·dmesg 요약 + 복구 명령) → exit 1. 다음 하드로 안 넘어간다
               (독은 한 USB 장치라 둘이 같이 떨어진다). 원본 무손실, 간 파일은 다음 회차가 건너뛴다
회차 시작 전   disk_alive 가 거짓이면 '유령 마운트' 메일 + exit 1. rsync 를 시작하지 않는다
시험           tests/storage-backup-disklost.test.sh 32 (느린 가짜 rsync 도중 훅의 disk_alive 를 뒤집는다 — 5 초 안에 세운다)
               + 기존 KR 107 · EN 107 · 패리티 27 · 시리얼 10.  ★ 스위트를 병렬로 돌리면 서로 간섭한다 — 순서대로
```
**밟은 것** — ① 기존 훅이 `disk_alive` 를 안 갈아끼워 실제 함수가 임시 디렉터리를 '죽음' 으로 읽어 65 건이 깨졌다 →
훅에 `disk_alive()` 가 없으면 `disk_is_mounted` 를 따르게. ② 폴링 30 s 가 짧은 시험 전송마다 붙어 스위트가 1,700 s 를
넘겼다 → 시험은 `BACKUP_ALIVE_POLL=1`. **돌고 있는 회차(23:39 시작)는 옛 inode 라 다음 회차부터 적용.**

**제조사 시리얼로 마운트** — udev 의 `/dev/disk/by-id/ata-<모델>_<시리얼>-part1` 링크로 된다 (실측) :
```
sudo mount /dev/disk/by-id/ata-ST2000DM008-2FR102_ZK206014-part1 /backup_hdd
sudo mount /dev/disk/by-id/ata-ST2000DM006-2DM164_Z4ZBXGAA-part1 /backup_hdd_2
새 하드 이름 찾기 : ls -l /dev/disk/by-id/ | grep ata-      (scsi-…RANDOM__… 은 브리지 값 — 쓰지 말 것)
fstab : /dev/disk/by-id/ata-…-part1  /backup_hdd  ext4  defaults,nofail,x-systemd.device-timeout=10  0 2
```

#### 11.181 ★ 백업 메일에 진짜 하드 시리얼 (사용자 지시, 2026-09-11 밤)

`disk_ident()` 가 `lsblk -dno SERIAL` 대신 **`udevadm info --query=property` 의 `ID_SERIAL_SHORT` 와 `ID_WWN`** 을 읽는다
(root 불필요). 저장소 서버 실측 : lsblk 는 `RANDOM__7EA1E3A88F9D`, udevadm 은 `ZK206014` / `0x5000c500c8b28f6e`. udevadm 이 없거나
비면 lsblk 로 물러나되 `(브리지 값 — 하드 시리얼이 아니다)` 를 붙인다. 메일 본문에 `시리얼 : ZK206014 (하드에 새겨진 값 …)` 과
`WWN : …` 두 줄. 한/영 두 판본 같은 패치 (commit 23e3ede). 시험 `tests/storage-backup-serial.test.sh` 10 건(가짜 findmnt/lsblk/udevadm)
+ 기존 107 + 패리티 27 통과. 저장소 서버에 `code9` 로 배포(이전 판은 `.bak-<시각>`). **★ 지금 헛도는 회차(§11.180)는 옛 inode 를
붙들고 있어 다음 회차부터 적용된다.** 라벨은 여전히 UUID 가 정본이고 시리얼은 병기용이다.

#### 11.180 ★★ 외장하드 백업 2회차 — 전송 중에 독이 떨어졌다 (09-11 21:03). 50 MB/s 도 안전하지 않다

사용자 : "하드 백업이 실질적으로 중단된 것 같은데 확인해 달라." 실측(읽기 전용, `ssh store`) :

```
09-10 18:52  1회차 뒤 새 하드 2장으로 재개. 002454 full → /backup_hdd_2, 002455 part … → 18:52 code=3 (하드 소진 메일)
09-11 18:26  회차 재시작 : 002455 full → /backup_hdd (sdb1).  38 % (511 GB) 까지 감
09-11 21:03:10  ★ USB 독 이탈 — device offline (sdb) → Aborting journal → sdb1 read-only.  21:03:18 sdc·sdd 로 재열거
             /backup_hdd 는 사라진 sdb1 을 붙든 유령 마운트 (§11.124 와 같다). /backup_hdd_2 는 sdd1 이 새 UUID 로 자동 마운트
이후        rsync 가 파일마다 Input/output error (55 건) 를 내며 헛돈다. 화면의 '50 MB/s' 는 죽은 장치로의 시도다
알림        없음 — 스크립트는 rsync 가 *끝나야* 알리는데 끝나지 않는다. 마지막 메일은 09-10 18:50 '하드 소진'
```

**★ 이번엔 전송 중이었다.** §11.170 이 "50 MB/s 에서 전송 중 이탈 0" 으로 채워 둔 자리를 뒤집는다. 09-07 은 유휴 중 이탈,
이번은 50 MB/s 전송 도중. 속도 제한으로는 못 막는다 — **독(전원·케이블·브리지)을 봐야 한다** (§11.123 의 A).
잃은 것은 없다 : 대조 전엔 원본을 안 지우므로 `/data/RAW/002455` 그대로, 쓰인 511 GB 는 다음 rsync 가 건너뛴다.

**복구 (root, 사람)** : `pkill -TERM -f data_backup_simple_code9.sh` → `sudo umount -l /backup_hdd` → `sudo e2fsck -f -y /dev/sdc1`
(옛 sdb1) → `sudo mount /dev/sdc1 /backup_hdd` → `code9.sh --dry-run` → 같은 명령. 002455 의 남은 62 % 부터 이어진다.

**스크립트 개선 후보 (§6)** : ① rsync 가 EIO 를 연속으로 내면 그 자리에서 끊고 메일 (지금은 파일 5,948 개를 다 시도한 뒤에야
실패로 끝난다) ② 회차 시작·전송 중 주기적으로 `findmnt` 의 장치가 `/dev` 에 실재하는지 검사 (유령 마운트 감지).

#### 11.179 ★★ 로테이션 직후 FADC USB 오류 재발 — usbreset ×2 로 9분 만에 복구, 4342·4343 실패 (09-11 15:47 ~ 15:56)

```
15:46:50  run 4341 24 h 완주 마감(exit 0, onlbit=1). 마감 읽기에서 FADC USB3Read LIBUSB_ERROR_TIMEOUT 1건  ← §11.169 와 같은 자리
15:47:16  run 4342 부팅 → STARTRUN 직후 FADC LIBUSB_ERROR_OVERFLOW → exit 2.  감시자 restart #1 (알림 both)
15:48:10  run 4343 → FADC LIBUSB_ERROR_IO → exit 2.  restart #2
15:48:53  감시자에 kill -TERM (backoff 중, 자식 없음) → 'rcsupervisor stop' 으로 정상 종료. 고아 0, 포트 비어 있음, lsusb 3
          ★ 5회 실패 뒤 usb-recover 를 기다리면 런 번호 셋을 더 태운다. 같은 동작(usbreset)을 먼저 한 것뿐
15:49:12  usbreset #1 → 확인 런 : exit 0 · LIBUSB 0 · 1055 Hz · ★ DRAM 정렬 8/8 실패      (§11.130·§11.171 세 번째 재현)
15:52:49  usbreset #2 → 확인 런 : DRAM 8/8 정렬(5 4 4 4 3 3 3 3) · LIBUSB 0 · 1054 Hz
15:56:29  감시자 재기동 (tmux daq:1.2, 같은 명령) → run 4344 Running, LIBUSB 0, DRAM 8/8, ~1055 Hz
```

이번엔 보드가 USB 에서 떨어지지 않아(dmesg 에 disconnect 없음) 전원 재투입이 필요 없었다. **오류 진행이 09-09 와 같다**
(TIMEOUT → OVERFLOW/IO). 두 로테이션 연속으로 마감 읽기에서 났으므로 **FADC 보드·USB 케이블·허브를 봐야 한다** — 잦아지면
케이블 교체 → 그래도 나면 보드. 상황 메일을 목록 + 책임자에게 보냈다(16:0x). 이어 chainwatch 가 `resumed` 를 자동으로 낸다
(이번엔 진짜 재개다 — 사이에 4342·4343 이 있고 onlbit=0 이므로 판정이 맞아야 한다. 확인할 것).

**곁들여 잡은 것 — 4342 가 웹 게이트를 막았다.** FADC 1(8 kB 빈 파일) · PRD 0 이라 영영 '미완결' 이고, §11.174 의
건너뛰기는 완결 런에만 걸려 있었다. **완결 여부와 무관하게 FADC 파일이 `min_subruns` 미만이면 건너뛴다** — 단
heartbeat 가 가리키는 수집 중인 런은 제외(막 시작한 런도 FADC 1 개다). 시험 12/12. `badrun.sh --scan --run 4342` 는
`not_processed` 라 격리 대상은 아니다(§5.9 의 bad_raw 가 아니라 그냥 안 돌린 것). 16:27 회차는 4341 을 처리 중이었고(54분,
legacy 페어링), 다음 회차부터 4342 를 건너뛰고 4344 이후로 간다.

**곁들여 밟은 함정** — `for p in $(pgrep -f 'veto-check-4342.sh'); do kill $p; done` 이 **제 셸을 죽였다** (§11.142 의 4번,
네 번째 재현). 패턴을 `'^bash veto-check-4342.sh$'` 처럼 앵커로 묶을 것. 1055 Hz 는 ch1·2·17·22·23 을 100 으로 되돌린 설정이
처음 적용된 값이다(4341 의 919 Hz 에서 +15 %). run 4344 의 veto 패널은 `veto-check-4344.log` 가 확인한다.

#### 11.178 ★ SADC ch2 도 100 으로 (사용자 지시, 2026-09-10 18:4x) — run 4342 부터

§11.177 의 제안대로. 설정 파일의 활성 THR 줄은 이제 `180 100 100 150 150 150 200 200 230 300 220 180 250 280 280 300
220 100 200 200 300 300 100 100 150 150 280 280 200 180` (ch1·2·17·22·23 = 100, 나머지 MIP/2). 백업 `.bak-20260910b`,
직전 줄은 주석으로. 적용은 run 4342 (09-11 15:47). `/Data_ssd/LOG/veto-check-4342.sh` 가 PRD 12개 뒤 패널 반응을
`veto-check-4342.log` 에 남긴다. 기대 : 패널 1 이 4333 수준(~246 Hz) 근처로, veto 총 계수 ~830 Hz.
(4342 는 부팅 실패라 확인은 run 4344 로 옮겼다, §11.179.)

**✅ 결과 (veto-check-4344, 서브런 10, 09-11 16:1x)** — 기대대로 돌아왔다. 절대 계수 Hz :

```
              4333(옛)  4340(MIP/2)  4341(4ch 되돌림)  4344(ch2 까지)
veto 전체       737        508          719             872     ← 옛 값보다 +18 % (패널 5·12 가 더해진 몫)
패널 1          246        147          135             274     ← ch2=100 으로 회복
패널 0          127         43          138             134
패널 8          108         15           77              78
패널 11          53          1           71              74
패널 12           0         99           93             101
패널 5            1         17           18              18
DAQ 총 계수     927        694          909            1057
```

되돌린 다섯 채널(1·2·17·22·23)의 패널이 모두 옛 수준 이상이고, 내린 문턱으로 살아난 5·12 는 그대로다. **문턱 조정은 여기서
마무리.** 남은 것은 문턱과 무관한 죽은 일곱 패널(4·6·7·9·10·13·14)의 현장 확인뿐이다.

#### 11.177 ★★ 첫 실전 로테이션 (4340 → 4341, 09-10 15:47) — 문턱 되돌림 적용, 그리고 rotate 오분류 사고

```
run 4340   24 h 완주, exit 0 (rotation), onlbit=1, 58,309,092 events, 평균 675 Hz
run 4341   15:47:03 시작. TCB 로그 SADCT THR = 180 100 150 …  (ch1=100 적용 확인). LIBUSB 0 · DRAM 8/8
           계수율 ~918 Hz (4340 의 675 에서 회복. 패널 0·8·11 이 돌아온 몫. 4333 의 952 보다는 아직 낮다)
           veto-check-4341.sh 가 PRD 12개 뒤 패널 반응을 남긴다
```

**★ 사고 — chainwatch 가 이 정상 교체를 `resumed` 로 판정해 15:55 에 전문가 11명 + 책임자에게 보냈다.**
원인 둘, 둘 다 §11.172 의 시험 픽스처가 실제 DB 와 달라서 못 잡은 것이다.

```
① runcatalog 의 stime/etime 은 epoch 가 아니라 'YYYY-MM-DD HH:MM:SS' 텍스트다  -> $(( c_st - p_et )) 가 깨져 gap 없음
② 수집 중인 런의 stime 은 NULL 이다 (rcterm 이 마감 때 채운다)               -> c_st 자체가 없음
```

고침 (work-web → pull) : `to_epoch()` 로 텍스트·epoch 둘 다 받고, 새 런 시작은 **heartbeat 의 time − daqtime** 으로.
시험 픽스처를 실제 형식(텍스트 시각 · 수집 중 런 stime NULL)으로 바꿔 30 건 통과. `daq-notify.sh` 가 `NOTIFY_LOG`
환경변수를 받게 해 시험이 운영 로그(`/Data/LOG/daq-notify.log`)를 더럽히지 않게 했다(오늘 그것 때문에 감시가 한 번 헛돌았다).
**정정 메일을 목록 + 책임자에게 보냈다** (16:1x, `--to both`). 상태 파일은 last_run=4341 이라 이 교체로 또 나가지 않는다.
**교훈 : 시험 픽스처는 실제 자료 형식을 복사해서 만들 것.** 다음 실전 검증은 09-11 15:47 의 4341 → 4342 교체다.

**✅ 재검증 (09-12 15:56 로테이션 4344 → 4345)** — 24 h 완주 · exit 0 · USB 오류 0(마감·부팅 둘 다) · DRAM 8/8, 4345 ~1055 Hz.
chainwatch 가 `rotate`(간격 27초)로 판정해 **책임자에게만** 보냈다(16:00). 09-11 의 4341→4344 는 `resumed`(사이에 실패 런) 로
목록에 간 것도 맞았다. 메일 정책 §11.172 의 세 갈래가 전부 실전으로 확인됐다.

**veto-check-4341 (서브런 10 하나, 16:1x)** — 되돌린 문턱의 효과. 절대 계수 = 패널 % × 총 계수.

```
              4333(옛 문턱)   4340(MIP/2)   4341(되돌림)     비고
veto Hz         737            508            719           거의 회복. 패널 5·12 가 새로 더해진 채
패널 0  Hz      127             42            138           회복 (ch1 100)
패널 8  Hz      108             15             77           대부분 회복 (ch17 100. ch16 은 220 그대로)
패널 11 Hz       53            0.7             72           회복 (ch22·23 100)
패널 12 Hz      0.3             99             93           살아 있음 (150)
패널 5  Hz      0.5             17             18           살아 있음 (220/180)
패널 1  Hz      246            147            134           ★ 여전히 -45 %.  ch2 가 150 인 채다 (옛 100)
패널 2  Hz      152            147            140           그대로
```

**첫 자동 발행 회차 (cron 16:27 → 17:07)** — run 4340 이 시트에 붙었고(39 행, 되대조 통과) legacy 페어링 25 분을
포함해 40 분 걸렸다. **그런데 그림이 0/0 교체** — `map_file = config/websummary.map` 이 상대 경로라 cron 의
작업 디렉터리(홈)에서 못 찾았다. 손으로 돌릴 때는 저장소 안이라 드러나지 않았던 차이. `publish_google.py` 가
상대 경로를 params 파일 기준 저장소 루트로 풀도록 고쳤고(2ef0ebc, 시험 10/10), `cd /` 에서 다시 발행해 20/20 교체 확인.
**교훈 : cron 이 부르는 것은 `cd /` 에서 한 번 돌려 볼 것** (§11.126 의 `env -i` 시험과 같은 종류의 함정).

**제안 하나 더 — ch2 도 100 으로.** 패널 1 은 계수가 가장 큰 패널이고 09-01 HV 사고 뒤 이득이 내려온 상태라
(§11.167) 150 이 신호를 반쯤 자른다. 되돌리면 veto 총 계수가 옛 값(~750)을 넘고 두 패널이 더 산다.
나머지 죽은 일곱 패널(4·6·7·9·10·13·14)은 문턱 무관 — 현장 확인 그대로.

#### 11.176 ★★ 구글 발행 — 시트는 켰고, 드라이브는 폴더 공유가 막혀 있다 (2026-09-10 03:37)

사용자가 `sheet_id` · `drive_folder_id` 를 넣고 "4~6 단계 대신 돌려 달라" 고 했다. **두 가지가 걸렸다.**

```
① sheet_id 가 GoodRuns 문서(§11.5) 였다.  gid 는 비어 있어 기본 0 = Y2026B(남의 행 282개) 를 가리켰다.
   ★ 그대로 돌렸으면 남의 시트 탭에 20 열짜리 행 38 개를 붙였을 것이다.
   문서 안에 사용자가 만든 빈 탭 'DAQ_runsummary' (gid 511745186) 가 있어 그것을 쓴다.
   운영·작업 클론 두 params 모두 sheet_gid = 511745186 으로 박아 두었다 -- 0 으로 두지 말 것.
② drive_folder_id 는 서비스 계정에서 403 Forbidden.  폴더가 공유되지 않았거나 ID 가 틀리다.
   --init(그림 20장 업로드)은 이것이 풀려야 된다.  사용자 몫.
```

**시트 발행은 했다** — `publish_google.py --params config/websummary.params` : 38 행 + 되대조 통과
(백업 `/Data_ssd/LOG/websummary/sheet-backup-20260910033705.tsv`), 드라이브는 map 이 없어 0/0.
**곁들여 잡은 결함** — gspread 가 빈 탭을 `[[]]`(빈 행 하나) 로 돌려주어 `if not grid` 가 거짓이 되고
**헤더 없이 자료 행부터 붙을 뻔했다.** 내용 있는 행이 없으면 빈 것으로 보게 고쳤다(50efb79).
`sheet_id` 를 params 에 넣을 때는 **탭 gid 를 반드시 같이** 넣을 것 — §11.5 의 "gid 로 찾는다" 와 같은 이유.

**★ 403 의 진짜 원인 (04:0x) — 폴더 공유가 아니라 GCP 프로젝트 936418031507 에 Google Drive API 가 꺼져 있다.**
사용자가 폴더를 공유한 뒤에도 403 이라 오류 본문을 읽었다 : `Google Drive API has not been used in project
936418031507 before or it is disabled`. 시트 API 만 켜져 있던 것이다(`append_runs.py` 는 시트만 써서 여태 몰랐다).
켜는 곳 : https://console.developers.google.com/apis/api/drive.googleapis.com/overview?project=936418031507
(서비스 계정 json 을 만든 구글 계정으로). 켜지면 `/Data_ssd/LOG/finish-publish.sh` 가 2분마다 확인하다가
`--init` → `publish = 1` → cron 27분 등록 → 첫 발행까지 스스로 마친다(로그 finish-publish.log, 24 h 상한).

**★ Drive API 를 켠 뒤에도 업로드가 403 (03:46) — `storageQuotaExceeded`. 서비스 계정은 저장 용량이 없어
내 드라이브에 파일을 *만들* 수 없다**(구글 정책. 공유 드라이브는 Workspace 만). 사용자 소유 파일의 내용을
갈아끼우는 PATCH 는 된다. 그래서 (f04d341) `--init` 은 폴더에서 이름으로 찾아 map 을 만들고, 없을 때만
만들기를 시도하며, 못 만들면 올려야 할 이름을 찍는다. **그림 20 장은 사용자가 폴더 `RENE_DAQ` 에 한 번 올린다**
(zip 을 세션에서 건넸다). `finish-publish.sh` 는 20 장이 다 보이면 `--init` → `publish=1` → cron → 첫 발행.

**✅ 켜졌다 (03:55).** 사용자가 zip 을 폴더째 올려 그림이 `RENE_DAQ/rene-runsummary-png-20/` 에 들어갔다 —
`drive_folder_id` 를 그 하위 폴더(1IdUJ…)로 바꾸니 `--init` 이 20 장을 이름으로 찾아 map 을 만들었고,
`publish = 1`, **cron `27 * * * * websummary.sh` 등록**, 첫 발행 rc=0 (시트 새 행 0 · 그림 20/20 교체).
퍼가기 주소 목록 : `/Data_ssd/LOG/websummary-embed-urls.txt` (fileId 는 갱신해도 안 바뀐다).
**★ 그림 파일을 드라이브에서 지우거나 이름을 바꾸면 map 이 끊긴다** — 그때는 다시 올리고 `--init`.

**구글 사이트 퍼가기 (04:2x)** — 사이트는 API 가 없어 대신 **붙여넣기 한 번짜리 블록**을 만들었다 :
`/Data_ssd/LOG/rene-runsummary-sites-embed.html` (시트 iframe + 그림 20 장을 4 절로 배치, 한글 제목).
시트는 사용자가 `DAQ_runsummary` 탭만 "웹에 게시" 해 2PACX 주소를 주었고(문서 전체 공개를 피하려 API 로 하지 않았다),
그 주소를 블록에 넣었다. 익명 HTTP 200 확인. 그림 폴더는 이미 링크 공개(anyone/reader)였다.
사이트에서 삽입 → 삽입 코드 → 붙여넣기 → 게시 하면 끝. 이 블록은 다시 손댈 일이 없다.

**★ 첫 판은 시트 주소가 깨져 나갔다 (04:5x).** `sed "s#표식#$URL#"` 로 넣었는데 URL 의 `&amp;` 속 `&` 가
sed 치환문에서 "일치한 문자열" 이라 `&amp;` 마다 표식 문구가 끼어들었다(그림 20 장은 멀쩡, 시트 iframe 만 400).
사용자가 이미 사이트에 붙인 뒤에 발견해 수정본을 다시 건넸다. **URL 을 sed 치환에 넣지 말 것 — python 으로.**
검증 : 블록 안 주소 21 개를 익명 curl 로 전부 200 확인(시트 표의 행 자체는 JS 렌더라 curl 로는 못 본다).

남은 것 : 사이트의 삽입 상자를 수정본으로 갈아 끼우기(사용자).

#### 11.175 ★ SADC 문턱 ch1·17·22·23 을 100 으로 되돌림 + 시트 행 20 열 (2026-09-10 새벽, 사용자 지시)

```
설정   /home/frontend/ConfigFiles/DataTaking_IBD_sykim_2026.config  SADCT THR 줄 (백업 .bak-20260910)
       09-09 줄은 주석으로 남겼다.  새 줄 : ch1 180->100 · ch17 220->100 · ch22 200->100 · ch23 200->100, 나머지는 MIP/2 그대로
적용   다음 로테이션 run 4341 (09-10 15:46) 부터.  /Data_ssd/LOG/veto-check-4341.sh 가 PRD 12개가 생기면
       veto-history 를 돌려 veto-check-4341.log 에 패널 반응을 남긴다 (4340 용과 같은 것)
기대   패널 0·8·11 이 4333 수준(14 · 11.6 · 5.7 %)으로 돌아오고 5·12 는 그대로. veto 계수 ~750 Hz 근처
```

**곁들여 잡은 결함** — `publish_google.py` 의 HEADER 는 20 열로 늘렸는데 `build_rows()` 는 16 열
그대로였다. 첫 실제 발행에서 되대조(`r[:len(HEADER)] != new`)가 [FATAL] 로 죽었을 것이다.
행에도 FADC/VETO Hz · Δ · Panels 를 HTML 과 같은 규칙으로 넣고, 시험 ⑨b 가 행 길이 == HEADER 길이를
본다 (commit ffee414). 실데이터로 38 행 × 20 열 확인. **시트를 아직 만들지 않았으니 스키마 충돌은 없다.**

#### 11.174 ★★ 파이프라인 개선 실행 — legacy 재계산 · veto 단계 · 계수율 열 · 부팅 실패 런 (사용자 지시, 22:50 ~)

사용자 : "legacy 4282~4293 다시 계산해서 게이트 닫아줘, 개선해야 할 것 말한 대로 진행해줘."

```
① legacy 재계산   ibd-summary.sh --list 4282,4283,4284,4286,…,4293 --force  (nice 15, 백그라운드)
                   로그 /Data_ssd/LOG/legacy-recompute-4282-4293.log.  끝나면 /Data_ssd/LOG/after-recompute.sh 가
                   metrics.sh --verify 를 돌려 불일치 0 이면 config/websummary.params 의 metrics_source 를
                   dst 로 바꾸고 websummary.sh 를 한 바퀴 돌린다 (로그 after-recompute.log)
                   ★ ibd-summary 두 벌을 동시에 돌리지 말 것 -- pair_summary.tsv 를 통째로 다시 쓴다
② veto 단계       tools/monitor/veto-summary.sh (4v). 런당 서브런 10·100·600·1200 의 트리거 비트만 읽어
                   veto_summary.tsv + veto_*.png. 증분이라 런당 한 번. websummary 가 rate-trend 뒤에 부른다 (WARN 만)
③ 표 20 열        V+T 다음에 FADC [Hz] · VETO [Hz] · Δ F/V [%] (|Δ|>=10 붉게) · Panels (1 % 이상 패널 수/15).
                   시트 HEADER 도 20 열 -- 구글 --init 전이라 충돌 없음
④ 부팅 실패 런    websummary.params 의 min_subruns(기본 2) 미만 FADC 파일만 남긴 완결 런은 싣지 않고 지나간다
                   (run 4335). 게이트도 막지 않고 last_run 은 전진한다
⑤ websummary.params  없어서 기본값 publish=1 이던 것을 publish=0 으로 만들어 두었다 (--init 전)
```

**결과 (09-10 00:15).** 재계산은 23:17 에 끝났고(4292·4293 은 캐시가 있어 빨랐다) `--verify` 가
**공통 72 행 · 불일치 0** → `metrics_source=dst` 로 전환(백업 `websummary.params.bak-20260909231714`).
websummary 한 바퀴 : 4333 · 4334 처리, **4335 는 건너뜀**(last_run=4335), veto 단계 OK, 표 55 행 · 20 열 ·
출처 dst · 4333 의 fast-n 28.1 · Li/He 12.7 이 '(예비)' 로 실렸다. 다음은 run 4340(수집 중)에서 막힘 — 정상.
veto 되채움 52 런은 78 초. **이제 표의 출처는 DST 다** — legacy `ibd-summary` 는 교차검증용으로만 남는다.

commit 476eafe (work-web 에서 만들고 운영 디렉터리는 pull). 시험 : monitor-veto 14 · monitor-html 9/9 ·
monitor-publish 9/9 · websummary 11/11 -- 전부 mktemp 샌드박스, 실데이터·ROOT·구글 무접촉.

**시험이 잡은 것 둘.** ⓐ awk 프로그램 안 주석의 작은따옴표(`'살아 있다'`)가 bash 의 따옴표를 닫아
표 전체가 비었다 -- 한글 주석도 코드다. ⓑ `min_subruns` 기본 3 은 기존 시험 픽스처(FADC 2개)를
전부 '부팅 실패' 로 걸러 발행 경로 시험 셋이 조용히 exit 0 으로 지나갔다 -- 2 로 내렸다.
부팅 실패 런은 실제로 서브런 1개(4335)라 2 로도 걸러진다.

#### 11.173 ★★ veto 문턱 평가 (채널 단위) + 런 서머리 파이프라인 점검 (22:30 ~ 22:50, 전부 읽기 전용)

**veto — 트리거 비트(`S_Triggered`) 채널별, run 4333(옛 문턱) 대 4340(새 문턱, 서브런 10·100).**
비트는 "기록된 사건 안에서 문턱을 넘었는가" 이고 사건은 패널 AND 로 기록되므로 짝 PMT 의 값이
거의 같다 — 즉 **PMT 하나하나가 아니라 패널 단위로만 갈린다.** S_ADC 스펙트럼으로 PMT 를 가르려
했으나 FADC 트리거 사건 1만 1천 개 중 veto 채널이 문턱을 넘는 것이 채널당 20~40 개뿐이라 통계가
안 된다(`scratchpad/VetoChanScan.C`). PMT 단위 판정은 **전 채널 100 으로 10분 시험 런**(§11.168 이
이미 권한 것)이 있어야 한다.

```
              문턱 4333->4340      비트 %  4333 -> 4340     절대 계수 Hz (총 927 -> 694)
패널 0  ch0,1   180,100 -> 180,180   13.7 -> 6.1        127 ->  42   ★ 1/3
패널 1  ch2,3   100,150 -> 150,150   26.5 -> 21.1       246 -> 147   -40 %
패널 2  ch4,5   130,170 -> 150,150   16.4 -> 21.1       152 -> 147   그대로
패널 3  ch6,7   180,220 -> 200,200    3.6 -> 5.1         33 ->  35   그대로
패널 5  ch10,11 500,440 -> 220,180    0.05 -> 2.5        0.5 -> 17   회생
패널 8  ch16,17 200,100 -> 220,220   11.6 -> 2.1        108 ->  15   ★ 1/7
패널 11 ch22,23 100,100 -> 200,200    5.7 -> 0.10        53 -> 0.7   ★ 죽음
패널 12 ch24,25 650,600 -> 150,150    0.03 -> 14.2       0.3 ->  99   회생
패널 4·6·7·9·10·13·14 (ch 8·9·12·13·14·15·18·19·20·21·26·27·28·29)
        옛 문턱 100 에서도 0.3~0.4 %, 새 문턱 200~300 에서도 0.1~0.2 %, 두 PMT 가 같은 값
        = 우발 동시 수준. 패널 단위로 둘 다 죽어 있다 -> PMT 케이블보다 패널 HV / 패널 자체
```

**판단 — 반은 맞고 반은 틀렸다.** 낮춘 쪽(5·12 회생, 죽은 채널들)은 옳다. 올린 쪽(ch1·ch2·ch17·
ch22·ch23, 100 -> 150~220)은 그 PMT 들의 신호가 100~200 사이에 몰려 있어 패널 0·8·11 을 잃었다.
MIP/2 의 근거인 run 4222 는 6월 것이고, 그 뒤 09-01 HV 사고로 패널 1 이 30.4 -> 26.5 % 로
내려온 것(§11.167)처럼 **이득이 그때보다 낮다.** 순 효과는 veto 계수 -30 % = 뮤온 태깅 손실이며,
fast-n 지표가 패널 1 의 -10 % 에도 민감했으므로(§11.166) 배경이 늘 수 있다.
**제안 : 올린 다섯 채널은 100 으로 되돌리고(내린 것은 유지), 죽은 일곱 패널은 HV 부터, 그리고
전 채널 100 시험 런으로 채널별 MIP 를 실측해 문턱을 다시 정한다.** 책임자 메일 (16:3x) 과 같다.

**런 서머리 파이프라인 — 어디까지 왔나 (22:30 실측)**

```
1~4 단계   돌아간다. run_summary 52 행 · DST 41 런(14 GB) · metrics 80 행 · pair(legacy) 78 행 · PNG 17 장
5 단계     websummary.sh 완성·검증됐으나 ★ cron 미설치 · 구글 --init 미완 -> 손으로 돌릴 때만 자란다
           last_run=4332 (09-09 11:47 수동). 4333·4334 가 완결로 대기 중. 4335(부팅 실패, 서브런 1)도
           "완결" 로 잡혀 test 행으로 들어간다
전환 게이트 ★ 40 런 전체 --verify : 공통 72 행 중 불일치 14 — 전부 4282~4293. 원인은 DST 가 아니라
           legacy 행이 08-19 20:14 의 AnalysisCondition.h 변경 전에 계산된 것. 4285 를 --force 로
           다시 내니 DST 와 정확히 같다 (n-H 2501/2244). 나머지 12 런도 다시 내면 게이트가 닫힌다
           (24h 런이 여럿이라 /scratch 에서 몇 시간). pair_summary.tsv 는 .bak-20260909… 로 남겼다
설정       config/websummary.params 가 없어 기본값 publish=1 이었다 -> publish=0 으로 만들어 두었다
           (--init 전에 손으로 돌려도 바깥에 닿지 않게)
```

**개선할 것 (우선순위)**
1. cron 27분 + 구글 `--init` — 이것 없이는 '자동' 이 아니다 (사람 몫)
2. legacy 4282~4293 재계산 -> `--verify` 0 불일치 -> `metrics_source=dst` 승인. 그 뒤 ibd-summary(PRD 재독, 런당 수십 분~시간) 를 표 갱신 경로에서 뺄 수 있다
3. **veto 패널 반응을 파이프라인에 넣는다** — `veto-history.sh` 는 손으로 돌리는 별도 도구다. 런마다 서브런 표본으로 패널 % 와 veto Hz 를 표에 싣고 추이 그림을 붙이면 오늘 같은 문턱 변경·HV 사고를 표에서 바로 본다
4. 부팅 실패 런(onlbit=0 · 서브런 몇 개)이 완결로 잡혀 표에 들어가는 것 — 걸러내거나 표시
5. 표에 이전 런 대비 계수율 변화(FADC/veto 분리)를 열로 — 오늘 25 % 하락을 표가 짚었어야 한다
6. 배경 v2 '(예비)' 의 분석팀 검증 · DST 재생성 때 psd 꼬리 40->60 ns · 4237 legacy 페어링(급하지 않음)

#### 11.172 ★★ 메일 정책 (사용자 지시, 영구) — 문제·복구는 메일링리스트로, 정상 런 교체는 책임자에게만

사용자 지시 (16:00) : "앞으로 데이터 수집에 문제가 있거나 해결된 뒤 다시 정상 가동할 때마다
상황을 파악해서 메일을 보내라. 정상적으로 런이 바뀌는 경우는 책임자인 나에게만."
먼저 오늘의 재개 안내를 전문가 11명 + 책임자에게 보냈다(`send_mail.py --to expert` 와
`--to routine` 각 rc=0, 16:0x). 그리고 이것을 **사람 손 없이** 도는 규칙으로 옮겼다.

```
정상 런 교체     rotate   -> 책임자만          chainwatch 가 낸다 (cron 5분)
문제 발생        restart · stale · fatal · recovery_failed · chain_down · rate_low
                          -> 전문가 목록 + 책임자   (감시자 · usb-recover · chainwatch 가 낸다)
문제 뒤 재가동   recovered (자동 복구) · resumed (chainwatch) -> 전문가 목록 + 책임자
```

**어디를 고쳤나 (commit 7576384, 시험 `tests/chainwatch-runchange.test.sh` 29건)**

| 곳 | 무엇 |
|---|---|
| `scripts/chainwatch.sh` | 런 번호가 바뀐 것을 본다. **새 런이 warmup(180 s)을 넘겨 계수율이 잡힌 뒤에만** 판정하고 그 전엔 다음 주기로 미룬다. 이전 런이 `onlbit=1` 이고 종료→시작 간격이 600 s 이하이고 **사이에 다른 런 번호가 DB 에 없으면** `rotate`, 아니면 `resumed`. 상세(이전 런 길이·이벤트·평균 계수율, 새 런 계수율, 간격, rundesc 동일 여부, 사이의 실패 런)를 `--detail-file` 로 넘긴다 |
| `scripts/daq-notify.sh` | `mail_expert_events` (params) 에 있는 사건은 `--to both`, 아니면 `routine`. 키가 없으면 예전 규칙(recovery_failed·fatal 만 expert) 그대로. 사건 `rotate`·`resumed` 추가 |
| `tools/notify/send_mail.py` | `--to both` = 책임자 + 전문가, 중복 제거. **전문가 목록에는 책임자가 없어서**(§11.128) 목록에만 보내면 책임자가 빠진다 |
| `config/notify.params` (현장, 미추적) | `on_rotate` · `on_resumed` · `mail_expert_events = restart stale recovered recovery_failed fatal chain_down rate_low resumed`. 백업 `.bak-20260909155850` |

**왜 감시자가 아니라 chainwatch 인가.** 감시자는 실패 때만 `restart`/`stale` 을 내고 정상 교체는
알리지 않는다(`rcsupervisor.cc` 의 Notify 자리 둘). 거기에 넣으려면 바이너리를 다시 빌드하고
감시자를 재기동해야 하는데, 그러면 갓 시작한 run 4340 을 끝내야 한다. chainwatch 는 이미 5분마다
heartbeat 를 읽으므로 거기서 본다. **DB 를 못 읽으면 `rotate` 로 낸다** — 전문가 11명에게
오보를 보내느니 책임자에게만 가는 쪽이 싸다. 본문에 그 사유를 적는다.

**★ 시험이 잡은 것** — 부팅 실패로 warmup 도 못 넘긴 런은 heartbeat 에 잠깐만 보여 `last_run` 에
안 잡힌다. 그 뒤 새 런이 뜨면 "이전 정상 런 → 새 런, 간격 짧음" 으로 읽혀 `rotate` 가 된다.
그래서 **사이에 런 번호가 있는지 DB 로 센다.** 오늘 새벽 4334 → (4335~4339 실패) → 4340 이
정확히 그 모양이다.

**Claude 세션이 살아 있을 때는 한 겹 더** — 이 세션의 모니터가 재시작·FATAL·LIBUSB 를 잡으면
상황을 파악해 같은 규칙으로 메일을 쓴다(자동 메일의 본문은 진단 표이고, 세션 메일은 원인·조치·
남은 것까지 문장으로). 새 세션도 같은 규칙을 따를 것 — §8 에 적었다.


#### 11.171 ★★ 복구 순서 실측 — NOTICE 설정 → usbreset ×2 → 확인 런 → 감시자 (15:31 ~ 15:47)

사용자가 보드 크레이트 전원을 올렸고(§11.169 의 처방), 올라오는 것을 보고 §11.119 의
순서를 그대로 밟았다. **하드웨어를 건드린 것은 사용자 지시("전원이 올라오면 자동으로
재개") 아래에서다.**

```
15:30:48  TCB (dev 15) → 15:31:19 NKFADC500 (dev 16) → 15:31:33 M64ADC (dev 17)   USB 재열거, 디스크립터 정상
15:37:53  src/NOTICE_CODE_RUN.sh        rc=0, 7초. pedestal 3691~3720 (§11.119 의 정상 범위)
15:38:18  src/usbreset (1회)            보드 3개 리셋
15:38:22  확인 런 #1 (--no-db 999999)   exit 0 · LIBUSB 0 · 676 Hz   ★ 그런데 TCB 로그에 Fail to align DRAM(0..7) 8/8
15:42:29  src/usbreset (2회)            §11.130 의 처방
15:42:32  확인 런 #2                    exit 0 · LIBUSB 0 · 706 Hz · DRAM 8/8 정렬 (delay 5,4,4,4,3,3,3,3 = run 4334 와 같다)
15:46:48  감시자 재기동 (tmux daq:1.2)  run 4340 · Running · 712 Hz · LIBUSB 0 · DRAM 8/8
15:47     daq-alarm.sh --silence        05:22 부터 울리던 recovery_failed 알람 종료
```

**★ DRAM 정렬 실패는 이번에도 두 번째 usbreset 으로 풀렸다** — §11.130 과 정확히 같은
모양이고, 이제 두 번 재현됐다. **전원 재투입 뒤 첫 usbreset 은 DRAM 을 못 맞춘다고
보고, 확인 런의 TCB 로그에서 `is aligned` 8줄을 반드시 셀 것.** §11.130 과 다른 점 하나 :
그때는 DRAM 실패가 0 events 였는데 이번엔 676 Hz 로 데이터가 나왔다. 즉 **계수가 나온다고
DRAM 이 맞은 것이 아니다.** 로그를 세지 않으면 정렬 안 된 채로 24시간 런이 돈다.

확인 런 #1 과 정상 런 4334 의 TCB 로그를 타임스탬프를 지우고 통째로 diff 했다(§11.130 방식).
차이는 **DRAM 8줄 · SADCT THR(§11.168 의 의도한 변경) · `ch1 calibration delay 0→1`** 뿐이다.
FADC THR 은 같다.

**★ 계수율이 평소보다 25 % 낮다 — 원인은 아직 모른다.**

```
run 4330~4334   952~958 Hz (DB nfadc/tfadc)
확인 런 #1/#2   676 / 706 Hz   (3분 안에서 655→675, 702→705 로 조금씩 오른다)
run 4340        712 Hz (첫 1분)
```

후보 둘. ① SADC 문턱을 MIP/2 로 내린 첫 적용이 이 런이다(§11.168) — 트리거에 veto 가
들어가 있으면 살아난 패널만큼 기록 계수가 준다. ② 전원 작업 때 HV 도 내렸다 올렸으면
이득이 아직 오르는 중이다(시트의 `Time after HV ON` 이 그 열이다). 확인 런 안에서 계수가
오르는 모양은 ② 쪽이지만 폭이 작아 단정 못 한다. **`/Data_ssd/LOG/veto-check-4340.sh`**
(4335 용을 4340 으로 바꿔 띄웠다. 4335 는 데이터가 없어 영영 기다릴 것이었다)가 PRD 12개가
생기면 S_THR 과 패널 반응을 `/Data_ssd/LOG/veto-check-4340.log` 에 남긴다. **그것과 하루
뒤 계수율을 같이 볼 것.** chainwatch 문턱(400 Hz) 위라 알림은 나지 않는다.

**★ 원인 확정 (16:3x) — 새 SADC 문턱이다. HV 가 아니다.** `veto-check-4340.log`(서브런 10 하나) :

```
               4332    4333    4340
FADC 계수 Hz   187.8   190.1   185.2    <- 그대로
veto 계수 Hz   749.2   736.6   519.0    <- -230 Hz  = DAQ 총 계수 감소분(952 -> 712, -240)
패널 반응 %    0: 14.1->5.8   8: 11.5->2.1   11: 6.4->0.09 (죽음)   5: 0.05->2.5   12: 0.04->13.7 (회생)
               4·6·7·9·10·13·14 는 문턱을 내렸는데도 0.2 % 이하 -> 문턱이 아니라 케이블·PMT·HV
```

MIP/2 가 ch1·ch17·ch22·ch23(100 -> 180~220)에는 실제 신호보다 높다 — 그 PMT 들은 이득이 낮다.
살아난 두 패널(5·12)보다 줄어든 세 패널(0·8·11)의 몫이 커서 veto 총 계수가 30 % 줄었다.
**제안 : 그 네 채널은 100 으로 되돌리고, 죽은 일곱 패널은 현장에서 케이블·HV 를 볼 것.**
책임자에게 메일로 보냈다(16:3x). 서브런 100·600 이 생기면 `veto-history.sh 4340 4340` 을 다시 돌려 확인할 것.

**감시자 기동 명령** (daq-tmux.sh 가 만드는 것과 같다. notify/recover 는 params 에 있다)

```bash
install/bin/rcsupervisor --params '<저장소>/config/rcsupervisor.params' -- --desc '<rundesc.txt 첫 줄>'
```

정리 : `/Data_ssd/RAW/999999` 삭제. 확인 런 로그는 `/Data_ssd/LOG/{TCB,FADCDAQ,SADCDAQ}_999999{,.try1}.log`
와 `confirm-run-999999-*.log` 에 남겼다. DB 의 4335~4339 는 §11.169 그대로(`boot failed`).

### 2026-09-09 (오후) — 저장소 서버 외장하드 백업 1회차를 마쳤다 : 하드 8장, 사고 0

#### 11.170 ★★ 외장하드 백업 1회차 종료 — 하드 8장 · 런 3개 완료 + 2개 일부 · 실패 0 (09-03 ~ 09-09 13:08)

사용자 통보 (09-09 13:4x) : "스토리지 백업 작업을 마쳤다." 상태를 실측해 남긴다.
**전부 읽기 전용이었다** — `ssh store` 의 `backup_log.txt` · `code9.log` · `parts_index.txt` ·
`dmesg` · `lsblk` · `udevadm`, 이 PC 의 `/scratch/MAILQ/sent` 메일 15통, `/scratch/RAW` 목록.
코드는 한 줄도 손대지 않았다.

**어떻게 끝났나**

```
09-09 13:08:35   종료 code=3 : 하드를 다 썼습니다. 교체가 필요합니다 (런 1681 개 남음)
                 /backup_hdd 1.8T 중 여유 2.0G (100%) · /backup_hdd_2 여유 2.1G (100%)   ← df, 09-09 13:4x
이번 세션        09-08 17:07 → 09-09 13:08 = 20시간 0분.  옮김 2 · 나눠담음 2 · 3.39 TB · 건너뜀 0 · 실패 0
프로세스         없음 (ps).  .backup.lock 은 flock 용 빈 파일이라 남아 있는 것이 정상
메일             15통 전부 발송. 대기 0 · 보내는중 0 · 실패 0.  마지막 통은 큐에 든 지 1분 29초 만에 나갔다
                 (13:08:35 큐 -> 13:10:04 발송).  큐 = DAQ PC cron 5분 (§11.144) 이 설계대로 돌았다
배포본           store:/home/frontend/data_backup_simple_code9.sh 의 md5 가 저장소 scripts/storage-backup.sh 와 같다
                 (fcaf8f91…).  code10 은 영문판(§11.152), code8 은 되돌릴 자리
```

**하드 8장 — 무엇이 어디에 있나.** `parts_index.txt`(나눠 담은 조각) + `backup_log.txt`
(full 전송) + 메일의 하드 블록을 모은 것이다. 순서는 채운 순서.

| | UUID | 채운 때 | 담긴 것 (개수 · 바이트는 parts_index) |
|---|---|---|---|
| A | `e39bd49a-048e-4d7e-adab-e4bdf37d902f` | 09-03 02:16 → 12:12 | 002443 : 8,696 개 · 1.866 TB (FADC .00000 부터) |
| B | `09387574-057f-4e82-9a54-5de598765876` | 09-03 12:12 → 22:09 | 002443 : 8,061 개 · 1.866 TB |
| C | `937a91bc-04f9-423f-ac3c-a90f8f617fab` | 09-04 00:16 → 09-05 02:29 | 002443 : 12,683 + 2,168 + 1,213 + 2 = 16,066 개 · 1.195 TB (색인 합). 하드는 1.70 T 찼다 — 차이는 09-04 00:16 의 rc=24 세션(§11.151, Merged 제외 전)이 남긴 잔재로 보인다. **확인 못 함** (하드가 뽑혀 있다) |
| D | `27fe8b47-7fbc-4821-9c29-65d9b4b94a9c` | 09-05 02:29 → 12:25 | 002443 **마지막 조각** (full, 09:32 완료·서버에서 제거) + 002444 : 2,929 개 · 542.0 GB |
| E | `0b455e98-3534-4988-8069-4fe1cf6a52f4` | 09-06 16:37 → 09-07 02:34 | 002444 : 14,258 개 · 1.866 TB |
| F | `a7bb5f16-56c4-494d-beec-9bcdf6abadbe` | 09-07 02:34 → 12:34 | 002444 **마지막 조각** (full, 4,026 개) + 002447 : 4,050 + 1,485 = 5,535 개 · 1.787 TB |
| G | `75a4957f-394a-46c3-b1a2-aae5ed1af116` | 09-08 17:08 → 09-09 03:09 | 002447 **마지막 조각** (full, 22:20 완료·서버에서 제거) + 002451 : 3,086 개 · 895.5 GB. **시리얼 ZK206APL** · 아직 `/backup_hdd` 에 마운트돼 있다 (sdb1) |
| H | `5c136765-505c-42cd-bc21-b6a3363b0c42` | 09-09 03:09 → 13:08 | 002451 **마지막 조각** (full, 07:17 완료·서버에서 제거) + 002452 : 4,066 개 · 1.095 TB. **시리얼 ZK2060CP** · 아직 `/backup_hdd_2` 에 마운트돼 있다 (sdc1) |

여덟 장 모두 메일 기준 `용량 1.79 TB · 사용 1.70 TB · 채움률 94 %`.
**★ 메일과 기동 화면의 'TB' 는 2^40 단위다** — 1.70 T = 1.866 × 10^12 바이트 (parts_index 의 A 와 같다).
색인된 조각만 62,697 개 · 11.11 TB(10^12) 이고, **색인에 없는 full 조각이 넷** 있다 (D·F·G·H 의 앞부분).

**★ full 로 옮긴 조각은 `parts_index.txt` 에 안 남는다.** 그 런의 마지막 조각이 어느 하드에
갔는지는 `backup_log.txt` 의 `전송 시작 (full) -> …` 줄과 뒤이은 `완료 및 서버에서 제거됨` 으로만
알 수 있다. 위 표가 그것을 모아 둔 것이므로 **런을 복원할 때는 이 표부터 볼 것.** 색인에 full 도
남기는 것은 백로그 (§6).

**서버에 남은 것**

```
/data (= 이 PC 의 /scratch)   140 T 중 72 T 사용 · 61 T 여유          (09-07 58 T)
/data/RAW                     런 1,681 개 (스크립트 셈)
002443 · 002447 · 002451      서버에서 사라졌다 = 완료
002444                        Merged 3,445 개만 남았다.  백업 대상이 아니다(§11.152 A) — dataflow M단계가 지운다
002452                        4,066 / 5,894 개 옮김.  남은 1,828 = SADC 1,468 + PRD 360 (실측)   ← 다음 하드는 여기서 시작한다
```

**이 회차가 실측으로 닫은 것 (§11.146 의 시험이 실서버에서 그대로 재현됐다)**

- **하드가 차서 다음 하드로 넘어가는 순간 — 4번** (09-03 12:12 · 09-05 02:29 · 09-07 02:34 · 09-09 03:09). 매번 메일 1통.
  §11.142 와 기록 페이지가 "아직 못 봤다" 로 남겨 둔 바로 그 자리다
- 하드 소진 → `code=3` + 메일 — 4번. 첫 하드가 이미 가득 → 다음 하드도 가득 → `code=1` — 1번 (09-05 12:42)
- 09-05 이후 전송 실패 0건 (`backup_log.txt` 에 FAIL 없음). 유일한 실패는 09-04 rc=24 (§11.151, 내가 낸 것)
- **`--bwlimit 50M` 에서 전송 중 하드가 떨어진 일이 없다** — 4세션 약 70시간, 8장. §11.124 가 "50M 이 안전한지는
  아직 모른다" 로 비워 둔 자리를 채운다. ★ 다만 아래 21:15 사건은 별개다 (전송 중이 아니었다)
- 한 장에 약 10시간 (9h55m ~ 10h00m, 50 MB/s 상한 그대로)

**★★ 09-07 21:15 — 하드 E·F 가 마운트된 채 독에서 떨어졌다 (백업이 돌지 않을 때)**

```
dmesg (store)
[09-07 21:15:12] usb 2-2: USB disconnect, device number 8            ← 2베이 독 전체가 한 USB 장치다
[09-07 21:15:12] device offline error, dev sdb, sector 0 / 2856 / 1950615552  op WRITE
[09-07 21:15:12] Aborting journal on device sdb1-8.                  ← 하드 E (0b455e98)
[09-07 21:15:13] device offline error, dev sdc, sector 1951555480 / 1950615552  op WRITE
[09-07 21:15:13] Aborting journal on device sdc1-8.                  ← 하드 F (a7bb5f16)
[09-07 21:16:54] [sdd] [sde] Attached SCSI disk     ← 새 SCSI 호스트 18 로 다시 붙음
[09-07 23:05:21] USB disconnect 9  → 23:06 attach
[09-08 00:16:43] USB disconnect 10 → 00:22 attach
[09-08 01:54:49] USB disconnect 11
[09-08 14:49:12] [sdb] [sdc] Attached → 14:51 mounted 75a4957f (G) · 5c136765 (H)
```

그 세션은 12:34 에 `code=3` 으로 끝나 있었고 다음 세션은 09-08 17:07 이다. 즉 **전송 중 이탈이
아니라, 마운트된 채 뽑혔거나 유휴 중에 떨어진 것**이다. `Aborting journal` 이 두 하드 모두에 찍혔으므로
그 순간 둘 다 마운트돼 있었다. 자료 자체는 12:34 이전에 개수·바이트 대조를 통과하고 나서 9시간
동안 아무것도 쓰지 않았으므로 내용이 상했을 가능성은 낮다 — **그러나 저널이 끊긴 ext4 라
E·F 는 다시 꽂을 때 `e2fsck -f` 를 먼저 할 것** (§11.123 의 1번과 같다). 뒤이은 disconnect 세 번
(23:05 · 00:16 · 01:54) 사이에는 `mounted filesystem` 이 한 줄도 없다 — G·H 를 준비하는 과정으로
보이나 **확인 못 함.** 앞선 두 번의 교체(09-03 22:14 · 09-06 16:16)에는 journal abort 가 없다.

**★ 뽑기 전에 `sudo umount /backup_hdd /backup_hdd_2`.** 지금 G·H 도 마운트된 채다(`findmnt`, rw).
독은 두 하드가 한 USB 장치라 **한쪽을 뽑아도 둘 다 떨어진다.**

**★ 메일의 '시리얼' 은 하드의 시리얼이 아니다.**

```
메일        시리얼 : RANDOM__6A98189F0726           ← lsblk -dno SERIAL.  USB 브리지가 지어낸 값이다 (접두어 그대로)
udevadm     ID_SERIAL_SHORT=ZK206APL  (sdb, G)        ← Seagate 가 새긴 시리얼
            ID_SERIAL_SHORT=ZK2060CP  (sdc, H)
```

`storage-backup.sh:224` 가 `lsblk -dno SERIAL` 을 쓴다. A~F 의 진짜 시리얼은 뽑혀 있어 지금은 알 수
없다. **라벨은 UUID 로 붙일 것** — 자료를 지우지 않는 한 UUID 는 바뀌지 않는다(§11.142 의 "포맷하면
바뀐다" 는 그 뜻이다). G·H 에는 위 시리얼을 병기할 수 있다. 스크립트를 udevadm 으로 고치는 것은
백로그에 올렸다 (§6) — 이 세션은 §8 대로 기록만 남겼다.

**이어가려면** — 새 하드 두 장을 `/backup_hdd` · `/backup_hdd_2` 에 마운트 → `sudo chown frontend:frontend`
(§11.148) → `ssh store` 에서 `data_backup_simple_code9.sh --dry-run` 으로 계획 확인 → 같은 명령.
002452 의 남은 1,828 개부터 이어진다. **산술 (실측 아님)** : 한 장 1.87 TB(10^12) · 약 10시간이므로
남은 72 T 는 Merged 를 빼도 30장 · 300시간을 넘는다.

### 2026-09-08 (밤) — 배경 레시피 v2 : 논문 정의로 다시 세우고, 2차 프로덕션(DST)을 스키마 2 로

사용자 지시 : "있는 코드를 맹신하지 말고 논문(RENE PTEP 2025 · NEOS 박사논문 2편 ·
NEOS PRL)에서 IBD·accidental·fast-n·Li/He·기타 배경의 정의를 이해한 뒤 RENE 트리에
맞는 선택 기준을 세우고, 필요하면 2차 프로덕션을 바꿔라. 런별로 누적 모니터링."
**세션이 한 번 끊겨(단축키) 이어받았다.** 앞 세션이 오전에 만든 5단계
(§11.154~11.160)는 그대로 두고, "★예비" 로 남겨 둔 두 레시피를 다시 세웠다.
설계 `docs/superpowers/specs/2026-09-08-background-recipes-v2-design.md` (work-web).

#### 11.161 ★★ 논문에서 읽은 정의 — 그리고 실측이 가른 것 셋

논문 4편의 전문을 확보했다(구글 드라이브 텍스트 추출이 잘려 있어 PDF 를 받아
`pdftotext` 로 풀었다. **드라이브 링크 두 개의 이름표가 서로 바뀌어 있었다** —
`1ycXf…` 가 김진유(NEOS-II 2022), `1No4_…` 가 고영주(NEOS-I 2017)).

```
NEOS-I  (고영주 §4.3)   prompt 1-10 · delayed n-Gd 4-10 · dt 1-30 µs(τ≈7) · veto 150 µs ·
                        multiplicity [tp-30, tp+150] · fast-n 은 PSD(p_psd = (r-m_γ)/σ_γ, 3.5σ 기각)
NEOS-II (김진유 §5)     delayed 4→3.96 MeV 시간변화 · PSD 컷 = 중성자 56 % 기각/γ 99 % 수용,
                        보정 표본 = 뮤온 뒤 1-50 µs 의 single · multiplicity 45 µs 전/150 µs 후
NEOS PRL 118 121802     accidental 은 time-delayed coincidence(7±1/일), PSD 가 off 배경의 73 % 제거
Daya Bay 1402.6876      fast-n = prompt 12-100 MeV 사이드밴드 0차·1차 외삽 평균.
                        ⁹Li/⁸He = dt-since-last-muon 을 Eq.2 로 적합 :
                        N_LiHe[R λ_Li e^{-λ_Li t} + (1-R) λ_He e^{-λ_He t}] + N_unc R_μ e^{-R_μ t}
RENE PTEP 2025 093C03   accidental = R₁·R₂·T (< IBD 의 1 %) · PSD 가 핵심이라 EJ-309 10 % 첨가 ·
                        n-Gd 6-10 MeV. ⁹Li 는 시뮬레이션뿐
```

**실측 (읽기 전용) 셋이 v1 레시피가 왜 틀렸는지를 갈랐다.**

```
① PSD 분리력  AmBe run 4221 sub 100-104, 꼬리비율(피크+40 ns 이후/전체)
      n-Gd 포획이 뒤따르는 prompt   0.316 ± 0.029    아닌 single  0.289 ± 0.043    FoM 0.53 (NEOS 2.8)
      run 4332 는 같은 양이 0.40 -> 파형이 런마다 다르다 = 런 품질 지표로는 쓸 수 있다
② 포화        run 4332 : NPE 1500-3000 의 2.8 %, 3000-5000 의 12 %, **7265 이상의 93 %** 가 포화
      -> v1 fast-n 사이드밴드(12 MeV 이상)는 clean single 만 세어 표본의 7 % 로 만든 값이었다
③ 뮤온 rate   run 4305 DST : target 뮤온 3.05 Hz, pe>3000 1.33 Hz(1/R 0.75 s), pe>20000 0.63 Hz(1/R 1.6 s),
      pe>50000 은 0 (적분창 1 µs). v1 의 문턱 3000 은 1/R 이 τ_Li=0.257 s 와 축퇴 -> 후보의 56 % 흡수
```

#### 11.162 ★★ 무엇을 바꿨나 — DST 스키마 2 + 지표 schema 2

| | 무엇 | 왜 |
|---|---|---|
| DST | `T_Singles` 에 `psd` 열, **`T_Sat` 트리 신설**(포화라 버린 사건), `T_Info.schema=2` | 사이드밴드가 포화 사건을 세려면, PSD 통계를 내려면 파형에서만 나온다 |
| Li/He | Daya Bay Eq.2 그대로. **우발항 = R_μ e^{−R_μ t}, R_μ 는 데이터에서 고정**, 문턱 20000, Li 분율 고정 | v1 은 우발항이 상수였다 |
| Li/He 대조 | 같은 적합을 **다음** 샤워링 뮤온까지의 시간(시간 역방향)에 → `n_lihe_rev` | 물리 상관이 없으니 0 이어야 한다. 아니면 적합이 우발을 흡수한 것 |
| fast-n | 사이드밴드 = single ∪ `T_Sat`. 0차·1차 외삽 평균 + 1차 단독 + 포화 비율 | 포화 93 % |
| accidental | `n_acci_rp` = R_S1·R_S2·(dt_max−dt_min)·live 를 off-window 옆에 | 방법 자체의 교차검증 |
| 다중중성자 | `n_mult_rej` = multiplicity 가 걸러낸 쌍의 우발 초과분 | NEOS 'correlated bg' 지표 |
| PSD | `psd_mean`/`psd_rms`(1-3 MeV γ-band) · `n_ibd_psd_nlike`(mean+3σ 밖) | 분리력이 약해 추이용 |
| 뺀 것 | `fn_tag_s`/`n_fn_mutag` | fast-n 은 µs 단위인데 0.1 s 안 후보 수를 세고 있었다 = 순수 우발 |

**single 의 개수·순서·pe 는 손대지 않았다** — legacy 패리티 게이트가 그대로다.
`metrics_summary.tsv` 는 앞 18 열 자리를 지키고(웹·시트가 14/16/18 열을 읽는다)
19 열부터 새 열을 붙여 42 열, `# schema 2`.

**합성 DST 검증** (`tests/monitor-bg.test.sh` 12/12) — Poisson 뮤온(0.2 Hz) 위에
Li/He 500 을 심으면 **507.5 ± 26.2**, 역방향 **0.0 ± 3.9**. 포화 사이드밴드 40쌍
→ `n_fn_side=40`, `fn_sat_frac=1.00`. n-like psd 60 → 63 (3 은 3σ 꼬리 기대치).

#### 11.163 ★ 곁들여 잡은 것 — run 4324 가 웹 게이트를 영영 막고 있었다

원시 파일이 **전부** `badrun/` 으로 격리된 런은 FADC 가 0 이라 완결 판정(FADC==PRD,
FADC>0)을 영원히 못 넘고, 연속 규칙이라 그 뒤 런(4325~4333)까지 통째로 막는다.
`websummary.sh` 의 `run_complete` 에 "FADC 0 이고 badrun/ 이 있으면 완결" 을
더했다(badrun 이 없는 FADC 0 런 = 수집 전 자리는 여전히 막는다). 시험 [1b].

#### 11.168 ★ SADC 문턱을 MIP/2 로 바꿨다 (사용자 지시, 2026-09-09 05:14) — run 4335 부터 (4334 는 05:14 편집 전인 04:46 에 떴다)

`/home/frontend/ConfigFiles/DataTaking_IBD_sykim_2026.config` 의 SADCT `THR` 줄을 바꿨다.
옛 줄은 주석으로 남겼고 백업은 같은 자리 `.bak-20260909`.

```
옛  180 100 100 150 130 170 180 220 100 1000 500 440 100 900 1000 130 200 100 230 100 250 100 100 100 650 600 420 150 300 600   # 50%
새  180 180 150 150 150 150 200 200 230  300 220 180 250 280  280 300 220 220 200 200 300 300 200 200 150 150 280 280 200 180   # MIP/2
```

근거 : run 4222(전 채널 100)에서 **짝 PMT 동시 + FADC 두 채널 트리거(관통 뮤온)** 사건의
채널별 S_ADC 중앙값(MIP)의 약 절반. 100~300 ADC 에는 전 채널이 함께 켜지는 **5 kHz 공통
잡음**이 있어 150 아래로는 내리지 않았다. 통계가 채널당 100~170 개라 거칠다 — 정확히 하려면
전 채널 100 으로 10 분 시험 런을 받아 다시 잰다.

기대 : 패널 4·5·6·7·12·13·14 가 살아난다(문턱이 MIP 위였다). veto 계수율이 740 Hz 에서
1 kHz 넘게 오를 수 있고 그만큼 after-muon 데드타임(150 µs × rate)이 11 → 15 % 대로 는다.
패널 9·10(ch18~21)은 문턱과 무관하게 무반응이라 케이블·PMT 확인 대상.

**확인** : `/Data_ssd/LOG/veto-check-4335.sh` 가 run 4335 의 PRD 12 개가 생기면
`veto-history.sh 4335 4335` 를 돌려 `/Data_ssd/LOG/veto-check-4335.log` 에 S_THR 과 패널
반응을 남긴다. 적용은 rcterm 이 런 시작 때 파일을 복사하므로 **다음 로테이션(09-10 04:46)**.

#### 11.169 ★★ 감시자 재기동 직후 FADC 보드가 USB 에서 떨어졌다 — 문턱 탓이 아니다 (2026-09-09 05:18~05:27)

사용자 지시로 새 THR 을 바로 적용하려고 감시자를 세웠다 올렸다. **run 4334 는 정상
마감**됐다(`kill -TERM` 한 번, exit 0, DB 에 stime·etime·nfadc 1,803,772 기록).
그런데 **다음 다섯 런이 연속 실패**했고 감시자가 포기했다.

```
05:18:10  run 4334 ENDRUN 의 마지막 읽기    FADC  USB3Read LIBUSB_ERROR_TIMEOUT [sid=3]   ← 4332·4333 엔 없다
05:18:45  run 4335 trigger started 직후     FADC  USB3Read LIBUSB_ERROR_IO      [sid=3]   → exit 2
05:19~22  run 4336·4337·4338·4339          FADC  CupFADCT::Open: open falied, check connection and power
05:22:20  usb-recover.sh → 1 (not-usb)    감시자 FATAL. 알람 + 전문가 11명에게 recovery_failed 메일
05:24:57  src/usbreset (손으로)            FADC 만 device descriptor read error -110 반복
05:26:24  usb 2-1.4 USB disconnect        lsusb 에서 NKFADC500 이 사라짐. TCB·M64ADC 는 그대로
```

**★ 문턱 변경과 무관하다.** 새 THR 은 SADC(veto) 쪽이고, 죽은 것은 FADC 보드의 USB
링크다. 그리고 첫 오류(05:18:10)는 **새 config 가 한 번도 적용되기 전**, 4334 를
마감하는 읽기에서 났다. 4335 의 TCB 로그는 SADCT THR 이 새 값(`180 180 150 …`)으로
정상 설정되고 `trigger started` 까지 간 뒤 FADC 읽기에서 죽었다.

**§11.119 와 같은 계열이고 답도 같다 — 보드 크레이트 전원 재투입.** usbreset 뒤에도
커널이 descriptor 를 못 읽는다(`error -110` → `device not accepting address, error -71`).
USB 링크가 아니라 보드 안이 멈춘 것이다.

**★ `usb-recover.sh` 가 또 못 잡았다 (§11.120 에 이어 두 번째). 구멍이 둘 더 있다.**

```
① 60분 안의 로그만 보는데 /Data_ssd/LOG 만 본다.  postrun 의 logrotate 가 4335~4338 을
   /scratch/DAQ_LOG/RAW_log/ 로 이미 옮겨 놓아 LIBUSB_ERROR_IO 줄이 시야 밖이었다
② 남아 있던 4339 의 'CupFADCT::Open: open falied, check connection and power' 는 패턴에 없다
```

**사람이 할 것 (현장)** — §11.119 의 순서 그대로

```
1  보드 크레이트 전원 OFF → 10초 이상 → ON.  lsusb | grep Anchor 로 셋 다 보이는지
2  src/NOTICE_CODE_RUN.sh        전원을 내리면 트리거 설정이 날아간다. 안 하면 23,000 Hz (§11.119)
3  src/usbreset  →  확인 런    rcterm --params config/rcterm.params --no-db --run 999999 --max-runs 1 --run-length 0.05 --quiet
                                합격 : exit 0 · 약 1000 Hz · TCB/FADC/SADC 로그에 LIBUSB 0건
                                ★ 이 확인 런이 새 THR 의 첫 적용이기도 하다 (veto 계수율을 같이 본다)
4  감시자 재기동                tmux pane daq:1.2 에서 (명령은 rcsupervisor.log 의 launch 줄 그대로)
5  scripts/daq-alarm.sh --silence
```

DB : 4335~4339 는 `onlbit=0 · boot failed`. 4335 만 원시 파일 2개(서브런 0, 사실상 빈 것)가 남아
있어 `badrun.sh --scan --run 4335` 대상이다.

#### 11.167 ★★ 문턱값 이력과 VETO 패널 추이 — "08-26 에 문턱을 낮췄는데 뮤온이 줄었다"

사용자 질문에 PRD 의 `S_THR`/`F_THR` 와 설정 파일 4,213 개를 대조했다(`tools/psd/veto-history.sh`,
README §6). 요점 :

```
★ 데이터에 기록된 SADC 문턱은 run 4237(06-14) 부터 4333 까지 한 번도 안 바뀌었다 — 08-26 전후도 같다.
  활성 설정 /home/frontend/ConfigFiles/DataTaking_IBD_sykim_2026.config (06-14 20:57 수정) 의 '# 50%' 줄.
  900~1000 은 ch 9·13·14, 500~650 은 ch 10·24·25·29. 4 월 'new ch setting'(1992·1762·1963…)의 절반이다.
★ rcterm 은 그 파일을 복사해 DAQ 에 넘기고 DAQ 가 CONFIGRUN 때 보드에 쓴다. NOTICE 스크립트로
  보드에 직접 넣은 문턱은 그때 덮어써진다 — 08-26 에 낮춘 문턱이 데이터에 없는 이유.
★ 패널 15 개 중 6 개(0·1·2·3·8·11)만 반응. 4·5·6·7·12·13·14 는 PMT 한쪽 문턱이 500~1000 이라
  AND 가 안 되고, 9·10 은 문턱이 낮은데도 0.3 % 이하 — 케이블/PMT 확인 대상.
★ 패널 1 : 08-26 직후 한 런(4313) 28.3 % 로 내렸다 되돌아왔고(30.5 %), **09-01 HV 사고·재기동
  뒤 27.4 % 로 내려가 그 뒤 하루 ~1 % 씩 줄어 26.5 %**. 두 PMT(ch2·ch3)가 함께 움직인다 =
  문턱이 아니라 이득/HV/광결합. veto 전체 800 → 737 Hz 도 같은 모양. FADC 쪽은 181→188 Hz.
★ §11.166 의 fast-n 4 배는 이것으로 설명되지 않는다(4314~4318 에서 패널 1 이 되돌아왔는데도
  높은 채). 포화 single 율·target 뮤온율 불변. 사이드밴드 쌍만 늘었다 — 원인 미상으로 남긴다.
```

#### 11.166 ★★ 지표를 40개 런에 채우자 보인 것 — 08-26 재기동 뒤 fast-n 지표가 4배, 그리고 veto 패널

DST 일괄 생성(40 런, 03:59 완료)과 지표 계산이 끝났다. `metrics_summary.tsv` 80 행,
DST 출처 웹 표 `/scratch/RunSummary/web/summary_dst.html`(53 행) + 배경 추이 6장.
legacy 페어링(`ibd-summary.sh`, 웹의 정식 출처)은 PRD 를 다시 읽어 아직 도는 중이다.

```
n-Gd, 24h 런        4292~4306                   4313~4332 (08-26 보드 전원 재투입 뒤)
fast-n 사이드밴드    19~27 쌍 (6~8 /일)           85~137 쌍 (24~39 /일)     ★ 4 배
IBD / acci           66~94 / 16~30                70~106 / 19~32            변화 없음
mult_rej             480~560 /일                  490~570 /일               변화 없음
Li/He                전부 0 과 일치 (상한 5~10/일)  같음
veto 뮤온 rate       ~795 Hz                       775 → 745 Hz (-6 %)
PSD γ-band           0.395                         0.400                     느리게 오름
```

**단서 — veto 패널.** SADC 30 채널 중 **패널 15개 가운데 6개만 반응한다** (0·1·2·3·8·11,
서브런당 3.5~31 %). 나머지 9개는 0.5 % 미만이다(그 채널들은 문턱이 900~1000 으로
높게 잡혀 있다 — 일부러 죽여 둔 것인지 고장인지는 현장 확인이 필요하다). 그리고
**패널 1 이 08-26 뒤 31 % → 27.5 % 로 떨어졌다**(패널 0 은 12.8 → 14.6 으로 올랐다).
veto 가 98 % 에서 92 % 로만 떨어져도 새는 뮤온이 4 배가 된다 — 12 MeV 이상 prompt 뒤에
n-Gd 포획이 따르는 쌍(= 사이드밴드)이 바로 그 '새는 뮤온 + 파쇄 중성자' 모양이다.
IBD 창(1.2-12 MeV)의 후보 수는 변하지 않았으므로 당장의 물리에 영향은 작지만,
**보드 전원을 내렸다 올리면 veto 패널의 반응이 바뀔 수 있다**는 것은 기록해야 한다.
FADC 문턱·SADC 문턱·rundesc 는 4307 과 4313 이 같다(실측).

#### 11.165 ★★ PSD 기준 — 중성자 선원 런으로 세웠다 (2026-09-09, `tools/psd/`)

사용자 지시 : AmBe(2790~2852) · Cf252(2856~2915) 선원을 굴뚝 위 0 mm 부터 5 cm 씩
800 mm 까지 내리며 받은 데이터로 중성자 파형 레퍼런스를 만들어 PSD 기준을 세울 것.
상세와 표는 `tools/psd/README.md`. 요점만 :

```
★ 그 선원 런에는 Gd 가 없었다   n-Gd 창 상관 쌍 ~30 / n-H 창(2.2 MeV, τ≈200 µs) 수천~수만
★ Cf252 는 참조가 못 된다         분열 γ 가 prompt 를 지배. corr 대 γ FoM 0.00-0.04
★ AmBe 는 된다                     4.44 γ 없는 가지의 순수 recoil prompt 가 corr 의 50-80 %
분리력(Gd 없는 런)                 순수 recoil 템플릿 대 γ  FoM ≈ 0.9
★ Gd-LS 레퍼런스 런 (사용자 지정)   AmBe 3956~3961 · 4221~4224 / Cf252 3963~3974 · 4230~4234
   n-Gd 창 태그 on/off 15:1 · γ 참조 = 같은 런의 n-H 2.2 MeV 포획 γ (에너지 일치)
   tail30(60 ns)  FoM 1.29 (1.2-2 MeV) · 1.15-1.21 (2-3) · 1.0 (0.6-1.2)   [NEOS 2.8]
   γ 99 % 수용에서 recoil 기각 : 0.6-1.2 MeV 62 % · 1.2-2 MeV 44 % · 2-3 MeV 23 % · 3-4.5 MeV 4 %
   (NEOS-II 는 56 %). Cf252 는 Gd-LS 에서도 참조가 못 된다(f_N 0.1-0.5)
위치 의존                           2.2 MeV 봉우리 +3 % (100→550 mm, 2026-04) · 파형 mt 는 무관
```

**세운 기준** : `p_psd(E) = (psd − m_γ(E)) / σ_γ(E)`, m_γ·σ_γ 는 그 런의 clean single 을
에너지 밴드로 나눠 잰 값(NEOS §4.3.2.2). `BuildMetrics.C` 의 `n_ibd_psd_nlike` 를 이
정의로 바꿨다. 모니터링에서는 추이 지표로 쓰고, 분석 컷으로 쓸지는 위 효율(에너지별)을
넣어 분석팀이 정한다. **꼬리 시작은 60-80 ns 가 40 ns 보다 조금 낫다** — 지금 DST 는
40 ns 이고(스키마 2 일괄과의 일관성), 다음 재생성 때 60 ns 로 바꾸는 것이 맞다.
Fisher 5 변수 결합은 혼합 표본에서 가중치가 런마다 요동해 단일 변수보다 낫지 않았다.

**IBD 중성자(20 keV)는 파형이 γ 다** — recoil 빛이 문턱 아래라 delayed 는 포획 γ 뿐.
PSD 가 가르는 것은 fast-n 배경의 prompt(MeV 중성자의 recoil, 열화 산란이 수십 ns 에
걸쳐 빛을 낸다)이고, 선원 중성자의 prompt recoil 이 그 레퍼런스다. 사용자의 직관과 맞는다.

**도구** `tools/psd/{PsdScan.C, PsdAnalyze.C, PsdSummary.C, psd-scan.sh, psd-source-scan.sh,
source-runs.tsv}`. 산출물 `/scratch/RunSummary/psd/` (재생 가능, 약 20 분).

#### 11.164 ★ 실데이터 — run 4305 를 스키마 2 로 다시 만들고 v2 로 계산했다

```
DST 재생성   1440 서브런 2,063 s (/scratch, 후처리·백업과 동시. 서브런당 1.4 s)
             singles 7,601,557 (스키마 1 과 **같은 수**) · sat 104,644 · muons 68,654,229
패리티      metrics.sh --verify : 공통 2 행, 불일치 0            <- legacy 와 여전히 같다
샤워링 뮤온  pe > 20000 : 54,030 개, R_μ 0.625 Hz, 1/R 1.60 s (τ_Li 0.257 s 의 6 배)

              n-Gd                                  n-H
IBD / acci    82 / 17  (rate-곱 44.7, multiplicity 전)  62,601 / 58,894 (rate-곱 71,706 대 off-window 69,611)
mult_rej      557 (!)                                6,460
Li/He         0.0 ± 2.9  (역방향 0.0 ± 5.8)           4.7 ± 1,454  (역방향 0.0 ± 96)
fast-n        사이드밴드 27 쌍 -> 평평 외삽 7.7/일      1,602 쌍 -> 455/일
              sat_frac 1.00 (전부 포화) -> 1차 외삽은 0 으로 떨어져 **평평만 쓴다**
PSD γ-band    0.3992 ± 0.0585 (1-3 MeV single)       n-like 0 / 5
```

**읽는 법.**
- Li/He 는 0 과 맞는다 — 예상대로(이 크기·깊이에서 ~0.5/일). **상한**으로 읽는다.
  n-H 의 오차 1,454 는 후보 6만 개의 94 % 가 우발이라 그렇다. 역방향 대조가 둘 다 0.
- **fast-n 은 n-Gd 후보(우발 뺀 65/일)의 약 12 %** 다. NEOS 20 mwe 에서 얻은
  견적(~16/일)과 크기가 맞는다. 다만 사이드밴드가 **100 % 포화 사건**이라 에너지 축이
  잘려 있다 — 1차 외삽이 0 으로 떨어지는 이유이고, 그래서 `fn_sat_frac > 0.5` 면
  평평 외삽만 쓰도록 했다.
- **`mult_rej` 557 이 눈에 띈다.** on-time 650 쌍 중 568 이 multiplicity 에 걸리는데
  off-time 은 28 중 11 뿐이다 — 우발로는 설명되지 않는 **상관 다중 사건**(뮤온 유발
  중성자 다발)이 하루 550 쌍 규모로 있다는 뜻이다. NEOS 가 multiplicity 로 잡는
  바로 그 배경이고, 이 지표가 추이로 보인다.
- rate-곱 accidental 은 n-H 에서 off-window 와 3 % 안에서 맞고(71,706 대 69,611),
  n-Gd 에서는 1.6 배 크다(44.7 대 27.7) — 통계가 28 쌍뿐이라 그 차이는 ±5σ 안이다.
- PSD γ-band 0.399 ± 0.059 는 run 4332 의 0.40 과 같다(4221 은 0.29). 추이로 볼 값이다.

**DST 일괄 생성** — 완결 런 40 개(4280~4332, 4305 제외)를
`/Data_ssd/LOG/dstbuild-batch.sh` 로 3개 병렬·nice 15 로 돌리고 있다
(로그 `/Data_ssd/LOG/dstbuild-batch.log`, 런별 `dstbuild-<런>.log`). 24h 런 하나가
약 35 분, 전체 약 5 시간. 끝나면 `metrics.sh --list <전부> --verify` 로 지표를 채운다.


### 2026-09-08 — 런 서머리 웹 모니터링 5단계 구축 (Task 1~10, 구글사이트 발행까지)

`RENE-daq-rcterm/tools/monitor` 의 옛 3단계(run-summary → ibd-summary →
rate-trend, PRD 직독) 위에 **DST(2차 프로덕션) 기반 5단계**를 새로 지었다.
JSNS2 SCM 스타일 런당 1줄 표 + 항목별 추이 그림 + 구글사이트 자동 발행이
목표다(설계 `docs/superpowers/specs/2026-09-08-run-summary-web-design.md`,
계획 `docs/superpowers/plans/2026-09-08-run-summary-web.md` — 둘 다 이
저장소 안, `work-web` 클론). **별도 클론(`~/DAQ/work-web`)에서 SDD 로 10개
태스크를 디스패치·리뷰·수정해 만들었다(§8 대로 — 운영 디렉터리는
Task 10 의 두 실측 실행 전까지 무접촉이었고, 그 둘도 산출물이
`/scratch/RunSummary`·`/scratch/RAW/004281` 뿐이라 수집을 건드리지 않았다).**

#### 11.154 ★★ 파이프라인 — DST 를 끼워 PRD 재독 없이 레시피를 바꾼다

```
1단계(기존) run-summary.sh  PRD  -> run_summary.tsv        livetime·종류별 이벤트
2단계(신설) dst-build.sh    PRD  -> dst/DST_<런>.root       뮤온+클린싱글, ★재생 가능 캐시
3단계(신설) metrics.sh      DST  -> metrics_summary.tsv     IBD·acci·Li/He·fast-n(예비)
(과도기)    ibd-summary.sh  PRD  -> pair_summary.tsv        legacy, 교차검증 + 4단계 입력
4단계(개편) rate-trend.sh   pair_summary -> PNG 11종         효율보정 + 시간축 추이
5단계(신설) websummary.sh   전부 -> HTML+시트+드라이브       게이트 + 발행 오케스트레이션
```

**DST 를 만든 이유** — fast-n·Li/He 는 "직전 샤워링 뮤온까지 dt" 가 필요해
PRD 전체를 훑어야 한다. 레시피(문턱값)가 바뀔 때마다 그걸 다시 하면 12,722
서브런짜리 런 하나에 5시간이 든다. 뮤온 시각 + 클린싱글만 DST 에 뽑아 두면
그 뒤로는 초 단위다. **★ DST 는 Merged 와 같은 성격의 재생 가능 캐시다
(§11.149 의 결론과 동일) — 백업·dataflow 청소 대상이 아니다.** PRD 만 있으면
`dst-build.sh --force` 로 언제든 다시 만든다.

실측 비용 (첫 빌드, 캐시 미스) :

| 런 | DST 크기 | 서브런 | 소요 | 서브런당 | singles | muons |
|---|---|---|---|---|---|---|
| 4305 | 406 MB | 1,440 | 1,930.2 s | 1.34 s | 7,601,557 | 68,654,229 |
| 4237 | 3.5 GB | 12,722 | 18,170 s (5.05h) | 1.43 s | 69,360,981 | 610,833,552 |

캐시 자리는 legacy(`cache/singles/`)와 **분리**했다(`cache/`) — 합치면 legacy
캐시에 뮤온이 없어 dst-build 가 그걸 그대로 읽을 때 carry 가 이중 적용되는
함정이 있다(리뷰가 도달 가능성까지 확인 — 지금 코드 경로에서는 안 열리지만,
합치는 순간 다시 열린다).

#### 11.155 ★★ 전환 게이트 실측 — `metrics.sh --verify`, 기준 런 4305 + 4237

`metrics_summary.tsv`(DST 경로) 와 `pair_summary.tsv`(legacy) 의 공통
(run,tag) 행에서 `n_ibd`·`n_ibd_acci` 를 대조한다. `websummary.params` 의
`metrics_source` 를 `dst` 로 바꾸는 것은 **이 게이트가 반복 통과한 뒤 사람이
승인**해야 한다(지금은 `legacy` 로 잠겨 있다).

```
run 4305   [VERIFY] 공통 2 행, 불일치 0
           _nGd  n_ibd=82      n_ibd_acci=17       (DST·legacy 일치)
           _nH   n_ibd=62,601  n_ibd_acci=58,894   (DST·legacy 일치)

run 4237   metrics_summary.tsv 에는 있음(DST 경로, 아래) — pair_summary.tsv
           (legacy) 에는 없음. legacy 51시간짜리 페어링(ibd-summary.sh)이
           4237 을 아직 안 돌았기 때문 — README 가 이미 "급하지 않다"고
           못박아 둔 그 작업이다. ★ 그래서 --verify 의 공통 행은 지금도
           2행(4305)뿐이고, 그 2행의 불일치는 0.

           4237 자체 값 (DST 경로, metrics.sh --list 4237, DST 로드 83.5s) :
           _nGd  live 763,275.1s  n_ibd=854      n_ibd_acci=250
           _nH   live 763,275.1s  n_ibd=607,486  n_ibd_acci=555,257
```

**결론 — 대조된 행의 물리 불일치는 0 이지만, 4237 의 legacy 교차검증은 아직
못 했다(별개의 미완료 작업이지 이번에 생긴 결함이 아니다).** DST 값 자체
(4237)는 확보돼 있고, 같은 코드 경로가 4305 에서 이미 통과했다.
`metrics_source=dst` 전환은 여전히 사용자 승인 대기.

#### 11.156 ★예비 — Li/He·fast-n 은 이 사이트에서 레시피 한계가 실측으로 드러났다

샤워링 뮤온 평균 간격이 **0.75~0.79 s**(run 4305·4237 둘 다)로 Li/He 의
τ(⁹Li 257ms, ⁸He 172ms)와 축퇴돼 있다. 우발 후보의 dt 분포 자체가 뮤온
rate 로 정해지는 지수꼴이라, 적합이 그것을 통째로 Li/He 로 흡수한다.

```
run 4305 _nH   n_ibd=62,601   n_lihe=35,277(적합에 56% 흡수)   n_ibd_acci=58,894(94%가 우발)
```

**`n_lihe` 는 상한으로만 읽을 것** — 제대로 하려면 시간 역방향(off-time)
대조 표본이 필요하고, 그건 레시피 변경이라 이번 범위 밖이다. fast-n
사이드밴드도 clean single 을 만들 때 이미 포화 사건을 버려(`RenePrdSingles.h`
Step2 순서) 고에너지 쪽에 '포화 미만'만 남는 구조적 결손이 있다. 웹 표에는
`lihe_stat=="ok"`·`n_fn_side_scaled>=0` 일 때만 값이 채워지고 **'(예비)'**
가 붙는다. 분석팀 검증 전까지 물리로 읽지 말 것.

#### 11.157 발행 모듈 — 구글 시트/드라이브, dry-run 은 절대 네트워크에 안 닿는다

`publish_google.py` 가 시트(런당 1행 append-only) + 드라이브(PNG 11종을
같은 파일 ID 로 교체)를 맡는다.

**컨트롤러 판정 R6** — `--dry-run` 은 `--init` 과 결합돼도 자격증명을
찾지도 네트워크를 건드리지도 않는다(이 저장소의 dry-run 불변 약속, §11.148
이 메일 발송에서 고친 것과 같은 원칙 — dry-run 이 조합에 따라 예외적으로
바깥에 닿으면 그 약속이 깨진다).

**컨트롤러 판정 R7** — 시트는 append-only 유지. 시트의 현재 최댓값보다
낮은 런이 나중에(되메움) 와도 삽입하지 않고 그대로 끝에 붙이며 `[WARN]`
만 낸다 — GoodRuns 시트에서 실제로 겪은 되메움(§11.5 의 4208~4211)과 같은
성격이라, 단일 기록자 보장은 `websummary.sh` 의 `flock` 몫으로 남기고
삽입 로직은 단순하게 뒀다. 쓰기 전 백업 + 쓴 뒤 되대조, 다르면 `[FATAL]`.

**웹 표의 물리량 변환 — 컨트롤러 판정 R5.** MeV→NPE 컷 오버라이드는 계획이
처음 정한 선형 환산이 아니라 **분석 헤더 자신의 `MeVToNpe()`** 를 쓴다 —
창 상수를 만든 바로 그 함수라서(`S2_MIN_NPE = MeVToNpe(6)`), `s2_lo_mev = 6`
이 기본 창을 정확히 되살린다. 선형 변환을 그대로 썼으면 같은 12 MeV 가 창
정의(7,265 NPE)와 변환(6,106 NPE)에서 다른 값이 되어 fast-n 사이드밴드가
신호창을 침범했다(실측으로 겹침을 확인하고 나서 정정).

#### 11.158 run 4281 재처리 — 열리는 파일은 격리가 아니라 다시 돌린다 (§5.9, 컨트롤러 판정 R8)

`websummary.sh` 의 완결 게이트가 run 4281(FADC 5 / PRD 0, 08-15 시험 런)
에서 막혀 있었다. 원본 FADC·SADC 는 멀쩡히 열리므로(§5.9 의 `bad_raw` 가
아니라 그냥 '한 번도 안 돌린 것') **격리 대상이 아니라 재처리 대상**이다.

```bash
scripts/postrun.sh 4281 --from 0 --rawroot /scratch/RAW
```

`find_tcblog()`(§11.139)가 `/scratch/DAQ_LOG/RAW_log.old001/TCB_004281.log`
를 찾아 `Run004281_DLY_THR.log` 를 만들었고, merge 36초 + production 5개
병렬로 **총 41초**에 끝났다(§5.9 견적 "약 4분"보다 빠르다 — 지금은 10G
링크, §11.137). FADC 5 = PRD 5 로 완결.

**게이트 실측 (재처리 직후)** — `start_run=4280` 기준 **32개 런**(4280 부터
4323 까지, 그 사이 boot-fail 로 RAW 디렉터리 자체가 없는 자리들 — 예:
4308~4312, §11.119 의 TCB 장애 — 은 게이트에 걸리지 않고 그냥 넘어간다)이
연속 완결로 잡히고, 다음은 **run 4324** 에서 막힌다(그 시점에 FADC=0, 아직
수집 전인 자리 — 뒤쪽 4325·4326 은 이미 완결이지만 연속 규칙이라 건너뛰지
않는다). 정상적인 진행 경계이지 결함이 아니다.

#### 11.159 검증 — 시험 9벌, 전부 PASS (2026-09-08 최종 스윕)

```
monitor-bg        7/7    (Li/He 적합 6씨앗 재현, IBD 오버라이드, verify 거부/판별)
monitor-dst       6/6    (dst-build 스키마·캐시·carry 되돌리기)
monitor-html      7/7    (gen-summary-html 15열, '(예비)' 표기, legacy/dst 갈림)
monitor-metrics   PASS (run 4305)   [VERIFY] 공통 2 행, 불일치 0
monitor-muons     6/6    (샤워링 판정, 뮤온 스키마)
monitor-pairing   4/4
monitor-publish   7/7    (시트 append-only, 되대조, dry-run 이 네트워크에 안 닿음)
monitor-typetrend 7 기존 + 4 신규 PNG, PDF 11쪽, 퇴화(빈 typeRate) 경로에서도 마감 확인
websummary        8/8    (게이트, 잠금, publish=1 가짜 스테이지, cron 환경)
```

전부 mktemp 샌드박스 — 실 `/scratch`·`/Data_ssd`·구글 API 무접촉.

**남은 것 (사용자 1회성 + 배포, §11.142 참조)** — 구글 시트/드라이브
`--init`, cron 27분 등록, `metrics_source=dst` 최종 승인(전환 게이트가 더
반복 통과한 뒤).

#### 11.160 ★ 마무리 리뷰가 잡은 것 — 스펙의 type 열 (컨트롤러 판정 R9)

최종 리뷰가 §5 표의 미커밋 사용자 편집(Run 다음에 `type(physics,
calibration, test)` 열)을 발견해 그대로 구현했다 — 사용자 자신이 스펙을
고친 것이므로 요구사항으로 본다. **분류는 신설 `gen-runclass.sh` 하나뿐**
(R9) : calibration = 진짜 선원 src, test = `runcatalog.db` onlbit=0,
physics = 나머지 onlbit=1, `-` = 둘 다 모름 — calibration 이 test 를 이긴다.
DB 가 없어도 조용히 src 만으로 분류하고 죽지 않는다(chainwatch 원칙).
표·시트 15→16열. 실측(`/scratch/RunSummary` 35개 런) physics 28·test 4·
`-` 3 을 DB 직접 대조로 확인. 시험 monitor-html 8/8·monitor-publish 9/9·
websummary 9/9 + 신설 monitor-runclass 6/6, 전부 PASS.

### 2026-09-03 — 백업 하드를 두 개 순서대로 쓰게 하고, 결과를 메일로 보낸다

#### 11.143 ★★ `scripts/storage-backup.sh` — 하드가 차면 다음 하드로 이어간다

사용자 요청 : 하드를 두 개(`/backup_hdd` · `/backup_hdd_2`) 개별 마운트해 두었으니
**하나가 담을 수 있을 때까지 담고 나면 다음 하드로 그대로 이어지게** 할 것. 그리고
**다음 하드가 가득 차 있거나 마운트되어 있지 않으면 오류를 남기고 멈출 것.**

**★ 이 스크립트는 이제 저장소가 정본이다.** §11.140 이 "그 서버에만 있다"고 적어
둔 것을 바로잡았다 — `scripts/storage-backup.sh` 가 정본이고, 스토리지 서버에는
`/home/frontend/data_backup_simple_code9.sh` 로 배포한다. **`code8` 은 손대지 않고
그대로 남겨 두었다** (되돌릴 자리).

```
하드 두 개   /backup_hdd    /dev/sdb1  UUID e39bd49a-048e-4d7e-adab-e4bdf37d902f  1.8T
             /backup_hdd_2  /dev/sdc1  UUID 09387574-057f-4e82-9a54-5de598765876  1.8T
             둘 다 ST2000DM008. 2026-09-03 기준 양쪽 다 비어 있었다
```

**한 회차를 마친 뒤의 판단 — 여기가 이 변경의 전부다.**

```
남은 일이 없다 (원본이 비었거나 남은 것이 '사용 중' 런뿐)
      -> ✅ 성공 종료 (exit 0).  ★ 다음 하드는 건드리지도 않는다
남은 일이 있다  +  이 하드가 실제로 찼다
      -> 다음 하드로 넘어간다.  그때 메일 한 통 (그 하드를 뽑아 가도 된다는 뜻)
남은 일이 있다  +  이 하드는 안 찼다   (--split never 로 큰 런이 안 들어갈 때)
      -> ★ 하드를 바꿔도 소용없다. 사유를 적고 멈춘다. 하드를 헛되이 태우지 않는다
```

넘어가는 그 순간에만 요청하신 오류 판정을 한다.

```
다음 하드가 마운트돼 있지 않다   -> 오류 + 메일 + exit 1
다음 하드에 여유 공간이 없다      -> 오류 + 메일 + exit 1
목록의 하드를 다 썼는데 남았다    -> "교체하세요" + 메일 + exit 3
연속 3회 전송 실패                -> 하드웨어 의심. 다음 하드로 넘어가지 않는다 + exit 1
```

**★ 첫 하드가 이미 가득 차 있는 것은 오류가 아니다.** 지난 세션에서 채운 것이므로
그냥 다음 하드로 넘어간다. 이것을 오류로 두면 이어받기가 매번 막힌다.

code8 의 안전장치는 전부 그대로다 — flock + 프로세스 검사, 30분 정숙 검사,
`.rsync-partial` 검사, skip 목록, **보낸다 -> 개수·바이트 대조 -> 통과한 것만
지운다**, 지우기 직전 원본 재확인.

#### 11.144 ★★ 메일 — 스토리지 서버에는 인터넷 경로가 없다

설계를 가른 실측이다. **추측하지 말 것.**

```
ssh store 'ip route'          10.0.0.0/24 dev ens6f1  ... 이것 하나뿐. 기본 경로 없음
ssh store 'getent hosts smtp.gmail.com'   rc=2        DNS 도 안 된다
ssh store 'ls ~/.ssh'         authorized_keys 뿐 — 개인키가 없어 DAQ PC 로 되돌아
                              붙지도 못한다 (그쪽 sshd 는 50022 에 있다)
```

그래서 **파일로 떨구고 DAQ PC 가 집어 보낸다.** `/data` 는 DAQ PC 에서 `/scratch`
이므로 이미 있는 마운트만 쓴다 — **새 열쇠도, 새 신뢰 방향도 만들지 않았다.**

```
store   /data/MAILQ/<시각>-<pid>-<번호>.tmp 에 쓰고 -> .mail 로 rename (원자적)
DAQ PC  cron 5분  ->  scripts/mailq-send.sh  ->  tools/notify/send_mail.py
        성공 sent/ · 5회 실패 failed/ · 그 사이엔 큐에 두고 재시도
        ★ /scratch 가 빠져 있으면 조용히 물러난다. 큐는 남아 나중에 나간다
```

보내는 때는 **하드가 가득 차 넘어갈 때 한 통 + 세션이 끝날 때 종합 한 통 +
오류로 멈출 때 한 통.** 수신자는 `mail_to`(책임자 1명)다 — 하드가 찬 것은
11명이 현장에 가야 하는 일이 아니다.

본문에 **장치명 · UUID · 모델 · 시리얼 · 용량/사용/여유/채움률 · 담긴 런 범위 ·
남은 일 · 그 세션 로그 끝 40줄**이 들어간다. 새벽에 이것만 보고 어느 하드를
뽑을지 알 수 있어야 한다.

**설계에서 신경 쓴 것**

- **메일이 안 나가도 백업은 계속된다.** `queue_mail` 은 어떤 실패에도 0 을
  돌려준다. 큐 디렉터리를 못 써도 그 사실만 화면에 적고 백업을 마친다.
  알림이 감시 대상을 죽이면 없느니만 못하다 (`daq-notify.sh` 와 같은 원칙).
- **`mailq-send.sh --dry-run` 은 큐를 소비하지 않는다.** 시험을 쓰다 잡은 결함이다 —
  사람이 설정을 점검하려고 돌렸다가 아직 안 나간 알림을 지워 버리면 아무도 못 본다.
- **겹쳐 돌지 못한다.** cron 5분보다 한 회차가 길어질 수 있어(망이 느릴 때)
  `flock` 으로 막는다. 보내다 죽어 `.sending` 으로 남은 것은 30분 뒤 되살린다.

#### 11.145 ★★ 시험이 잡은 두 함정 — 둘 다 `pgrep -f` 와 계획 파일이다

**① `pgrep -f` 가 이번엔 '조상' 과 '이미 죽은 것' 을 잡았다.**
§11.67 · §11.119 · §11.141 에 이어 네 번째다. code8 의 걸러내기는 **자손만** 뺀다.

```
조상       나를 띄운 셸의 argv 에 스크립트 경로가 통째로 들어 있으면 그대로 걸린다
           (ssh 로 긴 명령을 보내거나 heredoc 으로 띄울 때가 그렇다)
이미 죽음   $( ) 는 이 스크립트의 명령줄을 물려받은 서브셸을 잠깐 만든다.
           pgrep 은 그것을 잡는데 우리가 ps 로 확인할 때는 벌써 사라져 있어
           조상 추적이 빈손으로 끝나고 -> '남의 백업' 으로 오인한다
```

**시험에서 이것 때문에 한 회차도 시작하지 못했다** (57건 중 38건 실패).
고침은 셋이다 — 내 조상 목록을 미리 만들어 빼고, `ps -o args=` 가 비면
(죽은 것이면) 건너뛰고, 자손 추적은 그대로 둔다.

> **★ code8 에도 같은 구멍이 있다.** 타이밍에 따라 "이미 백업이 돌고 있습니다" 로
> 안 도는 일이 생길 수 있다. code8 은 되돌릴 자리로 남겨 둔 것이라 고치지 않았다.

**② 회차 사이에 계획 파일을 지워야 한다. 이것이 가장 위험한 자리였다.**

```
$PLANDIR/list.<런>  이 앞 하드의 것으로 남아 있으면
   -> 이번 회차가 그것을 그대로 읽어
   -> 보내지도 않은 파일을 '대조 통과' 로 보고 원본에서 지운다
```

시험 [6] 이 이것을 잡는다 — 하드 셋에 걸쳐 옮긴 뒤 **원본 목록(경로+바이트)과
세 하드를 합친 목록이 완전히 같은가**를 본다. 한 파일이라도 새면 깨진다.

#### 11.146 검증 — 하드도 자료도 메일도 건드리지 않고 99건

용량·마운트 판정을 `disk_is_mounted` / `disk_cap_kb` / `disk_used_kb` /
`disk_avail_kb` 네 함수로 빼고, `BACKUP_TEST_HOOK` 으로 갈아끼울 수 있게 했다
(§11.135 의 `DATAFLOW_ALLOW_UNMOUNTED` 와 같은 성격의 탈출구). **rsync 는 진짜로
돌고 파일도 진짜로 옮겨진다** — 그래야 '보내지 않은 것을 지우지 않는가' 를 볼 수 있다.

```
tests/storage-backup.test.sh   57건 통과
   하드1 -> 하드2 이어담기 · 첫 하드에 다 들어가면 둘째를 안 건드림
   다음 하드 미마운트 / 가득참 -> exit 1 + 메일 · 하드 소진 -> exit 3
   ★ 회차 사이 계획 파일 누수 없음 (원본과 바이트 단위 일치, 중복 0)
   연속 실패 -> 중단하고 다음 하드로 안 넘어감 · '사용 중' 런만 남으면 정상 종료
   --dry-run · 첫 하드가 이미 가득 · 첫 하드 미마운트 · --no-mail
   큐를 못 써도 백업은 끝난다 · cron 환경(env -i)

tests/mailq-send.test.sh       42건 통과
   발송/실패/재시도/5회 포기 · 본문에 'subject:' 'body:' 가 있어도 정확히 가름
   .sending 되살리기 · 갓 만든 .sending 은 안 건드림 · 마운트 없으면 조용히 물러남
   겹쳐 돌지 않음(flock) · --status 읽기 전용 · --dry-run 이 큐를 안 비움 · cron 환경
```

**실서버 확인 (읽기 전용)** — `data_backup_simple_code9.sh --dry-run`

```
/backup_hdd 여유 1.70 TB 에 run 002443 을 8,697 / 53,210 개로 잘라 담는 계획
   FADC 8537 (서브런 00000~10536) · Merged 2 · PRD 2 · PNG 156
   1.70 TB · 50 MB/s 로 약 9시간 53분 -> 끝나면 여유 2.0 GB
   그 뒤 /backup_hdd_2 로 이어진다
```

**메일 경로 실측** — 스토리지 서버에서 `/data/MAILQ` 에 넣은 파일이 DAQ PC 의
`/scratch/MAILQ` 로 보이고, `send_mail.py` 가 `[RENE DAQ] ...  -> sfc5302@gmail.com`
으로 해석해 **실제 발송 rc=0** 까지 확인했다.

> **★ 그 확인 중에 의도하지 않은 메일이 한 통 나갔다.** cron 을 먼저 설치한 뒤
> 배관 확인용 파일을 넣었는데, 지우기 전에 5분 주기가 먼저 돌아 제목이
> `배관 확인 (발송하지 않음)` 인 메일이 그대로 발송됐다. 내용은 무해하다.
> **cron 이 도는 큐에 '보내지 않을 파일' 을 두지 말 것** — 큐에 들어가는 순간
> 그것은 보낼 메일이다.

#### 11.151 ★★ 백업이 7시간 반 만에 끊겼다 — 내가 켠 청소가 원본을 지웠다

사용자 신고 : "백업이 한 번에 안 끝나고 중간에 끊겼다. 하드 1번을 다 못 채우고
2번으로 넘어갔다." **로그를 보니 원인이 셋이고, 첫째는 내가 만든 것이다.**

```
09-04 00:16:20  저장소 서버 백업이 /data/RAW/002443 전송 시작 (Merged 5,952개 포함)
09-04 03:44:23  ★ 내가 켠 Merged 청소가 그 폴더를 지움 — 4,687개 / 1,055 GB
09-04 07:54:24  FAIL rsync 002443 rc=24  ("vanished source files")
```

**저장소 서버의 `/data` 는 이 PC 의 `/scratch` 와 같은 곳이다.** 두 기계가 같은
트리를 만지는데 서로의 프로세스를 볼 수 없다. §11.141 에 "저장소 서버에서
무언가 띄우기 전에 이미 도는 것부터 보라" 고 적어 두고, **정작 이 PC 에서 청소를
켤 때 저쪽을 안 봤다.** 7시간 38분어치 전송이 날아갔다.

**둘째 — 이미 목적지에 있는 파일을 '옮겼다' 고 센다.**

```
18:01:51  002443 전송 시작
18:02:11  부분백업 12,683 개 (남은 19,083 개)     ← 38초에 12,683 개?
18:02:29  종료 code=3 : 더 담지 못했습니다        ← 하드에 427 GB 가 남은 채
```

38초에 12,683개를 옮길 수는 없다. ①에서 이미 보내 놓고 실패해 원본이 남아 있던
파일들이라 rsync 가 건너뛴 것이다. **계획은 여유만큼 파일을 고르는데 그중 이미
목적지에 있는 것을 세지 않아**, 할당량이 다 차고도 하드는 한 바이트도 안 줄었다.

**셋째 — 한 회차에 계획을 한 번만 세운다.** 계획을 다 실행하면 자리가 남아 있어도
다시 계획하지 않고 회차를 끝낸다.

#### 11.152 ★★ 네 가지를 고쳤다 (code9 · code10 양쪽)

| | 무엇 | 왜 |
|---|---|---|
| **A** | `SKIP_DIRS` (기본 `Merged`) — Merged 를 백업하지 않는다 | 경합 원천 제거 + 하드 1/3 절약 |
| **B** | 이미 목적지에 있는 파일은 **용량으로 세지 않는다** | 하드가 실제로 찬다 |
| **C** | 자리가 남으면 **한 하드 안에서 다시 계획**한다 | 하드를 끝까지 채운다 |
| **D** | `rc=24` 는 **살아남은 것만 추려 대조**한다 | 7시간을 통째로 버리지 않는다 |

**A 의 근거는 §11.149 다** — Merged 에는 PRD 에 없는 물리 정보가 없다. 재생 가능한
캐시를 장기 보관 하드에 넣느라 1.8 TB 하드의 3분의 1(실측 625 GB)을 쓰고 있었다.
**뺀 Merged 는 원본에 남는다** — 지우는 것은 `dataflow` 의 M단계 몫이다.

**★ 시험이 잡은 것 셋 — 셋 다 안 잡았으면 운영에서 터졌다.**

```
① awk 의 NR==FNR 관용구는 첫 파일이 비면 무너진다
     목적지가 비어 있는 것이 오히려 보통이라, 두 번째 파일을 첫 파일로 오인해
     한 줄도 안 내보낸다 -> 계획이 통째로 비어 아무것도 백업되지 않았다
     고침 : FILENAME 으로 가른다
② Merged 를 빼자 '백업할 파일이 0 개인 런' 이 생겼는데 full 갈래가 그것을
     걸러내지 않아 0개짜리 계획을 만들고, 매 회차 '부분 백업했다' 로 세어
     ★ 한 하드에서 무한 반복했다 (시험에서 3,531 회차)
     고침 : NF==0 이면 계획에 넣지 않는다 + '남은 일' 판정도 같은 눈으로 본다
③ 다회차 시험이 처음엔 아무것도 검증하지 못했다 — 그 숫자에서는 첫 계획이
     하드를 정확히 채워 2회차가 필요 없었다. du 가 Merged 까지 세어 계획이
     실제보다 크게 잡히는 현실적인 상황으로 다시 짰다
```

**검증 107건** (한글판) — 실하드·실데이터·실메일 무접촉. 새로 넣은 것은
A(Merged 제외 / `--no-skip`) · B(이미 있는 파일) · C(다회차) · D(rc=24 생존자) ·
**회차 폭주 방지**다.

**★ 두 판본이 같은 일을 하는지 코드가 아니라 결과로 확인한다** —
`tests/parity.test.sh`. 같은 입력을 양쪽에 주고 **종료코드 · 하드에 담긴 것 ·
원본에 남은 것 · 메일 통수 · 조각 기록**이 같은지 본다. 문구는 달라야 정상이고,
같으면 번역이 안 된 것이므로 그것도 검사한다. 9 시나리오 **27건 통과** —
하드 이어담기 · 3개 분산 · Merged 제외 · `--no-skip` · 다회차 · 다음 하드 가득 ·
하드 소진 · `--dry-run` · 사용 중인 런만 남은 경우.

**★ 두 판본을 같은 패치로 고쳤다.** 코드 줄이 바이트 단위로 같다는 점을 이용해
하나의 패치를 양쪽에 적용하고 문구만 갈아 끼웠다. 끝나고 **주석·문자열·heredoc 을
뺀 '코드 뼈대'가 같은지 기계로 확인**했다 — 다른 곳은 어순 차이 한 줄뿐이다
(`X 중 Y` ↔ `Y of X`).

#### 11.149 ★★ Merged 에 물리 정보가 있는가 — 실측으로 답했다. 없다

사용자 질문 : "Merged 는 production 용 파일이지 분석에 쓸 내용은 없어 보인다.
보관·분석할 물리 정보가 있나? PRD 만으로 충분한가?"

**답 : 없다. PRD 하나로 충분하다.** run 4322 서브런 100(57,523 이벤트)을 열어
대조했다. **추측이 아니라 값으로 확인한 것이다.**

| | Merged (`AbsEvent`) | PRD (`Event`) |
|---|---|---|
| 이벤트 | 57,523 | **같음** |
| FADC | ID 1·2·3·4, 각 57,523 회 | **같음** |
| SADC | ID 30 종, 총 1,725,690 hit | **ID·개수 모두 같음** |
| 파형 | `ArrayS` | `F_Waveform_0..3` |
| 크기 | 75.5 MB | 70.9 MB |

**파형이 같은 데이터임을 값으로 확인했다** — 앞 200 이벤트 파형 총합이 양쪽
**349,409.1** 로 일치한다.

**PRD 가 안 가진 것은 넷뿐이고 셋은 비어 있다.**

```
fStartTime · fEndTime · fTrgType · fNHit    ★ 전 이벤트가 상수. DAQ 가 안 채운다
SADC 쪽 EventInfo 사본                      FADC 와 fTrgNum·fTCBTrgTime 차이 0 건
fTrgTime                                    ← 유일하게 이벤트마다 다른 값
```

**★ 그 `fTrgTime` 은 TCB 시계를 풀어 놓은 것이다.**

```
fTrgTime     폭 59.991 초   되감김 0 회      ← 서브런 60 초를 한 번에 덮는다
fTCBTrgTime  폭 16.777 초   되감김 4 회      ← PRD 가 갖는 것
차이 : 되감김 구간 안에서 상수
```

즉 독립적인 물리량이 아니라 **PRD 의 `TCBTRGTime` 에서 복원되는 값**이다. 분석이
이미 그 되감김을 풀고 있고(§ 모니터링), 그 결과가 분석 체인과 비트 단위로
일치함이 §11.31 에서 확인돼 있다.

**그리고 SADC 는 파형이 어디에도 없다** — `AChannel` 이 `fADC`·`fTime` 뿐이다.
전하적분형 보드라 원래 파형이 없고, PRD 의 `S_ADC`·`S_PeakTime` 이 그 전부다.

**오히려 PRD 가 더 갖는다** — `F_THR`·`S_THR`(문턱값) · `F_NDP` ·
`S_VETO_DeltaT` · `EventType` 은 Merged 에 없다.

> **결론 — Merged 는 물리 자료가 아니라 재처리 캐시다.** 남겨 두는 값어치는
> production 을 다시 돌릴 때 merge(서브런당 28초)를 건너뛰는 것뿐이다.
> **★ 다만 PRD 를 지우는 것은 전혀 다른 이야기다.** PRD 도 RAW 에서 다시 만들
> 수 있지만 서브런당 43초가 들고, 무엇보다 `DLY_THR` 로그가 있어야 한다
> (그 로그가 없어 production 이 통째로 죽은 것이 §11.139 다).

#### 11.150 ★★ `dataflow.sh` 에 Merged 청소(M단계)를 넣었다

사용자 요청. 기존 `--drop-merged` 는 **3단계에서만, 전부 아니면 전무**라
`/scratch` 에 이미 쌓인 것을 손대지 못했다. 용량의 대부분이 거기 있다.

```
--merged-keep N     최근 N 개 런의 Merged 만 남기고 나머지를 지운다
                    ssd · mid · nfs 세 뿌리를 모두 훑는다
--stage M           청소만 한다.  기본값은 0 = 청소 안 함
```

**★ 보관 창은 세 뿌리를 합쳐서 센다.** 뿌리마다 따로 세면 3배가 남는다.

**지우기 전 관문 넷 — 하나라도 걸리면 손대지 않는다**

```
1  수집 중인 런이 아니다
2  PRD 가 완결이다     RAW 가 있으면  PRD 개수 == FADC 개수
                       RAW 가 없으면  PRD 가 1개 이상        ← 아카이브된 런
3  PRD 에 0 바이트 파일이 없다
4  Merged 가 심볼릭 링크가 아니다 (옛 --outroot 구성)
```

**★ 관문 2 가 두 갈래인 것이 핵심이다.** 외장하드로 아카이브된 런은 RAW 가 없어
`is_processed()` 가 영원히 거짓이다. 그 갈래가 없으면 **정작 용량을 가장 많이
먹는 옛 런이 청소에서 통째로 빠진다.**

**실측 (읽기 전용 dry-run, 1분 소요)**

```
지울 대상   런 1,394 개 · Merged 206,585 개 · 34.8 TB   (전부 /scratch)
            중앙값 3 G · 최대 1,331 G
손대지 않음 42 개  — PRD없음 25 · 후처리미완료 17
/scratch    지금 여유 19 T -> 청소하면 약 54 T
```

**★ 회차당 상한 `--merged-max N` (기본 20000 파일).** M단계는 주기의 **맨 끝**에
도는데, 처음 켤 때는 지울 것이 20만 개가 넘어 **12.5시간**이 걸린다(실측 4.6
파일/초, NFS 메타데이터 병목). 그동안 1·2·3 단계가 통째로 밀린다. 상한을 두면
매 주기 조금씩 지우고 나머지 단계는 제때 돈다.

```
런 수가 아니라 파일 수로 잰다   런 하나가 3 GB ~ 1,331 GB 로 400배 차이라
                               런 수로는 걸리는 시간을 묶을 수 없다
상한은 런을 시작하기 전에만 본다 그래야 상한보다 큰 런(최대 38,795 개)도
                               언젠가 지워진다. 중간에 끊으면 영영 남는다
```

**기본값은 꺼짐이다.** `git pull` 만으로 자료가 지워지기 시작하면 안 된다.
켜려면 `config/dataflow.params` 에 `keep_merged = 5` 를 넣고 **dataflow 를
재시작한다**(돌고 있는 것은 옛 inode 를 붙들고 있다, §11.135).

**검증 46종** — 실데이터·실디스크 무접촉. 보관 창 · 세 뿌리 합산 · 관문 넷 ·
기본값 꺼짐 · `--dry-run` · 전체 주기 연결 · cron 환경.

**곁들여 고친 것** — `LOCK` 경로가 고정이라 **운영 중인 dataflow 와 잠금이 겹쳐
시험이 조용히 exit 0 으로 끝났다.** `DATAFLOW_LOCK` 으로 갈아끼울 수 있게 했다.
그리고 `--stage M` 을 주면 `[ "$STAGE" -eq 2 ]` 가 "정수가 필요하다"로 죽어
문자열 비교로 바꿨다.

#### 11.148 ★★ 첫 실행이 죽었다 — 원인은 분할이 아니라 갓 포맷한 하드의 권한

사용자 신고 : "런 폴더 용량이 백업하드보다 커서 백업이 불가하다는 메시지와 함께
중단됐다. 서브런별로 채울 수 있을 때까지 채우는 부분이 왜 미반영됐나."

**★ 분할은 반영돼 있었고 정상 동작했다.** 로그가 그것을 그대로 보여준다.

```
[01:05:48]  002443 전송 시작 (part) -> /backup_hdd      <- 8,697 / 53,210 개로 잘랐다
rsync: [Receiver] mkdir "/backup_hdd/RENE_data_backup/002443" failed:
                  No such file or directory (2)
[01:05:48] FAIL rsync 002443 rc=11
[01:06:12] 종료 code=3 : 담을 수 없는 런이 남았습니다 (런 1673 개)   <- ★ 오진
```

**진짜 원인.** 두 하드를 그날 00:18 · 00:19 에 새로 포맷했다. 그래서 마운트 루트가
`root:root 755` 이고 `frontend` 가 그 밑에 `RENE_data_backup` 을 만들 수 없다.

```
drwxr-xr-x 3 0 0 /backup_hdd        <- 갓 포맷한 상태
drwxr-xr-x 3 0 0 /backup_hdd_2
mkdir: cannot create directory '/backup_hdd/RENE_data_backup': Permission denied
```

**옛 하드에서는 안 나던 문제다** — 그 폴더가 이미 있었고 `frontend` 소유였다.
`code8` 도 같은 구멍이 있으나 그 하드를 계속 써서 드러나지 않았다.

**★ 내가 만든 진짜 결함은 셋이다. 권한은 사이트 상태이고, 아래가 코드 문제다.**

```
① mkdir -p "$DEST" 2>/dev/null      사유를 삼켰다. 그래서 아무도 권한을 의심하지 못했다
② 그 검사가 계획 뒤에 있었다         1,723 개를 다 재고 첫 rsync 에서야 죽는다
③ 진도가 없으면 무조건 stuck 으로     '--split 으로는 쪼갤 수 없다' 를 찍었다.
                                     ★ 그 문장이 사람을 분할 코드로 보냈다.
                                       게다가 SPLIT_MODE 가 이미 always 인데
                                       "always 로 실행하세요" 라고 하는 자가당착이었다
```

**고침**

| 무엇 | 어떻게 |
|---|---|
| `dest_ready()` | 하드에 들어가는 첫 줄에서 **만들어 보고 · 써 보고 · 지운다**. `-w` 만으로는 root 스쿼시·읽기전용 재마운트를 못 잡는다 |
| 실패 메시지 | OS 가 낸 사유를 **그대로** 싣고 `sudo chown` 명령까지 찍는다 |
| 전송 중 `mkdir` | 실패를 삼키지 않고 사유와 함께 낸다 |
| 회차 뒤 판정 | `N_FAIL > 0` 이면 **`xferfail`**(전송 실패, exit 1), 아니면 `stuck`. `stuck` 은 **진짜로 쪼개기가 제약일 때만** `--split` 을 말한다 |
| 기동 화면 | 하드마다 장치 · 여유 · **쓰기 가능 여부**를 먼저 보여준다 |

**★ 곁들여 잡은 것 — `--dry-run` 이 메일을 보냈다.** 오류 경로가 전부 `finish` 를
지나는데 거기서 큐에 넣고 있었다. 미리보기가 바깥으로 나가면 '아무것도 바꾸지
않는다'는 약속이 깨진다. `queue_mail` 에서 한 번에 막았다.

**새 시험 둘 — 이번 일을 그대로 재현한다**

```
[15] 런 하나가 어느 하드보다도 크다   -> 하드 셋에 걸쳐 나뉘고, 원본과 바이트 단위 일치,
                                        중복 0, 매니페스트 3개.  ★ 사용자가 의심한 바로 그 기능
[16] 마운트는 됐는데 쓸 수 없다       -> 계획을 세우기 전에 exit 1, OS 사유 그대로, chown 안내
                                        같은 상황을 --dry-run 으로 하면 메일은 안 나간다
[17] 전송 실패를 stuck 으로 오진 않는다 -> exit 1 이고 --split 을 지목하지 않는다
[18] 기동 화면이 하드 상태를 먼저 보여준다
```

`storage-backup` **80건** + `mailq-send` **42건** 통과.

**★ 이번 일에서 남길 교훈.** 오진 메시지는 틀린 정보보다 나쁘다 — 사람을 **멀쩡한
코드로 보낸다.** 사용자가 분할 코드를 의심한 것은 전적으로 내 메시지 탓이다.
진단은 **자기가 아는 유일한 설명을 고르지 말고, 근거가 없으면 없다고 말해야 한다.**

**사람이 해야 할 것 (root 필요. 이 세션은 sudo 암호가 없어 못 했다)**

```bash
ssh store
sudo chown frontend:frontend /backup_hdd /backup_hdd_2
/home/frontend/data_backup_simple_code9.sh --dry-run     # 계획 확인
nohup /home/frontend/data_backup_simple_code9.sh > ~/sykim/backup_log/code9.log 2>&1 &
```

#### 11.147 이 변경으로 늘어난 운용 항목

```
cron (DAQ PC)   */5 * * * * scripts/mailq-send.sh      메일 큐 비우기
                ★ 기존 crontab 은 ~/crontab.bak-<날짜시각> 로 백업해 두었다
상태 보기       scripts/mailq-send.sh --status         읽기 전용
                ssh store '/home/frontend/data_backup_simple_code9.sh --dry-run'
큐              store:/data/MAILQ  =  DAQ PC:/scratch/MAILQ   (sent/ · failed/ 하위)
```

**★ 갓 포맷한 하드는 먼저 소유권을 넘겨야 한다** (§11.148). 기동 화면의 '쓸 하드'
줄에 `쓰기 권한 없음` 이 보이면 거기 찍힌 `sudo chown` 을 먼저 실행한다.

**★ 백업을 띄우기 전에 이미 도는 것부터 볼 것** (§11.141 은 여전히 유효하다).

```
ssh store 'ps -eo pid,lstart,args | grep -E "data_backup|storage-backup" | grep -v grep'
```

### 2026-09-02 — 저장소 서버의 외장하드 아카이브 스크립트를 다시 만들었다

#### 11.140 ★★ `/backup_hdd` 아카이브 — 폴더 하나가 1,700개를 막고 있었다

**★ 이것은 우리 파이프라인이 아니다.** 저장소 서버(`ssh store`) 안에서 `/data/RAW`
를 USB 외장하드로 **옮기고 원본을 지우는** 아카이브 작업이고, 스크립트는
`/home/frontend/data_backup_simple_code*.sh` 다 (`code7` 이 원본, `code8` 이 새 판이다).

> **★ 2026-09-03 에 이 절이 낡았다.** 그때 "이 저장소에는 없다" 고 적었으나, 이제는
> `scripts/storage-backup.sh` 가 정본이고 그 서버에 `code9` 로 배포한다 (§11.143).
> **아래 `code8` 이야기는 그 배경으로 읽을 것.** `code8` 은 되돌릴 자리로 남겨 두었다.
`postrun`·`dataflow`·`backup-khu` 와는 별개다. **다만 `/data/RAW` 는 우리 `/scratch/RAW` 와 같은 곳이라 충돌한다** —
아래 §11.141 의 경고를 볼 것.

**증상** — `code7` 이 폴더 하나가 안 들어가면 그 자리에서 `exit` 했다. 하필
디렉터리 맨 앞이 **002443(6.71 TB)** 이라, 하드에 1.6 TB 가 비어 있는데도
**한 개도 못 담고 끝났다.**

```
런 1,750 개 · 최상위 파일 508,163 개
중앙값 23 파일(~2 GB) · 90% 125 파일 · 최대 38,795 파일
하드보다 큰 런 10 개 (6.71 · 3.81 · 3.02 · 2.44 · … TB)
```

**`code8` 로 다시 썼다.** 옵션 없이 그냥 돌리면 된다.

| 무엇 | 왜 |
|---|---|
| 안 들어가면 건너뛰고 계속 담는다 | 하드를 남김없이 채운다 (채움률 99%) |
| 하드보다 큰 런은 **파일 단위로 잘라** 여러 하드에 나눠 담는다 | 6.7 TB 런도 결국 전부 백업된다 |
| **들어가는 파일은 모두** 담는다 (앞에서 끊지 않는다) | FADC 78 MB · SADC 9 MB 로 크기가 섞여 있어 차이가 크다 |
| 시작할 때 계획·소요시간·서브런 범위를 보여준다 | 8시간짜리 작업을 눈감고 시작하지 않는다 |
| **보낸다 -> 대조한다 -> 통과한 것만 지운다** | `code7` 은 `--remove-source-files` 로 보내면서 지웠다. 08-27 에 하드가 떨어졌을 때 0 바이트 파일 138 개가 그렇게 생겼다 |
| 속도 기본 50 MB/s | 무제한(79 MB/s)에서 하드가 떨어진 적이 있다 |

**남은 원본이 곧 진행 상태다.** 대조를 통과한 파일만 지우므로, 새 하드를 꽂고
같은 명령을 다시 치면 남은 것부터 이어진다. 상태 파일을 따로 두지 않는다.
어느 조각이 어느 하드에 있는지는 하드 안 `<런>/.part_manifest.txt` 와 서버의
`backup_log/parts_index.txt` 에 남는다.

**★ 시험이 잡은 진짜 버그 — `du -sb` 로 대조하면 안 된다.**

```
du -sb 는 디렉터리 자신의 크기까지 센다. 그 값이 파일시스템마다 다르다
   원본 XFS  ↔  외장하드 ext4     ->  멀쩡히 옮긴 폴더도 매번 대조 실패
고침 : find -type f -printf '%s' 로 파일 바이트만 더한다
```

이걸 못 잡았으면 **한 폴더도 못 옮겼을 것이다.** 하드 3개에 걸친 복원 시험
(37개 파일 105,906,176 바이트 → 빠짐·중복 0)에서 드러났다.

#### 11.141 ★★ 백업 스크립트를 두 개 띄웠다 — 내가 낸 사고와 그 방어

02:24 에 백업을 띄웠는데 **01:48 부터 이미 하나가 돌고 있었다.** 확인하지 않은
내 잘못이다.

```
pid 21588  01:48:45  002456 전송 중 (30M)   <- 사용자가 돌린 것
pid 38281  02:24:09  002443 전송 중 (50M)   <- 내가 확인 없이 띄운 것
```

**왜 나쁜가.** 같은 USB 하드에 동시에 **80 MB/s** — 08-27 에 이 하드가 버스에서
떨어진 바로 그 속도다. 그리고 둘 다 `df` 로 남은 용량을 계산하므로 서로의 소비를
모른 채 계획을 세운다. 하드가 예상보다 일찍 차서 둘 다 실패한다.

**잃은 것은 없었다** — 대조 전에는 원본을 지우지 않는 설계 덕에 `/data/RAW/002443`
53,210 개가 그대로였다. 내가 띄운 쪽만 세웠고, 이미 보낸 27 GB 는 유효한 파일이라
남겨 두었다(다음에 rsync 가 건너뛴다).

**★ `flock` 만으로는 부족하다.** 옛 판본으로 띄운 것은 그 잠금을 쥐지 않는다.
그래서 **프로세스 목록도 함께** 본다.

```
❌ 이미 백업이 돌고 있습니다 (pid 21588).
   Wed Sep  2 01:48:45 2026 /bin/bash ./data_backup_simple_code8.sh
```

`pgrep -f` 가 자기 자신과 `$(...)` 서브셸까지 잡는 것은 조상을 거슬러 빼서
해결했다 — §11.67 에서 badrun 이 밟은 것과 같은 함정이다.

**곁들여 넣은 충돌 방어 넷** (우리 파이프라인과 부딪히지 않게)

```
최근 30분 안에 바뀐 파일이 있는 런은 건드리지 않는다   <- 누가 쓰는 중이다
.rsync-partial 이 남아 있는 런도 건드리지 않는다        <- 전송이 진행 중이다
backup_log/backup_skip.txt 에 적은 런은 영구 제외
지우기 직전에 원본 크기를 다시 확인 -> 그 사이 바뀐 파일은 남긴다
```

**★ `find` 에 `-type f` 를 빠뜨리면 디렉터리 자신의 mtime 이 걸려 모든 런이
'사용 중' 이 된다.** 시험에서 백업이 한 개도 안 되는 것으로 드러났다.

**★ 교훈 — 남의 서버에서 무언가를 띄우기 전에 이미 도는 것부터 본다.**
`ps -eo pid,lstart,args | grep <이름>` 한 줄이면 됐다.

### 2026-09-01 — 전자계는 되살렸으나 계수가 0. 그리고 공인 IP 가 10G 포트로 옮겨져 있었다

#### 11.129 착수 시점 — 전부 멎어 있었다

```
DAQ        rcsupervisor · rcterm · daq · tcb · merger 전부 없음. 7809/7814/7815 비어 있음
tmux       세션 없음 (서버 자체가 없다)
/scratch   ★ 마운트되지 않았다. 10.0.0.10 무응답
run 4318   08-31 04:03 에 전체가 함께 사라져 aborted 로 표기돼 있다 (앞 세션이 기록)
run 4319·4320   09-01 03:48~03:49 부팅 실패. TCB USB3TCBRead LIBUSB_ERROR_TIMEOUT -> no module linked
확인 런    03:58 과 04:02 에 --run 999999 로 두 번 돌아 있었다
             1차 : 평균 6,960 Hz (순간 21,621 Hz)  <- 전원 재투입 뒤 트리거 설정이 날아간 모습 (§11.119)
             2차 : 0 events
```

#### 11.130 ★★ 0 Hz 의 원인을 좁힌 과정 — 두 개의 함정을 지났다

**함정 1 — SADC TLT 되읽기가 0 이다. 이것은 정상이다.**

```
SADCT config   : SUBPED(1)  TLT1~8(FFFE)
SADCT register : SUBPED(0)  TLT1~8(0)        <- 쓴 값과 다르다
```

"트리거 룩업테이블이 안 박혔다" 로 읽기 쉽다. **틀렸다.** 1,700만 이벤트를 정상으로
받은 run 4318 의 로그가 **똑같이 0 으로 되읽는다.** 이 되읽기는 원래 0 이다.
**정상 런의 로그와 대조하지 않았으면 여기서 엉뚱한 곳을 팠을 것이다.**

**함정 2 — 진짜 차이는 FADC DRAM 정렬이었고, `usbreset` 두 번째에 풀렸다.**

타임스탬프만 지우고 정상 런과 통째로 diff 했더니 실질적 차이가 **딱 한 덩이**였다.

```
run 4318 (정상)   DRAM(0) is aligned, delay = 5, bitslip = 0   ... 8개 전부
지금              Fail to align DRAM(0)!                        ... 8개 전부
```

FADC 의 이벤트 버퍼 메모리가 안 올라온 것이다. **그런데 설정은 "성공"으로 끝난다** —
`ConfigFADC: FADCT[mid= 3] was configured` 가 그대로 찍히고 아무도 오류를 내지 않는다.
로그를 끝까지 읽지 않으면 보이지 않는다.

```
NOTICE_CODE_RUN.sh  rc=0, pedestal 3691~3719 (§11.119 의 정상 범위)
usbreset (1회)      -> 확인 런 : DRAM 8/8 실패, 0 events
usbreset (2회)      -> 확인 런 : DRAM 8/8 정렬 (delay 5,4,4,4,3,3,3,3 = 정상 런과 같은 값)
```

**★ `usbreset` 를 한 번 더 걸어 볼 것.** §11.119 는 "usbreset 로는 안 된다"고 적었는데,
그것은 **TCB 의 LIBUSB_ERROR_TIMEOUT** 이야기였다. **FADC DRAM 정렬 실패는 두 번째
usbreset 로 풀렸다.** 전원 재투입을 부르기 전에 한 번 더 시도할 값어치가 있다.

**그리고 그래도 계수는 0 이었다.**

#### 11.131 ★★ 지금 상태 — 전자계는 정상, 신호가 없다

DRAM 까지 풀린 뒤 정상 런과 다시 통째로 대조했다. **차이가 없다.**

```
TCB 링크        FADCT[mid= 3] found @ 3 · SADCT[mid=65] found @ 4
설정            TCB · FADC · SADC 레지스터가 run 4318 과 한 줄도 다르지 않다
DRAM            8/8 정렬, delay 값까지 동일
pedestal        FADC 3908~3939 · SADC 443~486  (정상 런과 1~2 카운트 차이 = 온도 드리프트)
LIBUSB 오류     TCB · FADCDAQ · SADCDAQ 전부 0 건
DAQ config      /Data_ssd/CONFIG/999999.config 가 004317.config 와 바이트 동일
트리거          started -> stopped 정상
결과            72초 · 180초 두 번 다 FADCDAQ 0 events / SADCDAQ 0 events
```

**★ 여기서 멈췄다. 다음은 사람이 현장에서 볼 일이다.**

FADC 문턱은 pedestal 위 **80 카운트**뿐이고(ch3·ch4 는 5000000 = 비활성) 정상이면 PMT
암계수만으로도 약 1,000 Hz 가 나온다. **두 ADC 가 동시에 정확히 0 이라는 것은 아날로그
입력이 아예 없다는 뜻이다.** 가장 유력한 것은 **PMT HV 가 꺼져 있는 것** — 08-31 새벽
정지 때 내리고 안 올렸을 수 있다. 그 다음이 신호 케이블이다.

```
확인할 것   1) HV 전원 (rundesc 기준 PMT_A 1680V · PMT_B 1642V)
            2) FADC 입력 케이블 (ch1 · ch2 만 쓴다)
            3) 위 둘이 멀쩡하면 그때 보드 크레이트 전원 재투입 -> NOTICE_CODE_RUN.sh (§11.119)
```

**감시자는 일부러 띄우지 않았다.** 0 Hz 인 채로 띄우면 빈 런으로 런 번호만 태운다.

**★ 확인됐다 — HV 였다.** 사용자가 "PMT 에 HV 가 제대로 걸리지 않았다"며 올려 주었고,
곧바로 돌린 확인 런이 합격했다.

```
FADCDAQ  185,220 events / 180.3 s = 1027.2 Hz      (run 4307 이 1015.7 Hz)
SADCDAQ  184,832 events / 180.0 s = 1027.1 Hz
LIBUSB   TCB · FADCDAQ · SADCDAQ 전부 0 건.   DRAM 8/8 정렬
서브런   FADC 74~76 MB · SADC 8.8~9.0 MB      (정상 크기)
```

**전자계는 처음부터 멀쩡했고 신호만 없었다.** §11.130 에서 DRAM 정렬을 고친 것은
필요한 일이었지만, 0 Hz 의 원인은 아니었다. **다음에 0 Hz 를 만나면 보드를 파기 전에
HV 부터 물을 것** — 여기서는 보드 진단에 30분을 썼고 답은 검출기 쪽에 있었다.

수집을 재개했다 : `scripts/daq-tmux.sh --start` -> **run 4321**, 약 1023 Hz.
`rundesc` 는 `config/rundesc.txt` 에서 그대로 넘어가 이전 런들과 묶인다 (§11.20).

**★ `daq-tmux.sh --start` 는 tty 없이 부르면 마지막 `tmux attach` 에서
`open terminal failed` 를 낸다.** 그 앞의 구성은 `tmux new-session -d` 라 전부 끝난
뒤이므로 **실패가 아니다** — 세션과 감시자는 정상으로 떠 있다. 확인은
`tmux ls` 와 `pgrep -x rcsupervisor` 로 한다.

#### 11.132 ★★ 공인 IP 가 10G 포트로 옮겨져 있었다 — 지금은 되지만 재부팅하면 끊긴다

사용자 신고 : "1G 로 연결했던 203.230.111.71 에서 통신이 안 된다."
**실측하니 지금 이 순간 .71 은 살아 있다. 다만 1G 포트가 아니다.**

```
enp3s0f0   X710 port0, DAC, 10 Gbps   203.230.111.71   <- 지금 여기에 붙어 있다 (프로파일 daq_gateway)
enp0s31f6  온보드 1G, 케이블 꽂힘, 1000Mb/s Full 링크   IP 없음   <- 08-31 21:55 에 autoconnect=no 로 꺼졌다
enp1s0     캐리어 없음 (§11.115 에서 내린 그대로)
enp3s0f1   X710 port1, 10 Gbps        10.0.0.11        <- 저장소용. 그대로
```

**밖에서 확인했다 (경희대 서버에서 이쪽으로).**

```
203.230.111.71   ping 10.07 ms 손실 0 · 50022/tcp OPEN        <- 정상
203.230.111.75   ping 100% 손실 · 50022 · 22 전부 닫힘        <- 아무것도 없다
나가는 방향      8.8.8.8 38.6 ms · 1.1.1.1 8.2 ms · DNS OK · ssh khu OK · 게이트웨이 2.38 ms
```

**★ 그런데 저장된 프로파일과 실제가 어긋나 있다. 이것이 진짜 위험이다.**

```
daq_gateway 의 저장된 주소   ipv4.addresses : 203.230.111.75/24     <- 파일 (04:13 수정)
실제 적용된 주소             IP4.ADDRESS[1] : 203.230.111.71/24     <- 살아 있는 것
```

프로파일만 .75 로 고치고 반영은 하지 않은 상태다. **재부팅하거나 NM 을 다시 적용하는
순간 .75 로 뜨고, 위에서 보듯 .75 는 밖에서 전혀 안 잡힌다.** 사용자가 겪은 "통신이
안 된다"가 바로 이 상태로 넘어갔던 순간일 가능성이 높다.

곁들여 — **꺼 둔 `enp0s31f6` · `enp1s0` 프로파일에도 `203.230.111.71/24` 가 그대로
박혀 있다.** 셋이 같은 주소를 갖고 있어 어느 하나라도 autoconnect 가 켜지면 충돌한다.

**고칠 것 (root 필요. 이 세션은 sudo 비밀번호가 없어 실행하지 못했다)**

```bash
# 저장된 주소를 살아 있는 값으로 되돌린다. 반영은 안 되므로 지금 연결이 끊기지 않는다
sudo nmcli connection modify daq_gateway ipv4.addresses 203.230.111.71/24
sudo nmcli connection modify daq_gateway connection.zone public   # DAQ 포트가 열리지 않게 못박는다
```

**★ `nmcli connection up` 을 지금 하지 말 것.** 원격 접속이 그 자리에서 끊긴다.
주소를 실제로 바꾸는 작업은 콘솔에서 할 것.

**1G 로 되돌릴 값어치는 없다.** §11.121 에서 바깥 경로가 약 145 Mbps 에서 막혀 있음을
실측했다. 1G 든 10G 든 그 위로는 못 간다. **지금 10G 포트에 붙어 있는 것은 손해가 아니다.**
결정해야 할 것은 속도가 아니라 **사이트 스위치가 어느 포트/MAC 에 .71 을 등록해 두었나**
하나뿐이다. 지금 밖에서 잘 닿으므로 등록은 새 포트로 맞춰져 있다.

```
옛 1G 포트 MAC   4c:d7:17:a7:f7:b8 (enp0s31f6)
지금 쓰는 MAC    44:49:88:0c:e3:14 (enp3s0f0)
```

#### 11.133 ★★ 저장소 서버는 살아 있는데 프레임이 한 장도 안 온다 — 우리 쪽 설정은 그대로다

처음에 "저장소 서버가 꺼져 있다"고 적었다. **사용자가 살아 있다고 알려 주어 다시 쟀고,
결론이 바뀌었다** — 서버는 살아 있고, **문제는 그 사이의 L2 경로다.**

**실측 — 상대에게서 오는 프레임이 0 이다**

```
enp3s0f1        10 Gbps · carrier up · rx_errors 0 · rx_crc_errors 0 · rx_dropped 0
port.rx_unicast     0        <- ★ 상대의 ICMP 는 한 장도 안 왔다
port.rx_broadcast   0        <- ★ 상대의 ARP 도 한 장도 안 왔다
port.rx_multicast  76        <- 무언가는 15초에 한 번쯤 멀티캐스트를 보낸다
커널이 본 RX        bytes 0 · packets 0 · mcast 0
tx_broadcast      111        <- 우리 ARP 는 나가고 있다
```

**이 수치가 "서버에서 여기로 핑이 간다"와 정면으로 어긋난다.** 유니캐스트·브로드캐스트가
부팅 이래 각각 0 이면 **그 핑은 이 포트로 도착한 적이 없다.** 다른 경로로 갔거나 다른
대상이었다고 보아야 한다.

**멀티캐스트만 76 장 오는 것이 실마리다.** 케이블 반대편이 죽어 있으면 0 이다. 살아
있으면서 유니캐스트·브로드캐스트를 한 장도 안 보내는 것은 둘 중 하나다.

```
A  반대편이 스위치다      LLDP/STP 같은 멀티캐스트만 흘린다. 그 VLAN 에 저장소 서버가 없다
B  반대편 호스트의 인터페이스가 IPv4 없이 UP 이다
        IPv6 MLD/RS 멀티캐스트만 내보내고, IPv4 가 없으니 우리에게 ARP 를 걸 일도 없다
```

**세그먼트를 훑어도 아무도 없다.** `10.0.0.{1,2,5,9,10,11,12,20,100,254}` 중 응답한 것은
**우리 자신(10.0.0.11)뿐**이다. IPv6 `ff02::1` 이웃탐색에도 우리만 답한다.

**공인망으로 우회할 수 있는지도 확인했다 — 안 된다.**

```
203.230.111.0/24 전체 훑기
   살아 있는 호스트   .1(게이트웨이) .2 .71(우리) .74 .100 .145
   2049 열린 곳       .71(우리 자신) · .100
   7777 열린 곳       없음        <- 저장소 서버의 ssh 포트다. 공인망에 없다
203.230.111.100    NFS 서버는 맞다 (mountd 892 · v2/3/4 · RTT 0.27 ms)
                   그러나 MAC 00:11:32 = **Synology**. §11.118 의 Rocky 9.6 서버가 아니다
                   export 목록도 우리에게는 비어 있다.  ★ 우회 경로가 못 된다
```

**★ 우리 쪽 설정은 §11.115 기록과 한 글자도 다르지 않다.**

```
storage10g   interface enp3s0f1 · autoconnect 예 · zone trusted
             ipv4.method manual · 10.0.0.11/24 · never-default 예
firewalld    trusted: enp3s0f1        (DAQ 포트를 막는 public 과 분리돼 있다)
sysctl       rp_filter · arp_ignore · arp_filter 전부 기본값. ip_forward 0
경로         10.0.0.0/24 dev enp3s0f1 뿐. §11.115 처럼 죽은 인터페이스가 가로채지 않는다
```

**즉 08-31 작업으로 바뀐 것은 공인망 쪽뿐이고**(온보드 1G -> enp3s0f0, 그리고 §11.132 의
.75), **저장소 링크의 우리 쪽 구성은 손대지 않았다.** 남은 것은 케이블이거나 상대편이다.

**★ 가장 값싼 판별 — 케이블을 저장소 서버 쪽에서 뽑아 본다.**

```
저장소 서버 쪽에서 그 DAC 를 뽑는다  ->  이쪽에서 cat /sys/class/net/enp3s0f1/carrier
   0 이 된다   -> 그 케이블이 정말 저장소 서버로 간다. 문제는 상대 인터페이스 설정이다 (B)
   1 그대로다  -> ★ 우리 f1 은 저장소 서버가 아니라 다른 것(스위치)에 꽂혀 있다 (A)
```

**저장소 서버에서 확인할 것 (순서대로)**

```bash
ip -br addr                          # 10.0.0.10 이 어느 인터페이스에 있나. 아예 없나
ip -br link                          # 10G 포트가 UP 인가
ethtool <10g> | grep -E 'Speed|Link detected'
ip route get 10.0.0.11               # ★ 핵심. 10G 포트로 나가는가?
                                     #   다른 인터페이스로 나가면 '핑이 된다'는 것은
                                     #   이 링크가 산다는 증거가 아니다
ping -c3 10.0.0.11 ; ip neigh show | grep 10.0.0.11
ethtool -S <10g> | grep -E 'tx_unicast|tx_broadcast|rx_unicast'
nmcli con show                       # 재부팅 뒤 프로파일이 autoconnect 로 올라왔나
```

**막혀 있는 것** — postrun(`production/LOG` 가 `/scratch/DAQ_LOG` 심볼릭 링크다) ·
dataflow 3단계 · monitor. 경희대 백업(2단계)은 공인망이라 **영향 없이 돈다.**
수집도 `/Data_ssd` 라 무관하다. `/Data_ssd` 여유 3.1T + `/data` 30T 이므로
**며칠은 버틴다.** 급하지 않다.

**★ fstab 에서 `nofail` 이 사라졌다.** §11.116 에서 넣어 둔 것이 되돌아가 있다.

```
지금    10.0.0.10:/data  /scratch  nfs  defaults 0 0
있어야  10.0.0.10:/data  /scratch  nfs  defaults,nofail,x-systemd.mount-timeout=30 0 0
```

서버가 안 잡히는 지금 이대로 재부팅하면 **부팅이 NFS 를 기다리며 늘어진다.**

**★ 해결됐다 — 원인이 둘이었고 30분 간격으로 하나씩 풀렸다.**

```
05:33:26   ping 응답 시작.  ssh store 성공 (nfs-server / ens6f1 UP 10.0.0.10/24 / /data 140T)
           그때까지 상대 인터페이스에 IPv4 가 붙어 있지 않았다
05:41 경   방화벽 존을 public -> trusted 로 바꾸자 NFS 가 열렸다
           그 전  111 · 892 · 20048 REJECT / 2049 만 OPEN
           그 뒤  showmount -e -> '/data *'   rpcinfo -> v3 · v4 ready
05:41      mount 성공.  nfs4 vers=4.2 rsize/wsize 1M · 140T · 86%
```

**★ 서버 프로파일 이름은 `ens6f1`(파일도 `ens6f1.nmconnection`)이고, 주소·게이트웨이·
`never-default` 는 처음부터 옳았다. 틀린 것은 `connection.zone` 이 비어 있던 것 하나뿐이다** —
비어 있으면 firewalld 가 기본 존(`public`)에 넣고, `public` 은 rpcbind(111)·mountd(892)를
막는다. NFSv4 는 2049 만 쓰므로 그때도 마운트 자체는 가능했다.

```bash
# 링크를 끊지 않는 순서 (con up 은 인터페이스를 내렸다 올려 ssh 가 끊긴다)
sudo firewall-cmd --permanent --zone=trusted --change-interface=ens6f1
sudo firewall-cmd --reload
sudo nmcli con mod ens6f1 connection.zone trusted      # 재활성화 뒤에도 유지
```

**★ 진단에서 값어치가 컸던 것 — 카운터를 종류별로 본 것.**

```
rx_unicast 0 · rx_broadcast 0        -> 상대의 ARP·ICMP 가 한 장도 안 온다 (IPv4 없음)
rx_broadcast 만 15초에 1장씩          -> 상대 인터페이스는 살아 있으나 주소를 못 찾는 중
rx_unicast 가 갑자기 +23             -> 그 순간 상대가 올라왔다
```

`ping` 만 보면 셋이 전부 "안 된다" 로 같아 보인다. **`ethtool -S` 의 종류별 카운터가
'상대가 죽었나 / 주소가 없나 / 방화벽인가' 를 갈라 준다.**
(2026-10-17: 같은 증상의 원인이 서버 IP 중복 할당이었다 → §11.220)

**★ 그리고 내 기록 스크립트에 버그가 있어 한 번 잘못 보고했다.** `PU=0` 으로 초기화한
뒤 `[ "$PU" = 0 ] && PU=$U` 로 첫 표본을 잡게 했는데, `rx_unicast` 가 계속 0 이라
**매 주기마다 기준선이 다시 잡혀** 변화가 영원히 안 잡혔다. 실제로는 브로드캐스트가
7분에 47장 오고 있었다. **0 이 정상값일 수 있는 변수를 '초기화 안 됨' 표시로 쓰지 말 것.**

#### 11.135 ★★ dataflow 가 마운트를 확인하지 않았다 — 루트를 채울 뻔했다

수집을 재개하고 pane 을 훑다가 잡았다. **`/scratch` 가 빠진 채로 3단계가 돌면
루트 파일시스템을 채운다.**

```
/scratch    마운트 아님. 루트(/) 위의 빈 디렉터리, 퍼미션 0777, 여유 137 G
stage3()    move_dir "$src" "$NFS/RAW/$rp"   <- 마운트 검사가 한 줄도 없다
런 하나     약 330 GB
keep_mid=0  이라 백업이 끝난 런은 곧바로 3단계 대상이 된다
```

rsync 는 그 자리가 원래 NFS 였다는 것을 알 방법이 없다. 그대로 두면 4316 의 백업이
끝나는 순간(약 4시간 뒤) 330 GB 를 루트로 쏟아붓고, **루트가 차면 DAQ 만이 아니라
시스템 전체가 멎는다.** 데이터가 사라지지는 않지만(§8 대로 대조 뒤에 지운다) 복구가
훨씬 비싼 사고다.

**고침 — `dest_mounted()` 를 만들고 1·3단계 첫 줄에서 검사한다.**

```bash
dest_mounted() {                     # $1 = 확인할 경로
   [ "${DATAFLOW_ALLOW_UNMOUNTED:-0}" = "1" ] && return 0
   mountpoint -q "$1" 2>/dev/null
}
```

1단계(`/Data_ssd -> /data`)에도 같이 넣었다. `/data` 가 빠지면 같은 사고가 난다.
목적지가 마운트가 아닌 구성을 일부러 쓸 일이 있으면 `DATAFLOW_ALLOW_UNMOUNTED=1`.

**검증**

```
/scratch -> 건너뜀   /data -> 진행   /Data_ssd -> 진행   override=1 -> 강제 진행
재기동 뒤 실제 동작 : [1] run 004317 : /Data_ssd -> /data  (7201 파일 / 약 331G) 로 정상 진행
```

**★ 갈아끼우는 순서에서 배운 것.** 돌고 있었으므로 §11.42 대로 임시 파일 + `mv` 로
바꿨는데, **그것만으로는 부족하다** — 돌던 인스턴스는 옛 inode 를 붙들고 있어
그대로 두면 몇 시간 뒤 가드 없는 3단계를 돈다(§11.70 에서 이틀을 그렇게 보냈다).
그래서 그 자리에서 재기동했다.

```
1  dataflow 셸 PID 에만 kill -TERM        trap 이 exit 130 이라 자식이 끝나면 빠진다
2  그런데 안 빠진다                        stage2 의 rsync 가 몇 시간짜리라 bash 가
                                           포그라운드 자식을 기다리는 중이다
3  backup-khu 와 그 rsync 에도 TERM        그제서야 셋 다 정상 종료
4  마커 확인                               .backup_done 이 안 생겼다 = 완료로 오인하지 않는다
                                           부분 전송은 원격의 .rsync-partial 에 남는다
5  pane 에서 재기동
```

**★ `--partial-dir` 의 부분 파일은 로컬이 아니라 받는 쪽에 생긴다.** 로컬에
`.rsync-partial` 이 없다고 진행이 날아간 것으로 읽지 말 것.

#### 11.136 run 4318 복구 — 그리고 `runcheck --fix` 가 다음 서브런의 carry 를 끊는다

```
전  FADC 147 / SADC 147 / Merged 145 / PRD 145 / badrun 2 (서브런 00147 격리됨)
후  FADC 147 / SADC 147 / Merged 147 / PRD 147            ★ 완결
```

**sub 00145** 는 `scripts/runcheck.sh --run 4318 --fix` 가 그대로 복구했다(carry 있음).

**★ 그런데 그 다음 서브런이 막혔다.** `--fix` 는 껍데기를 건너뛰고 매크로를 직접
부르므로(§11.52 이래의 우회법) **껍데기가 쓰는 merge 로그가 안 남는다.** 그 로그가
바로 다음 서브런의 carry 원천이라, 145 를 고치자마자 146 이 `carry=no` 로 손댈 수
없게 됐다. **도구가 자기 다음 걸음을 막은 셈이다.**

우회는 간단하다 — **145 의 merge 를 한 번 더 돌려 출력에서 carry 를 읽는다.** 매크로는
결정적이라(§11.64) 산출물이 같다.

```
final SADC = 146 · final SADC_evt = 840 · final before_SADC_trgnum = 8960399
```

**★ 더 중요한 발견 — 격리된 파일이 '앞 서브런의 merge' 에는 쓸 수 있다.**

sub 00146 은 자기 원본은 멀쩡한데 **다음 SADC(00147)가 격리돼 있어** merge 를 못 하는
`blocked` 상태였다(§5.9). 그 SADC 를 **복사해서**(원본은 badrun 에 그대로) 되돌리고
merge 를 돌렸더니 —

```
rc=0 · Total merged events = 59256 · final SADC = 147 · 81.4 MB (정상 크기)
AbsEvent 항목 59,256 · 이어서 PRD 76.4 MB 정상 생성
```

**부분 Merged 가 아니라 완전한 merge 였다.** `badrun.sh` 의 판정("ROOT 로 안 열린다")은
**그 서브런 자신의 산출물을 만들 수 있느냐**의 이야기이고, **앞 서브런이 필요로 하는
앞부분은 멀쩡히 읽힌다.** 잘림은 언제나 파일 끝에서 일어나기 때문이다.

**규칙 — `blocked` 서브런은 이렇게 살린다.**

```
1  격리된 다음 SADC 를 cp 로 되돌린다   (mv 가 아니다. badrun 원본을 남긴다)
2  앞 서브런의 merge 로그에서 carry 를 읽는다. 없으면 그 merge 를 다시 돌려 뽑는다
3  merge -> production
4  임시 복사본을 지운다                  badrun/ 은 손대지 않는다
5  runcheck 로 개수 대조
```

이로써 `is_processed()` 가 통과해 **run 4318 이 자동 이동 대상이 됐다.** `badrun/` 은
그대로 두었으므로 문제가 있었다는 사실은 목록에 영구히 남는다(§5.9).
`badrun.sh --scan --run 4318 --update-list` 로 목록도 병합 갱신했다(625 런).

#### 11.137 ★ 10G 링크 실측 — §11.117 이 비워 둔 자리를 채운다

`/scratch` 가 돌아온 김에, **후처리·이동이 실제로 도는 중에** 쟀다.

| 측정 | 옛 100 Mb | 지금 10G | 배수 |
|---|---|---|---|
| `/scratch` 읽기 | — | **508 MB/s** | — |
| `/scratch` 쓰기 (버퍼드 8M, fsync) | 7.7 MB/s | **504 MB/s** | **65** |
| RTT | 10.6 ms | **0.29 ms** | 37 |

§11.115 의 유휴 시 값(읽기 838 · 쓰기 534)보다 읽기가 낮은 것은 **postrun 3잡과
dataflow 가 동시에 돌고 있어서**다. 부하 중에도 500 MB/s 대를 유지한다.

**§11.117 의 표에서 산술로만 적어 둔 것들이 이제 실측으로 뒷받침된다** — 3단계
런당 12시간이라는 옛 전제는 무효이고, `--drop-merged` 를 켤 이유도 없다.
다만 **3단계가 끝까지 도는 것은 아직 못 봤다**(그때 `/data` 에 대상이 없었다).

#### 11.138 ★★ 감시자 밖의 그물 — `scripts/chainwatch.sh` (사용자 요청 C-8 · C-9)

같은 날 두 번, **고장 자체보다 '아무도 모른 채 지나간 시간'이 더 비쌌다.**

```
① /scratch 가 빠지자 postrun 이 죽었다.  알림 0.  사람이 pane 을 볼 때까지 몰랐다
     수집은 /Data_ssd 라 멀쩡했고 heartbeat 도 정상이라 감시자는 조용했다
② PMT HV 가 내려가 계수가 0 이 됐다.     알림 0.  rcterm 은 '정상 실행 중' 이다
     감시자의 stall 검사는 재시작만 되풀이해 런 번호만 태웠다 (4319 · 4320)
```

**감시자가 보는 것은 '수집이 도는가' 뿐이다.** 그 바깥을 보는 그물을 따로 놓았다.

```
chain_down   /scratch 마운트 · postrun · dataflow 중 하나가 없다
rate_low     수집은 도는데 ADC 별 계수율 최솟값이 문턱(기본 400 Hz) 아래다
```

**설계에서 신경 쓴 것 — 되돌리기 전에 읽을 것**

- **운용 중일 때만 본다.** tmux 세션 `daq` 도 없고 감시자도 없으면 사람이 일부러
  세운 것이다. **정비하는 사람에게 알람을 울리는 감시는 곧 꺼지게 된다.**
  세워 둔 동안에는 연속 카운터도 0 으로 되돌려, 다음 기동 때 곧바로 메일이
  나가는 일이 없게 했다.
- **합·평균이 아니라 ADC 별 최솟값.** 한 보드만 죽으면 합은 멀쩡해 보인다
  (§11.56 에서 `usb-recover.sh` 가 같은 이유로 같은 방식을 쓴다).
- **연속 2회여야 알리고, 이어지는 동안은 1시간에 한 번만.** 5분마다 같은 메일이
  오면 사람이 필터를 만든다. 그러면 감시가 없는 것과 같아진다.
- **warmup 180초.** 런이 막 뜨면 계수율이 정상적으로 0 이다. 로테이션마다
  거짓 경보를 내면 역시 무시당한다.
- **죽지 않는다.** heartbeat 가 없어도, 상태 파일을 못 써도 종료코드 0 이다.
  감시가 스스로 넘어지면 없느니만 못하다 (`daq-notify.sh` 와 같은 원칙).
- **`pgrep -f` 를 그대로 쓰지 않는다.** 저장소 경로에 `rcterm` 이 들어 있어
  자기 셸과 조상까지 잡힌다 (§11.67 · §11.119). 조상을 빼고 센다.
- **★ CLI 옵션이 params 파일보다 우선한다.** `usb-recover.sh` 는 반대 순서인데,
  거기서는 `--min-rate` 를 손으로 주고 시험하는 일이 잦아 **친 대로 동작하는**
  쪽을 택했다. 이 차이를 스크립트 머리 주석에 적어 두었다.

**메일 본문에 진단을 담았다.** 새벽에 받은 사람이 본문만 보고 움직일 수 있어야
한다. `rate_low` 본문은 **"보드보다 HV 를 먼저 의심하라"로 시작한다** — 오늘
그 순서를 거꾸로 밟아 30분을 헛되이 썼기 때문이다.

**검증 16종 — 하드웨어·실데이터·실메일을 전혀 건드리지 않았다.**

| 시험 | 결과 |
|---|---|
| `--status` (실 시스템) | 마운트·postrun·dataflow·계수율·카운터를 한 화면에 ✅ |
| gate off | 조용히 물러나고 카운터를 0 으로 ✅ |
| 정상 상태 | 알림 없음, 카운터 0 ✅ |
| chain_down 1회차 / 2회차 | 연속 1 은 침묵, 2 에서 알림 ✅ |
| 재알림 억제 | 즉시 3회차는 '알림 생략' ✅ |
| 해소 | '해소됨' 을 남기고 카운터 0 ✅ |
| rate_low (FADC 5 / SADC 980) | **최솟값 5.0 Hz 로 잡는다** — 합·평균이면 놓쳤다 ✅ |
| 정상 계수율 (1000/1000) | 조용 ✅ |
| warmup (daqtime 10) | 판정하지 않음 ✅ |
| heartbeat 오래됨 / phase=ending / 파일 없음 | 셋 다 판정하지 않고 exit 0 ✅ |
| params vs CLI 우선순위 | CLI 가 이긴다 ✅ |
| **cron 환경 (`env -i`)** | 정상. **환경변수가 없어 죽는 것이 cron 의 고전적 함정이다** ✅ |
| `daq-notify` 새 사건 2종 | ON 맵·파서·본문 안내까지 ✅ |

**§8 대로 별도 클론(`~/DAQ/work-c89`)에서 작업했다.** 운영 디렉터리는 run 4321 이
그 바이너리로 돌고 있으므로 `git pull` 만 한다.

**★ 배포할 때 하나 주의.** `daq-notify.sh` 는 감시자가 사건마다 부르는 파일이다.
`git pull` 이 그 자리를 덮어쓰므로, 사건이 나는 순간과 겹치면 §11.42 의 그
문제가 난다. 창이 아주 좁지만, **알람이 울리고 있지 않을 때 당길 것.**

#### 11.139 ★★ 4200번대 재처리 — 막고 있던 것은 데이터가 아니라 `DLY_THR` 로그였다

사용자 지시로 **4200 ~ 현재 구간을 전수 조사**했다 (읽기 전용, 원격 목록은 ssh 1회).

```
런 122 개   OK 59 · 후처리 결손 21 · 로컬에 없음 42
```

**후처리가 덜 된 실제 물리 런(onlbit=1)은 10 개이고, 그중 8 개가 경희대에 사본이 없다.**

| 런 | 시간 | FADC | PRD | 결손 | 경희대 백업 |
|---|---|---|---|---|---|
| 4219 | 105.9 h | 6,355 | 320 | 6,035 | RAW 6,355 **완료** |
| 4224 | 23.6 h | 1,416 | 1,225 | 191 | ★ 없다 |
| 4240 | 190.6 h | 11,437 | 9,206 | 2,231 | ★ 없다 |
| 4241 | 13.4 h | 804 | 0 | 804 | ★ 없다 |
| 4242 | 26.4 h | 1,586 | 0 | 1,586 | ★ 없다 |
| 4243 | 29.7 h | 1,782 | 0 | 1,782 | ★ 없다 |
| 4244 | 259.8 h | 15,589 | 0 | 15,589 | ★ 없다 |
| 4245 | 133.6 h | 8,017 | 0 | 8,017 | ★ 없다 |
| 4246 | 85.1 h | 5,104 | 0 | 5,104 | 부분 2,456 / 5,104 |
| 4280 | 1.1 h | 65 | 0 | 65 | ★ 없다 |

나머지 11 개(4233 4235 4236 4271 4273 4274 4276 4277 4279 4281 …)는 `onlbit=0` 이고
서브런이 1~19 개뿐인 시험·부팅실패 런이다.

**원시 파일은 10 개 런 전부 `FADC == SADC` 로 온전하다.** merge 를 막을 것이 없다.

#### ★ 그런데 재처리를 걸자마자 전부 `Producing FAILED (2초)` 로 쏟아졌다

merge 는 멀쩡히 되는데 production 만 2초 만에 죽는다. **§11.52 의 '0초 실패' 와
비슷해 보이지만 원인이 다르다.**

```
production_from_merged_v3_5v.cc(4280,0,...)
   terminate called after throwing an instance of 'std::out_of_range'
     what():  vector::_M_range_check: __n (which is 0) >= this->size() (which is 0)
```

`PRD/Run<런>_DLY_THR.log` 이 **없거나 비어 있었다.** production 매크로가 이것을 읽어
채널별 DLY/THR 벡터를 만드는데, 비면 첫 접근에서 그대로 죽는다.

```
4219 · 4224 · 4240   10 줄 정상   <- 이 셋만 PRD 가 일부라도 있는 이유다
4241 ~ 4246          ★ 파일 자체가 없다
4280                 ★ 있는데 0 줄
```

**왜 안 만들어졌나 — postrun 이 옛 자리만 보고 있었다.**

```bash
# scripts/postrun.sh (고치기 전)
local tcblog="$RAWROOT/../LOG/TCB_${rp}.log"     # = /scratch/LOG/TCB_<런>.log
```

**§11.103 에서 DAQ 로그를 `/scratch/DAQ_LOG/RAW_log/` 로 옮긴 뒤 그 자리에는
아무것도 없다.** 그래서 조건이 조용히 거짓이 되고, 아무 말 없이 넘어간 뒤
production 이 런 전체에 걸쳐 죽는다. `runcheck.sh` 의 `ensure_dly_thr` 도 같은
옛 경로를 보고 있었다.

**고침 — `find_tcblog()` 를 두 스크립트에 넣어 다섯 자리를 본다.**

```
<로그루트>/RAW_log/  ->  <로그루트>/RAW_log.old<최신부터>  ->  <로그루트> 평면
   ->  <RAW루트>/../LOG (옛 자리)  ->  /Data_ssd/LOG (수집 중인 런)
```

못 찾으면 **조용히 넘어가지 않고 무엇을 어디서 찾았는지 찍는다.** 이번에 원인을
찾는 데 시간이 걸린 이유가 바로 그 침묵이었다.

**재생 방법이 정확하다는 것을 먼저 확인했다** — `grep WJ <TCB로그>` 가 정상본
3 개(4219 · 4224 · 4240)와 **바이트 단위로 일치**한다. 그 뒤에 빠진 7 개를 만들었고,
run 4280 서브런 0 이 78 MB PRD 로 정상 생성되는 것을 보고 재개했다.

#### ★ 시험이 잡은 bash 함정 — `local a=$1 b="${a}"` 는 b 가 빈다

고친 `find_tcblog` 를 실제 런으로 시험하니 **전부 '못 찾음'** 이 나왔다. 코드가
아니라 한 줄의 문법이었다.

```bash
f() { local rp=$1 base="TCB_${rp}.log"; ... }   ->  base = 'TCB_.log'     ★
g() { local rp=$1; local base="TCB_${rp}.log"; } ->  base = 'TCB_004241.log'
```

**bash 는 `local` 의 낱말을 대입 전에 전부 전개한다.** `${rp}` 는 아직 비어 있다.
시험을 안 했으면 '고쳤다' 고 적어 두고 다음에 똑같이 막혔을 것이다.

#### 돌고 있는 것 (둘 다 재개 가능하고, 수집을 방해하지 않는다)

```
/Data_ssd/LOG/backup-priority.sh     경희대 백업. 백업 없는 런 우선, 작은 것부터
                                     RAW 만 보낸다 (PRD 는 RAW 에서 다시 만든다, §11.14)
                                     마커가 남으므로 끊겨도 이어진다
/Data_ssd/LOG/reprocess-priority.sh  재처리. 같은 순서. --from 0 으로 준다
                                     이미 있는 서브런은 postrun 이 stat 으로 건너뛰고,
                                     서브런 0 은 carry 가 (0,0,0) 이라 §11.68 위험이 없다
                                     nice 15 / ionice -c2 -n7 / --jobs 2
```

**실측 속도 — 서브런당 6~7초.** §11.108 의 13~20초보다 2~3배 빠르다. 그때는
`/scratch` 가 100 Mb 였고 지금은 10 G 다(§11.137). 결손 41,404 서브런 기준
**약 3일**, 산출물 약 6.5 TB (`/scratch` 여유 20 TB).

**★ `git pull` 은 돌고 있는 스크립트에 안전하다 — 실측했다.** git 은 파일을 제자리에
덮어쓰지 않고 **새 inode 로 만든다**(checkout 전후 inode가 달라지는 것을 확인).
그래서 돌던 bash 는 옛 inode 를 그대로 붙들고 §11.42 의 사고가 나지 않는다.
다만 **다음 실행부터** 새 코드가 적용되므로, 지금 도는 작업에는 반영되지 않는다.

#### 11.142 ★★ 여기서 이어받는다 — 2026-09-09 15:50 기준

**세션을 새로 열면 §0.0 다음에 이 절만 읽으면 된다.**

**★ 2026-12-29 04:2x 기준** (§11.266 · §11.265 이어서. 12-28 22:1x 블록 아래는 직전 기록)
- 수집 : **run 4503** 정상(04:09 sub 991 · 04:13 sub 995, ar 22.32 Hz, 다음 교체 12-29 11:37 경). 수집 무접촉.
- ★ **수집 현황 보드 소급 읽기 배치가 도는 중**(12-29 03:26:40 시작, `/Data_ssd/LOG/daqboard-backfill/`, 출력 `/scratch/RunSummary/board/`, 표식 `DONE1` · `DONE2`) -- 건드리지 말 것, **`DONE2` 전까지 외장하드 백업 회차를 띄우지 말 것**(§11.266). 구현 세 묶음은 가지에만 있다(A `d340657` · B `9a746fb` + 3 회전 수정 진행 중 · C `76c97d4`), 병합 · push 없음, 운영은 `dd724e6`. 질문 다섯은 설계 기본값으로 진행(오케스트레이터 판단).
- PMT 33 이 다시 오름 : `s_off50` 시간 평균 0.122(21 시) → 0.231(03 시), dqwatch ALARM(x4.2), 02:00 재알림 메일 rc=0. 원인 미확인(추정 : 접촉 불완전). `--ack` 안 함 · 메일 없음 (§11.265 이어서).

**★ 2026-12-28 22:1x 기준** (§11.265. 18:3x 블록 아래는 직전 기록)
- 수집 : **run 4503** 정상(22:00 무렵 sub 620 안팎, 다음 교체 12-29 11:37 경). 수집 무접촉, 알람 없음.
- PMT 33(ch13) 신호 케이블을 사용자가 21:25 경 재체결 : 문턱 아래 신호 몫 b 0.476 → 0.139 → 0.116(기준 0.048), dqwatch `S:P33:s_off50` ALARM → WARN(x1.2), 정상까지는 아님. 알림은 WARN 으로 열려 있고 `--ack` 안 함, 메일 없음. 현장 작업 기록 두 줄(둘째 줄 run 4504 표시는 오케스트레이터 판단).
- 12-29 로테이션 뒤 run 4504 의 PMT 33 첫 판정 확인(세션).

**★ 2026-12-28 18:3x 기준** (§11.264 이어서. 18:1x 블록 아래는 직전 기록)
- 수집 : **run 4503** 정상(18:33 sub 415, FADC ar 22.20 Hz, 다음 교체 12-29 11:37 경). 수집 무접촉, 알람 없음.
- 모니터링 페이지 : 설계 문서 갱신(`d1bdea3`)과 비공개 예시 페이지(Version 2)까지. **사용자 승인 + 질문 다섯 대기, 운영 설치 없음.** EventType 은 값으로 정해져 type 1 율만 보면 run 4237 · 4239 가 낮아 보인다(§11.264 이어서).

**★ 2026-12-28 18:1x 기준** (§11.264 이어서. 17:1x 블록 아래는 직전 기록)
- 수집 : **run 4503** 정상(다음 교체 12-29 11:37 경). 수집 무접촉.
- PC 밖 감시 양쪽 가동(구글 쪽 17:24 설치, 17:27 PC 가 확인, 10 분 주기 트리거 확인) · 첫 실제 1 차 진단 완료(18:00, 23 초 · 0.15 달러, '부터' 시각은 힌트) · 모니터링 페이지는 설계 초안만(승인 전, 운영 설치 없음).
- ★ 12-28 정정 : 아래 17:1x 블록의 'ar 19.5 Hz 안팎' 은 순간값, 평균은 22.2 Hz.

**★ 2026-12-28 17:1x 기준** (§11.264. 05:1x 블록 아래는 직전 기록)
- 수집 : **run 4503** 정상(17:06 sub 327, ar 19.5 Hz 안팎, 감시자 health OK, 다음 교체 12-29 11:37 경). 수집 무접촉.
- ✅ **배포 완료** : 운영 2f3caca(12:20:41) → bebe8af(13:36:10), 기준 276 개 전부 확정(넓어진 열쇠 19 = 미리 보인 목록), `triage_enable = 1`, 현장 작업 기록 세 줄, PC 밖 감시 PC 쪽 가동(cron `2-59/5`, seq 41 까지 OK). 이 기록 커밋의 운영 pull 은 §11.264 보고.
- 알림 중 : `S:P33:s_off50`(12-26 11:36 부터 ×8.3, 접지 않음) · 경고 : `S:P11:s_tag_med`(−13.9 % (산술), PMT 11 실제 감소). 12-29 확인할 것 : 로테이션 뒤 `dq_runqa` 메일(run 열 4504 한 줄 덕).
- 결정 대기 : 아래 표(구글 Apps Script 1 회 설치 · PMT 33 케이블 · PMT A 신호선 · PMT 11 현장 · 모니터링 페이지 제안 등).

**★ 2026-12-28 05:1x 기준** (§11.263 이어서. 아래 00:1x 블록은 직전 기록)
- 수집 : **run 4502** 정상(05:05 sub 1048, 다음 교체 12-28 11:35 경). 수집 무접촉. 운영에서 바뀐 것 없음(12-27 21:08 `on_watchdog_stale = both` 뒤로).
- ★ **여전히 배포 전, 사용자 승인 대기** : 통합 가지 `dq-integration`(`~/DAQ/work-integ`) HEAD `8de2c98`, 22 스위트 실패 0 + websummary 23/23, **검토 2 라운드 승인**, 운영 폴더 사본에서 배포 절차 사전 연습 통과(알림 · 메일 큐 · crontab 무변화). work-web main = origin/main = 운영 = `5266526`(병합은 `--no-ff`). 배포 순서 정본 `/Data_ssd/LOG/harness/20261228_orchestrator_dq-deploy-plan.md`. 덱 Version 22.
- 결정 대기 : 아래 표 맨 위 행들(배포 승인 A ~ D · PC 밖 장치 · PMT 11 현장 확인 · PMT A 신호선 작업은 사용자 확인 중) + 새 요청 '수집 일지' 화면(설계 제안 중, 만든 것 없음).

**★ 2026-12-28 00:1x 기준** (§11.263. 12-27 07:4x 블록 아래는 직전 기록)
- 수집 : **run 4502** 정상(00:01 sub 744, FADC ar 23.8 Hz, 다음 교체 12-28 11:35 경). 수집 무접촉.
- ★ **배포 전** : Hermes 인수인계 반영 코드(자료 품질 감시 개선 · 현장 작업 기록 · 알림 1 차 진단 · 통합 가지)는 전부 별도 worktree 에 있고 work-web `main` = origin/main = 운영 = `413632a`. 통합 가지 `dq-integration`(`~/DAQ/work-integ`, HEAD 1ac2e51)은 시험 도는 중 · 검토 전. 소급 시험 결과는 §11.263 ④, 사용자 승인 뒤 배포(§11.263 ⑨).
- 운영에서 바뀐 것은 하나 : 12-27 21:08 `on_watchdog_stale = mail → both`(감시의 감시 알림이 소리 알람까지, 백업 `config/notify.params.bak-20261227-wdsound`).
- 알림 중 : PMT 33 `S:P33:s_off50`(접지 않기로 함, 케이블 재체결은 이번 주 중) -- 6 시간 재알림 계속(12-28 00:00:03 rc 0, 책임자 1 명). 덱 `https://claude.ai/artifact/9TDHvHtXBesHaJUTSu723d`(26 장, Version 19).
- 곁들여 : PMT 11(판 11) 쪽 신호 −17 ± 2 %(12-10 → 12-26), 피크 시각 −2.1 ns -- 현장 확인(§11.263 ⑧).
- 결정 대기 : 아래 표 맨 위 행들(배포 승인 · 기준 재승인 · 1 차 진단 켜기 · PC 밖 장치 · PMT 11 현장 확인 · PMT A 신호선 작업은 사용자 확인 중).

**★ 2026-12-27 07:4x 기준** (§11.262. 04:1x 블록 아래는 직전 기록)
- 수집 : **run 4501** 정상(07:40 sub 1203, FADC ar 23.2 Hz, 감시자 health OK, 다음 교체 12-27 11:35 경). 수집 무접촉.
- 새 감시 둘 가동 : **감시의 감시**(06:33 운영 pull, 06:34 운영 표식, chainwatch `--status` 의 '감시의 감시' 표 열한 줄 정상) · **dqwatch**(07:15 운영 pull, 07:30:20 cron, 07:35 · 07:40 첫 회차 정상, 판정 범위 270/299 열쇠 90 %, 09:07 에 첫 일일 요약). 운영 반영 `bd8cb3c`(work-web = origin = 운영).
- 알림 중 : **PMT 33(SADC ch13, 판 7) `S:P33:s_off50`** 12-26 11:36 부터(기준 0.048 → 0.499, ×9.0). 메일 2 통(07:35 · 07:40, 책임자 1 명, rc 0). 기준 전부 **잠정**(사용자 확인 대기).
- 정정 둘 : PMT A 일그러짐 시작 = 06-14 14:36:41 (§11.262 ②) · PMT 33 첫 재발 = 12-13 07 시 무렵 (§11.262 ③). 전문가 목록 + 책임자에게 PMT 33 시작 시점 정정 메일 한 통 보냈다.
- 결정 대기 : 아래 표 맨 위 일곱 행(PMT 33 알림 접기 · 기준 확정 · 전문가 목록 확대 · PMT A 신호선 작업 · PC 밖 장치 · watchdog_stale 소리 · 자동 복구 계열) + 기존.

**★ 2026-12-27 04:1x 기준** (§11.261. 12-26 05:2x 블록 아래는 직전 기록)
- 수집 : **run 4501** 정상(12-27 03:42 sub 965 · 04:04 sub 987, FADC ar 22.98 Hz, 감시자 health OK, 다음 교체 12-27 11:35 경). run 4500 은 24 h 로테이션 정상 마감(1440/1440). 수집 무접촉. faultwatch 알림 없음.
- 분석 : **메인 검출기 자료 분석은 10 단계에서 마감**(12-27 사용자 "권고대로" : 추가 진단 진행 안 함 · DRAM 미정렬 굿런 4 개 유지, 굿런 v1 72 런 불변). 진행 중인 배치 없음.
- 덱 세 벌(비공개 Slides) : ① 과정편 24 장 https://claude.ai/artifact/TiGHdzHq7GwNTaBEF9HQBK · ② 주요사항편 17 장 https://claude.ai/artifact/78tYQ8EAE4QdJoEX5wa8u8 · ③ 수집·감시 발생 사항 16 장 https://claude.ai/artifact/AUofmANGbyx1Tab5CtpfJ8 · 원본 `/Data_ssd/LOG/analysis/slides-20261227/`.
- 결정 대기 : 아래 표(다음 진단 · DRAM 굿런 · GitHub push 행은 ✅) -- 나머지는 그대로.

**★ 2026-12-26 05:2x 기준** (§11.260. 04:1x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(05:03 sub 1047, FADC ar 22.90 Hz 안팎, 감시자 health OK 04:55, 다음 교체 12-26 11:35 경). 수집 무접촉.
- 분석 : 10 단계(진단) 완료 -- PMT A 파형 일그러짐은 M4 내내 일정, 두 채널 합 PSD 는 망가졌고 PMT B 단독 PSD 는 살아 있다(γ 손실 2.7 % 에 다중 중성자 prompt 47 %), ch0 국소 기준선 표식이 em1 대용보다 낫다, DRAM 미정렬 굿런 4 개 영향 안 보임(유지 권고), 3~5.9 MeV X1 뒤 prompt 는 대부분 γ 꼴이라 PSD 로 더 줄일 것은 수 %(후보를 다 합친 어림 약 1.0σ/99.4 일, 산술 · 추정 -- 판정 불변). **돌고 있는 분석 배치 없음 -- 다음은 사용자 결정.**
- 결정 대기 : 아래 표 새 행(PMT B 단독 PSD 후보 컷 · 다음 진단 진행) + 갱신된 행(DRAM 굿런 · 스키마 3 · 메아리 제거) + 기존.

**★ 2026-12-26 04:1x 기준** (§11.259. 02:4x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(감시자 health OK, 다음 교체 12-26 11:35 경). 수집 무접촉.
- 분석 : 9 단계(배경 예산) 완료 -- 메아리(큰 사건 뒤 1.9 µs 의 가짜 single)가 표준 선택의 IBD 효율을 16~19 % 깎고 있었다(g_echo 0.81~0.85), 원인은 06-14 19:41 부터의 PMT A(ch0) 파형 일그러짐(설정 · pedestal 은 그대로), 기대 관측 IBD 3~7 MeV 0.345 → 0.280 /일(배수 10.9 → 13.4, X1 5.8 → 7.1), X1 효율 0.9959 → 0.988, 3~5.9 MeV 긴 성분은 순서가 있는 쌍. 굿런 4 개(10.9 일)는 DRAM 0/8 로 시작. 10 단계(PMT A 일그러짐의 영향 · PMT B 단독 PSD · P6 DRAM 미정렬 런 대조)가 상한 묶음 안에서 진행 중.
- 결정 대기 : 아래 표 맨 위 새 행 셋(메아리 제거 채택 · 스키마 3 요건 추가 · DRAM 미정렬 굿런 4 개) + 06-14 PMT A 신호 경로 질문 + 기존.

**★ 2026-12-26 02:4x 기준** (§11.258. 01:1x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(02:33 sub 897, FADC ar 22.93 Hz, 감시자 health OK, 다음 교체 12-26 11:35 경). 수집 무접촉.
- 분석 : 8 단계(진단) 완료 -- 빠른 dt 성분 = 다중 중성자 사건이 multiplicity 를 새어 나온 것(DST 가 표식 뒤 150 µs 타겟 사건을 T_Singles 에서 뺌), X1 컷(효율 0.9959)으로 3~7 MeV 28 µs 꼴 배경 3.75 → 1.98 ± 0.35 /일, 기대 대비 10.9 → 5.8 배, 남는 것 = 빠른 중성자 + 긴 성분 3.7 /일. 8 단계 1 차 커널 결함(+24 쌍)은 고침, 7 단계 값 불변. 9 단계(배경 예산)가 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage9-background-budget.md`.
- 결정 대기 : 아래 표 맨 위 새 행 셋(X1 채택 · prompt 창 위 끝 · 스키마 3 요건 추가) + 기존.

**★ 2026-12-26 01:1x 기준** (§11.257. 00:3x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(01:03 sub 807, FADC ar 22.97 Hz, 감시자 health OK 00:55, 다음 교체 12-26 11:35 경). 수집 무접촉.
- 분석 : 7 단계 완료 -- 최종값 N_short 15.74 ± 0.89 / 3.75 ± 0.39 /일(3~7 MeV) 대 기대 관측 IBD 0.593 / 0.345 /일(효율 0.430, a 0.555), 배수 26.6 · 10.9, 99.4 일 유의도 0.66σ · 0.89σ, 3σ 에 배경(분산) 20.4 · 11.4 배 감소 필요. ★ dt 두 지수 맞춤의 관측 수 분산 가중이 합을 낮게 치우치게 해(오케스트레이터 쪽 결함) IRLS 로 교체, 5 · 6 단계 값 일부 정정. ★ '빠른 dt = 다중 중성자' 해석은 내림 -- prompt 5.9 MeV 이상 상관 쌍(7.77 /일, 25 %)은 단일 중성자 포획 꼴이 아니다. 8 단계(상관 쌍 둘레 진단)가 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage8-pair-neighbours.md`.
- 결정 대기 : 아래 표(`--adc-cut 120` · 배경 감소 방향 · n-H 지연 창 · n-Gd DT_MIN · 사건 단위 veto 손실 · 우발 추정법 · 기준선 veto · DST 스키마 3 외 기존 것). 원자로 on/off 시험은 메인 검출기로는 불가로 정리.

**★ 2026-12-26 00:3x 기준** (§11.256. 12-25 22:3x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(00:19 sub 763, FADC ar 23.00 Hz, 감시자 health OK 00:05, 다음 교체 12-26 11:35 경). 수집 무접촉.
- 분석 : 6 단계 완료 -- 기대 관측 IBD 0.41~0.53 /일(3~7 MeV 0.24~0.31) 대 28 µs 꼴 성분 15.1~16.7 /일(3~7 MeV 3.3~4.1), 배수 28~40 · 11~17, 99.4 일 유의도 0.45~0.9σ(통계만) -- 상관 쌍에서 원자로 IBD 를 가를 수 없다. 분석자 보고 다섯 대목은 오케스트레이터가 고쳐 읽음(효율 a 태그 띠 · N_short 맞춤 범위 · 칸 겹침 등). 7 단계(결과 정리 + 0~6 단계 종합 보고서)가 12-26 00:2x 에 같은 분석자에게 지시돼 진행 중(보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage7-summary.md`).
- 결정 대기 : 아래 표 맨 위 세 행(`--adc-cut 120` · 배경 감소 방향 · 원자로 on/off 시험 설계) + 기존.

**★ 2026-12-25 22:3x 기준** (§11.255. 18:1x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(22:11 sub 635, FADC ar 23.07 Hz, 감시자 health OK 22:05, 다음 교체 12-26 11:35 경).
- 분석 : 5 단계 완료 -- n-Gd 상관 쌍(U150 ③ 31.64 /일)의 28 µs 성분 약 14~15 /일 · 긴 성분 약 15 /일, n-H ③ U150 2-400 889.4 ± 24.7 /일 (ρ 직접 측정, 런별 규격화 필수). 6 단계(기대 신호 · 효율 · 계통 · 민감도, 22:15 지시) 진행 중(상한 묶음 안).
- 결정 대기 : 아래 표(n-H 지연 창 2-100 µs · n-Gd DT_MIN · 사건 단위 veto 손실 · 우발 추정법 채택 외 기존 것).

**★ 2026-12-25 18:1x 기준** (§11.254. 14:3x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(17:54 sub 378, FADC ar 23.28 Hz, 감시자 health OK 17:25, 다음 교체 12-26 11:35 경).
- 분석 : 4 단계 완료 -- 우발 = 가상 prompt + 고립 보정, n-H 상관 율 변형 ③ U150 889.0 ± 23.6 /일 · n-Gd 31.72 ± 0.63 /일. 5 단계(상관 쌍 · 배경 성분 · 효율 조각) 진행 중(상한 묶음 안).
- 결정 대기 : 아래 표(우발 추정법 채택 · 운영 지표 표 우발 편향 · n-Gd 틀 비교 · 기준선 veto · DST 스키마 3 · 시트 줄 순서 외 기존 것).

**★ 2026-12-25 14:3x 기준** (§11.253. 12:0x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(14:15 sub 159, FADC ar 23.38 Hz, 감시자 health OK 14:15, 다음 교체 12-26 11:35 경).
- 발행 : websummary 정상 복귀(13:38 last_run 4497, 다음 회차가 4498 · 4499 를 처리).
- 분석 : 3 단계 완료 -- 우발 추정 편향 k 확정(n-H T1 대 T5 차이 해소), veto 정의 권고 U150, 메모리 상한 묶음 안에서 anon 최대 1.33 GB. dst_m2 23 런 재생성 완료(21 런 완전 일치). 4 단계(single 스펙트럼 · 우발 배경)가 상한 묶음 안에서 진행 중.
- 결정 대기 : 아래 표(기준선 veto 정의 · 운영 지표 표 우발 편향 · DST 스키마 3 · 시트 줄 순서 외 기존 것).

**★ 2026-12-25 12:0x 기준** (§11.252. 10:3x 블록 아래는 직전 기록)
- 수집 : **run 4500** 정상(12-25 11:35:58~, `_all30_thr100_m4`, 12:0x sub 25 ar 23.5 Hz, DRAM 8/8, 다음 교체 12-26 11:35 경). 11:14~11:35 에 분석 3 단계 배치(상한 없음)가 메모리를 다 써 run 4498 이 exit 2 로 끊기고 감시자가 4499(DRAM 0/8)를 닫은 뒤 usb-recover 로 자동 복구(수집 공백 약 12 분, 4498 은 DB 채움 onlbit 1, 4499 onlbit 0).
- 규칙 : 무거운 계산은 `systemd-run --user --scope -p MemoryMax=… -p MemorySwapMax=0` 안에서(§8 · §10). 분석 3 단계는 상한을 건 뒤 재개 예정, dst_m2 재생성 배치와 websummary 10:27 회차는 진행 중(결과는 나중에).
- 분석 2b : 06-14 계단은 PMT A 만 약 +35 %(PMT B 그대로, 합 +12~13 %), 보정 g(t,E) · 닫힘 0.8 % · 1.2 % 확정, 샤워링 문턱 20000 NPE 가 포화 봉우리에 걸려 3 단계에서 다시 정의(§11.251 이어서).
- 결정 대기 : run 4498 onlbit · rcterm 재연결 · 감시자 정상 마감 시도 · 수집 별도 scope/systemd-oomd(아래 표) + 10:3x 블록의 것들.

**★ 2026-12-25 10:3x 기준** (§11.251. 12-24 19:0x 블록 아래는 직전 기록)
- 수집 : **run 4498** 정상(12-25 00:54~, `_all30_thr100_m4`, 12-25 10:2x sub ~565, 다음 교체 12-26 00:54 경). 수집 무접촉. 12-24 run 4497 은 24 h 로테이션 정상 마감.
- 감시 : faultwatch 는 12-24 22:50 ~ 12-25 08:30 에 9 시간 50 분 멈췄다가(알람 루프가 잠금 fd 상속) 복구, 수정본 1d8b0ce 배포(08:47). 정상 회차 중, 소급 판정으로 그 구간에 트리거 다중도 고장 징후 없음. PMT 33(ch13) 잡음은 12-25 06 시대 가라앉음(케이블 미조치, 재발 가능), 알림 메일 1 통(경과 설명, 13 주소 rc=0).
- 분석 : 1 단계 마무리(DST 18 개 검증, 굿런 v1 72 런 109.83 일, 지표를 동결 컷으로 재계산) · ★ 2 단계 결과 -- 06-14 저녁 타겟 이득 +13 % 계단, M4 안 약 7 % 변동(M4 의 MeV 눈금은 선원 교정보다 12~13 % 높음). 진행 중 : 2b(시간 의존 이득 보정) · 가드 이전 판 dst_m2 23 런 재생성(`/scratch/Analysis/main-v1/rebuild-m2/`, 완료 표식 `logs/SWAP_M2_DONE`).
- 모니터링 : 분석 헤더 프로필 배포(d7944c0, ops 기본). websummary 는 10:27 cron 회차부터 밀린 20 런(4478~4497)을 처리하기 시작(오래 걸림, 결과 확인 `tools/monitor/websummary.sh --status` · `/Data_ssd/LOG/websummary.log`).
- 결정 대기 : faultwatch late 문턱 · 06-14 HV/케이블 변경 여부 · 쌍 선택 컷 · 이득 보정 채택 · ojk 헤더 git 포함 · PMT 33 케이블 재체결 · push (아래 표).

**★ 2026-12-24 19:0x 기준** (§11.250. 12-14 05:0x 블록 아래는 직전 기록)
- 수집 : **run 4497** 정상(12-24 00:53~, `_all30_thr100_m4`, ~25.7 Hz, sub 1061 @ 18:35, 다음 교체 12-25 00:53 경). 12-14~12-23 run 4487~4496 은 24 h 로테이션 정상. 수집 무접촉.
- 분석 착수 : 런 분류 완료(`docs/RUN-CLASSIFICATION.md`, 메인 검출기 = run 3784~4379, 플라스틱 재배치 = 4380~). 메인 분석 1 단계 결과 -- 동결 헤더(`/scratch/Analysis/main-v1/frozen/essential-8b15280/`)로 기존 DST 재현 완전 일치, DST 단계는 새 헤더에 +0.35 % 뿐, 굿런 v0 GOOD 58 런 52.33 일 · CAUTION 26 런 61.00 일.
- ★ 진행 중 : DST 없는 9 런(run 4238~4246) 생성 배치 (PGID 2280088, 12-24 18:51:45 시작, 12-25 09~12 시 종료 예상(추정)). 확인 `cat /scratch/Analysis/main-v1/logs/batch.log`, 끝나면 `logs/DONE`.
- ★ run 4497 이 12-24 16 시 무렵부터 n=4,5 율 27~31 Hz · late 2~4.6 % 로 오름(알림 없음 -- ALARM 이 연속 2 묶음 아님, §11.250 ⑤). `scripts/faultwatch.sh --status`. ★ 19:3x 진단 : ch13(PMT 33, 판 7) 한 채널의 접촉·잡음 문제(12-19 오후부터 off50 49~51 %, 12-24 16 시부터 비트가 켜져 n=4,5 +6 Hz), 다중도 고장 아님 -- 현장 케이블 재체결 대기, 19:26 전문가 목록 + 책임자에게 메일 발송 (§11.250 이어서).
- ✅ 12-24 19:2x 사용자 결정 4 건 반영(§11.250 이어서) : 백업 제외 목록 run 4222~4379(서버 `backup_skip.txt` 159 줄) · 분석 헤더 = 동결본 기준선 · 굿런 v1 72 런 109.84 일 · 영광 이전 자료 = 전남대 황칠연구소(분류 `CNU`). PMT 33 문제는 전문가 목록 + 책임자에게 메일 발송(19:26, rc 0, 15 주소). 남은 것 : 케이블 재체결(현장) · DST 배치 완료 뒤 1 단계 마무리 · 모니터링 코드의 헤더 기본 경로 · 다음 백업 회차는 플라스틱 런을 옮김.

**★ 2026-12-14 05:0x 기준** (§11.249 이어서 04:50. 04:4x 블록 아래는 직전 기록)
- 수집 : **run 4487** 그대로 (12-14 00:48~, sub 243 @ 04:52, 다음 교체 12-15 00:48 경). 수집 무접촉.
- **3 번 재적용 완료 (04:49:53~04:50:06, 사용자 root `--apply 3 4 --lock sklee`)** : HV 어댑터가 hvnet 존(크레이트 192.168.0.39 -> 4527-4530 만 허용), public 에서 4527 제거, 바깥 소켓 0 개(크레이트 1 개 유지), sklee 잠금. 경희대 프로브 04:52 : 50022 OPEN · 4527~4530 닫힘. 노출 6 건 중 5 건 조치. 슬라이드 17 장으로 재작성(Version 5).
- 정정 : 바깥 소켓 '15 개' 중 1 개는 조사용 프로브(경희대 210.117.211.131) -- 낯선 주소는 14 개.
- 남은 것(사용자) : RustDesk 2FA · GECO 화면 HV 값 확인 · cheong/ojk 에게 통보 · fail2ban 규칙(하루 5 번) 결정 · ssh 키 전용(6 번, ojk 키 뒤) · polkit 창 취소.

**★ 2026-12-14 04:4x 기준** (§11.249 이어서. 00:5x 블록 아래는 직전 기록)
- 수집 : **run 4487** 그대로 (12-14 00:48~, ~23.6 Hz, sub 221 @ 04:30, 다음 교체 12-15 00:48 경). 수집 무접촉.
- 차단 스크립트 `harden2-root.sh --apply all` 을 사용자가 04:04 에 실행 : **1 fail2ban · 2 sshd(AllowUsers) · 4 휴면 계정 잠금 · 5 journald 영속 적용**, **3 방화벽은 안전장치로 멈춤**(HV 포트 4527 이 아직 인터넷에 열려 있다, 04:12 경희대 프로브). 고친 판(298 행)은 검토 승인, **재실행 대기** : `sudo bash /Data_ssd/LOG/security-20261213/harden2-root.sh --apply 3 4 --lock sklee`. frontend 의 남의 ssh 키 4 줄은 삭제 완료(5 줄 -> 1 줄). 슬라이드 19 장 https://claude.ai/artifact/PYtzjSNhWCVvzidqRTv15X.

**★ 2026-12-14 00:5x 기준** (§11.249. 12-09 01:0x 블록 아래는 직전 기록)
- 수집 : **run 4487** (12-14 00:48~, `_all30_thr100_m4`, ~23.8 Hz, DRAM 8/8 · USB 0, 다음 교체 12-15 00:48 경). 12-09~12-13 run 4482~4486 은 24 h 로테이션 정상(22.7~23.8 Hz).
- 채굴기 신고(메일 13 통)는 **감시 오탐** -- 채굴기 없음, 삭제한 것 없음. minerwatch 새 판 배포(386683f, 첫 cron 회차 해소·메일 0). **harden2-root.sh 적용 대기(사용자)** -- 열린 구멍 : ssh 비밀번호 로그인 · HV 포트 4527 · 휴면 계정 · RustDesk · 남의 키 · journald.

**★ 2026-12-09 01:0x 기준** (§11.248 이어서. 00:2x 블록 아래는 직전 기록)
- 수집 : **run 4482** (12-09 00:45~, 케이블을 다시 끼운 뒤, `_all30_thr100_m4`, ~21.5 Hz, DRAM 8/8 · USB 0, 다음 교체 12-10 00:45 경). ch13 이상 해소(비트 꺼짐 & S_ADC>50 35 -> 3 %). run 4481 은 HV 조작 뒤 40 분 만에 22 Hz 대로 복귀.
- 사용자 답을 기다리는 것 : ① 사용자 기록의 채널 번호 체계('PMT 33 = 채널 12') 와 무엇을 다시 끼웠는지 ② 판 7·8·9 가 판 1~6 과 방향 반대인 것(위치 재구성 영향). 메일 미발송.
**★ 2026-12-09 00:2x 기준** (§11.248 이어서. 12-08 23:0x 블록 아래는 직전 기록)
- 수집 : **run 4481** (12-08 23:52:56~, HV 30 채널을 23:49~23:52 에 원격으로 내렸다 올린 뒤, `_all30_thr100_m4`, ~25 Hz, DRAM 8/8 · USB 0, 다음 교체 12-09 23:52 경). HV 는 23:52 에 다시 올라 원래 상태. 사용자 질문 "HV 조작 여부" 의 답 : 단자 작업 때 HV 는 안 건드림.
- ★ 미상 증가분(+1.6 Hz)의 정체 : PMT 33(판 7, ch13) 의 빛/잡음 -- ch13 비트 꺼짐 & S_ADC>50 가 4478 1.35 % -> 4479 35 % -> 4481 30 %, 단자 작업 시각과 겹침. **사용자 현장 확인 대기**(실험실 조명 · 판 7 PMT 33 쪽 차광). 메일은 원인 확인 전이라 보내지 않음.

**★ 2026-12-08 23:0x 기준** (§11.248 이어서. 22:3x 블록 아래는 직전 기록)
- 수집 : **run 4480** (12-08 22:42:52~, 보드 재초기화(NOTICE + usbreset ×3, DRAM 8/8) 뒤, `_all30_thr100_m4`, ~23.4 Hz, 다음 교체 12-09 22:42 경). 재초기화 전후 율 그대로(23.0 -> 23.6 Hz) -> 단자 수리 뒤 증가는 실제 신호. 남은 것 : '안 낌' +1.6~2.1 Hz 원인(HV 조작 여부 사용자 답 대기).

**★ 2026-12-08 22:3x 기준** (§11.248. 16:xx 블록 아래는 직전 기록)
- 수집 : **run 4479** (12-08 21:23:32~, `_all30_thr100_m4`, ~23 Hz = n=4,5 21.2 + 뮤온형 1.08, DRAM 8/8 · USB 0, 다음 교체 12-09 21:23 경). PMT 10·23·21 신호 단자를 H7195 가운데(Anode output 1)로 옮겨 지연 해소(0 ± 3 ns). run 4470~4478 자료는 세 채널 시각에서 +211 · +207 · +220 ns 를 빼야 하고 신호가 작다. faultwatch 문턱 잠정 조정(`faultwatch_early_hz = 4:4.2:8.5 6:0.05:0.2`, skip 해제, 백업 `config/notify.params.bak-20261208-connfix`).
- 메일 : 발송 도구가 인증 거부를 rc 4 로 분류(25f29c1 배포), 보류 71 통은 '지난 상황' 으로 발송 완료, 재발 감시 공지와 단자 수리 보고 메일 발송(13 명).
- 남은 결정·확인 : ① faultwatch 잠정 문턱 12 묶음~하루 뒤 재확인 ② 미상 +1.6 Hz ③ PMT 23·21 비트(0.742 · 0.881) 재확인 ④ 정식 동굴 MPV 재측정과 스택 컷 갱신 ⑤ 분석 헤더 가/나/다 ⑥ 스택 정의 채택과 물을 것 5 개 ⑦ 4474 DST/시트 PRD(GB) ⑧ 외장하드 독(12-06 부터 USB 끊김 반복, 그대로) ⑨ `mail_auth_alarm` 을 켤지 ⑩ early 를 비로 판정하는 코드 변경.

**★ 2026-12-08 16:xx 기준** (§11.247. 12:5x 블록 아래는 직전 기록)
- 수집 : run 4478 그대로 (phase running, `_all30_thr100_m4` MTHRSM 4, ~14.5 Hz, 다음 교체 12-09 00:01 경). faultwatch cron 가동 -- `scripts/faultwatch.sh --status` (96 묶음 전부 OK). run 4474 재병합 완료 (PRD 203,251, runcheck 완결).
- 사용자 답을 기다리는 것 : ① ★ 분석 헤더 경로/내용 변경 -- (가) 새 트리 + DST 전 런 재생성 / (나) 옛 판 동결 / (다) 분석 담당자와 협의 (12-09 00:3x 부터 websummary 가 4477 에서 멎는다) ② 스택 정의 채택 여부와 물을 것 5 개 ③ PMT 10·23·21 현장 확인 (덱 https://claude.ai/artifact/2eQZ7SnfH5MW7uarodW4ug, 선 작업 전 chainwatch.hold) ④ ✅ Gmail 은 12-08 17:39 새 앱 비밀번호로 복구(큐 0, 밀린 34 통 발송). 남은 결정은 보류 71 통(`/Data_ssd/LOG/MAILQ/held-20261208`) 처분 · `send_mail.py` 535 오분류 수정 여부 · 새 알림 trigger_fault 전문가 공지 여부 ⑤ 저장소 서버 외장하드 독 (12-06 부터 USB 끊김 반복, 그대로) ⑥ 4474 시트 PRD(GB) 칸 · 4474 DST/metrics 재계산(헤더 결정 뒤).
- faultwatch 의 실물 고장 첫 동작은 아직 못 봤다. 메일은 12-08 17:39 에 복구돼 나간다.

**★ 2026-12-08 12:5x 세션 종료 시점** (사용자가 터미널을 닫았다. 같은 대화는 저장소 디렉터리에서 `claude --continue` 또는 `claude --resume 6351e126-d44e-468b-8830-aa9b91891b5d` 로 이어진다. 상세는 §11.246)
- 수집 : run 4478 (12-08 00:01:50~, `_all30_thr100_m4` = MTHRSM 4 · SADC THR 100x30, ~14.5 Hz, DRAM 8/8, 다음 교체 12-09 00:01 경). run 4477 은 12-07 00:01:14 ~ 12-08 00:01:03, onlbit 1, nfadc 1,217,868, 14.1 Hz, 로테이션 exit 0. 12-08 12:5x run 4478 sub 700~759 : n<4 0 Hz · n4~5 12.89 · n6 0.58 · n≥7 1.07 Hz (n = 켜진 SADC 채널 수) → 12-05 같은 트리거 고장 징후 없음.
- 사용자 답을 기다리는 것 : ① fault-watch.sh 정기 실행·알람 여부 ② run 4474 재병합 (sub 998~1133, 94,209 사건) ③ MTHRSM 4 분석에 쓸 수직 스택 판과 '판 켜짐' 정의 ④ PMT 10·23·21 (ch15·22·25) 케이블·경로 현장 확인 — 동굴에서만 ~210 ns 늦다 ⑤ GitHub push (`git -C ~/DAQ/work-web push origin main`) ⑥ Gmail 앱 비밀번호 (메일은 /Data_ssd/LOG/MAILQ 에 쌓이는 중).
- ★ 저장소 서버 외장하드 독 : 12-06 21:21 부터 약 35 초마다 USB 끊김·재연결을 되풀이한다 (dmesg 'Device offlined - not ready after error recovery', 12-08 12:52:34 에도 계속). 두 하드 미마운트, 백업은 12-06 22:14·22:15 code=1 로 멎은 채 (원본 무손실). 현장에서 독 전원·케이블 확인 → 하드별 smartctl → e2fsck -f 뒤 재마운트 (root, 사람).
- 세션 임시 파일 사본 : `/Data_ssd/LOG/harness/scratch-20261208/` (rise · swap 매크로와 출력, 기록 페이지 편집 원본 rene-page.html). understand-anything 플러그인은 꺼 두었다 — 새 세션에서는 Bash 훅 오류가 뜨지 않아야 한다.

**돌고 있는 것 (건드리지 말 것)**

```
수집       ★★★★★★★★★★★★★ **12-26 11:35 부터 run 4501 (`_all30_thr100_m4`, ~23.0 Hz, 12-27 04:04 sub 987 health OK, 다음 교체 12-27 11:35 경; run 4500 24 h 정상 마감 1440/1440, §11.261)**. 이하 직전 — **12-25 11:35 부터 run 4500 (`_all30_thr100_m4`, ~23.4 Hz, DRAM 8/8, 다음 교체 12-26 11:35 경; run 4498 은 11:25 에 분석 배치 OOM 으로 끊김, §11.252)**. 이하 직전 — ★★★★★★★★★★★ **12-25 00:54 부터 run 4498 (`_all30_thr100_m4`, 다음 교체 12-26 00:54 경, PMT 33 잡음은 06 시대 가라앉음, §11.251)**. 이하 직전 — ★★★★★★★★★★ **12-24 00:53 부터 run 4497 (`_all30_thr100_m4`, ~25.7 Hz, 다음 교체 12-25 00:53 경, 16 시 무렵부터 n=4,5 율 상승 진단 중, §11.250)**. 이하 직전 — ★★★★★★★★★ **12-14 00:48 부터 run 4487 (~23.8 Hz, 다음 교체 12-15 00:48 경, 4482~4486 정상 로테이션, §11.249)**. 이하 직전 — ★★★★★★★★ **12-09 00:45 부터 run 4482 (케이블을 다시 끼운 뒤, ch13 이상 해소, ~21.5 Hz, 다음 교체 12-10 00:45 경)**. 이하 직전 — ★★★★★★★ **12-08 23:52 부터 run 4481 (HV 30 채널 원격 off/on 뒤, ~25 Hz, 다음 교체 12-09 23:52 경, ★ PMT 33 빛/잡음 -- 사용자 현장 확인 대기)**. 이하 직전 기록 — ★★★★★★ **12-08 22:42 부터 run 4480 (보드 재초기화 뒤, ~23.4 Hz, 다음 교체 12-09 22:42 경, 율 그대로)**. 이하 직전 기록 — ★★★★★ **12-08 21:23 부터 run 4479 동굴 실험실, PMT 10·23·21 단자 수리 뒤** (`_all30_thr100_m4`, ~23 Hz, 다음 교체 12-09 21:23 경, 4478 은 20:55:43 마감 exit 0 · 14.63 Hz · PRD 1254/1254 완결, §11.248). 이하 직전 기록 — ★★★★ **12-07 00:01 부터 run 4477 동굴 실험실, MTHRSM 4** (`_all30_thr100_m4`, 30 채널 THR 100 · MTHRSM 4, ~14 Hz (n=4 11.7 · n=5 0.68 · n≥7 1.05), 24 h 로테이션, 다음 교체 12-08 00:01 경, DRAM 8/8 · USB 0, 되돌리기 `config/rcterm.params.bak-20261207a` + `config/rundesc.txt.bak-20261207`, 분석은 수직 스택의 모든 판이 켜진 사건만, §11.246 이어서 12-07). 이하 직전 기록 — ★★★ **12-06 22:24 부터 run 4476 동굴 실험실** (보드 재초기화 뒤, `_all30_thr100_m6`, ~1.3 Hz, **12-07 00:00 까지**; 00:00 예약 전환(`/Data_ssd/LOG/switch-m4-20261207-0000.sh`)으로 run 4477~ MTHRSM 4 `_all30_thr100_m4`, rundesc 교체, 되돌리기 rcterm.params.bak-20261207a; 12-05 13:43 부터 FADC 계수율이 1.4 -> 30~50 Hz 로 올라 run 4474 PRD sub 999~1439 가 빔, run 4475 는 12-05 23:39 ~ 12-06 22:15 37.6 Hz 완결, §11.246). 이하 직전 기록 — ★★ **12-04 23:37 부터 run 4474 동굴 실험실, 케이블 수리 뒤** (PMT 1/11 입력 원위치 + PMT 17 케이블 교체, `_all30_thr100_m6`, ~1.45 Hz, 24 h 로테이션, 다음 교체 12-05 23:37 경, 새 감시자(settle-max 300 s) · 새 postrun(lag 6), DRAM 8/8 · USB 0 · 배선 표 정상, 되돌리기 rollback/ 사본 · rcterm.params.bak-20261204a; 4470~4473 은 12-04 폐기 -> /Data_ssd/DISCARDED/20261204-cable-problem, §11.245 이어서). 이하 직전 기록 — ★ **12-04 12:53 부터 run 4473 동굴 실험실** (산속, 야외에서 ~1 km; 30 채널 THR 100 · MTHRSM 6 = `_all30_thr100_m6`, 야외 4454·4455 와 같은 파일; ~1.6~1.7 Hz (n≥6 ~1.4 Hz), 24 h 로테이션, 다음 교체 12-05 12:53 경 — **배포 전이면 그 로테이션에서 run 4471 같은 부팅 실패 + 꼬리 손실이 날 수 있다(추정)**; 되돌리기 rcterm.params.bak-20261204a; 4470·4472 는 사용자 지정 30 값; §11.245). 이하 직전 기록 — ★ **12-01 17:12 서버 이전으로 전원 내림 준비 완료** (수집·postrun·dataflow·외장하드 백업 정지, tmux daq 닫음, hold 유지 — 전원 내림·복구 순서 §11.244). 이하 직전 기록 — ★ **11-30 22:28 부터 대기** (강풍으로 VETO 배열이 틀어짐, run 4469 마감 exit 0 · 416.0 Hz · PRD 1043/1043 완결, `chainwatch.hold` 남김 -- 지우면 30 분 안에 자동 재개, rcterm.params = `_userthr20261125`, 배열 변화는 11-29 01:08 부터, §11.243). 이하 직전 기록 — ★ **11-26 21:5x 현재 run 4465 수집 중** (11-26 05:04 부터, 같은 `_userthr20261125` 설정, ar 422 Hz, 다음 교체 11-27 05:04 경; 4464 는 24 h 완주 422.7 Hz · onlbit 1 · PRD 1440/1440, §11.241). 이하 직전 기록 — ★ **11-25 05:15 현재 run 4464 수집 중** (11-25 05:04 부터, `_userthr20261125` = 사용자 지정 SADCT THR 30 값 `227 252 303 …` · MTHRSM 6, ar 424 Hz, 다음 교체 11-26 05:04 경, 되돌리기 rcterm.params.bak-20261125a, §11.241; 4463 은 마감 exit 0, 456.1 Hz). 이하 직전 기록 — ★ **11-23 23:1x 현재 run 4462 수집 중** (11-23 17:44 부터, `_pidfix_all30_thr100_m6_pmt20thr60`, ar 458 Hz, 다음 교체 11-24 17:44 경; 4459·4460·4461 24 h 완주 458.0 · 453.1 · 453.1 Hz, onlbit 1; 란다우 3부는 §11.240, 설정 무변경). 이하 직전 기록 — ★ **11-21 21:5x 현재 run 4460 수집 중** (11-21 17:43 부터, `_pidfix_all30_thr100_m6_pmt20thr60`, ar 455.5 Hz, 다음 교체 11-22 17:43 경; 4457·4458·4459 24 h 완주 459.7 · 460.5 · 458.0 Hz, PRD 1440/1440, onlbit 1; 란다우 v2 분석은 §11.238, 설정 무변경). 이하 직전 기록 — 수집       ★ **11-18 17:43 부터 run 4457 수집 중** (`_pidfix_all30_thr100_m6_pmt20thr60` = m6 에서 Type B2 PMT 20 (CID 30 · ch29) 만 THR 60, 나머지 30 채널 THR 100 · MTHRSM 6, ~459 Hz, 24 h 로테이션, 다음 교체 11-19 17:43 경; 되돌리기 config= 를 `_all30_thr100_m6` 로; 경희대 백업 계속 꺼짐, §11.236). 이하 직전 기록 — **11-16 21:52 부터 run 4454 수집 중** (`_pidfix_all30_thr100_m6` = 30 채널 THR 100 · MTHRSM 6, 전 PMT HV ON, 4416·4417 과 같은 파일, ~454 Hz, 24 h 로테이션, 다음 교체 11-17 21:52 경; 되돌리기 rcterm.params.bak-20261116a; 차광 뒤 m2 오전 폭주 없음(예비), 채널별 판정 대기; 경희대 백업 계속 꺼짐, §11.235). 이하 직전 기록 — ★ **11-15 15:57 부터 run 4452 수집 중** (`_pidfix_all30_thr100_m2` = run 4423 과 동일, 30 채널 THR 100 · MTHRSM 2, 판 7 HV ON · 사용자 차광 효과 확인 중, ~7.2 kHz, 24 h 로테이션, 다음 교체 11-16 15:57 경; 위험 창 11-16 07~10 시; 경희대 백업 계속 꺼짐; `chain_min_rate` · `recover_min_rate` 100 복귀, §11.234). 이하 직전 기록 — ★ **11-14 21:08 부터 run 4451 수집 중** (`_all30`이 아닌 `_pidfix_all100` = Type A 판 1~9 ch0~17 THR 100 · MTHRSM 18, Type B 500000, ~59 Hz, 24 h 로테이션, 다음 교체 11-15 21:08 경; `chain_min_rate`·`recover_min_rate` 20 (설정 바꾸면 100 복귀); 되돌리기 rcterm.params.bak-20261114a, §11.233). 이하 직전 기록 — **11-12 16:24 부터 대기 상태** (run 4450 사용자 지시로 마감, exit 0, 6,675.6 Hz, 23 h 51 m, PRD 1431/1431 완결; `chainwatch.hold` 남김 — 지우면 30 분 안에 자동 재개; rcterm.params = `_p7off`, §11.232 이어서 11-12). 이하 직전 기록 — ★ 11-11 23:0x : run 4450 (11-11 16:33 부터, `_p7off`, 24 h 로테이션 4447 → 4448 → 4449 → 4450 전부 정상 완주 1440/1440, 다음 교체 11-12 16:33). 빛샘 추이는 4449 까지(§11.232 이어서). 이하 직전 기록 — ★ 11-09 02:50 : run 4447 밤새 정상(sub 552, 6.7 kHz, 알림 0), 다음 교체 11-09 16:32. 시트 등재는 로컬 원장 우선(§11.231). 이하 직전 기록 — ★★★★★★★★★★★★★★★★★ run 4447 (11-08 16:32 부터, 새 감시자 `--no-events-limit=2` + 새 chainwatch 벽시계 warmup(34cbdbf 배포, §11.230), `_all30_thr100_m2_p7off`, ~6.4 kHz, 24 h 로테이션, 다음 교체 11-09 16:32; run 4446 은 15:51~16:32 정상 마감). 이하 직전 기록 — ★★★★★★★★★★★★★★★★ run 4446 (11-08 15:51 부터, `_all30_thr100_m2_p7off`, ~6.75 kHz, 24 h 로테이션, 다음 교체 11-09 15:51; 11-08 09:19 run 4440 FADC USB 오류 -> 1 회째 PDU 재투입 뒤 4440~4445 가 0 사건으로 6 h 32 m 공백, 2 회째 재투입(`usb-recover.sh --force-power-cycle`)으로 재개, §11.230). 이하 직전 기록 — ★★★★★★★★★★★★★★★ run 4438 (11-06 09:19 부터, `_all30_thr100_m2_p7off`, ~6.7 kHz, 24 h 로테이션; run 4437 은 09:18 케이블 작업 중 FADC USB 이탈 exit 2 -> 감시자 restart 로 47 초 만에 재개, §11.229; 운영 `chain_tailfinish = 1` -- 비정상 종료 런의 꼬리를 chainwatch 5 분 회차가 마감, `scripts/tailfinish.sh --status`; 드릴 중에는 플래그 `/Data_ssd/LOG/drill.active`). 이하 직전 기록 — ★★★★★★★★★★★★★★ run 4433 (11-05 21:54 부터, `_all30_thr100_m2_p7off`, ~6.5 kHz, 24 h 로테이션, 다음 교체 11-06 21:54, §11.228; 12:00 예약 정지 뒤 9 h 54 m 공백은 chainwatch 가 사람이 세운 감시자를 안 되살려서였고 `chain_sup_restart_manual = 1` 로 고침 -- 세워 둘 땐 `touch /Data_ssd/LOG/chainwatch.hold`). 이하 직전 기록 — ★ **11-05 18:2x 배포(§11.228) 뒤에도 대기 상태 -- 재기동 뒤 드릴(docs/AUTONOMY-DRILL.md)을 하고, 감시자 첫 기동 로그의 `autonomy :` 줄과 첫 런의 `DRAM check` 줄을 볼 것.** 이하 직전 기록 — ★★★★★★★★★★★★★ **11-05 12:00 부터 대기 상태** (run 4432 사용자 예약 지시로 마감, exit 0, 6,820.8 Hz, 22 h 53 m, PRD 1373/1373 완결; rcterm.params = `_all30_thr100_m2_p7off`; 다음 런 사용자 결정, §11.227). 이하 직전 기록 — ★★★★★★★★★★★★ run 4432 (11-04 13:06 부터, `_all30_thr100_m2_p7off`, ~6.3 kHz, 24 h 로테이션, 다음 교체 11-05 13:06, 30 kHz 가드 `ratestop-20261103b.sh` 18:00 까지, §11.227; run 4431 24 h 완주 1440/1440 완결, 6,485 Hz). 이하 직전 기록 — ★★★★★★★★★★★ run 4431 (11-03 13:06 부터, `_all30_thr100_m2_p7off` = THR 100x30 중 판 7 ch12·13 만 500000 · MTHRSM 2, 판 7 HV OFF, ~6.0 kHz, 24 h 로테이션, 다음 교체 11-04 13:06, 30 kHz 순간 감시 11-04 18:00 까지, §11.227; run 4430 은 판 7 THR 100 인 채 시작해 onlbit 0). 이하 직전 기록 — **11-03 12:33 부터 대기 상태** (run 4429 사용자 지시로 마감, exit 0, 663 Hz, 59 분, PRD 60/60; rcterm.params = `_all30_thr200_m4`; 다음 런은 사용자 결정, §11.227). 이하 직전 기록 — run 4429 (11-03 11:34 부터, `_all30_thr200_m4` = 30 ch THR 200 · MTHRSM 4, ~666 Hz, 24 h 로테이션, 다음 교체 11-04 11:34, §11.227; run 4423 은 일출 뒤 판 7 빛샘으로 09:24 41.7 kHz 포화 → 10:29 FADC USB 이탈 사망, PDU 재투입 + usbreset 으로 복구, 4428 은 thr100_m2 99.6 kHz 라 1 초 만에 정지; 순간 30 kHz 정지 감시 `ratestop-20261103.sh` 16:00 까지). 이하 직전 기록 — run 4423 (11-02 16:25 부터, 18:37 일몰 뒤 6.8 kHz (−1.5 %), 판 7 몫 2.4 % 로 평탄 — 빛샘 확정, 내일 일출(06:55) 뒤 재상승 감시; `_all30_thr100_m2` = 30 ch THR 100 · MTHRSM 2, ~7.05 kHz, 24 h 로테이션, 다음 교체 11-03 16:25, 판 7 몫 3.8 % 이나 낮 재상승 주의 -- 4419 는 13:27 에 109 kHz, §11.227; 4422 는 4 분 런, THR 150 파일은 미적용). 이하 직전 기록 — run 4421 (11-02 14:42 부터, `_all30_thr200_m2` = 30 ch THR 200 · MTHRSM 2, ~2.9 kHz, 24 h 로테이션, 다음 교체 11-03 14:42, 판 7 짝 ~30 %, §11.227; THR 100→200 · MTHRSM 4→2 는 사용자 지시 "rate 가 기대보다 낮다"). 빛샘 덱은 15:07 에 4417 낮 창 최종(§11.226 15:07 단락, Version 6). 이하 직전 기록 — run 4420 (11-02 13:38 부터, `_all30_thr100_m4` = 30 ch THR 100 · MTHRSM 4, ~962 Hz, 24 h 로테이션, 다음 교체 11-03 13:38:05, §11.227; 4417 `_m6` 은 13:22 마감, 4418 `_m4` 시험 4 분, 4419 `_m2` 는 판 7 빛샘으로 108 kHz 라 15 초 중단 — 4418·4419 시트 제외 여부는 사용자 결정 대기). 이하 직전 기록 — ★★★★★ run 4417 (11-02 00:54 부터, `_all30_thr100_m6`, ~455 Hz, 24 h 로테이션, 다음 교체 11-03 00:54, §11.225; 정전 뒤 PDU 전원 재투입 + usbreset 3 회 + HV 채널 ON 으로 복구, 공백 10 h 05 m). 이하 직전 기록 — ★★★★ **11-01 14:49 부터 대기 상태** (정전 — 비 + 멀티탭 속 달팽이 + 물방울 쇼트(사용자 확인)로 PC·저장소 서버 다운, 11-02 00:02 재부팅. run 4416 은 13 h 20 m 에서 중단, DB 마감·00800 격리 완료. 보드 NOTICE 가 TCB TIMEOUT 으로 두 번 실패 -> 전원 재투입 필요, 감시자 미기동. rcterm.params = `_all30_thr100_m6`, §11.225). 이하 직전 기록 — run 4416 (11-01 01:29 부터, `_all30_thr100_m6` = 30 채널 THR 100 · MTHRSM 6, 뮤온 데이터, ~447 Hz, 24 h 로테이션, 다음 교체 11-02 01:29, rcterm.params 백업 .bak-20261101b, §11.224). 이하 직전 기록 — run 4415 (11-01 01:22 부터, `_all30_thr200_m6` = 30 채널 THR 200 · MTHRSM 6, 뮤온 데이터, ~408 Hz, 24 h 로테이션, 다음 교체 11-02 01:22, §11.224; 보드는 00:38 PDU 전원 재투입 + usbreset 2 회로 복구, 4410~4414 는 5 분 조명 런). 이하 직전 기록 — **11-01 00:31 부터 대기** (rcterm.params = `_all30_thr500_m2` ★ 시험용 — 물리 런 전에 반드시 교체; 보드는 usbreset 뒤 확인 런 TIMEOUT 1 건으로 불합격 상태, 다음 부팅 전 usbreset; run 4409 boot failed onlbit 0, §11.223). 이하 직전 기록.
수집       ★ **10-31 21:49 부터 대기 상태** (run 4405 사용자 지시로 마감, exit 0, 284.1 Hz, 14 h 14 m; rcterm.params = `_typeB_3`; VETO 현장 점검 중 — 전원 재투입 시 §11.119 절차, 재기동은 사용자 결정, §11.222). 이하 직전 기록 — run 4403 (10-29 07:35 부터, `_typeB_3` = B1+B2 ch18~29 THR 100 · MTHRSM 4, ~284 Hz, 24 h 로테이션, 다음 교체 10-30 07:35, §11.222). 이하 직전 기록 — **10-25 16:10 부터 대기 상태** (run 4402 사용자 지시로 마감, exit 0, 102.1 Hz; rcterm.params = `_all100_noveto5_m12`; 다음 런은 사용자 결정, §11.222). 이하 직전 기록 — run 4400 (10-22 17:07 부터, `_noveto5_m12` = Type A 8 패널 중 6 패널 AND(MTHRSM 12), ~102 Hz, 24 h 로테이션, 다음 교체 10-23 17:07, §11.222). 이하 직전 기록 — run 4399 는 15:00 예약 정지.
수집       ★ run 4397 (10-20 13:43 부터, `_all100_noveto5` = Type A 8 패널(ch8·9 제외) THR 100 · MTHRSM 16, ~58 Hz, 24 h 로테이션, 다음 교체 10-21 13:43, §11.222). 이하 직전 기록 — **10-20 13:36 부터 대기 상태** (run 4396 사용자 지시로 마감, exit 0, 56.1 Hz, 9 h 58 m; rcterm.params = `_pidfix_all100`; 다음 런은 사용자 결정, §11.222). 이하 직전 기록 — ★★★★★★★★ run 4394 (10-18 03:37 부터, `_pidfix_all100` = Type A ch0~17 THR 100 · MTHRSM 18, ~57 Hz, 24 h 로테이션, 다음 교체 10-19 03:37, §11.220). 이하 직전 기록 — **10-18 03:33 부터 대기 상태** (run 4393 사용자 지시로 마감, exit 0, 40.1 Hz; rcterm.params = `_typeB_2`; 다음 런은 사용자 결정, 재기동 시 설정 확인, §11.220). 이하 직전 기록 — run 4393 (10-17 12:23 부터, `_typeB_2` = B2 ch24~29, ~40 Hz, 24 h 로테이션, 다음 교체 10-18 12:23, §11.220). 이하 직전 기록 — 10-17 12:18 부터 **대기 상태** (run 4392 사용자 지시로 마감, exit 0; rcterm.params = `_typeB`; 다음 런은 사용자 결정, §11.220). 이하 직전 기록 — run 4392 (10-16 20:16 부터, `_typeB` = B1 ch18~23, ~40 Hz, 24 h 로테이션, 다음 교체 10-17 20:16, §11.220; 4391 은 20:13 마감 exit 0). 이하 직전 기록 — run 4391 (10-16 16:51 부터, `_typeB_2`, B2 ch24~29 만 HV, ~40.7 Hz, 24 h 로테이션, 다음 교체 10-17 16:51, §11.220; run 4390 은 ch18~29 HV 전부 켜진 잘못 받은 런). 이하 직전 기록 — 16:48 대기 상태  (run 4390 을 사용자 지시로 subrun 30 에서 종료, rcterm.params = `_typeB_2`; 다음 런은 사용자 결정 — 재기동 시 설정 확인). 이하 직전 기록 — run 4390 (10-16 16:16 부터, `_typeB_2` = ch24~29 만 THR 100 · MTHRSM 6, ~40 Hz, 24 h 로테이션, 다음 교체 10-17 16:16, §11.220; run 4389 는 HV 미인가라 0 사건 · onlbit 0). 이하 4388 줄은 직전 기록 — run 4388 (10-16 15:32:48 부터, `_mid3_pidfix_typeB` 설정 — Type B 3 장 6 채널 AND (MTHRSM 6, ch18~23 만 THR 100), 24 h 로테이션, ~43 Hz 가 정상, 다음 로테이션 10-17 15:32:48, §11.220). 이하 4387 줄은 직전 기록
수집       ★ run 4387 (10-16 09:04 부터, `_mid3_pidfix` 설정 2 h 런, 감시자 `--run-length 2 --max-cycles 1`, 11:04 뒤 **대기 상태** — rcterm.params 는 pidfix 그대로, 재기동 시 주의) (§11.219). 이하는 직전 기록. 4386 은 09:03:40 마감
수집       ★ run 4384 (10-16 01:09 부터, 24 h 로테이션, 4383 은 MTHRSM 16 10 분 런, §11.217). 설정 = _mid3 (MTHRSM 18), 계수율 ~57 Hz. 이하 4382 줄은 직전 기록
수집       run 4382 (10-15 23:53 부터, 개활지 우주선 시험, 설정 = VETO_test_9layers_v2_mid3.config (원본과 FADCT 1→3 한 줄 차이), SADC THR 100×18 + 500000×12, TCB MTHRF 4·MTHRSM 18·SWF/SWSM 0 1 0 0, ~57 Hz 가 정상, chain_min_rate 1, §11.215). ★ /scratch 미마운트라 postrun 정지. 아래 4344 줄은 옛 기록
수집       run 4344 (09-11 15:56 부터, 24h 로테이션). ch1·2·17·22·23 = 100 이 적용된 첫 런, ~1055 Hz (§11.178 · §11.179)
           ★ 로테이션 직후 FADC USB 오류가 두 번째(09-09 · 09-11) — 4342·4343 실패, usbreset ×2 로 복구.
             다음 로테이션(09-12 15:56)을 지켜볼 것. 케이블·허브 점검 대상. veto-check-4344.log 가 패널 반응을 남긴다
           ★ 다음 로테이션(09-11 15:47)에서 chainwatch 가 'rotate' 를 책임자에게만 보내는지 볼 것 (§11.177 사고의 재검증)
           tmux attach -t daq
후처리     ★ 12-06 : run 4474 PRD sub 999~1439 빔 (SADC 처리 지연으로 FADC 579,164 대 SADC 203,328, 재병합 여부 사용자 결정), run 4475 FADC = SADC = Merged = PRD 1357 완결 (§11.246). 이하 직전 — ★ 12-04 23:01 부터 새 postrun(`--lag 6 --jobs 3 --poll 20`, config/postrun.params, pane %3) — 4474 서브런 1~11 PRD 967 / FADC 968 (옛 postrun 은 24~60 %), 서브런 0 은 merge 매크로 문제로 PRD 0 (§11.245 이어서). 옛 postrun 사본 rollback/postrun.sh.pre-lowrate. 동굴 4470~4473 은 폐기. 이하 직전 — ★ 12-04 낮 : 옛 postrun(pid 784501)이었고 4470·4472 PRD 는 불완전. 이하 직전 — 12-01 17:10 정지 (서버 이전, 다시 띄우기는 `scripts/daq-tmux.sh`, §11.244). 이하 직전 — postrun --follow --jobs 3 --lag 3  (★ 4432 완결 1373/1373 (11-05 12:03, badrun 0), ★ 4431 완결 1440/1440 (11-04 13:1x, badrun 0), ★ 4403~4405 완결(4405 꼬리 854/854, 10-31), 4400~4402 완결(4402 꼬리 1383/1383, 10-25), 4398·4399 완결(4399 00076 격리, 10-22 17:0x), 4396 완결(00598 격리, 10-20 13:4x), 4394·4395 완결. 이하 — 4393 완결(10-18 03:3x, FADC 910 = PRD 910). 4392 완결(00962 격리, 10-17 12:2x). 10-16 17:07 재기동. /scratch 는 10-17 22:4x 부터 정식 마운트(10.0.0.10, nofail), postrun 22:48 재기동, 4380~4391 전부 PRD 완결, §11.220)
이동       ★ 12-01 17:10 정지 (서버 이전, §11.244). 이하 직전 — dataflow --follow  (M단계 = Merged 청소 포함, keep_merged=5) ★ backup=off (11-14 21:14 부터 경희대 백업 중단, pid 665772, 되돌리기 backup_enable=1, §11.233)
분석 배치   ★ 12-29 03:26 부터 수집 현황 보드 소급 읽기 배치(`/Data_ssd/LOG/daqboard-backfill/backfill.sh`, 동결 사본 `~/DAQ/work-board-frozen`에서, 8 G 묶음 · nice 15, 로그 `backfill.log` · `steps/`, 표식 `DONE1` · `DONE2`, 출력 `/scratch/RunSummary/board/`) -- 건드리지 말 것, DONE2 전 외장하드 백업 회차 금지 (§11.266). 이하 직전 — ★ 12-27 04:1x : 없음 -- 메인 분석은 10 단계에서 마감(사용자 결정, §11.261), 덱 세 벌 작성은 슬라이드 작업이고 배치가 아니다. 이하 직전 — ★ 12-26 05:2x : 10 단계 종료(§11.260, anon 최대 5.86 GB, 04:08 상한 묶음 안 메모리 초과 종료 1 건 -- 그 프로세스만, 수집 무영향), 남은 묶음 0, 진행 중인 것 없음. 이하 직전 — ★ 12-26 04:1x : 9 단계 종료(§11.259, 고친 커널 72 런 anon 최대 2.56 GB, 남은 묶음 0). **10 단계 = PMT A 파형 일그러짐의 영향 · PMT B 단독 PSD · 에너지 시험 · P6 DRAM 미정렬 런 대조, 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage10-pmtA-distortion-psd.md`**. 이하 직전 — ★ 12-26 02:4x : 8 단계 종료(§11.258, 쌍 커널 고친 판 anon 최대 2.20 GB · 1 차 판 2.23 GB, 남은 묶음 0). 9 단계(배경 예산)가 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage9-background-budget.md`. 이하 직전 — ★ 12-26 01:1x : 7 단계 완료(§11.257, 묶음 anon 최대 0.76 GB). 8 단계(상관 쌍 둘레 진단)가 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage8-pair-neighbours.md`. 이하 직전 — ★ 12-26 00:3x : 6 단계 배치 종료(쌍 커널 22:23~00:02 anon 최대 3.01 GB, 선원 mode 2 DST 23:20 anon 1.46 GB, 남은 묶음 0). 7 단계(결과 정리)가 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261226_monitor-analyst_main-stage7-summary.md` (§11.256). 이하 직전 — ★ 12-25 22:3x : 5 단계 배치 종료(쌍 커널 18:04~21:45, anon 최대 3.02 GB, 남은 묶음 0). 6 단계가 상한 묶음 안에서 진행 중(§11.255). 이하 직전 — ★ 12-25 18:0x : 4 단계 배치 종료(15:08~17:24, anon 최대 1.58 GB, 남은 묶음 0). 5 단계(상관 쌍 · 배경 성분 · 효율 조각)가 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/<작성일>_monitor-analyst_main-stage5-correlated-pairs.md` (§11.254). 이하 직전 — ★ 12-25 14:2x : 3 단계 배치 · dst_m2 재생성 · after-rebuild 전부 종료(남은 묶음 0). 4 단계(single 스펙트럼 · 우발 배경)가 상한 묶음 안에서 진행 중, 보고서 예정 `/Data_ssd/LOG/harness/20261225_monitor-analyst_main-stage4-singles-accidentals.md` (§11.253). 이하 직전 — ★ 12-25 : DST 배치(4238~4246)는 08:18:21 에 18 작업 rc=0 로 끝남. 진행 중 : 가드 이전 판 dst_m2 23 런 재생성 `/scratch/Analysis/main-v1/rebuild-m2/` (09:25 시작, 약 28,000 서브런, 끝나면 `logs/SWAP_M2_DONE`) · 분석 2b 이득 보정(보고서 예정 `/Data_ssd/LOG/harness/20261225_monitor-analyst_main-stage2b-gain-correction.md`, §11.251). 이하 직전 — ★ 12-24 18:51:45 `/scratch/Analysis/main-v1/code/batch-dst.sh` (PGID 2280088, 워커 4, run 4238~4246 의 DST mode 0·2 생성, 끝나면 `logs/DONE`, `logs/batch.log`, §11.250)
재처리     /Data_ssd/LOG/reprocess-old42.sh  A·B 두 갈래   옛 런 21개 (§11.153)
백업       ★ 12-09 16:18 회차 종료(code=3, RENE-RAW-016 · RENE-PRD-013, 런 196 개 남음, 서버 원장 확인), 세션 없음 · 하드 미마운트(12-24). **다음 차례가 run 4222~4231 부터라 M4(메인 IBD) 구간을 서버에서 옮겨 간다 -- 띄우기 전에 `store:~/sykim/backup_log/backup_skip.txt` 결정 확인 (§11.250)**. 이하 직전 — ★★ **15 회차까지 끝남 (12-05 21:56 종료, RENE-RAW-015 · RENE-PRD-012 가득, 사용자 통보)** — 다음은 새 하드 두 장 + 사용자 지시. (12-06 22:15 서버 backup_log 에 PRD 세션 시도가 `/backup_hdd_2` 유령 마운트(장치 사라짐/read-only)로 code=1 종료한 기록이 있다 — 가득 찬 하드가 아직 마운트된 채인 것으로 보이나 확인 못 함, 뽑기 전 `sudo umount`.) 이하 직전 기록 — ★ **14 회차 중단 (12-01 17:09, 서버 이전)** : RAW-014 Z4ZC59B7 가득 (09:54 code=3, 런 242 남음) · PRD-011 Z4ZCA0WG 는 004099 전송 중 TERM (원본 무손실, 그때까지 23,140 파일 · 1154.2 GB). 이어가기는 §11.244. 이하 직전 기록 — ★ **12 회차 종료 (11-24)** : RAW 세션(RAW-012 Z4ZBZE1E, /backup_hdd) 11-24 01:07 시작 → 12:56 종료 code=3 (런 892 개 남음), PRD 세션(PRD-009 Z4ZCAPYK, /backup_hdd_2) 12:57 시작 → 23:33 종료 code=3 (하드 소진, 런 1,037 개 남음, 옮김 125 · 실패 0). 라벨은 cron 이 RENE-RAW-012(370 런 15,677 파일 1865.6 GB) · RENE-PRD-009(126 런 8,399 파일 1865.6 GB) 로 자동 부여, 시트 back_up_hdd_log 2,879 행(11-25 04:37 기준 pending 0). 세션 없음 — 다음은 새 하드 두 장 + 사용자 지시. ★ 두 하드는 11-25 05:2x 현재 아직 마운트돼 있다(sdb1 /backup_hdd · sdc1 /backup_hdd_2, 뽑기 전 `sudo umount`). RAW-012 Z4ZBZE1E 는 시작 전에 ext4 로 다시 포맷돼 UUID 가 c59407e6-3bc4-408c-8f8b-d6d1cf81745e 다 (§11.240 의 ext3 bfa87b84 는 옛 값, backup_log · disks.tsv · lsblk 일치). 이하 직전 기록 — ★ 12 회차 대기 (11-23 22:33~36 사용자가 빈 하드 두 장 마운트 : /backup_hdd Z4ZBZE1E ext3 · /backup_hdd_2 Z4ZCAPYK ext4, 세션 없음 — 시작은 사용자 지시 대기, §11.240). 11 회차는 11-14 01:51 종료 code=3 (RAW-011 WFL19BTF 가득, 남은 런 1,249; RAW-011 은 11-23 22:30 저널 끊김 → 다시 꽂으면 e2fsck -f). 이하 직전 기록 — 11 회차 진행 중 (11-13 15:21 시작, 하드 1 장 RAW-011 WFL19BTF ext3 · /backup_hdd · code9 --only raw · pid 77880 · 50M · 런 108 개 1.70 TB · 약 12~13 h, §11.232 이어서 11-13). PRD 하드 1 장 필요(--only prd, RENE-PRD-009 예정). 10 회차는 10-21 11:53 종료 (RAW-010 ZK206K3B · PRD-008 Z4ZCA14T 가득). 9 회차는 10-18 22:05 종료.
           옛 하드 26 장 라벨·시트 (§11.187~188, docs/BACKUP-DISKS.md). 시트 자동 등재 cron 37분 (§11.184). 독 이탈 이력 (§11.180)
감시       ★ faultwatch 는 12-25 08:47 부터 수정본(알람 fd 상속 수정, 1d8b0ce, 잠금 30 분 막힘이면 faultwatch_stuck) — 12-24 22:50~12-25 08:30 정지 뒤 복구, 정상 회차 중 (§11.251). 이하 직전 — ★ faultwatch (12-08 16:03 cron `*/10`, `scripts/faultwatch.sh`, 상태·표 `/Data_ssd/LOG/faultwatch/`, 알림 trigger_fault 는 전문가+책임자 · faultwatch_stuck 은 책임자만, 알림만 하고 자동 복구는 없음, §11.247)
감시       ★ dqwatch (12-27 07:30 cron `*/5` + 09:07 `--digest` 요약, `scripts/dqwatch.sh --status`, 작업 폴더 `/Data_ssd/LOG/dqwatch/`, 기준은 run 4483 · 4230 로 잠정, 알림은 책임자만 7 일 시운전 -- 지금 알림 중 PMT 33 한 열쇠) · 감시의 감시 (12-27 06:34 운영 표식 · 표식 폴더 `/Data_ssd/LOG/watchdog/`, `chainwatch.sh --status` 의 '감시의 감시' 표 열한 줄 정상)
감시       ★ 12-28 배포 : dqwatch 개선판(기준 276 개 확정) · 현장 작업 기록 `scripts/fieldlog.sh` · 알림 1 차 진단 `scripts/triage.sh`(`triage_enable = 1`) · PC 밖 감시 `scripts/extwatch.sh`(cron `2-59/5`, 구글 쪽 Apps Script 는 사용자 설치 대기) (§11.264)
감시       ★ 12-27 21:08 부터 `watchdog_stale` 이 소리 알람까지(운영 `on_watchdog_stale = both`, §11.263). 새 감시 코드(자료 품질 개선 · 현장 작업 기록 · 1 차 진단)는 배포 전 -- 운영 dqwatch 는 아직 413632a 판
감시       동굴 대 야외 자동 재비교 v3 `/Data_ssd/LOG/cave-20261203/v3/wait-and-compare3.sh` (pid 1854973, 4474 6 h · 12 h · 런 끝 +30 분, swap 0, 12-08 23:41 종료; v2 는 폐기 런 기준이라 무효) · 재생 도구 `replay/cave-replay.sh <런> [--upto N]` (§11.245) · 배열 지표 (판1+판2)&판11 / 판11 AND — 정상 ≈ 0.155, 틀어진 뒤 0.124~0.128, `/Data_ssd/LOG/wind-20261130/wind-count2.sh` (§11.243) · PMT 18·33 시간별 MPV (`/Data_ssd/LOG/mpvwatch/mpvwatch.sh`, cron :22, 0.85 배 2 h → 책임자 메일, `--status`, §11.242) · veto-check-4457 (`/Data_ssd/LOG/veto-check-4457.sh`, 비교 4455 · 4454, §11.236) · 시트 원장 `/Data_ssd/LOG/sheetledger` (`python3 tools/sheetlog/sheet_ledger.py --status`, §11.231) · chainwatch cron 5분 (런 교체 rotate/resumed 메일 포함, §11.172) · sheetlog 매시 07분 (시트 그리드 자동 확장) · mailq-send 5분
           · 11-16 : veto-check-4454.sh (PRD 12 개 뒤 veto-history, 비교 4417·4453, §11.235)
           · 11-15 : veto-check-4452.sh + 분 단위 기록기 ratelog-4452.sh (→ lightleak-20261031/ratelog_4452.tsv, 11-17 18:00 종료, §11.234)
           · backup-sheetlog 매시 37분 (외장하드 기록 시트, §11.184)
           · netsync */5 (11-05 신설, 망 단절·복귀 감지와 로컬 큐/시트 밀어주기, §11.228) · 멈춤 파일 /Data_ssd/LOG/chainwatch.hold (있으면 자동 재기동 없음)
발행       ★ 12-25 13:38 websummary 정상 복귀(런 4478~4497 처리, last_run 4497, 시트 25 행 · 그림 63/63). 이하 직전 — ★ 12-25 websummary 는 09:27 까지 dst-build exit 1(분석 헤더), d7944c0 배포 뒤 10:27 cron 회차부터 밀린 20 런(4478~4497) 처리 시작(오래 걸림, `websummary.sh --status`). 이하 직전 — tools/monitor/websummary.sh  ★ 09-10 03:55 부터 cron 매시 27분, publish=1 (§11.176).
                시트 = GoodRuns 문서의 DAQ_runsummary 탭(gid 511745186, ★ 0 금지) · 그림 = 드라이브
                RENE_DAQ/rene-runsummary-png-20 의 20 장(내용 교체). metrics_source=dst, last_run=4388(10-19 03:20, 4389 격리 뒤 03:27 회차가 전진).
                monitorcuts : trend_xmin_date 2026-08-15 · lihe_enable 0 (10-19, §11.222)
                상태 : tools/monitor/websummary.sh --status · 로그 /Data_ssd/LOG/websummary.log
웹 표      ★ DST 출처 표는 만들어졌다 : /scratch/RunSummary/web/summary_dst.html (53 행)
                + bg_trend_*.png 6장. metrics_summary.tsv 80 행 (40 런 × 2 채널).
                legacy 출처 표(summary.html)는 websummary.sh 가 ibd-summary 단계(PRD 재독,
                몇 시간)를 마쳐야 나온다. 로그 /Data_ssd/LOG/websummary.log
```

**상태 보는 법 — 전부 읽기 전용**

```bash
cat /Data/LOG/rcterm.hb                 # 수집
scripts/chainwatch.sh --status          # 후처리 사슬 · 계수율
scripts/mailq-send.sh --status          # 저장소 서버가 보낸 메일 큐
scripts/faultwatch.sh --status           # 트리거 다중도 고장 감시 (동굴, cron */10, §11.247)
tail -2 /Data_ssd/LOG/reprocess-old42-{A,B}.log
ssh store 'ps -eo pid,lstart,args | grep -E "data_backup|storage-backup" | grep -v grep'
ssh store 'tail -c 400 ~/sykim/backup_log/code9.log | tr "\r" "\n" | tail -3'
scripts/dqwatch.sh --status           # 자료 품질 감시 (마지막 회차 · 알림 중 · 런 QA · 잠정 기준 · 판정 못 함, cron */5, §11.262)
scripts/extwatch.sh --status          # PC 밖 감시 (마지막 성공 · 연속 실패 · 구글 쪽 확인 N 분, 망에 안 닿음, §11.264)
scripts/triage.sh --status            # 알림 1 차 진단 (켜짐 · 상한 · 지난 24 시간 호출, §11.264)
scripts/fieldlog.sh list --last 5     # 현장 작업 기록 (§11.264)
tools/monitor/websummary.sh --status    # 웹 서머리 게이트·last_run (cron 미설치라도 읽힌다)
```

**최근에 크게 바뀐 것 열** (자세한 것은 각 절)
§11.266         ★★ 12-29 : 수집 현황 보드(모니터링 페이지) 승인(12-28 22:2x) -> 구현 세 묶음 A `d340657` · B `9a746fb`(3 회전 진행) · C `76c97d4`(승인) 가지에만, 소급 읽기 배치 03:26 부터 도는 중(동굴 끝, 야외 10 분 단계 진행), 질문 다섯은 설계 기본값(오케스트레이터 판단), 배포 전
§11.265 이어서  ★ 12-29 04:1x : PMT 33 `s_off50` 시간 평균 0.122 → 0.231, dqwatch 다시 ALARM(x4.2), 02:00 재알림 rc=0, 원인 미확인(접촉 불완전 추정), 메일 없음
§11.265         ★★ 12-28 21:25 경 PMT 33(ch13, 판 7) 신호 케이블 재체결 : `s_off50` 0.476 → 0.139 → 0.116(기준 0.048), ALARM → WARN, 정상 아님 · fieldlog 두 줄(run 4504 표시는 오케스트레이터 판단) · 메일 없음, 12-29 run 4504 첫 판정 확인
§11.264 이어서  ★ 12-28 18:1x~18:3x : 모니터링 페이지 설계 문서 갱신(`d1bdea3`) · 예시 그림 10 장 비공개 페이지 · `EventType` 은 값으로 정해진다(run 4237 · 4239 type 1 율이 낮은 것은 type 3 몫 0.535 · 0.605, type 1 + 3 은 이웃과 같다) · 승인 + 질문 다섯 대기, 운영 설치 없음
§11.264 이어서  ★ 12-28 17:2x~18:0x : PC 밖 감시 구글 쪽 설치 완료(첫 실행은 함수 선택이 `decide` 라 TypeError, `setup` 으로 해결) · 양쪽 확인 · 첫 실제 1 차 진단(18:00, 23 초 · 0.15 달러) · 모니터링 페이지 설계 초안(승인 전)
§11.264         ★★★ 12-28 : 승인 → 통합 가지 배포 두 번(운영 2f3caca · bebe8af) · 기준 276 개 전부 확정(넓어진 열쇠 19 개 = 미리 보인 목록) · 1 차 진단 켬(23 시간 중복 막기, 시험 호출 0.168 달러) · 현장 작업 기록 세 줄(run 4504 표시는 오케스트레이터 판단) · PC 밖 감시 extwatch PC 쪽 가동(구글 쪽 Apps Script 는 사용자 1 회 설치) · 하네스 스킬 반영 · 교훈 : 배포도 개입이다
§11.263 이어서  ★ 12-28 05:1x : 통합 가지 검토 2 라운드 승인(HEAD 8de2c98, 22 스위트 실패 0) · 운영 폴더 사본에서 배포 절차 사전 연습(seed 한 번 18 분 11 초 · 200 서브런 조각 셋 약 6 분씩, 지문 바이트 동일) · 고친 배포 순서(--no-ff · 옛 지문을 옆으로 · seed 조각) · 넓어지는 열쇠 19 = Type B 17 + Type A 2 · 덱 Version 22. ★ 여전히 배포 전, 승인 대기
§11.263         ★★ 12-28 00:1x : Hermes 인수인계 반영 -- 자료 품질 감시 개선(f_dist · 기준 통일 · 흩어짐 바닥 · 런 QA) · 현장 작업 기록 · 알림 1 차 진단 · 통합 가지, **전부 배포 전**. 소급 시험 : 6 사건 중 5 는 운영 판도 같은 시각, 정상 흔들림 메일 9 통 → 0, DRAM 0/8 34 런 일치. 운영 변경은 watchdog_stale 소리 알람 하나(21:08)
§11.262         ★★★ 12-27 : PMT A 일그러짐 195 일 방치의 원인과 대책 -- 자료 품질 감시 dqwatch(지표 31 개, 기준은 승인한 것만, 새 런 QA, cron */5 + 09:07) · 감시의 감시(성공 표식 · 메일 정체 소리 · 운영 표식 · host_rebooted · daq_idle) 배포(c716889 · 59fb8e8 · bd8cb3c). 정정 둘 : PMT A 일그러짐은 06-14 14:36:41 에 처음(전수 훑기 5,658 서브런, M4 16,573 서브런 전부 일그러짐), PMT 33 재발은 12-13 아침(12-19 아님, 지금도 33~50 %). 05:04 검토 probe 가 실험실 알람을 실제로 울린 사고 -> 격리 규칙
§11.261         ★ 12-27 : "권고대로" -- 메인 검출기 분석을 10 단계에서 마감(추가 진단 안 함 · DRAM 미정렬 굿런 4 개 유지), 덱 세 벌(과정편 24 · 주요사항편 17 · 수집·감시 발생 사항 16, 비공개), 3~7 MeV 기대 관측 IBD 는 1.2~12 MeV 값 × 0.582 표기, 12-26~27 운영 정상(run 4501)
§11.260         ★★ 12-26 : 메인 분석 10 단계(진단) -- PMT A 파형 일그러짐은 M4 내내 일정, 두 채널 합 PSD 는 망가졌고 PMT B 단독 PSD 는 살아 있다(γ 손실 2.7 % 에 다중 중성자 prompt 47 % 대 합 t20 은 2.0 % 에 12.2 %), ch0 국소 기준선 표식이 em1 대용보다 낫다, DRAM 미정렬 굿런 4 개 영향 안 보임, 3~5.9 MeV X1 뒤 prompt 는 γ 꼴 -- PSD 로 더 줄일 것은 수 %, 판정 불변
§11.259         ★★★ 12-26 : 메인 분석 9 단계(배경 예산) -- 메아리(큰 사건 뒤 1.9 µs 가짜 single, PMT A 파형 일그러짐 06-14 19:41~)가 표준 선택 IBD 효율 16~19 % 손실, 기대 관측 IBD 3~7 MeV 0.345 → 0.280 /일, X1 효율 0.988, 3~5.9 MeV 긴 성분은 순서 있는 쌍, 굿런 4 개 DRAM 0/8, 10 단계 진행 중
§11.258         ★★ 12-26 : 메인 분석 8 단계(진단) -- 빠른 dt 성분 = 다중 중성자 사건이 multiplicity 를 새어 나온 것(veto 표식 뒤 150 µs 가림 ; 5.9 MeV 이상 쌍의 40.9 % 뒤에 표식된 타겟 사건), X1 컷(효율 0.9959)으로 3~7 MeV 28 µs 꼴 배경 3.75 → 1.98 /일(기대 대비 10.9 → 5.8 배), 8 단계 1 차 커널 결함(upper_bound, +24 쌍)은 6 단계가 정의대로, 9 단계 진행 중
§11.257         ★★ 12-26 : 메인 분석 7 단계(결과 정리) -- N_short 15.74 ± 0.89 / 3.75 ± 0.39 /일 대 기대 관측 IBD 0.593 / 0.345 /일(효율 0.430, a 0.555), 배수 26.6 · 10.9, 99.4 일 유의도 0.66σ · 0.89σ, 3σ 에 배경 20.4 · 11.4 배 감소 필요. ★ dt 맞춤 관측 수 분산 가중의 치우침(합 −1~−7 /일) 교체, ★ 다중 중성자 해석 내림 -- prompt 5.9 MeV 이상 쌍 25 % 는 단일 중성자 포획 꼴 아님, 8 단계 진단 진행 중
§11.256         ★★ 12-26 : 메인 분석 6 단계(기대 신호 · 효율 · 계통 · 민감도) -- 기대 관측 IBD 0.41~0.53 /일(3~7 MeV 0.24~0.31) 대 N_short 15.1~16.7 /일(3.3~4.1), 배수 28~40 · 11~17, 99.4 일 유의도 0.45~0.9σ -- 상관 쌍에서 IBD 를 가를 수 없다. 효율 a 는 태그 띠에 포획 봉우리가 들어가 낮았다(0.387 -> 깨끗한 띠 0.496, 합친 효율 0.300 -> 0.3845), 쌍 생존 0.853 실측, 7~12 MeV 띠 유효 τ ≈ 20 µs, anon 최대 3.01 GB
§11.255         ★★ 12-25 : 메인 분석 5 단계(상관 쌍 · 배경 성분 · 효율 조각) -- n-Gd 상관 쌍 31.64 /일 중 28 µs 성분 약 14~15 · 긴 성분 약 15 /일(꼴 가정 ±1~3), 가상 prompt 우발은 런별 규격화 필수(전역 규격화는 n-H −73 /일), ρ 직접 측정으로 n-H 889.4 ± 24.7 /일, 9~10 월 하강은 늦은 dt 쪽이 더 크나 원인 미해결, 사건 단위 veto 손실 약 7.6 %, anon 최대 3.02 GB
§11.254         ★★ 12-25 : 메인 분석 4 단계(single 안정성 · 우발 추정법 · 효율 조각) -- 우발은 가상 prompt + 고립 보정(곁띠 닫힘 비 c 0.9964~0.9983), n-H 상관 율 889.0 ± 23.6 /일(옛 off 방식의 1/2.3) · n-Gd 31.72 ± 0.63 /일, 커널 144 행 중 141 일치, n-Gd 보정 틀 9~10 월 하강은 미해결(5 단계 진행 중), 메모리 anon 최대 1.58 GB
§11.253         ★★ 12-25 : 메인 분석 3 단계(뮤온·veto) -- off 창 우발 추정이 뮤온 veto 아래에서 과소(k = L_on/L_off, T1 mode 2 n-Gd 1.087 · n-H 1.024)라 n-H T1 대 T5 차이가 사라짐(옛 −11.7σ -> −1.1σ), n-H 후보 k 만으로 −35 %. 태깅 효율 mode 0 0.51~0.85 대 mode 2 0.91~0.92, 직접 라이브타임은 근사와 0.01 % 안, veto 권고 U150(mode 2 ∪ 타겟 표식 150 µs), 메모리 상한 묶음 anon 1.33 GB
§11.251 이어서  ★ 12-25 13:4x : websummary 첫 복구 회차 종료(런 4478~4497, last_run 4497, 시트 25 행 · 그림 63/63) · dst_m2 23 런 재생성 종료와 대조(21 런 완전 일치, 4313 · 4316 만 single +0.007~0.009 %, 링크 교체)
§11.252         ★★★ 12-25 11:14~11:36 : 분석 배치(메모리 상한 없음)의 OOM 으로 run 4498 중단 -> 감시자 DRAM 검사 -> usb-recover 로 run 4500 자동 복구(공백 약 12 분, 실물 첫 완주). 원인은 수집과 같은 cgroup. 메모리 상한 scope 규칙 신설(§8 · §10)
§11.251         ★★★ 12-25 : faultwatch 가 알람 루프의 잠금 fd 상속으로 9 시간 50 분 멈췄다 복구(수정 c21cb23 · 1d8b0ce, 소급 판정에 고장 징후 없음, PMT 33 잡음 06 시대 가라앉음 · 케이블 미조치) · 메인 분석 1 단계 마무리(굿런 v1 72 런 109.83 일, 지표 동결 컷 재계산) · ★ 10~12 월 운영 판 컷 = 동결본 + 두 줄(326/326 재현) · 모니터링 분석 헤더 프로필 ops/frozen 배포(d7944c0) · ★★ 2 단계 : 06-14 저녁 타겟 이득 +13 % 계단, M4 안 7 % 변동
§11.250         ★★ 12-24 : 본격 분석 착수 -- 런 분류(메인 검출기 3784~4379 / 플라스틱 재배치 4380~, `docs/RUN-CLASSIFICATION.md`) · 메인 분석 1 단계(옛 분석 헤더 동결 + 기존 DST 완전 일치 재현, 굿런 v0 58 런 52.33 일, DST 없는 9 런 생성 배치 진행 중) · run 4497 율 상승 = ch13 접촉·잡음 문제로 진단(현장 재체결 대기)
§11.249 이어서  ★★ 12-14 04:03~04:4x : 차단 스크립트 첫 실물 실행(1 fail2ban · 2 sshd · 4 계정 · 5 journald 적용, 3 방화벽은 존 불일치로 안전하게 멈춤 -> 수정판 검토 승인, `--apply 3 4 --lock sklee` 재실행 대기), frontend 남의 키 4 줄 삭제, fail2ban 은 비밀번호 실패의 18 % 만 막을 설정(실질 방어는 AllowUsers), 슬라이드 19 장
§11.249         ★★★ 12-13 23:46~12-14 00:5x : 채굴기 신고 전수 조사 -- 채굴기 없음(minerwatch 오탐 13 통, cheong 의 /dev/shm 파일 둘), 열린 구멍 여섯(ssh 비밀번호 · HV 포트 4527 공개 · 휴면 계정 · RustDesk · 남의 키 · journald), minerwatch 강/약 분리 배포(386683f), root 차단 스크립트 harden2-root.sh 준비(사용자 실행 대기)
§11.248 이어서  ★ 12-09 00:3x~01:0x : 채널 대응 재확인(설정상 PMT 33 = 0 기준 ch13, 사용자는 '채널 12' -> 번호 체계 확인 대기), HV 상승은 40 분 만에 복귀, 케이블을 다시 끼우자 ch13 비트 꺼짐 & S_ADC>50 35 -> 3 % (run 4482 ~21.5 Hz, 접촉 문제 추정), 판 7·8·9 는 판 1~6 과 짝수/홀수 채널 끝 방향이 반대
§11.248 이어서  ★ 12-08 23:45~12-09 00:2x : 이 PC 의 CAENHVWrapper 로 HV 30 채널 원격 off/on(23:49~23:52, 트립 없음) -> run 4481 25.0 Hz. 미상 증가분은 PMT 33(판 7) 빛/잡음(ch13 비트 꺼짐 & S_ADC>50 1.4 -> 35 %), 사용자 현장 확인 대기. 4480 전체는 22.3 Hz(3,720 s)
§11.248 이어서  ★ 12-08 22:34~23:05 : 보드 재초기화(NOTICE + usbreset ×3) 전후 계수율 그대로(4479 22.9 -> 4480 23.6 Hz, n≥7 1.08 -> 1.04) -> 단자 수리 뒤 증가는 실제 신호, run 4480 으로 재개
§11.248         ★★ 12-08 저녁 : PMT 10·23·21 신호 단자(H7195 가운데 Anode output 1)로 수리 -> 지연 +211/+207/+220 -> 0 ± 3 ns, run 4479 ~23 Hz(늘어난 몫의 80 % 는 신호 돌아온 판 8·12·13 의 비뮤온 짝), 뮤온형·스택 율 불변(164.4 mHz), PMT 23·21 비트 0.742 · 0.881 은 재확인. 보류 메일 71 통 `[지난 상황 …]` 발송, 재발 감시 공지, 발송 도구 인증 실패 rc 4 분류(코드 갈래 12 회째, 25f29c1), faultwatch early 문턱 잠정 `4:4.2:8.5`
§11.247 이어서  ★ 12-08 17:39 : 새 앱 비밀번호로 메일 복구, 밀린 34 통 발송(전문가 목록 2 통 포함), 보류 71 통은 held-20261208, 오후 작업 보고 책임자 발송 rc=0
§11.247 이어서  ★ 12-08 17:2x : 낡은 큐 메일 71 통 보류(큐 34 통), Gmail rc=5 의 실제 원인은 비밀번호 거부(535) — smtplib 이 가림, 새 앱 비밀번호 필요
§11.247         ★★ 12-08 오후 : faultwatch cron */10 가동(트리거 다중도 고장 재발 감시, 알림만, trigger_fault 는 전문가+책임자), run 4474 재병합 PRD 109,043 -> 203,251, 스택 정의 제안(판 1~9 · geo 0.3, 미채택), PMT 10·23·21 덱 14 장(동굴 첫 런부터 +201~222 ns), ★ 분석 트리 essential -> Essential 이름 변경으로 dst-build·metrics 컴파일 불가(사용자 결정 대기)
§11.246         ★★ 12-06 : 동굴 FADC 계수율이 12-05 13:43 경부터 1.4 -> 30~50 Hz (n=2 같은 판 짝이 500 배, n>=7 불변), SADC 가 못 따라와 run 4474 PRD sub 999~1439 손실(FADC 원시 온전), 12-06 22:16 보드 재초기화(NOTICE + usbreset ×3, DRAM 8/8)로 1.3 Hz 복귀(run 4476, 전원 재투입 없음), 00:00 MTHRSM 6 -> 4 전환 예약, 수직 스택 판 정의 미확정, 경보 구멍(0.3 Hz ~ 20 kHz). ★ 분석 결론 = 트리거 다중도 판단 고장(추정, n≤5 가 판 안 실제 빛이나 MTHRSM 6 에서 받아짐, 뮤온 시각 30~240 ns 밀림), 4474 재병합 가능 94,209 사건, 12-07 00:00 MTHRSM 4 전환 완료(run 4477, ~14 Hz)
§11.245 이어서  ★★ 12-04 22:59~23:5x : PMT 1/11 입력 뒤바뀜(SADC ch10↔ch20) + PMT 17(ch26) 케이블 문제로 정지 -> 수리 -> run 4474 재개(23:37, 새 감시자·새 postrun, 서브런 1~11 PRD 967/FADC 968, 배선 표 정상). 4470~4473 은 사용자 지시로 폐기(DB onlbit 0, /Data_ssd/DISCARDED/20261204-cable-problem 1.3 G) -> 오후의 동굴 대 야외 수치는 무효, 비교 v3(swap 0)
§11.245         ★★ 12-04 : 동굴 실험실 수집(run 4470~ , 12-03 06:51) · 12-04 12:53 run 4473 = 야외 4454·4455 와 같은 30 채널 THR 100 · MTHRSM 6. 야외 런 문턱 대조 C1~C7(100 아닌 런: 4380·4381·4387·4407~4415·4421·4429·4464~4469 등). 동굴 ~1.2~1.7 Hz 에서 CUPDAQ SADC 늦은 쓰기로 옛 postrun 이 사건 76 % 손실(원시 온전) → postrun · 감시자 수리(12 커밋, 배포 대기). 재생 99 %, 동굴/야외 U 0.00278 · H 0.00306(첫 결과), ch10↔ch20 뒤바뀜, PMT 10·Type B 일부 신호 저하. 율은 깊이(~350~450 m.w.e. 추정)로 설명
§11.243         ★★ 11-30 22:28 : 강풍으로 VETO 배열이 틀어져 사용자 지시로 수집 정지(run 4469 exit 0, hold 남김). 판 사이 배열 변화는 11-29 01:08 ±1 분 (run 4467 sub 1202→1203), 판 1·2 ↔ 판 11·12 : (판1+판2)&판11/판11 AND 0.1554→0.1236 (26.7σ). 4468·4469 안에 새 단차 없음. 정상 구간 ~ 4467 sub 1201. 복구 확인 = 지표 ≈ 0.155
§11.242         ★ 11-26 : PMT 18·33 시간별 MIP MPV 감시 cron :22 (짝 태그 표본, 기준 72 h 중앙값, 0.85 배 2 h → 책임자 메일). 11-19 밤 되돌려 보기 11-20 05 시 경보 · 12 시 회복, 지금 설정 40 h 는 0.98~1.05
§11.241         ★★ 11-25 05:04 : run 4464 = 사용자 지정 SADCT THR 30 값(`227 252 303 … 102`, 새 파일 `_userthr20261125`, MTHRSM 6 그대로)으로 전환. 4463 456.1 Hz → 4464 424 Hz (0.93 배), USB 0 · DRAM 8/8, 30 채널 전부 비트 있음(Type A 0.92~0.98 · B 0.82~0.88 배). veto-check-4464 대기
§11.240         ★★ 11-23 : 란다우 메인 우선 적합(3부) -- 봉우리 창의 란다우를 먼저 맞춰 고정하고 둘레 함수(낮은 쪽·지수 꼬리·둘째 봉우리)를 그다음에. 문턱 후보는 1부와 25/30 이 ±10 ADC 안, PMT 효율 97.9~99.3 %·430 Hz, 교대 재적합은 σ 가 좁아지며 표류(채택 안 함), 덱 109 장(버전 12). 곁들여 11 회차 종료 확인 · 12 회차 하드 두 장 마운트됨(시작 대기)
§11.239         ★★ 11-22 : VETO 30 채널 전 영역 다중 함수 적합(2부, 4 항 16 모수, run 4454~4460) -- 세 단계(첫 단계 → 모수 하한을 봉우리까지 넓힘 → 이웃 채널의 답에서 출발) 끝에 χ²/ndf 중앙 1.66(4 이하 30/30, 단일 Landau 3,277), 채택 Type A 9 Gauss + 9 Landau2 · Type B 10 Landau2, 제안 줄 둘(MPV−2σ_L · MAIN 1.41 %) 미적용, MPV−2σ_L 의 PMT 효율 93.2~97.9 %(판 89.2~95.0 %)라 권고는 효율 기준 줄, 분해는 유일하지 않음(꼴·출발점에 따라 MPV ~10 %·σ_L ~40 %, MPV−2σ_L 은 대부분 16 ADC 안), 덱 90 장(버전 10)
§11.238         ★★ 11-21 : VETO 30 채널 란다우 재적합 v2(run 4454~4460, THR = MPV − 2σ_L, 제안 `212 257 294 …` 미적용) + 보완점 실측(적합 창 계통 ±11~66 · ch24 이중 봉우리) + ★ 11-19 22 시~11-20 10 시 PMT 18 −44 %·PMT 33 −28 % 신호 감소(원인 미확인) + 덱 26 장
§11.237         ★★ 11-19 : VETO 30 채널 전하분포 란다우 적합(run 4454+4455) -> peak − 2σ_L 문턱 후보 표 + 발표 덱 16 장. 제안 30 값 `180 228 258 …` (주의 8 채널), PMT20 은 THR 60 자료로 재적합 필요. 분석만, 미적용 (사용자 결정 대기)
§11.236         ★★ 11-18 17:43 : run 4457 = m6 에서 Type B2 PMT 20 (CID 30 · ch29) 문턱만 100 -> 60 (사용자 지시, 11-19 착수 때 이미 적용돼 있어 검증만). ch29 비트 60.6 -> 63.8 Hz, S_ADC 60~99 비트 2.4 Hz (87 % 짝 동시), ~459 Hz, USB 0
§11.235         ★★ 11-16 21:52 : run 4454 = 30 채널 THR 100 · MTHRSM 6 (m2 -> m6, THR 그대로, 4416·4417 과 같은 파일), ~454 Hz. 4453 마감 FADC TIMEOUT 1 건 -> usbreset 1 회 + 확인 런 합격. 차광 뒤 m2 일출 뒤 폭주 재현 없음(예비 : 07~10 시 6.9~7.1 kHz, 밤 대비 낮 최고 1.15 배) -> 11-16 밤 채널별 판정 : 판 7 차광 유효(낮/밤 1.104 대 4423 5.157, 판 7 짝 몫 2.2~2.5 %), 남은 후보 판 5 PMT18 · 판 14 PMT16 오후 버스트
§11.234         ★★ 11-15 15:57 : run 4452 = A+B1+B2 30 채널 THR 100 · MTHRSM 2 (run 4423 과 바이트 동일), 판 7 HV ON · 사용자 차광 효과 확인 시작, ~7.2 kHz, 첫 PRD 판 7 짝 2.4 % (일몰 전). 경희대 백업 계속 안 함. 내일 아침 07~10 시가 위험 창
§11.233         ★★ 11-14 21:08 : run 4451 = Type A 판 1~9 만 MTHRSM 18 · THR 100 (`_pidfix_all100`, ~59 Hz, 4394 와 같은 파일) 수집 재개 + 경희대 백업 중단(dataflow backup_enable 0, 11-14 21:14 재기동). run 4450 은 경희대 사본 없음. notify 하한 20 Hz
§11.232 이어서  ★ 11-13 15:21 : 외장하드 백업 11 회차 시작(RAW 전용, WFL19BTF ext3, 50M, 런 108 개 1.70 TB, 첫 런 002938 완료). 사용자가 root 두 줄을 이 PC 에서 쳐 이 PC 에 빈 /backup_hdd/RENE_data_backup 이 생김 — 교훈: 서버 root 작업은 hostname 확인 + ls -ld 되읽기. 코드 변경 없음
§11.232 이어서  ★ 11-12 23:4x : 경희대 정리 2 차 후보 전수 대조 — 'PRD 중첩 중복 0.67 TB' 는 자기 심볼릭 링크 오류(실제 0), 시험 런 30 개 138.7 GB 는 /scratch 와 md5 전수 일치, log_merge 8.7 GB · broken 2 런 14.5 GB → 지워도 됨 약 162 GB, 사용자 확인 대기 (docs/khu-cleanup-20261112-round2.tsv). _transfer_ 171 GB 는 17:07 에 이미 비워짐(관리자 추정)
§11.232 이어서  ★ 11-12 21:42 : 경희대 정리 1 차 — 옛 로그 사본 두 디렉터리 3.77 TB 삭제(사용자 승인, 전수 dry-run 뒤), 여유 134 G → 3.87 T. 나머지 후보는 docs/KHU-CLEANUP-20261112.md
§11.232 이어서  ★ 11-12 16:24 : run 4450 사용자 지시로 마감(exit 0, 6,675.6 Hz, PRD 1431/1431), 수집 대기, chainwatch.hold 남김
§11.232 이어서  ★★ 11-11 밤 : 빛샘 추이를 4449 까지(4447 오후·4448·4449, 서브런 3,131) — 여드레 연속 낮/밤 1.006~1.061, 빛 모양 0 이나 ch9 PMT18 이 11-10 630 Hz 로 가장 컸고 11-11 은 두 문턱 기준을 수치상 넘음(모양은 언덕 확장) → 판 5 차광이 1 순위. VPN .2 는 TCP 전부 filtered
§11.232         ★★ 11-09 낮 : VETO 빛샘 점검 덱 18 장 + 판 7 OFF 뒤 일주일 추이 4419~4447(4427 제외) — 낮/밤 이레 연속 1.006~1.058, 빛 모양 채널 0, ch9 PMT18(판 5)만 해 따라 낮마다 오름(미확정, 2 순위 차광 후보). 분석만, 수집 무접촉
§11.231         ★★ 11-09 시트 등재 로컬 우선 원장 : 탭마다 `/Data_ssd/LOG/sheetledger/<탭>.tsv` 에 먼저 적고(pending) 망이 되면 시트와 동기화(sent), 망 없으면 보류 rc 0. 사용자 지시(영구). 머지 4951abf 배포 02:49, 씨앗 Y2026B 405 행(sent 123 · foreign 282), 리뷰 2 라운드. 시험 중 운영 경로 오염 사고 -> 격리
§11.230         ★★ (11-08 16:3x 갱신) 코드 갈래 머지·배포 34cbdbf : chainwatch 벽시계 warmup · 0 사건 런 onlbit=0 · 감시자 no_events · usb-recover 신호 없음 전원 2 회째 · run 4447 (새 감시자). 시트 407~411 삭제 완료. 이하 원 기록 — 11-08 : run 4440 FADC USB 오류 -> 자동 전원 재투입 1 회째 뒤 4440~4445 가 0 사건 (6 h 32 m 공백, 메일 8 통), 2 회째 재투입으로 run 4446 재개 (6.75 kHz). 원인 HV 아님. 시트 5 행 오염(삭제 대기). 구멍 4 개(chainwatch warmup · rcterm onlbit · 감시자 반복/오보 · usb-recover) 코드 갈래 진행 중
§11.229         ★★ 11-06 : 11-05 밤 드릴 7 PASS · 2 FAIL(망이 안 끊김), 09:18 케이블 작업으로 run 4437 FADC USB 이탈 -> 4438 자동 재개(47 초), 오프라인 메일 큐·복귀 flush 첫 실물 동작. 드릴 런 4433~4437 onlbit=0 · 시트 405·406 행 삭제 · run 4434 꼬리 마감. 배포 d30de30 : `scripts/tailfinish.sh`(꼬리 자동 마감, `chain_tailfinish=1`) + 드릴 모드 플래그(메일 책임자만·시트/websummary 건너뜀·DB onlbit=0)
§11.228         ★★ 11-05 21:5x 12:00 예약 정지 뒤 수집 9 h 54 m 공백(chainwatch 가 사람이 세운 감시자를 안 되살림) -> run 4433 재기동(21:54, 새 감시자 DRAM check 첫 실물 합격) + `chain_sup_restart_manual`(0fe6e4f). 정책 : 수집은 언제나 돌아야 한다, 세워 둘 땐 chainwatch.hold
§11.228         ★★ 11-05 자율 복구 사슬 보강 : 감사(S/U/D/N/F) -> 5 갈래(dataflow 압박 모드, usb-recover 강화 + **PDU 전원 재투입 자동**, chainwatch sr·디스크·pane 재기동 + 로컬 메일 큐 + netsync, 감시자 DRAM·rate·standby, 드릴 스크립트) 머지·배포 a82df5a. 4431·4432 를 /data 로 이동해 SSD 여유 13 G -> 1.7 T. 정책: 전원 재투입 자동·감시자 standby. 드릴은 사용자 몫
§11.227         ★★ 11-05 12:00 run 4432 사용자 예약 지시("12시에 중단")로 마감(setsid 스크립트, exit 0, 6,820.8 Hz, 22 h 53 m, FADC=Merged=PRD 1373 완결, badrun 0), 책임자 메일 1 통, 수집 대기 (rcterm.params = `_p7off`)
§11.227         ★★ 11-04 하루 곡선 완결: 판 7 HV OFF 뒤 낮 10~13 시도 재상승 없음 (낮 최고/밤 최저 0.993, 어제 4423 은 7.0 배), 28 채널 빛 지표 없음. run 4431 24 h 완주 1440/1440 → run 4432 (13:06 ~). Type B 판 11 한낮 저하만 재현 (하루 주기 추정)
§11.227         ★★ 11-03 일출 뒤 판 7 폭주(run 4423 09:24 41.7 kHz 포화 → 10:29 FADC USB 이탈 사망, chainwatch 30 kHz 가드는 ar 기준이라 침묵) → PDU 재투입 + usbreset 복구 → 11:34 run 4429 = `_all30_thr200_m4` (~666 Hz). 일출 뒤 하루 곡선: 밤 6.8 k → 10:30 47.7 k (7.0 배), 판 7 짝 2.4 → 66 %
§11.227         ★★ MTHRSM 6 -> 4 -> 2 -> 4 : run 4419(m2)가 판 7 빛샘으로 ~108 kHz 폭주해 15 초 만에 중단(마감 TIMEOUT 은 usbreset 1 회로 충분), 13:38 run 4420 = `_all30_thr100_m4` (~962 Hz) ; 14:42 run 4421 = `_all30_thr200_m2` (THR 200 · m2, ~2.9 kHz 안정); 18:37 일몰 뒤 판 7 몫 3.8 → 2.4 %, 총 −1.5 %, 빛샘 확정

```
§11.225         ★★ 11-01 14:49 정전(★ 원인 확정 : 비 + 멀티탭 속 달팽이 + 물방울 쇼트)으로 PC·저장소 서버 다운 -> 11-02 00:02 재부팅. run 4416 마감(00800 격리, DB 채움), 보드 NOTICE 가 TCB TIMEOUT 으로 실패 -> 전원 재투입 필요, 수집 대기
§11.224         ★★ PDU(192.168.0.3)로 보드 전원 원격 재투입 → 4409 사건 복구(NOTICE 1 회 + usbreset 연속 2 회) · 조명 런 4410~4414 반응 PMT 없음(해 뜬 뒤 재점검) · 11-01 01:22 run 4415 뮤온 데이터 런(`_all30_thr200_m6`, ~408 Hz)
§11.223         ★★ VETO 빛샘 점검 (10-31~11-01) : run 4406~4409, MTHRSM 2 · 30 채널 THR 100/500. 죽은 채널 없음, 요동은 빈 트리거 버스트. 4408 약한 반응 패널 11·13, 빈 트리거 최대 ADC 패널 6·7. 4409 FADC OVERFLOW boot failed → usbreset ×2 후 마감 TIMEOUT 로 불합격, 대기
§11.222         ★★ 그림 45~48 `_log` 판 · 그림 x 축 8-15 부터(trend_xmin_date) · Li/He 끔(lihe_enable 0, 창 후보 0.63 ± 0.53 /day) · NEOS C-12 = ¹²B 조사(3.1σ 징후, IBD 영향 없음, 4d 미적용 — 사용자 결정) · run 4389 격리
§11.221         ★★ 백업 9 회차 준비 : 하드 2 장 꽂힘, 마운트+기동 root 스크립트 scripts/storage-backup-mount.sh (by-id 인자, fstab 무기록 — 사용자 지시로 fstab 판 폐기). 리뷰가 fstab 비움 경로를 잡음. 사용자 실행 대기
§11.220         ★★ GECO 접속 불가 원인 = HV 크레이트용 USB 랜 어댑터 프로파일 "프로파일 1" 이 떨어짐(interface-name 없어 10G 포트로 샘) · typeB 점검(원본 THR 줄 주석 사고 방지) · 10-16 15:32 run 4388 = `_mid3_pidfix_typeB` 24 h → 16:05 run 4389 `_typeB_2`(ch24~29) 는 6.5 분 0 사건(DAQ 정상, B2 신호 분석은 판정 불가) → 16:12 사용자 지시로 정지·대기, rcterm.params 가 `_typeB_2` 임에 주의
§11.219         ★★ 10-16 07:17 ch8 THR 80 예약 전환 실패(cron 에 ROOT 환경 없음) → 09:04 run 4387 = `_mid3_pidfix` 2 h 런(11:04 뒤 대기). 시트 Description 에 설정 파일명 + 채널별 THR 전→후 기록(소급은 `--update-desc ours`)
§11.218         ★★ ch8(PMT 18) 문턱 80 10 분 런(run 4385, 77.4 Hz) : ε_ch8 0.9938 → 0.9961 (+4.3σ), ∏ε 0.9746 → 0.9764, 부작용 없음(새 켜짐 111 건 전부 MIP 뮤온), 80 고정 권고. 4386 으로 원복. 07:17 에 80 고정 전환 예약(02:2x). chain_down 메일 12 h 휴지(13:50 자동 복귀)
§11.217         ★★ MTHRSM 16 10 분 런(run 4383, 76.1 Hz)으로 N−1 채널 효율 : ∏ε 0.9746 ± 0.0009, 최저 ch16 0.9926 · ch8 0.9938, 끝 패널 0.86 은 기하, 패널 4 정렬 의심. 4384 로 MTHRSM 18 원복
§11.216         ★★ 개활지 9 층 스택 계수율 58 Hz 는 기대 51~100 Hz 안 (기하 수용이 주원인). TCB MTHRSM N = 문턱 넘은 SADC 채널 수 ≥ N 을 데이터로 확정. 분석만, 수집 무접촉
§11.215         ★★ 개활지 우주선 시험 : 문턱 run 4067 원래 값(100 %) run 4380 (23:07, ~955 Hz) → 23:19 run 4381 TCB 트리거 네 값 9layers (~11 Hz) → 23:53 run 4382 부터 설정 통째로 VETO_test_9layers_v2_mid3.config (~57 Hz). 허브 없이 직결 뒤 USB 오류 0. /scratch 미마운트로 postrun 정지
§11.214         ★★ VETO_test_9layers_v2 설정(FADCT 3 사본) 으로 run 준비, 10-15. 재부팅 뒤 보드 3 종이 USB 에 안 보여 확인 런 전에 멈춤(현장 확인). tmux daq controller 창 띄움
§11.213         ★★ 문턱값 = 사용자 지정 30 값 (DataTaking_test_2026.config, 새 파일), run 4377 부터 (10-11 10:11). 계수율 485 → ~237 Hz. veto-check-4377 · daqerr-watch-4377
§11.212         ★★ 웹 서머리 발행 27일 정체 — 드라이브 실패를 치명으로 읽던 버그(publish_google.py exit=1) + 알림 경로 결함(NOTIFY 가 tools/monitor 기준이라
                585 회 무음) 수정. 하네스 첫 실전 코드 갈래(code-engineer 2라운드 → code-reviewer 2라운드 승인). 9711963 배포, 첫 회차 03:27 (28 런)
§11.211         ★ 하네스 v2 : 에이전트 8 · 스킬 6 + rene-daq-orchestrator (.claude/agents · .claude/skills). DAQ 운용 요청은 오케스트레이터로
§11.210         ★★ 채굴기 제거·재발 방지 : root 스크립트 cleanup-root.sh / harden-root.sh (/Data_ssd/LOG/security-20261009, 사용자가 sudo 로 실행) +
                scripts/minerwatch.sh cron */10 (위장 프로세스·/dev/shm 실행 파일·풀 포트 연결 → 책임자 메일). frontend 는 root 가 없다
§11.209         ★★★ [보안] sklee 의 ./sshd · ./rcu-sched = XMRig 모네로 채굴기 (/dev/shm/.ICE-unix, supportxmr 풀, 141.94.96.71:3333, crontab 00:00 재기동,
                9/10 파리 IP 접속 직후). 증거 /Data_ssd/LOG/security-20261009/, 책임자 긴급 메일. ojk 의 OOM grep 은 Claude 세션의 로그 훑기, 이미 죽음
§11.208         ★★ 10-09 08:22 run 4372 중단 = 다른 계정(ojk) grep 의 OOM (245 GB). 감시자 pkill 뒤 4373 은 DRAM 미정렬(onlbit=0) → usbreset 1 회 →
                run 4374 재개 (DRAM 8/8, 480 Hz). 4372 꼬리 00513 격리 · PRD 복구 완결. ★ 공용 PC 메모리는 책임자 판단
§11.207         ★★ 문턱값 = run 4067 설정값의 80 % (새 설정 파일 _thr4067x80, 옛 파일 보존), run 4372 부터 (10-08 23:48). 계수율 310 → ~480 Hz.
                veto-check-4372 · daqerr-watch-4372 (48 h) 가 지켜본다. 문턱 변경은 늘 새 파일 + rcterm.params
§11.206         ★ 하드 없이 버티는 기간 : 저장소 84 T = 3 년, 경희대 11 T = 2027-02 말 (74 G/일). 하드 8 회차 PRD 는 베이 2 미장착으로 미완
§11.205         ★ 타겟 뮤온 NPE 스펙트럼 veto 태그 유무·기간별 (MuonSpec.C, muspec/). 패널 AND 태깅 59 %(>3k)/72 %(>20k), 강한 veto 84/94 %.
                dst/4237 은 스키마 1 이라 재생성 중
§11.204         ★★ 백업 5 회차(RAW-005 Z4ZBZE3M → PRD-004 Z4ZBXG5Y) 시작. 라벨이 안 붙던 이유 = rebuild --scan 에만 있던 코드 → cron 이 자동 부여
                (backup_labels.py, --fill-labels). RAW-004 Z4ZBZE7F · PRD-003 Z4ZBZEBA 되메움, 시트 108 칸
§11.203         ★ fast-n prompt 모양을 지수로 (fn_norm_mode 2, λ = 7.1 MeV) → 창 후보 3.4 → 2.0 ± 0.7 /day (기대 0.2 의 10 배)
§11.202         ★★ 한빛 호기별 출력 시간별 기록 (cron 47 분 + @reboot) → /Data_ssd/LOG/reactor-power/reactor_power.tsv + 시트 KHNP_daily_power 탭.
                실패 2 회면 책임자 메일. 매뉴얼 docs/REACTOR-POWER-LOG.md
§11.201         ★★ 기대 IBD : 한빛 1·2 호기 정지(예방정비, ~2027-03) · 3~6 호기 100 % → flux 8.2×10⁹ /cm²/s, 0.35 IBD/day (효율 0.29), 창 3~7 MeV 0.20/day.
                tools/reactor/expected_ibd.py (KHNP 실시간) · monitorcuts daily_expected_ibd_per_day
§11.200         ★★ 런별 지표도 dst_m2 (metrics_dst_subdir, legacy 대조 건너뜀) · 원자로 IBD prompt 참조 모양(Mueller 2011 × σ_IBD) + prompt 창 3~7 MeV
                (daily_prompt_lo/hi_mev, 그림 60~63) · 검수 : 창 후보 1.8 ± 0.6 /day 대 기대 0.6 (하루 1 IBD × 효율 0.58). 남는 것은 fast-n 꼴, 컷으론 못 깎는다
§11.199         ★★ 80 % 문턱 데이터 그림 58 장 (thr80). veto 태깅 효율 87 → 49 % (패널 AND) / 93 % 유지 (오프라인 S_ADC). 코드 개선 :
                rate-trend DST 보탬 · THR 표식 · veto 효율 열+그림 59 · Δt 2-성분 적합 · ibd-summary --force 함정
§11.198         ★ 계수율 비정상 기준 30,000 Hz 이상 (알람+책임자 메일), 20,000 이상 경고 — chainwatch rate_high · daq-notify · rcmon · 세션 모니터 한글
§11.197         ★★ 문턱값 = run 4222 이전 기준값(4183~4221)의 80 % 로 전면 수정, run 4347 부터 (사용자 지시). §11.196 의 줄은 적용 전 대체.
                docs/VETO-THRESHOLD-REFERENCE.md (PMT 별 기준표) · daqerr-watch.sh 가 48 h DAQ 오류를 지켜보고 증거를 모은다
§11.196         ★ (적용 안 됨 — §11.197 로 대체) '산' 패널 16 채널 SADC 문턱을 뮤온율로 올리려던 값. chain_min_rate · recover_min_rate 100 은 유지
§11.195         ★★★ "죽은 veto 패널 7 개" 는 오독 — 그 일곱이 450 m.w.e. 뮤온율(0.3~1.5 Hz, RENO far 13.1 Hz 환산)로 MIP 신호를 세는
                정상 카운터이고, '산' 여덟 패널은 뮤온율의 100 배로 문턱 바로 위 잡음을 센다(타겟 뮤온 동시 0.1 %). 문턱을 다시 올릴 것
§11.194         ★ 강한 뮤온 veto(PMT 하나라도 트리거 또는 S_ADC>50, 150 µs 데드) DST 를 dst_m2/ 로 따로 만드는 배치 진행 중(13~18 h).
                daily 는 dst_subdir 로 갈아탄다 · 라이브타임에 after-muon 데드타임 보정 · 다중도 포아송 외삽 그림 53~56.
                ★ sklee 계정의 ./sshd · ./rcu-sched 두 프로세스가 11 코어를 쓰고 있다 (09-10 부터) — 책임자 판단
§11.193         ★ 배경 성분별 스펙트럼 41~52 + 컷 조건 표. fast-n 사이드밴드는 포화(30 MeV 한 빈)라 과대 → 꼬리 규격화(fn_norm_mode 1).
                PSD·뮤온 veto 늘리기는 효과 없음. ★ 남는 '신호' 는 2-중성자 상관 배경 모양(2.2·8.5 MeV 봉우리) — 분석팀에 다중도 외삽 제안
§11.192         ★ 날짜 기준 신호 계산 + 전체 사건 prompt/delayed 스펙트럼(배경 전/후) — 새 단계 daily.sh (BuildDaily.C). 런별은 그대로. 그림 32~40
§11.191         ★ 추이 그림 전면 수정 — 채널별 쪽 · 선형축 + 빈 구석 로그 inset · 파일 01~31 번호순 (ReneTrendPlot.h). 드라이브 그림 교체는 사용자 업로드 대기
§11.190         ★ 런 서머리 자동화 : 옛 런(4341, 덜 끝난 DST)의 대조 불일치가 이틀간 발행을 막았는데 알림이 없었다.
                게이트는 이번 런만 · 옛 런은 경고+자가치유 · 실패는 한 번 알림 (websummary 사건)
§11.189         ★ 메일에 '담긴 것'(런·part/full·RAW/PRD·개수·서브런) 요약 + 시트 링크. 백업 관리 스킬 신설. 새 하드 2장 RAW/PRD 시작 준비
§11.188         ★ 라벨 RENE-<RAW|PRD|ALL>-NNN (날짜 규칙 대체) + code9 `--only raw|prd` 로 RAW 하드·PRD 하드를 따로 채운다.
                옛 하드 두 장 더 스캔 (ZK206JXR = 001742_1 RAW · ZK206KFR = 001742_2 PRD + 18 런). 시트 818 행 · 하드 15
§11.187         ★ 백업 기록 시트 전면 재작성 — 하드를 꽂아 스캔(disk-inventory) + 기록 + 손 열 → (런, 시각) 정렬 798 행, 라벨
                RENE-BK-<날짜>. 04월 첫 하드 두 장(Z4ZBZE87 · Z4ZBXG6X, run 000938~001741) 은 서버에 없는 유일본. A·B 는 재포맷돼 C·D
§11.186         ★ 2회차 백업 세션이 마무리 코드에서 죽음(제자리 덮어쓰기) — 하드 2장 가득, 종료 메일 누락, 자료 손실 0.
                cron 종료 알림은 세션 뒤의 code= 줄만 인용 + 시트 링크. 시트 자동 등재는 이미 cron 이 한다 (53 행)
§11.185         ★ 세션 없이 도는 것/안 도는 것 표 (§0.0). 백업 세션 판 확인을 cron 으로. '여유런 3개 자동 갱신' 규칙은 없음
§11.184         ★ 백업 하드 기록 시트 자동 등재 (cron 37분, append_backup_rows.py). full 도 parts_index 에
§11.183         ★ 백업 메일에 기록 시트 링크. 감시 명령줄의 스크립트 이름이 other_backup() 에 잡혀 시험을 깨뜨림 (pgrep -f ×5)
§11.182         ★ 백업 하드 이탈을 전송 중에 감지해 즉시 메일 (disk_alive 폴링). by-id 시리얼 마운트 명령
§11.181         ★ 백업 메일에 진짜 하드 시리얼(udevadm ID_SERIAL_SHORT + WWN). code9 배포, 다음 회차부터
§11.180         ★ 외장하드 백업 2회차 : 09-11 21:03 전송 중 독 이탈 → 유령 마운트, rsync EIO 헛돎. 사람이 umount·e2fsck·재마운트
§11.179         ★ 09-11 로테이션 직후 FADC USB 오류 재발 → 4342·4343 실패, usbreset ×2 로 9분 만에 복구 (run 4344)
§11.178         ★ ch2 도 100 으로 (run 4344 부터 적용). 패널 1 회복 기대
§11.177         ★ 첫 로테이션 4340→4341 정상, 문턱 되돌림 적용(918 Hz). chainwatch 가 rotate 를 resumed 로 오판해
                목록에 오보 → DB 시각이 텍스트·수집 중 stime NULL. 고치고 정정 메일 (시험 픽스처는 실제 형식으로!)
§11.176         ★ 구글 발행 가동 — 시트(DAQ_runsummary 탭, gid 511745186 ★ 0 금지) + 드라이브 그림 20장, cron 27분.
                서비스 계정은 파일을 못 만들어(storageQuotaExceeded) 그림은 사용자가 올리고 --init 이 이름으로 찾는다
§11.175         ★ SADC 문턱 ch1·17·22·23 을 100 으로 되돌림 (run 4341 부터). 시트 행 20 열 결함 수정
§11.174         ★ 런 서머리 파이프라인 개선 — veto 단계(veto_summary.tsv · veto_*.png) · 표 20 열
                (FADC/VETO Hz · Δ · Panels) · 부팅 실패 런 건너뜀 · legacy 4282~4293 재계산 → dst 전환
§11.172         ★ 메일 정책 — 문제·복구는 전문가 목록 + 책임자, 정상 런 교체(rotate)는 책임자만.
                chainwatch 가 런 교체를 보고, daq-notify 가 mail_expert_events 로 가른다
§11.171         ★ 크레이트 전원 재투입 뒤 수집 재개 (run 4340). usbreset 이 두 번 필요했다 —
                첫 확인 런은 계수가 나오는데도 DRAM 8/8 정렬 실패. 계수율 712 Hz 는 새 veto 문턱 탓(HV 아님)
§11.170         ★ 외장하드 백업 1회차 종료 (09-09 13:08) — 하드 8장(A~H, UUID 표) · 002443·002447·002451 완료 ·
                002444·002452 일부 · 런 1,681 개 남음 · 실패 0 · 메일 15통. E·F 는 마운트된 채 뽑혀 e2fsck 필요.
                메일의 '시리얼'은 브리지가 지어낸 값 — 라벨은 UUID 로
§11.168         ★ SADC 문턱을 MIP/2 로 바꿨다 (run 4335 부터). 확인은 /Data_ssd/LOG/veto-check-4335.log
§11.167         ★ 문턱값 이력 — SADC 문턱은 06-14(run 4237) 이후 불변, 08-26 의 변경은 설정 파일에
                덮어써졌다. 패널 1 은 09-01 HV 사고 뒤 -10 % 하강 중. 패널 6/15 만 반응
§11.166         ★ 지표 40 런 채움 — 08-26 재기동 뒤 fast-n 지표 4배, veto 패널 1 반응 -12 %,
                패널 15개 중 6개만 반응 (현장 확인 필요)
§11.165         ★ PSD 기준을 중성자 선원 런으로 세웠다 (tools/psd). 정본은 Gd-LS 런(AmBe
                3956~3961·4221~4224, Cf252 3963~3974·4230~4234). AmBe 순수 recoil 대 2.2 MeV γ :
                FoM 1.29 (1.2-2 MeV), γ 99 % 수용에서 recoil 기각 62/44/23/4 % (0.6-1.2/1.2-2/
                2-3/3-4.5 MeV). Cf252 는 참조 불가. 다음 DST 재생성 때 꼬리 40→60 ns
§11.161~11.164  ★ 배경 레시피 v2 — 논문 정의(NEOS 박사논문 2편 · PRL · Daya Bay · RENE PTEP)로
                다시 세우고 실측으로 걸렀다. DST 스키마 2(psd 열 + T_Sat), Li/He 는 Daya Bay
                Eq.2(우발항 R_μ e^{-R_μ t}) + 시간 역방향 대조, fast-n 은 포화 사건을 합친
                사이드밴드, accidental rate-곱 교차검증, 다중중성자 지표, PSD 안정성 지표,
                배경 추이 그림 6쪽. run 4305 실측 §11.164. 격리된 run 4324 가 웹 게이트를
                막던 것도 고쳤다(§11.163). 설계 docs/superpowers/specs/2026-09-08-background-recipes-v2-design.md
```

```
§11.143~11.147  외장하드 백업을 하드 2개 순차로 + 결과를 메일로
                (그 서버는 인터넷이 없어 /data/MAILQ 에 떨구고 DAQ PC cron 이 보낸다)
§11.149~11.150  Merged 에 물리 정보가 없음을 실측 -> dataflow 에 M단계(청소) 추가
                /scratch 여유 19 T -> 58 T
§11.151~11.152  백업이 rc=24 로 끊긴 사고. 원인은 내가 켠 청소가 원본을 지운 것.
                Merged 를 백업에서 빼고(A) · 이미 있는 파일은 안 세고(B) ·
                자리가 남으면 다시 계획하고(C) · rc=24 는 생존자만 살린다(D)
§11.153         옛 런 42개 조사 -> 재처리 21 · 격리 2 · merge 불가 4 · 할 것 없음 16
§11.154~159     런 서머리 웹 모니터링 5단계 구축 완료 — DST(2차 프로덕션) ·
                전환 게이트(4305+4237 실측) · Li/He·fast-n 예비 · 구글 발행
                모듈 · run 4281 재처리로 게이트 32런까지 진행. 설계
                docs/superpowers/specs/2026-09-08-run-summary-web-design.md
                · 계획 docs/superpowers/plans/2026-09-08-run-summary-web.md
                (둘 다 work-web 클론 안). ★ cron·구글 --init 은 아직 미배포
```

**용량 (2026-09-09 13:4x)**

```
/Data_ssd  3.4 T 여유      /scratch  61 T 여유 (09-07 58 T · 청소 전 19.4 T)      /data  30 T 여유
외장하드   G · H 둘 다 100 % (여유 2.0 / 2.1 G) — 뽑아 보관 대상. 8장 전부의 내용은 §11.170 의 표
```

**사람이 해야 하는 것**

| 무엇 | 왜 | 어디에 |
|---|---|---|
| ✅ **구글 Apps Script 1 회 설치 -- 12-28 17:24 완료** | `setup` 실행(함수 선택 기본값이 `decide` 라 첫 실행은 TypeError), 17:27 PC 가 구글 쪽 확인을 읽음, 10 분 주기 트리거 확인. 남은 것 : '소식 없음' 메일 경로는 일부러 끊어 보지 않아 미확인 | §11.264 이어서 |
| **소급 읽기가 끝날 때까지(표식 `DONE2`) 외장하드 백업 회차를 시작하지 말 것 (사용자 · 세션)** | 다음 회차는 run 4380 이후를 하드로 옮기고 서버에서 지운다. 소급이 PRD 를 읽는 중이다(12-29 03:26 ~, 약 3 ~ 12 시간, 산술 · 추정) | §11.266 |
| **PMT 33 : 케이블 반대쪽 끝 재확인 또는 케이블 교체 (현장, 사용자 판단)** | 재체결 효과가 줄고 있다 : `s_off50` 0.122(21 시) → 0.231(03 시), dqwatch ALARM(x4.2). 원인 미확인(접촉 불완전 추정) | §11.265 이어서 |
| **12-29 로테이션 뒤 `dq_runqa` 메일이 왔는지 (세션)** | run 열 4504 한 줄 덕에 11:37 경 로테이션 약 45 분 뒤 책임자에게 한 통 올 것(추정). 안 오면 `state.json` 의 `qa_t` · `scripts/fieldlog.sh list` 확인 | §11.264 ④ |
| **PMT 33 케이블 재체결 뒤 `scripts/fieldlog.sh add --kind cable --what '…'` (사용자 · 현장)** | 안 남기면 그 뒤 첫 런이 '개입 뒤 첫 런' 으로 보고되지 않는다(자동 줄은 5 분 회차 사이에 끝난 짧은 손 작업을 못 잡는다) ★ 12-28 21:25 경 재체결(부분 개선, 0.48 → 0.12, WARN) · fieldlog 두 줄 남김 → §11.265 | §11.264 ④ · §11.265 ★ 12-29 새벽 다시 0.23 안팎(ALARM), §11.265 이어서 |
| ✅ **모니터링 페이지 설계 -- 12-28 22:2x 승인 "승인할께, 진행해줘"** | 질문 다섯(백업 회차 시점 · 야외 판별 율 이력 · 동굴 배치 · 메인 판 ↔ CAD 자리 · 과거 현장 작업 표식)은 답이 없어 설계 기본값으로 진행 중 -- 오케스트레이터 판단, 답하면 반영. 설계 `docs/superpowers/specs/2026-12-28-monitoring-page-design.md` · 구현 상태 §11.266. 남은 것 : 배포 뒤 사용자 몫 둘(새 탭 웹 게시 1 회 · 사이트 삽입 상자 교체 1 회) | §11.266 |
| **PMT 33 자료 품질 알림 -- 사용자 결정 12-27 : 접지 않는다 (케이블 재체결은 이번 주 중)** | 6 시간 재알림이 책임자에게 계속 간다(12-28 00:00:03 rc 0). 재체결 뒤 해소 메일이 자동으로 간다. 접으려면 `scripts/dqwatch.sh --ack S:P33:s_off50 --until <날짜> --reason '…'` (사용자 지시 있을 때만) ★ 12-28 21:25 경 재체결(부분 개선, 0.48 → 0.12, WARN) · fieldlog 두 줄 남김 → §11.265 | §11.263 · §11.265 ★ 12-29 새벽 다시 0.23 안팎(ALARM), §11.265 이어서 |
| ✅ **dqwatch 기준 확정 -- 12-28 13:06 전부 confirmed (276 개)** | 새 판은 기준 계산법이 바뀌므로 배포 때 같은 두 구간(run 4483 서브런 0~1439 · run 4230 서브런 0~599, FADC 는 새 추출기로 다시 뽑아)을 새 판으로 다시 승인하며 `--confirmed` 로 찍는다. 지금 운영 기준 파일은 `blessed` 그대로. 정의 · 예시는 덱 | §11.263 |
| **자료 품질 알림(dq_*) 수신자 -- 사용자 결정 12-27 : 책임자에게만 그대로 유지** | `mail_expert_events` 에 없음 = 책임자만. `host_rebooted` · `daq_idle` 만 전문가 목록 + 책임자 | §11.263 |
| **PMT A(ch0) 신호선에 06-14 14:36 · 16:04 · 19:40 무렵 무엇을 연결했다 뗐는지, 지금도 붙어 있는지 (사용자 답 -- 사용자가 확인 중, 대기)** | 일그러짐의 시작과 두 번의 사라짐 시각. 시트 · DB 어디에도 PMT A 신호선 작업은 적혀 있지 않다. FADC 입력에서 A · B 케이블을 맞바꿔 가르는 것은 검출기를 다시 쓸 때. (인수인계 문서에 적힌 '직접 만진 적 없음 · booth 작업자 전원 재부팅 가능성' 은 Hermes 파일이 출처이고 이 세션이 직접 들은 것이 아니다) | §11.262 ② · §11.263 |
| ✅ **PC 밖에서 보는 장치 -- 12-28 승인, PC 쪽 가동(구글 쪽은 위 첫 행)** | PC 꺼짐 · 망 단절 · 메일 고장은 지금 감시가 못 알린다. 하드웨어 추가 없이 가능, 계정 승인은 처음 한 번. 만든 것 없음. 바깥에서 읽을 PC 쪽 요약 파일 `summary.txt` 는 갈래 B(배포 전) | §11.262 · §11.263 · §6 |
| ✅ **`watchdog_stale` 소리 알람 -- 12-27 21:08 적용** | 운영 `on_watchdog_stale = mail → both`(백업 `config/notify.params.bak-20261227-wdsound`). 되돌리려면 그 줄을 mail 로 | §11.263 |
| ✅ **알림 때 자동 1 차 진단 -- 12-28 13:24 켬 (사용자 결정 7 : 붙인다)** | 기본 꺼짐 `triage_enable = 0`, 호출당 비용 상한 0.50 달러, 책임자만. 트리거 고장 자동 재초기화 · HV 읽기 전용 감시는 선택하지 않음(그대로 결정 대기) | §11.263 |
| ✅ **Hermes 인수인계 반영 배포 -- 12-28 승인 · 12:20 운영 pull (2f3caca)** | 병합(`--no-ff`) · push · 운영 pull → 기준 재승인(`--confirmed`, seed 는 200 서브런 조각) → (승인 시) 1 차 진단 켜기 → (승인 시) 배포 기록 한 줄. 순서 정본 `/Data_ssd/LOG/harness/20261228_orchestrator_dq-deploy-plan.md`, 확인은 §11.263 이어서. 넓어지는 열쇠 19 개(P17 `s_tag_med` 0.12 → 0.536 등)를 받아들일지 먼저 확인 | §11.263 |
| **PMT 11(판 11) 현장 확인 (사용자)** | HV 채널 `#11-11` 전압 · 전류 기록 · 베이스 · 신호 단자 · 케이블 · 광결합. 직선이면 1 월 첫째~둘째 주에 알림 폭(산술) | §11.263 ⑧ |
| **PMT B 단독 PSD 를 후보 컷으로 쓸지 (사용자 결정)** | 다중 중성자 prompt 에서 γ 손실 2.7 % 에 47 %(합 t20 은 2.0 % 에 12.2 %). 단 3~5.9 MeV · X1 에서는 쌍의 7.0 ± 1.2 % 가 걸림(이른 쌍 8.3 ± 2.0 %, γ 자체 2.7 %), 5.9~7 MeV 는 28.4 ± 4.2 %, 긴 성분에는 안 듣는다 | §11.260 |
| ✅ (12-27 사용자 결정 : 진행하지 않음, 10 단계에서 마감, §11.261) **다음 진단(PSD 로 가른 dt 맞춤 정식 표 · 전하 균형 컷 · 메아리 가림 정의별 신호 효율)을 진행할지 (사용자 결정)** | 판정은 바뀌지 않을 것으로 본다(후보를 다 합친 어림 약 1.0σ/99.4 일, 산술 · 추정). 시작하지 않았다 | §11.260 |
| **메아리 제거를 선택 기준에 넣을지 (사용자 결정)** | ★ 10 단계 : ch0 국소 기준선 표식이 em1 대용보다 낫다(스키마 3 필요). 표준 선택이 IBD 의 16~19 % 를 잃는다. 지금 DST 로는 (1.5, 3.0] µs & E2/E1 < 0.6 형(분석팀 새 헤더 ECHO_* 와 같은 종류로 보임, 추정), 스키마 3 이후 ch0 국소 기준선. 메아리를 빼면 상관 쌍 +18 %, N_short 15.74 → 20.69 /일 | §11.259 |
| **DST 스키마 3 요건에 채널별 국소 기준선 · 채널별 전하 · 채널별 PSD 추가 (사용자 결정)** | 메아리의 가장 정확한 판별은 ch0 국소 기준선이 정상(176)보다 낮은가 ★ 10 단계 : ch0 국소 기준선이 em1 대용보다 많이 잡고(4237 기준선만 595 대 em1 만 236), 채널별 PSD(ch1 t30)가 합보다 낫다는 근거 확보 | §11.259 · §11.260 |
| ✅ (12-27 사용자 결정 : 유지, 굿런 v1 72 런 불변, §11.261) **DRAM 미정렬 굿런 4 개(4237 · 4280 · 4292 · 4294, 10.9 일)를 굿런에 둘지 (사용자 결정)** | ★ 10 단계 P6 결과 : 4280 · 4292 · 4294 는 이웃 정렬 런과 구별 안 되고 4237 만 작은 차이(시기 효과와 구분 안 됨, 추정) -- 굿런 유지 권고. 감시자 DRAM 검사는 11-05 부터라 그때는 못 걸렀다 | §11.259 · §11.260 |
| **X1 컷을 선택 컷에 넣을지 (사용자 결정)** | delayed 뒤 400 µs 안 표식된 타겟 사건 · 포화 · 12 MeV 초과 single 없음 : 신호 효율 0.9959 ± 0.0005, 3~7 MeV N_short 3.75 → 1.98 ± 0.35 /일(기대 대비 10.9 → 5.8 배), DST 재생성 불필요. 정식 값은 9 단계 | §11.258 |
| **prompt 창 위 끝을 5.9(또는 5) MeV 로 낮출지 (사용자 결정)** | 3~7 MeV 창의 5.9~7 MeV 는 기대 IBD 의 7.0 %(0.024 /일)뿐인데 X1 뒤 28 µs 꼴 배경의 약 절반이 거기 있다 | §11.258 |
| **DST 스키마 3 요건에 '표식 뒤 150 µs 안 타겟 사건을 표식 달아 남기기' 추가 (사용자 결정)** | multiplicity 가림을 없애려면 필요. IBD 창에서의 추가 이득은 X2 수준이라 작다(추정) | §11.258 |
| **`--adc-cut 120` 채택 여부 (사용자 결정)** | 쌍 생존 0.853 -> 0.952(+12 %). 굿런 72 런 mode 2 DST 재생성(약 11 h 추정, 상한 묶음)이 따르고 veto 가 약해질 때의 배경 증가는 미측정 | §11.256 |
| **배경을 줄일 방향 (사용자 결정, 8 단계 진단 끝)** | 3~7 MeV 에서 11.4 배(10.4~23.3, 분산 기준) 필요. prompt 5.9 MeV 이상 쌍(25 %)은 단일 중성자 포획 꼴이 아니다 -- 다중 중성자 꼬리표 가설은 내림(multiplicity 아래서 성립 안 함), mode 2 표식 가림 가설은 8 단계에서 확인. PSD(FoM 0.5)는 효과 작음 ★ 12-26 8 단계 : 가림 기전 확인, X1 로 3~7 MeV 28 µs 꼴 배경 절반(3.75 → 1.98 /일), 남는 것 = 빠른 중성자 + 긴 성분 3.7 /일(원인 미해결). 9 단계 진행 중 | §11.257 · §11.258 |
| **원자로 on/off 시험 (메인 검출기로는 불가로 정리)** | P1/P2 는 문턱 변경과 섞였고 P1 − P2 관측 차(3~7 MeV +0.18 ± 0.83)는 기대 차 0.064 의 13 배 오차. 메인 검출기 수집은 10-13 에 끝남 -- 새 on/off 는 다른 설정으로 2 호기 재가동 전후를 받는 경우만(추정) | §11.257 |
| **n-H 지연 창 2-100 µs 채택 여부 (사용자 결정)** | 2-100 은 2-400 의 약 0.47 배(416.3 대 889.4 /일)이고 우발이 줄어 오차가 절반. 선원 실측 수용률은 순수 지수 가정보다 낮다(Cf 0.938 · AmBe 0.835) | §11.255 |
| **n-Gd DT_MIN 1 대 2 µs (사용자 결정)** | 쌍둥이 1~2 µs 는 0.40 /일뿐이라 그것만으로 근거가 못 된다. 동결 31.64 대 운영 30.32 /일 | §11.255 |
| **사건 단위 veto 손실을 효율로 넣을지 · 06-18~19 제외 여부 (사용자 결정)** | 저에너지 띠에서 7.6 % (06-18 0.856 · 06-19 0.827 는 낮음). 쌍에 두 번 걸릴 수 있다(추정) -- 6 단계가 선원 런으로 재볼 것 | §11.255 |
| **우발 추정법 채택 (사용자 결정)** | 권고 : 가상 prompt + 고립 보정(런별 규격화 필수, ρ 직접 측정 889.4 ± 24.7). 운영 지표 표 · 분석팀 코드의 off 창 방식은 n-H 를 약 2.3 배로 낸다 (n-Gd 는 1 % 안) | §11.254 |
| **n-Gd 는 동결 틀과 보정 틀을 나란히 본다 (5 단계 결과 뒤 결정)** | 보정 틀만 9~10 월 5~13 % 하강, T1 − T5 3.7σ. 원인 후보(창 가장자리 · 포화 제거 효율 · g_high)는 5 단계에서 가른다 | §11.254 |
| **메인 분석 기준선 veto 정의 (사용자 결정)** | 권고 U150 = mode 2 ∪ 타겟 표식 150 µs, n-H 용 변형 U150B1000. 그 전까지 4 단계는 U150 기준선 + mode 2 M150 대조 둘 다 낸다. n-H 는 M150 에서 T5 − T1 3.7σ, U150 에서 1.4σ (§11.254) | §11.253 · §11.254 |
| **운영 지표 표의 우발 편향을 고칠지 · 분석팀에 알릴지 (사용자 결정)** | BuildMetrics · legacy 표가 같은 off 창 방식이라 메인 검출기 런 4280~4379 의 n-H 값이 크게 과대. 코드 갈래 + 표 의미 변경 ★ 4 단계 : n-H 상관 율이 옛 off 방식의 약 2.3 배(889 대 2,046 /일), 고치는 방법 후보 = 가상 prompt + 고립 보정 (§11.254) | §11.253 · §11.254 |
| **DST 스키마 3 재생성 여부 (사용자 결정, 약 11 h 추정)** | 샤워 대리 지표 · q0/q1 · 포화 폭 · PSD(T_Sat)를 담으려면 dst-build 재생성 | §11.253 |
| **DAQ_runsummary 시트 줄 순서 정렬 여부 (사용자 판단)** | 빛샘 런 5 개(4408 4414 4417 4421 4422)가 4477 과 4478 사이에 붙어 있다. 값은 맞다 | §11.251 이어서 |
| ✅ (12-24 19:2x) **외장하드 백업 제외 목록** | run 4222~4379 를 `store:~/sykim/backup_log/backup_skip.txt` 에 넣었다(159 줄, 004222 제외 · 004380 대상 확인). 풀려면 줄을 지운다 | §11.250 |
| ✅ (12-24 19:2x) **굿런 기준** | v1 = 72 런 109.84 일(1 시간 미만 8 런 · 시험 문턱 4 런만 뺌), `/scratch/Analysis/main-v1/tables/goodruns_v1.tsv` | §11.250 |
| ✅ (12-24 19:2x) **영광 이전 자료의 수집 장소** | 사용자 확인 : 전남대 황칠연구소(분류 `CNU`, run 1~3783). V 와 T1·T2 의 참고·교정 자료 해석은 분류자 해석 그대로 | §11.250 |
| **run 4498 을 정상 런(onlbit 1)으로 채운 것이 맞는지 (사용자 결정)** | 선례(4416 · 4423)대로 etime 11:25:28 · nfadc 1,042,908 로 채웠다. 꼬리 00630 격리 · sub 629 부분 PRD(104/1,372). 원치 않으면 onlbit 0 | §11.252 |
| **rcterm 모니터 소켓 재연결 · 감시자의 정상 마감 시도 코드 보강 여부 (사용자 결정)** | 같은 약점으로 런을 잃은 것이 두 번째. C++ 변경 + 감시자 재기동이 따른다 | §11.252 · §6 |
| **수집을 별도 scope 로 띄우거나 systemd-oomd(root)를 둘지 (사용자 결정)** | 수집과 이 세션이 같은 cgroup. 상한 규칙만으로는 사람이 지키는 것에 의존 | §11.252 |
| **faultwatch late 문턱을 케이블 재체결 전까지 올릴지 (사용자 결정)** | 지금 `faultwatch_late_frac` 0.02:0.04 그대로. ch13 이 다시 켜지면 `trigger_fault`, 가라앉으면 `trigger_fault_resolved` 가 전문가 목록에 되풀이될 수 있다. 12-25 에 오케스트레이터가 0.06:0.10 을 임시로 넣으려 했으나 세션 권한 검사로 거부돼 안 넣었다 | §11.251 ② |
| **06-14 14:36 · 16:04 · 19:40 무렵 PMT A 신호선에 무엇을 연결했다 뗐는지(분배기 · T · 스코프 · 추가 케이블), 지금도 붙어 있는지 (사용자 답)** | 타겟 이득 +13 % 계단의 원인 -- 이제 PMT A 신호 경로(커넥터 · 케이블 · 종단 · 베이스)가 핵심(§11.259, 설정 사본 · pedestal 은 그대로). 가르는 법 : FADC 입력에서 PMT A · B 케이블 맞바꿈(§11.259 5.9). 시트 'Time after HV ON' 이 4234 에서 1m (HV 를 내렸다 올린 것으로 보임), HV 설정값은 시트·rundesc 모두 1680 / 1642 V  ★ 12-27 : 일그러짐은 06-14 14:36:41 에 처음 나타나 48 분, 16:04:30 에 8 분, 19:41 부터 굳음 (§11.262 ②) | §11.251 ⑦ · §11.262 |
| **메인 분석의 쌍 선택 컷 : 동결본(prompt 12 MeV · n-Gd dt 1 µs) 대 10 월 운영 판(10 MeV · 2 µs) (사용자 결정, 5 단계에서)** | 둘의 차이는 n-Gd 79 런 합 ibd +182 (동결이 많음) | §11.251 ⑤ |
| **시간 의존 이득 보정을 기준선으로 채택할지 (사용자 결정)** | 오케스트레이터 기본안 : 채택, '보정 없음' 은 변형. 2b 가 g(t) 와 닫힘 시험을 낸다 | §11.251 ⑦ |
| **ojk 의 분석 헤더 파일 자체를 저장소(git)에 넣을지 (사용자 결정)** | 지금은 md5 목록(`tools/monitor/ana-header.md5`)과 mkops 스크립트만. 파일은 `/home/frontend/DAQ/ana-frozen/` | §11.251 ⑥ |
| **PMT 33(ch13, 판 7) 신호 케이블 재체결 (사용자·현장)** | 12-19 오후부터 off50 49~51 %, 12-24 16 시부터 비트가 켜져 n=4,5 +6 Hz. ★ 12-25 06 시대 가라앉음(케이블 미조치, 재발 가능 -- 12-24 14~16 시에도 한 번 가라앉았다 다시 오름). 작업 전 `touch /Data_ssd/LOG/chainwatch.hold`, 뒤에 10 분 자료로 off50 이 3 % 대로 돌아오는지 확인  ★ 12-27 정정 : 첫 재발은 12-13 07 시 무렵(§11.262 ③), 12-27 에도 비트 꺼진 사건의 S_ADC>50 몫 33~50 % ★ 12-28 21:25 경 재체결(부분 개선, 0.48 → 0.12, WARN) · fieldlog 두 줄 남김 → §11.265 | §11.250 · §11.262 · §11.265 ★ 12-29 새벽 다시 0.23 안팎(ALARM), §11.265 이어서 |
| **12-29 로테이션 뒤 run 4504 의 PMT 33 첫 판정 확인 (세션)** | 새 런은 pedestal 을 다시 잰다. OK 로 돌아오면 해소 메일이 자동으로 가고, WARN/ALARM 이면 케이블 반대쪽 끝 · 케이블 교체를 사용자 판단으로 | §11.265 |
| ✅ (12-24 19:2x) **분석 헤더 기준 (사용자 결정)** | 동결본(8b15280)을 기준선으로 확정, 새 상수는 2 단계부터 변형 비교. ★ 12-25 : 동결본은 9 월 판이고 10~12 월 운영 표 컷과 다르다(아래 쌍 선택 컷 행) | §11.250 · §11.251 |
| **다음 외장하드 백업 회차는 플라스틱 실험 런(run 4380~)을 옮긴다 (사용자 결정)** | 서버에 남겨야 하면 `backup_skip.txt` 에 추가. 제외 목록 밖 대상 126 런(옛 잔여 + 4380~4496) | §11.250 |
| ✅ (12-25 10:16 d7944c0) **모니터링 코드의 분석 헤더 기본 경로를 동결본으로** | 프로필 ops(기본)/frozen 배포, 가드 md5, 판별 빌드 자리. websummary 는 10:27 회차부터 20 런 처리 | §11.251 |
| ✅ (12-24 19:26) **전문가 목록에 ch13 문제 알림** | 메일 발송 rc=0, 15 주소(12-25 정정 : 13 주소). faultwatch `trigger_fault` 가 나가면 ch13 탓으로 읽는다 | §11.250 |
| ✅ (12-14 04:04 적용 : 1 fail2ban · 2 sshd · 4 계정 잠금 · 5 journald · ★ 04:50 재실행 3 방화벽 · sklee 잠금 완료, 경희대 프로브 4527 닫힘) **`sudo bash /Data_ssd/LOG/security-20261213/harden2-root.sh --apply 3 4 --lock sklee` 재실행 (사용자, root)** | 3 번(HV 4527 차단, hvnet 존)이 NM/firewalld 존 불일치로 안전하게 멈췄고 고친 판은 검토 승인. 실행 뒤 Claude 세션이 harden2.log · 경희대 프로브(4527 닫힘 · 50022 열림) · 크레이트 ESTAB 1 확인. 런 교체(00:48) 10 분 전부터는 스스로 건너뜀 | §11.249 |
| **GECO 화면에서 HV 전압·전류가 평소 값인지 (사용자)** | 4527 이 인터넷에 열려 있었고 바깥 소켓 15 개(12-10 13:4x 부터 ESTAB 1; ★ 12-14 정정 : 그중 1 개는 조사용 프로브, 낯선 주소는 14 개) -- 12-14 04:50 에 4527 차단·소켓 정리 완료, 설정값 대조는 못 했다 -- 화면 갱신과 평소 값 확인 | §11.249 |
| ✅ sklee 잠금(12-14 04:50 완료) · **RustDesk 2 단계 인증 켜기 (사용자)** | sklee 11-02 비밀번호는 본인이 설정한 것으로 확인, 안 쓰므로 잠금. RustDesk : 설정 -> 보안 -> 2FA -> 인증 앱 QR -> 6 자리 코드, 신뢰 기기 예외 끄기. ✅ frontend 의 남의 키 4 줄은 12-14 04:15 삭제 | §11.249 |
| **fail2ban 규칙을 '하루 5 번' 으로 바꿀지 (사용자 결정)** | 지금 '10 분 5 번' 은 12-01~14 비밀번호 실패 61,651 건의 18.0 % 만 막을 시도였고 '하루 5 번, 1 일~1 주' 는 93.3 %. 실질 방어는 AllowUsers + root 금지 | §11.249 |
| **실험실 화면(DISPLAY :1)에 polkit 인증 창이 떠 있으면 취소 (사용자)** | 검토자의 비root 재현 때 떴을 수 있다(추정, 확인 못 함) | §11.249 |
| **cheong 에게 /dev/shm 밖으로 옮기라고 · ojk 에게 61.245.189.34 확인 (사용자)** | 약 징후 알림(`[보안·참고]`)은 새 경로일 때만 오고 채굴기가 아니다 | §11.249 |
| **ssh 키 전용 전환 (harden2 6 번, 사용자)** | ojk 가 키를 넣은 뒤 | §11.249 |
| ✅ (12-27 확인 : work-web main = origin/main 3b99d3e, §11.261) **GitHub push (사용자)** | 12-14 자격증명 만료로 실패, 12-25 에도 미반영 가능 -- `git -C ~/DAQ/work-web status -sb` 로 앞선 커밋 수를 보고 `git -C ~/DAQ/work-web push origin main` (12-25 기록 커밋 시도 결과는 §11.251 보고) | §11.249 · §11.251 |
| ✅ (12-09 00:45 케이블을 다시 끼워 해소) **실험실 조명 · 판 7 PMT 33 쪽 차광 확인** | ch13 비트 꺼짐 & S_ADC>50 35 -> 3 % (run 4482). 남은 것 : 무엇을 끼웠는지 · 채널 번호 체계('PMT 33 = 채널 12') 확인 | §11.248 |
| **폐기 폴더 `/Data_ssd/DISCARDED/20261204-cable-problem` 완전 삭제 여부 (사용자)** | 4470~4473 케이블 문제 런 원시·재생 1.3 G, 다른 사본 없음, 완전 삭제(rm -rf)는 사용자 확인 뒤 (README.txt 에 되돌리기·삭제 조건) | §11.245 |
| **모니터링 분석 헤더 경로/내용 결정 (사용자)** | 12-08 13:41 에 ojk 의 `analysis3/essential/` 이 `Essential/`, `helper_functions.cc` 가 `HelperFunctions.cc` 로 바뀌어 dst-build·metrics 가 컴파일 안 됨(rc 1). 헤더 내용도 바뀜(`S1_E_MAX_MEV` 12 -> 10 등). (가) 새 트리 + 전 런 DST 재생성 / (나) 옛 판 동결 / (다) 분석 담당자와 협의. 12-09 00:3x 부터 websummary 가 4477 에서 멎는다. ★ 12-24 결과 : 동결본으로 기존 DST 재현 완전 일치, DST 단계는 새 헤더에 +0.35 % 뿐 -> 메인 분석은 동결본(`/scratch/Analysis/main-v1/frozen/essential-8b15280/`)을 기준선으로, 새 상수는 2 단계 이후 변형으로 비교할지(권고) 결정 | §11.247 · §11.250 |
| **스택 정의 채택 + 물을 것 5 개 (사용자)** | 권고 1 안 : 판 1~9, 판 켜짐 = √(A·B) ≥ 0.3·√(MPV_A·MPV_B), 9 장 전부 (164.5 mHz). 판 1 위치·간격 / B1·B2 위치와 판 12·13 비껴 놓임 / 안쪽 2~8 여부 / 판 1~4 방사선원 | §11.247 |
| ✅ (12-08 21:23 단자 수리로 해소, §11.248) **PMT 10·23·21 현장 확인 (사용자)** | 덱 14 장 `https://claude.ai/artifact/2eQZ7SnfH5MW7uarodW4ug`. 선 작업 전 `touch /Data_ssd/LOG/chainwatch.hold`. 고치면 faultwatch 의 `faultwatch_skip_channels` · `faultwatch_late_ns` 재조정 | §11.247 |
| ✅ (12-08 17:39 복구 · 21:28 보류 71 통 발송 · send_mail 수정 · 공지 완료, §11.248) **Gmail 앱 비밀번호 + 큐 (사용자)** | 새 앱 비밀번호로 복구, 밀린 34 통 발송(큐 0). 남은 결정 셋(→ 전부 완료) : 보류 71 통(`/Data_ssd/LOG/MAILQ/held-20261208`) 처분 · `send_mail.py` 535 -> rc 5 오분류 수정 · 새 알림 `trigger_fault` 를 전문가 목록에 공지할지 | §11.247 |
| **4474 DST·metrics 재계산 · 시트 PRD(GB) (분석 헤더 결정 뒤)** | 캐시 두 파일은 옆으로 치움. 시트 4474 행 PRD(GB) 0.1 -> 약 0.25 는 우리 행, 사용자 결정 | §11.247 |
| ✅ (12-08 15:44 완료, §11.247) **4474 재병합 (sub 998~1133, 94,209 사건, 사용자 결정)** | PRD sub 999~1439 가 빔. FADC 원시는 온전, 분석 결과 재병합으로 살릴 수 있는 것 94,209 사건(12-05 16:16~18:30, FADC sub 998~1133, n≥6 11,187), 18:30:33~23:37:02 의 375,835 사건은 SADC 없음(영구). 런 디렉터리 변경이라 승인 필요 (chainwatch.hold 와 함께) | §11.246 |
| ✅ (12-08 16:0x cron 가동, `scripts/faultwatch.sh --status`, §11.247) **`fault-watch.sh` 정기 실행·알람 여부 (사용자 결정)** | `/Data_ssd/LOG/cave-20261203/rise-20261205/code/fault-watch.sh` (읽기 전용). 이른 피크 n≤5 율 정상 ≈ 0, 뮤온 시각 밀림 정상 0.8 % (2 % 넘으면 고장). 지금은 손으로만 돌린다. cron/chainwatch 에 넣고 알람·메일을 걸지 결정 | §11.246 |
| **MTHRSM 4 선택에 쓸 수직 스택 판 정의 (사용자)** | 어느 판들이 수직으로 나란히 쌓인 것인지, '판 켜짐' = 비트냐 S_ADC 컷이냐. 12-07 00:00 부터의 MTHRSM 4 자료 분석 규칙 | §11.246 |
| **동굴 계수율 급증 경보 구멍 대책 (사용자)** | chainwatch 하한 0.3 Hz · 상한 20 kHz 경고라 1 -> 50 Hz(12-05 13:43~ 약 32 시간 무경보)를 못 잡음. 동굴용 상대 급증 기준 | §11.246 |
| **CUPDAQ SADC 읽기 잠 상한 여부 · `chain_tailfinish` 재활성 시점 (사용자)** | 읽기 잠은 근본 처방(바이너리 변경 + 시험 런). ★ 12-05~06 run 4474 에서 읽기 잠(PID 적분항 windup 추정)이 실제 PRD 손실을 냈다(§11.246). tailfinish 는 현재 0 -- 4470·4472 폐기로 전제 충족, 켤지 사용자 결정 | §11.245 · §11.246 |
| **케이블 수리 완료(12-04 23:3x) — PMT 10 · Type B PMT 21·23 등 MPV 는 4474 자료로 다시 (사용자·분석)** | ch10↔ch20(PMT 1/11) 입력 원위치 + PMT 17 케이블 교체. 오후 MPV 관찰은 폐기 런 기준이라 무효. 동굴 스택 판 간격·정렬 기록은 그대로 필요 | §11.245 |
| ✅ (12-08 17:39 복구, §11.247 이어서) **Gmail 앱 비밀번호 (사용자)** | 메일이 큐에만 쌓인다(§11.243). 12-04 기록은 메일을 보내지 않았고 배포 결정 뒤 따로 보낸다 | §11.243 · §11.245 |
| **★ 서버 이전 : 전원 내림 (사용자)** | 정리는 12-01 17:12 에 끝났다. ① (선택) GECO HV 채널 OFF · `scripts/pdu-power.sh off 1 2 3` ② DAQ PC `sudo umount /scratch` ③ 저장소 서버 root `umount /backup_hdd /backup_hdd_2` → `shutdown -h now` ④ DAQ PC `sudo shutdown -h now`. ①보다 먼저 GitHub push | §11.244 |
| **★ 이전 뒤 복구 (사용자 + 다음 세션)** | 서버 10.0.0.10 확인 → `/scratch` → HV 망 → PDU(TCB 먼저) → NOTICE → usbreset 2 회 → 확인 런 → GECO 채널 ON → `scripts/daq-tmux.sh` → 배열 ≈ 0.155 확인 뒤 감시자 + `rm chainwatch.hold`. 외장하드는 새 RAW 하드 + PRD-011 로 `storage-backup-mount.sh` | §11.244 |
| ✅ **(1) 옛 dataflow(90209)+backup-khu(3542929) 정지 · 새 dataflow 기동 완료 (22:33)** | 고아 rsync(883700)가 잠금 fd 를 쥐어 22:20 자동 재기동이 한 번 빠졌고, 22:32 사용자가 그것까지 세워 22:33:00 새 dataflow(pid 1454382) 기동 | §11.228 |
| ✅ **시트 Y2026B 407~411 행 (run 4441~4445, 0 사건) 삭제 (11-08 16:01)** | 사용자 승인 뒤 삭제, 406 행, 백업 sheet-before-delete-20261108160112.tsv, 되대조 통과 | §11.230 |
| **`sudo nmcli con down enp1s0` (사용자)** | 옛 1G 포트 프로파일이 .71 로 활성 -- 사용자가 내리기로 함 | §11.229 |
| **드릴을 실제 망 차단으로 재실행 (사용자)** | 11-05 드릴은 망이 안 끊겨 단계 2·9 FAIL. `sudo nmcli connection down enp0s31f6` (케이블 금지 -- USB 보드를 건드린다). 이제 드릴 모드가 메일·시트를 억제하고 끝에 드릴 런 onlbit=0 | §11.229 · docs/AUTONOMY-DRILL.md |
| **(2) 수집 재기동 뒤 자율 복구 드릴** | 전제 : 감시자 새 바이너리·시험 런·전문가 사전 공지. 망 차단은 `sudo nmcli connection down enp0s31f6` (daq_gateway 금지). `--with-power` 는 승인 뒤 | §11.228 · docs/AUTONOMY-DRILL.md |
| **(3) 4432 `Merged` 584 G 삭제 여부 결정** | 재생 가능 캐시(§11.149) | §11.228 |
| ✅ (12-08 17:39 복구, §11.247 이어서) **★ 메일 발송 계정 확인 — 11-27 01:37 부터 메일 0 통 (사용자)** | Gmail 이 login 순간 연결을 끊는다(587·465 둘 다). 큐 35 통 대기(전부 책임자용, 백업 하드 가득 2 통 포함). 계정 보안 알림·앱 비밀번호 확인 → 새 앱 비밀번호를 `config/notify.params` 의 `smtp_pass` 에 | §11.243 |
| **현장에서 판 1·2 와 판 11·12 위치 재고정 -> 30 분 런으로 지표 0.155 확인 (사용자)** | 강풍으로 11-29 01:08 부터 틀어짐(§11.243). 지표 (판1+판2)&판11 / 판11 AND 가 ≈ 0.155 로 돌아오면 정상, 0.124~0.128 이면 그대로 | §11.243 |
| **수집 재개 (사용자 지시 또는 `rm /Data_ssd/LOG/chainwatch.hold`)** | 11-30 22:28 부터 대기. hold 를 지우면 30 분 안에 chainwatch 가 감시자를 다시 띄움. 재기동 전 현장 작업 끝났는지 확인, rcterm.params 는 `_userthr20261125` 그대로 | §11.243 |
| **run 4467(11-29 01:08 이후)~4469 를 DB runlog 에 '배열 변화' 로 표시할지 (사용자 결정, 아직 안 함)** | 분석에서 제외할 구간 표시. 정상 구간은 ~ run 4467 sub 1201 | §11.243 |
| **PMT 5·27 광결합, PMT 11·13·18 차광·온도 점검 (사용자)** | E1·E2·E3b·E5c·E6 (§11.243 표). 낮 B1/B2 저하는 바람 전에도 있었음(해·열 추정) | §11.243 |
| ✅ (12-08 사용자 push 뒤 62461f8 까지 Claude 가 push) **GitHub push (사용자)** | ★ 12-04 현재 work-web 이 origin 보다 37 커밋 앞 (11-15 부터 누적; 이 기록 커밋 포함 38). 12-01 에는 24 커밋이었다. 자격증명 캐시 만료로 Claude 는 push 불가 → **전원을 내리기 전에** 진짜 터미널에서 `git -C ~/DAQ/work-web push origin main` | §11.235 · §11.244 |
| ✅ 차광 채널별 판정 반영 (11-16 밤) | 4452·4453 판정 완료 : 판 7 차광 유효, 남은 후보 판 5 PMT18 · 판 14 PMT16. §10 MTHRSM 2 줄 갱신 | §11.235 |
| **판 14 PMT16 쪽 끝 · 판 5 PMT18 쪽 끝 차광 확인, 11-16 13:50 HV · 작업 기록 대조 (사용자)** | 판 14 PMT16 은 11-16 13:50~15:45 에 비트율 557~691 -> 2,000~2,500 Hz 단독 버스트 (처음), 판 5 PMT18 은 낮 >50 x3.64 (언덕 확장). 4454/4455 (MTHRSM 6) 로 다음 오후 재현 여부도 볼 것 | §11.235 |
| **란다우 제안 THR 30 값 적용 여부 결정 (사용자)** | ★ 11-25 05:04 사용자가 자기 30 값을 직접 적용(run 4464, §11.241 — 3부 줄과 −8~+82 차이, 분석 표 어느 열과도 불일치) → 이 결정은 사용자 값으로 진행 중, 아래 줄들은 참고. 이하 직전 기록 — ★ 11-23 3부(란다우 먼저, §11.240) 줄 `mainfirst/mm_thr_line.txt` `212 253 292 …` : PMT 효율 97.9~99.3 %·430 Hz 로 1부와 거의 같음. 이하 11-22 2부(전 영역 적합) 줄 `multifit/mf_best_thr_line.txt`·`cmp/sets.tsv` : MPV−2σ_L(최종 줄 257 301 376 …)은 PMT 효율 93.2~97.9 %·418 Hz 라 효율 기준 줄(99.1~99.9 %, 442 Hz)을 권고, 결정 대기 셋은 §11.239. 이하 1부 : v2(11-21, MPV−2σ_L) `/Data_ssd/LOG/veto-landau-20261121/thr_line.txt`; 정의 선택(MPV−2σ 대 peak−2σ, 11-19 값은 §11.237) · 적용 범위·시점 · 란다우가 안 맞는 PMT(13·2·20 등) 처리. 적용하면 새 설정 파일 + 재시작. 권고: 원인 확인 뒤 | §11.238 · §11.239 · §11.240 |
| **11-19 밤 PMT 18·33 신호 감소 원인 확인 (사용자)** | run 4458 11-19 22 시~11-20 10 시 PMT 18(판 5) MPV −44 %·PMT 33(판 7) −28 %, 런 시작 pedestal 동일(신호 크기 감소). HV 전류 기록 · 그날 밤 기온/습도 · PMT 고정 상태 · 다른 날 밤 재현 여부. 11-26 부터 시간별 MPV 감시가 재발을 잡는다 (§11.242). | §11.238 |
| ✅ run 4456 (8 s) 는 시트 Y2026B 에 올라감 (11-21 확인: 원장 sent, 11-18 17:42 행) | 빼려면 사용자 결정(남의 행 아님, 우리 행) · daqerr-watch 걸지 · 11-18 PMT 20 THR 60 적용자 확인은 그대로 | §11.236 |
| **경희대 백업 재개 여부 · run 4450 사본 없음 (사용자)** | 11-14 부터 dataflow backup_enable=0. 재개는 backup_enable=1 + dataflow 재기동, 경희대 여유 3.5 T (98 %) 먼저 확인 | §11.233 |
| ✅ 차광 효과 판정 (11-16 밤) | 낮 최고/밤 최저 1.104 (4423 은 5.157), 판 7 짝 몫 2.2~2.5 %. 한계 : 차광 뒤 하루뿐 | §11.234 · §11.235 |
| ✅ run 4451 설정 확인 · notify 하한 100 복귀 (11-15) | run 4452 로 전환하며 chain_min_rate · recover_min_rate 100 으로 되돌림 | §11.233 · §11.234 |
| ✅ 판 7 차광 (11-15, 효과 확인 11-16) · ~~chainwatch sr 수정~~ ✅ 11-05 · 16:00 뒤 순간 감시는 감시자 자체 rate 마감으로 대체 | 판 7 차광 뒤 같은 설정 종일 6.5~7.8 kHz (옛 41.7 kHz 포화). 근본 대책 완료 | §11.227 · §11.228 · §11.235 |
| ✅ run 4423 DB 행 채움 · run 4428 시트 제외 (11-03 12:3x) | 4423 stime/etime/nfadc 채움(onlbit 1, 등재 대상), 4428 onlbit 0. 빛샘테스트 런 표시 완료 | §11.227 |
| **4416·4417·4420·4421 의 빛샘 분류 확인 (사용자)** | 4420·4421 은 오케스트레이터 해석으로 '빛샘테스트 런', 4416·4417 은 뮤온 데이터 런 + 분석 사용 표시만 | §11.227 |
| **4418·4419·4422 시트 제외 여부 (사용자 결정)** | 셋 다 onlbit 1 이라 sheetlog 자동 등재 대상 | §11.227 |
| **정전 뒤 남은 것** | ①~~서버 IPv4 복구·정식 마운트~~ ✅ 02:0x 사용자가 해결(서버의 10.0.0.11 이더넷 프로파일 삭제, 정식 마운트 완료) ②~~run 4417 첫 PRD~~ ✅ (PRD 66/69, 02:03) · chainwatch resumed 메일 확인 ③멀티탭 방수·위치 이전(정전 원인 = 비 + 달팽이 + 물방울 쇼트) · UPS · journald persistent 검토 ④~~GitHub push~~ ✅ (11-09 캐시가 살아 있어 push 됨, 4951abf 까지) | §11.225 |
| **Type B 판 11 한낮 저하 원인·판 10·14 14:50 계단 (텐트 온도·GECO HV 로그, 사용자)** — 11-04 낮 계수율 확인은 ✅ 두 회차 완료 (아침 0.987 · 낮 0.993, 재상승 없음, 4431 ~6.4 kHz) | 판 11 은 오늘도 한낮 저하 재현 (135 → 48~51 Hz), 판 10 은 미재현, 판 14 −15 %. 4432 14~18 시 회복 시각으로 하루 주기 확인. 판 7 HV 를 다시 켜면 THR 도 되돌릴 것 | §11.227 |
| **Type B 판 10·11·13·14·6 의 오후 저하 원인 (GECO HV 기록·텐트 온도, 사용자)** | 11-03 13~15 시에 비트율이 15~60 % 낮았다가 14:50~18:00 에 회복(총율 +410 Hz). 오후 직사 이득 저하 / 12:5x 판 7 HV OFF 작업 여파 / 직류광 후보, 전부 추정 | §11.227 |
| **해 뜬 뒤 태양빛 빛샘 재점검 (사용자 결정)** | 약한 조명 런 4410~4414 는 반응 PMT 없음. 수집은 11-01 01:22 부터 4415 뮤온 런으로 재개됨, rcterm.params = `_all30_thr200_m6`. 재점검 전에 재초기화 뒤 어둠 런 3 분, 빛은 FADC 10 kHz 아래로 | §11.224 |
| **새 하드 두 장 + 13 회차 시작 지시 (사용자)** | 12 회차는 11-24 23:33 에 끝났다(RAW-012 · PRD-009 가득, 남은 런 1,037, §11.142 백업 줄). 뽑기 전 `sudo umount`, ext4 아니면 서버 root mkfs 먼저, 같은 명령 흐름 | §11.221 · §11.170 |
| ✅ 12 회차 백업 (11-24 01:07 시작 · 23:33 종료, RAW-012 · PRD-009 가득 — 위 13 회차 행) | ✅ 11-23 22:33~36 빈 하드 두 장 마운트됨 (/backup_hdd Z4ZBZE1E ext3 · /backup_hdd_2 Z4ZCAPYK ext4, frontend 쓰기 가능, 세션 없음). 지시하시면 `--only raw`(베이 1) → `--only prd`(베이 2) 차례로. RAW-011(WFL19BTF)은 다시 꽂으면 `e2fsck -f` 먼저(11-23 22:30 저널 끊김) | §11.240 · §11.221 |
| **이 PC 의 빈 `/backup_hdd/RENE_data_backup` 삭제 (root `rmdir`)** | 11-13 사용자가 root 두 줄을 이 PC 에서 잘못 실행해 생긴 빈 디렉터리, 무해 | §11.232 |
| **수집 재개 결정** | 10-29 07:35 run 4403 으로 재개(`_typeB_3`, ~284 Hz). 이후 런 교체·정지는 사용자 결정 — 재기동 전 rcterm.params 설정 확인 | §11.222 |
| **daqerr-watch-4380 종료됨(10-17 23:08) -- 다시 걸지 결정** | 48 h 상한 스크립트라 종료. run 4394 도 감시 없이 돈다. 새 48 h 감시를 걸지 사용자 결정 | §11.220 |
| **run 4390 을 시트에서 뺄지 결정 (onlbit 0 으로)** | ch18~29 HV 전부 켜진 잘못 받은 런인데 onlbit=1 이라 sheetlog 자동 등재 대상 | §11.220 |
| **B2 (PMT 13 21 17 16 6 20, SADC ch24~29) HV · 케이블 · 적층 확인** | `_typeB_2` 로 6 채널 AND 를 걸면 0 사건 (run 4389), 분석으로 죽음/기하/배선을 못 가름. 확인 뒤 재시도 또는 `_typeB` 복귀. HV 조정 뒤 run 4390 으로 재시작됨(수집 중), rcterm.params = `_typeB_2` | §11.220 |
| **HV 망 프로파일 복구 (root)** | GECO 접속 불가 해소: `nmcli connection up "프로파일 1" ifname enp0s20f0u1u4` 뒤 재발 방지 `nmcli connection modify "프로파일 1" connection.interface-name enp0s20f0u1u4`. 실행 여부 미확인 | §11.220 |
| ✅(실패로 종료) 07:17 ch8 THR 80 전환 예약 | cron 에 ROOT 환경이 없어 실패, 사용자 pidfix 지시로 대체. run 4387 은 11:04 뒤 대기 상태 — 재기동은 tmux daq:1.2 평소 명령 (★ rcterm.params 가 `_mid3_pidfix` 임에 주의) | §11.219 |
| **13:50 자동 복귀 확인** | `restore-realert-20261016.sh` 가 chain_realert_min 720 → 60 으로 되돌리고 crontab 줄을 지운다. `/Data_ssd/LOG/restore-realert-20261016.log` 와 `crontab -l` 로 확인 | §11.218 |
| ✅ /scratch 정식 마운트 (10-17 22:4x) | 원인은 서버의 10.0.0.10 IP 중복 할당. 10.0.0.10 복귀, fstab `nofail,x-systemd.mount-timeout=30` 반영, postrun·dataflow 재기동 | §11.220 |
| ✅ GoodRuns 시트 Y2026B 행 부족 | 코드로 해결(18d9529, 그리드 자동 확장) · 10-17 12:24 13 런 등재 | §11.220 |
| ✅ `config/rundesc.txt` 갱신 | 사용자가 10-15 23:54 에 개활지 문구로 바꿈 (run 4383 부터) | §11.215 |
| 구글 사이트에 시트(DAQ_runsummary 탭)와 그림 20 장 주소 퍼가기 1회 | 발행은 09-10 부터 자동. 주소는 /Data_ssd/LOG/websummary-embed-urls.txt | §11.176 |
| 드라이브에 `_log` 4 장(45/46_*_log.png 등) 자리표시 → `publish_google.py --init` | 새 그림 이름이 map 에 없어 사이트에 안 실린다. 서비스 계정은 파일을 못 만든다 | §11.212 · §11.222 |
| ~~`metrics_source=dst` 승인~~ | ✅ 09-09 23:17 게이트 72 행 0 불일치로 전환 (사용자 지시) | §11.174 |
| 배경 레시피 v2 의 분석팀 검증 | 웹의 '(예비)' 표기를 떼려면. fast-n 사건별 제거는 PSD 개선이 필요 | §11.161 |
| 뽑은 하드 8장에 라벨 — **UUID 로** (G = ZK206APL · H = ZK2060CP 는 시리얼 병기 가능) | 메일의 '시리얼'은 USB 브리지가 지어낸 `RANDOM__…` 이다. 진짜는 `udevadm` 만 안다. 자료를 지우지 않는 한 UUID 는 안 바뀐다 | §11.170 |
| **하드 E·F 를 다시 꽂으면 `e2fsck -f` 먼저** | 09-07 21:15 에 마운트된 채 독에서 떨어져 두 하드의 저널이 끊겼다 | §11.170 |
| G·H 를 뽑기 전에 `sudo umount` | 독은 한 USB 장치라 한쪽을 뽑으면 둘 다 떨어진다 | §11.170 |
| **서버에서 `sudo bash /home/frontend/storage-backup-mount.sh ata-ST2000DM008-2FR102_ZK206HAY-part1 ata-ST2000DM006-2DM164_Z4ZBZE0A-part1`** | 9 회차 하드 마운트 + 백업 기동 (fstab 무기록). 기동 뒤 code9.log · 메일 · 시트 확인 | §11.221 |
| **하드를 두 장씩 꽂고 `scripts/backup-sheet-rebuild.sh --scan --commit`** | 시리얼 `?` 인 하드 여섯 장을 채우고 라벨을 확정한다. 라벨은 `docs/BACKUP-DISKS.md` 대로 스티커 (`RENE-ALL-001` …) | §11.187 · §11.188 |
| 새 하드부터는 `--only raw` / `--only prd` 로 베이별로 | RAW 하드·PRD 하드 분리 (사용자 지시). 라벨 RENE-RAW-002 · RENE-PRD-001 부터 | §11.188 |
| 새 그림 40 장(zip, 01~40)을 드라이브 `RENE_DAQ` 밑 새 폴더에 올리기 → `--init` | 그림 이름이 바뀌어 드라이브의 옛 20 장과 안 맞는다. 서비스 계정은 못 올린다 | §11.191 |
| 시트의 `Storage Location` | 내가 알 수 없는 값이다 (`Disk Label` 은 이제 도구가 채운다) | — |
| `/backup_hdd*` fstab 에 UUID 로 | 지금은 손으로 마운트 | §11.124 |
| NM 프로파일 주소를 `.71` 로 | 재부팅하면 공인망이 끊긴다 | §11.132 |
| ✅ fstab 에 `nofail` 복원 (10-17 22:4x) | 저장소가 늦게 뜨면 부팅이 멎는다 -- 적용됨 | §11.133 · §11.220 |

**★ 이어받을 때 밟기 쉬운 것**

```
1  ★★ 두 기계가 같은 트리를 만진다. 저장소 서버의 /data = 이 PC 의 /scratch.
     서로의 프로세스를 볼 수 없다. 지우는 작업을 켜기 전에 저쪽에서 백업이
     도는지 반드시 볼 것 (§11.151 에서 7시간 38분을 날렸다)
2  ★ postrun 에는 잠금이 없다. 두 벌이 같은 런을 처리하면 carry 가 어긋난다.
     띄우기 전에 pgrep 으로 확인할 것
3  pgrep -f 로 프로세스를 찾지 말 것. 다섯 방향으로 오탐한다 —
     저장소 경로의 'rcterm' · $( ) 서브셸 · 나를 띄운 셸의 argv ·
     이미 죽어 ps 가 빈손인 것 · ★ 감시 명령줄에 든 대상 이름(§11.183).
     pgrep -x 를 쓰거나 계보를 빼거나, 잠금 파일 보유자(fuser)로 잡아라
     (§11.67 · §11.119 · §11.141 · §11.145 · §11.183)
4  ★ pkill -f 는 자기 셸을 죽인다. PID 로만 죽일 것 (이 세션에서 세 번 밟았다)
5  ★ ps -eo pid= -p <pid> 는 -e 가 이겨 모든 프로세스를 낸다. 조건이 영원히 참이다.
     ps -p <pid> 로 볼 것
6  운영 디렉터리에서 소스를 고치지 말 것. 별도 클론에서 고치고 git pull (§8)
7  0 Hz 이면 보드를 파기 전에 HV 부터 물을 것 (§11.131)
8  bash `local a=$1 b="${a}"` 는 b 가 빈다. 나눠 쓸 것 (§11.139)
9  awk 의 NR==FNR 은 첫 파일이 비면 무너진다. FILENAME 으로 가를 것 (§11.152)
10 du -sb 로 두 파일시스템을 대조하지 말 것 (§11.140)
11 cron 이 도는 메일 큐에 '보내지 않을 파일' 을 두지 말 것 (§11.146)
12 외장하드는 umount 하고 뽑을 것 — 09-07 에 마운트된 채 떨어져 저널이 끊겼다. 그리고 full 로 옮긴
     마지막 조각은 parts_index 에 없다. 런을 복원하려면 §11.170 의 표부터 볼 것
13 옛 판 dataflow 를 세울 때 `fuser /tmp/.dataflow.1001.lock` 로 잠금 보유자(고아 rsync)까지 확인할 것 — 옛 코드는 자식에게 flock fd 9 를 물려 chainwatch 자동 재기동이 "이미 실행 중" 으로 빠진다 (§11.228)
14 상한 없는 무거운 계산 금지 -- 분석 배치는 `systemd-run --user --scope -p MemoryMax=… -p MemorySwapMax=0` 안에서. 수집과 이 세션이 같은 cgroup 이라 OOM 이 수집을 끊었다 (§11.252)
15 묶음의 memory.peak 는 파일 캐시 포함 — anon 을 볼 것 · off 창 우발 추정은 뮤온 veto 아래에서 과소 (§11.253)
16 가상 prompt 우발도 실제 prompt 의 상관 이웃 때문에 과대 -- 곁띠 닫힘 비로 보정 · 표의 비교 열은 코드에서 정의를 확인한 뒤 읽을 것 (§11.254)
17 가상 prompt 우발은 런별로 규격화 -- 전역 비는 n-H −73 /일 · 배치 스크립트 `rc=$?` 는 `$(date)` 뒤라 늘 0, 완결은 출력 표식으로 (§11.255)
18 선원 태그 띠가 포획 봉우리와 겹치면 지연 효율이 낮게 나온다 · dt 히스토를 묶으면 첫 칸(1~2 µs)이 맞춤에서 빠져 N_short 가 달라진다 · 띠 경계 칸은 이웃 띠에 겹쳐 합이 커진다 (§11.256)
19 칸당 수가 적은 히스토를 관측 수 분산 가중으로 맞추면 맞춘 합이 칸당 약 −1 개 낮아진다(긴 성분 −1~−7 /일) -- 모형 기대 분산 되풀이 가중 · 포아송 가능도 + 모의 닫힘 (§11.257)
20 새 분석 커널은 앞 단계 커널과 쌍 수 · 규격화 값을 전 런 대조할 것(8 단계 1 차 판 upper_bound 한 줄 = +24 쌍) · multiplicity 가 보는 T_Singles 에는 표식된 사건과 표식 뒤 150 µs 가 빠져 있다 -- 쌍 뒤에 표식이 따라오는지 따로 볼 것 (§11.258)
21 고정 시간차로 따라오는 사건은 물리 상관으로 읽기 전에 원시 파형부터 볼 것(메아리 = PMT A 기준선 출렁임) · 순서 뒤집은 대조군의 우발은 거울 방식 · 효율을 잰 선원 런과 물리 런의 검출기 상태가 같은지 확인할 것 (§11.259)
22 M4 의 PSD 는 PMT B(ch1) 단독으로 · γ 기준은 delayed 또는 정리한 표본으로(clean single 그대로 쓰지 말 것) · 성능 수치는 기준 표본과 함께 (§11.260)
23 검토 · 시험 probe 는 격리 사본 + 기록기에서만 -- 가짜를 넘기기 전에 옵션 이름을 소스에서 확인하고, 기록기는 --dry-run · --status 를 원본으로 넘길 것 (05:04 실험실 알람 사고, §11.262 ⑧)
24 운영 표식(/Data/LOG/ops-repo.path)이 가리키는 저장소가 아닌 곳에서는 알람이 안 울리고 메일이 rc 7 이다 -- 작업 클론에서 메일이 안 나가는 것은 정상, 세션 메일은 운영 디렉터리에서 (§11.262)
25 추출기를 바꾼 뒤 같은 구간을 다시 승인할 때는 옛 지문(`fp/<런>.tsv` · `wf/<런>`)을 옆으로 옮긴 뒤 `--seed` -- 안 옮기면 이미 있는 묶음을 건너뛰어 옛 표본이 그대로 남는다. seed 는 잠금을 쥐므로 200 서브런 조각으로, cron 5 분 회차 직후에 (§11.263 이어서)
26 운영 pull 도 개입이다 -- 새 코드가 옛 코드가 쓴 상태를 이어받는 첫 자리(첫 런 QA 의 `qa_t` 등)를 본 뒤에 끝낸다. 지킬 시각 : 5 분 회차 경계 · 분 끝자리 2 · 7(extwatch) · 로테이션 ±10 분 (§11.264)
27 `--install-cron` 을 부르는 시험은 HOME 도 격리한다 -- 안 하면 홈에 1 바이트 `crontab.bak-*` 가 쌓인다(37 개). git 이력을 읽는 시험은 `git archive` 사본이 아니라 clone 에서 (§11.264)
28 `EventType` 은 `S_ADC` 가 문턱값을 넘는가로 정해진다 -- type 1 율만 보면 veto 기준선 문제를 타겟 감소로 읽는다(run 4237 · 4239), type 1 + 3 과 나란히 볼 것 (§11.264)
```

### 2026-08-28 — `/backup_hdd` 를 되살리고, 시트 등재를 자동화했다

#### 11.124 ★★ `/backup_hdd` 재발 — 이번엔 이름이 바뀌는 순간을 실측으로 잡았다

§11.123 이 "끊겼기 때문에 이름이 바뀐다"고 적어 둔 그 인과를, 이번에는 **고장 난
상태 그대로** 확인했다. 08-27 저녁 전송이 79% 에서 죽고 그 뒤 2,000개가 연속 EIO.

```
findmnt /backup_hdd   ->  /dev/sdb1   ext4 rw        <- 마운트는 sdb1 을 가리킨다
ls /dev/sd*           ->  sda sda1 sdc sdc1          <- ★ sdb1 이 없다
lsblk                 ->  sdc 1.8T ST2000DM008-2FR102 ZK2060HX  usb
ls /backup_hdd        ->  Input/output error         <- 읽기조차 안 된다
```

**마운트가 유령이 된 것이다.** 디스크가 버스에서 떨어졌다 `sdc` 로 다시 붙었는데
마운트는 사라진 `sdb1` 을 계속 붙들고 있어, 모든 접근이 EIO 가 된다. rsync 가
마지막에 `mkdir PRD` 까지 실패한 것도 전부 이것 하나 때문이다.

**★ 이때 `df` 값을 믿지 말 것.** 죽은 장치의 캐시된 수치를 보여 준다. 이번에는
`266G 사용 / 1.5T 여유` 라고 나왔는데, 마운트를 다시 하니 252G 였다.

**★ 확정된 대처는 여전히 속도 제한 하나뿐이다.**

| 날짜 | 속도 | 결과 |
|---|---|---|
| 08-26 | `--bwlimit=30M` | **31분 52초 무사** |
| 08-27 | 제한 없음 (78.97 MB/s) | 79% 에서 재발 |
| 08-28 | `--bwlimit=50M` | 진행 중. **50M 이 안전한지는 아직 모른다** |

**고칠 것 셋 — 이번에 둘만 했다.**

```
① 마운트를 UUID 로            ✅ 했다.  mount -t ext4 UUID=26f4448e-... /backup_hdd
② fstab 에 등록               ❌ 아직.  /etc/fstab 에 이 디스크 항목이 아예 없다.
                                 손으로 device name 마운트라 rename 에 무방비다
      UUID=26f4448e-dfbb-43ed-ba95-0b2df8f3445f /backup_hdd ext4 defaults,nofail,x-systemd.device-timeout=10 0 2
③ e2fsck                      ❌ 아직.  umount 뒤 바로 마운트했다.
                                 저널이 끊긴 뒤라 전체 검사가 필요하다. 다음 정비 때
```

**★ UUID 가 §11.123 의 기록과 다르다.** 그때 적은 것은
`ad07fc77-ca3d-4763-afcb-8ee541213a34` 인데 지금 `sdc1` 은
`26f4448e-dfbb-43ed-ba95-0b2df8f3445f` 다. 그 사이에 포맷했거나 그때 기록이
틀렸거나 둘 중 하나인데, **마운트가 안 되는 상태에서 확인할 수 없어 확정하지
못했다.** 추측으로 적지 않는다.

**★ 로그 폭주가 증거를 지웠다 — 다음에 밟기 쉬운 함정.**

```
dmesg 전체 8,236 줄  =  전부 같은 EXT4 warning 한 줄 (dx_probe ... error -5)
가장 오래된 항목이 17:59:39   ->  실제 USB 끊김 순간은 링버퍼 밖으로 밀려났다
```

원인 자체는 §11.123 에서 확정했으니 이번엔 지장이 없었지만, **다음엔 그 순간을
못 볼 수 있다.** 이 디스크에 큰 전송을 걸 때는 같이 띄워 둘 것 :

```bash
dmesg -w > /tmp/dmesg-watch.log &
```

#### 11.125 ★★ 구글시트 등재가 8월 24일에 멈춘 이유 — 자동화가 아예 없었다

사용자 지적 : "DAQ 파이프라인 후반부의 시트 작성이 8/24 이후로 안 되고 있다."
**파이프라인의 문제가 아니었다.**

```
crontab -l                    ->  no crontab for frontend
systemd timer                 ->  tmpfiles-clean, grub-boot-success 둘뿐
append_runs.py 를 부르는 코드  ->  저장소 전체에 0 곳
                                  (유일한 언급은 발표자료 생성기 안의 설명 문자열)
```

`postrun` · `dataflow` · `backup-khu` · `monitor-all` 어느 것도 시트를 건드리지
않는다. **세션마다 사람이 손으로 `--commit` 을 돌리는 절차**였고, 그것이
§11.86 · §11.92 · §11.97 · §11.105 에 매번 기록돼 있다. 시트 마지막 행이
Run 4306 이고 그 Start Date 가 정확히 2026-08-24 다 — 그 등재가 마지막 작업이었고,
바로 그날 밤 10G 교체로 전체를 정지한 뒤 세션이 네트워크 → TCB 보드 → `/backup_hdd`
장애로 이어지면서 **수집은 멀쩡한데 등재만 밀렸다.**

**밀린 3개를 등재했다.** 쓰기 전에 개수를 대조해 전부 완결임을 확인했다.

```
4307   FADC 971  = SADC 971  = Merged 971  = PRD 971    16h10m  75.0 / 71.1 GB
4313   FADC 1440 = SADC 1440 = Merged 1440 = PRD 1440   23h59m  109.3 / 103.6 GB
4314   FADC 1440 = SADC 1440 = Merged 1440 = PRD 1440   23h59m  109.5 / 103.8 GB

기록 범위  A310:S312 (3행).  309 -> 312 행
검증       읽어 되대조 -> Run 311개, 중복 0, 정렬 위반 0, 312행 밑 잔여물 없음
           바로 위 309행(4306)이 그대로임을 확인
제외       4308~4312 (onlbit=0, TCB 보드 장애) · 4315 (수집 중)
Data issue 셋 다 비움 — 전부 완결이다
```

**★ 4313 은 `/data` 와 `/scratch` 양쪽에 있었다.** `/scratch` 쪽은 dataflow 가
옮기는 중이라 PRD 가 643개뿐이다. `append_runs.py` 가 `/Data_ssd:/data:/scratch`
순서로 앞을 이기게 고른 덕에(§11.47) 완결본을 썼다. **한 곳만 봤으면 틀린 용량이
들어갔을 것이다.**

#### 11.126 자동화 — `scripts/sheetlog-auto.sh` (사용자 요청)

```
규칙   밀린 런이 5개 이상이면 즉시, 아니면 24시간마다 한 번. 쓸 때마다 메일
검사   cron 이 매시 07분에 부른다. 조건이 맞을 때만 쓴다
상태   scripts/sheetlog-auto.sh --status      (읽기 전용)
로그   /Data_ssd/LOG/sheetlog-auto.log        상태 : .../sheetlog-auto.state
```

**★ 완결 게이트가 이 스크립트의 핵심이다.** 후처리가 덜 끝난 런을 쓰면 PRD 용량이
모자란 채로 박히는데, **시트는 기존 행을 고칠 수 없으므로 영영 틀린 값이 남는다.**
그래서 `FADC 개수 == PRD 개수` 인 런까지만 쓰고 그 뒤는 다음 주기로 미룬다.
`append_runs.py --limit` 으로 잘라 넘긴다. badrun 격리분은 하위 폴더라 최상위
개수에서 빠지므로(§5.9) 이 판정이 그대로 맞는다.

곁들여 `daq-notify.sh` 에 `sheetlog` 사건을 더했다(ON 맵 · params 파서 ·
`notify.params(.example)` 의 `on_sheetlog = mail`). 감시자가 이 파일을 부르고
있으므로 **§11.42 대로 임시 파일에 쓰고 rename** 했다.

**검증 — 시트도 하드웨어도 건드리지 않고 전수**

가짜 `append_runs.py` 로 바꿔치기해 실제 판단 코드를 그대로 돌렸다.

| 시험 | 결과 |
|---|---|
| 6개 밀림 · 전부 완결 · 0시간 | 문턱으로 즉시 등재 (6런) ✅ |
| 2개 밀림 · 전부 완결 · 0시간 | 대기 ✅ |
| 2개 밀림 · 전부 완결 · 30시간 | 일일 등재 (2런) ✅ |
| 6개 밀림 · 2번째가 미완 · 0시간 | 대기 (완결 1개뿐) ✅ |
| 4개 완결 뒤 미완 · 30시간 | **4런만 등재, 4315 부터 미룸** ✅ |
| 완결 게이트 6런 | 4307·4313·4314 통과 / 4315(수집 중)·4308(부팅 실패)·없는 런 차단 ✅ |
| 알림 호출 | 사유 · 등재 런 · 미룬 것 · 기록 범위가 본문에 담긴다 ✅ |
| **cron 환경 (`env -i`)** | 정상. **환경변수가 없어 죽는 것이 cron 의 고전적 함정이다** ✅ |

**★ 상태 파일을 심어 두었다.** 손으로 등재한 시각을 `last_commit` 으로 넣지
않으면 첫 cron 이 "24시간 경과"로 읽고 곧바로 또 쓴다.

#### 11.128 메일 수신자 — 전문가 목록을 6 -> 11 명으로 (사용자 요청, 2026-08-29)

사용자가 8개 주소를 주며 "목록에 없으면 추가"를 요청했다. **그중 3개는 이미
전문가 목록에 있었다**(`cheong112358` · `opercjy` · `gs1706`) — 이 겹침이 어느
목록을 뜻하는지 알려 주는 단서였고, 확인 뒤 전문가 쪽에만 넣었다.

```
새로 넣은 5개  phortion@naver.com · sunkyu131@chonnam.ac.kr · byang@chonnam.ac.kr
               lwj1852@snu.ac.kr · jsjang@gist.ac.kr
```

**★ 어느 목록이냐가 결과를 크게 가른다.** 두 목록은 독립이다.

```
mail_to        (책임자 1명)  restart · stale · recovered · backup_audit · sheetlog
                             -> 일상. 하루 여러 통 간다
mail_to_expert (전문가 11명) recovery_failed · fatal
                             -> 사람이 현장에 가야 할 때만
```

전문가에 넣었으므로 **평소에는 이 11명에게 메일이 가지 않는다.** 일상 알림까지
받게 하려면 `mail_to` 에도 넣어야 하는데, 그건 하루 여러 통이라 별개의 판단이다.

**시험 발송은 하지 않았다.** 남의 메일함으로 실제로 나가는 것이라, 확인은
`send_mail.py --dry-run` 으로 했다(수신자 11명 전원 정확히 해석됨). SMTP 경로
자체는 전날 routine 발송이 `rc=0` 으로 성공해 이미 살아 있음이 확인돼 있고,
전문가 경로는 수신자 목록만 다르고 같은 코드를 탄다.

`config/notify.params` 는 자격증명이 들어 있어 `.gitignore` 대상이다 — **이 변경은
저장소에 남지 않는다.** 새 PC 에서는 §0.0 대로 직접 채워야 한다. 바꾸기 전
사본을 `config/notify.params.bak-<날짜시각>` 으로 남겼다.

### 2026-08-26 — 10G 링크 개통. 그리고 TCB 보드는 전원 재투입으로만 풀렸다

#### 11.115 ★★ 스토리지 링크를 100 Mb 에서 10 Gb 로 — 실측 69~109 배

§11.114 가 "올린 뒤 다시 실측해 문서를 갱신하라"고 지목한 그 작업이다.

```
새 카드   Intel X710-2 for 10GbE SFP+ (i40e), 03:00.0/03:00.1
          enp3s0f1  DAC 직결, 10 Gbps Full, 오류 0        <- 이것만 쓴다
          enp3s0f0  케이블 없음
옛 카드   enp1s0 는 건드리지 않았다. 케이블만 빠졌다
```

**★ 옛 `enp1s0` 은 사실 10G 카드였다.** Aquantia AQC113CS(10GBase-T)인데 100 Mb
로 협상되고 있었다. §11.12 가 "속도 협상/배선 문제"로 의심한 것이 맞았다.

**설정 — 이 PC 쪽은 이것이 전부다.**

```bash
nmcli connection add type ethernet ifname enp3s0f1 con-name storage10g \
      ipv4.method manual ipv4.addresses 10.0.0.11/24 \
      ipv4.never-default yes connection.zone trusted connection.autoconnect yes
nmcli connection modify enp1s0 connection.autoconnect no    # 옛 프로파일
```

- `never-default` — 기본 경로가 이리로 새면 인터넷이 사설 링크로 나간다
- `zone trusted` — 옛 `enp1s0` 이 있던 존과 같게. `public` 은 `enp0s31f6` 전용이다
- **`10.0.0.11` 을 그대로 옮겼다.** 저장소의 스크립트가 이 주소를 하드코딩한 곳이
  하나도 없음을 확인했고(문서에만 나온다), 그래서 fstab 도 코드도 고칠 게 없다

**★ 죽은 인터페이스가 경로를 가로챈다 — 진단을 두 번 헛되게 했다.**

```
10.0.0.0/24 dev enp1s0 ... metric 101 linkdown      <- 캐리어가 없는데 남아 있다
/proc/sys/net/ipv4/conf/all/ignore_routes_with_linkdown = 0
```

`0` 이면 **커널이 캐리어 없는 인터페이스로도 그냥 내보낸다.** 그래서 새 포트에
주소를 붙이고 ping 해도 죽은 `enp1s0` 으로 나갔다. 증거는 NIC 카운터였다 —
`enp3s0f1` 의 `tx_broadcast` 가 **0** 이라 ARP 가 한 번도 안 나갔고, 이웃표에는
`10.0.0.10 dev enp1s0 FAILED` 가 있었다. **옛 프로파일을 내리기 전에는 어떤
테스트도 의미가 없다.**

**★ 상대가 살아 있는지 알아내는 순서 — 이 셋이 값싸고 확실하다.**

```
1  ethtool -S <iface> 의 rx_multicast / rx_broadcast
      조용한 점대점 링크에서 tcpdump 는 몇 분을 봐도 0 이다. 카운터는 부팅 이후
      누적이라 '한 번이라도 왔는가'를 알려준다 (실측 : 8 프레임 586 바이트)
2  ping -6 ff02::1%<iface>   ->   ip -6 neigh show dev <iface>
      IPv4 주소 설정과 무관하게 이웃을 찾는다. 상대 링크로컬과 MAC 이 나온다
3  nmap -6 -Pn -sT --reason  ->  filtered(admin-prohibited) / closed(refused) 구분
      '방화벽이 막는다' 와 '데몬이 없다' 가 갈린다
```

**★ `bash` 의 `/dev/tcp` 는 스코프 붙은 IPv6 주소(`%iface`)를 못 다룬다.**
`부적절한 인수` 로 즉시 실패하는데, 그걸 '포트 닫힘'으로 읽으면 정반대 결론이
난다. 한 번 그렇게 냈다 뒤집었다. IPv6 포트 검사는 `nmap -6` 으로 할 것.

**실측 — 옛 값과 나란히**

| 측정 | 옛 100 Mb | 새 10G | 배수 |
|---|---|---|---|
| `/scratch` 읽기 | — | **838 MB/s** | — |
| `/scratch` 쓰기 (버퍼드 bs=8M) | 7.7 MB/s | **534 MB/s** | **69** |
| `/scratch` 쓰기 (버퍼드 bs=1M) | | 444 MB/s | 58 |
| `/scratch` 쓰기 (`oflag=direct`) | | 62.8 MB/s | ← 처리량이 아니다 |
| RTT | 10.6 ms | **0.31 ms** | 34 |
| (참고) 로컬 `/Data_ssd` 쓰기 | | 2.0 GB/s | |

**★ `oflag=direct` 로 NFS 쓰기를 재지 말 것.** 1 MB 마다 서버 커밋을 기다리는
**왕복 지연 측정**이라 언제나 낮게 나온다. rsync · ROOT 파일 쓰기 · dataflow 는
전부 버퍼드라 실제 값은 444~534 MB/s 다. 처음에 62.8 을 보고 "쓰기가 병목"이라고
읽을 뻔했다.

읽기 838 MB/s = 6.7 Gbps 이므로 **병목은 이제 네트워크가 아니라 서버 스토리지**다.
전송 4.4 GB 동안 `rx_errors`/`tx_errors`/`rx_dropped` 전부 0. MTU 는 1500 그대로다
(jumbo 는 아직 시도하지 않았다 — 양쪽 끝이 같아야 한다).

#### 11.116 fstab 두 가지 — 잘못된 주소, 그리고 `nofail`

작업 도중 fstab 이 **`10.0.0.11:/data`** 로 바뀌어 있었다. 그건 **이 PC 자신**이고
이 PC 의 `/etc/exports` 는 비어 있으므로(§11.100) 영원히 마운트되지 않는다.
`10.0.0.10` 으로 되돌렸다. **저장소 서버가 `.10`, 이 PC 가 `.11` 이다.**

그리고 §11.113 이 남긴 숙제를 함께 처리했다.

```
10.0.0.10:/data  /scratch  nfs  defaults,nofail,x-systemd.mount-timeout=30  0 0
```

`nofail` 이 없어서 이번 부팅에 `/scratch` 가 안 올라온 채 늘어졌다. 백업은
`/etc/fstab.bak-<날짜>`.

#### 11.117 ★ 이 수치가 뒤집는 판단들 — 다시 재야 한다

| 자리 | 옛 결론 | 왜 다시 재야 하나 |
|---|---|---|
| §11.63 | "3단계는 **대조가 전송보다 비싸다**" | 100 Mb 전제다. run 4292 348 GB 기준 전송 10h17m + 대조 28h+ 였던 것이, 산술로는 **전송 약 11분 + 대조 약 7분**이 된다 |
| §6 백로그 | "3단계가 12시간이라 `--drop-merged` 가 유일한 단축 수단" | 그 이유가 사라진다 |
| §5.8 · §11.32 | 후처리가 `/scratch` 에서 13배 느리다 (서브런당 14.58초 대 1.11초) | 링크가 100배가 됐으니 다시 재야 한다 |
| §11.5 | `find -printf` 가 `/scratch` 에서 못 쓸 만큼 느리다 | RTT 가 34배 줄었다. 여전히 `ls -lU` 가 낫겠지만 확인이 필요하다 |
| `backup-trickle` `--bwlimit` | 링크를 굶기지 않으려는 양보 | 대역 자체가 넉넉해졌다. 양보 논리는 유효하되 값은 재검토 |

**★ 위는 전부 산술이지 실측이 아니다.** 실제 dataflow 3단계가 도는 것을 보고
채워야 한다. 지금은 `/data/RAW` 가 비어 있어 볼 기회가 없다.

#### 11.118 저장소 서버에 ssh 가 뚫렸다 — 포트는 22 가 아니라 **7777**

§11.101 이 "그 서버에는 ssh 도 붙지 않는다(`No route to host`)"고 적어 둔 자리다.
**원인이 확정됐다** — `No route to host` 는 방화벽이 ICMP `admin-prohibited` 로
명시적으로 거부할 때 리눅스가 내는 말이다. 배선도 주소도 아니었다.

사용자가 서버 쪽 방화벽을 열고 계정을 만들어 접속이 됐다.

```
호스트     nfs-server   Rocky 9.6 (5.14.0-570.18.1)
/data      /dev/sda1    140 T   114 T 사용   19 T 여유      <- 단일 블록 장치
ssh        10.0.0.10 : 7777   (22 는 닫혀 있다)
별칭       ~/.ssh/config 에 `Host store nfs-server` 추가.  ssh store
키         id_rsa 를 ssh-copy-id 로 넣었다 (무암호 접속)
```

**이로써 §11.101 의 `/scratch/LOG` XFS 점검을 원격에서 할 수 있게 됐다.**
다만 `xfs_repair` 는 마운트를 풀어야 하므로(무수정 `-n` 조차 그렇다) 계획된
정비 시간이 필요하다. **114 TB 에 완전한 백업이 없다는 점**(백업 안 된 옛 런
237개, §11.61)을 먼저 저울질할 것. 급하지도 않다 — §11.103 이후 결손이 0 이다.

#### 11.119 ★★ TCB 보드 장애 — `usbreset` 으로 안 풀린다. 전원 재투입만이 답이었다

재기동하니 **5회 연속 부팅 실패**로 감시자가 포기했다. §11.49 와 같은 계열이나
이번엔 FADC 가 아니라 **TCB** 다.

```
TCB_0043xx.log
  CupGeneralTCB::Open: nkusb_open_device: super speed device opened   <- 보드는 열린다
  CupGeneralTCB::Config: module configuration start
  [ERROR] USB3TCBWrite: write error:LIBUSB_ERROR_TIMEOUT [sid=0]      x 21
  [ERROR] USB3TCBRead:  write error:LIBUSB_ERROR_TIMEOUT [sid=0]      x 22
```

`lsusb` 에는 보드 셋 다 정상 열거된다. `dmesg` 에 disconnect 도 없다.
**태운 런 번호 : 4308 ~ 4312.**

**시도한 순서와 결과 — 이 표가 이 절의 요점이다.**

| 시도 | 결과 |
|---|---|
| `src/usbreset` | **효과 없음.** USB 링크만 다시 맺는다 |
| 그 뒤 확인 런 | 증상이 *바뀌었다* — `CupGeneralTCB::Config: no module linked`. 리셋 전에는 `CheckLinkStatus: TCB[mid=0] found @ 10,13,14,15,26` 으로 모듈을 보고 있었다 |
| `src/NOTICE_CODE_RUN.sh` | **7분간 물림.** 출력 한 줄 없이 매달려 강제 종료 |
| **보드 전원 재투입** | **이것이 풀었다.** device 8·9·10 으로 완전 재열거 |
| 그 뒤 확인 런 | USB 오류 0건. 그런데 **23,527 Hz** (정상의 23배) |
| `src/NOTICE_CODE_RUN.sh` | **7초에 rc=0.** pedestal 3693~3721 정상 |
| `src/usbreset` | 마무리 |
| 확인 런 | **962.3 Hz — 정상** (run 4307 이 1015.7 Hz) |

**★ `usbreset`(USBDEVFS_RESET)은 USB 링크만 다시 맺는다. 보드 안의 FPGA·펌웨어
상태는 그대로다.** 그것이 엉키면 **전원을 끊어야만** 풀린다.

**★ PC 재부팅으로는 안 된다.** NOTICE 보드는 자체 크레이트 전원을 쓰므로 PC 만
껐다 켜도 보드는 계속 켜져 있다. USB 케이블만 뽑았다 꽂는 것도 같다.
**보드 전원 자체를 내리고 10초 이상 기다렸다 올려야 한다.**

**★ 전원 재투입은 트리거 설정을 날린다.** 직후 23,527 Hz 가 그것이다. 잡음
트리거이므로 **`NOTICE_CODE_RUN.sh` 로 보드를 다시 설정해야 한다.** 전원을
내렸으면 이 단계가 선택이 아니라 필수다.

**★ 감시자 없이 `rcterm` 을 직접 돌리면 실패 시 `daq`·`tcb` 가 고아로 남는다.**
부모가 systemd 로 바뀌고 포트 3개를 계속 잡고 있어 다음 시도를 막는다. 오늘
두 번 걸렸다. **§11.50 의 복구 절차에 이 한 줄이 빠져 있었다.**

```bash
scripts/killdaq.sh -b /home/frontend/DAQ/DAQ_cup/install/bin
#   ★ 인자 없이 부르면 ONLDAQ_DIR 이 없어 "bin directory not found : '/bin'" 로 실패한다
```

**고친 복구 절차 (§11.50 을 대체한다)**

```
1  pgrep -x rcsupervisor / rcterm / daq / tcb / merger  +  ss -ltn | grep 7809
   ★ pgrep -f 를 쓰지 말 것 — 저장소 경로에 'rcterm' 이 들어 있어 자기가 잡힌다
2  scripts/killdaq.sh -b <bindir>            고아가 있으면 치운다
3  src/usbreset                              먼저 이것
4  확인 런  rcterm --no-db --run 999999 --max-runs 1 --run-length 0.05 --quiet
      합격 : exit=0, 약 1000 Hz, TCB/FADC/SADC 로그에 LIBUSB 0건
      실패하면 -> 5
5  ★ 보드 전원 재투입 (10초 이상) -> lsusb 로 셋 다 확인
6  src/NOTICE_CODE_RUN.sh                    설정 복원. rc=0 이고 pedestal 이 나와야 한다
7  src/usbreset  ->  확인 런 다시
8  감시자 재기동 (rundesc.txt 를 넘겨서) -> daq-alarm.sh --silence
```

확인 런은 **`--no-db --run 999999`** 로 돌린다. 런 카탈로그를 더럽히지 않는다
(§11.50 은 실제 런 번호를 태웠다). 끝나면 `/Data_ssd/RAW/999999` 를 지운다.

**결과 — run 4313 이 975 Hz 로 수집 중이고 `rundesc` 가 run 4307 과 바이트 일치**
한다(§11.20 대로 한 측정으로 묶인다). 공백 22:25 ~ 01:34, **3시간 9분**.

#### 11.120 ★ `usb-recover.sh` 가 이 고장을 영원히 못 잡는다 (아직 안 고쳤다)

감시자는 포기하기 전에 자동 복구를 불렀고 **`1 = not-usb`** 로 물러났다.
5초 만에 끝났다. 구멍이 둘이고 **둘 다 고쳐야** 다음에 잡는다.

```
① TCB 로그를 아예 안 본다
     scripts/usb-recover.sh:148,152 가 FADCDAQ · SADCDAQ 만 훑는다.
     TCB 는 리셋 대상 목록(BOARDS, 50행)에는 있는데 로그 검사에서 빠져 있다

② 오류 문자열이 하나도 안 겹친다
     찾는 것   LIBUSB_ERROR_IO · USB3Read: read error ·
               USB3ReadReg: read error · error in reading buffer count
     실제      USB3TCBWrite: write error:LIBUSB_ERROR_TIMEOUT
               USB3TCBRead:  write error:LIBUSB_ERROR_TIMEOUT
     함수 이름 · 동사(write/read) · libusb 코드(_TIMEOUT/_IO) 셋 다 다르다

실측 : 그 로그에 오류 43건이 있는데 진단 패턴으로 세면 0 건이다
```

§11.56 에서 이 진단을 만들 때 근거로 삼은 것은 §11.49 의 **FADC + `LIBUSB_ERROR_IO`
한 사례뿐**이었다. 그물이 그 한 사례에 맞춰져 있었다. 스크립트가 "근거 없으면
리셋하지 않는다"를 지킨 것 자체는 옳다 — **원칙이 아니라 그물이 문제다.**

**★ 그리고 진단을 통과했더라도 이번엔 못 고쳤을 것이다.** 답이 `usbreset` 이
아니라 **물리적 전원 재투입**이었기 때문이다. 자동 복구로 닫을 수 없는 고장이
있다는 것을 `usb-recover.sh` 의 실패 메시지가 사람에게 알려야 한다.

#### 11.121 ★★ 경희대 백업 링크 실측 — 10 Gb 로 올릴 값어치가 없다

사용자 질문 : "경희대 백업도 10 Gb 로 개선하면 어떻게 되나. 장점이 크면 하겠다."
**답은 아니다.** 근거는 아래 실측이고, 결론은 **병목이 이 PC 의 랜카드가 아니라
바깥 경로**라는 것이다. 측정 시각 2026-08-26 02:00 경(한산한 시간대).

**실측 — 랜카드는 13%밖에 안 쓰인다**

```
enp0s31f6            1000 Mb/s Full, 오류 0        이론 상한 125 MB/s
돌고 있는 백업        15.5 ~ 16.0 MB/s = 130 Mbps  <- 링크의 13.0%
RTT hep.khu.ac.kr    10.9 ms
경로                 1) 203.230.111.1  사이트 게이트웨이
                     2) 134.75.8.109   KREONET (KISTI 연구망)
                     3) 134.75.5.102   KREONET
                     4~ ICMP 차단
```

**★ 결정적 시험 — 스트림을 늘려도 총량이 안 는다.** 원격 `/dev/null` 로 보내
디스크를 배제하고 쟀다.

| 동시 스트림 | 총 송신 |
|---|---|
| 1 (백업만) | 15.95 MB/s = **130 Mbps** |
| 2 | 16.69 MB/s = 140 Mbps |
| 5 | 17.10 MB/s = **143 Mbps** |
| 받는 방향 | 13.74 MB/s = 115 Mbps |

**스트림을 5배로 늘려도 10% 밖에 안 는다.** 새 스트림은 돌고 있던 백업의 대역을
뺏어갈 뿐이었다. **경로가 약 145 Mbps 에서 단단히 막혀 있다.**

**TCP 상태가 이유를 말해 준다** (`ss -ti`, 84.5 GB 보낸 장기 연결)

```
cwnd 69 세그먼트 (~100 KB)   ssthresh 53   rtt 9.77 ms   cubic
재전송 76.9 MB / 84.5 GB = 0.091%
delivery_rate 73.7 Mbps      pacing_rate 98 Mbps

검산 : 69 x 1448 / 0.0098 s = 10.2 MB/s  <- 실측과 일치
```

**손실이 혼잡창을 눌러 놓고 있다.** 다만 병렬로도 안 뚫리므로 원인은 혼잡이
아니라 **어딘가의 속도 제한(policer/shaper)** 이다. 한산한 새벽 2시에 재도
같은 값이므로 시간대 혼잡도 아니다.

**혼잡 제어를 BBR 로 바꿔 볼 수도 없다** — 이 커널에 `reno cubic` 뿐이다.
있었더라도 하드 캡은 못 뚫는다. 지금 이미 상한의 90%(130/145)를 쓰고 있어
**튜닝으로 얻을 것이 사실상 없다.**

**그래서 10 Gb 로 바꾸면?**

| 무엇을 바꾸나 | 백업 1회 (RAW+PRD 221 GB) | 얻는 것 |
|---|---|---|
| 지금 | 15.7 MB/s → **3.9 시간** | — |
| **랜카드만 10 Gb 로** | 15.7 MB/s → **3.9 시간** | **0. 아무것도 없다** |
| 경로가 1 Gb 를 실제로 내주면 | 약 110 MB/s → **약 33 분** | **7배** |
| 경로까지 10 Gb | 약 600 MB/s → **약 6 분** | 그 위로 5배 더 |

**★ 랜카드를 바꾸는 것은 이미 있는 1 Gb 카드가 13%만 쓰이는 상황에서 아무 뜻이
없다.** 진짜 개선은 **바깥 경로가 지금 이미 꽂혀 있는 1 Gb 를 내주게 하는 것**이고,
그것만으로 7배다. 하드웨어를 하나도 안 사고 얻는다.

**그리고 1 Gb 면 충분하다.** 24시간 런 하나가 221 GB 인데 1 Gb 로는 33분이다 —
**하루의 2.3%.** 10 Gb 로 가면 6분이 되지만 33분도 이미 아무 문제가 없다.
**밀린 옛 런 237개**(§11.61)를 따라잡을 때만 차이가 크다 — 그건 일회성이다.

**★ 추가 실측 (같은 날) — 병목은 경로가 아니라 우리 쪽이다**

사용자가 "회선은 10 Gb 이고 중간 공유기가 떨어뜨리는 것 같다"고 해서 확인했다.
**목적지를 바꿔 재면 갈린다** — 경희대 문제라면 다른 곳은 빨라야 한다.

```
mirror.kakao.com        112 Mbps      경희대와 무관. 10 Gb 급 CDN
mirror.navercorp.com    110 Mbps      역시 무관
경희대 (받기)           115 Mbps
경희대 (보내기)         130~143 Mbps
```

**어디로 보내든 110~145 Mbps 에서 막힌다. 우리 쪽이 원인이다.**
(`ftp.kaist.ac.kr` 은 404 라 무효. URL 이 틀렸다.)

**첫 홉을 확인했다 — 공유기가 아니라 Cisco 다.**

```
203.230.111.1   MAC d4:e8:80:58:6b:7f   OUI D4-E8-80 = Cisco Systems, Inc
관리 포트(22·23·80·443·8080·8443) 전부 닫힘 — 여기서는 기종을 못 좁힌다
이 PC 는 공인 IP(203.230.111.71) 라 NAT 뒤가 아니다. 그 장비는 라우팅만 한다
게이트웨이 ICMP 응답 2.97 ms — 같은 세그먼트 치고 느리다(보통 0.1~0.5).
   다만 제어평면 ICMP 는 원래 후순위라 이것만으로 단정하지 않는다
우리 인터페이스 : 1000 Mb/s Full, 오류·충돌 0 (tx_dropped 14 뿐)
```

**Cisco 는 이 대역을 하드웨어로 처리한다.** 그러므로 145 Mbps 는 성능 한계가
아니라 **설정된 속도 제한일 가능성이 높다.** 재전송 0.091% 는 초과분을 **버리는**
policer 의 특징이다 — 큐에 쌓는 shaper 였다면 손실 없이 지연만 늘었을 것이다.

**★ 다만 후보가 둘 남았고, 여기서는 더 못 가린다.**

```
A  Cisco 에 rate-limit / QoS 정책이 걸려 있다        (수치상 가장 유력)
B  traceroute 에 안 잡히는 L2 장비가 사이에 있다     (브리지 모드 공유기·스위치)
      L2 장비는 홉으로 보이지 않으므로 ARP 로도 구분되지 않는다
```

**가르는 방법 — 같은 세그먼트의 다른 장비와 재면 된다.** 그 경로는 Cisco 를
거치지 않지만 **L2 장비는 거친다.**

```
1 Gb 가 나온다   -> Cisco 정책이 원인 (A)
145 Mbps 가 나온다 -> 사이에 L2 장비가 있다 (B)
```

같은 세그먼트에 장비 6대가 응답한다(`.2 .74 .77 .100 .145 .200`). **그러나 우리가
접속할 수 있는 곳이 하나도 없다**(22 포트가 거부 또는 시간초과). 협조해 줄 호스트가
하나 있으면 5분이면 끝난다. 없으면 **케이블을 눈으로 따라가는 편이 빠르다.**

**사이트에 물어볼 것**

```
1  203.230.111.1 (Cisco) 에 rate-limit / police / service-policy 가 걸려 있는가
2  이 PC 와 그 Cisco 사이에 다른 장비가 끼어 있는가     ★ 사용자가 의심하는 그것
3  영광 사이트의 인터넷 회선 계약 대역이 얼마인가        10 Gb 라고 들었다
4  경희대 쪽 서버의 업링크가 공유·제한되는가
```

**★ 두 번째 측정 — 값이 재현된다 (같은 날 02:20).** 사용자가 중간 장비를 빼기
전에 한 번 더 쟀다. **아직 안 뺀 상태다.**

```
1차 02:0x   5 스트림 총량 143 Mbps        백업이 RAW 를 보내던 중
2차 02:2x   5 스트림 총량 143 Mbps        백업이 PRD 로 넘어간 뒤
            kakao 114 · naver 110 · khu 받기 122
```

시간대도 다르고 백업 구간도 다른데 **상한이 정확히 같다. 혼잡이라면 흔들렸을
값이다.** 이 안정성 자체가 설정된 제한이라는 증거다.

**★ 이 PC 쪽 원인은 전부 배제했다.** 모든 목적지가 똑같이 막히길래 확인했다.

```
tc qdisc     fq_codel (기본값), class·filter 없음   -> 로컬 셰이핑 없음
TCP wmem     최대 4 MB    필요한 BDP = 1 Gb x 10.9 ms = 1.30 MB   -> 버퍼 충분
인터페이스   1000 Mb/s Full, 오류·충돌 0
```

**측정을 도구로 뺐다 — `scripts/netcheck.sh`.** 손으로 치면 매번 조건이 달라져
비교가 안 된다. 기준선이 스크립트 안에 주석으로 박혀 있다.

```bash
scripts/netcheck.sh --local-only    # 대역을 안 쓴다. 이 PC 쪽만 본다
scripts/netcheck.sh                 # 전부. ★ 대역을 실제로 쓴다
```

**판정 기준 하나만 보면 된다 — `5 스트림 총 송신`이 143 Mbps 를 넘는가.**
넘으면 그 장비가 원인이었던 것이고, 그대로면 Cisco 나 그 위쪽 정책이다.

**★ 고친 뒤에는 이 PC 의 1 Gb 카드가 다음 병목이 된다.** 그때는 **X710 의 두 번째
포트(`enp3s0f0`)가 비어 있으므로 랜카드를 사지 않아도 된다** — SFP+ 케이블만 있으면
된다. 다만 1 Gb 만 되어도 24시간 런 백업이 33분(하루의 2.3%)이라 급하지 않다.
차이가 큰 것은 **밀린 옛 런 237개**를 따라잡을 때뿐이다.

**저장소 링크(§11.115)와 성격이 정반대다.** 그쪽은 우리 쪽 카드가 100 Mb 라
바꾸니 69배가 됐다. 이쪽은 우리 쪽이 이미 1 Gb 이고 바깥이 막혔다.
**같은 '10 Gb 로 올리자'가 한쪽에서는 옳고 한쪽에서는 헛돈이다.**

#### 11.123 ★★ `/backup_hdd` rsync 이 끊기는 이유 — 이름이 바뀌는 것은 결과다

사용자 질문 : "rsync 중에 disk name 이 바뀌어 끊기는데 원인이 뭔가."
**답 : 이름이 바뀌어서 끊기는 것이 아니라, 끊겼기 때문에 이름이 바뀐다.**

**★ 이건 이 PC 가 아니라 저장소 서버(`nfs-server`, 10.0.0.10) 이야기다.**
그쪽 `/backup_hdd` 는 사람이 손으로 마운트해 쓰는 **USB 외장 디스크**이고,
우리 파이프라인(`postrun`·`dataflow`·`backup-khu`)과는 무관하다.
`ssh store` 로 붙어 실측했다 (§11.118 덕에 가능해졌다).

**증상**

```
rsync: [generator] recv_generator: failed to stat ".../MERGED_002442.root.08467": Input/output error (5)
rsync: [receiver]  mkstemp ".../.MERGED_002442.root.08026.c5mH6K" failed: Input/output error (5)
143,437,671,969  53%  118.00MB/s   ->  rsync error ... (code 23)

df -h        /dev/sdc1 -> /backup_hdd        마운트돼 있다고 나온다
ls /dev/sd*  sda sda1 sdb sdb1               ★ sdc 가 존재하지 않는다
```

**원인 — dmesg 가 순서대로 담고 있다**

```
16:30:24  Buffer I/O error on dev sdc1 ... lost async page write
16:30:24  Aborting journal on device sdc1-8
16:30:29  device offline error, dev sdc, sector 2048 op WRITE     <- ★ 장치가 사라졌다
16:30:29  EXT4-fs (sdc1): I/O error while writing superblock
16:30:29  EXT4-fs (sdc1): Remounting filesystem read-only
16:30:29  usb 2-2: new SuperSpeed USB device number 6             <- 같은 디스크가 재열거
16:30:30  sd 17:0:0:0: [sdb] Attached SCSI disk                   <- 이번엔 sdb 로 붙었다
16:31:56  EXT4-fs (sdb1): recovery complete                       <- 사람이 재마운트
```

**양쪽 UUID 가 `ad07fc77-ca3d-4763-afcb-8ee541213a34` 로 같다** — 같은 디스크다.

```
인클로저   JMicron JMS551 USB-SATA 브리지 (152d:0551)
디스크     Seagate ST2000DM008  2 TB (3.5인치)
```

**★ 인과의 방향이 중요하다.**

```
USB 인클로저가 쓰기 도중 버스에서 떨어진다
   -> ext4 저널 abort -> 파일시스템 강제 read-only -> 모든 작업이 EIO
   -> rsync 사망
   -> 그 디스크가 다시 붙으며 '다음 빈 이름'을 받는다 (sdc -> sdb)
```

`/dev/sdX` 는 **발견 순서로 붙는 이름**이지 디스크에 새겨진 것이 아니다.
**이름 변경은 장치가 한 번 사라졌다는 흔적**이다. 그래서 UUID 로 바꾸는 것만으로는
끊김이 멎지 않는다 — 그건 '엉뚱한 디스크를 잡는 것'만 막는다.

**브리지 상태가 좋지 않다는 신호도 같이 나온다.**

```
sd 17:0:0:0: [sdb] Sector size 0 reported, assuming 512
sd 17:0:0:0: [sdb] 0-byte physical blocks
sd 17:0:0:0: [sdb] No Caching mode page found
```

**피해 — 확인했다. 잃은 것은 없다**

```
0 바이트 파일     138 개      원본은 지워졌는데 목적지가 비었다
40MB 미만         139 개      정상은 약 80 MB
남은 임시 조각      8 개      .MERGED_002442.root.*.XXXXXX
```

`--remove-source-files` 를 썼기 때문에 생긴 모양이다. **그런데 원본 RAW 가 온전하다.**

```
/data/RAW/002442   FADC 8546 / SADC 8549 / PRD 8548
```

**`Merged` 는 RAW 에서 다시 만들 수 있는 중간 산출물**이다 — 경희대 백업에서
일부러 빼는 것도 같은 이유다(§11.14). 138개 전부 재생성 가능하므로 **영구 손실은
없다.** 운이 좋았던 것이지 절차가 안전했던 것은 아니다.

**★ 문제가 셋이다. 서로 다르니 따로 고쳐야 한다**

| # | 무엇 | 성격 |
|---|---|---|
| A | USB 인클로저가 부하 중에 떨어진다 | **근본 원인.** 하드웨어 |
| B | 디스크가 99% 찼다 (1.8T 중 27G) | 남은 443개 x 80MB = 약 35 GB. **어차피 못 끝난다** |
| C | `--remove-source-files` 로 대조 없이 지웠다 | 절차. §8 위반 |

**조치 순서**

```
1  umount /backup_hdd && e2fsck -f -y /dev/sdb1
     ★ 'recovery complete' 는 저널 재생일 뿐 검사가 아니다.
       저널이 abort 된 뒤에는 전체 검사를 해야 한다
2  find /backup_hdd/.../Merged -maxdepth 1 -name 'MERGED_*' -size 0 -delete
   rm -f /backup_hdd/.../Merged/.MERGED_*
     안 지우면 다음 rsync 이 '이미 있다'고 건너뛴다
3  용량을 해결한다 (더 큰 디스크 또는 분할)
4  UUID 로 마운트한다
     UUID=ad07fc77-ca3d-4763-afcb-8ee541213a34 /backup_hdd ext4 defaults,noauto,nofail 0 0
5  --remove-source-files 를 쓰지 않는다. §8 대로 보내고 -> 대조하고 -> 지운다
     rsync -a --partial-dir=.rsync-partial <원본>/ /backup_hdd/<대상>/
     rsync -c -n -i <원본>/ /backup_hdd/<대상>/      '>f' 줄이 0 이어야 한다
```

**A(떨어지는 것) 를 잡으려면 볼 것**

```
1  3.5인치라 12V 외부 전원이 필요하다. 어댑터 용량이 충분한가
   2베이 독이면 둘이 나눠 쓴다 — 부하가 걸릴 때 모자라기 쉽다
2  USB 케이블을 짧고 좋은 것으로. 허브를 거치지 말고 뒷면 포트에 직결
3  브리지 칩 발열 — 117 MB/s 로 20분 연속 쓰면 뜨거워진다
4  smartctl -d sat -a /dev/sdb
     UDMA_CRC_Error_Count 가 는다  -> 케이블·브리지
     Reallocated / Pending 이 있다 -> 디스크 자체
```

**다음에 같은 증상이 나면 이 한 줄이면 갈린다**

```bash
ssh store 'dmesg -T | grep -iE "device offline|USB disconnect|Aborting journal|Attached SCSI disk|reset" | tail -20'
```

`device offline` + 곧이어 `Attached SCSI disk` 가 보이면 **또 떨어진 것**이다.

