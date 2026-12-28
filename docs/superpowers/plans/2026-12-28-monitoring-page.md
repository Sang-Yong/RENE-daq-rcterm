# 수집 현황 모니터링 페이지 (DAQ board) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 하루 한 번 cron 이 PRD 에서 채널 · 판 · 종류별 율과 수집 시간 · 타겟 파형을 뽑아 그림 14 장(64~77)과 시트 탭 `DAQ_daily` 를 갱신해, 세션 없이 '수집 현황' 을 사이트에서 보게 한다.

**Architecture:** 세 묶음이 TSV 계약으로만 만난다 — A(자료 : PRD → 서브런 표 → 일별 표 · 수집 시간 · 표식 · 파형 표본) · B(그림 : 표 + 배치 표 → PNG 14 장) · C(회차 : 잠금 · 그림 교체 · 그림만 올리는 발행 · 시트 · 알림 · 감시). 율의 원천은 dqwatch 지문이 아니라 보드 전용 추출이고 dqwatch 는 읽기만 한다. 다시 만들 수 없는 표(하드로 나간 런)는 `/Data_ssd/LOG/daqboard/tables/` 에 사본을 둔다.

**Tech Stack:** bash · ROOT 6.28/04 배치(ACLiC, OpenGL 없음) · python 3.9 표준 라이브러리(`board_sheet.py` 만 gspread 를 늦게 import) · 기존 `tools/monitor/ReneTrendPlot.h` · `tools/sheetlog/sheet_ledger.py` · `scripts/watchdog-lib.sh`.

**Spec:** `docs/superpowers/specs/2026-12-28-monitoring-page-design.md` (구현자는 이 계획과 함께 읽는다. 수치의 근거는 `CLAUDE.md` §11.264 '이어서'). 이 저장소에서는 하네스 코드 갈래(묶음마다 구현 → 검토, 묶음 A · B · C 는 병렬 worktree)로 실행한다.

## Global Constraints

- 운영 디렉터리는 읽지도 고치지도 않는다. 작업 클론의 worktree 셋에서 일한다 : `board-data`(A) · `board-plots`(B) · `board-round`(C), 끝에 `board-integration`. 묶음끼리는 서로의 코드를 보지 않는다 — 아래 '공유 계약' 만 믿는다.
- `pgrep -f` · `pkill` 금지. flock 을 쥔 스크립트가 띄우는 모든 자식에 `9>&-`(알림 · 발행 · ROOT 포함). 잠금 파일은 로컬 디스크에 둔다(NFS 금지).
- cron 환경에서 돈다 : 모든 스크립트는 `( cd / && env -i PATH=/usr/bin:/bin HOME=<tmp> … )` 에서 rc 0. ROOT 환경은 `command -v root || . ${BOARD_ROOTENV:-/usr/local/bin/thisroot.sh}`. 분석 헤더(`ana-header.sh`)를 부르지 않는다.
- `/scratch` 아래 경로는 `timeout 5 ${BOARD_MOUNTPOINT:-mountpoint} -q /scratch` 가 참일 때만 연다(걸린 NFS 에서 매달리지 않게, bash · python 공통).
- `--dry-run` · `--status` 는 파일 · 디렉터리 · 잠금 · 망 · gspread import 어느 것도 건드리지 않는다.
- ROOT 를 도는 단계(추출 · 파형 · 그림)는 `scripts/memcap.sh <GB> -- nice -n 15 ionice -c2 -n7 …` 안에서. ACLiC 은 보드 자기 빌드 폴더(`<board>/build/…`)에 사본을 두고 컴파일하며 그 폴더의 `.lock` 을 쥔다(저장소 폴더 · dqwatch 폴더에 `.so` 를 만들지 않는다).
- dqwatch 의 코드(`tools/dqwatch/` · `scripts/dqwatch.sh`)와 작업 폴더(`/Data_ssd/LOG/dqwatch/`)는 읽기만. `DAQ_runsummary` 등 다른 시트 탭은 읽지도 쓰지도 않는다.
- 그림 · 표 · 시트 · 알림 본문에 메일 주소 · 계정 이름 · 호스트 이름 · 홈 경로 · 내부 망 주소 · 시트 id 를 넣지 않는다. 그림 안 글자는 ASCII 영문만(한글 · 긴 줄표는 ROOT 배치 PNG 에서 깨질 수 있다 — 고정 문구의 줄표도 `-`).
- 그림은 선형축, 설정이 다른 기간(메인 / 야외 / 동굴)을 한 축에 섞지 않는다. 파일 이름 14 개는 아래 표 그대로(드라이브 자리표시 파일이 이 이름이다).
- TSV 는 탭 구분, 숫자 칸에 `-` · 빈 칸 · `nan` 을 쓰지 않는다(`tools/monitor/README.md` §5 — `>>` 되읽기가 줄을 조용히 버린다). 목록 칸은 쉼표. 날짜는 지역시 자정(기존 `BuildDaily.C` `DayOf()` 와 같다). 쓰기는 임시 파일 + `mv`.
- 시험 : `set -u`, `T=$(mktemp -d); trap 'rm -rf "$T"' EXIT`, `export WATCHDOG_DIR="$T/watchdog" DAQ_OPS_MARK="$T/ops-mark.none" TZ=Asia/Seoul`, 도우미 `ok/bad/check`, 끝줄 `echo "통과 $PASS / 실패 $FAIL"; [ "$FAIL" -eq 0 ]`. 바깥 끝(알림 · 메일 · 시트 · 드라이브 · crontab)은 기록기로 바꾸고 **첫 실행에서 기록기가 불렸는지 기록으로 확인**한다. `--install-cron` 시험은 `HOME` 도 격리. ROOT 가 없으면 `echo "  skip (ROOT 없음)"`.
- 함정 : 한글 사이 `.`/`.*` grep 금지(`grep -F`) · `local a=$1 b="${a}"` 는 b 가 빈다 · awk 프로그램 안 주석에 따옴표 금지 · ACLiC 은 헤더만 바뀌면 다시 컴파일하지 않는다(`.C` 도 다시 복사) · `*.root` `*.log` `*.json` 은 `.gitignore` 라 픽스처 확장자로 쓰지 않는다.
- 커밋 : `feat:` · `fix:` · `docs:` · `test:` + 영문 명령형 한 줄, 끝줄 `Co-Authored-By: Claude Fable 5.2 <noreply@anthropic.com>`(구현 세션이 다른 귀속 줄을 알려 주면 그것). push · 운영 pull 은 구현자가 하지 않는다.

## Review Focus

설계 §10 의 시험 목록에 없는 것 가운데 가장 물릴 다섯(위가 더 자주). 각 줄의 시험은 괄호 안 Task 에 들어 있다.

1. **시작이 빈 수집 중 런 · 끝이 빈 비정상 런 · 자정을 걸친 런** — 수집 시간은 지금까지만 / 마지막 서브런까지만 / 날짜 둘로 나눠 센다 (Task 4 [3]).
2. **읽는 사이 아직 쓰는 중이거나 dataflow 가 옮기는 PRD** — 그 서브런은 건너뛰고 다음 회차에 다시 읽는다. 반쪽 줄을 쓰지 않는다 (Task 2 [3]).
3. **(run, sub) 중복 행** — 다시 뽑아도 한 줄. 손으로 중복이 들어간 표도 일별 값이 배가 되지 않는다 (Task 2 [2] · Task 4 [5]).
4. **사건 0 개짜리 끝 PRD(547 B · 7,415 B)와 0 바이트 파일** — 죽지 않고, 율의 분모(live)와 `n_sub` 에 들어가지 않는다 (Task 2 [4] · Task 4 [5]).
5. **`/scratch` 없음 · 걸린 NFS** — 조용히 물러나고(로그 한 줄, rc 0, 알림 · 표식 없음) 15 초 안에 끝난다 (Task 10 [4] · Task 2 [8]).

---

## 공유 계약 (세 묶음이 서로 믿는 것 전부)

**파일** — A : `scripts/memcap.sh` · `tools/monitor/{BoardExtract.C,board-extract.sh,board-wave.sh,board_tables.py}` · `tests/{memcap,board-extract,board-wave,board-tables}.test.sh` · `tests/fixtures/board-data/MakeBoardPrd.C` / B : `config/detector-layout/{index,main,cave,outdoor}.tsv` · `tools/monitor/{BoardCommon.h,BoardLayoutPlot.C,BoardTimePlots.C,BoardRatePlots.C,BoardWavePlots.C}` · `tests/board-plots.test.sh` / C : `tools/monitor/{daqboard.sh,board_sheet.py}` · 수정 `tools/monitor/publish_google.py` · `tools/sheetlog/sheet_ledger.py` · `scripts/{daq-notify.sh,chainwatch.sh}` · `config/{watchdog.list.example,notify.params.example,websummary.params.example}` · `tools/monitor/README.md` · `tests/{board-sheet,daqboard}.test.sh` + 기존 `tests/{monitor-publish,daq-notify-queue,chainwatch-watchdog}.test.sh` 에 항목.

**자료** — `<board>` = `${BOARD_OUT:-/scratch/RunSummary/board}` (시험은 `--out`). 첫 줄이 `# <이름> v1`, 둘째 줄이 `#` + 열 이름.

