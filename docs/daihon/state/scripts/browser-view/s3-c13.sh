#!/usr/bin/env bash
# daihon-check: browser-view/s3-c13
# def-hash: sha256:4e629939c9d8e41f3615f43c3b0ecc838f3697ca0b1e28b785ef1e5e5ccbf7c3
#
# 下ごしらえは s3-c12 と同じ（Daihon/examples/v2 を写して commit、s2-c1 の書き換えと記録、`daihon view --serve --port 18787`、
# s3-c2・s3-c3、s3-c6〜s3-c8 の記録を CLI で代え、s3-c10 の詰まりの発見、s3-c11 の commit とペルソナへの 1 行の追加、
# s3-c12 の `curl -s --max-time 5 http://127.0.0.1:18787/ > page2.html`）。そのあと s3-c13 の操作を踏む:
#   daihon/state/approvals.json の shasum を控え、page2.html の合言葉と two-machine-dev の「承認する」の送信（送り先・中身）を
#   読み取って、同じ送信を `curl -s -i` で送る
# 確かめること:
#   - 返る HTTP の番号が 2 で始まる
#   - 応答の見出しに Content-Type: application/json がある
#   - 本文に `<html` が無い（HTML ではない）
#   - 本文に知らせに出す文が入っている（JSON の文字列の値として、空でない文がある）
#   - `daihon status` のペルソナの欄で two-machine-dev が承認済みになる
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c13.XXXXXX")" || exit 77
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


# 下ごしらえ（s3-c12）
curl -s --max-time 5 "${BASE}/" > page2.html
rc=$?
if [ "${rc}" -ne 0 ] || [ ! -s page2.html ]; then
  echo "FAIL: 下ごしらえ（s3-c12 の curl）でページを取れなかった（終了コード ${rc}）" >&2
  exit 1
fi

# s3-c13 の操作: approvals.json の shasum を控える
before_sum="$(shasum daihon/state/approvals.json 2>/dev/null | awk '{print $1}')"
echo "控えた approvals.json の shasum: ${before_sum:-（ファイルが無い）}"

# page2.html から合言葉と two-machine-dev の「承認する」の送信を読み取る。
# 出力: REQ<TAB>送り先 URL<TAB>Content-Type<TAB>本文<TAB>合言葉の見出し名<TAB>合言葉
#   または MISSING<TAB>理由 / NOTSAME<TAB>URL
cat > "${WORK}/parse.py" <<'PY'
import sys, re, json
from html.parser import HTMLParser
from urllib.parse import urljoin, urlencode, urlparse

base, path = sys.argv[1], sys.argv[2]
html = open(path, encoding="utf-8", errors="replace").read()
TOKEN_RE = re.compile(r"(token|csrf|secret|nonce|passphrase|aikotoba|合言葉)", re.I)
VOID = {"area","base","br","col","embed","hr","img","input","link","meta","source","track","wbr"}

class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.buttons, self.metas, self.scripts, self.all_attrs = [], [], [], []
        self.form = None; self.btn = None; self.in_script = False; self.stack = []
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        self.all_attrs.append(a)
        anc = " ".join(" ".join(x.values()) for _, x in self.stack)
        if tag == "form":
            self.form = {"attrs": a, "fields": []}
        elif tag in ("input", "textarea", "select") and self.form is not None and a.get("name"):
            if tag == "input" and a.get("type", "").lower() in ("submit", "button", "image"):
                self.buttons.append({"attrs": a, "text": a.get("value", ""), "form": self.form, "anc": anc})
            else:
                self.form["fields"].append((a["name"], a.get("value", "")))
        elif tag == "button":
            self.btn = {"attrs": a, "text": "", "form": self.form, "anc": anc}
            self.buttons.append(self.btn)
        elif tag == "meta":
            self.metas.append(a)
        elif tag == "script":
            self.in_script = True; self.scripts.append("")
        if tag not in VOID:
            self.stack.append((tag, a))
    def handle_endtag(self, tag):
        if tag == "form": self.form = None
        elif tag == "button": self.btn = None
        elif tag == "script": self.in_script = False
        for i in range(len(self.stack) - 1, -1, -1):
            if self.stack[i][0] == tag:
                del self.stack[i:]; break
    def handle_data(self, d):
        if self.btn is not None: self.btn["text"] += d
        if self.in_script: self.scripts[-1] += d

