#!/usr/bin/env bash
# daihon-check: view-choices-undo/s2-c3
# def-hash: sha256:a3eab6bcfc8abb5f8afceed983c545e6a361297847ea91fdcd3b1b7105296208
# 見本 v2 の写しで done-notify の s1-c1 から記録を外し、s1-c1 を先行調査 notify-permission につないでから
# （real-check-once の s6-c4 と同じ準備）、daihon/state/ の下の shasum を控えて daihon view --serve を起動し、
# ページの合言葉つきで s1-c1 の「通った」と同じ送信を /record へ送り、応答の取り消しの印で取り消す。
# 確かめること: 2 つの送信にどちらも 2 で始まる番号が返る / 取り消し後 state/ の下の shasum がすべて控えと同じ /
# kill -INT から 5 秒以内にサーバが終わる。終了コード: 0 = 通った / 77 = 実行できない / それ以外 = 落ちた
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"

src="${HOME}/Gekidan/Daihon/examples/v2"
port=18789
base="http://127.0.0.1:${port}"

for t in daihon jq git curl perl python3 shasum; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本が無い: ~/Gekidan/Daihon/examples/v2"; exit 77; }
if curl -s --max-time 1 -o /dev/null "${base}/"; then
  echo "ポート ${port} がすでに使われている"; exit 77
fi

tbase="${HOME}/Gekidan/.tmp"
[ -d "${tbase}" ] || tbase="${TMPDIR:-/tmp}"
d="$(mktemp -d "${tbase}/kantoku-vcu-s2c3.XXXXXX")" || exit 77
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

# --- 準備（チェックの操作の前半と同じ。写す先だけ毎回新しい一時フォルダ） ---
w="${d}/try-choices-link"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid -c commit.gpgsign=false commit -qm base \
  || { echo "NG: 下準備（git）に失敗"; exit 1; }
jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json \
  && mv dn.json daihon/state/scenarios/done-notify.json || { echo "NG: 下準備（jq）に失敗"; exit 1; }
perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md \
  || { echo "NG: 下準備（perl）に失敗"; exit 1; }
grep -q -- '- spike: notify-permission' daihon/scenarios/done-notify.md \
  || { echo "NG: 下準備で spike の補助行を入れられなかった"; exit 1; }

# --- daihon/state/ の下のファイルの shasum を控える ---
state_sum() {
  (cd daihon/state && find . -type f | LC_ALL=C sort | while IFS= read -r f; do shasum -a 256 "${f}"; done)
}
state_sum > "${d}/state.before"

# --- サーバを起動する ---
daihon view --serve --port "${port}" >"${d}/serve.log" 2>&1 </dev/null &
spid=$!
up=0
for _ in $(seq 1 100); do
  if curl -s --max-time 1 -o /dev/null "${base}/"; then up=1; break; fi
  kill -0 "${spid}" 2>/dev/null || break
  sleep 0.1
done
if [ "${up}" -ne 1 ]; then
  echo "NG: daihon view --serve --port ${port} が待ち受けを始めなかった"; cat "${d}/serve.log"; exit 1
fi

curl -s --max-time 5 "${base}/" > "${d}/page.html"
[ -s "${d}/page.html" ] || { echo "NG: ページを取れなかった"; exit 1; }

# ページの done-notify の s1-c1 の「通った」のボタンが送るもの（data-* の全部と、body の data-token の合言葉）
cat > "${d}/parse.py" <<'PY'
import sys, re
from html.parser import HTMLParser
from urllib.parse import urlencode
html = open(sys.argv[1], encoding="utf-8", errors="replace").read()
def ds(name):
    return re.sub(r"-([a-z])", lambda m: m.group(1).upper(), name)
class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.body = {}; self.buttons = []; self.cur = None
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        if tag == "body":
            self.body = a
        elif tag == "button":
            self.cur = {"attrs": a, "text": ""}; self.buttons.append(self.cur)
    def handle_endtag(self, tag):
        if tag == "button": self.cur = None
    def handle_data(self, data):
        if self.cur is not None: self.cur["text"] += data
