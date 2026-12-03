#!/usr/bin/env bash
# daihon-check: browser-view/s3-c5
# def-hash: sha256:29d3270009ae0b0dcede6e83eb00bd86447601de9efe9c38f31178b0e6e2aa01
#
# s1-c1・s2-c1・s3-c1・s3-c2・s3-c3 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えて `daihon check done-notify s2-c2 --fail` を記録し、`daihon view --serve --port 18787` を起動して
# curl で開き、1 行書き換え、POST / を送る）をしてから、s3-c5 の操作を踏む:
#   `curl -s --max-time 5 http://127.0.0.1:18787/ > page.html` でページを取り、page.html から
#   `two-machine-dev` の「承認する」と `done-notify` の `s1-c1` の「通った」の送信（送り先・中身）を読み取って、
#   合言葉なし・違う合言葉で POST し、同じ中身を GET でも送る
# 確かめること:
#   - 合言葉の無い送信と違う合言葉の送信は、どれも HTTP の 403 で断られる
#   - GET を含めて、送る前後で daihon/state/ の下のファイルの shasum が 1 つも変わらない
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH:/usr/sbin:/usr/bin:/bin"
PORT=18787
BASE="http://127.0.0.1:$PORT"

for cmd in git daihon perl curl lsof shasum python3; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "SKIP: $cmd が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "$ROOT/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi
if lsof -nP -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
  echo "SKIP: ポート $PORT をすでにほかのプロセスが使っている" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c5.XXXXXX")" || exit 77
