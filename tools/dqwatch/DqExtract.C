// 읽기 전용 : 자료 품질 감시 (scripts/dqwatch.sh) 의 추출기.
//   PRD 의 Event 트리만 읽는다 (분석 헤더 · RawObjs 를 include 하지 않는다). 파일을 쓰는 것은 평균 파형 ROOT 뿐.
//   설계 : docs/superpowers/specs/2026-12-27-dqwatch-design.md  3.1   (시제품 /Data_ssd/LOG/harness/20261227_dq-retro/DqProbe.C)
//
// 인자 : run first last prddir group mthrsm wfdir refwf nmaxF [fdcut] [nchunk]
//   묶음 g = sub / group.  first..last 안의 묶음마다 줄을 낸다 (묶음의 앞뒤가 범위 밖이면 범위 안 서브런만 센다)
//   wfdir  ""   이면 평균 파형을 쓰지 않는다.  아니면 wfdir/g<묶음>.root (TH1F wf_c<채널>, 250 표본, 봉우리 = 1)
//   refwf  ""   이면 f_shape 를 내지 않는다.  아니면 그 파일의 wf_c<채널> 과 견준 최대 차
//   nmaxF       서브런마다 FADC 파형을 읽는 사건 상한 (나머지 사건은 SADC · 시각만 읽는다)
//   nchunk      사건이 nmaxF 를 넘는 서브런에서 파형을 읽는 자리를 nchunk 개(기본 50)의 연속 덩어리(각 nmaxF/nchunk 사건)로
//               서브런 전체에 같은 간격으로 편다 (결정적, 난수 없음). 사건이 nmaxF 이하면 전부 읽는다 (예전과 같다).
//               예전 판은 앞 nmaxF 사건만 읽어 서브런 뒤쪽에서 생긴 일그러짐을 못 봤다 (2026-12-27 대조)
//   fdcut       일그러진 사건의 꼬리 몫 컷 (f_dist = 사건별 꼬리 몫 > fdcut 인 사건의 몫, 기본 0.45)
//
// 출력 (탭 구분)
//   MISSING sub · ZOMBIE sub · NOTREE sub                       그 서브런을 못 읽었다
//   B  run grp sub0 sub1 nfiles nev live_s                     묶음 머리 (live_s = 파일 안 사건 간격의 합)
//                                                              못 읽은 파일만 있는 묶음 : nfiles 0, sub0/sub1 = 시도한 범위
//   E  run grp a0 a1                                           묶음 끝 표식 (a0..a1 = 시도한 서브런). 이 줄이 없는 묶음은
//                                                              출력이 도중에 잘린 것 -- dqwatch.sh 가 버리고 다음 회차에 다시 읽는다
//   F  run grp ch metric value n                               FADC 채널
//   S  run grp ch metric value n                               SADC 채널 (ch = 배열 순서 0..29, 짝 = ch^1)
//   G  run grp -1 metric value n                               전체 (g_empty = 사건 0 인 PRD 파일 몫)
//   value 는 숫자, 셀 수 없으면 NA. n = 그 값을 만든 표본 수 (판정의 최소 표본 비교용)
//
// PRD 파형은 4095 - 원시 값이라 pulse 가 + 방향이다. TCBTRGTime 은 ns 이고 2^24 us 마다 되감긴다.
#include "TFile.h"
#include "TTree.h"
#include "TBranch.h"
#include "TH1F.h"
#include "TSystem.h"
#include "TString.h"
#include <vector>
#include <string>
#include <map>
#include <algorithm>
#include <cmath>
#include <cstdio>

