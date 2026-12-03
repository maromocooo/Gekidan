#!/usr/bin/env bash
# daihon-check: script-lint/s5-c2
# def-hash: sha256:83c4ed45945b23828bc67e19c018a2f9f27433ff21b2dfcb61ba3411b0f41cd3
# 置く前の時間の上限を 2 秒にして、1 回目に sleep 4 のスクリプトを書く偽の強いモデルで見張り、
# 時間が上限を超えたスクリプトは置かれずに書き直させられるかを確かめる。
# 試験の場所は定義どおり（リポジトリのルート）/.tmp/try-lint10 と /.tmp/try-lint-tools。
# s5-c3 から s7-c1 が fake-runs.sh を使うので、偽物は消さない。見張りの出力だけ一時ディレクトリに置いて消す。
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

tools="${root}/.tmp/try-lint-tools"
work="${root}/.tmp/try-lint10"
out_dir="$(mktemp -d "${TMPDIR:-/tmp}/s5-c2.XXXXXX")"
trap 'rm -rf "${out_dir}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- 偽の強いモデル ---------------------------------------------------------
mkdir -p "${tools}"
cat > "${tools}/fake-runs.sh" <<'FAKE'
#!/bin/sh
# 偽の強いモデル（試験用）。標準入力のプロンプトを runs-prompts/ に通し番号で残し、
# 同じチェックについて何回目か（n）で、下書きに書く本文を FAKE_MODE に応じて変える。
# good: 毎回新しい一時フォルダを使う。slow: 1 回目は sleep 4、2 回目からは good。
# bg: 裏で sleep 120 を動かしたまま終わる（pid を bg.pids に足す）。
# marked: 本物のモデルを呼ぶスクリプトの印（FAKE_MARK に README の印の行を入れて渡す）と、
#         marked/<id>-<n> を mkdir する本文（続けて 2 回走らせると 2 回目は落ちる）。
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
  bg) body="set -euo pipefail; sleep 120 & echo \"\$!\" >> ${tools_dir}/bg.pids; echo ok" ;;
  marked) body="set -euo pipefail; mkdir ${tools_dir}/marked/${check}-${count}; echo ok" ;;
  *) body="${good_body}" ;;
esac
mkdir -p "$(dirname -- "${draft}")"
{
  echo '#!/usr/bin/env bash'
  grep -m1 '^# daihon-check: ' "${pfile}"
  grep -m1 '^# def-hash: ' "${pfile}"
  if [ "${mode}" = marked ] && [ -n "${FAKE_MARK:-}" ]; then printf '%s\n' "${FAKE_MARK}"; fi
  printf '%s\n' "${body}"
} > "${draft}"
echo "KANTOKU_VERIFY_RESULT: passed"
echo "KANTOKU_VERIFY_CAUSE: script"
echo "KANTOKU_VERIFY_SUMMARY: 偽物: ${check} の ${count} 回目"
FAKE

# --- README から、置く前の時間の上限の設定のしかたを読む ---------------------
# 時間の上限の話をしていて、置く前（2 回走らせる）の話をしている行を拾う
timeout_re='timeout|time limit|time-limit|時間の上限|時間切れ'
pre_re='before (it is |they are |a script is |the script is )?(plac|replac|kept|stor)|twice|two runs|置く前|2 回走らせ|続けて 2 回'
pre_lines="$(grep -iE "${timeout_re}" "${readme}" | grep -iE "${pre_re}" || true)"
[ -n "${pre_lines}" ] || fail "Kantoku の README に、置く前の時間の上限の設定のしかたが書かれていない"

env_name=""
cfg_file=""
cfg_body=""
# (1) 環境変数（KANTOKU_ で始まる名前）で設定する書き方
env_name="$(printf '%s\n' "${pre_lines}" | grep -oE 'KANTOKU_[A-Z0-9_]+' | grep -iE 'time|secs|limit' | head -n 1 || true)"
if [ -z "${env_name}" ]; then
  # (2) 設定ファイル（.kantoku/ の下の json か toml）に、例の 60 を書く書き方。例の 60 を 2 にして置く
  cfg_file="$(printf '%s\n' "${pre_lines}" | grep -oE '\.kantoku/[A-Za-z0-9_./-]+\.(json|toml)' | head -n 1 || true)"
  cfg_body="$(printf '%s\n' "${pre_lines}" | grep -oE '`[^`]*60[^`]*`' | tr -d '`' | grep -E '[{=:]' | head -n 1 || true)"
  if [ -z "${cfg_file}" ] || [ -z "${cfg_body}" ]; then
    fail "Kantoku の README から、置く前の時間の上限の設定のしかた（環境変数か設定ファイル）が読み取れない: ${pre_lines}"
  fi
  cfg_body="$(printf '%s\n' "${cfg_body}" | sed -E 's/(^|[^0-9])60([^0-9]|$)/\12\2/')"
