#!/usr/bin/env python3
"""擬似端末で起動して、何も打たずに最初の画面を取り、止める。

  pty-capture.py <secs> <raw_out> <cwd> -- <argv...>

何もキーを送らない。<secs> 秒たったら、起動したプロセス番号に SIGTERM、続けて SIGKILL を送る。
結果（起動のまま止めたか、自分で終わったか）を標準出力に JSON で出す。
"""
import faulthandler
import fcntl
import json
import os
import pty
import select
import signal
import struct
import sys
import termios
import time


def main():
    secs = float(sys.argv[1]); raw_out = sys.argv[2]; cwd = sys.argv[3]
    argv = sys.argv[sys.argv.index("--") + 1:]
    pid, fd = pty.fork()
    if pid == 0:
        os.chdir(cwd)
        os.environ["TERM"] = "xterm-256color"
        os.execvp(argv[0], argv)
    with open(raw_out + ".pid", "w") as f:
        f.write(str(pid))
    faulthandler.dump_traceback_later(secs + 15, exit=False)
    fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0))
    buf = b""
    exited = None
    end = time.time() + secs
    while time.time() < end:
        r, _, _ = select.select([fd], [], [], 0.2)
        if r:
            try:
                data = os.read(fd, 65536)
            except OSError:
                data = b""
            if not data:
                break
            buf += data
        wp, st = os.waitpid(pid, os.WNOHANG)
        if wp == pid:
            exited = os.waitstatus_to_exitcode(st)
            break
    killed = False
    if exited is None:
        wp, st = os.waitpid(pid, os.WNOHANG)
        if wp == pid:
            exited = os.waitstatus_to_exitcode(st)
    if exited is None:
        # 止めたプロセスは、端末の出力が読まれないと終われない（macOS の pty の close が待つ）ので、
        # 止めたあとも読み捨てながら終わりを待つ。止めたあとの出力は画面に入れない。
        for sig in (signal.SIGTERM, signal.SIGKILL):
            try:
                os.kill(pid, sig)
                killed = True
            except ProcessLookupError:
                break
            t_end = time.time() + 3.0
            done = False
            while time.time() < t_end:
                r, _, _ = select.select([fd], [], [], 0.1)
                if r:
                    try:
                        os.read(fd, 65536)
                    except OSError:
                        pass
                wp, st = os.waitpid(pid, os.WNOHANG)
                if wp == pid:
                    done = True
                    break
            if done:
                break
    os.close(fd)
    faulthandler.cancel_dump_traceback_later()
    with open(raw_out, "wb") as f:
        f.write(buf)
    print(json.dumps({"pid": pid, "exited_by_itself": exited, "killed_by_us": killed, "bytes": len(buf)}))


if __name__ == "__main__":
    main()
