#!/usr/bin/env bash
# daihon-check: gekidan-ci/s1-c2
# def-hash: sha256:a3f48159eea49b3fec06f9a1b24140ff1b258784a8003401fff055ca8646fe45
# af219e4 の README.md・README.ja.md と今の README の、scripts/build-tools.sh を含む最初のコードブロックの中身を比べる
set -u

base="af219e4"

if ! git cat-file -e "${base}^{commit}" 2>/dev/null; then
  echo "commit ${base} がこの clone に無いので比べられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 標準入力から、scripts/build-tools.sh を含む最初の ``` で囲まれたコードブロックの中身を出す
extract() {
  awk '
    BEGIN { inb = 0; buf = ""; hit = 0 }
    /^[[:space:]]*```/ {
      if (inb == 0) { inb = 1; buf = ""; hit = 0; next }
      else {
        if (hit) { printf "%s", buf; found = 1; exit }
        inb = 0; next
      }
    }
    {
      if (inb) {
        buf = buf $0 "\n"
        if (index($0, "scripts/build-tools.sh") > 0) hit = 1
      }
    }
    END { if (!found) exit 3 }
  '
}

fail=0
for f in README.md README.ja.md; do
  if ! git show "${base}:${f}" > "${d}/old-${f}" 2>/dev/null; then
    echo "NG: ${base} に ${f} が無い"
    fail=1; continue
  fi
  if [ ! -f "${f}" ]; then
    echo "NG: 今の ${f} が無い"
    fail=1; continue
  fi
  if ! extract < "${d}/old-${f}" > "${d}/old-block-${f}"; then
    echo "NG: ${base} の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    fail=1; continue
  fi
  if ! extract < "${f}" > "${d}/new-block-${f}"; then
    echo "NG: 今の ${f} に scripts/build-tools.sh を含むコードブロックが無い"
    fail=1; continue
  fi
  if cmp -s "${d}/old-block-${f}" "${d}/new-block-${f}"; then
    echo "OK: ${f} の scripts/build-tools.sh を含む最初のコードブロックは ${base} と同じ"
  else
    echo "NG: ${f} の scripts/build-tools.sh を含む最初のコードブロックが ${base} と違う"
    diff "${d}/old-block-${f}" "${d}/new-block-${f}" || true
    fail=1
  fi
done

exit "${fail}"
