#!/usr/bin/env bash
# daihon-check: gekidan-status/s2-c2
# def-hash: sha256:8d1f6a0156e6d4246c4b2127ea015f7e173bf52ba1d24b7c0b8568f2bf77788d
# gekidan status（--json なし）の人が読む形に、プロジェクト名・自分待ちの次のコマンド・頼んだ差分・ページが出ることを確かめる。
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、目印の無いシェルが要るこのチェックは実行できない"
  exit 77
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が見つからないので確かめられない"
  exit 77
fi

ROOT="$(pwd)"

# 1. ビルド（s1-c1 と同じ）
if [ ! -f scripts/build-gekidan.sh ]; then
  echo "NG: scripts/build-gekidan.sh が無い（入口をビルドできない）"
  exit 1
fi
build_out="$(bash scripts/build-gekidan.sh 2>&1; echo "exit=$?")"
build_exit="$(printf '%s\n' "${build_out}" | tail -n 1)"
if [ "${build_exit}" != "exit=0" ]; then
  printf '%s\n' "${build_out}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が ${build_exit} で終わった（exit=0 でない）"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: ${G} が実行できる形で無い"
  exit 1
fi
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: .tools/bin/sakka が無い"
  exit 1
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home"

# 2. 見本の写しと詰まりの発見
cp -R "${ROOT}/Daihon/examples/v2" "${D}/a" || { echo "NG: 見本を写せない"; exit 1; }
mkdir -p "${D}/a/daihon/state/findings"
cat > "${D}/a/daihon/state/findings/f-20261206-session-start-stuck-1.json" <<'EOF'
{"daihon":2,"id":"f-20261206-session-start-stuck-1","at":"2026-12-06T10:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"見本の詰まり"}
EOF
( cd "${D}/a" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

# 3. sakka-in-agent の s1-c1 と同じ依頼のファイルと代役で sakka brief を 1 回
cat > "${D}/brief.md" <<'EOF'
## やってほしいこと
目印の依頼: rename-7d3
EOF

Q1='名前に使える文字を絞りますか？'
Q2='一覧に古い名前も出しますか？'
R1='絞らない'
R2='出さない'
E1='まずは自由に付けられるほうが手間が少ない'
E2='一覧が長くなるのを避けたい'

cat > "${D}/agent.sh" <<EOF
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @solo-dev: セッションの名前を後から変える" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
cat <<'OUT'
足しました。

\`\`\`sakka-questions
[
  {"question": "${Q1}", "recommend": "${R1}", "reason": "${E1}"},
  {"question": "${Q2}", "recommend": "${R2}", "reason": "${E2}"}
]
\`\`\`
OUT
EOF

( cd "${D}/a" && SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" \
    sakka brief "${D}/brief.md" --json --root . > "${D}/brief.json" 2> "${D}/brief.err" )
bcode=$?
if [ "${bcode}" -ne 0 ]; then
  echo "NG: 準備の sakka brief が exit=${bcode} で終わった: $(head -c 300 "${D}/brief.err" | tr '\n' ' ')"
  exit 1
fi
QID="$(jq -r --arg q "${Q1}" '[.questions[]? | select(.question == $q) | .id] | first // empty' "${D}/brief.json" 2>/dev/null)"
if [ -z "${QID}" ]; then
  echo "NG: 準備の sakka brief の出力から問答の id が取れない: $(head -c 300 "${D}/brief.json" | tr '\n' ' ')"
  exit 1
fi

# 4. 登録と status（--json なし）
"${G}" project add "${D}/a" --name app-a > "${D}/add.txt" 2>&1 \
  || { echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"; exit 1; }

PATH="${ROOT}/.tools/bin:${PATH}" "${G}" status > "${D}/st.txt" 2> "${D}/st.err"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

for want in \
  "app-a" \
  "daihon approve persona two-machine-dev" \
  "sakka consult --finding f-20261206-session-start-stuck-1" \
  "sakka answer" \
  "+ session-rename" \
  "daihon view"
do
  # 出力は標準出力と標準エラーのどちらでもよい（期待は「出力に」とだけ言う）
  cat "${D}/st.txt" "${D}/st.err" | grep -qF -- "${want}" \
    || ng "gekidan status の出力に「${want}」が無い（exit=${code}）: $(head -c 300 "${D}/st.err" | tr '\n' ' ')"
done

exit "${fail}"
