#!/usr/bin/env bash
# daihon-check: fix-review-hints/s1-c2
# def-hash: sha256:63ce6c9661ae160861aa264de662395ed12cdd690130851e8a75281dcf06d298
# 見本の台本 v2 を一時フォルダに写し、commit の前に準備 H（session-handoff/s1-c1 を除く）をして、
# session-handoff の s1-c2 の記録を消してから git に入れ、修正ループをモデルなし・
# 決め打ちの開発役（touch fixed.txt）で回す。終了コード 0 で、最後の空でない行が
# 「判定: merge してよい」で始まり、それより前に「確かめていなかった」と session-handoff/s1-c2 を
# どちらも含む行があって、その行に「通っていた」も session-handoff/s2-c1 も無く、
# 「通っていた」を含むどの行にも session-handoff/s1-c2 が無いことを確かめる。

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

w="${d}/try-fixhints2"
out="${d}/out.txt"
h="${d}/h"
mkdir -p "${h}"
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || { echo "NG: 見本の写しに失敗"; exit 1; }
(
  cd "${w}" &&
    # 準備 H: session-handoff/s1-c1 を定義・記録・再実行用スクリプトから除く
    awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md >"${h}/sh.md" &&
    cp "${h}/sh.md" daihon/scenarios/session-handoff.md &&
    jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json >"${h}/sh.json" &&
    cp "${h}/sh.json" daihon/state/scenarios/session-handoff.json &&
    rm -f daihon/state/scripts/session-handoff/s1-c1.sh &&
    # s1-c2 の記録を消す
    jq 'del(.checks["s1-c2"])' daihon/state/scenarios/session-handoff.json >s.json &&
    mv s.json daihon/state/scenarios/session-handoff.json &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 写しの準備に失敗"; exit 1; }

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
else
  echo "OK: kantoku fix の終了コードが 0"
fi

grep -v '^[[:space:]]*$' "${out}" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 1 ]; then
  echo "NG: 標準出力に空でない行が無い"
  exit 1
fi

last="$(sed -n "${n}p" "${d}/nonempty.txt")"
case "${last}" in
  "判定: merge してよい"*) echo "OK: 最後の空でない行が 判定: merge してよい で始まる" ;;
  *) echo "NG: 最後の空でない行が 判定: merge してよい で始まらない: ${last}"; fail=1 ;;
esac

# それより前（最後の空でない行を除く）
head -n "$((n - 1))" "${d}/nonempty.txt" >"${d}/before.txt"
grep -F '確かめていなかった' "${d}/before.txt" | grep -F 'session-handoff/s1-c2' >"${d}/hit.txt" || true
hits="$(wc -l <"${d}/hit.txt" | tr -d ' ')"
if [ "${hits}" -lt 1 ]; then
  echo "NG: 確かめていなかった と session-handoff/s1-c2 をどちらも含む行が無い"
  fail=1
elif grep -q -F -e '通っていた' -e 'session-handoff/s2-c1' "${d}/hit.txt"; then
  echo "NG: 確かめていなかった の行に 通っていた か session-handoff/s2-c1 がある: $(head -n 1 "${d}/hit.txt")"
  fail=1
else
  echo "OK: 確かめていなかった の行に session-handoff/s1-c2 があり、通っていた と s2-c1 は無い"
fi

if grep -F '通っていた' "${out}" | grep -q -F 'session-handoff/s1-c2'; then
  echo "NG: 通っていた を含む行に session-handoff/s1-c2 がある: $(grep -F '通っていた' "${out}" | grep -F 'session-handoff/s1-c2' | head -n 1)"
  fail=1
else
  echo "OK: 通っていた を含む行に session-handoff/s1-c2 は無い"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
fi
exit "${fail}"
