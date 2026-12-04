# 후처리 파이프라인 (merge + production)

DAQ 수집 뒤에 붙는 단계다. `scripts/postrun.sh` 가 드라이버이고,
실제 물리 코드는 `DAQ_cup/production` 의 것을 **그대로 호출한다.**
매크로를 이 저장소로 복제하지 않는다 — 복제하면 두 벌이 갈라진다.

> **2026-08-17 이후 — 이 문서의 `--outroot` / `--keep-local` 설명은 옛 구성이다.**
> 지금은 rcterm 이 처음부터 로컬 NVMe(`rawdatadir = /Data_ssd`)에 수집하므로
> 후처리도 **그 자리에서** 한다. `--outroot` 도 심볼릭 링크도 필요 없다.
> 끝난 런을 `/data` → 경희대 백업 → `/scratch` 로 넘기는 것은
> **`scripts/dataflow.sh` 가 맡는다. `docs/DATAFLOW.md` 를 볼 것.**
> `--keep-local` 은 예전 구성으로 돌아갈 때를 위해 남겨 두었을 뿐,
> dataflow 와 함께 쓰면 같은 파일을 둘이 옮기려 든다. **둘 중 하나만 쓸 것.**

---

## 1. 데이터 흐름

```
FADC_%06d.root.%05d   (타겟, 서브런당 ~70 MB)  ┐
                                              ├─ merge_FADC_SADC_v3_5v.cc
SADC_%06d.root.%05d   (VETO,  서브런당 ~8 MB) ┘        │
                                                       ↓
                              Merged/MERGED_%06d.root.%05d   (~80 MB)
                              PNG/merge_..._run%d_subrun%d.png   (QC 캔버스)
                                                       │
                                production_from_merged_v3_5v.cc
                                                       ↓
                              PRD/PRD_%06d.%05d.root          (~77 MB)
                              PRD/Run%06d_DLY_THR.log
```

- `merge` 는 FADC 와 SADC 를 **트리거 번호**로 맞춘다. 어긋남이 1000 을 넘으면
  선형 탐색 대신 이진 탐색으로 점프하고, 32비트 트리거 번호 오버플로우도 접는다.
  TCB 시간차 히스토그램과 누락 매트릭스를 PNG 로 남긴다.
- `production` 은 파형에 채널별 문턱값을 적용해 PRD 트리를 만든다.
  v3.5v 에서 IBD 반동시계수용 `S_VETO_DeltaT` 브랜치가 추가됐다.
  문턱값과 딜레이는 `LOG/TCB_%06d.log` 의 `WJ` 줄에서 읽는다.

**성공 판정은 2단계(2PC)다.** 둘 다 있어야 그 서브런이 끝난 것이다.

| 로그 | 있어야 하는 문자열 |
|---|---|
| `log_merge_FADC_SADC_v3_5v_run<N>_subrun<M>.txt` | `final before_SADC_trgnum` |
| `log_production_v3_5v_run<N>_subrun<M>.txt` | `SUCCESS` |

`postrun.sh` 는 이 판정과 로그 파일명을 원본과 **동일하게** 쓴다.
따라서 `production/Shell/audit_run.sh` 가 이 결과에도 그대로 동작한다.

---

## 2. 성능 — 왜 production 만 병렬화하는가

run 4238 / 4239 / 4240 의 서브런 로그 **33,357 개**를 실측했다.

| 단계 | 소요 | 병렬화 |
|---|---|---|
| merge | **28 초** | ✗ 불가 |
| production | **15 초** | ✓ 가능 |
| 합계 | **43 초** | |

서브런 1개는 **60초 분량**이다. 직렬로 돌려도 여유가 28% 있다.
그런데 이 여유는 얇다 — run 4287 을 처리한 구간에서는 다른 작업과 경합해
**86초**까지 늘어져 실시간의 1.4배로 뒤처지는 것을 실측했다.

**merge 를 병렬화할 수 없는 이유**: 매크로가 서브런을 끝낼 때
`final SADC` / `final SADC_evt` / `final before_SADC_trgnum` 을 찍는데,
이것이 다음 서브런의 SADC 시작 위치다. FADC 와 SADC 는 서브런 경계가
어긋나므로(파일이 통째로 날아가면 수만 트리거가 벌어진다) 이 상태를
넘겨받지 않으면 경계에서 이벤트를 잃는다.

