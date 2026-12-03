#!/usr/bin/env bash
# daihon-check: browser-view/s3-c7
# def-hash: sha256:0396015ceeea61e43cbfd6d7fd96428a7968a3973989d7c6b130315c130f9658
#
# s1-c1・s2-c1・s3-c1・s3-c2・s3-c3・s3-c5・s3-c6 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えて `daihon check done-notify s2-c2 --fail` を記録し、`daihon view --serve --port 18787` を起動して
# curl で開き、1 行書き換え、POST / を送り、ページを取って、two-machine-dev の「承認する」を合言葉つきで送る）をしてから、
# s3-c7 の操作を踏む:
#   ページに埋め込まれた合言葉と、done-notify の s1-c1・s2-c2 の「通った」の送信（送り先・中身）を読み取り、合言葉つきで
#   curl で送り、ページを取り直す（s3-c5 の断られる送信は状態を変えない前提なので省く）
# 確かめること:
#   - daihon/state/scenarios/done-notify.json の s1-c1 と s2-c2 の結果が、どちらも by: human の passed
#   - 取り直したページで、done-notify の行が、畳まれた（open の無い <details> の）「通った 1」の中に入っている
#   - 取り直したページの「あなたがやること」に、two-machine-dev の承認と、done-notify の s1-c1・s2-c2 の項目が無い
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c7.XXXXXX")" || exit 77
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

# ページを読み、ボタンの送信を組み立てる。
#   parse.py req   <base> <page> approve <persona>        → REQ<TAB>URL<TAB>Content-Type<TAB>本文<TAB>見出し名<TAB>合言葉 / MISSING<TAB>理由 / NOTSAME<TAB>URL
#   parse.py req   <base> <page> pass <scenario> <check>  → 同上
#   parse.py after <page>                                 → 取り直したページの確かめ（OK/FAIL を出し、落ちたら終了コード 1）
cat > "$WORK/parse.py" <<'PY'
import sys, re, json, os, glob
from html.parser import HTMLParser
from urllib.parse import urljoin, urlencode, urlparse

VOID = {"area","base","br","col","embed","hr","img","input","link","meta","source","track","wbr"}
TOKEN_RE = re.compile(r"(token|csrf|secret|nonce|passphrase|aikotoba|合言葉)", re.I)
CHECK_RE = re.compile(r"(?<![A-Za-z0-9-])s\d+-c\d+(?![A-Za-z0-9-])")

class Node:
    def __init__(self, tag, attrs, parent):
        self.tag, self.attrs, self.parent, self.children = tag, attrs, parent, []
    def text(self):
        out = []
        def walk(n):
            for c in n.children:
                if isinstance(c, str): out.append(c)
                elif c.tag not in ("script", "style"): walk(c)
        walk(self)
        return "".join(out)
    def attrtext(self):
        return " ".join(self.attrs.values())
    def iter(self):
        for c in self.children:
            if isinstance(c, Node):
                yield c
                yield from c.iter()
    def ancestors(self):
        n = self.parent
        while n is not None:
            yield n; n = n.parent
    def classes(self):
        return self.attrs.get("class", "").split()

class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = Node("#root", {}, None); self.cur = self.root; self.scripts = []
    def handle_starttag(self, tag, attrs):
        n = Node(tag, {k: (v or "") for k, v in attrs}, self.cur)
        self.cur.children.append(n)
        if tag not in VOID: self.cur = n
    def handle_startendtag(self, tag, attrs):
        self.cur.children.append(Node(tag, {k: (v or "") for k, v in attrs}, self.cur))
    def handle_endtag(self, tag):
        n = self.cur
        while n is not None and n.tag != tag: n = n.parent
        if n is not None and n.parent is not None: self.cur = n.parent
    def handle_data(self, d):
        self.cur.children.append(d)
        if self.cur.tag == "script": self.scripts.append(d)

def load(path):
    p = P(); p.feed(open(path, encoding="utf-8", errors="replace").read())
    return p.root, "\n".join(p.scripts)

def persona_ids():
    return [os.path.splitext(os.path.basename(f))[0] for f in glob.glob("daihon/personas/*.md")]

