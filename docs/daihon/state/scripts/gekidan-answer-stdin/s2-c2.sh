#!/usr/bin/env bash
# daihon-check: gekidan-answer-stdin/s2-c2
# def-hash: sha256:53b33f460d8f881b42931d34071f3aab5756134f2bc64da1dc3f17b6daadd610
# デーモンが回しているあいだに標準入力（--text -）で渡した答えは、文ごと預かられ、
# 回している役が止まったら同じ文で書かせて、session-rename が「作る」で順番待ちに入る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
# 中から呼ばれた印があると gekidan answer は断るので、印の無いシェルが要る（外さずに終わる）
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
P=""
W=""
cleanup() {
  [ -n "${P}" ] && kill "${P}" 2>/dev/null
  case "${W}" in
    ""|*[!0-9]*) ;;
    *) kill "${W}" 2>/dev/null ;;
  esac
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

# 代役 2（起動のたびに calls2 に 1 行足し、プロンプトを写し、台本は変えず、質問を出さない）
cat > "${D}/agent2.sh" <<EOF
echo call >> "${D}/calls2"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt2.txt"
echo "答えを受け取りました。台本はこのままにします。"
EOF

fail=0
ng() { echo "NG: $1"; fail=1; }

# 頼む（質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

# 回している役（動いているプロセス）と印（gekidan-ask-hold の s1-c1 と同じ）
sleep 60 &
P=$!
mkdir -p "${D}/app/.kantoku"
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}\n' "${P}" \
  > "${D}/app/.kantoku/auto-fix-running.json"

# 答える（目印の無いシェル）
printf '名前は 40 文字までにする hold-4a2\n' | GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent2.sh" "${G}" answer app --id "${Q}" --text - --json > "${D}/out2.json" 2> "${D}/err2.txt"
code=$?
echo "exit=${code}"
W="$(jq -r '.held.waiter_pid // empty' "${D}/out2.json" 2>/dev/null)"

sleep 3
before_calls=0
[ -e "${D}/calls2" ] && before_calls=1

kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

# calls2 ができるまで（最大 30 秒）
i=0
while [ ! -e "${D}/calls2" ] && [ "${i}" -lt 60 ]; do
  sleep 0.5
  i=$((i + 1))
done
got_calls=0
[ -e "${D}/calls2" ] && got_calls=1

SEL='(.projects[]? | select(.name == "app"))'
# status が held を空と出すまで（最大 30 秒。calls2 ができなかったら 1 回だけ）
i=0
while :; do
  "${G}" status --json > "${D}/st2.json" 2> "${D}/st2.err"
  jq -e "[${SEL}.progress.held] | .[0] == []" "${D}/st2.json" >/dev/null 2>&1 && break
  [ "${got_calls}" = "1" ] || break
  [ "${i}" -ge 30 ] && break
  sleep 1
  i=$((i + 1))
done

kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

# --- 確かめる
[ "${code}" = "0" ] || ng "gekidan answer の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err2.txt" "${D}/out2.json" 2>/dev/null | tr '\n' ' ')"

if ! jq -e . "${D}/out2.json" >/dev/null 2>&1; then
  ng "out2.json が JSON として読めない: $(head -c 200 "${D}/out2.json" | tr '\n' ' ')"
else
  jq -e '(.held.id | type == "string") and (.held.id | length > 0)' "${D}/out2.json" >/dev/null 2>&1 \
    || ng "out2.json の .held.id が空: $(jq -c '.held' "${D}/out2.json" 2>/dev/null)"
fi

[ "${before_calls}" = "0" ] || ng "kill の前に \$D/calls2 がある（回しているあいだに書かせた）"

if [ "${got_calls}" = "1" ]; then
  n="$(wc -l < "${D}/calls2" | tr -d '[:space:]')"
  [ "${n}" = "1" ] || ng "kill のあとの \$D/calls2 が 1 行でない（${n} 行）"
else
  ng "kill のあと 30 秒待っても \$D/calls2 ができない（預かった答えを書かせていない）"
fi

if [ -f "${D}/prompt2.txt" ]; then
  grep -qF -- 'hold-4a2' "${D}/prompt2.txt" || ng "prompt2.txt に hold-4a2 が無い（標準入力の文ごと預かって書かせていない）"
else
  ng "prompt2.txt が無い（代役 2 が起動していないか SAKKA_PROMPT_FILE が渡っていない）"
fi

if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-rename")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に、入った理由が build（作る）の session-rename の項目が無い: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

# 待つ役が書き終えて抜けるのを待つ（最大 5 秒。残っていれば後片づけで止める）
case "${W}" in
  ''|*[!0-9]*) ;;
  *)
    i=0
    while kill -0 "${W}" 2>/dev/null && [ "${i}" -lt 10 ]; do
      sleep 0.5
      i=$((i + 1))
    done
    ;;
esac

if [ "${fail}" -ne 0 ]; then
  echo "--- err2.txt"; head -c 600 "${D}/err2.txt"
  echo "--- out2.json"; head -c 600 "${D}/out2.json"
  exit 1
fi
echo "OK: 回しているあいだに標準入力で渡した答えが文ごと預かられ、止まったあと書かれて session-rename が build で順番待ちに入った"
exit 0
