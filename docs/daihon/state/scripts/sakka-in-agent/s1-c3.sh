#!/usr/bin/env bash
# daihon-check: sakka-in-agent/s1-c3
# def-hash: sha256:7f5255709fe1ed7f6846d9761c0768a6bffd2027dc99edd582ef635473b9e367
# 代役が形の合わない 1 行を足したとき、sakka brief --json が exit=1・ok=false・commit なしで終わり、HEAD が動かないことを確かめる

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルでは、s1-c1 と同じ目印の無いシェルの準備ができない"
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

# 代役: 一覧の「### セッション」の直後に形の合わない 1 行を足すだけ
cat > "${W}/agent.sh" <<'EOF'
awk '{ print } /^### セッション$/ { print "- `session-broken` P1 solo-dev セッションを壊す" }' daihon/scenarios.md > daihon/scenarios.md.tmp && mv daihon/scenarios.md.tmp daihon/scenarios.md
EOF

before="$(git rev-parse HEAD)"

SAKKA_AGENT_ONESHOT_CMD="sh ${W}/agent.sh" PATH="${ROOT}/.tools/bin:${PATH}" sakka brief "${W}/brief.md" --json --root . > "${W}/out.json" 2> "${W}/err.txt"
code=$?
echo "exit=${code}"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ "${code}" -ne 1 ]; then
  ng "sakka brief の終了コードが 1 でない（exit=${code}）: $(head -c 300 "${W}/err.txt" | tr '\n' ' ')"
fi

J="${W}/out.json"
if ! jq -e . "${J}" >/dev/null 2>&1; then
  ng "sakka brief の出力が JSON として読めない: $(head -c 300 "${J}" | tr '\n' ' ')"
else
  jq -e '.ok == false' "${J}" >/dev/null || ng ".ok が false でない（$(jq -c '.ok' "${J}")）"
  jq -e '(.validate.errors | type) == "number" and .validate.errors >= 1' "${J}" >/dev/null \
    || ng ".validate.errors が 1 以上でない（$(jq -c '.validate.errors' "${J}")）"
  jq -e '.commit.made == false' "${J}" >/dev/null || ng ".commit.made が false でない（$(jq -c '.commit.made' "${J}")）"
fi

after="$(git rev-parse HEAD)"
[ "${after}" = "${before}" ] || ng "git rev-parse HEAD が控えと違う（控え ${before} / いま ${after}）"

exit "${fail}"
