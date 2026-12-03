#!/usr/bin/env bash
# daihon-check: script-lint/s7-c1
# def-hash: sha256:8b0ede7ae39856a9edebcc93ef9b0483b5de5e331eadebdbcadaee0b8f8b3b7f
# s5-c2 と同じ準備（try-lint16、時間の上限の設定は足さない）で、偽の強いモデルを FAKE_MODE=marked で使って見張る。
# marked の本文は、Kantoku の README に書かれた本物のモデルの印と、marked/<id>-<n> を mkdir する本文
# （続けて 2 回走らせると 2 回目は落ちる）。印があれば 1 回だけ走らせるので、s2-c2 は passed、
# プロンプトは 1 つ、marked/ には s2-c2-1 があり s2-c2-2 は無い。ほかのチェックの名前は数えないが、
# -2 で終わる名前は 1 つも無い。
# 試験台は定義どおり（リポジトリのルート）/.tmp/try-lint16。偽の強いモデル（s5-c2 と同じ形）と
# runs-prompts・marked・見張りの出力は毎回新しい一時ディレクトリに置き、終わりに試験台ごと消す。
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

work="${root}/.tmp/try-lint16"
d="$(mktemp -d "${TMPDIR:-/tmp}/s7-c1.XXXXXX")"
trap 'rm -rf "${d}" "${work}"' EXIT

fail() { echo "落ちた: $*" >&2; exit 1; }

# --- README から、本物のモデルを呼ぶスクリプトの印を読む ---------------------
mark_line="$(grep -iE 'real model|本物のモデル' "${readme}" | grep -E 'mark|印' | head -n 1 || true)"
[ -n "${mark_line}" ] || fail "Kantoku の README に、本物のモデルを呼ぶスクリプトの印の説明が無い"
mark="$(printf '%s\n' "${mark_line}" | grep -oE '`#[^`]+`' | head -n 1 | tr -d '`' || true)"
[ -n "${mark}" ] || fail "Kantoku の README から、本物のモデルを呼ぶスクリプトの印の書き方が読み取れない: ${mark_line}"
echo "README の印: ${mark}"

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

# --- 操作: FAKE_MODE=marked で見張る ----------------------------------------
(
  cd "${work}" &&
  FAKE_MODE=marked FAKE_MARK="${mark}" \
  KANTOKU_STRONG_MODEL="cmd:sh ${d}/fake-runs.sh" \
  PATH="${root}/Daihon/examples/sample-project:${PATH}" \
  kantoku watch --root . --once --scenario session-start --force --json \
    > "${d}/out.json" 2> "${d}/err.txt"
)
echo "kantoku watch の終了コード: $?（確かめるのは下の期待だけ）"

marked_ls="$(ls "${d}/marked")"
echo "ls marked: ${marked_ls}"

# --- 期待 1: s2-c2 が passed ------------------------------------------------
j="$(jq -c '[.. | objects | select(.check? == "s2-c2" and .scenario? == "session-start")]' "${d}/out.json" 2>/dev/null)" \
  || fail "見張りの出力が JSON として読めない: $(tail -n 3 "${d}/err.txt")"
[ "$(printf '%s' "${j}" | jq '[.[] | select(.result == "passed")] | length')" -ge 1 ] \
  || fail "s2-c2 が passed になっていない: ${j} / $(tail -n 3 "${d}/err.txt")"

# --- 期待 2: チェック s2-c2: を含むプロンプトはちょうど 1 つ ----------------------
np=0
if [ -d "${d}/runs-prompts" ]; then
  np="$(grep -l '^チェック s2-c2:' "${d}/runs-prompts"/* 2>/dev/null | wc -l | tr -d ' ')"
fi
[ "${np}" = 1 ] || fail "チェック s2-c2: を含むプロンプトがちょうど 1 つではない（${np} 個）"

# --- 期待 4: 置かれた s2-c2.sh に README の印がある -----------------------------
script="${work}/daihon/state/scripts/session-start/s2-c2.sh"
[ -f "${script}" ] || fail "daihon/state/scripts/session-start/s2-c2.sh が無い"
grep -qF -- "${mark}" "${script}" \
  || fail "s2-c2.sh に README の印（${mark}）が無い"

# --- 期待 3: ls marked に s2-c2-1 があり、s2-c2-2 は無く、-2 で終わる名前は 1 つも無い ---
marked_one_line="$(printf '%s\n' "${marked_ls}" | tr '\n' ' ' | sed 's/ *$//')"
printf '%s\n' "${marked_ls}" | grep -qx 's2-c2-1' \
  || fail "ls marked に s2-c2-1 が無い（${marked_one_line}）"
if printf '%s\n' "${marked_ls}" | grep -qx 's2-c2-2'; then
  fail "ls marked に s2-c2-2 がある（印のある s2-c2 のスクリプトが 2 回走った）: ${marked_one_line}"
fi
twos="$(printf '%s\n' "${marked_ls}" | grep -E -- '-2$' | tr '\n' ' ' | sed 's/ *$//' || true)"
[ -z "${twos}" ] \
  || fail "ls marked に -2 で終わる名前がある（印のあるスクリプトが 2 回走った）: ${twos}"

echo "通った: s2-c2 は passed、プロンプトは 1 つ、marked に s2-c2-1 があり -2 で終わる名前は無い（${marked_one_line}）、s2-c2.sh に印（${mark}）がある"
exit 0
