#!/usr/bin/env bash
# daihon-check: browser-view/s3-c16
# def-hash: sha256:9b73e4463072ed3eb4cabdba0977a5d3b3add71993cbd3c014bba938d7daa618
#
# 下ごしらえは s3-c13 と同じ（Daihon/examples/v2 を写して commit、s2-c1 の書き換えと記録、`daihon view --serve --port 18787`、
# s3-c2・s3-c3、s3-c5 のページの取得、s3-c6〜s3-c8 の記録を CLI で代え、s3-c10 の詰まりの発見、s3-c11 の commit と
# ペルソナへの 1 行の追加、s3-c12 の page2.html、s3-c13 の合言葉つきの「承認する」の送信）。そのあと s3-c16 の操作を踏む:
#   daihon/state/ の下のファイルの shasum を控え、ページから done-notify の s1-c1 の「通った」の送信（送り先・中身）を読み取り、
#   合言葉だけを違うものに替えて `curl -s -i` で送る
# 確かめること:
#   - 返る HTTP の番号が 403
#   - 本文が JSON として読める
#   - 本文（JSON）の理由に「開き直」を含む文がある（ページを開き直せば直ること）
#   - 送る前後で daihon/state/ の下のファイルの shasum が 1 つも変わらない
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c16.XXXXXX")" || exit 77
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

# 下ごしらえ（s3-c5）: 記録を付ける前のページを取っておく（s1-c1 の「通った」の送信の形を読むため）
curl -s --max-time 5 "${BASE}/" > page.html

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
print("\t".join(["REQ", url, ctype, body, header or "-", token]))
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
if [ "${hdr}" != "-" ]; then
  curl -s -i --max-time 10 -X POST -H "Content-Type: ${ctype}" -H "${hdr}: ${token}" --data-binary "${body}" "${url}" > "${WORK}/resp.txt"
else
  curl -s -i --max-time 10 -X POST -H "Content-Type: ${ctype}" --data-binary "${body}" "${url}" > "${WORK}/resp.txt"
fi
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: curl -s -i の送信が失敗した（終了コード ${rc}）" >&2
  exit 1
fi

# ここから s3-c16 の操作
state_sums() { ( cd daihon/state 2>/dev/null && find . -type f -exec shasum {} + | sort ); }
state_sums > "${WORK}/before.txt"

# done-notify の s1-c1 の「通った」の送信を読み取る（今のページ page2.html を先に、無ければ s3-c5 で取った page.html）。
# 合言葉だけを違う値に替えた本文を作る。
# 出力: REQ<TAB>送り先 URL<TAB>Content-Type<TAB>本文<TAB>合言葉の見出し名<TAB>読んだページ / MISSING<TAB>理由 / NOTSAME<TAB>URL
cat > "${WORK}/parse16.py" <<'PY'
import sys, re, json
from html.parser import HTMLParser
from urllib.parse import urljoin, urlencode, urlparse

base, paths = sys.argv[1], sys.argv[2:]
TOKEN_RE = re.compile(r"(token|csrf|secret|nonce|passphrase|aikotoba|合言葉)", re.I)
WRONG = "kantoku-wrong-passphrase-0000"
VOID = {"area","base","br","col","embed","hr","img","input","link","meta","source","track","wbr"}

class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.buttons, self.scripts = [], []
        self.form = None; self.btn = None; self.in_script = False; self.stack = []
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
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

def ctx(b):
    vals = list(b["attrs"].values())
    if b["form"] is not None:
        vals += list(b["form"]["attrs"].values()) + [v for _, v in b["form"]["fields"]]
    return vals

def is_target(b, use_anc):
    if "通った" not in b["text"]:
        return False
    vals = ctx(b)
    if use_anc:
        vals = vals + [b["anc"]]
    joined = " ".join(vals)
    return "done-notify" in joined and re.search(r"(?<![\w-])s1-c1(?![\w-])", joined) is not None

