#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s3-c1
# def-hash: sha256:20f26ae2ffbda7df2399e85bba3e0e9d179700af59783f1fd86f5b0b2d53fe42
# Kantoku/README.md に、食い違うチェックの書き方・違う/同じ食い違いの回し先・
# 判断のカードから順番待ちに戻す選択肢が書いてあるかを確かめる。
set -u
f="Kantoku/README.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi
rc=0
ng() { echo "NG: $1"; rc=1; }
has() { grep -F -q -- "$1" "${f}"; }
hasi() { grep -E -i -q -- "$1" "${f}"; }

# 1. 原因が「台本」の行に食い違うチェックの id を書く書き方
if ! grep -E -q 'KANTOKU_CAUSE: *(台本（食い違うチェック: *s[0-9]+-c[0-9]+|script \(checks: *s[0-9]+-c[0-9]+)' "${f}"; then
  ng "原因が「台本」の行に食い違うチェックの id を書く書き方が無い"
fi

# 2. [declined] で戻ったあとの「台本」の報告の回し先
if ! has '[declined]'; then
  ng "[declined] で戻ったあとの扱いが書いていない"
fi
# 前と 1 つも重ならなければ Sakka に（違う食い違い）
if ! grep -E -i -q "share none.*(Sakka's triage|Sakka)" "${f}"; then
  ng "食い違うチェックが前と 1 つも重ならなければ Sakka に回ることが書いていない"
fi
if ! hasi 'different mismatch'; then
  ng "前と重ならないものを違う食い違いとして扱うことが書いていない"
fi
# 重なる、または書かれていなければオーナーに
if ! grep -E -i -q 'share at least one.*owner|at least one check.*owner' "${f}"; then
  ng "食い違うチェックが前と重なるときにオーナーに回ることが書いていない"
fi
if ! grep -E -i -q 'names no checks.*owner|no checks.*goes to the owner' "${f}"; then
  ng "食い違うチェックが書かれていないときにオーナーに回ることが書いていない"
fi

# 3. オーナーの判断待ちは、ページの判断のカードの「修正ループの順番待ちに戻す」で戻せる
if ! grep -E -i -q 'wait(s|ing)? for the owner.*decision card.*修正ループの順番待ちに戻す|修正ループの順番待ちに戻す.*decision card' "${f}"; then
  if ! has '修正ループの順番待ちに戻す'; then
    ng "「修正ループの順番待ちに戻す」の選択肢が書いていない"
  else
    ng "オーナーの判断待ちのものをページの判断のカードから戻せることが書いていない"
  fi
fi
if ! grep -E -i -q '修正ループの順番待ちに戻す.*(back into the fix queue|fix queue)' "${f}"; then
  ng "「修正ループの順番待ちに戻す」で修正ループの順番待ちに戻ることが書いていない"
fi

exit "${rc}"
