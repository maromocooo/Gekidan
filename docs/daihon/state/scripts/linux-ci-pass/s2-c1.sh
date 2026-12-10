#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s2-c1
# def-hash: sha256:e89006eaa6fdbd868099454f4c516aa098d298c35537d7a6a43319311aefea56
# Kantoku サブモジュールの commit の CI の記録（maromocooo/Kantoku, ci.yml）が成功・テスト通過つきで残っているか確かめる
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので実行できない" >&2
  exit 77
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が無いので実行できない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

k="$(git ls-tree HEAD Kantoku | awk '$2 == "commit" { print $3 }')"
if [ -z "${k}" ]; then
  echo "NG: git ls-tree HEAD Kantoku でサブモジュールの commit が取れない"
  exit 1
fi

if ! daihon ci list --all --json > "${d}/ci.json" 2> "${d}/err.txt"; then
  echo "NG: daihon ci list --all --json が失敗した: $(head -n 1 "${d}/err.txt")"
  exit 1
fi

if ! jq -e 'type == "array"' "${d}/ci.json" >/dev/null 2>&1; then
  echo "NG: daihon ci list --all --json の出力が JSON の配列でない"
  exit 1
fi

jq --arg k "${k}" '
  [ .[]
    | select(.repo == "maromocooo/Kantoku" and .workflow == "ci.yml")
    | select((.commit | type) == "string" and (.commit | length) > 0 and (.commit as $c | $k | startswith($c)))
  ]
  | sort_by(.at // "")
' "${d}/ci.json" > "${d}/match.json" || { echo "NG: CI の記録を jq で絞り込めない"; exit 1; }

n="$(jq 'length' "${d}/match.json")"
if [ -z "${n}" ] || [ "${n}" -lt 1 ]; then
  echo "NG: repo=maromocooo/Kantoku workflow=ci.yml で commit が ${k} の記録が無い"
  exit 1
fi

jq '.[-1]' "${d}/match.json" > "${d}/latest.json"

concl="$(jq -r '.conclusion // ""' "${d}/latest.json")"
if [ "${concl}" != "success" ]; then
  echo "NG: 一番新しい記録の conclusion が success でない（${concl}）"
  exit 1
fi

if ! jq -e '(.tests | type) == "object"' "${d}/latest.json" >/dev/null; then
  echo "NG: 一番新しい記録に tests が無い"
  exit 1
fi

if ! jq -e '(.tests.passed | type) == "number" and .tests.passed >= 1' "${d}/latest.json" >/dev/null; then
  echo "NG: 一番新しい記録の tests の通過が 1 以上でない（$(jq -c '.tests' "${d}/latest.json")）"
  exit 1
fi

if ! jq -e '(.tests.failed | type) == "number" and .tests.failed == 0' "${d}/latest.json" >/dev/null; then
  echo "NG: 一番新しい記録の tests の失敗が 0 でない（$(jq -c '.tests' "${d}/latest.json")）"
  exit 1
fi

url="$(jq -r '.run_url // ""' "${d}/latest.json")"
case "${url}" in
  https://github.com/maromocooo/Kantoku/actions/runs/*) ;;
  *)
    echo "NG: 一番新しい記録の run_url が https://github.com/maromocooo/Kantoku/actions/runs/ で始まらない（${url}）"
    exit 1
    ;;
esac

echo "OK: Kantoku ${k} の CI の記録 conclusion=success tests=$(jq -c '.tests' "${d}/latest.json") ${url}"
exit 0
