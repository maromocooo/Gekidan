#!/usr/bin/env bash
# daihon-check: enqueue-when-ready/s3-c2
# def-hash: sha256:2661ed8bc36c22323d8054a7ef6dac2939fe1860102760ac00b0184d556ea87e
# 質問が残った行と、「読んでから入れる」設定のときの行は待つ行にならず、待つ役も起きない。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
# 準備 G と代役は、目印の無いシェルを前提にしている。目印があれば外さずに終わる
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

# 準備 G（gekidan は自分用の置き場 .tmp/gekidan-target でビルドする。ルートの target には書かない）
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
  *) echo "NG: gekidan の置き場が .tmp/gekidan-target でない"; exit 1 ;;
esac
if [ ! -x "${G}" ]; then
  echo "NG: .tmp/gekidan-target に gekidan ができていない"
  exit 1
fi
D="$(mktemp -d)"
PIDS=""
add_pid() {
  case "${1:-}" in
    ''|*[!0-9]*) ;;
    *) PIDS="${PIDS} $1" ;;
  esac
}
cleanup() {
  # 思いがけず起きた待つ役があれば、記録にある pid も止める
  if [ -d "${D}/home" ]; then
    for f in $(find "${D}/home" -name '*.json' 2>/dev/null); do
      add_pid "$(jq -r 'if type == "object" and (.pid | type) == "number" then .pid else empty end' "${f}" 2>/dev/null)"
    done
  fi
  for p in ${PIDS}; do
    kill "${p}" 2>/dev/null
  done
  rm -rf "${D}"
}
trap cleanup EXIT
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

# 詳細（gekidan-ask の s1-c1 の代役が足すもの）
cat > "${D}/detail.sh" <<EOF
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
EOF

# gekidan-ask の s2-c1 の代役（行と詳細を足し、質問を 1 つ出す）
{
  cat "${D}/detail.sh"
  cat <<'EOF'
cat <<'EOQ'
セッションの名前を変えるシナリオを足しました。

```sakka-questions
[{"question": "名前に使える文字を絞りますか？", "recommend": "英数字とハイフンに絞る", "reason": "コマンドの引数で扱いやすい"}]
```
EOQ
EOF
} > "${D}/agent.sh"

# s1-c1 の代役（行と詳細を足し、承認済みのペルソナ solo-dev の末尾に 1 行足す）
{
  cat "${D}/detail.sh"
  printf '%s\n' "printf '%s\n' '- 試しで足した 1 行' >> daihon/personas/solo-dev.md"
} > "${D}/agent-p.sh"

# 1 回目: 質問が残る頼み
GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
add_pid "$(jq -r '.enqueue_wait.waiter_pid? // empty' "${D}/out1.json" 2>/dev/null)"

# 「読んでから入れる」設定を書き、1 つ戻す
if ! { mkdir -p "${GEKIDAN_HOME}" && printf '{"enqueue":"review"}\n' > "${GEKIDAN_HOME}/config.json"; }; then
  echo "NG: \$GEKIDAN_HOME/config.json に review の設定を書けなかった"
  exit 1
fi
if ! git -C "${D}/app" reset -q --hard HEAD~1; then
  echo "NG: git reset --hard HEAD~1 で戻せなかった"
  exit 1
fi

# 2 回目: ペルソナが変わる頼み（review の設定のまま）
GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-p.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out2.json" 2> "${D}/err2.txt"
code2=$?
add_pid "$(jq -r '.enqueue_wait.waiter_pid? // empty' "${D}/out2.json" 2>/dev/null)"

sleep 2
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"
SEL='(.projects[]? | select(type == "object" and .name == "app"))'
add_pid "$(jq -r "[ ${SEL} | .progress.enqueue_waiter? | .. | numbers ] | first // empty" "${D}/st.json" 2>/dev/null)"

fail=0
ng() { echo "NG: $1"; fail=1; }

# out1.json
if ! jq -e 'type == "object"' "${D}/out1.json" >/dev/null 2>&1; then
  ng "out1.json が JSON として読めない（終了コード ${code1}）: $(head -c 200 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '(.questions | type == "array") and (.questions | length == 1)' "${D}/out1.json" >/dev/null 2>&1 \
    || ng "out1.json の .questions が 1 個でない: $(jq -c '.questions' "${D}/out1.json" 2>/dev/null)"
  jq -e 'has("enqueue_wait") and .enqueue_wait == null' "${D}/out1.json" >/dev/null 2>&1 \
    || ng "out1.json の .enqueue_wait が null でない（項目が無いか値がある）: $(jq -c '.enqueue_wait' "${D}/out1.json" 2>/dev/null)"
fi

# out2.json
if ! jq -e 'type == "object"' "${D}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない（終了コード ${code2}）: $(head -c 200 "${D}/out2.json" "${D}/err2.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '(.not_enqueued | type == "array") and any(.not_enqueued[]; type == "object" and .scenario == "session-rename")' "${D}/out2.json" >/dev/null 2>&1 \
    || ng "out2.json の .not_enqueued に scenario が session-rename の要素が無い: $(jq -c '.not_enqueued' "${D}/out2.json" 2>/dev/null)"
  jq -e 'has("enqueue_wait") and .enqueue_wait == null' "${D}/out2.json" >/dev/null 2>&1 \
    || ng "out2.json の .enqueue_wait が null でない（項目が無いか値がある）: $(jq -c '.enqueue_wait' "${D}/out2.json" 2>/dev/null)"
fi

# st.json
if ! jq -e 'type == "object"' "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 200 "${D}/st.json" "${D}/st.err" 2>/dev/null | tr '\n' ' ')"
elif ! jq -e "[ ${SEL} ] | length > 0" "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json に app の要素が無い: $(head -c 300 "${D}/st.json" | tr '\n' ' ')"
else
  jq -e "[ ${SEL} | .progress.enqueue_waiting ] | length > 0 and all(. == [])" "${D}/st.json" >/dev/null 2>&1 \
    || ng "st.json の app の progress.enqueue_waiting が空の配列でない: $(jq -c "[ ${SEL} | .progress.enqueue_waiting ]" "${D}/st.json" 2>/dev/null)"
  jq -e "[ ${SEL} | .progress | (type == \"object\" and has(\"enqueue_waiter\") and .enqueue_waiter == null) ] | length > 0 and all" "${D}/st.json" >/dev/null 2>&1 \
    || ng "st.json の app の progress.enqueue_waiter が null でない（項目が無いか値がある）: $(jq -c "[ ${SEL} | .progress | if type == \"object\" then (if has(\"enqueue_waiter\") then .enqueue_waiter else \"(項目なし)\" end) else . end ]" "${D}/st.json" 2>/dev/null)"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out1.json"; head -c 800 "${D}/out1.json"; echo
  echo "--- out2.json"; head -c 800 "${D}/out2.json"; echo
  echo "--- err2.txt"; head -c 300 "${D}/err2.txt"; echo
  exit 1
fi
echo "OK: 質問が残った行も、review の設定のときの行も待つ行にならず、待つ役もいない"
exit 0
