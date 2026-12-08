#!/usr/bin/env bash
# daihon-check: approve-commit/s3-c2
# def-hash: sha256:e46ec5a331cc7af392d1bc52754dd4ba90ea41a10fdbfbc7fb0ebeded7def342
# 承認の記録を commit する処理が CLI 側にあり共通クレートに無いこと、README の記述を確かめる。

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

fail=0

# 1 つ目: CLI 側に fn commit_approval がある
grep -c 'fn commit_approval' Daihon/src/approve_commit.rs > "${d}/cli.txt" 2>&1
cli=$?
n="$(head -n 1 "${d}/cli.txt")"
if [ "${cli}" -ne 0 ]; then
  echo "NG: grep -c 'fn commit_approval' Daihon/src/approve_commit.rs の終了コードが ${cli}（0 でない）"
  fail=1
elif ! printf '%s' "${n}" | grep -Eq '^[0-9]+$' || [ "${n}" -lt 1 ]; then
  echo "NG: fn commit_approval の数が 1 以上でない（${n}）"
  fail=1
fi

# 2 つ目: 共通クレートに commit_approval / approve_commit が無い
grep -rln -e 'commit_approval' -e 'approve_commit' Daihon/crates/daihon-core > "${d}/core.txt" 2>/dev/null
core=$?
if [ "${core}" -ne 1 ]; then
  echo "NG: daihon-core を grep した終了コードが ${core}（1 でない）"
  fail=1
fi
if [ -s "${d}/core.txt" ]; then
  echo "NG: daihon-core に commit_approval か approve_commit がある: $(tr '\n' ' ' < "${d}/core.txt")"
  fail=1
fi

# README の記述
for f in Daihon/README.md Daihon/README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  for s in '[commit]' 'approvals = true' 'daihon approve'; do
    if ! grep -qF -e "${s}" "${f}"; then
      echo "NG: ${f} に「${s}」が無い"
      fail=1
    fi
  done
done

# 英語の README のコードブロックの外にひらがな・カタカナが無い
if [ -f Daihon/README.md ]; then
  perl -CSD -ne 'if (/^```/) { $in = !$in; next } print "$.: $_" if !$in && /[\x{3040}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/' Daihon/README.md > "${d}/kana.txt"
  if [ -s "${d}/kana.txt" ]; then
    echo "NG: Daihon/README.md のコードブロックの外にひらがなかカタカナがある（行 $(cut -d: -f1 "${d}/kana.txt" | tr '\n' ' ')）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