```
subruns/<run6>.tsv   # board-subruns v1   (run, sub) 한 줄 — 다시 뽑으면 바꿔 쓴다
   run sub t_mid live_s n n_t1 n_t2 n_t3 n_tgt_nobit nch bits ands nbdist
   t_mid = 런 시작 epoch + 60*sub + 30 (정수) · live_s %.3f · bits = 채널별 비트 수 30 개 · ands = 판 AND 수 15 개(판 n = ch 2n-2 AND ch 2n-1)
   nbdist = 켜진 비트 수 j(0~30)인 사건 수 31 개 · n_tgt_nobit = EventType 1 또는 3 이면서 비트가 하나도 안 켜진 사건 수
cfg.tsv              # board-cfg v1       run 한 줄 :  run cfgid nch mthrsm pids thr     (사본이 없으면 unknown 0 0 0 0)
daily.tsv            # board-daily v1     (date, cfgid) 한 줄 — 수집이 0 인 날은 줄이 없다
   date layout cfgid final live_s n_sub n rate r_t1 r_t2 r_t3 r_tgt_nobit bits_hz ands_hz mthrsm
   율 = Σ수 / Σlive (%.4f) · live_s %.1f · n_sub = live_s > 0 인 줄 수 · final = (오늘 - 날짜) > 3 일이면 1 (`--days 3` 이 잠정인 날을 다 덮는다)
hours.tsv            # board-hours v1     date 한 줄, 첫 날부터 오늘까지 빠짐없이 :  date hours_good hours_other first_run last_run   (%.3f, 런이 없으면 0)
marks.tsv            # board-marks v1     t_epoch kind label     (kind = period | config | field)
wf/wf_daily.tsv      # board-wf v1        (run, sub, ch) 한 줄 :  date run sub t_mid ch n_pulse tail end_start n_base base_w   (ch 0 = PMT A, 1 = PMT B. 값은 짝 개수가 0 보다 클 때만 유효)
wf/<run6>/g<sub5>.root   TH1F wf_c0 · wf_c1 (250 빈, DqExtract 출력 그대로)
config/detector-layout/index.tsv    # detector-layout index v1 :  run_first run_last layout label   (run_last 0 = 끝 없음)
config/detector-layout/<name>.tsv   # detector-layout v1 + '# schematic: 0|1' + '# source: …' :  panel type cx cy cz dx dy dz axis ch_minus ch_plus   (mm. 모르는 panel 0, 모르는 채널 -1)
```

**명령 꼴** (묶음 사이 호출은 이것뿐. 기본 경로는 환경변수로 갈아끼운다 : `RUNSUM_RAW=/Data_ssd/RAW:/data/RAW:/scratch/RAW`(앞이 이긴다) · `RUNSUM_HB=/Data/LOG/rcterm.hb` · `BOARD_DB=/Data_ssd/runcatalog.db` · `BOARD_RUNSUM=/scratch/RunSummary/run_summary.tsv` · `BOARD_CONFIG_DIRS=/Data_ssd/CONFIG:/data/CONFIG:/scratch/CONFIG` · `BOARD_LAYOUT_DIR=<repo>/config/detector-layout` · `FIELDLOG_FILE` · `BOARD_NOW`(epoch) · `BOARD_PRD_AGE=180`)

```
scripts/memcap.sh <GB> -- <명령…>
tools/monitor/board-extract.sh [--out D] (--days N | --runs A-B | --run R) [--every-min K] [--max-gb G] [--force] [--dry-run]      --days N = 지역시 날짜가 오늘 - N 일 이후(오늘 포함)
tools/monitor/board-wave.sh    [--out D] (--days N | --runs A-B | --run R --subs a,b) [--per-day 4] [--force] [--dry-run]
tools/monitor/board_tables.py  {cfg --run R | runstart --run R | hours | daily [--all] | marks} [--out D] [--layout-index F] [--now EPOCH]
root -l -b -q '<Macro>.C+("<board>","<layoutdir>","<newdir>","<YYYY-MM-DD>","<extra>")'      네 매크로 같은 꼴. 그림마다 표준출력 한 줄 : FIG<TAB><이름><TAB>ok|fail<TAB><사유>
tools/monitor/publish_google.py --params P --figures-only [--only '<glob>'] [--dry-run]
tools/monitor/board_sheet.py    --params P [--board-dir D] [--days 7] [--init] [--dry-run] [--status]
tools/monitor/daqboard.sh       [--params P] [--date YYYY-MM-DD] [--status | --dry-run | --install-cron [--force-dir]] [--no-notify]
```

**그림 14 장** (`<이름>.png`, 바꾸지 않는다) : `64_board_layout` · `65_board_hours_daily` · `66_board_hours_weekly` · `67_board_hours_cum` · `68_board_target_rate` · `69_board_target_rate_hist` · `70_board_panel_rate_A` · `71_board_panel_rate_B` · `72_board_chan_heatmap` · `73_board_wave_yday` · `74_board_wave_7d` · `75_board_wave_metrics` · `76_board_panel_rate_A_hist` · `77_board_panel_rate_B_hist`.

---

### Task 1 (A): `scripts/memcap.sh` — 메모리 상한 래퍼

**Files:** Create `scripts/memcap.sh` · Test `tests/memcap.test.sh`

**Interfaces:** Produces `memcap.sh <GB> -- <명령…>` — 종료코드는 명령의 것, 사용법 오류 2, 표준오류에 `[memcap] systemd-run scope MemoryMax=<GB>G` 또는 `[memcap] prlimit --as=<바이트> (no user manager)` 한 줄. 시험 손잡이 `MEMCAP_SYSTEMD_RUN`(systemd-run 대신 부를 것).

- [ ] **Step 1: 실패하는 시험** — 가짜 `$T/bin/systemd-run`(인자를 `$T/sd.calls` 에 적고 `--` 뒤를 exec)과 `$T/bin/no`(exit 1)를 만든다.

```bash
echo "[1] 사용자 매니저가 있으면 scope"
MEMCAP_SYSTEMD_RUN=$T/bin/systemd-run "$M" 8 -- sh -c 'exit 7' 2>"$T/e"; rc=$?
check "종료코드는 명령의 것"   '[ "$rc" = 7 ]'
check "scope 인자"             'grep -qF -- "--user --scope -q -p MemoryMax=8G -p MemorySwapMax=0 --" "$T/sd.calls"'
check "로그 한 줄"             '[ "$(grep -c "^\[memcap\] systemd-run scope MemoryMax=8G" "$T/e")" = 1 ]'
echo "[2] 매니저가 없으면 prlimit"
out=$(MEMCAP_SYSTEMD_RUN=$T/bin/no "$M" 1 -- sh -c 'ulimit -v' 2>"$T/e")
check "주소 공간 1 GiB"        '[ "$out" = 1048576 ]'
check "로그"                   'grep -qxF "[memcap] prlimit --as=1073741824 (no user manager)" "$T/e"'
MEMCAP_SYSTEMD_RUN=$T/bin/no "$M" 1 -- python3 -c 'b=bytearray(3<<30)' 2>/dev/null; check "상한을 넘으면 그 명령만 죽는다" '[ $? -ne 0 ]'
echo "[3] 사용법"
"$M" 2>/dev/null; check "인자 없음 rc 2" '[ $? = 2 ]';  "$M" 0 -- true 2>/dev/null; check "GB 0 rc 2" '[ $? = 2 ]';  "$M" 8 true 2>/dev/null; check "-- 없음 rc 2" '[ $? = 2 ]'
echo "[4] cron 환경"
( cd / && env -i PATH=/usr/bin:/bin "$M" 1 -- true 2>"$T/e" ); check "rc 0 · 로그 한 줄" '[ $? = 0 ] && [ "$(grep -c "^\[memcap\]" "$T/e")" = 1 ]'
```

- [ ] **Step 2:** `bash tests/memcap.test.sh` → FAIL (`scripts/memcap.sh` 없음).
- [ ] **Step 3: 구현.** 어느 길인지는 같은 속성으로 `-- true` 를 한 번 돌려 본 결과로 정한다. `XDG_RUNTIME_DIR` 이 비어 있고 `/run/user/$(id -u)` 가 있으면 그것으로 채운 뒤 시도한다(cron 에는 이 변수가 없다). GB 는 양의 정수.
- [ ] **Step 4:** `bash tests/memcap.test.sh` → `통과 N / 실패 0`.
- [ ] **Step 5:** `git add scripts/memcap.sh tests/memcap.test.sh && git commit -m "feat: add memcap.sh to run heavy steps under a memory cap"`

### Task 2 (A): `BoardExtract.C` + `board-extract.sh` — PRD → 서브런 표

**Files:** Create `tools/monitor/BoardExtract.C` · `tools/monitor/board-extract.sh` · `tests/fixtures/board-data/MakeBoardPrd.C` · Test `tests/board-extract.test.sh`

**Interfaces:**
- Consumes : `board_tables.py runstart --run R` → `<epoch><TAB><src>` (Task 4. 이 Task 의 시험은 DB 픽스처로 진짜를 부른다), `scripts/memcap.sh` 는 부르는 쪽이 감싼다.
- Produces : `void BoardExtract(int run, const char* prddir, const char* subfile, double t0)` — `subfile` 은 서브런 번호 한 줄에 하나. 표준출력 `R<TAB>` + 계약의 13 칸, 못 읽은 파일은 `SKIP<TAB><sub><TAB>missing|zombie|notree`. `board-extract.sh` 는 위 명령 꼴 + `--dry-run` 의 `PLAN<TAB><date><TAB><run><TAB><그날 PRD 바이트 합><TAB><k><TAB><새로 읽을 수>` 줄. 시험 손잡이 `BOARD_EXTRACT`(매크로 대신 부를 명령, 인자 `run prddir subfile t0`).

- [ ] **Step 1: 실패하는 시험.** 픽스처 생성기 `void MakeBoardPrd(const char* out, int mode, int nch = 30)` — `Event` 트리(가지 `EventType/I` `nCH_SADC/I` `S_Triggered[nCH_SADC]/I` `TCBTRGTime/D`), 사건 300 개가 10 ms 간격. mode 0 : 전부 EventType 2, 사건 i 는 판 k = i % 15 의 두 채널만 켬 / mode 1 : EventType 이 i % 4 = 0,1 → 1(비트 없음), 2 → 3, 3 → 2 이고 2 · 3 은 판 k = i % 15 / mode 2 : mode 0 과 같되 첫 사건이 되감김 1 s 전(16777216000 − 1e9 ns) / mode 3 : 사건 0 개인 트리 / mode 4 : 100 사건에서 `Write()` 한 번, 끝에서 한 번 더 → 키가 `Event;1`(100) · `Event;2`(300). 런 8001 의 시작은 DB 픽스처의 글자 stime(`date -d @1700000000 '+%F %T'`).

