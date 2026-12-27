#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""dqjudge.py -- 자료 품질 감시(dqwatch)의 판정기. 표준 라이브러리만 쓴다.

  지문(fp/<런>.tsv, DqExtract.C 출력) 대 기준(ref/) -> 지표마다 OK/WARN/ALARM -> 상태 기계 -> 사건.
  설계 : docs/superpowers/specs/2026-12-27-dqwatch-design.md  3.2 · 3.3 (+ 적응 집계)

  명령
    judge   --work W --run R [--now T] --events E      새 묶음을 판정한다. 사건은 E 에 한 줄씩 (사건 \\t 런 \\t 내용 \\t 상세 파일)
    status  --work W [--now T]                          읽기 전용. 사람이 읽는 상태
    digest  --work W [--now T] --events E                일일 요약 사건 하나
    bless   --work W --run R --from S --to E --part fadc|sadc|glob|cfg|all --reason TEXT [--who NAME]
    ack     --work W --key K --until YYYY-MM-DD[THH:MM] --reason TEXT
    unack   --work W --key K
    refstat --work W                                    기준 표 요약 (읽기 전용)

  ★ 상태 파일은 judge · bless · ack 만 쓴다. status · refstat 는 아무것도 바꾸지 않는다.
  ★ 실패해도 판정 대상 자료를 지우지 않는다. 쓰기는 임시 파일 + os.replace.
