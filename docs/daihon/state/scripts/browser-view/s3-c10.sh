#!/usr/bin/env bash
# daihon-check: browser-view/s3-c10
# def-hash: sha256:c50c8234d0995dc52113b0823c0b0830931789d43bdab507efb9341cce732f1e
#
# s1-c1・s2-c1・s3-c1・s3-c2・s3-c3・s3-c6〜s3-c9 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えて `daihon check done-notify s2-c2 --fail` を記録し、`daihon view --serve --port 18787` を起動して
# curl で開き、1 行書き換え、POST / を送り、two-machine-dev の「承認する」、done-notify の s1-c1・s2-c2 の「通った」、
# s1-c1 の「落ちた」（理由「許可の確認が出なかった」）、s1-c1 の「作り直しを頼む」を合言葉つきで送る）をしてから、s3-c10 の操作を踏む:
#   見本の発見 daihon/state/findings/f-20261202-session-handoff-1.json を写して id を f-20261202-session-handoff-9、
#   kind を stuck にしたものを f-20261202-session-handoff-9.json として置き、curl でページを取り直す
#   （s3-c5 の断られる送信は状態を変えない前提なので省く）
# 確かめること:
#   - 取り直したページの「あなたがやること」に、判断として詰まりの知らせ（f-20261202-session-handoff-9）の項目があり、
#     何が起きたか（閉じた「くわしく」の外）に発見の要約「仮想の 2 台では通ったが、実機の 2 台では引き継ぎの記録が届かない」が出て、
#     `sakka consult --finding f-20261202-session-handoff-9` の打ち方が、その項目の閉じた「くわしく」（open の無い <details>）の中にある
#   - 同じく判断として、先行調査 notify-permission の条件つき可の項目があり、
#     `sakka consult --spike notify-permission` の打ち方が、その項目の閉じた「くわしく」の中にある
#   - シナリオの一覧（最初に出る状態ごとの並び）で、session-handoff の行が、発見を置く前のページでは「作業中」に、
#     取り直したページでは「手が要る」に入っている（textutil で文字にしたページで見る）
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH:/usr/sbin:/usr/bin:/bin"
PORT=18787
BASE="http://127.0.0.1:$PORT"

for cmd in git daihon perl curl lsof python3 textutil; do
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c10.XXXXXX")" || exit 77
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
#   parse.py req   <base> <page> approve <persona>               → REQ<TAB>URL<TAB>Content-Type<TAB>本文<TAB>見出し名<TAB>合言葉 / MISSING<TAB>理由 / NOTSAME<TAB>URL
#   parse.py req   <base> <page> pass <scenario> <check>         → 同上
#   parse.py req   <base> <page> fail <scenario> <check> <理由>  → 同上（理由の欄に理由を入れる）
#   parse.py after <page>                                        → 取り直したページの確かめ（OK/FAIL を出し、落ちたら終了コード 1）
cat > "$WORK/parse.py" <<'PARSE_PY'
import sys, re, json, os, glob
from html.parser import HTMLParser
from urllib.parse import urljoin, urlencode, urlparse

VOID = {"area","base","br","col","embed","hr","img","input","link","meta","source","track","wbr"}
TOKEN_RE = re.compile(r"(token|csrf|secret|nonce|passphrase|aikotoba|合言葉)", re.I)
REASON_RE = re.compile(r"(reason|理由|note|comment|message|why)", re.I)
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

def clean_label(t):
    for ch in ("✓", "✗", "×", "✔", "✘"):
        t = t.replace(ch, "")
    return t.strip()

def find_button(root, kind, target, check):
    if kind == "approve":
        ids = persona_ids()
        for b, t in buttons(root):
            if "承認する" in t and first_scope_hit(b, ids, target):
                return b
        return None
    ids = scenario_ids()
    for b, t in buttons(root):
        lab = clean_label(t)
        ok = ("作り直しを頼む" in lab) if kind == "redo" else (lab == ("通った" if kind == "pass" else "落ちた"))
        if ok and first_check_hit(b, check) and first_scope_hit(b, ids, target):
            return b
    return None

