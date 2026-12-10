#!/usr/bin/env bash
# daihon-check: gekidan-answer-stdin/s1-c2
# def-hash: sha256:a317846d16cd8be96e48cc494cab4e855530f68d8cc5561661da728dc8fe85cf
# 目印の無いシェルで、答えの文をパイプ（--text=-）で渡すと本人の答えになり、
# `-` の 1 文字は答えにならず、session-rename が「作る」で順番待ちに入る。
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

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

# 答える（目印の無いシェル、答えの文はパイプで標準入力から、--text=-）
printf '名前は 40 文字までにする pipe-9c3\n' | SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --text=- --json > "${D}/out2.json" 2> "${D}/err2.txt"
code=$?
echo "exit=${code}"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

[ "${code}" = "0" ] || ng "gekidan answer の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err2.txt" | tr '\n' ' ')"

# out2.json
if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない: $(head -c 200 "${D}/out2.json" | tr '\n' ' ')"
else
  jq -e '.answered_by.by == "owner"' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .answered_by.by が owner でない: $(jq -c '.answered_by' "${D}/out2.json" 2>/dev/null)"
  jq -e '.enqueued == ["session-rename"]' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .enqueued が [\"session-rename\"] でない: $(jq -c '.enqueued' "${D}/out2.json" 2>/dev/null)"
fi

# prompt2.txt
P2="${D}/prompt2.txt"
if [ -f "${P2}" ]; then
  if ! grep -qF -- 'pipe-9c3' "${P2}"; then
    ng "prompt2.txt に pipe-9c3 を含む行が無い"
  else
    if grep -F -- 'pipe-9c3' "${P2}" | grep -qF -- '代理'; then
      ng "prompt2.txt の pipe-9c3 を含む行に「代理」がある: $(grep -F -- 'pipe-9c3' "${P2}" | grep -F -- '代理' | head -n 1)"
    fi
    # pipe-9c3 のあとに、`-` の 1 文字だけの答え（区切りのあとの単独の -）が無い
    if grep -F -- 'pipe-9c3' "${P2}" | sed 's/^.*pipe-9c3//' \
        | grep -qE -- '(^|[[:space:]]|。|、|】|→|:|：)-([[:space:]]|。|$)'; then
      ng "prompt2.txt の pipe-9c3 を含む行に、pipe-9c3 のあとに - の 1 文字だけの答えがある: $(grep -F -- 'pipe-9c3' "${P2}" | head -n 1)"
    fi
  fi
  # 答えが `-` の 1 文字だけの行（答えの印や区切りのあとが - だけで終わる行）が無い
  if grep -qE -- '(】|→|。|:|：)[[:space:]]*-[[:space:]]*$' "${P2}"; then
    ng "prompt2.txt に、答えが - の 1 文字だけの行がある: $(grep -E -- '(】|→|。|:|：)[[:space:]]*-[[:space:]]*$' "${P2}" | head -n 1)"
  fi
else
  ng "prompt2.txt が無い（代役 2 が起動していないか SAKKA_PROMPT_FILE が渡っていない）"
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

if [ "${fail}" -ne 0 ]; then
  echo "--- err2.txt"; head -c 800 "${D}/err2.txt"
  exit 1
fi
echo "OK: パイプで渡した答えが本人の答えとしてそのまま届き、session-rename が build の理由で順番待ちに入った"
exit 0
