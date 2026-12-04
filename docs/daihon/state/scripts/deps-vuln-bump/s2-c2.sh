#!/usr/bin/env bash
# daihon-check: deps-vuln-bump/s2-c2
# def-hash: sha256:7d96692c235b568fb964cc8469ca7ba06be86823ad9b30a2437b3e3897b2715f
# 一時フォルダに Daihon/examples/v2 を写してそこに移り、幅 120・高さ 40 の疑似端末の中で
# 作り直した daihon の `daihon tui` を開き、一覧が出たら q を押す。
# daihon tui が終了コード 0 で閉じ、閉じるまでに描かれた画面に
# session-start・session-handoff・done-notify が出ていることを確かめる。
# カレントディレクトリはリポジトリのルート。0 = 通った / 77 = 実行できない / それ以外 = 落ちた。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない" >&2
  exit 77
fi
if ! command -v python3 >/dev/null 2>&1; then
  echo "python3（疑似端末を開くのに使う）が見つからない" >&2
  exit 77
fi
if [ ! -f Daihon/Cargo.toml ] || [ ! -d Daihon/examples/v2 ]; then
  echo "Daihon/Cargo.toml か Daihon/examples/v2 が無い" >&2
  exit 1
fi

# 見張り役から受け継いだ環境の違いを、ふだんの端末にそろえる。
unset DAIHON_INTERNAL_RUN

root="$(pwd)"
d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 作り直した daihon（いまのコードからビルドしたもの）を使う。
(cd Daihon && cargo build --offline --locked --bin daihon) >"${d}/build.log" 2>&1
build_code=$?
if [ "${build_code}" -ne 0 ]; then
  tail -n 30 "${d}/build.log" >&2
  echo "daihon のビルドの終了コードが ${build_code}" >&2
  exit 1
fi
bin="${root}/Daihon/target/debug/daihon"
if [ ! -x "${bin}" ]; then
  echo "ビルドした daihon が見つからない: Daihon/target/debug/daihon" >&2
  exit 1
fi

mkdir -p "${d}/work"
cp -R Daihon/examples/v2/. "${d}/work/"

cat >"${d}/drive.py" <<'PY'
import os, pty, re, select, struct, sys, fcntl, termios, time

bin_path, out_path = sys.argv[1], sys.argv[2]
names = [b"session-start", b"session-handoff", b"done-notify"]

pid, fd = pty.fork()
if pid == 0:
    os.environ["TERM"] = "xterm-256color"
    os.execv(bin_path, [bin_path, "tui"])

# 幅 120・高さ 40
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 120, 0, 0))

buf = b""
eof = False

def strip(b):
    b = re.sub(rb"\x1b\[[0-9;?]*[ -/]*[@-~]", b"", b)
    b = re.sub(rb"\x1b\][^\x07\x1b]*(\x07|\x1b\\)", b"", b)
    return b

def seen_all(b):
    s = strip(b)
    return all(n in b or n in s for n in names)

# 一覧が出るまで読む（3 つの名前が描かれるか、描き終えて出力が止まるまで）
start = time.time()
while not eof:
    if seen_all(buf):
        break
    if buf and time.time() - start > 20:
        break
    r, _, _ = select.select([fd], [], [], 1.0)
    if not r:
        if buf:
            break  # 描き終えて静かになった
        continue
    try:
        data = os.read(fd, 65536)
    except OSError:
        eof = True
        break
    if not data:
        eof = True
        break
    buf += data

if not eof:
    os.write(fd, b"q")
    while True:
        try:
            data = os.read(fd, 65536)
        except OSError:
            break
        if not data:
            break
        buf += data

_, status = os.waitpid(pid, 0)
if os.WIFEXITED(status):
    code = os.WEXITSTATUS(status)
else:
    code = 128 + os.WTERMSIG(status)

with open(out_path, "wb") as f:
    f.write(buf + b"\n" + strip(buf))

print("exit=%d sent_q=%s" % (code, "no" if eof else "yes"))
if eof:
    print("q を押す前に daihon tui が閉じた", file=sys.stderr)
    sys.exit(code if code != 0 else 1)
sys.exit(code)
PY

(cd "${d}/work" && python3 -I "${d}/drive.py" "${bin}" "${d}/screen.txt") >"${d}/drive.log" 2>&1
code=$?
cat "${d}/drive.log"

fail=0
if [ "${code}" -ne 0 ]; then
  echo "daihon tui の終了コードが ${code}（0 ではない）" >&2
  fail=1
fi
for name in session-start session-handoff done-notify; do
  if grep -aqF -- "${name}" "${d}/screen.txt"; then
    echo "ok: 画面に ${name} が出ている"
  else
    echo "画面に ${name} が出ていない" >&2
    fail=1
  fi
done
exit "${fail}"
