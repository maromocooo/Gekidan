#!/usr/bin/env bash
# daihon-check: enqueue-when-ready/s2-c3
# def-hash: sha256:ad4b8c6b365daa6ef0116b3cdad8a6357717b7653ff80d2a7609270ed0b21ae4
# 待つ期限（GEKIDAN_ENQUEUE_MAX_WAIT）が過ぎた行は待つ役が入れずに待つのをやめ、status の enqueue_ready に今までどおり出る。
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

# 同じ頼みを --json 付きで、GEKIDAN_ENQUEUE_POLL=1s GEKIDAN_ENQUEUE_MAX_WAIT=2s を付けて実行する
GEKIDAN_ENQUEUE_POLL=1s GEKIDAN_ENQUEUE_MAX_WAIT=2s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-p.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?

if jq -e '(.enqueue_wait.waiter_pid | type) == "number"' "${D}/out.json" >/dev/null 2>&1; then
  WPID="$(jq -r '.enqueue_wait.waiter_pid' "${D}/out.json")"
fi

fail=0
ng() { echo "NG: $1"; fail=1; }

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

# ペルソナを承認したときの中身に戻す（承認の記録には触らない）
if ! { git -C "${D}/app" checkout "${B}" -- daihon/personas/solo-dev.md && git -C "${D}/app" commit -qm restore; }; then
  echo "NG: ペルソナを戻して commit できなかった"
  exit 1
fi

sleep 5
kantoku fix --queue --json --root "${D}/app" > "${D}/q1.json" 2> "${D}/q1.err"
"${G}" status --json > "${D}/st1.json" 2> "${D}/st1.err"

has_item() { # $1 = ファイル、session-rename の項目があれば 0
  jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "$1" >/dev/null 2>&1
}

# 待つ役は 30 秒のうちに終わる
if [ -z "${WPID}" ]; then
  ng "out.json に待つ役の pid（.enqueue_wait.waiter_pid）が無く、待つ役が終わるのを確かめられない（ask の終了コード ${code}）: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null)"
elif [ "${waiter_done}" -ne 1 ]; then
  ng "待つ役（pid ${WPID}）が 30 秒のうちに終わらなかった"
fi

# q1.json（期限が過ぎたので入らない）
if ! jq -e . "${D}/q1.json" >/dev/null 2>&1; then
  ng "q1.json が JSON として読めない: $(head -c 200 "${D}/q1.json" "${D}/q1.err" 2>/dev/null | tr '\n' ' ')"
elif has_item "${D}/q1.json"; then
  ng "期限が過ぎたあとの順番待ち（q1.json）に session-rename の項目がある: $(head -c 300 "${D}/q1.json" | tr '\n' ' ')"
fi

SEL='(.projects[]? | select(type == "object" and .name == "app"))'

# st1.json
if ! jq -e . "${D}/st1.json" >/dev/null 2>&1; then
  ng "st1.json が JSON として読めない: $(head -c 200 "${D}/st1.json" "${D}/st1.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[ ${SEL} ] | length > 0" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json に app の要素が無い: $(head -c 300 "${D}/st1.json" | tr '\n' ' ')"
  jq -e "[ ${SEL} | .progress.enqueue_waiting[]? | select(type == \"object\" and .scenario == \"session-rename\") ] | length == 0" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の app の progress.enqueue_waiting に session-rename の要素が残っている: $(jq -c "[ ${SEL} | .progress.enqueue_waiting ]" "${D}/st1.json" 2>/dev/null)"
  jq -e "[ ${SEL} | .progress | (type == \"object\" and has(\"enqueue_waiter\") and .enqueue_waiter == null) ] | (length > 0 and all)" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の app の progress.enqueue_waiter が null でない: $(jq -c "[ ${SEL} | .progress | if type == \"object\" and has(\"enqueue_waiter\") then .enqueue_waiter else \"(項目なし)\" end ]" "${D}/st1.json" 2>/dev/null)"
  if ! jq -e "[ ${SEL} | .enqueue_ready[]? | select(type == \"object\" and .scenario == \"session-rename\") ] | length > 0" "${D}/st1.json" >/dev/null 2>&1; then
    ng "st1.json の app の enqueue_ready に scenario が session-rename の要素が無い: $(jq -c "[ ${SEL} | .enqueue_ready ]" "${D}/st1.json" 2>/dev/null)"
  else
    jq -e "[ ${SEL} | .enqueue_ready[]? | select(type == \"object\" and .scenario == \"session-rename\") | [ .. | strings ] | any(contains(\"kantoku fix --enqueue\")) ] | any" "${D}/st1.json" >/dev/null 2>&1 \
      || ng "st1.json の app の enqueue_ready の session-rename の要素に入れるコマンドが無い: $(jq -c "[ ${SEL} | .enqueue_ready ]" "${D}/st1.json" 2>/dev/null)"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"; head -c 1500 "${D}/out.json"; echo
  echo "--- err.txt"; head -c 500 "${D}/err.txt"; echo
  exit 1
fi
echo "OK: 期限が過ぎると待つ役は入れずに終わり、session-rename は status の enqueue_ready に入れるコマンドつきで出た"
exit 0
