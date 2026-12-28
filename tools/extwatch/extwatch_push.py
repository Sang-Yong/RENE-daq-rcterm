#!/usr/bin/env python3
# ---------------------------------------------------------------------
#  extwatch_push.py -- PC 밖에서 보는 장치(외부 감시)의 PC 쪽 (2026-12-28).
#
#  DAQ PC 가 cron 5 분마다 전용 구글 스프레드시트의 탭(DAQ_heartbeat) 2 행을 덮어쓴다.
#  구글 Apps Script(tools/extwatch/heartbeat_watch.gs)가 10 분마다 그 값이 바뀌는지 보고, 20 분 넘게
#  안 바뀌면 구글이 직접 메일을 보낸다 -- PC 전원 · 사이트 망 · cron · 우리 SMTP 가 멎어도 같은 결과(칸이 안 바뀐다).
#  서로 감시 : Apps Script 는 확인 시각을 J2 에 남기고, 이 도구는 그 값이 오래 안 바뀌면 책임자에게 알린다.
#
#  시트 배치 (탭 DAQ_heartbeat)
#     PC 가 쓴다   A1:H2  1 행 머리, 2 행 값
#                  A pc_epoch · B pc_time(KST) · C acq · D alerts · E mail · F summary_age_min · G seq · H schema
#     구글이 쓴다  J2 gs_check_ms · K2 gs_check_time · L2 gs_state       (PC 는 읽기만)
#     사람이 쓴다  N2 pause (사유를 적으면 구글의 무소식 메일이 멎는다)  (PC 는 읽기만)
#     회차당 API 호출 : 쓰기 1 · 읽기 1
#
#  ★ 로컬 원장(tools/sheetlog/sheet_ledger.py)을 쓰지 않는다 (의도된 예외).
#    원장은 '행 등재' 를 먼저 로컬에 적어 두었다가 망이 되면 보내는 것인데, heartbeat 는 덮어쓰는 한 줄이라
#    쌓아 두었다 나중에 보내면 뜻이 없다(오히려 '살아 있다' 는 거짓 신호가 된다). 못 쓴 회차는 그냥 못 쓴 것이다.
#
#  ★ 시트에는 주소 · 자격증명 · 망 주소 · 계정 이름 · 호스트 이름 · 홈 경로를 쓰지 않는다.
#    요약 파일(summary.txt)에서 허용 목록의 키만 옮기고, 자유 문자열(alarm_reason · hold_reason)은 가리고 자른다.
#  ★ --dry-run · --status 는 망에 닿지 않고 상태도 쓰지 않는다.
#  ★ 실제 구글 쓰기는 --allow-real 이 있을 때만 (래퍼가 운영 표식을 보고 붙인다). 시험은 가짜 백엔드
#    (환경변수 EXTWATCH_FAKE_SHEET = JSON 파일)를 쓴다.
#
#  종료코드 : 0 정상(또는 꺼짐) · 2 인자/설정 · 3 쓰기·읽기 실패 · 4 자격증명 없음(--init) · 5 실제 쓰기 거부(운영 아님)
#            · 6 제목 확인 거부(--init). ★ cron 회차의 종료코드는 래퍼가 0 으로 바꾼다 (감시가 스스로 넘어지지 않는다).
#            회차(run)에서 자격증명이 없으면 보통의 쓰기 실패로 센다 (상태 · 로그 · 30 분 뒤 push_fail).
#
#  시간 예산 (래퍼 timeout 안에 알림까지 들어가게, 시험 [11] 이 고정)
#     GOOGLE_BUDGET_S(45) 구글 구간 alarm + NOTIFY_BUDGET_S(35) 알림 전체 + 여유 < WRAPPER_TIMEOUT_S(100, scripts/extwatch.sh)
# ---------------------------------------------------------------------
import argparse
import glob
import json
import os
import re
import signal
import subprocess
import sys
import time
import datetime as dt

REPO = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SCHEMA = 1
HEADER_PC = ["pc_epoch", "pc_time", "acq", "alerts", "mail", "summary_age_min", "seq", "schema"]
HEADER_GS = ["gs_check_ms", "gs_check_time", "gs_state", "", "pause"]   # J1:N1 (--init 에서만 쓴다)
KST = dt.timezone(dt.timedelta(hours=9))
FREE_MAX = 60          # 자유 문자열 한 조각의 최대 길이
GOOGLE_BUDGET_S = 45   # 쓰기 · 읽기 구간 상한 (SIGALRM)
NOTIFY_BUDGET_S = 35   # 한 회차의 알림 호출 전체 상한
WRAPPER_TIMEOUT_S = 100  # scripts/extwatch.sh 의 timeout 과 같아야 한다 (시험이 대조)
CELL_MAX = 300         # 한 칸의 최대 길이


