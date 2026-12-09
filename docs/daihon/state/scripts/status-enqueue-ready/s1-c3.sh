#!/usr/bin/env bash
# daihon-check: status-enqueue-ready/s1-c3
# def-hash: sha256:0e8eda631c8f9a9b02ade9d6c769d16791d921044ef26f26c3cf48e0878e21a5
# 頼んで足した行でも、ペルソナが承認されていない行（session-rename）や依存が通っていない行（session-tag）は
# enqueue_ready に出ない。changes には両方出て、waiting にはペルソナ two-machine-dev の承認待ちが出る。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
# 頼むところは目印の無いシェルが要る。目印があれば外さずに終わる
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
    echo "${ROOT}/.tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 G（gekidan-ask の s1-c1。置き場は自分用の .tmp/gekidan-target。ルートの target には書かない）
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
  echo "NG: gekidan project add が失敗した: $(head -c 300 "${D}/add.txt" | LC_ALL=C tr '\n' ' ')"
  exit 1
fi

# 入口が自分では入れない設定
mkdir -p "${GEKIDAN_HOME}" && printf '{"enqueue":"review"}\n' > "${GEKIDAN_HOME}/config.json"

# 代役 agent-x（質問は出さず、session-rename と session-tag の 2 行と詳細を足す）
cat > "${D}/agent-x.sh" <<EOF
echo call >> "${D}/calls"
awk '{ print } /^### セッション\$/ { print "- \`session-rename\` [P3] @two-machine-dev: セッションの名前を後から変える"; print "- \`session-tag\` [P3] @solo-dev: セッションに目印の言葉を付ける"; print "  - after: session-handoff" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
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
cat > daihon/scenarios/session-tag.md <<'EOS'
---
id: session-tag
---

## 概要
セッションに目印の言葉を付けて、一覧で見分けられるようにする。

## 要件
- r1: 目印を付けたセッションは、一覧に目印つきで出る

## ステップ

### Step 1: 目印を付ける
- [auto] s1-c1: \`sample-cli init demo\` のあと \`sample-cli tag demo urgent\` と \`sample-cli list\` を実行する → 一覧の \`demo\` の行に \`urgent\` がある
  - covers: r1
EOS
echo "セッションの名前を変えるシナリオと、目印を付けるシナリオを足しました。"
EOF

# 目印の無いシェルで頼み、様子を見る
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-x.sh" "${G}" ask app "セッションの名前と目印を扱いたい" --json > "${D}/out1.json" 2> "${D}/err1.txt"
code1=$?
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  echo "NG: st.json が JSON として読めない（ask の終了コード ${code1}）: $(head -c 300 "${D}/st.json" "${D}/st.err" 2>/dev/null | LC_ALL=C tr '\n' ' ')"
  exit 1
fi

# app の要素を取り出す
jq '[ .. | objects | select(.name? == "app" and (has("changes") or has("enqueue_ready") or has("waiting"))) ][0] // "MISSING"' "${D}/st.json" > "${D}/app.json" 2>/dev/null
if ! jq -e 'type == "object"' "${D}/app.json" >/dev/null 2>&1; then
  echo "NG: st.json に app の要素が無い: $(head -c 300 "${D}/st.json" | LC_ALL=C tr '\n' ' ')"
  exit 1
fi

# changes に「+ session-rename」と「+ session-tag」で始まる要素がある
for s in session-rename session-tag; do
  jq -e --arg p "+ ${s}" '(.changes | type == "array") and any(.changes[]; type == "string" and startswith($p))' "${D}/app.json" >/dev/null 2>&1 \
    || ng "st.json の app の要素の changes に「+ ${s}」で始まる要素が無い: $(jq -c '.changes' "${D}/app.json" 2>/dev/null | head -c 300)"
done

# enqueue_ready は配列で、session-rename も session-tag も無い
if ! jq -e '.enqueue_ready | type == "array"' "${D}/app.json" >/dev/null 2>&1; then
  ng "st.json の app の要素の enqueue_ready が配列でない: $(jq -c '.enqueue_ready // "MISSING"' "${D}/app.json" 2>/dev/null | head -c 200)"
else
  for s in session-rename session-tag; do
    jq -e --arg s "${s}" 'all(.enqueue_ready[]; (.scenario? // "") != $s)' "${D}/app.json" >/dev/null 2>&1 \
      || ng "st.json の app の要素の enqueue_ready に scenario が ${s} の要素がある: $(jq -c '.enqueue_ready' "${D}/app.json" | head -c 300)"
  done
fi

# waiting に kind が approval で id が two-machine-dev の要素がある
jq -e 'any(.waiting[]?; type == "object" and .kind? == "approval" and .id? == "two-machine-dev")' "${D}/app.json" >/dev/null 2>&1 \
  || ng "st.json の app の要素の waiting に、kind が approval で id が two-machine-dev の要素が無い: $(jq -c '.waiting // "MISSING"' "${D}/app.json" 2>/dev/null | head -c 300)"

if [ "${fail}" -ne 0 ]; then
  echo "--- out1.json（ask の終了コード ${code1}）"; head -c 600 "${D}/out1.json"; echo
  echo "--- err1.txt"; head -c 400 "${D}/err1.txt"
  exit 1
fi
echo "OK: changes に session-rename と session-tag が出て、どちらも enqueue_ready に出ず、waiting に two-machine-dev の承認待ちがある"
exit 0
