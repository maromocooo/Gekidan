#!/usr/bin/env bash
# daihon-check: watch-while-editing/s2-c1
# def-hash: sha256:321ac2172b8a27dbf5920308b1abb433ddb507a0068f24fa68320f9efebd757e
# 小さな v2 の台本を一時フォルダに作り、偽の強いモデルが答える前で止めているあいだに
# hello の s1-c1 の定義（期待の文）を書き換えて、見張りの結果が捨てられずに
# 始めた時点の定義で記録され、検証待ち（stale）として出るかを確かめる。
# 準備と cd は手前で行い、見張りだけを裏で動かす（チェックの手順の意図どおり）。
set -u
root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
for t in kantoku daihon jq git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done

d="$(mktemp -d)"
pid=""
cleanup() {
  [ -n "${d}" ] && [ -d "${d}/try-wwe-tools/hold2" ] && touch "${d}/try-wwe-tools/hold2/go" 2>/dev/null
  if [ -n "${pid}" ]; then
    kill "${pid}" 2>/dev/null
    wait "${pid}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

T="${d}/try-wwe-tools"
H="${T}/hold2"
mkdir -p "${T}" "${H}" || exit 1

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

w="${d}/try-wwe2"
sh "${T}/make.sh" "${w}" || { echo "NG: make.sh が失敗した"; exit 1; }
cd "${w}" || exit 1

( WWE_HOLD="${H}" KANTOKU_STRONG_MODEL="cmd:${T}/fake.sh" kantoku watch --root . --once --scenario hello --force > "${T}/watch2.out" 2>&1 ) &
pid=$!
# 偽物が答える前で止まるまで待つ（見張りが先に終わったら待たない）
until [ -f "${H}/started" ]; do
  kill -0 "${pid}" 2>/dev/null || break
  sleep 0.2
done
[ -f "${H}/started" ] || { cat "${T}/watch2.out"; echo "NG: 偽の強いモデルが呼ばれる前に見張りが終わった"; exit 1; }

sed -i.bak '/s1-c1:/s/と出る$/と 1 行だけ出る/' daihon/scenarios/hello.md && rm daihon/scenarios/hello.md.bak
grep -q 's1-c1:.*と 1 行だけ出る$' daihon/scenarios/hello.md || { echo "NG: s1-c1 の定義を書き換えられなかった（準備の誤り）"; exit 1; }
touch "${H}/go"
wait "${pid}"
pid=""

out="$(cat "${T}/watch2.out")"
echo "${out}"
fail=0

if printf '%s\n' "${out}" | grep -qF '結果を使いません'; then
  echo "NG: watch2.out に「結果を使いません」がある"; fail=1
fi

status_json="$(daihon status --json)" || { echo "NG: daihon status --json が失敗した"; exit 1; }
h="$(printf '%s\n' "${status_json}" | jq -c '.scenarios[] | select(.id == "hello")')"
if [ -z "${h}" ]; then
  echo "NG: daihon status --json に hello が無い"; exit 1
fi
printf '%s\n' "${h}" | jq -c '{counts, stale_checks, s1c1: ([.steps[].checks[] | select(.id == "s1-c1") | {status, record: (.record | if . then {state, by} else null end)}] | first)}'

c1="$(printf '%s\n' "${h}" | jq -r '[.steps[].checks[] | select(.id == "s1-c1") | .status] | first // "none"')"
[ "${c1}" != "none" ] || { echo "NG: hello に s1-c1 が無い"; fail=1; }
[ "${c1}" != "passed" ] || { echo "NG: s1-c1 が「通った」に数えられている（status: passed）"; fail=1; }

in_stale="$(printf '%s\n' "${h}" | jq -r '(.stale_checks // []) | index("s1-c1") != null')"
[ "${in_stale}" = "true" ] || { echo "NG: hello の stale_checks に s1-c1 が無い"; fail=1; }

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
