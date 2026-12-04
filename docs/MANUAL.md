# rcterm / rcsupervisor 상세 매뉴얼

대상 환경 : Rocky Linux 9.8 / GCC 11.5.0 / CMake 3.31.8 / CERN ROOT / 단일 PC

---

## 1. 이 프로그램이 하는 일

`DAQ_cup/DAQRC/rc.py` 는 하드웨어를 직접 제어하지 않는다. 실제 제어는
`CUPDAQ` 가 빌드한 실행파일(`tcb`, `daq`, `merger`)가 담당하고,
`rc.py` 는 다음 3가지만 한다.

| 역할 | 방식 |
|---|---|
| Boot | config 의 `SERVER` 라인을 읽어 `executedaq.sh` 를 노드별로 실행 |
| Control | TCB 소켓(기본 `localhost:7809`)에 32바이트 명령 전송 |
| Monitor | 각 DAQ 소켓에 `QUERYRUNINFO` / `QUERYTRGINFO` 를 보내 통계 수집 |

그러므로 `rcterm` 은 **네트워키 프로토콜 클라이언트 + 상태기계 + 화면 출력**만
재구현한 것이고, 하드웨어 드라이버를 다시 쓴 것이 아니다. `CUPDAQ`
라이밌러리에 전혀 링크하지 않는다.

### 검증된 프로토콜 (`onlconsts.py` / `onlutils.py` 실측)

메시지는 **32바이트 = little-endian 8바이트 unsigned 4개**.

```
[m1: 0..7][m2: 8..15][m3: 16..23][m4: 24..31]
```

| 명령 | 값 | 설명 |
|---|---|---|
| `kCONFIGRUN` | 1 | 하드웨어 config 적용 |
| `kSTARTRUN` | 2 | 수집 시작 |
| `kENDRUN` | 3 | 런 종료 |
| `kEXIT` | 4 | 프로세스 종료 |
| `kQUERYDAQSTATUS` | 10 | 상태 반환 |
| `kQUERYRUNINFO` | 12 | m2=subrun, m3=start, m4=end |
| `kQUERYTRGINFO` | 14 | m1=이벤트 수, m2=경과시간[ns] |
| `kQUERYMONITOR` | 21 | 모니터 가능 여부 |

**상태는 정수가 아니라 비트마스크다.** `status & (1 << state)`.
Down=0, Booted=1, Configured=2, Running=3, RunEnded=4, ProcEnded=5,
Warning=6, **Error=7**.

---

## 2. 원본 대별 수정 내역

새 프로그램은 원본 `rc.py` / `rcterm.py` 의 다음 문제를 사전에 회피하거나
고친 것이다.

| 원본 문제 | 새 프로그램 |
|---|---|
| `rcterm.py` 가 없는 `onlutils.send_message()` 를 5회 호출 → `AttributeError` | 처음부터 다시 작성 |
| `rcterm.py` 가 `executenulldaq.sh`(테스트용) 를 호출, split time 미전달 | `executedaq.sh` + `-p` 전달 |
| `rc.py` : `SplitTimeConfig.setText(int)` → `TypeError` | 해당 없음 (GUI 없음) |
| `rc.py` : 정렬키가 name 이 아니라 `dopt` 문자열 → AADC 사용시 TCB 가 마지막이 아님 | `MERGER → ADC → TCB` 를 mode 로 명시 강제 |
| `rc.py` : `name[0].lower()` 로 ADC 종류 판정 → `MERGER` 를 `-m`(MADC) 로 오인 | `FADC/SADC/...` 부분문자열 판정 → `FADCMERGER`/`SADCMERGER` 정확 분리 |
| 주석 `[s] -> [m]` 과 코드(`*60`, 분→초) 모슴 | 분 입력 → 초 변환을 명시 |
| PyQt5 / pydblite 의존 | 제거 (sqlite3 CLI 로 대진) |
| `$RAWDATA_DIR/LOG` 이 없으면 DAQ 가 조용히 죽음 | 부팅 전 `mkdir -p` |

---

## 3. 설치된 파일 이름 통보

`install/bin/` 에 들어있는 것은 `daqfadc` 가 아니다. 실제로는

```
daq  merger  tcb  stddaq  nulldaq  nullmerger  nulltcb  usbreset
executedaq.sh  executenulldaq.sh
```

이고, `executedaq.sh` 가 `-d/-m/-t` 를 `daq/merger/tcb` 로 맵핑한다.