def build_req(base, page, kind, target, check, reason=""):
    root, js = load(page)
    b = find_button(root, kind, target, check)
    label = {"approve": f"{target} の「承認する」", "pass": f"{target} の {check} の「通った」",
             "redo": f"{target} の {check} の「作り直しを頼む」"}.get(
        kind, f"{target} の {check} の「落ちた」")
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

    if kind == "fail":
        # 理由の欄: 名前が reason・理由などの項目 → フォームの文字の欄 → スクリプトの中のキー の順
        idx = next((i for i, (k, _) in enumerate(fields) if REASON_RE.search(k)), None)
        if idx is None and f is not None:
            for n in f.iter():
                if n.attrs.get("name") and (n.tag == "textarea" or (
                        n.tag == "input" and n.attrs.get("type", "text").lower() in ("text", "search", ""))):
                    idx = next((i for i, (k, _) in enumerate(fields) if k == n.attrs["name"]), None)
                    if idx is not None: break
        if idx is not None:
            fields[idx] = (fields[idx][0], reason)
        else:
            m = re.search(r"""['"]?(\w*(?:reason|note|comment|message)\w*)['"]?\s*:""", js, re.I)
            fields.append((m.group(1) if m else "reason", reason))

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

if sys.argv[1] == "req":
    base, page, kind, target = sys.argv[2:6]
    check = sys.argv[6] if len(sys.argv) > 6 else ""
    reason = sys.argv[7] if len(sys.argv) > 7 else ""
    print(build_req(base, page, kind, target, check, reason))
PARSE_PY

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

