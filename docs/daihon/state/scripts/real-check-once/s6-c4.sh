#!/usr/bin/env bash
# daihon-check: real-check-once/s6-c4
# def-hash: sha256:68c43e13e4410c27931bd5f6dc6f415b3d795c42df8a5b96023ce5aa002b7070
# 見本の done-notify の s1-c1 から土台確認の記録を外し、s1-c1 を先行調査 notify-permission につないだ写しで
# daihon view --serve --port 18799 を起動し、ページに埋め込まれた合言葉つきで done-notify の s1-c1 の「通った」と
# 同じ送信（ページのフォームの中身）を curl で送る。確かめること: 送信の番号が 2 で始まる / s6-c3 と同じ 2 つの jq の
# 出力（s1-c1 は passed・human・土台 passed・product、先行調査は go・human・summary に done-notify と s1-c1・
# history の最後が conditional）/ kill -INT から 5 秒以内にサーバが終わる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u
root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}:/usr/sbin:/usr/bin:/bin"
port=18799
base="http://127.0.0.1:${port}"

for t in daihon jq git curl lsof perl python3; do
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

w="${d}/try-realonce-linkpage"
cp -R "${root}/Daihon/examples/v2" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -qm base || { echo "NG: 下準備（git）に失敗"; exit 1; }
jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json || { echo "NG: 下準備（jq）に失敗"; exit 1; }
perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md || { echo "NG: 下準備（perl）に失敗"; exit 1; }
grep -q -- '- spike: notify-permission' daihon/scenarios/done-notify.md || { echo "NG: 下準備で spike の補助行を入れられなかった"; exit 1; }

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

# ページから done-notify の s1-c1 の「通った」のフォーム（送り先と項目）を読み取る
cat > "${d}/parse.py" <<'PY'
import sys
from html.parser import HTMLParser
from urllib.parse import urlencode
html = open(sys.argv[1], encoding="utf-8", errors="replace").read()
class P(HTMLParser):
    def __init__(self):
        super().__init__(convert_charrefs=True)
        self.forms = []; self.cur = None; self.btn = None
    def handle_starttag(self, tag, attrs):
        a = {k: (v or "") for k, v in attrs}
        if tag == "form":
            self.cur = {"attrs": a, "fields": [], "text": ""}; self.forms.append(self.cur)
        elif self.cur is not None and tag in ("input", "textarea", "select") and a.get("name"):
            self.cur["fields"].append((a["name"], a.get("value", "")))
        elif self.cur is not None and tag == "button":
            self.btn = True
    def handle_endtag(self, tag):
        if tag == "form": self.cur = None
        elif tag == "button": self.btn = None
    def handle_data(self, data):
        if self.cur is not None and self.btn: self.cur["text"] += data
p = P(); p.feed(html)
for f in p.forms:
    kv = dict(f["fields"])
    if kv.get("scenario") == "done-notify" and kv.get("check") == "s1-c1" and "通った" in f["text"]:
        if not kv.get("token"):
            print("MISSING\t合言葉（token）がフォームに無い"); sys.exit(0)
        print("REQ\t" + (f["attrs"].get("action") or "/") + "\t" + urlencode(f["fields"])); sys.exit(0)
print("MISSING\tdone-notify の s1-c1 の「通った」のフォームがページに無い")
PY
IFS=$'\t' read -r kind action body < <(python3 -I "${d}/parse.py" page.html)
if [ "${kind}" != "REQ" ]; then
  echo "NG: ${action:-ページを読み取れなかった}"; exit 1
fi
case "${action}" in
  /*) url="${base}${action}" ;;
  *) echo "NG: 送り先がこのサーバの道筋ではない（${action}）"; exit 1 ;;
esac

fail=0
ng() { echo "NG: $*"; fail=1; }

code="$(curl -s -o "${d}/resp" -w '%{http_code}' --max-time 5 -X POST -H 'Content-Type: application/x-www-form-urlencoded' --data-binary "${body}" "${url}")"
case "${code}" in
  2*) echo "OK: 「通った」の送信に ${code} が返った" ;;
  *) ng "「通った」の送信に ${code} が返った（2 で始まらない）" ;;
esac

# s6-c3 と同じ 1 つ目の jq
chk="$(jq -c '.checks["s1-c1"] | {result: .result.state, by: .result.by, foundation: .foundation.state, target: .foundation.evidence.target}' daihon/state/scenarios/done-notify.json)" || { ng "done-notify.json を jq で読めない"; chk="{}"; }
echo "${chk}"
v="$(printf '%s\n' "${chk}" | jq -r '.result // "なし"')"
[ "${v}" = "passed" ] || ng "s1-c1 の result が passed でない（${v}）"
v="$(printf '%s\n' "${chk}" | jq -r '.by // "なし"')"
[ "${v}" = "human" ] || ng "s1-c1 の by が human でない（${v}）"
v="$(printf '%s\n' "${chk}" | jq -r '.foundation // "なし"')"
[ "${v}" = "passed" ] || ng "s1-c1 の土台の確認が passed でない（${v}）"
v="$(printf '%s\n' "${chk}" | jq -r '.target // "なし"')"
[ "${v}" = "product" ] || ng "s1-c1 の土台の確認の target が product でない（${v}）"

# s6-c3 と同じ 2 つ目の jq
sp="$(jq -c '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json)" || { ng "notify-permission.json を jq で読めない"; sp="{}"; }
echo "${sp}"
v="$(printf '%s\n' "${sp}" | jq -r '.result // "なし"')"
[ "${v}" = "go" ] || ng "先行調査の result が go でない（${v}）"
v="$(printf '%s\n' "${sp}" | jq -r '.by // "なし"')"
[ "${v}" = "human" ] || ng "先行調査の by が human でない（${v}）"
summary="$(printf '%s\n' "${sp}" | jq -r '.summary // ""')"
case "${summary}" in *done-notify*) ;; *) ng "先行調査の summary に done-notify が無い（${summary}）";; esac
case "${summary}" in *s1-c1*) ;; *) ng "先行調査の summary に s1-c1 が無い（${summary}）";; esac
v="$(printf '%s\n' "${sp}" | jq -r '.history | if length == 0 then "なし" else (.[-1] // "なし") end')"
[ "${v}" = "conditional" ] || ng "先行調査の history の最後が conditional でない（${v}）"

# サーバに kill -INT を送り、5 秒以内に終わるかを見る
if ! kill -0 "${spid}" 2>/dev/null; then
  echo "NG: kill -INT を送る前にサーバが終わっていた"; cat "${log}"; exit 1
fi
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

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
