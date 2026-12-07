#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s1-c2
# def-hash: sha256:2c505d258d485748919533b2d2d99306aee727130888c657cfd896e1942e93c2
# Daihon の origin/dev の .github/workflows/ci.yml が Linux で dev への push / pull_request で
# cargo build --workspace と cargo test --workspace を走らせ、sudo と apt を使わないことを確かめる。
set -u

repo="${HOME}/Gekidan/Daihon"
if [ ! -d "${repo}/.git" ] && [ ! -f "${repo}/.git" ]; then
  echo "Daihon のリポジトリ（\$HOME/Gekidan/Daihon）が無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
ci="${d}/ci.yml"

if ! git -C "${repo}" fetch -q origin 2>"${d}/fetch.err"; then
  echo "origin から fetch できない（ネットワークが無い？）: $(head -n 1 "${d}/fetch.err")"
  exit 77
fi
if ! git -C "${repo}" show origin/dev:.github/workflows/ci.yml >"${ci}" 2>"${d}/show.err"; then
  echo "NG: origin/dev に .github/workflows/ci.yml が無い: $(head -n 1 "${d}/show.err")"
  exit 1
fi

fail=0

# runs-on: ubuntu-latest
if ! grep -Eq '^[[:space:]]*runs-on:[[:space:]]*["'\'']?ubuntu-latest["'\'']?[[:space:]]*(#.*)?$' "${ci}"; then
  echo "NG: runs-on: ubuntu-latest が無い"
  fail=1
fi

# on: の範囲を取り出す（行頭の on: から、次の字下げの無い行まで）
awk '
  /^["'\'']?on["'\'']?:/ { inon = 1; sub(/^["'\'']?on["'\'']?:/, ""); print; next }
  inon && /^[^[:space:]#]/ { inon = 0 }
  inon { print }
' "${ci}" >"${d}/on.txt"
if [ ! -s "${d}/on.txt" ] && ! grep -Eq '^["'\'']?on["'\'']?:' "${ci}"; then
  echo "NG: on: が無い"
  fail=1
fi

# on: の中のイベントごとのブロックを取り出す（イベント名の行から、同じかより浅い字下げの行まで）
event_block() {
  awk -v ev="$1" '
    function indent(s) { match(s, /^[[:space:]]*/); return RLENGTH }
    {
      line = $0
      stripped = line; sub(/^[[:space:]]*/, "", stripped)
      if (inev) {
        if (stripped == "" || stripped ~ /^#/) { print; next }
        if (indent(line) <= evind) { inev = 0 } else { print; next }
      }
      if (stripped ~ ("^(- *)?" ev "[[:space:]]*(:|$)")) { inev = 1; evind = indent(line); print; next }
    }
  ' "${d}/on.txt"
}

# 1 行の書き方（on: [push, pull_request] や on: push）も受ける
on_inline="$(head -n 1 "${d}/on.txt")"

check_event() {
  ev="$1"
  blk="$(event_block "${ev}")"
  if [ -z "${blk}" ]; then
    if printf '%s\n' "${on_inline}" | grep -Eq "(^|[^A-Za-z_])${ev}([^A-Za-z_]|$)"; then
      return 0   # ブランチの絞り込み無し = すべてのブランチ（dev を含む）
    fi
    echo "NG: on: に ${ev} が無い"
    return 1
  fi
  if printf '%s\n' "${blk}" | grep -Eq '^[[:space:]]*branches:'; then
    if printf '%s\n' "${blk}" | grep -Eq "(^|[^A-Za-z0-9_./-])[\"']?dev[\"']?([^A-Za-z0-9_./-]|$)" \
       && printf '%s\n' "${blk}" | sed -n '/branches:/,$p' | grep -Eq "(^|[^A-Za-z0-9_./-])[\"']?dev[\"']?([^A-Za-z0-9_./-]|$)"; then
      return 0
    fi
    echo "NG: on: の ${ev} の branches に dev が無い"
    return 1
  fi
  if printf '%s\n' "${blk}" | grep -Eq '^[[:space:]]*branches-ignore:' \
     && printf '%s\n' "${blk}" | grep -Eq "(^|[^A-Za-z0-9_./-])[\"']?dev[\"']?([^A-Za-z0-9_./-]|$)"; then
    echo "NG: on: の ${ev} が dev を除いている"
    return 1
  fi
  return 0
}

check_event push || fail=1
check_event pull_request || fail=1

# 手順の中のコマンド（コメント行と name: 行を除く）
grep -Ev '^[[:space:]]*#|^[[:space:]]*-?[[:space:]]*name:' "${ci}" >"${d}/cmds.txt"
if ! grep -Eq 'cargo([[:space:]]+\+[^[:space:]]+)?[[:space:]]+build[[:space:]]+(.*[[:space:]])?--workspace' "${d}/cmds.txt"; then
  echo "NG: cargo build --workspace を走らせる手順が無い"
  fail=1
fi
if ! grep -Eq 'cargo([[:space:]]+\+[^[:space:]]+)?[[:space:]]+test[[:space:]]+(.*[[:space:]])?--workspace' "${d}/cmds.txt"; then
  echo "NG: cargo test --workspace を走らせる手順が無い"
  fail=1
fi

# sudo と apt はどこにも無い（apt-get なども含む）
if grep -Eiwq 'sudo' "${ci}"; then
  echo "NG: sudo がある: $(grep -Eiwn 'sudo' "${ci}" | head -n 1)"
  fail=1
fi
if grep -Eiwq 'apt' "${ci}"; then
  echo "NG: apt がある: $(grep -Eiwn 'apt' "${ci}" | head -n 1)"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: ci.yml は ubuntu-latest、dev への push と pull_request、cargo build/test --workspace、sudo と apt なし"
exit 0
