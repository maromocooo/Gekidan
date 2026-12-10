#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s3-c2
# def-hash: sha256:1daaf86bacf46a2a648a477b9c6f31aaee4564e83a526dfa68ba51213260eeb2
# Kantoku・Daihon・Sakka の CI のワークフローがあり、on: の push: の branches: に main があるかを確かめる。
set -u

fail=0
for repo in Kantoku Daihon Sakka; do
  wf="${repo}/.github/workflows/ci.yml"
  if [ ! -f "${wf}" ]; then
    echo "NG: ${wf} が無い"
    fail=1
    continue
  fi
  # on: の下の push: の下の branches: の値（[a, b] の形と、- a の並びの形の両方）を 1 行 1 つで出す
  branches="$(awk '
    function ind(s) { match(s, /^ */); return RLENGTH }
    function trim(s) { gsub(/^[ \t]+|[ \t]+$/, "", s); return s }
    function unq(s) { s = trim(s); gsub(/^["\047]|["\047]$/, "", s); return s }
    {
      line = $0
      sub(/[ \t]+#.*$/, "", line)
      if (line ~ /^[ \t]*#/ || line ~ /^[ \t]*$/) next
      i = ind(line)
      t = trim(line)
      if (inlist && i > bind && t ~ /^- /) { v = t; sub(/^- /, "", v); print unq(v); next }
      if (inlist && i <= bind) inlist = 0
      if (i == 0) {
        inon = (t ~ /^["\047]?on["\047]?:[ \t]*$/)
        inpush = 0
        next
      }
      if (!inon) next
      if (inpush && i <= pind) inpush = 0
      if (!inpush && t ~ /^push:[ \t]*$/) { inpush = 1; pind = i; next }
      if (inpush && t ~ /^branches:/) {
        v = t; sub(/^branches:[ \t]*/, "", v)
        if (v ~ /^\[/) {
          gsub(/^\[|\][ \t]*$/, "", v)
          n = split(v, a, ",")
          for (k = 1; k <= n; k++) print unq(a[k])
        } else if (v != "") {
          print unq(v)
        } else {
          inlist = 1; bind = i
        }
      }
    }
  ' "${wf}")"
  if printf '%s\n' "${branches}" | grep -qx 'main'; then
    echo "ok: ${wf} の on.push.branches に main がある（$(printf '%s' "${branches}" | tr '\n' ' ')）"
  else
    echo "NG: ${wf} の on: の push: の branches: に main が無い（見えた値: $(printf '%s' "${branches}" | tr '\n' ' ')）"
    fail=1
  fi
done

exit "${fail}"
