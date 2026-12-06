#!/usr/bin/env bash
# daihon-check: manual-batch/s1-c3
# def-hash: sha256:d38f385fe44ccbdeb9894844246998632540087756189ef5eaa2d58566926d75
# Daihon/examples/v2 を一時フォルダに写して git の commit を作り、s1-c1・s1-c2 の操作のあと
# `kantoku manual --root . --notify` を 2 回続けて打ち、1 回目は「知らせを出しました」、
# 2 回目は「前回の知らせ（…）から変わっていないので、出していません」と出て、
# .kantoku/notifications.jsonl が 1 行だけであることを確かめる。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない" >&2
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "git が見つからない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "Daihon/examples/v2 の見本が見つからない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-manual"
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || { echo "NG: 写した先に移れない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git の commit を作れない"; exit 1; }

# s1-c1・s1-c2 と同じ操作を先に踏む（知らせは出さない操作）
"${KANTOKU}" manual --root . >/dev/null 2>&1
"${KANTOKU}" manual --root . --json >/dev/null 2>&1

out1="$("${KANTOKU}" manual --root . --notify 2>&1)"
code1=$?
out2="$("${KANTOKU}" manual --root . --notify 2>&1)"
code2=$?

ng=0
if ! printf '%s\n' "${out1}" | grep -q '知らせを出しました'; then
  echo "NG: 1 回目の kantoku manual --notify に「知らせを出しました」が出ない（終了コード ${code1}）"
  printf '%s\n' "${out1}" | tail -n 5 >&2
  ng=1
fi
if ! printf '%s\n' "${out2}" | grep -q '前回の知らせ（.*）から変わっていないので、出していません'; then
  echo "NG: 2 回目の kantoku manual --notify に「前回の知らせ（…）から変わっていないので、出していません」が出ない（終了コード ${code2}）"
  printf '%s\n' "${out2}" | tail -n 5 >&2
  ng=1
fi

if [ ! -f .kantoku/notifications.jsonl ]; then
  echo "NG: .kantoku/notifications.jsonl ができていない"
  exit 1
fi
lines="$(wc -l < .kantoku/notifications.jsonl | tr -d '[:space:]')"
if [ "${lines}" != "1" ]; then
  echo "NG: 知らせが 1 行ではなく ${lines} 行ある"
  ng=1
fi

exit "${ng}"
