#!/usr/bin/env bash
# daihon-check: view-jump-to-todo/s1-c1
# def-hash: sha256:f3e8523c4c9be60d809149703fb435d509a9a6fba02164f0378c4aaf5c8eda2c
# 見本 v2 の写しで daihon view --out view.html を実行し、done-notify の要件 r1 の
# 「あなた待ち」が、「あなたがやること」の done-notify の人の確認のカードのうち
# 一番上のものの id を指すリンクになっているかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"

for t in daihon git python3; do
  command -v "${t}" >/dev/null 2>&1 || { echo "必要な道具がありません: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本がありません: ~/Gekidan/Daihon/examples/v2"; exit 77; }

base="${HOME}/Gekidan/.tmp"
[ -d "${base}" ] || base="${TMPDIR:-/tmp}"
d="$(mktemp -d "${base}/kantoku-vjt-s1c1.XXXXXX")" || exit 1
trap 'rm -rf "${d}"' EXIT

w="${d}/try-jump"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base || exit 1

daihon view --out view.html >"${d}/view.log" 2>&1 </dev/null
code=$?
if [ "${code}" -ne 0 ]; then
  echo "daihon view --out の終了コードが 0 ではありません: ${code}"
  cat "${d}/view.log"
  exit 1
fi
[ -f view.html ] || { echo "view.html が書き出されていません"; exit 1; }

cat >"${d}/check.py" <<'PY'
import sys
from html.parser import HTMLParser

REQ = "コマンドが終わったら、成否と一緒に通知が出る"
WAIT = "あなた待ち"
VOID = {"area", "base", "br", "col", "embed", "hr", "img", "input", "link",
        "meta", "param", "source", "track", "wbr"}


class Node:
    def __init__(self, tag, attrs, parent):
        self.tag = tag
        self.attrs = dict(attrs)
        self.parent = parent
        self.children = []  # Node または str

    def classes(self):
        return (self.attrs.get("class") or "").split()

    def text(self):
        out = []
        for c in self.children:
            out.append(c if isinstance(c, str) else c.text())
        return "".join(out)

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
    """文書順に (文字列, 親の Node) を返す"""
    for c in node.children:
        if isinstance(c, str):
            yield c, node
        else:
            yield from text_items(c)


def link_of(node):
    """node 自身か祖先にある <a> を返す"""
    for n in [node] + list(node.ancestors()):
        if n.tag == "a":
            return n
    return None


with open(sys.argv[1], encoding="utf-8") as f:
    b = Builder()
    b.feed(f.read())
root = b.root
nodes = list(root.walk())

fails = []

# ページにある id の数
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
    print("「あなたがやること」の欄が見つかりません")
    sys.exit(1)

# 「あなたがやること」の中の done-notify の人の確認のカード（文書順）
def is_card(n):
    return "task" in n.classes()

def is_dn_manual(card):
    t = card.text()
    kind = " ".join(x.text() for x in card.walk()
                    if "task-kind" in x.classes())
    cid = " ".join(x.text() for x in card.walk() if "cid" in x.classes())
    if "daihon check done-notify " in t:
        return True
    return ("人の確認" in kind or "k-manual" in " ".join(
        " ".join(x.classes()) for x in card.walk())) and "done-notify" in cid

cards = [n for n in todo.walk() if is_card(n) and n is not todo]
# 入れ子のカードは外側だけを数える
cards = [c for c in cards if not any(is_card(a) for a in c.ancestors()
                                     if a is not todo and a in cards)]
dn_cards = [c for c in cards if is_dn_manual(c)]
if not dn_cards:
    print("「あなたがやること」に done-notify の人の確認のカードが見つかりません")
    sys.exit(1)
top = dn_cards[0]
top_title = " ".join(x.text() for x in top.walk()
                     if "task-title" in x.classes()).strip()

# done-notify の行（シナリオの詳細）の中の要件 r1 の「あなた待ち」
sc_nodes = []
for n in nodes:
    if "sc" in n.classes() and n.tag in ("details", "div", "section", "article", "li"):
        if any(x for x in n.walk() if "sc-sub" in x.classes() and "done-notify" in x.text()):
            sc_nodes.append(n)
if not sc_nodes:
    print("シナリオの一覧に done-notify の行が見つかりません")
    sys.exit(1)

found = 0
for sc in sc_nodes:
    items = [(s, p) for (s, p) in text_items(sc) if s.strip() == REQ]
    # 要件の文として出ているもの（req-text）を優先し、チェックの題名（check-title）は除く
    req_items = [(s, p) for (s, p) in items
                 if any("req-text" in x.classes() for x in [p] + list(p.ancestors()))]
    if not req_items:
        req_items = [(s, p) for (s, p) in items
                     if not any("check-title" in x.classes() for x in [p] + list(p.ancestors()))]
    for s, parent in req_items:
        # 要件の文から上にたどり、「あなた待ち」を含む一番近いまとまりを要件の行とみなす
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
        # 要件の文の位置を探し、そのあとで最初の「あなた待ち」を取る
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
        n_id = id_count.get(target, 0)
        if n_id != 1:
            fails.append("id %r を持つ要素がページに %d 個あります（1 個のはず）" % (target, n_id))
            continue
        el = next(x for x in nodes if x.attrs.get("id") == target)
        if not (el is top or top in list(el.ancestors())):
            where = "「あなたがやること」の外"
            for c in cards:
                if el is c or c in list(el.ancestors()):
                    where = "「あなたがやること」の別のカード（%s）" % " ".join(
                        x.text() for x in c.walk() if "task-title" in x.classes()).strip()
                    break
            fails.append("done-notify の要件 r1 の「あなた待ち」の行き先 #%s が、done-notify の人の確認のカードのうち一番上のもの（%s）ではなく、%sにあります"
                         % (target, top_title, where))
            continue
        print("done-notify の要件 r1 の「あなた待ち」は #%s を指し、一番上の done-notify の人の確認のカード（%s）に付いています"
              % (target, top_title))

if found == 0:
    fails.append("done-notify の行の中に要件 r1「%s」が見つかりません" % REQ)

# ページの中の「あなた待ち」のリンクはどれも、ページにある id を指している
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
