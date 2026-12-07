#!/usr/bin/env bash
# daihon-check: spike-first/s2-c1
# def-hash: sha256:3e3a0d26935404df05235a7ed8315f8aad4aa579f91c651f3bc2a14b4416ac30
# 先行調査 global-hotkey を「可」で記録すると、daihon status で「可」になり hotkey-resume の依存待ちが消えるか
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
sample="${HOME}/Gekidan/Daihon/examples/sample-project"
# daihon check spike は人の記録なので、エージェントの目印があると記録を断る決まり
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT が付いたシェルでは daihon check spike が記録を断るので、この環境では実行できない"; exit 77
fi
for t in daihon kantoku git; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないので実行できない"; exit 77
  fi
done
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないので実行できない"; exit 77
fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-spike-first-s2c1.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-spike-first"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

# Step 1 の手順（続けて行う前提。結果はここでは見ない）
kantoku spike list --root . >/dev/null 2>&1
KANTOKU_STRONG_MODEL=none PATH="${sample}:${PATH}" \
  kantoku watch --root . --once --force --no-model --json >/dev/null 2>&1
daihon context --scenario hotkey-resume >/dev/null 2>&1

# s2-c1 の手順
cout="$(daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/ 2>&1)"
ccode=$?
printf '%s\n' "${cout}"
echo "daihon check spike の終了コード: ${ccode}"
if [ "${ccode}" -ne 0 ]; then
  echo "NG: daihon check spike global-hotkey --go が終了コード ${ccode} で終わった"; exit 1
fi

out="$(daihon status 2>&1)"
code=$?
printf '%s\n' "${out}"
echo "daihon status の終了コード: ${code}"

fail=0
# 先行調査の欄（「先行調査」の見出し行から次の空行まで）
spikes="$(printf '%s\n' "${out}" | awk '/^先行調査[[:space:]]*$/{f=1; next} f&&/^[[:space:]]*$/{exit} f{print}')"
if [ -z "${spikes}" ]; then
  echo "NG: daihon status に先行調査の欄が出ない"; fail=1
elif ! printf '%s\n' "${spikes}" | grep -Eq '^[[:space:]]*global-hotkey[[:space:]]+可([[:space:]]|$)'; then
  echo "NG: 先行調査の欄で global-hotkey が「可」になっていない"; fail=1
fi

# hotkey-resume の行
hr="$(printf '%s\n' "${out}" | grep -E '^[[:space:]]*\[P[0-9]\][[:space:]]+hotkey-resume[[:space:]]')"
if [ -z "${hr}" ]; then
  echo "NG: daihon status に hotkey-resume の行が出ない"; fail=1
elif printf '%s\n' "${hr}" | grep -qF '依存待ち: spike:global-hotkey'; then
  echo "NG: hotkey-resume の行に「依存待ち: spike:global-hotkey」が残っている"; fail=1
fi
exit "${fail}"
