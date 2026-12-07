#!/usr/bin/env bash
# daihon-check: spike-first/s1-c1
# def-hash: sha256:077b10eaa5139fb9de183fc9e24e5d4c7272cc9aeefcb620b4f9376e4f3fd8da
# kantoku spike list で、先に片づける先行調査・待っているシナリオ・次に着手できるシナリオが分かるか
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if ! command -v kantoku >/dev/null 2>&1; then
  echo "kantoku が見つからないので実行できない"; exit 77
fi
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないので実行できない"; exit 77
fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-spike-first-s1c1.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-spike-first"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

out="$(kantoku spike list --root . 2>&1)"
code=$?
printf '%s\n' "${out}"
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku spike list が終了コード ${code} で終わった"; exit 1
fi

# global-hotkey の項目（「- global-hotkey」の行から空行まで）
block="$(printf '%s\n' "${out}" | awk '/^- global-hotkey/{f=1} f&&/^[[:space:]]*$/{exit} f{print}')"
fail=0
if [ -z "${block}" ]; then
  echo "NG: global-hotkey の項目が出ない"; exit 1
fi
if ! printf '%s\n' "${block}" | head -n 1 | grep -q '未決'; then
  echo "NG: global-hotkey が「未決」と出ない"; fail=1
fi
if ! printf '%s\n' "${block}" | grep -q '待っているシナリオ:.*hotkey-resume'; then
  echo "NG: global-hotkey の待っているシナリオに hotkey-resume が出ない"; fail=1
fi
if ! printf '%s\n' "${out}" | grep -q '先に片づける先行調査: global-hotkey'; then
  echo "NG: 「先に片づける先行調査: global-hotkey」が出ない"; fail=1
fi
if ! printf '%s\n' "${out}" | grep -q '次に着手できるシナリオ: session-start'; then
  echo "NG: 「次に着手できるシナリオ: session-start」が出ない"; fail=1
fi
exit "${fail}"
