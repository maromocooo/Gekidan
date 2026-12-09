#!/usr/bin/env bash
# daihon-check: gekidan-status/s2-c3
# def-hash: sha256:cf7a2a1391b42fcb1ccb61a1bf23cfe9e3029e81950a0273f18627766bb96e30
# kantoku が PATH に無いときと、台本の無いプロジェクトがあるときも、gekidan status --json が exit=0 で読めた分と error を出すことを確かめる。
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

# 1. ビルド（s1-c1 と同じく、置き場は自分用の .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
if [ ! -f scripts/build-gekidan.sh ]; then
  echo "NG: scripts/build-gekidan.sh が無い（入口をビルドできない）"
  exit 1
fi
build_out="$(scripts/build-gekidan.sh 2>&1; echo "exit=$?")"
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
for t in daihon sakka; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "NG: .tools/bin/${t} が無い"
    exit 1
  fi
done

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
export GEKIDAN_HOME="${D}/home"

# 2. 見本の写しと詰まりの発見（s2-c1 と同じ）
cp -R "${ROOT}/Daihon/examples/v2" "${D}/a" || { echo "NG: 見本を写せない"; exit 1; }
mkdir -p "${D}/a/daihon/state/findings"
cat > "${D}/a/daihon/state/findings/f-20261206-session-start-stuck-1.json" <<'EOF'
{"daihon":2,"id":"f-20261206-session-start-stuck-1","at":"2026-12-06T10:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"見本の詰まり"}
EOF
( cd "${D}/a" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

# 3. sakka-in-agent の s1-c1 と同じ依頼のファイルと代役で sakka brief を 1 回（s2-c1 と同じ）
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

"${G}" project add "${D}/a" --name app-a > "${D}/add.txt" 2>&1 \
  || { echo "NG: gekidan project add（app-a）が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"; exit 1; }

# 4. 空のフォルダを app-c で登録し、daihon と sakka だけのリンクを置いた bin2 を作る
mkdir -p "${D}/empty"
"${G}" project add "${D}/empty" --name app-c > "${D}/add-c.txt" 2>&1 \
  || { echo "NG: gekidan project add（app-c）が失敗した: $(head -c 300 "${D}/add-c.txt" | tr '\n' ' ')"; exit 1; }

mkdir -p "${D}/bin2"
ln -s "${ROOT}/.tools/bin/daihon" "${D}/bin2/daihon"
ln -s "${ROOT}/.tools/bin/sakka" "${D}/bin2/sakka"
if PATH="${D}/bin2:/usr/bin:/bin" command -v kantoku >/dev/null 2>&1; then
  echo "この環境では /usr/bin か /bin に kantoku があり、kantoku が見つからない状態を作れない"
  exit 77
fi

PATH="${D}/bin2:/usr/bin:/bin" "${G}" status --json > "${D}/st2.json" 2> "${D}/st2.err"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "gekidan status --json の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${D}/st2.err" | tr '\n' ' ')"

J="${D}/st2.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "st2.json が JSON として読めない: $(head -c 300 "${J}" | tr '\n' ' ')"
  exit 1
fi

# 文字列でも配列でも、中の文字列をつないで 1 つにする
JQ_DEF='def txt: [ .. | strings ] | join("\n");'
A='[.projects[]? | select(.name == "app-a")]'
C='[.projects[]? | select(.name == "app-c")]'

jq -e "${A} | length > 0" "${J}" >/dev/null \
  || ng "projects に app-a の要素が無い"
jq -e "${C} | length > 0" "${J}" >/dev/null \
  || ng "projects に app-c の要素が無い"

jq -e "[${A}[] | .waiting[]? | select(.kind == \"approval\")] | length > 0" "${J}" >/dev/null \
  || ng "app-a の waiting に kind=approval の要素が無い"

jq -e "${JQ_DEF} [${A}[] | select((.error | txt) | contains(\"kantoku\"))] | length > 0" "${J}" >/dev/null \
  || ng "app-a の error に kantoku が無い: $(jq -c "${A} | map(.error)" "${J}" | head -c 200)"

jq -e "[${C}[] | select((.error | type) == \"string\" and (.error | length) > 0)] | length > 0" "${J}" >/dev/null \
  || ng "app-c の error が空でない文字列でない: $(jq -c "${C} | map(.error)" "${J}" | head -c 200)"

exit "${fail}"
