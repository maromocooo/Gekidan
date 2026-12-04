#!/usr/bin/env bash
# daihon-check: copy-build-no-stale/s1-c1
# def-hash: sha256:c7bfe03957355c411f79ef4f6f0668c756e67aac6b0a31a33baf27018159fb5f
# 外のクレートに依存しない Cargo のパッケージ greet と小さな v2 の台本を一時フォルダに作り、
# 作業中のフォルダではテストをビルドせずに（cargo build --release だけ）、
# 偽の強いモデル（写しの中で target/release/greet と cargo test --offline を走らせる）で 1 回見張ったあと、
# 作業中のフォルダで何も消さずに cargo test --offline が通り、写しが消え、
# target に消えた写しの場所が残っていないことを確かめる。
# 決まった場所を作りっぱなしにしないよう、ROOT の代わりに毎回新しい一時フォルダを使う。
set -u
root="$(pwd)"
export PATH="${root}/.tools/bin:${HOME}/.cargo/bin:${PATH}"
for t in kantoku cargo git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

T="${d}/try-copy-build-tools"
W="${d}/try-copy-build"
mkdir -p "${T}" || exit 1

# --- fake.sh: Kantoku の README の cmd: の書き方に従う偽の強いモデル
{
  echo '#!/bin/sh'
  printf "T='%s'\n" "${T}"
  cat <<'FAKE'
prompt=$(cat)
case "${prompt}" in
  *KANTOKU_VERIFY_RESULT*)
    target/release/greet > "${T}/seen.txt" 2>>"${T}/fake.log"
    cargo test --offline >>"${T}/fake.log" 2>&1
    echo "test $?" >> "${T}/seen.txt"
    draft=$(printf '%s\n' "${prompt}" | sed -n 's/^- 書く場所（リポジトリのルートから）: //p' | head -n 1)
    mkdir -p "$(dirname "${draft}")"
    { echo '#!/usr/bin/env bash'
      printf '%s\n' "${prompt}" | grep -E '^# (daihon-check|def-hash):' | head -n 2
      echo 'cargo test --offline'; } > "${draft}"
    echo 'KANTOKU_VERIFY_RESULT: passed'
    echo 'KANTOKU_VERIFY_SUMMARY: fake: cargo test --offline が通った' ;;
  *)
    echo 'KANTOKU_SUMMARY: fake: 何も変えなかった' ;;
esac
exit 0
FAKE
} > "${T}/fake.sh"
chmod +x "${T}/fake.sh"

rm -rf "${W}" "${T}/seen.txt" "${T}/snaps"
mkdir -p "${T}/snaps"

# --- パッケージ greet と小さな v2 の台本
mkdir -p "${W}/src" "${W}/tests" "${W}/fixtures" "${W}/daihon/personas" "${W}/daihon/scenarios" || exit 1
cd "${W}" || exit 1
cat > Cargo.toml <<'X'
[package]
name = "greet"
version = "0.1.0"
edition = "2021"

[dependencies]
X
cat > src/main.rs <<'X'
fn main() {
    println!("hi");
}
X
printf 'hi\n' > fixtures/greeting.txt
cat > tests/greet.rs <<'X'
use std::path::Path;
use std::process::Command;

#[test]
fn fixture_says_hi() {
    let p = Path::new(env!("CARGO_MANIFEST_DIR")).join("fixtures/greeting.txt");
    let s = std::fs::read_to_string(p).expect("read fixture");
    assert_eq!(s.trim(), "hi");
}

#[test]
fn binary_says_hi() {
    let out = Command::new(env!("CARGO_BIN_EXE_greet")).output().expect("run greet");
    assert_eq!(String::from_utf8_lossy(&out.stdout).trim(), "hi");
}
X
printf 'script_dir = "daihon"\n' > .daihon.toml
cat > daihon/spec.md <<'X'
---
daihon: 2
project: greet
title: あいさつのビルドの試験台
---

# あいさつのビルドの試験台

## 目的
`greet` を実行すると `hi` と出る。
X
cat > daihon/personas/dev.md <<'X'
---
id: dev
name: 開発する人
---

## 人物像
ひとりで小さな Rust のプロダクトを開発している。

## 目的
テストが通ることを確かめたい。

## 前提知識
- シェルと cargo の基本操作は分かる
X
cat > daihon/scenarios.md <<'X'
# シナリオ一覧

## シナリオ
- `build` [P1] @dev: ビルドしてテストが通ることを確かめる

## メモ
- 試験用の小さな台本
X
cat > daihon/scenarios/build.md <<'X'
---
id: build
---

## 概要
ビルドしてテストを走らせると通る。

## 要件
- r1: `cargo test --offline` が通る

## ステップ

### Step 1: テストが通る
- [auto] s1-c1: `cargo test --offline` を実行する → 終了コード 0 で終わる
  - covers: r1
X
printf 'target/\n' > .gitignore
git init -q || exit 1
git add -A || exit 1
git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: commit できない"; exit 1; }

cargo build --release --offline || { echo "NG: 準備の cargo build --release --offline が失敗した"; exit 1; }
# 見張りの前には作業中のフォルダでテストをビルドしない（cargo test も cargo build --tests も打たない）

KANTOKU_SNAPSHOT_DIR="${T}/snaps" KANTOKU_STRONG_MODEL="cmd:${T}/fake.sh" kantoku watch --root . --once --scenario build --force
echo "見張りの終了コード: $?"

out="$(cargo test --offline 2>&1)"
code=$?
echo "${out}"

fail=0

echo "--- seen.txt"
cat "${T}/seen.txt" 2>/dev/null
grep -qx 'hi' "${T}/seen.txt" 2>/dev/null || { echo "NG: seen.txt に hi の行が無い"; fail=1; }
grep -qx 'test 0' "${T}/seen.txt" 2>/dev/null || { echo "NG: seen.txt に test 0 の行が無い"; fail=1; }

[ "${code}" -eq 0 ] || { echo "NG: 見張りのあとの cargo test の終了コードが ${code}"; fail=1; }
results="$(printf '%s\n' "${out}" | grep 'test result:')"
if [ -z "${results}" ]; then
  echo "NG: test result: の行が無い"; fail=1
else
  bad="$(printf '%s\n' "${results}" | grep -v ' 0 failed')"
  [ -z "${bad}" ] || { echo "NG: 0 failed でない test result: の行がある: ${bad}"; fail=1; }
  passed="$(printf '%s\n' "${results}" | sed -n 's/.* \([0-9][0-9]*\) passed.*/\1/p' | awk '{s+=$1} END {print s+0}')"
  [ "${passed}" -eq 2 ] || { echo "NG: 通ったテストが合わせて ${passed} 個（2 個のはず）"; fail=1; }
fi

echo "--- ls -A snaps"
left="$(ls -A "${T}/snaps" 2>&1)"
echo "${left}"
[ -z "${left}" ] || { echo "NG: ${T}/snaps が空ではない"; fail=1; }

echo "--- grep -rl try-copy-build-tools/snaps/ target"
hits="$(grep -rl "try-copy-build-tools/snaps/" target 2>/dev/null)"
echo "${hits}"
[ -z "${hits}" ] || { echo "NG: target に消えた写しの場所を含むファイルがある"; fail=1; }

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
