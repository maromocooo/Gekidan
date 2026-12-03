#!/usr/bin/env bash
# daihon-check: watch-while-editing/s3-c1
# def-hash: sha256:104da784bc33d142f438b7e8623142a07e2c1fa7edf7def9b7c6673d791256cb
# 小さな v2 の台本を一時フォルダに作り、偽の強いモデルが自分の場所の notes.txt と
# daihon/scenarios.md に fake の行を足したときに、見張りが今までどおり結果を使わず、
# その変更が作業中のフォルダに持ち込まれないかを確かめる。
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


w="${d}/try-wwe3"
sh "${T}/make.sh" "${w}" || { echo "NG: make.sh が失敗した"; exit 1; }
cd "${w}" || exit 1

out="$(WWE_SELF=1 KANTOKU_STRONG_MODEL="cmd:${T}/fake.sh" kantoku watch --root . --once --scenario hello --force 2>&1)"
echo "${out}"
fail=0

msg='強いモデル（cmd:fake.sh）がリポジトリのファイルを変えたため、結果を使いません'
if ! printf '%s\n' "${out}" | grep -qF "${msg}"; then
  echo "NG: 見張りの出力に「${msg}」が無い"; fail=1
fi

st="$(jq -r '.checks["s1-c1"].result.state // "none"' daihon/state/scenarios/hello.json 2>/dev/null || echo none)"
echo "s1-c1: ${st}"
[ "${st}" != "passed" ] || { echo "NG: s1-c1 が passed になっている"; fail=1; }

g="$(grep -c '^fake$' notes.txt daihon/scenarios.md)"
echo "${g}"
for p in notes.txt daihon/scenarios.md; do
  n="$(printf '%s\n' "${g}" | awk -F: -v f="${p}" '$1 == f { print $2 }')"
  [ "${n}" = "0" ] || { echo "NG: ${p} の fake の行の数が 0 ではない（${n}）"; fail=1; }
done

gs="$(git status --porcelain)"
echo "${gs}"
other="$(printf '%s\n' "${gs}" | awk 'NF { p = substr($0, 4); gsub(/^"/, "", p); if (p !~ /^daihon\/state\// && p !~ /^\.kantoku\// && p != ".kantoku") print }')"
if [ -n "${other}" ]; then
  echo "NG: git status --porcelain に daihon/state/ と .kantoku/ の下のほかが出た:"
  echo "${other}"; fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
