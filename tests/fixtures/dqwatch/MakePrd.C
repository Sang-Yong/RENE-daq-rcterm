// 시험용 합성 PRD (tests/dqwatch.test.sh). PRD 의 Event 트리와 같은 가지 이름 · 형식만 흉내 낸다.
//   mode 0 정상 · 1 FADC ch0 파형 일그러짐(늦은 혹 + 끝 언더슈트) · 2 SADC ch10 <-> ch20 입력 뒤바뀜
//   mode 3 = mode 1 의 일그러짐이 파일 뒤쪽 1/3 사건에만 (서브런 중간에 생긴 일그러짐)
#include "TFile.h"
#include "TTree.h"
#include "TRandom3.h"
#include <vector>
#include <cmath>
void MakePrd(const char* out, int sub, int mode, int nev = 2000) {
  TFile f(out, "RECREATE"); TTree t("Event", "Event");
  UInt_t trg; Int_t evt, nF = 4, nS = 30; Double_t tcb;
  Int_t ndp[4]; UShort_t fthr[4]; Int_t sid[30], strg[30], sadc[30]; UShort_t sthr[30]; Double_t spk[30];
  std::vector<unsigned short> w[4];
  t.Branch("TrgNum", &trg, "TrgNum/i"); t.Branch("EventType", &evt, "EventType/I"); t.Branch("TCBTRGTime", &tcb, "TCBTRGTime/D");
  t.Branch("nCH_FADC", &nF, "nCH_FADC/I"); t.Branch("F_NDP", ndp, "F_NDP[nCH_FADC]/I"); t.Branch("F_THR", fthr, "F_THR[nCH_FADC]/s");
  for (int c = 0; c < 4; c++) t.Branch(Form("F_Waveform_%d", c), &w[c]);
  t.Branch("nCH_SADC", &nS, "nCH_SADC/I"); t.Branch("S_PmtID", sid, "S_PmtID[nCH_SADC]/I"); t.Branch("S_THR", sthr, "S_THR[nCH_SADC]/s");
  t.Branch("S_Triggered", strg, "S_Triggered[nCH_SADC]/I"); t.Branch("S_PeakTime", spk, "S_PeakTime[nCH_SADC]/D"); t.Branch("S_ADC", sadc, "S_ADC[nCH_SADC]/I");
  TRandom3 R(1000 + sub);
  const int pid[30] = {38, 27, 9, 24, 15, 30, 4, 5, 2, 18, 1, 3, 12, 33, 7, 10, 19, 8, 29, 28, 11, 26, 23, 25, 13, 21, 17, 16, 6, 20};
  for (int i = 0; i < nev; i++) {
    trg = sub * 100000 + i; evt = 1; tcb = fmod(sub * 60.0e9 + i * 1.0e6, 16777216000.0);
    for (int c = 0; c < 4; c++) {
      ndp[c] = 496; fthr[c] = 100; w[c].assign(496, 0);
      const double amp = (c < 2) ? 900 + R.Gaus(0, 100) : 0;
      for (int k = 0; k < 496; k++) {
        double v = 176 + R.Gaus(0, 1.0);
        double x = k - 200;
        if (amp > 0 && x > 0) v += amp * (x / 8.0) * exp(1 - x / 8.0);
        if ((mode == 1 || (mode == 3 && 3 * i >= 2 * nev)) && c == 0 && amp > 0) { if (k > 230 && k < 280) v += 0.8 * amp * exp(-0.5 * pow((k - 250) / 10.0, 2)); if (k > 470) v -= 120; }
        w[c][k] = (unsigned short)std::max(0., std::min(4095., v));
      }
    }
    int pa = (int)R.Integer(15), pb = (int)R.Integer(15);
    for (int k = 0; k < 30; k++) { sid[k] = pid[k]; sthr[k] = 100; strg[k] = 0; sadc[k] = (int)R.Gaus(10, 8); spk[k] = 0; }
    for (int p : {pa, pb}) for (int k = 2 * p; k <= 2 * p + 1; k++) { strg[k] = 1; sadc[k] = (int)R.Gaus(500, 60); spk[k] = 300 + R.Gaus(0, 4); }
    if (mode == 2) { std::swap(strg[10], strg[20]); std::swap(sadc[10], sadc[20]); std::swap(spk[10], spk[20]); }
    t.Fill();
  }
  t.Write(); f.Close();
}