# 下ごしらえ（s3-c6〜s3-c9）。どれかが落ちたら残りの下ごしらえは飛ばすが、s3-c10 の操作と確かめは続けて様子を出す
fail=0
prep() {
  [ "$fail" -ne 0 ] && return 0
  send "$@" || fail=1
}
prep "下ごしらえ（s3-c6）: two-machine-dev の「承認する」" approve two-machine-dev
prep "下ごしらえ（s3-c7）: done-notify の s1-c1 の「通った」" pass done-notify s1-c1
prep "下ごしらえ（s3-c7）: done-notify の s2-c2 の「通った」" pass done-notify s2-c2
prep "下ごしらえ（s3-c8）: done-notify の s1-c1 の「落ちた」" fail done-notify s1-c1 '許可の確認が出なかった'
prep "下ごしらえ（s3-c9）: done-notify の s1-c1 の「作り直しを頼む」" redo done-notify s1-c1
if [ "$fail" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s3-c6〜s3-c9）を踏めなかった。このあとの s3-c10 の確かめは参考として続ける" >&2
fi

# s3-c10 の操作: 見本の発見を写して id と kind を変えて置き、ページを取り直す
SRC=daihon/state/findings/f-20261202-session-handoff-1.json
DST=daihon/state/findings/f-20261202-session-handoff-9.json
if [ ! -f "$SRC" ]; then
  echo "FAIL: 見本の発見 $SRC が無い" >&2
  exit 1
fi
curl -s --max-time 5 "$BASE/" > "$WORK/before.html"
if [ ! -s "$WORK/before.html" ]; then
  echo "FAIL: 発見を置く前に curl でページを取れなかった" >&2
  exit 1
fi
python3 -I - "$SRC" "$DST" <<'COPY_PY' || { echo "FAIL: 発見を写せなかった" >&2; exit 1; }
import sys, json
src, dst = sys.argv[1], sys.argv[2]
d = json.load(open(src, encoding="utf-8"))
d["id"] = "f-20261202-session-handoff-9"
d["kind"] = "stuck"
with open(dst, "w", encoding="utf-8") as f:
    json.dump(d, f, ensure_ascii=False, indent=2)
    f.write("\n")
COPY_PY
curl -s --max-time 5 "$BASE/" > "$WORK/after.html"
if [ ! -s "$WORK/after.html" ]; then
  echo "FAIL: 発見を置いたあと curl でページを取り直せなかった" >&2
  exit 1
fi

# 取り直したページの「あなたがやること」を確かめる
cat > "$WORK/check.py" <<'CHECK_PY'
import sys, re
sys.path.insert(0, sys.argv[1])
from parse import load, Node

root, _ = load(sys.argv[2])

order = []
def walk(n):
    for c in n.children:
        if isinstance(c, Node):
            order.append(c); walk(c)
walk(root)
pos = {id(n): i for i, n in enumerate(order)}

def norm(s):
    return re.sub(r"\s+", " ", s).strip()

# 「あなたがやること」の見出し: その文字を含むいちばん内側の要素（script・style を除く）
heads = [n for n in order if n.tag not in ("script", "style", "title") and "あなたがやること" in n.text()
         and not any(isinstance(c, Node) and "あなたがやること" in c.text() for c in n.children)]
if not heads:
    print("FAIL: 取り直したページに「あなたがやること」の欄が無い", file=sys.stderr); sys.exit(1)
head = heads[0]

# 欄の範囲: 見出しを含む section があればその中。無ければ見出しから次の h1/h2 まで
sec = next((a for a in head.ancestors() if a.tag == "section"), None)
if sec is not None:
    region = set(id(n) for n in sec.iter())
else:
    region = set()
    for n in order[pos[id(head)]:]:
        if n is not head and n.tag in ("h1", "h2") and head not in n.ancestors() and n not in head.ancestors():
            break
        region.add(id(n))

CONSULT_RE = re.compile(r"sakka\s+consult\s+--[a-z-]+\s+[A-Za-z0-9._-]+")

def find_item(key):
    # key を含むいちばん内側の要素を欄の中から探し、ほかの相談の打ち方を含まない範囲まで広げたものを 1 項目とする
    hits = [n for n in order if id(n) in region and key in norm(n.text())
            and not any(isinstance(c, Node) and key in norm(c.text()) for c in n.children)]
    if not hits:
        return None, None
    inner = hits[0]
    item = inner
    while item.parent is not None and id(item.parent) in region and item.parent is not sec:
        p = item.parent
        others = {m for m in CONSULT_RE.findall(norm(p.text())) if m != key}
        if others or "あなたがやること" in p.text():
            break
        item = p
    return item, inner

def closed_kuwashiku(inner, item):
    # inner の祖先（item まで）に、open の無い <details> で <summary> に「くわしく」があるものがあるか
    for a in [inner] + list(inner.ancestors()):
        if a.tag == "details" and "open" not in a.attrs:
            summ = next((c for c in a.children if isinstance(c, Node) and c.tag == "summary"), None)
            if summ is not None and "くわしく" in summ.text():
                return True
        if a is item:
            break
    return False

def text_outside_details(n):
    out = []
    def w(x):
        for c in x.children:
            if isinstance(c, str): out.append(c)
            elif c.tag in ("script", "style"): continue
            elif c.tag == "details":
                # 閉じた details は summary だけが見える
                if "open" in c.attrs:
                    w(c)
                else:
                    for s in c.children:
                        if isinstance(s, Node) and s.tag == "summary": w(s)
            else: w(c)
    w(n)
    return norm("".join(out))

def judged(item):
    if "判断" in item.text():
        return True
    # 項目の外に「判断」の小見出しがあり、それが項目より前にある
    start = pos[id(item)]
    for n in order[:start]:
        if id(n) in region and n.tag not in ("script", "style") and norm(n.text()).startswith("判断") and len(norm(n.text())) < 20:
            return True
    return False

fail = 0
def bad(msg):
    global fail
    print("FAIL: " + msg, file=sys.stderr); fail = 1

def check(name, cmd, must_visible, must_any):
    item, inner = find_item(cmd)
    if item is None:
        bad(f"「あなたがやること」に {name} の打ち方 `{cmd}` が無い"); return
    t = norm(item.text())
    if judged(item):
        print(f"OK: {name} が「あなたがやること」に判断として出ている")
    else:
        bad(f"{name} の項目が判断として出ていない: {t[:200]}")
    miss = [w for w in must_any if w not in t]
    if miss:
        bad(f"{name} の項目に {'・'.join(miss)} が無い: {t[:200]}")
    vis = text_outside_details(item)
    vmiss = [w for w in must_visible if w not in vis]
    if vmiss:
        bad(f"{name} の項目の見える所（閉じた「くわしく」の外）に {'・'.join(vmiss)} が無い: {vis[:200]}")
    elif must_visible:
        print(f"OK: {name} の項目の何が起きたかに {'・'.join(must_visible)} が出ている")
    if closed_kuwashiku(inner, item):
        print(f"OK: {name} の `{cmd}` は閉じた「くわしく」の中にある")
    else:
        bad(f"{name} の `{cmd}` が閉じた「くわしく」（open の無い <details>、見出しに「くわしく」）の中に無い（<{inner.tag} class=\"{inner.attrs.get('class','')}\"> にそのまま出ている）")

check("詰まりの知らせ f-20261202-session-handoff-9", "sakka consult --finding f-20261202-session-handoff-9",
      ["仮想の 2 台では通ったが、実機の 2 台では引き継ぎの記録が届かない"], [])
check("先行調査 notify-permission の条件つき可", "sakka consult --spike notify-permission",
      [], ["条件つき可"])
sys.exit(fail)
CHECK_PY
python3 -I "$WORK/check.py" "$WORK" "$WORK/after.html" || fail=1

# シナリオの一覧（状態ごとの並び）で session-handoff がどの欄に入っているかを、文字にしたページで見る
cat > "$WORK/group.py" <<'GROUP_PY'
import sys, re
lines = [l.strip() for l in open(sys.argv[1], encoding="utf-8", errors="replace").read().splitlines()]
# 「シナリオ」の見出しのあとから「見送り」の見出しまでが一覧
try:
    start = next(i for i, l in enumerate(lines) if l == "シナリオ")
except StopIteration:
    print("NONE"); sys.exit(0)
GROUP = re.compile(r"^(手が要る|作業中|まだ|通った)\s*\d+")
ROW = re.compile(r"(?<![A-Za-z0-9-])P[0-3](?![A-Za-z0-9-]).*(?<![A-Za-z0-9-])session-handoff(?![A-Za-z0-9-])\s*·"
                 r"|(?<![A-Za-z0-9-])session-handoff(?![A-Za-z0-9-])\s*·.*(?<![A-Za-z0-9-])P[0-3](?![A-Za-z0-9-])")
cur, found = None, []
for l in lines[start + 1:]:
    if re.match(r"^見送り\s*\d+\s*本", l):
        break
    m = GROUP.match(l)
    if m:
        cur = m.group(1); continue
    if cur and ROW.search(l) and cur not in found:
        found.append(cur)
print(",".join(found) if found else "NONE")
GROUP_PY
group_of() {
  local html="$1" txt="$1.txt"
  textutil -convert txt -stdout "$html" > "$txt" 2>/dev/null || { echo "ERR"; return; }
  python3 -I "$WORK/group.py" "$txt"
}
g_before="$(group_of "$WORK/before.html")"
g_after="$(group_of "$WORK/after.html")"
if [ "$g_before" = "作業中" ]; then
  echo "OK: 発見を置く前のシナリオの一覧で session-handoff は「作業中」にある"
else
  echo "FAIL: 発見を置く前のシナリオの一覧で session-handoff が「作業中」でなく「${g_before}」にある" >&2
  fail=1
fi
if [ "$g_after" = "手が要る" ]; then
  echo "OK: 取り直したシナリオの一覧で session-handoff が「手が要る」に移っている"
else
  echo "FAIL: 取り直したシナリオの一覧で session-handoff が「手が要る」でなく「${g_after}」にある" >&2
  fail=1
fi

exit "$fail"