```bash
echo "[1] 값 (mode 1, sub 0)";  row=$(awk -F'\t' '$1==8001 && $2==0' "$O/subruns/008001.tsv")
check "머리줄"                        '[ "$(head -1 "$O/subruns/008001.tsv")" = "# board-subruns v1" ]'
check "t_mid = 시작 + 30"             '[ "$(echo "$row" | cut -f3)" = 1700000030 ]'
check "live_s 2.990"                  '[ "$(echo "$row" | cut -f4)" = 2.990 ]'
check "n n_t1 n_t2 n_t3 nobit nch"    '[ "$(echo "$row" | cut -f5-10 | tr "\t" " ")" = "300 150 75 75 150 30" ]'
check "bits 10 x 30 · ands 10 x 15"   '[ "$(echo "$row" | cut -f11 | tr , "\n" | sort -u)" = 10 ] && [ "$(echo "$row" | cut -f12 | tr , "\n" | grep -c "^10$")" = 15 ]'
check "nbdist [0]=150 [2]=150"        '[ "$(echo "$row" | cut -f13 | cut -d, -f1,3)" = "150,150" ] && [ "$(echo "$row" | cut -f13 | tr , "\n" | wc -l)" = 31 ]'
echo "[2] (run, sub) 는 한 줄"         # 같은 명령 두 번 -> cmp 같음 / --force 두 번 -> 줄 수 그대로, 값 같음
check "중복 없음"                     '[ -z "$(grep -v "^#" "$O/subruns/008001.tsv" | cut -f1,2 | sort | uniq -d)" ]'
echo "[3] 쓰는 중 · 옮겨지는 PRD"      # sub 3 을 touch(지금) -> 줄 없음, 로그 '아직 쓰는 중' / touch -d '10 minutes ago' 뒤 다시 -> 줄 생김
                                       # BOARD_EXTRACT 가짜가 'SKIP<TAB>5<TAB>missing' 만 내면 -> sub 5 줄 없음 · rc 0 / 가짜를 빼고 다시 -> 채워짐
check "반쪽 줄 없음"                  '[ -z "$(grep -v "^#" "$O/subruns/008001.tsv" | awk -F"\t" "NF!=13")" ]'
echo "[4] 빈 PRD"                      # mode 3 -> n 0 · live_s 0.000 인 줄 한 개 / 0 바이트 파일 -> 줄 없음 · rc 0 · 로그에 SKIP
echo "[5] 되감김 (mode 2)";            check "live_s 2.990" '[ "$(awk -F"\t" "\$2==6{print \$4}" "$O/subruns/008001.tsv")" = 2.990 ]'
echo "[6] cycle 둘 (mode 4)";          check "n 300 (400 아님)" '[ "$(awk -F"\t" "\$2==7{print \$5}" "$O/subruns/008001.tsv")" = 300 ]'
echo "[7] nch 18";                     # nch 칸 18, bits 30 칸 중 19~30 번째는 0, 죽지 않음
echo "[8] /scratch 가 없을 때";        # RUNSUM_RAW=/scratch/RAW:$T/raw BOARD_MOUNTPOINT=$T/bin/no -> /scratch 는 열지 않고 $T/raw 것만 읽는다, rc 0
echo "[9] 솎기";                       # --every-min 10 에 sub 0..29 -> 0,10,20 만 / --days 1 --max-gb G --dry-run 의 PLAN 줄 k = ceil(바이트 합 / (G*1e9)), 고른 것은 sub % k == 0
echo "[10] --dry-run 은 아무것도 안 쓴다 (ls -laR 의 md5 전후 같음) · cron 환경 rc 0"
```

- [ ] **Step 2:** `bash tests/board-extract.test.sh` → FAIL (매크로 · 스크립트 없음).
- [ ] **Step 3: 구현.**
  - 매크로 : 가지 넷만 켠다(`SetBranchStatus("*",0)`), `Get("Event")` 로 가장 높은 cycle 만. `live_s` = 파일 안 사건 간격의 합, `t < prev` 면 `+16777216000.0`(`tools/dqwatch/DqExtract.C` 와 같은 정의). `nbdist` 의 j = 앞 30 채널에서 켜진 수. nch 가 30 이 아니면 30 칸에 맞춰 0 으로 채우거나 자르고 `nch` 칸에 실제 값.
  - 스크립트 : 런 폴더는 `RUNSUM_RAW` 를 앞에서부터, 파일은 `<root>/<run6>/PRD/PRD_<run6>.<sub5>.root`. mtime 이 `BOARD_PRD_AGE` 초보다 새 파일은 읽지 않는다. 이미 줄이 있는 (run, sub) 는 `--force` 가 아니면 건너뛴다. **런에 줄이 하나라도 있으면 그 줄의 t0 를 다시 쓴다**(런 안에서 t0 는 하나). 솎기 : `--days` 에서만, 날짜마다 그날 닫힌 PRD 전체의 바이트 합으로 k = ceil(합 ÷ (G × 10⁹)), `sub % k == 0` 만. G 는 `--max-gb` > `config/websummary.params` 의 `board_max_gb_per_day` > 200 (12-28 실측 : 가지 셋만 읽으면 사건당 약 2 µs + 파일당 약 0.1 s — 940 MB 파일 1.7 s, 78 MB 파일 0.16 s. 200 GB 는 약 6 분(산술)이라 동굴 · 메인의 하루는 전부 읽고 야외 6.7 kHz 날(약 620 GB)만 4 개 중 1 개가 된다). `--runs` · `--run` 은 `--every-min K`(`sub % K == 0`)만 따른다.
  - 쓰기 : 런마다 `subruns/.<run6>.lock` 을 쥔 채 기존 파일을 다시 읽어 합치고(같은 (run, sub) 는 새 줄이 이긴다) sub 순으로 임시 파일 + `mv`. 소급과 일일 회차가 겹쳐도 줄을 잃지 않는다. 매크로 사본은 `<out>/build/extract/` 에서 `BoardExtract.C+`.
- [ ] **Step 4:** `bash tests/board-extract.test.sh` → `통과 N / 실패 0`.
- [ ] **Step 5:** `git add tools/monitor/BoardExtract.C tools/monitor/board-extract.sh tests/board-extract.test.sh tests/fixtures/board-data && git commit -m "feat: add board subrun extraction from PRD"`

### Task 3 (A): `board-wave.sh` — 타겟 파형 표본

**Files:** Create `tools/monitor/board-wave.sh` · Test `tests/board-wave.test.sh` (픽스처 생성기는 기존 `tests/fixtures/dqwatch/MakePrd.C` : mode 0 정상, mode 1 은 ch0 일그러짐)

**Interfaces:** Consumes `board_tables.py runstart` · `cfg`(mthrsm), `tools/dqwatch/DqExtract.C`(읽기만 — 사본을 `<out>/build/wave/` 로 복사해 컴파일). Produces `wf/wf_daily.tsv` · `wf/<run6>/g<sub5>.root`, `--dry-run` 의 `PICK<TAB><date><TAB><run><TAB><sub><TAB><HH>` 줄. 시험 손잡이 `BOARD_WAVE_EXTRACT`(인자 `run sub prddir wfdir mthrsm`, DqExtract 의 줄을 낸다).

- [ ] **Step 1: 실패하는 시험.**

```bash
echo "[1] 고르기 (ROOT 없이)"          # 런 8002 : 빈 PRD 이름 1440 개(1 시간 전 mtime), 시작 = 2026-12-01 03:00:00
check "12-01 은 179 539 899"          '[ "$(awk -F"\t" "\$1==\"PICK\" && \$2==\"2026-12-01\"{print \$4}" "$T/pick" | xargs)" = "179 539 899" ]'
check "12-02 는 1260 하나"            '[ "$(awk -F"\t" "\$1==\"PICK\" && \$2==\"2026-12-02\"{print \$4}" "$T/pick" | xargs)" = 1260 ]'
echo "[2] 가짜 추출기의 줄 -> 표"      # 가짜가 F<TAB>8001<TAB>0<TAB>0<TAB>f_tail<TAB>0.3100<TAB>500 · f_es 1.50 500 · f_base_w 1.20 2000 을 낸다 (ch 1 은 f_base_w 만)
check "ch0 줄"                        '[ "$(awk -F"\t" "\$2==8001 && \$3==0 && \$5==0" "$O/wf/wf_daily.tsv" | cut -f6-10 | tr "\t" " ")" = "500 0.3100 1.50 2000 1.20" ]'
check "ch1 은 pulse 0"                '[ "$(awk -F"\t" "\$2==8001 && \$3==0 && \$5==1{print \$6}" "$O/wf/wf_daily.tsv")" = 0 ]'
check "다시 돌려도 (run, sub, ch) 한 줄" '[ -z "$(grep -v "^#" "$O/wf/wf_daily.tsv" | cut -f2,3,5 | sort | uniq -d)" ]'
echo "[3] 진짜 매크로 (ROOT)"          # --run 8001 --subs 0,1 : sub 0 = MakePrd mode 0, sub 1 = mode 1
check "정상 ch0 꼬리 몫 0.1~0.45"     'awk -F"\t" "\$3==0 && \$5==0{exit !(\$7>0.1 && \$7<0.45 && \$6>0)}" "$O/wf/wf_daily.tsv"'      # tests/dqwatch.test.sh 가 같은 생성기로 보는 범위
check "일그러진 쪽이 0.08 넘게 크다"  '[ "$(awk -F"\t" "\$5==0{a[\$3]=\$7} END{print (a[1]-a[0]>0.08)}" "$O/wf/wf_daily.tsv")" = 1 ]'
check "파형 파일 둘"                  '[ -s "$O/wf/008001/g00000.root" ] && [ -s "$O/wf/008001/g00001.root" ]'
check "dqwatch 폴더에 새 파일 없음"   '[ -z "$(git -C "$DIR" status --porcelain tools/dqwatch)" ]'
echo "[4] 타겟 없는 날은 읽지 않는다"  # --days 모드, 서브런 표의 그날 n_t1 + n_t3 합이 0 -> PICK 줄 없음, 추출기 호출 0
```

- [ ] **Step 2:** `bash tests/board-wave.test.sh` → FAIL.
- [ ] **Step 3: 구현.** 날짜마다 지역시 00 · 06 · 12 · 18 시에 `t_mid` 가 가장 가까운 닫힌 서브런을 하나씩(그 날짜 안, 3 시간(10800 s) 안일 때만, 같은 거리면 작은 번호, 겹치면 한 번), 최대 `--per-day`. `--days` 는 서브런 표에서 그날 `n_t1 + n_t3 > 0` 일 때만, `--runs` 는 표를 보지 않는다(선원 런 4223~4234 에는 서브런 표가 없다). 호출은 `DqExtract.C+(run,sub,sub,"<prddir>",1,<mthrsm>,"<out>/wf/<run6>","",20000,0.45,50)` — 다섯째 인자는 묶음 크기라 1 이면 파일이 `g<sub5>.root` 가 된다. `F` 줄에서 ch 0 · 1 의 `f_tail`(값 → `tail`, n → `n_pulse`) · `f_es`(→ `end_start`) · `f_base_w`(값 → `base_w`, n → `n_base`)만 옮긴다. 값은 글자 그대로 옮긴다(다시 서식하지 않는다). 값이 `NA` 인 줄과 없는 지표는 개수 0 · 값 0.
- [ ] **Step 4:** `bash tests/board-wave.test.sh` → `통과 N / 실패 0`.
- [ ] **Step 5:** `git add tools/monitor/board-wave.sh tests/board-wave.test.sh && git commit -m "feat: add board waveform sampling via a private copy of the dqwatch extractor"`

