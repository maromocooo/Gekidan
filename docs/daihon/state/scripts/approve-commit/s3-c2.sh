#!/usr/bin/env bash
# daihon-check: approve-commit/s3-c2
# def-hash: sha256:80936afce91929d77568950a948cc118644a8aa139ae1e7569c45db02e3f3f2e
# Kantoku と Sakka の daihon-core の rev が同じで、そこから共通の部品が変わっておらず、
# README（英語・日本語）に設定の書き方があり、英語の README のコードブロックの外に仮名が無いことを確かめる。
set -u

ng=0
fail() { echo "NG: $*"; ng=1; }

read_rev() {
  grep -E '^[[:space:]]*daihon-core[[:space:]]*=' "$1" | head -n 1 | sed -n 's/.*rev[[:space:]]*=[[:space:]]*"\([^"]*\)".*/\1/p'
}

for f in Kantoku/crates/kantoku-core/Cargo.toml Sakka/Cargo.toml Daihon/README.md Daihon/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

rev_k="$(read_rev Kantoku/crates/kantoku-core/Cargo.toml)"
rev_s="$(read_rev Sakka/Cargo.toml)"
if [ -z "${rev_k}" ] || [ -z "${rev_s}" ]; then
  echo "NG: daihon-core の行から rev を読めない（kantoku=${rev_k} sakka=${rev_s}）"
  exit 1
fi
if [ "${rev_k}" != "${rev_s}" ]; then
  fail "2 つの rev が違う（kantoku=${rev_k} sakka=${rev_s}）"
fi

git -C Daihon diff --quiet "${rev_k}" -- crates/daihon-core docs/scenario-format.md
d=$?
echo "d=${d}"
if [ "${d}" -ne 0 ]; then
  fail "rev ${rev_k} から crates/daihon-core か docs/scenario-format.md が変わっている（d=${d}）"
fi

for r in Daihon/README.md Daihon/README.ja.md; do
  grep -qF '[commit]' "${r}" || fail "${r} に [commit] が無い"
  grep -qF 'approvals = true' "${r}" || fail "${r} に approvals = true が無い"
  grep -qF 'daihon approve' "${r}" || fail "${r} に daihon approve が無い"
done

kana="$(perl -CSD -ne '
  if (/^```/) { $in = !$in; next; }
  next if $in;
  if (/[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) { print "$.: $_"; }
' Daihon/README.md)"
perl_rc=$?
if [ "${perl_rc}" -ne 0 ]; then
  echo "NG: Daihon/README.md の仮名の検査を実行できない（perl の終了コード ${perl_rc}）"
  exit 1
fi
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1)"
  fail "Daihon/README.md のコードブロックの外にひらがなかカタカナがある（行 ${first}）"
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: rev=${rev_k} d=0、README 2 つに設定の書き方があり、英語の README のコードブロックの外に仮名は無い"
exit 0
