#!/usr/bin/env bash
# daihon-check: gekidan-cancel/s1-c1
# def-hash: sha256:8e7998c6c3ea344ddf2bae111ac5f42bf9266e7f756b3e97b23f469db5c60c1a
# gekidan ask で順番待ちに入った session-rename を、gekidan cancel --session で取り消す。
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

# ファイルの頭を 1 行に縮めて見せる（文字の途中で切れても止まらない）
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

# 代役のエージェント（gekidan-ask の s1-c1 と同じ）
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
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/ask.err"
S="$(jq -r .session "${D}/out.json" 2>/dev/null)"
H="$(git -C "${D}/app" rev-parse HEAD)"
kantoku fix --queue --json --root "${D}/app" > "${D}/q1.json" 2> "${D}/q1.err"

"${G}" cancel app --session "${S}" --json > "${D}/c.json" 2> "${D}/c.err"; echo "exit=$?" > "${D}/c.exit"
kantoku fix --queue --json --root "${D}/app" > "${D}/q2.json" 2> "${D}/q2.err"
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"
"${G}" status > "${D}/st.txt" 2>&1

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ -z "${S}" ] || [ "${S}" = "null" ]; then
  ng "out.json の .session が取れない: $(snip "${D}/out.json" "${D}/ask.err")"
fi

# q1.json に session-rename の項目がある
HAS_SR='[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0'
if ! jq -e . "${D}/q1.json" >/dev/null 2>&1; then
  ng "q1.json が JSON として読めない: $(snip "${D}/q1.json" "${D}/q1.err")"
else
  jq -e "${HAS_SR}" "${D}/q1.json" >/dev/null 2>&1 \
    || ng "q1.json に session-rename の項目が無い: $(snip "${D}/q1.json")"
fi

# c.exit と c.json
c_exit="$(head -n 1 "${D}/c.exit")"
[ "${c_exit}" = "exit=0" ] || ng "gekidan cancel の終了コードが 0 でない（${c_exit}）: $(snip "${D}/c.err")"
if ! jq -e . "${D}/c.json" >/dev/null 2>&1; then
  ng "c.json が JSON として読めない: $(snip "${D}/c.json" "${D}/c.err")"
else
  jq -e '.ok == true' "${D}/c.json" >/dev/null 2>&1 || ng "c.json の .ok が true でない: $(jq -c '.ok' "${D}/c.json")"
  jq -e --arg s "${S}" '.session == $s' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .session が問答の id（${S}）でない: $(jq -c '.session' "${D}/c.json")"
  jq -e 'any(.cancelled[]?; type == "object" and .scenario? == "session-rename" and .from? == "queue")' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .cancelled に scenario が session-rename で from が queue の要素が無い: $(jq -c '.cancelled' "${D}/c.json" | head -c 300)"
  jq -e '.not_cancelled == []' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .not_cancelled が空の配列でない: $(jq -c '.not_cancelled' "${D}/c.json" | head -c 300)"
fi

# q2.json に session-rename の項目が無い
if ! jq -e . "${D}/q2.json" >/dev/null 2>&1; then
  ng "q2.json が JSON として読めない: $(snip "${D}/q2.json" "${D}/q2.err")"
else
  if jq -e "${HAS_SR}" "${D}/q2.json" >/dev/null 2>&1; then
    ng "q2.json に session-rename の項目が残っている: $(snip "${D}/q2.json")"
  fi
fi

# st.json の app の要素
if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(snip "${D}/st.json" "${D}/st.err")"
else
  jq '[ .. | objects | select(.name? == "app" and (has("progress") or has("enqueue_ready"))) ][0] // "MISSING"' "${D}/st.json" > "${D}/app.json" 2>/dev/null
  if ! jq -e 'type == "object"' "${D}/app.json" >/dev/null 2>&1; then
    ng "st.json に app の要素が無い: $(snip "${D}/st.json")"
  else
    jq -e --arg s "${S}" 'any(.progress.cancelled[]?; type == "object" and .session? == $s and any(.scenarios[]?; . == "session-rename"))' "${D}/app.json" >/dev/null 2>&1 \
      || ng "st.json の app の progress.cancelled に、session が ${S} で scenarios に session-rename がある要素が無い: $(jq -c '.progress.cancelled // "MISSING"' "${D}/app.json" | head -c 300)"
    if jq -e '[ (.enqueue_ready? // []), (.progress.enqueue_ready? // []) | .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "${D}/app.json" >/dev/null 2>&1; then
      ng "st.json の app の enqueue_ready に session-rename の要素がある: $(jq -c '.enqueue_ready // .progress.enqueue_ready' "${D}/app.json" | head -c 300)"
    fi
  fi
fi

# st.txt に「取り消した」と session-rename を含む行
if ! grep -F -- '取り消した' "${D}/st.txt" | grep -qF -- 'session-rename'; then
  ng "st.txt に「取り消した」と session-rename を含む行が無い: $(snip "${D}/st.txt")"
fi

# HEAD が変わらず、行が残っている
H2="$(git -C "${D}/app" rev-parse HEAD)"
[ "${H2}" = "${H}" ] || ng "取り消しのあとで HEAD が変わった（${H} → ${H2}）"
grep -qF -- 'session-rename' "${D}/app/daihon/scenarios.md" || ng "daihon/scenarios.md に session-rename の行が残っていない"

if [ -f "${D}/calls" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "代役の起動が 1 回でない（${n} 回）"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: gekidan cancel --session で session-rename が順番待ちから外れ、行と commit は残った"
exit 0
