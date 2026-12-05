#!/usr/bin/env bash
# daihon-check: summary-no-commit/s1-c2
# def-hash: sha256:c2a02d0dd40dcdf658e059de43ac0fd6304c8ae50719f981d7880f5949737c1c
# commit が無いリポジトリで sakka summary --since HEAD が空の台本と比べて + で出すか確かめる
set -u

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "sakka か Daihon/examples/v2 が無いので実行できない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/try-nocommit"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2/." "${W}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}" && git init -q || { echo "NG: git init に失敗した"; exit 1; }

# s1-c1 の操作（同じ $W で続けて行う前提をそろえる。結果はここでは確かめない）
PATH="${ROOT}/.tools/bin:${PATH}" sakka summary --root . > "${W}/s1.txt" 2>&1
echo $? > "${W}/s1.code"

# s1-c2 の操作
PATH="${ROOT}/.tools/bin:${PATH}" sakka summary --root . --since HEAD > "${W}/s2.txt" 2>&1
echo $? > "${W}/s2.code"

fail=0
code="$(tr -d '[:space:]' < "${W}/s2.code")"
if [ "${code}" != "0" ]; then
  echo "NG: s2.code が 0 でない（${code}）: $(head -n 1 "${W}/s2.txt")"
  fail=1
fi
for id in session-start session-archive; do
  if ! grep -q "^+ ${id} " "${W}/s2.txt"; then
    echo "NG: s2.txt に行頭が「+ ${id} 」の行が無い"
    fail=1
  fi
done
if ! grep 'commit' "${W}/s2.txt" | grep -q '空'; then
  echo "NG: s2.txt に commit と「空」を 1 行に含む行が無い"
  fail=1
fi
if grep -q 'エラー' "${W}/s2.txt"; then
  echo "NG: s2.txt に「エラー」を含む行がある: $(grep -m 1 'エラー' "${W}/s2.txt")"
  fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
exit 0
