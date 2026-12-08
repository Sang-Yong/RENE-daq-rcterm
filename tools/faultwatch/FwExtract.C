// 읽기 전용 : 트리거 다중도 고장 감시 (scripts/faultwatch.sh) 의 추출기.
//   SADC 원시 파일 SADC_<run>.root.NNNNN (AbsEvent) 을 서브런마다 열어 사건마다
//   켜진 비트 수 n, 비트 패턴, 상대 피크 시각 pk(= GetTime - TrgTime mod 2^24 us) 를 보고
//   서브런 한 줄로 센다. 원시 파일은 읽기만 한다. 트리를 쓰지 않는다.
//   정본 : /Data_ssd/LOG/cave-20261203/rise-20261205/code/{SadcExtract,FaultIdx}.C (2026-12-06 분석)
//
// 출력 (서브런마다 한 줄, 탭 구분)
//   SUB sub nev t0 t1 nlo nle5 early mu late n01 n23 n45 n6 n7p
//     t0 t1  첫·마지막 사건의 국소 트리거 시각 [s] (EventInfo::GetTriggerTime, 되감김 없음)
//     nlo    켜진 채널 수 n < mthrsm 인 사건 (mthrsm<=0 이면 -1)
//     nle5   n <= 5
//     early  n <= 5 이면서 켜진 채널 하나라도 pk < earlyNs  (트리거가 펄스보다 늦은 사건)
//     mu     n >= 8 이고 지연 채널(skip) 뺀 켜진 채널 pk 가 2 개 이상
//     late   그중 pk 중앙값 >= lateNs  (뮤온 트리거 시각 밀림)
//     n01..n7p  n 분포 요약
//   ZOMBIE/NOTREE sub  는 그 서브런을 못 연 것
// 인자 : run first last dir pids("38,27,...", 30 개) mthrsm earlyNs lateNs skip("15,22,25")
R__LOAD_LIBRARY(libRawObjs)
#include "TFile.h"
#include "TTree.h"
#include "TSystem.h"
#include "TString.h"
#include "TObjArray.h"
#include "TObjString.h"
#include <cmath>
#include <cstdio>
#include <map>
#include <vector>
#include <algorithm>
#include "RawObjs/EventInfo.hh"
#include "RawObjs/AChannel.hh"
#include "RawObjs/AChannelData.hh"

static std::vector<int> FwList(const char* s) {
  std::vector<int> v; TString t(s); TObjArray* a = t.Tokenize(", ");
  for (int i = 0; i < a->GetEntries(); i++) v.push_back(((TObjString*)a->At(i))->GetString().Atoi());
  delete a; return v;
}

void FwExtract(int run, int first, int last, const char* dir, const char* pids, int mthrsm,
               double earlyNs = 450, double lateNs = 648, const char* skip = "15,22,25") {
  const double T = 16777216000.0;             // 2^24 us 를 ns 로
  std::vector<int> P = FwList(pids);
  const int NCH = (int)P.size();
  if (NCH < 1 || NCH > 32) { printf("BADPID %d\n", NCH); return; }
  std::map<int, int> pid2ch; for (int i = 0; i < NCH; i++) pid2ch[P[i]] = i;
  std::vector<int> S = FwList(skip); std::vector<bool> isSkip(NCH, false);
  for (int c : S) if (c >= 0 && c < NCH) isSkip[c] = true;
  std::vector<double> pk(NCH); std::vector<bool> on(NCH);
  for (int s = first; s <= last; s++) {
    TString fn = Form("%s/SADC_%06d.root.%05d", dir, run, s);
    if (gSystem->AccessPathName(fn)) { printf("MISSING\t%d\n", s); continue; }
    TFile* f = TFile::Open(fn);
    if (!f || f->IsZombie()) { printf("ZOMBIE\t%d\n", s); delete f; continue; }
    TTree* t = (TTree*)f->Get("AbsEvent");
    if (!t) { printf("NOTREE\t%d\n", s); f->Close(); delete f; continue; }
    EventInfo* ei = nullptr; AChannelData* cd = nullptr;
    t->SetBranchAddress("EventInfo", &ei); t->SetBranchAddress("AChannelData", &cd);
    Long64_t ne = t->GetEntries();
    double t0 = -1, t1 = -1; long nlo = 0, nle5 = 0, early = 0, mu = 0, late = 0, h[5] = {0, 0, 0, 0, 0};
    for (Long64_t e = 0; e < ne; e++) {
      t->GetEntry(e);
      unsigned long tl = ei->GetTriggerTime(); double tloc = tl * 1e-9;
      if (e == 0) t0 = tloc; t1 = tloc;
      double tmod = fmod((double)tl, T);
      int n = 0;
      for (int c = 0; c < NCH; c++) { on[c] = false; pk[c] = -1e9; }
      for (int k = 0; k < cd->GetN(); k++) {
        AChannel* a = cd->Get(k); auto it = pid2ch.find(a->GetID()); if (it == pid2ch.end()) continue;
        int c = it->second;
        if (a->GetBit()) { n++; on[c] = true; }
        unsigned long gt = a->GetTime();
        if (gt != 0) { double d = (double)gt - tmod; if (d >= T / 2) d -= T; if (d < -T / 2) d += T; pk[c] = d; }
      }
      if (mthrsm > 0 && n < mthrsm) nlo++;
      if (n <= 1) h[0]++; else if (n <= 3) h[1]++; else if (n <= 5) h[2]++; else if (n == 6) h[3]++; else h[4]++;
      if (n <= 5) {
        nle5++;
        for (int c = 0; c < NCH; c++) if (on[c] && pk[c] > -29999 && pk[c] < earlyNs) { early++; break; }
      }
      if (n >= 8) {
        std::vector<double> p;
        for (int c = 0; c < NCH; c++) if (on[c] && !isSkip[c] && pk[c] > -29999) p.push_back(std::min(pk[c], 32000.0));
        if (p.size() >= 2) { std::sort(p.begin(), p.end()); mu++; if (p[p.size() / 2] >= lateNs) late++; }
      }
    }
    printf("SUB\t%d\t%lld\t%.3f\t%.3f\t%ld\t%ld\t%ld\t%ld\t%ld\t%ld\t%ld\t%ld\t%ld\t%ld\n",
           s, ne, t0, t1, mthrsm > 0 ? nlo : -1L, nle5, early, mu, late, h[0], h[1], h[2], h[3], h[4]);
    fflush(stdout);
    f->Close(); delete f;
  }
}
