#!/usr/bin/env bash
# daihon-check: inside-run-mark/s2-c2
# def-hash: sha256:2985edab57f30f0b175ab316833e9c98191b79f8de9476b46db41a211d6aa2de
# 中から呼ばれた印 GEKIDAN_INSIDE_RUN があると、ask・answer・new が sakka も kantoku も呼ばずに断る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でない（${GEKIDAN_INSIDE_RUN}）ので、この環境では確かめられない"
  exit 77
fi
for c in git cargo; do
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

# 代役のエージェント（gekidan-ask の s1-c1 と同じ。呼ばれたら $D/calls に 1 行足す）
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

cd "${ROOT}"
export PATH="${D}/bin:${PATH}"

GEKIDAN_INSIDE_RUN=kantoku-fix "${G}" ask app "頼み" > "${D}/a.txt" 2>&1; echo "exit=$?" > "${D}/a.exit"
DAIHON_AGENT=sakka-agent GEKIDAN_INSIDE_RUN=sakka "${G}" ask app "頼み" --json > "${D}/b.txt" 2>&1; echo "exit=$?" > "${D}/b.exit"
GEKIDAN_INSIDE_RUN=sakka "${G}" answer app --id q1 --yes > "${D}/c.txt" 2>&1; echo "exit=$?" > "${D}/c.exit"
GEKIDAN_INSIDE_RUN=kantoku-fix "${G}" new "${D}/fresh" --name fresh > "${D}/d.txt" 2>&1; echo "exit=$?" > "${D}/d.exit"

fail=0
ng() { echo "NG: $1"; fail=1; }

for k in a b c d; do
  e="$(cat "${D}/${k}.exit")"
  echo "(${k}) ${e}"
  case "${e}" in
    exit=0|exit=) ng "(${k}) の終了コードが 0（${e}）: $(head -c 300 "${D}/${k}.txt" | tr '\n' ' ')" ;;
  esac
  grep -qF -- "GEKIDAN_INSIDE_RUN" "${D}/${k}.txt" \
    || ng "(${k}) の出力に GEKIDAN_INSIDE_RUN が無い: $(head -c 300 "${D}/${k}.txt" | tr '\n' ' ')"
done
grep -qF -- "中から" "${D}/a.txt" || ng "(a) の出力に「中から」が無い: $(head -c 300 "${D}/a.txt" | tr '\n' ' ')"

[ -e "${D}/tool-called" ] && ng "偽の kantoku か sakka が呼ばれた: $(head -n 5 "${D}/tool-called" | tr '\n' ' ')"
[ -e "${D}/calls" ] && ng "代役のエージェントが呼ばれた（\$D/calls がある）"
[ -e "${D}/fresh" ] && ng "\$D/fresh ができている"

head_after="$(git -C "${D}/app" rev-parse HEAD)"
[ "${head_after}" = "${head_before}" ] || ng "\$D/app の HEAD が変わった（${head_before} → ${head_after}）"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 4 つとも GEKIDAN_INSIDE_RUN を理由に断り、何も呼ばず何も作らなかった"
exit 0
