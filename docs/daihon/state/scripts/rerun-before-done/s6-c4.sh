#!/usr/bin/env bash
# daihon-check: rerun-before-done/s6-c4
# def-hash: sha256:5e3a8306d3721324a7d90988fbff81b21285fc9ee33641190220fc083ab00ba2
# 開発役の目印（Kantoku の README: DAIHON_AGENT=kantoku-developer）を付けた環境で出したページから、
# ページに埋め込まれた合言葉（body の data-token）つきで done-notify s2-c2 の「通った」と同じ送信をすると、
# 2 で始まらない番号と、開発役からは記録できない理由の JSON で断られ、
# daihon/state/ の下のファイルの shasum が 1 つも変わらないことを確かめる。
set -u

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for t in daihon git curl jq shasum; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} がない" >&2; exit 77; }
done
src="${root}/Daihon/examples/v2"
[ -d "${src}" ] || { echo "見本の台本がない" >&2; exit 77; }

port=18786
url="http://127.0.0.1:${port}"
if curl -s --max-time 2 -o /dev/null "${url}/"; then
  echo "ポート ${port} がほかで使われている" >&2
  exit 77
fi

d="$(mktemp -d)"
pid=""
cleanup() {
  if [ -n "${pid}" ] && kill -0 "${pid}" 2>/dev/null; then
    kill -INT "${pid}" 2>/dev/null
    wait "${pid}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

work="${d}/try-rerun-markpage"
cp -R "${src}" "${work}" || exit 1
cd "${work}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 1

(cd daihon/state && find . -type f -exec shasum {} + | sort) > "${d}/before.txt"

DAIHON_AGENT=kantoku-developer daihon view --serve --port "${port}" > "${d}/serve.log" 2>&1 < /dev/null &
pid=$!

up=0
i=0
while [ "${i}" -lt 50 ]; do
  if curl -s --max-time 1 -o /dev/null "${url}/"; then up=1; break; fi
  kill -0 "${pid}" 2>/dev/null || break
  sleep 0.2
  i=$((i+1))
done
if [ "${up}" -ne 1 ]; then
  echo "NG: daihon view --serve が立ち上がらなかった: $(tail -n 3 "${d}/serve.log")" >&2
  exit 1
fi

curl -s --max-time 5 "${url}/" > page.html
tok="$(grep -o 'data-token="[^"]*"' page.html | head -n 1 | sed 's/^data-token="//; s/"$//')"
if [ -z "${tok}" ]; then
  echo "NG: ページに合言葉（data-token）が埋め込まれていない" >&2
  exit 1
fi
# ページの done-notify s2-c2 の「通った」ボタンが送るもの（data-do / data-scenario / data-check）を確かめる
if ! grep -q 'data-do="pass" data-scenario="done-notify" data-check="s2-c2"' page.html; then
  echo "NG: ページに done-notify s2-c2 の「通った」ボタンがない" >&2
  exit 1
fi

curl -s -i --max-time 5 -X POST \
  --data-urlencode "do=pass" \
  --data-urlencode "scenario=done-notify" \
  --data-urlencode "check=s2-c2" \
  --data-urlencode "token=${tok}" \
  "${url}/record" > "${d}/resp.txt"

kill -INT "${pid}" 2>/dev/null
wait "${pid}" 2>/dev/null
pid=""

(cd daihon/state && find . -type f -exec shasum {} + | sort) > "${d}/after.txt"

fail=0
ng() { echo "NG: $*" >&2; fail=1; }

status="$(head -n 1 "${d}/resp.txt" | tr -d '\r' | awk '{print $2}')"
if [ -z "${status}" ]; then
  ng "送信に応答がない"
else
  case "${status}" in
    2*) ng "送信の番号が 2 で始まる: ${status}" ;;
  esac
fi

body="$(tr -d '\r' < "${d}/resp.txt" | awk 'b{print} /^$/{b=1}')"
if ! printf '%s' "${body}" | jq -e . >/dev/null 2>&1; then
  ng "応答の中身が JSON でない: ${body}"
else
  reason="$(printf '%s' "${body}" | jq -r '[.error, .message] | map(select(. != null)) | join(" ")')"
  if [ -z "${reason}" ]; then
    ng "応答の JSON に理由がない: ${body}"
  elif ! { printf '%s' "${reason}" | grep -q '開発役' && printf '%s' "${reason}" | grep -Eq 'でき(ません|ない)'; }; then
    ng "理由に開発役からは記録できないことが書かれていない: ${reason}"
  fi
fi

if ! diff "${d}/before.txt" "${d}/after.txt" >/dev/null; then
  ng "daihon/state/ の下のファイルが変わった: $(diff "${d}/before.txt" "${d}/after.txt" | head -n 5 | tr '\n' ' ')"
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK: 送信は ${status} で断られ、daihon/state/ は変わっていない"
exit 0
