#!/usr/bin/env bash
# daihon-check: gekidan-ci/s1-c1
# def-hash: sha256:2e984029ad0decf0dc642a408ac41e8cd02f7a482049e5f28a81170da0227ad1
# Gekidan の CI に、quick-start.yml とは別のワークフローで gekidan のビルドとテストがあり、
# quick-start.yml は af219e4 から変わっていないことを確かめる。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! git cat-file -e 'af219e4^{commit}' 2>/dev/null; then
  echo "NG: commit af219e4 が無く、quick-start.yml を比べられない"
  exit 1
fi

wf=".github/workflows"
if [ ! -d "${wf}" ]; then
  echo "NG: ${wf} が無い"
  exit 1
fi

echo "ls ${wf}:"
ls "${wf}"

# quick-start.yml でないファイルのうち、名前か中身に gekidan を含むもの
cands=()
for f in "${wf}"/*; do
  [ -f "${f}" ] || continue
  b="$(basename "${f}")"
  [ "${b}" = "quick-start.yml" ] && continue
  if printf '%s' "${b}" | grep -q 'gekidan' || grep -q 'gekidan' "${f}"; then
    cands+=("${f}")
  fi
done

git diff --quiet af219e4 -- "${wf}/quick-start.yml"
qs=$?
echo "qs=${qs}"

fail=0
if [ "${qs}" -ne 0 ]; then
  echo "NG: .github/workflows/quick-start.yml が af219e4 から変わっている（qs=${qs}）"
  fail=1
fi

if [ "${#cands[@]}" -eq 0 ]; then
  echo "NG: ${wf} に quick-start.yml 以外で gekidan を含むワークフローのファイルが無い"
  exit 1
fi

# 1 ファイルを調べる。足りないことは理由を ${d}/reason に書き、0=合う 1=合わない を返す
check_file() {
  local f="$1" body ok=0
  : > "${d}/reason"
  # 注釈だけの行を除いた本文
  grep -v '^[[:space:]]*#' "${f}" > "${d}/body"
  body="${d}/body"

  if ! grep -Eq '^[[:space:]]*runs-on:[[:space:]]*["'"'"']?ubuntu-latest["'"'"']?[[:space:]]*(#.*)?$' "${body}"; then
    echo "runs-on: ubuntu-latest が無い" >> "${d}/reason"; ok=1
  fi

  # on: の判定（awk で on: の塊を取り出し、push と pull_request の対象ブランチを見る）
  local onres
  onres="$(awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    BEGIN { inon = 0; inline = ""; sec = ""; push = 0; pr = 0; pushb = 0; prb = 0; pushdev = 0; pushmain = 0; prdev = 0; prmain = 0; prt = 0 }
    {
      line = $0
      sub(/[ \t]+#.*$/, "", line)
      if (line ~ /^["'"'"']?on["'"'"']?:/) {
        inon = 1
        v = line; sub(/^[^:]*:/, "", v); v = trim(v)
        if (v != "") { inline = v; inon = 0 }
        next
      }
      if (inon) {
        if (line ~ /^[^ \t]/ && trim(line) != "") { inon = 0; next }
        t = trim(line)
        if (t == "") next
        if (match(line, /^[ \t]*/) && RLENGTH <= 2 && t ~ /^[A-Za-z_]+:/) {
          k = t; sub(/:.*/, "", k); sec = k
          if (k == "push") push = 1
          if (k == "pull_request") pr = 1
          if (k == "pull_request_target") prt = 1
          next
        }
        if (sec == "push") {
          if (t ~ /branches/) pushb = 1
          if (t ~ /(^|[^A-Za-z0-9_-])dev([^A-Za-z0-9_-]|$)/) pushdev = 1
          if (t ~ /(^|[^A-Za-z0-9_-])main([^A-Za-z0-9_-]|$)/) pushmain = 1
        }
        if (sec == "pull_request") {
          if (t ~ /branches/) prb = 1
          if (t ~ /(^|[^A-Za-z0-9_-])dev([^A-Za-z0-9_-]|$)/) prdev = 1
          if (t ~ /(^|[^A-Za-z0-9_-])main([^A-Za-z0-9_-]|$)/) prmain = 1
        }
      }
    }
    END {
      if (inline != "") {
        if (inline ~ /pull_request_target/) prt = 1
        s = inline; gsub(/pull_request_target/, "", s)
        if (s ~ /(^|[^A-Za-z_])push([^A-Za-z_]|$)/) { push = 1 }
        if (s ~ /(^|[^A-Za-z_])pull_request([^A-Za-z_]|$)/) { pr = 1 }
      }
      okpush = push && (!pushb || (pushdev && pushmain))
      okpr = pr && (!prb || (prdev && prmain))
      printf "%d %d %d\n", okpush, okpr, prt
    }
  ' "${body}")"
  local okpush okpr prt
  read -r okpush okpr prt <<EOF_ON
