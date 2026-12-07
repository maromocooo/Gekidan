#!/usr/bin/env bash
# daihon-check: first-verify/s2-c2
# def-hash: sha256:91379b2df9a31489ebe668902d222af2388124aa334eb0c7760e5d2c49f176cb
# 強いモデル（claude）が初回を確かめたあと、daihon status --json の session-start/s2-c2 の記録が
# by: model（actor に claude）で、根拠に daihon/state/scripts/session-start/s2-c2.sh と終了コード 0 があるかを確かめる。
# 本物のモデルは呼ばない: PATH の先頭に決め打ちの偽の claude（s2-c2 の下書きを書き、結果の 2 行を答える）を置く。
# 前のステップ（s1-c1・s2-c1）の準備は、毎回新しい一時フォルダでやり直す。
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
fake="${d}/fake-bin"
mkdir -p "${fake}"

# 偽の claude: 最後の引数（頼みの文）から下書きの場所と見出しの 2 行を読む。
# session-start/s2-c2 のときだけ再実行用スクリプトを書いて passed と答え、ほかは cannot と答える。
cat > "${fake}/claude" <<'FAKE'
#!/usr/bin/env bash
set -u
prompt=""
for a in "$@"; do prompt="${a}"; done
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
chmod +x "${fake}/claude"

# 前のステップの準備（s1-c1）: 見本を写し、s2-c2 を足して commit する。
cp -R "${src}" "${w}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${w}" || exit 1
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha と sample-cli init beta を実行し、sample-cli list を実行する → alpha と beta が 1 行ずつ出る' >> daihon/scenarios/session-start.md
git init -q && git add -A \
  && git -c user.name=test -c user.email=test@example.invalid commit -qm base \
  || { echo "NG: 試験台の git 準備に失敗した"; exit 1; }

# 前のステップ（s2-c1）: 強いモデル（偽の claude）に初回を確かめさせる。
KANTOKU_STRONG_MODEL=claude PATH="${sp}:${fake}:${PATH}" kantoku watch --root . --once --scenario session-start --force --json >"${d}/watch.out" 2>"${d}/watch.err"
if [ ! -f daihon/state/scripts/session-start/s2-c2.sh ]; then
  echo "NG: 前の手順（強いモデルの見張り）のあとに daihon/state/scripts/session-start/s2-c2.sh ができていない: $(tail -n 3 "${d}/watch.err" | tr '\n' ' ')"
  exit 1
fi

# このチェックの操作。
status="$(daihon status --json 2>"${d}/status.err")"
code=$?
if [ "${code}" -ne 0 ] || [ -z "${status}" ]; then
  echo "NG: daihon status --json が失敗した（終了コード ${code}）: $(head -n 1 "${d}/status.err")"
  exit 1
fi

rec="$(printf '%s' "${status}" | jq -c '[.scenarios[]? | select(.id=="session-start") | .steps[]?.checks[]? | select(.id=="s2-c2") | .record] | first // empty' 2>/dev/null)"
if [ -z "${rec}" ] || [ "${rec}" = "null" ]; then
  echo "NG: daihon status --json に session-start の s2-c2 の記録がない"
  exit 1
fi

by="$(printf '%s' "${rec}" | jq -r '.by // ""')"
actor="$(printf '%s' "${rec}" | jq -r '.actor // ""')"
escript="$(printf '%s' "${rec}" | jq -r '.evidence.script // ""')"
ecode="$(printf '%s' "${rec}" | jq -r 'if .evidence.exit_code == null then "" else (.evidence.exit_code | tostring) end')"

fail=0
if [ "${by}" != "model" ]; then
  echo "NG: s2-c2 の記録の by が model でない（by: ${by}、actor: ${actor}）"
  fail=1
fi
case "${actor}" in
  *claude*) ;;
  *) echo "NG: s2-c2 の記録の actor に claude がない（actor: ${actor}）"; fail=1 ;;
esac
case "${escript}" in
  *daihon/state/scripts/session-start/s2-c2.sh*) ;;
  *) echo "NG: s2-c2 の記録の根拠に daihon/state/scripts/session-start/s2-c2.sh がない（script: ${escript}）"; fail=1 ;;
esac
if [ "${ecode}" != "0" ]; then
  echo "NG: s2-c2 の記録の根拠の終了コードが 0 でない（exit_code: ${ecode}）"
  fail=1
fi

if [ "${fail}" -eq 0 ]; then
  echo "s2-c2 の記録: by=${by}、actor=${actor}、script=${escript}、exit_code=${ecode}"
fi
exit "${fail}"
