#!/usr/bin/env bash
# daihon-check: browser-view/s3-c11
# def-hash: sha256:a58cc5cdbf27a5b601dd5c05408ab9753e07e09e722f4d5344f667fbb834b757
#
# s1-c1・s2-c1・s3-c1・s3-c2・s3-c3・s3-c6〜s3-c10 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git にコミットし、
# perl で台本を書き換えて `daihon check done-notify s2-c2 --fail` を記録し、`daihon view --serve --port 18787` を起動して
# curl で開き、1 行書き換え、POST / を送り、two-machine-dev の「承認する」、done-notify の s1-c1・s2-c2 の「通った」、
# s1-c1 の「落ちた」（理由「許可の確認が出なかった」）、s1-c1 の「作り直しを頼む」を合言葉つきで送り、
# 詰まりの発見 f-20261202-session-handoff-9 を置く）をしてから、s3-c11 の操作を踏む:
#   `git add -A && git commit -qm approved` のあと、daihon/personas/two-machine-dev.md の `## 環境` の下に
#   `- 外出先ではタブレットも使う` を足し、curl でページを取り直す（s3-c5 の断られる送信は状態を変えない前提なので省く）
# 確かめること:
#   - 足す前のページの「あなたがやること」には two-machine-dev の承認が無く、取り直したページには戻っている
#   - その承認のカードに、環境が変わったことと「読んで承認する」のボタンがある
#   - ページの中の <dialog> の two-machine-dev で、足した「外出先ではタブレットも使う」の行にだけ変更の印が付き、
#     ほかの行（ペルソナのファイルの見出しと中身の行）には印が無い。その <dialog> の中に「承認する」のボタンがある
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

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s3-c11.XXXXXX")" || exit 77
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

# 下ごしらえ（s3-c6〜s3-c9）。どれかが落ちたら残りの下ごしらえは飛ばすが、s3-c11 の操作と確かめは続けて様子を出す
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
  echo "FAIL: 下ごしらえ（s3-c6〜s3-c9）を踏めなかった。このあとの s3-c11 の確かめは参考として続ける" >&2
fi

# 下ごしらえ（s3-c10）: 見本の発見を写して id と kind を変えて置き、ページを取り直す
SRC=daihon/state/findings/f-20261202-session-handoff-1.json
DST=daihon/state/findings/f-20261202-session-handoff-9.json
if [ ! -f "$SRC" ]; then
  echo "FAIL: 見本の発見 $SRC が無い" >&2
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
  echo "FAIL: 下ごしらえ（s3-c10）: 発見を置いたあと curl でページを取り直せなかった" >&2
  exit 1
fi

# s3-c11 の操作: commit してから two-machine-dev の「## 環境」の下に 1 行足し、ページを取り直す
( git add -A && $G commit -qm approved )
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "FAIL: git add -A && git commit -qm approved の終了コードが ${rc}" >&2
  exit 1
fi
curl -s --max-time 5 "${BASE}/" > "${WORK}/before2.html"
if [ ! -s "${WORK}/before2.html" ]; then
  echo "FAIL: commit のあと curl でページを取れなかった" >&2
  exit 1
fi
PERSONA=daihon/personas/two-machine-dev.md
if ! grep -q '^## 環境' "${PERSONA}"; then
  echo "FAIL: ${PERSONA} に「## 環境」の見出しが無い" >&2
  exit 1
fi
perl -pi -e 's/^(## 環境\n)/$1- 外出先ではタブレットも使う\n/' "${PERSONA}" || { echo "FAIL: ペルソナに 1 行足せなかった" >&2; exit 1; }
if ! grep -q '^- 外出先ではタブレットも使う$' "${PERSONA}"; then
  echo "FAIL: ペルソナに 1 行足せなかった" >&2
  exit 1
fi
curl -s --max-time 5 "${BASE}/" > "${WORK}/after2.html"
if [ ! -s "${WORK}/after2.html" ]; then
  echo "FAIL: ペルソナを書き換えたあと curl でページを取り直せなかった" >&2
  exit 1
fi

# 取り直したページを確かめる
cat > "${WORK}/check.py" <<'CHECK_PY'
import sys, re
sys.path.insert(0, sys.argv[1])
from parse import load, Node

