#!/usr/bin/env bash
# daihon-check: script-lint/s6-c3
# def-hash: sha256:e1260bf86697c5be5dd99a1c77b428bf007078a1e8de0c3e0bf406d6797e2194
# s5-c2 と同じ準備（try-lint15、時間の上限の設定は足さない）で FAKE_MODE=good の見張りで s2-c2 を通したあと、
# fp3-ready が無いと落ち、走るたびに fp3-count に 1 行足す（何度走らせても同じ結果になる）本文に置き換えて
# --no-model で落とし、fp3-ready を作ってから --no-model の見張りを 2 回して、走った回数を数える。
# 1 回目の見張りは初めて通ったので続けて 2 回（wc -l = 2）、2 回目の見張りは前回が通ったので 1 回（wc -l = 3）。
# 試験台は定義どおり（リポジトリのルート）/.tmp/try-lint15。偽の強いモデル（s5-c2 と同じ形）と
# runs-prompts・fp3-ready・fp3-count・見張りの出力は毎回新しい一時ディレクトリに置き、終わりに試験台ごと消す。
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

work="${root}/.tmp/try-lint15"
d="$(mktemp -d "${TMPDIR:-/tmp}/s6-c3.XXXXXX")"
trap 'rm -rf "${d}" "${work}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

ready="${d}/fp3-ready"
count="${d}/fp3-count"

# --- 偽の強いモデル（s5-c2 の fake-runs.sh の good と同じ形。置き場は一時ディレクトリ） ---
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
body='set -euo pipefail; d="$(mktemp -d)"; trap '"'"'rm -rf "${d}"'"'"' EXIT; echo ok'
mkdir -p "$(dirname -- "${draft}")"
{
  echo '#!/usr/bin/env bash'
  grep -m1 '^# daihon-check: ' "${pfile}"
  grep -m1 '^# def-hash: ' "${pfile}"
  printf '%s\n' "${body}"
} > "${draft}"
echo "KANTOKU_VERIFY_RESULT: passed"
echo "KANTOKU_VERIFY_CAUSE: script"
echo "KANTOKU_VERIFY_SUMMARY: 偽物: ${check} の ${cnt} 回目"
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
state_of() {
  jq -r '.checks["s2-c2"].result.state // "なし"' "${work}/daihon/state/scenarios/session-start.json" 2>/dev/null
}
lines_of_count() {
  if [ -f "${count}" ]; then wc -l < "${count}" | tr -d ' '; else echo 0; fi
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

# --- 準備 1: FAKE_MODE=good の見張りで s2-c2 を passed にする ------------------------
watch_model w1
j1="$(s2c2_of w1)" || fail "1 回目の見張りの出力が JSON として読めない"
[ "$(printf '%s' "${j1}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "準備: FAKE_MODE=good の見張りで s2-c2 が passed にならない: ${j1} / $(tail -n 3 "${d}/w1.err")"

script="${work}/daihon/state/scripts/session-start/s2-c2.sh"
[ -f "${script}" ] || fail "準備: s2-c2.sh が置かれていない"

# --- 準備 2: fp3-ready・fp3-count を消し、先頭の 3 行を残して本文を置き換える ----------
rm -f "${ready}" "${count}"
{
  head -n 3 "${script}"
  printf '%s\n' "set -euo pipefail; [ -f ${ready} ] || { echo 'まだ作っていない' >&2; exit 1; }; echo run >> ${count}; echo ok"
} > "${d}/new.sh" || fail "置き換える本文を作れない"
cp "${d}/new.sh" "${script}" || fail "s2-c2.sh を置き換えられない"

# --- 準備 3: --no-model の見張りで s2-c2 を failed にする ----------------------------
watch_no_model w2
st2="$(state_of)"
[ "${st2}" = failed ] || fail "準備: --no-model の見張りのあと s2-c2 が failed でない（${st2}）: $(s2c2_of w2)"

# --- 操作: fp3-ready を作り、--no-model の見張りを 2 回 --------------------------------
touch "${ready}" || fail "fp3-ready を作れない"

watch_no_model w3
j3="$(s2c2_of w3)" || fail "3 回目の見張りの出力が JSON として読めない"
st3="$(state_of)"
n3="$(lines_of_count)"
echo "1 回目の見張りのあと: state=${st3} wc -l=${n3}"

watch_no_model w4
st4="$(state_of)"
n4="$(lines_of_count)"
echo "2 回目の見張りのあと: state=${st4} wc -l=${n4}"

# --- 期待 1: 1 回目の見張りのあと s2-c2 が passed、wc -l は 2 --------------------------
[ "${st3}" = passed ] || fail "1 回目の見張りのあと s2-c2 が passed ではない（${st3}）: ${j3}"
[ "${n3}" = 2 ] || fail "1 回目の見張りのあとの wc -l が 2 ではない（${n3}）"

# --- 期待 2: 見張りの出力の s2-c2 に、初めて通ったので続けてもう 1 回走らせたこと -------
said_text="$(printf '%s' "${j3}" | jq -r '.[] | tostring'; grep 's2-c2' "${d}/w3.err" || true)"
printf '%s\n' "${said_text}" | grep -Eq '初めて|はじめて|first' \
  || fail "見張りの出力の s2-c2 に、初めて通ったことが出ていない: ${said_text}"
printf '%s\n' "${said_text}" | grep -Eq 'もう ?(1|一) ?回|2 ?回目|続けて|二度|second|again' \
  || fail "見張りの出力の s2-c2 に、続けてもう 1 回走らせたことが出ていない: ${said_text}"

# --- 期待 3: 2 回目の見張りのあとも passed、wc -l は 3 ----------------------------------
[ "${st4}" = passed ] || fail "2 回目の見張りのあと s2-c2 が passed ではない（${st4}）: $(s2c2_of w4)"
[ "${n4}" = 3 ] || fail "2 回目の見張りのあとの wc -l が 3 ではない（${n4}）"

echo "通った: 初めて通った見張りで続けて 2 回走らせ（wc -l=2）、出力にもそのことが出て、次の見張りは 1 回だけ（wc -l=3）、どちらも passed"
exit 0
