#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s1-c3
# def-hash: sha256:fda45aca024c35d710ce768f2db42d9059db8f1cefea5b499245bd1852d2c1e7
# 同じ食い違い（前と同じ s2-c1）の「台本」の報告はオーナーの判断待ちになり、
# --scenario なしの --dry-run が session-handoff を選ばず、理由としてオーナーの判断待ちと新しい発見の id を出すことを確かめる
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/fsor-s1c3.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

T="${d}/tools"
W="${d}/try"
mkdir -p "${T}"

# 偽の開発役（s1-c1 と同じ）: 呼ばれるたびに calls に 1 行足し、製品は変えず、原因が台本で食い違うチェックを書いた報告を出す
cat > "${T}/worker.sh" <<'EOF'
#!/bin/sh
T="$(cd "$(dirname "$0")" && pwd)"
echo call >> "${T}/calls"
c="${FAKE_CHECK:-s2-c1}"
if [ "${c}" = none ]; then
  echo "KANTOKU_SUMMARY: s2-c1 の期待が試験台の sample-cli と食い違う"
  echo "KANTOKU_CAUSE: 台本"
else
  echo "KANTOKU_SUMMARY: ${c} の期待が試験台の sample-cli と食い違う"
  echo "KANTOKU_CAUSE: 台本（食い違うチェック: ${c}）"
fi
EOF

cp -R "${ROOT}/Daihon/examples/v2" "${W}" || { echo "NG: 試験台を写せない"; exit 1; }
cd "${W}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

SP="${ROOT}/Daihon/examples/sample-project"

# 1 回目の修正ループを止める
PATH="${SP}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out1.txt" 2>&1
id="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${id}" ] || [ "$(printf '%s\n' "${id}" | wc -l | tr -d ' ')" != "1" ]; then
  echo "NG: 1 回目の修正ループで session-handoff の詰まりの発見が 1 件置かれない（${id}）"
  exit 1
fi
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md

# FAKE_CHECK を付けずに（前と同じ s2-c1）、--scenario なしで 2 回目を回す
PATH="${SP}:${PATH}" kantoku fix --root . --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out2.txt" 2>&1
out2="$(cat "${d}/out2.txt")"

fail=0
ng() { echo "NG: $1"; fail=1; }

printf '%s\n' "${out2}" | grep -q '台本の側' || ng "2 回目の kantoku fix に、また台本の側と報告されたことが出ない"
printf '%s\n' "${out2}" | grep -q '止め' || ng "2 回目の kantoku fix に、止めたことが出ない"
printf '%s\n' "${out2}" | grep -Eq 'Sakka が台本の側ではないと仕分け|台本の側ではないと仕分け' || ng "2 回目の kantoku fix に、Sakka が台本の側ではないと仕分けたことが出ない"
printf '%s\n' "${out2}" | grep -q 'オーナーの判断' || ng "2 回目の kantoku fix に、オーナーの判断が要ることが出ない"
last="$(printf '%s\n' "${out2}" | grep -v '^[[:space:]]*$' | tail -n 1)"
printf '%s\n' "${last}" | grep -q 'merge しない' || ng "2 回目の kantoku fix の最後の行が「merge しない」でない: ${last}"

newest_id="$(jq -s -r '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | .id // ""' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${newest_id}" ] || [ "${newest_id}" = "${id}" ]; then
  echo "NG: 2 回目の修正ループで新しい詰まりの発見が置かれない"
  exit 1
fi

# このチェックの操作
KANTOKU_WORKER=none kantoku fix --root . --dry-run > "${d}/out3.txt" 2>&1
out3="$(cat "${d}/out3.txt")"

if printf '%s\n' "${out3}" | grep -E 'session-handoff' | grep -Eq '選んだ|選びました|を選ぶ|起票'; then
  ng "kantoku fix --dry-run が session-handoff を選んだ: $(printf '%s\n' "${out3}" | grep -E 'session-handoff' | grep -E '選んだ|選びました|を選ぶ|起票' | head -n 1 | cut -c1-200)"
fi
printf '%s\n' "${out3}" | grep -E 'session-handoff' | grep -Eq '選びませんでした|選ばなかった|選ばない' || ng "kantoku fix --dry-run に、session-handoff を選ばなかったことが出ない"
printf '%s\n' "${out3}" | grep -q 'オーナーの判断' || ng "kantoku fix --dry-run に、選ばなかった理由としてオーナーの判断待ちであることが出ない"
printf '%s\n' "${out3}" | grep -qF "${newest_id}" || ng "kantoku fix --dry-run に、新しい発見の id（${newest_id}）が出ない"

[ "${fail}" = "0" ] || exit 1
echo "OK: 同じ食い違い（s2-c1）はオーナーの判断待ちになり、--dry-run は session-handoff を選ばない（${newest_id}）"
exit 0
