#!/usr/bin/env bash
# daihon-check: view-choices-undo/s1-c3
# def-hash: sha256:192c2c71c14a4c68aca243dc5902db975807852bade1c67847dafda30e14b659
# 見本 v2 の写しに詰まりの知らせ f-20261202-session-handoff-9 を置き（s1-c1 と同じ準備）、
# daihon view --serve のページの先行調査 notify-permission のカードの「Sakka と相談する」を
# ページの合言葉つきで /record へ送って、from が human で notify-permission を指す発見が 1 件増え、
# notify-permission.json の shasum が変わらず、取り直したページの判断に notify-permission が出ず、
# daihon validate のエラーが 0 件かを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
port=18789
url="http://127.0.0.1:${port}/"
fid="f-20261202-session-handoff-9"
spike="notify-permission"
spike_json="daihon/state/spikes/${spike}.json"

for t in daihon jq git curl python3 shasum; do
  command -v "${t}" >/dev/null 2>&1 || { echo "必要な道具がありません: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本がありません: ~/Gekidan/Daihon/examples/v2"; exit 77; }

if curl -s --max-time 1 -o /dev/null "${url}"; then
  echo "ポート ${port} がすでに使われています"
  exit 77
fi

base="${HOME}/Gekidan/.tmp"
[ -d "${base}" ] || base="${TMPDIR:-/tmp}"
d="$(mktemp -d "${base}/kantoku-vcu-s1c3.XXXXXX")"
pid=""
cleanup() {
  if [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null; then
    kill -KILL "${pid}" 2>/dev/null
    wait "${pid}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

# --- s1-c1 と同じ準備 ---
w="${d}/try-choices"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
jq ".id = \"${fid}\" | .kind = \"stuck\"" \
  daihon/state/findings/f-20261202-session-handoff-1.json \
  > "daihon/state/findings/${fid}.json" || exit 1
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base || exit 1

daihon view --serve --port "${port}" >"${d}/serve.log" 2>&1 </dev/null &
pid=$!

up=0
for _ in $(seq 1 100); do
  if curl -s --max-time 1 -o /dev/null "${url}"; then up=1; break; fi
  kill -0 "${pid}" 2>/dev/null || break
  sleep 0.1
done
if [ "${up}" -ne 1 ]; then
  echo "サーバが待ち受けを始めませんでした"
  cat "${d}/serve.log"
  exit 1
fi

stop_server() {
  if [ -n "${pid}" ]; then
    kill -INT "${pid}" 2>/dev/null
    for _ in $(seq 1 50); do
      kill -0 "${pid}" 2>/dev/null || break
      sleep 0.1
    done
    if ! kill -0 "${pid}" 2>/dev/null; then
      wait "${pid}" 2>/dev/null
      pid=""
    fi
  fi
}

curl -s --max-time 5 "${url}" > page.html
if [ ! -s page.html ]; then
  echo "NG: ページを取れませんでした"
  stop_server
  exit 1
fi

# --- notify-permission.json の shasum と、発見の一覧を控える ---
if [ ! -f "${spike_json}" ]; then
  echo "NG: ${spike_json} がありません"
  stop_server
  exit 1
fi
sum_before="$(shasum -a 256 "${spike_json}" | awk '{print $1}')"
ls daihon/state/findings > "${d}/findings.before"

# --- ページから、先行調査のカードの「Sakka と相談する」の選択肢と合言葉を取り出す ---
cat > "${d}/page.py" <<'PY'
import sys, re, json
from html.parser import HTMLParser

VOID = {"area","base","br","col","embed","hr","img","input","link","meta","param","source","track","wbr"}

class Node:
    def __init__(self, tag, attrs, parent):
        self.tag = tag
        self.attrs = dict(attrs)
        self.parent = parent
        self.children = []

class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.root = Node("#root", [], None)
        self.cur = self.root
    def handle_starttag(self, tag, attrs):
        n = Node(tag, attrs, self.cur)
        self.cur.children.append(n)
        if tag not in VOID:
            self.cur = n
    def handle_startendtag(self, tag, attrs):
        self.cur.children.append(Node(tag, attrs, self.cur))
    def handle_endtag(self, tag):
        n = self.cur
        while n is not None and n.tag != tag:
            n = n.parent
        if n is not None and n.parent is not None:
            self.cur = n.parent
    def handle_data(self, data):
        self.cur.children.append(data)

def walk(n):
    yield n
    for c in n.children:
        if isinstance(c, Node):
            yield from walk(c)

def norm(s):
    return re.sub(r"\s+", " ", s).strip()

def text(n):
    out = []
    def rec(x):
        if x.tag in ("script", "style"):
            return
        for c in x.children:
            if isinstance(c, str):
                out.append(c)
            else:
                rec(c)
    rec(n)
    return norm(" ".join(out))

def classes(n):
    return (n.attrs.get("class") or "").split()

def load(path):
    p = P()
    p.feed(open(path, encoding="utf-8", errors="replace").read())
    return p.root

def todo_of(root):
    t = [n for n in walk(root) if n.tag == "section" and "todo" in classes(n)]
    if not t:
        t = [n for n in walk(root) if n.tag == "section" and "あなたがやること" in text(n)]
    return t[0] if t else None

def mentions(n, key):
    if key in text(n):
        return True
    return any(key in " ".join(str(v) for v in x.attrs.values()) for x in walk(n))

def is_decide(task):
    for x in walk(task):
        c = classes(x)
        if "task-kind" in c:
            return "k-decide" in c or text(x) == "判断"
    return False

def tasks(todo):
    return [n for n in walk(todo) if n is not todo and "task" in classes(n)]

def decide_cards(todo, key):
    return [n for n in tasks(todo) if is_decide(n) and mentions(n, key)]

def camel(k):
    return re.sub(r"-([a-z])", lambda m: m.group(1).upper(), k)

mode, path, key = sys.argv[1], sys.argv[2], sys.argv[3]
root = load(path)
todo = todo_of(root)

if mode == "pick":
    body = [n for n in walk(root) if n.tag == "body"]
    token = body[0].attrs.get("data-token") if body else None
    if not token:
        print("NG: ページに合言葉（body の data-token）が埋め込まれていません", file=sys.stderr)
        sys.exit(1)
    if todo is None:
        print("NG: ページに「あなたがやること」の欄がありません", file=sys.stderr)
        sys.exit(1)
    cards = decide_cards(todo, key)
    if not cards:
        print("NG: 判断に、先行調査 " + key + " のカードがありません", file=sys.stderr)
        sys.exit(1)
    for card in cards:
        for b in walk(card):
            if b.tag != "button":
                continue
            if "Sakka と相談する" not in text(b):
                continue
            params = {}
            for k, v in b.attrs.items():
                if k.startswith("data-"):
                    params[camel(k[5:])] = v if v is not None else ""
            if not params:
                print("NG: 「Sakka と相談する」のボタンに、送る中身（data-*）がありません", file=sys.stderr)
                sys.exit(1)
            params["token"] = token
            json.dump({"params": params}, sys.stdout, ensure_ascii=False)
            sys.exit(0)
    print("NG: 先行調査 " + key + " のカードに「Sakka と相談する」の選択肢のボタンがありません", file=sys.stderr)
    sys.exit(1)

if mode == "absent":
    if todo is None:
        print("OK: 取り直したページの判断に " + key + " は出ていない（判断の欄なし）")
        sys.exit(0)
    if decide_cards(todo, key):
        print("NG: 取り直したページの判断に、" + key + " がまだ出ています")
        sys.exit(1)
    print("OK: 取り直したページの判断に " + key + " は出ていない")
    sys.exit(0)
PY

fail=0
pick="$(python3 -I "${d}/page.py" pick page.html "${spike}")" || fail=1

code=""
if [ "${fail}" -eq 0 ]; then
  args=()
  while IFS= read -r kv; do
    args+=(--data-urlencode "${kv}")
  done < <(printf '%s' "${pick}" | jq -r '.params | to_entries[] | "\(.key)=\(.value)"')
  code="$(curl -s --max-time 5 -o "${d}/resp.json" -w '%{http_code}' -X POST "${args[@]}" "${url}record")"
  echo "応答: ${code} $(cat "${d}/resp.json" 2>/dev/null)"
  case "${code}" in
    2*) echo "OK: 2 で始まる番号が返った（${code}）" ;;
    *) echo "NG: 返った番号が 2 で始まりません（${code}）"; fail=1 ;;
  esac

  # ページを取り直す
  curl -s --max-time 5 "${url}" > page2.html