```bash
-d) EXE="daq"    ;;
-m) EXE="merger" ;;
-t) EXE="tcb"    ;;
...
${ONLDAQ_DIR}/bin/$EXE $DAQOPT > ${RAWDATA_DIR}/LOG/${DAQNAME}_${RUNNUMSTR}.log 2>&1 &
```

이 리다이렉트 대상 때문에 `$RAWDATA_DIR/LOG` 가 반드시 있어야 한다.

### `-p` (split time) 지원 여부

`CUPDAQ/DAQ/DAQ/daqopt.hh` 에 이미 정의되어 있다.

```cpp
{"splitting-time", required_argument, nullptr, 'p'},
const char * const short_options = "c:o:d:n:t:r:p:q:v:fgmishx";
int sptime;
void init() { ... sptime = 60 * 60; }     // 기본 3600초
```

그리고 `CUPDAQ/DAQ/test/tcb.cc` 에서

```cpp
DAQ->SetOutputSplitTime(option.sptime);
```

으로 사용된다. 즉 `-p` 는 지원되며, `rcterm --split-time <분>` 이
`-p <초>` 로 변환되어 TCB 에 전달된다.

> 만야 설치된 바이러리가 구버전이라 `-p` 를 모른다면 `--no-tcb-split` 을
> 사용하십시오. 그러면 `-p` 를 붙이지 않고 TCB 내장 기본값(3600초)을 사용합니다.

---

## 4. 런 카탈로그 DB 연동

`create_runcatalog_db.py` 스키마 :

```sql
CREATE TABLE runcatalog (
  runnum  INTEGER PRIMARY KEY AUTOINCREMENT,   -- rowid 별칭 = run number
  runtype TEXT, rundesc TEXT, shift TEXT, config TEXT,
  stime   TEXT, etime   TEXT,
  onlbit  INTEGER, offbit INTEGER, runlog TEXT
  -- nfadc/tfadc, nsadc/tsadc, niadc/tiadc 는 생성 시 옵션(-f/-s/-i)으로만 추가된다
);
```

`runnum` 이 `INTEGER PRIMARY KEY` → **rowid 별칭**이므로
`INSERT` 후 `SELECT last_insert_rowid()` 를 하면 pydblite 의 `table.insert()`
반환값과 정확하게 동일한 run number 를 얻는다. 즉 스키마 호환이 보장된다.

`nfadc` 등은 DB 생성 옵션에 따라 없을 수 있어서, `PRAGMA table_info` 로
컬럼 존재를 먼지 확인한 뒤에만 UPDATE 한다.

카탈로그 조회 :

```bash
sqlite3 -header -column /Data/runcatalog.db \
  "SELECT runnum,shift,runtype,stime,etime,onlbit FROM runcatalog
   ORDER BY runnum DESC LIMIT 10;"
```

---

## 5. heartbeat 파일 포맷

`rcterm --heartbeat FILE` 가 매 갱신마다 쓰는 key=value 파일이다.
tmp 에 쓴 뒤 `rename()` 하므로 부분적으로 읽힐 일이 없다.

```
time=1786554086          # epoch. 이 값이 오래되면 rcterm 이 멈춘 것
pid=12345                # 이 파일을 쓴 rcterm 프로세스의 PID
phase=running            # booting|booted|configured|running|ending|ended|error|failed|notrunning
run=123
subrun=45
state=Running
statebit=3
error=0
status=8
daqtime=1234.5
totev=98765              # 전역 이벤트 합 → stall 감지용
ndaq=2
daq0=FADCDAQ n=98700 sr=321.4 ar=320.6
daq1=SADCDAQ n=65 sr=4.6 ar=4.6
```

이 파일은 감시자 전용이 아니다. 샤/파이섬으로도 그대로 파싱해서 사용할 수 있다.

```bash
# 현재 rate 한 줄로 보기
awk -F= '/^daq[0-9]+=/{print $2}' /Data/LOG/rcterm.hb
```

---

## 6. 감시자의 진단 기준

`rcsupervisor` 는 `--check-period`(기본 600초) 마다 아래를 살핀다.
쉽게 말해 **단으로 감지하고 단으로 복구한다.**

| # | 점검 | 이상 판정 |
|---|---|---|
| 1 | heartbeat 가 읽힐지 / `time=` 가 새로운가 | `--stale-limit`(300s) 초과 → rcterm 멈춤 |
| 2 | `error=` 바이트 | 1 → DAQ 에러 |
| 3 | `phase=running` 인데 `state` 가 Running 이 아님 | 이상 |
| 4 | TCB 소켓에 직접 `QUERYDAQSTATUS` | 연결 실패 / 무은답 / ERROR 바이트 / 미가동 |
| 5 | `totev` 가 증가하는가 | `--stall-grace`(1800s) 동안 정지 → 이상 |

