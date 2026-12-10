#!/usr/bin/env bash
# daihon-check: gekidan-answer-stdin/s2-c3
# def-hash: sha256:be8f1fd68eebdf40da3f433c3cbe4c2230e218d84deb85f1cf64ae4306133482
# 標準入力の口を足しても、ほかの答え方は変わらない:
#  (A) gekidan-answer の s1-c2（答えのファイルの口）
#  (B) gekidan-answer の s1-c1（--text を使わない --yes の口）
#  (C) 引数の --text "<文>"（標準入力は /dev/null）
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

TOP="$(mktemp -d)"
trap 'rm -rf "${TOP}"' EXIT
export PATH="${ROOT}/.tools/bin:${PATH}"

fail=0
ng() { echo "NG: $1"; fail=1; }
QTEXT='名前に使える文字を絞りますか？'
Q2TEXT='一覧に古い名前も出しますか？'
ATEXT='名前は 40 文字までにする'

# 1 つの場合ごとに新しい $D を作り、試験用のプロジェクトと代役を置いて、頼むところまで済ませる。
# 済んだら D・Q・S を決める。失敗したら 1 を返す。
prep() {
  D="${TOP}/$1"
  mkdir -p "${D}"
  export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db"
  ( cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" && cd "${D}/app" && git init -q -b dev \
    && git config user.name t && git config user.email t@example.invalid \
    && printf '.daihon/\n.kantoku/\n' > .gitignore && git add -A && git commit -qm base ) || {
    ng "($1) 試験用のプロジェクト \$D/app の準備に失敗した"; return 1; }
  if ! "${G}" project add "${D}/app" --name app > "${D}/add.txt" 2>&1; then
    ng "($1) gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"
    return 1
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

  # 頼む（質問が 1 つ返る）
  ( cd "${D}/app" && SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json ) > "${D}/out1.json" 2> "${D}/err1.txt"
  local code1=$?
  Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
  S="$(jq -r '.session // empty' "${D}/out1.json" 2>/dev/null)"
  if [ -z "${Q}" ] || [ -z "${S}" ]; then
    ng "($1) 頼んだ結果 out1.json に .questions[0].id か .session が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
    return 1
  fi
  return 0
}

# session-rename が build の理由で q.json に入っているか
q_has_build() {
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-rename")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "$1" >/dev/null 2>&1
}

# ---- (A) gekidan-answer の s1-c2: 答えのファイルの口 ----
if prep a; then
  jq -n --arg id "${Q}" --arg t "${ATEXT}" '{answers: [{id: $id, answer: "other", text: $t, by: "proxy"}]}' > "${D}/answers.json"
  ( cd "${D}/app" && SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent3.sh" "${G}" answer app "${D}/answers.json" --session "${S}" --json ) > "${D}/out2.json" 2> "${D}/err2.txt"
  code=$?
  echo "(A) exit=${code}"
  kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"
  "${G}" status > "${D}/st.txt" 2> "${D}/st.err"

  if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
    ng "(A) out2.json が JSON として読めない（終了コード ${code}）: $(head -c 300 "${D}/out2.json" "${D}/err2.txt" 2>/dev/null | tr '\n' ' ')"
  else
    jq -e --arg q "${Q2TEXT}" '(.questions | type == "array" and length == 1) and ((.questions[0].question // .questions[0].text // "") | contains($q))' "${D}/out2.json" >/dev/null 2>&1 \
      || ng "(A) out2.json の .questions が 1 個で問いが「${Q2TEXT}」になっていない: $(jq -c '.questions' "${D}/out2.json" 2>/dev/null)"
    jq -e '.enqueued == []' "${D}/out2.json" >/dev/null 2>&1 || ng "(A) out2.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out2.json" 2>/dev/null)"
    jq -e 'any(.not_enqueued[]?; .scenario == "session-rename" and ((.reason // "") | tostring | contains("質問")))' "${D}/out2.json" >/dev/null 2>&1 \
      || ng "(A) out2.json の .not_enqueued に、scenario が session-rename で reason に「質問」がある要素が無い: $(jq -c '.not_enqueued' "${D}/out2.json" 2>/dev/null)"
  fi
  if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
    ng "(A) q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
  else
    jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length == 0' "${D}/q.json" >/dev/null 2>&1 \
      || ng "(A) q.json に session-rename の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
  fi
  if [ -f "${D}/prompt2.txt" ]; then
    if ! grep -qF -- "${ATEXT}" "${D}/prompt2.txt"; then
      ng "(A) prompt2.txt に「${ATEXT}」を含む行が無い"
    elif ! grep -F -- "${ATEXT}" "${D}/prompt2.txt" | grep -qF -- "代理"; then
      ng "(A) prompt2.txt の「${ATEXT}」を含む行に「代理」が無い: $(grep -F -- "${ATEXT}" "${D}/prompt2.txt" | head -n 1)"
    fi
  else
    ng "(A) prompt2.txt が無い（代役 3 が起動していないか SAKKA_PROMPT_FILE が渡っていない）"
  fi
  grep -qF -- "${Q2TEXT}" "${D}/st.txt" \
    || ng "(A) st.txt（gekidan status）に「${Q2TEXT}」が無い: $(head -c 300 "${D}/st.txt" "${D}/st.err" 2>/dev/null | tr '\n' ' ')"
