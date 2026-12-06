#!/usr/bin/env bash
# daihon-check: fix-stop-owner-return/s1-c1
# def-hash: sha256:c98748ac17e2d2932d3d06ba439371e32ea19786f54ead1f3b99371a0ccc2182
# 違う食い違い（s1-c2、前は s2-c1）の「台本」の報告は Sakka に回り、オーナーの判断待ちにならないことを確かめる
set -u

ROOT="$(pwd)"
export PATH="${ROOT}/.tools/bin:${HOME}/.cargo/bin:${PATH}"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない"; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/fsor-s1c1.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

T="${d}/tools"
W="${d}/try"
mkdir -p "${T}"

# 偽の開発役: 呼ばれるたびに calls に 1 行足し、製品は変えず、原因が台本で食い違うチェックを書いた報告を出す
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

PATH="${SP}:${PATH}" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out1.txt" 2>&1
id="$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json 2>/dev/null)"
if [ -z "${id}" ] || [ "$(printf '%s\n' "${id}" | wc -l | tr -d ' ')" != "1" ]; then
  echo "NG: 1 回目の修正ループで session-handoff の詰まりの発見が 1 件置かれない（${id}）"
  exit 1
fi
printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md

FAKE_CHECK=s1-c2 PATH="${SP}:${PATH}" kantoku fix --root . --yes --no-model --max-retries 3 --worker "cmd:sh ${T}/worker.sh" > "${d}/out2.txt" 2>&1
out2="$(cat "${d}/out2.txt")"

fail=0
ng() { echo "NG: $1"; fail=1; }

printf '%s\n' "${out2}" | grep -q '台本の側' || ng "2 回目の kantoku fix に、開発役が台本の側と報告したので止めたことが出ない"
printf '%s\n' "${out2}" | grep -q '止め' || ng "2 回目の kantoku fix に、止めたことが出ない"
printf '%s\n' "${out2}" | grep -q 's1-c2' || ng "2 回目の kantoku fix に s1-c2 が出ない"
printf '%s\n' "${out2}" | grep -q 's2-c1' || ng "2 回目の kantoku fix に前の食い違うチェック s2-c1 が出ない"
printf '%s\n' "${out2}" | grep -Eq '違う食い違い|とは違う|異なる' || ng "2 回目の kantoku fix に、前に Sakka が仕分けたものとは違う食い違いであることが出ない"
printf '%s\n' "${out2}" | grep -Eq 'Sakka (に|へ)(渡|回)|Sakka の仕分け待ち' || ng "2 回目の kantoku fix に、Sakka に渡すことが出ない"
if printf '%s\n' "${out2}" | grep -Eq 'オーナーの判断'; then
  ng "2 回目の kantoku fix にオーナーの判断が要ると出る: $(printf '%s\n' "${out2}" | grep -E 'オーナーの判断' | head -n 1 | cut -c1-200)"
fi
last="$(printf '%s\n' "${out2}" | grep -v '^[[:space:]]*$' | tail -n 1)"
printf '%s\n' "${last}" | grep -q 'merge しない' || ng "2 回目の kantoku fix の最後の行が「merge しない」でない: ${last}"

n="$(jq -s '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | length' daihon/state/findings/*.json 2>/dev/null)"
[ "${n}" = "2" ] || ng "session-handoff の詰まりの発見が 2 件でない（${n} 件）"

newest="$(jq -s -r '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | "\(.summary) \(.detail // "")"' daihon/state/findings/*.json 2>/dev/null)"
newest_id="$(jq -s -r '[.[] | select(.kind == "stuck" and .scenario == "session-handoff")] | sort_by(.at) | last | .id' daihon/state/findings/*.json 2>/dev/null)"
[ "${newest_id}" != "${id}" ] || ng "新しいほうの発見が前の発見と同じ"
printf '%s\n' "${newest}" | grep -q 's1-c2' || ng "新しい発見の要約・詳しい説明に s1-c2 が無い"
printf '%s\n' "${newest}" | grep -Eq '違う食い違い|とは違う|異なる' || ng "新しい発見の要約・詳しい説明に、前の発見とは違う食い違いであることが無い"
printf '%s\n' "${newest}" | grep -qF "${id}" || ng "新しい発見の要約・詳しい説明に前の発見の id（${id}）が無い"
if printf '%s\n' "${newest}" | grep -q 'オーナーの判断'; then
  ng "新しい発見にオーナーの判断が要ると書いてある"
fi

[ "${fail}" = "0" ] || exit 1
echo "OK: 違う食い違い（s1-c2）は Sakka に回り、オーナーの判断待ちにならない"
exit 0
