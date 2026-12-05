#!/usr/bin/env bash
# daihon-check: summary-no-commit/s2-c1
# def-hash: sha256:9366b73901732cb1ce9f5eebc07ea961144212bf3faab82beaf5b2d39747d7a2
# commit が無いリポジトリで daihon diff（--since なし・--since HEAD）が空の台本と比べて全部を + で出すか確かめる
set -u

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "daihon か Daihon/examples/v2 が無いので実行できない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/try-nocommit"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2/." "${W}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}" && git init -q || { echo "NG: git init に失敗した"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" daihon diff > "${W}/d1.txt" 2>&1
echo $? > "${W}/d1.code"
PATH="${ROOT}/.tools/bin:${PATH}" daihon diff --since HEAD > "${W}/d2.txt" 2>&1
echo $? > "${W}/d2.code"

fail=0
for n in d1 d2; do
  code="$(tr -d '[:space:]' < "${W}/${n}.code")"
  if [ "${code}" != "0" ]; then
    echo "NG: ${n}.code が 0 でない（${code}）: $(head -n 1 "${W}/${n}.txt")"
    fail=1
  fi
  for id in session-start session-handoff done-notify hotkey-resume session-archive; do
    if ! grep -q "^+ ${id} " "${W}/${n}.txt"; then
      echo "NG: ${n}.txt に行頭が「+ ${id} 」の行が無い"
      fail=1
    fi
  done
  if ! grep 'commit' "${W}/${n}.txt" | grep -q '空'; then
    echo "NG: ${n}.txt に commit と「空」を 1 行に含む行が無い"
    fail=1
  fi
  if grep -q 'エラー' "${W}/${n}.txt"; then
    echo "NG: ${n}.txt に「エラー」を含む行がある: $(grep -m 1 'エラー' "${W}/${n}.txt")"
    fail=1
  fi
done

[ "${fail}" -eq 0 ] || exit 1
exit 0
