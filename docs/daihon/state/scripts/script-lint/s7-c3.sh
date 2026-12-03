#!/usr/bin/env bash
# daihon-check: script-lint/s7-c3
# def-hash: sha256:9386597f183c2efd1e22533265e213222bd2bff0546ac960b1d23cf2a49bd6ce
# s5-c2 と同じ準備（try-lint19、時間の上限の設定は足さない）で、偽の強いモデルを FAKE_MODE=marked で使い、
# --json を付けて 1 回見張り、出力を marked.json に残す。続けて Kantoku の README から、印の付いた
# スクリプトの数を出す --json の項目の名前を読み、jq でその項目を取り出して、
# grep -l '<印>' daihon/state/scripts/session-start/*.sh | wc -l の数と同じ（1 以上）かを確かめる。
# 試験台は定義どおり（リポジトリのルート）/.tmp/try-lint19。偽の強いモデル・runs-prompts・marked・
# marked.json は毎回新しい一時ディレクトリに置き、終わりに試験台ごと消す。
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

# 外から渡された時間の上限の設定に左右されないようにする（定義は「上限の設定は足さずに」）
unset KANTOKU_SCRIPT_TIMEOUT_SECS KANTOKU_PRE_PLACE_TIMEOUT_SECS

work="${root}/.tmp/try-lint19"
d="$(mktemp -d "${TMPDIR:-/tmp}/s7-c3.XXXXXX")"
trap 'rm -rf "${d}" "${work}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- README から、本物のモデルを呼ぶスクリプトの印と、--json の項目の名前を読む ----------
mark_line="$(grep -iE 'real model|本物のモデル' "${readme}" | grep -E 'mark|印' | head -n 1 || true)"
[ -n "${mark_line}" ] || fail "Kantoku の README に、本物のモデルを呼ぶスクリプトの印の説明が無い"
mark="$(printf '%s\n' "${mark_line}" | grep -oE '`#[^`]+`' | head -n 1 | tr -d '`' || true)"
[ -n "${mark}" ] || fail "Kantoku の README から、本物のモデルを呼ぶスクリプトの印の書き方が読み取れない: ${mark_line}"
echo "README の印: ${mark}"

# 印の数に触れ、かつ --json に触れている行から、`--json` の直前に書かれた項目の名前を読む
key_line="$(grep -iE 'real model|本物のモデル|real-model' "${readme}" | grep -E 'mark|印' | grep -F -- '--json' | head -n 1 || true)"
[ -n "${key_line}" ] || fail "Kantoku の README に、印の付いたスクリプトの数を出す --json の項目の説明が無い"
key="$(printf '%s\n' "${key_line}" | grep -oE '`[A-Za-z_][A-Za-z0-9_]*`[^`]*`--json`' | head -n 1 | sed -E 's/^`([A-Za-z0-9_]+)`.*/\1/' || true)"
[ -n "${key}" ] || fail "Kantoku の README から、--json の項目の名前が読み取れない: ${key_line}"
echo "README の --json の項目: ${key}"

mkdir "${d}/marked" || fail "marked を作れない"
# marked の絶対パスは、見張りから受け継ぐ環境変数 MARKED_DIR で渡す（Kantoku は、ホームや一時フォルダの
# 絶対パスをそのまま書いたスクリプトを置かないため。走るときには同じ絶対パスに mkdir する）
export MARKED_DIR="${d}/marked"

# --- 偽の強いモデル（s5-c2 の fake-runs.sh の marked と同じ形。置き場は一時ディレクトリ） ---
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
body="set -euo pipefail; mkdir \"\${MARKED_DIR}/${check}-${cnt}\"; echo ok"
mkdir -p "$(dirname -- "${draft}")"
{
  echo '#!/usr/bin/env bash'
  grep -m1 '^# daihon-check: ' "${pfile}"
  grep -m1 '^# def-hash: ' "${pfile}"
  if [ -n "${FAKE_MARK:-}" ]; then printf '%s\n' "${FAKE_MARK}"; fi
  printf '%s\n' "${body}"
} > "${draft}"
echo "KANTOKU_VERIFY_RESULT: passed"
echo "KANTOKU_VERIFY_CAUSE: script"
echo "KANTOKU_VERIFY_SUMMARY: 偽物: ${check} の ${cnt} 回目"
FAKE

# --- 試験台を作る（s5-c2 と同じ準備。時間の上限の設定は足さない） -------------------
rm -rf "${work}" || fail "前回の試験台を消せない"
cp -R "${root}/Daihon/examples/v2" "${work}" || fail "見本を写せない"
(
  cd "${work}" &&
  printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md &&
  git init -q && git add -A &&
  git -c user.name=kantoku-test -c user.email=kantoku-test@example.invalid commit -qm base
) || fail "試験台を作れない"

# --- 操作: FAKE_MODE=marked で、--json を付けて見張り、出力を marked.json に残す ------------
(
  cd "${work}" &&
  FAKE_MODE=marked FAKE_MARK="${mark}" \
  KANTOKU_STRONG_MODEL="cmd:sh ${d}/fake-runs.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${d}/marked.json" 2> "${d}/err.txt"
)
echo "kantoku watch の終了コード: $?（確かめるのは下の期待だけ）"

# --- jq で項目を取り出す（JSON のどの深さにあっても、最初に見つかったもの） ------------
jq -e . "${d}/marked.json" >/dev/null 2>&1 || {
  tail -n 15 "${d}/err.txt" >&2
  fail "--json の出力が JSON として読めない"
}
val="$(jq -r --arg k "${key}" '[.. | objects | select(has($k)) | .[$k]] | if length == 0 then "なし" else (.[0] | tostring) end' "${d}/marked.json")"
echo "jq が取り出した ${key}: ${val}"
[ "${val}" != "なし" ] || fail "--json の出力に項目 ${key} が無い"
printf '%s\n' "${val}" | grep -qxE '[0-9]+' || fail "--json の項目 ${key} が数ではない: ${val}"

# --- grep で数える -----------------------------------------------------------
cnt="$(cd "${work}" && grep -l -- "${mark}" daihon/state/scripts/session-start/*.sh 2>/dev/null | wc -l | tr -d ' ')"
echo "grep で数えた数: ${cnt}"
[ "${cnt}" -ge 1 ] || fail "印の付いた再実行用スクリプトが 1 つも無い（grep の数 ${cnt}）"

[ "${val}" -eq "${cnt}" ] || fail "jq が取り出した数（${val}）が grep で数えた数（${cnt}）と違う"

echo "通った: README の --json の項目 ${key} を jq で取り出した数（${val}）が grep の数（${cnt}）と同じ"
exit 0