**production 은 서브런마다 완전히 독립**이다 (`MERGED_N` → `PRD_N`).
그래서 병렬로 뺀다. 임계경로가 merge 28초로 내려가 여유가 2.1배가 된다.

```
직렬   : [merge 28][prod 15][merge 28][prod 15]      43초/서브런
병렬화 : [merge 28][merge 28][merge 28]              28초/서브런
              └prod┘   └prod┘   └prod┘  (동시 3개)
```

**용량** — 서브런당 RAW 78 MB + Merged 80 MB + PRD 77 MB = 235 MB.
24시간 런(1440 서브런)이면 **약 334 GB/일**. `/scratch` 여유 16 TB 기준 약 48일치다.
보관 정책이 필요하다.

### 병목은 CPU 가 아니라 NFS I/O 다

가동 중 실측: **iowait 26~34%, CPU 유휴 61~88%.** ROOT 프로세스도 17~29% CPU 에
머문다. 즉 코어를 더 쓴다고 빨라지지 않는다. `--jobs` 를 3~4 이상 올려도
효과가 없고, NFS 동시 스트림만 늘어 DAQ 쓰기와 경합한다.

**산출물을 로컬 디스크로 빼면 눈에 띄게 빨라진다.** run 4288 에서 실측:

| 산출물 위치 | 서브런당 | 표본 |
|---|---|---|
| `/scratch` (NFS) | **41.0 초** | n=21 |
| `/Data_ssd` (로컬 NVMe) | **27.7 초** | n=15 |

RAW 읽기는 여전히 NFS 이므로 iowait 이 0 이 되지는 않지만(24% 수준),
쓰기 절반이 로컬로 빠지면서 서브런당 13.3초를 벌었다.
60초 분량 대비 여유가 **1.5배 → 2.1배**로 늘어난다.

`--outroot` 를 주면 `Merged` / `PRD` 를 그쪽에 만들고 RAW 디렉터리에는
심볼릭 링크를 건다. 매크로는 `$DataDir/Merged/...` 를 그대로 쓰므로
**물리 코드도 기존 도구도 고칠 필요가 없다.**

```bash
scripts/postrun.sh --follow --outroot /Data_ssd/RAW
```

이미 실제 디렉터리가 있는 런은 스스로 옮기지 않고 경고만 한다.
데이터를 임의로 움직이지 않기 위해서다. 손으로 옮기려면:

```bash
mv /scratch/RAW/004288/Merged /Data_ssd/RAW/004288/Merged
mv /scratch/RAW/004288/PRD    /Data_ssd/RAW/004288/PRD
ln -s /Data_ssd/RAW/004288/Merged /scratch/RAW/004288/Merged
ln -s /Data_ssd/RAW/004288/PRD    /scratch/RAW/004288/PRD
```

**주의** — 로컬 디스크는 쓰기는 빠르지만 담아둘 자리가 좁다. 런 하나가 산출물로만
약 217 GB 를 쓴다. 직전 런과 현재 런이 함께 남으므로 실측 소비는 하루 400 GB 수준이다.

### 끝난 런을 되돌리는 정리 (`--keep-local`) — 옛 구성 전용

> 지금 구성에서는 쓰지 않는다. `scripts/dataflow.sh` 가 이 일을 대신하고,
> 저장소 사이 이동을 백업 순서까지 지켜 가며 한다(`docs/DATAFLOW.md`).
> 아래는 `--outroot` 로 산출물만 따로 빼던 시절의 설명이다.

```bash
scripts/postrun.sh --follow --outroot /Data_ssd/RAW --keep-local 2   # 자동
scripts/postrun.sh --archive-now --keep-local 2 --outroot /Data_ssd/RAW  # 수동 1회
```

`--outroot` 에 최근 N 개 런만 남기고 나머지 산출물을 RAW 트리로 되돌린다.
추적 모드에서는 **런이 교체되는 시점**에 수행한다. 직전 런은 처리가 끝났고
새 런은 산출물이 거의 없는, 가장 안전한 지점이다.

물리 데이터를 옮기므로 아래를 **모두** 만족할 때만 손댄다.

1. `--outroot` 와 `--keep-local` 이 둘 다 설정돼 있다
2. 그 런이 수집 중이 아니다 (heartbeat 의 run 과 대조)
3. 처리가 완료됐다 — PRD 개수 == FADC 개수 이고 0 이 아니다
4. RAW 쪽이 심볼릭 링크다 (실제 디렉터리면 덮지 않고 건너뛴다)
5. 목적지에 여유가 있다