### Task 4 (A): `board_tables.py` — 설정 · 런 시작 · 수집 시간 · 일별 표 · 표식

**Files:** Create `tools/monitor/board_tables.py` · Test `tests/board-tables.test.sh`

**Interfaces:** Produces 다섯 하위 명령(표준 라이브러리만, DB 는 `sqlite3` 모듈 읽기 전용) :
- `cfg --run R` → `cfgid<TAB>nch<TAB>mthrsm<TAB>pids<TAB>thr`. cfgid = `scripts/dqwatch.sh` 의 `run_cfgid()` 와 같은 값(주석 · 빈 줄 · 공백 차이를 뺀 설정 사본의 sha1 앞 8 자). pids · thr 은 `SADCT` 블록의 `PID` · `THR` 줄.
- `runstart --run R` → `<epoch><TAB>runsum|db|hb|fadc|none`. 원천 순서 : `run_summary.tsv` → `runcatalog.db` 의 stime(글자) → heartbeat(`time − daqtime`, 지금 런) → `FADC_<run6>.root.00000` mtime − 60. **`run_summary.tsv` 의 `epoch_start` 는 서브런 0 의 FADC 파일 mtime(시작 + 약 60 s, `BuildRunSummary.C`)이라 넷째 원천과 같게 60 을 뺀다.**
- `hours` → `hours.tsv` · `daily [--all]` → `daily.tsv` + `cfg.tsv` · `marks` → `marks.tsv`.

- [ ] **Step 1: 실패하는 시험.** DB 픽스처(`runcatalog(runnum, stime, etime, onlbit)`), 배치 색인 픽스처 `9000 9004 cave Cave lab`, heartbeat 는 `tests/dqwatch.test.sh` 의 `hb` 도우미 꼴(`time=` `phase=running` `run=` `subrun=` `daqtime=`).

```bash
echo "[1] cfg";  want=$(sed 's/#.*//' "$CF" | awk 'NF {$1=$1; print}' | sha1sum | cut -c1-8)        # CF = tests/fixtures/dqwatch/007001.config 의 사본 008001.config
check "cfgid · nch · mthrsm"          '[ "$("$BT" cfg --run 8001 | cut -f1-3 | tr "\t" " ")" = "$want 30 6" ]'
check "PID 첫 셋"                     '[ "$("$BT" cfg --run 8001 | cut -f4 | cut -d, -f1-3)" = "38,27,9" ]'
check "사본 없음"                     '[ "$("$BT" cfg --run 8999 | tr "\t" " ")" = "unknown 0 0 0 0" ]'
# THR 줄을 주석으로 바꾼 사본 -> rc 0 · thr 칸 0 · cfgid 는 다름 / PID 가 18 개인 사본 -> nch 18 · rc 0
echo "[2] runstart"                    # run_summary 의 epoch_start 1000060 -> '1000000<TAB>runsum' / DB 만 -> db / heartbeat 만 -> hb / FADC mtime 만 -> fadc / 없음 -> '0<TAB>none' rc 0
echo "[3] hours"                       # 9001 stime 12-01 22:00 etime 12-02 03:00 onlbit 1 · 9002 stime 12-02 10:00 끝 빔 onlbit 빔 + FADC 파일 90 개
                                       # 9003 stime 빔 = 수집 중(heartbeat run=9003, time − daqtime = 12-03 00:00:00, --now 12-03 02:00:00)
                                       # 9004 onlbit 0 12-02 12:00~13:00 + 런 폴더 · 9005 onlbit 0 폴더 없음
check "자정 앞"                       '[ "$(awk -F"\t" "\$1==\"2026-12-01\"" "$O/hours.tsv" | cut -f2-5 | tr "\t" " ")" = "2.000 0.000 9001 9001" ]'
check "자정 뒤 + 비정상 1.5 h + 버리는 런 1 h" '[ "$(awk -F"\t" "\$1==\"2026-12-02\"" "$O/hours.tsv" | cut -f2-5 | tr "\t" " ")" = "3.000 2.500 9001 9004" ]'
check "수집 중인 런은 지금까지"       '[ "$(awk -F"\t" "\$1==\"2026-12-03\"{print \$2}" "$O/hours.tsv")" = 2.000 ]'
echo "[4] daily"                       # 런 9001 서브런 0..299 : 줄마다 n 100 · live 50 · n_t2 100 · bits 10 · ands 10 (12-02 의 판 7 만 0), 시작 12-01 22:00
check "12-01"                         '[ "$(awk -F"\t" "\$1==\"2026-12-01\"" "$O/daily.tsv" | cut -f2,5-8 | tr "\t" " ")" = "cave 6000.0 120 12000 2.0000" ]'
check "12-02 판 7 은 0, 판 1 은 0.2"  '[ "$(awk -F"\t" "\$1==\"2026-12-02\"{print \$14}" "$O/daily.tsv" | cut -d, -f1,7)" = "0.2000,0.0000" ]'
check "빈 날(12-03)은 줄이 없다"      '! grep -q "^2026-12-03" "$O/daily.tsv"'
check "두 번 돌려도 같은 바이트"      'cp "$O/daily.tsv" "$T/d1" && "$BT" daily --out "$O" --now "$NOW" && cmp -s "$T/d1" "$O/daily.tsv"'
# 3 개 중 1 개로 솎은 표 -> rate 2.0000 그대로 · n_sub 40 / --now 12-03 -> final 0, --now 12-06 -> 12-01 · 12-02 final 1
# final 인 날은 서브런 표를 바꿔도 그대로, --all 이면 다시 계산 / 색인 : 런 8999 -> layout unknown
echo "[5] 중복 · 빈 줄"                # sub 5 줄을 한 번 더 붙임 -> 12-01 값 그대로 + 표준오류 '[WARN]' / n 0 · live 0 줄을 더함 -> n_sub 120 그대로
echo "[6] marks"                       # period : 색인 줄의 첫 런 시작 / config : 같은 배치 안에서 cfgid 가 바뀐 런 (label 'run <R>')
                                       # field : fieldlog 의 src manual 이고 kind 가 field hv cable power usbreset notice threshold 인 줄만, label 은 kind 낱말만
check "who · what 은 안 실린다"       '! grep -qF "$SECRET" "$O/marks.tsv"'      # SECRET = fieldlog 픽스처의 who · what 에 넣은 낱말
```

- [ ] **Step 2:** `bash tests/board-tables.test.sh` → FAIL.
- [ ] **Step 3: 구현.** `hours` : 색인 첫 런부터의 DB 런(DB 가 없으면 `run_summary.tsv`)마다 [시작, 끝] 을 지역시 날짜로 잘라 더한다. 끝 = `run_summary` `epoch_end` → DB etime → 지금 런이면 `--now` → 시작 + 60 × (런 폴더의 `FADC_<run6>.root.*` 개수, 없으면 서브런 표의 최대 sub + 1). good = onlbit 1 또는 지금 수집 중인 런, other = 그 밖에 자료(런 폴더 · 서브런 표)가 있는 런. `daily` : 서브런 표 전부를 (지역시 날짜, 런의 cfgid) 로 묶는다. `final = 1` 인 기존 줄은 `--all` 이 아니면 그대로 둔다. `cfg.tsv` 에 한 번 적힌 cfgid 는 사본이 사라져도 `unknown` 으로 내리지 않는다.
- [ ] **Step 4:** `bash tests/board-tables.test.sh` → `통과 N / 실패 0`.
- [ ] **Step 5:** `git add tools/monitor/board_tables.py tests/board-tables.test.sh && git commit -m "feat: add board tables (config id, run start, hours, daily, marks)"`

### Task 5 (B): 배치 표 + `BoardCommon.h` + `BoardLayoutPlot.C` (그림 64)

**Files:** Create `config/detector-layout/{index,main,cave,outdoor}.tsv` · `tools/monitor/BoardCommon.h` · `tools/monitor/BoardLayoutPlot.C` · Test `tests/board-plots.test.sh` ([1]~[3])

**Interfaces:**
- Consumes : `daily.tsv` · `cfg.tsv` · `hours.tsv` · `marks.tsv` · `subruns/` · `wf/` (계약의 형식 — 시험은 awk 로 만든 합성 표).
- Produces : `void BoardLayoutPlot(const char* boardDir, const char* layoutDir, const char* outDir, const char* date = "", const char* extra = "")`. `BoardCommon.h` : 표 읽기(`BoardReadDaily` · `BoardReadCfg` · `BoardReadHours` · `BoardReadMarks` · `BoardReadLayout`), 같은 cfgid 이고 daily 줄이 있는 날만 센 직전 7 일(기준일 제외) 평균 · 중앙값, `bool BoardSave(TCanvas* c, const TString& outDir, const char* name)`(`FIG` 줄을 찍고, `BOARD_DUMP_LABELS=1` 이면 캔버스의 모든 글자 — 제목 · 축 제목 · 범례 · TLatex · TPaveText — 를 `LABEL<TAB>…` 로 찍는다). 덤프 줄 : `BOXES<TAB><그림><TAB><판 상자 수>` · `NPTS<TAB><그림><TAB><계열><TAB><점 수>` · `ROWS<TAB><그림><TAB><기간 줄 수>`.
- 고정 문구 : `schematic layout - not surveyed` · `geometry only - panel/channel mapping not known` · `No target signal (plate detectors only in this layout)` · `in progress` · `excluded` · `no data on <YYYY-MM-DD>`.

- [ ] **Step 1: 실패하는 시험.** 합성 `daily.tsv` : 2026-12-20~27 동굴(layout 칸 `cave`, cfg `aaaa1111`, PID 는 물리 런 순서), 모든 채널의 율이 12-20~25 에 12 Hz, 12-26 부터 cfg `bbbb2222` 로 바뀌어 12-26 에 20 Hz · 12-27 에 30 Hz.