fi

# --- 試験台を作って見張る ---------------------------------------------------
rm -rf "${work}" "${tools}/runs-prompts" || fail "前回の試験台を消せない"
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

(
  cd "${work}" &&
  if [ -n "${env_name}" ]; then export "${env_name}=2"; fi &&
  FAKE_MODE=slow \
  KANTOKU_STRONG_MODEL="cmd:sh ${tools}/fake-runs.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${out_dir}/out.json" 2> "${out_dir}/err.txt"
)
echo "kantoku watch の終了コード: $?（確かめるのは下の期待だけ）"

script="${work}/daihon/state/scripts/session-start/s2-c2.sh"

# --- 期待 1: s2-c2 が passed ------------------------------------------------
s2c2_json="$(jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${out_dir}/out.json" 2>/dev/null)" \
  || fail "見張りの出力が JSON として読めない"
[ "$(printf '%s' "${s2c2_json}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "s2-c2 が passed になっていない: ${s2c2_json}"

# --- 期待 2: チェック s2-c2: を含むプロンプトが 2 つ ---------------------------
prompts=()
if [ -d "${tools}/runs-prompts" ]; then
  while IFS= read -r f; do
    [ -n "${f}" ] && prompts+=("${f}")
  done < <(grep -l '^チェック s2-c2:' "${tools}/runs-prompts"/* 2>/dev/null | sort)
fi
[ "${#prompts[@]}" -eq 2 ] || fail "チェック s2-c2: を含むプロンプトが 2 つではない（${#prompts[@]} 個）"
p1="${prompts[0]}"
p2="${prompts[1]}"

# 裏で動かしたものは終わりまでに全部止めて、出力の口を握らせない、という決まり
has_bg_rule() { grep -E '裏で動かし|裏に' "$1" | grep -E '止め' >/dev/null && grep -q '出力の口' "$1"; }
# 時間切れの見張り番（sleep して kill する形）を中に書かない、という決まり
has_watchdog_rule() { grep -E '見張り番' "$1" | grep -E 'sleep|kill|書かない' >/dev/null; }

# --- 期待 3: 1 つ目に、裏で動かしたもの・見張り番・本物のモデルの印の決まり ------
has_bg_rule "${p1}" || fail "1 つ目のプロンプトに、裏で動かしたものは終わりまでに全部止めて出力の口を握らせない、という決まりが無い"
has_watchdog_rule "${p1}" || fail "1 つ目のプロンプトに、時間切れの見張り番（sleep して kill する形）を中に書かない、という決まりが無い"
grep -E '本物のモデル' "${p1}" | grep -q '印' \
  || fail "1 つ目のプロンプトに、本物のモデルを呼ぶスクリプトにだけ印を付ける、という決まりが無い"

# --- 期待 4: 2 つ目に、かかった時間が上限の 2 秒を超えたこと（秒数と上限）と、裏・見張り番の決まり
grep -q '上限' "${p2}" || fail "2 つ目のプロンプトに、時間が上限を超えたことが無い"
grep -Eq '(^|[^0-9.])2(\.0+)? ?(秒|s([^a-z]|$)|sec)' "${p2}" || fail "2 つ目のプロンプトに、上限の 2 秒が無い"
grep -Eq '(^|[^0-9.])([3-9]|[1-9][0-9]+)(\.[0-9]+)? ?(秒|s([^a-z]|$)|sec)' "${p2}" \
  || fail "2 つ目のプロンプトに、かかった秒数（上限の 2 秒を超えた数）が無い"
has_bg_rule "${p2}" || fail "2 つ目のプロンプトに、裏で動かしたものの決まりが無い"
has_watchdog_rule "${p2}" || fail "2 つ目のプロンプトに、見張り番の決まりが無い"

# --- 期待 5: 見張りの出力の s2-c2 に、時間が上限を超えたので書き直させたことが出る
said_rewrite=no
if grep 's2-c2' "${out_dir}/err.txt" | grep '書き直' | grep -Eq '上限|時間'; then
  said_rewrite=yes
elif printf '%s' "${s2c2_json}" | grep '書き直' | grep -Eq '上限|時間'; then
  said_rewrite=yes
fi
[ "${said_rewrite}" = yes ] || fail "見張りの出力の s2-c2 に、時間が上限を超えたので書き直させたことが出ていない"

# --- 期待 6: 置かれたスクリプトに sleep 4 は無い -----------------------------
[ -f "${script}" ] || fail "daihon/state/scripts/session-start/s2-c2.sh が無い"
if grep -qF -- 'sleep 4' "${script}"; then
  fail "s2-c2.sh に sleep 4 が残っている"
fi

echo "通った: s2-c2 は時間が上限の 2 秒を超えたあと書き直されて passed、置かれたスクリプトに sleep 4 は無い"
exit 0
