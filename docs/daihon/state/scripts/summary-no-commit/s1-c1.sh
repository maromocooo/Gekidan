#!/usr/bin/env bash
# daihon-check: summary-no-commit/s1-c1
# def-hash: sha256:80b469f75b095fdb233587091ad8af0841eb5d73f0cf07057497d300f298be36
# commit が無いリポジトリで sakka summary（--since なし）が空の台本と比べて全部を + で出すか確かめる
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

PATH="${ROOT}/.tools/bin:${PATH}" sakka summary --root . > "${W}/s1.txt" 2>&1
echo $? > "${W}/s1.code"

fail=0
code="$(tr -d '[:space:]' < "${W}/s1.code")"
if [ "${code}" != "0" ]; then
  echo "NG: s1.code が 0 でない（${code}）: $(head -n 1 "${W}/s1.txt")"
  fail=1
fi
for id in session-start session-handoff done-notify hotkey-resume session-archive; do
  if ! grep -q "^+ ${id} " "${W}/s1.txt"; then
    echo "NG: s1.txt に行頭が「+ ${id} 」の行が無い"
    fail=1
  fi
done
if ! grep 'commit' "${W}/s1.txt" | grep -q '空'; then
  echo "NG: s1.txt に commit と「空」を 1 行に含む行が無い"
  fail=1
fi
if grep -q 'エラー' "${W}/s1.txt"; then
  echo "NG: s1.txt に「エラー」を含む行がある: $(grep -m 1 'エラー' "${W}/s1.txt")"
  fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
exit 0
