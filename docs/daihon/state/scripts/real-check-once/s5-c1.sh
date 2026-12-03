#!/usr/bin/env bash
# daihon-check: real-check-once/s5-c1
# def-hash: sha256:50cd98bf3a4529dda3fa382ecc996867c0f7578d84ff241b7bb04f80e89a8e81
# 見本 Daihon/examples/v2 の写しで daihon view --serve --port 18798 を起動し、ページを取って、
# 「判断」の notify-permission のカードに根拠を書く欄と「可に上げる」のボタン（フォーム）があるかを見る。
# そのフォームと同じ送信を、根拠つきで合言葉なし / 違う合言葉、埋め込まれた合言葉つきで根拠を空にして送り、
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
daihon view --serve --port ${port} >"${log}" 2>&1 &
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

# 「判断」の notify-permission のカードから、根拠の欄と「可に上げる」のボタンのあるフォームを読み取る。
# 出力: 1 行目 = 送り先、2 行目 = 根拠の欄の名前、3 行目 = 合言葉の値、以降 = 送る項目（名前\t値、根拠と合言葉を除く）
cat > "${d}/parse.py" <<'PY'
import sys
from html.parser import HTMLParser
html = open(sys.argv[1], encoding="utf-8", errors="replace").read()
class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.depth = 0; self.tasks = []; self.task = None; self.form = None; self.btn = False
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        if tag == "div":
            self.depth += 1
            if self.task is None and "task" in a.get("class", "").split():
                self.task = {"depth": self.depth, "text": "", "forms": []}; self.tasks.append(self.task)
        if self.task is None:
            return
        if tag == "form":
            self.form = {"action": a.get("action", ""), "fields": [], "text_fields": [], "button": ""}
            self.task["forms"].append(self.form)
        elif self.form is not None and tag in ("input", "textarea") and a.get("name"):
            typ = a.get("type", "text" if tag == "input" else "textarea").lower()
            if typ == "hidden":
                self.form["fields"].append((a["name"], a.get("value", "")))
            elif typ in ("text", "textarea", "search", ""):
                self.form["text_fields"].append(a["name"])
        elif tag == "button":
            self.btn = True
        for k in ("value",):
            if a.get(k):
                self.task["text"] += " " + a[k] + " "
    def handle_startendtag(self, tag, attrs):
        self.handle_starttag(tag, attrs)
        if tag == "div":
            self.handle_endtag(tag)
    def handle_endtag(self, tag):
        if tag == "div":
            if self.task is not None and self.depth == self.task["depth"]:
                self.task = None; self.form = None
            self.depth -= 1
        elif tag == "form":
            self.form = None
        elif tag == "button":
            self.btn = False
    def handle_data(self, data):
        if self.task is not None:
            self.task["text"] += data
            if self.form is not None and self.btn:
                self.form["button"] += data
p = P(); p.feed(html)
cards = [t for t in p.tasks if "判断" in t["text"] and "notify-permission" in t["text"]]
if not cards:
    print("MISSING\t「判断」に notify-permission のカードが無い"); sys.exit(0)
for t in cards:
    for f in t["forms"]:
        if "可に上げる" in f["button"]:
            if not f["text_fields"]:
                print("MISSING\t「可に上げる」のフォームに根拠を書く欄が無い"); sys.exit(0)
            tok = [v for k, v in f["fields"] if k == "token"]
            if not tok or not tok[0]:
                print("MISSING\t「可に上げる」のフォームに合言葉（token）が無い"); sys.exit(0)
            print("REQ"); print(f["action"] or "/"); print(f["text_fields"][0]); print(tok[0])
            for k, v in f["fields"]:
                if k != "token" and k != f["text_fields"][0]:
                    print(k + "\t" + v)
            sys.exit(0)
print("MISSING\t「判断」の notify-permission のカードに、根拠を書く欄と「可に上げる」のボタンが無い")
PY
python3 -I "${d}/parse.py" page.html > "${d}/form.txt" || { echo "NG: ページを読み取れなかった"; exit 1; }
kind="$(sed -n 1p "${d}/form.txt")"
if [ "${kind}" != "REQ" ]; then
  echo "NG: $(cut -f2 "${d}/form.txt" | head -1)"; exit 1
fi
echo "OK: 「判断」の notify-permission に、根拠を書く欄と「可に上げる」のボタンがある"
action="$(sed -n 2p "${d}/form.txt")"
rname="$(sed -n 3p "${d}/form.txt")"
token="$(sed -n 4p "${d}/form.txt")"
case "${action}" in
  /*) url="${base}${action}" ;;
  *) echo "NG: 送り先がこのサーバの道筋ではない（${action}）"; exit 1 ;;
esac

# send <合言葉（空なら付けない）> <根拠> → 番号を出す
send() {
  args=()
  while IFS=$'\t' read -r k v; do
    [ -n "${k}" ] && args+=(--data-urlencode "${k}=${v}")
  done < <(sed -n '5,$p' "${d}/form.txt")
  [ -n "$1" ] && args+=(--data-urlencode "token=$1")
  args+=(--data-urlencode "${rname}=$2")
  curl -s -o /dev/null -w '%{http_code}' --max-time 5 -X POST "${args[@]}" "${url}"
}

fail=0
c1="$(send "" "${reason_text}")"
if [ "${c1}" = "403" ]; then echo "OK: 合言葉の無い送信は 403"; else echo "NG: 合言葉の無い送信が ${c1}（403 でない）"; fail=1; fi
c2="$(send "wrong-${token}-x" "${reason_text}")"
if [ "${c2}" = "403" ]; then echo "OK: 違う合言葉の送信は 403"; else echo "NG: 違う合言葉の送信が ${c2}（403 でない）"; fail=1; fi
c3="$(send "${token}" "")"
case "${c3}" in
  2*|000|"") echo "NG: 根拠が空の送信が ${c3:-番号なし}（2 で始まらない番号で断られていない）"; fail=1 ;;
  *) echo "OK: 根拠が空の送信は ${c3} で断られた" ;;
esac

snap > "${d}/after.txt" || { echo "NG: shasum を取れなかった"; exit 1; }
if diff "${d}/before.txt" "${d}/after.txt" >/dev/null; then
  echo "OK: 送る前後で daihon/state/ の下の shasum が変わらない"
else
  echo "NG: 送る前後で daihon/state/ の下の shasum が変わった"; diff "${d}/before.txt" "${d}/after.txt"; fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
