#!/usr/bin/env bash
# daihon-check: project-no-enqueue/s1-c1
# def-hash: sha256:dc5ab4ceb4f3ec85e0f2badec847400a544f481f351879e31046fa834fcd9efd
# プロジェクトごとに --enqueue review を選ぶと、gekidan ask が行を順番待ちに入れず、入れるコマンドを返す。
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

# プロジェクトごとに「入れない」を選ぶ
"${G}" project set app --enqueue review > "${D}/set.out" 2>&1; echo "exit=$?" > "${D}/set.exit"
"${G}" project list --json > "${D}/list.json" 2> "${D}/list.err"
"${G}" project list > "${D}/list.txt" 2>&1

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/ask.err"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

git -C "${D}/app" reset -q --hard HEAD~1
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" > "${D}/out.txt" 2> "${D}/ask2.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

# set.exit
s_exit="$(head -n 1 "${D}/set.exit")"
[ "${s_exit}" = "exit=0" ] || ng "gekidan project set app --enqueue review の終了コードが 0 でない（${s_exit}）: $(snip "${D}/set.out")"

# list.json の app の要素の .enqueue が review
if ! jq -e . "${D}/list.json" >/dev/null 2>&1; then
  ng "list.json が JSON として読めない: $(snip "${D}/list.json" "${D}/list.err")"
else
  jq -e 'any(.projects[]?; .name? == "app" and .enqueue? == "review")' "${D}/list.json" >/dev/null 2>&1 \
    || ng "list.json の .projects の app の要素の .enqueue が review でない: $(jq -c '[.projects[]? | select(.name? == "app")]' "${D}/list.json" 2>/dev/null | head -c 300)"
fi

# list.txt の app の行に review
if ! grep -E -- '(^|[^[:alnum:]_-])app([^[:alnum:]_-]|$)' "${D}/list.txt" | grep -qF -- 'review'; then
  ng "list.txt の app の行に review が無い: $(snip "${D}/list.txt")"
fi

# out.json
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(snip "${D}/out.json" "${D}/ask.err")"
else
  jq -e '.ok == true' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .ok が true でない: $(jq -c '.ok' "${D}/out.json")"
  jq -e '.enqueue_mode == "review"' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueue_mode が review でない: $(jq -c '.enqueue_mode' "${D}/out.json")"
  jq -e '.enqueue_source == "project"' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueue_source が project でない: $(jq -c '.enqueue_source' "${D}/out.json")"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json")"
  jq -e 'has("enqueue_wait") and .enqueue_wait == null' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueue_wait が null でない: $(jq -c '.enqueue_wait' "${D}/out.json" | head -c 300)"
  nq="$(jq -c '[.not_enqueued[]? | select(type == "object" and .scenario? == "session-rename")][0] // "MISSING"' "${D}/out.json")"
  if [ "${nq}" = '"MISSING"' ]; then
    ng "out.json の .not_enqueued に scenario が session-rename の要素が無い: $(jq -c '.not_enqueued' "${D}/out.json" | head -c 300)"
  else
    printf '%s\n' "${nq}" | jq -e '(.reason | type == "string") and (.reason | contains("gekidan project set app --enqueue now"))' >/dev/null 2>&1 \
      || ng "not_enqueued の session-rename の reason に gekidan project set app --enqueue now が無い: $(printf '%s' "${nq}" | head -c 300)"
    want="kantoku fix --enqueue session-rename --root ${D}/app"
    printf '%s\n' "${nq}" | jq -e --arg w "${want}" '.command == $w' >/dev/null 2>&1 \
      || ng "not_enqueued の session-rename の command が「${want}」でない: $(printf '%s' "${nq}" | jq -c '.command' | head -c 300)"
  fi
fi

# q.json に session-rename の項目が無い
HAS_SR='[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0'
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(snip "${D}/q.json" "${D}/q.err")"
elif jq -e "${HAS_SR}" "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json に session-rename の項目がある: $(snip "${D}/q.json")"
fi

# out.txt に kantoku fix --enqueue session-rename を含む行
grep -qF -- 'kantoku fix --enqueue session-rename' "${D}/out.txt" \
  || ng "out.txt に kantoku fix --enqueue session-rename を含む行が無い: $(snip "${D}/out.txt" "${D}/ask2.err")"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: review のプロジェクトでは頼みが順番待ちに入らず、not_enqueued に入れるコマンドが返った"
exit 0
