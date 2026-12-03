#!/usr/bin/env bash
# daihon-check: watch-while-editing/s4-c2
# def-hash: sha256:b952a650c362eaf3a87ce1f8384ae7f099a66143db7b1ffc24dd6867293971c7
# 小さな v2 の台本を一時フォルダに作り、偽の強いモデル（Yakusha）が答える前で止めているあいだに
# 作業中のフォルダの notes.txt と daihon/scenarios.md に行を足しても、通し稽古が結果を
# 捨てず、reached の記録を作業中のフォルダに書き、やりとりのファイルが作業中のフォルダから
# 開けるかを確かめる。
set -u
root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
for t in kantoku daihon jq git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

T="${d}/try-wwe-tools"
mkdir -p "${T}" || exit 1

# --- make.sh: 渡したフォルダに小さな v2 の台本を作り、git init して全部 commit する
cat > "${T}/make.sh" <<'MAKE'
#!/bin/sh
set -eu
dir="${1}"
mkdir -p "${dir}/daihon/personas" "${dir}/daihon/scenarios" "${dir}/daihon/spikes"
cd "${dir}"
printf 'script_dir = "daihon"\n' > .daihon.toml
cat > daihon/spec.md <<'X'
---
daihon: 2
project: hello
title: あいさつの試験台
---

# あいさつの試験台

## 目的
`greeting.txt` にあいさつを置く。
X
cat > daihon/personas/dev.md <<'X'
---
id: dev
name: 開発する人
---

## 人物像
ひとりで小さなプロダクトを開発している。

## 目的
あいさつが正しく出ることを確かめたい。

## 前提知識
- シェルの基本操作は分かる
X
cat > daihon/scenarios.md <<'X'
# シナリオ一覧

## シナリオ
- `hello` [P1] @dev: あいさつのファイルを読んで、あいさつが出ることを確かめる

## メモ
- 試験用の小さな台本
X
cat > daihon/scenarios/hello.md <<'X'
---
id: hello
---

## 概要
あいさつのファイルを読むと、あいさつが出る。

## 要件
- r1: `greeting.txt` を読むとあいさつが出る

## ステップ

### Step 1: あいさつが出る
- [auto] s1-c1: `cat greeting.txt` を実行する → `hi` と出る
  - covers: r1
- [manual:visual] s1-c2: `cat greeting.txt` を端末で実行して画面を見る → あいさつが読める大きさで出ている
  - covers: r1
  - title: あいさつが読める
X
cat > daihon/spikes/hello-box.md <<'X'
---
id: hello-box
deadline: 2999-12-31
---

## 問い
あいさつを試作の箱に置けるか？

## 合格条件
- p1: 試作の箱にメモを置く → メモのファイルができる
X
printf 'hi\n' > greeting.txt
printf 'メモ\n' > notes.txt
git init -q
git add -A
git -c user.name=t -c user.email=t@example.invalid commit -qm base
MAKE

# --- fake.sh: Kantoku の README の cmd: の書き方に従う偽の強いモデル
cat > "${T}/fake.sh" <<'FAKE'
#!/bin/sh
prompt=$(cat)
if [ -n "${WWE_HOLD:-}" ]; then
  touch "${WWE_HOLD}/started"
  i=0
  while [ ! -f "${WWE_HOLD}/go" ] && [ "${i}" -lt 300 ]; do sleep 0.2; i=$((i+1)); done
fi
if [ "${WWE_SELF:-}" = 1 ]; then
  echo fake >> notes.txt
  echo fake >> daihon/scenarios.md
