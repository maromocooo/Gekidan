#!/usr/bin/env bash
# daihon-check: view-jump-to-todo/s2-c2
# def-hash: sha256:d9e56d33c9253963f96826dd61de931412cc8f7010cb61209cb960ff3b98a125
# 見本 v2 の写しで done-notify の s1-c1 から記録を外し、s1-c1 を先行調査 notify-permission に
# つないでから daihon view --serve --port 18793 を起動し、curl で served.html を取ってサーバに kill -INT を送る。
#  - done-notify の s1-c1 と先行調査 notify-permission をまとめた 1 枚のカードに id がある
#  - 一覧の done-notify の行の「人の確認 n 件があなた待ち」が、「あなたがやること」の done-notify のカードのうち一番上のものの id を指すリンク
#  - 行き先の無い「あなた待ち」のリンクが無い
#  - サーバが kill -INT から 5 秒以内に終わる
# 終了コード: 0 = 通った / 77 = 実行できない / それ以外 = 落ちた
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"

src="${HOME}/Gekidan/Daihon/examples/v2"
port=18793

for t in daihon jq git perl python3 curl; do
  command -v "${t}" >/dev/null 2>&1 || { echo "必要な道具がありません: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本がありません: ~/Gekidan/Daihon/examples/v2"; exit 77; }
if curl -s --max-time 2 -o /dev/null "http://127.0.0.1:${port}/" 2>/dev/null; then
  echo "ポート ${port} をすでにほかのプロセスが使っています"
  exit 77
fi

base="${HOME}/Gekidan/.tmp"
[ -d "${base}" ] || base="${TMPDIR:-/tmp}"
d="$(mktemp -d "${base}/kantoku-vjt-s2c2.XXXXXX")" || exit 77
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

# --- 準備（チェックの操作と同じ。写す先だけ毎回新しい一時フォルダ） ---
w="${d}/try-jump-row-one"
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

# --- サーバを起動したままにする（出力は一時フォルダに取り、出力の口を握らせない） ---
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
  echo "落ちた: daihon view --serve --port ${port} が待ち受けを始めませんでした。サーバの出力:"
  cat "${d}/server.log"
  exit 1
fi

curl -s --max-time 5 "http://127.0.0.1:${port}/" > served.html
crc=$?

# サーバに kill -INT を送り、5 秒以内に終わるかを見る
kill -INT "${spid}" 2>/dev/null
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
fail=0
if [ "${gone}" -eq 1 ]; then
  wait "${spid}" 2>/dev/null
  spid=""
  echo "サーバは kill -INT から 5 秒以内に終わりました"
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
import re
import sys
from html.parser import HTMLParser

WAIT = "あなた待ち"
ROW_RE = re.compile(r"人の確認\s*\d+\s*件があなた待ち")
SC = "done-notify"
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


def link_of(node, stop=None):
    for n in [node] + list(node.ancestors()):
        if n is stop:
            break
        if n.tag == "a":
            return n
    return None


with open(sys.argv[1], encoding="utf-8") as f:
    b = Builder()
    b.feed(f.read())
nodes = list(b.root.walk())
fails = []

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


cards = [n for n in todo.walk() if is_card(n) and n is not todo]
cards = [c for c in cards if not any(is_card(a) for a in c.ancestors() if a in cards)]


def cid_text(card):
    return " ".join(x.text() for x in card.walk() if "cid" in x.classes())


def title_of(card):
    return " ".join(x.text() for x in card.walk() if "task-title" in x.classes()).strip()


def belongs(card, sc):
    for part in re.split(r"[·・\s]+", cid_text(card)):
        if part.strip() == sc:
            return True
    return ("daihon check %s " % sc) in card.text()


def is_s1c1(card):
    c = cid_text(card)
    return (SC in c and "s1-c1" in c) or ("daihon check %s s1-c1 " % SC) in card.text()


# 1) s1-c1 と先行調査 notify-permission をまとめた 1 枚のカードにも id がある
s1_cards = [c for c in cards if is_s1c1(c)]
merged = None
if len(s1_cards) != 1:
    fails.append("「あなたがやること」で %s の s1-c1 のカードが %d 枚あります（まとめた 1 枚のはず）" % (SC, len(s1_cards)))
elif SPIKE not in s1_cards[0].text():
    fails.append("%s の s1-c1 のカードに先行調査 %s がまとまっていません" % (SC, SPIKE))
else:
    merged = s1_cards[0]
    mid = merged.attrs.get("id")
    if not mid:
        fails.append("s1-c1 と先行調査 %s をまとめたカード（%s）に id がありません" % (SPIKE, title_of(merged)))
    else:
        print("s1-c1 と先行調査 %s をまとめたカード（%s）の id: %s" % (SPIKE, title_of(merged), mid))

# 2) 一覧の done-notify の行の「人の確認 n 件があなた待ち」が、done-notify の一番上のカードの id を指すリンク
mine = [c for c in cards if belongs(c, SC)]
if not mine:
    fails.append("「あなたがやること」に %s のカードが見つかりません" % SC)
top = mine[0] if mine else None

rows = []
for n in nodes:
    if "sc" in n.classes() and n.tag in ("details", "div", "section", "article", "li"):
        summ = next((c for c in n.children if isinstance(c, Node) and c.tag == "summary"), None)
        if summ is None:
            continue
        sub = next((x for x in summ.walk() if "sc-sub" in x.classes()), None)
        if sub is None:
            continue
        txt = "".join(s for (s, p) in text_items(sub)
                      if not any("prio" in a.classes() for a in [p] + list(p.ancestors())
                                 if a is not sub.parent))
        name = re.split(r"[·・]", txt)[0].strip()
        if name == SC:
            rows.append((summ, sub))

if not rows:
    fails.append("シナリオの一覧に %s の行が見つかりません" % SC)

seen = False
for summ, sub in rows:
    if not ROW_RE.search(summ.text()):
        continue
    seen = True
    p = None
    for s, par in text_items(summ):
        if WAIT in s:
            p = par
            break
    a = link_of(p, stop=summ.parent) if p is not None else None
    if a is None:
        fails.append("一覧の %s の行の「人の確認 n 件があなた待ち」がリンクになっていません（%s）"
                     % (SC, " ".join(sub.text().split())))
        continue
    href = a.attrs.get("href") or ""
    if not href.startswith("#") or len(href) < 2:
        fails.append("一覧の %s の行のリンクがページの中の id を指していません: href=%r" % (SC, href))
        continue
    el = first_by_id.get(href[1:])
    if el is None:
        fails.append("一覧の %s の行のリンクの行き先 %s がページにありません" % (SC, href))
        continue
    if top is None:
        continue
    if not (el is top or top in list(el.ancestors())):
        fails.append("一覧の %s の行のリンクの行き先 %s が、%s のカードのうち一番上のもの（%s）ではありません"
                     % (SC, href, SC, title_of(top)))
        continue
    print("一覧の %s の行の「人の確認 n 件があなた待ち」は %s を指し、一番上の %s のカード（%s）に付いています"
          % (SC, href, SC, title_of(top)))

if rows and not seen:
    fails.append("一覧の %s の行に「人の確認 n 件があなた待ち」が見つかりません" % SC)

# 3) 行き先の無い「あなた待ち」のリンクが無い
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
