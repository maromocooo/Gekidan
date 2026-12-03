#!/usr/bin/env bash
# daihon-check: view-choices-undo/s2-c2
# def-hash: sha256:f251a1c4bdae8ff501792b335f0bd4ab5cb0396581cf117f28e76a131dc51906
# 見本 v2 の写しに詰まりの知らせ f-20261202-session-handoff-9 を置き（s1-c1 と同じ準備）、
# done-notify の s1-c1 の「落ちた」を合言葉つきで送ってから発見の一覧を控え、
# 「作り直しを頼む」と、詰まりの知らせの「Sakka と相談する」を送ってはその応答の印で取り消す。
# 送った直後に発見が 1 件増え、取り消すと一覧が控えたものに戻り、
# 取り直したページの判断に詰まりの知らせがまた出るかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
port=18789
url="http://127.0.0.1:${port}/"
rec="${url}record"
fid="f-20261202-session-handoff-9"

for t in daihon jq git curl python3; do
  command -v "${t}" >/dev/null 2>&1 || { echo "必要な道具がありません: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本がありません: ~/Gekidan/Daihon/examples/v2"; exit 77; }

if curl -s --max-time 1 -o /dev/null "${url}"; then
  echo "ポート ${port} がすでに使われています"
  exit 77
fi

base="${HOME}/Gekidan/.tmp"
[ -d "${base}" ] || base="${TMPDIR:-/tmp}"
d="$(mktemp -d "${base}/kantoku-vcu-s2c2.XXXXXX")"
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

curl -s --max-time 5 "${url}" > "${d}/page.html"
token="$(python3 -I -c '
import re, sys
s = open(sys.argv[1], encoding="utf-8", errors="replace").read()
m = re.search(r"<body\b[^>]*\bdata-token=\"([^\"]+)\"", s)
print(m.group(1) if m else "")
' "${d}/page.html")"
if [ -z "${token}" ]; then
  echo "NG: ページに合言葉（body の data-token）が埋め込まれていません"
  stop_server
  exit 1
fi

post() {
  # post <出力先> <フォームの項目>... → 応答の番号を出す
  local out="$1"; shift
  local args=()
  local kv
  for kv in "$@"; do args+=(--data-urlencode "${kv}"); done
  curl -s --max-time 5 -o "${out}" -w '%{http_code}' -X POST "${args[@]}" "${rec}"
}

findings="daihon/state/findings"
list() { ls -1 "${findings}" 2>/dev/null | LC_ALL=C sort; }

fail=0

# --- done-notify の s1-c1 の「落ちた」 ---
code="$(post "${d}/fail.json" "token=${token}" "do=fail" "scenario=done-notify" "check=s1-c1" "reason=許可の確認が出なかった")"
echo "「落ちた」の応答: ${code} $(cat "${d}/fail.json" 2>/dev/null)"
if [ "${code}" = "403" ] && grep -q 'エージェント\|DAIHON_AGENT' "${d}/fail.json" 2>/dev/null; then
  echo "エージェントの目印のある環境なので、ページからの記録を確かめられません"
  stop_server
  exit 77
fi

# --- 発見のファイルの一覧を控える ---
list > "${d}/before.txt"
n_before="$(wc -l < "${d}/before.txt" | tr -d ' ')"
echo "控えた発見の一覧（${n_before} 件）:"
sed 's/^/  /' "${d}/before.txt"

# send_and_undo <名前> <フォームの項目>...
send_and_undo() {
  local name="$1"; shift
  local code n_now undo
  code="$(post "${d}/send.json" "token=${token}" "$@")"
  echo "「${name}」の応答: ${code} $(cat "${d}/send.json" 2>/dev/null)"
  list > "${d}/now.txt"
  n_now="$(wc -l < "${d}/now.txt" | tr -d ' ')"
  if [ "${n_now}" -eq $((n_before + 1)) ]; then
    echo "OK: 「${name}」を送った直後に発見が 1 件増えた（$(LC_ALL=C comm -13 "${d}/before.txt" "${d}/now.txt" | tr '\n' ' ')）"
  else
    echo "NG: 「${name}」を送った直後の発見が ${n_before} 件 → ${n_now} 件で、1 件増えていません"; fail=1
  fi
  undo="$(jq -r '.undo // empty | strings' "${d}/send.json" 2>/dev/null)"
  if [ -z "${undo}" ]; then
    echo "NG: 「${name}」の応答に取り消しの印（undo）がありません"; fail=1
    return
  fi
  code="$(post "${d}/undo.json" "token=${token}" "do=undo" "undo=${undo}")"
  echo "「${name}」の取り消しの応答: ${code} $(cat "${d}/undo.json" 2>/dev/null)"
  list > "${d}/now.txt"
  if cmp -s "${d}/before.txt" "${d}/now.txt"; then
    echo "OK: 「${name}」を取り消したあと、発見の一覧が控えたものと同じに戻った"
  else
    echo "NG: 「${name}」を取り消したあと、発見の一覧が控えたものと違います"
    diff "${d}/before.txt" "${d}/now.txt" | sed 's/^/  /'
    fail=1
  fi
}

send_and_undo "作り直しを頼む" "do=redo" "scenario=done-notify" "check=s1-c1"
send_and_undo "Sakka と相談する" "do=choose" "finding=${fid}" "pick=consult"

# --- ページを取り直す ---
curl -s --max-time 5 "${url}" > "${d}/page2.html"
stop_server

python3 -I - "${d}/page2.html" "${fid}" <<'PY' || fail=1
import re, sys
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
    return re.sub(r"\s+", " ", " ".join(out)).strip()

def classes(n):
    return (n.attrs.get("class") or "").split()

def mentions(n, fid):
    if fid in text(n):
        return True
    return any(fid in " ".join(str(v) for v in x.attrs.values()) for x in walk(n))

path, fid = sys.argv[1], sys.argv[2]
p = P()
p.feed(open(path, encoding="utf-8", errors="replace").read())
root = p.root
todo = [n for n in walk(root) if n.tag == "section" and "todo" in classes(n)]
if not todo:
    todo = [n for n in walk(root) if n.tag == "section" and "あなたがやること" in text(n)]
if not todo:
    print("NG: 取り直したページに「あなたがやること」の欄がありません")
    sys.exit(1)
cards = [n for n in walk(todo[0]) if n is not todo[0] and "task" in classes(n) and mentions(n, fid)]
if not cards:
    print("NG: 取り直したページの判断に、詰まりの知らせ " + fid + " が出ていません")
    sys.exit(1)
print("OK: 取り直したページの判断に、詰まりの知らせ " + fid + " がまた出ている")
PY

if [ "${fail}" -ne 0 ]; then
  echo "落ちた"
  exit 1
fi
echo "通った"
exit 0