**옮기는 방법은 rsync 다.** 임시 이름으로 받아 다 받은 뒤 최종 이름으로 rename
하므로 중간에 끊겨도 **잘린 파일이 최종 이름을 차지하지 않는다.** 파일마다 전송 후
체크섬을 검증하고 통과한 것만 `--remove-source-files` 로 원본을 지운다.
다시 실행하면 크기·시각이 다른 것만 재전송하므로 이전에 남은 잘린 파일도 고쳐진다.
rsync 가 없으면 `mv` 로 떨어지고, 그때는 양쪽에 다 있는 파일을 끊긴 복사로 보고
버린 뒤 다시 옮긴다 (`--no-rsync` 로 강제 가능).

**우선순위를 낮출 때 주의** — `ionice -c3`(유휴)까지 내리면 후처리 ROOT 작업에
밀려 굶는다. 실측으로 분당 4파일까지 떨어져 반나절이 걸릴 속도였다.
낮추려면 `-c2 -n7` 정도가 적당하다.

### ★ 진짜 병목 — NFS 가 100 Mb 링크에 붙어 있다

정리가 217 GB 에 3시간 넘게 걸려 원인을 추적한 결과, rsync 도 NFS 설정도
아니었다. **스토리지로 가는 경로가 100 Mb 인터페이스다.**

```
enp0s31f6   1000 Mb/s   203.230.111.71     ← 쓰이지 않음
enp1s0       100 Mb/s   10.0.0.11          ← NFS 트래픽이 여기로

ip route get 10.0.0.10  →  dev enp1s0
```

100 Mb = 이론 최대 12.5 MB/s. 실측 쓰기 **7.7 MB/s** 로 이론치의 62% 이고,
여기에 DAQ 기록과 postrun 읽기가 같은 링크를 나눠 쓰니 사실상 포화다.
이 하나로 관측된 이상이 전부 설명된다.

| 관측 | 설명 |
|---|---|
| 스트림을 2개로 늘려도 7.7 MB/s 그대로 | 링크가 천장이라 나눠 가질 뿐 |
| NFS WRITE 실행 **2,011 ms** (RTT 270 ms) | 포화된 파이프 뒤에서 1.7초 큐 대기 |
| ping RTT **10.6 ms** (로컬인데) | 같은 이유. 정상이면 0.1~0.3 ms |
| 217 GB 에 3시간+ | 217 GB ÷ 7.7 MB/s ≈ 7.8시간 |

링크 자체의 오류·드롭은 0 이므로 **불량이 아니라 속도 협상/배선 문제**로 보인다.

**개선안 (효과 순)**

1. **NFS 를 1 Gb 인터페이스로** — `enp0s31f6` 이 1000 Mb 인데 놀고 있다.
   스토리지가 그 망에서도 접근되면 마운트를 옮기는 것만으로 약 10배가 된다.
   혹은 `enp1s0` 이 왜 100 Mb 로 협상됐는지 볼 것 — 케이블이 Cat5 이거나
   스위치 포트가 100 고정이면 **교체만으로 해결**된다.
2. **애초에 옮기지 않기** — `Merged`/`PRD` 는 원시 데이터에서 재생성 가능한
   파생물이다. 느린 링크로 217 GB 를 되돌리는 대신 검증 끝난 런은 지우고,
   필요하면 다시 만드는 편이 쌀 수 있다(재생성 런당 약 11시간).
3. **링크가 그대로라면 `--outroot` 를 쓰지 않는 편이 낫다.** 파생물을 `/scratch` 에
   직접 쓰면 처리가 41초/서브런으로 느려지지만 여전히 60초 안이고,
   **나중에 옮길 일 자체가 없어진다.** 로컬 NVMe 로 버는 13초가 뒤에 오는
   전송 비용에 다 잡아먹히기 때문이다.

---

## 3. 추적 모드 — 수집을 뒤따라간다

24시간 런은 서브런이 1440개다. 런이 끝난 뒤 몰아서 처리하면
**17시간짜리 후처리**가 매일 쌓인다. 그래서 수집 중에 뒤따라가며 처리한다.

안전선은 **rcterm heartbeat** 에서 얻는다. 실측으로 확인한 대응 관계:

```
heartbeat 의 subrun=829  ==  지금 기록 중인 파일 FADC_004288.root.00829
따라서 완료된 서브런은 0 .. 828
```