SERVER_PID=""
cleanup() {
  if [ -n "$SERVER_PID" ] && kill -0 "$SERVER_PID" 2>/dev/null; then
    kill -INT "$SERVER_PID" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "$SERVER_PID" 2>/dev/null || break
      sleep 0.5
    done
    kill -KILL "$SERVER_PID" 2>/dev/null
    wait "$SERVER_PID" 2>/dev/null
  fi
  rm -rf "$WORK"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（s1-c1）
( git init -q && $G add -A && $G commit -qm base )
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s1-c1 の git init と commit）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c1 のうち台本と状態を変える部分。ページの書き出しはこのチェックの状態に関わらないので省く）
(
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' >/dev/null
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c1 の perl と daihon check）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s3-c1）: サーバを起動したままにする
SERVER_LOG="$WORK/server.log"
daihon view --serve --port $PORT >"$SERVER_LOG" 2>&1 &
SERVER_PID=$!
up=0
for _ in $(seq 1 40); do
  kill -0 "$SERVER_PID" 2>/dev/null || break
  if lsof -nP -a -p "$SERVER_PID" -iTCP:$PORT -sTCP:LISTEN >/dev/null 2>&1; then
    up=1; break
  fi
  sleep 0.25
done
if [ "$up" -ne 1 ]; then
  echo "FAIL: 下ごしらえ（s3-c1 の daihon view --serve --port ${PORT}）が待ち受けを始めなかった。サーバの出力:" >&2
  cat "$SERVER_LOG" >&2
  exit 1
fi
curl -s --max-time 5 "$BASE/" > served.html || { echo "FAIL: 下ごしらえ（s3-c1 の curl）に失敗" >&2; exit 1; }

# 下ごしらえ（s3-c2・s3-c3）
perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md || exit 1
curl -s --max-time 5 "$BASE/" > /dev/null
curl -s -o /dev/null --max-time 5 -X POST "$BASE/"

# s3-c5 の操作: ページを取る
curl -s --max-time 5 "$BASE/" > page.html
rc=$?
if [ "$rc" -ne 0 ] || [ ! -s page.html ]; then
  echo "FAIL: curl でページを取れなかった（終了コード ${rc}）" >&2
  exit 1
fi

# 送る前の daihon/state/ の shasum
state_sums() { ( cd daihon/state 2>/dev/null && find . -type f -exec shasum {} + | sort ); }
state_sums > "$WORK/before.txt"

# page.html から 2 つのボタンの送信を読み取る。
# 出力は 1 行に 1 つ: ラベル<TAB>送り先 URL<TAB>Content-Type<TAB>合言葉なしの本文<TAB>違う合言葉の本文<TAB>合言葉の見出し名<TAB>GET の問い合わせ（合言葉なし）<TAB>GET の問い合わせ（違う合言葉）
cat > "$WORK/parse.py" <<'PY'
import sys, re, json
from html.parser import HTMLParser
from urllib.parse import urljoin, urlencode, urlparse

base, path = sys.argv[1], sys.argv[2]
html = open(path, encoding="utf-8", errors="replace").read()
TOKEN_RE = re.compile(r"(token|csrf|secret|nonce|pass|aikotoba|合言葉)", re.I)
WRONG = "kantoku-wrong-passphrase-0000"

class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.forms, self.buttons, self.metas, self.scripts = [], [], [], []
        self.form = None; self.btn = None; self.in_script = False
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        if tag == "form":
            self.form = {"attrs": a, "fields": [], "buttons": []}
            self.forms.append(self.form)
        elif tag in ("input", "textarea", "select") and self.form is not None and a.get("name"):
            if tag == "input" and a.get("type", "").lower() in ("submit", "button", "image"):
                b = {"attrs": a, "text": a.get("value", ""), "form": self.form}
                self.form["buttons"].append(b); self.buttons.append(b)
            else:
                self.form["fields"].append((a["name"], a.get("value", "")))
        elif tag == "button":
            self.btn = {"attrs": a, "text": "", "form": self.form}
            self.buttons.append(self.btn)
            if self.form is not None:
                self.form["buttons"].append(self.btn)
        elif tag == "meta":
            self.metas.append(a)
        elif tag == "script":
            self.in_script = True; self.scripts.append("")
    def handle_endtag(self, tag):
        if tag == "form": self.form = None
        elif tag == "button": self.btn = None
        elif tag == "script": self.in_script = False
    def handle_data(self, d):
        if self.btn is not None: self.btn["text"] += d
        if self.in_script: self.scripts[-1] += d

p = P(); p.feed(html)
js = "\n".join(p.scripts)

def context(b):
    vals = list(b["attrs"].values())
    if b["form"] is not None:
        vals += list(b["form"]["attrs"].values()) + [v for _, v in b["form"]["fields"]]
    return " ".join(vals)

def find(label, text, ids):
    for b in p.buttons:
        if text in b["text"] and all(i in context(b) for i in ids):
            return b
    return None

def same_origin(url):
    u, bu = urlparse(url), urlparse(base)
    return (u.scheme, u.netloc) == (bu.scheme, bu.netloc)

header = ""
m = re.search(r"""['"](X-[A-Za-z0-9-]*(?:Token|Secret|Pass|Nonce|Csrf)[A-Za-z0-9-]*)['"]""", js, re.I)
if m: header = m.group(1)

out, missing = [], []
for label, text, ids in (("two-machine-dev の承認する", "承認する", ["two-machine-dev"]),
                         ("done-notify s1-c1 の通った", "通った", ["done-notify", "s1-c1"])):
    b = find(label, text, ids)
    if b is None:
        missing.append(label); continue
    a = b["attrs"]
    if b["form"] is not None:
        fa = b["form"]["attrs"]
        action = a.get("formaction") or fa.get("action") or "/"
        fields = list(b["form"]["fields"])
        if a.get("name"): fields.append((a["name"], a.get("value", "")))
    else:
        m2 = re.search(r"""fetch\(\s*['"`]([^'"`]+)['"`]""", js)
        action = a.get("data-action") or a.get("data-url") or a.get("data-endpoint") or (m2.group(1) if m2 else "/")
        fields = [(k[5:], v) for k, v in a.items() if k.startswith("data-") and k not in ("data-action", "data-url", "data-endpoint")]
    url = urljoin(base + "/", action)
    if not same_origin(url):
        print("NOTSAME\t" + label + "\t" + url); continue
    plain = [(k, v) for k, v in fields if not TOKEN_RE.search(k)]
    tok_names = [k for k, _ in fields if TOKEN_RE.search(k)] or ["token"]
    bad = plain + [(n, WRONG) for n in tok_names]
    if b["form"] is None and "JSON.stringify" in js:
        ctype = "application/json"
        enc = lambda f: json.dumps(dict(f), ensure_ascii=False)
    else:
        ctype = "application/x-www-form-urlencoded"
        enc = urlencode
    out.append("\t".join(["REQ", label, url, ctype, enc(plain), enc(bad), header, urlencode(plain), urlencode(bad)]))
for l in missing:
    print("MISSING\t" + l)
for o in out:
    print(o)
PY

python3 -I "$WORK/parse.py" "$BASE" page.html > "$WORK/reqs.tsv" 2>"$WORK/parse.err"
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: page.html を読み取れなかった:" >&2; cat "$WORK/parse.err" >&2
  exit 1
fi

fail=0
nreq=0
while IFS=$'\t' read -r kind label rest; do
  case "$kind" in
    MISSING)
      echo "FAIL: page.html に「${label}」のボタン（送信）が見つからず、同じ送信を作れない" >&2; fail=1 ;;
    NOTSAME)
      echo "FAIL: 「${label}」の送り先がこのページのサーバではない（${rest}）" >&2; fail=1 ;;
  esac
