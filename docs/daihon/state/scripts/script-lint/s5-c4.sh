#!/usr/bin/env bash
# daihon-check: script-lint/s5-c4
# def-hash: sha256:6653bd65fc87fc489722a5ab3e712161a34889c53ba31c0a9c39661c92b43cae
# 時間の上限の設定を足さない試験台で、FAKE_MODE=good の偽の強いモデルで s2-c2 を passed にしてから、
# 本文を「sleep 120 を裏に置いたまま終わる」形に置き換え、モデルなしの見張りを 1 回走らせる。
# s2-c2 が passed のままで、見張りが 30 秒より早く終わり、裏に残ったプロセスがどれも止められ、
# スクリプトが 1 回だけ走った（bg.pids が 1 行）ことを確かめる。
# 試験台は定義どおり（リポジトリのルート）/.tmp/try-lint12。偽の強いモデル（s5-c2 と同じ形）と
# bg.pids・プロンプト・見張りの出力は毎回新しい一時ディレクトリに置き、終わりに試験台ごと消す。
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

work="${root}/.tmp/try-lint12"
d="$(mktemp -d "${TMPDIR:-/tmp}/s5-c4.XXXXXX")"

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
root=$(grep -m1 '^リポジトリ: ' "${pfile}" | sed 's/^リポジトリ: //')
rel=$(grep -m1 '書く場所（リポジトリのルートから）: ' "${pfile}" | sed 's/.*書く場所（リポジトリのルートから）: //')
case "${rel}" in /*) draft="${rel}" ;; *) draft="${root}/${rel}" ;; esac
body='set -euo pipefail; d="$(mktemp -d)"; trap '"'"'rm -rf "${d}"'"'"' EXIT; echo ok'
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

state_file="${work}/daihon/state/scenarios/session-start.json"
script="${work}/daihon/state/scripts/session-start/s2-c2.sh"

# --- 1 回目の見張り: FAKE_MODE=good で s2-c2 を passed にする ---------------------
(
  cd "${work}" &&
  FAKE_MODE=good \
  KANTOKU_STRONG_MODEL="cmd:sh ${d}/fake-runs.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${d}/out1.json" 2> "${d}/err1.txt"
)
st1="$(jq -r '.checks["s2-c2"].result.state' "${state_file}" 2>/dev/null || true)"
[ "${st1}" = passed ] || fail "準備の見張りで s2-c2 が passed にならない（${st1}）: $(tail -n 3 "${d}/err1.txt")"
[ -f "${script}" ] || fail "準備の見張りのあと s2-c2.sh が無い"

# --- 本文を、裏に sleep 120 を置いたまま終わる形に置き換える（先頭の 3 行は残す） ------
rm -f "${d}/bg.pids"
{
  head -n 3 "${script}"
  printf '%s\n' "sleep 120 & echo \"\${!}\" >> \"${d}/bg.pids\"; echo ok"
} > "${d}/new.sh" || fail "置き換える本文を作れない"
cp "${d}/new.sh" "${script}" || fail "s2-c2.sh を置き換えられない"

# --- 2 回目の見張り: モデルなし。かかった秒数を測る -------------------------------
# 見張りの出力はファイルに受ける（残ったプロセスが口を握っていたら、見張りの終わりが遅れる）
start=$(date +%s)
(
  cd "${work}" &&
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --no-model --json \
    > "${d}/out2.json" 2> "${d}/err2.txt"
)
elapsed=$(( $(date +%s) - start ))
echo "elapsed=${elapsed}"

# --- 期待 1: s2-c2 が passed のまま --------------------------------------------
st2="$(jq -r '.checks["s2-c2"].result.state' "${state_file}" 2>/dev/null || true)"
echo "s2-c2 の状態: ${st2}"
[ "${st2}" = passed ] || fail "モデルなしの見張りのあと s2-c2 が passed ではない（${st2}）: $(tail -n 3 "${d}/err2.txt")"

# --- 期待 2: elapsed は 30 より小さい ---------------------------------------------
[ "${elapsed}" -lt 30 ] || fail "見張りに ${elapsed} 秒かかった（30 秒より小さくない）"

# --- 期待 3: bg.pids の pid はどれも生きていない（while は何も出さない） --------------
[ -f "${d}/bg.pids" ] || fail "bg.pids が無い（スクリプトが走っていない）"
alive="$(while read -r p; do kill -0 "${p}" 2>/dev/null && echo "alive ${p}"; done < "${d}/bg.pids")"
[ -z "${alive}" ] || fail "裏に残ったプロセスが止められていない: ${alive}"

# --- 期待 4: wc -l は 1（前回が「通った」なので 1 回だけ走らせた） -------------------
lines="$(wc -l < "${d}/bg.pids" | tr -d ' ')"
echo "wc -l: ${lines}"
[ "${lines}" = 1 ] || fail "bg.pids の行数が 1 ではない（${lines}）"

echo "通った: s2-c2 は passed のまま、見張りは ${elapsed} 秒で終わり、裏に残ったプロセスは止められ、スクリプトは 1 回だけ走った"
exit 0
