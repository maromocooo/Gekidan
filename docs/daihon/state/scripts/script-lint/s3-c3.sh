#!/usr/bin/env bash
# daihon-check: script-lint/s3-c3
# def-hash: sha256:15cdff4df429de5c786dda4060e16fec212a83e35d2645f85ab2e81794864636
# 試験台（.tmp/try-lint4）を毎回作り直し、s1-c1 の偽の強いモデル（既定の FAKE_MODE）で見張って s2-c2 を passed にする。
# 続けて s2-c2.sh を「もう一度落とす」で落ちる本文に置き換え、FAKE_MODE=diagnose-script で同じ kantoku watch を 1 回実行する。
# 切り分けで偽物が「スクリプトのせい」と答えて悪い書き方の作り直しを出し、それが検査で書き直されて passed になるかを見る。
# 試験台は定義どおりの場所に作り、次の回の頭で消して作り直す。見張りの出力は一時ディレクトリに置いて消す。
set -uo pipefail

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "${root}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -x "${root}/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が無い" >&2; exit 77; }

tools="${root}/.tmp/try-lint-tools"
work="${root}/.tmp/try-lint4"
script_rel="daihon/state/scripts/session-start/s2-c2.sh"
[ -f "${tools}/fake-strong.sh" ] || { echo "前のチェック s1-c1 が作る偽の強いモデル（.tmp/try-lint-tools/fake-strong.sh）が無い" >&2; exit 77; }

out_dir="$(mktemp -d "${TMPDIR:-/tmp}/s3-c3.XXXXXX")"
trap 'rm -rf "${out_dir}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- 試験台を作り直す --------------------------------------------------------
rm -rf "${work}" "${tools}/prompts" || fail "前回の試験台を消せない"
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台の git を作れない"

run_watch() {
  # $1: FAKE_MODE（空なら既定）、$2: 出力の名前
  (
    cd "${work}" &&
    if [ -n "$1" ]; then export FAKE_MODE="$1"; else unset FAKE_MODE; fi &&
    KANTOKU_STRONG_MODEL="cmd:sh ${tools}/fake-strong.sh" \
    PATH="${root}/Daihon/examples/sample-project:${PATH}" \
    kantoku watch --root . --once --scenario session-start --force --json \
      > "${out_dir}/$2.json" 2> "${out_dir}/$2.err"
  )
  echo "kantoku watch（$2）の終了コード: $?（確かめるのは下の期待だけ）"
}

s2c2_passed() {
  # $1: 出力の名前
  local js
  js="$(jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${out_dir}/$1.json" 2>/dev/null)" \
    || fail "見張りの出力（$1）が JSON として読めない"
  [ "$(printf '%s' "${js}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
    || fail "見張り（$1）のあと s2-c2 が passed になっていない: ${js}"
}

# --- 1 回目の見張り（既定の FAKE_MODE）で s2-c2 を passed にする ----------------
run_watch "" first
s2c2_passed first
target="${work}/${script_rel}"
[ -f "${target}" ] || fail "1 回目の見張りのあと ${script_rel} が無い"

# --- s2-c2.sh の先頭 3 行を残して本文を置き換える ------------------------------
{
  head -n 3 "${target}"
  printf '%s\n' "echo 'もう一度落とす' >&2; exit 1"
} > "${out_dir}/s2-c2.sh" || fail "置き換える本文を作れない"
cat "${out_dir}/s2-c2.sh" > "${target}" || fail "s2-c2.sh を書き換えられない"

rm -rf "${tools}/prompts" || fail "prompts/ を消せない"

# --- 2 回目の見張り（FAKE_MODE=diagnose-script） --------------------------------
run_watch diagnose-script second

# --- 期待 1: s2-c2 が passed ------------------------------------------------
s2c2_passed second

# --- 期待 2: 置かれた s2-c2.sh の中身 ------------------------------------------
# 悪い書き方の文字列は、このスクリプト自身が検査に引っかからないよう $ を別の変数に入れてつなぐ
d='$'
good_line="echo \"「${d}{x}」\""
bad_frag="${d}x」"
bad_line="echo \"「${d}x」\""
[ -f "${target}" ] || fail "${script_rel} が無い"
bash -n "${target}" || fail "s2-c2.sh が bash -n を通らない"
grep -qF -- "${good_line}" "${target}" || fail "s2-c2.sh に ${good_line} が無い"
if grep -qF -- "${bad_frag}" "${target}"; then
  fail "s2-c2.sh に ${bad_frag} が残っている"
fi

# --- 期待 3: チェック s2-c2: を含むプロンプトが 2 つ ---------------------------
matched=()
if [ -d "${tools}/prompts" ]; then
  while IFS= read -r name; do
    [ -f "${tools}/prompts/${name}" ] || continue
    if grep -qF 'チェック s2-c2:' "${tools}/prompts/${name}"; then
      matched+=("${tools}/prompts/${name}")
    fi
  done < <(ls "${tools}/prompts" | LC_ALL=C sort)
fi
[ "${#matched[@]}" -eq 2 ] || fail "チェック s2-c2: を含むプロンプトが 2 つではない（${#matched[@]} 個）"
first="${matched[0]}"
second="${matched[1]}"

# --- 期待 4: 1 つ目は切り分けの依頼で、${code} の決まりがある -----------------------
grep -qF '切り分け' "${first}" || fail "1 つ目のプロンプトが切り分けの依頼ではない"
grep -qF '${code}' "${first}" || fail "1 つ目のプロンプトに \${code} の例が無い"
grep -qF '波かっこ' "${first}" || fail "1 つ目のプロンプトに「波かっこで囲む」決まりが無い"

# --- 期待 5: 2 つ目に引っかかった行と、言語で分けた直し方 ----------------------------
grep -qF -- "${bad_line}" "${second}" || fail "2 つ目のプロンプトに引っかかった行 ${bad_line} が無い"
grep -qiF 'bash' "${second}" || fail "2 つ目のプロンプトに bash の直し方が無い"
grep -qiF 'perl' "${second}" || fail "2 つ目のプロンプトに Perl の直し方が無い"
grep -qF '${名前}' "${second}" || fail "2 つ目のプロンプトに \${名前} に直す直し方が無い"
grep -qiF 'awk' "${second}" || fail "2 つ目のプロンプトに awk の直し方が無い"
grep -qiF 'jq' "${second}" || fail "2 つ目のプロンプトに jq の直し方が無い"
grep -qF '区切' "${second}" || fail "2 つ目のプロンプトに、変数と日本語のあいだを区切る直し方が無い"

echo "通った: 切り分けで作り直された s2-c2.sh は検査で書き直されてから置かれて passed、プロンプトは切り分けの依頼（\${code} の決まり）と書き直しの依頼（引っかかった行と言語で分けた直し方）の 2 つ"
exit 0
