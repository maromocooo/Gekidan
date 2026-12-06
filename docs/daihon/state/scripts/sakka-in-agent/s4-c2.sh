#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s4-c2
# def-hash: sha256:63951545592076e532d4f20d0329e82921905cbe41ac36d9d4a8891104290c98
# Sakka の README（英語と日本語）に sakka brief などの語があり、
# 英語の README のコードブロックの外にひらがなとカタカナが無いことを確かめる。
set -u

en="Sakka/README.md"
ja="Sakka/README.ja.md"
fail=0

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので、ひらがなとカタカナを調べられない"
  exit 77
fi

for f in "${en}" "${ja}"; do
  for t in 'sakka brief' 'sakka sessions' 'sakka-questions' 'SAKKA_AGENT_ONESHOT_CMD' '"questions"' '"changes"' '"commit"'; do
    if ! grep -qF -- "${t}" "${f}"; then
      echo "NG: ${f} に ${t} が無い"
      fail=1
    fi
  done
done

# コードブロック（``` か ~~~ で囲んだ部分）の外の行で、ひらがな・カタカナを探す
kana="$(perl -CSD -ne '
  if (/^\s*(```|~~~)/) { $in = !$in; next }
  print "$.: $_" if !$in && /[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
' "${en}")"
if [ -n "${kana}" ]; then
  first="$(printf '%s\n' "${kana}" | head -n 1)"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${first}）"
  fail=1
fi

exit "${fail}"
