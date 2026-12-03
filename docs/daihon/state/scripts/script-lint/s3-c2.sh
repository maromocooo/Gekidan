#!/usr/bin/env bash
# daihon-check: script-lint/s3-c2
# def-hash: sha256:030c81b30b399285cf9469661452ff737eca321ae2e6205c7fafd20deeef7666
# s3-c1 の続き。試験台（.tmp/try-lint）の s2-c2.sh を「x: unbound variable」で落ちる本文に置き換え、
# 偽の強いモデル（FAKE_MODE=diagnose-unknown）で同じ kantoku watch を 1 回実行する。
# 終了コードは前回と同じ 1 だが理由が違うので、切り分けのプロンプトが 1 つ出て、その中のスクリプトの出力に
# unbound variable があるかを見る。後に続くチェック（s3-c3）が試験台を使うので、試験台は消さない。
# 見張りの出力だけ一時ディレクトリに置いて消す。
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
# すでにこのチェックを踏んだあとの試験台（前回の記録が unbound variable での落ち）なら、理由が同じになり確かめられない
prev="$(jq -r '(.checks["s2-c2"].result.state // "") + " " + (.checks["s2-c2"].result.evidence.summary // "")' "${work}/${state_rel}" 2>/dev/null || true)"
case "${prev}" in
  failed*"unbound variable"*) echo "試験台が s3-c1 から続いた状態ではない（s2-c2 の前回の記録がすでに unbound variable での落ち）" >&2; exit 77 ;;
esac

out_dir="$(mktemp -d "${TMPDIR:-/tmp}/s3-c2.XXXXXX")"
trap 'rm -rf "${out_dir}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- s2-c2.sh の先頭 3 行を残して本文を置き換える ------------------------------
target="${work}/${script_rel}"
{
  head -n 3 "${target}"
  printf '%s\n' "echo 'x: unbound variable' >&2; exit 1"
} > "${out_dir}/s2-c2.sh" || fail "置き換える本文を作れない"
cat "${out_dir}/s2-c2.sh" > "${target}" || fail "s2-c2.sh を書き換えられない"

rm -rf "${tools}/prompts" || fail "prompts/ を消せない"

# --- 同じ kantoku watch を 1 回 ------------------------------------------------
(
  cd "${work}" &&
  FAKE_MODE=diagnose-unknown \
  KANTOKU_STRONG_MODEL="cmd:sh ${tools}/fake-strong.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${out_dir}/out.json" 2> "${out_dir}/err.txt"
)
echo "kantoku watch の終了コード: $?（確かめるのは下の期待だけ）"

s2c2_json="$(jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${out_dir}/out.json" 2>/dev/null)" \
  || fail "見張りの出力が JSON として読めない"
# 期待: s2-c2 が failed で、理由に unbound variable がある
n_ok="$(printf '%s' "${s2c2_json}" | jq '[.[] | select(.result == "failed" and ((.summary // "") | contains("unbound variable")))] | length')"
[ "${n_ok}" -ge 1 ] || fail "s2-c2 が failed で理由に unbound variable がある結果が無い: ${s2c2_json}"

# --- 期待: チェック s2-c2: を含む切り分けのプロンプトが 1 つある ------------------
matched=()
if [ -d "${tools}/prompts" ]; then
  while IFS= read -r name; do
    [ -f "${tools}/prompts/${name}" ] || continue
    if grep -qF 'チェック s2-c2:' "${tools}/prompts/${name}" && grep -qF '切り分け' "${tools}/prompts/${name}"; then
      matched+=("${tools}/prompts/${name}")
    fi
  done < <(ls "${tools}/prompts" | LC_ALL=C sort)
fi
[ "${#matched[@]}" -eq 1 ] || fail "チェック s2-c2: を含む切り分けのプロンプトが 1 つではない（${#matched[@]} 個）"

# --- 期待: そのプロンプトの中のスクリプトの出力に unbound variable がある ----------
# 「スクリプトの出力」の見出しのあとの、最初のコードブロックの中身を取り出す
script_out="$(awk '
  index($0, "スクリプトの出力") == 1 { found = 1; next }
  found && !inblock && /^```/ { inblock = 1; next }
  inblock && /^```/ { exit }
  inblock { print }
' "${matched[0]}")"
[ -n "${script_out}" ] || fail "切り分けのプロンプトにスクリプトの出力の欄が見つからない"
printf '%s\n' "${script_out}" | grep -qF 'unbound variable' \
  || fail "切り分けのプロンプトのスクリプトの出力に unbound variable が無い: ${script_out}"

echo "通った: s2-c2 は unbound variable で failed、理由が前回と違うので切り分けのプロンプトが 1 つ出て、その出力の欄に unbound variable がある"
exit 0
