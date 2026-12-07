#!/usr/bin/env bash
# daihon-check: first-verify/s2-c1
# def-hash: sha256:a21475288400ceaf637d69c3f52be52720715ad30d988fec48db5ce5be0d21e5
# 強いモデル（claude）があるとき、スクリプトのない s2-c2 を強いモデルが確かめて passed になり、
# model_calls が 1 以上で、daihon/state/scripts/session-start/s2-c2.sh ができることを確かめる。
# 本物のモデルは呼ばない: PATH の先頭に決め打ちの偽の claude（手順を踏んで下書きを書き、
# 結果の 2 行を答える）を置く。Kantoku が強いモデルを呼び、下書きを走らせて記録する流れを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
src="${HOME}/Gekidan/Daihon/examples/v2"
sp="${HOME}/Gekidan/Daihon/examples/sample-project"

if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v jq >/dev/null 2>&1; then echo "jq が見つからない"; exit 77; fi
if [ ! -d "${src}" ] || [ ! -d "${sp}" ]; then echo "試験台（Daihon/examples）が見つからない"; exit 77; fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-first"
fake="${d}/fake-bin"
mkdir -p "${fake}"

# 偽の claude: 最後の引数（頼みの文）から下書きの場所と見出しの 2 行を読み、
# s2-c2 を確かめる再実行用スクリプトを書いて、手順を踏んだ結果を答える。
cat > "${fake}/claude" <<'FAKE'
#!/usr/bin/env bash
set -u
for a in "$@"; do prompt="${a}"; done
draft="$(printf '%s\n' "${prompt}" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)"
header="$(printf '%s\n' "${prompt}" | grep -E '^# (daihon-check|def-hash): ' | head -n 2)"
if [ -z "${draft}" ] || [ -z "${header}" ]; then
  echo "KANTOKU_VERIFY_RESULT: cannot"
  echo "KANTOKU_VERIFY_SUMMARY: 頼みの文から下書きの場所を読めなかった"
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

# 前のステップ（s1-c1）の準備: 見本を写し、s2-c2 を足して commit する。
cp -R "${src}" "${w}" || { echo "NG: 見本の写しに失敗した"; exit 1; }
cd "${w}" || exit 1
printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha と sample-cli init beta を実行し、sample-cli list を実行する → alpha と beta が 1 行ずつ出る' >> daihon/scenarios/session-start.md
git init -q && git add -A \
  && git -c user.name=test -c user.email=test@example.invalid commit -qm base \
  || { echo "NG: 試験台の git 準備に失敗した"; exit 1; }

# このチェックの操作（claude は PATH の先頭の偽物が呼ばれる）。
out="$(KANTOKU_STRONG_MODEL=claude PATH="${sp}:${fake}:${PATH}" kantoku watch --root . --once --scenario session-start --force --json 2>"${d}/err")"
code=$?
json="$(printf '%s\n' "${out}" | grep '^{' | tail -n 1)"
if [ -z "${json}" ]; then
  echo "NG: kantoku watch の JSON 出力がない（終了コード ${code}）: $(tail -n 3 "${d}/err" | tr '\n' ' ')"
  exit 1
fi

res="$(printf '%s' "${json}" | jq -r '[.checks[]? | select(.scenario=="session-start" and .check=="s2-c2") | .result] | first // ""')"
if [ "${res}" != "passed" ]; then
  summ="$(printf '%s' "${json}" | jq -r '[.checks[]? | select(.scenario=="session-start" and .check=="s2-c2") | .summary] | first // ""')"
  echo "NG: s2-c2 の結果が passed でない（${res}: ${summ}）"
  exit 1
fi

mc="$(printf '%s' "${json}" | jq -r '.model_calls // .report.verify.model_calls // "missing"')"
case "${mc}" in
  ''|*[!0-9]*) echo "NG: model_calls が数でない（${mc}）"; exit 1 ;;
esac
if [ "${mc}" -lt 1 ]; then
  echo "NG: model_calls が 1 以上でない（${mc}）"
  exit 1
fi

if [ ! -f daihon/state/scripts/session-start/s2-c2.sh ]; then
  echo "NG: daihon/state/scripts/session-start/s2-c2.sh ができていない"
  exit 1
fi

echo "s2-c2: passed、model_calls=${mc}、daihon/state/scripts/session-start/s2-c2.sh あり"
exit 0
