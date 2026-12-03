#!/usr/bin/env bash
# daihon-check: script-lint/s3-c1
# def-hash: sha256:58ebbf688f03a87b8b32af256fc58643525fc08b16d4ee01239ff83dfdc5b3e6
# 試験台を毎回作り直す。偽の強いモデル（s1-c1 と同じ中身）で s2-c2 を passed にしてから、
# s2-c2.sh の本文を「まだ作っていない」で落ちる形に置き換え、FAKE_MODE=diagnose-unknown で同じ kantoku watch を 2 回。
# 2 回とも failed で理由に「まだ作っていない」があり、チェック s2-c2: を含む切り分けのプロンプトが 1 つだけかを見る。
# 試験台・偽物・プロンプトは全部一時ディレクトリに置き、終わりに消す（決まった場所には何も残さない）。
set -uo pipefail

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "${root}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -x "${root}/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が無い" >&2; exit 77; }

mkdir -p "${root}/.tmp" 2>/dev/null || true
d="$(mktemp -d "${root}/.tmp/s3-c1.XXXXXX" 2>/dev/null || mktemp -d)"
trap 'rm -rf "${d}"' EXIT
tools="${d}/tools"
work="${d}/try-lint7"
out_dir="${d}/out"
mkdir -p "${tools}" "${out_dir}"

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- 偽の強いモデル（s1-c1 と同じ中身。プロンプトは自分のフォルダの prompts/ に残す） ----
cat > "${tools}/fake-strong.sh" <<'FAKE'
#!/bin/sh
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

# --- 試験台を作る -----------------------------------------------------------
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台の git を作れない"

run_watch() { # $1 = 出力の名前、残りは環境変数の割り当て
  local name="$1"; shift
  (
    cd "${work}" &&
    env "$@" \
      KANTOKU_STRONG_MODEL="cmd:sh ${tools}/fake-strong.sh" \
      PATH="${root}/Daihon/examples/sample-project:${PATH}" \
      kantoku watch --root . --once --scenario session-start --force --json \
      > "${out_dir}/${name}.json" 2> "${out_dir}/${name}.err" < /dev/null
  )
  echo "kantoku watch（${name}）の終了コード: $?（確かめるのは下の期待だけ）"
}

s2c2_of() { # $1 = 出力の名前
  jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${out_dir}/$1.json" 2>/dev/null
}

# --- 既定の FAKE_MODE で s2-c2 を passed にする ------------------------------
run_watch first FAKE_MODE=default
first_json="$(s2c2_of first)" || fail "準備の見張りの出力が JSON として読めない"
[ "$(printf '%s' "${first_json}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "準備の見張りで s2-c2 が passed にならない: ${first_json}"

# --- s2-c2.sh の先頭 3 行を残して本文を置き換える ------------------------------
target="${work}/daihon/state/scripts/session-start/s2-c2.sh"
[ -f "${target}" ] || fail "準備の見張りのあと s2-c2.sh が置かれていない"
{
  head -n 3 "${target}"
  printf '%s\n' "echo 'まだ作っていない' >&2; exit 1"
} > "${d}/s2-c2.new" || fail "置き換える本文を作れない"
cat "${d}/s2-c2.new" > "${target}" || fail "s2-c2.sh を書き換えられない"

rm -rf "${tools}/prompts" || fail "prompts/ を消せない"

# --- FAKE_MODE=diagnose-unknown で同じ kantoku watch を 2 回 -------------------
for i in 1 2; do
  run_watch "run${i}" FAKE_MODE=diagnose-unknown
  s2c2_json="$(s2c2_of "run${i}")" || fail "${i} 回目の見張りの出力が JSON として読めない"
  n_ok="$(printf '%s' "${s2c2_json}" | jq '[.[] | select(.result == "failed" and ((.summary // "") | contains("まだ作っていない")))] | length')"
  [ "${n_ok}" -ge 1 ] || fail "${i} 回目: s2-c2 が failed で理由に「まだ作っていない」がある結果が無い: ${s2c2_json}"
done

# --- 期待: チェック s2-c2: を含む切り分けのプロンプトは 1 つだけ ------------------
n_diag=0
if [ -d "${tools}/prompts" ]; then
  for f in "${tools}/prompts"/*; do
    [ -f "${f}" ] || continue
    if grep -qF 'チェック s2-c2:' "${f}" && grep -qF '切り分け' "${f}"; then
      n_diag=$((n_diag + 1))
    fi
  done
fi
[ "${n_diag}" -eq 1 ] || fail "チェック s2-c2: を含む切り分けのプロンプトが 1 つではない（${n_diag} 個）"

echo "通った: 2 回とも s2-c2 は「まだ作っていない」で failed、切り分けのプロンプトは 1 つだけ"
exit 0
