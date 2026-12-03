#!/usr/bin/env bash
# daihon-check: script-lint/s5-c5
# def-hash: sha256:9a5f3a29c8496ee56f33e82076accb34aefb7dd2838a24461ab11f7c64837108
# 時間の上限の設定を足さない試験台で、毎回「裏で sleep 120 を動かしたまま止めずに終わる」スクリプトを書く
# 偽の強いモデル（s5-c2 の fake-runs.sh の FAKE_MODE=bg と同じ形）で見張りを 1 回走らせ、
# 裏にプロセスが残ったことを理由に書き直しを 2 回で打ち切り、スクリプトを置かず、passed にせず、
# 詰まりの知らせと発見を残し、裏に残ったプロセスがどれも止められていることを確かめる。
# 試験台は定義どおり（リポジトリのルート）/.tmp/try-lint17。偽の強いモデル・プロンプト・bg.pids・
# 見張りの出力は毎回新しい一時ディレクトリに置き、終わりに試験台ごと消す。
set -uo pipefail

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "${root}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -x "${root}/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が無い" >&2; exit 77; }

# 外から渡された時間の上限の設定に左右されないようにする（定義は「上限の設定は足さずに」）
unset KANTOKU_SCRIPT_TIMEOUT_SECS KANTOKU_PRE_PLACE_TIMEOUT_SECS

work="${root}/.tmp/try-lint17"
d="$(mktemp -d "${TMPDIR:-/tmp}/s5-c5.XXXXXX")"

