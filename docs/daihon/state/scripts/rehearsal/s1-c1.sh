#!/usr/bin/env bash
# daihon-check: rehearsal/s1-c1
# def-hash: sha256:7c826a50bd4e66d95314aa7adef6316669bb8803455aca57040b4865066b0ac3
# kantoku rehearse は auto のチェックが全部通るまで走らず、理由と次の一手を出す
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if [ ! -d "${src}" ]; then echo "見本 Daihon/examples/v2 がないので実行できない"; exit 77; fi
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからないので実行できない"; exit 77; fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-rehearsal-s1-c1.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-rehearse"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

out="$(KANTOKU_STRONG_MODEL=none kantoku rehearse --root . session-start 2>&1)"
code=$?
printf '%s\n' "${out}"

ok=0
if [ "${code}" -ne 5 ]; then echo "NG: 終了コードが 5 でない（${code}）"; ok=1; fi
if ! printf '%s\n' "${out}" | grep -qF '通し稽古をしません（session-start）'; then
  echo "NG: 「通し稽古をしません（session-start）」が出ない"; ok=1; fi
if ! printf '%s\n' "${out}" | grep -q 'auto のチェックがまだ全部は通って'; then
  echo "NG: auto のチェックがまだ全部は通っていないことが出ない"; ok=1; fi
if ! printf '%s\n' "${out}" | grep -qF '通った 3 / 4'; then
  echo "NG: 「通った 3 / 4」が出ない"; ok=1; fi
if ! printf '%s\n' "${out}" | grep -qE 'kantoku watch --root [^ ]+ --once --scenario session-start'; then
  echo "NG: 次の一手 kantoku watch --root … --once --scenario session-start が出ない"; ok=1; fi
exit "${ok}"
