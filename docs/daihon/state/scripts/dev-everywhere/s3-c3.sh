#!/usr/bin/env bash
# daihon-check: dev-everywhere/s3-c3
# def-hash: sha256:898186ab3fd278cb3517ae39e67236f9a34ab8b0548fd48c11b40e6e6ce92e3d
# CLAUDE.md と AGENTS.md に、main で作業する決まりと main から切って main に merge する決まりが残っていないことを確かめる。

for f in CLAUDE.md AGENTS.md; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} がリポジトリのルートに無い"
    exit 1
  fi
done

fail=0
check() {
  pat="$1"
  out="$(grep -n "${pat}" CLAUDE.md AGENTS.md)"
  rc=$?
  if [ "${rc}" -eq 0 ]; then
    first="$(printf '%s\n' "${out}" | head -n 1)"
    echo "NG: grep -n '${pat}' が行を出した: ${first}"
    fail=1
  elif [ "${rc}" -ne 1 ]; then
    echo "NG: grep -n '${pat}' が終了コード ${rc} で失敗した"
    fail=1
  fi
}

check '今までどおり.*main.*で作業する'
check 'main.*から切って.*main.*に merge'

exit "${fail}"
