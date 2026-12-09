#!/usr/bin/env bash
# daihon-check: answer-by-agent/s1-c2
# def-hash: sha256:1238270e04e3098bfa54943a1688743c673cd59ad407869809a404d8b4aa1734
# 目印の無い呼び手が gekidan answer --by proxy で答えると、目印の値の無い代理の答えとして残り、
# gekidan status の proxy_answers に agent が null で出る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、印を外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
# 目印を付けずに答えるので、目印の無いシェルが要る。目印があれば外さずに終わる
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

# 答える（目印を付けずに、--by proxy で代理として答える）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --yes --by proxy --json > "${D}/out4.json" 2> "${D}/err4.txt"
code=$?
echo "exit=${code}"
"${G}" status --json > "${D}/st.json" 2> "${D}/st-json.err"

# out4.json
if ! jq -e . "${D}/out4.json" >/dev/null 2>&1; then
  ng "out4.json が JSON として読めない（終了コード ${code}）: $(head -c 300 "${D}/out4.json" "${D}/err4.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '.answered_by.by == "proxy"' "${D}/out4.json" >/dev/null 2>&1 || ng "out4.json の .answered_by.by が proxy でない: $(jq -c '.answered_by' "${D}/out4.json" 2>/dev/null)"
  jq -e '(.answered_by | type == "object") and (.answered_by | has("agent")) and .answered_by.agent == null' "${D}/out4.json" >/dev/null 2>&1 || ng "out4.json の .answered_by.agent が null でない: $(jq -c '.answered_by' "${D}/out4.json" 2>/dev/null)"
fi

# st.json
if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 200 "${D}/st.json" "${D}/st-json.err" 2>/dev/null | tr '\n' ' ')"
else
  APP_FILTER='[ (.projects // [])[]? | select(type == "object" and .name == "app") ] | first'
  if ! jq -e "${APP_FILTER} | . != null" "${D}/st.json" >/dev/null 2>&1; then
    ng "st.json の projects に app の要素が無い: $(head -c 300 "${D}/st.json" | tr '\n' ' ')"
  elif ! jq -e "${APP_FILTER} | has(\"proxy_answers\")" "${D}/st.json" >/dev/null 2>&1; then
    ng "st.json の app の要素に proxy_answers が無い"
  else
    PA="$(jq -c "${APP_FILTER} | .proxy_answers" "${D}/st.json" 2>/dev/null)"
    printf '%s' "${PA}" | jq -e 'type == "array" and length == 1' >/dev/null 2>&1 \
      || ng "st.json の app の proxy_answers が 1 個でない: ${PA}"
    printf '%s' "${PA}" | jq -e --arg q "${QTEXT}" '.[0].summary == $q' >/dev/null 2>&1 \
      || ng "st.json の proxy_answers の summary が「${QTEXT}」でない: ${PA}"
    printf '%s' "${PA}" | jq -e '(.[0] | type == "object") and (.[0] | has("agent")) and .[0].agent == null' >/dev/null 2>&1 \
      || ng "st.json の proxy_answers の agent が null でない: ${PA}"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- err4.txt"; head -c 800 "${D}/err4.txt"
  exit 1
fi
echo "OK: 目印の無い --by proxy の答えが agent null の代理の答えとして残り、gekidan status の proxy_answers に出た"
exit 0
