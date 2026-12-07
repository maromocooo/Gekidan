#!/usr/bin/env bash
# daihon-check: fix-review-hints/s1-c1
# def-hash: sha256:eb6956ea66cc25f8422b4ea60936127e4d19fb07d6142678761d3a9c224dca7d
# 見本の台本 v2 を一時フォルダに写し、commit の前に準備 H（session-handoff/s1-c1 の
# チェックの行・状態の記録・再実行用スクリプトを写しから除く）をしてから git に入れ、
# session-handoff の修正ループをモデルなし・決め打ちの開発役（touch fixed.txt）で回す。
# 終了コード 0、最後の空でない行が「判定: merge してよい」で始まり、その直前の空でない行に
# commit と git status があり、それより前に「通っていた」と session-handoff/s1-c2 を
# どちらも含む行があって、その行に session-handoff/s2-c1 も session-handoff/s1-c1 も無いことを確かめる。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "見本（Daihon/examples/v2 か sample-project）が見つからない" >&2
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fixhints1"
out="${d}/out.txt"
H="${d}/h"
mkdir -p "${H}"
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || { echo "NG: 見本の写しに失敗"; exit 1; }
(
  cd "${w}" &&
    awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md >"${H}/sh.md" &&
    cp "${H}/sh.md" daihon/scenarios/session-handoff.md &&
    jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json >"${H}/sh.json" &&
    cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json &&
    rm -f daihon/state/scripts/session-handoff/s1-c1.sh &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 写しの準備（準備 H と commit）に失敗"; exit 1; }

code=0
(
  cd "${w}" &&
    SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
      "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
      --worker "cmd:touch fixed.txt" >"${out}" 2>"${d}/err.txt"
) || code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが ${code}"
  fail=1
fi

grep -v '^[[:space:]]*$' "${out}" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 2 ]; then
  echo "NG: 標準出力の空でない行が ${n} 行しかない"
  cat "${out}" >&2
  cat "${d}/err.txt" >&2
  exit 1
fi

last="$(sed -n "${n}p" "${d}/nonempty.txt")"
prev="$(sed -n "$((n - 1))p" "${d}/nonempty.txt")"

case "${last}" in
  "判定: merge してよい"*) echo "OK: 最後の空でない行が 判定: merge してよい で始まる" ;;
  *) echo "NG: 最後の空でない行が 判定: merge してよい で始まらない: ${last}"; fail=1 ;;
esac

if printf '%s\n' "${prev}" | grep -qF 'commit' && printf '%s\n' "${prev}" | grep -qF 'git status'; then
  echo "OK: 直前の空でない行に commit と git status がある"
else
  echo "NG: 直前の空でない行に commit と git status がそろっていない: ${prev}"
  fail=1
fi

head -n "$((n - 2))" "${d}/nonempty.txt" >"${d}/before.txt"
grep -F '通っていた' "${d}/before.txt" | grep -F 'session-handoff/s1-c2' >"${d}/hit.txt" || true
hits="$(wc -l <"${d}/hit.txt" | tr -d ' ')"
if [ "${hits}" -lt 1 ]; then
  echo "NG: 判定より前に 通っていた と session-handoff/s1-c2 をどちらも含む行が無い"
  fail=1
elif grep -q -F -e 'session-handoff/s2-c1' -e 'session-handoff/s1-c1' "${d}/hit.txt"; then
  echo "NG: 通っていた と session-handoff/s1-c2 の行に session-handoff/s2-c1 か session-handoff/s1-c1 がある: $(head -n 1 "${d}/hit.txt")"
  fail=1
else
  echo "OK: 通っていた の行に session-handoff/s1-c2 があり、s2-c1 と s1-c1 は無い"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
  echo "--- 標準エラー ---" >&2
  cat "${d}/err.txt" >&2
fi
exit "${fail}"