before_root, _ = load(sys.argv[2])
root, _ = load(sys.argv[3])
persona_file = sys.argv[4]
ADDED = "外出先ではタブレットも使う"
PID = "two-machine-dev"
PID_RE = re.compile(r"(?<![A-Za-z0-9-])" + re.escape(PID) + r"(?![A-Za-z0-9-])")

def norm(s):
    return re.sub(r"\s+", " ", s).strip()

def nodes_of(r):
    out = []
    def walk(n):
        for c in n.children:
            if isinstance(c, Node):
                out.append(c); walk(c)
    walk(r)
    return out

def innermost(pred, nodes):
    hits = [n for n in nodes if pred(n)]
    return [n for n in hits if not any(pred(c) for c in n.iter())]

def buttons_in(n):
    for b in n.iter():
        if b.tag == "button":
            yield norm(b.text())
        elif b.tag == "input" and b.attrs.get("type", "").lower() in ("submit", "button"):
            yield norm(b.attrs.get("value", ""))

fail = 0
def bad(msg):
    global fail
    print("FAIL: " + msg, file=sys.stderr); fail = 1

def todo_region(r):
    order = nodes_of(r)
    heads = innermost(lambda n: n.tag not in ("script", "style", "title", "dialog") and "あなたがやること" in n.text()
                      and not any(a.tag == "dialog" for a in n.ancestors()), order)
    if not heads:
        return None
    head = heads[0]
    sec = next((a for a in head.ancestors() if a.tag == "section"), None)
    if sec is not None:
        return [n for n in sec.iter() if n.tag != "dialog" and not any(a.tag == "dialog" for a in n.ancestors())]
    start = order.index(head)
    region = []
    for n in order[start:]:
        if n is not head and n.tag in ("h1", "h2") and head not in n.ancestors() and n not in head.ancestors():
            break
        if n.tag == "dialog" or any(a.tag == "dialog" for a in n.ancestors()):
            continue
        region.append(n)
    return region

def approval_card(r):
    # 「あなたがやること」の中で two-machine-dev を指す、承認の項目（カード）を探す
    region = todo_region(r)
    if region is None:
        return None, False
    rset = set(id(n) for n in region)
    def is_item(n):
        return PID_RE.search(n.text() + " " + n.attrtext()) is not None
    for it in innermost(is_item, region):
        cur = it
        while cur.parent is not None and id(cur.parent) in rset and "あなたがやること" not in cur.parent.text() \
                and not re.search(r"(sakka consult|(?<![A-Za-z0-9-])s\d+-c\d+(?![A-Za-z0-9-]))", cur.parent.text()):
            cur = cur.parent
        if "承認" in norm(cur.text()):
            return cur, True
    return None, True

# 1. 足す前は承認が無く、取り直したページには戻っている
bcard, bfound = approval_card(before_root)
if not bfound:
    bad("足す前のページに「あなたがやること」の欄が無い")
elif bcard is not None:
    bad("足す前（承認して commit した直後）のページの「あなたがやること」にすでに two-machine-dev の承認がある: " + norm(bcard.text())[:160])
else:
    print("OK: 足す前のページの「あなたがやること」には two-machine-dev の承認が無い")

card, found = approval_card(root)
if not found:
    bad("取り直したページに「あなたがやること」の欄が無い")
elif card is None:
    bad("取り直したページの「あなたがやること」に two-machine-dev の承認が戻っていない")
else:
    ct = norm(card.text())
    print("OK: 取り直したページの「あなたがやること」に two-machine-dev の承認が戻っている")
    if "環境" in ct and re.search(r"(変わ|変更|書き換わ)", ct):
        print("OK: 承認のカードに環境が変わったことが出ている")
    else:
        bad("承認のカードに環境が変わったことが出ていない: " + ct[:200])
    if any("読んで承認する" in t for t in buttons_in(card)):
        print("OK: 承認のカードに「読んで承認する」のボタンがある")
    else:
        bad("承認のカードに「読んで承認する」のボタンが無い: " + ct[:200])

# 2. ページの中の <dialog> の two-machine-dev
dlgs = [n for n in nodes_of(root) if n.tag == "dialog" and PID_RE.search(n.attrtext() + " " + n.text())]
if not dlgs:
    bad("取り直したページに two-machine-dev の <dialog> が無い")
    sys.exit(1)