기동 구간(`--boot-grace`, 기본 300초)은 3~5를 유예한다.

### 이상 시 복구 순서

```
1) rcterm PID 에만 SIGTERM        → ENDRUN→EXIT, DB 기록하고 정상 종료 시도
2) --grace (180s) 안에 안 끝나면  → 프로세스 그룹에 SIGKILL
3) 옛 daq·tcb·merger 가 스스로 끝나길 기다린다 (죽이지 않는다, 2026-12-04)
      런이 부팅 유예(--boot-grace)를 넘겨 돌았으면 --settle-max (300s) 까지, 부팅 실패면 15s 까지
4) pkill -f "<bindir>/{tcb,merger,daq}"  → 그래도 남은 DAQ 정리
5) --settle (10s) 대기
6) --backoff (30s) 대기 후 새 run 번호로 재시작
```

**정상 로테이션에서도** 다음 런을 띄우기 전에 `<bindir>` 아래 실행 파일(`daq`·`tcb`·`merger`,
`/proc/<pid>/exe` 로 가린다)로 뜬 프로세스가 사라지길 `--settle-max` 초까지 기다린다. 상한을 넘으면
`WARN ... still alive ... going on` 을 적고 띄운다(실패하면 위 복구 경로). 야외처럼 DAQ 가 곧바로 닫히면
추가 지연은 0 초다. 2026-12-04 06:51 에는 이 기다림이 없어 run 4470 의 SADCDAQ 가 아직 7815 를 쥔 채
run 4471 이 'socket bind failed' 로 죽었고, 복구 경로의 pkill 이 마지막 SADC 파일을 좀비로 만들었다
(꼬리 1,115 사건, 런 번호 하나 낭비). 감시자 로그의 `waiting for previous DAQ processes` · `exited after N s`
줄로 확인한다. `--bindir` 이 비어 있으면(ONLDAQ_DIR 도 없으면) 기다리지 않는다.
감시자를 막 다시 띄웠을 때(사람이 TERM 하고 곧바로 기동)도 첫 런 전에 같은 기다림을 둔다 (`startup`).

**중요 : SIGTERM 은 그룹이 아니라 rcterm 단일 PID 에만 보낸다.**
그룹에 보내면 `daq/tcb/merger` 가 쓰기 도중에 죽어 마지막 파일이 상한다.

`--max-consec-fail`(기본 5) 번 연속 실패하면 자동 복구(`--recover-cmd`)를 부르고,
그래도 안 되면 **감시자는 끝나지 않고 대기-재시도(standby) 모드로 남는다** (2026-11-05).
옛 동작(종료)이 필요하면 `--no-standby`.

### 자율 복구 (2026-11-05)

사람 손 없이 돌기 위해 넣었다. 판단 근거는 언제나 **DAQ 로그 파일 grep 과 heartbeat** 뿐이다
(RunControl 을 링크하지 않는다는 원칙 그대로).

| # | 무엇 | 언제 | 하는 일 |
|---|---|---|---|
| S-1 | 설정 오류 | rcterm 이 스스로 `exit 1` | 재시작하지 않는다. `fatal`('config error, restart pointless') 1 회 → standby(config). 주기마다 같은 인자로 `rcterm --dry-run`, 통과하면 재개 |
| S-2 | USB 서명 | 실패한 런의 `TCB/FADCDAQ/SADCDAQ_<run6>.log` 에 `LIBUSB_ERROR_` · `open falied` · `Fail to align` · `USB3TCB…error` | 한도를 기다리지 않고 **그 자리에서** `--recover-cmd`. 한 실패 연쇄에 한 번 (`--no-early-recover` 로 끈다) |
| S-3 | DRAM 정렬 | `--boot-grace` 가 지난 뒤 처음 `phase=running` 을 볼 때 | TCB 로그의 `is aligned` == `--dram-lines`(8) 이고 `Fail to align` 0 인가. 아니면 런 정상 마감 → recover → 재개 |
| S-4 | 계수율 상한 | `--rate-poll`(30 s) 마다 heartbeat `daqN= … sr=` 의 최댓값 | `--max-rate`(30000) 이상이 `--rate-consec`(3) 번 연속이면 런 정상 마감 → `rate_high` 알림 → 마감 로그에 TIMEOUT/OVERFLOW 가 있으면 recover 1 회 → `--rate-cooldown`(600 s) 뒤 재기동. `--rate-window`(7200 s) 안에 `--rate-stop-limit`(3) 번이면 standby(rate). 대기에서 재개한 확인 런은 다시 폭주하면 첫 마감에서 바로 대기로 |
| S-5 | 대기-재시도 | S-1, 한도+복구 실패, S-4 의 3 회 | `fatal` 은 한 사건 연쇄에 1 회 (부팅·DRAM·계수율을 통과한 런이 나오면 풀린다), 이후 `--standby-retry-min`(60) 마다 재시도하고 `standby_retry` 알림. hardware : recover 0 → 재개, 1 → 확인 런 1 개. rate : 확인 런 1 개. 재개 뒤 첫 실패는 곧바로 다시 standby (런 번호를 태우지 않고, 방금 recover 를 불렀으면 또 부르지 않는다). `recovered` 는 확인 런이 부팅·DRAM 점검을 통과한 뒤에 보낸다 |

