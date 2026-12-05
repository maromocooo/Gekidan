#!/usr/bin/env bash
# daihon-check: fix-review-hints/s1-c2
# def-hash: sha256:017cc5f487b7c6ee058d14808a484b2ee6e71f82345ecd75f3d98e65ef1c36a4
# 見本の台本 v2 を一時フォルダに写し、session-handoff の s1-c2 の記録を消してから git に入れ、
# 修正ループをモデルなし・決め打ちの開発役（touch fixed.txt）で回す。終了コード 0 で、
# 標準出力の最後の空でない行が「判定: merge してよい」で始まり、それより前に
# 「確かめていなかった」と session-handoff/s1-c2 をどちらも含む行があって、その行に
# 「通っていた」も session-handoff/s2-c1 も無く、「通っていた」を含むどの行にも
# session-handoff/s1-c2 が無いことを確かめる。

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
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || exit 1
(
  cd "${w}" &&
    jq 'del(.checks["s1-c2"])' daihon/state/scenarios/session-handoff.json >s.json &&
    mv s.json daihon/state/scenarios/session-handoff.json &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 写しの準備に失敗" >&2; exit 1; }

code=0
(
  cd "${w}" &&
    SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
      "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
      --worker "cmd:touch fixed.txt" >"${out}" 2>"${d}/err.txt"
) || code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが ${code}" >&2
  fail=1
else
  echo "OK: kantoku fix の終了コードが 0"
fi

# 空でない行だけを取り出す
grep -v '^[[:space:]]*$' "${out}" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 1 ]; then
  echo "NG: 標準出力に空でない行が無い" >&2
  exit 1
fi

last="$(sed -n "${n}p" "${d}/nonempty.txt")"
case "${last}" in
  "判定: merge してよい"*) echo "OK: 最後の空でない行が判定: merge してよい で始まる" ;;
  *) echo "NG: 最後の空でない行が判定: merge してよい で始まらない: ${last}" >&2; fail=1 ;;
esac

# それより前（最後の空でない行を除いた行）
head -n "$((n - 1))" "${d}/nonempty.txt" >"${d}/before.txt"
grep -F '確かめていなかった' "${d}/before.txt" | grep -F 'session-handoff/s1-c2' >"${d}/hit.txt" || true
hits="$(wc -l <"${d}/hit.txt" | tr -d ' ')"
if [ "${hits}" -lt 1 ]; then
  echo "NG: 確かめていなかった と session-handoff/s1-c2 をどちらも含む行が無い" >&2
  fail=1
elif grep -q -F -e '通っていた' -e 'session-handoff/s2-c1' "${d}/hit.txt"; then
  echo "NG: 確かめていなかった の行に 通っていた か session-handoff/s2-c1 がある:" >&2
  cat "${d}/hit.txt" >&2
  fail=1
else
  echo "OK: 確かめていなかった の行に session-handoff/s1-c2 があり、通っていた と s2-c1 は無い"
fi

# 通っていた を含むどの行にも session-handoff/s1-c2 が無い
if grep -F '通っていた' "${out}" | grep -q -F 'session-handoff/s1-c2'; then
  echo "NG: 通っていた を含む行に session-handoff/s1-c2 がある:" >&2
  grep -F '通っていた' "${out}" | grep -F 'session-handoff/s1-c2' >&2
  fail=1
else
  echo "OK: 通っていた を含む行に session-handoff/s1-c2 は無い"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
fi
exit "${fail}"
