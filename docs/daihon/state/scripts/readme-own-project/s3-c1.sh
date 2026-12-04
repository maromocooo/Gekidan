#!/usr/bin/env bash
# daihon-check: readme-own-project/s3-c1
# def-hash: sha256:8bc0f06e967f746b1c28ce90e4516d47d9cb83a4175690c68376a36dfc5649b9
# README.ja.md が README.md と同じコマンド・同じ名前を持ち、Quick start の次の節の最後の項目に日付があることを確かめる。
set -u

for f in README.md README.ja.md; do
  [ -f "${f}" ] || { echo "${f} がありません"; exit 1; }
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# Quick start の次の "## " 見出しの節を取り出す
next_after_quick() {
  awk '
    /^## / { if (inq) { inq=0; innext=1; print; next }
             if (innext) exit
             if ($0 ~ /^## Quick start[[:space:]]*$/) { inq=1 } ; next }
    innext { print }
  ' "$1"
}

# 節の中のコードブロックの中身（注釈と行末の空白を除く。ブロックの境目に印を入れる）
code_lines() {
  awk '
    /^[[:space:]]*(```|~~~)/ { if (incode) { incode=0; print "@@END@@" } else { incode=1; print "@@BEGIN@@" } ; next }
    incode { line=$0; sub(/[[:space:]]#.*$/, "", line); sub(/[[:space:]]+$/, "", line); print line }
  ' "$1"
}

next_after_quick README.md > "${d}/en_next.md"
next_after_quick README.ja.md > "${d}/ja_next.md"
[ -s "${d}/en_next.md" ] || { echo "README.md に Quick start の次の節がありません"; exit 1; }
[ -s "${d}/ja_next.md" ] || { echo "README.ja.md に Quick start の次の節がありません"; exit 1; }
echo "README.md の節: $(head -n 1 "${d}/en_next.md")"
echo "README.ja.md の節: $(head -n 1 "${d}/ja_next.md")"

code_lines "${d}/en_next.md" > "${d}/en_code.txt"
code_lines "${d}/ja_next.md" > "${d}/ja_code.txt"
if ! grep -q '@@BEGIN@@' "${d}/en_code.txt"; then
  ng "README.md の Quick start の次の節にコードブロックがありません"
elif ! grep -q '@@BEGIN@@' "${d}/ja_code.txt"; then
  ng "README.ja.md の Quick start の次の節にコードブロックがありません"
elif ! diff "${d}/en_code.txt" "${d}/ja_code.txt" > "${d}/code.diff"; then
  ng "Quick start の次の節のコードブロックが食い違います"
  cat "${d}/code.diff"
fi

# 節を取り出す
# Quick start の次の節のコードブロックの外のインラインコードの名前の集まり
outside_codes() {
  awk '
    /^[[:space:]]*(```|~~~)/ { incode = !incode; next }
    !incode { print }
  ' "$1" | grep -oE '`[^`]+`' | sort -u || true
}
outside_codes "${d}/en_next.md" > "${d}/en_next_codes.txt"
outside_codes "${d}/ja_next.md" > "${d}/ja_next_codes.txt"
echo "Quick start の次の節のコードブロックの外のインラインコード（README.md）: $(tr '\n' ' ' < "${d}/en_next_codes.txt")"
if ! diff "${d}/en_next_codes.txt" "${d}/ja_next_codes.txt" > "${d}/next_codes.diff"; then
  ng "Quick start の次の節のコードブロックの外のインラインコードの名前の集まりが違います"
  cat "${d}/next_codes.diff"
fi

section() {
  awk -v h="$2" '
    /^## / { if (f) exit; s=$0; sub(/[[:space:]]+$/, "", s); if (s == "## " h) f=1; next }
    f { print }
  ' "$1"
}

# コードブロックの外の箇条書きの並び（入れ子・字下げの行は直前の項目に含める）
# 出力: 並びの番号<TAB>項目の番号<TAB>項目の文
list_items() {
  awk '
    function flush_item() { if (item != "") { print g "\t" n "\t" item; item="" } }
    /^[[:space:]]*(```|~~~)/ { flush_item(); ingrp=0; incode = !incode; next }
    incode { next }
    /^- / { if (!ingrp) { g++; n=0; ingrp=1 } flush_item(); n++; item=$0; next }
    /^[[:space:]]*$/ { flush_item(); ingrp=0; next }
    /^[[:space:]]+/ { if (ingrp) { item = item " " $0 } ; next }
    { flush_item(); ingrp=0 }
    END { flush_item() }
  ' "$1"
}