- 대기 상태는 **`<heartbeat>.sup`** 에 쓴다 — `time` · `pid=<감시자>` · `phase=standby` · `standby=<config|hardware|rate>` · `run` · `since`. 재개·종료 때 지운다. **rcterm.hb 는 건드리지 않는다** — 그 `time=` 을 갱신하면 dataflow · postrun · badrun · websummary 가 마지막 런을 수집 중으로 보고 꼬리 처리·이동을 막는다.
- **SIGUSR1** = 지금 런을 정상 마감하고 `--rate-cooldown` 뒤 재기동. S-4 의 마감 횟수에는 넣지 않는다. 알림은 보낸 쪽이 한다. cooldown 중에 온 것은 버린다.
- SIGTERM 은 언제나(대기 중에도) 정상 종료, exit 0.
- heartbeat 는 `pid=` 가 지금 자식 rcterm 과 같고, 기동 뒤에 쓰였고, `--stale-limit` 보다 새로울 때만 믿는다. 못 믿는 회차는 계수율 '연속' 을 끊는다.
- 로그는 `--daq-logdir`(/Data_ssd/LOG) → `--daq-logdir-old`(/scratch/DAQ_LOG/RAW_log) 순으로 찾는다.
- 종료코드 : 0 정상 / 1 옵션 오류 (또는 `--no-standby` 에서 설정 오류) / 2 `--no-standby` 에서 포기.

---

## 7. 런 로테이션의 dead time

프로토콜에 "실행 중 run number 변경" 명령이 없다. run number 는
`executedaq.sh -r <run>` 으로 프로세스 기동 시점에 고정된다. 즉
런 번호를 바꾸려면 프로세스를 내렸다 올려야 한다.

```
[run N 수집 24h] → ENDRUN → EXIT → cleanup → boot → CONFIG → START → [run N+1]
                    └────── dead time (보통 10~40초) ──────┘
```

감시자 로그에 매 사이클마다 기록된다.

```
2026-08-13 09:00:12 [SUP] cycle 2 finished : exit=code 0  (rotation)
```

dead time 을 0 으로 해야 한다면 런을 나누지 않고 서브런만 사용해야 한다.

```bash
# 런 1개, 1분마다 서브런으로 분할 → dead time 없지만 카탈로그는 1행
rcterm --params config/rcterm.params --max-runs 1 --run-length 8760 --split-time 1
```

| 방식 | dead time | 카탈로그 | 권장 상황 |
|---|---|---|---|
| 24h 로테이션 (기본) | 사이클당 10~40s | 하루 1행 | 일반 운용 |
| 서브런만 | 0 | 1행에 누적 | dead time 을 절대 못 만드는 경우 |

---

## 7.5 `--params` 는 위치 기반이다

`--params` 파일의 내용은 **인자 배열에서 `--params` 가 있던 그 자리에 그대로
펼쳐진다.** 따라서 **뒤에 오는 것이 이긴다.**

```bash
rcterm --shift A --params f.params      # f.params 의 shift 가 이긴다
rcterm --params f.params --shift A      # 커맨드라인의 --shift A 가 이긴다
```

**`--params` 는 항상 맨 앞에 둘 것.** `rcsupervisor` 도 이 규칙에 의존해서
params 파일 뒤에 자기 설정을 덧붙인다.

