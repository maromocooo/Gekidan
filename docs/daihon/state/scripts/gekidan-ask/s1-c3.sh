#!/usr/bin/env bash
# daihon-check: gekidan-ask/s1-c3
# def-hash: sha256:58ee6bb3a19dd116c80a77fa44eb4b2393da2c04748e066899a1ceafec7e8b90
# gekidan ask の文を、標準入力（-）と --file で渡せる。代役に渡る依頼に文が入り、どちらも ok=true。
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

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1 回目: 標準入力で渡す
printf 'セッションの名前を後から変えたい stdin-8e4\n' | SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app - --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
if [ -f "${D}/prompt.txt" ]; then
  cp "${D}/prompt.txt" "${D}/prompt1.txt"
  rm -f "${D}/prompt.txt"
fi

# 1 つ前に戻してから、2 回目: --file で渡す
git -C "${D}/app" reset -q --hard HEAD~1 || ng "git reset --hard HEAD~1 が失敗した（1 回目に commit ができていない？）"
printf 'セッションの名前を後から変えたい file-3c9\n' > "${D}/ask.txt"
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app --file "${D}/ask.txt" --json > "${D}/out2.json" 2> "${D}/err2.txt"
code2=$?

if [ -f "${D}/prompt1.txt" ]; then
  grep -qF -- 'stdin-8e4' "${D}/prompt1.txt" || ng "prompt1.txt（1 回目）に stdin-8e4 が無い"
else
  ng "1 回目で prompt.txt ができていない（代役が起動していない。終了コード ${code1}: $(head -c 300 "${D}/err1.txt" | tr '\n' ' ')）"
fi
if [ -f "${D}/prompt.txt" ]; then
  grep -qF -- 'file-3c9' "${D}/prompt.txt" || ng "prompt.txt（2 回目）に file-3c9 が無い"
else
  ng "2 回目で prompt.txt ができていない（代役が起動していない。終了コード ${code2}: $(head -c 300 "${D}/err2.txt" | tr '\n' ' ')）"
fi

jq -e '.ok == true' "${D}/out1.json" >/dev/null 2>&1 \
  || ng "out1.json の .ok が true でない（終了コード ${code1}）: $(head -c 300 "${D}/out1.json" "${D}/err1.txt" 2>/dev/null | tr '\n' ' ')"
jq -e '.ok == true' "${D}/out2.json" >/dev/null 2>&1 \
  || ng "out2.json の .ok が true でない（終了コード ${code2}）: $(head -c 300 "${D}/out2.json" "${D}/err2.txt" 2>/dev/null | tr '\n' ' ')"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 標準入力と --file のどちらで渡しても、文が代役の依頼に入り、.ok が true だった"
exit 0
