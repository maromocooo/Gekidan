#!/usr/bin/env bash
# daihon-check: status-sakka-writing/s1-c1
# def-hash: sha256:5cc59f2b53ab4c67430e08c96a3f2ccae51fb7acdeff3e44c36771d3d54ffe99
# gekidan status が、動いている pid の sakka-writing 印だけを「書いている最中」として出し、印を変えないことを確かめる。
set -u

command -v jq >/dev/null 2>&1 || { echo "jq が無いので実行できない" >&2; exit 77; }
command -v cargo >/dev/null 2>&1 || { echo "cargo が無いので実行できない" >&2; exit 77; }

ROOT="$(pwd)"
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"

P=""
D="$(mktemp -d)"
cleanup() {
  if [ -n "${P}" ]; then kill "${P}" 2>/dev/null; wait "${P}" 2>/dev/null; fi
  rm -rf "${D}"
}
trap cleanup EXIT

scripts/build-gekidan.sh >"${D}/build.log" 2>&1
code=$?
echo "exit=${code}"
if [ "${code}" -ne 0 ]; then
  tail -n 20 "${D}/build.log" >&2
  echo "NG: scripts/build-gekidan.sh が exit=${code}"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
[ -x "${G}" ] || { echo "NG: gekidan の実行ファイルができていない"; exit 1; }

export GEKIDAN_HOME="${D}/home"
for x in a b; do
  cp -R Daihon/examples/v2 "${D}/${x}" || { echo "NG: 見本の写しに失敗"; exit 1; }
  (cd "${D}/${x}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base) \
    || { echo "NG: ${x} の git init / commit に失敗"; exit 1; }
done

"${G}" project add "${D}/a" --name app-a >"${D}/add-a.log" 2>&1 || { cat "${D}/add-a.log" >&2; echo "NG: project add app-a が失敗"; exit 1; }
"${G}" project add "${D}/b" --name app-b >"${D}/add-b.log" 2>&1 || { cat "${D}/add-b.log" >&2; echo "NG: project add app-b が失敗"; exit 1; }

sleep 60 >/dev/null 2>&1 </dev/null &
P=$!
sh -c 'exit 0' &
Q=$!
wait "${Q}"

mkdir -p "${D}/a/.kantoku" "${D}/b/.kantoku"
MA="{\"pid\":${P},\"command\":\"brief\",\"started_at\":\"2026-12-09T10:00:00+09:00\"}"
MB="{\"pid\":${Q},\"command\":\"answer\",\"started_at\":\"2026-12-09T09:00:00+09:00\"}"
printf '%s' "${MA}" >"${D}/a/.kantoku/sakka-writing.json"
printf '%s' "${MB}" >"${D}/b/.kantoku/sakka-writing.json"
cp "${D}/a/.kantoku/sakka-writing.json" "${D}/mark-a.orig"
cp "${D}/b/.kantoku/sakka-writing.json" "${D}/mark-b.orig"

PATH="${ROOT}/.tools/bin:${PATH}" "${G}" status --json >"${D}/st.json" 2>"${D}/st-json.err"
code=$?
echo "exit=${code}"
PATH="${ROOT}/.tools/bin:${PATH}" "${G}" status >"${D}/st.txt" 2>"${D}/st-txt.err"
code2=$?
echo "exit=${code2}"
kill "${P}" 2>/dev/null; wait "${P}" 2>/dev/null; P=""

fail=0
if [ "${code}" -ne 0 ]; then cat "${D}/st-json.err" >&2; echo "NG: gekidan status --json が exit=${code}"; fail=1; fi
if [ "${code2}" -ne 0 ]; then cat "${D}/st-txt.err" >&2; echo "NG: gekidan status が exit=${code2}"; fail=1; fi

acmd="$(jq -r '[.projects[] | select(.name=="app-a")][0].sakka_writing.command // "<none>"' "${D}/st.json" 2>/dev/null)"
[ "${acmd}" = "brief" ] || { echo "NG: app-a の .sakka_writing.command が brief でない（${acmd}）"; fail=1; }

ast="$(jq -r '[.projects[] | select(.name=="app-a")][0].sakka_writing.started_at // "<none>"' "${D}/st.json" 2>/dev/null)"
case "${ast}" in
  *10:00*) ;;
  *) echo "NG: app-a の .sakka_writing.started_at に 10:00 が無い（${ast}）"; fail=1 ;;
esac

bnull="$(jq -r '[.projects[] | select(.name=="app-b")] | if length==0 then "missing" elif .[0].sakka_writing == null then "null" else "notnull" end' "${D}/st.json" 2>/dev/null)"
[ "${bnull}" = "null" ] || { echo "NG: app-b の .sakka_writing が null でない（${bnull}）"; fail=1; }

n="$(grep -c 'Sakka が台本を書いている' "${D}/st.txt")"
if [ "${n}" -ne 1 ]; then
  echo "NG: st.txt で「Sakka が台本を書いている」を含む行が ${n} 行（1 行のはず）"; fail=1
elif ! grep 'Sakka が台本を書いている' "${D}/st.txt" | grep -q 'brief'; then
  echo "NG: 「Sakka が台本を書いている」の行に brief が無い"; fail=1
fi

for x in a b; do
  f="${D}/${x}/.kantoku/sakka-writing.json"
  if [ ! -f "${f}" ]; then
    echo "NG: ${x} の印のファイルが消えている"; fail=1
  elif ! cmp -s "${f}" "${D}/mark-${x}.orig"; then
    echo "NG: ${x} の印のファイルの中身が変わっている"; fail=1
  fi
done

if [ "${fail}" -ne 0 ]; then
  echo "--- st.json ---" >&2; cat "${D}/st.json" >&2
  echo "--- st.txt ---" >&2; cat "${D}/st.txt" >&2
  exit 1
fi
echo "OK: app-a に brief（10:00）が出て、app-b は null、印は 2 つとも元のまま"
exit 0
