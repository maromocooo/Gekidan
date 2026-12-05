#!/usr/bin/env bash
# daihon-check: fix-review-hints/s1-c1
# def-hash: sha256:5536aff2a37b31456a8feee829a4e3e138fbd3b85ec8ffdd2b85af746736ce14
# 見本の台本 v2 を一時フォルダに写して git に入れ、session-handoff の修正ループを
# モデルなし・決め打ちの開発役（touch fixed.txt）で回す。終了コード 0 で、
# 標準出力の最後の空でない行が「判定: merge してよい」で始まり、その直前の空でない行に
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

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fixhints1"
out="${d}/out.txt"
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || exit 1
(
  cd "${w}" &&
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
fi

# 空でない行だけを取り出す
grep -v '^[[:space:]]*$' "${out}" >"${d}/nonempty.txt" || true
n="$(wc -l <"${d}/nonempty.txt" | tr -d ' ')"
if [ "${n}" -lt 2 ]; then
  echo "NG: 標準出力の空でない行が ${n} 行しかない" >&2
  cat "${out}" >&2
  exit 1
fi

last="$(sed -n "${n}p" "${d}/nonempty.txt")"
prev="$(sed -n "$((n - 1))p" "${d}/nonempty.txt")"

case "${last}" in
  "判定: merge してよい"*) echo "OK: 最後の空でない行が判定: merge してよい で始まる" ;;
  *) echo "NG: 最後の空でない行が判定: merge してよい で始まらない: ${last}" >&2; fail=1 ;;
esac

if printf '%s\n' "${prev}" | grep -q 'commit' && printf '%s\n' "${prev}" | grep -q 'git status'; then
  echo "OK: 直前の空でない行に commit と git status がある"
else
  echo "NG: 直前の空でない行に commit と git status がそろっていない: ${prev}" >&2
  fail=1
fi

# それより前（最後の 2 行を除いた空でない行）
head -n "$((n - 2))" "${d}/nonempty.txt" >"${d}/before.txt"
grep -F '通っていた' "${d}/before.txt" | grep -F 'session-handoff/s1-c2' >"${d}/hit.txt" || true
hits="$(wc -l <"${d}/hit.txt" | tr -d ' ')"
if [ "${hits}" -lt 1 ]; then
  echo "NG: 通っていた と session-handoff/s1-c2 をどちらも含む行が無い" >&2
  fail=1
else
  if grep -q -F -e 'session-handoff/s2-c1' -e 'session-handoff/s1-c1' "${d}/hit.txt"; then
    echo "NG: 通っていた の行に session-handoff/s2-c1 か session-handoff/s1-c1 がある:" >&2
    cat "${d}/hit.txt" >&2
    fail=1
  else
    echo "OK: 通っていた の行に session-handoff/s1-c2 があり、s2-c1 と s1-c1 は無い"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
fi
exit "${fail}"
