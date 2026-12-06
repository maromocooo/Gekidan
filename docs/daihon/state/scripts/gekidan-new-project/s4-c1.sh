#!/usr/bin/env bash
# daihon-check: gekidan-new-project/s4-c1
# def-hash: sha256:dc545dac15988d33c5a09138172b90b3843273efe55ca6d5f9f71da504e00a3d
# README.md と README.ja.md の、`gekidan status` を含む節（`## ` 見出しの範囲）に
# gekidan new・--name・--title・--agent・GitHub があり、
# README.md のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

command -v perl >/dev/null 2>&1 || { echo "perl が無いので確かめられない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0

for f in README.md README.ja.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  # `## ` 見出しごとに節を切り出す（### は節の中に含める）。
  rm -f "${d}"/sec.*
  awk -v dir="${d}" '
    /^## / { n++ }
    n > 0 { print > (dir "/sec." n) }
  ' "${f}"
  found_status=0
  ok=0
  missing_report=""
  for s in "${d}"/sec.*; do
    [ -f "${s}" ] || continue
    grep -qF 'gekidan status' "${s}" || continue
    found_status=1
    missing=""
    for t in 'gekidan new' '--name' '--title' '--agent' 'GitHub'; do
      grep -qF -- "${t}" "${s}" || missing="${missing} ${t}"
    done
    if [ -z "${missing}" ]; then
      ok=1
    else
      missing_report="$(head -n 1 "${s}") に無い:${missing}"
    fi
  done
  if [ "${found_status}" -eq 0 ]; then
    echo "NG: ${f} に gekidan status を含む ## 節が無い"
    fail=1
  elif [ "${ok}" -eq 0 ]; then
    echo "NG: ${f} の gekidan status を含む節 ${missing_report}"
    fail=1
  fi
done

if [ -f README.md ]; then
  # フェンス（``` または ~~~）で囲まれたコードブロックの外の行から、ひらがな・カタカナを探す。
  bad="$(perl -CSD -ne '
    if (/^\s*(```|~~~)/) { $in = !$in; next; }
    next if $in;
    if (/[\x{3040}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9F}]/) {
      chomp; print "$.: $_\n";
    }
  ' README.md)"
  if [ -n "${bad}" ]; then
    first="$(printf '%s\n' "${bad}" | head -n 1)"
    echo "NG: README.md のコードブロックの外にひらがなかカタカナがある（${first}）"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: README.md と README.ja.md の gekidan status の節に gekidan new・--name・--title・--agent・GitHub があり、README.md のコードブロックの外にかなは無い"
exit 0