```bash
echo "[1] 64 동굴"                     # BOARD_DUMP_LABELS=1 root -l -b -q 'BoardLayoutPlot.C+("$B","$L","$N","2026-12-27")' > $T/o64
check "FIG ok · PNG"                  'grep -qP "^FIG\t64_board_layout\tok" "$T/o64" && [ "$(stat -c %s "$N/64_board_layout.png")" -gt 10000 ]'
check "상자 15 · PMT 글자 30"         'grep -qP "^BOXES\t64_board_layout\t15$" "$T/o64" && [ "$(grep -c "^LABEL.*PMT [0-9]" "$T/o64")" -ge 30 ]'
check "약도 문구"                     'grep -qF "schematic layout - not surveyed" "$T/o64"'
check "7 일 대비는 같은 설정 안에서만" 'grep -qP "^LABEL\t.*1\.50" "$T/o64" && ! grep -qP "^LABEL\t.*2\.28" "$T/o64"'      # 30/20 = 1.50. 설정을 무시하면 30/13.14 = 2.28
echo "[2] 표를 바꾸면 그림이 바뀐다"   # cave.tsv 에서 판 15 줄을 뺀 사본 폴더로 -> BOXES 14 · PMT 글자 28 이상 30 미만
echo "[3] 대응을 모르는 배치"          # layout 칸이 main 인 합성 daily 표 : FIG ok · 'geometry only' 문구 있음 · ' Hz' 글자 없음
                                       # 그날 daily 줄이 없으면 -> FIG ok · 'no data on 2026-12-27'
```

- [ ] **Step 2:** `bash tests/board-plots.test.sh` → FAIL.
- [ ] **Step 3: 구현.**
  - `index.tsv` : `3784 4379 main Main detector` · `4380 4469 outdoor Outdoor stack` · `4470 0 cave Cave lab`.
  - `cave.tsv`(`# schematic: 1`) : `/Data_ssd/LOG/harness/20261228_daqboard-proto2/work/cave_layout_assumed.tsv` 의 15 줄(Type A 1→9 수직 스택 cz = (9 − n) × 130, 2500 × 600 × 30, 판 7 · 8 · 9 는 −끝이 홀수 채널 / B1 은 cy −1700, B2 는 cy +1700, 1680 × 600 × 50) — PMT 열은 옮기지 않는다(런마다 `cfg.tsv` 에서 읽는다), `axis` 는 x. `outdoor.tsv`(`# schematic: 1`) : 같은 꼴에 A 간격만 100. `main.tsv`(`# schematic: 0`, `# source: renecad a98803c (numbers copied by hand)`) : `/Data_ssd/LOG/harness/20261228_monitor-page-recon/cad_boxes.tsv` 의 19 줄을 손으로 옮긴다(type `A` `B1` `B2` `target` `tank` `pmt`, panel 0 · 채널 −1). CAD 파일은 넣지 않는다.
  - 그림 : 고정 시점 등각 투영을 직접 계산해 뒤에서 앞으로 채운 다각형. 판 상자를 `axis` 방향으로 반씩 나눠 그 끝 채널의 기준일 `bits_hz` 로 칠하고(한 색조, 선형), 반쪽마다 `PMT <id>` 와 `%.2f Hz`, 색 막대, 옆 표(ch · PMT · panel · Hz · 직전 7 일 평균 대비 `%.2f`). 배치는 기준일 daily 줄의 `layout` 칸(그날 줄이 없으면 `hours.tsv` 의 그날 `last_run` 을 색인에서 찾고, 그것도 0 이면 색인의 마지막 줄). `ReneTrendPlot.h` 는 `TrendSeries` · `TrendMarker` 구조체와 `ReneLinearRange` · `ReneStyleAxes` · `ReneDrawMarkers` 만 쓴다 — `DrawTrendPage` 는 칸 하나 · x 제목 고정 · 저장을 안에서 해 글자 덤프를 못 건다.
- [ ] **Step 4:** `bash tests/board-plots.test.sh` → [1]~[3] 통과. 그린 PNG 를 눈으로 한 번 본다(글자 겹침 · 잘림).
- [ ] **Step 5:** `git add config/detector-layout tools/monitor/BoardCommon.h tools/monitor/BoardLayoutPlot.C tests/board-plots.test.sh && git commit -m "feat: add detector layout tables and the per-channel layout figure"`

### Task 6 (B): `BoardTimePlots.C` (65~67) · `BoardRatePlots.C` (68~72 · 76 · 77) · `BoardWavePlots.C` (73~75)

**Files:** Create `tools/monitor/{BoardTimePlots.C,BoardRatePlots.C,BoardWavePlots.C}` · Modify `tests/board-plots.test.sh` ([4]~[8])

**Interfaces:** Consumes `BoardCommon.h`(Task 5). Produces 같은 다섯 인자의 매크로 셋. `extra` : Rate 는 `metrics_summary.tsv` 꼴 파일의 `:` 목록(앞이 이긴다. 열 이름 `run` `tag` `live_s` `n_single` 을 머리줄에서 찾는다 — 머리줄은 `#run<TAB>tag<TAB>…` 처럼 `#` 이 붙어 있고 그 앞의 `#` 줄들은 설명이다), Wave 는 기준 파형 파일(없으면 겹치지 않는다).

- [ ] **Step 1: 실패하는 시험.** 합성 표 : 동굴 40 일(기준일 = 마지막 날이고 그 뒤 날짜의 줄은 없다, cfg 하나 · mthrsm 4, 하루는 daily 줄 없음, 하루는 판 7 `ands_hz` 0), 메인 30 일 · 야외는 cfg 구간 셋(live 30 h · 40 h · 5 h, 둘째 구간의 cfg 는 ch 12 · 13 의 thr 500000).

```bash
echo "[4] 수집 시간 65~67";            check "셋 다 ok" '[ "$(grep -cP "^FIG\t6[567]_board_hours_\w+\tok" "$T/otime")" = 3 ]'
echo "[5] 율 68 · 70 · 71 · 72"
check "타겟 없는 날은 틀 + 문구"       'grep -qP "^FIG\t68_board_target_rate\tok" "$T/orate" && grep -qF "No target signal (plate detectors only in this layout)" "$T/orate"'
check "빈 날은 점이 없다 (39)"         'grep -qP "^NPTS\t70_board_panel_rate_A\tP1 AND\t39$" "$T/orate"'
check "판이 0 인 날은 0 Hz 점 (39)"    'grep -qP "^NPTS\t70_board_panel_rate_A\tP7 AND\t39$" "$T/orate"'
check "조건과 표본 비율이 적힌다"      'grep -qP "^LABEL\t.*MTHRSM 4" "$T/orate" && grep -qP "^LABEL\t.*sampled [0-9]+/[0-9]+" "$T/orate"'
echo "[6] 이력 76 · 77"
check "기간 줄 = 메인 1 + 야외 2 + 동굴 1" 'grep -qP "^ROWS\t76_board_panel_rate_A_hist\t4$" "$T/orate"'      # live 24 h 못 미친 5 h 구간은 빠진다
check "뺀 판은 excluded"               'grep -qP "^LABEL\t.*excluded" "$T/orate"'
echo "[7] 파형 73~75"                  # wf_c0 · wf_c1 이 든 작은 root 파일 둘을 시험 안 매크로로 만든다
check "셋 다 ok · PMT A · B"           '[ "$(grep -cP "^FIG\t7[345]_board_wave_\w+\tok" "$T/owave")" = 3 ] && grep -qF "PMT A" "$T/owave" && grep -qF "PMT B" "$T/owave"'
echo "[8] 글자에 사는 곳이 없다"        # 네 매크로의 LABEL 줄 전부에서
for pat in "$(id -un)" "$(hostname -s)" "$HOME" "@" "/home/"; do check "없음 : $pat" '! grep -h "^LABEL" "$T"/o* | grep -qF -- "$pat"'; done
check "망 주소 꼴 없음"                '! grep -h "^LABEL" "$T"/o* | grep -qE "[0-9]{1,3}(\.[0-9]{1,3}){3}"'
```

- [ ] **Step 2:** `bash tests/board-plots.test.sh` → [4]~[8] FAIL.
- [ ] **Step 3: 구현** (정의는 설계 §5 표 그대로. 여기는 설계가 열어 둔 것만).
  - 공통 : '최근' = 기준일 배치의 마지막 60 일. 기준일 다음 날(오늘) 값은 옅은 색 + `in progress`. 시간축에 `marks.tsv` 의 세로 표식. daily 줄이 없는 날은 점을 찍지 않고 선을 끊는다. 설명 줄에 기준일의 `MTHRSM <n>`(그린 범위에 값이 여럿이면 쉼표로 잇는다)과 `sampled <a>/<b>` — a = 그린 날들의 Σ`n_sub`, b = 같은 날들의 Σ(`hours_good` + `hours_other`) × 60 을 반올림한 정수.
  - 65 : 날마다 `hours_good` 막대 위에 `hours_other` 를 다른 색으로, 24 h 선. 66 : ISO 주별 합(최대 168 h). 67 : 누적 일수, 배치마다 색.
  - 68 · 69 : 세 계열 `r_t1` · `r_t1 + r_t3` · clean single(런 단위 `n_single / live_s`, `tag` 가 `_nGd` 인 줄(밑줄까지 그대로), x = 그 런 서브런 줄의 평균 `t_mid`). 69 는 메인 기간만, 둘째 파일에서 온 런이 있으면 `clean single for some runs from offline analysis table`.
  - 70(판 1~9, 3 × 3 칸) · 71(판 10~15, 2 × 3 칸) : 판마다 AND · 짝수 채널 비트 · 홀수 채널 비트 율. 72 : 30 채널 × 1 시간 칸(서브런 표, 최근 7 일), 값 = 율 ÷ 같은 설정 안 7 일 중앙값, 1 이 가운데인 두 색조.
  - 76 · 77 : 행 = 기간 구간 — 메인 한 줄 / 야외는 live 합이 24 h 이상인 cfg 구간마다 한 줄 / 동굴 한 줄. 칸마다 세로축을 따로 잡고 판마다 AND 율 한 줄. 70 · 71 · 76 · 77 공통 : `cfg.tsv` 의 thr 가 500000 이상인 채널이 낀 판은 그 설정의 날에 점 · 선을 그리지 않고 `excluded` 를 적는다(0 Hz 로 그리지 않는다).
  - 73 : 기준일 표본의 평균 파형(봉우리 = 1), `extra` 의 `wf_c0` · `wf_c1` 을 옅게. 74 : 최근 7 일 날마다 한 줄, PMT A · B 따로 칸. 75 : `tail` · `base_w` · `end_start` 일별(메인 기간 전부 — 선원 런 4223~4234 포함). 73 · 74 는 표본이 없으면 틀 + 타겟 없음 문구.