p = P(); p.feed(html)
js = "\n".join(p.scripts)

def ctx(b):
    vals = list(b["attrs"].values())
    if b["form"] is not None:
        vals += list(b["form"]["attrs"].values()) + [v for _, v in b["form"]["fields"]]
    return " ".join(vals)

def is_approve(b):
    t = b["text"].strip()
    return "承認する" in t and "読んで" not in t

cands = [b for b in p.buttons if is_approve(b) and "two-machine-dev" in ctx(b)]
if not cands:
    cands = [b for b in p.buttons if is_approve(b) and "two-machine-dev" in b["anc"]]
if not cands:
    print("MISSING\tpage2.html に two-machine-dev の「承認する」のボタン（送信）が無い"); sys.exit(0)
b = cands[0]; a = b["attrs"]

if b["form"] is not None:
    fa = b["form"]["attrs"]
    action = a.get("formaction") or fa.get("action") or "/"
    fields = list(b["form"]["fields"])
    if a.get("name"): fields.append((a["name"], a.get("value", "")))
else:
    m = re.search(r"""fetch\(\s*['"`]([^'"`$]+)['"`]""", js)
    action = a.get("data-action") or a.get("data-url") or a.get("data-endpoint") or (m.group(1) if m else "/record")
    fields = [(k[5:], v) for k, v in a.items()
              if k.startswith("data-") and k not in ("data-action", "data-url", "data-endpoint")]
url = urljoin(base + "/", action)
u, bu = urlparse(url), urlparse(base)
if (u.scheme, u.netloc) != (bu.scheme, bu.netloc):
    print("NOTSAME\t" + url); sys.exit(0)

token, tname = "", ""
for k, v in fields:
    if TOKEN_RE.search(k) and v:
        token, tname = v, k; break
if not token:
    for at in p.all_attrs:
        for k, v in at.items():
            if k.startswith("data-") and TOKEN_RE.search(k) and v:
                token, tname = v, k[5:]; break
        if token: break
if not token:
    for mt in p.metas:
        if TOKEN_RE.search(mt.get("name", "")) and mt.get("content"):
            token, tname = mt["content"], mt["name"]; break
if not token:
    m = re.search(r"""(\w*(?:token|csrf|secret|nonce|passphrase|aikotoba)\w*)['"]?\s*[:=]\s*['"`]([^'"`\s]{8,})['"`]""", js, re.I)
    if m: token, tname = m.group(2), m.group(1)
if not token:
    print("MISSING\tpage2.html に埋め込まれた合言葉が見つからない"); sys.exit(0)

header = ""
m = re.search(r"""['"](X-[A-Za-z0-9-]*(?:Token|Secret|Pass|Nonce|Csrf)[A-Za-z0-9-]*)['"]""", js, re.I)
if m: header = m.group(1)

if not any(TOKEN_RE.search(k) for k, _ in fields):
    m = re.search(r"""['"]?(\w*(?:token|csrf|secret|nonce|passphrase|aikotoba)\w*)['"]?\s*:""", js, re.I)
    fields.append(((m.group(1) if m else tname) or "token", token))

if b["form"] is None and "JSON.stringify" in js:
    ctype, body = "application/json", json.dumps(dict(fields), ensure_ascii=False)
else:
    ctype, body = "application/x-www-form-urlencoded", urlencode(fields)
print("\t".join(["REQ", url, ctype, body, header, token]))
PY

python3 -I "${WORK}/parse.py" "${BASE}" page2.html > "${WORK}/req.tsv" 2>"${WORK}/parse.err"
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: page2.html を読み取れなかった:" >&2; cat "${WORK}/parse.err" >&2
  exit 1
fi
IFS=$'\t' read -r kind url ctype body hdr token < "${WORK}/req.tsv"
case "${kind}" in
  REQ) ;;
  MISSING) echo "FAIL: ${url}" >&2; exit 1 ;;
  NOTSAME) echo "FAIL: 「承認する」の送り先がこのページのサーバではない（${url}）" >&2; exit 1 ;;
  *) echo "FAIL: page2.html から送信を読み取れなかった" >&2; exit 1 ;;
esac
echo "送り先: ${url}（${ctype}）"

