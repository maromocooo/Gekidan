#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s6-c1
# def-hash: sha256:7c1fa13cca78d1a93ad2621b9d1af90af6453d5229364877a80410f01ceacdb9
# 見本の写しに再実行用スクリプトの無い自動のチェックを 3 個足して修正ループを回し、端末（標準出力）には
# モデルが要るチェックの件数だけが出て足した id が並ばないこと、最後の行が「merge してよい」の判定であること、
# 同じ準備を作り直した別の写しで --json を付けて回すと needs_model が 3 件以上あることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
for c in kantoku jq git grep; do
  command -v "${c}" >/dev/null 2>&1 || { echo "必要な道具がない: ${c}"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "見本 Daihon/examples/v2 が無い"; exit 77; }
[ -x "${ROOT}/Daihon/examples/sample-project/sample-cli" ] || { echo "見本の試験台 sample-cli が無い"; exit 77; }

d="$(mktemp -d "${TMPDIR:-/tmp}/verify-s6-c1.XXXXXX")" || exit 77
trap 'rm -rf "${d}"' EXIT

FIXPATH="${ROOT}/Daihon/examples/sample-project:${PATH}"

# 見本の写しを作り、session-start に再実行用スクリプトの無い自動のチェックを 3 個足して commit する
prep() {
  cp -R "${ROOT}/Daihon/examples/v2" "$1" || return 1
  (
    cd "$1" || exit 1
    printf '\n### Step 3: 少しだけ足したチェック\n' >> daihon/scenarios/session-start.md || exit 1
    for i in 1 2 3; do
      printf -- '- [auto] s3-c%s: sample-cli list を実行する → 終了コード 0 で終わる\n' "${i}" >> daihon/scenarios/session-start.md || exit 1
    done
    git init -q && git add -A \
      && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base
  )
}

fail=0

# 1 つ目の写し: 端末の出力（標準出力）を fix.txt に
prep "${d}/try-recheck7" || { echo "準備（見本の写しとチェックの追加と commit）ができない"; exit 77; }
cd "${d}/try-recheck7" || exit 77
SAMPLE_CLI_FULL=1 PATH="${FIXPATH}" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' > fix.txt 2> fix.err
rc1=$?
if [ "${rc1}" -ne 0 ]; then
  echo "NG: 1 回目の kantoku fix の終了コードが 0 でない（${rc1}）"; fail=1
fi

if grep -Eq 'モデルが要る.*[0-9]+ *件' fix.txt; then
  echo "OK: fix.txt にモデルが要るチェックの件数の行がある"
else
  echo "NG: fix.txt にモデルが要るチェックの件数の行が無い"; fail=1
fi

last="$(tail -n 1 fix.txt)"
case "${last}" in
  *判定*'merge してよい'*) echo "OK: tail は「merge してよい」の判定の行" ;;
  *) echo "NG: tail -n 1 が「merge してよい」の判定の行でない: ${last}"; fail=1 ;;
esac

n="$(grep -c 'session-start/s3-c' fix.txt)"
if [ "${n}" = "0" ]; then
  echo "OK: 足した 3 個の id は端末に出ない（grep -c は 0）"
else
  echo "NG: grep -c 'session-start/s3-c' fix.txt が ${n}（0 のはず。足した id が端末に出ている）"; fail=1
fi

# 2 つ目の写し（同じ準備を作り直す）: --json で回す
cd "${d}" || exit 77
prep "${d}/try-recheck7j" || { echo "準備（2 つ目の写し）ができない"; exit 77; }
cd "${d}/try-recheck7j" || exit 77
SAMPLE_CLI_FULL=1 PATH="${FIXPATH}" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' --json > fix.json 2> fix.err
rc2=$?
if [ "${rc2}" -ne 0 ]; then
  echo "NG: --json を付けた kantoku fix の終了コードが 0 でない（${rc2}）"; fail=1
fi

len="$(jq '.needs_model | length' fix.json 2>/dev/null)"
if [ -n "${len}" ] && [ "${len}" -ge 3 ] 2>/dev/null; then
  echo "OK: jq '.needs_model | length' は ${len}"
else
  echo "NG: jq '.needs_model | length' が 3 以上でない: ${len:-（読めない）}"; fail=1
fi

exit "${fail}"
