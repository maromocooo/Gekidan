#!/usr/bin/env bash
# daihon-check: agent-context/s1-c2
# def-hash: sha256:8e4ed047370c707c672922252d69e22ff035e21c4ede4c54bfd0e5e2ef429347
# Daihon の見本 examples/v2 を一時フォルダに写し、
# `daihon context --scenario done-notify --for worker | grep -c 'sample-cli init\|sample-cli handoff'`
# が 0 と出る（session-start・session-handoff の手順が入っていない）ことを確かめる。
set -u

if [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないため、この環境では実行できない"
  exit 77
fi

# 見本の原本: リポジトリの Daihon/examples/v2 を優先し、なければ ~/Gekidan のもの
src=""
if [ -d "Daihon/examples/v2" ]; then
  src="$(pwd)/Daihon/examples/v2"
elif [ -d "${HOME}/Gekidan/Daihon/examples/v2" ]; then
  src="${HOME}/Gekidan/Daihon/examples/v2"
else
  echo "Daihon/examples/v2 が見つからないため、この環境では実行できない"
  exit 77
fi

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-agent-context-s1-c2.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

cp -R "${src}" "${d}/try-context" || { echo "NG: 見本を一時フォルダに写せない"; exit 1; }
cd "${d}/try-context" || { echo "NG: 一時フォルダに入れない"; exit 1; }

# daihon context 自体が失敗して出力が空でも grep -c は 0 を出すので、先に成否を見る
daihon context --scenario done-notify --for worker >"${d}/out.txt" 2>"${d}/err.txt"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon context が終了コード ${code} で終わった: $(head -n 3 "${d}/err.txt" | tr '\n' ' ')"
  exit 1
fi

# 手順どおりのパイプで数を出す（grep -c は 0 件のとき終了コード 1 なので、出力だけを見る）
count="$(daihon context --scenario done-notify --for worker 2>/dev/null | grep -c 'sample-cli init\|sample-cli handoff')"
count="$(printf '%s' "${count}" | tr -d '[:space:]')"
if [ "${count}" != "0" ]; then
  hits="$(grep 'sample-cli init\|sample-cli handoff' "${d}/out.txt" | head -n 2 | tr '\n' ' ')"
  echo "NG: grep -c の出力が 0 でなく「${count}」と出た（session-start・session-handoff の手順が混ざっている）: ${hits}"
  exit 1
fi

exit 0
