#!/usr/bin/env bash
# daihon-check: gekidan-ask/s2-c4
# def-hash: sha256:1fd86284751138e624fa4044c185fe9d6f7b98af9ccfe606dad6847f97d0de2c
# 代役が形の合わない行を書くと、gekidan ask は ok=false・0 でない終了コードで終わり、何も順番待ちに入れない。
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
# gekidan ask が裏で待つ役（gekidan __enqueue-wait）を起こしていたら、消す前に止める
stop_waiters() {
  local f pid
  if [ -d "${D}/home" ]; then
    find "${D}/home" -name .waiter.json -type f 2>/dev/null | while IFS= read -r f; do
      pid="$(jq -r '.pid // empty' "${f}" 2>/dev/null)"
      case "${pid}" in
        ''|*[!0-9]*) ;;
        *) kill "${pid}" 2>/dev/null ;;
      esac
    done
  fi
  if [ -s "${D}/out.json" ]; then
    pid="$(jq -r '.enqueue_wait.waiter_pid // empty' "${D}/out.json" 2>/dev/null)"
    case "${pid}" in
      ''|*[!0-9]*) ;;
      *) kill "${pid}" 2>/dev/null ;;
    esac
  fi
  return 0
}
trap 'stop_waiters; rm -rf "${D}"' EXIT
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

# 代役: 一覧の「### セッション」の直後に形の合わない 1 行を足すだけ
cat > "${D}/agent.sh" <<'EOF'
awk '{ print } /^### セッション$/ { print "- `session-broken` P1 solo-dev セッションを壊す" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "壊れた行を書く" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" != "0" ] || ng "gekidan ask の終了コードが 0（0 でない終了コードを期待）"

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（終了コード ${code}）: $(head -c 200 "${D}/out.json" | tr '\n' ' ') / $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"
else
  jq -e '.ok == false' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .ok が false でない: $(jq -c '.ok' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
fi

if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '[ .. | strings | select(. == "session-broken") ] | length == 0' "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に session-broken の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"; head -c 1500 "${D}/out.json"
  echo "--- err.txt"; head -c 500 "${D}/err.txt"
  exit 1
fi
echo "OK: 形の合わない行では ok=false・終了コード ${code} で、session-broken は順番待ちに入らなかった"
exit 0
