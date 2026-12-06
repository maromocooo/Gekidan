#!/usr/bin/env bash
# daihon-check: gekidan-ask/s2-c4
# def-hash: sha256:a7af8b4f0afb169cd3abff69a8d858b9263ab72298d5b9b0320ec3cd52c3eb23
# 代役が形の合わない行を書くと、gekidan ask は ok=false・0 でない終了コードで終わり、何も順番待ちに入れない。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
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
    echo ".tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 G
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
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

# 代役: 一覧の「### セッション」の直後に形の合わない 1 行を足すだけ
cat > "${D}/agent.sh" <<'EOF'
awk '{ print } /^### セッション$/ { print "- `session-broken` P1 solo-dev セッションを壊す" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "壊れた行を書く" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" != "0" ] || ng "gekidan ask の終了コードが 0（0 でない終了コードを期待）"

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（終了コード ${code}）: $(head -c 200 "${D}/out.json" | tr '\n' ' ') / $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"
else
  jq -e '.ok == false' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .ok が false でない: $(jq -c '.ok' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
fi

if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '[ .. | strings | select(. == "session-broken") ] | length == 0' "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に session-broken の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 形の合わない行では ok=false・終了コード ${code} で、session-broken は順番待ちに入らなかった"
exit 0
