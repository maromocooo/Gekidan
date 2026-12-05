#!/usr/bin/env bash
# daihon-check: write-close-and-allow/s2-c2
# def-hash: sha256:e6f6d9bd62d38cbc9db6b68d0f4c39915ea8b7121d2d0da3a98a9d7bb6d8abc7
# 人が記録したあとに同じファイルがほかに書き換えられたら、人の記録とみなされず、
# 注意の一覧（半角空白 2 つで始まる行）に done-notify.json が出る
set -u

ROOT="$(pwd)"
for t in daihon sakka; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${t} の実行ファイルが無いので実行できない"
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "Daihon/examples/v2 が無いので実行できない"
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無いので実行できない"; exit 77; }

mkdir -p "${ROOT}/.tmp"
W="$(mktemp -d "${ROOT}/.tmp/try-write-after-human.XXXXXX")"
trap 'rm -rf "${W}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本の写しが作れない"; exit 1; }
cd "${W}/app" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗した"; exit 1; }

# 偽の Sakka: 人の口で記録したあとに、同じファイルをほかが書き換える
PATH="${ROOT}/.tools/bin:${PATH}" \
SAKKA_AGENT_CMD="sh -c 'daihon check done-notify s2-c2 --pass --device test-display && echo >> daihon/state/scenarios/done-notify.json'" \
  sakka write --root . --no-commit > "${W}/out4.txt" 2>&1
code=$?

OUT="${W}/out4.txt"
WARN='注意: Sakka が書かない場所（state/）'
fail=0

if [ "${code}" != "0" ]; then
  echo "NG: sakka write の終了コードが 0 でない（${code}）"
  fail=1
fi

if ! grep -qF -- "${WARN}" "${OUT}"; then
  echo "NG: out4.txt に「注意: Sakka が書かない場所（state/）」の行が無い"
  fail=1
else
  # 注意の行のすぐ後に続く、半角空白 2 つで始まる行（連続するもの）を集める
  block="$(awk -v warn="${WARN}" '
    found == 1 { if (substr($0, 1, 2) == "  ") { print; next } else { exit } }
    index($0, warn) > 0 { found = 1 }
  ' "${OUT}")"
  if ! printf '%s\n' "${block}" | grep -qF 'daihon/state/scenarios/done-notify.json'; then
    echo "NG: 注意の行のすぐ後に続く半角空白 2 つで始まる行に daihon/state/scenarios/done-notify.json が無い"
    fail=1
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out4.txt ---"
  cat "${OUT}"
  exit 1
fi
exit 0
