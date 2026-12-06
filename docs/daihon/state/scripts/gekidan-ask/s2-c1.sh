#!/usr/bin/env bash
# daihon-check: gekidan-ask/s2-c1
# def-hash: sha256:51854cda7ea785c9a8d4e427cdf05f52e6e29c593aed5d81d900972218815bd7
# 代役が質問を 1 つ残すと、gekidan ask は session-rename を順番待ちに入れず、理由と答えるコマンドを返す。
set -u

# 準備 G と s1-c1 の代役は、目印の無いシェルを前提にしている。目印があれば外さずに終わる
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

# 準備 G
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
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

# 代役のエージェント（s1-c1 の動き＋質問を 1 つ出す）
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

sessions_list() {
  ls "${D}/app/.daihon/sakka/sessions" 2>/dev/null | sort
}

# 1 回目（--json）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/err1.txt"
code1=$?
sessions_list > "${D}/sessions1.txt"

# 2 回目（--json なし）。前に 1 つ戻す
git -C "${D}/app" reset -q --hard HEAD~1
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" > "${D}/out.txt" 2> "${D}/err2.txt"
code2=$?
sessions_list > "${D}/sessions2.txt"

kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

Q='名前に使える文字を絞りますか？'

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（終了コード ${code1}）: $(head -c 200 "${D}/out.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e --arg q "${Q}" '(.questions | type == "array") and (.questions | length == 1) and (.questions[0].question == $q)' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .questions が「${Q}」の 1 個でない: $(jq -c '.questions' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
  jq -e '(.not_enqueued | type == "array") and any(.not_enqueued[]; .scenario == "session-rename" and ((.reason // "") | type == "string" and contains("質問")))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .not_enqueued に、scenario が session-rename で reason に「質問」がある要素が無い: $(jq -c '.not_enqueued' "${D}/out.json" 2>/dev/null)"
fi

# q.json に session-rename の項目が無い
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  if jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "${D}/q.json" >/dev/null 2>&1; then
    ng "q.json に session-rename の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
  fi
fi

# out.txt: 問いと gekidan answer app があり、その行か次の行に問答の id がある
if [ ! -s "${D}/out.txt" ]; then
  ng "out.txt が空（終了コード ${code2}）: $(head -c 300 "${D}/err2.txt" | tr '\n' ' ')"
else
  grep -qF -- "${Q}" "${D}/out.txt" || ng "out.txt に「${Q}」が無い"
  if ! grep -qF -- "gekidan answer app" "${D}/out.txt"; then
    ng "out.txt に「gekidan answer app」が無い"
  else
    # 2 回目の頼みでできた問答の id（記録の置き場に増えたもの）
    sid="$(comm -13 "${D}/sessions1.txt" "${D}/sessions2.txt" | head -n 1)"
    if [ -z "${sid}" ]; then
      ng "2 回目の頼みの問答の id が分からない（.daihon/sakka/sessions に増えたものが無い）"
    else
      found="$(awk -v id="${sid}" '
        index($0, "gekidan answer app") { if (index($0, id)) ok = 1; want = 1; next }
        want { if (index($0, id)) ok = 1; want = 0 }
        END { print (ok ? "yes" : "no") }
      ' "${D}/out.txt")"
      [ "${found}" = "yes" ] || ng "out.txt の「gekidan answer app」の行にも次の行にも問答の id（${sid}）が無い"
    fi
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt"; head -c 1500 "${D}/out.txt"
  echo "--- err1.txt"; head -c 500 "${D}/err1.txt"
  echo "--- err2.txt"; head -c 500 "${D}/err2.txt"
  exit 1
fi
echo "OK: 質問が残ったので session-rename は順番待ちに入らず、理由と gekidan answer app（問答 ${sid}）が返った"
exit 0