def scenario_ids():
    ids = set(re.findall(r"^- `([a-z0-9][a-z0-9-]*)`", open("daihon/scenarios.md", encoding="utf-8").read(), re.M))
    ids |= {os.path.splitext(os.path.basename(f))[0] for f in glob.glob("daihon/scenarios/*.md")}
    return sorted(ids)

def mentions(s, ident):
    return re.search(r"(?<![A-Za-z0-9-])" + re.escape(ident) + r"(?![A-Za-z0-9-])", s) is not None

def form_of(b):
    if b.attrs.get("form"):
        return None
    for a in b.ancestors():
        if a.tag == "form": return a
    return None

def form_fields(f):
    fields = []
    if f is None: return fields
    for n in f.iter():
        if n.tag in ("input", "textarea", "select") and n.attrs.get("name"):
            if n.tag == "input" and n.attrs.get("type", "").lower() in ("submit", "button", "image"):
                continue
            fields.append((n.attrs["name"], n.attrs.get("value", "") if n.tag != "textarea" else n.text()))
    return fields

def buttons(root):
    for n in root.iter():
        if n.tag == "button":
            yield n, n.text().strip()
        elif n.tag == "input" and n.attrs.get("type", "").lower() in ("submit", "button"):
            yield n, n.attrs.get("value", "").strip()

def scopes(b):
    # 近い順の「範囲」: ボタン自身とフォームの属性・項目 → 祖先（属性と中の文字）
    f = form_of(b)
    first = b.attrtext()
    if f is not None:
        first += " " + f.attrtext() + " " + " ".join(v for _, v in form_fields(f))
    yield first
    for a in b.ancestors():
        yield a.attrtext() + " " + a.text()

def first_scope_hit(b, ids, target):
    for s in scopes(b):
        hit = [i for i in ids if mentions(s, i)]
        if hit:
            # いちばん近い範囲に出る ID にターゲットが含まれていれば良し（説明文に別の ID が出ることがある）
            return target in hit
    return False

def first_check_hit(b, check):
    for s in scopes(b):
        found = set(CHECK_RE.findall(s))
        if found:
            return check in found and len(found) == 1
    return False

def find_button(root, kind, target, check):
    if kind == "approve":
        ids = persona_ids()
        for b, t in buttons(root):
            if "承認する" in t and first_scope_hit(b, ids, target):
                return b
        return None
    ids = scenario_ids()
    for b, t in buttons(root):
        if t.replace("✓", "").strip() == "通った" and first_check_hit(b, check) and first_scope_hit(b, ids, target):
            return b
    return None

def build_req(base, page, kind, target, check):
    root, js = load(page)
    b = find_button(root, kind, target, check)
    label = f"{target} の「承認する」" if kind == "approve" else f"{target} の {check} の「通った」"
    if b is None:
        return "MISSING\tページに " + label + " のボタン（送信）が無い"
    a = b.attrs; f = form_of(b)
    if f is not None:
        action = a.get("formaction") or f.attrs.get("action") or "/"
        fields = form_fields(f)
        if a.get("name"): fields.append((a["name"], a.get("value", "")))
    else:
        m = re.search(r"""fetch\(\s*['"`]([^'"`$]+)['"`]""", js)
        action = a.get("data-action") or a.get("data-url") or a.get("data-endpoint") or (m.group(1) if m else "/")
        fields = [(k[5:], v) for k, v in a.items()
                  if k.startswith("data-") and k not in ("data-action", "data-url", "data-endpoint")]
    url = urljoin(base + "/", action)
    u, bu = urlparse(url), urlparse(base)
    if (u.scheme, u.netloc) != (bu.scheme, bu.netloc):
        return "NOTSAME\t" + url

    # 合言葉: フォームの隠し項目 → data-* → meta → スクリプトの中の文字列 の順に探す
    token, tname = "", ""
    for k, v in fields:
        if TOKEN_RE.search(k) and v:
            token, tname = v, k; break
    if not token:
        for n in root.iter():
            for k, v in n.attrs.items():
                if k.startswith("data-") and TOKEN_RE.search(k) and v:
                    token, tname = v, k[5:]; break
            if token: break
    if not token:
        for n in root.iter():
            if n.tag == "meta" and TOKEN_RE.search(n.attrs.get("name", "")) and n.attrs.get("content"):
                token, tname = n.attrs["content"], n.attrs["name"]; break
    if not token:
        m = re.search(r"""(\w*(?:token|csrf|secret|nonce|passphrase|aikotoba)\w*)['"]?\s*[:=]\s*['"`]([^'"`\s]{8,})['"`]""", js, re.I)
        if m: token, tname = m.group(2), m.group(1)
    if not token:
        return "MISSING\tページに埋め込まれた合言葉が見つからない"

    header = ""
    m = re.search(r"""['"](X-[A-Za-z0-9-]*(?:Token|Secret|Pass|Nonce|Csrf)[A-Za-z0-9-]*)['"]""", js, re.I)
    if m: header = m.group(1)
    if not any(TOKEN_RE.search(k) for k, _ in fields):
        m = re.search(r"""['"]?(\w*(?:token|csrf|secret|nonce|passphrase|aikotoba)\w*)['"]?\s*:""", js, re.I)
        fields.append(((m.group(1) if m else tname) or "token", token))
    if f is None and "JSON.stringify" in js:
        ctype, body = "application/json", json.dumps(dict(fields), ensure_ascii=False)
    else:
        ctype, body = "application/x-www-form-urlencoded", urlencode(fields)
    return "\t".join(["REQ", url, ctype, body, header, token])

