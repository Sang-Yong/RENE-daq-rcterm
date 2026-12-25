// ---------------------------------------------------------------------------
//  RenePrdSingles.h - production 산출물(PRD)에서 곧바로 'clean single' 목록을
//                     만든다. 분석 쪽 Step1 + Step2 에 해당하는 부분이다.
//
//  왜 있나
//     예전 BuildPairSummary.C 는 /scratch/junkyo/SampleFiles 의 Step2/Step3
//     산출물을 읽었다. 그러면 저쪽이 그 런을 아직 안 돌렸을 때 이 표가 멈춘다
//     (실제로 2026-08-18 에 1단계는 4291 까지 갔는데 2단계는 4240 에서 멎어
//     있었다). **production 이 끝난 PRD 만 있으면 되도록** 입력을 옮겼다.
//
//  무엇을 읽나  ★ 여기가 정본이다
//     <root>/RAW/<NNNNNN>/PRD/PRD_<NNNNNN>.<SSSSS>.root  : TTree "Event"
//     root 는 여러 곳을 순서대로 찾는다 (dataflow 가 런을 옮기기 때문이다) --
//     /Data_ssd/RAW -> /data/RAW -> /scratch/RAW.
//
//  ---- 물리는 베끼지 않고 분석 코드를 그대로 include 한다 ----
//  파형 -> NPE 변환(GetPed/GetBinAbove/GetQsum/GetSaturation), 보정 상수,
//  컷 값은 전부 분석 쪽 essential 의 것을 쓴다. 여기에 베껴 두면 저쪽이
//  바꿨을 때 이 표만 조용히 틀린 값이 된다 (CLAUDE.md §5.8 과 같은 이유).
//  경로와 md5 대조는 ana-header.sh 가 한다 -- RENE_ANA_DIR · RENE_ANA_HELPERS · RENE_COND.
//  등록된 판 : ops (운영 표 재현, 기본) · frozen (커밋 8b15280, 메인 분석 기준선).
//
//  재현하는 것 (AnalysisStep1.C / AnalysisStep2.C 의 규칙 그대로)
//     1. globalTime = TCBTRGTime + offset.  TCB 시계가 되감기면 offset 보정.
//        carry 는 **런 전체에 이어 간다** -- 서브런마다 0 부터 다시 세면
//        서브런 경계를 넘는 coincidence 창이 깨진다.
//     2. muon veto : SADC 패널 15개 중 위/아래가 함께 켜진 것이 있으면 veto.
//     3. FADC ch0, ch1 파형을 적분해 NPE 를 얻는다 (target 두 PMT).
//     4. Step2 컷 순서대로 버린다 -- muon -> after-muon(dt < veto_cut) ->
//        saturation. 순서를 바꾸면 각 범주의 수가 달라진다.
//     5. 남은 것 중 (q0<5 && q1<5) 를 버리고 q0+q1 > thr 인 것만 single 로
//        남긴다 (essential/Step2Reader.h 의 LoadCleanSingles 와 같은 규칙).
//
//  ---- 서브런 캐시 ----
//  파형을 읽는 것이 비싸다 (실측 : 로컬 NVMe 1.1 s/서브런, /scratch 14.6 s).
//  그래서 서브런마다 single 목록만 작은 ROOT 파일로 남긴다. 24시간 런이면
//  1440개, 런당 약 150 MB 다. 두 번째 실행부터는 파형을 다시 읽지 않는다.
//  캐시에는 그때 쓴 문턱과 veto 창을 같이 적어 두고, 값이 바뀌면 무시한다.
// ---------------------------------------------------------------------------
#ifndef RENE_PRD_SINGLES_H
#define RENE_PRD_SINGLES_H

//  분석 코드의 두 파일을 통째로 include 한다. `#include MACRO "..."` 는
//  이어 붙지 않으므로 경로를 하나씩 통째로 둔다.
//  경로는 ana-header.sh 가 대조한 뒤 ReneAnaPaths.gen.h 에 적는다 (래퍼가 부른다).
//  판이 바뀌면 래퍼의 rene_ana_build 가 .so 를 강제로 다시 빌드한다 (ACLiC 의존 검사는
//  __has_include 로 감싼 이 헤더를 못 잡는다).
//  래퍼 없이 매크로를 직접 돌리면 아래 기본값(frozen, 커밋 8b15280) 을 쓴다 -- 래퍼의 기본(ops)과 다르다.
#ifdef __has_include
#  if __has_include("ReneAnaPaths.gen.h")
#    include "ReneAnaPaths.gen.h"
#  endif
#endif
#ifndef RENE_ANA_HELPERS
#define RENE_ANA_HELPERS "/home/frontend/DAQ/ana-frozen/essential-8b15280/essential/helper_functions.cc"
#endif
#ifndef RENE_COND_HEADER
#define RENE_COND_HEADER "/home/frontend/DAQ/ana-frozen/essential-8b15280/essential/AnalysisCondition.h"
#endif