# README.ja.md の Quick start の次の節の、箇条書きの最後の項目に 2026-12-04 がある
list_items "${d}/ja_next.md" > "${d}/ja_next_items.tsv"
ja_last="$(tail -n 1 "${d}/ja_next_items.tsv" | cut -f3-)"
if [ -z "${ja_last}" ]; then
  ng "README.ja.md の Quick start の次の節に箇条書きがありません"
elif ! printf '%s\n' "${ja_last}" | grep -qF '2026-12-04'; then
  ng "README.ja.md の Quick start の次の節の箇条書きの最後の項目に 2026-12-04 がありません"
else
  echo "README.ja.md の Quick start の次の節の最後の項目に 2026-12-04 がある"
fi

section README.md "Project status" > "${d}/en_status.md"
section README.ja.md "いまの段階" > "${d}/ja_status.md"
[ -s "${d}/en_status.md" ] || { echo "README.md に ## Project status の節がありません"; exit 1; }
[ -s "${d}/ja_status.md" ] || { echo "README.ja.md に ## いまの段階 の節がありません"; exit 1; }

list_items "${d}/en_status.md" > "${d}/en_items.tsv"
list_items "${d}/ja_status.md" > "${d}/ja_items.tsv"
en_groups="$(cut -f1 "${d}/en_items.tsv" | sort -u | grep -c . || true)"
ja_groups="$(cut -f1 "${d}/ja_items.tsv" | sort -u | grep -c . || true)"
echo "並びの数: README.md ${en_groups} / README.ja.md ${ja_groups}"
if [ "${en_groups}" != "2" ]; then
  ng "README.md の Project status のコードブロックの外の箇条書きの並びが ${en_groups} 個（2 個のはず）"
fi
if [ "${ja_groups}" != "2" ]; then
  ng "README.ja.md のいまの段階のコードブロックの外の箇条書きの並びが ${ja_groups} 個（2 個のはず）"
fi
if [ "${en_groups}" = "2" ] && [ "${ja_groups}" = "2" ]; then
  for gi in 1 2; do
    en_n="$(awk -F'\t' -v g="${gi}" '$1==g' "${d}/en_items.tsv" | wc -l | tr -d ' ')"
    ja_n="$(awk -F'\t' -v g="${gi}" '$1==g' "${d}/ja_items.tsv" | wc -l | tr -d ' ')"
    echo "${gi} 個目の並びの項目の数: README.md ${en_n} / README.ja.md ${ja_n}"
    [ "${en_n}" = "${ja_n}" ] || ng "${gi} 個目の並びの項目の数が違います（README.md ${en_n}、README.ja.md ${ja_n}）"
    awk -F'\t' -v g="${gi}" '$1==g {print $3}' "${d}/en_items.tsv" | grep -oE '`[^`]+`' | sort -u > "${d}/en_codes${gi}.txt" || true
    awk -F'\t' -v g="${gi}" '$1==g {print $3}' "${d}/ja_items.tsv" | grep -oE '`[^`]+`' | sort -u > "${d}/ja_codes${gi}.txt" || true
    echo "${gi} 個目の並びのインラインコード: $(tr '\n' ' ' < "${d}/en_codes${gi}.txt")"
    if ! diff "${d}/en_codes${gi}.txt" "${d}/ja_codes${gi}.txt" > "${d}/codes${gi}.diff"; then
      ng "${gi} 個目の並びのインラインコードの名前の集まりが違います"
      cat "${d}/codes${gi}.diff"
    fi
  done
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: README.ja.md は README.md と同じコマンド・同じ名前の並びを持ち、最後の項目に 2026-12-04 がある"
exit 0
