#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s5-c2
# def-hash: sha256:e1f9b41bb479d5b3e67db6dd335ab92c0bff49ee7b81a7d4701c908018f1ea98
# Daihon/examples を一時フォルダに写し、v1 シナリオの front matter に入れ子のキー extra を足して
# daihon migrate → daihon validate を実行し、入れ子の値がそのまま移ることと、
# validate に V2-LAYOUT-VERSION・V2-PERSONA-FM・V2-DETAIL-FM が無いことを確かめる。
set -u

root="$(pwd)"

# 道具の実行ファイル: このリポジトリでビルドしたものを先に、無ければ PATH から
if [ -x "${root}/Daihon/target/release/daihon" ]; then
  daihon="${root}/Daihon/target/release/daihon"
elif command -v daihon >/dev/null 2>&1; then
  daihon="$(command -v daihon)"
else
  echo "daihon の実行ファイルが無いので実行できない"
  exit 77
fi

if [ ! -d "${root}/Daihon/examples" ]; then
  echo "NG: Daihon/examples が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp -R "${root}/Daihon/examples/." "${d}/"
src="${d}/scenarios/02-sample-project-workflow.md"
if [ ! -f "${src}" ]; then
  echo "NG: 写しに scenarios/02-sample-project-workflow.md が無い"
  exit 1
fi

# front matter の閉じの --- の直前に extra を足す
awk '
  BEGIN { n = 0 }
  /^---[[:space:]]*$/ {
    n++
    if (n == 2) {
      print "extra:"
      print "  owner: testbed"
      print "  labels:"
      print "    - a"
      print "    - b"
    }
  }
  { print }
' "${src}" > "${d}/tmp-src.md" && mv "${d}/tmp-src.md" "${src}"

if ! grep -q '^extra:' "${src}"; then
  echo "NG: 写しの front matter に extra を足せなかった"
  exit 1
fi

fail=0

cd "${d}" || exit 1

"${daihon}" migrate --project try-yaml > "${d}/migrate.out" 2>&1
mcode=$?
if [ "${mcode}" -ne 0 ]; then
  echo "NG: daihon migrate の終了コードが ${mcode}（0 ではない）"
  cat "${d}/migrate.out"
  fail=1
else
  echo "OK: daihon migrate の終了コードが 0"
fi

out="daihon/scenarios/sample-project-workflow.md"
if [ ! -f "${out}" ]; then
  echo "NG: ${out} ができていない"
  fail=1
else
  # front matter（最初の --- と次の --- のあいだ）を取り出す
  awk '
    /^---[[:space:]]*$/ { n++; if (n >= 2) exit; next }
    n == 1 { print }
  ' "${out}" > "${d}/fm.txt"

  # extra: の行の下の、字下げされた行（次の字下げの無い行まで）を取り出す
  awk '
    inblk == 1 {
      if ($0 ~ /^[ \t]+[^ \t]/) { print; next }
      if ($0 ~ /^[ \t]*$/) { next }
      inblk = 2
    }
    inblk == 0 && $0 ~ /^extra:[ \t]*$/ { inblk = 1 }
  ' "${d}/fm.txt" > "${d}/extra.txt"

  if ! grep -q '^extra:[[:space:]]*$' "${d}/fm.txt"; then
    echo "NG: ${out} の front matter に extra: の行が無い"
    fail=1
  else
    if grep -Eq '^[[:space:]]+owner:[[:space:]]+testbed[[:space:]]*$' "${d}/extra.txt"; then
      echo "OK: extra: の下に字下げされて owner: testbed がある"
    else
      echo "NG: extra: の下に字下げされた owner: testbed が無い"
      fail=1
    fi

    # a・b の並び（ブロックの - a → - b の順、または流れ形式の [a, b]）
    seq_ok="$(awk '
      /^[ \t]+-[ \t]+a[ \t]*$/ { if (!sa) sa = NR }
      /^[ \t]+-[ \t]+b[ \t]*$/ { if (sa && !sb) sb = NR }
      /^[ \t]+.*\[[ \t]*a[ \t]*,[ \t]*b[ \t]*\][ \t]*$/ { fl = 1 }
      END { if ((sa && sb) || fl) print "yes"; else print "no" }
    ' "${d}/extra.txt")"
    if [ "${seq_ok}" = "yes" ]; then
      echo "OK: extra: の下に字下げされて a・b の並びがある"
    else
      echo "NG: extra: の下に字下げされた a・b の並びが無い"
      fail=1
    fi
  fi
  if [ "${fail}" -ne 0 ]; then
    echo "--- できた front matter ---"
    cat "${d}/fm.txt"
  fi
fi

"${daihon}" validate > "${d}/validate.out" 2>&1
vcode=$?
echo "daihon validate の終了コード: ${vcode}"
for code in V2-LAYOUT-VERSION V2-PERSONA-FM V2-DETAIL-FM; do
  if grep -q "${code}" "${d}/validate.out"; then
    echo "NG: validate の指摘に ${code} がある"
    grep "${code}" "${d}/validate.out"
    fail=1
  else
    echo "OK: validate の指摘に ${code} が無い"
  fi
done

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "通った"
exit 0
