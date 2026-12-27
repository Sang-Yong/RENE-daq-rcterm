# RENE DAQ 처방 발췌 (1 차 진단용, 2026-12-27)

정본은 저장소 `.claude/skills/daq-incident-playbook/SKILL.md` 와 `CLAUDE.md` §10 이다. 이 발췌는 거기 이미 있는 처방만 옮겼다.
여기 없는 처방을 지어내지 말 것. 절 번호(§11.x)는 CLAUDE.md 의 사건 기록이다.

## 사이트 사실
- 보드 3 개 : TCB · FADC(NKFADC500, 파형 4 채널) · SADC(M64ADC, veto 30 채널). 실행 파일 `daq` · `tcb` · `merger`, 감시자 `rcsupervisor`, 한 런 `rcterm`.
- heartbeat `/Data/LOG/rcterm.hb` : `daq0=FADCDAQ ... sr=<순간 Hz> ar=<런 평균 Hz>`. 동굴 실험실(12-03 이후) 정상 계수율 약 20~25 Hz (MTHRSM 4), 메인 검출기 시절은 약 1 kHz.
- DAQ 로그 `/Data_ssd/LOG/{TCB,FADCDAQ,SADCDAQ}_00<런>.log`. 런이 바뀌면 `/scratch/DAQ_LOG/RAW_log/` 로 옮겨진다.
- 정상 부팅의 TCB 로그에는 `is aligned` 8 줄, `Fail to align` 0 줄, LIBUSB 오류 0.
- 하드웨어 권한 : 감시자 TERM · killdaq · usbreset · 확인 런 · 감시자 재기동은 문서화된 자동 절차. 보드 전원 재투입(손으로) · HV · NOTICE_CODE_RUN.sh · 문턱 · 설정 · root 는 사람 확인.
- 감시자를 TERM 하는 손 작업 전에는 `touch /Data_ssd/LOG/chainwatch.hold`, 끝나면 `rm` (안 하면 chainwatch 가 30 분 뒤 감시자를 다시 띄운다).

## 증상 -> 먼저 볼 것 -> 처방

1. 계수율 0, DRAM 8/8, USB 오류 0 (전자계 깨끗)
   - 보드보다 검출기를 먼저 : PMT HV 크레이트(GECO, SY4527)의 채널 출력 (§11.131 · §11.225). 정전 뒤 크레이트가 켜져 있어도 채널 출력은 OFF 로 올라온다.
   - 전원 재투입 직후 확인 런이 DRAM 8/8 · USB 0 인데 0 사건이면 HV 를 묻기 전에 전원 재투입을 한 번 더 (§11.230, 11-08 첫 재투입 뒤 6 h 32 m 0 사건).
2. 계수율 20,000 Hz 이상 (rate_high)
   - 보드 전원을 내렸다 올린 뒤면 트리거 설정 소실 (실측 23,527 Hz, §11.119) -> 수집을 세우고 `src/NOTICE_CODE_RUN.sh` -> usbreset -> 확인 런 (NOTICE 는 사람 확인).
   - 아니면 설정 파일 THR 줄과 TCB 로그 `THR :` 대조, 빛샘·조명 (판 7 낮 빛샘으로 108 kHz, §11.227).
3. FADC `LIBUSB_ERROR_TIMEOUT` -> `OVERFLOW`/`IO`, 로테이션 직후 (§11.169 · §11.179)
   - lsusb 에 NKFADC500 이 보이면 usbreset 2 회 + 확인 런의 TCB 로그 `is aligned` 8 줄 세기.
   - 안 보이면 보드 전원 재투입(사람) -> NOTICE_CODE_RUN -> usbreset 2 회.
   - 두 로테이션 연속이면 FADC 보드·USB 케이블·허브 점검 대상.
4. TCB `USB3TCBWrite/Read LIBUSB_ERROR_TIMEOUT` 이 수십 줄, 부팅 연속 실패 (§11.119)
   - usbreset 으로 안 풀린다 (USB 링크만 다시 맺음). 보드 크레이트 전원 재투입(사람, PC 재부팅으로는 안 됨) -> NOTICE_CODE_RUN.sh -> usbreset 2 회 -> 확인 런.
5. `Fail to align DRAM` (is aligned < 8), 계수는 나올 수 있음 (§11.130 · §11.171 · §11.208)
   - 계수가 나와도 DRAM 이 맞은 것이 아니다. usbreset 을 정렬될 때까지(보통 2~3 회) -> 확인 런의 `is aligned` 8 줄.
   - 감시자 pkill 복구 뒤, 전원 재투입 뒤에 잘 난다.
6. 런 exit 2 인데 DAQ 로그 USB 오류 0
   - dmesg 의 OOM / 스왑부터 (§11.208 · §11.252). 다른 계정·분석 배치가 메모리를 다 쓰면 rcterm 이 소켓을 잃는다.
   - OOM 이면 anon-rss 로 누구인지. 무거운 계산은 메모리 상한 scope 안에서 (§8). 새 런의 DRAM 검사(감시자 pkill 뒤 미정렬 가능).
