#!/usr/bin/env bash
# daihon-check: gekidan-new-project/s3-c1
# def-hash: sha256:d510da352af4dbe740c7579d644ae3f21675e30d899f6aa5dede386282eb960b
# gekidan new で作ったプロジェクトに gekidan ask で頼み、ペルソナが足されると承認待ちになって順番待ちに入らず、status の自分待ちに出る。
set -u

# 目印の無いシェルが要る。目印や中から呼ばれた印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので gekidan new が断る。印の無いシェルが要るこのチェックは確かめられない"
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

# 準備 N（gekidan は自分用の置き場 .tmp/gekidan-target でビルドする）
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
export GEKIDAN_HOME="${D}/home" KANTOKU_STATE_DIR="${D}/ks" KANTOKU_DB_PATH="${D}/k.db" PATH="${ROOT}/.tools/bin:${PATH}" \
  GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid

if ! "${G}" new "${D}/herd-plugin" --name herd-plugin > "${D}/new.txt" 2>&1; then
  echo "NG: gekidan new が失敗した: $(head -c 300 "${D}/new.txt" | tr '\n' ' ')"
  exit 1
fi

# 代役のエージェント（ペルソナ plugin-user と、pane-list の 1 行と詳細を書く）
cat > "${D}/agent.sh" <<'EOF'
mkdir -p daihon/personas daihon/scenarios
cat > daihon/personas/plugin-user.md <<'EOP'
---
id: plugin-user
name: プラグインを使う人
---

## 人物像
端末を分割して、複数の作業を並べて進める。

## 目的
開いているペインをすぐに見渡したい。

## 前提知識
- シェルの基本操作は分かる
EOP
awk '{ print } /^## シナリオ$/ { print ""; print "- `pane-list` [P1] @plugin-user: 開いているペインの一覧を見る" }' daihon/scenarios.md > daihon/scenarios.md.new && mv daihon/scenarios.md.new daihon/scenarios.md
cat > daihon/scenarios/pane-list.md <<'EOS'
---
id: pane-list
---

## 概要
開いているペインの一覧を見られるようにする。

## 要件
- r1: 一覧に、開いているペインの名前が出る

## ステップ

### Step 1: 一覧を見る
- [auto] s1-c1: `herd list` を実行する → 出力に開いているペインの名前がある
  - covers: r1
EOS
echo "ペルソナ plugin-user とシナリオ pane-list を足しました。"
EOF

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask herd-plugin "ペインの一覧を見たい" --json > "${D}/ask.json" 2> "${D}/ask.err"
code=$?
"${G}" status --json > "${D}/st.json" 2> "${D}/st.err"
kantoku fix --queue --json --root "${D}/herd-plugin" > "${D}/q.json" 2> "${D}/q.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

# ask.json
if ! jq -e . "${D}/ask.json" >/dev/null 2>&1; then
  ng "ask.json が JSON として読めない（終了コード ${code}）: $(head -c 300 "${D}/ask.json" "${D}/ask.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '.ok == true' "${D}/ask.json" >/dev/null 2>&1 \
    || ng "ask.json の .ok が true でない: $(jq -c '.ok' "${D}/ask.json" 2>/dev/null) $(jq -c '.error' "${D}/ask.json" 2>/dev/null)"
  jq -e '(.changes | type == "array") and any(.changes[]; type == "string" and startswith("+ pane-list"))' "${D}/ask.json" >/dev/null 2>&1 \
    || ng "ask.json の .changes に「+ pane-list」で始まる要素が無い: $(jq -c '.changes' "${D}/ask.json" 2>/dev/null)"
  jq -e '(.approvals | type == "array") and any(.approvals[]; (if type == "string" then . else tojson end) | contains("daihon approve persona plugin-user"))' "${D}/ask.json" >/dev/null 2>&1 \
    || ng "ask.json の .approvals に「daihon approve persona plugin-user」を含む要素が無い: $(jq -c '.approvals' "${D}/ask.json" 2>/dev/null)"
  jq -e '.enqueued == []' "${D}/ask.json" >/dev/null 2>&1 \
    || ng "ask.json の .enqueued が空の配列でない: $(jq -c '.enqueued' "${D}/ask.json" 2>/dev/null)"
fi

# q.json に pane-list の項目が無い
if ! jq -e . "${D}/q.json" >/dev/null 2>&1; then
  ng "q.json が JSON として読めない: $(head -c 200 "${D}/q.json" "${D}/q.err" 2>/dev/null | tr '\n' ' ')"
else
  if jq -e '[ .. | objects | select(any(.[]?; type == "string" and (. == "pane-list" or startswith("pane-list/")))) ] | length > 0' "${D}/q.json" >/dev/null 2>&1; then
    ng "q.json に pane-list の項目がある: $(head -c 300 "${D}/q.json" | tr '\n' ' ')"
  fi
fi

# st.json の herd-plugin の waiting に approval / plugin-user
if ! jq -e . "${D}/st.json" >/dev/null 2>&1; then
  ng "st.json が JSON として読めない: $(head -c 200 "${D}/st.json" "${D}/st.err" 2>/dev/null | tr '\n' ' ')"
else
  jq -e '[ .. | objects | select(.name? == "herd-plugin") | .waiting[]? | select(.kind? == "approval" and .id? == "plugin-user") ] | length > 0' "${D}/st.json" >/dev/null 2>&1 \
    || ng "st.json の herd-plugin の waiting に kind=approval・id=plugin-user の要素が無い: $(jq -c '[ .. | objects | select(.name? == "herd-plugin") | .waiting ]' "${D}/st.json" 2>/dev/null | head -c 300)"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- ask.json"; head -c 1500 "${D}/ask.json"
  echo "--- ask.err"; head -c 500 "${D}/ask.err"
  exit 1
fi
echo "OK: 作ったプロジェクトに頼むと pane-list が足され、承認待ちの plugin-user があるので順番待ちに入らず、status の自分待ちに承認として出た"
exit 0