namespace dqx {
const int NWF = 250;          // 평균 파형 길이 (앞 가장자리 - 10 부터)
const int MAXCH = 64;
double Q(std::vector<float> v, double p) {
  if (v.empty()) return NAN;
  size_t k = (size_t)(p * (v.size() - 1) + 0.5); if (k >= v.size()) k = v.size() - 1;
  std::nth_element(v.begin(), v.begin() + k, v.end()); return v[k];
}
struct FCh {
  std::vector<float> b20, brms, es, amp, tail, pkd, w50, ampall;
  long nall = 0, nsat = 0, npulseAll = 0, ndist = 0;
  std::vector<double> wf; long nwf = 0;
  FCh() : wf(NWF, 0.) {}
};
struct SCh {
  std::vector<float> offAdc, tagAdc, tofs;
  long noff = 0, noff50 = 0, ntag = 0, ntagOff = 0, non = 0, nonPair = 0;
  std::vector<long> co;           // 자기 켜졌을 때 다른 채널이 켜진 수
  SCh() : co(MAXCH, 0) {}
};
struct Grp {
  int g = -1, s0 = 1 << 30, s1 = -1, nfiles = 0, nempty = 0, nunread = 0, nexp = 0, a0 = 1 << 30, a1 = -1;
  long nev = 0, nevS = 0, nlow = 0, necho = 0, nfmt = 0;
  double live = 0, gapmax = 0;
  long evt[4] = {0, 0, 0, 0};
  FCh F[8]; SCh S[MAXCH]; int nF = 0, nS = 0;
  std::vector<float> bal;
};
void PV(char x, int run, int g, int ch, const char* m, double v, long n) {
  if (std::isfinite(v)) printf("%c\t%d\t%d\t%d\t%s\t%.6g\t%ld\n", x, run, g, ch, m, v, n);
  else printf("%c\t%d\t%d\t%d\t%s\tNA\t%ld\n", x, run, g, ch, m, n);
}
double gFdCut = 0.45;
void Flush(Grp& G, int run, const char* wfdir, TFile* ref) {
  if (G.g < 0) return;
  if (G.nfiles == 0) {
    printf("B\t%d\t%d\t%d\t%d\t0\t0\t0\n", run, G.g, G.a0, G.a1);
    PV('G', run, G.g, -1, "g_unread", G.nexp ? (double)G.nunread / G.nexp : NAN, G.nexp);
    printf("E\t%d\t%d\t%d\t%d\n", run, G.g, G.a0, G.a1);
    fflush(stdout); return;
  }
  printf("B\t%d\t%d\t%d\t%d\t%d\t%ld\t%.3f\n", run, G.g, G.s0, G.s1, G.nfiles, G.nev, G.live);
  PV('G', run, G.g, -1, "g_unread", G.nexp ? (double)G.nunread / G.nexp : NAN, G.nexp);
  const double L = G.live > 0 ? G.live : NAN;
  PV('G', run, G.g, -1, "g_rate", G.nev / L, G.nev);
  PV('G', run, G.g, -1, "g_nlow", G.nevS > 0 ? (double)G.nlow / G.nevS : NAN, G.nevS);
  PV('G', run, G.g, -1, "g_gap", G.gapmax, G.nev);
  for (int k = 1; k <= 3; k++) PV('G', run, G.g, -1, Form("g_evt%d", k), G.nev ? (double)G.evt[k] / G.nev : NAN, G.nev);
  PV('G', run, G.g, -1, "g_fmt", (double)G.nfmt, G.nev);
  // 사건 0 인 PRD 파일 몫 (2026-12-05 run 4474 sub 1134~1439 는 파일은 있는데 비어 있었다)
  PV('G', run, G.g, -1, "g_empty", (double)G.nempty / G.nfiles, G.nfiles);
  // 메아리 : 앞 사건 뒤 (1.5, 3] us 에 온 사건 몫에서 무작위 기대(율 x 1.5 us)를 뺀다
  PV('G', run, G.g, -1, "f_echo", G.nev ? (double)G.necho / G.nev - (G.nev / L) * 1.5e-6 : NAN, G.nev);
  PV('G', run, G.g, -1, "f_bal", Q(G.bal, 0.5), (long)G.bal.size());
  TFile* fo = nullptr;
  if (wfdir && wfdir[0]) fo = TFile::Open(Form("%s/g%05d.root", wfdir, G.g), "RECREATE");
  for (int c = 0; c < G.nF; c++) {
    FCh& f = G.F[c];
    const long np = (long)f.tail.size();
    PV('F', run, G.g, c, "f_base", Q(f.b20, 0.5), (long)f.b20.size());
    PV('F', run, G.g, c, "f_base_w", Q(f.b20, 0.9) - Q(f.b20, 0.1), (long)f.b20.size());
    PV('F', run, G.g, c, "f_brms", Q(f.brms, 0.5), (long)f.brms.size());
    double b50 = Q(f.b20, 0.5); long nlb = 0; for (float x : f.b20) if (x < b50 - 25) nlb++;
    PV('F', run, G.g, c, "f_lowbase", f.b20.empty() ? NAN : (double)nlb / f.b20.size(), (long)f.b20.size());
    PV('F', run, G.g, c, "f_sat", f.nall ? (double)f.nsat / f.nall : NAN, f.nall);
    PV('F', run, G.g, c, "f_es", Q(f.es, 0.5), np);
    PV('F', run, G.g, c, "f_tail", Q(f.tail, 0.5), np);
    // 일그러진 사건 몫 : 중앙값(f_tail)은 몫이 50 % 아래면 거의 안 움직인다 (06-14 부분 일그러짐 서브런 3~30 %)
    PV('F', run, G.g, c, "f_dist", np ? (double)f.ndist / np : NAN, np);
    PV('F', run, G.g, c, "f_pkd", Q(f.pkd, 0.5), np);
    PV('F', run, G.g, c, "f_w50", Q(f.w50, 0.5), np);
    PV('F', run, G.g, c, "f_amp_q50", Q(f.ampall, 0.5), (long)f.ampall.size());
    PV('F', run, G.g, c, "f_pulse_hz", f.npulseAll / L, f.npulseAll);
    // 평균 규격화 파형과 기준
    if (f.nwf > 0) {
      TH1F h(Form("wf_c%d", c), Form("run %d grp %d ch %d n %ld", run, G.g, c, f.nwf), NWF, 0, NWF);
      h.SetDirectory(0);
      for (int k = 0; k < NWF; k++) h.SetBinContent(k + 1, f.wf[k] / f.nwf);
      if (fo) { fo->cd(); h.Write(); }
      if (ref) {
        TH1F* r = (TH1F*)ref->Get(Form("wf_c%d", c));
        if (r && r->GetNbinsX() == NWF) {
          double d = 0; for (int k = 1; k <= NWF; k++) d = std::max(d, std::fabs(h.GetBinContent(k) - r->GetBinContent(k)));
          PV('F', run, G.g, c, "f_shape", d, f.nwf);
        }
      }
    } else if (ref) PV('F', run, G.g, c, "f_shape", NAN, 0);
  }
  if (fo) { fo->Close(); delete fo; }
  for (int c = 0; c < G.nS; c++) {
    SCh& s = G.S[c]; const int p = c ^ 1;
    PV('S', run, G.g, c, "s_off_med", Q(s.offAdc, 0.5), s.noff);
    PV('S', run, G.g, c, "s_off50", s.noff ? (double)s.noff50 / s.noff : NAN, s.noff);
    PV('S', run, G.g, c, "s_tag_med", Q(s.tagAdc, 0.5), s.ntag);
    PV('S', run, G.g, c, "s_ineff", s.ntag ? (double)s.ntagOff / s.ntag : NAN, s.ntag);
    PV('S', run, G.g, c, "s_tofs", Q(s.tofs, 0.5), (long)s.tofs.size());
    PV('S', run, G.g, c, "s_pair", s.non ? (double)s.nonPair / s.non : NAN, s.non);
    // 뒤바뀜 : 자기 켜질 때 가장 자주 같이 켜지는 채널이 짝이 아니고, 그 채널은 60 % 넘게 · 짝은 30 % 못 되게 같이 켜진다
    //   (둘이 비슷하게 잦은 배치에서 묶음마다 0/1 로 뒤집히지 않게 절대 기준)
    int top = -1; long tv = -1;
    for (int k = 0; k < G.nS; k++) if (k != c && s.co[k] > tv) { tv = s.co[k]; top = k; }
    double sw = NAN;
    if (s.non > 0 && p < G.nS) sw = (top != p && tv > 0.6 * s.non && s.co[p] < 0.3 * s.non) ? 1. : 0.;
    PV('S', run, G.g, c, "s_swap", sw, s.non);
    PV('S', run, G.g, c, "s_topch", (double)top, s.non);
    PV('S', run, G.g, c, "s_bit_hz", s.non / L, s.non);
  }
  printf("E\t%d\t%d\t%d\t%d\n", run, G.g, G.a0, G.a1);
  fflush(stdout);
}
}  // namespace dqx