p = P(); p.feed(html)
token = p.body.get("data-token", "")
if not token:
    print("MISSING\t\t合言葉（body の data-token）がページに無い"); sys.exit(0)
for b in p.buttons:
    a = b["attrs"]
    if a.get("data-scenario") == "done-notify" and a.get("data-check") == "s1-c1" and "通った" in b["text"] and a.get("data-do"):
        fields = [(ds(k[5:]), v) for k, v in a.items() if k.startswith("data-")]
        fields.append(("token", token))
        print("REQ\t" + token + "\t" + urlencode(fields)); sys.exit(0)
print("MISSING\t\tdone-notify の s1-c1 の「通った」のボタンがページに無い")
PY
IFS=$'\t' read -r kind token body < <(python3 -I "${d}/parse.py" "${d}/page.html")
if [ "${kind}" != "REQ" ]; then
  echo "NG: ${body:-ページを読み取れなかった}"; exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }

# --- 「通った」と同じ送信 ---
code="$(curl -s --max-time 5 -o "${d}/resp1.json" -w '%{http_code}' -X POST \
  -H 'Content-Type: application/x-www-form-urlencoded' --data-binary "${body}" "${base}/record")"
echo "「通った」の応答: ${code} $(cat "${d}/resp1.json" 2>/dev/null)"
case "${code}" in
  2*) echo "OK: 「通った」の送信に ${code} が返った" ;;
  *) ng "「通った」の送信に ${code:-応答なし} が返った（2 で始まらない）" ;;
esac
undo="$(jq -r '.undo // empty' "${d}/resp1.json" 2>/dev/null)"
# 参考の表示（合否には使わない）: 「通った」の送信で変わった state/ の下のファイル
state_sum > "${d}/state.mid"
echo "「通った」で変わったファイル:"
diff "${d}/state.before" "${d}/state.mid" | awk '/^>/{print "  " $3}'
jq -c '.checks["s1-c1"] | {result: .result.state, foundation: .foundation.state}' daihon/state/scenarios/done-notify.json 2>/dev/null
jq -c '{result, by}' daihon/state/spikes/notify-permission.json 2>/dev/null

# --- 応答の取り消しの印で取り消す ---
if [ -z "${undo}" ]; then
  ng "「通った」の応答に取り消しの印（undo）が無い"
else
  code2="$(curl -s --max-time 5 -o "${d}/resp2.json" -w '%{http_code}' -X POST \
    --data-urlencode "do=undo" --data-urlencode "undo=${undo}" --data-urlencode "token=${token}" "${base}/record")"
  echo "取り消しの応答: ${code2} $(cat "${d}/resp2.json" 2>/dev/null)"
  case "${code2}" in
    2*) echo "OK: 取り消しの送信に ${code2} が返った" ;;
    *) ng "取り消しの送信に ${code2:-応答なし} が返った（2 で始まらない）" ;;
  esac
fi

# --- サーバに kill -INT を送り、5 秒以内に終わるかを見る ---
if ! kill -0 "${spid}" 2>/dev/null; then
  ng "kill -INT を送る前にサーバが終わっていた"; cat "${d}/serve.log"
else
  kill -INT "${spid}"
  ended=0
  for _ in $(seq 1 50); do
    if ! kill -0 "${spid}" 2>/dev/null; then ended=1; break; fi
    sleep 0.1
  done
  if [ "${ended}" -eq 1 ]; then
    wait "${spid}" 2>/dev/null
    spid=""
    echo "OK: kill -INT から 5 秒以内にサーバが終わった"
  else
    ng "kill -INT から 5 秒たってもサーバが終わらない"
  fi
fi

# --- 取り消したあと、state/ の下の shasum が控えたものとすべて同じか ---
state_sum > "${d}/state.after"
if cmp -s "${d}/state.before" "${d}/state.after"; then
  echo "OK: daihon/state/ の下のファイルの shasum が控えたものとすべて同じ"
else
  ng "daihon/state/ の下のファイルの shasum が控えたものと違う"
  diff "${d}/state.before" "${d}/state.after"
fi

[ "${fail}" -eq 0 ] || { echo "落ちた"; exit 1; }
echo "通った"
exit 0
