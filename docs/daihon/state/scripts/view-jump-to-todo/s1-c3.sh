#!/usr/bin/env bash
# daihon-check: view-jump-to-todo/s1-c3
# def-hash: sha256:164f31a7ee8d525b385ac4b5e94aa17a551ea8c3fc37e13b90f15f38ec5c4cd3
# 見本 v2 の写しで done-notify の s1-c1 から記録を外し、s1-c1 を先行調査 notify-permission に
# つないでから daihon view --out view.html を実行し、次を確かめる:
#  - 「あなたがやること」で done-notify の s1-c1 と先行調査 notify-permission が 1 枚のカードにまとまり、そのカードに id がある
#  - done-notify の要件 r1 の「あなた待ち」のリンクが、「あなたがやること」の done-notify のカードのうち一番上のものの id を指す
#  - 行き先の無い「あなた待ち」のリンクが無い
# 終了コード: 0 = 通った / 77 = 実行できない / それ以外 = 落ちた
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"

src="${HOME}/Gekidan/Daihon/examples/v2"

for t in daihon jq git perl python3; do
  command -v "${t}" >/dev/null 2>&1 || { echo "必要な道具がありません: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本がありません: ~/Gekidan/Daihon/examples/v2"; exit 77; }

base="${HOME}/Gekidan/.tmp"
[ -d "${base}" ] || base="${TMPDIR:-/tmp}"
d="$(mktemp -d "${base}/kantoku-vjt-s1c3.XXXXXX")" || exit 77
trap 'rm -rf "${d}"' EXIT

# --- 準備（チェックの操作と同じ。写す先だけ毎回新しい一時フォルダ） ---
w="${d}/try-jump-one"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid -c commit.gpgsign=false commit -qm base \
  || { echo "落ちた: 下準備（git）に失敗"; exit 1; }
jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json \
  && mv dn.json daihon/state/scenarios/done-notify.json || { echo "落ちた: 下準備（jq）に失敗"; exit 1; }
perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md \
  || { echo "落ちた: 下準備（perl）に失敗"; exit 1; }
grep -q -- '- spike: notify-permission' daihon/scenarios/done-notify.md \
  || { echo "落ちた: 下準備で spike の補助行を入れられなかった"; exit 1; }

daihon view --out view.html >"${d}/view.log" 2>&1 </dev/null
code=$?
if [ "${code}" -ne 0 ]; then
  echo "落ちた: daihon view --out の終了コードが 0 ではありません: ${code}"
  cat "${d}/view.log"
  exit 1
fi
[ -f view.html ] || { echo "落ちた: view.html が書き出されていません"; exit 1; }

cat >"${d}/check.py" <<'PY'
import sys
from html.parser import HTMLParser

REQ = "コマンドが終わったら、成否と一緒に通知が出る"
WAIT = "あなた待ち"
SPIKE = "notify-permission"
VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link",
        "meta", "param", "source", "track", "wbr"}


class Node:
    def __init__(self, tag, attrs, parent):
        self.tag = tag
        self.attrs = dict(attrs)
        self.parent = parent
        self.children = []

    def classes(self):
        return (self.attrs.get("class") or "").split()

    def text(self):
        return "".join(c if isinstance(c, str) else c.text() for c in self.children)

    def walk(self):
        yield self
        for c in self.children:
            if isinstance(c, Node):
                yield from c.walk()

    def ancestors(self):
        p = self.parent
        while p is not None:
            yield p
            p = p.parent


class Builder(HTMLParser):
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
        if tag in VOID:
            return
        n = self.cur
        while n is not None and n.tag != tag:
            n = n.parent
        if n is not None and n.parent is not None:
            self.cur = n.parent

    def handle_data(self, data):
        self.cur.children.append(data)


def text_items(node):
    for c in node.children:
        if isinstance(c, str):
            yield c, node
        else:
            yield from text_items(c)


def link_of(node):
    for n in [node] + list(node.ancestors()):
        if n.tag == "a":
            return n
    return None


with open(sys.argv[1], encoding="utf-8") as f:
    b = Builder()
    b.feed(f.read())
nodes = list(b.root.walk())
fails = []

id_count = {}
for n in nodes:
    i = n.attrs.get("id")
    if i is not None:
        id_count[i] = id_count.get(i, 0) + 1

# 「あなたがやること」の欄
todo = None
for n in nodes:
    if "todo" in n.classes() and "あなたがやること" in n.text():
        todo = n
        break
if todo is None:
    for n in nodes:
        if n.tag == "section" and "あなたがやること" in n.text():
            todo = n
            break
if todo is None:
    print("落ちた: 「あなたがやること」の欄が見つかりません")
    sys.exit(1)

def is_card(n):
    return "task" in n.classes()

cards = [n for n in todo.walk() if is_card(n) and n is not todo]
cards = [c for c in cards if not any(is_card(a) for a in c.ancestors() if a in cards)]

def cid_text(card):
    return " ".join(x.text() for x in card.walk() if "cid" in x.classes())

def title_of(card):
    return " ".join(x.text() for x in card.walk() if "task-title" in x.classes()).strip()