#include <TChain.h>
#include <TFile.h>
#include <TObjString.h>
#include <TString.h>
#include <TSystem.h>
#include <TSystemDirectory.h>
#include <TSystemFile.h>
#include <TTree.h>

#include <algorithm>
#include <cmath>
#include <cstdio>
#include <string>
#include <vector>

//  파형 -> NPE 와 브랜치 연결. 전역 Fbit/Sbit/FFwaveform/tcbtrgTime 등을 준다.
#include RENE_ANA_HELPERS
//  컷 상수, SetChannel(), S1S2_Candidate, EventID.
#include RENE_COND_HEADER

//  Step1 의 CHARGE_TO_NPE 와 같은 값이어야 한다 (AnalysisStep1.C:23).
//  저쪽은 static const 라 include 로 가져올 수 없어 여기 둔다. 바뀌면
//  두 곳을 함께 고칠 것.
static const double kChargeToNpe = 1.6 * 0.7;   // pC per NPE (gain 0.7)

// ---------------------------------------------------------------------------
//  런을 이어 가는 상태. AnalysisStep1.C 의 TimeCarry 와 같은 뜻이다.
struct ReneCarry {
   double timeOffset   = 0;
   double prevTrigTime = 0;
   double muonTime     = 0;
   bool   started      = false;
};

//  서브런 하나를 처리하고 나온 것
struct ReneSubrunStat {
   int       subrun   = -1;
   long long nIn      = 0;   // PRD 이벤트 수
   long long nMuon    = 0;   // muon veto 로 버린 것
   long long nAfterMu = 0;   // veto 창 안이라 버린 것
   long long nSat     = 0;   // 포화라 버린 것
   long long nClean   = 0;   // Step2 를 통과한 것
   long long nSingle  = 0;   // 그 중 문턱 위 (페어링에 쓰는 것)
   double    tStart   = -1;  // [us] 런 시작을 0 으로 한 시각
   double    tEnd     = -1;
   double    liveSec  = 0;   // (tEnd - tStart) / 1e6
   bool      ok       = false;
};

//  DST 용 뮤온 한 건. pe 는 target(ch0+ch1) NPE 합 -- FADC 신호가 없는
//  순수 veto 뮤온은 -1 이다 (target 을 지나지 않은 뮤온은 Li/He 의
//  '샤워링' 판정 대상이 아니다). sat 은 포화 여부.
struct ReneMuon {
   Int_t    sub  = -1;
   Double_t t_us = 0;
   Float_t  pe   = -1;
   Char_t   sat  = 0;
};

//  DST 용 '포화 사건' 한 건 (스키마 2, 배경 레시피 v2 스펙 §2). muon ·
//  after-muon 은 통과했는데 **포화라서 clean single 에서 버린** 사건이다.
//  pe 는 잘린 파형의 적분값이라 실제보다 작은 **하한**이다. fast-n
//  사이드밴드(prompt 12 MeV 이상)는 실측 93 % 가 포화라, 이것을 함께 세지
//  않으면 사이드밴드가 표본의 7 % 로 만든 값이 된다.
struct ReneSat {
   Int_t    sub  = -1;
   Double_t t_us = 0;
   Float_t  pe   = 0;
};

//  PSD 꼬리 시작 : 채널별 피크에서 이만큼 뒤부터 적분창 끝까지. 2 ns/샘플이라
//  20 샘플 = 40 ns. AmBe run 4221 실측에서 40/60/80/100 ns 중 40 ns 가 분리력이
//  가장 컸다(FoM 0.53 -- 약하다. 사건별 컷이 아니라 런 단위 통계량으로 쓴다).
static const int kRenePsdTailSamples = 20;

// ---------------------------------------------------------------------------
static TString ReneRunStr(int run) { return TString::Format("%06d", run); }

//  런 디렉터리를 여러 root 에서 찾는다. 앞에 오는 것이 이긴다 --
//  기본 순서가 /Data_ssd -> /data -> /scratch 인 이유는 속도다(위 주석).
//  roots 는 ':' 로 나눈 목록.
inline TString ReneFindRunDir(int run, const TString &roots) {
   TString runS = ReneRunStr(run);
   TString list = roots;
   TObjArray *parts = list.Tokenize(":");
   TString found = "";
   for (int i = 0; i < parts->GetEntries(); ++i) {
      TString r = ((TObjString *)parts->At(i))->GetString();
      r = r.Strip(TString::kBoth);
      if (r.IsNull()) continue;
      if (!r.EndsWith("/")) r += "/";
      TString pdir = r + runS + "/PRD/";
      if (!gSystem->AccessPathName(pdir)) { found = r + runS + "/"; break; }
   }
   delete parts;
   return found;
}

