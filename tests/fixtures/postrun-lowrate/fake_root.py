#!/usr/bin/env python3
# 가짜 root -- tests/postrun-lowrate.test.sh 용. ROOT 를 쓰지 않는다.
#
#  root -l -b -q 'merge_FADC_SADC_v3_5v.cc(run,max,n,S,E,T,"dir")'
#     merge 매크로를 흉내 낸다 (DAQ_cup/production/Code/merge_FADC_SADC_v3_5v.cc 를 읽고 옮긴 동작) :
#       - FADC 사건 · SADC 사건을 트리거 번호로만 맞춘다. 짝 없는 FADC 사건은 버린다
#       - SADC 포인터는 (S,E) 에서 시작해 파일 끝이면 다음 SADC 파일. 그 번호가 max 를 넘으면
#         새 파일을 열지 않고 남은 FADC 사건을 버리며 final SADC = (max+1)+(L-1) 을 찍는다 (부풀림)
#       - 열 SADC 파일이 없거나 좀비면 '[ERROR] Cannot open SADC file or ZOMBIE: ...' 뒤 exit 1
#     출력 문구는 실물 로그(tests/fixtures/postrun-lowrate/log_*.txt)에서 옮겼다.
#  root -l -b -q -e '...TFile::Open("F")...'   (runcheck 의 merged_ok) -> RC=<사건 수>
#
#  세계 : $FAKE_WORLD/fadc/<n> · sadc/<k> (트리거 번호 한 줄에 하나), zombie (SADC 번호 목록)
#  보이는 파일 : 데이터 디렉터리의 FADC_/SADC_ 자리표시 파일 (있어야 '쓰인' 것)
import os, re, sys

W = os.environ.get("FAKE_WORLD", "")
args = [a for a in sys.argv[1:] if a not in ("-l", "-b", "-q")]
if args and args[0] == "-e":
    m = re.search(r'TFile::Open\("([^"]+)"\)', args[1] if len(args) > 1 else "")
    n = -1
    if m and os.path.exists(m.group(1)):
        t = open(m.group(1)).read()
        mm = re.search(r"entries=(\d+)", t)
        n = int(mm.group(1)) if mm else -1
    print("RC=%d" % n)
    sys.exit(0)

call = args[0] if args else ""
m = re.match(r'(merge_FADC_SADC[A-Za-z0-9_]*\.cc)\((\d+),(\d+),(\d+),(\d+),(\d+),(\d+),"([^"]*)"\)', call)
if not m:
    print("fake root : 모르는 호출 %s" % call)
    sys.exit(2)
macro = m.group(1)
run, mx, n, S, E, T = (int(m.group(i)) for i in range(2, 8))
dd = m.group(8)
rp = "%06d" % run
with open(os.path.join(W, "calls"), "a") as f:
    f.write("%d %d %d %d %d %d\n" % (run, mx, n, S, E, T))
print("")
print("Processing %s(%d,%d,%d,%d,%d,%d,\"%s\")..." % (macro, run, mx, n, S, E, T, dd))

zombies = set()
zf = os.path.join(W, "zombie")
if os.path.exists(zf):
    zombies = {int(x) for x in open(zf).read().split()}

def visible(kind, k):
    return os.path.exists(os.path.join(dd, "%s_%s.root.%05d" % (kind, rp, k)))

def load(kind, k):
    p = os.path.join(W, kind.lower(), str(k))
    if not os.path.exists(p):
        return []
    return [int(x) for x in open(p).read().split()]

def open_sadc(k):
    if not visible("SADC", k) or k in zombies:
        if k in zombies:
            print("Warning in <TFile::Init>: file %s/SADC_%s.root.%05d probably not closed, trying to recover" % (dd, rp, k))
            print("Warning in <TFile::Init>: no keys recovered, file has been made a Zombie")
        print("[ERROR] Cannot open SADC file or ZOMBIE: SADC_%s.root.%05d" % (rp, k))
        sys.exit(1)
    return load("SADC", k)

print("FADC subrun = %d, SADC subrun = %d" % (n, S))
if not visible("FADC", n):
    print("[ERROR] Cannot open FADC file or ZOMBIE: FADC_%s.root.%05d" % (rp, n))
    sys.exit(1)
fadc = load("FADC", n)
sfile = S
slist = open_sadc(sfile)
sidx = E
prev = T
matched = 0
over_at = None
started = False
for i, f in enumerate(fadc):
    while True:
        if sidx >= len(slist):
            print("[END] sadc trg #= %d" % (slist[-1] if slist else 0))
            sfile += 1
            if sfile > mx:
                over_at = i
                break
            print("FADC subrun = %d, SADC subrun = %d" % (n, sfile))
            slist = open_sadc(sfile)
            sidx = 0
            continue
        s = slist[sidx]
        if not started:
            print("[START] Subrun (FADC, SADC) = (%d, %d), Before trgNum = %d, FADC trg # = %d, SADC trg # = %d" % (n, sfile, T, f, s))
            started = True
        if s < f:
            print("[CORRECTING] * FADC %dth triggered event is missing" % s)
            sidx += 1
            prev = s
            continue
        break
    if over_at is not None:
        break
    if not started:
        print("[START] Subrun (FADC, SADC) = (%d, %d), Before trgNum = %d, FADC trg # = %d, SADC trg # = %d" % (n, sfile, T, f, slist[sidx]))
        started = True
    if slist[sidx] == f:
        matched += 1
        prev = f
        sidx += 1
    else:
        print("[CORRECTING] * SADC %dth triggered event is missing" % f)

if fadc:
    print("[END] fadc trg #= %d" % fadc[-1])
if over_at is not None:
    L = len(fadc) - over_at
    fin_s, fin_e = (mx + 1) + (L - 1), 0
else:
    fin_s, fin_e = sfile, sidx
os.makedirs(os.path.join(dd, "Merged"), exist_ok=True)
if n <= mx:
    with open(os.path.join(dd, "Merged", "MERGED_%s.root.%05d" % (rp, n)), "w") as f:
        f.write("entries=%d\n" % matched)
print("")
print("********************************************")
print("Below log will be used for the next subrun!")
print("  Trigger number range: [0 ~ 4,294,967,295]")
print("********************************************")
print("final FADC = %d" % (n + 1))
print("final FADC_evt = 0")
print("final before_FADC_trgnum = %d" % (fadc[-1] if fadc else T))
print("final SADC = %d" % fin_s)
print("final SADC_evt = %d" % fin_e)
print("final before_SADC_trgnum = %d" % prev)
print("********************************************")
print("")
print("********************************************")
print("Merged Info. of run #%d - subrun #%d" % (run, n))
print("********************************************")
print("Total merged events = %d" % matched)
print("--------------------------------------------")
sys.exit(0)
