#!/usr/bin/env bash
# daihon-check: script-lint/s2-c2
# def-hash: sha256:4773b5d76a9f3f020dbb9f20b75ba34588312b5ccfc8f4fc3eb1963aef9f763e
# 偽の強いモデル（FAKE_MODE=always-bad）が毎回悪い書き方を返すとき、見張りが書き直しを
# 2 回で打ち切って終わり、スクリプトを置かず、s2-c2 を passed にせず、詰まりとして
# 知らせ（.kantoku/notifications.jsonl）と発見（daihon/state/findings）を残すかを確かめる。
# 定義どおり、試験の場所は（リポジトリのルート）/.tmp/try-lint3 と /.tmp/try-lint-tools。
# 偽の強いモデルは s1-c1 で作るものと同じ中身を、ここでも書いておく（s1-c1 を先に走らせなくてよいように）。
set -uo pipefail

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "${root}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -x "${root}/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が無い" >&2; exit 77; }

tools="${root}/.tmp/try-lint-tools"
work="${root}/.tmp/try-lint3"
out_dir="$(mktemp -d "${TMPDIR:-/tmp}/s2-c2.XXXXXX")"
watch_pid=""
watchdog_pid=""
cleanup() {
  [ -n "${watchdog_pid}" ] && kill "${watchdog_pid}" 2>/dev/null
  [ -n "${watch_pid}" ] && kill "${watch_pid}" 2>/dev/null
  rm -rf "${out_dir}" "${work}"
}
trap cleanup EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# 悪い書き方の行。この再実行用スクリプト自身が検査に引っかからないよう、$ を別の変数に入れてつなぐ。
d='$'
bad_line="echo \"「${d}x」\""

