#!/usr/bin/env bash
# daihon-check: v1-migrate/s2-c1
# def-hash: sha256:a4b4d1ce744e26e82efb5f6c8570bf9ed137de31d7c4fb9c529a7c91bbec085d
# v1 の見本（Daihon/examples/scenarios）を写した git リポジトリで、s1-c1〜s1-c3 の続きとして
# daihon validate と sakka prompt --root . を実行し、validate が終了コード 1 で V2-CHECK-ARROW のエラー、
# V2-CONTENT-TODO と V2-LAYOUT-V1-LEFTOVER の警告を出し、sakka prompt の「このセッションでやること」に
# 移行の書き直し（書き残し 2 件、区切りのないチェック 14 件）を先に片づけるか聞く、と出ることを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/scenarios" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/scenarios" ]; then
  echo "見本（Daihon/examples/scenarios）が見つからない"; exit 77
fi
for t in daihon sakka git awk grep; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が見つからない"; exit 77; }
done

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
w="${d}/try-migrate"
mkdir "${w}" || { echo "NG: 一時フォルダを作れない"; exit 1; }
cp -R "${examples}/scenarios" "${w}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

# s1-c1〜s1-c3 の手順（ここでは結果を確かめない）
daihon migrate --dry-run >/dev/null 2>&1
if ! daihon migrate >/dev/null 2>&1; then
  echo "NG: 前提の daihon migrate が失敗した"; exit 1
fi
daihon status >/dev/null 2>&1

vout="$(daihon validate 2>&1)"
vcode=$?
echo "${vout}"
echo "--- daihon validate の終了コード: ${vcode}"

pout="$(sakka prompt --root . 2>&1)"
pcode=$?
echo "--- sakka prompt --root . の終了コード: ${pcode}"

# 「このセッションでやること」の節（見出しから次の区切り線 ========== の手前まで）
sess="$(printf '%s\n' "${pout}" | awk '
  /^#+ *([0-9]+\. *)?このセッションでやること/ { inb = 1; print; next }
  inb && /^==========/ { inb = 0 }
  inb { print }
')"
echo "--- 「このセッションでやること」:"
echo "${sess}"

ok=0
if [ "${vcode}" -ne 1 ]; then
  echo "NG: daihon validate の終了コードが 1 でない（${vcode}）"; ok=1
fi
if ! printf '%s\n' "${vout}" | grep -F 'V2-CHECK-ARROW' | grep -qF 'エラー'; then
  echo "NG: daihon validate が V2-CHECK-ARROW のエラーを出さない"; ok=1
fi
if ! printf '%s\n' "${vout}" | grep -F 'V2-CONTENT-TODO' | grep -qF '警告'; then
  echo "NG: daihon validate が V2-CONTENT-TODO の警告を出さない"; ok=1
fi
if ! printf '%s\n' "${vout}" | grep -F 'V2-LAYOUT-V1-LEFTOVER' | grep -qF '警告'; then
  echo "NG: daihon validate が V2-LAYOUT-V1-LEFTOVER の警告を出さない"; ok=1
fi

if [ -z "${sess}" ]; then
  echo "NG: sakka prompt に「このセッションでやること」の節が出ない"; exit 1
fi
mig="$(printf '%s\n' "${sess}" | grep -F '移行の書き直し')"
if [ -z "${mig}" ]; then
  echo "NG: 「このセッションでやること」に移行の書き直しが残っていると出ない"; exit 1
fi
if ! printf '%s\n' "${mig}" | grep -qE '(書き残し|TODO\(sakka\)`?)[[:space:]]*2[[:space:]]*件'; then
  echo "NG: 移行の書き直しの行に書き残し 2 件が出ない"; ok=1
fi
if ! printf '%s\n' "${mig}" | grep -qE '区切りのないチェック[[:space:]]*14[[:space:]]*件'; then
  echo "NG: 移行の書き直しの行に区切りのないチェック 14 件が出ない"; ok=1
fi
if ! printf '%s\n' "${mig}" | grep -qF '先に'; then
  echo "NG: 移行の書き直しを先に片づけるかを聞くと出ない"; ok=1
elif ! printf '%s\n' "${mig}" | grep -qE '片づけ|片付け'; then
  echo "NG: 移行の書き直しを先に片づけるかを聞くと出ない"; ok=1
elif ! printf '%s\n' "${mig}" | grep -qF '聞'; then
  echo "NG: 移行の書き直しを先に片づけるかを聞くと出ない"; ok=1
fi
exit "${ok}"
