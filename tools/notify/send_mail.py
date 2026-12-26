#!/usr/bin/env python3
"""
config/notify.params 를 읽어 SMTP 로 메일 한 통을 보낸다.

    send_mail.py --params <파일> --to expert|routine|both --subject '...' [--body-file <파일>]

'#' 뒤는 주석으로 잘리는 파서를 셸 쪽과 똑같이 맞췄다. 두 곳이 같은 파일을
읽으므로 해석이 갈리면 안 된다.

메일이 안 나가는 것은 알람이 안 울리는 것과 다르다 -- 조용히 실패하면
아무도 모른다. 그래서 실패하면 종료코드로 알리고 stderr 에 이유를 적는다.

종료코드 : 0 보냄(또는 mail_enable=0) · 2 설정 파일 못 읽음 · 3 필수값 없음 · 4 인증 실패
          5 연결 단계 실패 (망·DNS·타임아웃·연결 끊김) -- 메일 탓이 아니므로 mailq-send 가 세지 않는다
          6 서버가 이 메일을 거부 (550·수신자/발신자 거부 등) -- 다시 보내도 같으므로 센다
          7 운영 사본이 아니라 보내지 않았다 (2026-12-27, scripts/ops-guard-lib.sh 와 같은 판정).
            표식 ${DAQ_OPS_MARK:-/Data/LOG/ops-repo.path} 가 있고 그 경로가 이 저장소가 아니면.
            표식이 없으면 예전처럼 보낸다 (fail-open). DAQ_ALLOW_NONOPS=1 이면 푼다 (가짜 SMTP 시험용).
            호출자는 '보냈다' 로 읽지 말 것 -- mailq-send 는 세지 않고 큐에 둔다, daq-notify 는 쌓지 않는다

★ 로그인은 서버가 광고한 방식 중 하나(PLAIN > LOGIN > CRAM-MD5)로 한 번만 시도한다 (2026-12-08).
  smtplib.login() 은 PLAIN 이 535 로 거부되면 같은 연결에서 LOGIN 을 또 시도하는데, Gmail 은
  그 두 번째 AUTH 에서 연결을 끊는다. 그래서 비밀번호 거부(535)가 SMTPServerDisconnected 로 가려져
  rc 5(망)로 나갔고, 11-27 ~ 12-08 의 11 일 동안 원인을 망·계정 차단으로 잘못 읽었다.
  로그인 단계에서 535 없이 끊기면 rc 5 이되 문구에 '로그인 단계' 를 적는다.
"""
import argparse, os, smtplib, socket, ssl, sys
import base64


AUTH_PREF = ("PLAIN", "LOGIN", "CRAM-MD5")


def login_once(srv, user, pwd):
    """서버가 광고한 AUTH 방식 중 하나로 한 번만 로그인한다 (위 머리글의 ★).
    AUTH 를 광고하지 않으면 smtplib 의 login() 에 맡긴다 (SMTPNotSupportedError 가 난다)."""
    if not srv.has_extn("auth"):
        srv.login(user, pwd)
        return
    offered = srv.esmtp_features.get("auth", "").upper().split()
    mech = next((m for m in AUTH_PREF if m in offered), None)
    if mech is None:
        srv.login(user, pwd)              # 아는 방식이 없다 -- smtplib 이 판단해 예외를 낸다
        return
    srv.user, srv.password = user, pwd    # auth_plain/auth_login/auth_cram_md5 가 이것을 읽는다
    obj = getattr(srv, "auth_" + mech.lower().replace("-", "_"))
    srv.auth(mech, obj, initial_response_ok=True)


def scrub(text, user, pwd):
    """오류 문구에서 비밀번호(와 그 base64 꼴)를 지운다. 서버가 되돌려 줄 일은 없지만 만일을 위해."""
    if len(pwd) < 6:                      # 너무 짧으면 평문 낱자를 망가뜨린다 (시험 params 의 'p' 등)
        return text
    forms = {pwd,
             base64.b64encode(pwd.encode()).decode(),
             base64.b64encode(f"\0{user}\0{pwd}".encode()).decode()}
    for f in forms:
        if f:
            text = text.replace(f, "***")
    return text


