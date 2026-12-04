#!/usr/bin/env bash
# daihon-check: quick-start-ci/s1-c1
# def-hash: sha256:f7d9ac4231fd45bee69edca04d7062ca0f5d6544d03fa722caec9fbf7c22a0cc
#
# origin/main の .github/workflows/ のうち ubuntu-latest で走るものを読み、
# on: / permissions: / uses: / README の Quick start を読み出して打つ手順 / sudo・apt が無いこと を確かめる。
set -u

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

git rev-parse --git-dir >/dev/null 2>&1 || { echo "git のリポジトリではない"; exit 77; }
git remote get-url origin >/dev/null 2>&1 || { echo "origin が無い"; exit 77; }
if ! git fetch -q origin; then
  echo "git fetch origin ができない（この環境では確かめられない）"
  exit 77
fi
git rev-parse -q --verify origin/main >/dev/null 2>&1 || { echo "FAIL: origin/main が無い"; exit 1; }

git ls-tree --name-only origin/main .github/workflows/ > "${d}/files.txt" || { echo "FAIL: git ls-tree が失敗した"; exit 1; }
echo "workflows:"; sed 's/^/  /' "${d}/files.txt"

fail=0
found=0
n=0
while IFS= read -r f; do
  [ -n "${f}" ] || continue
  n=$((n + 1))
  wf="${d}/wf${n}.yml"
  git show "origin/main:${f}" > "${wf}" 2>/dev/null || continue
  # ubuntu-latest で走るものだけを見る
  grep -Eq '^[[:space:]]*runs-on:[[:space:]]*["'"'"']?ubuntu-latest["'"'"']?[[:space:]]*(#.*)?$' "${wf}" || continue
  found=$((found + 1))
  echo "== ${f}（ubuntu-latest で走る）"
  echo "OK: runs-on: ubuntu-latest"

  # コメント行を除いた本文
  grep -v '^[[:space:]]*#' "${wf}" > "${wf}.nc"

  # --- on: に main への push と pull_request がある ---
  res="$(awk '
    function ind(s) { match(s, /^[ ]*/); return RLENGTH }
    BEGIN { inon = 0; inpush = 0; pushk = -1; push = 0; pushmain = 0; pushbranches = 0; inbr = 0; pr = 0 }
    {
      line = $0
      sub(/[ \t]+#.*$/, "", line)
      if (line ~ /^[ \t]*$/) next
      k = ind(line)
      if (k == 0) {
        inon = 0
        if (line ~ /^["'"'"']?(on|true)["'"'"']?:/) {
          inon = 1
          v = line; sub(/^[^:]*:[ \t]*/, "", v)
          if (v != "") {
            # 1 行で書く形（on: push / on: [push, pull_request]）
            if (v ~ /(^|[^a-z_])push([^a-z_]|$)/) { push = 1; pushmain = 1 }
            if (v ~ /(^|[^a-z_])pull_request([^a-z_]|$)/) pr = 1
          }
        }
        next
      }
      if (!inon) next
      if (inpush && k <= pushk) { inpush = 0; inbr = 0 }
      if (line ~ /^[ ]*["'"'"']?push["'"'"']?:/) {
        push = 1; inpush = 1; pushk = k
        v = line; sub(/^[^:]*:[ \t]*/, "", v)
        if (v == "" || v == "{}" || v == "null" || v == "~") pushmain = 1
        next
      }
      if (line ~ /^[ ]*["'"'"']?pull_request["'"'"']?:/) { pr = 1; next }
      if (inpush) {
        if (inbr && line ~ /^[ ]*-[ ]*/) {
          b = line; sub(/^[ ]*-[ ]*/, "", b); gsub(/["'"'"' \t]/, "", b)
          if (b == "main") pushmain = 2
          next
        }
        inbr = 0
        if (line ~ /^[ ]*branches:/) {
          pushbranches = 1
          v = line; sub(/^[^:]*:[ \t]*/, "", v)
          if (v == "") { inbr = 1 }
          else { gsub(/[\[\]"'"'"' \t]/, "", v); m = split(v, a, ","); for (i = 1; i <= m; i++) if (a[i] == "main") pushmain = 2 }
        }
      }
    }
    END {
      okpush = push && (pushmain == 2 || (!pushbranches && pushmain >= 1))
      printf "%d %d\n", okpush, pr
    }
  ' "${wf}")"
  okpush="${res%% *}"; okpr="${res##* }"
  if [ "${okpush}" = "1" ]; then echo "OK: on: に main への push がある"; else echo "FAIL: on: に main への push が無い"; fail=1; fi
  if [ "${okpr}" = "1" ]; then echo "OK: on: に pull_request がある"; else echo "FAIL: on: に pull_request が無い"; fail=1; fi

  # --- pull_request_target は無い ---
  if grep -q 'pull_request_target' "${wf}.nc"; then echo "FAIL: pull_request_target がある"; fail=1; else echo "OK: pull_request_target は無い"; fi

  # --- permissions: が contents: read だけ ---
  perm="$(awk '
    function ind(s) { match(s, /^[ ]*/); return RLENGTH }
    BEGIN { inp = 0; pk = -1; cnt = 0; bad = 0; top = 0 }
    {
      line = $0
      sub(/[ \t]+#.*$/, "", line)
      if (line ~ /^[ \t]*$/) next
      k = ind(line)
      if (inp && k <= pk) inp = 0
      if (inp) {
        e = line; gsub(/[ \t"'"'"']/, "", e)
        if (e == "contents:read") cnt++; else bad = 1
        next
      }
      if (line ~ /^[ ]*permissions:/) {
        if (k == 0) top = 1
        v = line; sub(/^[^:]*:[ \t]*/, "", v); gsub(/[ \t"'"'"']/, "", v)
        if (v == "") { inp = 1; pk = k }
        else if (v == "{contents:read}") cnt++
        else bad = 1
      }
    }
    END { printf "%d %d %d\n", top, cnt, bad }
  ' "${wf}")"
  set -- ${perm}
  if [ "${1}" = "1" ] && [ "${2}" -ge 1 ] && [ "${3}" = "0" ]; then
    echo "OK: permissions: は contents: read だけ"
  else
    echo "FAIL: permissions: が contents: read だけになっていない（top=${1} contents_read=${2} other=${3}）"; fail=1
  fi

  # --- uses: は actions/checkout と actions/cache だけ ---
  grep -E '^[[:space:]]*(-[[:space:]]*)?uses:' "${wf}.nc" \
    | sed -E 's/^[[:space:]]*(-[[:space:]]*)?uses:[[:space:]]*//; s/[[:space:]]+#.*$//; s/["'"'"']//g; s/[[:space:]]*$//' > "${wf}.uses"
  echo "uses:"; sed 's/^/  /' "${wf}.uses"
  if grep -Ev '^actions/(checkout|cache)(@.*)?$' "${wf}.uses" | grep -q .; then
    echo "FAIL: actions/checkout と actions/cache 以外の uses: がある"; fail=1
  else
    echo "OK: uses: は actions/checkout と actions/cache だけ"
  fi

  # --- README の Quick start のコマンドを README から読み出して打つ手順がある ---
  if grep -q 'README' "${wf}.nc" && grep -Eiq 'quick[ -]?start' "${wf}.nc" \
     && grep -Eq '(^|[^[:alnum:]_])(bash|sh)[[:space:]]+[^[:space:]]' "${wf}.nc"; then
    echo "OK: README の Quick start のコマンドを README から読み出して打つ手順がある"
  else
    echo "FAIL: README の Quick start のコマンドを README から読み出して打つ手順が見当たらない"; fail=1
  fi

  # --- sudo と apt はどこにも無い（コメントも含めて） ---
  if grep -iq 'sudo' "${wf}"; then echo "FAIL: sudo がある"; grep -in 'sudo' "${wf}"; fail=1; else echo "OK: sudo は無い"; fi
  if grep -Eiq '(^|[^[:alnum:]_])apt([^[:alnum:]_]|-get|-key|itude|$)' "${wf}"; then
    echo "FAIL: apt がある"; grep -Ein '(^|[^[:alnum:]_])apt([^[:alnum:]_]|-get|-key|itude|$)' "${wf}"; fail=1
  else
    echo "OK: apt は無い"
  fi
done < "${d}/files.txt"

if [ "${found}" -eq 0 ]; then
  echo "FAIL: origin/main の .github/workflows/ に ubuntu-latest で走るファイルが無い"
  exit 1
fi
exit "${fail}"
