#!/usr/bin/env bash
# daihon-check: script-lint/s5-c3
# def-hash: sha256:81366492955ef1e04d0693c9d19a33d7f4fbd511b376b5261558f6840b5a8307
# 再実行用スクリプト 1 個ごとの時間の上限を 3 秒にした試験台で、s2-c2 を passed にしてから
# 本文を sleep 30 に置き換え、モデルなしの見張りが 30 秒待たずに「時間切れ（上限 3 秒）」で落とすかを確かめる。
# 試験台は定義どおり（リポジトリのルート）/.tmp/try-lint11。偽の強いモデル（s5-c2 と同じ形）と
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

# 外から渡された時間の上限の設定に左右されないようにする
unset KANTOKU_SCRIPT_TIMEOUT_SECS KANTOKU_PRE_PLACE_TIMEOUT_SECS

work="${root}/.tmp/try-lint11"
d="$(mktemp -d "${TMPDIR:-/tmp}/s5-c3.XXXXXX")"
trap 'rm -rf "${d}" "${work}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- 偽の強いモデル（s5-c2 の fake-runs.sh と同じ形。プロンプトは一時ディレクトリに残す） ---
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
case "${mode}" in
  slow) if [ "${count}" -le 1 ]; then body='set -euo pipefail; sleep 4; echo ok'; else body="${good_body}"; fi ;;
  *) body="${good_body}" ;;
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

# --- README から、1 個ごとの時間の上限の設定のしかたを読む ---------------------
timeout_re='timeout|time limit|time-limit|時間の上限|時間切れ'
per_re='per[- ]script|per re-run|every run|each script|1 個ごと|1 つごと'
per_lines="$(grep -iE "${timeout_re}" "${readme}" | grep -iE "${per_re}" || true)"
[ -n "${per_lines}" ] || fail "Kantoku の README に、1 個ごとの時間の上限の設定のしかたが書かれていない"

env_name=""
cfg_file="$(printf '%s\n' "${per_lines}" | grep -oE '\.kantoku/[A-Za-z0-9_./-]+\.(json|toml)' | head -n 1 || true)"
cfg_body="$(printf '%s\n' "${per_lines}" | grep -oE '`[^`]*[0-9][^`]*`' | tr -d '`' | grep -vE '^[[:space:]]*KANTOKU_' | grep -E '[{=:]' | grep -iE 'script' | grep -viE 'pre_place|pre-place' | head -n 1 || true)"
if [ -n "${cfg_file}" ] && [ -n "${cfg_body}" ]; then
  # 例の秒数を 3 にして置く
  cfg_body="$(printf '%s\n' "${cfg_body}" | sed -E 's/[0-9]+/3/')"
else
  env_name="$(printf '%s\n' "${per_lines}" | grep -oE 'KANTOKU_[A-Z0-9_]+' | grep -iE 'time|secs|limit' | grep -viE 'PRE_PLACE' | head -n 1 || true)"
  [ -n "${env_name}" ] || fail "Kantoku の README から、1 個ごとの時間の上限の設定のしかたが読み取れない: ${per_lines}"
fi

# --- 試験台を作る（s5-c2 と同じ準備。置く前の上限は変えず、1 個ごとの上限を 3 秒に） ---
rm -rf "${work}" || fail "前回の試験台を消せない"
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md
) || fail "試験台にチェックを足せない"
if [ -n "${cfg_file}" ]; then
  mkdir -p "$(dirname -- "${work}/${cfg_file}")" || fail "設定ファイルの置き場を作れない"
  printf '%s\n' "${cfg_body}" > "${work}/${cfg_file}" || fail "設定ファイルを書けない"
fi
(
  cd "${work}" &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台の git を作れない"

if [ -n "${env_name}" ]; then export "${env_name}=3"; fi

# --- 1 回目の見張り: FAKE_MODE=good で s2-c2 を passed にする ---------------------
(
  cd "${work}" &&
  FAKE_MODE=good \
  KANTOKU_STRONG_MODEL="cmd:sh ${d}/fake-runs.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${d}/out1.json" 2> "${d}/err1.txt"
)
state_file="${work}/daihon/state/scenarios/session-start.json"
script="${work}/daihon/state/scripts/session-start/s2-c2.sh"
st1="$(jq -r '.checks["s2-c2"].result.state' "${state_file}" 2>/dev/null || true)"
[ "${st1}" = passed ] || fail "準備の見張りで s2-c2 が passed にならない（${st1}）"
[ -f "${script}" ] || fail "準備の見張りのあと s2-c2.sh が無い"

# --- 本文を sleep 30 に置き換える（先頭の 3 行は残す） -----------------------------
{ head -n 3 "${script}"; echo 'sleep 30; echo ok'; } > "${d}/new.sh" || fail "置き換える本文を作れない"
cp "${d}/new.sh" "${script}" || fail "s2-c2.sh を置き換えられない"

# --- 2 回目の見張り: モデルなし。かかった秒数を測る -------------------------------
start=$(date +%s)
(
  cd "${work}" &&
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --no-model --json \
    > "${d}/out2.json" 2> "${d}/err2.txt"
)
elapsed=$(( $(date +%s) - start ))
echo "elapsed=${elapsed}"
st2="$(jq -r '.checks["s2-c2"].result.state' "${state_file}" 2>/dev/null || true)"
echo "jq: ${st2}"

# --- 期待 1: 見張りの出力の s2-c2 が落ちていて、理由に「時間切れ」と上限の 3 秒 ----------
s2c2_json="$(jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${d}/out2.json" 2>/dev/null)" \
  || fail "見張りの出力が JSON として読めない"
[ "$(printf '%s' "${s2c2_json}" | jq '[.[] | select(.result == "failed")] | length')" -ge 1 ] \
  || fail "見張りの出力の s2-c2 が落ちていない: ${s2c2_json}"
reason_text="$(printf '%s' "${s2c2_json}" | jq -r '.[] | select(.result == "failed") | (.summary // "") , (.reason // "")'; grep 's2-c2' "${d}/err2.txt" || true)"
printf '%s\n' "${reason_text}" | grep -q '時間切れ' \
  || fail "s2-c2 の落ちた理由に「時間切れ」が無い: ${reason_text}"
printf '%s\n' "${reason_text}" | grep -Eq '(^|[^0-9.])3 ?(秒|s([^a-z]|$)|sec)' \
  || fail "s2-c2 の落ちた理由に上限の 3 秒が無い: ${reason_text}"

# --- 期待 2: elapsed は 20 より小さい -------------------------------------------
[ "${elapsed}" -lt 20 ] || fail "見張りに ${elapsed} 秒かかった（20 秒より小さくない）"

# --- 期待 3: jq は failed ------------------------------------------------------
[ "${st2}" = failed ] || fail "台本の状態の s2-c2 が failed ではない（${st2}）"

echo "通った: s2-c2 は時間切れ（上限 3 秒）で落ち、見張りは ${elapsed} 秒で終わり、状態は failed"
exit 0
