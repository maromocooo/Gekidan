#!/usr/bin/env bash
# daihon-check: gekidan-ask-hold/s2-c3
# def-hash: sha256:7d5dc0a398030e35084ac49e503f44b4703bb05cd3fc0a66b59ff0eefb5df2d0
# 印の pid が別の動いているプロセスに書き換わっているあいだは書かせず、そのプロセスが止まったら書かせる。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 目印の無いシェルが要る（待つ役は目印があると書かせない）。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
# 中から呼ばれた印があると gekidan ask は断るので、印の無いシェルが要る（外さずに終わる）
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
    echo ".tools/bin/${t} が無いので確かめられない"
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
P2=""
W=""
is_num() { case "${1:-}" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }
cleanup() {
  [ -n "${P}" ] && kill "${P}" 2>/dev/null
  [ -n "${P2}" ] && kill "${P2}" 2>/dev/null
  is_num "${W}" && kill "${W}" 2>/dev/null
  # 待つ役は、置き場（$D の下）ごと消すと、次に見たとき（1 秒ごと）に預かりも登録も無いので自分で終わる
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

# 代役のエージェント（gekidan-ask の s1-c1 と同じ）
cat > "${D}/agent.sh" <<EOF
echo call >> "${D}/calls"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt.txt"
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
EOF

# 回している役（動いているプロセス）と印
sleep 60 &
P=$!
mkdir -p "${D}/app/.kantoku"
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}\n' "${P}" \
  > "${D}/app/.kantoku/auto-fix-running.json"

fail=0
ng() { echo "NG: $1"; fail=1; }
SEL='(.projects[]? | select(.name == "app"))'

# 目印の無いシェルで頼む（--json）
GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい held-6a1" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
W="$(jq -r '.held.waiter_pid // empty' "${D}/out.json" 2>/dev/null)"
if ! jq -e '.held.id | type == "string" and length > 0' "${D}/out.json" >/dev/null 2>&1; then
  echo "NG: 頼みが預かられなかった（終了コード ${code}）: $(head -c 300 "${D}/err.txt" "${D}/out.json" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

sleep 3

# 印の pid を別の動いているプロセスに書き換えてから、最初のプロセスを止める
sleep 60 &
P2=$!
if ! jq -c --argjson p "${P2}" '.pid = $p' "${D}/app/.kantoku/auto-fix-running.json" > "${D}/afr.json" \
  || ! cp "${D}/afr.json" "${D}/app/.kantoku/auto-fix-running.json"; then
  echo "NG: auto-fix-running.json の pid を書き換えられなかった"
  exit 1
fi
kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

sleep 5
[ -e "${D}/calls" ] && ng "印の pid（P2）が動いているあいだに \$D/calls ができた（書き換えた印を見ずに書かせた）"
"${G}" status --json > "${D}/st1.json" 2> "${D}/st1.err"
if ! jq -e . "${D}/st1.json" >/dev/null 2>&1; then
  ng "gekidan status --json が JSON として読めない: $(head -c 200 "${D}/st1.json" "${D}/st1.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[${SEL}.progress.held] | .[0] | (type == \"array\") and (length == 1)" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "P2 が動いているあいだの gekidan status --json の app の progress.held が 1 個でない: $(jq -c "[${SEL}.progress.held]" "${D}/st1.json" 2>/dev/null)"
fi

# P2 を止めて、calls ができるまで（最大 30 秒）待つ
kill "${P2}" 2>/dev/null
wait "${P2}" 2>/dev/null
P2=""
i=0
while [ ! -e "${D}/calls" ] && [ "${i}" -lt 60 ]; do
  sleep 0.5
  i=$((i + 1))
done
if [ -e "${D}/calls" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
  [ "${n}" = "1" ] || ng "P2 を止めたあとの \$D/calls が 1 行でない（${n} 行）"
else
  ng "P2 を止めたあと 30 秒待っても \$D/calls ができない（待つ役が書かせていない）"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- err.txt"; head -c 600 "${D}/err.txt"
  echo "--- out.json"; head -c 600 "${D}/out.json"
  exit 1
fi
echo "OK: 印の pid（P2）が動いているあいだは書かれず held が 1 個、P2 を止めたら \$D/calls が 1 行になった"
exit 0