def reply_text(e):
    """SMTPResponseException 에서 서버 응답 한 줄 ('535 5.7.8 ...')."""
    code = getattr(e, "smtp_code", None)
    err = getattr(e, "smtp_error", b"")
    if isinstance(err, bytes):
        err = err.decode("utf-8", "replace")
    err = " ".join(str(err).split())
    return f"{code} {err}".strip() if code is not None else str(e)
from email.message import EmailMessage
from email.utils import formatdate, make_msgid


def load_params(path):
    cfg = {}
    with open(path, encoding="utf-8") as fh:
        for line in fh:
            line = line.split("#", 1)[0]
            if "=" not in line:
                continue
            k, v = line.split("=", 1)
            k = k.strip().lower().replace("-", "_")
            if k:
                cfg[k] = v.strip()
    return cfg


def recipients(cfg, who):
    """책임자(routine) / 전문가(expert) / 둘 다(both).
    전문가가 비어 있으면 책임자에게 간다. both 는 책임자를 앞에 두고 중복을 뺀다 --
    전문가 목록에는 책임자가 없으므로(§11.128) 문제 알림을 목록에만 보내면 책임자가 빠진다."""
    def split(raw):
        return [a.strip() for a in raw.replace(";", ",").split(",") if a.strip()]
    routine = split(cfg.get("mail_to", ""))
    expert = split(cfg.get("mail_to_expert", "")) or routine
    if who == "expert":
        return expert
    if who == "both":
        out = []
        for a in routine + expert:
            if a not in out:
                out.append(a)
        return out
    return routine