done < "$WORK/reqs.tsv"

while IFS=$'\t' read -r kind label url ctype body_plain body_bad hdr q_plain q_bad; do
  [ "$kind" = "REQ" ] || continue
  nreq=$((nreq + 1))
  echo "送り先: ${label} → ${url}（${ctype}）"

  code="$(curl -s -o "$WORK/resp" -w '%{http_code}' --max-time 5 -X POST -H "Content-Type: $ctype" --data-binary "$body_plain" "$url")"
  if [ "$code" = "403" ]; then
    echo "OK: ${label} を合言葉なしで送ると 403"
  else
    echo "FAIL: ${label} を合言葉なしで送ると ${code}（403 ではない）: $(head -c 200 "$WORK/resp")" >&2; fail=1
  fi

  if [ -n "$hdr" ]; then
    code="$(curl -s -o "$WORK/resp" -w '%{http_code}' --max-time 5 -X POST -H "Content-Type: $ctype" -H "$hdr: kantoku-wrong-passphrase-0000" --data-binary "$body_bad" "$url")"
  else
    code="$(curl -s -o "$WORK/resp" -w '%{http_code}' --max-time 5 -X POST -H "Content-Type: $ctype" --data-binary "$body_bad" "$url")"
  fi
  if [ "$code" = "403" ]; then
    echo "OK: ${label} を違う合言葉で送ると 403"
  else
    echo "FAIL: ${label} を違う合言葉で送ると ${code}（403 ではない）: $(head -c 200 "$WORK/resp")" >&2; fail=1
  fi

  # 同じ中身を GET でも送る（状態が変わらないことだけを確かめる）
  sep='?'; case "$url" in *\?*) sep='&' ;; esac
  curl -s -o /dev/null --max-time 5 "${url}${sep}${q_plain}"
  curl -s -o /dev/null --max-time 5 "${url}${sep}${q_bad}"
done < "$WORK/reqs.tsv"

if [ "$nreq" -eq 0 ] && [ "$fail" -eq 0 ]; then
  echo "FAIL: page.html から送信を 1 つも読み取れなかった" >&2; fail=1
fi

# 送ったあとの daihon/state/ の shasum
state_sums > "$WORK/after.txt"
if diff "$WORK/before.txt" "$WORK/after.txt" > "$WORK/state.diff"; then
  echo "OK: 送る前後で daihon/state/ の下のファイルの shasum が変わっていない"
else
  echo "FAIL: 送る前後で daihon/state/ の下のファイルの shasum が変わった:" >&2; cat "$WORK/state.diff" >&2; fail=1
fi

exit "$fail"
