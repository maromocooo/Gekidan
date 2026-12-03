#!/usr/bin/env bash
# daihon-check: script-lint/s3-c3
# def-hash: sha256:4c8ed683247498b42c4526887ea36ccc831af1fcc335c6ff0946afa6616c6364
# s3-c2 の続き。試験台（.tmp/try-lint）の s2-c2.sh を「もう一度落とす」で落ちる本文に置き換え、
# 偽の強いモデル（FAKE_MODE=diagnose-script）で同じ kantoku watch を 1 回実行する。
# 理由が前回と違うので切り分けに回り、偽物が「スクリプトのせい」と答えて悪い書き方の作り直しを出す。
# それが検査に引っかかって書き直され、s2-c2 が passed になるかを見る。
# 試験台は前のチェックから続けて使うので消さない。見張りの出力だけ一時ディレクトリに置いて消す。
set -uo pipefail

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
[ -d "${root}/Daihon/examples/sample-project" ] || { echo "Daihon/examples/sample-project が無い" >&2; exit 77; }

tools="${root}/.tmp/try-lint-tools"
work="${root}/.tmp/try-lint"
script_rel="daihon/state/scripts/session-start/s2-c2.sh"
state_rel="daihon/state/scenarios/session-start.json"
[ -f "${tools}/fake-strong.sh" ] || { echo "前のチェック s1-c1 が作る偽の強いモデル（.tmp/try-lint-tools/fake-strong.sh）が無い" >&2; exit 77; }
[ -f "${work}/${script_rel}" ] || { echo "前のチェック s1-c1 が残す試験台の ${script_rel} が無い" >&2; exit 77; }
# 前回の記録がすでに「もう一度落とす」での落ちなら、理由が同じになり切り分けに回らないので確かめられない
prev="$(jq -r '(.checks["s2-c2"].result.state // "") + " " + (.checks["s2-c2"].result.evidence.summary // "")' "${work}/${state_rel}" 2>/dev/null || true)"
case "${prev}" in
  failed*"もう一度落とす"*) echo "試験台が s3-c2 から続いた状態ではない（s2-c2 の前回の記録がすでに「もう一度落とす」での落ち）" >&2; exit 77 ;;
esac

out_dir="$(mktemp -d "${TMPDIR:-/tmp}/s3-c3.XXXXXX")"
trap 'rm -rf "${out_dir}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- s2-c2.sh の先頭 3 行を残して本文を置き換える ------------------------------
target="${work}/${script_rel}"
{
  head -n 3 "${target}"
  printf '%s\n' "echo 'もう一度落とす' >&2; exit 1"
} > "${out_dir}/s2-c2.sh" || fail "置き換える本文を作れない"
cat "${out_dir}/s2-c2.sh" > "${target}" || fail "s2-c2.sh を書き換えられない"

rm -rf "${tools}/prompts" || fail "prompts/ を消せない"

# --- 同じ kantoku watch を 1 回 ------------------------------------------------
(
  cd "${work}" &&
  FAKE_MODE=diagnose-script \
  KANTOKU_STRONG_MODEL="cmd:sh ${tools}/fake-strong.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${out_dir}/out.json" 2> "${out_dir}/err.txt"
)
echo "kantoku watch の終了コード: $?（確かめるのは下の期待だけ）"

# --- 期待 1: s2-c2 が passed ------------------------------------------------
s2c2_json="$(jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${out_dir}/out.json" 2>/dev/null)" \
  || fail "見張りの出力が JSON として読めない"
[ "$(printf '%s' "${s2c2_json}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "s2-c2 が passed になっていない: ${s2c2_json}"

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
grep -qE 'すぐ後ろ|直後' "${first}" || fail "1 つ目のプロンプトに「変数のすぐ後ろに続くとき」の決まりが無い"
grep -qF '日本語' "${first}" || fail "1 つ目のプロンプトに「日本語などの文字が続くとき」の決まりが無い"
grep -qF '必ず' "${first}" || fail "1 つ目のプロンプトに「必ず囲む」の決まりが無い"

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
