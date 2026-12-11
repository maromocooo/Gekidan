#!/usr/bin/env bash
# daihon-check: gekidan-cancel/s3-c2
# def-hash: sha256:317cb0fcc8b6d2ff8fef794111bb3ee50f3cc27824531ad4c3537204a61710f8
# デーモンが回しているあいだの預かりを gekidan cancel --held で取り消すと、
# 回している役が止まっても待つ役は Sakka に渡さず、預かりは空になる。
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
  echo "NG: gekidan ができていない（${G}）"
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

# 代役のエージェント（gekidan-ask の s1-c1 と同じ）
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

# 回している役（動いているプロセス）と印（デーモンが回していることに見立てる）
sleep 60 &
P=$!
mkdir -p "${D}/app/.kantoku"
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}\n' "${P}" \
  > "${D}/app/.kantoku/auto-fix-running.json"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 預かりを作る
GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/out.err"
W="$(jq -r '.held.waiter_pid // empty' "${D}/out.json" 2>/dev/null)"
I="$(jq -r .held.id "${D}/out.json" 2>/dev/null)"

# 預かりを取り消す
"${G}" cancel app --held "${I}" --json > "${D}/c.json" 2> "${D}/c.err"; echo "exit=$?" > "${D}/c.exit"

# 回している役を止める
kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

sleep 5
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"

# 待つ役が終わるまで（最大 30 秒）
waiter_done=0
case "${W}" in
  ''|*[!0-9]*)
    ng "out.json の .held.waiter_pid が数でない（「${W}」）: $(snip "${D}/out.json" "${D}/out.err")"
    ;;
  *)
    i=0
    while kill -0 "${W}" 2>/dev/null && [ "${i}" -lt 60 ]; do
      sleep 0.5
      i=$((i + 1))
    done
    if kill -0 "${W}" 2>/dev/null; then
      ng "待つ役（pid ${W}）が 30 秒のうちに終わらない（kill -0 が 0 のまま）"
    else
      waiter_done=1
      W=""
    fi
    ;;
esac

# --- 確かめる
if [ -z "${I}" ] || [ "${I}" = "null" ]; then
  ng "out.json の .held.id が空（預かりができていない）: $(snip "${D}/out.json" "${D}/out.err")"
fi

ce="$(cat "${D}/c.exit" 2>/dev/null)"
[ "${ce}" = "exit=0" ] || ng "gekidan cancel --held の c.exit が exit=0 でない（${ce}）: $(snip "${D}/c.json" "${D}/c.err")"

if ! jq -e . "${D}/c.json" >/dev/null 2>&1; then
  ng "c.json が JSON として読めない: $(snip "${D}/c.json" "${D}/c.err")"
else
  jq -e --arg id "${I}" '.held.id == $id' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .held.id が預かりの id（${I}）でない: $(jq -c '.held' "${D}/c.json" 2>/dev/null)"
  jq -e '.held.cancelled == true' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .held.cancelled が true でない: $(jq -c '.held' "${D}/c.json" 2>/dev/null)"
  jq -e 'has("session") and .session == null' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .session が null でない: $(jq -c '.session' "${D}/c.json" 2>/dev/null)"
fi

[ -e "${D}/calls" ] && ng "\$D/calls がある（取り消した預かりが Sakka に渡された。$(wc -l < "${D}/calls" | tr -d '[:space:]') 行）"

SEL='(.projects[]? | select(.name == "app"))'
if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(snip "${D}/st.json" "${D}/st.err")"
else
  jq -e "[${SEL}.progress.held] | .[0] == []" "${D}/st.json" >/dev/null 2>&1 \
    || ng "st.json の app の progress.held が空の配列でない: $(jq -c "[${SEL}.progress.held]" "${D}/st.json" 2>/dev/null | head -c 300)"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"; snip "${D}/out.json" "${D}/out.err"; echo
  echo "--- c.json"; snip "${D}/c.json" "${D}/c.err"; echo
  exit 1
fi
echo "OK: 預かり ${I} を取り消し、回している役が止まっても Sakka に渡されず、預かりは空で、待つ役は終わった（${waiter_done}）"
exit 0
