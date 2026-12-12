#!/usr/bin/env bash
# daihon-check: first-verify/s2-c3
# def-hash: sha256:f04d7747d7a99f0ac2b8aea1bfe832ab6431516c25ce303fc3e7a1c2794f176d
# 強いモデル（偽の claude）が初回を確かめて s2-c2.sh を残したあと、--no-model の見張りで
# s2-c2 がスクリプトの再実行で passed になり、model_calls が 0 であることを確かめる。
# 本物のモデルは呼ばない: PATH の先頭に決め打ちの偽の claude を置く。偽物は頼みを標準入力から読み（引数からは読まない）、
# s2-c2 の下書きを書いて結果の 2 行を答える。前のステップ（s1-c1・s2-c1）の準備は、毎回新しい一時フォルダでやり直す。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
src="${HOME}/Gekidan/Daihon/examples/v2"
sp="${HOME}/Gekidan/Daihon/examples/sample-project"

if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v daihon >/dev/null 2>&1; then echo "daihon が見つからない"; exit 77; fi
if ! command -v jq >/dev/null 2>&1; then echo "jq が見つからない"; exit 77; fi
if [ ! -d "${src}" ] || [ ! -d "${sp}" ]; then echo "試験台（Daihon/examples）が見つからない"; exit 77; fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-first"
F="${d}/fake-bin"
mkdir -p "${F}"

# 偽の claude: 頼みの全文を標準入力から読み（引数からは読まない）、下書きの場所と見出しの 2 行を取り出す。
# session-start/s2-c2 のときだけ再実行用スクリプトを書いて passed と答え、ほかは cannot と答える。
cat > "${F}/claude" <<'FAKE'
#!/usr/bin/env bash
set -u
prompt="$(cat)"
draft="$(printf '%s\n' "${prompt}" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)"
header="$(printf '%s\n' "${prompt}" | grep -E '^# (daihon-check|def-hash): ' | head -n 2)"
if [ -z "${draft}" ] || ! printf '%s\n' "${header}" | grep -q '^# daihon-check: session-start/s2-c2$'; then
  echo "KANTOKU_VERIFY_RESULT: cannot"
  echo "KANTOKU_VERIFY_SUMMARY: 偽の claude は s2-c2 だけを扱う"
  exit 0
fi
mkdir -p "$(dirname "${draft}")"
{
  echo '#!/usr/bin/env bash'
  printf '%s\n' "${header}"
  cat <<'BODY'
set -u
command -v sample-cli >/dev/null 2>&1 || exit 77
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
export SAMPLE_CLI_HOME="${work}/state"
sample-cli init alpha >/dev/null || { echo "NG: init alpha が失敗した"; exit 1; }
sample-cli init beta >/dev/null || { echo "NG: init beta が失敗した"; exit 1; }
out="$(sample-cli list)" || { echo "NG: list が失敗した"; exit 1; }
[ "$(printf '%s\n' "${out}" | grep -cx 'alpha')" = "1" ] || { echo "NG: list に alpha が 1 行で出ない"; exit 1; }
[ "$(printf '%s\n' "${out}" | grep -cx 'beta')" = "1" ] || { echo "NG: list に beta が 1 行で出ない"; exit 1; }
exit 0
BODY
} > "${draft}"
echo "KANTOKU_VERIFY_RESULT: passed"
echo "KANTOKU_VERIFY_SUMMARY: list に alpha と beta が 1 行ずつ出た"
FAKE
chmod +x "${F}/claude"

# 前のステップの準備（s1-c1）: 見本を写し、s2-c2 を足して commit する。
cp -R "${src}" "${w}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${w}" || exit 1
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha と sample-cli init beta を実行し、sample-cli list を実行する → alpha と beta が 1 行ずつ出る' >> daihon/scenarios/session-start.md
git init -q && git add -A \
  && git -c user.name=test -c user.email=test@example.invalid commit -qm base \
  || { echo "NG: 試験台の git 準備に失敗した"; exit 1; }

# 前のステップ（s2-c1）: 強いモデル（偽の claude）に初回を確かめさせる。
KANTOKU_STRONG_MODEL=claude PATH="${F}:${sp}:${PATH}" kantoku watch --root . --once --scenario session-start --force --json >"${d}/watch.out" 2>"${d}/watch.err"
if [ ! -f daihon/state/scripts/session-start/s2-c2.sh ]; then
  echo "NG: 前の手順（強いモデルの見張り）のあとに daihon/state/scripts/session-start/s2-c2.sh ができていない: $(tail -n 3 "${d}/watch.err" | tr '\n' ' ')"
  exit 1
fi

# このチェックの操作（偽の claude は PATH に入れない）。
out="$(PATH="${sp}:${PATH}" kantoku watch --root . --once --scenario session-start --force --no-model --json 2>"${d}/w2.err")"
code=$?
json="$(printf '%s\n' "${out}" | grep '^{' | tail -n 1)"
if [ -z "${json}" ]; then
  echo "NG: kantoku watch --no-model の JSON 出力がない（終了コード ${code}）: $(tail -n 3 "${d}/w2.err" | tr '\n' ' ')"
  exit 1
fi

row="$(printf '%s' "${json}" | jq -c '[.checks[]? | select(.scenario=="session-start" and .check=="s2-c2")] | first // empty')"
if [ -z "${row}" ]; then
  echo "NG: --no-model の見張りの結果に session-start の s2-c2 がない"
  exit 1
fi
res="$(printf '%s' "${row}" | jq -r '.result // ""')"
via="$(printf '%s' "${row}" | jq -r '.via // ""')"
mc="$(printf '%s' "${json}" | jq -r 'if .model_calls == null then "missing" else (.model_calls | tostring) end')"

fail=0
if [ "${res}" != "passed" ]; then
  echo "NG: s2-c2 の結果が passed でない（result: ${res}、via: ${via}）"
  fail=1
fi
if [ "${via}" != "script" ]; then
  echo "NG: s2-c2 がスクリプトの再実行で確かめられていない（via: ${via}）"
  fail=1
fi
if [ "${mc}" != "0" ]; then
  echo "NG: model_calls が 0 でない（${mc}）"
  fail=1
fi

if [ "${fail}" -eq 0 ]; then
  echo "s2-c2: ${res}（via: ${via}）、model_calls=${mc}"
fi
exit "${fail}"
