#!/usr/bin/env bash
# daihon-check: gekidan-cancel/s2-c2
# def-hash: sha256:5f22a7e58635bbc36c97c654855f9b5ce0c97113718df15c49a98b664cee9cf1
# gekidan cancel が断るとき（無いプロジェクト・無い問答・口の誤り・中から呼ばれた）に、何も取り消さないことを確かめる。
# gekidan は自分用の置き場（.tmp/gekidan-target）でビルドする。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
for c in jq git cargo; do
  if ! command -v "${c}" >/dev/null 2>&1; then
    echo "${c} が見つからないので確かめられない"
    exit 77
  fi
done

# ファイルの頭を 1 行に縮めて見せる（文字の途中で切れても止まらない）
snip() { cat "$@" 2>/dev/null | head -c 300 | LC_ALL=C tr '\n' ' '; }

ROOT="$(pwd)"
for t in kantoku sakka daihon; do
  if [ ! -x "${ROOT}/.tools/bin/${t}" ]; then
    echo "${ROOT}/.tools/bin/${t} が無いので確かめられない"
    exit 77
  fi
done

# 準備 G（置き場は自分用の .tmp/gekidan-target）
export CARGO_TARGET_DIR="${ROOT}/.tmp/gekidan-target"
build_log="$(scripts/build-gekidan.sh 2>&1)"
if [ $? -ne 0 ]; then
  printf '%s\n' "${build_log}" | tail -n 5
  echo "NG: scripts/build-gekidan.sh が失敗した"
  exit 1
fi
G="$(scripts/tools-dir.sh)/gekidan"
if [ ! -x "${G}" ]; then
  echo "NG: gekidan ができていない（${G}）"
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
  echo "NG: gekidan project add が失敗した: $(snip "${D}/add.txt")"
  exit 1
fi

# 代役のエージェント（gekidan-ask の s1-c1 と同じ）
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

SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい" --json > "${D}/out.json" 2> "${D}/ask.err"
S="$(jq -r .session "${D}/out.json" 2>/dev/null)"
kantoku fix --queue --json --root "${D}/app" > "${D}/q1.json" 2> "${D}/q1.err"

"${G}" cancel nope --session "${S}" --json > "${D}/a.json" 2> "${D}/a.err"; echo "exit=$?" > "${D}/a.exit"
"${G}" cancel app --session no-such-session --json > "${D}/b.json" 2> "${D}/b.err"; echo "exit=$?" > "${D}/b.exit"
"${G}" cancel app --session "${S}" --held h-1 --json > "${D}/c.json" 2> "${D}/c.err"; echo "exit=$?" > "${D}/c.exit"
GEKIDAN_INSIDE_RUN=kantoku-fix "${G}" cancel app --session "${S}" --json > "${D}/d.json" 2> "${D}/d.err"; echo "exit=$?" > "${D}/d.exit"
kantoku fix --queue --json --root "${D}/app" > "${D}/q2.json" 2> "${D}/q2.err"

fail=0
ng() { echo "NG: $1"; fail=1; }

if [ -z "${S}" ] || [ "${S}" = "null" ]; then
  ng "out.json の .session が取れない: $(snip "${D}/out.json" "${D}/ask.err")"
fi

# (A)・(B)・(C): exit=2、JSON として読め、.ok が false、.cancelled が空の配列
check_refused() {
  k="$1"; label="$2"; word="$3"
  e="$(head -n 1 "${D}/${k}.exit")"
  [ "${e}" = "exit=2" ] || ng "${label} の終了コードが 2 でない（${e}）: $(snip "${D}/${k}.json" "${D}/${k}.err")"
  if ! jq -e . "${D}/${k}.json" >/dev/null 2>&1; then
    ng "${label} の出力が JSON として読めない: $(snip "${D}/${k}.json" "${D}/${k}.err")"
    return
  fi
  jq -e '.ok == false' "${D}/${k}.json" >/dev/null 2>&1 \
    || ng "${label} の .ok が false でない: $(jq -c '.ok' "${D}/${k}.json")"
  jq -e '.cancelled == []' "${D}/${k}.json" >/dev/null 2>&1 \
    || ng "${label} の .cancelled が空の配列でない: $(jq -c '.cancelled' "${D}/${k}.json" | head -c 300)"
  if [ -n "${word}" ]; then
    jq -e --arg w "${word}" '(.error | type == "string") and (.error | contains($w))' "${D}/${k}.json" >/dev/null 2>&1 \
      || ng "${label} の .error に ${word} が無い: $(jq -c '.error' "${D}/${k}.json" | head -c 300)"
  fi
}
check_refused a "(A) 登録していないプロジェクト nope" "nope"
check_refused b "(B) 無い問答の id" "no-such-session"
check_refused c "(C) --session と --held の両方" ""

# (D): 0 でない終了コードで、出力か標準エラーに GEKIDAN_INSIDE_RUN
d_exit="$(head -n 1 "${D}/d.exit")"
[ "${d_exit}" != "exit=0" ] || ng "(D) GEKIDAN_INSIDE_RUN を付けた cancel が終了コード 0 で終わった: $(snip "${D}/d.json")"
if ! grep -qF -- 'GEKIDAN_INSIDE_RUN' "${D}/d.json" "${D}/d.err"; then
  ng "(D) の出力にも標準エラーにも GEKIDAN_INSIDE_RUN が無い: $(snip "${D}/d.json" "${D}/d.err")"
fi

# q2.json が q1.json と同じ
if ! jq -e . "${D}/q1.json" >/dev/null 2>&1; then
  ng "q1.json が JSON として読めない: $(snip "${D}/q1.json" "${D}/q1.err")"
elif ! jq -e . "${D}/q2.json" >/dev/null 2>&1; then
  ng "q2.json が JSON として読めない: $(snip "${D}/q2.json" "${D}/q2.err")"
else
  if ! jq -n --slurpfile x "${D}/q1.json" --slurpfile y "${D}/q2.json" -e '$x == $y' >/dev/null 2>&1; then
    ng "q2.json が q1.json と違う（何かが取り消された）: q1=$(snip "${D}/q1.json") q2=$(snip "${D}/q2.json")"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 断るとき（A・B・C は 2、D は GEKIDAN_INSIDE_RUN を理由に 0 でない）に、順番待ちは変わらなかった"
exit 0