# 確かめたあとに残っているものがあれば必ず止めて、一時ディレクトリと試験台を消す
cleanup() {
  if [ -f "${d}/bg.pids" ]; then
    while read -r p; do
      [ -n "${p}" ] && kill "${p}" 2>/dev/null
    done < "${d}/bg.pids"
  fi
  rm -rf "${d}" "${work}"
}
trap cleanup EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- 偽の強いモデル（s5-c2 の fake-runs.sh と同じ形。置き場は一時ディレクトリ） ---
cat > "${d}/fake-runs.sh" <<'FAKE'
#!/bin/sh
tools_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
pdir="${tools_dir}/runs-prompts"
mkdir -p "${pdir}"
n=$(ls "${pdir}" | wc -l | tr -d ' ')
n=$((n + 1))
pfile="${pdir}/$(printf '%04d' "${n}").txt"
cat > "${pfile}"
check=$(grep -m1 '^チェック [^:]*:' "${pfile}" | sed 's/^チェック \([^:]*\):.*/\1/')
count=$(grep -l "^チェック ${check}:" "${pdir}"/*.txt | wc -l | tr -d ' ')
mode="${FAKE_MODE:-good}"
root=$(grep -m1 '^リポジトリ: ' "${pfile}" | sed 's/^リポジトリ: //')
rel=$(grep -m1 '書く場所（リポジトリのルートから）: ' "${pfile}" | sed 's/.*書く場所（リポジトリのルートから）: //')
case "${rel}" in /*) draft="${rel}" ;; *) draft="${root}/${rel}" ;; esac
good_body='set -euo pipefail; d="$(mktemp -d)"; trap '"'"'rm -rf "${d}"'"'"' EXIT; echo ok'
case "${mode}" in
  bg) body="set -euo pipefail; sleep 120 & echo \"\${!}\" >> ${tools_dir}/bg.pids; echo ok" ;;
  *) body="${good_body}" ;;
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

# --- 試験台を作る（s5-c2 と同じ準備。時間の上限の設定は足さない） -------------------
rm -rf "${work}" || fail "前回の試験台を消せない"
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台を作れない"

rm -f "${d}/bg.pids"

# --- 見張り: FAKE_MODE=bg で 1 回 -------------------------------------------------
# 出力はファイルに受ける（残ったプロセスが口を握っていても、見張りの終わりで分かる）
(
  cd "${work}" &&
  FAKE_MODE=bg \
  KANTOKU_STRONG_MODEL="cmd:sh ${d}/fake-runs.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${d}/out.json" 2> "${d}/err.txt"
)
watch_rc=$?
echo "kantoku watch の終了コード: ${watch_rc}（見張りは終わった。確かめるのは下の期待だけ）"

# 決まりの行（毎回の指示に入る）を除いて、「裏にプロセスが残っていた」ことを述べた行を探す
leftover_said() {
  grep -v -e 'スクリプトの終わりまでに全部止める' -e '時間切れの見張り番' \
    | grep '残' | grep -Eq 'プロセス|裏'
}

# --- 期待 1: チェック s2-c2: を含むプロンプトがちょうど 3 つ ----------------------
prompts=()
if [ -d "${d}/runs-prompts" ]; then
  while IFS= read -r f; do
    [ -n "${f}" ] && prompts+=("${f}")
  done < <(grep -lF 'チェック s2-c2:' "${d}/runs-prompts"/* 2>/dev/null | sort)
fi
echo "チェック s2-c2: を含むプロンプト: ${#prompts[@]} 個"
[ "${#prompts[@]}" -eq 3 ] || fail "runs-prompts/ でチェック s2-c2: を含むプロンプトが 3 つではない（${#prompts[@]} 個）: 見張りの s2-c2: $(jq -c '.. | objects | select(.check? == "s2-c2") | .summary? // empty' "${d}/out.json" 2>/dev/null | head -n 1)"

# --- 期待 2: 2 つ目に、本体が終わったあと裏にプロセスが残っていたことと、全部止める決まり ---
p2="${prompts[1]}"
leftover_said < "${p2}" || fail "2 つ目のプロンプトに、スクリプト本体が終わったあとに裏にプロセスが残っていたことが無い"
grep -q 'スクリプトの終わりまでに全部止める' "${p2}" \
  || fail "2 つ目のプロンプトに、裏で動かしたものは終わりまでに全部止める決まりが無い"

# --- 期待 3: 見張りの出力の s2-c2 に、裏にプロセスが残ったので書き直させたことが出る ---
s2c2_text="$(
  jq -r '.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start") | tostring' "${d}/out.json" 2>/dev/null
  grep 's2-c2' "${d}/err.txt" 2>/dev/null
)"
[ -n "${s2c2_text}" ] || fail "見張りの出力に s2-c2 が無い"
printf '%s\n' "${s2c2_text}" | grep '書き直' | leftover_said \
  || fail "見張りの出力の s2-c2 に、裏にプロセスが残ったので書き直させたことが出ていない: $(printf '%s' "${s2c2_text}" | head -c 600)"

# --- 期待 4: ls daihon/state/scripts/session-start に s2-c2.sh が無い -------------
listing="$(cd "${work}" && ls daihon/state/scripts/session-start 2>/dev/null)"
if printf '%s\n' "${listing}" | grep -qx 's2-c2.sh'; then
  fail "daihon/state/scripts/session-start に s2-c2.sh が置かれている"
fi

# --- 期待 5: jq の結果が passed ではない ----------------------------------------
state="$(cd "${work}" && jq -r '.checks["s2-c2"].result.state // "なし"' daihon/state/scenarios/session-start.json 2>/dev/null)"
echo "s2-c2 の状態: ${state}"
[ "${state}" != "passed" ] || fail "s2-c2 の記録が passed になっている"

# --- 期待 6: notifications.jsonl に kind が stuck の、s2-c2 の知らせがある ------------
notif="${work}/.kantoku/notifications.jsonl"
[ -f "${notif}" ] || fail ".kantoku/notifications.jsonl が無い（詰まりの知らせが出ていない）"
found_notice=""
while IFS= read -r body; do
  printf '%s\n' "${body}" | grep -qF 's2-c2' || continue
  printf '%s\n' "${body}" | grep -q '書き直' || continue
  printf '%s\n' "${body}" | leftover_said || continue
  found_notice=1
  break
done < <(jq -r 'select(.kind? == "stuck") | (.body // "") | gsub("\n"; " ")' "${notif}" 2>/dev/null)
[ -n "${found_notice}" ] \
  || fail "kind が stuck で、本文に s2-c2 と 2 回書き直しても裏にプロセスが残ったことがある知らせが無い: $(head -c 600 "${notif}")"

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

# --- 期待 8: bg.pids の pid はどれも生きていない（while は何も出さない） --------------
[ -f "${d}/bg.pids" ] || fail "bg.pids が無い（偽物が書いたスクリプトが走っていない）"
alive="$(while read -r p; do kill -0 "${p}" 2>/dev/null && echo "alive ${p}"; done < "${d}/bg.pids")"
[ -z "${alive}" ] || fail "裏に残ったプロセスが止められていない: ${alive}"

echo "通った: 見張りは書き直しを 2 回で打ち切って終わり、プロンプトは 3 つ、s2-c2 の出力と知らせに裏にプロセスが残ったことがあり、s2-c2.sh は置かれず、記録は ${state}、発見があり、裏のプロセスはどれも止められている"
exit 0
