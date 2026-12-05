#!/usr/bin/env bash
# daihon-check: watch-copy-fresh-records/s2-c1
# def-hash: sha256:65ced19872731211dc378edc20a068e7eb2588ed2c7adf04fe663ce207060f4e
# s1-c1 と同じ準備（(a)〜(d)）を見本の台本（Daihon/examples/v2）の写しに作り、
# session-start/s1-c1 に前の回の「落ちた」を残したまま kantoku fix を回す。
# 台本全体の見張り直しで s1-c1 が通り直し、done-notify/s1-c2 がその記録を読んで、
# 判定が「merge してよい」・newly_failed が空・s1-c2 が passed になることを確かめる。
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
  echo "--- kantoku fix の出力 ---"; cat "${D}/out.json" 2>/dev/null
  echo "--- kantoku fix の標準エラー ---"; tail -n 40 "${D}/err.txt" 2>/dev/null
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

# (c) session-start/s1-c1.sh: 見出しの 3 行を残し、作業中のフォルダの notes.txt に 1 行足して通る
s1="daihon/state/scripts/session-start/s1-c1.sh"
{
  head -n 3 "${s1}"
  printf "printf 'edited-during-watch\\\\n' >> '%s/notes.txt'\n" "${W}"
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

echo "通った: 修正ループの見張り直しで s1-c2 が通り直した記録を読み、判定は merge してよい"
exit 0