def is_dn(card):
    return "done-notify" in cid_text(card) or "daihon check done-notify " in card.text()

def is_s1c1(card):
    t = card.text()
    c = cid_text(card)
    return ("done-notify" in c and "s1-c1" in c) or "daihon check done-notify s1-c1 " in t

# 1) s1-c1 と先行調査 notify-permission が 1 枚のカードにまとまっている
s1_cards = [c for c in cards if is_s1c1(c)]
sp_cards = [c for c in cards if SPIKE in c.text()]
merged = None
if len(s1_cards) != 1:
    fails.append("「あなたがやること」で done-notify の s1-c1 のカードが %d 枚あります（1 枚のはず）" % len(s1_cards))
elif SPIKE not in s1_cards[0].text() or "先行調査" not in s1_cards[0].text():
    fails.append("done-notify の s1-c1 のカードに先行調査 %s がまとまっていません" % SPIKE)
elif any(c is not s1_cards[0] for c in sp_cards):
    fails.append("先行調査 %s が s1-c1 のカードとは別のカードにも出ています（%d 枚）" % (SPIKE, len(sp_cards)))
else:
    merged = s1_cards[0]
    print("done-notify の s1-c1 と先行調査 %s は 1 枚のカード（%s）にまとまっています" % (SPIKE, title_of(merged)))

# 2) そのカードにも id がある
if merged is not None:
    mid = merged.attrs.get("id")
    if not mid:
        fails.append("まとめたカード（%s）に id がありません" % title_of(merged))
    else:
        print("まとめたカードの id: %s" % mid)

# 3) r1 の「あなた待ち」のリンクが done-notify のカードのうち一番上のものの id を指す
dn_cards = [c for c in cards if is_dn(c)]
if not dn_cards:
    print("落ちた: 「あなたがやること」に done-notify のカードが見つかりません")
    sys.exit(1)
top = dn_cards[0]
top_id = top.attrs.get("id")

sc_nodes = [n for n in nodes
            if "sc" in n.classes()
            and any("sc-sub" in x.classes() and "done-notify" in x.text() for x in n.walk())]
if not sc_nodes:
    print("落ちた: シナリオの一覧に done-notify の行が見つかりません")
    sys.exit(1)

found = 0
for sc in sc_nodes:
    items = [(s, p) for (s, p) in text_items(sc) if s.strip() == REQ]
    req_items = [(s, p) for (s, p) in items
                 if any("req-text" in x.classes() for x in [p] + list(p.ancestors()))]
    if not req_items:
        req_items = [(s, p) for (s, p) in items
                     if not any("check-title" in x.classes() for x in [p] + list(p.ancestors()))]
    for s, parent in req_items:
        row = None
        for a in [parent] + list(parent.ancestors()):
            if a is sc.parent:
                break
            if WAIT in a.text():
                row = a
                break
        if row is None:
            fails.append("done-notify の要件 r1 の行に「あなた待ち」が見つかりません")
            continue
        row_items = list(text_items(row))
        pos = None
        for k, (s2, p2) in enumerate(row_items):
            if p2 is parent and s2 is s:
                pos = k
                break
        cand = [(s2, p2) for k, (s2, p2) in enumerate(row_items)
                if WAIT in s2 and (pos is None or k > pos)]
        if not cand:
            cand = [(s2, p2) for (s2, p2) in row_items if WAIT in s2]
        s2, p2 = cand[0]
        found += 1
        a = link_of(p2)
        if a is None:
            fails.append("done-notify の要件 r1 の「あなた待ち」がリンクになっていません（<%s class=\"%s\">）"
                         % (p2.tag, " ".join(p2.classes())))
            continue
        href = a.attrs.get("href") or ""
        if not href.startswith("#") or len(href) < 2:
            fails.append("done-notify の要件 r1 の「あなた待ち」のリンクがページの中の id を指していません: href=%r" % href)
            continue
        target = href[1:]
        if not top_id:
            fails.append("一番上の done-notify のカード（%s）に id がありません" % title_of(top))
            continue
        if target != top_id:
            fails.append("done-notify の要件 r1 の「あなた待ち」は #%s を指していて、一番上の done-notify のカード（%s）の id %s ではありません"
                         % (target, title_of(top), top_id))
            continue
        print("done-notify の要件 r1 の「あなた待ち」は #%s を指し、一番上の done-notify のカード（%s）の id です"
              % (target, title_of(top)))

if found == 0:
    fails.append("done-notify の行の中に要件 r1「%s」が見つかりません" % REQ)

# 4) 行き先の無い「あなた待ち」のリンクが無い
n_links = 0
for n in nodes:
    if n.tag == "a" and WAIT in n.text():
        n_links += 1
        href = n.attrs.get("href") or ""
        if not href.startswith("#") or id_count.get(href[1:], 0) == 0:
            fails.append("行き先の無い「あなた待ち」のリンクがあります: href=%r" % href)
print("「あなた待ち」のリンク: %d 個" % n_links)

if fails:
    for x in fails:
        print("落ちた: " + x)
    sys.exit(1)
print("通った")
PY

python3 -I "${d}/check.py" view.html
