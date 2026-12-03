#!/usr/bin/env bash
# daihon-check: browser-view/s3-c12
# def-hash: sha256:689d4e9c2e5d28d9f0f2893fd7e13c8514f159e71149ddc408571e555b10ec1e
#
# 下ごしらえ: Daihon/examples/v2 を一時ディレクトリに写して commit し（s1-c1）、s2-c1 の台本の書き換えと
# `daihon check done-notify s2-c2 --fail` をし、`daihon view --serve --port 18787` を起動して（s3-c1）、
# 1 行書き換え（s3-c2）、POST / を送る（s3-c3）。s3-c6〜s3-c8 のボタンの記録は、r11 で同じ記録になるとされる
# `daihon approve persona`・`daihon check` で代える（s3-c9 の「作り直しを頼む」は発見を 1 件足すだけなので省く）。
# s3-c10 の詰まりの発見を置き、s3-c11 の commit とペルソナへの 1 行の追加をしてから、s3-c12 の操作を踏む:
#   curl -s --max-time 5 http://127.0.0.1:18787/ > page2.html
# 確かめること:
#   - page2.html に `<form` が 1 つも無い
#   - ページの中のスクリプトに `/record` へ裏で送る処理（`fetch(`）がある
#   - 知らせの入れ物（role="status"）がある
#   - `<script src=` が無い
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"
PORT=18787
BASE="http://127.0.0.1:${PORT}"

for cmd in git daihon perl curl lsof python3; do
  if ! command -v "${cmd}" >/dev/null 2>&1; then
    echo "SKIP: ${cmd} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi
if lsof -nP -iTCP:${PORT} -sTCP:LISTEN >/dev/null 2>&1; then
  echo "SKIP: ポート ${PORT} をすでにほかのプロセスが使っている" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c12.XXXXXX")" || exit 77
