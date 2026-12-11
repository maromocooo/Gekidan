#!/usr/bin/env bash
# daihon-check: gekidan-cancel/s3-c1
# def-hash: sha256:007ecfdbbfcad8bf3f82888aadc3b5b95d29fa545fe0fe5ca4f05262d95c9974
# 質問が残った問答を gekidan cancel --session で取り消すと、from が questions で外れ、
# そのあと gekidan answer は Sakka を呼ばずに断る。gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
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
case "${G}" in
  "${ROOT}/.tmp/gekidan-target/"*) ;;
  *) echo "NG: gekidan の置き場が .tmp/gekidan-target でない（${G}）"; exit 1 ;;
esac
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

# 代役のエージェント（gekidan-ask の s2-c1 と同じ: 行と詳細を足し、質問を 1 つ出す）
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

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/ask.err"
S="$(jq -r .session "${D}/out.json" 2>/dev/null)"
Q="$(jq -r '.questions[0].id' "${D}/out.json" 2>/dev/null)"

"${G}" cancel app --session "${S}" --json > "${D}/c.json" 2> "${D}/c.err"; echo "exit=$?" > "${D}/c.exit"
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" answer app --id "${Q}" --yes --session "${S}" --json > "${D}/a.json" 2> "${D}/a.err"; echo "exit=$?" > "${D}/a.exit"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ -z "${S}" ] || [ "${S}" = "null" ]; then
  ng "out.json の .session が取れない: $(snip "${D}/out.json" "${D}/ask.err")"
fi
if [ -z "${Q}" ] || [ "${Q}" = "null" ]; then
  ng "out.json の .questions[0].id が取れない: $(snip "${D}/out.json" "${D}/ask.err")"
fi

# c.exit と c.json
c_exit="$(head -n 1 "${D}/c.exit")"
[ "${c_exit}" = "exit=0" ] || ng "gekidan cancel の終了コードが 0 でない（${c_exit}）: $(snip "${D}/c.json" "${D}/c.err")"
if ! jq -e . "${D}/c.json" >/dev/null 2>&1; then
  ng "c.json が JSON として読めない: $(snip "${D}/c.json" "${D}/c.err")"
else
  jq -e 'any(.cancelled[]?; type == "object" and .scenario? == "session-rename" and .from? == "questions")' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .cancelled に scenario が session-rename で from が questions の要素が無い: $(jq -c '.cancelled' "${D}/c.json" | head -c 300)"
fi

# a.exit が exit=0 でなく、a.json か a.err に「取り消し」がある
a_exit="$(head -n 1 "${D}/a.exit")"
[ "${a_exit}" != "exit=0" ] || ng "取り消した問答への gekidan answer が 0 で終わった: $(snip "${D}/a.json" "${D}/a.err")"
if ! cat "${D}/a.json" "${D}/a.err" 2>/dev/null | grep -qF -- '取り消し'; then
  ng "a.json にも a.err にも「取り消し」が無い（${a_exit}）: $(snip "${D}/a.json" "${D}/a.err")"
fi

# $D/calls は 1 行のまま
if [ -f "${D}/calls" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "代役の起動が 1 回でない（${n} 回。答えても Sakka を呼ばないはず）"

# q.json に session-rename の項目が無い
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(snip "${D}/q.json" "${D}/q.err")"
else
  if jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "${D}/q.json" >/dev/null 2>&1; then
    ng "q.json に session-rename の項目がある: $(snip "${D}/q.json")"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 質問が残った問答を取り消し（from: questions）、そのあとの answer は Sakka を呼ばずに断った"
exit 0
