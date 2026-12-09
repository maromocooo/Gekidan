#!/usr/bin/env bash
# daihon-check: enqueue-when-ready/s3-c1
# def-hash: sha256:b106c090af2ef1950a21c2d1a76d33988d3720dba0943603ef17e9d48d6ebbeb
# 待つ役を止めると入らず、中から呼ばれた様子見では起きず、印の無い様子見が待つ役を起こし直して「作る」で入れる。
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
PIDS=""
add_pid() {
  case "${1:-}" in
    ''|*[!0-9]*|null) ;;
    *) PIDS="${PIDS} $1" ;;
  esac
}
cleanup() {
  # 様子見が起こした待つ役も含め、記録にある待つ役を止める
  if [ -d "${D}/home" ]; then
    for f in $(find "${D}/home" -name '*.json' 2>/dev/null); do
      add_pid "$(jq -r 'if type == "object" and (.pid | type) == "number" then .pid else empty end' "${f}" 2>/dev/null)"
    done
  fi
  for p in ${PIDS}; do
    kill "${p}" 2>/dev/null
  done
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

# 代役のエージェント（s1-c1 の代役と同じ。承認済みのペルソナ solo-dev の末尾に 1 行足す）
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

WPID=""
if jq -e '(.enqueue_wait.waiter_pid | type) == "number"' "${D}/out.json" >/dev/null 2>&1; then
  WPID="$(jq -r '.enqueue_wait.waiter_pid' "${D}/out.json")"
  add_pid "${WPID}"
fi
if [ -z "${WPID}" ]; then
  echo "NG: out.json に待つ役の pid（.enqueue_wait.waiter_pid）が無く、待つ役を止められない（ask の終了コード ${code}）: $(jq -c '.enqueue_wait' "${D}/out.json" 2>/dev/null) $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"
  exit 1
fi
# 待つ役を止める
kill "${WPID}" 2>/dev/null

# ペルソナを承認したときの中身に戻す（承認の記録には触らない）
if ! { git -C "${D}/app" checkout "${B}" -- daihon/personas/solo-dev.md && git -C "${D}/app" commit -qm restore; }; then
  echo "NG: ペルソナを戻して commit できなかった"
  exit 1
fi

sleep 3
kantoku fix --queue --json --root "${D}/app" > "${D}/q1.json" 2> "${D}/q1.err"
git -C "${D}/app" status --porcelain > "${D}/g1.txt"
GEKIDAN_INSIDE_RUN=kantoku-fix GEKIDAN_ENQUEUE_POLL=1s "${G}" status --json > "${D}/st1.json" 2> "${D}/st1.err"
sleep 3
kantoku fix --queue --json --root "${D}/app" > "${D}/q2.json" 2> "${D}/q2.err"

# 印を付けない様子見
GEKIDAN_ENQUEUE_POLL=1s "${G}" status --json > "${D}/st2.json" 2> "${D}/st2.err"
git -C "${D}/app" status --porcelain > "${D}/g2.txt"

SEL='(.projects[]? | select(type == "object" and .name == "app"))'
add_pid "$(jq -r "[ ${SEL} | .progress.enqueue_waiter ] | first // empty" "${D}/st2.json" 2>/dev/null)"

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

# 順番待ちに session-rename が出るまで（最大 30 秒）待つ
queued=0
i=0
while [ "${i}" -lt 30 ]; do
  kantoku fix --queue --json --root "${D}/app" > "${D}/q3.json" 2> "${D}/q3.err"
  if has_item "${D}/q3.json"; then queued=1; break; fi
  sleep 1
  i=$((i + 1))
done

# progress.enqueue_waiter が null になるまで（最大 30 秒）待つ
waiter_null=0
i=0
while [ "${i}" -lt 30 ]; do
  "${G}" status --json > "${D}/st3.json" 2> "${D}/st3.err"
  w="$(jq -c "[ ${SEL} | .progress | if type == \"object\" and has(\"enqueue_waiter\") then .enqueue_waiter else \"missing\" end ] | first" "${D}/st3.json" 2>/dev/null)"
  if [ "${w}" = "null" ]; then waiter_null=1; break; fi
  add_pid "${w}"
  sleep 1
  i=$((i + 1))
done

# q1.json・q2.json に session-rename が無い
for q in q1 q2; do
  if ! jq -e . "${D}/${q}.json" >/dev/null 2>&1; then
    ng "${q}.json が JSON として読めない: $(head -c 200 "${D}/${q}.json" "${D}/${q}.err" 2>/dev/null | tr '\n' ' ')"
  elif has_item "${D}/${q}.json"; then
    ng "${q}.json に session-rename の項目がある: $(head -c 300 "${D}/${q}.json" | tr '\n' ' ')"
  fi
done

# st2.json の progress.enqueue_waiting に session-rename
if ! jq -e . "${D}/st2.json" >/dev/null 2>&1; then
  ng "st2.json が JSON として読めない: $(head -c 200 "${D}/st2.json" "${D}/st2.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[ ${SEL} | .progress.enqueue_waiting[]? | select(type == \"object\" and .scenario == \"session-rename\") ] | length > 0" "${D}/st2.json" >/dev/null 2>&1 \
    || ng "st2.json の app の progress.enqueue_waiting に session-rename の要素が無い: $(jq -c "[ ${SEL} | .progress.enqueue_waiting ]" "${D}/st2.json" 2>/dev/null)"
fi

# g1.txt と g2.txt が同じ
if ! cmp -s "${D}/g1.txt" "${D}/g2.txt"; then
  ng "様子見の前後で git status --porcelain が違う: g1=$(tr '\n' ' ' < "${D}/g1.txt") g2=$(tr '\n' ' ' < "${D}/g2.txt")"
fi

# 印を付けない様子見のあと 30 秒のうちに build で入る
if [ "${queued}" -ne 1 ]; then
  ng "印を付けない様子見のあと 30 秒のうちに順番待ちに session-rename が入らなかった: $(head -c 300 "${D}/q3.json" | tr '\n' ' ')"
elif ! has_build_item "${D}/q3.json"; then
  ng "順番待ちの session-rename の入った理由が build（作る）でない: $(head -c 300 "${D}/q3.json" | tr '\n' ' ')"
fi

# progress.enqueue_waiter が 30 秒のうちに null になる
if [ "${waiter_null}" -ne 1 ]; then
  ng "status の app の progress.enqueue_waiter が 30 秒のうちに null にならなかった（最後の値: ${w:-読めない}）"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"; head -c 1000 "${D}/out.json"; echo
  exit 1
fi
echo "OK: 待つ役を止めると入らず、中から呼ばれた様子見では起きず、印の無い様子見が待つ役を起こし直して session-rename を build で入れ、待つ役は終わった"
exit 0