`--lag N`(기본 **3**) 만큼 더 물러나 처리한다. 서브런 1개가 1분이므로
**실시간 수집보다 약 3분 뒤를 따라간다.**

```
subrun 845  기록 중        <- 아직 안 닫힌 파일. 절대 건드리지 않는다
subrun 844  완료           ┐
subrun 843  완료           ┘ lag 여유 (flush / 시계 오차 흡수)
subrun 842  ─────> 처리 상한 = subrun - 3
```

3분을 두는 이유는 세 가지다.

1. heartbeat 의 `subrun` 은 **지금 기록 중인** 파일이다. 아직 닫히지 않았다.
2. **NFS 서버 시계가 로컬보다 약 28초 앞선다**(실측). mtime 만으로 완료를
   판정할 수 없다.
3. DAQ 가 파일을 닫고 flush 하는 데 시간이 걸린다. 덜 쓰인 파일을 열면
   merge 매크로가 Zombie 로 판정해 재시도에 들어간다.

여유를 줄이려면 `--lag 2` 처럼 낮출 수 있지만, 좀비 판정이 늘면 재시도로
오히려 느려진다. 처리가 실시간을 못 따라가는 상황이면 `--lag` 를 줄이는 것보다
출력을 로컬 디스크로 옮기는 편이 효과가 크다(§2 참조).

런이 넘어가면(heartbeat 의 run 이 바뀌면) 이전 런을 **끝까지** 처리한 뒤
새 런으로 넘어간다. heartbeat 가 120초 이상 갱신되지 않거나 `phase=ended` 이면
수집이 끝난 것으로 보고 남은 서브런을 마저 처리한다 — **단 `daq`·`tcb`·`merger`
가 아직 살아 있으면 수집 중으로 본다** (2026-12-04, 저계수율에서는 rcterm 이 끝난 뒤에도
SADC DAQ 가 2 분 넘게 마지막 파일을 쓴다). 닫힌 런의 merge max 는 마지막 SADC 파일이다.

`--lag` · `--jobs` 의 운영 값은 `config/postrun.params` 한 곳에 둔다
(`config/postrun.params.example`). `scripts/daq-tmux.sh` 와 chainwatch 의 pane 재기동은
이 둘을 명령줄로 넘기지 않는다. 늦게 쓰인 SADC 는 §8 의 규칙이 다룬다.

---

## 4. 원본 스크립트에서 고친 것

`merge_FADC_SADC_v3_5v.sh` 는 손으로 돌리기 위한 도구다. 자동화하려면
아래가 걸린다. **원본은 수정하지 않았다** — `postrun.sh` 가 대신 처리한다.

| # | 원본 | postrun.sh |
|---|---|---|
| 1 | `read run` + 메뉴 1~4 + 스킵 목록. 완전 대화형 | 인자와 heartbeat 로 결정 |
| 2 | 재개 지점을 **이진 탐색**(91~110행). 중간에 실패한 서브런이 있으면 단조성이 깨져 엉뚱한 곳에서 재개 | 앞에서부터 선형으로 훑는다. stat 뿐이라 충분히 빠르고, 구멍이 있어도 정확하다 |
| 3 | `Run<run>_DLY_THR.log` 를 `if [ ! -f ]` 검사 후 생성. **병렬화하면 레이스** | 구간 시작 전에 한 번만 만든다 |
| 4 | 좀비 파일에 `sleep 1m` × 5회 = 5분 낭비 | `--max-retry`(기본 2회, 10초) |
| 5 | `pwd` 상대 경로. 다른 곳에서 실행하면 조용히 어긋남 | 절대 경로로 고정, 시작 시 검사 |
| 6 | FADC/SADC 개수 불일치는 경고만 | 동일 (경고). 물리 판단이라 임의로 막지 않는다 |
| 7 | 우선순위 조정 없음 | `nice`(기본 10)로 수집을 방해하지 않는다 |

**고치지 않은 것** — `maxsubrun = FADC 개수 - 1` 은 서브런이 0부터 연속이라고
가정한다. 중간 파일이 없으면 전체가 밀린다. 원본과 동일하게 두었다.
이 가정이 깨지는 상황은 DAQ 쪽 문제이므로 후처리에서 감추면 안 된다.

---

## 5. 사용법

