#!/usr/bin/env bash
# daihon-check: script-lint/s1-c2
# def-hash: sha256:0461184e5fee4175a22c9d91c6cf379941a643542b0784a51dd8f1c3dbd1b235
# s1-c1 の続き。偽の強いモデルが残したプロンプトのうち、「チェック s2-c2:」を含むものを
# 番号の順に 2 つ読み、1 つ目に ${code} の決まり、2 つ目に引っかかった行と言語で分けた直し方があるかを見る。
# 読むだけなので、何も作らず何も消さない。
set -uo pipefail

root="$(pwd)"
pdir="${root}/.tmp/try-lint-tools/prompts"
[ -d "${pdir}" ] || { echo "前のチェック s1-c1 が残すプロンプトの置き場（.tmp/try-lint-tools/prompts）が無い" >&2; exit 77; }

fail() { echo "落ちた: $*" >&2; exit 1; }

# 番号の順（通し番号のファイル名の順）に、「チェック s2-c2:」を含むものを集める
matched=()
while IFS= read -r name; do
  [ -f "${pdir}/${name}" ] || continue
  if grep -qF 'チェック s2-c2:' "${pdir}/${name}"; then
    matched+=("${pdir}/${name}")
  fi
done < <(ls "${pdir}" | LC_ALL=C sort)

[ "${#matched[@]}" -ge 2 ] || fail "チェック s2-c2: を含むプロンプトが 2 つ無い（${#matched[@]} 個）"
first="${matched[0]}"
second="${matched[1]}"

# --- 1 つ目: 変数は ${code} のように波かっこで囲み、すぐ後ろに日本語などが続くときは必ず囲む
grep -qF '${code}' "${first}" || fail "1 つ目のプロンプトに \${code} の例が無い"
grep -qF '波かっこ' "${first}" || fail "1 つ目のプロンプトに「波かっこで囲む」決まりが無い"
grep -qE 'すぐ後ろ|直後' "${first}" || fail "1 つ目のプロンプトに「変数のすぐ後ろに続くとき」の決まりが無い"
grep -qF '日本語' "${first}" || fail "1 つ目のプロンプトに「日本語などの文字が続くとき」の決まりが無い"
grep -qF '必ず' "${first}" || fail "1 つ目のプロンプトに「必ず囲む」の決まりが無い"

# --- 2 つ目: 検査に引っかかった行と、言語で分けた直し方
d='$'
bad_line="echo \"「${d}x」\""
grep -qF -- "${bad_line}" "${second}" || fail "2 つ目のプロンプトに引っかかった行 ${bad_line} が無い"
grep -qiF 'bash' "${second}" || fail "2 つ目のプロンプトに bash の直し方が無い"
grep -qiF 'perl' "${second}" || fail "2 つ目のプロンプトに Perl の直し方が無い"
grep -qF '${名前}' "${second}" || fail "2 つ目のプロンプトに \${名前} に直す直し方が無い"
grep -qiF 'awk' "${second}" || fail "2 つ目のプロンプトに awk の直し方が無い"
grep -qiF 'jq' "${second}" || fail "2 つ目のプロンプトに jq の直し方が無い"
grep -qF '区切' "${second}" || fail "2 つ目のプロンプトに、変数と日本語のあいだを区切る直し方が無い"

echo "通った: 1 つ目に \${code} の決まり、2 つ目に引っかかった行と言語で分けた直し方がある"
exit 0
