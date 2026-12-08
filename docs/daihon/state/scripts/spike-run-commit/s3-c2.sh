#!/usr/bin/env bash
# daihon-check: spike-run-commit/s3-c2
# def-hash: sha256:55801833ca09dec1a3b8e1ea1228c387ff4f0f49859496349b7a089d4d1c8e42
# Kantoku の README（英語・日本語）に spike の commit の設定の説明があり、
# 英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
rc=0

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

for f in "${en}" "${ja}"; do
  for p in '[commit]' 'spikes = true' 'kantoku spike run' 'prototypes/'; do
    if ! grep -qF -- "${p}" "${f}"; then
      echo "NG: ${f} に「${p}」が無い"
      rc=1
    fi
  done
done

if ! command -v perl > /dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

# コードブロック: 行頭（字下げのみ許す）のバッククォート 3 つで開いて閉じる所。
# その外の行で、ひらがな・カタカナ（半角カタカナを含む）を探す。
hits="$(perl -CSD -ne '
  if (/^[ \t]*```/) { $in = !$in; next; }
  next if $in;
  if (/[\x{3041}-\x{3096}\x{309D}-\x{309F}\x{30A1}-\x{30FA}\x{30FC}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) {
    chomp; print "$.: $_\n";
  }
' "${en}")"
if [ -n "${hits}" ]; then
  first="$(printf '%s\n' "${hits}" | head -n 1)"
  n="$(printf '%s\n' "${hits}" | wc -l | tr -d ' ')"
  echo "NG: ${en} のコードブロックの外にひらがなかカタカナがある（${n} 行。最初: ${first}）"
  rc=1
fi

exit "${rc}"