//  PRD 디렉터리에서 서브런 번호를 모은다.
inline std::vector<int> ReneListSubruns(const TString &runDir, int run) {
   std::vector<int> out;
   TString pdir = runDir + "PRD/";
   TString pref = "PRD_" + ReneRunStr(run) + ".";
   TSystemDirectory d("d", pdir);
   TList *files = d.GetListOfFiles();
   if (!files) return out;
   TIter next(files);
   TSystemFile *sf;
   while ((sf = (TSystemFile *)next())) {
      TString nm = sf->GetName();
      if (sf->IsDirectory()) continue;
      if (!nm.BeginsWith(pref) || !nm.EndsWith(".root")) continue;
      TString num = nm(pref.Length(), 5);
      if (!num.IsDigit()) continue;
      out.push_back(num.Atoi());
   }
   delete files;
   std::sort(out.begin(), out.end());
   return out;
}

// ---------------------------------------------------------------------------
//  SADC 패널 muon veto. AnalysisStep1.C 의 isMuonVeto 와 같다.
inline bool ReneIsMuonVeto(const int *Sbit_) {
   for (int panel = 0; panel < 15; ++panel)
      if (Sbit_[2 * panel] && Sbit_[2 * panel + 1]) return true;
   return false;
}

//  ---- 강한 veto (2026-09-14, 사용자 지시 "PMT 하나의 신호라도 검출되면 veto") ----
//  gReneMuonMode  0 = 패널 위/아래 동시 (분석 코드 그대로. 기본)
//                 1 = veto PMT 30 개 중 하나라도 트리거 비트가 켜졌으면 veto
//                 2 = 1 또는 어느 채널의 S_ADC 가 gReneMuonAdcCut 을 넘으면 veto (문턱 아래 신호까지)
//  실측 (run 4345 sub 100, 60 s) : 패널 AND 51,869 · 비트 하나라도 53,086 (+2.3 %) · 타겟만 남는 10,911 중 S_ADC>50 인 것 617 (5.7 %)
//  ★ 기본 0 이면 옛 결과와 바이트 단위로 같다 (legacy 패리티 게이트). 1·2 는 dst_m<mode>/ · cache_m<mode>/ 로 따로 만든다.
static int gReneMuonMode   = 0;
static int gReneMuonAdcCut = 50;
//  ★ mode 2 의 함정 (2026-09-15 실측) : pedestal 이 컷 위로 올라간 채널이 있으면 모든 사건이 '뮤온' 이 돼 single 이 사라진다.
//    run 4237 sub 3000~7200 은 ch7 이 100 % (single 0), 4286·4288 은 ch29 가 82 % (single −80 %), 4302 는 ch29 21 % (−30 %).
//    그래서 서브런마다 먼저 채널별로 '트리거 비트가 꺼진 사건 중 S_ADC > 컷인 비율' 을 재고, gReneAdcNoiseFrac 보다 크면
//    그 서브런의 ADC 판정에서 그 채널을 뺀다 (비트 판정은 그대로). 정상 채널은 이 비율이 몇 % 다 (run 4313~4347 : 전 채널 < 5 %).
static double   gReneAdcNoiseFrac = 0.10;
static bool     gReneAdcMask[30] = {true, true, true, true, true, true, true, true, true, true, true, true, true, true, true,
                                    true, true, true, true, true, true, true, true, true, true, true, true, true, true, true};
static int      gReneAdcExclSub = 0;      // 채널을 뺀 서브런 수 (BuildMonitorDst 가 런마다 0 으로 되돌린다)
static unsigned gReneAdcExclCh  = 0;      // 뺀 채널의 합집합 (비트)
template <class T>
inline bool ReneIsMuonVetoMode(const int *Sbit_, const T *Sadc_) {
   if (gReneMuonMode == 0) return ReneIsMuonVeto(Sbit_);
   for (int ch = 0; ch < 30; ++ch) if (Sbit_[ch]) return true;
   if (gReneMuonMode >= 2 && Sadc_) for (int ch = 0; ch < 30; ++ch) if (gReneAdcMask[ch] && (int)Sadc_[ch] > gReneMuonAdcCut) return true;
   return false;
}
//  서브런 하나의 S_ADC · S_Triggered 만 읽어 채널별 잡음 비율을 재고 gReneAdcMask 를 채운다. 뺀 채널 수를 돌려준다.
inline int ReneScanAdcNoise(const TString &prdPath, int cut, double frac) {
   for (int ch = 0; ch < 30; ++ch) gReneAdcMask[ch] = true;
   TChain c("Event");
   if (c.Add(prdPath) == 0) return 0;
   c.SetBranchStatus("*", 0); c.SetBranchStatus("S_ADC", 1); c.SetBranchStatus("S_Triggered", 1);
   Int_t adc[30], bit[30];
   c.SetBranchAddress("S_ADC", adc); c.SetBranchAddress("S_Triggered", bit);
   Long64_t n = c.GetEntries(); long long off[30] = {0}, over[30] = {0};
   for (Long64_t i = 0; i < n; ++i) {
      c.GetEntry(i);
      for (int ch = 0; ch < 30; ++ch) if (!bit[ch]) { off[ch]++; if (adc[ch] > cut) over[ch]++; }
   }
   int nExcl = 0;
   for (int ch = 0; ch < 30; ++ch)
      if (off[ch] >= 100 && (double)over[ch] / off[ch] > frac) { gReneAdcMask[ch] = false; gReneAdcExclCh |= (1u << ch); nExcl++; }
   if (nExcl) gReneAdcExclSub++;
   return nExcl;
}

