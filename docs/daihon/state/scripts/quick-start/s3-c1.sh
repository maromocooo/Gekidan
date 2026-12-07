#!/usr/bin/env bash
# daihon-check: quick-start/s3-c1
# def-hash: sha256:4584118dd380927ccd3c9faf5e6bb1c46689051f5ec04f3fa4c4b3c5b44446ed
# .github/workflows/ のうち ubuntu-latest で走る設定を作業中のフォルダのまま読み、
# どの設定も on（main への push と pull_request）・pull_request_target 無し・permissions（contents: read だけ）・
# uses（actions/checkout と actions/cache だけ）・sudo と apt 無しを守り、
# 少なくとも 1 つに README の Quick start を読み出して打つ手順があることを確かめる。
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
  if grep -Eq '^[[:space:]]*(-[[:space:]]+)?runs-on:[[:space:]]*["'"'"']?ubuntu-latest' "${f}"; then
    files="${files}${f}
"
  fi
done
if [ -z "${files}" ]; then
  echo "NG: ubuntu-latest で走る設定が ${wfdir} に無い"
  exit 1
fi

fail=0
readme_files=""
ng() { echo "NG: $*"; fail=1; }
ok() { echo "OK: $*"; }

# トップレベルのキーのブロック（キーの行から次のトップレベルのキーの前まで）を出す
block() { # $1 ファイル $2 キー
  awk -v key="$2" '
    /^[^[:space:]#]/ { inb = ($0 ~ ("^[\"\x27]?" key "[\"\x27]?:")) }
    inb { print }
  ' "$1"
}

# on: のブロックから、イベントの下のブロック（イベントの行を含む）を出す
event_block() { # $1 on のブロック $2 イベント名
  printf '%s\n' "$1" | awk -v ev="$2" '
    $0 ~ ("^[[:space:]]+" ev ":") { inp = 1; match($0, /^[[:space:]]+/); ind = RLENGTH; print; next }
    inp { match($0, /^[[:space:]]*/); if ($0 !~ /^[[:space:]]*(#.*)?$/ && RLENGTH <= ind) { inp = 0 } else { print } }
  '
}

# イベントが main で走るか（branches があれば main を含む。無ければ絞り込みなしで main も含む）
check_event() { # $1 on のブロック $2 イベント名
  local onb="$1" ev="$2" eb
  eb="$(event_block "${onb}" "${ev}")"
  if [ -n "${eb}" ]; then
    if printf '%s\n' "${eb}" | grep -Eq '^[[:space:]]*branches:'; then
      if printf '%s\n' "${eb}" | awk '
          /^[[:space:]]*branches:/ { inb = 1; match($0, /^[[:space:]]*/); ind = RLENGTH; print; next }
          inb { match($0, /^[[:space:]]*/); if ($0 !~ /^[[:space:]]*$/ && RLENGTH <= ind) { inb = 0 } else { print } }
        ' | grep -Eq '(\[|,|-|:)[[:space:]]*["'"'"']?main["'"'"']?[[:space:]]*(\]|,|$|#)'; then
        ok "on: に main への ${ev} がある"
      else
        ng "on: の ${ev} の branches に main が無い"
      fi
    else
      ok "on: に ${ev} がある（branches の絞り込みなし、main も含む）"
    fi
  elif printf '%s\n' "${onb}" | grep -Eq "^[\"']?on[\"']?:[[:space:]]*(\\[([^]]*[[:space:],])?${ev}([[:space:],][^]]*)?\\]|${ev})[[:space:]]*(#.*)?\$" \
    || printf '%s\n' "${onb}" | grep -Eq "^[[:space:]]+-[[:space:]]*${ev}[[:space:]]*(#.*)?\$"; then
    ok "on: に ${ev} がある（branches の絞り込みなし、main も含む）"
  else
    ng "on: に ${ev} が無い"
  fi
}

while IFS= read -r f; do
  [ -n "${f}" ] || continue
  echo "== ${f}"

  # runs-on: ubuntu-latest
  if grep -Eq '^[[:space:]]*(-[[:space:]]+)?runs-on:[[:space:]]*["'"'"']?ubuntu-latest["'"'"']?[[:space:]]*(#.*)?$' "${f}"; then
    ok "runs-on: ubuntu-latest"
  else
    ng "${f}: runs-on: ubuntu-latest が無い"
  fi

  # on: に main への push と pull_request
  onb="$(block "${f}" on)"
  if [ -z "${onb}" ]; then
    ng "${f}: on: が無い"
  else
    before="${fail}"
    check_event "${onb}" push
    check_event "${onb}" pull_request
    [ "${fail}" -eq "${before}" ] || echo "NG: ${f}: on: に main への push と pull_request が揃っていない"
  fi

  # pull_request_target が無い
  if grep -q 'pull_request_target' "${f}"; then
    ng "${f}: pull_request_target がある"
  else
    ok "pull_request_target は無い"
  fi

  # permissions: が contents: read だけ（どの階層の permissions も）
  if ! grep -Eq '^[[:space:]]*permissions:' "${f}"; then
    ng "${f}: permissions: が無い"
  else
    perm_bad="$(awk '
      {
        if (inp) {
          match($0, /^[[:space:]]*/); cur = RLENGTH
          if ($0 ~ /^[[:space:]]*(#.*)?$/) next
          if (cur <= ind) { inp = 0 }
          else {
            line = $0; sub(/[[:space:]]*#.*$/, "", line); gsub(/^[[:space:]]+|[[:space:]]+$/, "", line)
            gsub(/["\x27]/, "", line)
            if (line !~ /^contents:[[:space:]]*read$/) { print "余計な権限: " line }
            next
          }
        }
        if ($0 ~ /^[[:space:]]*permissions:/) {
          match($0, /^[[:space:]]*/); ind = RLENGTH
          rest = $0; sub(/^[[:space:]]*permissions:[[:space:]]*/, "", rest); sub(/[[:space:]]*#.*$/, "", rest)
          if (rest != "") {
            r = rest; gsub(/[[:space:]"\x27]/, "", r)
            if (r != "{contents:read}") print "余計な権限: " rest
          } else { inp = 1 }
        }
      }
    ' "${f}")"
    if [ -n "${perm_bad}" ]; then
      ng "${f}: permissions: が contents: read だけではない: ${perm_bad}"
    elif grep -Eq '^[[:space:]]*(permissions:[[:space:]]*\{[[:space:]]*["'"'"']?contents["'"'"']?:[[:space:]]*["'"'"']?read|["'"'"']?contents["'"'"']?:[[:space:]]*["'"'"']?read)' "${f}"; then
      ok "permissions: は contents: read だけ"
    else
      ng "${f}: permissions: に contents: read が無い"
    fi
  fi

  # uses: は actions/checkout と actions/cache だけ
  uses="$(grep -E '^[[:space:]]*(-[[:space:]]+)?uses:' "${f}" | sed -E 's/^[[:space:]]*(-[[:space:]]+)?uses:[[:space:]]*//; s/[[:space:]]*#.*$//; s/["'"'"']//g')"
  if [ -n "${uses}" ]; then
    bad_uses="$(printf '%s\n' "${uses}" | grep -Ev '^actions/(checkout|cache)(@.*)?$' || true)"
    if [ -n "${bad_uses}" ]; then
      ng "${f}: actions/checkout と actions/cache のほかの uses: がある: ${bad_uses}"
    else
      ok "uses: は actions/checkout と actions/cache だけ: $(printf '%s ' ${uses})"
    fi
  else
    ok "uses: は無い（actions/checkout と actions/cache のほかは使っていない）"
  fi

  # sudo と apt がどこにも無い
  hits="$(grep -nEi 'sudo|(^|[^[:alnum:]_])apt([^[:alnum:]_]|$)|apt-get|aptitude' "${f}" || true)"
  if [ -n "${hits}" ]; then
    ng "${f}: sudo か apt がある: ${hits}"
  else
    ok "sudo と apt はどこにも無い"
  fi

  # README の Quick start のコマンドを README から読み出して打つ手順（少なくとも 1 つにあればよい）
  if grep -q 'README\.md' "${f}" && grep -Eiq 'quick[ ._?\[-]*start' "${f}" \
     && grep -Eq '^[[:space:]]*(-[[:space:]]+)?run:' "${f}" \
     && grep -Eq '(^|[^[:alnum:]_])(bash|sh|source|\.)[[:space:]]+[^[:space:]]*quick' "${f}"; then
    ok "README.md の Quick start を読み出して打つ手順がある"
    readme_files="${readme_files} ${f}"
  else
    echo "（${f} には README の Quick start を打つ手順は無い）"
  fi
done <<LIST
${files}
LIST

if [ -z "${readme_files}" ]; then
  ng "ubuntu-latest で走る設定のどれにも、README.md の Quick start のコマンドを読み出して打つ手順が無い"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: すべて確かめた（Quick start を打つ設定:${readme_files}）"
exit 0
