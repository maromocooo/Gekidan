#!/usr/bin/env bash
# daihon-check: real-check-once/s5-c1
# def-hash: sha256:a4954e2036a64cb3cf58d17dcb54290ab9d22ef0209261022ba50d46b415a309
# 見本 Daihon/examples/v2 の写しで daihon view --serve --port 18798 を起動し、ページを取って、
# 「判断」の notify-permission のカードに根拠を書く入力の欄と「可に上げる」のボタンがあるかを見る。
# そのボタンが送るのと同じ記録（ボタンの data-* と根拠と合言葉。ページのスクリプトと同じく /record へ）を、
# 根拠つきで合言葉なし / 違う合言葉、埋め込まれた合言葉つきで根拠を空にして curl -s -i で送り、
# 前の 2 つが 403、最後が 2 で始まらない番号で断られ、送る前後で daihon/state/ の下の shasum が変わらないことを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u
root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"
port=18798
base="http://127.0.0.1:${port}"
reason_text='2 つの端末アプリで許可したあと通知が出た'

for t in daihon git curl lsof python3 shasum; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done
[ -d "${root}/Daihon/examples/v2" ] || { echo "見本が無い: Daihon/examples/v2"; exit 77; }
if lsof -nP -iTCP:${port} -sTCP:LISTEN >/dev/null 2>&1; then
  echo "ポート ${port} をほかのプロセスが使っている"; exit 77
fi