"""
import argparse
import json
import math
import os
import shutil
import statistics
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
INF = float('inf')

HINTS = {
    'fbase':  'FADC 기준선이 흔들린다 -- 신호 케이블 접지·차폐·종단, FADC 입력단. 2026-06-14 PMT A 는 기준선 10~90 % 폭이 2 -> 12 ADC 였다 (CLAUDE.md 11.259)',
    'fshape': 'FADC 파형 모양이 기준과 다르다 -- PMT 신호 경로(커넥터·케이블·종단·베이스·접지). 같은 꼴이 서브런 경계에서 켜졌다 꺼지면 간헐 접촉이다 : 그 시각의 커넥터·케이블·접지·전원 작업을 먼저 확인할 것 (2026-06-14 PMT A 는 14:36 · 16:04 에 켜졌다 꺼진 뒤 19:41 부터 굳었다). 가르는 법 : FADC 입력에서 A·B 케이블을 맞바꿔 일그러짐이 따라가는지 (11.259 · 11.260 · 11.262). 일그러진 사건 몫은 f_dist, 평균 파형은 증거 폴더의 wf_now.root 대 wf_ref.root',
    'fgain':  'FADC 크기가 기준과 다르다 -- HV(GECO 채널 전압·전류), PMT 이득, 케이블. 의도한 변화면 --bless 로 사유를 남긴다',
    'sbase':  'SADC 기준선(비트 꺼진 사건)이 움직였다 -- 그 채널 케이블 접촉, pedestal (TCB 로그 SADC PEDESTALS)',
    'snoise': 'SADC 문턱 아래 신호/잡음이 늘었다 -- 접촉 잡음(12-19 ch13 PMT 33)·빛샘. 채널별 비트 꺼짐 S_ADC>50 비율 (chan_cmp.py, 11.248)',
    'sgain':  'SADC MIP 크기·효율이 기준과 다르다 -- HV, PMT 고정, 광결합 (11-19 PMT 18·33 -44 % · -28 %, 11.238)',
    'sdelay': 'SADC 피크 시각이 밀렸다 -- 신호 단자(H7195 가운데 A1 이 맞다, 위 DY 에 꽂으면 ~210 ns 늦고 0.3 배, 11.248) · 케이블 길이',
    'sswap':  'SADC 짝이 맞지 않는다 -- 입력 케이블 뒤바뀜(12-03 ch10<->ch20, 11.245) · PID 순서 대 실제 배선',
    'grate':  '사건 율이 기준과 다르다 -- HV · 문턱 · 트리거 다중도 판단 고장(12-05, faultwatch) · 빛샘',
    'gtrig':  '트리거 구성이 바뀌었다 -- 트리거 다중도 판단 고장(11.246) · 설정. faultwatch --status 도 볼 것',
    'ggap':   '사건 사이에 긴 공백 -- DAQ 정지·USB·트리거 없음. 감시자 로그를 볼 것',
    'gempty': 'PRD 파일이 있는데 사건이 0 이다 -- 후처리(merge) 손실 · SADC 가 FADC 를 못 따라감(2026-12-05 run 4474 sub 999~1439) · runcheck.sh 로 FADC 대 PRD 사건 수 대조',
    'gunread': 'PRD 파일을 못 읽었다 (없음 · 깨짐 · Event 트리 없음) -- 후처리가 그 서브런을 못 만들었거나 쓰는 중에 끊겼다. runcheck.sh · badrun.sh --scan --run <런>',
    'gfmt':   'PRD 형식이 묶음 안에서 바뀌었다 (채널 수·F_NDP·문턱) 또는 TrgNum 역행 -- 설정이 런 도중 바뀌었는지',
}

# ---------------------------------------------------------------- 공통

def now_epoch(a):
    return int(a.now) if getattr(a, 'now', None) else int(time.time())


def fmt_t(t):
    try:
        return time.strftime('%m-%d %H:%M', time.localtime(int(t)))
    except (ValueError, OverflowError, OSError):
        return '?'


def atomic_write(path, text):
    tmp = '%s.tmp.%d' % (path, os.getpid())
    with open(tmp, 'w') as f:
        f.write(text)
    os.replace(tmp, path)


def append(path, line):
    with open(path, 'a') as f:
        f.write(line.rstrip('\n') + '\n')


def fnum(x):
    try:
        v = float(x)
        return v if math.isfinite(v) else None
    except (TypeError, ValueError):
        return None


def load_params(path):
    p = {}
    if path and os.path.isfile(path):
        for line in open(path, errors='replace'):
            line = line.split('#', 1)[0]
            if '=' not in line:
                continue
            k, v = line.split('=', 1)
            p[k.strip().lower().replace('-', '_')] = v.strip()
    return p


def parse_thr(s):
    s = str(s).strip()
    if '/' in s:
        a, b = s.split('/', 1)
    else:
        a = b = s
    f = lambda x: INF if x.strip().lower() == 'inf' else float(x)
    return f(a), f(b)


def load_metrics(path, params):
    out = {}
    for line in open(path):
        if not line.strip() or line.startswith('#'):
            continue
        c = line.rstrip('\n').split('\t')
        if len(c) < 12:
            continue
        m = {'metric': c[0], 'part': c[1], 'mode': c[2], 'dir': c[3], 'warn': c[4], 'alarm': c[5],
             'minn': c[6], 'consec': c[7], 'cfgdep': c[8], 'combine': c[9], 'name': c[10], 'hint': c[11]}
        for col in ('warn', 'alarm', 'minn', 'consec', 'dir', 'mode'):
            k = 'dqwatch_%s_%s' % (c[0], col)
            if k in params:
                m[col] = params[k]
        m['warn_up'], m['warn_dn'] = parse_thr(m['warn'])
        m['alarm_up'], m['alarm_dn'] = parse_thr(m['alarm'])
        m['minn'] = int(float(m['minn']))
        m['consec'] = int(float(m['consec']))
        m['cfgdep'] = m['cfgdep'] == '1'
        out[c[0]] = m
    return out


class Work:
    def __init__(self, a, create=True):
        self.w = a.work
        self.params = load_params(getattr(a, 'params', None))
        self.mfile = getattr(a, 'metrics', None) or os.path.join(HERE, 'metrics.tsv')
        self.M = load_metrics(self.mfile, self.params)
        self.window_h = float(self.params.get('dqwatch_window_h', 6))
        self.realert_h = float(self.params.get('dqwatch_realert_h', 6))
        self.resolve_n = int(self.params.get('dqwatch_resolve_windows', 10))
        self.resolve_min = float(self.params.get('dqwatch_resolve_min', 60))
        self.fast_x = float(self.params.get('dqwatch_fast_factor', 2.5))
        self.prov_n = int(self.params.get('dqwatch_provisional_groups', 30))
        self.qa_groups = int(self.params.get('dqwatch_qa_groups', 3))
        self.int_n = int(self.params.get('dqwatch_intermittent_n', 2))
        # 정상 흔들림 바닥 : 유효 폭 = max(지표 고유 폭, k x sigma(기준 창 값)), 넓어지기만 한다
        self.sig_w = float(self.params.get('dqwatch_sigma_warn', 3))
        self.sig_a = float(self.params.get('dqwatch_sigma_alarm', 5))
        # 한 이상 구간(OK 가 아닌 창이 이어지는 동안) 안의 ALARM 창 누적이 이만큼이면 선언 (연속이 아니어도)
        self.ep_alarms = int(self.params.get('dqwatch_episode_alarms', 3))
        # 런 QA 의 DAQ 로그 줄 : pedestal 허용 차 (12-09~12-27 런 사이 흩어짐 FADC 최대 3 · SADC 최대 2, 야외 계절 이동 FADC 8 · SADC 4)
        self.ped_tol_f = float(self.params.get('dqwatch_ped_tol_fadc', 8))
        self.ped_tol_s = float(self.params.get('dqwatch_ped_tol_sadc', 6))
        self.gap_interv_min = float(self.params.get('dqwatch_interv_gap_min', 10))
        if create:      # status · refstat 는 아무것도 만들지 않는다
            for d in ('fp', 'ref', 'runinfo', 'evidence'):
                os.makedirs(os.path.join(self.w, d), exist_ok=True)

    def p(self, *x):
        return os.path.join(self.w, *x)

    def log(self, msg):
        try:
            append(self.p('dqjudge.log'), '%s %s' % (time.strftime('%F %T'), msg))
        except OSError:
            pass

    # ---- 상태 (state.json, 직전 판은 state.json.bak)
    @staticmethod
    def _read_state(path):
        try:
            st = json.load(open(path))
        except (OSError, ValueError):
            return None
        if not isinstance(st, dict) or not isinstance(st.get('keys'), dict) or not isinstance(st.get('runs'), dict):
            return None
        st.setdefault('prov', {})
        st.setdefault('last_digest', 0)
        return st

    def load_state(self):
        """state.json -> 못 읽으면 state.json.bak -> 그것도 없으면 빈 상태 (lost = 예전에 판정한 흔적이 있다)."""
        st = self._read_state(self.p('state.json'))
        if st is not None:
            return st
        st = self._read_state(self.p('state.json.bak'))
        if st is not None:
            if os.path.exists(self.p('state.json')):
                self.log('★ state.json 을 못 읽어 state.json.bak 으로 이어 간다')
            st['_frombak'] = 1
            if st.pop('outbox', None):
                # 한 판 앞의 미배달 사건은 이미 나갔을 수 있다 -- 되살리지 않는다 (중복 알림보다 낫다)
                self.log('★ state.json.bak 의 미배달 사건(outbox)은 버린다')
            return st
        st = {'runs': {}, 'keys': {}, 'prov': {}, 'last_digest': 0}
        if os.path.exists(self.p('state.json')) or os.path.exists(self.p('counts.tsv')):
            st['_lost'] = 1
        return st

    def save_state(self, st):
        st = dict(st)
        st.pop('_lost', None)
        st.pop('_frombak', None)
        cur = self.p('state.json')
        if self._read_state(cur) is not None:          # 읽히는 판만 .bak 으로 (깨진 것으로 좋은 .bak 을 덮지 않는다)
            tmp = '%s.bak.tmp.%d' % (cur, os.getpid())
            shutil.copyfile(cur, tmp)
            os.replace(tmp, cur + '.bak')
        atomic_write(cur, json.dumps(st, ensure_ascii=False, indent=0, sort_keys=True))

    # ---- 런 정보
    def runinfo(self, run):
        d = {'start': '0', 'cfgid': '', 'mthrsm': '0', 'pids': '', 'group': '1'}
        f = self.p('runinfo', '%s.env' % run)
        if os.path.isfile(f):
            for line in open(f):
                if '=' in line:
                    k, v = line.rstrip('\n').split('=', 1)
                    d[k] = v
        d['pidl'] = [x for x in d['pids'].split(',') if x.strip()]
        return d

    # ---- 기준
    def ref_file(self, cfgid=None):
        return self.p('ref', 'cfg-%s.tsv' % cfgid) if cfgid else self.p('ref', 'persistent.tsv')

    def load_ref(self, cfgid=None):
        r = {}
        f = self.ref_file(cfgid)
        if os.path.isfile(f):
            for line in open(f):
                if line.startswith('#') or not line.strip():
                    continue
                c = line.rstrip('\n').split('\t')
                if len(c) >= 6:
                    # 7 · 8 째 칸 (2026-12-27 판부터) : 기준 창 값의 흩어짐 sigma 와 창 수. 옛 파일은 없다 -> sigma 없음
                    r[(c[0], c[1], c[2])] = {'ref': float(c[3]), 'n': c[4], 'status': c[5], 'src': c[6] if len(c) > 6 else '',
                                             'sigma': fnum(c[7]) if len(c) > 7 else None,
                                             'nwin': c[8] if len(c) > 8 else ''}
        return r

    def save_ref(self, r, cfgid=None):
        lines = ['#part\tid\tmetric\tref\tngroups\tstatus\tsource\tsigma\tnwin']
        for k in sorted(r):
            v = r[k]
            sg = v.get('sigma')
            lines.append('%s\t%s\t%s\t%.6g\t%s\t%s\t%s\t%s\t%s' % (k[0], k[1], k[2], v['ref'], v['n'], v['status'], v.get('src', ''),
                                                           '-' if sg is None else '%.6g' % sg, v.get('nwin', '') or '-'))
        atomic_write(self.ref_file(cfgid), '\n'.join(lines) + '\n')

    def load_ped(self):
        """승인된 런 시작 pedestal (ref/ped.tsv : 채널 ped_f0.. / ped_s1.. \t 값 \t 출처)."""
        r = {}
        f = self.p('ref', 'ped.tsv')
        if os.path.isfile(f):
            for line in open(f):
                c = line.rstrip('\n').split('\t')
                if len(c) >= 2 and not line.startswith('#'):
                    v = fnum(c[1])
                    if v is not None:
                        r[c[0]] = v
        return r

    def acks(self, now):
        a = {}
        f = self.p('acks.tsv')
        if os.path.isfile(f):
            for line in open(f):
                c = line.rstrip('\n').split('\t')
                if len(c) >= 4 and not line.startswith('#'):
                    if c[1] == 'UNACK':
                        a.pop(c[0], None)
                    else:
                        try:
                            until = int(c[1])
                        except ValueError:
                            continue
                        if until > now:
                            a[c[0]] = {'until': until, 'reason': c[3], 'who': c[2]}
                        else:
                            a.pop(c[0], None)
        return a


def chan_id(part, ch, ri):
    """기준과 상태의 열쇠 id. SADC 는 PMT ID(설정의 PID 순서)로 -- 케이블 순서가 바뀌어도 PMT 를 따라간다."""
    if part == 'S':
        try:
            return 'P' + ri['pidl'][int(ch)]
        except (IndexError, ValueError):
            return 'c%s' % ch
    if part == 'G':
        return '-'
    return 'c%s' % ch


def describe(part, ch, ri):
    if part == 'F':
        return {'0': 'FADC ch0 (PMT A)', '1': 'FADC ch1 (PMT B)'}.get(str(ch), 'FADC ch%s' % ch)
    if part == 'S':
        try:
            pid = ri['pidl'][int(ch)]
            return 'SADC ch%s (PMT %s, 판 %d)' % (ch, pid, int(ch) // 2 + 1)
        except (IndexError, ValueError):
            return 'SADC ch%s' % ch
    return '전체'


def read_fp(W, run):
    """fp/<run>.tsv -> ({grp: {'B': {...}, 'v': [(part, ch, metric, value, n), ...]}}, 나쁜 줄 수, 첫 나쁜 줄)

    ★ 줄마다 따로 읽는다 -- 잘린 줄 · 깨진 줄 하나가 그 런 전체의 판정을 멈추지 않게 (나쁜 줄은 건너뛴다).
    ★ 같은 (묶음, part, 채널, 지표) 가 두 번 들어 있으면 마지막 값만 쓴다 (한 창을 두 번 세지 않는다).
    """
    g = {}
    bad, first_bad = 0, ''
    f = W.p('fp', '%s.tsv' % run)
    if not os.path.isfile(f):
        return g, 0, ''
    for ln, line in enumerate(open(f, errors='replace'), 1):
        c = line.rstrip('\n').split('\t')
        if not c or c[0] not in ('B', 'F', 'S', 'G'):
            continue
        try:
            if c[0] == 'B':
                if len(c) < 8:
                    raise ValueError('B 줄 칸 %d' % len(c))
                gi = int(c[2])
                B = {'sub0': int(c[3]), 'sub1': int(c[4]), 'nfiles': int(c[5]), 'nev': int(c[6]), 'live': float(c[7])}
                g.setdefault(gi, {'v': {}})['B'] = B
            else:
                if len(c) < 7:
                    raise ValueError('칸 %d' % len(c))
                gi = int(c[2])
                n = int(float(c[6]))
                v = fnum(c[5])
                if v is None and c[5].strip().lower() not in ('na', 'nan', 'inf', '-inf'):
                    raise ValueError('값 %r' % c[5])
                g.setdefault(gi, {'v': {}})['v'][(c[0], c[3], c[4])] = (v, n)
        except (ValueError, IndexError) as e:
            bad += 1
            if not first_bad:
                first_bad = '%d 째 줄 (%s) : %s' % (ln, e, line.rstrip('\n')[:120])
    for gi in g:
        g[gi]['v'] = [(k[0], k[1], k[2], vn[0], vn[1]) for k, vn in g[gi]['v'].items()]
    return g, bad, first_bad


def combine(kind, items):
    """items = [(value, n, ...)] -> (value, n). 중앙값 지표의 '가중 평균' 은 근사다 (분포가 안정하면 맞다)."""
    vs = [(v, n) for v, n in items if v is not None]
    ntot = sum(n for v, n in items)
    if not vs:
        return None, ntot
    if kind == 'max':
        return max(v for v, n in vs), ntot
    if kind == 'sum':
        return sum(v for v, n in vs), ntot
    if kind == 'rate':
        live = sum(n / v for v, n in vs if v > 0)
        return (sum(n for v, n in vs) / live if live > 0 else 0.0), ntot
    wsum = sum(n for v, n in vs)
    if wsum <= 0:
        return statistics.fmean([v for v, n in vs]), ntot
    return sum(v * n for v, n in vs) / wsum, ntot


def windows(m, items, window_h):
    """판정과 똑같이 창으로 자른다. items = [(value, n, t0, t1)] 시각 순 (한 런 안).
    창 = 표본 합이 minn 에 이르거나 첫 묶음부터 window_h 시간이 지날 때까지 이어 붙인 묶음들.
    -> 다 찬(표본 >= minn) 창의 결합 값 목록. 표본이 모자라 상한으로 닫힌 창(판정에서는 NA)은 뺀다."""
    out, buf = [], []
    for it in items:
        buf.append(it)
        ntot = sum(x[1] for x in buf)
        span = (it[3] - buf[0][2]) / 3600.0
        if ntot < m['minn'] and span < window_h:
            continue
        if ntot >= m['minn']:
            v, nn = combine(m['combine'], [(x[0], x[1]) for x in buf])
            if v is not None:
                out.append(v)
        buf = []
    return out


def ref_from_windows(vals):
    """창 값들 -> (기준 = 중앙값, sigma = 1.4826 x MAD, 창 수). 창이 5 개 미만이면 sigma 없음."""
    if not vals:
        return None, None, 0
    med = statistics.median(vals)
    sg = None
    if len(vals) >= 5:
        sg = 1.4826 * statistics.median([abs(x - med) for x in vals])
    return med, sg, len(vals)


def eff_widths(m, ref, sigma):
    """-> (warn_up, warn_dn, alarm_up, alarm_dn, floored). 유효 폭 = max(고유 폭, k x sigma) (모드 단위).
    rel 지표는 sigma / ref. level 지표 · sigma 없음은 고유 폭 그대로."""
    wu, wd, au, ad = m['warn_up'], m['warn_dn'], m['alarm_up'], m['alarm_dn']
    if sigma is None or sigma <= 0 or m['mode'] == 'level' or ref is None:
        return wu, wd, au, ad, False
    if m['mode'] == 'rel':
        if ref <= 0:
            return wu, wd, au, ad, False
        sg = sigma / abs(ref)
    else:
        sg = sigma
    kw, ka = SIGK[0], SIGK[1]
    nwu, nwd = max(wu, kw * sg), max(wd, kw * sg)
    nau = au if au == INF else max(au, ka * sg)
    nad = ad if ad == INF else max(ad, ka * sg)
    fl = (nwu > wu) or (nwd > wd) or (nau > au) or (nad > ad)
    return nwu, nwd, nau, nad, fl


SIGK = [3.0, 5.0]


def widened(W, ref):
    """승인된 기준(blessed · confirmed) 가운데 정상 흔들림 바닥이 폭을 넓힌 열쇠 -> [(열쇠, 고유 경고폭, 유효 경고폭, 배수)].
    잠정 기준은 바닥을 안 쓰므로 빠진다."""
    out = []
    for k, r in sorted(ref.items()):
        m = W.M.get(k[2])
        if not m or r.get('status') == 'provisional':
            continue
        wu, wd, au, ad, fl = eff_widths(m, r['ref'], r.get('sigma'))
        if not fl:
            continue
        w0 = max(m['warn_up'], m['warn_dn']) if m['warn_dn'] != INF else m['warn_up']
        w1 = max(wu, wd) if wd != INF else wu
        out.append(('%s:%s:%s' % k, w0, w1, w1 / w0 if w0 > 0 else float('inf')))
    return out


def recent_cfgids(W, st):
    rs = sorted(st.get('runs', {}), key=lambda x: int(x))[-2:]
    return sorted(set(c for c in (W.runinfo(r).get('cfgid') for r in rs) if c))


def widened_line(W, cfgids):
    n = len(widened(W, W.load_ref()))
    for c in cfgids:
        n += len(widened(W, W.load_ref(c)))
    return '정상 흔들림 바닥이 폭을 넓힌 승인 열쇠 %d 개 (목록 : ref/bless.log 의 widen 줄)' % n


def evaluate(m, v, ref, sigma=None):
    """-> (level, d, mult, fast, floored, warn_eff). level OK/WARN/ALARM/NA, d = 벗어난 양(모드 단위),
    mult = |d|/유효 경고폭, floored = 정상 흔들림 바닥이 폭을 넓혔다"""
    if v is None:
        return 'NA', None, None, False, False, None
    if m['mode'] == 'level':
        d = v
    elif ref is None:
        return 'NA', None, None, False, False, None
    elif m['mode'] == 'rel':
        if ref <= 0:
            return 'NA', None, None, False, False, None
        d = v / ref - 1.0
    else:
        d = v - ref
    if m['dir'] == 'up' and d < 0:
        d0 = 0.0
    elif m['dir'] == 'down' and d > 0:
        d0 = 0.0
    else:
        d0 = d
    wu, wd, au, ad, fl = eff_widths(m, ref, sigma)
    if m['mode'] == 'level' and m['dir'] == 'up':
        w, al = wu, au
        x = d
    elif d0 >= 0:
        w, al = wu, au
        x = d0
    else:
        w, al = wd, ad
        x = -d0
    mult = x / w if w > 0 else 0.0
    if x >= al:
        return 'ALARM', d, mult, (al != INF and x >= W_FAST[0] * al), fl, w
    if x >= w:
        return 'WARN', d, mult, False, fl, w
    return 'OK', d, mult, False, fl, w


W_FAST = [2.5]


# ---------------------------------------------------------------- judge

def judge(a):
    W = Work(a)
    W_FAST[0] = W.fast_x
    SIGK[0], SIGK[1] = W.sig_w, W.sig_a
    now = now_epoch(a)
    run = str(a.run)
    st = W.load_state()
    ri = W.runinfo(run)
    start = int(float(ri.get('start') or 0))
    cfgid = ri.get('cfgid') or ''
    pers = W.load_ref()
    cref = W.load_ref(cfgid) if cfgid else {}
    acks = W.acks(now)
    fp, nbad, first_bad = read_fp(W, run)
    rs = st['runs'].setdefault(run, {'last_group': -1, 'ngroups': 0, 'qa_done': 0})
    # 상태가 표(counts.tsv)보다 뒤처졌으면 (state 깨짐 · 지움 · .bak 으로 되돌아감) : 이미 판정한 묶음까지는
    # 조용히 다시 판정한다 (상태 기계만 되살리고 표 · 알림은 다시 내지 않는다). 새 묶음만 알린다.
    # 단 상태를 실제로 못 읽었을 때(_lost · .bak 경로)만이다. 읽은 상태가 표보다 뒤처진 것은 지난 회차가
    # 표를 붙인 뒤 상태 저장 전에 죽은 것(옛 쓰기 순서)이라 그 회차의 알림은 나가지 않았다 -- 다시 판정해 알리고 표만 거른다.
    tbl_upto = judged_upto(W, run)
    silent_upto = -1
    if tbl_upto > rs['last_group']:
        if st.get('_lost') or st.get('_frombak'):
            silent_upto = tbl_upto
            W.log('★ 상태(run %s 묶음 ..%d)가 표(..%d)보다 뒤처졌다 (state 깨짐 · 지움). 그 사이는 조용히 다시 판정하고 그 뒤만 알린다'
                  % (run, rs['last_group'], tbl_upto))
        else:
            W.log('★ 상태(run %s 묶음 ..%d)가 표(..%d)보다 뒤처졌다 (지난 회차가 상태 저장 전에 멈춤). 다시 판정해 알리고 표는 겹치지 않게 거른다'
                  % (run, rs['last_group'], tbl_upto))
    else:
        tbl_upto = -1
    # 지난 회차가 저장했으나 사건 파일로 넘기지 못한 사건 (outbox) : 이번에 넘긴다
    outbox = st.pop('outbox', None) or []
    if outbox:
        W.log('지난 회차의 미배달 사건 %d 개를 넘긴다' % len(outbox))
    if nbad != rs.get('fp_bad', 0):
        W.log('★ fp/%s.tsv 의 나쁜 줄 %d 개를 건너뛴다 -- %s' % (run, nbad, first_bad or '-'))
        rs['fp_bad'] = nbad
    keys = st['keys']
    prov = st['prov'].setdefault(cfgid, {}) if cfgid else {}
    items = {'dq_alarm': [], 'dq_resolved': [], 'dq_intermittent': []}
    qa_bad = [dict(key=x) for x in rs.get('qa_bad', [])]      # 런 QA 의 나쁜 열쇠는 회차를 넘어 모은다
    new_groups = sorted(g for g in fp if g > rs['last_group'] and 'B' in fp[g])
    runqa_ev = None
    flags_lines, judged_lines, first_lines, count_lines, alert_lines, ep_lines, qa_lines = [], [], [], [], [], [], []
    # 앞 런이 런 QA 묶음 수(3)를 못 채우고 끝났으면 (5 분 런 · 부팅 뒤 곧 닫힌 런 -- 4499 DRAM 0/8 이 그랬다)
    # 새 런을 판정하기 전에 있는 묶음만으로 런 QA 를 마감한다. 8 째 칸 short:<묶음 수>
    early_qa, early_lines = [], []
    for pr in sorted([r for r in st['runs'] if str(r).isdigit() and int(r) < int(run)], key=int):
        prs = st['runs'][pr]
        if prs.get('qa_done') or prs.get('ngroups', 0) <= 0:
            continue
        prs['qa_done'] = 1
        prs['qa_t'] = now
        prs['qav'] = dict(prs.get('lastv', {}))
        pri = W.runinfo(pr)
        pcfg = pri.get('cfgid') or ''
        pkeys = sorted(prs.get('qa_bad', []))
        pdaq = daq_checks(W, a, pr)
        pint = interventions(W, a, st, pr, pri, now)
        pbad = bool(pdaq and pdaq.get('bad'))
        early_lines.append('%s\t%s\t%s\t%s\t%s\t%s\t%s\tshort:%d' % (
            pr, time.strftime('%F %T', time.localtime(now)), pcfg, 'ALARM' if (pkeys or pbad) else 'OK', ','.join(pkeys) or '-',
            daq_summary(pdaq), ';'.join(sorted(set(x[0] for x in pint))) or '-', prs.get('ngroups', 0)))
        if pint or pbad:
            early_qa.append((pr, pri, prs, pint, pdaq, pkeys, W.load_ref(pcfg) if pcfg else {}))
        prs['qa_bad'] = []
    ref_changed = False
    tl = None            # 이번 회차에 (조용하지 않게) 판정한 마지막 창 끝 시각 -- 재알림 기준
    gap_s = W.window_h * 3600
    for gi in new_groups:
        B = fp[gi]['B']
        silent = gi <= silent_upto
        t = start + B['sub0'] * 60 if start > 0 else now
        t1 = start + (B['sub1'] + 1) * 60 if start > 0 else now
        real = B['nfiles'] > 0          # 못 읽은 파일만 있는 묶음은 g_unread 만 있다. 런 QA · 묶음 셈에 넣지 않는다
        qa = real and rs['ngroups'] < W.qa_groups
        cnt = {}
        for part, ch, metric, val, n in fp[gi]['v']:
            m = W.M.get(metric)
            if not m or m['part'] != part:
                continue
            cid = chan_id(part, ch, ri)
            key = '%s:%s:%s' % (part, cid, metric)
            # 잠정 기준 모으기 (설정 의존 지표, 그 cfgid 에 기준이 아직 없을 때). 정해지면 bless 전까지 안 바뀐다
            #   기준값은 bless 와 같은 방식 : 그 묶음들을 판정과 똑같이 창으로 잘라 창 값의 중앙값, sigma = 1.4826 MAD
            if m['cfgdep'] and cfgid and (part, cid, metric) not in cref and n > 0:
                pl = prov.setdefault(key, [])
                pl.append([val, n, t, t1])
                if len(pl) >= W.prov_n:
                    # 옛 상태(값만 모은 목록)에서 넘어온 항목은 한 창으로 본다
                    its = [tuple(x[:4]) if isinstance(x, list) else (x, m['minn'], 0, 0) for x in pl]
                    rv, sg, nw = ref_from_windows(windows(m, its, W.window_h))
                    if rv is not None:
                        cref[(part, cid, metric)] = {'ref': rv, 'n': str(len(pl)), 'status': 'provisional',
                                                     'src': 'auto run %s ..grp %d' % (run, gi), 'sigma': sg, 'nwin': str(nw)}
                        ref_changed = True
                    prov.pop(key, None)
            k = keys.setdefault(key, {'buf': [], 'ca': 0, 'co': 0, 'active': 0, 'since': 0, 'last_alert': 0,
                                      'eps': [], 'last_int': 0, 'na_since': 0, 'last_judged': 0, 'last': None})
            if k.get('run') != run:
                # 런이 바뀌면 이어 붙이던 창을 버린다 (설정이 다를 수 있다)
                k['buf'] = []
                k['run'] = run
            k['buf'].append([val, n, t, t1, B['sub0'], B['sub1'], gi, ch])
            ntot = sum(x[1] for x in k['buf'])
            span = (t1 - k['buf'][0][2]) / 3600.0
            if ntot < m['minn'] and span < W.window_h:
                continue
            # 창이 찼다 (또는 상한)
            buf = k['buf']
            k['buf'] = []
            if ntot < m['minn']:
                if not k['na_since']:
                    k['na_since'] = buf[0][2]
                k['last'] = {'level': 'NA', 't': t1, 'why': 'n %d < %d' % (ntot, m['minn'])}
                judged_lines.append('%s\t%d\t%d\t%d\t%s\t%s\tNA\t-\t-\t%d' % (run, buf[0][4], buf[-1][5], buf[0][2], key, '-', ntot))
                cnt['NA'] = cnt.get('NA', 0) + 1
                continue
            v, nn = combine(m['combine'], [(x[0], x[1]) for x in buf])
            if m['cfgdep']:
                r = cref.get((part, cid, metric))
            else:
                r = pers.get((part, cid, metric))
            refv = r['ref'] if r else None
            provis = bool(r) and r.get('status') == 'provisional'
            # 정상 흔들림 바닥은 사람이 고른 안정 구간(승인 기준)에서만 쓴다. 잠정 기준은 새 설정의 첫 30 묶음이라
            # 그 구간이 흔들리던 때일 수 있다 (retro2 : 4473 첫 30 묶음 sigma 가 g_nlow 알람폭을 0.01 -> 0.23 으로 키워
            # 4474 트리거 고장 선언이 50 분 늦었다). sigma 는 기준 파일에 남기되 판정에는 안 쓴다
            sigv = (r.get('sigma') if r else None) if not provis else None
            level, d, mult, fast, floored, weff = evaluate(m, v, refv, sigv)
            k['last'] = {'level': level, 'v': v, 'ref': refv, 't': t1, 'mult': mult, 'sub0': buf[0][4], 'sub1': buf[-1][5],
                         'prov': provis, 'floor': floored, 'weff': weff}
            if level == 'NA':
                if not k['na_since']:
                    k['na_since'] = buf[0][2]
                cnt['NA'] = cnt.get('NA', 0) + 1      # 기준 없음 : 줄은 남기지 않는다 (status 에 ★)
                continue
            # 런마다 열쇠의 마지막 판정 (런 QA 보고의 '전 런 끝 대 이번 런' 표)
            rs.setdefault('lastv', {})[key] = [v, round(mult or 0, 3), level, refv]
            k['na_since'] = 0
            k['last_judged'] = t1
            if not silent:
                tl = t1
            if k.get('first_run') != run:
                k['first_run'] = run
                first_lines.append('%s\t%s\t%d\t%d\t%d' % (run, key, (t1 - start) if start > 0 else -1, nn, len(buf)))
            cnt[level] = cnt.get(level, 0) + 1
            if level != 'OK':
                # 11 · 12 째 칸 : 유효 경고폭(모드 단위) · 정상 흔들림 바닥이 폭을 넓혔으면 floor
                judged_lines.append('%s\t%d\t%d\t%d\t%s\t%.5g\t%s\t%s\t%s\t%d\t%s\t%s' % (
                    run, buf[0][4], buf[-1][5], buf[0][2], key, v, level,
                    '-' if refv is None else '%.5g' % refv, '-' if mult is None else '%.2f' % mult, nn,
                    '-' if weff is None else '%.4g' % weff, 'floor' if floored else '-'))
            if level in ('WARN', 'ALARM'):
                flags_lines.append('%s\t%d\t%d\t%s\t%s\t%s\t%s\t%s\t%.5g\t%s\t%s\t%.2f' % (
                    run, buf[0][4], buf[-1][5], time.strftime('%F %T', time.localtime(buf[0][2])),
                    part, ch, cid, metric, v, '-' if refv is None else '%.5g' % refv, level, mult or 0))
            desc = {'key': key, 'what': describe(part, ch, ri), 'name': m['name'], 'metric': metric, 'v': v, 'ref': refv,
                    'mult': mult, 'mode': m['mode'], 't': buf[0][2], 'sub0': buf[0][4], 'sub1': buf[-1][5],
                    'hint': m['hint'], 'run': run, 'qa': qa, 'acked': key in acks, 'gi': gi, 'part': part, 'ch': ch,
                    'prov': provis, 'floor': floored, 'weff': weff, 'wint': m['warn_up'] if (d or 0) >= 0 else m['warn_dn']}
            # ---- 이상 구간 : OK 가 아닌 창이 이어지는 동안 (WARN 으로 내려가도 닫히지 않는다, OK 창이 와야 닫힌다).
            #      판정 못 한 공백이 상한(dqwatch_window_h)보다 길면 구간을 이어 붙이지 않는다
            if level in ('WARN', 'ALARM'):
                if k.get('ep_open') and k.get('ep_last_t1') and buf[0][2] - k['ep_last_t1'] > gap_s:
                    k['ep_open'] = 0
                    k['ca'] = 0
                    k['ep_t'] = 0
                if not k.get('ep_open'):
                    k['ep_open'] = 1
                    k['ep_na'] = 0
                    k['ep_nw'] = 0
                    k['ep_t'] = buf[0][2]
                    k['ep_sub'] = buf[0][4]
                    k['ep_run'] = run
                k['ep_last_t1'] = t1
                k['co'] = 0
                k['bad_t1'] = t1
            if level == 'ALARM':
                k['ep_na'] = k.get('ep_na', 0) + 1
                k['ca'] += 1
                k['ca_t1'] = t1
                need = m['consec']
                if fast or qa:
                    need = min(need, 2)
                if qa:
                    qa_bad.append(desc)
                by_cum = k['ep_na'] >= W.ep_alarms and k['ca'] < need
                if (k['ca'] >= need or by_cum) and not k['active']:
                    k['active'] = 1
                    k['since'] = k.get('ep_t') or buf[0][2]
                    k['since_sub'] = k.get('ep_sub', buf[0][4])
                    k['since_run'] = k.get('ep_run', run)
                    k['last_alert'] = t1
                    if qa:
                        k['qa_run'] = run       # 이 런의 QA 창에서 선언했다 -- 같은 QA 창에서 '이미 알림 중' 으로 또 싣지 않는다
                    desc['since'] = k['since']
                    desc['since_sub'] = k['since_sub']
                    desc['since_run'] = k['since_run']
                    if by_cum:
                        desc['cum'] = (k['ep_na'], k.get('ep_nw', 0))
                    items['dq_alarm'].append(desc)
                    # 알람 선언 기록 : 열쇠 · 시작 · 선언(창 끝) 시각 · 배수 · 선언 규칙 -- 되돌려 보기와 사후 점검용
                    alert_lines.append('%s\t%s\t%d\t%s\t%d\t%s\t%d\t%.2f\t%s' % (
                        run, key, k['since'], fmt_t(k['since']), t1, fmt_t(t1), buf[-1][5], mult or 0,
                        'cum%d/%d' % (k['ep_na'], k.get('ep_nw', 0)) if by_cum else 'consec%d' % k['ca']))
                elif k['active'] and qa and k.get('qa_run') != run:
                    # 새 런의 첫 묶음인데 이미 알림 중인 열쇠 : 런 QA 로 한 번 다시 싣는다 (재알림 시각도 맞춘다 -- 묶음 재알림과 겹치지 않게)
                    k['qa_run'] = run
                    k['last_alert'] = t1
                    desc.update(again=True, since=k['since'], since_sub=k.get('since_sub', buf[0][4]),
                                since_run=k.get('since_run', run))
                    items['dq_alarm'].append(desc)
                if k['active']:
                    k['desc'] = {x: desc[x] for x in desc if x not in ('acked', 'qa', 'eps', 'again', 'cum')}
            elif level == 'WARN':
                k['ep_nw'] = k.get('ep_nw', 0) + 1
                k['ca'] = 0
            else:   # OK : 이상 구간이 닫힌다
                if k.get('ep_open') and k.get('ep_na', 0) > 0 and not k['active']:
                    # 선언 없이 OK 로 돌아온 짧은 이상 구간 (ALARM 창이 하나라도 있던 구간만 센다)
                    ep = {'t': k.get('ep_t') or buf[0][2], 'n': k['ep_na'], 'nw': k.get('ep_nw', 0), 'run': run}
                    k['eps'] = [e for e in k['eps'] if t1 - e['t'] < 86400] + [ep]
                    ep_lines.append('%s\t%s\t%d\t%s\t%d\t%d' % (key, run, ep['t'], fmt_t(ep['t']), ep['n'], ep['nw']))
                    if len(k['eps']) >= W.int_n and t1 - k.get('last_int', 0) >= 86400:
                        k['last_int'] = t1
                        desc['eps'] = list(k['eps'])
                        items['dq_intermittent'].append(desc)
                k['ep_open'] = 0
                k['ep_na'] = 0
                k['ep_nw'] = 0
                k['ca'] = 0
                k['ep_t'] = 0
                k['co'] += 1
                # 해소 : OK 창 연속 resolve_n 개 + 마지막 비-OK 창 끝에서 resolve_min 분 (깜빡이는 열쇠가 10 분마다 선언 · 해소하지 않게)
                if k['active'] and k['co'] >= W.resolve_n and t1 - k.get('bad_t1', 0) >= W.resolve_min * 60:
                    k['active'] = 0
                    desc['since'] = k['since']
                    desc['since_sub'] = k.get('since_sub', desc['sub0'])
                    items['dq_resolved'].append(desc)
        if cnt or real:
            count_lines.append('%s\t%d\t%d\t%d\t%d\t%d\t%d\t%d' % (run, gi, B['sub0'], t, cnt.get('OK', 0), cnt.get('WARN', 0),
                                                                  cnt.get('ALARM', 0), cnt.get('NA', 0)))
        rs['last_group'] = gi
        if real:
            rs['ngroups'] += 1
        if rs['ngroups'] >= W.qa_groups and not rs.get('qa_done'):
            rs['qa_done'] = 1
            rs['qa_t'] = now
            rs['qav'] = dict(rs.get('lastv', {}))
            keysbad = sorted(set(x['key'] for x in qa_bad))
            daq = daq_checks(W, a, run)
            interv = interventions(W, a, st, run, ri, now)
            daqbad = bool(daq and daq.get('bad'))
            worst = 'ALARM' if (qa_bad or daqbad) else 'OK'
            # 6 · 7 째 칸 : DAQ 로그 판정 (OK · BAD:<항목> · NA:<사유>) · 개입 종류 (; 구분, 없으면 -)
            qa_lines.append('%s\t%s\t%s\t%s\t%s\t%s\t%s' % (run, time.strftime('%F %T', time.localtime(now)), cfgid,
                                                         worst, ','.join(keysbad) or '-', daq_summary(daq),
                                                         ';'.join(sorted(set(x[0] for x in interv))) or '-'))
            if interv or daqbad:
                runqa_ev = (run, ri, rs, interv, daq, sorted(set(x['key'] for x in qa_bad)), cref)
        rs['qa_bad'] = sorted(set(x['key'] for x in qa_bad)) if not rs.get('qa_done') else []
        if silent or gi <= tbl_upto:
            # 조용히 다시 판정한 묶음 : 상태 기계만 남기고 표 · 알림은 버린다 (이미 낸 것들이다).
            # 표만 이미 있는 묶음(tbl_upto) : 알림은 살리고 표는 겹치지 않게 버린다
            for lst in (flags_lines, judged_lines, first_lines, count_lines, alert_lines, ep_lines, qa_lines):
                del lst[:]
        if silent:
            for ev in items:
                items[ev] = []
            runqa_ev = None
    # 재알림 묶어 보내기 : 알림 중(접지 않은)인 열쇠 하나라도 재알림 시각이 되면, 알림 중인 열쇠 전부를 한 통에
    # 싣고 재알림 시각을 함께 맞춘다 (열쇠마다 따로 보내 하루에 수십 통이 되지 않게, 하루 최대 24/realert_h 통).
    if tl is not None:
        newk = set(x['key'] for x in items['dq_alarm'])
        act = [(key, k) for key, k in keys.items() if k.get('active') and key not in acks and k.get('desc')
               and (k.get('last') or {}).get('level') == 'ALARM']
        if any(tl - k.get('last_alert', 0) >= W.realert_h * 3600 for key, k in act if key not in newk):
            for key, k in act:
                k['last_alert'] = tl
                if key in newk:
                    continue
                d = dict(k['desc'])
                d.update(again=True, acked=False, qa=False, since=k.get('since', d.get('t', 0)),
                         since_sub=k.get('since_sub', d.get('sub0', 0)), since_run=k.get('since_run', d.get('run')))
                items['dq_alarm'].append(d)
    if ref_changed and cfgid:
        W.save_ref(cref, cfgid)
    # 쓰기 순서 : 증거 -> 상태(+미배달 사건 outbox) -> 사건 파일 -> 상태(outbox 비움) -> 표.
    # 증거 쓰기에서 죽으면 아무것도 남지 않아 다음 회차가 같은 판정을 다시 해 알린다. 상태를 저장한 뒤 죽으면
    # outbox 가 다음 회차에 넘어간다. 표가 실패해도 알림은 이미 나갔다 (표는 상태 뒤라 '조용한 재판정' 을 부르지 않는다).
    events = list(outbox)
    for ev in ('dq_alarm', 'dq_resolved', 'dq_intermittent'):
        lst = [x for x in items[ev] if not x['acked']]
        for x in items[ev]:
            if x['acked']:
                W.log('접어 둠(ack) %s %s' % (ev, x['key']))
        if lst:
            events.append(list(write_event(W, ev, run, lst, ri, now)))
    for ev_ in early_qa:
        events.append(list(write_runqa_event(W, st, now, *ev_)))
    if runqa_ev:
        events.append(list(write_runqa_event(W, st, now, *runqa_ev)))
    st['runs'][run] = rs
    # 열쇠별 마지막 판정은 이번 런과 바로 앞 런만 남긴다 (상태 파일이 런마다 자라지 않게)
    keep = sorted([r for r in st['runs'] if str(r).isdigit()], key=int)[-2:]
    for r in st['runs']:
        if r not in keep:
            st['runs'][r].pop('lastv', None)
            st['runs'][r].pop('qav', None)
    if events:
        st['outbox'] = events
        W.save_state(st)
        if a.events:
            with open(a.events, 'a') as f:
                for e in events:
                    f.write('\t'.join(e) + '\n')
        st.pop('outbox', None)
    W.save_state(st)
    for fn, lines in (('dq_flags.tsv', flags_lines), ('judged.tsv', judged_lines), ('firstjudge.tsv', first_lines),
                      ('counts.tsv', count_lines), ('alerts.tsv', alert_lines), ('episodes.tsv', ep_lines),
                      ('runqa.tsv', early_lines + qa_lines)):
        for ln in lines:
            append(W.p(fn), ln)
    for e in events:
        print('EVENT\t' + e[0] + '\t' + e[2])
    print('JUDGED run %s groups %d (last %d)' % (run, len(new_groups), rs['last_group']))


def judged_upto(W, run):
    """counts.tsv 에 남은 이 런의 마지막 판정 묶음 (없으면 -1)."""
    f = W.p('counts.tsv')
    best = -1
    if os.path.isfile(f):
        for line in open(f, errors='replace'):
            c = line.split('\t')
            if len(c) >= 2 and c[0] == run and c[1].lstrip('-').isdigit():
                best = max(best, int(c[1]))
    return best


def fmtv(x, mode):
    if x is None:
        return '-'
    if mode == 'rel':
        return '%.4g' % x
    return '%.4g' % x


def db_row(a, sql, args=()):
    """런 카탈로그 읽기 전용. 못 읽으면 None."""
    dbp = getattr(a, 'db', None) or os.environ.get('DQWATCH_DB') or '/Data_ssd/runcatalog.db'
    if not dbp or not os.path.isfile(dbp):
        return None
    try:
        import sqlite3
        con = sqlite3.connect('file:%s?mode=ro' % dbp, uri=True, timeout=5)
        try:
            return con.execute(sql, args).fetchone()
        finally:
            con.close()
    except Exception:       # noqa : DB 가 잠겼거나 형식이 달라도 판정은 계속한다
        return None


def db_epoch(x):
    if x is None or str(x).strip() == '':
        return None
    x = str(x).strip()
    try:
        return int(float(x)) if x.replace('.', '', 1).isdigit() else int(time.mktime(time.strptime(x[:19], '%Y-%m-%d %H:%M:%S')))
    except (ValueError, OverflowError):
        return None


def boot_time():
    e = os.environ.get('DQWATCH_BTIME')
    if e is not None:
        try:
            return int(e)
        except ValueError:
            return 0
    try:
        for line in open('/proc/stat'):
            if line.startswith('btime'):
                return int(line.split()[1])
    except OSError:
        pass
    return 0


def interventions(W, a, st, run, ri, now):
    """런 QA 때 '개입 뒤 첫 런' 인지 -> [(종류, 내용)]. 종류 = field · config · gap · abnormal · reboot."""
    out = []
    start = int(float(ri.get('start') or 0))
    prevs = [r for r in st['runs'] if str(r).isdigit() and int(r) < int(run)]
    prev = max(prevs, key=int) if prevs else None
    since = (st['runs'][prev].get('qa_t') if prev else 0) or ((start if start > 0 else now) - 6 * 3600)
    # 현장 작업 기록 (갈래 B 의 scripts/fieldlog.sh 가 쓴다. 없으면 빈 것)
    fl = getattr(a, 'fieldlog', None) or os.environ.get('FIELDLOG_FILE') or W.params.get('fieldlog_file') or '/Data_ssd/LOG/fieldlog/fieldlog.tsv'
    try:
        for line in open(fl, errors='replace'):
            if line.startswith('#') or not line.strip():
                continue
            c = line.rstrip('\n').split('\t')
            if len(c) < 7:
                continue
            try:
                ep = int(float(c[0]))
            except ValueError:
                continue
            if (since < ep <= now) or c[5].strip() == str(run):
                out.append(('field', '%s  %s/%s  %s  run %s : %s' % (c[1], c[2], c[3], c[4], c[5], c[6][:160])))
    except OSError:
        pass
    if len([x for x in out if x[0] == 'field']) > 20:
        f = [x for x in out if x[0] == 'field']
        out = f[:10] + [('field', '... (현장 작업 기록 %d 줄 중 앞 10 · 뒤 10)' % len(f))] + f[-10:]
    if prev:
        pc = W.runinfo(prev).get('cfgid') or ''
        cc = ri.get('cfgid') or ''
        if pc and cc and pc != cc:
            out.append(('config', '설정이 바뀌었다 : run %s cfgid %s -> run %s cfgid %s (%s)' % (prev, pc, run, cc, ri.get('config', '?'))))
    row = db_row(a, 'select runnum, stime, etime, onlbit from runcatalog where runnum < ? order by runnum desc limit 1', (int(run),))
    pend = None
    if row:
        pr, pst, pet, pob = row
        pend = db_epoch(pet) or db_epoch(pst)
        if pet in (None, '') or pob in (0, '0'):
            out.append(('abnormal', '직전 런 %s 이 비정상으로 끝났다 (onlbit %s, etime %s)' % (pr, pob, pet if pet else '없음')))
        e = db_epoch(pet)
        if e and start > 0 and start - e > W.gap_interv_min * 60:
            out.append(('gap', '직전 런 %s 끝 %s -> 이번 런 시작 %s : 공백 %.0f 분' % (pr, fmt_t(e), fmt_t(start), (start - e) / 60.0)))
    bt = boot_time()
    if bt > 0 and pend and pend < bt <= (start if start > 0 else now):
        out.append(('reboot', '그 사이 PC 가 재부팅됐다 (부팅 %s)' % time.strftime('%F %T', time.localtime(bt))))
    return out


def daq_checks(W, a, run):
    """런 QA 의 DAQ 로그 줄 -> {'tcb':경로, 'bad':[...], 'na':[...], 'lines':[...]} (로그 뿌리 'none' 이면 None)."""
    roots = daqlog_roots(a)
    if roots == ['none']:
        return None
    d = daqlog_info(roots, run)
    res = {'tcb': d.get('tcb'), 'bad': [], 'na': [], 'lines': []}
    if not d.get('tcb'):
        res['na'].append('log')
        res['lines'].append('DAQ 로그 : TCB_%06d.log 를 못 찾았다 -- DRAM · USB · pedestal 판정 못 함' % int(run))
        return res
    res['lines'].append('DAQ 로그 : %s' % d['tcb'])
    if d.get('aligned') is None:
        res['na'].append('dram')
        res['lines'].append('  DRAM 정렬 : 판정 못 함 (FADC DRAM 줄이 없다 -- FADC 없는 설정이거나 부팅 실패)')
    else:
        b = d['aligned'] != 8 or (d.get('failalign') or 0) > 0
        if b:
            res['bad'].append('dram')
        res['lines'].append('  DRAM 정렬 : is aligned %d / 8 · Fail to align %d  %s' % (d['aligned'], d.get('failalign') or 0, '★ 불합격' if b else 'OK'))
    us = [(k, d.get(k)) for k in ('usb_tcb', 'usb_fadc', 'usb_sadc')]
    tot = sum(v for k, v in us if v is not None)
    if tot > 0:
        res['bad'].append('usb')
    res['lines'].append('  USB 오류 (LIBUSB|TIMEOUT|OVERFLOW) : ' + ' · '.join('%s %s' % (k[4:].upper(), '-' if v is None else v) for k, v in us)
                        + ('  ★' if tot > 0 else '  OK'))
    pref = W.load_ped()
    chs = [k for k in sorted(d) if k.startswith('ped_')]
    if not chs:
        res['na'].append('ped')
        res['lines'].append('  pedestal : 로그에 없다')
    elif not pref:
        res['na'].append('ped')
        res['lines'].append('  pedestal : 기준 없음 (scripts/dqwatch.sh --bless --run <R> --part ped --from 0 --to 0 --reason ...)')
    else:
        badch, mx = [], {'f': 0, 's': 0}
        for c in chs:
            if c not in pref:
                continue
            dd = d[c] - pref[c]
            t = 'f' if c.startswith('ped_f') else 's'
            mx[t] = max(mx[t], abs(dd))
            if abs(dd) > (W.ped_tol_f if t == 'f' else W.ped_tol_s):
                badch.append('%s %+d' % (c[4:].upper(), dd))
        if badch:
            res['bad'].append('ped')
        res['lines'].append('  pedestal 기준 대비 최대 차 : FADC %d (허용 %g) · SADC %d (허용 %g)%s' % (
            mx['f'], W.ped_tol_f, mx['s'], W.ped_tol_s, ('  ★ ' + ', '.join(badch[:12])) if badch else '  OK'))
    return res


def daq_summary(daq):
    if daq is None:
        return '-'
    if daq['bad']:
        return 'BAD:' + ','.join(daq['bad'])
    if daq['na']:
        return 'NA:' + ','.join(daq['na'])
    return 'OK'


def write_runqa_event(W, st, now, run, ri, rs, interv, daq, qa_badkeys, cref):
    ts = time.strftime('%Y%m%d-%H%M%S', time.localtime(now))
    ed = W.p('evidence', '%s_dq_runqa_run%s' % (ts, run))
    os.makedirs(ed, exist_ok=True)
    daqbad = bool(daq and daq['bad'])
    verdict = 'ALARM' if (qa_badkeys or daqbad) else 'OK'
    why = []
    if interv:
        why.append('개입 뒤 첫 런')
    if daqbad:
        why.append('DAQ 로그 ' + ','.join(daq['bad']))
    head = 'run %s 런 QA : %s (%s)' % (run, verdict, ' · '.join(why))
    L = [head, '']
    if interv:
        L.append('개입 (직전 런 QA 이후) :')
        for kind, txt in interv:
            L.append('  [%s] %s' % (kind, txt))
        L.append('')
    ng = rs.get('ngroups', W.qa_groups)
    L.append('판정 : %s -- 첫 %d 묶음의 판정 창%s%s' % (verdict, min(ng, W.qa_groups),
             (' (런이 %d 묶음만에 끝나 있는 것만으로 마감)' % ng) if ng < W.qa_groups else '',
             (' 중 기준과 다른 열쇠 : ' + ' '.join(qa_badkeys)) if qa_badkeys else ' 이 모두 기준 안'))
    if daq:
        L.extend(daq['lines'])
    L.append('')
    # 기준 대비 가장 많이 움직인 지표 : 전 런 끝 대 이번 런 첫 묶음
    prevs = [r for r in st['runs'] if str(r).isdigit() and int(r) < int(run)]
    prev = max(prevs, key=int) if prevs else None
    pv = (st['runs'][prev].get('lastv') or {}) if prev else {}
    cur = rs.get('qav') or {}
    rows = sorted(cur.items(), key=lambda kv: -(kv[1][1] or 0))[:12]
    L.append('기준 대비 가장 많이 움직인 지표 (배수 = 벗어난 양 / 유효 경고폭) :')
    L.append('  %-28s %10s %18s %18s' % ('열쇠', '기준', '전 런%s 끝' % (' ' + prev if prev else ''), '이번 런 첫 묶음'))
    for key, v in rows:
        p_ = pv.get(key)
        L.append('  %-28s %10s %18s %18s' % (key, '-' if v[3] is None else '%.4g' % v[3],
                 '-' if not p_ else '%.4g (x%.1f %s)' % (p_[0], p_[1], p_[2][0]),
                 '%.4g (x%.1f %s)' % (v[0], v[1], v[2][0])))
    nojud = {}
    for key, k in st['keys'].items():
        if k.get('run') == run and key not in cur:
            pt, cid, met = key.split(':', 2)
            nojud.setdefault((pt, met), []).append(cid)
    if nojud:
        L.append('')
        L.append('판정 못 한 것 (표본이 모자라거나 기준 없음) :')
        for (pt, met), ids in sorted(nojud.items()):
            L.append('  %s %s : %d 개 (%s%s)' % (pt, met, len(ids), ' '.join(ids[:8]), ' ...' if len(ids) > 8 else ''))
    cf = ri.get('cfgid') or ''
    if cf and not any(v.get('status') != 'provisional' for v in cref.values()):
        L.append('')
        L.append('★ 새 설정(cfgid %s) : 승인된 기준이 없어 첫 %d 묶음으로 잠정 기준을 잡는다 (잠정 기준으로도 알람은 나간다).' % (cf, W.prov_n))
        L.append('  사람이 확인하면 :  scripts/dqwatch.sh --bless --run %s --from <S> --to <E> --part cfg --reason "<사유>"' % run)
    L.append('')
    L.append('상태 : scripts/dqwatch.sh --status')
    atomic_write(os.path.join(ed, 'detail.txt'), '\n'.join(L) + '\n')
    msg = head if len(head) < 180 else head[:177] + '...'
    return ('dq_runqa', run, msg, os.path.join(ed, 'detail.txt'))


def write_event(W, ev, run, lst, ri, now):
    ts = time.strftime('%Y%m%d-%H%M%S', time.localtime(now))
    ed = W.p('evidence', '%s_%s_run%s' % (ts, ev, run))
    os.makedirs(ed, exist_ok=True)
    lst.sort(key=lambda x: (x['part'], str(x['ch']), -(x['mult'] or 0)))
    chans = []
    for x in lst:
        if x['what'] not in chans:
            chans.append(x['what'])
    qa = any(x.get('qa') for x in lst) and ev == 'dq_alarm'
    if ev == 'dq_alarm':
        head = ('새 런 %s 이 기준과 다르다 -- ' % run if qa else '') + '자료 품질 이상 : ' + ', '.join(chans[:4]) + (' 외' if len(chans) > 4 else '')
    elif ev == 'dq_resolved':
        head = '자료 품질 지표가 기준으로 돌아왔다 : ' + ', '.join(chans[:4])
    else:
        head = '짧은 이상 구간이 24 시간에 여러 번 : ' + ', '.join(chans[:4])
    L = [head, '']
    if qa:
        L.append('★ 새 런 %s 의 첫 묶음이 기준과 다르다. 하드웨어를 만진 뒤라면 그 작업이 바꾼 것이다.' % run)
        L.append('  의도한 변화면 : scripts/dqwatch.sh --bless --run %s --from <S> --to <E> --part <fadc|sadc|glob|cfg> --reason "<사유>"' % run)
        L.append('')
    L.append('%-28s %-34s %10s %10s %8s  %s' % ('무엇이', '지표', '기준', '지금', '배수', '런 · 서브런 (시작 · 선언) · 시작 시각'))
    nprov = 0
    nfloor = 0
    for x in lst:
        since = x.get('since', x['t'])
        if ev == 'dq_alarm':
            ss = x.get('since_sub', x['sub0'])
            srun = x.get('since_run', x['run'])
            where = 'run %s sub %s 시작 · %d %s' % (
                x['run'], ss if str(srun) == str(x['run']) else '%s(run %s)' % (ss, srun),
                x['sub1'], '지금' if x.get('again') else '선언')
        else:
            where = 'run %s sub %d-%d' % (x['run'], x['sub0'], x['sub1'])
        tail = ''
        if x.get('again'):
            tail += ' (새 런 QA · 이미 알림 중)' if x.get('qa') else ' (6 시간 재알림)'
        if x.get('prov'):
            nprov += 1
            tail += ' (잠정 기준 — 이 설정의 첫 %d 묶음, 사람 승인 전)' % W.prov_n
        if x.get('floor') and x.get('weff') is not None:
            nfloor += 1
            tail += ' (정상 흔들림 바닥 : 경고폭 %.4g -> %.4g)' % (x.get('wint') or 0, x['weff'])
        L.append('%-28s %-34s %10s %10s %8s  %s  %s%s' % (
            x['what'], x['name'] + ' [' + x['metric'] + ']', fmtv(x['ref'], x['mode']), fmtv(x['v'], x['mode']),
            '-' if x['mult'] is None else 'x%.1f' % x['mult'], where, fmt_t(since), tail))
        if ev == 'dq_intermittent':
            L.append('    짧은 구간 (OK 로 돌아와 닫힌 구간) : ' + ', '.join(
                '%s (ALARM %d 창%s)' % (fmt_t(e['t']), e['n'], (' · WARN %d 창' % e['nw']) if e.get('nw') else '')
                for e in x.get('eps', [])))
        if x.get('cum'):
            L.append('    ★ 경고~알림 경계에 걸쳐 이어진다 : ALARM %d 창 · WARN %d 창 · OK 0 (한 이상 구간 안 ALARM 누적 %d 로 선언)'
                     % (x['cum'][0], x['cum'][1], W.ep_alarms))
    if nprov:
        L.append('')
        L.append('★ 잠정 기준 %d 줄 : 이 설정(cfgid %s)의 첫 %d 묶음 중앙값이다. 사람이 확인하면 :' % (nprov, ri.get('cfgid', '?'), W.prov_n))
        L.append('  scripts/dqwatch.sh --bless --run <R> --from <S> --to <E> --part cfg --reason "<사유>"')
    L.append('')
    L.append('배수 = 기준에서 벗어난 양 / 유효 경고폭. 유효 폭 = max(허용폭 표 tools/dqwatch/metrics.tsv, %g x 기준 창 값의 흩어짐 sigma)'
             ' (알람은 %g sigma). rel 지표의 기준·지금은 값 그대로, 벗어난 양은 비율' % (W.sig_w, W.sig_a))
    if nfloor:
        L.append('  (정상 흔들림 바닥이 폭을 넓힌 줄 %d -- 기준 구간에서 창 값 자체가 그만큼 흔들렸다)' % nfloor)
    L.append('')
    L.append('-- 볼 곳 --')
    for h in sorted(set(x['hint'] for x in lst)):
        L.append('  * ' + HINTS.get(h, h))
    L.append('')
    if ev == 'dq_alarm':
        L.append('고친 뒤 기대값 : 위 표의 기준 열. 기준으로 돌아와 연속 %d 창 · %d 분이면 dq_resolved 가 스스로 온다.' % (W.resolve_n, W.resolve_min))
        L.append('알려진 문제로 접어 두려면 : scripts/dqwatch.sh --ack <열쇠> --until <날짜> --reason "<사유>"')
        L.append('  열쇠 : ' + ' '.join(sorted(set(x['key'] for x in lst))))
    L.append('이 구간은 %s 에 남아 분석에서 가를 수 있다.' % W.p('dq_flags.tsv'))
    L.append('증거 폴더 : ' + ed)
    L.append('상태 : scripts/dqwatch.sh --status')
    body = '\n'.join(L) + '\n'
    atomic_write(os.path.join(ed, 'detail.txt'), body)
    # 증거 : 그 묶음들의 지문과 기준
    try:
        gis = set(x['gi'] for x in lst)
        with open(os.path.join(ed, 'fp.tsv'), 'w') as fo:
            for line in open(W.p('fp', '%s.tsv' % run)):
                c = line.split('\t')
                if len(c) > 2 and c[2].isdigit() and int(c[2]) in gis:
                    fo.write(line)
        for f in ('persistent.tsv', 'cfg-%s.tsv' % ri.get('cfgid', '')):
            src = W.p('ref', f)
            if os.path.isfile(src):
                atomic_write(os.path.join(ed, 'ref_' + f), open(src).read())
        lst_f = [x for x in lst if x['part'] == 'F']
        if lst_f:
            g = lst_f[0]['gi']
            src = W.p('wf', run, 'g%05d.root' % g)
            if os.path.isfile(src):
                open(os.path.join(ed, 'wf_now.root'), 'wb').write(open(src, 'rb').read())
            if os.path.isfile(W.p('ref', 'wf.root')):
                open(os.path.join(ed, 'wf_ref.root'), 'wb').write(open(W.p('ref', 'wf.root'), 'rb').read())
    except OSError:
        pass
    msg = head if len(head) < 180 else head[:177] + '...'
    return (ev, run, msg, os.path.join(ed, 'detail.txt'))


# ---------------------------------------------------------------- DAQ 로그 (런 QA)

import re

USB_RE = re.compile(r'LIBUSB|TIMEOUT|OVERFLOW')


def find_daqlog(roots, name):
    """TCB/FADCDAQ/SADCDAQ 로그를 scripts/postrun.sh 의 find_tcblog 와 같은 순서로 찾는다.
    roots = [로그 뿌리(/scratch/DAQ_LOG), ..., 평면 폴더(/Data_ssd/LOG)] -- 뿌리마다 RAW_log -> RAW_log.old<최신부터> -> 평면."""
    for r in roots:
        if not r or not os.path.isdir(r):
            continue
        c = os.path.join(r, 'RAW_log', name)
        if os.path.isfile(c):
            return c
        try:
            olds = sorted([d for d in os.listdir(r) if d.startswith('RAW_log.old')], reverse=True)
        except OSError:
            olds = []
        for d in olds:
            c = os.path.join(r, d, name)
            if os.path.isfile(c):
                return c
        c = os.path.join(r, name)
        if os.path.isfile(c):
            return c
    return None


def parse_tcblog(path):
    """-> dict : aligned(DRAM 정렬 줄 수) · failalign · usb_tcb · ped_f0..(FADC 런 시작 pedestal) · ped_s1..30 (SADC).
    FADC DRAM 줄이 하나도 없으면 aligned/failalign 은 None (FADC 가 없는 설정)."""
    d = {'aligned': 0, 'failalign': 0, 'usb_tcb': 0, 'dramlines': 0}
    sec = ''
    try:
        f = open(path, errors='replace')
    except OSError:
        return None
    for line in f:
        if 'is aligned' in line and 'DRAM' in line:
            d['aligned'] += 1
            d['dramlines'] += 1
        elif 'Fail to align' in line:
            d['failalign'] += 1
            d['dramlines'] += 1
        if USB_RE.search(line):
            d['usb_tcb'] += 1
        if 'FADC PEDESTALS' in line:
            sec = '' if sec == 'F' else 'F'
            continue
        if 'SADC PEDESTALS' in line:
            sec = '' if sec == 'S' else 'S'
            continue
        if sec == 'F' and 'ped_f0' not in d:
            nums = re.sub(r'\[mid=\s*\d+\]', ' ', line).split()
            vals = [int(x) for x in nums if x.isdigit()]
            for i, v in enumerate(vals):
                d['ped_f%d' % i] = v
        elif sec == 'S':
            for ch, v in re.findall(r'ch(\d+)\s*=\s*(\d+)', line):
                d.setdefault('ped_s%d' % int(ch), int(v))
    f.close()
    if d['dramlines'] == 0:
        d['aligned'] = None
        d['failalign'] = None
    return d


def daqlog_info(roots, run):
    """런의 TCB(+ FADCDAQ · SADCDAQ) 로그 -> dict, 없으면 {'tcb': None}."""
    r6 = '%06d' % int(run)
    tcb = find_daqlog(roots, 'TCB_%s.log' % r6)
    if not tcb:
        return {'tcb': None}
    d = parse_tcblog(tcb) or {}
    d['tcb'] = tcb
    for nm in ('FADCDAQ', 'SADCDAQ'):
        fp_ = find_daqlog(roots, '%s_%s.log' % (nm, r6))
        n = None
        if fp_:
            try:
                n = sum(1 for line in open(fp_, errors='replace') if USB_RE.search(line))
            except OSError:
                n = None
        d['usb_' + nm.lower()[:4]] = n
    return d


def daqlog_roots(a):
    r = getattr(a, 'daqlog_roots', None) or os.environ.get('DQWATCH_DAQLOG_ROOTS') or '/scratch/DAQ_LOG:/Data_ssd/LOG:/scratch/LOG'
    return [x for x in r.split(':') if x]


def daqscan(a):
    """읽기 전용 : 런 범위의 TCB 로그 -> 표 (run tcb aligned failalign usb_tcb usb_fadc usb_sadc ped_f0..3 ped_s1..30)."""
    roots = daqlog_roots(a)
    cols = ['aligned', 'failalign', 'usb_tcb', 'usb_fadc', 'usb_sadc'] + ['ped_f%d' % i for i in range(4)] + ['ped_s%d' % i for i in range(1, 31)]
    print('#run\tlog\t' + '\t'.join(cols))
    for run in range(int(a.frm), int(a.to) + 1):
        d = daqlog_info(roots, run)
        if not d.get('tcb'):
            continue
        print('%d\t%s\t%s' % (run, d['tcb'], '\t'.join('-' if d.get(c) is None else str(d.get(c)) for c in cols)))


# ---------------------------------------------------------------- 상태 · 요약

def coverage(W, st, now):
    """지금 판정되는 열쇠의 몫. 판정 = 상한 창(dqwatch_window_h) 안에 판정이 있었다."""
    tot, ok, na = 0, 0, {}
    for key, k in st.get('keys', {}).items():
        tot += 1
        lj = k.get('last_judged', 0)
        if lj and now - lj <= W.window_h * 3600 * 1.5:
            ok += 1
        else:
            since = k.get('na_since') or 0
            part, cid, metric = key.split(':', 2)
            na.setdefault((part, metric), []).append((cid, since))
    return tot, ok, na


def na_lines(na, now, maxn=12):
    out = []
    for (part, metric), lst in sorted(na.items()):
        hs = [(now - s) / 3600.0 for c, s in lst if s]
        hmax = max(hs) if hs else 0
        ids = [c for c, s in lst]
        out.append('판정 못 함 : %s %s (%d 개 : %s%s) %s' % (
            part, metric, len(ids), ' '.join(ids[:8]), ' ...' if len(ids) > 8 else '',
            ('%.0f 시간째' % hmax) if hmax else '기준·표본 없음'))
    return out[:maxn] + (['... (그 밖 %d 줄)' % (len(out) - maxn)] if len(out) > maxn else [])


def prov_line(W, st):
    """마지막 런 설정(cfgid)의 잠정 기준 수와 승인 안내. 없으면 빈 문자열."""
    runs = sorted(st.get('runs', {}), key=lambda x: int(x) if str(x).isdigit() else -1)
    if not runs:
        return ''
    run = runs[-1]
    ri = W.runinfo(run)
    cf = ri.get('cfgid')
    if not cf:
        return ''
    n = sum(1 for v in W.load_ref(cf).values() if v['status'] == 'provisional')
    if not n:
        return ''
    return ('잠정 기준 %d 개 (cfgid %s, 사람 승인 전 -- 알람은 나간다) : '
            'scripts/dqwatch.sh --bless --run %s --from <S> --to <E> --part cfg --reason "…" 로 승인' % (n, cf, run))


def collect_lines(a, now):
    """요약 첫머리 '수집 상태' : (줄 목록, 제목 꼬리). heartbeat 를 못 읽어도 줄은 만든다."""
    hbf = getattr(a, 'hb', None) or os.environ.get('DQWATCH_HB') or '/Data/LOG/rcterm.hb'
    hb = {}
    try:
        for line in open(hbf, errors='replace'):
            if '=' in line:
                k, v = line.rstrip('\n').split('=', 1)
                hb[k.strip()] = v.strip()
    except OSError:
        hb = None
    sup = os.environ.get('DQWATCH_SUP_ALIVE')
    if sup is None:
        try:
            import subprocess
            sup = '1' if subprocess.run(['pgrep', '-x', 'rcsupervisor'], stdout=subprocess.DEVNULL,
                                        stderr=subprocess.DEVNULL).returncode == 0 else '0'
        except OSError:
            sup = '?'
    supt = {'1': '감시자 살아 있음', '0': '감시자 없음'}.get(sup, '감시자 확인 못 함')
    running = False
    if hb is None:
        l1 = '수집 : heartbeat 를 읽지 못함 (%s) · %s' % (hbf, supt)
    else:
        try:
            age = now - int(float(hb.get('time', '0')))
        except ValueError:
            age = -1
        ph = hb.get('phase', '?')
        rate = ''
        d0 = hb.get('daq0', '')
        if ' ar=' in d0:
            rate = ' · FADC %s Hz' % d0.split(' ar=', 1)[1].split()[0]
        running = ph == 'running' and 0 <= age <= 600
        agetxt = ('%.0f 분 전' % (age / 60.0)) if 0 <= age < 7200 else ('%.0f 시간 전' % (age / 3600.0)) if age >= 0 else '시각 모름'
        if running:
            l1 = '수집 : run %s running sub %s%s · %s' % (hb.get('run', '?'), hb.get('subrun', '?'), rate, supt)
        else:
            l1 = '수집 : 서 있음 — heartbeat phase=%s run %s (%s) · %s' % (ph, hb.get('run', '?'), agetxt, supt)
    L = [l1]
    tailtxt = ''
    hold = W_params_hold(a)
    if hold and os.path.exists(hold):
        try:
            hh = (now - os.stat(hold).st_mtime) / 3600.0
            first = (open(hold, errors='replace').readline().strip())[:80]
        except OSError:
            hh, first = 0, ''
        L.append('★ 멈춤 파일이 있습니다 (%.0f 시간째) — 자동 재기동이 꺼져 있습니다. 내용 : %s' % (hh, first))
        if not running:
            tailtxt = ' (수집 서 있음 · hold %.0f 시간)' % hh
    return L, tailtxt


def W_params_hold(a):
    p = load_params(getattr(a, 'params', None))
    return p.get('chain_hold_file', '/Data_ssd/LOG/chainwatch.hold')


def status(a):
    W = Work(a, create=False)
    now = now_epoch(a)
    st = W.load_state()
    acks = W.acks(now)
    print('dqwatch 판정 상태  %s   (%s)' % (time.strftime('%F %T', time.localtime(now)), W.w))
    pers = W.load_ref()
    parts = sorted(set(k[0] for k in pers))
    print('  기준(persistent) : %s' % (('부분 ' + ' '.join(parts) + ' · 열쇠 %d' % len(pers)) if pers else '★ 없음 -- 런을 넘는 지표를 판정하지 않는다 (--bless 로 만든다)'))
    pl = prov_line(W, st)
    if pl:
        print('  ' + pl)
    for run, rs in sorted(st.get('runs', {}).items(), key=lambda x: int(x[0]))[-2:]:
        ri = W.runinfo(run)
        cr = W.load_ref(ri.get('cfgid')) if ri.get('cfgid') else {}
        sts = sorted(set(v['status'] for v in cr.values()))
        print('  런 %s : 판정한 묶음 %d (마지막 묶음 %d) · cfgid %s 기준 %s' % (
            run, rs.get('ngroups', 0), rs.get('last_group', -1), ri.get('cfgid', '?'),
            '/'.join(sts) if sts else '★ 없음 (잠정 기준을 모으는 중)'))
    print('  ' + widened_line(W, recent_cfgids(W, st)))
    tot, ok, na = coverage(W, st, now)
    print('  판정 범위(coverage) : %d / %d 열쇠 (%.0f %%) 가 최근 %.0f 시간 안에 판정됐다' % (ok, tot, 100.0 * ok / tot if tot else 0, W.window_h * 1.5))
    act = [(key, k) for key, k in st.get('keys', {}).items() if k.get('active')]
    if act:
        print('  ★ 알림 중 %d :' % len(act))
        for key, k in sorted(act):
            l = k.get('last') or {}
            print('     %-28s %s 부터 · 지금 %s (x%s)%s%s' % (key, fmt_t(k.get('since')), l.get('level'),
                  '%.1f' % l['mult'] if l.get('mult') is not None else '-', ' [접어 둠]' if key in acks else '',
                  (' [정상 흔들림 바닥 : 유효 경고폭 %.4g]' % l['weff']) if l.get('floor') and l.get('weff') is not None else ''))
    else:
        print('  알림 중 없음')
    warn = [(key, k) for key, k in st.get('keys', {}).items() if (k.get('last') or {}).get('level') in ('WARN', 'ALARM') and not k.get('active')]
    if warn:
        print('  경고/알람(알림 전) %d : %s' % (len(warn), ' '.join(sorted(x[0] for x in warn)[:10])))
    if acks:
        print('  접어 둔 것 :')
        for key, v in sorted(acks.items()):
            print('     %s ~%s %s' % (key, fmt_t(v['until']), v['reason']))
    for ln in na_lines(na, now):
        print('  ' + ln)
    f = W.p('runqa.tsv')
    if os.path.isfile(f):
        last = open(f).read().splitlines()[-3:]
        for ln in last:
            c = ln.split('\t')
            print('  런 QA : run %s %s %s %s%s%s' % (c[0], c[1], c[3], c[4] if len(c) > 4 else '',
                  (' · DAQ 로그 ' + c[5]) if len(c) > 5 else '', (' · 개입 ' + c[6]) if len(c) > 6 and c[6] != '-' else ''))


def digest(a):
    W = Work(a)
    now = now_epoch(a)
    st = W.load_state()
    since = now - 86400
    cnt = {'OK': 0, 'WARN': 0, 'ALARM': 0, 'NA': 0}
    f = W.p('counts.tsv')
    if os.path.isfile(f):
        for line in open(f):
            c = line.rstrip('\n').split('\t')
            if len(c) >= 8 and c[3].lstrip('-').isdigit() and int(c[3]) >= since:
                for i, lv in enumerate(('OK', 'WARN', 'ALARM', 'NA')):
                    cnt[lv] += int(c[4 + i])
    CL, ctail = collect_lines(a, now)
    L = CL + ['지난 24 시간 판정 창 : OK %d · WARN %d · ALARM %d · 판정 못 함(NA) %d' % (cnt['OK'], cnt['WARN'], cnt['ALARM'], cnt['NA'])]
    tot, ok, na = coverage(W, st, now)
    L.append('판정 범위(coverage) : %d / %d 열쇠 (%.0f %%)' % (ok, tot, 100.0 * ok / tot if tot else 0))
    act = sorted(key for key, k in st.get('keys', {}).items() if k.get('active'))
    L.append('진행 중 알림 : ' + (' '.join(act) if act else '없음'))
    eps = []
    if os.path.isfile(W.p('episodes.tsv')):
        for line in open(W.p('episodes.tsv')):
            c = line.rstrip('\n').split('\t')
            if len(c) >= 5 and c[2].isdigit() and int(c[2]) >= since:
                eps.append('%s %s (%s 창)' % (c[0], c[3], c[4]))
    L.append('짧은 이상 구간 : ' + ('; '.join(eps[:20]) if eps else '없음'))
    acks = W.acks(now)
    L.append('접어 둔 것 : ' + (' '.join('%s(~%s)' % (k, fmt_t(v['until'])) for k, v in acks.items()) if acks else '없음'))
    pers = W.load_ref()
    L.append('기준(persistent) : ' + ('열쇠 %d' % len(pers) if pers else '★ 없음'))
    L.append(widened_line(W, recent_cfgids(W, st)))
    pl = prov_line(W, st)
    if pl:
        L.append(pl)
    L.extend(na_lines(na, now, 20))
    L.append('')
    L.append('★ 이 요약이 오지 않는 날은 감시가 멎은 것이다. 상태 : scripts/dqwatch.sh --status')
    ed = W.p('evidence', time.strftime('%Y%m%d-%H%M%S', time.localtime(now)) + '_dq_digest')
    os.makedirs(ed, exist_ok=True)
    atomic_write(os.path.join(ed, 'detail.txt'), '\n'.join(L) + '\n')
    msg = '일일 요약 : WARN %d · ALARM %d · 알림 중 %d · coverage %.0f %%%s' % (cnt['WARN'], cnt['ALARM'], len(act), 100.0 * ok / tot if tot else 0, ctail)
    st['last_digest'] = now
    W.save_state(st)
    if a.events:
        append(a.events, '\t'.join(('dq_digest', '-', msg, os.path.join(ed, 'detail.txt'))))
    print('\n'.join(L))


# ---------------------------------------------------------------- bless · ack

def bless(a):
    W = Work(a)
    now = now_epoch(a)
    run = str(a.run)
    ri = W.runinfo(run)
    fp, nbad, first_bad = read_fp(W, run)
    if a.part != 'ped' and not any(g.get('B') for g in fp.values()):
        print('★ fp/%s.tsv 에 묶음이 없다 -- 먼저 지문을 뽑을 것 : scripts/dqwatch.sh --seed --run %s --from %d --to %d' % (run, run, a.frm, min(a.to, 99999)))
        return
    want = {'fadc': ('F',), 'sadc': ('S',), 'glob': ('G',), 'all': ('F', 'S', 'G'), 'cfg': ('F', 'S', 'G'), 'ped': ()}[a.part]
    if a.part in ('glob', 'all', 'ped'):
        bless_ped(W, a, run, now)
        if a.part == 'ped':
            return
    start = int(float(ri.get('start') or 0))
    items = {}
    for gi in sorted(fp):
        g = fp[gi]
        B = g.get('B')
        if not B or B['nfiles'] <= 0 or B['sub0'] < a.frm or B['sub1'] > a.to:
            continue
        t0 = start + B['sub0'] * 60
        t1 = start + (B['sub1'] + 1) * 60
        for part, ch, metric, v, n in g['v']:
            m = W.M.get(metric)
            if not m or m['part'] != part or part not in want or n <= 0:
                continue
            if a.part == 'cfg' and not m['cfgdep']:
                continue
            if a.part in ('fadc', 'sadc', 'glob') and m['cfgdep']:
                continue
            if a.part == 'all' and m['cfgdep']:
                continue
            if m['mode'] == 'level':
                continue
            items.setdefault((part, chan_id(part, ch, ri), metric), []).append((v, n, t0, t1))
    cfgid = ri.get('cfgid') if a.part == 'cfg' else None
    if a.part == 'cfg' and not cfgid:
        print('cfgid 를 모른다 (runinfo/%s.env)' % run)
        return
    ref = W.load_ref(cfgid)
    src = 'run %s sub %d-%d' % (run, a.frm, a.to)
    changed = 0
    # 기준 = 그 구간을 판정과 똑같이 창으로 잘라 만든 창 값들의 중앙값 (판정 창은 표본 가중 결합이므로 묶음 중앙값들의
    # 중앙값과 다르다 -- 표본이 적은 Type B 에서 3~7 %). sigma = 1.4826 x MAD(창 값), 창 5 개 미만이면 없음
    status = a.status if getattr(a, 'status', None) else 'blessed'
    for k, lst in sorted(items.items()):
        m = W.M[k[2]]
        if sum(x[1] for x in lst) < max(1, m['minn']):
            continue
        newv, sg, nw = ref_from_windows(windows(m, lst, W.window_h))
        if newv is None:
            continue
        old = ref.get(k)
        ref[k] = {'ref': newv, 'n': str(len(lst)), 'status': status, 'src': src, 'sigma': sg, 'nwin': str(nw)}
        append(W.p('ref', 'bless.log'), '%s\t%s\t%s\t%s\t%s\t%s:%s:%s\t%s -> %.6g\t%s\tsigma=%s nwin=%d status=%s' % (
            time.strftime('%F %T', time.localtime(now)), a.who, a.part, cfgid or 'persistent', src,
            k[0], k[1], k[2], '-' if not old else '%.6g' % old['ref'], newv, a.reason,
            '-' if sg is None else '%.4g' % sg, nw, status))
        changed += 1
    W.save_ref(ref, cfgid)
    # 바닥 때문에 넓어진 열쇠 : 이 구간의 흔들림을 '평소' 로 받아들인다는 뜻이라 승인하는 사람이 보고 정한다
    wl = [x for x in widened(W, ref) if tuple(x[0].split(':', 2)) in items] if status != 'provisional' else []
    print('정상 흔들림 바닥으로 경고폭이 넓어진 열쇠 %d 개%s' % (len(wl), ' :' if wl else ''))
    for key, w0, w1, x in wl:
        print('   %-28s 고유 경고폭 %.4g -> 유효 %.4g (x%.1f)' % (key, w0, w1, x))
        append(W.p('ref', 'bless.log'), '%s\t%s\t%s\t%s\t%s\t%s\twiden %.4g -> %.4g x%.2f' % (
            time.strftime('%F %T', time.localtime(now)), a.who, a.part, cfgid or 'persistent', src, key, w0, w1, x))
    # 이어 붙이던 창 · 알림 상태 : 기준이 바뀐 열쇠는 연속 셈을 새로 시작한다 (알림 중이면 다음 창에서 판정)
    st = W.load_state()
    for k in items:
        key = '%s:%s:%s' % k
        if key in st['keys']:
            st['keys'][key]['ca'] = 0
    if cfgid:
        st['prov'].pop(cfgid, None)
    W.save_state(st)
    print('BLESS %s %s : 열쇠 %d 개 (%s)' % (a.part, cfgid or 'persistent', changed, src))


def bless_ped(W, a, run, now):
    """그 런의 TCB 로그에서 런 시작 pedestal 을 읽어 ref/ped.tsv 로 (런 QA 의 pedestal 기준)."""
    d = daqlog_info(daqlog_roots(a), run)
    chs = [k for k in sorted(d) if k.startswith('ped_')]
    if not chs:
        print('기준 pedestal : run %s 의 TCB 로그(%s)에서 pedestal 을 못 읽었다 -- 그대로 둔다' % (run, d.get('tcb') or '없음'))
        return
    old = W.load_ped()
    lines = ['#ch\tvalue\tsource']
    for c in chs:
        lines.append('%s\t%d\trun %s %s' % (c, d[c], run, d['tcb']))
    os.makedirs(W.p('ref'), exist_ok=True)
    atomic_write(W.p('ref', 'ped.tsv'), '\n'.join(lines) + '\n')
    append(W.p('ref', 'bless.log'), '%s\t%s\tped\tpersistent\trun %s\tpedestal %d 채널 (전 %d)\t%s' % (
        time.strftime('%F %T', time.localtime(now)), a.who, run, len(chs), len(old), a.reason))
    print('기준 pedestal : run %s 의 %d 채널 -> %s' % (run, len(chs), W.p('ref', 'ped.tsv')))


def ack(a):
    W = Work(a)
    s = a.until
    try:
        until = int(time.mktime(time.strptime(s, '%Y-%m-%dT%H:%M' if 'T' in s else '%Y-%m-%d')))
    except ValueError:
        print('--until 은 YYYY-MM-DD 또는 YYYY-MM-DDTHH:MM')
        return
    append(W.p('acks.tsv'), '%s\t%d\t%s\t%s' % (a.key, until, a.who, a.reason))
    print('ACK %s ~%s : %s' % (a.key, s, a.reason))


def unack(a):
    W = Work(a)
    append(W.p('acks.tsv'), '%s\tUNACK\t%s\t-' % (a.key, a.who))
    print('UNACK %s' % a.key)


def refstat(a):
    W = Work(a, create=False)
    if not os.path.isdir(W.p('ref')):
        print('기준 폴더 없음 (%s)' % W.p('ref'))
        return
    for f in sorted(os.listdir(W.p('ref'))):
        if f.endswith('.tsv'):
            n = sum(1 for line in open(W.p('ref', f)) if not line.startswith('#'))
            print('%-24s 열쇠 %d' % (f, n))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('cmd', choices=['judge', 'status', 'digest', 'bless', 'ack', 'unack', 'refstat', 'daqscan'])
    ap.add_argument('--work', default=None)
    ap.add_argument('--params')
    ap.add_argument('--metrics')
    ap.add_argument('--run')
    ap.add_argument('--now')
    ap.add_argument('--events')
    ap.add_argument('--from', dest='frm', type=int, default=0)
    ap.add_argument('--to', type=int, default=10 ** 9)
    ap.add_argument('--part', choices=['fadc', 'sadc', 'glob', 'cfg', 'all', 'ped'], default='all')
    ap.add_argument('--db', default=None)
    ap.add_argument('--fieldlog', default=None)
    ap.add_argument('--reason', default='')
    ap.add_argument('--who', default=os.environ.get('USER', '?'))
    ap.add_argument('--key')
    ap.add_argument('--until')
    ap.add_argument('--hb')
    ap.add_argument('--daqlog-roots', dest='daqlog_roots', default=None,
                    help='DAQ 로그 뿌리 (: 구분, 기본 /scratch/DAQ_LOG:/Data_ssd/LOG:/scratch/LOG -- /scratch/LOG 는 로그 회전 전 옛 자리)')
    ap.add_argument('--status', dest='status', default=None, help='bless : 기준 상태 표기 (기본 blessed, 예 confirmed)')
    a = ap.parse_args()
    if a.cmd != 'daqscan' and not a.work:
        ap.error('--work 가 필요하다')
    if a.cmd in ('judge', 'bless') and not a.run:
        ap.error('--run 이 필요하다')
    if a.cmd == 'bless' and not a.reason:
        ap.error('--reason 이 필요하다 (기준을 바꾸는 사유)')
    if a.cmd in ('ack', 'unack') and not a.key:
        ap.error('--key 가 필요하다')
    if a.cmd == 'ack' and (not a.until or not a.reason):
        ap.error('--until 과 --reason 이 필요하다')
    globals()[a.cmd](a)


if __name__ == '__main__':
    main()
