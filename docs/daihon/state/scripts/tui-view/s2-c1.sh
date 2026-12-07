#!/usr/bin/env bash
# daihon-check: tui-view/s2-c1
# def-hash: sha256:1f368e0688625b4948ac55178366340a3c6aae859b8c2690e18353a8e61a56e6
# 見本（Daihon/examples/v2）の写しで daihon tui を開き、done-notify の詳細で s2-c2 を選んで x を押し、
# q で閉じてから daihon status --json を見る → done-notify の s2-c2 が passed で、記録の by が human。
# TUI は疑似端末（python3 の pty）越しにキーを送って操作する。
set -u

if [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
fi
export PATH

for tool in daihon jq python3; do
  if ! command -v "${tool}" >/dev/null 2>&1; then
    echo "${tool} が見つからないため、この環境では確かめられない"
    exit 77
  fi
done

src="Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  echo "NG: 見本 ${src} が見つからない"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
cp -R "${src}" "${d}/try-tui"
work="${d}/try-tui"

# 前の Step（s1-c2）の続き: done-notify を選んで Tab で詳細に移った状態から、s2-c2 を選ぶ。
# 一覧の並びと、Tab で最初に選ばれるチェック（まだ通っていない最初の manual）を status から求める。
before="$(cd "${work}" && daihon status --json)" || { echo "NG: 操作の前の daihon status --json が失敗した"; exit 1; }
scn_idx="$(printf '%s' "${before}" | jq '[.scenarios[].id] | index("done-notify")')"
chk_list="$(printf '%s' "${before}" | jq -c '[.scenarios[] | select(.id == "done-notify") | .steps[].checks[]]')"
tgt_idx="$(printf '%s' "${chk_list}" | jq 'map(.id) | index("s2-c2")')"
tab_idx="$(printf '%s' "${chk_list}" | jq '(map(.mode == "manual" and .status != "passed") | index(true)) // 0')"
total="$(printf '%s' "${chk_list}" | jq 'length')"
if [ "${scn_idx}" = "null" ] || [ "${tgt_idx}" = "null" ]; then
  echo "NG: 見本に done-notify の s2-c2 が見つからない"
  exit 1
fi
moves=$(( (tgt_idx - tab_idx + total) % total ))

keys=""
i=0
while [ "${i}" -lt "${scn_idx}" ]; do keys="${keys}j"; i=$((i + 1)); done
keys="${keys}"$'\t'
i=0
while [ "${i}" -lt "${moves}" ]; do keys="${keys}j"; i=$((i + 1)); done
keys="${keys}xq"

# 疑似端末で daihon tui を動かす。画面が出た（代替画面に切り替わった）のを見てからキーを送り、終わるまで読む。
cat > "${d}/drive.py" <<'PY'
import os, pty, sys, struct, fcntl, termios, select, time

work, keys = sys.argv[1], sys.argv[2]
pid, fd = pty.fork()
if pid == 0:
    os.chdir(work)
    os.environ["TERM"] = "xterm-256color"
    os.execvp("daihon", ["daihon", "tui"])
fcntl.ioctl(fd, termios.TIOCSWINSZ, struct.pack("HHHH", 40, 160, 0, 0))
buf = b""
sent = False
deadline = time.time() + 30
while time.time() < deadline:
    r, _, _ = select.select([fd], [], [], 0.2)
    if r:
        try:
            chunk = os.read(fd, 65536)
        except OSError:
            break
        if not chunk:
            break
        buf += chunk
        # 端末への問い合わせ（カーソル位置）には答える
        if b"\x1b[6n" in chunk:
            os.write(fd, b"\x1b[1;1R")
    if not sent and b"\x1b[?1049h" in buf:
        os.write(fd, keys.encode())
        sent = True
_, status = os.waitpid(pid, 0)
code = os.waitstatus_to_exitcode(status) if hasattr(os, "waitstatus_to_exitcode") else (status >> 8)
if not sent:
    print("NG: daihon tui の画面が出なかった")
    sys.exit(1)
sys.exit(code)
PY

python3 -I "${d}/drive.py" "${work}" "${keys}" > "${d}/tui.out" 2>&1
tui_code=$?
if [ "${tui_code}" -ne 0 ]; then
  grep '^NG:' "${d}/tui.out" || echo "NG: daihon tui が終了コード ${tui_code} で終わった"
  exit 1
fi

after="$(cd "${work}" && daihon status --json)" || { echo "NG: q で閉じたあとの daihon status --json が失敗した"; exit 1; }
chk="$(printf '%s' "${after}" | jq -c '.scenarios[] | select(.id == "done-notify") | .steps[].checks[] | select(.id == "s2-c2")')"
if [ -z "${chk}" ]; then
  echo "NG: daihon status --json に done-notify の s2-c2 が出ない"
  exit 1
fi
status="$(printf '%s' "${chk}" | jq -r '.status')"
by="$(printf '%s' "${chk}" | jq -r '.record.by // "なし"')"
ok=0
if [ "${status}" != "passed" ]; then
  echo "NG: done-notify の s2-c2 の状態が passed でない（${status}）"
  ok=1
fi
if [ "${by}" != "human" ]; then
  echo "NG: done-notify の s2-c2 の記録の by が human でない（${by}）"
  ok=1
fi
if [ "${ok}" -ne 0 ]; then
  exit 1
fi
echo "done-notify の s2-c2: status=${status}, by=${by}"
exit 0