# ---- 요약 파일 ---------------------------------------------------------
def read_summary(path):
    """key=value 줄. 없거나 못 읽으면 None."""
    try:
        with open(path, encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
    except OSError:
        return None
    d = {}
    for ln in lines:
        if not ln or ln.startswith("#") or "=" not in ln:
            continue
        k, v = ln.split("=", 1)
        d[k.strip()] = v.strip()
    return d


_RE_MAIL = re.compile(r"[\w.+-]+@[\w-]+(\.[\w-]+)*")      # 점 없는 계정@호스트(ssh 별칭)도
_RE_IP4 = re.compile(r"\b\d{1,3}(\.\d{1,3}){3}\b")
_RE_HOME = re.compile(r"/home/[^/\s]+")
#  IPv6 : 여덟 묶음 꼴 또는 '::' 가 든 꼴만 (hh:mm:ss 같은 시각을 가리지 않는다)
_RE_IP6 = re.compile(r"(?<![\w:])(?:(?:[0-9a-fA-F]{1,4}:){7}[0-9a-fA-F]{1,4}"
                     r"|(?:[0-9a-fA-F]{1,4}(?::[0-9a-fA-F]{1,4}){0,6})?::(?:[0-9a-fA-F]{1,4}(?::[0-9a-fA-F]{1,4}){0,6})?)"
                     r"(?:%[\w.-]+)?(?![\w:])")


def mask(s, host="", limit=FREE_MAX):
    """자유 문자열에서 주소 · 망 주소 · 홈 경로 · 호스트 이름을 가리고 자른다."""
    if not s:
        return ""
    s = str(s).replace("\t", " ").replace("\n", " ").replace("\r", " ")
    s = _RE_MAIL.sub("<mail>", s)
    s = _RE_HOME.sub("/home/<user>", s)
    s = _RE_IP4.sub("<ip>", s)
    s = _RE_IP6.sub("<ip>", s)
    if host and len(host) >= 3:          # 호스트 이름 + 도메인 꼬리 (rocky9.khu.ac.kr -> <host>)
        s = re.sub(r"(?<![\w-])" + re.escape(host) + r"(?:\.[\w-]+)*", "<host>", s)
    s = re.sub(r"\s+", " ", s).strip()
    if len(s) > limit:
        s = s[: limit - 1] + "~"
    return s


def _num(v):
    try:
        return float(v)
    except (TypeError, ValueError):
        return None


def _int(v):
    f = _num(v)
    return int(f) if f is not None else None


def build_row(summ, now, seq, mail_block_min, summary_path):
    """요약 사전 -> 시트 2 행(A..H). 판단을 새로 하지 않고 요약의 사실을 옮긴다."""
    t = dt.datetime.fromtimestamp(now, KST).strftime("%Y-%m-%d %H:%M:%S KST")
    if summ is None:
        return [now, t, "summary missing (chainwatch 요약 파일 없음/못 읽음)", "-", "unknown", -1, seq, SCHEMA]
    host = summ.get("host", "")
    g = summ.get
    # C acq
    parts = []
    run, phase, sub, rate = g("acq_run", "-"), g("acq_phase", "-"), g("acq_subrun", "-"), g("acq_min_rate_hz", "-")
    parts.append("run %s" % mask(run, host, 12))
    parts.append(mask(phase, host, 16))
    parts.append("sub %s" % mask(sub, host, 12))
    parts.append(("%s Hz" % mask(rate, host, 12)) if rate not in ("", "-") else "- Hz")
    if g("hold") == "1":
        hr = mask(g("hold_reason", ""), host)
        parts.append("hold" + ("(%s)" % hr if hr else ""))
    sb = g("acq_standby", "0")
    if sb not in ("", "0", "-"):
        parts.append("standby:%s" % mask(sb, host, 30))
    if g("gate") == "off":
        parts.append("gate off")
    ssd = _int(g("ssd_free_gb"))
    if ssd is not None:
        parts.append("ssd %dG" % ssd)
    acq = " · ".join(parts)
    # D alerts : 지금 켜져 있는 것의 토큰
    al = []
    if g("alarm") == "1":
        r = mask(g("alarm_reason", ""), host)
        al.append("alarm" + ("(%s)" % r if r else ""))
    dqa = g("dq_active", "-")
    if _int(dqa) and _int(dqa) > 0:
        al.append("dq:%d" % _int(dqa))
    elif dqa == "?":
        al.append("dq:?")
    fwa = g("fw_active", "-")
    if fwa not in ("", "-", "0"):
        al.append("fw" + ("" if fwa == "1" else ":%s" % mask(fwa, host, 12)))
    wds = g("wd_stale", "")
    if wds:
        al.append("wd_stale:%s" % mask(wds, host, 80))
    if g("gate") == "on":
        for k, tok in (("supervisor", "supervisor_down"), ("postrun", "postrun_down"),
                       ("dataflow", "dataflow_down"), ("scratch_mounted", "scratch_unmounted")):
            if g(k) == "0":
                al.append(tok)
    if g("mail_auth_fail") == "1":
        al.append("mail_auth")
    alerts = " ".join(al) if al else "-"
    # E mail
    qn = _int(g("mailq_n")) or 0
    qold = _int(g("mailq_oldest_min"))
    if g("mail_auth_fail") == "1":
        mail = "blocked:auth"
    elif qold is not None and qold >= mail_block_min:
        mail = "blocked:queue %d · %d min" % (qn, qold)
    else:
        mail = "ok"
    # F 요약 나이
    st = _int(g("time"))
    if st is None:
        try:
            st = int(os.stat(summary_path).st_mtime)
        except OSError:
            st = None
    age = max(0, (now - st) // 60) if st is not None else -1
    return [now, t, acq[:CELL_MAX], alerts[:CELL_MAX], mail, age, seq, SCHEMA]


# ---- 상태 --------------------------------------------------------------
def st_load(path):
    d = {}
    try:
        with open(path, encoding="utf-8") as f:
            for ln in f:
                if "=" in ln:
                    k, v = ln.rstrip("\n").split("=", 1)
                    d[k] = v
    except OSError:
        pass
    return d


def st_save(path, d):
    tmp = path + ".tmp.%d" % os.getpid()
    with open(tmp, "w", encoding="utf-8") as f:
        for k in sorted(d):
            f.write("%s=%s\n" % (k, d[k]))
    os.replace(tmp, path)


def log(logf, msg):
    if not logf:
        return
    try:
        with open(logf, "a", encoding="utf-8") as f:
            f.write("%s %s\n" % (dt.datetime.now().strftime("%Y-%m-%d %H:%M:%S"), msg))
    except OSError:
        pass


# ---- 시트 백엔드 -------------------------------------------------------
class FakeBackend:
    """시험용 : JSON 파일 하나. {"title":..., "tabs":{"DAQ_heartbeat":{"A1":..}}, "fail":"...", "calls":[...]}"""

    def __init__(self, path, tab):
        self.path, self.tab = path, tab

    def _load(self):
        with open(self.path, encoding="utf-8") as f:
            return json.load(f)

    def _save(self, d):
        tmp = self.path + ".tmp"
        with open(tmp, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, indent=1)
        os.replace(tmp, self.path)

    def _call(self, d, what):
        d.setdefault("calls", []).append(what)
        if d.get("sleep"):              # 시험 : 매달린 구글 흉내
            self._save(d)
            time.sleep(float(d["sleep"]))
        if d.get("fail"):
            self._save(d)
            raise RuntimeError(d["fail"])

    @staticmethod
    def _cells(rng):
        a, b = rng.split(":")
        c0, r0, c1, r1 = ord(a[0]) - 65, int(a[1:]), ord(b[0]) - 65, int(b[1:])
        return [[chr(65 + c) + str(r) for c in range(c0, c1 + 1)] for r in range(r0, r1 + 1)]

    def write(self, rng, values):
        d = self._load()
        self._call(d, "write " + rng)
        if self.tab not in d.get("tabs", {}):
            self._save(d)
            raise RuntimeError("WorksheetNotFound %s" % self.tab)
        t = d["tabs"][self.tab]
        for rr, row in zip(self._cells(rng), values):
            for c, v in zip(rr, row):
                t[c] = v
        self._save(d)

    @staticmethod
    def _formatted(v):
        """'화면에 보이는 값' 흉내 : 큰 수는 지수 표기 (13 자리 ms 가 1.79842E+12 로 보인다)."""
        try:
            f = float(v)
        except (TypeError, ValueError):
            return v
        if abs(f) >= 1e11:
            return ("%.5E" % f).replace("E+0", "E+").replace("E+", "E+")
        return v

    def read(self, rng, render=None):
        d = self._load()
        self._call(d, "read " + rng + (" " + render if render else ""))
        t = d.get("tabs", {}).get(self.tab)
        if t is None:
            self._save(d)
            raise RuntimeError("WorksheetNotFound %s" % self.tab)
        self._save(d)
        rows = [[t.get(c, "") for c in rr] for rr in self._cells(rng)]
        if render != "UNFORMATTED_VALUE":
            rows = [[self._formatted(v) for v in r] for r in rows]
        return rows

    def init(self, check_title=True):
        d = self._load()
        self._call(d, "init")
        title = d.get("title", "(fake)")
        if check_title and "heartbeat" not in title.lower():
            self._save(d)
            raise TitleRefused(title)
        made = False
        if self.tab not in d.setdefault("tabs", {}):
            d["tabs"][self.tab] = {}
            made = True
        self._save(d)
        return title, sorted(d["tabs"]), made


class TitleRefused(Exception):
    pass


class CredsMissing(Exception):
    pass


class GspreadBackend:
    def __init__(self, sheet_id, tab, creds, timeout=20):
        import gspread
        from google.oauth2.service_account import Credentials
        cr = Credentials.from_service_account_file(creds, scopes=["https://www.googleapis.com/auth/spreadsheets"])
        self.gc = gspread.authorize(cr)
        for setter in ("set_timeout",):
            fn = getattr(self.gc, setter, None)
            if fn:
                try:
                    fn(timeout)
                except Exception:
                    pass
        self.sh = self.gc.open_by_key(sheet_id)
        self.tab = tab
        self._ws = None

    def ws(self):
        if self._ws is None:
            self._ws = self.sh.worksheet(self.tab)   # 없으면 WorksheetNotFound (평소 회차는 만들지 않는다)
        return self._ws

    def write(self, rng, values):
        self.ws().update(range_name=rng, values=values, value_input_option="RAW")

    def read(self, rng, render=None):
        #  ★ 원시 값으로 읽는다 -- 기본(FORMATTED_VALUE)은 사람이 열 서식을 바꾸면 13 자리 ms 를 지수 표기로 줄 수 있다
        return self.ws().get(rng, value_render_option=render or "UNFORMATTED_VALUE")

    def init(self, check_title=True):
        import gspread
        if check_title and "heartbeat" not in (self.sh.title or "").lower():
            raise TitleRefused(self.sh.title)
        made = False
        try:
            self.sh.worksheet(self.tab)
        except gspread.WorksheetNotFound:
            self.sh.add_worksheet(title=self.tab, rows=10, cols=14)
            made = True
        return self.sh.title, [w.title for w in self.sh.worksheets()], made


def find_creds():
    env = os.environ.get("RENE_SHEETS_SA")
    if env and os.path.isfile(env):
        return env
    for d in (os.path.join(REPO, ".config", "rene"), os.path.expanduser("~/.config/rene")):
        hit = sorted(glob.glob(os.path.join(d, "*.json")))
        if hit:
            return hit[0]
    return None


def err_reason(e):
    """예외 종류와 HTTP 상태만 (응답 본문 전체를 싣지 않는다)."""
    if isinstance(e, CredsMissing):
        return "CredsMissing (서비스 계정 자격증명 파일 없음)"
    name = type(e).__name__
    code = None
    resp = getattr(e, "response", None)
    if resp is not None:
        code = getattr(resp, "status_code", None)
    if code is None:
        m = re.search(r"\b([45]\d\d)\b", str(e)[:200])
        code = m.group(1) if m else None
    return name + (" HTTP %s" % code if code else "")


def make_backend(a):
    fake = os.environ.get("EXTWATCH_FAKE_SHEET")
    if fake:
        return FakeBackend(fake, a.tab)
    if not a.allow_real:
        print("[REFUSE] 실제 구글 쓰기는 운영 디렉터리에서만 (운영 표식). 시험은 EXTWATCH_FAKE_SHEET", file=sys.stderr)
        sys.exit(5)
    creds = find_creds()
    if not creds:
        if a.mode == "run":          # 회차 : 보통의 쓰기 실패로 센다 (B1)
            raise CredsMissing("자격증명 없음")
        print("[FAIL] 서비스 계정 자격증명을 찾지 못했다 (RENE_SHEETS_SA · <저장소>/.config/rene · ~/.config/rene)", file=sys.stderr)
        sys.exit(4)
    return GspreadBackend(a.sheet_id, a.tab, creds)


# ---- 알림 --------------------------------------------------------------
def notify(a, event, msg, detail_lines, deadline):
    """알림 한 통. 성공(rc 0)이면 True -- 표식은 그 뒤에만 남긴다 (실패하면 다음 회차가 다시 보낸다).
    --no-notify 회차는 판정 · 상태 · 로그만 하고 '보냄' 표식은 남기지 않는다 (다음 notify 회차가 한 번 보낸다)."""
    if a.no_notify or not a.notify:
        log(a.log, "알림 생략(--no-notify) %s : %s" % (event, msg))
        return False
    if not os.access(a.notify, os.X_OK):
        log(a.log, "WARN 알림 실행 불가 (%s) %s : %s" % (a.notify, event, msg))
        return False
    left = deadline - time.monotonic()
    if left < 3:
        log(a.log, "WARN 알림 시간 예산을 다 써서 다음 회차로 미룬다 %s : %s" % (event, msg))
        return False
    det = os.path.join(a.state_dir, ".detail.%d" % os.getpid())
    try:
        with open(det, "w", encoding="utf-8") as f:
            f.write("\n".join(detail_lines) + "\n")
        # close_fds 기본 True -- 래퍼의 잠금 fd 를 자식이 물려받지 않는다 (12-24 faultwatch 사고)
        r = subprocess.run([a.notify, event, "--msg", msg, "--detail-file", det],
                           stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=left)
        if r.returncode != 0:
            log(a.log, "WARN 알림 rc=%d %s : %s (다음 회차에 다시)" % (r.returncode, event, msg))
            return False
        log(a.log, "알림 %s : %s" % (event, msg))
        return True
    except Exception as e:      # 알림이 감시를 끌고 내려가지 않는다
        log(a.log, "WARN 알림 실패 %s : %s (다음 회차에 다시)" % (event, err_reason(e)))
        return False
    finally:
        try:
            os.remove(det)
        except OSError:
            pass


# ---- 판단 : 서로 감시 · 쓰기 실패 --------------------------------------
def judge_gs(st, gs_val, now, stale_min, realert_h):
    """J2(구글 확인 시각)가 바뀌는지. 값 비교 -- 두 시계의 차이에 기대지 않는다.
    -> [(사건, 메시지, 알림이 성공하면 상태에 넣을 것)]. 표식은 알림 성공 뒤에만 (N1)."""
    ev = []
    gs_val = "" if gs_val is None else str(gs_val).strip()
    if gs_val and gs_val != st.get("gs_seen_value", ""):
        st["gs_seen_value"] = gs_val
        st["gs_seen_change"] = str(now)
    ch = _int(st.get("gs_seen_change"))
    if ch is None:                  # 한 번도 본 적이 없다 (Apps Script 를 아직 안 깔았다) -> 알리지 않는다
        return ev
    age = (now - ch) // 60
    if age >= stale_min:
        last = _int(st.get("gs_stale_last_alert")) or 0
        if st.get("gs_stale_active") != "1":
            ev.append(("extwatch_gs_stale", "구글 쪽 감시(Apps Script) 확인이 %d 분째 안 바뀐다" % age,
                       {"gs_stale_active": "1", "gs_stale_last_alert": str(now)}))
        elif now - last >= realert_h * 3600:
            ev.append(("extwatch_gs_stale", "구글 쪽 감시(Apps Script) 확인이 %d 분째 안 바뀐다 (재알림)" % age,
                       {"gs_stale_last_alert": str(now)}))
    elif st.get("gs_stale_active") == "1":
        ev.append(("extwatch_gs_ok", "구글 쪽 감시(Apps Script) 확인이 다시 바뀌기 시작했다", {"gs_stale_active": "0"}))
    return ev


def judge_fail(st, ok, now, reason, fail_min, net_down):
    ev = []
    if ok:
        if _int(st.get("fail_count")):
            st["resolved_msg"] = "쓰기 실패 해소 (연속 %s 회 뒤)" % st.get("fail_count")
        for k in ("fail_count", "fail_since", "fail_notified", "fail_reason"):
            st.pop(k, None)
        return ev
    st["fail_count"] = str((_int(st.get("fail_count")) or 0) + 1)
    st.setdefault("fail_since", str(now))
    st["fail_reason"] = reason
    since = _int(st.get("fail_since")) or now
    mins = (now - since) // 60
    if mins >= fail_min and st.get("fail_notified") != "1" and not net_down:
        ev.append(("extwatch_push_fail", "heartbeat 쓰기가 %d 분째 실패 (%s)" % (mins, reason), {"fail_notified": "1"}))
    return ev


def save_state(a, sfile, st):
    try:
        st_save(sfile, st)
    except OSError as e:
        log(a.log, "WARN 상태를 못 썼다 : %s" % err_reason(e))


def send_events(a, sfile, st, events, row):
    """카운터는 이미 저장된 뒤. 알림이 rc 0 으로 돌아온 것만 표식을 상태에 넣고 다시 저장한다."""
    if not events:
        return
    deadline = time.monotonic() + NOTIFY_BUDGET_S
    for ev, msg, upd in events:
        det = ["sheet_id 앞 6 자 : %s" % (a.sheet_id[:6] or "-"), "탭 : %s" % a.tab,
               "이번 회차 줄 : %s | %s | %s" % (row[2], row[3], row[4]) if row else "이번 회차 줄 : (없음)",
               "상태 : scripts/extwatch.sh --status   (문서 docs/EXTWATCH.md)"]
        if notify(a, ev, msg, det, deadline):
            st.update(upd)
            save_state(a, sfile, st)


# ---- 메인 --------------------------------------------------------------
def main():
    p = argparse.ArgumentParser(description="PC 밖에서 보는 장치 -- heartbeat 한 줄을 구글 시트에")
    p.add_argument("--mode", choices=["run", "dry-run", "status", "init", "count-timeout"], default="run")
    p.add_argument("--state-dir", required=True)
    p.add_argument("--summary", required=True)
    p.add_argument("--sheet-id", default="")
    p.add_argument("--tab", default="DAQ_heartbeat")
    p.add_argument("--mail-block-min", type=int, default=60)
    p.add_argument("--gs-stale-min", type=int, default=40)
    p.add_argument("--gs-realert-h", type=float, default=24)
    p.add_argument("--push-fail-min", type=int, default=30)
    p.add_argument("--notify", default="")
    p.add_argument("--no-notify", action="store_true")
    p.add_argument("--net-down", action="store_true")
    p.add_argument("--allow-real", action="store_true")
    p.add_argument("--force-title", action="store_true", help="--init : 제목에 heartbeat 가 없어도 탭을 만든다")
    p.add_argument("--now", type=int, default=None)
    a = p.parse_args()
    now = a.now if a.now is not None else int(time.time())
    a.log = os.path.join(a.state_dir, "extwatch.log") if a.mode in ("run", "init", "count-timeout") else ""
    sfile = os.path.join(a.state_dir, "state")

    if a.mode == "status":
        st = st_load(sfile)
        def ago(k):
            v = _int(st.get(k))
            return ("%s (%d 분 전)" % (dt.datetime.fromtimestamp(v).strftime("%F %T"), (now - v) // 60)) if v else "기록 없음"
        print("마지막 성공 : %s  (seq %s)" % (ago("last_ok"), st.get("seq", "-")))
        print("연속 실패   : %s%s" % (st.get("fail_count", "0"),
                                    ("  · 처음 실패 %s · 사유 %s" % (ago("fail_since"), st.get("fail_reason", "-"))) if st.get("fail_count") else ""))
        ch = _int(st.get("gs_seen_change"))
        if ch:
            print("구글 쪽 확인 : 마지막으로 바뀐 것을 본 지 %d 분 (값 %s)%s" % ((now - ch) // 60, st.get("gs_seen_value", "-"),
                  "  ★ 멎음 알림 중" if st.get("gs_stale_active") == "1" else ""))
        else:
            print("구글 쪽 확인 : 한 번도 못 봤다 (Apps Script 를 아직 안 깔았거나 J2 가 비어 있다)")
        print("pause(N2)   : %s" % (st.get("last_pause") or "-"))
        return 0

    if a.mode == "count-timeout":
        #  래퍼가 파이썬 회차의 시간 초과(124 · 137)를 봤다 -- 망에 닿지 않고 실패 한 번으로 센다 (N2)
        st = st_load(sfile)
        st["seq"] = str((_int(st.get("seq")) or 0) + 1)
        reason = "TimeoutError (래퍼 %d s)" % WRAPPER_TIMEOUT_S
        events = judge_fail(st, False, now, reason, a.push_fail_min, a.net_down)
        log(a.log, "FAIL seq %s : %s (연속 %s)" % (st["seq"], reason, st.get("fail_count")))
        save_state(a, sfile, st)
        send_events(a, sfile, st, events, None)
        return 0

    summ = read_summary(a.summary)
    st = st_load(sfile)
    seq = (_int(st.get("seq")) or 0) + 1
    row = build_row(summ, now, seq, a.mail_block_min, a.summary)

    if a.mode == "dry-run":
        print("[DRY] 탭 %s  A1:H2 에 쓸 것 (망에 닿지 않는다, 상태도 안 쓴다)" % a.tab)
        for h, v in zip(HEADER_PC, row):
            print("  %-16s %s" % (h, v))
        return 0

    if not a.sheet_id and not os.environ.get("EXTWATCH_FAKE_SHEET"):
        print("[FAIL] sheet_id 없음", file=sys.stderr)
        return 2

    def on_alarm(sig, frm):
        raise TimeoutError("timeout")
    signal.signal(signal.SIGALRM, on_alarm)
    signal.alarm(GOOGLE_BUDGET_S)

    if a.mode == "init":
        try:
            be = make_backend(a)
            title, tabs, made = be.init(check_title=not a.force_title)
            be.write("A1:H1", [HEADER_PC])
            be.write("J1:N1", [HEADER_GS])
        except SystemExit:
            raise
        except TitleRefused as e:
            print("[REFUSE] 스프레드시트 제목 '%s' 에 heartbeat 가 없다 -- 잘못된 id 로 남의 문서에 탭을 만들지 않는다 (맞으면 --force-title)" % e)
            return 6
        except Exception as e:
            print("[FAIL] init : %s" % err_reason(e))
            return 3
        print("스프레드시트 : %s" % title)
        print("탭 목록      : %s" % ", ".join(tabs))
        print("탭 %s %s, 머리 행을 썼다" % (a.tab, "새로 만들고" if made else "이미 있어"))
        log(a.log, "init : 탭 %s %s" % (a.tab, "생성" if made else "있음"))
        return 0

    # ---- 회차 ----
    ok, reason, gsrow = True, "", None
    try:
        be = make_backend(a)
        be.write("A1:H2", [HEADER_PC, row])
        try:
            gsrow = be.read("J2:N2", "UNFORMATTED_VALUE")
        except Exception as e:      # 읽기 실패는 서로 감시만 건너뛴다 (쓰기는 됐다)
            log(a.log, "WARN J2:N2 읽기 실패 : %s" % err_reason(e))
    except SystemExit:
        raise
    except Exception as e:
        ok, reason = False, err_reason(e)
    signal.alarm(0)

    events = []
    st["seq"] = str(seq)
    if ok:
        st["last_ok"] = str(now)
        events += judge_fail(st, True, now, "", a.push_fail_min, a.net_down)
        if st.get("resolved_msg"):
            log(a.log, st.pop("resolved_msg"))
        if gsrow is not None:
            r = (list(gsrow[0]) if gsrow else []) + [""] * 5
            st["last_pause"] = mask(r[4], "", 40)
            events += judge_gs(st, r[0], now, a.gs_stale_min, a.gs_realert_h)
        log(a.log, "OK seq %d · %s · %s · mail %s" % (seq, row[2][:80], row[3][:60], row[4]))
    else:
        events += judge_fail(st, False, now, reason, a.push_fail_min, a.net_down)
        log(a.log, "FAIL seq %d : %s (연속 %s)" % (seq, reason, st.get("fail_count")))
    save_state(a, sfile, st)                 # 카운터 먼저
    send_events(a, sfile, st, events, row)   # 표식은 알림이 성공한 뒤에만
    if not ok:
        print("[FAIL] %s" % reason, file=sys.stderr)
        return 3
    return 0


if __name__ == "__main__":
    sys.exit(main())