```
rcterm --params <file> --max-runs 1 --run-length 24.016667 --quiet --heartbeat <hb>
       └ 사용자 설정 ┘ └──────── 감시자가 덮어쓰는 로테이션 설정 ────────┘
```

그래서 `rcterm.params` 안의 `max-runs` / `run-length` 는 감시자가 관리할 때
무시된다. 반대로 `heartbeat` 경로는 두 params 파일에서 **반드시 같아야** 한다.
다르면 감시자가 영원히 stale 로 판정해 무한 재시작한다.

---

## 8. 문제 해결

| 증상 | 원인 / 조치 |
|---|---|
| `a DAQ is already listening on ...:7809` | 이전 런의 `daq/tcb/merger` 가 살아있다. 새 tcb 가 포트를 잡지 못하고 rcterm 이 옛 런에 붙는 것을 막은 것. `scripts/killdaq.sh` 로 정리 후 재시작 |
| `not found or not executable : .../executedaq.sh` | `--onldaqdir` / `--bindir` 확인. `install/bin/` 직하여야 함 |
| `cannot connect to TCB` | 대부분 부팅 실패. `$RAWDATA_DIR/LOG/TCB_*.log` 확인. `--boot-timeout 180` 으로 늘려보기 |
| `no SERVER line found` | config 의 `SERVER` 라인에 `#` 이 들어있으면 rc.py 와 동일하게 생략된다. 라인 끝 주석도 안 된다 |
| `cannot determine ADC type from name` | ADC 이름에 `FADC`/`SADC` 등이 포함되어야 함 |
| `merger has no ADC kind in its name` | `MERGER` → `FADCMERGER` / `SADCMERGER` 로 이름 변경, 또는 `--merger-type` |
| `two mergers of the same kind` | 같은 종류 merger 가 2개. config 정리 필요 |
| `duplicated endpoint` | 같은 ip:port 를 다른 노드가 쓰고 있다 |
| `[WARN] port 22 is the SSH port` | config 의 merger 포트가 22 로 되어있다. 실사용하려면 고칠 것 |
| `table 'runcatalog' not found` | `create_runcatalog_db.py` 로 만든 DB 가 아님. 또는 `--no-db --run N` |
| `sqlite3 not found` | `sudo dnf install -y sqlite` |
| `timeout waiting for Configured` | 하드웨어 config 값 문제. DAQ 로그 확인 |
| 화면이 깨짐 / 리다이렉트 시 지더부 | `--quiet` 사용 (감시자는 자동으로 붙인다) |
| 감시자가 계속 재시작함 | `--stall-grace` 가 짧지 않은지 확인. 지리드 런이면 `--no-stall-check` |
| 감시자가 이상을 못 잡음 | `heartbeat` 경로가 rcterm/rcsupervisor 에서 동일한지 확인 |

### 8.1 보드 크레이트 전원 재투입 — `scripts/pdu-power.sh`

`usbreset` 으로 안 풀리는 보드 고장(TCB `LIBUSB_ERROR_TIMEOUT`, FADC OVERFLOW 등)은 보드 전원을 내렸다 올려야 한다
(CLAUDE.md §11.119). 2026-11-01 부터 NETIO PDU(192.168.0.3, HV 망) 로 원격으로 한다 (§11.224).

```bash
cp config/pdu.params.example config/pdu.params && chmod 600 config/pdu.params   # 처음 한 번. pass 를 채운다
scripts/pdu-power.sh status              # 채널 상태 (읽기 전용, 수집 중이어도 된다)
scripts/pdu-power.sh --dry-run cycle     # 보낼 요청만 찍는다. HTTP 0 회
scripts/pdu-power.sh cycle               # 1 2 3 끔 -> 10 s -> 2(TCB) 켬 -> 30 s -> 1(FADC)+3(SADC) 켬, 단계마다 되읽어 확인
scripts/pdu-power.sh off 1 2 3 / on 2    # 낱개. 채널은 1~3 만
```

- 수집 중(rcsupervisor·rcterm·daq·tcb·merger 가 살아 있음)이면 on/off/cycle 을 거부한다. 감시자를 먼저 세우거나 `--force`.
- 종료코드 0 정상 · 1 사용법/설정/거부 · 2 로그인·HTTP 실패 · 3 되읽은 상태가 기대와 다름. 로그 `/Data_ssd/LOG/pdu-power.log` (비밀번호는 안 남긴다).
- ★ 전원을 올린 뒤에는 트리거 설정이 없다 : `src/NOTICE_CODE_RUN.sh` → `src/usbreset` 2 회 → 10 s 더미 런 → 확인 런 (TCB 로그 `is aligned` 8 줄, LIBUSB 0).