//  FADC 채널 하나의 NPE. 신호가 없으면 -999 (Step1 의 기본값과 같다).
//  포화 여부는 saturate 에 OR 로 얹는다.
inline double ReneChannelNpe(int ch, int timeWindow, bool &saturate) {
   if (Fbit[ch] == 0 || !FFwaveform[ch]) return -999.0;
   double ped = GetPed(FFwaveform[ch], 0, PEDESTAL_RANGE);
   auto thr = GetBinAbove(FFwaveform[ch], 0, timeWindow, ped, Fthr[ch]);
   int thrTime = thr.second;
   if (thrTime < 0) return -999.0;
   int sIdx = std::max(0, thrTime - 10);
   int eIdx = std::min((int)FFwaveform[ch]->size(), thrTime + 240);
   double integral  = GetQsum(FFwaveform[ch], sIdx, eIdx, ped);
   double charge_pC = DT_NS * ((DYNAMIC_RANGE / RESOLUTION) * integral) / IMPEDANCE;
   if (GetSaturation(FFwaveform[ch])) saturate = true;
   return charge_pC / kChargeToNpe;
}

//  PSD 재료. 채널 하나의 적분창(문턱-10 .. 문턱+240 샘플)에서 전체 적분과
//  '피크 + tailSamples 이후' 적분을 tot/tail 에 **더한다** (두 채널을 합쳐
//  하나의 꼬리비율을 만들기 위해서다). 신호가 없으면 아무것도 더하지 않는다.
//  적분 범위·페데스탈은 ReneChannelNpe 와 같아야 한다 -- 같은 파형을 같은
//  창으로 잘라야 tail/tot 이 뜻을 갖는다.
inline void ReneChannelTail(int ch, int timeWindow, int tailSamples,
                            double &tot, double &tail) {
   if (Fbit[ch] == 0 || !FFwaveform[ch]) return;
   double ped = GetPed(FFwaveform[ch], 0, PEDESTAL_RANGE);
   auto thr = GetBinAbove(FFwaveform[ch], 0, timeWindow, ped, Fthr[ch]);
   int thrTime = thr.second;
   if (thrTime < 0) return;
   int sIdx = std::max(0, thrTime - 10);
   int eIdx = std::min((int)FFwaveform[ch]->size(), thrTime + 240);
   auto mx = GetMax(FFwaveform[ch], sIdx, eIdx, ped);
   int tIdx = std::min(eIdx, mx.second + tailSamples);
   tot  += GetQsum(FFwaveform[ch], sIdx, eIdx, ped);
   tail += GetQsum(FFwaveform[ch], tIdx, eIdx, ped);
}

// ---------------------------------------------------------------------------
//  캐시 파일 경로
inline TString ReneCachePath(const TString &cacheDir, int run, int sub) {
   return TString::Format("%ssingles_%s_%05d.root",
                          cacheDir.Data(), ReneRunStr(run).Data(), sub);
}

//  캐시를 읽는다. thr / vetoCut 이 다르면 못 쓰는 것으로 본다.
inline bool ReneLoadCache(const TString &path, double thr, double vetoCutUs,
                          std::vector<S1S2_Candidate> &out, ReneCarry &carry,
                          ReneSubrunStat &st) {
   if (gSystem->AccessPathName(path)) return false;
   TFile *f = TFile::Open(path, "READ");
   if (!f || f->IsZombie()) { if (f) f->Close(); return false; }
   TTree *tS = (TTree *)f->Get("T_State");
   TTree *tE = (TTree *)f->Get("T_Singles");
   if (!tS || !tE || tS->GetEntries() < 1) { f->Close(); return false; }

   Double_t c_off, c_prev, c_muon, c_thr, c_veto, c_start, c_end;
   Int_t    c_started, c_sub;
   Long64_t c_in, c_mu, c_after, c_sat, c_clean, c_single;
   tS->SetBranchAddress("subrun",      &c_sub);
   tS->SetBranchAddress("time_offset", &c_off);
   tS->SetBranchAddress("prev_trig",   &c_prev);
   tS->SetBranchAddress("muon_time",   &c_muon);
   tS->SetBranchAddress("started",     &c_started);
   tS->SetBranchAddress("thr_npe",     &c_thr);
   tS->SetBranchAddress("veto_us",     &c_veto);
   tS->SetBranchAddress("t_start",     &c_start);
   tS->SetBranchAddress("t_end",       &c_end);
   tS->SetBranchAddress("n_in",        &c_in);
   tS->SetBranchAddress("n_muon",      &c_mu);
   tS->SetBranchAddress("n_aftermu",   &c_after);
   tS->SetBranchAddress("n_sat",       &c_sat);
   tS->SetBranchAddress("n_clean",     &c_clean);
   tS->SetBranchAddress("n_single",    &c_single);
   tS->GetEntry(0);

   //  문턱이나 veto 창이 달라졌으면 이 캐시는 다른 조건의 것이다.
   if (std::fabs(c_thr - thr) > 1e-6 || std::fabs(c_veto - vetoCutUs) > 1e-6) {
      f->Close();
      return false;
   }

   Int_t    e_evt, e_sub;
   Double_t e_t;
   Float_t  e_pe;
   tE->SetBranchAddress("evt_id", &e_evt);
   tE->SetBranchAddress("sub_id", &e_sub);
   tE->SetBranchAddress("t_us",   &e_t);
   tE->SetBranchAddress("pe",     &e_pe);
   Long64_t n = tE->GetEntries();
   for (Long64_t i = 0; i < n; ++i) {
      tE->GetEntry(i);
      out.push_back({e_evt, e_sub, e_t, (double)e_pe});
   }

   carry.timeOffset   = c_off;
   carry.prevTrigTime = c_prev;
   carry.muonTime     = c_muon;
   carry.started      = (c_started != 0);

   st = ReneSubrunStat();
   st.subrun  = c_sub;
   st.nIn     = c_in;     st.nMuon   = c_mu;     st.nAfterMu = c_after;
   st.nSat    = c_sat;    st.nClean  = c_clean;  st.nSingle  = c_single;
   st.tStart  = c_start;  st.tEnd    = c_end;
   st.liveSec = (c_end > c_start) ? (c_end - c_start) * 1e-6 : 0.0;
   st.ok      = true;

   f->Close();
   return true;
}

