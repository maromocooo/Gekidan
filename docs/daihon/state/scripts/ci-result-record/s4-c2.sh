#!/usr/bin/env bash
# daihon-check: ci-result-record/s4-c2
# def-hash: sha256:97b79826628f640f02bd0b53539d16710f9dd49dd7244d5990c68ceccaf1d61a
# README（英語と日本語）に CI の記録の口が載っていて、英語の README のコードブロックの外にかなが無く、
# daihon-core の src の下に run_checked を含むファイルがあることを確かめる。
set -u

en="Daihon/README.md"
ja="Daihon/README.ja.md"
src="Daihon/crates/daihon-core/src"
fail=0

for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  for needle in "daihon ci record" "--ci-run" "test result:"; do
    if ! grep -qF -- "${needle}" "${f}"; then
      echo "NG: ${f} に ${needle} が無い"
      fail=1
    fi
  done
done

if [ -f "${en}" ]; then
  # フェンス（``` か ~~~）で囲まれたコードブロックの外の行から、ひらがな・カタカナ（半角カナを含む）を探す
  kana_lines="$(perl -CSD -ne '
    if (/^\s*(```|~~~)/) { $in = !$in; next; }
    next if $in;
    print "$.: $_" if /[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/;
  ' "${en}")"
  if [ -n "${kana_lines}" ]; then
    first="$(printf '%s\n' "${kana_lines}" | head -n 1)"
    echo "NG: ${en} のコードブロックの外にかながある（${first}）"
    fail=1
  fi
fi

if [ ! -d "${src}" ]; then
  echo "NG: ${src} が無い"
  fail=1
elif ! grep -rqF -- "run_checked" "${src}"; then
  echo "NG: ${src} の下に run_checked を含むファイルが無い"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: README の 2 つに daihon ci record・--ci-run・test result: があり、英語の README のコードブロックの外にかなが無く、daihon-core に run_checked がある"
exit 0
