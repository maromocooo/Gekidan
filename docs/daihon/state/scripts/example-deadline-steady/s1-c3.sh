#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s1-c3
# def-hash: sha256:23da12db7c8b757831708b91fa4fa5fa3b1543bb8fbe307700f508e1b234dbe1
# 見本をそのまま写した台本で、kantoku spike list と daihon status が期限切れを出さない
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

src="${PWD}/Daihon/examples/v2"
for t in daihon kantoku git; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないので実行できない" >&2; exit 77
  fi
done
if [ ! -d "${src}" ]; then
  echo "見本 Daihon/examples/v2 が見つからないので実行できない" >&2; exit 77
fi

if [ -d "${HOME}/Gekidan/.tmp" ]; then
  T="$(mktemp -d "${HOME}/Gekidan/.tmp/verify-deadline-s1c3.XXXXXX")"
else
  T="$(mktemp -d)"
fi
trap 'rm -rf "${T}"' EXIT

cp -R "${src}/." "${T}/w" || { echo "NG: 見本を写せない"; exit 1; }
cd "${T}/w" || { echo "NG: 写した先に移れない"; exit 1; }
git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗した"; exit 1; }

list_out="$(kantoku spike list --root . 2>&1)"
list_code=$?
printf '%s\n' "${list_out}"
echo "kantoku spike list の終了コード: ${list_code}"

status_out="$(daihon status 2>&1)"
status_code=$?
printf '%s\n' "${status_out}"
echo "daihon status の終了コード: ${status_code}"

ng=0
if [ "${list_code}" -ne 0 ]; then
  echo "NG: kantoku spike list の終了コードが ${list_code} で 0 ではない"; ng=1
fi
if [ "${status_code}" -ne 0 ]; then
  echo "NG: daihon status の終了コードが ${status_code} で 0 ではない"; ng=1
fi
if ! printf '%s\n' "${list_out}" | grep -F 'global-hotkey' | grep -qF '[未決]'; then
  echo "NG: kantoku spike list の global-hotkey の行に [未決] が無い"; ng=1
fi
if printf '%s\n' "${list_out}" | grep -qF '期限切れ'; then
  echo "NG: kantoku spike list の出力に 期限切れ がある"; ng=1
fi
if printf '%s\n' "${status_out}" | grep -qF '期限切れ'; then
  echo "NG: daihon status の出力に 期限切れ がある"; ng=1
fi
exit "${ng}"
