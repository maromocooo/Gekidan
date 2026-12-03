#!/usr/bin/env bash
# daihon-check: view-choices-undo/s1-c1
# def-hash: sha256:12d70174eb637038021b165d008a0367db43e756f1e39279e1dccb247e5b0974
# 見本 v2 の写しに、見本の発見を写して詰まりの知らせにしたものを置き、
# daihon view --serve のページの「あなたがやること」の判断のカードに
# 選択肢のボタン（選ぶとどうなるかの 1 行つき）が並ぶかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
port=18789
url="http://127.0.0.1:${port}/"

for t in daihon jq git curl python3; do
  command -v "${t}" >/dev/null 2>&1 || { echo "必要な道具がありません: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本がありません: ~/Gekidan/Daihon/examples/v2"; exit 77; }

# 始める前にポートが使われていたら、この環境では実行できない
if curl -s --max-time 1 -o /dev/null "${url}"; then
  echo "ポート ${port} がすでに使われています"
  exit 77
fi

base="${HOME}/Gekidan/.tmp"
[ -d "${base}" ] || base="${TMPDIR:-/tmp}"
d="$(mktemp -d "${base}/kantoku-vcu-s1c1.XXXXXX")"
pid=""
cleanup() {
  if [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null; then
    kill -KILL "${pid}" 2>/dev/null
    wait "${pid}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

w="${d}/try-choices"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
jq '.id = "f-20261202-session-handoff-9" | .kind = "stuck"' \
  daihon/state/findings/f-20261202-session-handoff-1.json \
  > daihon/state/findings/f-20261202-session-handoff-9.json || exit 1
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base || exit 1

daihon view --serve --port "${port}" >"${d}/serve.log" 2>&1 </dev/null &
pid=$!

# 待ち受けが始まるまで待つ（最大 10 秒）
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

curl -s --max-time 5 "${url}" > page.html
curl_rc=$?

# サーバに kill -INT を送り、5 秒以内に終わるかを見る
kill -INT "${pid}"
stopped=0
for _ in $(seq 1 50); do
  if ! kill -0 "${pid}" 2>/dev/null; then stopped=1; break; fi
  sleep 0.1
done
if [ "${stopped}" -eq 1 ]; then
  wait "${pid}" 2>/dev/null
  pid=""
fi

fail=0
if [ "${curl_rc}" -ne 0 ] || [ ! -s page.html ]; then
  echo "NG: ページを取れませんでした（curl の終了コード ${curl_rc}）"
  fail=1
fi
if [ "${stopped}" -ne 1 ]; then
  echo "NG: kill -INT のあと 5 秒以内にサーバが終わりませんでした"
  fail=1
else
  echo "OK: サーバは kill -INT のあと 5 秒以内に終わった"
fi

if [ -s page.html ]; then
  python3 -I - page.html <<'PY' || fail=1
import sys, re
from html.parser import HTMLParser

VOID = {"area","base","br","col","embed","hr","img","input","link","meta","param","source","track","wbr"}

class Node:
    def __init__(self, tag, attrs, parent):
        self.tag = tag
        self.attrs = dict(attrs)
        self.parent = parent
        self.children = []  # Node または str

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

def text(n, skip=None):
    out = []
    def rec(x):
        if skip is not None and x is skip:
            return
        if x.tag in ("script", "style"):
            return
        for c in x.children:
            if isinstance(c, str):
                out.append(c)
            else:
                rec(c)
    rec(n)
    return norm(" ".join(out))

def text_pieces(n):
    """要素の中の、ばらばらの文の断片（テキストノードごと）"""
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
    return n.attrs.get("class", "") .split()

html = open(sys.argv[1], encoding="utf-8", errors="replace").read()
p = P()
p.feed(html)
root = p.root

todo = [n for n in walk(root) if n.tag == "section" and "todo" in classes(n)]
if not todo:
    # section.todo が無い作りでも、「あなたがやること」の見出しを含む一番小さい section を探す
    todo = [n for n in walk(root) if n.tag == "section" and "あなたがやること" in text(n)]
if not todo:
    print("NG: ページに「あなたがやること」の欄がありません")
    sys.exit(1)
todo = todo[0]

# 判断のカード（あなたがやることの中の、判断の印のついた項目）
def is_decide_card(n):
    if n is todo:
        return False
    if "task" not in classes(n):
        return False
    return any("k-decide" in classes(x) for x in walk(n)) or "判断" in text(n)

cards = [n for n in walk(todo) if is_decide_card(n)]

def find_card(pred):
    for c in cards:
        if pred(c):
            return c
    return None

def own_hint(btn, label_piece):
    """ボタンに添えられた「選ぶとどうなるか」の 1 行を探す。
    ボタンの中のラベル以外の文、title 属性、またはボタンを包む要素の中のボタン以外の文。"""
    pieces = [x for x in text_pieces(btn) if x != label_piece]
    if pieces:
        return " ".join(pieces)
    t = norm(btn.attrs.get("title", "") or "")
    if t and t != label_piece:
        return t
    par = btn.parent
    if par is not None:
        sibs = [c for c in par.children if isinstance(c, Node) and c.tag == "button"]
        if len(sibs) == 1:
            rest = text(par, skip=btn)
            if rest:
                return rest
    return ""

def check_choice(card, cardname, desc, match):
    """card の中に match に合う文をラベルに持つボタンがあり、1 行の説明が添えられているか"""
    for b in walk(card):
        if b.tag != "button":
            continue
        for piece in text_pieces(b):
            if match(piece):
                hint = own_hint(b, piece)
                if hint:
                    print(f"OK: {cardname} に「{desc}」のボタン（{piece} / {hint}）")
                    return True
                print(f"NG: {cardname} の「{desc}」のボタンに、選ぶとどうなるかの 1 行がありません（{piece}）")
                return False
    print(f"NG: {cardname} に「{desc}」の選択肢のボタンがありません")
    return False

ok = True

stuck = find_card(lambda c: "f-20261202-session-handoff-9" in text(c) or
                  any("f-20261202-session-handoff-9" in " ".join(str(v) for v in x.attrs.values()) for x in walk(c)))
if stuck is None:
    print("NG: 判断に、詰まりの知らせ f-20261202-session-handoff-9 のカードがありません")
    ok = False
else:
    print("OK: 判断に、詰まりの知らせ f-20261202-session-handoff-9 のカードがある")
    name = "詰まりの知らせ f-20261202-session-handoff-9 のカード"
    ok &= check_choice(stuck, name, "要件 r2 の…（発見の案）", lambda s: s.startswith("要件 r2 の"))
    ok &= check_choice(stuck, name, "Sakka と相談する", lambda s: s.startswith("Sakka と相談する"))

spike = find_card(lambda c: ("notify-permission" in text(c) or
                             any("notify-permission" in " ".join(str(v) for v in x.attrs.values()) for x in walk(c)))
                  and "f-20261202-session-handoff-9" not in text(c))
if spike is None:
    print("NG: 判断に、先行調査 notify-permission のカードがありません")
    ok = False
else:
    if "条件つき可" in text(spike):
        print("OK: 判断に、先行調査 notify-permission（条件つき可）のカードがある")
    else:
        print("NG: 先行調査 notify-permission のカードに「条件つき可」が出ていません")
        ok = False
    name = "先行調査 notify-permission のカード"
    ok &= check_choice(spike, name, "通知の代わりに、端末のベルとウィンドウの題名の変更で知らせる",
                       lambda s: "通知の代わりに、端末のベルとウィンドウの題名の変更で知らせる" in s)
    ok &= check_choice(spike, name, "done-notify を見送る", lambda s: "done-notify を見送る" in s)
    ok &= check_choice(spike, name, "Sakka と相談する", lambda s: s.startswith("Sakka と相談する"))

sys.exit(0 if ok else 1)
PY
fi

if [ "${fail}" -ne 0 ]; then
  echo "落ちた"
  exit 1
fi
echo "通った"
exit 0