//  확장 캐시에서 T_Muons 만 읽는다. 없으면 false -- 확장 전 캐시라는
//  뜻이고, 그 서브런은 파형에서 다시 만들어야 한다.
inline bool ReneLoadCacheMuons(const TString &path,
                               std::vector<ReneMuon> &out) {
   if (gSystem->AccessPathName(path)) return false;
   TFile *f = TFile::Open(path, "READ");
   if (!f || f->IsZombie()) { if (f) f->Close(); return false; }
   TTree *tM = (TTree *)f->Get("T_Muons");
   if (!tM) { f->Close(); return false; }
   Int_t m_sub; Double_t m_t; Float_t m_pe; Char_t m_sat;
   tM->SetBranchAddress("sub_id", &m_sub);
   tM->SetBranchAddress("t_us",   &m_t);
   tM->SetBranchAddress("pe",     &m_pe);
   tM->SetBranchAddress("sat",    &m_sat);
   Long64_t n = tM->GetEntries();
   for (Long64_t i = 0; i < n; ++i) {
      tM->GetEntry(i);
      out.push_back({m_sub, m_t, m_pe, m_sat});
   }
   f->Close();
   return true;
}

//  스키마 2 캐시의 나머지 -- T_Singles 의 psd 열과 T_Sat 트리 -- 를 읽는다.
//  둘 중 하나라도 없으면 false (스키마 1 캐시라는 뜻. 그 서브런은 파형에서
//  다시 만든다). psd 는 ReneLoadCache 가 채운 single 과 **같은 순서·개수**로
//  덧붙는다 -- 두 벡터의 인덱스가 곧 짝이다.
inline bool ReneLoadCacheExtra(const TString &path, std::vector<Float_t> &psd,
                               std::vector<ReneSat> &sats) {
   if (gSystem->AccessPathName(path)) return false;
   TFile *f = TFile::Open(path, "READ");
   if (!f || f->IsZombie()) { if (f) f->Close(); return false; }
   TTree *tE = (TTree *)f->Get("T_Singles");
   TTree *tX = (TTree *)f->Get("T_Sat");
   if (!tE || !tX || !tE->GetBranch("psd")) { f->Close(); return false; }
   Float_t e_psd = -1;
   tE->SetBranchStatus("*", 0);
   tE->SetBranchStatus("psd", 1);
   tE->SetBranchAddress("psd", &e_psd);
   Long64_t n = tE->GetEntries();
   for (Long64_t i = 0; i < n; ++i) { tE->GetEntry(i); psd.push_back(e_psd); }
   Int_t x_sub; Double_t x_t; Float_t x_pe;
   tX->SetBranchAddress("sub_id", &x_sub);
   tX->SetBranchAddress("t_us",   &x_t);
   tX->SetBranchAddress("pe",     &x_pe);
   Long64_t m = tX->GetEntries();
   for (Long64_t i = 0; i < m; ++i) { tX->GetEntry(i); sats.push_back({x_sub, x_t, x_pe}); }
   f->Close();
   return true;
}

