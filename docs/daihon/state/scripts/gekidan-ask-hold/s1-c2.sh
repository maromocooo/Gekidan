#!/usr/bin/env bash
# daihon-check: gekidan-ask-hold/s1-c2
# def-hash: sha256:c09f070ea5f5e120f6bd49570f8b5056eeeb35e7c212917653abcf49248abd7a
# 回しているあいだの頼みを --json なしで出すと、人が読む返事に、預かったことと session-handoff と 23:59 が出る。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
for c in jq git cargo; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo ".tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 G
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
D="$(mktemp -d)"
P=""
cleanup() {
  [ -n "${P}" ] && kill "${P}" 2>/dev/null
  rm -rf "${D}"
}
trap cleanup EXIT
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}"

cp -R Daihon/examples/v2 "${D}/app" && cd "${D}/app" && git init -q -b dev \
  && git config user.name t && git config user.email t@example.invalid \
  && printf '.daihon/\n.kantoku/\n' > .gitignore && git add -A && git commit -qm base
if [ $? -ne 0 ]; then
  echo "NG: 試験用のプロジェクト \$D/app の準備に失敗した"
  exit 1
fi
if ! "${G}" project add "${D}/app" --name app > "${D}/add.txt" 2>&1; then
  echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"
  exit 1
fi

# 代役のエージェント（gekidan-ask の s1-c1 と同じ）
cat > "${D}/agent.sh" <<EOF
echo call >> "${D}/calls"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt.txt"
printf '%s\n' "\${DAIHON_AGENT:-}" > "${D}/mark.txt"
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
cat > daihon/scenarios/session-rename.md <<'EOS'
---
id: session-rename
---

## 概要
作ったセッションの名前を後から変えられるようにする。

## 要件
- r1: 名前を変えたセッションは、一覧に新しい名前で出る

## ステップ

### Step 1: 名前を変える
- [auto] s1-c1: \`sample-cli init demo\` のあと \`sample-cli rename demo demo2\` と \`sample-cli list\` を実行する → 一覧の行に \`demo2\` がある
  - covers: r1
EOS
EOF

# 回している役（動いているプロセス）と印
sleep 60 &
P=$!
mkdir -p "${D}/app/.kantoku"
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}\n' "${P}" \
  > "${D}/app/.kantoku/auto-fix-running.json"

# 目印の無いシェルで、同じ頼みを --json なしで出す
GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい held-6a1" > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"

kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

# $D/calls ができるまで（最大 30 秒）
i=0
while [ ! -e "${D}/calls" ] && [ "${i}" -lt 60 ]; do
  sleep 0.5
  i=$((i + 1))
done
# 後片づけ: 待つ役が書き終えて抜けるのを待つ（預かりが空になるまで、最大 10 秒。判定には使わない）
if [ -e "${D}/calls" ]; then
  i=0
  while [ "${i}" -lt 20 ]; do
    "${G}" status --json 2>/dev/null \
      | jq -e '[.projects[]? | select(.name == "app") | .progress.held[]?] | length == 0' >/dev/null 2>&1 && break
    sleep 0.5
    i=$((i + 1))
  done
fi

# --- 確かめる（期待は out.txt の中身だけ）
fail=0
ng() { echo "NG: $1"; fail=1; }

grep -qF -- "預か" "${D}/out.txt" || ng "out.txt に、預かったこと（「預か」）が無い"
grep -qF -- "session-handoff" "${D}/out.txt" || ng "out.txt に session-handoff が無い"
grep -qF -- "23:59" "${D}/out.txt" || ng "out.txt に 23:59 が無い"

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt"; head -n 10 "${D}/out.txt"
  echo "--- err.txt"; head -n 10 "${D}/err.txt"
  exit 1
fi
echo "OK: 回しているあいだの頼みの返事に、預かったことと session-handoff と 23:59 が出た"
exit 0