### 8.2 시트 로컬 원장 — `tools/sheetlog/sheet_ledger.py` (2026-11-09)

구글 시트에 쓰는 도구(`append_runs.py` · `append_backup_rows.py` · `publish_google.py` · `reactor_power_log.py`)는 먼저
**로컬 원장** `/Data_ssd/LOG/sheetledger/<탭>.tsv` 에 적고(= 등재), 망이 되면 원장의 pending 행을 시트로 민다(flush).
망 복귀 때는 `netsync.sh` 가 `--flush` 를 부른다. KHNP_daily_power 는 자기 TSV(`reactor_power.tsv`)가 원장이다.

```bash
python3 tools/sheetlog/sheet_ledger.py --status                  # 탭마다 pending/sent/foreign/removed/failed. 원장 없으면 '씨앗 필요'
python3 tools/sheetlog/sheet_ledger.py --flush [--tab X] [--dry-run]
python3 tools/sheetlog/sheet_ledger.py --drop 4460 --tab Y2026B  # pending/failed 행 하나 빼기 (sent 는 거부)
```

**★ 배포 때 씨앗 (망이 있을 때 한 번, 세 탭)** — 원장이 없으면 망이 끊겼을 때 로컬 등재가 안 된다
(`append_runs --offline` 이 `[FAIL] 원장이 비어 있고…` rc 5, sheetlog-auto 가 실패 메일 한 번). 씨앗은 시트를 읽기만 한다.

```bash
cd <저장소>
python3 tools/sheetlog/sheet_ledger.py --pull --tab Y2026B          --dry-run   # 미리보기 (원장 안 만든다)
python3 tools/sheetlog/sheet_ledger.py --pull --tab Y2026B                      # GoodRuns gid 0
python3 tools/sheetlog/sheet_ledger.py --pull --tab back_up_hdd_log             # GoodRuns gid 219954027
python3 tools/sheetlog/sheet_ledger.py --pull --tab DAQ_runsummary              # GoodRuns gid 511745186 (websummary.params 의 sheet_id/sheet_gid 와 같아야 한다)
python3 tools/sheetlog/sheet_ledger.py --status                                 # 세 탭 모두 원장이 있고 pending 0
```

sheet_id · gid 가 기본값(`TABS`)과 다르면 `--sheet-id … --gid …` 를 덧붙인다. 빈 탭은 원장을 만들지 않는다(쓰는 도구의 첫 등재가 헤더부터 쓴다).

**시트 헤더가 바뀌었을 때 (열 추가·이동·이름 변경)** — flush 와 쓰는 도구가 `원장 헤더와 시트 헤더가 다르다` 로 rc 6 을 매 회차 낸다
(메일은 같은 사유 한 번). 원장은 시트와 열 순서가 같아야 하므로 다시 씨앗을 만든다.

```bash
python3 tools/sheetlog/sheet_ledger.py --status --tab Y2026B       # pending 이 있는지 먼저 본다
D=/Data_ssd/LOG/sheetledger; cp -p $D/Y2026B.tsv $D/Y2026B.tsv.bak-$(date +%Y%m%d%H%M)
#  pending 0 이면 : 원장을 치우고 다시 씨앗
mv $D/Y2026B.tsv $D/Y2026B.tsv.old-header && python3 tools/sheetlog/sheet_ledger.py --pull --tab Y2026B
#  pending 이 있으면 : 백업 원장에서 pending 행의 키를 적어 둔 뒤 위와 같이 다시 씨앗을 만들고,
#  쓰는 도구를 다시 돌려 그 런들을 새 헤더로 등재한다 (append_runs.py --commit 는 원장의 마지막 Run 뒤만 싣는다 —
#  pending 런이 마지막 Run 뒤에 있으면 그대로 다시 실린다). 원장의 열을 손으로 옮기지 말 것.
```

---

## 9. 상태 수동 점검 명령

```bash
# 현재 DAQ 프로세스
scripts/killdaq.sh -n            # 드라이런 : 목록만 보기

# heartbeat 나이
date +%s; grep '^time=' /Data/LOG/rcterm.hb

# 감시자 로그
tail -f /Data/LOG/rcsupervisor.log

# 모니터링 TTree
root -l /Data/LOG/rcterm_mon.root
root [1] daqmon->Draw("srate[0]:ctime", "", "l")
root [2] daqnames->GetTitle()
```