inline void ReneSaveCache(const TString &path, double thr, double vetoCutUs,
                          const std::vector<S1S2_Candidate> &sing, size_t first,
                          const ReneCarry &carry, const ReneSubrunStat &st,
                          const std::vector<ReneMuon> *muons = nullptr,
                          size_t muFirst = 0,
                          const std::vector<Float_t> *psd = nullptr,
                          const std::vector<ReneSat> *sats = nullptr,
                          size_t satFirst = 0) {
   //  임시 이름으로 쓰고 마지막에 옮긴다. 도중에 끊겨도 잘린 파일이 최종
   //  이름을 차지하지 않는다 (postrun.sh 가 rsync 로 하는 것과 같은 이유).
   TString tmp = path + ".tmp";
   TFile *f = TFile::Open(tmp, "RECREATE");
   if (!f || f->IsZombie()) { if (f) f->Close(); return; }

   //  psd 는 sing 과 같은 길이여야 한다 (인덱스가 짝). 어긋나면 스키마 2 로
   //  쓰지 않는다 -- 잘못된 짝을 조용히 저장하는 것보다 스키마 1 로 남겨
   //  다음에 다시 만들게 하는 편이 낫다.
   const bool withPsd = psd && psd->size() == sing.size();
   TTree *tE = new TTree("T_Singles", "clean singles above threshold");
   Int_t    e_evt = 0, e_sub = 0;
   Double_t e_t = 0;
   Float_t  e_pe = 0, e_psd = -1;
   tE->Branch("evt_id", &e_evt);
   tE->Branch("sub_id", &e_sub);
   tE->Branch("t_us",   &e_t);
   tE->Branch("pe",     &e_pe);
   if (withPsd) tE->Branch("psd", &e_psd);
   for (size_t i = first; i < sing.size(); ++i) {
      e_evt = sing[i]._evt_id; e_sub = sing[i]._sub_id;
      e_t   = sing[i]._t_us;   e_pe  = (Float_t)sing[i]._pe_sum;
      if (withPsd) e_psd = (*psd)[i];
      tE->Fill();
   }
   if (withPsd && sats) {
      TTree *tX = new TTree("T_Sat", "saturated events that passed the muon cuts (for DST)");
      Int_t x_sub = 0; Double_t x_t = 0; Float_t x_pe = 0;
      tX->Branch("sub_id", &x_sub);
      tX->Branch("t_us",   &x_t);
      tX->Branch("pe",     &x_pe);
      for (size_t i = satFirst; i < sats->size(); ++i) {
         x_sub = (*sats)[i].sub; x_t = (*sats)[i].t_us; x_pe = (*sats)[i].pe;
         tX->Fill();
      }
      f->cd(); tX->Write();
   }

   TTree *tS = new TTree("T_State", "carry-over and per-subrun counts");
   Int_t    c_sub = st.subrun, c_started = carry.started ? 1 : 0;
   Double_t c_off = carry.timeOffset, c_prev = carry.prevTrigTime;
   Double_t c_muon = carry.muonTime, c_thr = thr, c_veto = vetoCutUs;
   Double_t c_start = st.tStart, c_end = st.tEnd;
   Long64_t c_in = st.nIn, c_mu = st.nMuon, c_after = st.nAfterMu;
   Long64_t c_sat = st.nSat, c_clean = st.nClean, c_single = st.nSingle;
   tS->Branch("subrun",      &c_sub);
   tS->Branch("time_offset", &c_off);
   tS->Branch("prev_trig",   &c_prev);
   tS->Branch("muon_time",   &c_muon);
   tS->Branch("started",     &c_started);
   tS->Branch("thr_npe",     &c_thr);
   tS->Branch("veto_us",     &c_veto);
   tS->Branch("t_start",     &c_start);
   tS->Branch("t_end",       &c_end);
   tS->Branch("n_in",        &c_in);
   tS->Branch("n_muon",      &c_mu);
   tS->Branch("n_aftermu",   &c_after);
   tS->Branch("n_sat",       &c_sat);
   tS->Branch("n_clean",     &c_clean);
   tS->Branch("n_single",    &c_single);
   tS->Fill();

   if (muons) {
      TTree *tM = new TTree("T_Muons", "muon veto events (for DST)");
      Int_t    m_sub = 0; Double_t m_t = 0; Float_t m_pe = -1; Char_t m_sat = 0;
      tM->Branch("sub_id", &m_sub);
      tM->Branch("t_us",   &m_t);
      tM->Branch("pe",     &m_pe);
      tM->Branch("sat",    &m_sat);
      for (size_t i = muFirst; i < muons->size(); ++i) {
         m_sub = (*muons)[i].sub; m_t = (*muons)[i].t_us;
         m_pe  = (*muons)[i].pe;  m_sat = (*muons)[i].sat;
         tM->Fill();
      }
      f->cd(); tM->Write();
   }

   f->cd(); tE->Write(); tS->Write(); f->Close();
   gSystem->Rename(tmp, path);
}

