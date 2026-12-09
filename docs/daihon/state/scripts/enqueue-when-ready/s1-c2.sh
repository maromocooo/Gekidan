#!/usr/bin/env bash
# daihon-check: enqueue-when-ready/s1-c2
# def-hash: sha256:140acb8c710961142e980811e044f2920ef1457773de6a5909e8db3a89b505f5
# 人が読む形でも、待つ行は「入れられるようになったら入口が入れる」、入れた行は「入口が入れた」で出て、待つ役は終わる。
set -u

# 中から呼ばれた印があれば、外さずに何も変えないまま終わる
if [ -n "${GEKIDAN_INSIDE_RUN:-}" ]; then
  echo "GEKIDAN_INSIDE_RUN が空でないので、この環境では確かめられない"
  exit 77
fi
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

# 準備 G（gekidan は自分用の置き場 .tmp/gekidan-target でビルドする。ルートの target には書かない）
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
  *) echo "NG: gekidan の置き場が .tmp/gekidan-target でない"; exit 1 ;;
esac
if [ ! -x "${G}" ]; then
  echo "NG: .tmp/gekidan-target に gekidan ができていない"
  exit 1
fi
D="$(mktemp -d)"
cleanup() {
  # 待つ役が残っていれば止める（status --json の pid と、登録の置き場の下の記録から）
  if [ -x "${G}" ] && [ -d "${D}/home" ]; then
    for p in $("${G}" status --json 2>/dev/null | jq -r '.. | objects | .enqueue_waiter? // empty | if type == "object" then (.pid // empty) elif type == "number" then . else empty end' 2>/dev/null); do
      case "${p}" in
        ''|*[!0-9]*) ;;
        *) kill "${p}" 2>/dev/null ;;
      esac
    done
  fi
  rm -rf "${D}"
}
trap cleanup EXIT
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
B="$(git -C "${D}/app" rev-parse HEAD)"

# 代役のエージェント（s1-c1 と同じ。gekidan-ask の s1-c1 の代役に加え、承認済みのペルソナ solo-dev の末尾に 1 行足す）
cat > "${D}/agent-p.sh" <<EOF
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
printf '%s\n' '- 試しで足した 1 行' >> daihon/personas/solo-dev.md
EOF

# --json なしで頼む
GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh ${D}/agent-p.sh" "${G}" ask app "セッションの名前を後から変えたい" > "${D}/out.txt" 2> "${D}/err.txt"
code=$?
"${G}" status > "${D}/st1.txt" 2> "${D}/st1.err"
SEL='(.projects[]? | select(type == "object" and .name == "app"))'
# 待つ役がいるか（いなければ、あとで 30 秒待ち続けない）
"${G}" status --json > "${D}/st1.json" 2> "${D}/st1j.err"
has_waiter=0
if jq -e "[ ${SEL} | .progress.enqueue_waiter | select(. != null) ] | length > 0" "${D}/st1.json" >/dev/null 2>&1; then
  has_waiter=1
fi

# ペルソナを承認したときの中身に戻す（承認の記録には触らない）
if ! { git -C "${D}/app" checkout "${B}" -- daihon/personas/solo-dev.md && git -C "${D}/app" commit -qm restore; }; then
  echo "NG: ペルソナを戻して commit できなかった"
  exit 1
fi

has_item() { # $1 = ファイル、session-rename の項目があれば 0
  jq -e '[ .. | objects | select(any(.[]?; . == "session-rename")) ] | length > 0' "$1" >/dev/null 2>&1
}

# 順番待ちに session-rename が出るまで（最大 30 秒）待つ
i=0
while [ "${i}" -lt 30 ]; do
  kantoku fix --queue --json --root "${D}/app" > "${D}/q2.json" 2> "${D}/q2.err"
  if has_item "${D}/q2.json"; then break; fi
  [ "${has_waiter}" -eq 1 ] || break
  sleep 1
  i=$((i + 1))
done
"${G}" status > "${D}/st2.txt" 2> "${D}/st2.err"

# progress.enqueue_waiter が null になるまで（最大 30 秒）待つ
waiter_null=0
i=0
while [ "${i}" -lt 30 ]; do
  "${G}" status --json > "${D}/st3.json" 2> "${D}/st3.err"
  if jq -e "[ ${SEL} ] | length == 1 and .[0].progress.enqueue_waiter == null" "${D}/st3.json" >/dev/null 2>&1; then
    if jq -e "[ ${SEL} ] | (.[0].progress | type == \"object\") and (.[0].progress | has(\"enqueue_waiter\"))" "${D}/st3.json" >/dev/null 2>&1; then
      waiter_null=1
    else
      waiter_null=2 # 項目そのものが無い
    fi
    break
  fi
  sleep 1
  i=$((i + 1))
done

fail=0
ng() { echo "NG: $1"; fail=1; }
WAIT_WORD='入れられるようになったら入口が入れる'
DONE_WORD='入口が入れた'

# out.txt と st1.txt に、session-rename と「入れられるようになったら入口が入れる」をどちらも含む行がある
grep 'session-rename' "${D}/out.txt" | grep -q -F "${WAIT_WORD}" \
  || ng "out.txt に session-rename と「${WAIT_WORD}」をどちらも含む行が無い（ask の終了コード ${code}）: $(head -c 400 "${D}/out.txt" | LC_ALL=C tr '\n' ' ') $(head -c 200 "${D}/err.txt" | LC_ALL=C tr '\n' ' ')"
grep 'session-rename' "${D}/st1.txt" | grep -q -F "${WAIT_WORD}" \
  || ng "st1.txt に session-rename と「${WAIT_WORD}」をどちらも含む行が無い: $(head -c 400 "${D}/st1.txt" | LC_ALL=C tr '\n' ' ')"

# st2.txt に、session-rename と「入口が入れた」をどちらも含む行がある
grep 'session-rename' "${D}/st2.txt" | grep -q -F "${DONE_WORD}" \
  || ng "st2.txt に session-rename と「${DONE_WORD}」をどちらも含む行が無い: $(head -c 400 "${D}/st2.txt" | LC_ALL=C tr '\n' ' ')"

# progress.enqueue_waiter は 30 秒のうちに null になる
if [ "${waiter_null}" -eq 2 ]; then
  ng "gekidan status --json の app の要素に progress.enqueue_waiter の項目が無い"
elif [ "${waiter_null}" -ne 1 ]; then
  ng "gekidan status --json の app の progress.enqueue_waiter が 30 秒のうちに null にならなかった: $(jq -c "[ ${SEL} | .progress.enqueue_waiter ]" "${D}/st3.json" 2>/dev/null || head -c 200 "${D}/st3.json" | LC_ALL=C tr '\n' ' ')"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- out.txt"; head -c 1500 "${D}/out.txt"; echo
  echo "--- st1.txt"; head -c 1500 "${D}/st1.txt"; echo
  echo "--- st2.txt"; head -c 1500 "${D}/st2.txt"; echo
  exit 1
fi
echo "OK: 人が読む返事と様子見に、待つ行と入口が入れた行が出て、待つ役は終わった"
exit 0
