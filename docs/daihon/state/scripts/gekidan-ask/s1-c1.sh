#!/usr/bin/env bash
# daihon-check: gekidan-ask/s1-c1
# def-hash: sha256:523118e7b006e53538c287754f5351c5ba01a3e1c71de0bde76151e783f6e287
# gekidan ask で頼むと、代役が 1 行と詳細を書き、session-rename が「作る」で順番待ちに入る。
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
    echo "${ROOT}/.tools/bin/${t} が無いので確かめられない"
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
trap 'rm -rf "${D}"' EXIT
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

# 代役のエージェント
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

# 目印の無いシェルで頼む
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい rename-5b2" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" = "0" ] || ng "gekidan ask の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(head -c 200 "${D}/out.json" | tr '\n' ' ')"
else
  jq -e '.ok == true' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .ok が true でない"
  jq -e '.project == "app"' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .project が app でない"
  jq -e '(.changes | type == "array") and any(.changes[]; type == "string" and startswith("+ session-rename"))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .changes に「+ session-rename」で始まる要素が無い: $(jq -c '.changes' "${D}/out.json" 2>/dev/null)"
  jq -e '.questions == []' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .questions が空の配列でない: $(jq -c '.questions' "${D}/out.json" 2>/dev/null)"
  jq -e '.approvals == []' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .approvals が空の配列でない: $(jq -c '.approvals' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == ["session-rename"]' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueued が [\"session-rename\"] でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
  jq -e '.daemon.auto_fix == false' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .daemon.auto_fix が false でない: $(jq -c '.daemon' "${D}/out.json" 2>/dev/null)"
fi

# q.json に session-rename の項目があり、入った理由が build
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '
    [ .. | objects | select(any(.[]?; . == "session-rename")) ] as $items
    | ($items | length > 0) and ($items | any([ .. | strings ] | any(. == "build" or . == "作る")))
  ' "${D}/q.json" >/dev/null 2>&1 \
    || ng "q.json に、入った理由が build（作る）の session-rename の項目が無い: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
fi

if [ -f "${D}/calls" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "代役の起動が 1 回でない（${n} 回）"

if [ -f "${D}/prompt.txt" ]; then
  for w in rename-5b2 やってほしいこと 詳細; do
    grep -qF -- "${w}" "${D}/prompt.txt" || ng "prompt.txt に「${w}」が無い"
  done
else
  ng "prompt.txt が無い（代役に SAKKA_PROMPT_FILE が渡っていない）"
fi

if [ -f "${D}/mark.txt" ]; then
  m="$(head -n 1 "${D}/mark.txt")"
  [ "${m}" = "sakka-agent" ] || ng "mark.txt が sakka-agent でない（「${m}」）"
else
  ng "mark.txt が無い"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- err.txt"; head -c 1000 "${D}/err.txt"
  exit 1
fi
echo "OK: gekidan ask で session-rename が書かれ、build の理由で順番待ちに入った"
exit 0
