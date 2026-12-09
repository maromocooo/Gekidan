#!/usr/bin/env bash
# daihon-check: gekidan-answer/s1-c1
# def-hash: sha256:1d06eeec7d712bec458f344bd8808ff0cf7bde848e0653a0d5a9fb493f77d5fa
# 質問に gekidan answer --id Q --yes で答えると、続きが書かれ、質問が残らないので
# 同じ問答の前の回で足した session-rename が「作る」で順番待ちに入る。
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

# 代役 2（起動のたびに calls2 に 1 行足し、プロンプトを写し、台本は変えず、質問を出さない）
cat > "${D}/agent2.sh" <<EOF
echo call >> "${D}/calls2"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt2.txt"
echo "答えを受け取りました。台本はこのままにします。"
EOF

fail=0
ng() { echo "NG: $1"; fail=1; }
QTEXT='名前に使える文字を絞りますか？'

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

# 答える（目印の無いシェル、--session なし）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --yes --json > "${D}/out2.json" 2> "${D}/err2.txt"
code=$?
echo "exit=${code}"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

[ "${code}" = "0" ] || ng "gekidan answer の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err2.txt" | tr '\n' ' ')"

if [ -f "${D}/calls2" ]; then
  n="$(wc -l < "${D}/calls2" | tr -d '[:space:]')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "代役 2 の起動（calls2 の行数）が 1 でない（${n}）"

if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない: $(head -c 200 "${D}/out2.json" | tr '\n' ' ')"
else
  jq -e '.ok == true' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .ok が true でない: $(jq -c '.ok' "${D}/out2.json" 2>/dev/null)"
  jq -e '.questions == []' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .questions が空の配列でない: $(jq -c '.questions' "${D}/out2.json" 2>/dev/null)"
  jq -e '.enqueued == ["session-rename"]' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .enqueued が [\"session-rename\"] でない: $(jq -c '.enqueued' "${D}/out2.json" 2>/dev/null)"
fi

# q.json に session-rename の項目があり、入った理由が build（作る）
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-rename")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に、入った理由が build（作る）の session-rename の項目が無い: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

# prompt2.txt に問いがあり、その答えを書いた行に「代理」が無い
if [ -f "${D}/prompt2.txt" ]; then
  if ! grep -qF -- "${QTEXT}" "${D}/prompt2.txt"; then
    ng "prompt2.txt に「${QTEXT}」が無い"
  elif grep -F -- "${QTEXT}" "${D}/prompt2.txt" | grep -qF -- "代理"; then
    ng "prompt2.txt の「${QTEXT}」の答えの行に「代理」がある: $(grep -F -- "${QTEXT}" "${D}/prompt2.txt" | grep -F -- "代理" | head -n 1)"
  fi
else
  ng "prompt2.txt が無い（代役 2 が起動していないか SAKKA_PROMPT_FILE が渡っていない）"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- err2.txt"; head -c 800 "${D}/err2.txt"
  exit 1
fi
echo "OK: gekidan answer で質問が残らず、session-rename が build の理由で順番待ちに入った"
exit 0