# --- 偽の強いモデル（s1-c1 と同じ中身） ---------------------------------------
mkdir -p "${tools}"
cat > "${tools}/fake-strong.sh" <<'FAKE'
#!/bin/sh
# 偽の強いモデル（試験用）。標準入力のプロンプトを prompts/ に通し番号で残し、
# 同じチェックについて何回目かで、下書きに書く本文を FAKE_MODE に応じて変える。
tools_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
pdir="${tools_dir}/prompts"
mkdir -p "${pdir}"
n=$(ls "${pdir}" | wc -l | tr -d ' ')
n=$((n + 1))
pfile="${pdir}/$(printf '%04d' "${n}").txt"
cat > "${pfile}"
check=$(grep -m1 '^チェック [^:]*:' "${pfile}" | sed 's/^チェック \([^:]*\):.*/\1/')
count=$(grep -l "^チェック ${check}:" "${pdir}"/*.txt | wc -l | tr -d ' ')
mode="${FAKE_MODE:-default}"
if [ "${mode}" = "diagnose-unknown" ]; then
  echo "KANTOKU_VERIFY_CAUSE: unknown"
  echo "KANTOKU_VERIFY_RESULT: failed"
  echo "KANTOKU_VERIFY_SUMMARY: 偽物: 判断できない"
  exit 0
fi
root=$(grep -m1 '^リポジトリ: ' "${pfile}" | sed 's/^リポジトリ: //')
rel=$(grep -m1 '書く場所（リポジトリのルートから）: ' "${pfile}" | sed 's/.*書く場所（リポジトリのルートから）: //')
case "${rel}" in /*) draft="${rel}" ;; *) draft="${root}/${rel}" ;; esac
d='$'
bad="set -euo pipefail; x=ok; echo \"「${d}x」\""
good="set -euo pipefail; x=ok; echo \"「${d}{x}」\""
syntax_bad='set -euo pipefail; if true; then echo ok'
case "${mode}" in
  syntax) if [ "${count}" -le 1 ]; then body="${syntax_bad}"; else body="${good}"; fi ;;
  always-bad) body="${bad}" ;;
  *) if [ "${count}" -le 1 ]; then body="${bad}"; else body="${good}"; fi ;;
esac
mkdir -p "$(dirname -- "${draft}")"
{
  echo '#!/usr/bin/env bash'
  grep -m1 '^# daihon-check: ' "${pfile}"
  grep -m1 '^# def-hash: ' "${pfile}"
  printf '%s\n' "${body}"
} > "${draft}"
echo "KANTOKU_VERIFY_RESULT: passed"
echo "KANTOKU_VERIFY_CAUSE: script"
echo "KANTOKU_VERIFY_SUMMARY: 偽物: ${check} の ${count} 回目"
FAKE

# --- 試験台を作る -------------------------------------------------------------
rm -rf "${work}" "${tools}/prompts" || fail "前回の試験台を消せない"
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台の git を作れない"

# --- 見張る（終わるかを見るため、時間切れの見張り番をつける） -------------------
(
  cd "${work}" &&
  exec env FAKE_MODE=always-bad \
    KANTOKU_STRONG_MODEL="cmd:sh ${tools}/fake-strong.sh" \
    PATH="${root}/Daihon/examples/sample-project:${PATH}" \
    kantoku watch --root . --once --scenario session-start --force --json
) > "${out_dir}/out.json" 2> "${out_dir}/err.txt" &
watch_pid=$!
( sleep 600 & sp=$!; trap 'kill "${sp}" 2>/dev/null' TERM; wait "${sp}" && kill "${watch_pid}" 2>/dev/null && touch "${out_dir}/timed-out" ) > /dev/null 2>&1 &
watchdog_pid=$!
wait "${watch_pid}"
watch_rc=$?
watch_pid=""
kill "${watchdog_pid}" 2>/dev/null
wait "${watchdog_pid}" 2>/dev/null
watchdog_pid=""
echo "kantoku watch の終了コード: ${watch_rc}（確かめるのは下の期待だけ）"

# --- 期待 1: 見張りは終わる ----------------------------------------------------
[ ! -e "${out_dir}/timed-out" ] || fail "kantoku watch が 600 秒たっても終わらない（書き直しを打ち切っていない）"

# --- 期待 2: チェック s2-c2: を含むプロンプトがちょうど 3 つ ----------------------
n_prompts=0
if [ -d "${tools}/prompts" ]; then
  n_prompts="$(grep -lF 'チェック s2-c2:' "${tools}/prompts"/* 2>/dev/null | wc -l | tr -d ' ')"
fi
[ "${n_prompts}" -eq 3 ] || fail "チェック s2-c2: を含むプロンプトが 3 つではない（${n_prompts} 個）"

# --- 期待 3: 見張りの出力の s2-c2 に、検査に通らなかったことと引っかかった行が出る --
s2c2_text="$(
  jq -r '.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start") | (.summary // "")' "${out_dir}/out.json" 2>/dev/null
  grep 's2-c2' "${out_dir}/err.txt" 2>/dev/null
)"
[ -n "${s2c2_text}" ] || fail "見張りの出力に s2-c2 が無い"
printf '%s\n' "${s2c2_text}" | grep -q '検査に通らな' \
  || fail "見張りの出力の s2-c2 に、検査に通らなかったことが出ていない: ${s2c2_text}"
printf '%s\n' "${s2c2_text}" | grep -qF -- "${bad_line}" \
  || fail "見張りの出力の s2-c2 に、引っかかった行 ${bad_line} が出ていない: ${s2c2_text}"

# --- 期待 4: ls daihon/state/scripts/session-start に s2-c2.sh が無い -------------
listing="$(cd "${work}" && ls daihon/state/scripts/session-start 2>/dev/null)"
if printf '%s\n' "${listing}" | grep -qx 's2-c2.sh'; then
  fail "daihon/state/scripts/session-start に s2-c2.sh が置かれている"
fi

# --- 期待 5: jq の結果が passed ではない ----------------------------------------
state="$(cd "${work}" && jq -r '.checks["s2-c2"].result.state // "なし"' daihon/state/scenarios/session-start.json 2>/dev/null)"
[ "${state}" != "passed" ] || fail "s2-c2 の記録が passed になっている"

# --- 期待 6: notifications.jsonl に kind が stuck の、s2-c2 の知らせがある ------------
notif="${work}/.kantoku/notifications.jsonl"
[ -f "${notif}" ] || fail ".kantoku/notifications.jsonl が無い（詰まりの知らせが出ていない）"
stuck_bodies="$(jq -r 'select(.kind? == "stuck") | (.body // "")' "${notif}" 2>/dev/null)"
[ -n "${stuck_bodies}" ] || fail "notifications.jsonl に kind が stuck の知らせが無い"
found_notice=""
while IFS= read -r body; do
  printf '%s' "${body}" | grep -qF 's2-c2' || continue
  printf '%s' "${body}" | grep -q '書き直' || continue
  printf '%s' "${body}" | grep -q '検査に通らな' || continue
  printf '%s' "${body}" | grep -qF -- "${bad_line}" || continue
  found_notice=1
  break
done < <(jq -r 'select(.kind? == "stuck") | (.body // "") | gsub("\n"; " ")' "${notif}" 2>/dev/null)
[ -n "${found_notice}" ] \
  || fail "kind が stuck の知らせの本文に、s2-c2・2 回書き直しても検査に通らなかったこと・引っかかった行のどれかが無い: ${stuck_bodies}"

# --- 期待 7: daihon/state/findings に kind が stuck で check が s2-c2 の発見がある ----
found_finding=""
for f in "${work}"/daihon/state/findings/*; do
  [ -f "${f}" ] || continue
  if jq -e 'select(.kind? == "stuck" and .check? == "s2-c2")' "${f}" >/dev/null 2>&1; then
    found_finding=1
    break
  fi
done
[ -n "${found_finding}" ] || fail "daihon/state/findings に kind が stuck で check が s2-c2 の発見が無い"

echo "通った: 見張りは書き直しを 2 回で打ち切って終わり、プロンプトは 3 つ、s2-c2 の出力に検査に通らなかったことと引っかかった行があり、s2-c2.sh は置かれず、記録は ${state}、詰まりの知らせと発見がある"
exit 0
