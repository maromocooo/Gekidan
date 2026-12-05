#!/usr/bin/env bash
# daihon-check: fix-cwd-and-next/s1-c1
# def-hash: sha256:d7f3907517bbd17b82f77cdf025061be60d8859186308f1c90694a5f8ed684ab
# リポジトリのルートで、--root を取るサブコマンドの --help を 1 つずつ実行し、
# どれも終了コード 0 で、Usage: で始まる行に --root が無いことを確かめる。

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "Kantoku/target/release/kantoku" ]; then
  KANTOKU="Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
check() {
  local label="$*"
  local code=0
  "${KANTOKU}" "$@" --help >"${d}/out.txt" 2>&1 || code=$?
  if [ "${code}" -ne 0 ]; then
    echo "NG: kantoku ${label} --help の終了コードが ${code}" >&2
    fail=1
  fi
  local bad
  bad="$(grep '^Usage:' "${d}/out.txt" | grep -e '--root' || true)"
  if [ -n "${bad}" ]; then
    echo "NG: kantoku ${label} --help の Usage 行に --root がある: ${bad}" >&2
    fail=1
  fi
  if [ "${code}" -eq 0 ] && [ -z "${bad}" ]; then
    echo "OK: kantoku ${label} --help"
  fi
}

check fix
check status
check manual
check rehearse
check spike run
check spike list
check notify
check judge log

exit "${fail}"
