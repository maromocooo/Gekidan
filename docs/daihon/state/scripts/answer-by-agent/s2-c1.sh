#!/usr/bin/env bash
# daihon-check: answer-by-agent/s2-c1
# def-hash: sha256:f11cd9d7fcbdb3f06074fe3d7a7a0cc14adc9f2150a852cac83a71b3d943e03b
# 目印 DAIHON_AGENT=secretary-x のある呼び手が、--by owner や by が owner の答えのファイルで
# gekidan answer を打つと、Sakka を呼ばず何も書き換えずに断られる。目印なしの答えは本人の答えで残る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、印を外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
# 最後の答えは「目印を付けずに」打つので、目印の無いシェルが要る（外さずに終わる）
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

# 断られるはずの代役（起動のたびに calls-bad に 1 行足す）
cat > "${D}/agent-bad.sh" <<EOF
echo call >> "${D}/calls-bad"
echo "答えを受け取りました。"
EOF

fail=0
ng() { echo "NG: $1"; fail=1; }

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
S="$(jq -r '.session // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ] || [ -z "${S}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id か .session が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi
HEAD0="$(git -C "${D}/app" rev-parse HEAD)"

jq -n --arg id "${Q}" '{answers: [{id: $id, answer: "yes", by: "owner"}]}' > "${D}/answers.json"

# (a) 目印つきで --by owner
DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-bad.sh" "${G}" answer app --id "${Q}" --yes --by owner > "${D}/outa.txt" 2>&1
codea=$?
echo "exit=${codea}"
# (b) 目印つきで by が owner の答えのファイル
DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-bad.sh" "${G}" answer app "${D}/answers.json" --session "${S}" > "${D}/outb.txt" 2>&1
codeb=$?
echo "exit=${codeb}"

[ "${codea}" != "0" ] || ng "(a) 目印つきの --by owner が exit=0 で受け付けられた: $(head -c 300 "${D}/outa.txt" | tr '\n' ' ')"
grep -qF -- "DAIHON_AGENT" "${D}/outa.txt" || ng "(a) の出力に DAIHON_AGENT が無い: $(head -c 300 "${D}/outa.txt" | tr '\n' ' ')"
[ "${codeb}" != "0" ] || ng "(b) 目印つきの by が owner の答えのファイルが exit=0 で受け付けられた: $(head -c 300 "${D}/outb.txt" | tr '\n' ' ')"
grep -qF -- "DAIHON_AGENT" "${D}/outb.txt" || ng "(b) の出力に DAIHON_AGENT が無い: $(head -c 300 "${D}/outb.txt" | tr '\n' ' ')"
[ ! -e "${D}/calls-bad" ] || ng "(a)(b) のあいだに代役が起動した（\$D/calls-bad ができた）"
HEAD1="$(git -C "${D}/app" rev-parse HEAD)"
[ "${HEAD1}" = "${HEAD0}" ] || ng "(a)(b) のあと \$D/app の HEAD が変わった: ${HEAD0} -> ${HEAD1}"

# 目印なしで答える（本人の答え）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --yes --json > "${D}/out3.json" 2> "${D}/err3.txt"
code3=$?
"${G}" status --json > "${D}/st.json" 2> "${D}/st-json.err"

if ! jq -e . "${D}/out3.json" >/dev/null 2>&1; then
  ng "out3.json が JSON として読めない（終了コード ${code3}）: $(head -c 200 "${D}/out3.json" "${D}/err3.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '.answered_by.by == "owner"' "${D}/out3.json" >/dev/null 2>&1 || ng "out3.json の .answered_by.by が owner でない: $(jq -c '.answered_by' "${D}/out3.json" 2>/dev/null)"
  jq -e '.answered_by | type == "object" and has("agent") and .agent == null' "${D}/out3.json" >/dev/null 2>&1 || ng "out3.json の .answered_by.agent が null でない: $(jq -c '.answered_by' "${D}/out3.json" 2>/dev/null)"
fi

if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 200 "${D}/st.json" "${D}/st-json.err" 2>/dev/null | tr '\n' ' ')"
else
  APP_FILTER='[ (.projects // [])[]? | select(type == "object" and .name == "app") ] | first'
  if ! jq -e "${APP_FILTER} | . != null" "${D}/st.json" >/dev/null 2>&1; then
    ng "st.json の projects に app の要素が無い: $(head -c 300 "${D}/st.json" | tr '\n' ' ')"
  elif ! jq -e "${APP_FILTER} | .proxy_answers == []" "${D}/st.json" >/dev/null 2>&1; then
    ng "st.json の app の proxy_answers が空の配列でない: $(jq -c "${APP_FILTER} | .proxy_answers" "${D}/st.json" 2>/dev/null)"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- outa.txt"; head -c 600 "${D}/outa.txt"
  echo "--- outb.txt"; head -c 600 "${D}/outb.txt"
  echo "--- err3.txt"; head -c 600 "${D}/err3.txt"
  exit 1
fi
echo "OK: 目印つきの本人の答えは (a)(b) とも DAIHON_AGENT の理由で断られ、目印なしの答えは本人の答えで残り、proxy_answers は空だった"
exit 0