7. /scratch 미마운트 (chain_down)
   - 수집은 /Data_ssd 라 급하지 않다 (며칠은 버팀).
   - 저장소 링크가 IPv4 로만 죽고 IPv6 는 살아 있으면 서버의 같은 IP 중복을 의심. /scratch 가 안 붙으면 사용자에게 "저장소 서버에서 10.0.0.11 로 잘못 설정된 이더넷 프로파일을 지워 달라" 고 요청 (§11.225, 10.0.0.11 은 이 PC 주소). IPv6 링크로컬 임시 마운트 가능 (§11.220).
   - 마운트 뒤 postrun · dataflow pane 재기동.
8. rate_low (하한 아래)
   - HV 먼저 (09-01 에 0 Hz 원인이 HV 였는데 보드 진단에 30 분 헛씀, §11.131), 그 다음 DAQ 로그 LIBUSB · TCB DRAM 정렬. 문턱을 너무 올렸는지 (threshold-changes.log).
9. trigger_fault (faultwatch, 트리거 다중도 고장 의심, §11.246)
   - 재초기화 전에 TCB·SADC 레지스터 줄과 `scripts/faultwatch.sh --status` 를 남긴다 -> usbreset 만 -> 확인 런 -> 안 풀리면 NOTICE_CODE_RUN.sh 만 (사람 확인) -> 확인 런.
   - 런 교체(설정 재기록)만으로는 안 풀렸다. 12-06 은 NOTICE + usbreset 3 회로 풀림.
10. watchdog_stale (cron 감시가 멎음)
   - `scripts/chainwatch.sh --status` 의 감시의 감시 표, 그 스크립트 로그 끝, `fuser -v <잠금 파일>` (알람 루프가 잠금 fd 를 물려받은 12-25 사고, §11.251), `crontab -l`, cron 환경 재현 (`cd / && env -i ...`).
11. host_rebooted / daq_idle
   - PC 만 켜졌다고 수집을 띄우지 말 것. 순서 : 저장소 IPv4 · /scratch -> HV 망("프로파일 1") -> 보드 전원(PDU, TCB 먼저) -> NOTICE_CODE_RUN.sh -> usbreset 2 회 -> 확인 런(is aligned 8) -> GECO HV 채널 출력 ON -> `scripts/daq-tmux.sh --start` (§11.225).
   - 일부러 세운 것이면 `touch /Data_ssd/LOG/chainwatch.hold`.
12. 자료 품질 dq_alarm / dq_intermittent (scripts/dqwatch.sh, '기준과 다르다' 는 뜻이지 원인이 아님)
   - FADC 파형 지표(f_tail · f_es · f_w50 · f_shape · f_base ...) : 신호 경로(커넥터 · 케이블 · 종단 · 분배기) / FADC 입력단 / PMT 베이스. 가르는 법 : FADC 입력에서 두 PMT 케이블 맞바꿈 (§11.259 · §11.262).
   - `s_off50` · `s_off_med` (한 채널) : 케이블 접촉 (12-08 · 12-19 PMT 33, §11.248 · §11.250) / 빛샘 (§11.226) / 기준선 이동 / 문턱 변경. 현장 재체결은 chainwatch.hold 먼저.
   - `s_tofs` (한 채널이 약 +200 ns 늦고 신호가 0.3 배) : H7195 뒷면의 Dynode 단자에 꽂힘 -> 가운데 BNC(Anode output 1) (§11.248).
   - `s_swap` · `s_pair` : 입력 케이블 뒤바뀜 (12-03 PMT 1 <-> 11, §11.245) / 짝 PMT 한쪽의 잡음.
   - `s_tag_med` · `s_ineff` : HV 저하 / 광결합 / 짝 PMT 의 잡음이 표본을 흐림 (11-19 PMT 17 알림은 짝 PMT 16 의 잡음, §11.262 ⑥). Type B 채널은 표본이 작아 창 값이 크게 흔들린다.
   - `g_nlow` · `g_rate` : 트리거 다중도 고장 (위 9).
   - `g_unread` · `g_empty` : 후처리 실패 / 깨진 PRD.
   - dq_intermittent : 굳기 전의 간헐 접촉 불량일 수 있다 (06-14 PMT A 는 14:36 · 16:04 에 나타났다 사라진 뒤 19:41 부터 굳음). 그날 안에 사용자에게 보고.
   - 하드웨어를 방금 만졌으면 그 작업이 바꾼 것. 의도한 변화면 사용자 확인 뒤 `--bless`, 알려진 문제면 `--ack`(사용자 결정).
13. disk_low : dataflow 가 도는지 (`scripts/chainwatch.sh --status`). 경희대 서버의 데이터는 절대 지우지 않는다.

## 하지 말 것 (공통)
- `pgrep -f` · `pkill` · `kill -9` 로 DAQ 를 죽이지 말 것 (쓰기 도중 죽으면 파일 손상). 고아 정리는 `scripts/killdaq.sh -b /home/frontend/DAQ/DAQ_cup/install/bin`.
- `src/usbreset` 을 수집 중에 돌리지 말 것 (인자 없이 실행하면 그 자리에서 보드 3 개를 리셋, `--help` 없음).
- NOTICE_CODE_RUN.sh 를 수집 중에 돌리지 말 것.
- 감시자 TERM 을 hold 없이 하지 말 것. postrun pane 에서 C-c 를 누르지 말 것 (반쪽 Merged).
- 경희대(khu) 서버의 자료를 지우거나 옮기지 말 것.
