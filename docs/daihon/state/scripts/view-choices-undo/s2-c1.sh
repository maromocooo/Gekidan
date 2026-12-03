#!/usr/bin/env bash
# daihon-check: view-choices-undo/s2-c1
# def-hash: sha256:5864758d822c35dc083cb7c76f60d8f264daaee937a16d9cacf1011376f9f841
# 見本 v2 の写しに詰まりの知らせ f-20261202-session-handoff-9 を置き（s1-c1 と同じ準備）、
# daihon view --serve の記録の口に two-machine-dev の承認を合言葉つきで送り、応答の取り消しの印で
# 違う合言葉（403 で断られ、承認済みのまま）と正しい合言葉で取り消して、承認後に変更ありに戻り
# approvals.json の shasum が戻るかを確かめる。続けて done-notify の s2-c2 の「落ちた」を送って取り消し、
# s2-c2 の result が控えたもの（見本では無い）に戻るかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
port=18789
url="http://127.0.0.1:${port}/"
rec="${url}record"
fid="f-20261202-session-handoff-9"
persona="two-machine-dev"

for t in daihon jq git curl python3 shasum; do
  command -v "${t}" >/dev/null 2>&1 || { echo "必要な道具がありません: ${t}"; exit 77; }
done
[ -d "${src}/daihon" ] || { echo "見本がありません: ~/Gekidan/Daihon/examples/v2"; exit 77; }

if curl -s --max-time 1 -o /dev/null "${url}"; then
  echo "ポート ${port} がすでに使われています"
  exit 77
fi

base="${HOME}/Gekidan/.tmp"
[ -d "${base}" ] || base="${TMPDIR:-/tmp}"
d="$(mktemp -d "${base}/kantoku-vcu-s2c1.XXXXXX")"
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

# --- 控える ---
approvals="daihon/state/approvals.json"
dn="daihon/state/scenarios/done-notify.json"
a_before="$(shasum -a 256 "${approvals}" 2>/dev/null | awk '{print $1}')"
r_before="$(jq -cS '.checks["s2-c2"].result' "${dn}" 2>/dev/null)"
echo "控えた approvals.json の shasum: ${a_before:-なし}"
echo "控えた s2-c2 の result: ${r_before:-読めない}"

persona_line() {
  daihon status 2>&1 | grep -E "^[[:space:]]*@${persona}[[:space:]]" | head -n 1
}

post() {
  # post <出力先> <フォームの項目>... → 応答の番号を出す
  local out="$1"; shift
  local args=()
  local kv
  for kv in "$@"; do args+=(--data-urlencode "${kv}"); done
  curl -s --max-time 5 -o "${out}" -w '%{http_code}' -X POST "${args[@]}" "${rec}"
}

fail=0

# --- 承認する ---
code="$(post "${d}/approve.json" "token=${token}" "do=approve" "persona=${persona}")"
echo "承認の応答: ${code} $(cat "${d}/approve.json" 2>/dev/null)"
if [ "${code}" = "403" ] && grep -q 'エージェント\|DAIHON_AGENT' "${d}/approve.json" 2>/dev/null; then
  echo "エージェントの目印のある環境なので、ページからの記録を確かめられません"
  stop_server
  exit 77
fi
undo=""
if jq -e 'type == "object"' "${d}/approve.json" >/dev/null 2>&1; then
  msg="$(jq -r '.message // empty | strings' "${d}/approve.json")"
  undo="$(jq -r '.undo // empty | strings' "${d}/approve.json")"
  if [ -n "${msg}" ]; then
    echo "OK: 承認の応答は JSON で、知らせに出す文がある（${msg}）"
  else
    echo "NG: 承認の応答に知らせに出す文（message）がありません"; fail=1
  fi
  if [ -n "${undo}" ]; then
    echo "OK: 承認の応答に取り消しの印がある"
  else
    echo "NG: 承認の応答に取り消しの印（undo）がありません"; fail=1
  fi
else
  echo "NG: 承認の応答が JSON ではありません"; fail=1
fi

if [ -n "${undo}" ]; then
  # --- 違う合言葉で取り消す ---
  code="$(post "${d}/undo-wrong.json" "token=wrong-${token}" "do=undo" "undo=${undo}")"
  echo "違う合言葉の取り消しの応答: ${code} $(cat "${d}/undo-wrong.json" 2>/dev/null)"
  if [ "${code}" = "403" ]; then
    echo "OK: 違う合言葉の取り消しは 403 で断られた"
  else
    echo "NG: 違う合言葉の取り消しが 403 で断られません（${code}）"; fail=1
  fi
  line="$(persona_line)"
  echo "daihon status: ${line}"
  if printf '%s' "${line}" | grep -q '承認済み'; then
    echo "OK: 断られたとき ${persona} は承認済みのまま"
  else
    echo "NG: 違う合言葉の取り消しのあと ${persona} が承認済みではありません"; fail=1
  fi

  # --- 正しい合言葉で取り消す ---
  code="$(post "${d}/undo-ok.json" "token=${token}" "do=undo" "undo=${undo}")"
  echo "正しい取り消しの応答: ${code} $(cat "${d}/undo-ok.json" 2>/dev/null)"
  line="$(persona_line)"
  echo "daihon status: ${line}"
  if printf '%s' "${line}" | grep -q '承認後に変更あり'; then
    echo "OK: 正しい取り消しのあと ${persona} は承認後に変更ありに戻った"
  else
    echo "NG: 正しい取り消しのあと ${persona} が承認後に変更ありに戻りません"; fail=1
  fi
  a_after="$(shasum -a 256 "${approvals}" 2>/dev/null | awk '{print $1}')"
  if [ -n "${a_before}" ] && [ "${a_before}" = "${a_after}" ]; then
    echo "OK: approvals.json の shasum が控えたものと同じ"
  else
    echo "NG: approvals.json の shasum が控えたものと違います（${a_before:-なし} → ${a_after:-なし}）"; fail=1
  fi
fi

# --- done-notify の s2-c2 の「落ちた」を送って取り消す ---
code="$(post "${d}/fail.json" "token=${token}" "do=fail" "scenario=done-notify" "check=s2-c2" "reason=押しまちがい")"
echo "「落ちた」の応答: ${code} $(cat "${d}/fail.json" 2>/dev/null)"
undo2="$(jq -r '.undo // empty | strings' "${d}/fail.json" 2>/dev/null)"
if [ -z "${undo2}" ]; then
  echo "NG: 「落ちた」の応答に取り消しの印（undo）がありません"; fail=1
else
  code="$(post "${d}/undo2.json" "token=${token}" "do=undo" "undo=${undo2}")"
  echo "「落ちた」の取り消しの応答: ${code} $(cat "${d}/undo2.json" 2>/dev/null)"
  r_after="$(jq -cS '.checks["s2-c2"].result' "${dn}" 2>/dev/null)"
  if [ -n "${r_before}" ] && [ "${r_before}" = "${r_after}" ]; then
    echo "OK: 取り消したあと s2-c2 の result が控えたものと同じ（${r_after}）"
  else
    echo "NG: 取り消したあと s2-c2 の result が控えたものと違います（${r_before:-読めない} → ${r_after:-読めない}）"; fail=1
  fi
fi

stop_server

if [ "${fail}" -ne 0 ]; then
  echo "落ちた"
  exit 1
fi
echo "通った"
exit 0