fi

# ---- (B) gekidan-answer の s1-c1: --text を使わない --yes の口 ----
if prep b; then
  ( cd "${D}/app" && SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --yes --json ) > "${D}/out2.json" 2> "${D}/err2.txt"
  code=$?
  echo "(B) exit=${code}"
  kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

  [ "${code}" = "0" ] || ng "(B) gekidan answer --yes の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err2.txt" | tr '\n' ' ')"
  if [ -f "${D}/calls2" ]; then
    n="$(wc -l < "${D}/calls2" | tr -d '[:space:]')"
  else
    n=0
  fi
  [ "${n}" = "1" ] || ng "(B) 代役 2 の起動（calls2 の行数）が 1 でない（${n}）"
  if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
    ng "(B) out2.json が JSON として読めない: $(head -c 200 "${D}/out2.json" | tr '\n' ' ')"
  else
    jq -e '.ok == true' "${D}/out2.json" >/dev/null 2>&1 || ng "(B) out2.json の .ok が true でない: $(jq -c '.ok' "${D}/out2.json" 2>/dev/null)"
    jq -e '.questions == []' "${D}/out2.json" >/dev/null 2>&1 || ng "(B) out2.json の .questions が空の配列でない: $(jq -c '.questions' "${D}/out2.json" 2>/dev/null)"
    jq -e '.enqueued == ["session-rename"]' "${D}/out2.json" >/dev/null 2>&1 || ng "(B) out2.json の .enqueued が [\"session-rename\"] でない: $(jq -c '.enqueued' "${D}/out2.json" 2>/dev/null)"
  fi
  if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
    ng "(B) q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
  else
    q_has_build "${D}/q.json" \
      || ng "(B) q.json に、入った理由が build（作る）の session-rename の項目が無い: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
  fi
  if [ -f "${D}/prompt2.txt" ]; then
    if ! grep -qF -- "${QTEXT}" "${D}/prompt2.txt"; then
      ng "(B) prompt2.txt に「${QTEXT}」が無い"
    elif grep -F -- "${QTEXT}" "${D}/prompt2.txt" | grep -qF -- "代理"; then
      ng "(B) prompt2.txt の「${QTEXT}」の答えの行に「代理」がある: $(grep -F -- "${QTEXT}" "${D}/prompt2.txt" | grep -F -- "代理" | head -n 1)"
    fi
  else
    ng "(B) prompt2.txt が無い（代役 2 が起動していないか SAKKA_PROMPT_FILE が渡っていない）"
  fi
fi

# ---- (C) 引数の --text "<文>"（標準入力は /dev/null）----
if prep c; then
  ( cd "${D}/app" && SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --text "名前は 40 文字までにする arg-2f8" --json ) > "${D}/out3.json" 2> "${D}/err3.txt" < /dev/null
  code=$?
  echo "(C) exit=${code}"
  [ "${code}" = "0" ] || ng "(C) gekidan answer --text の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err3.txt" | tr '\n' ' ')"
  jq -e '.ok == true' "${D}/out3.json" >/dev/null 2>&1 \
    || ng "(C) out3.json の .ok が true でない: $(head -c 300 "${D}/out3.json" | tr '\n' ' ')"
  if [ -f "${D}/prompt2.txt" ]; then
    grep -qF -- "arg-2f8" "${D}/prompt2.txt" || ng "(C) prompt2.txt に arg-2f8 が無い"
  else
    ng "(C) prompt2.txt が無い（代役 2 が起動していないか SAKKA_PROMPT_FILE が渡っていない）"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  for f in a/err2.txt b/err2.txt c/err3.txt; do
    if [ -s "${TOP}/${f}" ]; then
      echo "--- ${f}"; head -c 600 "${TOP}/${f}"; echo
    fi
  done
  exit 1
fi
echo "OK: 答えのファイルの口・--yes の口・引数の --text の口が、今までどおりに答えられた"
exit 0
