#!/usr/bin/env bash
# daihon-check: brief-changed-ids/s1-c3
# def-hash: sha256:d99803ec2e78402544104300dfe6f0ed1c6c1c731565df41e0d3c94580be6a00
# 何も変えなかった回と、形式チェックのエラーで書けなかった回でも、sakka brief --json に changed_ids が同じ形で出ることを確かめる（代役のエージェントを使う）

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、sakka-in-agent の s1-c1 と同じ目印の無いシェルの準備ができない"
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

cat > "${W}/brief.md" <<'EOF'
## やってほしいこと
目印の依頼: rename-7d3
EOF

# (a) 一覧を何も変えずに、質問の囲みだけを出す代役
cat > "${W}/agent-a.sh" <<'EOF'
cat <<'OUT'
変えずにおきます。

```sakka-questions
[
  {"question": "名前に使える文字を絞りますか？", "recommend": "絞らない", "reason": "まずは自由に付けられるほうが手間が少ない"}
]
```
OUT
EOF

# (b) sakka-in-agent の s1-c3 と同じく、「### セッション」の直後に形の合わない 1 行を足す代役
cat > "${W}/agent-b.sh" <<'EOF'
awk '{ print } /^### セッション$/ { print "- `session-broken` P1 solo-dev セッションを壊す" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
EOF

fail=0
ng() { echo "NG: $1"; fail=1; }

run_case() {
  name="$1"
  cp -R "${ROOT}/Daihon/examples/v2" "${W}/app-${name}" || { ng "(${name}) 見本を写せない"; return 1; }
  (
    cd "${W}/app-${name}" || exit 1
    git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base || exit 1
    SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent-${name}.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out-${name}.json" 2> "${W}/err-${name}.txt"
    echo "(${name}) exit=$?"
  )
}

run_case a
run_case b

# (a)
J="${W}/out-a.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "(a) sakka brief の出力が JSON として読めない: $(head -c 300 "${W}/err-a.txt" | tr '\n' ' ')"
else
  jq -e '.ok == true' "${J}" >/dev/null || ng "(a) .ok が true でない（$(jq -c '.ok' "${J}")）"
  want='{"added":[],"changed":[],"declined":[],"removed":[]}'
  got="$(jq -c '.changed_ids' "${J}")"
  [ "${got}" = "${want}" ] || ng "(a) .changed_ids が ${want} でない（${got}）"
fi

# (b)
J="${W}/out-b.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "(b) sakka brief の出力が JSON として読めない: $(head -c 300 "${W}/err-b.txt" | tr '\n' ' ')"
else
  jq -e '.ok == false' "${J}" >/dev/null || ng "(b) .ok が false でない（$(jq -c '.ok' "${J}")）"
  want='["added","changed","declined","removed"]'
  got="$(jq -c '.changed_ids | keys' "${J}" 2>&1)"
  [ "${got}" = "${want}" ] || ng "(b) .changed_ids | keys が ${want} でない（${got}）"
fi

exit "${fail}"
