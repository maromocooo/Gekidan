#!/usr/bin/env bash
# daihon-check: fix-queue-reason/s1-c1
# def-hash: sha256:292d95811c023b459a43c24bd8674deec0bad42c018c2f3da05404c9d8a94115
# 作るの項目（reason=build、checks 空）が順番待ちに数えられ、validate がエラーを出さないことを確かめる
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
printf '%s' '{"daihon":2,"entries":[{"scenario":"session-start","checks":[],"at":"2026-12-06T10:00:00+09:00","reason":"build"}]}' > "${D}/w/daihon/state/fix-queue.json"

cd "${D}/w" || { echo "NG: 写した先に入れない"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}"

daihon view --out "${D}/page.html" > "${D}/view.out" 2>&1
validate_out="$(daihon validate 2>&1; echo "exit=$?")"
echo "${validate_out}"

fail=0
if [ ! -f "${D}/page.html" ]; then
  echo "NG: daihon view でページが書き出されない"
  fail=1
elif ! grep -qF '修正ループの順番待ち <b>1</b> 件' "${D}/page.html"; then
  echo "NG: page.html に「修正ループの順番待ち <b>1</b> 件」が無い（作るの項目が順番待ちに数えられていない）"
  fail=1
fi

if ! printf '%s\n' "${validate_out}" | grep -qx 'exit=0'; then
  echo "NG: daihon validate の終了コードが 0 でない"
  fail=1
fi

if printf '%s\n' "${validate_out}" | grep 'fix-queue' | grep -qiE 'エラー|error'; then
  echo "NG: daihon validate の出力に fix-queue を含むエラーの行がある"
  fail=1
fi

exit "${fail}"