# s3-c13 の操作: 合言葉つきで curl -s -i で送る
if [ -n "${hdr}" ]; then
  curl -s -i --max-time 10 -X POST -H "Content-Type: ${ctype}" -H "${hdr}: ${token}" --data-binary "${body}" "${url}" > "${WORK}/resp.txt"
else
  curl -s -i --max-time 10 -X POST -H "Content-Type: ${ctype}" --data-binary "${body}" "${url}" > "${WORK}/resp.txt"
fi
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: curl -s -i の送信が失敗した（終了コード ${rc}）" >&2
  exit 1
fi

fail=0
python3 -I - "${WORK}/resp.txt" <<'RESP_PY'
import sys, re, json
raw = open(sys.argv[1], "rb").read().decode("utf-8", errors="replace")
# 100 Continue などの途中の応答を飛ばし、最後の応答の見出しと本文に分ける
rest = raw
while True:
    m = re.match(r"HTTP/[\d.]+ (\d{3})[^\r\n]*\r?\n(.*?)\r?\n\r?\n", rest, re.S)
    if not m:
        print("FAIL: 応答の見出しを読めない: " + raw[:200], file=sys.stderr); sys.exit(1)
    code, headers, body = m.group(1), m.group(2), rest[m.end():]
    if code.startswith("1") and re.match(r"HTTP/", body):
        rest = body; continue
    break
fail = 0
def ok(s): print("OK: " + s)
def bad(s):
    global fail
    print("FAIL: " + s, file=sys.stderr); fail = 1

if code.startswith("2"):
    ok("合言葉つきの「承認する」に " + code + " が返った")
else:
    bad("合言葉つきの「承認する」に " + code + " が返った（2 で始まらない）: " + body[:200])

ct = [l.split(":", 1)[1].strip() for l in headers.splitlines() if l.lower().startswith("content-type:")]
if any(c.lower().split(";")[0].strip() == "application/json" for c in ct):
    ok("Content-Type: " + ct[0])
else:
    bad("Content-Type が application/json ではない（" + (", ".join(ct) or "見出しに無い") + "）")

if re.search(r"<html", body, re.I):
    bad("本文が HTML（<html がある）: " + body[:200])
else:
    ok("本文に <html が無い")

msg = None
try:
    j = json.loads(body)
except Exception:
    j = None
def strings(o, key=""):
    if isinstance(o, dict):
        for k, v in o.items():
            yield from strings(v, k)
    elif isinstance(o, list):
        for v in o:
            yield from strings(v, key)
    elif isinstance(o, str):
        yield key, o
if j is None:
    bad("本文が JSON として読めず、知らせに出す文を取り出せない: " + body[:200])
else:
    pairs = [(k, v.strip()) for k, v in strings(j) if v.strip()]
    pref = [v for k, v in pairs if re.search(r"(message|msg|text|notice|toast|notify|知らせ)", k, re.I)]
    sent = [v for k, v in pairs if re.search(r"[^\x00-\x7f]", v)]
    msg = (pref or sent or [None])[0]
    if msg:
        ok("知らせに出す文: " + msg)
    else:
        bad("本文に知らせに出す文が無い: " + body[:200])
sys.exit(fail)
RESP_PY
[ $? -eq 0 ] || fail=1

after_sum="$(shasum daihon/state/approvals.json 2>/dev/null | awk '{print $1}')"
echo "送ったあとの approvals.json の shasum: ${after_sum:-（ファイルが無い）}"

# daihon status で two-machine-dev が承認済みか
daihon status > "${WORK}/status.txt" 2>&1
python3 -I - "${WORK}/status.txt" <<'PY'
import sys
lines = open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines()
in_sec, line = False, None
for l in lines:
    if l.strip() == "ペルソナ":
        in_sec = True; continue
    if in_sec:
        if not l.strip(): break
        if l.strip().startswith("@two-machine-dev"):
            line = l; break
if line is None:
    print("FAIL: daihon status のペルソナの欄に two-machine-dev が無い", file=sys.stderr); sys.exit(1)
if "承認済み" in line and "変更あり" not in line and "未承認" not in line:
    print("OK: daihon status で two-machine-dev が承認済み: " + line.strip()); sys.exit(0)
print("FAIL: daihon status で two-machine-dev が承認済みになっていない: " + line.strip(), file=sys.stderr); sys.exit(1)
PY
[ $? -eq 0 ] || fail=1

exit "${fail}"
