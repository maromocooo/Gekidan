#!/usr/bin/env bash
# daihon-check: script-lint/s4-c1
# def-hash: sha256:d80713ebbd1cc52709cb542977cc647b256cfeb90b848dc0bc7d143256a37dc5
# 前の回の残りに頼るスクリプトを書く偽の強いモデルで、続けて 2 回走らせて同じ結果になる
# スクリプトだけが置かれるかを確かめる。
# 試験の場所は定義どおり（リポジトリのルート）/.tmp/try-lint5 と /.tmp/try-lint-tools。
# s4-c2 が fake-residue.sh を使うので、偽物は消さない。見張りの出力だけ一時ディレクトリに置いて消す。
set -uo pipefail

root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "${root}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -x "${root}/Daihon/examples/sample-project/sample-cli" ] || { echo "sample-cli が無い" >&2; exit 77; }

tools="${root}/.tmp/try-lint-tools"
work="${root}/.tmp/try-lint5"
out_dir="$(mktemp -d "${TMPDIR:-/tmp}/s4-c1.XXXXXX")"
trap 'rm -rf "${out_dir}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- 偽の強いモデル ---------------------------------------------------------
mkdir -p "${tools}"
cat > "${tools}/fake-residue.sh" <<'FAKE'
#!/bin/sh
# 偽の強いモデル（試験用）。標準入力のプロンプトを residue-prompts/ に通し番号で残し、
# 同じチェックについて何回目か（n）で、下書きに書く本文を FAKE_MODE に応じて変える。
# once: 1 回目は residue/<id>-<n> を mkdir する（続けて 2 回走らせると 2 回目は File exists）、
#       2 回目からは毎回新しい一時フォルダを使う。always-once: 毎回 1 回目と同じ形。
tools_dir=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
pdir="${tools_dir}/residue-prompts"
mkdir -p "${pdir}"
n=$(ls "${pdir}" | wc -l | tr -d ' ')
n=$((n + 1))
pfile="${pdir}/$(printf '%04d' "${n}").txt"
cat > "${pfile}"
check=$(grep -m1 '^チェック [^:]*:' "${pfile}" | sed 's/^チェック \([^:]*\):.*/\1/')
count=$(grep -l "^チェック ${check}:" "${pdir}"/*.txt | wc -l | tr -d ' ')
mode="${FAKE_MODE:-once}"
root=$(grep -m1 '^リポジトリ: ' "${pfile}" | sed 's/^リポジトリ: //')
rel=$(grep -m1 '書く場所（リポジトリのルートから）: ' "${pfile}" | sed 's/.*書く場所（リポジトリのルートから）: //')
case "${rel}" in /*) draft="${rel}" ;; *) draft="${root}/${rel}" ;; esac
once_body="set -euo pipefail; mkdir ${tools_dir}/residue/${check}-${count}; echo ok"
good_body='set -euo pipefail; d="$(mktemp -d)"; trap '"'"'rm -rf "${d}"'"'"' EXIT; mkdir "${d}/work"; echo ok'
case "${mode}" in
  always-once) body="${once_body}" ;;
  *) if [ "${count}" -le 1 ]; then body="${once_body}"; else body="${good_body}"; fi ;;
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
rm -rf "${work}" "${tools}/residue-prompts" "${tools}/residue" || fail "前回の試験台を消せない"
mkdir -p "${tools}/residue" || fail "residue を作れない"
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台の git を作れない"

(
  cd "${work}" &&
  FAKE_MODE=once \
  KANTOKU_STRONG_MODEL="cmd:sh ${tools}/fake-residue.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${out_dir}/out.json" 2> "${out_dir}/err.txt"
)
echo "kantoku watch の終了コード: $?（確かめるのは下の期待だけ）"

script="${work}/daihon/state/scripts/session-start/s2-c2.sh"

# 置かれたスクリプトを bash で続けて 2 回実行する
run1=none
run2=none
if [ -f "${script}" ]; then
  ( cd "${work}" && bash "${script}" ) > "${out_dir}/run1.txt" 2>&1; run1=$?
  ( cd "${work}" && bash "${script}" ) > "${out_dir}/run2.txt" 2>&1; run2=$?
fi

# --- 期待 1: s2-c2 が passed ------------------------------------------------
s2c2_json="$(jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${out_dir}/out.json" 2>/dev/null)" \
  || fail "見張りの出力が JSON として読めない"
[ "$(printf '%s' "${s2c2_json}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "s2-c2 が passed になっていない: ${s2c2_json}"

# --- 期待 2: チェック s2-c2: を含むプロンプトが 2 つ ---------------------------
prompts=()
if [ -d "${tools}/residue-prompts" ]; then
  while IFS= read -r f; do
    [ -n "${f}" ] && prompts+=("${f}")
  done < <(grep -l '^チェック s2-c2:' "${tools}/residue-prompts"/* 2>/dev/null | sort)
fi
[ "${#prompts[@]}" -eq 2 ] || fail "チェック s2-c2: を含むプロンプトが 2 つではない（${#prompts[@]} 個）"
p1="${prompts[0]}"
p2="${prompts[1]}"

# --- 期待 3: 1 つ目に、続けて何度走らせても同じ結果・毎回新しい一時フォルダ・前の回の残りに頼らない
grep -q '同じ結果' "${p1}" || fail "1 つ目のプロンプトに、続けて何度走らせても同じ結果になるように書く決まりが無い"
grep -q '一時フォルダ' "${p1}" || fail "1 つ目のプロンプトに、毎回新しい一時フォルダを作って使う決まりが無い"
grep -q '残り' "${p1}" || fail "1 つ目のプロンプトに、前の回の残りに頼らない決まりが無い"

# --- 期待 4: 2 つ目に、2 回続けて走らせて結果が違ったこと（1 回目 0、2 回目 0 以外）と File exists
grep -Eq '違|異な|同じにならな' "${p2}" || fail "2 つ目のプロンプトに、2 回続けて走らせて結果が違ったことが無い"
grep -Eq '終了コード[^0-9]{0,8}0([^0-9]|$)' "${p2}" || fail "2 つ目のプロンプトに、1 回目の終了コード 0 が無い"
grep -Eq '終了コード[^0-9]{0,8}[1-9]' "${p2}" || fail "2 つ目のプロンプトに、2 回目の 0 以外の終了コードが無い"
grep -q 'File exists' "${p2}" || fail "2 つ目のプロンプトに、2 回目の出力の最後の行（File exists）が無い"

# --- 期待 5: 見張りの出力の s2-c2 に、2 回の結果が違ったので書き直させたことが出る
said_rewrite=no
if grep 's2-c2' "${out_dir}/err.txt" | grep '書き直' | grep -Eq '違|異な|同じにならな'; then
  said_rewrite=yes
elif printf '%s' "${s2c2_json}" | grep '書き直' | grep -Eq '違|異な|同じにならな'; then
  said_rewrite=yes
fi
[ "${said_rewrite}" = yes ] || fail "見張りの出力の s2-c2 に、2 回の結果が違ったので書き直させたことが出ていない"

# --- 期待 6: 置かれたスクリプトの中身と、続けて 2 回の実行 -----------------------
[ -f "${script}" ] || fail "daihon/state/scripts/session-start/s2-c2.sh が無い"
grep -qF -- 'mktemp -d' "${script}" || fail "s2-c2.sh に mktemp -d が無い"
if grep -qF -- 'residue' "${script}"; then
  fail "s2-c2.sh に residue が残っている"
fi
[ "${run1}" = 0 ] || fail "s2-c2.sh の 1 回目の実行が終了コード 0 ではない（${run1}）"
[ "${run2}" = 0 ] || fail "s2-c2.sh の 2 回目の実行が終了コード 0 ではない（${run2}）: $(tail -n 1 "${out_dir}/run2.txt")"

echo "通った: s2-c2 は 2 回の結果が違ったあと書き直されて passed、置かれたスクリプトは続けて 2 回とも終了コード 0"
exit 0
