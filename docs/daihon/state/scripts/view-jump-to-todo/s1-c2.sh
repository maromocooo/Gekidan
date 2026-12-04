#!/usr/bin/env bash
# daihon-check: view-jump-to-todo/s1-c2
# def-hash: sha256:fd28b947f76f640fc3af6a4bef47a706723b70607e7e9f0394ac9ca5add01997
# s1-c1 の下ごしらえ（見本 v2 の写しを git にコミットして daihon view --out view.html）のあと、
# daihon view --serve --port 18791 を起動したまま curl で served.html を取り、サーバに kill -INT を送る。
# served.html でも done-notify の要件 r1 の「あなた待ち」が、「あなたがやること」の
# done-notify の人の確認のカードのうち一番上のものの id を指し、行き先の無い「あなた待ち」の
# リンクが無いこと、サーバが kill -INT から 5 秒以内に終わることを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"

src="${HOME}/Gekidan/Daihon/examples/v2"
port=18791

for t in daihon git python3 curl; do
  command -v "${t}" >/dev/null 2>&1 || { echo "必要な道具がありません: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本がありません: ~/Gekidan/Daihon/examples/v2"; exit 77; }
if curl -s --max-time 2 -o /dev/null "http://127.0.0.1:${port}/" 2>/dev/null; then
  echo "ポート ${port} をすでにほかのプロセスが使っています"
  exit 77
fi

base="${HOME}/Gekidan/.tmp"
[ -d "${base}" ] || base="${TMPDIR:-/tmp}"
d="$(mktemp -d "${base}/kantoku-vjt-s1c2.XXXXXX")" || exit 1
spid=""
cleanup() {
  if [ -n "${spid}" ] && kill -0 "${spid}" 2>/dev/null; then
    kill -KILL "${spid}" 2>/dev/null
    wait "${spid}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

w="${d}/try-jump"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid -c commit.gpgsign=false commit -qm base || exit 1

# 下ごしらえ（s1-c1）
daihon view --out view.html >"${d}/view.log" 2>&1 </dev/null || {
  echo "下ごしらえ（s1-c1 の daihon view --out view.html）が失敗しました"
  cat "${d}/view.log"
  exit 1
}

# s1-c2 の操作: サーバを起動したままにする（出力は一時フォルダに取り、出力の口を握らせない）
daihon view --serve --port "${port}" >"${d}/server.log" 2>&1 </dev/null &
spid=$!

# 待ち受けが始まるまで待つ（最大 10 秒）
up=0
for _ in $(seq 1 100); do
  kill -0 "${spid}" 2>/dev/null || break
  if curl -s --max-time 1 -o /dev/null "http://127.0.0.1:${port}/" 2>/dev/null; then
    up=1
    break
  fi
  sleep 0.1
done
if [ "${up}" -ne 1 ]; then
  echo "daihon view --serve --port ${port} が待ち受けを始めませんでした。サーバの出力:"
  cat "${d}/server.log"
  exit 1
fi

curl -s --max-time 5 "http://127.0.0.1:${port}/" > served.html
crc=$?

# サーバに kill -INT を送り、5 秒以内に終わるかを見る
kill -INT "${spid}" 2>/dev/null
t0="$(python3 -c 'import time; print(time.time())')"
gone=0
for _ in $(seq 1 50); do
  if ! kill -0 "${spid}" 2>/dev/null; then
    gone=1
    break
  fi
  sleep 0.1
done
if [ "${gone}" -ne 1 ] && ! kill -0 "${spid}" 2>/dev/null; then
  gone=1
fi
t1="$(python3 -c 'import time; print(time.time())')"
elapsed="$(python3 -c "print('%.2f' % (${t1} - ${t0}))")"
fail=0
if [ "${gone}" -eq 1 ]; then
  wait "${spid}" 2>/dev/null
  spid=""
  echo "サーバは kill -INT から約 ${elapsed} 秒で終わりました"
else
  echo "落ちた: サーバが kill -INT から 5 秒たっても終わりません"
  fail=1
fi

if [ "${crc}" -ne 0 ]; then
  echo "落ちた: curl の終了コードが 0 ではありません: ${crc}"
  cat "${d}/server.log"
  exit 1
fi
[ -s served.html ] || { echo "落ちた: served.html が空です"; exit 1; }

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
root = b.root
nodes = list(root.walk())

fails = []

# ページにある id（最初にその id を持つ要素が、リンクの行き先になる）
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
    print("落ちた: served.html に「あなたがやること」の欄が見つかりません")
    sys.exit(1)


def is_card(n):
    return "task" in n.classes()


def is_dn_manual(card):
    t = card.text()
    kind = " ".join(x.text() for x in card.walk() if "task-kind" in x.classes())
    cid = " ".join(x.text() for x in card.walk() if "cid" in x.classes())
    if "daihon check done-notify " in t:
        return True
    return ("人の確認" in kind or "k-manual" in " ".join(
        " ".join(x.classes()) for x in card.walk())) and "done-notify" in cid


cards = [n for n in todo.walk() if is_card(n) and n is not todo]
cards = [c for c in cards if not any(is_card(a) for a in c.ancestors()
                                     if a is not todo and a in cards)]
dn_cards = [c for c in cards if is_dn_manual(c)]
if not dn_cards:
    print("落ちた: 「あなたがやること」に done-notify の人の確認のカードが見つかりません")
    sys.exit(1)
top = dn_cards[0]
top_title = " ".join(x.text() for x in top.walk()
                     if "task-title" in x.classes()).strip()

# done-notify の行（シナリオの詳細）
sc_nodes = []
for n in nodes:
    if "sc" in n.classes() and n.tag in ("details", "div", "section", "article", "li"):
        if any(x for x in n.walk() if "sc-sub" in x.classes() and "done-notify" in x.text()):
            sc_nodes.append(n)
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
        el = first_by_id.get(target)
        if el is None:
            fails.append("done-notify の要件 r1 の「あなた待ち」の行き先 #%s を持つ要素がページにありません" % target)
            continue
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
        print("served.html: done-notify の要件 r1 の「あなた待ち」は #%s を指し、一番上の done-notify の人の確認のカード（%s）に付いています"
              % (target, top_title))

if found == 0:
    fails.append("done-notify の行の中に要件 r1「%s」が見つかりません" % REQ)

# 行き先の無い「あなた待ち」のリンクが無い
n_links = 0
for n in nodes:
    if n.tag == "a" and WAIT in n.text():
        n_links += 1
        href = n.attrs.get("href") or ""
        if not href.startswith("#") or href[1:] not in first_by_id:
            fails.append("行き先の無い「あなた待ち」のリンクがあります: href=%r" % href)
print("served.html の「あなた待ち」のリンク: %d 個" % n_links)

if fails:
    for x in fails:
        print("落ちた: " + x)
    sys.exit(1)
PY

python3 -I "${d}/check.py" served.html || fail=1

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "通った"
exit 0
