#!/usr/bin/env bash
# daihon-check: kantoku-ci-test/s1-c2
# def-hash: sha256:9c1515bc96be2a297deea51ec3ac6928a0a8e7ccf9b7dfa554ecedf95dca94e6
# Kantoku の CI の設定に、走るきっかけ・権限・使う外の部品の絞り方と、前からある手順が残っているかを確かめる。
set -u

f="Kantoku/.github/workflows/ci.yml"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() {
  echo "NG: $1"
  fail=1
}

# --- on: のブロックを取り出す（行頭の on: から、次の行頭のキーまで） ---
awk '
/^[^ #]/ { in_on = ($0 ~ /^["\047]?on["\047]?:/) }
in_on { print }
' "${f}" > "${d}/on.txt"
if [ ! -s "${d}/on.txt" ]; then
  ng "${f} に on: が無い"
else
  # 2 段下げのイベント（push / pull_request）ごとに、branches と branches-ignore の値を書き出す。
  # 出力: EVENT <name> / BR <name> <branch> / IGN <name> <branch> / HASBR <name>
  awk '
  function strip(v) { sub(/[ ]+#.*$/, "", v); gsub(/["\047]/, "", v); gsub(/^[ ]+|[ ]+$/, "", v); return v }
  function emit_flow(kind, v,   n, i, a) {
    v = strip(v); gsub(/[\[\]]/, "", v)
    n = split(v, a, ",")
    for (i = 1; i <= n; i++) { x = a[i]; gsub(/^[ ]+|[ ]+$/, "", x); if (x != "") printf "%s\t%s\t%s\n", kind, ev, x }
  }
  NR == 1 {
    # on: [push, pull_request] や on: push の形
    v = $0; sub(/^["\047]?on["\047]?:[ ]*/, "", v); v = strip(v)
    if (v != "") {
      gsub(/[\[\]]/, "", v); n = split(v, a, ",")
      for (i = 1; i <= n; i++) { x = a[i]; gsub(/^[ ]+|[ ]+$/, "", x); if (x != "") printf "EVENT\t%s\n", x }
    }
    next
  }
  /^[ ]*$/ || /^[ ]*#/ { next }
  {
    match($0, /^ */); ind = RLENGTH
    if (ind == 2 && $0 ~ /^  [A-Za-z_]+:/) {
      ev = $0; sub(/^  /, "", ev); sub(/:.*/, "", ev)
      printf "EVENT\t%s\n", ev
      key = ""
      next
    }
    if (ind == 4 && $0 ~ /^    [A-Za-z_-]+:/) {
      key = $0; sub(/^    /, "", key); sub(/:.*/, "", key)
      v = $0; sub(/^    [A-Za-z_-]+:[ ]*/, "", v)
      if (key == "branches") { printf "HASBR\t%s\n", ev; emit_flow("BR", v) }
      if (key == "branches-ignore") emit_flow("IGN", v)
      next
    }
    if (ind > 4 && $0 ~ /^[ ]*- /) {
      v = $0; sub(/^[ ]*- /, "", v)
      if (key == "branches") emit_flow("BR", v)
      if (key == "branches-ignore") emit_flow("IGN", v)
    }
  }
  ' "${d}/on.txt" > "${d}/on.tsv"

  for ev in push pull_request; do
    if ! awk -F'\t' -v e="${ev}" '$1 == "EVENT" && $2 == e { f = 1 } END { exit !f }' "${d}/on.tsv"; then
      ng "on: に ${ev} が無い"
      continue
    fi
    for b in dev main; do
      if awk -F'\t' -v e="${ev}" -v b="${b}" '$1 == "IGN" && $2 == e && $3 == b { f = 1 } END { exit !f }' "${d}/on.tsv"; then
        ng "on: の ${ev} が ${b} を branches-ignore で外している"
      fi
    done
    if [ "${ev}" = "push" ] && ! awk -F'\t' '$1 == "HASBR" && $2 == "push" { f = 1 } END { exit !f }' "${d}/on.tsv"; then
      # branches の絞りが無ければ、どのブランチ（dev・main を含む）への push でも走る
      continue
    fi
    if awk -F'\t' -v e="${ev}" '$1 == "HASBR" && $2 == e { f = 1 } END { exit !f }' "${d}/on.tsv"; then
      for b in dev main; do
        if ! awk -F'\t' -v e="${ev}" -v b="${b}" '$1 == "BR" && $2 == e && $3 == b { f = 1 } END { exit !f }' "${d}/on.tsv"; then
          ng "on: の ${ev} の branches に ${b} が無い"
        fi
      done
    fi
  done
fi

# --- pull_request_target が無い ---
if grep -q 'pull_request_target' "${f}"; then
  ng "${f} に pull_request_target がある"
fi

# --- permissions: は contents: read だけ ---
if ! grep -Eq '^permissions:' "${f}"; then
  ng "${f} の一番上に permissions: が無い"
fi
awk '
function strip(v) { sub(/[ ]+#.*$/, "", v); gsub(/["\047]/, "", v); gsub(/^[ ]+|[ ]+$/, "", v); return v }
function close_block() {
  if (in_perm) {
    if (n != 1 || only != "contents: read") printf "BAD\t%d\t%s\n", start, (n == 0 ? "(中身なし)" : all)
  }
  in_perm = 0; n = 0; only = ""; all = ""
}
{
  line = $0
  if (line ~ /^[ ]*$/ || line ~ /^[ ]*#/) next
  match(line, /^ */); ind = RLENGTH
  if (in_perm && ind <= pind) close_block()
  if (line ~ /^[ ]*permissions:/) {
    v = line; sub(/^[ ]*permissions:[ ]*/, "", v); v = strip(v)
    if (v == "") { in_perm = 1; pind = ind; start = NR; next }
    w = v; gsub(/[{}]/, "", w); w = strip(w); gsub(/[ ]+/, " ", w)
    if (w != "contents: read") printf "BAD\t%d\t%s\n", NR, v
    next
  }
  if (in_perm) {
    v = strip(line); gsub(/[ ]+/, " ", v)
    n++; only = v; all = all " " v
  }
}
END { close_block() }
' "${f}" > "${d}/perm.tsv"
if [ -s "${d}/perm.tsv" ]; then
  while IFS="$(printf '\t')" read -r _ ln what; do
    ng "${f} の ${ln} 行目の permissions: が contents: read だけになっていない:${what}"
  done < "${d}/perm.tsv"
fi

# --- uses: は actions/checkout と actions/cache だけ ---
awk '
/^[ ]*(- )?uses:/ {
  v = $0; sub(/^[ ]*(- )?uses:[ ]*/, "", v); sub(/[ ]+#.*$/, "", v); gsub(/["\047]/, "", v); gsub(/[ ]+$/, "", v)
  r = v; sub(/@.*/, "", r)
  if (r != "actions/checkout" && r != "actions/cache") printf "%d\t%s\n", NR, v
}
' "${f}" > "${d}/uses.tsv"
if [ -s "${d}/uses.tsv" ]; then
  while IFS="$(printf '\t')" read -r ln what; do
    ng "${f} の ${ln} 行目に actions/checkout・actions/cache 以外の uses: がある: ${what}"
  done < "${d}/uses.tsv"
fi

# --- run: の中身（コメント行を除く）を取り出し、前からある手順のコマンドを探す ---
awk '
{
  line = $0
  match(line, /^ */); ind = RLENGTH
  if (in_run) {
    if (line ~ /^[ ]*$/) next
    if (ind > rind) { if (line !~ /^[ ]*#/) print line; next }
    in_run = 0
  }
  if (line ~ /^[ ]*(- )?run:/) {
    rind = ind
    v = line; sub(/^[ ]*(- )?run:[ ]*/, "", v)
    if (v ~ /^[|>][-+]?[ ]*$/) { in_run = 1 } else { print v }
  }
}
' "${f}" > "${d}/run.txt"

while IFS= read -r cmd; do
  [ -n "${cmd}" ] || continue
  if ! grep -Fq -- "${cmd}" "${d}/run.txt"; then
    ng "run: の手順に「${cmd}」が無い"
  fi
done <<'EOF'
cargo build -p kantoku-cli --release
watch --root . --once --scenario session-start --force --no-model
daemon start
daemon status
daemon stop
cargo +1.89 build -p kantoku-core -p kantoku-judge -p kantoku-cli
EOF

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: on: に dev・main への push と pull_request があり、pull_request_target が無く、permissions: は contents: read だけ、uses: は actions/checkout・actions/cache だけ。前からある 6 つのコマンドが run: に残っている"
exit 0