def ops_guard():
    """(상태, 표식 경로, 표식 내용, 이 저장소). 상태 = ops | nonops | nomark. 표식을 못 읽으면 nomark (fail-open)"""
    mark = os.environ.get("DAQ_OPS_MARK") or "/Data/LOG/ops-repo.path"
    me = os.path.realpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
    try:
        with open(mark, encoding="utf-8", errors="replace") as fh:
            want = (fh.readline() or "").strip()
    except OSError:
        return "nomark", mark, "", me
    if not want:
        return "nomark", mark, "", me
    if not os.path.isabs(want):
        # 절대 경로가 아니면 cwd 에 따라 판정이 갈린다 -- 표식 없음으로 보고 경고만 (3 회전)
        print("send_mail: ★ 운영 표식 내용이 절대 경로가 아니다 (%r, %s) -- 표식 없음으로 본다" % (want, mark), file=sys.stderr)
        return "nomark", mark, "", me
    return ("ops" if os.path.realpath(want) == me else "nonops"), mark, want, me


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--params", required=True)
    ap.add_argument("--to", default="routine", choices=["routine", "expert", "both"])
    ap.add_argument("--subject", required=True)
    ap.add_argument("--body-file")
    ap.add_argument("--dry-run", action="store_true")
    a = ap.parse_args()

    try:
        cfg = load_params(a.params)
    except OSError as e:
        print(f"설정 파일을 읽을 수 없다 : {e}", file=sys.stderr)
        return 2

    if cfg.get("mail_enable", "1") not in ("1", "yes", "true", "on"):
        print("mail_enable = 0 이라 보내지 않는다.", file=sys.stderr)
        return 0

    host = cfg.get("smtp_host", "").strip()
    user = cfg.get("smtp_user", "").strip()
    #  구글은 앱 비밀번호를 'abcd efgh ijkl mnop' 처럼 네 자씩 띄어 보여준다.
    #  보이는 대로 붙여넣어도 되게 공백을 전부 걷어낸다. 실제 값은 16자다.
    pwd = "".join(cfg.get("smtp_pass", "").split())
    sender = cfg.get("mail_from", "").strip() or user
    to = recipients(cfg, a.to)

    missing = [n for n, v in (("smtp_host", host), ("smtp_user", user),
                              ("smtp_pass", pwd), ("mail_to", ",".join(to))) if not v]
    if missing:
        print("메일 설정이 비어 있다 : " + ", ".join(missing)
              + f"   ({a.params} 를 채울 것)", file=sys.stderr)
        return 3

    body = ""
    if a.body_file:
        try:
            with open(a.body_file, encoding="utf-8", errors="replace") as fh:
                body = fh.read()
        except OSError as e:
            body = f"(본문 파일을 읽지 못했다 : {e})"

    prefix = cfg.get("mail_subject_prefix", "[RENE DAQ]").strip()
    msg = EmailMessage()
    msg["Subject"] = f"{prefix} {a.subject}".strip()
    msg["From"] = sender
    msg["To"] = ", ".join(to)
    msg["Date"] = formatdate(localtime=True)
    msg["Message-ID"] = make_msgid(domain=socket.gethostname() or "rene-daq")
    msg.set_content(body or a.subject)

    if a.dry_run:
        print(f"[DRY] {msg['Subject']}  ->  {msg['To']}  ({host}:{cfg.get('smtp_port','587')})")
        return 0

    state, mark, want, me = ops_guard()
    if state == "nonops" and os.environ.get("DAQ_ALLOW_NONOPS", "0") != "1":
        print(f"운영 사본이 아니라 보내지 않는다 (rc 7) : 표식 {mark} -> {want} , 이 판 {me}"
              f"  -- 제목 : {msg['Subject']}", file=sys.stderr)
        return 7

    port = int(cfg.get("smtp_port", "587") or 587)
    sec = cfg.get("smtp_security", "starttls").strip().lower()
    stage = "connect"            # connect -> login -> send  (끊김이 어느 단계였는지 문구에 남긴다)
    try:
        if sec == "ssl":
            srv = smtplib.SMTP_SSL(host, port, timeout=30,
                                   context=ssl.create_default_context())
        else:
            srv = smtplib.SMTP(host, port, timeout=30)
        with srv:
            srv.ehlo()
            if sec == "starttls":
                srv.starttls(context=ssl.create_default_context())
                srv.ehlo()
            stage = "login"
            login_once(srv, user, pwd)
            stage = "send"
            srv.send_message(msg)
    except smtplib.SMTPAuthenticationError as e:
        print(scrub(f"SMTP 인증 실패 (로그인 거부, rc 4) : 서버 응답 '{reply_text(e)}'. "
                    "config/notify.params 의 smtp_user · smtp_pass 를 확인할 것 -- "
                    "Gmail 이라면 계정 비밀번호가 아니라 '앱 비밀번호'여야 한다.", user, pwd),
              file=sys.stderr)
        return 4
    except (smtplib.SMTPConnectError, smtplib.SMTPServerDisconnected) as e:
        #  연결 단계. ★ SMTPConnectError 는 SMTPResponseException 의 자식이라 아래보다 먼저 잡는다
        if stage == "login":
            print(scrub(f"SMTP 발송 실패 (연결, 로그인 단계에서 끊김 -- 서버가 535 를 주지 않았다) : "
                        f"{type(e).__name__}: {e}  (망 문제일 수도, 서버가 로그인을 거부하며 끊은 것일 수도 있다)",
                        user, pwd), file=sys.stderr)
        else:
            print(scrub(f"SMTP 발송 실패 (연결) : {type(e).__name__}: {e}", user, pwd), file=sys.stderr)
        return 5
    except (smtplib.SMTPResponseException, smtplib.SMTPRecipientsRefused, smtplib.SMTPException) as e:
        #  서버가 이 메일을 받지 않았다 (550 · 수신자/발신자 거부 · DATA 거부 등). 다시 보내도 같다 -> 6.
        #  ★ SMTPException 은 OSError 의 자식이다 -- OSError 보다 먼저 잡아야 한다 (안 그러면 전부 5 가 된다).
        #  예전에는 이것도 5 라 mailq-send 가 세지 않아, 거부되는 메일 한 통이 큐를 영원히 막았다.
        print(scrub(f"SMTP 발송 거부 (서버 응답) : {type(e).__name__}: {e}", user, pwd), file=sys.stderr)
        return 6
    except OSError as e:
        #  연결 단계 (망 장애·DNS·타임아웃·연결 거부·TLS). 메일 탓이 아니다 -> 5.
        #  mailq-send.sh 는 5 를 시도 횟수에 세지 않는다 (socket.timeout · ssl.SSLError 도 OSError 다)
        where = "연결, 로그인 단계" if stage == "login" else "연결"
        print(scrub(f"SMTP 발송 실패 ({where}) : {type(e).__name__}: {e}", user, pwd), file=sys.stderr)
        return 5
    except Exception as e:                      # 그 밖. 세는 쪽으로
        print(scrub(f"SMTP 발송 실패 : {type(e).__name__}: {e}", user, pwd), file=sys.stderr)
        return 6

    print(f"보냄 : {msg['Subject']}  ->  {msg['To']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