```bash
# 지금 무엇을 처리할지만 확인 (아무것도 건드리지 않는다)
scripts/postrun.sh --once --dry-run

# 수집을 뒤따라가며 계속 처리 (권장 형태)
scripts/postrun.sh --follow --jobs 3 --lag 3 --outroot /Data_ssd/RAW

# 특정 런만
scripts/postrun.sh 4288
scripts/postrun.sh 4288 --from 100 --to 200

# tmux 배치에 포함해서 한 번에 (왼쪽 열 맨 아래, 제목 'postrun')
scripts/daq-tmux.sh
scripts/daq-tmux.sh --no-postrun      # 후처리 없이
```

주요 옵션은 `--jobs`(production 병렬 개수), `--lag`(기록 중인 서브런에서 몇 개
뒤까지 = 실시간 대비 몇 분 뒤를 따라갈지), `--outroot`(산출물 저장 위치),
`--nice`, `--poll`. 자세한 것은 `--help`.

`scripts/daq-tmux.sh` 는 **왼쪽 열 맨 아래 pane**(제목 `postrun`)에서 위 권장
형태를 그대로 띄운다. 우하단은 데이터 이동(`dataflow:`)이다.

**중단은 Ctrl-C.** 진행 중인 production 을 기다린 뒤 종료한다.
다시 시작하면 2PC 판정으로 끝난 서브런을 건너뛰고 이어서 한다.

**검증은 기존 도구를 쓴다.**

```bash
cd /home/frontend/DAQ/DAQ_cup/production/Shell && ./audit_run.sh 004288
```

---

## 6. 운용 주의점

- **DAQ 가 도는 중에 처리해도 된다.** 측정상 DAQ 는 0.14 코어만 쓰고(12코어 중),
  기록 중인 서브런은 `--lag` 로 피한다. 다만 `--jobs` 를 코어 수 가까이 올리면
  NFS I/O 에서 경합이 생길 수 있다. 3~4 를 권장한다.
- **서브런 분할이 1분이라는 전제**로 여유를 계산했다.
  `--split-time` 을 바꾸면 이 문서의 초 단위 수치를 다시 재야 한다.
- 처리 로그는 `/scratch/LOG` 에 서브런당 3개씩 쌓인다.
  이미 7만 개가 넘는다. 정리 정책이 필요하다.
- `postrun.sh` 는 `libRawObjs` 가 필요하다(`cupdaq_env.sh`). ROOT 나 CUPDAQ 환경이
  없으면 스스로 source 하고, 그래도 없으면 시작하지 않는다.

---

## 7. 비정상으로 끝난 런의 꼬리 자동 마감 — `scripts/tailfinish.sh` (2026-11-06)

**왜.** 런이 kill -9 · exit 2 · USB 이탈 · 정전으로 끝나면 `postrun --follow` 는
heartbeat 의 새 런으로 넘어가 버린다. 직전 런의 꼬리(`--lag` 몫 + 잘린 마지막 파일)는
아무도 처리하지 않아 **PRD 개수 != FADC 개수** 로 남고, 그러면

- dataflow 의 `is_processed()` 를 영영 못 넘어 `/Data_ssd` 에 붙박이가 되고
- websummary 게이트가 '후처리 미완' 으로 그 뒤 런까지 전부 막는다
  (2026-11-06 run 4434 : FADC 13 / PRD 3, 10 시간 정지).

지금까지 손으로 하던 것(CLAUDE.md §11.220 · §11.225 · §11.227)을 그대로 대신한다.

**언제 손대나 (읽기 전용 판정, 하나라도 아니면 건너뛴다)**

| 조건 | 왜 |
|---|---|
| 수집 중이 아니다 — heartbeat 의 run 이 아니거나 `phase=ended` 이거나 heartbeat 가 2 분 넘게 묵었다 | 묵은 heartbeat 는 정전·kill -9 뒤의 붙박이다 |
| heartbeat 가 그 런을 가리키면 `daq`·`tcb`·`merger`·`rcterm` 이 하나도 살아 있지 않다 (`pgrep -x`) | 멈춘 채 살아 파일을 안 쓰는 DAQ 를 묵은 heartbeat 만 보고 건드리지 않는다 |
| 최상위 FADC ≥ 2 이고 FADC > PRD | FADC 1 개짜리 부팅 실패 잔재는 dataflow 가 옮긴다 |
| 최근 `tail_quiet_sec`(600 s) 안에 FADC·SADC·Merged·PRD 가 안 바뀌었다 | `postrun --follow` 가 '런 전환 → 이전 런 마무리' 를 하는 중일 수 있다 |
| 그 런을 처리하는 `postrun` · `runcheck` · `badrun` · 손 merge 가 없다 (`ps`, `pgrep -f` 안 씀) | 사람이 손으로 복구 중이다 |
| 런당 시도 `tail_max_try`(2) · 간격 `tail_retry_min`(60 분) · 멈춤 파일 없음 | 같은 실패를 매 5 분 되풀이하지 않는다 |
| 로그 루트(`production/LOG` = `/scratch/DAQ_LOG`)가 있다 | `/scratch` 가 빠지면 postrun 이 곧바로 죽는다. 시도로 세지 않는다 |

