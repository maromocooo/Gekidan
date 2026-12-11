#!/usr/bin/env bash
# daihon-check: gekidan-cancel/s2-c1
# def-hash: sha256:5ed89cf6b8ee6e0b72a7516f66c46e680ea3aa7250c637f27e6c213d4499bcd5
# デーモンが session-rename を回していることに見立て、gekidan cancel --session が running で取り消さないことを確かめる。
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

# ファイルの頭を 1 行に縮めて見せる（文字の途中で切れても止まらない）
snip() { cat "$@" 2>/dev/null | head -c 300 | LC_ALL=C tr '\n' ' '; }

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${ROOT}/.tools/bin/${t} が無いので確かめられない"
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
trap 'if [ -n "${P}" ]; then kill "${P}" 2>/dev/null; wait "${P}" 2>/dev/null; fi; rm -rf "${D}"' EXIT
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

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/ask.err"
S="$(jq -r .session "${D}/out.json" 2>/dev/null)"

# デーモンが session-rename を回している、に見立てる（出力の口は握らせない）
sleep 60 > /dev/null 2>&1 < /dev/null &
P=$!
mkdir -p "${D}/app/.kantoku"
printf '{"pid":%s,"scenario":"session-rename","started_at":"2026-12-11T23:00:00+09:00","ends_by":"2026-12-11T23:59:00+09:00"}\n' "${P}" > "${D}/app/.kantoku/auto-fix-running.json"

"${G}" cancel app --session "${S}" --json > "${D}/c.json" 2> "${D}/c.err"; echo "exit=$?" > "${D}/c.exit"
"${G}" cancel app --session "${S}" > "${D}/c.txt" 2>&1
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"
kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ -z "${S}" ] || [ "${S}" = "null" ]; then
  ng "out.json の .session が取れない: $(snip "${D}/out.json" "${D}/ask.err")"
fi

# c.exit が exit=3
c_exit="$(head -n 1 "${D}/c.exit")"
[ "${c_exit}" = "exit=3" ] || ng "gekidan cancel --json の終了コードが 3 でない（${c_exit}）: $(snip "${D}/c.err")"

# c.json の .cancelled が空の配列、.not_cancelled に session-rename / running
if ! jq -e . "${D}/c.json" >/dev/null 2>&1; then
  ng "c.json が JSON として読めない: $(snip "${D}/c.json" "${D}/c.err")"
else
  jq -e '.cancelled == []' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .cancelled が空の配列でない: $(jq -c '.cancelled' "${D}/c.json" | head -c 300)"
  jq -e 'any(.not_cancelled[]?; type == "object" and .scenario? == "session-rename" and .reason? == "running")' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .not_cancelled に scenario が session-rename で reason が running の要素が無い: $(jq -c '.not_cancelled' "${D}/c.json" | head -c 300)"
fi

# c.txt に session-rename を含む行
grep -qF -- 'session-rename' "${D}/c.txt" \
  || ng "c.txt に session-rename を含む行が無い: $(snip "${D}/c.txt")"

# q.json に session-rename の項目が残っている
HAS_SR='[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0'
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(snip "${D}/q.json" "${D}/q.err")"
else
  jq -e "${HAS_SR}" "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に session-rename の項目が残っていない: $(snip "${D}/q.json")"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 回していることに見立てた session-rename は running で取り消されず、順番待ちに残った"
exit 0
