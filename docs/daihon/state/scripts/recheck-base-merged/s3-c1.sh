#!/usr/bin/env bash
# daihon-check: recheck-base-merged/s3-c1
# def-hash: sha256:fc7de8b517f382d9b940ac8fcea53807ec90bd7c2518c06d96888e0a3605933a
# 壊れた sample-cli を merge 済みにして session-start/s1-c2 を落ちた記録にしてから、
# 1 回目の修正ループ（session-start・SAMPLE_CLI_FULL なし）で直し（commit しない）、
# 2 回目の修正ループ（session-handoff・SAMPLE_CLI_FULL=1）で開発役が同じものをまた壊すと、
# 2 回目は「merge しない」になり、session-start/s1-c2 は「修正ループのあいだに落ちるようになったチェック」に出て
# 「前から落ちていたチェック」には出ないことを確かめる。1 回目で session-start の落ちていたチェックが通ることも確かめる。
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
P="${d}/try-rbase3"
mkdir -p "${T}"

# s1-c1 と同じ偽物（list だけ何も出さない sample-cli）と、それを置く開発役
printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/Daihon/examples/sample-project/sample-cli" "$@"\n' "${ROOT}" > "${T}/sample-cli-no-list"
chmod +x "${T}/sample-cli-no-list"
printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "${T}" > "${T}/break-list.sh"

cp -R "${ROOT}/Daihon/examples/v2" "${P}"
cd "${P}" || exit 1
mkdir -p bin
cp "${T}/sample-cli-no-list" bin/sample-cli
git init -q
git add -A
git -c user.name=kantoku-verify -c user.email=verify@example.invalid commit -qm base || { echo "base の commit に失敗"; exit 1; }

RUNPATH="${P}/bin:${ROOT}/Daihon/examples/sample-project:${PATH}"

# 壊れた sample-cli が merge 済みの状態で見張り、session-start/s1-c2 を落ちた記録にする
PATH="${RUNPATH}" kantoku watch --root . --once --scenario session-start --no-model --force > "${d}/watch.txt" 2>&1
codew=$?
echo "見張りの終了コード: ${codew}"

# 1 回目: SAMPLE_CLI_FULL なしで session-start を回し、開発役が偽物を消して直す
env -u SAMPLE_CLI_FULL PATH="${RUNPATH}" kantoku fix --root . --scenario session-start --yes --no-model --max-retries 1 \
  --worker "cmd:rm -rf bin" > "${d}/out1.txt" 2>&1
code1=$?
echo "1 回目の終了コード: ${code1}"
echo "----- 1 回目の出力 -----"
cat "${d}/out1.txt"
echo "------------------------"

# 変更は commit せずに残したまま 2 回目: session-handoff を回し、開発役が同じものをまた壊す
SAMPLE_CLI_FULL=1 PATH="${RUNPATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh ${T}/break-list.sh" > "${d}/out2.txt" 2>&1
code2=$?
echo "2 回目の終了コード: ${code2}"
echo "----- 2 回目の出力 -----"
cat "${d}/out2.txt"
echo "------------------------"

fail=0

# 1. 1 回目の kantoku fix で session-start の落ちていたチェック（s1-c2）が通る
if ! grep -Fq 'session-start/s1-c2: 通った' "${d}/out1.txt"; then
  echo "NG: 1 回目の kantoku fix で session-start/s1-c2 が通っていない"
  fail=1
fi

# 2. 2 回目の終了コードが 0 でない
if [ "${code2}" -eq 0 ]; then
  echo "NG: 2 回目の kantoku fix の終了コードが 0"
  fail=1
fi

# 3. 2 回目の最後の行が「merge しない」
last="$(awk 'NF { l = $0 } END { print l }' "${d}/out2.txt")"
case "${last}" in
  *"merge しない"*) ;;
  *) echo "NG: 2 回目の最後の行が「merge しない」でない: ${last}"; fail=1 ;;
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

# 4. 「修正ループのあいだに落ちるようになったチェック」に session-start/s1-c2 が出る
if ! printf '%s\n' "${newly}" | grep -Fq 'session-start/s1-c2'; then
  echo "NG: 「修正ループのあいだに落ちるようになったチェック」に session-start/s1-c2 が出ない"
  fail=1
fi

# 5. 「前から落ちていたチェック」には出ない
if printf '%s\n' "${already}" | grep -Fq 'session-start/s1-c2'; then
  echo "NG: 「前から落ちていたチェック」に session-start/s1-c2 が出ている"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
