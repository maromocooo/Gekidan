#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s6-c1
# def-hash: sha256:2d48d1d104ad0db53643888b65860a70afb70bef15dc5c516167a105e54d43d7
# 見本の写しに再実行用スクリプトの無い自動のチェックを 3 個足し、commit の前に準備 H（session-handoff/s1-c1 を
# 定義・記録・再実行用スクリプトから除く）をしてから修正ループを回す。端末（標準出力）にはモデルが要るチェックの
# 件数が 1 行で出て足した id が並ばないこと、最後の行が「merge してよい」の判定であること、同じ準備を作り直した
# 別の写しで --json を付けて回すと needs_model が 3 件以上あることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
for c in kantoku jq git grep awk; do
  command -v "${c}" >/dev/null 2>&1 || { echo "必要な道具がない: ${c}"; exit 77; }
done
SRC="${ROOT}/Daihon/examples/v2"
SAMPLE="${ROOT}/Daihon/examples/sample-project"
[ -d "${SRC}" ] || { echo "見本 Daihon/examples/v2 が無い"; exit 77; }
[ -x "${SAMPLE}/sample-cli" ] || { echo "見本の試験台 sample-cli が無い"; exit 77; }

d="$(mktemp -d "${TMPDIR:-/tmp}/verify-s6-c1.XXXXXX")" || exit 77
trap 'rm -rf "${d}"' EXIT

FIXPATH="${SAMPLE}:${PATH}"

# 見本の写しを作り、session-start に再実行用スクリプトの無い自動のチェックを 3 個足し、
# 準備 H で session-handoff/s1-c1 を除いてから commit する
prep() {
  cp -R "${SRC}" "$1" || return 1
  (
    cd "$1" || exit 1
    printf '\n### Step 3: 少しだけ足したチェック\n' >> daihon/scenarios/session-start.md || exit 1
    for i in 1 2 3; do
      printf -- '- [auto] s3-c%s: sample-cli list を実行する → 終了コード 0 で終わる\n' "${i}" >> daihon/scenarios/session-start.md || exit 1
    done
    H="$(mktemp -d "${d}/h.XXXXXX")" || exit 1
    awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' \
      daihon/scenarios/session-handoff.md > "${H}/sh.md" \
      && cp "${H}/sh.md" daihon/scenarios/session-handoff.md \
      && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" \
      && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json \
      && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || exit 1
    rm -rf "${H}"
    git init -q && git add -A \
      && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base
  )
}

fail=0

# 1 つ目の写し: 端末の出力（標準出力）を fix.txt に
prep "${d}/try-recheck7" || { echo "準備（見本の写し・チェックの追加・準備 H・commit）ができない"; exit 77; }
cd "${d}/try-recheck7" || exit 77
SAMPLE_CLI_FULL=1 PATH="${FIXPATH}" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' > fix.txt 2> fix.err
rc1=$?
if [ "${rc1}" -ne 0 ]; then
  echo "NG: 1 回目の kantoku fix の終了コードが 0 でない（${rc1}）"; fail=1
  tail -n 15 fix.txt; tail -n 10 fix.err
fi

if grep -Eq 'モデルが要る.*[0-9]+ *件' fix.txt; then
  echo "OK: fix.txt にモデルが要るチェックの件数の行がある: $(grep -E 'モデルが要る.*[0-9]+ *件' fix.txt | head -n 1)"
else
  echo "NG: fix.txt にモデルが要るチェックの件数の行が無い"; fail=1
fi

last="$(tail -n 1 fix.txt)"
case "${last}" in
  *判定*'merge してよい'*) echo "OK: tail は「merge してよい」の判定の行: ${last}" ;;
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
  jq -c '{merge, reason, newly_failed, already_failed}' fix.json 2>/dev/null; tail -n 10 fix.err
fi

len="$(jq '.needs_model | length' fix.json 2>/dev/null)"
if [ -n "${len}" ] && [ "${len}" -ge 3 ] 2>/dev/null; then
  echo "OK: jq '.needs_model | length' は ${len}"
else
  echo "NG: jq '.needs_model | length' が 3 以上でない: ${len:-（読めない）}"; fail=1
fi

exit "${fail}"
