#!/usr/bin/env bash
# daihon-check: proxy-answer-choice/s2-c1
# def-hash: sha256:70fac8b9cdab7b71307e3a66b449c3cf2aaefb16e576a3ae57d4ffcbc4c1da02
# 頼んだ回で足した行・変えたペルソナが、質問に答えたあとも gekidan status の changes に残る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、このチェックは確かめられない"
  exit 77
fi
# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
for c in jq git cargo awk; do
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
# 入口が裏で起こした待つ役（gekidan __enqueue-wait / __hold-wait）を、終わる前に止めてから消す
cleanup() {
  pids=""
  for w in $(find "${D}/home" -name .waiter.json 2>/dev/null); do
    p="$(jq -r '.pid // empty' "${w}" 2>/dev/null)"
    [ -n "${p}" ] && pids="${pids} ${p}"
  done
  p="$(jq -r '[ .. | objects | .enqueue_waiter? | numbers ][]' "${D}/st.json" 2>/dev/null)"
  pids="${pids} ${p}"
  for p in ${pids}; do
    case "$(ps -o command= -p "${p}" 2>/dev/null)" in
      *"${G}"*__enqueue-wait*|*"${G}"*__hold-wait*) kill "${p}" 2>/dev/null ;;
    esac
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

# 代役 agent-p（gekidan-ask の s2-c1 の動き＋ペルソナの前提知識の末尾に 1 行足す）
cat > "${D}/agent-p.sh" <<EOF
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
awk -v add='- セッションの名前は短くつける' '
  function flush() { if (insec) { print add; insec = 0 } for (i = 1; i <= nb; i++) print ""; nb = 0 }
  /^## / { if (insec) flush(); else { for (i = 1; i <= nb; i++) print ""; nb = 0 } print; if (\$0 == "## 前提知識") insec = 1; next }
  /^[[:space:]]*\$/ { nb++; next }
  { for (i = 1; i <= nb; i++) print ""; nb = 0; print }
  END { flush() }
' daihon/personas/solo-dev.md > daihon/personas/solo-dev.md.new && mv daihon/personas/solo-dev.md.new daihon/personas/solo-dev.md
cat <<'EOQ'
セッションの名前を変えるシナリオを足し、ペルソナに前提知識を 1 行足しました。

\`\`\`sakka-questions
[{"question": "名前に使える文字を絞りますか？", "recommend": "英数字とハイフンに絞る", "reason": "コマンドの引数で扱いやすい"}]
\`\`\`
EOQ
EOF

# 代役 agent3（session-rename に r2 と、それを覆う [auto] のチェックを足す。質問は出さない）
cat > "${D}/agent3.sh" <<EOF
echo call >> "${D}/calls3"
awk '{ print } /^- r1:/ { print "- r2: 名前を変えたら、古い名前では開けない" }' daihon/scenarios/session-rename.md > daihon/scenarios/session-rename.md.new && mv daihon/scenarios/session-rename.md.new daihon/scenarios/session-rename.md
cat >> daihon/scenarios/session-rename.md <<'EOS'
- [auto] s1-c2: \`sample-cli init demo\` のあと \`sample-cli rename demo demo2\` と \`sample-cli open demo\` を実行する → 終了コードが 0 でない
  - covers: r2
EOS
echo "答えを受け取り、要件 r2 とチェックを足しました。"
EOF

fail=0
ng() { echo "NG: $1"; fail=1; }

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-p.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

# 答える（目印の無いシェル）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent3.sh" "${G}" answer app --id "${Q}" --yes --json > "${D}/out2.json" 2> "${D}/err2.txt"
code=$?
echo "exit=${code}"
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"
"${G}" status > "${D}/st.txt" 2> "${D}/st.txt.err"

[ "${code}" = "0" ] || ng "gekidan answer の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/out2.json" "${D}/err2.txt" 2>/dev/null | tr '\n' ' ')"

# st.json の app の要素の changes
if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 300 "${D}/st.json" "${D}/st.err" 2>/dev/null | tr '\n' ' ')"
else
  # app の要素を探す（配列のどこにあっても、name / project が app のオブジェクト）
  jq -c '[ .. | objects | select((.name? == "app" or .project? == "app") and has("changes")) ][0] // empty' "${D}/st.json" > "${D}/app.json" 2>/dev/null
  if [ ! -s "${D}/app.json" ]; then
    ng "st.json に changes を持つ app の要素が無い: $(head -c 400 "${D}/st.json" | tr '\n' ' ')"
  else
    ch="$(jq -c '.changes' "${D}/app.json")"
    jq -e '.changes | type == "array"' "${D}/app.json" >/dev/null 2>&1 || ng "app の changes が配列でない: ${ch}"
    jq -e 'any(.changes[]?; type == "string" and startswith("+ session-rename"))' "${D}/app.json" >/dev/null 2>&1 \
      || ng "app の changes に「+ session-rename」で始まる要素が無い: ${ch}"
    jq -e 'any(.changes[]?; type == "string" and startswith("~ session-rename"))' "${D}/app.json" >/dev/null 2>&1 \
      || ng "app の changes に「~ session-rename」で始まる要素が無い: ${ch}"
    jq -e 'any(.changes[]?; type == "string" and contains("@solo-dev"))' "${D}/app.json" >/dev/null 2>&1 \
      || ng "app の changes に「@solo-dev」を含む要素（ペルソナを変えた行）が無い: ${ch}"
    jq -e '(.changes | length) == (.changes | unique | length)' "${D}/app.json" >/dev/null 2>&1 \
      || ng "app の changes に同じ文字列の要素が 2 つ以上ある: ${ch}"
  fi
fi

# st.txt
if [ ! -s "${D}/st.txt" ]; then
  ng "st.txt が空: $(head -c 300 "${D}/st.txt.err" | tr '\n' ' ')"
else
  grep -qF -- "+ session-rename" "${D}/st.txt" || ng "st.txt に「+ session-rename」を含む行が無い"
  grep -qF -- "@solo-dev" "${D}/st.txt" || ng "st.txt に「@solo-dev」を含む行が無い"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- st.txt"; head -c 1500 "${D}/st.txt"
  echo "--- err2.txt"; head -c 500 "${D}/err2.txt"
  exit 1
fi
echo "OK: 答えたあとも changes に + session-rename・~ session-rename・@solo-dev の行が重なりなく残り、st.txt にも出た"
exit 0
