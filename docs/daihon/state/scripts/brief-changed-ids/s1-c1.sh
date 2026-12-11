#!/usr/bin/env bash
# daihon-check: brief-changed-ids/s1-c1
# def-hash: sha256:85c048f3f2bc30486a45be59cc37089ee372d5a6edb56b52be970b2e3d03fd4a
# sakka brief を 1 回回した結果と sakka sessions に、足した・変えた・見送ったシナリオの id が並ぶことを確かめる（代役のエージェントを使う）

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、目印の無いシェルが要るこのチェックは実行できない"
  exit 77
fi

if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: ${ROOT}/.tools/bin/sakka が無い"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${W}/app" || { echo "NG: 写しに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base \
  || { echo "NG: 写しの git の準備に失敗"; exit 1; }

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
目印の依頼: rename-7d3
EOF

# 一覧の書き換え: session-rename を足す・session-archive の説明を変える・hotkey-resume を見送りに移す
cat > "${W}/edit.awk" <<'EOF'
skip > 0 { skip--; next }
/^- `hotkey-resume` / { skip = 3; next }
/^- `session-archive` / { sub(/一覧を短く保つ/, "一覧を短く保ち、あとで探せる") }
{ print }
/^### セッション$/ { print "- `session-rename` [P3] @solo-dev: セッションの名前を後から変える" }
/^## 見送り$/ {
  print "- `hotkey-resume` [P2] @solo-dev: キーボードショートカット 1 つで、直前のセッションの状態を呼び出す"
  print "  - reason: 試しの見送り"
}
EOF

cat > "${W}/agent.sh" <<EOF
cp "\${SAKKA_PROMPT_FILE}" "${W}/prompt.txt"
printf '%s\n' "\${DAIHON_AGENT:-}" > "${W}/mark.txt"
awk -f "${W}/edit.awk" daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
cat <<'OUT'
足しました。

\`\`\`sakka-questions
[
  {"question": "名前に使える文字を絞りますか？", "recommend": "絞らない", "reason": "まずは自由に付けられるほうが手間が少ない"},
  {"question": "一覧に古い名前も出しますか？", "recommend": "出さない", "reason": "一覧が長くなるのを避けたい"}
]
\`\`\`
OUT
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

PATH="${ROOT}/.tools/bin:${PATH}" sakka sessions --json --root . > "${W}/ss.json" 2> "${W}/err-ss.txt"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 0 ]; then
  ng "sakka brief の終了コードが 0 でない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
fi

want='{"added":["session-rename"],"changed":["session-archive"],"declined":["hotkey-resume"],"removed":[]}'

if ! jq -e . "${W}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない"
else
  J="${W}/out.json"
  got="$(jq -c '.changed_ids' "${J}")"
  [ "${got}" = "${want}" ] || ng ".changed_ids が期待と違う（${got}）"
  jq -e '[.changes[]? | strings | select(startswith("+ session-rename"))] | length > 0' "${J}" >/dev/null \
    || ng ".changes に「+ session-rename」で始まる要素が無い"
  jq -e '[.changes[]? | strings | select(startswith("- hotkey-resume → 見送り"))] | length > 0' "${J}" >/dev/null \
    || ng ".changes に「- hotkey-resume → 見送り」で始まる要素が無い（$(jq -c '.changes' "${J}" | head -c 300)）"
fi

if ! jq -e . "${W}/ss.json" >/dev/null 2>&1; then
  ng "ss.json が JSON として読めない: $(head -c 300 "${W}/err-ss.txt" | tr '\n' ' ')"
elif jq -e . "${W}/out.json" >/dev/null 2>&1; then
  ss_ids="$(jq -c '.sessions[0].changed_ids' "${W}/ss.json")"
  out_ids="$(jq -c '.changed_ids' "${W}/out.json")"
  [ "${ss_ids}" = "${out_ids}" ] || ng ".sessions[0].changed_ids が out.json の .changed_ids と同じでない（${ss_ids} と ${out_ids}）"
fi

exit "${fail}"
