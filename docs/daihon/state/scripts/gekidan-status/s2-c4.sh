#!/usr/bin/env bash
# daihon-check: gekidan-status/s2-c4
# def-hash: sha256:78294f7df3d687a4425dedc7859ca58ec5a9d49c68b3dd340a46c841bf6dae69
# 目印 DAIHON_AGENT のある呼び出しからも gekidan status --json が使え、--help に approve・check が無く、プロジェクトのファイルを変えないことを確かめる。
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、準備（目印の無いシェルでの sakka brief）ができないので実行できない"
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

# 2. 見本の写しと詰まりの発見（s2-c1 と同じ）
cp -R "${ROOT}/Daihon/examples/v2" "${D}/a" || { echo "NG: 見本を写せない"; exit 1; }
mkdir -p "${D}/a/daihon/state/findings"
cat > "${D}/a/daihon/state/findings/f-20261206-session-start-stuck-1.json" <<'EOF'
{"daihon":2,"id":"f-20261206-session-start-stuck-1","at":"2026-12-06T10:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"見本の詰まり"}
EOF
( cd "${D}/a" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

# 3. sakka-in-agent の s1-c1 と同じ依頼のファイルと代役で sakka brief を 1 回（目印の無いシェルで）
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

# 4. 登録
"${G}" project add "${D}/a" --name app-a > "${D}/add.txt" 2>&1 \
  || { echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"; exit 1; }

# 5. git status を控え、目印つきで status --json、--help、もう一度 git status
before="$(git -C "${D}/a" status --porcelain 2>&1)"

DAIHON_AGENT=caller-x PATH="${ROOT}/.tools/bin:${PATH}" "${G}" status --json > "${D}/st3.json" 2> "${D}/st3.err"
code=$?
echo "exit=${code}"

"${G}" --help > "${D}/help.txt" 2>&1

after="$(git -C "${D}/a" status --porcelain 2>&1)"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" -eq 0 ] || ng "目印つきの gekidan status --json の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${D}/st3.err" | tr '\n' ' ')"

if jq -e . "${D}/st3.json" >/dev/null 2>&1; then
  jq -e '[.projects[]?.waiting[]? | select(.kind == "approval")] | length > 0' "${D}/st3.json" >/dev/null \
    || ng "st3.json の waiting に kind が approval の要素が無い"
else
  ng "st3.json が JSON として読めない: $(head -c 300 "${D}/st3.json" | tr '\n' ' ')"
fi

# --help のサブコマンドの一覧（字下げした行の先頭の語。「gekidan <サブコマンド> …」の形なら gekidan の後ろの語）に approve・check が無いこと
if [ ! -s "${D}/help.txt" ]; then
  ng "gekidan --help が何も出さない（サブコマンドの一覧が見られない）"
else
  bad="$(awk '
    /^[ \t]+[^ \t]/ {
      n = split($0, w, /[ \t]+/)
      i = 1
      while (i <= n && w[i] == "") i++
      usage = 0
      if (w[i] == "gekidan") { usage = 1; i++ }
      if (w[i] == "approve" || w[i] == "check") print w[i]
      else if (usage && (w[i+1] == "approve" || w[i+1] == "check")) print w[i+1]
    }' "${D}/help.txt" | sort -u | tr '\n' ' ')"
  [ -z "${bad}" ] || ng "gekidan --help のサブコマンドの一覧に ${bad}がある"
fi

if [ "${before}" != "${after}" ]; then
  ng "status の前後で git status --porcelain の出力が違う（前: $(printf '%s' "${before}" | tr '\n' ' ' | head -c 200) / 後: $(printf '%s' "${after}" | tr '\n' ' ' | head -c 200)）"
fi

exit "${fail}"