// ---------------------------------------------------------------------------
//  서브런 하나를 파형부터 처리한다. single 을 sing 뒤에 덧붙이고 carry 를
//  갱신한다. AnalysisStep1.C + AnalysisStep2.C 의 순서를 그대로 따른다.
inline ReneSubrunStat ReneProcessSubrun(const TString &prdPath, int sub, double thr,
                                        double vetoCutUs, ReneCarry &carry,
                                        std::vector<S1S2_Candidate> &sing,
                                        std::vector<ReneMuon> *muons = nullptr,
                                        std::vector<Float_t> *psd = nullptr,
                                        std::vector<ReneSat> *sats = nullptr) {
   //  psd 를 주면 single 하나마다 꼬리비율을 하나씩 **같은 순서로** 덧붙인다.
   //  sats 를 주면 포화라 버린 사건을 따로 모은다. 둘 다 single 의 개수·순서·
   //  pe 에는 손대지 않는다 -- legacy 패리티가 그것에 걸려 있다.
   ReneSubrunStat st;
   st.subrun = sub;

   TChain chain("Event");
   if (chain.Add(prdPath) == 0) return st;

   chain.SetBranchStatus("*", 0);
   chain.SetBranchStatus("F_Triggered", 1);
   chain.SetBranchStatus("S_Triggered", 1);
   if (gReneMuonMode >= 2) chain.SetBranchStatus("S_ADC", 1);
   chain.SetBranchStatus("F_Waveform_*", 1);
   chain.SetBranchStatus("TCBTRGTime", 1);
   chain.SetBranchStatus("F_THR", 1);
   chain.SetBranchStatus("F_NDP", 1);
   setbranch(&chain);

   Long64_t n = chain.GetEntries();
   if (n == 0) return st;
   if (gReneMuonMode >= 2) ReneScanAdcNoise(prdPath, gReneMuonAdcCut, gReneAdcNoiseFrac);   // pedestal 이 컷 위인 채널을 이 서브런에서 뺀다

   chain.GetEntry(0);
   const int timeWindow = Fndp[0];

   bool firstSet = false;
   for (Long64_t i = 0; i < n; ++i) {
      initializing();
      chain.GetEntry(i);

      //  --- Step1 : 시각 풀기 ---
      if (!carry.started) { carry.timeOffset -= tcbtrgTime; carry.started = true; }
      if (tcbtrgTime < carry.prevTrigTime) carry.timeOffset += carry.prevTrigTime;
      carry.prevTrigTime = tcbtrgTime;
      double globalTime = tcbtrgTime + carry.timeOffset;   // [ns]

      if (!firstSet) { st.tStart = globalTime * DAQ_NS_TO_US; firstSet = true; }
      st.tEnd = globalTime * DAQ_NS_TO_US;
      st.nIn++;

      //  --- Step1 : muon veto. muonTime 갱신이 dt 계산보다 먼저다 ---
      bool isVeto = ReneIsMuonVetoMode(Sbit, Sadc);
      if (isVeto) carry.muonTime = globalTime;
      double dt_us = (carry.muonTime > 0) ? (globalTime - carry.muonTime) / 1000.0 : -1.0;

      //  --- Step2 컷. 순서를 바꾸면 범주별 수가 달라진다 ---
      if (isVeto) {
         st.nMuon++;
         if (muons) {
            //  target NPE. Fbit==0 이면 ReneChannelNpe 가 -999 를 주므로
            //  '순수 veto 뮤온' 은 pe=-1 로 남는다. 포화돼도 적분값은
            //  낸다 -- 과소평가일 뿐이고 sat 플래그로 구분한다.
            bool msat = false;
            double m0 = ReneChannelNpe(0, timeWindow, msat);
            double m1 = ReneChannelNpe(1, timeWindow, msat);
            ReneMuon mu;
            mu.sub  = sub;
            mu.t_us = globalTime * DAQ_NS_TO_US;
            if (m0 > -900 || m1 > -900)
               mu.pe = (Float_t)((m0 > -900 ? m0 : 0) + (m1 > -900 ? m1 : 0));
            mu.sat  = msat ? 1 : 0;
            muons->push_back(mu);
         }
         continue;
      }
      if (dt_us >= 0 && dt_us < vetoCutUs)   { st.nAfterMu++; continue; }

      bool sat = false;
      double q0 = ReneChannelNpe(0, timeWindow, sat);
      double q1 = ReneChannelNpe(1, timeWindow, sat);
      if (sat) {
         st.nSat++;
         if (sats && (q0 > -900 || q1 > -900)) {
            ReneSat x;
            x.sub  = sub;
            x.t_us = globalTime * DAQ_NS_TO_US;
            x.pe   = (Float_t)((q0 > -900 ? q0 : 0) + (q1 > -900 ? q1 : 0));
            sats->push_back(x);
         }
         continue;
      }
      st.nClean++;

      //  --- Step2Reader 의 LoadCleanSingles 와 같은 규칙 ---
      //  Step2 가 float 로 저장하므로 여기서도 float 로 깎는다. 그래야
      //  경계에 걸친 이벤트에서 결과가 갈리지 않는다.
      float f0 = (float)q0, f1 = (float)q1;
      if (f0 < 5.0f && f1 < 5.0f) continue;
      double pe = (double)f0 + (double)f1;
      if (pe <= thr) continue;

      sing.push_back({(int)i, sub, globalTime * DAQ_NS_TO_US, pe});
      st.nSingle++;
      if (psd) {
         //  두 채널 합의 꼬리비율. 신호가 한쪽뿐이면 그 채널만으로 잰다.
         //  전체 적분이 0 이하(있을 수 없지만)면 -1 = '없음' 관례.
         double tot = 0, tail = 0;
         ReneChannelTail(0, timeWindow, kRenePsdTailSamples, tot, tail);
         ReneChannelTail(1, timeWindow, kRenePsdTailSamples, tot, tail);
         psd->push_back(tot > 0 ? (Float_t)(tail / tot) : (Float_t)-1);
      }
   }

   st.liveSec = (st.tEnd > st.tStart) ? (st.tEnd - st.tStart) * 1e-6 : 0.0;
   st.ok = true;
   return st;
}