fi

# daihon validate を実行してから、サーバを止める
daihon validate > "${d}/validate.out" 2>&1
stop_server

if [ "${fail}" -eq 0 ]; then
  # 発見が 1 件増え、from が human で notify-permission を指すか
  ls daihon/state/findings > "${d}/findings.after"
  new="$(LC_ALL=C comm -13 <(LC_ALL=C sort "${d}/findings.before") <(LC_ALL=C sort "${d}/findings.after"))"
  gone="$(LC_ALL=C comm -23 <(LC_ALL=C sort "${d}/findings.before") <(LC_ALL=C sort "${d}/findings.after"))"
  n_new=0
  [ -n "${new}" ] && n_new="$(printf '%s\n' "${new}" | wc -l | tr -d ' ')"
  if [ "${n_new}" -ne 1 ] || [ -n "${gone}" ]; then
    echo "NG: daihon/state/findings/ の発見が 1 件増えていません（増えた ${n_new} 件、消えた: ${gone:-なし}）"
    fail=1
  else
    f="daihon/state/findings/${new}"
    echo "増えた発見: ${new}"
    if jq -e --arg s "${spike}" '
        (.from == "human") and ([.. | strings | select(. == $s)] | length > 0)
      ' "${f}" >/dev/null 2>&1; then
      echo "OK: 増えた発見は from が human で、${spike} を指す"
    else
      [ "$(jq -r '.from' "${f}" 2>/dev/null)" = "human" ] || echo "NG: 増えた発見の from が human ではありません"
      jq -e --arg s "${spike}" '[.. | strings | select(. == $s)] | length > 0' "${f}" >/dev/null 2>&1 \
        || echo "NG: 増えた発見が ${spike} を指していません"
      cat "${f}"
      fail=1
    fi
  fi

  # notify-permission.json の shasum が変わらないか
  sum_after="$(shasum -a 256 "${spike_json}" 2>/dev/null | awk '{print $1}')"
  if [ "${sum_before}" = "${sum_after}" ]; then
    echo "OK: ${spike_json} の shasum は変わらない"
  else
    echo "NG: ${spike_json} の shasum が変わりました（${sum_before} → ${sum_after:-なし}）"
    fail=1
  fi

  # 取り直したページの判断に notify-permission が出ないか
  if [ ! -s page2.html ]; then
    echo "NG: ページを取り直せませんでした"
    fail=1
  else
    python3 -I "${d}/page.py" absent page2.html "${spike}" || fail=1
  fi

  # daihon validate のエラーが 0 件か
  if grep -Eq 'エラー 0 件' "${d}/validate.out"; then
    echo "OK: daihon validate のエラーは 0 件"
  else
    echo "NG: daihon validate のエラーが 0 件ではありません"
    cat "${d}/validate.out"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "落ちた"
  exit 1
fi
echo "通った"
exit 0
