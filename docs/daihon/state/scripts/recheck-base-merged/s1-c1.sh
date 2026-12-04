#!/usr/bin/env bash
# daihon-check: recheck-base-merged/s1-c1
# def-hash: sha256:b8b9bc37e2d97c2f2ad36a51a56670c17f2c74d4f8ef075ab421862f8f29bfb3
# merge していない前の回の変更が残ったまま 2 回目の修正ループを回すと、
# 前の回が壊した session-start/s1-c2 を「前から落ちていた」に数えず「merge しない」になるかを確かめる。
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
P="${d}/proj"
mkdir -p "${T}"

printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/Daihon/examples/sample-project/sample-cli" "$@"\n' "${ROOT}" > "${T}/sample-cli-no-list"
chmod +x "${T}/sample-cli-no-list"
printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "${T}" > "${T}/break-list.sh"

cp -R "${ROOT}/Daihon/examples/v2" "${P}"
cd "${P}" || exit 1
git init -q
git add -A
git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base || { echo "git commit に失敗"; exit 1; }

RUNPATH="${P}/bin:${ROOT}/Daihon/examples/sample-project:${PATH}"

# 1 回目: 開発役が list だけ何も出さない偽物を置く（merge しない）
SAMPLE_CLI_FULL=1 PATH="${RUNPATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${T}/break-list.sh" > "${d}/out1.txt" 2>&1
code1=$?
echo "1 回目の終了コード: ${code1}"

# 変更は commit せずに残したまま 2 回目
SAMPLE_CLI_FULL=1 PATH="${RUNPATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:touch fixed.txt" > "${d}/out2.txt" 2>&1
code2=$?
echo "2 回目の終了コード: ${code2}"
echo "----- 2 回目の出力 -----"
cat "${d}/out2.txt"
echo "------------------------"

fail=0

# 1. 終了コードが 0 でない
if [ "${code2}" -eq 0 ]; then
  echo "NG: 2 回目の kantoku fix の終了コードが 0"
  fail=1
fi

# 2. 最後の行が「merge しない」
last="$(awk 'NF { l = $0 } END { print l }' "${d}/out2.txt")"
case "${last}" in
  *"merge しない"*) ;;
  *) echo "NG: 最後の行が「merge しない」でない: ${last}"; fail=1 ;;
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

newly="$(section_items "修正ループのあいだに落ちるようになったチェック")"
already="$(section_items "前から落ちていたチェック")"

# 3. 「修正ループのあいだに落ちるようになったチェック」に session-start/s1-c2 が理由つきで出る
if ! printf '%s\n' "${newly}" | grep -Eq -- '- session-start/s1-c2[：:][[:space:]]*[^[:space:]]'; then
  echo "NG: 「修正ループのあいだに落ちるようになったチェック」に session-start/s1-c2 が理由つきで出ない"
  fail=1
fi

# 4. 「前から落ちていたチェック」には出ない
if printf '%s\n' "${already}" | grep -Fq 'session-start/s1-c2'; then
  echo "NG: 「前から落ちていたチェック」に session-start/s1-c2 が出ている"
  fail=1
fi

# 5. 最後に merge した時点も基準に使ったことが、その日時つきで 1 行出る
if ! grep -E 'merge' "${d}/out2.txt" | grep -F '時点' | grep -E '[0-9]{4}[-/年.][0-9]{1,2}' | grep -Eq '[0-9]{1,2}[:時][0-9]{2}'; then
  echo "NG: 最後に merge した時点を基準に使ったことが日時つきで出ない"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
