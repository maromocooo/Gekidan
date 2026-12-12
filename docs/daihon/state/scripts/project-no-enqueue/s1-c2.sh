#!/usr/bin/env bash
# daihon-check: project-no-enqueue/s1-c2
# def-hash: sha256:6789201d65b8b75070560f3b1e72fc271aa28448ad75cd035fc8dbe90fb13931
# 全体の設定が review でも、プロジェクトの now が先に効いて頼みが入る。default に戻すと全体の設定に従う。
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

# 全体の設定を「入れない」にして、プロジェクトでは「すぐ入れる」を選ぶ
mkdir -p "${GEKIDAN_HOME}"
printf '{"enqueue":"review"}\n' > "${GEKIDAN_HOME}/config.json"
"${G}" project set app --enqueue now > "${D}/set.out" 2>&1

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/ask.err"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

# プロジェクトの設定を消す
"${G}" project set app --enqueue default > "${D}/def.out" 2>&1; echo "exit=$?" > "${D}/def.exit"
"${G}" project list --json > "${D}/list.json" 2> "${D}/list.err"
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

# out.json
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(snip "${D}/out.json" "${D}/ask.err") / set: $(snip "${D}/set.out")"
else
  jq -e '.enqueued == ["session-rename"]' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueued が [\"session-rename\"] でない: $(jq -c '.enqueued' "${D}/out.json" | head -c 300)"
  jq -e '.enqueue_mode == "now"' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueue_mode が now でない: $(jq -c '.enqueue_mode' "${D}/out.json")"
  jq -e '.enqueue_source == "project"' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueue_source が project でない: $(jq -c '.enqueue_source' "${D}/out.json")"
fi

# q.json に session-rename の項目があり、入った理由が build
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(snip "${D}/q.json" "${D}/q.err")"
else
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-rename")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に、入った理由が build（作る）の session-rename の項目が無い: $(snip "${D}/q.json")"
fi

# def.exit
d_exit="$(head -n 1 "${D}/def.exit")"
[ "${d_exit}" = "exit=0" ] || ng "gekidan project set app --enqueue default の終了コードが 0 でない（${d_exit}）: $(snip "${D}/def.out")"

# list.json の app の要素の .enqueue が null
if ! jq -e . "${D}/list.json" >/dev/null 2>&1; then
  ng "list.json が JSON として読めない: $(snip "${D}/list.json" "${D}/list.err")"
else
  jq -e '[.projects[]? | select(type == "object" and .name == "app")] as $a | ($a | length > 0) and ($a | all(has("enqueue") and .enqueue == null))' "${D}/list.json" >/dev/null 2>&1 \
    || ng "list.json の app の要素の .enqueue が null でない: $(jq -c '[.projects[]? | select(.name? == "app")]' "${D}/list.json" 2>/dev/null | head -c 300)"
fi

# st.json の app の要素の .enqueue_mode が review、.enqueue_source が config
SEL='(.projects[]? | select(type == "object" and .name == "app"))'
if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(snip "${D}/st.json" "${D}/st.err")"
else
  jq -e "[ ${SEL} ] as \$a | (\$a | length > 0) and (\$a | all(.enqueue_mode == \"review\"))" "${D}/st.json" >/dev/null 2>&1 \
    || ng "st.json の app の要素の .enqueue_mode が review でない: $(jq -c "[ ${SEL} | .enqueue_mode ]" "${D}/st.json" 2>/dev/null | head -c 300)"
  jq -e "[ ${SEL} ] as \$a | (\$a | length > 0) and (\$a | all(.enqueue_source == \"config\"))" "${D}/st.json" >/dev/null 2>&1 \
    || ng "st.json の app の要素の .enqueue_source が config でない: $(jq -c "[ ${SEL} | .enqueue_source ]" "${D}/st.json" 2>/dev/null | head -c 300)"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 全体が review でもプロジェクトの now が先に効いて build で入り、default に戻すと全体の設定（review・config）に従った"
exit 0
