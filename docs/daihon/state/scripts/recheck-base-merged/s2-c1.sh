#!/usr/bin/env bash
# daihon-check: recheck-base-merged/s2-c1
# def-hash: sha256:82a0542e5db70c54c02bc4fd7fa53d085d3a4003b0eec36d7722bad83b528d9e
# 1 回目の修正ループ（開発役が list を壊す）のあと、開発役の変更（bin）だけを commit して
# merge したのに当たる状態にしてから 2 回目を回すと、今までどおり「merge してよい」になり、
# session-start/s1-c2 は「前から落ちていたチェック」に出て順番待ちに入り、最後に merge した時点の行は出ないことを確かめる。
set -u

ROOT="$(pwd)"
if [ -x "${ROOT}/.tools/bin/kantoku" ]; then
  PATH="${ROOT}/.tools/bin:${PATH}"
fi
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
[ -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が見つからない"; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が見つからない"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
T="${d}/tools"
P="${d}/try-rbase2"
mkdir -p "${T}"

# s1-c1 と同じ偽物（list だけ何も出さない sample-cli）と、それを置く開発役
printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/Daihon/examples/sample-project/sample-cli" "$@"\n' "${ROOT}" > "${T}/sample-cli-no-list"
chmod +x "${T}/sample-cli-no-list"
printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "${T}" > "${T}/break-list.sh"

cp -R "${ROOT}/Daihon/examples/v2" "${P}"
cd "${P}" || exit 1
GITC="git -c user.name=kantoku-verify -c user.email=verify@example.invalid"
git init -q
git add -A
${GITC} commit -qm base || { echo "base の commit に失敗"; exit 1; }

RUNPATH="${P}/bin:${ROOT}/Daihon/examples/sample-project:${PATH}"

# 1 回目: 開発役が list だけ何も出さない偽物を置く
SAMPLE_CLI_FULL=1 PATH="${RUNPATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${T}/break-list.sh" > "${d}/out1.txt" 2>&1
code1=$?
echo "1 回目の終了コード: ${code1}"

# 開発役の変更だけを commit（とりまとめ役が merge したのに当たる）
git add bin && ${GITC} commit -qm merged || { echo "merged の commit に失敗"; exit 1; }

# 2 回目
SAMPLE_CLI_FULL=1 PATH="${RUNPATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:touch fixed.txt" > "${d}/out2.txt" 2>&1
code2=$?
echo "2 回目の終了コード: ${code2}"
echo "----- 2 回目の出力 -----"
cat "${d}/out2.txt"
echo "------------------------"

fail=0

# 1. 終了コード 0
if [ "${code2}" -ne 0 ]; then
  echo "NG: 2 回目の kantoku fix の終了コードが 0 でない（${code2}）"
  fail=1
fi

# 2. 最後の行が「merge してよい」
last="$(awk 'NF { l = $0 } END { print l }' "${d}/out2.txt")"
case "${last}" in
  *"merge してよい"*) ;;
  *) echo "NG: 最後の行が「merge してよい」でない: ${last}"; fail=1 ;;
esac

# 見出しの下の「- id: 理由」の行を取り出す
section_items() {
  awk -v head="$1" '
    index($0, head) > 0 { insec = 1; next }
    insec == 1 {
      if ($0 ~ /^[ \t]+- /) { print; next }
      insec = 0
    }
  ' "${d}/out2.txt"
}
already="$(section_items "前から落ちていたチェック")"

# 3. session-start/s1-c2 が「前から落ちていたチェック」に出る
if ! printf '%s\n' "${already}" | grep -Fq 'session-start/s1-c2'; then
  echo "NG: 「前から落ちていたチェック」に session-start/s1-c2 が出ない"
  fail=1
fi

# 4. 修正ループの順番待ちに session-start を入れたことが出る
if ! grep -F '順番待ち' "${d}/out2.txt" | grep -Fq 'session-start'; then
  echo "NG: 修正ループの順番待ちに session-start を入れたことが出ない"
  fail=1
fi

# 5. 最後に merge した時点を基準に使ったという行は出ない
if grep -Eq '最後に merge|merge した時点' "${d}/out2.txt"; then
  echo "NG: 最後に merge した時点を基準に使ったという行が出ている"
  grep -E '最後に merge|merge した時点' "${d}/out2.txt"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
