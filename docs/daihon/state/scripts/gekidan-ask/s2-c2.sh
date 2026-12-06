#!/usr/bin/env bash
# daihon-check: gekidan-ask/s2-c2
# def-hash: sha256:0ce1b1b44e64586d94083d9b68218f1bd3f1bdb0a275887b7c8667279f77eca1
# 代役が承認の要るペルソナ night-dev を足すと、gekidan ask は night-backup を順番待ちに入れず、承認のコマンドと理由を返す。
set -u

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

# 準備 G
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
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

# 代役のエージェント（ペルソナ night-dev と、night-backup の 1 行と詳細を書く）
cat > "${D}/agent.sh" <<EOF
echo call >> "${D}/calls"
cat > daihon/personas/night-dev.md <<'EOP'
---
id: night-dev
name: 夜に作業する人
---

## 人物像
昼は別の仕事をしていて、夜にまとめて開発を進める。

## 目的
寝ているあいだに作業の状態を残しておきたい。

## 前提知識
- シェルの基本操作は分かる
EOP
awk '{ print } /^### セッション\$/ { print "- \`night-backup\` [P2] @night-dev: 夜のうちにセッションを書き出しておく" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
cat > daihon/scenarios/night-backup.md <<'EOS'
---
id: night-backup
---

## 概要
夜のうちに、セッションをファイルに書き出しておけるようにする。

## 要件
- r1: 書き出したファイルに、セッションの名前が入っている

## ステップ

### Step 1: 書き出す
- [auto] s1-c1: \`sample-cli init demo\` のあと \`sample-cli export demo > out.txt\` を実行する → \`out.txt\` に \`demo\` がある
  - covers: r1
EOS
echo "ペルソナ night-dev とシナリオ night-backup を足しました。"
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "夜のうちに書き出したい" --json > "${D}/out.json" 2> "${D}/err.txt"
code=$?

kantoku fix --queue --json --root "${D}/app" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  ng "out.json が JSON として読めない（終了コード ${code}）: $(head -c 300 "${D}/out.json" "${D}/err.txt" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '(.approvals | type == "array") and any(.approvals[]; (if type == "string" then . else tojson end) | contains("daihon approve persona night-dev"))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .approvals に「daihon approve persona night-dev」を含む要素が無い: $(jq -c '.approvals' "${D}/out.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/out.json" 2>/dev/null)"
  jq -e '(.not_enqueued | type == "array") and any(.not_enqueued[]; .scenario == "night-backup" and ((.reason // "") | type == "string" and contains("night-dev")))' "${D}/out.json" >/dev/null 2>&1 \
    || ng "out.json の .not_enqueued に、scenario が night-backup で reason に night-dev がある要素が無い: $(jq -c '.not_enqueued' "${D}/out.json" 2>/dev/null)"
fi

# q.json に night-backup の項目が無い
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  if jq -e '[ .. | objects | select(any(.[]?; . == "night-backup")) ] | length > 0' "${D}/q.json" >/dev/null 2>&1; then
    ng "q.json に night-backup の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.json"; head -c 1500 "${D}/out.json"
  echo "--- err.txt"; head -c 500 "${D}/err.txt"
  exit 1
fi
echo "OK: 承認待ちのペルソナ night-dev があるので night-backup は順番待ちに入らず、daihon approve persona night-dev が返った"
exit 0
