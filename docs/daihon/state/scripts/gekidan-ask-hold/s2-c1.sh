#!/usr/bin/env bash
# daihon-check: gekidan-ask-hold/s2-c1
# def-hash: sha256:151ace845847118244970814c3da71716012a73125bd96c61c058553db03d610
# 待つ役が止まった預かりは、gekidan status が待つ役を起こし直し（自分では書き換えず）、空いたら書かれる。
set -u

# 目印の無いシェルが要る（待つ役は目印があると書かせない）。目印があれば外さずに終わる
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

# 準備 G
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
D="$(mktemp -d)"
P=""
W=""
is_num() { case "${1:-}" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }
cleanup() {
  [ -n "${P}" ] && kill "${P}" 2>/dev/null
  is_num "${W}" && kill "${W}" 2>/dev/null
  # gekidan status が起こし直した待つ役も止める（後片づけのためだけに pid を読む）
  W2="$(jq -r '.pid // empty' "${GEKIDAN_HOME}"/held/app/.waiter.json 2>/dev/null)"
  is_num "${W2}" && kill "${W2}" 2>/dev/null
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

# 目印の無いシェルで頼む（--json）
GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい held-6a1" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
W="$(jq -r '.held.waiter_pid // empty' "${D}/out.json" 2>/dev/null)"
if ! is_num "${W}"; then
  echo "NG: out.json の .held.waiter_pid が数でない（「${W}」、終了コード ${code}）: $(head -c 300 "${D}/err.txt" "${D}/out.json" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

# 待つ役を止めてから、回している役も止める
kill "${W}" 2>/dev/null
i=0
while kill -0 "${W}" 2>/dev/null && [ "${i}" -lt 20 ]; do
  sleep 0.25
  i=$((i + 1))
done
if kill -0 "${W}" 2>/dev/null; then
  echo "NG: 待つ役（pid ${W}）が kill のあとも止まらない"
  exit 1
fi
W=""
kill "${P}" 2>/dev/null
wait "${P}" 2>/dev/null
P=""

sleep 5
[ -e "${D}/calls" ] && ng "待つ役を止めたあとの sleep 5 のあいだに \$D/calls ができた（待つ役がいないのに書かれた）"

# status の直前と直後の git status
before="$(git -C "${D}/app" status --porcelain 2>&1)"
GEKIDAN_HOLD_POLL=1s "${G}" status --json > "${D}/st1.json" 2> "${D}/st1.err"
after="$(git -C "${D}/app" status --porcelain 2>&1)"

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

# --- 確かめる
if ! jq -e . "${D}/st1.json" >/dev/null 2>&1; then
  ng "st1.json が JSON として読めない: $(head -c 200 "${D}/st1.json" "${D}/st1.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[${SEL}.progress.held] | .[0] | (type == \"array\") and (length == 1)" "${D}/st1.json" >/dev/null 2>&1 \
    || ng "st1.json の app の progress.held が 1 個でない: $(jq -c "[${SEL}.progress.held]" "${D}/st1.json" 2>/dev/null)"
fi

if [ "${before}" != "${after}" ]; then
  ng "gekidan status の直前と直後で git status --porcelain が違う（直前「$(printf '%s' "${before}" | tr '\n' ' ')」、直後「$(printf '%s' "${after}" | tr '\n' ' ')」）"
fi

if [ "${got_calls}" = "1" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
  [ "${n}" = "1" ] || ng "status のあとの \$D/calls が 1 行でない（${n} 行）"
else
  ng "gekidan status のあと 30 秒待っても \$D/calls ができない（待つ役が起こし直されていない）"
fi

if ! jq -e . "${D}/st2.json" >/dev/null 2>&1; then
  ng "最後の gekidan status --json が JSON として読めない: $(head -c 200 "${D}/st2.json" "${D}/st2.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[${SEL}.progress.held] | .[0] == []" "${D}/st2.json" >/dev/null 2>&1 \
    || ng "gekidan status --json の app の progress.held が空にならない: $(jq -c "[${SEL}.progress.held]" "${D}/st2.json" 2>/dev/null)"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- err.txt"; head -c 600 "${D}/err.txt"
  echo "--- out.json"; head -c 600 "${D}/out.json"
  exit 1
fi
echo "OK: 待つ役のいない預かりを gekidan status が（台本を変えずに）起こし直し、書かれて held が空になった"
exit 0