d="$(mktemp -d)" || exit 77
spid=""
cleanup() {
  if [ -n "${spid}" ] && kill -0 "${spid}" 2>/dev/null; then
    kill -INT "${spid}" 2>/dev/null
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      kill -0 "${spid}" 2>/dev/null || break
      sleep 0.3
    done
    kill -KILL "${spid}" 2>/dev/null
    wait "${spid}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

w="${d}/try-realonce-spike"
cp -R "${root}/Daihon/examples/v2" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -qm base || exit 1

log="${d}/server.log"
daihon view --serve --port ${port} >"${log}" 2>&1 </dev/null &
spid=$!
up=0
for _ in $(seq 1 40); do
  kill -0 "${spid}" 2>/dev/null || break
  if lsof -nP -a -p "${spid}" -iTCP:${port} -sTCP:LISTEN >/dev/null 2>&1; then up=1; break; fi
  sleep 0.25
done
if [ "${up}" -ne 1 ]; then
  echo "NG: daihon view --serve --port ${port} が待ち受けを始めなかった"; cat "${log}"; exit 1
fi

curl -s --max-time 5 "${base}/" > page.html
[ -s page.html ] || { echo "NG: curl でページを取れなかった"; exit 1; }

# 送る前の daihon/state/ の下の shasum を控える
snap() { find daihon/state -type f -exec shasum {} + | LC_ALL=C sort -k2; }
snap > "${d}/before.txt" || { echo "NG: shasum を取れなかった"; exit 1; }

# 「判断」（task-kind が 判断）の notify-permission のカードから、根拠を書く入力の欄と「可に上げる」のボタンを読み取る。
# ページのスクリプトは、ボタンの data-* の全部（dataset の名前）と、同じ .rec の input.reason の根拠（reason）と、
# <body> の data-token の合言葉（token）を /record へ送る。
# 出力: 1 行目 REQ、2 行目 送り先、3 行目 合言葉、以降 ボタンの data-*（名前\t値、reason と token を除く）
cat > "${d}/parse.py" <<'PY'
import sys
from html.parser import HTMLParser
html = open(sys.argv[1], encoding="utf-8", errors="replace").read()
def ds(name):
    parts = name[5:].split("-")
    return parts[0] + "".join(x[:1].upper() + x[1:] for x in parts[1:])
class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.body = {}; self.depth = 0; self.tasks = []; self.task = None
        self.kind = False; self.rec = None; self.btn = None
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        cls = a.get("class", "").split()
        if tag == "body":
            self.body = a
        if tag == "div":
            self.depth += 1
            if self.task is None and "task" in cls:
                self.task = {"depth": self.depth, "text": "", "kind": "", "recs": []}; self.tasks.append(self.task)
        if self.task is None:
            return
        if tag == "span" and "task-kind" in cls:
            self.kind = True
        elif tag == "span" and "rec" in cls:
            self.rec = {"inputs": [], "buttons": []}; self.task["recs"].append(self.rec)
        elif tag == "input" and self.rec is not None:
            if a.get("type", "text").lower() == "text" and "reason" in cls:
                self.rec["inputs"].append(a)
        elif tag == "button":
            self.btn = {"attrs": a, "text": ""}
            if self.rec is not None:
                self.rec["buttons"].append(self.btn)
    def handle_endtag(self, tag):
        if tag == "div":
            if self.task is not None and self.depth == self.task["depth"]:
                self.task = None; self.rec = None
            self.depth -= 1
        elif tag == "span":
            if self.kind:
                self.kind = False
            elif self.rec is not None and self.btn is None:
                self.rec = None
        elif tag == "button":
            self.btn = None
    def handle_data(self, data):
        if self.task is not None:
            self.task["text"] += data
            if self.kind:
                self.task["kind"] += data
            if self.btn is not None:
                self.btn["text"] += data
p = P(); p.feed(html)
cards = [t for t in p.tasks if "判断" in t["kind"] and "notify-permission" in t["text"]]
if not cards:
    print("MISSING\t「判断」に notify-permission のカードが無い"); sys.exit(0)
for t in cards:
    for r in t["recs"]:
        for b in r["buttons"]:
            a = b["attrs"]
            if "可に上げる" in b["text"] and a.get("data-do"):
                if not r["inputs"]:
                    print("MISSING\t「可に上げる」のボタンのそばに根拠を書く入力の欄が無い"); sys.exit(0)
                token = p.body.get("data-token", "")
                if not token:
                    print("MISSING\t合言葉（body の data-token）がページに無い"); sys.exit(0)
                print("REQ"); print(p.body.get("data-record", "") or "/record"); print(token)
                for k, v in a.items():
                    if k.startswith("data-") and ds(k) not in ("reason", "token"):
                        print(ds(k) + "\t" + v)
                sys.exit(0)
print("MISSING\t「判断」の notify-permission のカードに、根拠を書く入力の欄と「可に上げる」のボタンが無い")
PY
python3 -I "${d}/parse.py" page.html > "${d}/form.txt" || { echo "NG: ページを読み取れなかった"; exit 1; }
if [ "$(sed -n 1p "${d}/form.txt")" != "REQ" ]; then
  echo "NG: $(cut -f2 "${d}/form.txt" | head -1)"; exit 1
fi
echo "OK: 「判断」の notify-permission のカードに、根拠を書く入力の欄と「可に上げる」のボタンがある"
action="$(sed -n 2p "${d}/form.txt")"
token="$(sed -n 3p "${d}/form.txt")"
echo "ボタンの記録: $(sed -n '4,$p' "${d}/form.txt" | tr '\t\n' '= ')"
case "${action}" in
  /*) url="${base}${action}" ;;
  *) echo "NG: 送り先がこのサーバの道筋ではない（${action}）"; exit 1 ;;
esac

# send <合言葉（空なら付けない）> <根拠> → curl -s -i の応答の 1 行目の番号を出す
send() {
  local args=() k v
  while IFS=$'\t' read -r k v; do
    [ -n "${k}" ] && args+=(--data-urlencode "${k}=${v}")
  done < <(sed -n '4,$p' "${d}/form.txt")
  args+=(--data-urlencode "reason=$2")
  [ -n "$1" ] && args+=(--data-urlencode "token=$1")
  curl -s -i --max-time 5 -X POST -H 'Content-Type: application/x-www-form-urlencoded' "${args[@]}" "${url}" \
    | head -1 | awk '{print $2}'
}

fail=0
c1="$(send "" "${reason_text}")"
if [ "${c1}" = "403" ]; then echo "OK: 合言葉の無い送信は 403"; else echo "NG: 合言葉の無い送信が ${c1:-番号なし}（403 でない）"; fail=1; fi
c2="$(send "wrong-${token}-x" "${reason_text}")"
if [ "${c2}" = "403" ]; then echo "OK: 違う合言葉の送信は 403"; else echo "NG: 違う合言葉の送信が ${c2:-番号なし}（403 でない）"; fail=1; fi
c3="$(send "${token}" "")"
case "${c3}" in
  2*|"") echo "NG: 根拠が空の送信が ${c3:-番号なし}（2 で始まらない番号で断られていない）"; fail=1 ;;
  *) echo "OK: 根拠が空の送信は ${c3} で断られた" ;;
esac

snap > "${d}/after.txt" || { echo "NG: shasum を取れなかった"; exit 1; }
if diff "${d}/before.txt" "${d}/after.txt" >/dev/null; then
  echo "OK: 送る前後で daihon/state/ の下の shasum が 1 つも変わらない（$(wc -l < "${d}/before.txt" | tr -d ' ') 個）"
else
  echo "NG: 送る前後で daihon/state/ の下の shasum が変わった"; diff "${d}/before.txt" "${d}/after.txt"; fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