${onres}
EOF_ON
  if [ "${okpush:-0}" != "1" ]; then
    echo "on: に dev と main への push が無い" >> "${d}/reason"; ok=1
  fi
  if [ "${okpr:-0}" != "1" ]; then
    echo "on: に dev と main への pull_request が無い" >> "${d}/reason"; ok=1
  fi
  if [ "${prt:-0}" = "1" ] || grep -q 'pull_request_target' "${body}"; then
    echo "pull_request_target がある" >> "${d}/reason"; ok=1
  fi

  # permissions: は contents: read だけ
  local permres
  permres="$(awk '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    BEGIN { n = 0; bad = 0; inperm = 0; pind = 0 }
    {
      line = $0
      sub(/[ \t]+#.*$/, "", line)
      t = trim(line)
      match(line, /^[ \t]*/); ind = RLENGTH
      if (inperm) {
        if (t == "") next
        if (ind > pind) {
          if (t !~ /^contents:[ \t]*["'"'"']?read["'"'"']?$/) bad = 1
          next
        }
        inperm = 0
      }
      if (t ~ /^permissions:/) {
        n++
        v = t; sub(/^permissions:/, "", v); v = trim(v)
        if (v == "") { inperm = 1; pind = ind }
        else {
          gsub(/[{} \t"'"'"']/, "", v)
          if (v != "contents:read") bad = 1
        }
      }
    }
    END { printf "%d %d\n", n, bad }
  ' "${body}")"
  local pn pbad
  read -r pn pbad <<EOF_PERM
${permres}
EOF_PERM
  if [ "${pn:-0}" -eq 0 ]; then
    echo "permissions: が無い" >> "${d}/reason"; ok=1
  elif [ "${pbad:-1}" != "0" ]; then
    echo "permissions: に contents: read 以外がある" >> "${d}/reason"; ok=1
  fi

  # uses: は actions/checkout と actions/cache だけ
  local u badu=""
  while IFS= read -r u; do
    u="$(printf '%s' "${u}" | sed -e 's/^[[:space:]-]*uses:[[:space:]]*//' -e 's/[[:space:]]*#.*$//' -e 's/^["'"'"']//' -e 's/["'"'"']$//')"
    case "${u}" in
      actions/checkout@*|actions/cache@*|actions/cache/*) ;;
      *) badu="${badu} ${u}" ;;
    esac
  done < <(grep -E '^[[:space:]-]*uses:' "${body}")
  if [ -n "${badu}" ]; then
    echo "uses: に actions/checkout・actions/cache 以外がある:${badu}" >> "${d}/reason"; ok=1
  fi

  # cargo build / cargo test を --locked つきで gekidan のクレートについて走らせる
  local wd_gekidan=0 cd_gekidan=0 cmd
  if grep -Eq '^[[:space:]-]*working-directory:[[:space:]]*["'"'"']?(\./)?([^[:space:]"'"'"']*/)?gekidan/?["'"'"']?[[:space:]]*$' "${body}"; then
    wd_gekidan=1
  fi
  if grep -Eq '(^|[^A-Za-z0-9_])cd[[:space:]]+["'"'"']?(\./)?([^[:space:]"'"'"';&]*/)?gekidan/?["'"'"']?([[:space:];&]|$)' "${body}"; then
    cd_gekidan=1
  fi
  for cmd in build test; do
    local found=0
    if grep -E "cargo[[:space:]]+${cmd}([[:space:]]|$)" "${body}" | grep -E -- '--locked' > "${d}/lines_${cmd}"; then
      if grep -Eq -- '--manifest-path[[:space:]=]+["'"'"']?(\./)?([^[:space:]"'"'"']*/)?gekidan/Cargo\.toml' "${d}/lines_${cmd}"; then
        found=1
      elif [ "${wd_gekidan}" -eq 1 ] || [ "${cd_gekidan}" -eq 1 ]; then
        found=1
      fi
    fi
    if [ "${found}" -ne 1 ]; then
      echo "gekidan のクレートについて --locked つきの cargo ${cmd} が無い" >> "${d}/reason"; ok=1
    fi
  done

  # ファイル全体に sudo と apt が無い
  if grep -Eq '(^|[^A-Za-z0-9_])sudo([^A-Za-z0-9_]|$)' "${f}"; then
    echo "sudo がある" >> "${d}/reason"; ok=1
  fi
  if grep -Eq '(^|[^A-Za-z0-9_])apt([^A-Za-z0-9_]|$)' "${f}"; then
    echo "apt がある" >> "${d}/reason"; ok=1
  fi

  return "${ok}"
}

matched=0
reasons=""
for f in "${cands[@]}"; do
  echo "--- ${f}"
  cat "${f}"
  if check_file "${f}"; then
    echo "OK: ${f} は条件をすべて満たす"
    matched=1
  else
    r="$(paste -sd '/' "${d}/reason")"
    reasons="${reasons} ${f}: ${r};"
  fi
done

if [ "${matched}" -ne 1 ]; then
  echo "NG: 条件をすべて満たす gekidan のワークフローが無い —${reasons}"
  fail=1
fi

exit "${fail}"
