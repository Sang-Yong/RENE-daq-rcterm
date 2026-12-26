// 읽기 전용 입력 : 평균 파형 파일 여러 개(DqExtract.C 가 쓴 wf/<런>/g*.root)를 채널마다 평균해 기준 파형 하나로 쓴다.
//   dqwatch.sh --bless --part fadc 가 부른다.  사용 : root -l -b -q 'DqWfMean.C("list.txt","ref/wf.root")'
#include "TFile.h"
#include "TH1F.h"
#include <fstream>
#include <string>
#include <cstdio>
void DqWfMean(const char* list, const char* out) {
  std::ifstream in(list); std::string fn; TH1F* S[8] = {0}; int N[8] = {0}; int nf = 0;
  while (std::getline(in, fn)) {
    if (fn.empty()) continue;
    TFile* f = TFile::Open(fn.c_str()); if (!f || f->IsZombie()) { delete f; continue; }
    nf++;
    for (int c = 0; c < 8; c++) {
      TH1F* h = (TH1F*)f->Get(Form("wf_c%d", c)); if (!h) continue;
      if (!S[c]) { S[c] = (TH1F*)h->Clone(Form("wf_c%d", c)); S[c]->SetDirectory(0); S[c]->Reset(); }
      S[c]->Add(h); N[c]++;
    }
    f->Close(); delete f;
  }
  TFile fo(out, "RECREATE");
  for (int c = 0; c < 8; c++) if (S[c] && N[c] > 0) { S[c]->Scale(1.0 / N[c]); S[c]->SetTitle(Form("reference ch %d from %d groups", c, N[c])); S[c]->Write(); }
  fo.Close();
  printf("WFMEAN files %d\n", nf);
}
