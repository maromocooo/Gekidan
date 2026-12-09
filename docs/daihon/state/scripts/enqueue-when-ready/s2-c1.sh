#!/usr/bin/env bash
# daihon-check: enqueue-when-ready/s2-c1
# def-hash: sha256:db2590e6145fc46c8a143c3aadb6a616238f84450645b004dadb149eb01b2d87
# 依存先 session-start が通っていなくて断られた session-tag は、session-start が通った形にすると入口の待つ役が「作る」で順番待ちに入れる。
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

# 代役のエージェント（gekidan-ask の s1-c1 の代役と同じだが、足す行は session-tag〔after: session-start〕）
cat > "${D}/agent-d.sh" <<EOF
echo call >> "${D}/calls"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt.txt"
printf '%s\n' "\${DAIHON_AGENT:-}" > "${D}/mark.txt"
awk '{ print } /^### セッション\$/ { print "- \`session-tag\` [P3] @solo-dev: セッションに目印の言葉を付ける"; print "  - after: session-start" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
cat > daihon/scenarios/session-tag.md <<'EOS'
---
id: session-tag
---

## 概要
セッションに目印の言葉を付けて、一覧で見分けられるようにする。

## 要件
- r1: 目印を付けたセッションは、一覧に目印の言葉つきで出る

## ステップ

### Step 1: 目印を付ける
- [auto] s1-c1: \`sample-cli init demo\` のあと \`sample-cli tag demo urgent\` と \`sample-cli list\` を実行する → \`demo\` の行に \`urgent\` がある
  - covers: r1
EOS
EOF

GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-d.sh" "${G}" ask app "セッションに目印を付けたい" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?

if jq -e '(.enqueue_wait.waiter_pid | type) == "number"' "${D}/out.json" >/dev/null 2>&1; then
  WPID="$(jq -r '.enqueue_wait.waiter_pid' "${D}/out.json")"
fi

sleep 3
kantoku fix --queue --json --root "${D}/app" > "${D}/q1.json" 2> "${D}/q1.err"

# session-start から s1-c3 の行・そのすぐ下の covers: r3 の行・r3 の要件の行を消して commit する（session-start が通った形）
SS="${D}/app/daihon/scenarios/session-start.md"
awk '
  skip_cov == 1 { skip_cov = 0; if ($0 ~ /^  - covers: r3[[:space:]]*$/) next }
  /^- \[auto\] s1-c3:/ { skip_cov = 1; next }
  /^- r3:/ { next }
  { print }
' "${SS}" > "${D}/session-start.md.new" && mv "${D}/session-start.md.new" "${SS}"
if grep -q -e '^- \[auto\] s1-c3:' -e '^- r3:' -e '^  - covers: r3' "${SS}"; then
  echo "NG: session-start.md から s1-c3・covers: r3・r3 の行を消せなかった"
  exit 1
fi
if ! { git -C "${D}/app" add daihon/scenarios/session-start.md && git -C "${D}/app" commit -qm "session-start: drop s1-c3"; }; then
  echo "NG: session-start.md を直して commit できなかった"
  exit 1
fi

has_item() { # $1 = ファイル、session-tag の項目があれば 0
  jq -e '[ .. | objects | select(any(.[]?; . == "session-tag")) ] | length > 0' "$1" >/dev/null 2>&1
}
has_build_item() {
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-tag")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "$1" >/dev/null 2>&1
}

fail=0
ng() { echo "NG: $1"; fail=1; }

# 順番待ちに session-tag が出るまで（最大 30 秒）待つ。待つ役がいなければ待たない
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

# out.json
if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（ask の終了コード ${code}）: $(head -c 200 "${D}/out.json" "${D}/err.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '.approvals == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .approvals が空の配列でない: $(jq -c '.approvals' "${D}/out.json" 2>/dev/null)"
  jq -e '(.not_enqueued | type == "array") and any(.not_enqueued[]; type == "object" and .scenario == "session-tag" and ((.reason // "") | (if type == "string" then . else tojson end) | contains("session-start")))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .not_enqueued に scenario が session-tag で reason に session-start がある要素が無い: $(jq -c '.not_enqueued' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueue_wait.scenarios == ["session-tag"]' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueue_wait.scenarios が [\"session-tag\"] でない: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null)"
fi

# q1.json
if ! jq -e . "${D}/q1.json" >/dev/null 2>&1; then
  ng "q1.json が JSON として読めない: $(head -c 200 "${D}/q1.json" "${D}/q1.err" 2>/dev/null | tr '\n' ' ')"
elif has_item "${D}/q1.json"; then
  ng "消して commit する前の順番待ち（q1.json）に session-tag の項目がある: $(head -c 300 "${D}/q1.json" | tr '\n' ' ')"
fi

# 消して commit したあと 30 秒のうちに build で入る
if [ "${queued}" -ne 1 ]; then
  ng "session-start が通った形にして commit したあと 30 秒のうちに順番待ちに session-tag が入らなかった（待つ役の pid: ${WPID:-なし}）: $(head -c 300 "${D}/q2.json" | tr '\n' ' ')"
elif ! has_build_item "${D}/q2.json"; then
  ng "順番待ちの session-tag の入った理由が build（作る）でない: $(head -c 300 "${D}/q2.json" | tr '\n' ' ')"
fi

# 待つ役は 30 秒のうちに終わる
if [ -z "${WPID}" ]; then
  ng "out.json に待つ役の pid（.enqueue_wait.waiter_pid）が無く、待つ役が終わるのを確かめられない"
elif [ "${waiter_done}" -ne 1 ]; then
  ng "待つ役（pid ${WPID}）が 30 秒のうちに終わらなかった"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"; head -c 1500 "${D}/out.json"; echo
  echo "--- err.txt"; head -c 500 "${D}/err.txt"; echo
  exit 1
fi
echo "OK: session-start が通った形にすると、入口の待つ役が session-tag を build で順番待ちに入れ、待つ役は終わった"
exit 0
