#!/usr/bin/env bash
# daihon-check: project-no-enqueue/s2-c1
# def-hash: sha256:96ab62be1b24536f33acd53e16465215337d5ad163f6447bf49e601f2cb09eb0
# review のあいだは、承認できる形に戻っても入口の待つ役は session-rename を入れず、now に戻すと build で入れて終わる。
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

# 準備（enqueue-when-ready の s1-c1 と同じ。置き場は自分用の .tmp/gekidan-target）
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

# 代役（gekidan-ask の s1-c1 の代役に加え、承認済みのペルソナ solo-dev の末尾に 1 行足す）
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
if jq -e '(.enqueue_wait.waiter_pid | type) == "number"' "${D}/out.json" >/dev/null 2>&1; then
  WPID="$(jq -r '.enqueue_wait.waiter_pid' "${D}/out.json")"
fi

"${G}" project set app --enqueue review > "${D}/set1.out" 2>&1
set1=$?

# ペルソナを承認したときの中身に戻して commit する
if ! { git -C "${D}/app" checkout "${B}" -- daihon/personas/solo-dev.md && git -C "${D}/app" commit -qm restore; }; then
  echo "NG: ペルソナを戻して commit できなかった"
  exit 1
fi
sleep 5
kantoku fix --queue --json --root "${D}/app" > "${D}/q1.json" 2> "${D}/q1.err"
"${G}" status --json > "${D}/st1.json" 2> "${D}/st1.err"
"${G}" status > "${D}/st1.txt" 2>&1

"${G}" project set app --enqueue now > "${D}/set2.out" 2>&1
set2=$?

has_item() { # $1 = ファイル、session-rename の項目があれば 0
  jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "$1" >/dev/null 2>&1
}
has_build_item() {
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-rename")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "$1" >/dev/null 2>&1
}

# 順番待ちに session-rename が出るまで（最大 30 秒）待つ
queued=0
i=0
while [ "${i}" -lt 30 ]; do
  kantoku fix --queue --json --root "${D}/app" > "${D}/q2.json" 2> "${D}/q2.err"
  if has_item "${D}/q2.json"; then queued=1; break; fi
  sleep 1
  i=$((i + 1))
done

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

[ "${set1}" = "0" ] || ng "gekidan project set app --enqueue review が失敗した（exit=${set1}）: $(snip "${D}/set1.out")"
[ "${set2}" = "0" ] || ng "gekidan project set app --enqueue now が失敗した（exit=${set2}）: $(snip "${D}/set2.out")"

# out.json
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(snip "${D}/out.json" "${D}/ask.err")"
else
  jq -e '.enqueue_wait.scenarios == ["session-rename"]' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueue_wait.scenarios が [\"session-rename\"] でない: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null | head -c 300)"
  [ -n "${WPID}" ] || ng "out.json の .enqueue_wait.waiter_pid が数でない: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null | head -c 300)"
fi

# q1.json に session-rename の項目が無い
if ! jq -e . "${D}/q1.json" >/dev/null 2>&1; then
  ng "q1.json が JSON として読めない: $(snip "${D}/q1.json" "${D}/q1.err")"
elif has_item "${D}/q1.json"; then
  ng "review のあいだに承認できる形に戻すと、順番待ち（q1.json）に session-rename が入った: $(snip "${D}/q1.json")"
fi

# st1.json
SEL='(.projects[]? | select(type == "object" and .name == "app"))'
if ! jq -e . "${D}/st1.json" >/dev/null 2>&1; then
  ng "st1.json が JSON として読めない: $(snip "${D}/st1.json" "${D}/st1.err")"
else
  jq -e "any(${SEL}; .enqueue_mode == \"review\")" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の app の .enqueue_mode が review でない: $(jq -c "[ ${SEL} | .enqueue_mode ]" "${D}/st1.json" 2>/dev/null)"
  jq -e "any(${SEL}; .enqueue_source == \"project\")" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の app の .enqueue_source が project でない: $(jq -c "[ ${SEL} | .enqueue_source ]" "${D}/st1.json" 2>/dev/null)"
  jq -e "[ ${SEL} | .progress.enqueue_waiting[]? | select(type == \"object\" and .scenario == \"session-rename\") ] | length > 0" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の app の progress.enqueue_waiting に session-rename の要素が無い: $(jq -c "[ ${SEL} | .progress.enqueue_waiting ]" "${D}/st1.json" 2>/dev/null | head -c 300)"
fi

# st1.txt
grep -qF -- 'gekidan project set app --enqueue now' "${D}/st1.txt" \
  || ng "st1.txt に gekidan project set app --enqueue now を含む行が無い: $(snip "${D}/st1.txt")"

# now に戻したあと 30 秒のうちに build で入る
if [ "${queued}" -ne 1 ]; then
  ng "now に戻したあと 30 秒のうちに順番待ちに session-rename が入らなかった: $(snip "${D}/q2.json" "${D}/q2.err")"
elif ! has_build_item "${D}/q2.json"; then
  ng "順番待ちの session-rename の入った理由が build（作る）でない: $(snip "${D}/q2.json")"
fi

# 待つ役は 30 秒のうちに終わる
if [ -n "${WPID}" ] && [ "${waiter_done}" -ne 1 ]; then
  ng "待つ役（pid ${WPID}）が 30 秒のうちに終わらなかった"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: review のあいだは待つ役が入れず、now に戻すと session-rename を build で入れて終わった"
exit 0
