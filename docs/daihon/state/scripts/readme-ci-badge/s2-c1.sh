#!/usr/bin/env bash
# daihon-check: readme-ci-badge/s2-c1
# def-hash: sha256:30b2ea95ec6ddd820d6179deac1711b52a66f62acf8cea29d82056f939bff074
# 5 つのワークフローのファイルがあり、どれも on: の push: の branches: に main があるかを確かめる。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# on: の下の push: の下の branches: に main があれば 0、無ければ 1 で終わる awk。
# branches: は [a, b] の書き方と、- a の行を並べる書き方の両方を読む。
cat > "${d}/push-main.awk" <<'AWK'
function ind(s) { match(s, /^ */); return RLENGTH }
/^[[:space:]]*#/ || /^[[:space:]]*$/ { next }
{
  i = ind($0)
  line = $0
  sub(/[[:space:]]+#.*$/, "", line)
  sub(/[[:space:]]+$/, "", line)
}
inon && i == 0 { inon = 0; inpush = 0; inbr = 0 }
i == 0 && line ~ /^["']?on["']?:[[:space:]]*$/ { inon = 1; next }
!inon { next }
inbr && i <= bri { inbr = 0 }
inpush && i <= pi { inpush = 0; inbr = 0 }
inbr {
  l = line
  sub(/^[[:space:]]*-[[:space:]]*/, "", l)
  gsub(/["' ]/, "", l)
  if (l == "main") found = 1
  next
}
inpush && line ~ /^[[:space:]]*["']?branches["']?:/ {
  bri = i
  v = line
  sub(/^[[:space:]]*["']?branches["']?:[[:space:]]*/, "", v)
  if (v != "") {
    gsub(/[][ "']/, "", v)
    n = split(v, a, ",")
    for (k = 1; k <= n; k++) if (a[k] == "main") found = 1
  } else {
    inbr = 1
  }
  next
}
!inpush && i > 0 && line ~ /^[[:space:]]*["']?push["']?:[[:space:]]*$/ { pi = i; inpush = 1; next }
END { exit(found ? 0 : 1) }
AWK

fail=0
for f in \
  Daihon/.github/workflows/ci.yml \
  Kantoku/.github/workflows/ci.yml \
  Sakka/.github/workflows/ci.yml \
  .github/workflows/quick-start.yml \
  .github/workflows/gekidan.yml
do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    fail=1
    continue
  fi
  if awk -f "${d}/push-main.awk" "${f}"; then
    echo "ok: ${f} の on.push.branches に main がある"
  else
    echo "NG: ${f} の on: の push: の branches: に main が無い"
    fail=1
  fi
done

exit "${fail}"
