#!/usr/bin/env bash
# daihon-check: proxy-answer-choice/s1-c2
# def-hash: sha256:909a2ec449fb0ea8b1455b6f4595c5ba5e97ef04f44dd9c6dfb1653d2d36c948
# 代理が 4 つの質問に答えたあと、gekidan status の人が読む文に、選んだ中身（お勧めの文・いいえ（お勧め…）・文の答え）が出る。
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
"${G}" status > "${D}/st.txt" 2> "${D}/st.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" = "0" ] || ng "答えの準備で gekidan answer の終了コードが ${code}: $(head -c 300 "${D}/out2.json" "${D}/err2.txt" 2>/dev/null | tr '\n' ' ')"

T="${D}/st.txt"
# 「名前に使える文字を絞りますか？」と「英数字と - だけにする」をどちらも含む行
grep -F "${QA_T}" "${T}" | grep -qF '英数字と - だけにする' \
  || ng "st.txt に「${QA_T}」と「英数字と - だけにする」をどちらも含む行が無い"
grep -qF 'いいえ（お勧め: 出さない）' "${T}" \
  || ng "st.txt に「いいえ（お勧め: 出さない）」を含む行が無い"
grep -qF '直近 3 回だけ残す' "${T}" \
  || ng "st.txt に「直近 3 回だけ残す」を含む行が無い"
grep -F 'gekidan ask app' "${T}" | grep -qF '英数字と - だけにする' \
  || ng "st.txt の「gekidan ask app」を含む行のどれにも「英数字と - だけにする」が無い"
if grep -F "${QA_T}" "${T}" | grep -qF '→ はい'; then
  ng "st.txt の「${QA_T}」を含む行に「→ はい」がある: $(grep -F "${QA_T}" "${T}" | grep -F '→ はい' | head -n 1)"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- st.txt の関係する行"; grep -F -e "${QA_T}" -e "${QB_T}" -e "${QC_T}" -e "${QD_T}" -e "gekidan ask app" -e "代理が答えた質問" "${T}" 2>/dev/null | head -n 20
  echo "--- st.err"; head -c 500 "${D}/st.err"
  echo "--- err2.txt"; head -c 500 "${D}/err2.txt"
  exit 1
fi
echo "OK: 様子を見るの文に、代理が選んだ中身（お勧めの文・いいえ（お勧め: 出さない）・直近 3 回だけ残す）が出た"
exit 0