**무엇을 하나**

```
1  badrun.sh --quarantine --run R      안 열리는 원시 파일 + 꼬리 서브런의 '열리지만 사건 0' 짝 -> badrun/
2  carry 확보                          첫 결손(과 '끝난 서브런 -> 결손' 경계마다)의 직전 merge 로그에 carry 가 없으면
                                       carry 가 있는 곳까지 거슬러 올라가(tail_carry_back, 30) 그 구간의 merge 를
                                       임시 디렉터리에서 다시 돌려 carry 를 merge 로그로 남긴다 (§11.136, 매크로는 결정적)
                                       임시 디렉터리에는 원시 파일의 심볼릭 링크만 둔다 -- 있는 Merged/PRD 를 덮지 않는다
                                       ★ carry 를 끝내 못 구하면 postrun 을 부르지 않는다 (carry 0 은 조용히 모자란다, §11.68)
3  postrun.sh R --from <첫 결손> --to <마지막 FADC> --heartbeat /dev/null --jobs 2
4  runcheck.sh --run R --heartbeat /dev/null --fix
5  FADC == PRD -> tail_finish (책임자) / 시도 상한까지 못 채우면 tail_finish_failed 1 회 (책임자)
```

임시 merge 방식은 실물로 확인했다 — run 4437 서브런 1 을 심볼릭 링크 디렉터리에서 서브런 0 의
carry(1, 731, 394252)로 다시 돌리니 원래 로그와 같은 carry(2, 261, 789678)가 나왔다.

**운용**

```bash
scripts/tailfinish.sh --status                     # 대상 런과 시도 상태 (읽기 전용)
scripts/tailfinish.sh --dry-run                    # 계획만. badrun 도 --dry-run 으로만 부른다
scripts/tailfinish.sh --run 4434 --foreground      # 한 런을 지금 이 자리에서
scripts/tailfinish.sh --run 4434 --foreground --force   # 포기한 런을 다시 (quiet · 수집 중 판정은 그대로)
```

chainwatch 가 5 분마다 부른다 (`config/notify.params` 의 `chain_tailfinish = 1`, 없으면 0 = 안 부른다).
대상이 있으면 tailfinish 가 스스로 `setsid nohup` 으로 일꾼을 띄우고 곧 돌아온다. 일꾼은 하나뿐이다
(`/tmp/.tailfinish.lock`), 런마다 `/tmp/.tailfinish.<런>.lock`. 기록 : 요약 `/Data_ssd/LOG/tailfinish.log`,
시도마다 전체 출력 `/Data_ssd/LOG/tailfinish/<런>-<시각>.log`, 상태 `/Data_ssd/LOG/tailfinish.state`.
수동 작업 중에는 `touch /Data_ssd/LOG/chainwatch.hold` 로 멈춘다.
**★ chainwatch 의 gate 가 꺼져 있으면(tmux `daq` 도 감시자도 없음 = 사람이 세운 상태) 꼬리 마감도 불리지 않는다.**
그동안 끝난 런의 꼬리는 운용을 다시 띄운 뒤 첫 회차에 처리되거나, 기다리지 않으려면 `--run R --foreground` 로 손으로 부른다.
일꾼이 도중에 죽어도 임시 merge 디렉터리(`/Data_ssd/LOG/tailfinish.tmp/<런>.XXXXXX`)는 trap 이 지우고,
kill -9 · 재부팅으로 남은 것은 다음 일꾼이 시작할 때 치운다. `--dry-run` 은 잠금 파일도 만들지 않는다.

