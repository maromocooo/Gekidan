#!/usr/bin/env bash
# daihon-check: script-lint/s1-c1
# def-hash: sha256:0d4bb3ffff7d23fc96152b306ef066875df9383e37bbdace82886f7975c68b3a
# 偽の強いモデルで、書き方の検査に引っかかったスクリプトが書き直されてから使われるかを確かめる。
# 定義どおり、試験の場所は（リポジトリのルート）/.tmp/try-lint と /.tmp/try-lint-tools。
# 後に続くチェック（s1-c2・s3-*）がこの 2 つを使うので、ここでは消さない。見張りの出力だけ一時ディレクトリに置いて消す。
set -uo pipefail

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "${root}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -x "${root}/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が無い" >&2; exit 77; }

tools="${root}/.tmp/try-lint-tools"
work="${root}/.tmp/try-lint"
out_dir="$(mktemp -d "${TMPDIR:-/tmp}/s1-c1.XXXXXX")"
trap 'rm -rf "${out_dir}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- 偽の強いモデル ---------------------------------------------------------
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

# --- 試験台を作って見張る ---------------------------------------------------
rm -rf "${work}" "${tools}/prompts" || fail "前回の試験台を消せない"
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台の git を作れない"

(
  cd "${work}" &&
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

# --- 期待 2: チェック s2-c2: を含むプロンプトが 2 つ ---------------------------
n_prompts=0
if [ -d "${tools}/prompts" ]; then
  n_prompts="$(grep -l '^チェック s2-c2:' "${tools}/prompts"/* 2>/dev/null | wc -l | tr -d ' ')"
fi
[ "${n_prompts}" -eq 2 ] || fail "チェック s2-c2: を含むプロンプトが 2 つではない（${n_prompts} 個）"

# --- 期待 3: 見張りの出力に、s2-c2 の 1 回目が検査に引っかかって書き直させたことが出る
said_rewrite=no
if grep 's2-c2' "${out_dir}/err.txt" | grep '検査' | grep -q '書き直'; then
  said_rewrite=yes
elif printf '%s' "${s2c2_json}" | grep '検査' | grep -q '書き直'; then
  said_rewrite=yes
fi
[ "${said_rewrite}" = yes ] || fail "見張りの出力に、s2-c2 が検査に引っかかって書き直させたことが出ていない"

# --- 期待 4: 置かれたスクリプトの中身 -------------------------------------------
script="${work}/daihon/state/scripts/session-start/s2-c2.sh"
[ -f "${script}" ] || fail "daihon/state/scripts/session-start/s2-c2.sh が無い"
bash -n "${script}" || fail "s2-c2.sh が bash -n を通らない"
d='$'
good_line="echo \"「${d}{x}」\""
bad_frag="${d}x」"
grep -qF -- "${good_line}" "${script}" || fail "s2-c2.sh に ${good_line} が無い"
if grep -qF -- "${bad_frag}" "${script}"; then
  fail "s2-c2.sh に ${bad_frag} が残っている"
fi

echo "通った: s2-c2 は検査に引っかかったあと書き直されて passed、置かれたスクリプトは波かっこで囲んだ書き方"
exit 0
