#!/usr/bin/env bash
# daihon-check: proxy-answer-choice/s1-c1
# def-hash: sha256:cb0dfc71a5375c40e8294f3e5b48f7dc4d9fd829f34dc0cdbb888649b59fe3c0
# 代理が 4 つの質問に答えると、gekidan status --json の proxy_answers に選んだ中身（お勧めの文・選択肢）が出る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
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

# 準備 G（gekidan-ask の s1-c1。置き場は自分用の .tmp/gekidan-target。ルートの target には書かない）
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

# 代役 agent-q.sh（gekidan-ask の s2-c1 の代役と同じく行と詳細を足し、質問を 4 つ出す）
cat > "${D}/agent-q.sh" <<EOF
echo call >> "${D}/calls"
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
[{"question": "名前に使える文字を絞りますか？", "choices": ["英数字と - だけにする", "何でも使える", "長さだけ絞る"], "recommend": "英数字と - だけにする", "reason": "ファイル名にも使えるように"},
 {"question": "一覧に古い名前も出しますか？", "choices": ["出さない", "括弧で出す"], "recommend": "出さない"},
 {"question": "変えた記録を残しますか？", "choices": ["残さない", "残す"], "recommend": "残さない"},
 {"question": "名前を変えたら知らせますか？"}]
\`\`\`
EOQ
EOF

# 代役 agent2.sh（gekidan-answer の s1-c1: 台本は変えず、質問を出さない）
cat > "${D}/agent2.sh" <<EOF
echo call >> "${D}/calls2"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt2.txt"
echo "答えを受け取りました。台本はこのままにします。"
EOF

QA_T='名前に使える文字を絞りますか？'
QB_T='一覧に古い名前も出しますか？'
QC_T='変えた記録を残しますか？'
QD_T='名前を変えたら知らせますか？'

# 頼む（4 つの質問が返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-q.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
S="$(jq -r '.session // empty' "${D}/out1.json" 2>/dev/null)"
qid() { jq -r --arg q "$1" '[.questions[]? | select(.question == $q) | .id][0] // empty' "${D}/out1.json" 2>/dev/null; }
QA="$(qid "${QA_T}")"; QB="$(qid "${QB_T}")"; QC="$(qid "${QC_T}")"; QD="$(qid "${QD_T}")"
if [ -z "${S}" ] || [ -z "${QA}" ] || [ -z "${QB}" ] || [ -z "${QC}" ] || [ -z "${QD}" ]; then
  echo "NG: 頼んだ結果 out1.json から .session と 4 つの質問の id が取れない（終了コード ${code1}）: $(head -c 400 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

jq -n --arg a "${QA}" --arg b "${QB}" --arg c "${QC}" --arg d "${QD}" '{answers: [
  {id: $a, answer: "yes", by: "proxy"},
  {id: $b, answer: "no", by: "proxy"},
  {id: $c, answer: "other", text: "直近 3 回だけ残す", by: "proxy"},
  {id: $d, answer: "yes", by: "proxy"}
]}' > "${D}/answers.json"

# 代理として答える
DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app "${D}/answers.json" --session "${S}" --json > "${D}/out2.json" 2> "${D}/err2.txt"
code=$?
echo "exit=${code}"
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" = "0" ] || ng "gekidan answer の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/out2.json" "${D}/err2.txt" 2>/dev/null | tr '\n' ' ')"

if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 300 "${D}/st.json" "${D}/st.err" 2>/dev/null | tr '\n' ' ')"
else
  # app の要素の proxy_answers
  jq '[ .. | objects | select(.name? == "app" and has("proxy_answers")) ][0].proxy_answers // empty' "${D}/st.json" > "${D}/pa.json" 2>/dev/null
  if ! jq -e 'type == "array"' "${D}/pa.json" >/dev/null 2>&1; then
    ng "st.json に app の要素の proxy_answers が無い: $(head -c 300 "${D}/st.json" | tr '\n' ' ')"
  else
    jq -e 'length == 4' "${D}/pa.json" >/dev/null 2>&1 \
      || ng "proxy_answers が 4 個でない（$(jq 'length' "${D}/pa.json") 個）"
    el() { jq -c --arg q "$1" '[.[] | select(.summary == $q)][0] // empty' "${D}/pa.json"; }
    A="$(el "${QA_T}")"; B="$(el "${QB_T}")"; C="$(el "${QC_T}")"; Dq="$(el "${QD_T}")"

    if [ -z "${A}" ]; then
      ng "summary が「${QA_T}」の要素が無い"
    else
      printf '%s' "${A}" | jq -e '(.answer | type == "string") and (.answer | contains("英数字と - だけにする")) and (.answer != "はい")' >/dev/null 2>&1 \
        || ng "A の要素の answer が「英数字と - だけにする」を含み「はい」でない、になっていない: $(printf '%s' "${A}" | jq -c '.answer')"
      printf '%s' "${A}" | jq -e '.recommend == "英数字と - だけにする"' >/dev/null 2>&1 \
        || ng "A の要素の recommend が「英数字と - だけにする」でない: $(printf '%s' "${A}" | jq -c '.recommend')"
      printf '%s' "${A}" | jq -e '(.choices | type == "array") and (.choices | length == 3)' >/dev/null 2>&1 \
        || ng "A の要素の choices が 3 個でない: $(printf '%s' "${A}" | jq -c '.choices')"
      printf '%s' "${A}" | jq -e '(.next | type == "string") and (.next | contains("英数字と - だけにする"))' >/dev/null 2>&1 \
        || ng "A の要素の next に「英数字と - だけにする」が無い: $(printf '%s' "${A}" | jq -c '.next')"
    fi

    if [ -z "${B}" ]; then
      ng "summary が「${QB_T}」の要素が無い"
    else
      printf '%s' "${B}" | jq -e '(.answer | type == "string") and (.answer | startswith("いいえ")) and (.answer | contains("お勧め: 出さない"))' >/dev/null 2>&1 \
        || ng "B の要素の answer が「いいえ」で始まり「お勧め: 出さない」を含む、になっていない: $(printf '%s' "${B}" | jq -c '.answer')"
    fi

    if [ -z "${C}" ]; then
      ng "summary が「${QC_T}」の要素が無い"
    else
      printf '%s' "${C}" | jq -e '.answer == "直近 3 回だけ残す"' >/dev/null 2>&1 \
        || ng "C の要素の answer が「直近 3 回だけ残す」でない: $(printf '%s' "${C}" | jq -c '.answer')"
    fi

    if [ -z "${Dq}" ]; then
      ng "summary が「${QD_T}」の要素が無い"
    else
      printf '%s' "${Dq}" | jq -e '.answer == "はい"' >/dev/null 2>&1 \
        || ng "D の要素の answer が「はい」でない: $(printf '%s' "${Dq}" | jq -c '.answer')"
      printf '%s' "${Dq}" | jq -e '.recommend == null' >/dev/null 2>&1 \
        || ng "D の要素の recommend が null でない: $(printf '%s' "${Dq}" | jq -c '.recommend')"
      printf '%s' "${Dq}" | jq -e '.choices == []' >/dev/null 2>&1 \
        || ng "D の要素の choices が空の配列でない: $(printf '%s' "${Dq}" | jq -c '.choices')"
    fi

    for x in "${A}" "${B}" "${C}" "${Dq}"; do
      [ -n "${x}" ] || continue
      printf '%s' "${x}" | jq -e '.agent == "secretary-x"' >/dev/null 2>&1 \
        || ng "summary が「$(printf '%s' "${x}" | jq -r '.summary')」の要素の agent が secretary-x でない: $(printf '%s' "${x}" | jq -c '.agent')"
    done
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- proxy_answers"; head -c 2000 "${D}/pa.json" 2>/dev/null
  echo "--- err2.txt"; head -c 500 "${D}/err2.txt"
  exit 1
fi
echo "OK: 代理の 4 つの答えが、選んだ中身・お勧め・選択肢つきで proxy_answers に出た"
exit 0
