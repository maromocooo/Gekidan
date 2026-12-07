#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s1-c3
# def-hash: sha256:37a493a8fedfa4af9ec1dbe6bdfb6a97b61e882d78f6298a2d1141caf00d4486
# Sakka の origin/main の .github/workflows/ci.yml を読み、
# runs-on: ubuntu-latest、on: に main への push と pull_request、
# cargo build と cargo test の手順があり、sudo と apt がどこにも無いことを確かめる。
set -u

repo="${HOME}/Gekidan/Sakka"
if [ ! -d "${repo}" ]; then
  echo "この環境には Sakka のリポジトリ（~/Gekidan/Sakka）が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
ci="${d}/ci.yml"

if ! git -C "${repo}" fetch -q origin; then
  echo "origin から fetch できない（ネットワークなど）"
  exit 77
fi

if ! git -C "${repo}" show origin/main:.github/workflows/ci.yml > "${ci}" 2> "${d}/err"; then
  echo "NG: origin/main に .github/workflows/ci.yml が無い（$(head -n 1 "${d}/err")）"
  exit 1
fi

ng=0

# runs-on: ubuntu-latest
if ! grep -Eq '^[[:space:]]*runs-on:[[:space:]]*["'\'']?ubuntu-latest["'\'']?[[:space:]]*(#.*)?$' "${ci}"; then
  echo "NG: runs-on: ubuntu-latest が無い"
  ng=1
fi

# on: のブロック（行頭の on: から次の行頭のキーまで）を取り出す
awk '
  /^["'\'']?on["'\'']?:/ { inon = 1; sub(/^["'\'']?on["'\'']?:/, ""); print; next }
  inon && /^[^[:space:]#]/ { inon = 0 }
  inon { print }
' "${ci}" > "${d}/on.txt"

if [ ! -s "${d}/on.txt" ] && ! grep -Eq '^["'\'']?on["'\'']?:' "${ci}"; then
  echo "NG: on: が無い"
  exit 1
fi

# push / pull_request の節を取り出す（節の中身は、その次の同じ深さのキーまで）
section() {
  awk -v key="$1" '
    function indent(s) { match(s, /^[[:space:]]*/); return RLENGTH }
    {
      if (insec) {
        if ($0 ~ /^[[:space:]]*$/ || $0 ~ /^[[:space:]]*#/) { print; next }
        if (indent($0) <= base) { insec = 0 } else { print; next }
      }
      if ($0 ~ ("^[[:space:]]*" key "[[:space:]]*:")) {
        insec = 1; found = 1; base = indent($0)
        line = $0; sub(("^[[:space:]]*" key "[[:space:]]*:"), "", line); print line
      } else if ($0 ~ ("(^|[[,{ ])" key "([],} ]|$)")) {
        # on: [push, pull_request] のような書き方
        found = 1; print "__ALL__"
      }
    }
    END { if (!found) exit 1 }
  ' "${d}/on.txt"
}

has_main() {
  # branches の指定が無ければすべてのブランチ（main を含む）。あれば main を含むこと。
  if grep -Eq 'branches[[:space:]]*:' "$1"; then
    grep -Eq '(^|[^[:alnum:]_/.-])main([^[:alnum:]_/.-]|$)' "$1"
  else
    return 0
  fi
}

if section push > "${d}/push.txt"; then
  if grep -q '__ALL__' "${d}/push.txt"; then
    :
  elif ! has_main "${d}/push.txt"; then
    echo "NG: on: の push に main が無い"
    ng=1
  fi
else
  echo "NG: on: に push が無い"
  ng=1
fi

if section pull_request > "${d}/pr.txt"; then
  if grep -q '__ALL__' "${d}/pr.txt"; then
    :
  elif ! has_main "${d}/pr.txt"; then
    echo "NG: on: の pull_request の branches に main が無い"
    ng=1
  fi
else
  echo "NG: on: に pull_request が無い"
  ng=1
fi

# cargo build と cargo test の手順（コメント行は除く）
grep -Ev '^[[:space:]]*#' "${ci}" > "${d}/nocomment.yml"
if ! grep -Eq 'cargo([[:space:]]+\+[^[:space:]]+)?[[:space:]]+build' "${d}/nocomment.yml"; then
  echo "NG: cargo build を走らせる手順が無い"
  ng=1
fi
if ! grep -Eq 'cargo([[:space:]]+\+[^[:space:]]+)?[[:space:]]+test' "${d}/nocomment.yml"; then
  echo "NG: cargo test を走らせる手順が無い"
  ng=1
fi

# sudo と apt はどこにも無い
if grep -Eiq 'sudo' "${ci}"; then
  echo "NG: sudo がある（$(grep -Ein 'sudo' "${ci}" | head -n 1)）"
  ng=1
fi
if grep -Eiq '(^|[^[:alnum:]_])apt([^[:alnum:]_]|$)|apt-get' "${ci}"; then
  echo "NG: apt がある（$(grep -Ein '(^|[^[:alnum:]_])apt([^[:alnum:]_]|$)|apt-get' "${ci}" | head -n 1)）"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: runs-on: ubuntu-latest、on: に main への push と pull_request、cargo build と cargo test の手順があり、sudo と apt は無い"
exit 0
