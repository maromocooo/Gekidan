#!/usr/bin/env bash
# daihon-check: persona-keep-approved/s1-c2
# def-hash: sha256:ac9c46aa4aa780f16ac829217f08e825866a701c391b4271d8beea8dae8d9f80
# sakka prompt の出力に、承認済みのペルソナを書き換えない決まりの行があるか確かめる
set -u

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "sakka の実行ファイルが無いので、この環境では確かめられない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: 見本 Daihon/examples/v2 が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${W}/app" || { echo "NG: 写しのフォルダに移れない"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" sakka prompt --root . > "${W}/prompt.txt"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: sakka prompt が終了コード ${code} で終わった"
  exit 1
fi

if grep -F '承認済みのペルソナ' "${W}/prompt.txt" | grep -F '新しい種類の使い手' | grep -qF '書き換えない'; then
  exit 0
fi

echo "NG: prompt.txt に「承認済みのペルソナ」と「新しい種類の使い手」と「書き換えない」を含む行が無い"
exit 1