fi
case "${prompt}" in
  *KANTOKU_VERIFY_RESULT*)
    draft=$(printf '%s\n' "${prompt}" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "${draft}")"
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "${prompt}" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      echo 'test "$(cat greeting.txt)" = hi'; } > "${draft}"
    echo 'KANTOKU_VERIFY_RESULT: passed'
    echo 'KANTOKU_VERIFY_SUMMARY: fake: greeting.txt が hi か見るスクリプトを書いた' ;;
  *KANTOKU_SPIKE_RESULT*)
    mkdir -p prototypes/hello-box
    echo note > prototypes/hello-box/note.txt
    echo 'KANTOKU_SPIKE_RESULT: go'
    echo 'KANTOKU_SPIKE_CRITERION: p1 met'
    echo 'KANTOKU_SPIKE_EVIDENCE: fake: prototypes/hello-box/note.txt を書いた' ;;
  *KANTOKU_REHEARSAL_OUTCOME*)
    echo 'KANTOKU_REHEARSAL_OUTCOME: reached'
    echo 'KANTOKU_REHEARSAL_SUMMARY: fake: 辿り着けた' ;;
  *)
    echo 'KANTOKU_SUMMARY: fake: 何も変えなかった' ;;
esac
[ -n "${WWE_HOLD:-}" ] && touch "${WWE_HOLD}/done"
exit 0
FAKE
chmod +x "${T}/make.sh" "${T}/fake.sh"

w="${d}/try-wwe5"
H="${d}/hold5"
mkdir -p "${H}" || exit 1
sh "${T}/make.sh" "${w}" || { echo "NG: make.sh が失敗した"; exit 1; }
cd "${w}" || exit 1

pid=""
cleanup() {
  [ -n "${H:-}" ] && touch "${H}/go" 2>/dev/null
  if [ -n "${pid}" ]; then kill "${pid}" 2>/dev/null; wait "${pid}" 2>/dev/null; fi
  rm -rf "${d}"
}
trap cleanup EXIT

(WWE_HOLD="${H}" KANTOKU_STRONG_MODEL="cmd:${T}/fake.sh" kantoku rehearse --root . hello --force > "${d}/rehearse5.out" 2>&1) &
pid=$!
until [ -f "${H}/started" ]; do
  kill -0 "${pid}" 2>/dev/null || break
  sleep 0.2
done
if [ ! -f "${H}/started" ]; then
  wait "${pid}"; pid=""
  cat "${d}/rehearse5.out"
  echo "NG: 偽の強いモデルが呼ばれる前に通し稽古が終わった"; exit 1
fi
echo '報告を追記' >> notes.txt
echo '- 通し稽古の最中に足したメモ' >> daihon/scenarios.md
touch "${H}/go"
wait "${pid}"; pid=""

fail=0
echo "--- rehearse5.out"
cat "${d}/rehearse5.out"
if grep -qF '結果を使いません' "${d}/rehearse5.out"; then
  echo "NG: rehearse5.out に「結果を使いません」が出た"; fail=1
fi

j="$(jq -c '.rehearsals[-1] | {outcome, transcript}' daihon/state/scenarios/hello.json 2>&1)"
echo "rehearsal: ${j}"
o="$(jq -r '.rehearsals[-1].outcome // empty' daihon/state/scenarios/hello.json 2>/dev/null)"
[ "${o}" = "reached" ] || { echo "NG: 最後の通し稽古の outcome が reached ではない（${o}）"; fail=1; }
t="$(jq -r '.rehearsals[-1].transcript // empty' daihon/state/scenarios/hello.json 2>/dev/null)"
if [ -n "${t}" ]; then
  if [ -f "${t}" ] && [ -r "${t}" ]; then
    echo "transcript: ${t} は作業中のフォルダから開ける"
  else
    echo "NG: transcript（${t}）が作業中のフォルダから開けない"; fail=1
  fi
fi

tail -n 1 notes.txt daihon/scenarios.md
[ "$(tail -n 1 notes.txt)" = '報告を追記' ] || { echo "NG: notes.txt の最後の行が最中に足した行ではない"; fail=1; }
[ "$(tail -n 1 daihon/scenarios.md)" = '- 通し稽古の最中に足したメモ' ] || { echo "NG: daihon/scenarios.md の最後の行が最中に足した行ではない"; fail=1; }

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
