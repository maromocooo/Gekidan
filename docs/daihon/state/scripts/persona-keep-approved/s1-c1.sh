#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s1-c1
# def-hash: sha256:f88bf24bfaf0c81c9e6eb57385456f1c6031a3f63ad92c0bff6054d756da26fa
# Sakka のスキルに、承認済みのペルソナを書き換えない決まりがあるかを grep で確かめる。

f="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

out="$(grep -n 'ペルソナ' "${f}")"
fail=0

# 引数の語をすべて含む行が out に 1 行以上あるか
has_line() {
  local lines="${out}"
  local w
  for w in "$@"; do
    lines="$(printf '%s\n' "${lines}" | grep -F -- "${w}")"
  done
  [ -n "${lines}" ]
}

check() {
  local label="$1"
  shift
  if ! has_line "$@"; then
    echo "NG: grep の出力に ${label} を含む行が無い"
    fail=1
  fi
}

check "「承認済みのペルソナ」「新しい種類の使い手」「書き換えない」" '承認済みのペルソナ' '新しい種類の使い手' '書き換えない'
check "「承認済みのペルソナ」「目的」「シナリオの行」" '承認済みのペルソナ' '目的' 'シナリオの行'
check "「承認済みのペルソナ」「質問」「変えてよい」" '承認済みのペルソナ' '質問' '変えてよい'
check "「まだ承認されていないペルソナ」「直してよい」" 'まだ承認されていないペルソナ' '直してよい'
check "「代理」「承認」「自分の端末」" '代理' '承認' '自分の端末'

exit "${fail}"
