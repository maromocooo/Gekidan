#!/usr/bin/env bash
# daihon-check: gekidan-ask/s3-c1
# def-hash: sha256:3904fd51ecf19d141888abe6ac818476d9df56664b8118c240f0b6ec3558a6ea
# config.json の enqueue が review のとき、gekidan ask は session-rename を順番待ちに入れず、入れるときのコマンドを返す。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
# 中から呼ばれた印があると gekidan ask は断るので、印の無いシェルが要る（外さずに終わる）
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

# 読んでから入れる設定
mkdir -p "${GEKIDAN_HOME}" && printf '{"enqueue":"review"}\n' > "${GEKIDAN_HOME}/config.json"

# 代役のエージェント（s1-c1 の動き）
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

# 1 回目（--json）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/err1.txt"
code1=$?

# 2 回目（--json なし）。前に 1 つ戻す
git -C "${D}/app" reset -q --hard HEAD~1
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" > "${D}/out.txt" 2> "${D}/err2.txt"
code2=$?

kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（終了コード ${code1}）: $(head -c 200 "${D}/out.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '(.changes | type == "array") and any(.changes[]; type == "string" and startswith("+ session-rename"))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .changes に「+ session-rename」で始まる要素が無い: $(jq -c '.changes' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
  jq -e '(.not_enqueued | type == "array") and any(.not_enqueued[]; .scenario == "session-rename" and ((.reason // "") | type == "string" and contains("読んで")))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .not_enqueued に、scenario が session-rename で reason に「読んで」がある要素が無い: $(jq -c '.not_enqueued' "${D}/out.json" 2>/dev/null)"
fi

# q.json に session-rename の項目が無い
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
elif jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json に session-rename の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

# out.txt: + session-rename で始まる行と kantoku fix --enqueue session-rename がある
if [ ! -s "${D}/out.txt" ]; then
  ng "out.txt が空（終了コード ${code2}）: $(head -c 300 "${D}/err2.txt" | tr '\n' ' ')"
else
  grep -q '^+ session-rename' "${D}/out.txt" || ng "out.txt に「+ session-rename」で始まる行が無い"
  grep -qF -- "kantoku fix --enqueue session-rename" "${D}/out.txt" || ng "out.txt に「kantoku fix --enqueue session-rename」が無い"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt"; head -c 1500 "${D}/out.txt"
  echo "--- err1.txt"; head -c 500 "${D}/err1.txt"
  echo "--- err2.txt"; head -c 500 "${D}/err2.txt"
  exit 1
fi
echo "OK: 読んでから入れる設定なので session-rename は順番待ちに入らず、入れるときのコマンドが返った"
exit 0
