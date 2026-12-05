#!/usr/bin/env bash
# daihon-check: watch-copy-fresh-records/s1-c1
# def-hash: sha256:8de3f3df23c89611d8dd97f00bdcdb5bf3789ef6a078ca4dd049db6d2b8efb0d
# 見本の台本（Daihon/examples/v2）の写しで、session-start/s1-c1 に前の回の「落ちた」を残し、
# s1-c1 のスクリプトは作業中のフォルダの notes.txt に（まだ無いときだけ）1 行足して通り、
# done-notify/s1-c2 のスクリプトは写しの中の s1-c1 の記録が passed で notes.txt に足した行が無いことを確かめる。
# 1 回の見張りで、後ろのチェックが同じ見張りの前の結果を読み、ほかの変更は写しに入らないことを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
for t in kantoku jq git grep; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "見本の台本が無い"; exit 77; }
SAMPLE="${ROOT}/Daihon/examples/sample-project"
[ -x "${SAMPLE}/sample-cli" ] || { echo "見本の試験台が無い"; exit 77; }

D="$(mktemp -d)" || exit 77
trap 'rm -rf "${D}"' EXIT
W="${D}/w"

fail() {
  echo "落ちた: $*"
  echo "--- 見張りの標準出力 ---"; cat "${D}/out.txt" 2>/dev/null
  echo "--- 見張りの標準エラー ---"; tail -n 30 "${D}/err.txt" 2>/dev/null
  exit 1
}

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || exit 77
cd "${W}" || exit 77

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
  kantoku watch --once --no-model --force > "${D}/out.txt" 2> "${D}/err.txt"
echo "見張りの終了コード: $?"

r1="$(jq -r '.checks["s1-c1"].result.state' daihon/state/scenarios/session-start.json)"
r2="$(jq -r '.checks["s1-c2"].result.state, .checks["s1-c2"].result.evidence.summary' daihon/state/scenarios/done-notify.json)"
notes="$(cat notes.txt)"
echo "1 つ目の jq: ${r1}"
echo "2 つ目の jq:"; printf '%s\n' "${r2}"
echo "notes.txt:"; printf '%s\n' "${notes}"

[ "${r1}" = "passed" ] || fail "session-start の s1-c1 が passed でない: ${r1}"
[ "$(printf '%s\n' "${r2}" | head -n 1)" = "passed" ] || fail "done-notify の s1-c2 の 1 行目が passed でない"
if printf '%s\n' "${r2}" | grep -q 'NG:'; then
  fail "done-notify の s1-c2 の記録に NG: がある"
fi
[ "${notes}" = "$(printf 'base\nedited-during-watch')" ] \
  || fail "notes.txt が base と edited-during-watch の 2 行でない"
if grep -F 'done-notify/s1-c2' "${D}/out.txt" | grep -q '落ちた'; then
  fail "見張りの標準出力の done-notify/s1-c2 の行に 落ちた がある"
fi

echo "通った: 後ろのチェックが同じ見張りの前の結果を読み、作業中のフォルダの変更は写しに入らなかった"
exit 0
