#!/usr/bin/env bash
# daihon-check: gekidan-cancel/s1-c2
# def-hash: sha256:5c304511b2e5331c5b1f8f12825a1f4ae14f6430cd793a2067c5563d3f631e27
# ペルソナが変わって入れられず、入口の待つ役が待っている session-rename を gekidan cancel --session で取り消す。
# ペルソナを承認したときの中身に戻しても、待つ役は入れずに終わる。gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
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
WPID=""
cleanup() {
  case "${WPID}" in
    ''|*[!0-9]*) ;;
    *) kill "${WPID}" 2>/dev/null ;;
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
B="$(git -C "${D}/app" rev-parse HEAD)"

# 代役のエージェント（enqueue-when-ready の s1-c1 と同じ。承認済みのペルソナ solo-dev の末尾に 1 行足す）
cat > "${D}/agent-p.sh" <<EOF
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
printf '%s\n' '- 試しで足した 1 行' >> daihon/personas/solo-dev.md
EOF

GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-p.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/ask.err"
S="$(jq -r .session "${D}/out.json" 2>/dev/null)"
if jq -e '(.enqueue_wait.waiter_pid | type) == "number"' "${D}/out.json" >/dev/null 2>&1; then
  WPID="$(jq -r '.enqueue_wait.waiter_pid' "${D}/out.json")"
fi

"${G}" cancel app --session "${S}" --json > "${D}/c.json" 2> "${D}/c.err"; echo "exit=$?" > "${D}/c.exit"

# ペルソナを承認したときの中身に戻す（承認の記録には触らない）
if ! { git -C "${D}/app" checkout "${B}" -- daihon/personas/solo-dev.md && git -C "${D}/app" commit -qm restore; }; then
  echo "NG: ペルソナを戻して commit できなかった"
  exit 1
fi

sleep 5
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"

# 待つ役が終わるまで（最大 30 秒）待つ
waiter_done=0
if [ -n "${WPID}" ]; then
  i=0
  while [ "${i}" -lt 30 ]; do
    if ! kill -0 "${WPID}" 2>/dev/null; then waiter_done=1; break; fi
    sleep 1
    i=$((i + 1))
  done
fi

fail=0
ng() { echo "NG: $1"; fail=1; }

# out.json
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(snip "${D}/out.json" "${D}/ask.err")"
else
  jq -e '.enqueue_wait.scenarios == ["session-rename"]' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueue_wait.scenarios が [\"session-rename\"] でない: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null | head -c 300)"
  [ -n "${WPID}" ] || ng "out.json の .enqueue_wait.waiter_pid が数でない: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null | head -c 300)"
  if [ -z "${S}" ] || [ "${S}" = "null" ]; then
    ng "out.json の .session が取れない: $(snip "${D}/out.json")"
  fi
fi

# c.exit と c.json
c_exit="$(head -n 1 "${D}/c.exit")"
[ "${c_exit}" = "exit=0" ] || ng "gekidan cancel の終了コードが 0 でない（${c_exit}）: $(snip "${D}/c.err")"
if ! jq -e . "${D}/c.json" >/dev/null 2>&1; then
  ng "c.json が JSON として読めない: $(snip "${D}/c.json" "${D}/c.err")"
else
  jq -e 'any(.cancelled[]?; type == "object" and .scenario? == "session-rename" and .from? == "wait")' "${D}/c.json" >/dev/null 2>&1 \
    || ng "c.json の .cancelled に scenario が session-rename で from が wait の要素が無い: $(jq -c '.cancelled' "${D}/c.json" | head -c 300)"
fi

# q.json に session-rename の項目が無い
HAS_SR='[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0'
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(snip "${D}/q.json" "${D}/q.err")"
elif jq -e "${HAS_SR}" "${D}/q.json" >/dev/null 2>&1; then
  ng "ペルソナを戻したあとの順番待ち（q.json）に session-rename の項目がある: $(snip "${D}/q.json")"
fi

# st.json の app の要素
if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(snip "${D}/st.json" "${D}/st.err")"
else
  jq '[ .. | objects | select(.name? == "app" and (has("progress") or has("enqueue_ready"))) ][0] // "MISSING"' "${D}/st.json" > "${D}/app.json" 2>/dev/null
  if ! jq -e 'type == "object"' "${D}/app.json" >/dev/null 2>&1; then
    ng "st.json に app の要素が無い: $(snip "${D}/st.json")"
  else
    if jq -e '[ .progress.enqueue_waiting? // [] | .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "${D}/app.json" >/dev/null 2>&1; then
      ng "st.json の app の progress.enqueue_waiting に session-rename の要素がある: $(jq -c '.progress.enqueue_waiting' "${D}/app.json" | head -c 300)"
    fi
    if jq -e '[ (.enqueue_ready? // []), (.progress.enqueue_ready? // []) | .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "${D}/app.json" >/dev/null 2>&1; then
      ng "st.json の app の enqueue_ready に session-rename の要素がある: $(jq -c '.enqueue_ready // .progress.enqueue_ready' "${D}/app.json" | head -c 300)"
    fi
  fi
fi

# 待つ役は 30 秒のうちに終わる
if [ -n "${WPID}" ] && [ "${waiter_done}" -ne 1 ]; then
  ng "待つ役（pid ${WPID}）が 30 秒のうちに終わらなかった"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 待ち合わせの session-rename が取り消され（from: wait）、ペルソナを戻しても待つ役は入れずに終わった"
exit 0
