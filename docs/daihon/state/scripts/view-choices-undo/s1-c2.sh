#!/usr/bin/env bash
# daihon-check: view-choices-undo/s1-c2
# def-hash: sha256:1b3481970ccaa0b8b59b8b70a89ccde3c72699d47aee1f397d22f0702657d3ba
# 見本 v2 の写しに詰まりの知らせ f-20261202-session-handoff-9 を置き、
# daihon view --serve のページの判断のカードから、発見の案の選択肢を
# ページの合言葉つきで /record へ送って、発見が 1 件増え、中身が変わらず、
# 取り直したページの判断にその詰まりの知らせが出ないかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
port=18789
url="http://127.0.0.1:${port}/"
fid="f-20261202-session-handoff-9"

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
d="$(mktemp -d "${base}/kantoku-vcu-s1c2.XXXXXX")"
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

# --- 中身の shasum を控える ---
content_sum() {
  (cd daihon && find spec.md personas scenarios.md scenarios spikes triage.md -type f 2>/dev/null \
    | LC_ALL=C sort | while IFS= read -r f; do shasum -a 256 "${f}"; done)
}
content_sum > "${d}/content.before"
ls daihon/state/findings > "${d}/findings.before"

# --- ページから、詰まりの知らせのカードの発見の案の選択肢と合言葉を取り出す ---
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

def pieces(n):
    out = []
    def rec(x):
        for c in x.children:
            if isinstance(c, str):
                if norm(c):
                    out.append(norm(c))
            else:
                rec(c)
    rec(n)
    return out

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

def mentions(n, fid):
    if fid in text(n):
        return True
    return any(fid in " ".join(str(v) for v in x.attrs.values()) for x in walk(n))

def stuck_cards(todo, fid):
    return [n for n in walk(todo) if n is not todo and "task" in classes(n) and mentions(n, fid)]

def camel(k):
    return re.sub(r"-([a-z])", lambda m: m.group(1).upper(), k)

mode, path, fid = sys.argv[1], sys.argv[2], sys.argv[3]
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
    cards = stuck_cards(todo, fid)
    if not cards:
        print("NG: 判断に、詰まりの知らせ " + fid + " のカードがありません", file=sys.stderr)
        sys.exit(1)
    for card in cards:
        for b in walk(card):
            if b.tag != "button":
                continue
            label = next((x for x in pieces(b) if x.startswith("要件 r2 の")), None)
            if label is None:
                continue
            params = {}
            for k, v in b.attrs.items():
                if k.startswith("data-"):
                    params[camel(k[5:])] = v if v is not None else ""
            if not params:
                print("NG: 発見の案の選択肢のボタンに、送る中身（data-*）がありません", file=sys.stderr)
                sys.exit(1)
            params["token"] = token
            json.dump({"label": label, "params": params}, sys.stdout, ensure_ascii=False)
            sys.exit(0)
    print("NG: 詰まりの知らせ " + fid + " のカードに、発見の案（「要件 r2 の」で始まる文）の選択肢のボタンがありません", file=sys.stderr)
    sys.exit(1)

if mode == "absent":
    if todo is None:
        # 判断の欄そのものが無ければ、詰まりの知らせも出ていない
        print("OK: 取り直したページの判断に " + fid + " の詰まりの知らせは出ていない（判断の欄なし）")
        sys.exit(0)
    if stuck_cards(todo, fid):
        print("NG: 取り直したページの判断に、詰まりの知らせ " + fid + " がまだ出ています")
        sys.exit(1)
    print("OK: 取り直したページの判断に " + fid + " の詰まりの知らせは出ていない")
    sys.exit(0)
PY

fail=0
pick="$(python3 -I "${d}/page.py" pick page.html "${fid}")" || fail=1

code=""
if [ "${fail}" -eq 0 ]; then
  label="$(printf '%s' "${pick}" | jq -r '.label')"
  echo "選ぶ選択肢: ${label}"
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

stop_server

if [ "${fail}" -eq 0 ]; then
  # 発見が 1 件増え、from が human、選んだ選択肢の文を持ち、f-...-9 を指すか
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
    # 選択肢のラベルの末尾の省略記号は除いて、発見の文に含まれるかを見る
    want="$(printf '%s' "${label}" | sed -e 's/[…]*$//' -e 's/\.\.\.$//')"
    if jq -e --arg fid "${fid}" --arg want "${want}" '
        (.from == "human")
        and ([.. | strings | select(contains($want))] | length > 0)
        and ([.. | strings | select(. == $fid)] | length > 0)
      ' "${f}" >/dev/null 2>&1; then
      echo "OK: 増えた発見は from が human で、選んだ選択肢の文を持ち、${fid} を指す"
    else
      [ "$(jq -r '.from' "${f}" 2>/dev/null)" = "human" ] || echo "NG: 増えた発見の from が human ではありません"
      jq -e --arg want "${want}" '[.. | strings | select(contains($want))] | length > 0' "${f}" >/dev/null 2>&1 \
        || echo "NG: 増えた発見に、選んだ選択肢の文がありません"
      jq -e --arg fid "${fid}" '[.. | strings | select(. == $fid)] | length > 0' "${f}" >/dev/null 2>&1 \
        || echo "NG: 増えた発見が ${fid} を指していません"
      cat "${f}"
      fail=1
    fi
  fi

  # 中身の shasum が変わらないか
  content_sum > "${d}/content.after"
  if cmp -s "${d}/content.before" "${d}/content.after"; then
    echo "OK: 控えた中身の shasum は変わらない"
  else
    echo "NG: 中身の shasum が変わりました"
    diff "${d}/content.before" "${d}/content.after"
    fail=1
  fi

  # 取り直したページの判断に詰まりの知らせが出ないか
  if [ ! -s page2.html ]; then
    echo "NG: ページを取り直せませんでした"
    fail=1
  else
    python3 -I "${d}/page.py" absent page2.html "${fid}" || fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "落ちた"
  exit 1
fi
echo "通った"
exit 0