**2026-12-04 고친 것.** 11-06 배포 뒤 운영에서 일꾼은 **한 번도 돌지 않았다** — `tailfinish.log` 에는
'뒤에서 처리를 띄운다' 줄만 5 분마다 쌓였다. crontab 의 `PATH=/usr/local/bin:...` 에서는 `root` 가 보여
`thisroot.sh` 를 건너뛰고, `cupdaq_env.sh` 가 `${LD_LIBRARY_PATH}` 를 기본값 없이 읽어 `set -u` 셸을 그 자리에서
죽였다. 그 전에 `exec 8>잠금 2>/dev/null` 이 셸의 stderr 를 영영 `/dev/null` 로 돌려 두어 한 글자도 안 남았다.
이제 환경은 `set +u` 로 읽고, 잠금 리다이렉션은 그 줄에만 걸고, 일꾼 시작·끝과 **FADC > PRD 인데 건너뛴 사유**를
사유가 바뀔 때만 한 줄씩 남긴다 (`run R 건너뜀 : ...`). carry 는 §8 의 규칙으로 고른다(부풀린 로그를 믿지 않는다).

**아직 자동으로 못 닫는 것.** 직전 merge 의 carry 가 존재하지 않는 다음 SADC 파일을 가리키는 꼬리
(run 4396 의 모양, CLAUDE.md §11.222). 꼬리 파일은 둘 다 열리고 사건도 있어 badrun 이 격리하지 않고,
postrun 은 `does not exist` 로 실패한다. 그때는 `tail_finish_failed` 가 오고 사람이 `--quarantine` 한다.

---

## 8. 저계수율 — 늦게 쓰인 SADC 와 부풀린 carry (2026-12-04)

**무슨 일이었나.** 동굴 실험실(12-03 부터, 1.2~1.7 Hz)의 run 4470 은 Merged 868 / 1440 파일, 그 안의 사건은
FADC 의 24.0 % 였다. 원시 파일은 온전했다 (`/Data_ssd/LOG/harness/20261204_monitor-analyst_cave-merge-failure.md`).

```
CUPDAQ 의 SADC 읽기 잠에 상한이 없다 -> 1.3 Hz 에서 읽기 간격 55 s -> 410 s (√2t)
   -> SADC 사건이 트리거 뒤 최대 ~17 분 늦게, FADC 보다 -1~16 서브런 뒤 번호의 SADC 파일에 쓰인다
postrun 은 수집 중 max = heartbeat subrun - 1 = n+2 로 merge 를 부른다 (--lag 3)
   -> 짝이 n+3 이후에 쓰인 FADC 사건은 버려지고, 매크로는 SADC 번호가 max 를 넘으면 새 파일을 열지 않은 채
      남은 FADC 사건마다 포인터만 올려 rc 0 으로 끝나며 final SADC = (max+1)+... 를 찍는다 (부풀림)
   -> 다음 서브런은 그 번호의 SADC 파일이 없어 rc 1, 세 번 실패하면 'ZOMBIE FILE (Skip)' + carry (n+1,0,0)
```

야외 423 Hz 에서는 SADC 지연이 0.8~3.6 s 라 드러나지 않았다.

**규칙 (postrun · runcheck --fix · tailfinish 공통, `scripts/merge-carry-lib.sh`)**

| 상황 | 하는 일 |
|---|---|
| 수집 중, rc 0, `final SADC` ≤ max | 받아들인다. 다음 carry = final 세 값 (지금까지와 같다) |
| 수집 중, rc 0, `final SADC` > max | **받아들이지 않는다.** 그 Merged 를 지우고 production 을 안 돌리고 carry 는 입력 그대로 둔 채, max 가 늘면 같은 서브런을 다시 한다 (`[미룸]`) |
| 수집 중, rc 1 (SADC 파일을 못 엶) | 손상으로 보고 건너뛰지 않는다. 믿을 수 있는 carry 로 다음 주기에 다시 |
| 그 서브런이 쓰인 지 `--late-wait`(기본 60 분) 넘음 | 그때의 max 로 받아들이고 짝 없는 FADC 사건 수(추정)를 로그에 남긴다 (`[기다림 상한]`). 나이 = 지금 − FADC 파일 mtime, 서브런마다 따로 잰다 |
| 닫힌 런 | max = 마지막 SADC 파일. `final SADC > max` 는 꼬리라 받아들이고 수를 남긴다 (`[런 끝]`) |
| 닫힌 런, SADC k 가 열리지 않음 (좀비) | max 를 k-1 로 낮춰 그 앞까지만 맞춘다 (`[좀비 SADC k]`). k 앞으로 갈 수 없으면 k+1 부터 |
| 받아들인 merge 가 부풀었다 | **부풀린 final 은 어떤 경우에도 다음 carry 로 쓰지 않는다.** 다음 서브런은 그 merge 의 입력에서 시작한다 |

