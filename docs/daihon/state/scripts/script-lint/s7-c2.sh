#!/usr/bin/env bash
# daihon-check: script-lint/s7-c2
# def-hash: sha256:8eea30cab7ef4d0340b9ef90dcb8b1029cb7b52261a68d3ba7895da0b6a36e23
# s5-c2 と同じ準備（try-lint18、時間の上限の設定は足さない）で、偽の強いモデルを FAKE_MODE=marked で使い、
# --json を付けずに 1 回見張る。続けて、置かれた session-start の再実行用スクリプトのうち
# README に書かれた印のあるものを grep -l | wc -l で数え、見張りの出力の終わりに出た
# 本物のモデルを呼ぶ印の付いたスクリプトの数と同じ（1 以上）かを確かめる。
# 試験台は定義どおり（リポジトリのルート）/.tmp/try-lint18。偽の強いモデル・runs-prompts・marked・
# 見張りの出力は毎回新しい一時ディレクトリに置き、終わりに試験台ごと消す。
set -uo pipefail

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "${root}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -x "${root}/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が無い" >&2; exit 77; }
readme="${root}/Kantoku/README.md"
[ -f "${readme}" ] || { echo "Kantoku/README.md が無い" >&2; exit 77; }

# 外から渡された時間の上限の設定に左右されないようにする（定義は「上限の設定は足さずに」）
unset KANTOKU_SCRIPT_TIMEOUT_SECS KANTOKU_PRE_PLACE_TIMEOUT_SECS

work="${root}/.tmp/try-lint18"
d="$(mktemp -d "${TMPDIR:-/tmp}/s7-c2.XXXXXX")"
trap 'rm -rf "${d}" "${work}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- README から、本物のモデルを呼ぶスクリプトの印を読む ---------------------
mark_line="$(grep -iE 'real model|本物のモデル' "${readme}" | grep -E 'mark|印' | head -n 1 || true)"
[ -n "${mark_line}" ] || fail "Kantoku の README に、本物のモデルを呼ぶスクリプトの印の説明が無い"
mark="$(printf '%s\n' "${mark_line}" | grep -oE '`#[^`]+`' | head -n 1 | tr -d '`' || true)"
[ -n "${mark}" ] || fail "Kantoku の README から、本物のモデルを呼ぶスクリプトの印の書き方が読み取れない: ${mark_line}"
echo "README の印: ${mark}"

mkdir "${d}/marked" || fail "marked を作れない"
# marked の絶対パスは、見張りから受け継ぐ環境変数 MARKED_DIR で渡す（Kantoku は、ホームや一時フォルダの
# 絶対パスをそのまま書いたスクリプトを置かないため。走るときには同じ絶対パスに mkdir する）
export MARKED_DIR="${d}/marked"

# --- 偽の強いモデル（s5-c2 の fake-runs.sh の marked と同じ形。置き場は一時ディレクトリ） ---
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
cnt=$(grep -l "^チェック ${check}:" "${pdir}"/*.txt | wc -l | tr -d ' ')
root=$(grep -m1 '^リポジトリ: ' "${pfile}" | sed 's/^リポジトリ: //')
rel=$(grep -m1 '書く場所（リポジトリのルートから）: ' "${pfile}" | sed 's/.*書く場所（リポジトリのルートから）: //')
case "${rel}" in /*) draft="${rel}" ;; *) draft="${root}/${rel}" ;; esac
body="set -euo pipefail; mkdir \"\${MARKED_DIR}/${check}-${cnt}\"; echo ok"
mkdir -p "$(dirname -- "${draft}")"
{
  echo '#!/usr/bin/env bash'
  grep -m1 '^# daihon-check: ' "${pfile}"
  grep -m1 '^# def-hash: ' "${pfile}"
  if [ -n "${FAKE_MARK:-}" ]; then printf '%s\n' "${FAKE_MARK}"; fi
  printf '%s\n' "${body}"
} > "${draft}"
echo "KANTOKU_VERIFY_RESULT: passed"
echo "KANTOKU_VERIFY_CAUSE: script"
echo "KANTOKU_VERIFY_SUMMARY: 偽物: ${check} の ${cnt} 回目"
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

# --- 操作: FAKE_MODE=marked で、--json を付けずに見張る ----------------------------------------
(
  cd "${work}" &&
  FAKE_MODE=marked FAKE_MARK="${mark}" \
  KANTOKU_STRONG_MODEL="cmd:sh ${d}/fake-runs.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force \
    > "${d}/out.txt" 2>&1
)
echo "kantoku watch の終了コード: $?（確かめるのは下の期待だけ）"

echo "--- 見張りの出力の終わり ---"
tail -n 15 "${d}/out.txt"

# --- grep で数える -----------------------------------------------------------
cnt="$(cd "${work}" && grep -l -- "${mark}" daihon/state/scripts/session-start/*.sh 2>/dev/null | wc -l | tr -d ' ')"
echo "grep で数えた数: ${cnt}"
[ "${cnt}" -ge 1 ] || fail "印の付いた再実行用スクリプトが 1 つも無い（grep の数 ${cnt}）"

# --- 期待: 見張りの出力の終わりに、印の付いた再実行用スクリプトの数が出る ----------
# 見張りの出力（標準出力と標準エラーをまとめたもの）の終わりの部分（最後の 15 行）から、本物のモデル（real model / real-model / 印）に触れた行を探す
summary="$(tail -n 15 "${d}/out.txt" | grep -iE 'real[- ]model|本物のモデル' | tail -n 1 || true)"
[ -n "${summary}" ] || fail "見張りの出力の終わりに、本物のモデルを呼ぶ印の付いたスクリプトの数が出ていない"
echo "見張りの出力の行: ${summary}"
nums="$(printf '%s\n' "${summary}" | grep -oE '[0-9]+' | tr '\n' ' ' | sed 's/ *$//')"
[ -n "${nums}" ] || fail "見張りの出力の終わりの行に数が無い: ${summary}"
printf '%s\n' "${nums}" | tr ' ' '\n' | grep -qx -- "${cnt}" \
  || fail "見張りの出力の数（${nums}）が grep で数えた数（${cnt}）と違う: ${summary}"

echo "通った: 見張りの出力の終わりに印の付いたスクリプトの数（${cnt}）が出て、grep の数（${cnt}）と同じ"
exit 0
