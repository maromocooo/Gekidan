#!/usr/bin/env bash
# daihon-check: gekidan-ask-hold/s2-c2
# def-hash: sha256:05d7775f6362bb4e998c8a250846f686120da66f7c3dd3d5f33b28f2941df64a
# 書けなかった預かりは、失敗の理由を残して書くのをやめる（何度も書かない・順番待ちに入れない）。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 目印の無いシェルが要る（待つ役は目印があると書かせない）。目印があれば外さずに終わる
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
is_num() { case "${1:-}" in ''|*[!0-9]*) return 1 ;; *) return 0 ;; esac; }
cleanup() {
  [ -n "${P}" ] && kill "${P}" 2>/dev/null
  is_num "${W}" && kill "${W}" 2>/dev/null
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

# 代役: 起動のたびに calls に 1 行足し、一覧に合わない 1 行を足すだけ
cat > "${D}/agent.sh" <<EOF
echo call >> "${D}/calls"
awk '{ print } /^### セッション\$/ { print "- \`session-broken\` P1 solo-dev セッションを壊す" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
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
  echo "NG: 頼みが預かられない（out.json の .held.waiter_pid が「${W}」、終了コード ${code}）: $(head -c 300 "${D}/err.txt" "${D}/out.json" 2>/dev/null | tr '\n' ' ')"
  exit 1
fi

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

sleep 5
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"

kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"
qcode=$?

# --- 確かめる
SEL='(.projects[]? | select(.name == "app"))'
if [ "${got_calls}" = "1" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
  [ "${n}" = "1" ] || ng "\$D/calls が 1 行のままでない（${n} 行。書けなかった預かりを何度も書いた）"
else
  ng "kill のあと 30 秒待っても \$D/calls ができない（待つ役が書かせていない）"
fi

if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 200 "${D}/st.json" "${D}/st.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e "[${SEL}.progress.held] | .[0] | (type == \"array\") and (length == 1)" "${D}/st.json" >/dev/null 2>&1 \
    || ng "st.json の app の progress.held が 1 個でない: $(jq -c "[${SEL}.progress.held]" "${D}/st.json" 2>/dev/null)"
  jq -e "[${SEL}.progress.held[]?] | any((.error | type == \"string\") and (.error | length > 0))" "${D}/st.json" >/dev/null 2>&1 \
    || ng "st.json の app の progress.held の error が空でない文字列でない: $(jq -c "[${SEL}.progress.held[]?.error]" "${D}/st.json" 2>/dev/null)"
fi

if [ "${qcode}" -ne 0 ] && ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "kantoku fix --queue --json が失敗した（終了コード ${qcode}）: $(head -c 300 "${D}/q.err" "${D}/q.json" 2>/dev/null | tr '\n' ' ')"
elif grep -qF -- "session-broken" "${D}/q.json"; then
  ng "kantoku fix --queue に session-broken の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- err.txt"; head -c 600 "${D}/err.txt"
  echo "--- out.json"; head -c 600 "${D}/out.json"
  exit 1
fi
echo "OK: 書けなかった預かりは 1 回だけ書かせて error を残し、session-broken は順番待ちに入らなかった"
exit 0