- [ ] **Step 4:** `bash tests/board-plots.test.sh` → `통과 N / 실패 0`. 14 장을 눈으로 본다.
- [ ] **Step 5:** `git add tools/monitor/Board*Plots.C tests/board-plots.test.sh && git commit -m "feat: add board time, rate and waveform figures (65-77)"`

### Task 7 (C): `publish_google.py --figures-only [--only GLOB]`

**Files:** Modify `tools/monitor/publish_google.py` (`main()` 의 인자 · 필수 키 검사 · `build_rows` 호출 자리, 드라이브 고리) · Test `tests/monitor-publish.test.sh` (기존 `CHK 이름=0|1` 꼴로 넷 추가 — 끝의 `for k in …` 목록에 네 이름을 더하고 끝줄을 `PASS monitor-publish (17/17)` 로. `run_harness` 는 인자 둘(params · mode)만 받고 `drive_harness.py` 가 `sys.argv` 를 `[SUT, "--params", PARAMS]` 로 고정하므로, 셋째부터의 인자를 SUT 로 넘기게 넓힌다)

**Interfaces:** Produces `--figures-only` — `build_rows` · `sheet_id` 요구 · 시트 원장 · `RENE_SHEET_FAKE_DIR` 분기를 전부 지나쳐 map 의 그림만 올린다(필수 키는 `webroot` · `map_file`). `--only '<glob>'` 은 `<이름>.png` 에 `fnmatch`, `--figures-only` 와 같이만(아니면 argparse 오류 rc 2). `--figures-only` 는 `--init` 과 같이 못 쓴다(rc 2). 출력 줄 `[DRIVE] n/m 개 교체` · `[WARN] drive …` 은 기존 그대로(m 은 `--only` 로 거른 뒤의 map 줄 수), 새 줄 하나는 이 길에서만 : `[WARN] drive map 에 없는 그림 N 개 (<이름 3 개까지>)` — webroot 의 (거른) PNG 가운데 map 에 없는 것. 평소 길에는 내지 않는다(websummary 가 `[WARN] drive` 줄을 경고로 읽는데 map 에 없는 `_log` 그림이 이미 있다).

- [ ] **Step 1: 실패하는 시험** — params 에 `sheet_id` 가 없고 `tsv_dir` 에 `run_summary.tsv` 가 없다. map : `64_board_layout` · `65_board_hours_daily` · `67_board_hours_cum` · `01_rate_candidate_nGd`. webroot : 64 · 65 · 66 · 01 의 PNG.

```bash
out=$(run_offline "$P" --figures-only --only '6[4-9]_board_*' --dry-run); rc=$?                      # 망을 건드리면 offline_run.py 가 터진다
[ $rc = 0 ] && [ "$(echo "$out" | grep -c '(dry) drive update')" = 3 ] && ! echo "$out" | grep -q '01_rate' \
   && [ "$(echo "$out" | grep -cF '[WARN] drive map 에 없는 그림 1 개 (66_board_hours_weekly.png)')" = 1 ] \
   && ! echo "$out" | grep -qE '\[(SHEET|LOCAL)\]' && echo "CHK figonly_dry_no_sheet=1" || echo "CHK figonly_dry_no_sheet=0"
out=$(run_harness "$P" drive --figures-only --only '6[4-9]_board_*'); rc=$?                          # 하네스의 가짜 drive_update (02_ · 03_ 이름만 실패)
[ $rc = 0 ] && echo "$out" | grep -qxF '[DRIVE] 2/3 개 교체' \
   && echo "$out" | grep -qF '[WARN] drive 1/3 교체 실패 (로컬 png 없음 1 : 67_board_hours_cum.png)' \
   && [ ! -e "$T/hledger" ] && echo "CHK figonly_upload=1" || echo "CHK figonly_upload=0"               # 시트 원장을 만들지 않는다
run_offline "$P" --only '6*' --dry-run >/dev/null 2>&1; [ $? = 2 ] && echo "CHK only_needs_figonly=1" || echo "CHK only_needs_figonly=0"
out=$(run_offline "$P0" --dry-run)       # P0 = 기존 offline_dry_run 항목의 params, 그 webroot 에 map 에 없는 PNG 하나를 더 둔다
echo "$out" | grep -q '^\[DRY\] 시트' && ! echo "$out" | grep -qF 'map 에 없는 그림' && echo "CHK default_path_unchanged=1" || echo "CHK default_path_unchanged=0"
```

- [ ] **Step 2:** `bash tests/monitor-publish.test.sh` → 새 셋 FAIL(`default_path_unchanged` 는 전후 모두 1 이어야 하는 지킴 항목).
- [ ] **Step 3: 구현.** `--init` 은 손대지 않는다(지금처럼 webroot 에 있는 PNG 로 map 을 통째로 다시 쓴다 — 배포 절의 주의).
- [ ] **Step 4:** `bash tests/monitor-publish.test.sh` → `PASS monitor-publish (17/17)`.
- [ ] **Step 5:** `git add tools/monitor/publish_google.py tests/monitor-publish.test.sh && git commit -m "feat: add a figures-only publish path with a name filter"`

### Task 8 (C): `board_sheet.py` — 시트 탭 `DAQ_daily`

**Files:** Create `tools/monitor/board_sheet.py` · Modify `tools/sheetlog/sheet_ledger.py` (`TABS` 에 한 항목) · Test `tests/board-sheet.test.sh`

**Interfaces:**
- Consumes `daily.tsv` · `hours.tsv`, `sheet_ledger` 의 `Ledger(tab, header, key_cols, sheet_id, gid, dir=…)` · `online(…)` · `commit_rows(lg, rows, ws, grid, mode="upsert", offline_rc=…)`.
- Produces 탭 `DAQ_daily`, 머리 21 칸 : `Date` · `Hours` · `Live [h]` · `Rate [Hz]` · `Target [Hz]` · `Veto [Hz]` · `P1` … `P15`. `Hours` = good + other, `Target` = type 1, `Veto` = type 2 + type 3, `P<n>` = 판 AND 율. 한 날짜에 설정이 여럿이면 live 가중으로 합친 한 줄. params 키 `board_sheet_gid`(운영 설정에만 둔다. 없으면 `[SKIP] board_sheet_gid 가 없다` rc 0). 시험 손잡이 `BOARD_SHEET_FAKE`(`--init` 이 부른 `add_worksheet` · `addChart` 요청을 적는 파일).

- [ ] **Step 1: 실패하는 시험.** 합성 표 : 12-01 한 줄 · 12-02 는 cfg 둘(live 1000 s 2.0 Hz / live 3000 s 4.0 Hz) · 12-03 한 줄 · 12-04 는 hours 만 있고 daily 줄이 없다. 가짜 gspread(불리면 표식을 남기고 ImportError)를 `PYTHONPATH` 앞에 둔다.

```bash
echo "[1] --dry-run";   check "원장 · gspread 무접촉" '[ ! -e "$T/ledger" ] && [ ! -s "$T/gspread.mark" ]'
echo "[2] 쓰기";        S=$T/sheet/DAQ_daily.tsv                                                   # RENE_SHEET_FAKE_DIR=$T/sheet
check "머리 21 칸 · 줄 넷"            '[ "$(head -1 "$S" | awk -F"\t" "{print NF}")" = 21 ] && [ "$(wc -l < "$S")" = 5 ]'
check "12-02 는 live 가중 3.5000"     '[ "$(awk -F"\t" "\$1==\"2026-12-02\"{print \$4}" "$S")" = 3.5000 ]'
check "자료 없는 날은 빈 칸 (0 아님)" '[ -z "$(awk -F"\t" "\$1==\"2026-12-04\"{print \$4}" "$S")" ] && [ -n "$(awk -F"\t" "\$1==\"2026-12-04\"{print \$2}" "$S")" ]'
echo "[3] 고쳐 쓰기"                   # 12-03 의 율을 바꾸고 다시 -> 줄 수 5 그대로, 12-03 만 바뀜, 12-01 줄은 바이트 같음
echo "[4] 망 없음"                     # RENE_SHEET_FAKE_NET=down -> rc 0 · 출력에 '보류' · 원장에 pending
check "망이 돌아오면 전 탭 flush 가 민다" 'python3 "$DIR/tools/sheetlog/sheet_ledger.py" --flush --dir "$T/ledger" >/dev/null 2>&1 && grep -q "^2026-12-03" "$S"'
echo "[5] board_sheet_gid 없음 -> [SKIP] rc 0, 아무것도 안 씀 / 원장이 없을 때 sheet_ledger.py --pull --tab DAQ_daily 는 Traceback 없이 안내 한 줄 · rc 6"
echo "[6] --init"                      # BOARD_SHEET_FAKE : 처음 add_worksheet 1 · addChart 2, 두 번째는 0 · 0 / 가짜의 다른 탭은 그대로 / 새 탭 gid 를 한 줄 찍는다
echo "[7] 운영 사본이 아니면 실제 쓰기 거부"   # 가짜 없이, DAQ_OPS_MARK 가 다른 저장소를 가리킴 -> '[REFUSE]' rc 5
echo "[8] 칸에 사는 곳이 없다"          # Task 6 [8] 과 같은 목록
```