SERVER_PID=""
cleanup() {
  if [ -n "${SERVER_PID}" ] && kill -0 "${SERVER_PID}" 2>/dev/null; then
    kill -INT "${SERVER_PID}" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "${SERVER_PID}" 2>/dev/null || break
      sleep 0.5
    done
    kill -KILL "${SERVER_PID}" 2>/dev/null
    wait "${SERVER_PID}" 2>/dev/null
  fi
  rm -rf "${WORK}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

cp -R "${ROOT}/Daihon/examples/v2" "${WORK}/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "${WORK}/try-view" || exit 1

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（s1-c1）
( git init -q && ${G} add -A && ${G} commit -qm base )
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s1-c1 の git init と commit）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c1 のうち台本と状態を変える部分）
(
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' >/dev/null
)
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c1 の perl と daihon check）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s3-c1）: サーバを起動したままにする
SERVER_LOG="${WORK}/server.log"
daihon view --serve --port ${PORT} >"${SERVER_LOG}" 2>&1 &
SERVER_PID=$!
up=0
for _ in $(seq 1 40); do
  kill -0 "${SERVER_PID}" 2>/dev/null || break
  if lsof -nP -a -p "${SERVER_PID}" -iTCP:${PORT} -sTCP:LISTEN >/dev/null 2>&1; then
    up=1; break
  fi
  sleep 0.25
done
if [ "${up}" -ne 1 ]; then
  echo "FAIL: 下ごしらえ（s3-c1 の daihon view --serve --port ${PORT}）が待ち受けを始めなかった。サーバの出力:" >&2
  cat "${SERVER_LOG}" >&2
  exit 1
fi
curl -s --max-time 5 "${BASE}/" > served.html || { echo "FAIL: 下ごしらえ（s3-c1 の curl）に失敗" >&2; exit 1; }

# 下ごしらえ（s3-c2・s3-c3）
perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md || exit 1
curl -s --max-time 5 "${BASE}/" > /dev/null
curl -s -o /dev/null --max-time 5 -X POST "${BASE}/"

# 下ごしらえ（s3-c6〜s3-c8）: ボタンと同じ記録を CLI で付ける
(
  daihon approve persona two-machine-dev >/dev/null &&
  daihon check done-notify s1-c1 --pass >/dev/null &&
  daihon check done-notify s2-c2 --pass >/dev/null &&
  daihon check done-notify s1-c1 --fail --reason '許可の確認が出なかった' >/dev/null
)
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s3-c6〜s3-c8 の記録）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s3-c10）: 見本の発見を写して id と kind を変えて置く
SRC=daihon/state/findings/f-20261202-session-handoff-1.json
DST=daihon/state/findings/f-20261202-session-handoff-9.json
if [ ! -f "${SRC}" ]; then
  echo "FAIL: 見本の発見 ${SRC} が無い" >&2
  exit 1
fi
python3 -I - "${SRC}" "${DST}" <<'COPY_PY' || { echo "FAIL: 発見を写せなかった" >&2; exit 1; }
import sys, json
src, dst = sys.argv[1], sys.argv[2]
d = json.load(open(src, encoding="utf-8"))
d["id"] = "f-20261202-session-handoff-9"
d["kind"] = "stuck"
with open(dst, "w", encoding="utf-8") as f:
    json.dump(d, f, ensure_ascii=False, indent=2)
    f.write("\n")
COPY_PY

# 下ごしらえ（s3-c11）: commit してから two-machine-dev の「## 環境」の下に 1 行足す
( git add -A && ${G} commit -qm approved )
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s3-c11 の commit）の終了コードが ${rc}" >&2
  exit 1
fi
perl -pi -e 's/^(## 環境\n)/$1- 外出先ではタブレットも使う\n/' daihon/personas/two-machine-dev.md || exit 1

# s3-c12 の操作
curl -s --max-time 5 "${BASE}/" > page2.html
rc=$?
if [ "${rc}" -ne 0 ] || [ ! -s page2.html ]; then
  echo "FAIL: curl -s --max-time 5 ${BASE}/ > page2.html が失敗した（終了コード ${rc}）" >&2
  exit 1
fi

python3 -I - page2.html <<'CHECK_PY'
import sys, re
from html.parser import HTMLParser

html = open(sys.argv[1], encoding="utf-8", errors="replace").read()

class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.in_script = False
        self.scripts = []
        self.script_src = []
        self.status = 0
    def handle_starttag(self, tag, attrs):
        a = {k.lower(): (v or "") for k, v in attrs}
        if tag == "script":
            self.in_script = True
            if "src" in a:
                self.script_src.append(a["src"])
        if a.get("role", "").strip().lower() == "status":
            self.status += 1
    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        if tag == "script":
            self.in_script = False
    def handle_endtag(self, tag):
        if tag == "script":
            self.in_script = False
    def handle_data(self, d):
        if self.in_script:
            self.scripts.append(d)

p = P()
p.feed(html)
js = "\n".join(p.scripts)
fail = 0

def ok(m): print("OK: " + m)
def bad(m):
    global fail
    print("FAIL: " + m, file=sys.stderr)
    fail = 1

n_form = len(re.findall(r"<form(?=[\s>/])", html, re.I))
if n_form == 0:
    ok("page2.html に <form が 1 つも無い")
else:
    bad("page2.html に <form が " + str(n_form) + " 個ある")

has_fetch = "fetch(" in js
has_record = "/record" in js
if has_fetch and has_record:
    ok("ページの中のスクリプトに fetch( と /record がある")
else:
    bad("ページの中のスクリプトに /record へ裏で送る処理が無い（fetch( "
        + ("あり" if has_fetch else "なし") + "、/record " + ("あり" if has_record else "なし") + "）")

if p.status > 0:
    ok("知らせの入れ物（role=\"status\"）がある")
else:
    bad("知らせの入れ物（role=\"status\"）が無い")

lit = len(re.findall(r"<script\s+src\s*=", html, re.I))
if lit == 0 and not p.script_src:
    ok("<script src= が無い")
else:
    bad("<script src= がある: " + ", ".join(p.script_src)[:200])

sys.exit(fail)
CHECK_PY
exit $?