// ---------------------------------------------------------------------------
//  런 하나의 clean single 전부. 캐시가 있으면 파형을 다시 읽지 않는다.
//  서브런은 **번호 순서대로** 처리해야 한다 -- carry 가 이어지기 때문이다.
struct ReneRunSingles {
   int    run       = 0;
   TString runDir   = "";
   int    nSubrun   = 0;
   int    nFromCache= 0;
   int    nRead     = 0;
   int    nBad      = 0;
   long long nIn = 0, nMuon = 0, nAfterMu = 0, nSat = 0, nClean = 0;
   double liveSec   = 0;      // Σ 서브런 livetime
   std::vector<S1S2_Candidate> singles;

   double rateLL() const { return liveSec > 0 ? (double)singles.size() / liveSec : -1; }
};

//  progress : 몇 개마다 한 줄 찍을지. 0 이면 조용히.
inline bool ReneLoadRunSingles(int run, const TString &roots, const TString &cacheDir,
                               double thr, double vetoCutUs, int maxSubrun,
                               int progress, ReneRunSingles &out) {
   out = ReneRunSingles();
   out.run = run;
   out.runDir = ReneFindRunDir(run, roots);
   if (out.runDir.IsNull()) {
      printf("  [SKIP] run %d : PRD 디렉터리를 못 찾았다 (%s 아래)\n", run, roots.Data());
      return false;
   }

   std::vector<int> subs = ReneListSubruns(out.runDir, run);
   if (subs.empty()) {
      printf("  [SKIP] run %d : PRD 파일이 없다 (%sPRD/)\n", run, out.runDir.Data());
      return false;
   }
   if (maxSubrun >= 0)
      subs.erase(std::remove_if(subs.begin(), subs.end(),
                                [&](int s) { return s > maxSubrun; }), subs.end());

   gSystem->mkdir(cacheDir, kTRUE);

   ReneCarry carry;
   TString runS = ReneRunStr(run);
   for (size_t k = 0; k < subs.size(); ++k) {
      int sub = subs[k];
      TString cpath = ReneCachePath(cacheDir, run, sub);
      ReneSubrunStat st;
      size_t before = out.singles.size();

      if (!ReneLoadCache(cpath, thr, vetoCutUs, out.singles, carry, st)) {
         //  캐시가 못 쓰는 것이면 그 위치까지 되돌리고 파형에서 다시 만든다
         out.singles.resize(before);
         TString prd = TString::Format("%sPRD/PRD_%s.%05d.root",
                                       out.runDir.Data(), runS.Data(), sub);
         st = ReneProcessSubrun(prd, sub, thr, vetoCutUs, carry, out.singles);
         if (!st.ok) {
            printf("  [WARN] run %d subrun %d : 읽지 못했다\n", run, sub);
            out.nBad++;
            continue;
         }
         ReneSaveCache(cpath, thr, vetoCutUs, out.singles, before, carry, st);
         out.nRead++;
      } else {
         out.nFromCache++;
      }

      out.nSubrun++;
      out.nIn += st.nIn; out.nMuon += st.nMuon; out.nAfterMu += st.nAfterMu;
      out.nSat += st.nSat; out.nClean += st.nClean;
      out.liveSec += st.liveSec;

      if (progress > 0 && ((k + 1) % progress == 0 || k + 1 == subs.size())) {
         printf("\r    run %d : 서브런 %zu/%zu  (캐시 %d / 새로 읽음 %d)  single %zu   ",
                run, k + 1, subs.size(), out.nFromCache, out.nRead, out.singles.size());
         fflush(stdout);
      }
   }
   if (progress > 0) printf("\n");

   //  페어링은 시간 순서를 전제로 한다. 서브런 순서대로 넣었으니 이미 정렬돼
   //  있어야 하지만, 한 서브런이라도 빠지면 어긋날 수 있어 확인 삼아 정렬한다.
   std::sort(out.singles.begin(), out.singles.end());
   return !out.singles.empty();
}

#endif
