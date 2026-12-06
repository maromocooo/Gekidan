#!/usr/bin/env bash
# daihon-check: gekidan-ask/s1-c2
# def-hash: sha256:d12206df9b8c3c8343a52e4e581b85603492c679fbfbb2da302459cbb15a6b46
# --json なしの gekidan ask の返事に、足した行・順番待ちに入れたこと・デーモンを回すコマンドが出る。
set -u

# s1-c1 と同じく目印の無いシェルが要る。目印があれば外さずに終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、目印の無いシェルが要るこのチェックは確かめられない"
  exit 77
fi
for c in git cargo awk; do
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

# s1-c1 の代役のエージェント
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

# リポジトリのルートで、--json なしで頼む
cd "${ROOT}"
SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent.sh" "${G}" ask app "セッションの名前を後から変えたい rename-5b2" > "${D}/out.txt" 2> "${D}/err.txt"
code=$?

fail=0
ng() { echo "NG: $1"; fail=1; }

[ "${code}" = "0" ] || ng "gekidan ask の終了コードが ${code}（exit=0 でない）: $(head -c 300 "${D}/err.txt" | tr '\n' ' ')"

# + session-rename で始まる行（行頭の空白は許す）
grep -qE '^[[:space:]]*\+ session-rename' "${D}/out.txt" \
  || ng "out.txt に「+ session-rename」で始まる行が無い"

# session-rename を順番待ちに入れたこと:
# 差分の行（+ / ~ で始まる）以外で、session-rename と「順番待ち」か「入れ」が同じ行にあるか、
# 「順番待ち」「入れ」の行のすぐ次の行に session-rename がある。入れなかった旨の行は数えない。
if ! awk '
  function neg(s) { return (s ~ /入れなかった|入れない|入れず|入れません|入れていません/) }
  function pos(s) { return (s ~ /順番待ち|入れ/) && !neg(s) }
  {
    line = $0
    isdiff = (line ~ /^[[:space:]]*[+~] /)
    if (!isdiff && index(line, "session-rename") > 0 && pos(line)) { found = 1 }
    if (prevpos && !isdiff && index(line, "session-rename") > 0 && !neg(line)) { found = 1 }
    prevpos = (!isdiff && pos(line))
  }
  END { exit(found ? 0 : 1) }
' "${D}/out.txt"; then
  ng "out.txt に session-rename を順番待ちに入れたことが出ていない"
fi

grep -qF -- "kantoku auto-fix --enable" "${D}/out.txt" \
  || ng "out.txt に「kantoku auto-fix --enable」が無い"

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt"; head -c 1500 "${D}/out.txt"
  echo "--- err.txt"; head -c 1000 "${D}/err.txt"
  exit 1
fi
echo "OK: --json なしの返事に + session-rename の行、順番待ちに入れたこと、kantoku auto-fix --enable が出た"
exit 0
