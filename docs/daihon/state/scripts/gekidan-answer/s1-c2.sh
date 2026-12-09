#!/usr/bin/env bash
# daihon-check: gekidan-answer/s1-c2
# def-hash: sha256:7c2e774865422c1b907e46cc0ff3b283890115baab0ff38e1331f1a30b2ae7dd
# 答えのファイル（代理の答え）で gekidan answer --session S に答えると、続きは書かれるが
# 質問が 1 つ残るので、session-rename は順番待ちに入らず、残った質問が status に出る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
# 中から呼ばれた印があると gekidan answer は断るので、印の無いシェルが要る（外さずに終わる）
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、印の無いシェルが要るこのチェックは確かめられない"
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
    echo "${ROOT}/.tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 G（置き場は自分用の .tmp/gekidan-target。ルートの target には書かない）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
case "${G}" in
  "${ROOT}/.tmp/gekidan-target/"*) ;;
  *) echo "NG: gekidan の置き場が .tmp/gekidan-target でない（${G}）"; exit 1 ;;
esac
if [ ! -x "${G}" ]; then
  echo "NG: .tmp/gekidan-target に gekidan ができていない"
  exit 1
fi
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

# 代役 1（gekidan-ask の s2-c1: session-rename の行と詳細を足し、質問を 1 つ出す）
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
cat <<'EOQ'
セッションの名前を変えるシナリオを足しました。

\`\`\`sakka-questions
[{"question": "名前に使える文字を絞りますか？", "recommend": "英数字とハイフンに絞る", "reason": "コマンドの引数で扱いやすい"}]
\`\`\`
EOQ
EOF

# 代役 3（プロンプトを写し、質問を 1 つ出す）
cat > "${D}/agent3.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt2.txt"
cat <<'EOQ'
答えを受け取りました。

\`\`\`sakka-questions
[{"question": "一覧に古い名前も出しますか？", "recommend": "出さない", "reason": "一覧が短く保てる"}]
\`\`\`
EOQ
EOF

fail=0
ng() { echo "NG: $1"; fail=1; }
Q2TEXT='一覧に古い名前も出しますか？'
ATEXT='名前は 40 文字までにする'

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
S="$(jq -r '.session // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ] || [ -z "${S}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id か .session が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

# 答えのファイル（Q に other・代理で答える）
jq -n --arg id "${Q}" --arg t "${ATEXT}" '{answers: [{id: $id, answer: "other", text: $t, by: "proxy"}]}' > "${D}/answers.json"

# 答える（--session S）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent3.sh" "${G}" answer app "${D}/answers.json" --session "${S}" --json > "${D}/out2.json" 2> "${D}/err2.txt"
code=$?
echo "exit=${code}"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"
"${G}" status > "${D}/st.txt" 2> "${D}/st.err"

if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない（終了コード ${code}）: $(head -c 300 "${D}/out2.json" "${D}/err2.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e --arg q "${Q2TEXT}" '(.questions | type == "array" and length == 1) and ((.questions[0].question // .questions[0].text // "") | contains($q))' "${D}/out2.json" >/dev/null 2>&1 \
    || ng "out2.json の .questions が 1 個で問いが「${Q2TEXT}」になっていない: $(jq -c '.questions' "${D}/out2.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out2.json" 2>/dev/null)"
  jq -e 'any(.not_enqueued[]?; .scenario == "session-rename" and ((.reason // "") | tostring | contains("質問")))' "${D}/out2.json" >/dev/null 2>&1 \
    || ng "out2.json の .not_enqueued に、scenario が session-rename で reason に「質問」がある要素が無い: $(jq -c '.not_enqueued' "${D}/out2.json" 2>/dev/null)"
fi

# q.json に session-rename の項目が無い
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length == 0' "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に session-rename の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

# prompt2.txt の答えの行に「代理」がある
if [ -f "${D}/prompt2.txt" ]; then
  if ! grep -qF -- "${ATEXT}" "${D}/prompt2.txt"; then
    ng "prompt2.txt に「${ATEXT}」を含む行が無い"
  elif ! grep -F -- "${ATEXT}" "${D}/prompt2.txt" | grep -qF -- "代理"; then
    ng "prompt2.txt の「${ATEXT}」を含む行に「代理」が無い: $(grep -F -- "${ATEXT}" "${D}/prompt2.txt" | head -n 1)"
  fi
else
  ng "prompt2.txt が無い（代役 3 が起動していないか SAKKA_PROMPT_FILE が渡っていない）"
fi

# status に残った質問が出る
grep -qF -- "${Q2TEXT}" "${D}/st.txt" \
  || ng "st.txt（gekidan status）に「${Q2TEXT}」が無い: $(head -c 300 "${D}/st.txt" "${D}/st.err" 2>/dev/null | tr '\n' ' ')"

if [ "${fail}" -ne 0 ]; then
  echo "--- err2.txt"; head -c 800 "${D}/err2.txt"
  exit 1
fi
echo "OK: 代理の答えで続きが書かれ、質問が 1 つ残ったので session-rename は順番待ちに入らず、status に残った質問が出た"
exit 0
