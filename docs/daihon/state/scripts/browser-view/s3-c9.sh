#!/usr/bin/env bash
# daihon-check: browser-view/s3-c9
# def-hash: sha256:0e2999a6825c636a3621e0b2b8ea51f4a323d5e762a44b714909392b221708bc
#
# s1-c1・s2-c1・s3-c1・s3-c2・s3-c3・s3-c6・s3-c7・s3-c8 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えて `daihon check done-notify s2-c2 --fail` を記録し、`daihon view --serve --port 18787` を起動して
# curl で開き、1 行書き換え、POST / を送り、two-machine-dev の「承認する」と done-notify の s1-c1・s2-c2 の「通った」、
# s1-c1 の「落ちた」（理由「許可の確認が出なかった」）を合言葉つきで送る）をしてから、s3-c9 の操作を踏む:
#   中身（spec.md・personas/・scenarios.md・scenarios/・spikes/・triage.md）の shasum と daihon/state/findings/ の一覧を控え、
#   ページから done-notify の s1-c1 の「作り直しを頼む」の送信と合言葉を読み取って curl で送り、daihon validate を実行する
#   （s3-c5 の断られる送信は状態を変えない前提なので省く）
# 確かめること:
#   - daihon/state/findings/ に増えたファイルが 1 件だけで、それが done-notify と s1-c1 を指す発見である
#   - 控えた中身の shasum が 1 つも変わっていない
#   - daihon validate のエラーが 0 件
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c9.XXXXXX")" || exit 77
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

# 下ごしらえ（s3-c6）: two-machine-dev の「承認する」を合言葉つきで送る
send "下ごしらえ（s3-c6）: two-machine-dev の「承認する」" approve two-machine-dev || exit 1

# 下ごしらえ（s3-c7）: done-notify の s1-c1 と s2-c2 の「通った」を合言葉つきで送る
send "下ごしらえ（s3-c7）: done-notify の s1-c1 の「通った」" pass done-notify s1-c1 || exit 1
send "下ごしらえ（s3-c7）: done-notify の s2-c2 の「通った」" pass done-notify s2-c2 || exit 1

# 下ごしらえ（s3-c8）: done-notify の s1-c1 の「落ちた」を、理由をつけて合言葉つきで送る
send "下ごしらえ（s3-c8）: done-notify の s1-c1 の「落ちた」" fail done-notify s1-c1 '許可の確認が出なかった' || exit 1

# s3-c9 の操作: 中身の shasum と発見の一覧を控える
CONTENT="spec.md personas scenarios.md scenarios spikes triage.md"
snap_content() {
  ( cd daihon && for p in $CONTENT; do
      if [ -e "$p" ]; then find "$p" -type f -exec shasum {} +; else echo "(無い) $p"; fi
    done | sort )
}
snap_content > "$WORK/content-before.txt" || { echo "FAIL: 中身の shasum を控えられなかった" >&2; exit 1; }
( ls -1A daihon/state/findings 2>/dev/null | sort ) > "$WORK/findings-before.txt"

# done-notify の s1-c1 の「作り直しを頼む」を合言葉つきで送る
fail=0
send "done-notify の s1-c1 の「作り直しを頼む」" redo done-notify s1-c1 || fail=1

# daihon validate を実行する
daihon validate > "$WORK/validate.txt" 2>&1
vrc=$?

# 1) 発見が 1 件だけ増え、それが done-notify と s1-c1 を指す
( ls -1A daihon/state/findings 2>/dev/null | sort ) > "$WORK/findings-after.txt"
comm -13 "$WORK/findings-before.txt" "$WORK/findings-after.txt" > "$WORK/findings-new.txt"
nnew=$(grep -c . "$WORK/findings-new.txt")
if [ "$nnew" -ne 1 ]; then
  echo "FAIL: daihon/state/findings/ に増えた発見が 1 件ではなく ${nnew} 件: $(tr '\n' ' ' < "$WORK/findings-new.txt")" >&2
  fail=1
else
  python3 -I - "daihon/state/findings/$(cat "$WORK/findings-new.txt")" <<'FINDING_PY' || fail=1
import sys, json
path = sys.argv[1]
try:
    d = json.load(open(path, encoding="utf-8"))
except Exception as e:
    print(f"FAIL: 増えた発見 {path} を JSON として読めない: {e}", file=sys.stderr); sys.exit(1)
def strings(v):
    if isinstance(v, str): yield v
    elif isinstance(v, dict):
        for x in v.values(): yield from strings(x)
    elif isinstance(v, list):
        for x in v: yield from strings(x)
if isinstance(d, dict) and d.get("scenario") == "done-notify" and d.get("check") == "s1-c1":
    ok = True
else:
    vals = set(strings(d))
    ok = "done-notify" in vals and "s1-c1" in vals
if ok:
    print(f"OK: daihon/state/findings/ に done-notify の s1-c1 を指す発見が 1 件だけ増えた（{path.rsplit('/', 1)[-1]}）")
    sys.exit(0)
print(f"FAIL: 増えた発見が done-notify の s1-c1 を指していない: {json.dumps(d, ensure_ascii=False)[:300]}", file=sys.stderr)
sys.exit(1)
FINDING_PY
fi

# 2) 控えた中身の shasum が 1 つも変わっていない
snap_content > "$WORK/content-after.txt"
if diff "$WORK/content-before.txt" "$WORK/content-after.txt" > "$WORK/content-diff.txt"; then
  echo "OK: 中身（spec.md・personas/・scenarios.md・scenarios/・spikes/・triage.md）の shasum は 1 つも変わっていない"
else
  echo "FAIL: 中身の shasum が変わった:" >&2; cat "$WORK/content-diff.txt" >&2
  fail=1
fi

# 3) daihon validate のエラーが 0 件
nerr="$(sed -n 's/.*エラー \([0-9][0-9]*\) 件.*/\1/p' "$WORK/validate.txt" | tail -n 1)"
if [ -z "$nerr" ]; then
  echo "FAIL: daihon validate（終了コード ${vrc}）の出力にエラーの件数が無い:" >&2; cat "$WORK/validate.txt" >&2
  fail=1
elif [ "$nerr" -ne 0 ]; then
  echo "FAIL: daihon validate のエラーが ${nerr} 件:" >&2; cat "$WORK/validate.txt" >&2
  fail=1
else
  echo "OK: daihon validate のエラーが 0 件"
fi

exit "$fail"
