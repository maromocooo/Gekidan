#!/usr/bin/env bash
# daihon-check: watch-copy-fresh-records/s2-c1
# def-hash: sha256:0e1efbb2c22bb3312d1d1661865a684227ddfd72f9654a5cc29902b844f70738
# 見本の台本（Daihon/examples/v2）の写しに、fix-verdict-all-auto の準備 H（session-handoff/s1-c1 を除く）と
# s1-c1 と同じ準備（(a)〜(d)）をして commit し、session-start/s1-c1 に前の回の「落ちた」を残したまま kantoku fix を回す。
# 台本全体の見張り直しで s1-c1 が通り直し、done-notify/s1-c2 がその記録を読んで、
# 終了コード 0・判定が「merge してよい」・newly_failed が空・s1-c2 が passed になることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
for t in kantoku jq git grep awk; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "見本の台本が無い"; exit 77; }
SAMPLE="${ROOT}/Daihon/examples/sample-project"
[ -x "${SAMPLE}/sample-cli" ] || { echo "見本の試験台が無い"; exit 77; }

D="$(mktemp -d)" || exit 77
trap 'rm -rf "${D}"' EXIT
W="${D}/w"

fail() {
  echo "NG: $*"
  echo "--- kantoku fix の出力 ---"; cat "${D}/out.json" 2>/dev/null
  echo "--- kantoku fix の標準エラー ---"; tail -n 40 "${D}/err.txt" 2>/dev/null
  exit 1
}

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || exit 77
cd "${W}" || exit 77

# 準備 H: session-handoff/s1-c1 を、定義・記録・再実行用スクリプトから除く
H="${D}/h"; mkdir -p "${H}" || exit 1
awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${H}/sh.md" \
  && cp "${H}/sh.md" daihon/scenarios/session-handoff.md \
  && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${H}/sh.json" \
  && cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json \
  && rm -f daihon/state/scripts/session-handoff/s1-c1.sh || fail "準備 H ができない"

# (a) notes.txt に base の 1 行
printf 'base\n' > notes.txt || exit 1

# (b) session-start の s1-c1 の記録を、定義のハッシュはそのままで「落ちた」にする
ss="daihon/state/scenarios/session-start.json"
jq '.checks["s1-c1"].result.state = "failed" | .checks["s1-c1"].result.evidence.summary = "前の回で落ちた"' \
  "${ss}" > "${D}/ss.json" || exit 1
cat "${D}/ss.json" > "${ss}" || exit 1

# (c) session-start/s1-c1.sh: 見出しの 3 行を残し、作業中のフォルダの notes.txt に（まだ無いときだけ）1 行足して通る
s1="daihon/state/scripts/session-start/s1-c1.sh"
{
  head -n 3 "${s1}"
  printf "n='%s/notes.txt'\n" "${W}"
  echo 'grep -qx "edited-during-watch" "${n}" || printf "edited-during-watch\\n" >> "${n}"'
  echo "echo 'OK: いまは通る'"
  echo "exit 0"
} > "${D}/s1.sh" || exit 1
cat "${D}/s1.sh" > "${s1}" || exit 1

# (d) done-notify/s1-c2.sh: 見出しの 3 行を残し、写しの中の記録と notes.txt を読む
s2="daihon/state/scripts/done-notify/s1-c2.sh"
{
  head -n 3 "${s2}"
  cat <<'BODY'
st="$(jq -r '.checks["s1-c1"].result.state' daihon/state/scenarios/session-start.json 2>&1)"
if [ "${st}" = "passed" ] && ! grep -q 'edited-during-watch' notes.txt; then
  echo "OK: 前の結果を読めた"
  exit 0
fi
echo "NG: s1-c1=${st} notes=$(tr '\n' ',' < notes.txt)"
exit 1
BODY
} > "${D}/s2.sh" || exit 1
cat "${D}/s2.sh" > "${s2}" || exit 1

git init -q && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 77

SAMPLE_CLI_FULL=1 PATH="${SAMPLE}:${PATH}" \
  kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:touch fixed.txt" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "kantoku fix の終了コード: ${code}"

r1="$(jq -c '{merge, newly_failed}' "${D}/out.json" 2>&1)"
r2="$(jq -r '.checks["s1-c2"].result.state' daihon/state/scenarios/done-notify.json 2>&1)"
echo "1 つ目の jq: ${r1}"
echo "2 つ目の jq: ${r2}"

[ "${code}" -eq 0 ] || fail "kantoku fix の終了コードが 0 でない: ${code}"
[ "${r1}" = '{"merge":"ok","newly_failed":[]}' ] || fail "1 つ目の jq の出力が期待と違う: ${r1}"
[ "${r2}" = "passed" ] || fail "done-notify の s1-c2 が passed でない: ${r2}"

echo "通った: 修正ループの見張り直しで s1-c1 が通り直した記録を s1-c2 が読み、判定は merge してよい"
exit 0
