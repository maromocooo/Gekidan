#!/usr/bin/env bash
# daihon-check: enqueue-when-ready/s1-c1
# def-hash: sha256:bc8dc4a1b05d81fcdc05e2a75cec1b8b71e96af0f7f5d8e4670ce8d8eff845b0
# 承認済みのペルソナが変わって入れられなかった session-rename は、ペルソナを戻すと入口の待つ役が「作る」で順番待ちに入れる。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
# 準備 G と代役は、目印の無いシェルを前提にしている。目印があれば外さずに終わる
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
APPROVALS_ORIG="${ROOT}/Daihon/examples/v2/daihon/state/approvals.json"

# 準備 G（gekidan は自分用の置き場 .tmp/gekidan-target でビルドする。ルートの target には書かない）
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
  *) echo "NG: gekidan の置き場が .tmp/gekidan-target でない"; exit 1 ;;
esac
if [ ! -x "${G}" ]; then
  echo "NG: .tmp/gekidan-target に gekidan ができていない"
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
  echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"
  exit 1
fi
B="$(git -C "${D}/app" rev-parse HEAD)"

# 代役のエージェント（gekidan-ask の s1-c1 の代役と同じことに加え、承認済みのペルソナ solo-dev の末尾に 1 行足す）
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

GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-p.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"

if jq -e '(.enqueue_wait.waiter_pid | type) == "number"' "${D}/out.json" >/dev/null 2>&1; then
  WPID="$(jq -r '.enqueue_wait.waiter_pid' "${D}/out.json")"
fi

sleep 3
"${G}" status --json > "${D}/st1.json" 2> "${D}/st1.err"
kantoku fix --queue --json --root "${D}/app" > "${D}/q1.json" 2> "${D}/q1.err"

# ペルソナを承認したときの中身に戻す（承認の記録には触らない）
if ! { git -C "${D}/app" checkout "${B}" -- daihon/personas/solo-dev.md && git -C "${D}/app" commit -qm restore; }; then
  echo "NG: ペルソナを戻して commit できなかった"
  exit 1
fi
H="$(git -C "${D}/app" rev-parse HEAD)"

has_item() { # $1 = ファイル、session-rename の項目があれば 0
  jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "$1" >/dev/null 2>&1
}
has_build_item() {
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-rename")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "$1" >/dev/null 2>&1
}

fail=0
ng() { echo "NG: $1"; fail=1; }

# 順番待ちに session-rename が出るまで（最大 30 秒）待つ。待つ役がいなければ待たない
queued=0
if [ -n "${WPID}" ]; then
  i=0
  while [ "${i}" -lt 30 ]; do
    kantoku fix --queue --json --root "${D}/app" > "${D}/q2.json" 2> "${D}/q2.err"
    if has_item "${D}/q2.json"; then queued=1; break; fi
    sleep 1
    i=$((i + 1))
  done
else
  kantoku fix --queue --json --root "${D}/app" > "${D}/q2.json" 2> "${D}/q2.err"
  has_item "${D}/q2.json" && queued=1
fi
"${G}" status --json > "${D}/st2.json" 2> "${D}/st2.err"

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

# exit=0
[ "${code}" = "0" ] || ng "gekidan ask の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"

# out.json
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(head -c 200 "${D}/out.json" | tr '\n' ' ')"
else
  jq -e '(.approvals | type == "array") and any(.approvals[]; (if type == "string" then . else tojson end) | contains("daihon approve persona solo-dev"))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .approvals に「daihon approve persona solo-dev」を含む要素が無い: $(jq -c '.approvals' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
  jq -e '(.not_enqueued | type == "array") and any(.not_enqueued[]; type == "object" and .scenario == "session-rename")' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .not_enqueued に scenario が session-rename の要素が無い: $(jq -c '.not_enqueued' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueue_wait.scenarios == ["session-rename"]' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueue_wait.scenarios が [\"session-rename\"] でない: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null)"
  [ -n "${WPID}" ] || ng "out.json の .enqueue_wait.waiter_pid が数でない: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null)"
fi

SEL='(.projects[]? | select(type == "object" and .name == "app"))'

# st1.json
if ! jq -e . "${D}/st1.json" >/dev/null 2>&1; then
  ng "st1.json が JSON として読めない: $(head -c 200 "${D}/st1.json" "${D}/st1.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[ ${SEL} | .progress.enqueue_waiting[]? | select(type == \"object\" and .scenario == \"session-rename\") ] | length == 1" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の app の progress.enqueue_waiting に scenario が session-rename の要素がちょうど 1 つない: $(jq -c "[ ${SEL} | .progress.enqueue_waiting ]" "${D}/st1.json" 2>/dev/null)"
fi

# q1.json
if ! jq -e . "${D}/q1.json" >/dev/null 2>&1; then
  ng "q1.json が JSON として読めない: $(head -c 200 "${D}/q1.json" "${D}/q1.err" 2>/dev/null | tr '\n' ' ')"
elif has_item "${D}/q1.json"; then
  ng "戻す前の順番待ち（q1.json）に session-rename の項目がある: $(head -c 300 "${D}/q1.json" | tr '\n' ' ')"
fi

# 戻したあと 30 秒のうちに build で入る
if [ "${queued}" -ne 1 ]; then
  ng "ペルソナを戻したあと 30 秒のうちに順番待ちに session-rename が入らなかった: $(head -c 300 "${D}/q2.json" | tr '\n' ' ')"
elif ! has_build_item "${D}/q2.json"; then
  ng "順番待ちの session-rename の入った理由が build（作る）でない: $(head -c 300 "${D}/q2.json" | tr '\n' ' ')"
fi

# st2.json
if ! jq -e . "${D}/st2.json" >/dev/null 2>&1; then
  ng "st2.json が JSON として読めない: $(head -c 200 "${D}/st2.json" "${D}/st2.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[ ${SEL} | .progress.enqueue_waiting[]? | select(type == \"object\" and .scenario == \"session-rename\") ] | length == 0" "${D}/st2.json" >/dev/null 2>&1 \
    || ng "st2.json の app の progress.enqueue_waiting に session-rename の要素が残っている"
  jq -e "[ ${SEL} | .progress.auto_enqueued[]? | select(type == \"object\" and .scenario == \"session-rename\") ] | length > 0" "${D}/st2.json" >/dev/null 2>&1 \
    || ng "st2.json の app の progress.auto_enqueued に scenario が session-rename の要素が無い: $(jq -c "[ ${SEL} | .progress.auto_enqueued ]" "${D}/st2.json" 2>/dev/null)"
fi

# 待つ役は 30 秒のうちに終わる
if [ -n "${WPID}" ] && [ "${waiter_done}" -ne 1 ]; then
  ng "待つ役（pid ${WPID}）が 30 秒のうちに終わらなかった"
fi

# $D/calls は 1 行のまま
if [ -f "${D}/calls" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "代役の起動が 1 回でない（${n} 回）"

# HEAD は H のまま
now="$(git -C "${D}/app" rev-parse HEAD)"
[ "${now}" = "${H}" ] || ng "app の HEAD が戻したときの commit から変わった（${H} → ${now}）"

# 承認の記録は見本と同じ
if ! cmp -s "${D}/app/daihon/state/approvals.json" "${APPROVALS_ORIG}"; then
  ng "\$D/app/daihon/state/approvals.json の中身が見本と違う"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"; head -c 1500 "${D}/out.json"; echo
  echo "--- err.txt"; head -c 500 "${D}/err.txt"; echo
  exit 1
fi
echo "OK: ペルソナを戻すと、入口の待つ役が session-rename を build で順番待ちに入れ、待つ役は終わった"
exit 0
