#!/usr/bin/env bash
# daihon-check: project-no-enqueue/s2-c3
# def-hash: sha256:a57a87fe84404e443074bd890cb3558c04c257ba66f9cdeff1d92d182c55c023
# review のプロジェクトでは、預かった頼みを待つ役が書かせたあとも、行を順番待ちに入れない。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
for c in jq git cargo; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

# ファイルの頭を 1 行に縮めて見せる
snip() { cat "$@" 2>/dev/null | head -c 300 | LC_ALL=C tr '\n' ' '; }

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo ".tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 G（置き場は自分用の .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: gekidan ができていない"
  exit 1
fi
D="$(mktemp -d)"
P=""
W=""
cleanup() {
  [ -n "${P}" ] && kill "${P}" 2>/dev/null
  case "${W}" in
    ''|*[!0-9]*) ;;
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
  echo "NG: gekidan project add が失敗した: $(snip "${D}/add.txt")"
  exit 1
fi

# 代役のエージェント（gekidan-ask-hold の s1-c1 と同じ）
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
EOF

# プロジェクトごとに「入れない」を選ぶ
"${G}" project set app --enqueue review > "${D}/set.out" 2>&1
echo "set exit=$?"

# 回している役（動いているプロセス）と印
sleep 60 &
P=$!
mkdir -p "${D}/app/.kantoku"
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}\n' "${P}" \
  > "${D}/app/.kantoku/auto-fix-running.json"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 預かりを作る
GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい held-6a1" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "ask exit=${code}"
W="$(jq -r '.held.waiter_pid // empty' "${D}/out.json" 2>/dev/null)"
HID="$(jq -r '.held.id // empty' "${D}/out.json" 2>/dev/null)"

# 回している役を止める
kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

# calls ができるまで（最大 30 秒）
i=0
while [ ! -e "${D}/calls" ] && [ "${i}" -lt 60 ]; do
  sleep 0.5
  i=$((i + 1))
done
got_calls=0
[ -e "${D}/calls" ] && got_calls=1

SEL='(.projects[]? | select(.name == "app"))'
# status が held を空と出すまで（最大 30 秒。calls ができなかったら 1 回だけ）
i=0
while :; do
  "${G}" status --json > "${D}/st.json" 2> "${D}/st.err"
  jq -e "[${SEL}.progress.held] | .[0] == []" "${D}/st.json" >/dev/null 2>&1 && break
  [ "${got_calls}" = "1" ] || break
  [ "${i}" -ge 30 ] && break
  sleep 1
  i=$((i + 1))
done

kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

# 待つ役が終わるまで（最大 30 秒）
waiter_done=0
case "${W}" in
  ''|*[!0-9]*) ;;
  *)
    i=0
    while kill -0 "${W}" 2>/dev/null && [ "${i}" -lt 60 ]; do
      sleep 0.5
      i=$((i + 1))
    done
    if ! kill -0 "${W}" 2>/dev/null; then
      waiter_done=1
      W=""
    fi
    ;;
esac

# --- 確かめる
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(snip "${D}/out.json" "${D}/err.txt" "${D}/set.out")"
fi
[ -n "${HID}" ] || ng "out.json の .held.id が空（ask exit=${code}）: $(snip "${D}/out.json" "${D}/err.txt")"

if [ "${got_calls}" = "1" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
  [ "${n}" = "1" ] || ng "kill のあとの \$D/calls が 1 行でない（${n} 行）"
else
  ng "kill のあと 30 秒待っても \$D/calls ができない（待つ役が預かりの頼みを書かせていない）"
fi

HAS_SR='[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0'
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(snip "${D}/q.json" "${D}/q.err")"
elif jq -e "${HAS_SR}" "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json に session-rename の項目がある（review なのに待つ役が順番待ちに入れた）: $(snip "${D}/q.json")"
fi

[ "${waiter_done}" = "1" ] \
  || ng "待つ役（out.json の .held.waiter_pid=「${W}」）が 30 秒のうちに終わらない、または pid が数でない"

if [ "${fail}" -ne 0 ]; then
  echo "--- set.out"; head -c 300 "${D}/set.out"
  echo "--- err.txt"; head -c 600 "${D}/err.txt"
  echo "--- out.json"; head -c 600 "${D}/out.json"
  exit 1
fi
echo "OK: review のプロジェクトでは、預かりの頼みが書かれたあとも session-rename は順番待ちに入らず、待つ役は終わった"
exit 0