- [ ] **Step 2:** `bash tests/board-sheet.test.sh` → FAIL.
- [ ] **Step 3: 구현.** `TABS["DAQ_daily"]` : `key=["Date"]` · `header="first"` · `anchor="lastrow"` · `value_input="RAW"` · `ours=None` · `protect=[]`, sheet_id 는 `DAQ_runsummary` 항목과 같은 상수(`GOODRUNS_SHEET_ID`), gid 는 넣지 않는다(`flush_tab` 은 원장 머리줄의 값으로 연다). CLI `--pull` 만 `cfg["gid"]` 를 읽으므로 그 한 줄을 `cfg.get("gid")` 로 바꾸고, `--gid` 도 원장 머리도 없으면 `--gid 가 필요하다` 한 줄 + `RC_OTHER`(6). 등록하지 않으면 netsync · websummary 의 전 탭 flush 가 이 원장에서 `KeyError` 로 죽는다. 회차마다 보내는 줄 = 최근 `--days` 일 + 원장에 없는 날짜. `--init` : 탭이 없으면 만들고(`add_worksheet`, PC 밖 감시 `tools/extwatch/extwatch_push.py` 의 선례), 차트가 하나도 없을 때만 `batch_update` 의 `addChart` 둘(막대 : `Hours` / 선 : `Rate` · `Target` · `Veto`, x = `Date`). gspread 는 실제로 쓸 때만 import.
- [ ] **Step 4:** `bash tests/board-sheet.test.sh` → `통과 N / 실패 0`, `bash tests/sheet-ledger.test.sh` 도 그대로 통과.
- [ ] **Step 5:** `git add tools/monitor/board_sheet.py tools/sheetlog/sheet_ledger.py tests/board-sheet.test.sh && git commit -m "feat: add the DAQ_daily sheet tab writer through the local ledger"`

### Task 9 (C): 알림 사건 `daqboard` + 감시의 감시 줄

**Files:** Modify `scripts/daq-notify.sh` (머리 주석의 사건 목록 · `ON` 표 · params 의 `on_*` 읽는 곳 · 본문 안내 `case`) · `scripts/chainwatch.sh` (`wd_default_list` · `wd_logfile`) · `config/watchdog.list.example` · `config/notify.params.example` · Test `tests/daq-notify-queue.test.sh` · `tests/chainwatch-watchdog.test.sh`

**Interfaces:** Produces 사건 `daqboard`(기본 `mail`, 책임자만 — `EXPERT_EVENTS` 에 넣지 않는다, 소리 없음, params 키 `on_daqboard`), 감시 줄 `daqboard  stamp  1800  -  net,nfs`, 표식 이름 `daqboard`(Task 10 이 `wd_stamp daqboard` 로 찍는다).

- [ ] **Step 1: 실패하는 시험.**

```bash
# tests/daq-notify-queue.test.sh 끝에
echo "[16] daqboard : 책임자 메일만 · 소리 없음 · 본문 안내"
reset; out=$("$NT" --params "$P" daqboard --msg "시험" --dry-run 2>&1)
check "본문에 상태 명령 (구현 전에는 실패)" 'echo "$out" | grep -qF "tools/monitor/daqboard.sh --status" && echo "$out" | grep -qF "[DRY] 메일 -> routine"'
reset; FAKE_RC=0 "$NT" --params "$P" daqboard --msg "시험" >/dev/null 2>&1
check "메일기 1 회 · 책임자에게만"    '[ "$(ncall)" = 1 ] && grep -q -- "--to routine" "$CALLS"'
check "알람 0"                        '[ ! -s "$T/alarm.calls" ]'
# tests/chainwatch-watchdog.test.sh 끝에 (기존 [3] · [7] · [26] 의 도우미 reset · cron_all · fresh_all · age · run 을 그대로 쓴다)
echo "[31] daqboard (하루 한 번)"      # reset; cron_all 뒤 $CRON 에 '13 2 * * * /x/tools/monitor/daqboard.sh' 한 줄을 더하고 fresh_all; hb
#   age daqboard 1900; run -> watchdog_stale 한 통(nwd 1), $CALLS.detail 에 daqboard 와 /Data_ssd/LOG/daqboard/daqboard.log
#   age daqboard 1700 -> 0 통 / crontab 줄이 없으면 1900 이어도 0 통 / CHAINWATCH_MOUNTPOINT=$T/bin/false 면 보류(0 통)
```

- [ ] **Step 2:** 두 시험 → [16] 의 본문 단언과 [31] 이 FAIL (모르는 사건도 기본 동작이 책임자 메일이라 수신 · 알람 단언은 구현 전에도 통과한다).
- [ ] **Step 3: 구현.** 감시 목록 파일은 내장 표를 통째로 대신하므로(`wd_list()`) 운영에 파일을 만들지 않고 **내장 표와 예시 파일 양쪽에** 같은 줄을 넣는다. `wd_logfile` 에 `daqboard) echo /Data_ssd/LOG/daqboard/daqboard.log ;;` (기본값은 틀린 자리를 가리킨다). 본문 안내 두 줄 : 무엇이 막혔나 + `로그 … 상태 : tools/monitor/daqboard.sh --status`. `notify.params.example` 은 `on_websummary` 줄 아래에 `on_daqboard = mail`.
- [ ] **Step 4:** `bash tests/daq-notify-queue.test.sh && bash tests/chainwatch-watchdog.test.sh` → 둘 다 실패 0.
- [ ] **Step 5:** `git add scripts/daq-notify.sh scripts/chainwatch.sh config/watchdog.list.example config/notify.params.example tests/daq-notify-queue.test.sh tests/chainwatch-watchdog.test.sh && git commit -m "feat: add the daqboard notify event and its watchdog entry"`

### Task 10 (C): `daqboard.sh` — 하루 회차

**Files:** Create `tools/monitor/daqboard.sh` · Modify `tools/monitor/README.md` (맨 끝에 새 절 '보드 단계 : daqboard') · `config/websummary.params.example` · Test `tests/daqboard.test.sh`

**Interfaces:**
- Consumes : 위 '명령 꼴' 전부(시험에서는 `DAQBOARD_MON_DIR` 의 가짜 스크립트와 `DAQBOARD_ROOT` 의 가짜 root 로 갈아끼운다 — 가짜 root 는 `FIG` 줄을 내고 PNG 를 쓴다), `wd_stamp`, `scripts/daq-notify.sh … daqboard --msg`.
- Produces : params 키(`config/websummary.params`) `board_dir`(기본 `/scratch/RunSummary/board`) · `board_max_gb_per_day`(200) · `board_mem_gb`(8) · `board_publish`(0) · `board_publish_wait_s`(900) · `board_sheet_gid`(빈 값) · `board_metrics_files`(기본 `/scratch/RunSummary/metrics_summary.tsv:/scratch/Analysis/main-v1/metrics_summary.tsv` — run 4237~4246 은 둘째 파일에만 있다, 12-28 확인) · `board_refwf`(기본 `/Data_ssd/LOG/dqwatch/ref/wf.root`, 읽기만). 환경변수 `DAQBOARD_WORK`(기본 `/Data_ssd/LOG/daqboard`) · `DAQBOARD_LOG`(`$WORK/daqboard.log`) · `DAQBOARD_LOCK`(`$WORK/.lock`) · `DAQBOARD_FAILSTATE` · `DAQBOARD_NOTIFY` · `DAQBOARD_NOTIFY_PARAMS` · `DAQBOARD_OPS_DIR` · `DAQBOARD_MON_DIR` · `DAQBOARD_ROOT` · `WEBSUMMARY_LOCK`. cron 줄 `13 2 * * * <DIR>/tools/monitor/daqboard.sh >/dev/null 2>&1`. 종료코드 0 = 좋은 회차 또는 물러남, 1 = 실패한 단계가 있음.

- [ ] **Step 1: 실패하는 시험.**

```bash
echo "[1] 순서와 산출"                  # params : board_publish = 1 · board_sheet_gid 는 가짜 값
check "호출 순서"                     '[ "$(cut -d" " -f1 "$CALLS" | uniq | xargs)" = "board-extract.sh board-wave.sh board_tables.py root publish_google.py board_sheet.py" ]'
check "표 셋 · 그림 매크로 넷"        '[ "$(grep -c "^board_tables.py" "$CALLS")" = 3 ] && [ "$(grep -c "^root" "$CALLS")" = 4 ]'
check "발행은 그림만"                 'grep -q -- "^publish_google.py .*--figures-only --only \[67\]\[0-9\]_board_\*" "$CALLS"'
check "그림 14 장 · 표 사본 · 표식"   '[ "$(ls "$TSV"/[67][0-9]_board_*.png | wc -l)" = 14 ] && [ -s "$W/tables/daily.tsv" ] && [ -e "$WATCHDOG_DIR/daqboard.ok" ]'
echo "[2] 못 그린 그림은 어제 것을 둔다"   # 가짜 root 가 68 만 'fail' 이고 파일을 안 쓴다. 어제 68 의 내용은 OLD
check "68 은 그대로 · 나머지는 새것"   '[ "$(cat "$TSV/68_board_target_rate.png")" = OLD ] && [ "$(cat "$TSV/64_board_layout.png")" != OLD ]'
check "알림 한 통 · 표식 없음 · rc 1"  '[ "$(grep -c daqboard "$T/notify.calls")" = 1 ] && [ ! -e "$WATCHDOG_DIR/daqboard.ok" ] && [ "$rc" = 1 ]'
#   같은 실패로 한 번 더 -> 알림 그대로 1 / 좋은 회차 뒤 다시 실패 -> 2
echo "[3] 단계가 실패해도 다음으로"    # 가짜 board-extract.sh exit 1 -> board_tables.py · root · publish 가 그래도 불린다, rc 1
echo "[4] /scratch 없음 · 걸린 NFS"
check "조용히 물러난다"               '[ "$rc" = 0 ] && grep -qF "/scratch 가 없다" "$LOG" && [ ! -s "$CALLS" ] && [ ! -s "$T/notify.calls" ] && [ ! -e "$WATCHDOG_DIR/daqboard.ok" ]'
check "30 초 자는 mountpoint 에도 15 초 안" '[ "$elapsed" -lt 15 ]'
echo "[5] 잠금"                        # $DAQBOARD_LOCK 을 남이 쥠 -> '이미 돌고 있다' rc 0, 호출 0
check "알림 자식이 잠금 fd 를 안 물려받는다" '! grep -qE "(^| )(8|9)( |$)" "$T/notify.fds"'      # 가짜 알림이 ls /proc/$$/fd 를 적는다
echo "[6] 런 서머리 발행과 겹침"       # WEBSUMMARY_LOCK 을 남이 쥠, board_publish_wait_s = 2 -> publish 호출 0, 나머지는 끝남, 표식 있음, 알림 0
echo "[7] --dry-run";                  check "아무것도 안 만든다" '[ "$(ls -laR "$T/state" | md5sum)" = "$before" ]'      # 가짜들은 --dry-run 이 붙은 채로만 불린다
echo "[8] --status";                   check "읽기만 · 그림 14 줄" '[ "$(ls -laR "$T/state" | md5sum)" = "$before" ] && [ "$(echo "$out" | grep -c "_board_")" = 14 ]'
echo "[9] --install-cron"              # 운영 밖 -> 거부, crontab 그대로 / DAQBOARD_OPS_DIR=$DIR -> 줄 하나, 두 번째는 '이미 등록돼 있다', $HOME/crontab.bak-* 생김
echo "[10] board_publish = 0 이면 publish 호출 0 / --no-notify 면 실패해도 알림 0 / cron 환경 rc 0"
```

