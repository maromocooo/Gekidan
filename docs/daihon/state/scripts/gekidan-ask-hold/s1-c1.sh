#!/usr/bin/env bash
# daihon-check: gekidan-ask-hold/s1-c1
# def-hash: sha256:1732c82986c4a328c24191b3c6771b471de38edd3ac2fb3013fd7db329d5392d
# 回しているあいだの頼みは預かられ、回している役が止まったら待つ役が書かせて「作る」で順番待ちに入れる。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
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
  echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | tr '\n' ' ')"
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

# 回している役（動いているプロセス）と印
sleep 60 &
P=$!
mkdir -p "${D}/app/.kantoku"
printf '{"pid":%s,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}\n' "${P}" \
  > "${D}/app/.kantoku/auto-fix-running.json"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 目印の無いシェルで頼む
GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい held-6a1" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"
W="$(jq -r '.held.waiter_pid // empty' "${D}/out.json" 2>/dev/null)"
HID="$(jq -r '.held.id // empty' "${D}/out.json" 2>/dev/null)"

sleep 3
"${G}" status --json > "${D}/st1.json" 2> "${D}/st1.err"

# kill の前に calls は無い
[ -e "${D}/calls" ] && ng "kill の前に \$D/calls がある（回しているあいだに書かせた）"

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
  "${G}" status --json > "${D}/st2.json" 2> "${D}/st2.err"
  jq -e "[${SEL}.progress.held] | .[0] == []" "${D}/st2.json" >/dev/null 2>&1 && break
  [ "${got_calls}" = "1" ] || break
  [ "${i}" -ge 30 ] && break
  sleep 1
  i=$((i + 1))
done

kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

# --- 確かめる
[ "${code}" = "0" ] || ng "gekidan ask の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err.txt" "${D}/out.json" 2>/dev/null | tr '\n' ' ')"

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(head -c 200 "${D}/out.json" | tr '\n' ' ')"
else
  [ -n "${HID}" ] || ng "out.json の .held.id が空: $(head -c 300 "${D}/out.json" | tr '\n' ' ')"
  jq -e '.held.scenario == "session-handoff"' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .held.scenario が session-handoff でない: $(jq -c '.held' "${D}/out.json" 2>/dev/null)"
  jq -e '(.held.ends_by | type == "string") and (.held.ends_by | contains("23:59"))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .held.ends_by に 23:59 が無い: $(jq -c '.held.ends_by' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
fi

if ! jq -e . "${D}/st1.json" >/dev/null 2>&1; then
  ng "st1.json が JSON として読めない: $(head -c 200 "${D}/st1.json" "${D}/st1.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[${SEL}.progress.held] | .[0] | (type == \"array\") and (length == 1)" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の app の progress.held が 1 個でない: $(jq -c "[${SEL}.progress.held]" "${D}/st1.json" 2>/dev/null)"
  jq -e --arg id "${HID}" "[${SEL}.progress.held[]?] | any(.id == \$id and (\$id | length > 0))" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の progress.held の id が out.json の .held.id（${HID}）と同じでない"
  jq -e "[${SEL}.progress.held[]?] | any((.summary | type == \"string\") and (.summary | contains(\"held-6a1\")))" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の progress.held の summary に held-6a1 が無い"
fi

if [ "${got_calls}" = "1" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
  [ "${n}" = "1" ] || ng "kill のあとの \$D/calls が 1 行でない（${n} 行）"
else
  ng "kill のあと 30 秒待っても \$D/calls ができない（待つ役が書かせていない）"
fi
if [ -f "${D}/prompt.txt" ]; then
  grep -qF -- "held-6a1" "${D}/prompt.txt" || ng "prompt.txt に held-6a1 が無い"
else
  ng "prompt.txt が無い"
fi

if ! jq -e . "${D}/st2.json" >/dev/null 2>&1; then
  ng "st2.json が JSON として読めない: $(head -c 200 "${D}/st2.json" "${D}/st2.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[${SEL}.progress.held] | .[0] == []" "${D}/st2.json" >/dev/null 2>&1 \
    || ng "st2.json の app の progress.held が空の配列でない: $(jq -c "[${SEL}.progress.held]" "${D}/st2.json" 2>/dev/null)"
fi

if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-rename")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に、入った理由が build（作る）の session-rename の項目が無い: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

# 最後に、待つ役は終わっている（書き終えて抜けるまで最大 5 秒）
case "${W}" in
  ''|*[!0-9]*)
    ng "out.json の .held.waiter_pid が数でない（「${W}」）"
    ;;
  *)
    i=0
    while kill -0 "${W}" 2>/dev/null && [ "${i}" -lt 10 ]; do
      sleep 0.5
      i=$((i + 1))
    done
    if kill -0 "${W}" 2>/dev/null; then
      ng "待つ役（pid ${W}）がまだ動いている（kill -0 が 0）"
    else
      W=""
    fi
    ;;
esac

if [ "${fail}" -ne 0 ]; then
  echo "--- err.txt"; head -c 600 "${D}/err.txt"
  echo "--- out.json"; head -c 600 "${D}/out.json"
  exit 1
fi
echo "OK: 回しているあいだの頼みが預かられ、止まったあと待つ役が書かせて session-rename が build で順番待ちに入った"
exit 0