def after(page):
    root, _ = load(page)
    fail = False
    # 1) done-notify の行が、畳まれた「通った 1」の中にあるか
    folded = False
    for n in root.iter():
        own = "".join(c for c in n.children if isinstance(c, str))
        if not mentions(own, "done-notify"): continue
        for a in n.ancestors():
            if a.tag != "details" or "open" in a.attrs: continue
            summ = next((c for c in a.children if isinstance(c, Node) and c.tag == "summary"), None)
            if summ is not None and re.search(r"通った\s*1(?!\d)", summ.text()) and n not in summ.iter() and n is not summ:
                folded = True; break
        if folded: break
    if folded:
        print("OK: 取り直したページで done-notify が畳まれた「通った 1」の中にある")
    else:
        print("FAIL: 取り直したページで done-notify が畳まれた（open の無い <details> の）「通った 1」の中に無い", file=sys.stderr)
        fail = True

    # 2) 「あなたがやること」から two-machine-dev の承認と done-notify の 2 件が消えているか
    head = None
    for n in root.iter():
        own = "".join(c for c in n.children if isinstance(c, str))
        if "あなたがやること" in own:
            head = n; break
    if head is None:
        print("FAIL: 取り直したページに「あなたがやること」の欄が無い", file=sys.stderr)
        return 1
    sec = next((a for a in head.ancestors() if a.tag == "section" or "todo" in a.classes()), None)
    if sec is None:
        sec = head.parent
    tasks = [n for n in sec.iter() if "task" in n.classes()] or [c for c in sec.children if isinstance(c, Node)]
    title = "長い作業が終わったら、デスクトップの通知で知る"
    left_appr, left_dn = [], []
    for t in tasks:
        s = " ".join(t.text().split()) + " " + t.attrtext()
        if mentions(s, "two-machine-dev") and "承認" in s:
            left_appr.append(s)
        if (mentions(s, "done-notify") or title in s) and (
                re.search(r"(?<![A-Za-z0-9-])(?:s1-c1|s2-c2)(?![A-Za-z0-9-])", s) or "通知を許可していない状態で" in s or "通知センターを開く" in s):
            left_dn.append(s)
    if left_appr:
        print("FAIL: 「あなたがやること」に two-machine-dev の承認が残っている: " + left_appr[0][:200], file=sys.stderr); fail = True
    else:
        print("OK: 「あなたがやること」に two-machine-dev の承認が無い")
    if left_dn:
        print(f"FAIL: 「あなたがやること」に done-notify の s1-c1・s2-c2 の項目が {len(left_dn)} 件残っている: " + left_dn[0][:200], file=sys.stderr); fail = True
    else:
        print("OK: 「あなたがやること」に done-notify の s1-c1・s2-c2 の項目が無い")
    return 1 if fail else 0

