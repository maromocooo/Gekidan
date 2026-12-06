#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s1-c4
# def-hash: sha256:65eb52a186b93d96edd7fa0d4b6e981c72affb27879b0c0b333c7268e7685437
# 2 回目の「台本」の報告に食い違うチェックが書かれていない（FAKE_CHECK=none）ときは同じ食い違いとしてオーナーの判断待ちになり、
# --scenario なしの --dry-run が session-handoff を選ばず、理由としてオーナーの判断待ちを出すことを確かめる
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/fsor-s1c4.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

T="${d}/tools"
W="${d}/try"
mkdir -p "${T}"

# 偽の開発役（s1-c1 と同じ）: 呼ばれるたびに calls に 1 行足し、製品は変えず、原因が台本の報告を出す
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

# 1 回目の修正ループを止める（食い違うチェックは既定の s2-c1）
PATH="${SP}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out1.txt" 2>&1
id="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${id}" ] || [ "$(printf '%s\n' "${id}" | wc -l | tr -d ' ')" != "1" ]; then
  echo "NG: 1 回目の修正ループで session-handoff の詰まりの発見が 1 件置かれない（${id}）"
  exit 1
fi
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md

# FAKE_CHECK=none で（原因の行に食い違うチェックを書かずに）、--scenario なしで 2 回目を回す
FAKE_CHECK=none PATH="${SP}:${PATH}" kantoku fix --root . --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out2.txt" 2>&1
out2="$(cat "${d}/out2.txt")"

fail=0
ng() { echo "NG: $1"; fail=1; }

printf '%s\n' "${out2}" | grep -q '台本の側' || ng "2 回目の kantoku fix に、また台本の側と報告されたことが出ない"
printf '%s\n' "${out2}" | grep -q '止め' || ng "2 回目の kantoku fix に、止めたことが出ない"
printf '%s\n' "${out2}" | grep -q 'オーナーの判断' || ng "2 回目の kantoku fix に、オーナーの判断が要ることが出ない"

# このチェックの操作
KANTOKU_WORKER=none kantoku fix --root . --dry-run > "${d}/out3.txt" 2>&1
out3="$(cat "${d}/out3.txt")"

if printf '%s\n' "${out3}" | grep -E 'session-handoff' | grep -Eq '選んだ|選びました|を選ぶ|起票'; then
  ng "kantoku fix --dry-run が session-handoff を選んだ: $(printf '%s\n' "${out3}" | grep -E 'session-handoff' | grep -E '選んだ|選びました|を選ぶ|起票' | head -n 1 | cut -c1-200)"
fi
printf '%s\n' "${out3}" | grep -E 'session-handoff' | grep -Eq '選びませんでした|選ばなかった|選ばない' || ng "kantoku fix --dry-run に、session-handoff を選ばなかったことが出ない"
printf '%s\n' "${out3}" | grep -q 'オーナーの判断' || ng "kantoku fix --dry-run に、選ばなかった理由としてオーナーの判断待ちであることが出ない"

[ "${fail}" = "0" ] || exit 1
echo "OK: 食い違うチェックの無い「台本」の報告はオーナーの判断待ちになり、--dry-run は session-handoff を選ばない"
exit 0
