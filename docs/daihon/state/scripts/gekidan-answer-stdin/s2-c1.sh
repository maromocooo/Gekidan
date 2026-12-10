#!/usr/bin/env bash
# daihon-check: gekidan-answer-stdin/s2-c1
# def-hash: sha256:07cf620fcbcf966d0532c2876ea1fb1aace375ddb08e19f46e0f4c8b9477f2c2
# --text - で標準入力が空・空白と改行だけのとき、--text - と --yes を一緒に付けたときは、
# 代役を起動せず、何も書き換えずに断られる。gekidan answer --help に --text - がある。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
# 中から呼ばれた印があると s1-c1 と同じ「頼む」ができないので、印の無いシェルが要る（外さずに終わる）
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

# 頼む（s1-c1 と同じ。質問が 1 つ返る）
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
Q="$(jq -r '.questions[0].id // empty' "${D}/out1.json" 2>/dev/null)"
if [ -z "${Q}" ]; then
  echo "NG: 頼んだ結果 out1.json に .questions[0].id が無い（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

app_waiting() {
  "${G}" status --json 2> /dev/null | jq -cS '[ .. | objects | select(.name? == "app" and has("waiting")) | .waiting ] | first // "none"' 2> /dev/null
}

# 控える
head0="$(git -C "${D}/app" rev-parse HEAD 2>/dev/null)"
wait0="$(app_waiting)"
if [ -z "${head0}" ] || [ -z "${wait0}" ] || [ "${wait0}" = '"none"' ]; then
  echo "NG: 控え（HEAD または status --json の app の waiting）が取れない: head=${head0} waiting=${wait0}"
  exit 1
fi

# 代役を「起動のたびに calls-bad に 1 行足す」ものに替える
cat > "${D}/agent-bad.sh" <<EOF
echo call >> "${D}/calls-bad"
echo "呼ばれてはいけない代役です。"
EOF
export SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-bad.sh"

fail=0
ng() { echo "NG: $1"; fail=1; }

# (a) 標準入力が空
: | "${G}" answer app --id "${Q}" --text - > "${D}/bad-a.txt" 2>&1
ca=$?
echo "exit=${ca}" | tee -a "${D}/bad-a.txt"
# (b) 空白と改行だけ
printf '  \n\n' | "${G}" answer app --id "${Q}" --text - > "${D}/bad-b.txt" 2>&1
cb=$?
echo "exit=${cb}" | tee -a "${D}/bad-b.txt"
# (c) --text - と --yes を一緒に付ける
printf 'x\n' | "${G}" answer app --id "${Q}" --text - --yes > "${D}/bad-c.txt" 2>&1
cc=$?
echo "exit=${cc}" | tee -a "${D}/bad-c.txt"
# help
"${G}" answer --help > "${D}/help.txt" 2>&1

[ "${ca}" != "0" ] || ng "(a) の終了コードが 0（断られていない）: $(head -c 300 "${D}/bad-a.txt" | tr '\n' ' ')"
[ "${cb}" != "0" ] || ng "(b) の終了コードが 0（断られていない）: $(head -c 300 "${D}/bad-b.txt" | tr '\n' ' ')"
[ "${cc}" != "0" ] || ng "(c) の終了コードが 0（断られていない）: $(head -c 300 "${D}/bad-c.txt" | tr '\n' ' ')"
grep -qF -- '標準入力' "${D}/bad-a.txt" || ng "bad-a.txt に「標準入力」が無い: $(head -c 300 "${D}/bad-a.txt" | tr '\n' ' ')"
grep -qF -- '標準入力' "${D}/bad-b.txt" || ng "bad-b.txt に「標準入力」が無い: $(head -c 300 "${D}/bad-b.txt" | tr '\n' ' ')"

[ ! -e "${D}/calls-bad" ] || ng "\$D/calls-bad ができている（代役が $(wc -l < "${D}/calls-bad" | tr -d '[:space:]') 回起動した）"

head1="$(git -C "${D}/app" rev-parse HEAD 2>/dev/null)"
[ "${head1}" = "${head0}" ] || ng "git rev-parse HEAD が控えと違う（控え ${head0}、いま ${head1}）"
wait1="$(app_waiting)"
[ "${wait1}" = "${wait0}" ] || ng "status --json の app の waiting が控えと違う（控え ${wait0}、いま ${wait1}）"

grep -qF -- '--text -' "${D}/help.txt" || ng "help.txt（gekidan answer --help）に「--text -」が無い: $(head -c 300 "${D}/help.txt" | tr '\n' ' ')"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 3 つとも 0 でない終了コードで断られ（空のときは標準入力の理由つき）、代役は起動せず、HEAD と waiting は控えと同じで、help に --text - がある"
exit 0
