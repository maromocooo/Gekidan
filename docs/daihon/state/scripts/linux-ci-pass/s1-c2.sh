#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s1-c2
# def-hash: sha256:571f8caa6fb2cb5a1eb1750323373c0b9f6bf3ab8016162c18765755b115cb0e
# 作業中のフォルダの Daihon/.github/workflows/ci.yml が、Linux で dev への push と
# pull_request で走り、cargo build --workspace と cargo test --workspace を走らせ、sudo と apt を使わないこと。
set -u

src="Daihon/.github/workflows/ci.yml"
if [ ! -f "${src}" ]; then
  echo "NG: 作業中のフォルダに ${src} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp "${src}" "${d}/ci.yml"
ci="${d}/ci.yml"
# コメント行を除いた本文（手順があるかはこちらで見る）
grep -vE '^[[:space:]]*#' "${ci}" >"${d}/body.yml"
body="${d}/body.yml"

fail=0
ng() { echo "NG: $1"; fail=1; }

# runs-on: ubuntu-latest
grep -qE '^[[:space:]]*runs-on:[[:space:]]*["'\'']?ubuntu-latest["'\'']?[[:space:]]*$' "${body}" \
  || ng "runs-on: ubuntu-latest が無い"

# on: ブロックを取り出す（トップレベルの on: から次のトップレベルのキーまで）
awk '
  /^(on|"on"|'\''on'\''):/ { inon = 1; print; next }
  inon && /^[^[:space:]#]/ { inon = 0 }
  inon { print }
' "${body}" >"${d}/on.yml"
if [ ! -s "${d}/on.yml" ]; then
  ng "トップレベルの on: が無い"
else
  # 各イベントの中身を取り出して、branches に dev があるかを見る
  # 出力: event<TAB>has_branches(0/1)<TAB>has_dev(0/1)
  awk '
    function flush() {
      if (ev != "") printf "%s\t%d\t%d\n", ev, hb, hd
    }
    {
      line = $0
      # on: 行に 1 行で書いた形（on: [push, pull_request] / on: push）
      if (line ~ /^(on|"on"|'\''on'\''):[[:space:]]*[^[:space:]]/) {
        rest = line; sub(/^[^:]*:[[:space:]]*/, "", rest)
        gsub(/[\[\]",'\'']/, " ", rest)
        n = split(rest, a, /[[:space:]]+/)
        for (i = 1; i <= n; i++) if (a[i] != "") printf "%s\t0\t0\n", a[i]
        next
      }
      if (line ~ /^(on|"on"|'\''on'\''):/) next
      match(line, /^[[:space:]]*/); ind = RLENGTH
      if (base == "" && line ~ /[^[:space:]]/) base = ind
      if (line ~ /[^[:space:]]/ && ind == base) {
        flush()
        e = line; sub(/^[[:space:]]*-?[[:space:]]*/, "", e); sub(/:.*/, "", e)
        ev = e; hb = 0; hd = 0; inb = 0
        next
      }
      if (line ~ /^[[:space:]]*branches:/) {
        hb = 1; inb = 1; bind = ind
        if (line ~ /(^|[^A-Za-z0-9_\/-])dev([^A-Za-z0-9_\/-]|$)/) { sub(/^[^:]*:/, "", line); if (line ~ /(^|[^A-Za-z0-9_\/-])dev([^A-Za-z0-9_\/-]|$)/) hd = 1 }
        next
      }
      if (inb) {
        if (ind > bind || line ~ /^[[:space:]]*-/) {
          if (line ~ /^[[:space:]]*-[[:space:]]*["'\'']?dev["'\'']?[[:space:]]*$/) hd = 1
          next
        }
        inb = 0
      }
    }
    END { flush() }
  ' "${d}/on.yml" >"${d}/events.tsv"

  for ev in push pull_request; do
    row="$(awk -F '\t' -v e="${ev}" '$1 == e { print; exit }' "${d}/events.tsv")"
    if [ -z "${row}" ]; then
      ng "on: に ${ev} が無い"
      continue
    fi
    hb="$(printf '%s\n' "${row}" | cut -f2)"
    hd="$(printf '%s\n' "${row}" | cut -f3)"
    if [ "${hb}" = "1" ] && [ "${hd}" != "1" ]; then
      ng "on: の ${ev} の branches に dev が無い"
    fi
  done
fi

# 手順（コメント以外）にあるか（cargo +1.89 のようなツールチェーン指定も認める）
need() {
  local pat="$1" label="$2"
  grep -qE -- "${pat}" "${body}" || ng "${label} を走らせる手順が無い"
}
need 'cargo([[:space:]]+\+[^[:space:]]+)?[[:space:]]+build[[:space:]]+(.*[[:space:]])?--workspace([^A-Za-z0-9_-]|$)' '`cargo build --workspace`'
need 'cargo([[:space:]]+\+[^[:space:]]+)?[[:space:]]+test[[:space:]]+(.*[[:space:]])?--workspace([^A-Za-z0-9_-]|$)' '`cargo test --workspace`'

# sudo と apt はどこにも無い（コメントも含めて全体で見る）
if grep -nEw 'sudo' "${ci}" >"${d}/sudo.txt"; then
  ng "sudo がある: $(head -n 1 "${d}/sudo.txt")"
fi
if grep -nEw 'apt|apt-get|apt-cache' "${ci}" >"${d}/apt.txt"; then
  ng "apt がある: $(head -n 1 "${d}/apt.txt")"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: ci.yml は ubuntu-latest・dev への push と pull_request・cargo build --workspace と cargo test --workspace があり、sudo と apt は無い"
exit 0