뒤처진(앞선) 포인터에서 시작하는 것은 안전하다 — 매크로는 트리거 번호로 맞추므로 FADC 보다 앞선 SADC 사건은
`[CORRECTING]` 으로 하나씩 넘기거나(차이 1000 이하) 이진 탐색으로 건너뛴다(파일 밖이면 다음 SADC 파일).
위험한 것은 앞지른 포인터뿐이다.

**merge 로그의 표지 줄.** 받아들이거나 미룬 결정마다 merge 로그 끝에 한 줄을 남긴다. 다음 서브런의 carry 는
이 줄이 정본이다.

```
[POSTRUN] verdict=ok|late|end|zombie|fail|defer max=<이번 max> next=<S>,<E>,<T> [덧붙임]
```

표지 없는 옛 로그는 `Processing merge_...cc(run,max,n,S,E,T,"dir")` 줄에서 max 를 읽어 `final SADC ≤ max` 일 때만 믿고,
부풀었거나 실패한 로그는 건너 더 앞 로그로 거슬러 간다(`MC_WINDOW`, 30). 그래서 **오염된 옛 로그가 남은 닫힌 런을
`--from` · `runcheck --fix` · tailfinish 로 다시 돌려도 부풀린 carry 를 쓰지 않는다.** 단, 이미 만들어진 부분 Merged
(0 사건 포함)는 `subrun_done` 이 '끝남' 으로 보므로 건드리지 않는다 — 4470 · 4472 를 살리려면 그 Merged/PRD 를 옆으로
옮기고 서브런 0 부터 다시 돌리는 별도 재처리(사용자 승인)가 필요하다.

**기다림은 서브런 자신의 나이로 잰다** (2026-12-04 검토 1 회전). 처음 판은 상한을 한 번 넘기면 시계를 뒤 서브런과 나눠 써서,
SADC 가 회복된 뒤 정상으로 늦게 오는 서브런까지 두 번째 시도에 받아들였다(재현 : 120 사건 중 24). 지금은 FADC 파일의 mtime 으로
재므로 SADC 가 멎으면 뒤 서브런도 이미 늙어 저절로 따라잡고(수집보다 late-wait 만큼 뒤에서 걷는다), 회복 뒤 새 서브런은 다시 온전히
기다리며, postrun 을 다시 띄우거나 `--once` · 수동으로 돌려도 시계가 이어진다. 수집 중 SADC 파일 k 가 상한을 넘도록 안 생기면
그 서브런만 k 앞까지 맞추고, 닫힌 런의 좀비 규칙처럼 런 끝까지 k 를 막아 두지 않는다.

**postrun 재기동과 감시자 교체는 같은 때 할 것.** `--follow` 는 heartbeat 의 런 번호가 바뀌면 옛 런을 닫힌 런으로 본다.
새 감시자는 옛 DAQ 가 끝난 뒤에 다음 런을 띄우므로 문제가 없지만, 옛 감시자 바이너리 아래에서는 옛 SADC 가 아직 쓰는 중에
꼬리를 '런 끝' 으로 받아들일 수 있다.

**--follow 와 손 작업을 겹치지 말 것.** 둘 사이 잠금은 없고(§11.142), follow 는 미룬 서브런의 Merged 를 지운다.

**손잡이** — `config/postrun.params` 의 `late_wait_min`(기본 60, 4470 의 최대 지연 17 분의 3.5 배)과 `lag`(기본 3).
lag 는 헛도는 재시도를 줄일 뿐이고 사건을 지키는 것은 미룸 규칙이다. 동굴 런이면 `lag = 6~10` 이 재시도를 줄인다.

**남은 것.** 런 시작 누수(run 4472 서브런 0 은 깨끗한 재생에서도 0 사건, FADC 52 사건)와 파일 끝 carry 에서 1 사건이
빠지는 매크로 버릇은 `final SADC > max` 로 잡히지 않는다. 매크로 · CUPDAQ 수정(SADC 읽기 잠 상한)은 이 저장소 밖이다.

시험 : `tests/postrun-lowrate.test.sh` (가짜 merge 매크로, 동굴형 지연에서 240/240 사건 — 고치기 전 postrun 은 같은 세계에서 42/240).