- [ ] **Step 2:** `bash tests/daqboard.test.sh` → FAIL.
- [ ] **Step 3: 구현.** `tools/monitor/websummary.sh` 의 관용구(`getp` · `notify_fail` · `run_stage` · `wd_stamp`)를 따른다.
  - 순서 : `timeout 5 mountpoint -q /scratch`(params 의 `tsv_dir` 를 열기 **전에**) → `exec 9>"$LOCK"; flock -n 9` → extract(`--days 3`) → wave(`--days 3`) → tables(`hours` · `daily` · `marks`) → plots → publish → sheet → 표 사본 → 표식 · 알림.
  - plots : 매크로 넷과 `BoardCommon.h` · `ReneTrendPlot.h` 를 `<board>/build/plots/` 로 복사해(`cmp -s` 가 다를 때만) 거기서 돈다. 새 그림은 `<board>/plots.new/`(같은 파일시스템)에 그리고, `FIG … ok` 이고 크기가 0 보다 큰 것만 `mv -f` 로 `tsv_dir` 의 같은 이름을 바꾼다. 기준일은 `--date`, 없으면 어제.
  - publish(`board_publish = 1` 일 때만) : fd 8 로 `flock -w <board_publish_wait_s>` `WEBSUMMARY_LOCK` 을 쥐고 `tsv_dir/[67][0-9]_board_*.png` 를 `webroot` 로 rsync 한 뒤 `publish_google.py --params P --figures-only --only '[67][0-9]_board_*'`. 잠금을 못 쥐면 `런 서머리 발행과 겹쳐 그림 발행은 다음 회차로` 를 적고 넘어간다(실패 아님). 출력에 `[WARN] drive` 줄이 있으면 publish 실패로 센다.
  - 표 사본 : `rsync -a --include='*/' --include='*.tsv' --exclude='*' <board>/ $WORK/tables/` (`--delete` 없이 — 하드로 나간 런의 표는 여기에만 남는다).
  - 실패한 단계가 없을 때만 `wd_stamp daqboard` + failstate 지움. 있으면 단계 이름을 이은 서명으로 `notify_fail`(같은 서명은 한 번), rc 1.
  - `--install-cron` 은 `scripts/dqwatch.sh` 의 꼴(운영 디렉터리가 아니면 거부 · `--force-dir` · crontab 사본 · 이미 있으면 그만) 그대로.
- [ ] **Step 4:** `bash tests/daqboard.test.sh` → `통과 N / 실패 0`.
- [ ] **Step 5:** `git add tools/monitor/daqboard.sh tools/monitor/README.md config/websummary.params.example tests/daqboard.test.sh && git commit -m "feat: add the daily daqboard round"`

### Task 11: 통합 — 세 가지 병합, 전 스위트, 실자료 대조

**Files:** 가지 `board-integration` (병합만. 고칠 것이 나오면 그 묶음의 가지에서 고쳐 다시 병합)

- [ ] **Step 1:** `main` 에서 `board-integration` 을 만들고 `board-data` · `board-plots` · `board-round` 를 `--no-ff` 로 병합. 충돌이 없어야 한다(세 묶음의 파일이 겹치지 않는다).
- [ ] **Step 2:** 새 시험 일곱 + 손댄 기존 시험 넷(`monitor-publish` · `daq-notify-queue` · `chainwatch-watchdog` · `sheet-ledger`) + `websummary` · `dqwatch` 를 하나씩 돌려 전부 실패 0. 이력을 읽는 시험이 있으므로 `git archive` 사본이 아니라 clone/worktree 에서.
- [ ] **Step 3: 한 바퀴(가짜 없이 A · B, 바깥 끝만 기록기).** 격리 폴더에서 `BOARD_OUT=$T/board`, `DAQ_OPS_MARK` 는 다른 경로, 알림은 기록기, `board_publish = 0`, `board_sheet_gid` 없음, `tsv_dir` · `webroot` 도 `$T` 안. PRD 는 읽기만.
  `scripts/memcap.sh 8 -- tools/monitor/board-extract.sh --out $T/board --run 4501` → `board_tables.py daily --all` · `hours` · `marks` → `daqboard.sh --params $T/params --date <그 런의 날짜>` → 그림 14 장이 생기고 `FIG` 가 전부 ok(64 는 약도 문구, 68 · 73 · 74 는 타겟 없음 문구).
- [ ] **Step 4: 실자료 대조(설계 §10 마지막 줄).** 기대값과 허용폭 :
  - 총 율 · 종류별 율 : 완결 런 하나(메인 4305 를 `--every-min 60` 이 아니라 전부)의 Σn ÷ Σlive 와 `run_summary.tsv` 의 `(n_type1+n_type2+n_type3) / live_s`, 종류별도 — 상대 차 0.5 % 안.
  - 채널 율 : run 4501 의 dqwatch 지문 `/Data_ssd/LOG/dqwatch/fp/4501.tsv`(읽기만)의 묶음 하나(`B` 줄의 sub0~sub1)에서 `S … s_bit_hz` 와 같은 서브런들의 Σbits[ch] ÷ Σlive — 30 채널 모두 상대 차 0.1 % 안.
  - 판 AND : 같은 묶음에서 `s_bit_hz × s_pair × live` 와 Σands — 채널마다 차 1 건 안.
- [ ] **Step 5: 메모리.** 계수율이 가장 높은 날 하나(run 4447, 약 6.7 kHz)를 `--days` 꼴의 솎기로 `scripts/memcap.sh 8 -- /usr/bin/time -v …` 안에서 읽어 최대 RSS 와 걸린 시간을 보고에 적는다(조사 때 값 : 500~570 MB). 4 G 를 넘으면 `board_mem_gb` 기본값과 읽는 묶음 크기를 다시 정한다.
- [ ] **Step 6:** 대조 표와 메모리 값을 검토자에게 넘긴다. push · 운영 pull 은 오케스트레이터.

---

## 배포 (코드 밖 — 오케스트레이터 몫)

1. **소급(묶음 A 가 검토를 통과하면 바로, 나머지를 기다리지 않는다. 다음 외장하드 백업 회차보다 먼저 끝낸다).** 작업 사본에서, 수집이 도는 중에, `setsid nohup scripts/memcap.sh 8 -- nice -n 15 ionice -c2 -n7 …`, `BOARD_OUT=/scratch/RunSummary/board`.
   - 단가는 12-28 에 재 두었다(가지 셋만 읽는 임시 매크로, 16 파일 2,825,208 사건 6.44 s · 최대 RSS 405 MB). 실제 도구로는 첫 런 하나만 `/usr/bin/time -v` 로 확인하고 간다. 1 차(아래 순서)는 약 1 시간(산술, 추정). 2 차(내 판단) : 야외 `--runs 4380-4469` 를 `--every-min` 없이 한 번 더(이미 있는 줄은 건너뛴다, 약 5~6 시간) — 서버를 떠나면 다시 못 읽는 런이라 표를 촘촘히 남긴다. 20 kB 아래의 빈 PRD 가 야외 252 · 동굴 314 개 있다(0 줄 · SKIP 이 정상).
   - 순서(서버를 떠날 런 먼저) : `--runs 4474-<지금 런 − 1>` → `--runs 4380-4469 --every-min 10` → `--runs 4237-4379 --every-min 60`. 폐기한 4470~4473 과 PRD 가 없는 런은 폴더가 없어 저절로 건너뛴다.
   - 파형 : `board-wave.sh --runs 4223-4234` → `--runs 4237-4379`. 야외는 일별 표에서 타겟 율이 0 이 아닐 때만.
   - `board_tables.py hours` → `daily --all` → `marks` → 표 사본을 `/Data_ssd/LOG/daqboard/tables/` 로(Task 10 의 rsync 줄).
2. 통합 가지 검토 → `main` 병합 → 운영 pull(시각 규칙 : 5 분 회차 경계 · 분 끝자리 2 · 7 · 로테이션 ±10 분을 피한다, 알람이 없을 때).
3. **드라이브 자리표시 14 개**는 12-28 22:36 에 그림 폴더에 만들어 두었다(위 이름 그대로, 69 B. 링크 공개 범위와 서비스 계정 쓰기 권한은 `--init` · 첫 발행 · 익명 주소 열기로 확인) → 운영에서 `tools/monitor/daqboard.sh` 를 `board_publish = 0` 으로 한 번 돌려 webroot 에 14 장이 다 있는지 확인 → map 사본을 남기고 `publish_google.py --params config/websummary.params --init`. ★ `--init` 은 webroot 에 **지금 있는** PNG 만으로 map 을 통째로 다시 쓴다 — 77 줄(63 + 14)인지 세고, 14 장 가운데 못 그린 것이 있으면 `--init` 을 미룬다. 그 뒤 `board_publish = 1`.
4. 시트 탭 : `board_sheet.py --params config/websummary.params --init` → 찍힌 gid 를 운영 `config/websummary.params` 의 `board_sheet_gid` 에(저장소 · 문서에는 적지 않는다).
5. `tools/monitor/daqboard.sh --install-cron`(운영 디렉터리에서) → 다음 날 02:13 뒤 `--status` 와 `scripts/chainwatch.sh --status` 의 감시의 감시 표에 `daqboard` 줄(목록 파일은 만들지 않는다 — 내장 표에 들어 있다) → `scripts/fieldlog.sh add --kind config --what '수집 현황 보드 배포 …'`.
6. 사이트 삽입 상자 새 판(탭 '수집 현황', 순서 64 → 65~67 → 68~72 → 73~75 → 76 · 77 · 69)을 만들고 블록 안 주소를 익명으로 전부 열어 본다. **사용자 몫 둘** : 새 탭(차트)을 '웹에 게시' 한 번, 삽입 상자를 새 판으로 한 번 갈아 끼우기.
7. 사용자 답이 오면 표만 고친다 : 동굴 치수 · 순서(`cave.tsv`), 메인 판 ↔ 자리(`main.tsv` 의 panel · 채널 칸), 야외 이력을 뺄지(76 · 77 의 야외 줄).
