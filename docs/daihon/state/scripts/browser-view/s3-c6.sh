#!/usr/bin/env bash
# daihon-check: browser-view/s3-c6
# def-hash: sha256:d0abec523053f8974c23ceafb0cbf26d3b79347fb981f82a915166a7fea6b4d4
#
# s1-c1・s2-c1・s3-c1・s3-c2・s3-c3・s3-c5 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えて `daihon check done-notify s2-c2 --fail` を記録し、`daihon view --serve --port 18787` を起動して
# curl で開き、1 行書き換え、POST / を送り、`curl -s --max-time 5 http://127.0.0.1:18787/ > page.html` でページを取る）
# をしてから、s3-c6 の操作を踏む:
#   page.html に埋め込まれた合言葉と、`two-machine-dev` の「承認する」の送信（送り先・中身）を読み取り、合言葉つきで curl で送る
#   （s3-c5 の断られる送信は状態を変えない前提なので省く）
# 確かめること:
#   - 返る HTTP の番号が 2 で始まる
#   - `daihon status` のペルソナの欄で two-machine-dev が承認済みになる
#   - daihon/state/approvals.json の two-machine-dev の記録が、同じ台本で `daihon approve persona two-machine-dev`
#     を打ったときと同じ形（同じ項目・同じ hash・by が owner・at が日時）で入る
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH:/usr/sbin:/usr/bin:/bin"
PORT=18787
BASE="http://127.0.0.1:$PORT"

for cmd in git daihon perl curl lsof python3; do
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c6.XXXXXX")" || exit 77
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

# 下ごしらえ（s2-c1 のうち台本と状態を変える部分）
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

# 下ごしらえ（s3-c5）: ページを取る
curl -s --max-time 5 "$BASE/" > page.html
rc=$?
if [ "$rc" -ne 0 ] || [ ! -s page.html ]; then
  echo "FAIL: curl でページを取れなかった（終了コード ${rc}）" >&2
  exit 1
fi

# 比べる相手: 同じ台本の写しで `daihon approve persona two-machine-dev` を打ったときの記録
cp -R "$WORK/try-view" "$WORK/ref" || exit 1
( cd "$WORK/ref" && daihon approve persona two-machine-dev >/dev/null 2>&1 )
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 比べる相手を作る daihon approve persona two-machine-dev の終了コードが ${rc}" >&2
  exit 1
fi

# page.html から合言葉と「承認する」の送信を読み取る。
# 出力: REQ<TAB>送り先 URL<TAB>Content-Type<TAB>本文<TAB>合言葉の見出し名<TAB>合言葉
#   または MISSING<TAB>理由 / NOTSAME<TAB>URL
cat > "$WORK/parse.py" <<'PY'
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

cands = [b for b in p.buttons if "承認する" in b["text"] and "two-machine-dev" in ctx(b)]
if not cands:
    cands = [b for b in p.buttons if "承認する" in b["text"] and "two-machine-dev" in b["anc"]]
if not cands:
    print("MISSING\tpage.html に two-machine-dev の「承認する」のボタン（送信）が無い"); sys.exit(0)
b = cands[0]; a = b["attrs"]

# 送り先と中身
if b["form"] is not None:
    fa = b["form"]["attrs"]
    action = a.get("formaction") or fa.get("action") or "/"
    fields = list(b["form"]["fields"])
    if a.get("name"): fields.append((a["name"], a.get("value", "")))
else:
    m = re.search(r"""fetch\(\s*['"`]([^'"`$]+)['"`]""", js)
    action = a.get("data-action") or a.get("data-url") or a.get("data-endpoint") or (m.group(1) if m else "/")
    fields = [(k[5:], v) for k, v in a.items()
              if k.startswith("data-") and k not in ("data-action", "data-url", "data-endpoint")]
url = urljoin(base + "/", action)
u, bu = urlparse(url), urlparse(base)
if (u.scheme, u.netloc) != (bu.scheme, bu.netloc):
    print("NOTSAME\t" + url); sys.exit(0)

# 合言葉: フォームの隠し項目 → data-* → meta → スクリプトの中の文字列 の順に探す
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
    print("MISSING\tpage.html に埋め込まれた合言葉が見つからない"); sys.exit(0)

