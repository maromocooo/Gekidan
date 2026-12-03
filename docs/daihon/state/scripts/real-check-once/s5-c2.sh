#!/usr/bin/env bash
# daihon-check: real-check-once/s5-c2
# def-hash: sha256:c2ba2dc5e649136e0461d4e7189bbb8448b8c99f955d56ae54c0b72cc96d21c2
# 見本 Daihon/examples/v2 の写しで daihon view --serve --port 18798 を起動し、ページを取る（s5-c1 の続きと同じ状態）。
# 中身（spec.md・personas/・scenarios.md・scenarios/・spikes/・triage.md）の shasum を控えてから、
# 「判断」の notify-permission の「可に上げる」と同じ送信を、根拠と埋め込まれた合言葉つきで送り、
# 2 で始まる番号・jq の出力・中身の shasum・取り直したページの「判断」・kill -INT から 5 秒以内に終わることを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u
root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"
port=18798
base="http://127.0.0.1:${port}"
reason_text='2 つの端末アプリで許可したあと通知が出た'

for t in daihon git curl lsof python3 shasum jq; do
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

# ページを読む。
#   form <file> : 「判断」の notify-permission のカードの「可に上げる」のフォームを出す
#                 （1 行目 REQ、2 行目 送り先、3 行目 根拠の欄の名前、4 行目 合言葉、以降 名前\t値）
#   decide <file> : 「判断」のカードに notify-permission が出ていれば PRESENT、出ていなければ ABSENT
cat > "${d}/parse.py" <<'PY'
import sys
from html.parser import HTMLParser
mode, path = sys.argv[1], sys.argv[2]
html = open(path, encoding="utf-8", errors="replace").read()
class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.depth = 0; self.tasks = []; self.task = None; self.form = None; self.btn = False; self.kind = False
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        if tag == "div":
            self.depth += 1
            if self.task is None and "task" in a.get("class", "").split():
                self.task = {"depth": self.depth, "text": "", "kind": "", "forms": []}; self.tasks.append(self.task)
        if self.task is None:
            return
        if tag == "span" and "task-kind" in a.get("class", "").split():
            self.kind = True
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
        if a.get("value"):
            self.task["text"] += " " + a["value"] + " "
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
        elif tag == "span":
            self.kind = False
    def handle_data(self, data):
        if self.task is not None:
            self.task["text"] += data
            if self.kind:
                self.task["kind"] += data
            if self.form is not None and self.btn:
                self.form["button"] += data
p = P(); p.feed(html)
cards = [t for t in p.tasks if "判断" in t["kind"] and "notify-permission" in t["text"]]
if mode == "decide":
    print("PRESENT" if cards else "ABSENT"); sys.exit(0)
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

# 中身の shasum を控える（daihon/ の下の spec.md・personas/・scenarios.md・scenarios/・spikes/・triage.md）
snap() {
  for p in spec.md personas scenarios.md scenarios spikes triage.md; do
    if [ -e "daihon/${p}" ]; then
      find "daihon/${p}" -type f -exec shasum {} +
    else
      echo "無い daihon/${p}"
    fi
  done | LC_ALL=C sort -k2
}
snap > "${d}/before.txt" || { echo "NG: shasum を取れなかった"; exit 1; }

python3 -I "${d}/parse.py" form page.html > "${d}/form.txt" || { echo "NG: ページを読み取れなかった"; exit 1; }
if [ "$(sed -n 1p "${d}/form.txt")" != "REQ" ]; then
  echo "NG: $(cut -f2 "${d}/form.txt" | head -1)（「可に上げる」の送信を送れない）"; exit 1
fi
action="$(sed -n 2p "${d}/form.txt")"
rname="$(sed -n 3p "${d}/form.txt")"
token="$(sed -n 4p "${d}/form.txt")"
case "${action}" in
  /*) url="${base}${action}" ;;
  *) echo "NG: 送り先がこのサーバの道筋ではない（${action}）"; exit 1 ;;
esac

args=()
while IFS=$'\t' read -r k v; do
  [ -n "${k}" ] && args+=(--data-urlencode "${k}=${v}")
done < <(sed -n '5,$p' "${d}/form.txt")
args+=(--data-urlencode "token=${token}")
args+=(--data-urlencode "${rname}=${reason_text}")

fail=0
code="$(curl -s -o /dev/null -w '%{http_code}' --max-time 5 -X POST "${args[@]}" "${url}")"
case "${code}" in
  2*) echo "OK: 「可に上げる」の送信は ${code}" ;;
  *) echo "NG: 「可に上げる」の送信が ${code:-番号なし}（2 で始まらない）"; fail=1 ;;
esac

out="$(jq -c '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json 2>&1)"
echo "jq: ${out}"
jres="$(jq -r '.result' daihon/state/spikes/notify-permission.json 2>/dev/null)"
jby="$(jq -r '.by' daihon/state/spikes/notify-permission.json 2>/dev/null)"
jsum="$(jq -r '.evidence.summary' daihon/state/spikes/notify-permission.json 2>/dev/null)"
jlast="$(jq -r '[.history[]?.result] | last // "（無い）"' daihon/state/spikes/notify-permission.json 2>/dev/null)"
[ "${jres}" = "go" ] && echo "OK: result が go" || { echo "NG: result が ${jres}（go でない）"; fail=1; }
[ "${jby}" = "human" ] && echo "OK: by が human" || { echo "NG: by が ${jby}（human でない）"; fail=1; }
if [ "${jsum}" = "${reason_text}" ]; then echo "OK: summary が根拠の文"; else echo "NG: summary が「${jsum}」（「${reason_text}」でない）"; fail=1; fi
[ "${jlast}" = "conditional" ] && echo "OK: history の最後が conditional" || { echo "NG: history の最後が ${jlast}（conditional でない）"; fail=1; }

snap > "${d}/after.txt" || { echo "NG: shasum を取れなかった"; exit 1; }
if diff "${d}/before.txt" "${d}/after.txt" >/dev/null; then
  echo "OK: 控えた中身の shasum が 1 つも変わらない"
else
  echo "NG: 中身の shasum が変わった"; diff "${d}/before.txt" "${d}/after.txt"; fail=1
fi

curl -s --max-time 5 "${base}/" > page2.html
if [ ! -s page2.html ]; then
  echo "NG: ページを取り直せなかった"; fail=1
else
  dec="$(python3 -I "${d}/parse.py" decide page2.html)"
  if [ "${dec}" = "ABSENT" ]; then
    echo "OK: 取り直したページの「判断」に notify-permission が出ない"
  else
    echo "NG: 取り直したページの「判断」に notify-permission が出ている"; fail=1
  fi
fi

kill -INT "${spid}" 2>/dev/null
start="$(date +%s)"
stopped=0
while :; do
  if ! kill -0 "${spid}" 2>/dev/null; then stopped=1; break; fi
  [ $(( $(date +%s) - start )) -ge 5 ] && break
  sleep 0.1
done
if [ "${stopped}" -eq 1 ]; then
  wait "${spid}" 2>/dev/null
  spid=""
  echo "OK: kill -INT のあと、サーバは 5 秒以内に終わった"
else
  echo "NG: kill -INT のあと、サーバが 5 秒以内に終わらなかった"; fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
