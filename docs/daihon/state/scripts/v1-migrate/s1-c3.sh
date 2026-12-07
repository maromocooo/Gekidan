#!/usr/bin/env bash
# daihon-check: v1-migrate/s1-c3
# def-hash: sha256:69c248de1128160fc6d1efeac7c454d889f80de1a3411df0782c566b6e393922
# v1 の見本（Daihon/examples/scenarios）を写した git リポジトリで、s1-c1・s1-c2 の続きとして daihon status を実行し、
# rio-herdr-cross-machine が「止まっている」で、legacy 3 の通過と s2-c2 の失敗の理由が出て、
# ペルソナの欄に @owner が「未承認」と出ることを確かめる。
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
root="$(pwd)"
examples="${root}/Daihon/examples"
[ -d "${examples}/scenarios" ] || examples="${HOME}/Gekidan/Daihon/examples"
if [ ! -d "${examples}/scenarios" ]; then
  echo "見本（Daihon/examples/scenarios）が見つからない"; exit 77
fi
for t in daihon git awk grep; do
  command -v "${t}" >/dev/null 2>&1 || { echo "${t} が見つからない"; exit 77; }
done

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
w="${d}/try-migrate"
mkdir "${w}" || { echo "NG: 一時フォルダを作れない"; exit 1; }
cp -R "${examples}/scenarios" "${w}/" || { echo "NG: 見本を写せない"; exit 1; }
cd "${w}" || exit 1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid
git init -q && git add -A && git commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

# s1-c1・s1-c2 の手順（ここでは結果を確かめない）
daihon migrate --dry-run >/dev/null 2>&1
if ! daihon migrate >/dev/null 2>&1; then
  echo "NG: 前提の daihon migrate が失敗した"; exit 1
fi

out="$(daihon status 2>&1)"
code=$?
echo "${out}"
echo "--- daihon status の終了コード: ${code}"

# rio-herdr-cross-machine のまとまり（その行から、次のシナリオ行・空行・見出しの手前まで）
block="$(printf '%s\n' "${out}" | awk '
  /rio-herdr-cross-machine/ && /\[P[0-9]\]/ { inb = 1; print; next }
  inb && (/\[P[0-9]\]/ || /^[[:space:]]*$/ || /^[^[:space:]]/) { inb = 0 }
  inb { print }
')"
# ペルソナの欄（「ペルソナ」の見出しから次の空行まで）
persona="$(printf '%s\n' "${out}" | awk '
  /^ペルソナ/ { inb = 1; next }
  inb && /^[[:space:]]*$/ { inb = 0 }
  inb { print }
')"

ok=0
if [ -z "${block}" ]; then
  echo "NG: daihon status に rio-herdr-cross-machine の行が出ない"; exit 1
fi
if ! printf '%s\n' "${block}" | head -n 1 | grep -qF "止まっている"; then
  echo "NG: rio-herdr-cross-machine が「止まっている」と出ない"; ok=1
fi
if ! printf '%s\n' "${block}" | grep -F "通過" | grep -qF "legacy 3"; then
  echo "NG: rio-herdr-cross-machine に「legacy 3」の通過が出ない"; ok=1
fi
if ! printf '%s\n' "${block}" | grep -F "s2-c2" | grep -qE "失敗|止まっている"; then
  echo "NG: rio-herdr-cross-machine に s2-c2 の失敗の理由が出ない"; ok=1
elif ! printf '%s\n' "${block}" | grep -F "s2-c2" | grep -qE "s2-c2[^[:space:]]*[[:space:]]+[^[:space:]]"; then
  echo "NG: s2-c2 の行に失敗の理由が書かれていない"; ok=1
fi
if [ -z "${persona}" ]; then
  echo "NG: daihon status にペルソナの欄が出ない"; ok=1
elif ! printf '%s\n' "${persona}" | grep -F "@owner" | grep -qF "未承認"; then
  echo "NG: ペルソナの欄に @owner が「未承認」と出ない"; ok=1
fi
exit "${ok}"