for path in paths:
    try:
        html = open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        continue
    p = P(); p.feed(html)
    js = "\n".join(p.scripts)
    cands = [b for b in p.buttons if is_target(b, False)] or [b for b in p.buttons if is_target(b, True)]
    if not cands:
        continue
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
    header = ""
    m = re.search(r"""['"](X-[A-Za-z0-9-]*(?:Token|Secret|Pass|Nonce|Csrf)[A-Za-z0-9-]*)['"]""", js, re.I)
    if m: header = m.group(1)
    names = [k for k, _ in fields if TOKEN_RE.search(k)]
    if names:
        fields = [(k, WRONG if TOKEN_RE.search(k) else v) for k, v in fields]
    else:
        fields.append(("token", WRONG))
    if b["form"] is None and "JSON.stringify" in js:
        ctype, body = "application/json", json.dumps(dict(fields), ensure_ascii=False)
    else:
        ctype, body = "application/x-www-form-urlencoded", urlencode(fields)
    print("\t".join(["REQ", url, ctype, body, header or "-", path]))
    sys.exit(0)
print("MISSING\tページ（page2.html・page.html）に done-notify の s1-c1 の「通った」のボタン（送信）が無い")
PY

python3 -I "${WORK}/parse16.py" "${BASE}" page2.html page.html > "${WORK}/req16.tsv" 2>"${WORK}/parse16.err"
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: ページを読み取れなかった:" >&2; cat "${WORK}/parse16.err" >&2
  exit 1
fi
IFS=$'\t' read -r kind16 url16 ctype16 body16 hdr16 src16 < "${WORK}/req16.tsv"
case "${kind16}" in
  REQ) ;;
  MISSING) echo "FAIL: ${url16}" >&2; exit 1 ;;
  NOTSAME) echo "FAIL: 「通った」の送り先がこのページのサーバではない（${url16}）" >&2; exit 1 ;;
  *) echo "FAIL: ページから送信を読み取れなかった" >&2; exit 1 ;;
esac
echo "送り先: ${url16}（${ctype16}、${src16} から読んだ）"

if [ "${hdr16}" != "-" ]; then
  curl -s -i --max-time 10 -X POST -H "Content-Type: ${ctype16}" -H "${hdr16}: kantoku-wrong-passphrase-0000" --data-binary "${body16}" "${url16}" > "${WORK}/resp16.txt"
else
  curl -s -i --max-time 10 -X POST -H "Content-Type: ${ctype16}" --data-binary "${body16}" "${url16}" > "${WORK}/resp16.txt"
fi
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: curl -s -i の送信が失敗した（終了コード ${rc}）" >&2
  exit 1
fi

fail=0
python3 -I - "${WORK}/resp16.txt" <<'RESP_PY'
import sys, re, json
raw = open(sys.argv[1], "rb").read().decode("utf-8", errors="replace")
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

if code == "403":
    ok("違う合言葉の「通った」に 403 が返った")
else:
    bad("違う合言葉の「通った」に " + code + " が返った（403 ではない）: " + body[:200])

try:
    j = json.loads(body)
except Exception:
    j = None
def strings(o):
    if isinstance(o, dict):
        for v in o.values():
            yield from strings(v)
    elif isinstance(o, list):
        for v in o:
            yield from strings(v)
    elif isinstance(o, str):
        yield o
if j is None:
    bad("本文が JSON ではない: " + body.strip()[:200])
else:
    ok("本文が JSON: " + body.strip()[:200])
    hits = [s for s in strings(j) if "開き直" in s]
    if hits:
        ok("理由に「開き直」を含む文がある: " + hits[0])
    else:
        bad("本文の JSON に「開き直」を含む文が無い: " + body.strip()[:200])
sys.exit(fail)
RESP_PY
[ $? -eq 0 ] || fail=1

state_sums > "${WORK}/after.txt"
if diff "${WORK}/before.txt" "${WORK}/after.txt" > "${WORK}/state.diff"; then
  echo "OK: 送る前後で daihon/state/ の下のファイルの shasum が変わっていない"
else
  echo "FAIL: 送る前後で daihon/state/ の下のファイルの shasum が変わった:" >&2; cat "${WORK}/state.diff" >&2; fail=1
fi

exit "${fail}"