dlg = dlgs[0]
print("OK: ページの中に two-machine-dev の <dialog> がある")

# ペルソナのファイルの行（見出しと中身）を、<dialog> の中の行の要素に対応づける
def md_plain(line):
    t = line.strip()
    t = re.sub(r"^#+\s*", "", t)
    t = re.sub(r"^[-*]\s+", "", t)
    t = re.sub(r"`([^`]*)`", r"\1", t)
    t = re.sub(r"\*\*([^*]*)\*\*", r"\1", t)
    t = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", t)
    return norm(t)

lines = []
src_lines = open(persona_file, encoding="utf-8").read().splitlines()
if src_lines and src_lines[0].strip() == "---":
    # 先頭の front matter（--- で挟んだ部分）はページに出す行ではないので外す
    end = next((i for i in range(1, len(src_lines)) if src_lines[i].strip() == "---"), 0)
    src_lines = src_lines[end + 1:]
for raw in src_lines:
    if not raw.strip() or raw.strip().startswith("<!--"):
        continue
    if raw.startswith("# "):
        continue  # ペルソナの名前（モーダルの題）
    p = md_plain(raw)
    if p:
        lines.append((p, raw.startswith("#")))

LINE_TAGS = ("li", "p", "h1", "h2", "h3", "h4", "h5", "h6", "dt", "dd", "td")
dnodes = [n for n in dlg.iter()]
MARK_WORD = re.compile(r"(変更|変わった|書き換わ|追加|更新|changed|modified|updated)", re.I)
MARK_ATTR = re.compile(r"(chg|change|diff|modified|updated|added|\bnew\b|\bmark)", re.I)

def line_elem(text, heading):
    def pred(n):
        if n.tag not in LINE_TAGS:
            return False
        if heading and not re.fullmatch(r"h[1-6]", n.tag) and n.tag not in ("dt",):
            # 見出しの行は、見出しの要素（無ければ summary など）で探す
            return False
        t = norm(n.text())
        return text in t
    hits = innermost(pred, dnodes)
    if hits:
        return hits[0]
    if heading:
        return None
    return None

def marked(el, text):
    rest = norm(el.text()).replace(text, "", 1)
    if MARK_WORD.search(rest):
        return True
    for n in [el] + list(el.iter()):
        if n.tag in ("mark", "ins"):
            return True
        for k, v in n.attrs.items():
            if k in ("class", "title", "aria-label") or k.startswith("data-"):
                if MARK_ATTR.search(v) or MARK_WORD.search(v):
                    return True
    return False

added_ok = None
others_marked, missing = [], []
for text, heading in lines:
    el = line_elem(text, heading)
    if el is None:
        if text == ADDED:
            added_ok = False
            bad("two-machine-dev の <dialog> に足した「" + ADDED + "」の行が無い")
        elif not heading:
            missing.append(text)
        continue
    m = marked(el, text)
    if text == ADDED:
        added_ok = m
        if m:
            print("OK: <dialog> の「" + ADDED + "」の行に変更の印が付いている")
        else:
            bad("<dialog> の「" + ADDED + "」の行に変更の印が付いていない: " + norm(el.text())[:120])
    elif m:
        others_marked.append(text)
if added_ok is None:
    bad("ペルソナのファイルに足した「" + ADDED + "」の行が見つからない")
if missing:
    print("NOTE: <dialog> に行の要素として見つからなかった行（印の確かめから外した）: " + " / ".join(missing), file=sys.stderr)
if others_marked:
    bad("<dialog> の、足した行のほかの行にも変更の印が付いている: " + " / ".join(others_marked))
else:
    print("OK: <dialog> の、足した行のほかの行（" + str(len(lines) - 1 - len(missing)) + " 行）には変更の印が無い")

if any(t == "承認する" or (("承認する" in t) and "読んで" not in t) for t in buttons_in(dlg)):
    print("OK: two-machine-dev の <dialog> の中に「承認する」のボタンがある")
else:
    bad("two-machine-dev の <dialog> の中に「承認する」のボタンが無い")
sys.exit(fail)
CHECK_PY
python3 -I "${WORK}/check.py" "${WORK}" "${WORK}/before2.html" "${WORK}/after2.html" "${PERSONA}" || fail=1

exit "${fail}"
