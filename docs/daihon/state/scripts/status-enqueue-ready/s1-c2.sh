#!/usr/bin/env bash
# daihon-check: status-enqueue-ready/s1-c2
# def-hash: sha256:c8db7dafacd71413749fb898e7be5b18610022abef79eb7dbc5bb7eaf45156b8
# enqueue_ready の session-rename の next をそのまま実行すると、作る（build）理由で修正ループの順番待ちに入り、
# 次の gekidan status では enqueue_ready から消えて progress の順番待ちに出る。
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
"${G}" status --json > "${D}/st2.json" 2> "${D}/st2.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

# app の要素を取り出す
app_of() {
  jq '[ .. | objects | select(.name? == "app" and (has("enqueue_ready") or has("progress") or has("waiting"))) ][0] // "MISSING"' "$1" 2>/dev/null
}

# st2.json の app の要素の enqueue_ready から session-rename の next を取り出す
if ! jq -e . "${D}/st2.json" >/dev/null 2>&1; then
  echo "NG: st2.json が JSON として読めない: $(head -c 300 "${D}/st2.json" "${D}/st2.err" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
  exit 1
fi
app_of "${D}/st2.json" > "${D}/a2.json"
NEXT="$(jq -r '(.enqueue_ready? // []) | if type == "array" then [ .[] | objects | select(.scenario? == "session-rename") ][0].next // "" else "" end | tostring' "${D}/a2.json" 2>/dev/null)"
if [ -z "${NEXT}" ]; then
  echo "NG: st2.json の app の要素の enqueue_ready に session-rename の要素の next が無いので、入れるコマンドを実行できない: $(jq -c '.enqueue_ready? // "enqueue_ready が無い"' "${D}/a2.json" 2>/dev/null | head -c 300)"
  exit 1
fi

# next をそのまま実行する
sh -c "${NEXT}" > "${D}/next.out" 2>&1; echo "exit=$?" > "${D}/exit.txt"
"${G}" status --json > "${D}/st3.json" 2> "${D}/st3.err"
kantoku fix --queue --json --root "${D}/app" > "${D}/q2.json" 2> "${D}/q2.err"

# exit=0
grep -qx 'exit=0' "${D}/exit.txt" \
  || ng "next（${NEXT}）を実行した終了コードが 0 でない（$(cat "${D}/exit.txt")）: $(head -c 300 "${D}/next.out" | LC_ALL=C tr '\n' ' ')"

# q2.json に session-rename の項目があり、入った理由が build
if ! jq -e . "${D}/q2.json" >/dev/null 2>&1; then
  ng "q2.json が JSON として読めない: $(head -c 300 "${D}/q2.json" "${D}/q2.err" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
else
  items="$(jq -c '[ .. | objects | select(.scenario? == "session-rename") ]' "${D}/q2.json")"
  if [ "${items}" = "[]" ]; then
    ng "q2.json に session-rename の項目が無い: $(head -c 300 "${D}/q2.json" | LC_ALL=C tr '\n' ' ')"
  else
    printf '%s' "${items}" | jq -e 'any(.[]; .reason? == "build" or .reason? == "作る")' >/dev/null 2>&1 \
      || ng "q2.json の session-rename の項目の入った理由が build（作る）でない: $(printf '%s' "${items}" | head -c 300)"
  fi
fi

# st3.json: enqueue_ready に session-rename が無く、progress の修正ループの順番待ちに session-rename がある
if ! jq -e . "${D}/st3.json" >/dev/null 2>&1; then
  ng "st3.json が JSON として読めない: $(head -c 300 "${D}/st3.json" "${D}/st3.err" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
else
  app_of "${D}/st3.json" > "${D}/a3.json"
  if ! jq -e '(.enqueue_ready? | type) == "array"' "${D}/a3.json" >/dev/null 2>&1; then
    ng "st3.json の app の要素に enqueue_ready（配列）が無い: $(jq -c '.enqueue_ready?' "${D}/a3.json" 2>/dev/null | head -c 200)"
  else
    jq -e 'all(.enqueue_ready[]; (objects | .scenario?) != "session-rename")' "${D}/a3.json" >/dev/null 2>&1 \
      || ng "入れたあとの st3.json の enqueue_ready に session-rename の要素がまだある: $(jq -c '.enqueue_ready' "${D}/a3.json" | head -c 300)"
  fi
  jq -e '[ (.progress?.fix_queue? // []) | .[]? | if type == "string" then . else (.scenario? // empty) end | select(. == "session-rename") ] | length > 0' "${D}/a3.json" >/dev/null 2>&1 \
    || ng "st3.json の app の progress の修正ループの順番待ち（fix_queue）に session-rename が無い: $(jq -c '.progress?.fix_queue?' "${D}/a3.json" 2>/dev/null | head -c 300)"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- next: ${NEXT}"
  echo "--- next の出力"; head -c 400 "${D}/next.out"; echo
  exit 1
fi
echo "OK: enqueue_ready の next を実行すると session-rename が作る理由で順番待ちに入り、enqueue_ready から消えて fix_queue に出た"
exit 0
