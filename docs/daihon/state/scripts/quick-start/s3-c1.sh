#!/usr/bin/env bash
# daihon-check: quick-start/s3-c1
# def-hash: sha256:b517885fb0bcbb59e731eb6264c65b35d6b884666019e98756982e52738522eb
# .github/workflows/ のうち ubuntu-latest で走る設定を作業中のフォルダのまま読み、
# on・permissions・uses・README の Quick start を読み出して打つ手順・sudo と apt が無いことを確かめる。
set -u

wfdir=".github/workflows"
if [ ! -d "${wfdir}" ]; then
  echo "NG: ${wfdir} が無い"
  exit 1
fi
ls "${wfdir}/"

files=""
for f in "${wfdir}"/*; do
  [ -f "${f}" ] || continue
  if grep -Eq '^[[:space:]]*runs-on:[[:space:]]*["'"'"']?ubuntu-latest' "${f}"; then
    files="${files}${f}
"
  fi
done
if [ -z "${files}" ]; then
  echo "NG: ubuntu-latest で走る設定が ${wfdir} に無い"
  exit 1
fi

fail=0
ng() { echo "NG: $*"; fail=1; }
ok() { echo "OK: $*"; }

# トップレベルのキーのブロック（キーの行から次のトップレベルのキーの前まで）を出す
block() { # $1 ファイル $2 キー
  awk -v key="$2" '
    /^[^[:space:]#]/ { inb = ($0 ~ ("^\"?" key "\"?:")) }
    inb { print }
  ' "$1"
}

while IFS= read -r f; do
  [ -n "${f}" ] || continue
  echo "== ${f}"

  # runs-on
  if grep -Eq '^[[:space:]]*runs-on:[[:space:]]*["'"'"']?ubuntu-latest["'"'"']?[[:space:]]*(#.*)?$' "${f}"; then
    ok "runs-on: ubuntu-latest"
  else
    ng "runs-on: ubuntu-latest が無い"
  fi

  # on: main への push と pull_request
  onb="$(block "${f}" on)"
  if [ -z "${onb}" ]; then
    ng "on: が無い"
  else
    # push: 下に branches があれば main を含むこと
    pushb="$(printf '%s\n' "${onb}" | awk '
      /^[[:space:]]+push:/ { inp = 1; match($0, /^[[:space:]]+/); ind = RLENGTH; print; next }
      inp { match($0, /^[[:space:]]*/); if ($0 !~ /^[[:space:]]*$/ && RLENGTH <= ind) { inp = 0 } else { print } }
    ')"
    if [ -n "${pushb}" ]; then
      if printf '%s\n' "${pushb}" | grep -q 'branches'; then
        if printf '%s\n' "${pushb}" | grep -Eq '(\[|,|-)[[:space:]]*["'"'"']?main["'"'"']?[[:space:]]*(\]|,|$)'; then
          ok "on: に main への push がある"
        else
          ng "on: の push に main が無い"
        fi
      else
        ok "on: に push がある（branches の絞り込みなし、main も含む）"
      fi
    elif printf '%s\n' "${onb}" | grep -Eq '^on:[[:space:]]*(\[.*\bpush\b.*\]|push)[[:space:]]*$'; then
      ok "on: に push がある（branches の絞り込みなし、main も含む）"
    else
      ng "on: に push が無い"
    fi
    if printf '%s\n' "${onb}" | grep -Eq '(^[[:space:]]+pull_request:|^on:.*\bpull_request\b([^_]|$)|^[[:space:]]+-[[:space:]]*pull_request[[:space:]]*$)'; then
      ok "on: に pull_request がある"
    else
      ng "on: に pull_request が無い"
    fi
  fi

  # pull_request_target が無い
  if grep -q 'pull_request_target' "${f}"; then
    ng "pull_request_target がある"
  else
    ok "pull_request_target は無い"
  fi

  # permissions: が contents: read だけ（どの階層の permissions も）
  if ! grep -Eq '^[[:space:]]*permissions:' "${f}"; then
    ng "permissions: が無い"
  fi
  perm_bad="$(awk '
    function flush() { }
    {
      if (inp) {
        match($0, /^[[:space:]]*/); cur = RLENGTH
        if ($0 ~ /^[[:space:]]*(#.*)?$/) next
        if (cur <= ind) { inp = 0 }
        else {
          line = $0; sub(/[[:space:]]*#.*$/, "", line); gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
          gsub(/["\x27]/, "", line)
          if (line ~ /^contents:[[:space:]]*read$/) { nread++ } else { print "余計な権限: " line }
          next
        }
      }
      if ($0 ~ /^[[:space:]]*permissions:/) {
        match($0, /^[[:space:]]*/); ind = RLENGTH
        rest = $0; sub(/^[[:space:]]*permissions:[[:space:]]*/, "", rest); sub(/[[:space:]]*#.*$/, "", rest)
        if (rest != "") {
          r = rest; gsub(/[[:space:]"\x27]/, "", r)
          if (r != "{contents:read}") print "余計な権限: " rest
        } else { inp = 1; nread = 0 }
      }
    }
  ' "${f}")"
  if [ -n "${perm_bad}" ]; then
    ng "permissions: が contents: read だけではない: ${perm_bad}"
  elif grep -Eq '^[[:space:]]*(permissions:[[:space:]]*\{[[:space:]]*contents:[[:space:]]*read|contents:[[:space:]]*["'"'"']?read)' "${f}"; then
    ok "permissions: は contents: read だけ"
  else
    ng "permissions: に contents: read が無い"
  fi

  # uses: は actions/checkout と actions/cache だけ
  uses="$(grep -E '^[[:space:]]*(-[[:space:]]+)?uses:' "${f}" | sed -E 's/^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*//; s/[[:space:]]*#.*$//; s/["'"'"']//g')"
  if [ -z "${uses}" ]; then
    ok "uses: は無い（actions/checkout と actions/cache のほかは使っていない）"
  else
    bad_uses="$(printf '%s\n' "${uses}" | grep -Ev '^actions/(checkout|cache)(@.*)?$' || true)"
    if [ -n "${bad_uses}" ]; then
      ng "actions/checkout と actions/cache のほかの uses: がある: ${bad_uses}"
    else
      ok "uses: は actions/checkout と actions/cache だけ: $(printf '%s ' ${uses})"
    fi
  fi

  # README の Quick start のコマンドを README から読み出して打つ手順
  if grep -q 'README\.md' "${f}" && grep -Eiq 'quick[ ._?\[-]*start' "${f}" \
     && grep -Eq '^[[:space:]]*(-[[:space:]]+)?run:' "${f}" \
     && grep -Eq '(^|[^[:alnum:]_])(bash|sh|source|\.)[[:space:]]+[^[:space:]]*quick' "${f}"; then
    ok "README.md の Quick start を読み出して打つ手順がある"
  else
    ng "README.md の Quick start を読み出して打つ手順が見当たらない"
  fi

  # sudo と apt が無い
  hits="$(grep -nEiw 'sudo|apt|apt-get' "${f}" || true)"
  if [ -n "${hits}" ]; then
    ng "sudo か apt がある: ${hits}"
  else
    ok "sudo と apt はどこにも無い"
  fi
done <<LIST
${files}
LIST

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: すべて確かめた"
exit 0