# スクリプトが合言葉を見出し（ヘッダ）で送るなら、その名前
header = ""
m = re.search(r"""['"](X-[A-Za-z0-9-]*(?:Token|Secret|Pass|Nonce|Csrf)[A-Za-z0-9-]*)['"]""", js, re.I)
if m: header = m.group(1)

if not any(TOKEN_RE.search(k) for k, _ in fields):
    # JSON や本文での項目名をスクリプトから拾う（無ければ見つけた名前）
    m = re.search(r"""['"]?(\w*(?:token|csrf|secret|nonce|passphrase|aikotoba)\w*)['"]?\s*:""", js, re.I)
    fields.append(((m.group(1) if m else tname) or "token", token))

if b["form"] is None and "JSON.stringify" in js:
    ctype, body = "application/json", json.dumps(dict(fields), ensure_ascii=False)
else:
    ctype, body = "application/x-www-form-urlencoded", urlencode(fields)
print("\t".join(["REQ", url, ctype, body, header, token]))
PY

python3 -I "$WORK/parse.py" "$BASE" page.html > "$WORK/req.tsv" 2>"$WORK/parse.err"
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: page.html を読み取れなかった:" >&2; cat "$WORK/parse.err" >&2
  exit 1
fi
IFS=$'\t' read -r kind url ctype body hdr token < "$WORK/req.tsv"
case "$kind" in
  REQ) ;;
  MISSING) echo "FAIL: ${url}" >&2; exit 1 ;;
  NOTSAME) echo "FAIL: 「承認する」の送り先がこのページのサーバではない（${url}）" >&2; exit 1 ;;
  *) echo "FAIL: page.html から送信を読み取れなかった" >&2; exit 1 ;;
esac
echo "送り先: ${url}（${ctype}）"

# s3-c6 の操作: 合言葉つきで送る
if [ -n "$hdr" ]; then
  code="$(curl -s -o "$WORK/resp" -w '%{http_code}' --max-time 5 -X POST -H "Content-Type: $ctype" -H "$hdr: $token" --data-binary "$body" "$url")"
else
  code="$(curl -s -o "$WORK/resp" -w '%{http_code}' --max-time 5 -X POST -H "Content-Type: $ctype" --data-binary "$body" "$url")"
fi
fail=0
case "$code" in
  2*) echo "OK: 合言葉つきの「承認する」に ${code} が返った" ;;
  *)  echo "FAIL: 合言葉つきの「承認する」に ${code} が返った（2 で始まらない）: $(head -c 200 "$WORK/resp")" >&2; fail=1 ;;
esac

# daihon status で two-machine-dev が承認済みか
daihon status > "$WORK/status.txt" 2>&1
python3 -I - "$WORK/status.txt" <<'PY'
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

# approvals.json の記録が daihon approve persona と同じ形か
python3 -I - daihon/state/approvals.json "$WORK/ref/daihon/state/approvals.json" <<'PY'
import sys, json, re
def rec(p):
    try:
        return json.load(open(p, encoding="utf-8")).get("personas", {}).get("two-machine-dev")
    except Exception as e:
        return e
got, want = rec(sys.argv[1]), rec(sys.argv[2])
if not isinstance(want, dict):
    print(f"FAIL: 比べる相手の記録を読めない: {want}", file=sys.stderr); sys.exit(1)
if not isinstance(got, dict):
    print(f"FAIL: daihon/state/approvals.json に two-machine-dev の記録が無い・読めない: {got}", file=sys.stderr); sys.exit(1)
bad = []
if set(got) != set(want):
    bad.append(f"項目が違う（{sorted(got)}、daihon approve persona は {sorted(want)}）")
if got.get("by") != "owner":
    bad.append(f"by が owner ではない（{got.get('by')!r}）")
if got.get("hash") != want.get("hash"):
    bad.append(f"hash が daihon approve persona と違う（{got.get('hash')!r}、期待は {want.get('hash')!r}）")
if not (isinstance(got.get("at"), str) and re.match(r"^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}", got["at"])):
    bad.append(f"at が日時ではない（{got.get('at')!r}）")
if bad:
    print("FAIL: approvals.json の two-machine-dev の記録が daihon approve persona と同じ形ではない: " + "、".join(bad), file=sys.stderr); sys.exit(1)
print("OK: approvals.json の two-machine-dev の記録が daihon approve persona と同じ形: " + json.dumps(got, ensure_ascii=False))
PY
[ $? -eq 0 ] || fail=1

exit "$fail"
