#!/usr/bin/env bash
# daihon-check: script-lint/s5-c4
# def-hash: sha256:35fbfe8ac5d1868dd5d795c09309eb4439aa0c78dd77a0a7b821910daefc9b88
# 時間の上限の設定を足さない試験台で、裏に sleep 120 を置いたまま終わるスクリプトを書く偽の強いモデル
# （FAKE_MODE=bg）で見張り、残ったプロセスが出力の口を握っていても見張りがすぐ終わり、
# 残ったプロセスがどれも止められていて、置く前の 2 回とも走ったかを確かめる。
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
mode="${FAKE_MODE:-good}"
root=$(grep -m1 '^リポジトリ: ' "${pfile}" | sed 's/^リポジトリ: //')
rel=$(grep -m1 '書く場所（リポジトリのルートから）: ' "${pfile}" | sed 's/.*書く場所（リポジトリのルートから）: //')
case "${rel}" in /*) draft="${rel}" ;; *) draft="${root}/${rel}" ;; esac
good_body='set -euo pipefail; d="$(mktemp -d)"; trap '"'"'rm -rf "${d}"'"'"' EXIT; echo ok'
case "${mode}" in
  # bg.pids の絶対パスは、見張りから受け継ぐ環境変数 BG_PIDS で渡す（Kantoku は、ホームや一時フォルダの
  # 絶対パスをそのまま書いたスクリプトを置かないため。走るときには同じ絶対パスに書く）
  bg) body='set -euo pipefail; sleep 120 & echo "$!" >> "${BG_PIDS}"; echo ok' ;;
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
export BG_PIDS="${d}/bg.pids"

# --- 見張り: FAKE_MODE=bg。かかった秒数を測る ------------------------------------
# 見張りの出力はファイルに受ける（残ったプロセスが口を握っていたら、見張りの終わりで分かる）
start=$(date +%s)
(
  cd "${work}" &&
  FAKE_MODE=bg \
  KANTOKU_STRONG_MODEL="cmd:sh ${d}/fake-runs.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${d}/out.json" 2> "${d}/err.txt"
)
code=$?
elapsed=$(( $(date +%s) - start ))
echo "kantoku watch の終了コード: ${code}（確かめるのは下の期待だけ）"
echo "elapsed=${elapsed}"

# --- 期待 1: s2-c2 が passed ----------------------------------------------------
s2c2_json="$(jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${d}/out.json" 2>/dev/null)" \
  || fail "見張りの出力が JSON として読めない"
[ "$(printf '%s' "${s2c2_json}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "s2-c2 が passed になっていない: ${s2c2_json} / $(tail -n 3 "${d}/err.txt")"

# --- 期待 2: elapsed は 30 より小さい ---------------------------------------------
[ "${elapsed}" -lt 30 ] || fail "見張りに ${elapsed} 秒かかった（30 秒より小さくない）"

# --- 期待 3: bg.pids の pid はどれも生きていない ------------------------------------
[ -f "${d}/bg.pids" ] || fail "bg.pids が無い（スクリプトが走っていない）"
alive="$(while read -r p; do kill -0 "${p}" 2>/dev/null && echo "alive ${p}"; done < "${d}/bg.pids")"
[ -z "${alive}" ] || fail "裏に残ったプロセスが止められていない: ${alive}"

# --- 期待 4: wc -l は 2 以上 ------------------------------------------------------
lines="$(wc -l < "${d}/bg.pids" | tr -d ' ')"
echo "wc -l: ${lines}"
[ "${lines}" -ge 2 ] || fail "bg.pids の行数が 2 より少ない（${lines}）"

echo "通った: s2-c2 は passed、見張りは ${elapsed} 秒で終わり、裏に残った ${lines} 個のプロセスはどれも止められていた"
exit 0
