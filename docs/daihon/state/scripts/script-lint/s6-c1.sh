#!/usr/bin/env bash
# daihon-check: script-lint/s6-c1
# def-hash: sha256:3d2dbb076717ce71857d276f784b58ac5223adb0b5271740a8a1fb05dbd82f69
# 時間の上限の設定を足さない試験台で s2-c2 を通したあと、前の回の残りに頼るスクリプト
# （fp1-ready が無いと落ち、あると fp1-residue/s2-c2 を mkdir する）に置き換えて --no-model で落とし、
# fp1-ready を作ってからモデルを使う見張りをして、初めて通ったあとの 2 回目が落ちたので
# 切り分けを飛ばして書き直させたかを確かめる。
# 試験台は定義どおり（リポジトリのルート）/.tmp/try-lint13。偽の強いモデル（s5-c2 と同じ形）と
# runs-prompts・fp1-ready・fp1-residue・見張りの出力は毎回新しい一時ディレクトリに置き、終わりに試験台ごと消す。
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

work="${root}/.tmp/try-lint13"
d="$(mktemp -d "${TMPDIR:-/tmp}/s6-c1.XXXXXX")"
trap 'rm -rf "${d}" "${work}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

ready="${d}/fp1-ready"
residue="${d}/fp1-residue"
prompts_dir="${d}/runs-prompts"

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
body="${good_body}"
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

watch_model() { # $1 = 出力の名前
  (
    cd "${work}" &&
    FAKE_MODE=good \
    KANTOKU_STRONG_MODEL="cmd:sh ${d}/fake-runs.sh" \
    PATH="${root}/Daihon/examples/sample-project:${PATH}" \
    kantoku watch --root . --once --scenario session-start --force --json \
      > "${d}/$1.json" 2> "${d}/$1.err"
  )
  echo "kantoku watch（$1）の終了コード: $?（確かめるのは下の期待だけ）"
}
watch_no_model() { # $1 = 出力の名前
  (
    cd "${work}" &&
    PATH="${root}/Daihon/examples/sample-project:${PATH}" \
    kantoku watch --root . --once --scenario session-start --force --no-model --json \
      > "${d}/$1.json" 2> "${d}/$1.err"
  )
  echo "kantoku watch（$1）の終了コード: $?（確かめるのは下の期待だけ）"
}
s2c2_of() { # $1 = 出力の名前。見張りの出力から s2-c2 の行を JSON の配列で出す
  jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${d}/$1.json" 2>/dev/null
}

# --- 試験台を作る（s5-c2 と同じ準備。時間の上限の設定は足さない） -------------------
rm -rf "${work}" || fail "前回の試験台を消せない"
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台を作れない"
rm -rf "${ready}" "${residue}" && mkdir "${residue}" || fail "fp1-residue を作れない"

