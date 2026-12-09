#!/usr/bin/env bash
# daihon-check: gekidan-ask/s4-c1
# def-hash: sha256:1fc110ae288bb6bb23cffa176ac2376d8f1ad90a6a65c89f1e4ebdc2ee344602
# 目印 DAIHON_AGENT と中から呼ばれた印 GEKIDAN_INSIDE_RUN のある所からは、sakka も kantoku も呼ばずに断る。登録していない名前・空の文も断る。
set -u

# 目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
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

# 準備 G（gekidan は自分用の置き場 .tmp/gekidan-target でビルドする）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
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

head_before="$(git -C "${D}/app" rev-parse HEAD)"

# 偽の kantoku と sakka
mkdir -p "${D}/bin"
for t in kantoku sakka; do
  cat > "${D}/bin/${t}" <<EOF
#!/bin/sh
echo "${t} \$*" >> "${D}/tool-called"
exit 3
EOF
  chmod +x "${D}/bin/${t}"
done
export PATH="${D}/bin:${PATH}"
export SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh"

run() {
  # $1 = 名前、残り = コマンド。出力（標準出力と標準エラー）を ${D}/out-名前.txt に
  name="$1"; shift
  "$@" > "${D}/out-${name}.txt" 2>&1
  echo "exit=$?" >> "${D}/out-${name}.txt"
}

run dev env DAIHON_AGENT=kantoku-developer GEKIDAN_INSIDE_RUN=kantoku-fix "${G}" ask app "頼み"
run sakka env DAIHON_AGENT=sakka-agent GEKIDAN_INSIDE_RUN=sakka "${G}" ask app "頼み"
run json env DAIHON_AGENT=caller-x GEKIDAN_INSIDE_RUN=sakka "${G}" ask app "頼み" --json
# 目印の無いシェルで
run nope "${G}" ask nope "頼み"
run empty "${G}" ask app ""

snip() { tr '\n' ' ' < "${D}/out-$1.txt" | head -c 300; }

for n in dev sakka json nope empty; do
  code="$(grep -E '^exit=[0-9]+$' "${D}/out-${n}.txt" | tail -n 1 | sed 's/^exit=//')"
  if [ -z "${code}" ] || [ "${code}" = "0" ]; then
    ng "${n} の回の終了コードが 0 でないことにならない（exit=${code}）: $(snip "${n}")"
  fi
done
for n in dev sakka json; do
  grep -qE -- 'DAIHON_AGENT|GEKIDAN_INSIDE_RUN' "${D}/out-${n}.txt" || ng "印つきの ${n} の回の出力に DAIHON_AGENT も GEKIDAN_INSIDE_RUN も無い: $(snip "${n}")"
done
grep -v -E '^exit=[0-9]+$' "${D}/out-nope.txt" | grep -qF -- 'nope' || ng "nope の回の出力に nope が無い: $(snip nope)"

if [ -e "${D}/tool-called" ]; then
  ng "\$D/tool-called がある（偽の kantoku か sakka が呼ばれた）: $(tr '\n' ' ' < "${D}/tool-called" | head -c 200)"
fi
if [ -e "${D}/calls" ]; then
  ng "\$D/calls がある（代役が起動した）"
fi
head_after="$(git -C "${D}/app" rev-parse HEAD)"
if [ "${head_after}" != "${head_before}" ]; then
  ng "git rev-parse HEAD が控え（${head_before}）と違う: ${head_after}"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 5 回とも 0 でない終了コードで断り、印つきの回は DAIHON_AGENT か GEKIDAN_INSIDE_RUN を、nope の回は nope を出した。道具も代役も呼ばれず、HEAD も変わらなかった"
exit 0