void DqExtract(int run, int first, int last, const char* prddir, int group, int mthrsm,
               const char* wfdir = "", const char* refwf = "", long nmaxF = 20000, double fdcut = 0.45, int nchunk = 50) {
  using namespace dqx;
  if (fdcut > 0 && fdcut < 1) gFdCut = fdcut;
  if (group < 1) group = 1;
  TFile* ref = nullptr;
  if (refwf && refwf[0] && !gSystem->AccessPathName(refwf)) ref = TFile::Open(refwf);
  if (wfdir && wfdir[0]) gSystem->mkdir(wfdir, kTRUE);
  Grp* G = new Grp();
  const double WRAP = 16777216000.0;
  int fmtF = -1, fmtS = -1, fmtNdp = -1; std::vector<int> thrF, thrS;
  for (int s = first; s <= last; s++) {
    const int g = s / group;
    if (g != G->g) { Flush(*G, run, wfdir, ref); delete G; G = new Grp(); G->g = g; }
    G->nexp++; G->a0 = std::min(G->a0, s); G->a1 = std::max(G->a1, s);
    TString fn = Form("%s/PRD_%06d.%05d.root", prddir, run, s);
    if (gSystem->AccessPathName(fn)) { printf("MISSING\t%d\n", s); G->nunread++; continue; }
    TFile* f = TFile::Open(fn);
    if (!f || f->IsZombie()) { printf("ZOMBIE\t%d\n", s); G->nunread++; delete f; continue; }
    TTree* t = (TTree*)f->Get("Event");
    if (!t) { printf("NOTREE\t%d\n", s); G->nunread++; f->Close(); delete f; continue; }
    G->nfiles++; G->s0 = std::min(G->s0, s); G->s1 = std::max(G->s1, s);
    UInt_t trg = 0; Int_t evtype = 0, nF = 0, nS = 0; Double_t tcb = 0;
    Int_t fndp[8]; UShort_t fthr[8]; Int_t sid[MAXCH], strg[MAXCH], sadc[MAXCH]; UShort_t sthr[MAXCH]; Double_t spk[MAXCH];
    std::vector<unsigned short>* w[4] = {0, 0, 0, 0};
    t->SetBranchStatus("*", 0);
    const char* bs[] = {"TrgNum", "EventType", "TCBTRGTime", "nCH_FADC", "F_NDP", "F_THR", "nCH_SADC", "S_PmtID", "S_THR", "S_Triggered", "S_PeakTime", "S_ADC"};
    for (const char* b : bs) if (t->GetBranch(b)) t->SetBranchStatus(b, 1);
    t->SetBranchAddress("TrgNum", &trg); t->SetBranchAddress("EventType", &evtype); t->SetBranchAddress("TCBTRGTime", &tcb);
    t->SetBranchAddress("nCH_FADC", &nF); t->SetBranchAddress("F_NDP", fndp); t->SetBranchAddress("F_THR", fthr);
    t->SetBranchAddress("nCH_SADC", &nS); t->SetBranchAddress("S_PmtID", sid); t->SetBranchAddress("S_THR", sthr);
    t->SetBranchAddress("S_Triggered", strg); t->SetBranchAddress("S_PeakTime", spk); t->SetBranchAddress("S_ADC", sadc);
    TBranch* bw[4] = {0, 0, 0, 0};
    for (int c = 0; c < 4; c++) {
      bw[c] = t->GetBranch(Form("F_Waveform_%d", c));
      // 파형 가지는 꺼 두고, 읽을 사건에서만 그 가지의 GetEntry 를 따로 부른다 (가지 상태를 사건마다 켜고 끄면
      // 트리 캐시가 매번 다시 배워 2 배 넘게 느려졌다 -- 2026-12-27 실측)
      //   주소는 가지를 켠 채 붙인다 (꺼 둔 채 붙이면 TBranchElement 의 ReadLeaves 가 설정되지 않아 GetEntry 가 죽는다)
      if (bw[c]) { t->SetBranchStatus(Form("F_Waveform_%d", c), 1); t->SetBranchAddress(Form("F_Waveform_%d", c), &w[c]);
                   if (t->GetEntries() > 0) bw[c]->GetEntry(0); t->SetBranchStatus(Form("F_Waveform_%d", c), 0); }
    }
    const Long64_t N = t->GetEntries();
    if (N == 0) G->nempty++;
    // 파형을 읽는 사건 : N <= nmaxF 면 전부, 아니면 덩어리 nchunk 개를 같은 간격으로 (덩어리 j 는 [j*N/K, j*N/K + L))
    const int K = (nmaxF > 0 && N > nmaxF) ? std::max(1, std::min<int>(nchunk, (int)nmaxF)) : 1;
    const Long64_t L = (nmaxF > 0 && N > nmaxF) ? nmaxF / K : N;
    auto inWF = [&](Long64_t i) -> bool {
      if (nmaxF <= 0) return false;
      if (N <= nmaxF) return true;
      const Long64_t j = std::min<Long64_t>(K - 1, i * K / N);
      const Long64_t s0 = j * N / K;
      return i >= s0 && i < s0 + L;
    };

    double tprev = -1; UInt_t trgprev = 0;
    for (Long64_t i = 0; i < N; i++) {
      const bool want = inWF(i);
      t->GetEntry(i);
      if (want) for (int c = 0; c < 4; c++) if (bw[c]) bw[c]->GetEntry(i, 1);   // getall=1 : 꺼 둔 가지도 읽는다
      G->nev++;
      if (evtype >= 1 && evtype <= 3) G->evt[evtype]++;
      double dt = 1e15;
      if (tprev >= 0) {
        dt = tcb - tprev; if (dt < 0) dt += WRAP;
        G->live += dt * 1e-9; if (dt * 1e-9 > G->gapmax) G->gapmax = dt * 1e-9;
        if (dt > 1500 && dt <= 3000) G->necho++;
        if (trg < trgprev) G->nfmt++;
      }
      tprev = tcb; trgprev = trg;
      // 형식 변화 : 묶음 안이 아니라 추출 범위 안에서 첫 사건과 다른 채널 수 · F_NDP · 문턱
      if (nF < 0 || nF > 8) nF = 0;
      if (nS < 0 || nS > MAXCH) nS = 0;
      if (fmtF < 0) { fmtF = nF; fmtS = nS; fmtNdp = nF > 0 ? fndp[0] : -1; thrF.assign(fthr, fthr + nF); thrS.assign(sthr, sthr + nS); }
      else {
        bool ch = (nF != fmtF) || (nS != fmtS) || (nF > 0 && fndp[0] != fmtNdp);
        if (!ch) { for (int k = 0; k < nF && !ch; k++) if (fthr[k] != thrF[k]) ch = true; for (int k = 0; k < nS && !ch; k++) if (sthr[k] != thrS[k]) ch = true; }
        if (ch) G->nfmt++;
      }
      // ---- SADC ----
      G->nS = std::max(G->nS, nS);
      int nb = 0; for (int k = 0; k < nS; k++) if (strg[k]) nb++;
      if (evtype & 2) { G->nevS++; if (mthrsm > 0 && nb < mthrsm) G->nlow++; }
      std::vector<double> pk;
      if (nb >= 7) { for (int k = 0; k < nS; k++) if (strg[k]) pk.push_back(spk[k]); std::sort(pk.begin(), pk.end()); }
      const double pmed = pk.empty() ? 0 : (pk.size() % 2 ? pk[pk.size() / 2] : 0.5 * (pk[pk.size() / 2 - 1] + pk[pk.size() / 2]));
      for (int k = 0; k < nS; k++) {
        SCh& c = G->S[k]; const int p = k ^ 1; const bool on = strg[k] != 0;
        if (!on) { c.noff++; c.offAdc.push_back((float)sadc[k]); if (sadc[k] > 50) c.noff50++; }
        // 짝 태그 표본 : 짝 비트가 켜졌고, 나와 짝을 뺀 켜진 비트가 트리거 조건보다 둘 더 (최소 4) -- 뮤온꼴만 남긴다.
        //   동굴 MTHRSM 4 의 n=4 사건은 대부분 뮤온이 아닌 두 판 짝이라(11.247) 트리거 조건만으로는 표본이 절반쯤 잡음이었다
        if (p < nS && strg[p] && nb - (on ? 1 : 0) - 1 >= std::max((mthrsm > 0 ? mthrsm : 2) + 2, 4)) { c.ntag++; c.tagAdc.push_back((float)sadc[k]); if (!on) c.ntagOff++; }
        if (on) {
          c.non++; if (p < nS && strg[p]) c.nonPair++;
          for (int j = 0; j < nS; j++) if (j != k && strg[j]) c.co[j]++;
          if (nb >= 7) c.tofs.push_back((float)(spk[k] - pmed));
        }
      }
      // ---- FADC ----
      G->nF = std::max(G->nF, std::min(nF, 4));
      if (!want) continue;
      double area[4] = {0, 0, 0, 0}; bool okp[4] = {false, false, false, false};
      for (int c = 0; c < std::min(nF, 4); c++) {
        if (!bw[c]) continue;
        if (!w[c] || w[c]->size() < 160) continue;
        const std::vector<unsigned short>& W = *w[c]; const int m = (int)W.size();
        FCh& F = G->F[c]; F.nall++;
        double b = 0; for (int k = 0; k < 20; k++) b += W[k]; b /= 20.;
        double e = 0; for (int k = m - 20; k < m; k++) e += W[k]; e /= 20.;
        int pkx = 0; double mx = -1e9; for (int k = 0; k < m; k++) if (W[k] > mx) { mx = W[k]; pkx = k; }
        if (mx >= 3900) F.nsat++;
        const double amp = mx - b;
        if (amp > 300) { F.npulseAll++; F.ampall.push_back((float)amp); }
        if (dt > 12000) {
          F.b20.push_back((float)b);
          double s1 = 0, s2 = 0; for (int k = 0; k < 100; k++) { s1 += W[k]; s2 += (double)W[k] * W[k]; }
          F.brms.push_back((float)std::sqrt(std::max(0., s2 / 100 - (s1 / 100) * (s1 / 100))));
        }
        if (amp < 300 || amp > 2500 || dt <= 12000) continue;
        int t50 = pkx; for (int k = pkx; k >= 0; k--) { if (W[k] - b < 0.5 * amp) { t50 = k; break; } }
        const int a0 = std::max(0, t50 - 10), a1 = std::min(m, t50 + 240);
        double tot = 0, tl = 0; int w50 = 0;
        for (int k = a0; k < a1; k++) { double v = W[k] - b; tot += v; if (k >= pkx + 20) tl += v; if (v > 0.5 * amp) w50++; }
        if (tot <= 0) continue;
        F.es.push_back((float)(e - b)); F.tail.push_back((float)(tl / tot)); if (tl / tot > gFdCut) F.ndist++; F.pkd.push_back((float)(pkx - t50)); F.w50.push_back((float)w50);
        if (t50 - 10 >= 0 && t50 - 10 + NWF <= m) { for (int k = 0; k < NWF; k++) F.wf[k] += (W[t50 - 10 + k] - b) / amp; F.nwf++; }
        area[c] = tot; okp[c] = true;
      }
      if (okp[0] && okp[1]) G->bal.push_back((float)(area[0] / (area[0] + area[1])));
    }
    f->Close(); delete f;
  }
  Flush(*G, run, wfdir, ref); delete G;
  if (ref) { ref->Close(); delete ref; }
}