# --- 準備 1: FAKE_MODE=good の見張りで s2-c2 を passed にする ------------------------
watch_model w1
j1="$(s2c2_of w1)" || fail "1 回目の見張りの出力が JSON として読めない"
[ "$(printf '%s' "${j1}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "準備: 1 回目の見張りで s2-c2 が passed にならない: ${j1} / $(tail -n 3 "${d}/w1.err")"

script="${work}/daihon/state/scripts/session-start/s2-c2.sh"
[ -f "${script}" ] || fail "準備: s2-c2.sh が置かれていない"

# --- 準備 2: 先頭の 3 行を残して、前の回の残りに頼る本文に置き換える ------------------
{
  head -n 3 "${script}"
  printf '%s\n' "set -euo pipefail; [ -f ${ready} ] || { echo 'まだ作っていない' >&2; exit 1; }; mkdir ${residue}/s2-c2; echo ok"
} > "${d}/new.sh" || fail "置き換える本文を作れない"
cp "${d}/new.sh" "${script}" || fail "s2-c2.sh を置き換えられない"

# --- 準備 3: --no-model の見張りで s2-c2 を理由「まだ作っていない」の failed にする ----
watch_no_model w2
j2="$(s2c2_of w2)" || fail "2 回目の見張りの出力が JSON として読めない"
st2="$(jq -r '.checks["s2-c2"].result.state // "なし"' "${work}/daihon/state/scenarios/session-start.json" 2>/dev/null)"
[ "${st2}" = failed ] || fail "準備: --no-model の見張りのあと s2-c2 が failed でない（${st2}）: ${j2}"
if ! printf '%s' "${j2}" | grep -q 'まだ作っていない' \
   && ! jq -r '.checks["s2-c2"].result | tostring' "${work}/daihon/state/scenarios/session-start.json" | grep -q 'まだ作っていない'; then
  fail "準備: s2-c2 の落ちた理由に「まだ作っていない」が無い: ${j2}"
fi

# --- 操作: fp1-ready を作り、runs-prompts を消して、モデルを使う見張りを 1 回 -----------
touch "${ready}" && rm -rf "${prompts_dir}" || fail "fp1-ready を作れない"
watch_model w3
j3="$(s2c2_of w3)" || fail "3 回目の見張りの出力が JSON として読めない"

# --- 期待 1: s2-c2 が passed ----------------------------------------------------
[ "$(printf '%s' "${j3}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "s2-c2 が passed になっていない: ${j3} / $(tail -n 3 "${d}/w3.err")"

# --- 期待 2: チェック s2-c2: を含むプロンプトがちょうど 1 つ ---------------------------
prompts=()
if [ -d "${prompts_dir}" ]; then
  while IFS= read -r f; do
    [ -n "${f}" ] && prompts+=("${f}")
  done < <(grep -l '^チェック s2-c2:' "${prompts_dir}"/* 2>/dev/null | sort)
fi
[ "${#prompts[@]}" -eq 1 ] || fail "チェック s2-c2: を含むプロンプトがちょうど 1 つではない（${#prompts[@]} 個）"
p="${prompts[0]}"

# --- 期待 3: そのプロンプトに、初めて通ったあとの 2 回目が落ちたこと（1 回目は 0、2 回目は 0 以外）
grep -Eq '初めて通|first pass|first time' "${p}" \
  || fail "プロンプトに、初めて通ったあと続けて走らせたことが無い"
grep -Eq '2 ?回目|second' "${p}" || fail "プロンプトに、2 回目が落ちたことが無い"
grep -Eq '終了コード ?:? ?0([^0-9]|$)|exit (code|status):? ?0([^0-9]|$)' "${p}" \
  || fail "プロンプトに、1 回目の終了コード 0 が無い"
grep -Eq '終了コード ?:? ?[1-9][0-9]*|exit (code|status):? ?[1-9][0-9]*' "${p}" \
  || fail "プロンプトに、2 回目の 0 以外の終了コードが無い"

# --- 期待 4: 2 回目の出力の最後の行（File exists を含む） -----------------------------
grep -q 'File exists' "${p}" || fail "プロンプトに、2 回目の出力の最後の行（File exists）が無い"

# --- 期待 5: 続けて何度走らせても同じ結果になるように書く決まり ------------------------
grep -q '続けて何度走らせても同じ結果' "${p}" \
  || fail "プロンプトに、続けて何度走らせても同じ結果になるように書く決まりが無い"

# --- 期待 6: 見張りの出力の s2-c2 に、初めて通ったあとの 2 回目が落ちたので書き直させたこと
said=no
if grep 's2-c2' "${d}/w3.err" | grep '書き直' | grep -Eq '初めて|2 ?回目'; then
  said=yes
elif printf '%s' "${j3}" | grep '書き直' | grep -Eq '初めて|2 ?回目'; then
  said=yes
fi
[ "${said}" = yes ] || fail "見張りの出力の s2-c2 に、初めて通ったあとの 2 回目が落ちたので書き直させたことが出ていない: ${j3}"

# --- 期待 7: s2-c2.sh に mktemp -d があり、fp1-residue は無い -------------------------
[ -f "${script}" ] || fail "s2-c2.sh が無い"
grep -qF -- 'mktemp -d' "${script}" || fail "s2-c2.sh に mktemp -d が無い"
if grep -qF -- 'fp1-residue' "${script}"; then
  fail "s2-c2.sh に fp1-residue が残っている"
fi

echo "通った: 初めて通ったあとの 2 回目が File exists で落ち、切り分けを飛ばして 1 回で書き直させ、s2-c2 は mktemp -d のスクリプトで passed"
exit 0
