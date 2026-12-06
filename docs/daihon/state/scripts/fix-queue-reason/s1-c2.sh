#!/usr/bin/env bash
# daihon-check: fix-queue-reason/s1-c2
# def-hash: sha256:bd6597f7e3baedd1d7565c78a94917b173f3fbbe8b39537140dfcb90b80de68f
# 作るの項目でも、人の確認待ち（done-notify）と見送り（cloud-sync）は順番待ちに数えられないことを確かめる
set -u

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/daihon" ]; then
  echo "daihon の実行ファイルが .tools/bin に無い"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${D}/w" || { echo "NG: 見本の写しに失敗"; exit 1; }
printf '%s' '{"daihon":2,"entries":[{"scenario":"done-notify","checks":[],"at":"2026-12-06T10:00:00+09:00","reason":"build"},{"scenario":"cloud-sync","checks":[],"at":"2026-12-06T10:00:00+09:00","reason":"build"}]}' > "${D}/w/daihon/state/fix-queue.json"

cd "${D}/w" || { echo "NG: 写した先に入れない"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

daihon view --out "${D}/page.html" > "${D}/view.out" 2>&1
code=$?
cat "${D}/view.out"

if [ ! -f "${D}/page.html" ]; then
  echo "NG: daihon view でページが書き出されない（終了コード ${code}）"
  exit 1
fi
if grep -qF '修正ループの順番待ち' "${D}/page.html"; then
  echo "NG: page.html に「修正ループの順番待ち」がある（人の確認待ちか見送りの作るの項目が順番待ちに残っている）"
  grep -oE '修正ループの順番待ち[^<]*(<b>[0-9]+</b>[^<]*)?' "${D}/page.html" | head -3
  exit 1
fi
exit 0
