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
import statistics
import sys
import time

HERE = os.path.dirname(os.path.abspath(__file__))
INF = float('inf')

HINTS = {
    'fbase':  'FADC 기준선이 흔들린다 -- 신호 케이블 접지·차폐·종단, FADC 입력단. 2026-06-14 PMT A 는 기준선 10~90 % 폭이 2 -> 12 ADC 였다 (CLAUDE.md 11.259)',
    'fshape': 'FADC 파형 모양이 기준과 다르다 -- PMT 신호 경로(커넥터·케이블·종단·베이스). 가르는 법 : FADC 입력에서 A·B 케이블을 맞바꿔 일그러짐이 따라가는지 (11.259 · 11.260). 평균 파형은 증거 폴더의 wf_now.root 대 wf_ref.root',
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
    def __init__(self, a):
        self.w = a.work
        self.params = load_params(getattr(a, 'params', None))
        self.mfile = getattr(a, 'metrics', None) or os.path.join(HERE, 'metrics.tsv')
        self.M = load_metrics(self.mfile, self.params)
        self.window_h = float(self.params.get('dqwatch_window_h', 6))
        self.realert_h = float(self.params.get('dqwatch_realert_h', 6))
        self.resolve_n = int(self.params.get('dqwatch_resolve_windows', 10))
        self.fast_x = float(self.params.get('dqwatch_fast_factor', 2.5))
        self.prov_n = int(self.params.get('dqwatch_provisional_groups', 30))
        self.qa_groups = int(self.params.get('dqwatch_qa_groups', 3))
        self.int_n = int(self.params.get('dqwatch_intermittent_n', 2))
        for d in ('fp', 'ref', 'runinfo', 'evidence'):
            os.makedirs(os.path.join(self.w, d), exist_ok=True)

    def p(self, *x):
        return os.path.join(self.w, *x)

    # ---- 상태
    def load_state(self):
        try:
            return json.load(open(self.p('state.json')))
        except (OSError, ValueError):
            return {'runs': {}, 'keys': {}, 'prov': {}, 'last_digest': 0}

    def save_state(self, st):
        atomic_write(self.p('state.json'), json.dumps(st, ensure_ascii=False, indent=0, sort_keys=True))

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
                    r[(c[0], c[1], c[2])] = {'ref': float(c[3]), 'n': c[4], 'status': c[5], 'src': c[6] if len(c) > 6 else ''}
        return r

    def save_ref(self, r, cfgid=None):
        lines = ['#part\tid\tmetric\tref\tngroups\tstatus\tsource']
        for k in sorted(r):
            v = r[k]
            lines.append('%s\t%s\t%s\t%.6g\t%s\t%s\t%s' % (k[0], k[1], k[2], v['ref'], v['n'], v['status'], v.get('src', '')))
        atomic_write(self.ref_file(cfgid), '\n'.join(lines) + '\n')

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
    """fp/<run>.tsv -> {grp: {'B': (...), 'v': [(part, ch, metric, value, n), ...]}}"""
    g = {}
    f = W.p('fp', '%s.tsv' % run)
    if not os.path.isfile(f):
        return g
    for line in open(f):
        c = line.rstrip('\n').split('\t')
        if len(c) < 2:
            continue
        if c[0] == 'B' and len(c) >= 8:
            gi = int(c[2])
            g.setdefault(gi, {'v': []})['B'] = {'sub0': int(c[3]), 'sub1': int(c[4]), 'nfiles': int(c[5]), 'nev': int(c[6]), 'live': float(c[7])}
        elif c[0] in ('F', 'S', 'G') and len(c) >= 7:
            gi = int(c[2])
            g.setdefault(gi, {'v': []})['v'].append((c[0], c[3], c[4], fnum(c[5]), int(float(c[6]))))
    return g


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


def evaluate(m, v, ref):
    """-> (level, d, mult, fast). level OK/WARN/ALARM/NA, d = 벗어난 양(모드 단위), mult = |d|/경고폭"""
    if v is None:
        return 'NA', None, None, False
    if m['mode'] == 'level':
        d = v
    elif ref is None:
        return 'NA', None, None, False
    elif m['mode'] == 'rel':
        if ref <= 0:
            return 'NA', None, None, False
        d = v / ref - 1.0
    else:
        d = v - ref
    if m['dir'] == 'up' and d < 0:
        d0 = 0.0
    elif m['dir'] == 'down' and d > 0:
        d0 = 0.0
    else:
        d0 = d
    if m['mode'] == 'level' and m['dir'] == 'up':
        w, al = m['warn_up'], m['alarm_up']
        x = d
    elif d0 >= 0:
        w, al = m['warn_up'], m['alarm_up']
        x = d0
    else:
        w, al = m['warn_dn'], m['alarm_dn']
        x = -d0
    mult = x / w if w > 0 else 0.0
    if x >= al:
        return 'ALARM', d, mult, (al != INF and x >= W_FAST[0] * al)
    if x >= w:
        return 'WARN', d, mult, False
    return 'OK', d, mult, False


W_FAST = [2.5]


# ---------------------------------------------------------------- judge

def judge(a):
    W = Work(a)
    W_FAST[0] = W.fast_x
    now = now_epoch(a)
    run = str(a.run)
    st = W.load_state()
    ri = W.runinfo(run)
    start = int(float(ri.get('start') or 0))
    cfgid = ri.get('cfgid') or ''
    pers = W.load_ref()
    cref = W.load_ref(cfgid) if cfgid else {}
    acks = W.acks(now)
    fp = read_fp(W, run)
    rs = st['runs'].setdefault(run, {'last_group': -1, 'ngroups': 0, 'qa_done': 0})
    keys = st['keys']
    prov = st['prov'].setdefault(cfgid, {}) if cfgid else {}
    items = {'dq_alarm': [], 'dq_resolved': [], 'dq_intermittent': []}
    qa_bad = []
    new_groups = sorted(g for g in fp if g > rs['last_group'] and 'B' in fp[g])
    flags_lines, judged_lines, first_lines, count_lines = [], [], [], []
    ref_changed = False
    for gi in new_groups:
        B = fp[gi]['B']
        if B['nfiles'] <= 0:
            rs['last_group'] = gi
            continue
        t = start + B['sub0'] * 60 if start > 0 else now
        t1 = start + (B['sub1'] + 1) * 60 if start > 0 else now
        qa = rs['ngroups'] < W.qa_groups
        cnt = {}
        for part, ch, metric, val, n in fp[gi]['v']:
            m = W.M.get(metric)
            if not m or m['part'] != part:
                continue
            cid = chan_id(part, ch, ri)
            key = '%s:%s:%s' % (part, cid, metric)
            # 잠정 기준 모으기 (설정 의존 지표, 그 cfgid 에 기준이 아직 없을 때)
            if m['cfgdep'] and cfgid and (part, cid, metric) not in cref and val is not None and n > 0:
                prov.setdefault(key, []).append(val)
                if len(prov[key]) >= W.prov_n:
                    cref[(part, cid, metric)] = {'ref': statistics.median(prov[key]), 'n': str(len(prov[key])),
                                                 'status': 'provisional', 'src': 'auto run %s ..grp %d' % (run, gi)}
                    prov.pop(key, None)
                    ref_changed = True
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
            level, d, mult, fast = evaluate(m, v, refv)
            if level == 'ALARM' and r and r['status'] == 'provisional':
                level = 'WARN'          # 잠정 기준으로는 경고까지만
            k['last'] = {'level': level, 'v': v, 'ref': refv, 't': t1, 'mult': mult, 'sub0': buf[0][4], 'sub1': buf[-1][5]}
            if level == 'NA':
                if not k['na_since']:
                    k['na_since'] = buf[0][2]
                cnt['NA'] = cnt.get('NA', 0) + 1      # 기준 없음 : 줄은 남기지 않는다 (status 에 ★)
                continue
            k['na_since'] = 0
            k['last_judged'] = t1
            if k.get('first_run') != run:
                k['first_run'] = run
                first_lines.append('%s\t%s\t%d\t%d\t%d' % (run, key, (t1 - start) if start > 0 else -1, nn, len(buf)))
            cnt[level] = cnt.get(level, 0) + 1
            if level != 'OK':
                judged_lines.append('%s\t%d\t%d\t%d\t%s\t%.5g\t%s\t%s\t%s\t%d' % (
                    run, buf[0][4], buf[-1][5], buf[0][2], key, v, level,
                    '-' if refv is None else '%.5g' % refv, '-' if mult is None else '%.2f' % mult, nn))
            if level in ('WARN', 'ALARM'):
                flags_lines.append('%s\t%d\t%d\t%s\t%s\t%s\t%s\t%s\t%.5g\t%s\t%s\t%.2f' % (
                    run, buf[0][4], buf[-1][5], time.strftime('%F %T', time.localtime(buf[0][2])),
                    part, ch, cid, metric, v, '-' if refv is None else '%.5g' % refv, level, mult or 0))
            desc = {'key': key, 'what': describe(part, ch, ri), 'name': m['name'], 'metric': metric, 'v': v, 'ref': refv,
                    'mult': mult, 'mode': m['mode'], 't': buf[0][2], 'sub0': buf[0][4], 'sub1': buf[-1][5],
                    'hint': m['hint'], 'run': run, 'qa': qa, 'acked': key in acks, 'gi': gi, 'part': part, 'ch': ch}
            if level == 'ALARM':
                k['ca'] += 1
                k['co'] = 0
                need = m['consec']
                if fast or qa:
                    need = min(need, 2)
                if qa:
                    qa_bad.append(desc)
                if k['ca'] >= need and not k['active']:
                    k['active'] = 1
                    k['since'] = k.get('ep_t') or buf[0][2]
                    k['last_alert'] = t1
                    desc['since'] = k['since']
                    items['dq_alarm'].append(desc)
                    # 알람 선언 기록 : 열쇠 · 시작 · 선언(창 끝) 시각 · 배수 -- 되돌려 보기와 사후 점검용
                    append(W.p('alerts.tsv'), '%s\t%s\t%d\t%s\t%d\t%s\t%d\t%.2f' % (
                        run, key, k['since'], fmt_t(k['since']), t1, fmt_t(t1), buf[-1][5], mult or 0))
                elif k['active'] and t1 - k['last_alert'] >= W.realert_h * 3600:
                    k['last_alert'] = t1
                    desc['since'] = k['since']
                    desc['again'] = True
                    items['dq_alarm'].append(desc)
                if k['ca'] == 1:
                    k['ep_t'] = buf[0][2]
            else:
                if k['ca'] > 0 and not k['active']:
                    # 짧은 이상 구간 (알람 창 1 ~ need-1 개로 끝남)
                    ep = {'t': k.get('ep_t', buf[0][2]), 'n': k['ca'], 'run': run}
                    k['eps'] = [e for e in k['eps'] if t1 - e['t'] < 86400] + [ep]
                    append(W.p('episodes.tsv'), '%s\t%s\t%d\t%s\t%d' % (key, run, ep['t'], fmt_t(ep['t']), ep['n']))
                    if len(k['eps']) >= W.int_n and t1 - k.get('last_int', 0) >= 86400:
                        k['last_int'] = t1
                        desc['eps'] = list(k['eps'])
                        items['dq_intermittent'].append(desc)
                k['ca'] = 0
                k['ep_t'] = 0
                if level == 'OK':
                    k['co'] += 1
                    if k['active'] and k['co'] >= W.resolve_n:
                        k['active'] = 0
                        desc['since'] = k['since']
                        items['dq_resolved'].append(desc)
                else:
                    k['co'] = 0
        count_lines.append('%s\t%d\t%d\t%d\t%d\t%d\t%d\t%d' % (run, gi, B['sub0'], t, cnt.get('OK', 0), cnt.get('WARN', 0),
                                                              cnt.get('ALARM', 0), cnt.get('NA', 0)))
        rs['last_group'] = gi
        rs['ngroups'] += 1
        if rs['ngroups'] >= W.qa_groups and not rs.get('qa_done'):
            rs['qa_done'] = 1
            worst = 'ALARM' if qa_bad else 'OK'
            keysbad = sorted(set(x['key'] for x in qa_bad))
            append(W.p('runqa.tsv'), '%s\t%s\t%s\t%s\t%s' % (run, time.strftime('%F %T', time.localtime(now)), cfgid,
                                                              worst, ','.join(keysbad) or '-'))
    if ref_changed and cfgid:
        W.save_ref(cref, cfgid)
    for ln in flags_lines:
        append(W.p('dq_flags.tsv'), ln)
    for ln in judged_lines:
        append(W.p('judged.tsv'), ln)
    for ln in first_lines:
        append(W.p('firstjudge.tsv'), ln)
    for ln in count_lines:
        append(W.p('counts.tsv'), ln)
    events = []
    for ev in ('dq_alarm', 'dq_resolved', 'dq_intermittent'):
        lst = [x for x in items[ev] if not x['acked']]
        for x in items[ev]:
            if x['acked']:
                append(W.p('dqjudge.log'), '%s 접어 둠(ack) %s %s' % (time.strftime('%F %T'), ev, x['key']))
        if lst:
            events.append(write_event(W, ev, run, lst, ri, now))
    st['runs'][run] = rs
    W.save_state(st)
    if a.events:
        with open(a.events, 'a') as f:
            for e in events:
                f.write('\t'.join(e) + '\n')
    for e in events:
        print('EVENT\t' + e[0] + '\t' + e[2])
    print('JUDGED run %s groups %d (last %d)' % (run, len(new_groups), rs['last_group']))


def fmtv(x, mode):
    if x is None:
        return '-'
    if mode == 'rel':
        return '%.4g' % x
    return '%.4g' % x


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
    L.append('%-28s %-34s %10s %10s %8s  %s' % ('무엇이', '지표', '기준', '지금', '배수', '언제부터 (런 서브런 시각)'))
    for x in lst:
        since = x.get('since', x['t'])
        L.append('%-28s %-34s %10s %10s %8s  run %s sub %d-%d  %s%s' % (
            x['what'], x['name'] + ' [' + x['metric'] + ']', fmtv(x['ref'], x['mode']), fmtv(x['v'], x['mode']),
            '-' if x['mult'] is None else 'x%.1f' % x['mult'], x['run'], x['sub0'], x['sub1'], fmt_t(since),
            ' (6 시간 재알림)' if x.get('again') else ''))
        if ev == 'dq_intermittent':
            L.append('    짧은 구간 : ' + ', '.join('%s (%d 창)' % (fmt_t(e['t']), e['n']) for e in x.get('eps', [])))
    L.append('')
    L.append('배수 = 기준에서 벗어난 양 / 경고폭 (허용폭 표 tools/dqwatch/metrics.tsv). rel 지표의 기준·지금은 값 그대로, 벗어난 양은 비율')
    L.append('')
    L.append('-- 볼 곳 --')
    for h in sorted(set(x['hint'] for x in lst)):
        L.append('  * ' + HINTS.get(h, h))
    L.append('')
    if ev == 'dq_alarm':
        L.append('고친 뒤 기대값 : 위 표의 기준 열. 기준으로 돌아와 연속 %d 창이면 dq_resolved 가 스스로 온다.' % W.resolve_n)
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


def status(a):
    W = Work(a)
    now = now_epoch(a)
    st = W.load_state()
    acks = W.acks(now)
    print('dqwatch 판정 상태  %s   (%s)' % (time.strftime('%F %T', time.localtime(now)), W.w))
    pers = W.load_ref()
    parts = sorted(set(k[0] for k in pers))
    print('  기준(persistent) : %s' % (('부분 ' + ' '.join(parts) + ' · 열쇠 %d' % len(pers)) if pers else '★ 없음 -- 런을 넘는 지표를 판정하지 않는다 (--bless 로 만든다)'))
    for run, rs in sorted(st.get('runs', {}).items(), key=lambda x: int(x[0]))[-2:]:
        ri = W.runinfo(run)
        cr = W.load_ref(ri.get('cfgid')) if ri.get('cfgid') else {}
        sts = sorted(set(v['status'] for v in cr.values()))
        print('  런 %s : 판정한 묶음 %d (마지막 묶음 %d) · cfgid %s 기준 %s' % (
            run, rs.get('ngroups', 0), rs.get('last_group', -1), ri.get('cfgid', '?'),
            '/'.join(sts) if sts else '★ 없음 (잠정 기준을 모으는 중)'))
    tot, ok, na = coverage(W, st, now)
    print('  판정 범위(coverage) : %d / %d 열쇠 (%.0f %%) 가 최근 %.0f 시간 안에 판정됐다' % (ok, tot, 100.0 * ok / tot if tot else 0, W.window_h * 1.5))
    act = [(key, k) for key, k in st.get('keys', {}).items() if k.get('active')]
    if act:
        print('  ★ 알림 중 %d :' % len(act))
        for key, k in sorted(act):
            l = k.get('last') or {}
            print('     %-28s %s 부터 · 지금 %s (x%s)%s' % (key, fmt_t(k.get('since')), l.get('level'),
                  '%.1f' % l['mult'] if l.get('mult') is not None else '-', ' [접어 둠]' if key in acks else ''))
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
            print('  런 QA : run %s %s %s %s' % (c[0], c[1], c[3], c[4] if len(c) > 4 else ''))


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
    L = ['지난 24 시간 판정 창 : OK %d · WARN %d · ALARM %d · 판정 못 함(NA) %d' % (cnt['OK'], cnt['WARN'], cnt['ALARM'], cnt['NA'])]
    tot, ok, na = coverage(W, st, now)
    L.append('판정 범위(coverage) : %d / %d 열쇠 (%.0f %%)' % (ok, tot, 100.0 * ok / tot if tot else 0))
    act = sorted(key for key, k in st.get('keys', {}).items() if k.get('active'))
    L.append('진행 중 알림 : ' + (' '.join(act) if act else '없음'))
    eps = []
    if os.path.isfile(W.p('episodes.tsv')):
        for line in open(W.p('episodes.tsv')):
            c = line.rstrip('\n').split('\t')
            if len(c) >= 5 and int(c[2]) >= since:
                eps.append('%s %s (%s 창)' % (c[0], c[3], c[4]))
    L.append('짧은 이상 구간 : ' + ('; '.join(eps[:20]) if eps else '없음'))
    acks = W.acks(now)
    L.append('접어 둔 것 : ' + (' '.join('%s(~%s)' % (k, fmt_t(v['until'])) for k, v in acks.items()) if acks else '없음'))
    pers = W.load_ref()
    L.append('기준(persistent) : ' + ('열쇠 %d' % len(pers) if pers else '★ 없음'))
    L.extend(na_lines(na, now, 20))
    L.append('')
    L.append('★ 이 요약이 오지 않는 날은 감시가 멎은 것이다. 상태 : scripts/dqwatch.sh --status')
    ed = W.p('evidence', time.strftime('%Y%m%d-%H%M%S', time.localtime(now)) + '_dq_digest')
    os.makedirs(ed, exist_ok=True)
    atomic_write(os.path.join(ed, 'detail.txt'), '\n'.join(L) + '\n')
    msg = '일일 요약 : WARN %d · ALARM %d · 알림 중 %d · coverage %.0f %%' % (cnt['WARN'], cnt['ALARM'], len(act), 100.0 * ok / tot if tot else 0)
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
    fp = read_fp(W, run)
    want = {'fadc': ('F',), 'sadc': ('S',), 'glob': ('G',), 'all': ('F', 'S', 'G'), 'cfg': ('F', 'S', 'G')}[a.part]
    vals = {}
    for gi, g in fp.items():
        B = g.get('B')
        if not B or B['nfiles'] <= 0 or B['sub0'] < a.frm or B['sub1'] > a.to:
            continue
        for part, ch, metric, v, n in g['v']:
            m = W.M.get(metric)
            if not m or m['part'] != part or part not in want or v is None or n <= 0:
                continue
            if a.part == 'cfg' and not m['cfgdep']:
                continue
            if a.part in ('fadc', 'sadc', 'glob') and m['cfgdep']:
                continue
            if a.part == 'all' and m['cfgdep']:
                continue
            if m['mode'] == 'level':
                continue
            vals.setdefault((part, chan_id(part, ch, ri), metric), []).append((v, n))
    cfgid = ri.get('cfgid') if a.part == 'cfg' else None
    if a.part == 'cfg' and not cfgid:
        print('cfgid 를 모른다 (runinfo/%s.env)' % run)
        return
    ref = W.load_ref(cfgid)
    src = 'run %s sub %d-%d' % (run, a.frm, a.to)
    changed = 0
    for k, lst in sorted(vals.items()):
        m = W.M[k[2]]
        if sum(n for v, n in lst) < max(1, m['minn']):
            continue
        newv = statistics.median([v for v, n in lst]) if m['combine'] != 'rate' else combine('rate', lst)[0]
        old = ref.get(k)
        ref[k] = {'ref': newv, 'n': str(len(lst)), 'status': 'blessed', 'src': src}
        append(W.p('ref', 'bless.log'), '%s\t%s\t%s\t%s\t%s\t%s:%s:%s\t%s -> %.6g\t%s' % (
            time.strftime('%F %T', time.localtime(now)), a.who, a.part, cfgid or 'persistent', src,
            k[0], k[1], k[2], '-' if not old else '%.6g' % old['ref'], newv, a.reason))
        changed += 1
    W.save_ref(ref, cfgid)
    # 이어 붙이던 창 · 알림 상태 : 기준이 바뀐 열쇠는 연속 셈을 새로 시작한다 (알림 중이면 다음 창에서 판정)
    st = W.load_state()
    for k in vals:
        key = '%s:%s:%s' % k
        if key in st['keys']:
            st['keys'][key]['ca'] = 0
    if cfgid:
        st['prov'].pop(cfgid, None)
    W.save_state(st)
    print('BLESS %s %s : 열쇠 %d 개 (%s)' % (a.part, cfgid or 'persistent', changed, src))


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
    W = Work(a)
    for f in sorted(os.listdir(W.p('ref'))):
        if f.endswith('.tsv'):
            n = sum(1 for line in open(W.p('ref', f)) if not line.startswith('#'))
            print('%-24s 열쇠 %d' % (f, n))


def main():
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument('cmd', choices=['judge', 'status', 'digest', 'bless', 'ack', 'unack', 'refstat'])
    ap.add_argument('--work', required=True)
    ap.add_argument('--params')
    ap.add_argument('--metrics')
    ap.add_argument('--run')
    ap.add_argument('--now')
    ap.add_argument('--events')
    ap.add_argument('--from', dest='frm', type=int, default=0)
    ap.add_argument('--to', type=int, default=10 ** 9)
    ap.add_argument('--part', choices=['fadc', 'sadc', 'glob', 'cfg', 'all'], default='all')
    ap.add_argument('--reason', default='')
    ap.add_argument('--who', default=os.environ.get('USER', '?'))
    ap.add_argument('--key')
    ap.add_argument('--until')
    a = ap.parse_args()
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
