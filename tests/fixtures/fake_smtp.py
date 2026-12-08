#!/usr/bin/env python3
"""
시험용 가짜 SMTP 서버. 127.0.0.1 의 빈 포트에 붙고, 그 포트를 파일에 적는다.
★ 실제 메일은 어디로도 나가지 않는다. TLS 없음 (smtp_security = plain 으로 붙는다).

    fake_smtp.py <mode> <port_file> <log_file>

mode (응답 문구는 2026-12-08 Gmail 실측, /Data_ssd/LOG/harness/20261208_orchestrator_mailq-hold.md 2 절)
  gmail      첫 AUTH 에 535, 같은 연결의 두 번째 AUTH 에서 끊는다 (Gmail 의 실제 동작)
  deny       어느 AUTH 든 535
  ok         AUTH 수락, 메일 수락 (DATA 는 버린다)
  dropconn   접속 직후 인사말 없이 끊는다
  dropehlo   인사말 뒤 EHLO 에서 끊는다
  authdrop   535 없이 AUTH 를 받자마자 끊는다

log_file 에는 받은 명령의 첫 낱말만 적는다 (AUTH 는 'AUTH <방식>' 까지 -- 자격증명은 남기지 않는다).
연결을 여러 번 받고, 10 초 동안 새 연결이 없으면 스스로 끝난다.
"""
import socket, sys

GREET = b"220 smtp.fake.invalid ESMTP fake\r\n"
EHLO = (b"250-smtp.fake.invalid at your service\r\n"
        b"250-SIZE 35882577\r\n"
        b"250-8BITMIME\r\n"
        b"250-AUTH LOGIN PLAIN XOAUTH2 PLAIN-CLIENTTOKEN OAUTHBEARER XOAUTH\r\n"
        b"250 ENHANCEDSTATUSCODES\r\n")
R535 = b"535 5.7.8 Username and Password not accepted\r\n"


def note(logf, s):
    with open(logf, "a") as fh:
        fh.write(s + "\n")


def lines(conn):
    buf = b""
    while True:
        while b"\r\n" not in buf:
            d = conn.recv(4096)
            if not d:
                return
            buf += d
        ln, buf = buf.split(b"\r\n", 1)
        yield ln


def serve(conn, mode, logf):
    if mode == "dropconn":
        note(logf, "DROP-CONNECT")
        return
    conn.sendall(GREET)
    nauth = 0
    in_data = False
    it = lines(conn)
    pending_login = 0          # AUTH LOGIN 에서 아직 받을 줄 수
    for ln in it:
        if in_data:
            if ln == b".":
                in_data = False
                note(logf, "DATA-END")
                conn.sendall(b"250 2.0.0 OK queued\r\n")
            continue
        if pending_login:
            pending_login -= 1
            if pending_login:
                conn.sendall(b"334 UGFzc3dvcmQ6\r\n")
            elif mode == "ok":
                conn.sendall(b"235 2.7.0 Accepted\r\n")
            else:
                conn.sendall(R535)
            continue
        word = ln.split(b" ", 1)[0].upper()
        if word in (b"EHLO", b"HELO"):
            note(logf, word.decode())
            if mode == "dropehlo":
                note(logf, "DROP-EHLO")
                return
            conn.sendall(EHLO)
        elif word == b"AUTH":
            parts = ln.split(b" ")
            mech = parts[1].upper().decode() if len(parts) > 1 else "?"
            nauth += 1
            note(logf, f"AUTH {mech}")
            if mode == "authdrop":
                note(logf, "DROP-AUTH")
                return
            if mode == "gmail" and nauth >= 2:
                note(logf, "DROP-AUTH2")
                return
            if mech == "LOGIN":
                # 초기 응답(사용자 이름)이 붙어 왔으면 비밀번호 한 줄, 아니면 두 줄을 더 받는다
                pending_login = 1 if len(parts) > 2 else 2
                conn.sendall(b"334 UGFzc3dvcmQ6\r\n" if len(parts) > 2 else b"334 VXNlcm5hbWU6\r\n")
                continue
            if mode == "ok":
                conn.sendall(b"235 2.7.0 Accepted\r\n")
            else:
                conn.sendall(R535)
        elif word in (b"MAIL", b"RCPT", b"RSET", b"NOOP"):
            note(logf, word.decode())
            conn.sendall(b"250 2.1.0 OK\r\n")
        elif word == b"DATA":
            note(logf, "DATA")
            in_data = True
            conn.sendall(b"354 Go ahead\r\n")
        elif word == b"QUIT":
            note(logf, "QUIT")
            conn.sendall(b"221 2.0.0 closing\r\n")
            return
        else:
            conn.sendall(b"502 5.5.1 Unrecognized command\r\n")


def main():
    mode, portf, logf = sys.argv[1], sys.argv[2], sys.argv[3]
    s = socket.socket()
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(("127.0.0.1", 0))
    s.listen(4)
    s.settimeout(10)
    with open(portf + ".tmp", "w") as fh:
        fh.write(str(s.getsockname()[1]))
    import os
    os.rename(portf + ".tmp", portf)
    while True:
        try:
            conn, _ = s.accept()
        except socket.timeout:
            return
        conn.settimeout(10)
        try:
            serve(conn, mode, logf)
        except OSError:
            pass
        finally:
            conn.close()


if __name__ == "__main__":
    main()
