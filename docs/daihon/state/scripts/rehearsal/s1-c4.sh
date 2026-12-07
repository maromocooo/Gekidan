#!/usr/bin/env bash
# daihon-check: rehearsal/s1-c4
# def-hash: sha256:5b2b627510caada2985b44440509dcd755fbd7551e63ea2aee9f24fdc56bf4a6
# kantoku watch の --rehearse と --no-model は一緒に使えず、終了コード 2 で止まる
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

src="${HOME}/Gekidan/Daihon/examples/v2"
if [ ! -d "${src}" ]; then echo "見本 Daihon/examples/v2 がないので実行できない"; exit 77; fi
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからないので実行できない"; exit 77; fi

mkdir -p "${HOME}/Gekidan/.tmp"
d="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-rehearsal-s1-c4.XXXXXX")"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-rehearse"
cp -R "${src}" "${w}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  || { echo "NG: git の準備に失敗した"; exit 1; }

out="$(kantoku watch --root . --once --scenario session-start --force --rehearse --no-model 2>&1)"
code=$?
printf '%s\n' "${out}"

ok=0
if [ "${code}" -ne 2 ]; then echo "NG: 終了コードが 2 でない（${code}）"; ok=1; fi
if ! printf '%s\n' "${out}" | grep -E -e '--rehearse' | grep -qE -e '--no-model'; then
  echo "NG: --rehearse と --no-model が一緒に使えないことが出ない"; ok=1
elif ! printf '%s\n' "${out}" | grep -qiE 'cannot be used with|一緒に使えない|同時に使えない|conflict'; then
  echo "NG: --rehearse と --no-model が一緒に使えないことが出ない"; ok=1
fi
exit "${ok}"
