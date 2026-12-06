#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s1-c2
# def-hash: sha256:5f51892c1a416cab46e1e026c4c289b5b3e9f6ab15f1a613d31e498601f231b7
# s1-c1 のあと（違う食い違いで Sakka の仕分け待ち）、--scenario なしの --dry-run が session-handoff を選ばず、
# 理由として Sakka の仕分け待ちと新しいほうの発見の id を出し、オーナーの判断待ちとは出さないことを確かめる
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/fsor-s1c2.XXXXXX")"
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

# s1-c1 の準備: 1 回目を止め、[declined] を足し、FAKE_CHECK=s1-c2 で 2 回目を回す
PATH="${SP}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out1.txt" 2>&1
id="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${id}" ] || [ "$(printf '%s\n' "${id}" | wc -l | tr -d ' ')" != "1" ]; then
  echo "NG: 1 回目の修正ループで session-handoff の詰まりの発見が 1 件置かれない（${id}）"
  exit 1
fi
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md

FAKE_CHECK=s1-c2 PATH="${SP}:${PATH}" kantoku fix --root . --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out2.txt" 2>&1

newest_id="$(jq -s -r '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | .id // ""' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${newest_id}" ] || [ "${newest_id}" = "${id}" ]; then
  echo "NG: 2 回目の修正ループで新しい詰まりの発見が置かれない"
  exit 1
fi

# このチェックの操作
KANTOKU_WORKER=none kantoku fix --root . --dry-run > "${d}/out3.txt" 2>&1
out3="$(cat "${d}/out3.txt")"

fail=0
ng() { echo "NG: $1"; fail=1; }

# session-handoff を選ばない（選んだ・タスクを起票したと出ない）
if printf '%s\n' "${out3}" | grep -E 'session-handoff' | grep -Eq '選んだ|選びました|を選ぶ|起票'; then
  ng "kantoku fix --dry-run が session-handoff を選んだ: $(printf '%s\n' "${out3}" | grep -E 'session-handoff' | grep -E '選んだ|選びました|を選ぶ|起票' | head -n 1 | cut -c1-200)"
fi
# 選ばなかった理由: Sakka の仕分け待ち
printf '%s\n' "${out3}" | grep -Eq 'Sakka の仕分け' || ng "kantoku fix --dry-run に、選ばなかった理由として Sakka の仕分け待ちであることが出ない"
# 新しいほうの発見の id
printf '%s\n' "${out3}" | grep -qF "${newest_id}" || ng "kantoku fix --dry-run に、s1-c1 の新しいほうの発見の id（${newest_id}）が出ない"
# オーナーの判断待ちとは出ない
if printf '%s\n' "${out3}" | grep -q 'オーナーの判断'; then
  ng "kantoku fix --dry-run にオーナーの判断待ちと出る: $(printf '%s\n' "${out3}" | grep 'オーナーの判断' | head -n 1 | cut -c1-200)"
fi

[ "${fail}" = "0" ] || exit 1
echo "OK: session-handoff は Sakka の仕分け待ち（${newest_id}）として選ばれず、オーナーの判断待ちとは出ない"
exit 0
