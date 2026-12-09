#!/usr/bin/env bash
# daihon-check: inside-run-mark/s2-c1
# def-hash: sha256:e9975fbd4744631c42928eeb76039c0a2f609cf27129ce340dbda0a7f5b7d02a
# 目印 DAIHON_AGENT だけを付けた秘書が gekidan ask で頼むと、断られずに順番待ちまで通る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でない（${GEKIDAN_INSIDE_RUN}）ので、この環境では確かめられない"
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

# 代役のエージェント（GEKIDAN_INSIDE_RUN の値も inside.txt に書く）
cat > "${D}/agent.sh" <<EOF
echo call >> "${D}/calls"
cp "\${SAKKA_PROMPT_FILE}" "${D}/prompt.txt"
printf '%s\n' "\${DAIHON_AGENT:-}" > "${D}/mark.txt"
printf '%s\n' "\${GEKIDAN_INSIDE_RUN:-}" > "${D}/inside.txt"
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

# 目印だけを付けた秘書が頼む
DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい sec-3c8" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?
echo "exit=${code}"
kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" = "0" ] || ng "gekidan ask の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err.txt" | tr '\n' ' ') $(head -c 300 "${D}/out.json" | tr '\n' ' ')"

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない: $(head -c 200 "${D}/out.json" | tr '\n' ' ')"
else
  jq -e '.ok == true' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .ok が true でない: $(head -c 300 "${D}/out.json" | tr '\n' ' ')"
  jq -e '.enqueued == ["session-rename"]' "${D}/out.json" >/dev/null 2>&1 || ng "out.json の .enqueued が [\"session-rename\"] でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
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

if [ -f "${D}/mark.txt" ]; then
  m="$(head -n 1 "${D}/mark.txt")"
  [ "${m}" = "secretary-x" ] || ng "mark.txt が secretary-x でない（「${m}」）"
else
  ng "mark.txt が無い（代役が呼ばれていない）"
fi

if [ -f "${D}/inside.txt" ]; then
  i="$(head -n 1 "${D}/inside.txt")"
  [ "${i}" = "sakka" ] || ng "inside.txt が sakka でない（「${i}」）"
else
  ng "inside.txt が無い（代役が呼ばれていない）"
fi

if [ -f "${D}/calls" ]; then
  n="$(wc -l < "${D}/calls" | tr -d '[:space:]')"
else
  n=0
fi
[ "${n}" = "1" ] || ng "calls が 1 行でない（${n} 行）"

if [ "${fail}" -ne 0 ]; then
  echo "--- err.txt"; head -c 1000 "${D}/err.txt"
  exit 1
fi
echo "OK: 目印だけの秘書の頼みが通り、session-rename が build の理由で順番待ちに入った"
exit 0
