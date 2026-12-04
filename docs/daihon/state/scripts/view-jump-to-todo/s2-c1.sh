#!/usr/bin/env bash
# daihon-check: view-jump-to-todo/s2-c1
# def-hash: sha256:bc0cebdbdaf80f8caa93eea5686ffea0bddf62b4a7787dd7bddef7150b047150
# 見本 v2 の写しで daihon view --out view.html を実行し、一覧の done-notify の行の
# 「人の確認 n 件があなた待ち」が、「あなたがやること」の done-notify のカードのうち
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
d="$(mktemp -d "${base}/kantoku-vjt-s2c1.XXXXXX")" || exit 1
trap 'rm -rf "${d}"' EXIT

w="${d}/try-jump-row"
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
import re
import sys
from html.parser import HTMLParser

WAIT = "あなた待ち"
ROW_RE = re.compile(r"人の確認\s*\d+\s*件があなた待ち")
TARGET_SC = "done-notify"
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
    """文書順に (文字列, 親の Node) を返す"""
    for c in node.children:
        if isinstance(c, str):
            yield c, node
        else:
            yield from text_items(c)


def link_of(node, stop=None):
    """node 自身か祖先（stop の手前まで）にある <a> を返す"""
    for n in [node] + list(node.ancestors()):
        if n is stop:
            break
        if n.tag == "a":
            return n
    return None


with open(sys.argv[1], encoding="utf-8") as f:
    b = Builder()
    b.feed(f.read())
root = b.root
nodes = list(root.walk())

fails = []

# ページにある id（同じ id が複数あれば、ブラウザと同じく最初のものが行き先）
first_by_id = {}
for n in nodes:
    i = n.attrs.get("id")
    if i is not None and i not in first_by_id:
        first_by_id[i] = n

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


def is_card(n):
    return "task" in n.classes()


cards = [n for n in todo.walk() if is_card(n) and n is not todo]
cards = [c for c in cards if not any(is_card(a) for a in c.ancestors() if a in cards)]


def card_belongs(card, sc):
    """カードがシナリオ sc のものか（cid の先頭がシナリオ名か、daihon check sc のコマンドがある）"""
    for x in card.walk():
        if "cid" in x.classes():
            for part in re.split(r"[·・]", x.text()):
                if part.strip() == sc:
                    return True
    return ("daihon check %s " % sc) in card.text()


def card_title(card):
    return " ".join(x.text() for x in card.walk() if "task-title" in x.classes()).strip()


# 一覧の行（details.sc の summary）
rows = []
for n in nodes:
    if "sc" in n.classes() and n.tag in ("details", "div", "section", "article", "li"):
        summ = None
        for c in n.children:
            if isinstance(c, Node) and c.tag == "summary":
                summ = c
                break
        if summ is None:
            continue
        sub = next((x for x in summ.walk() if "sc-sub" in x.classes()), None)
        if sub is None:
            continue
        # シナリオ名: 優先度の印を除いた最初の「·」区切り
        txt = "".join(s for (s, p) in text_items(sub)
                      if not any("prio" in a.classes() for a in [p] + list(p.ancestors())
                                 if a is not sub.parent))
        sc = re.split(r"[·・]", txt)[0].strip()
        rows.append((sc, summ, sub))

if not any(sc == TARGET_SC for (sc, _, _) in rows):
    print("シナリオの一覧に %s の行が見つかりません" % TARGET_SC)
    sys.exit(1)


def wait_link(summ):
    """行の中の「人の確認 n 件があなた待ち」の、「あなた待ち」の文字を持つ Node と、それを包む <a>"""
    if not ROW_RE.search(summ.text()):
        return None, None
    for s, p in text_items(summ):
        if WAIT in s:
            return p, link_of(p, stop=summ.parent)
    return None, None


target_seen = False
for sc, summ, sub in rows:
    has_wait = ROW_RE.search(summ.text()) is not None
    mine = [c for c in cards if card_belongs(c, sc)]
    if sc == TARGET_SC:
        if not has_wait:
            continue
        target_seen = True
        if not mine:
            fails.append("「あなたがやること」に %s のカードが見つかりません" % sc)
            continue
        top = mine[0]
        p, a = wait_link(summ)
        if a is None:
            fails.append("一覧の %s の行の「人の確認 n 件があなた待ち」がリンクになっていません（<%s class=\"%s\">: %s）"
                         % (sc, p.tag, " ".join(p.classes()), " ".join(sub.text().split())))
            continue
        href = a.attrs.get("href") or ""
        if not href.startswith("#") or len(href) < 2:
            fails.append("一覧の %s の行のリンクがページの中の id を指していません: href=%r" % (sc, href))
            continue
        el = first_by_id.get(href[1:])
        if el is None:
            fails.append("一覧の %s の行のリンクの行き先 %s がページにありません" % (sc, href))
            continue
        if not (el is top or top in list(el.ancestors())):
            where = "「あなたがやること」の外"
            for c in cards:
                if el is c or c in list(el.ancestors()):
                    where = "「あなたがやること」の別のカード（%s）" % card_title(c)
                    break
            fails.append("一覧の %s の行のリンクの行き先 %s が、%s のカードのうち一番上のもの（%s）ではなく、%sにあります"
                         % (sc, href, sc, card_title(top), where))
            continue
        print("一覧の %s の行の「人の確認 n 件があなた待ち」は %s を指し、一番上の %s のカード（%s）に付いています"
              % (sc, href, sc, card_title(top)))
    elif has_wait and not mine:
        p, a = wait_link(summ)
        if a is not None:
            fails.append("「あなたがやること」にカードが無い %s の行の「人の確認 n 件があなた待ち」がリンクになっています: href=%r"
                         % (sc, a.attrs.get("href")))

if not target_seen:
    fails.append("一覧の %s の行に「人の確認 n 件があなた待ち」が見つかりません" % TARGET_SC)

# ページの中の「あなた待ち」のリンクはどれも、ページにある id を指している
n_links = 0
for n in nodes:
    if n.tag == "a" and WAIT in n.text():
        n_links += 1
        href = n.attrs.get("href") or ""
        if not href.startswith("#") or href[1:] not in first_by_id:
            fails.append("行き先の無い「あなた待ち」のリンクがあります: href=%r" % href)
print("「あなた待ち」のリンク: %d 個" % n_links)

if fails:
    for x in fails:
        print("落ちた: " + x)
    sys.exit(1)
print("通った")
PY

python3 -I "${d}/check.py" view.html
