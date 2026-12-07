#!/usr/bin/env bash
# daihon-check: judge-select/s1-c3
# def-hash: sha256:c3cad54102952ec2996f235b74ba45476199063d91ac15105ce1d196b4deff88
# 判定モデルを local に戻したあと、judge log に heuristic の件数が出て、JSON の by_kind に log_matches と needs_reverify がある
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからない"; exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからない"; exit 77
fi
src="${HOME}/Gekidan/Daihon/examples/v2"
sample="${HOME}/Gekidan/Daihon/examples/sample-project"
if [ ! -d "${src}" ] || [ ! -d "${sample}" ]; then
  echo "Daihon の見本が見つからない"; exit 77
fi

base="${HOME}/Gekidan/.tmp"
if [ -d "${base}" ]; then
  d="$(mktemp -d "${base}/judge-select-s1c3.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

# s1-c1・s1-c2 と同じ準備（見本を写して git にし、local で 1 回、off で 1 回見張る）
w="${d}/try-judge-select"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || { echo "NG: 写した先に入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }
KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json >"${d}/w1.json" 2>"${d}/w1.err"
kantoku judge --root . --use off >"${d}/j1.txt" 2>&1 \
  || { echo "NG: kantoku judge --use off が失敗した（$(head -n 1 "${d}/j1.txt")）"; exit 1; }
KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json >"${d}/w2.json" 2>"${d}/w2.err"

# このチェックの操作
if ! kantoku judge --root . --use local >"${d}/j2.txt" 2>&1; then
  echo "NG: kantoku judge --use local が失敗した（$(head -n 1 "${d}/j2.txt")）"; exit 1
fi

fail=0

log_txt="${d}/log.txt"
if ! kantoku judge log --root . >"${log_txt}" 2>&1; then
  echo "NG: kantoku judge log が失敗した（$(head -n 1 "${log_txt}")）"; fail=1
fi
if ! grep -Eq 'heuristic[^0-9]*[0-9]+' "${log_txt}"; then
  echo "NG: kantoku judge log に heuristic の判定の件数が出ない"; fail=1
fi

log_json="${d}/log.json"
if ! kantoku judge log --root . --json >"${log_json}" 2>"${d}/logj.err"; then
  echo "NG: kantoku judge log --json が失敗した（$(head -n 1 "${d}/logj.err")）"; exit 1
fi
if ! jq -e . "${log_json}" >/dev/null 2>&1; then
  echo "NG: kantoku judge log --json の出力が JSON でない"; exit 1
fi
if ! jq -e '[.. | objects | select(has("by_kind")) | .by_kind | objects | select(has("log_matches") and has("needs_reverify"))] | length > 0' "${log_json}" >/dev/null 2>&1; then
  echo "NG: JSON の by_kind に log_matches と needs_reverify がそろっていない"; fail=1
fi

exit "${fail}"
