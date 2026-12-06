#!/usr/bin/env bash
# daihon-check: gekidan-ask/s2-c3
# def-hash: sha256:b6928d56c16cc3c2db9de8598490e9b0ef8d02136a45fea4f06ab823c8b4c20a
# 代役が足した session-rename に after: session-handoff（見本で落ちている）が付くと、gekidan ask は順番待ちに入れず、理由に session-handoff を返す。
set -u

# 準備 G と代役は、目印の無いシェルを前提にしている。目印があれば外さずに終わる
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
trap 'rm -rf "${D}"' EXIT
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

# 代役のエージェント（s1-c1 と同じ。足す行の直下に after: session-handoff を付ける）
cat > "${D}/agent.sh" <<EOF
echo call >> "${D}/calls"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt.txt"
printf '%s\n' "\${DAIHON_AGENT:-}" > "${D}/mark.txt"
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える"; print "  - after: session-handoff" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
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

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（終了コード ${code}）: $(head -c 300 "${D}/out.json" "${D}/err.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '.ok == true' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .ok が true でない: $(jq -c '.ok' "${D}/out.json" 2>/dev/null)"
  jq -e '.questions == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .questions が空の配列でない: $(jq -c '.questions' "${D}/out.json" 2>/dev/null)"
  jq -e '.approvals == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .approvals が空の配列でない: $(jq -c '.approvals' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
  jq -e '(.not_enqueued | type == "array") and any(.not_enqueued[]; .scenario == "session-rename" and ((.reason // "") | type == "string" and contains("session-handoff")))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .not_enqueued に、scenario が session-rename で reason に session-handoff がある要素が無い: $(jq -c '.not_enqueued' "${D}/out.json" 2>/dev/null)"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"; head -c 1500 "${D}/out.json"
  echo "--- err.txt"; head -c 500 "${D}/err.txt"
  exit 1
fi
echo "OK: after の session-handoff が落ちているので session-rename は順番待ちに入らず、理由に session-handoff が返った"
exit 0
