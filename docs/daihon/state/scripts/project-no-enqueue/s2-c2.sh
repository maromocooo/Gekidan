#!/usr/bin/env bash
# daihon-check: project-no-enqueue/s2-c2
# def-hash: sha256:6e1bc227f30d3c5d8c219a9bce6e47aa5111bf0f0b895add7e5c6e165801fd58
# review のプロジェクトでは、gekidan answer で質問が片づいても行を順番待ちに入れず、入れるコマンドを返す。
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

# ファイルの頭を 1 行に縮めて見せる
snip() { cat "$@" 2>/dev/null | head -c 300 | LC_ALL=C tr '\n' ' '; }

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
if [ ! -x "${G}" ]; then
  echo "NG: gekidan ができていない（${G}）"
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
  echo "NG: gekidan project add が失敗した: $(snip "${D}/add.txt")"
  exit 1
fi

# 代役 1（gekidan-answer の s1-c1 と同じ: session-rename の行と詳細を足し、質問を 1 つ出す）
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

# 代役 2（gekidan-answer の s1-c1 と同じ: 台本は変えず、質問を出さない）
cat > "${D}/agent2.sh" <<EOF
echo call >> "${D}/calls2"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt2.txt"
echo "答えを受け取りました。台本はこのままにします。"
EOF

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id が無い: $(snip "${D}/out1.json" "${D}/err1.txt")"
  exit 1
fi

# プロジェクトごとに「入れない」を選んでから答える
"${G}" project set app --enqueue review > "${D}/set.out" 2>&1
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --yes --json > "${D}/out2.json" 2> "${D}/err2.txt"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない: $(snip "${D}/out2.json" "${D}/err2.txt" "${D}/set.out")"
else
  jq -e '.ok == true' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .ok が true でない: $(jq -c '.ok' "${D}/out2.json")"
  jq -e '.questions == []' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .questions が空の配列でない: $(jq -c '.questions' "${D}/out2.json" | head -c 300)"
  jq -e '.enqueued == []' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out2.json")"
  jq -e '.enqueue_mode == "review"' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .enqueue_mode が review でない: $(jq -c '.enqueue_mode' "${D}/out2.json")（project set の出力: $(snip "${D}/set.out")）"
  jq -e '.enqueue_source == "project"' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .enqueue_source が project でない: $(jq -c '.enqueue_source' "${D}/out2.json")"
  jq -e 'has("enqueue_wait") and .enqueue_wait == null' "${D}/out2.json" >/dev/null 2>&1 || ng "out2.json の .enqueue_wait が null でない: $(jq -c '.enqueue_wait' "${D}/out2.json" | head -c 300)"
  nq="$(jq -c '[.not_enqueued[]? | select(type == "object" and .scenario? == "session-rename")] // []' "${D}/out2.json")"
  if [ "$(printf '%s' "${nq}" | jq 'length')" = "0" ]; then
    ng "out2.json の .not_enqueued に scenario が session-rename の要素が無い: $(jq -c '.not_enqueued' "${D}/out2.json" | head -c 300)"
  else
    printf '%s\n' "${nq}" | jq -e 'any(.[]; (.command | type == "string") and (.command | contains("kantoku fix --enqueue session-rename")))' >/dev/null 2>&1 \
      || ng "not_enqueued の session-rename の command に kantoku fix --enqueue session-rename が無い: $(printf '%s' "${nq}" | head -c 300)"
  fi
fi

# q.json に session-rename の項目が無い
HAS_SR='[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0'
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(snip "${D}/q.json" "${D}/q.err")"
elif jq -e "${HAS_SR}" "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json に session-rename の項目がある: $(snip "${D}/q.json")"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: review のプロジェクトでは答えのあとも行が順番待ちに入らず、not_enqueued に入れるコマンドが返った"
exit 0
