#!/usr/bin/env bash
# daihon-check: gekidan-answer-stdin/s1-c1
# def-hash: sha256:c03fcfc16b6a1e89c5779cfb5ea315599fb6accf41364187f8866b0ec7d1de33
# 目印 caller-x つきで gekidan answer --id Q --text - に、引用符つきのヒアドキュメントで 2 行を渡すと、
# 記号や引用符がそのまま代理の答えになり、シェルに通されず、status の proxy_answers にも末尾の改行なしで残る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があると確かめられない（外さずに、何も変えずに終わる）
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

# 準備 G（置き場は自分用の .tmp/gekidan-target）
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

# 代役 2（gekidan-answer の s1-c1 と同じ: calls2 に 1 行足し、プロンプトを写し、台本は変えず、質問を出さない）
cat > "${D}/agent2.sh" <<EOF
echo call >> "${D}/calls2"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt2.txt"
echo "答えを受け取りました。台本はこのままにします。"
EOF

fail=0
ng() { echo "NG: $1"; fail=1; }
L1="名前は 40 文字までにする"

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

# 答える（目印 caller-x、答えの文は引用符つきのヒアドキュメントで標準入力から）
cd "${D}" || { echo "NG: cd \$D に失敗した"; exit 1; }
DAIHON_AGENT=caller-x SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --text - --json > "${D}/out2.json" 2> "${D}/err2.txt" <<'EOF'
名前は 40 文字までにする $(touch pwned-a) `touch pwned-b` "二重" '一重'
2 行め stdin-7d1
EOF
code=$?
echo "exit=${code}"
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"

[ "${code}" = "0" ] || ng "gekidan answer の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err2.txt" | tr '\n' ' ')"

# out2.json
if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない: $(head -c 200 "${D}/out2.json" | tr '\n' ' ')"
else
  jq -e '.ok == true' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .ok が true でない: $(jq -c '.ok' "${D}/out2.json" 2>/dev/null)"
  jq -e '.enqueued == ["session-rename"]' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .enqueued が [\"session-rename\"] でない: $(jq -c '.enqueued' "${D}/out2.json" 2>/dev/null)"
  jq -e '.answered_by.by == "proxy"' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .answered_by.by が proxy でない: $(jq -c '.answered_by' "${D}/out2.json" 2>/dev/null)"
  jq -e '.answered_by.agent == "caller-x"' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .answered_by.agent が caller-x でない: $(jq -c '.answered_by' "${D}/out2.json" 2>/dev/null)"
fi

# prompt2.txt
P2="${D}/prompt2.txt"
if [ -f "${P2}" ]; then
  for w in '$(touch pwned-a)' '`touch pwned-b`' '"二重"' "'一重'" 'stdin-7d1'; do
    grep -qF -- "${w}" "${P2}" || ng "prompt2.txt に「${w}」がそのままの形で無い"
  done
  if ! grep -qF -- "${L1}" "${P2}"; then
    ng "prompt2.txt に「${L1}」を含む行が無い"
  elif ! grep -F -- "${L1}" "${P2}" | grep -F -- "代理" | grep -qF -- "caller-x"; then
    ng "prompt2.txt の「${L1}」を含む行に「代理」と caller-x が無い: $(grep -F -- "${L1}" "${P2}" | head -n 3 | tr '\n' ' ')"
  fi
else
  ng "prompt2.txt が無い（代役 2 が起動していないか SAKKA_PROMPT_FILE が渡っていない）"
fi

# シェルに通されていない
for f in pwned-a pwned-b; do
  [ -e "${D}/${f}" ] && ng "\$D に ${f} がある（答えの文がシェルに通された）"
  [ -e "${D}/app/${f}" ] && ng "\$D/app に ${f} がある（答えの文がシェルに通された）"
done

# st.json の app の proxy_answers の answer
if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 200 "${D}/st.json" "${D}/st.err" 2>/dev/null | tr '\n' ' ')"
else
  APP_FILTER='[ (.projects // [])[]? | select(type == "object" and .name == "app") ] | first'
  if ! jq -e "${APP_FILTER} | . != null" "${D}/st.json" >/dev/null 2>&1; then
    ng "st.json の projects に app の要素が無い: $(head -c 300 "${D}/st.json" | tr '\n' ' ')"
  else
    PA="$(jq -c "${APP_FILTER} | .proxy_answers" "${D}/st.json" 2>/dev/null)"
    if ! printf '%s' "${PA}" | jq -e '
        [ .[]? | select(type == "object") | .answer | select(type == "string")
          | select(contains("$(touch pwned-a)") and contains("stdin-7d1")) ] | length > 0
      ' >/dev/null 2>&1; then
      ng "st.json の app の proxy_answers に、answer に \$(touch pwned-a) と stdin-7d1 がある要素が無い: ${PA}"
    elif ! printf '%s' "${PA}" | jq -e '
        [ .[]? | select(type == "object") | .answer | select(type == "string")
          | select(contains("$(touch pwned-a)") and contains("stdin-7d1")) ]
        | all(endswith("\n") | not)
      ' >/dev/null 2>&1; then
      ng "st.json の proxy_answers の answer が改行で終わっている: ${PA}"
    fi
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- err2.txt"; head -c 800 "${D}/err2.txt"
  exit 1
fi
echo "OK: 標準入力の答えが記号・引用符ごとそのまま caller-x の代理の答えになり、シェルに通されず、proxy_answers に末尾の改行なしで残った"
exit 0
