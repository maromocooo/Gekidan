#!/usr/bin/env bash
# daihon-check: status-enqueue-ready/s1-c1
# def-hash: sha256:ef0a0e35b9d7ffe24192549f69072501a15ca06667da4701b5947e5057d8d63f
# 入口が自分では入れない設定（enqueue: review）で、頼んで足した行に答えて質問が残らなくなると、
# gekidan status の enqueue_ready に入れるコマンドつきで出る。status は何も書き換えず、順番待ちにも入れない。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
# 答えるところは目印の無いシェルが要る。目印があれば外さずに終わる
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
  echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | LC_ALL=C tr '\n' ' ')"
  exit 1
fi

# 入口が自分では入れない設定
mkdir -p "${GEKIDAN_HOME}" && printf '{"enqueue":"review"}\n' > "${GEKIDAN_HOME}/config.json"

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

# 代役 2（gekidan-answer の s1-c1: 台本は変えず、質問を出さない）
cat > "${D}/agent2.sh" <<EOF
echo call >> "${D}/calls2"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt2.txt"
echo "答えを受け取りました。台本はこのままにします。"
EOF

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
  exit 1
fi
"${G}" status --json > "${D}/st1.json" 2> "${D}/st1.err"

# 答える（目印の無いシェル）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --yes --json > "${D}/out2.json" 2> "${D}/err2.txt"
git -C "${D}/app" status --porcelain > "${D}/g1.txt" 2>&1
"${G}" status --json > "${D}/st2.json" 2> "${D}/st2.err"
"${G}" status > "${D}/st2.txt" 2> "${D}/st2t.err"
git -C "${D}/app" status --porcelain > "${D}/g2.txt" 2>&1
kantoku fix --queue --json --root "${D}/app" > "${D}/q1.json" 2> "${D}/q1.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

# app の要素の enqueue_ready を取り出す
ready_of() {
  jq '[ .. | objects | select(.name? == "app" and has("enqueue_ready")) ][0].enqueue_ready // "MISSING"' "$1" 2>/dev/null
}

# st1.json: enqueue_ready は配列で、session-rename が無い
if ! jq -e . "${D}/st1.json" >/dev/null 2>&1; then
  ng "st1.json が JSON として読めない: $(head -c 300 "${D}/st1.json" "${D}/st1.err" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
else
  ready_of "${D}/st1.json" > "${D}/r1.json"
  if ! jq -e 'type == "array"' "${D}/r1.json" >/dev/null 2>&1; then
    ng "st1.json の app の要素の enqueue_ready が配列でない: $(head -c 200 "${D}/r1.json" | LC_ALL=C tr '\n' ' ')"
  else
    jq -e 'all(.[]; .scenario? != "session-rename")' "${D}/r1.json" >/dev/null 2>&1 \
      || ng "質問が残っているのに st1.json の enqueue_ready に session-rename の要素がある: $(head -c 300 "${D}/r1.json" | LC_ALL=C tr '\n' ' ')"
  fi
fi

# out2.json: .enqueued が空の配列
if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない: $(head -c 300 "${D}/out2.json" "${D}/err2.txt" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
else
  jq -e '.enqueued == []' "${D}/out2.json" >/dev/null 2>&1 \
    || ng "out2.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out2.json" 2>/dev/null)"
fi

# st2.json: enqueue_ready に session-rename がちょうど 1 つ、next にコマンドと $D/app の場所。waiting に session-rename が無い
APP="${D}/app"
APP_P="$(cd "${D}/app" && pwd -P)"
if ! jq -e . "${D}/st2.json" >/dev/null 2>&1; then
  ng "st2.json が JSON として読めない: $(head -c 300 "${D}/st2.json" "${D}/st2.err" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
else
  ready_of "${D}/st2.json" > "${D}/r2.json"
  if ! jq -e 'type == "array"' "${D}/r2.json" >/dev/null 2>&1; then
    ng "st2.json の app の要素の enqueue_ready が配列でない: $(head -c 200 "${D}/r2.json" | LC_ALL=C tr '\n' ' ')"
  else
    n="$(jq '[ .[] | select(.scenario? == "session-rename") ] | length' "${D}/r2.json")"
    if [ "${n}" != "1" ]; then
      ng "st2.json の enqueue_ready の session-rename の要素がちょうど 1 つでない（${n} 個）: $(head -c 300 "${D}/r2.json" | LC_ALL=C tr '\n' ' ')"
    else
      NEXT="$(jq -r '[ .[] | select(.scenario? == "session-rename") ][0].next // "" | tostring' "${D}/r2.json")"
      case "${NEXT}" in
        *"kantoku fix --enqueue session-rename --root"*) ;;
        *) ng "session-rename の要素の next に「kantoku fix --enqueue session-rename --root」が無い: ${NEXT}" ;;
      esac
      case "${NEXT}" in
        *"${APP}"*|*"${APP_P}"*) ;;
        *) ng "session-rename の要素の next に \$D/app の場所（${APP}）が無い: ${NEXT}" ;;
      esac
    fi
  fi
  bad="$(jq -c '[ .. | objects | .waiting? | arrays | .[] | objects
                 | select(((.id? // "") | tostring | contains("session-rename"))
                          or ((.summary? // "") | tostring | contains("session-rename"))) ]' "${D}/st2.json" 2>/dev/null)"
  [ "${bad}" = "[]" ] || ng "st2.json の waiting に、id か summary に session-rename を含む要素がある: $(printf '%s' "${bad}" | head -c 300)"
fi

# st2.txt に入れるコマンドがある
grep -qF -- "kantoku fix --enqueue session-rename" "${D}/st2.txt" \
  || ng "st2.txt に「kantoku fix --enqueue session-rename」が無い: $(head -c 400 "${D}/st2.txt" | LC_ALL=C tr '\n' ' ')"

# g1.txt と g2.txt が同じ
cmp -s "${D}/g1.txt" "${D}/g2.txt" \
  || ng "gekidan status の前後で git status --porcelain が変わった: 前「$(LC_ALL=C tr '\n' ' ' < "${D}/g1.txt")」後「$(LC_ALL=C tr '\n' ' ' < "${D}/g2.txt")」"

# q1.json に session-rename の項目が無い
if ! jq -e . "${D}/q1.json" >/dev/null 2>&1; then
  ng "q1.json が JSON として読めない: $(head -c 300 "${D}/q1.json" "${D}/q1.err" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
else
  jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length == 0' "${D}/q1.json" >/dev/null 2>&1 \
    || ng "q1.json に session-rename の項目がある（status か answer が順番待ちに入れた）: $(head -c 300 "${D}/q1.json" | LC_ALL=C tr '\n' ' ')"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- st2.json の app の enqueue_ready"; head -c 800 "${D}/r2.json" 2>/dev/null; echo
  echo "--- err2.txt"; head -c 400 "${D}/err2.txt"
  exit 1
fi
echo "OK: 答えたあと session-rename が enqueue_ready に入れるコマンドつきで出て、status は何も変えず順番待ちにも入れなかった"
exit 0