if sys.argv[1] == "req":
    base, page, kind, target = sys.argv[2:6]
    check = sys.argv[6] if len(sys.argv) > 6 else ""
    print(build_req(base, page, kind, target, check))
elif sys.argv[1] == "after":
    sys.exit(after(sys.argv[2]))
PY

# ページを取り、指定のボタンの送信を合言葉つきで送る。返る HTTP の番号が 2 で始まれば 0
send() {
  local what="$1"; shift
  curl -s --max-time 5 "$BASE/" > "$WORK/cur.html"
  if [ ! -s "$WORK/cur.html" ]; then
    echo "FAIL: ${what}の前に curl でページを取れなかった" >&2; return 1
  fi
  if ! python3 -I "$WORK/parse.py" req "$BASE" "$WORK/cur.html" "$@" > "$WORK/req.tsv" 2>"$WORK/parse.err"; then
    echo "FAIL: ページを読み取れなかった:" >&2; cat "$WORK/parse.err" >&2; return 1
  fi
  local kind url ctype body hdr token code
  IFS=$'\t' read -r kind url ctype body hdr token < "$WORK/req.tsv"
  case "$kind" in
    REQ) ;;
    MISSING) echo "FAIL: ${what}: ${url}" >&2; return 1 ;;
    NOTSAME) echo "FAIL: ${what}: 送り先がこのページのサーバではない（${url}）" >&2; return 1 ;;
    *) echo "FAIL: ${what}: ページから送信を読み取れなかった" >&2; return 1 ;;
  esac
  if [ -n "$hdr" ]; then
    code="$(curl -s -o "$WORK/resp" -w '%{http_code}' --max-time 5 -X POST -H "Content-Type: $ctype" -H "$hdr: $token" --data-binary "$body" "$url")"
  else
    code="$(curl -s -o "$WORK/resp" -w '%{http_code}' --max-time 5 -X POST -H "Content-Type: $ctype" --data-binary "$body" "$url")"
  fi
  case "$code" in
    2*) echo "OK: ${what}を合言葉つきで送り ${code} が返った（${url}）"; return 0 ;;
    *)  echo "FAIL: ${what}を合言葉つきで送ったら ${code} が返った: $(head -c 200 "$WORK/resp")" >&2; return 1 ;;
  esac
}

# 下ごしらえ（s3-c6）: two-machine-dev の「承認する」を合言葉つきで送る
send "下ごしらえ（s3-c6）: two-machine-dev の「承認する」" approve two-machine-dev || exit 1

# s3-c7 の操作: done-notify の s1-c1 と s2-c2 の「通った」を合言葉つきで送る
fail=0
send "done-notify の s1-c1 の「通った」" pass done-notify s1-c1 || fail=1
send "done-notify の s2-c2 の「通った」" pass done-notify s2-c2 || fail=1

# done-notify.json の 2 つが by: human の passed か
python3 -I - daihon/state/scenarios/done-notify.json <<'PY'
import sys, json
try:
    checks = json.load(open(sys.argv[1], encoding="utf-8")).get("checks", {})
except Exception as e:
    print(f"FAIL: done-notify.json を読めない: {e}", file=sys.stderr); sys.exit(1)
bad = 0
for cid in ("s1-c1", "s2-c2"):
    r = (checks.get(cid) or {}).get("result") or {}
    if r.get("state") == "passed" and r.get("by") == "human":
        print(f"OK: done-notify.json の {cid} が by: human の passed")
    else:
        print(f"FAIL: done-notify.json の {cid} の結果が by: human の passed ではない（state={r.get('state')!r}, by={r.get('by')!r}）", file=sys.stderr)
        bad = 1
sys.exit(bad)
PY
[ $? -eq 0 ] || fail=1

# ページを取り直して確かめる
curl -s --max-time 5 "$BASE/" > page2.html
if [ ! -s page2.html ]; then
  echo "FAIL: ページを取り直せなかった" >&2
  exit 1
fi
python3 -I "$WORK/parse.py" after page2.html || fail=1

exit "$fail"
