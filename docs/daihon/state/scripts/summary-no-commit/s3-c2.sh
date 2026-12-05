#!/usr/bin/env bash
# daihon-check: summary-no-commit/s3-c2
# def-hash: sha256:2dcf9c4eb2179267ebafab25e5cc2b125e1a4cd5e5ccd98ed9c36899eb058092
# commit したあとのリポジトリでも、無い名前の比べる相手（no-such-ref）を渡すと sakka summary も daihon diff もエラーで終わるか確かめる
set -u

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ] || [ ! -x "${ROOT}/.tools/bin/daihon" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "sakka・daihon か Daihon/examples/v2 が無いので実行できない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/try-nocommit"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2/." "${W}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}" && git init -q || { echo "NG: git init に失敗した"; exit 1; }

# 前のステップと同じく commit が無い状態で s3-c1 の 2 つを打ってから（同じ $W の続き）、commit する
PATH="${ROOT}/.tools/bin:${PATH}" sakka summary --root . --since no-such-ref > "${W}/n1.txt" 2>&1
echo $? > "${W}/n1.code"
PATH="${ROOT}/.tools/bin:${PATH}" daihon diff --since no-such-ref > "${W}/n2.txt" 2>&1
echo $? > "${W}/n2.code"

if ! { git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base; } > "${d}/commit.log" 2>&1; then
  echo "NG: git add / commit に失敗した: $(head -n 1 "${d}/commit.log")"
  exit 1
fi

PATH="${ROOT}/.tools/bin:${PATH}" sakka summary --root . --since no-such-ref > "${W}/n3.txt" 2>&1
echo $? > "${W}/n3.code"
PATH="${ROOT}/.tools/bin:${PATH}" daihon diff --since no-such-ref > "${W}/n4.txt" 2>&1
echo $? > "${W}/n4.code"

fail=0
for n in n3 n4; do
  code="$(tr -d '[:space:]' < "${W}/${n}.code")"
  if [ "${code}" = "0" ]; then
    echo "NG: ${n}.code が 0 になった（エラーで終わらない）"
    fail=1
  fi
  if ! grep -q 'no-such-ref' "${W}/${n}.txt"; then
    echo "NG: ${n}.txt に no-such-ref を含む行が無い: $(head -n 1 "${W}/${n}.txt")"
    fail=1
  fi
  if grep -q '^+ ' "${W}/${n}.txt"; then
    echo "NG: ${n}.txt に行頭が「+ 」の行がある: $(grep -m 1 '^+ ' "${W}/${n}.txt")"
    fail=1
  fi
done

[ "${fail}" -eq 0 ] || exit 1
exit 0
