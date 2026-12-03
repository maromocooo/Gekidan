---
id: linux-ci-pass
---

## 概要
オーナーのコードは Linux の機械にもあり、Gekidan は OSS として公開する。これまで Kantoku・Daihon・Sakka は macOS の機械でしかビルドもテストもしておらず、Linux で動くかは分からなかった。
Linux で落ちる所を、実機の Ubuntu で見張りを走らせる watch-on-linux まで待たずに見つけて直せるよう、3 つのリポジトリの CI を GitHub Actions の Linux で走らせ、ビルドに加えてテストまで通す。CI は普段のブランチへの push と pull request のたびに走り、結果は各リポジトリの README の印で、リポジトリを開いた人にも分かる。
Kantoku のデスクトップのアプリ（画面のライブラリが要り、管理者の権限なしでは入らない）、Gekidan 自身の台本の再実行用スクリプト（macOS にしかない道具や手元の置き場所を前提にしているものがある）、macOS の launchd に載せる口は、このシナリオの範囲の外にする。実機の Ubuntu での確認は watch-on-linux で扱う。

## 要件
- r1: Kantoku・Daihon・Sakka の 3 つのリポジトリに CI があり、GitHub Actions の Linux（ubuntu-latest）で、管理者の権限を使わずに走る
- r2: CI は普段のブランチ（Kantoku と Daihon は dev、Sakka は main）への push と、そのブランチへの pull request のたびに走る
- r3: Kantoku の CI で、kantoku-cli のビルド、見本の台本でのモデルなしの見張り 1 回、デーモンの起動・確認・停止に加えて、kantoku-cli・kantoku-core・kantoku-judge のテストが Linux で通る
- r4: Daihon の CI でワークスペース全体のビルドとテストが、Sakka の CI でビルドとテストが Linux で通る
- r5: 3 つのリポジトリの README の先頭に CI の結果の印があり、普段のブランチの最新の結果（通った・落ちた）が分かる

## ステップ

### Step 1: CI が普段のブランチで Linux で走るようになっている
- [auto] s1-c1: `git -C ~/Gekidan/Kantoku fetch -q origin && git -C ~/Gekidan/Kantoku show origin/dev:.github/workflows/ci.yml` を実行する → `runs-on: ubuntu-latest` で、`on:` に `dev` への `push` と `pull_request` があり、`cargo build -p kantoku-cli --release`、`kantoku watch --root . --once --scenario session-start --force --no-model`、`kantoku daemon start`・`status`・`stop`、kantoku-cli・kantoku-core・kantoku-judge の `cargo test` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2
- [auto] s1-c2: `git -C ~/Gekidan/Daihon fetch -q origin && git -C ~/Gekidan/Daihon show origin/dev:.github/workflows/ci.yml` を実行する → `runs-on: ubuntu-latest` で、`on:` に `dev` への `push` と `pull_request` があり、`cargo build --workspace` と `cargo test --workspace` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2
- [auto] s1-c3: `git -C ~/Gekidan/Sakka fetch -q origin && git -C ~/Gekidan/Sakka show origin/main:.github/workflows/ci.yml` を実行する → `runs-on: ubuntu-latest` で、`on:` に `main` への `push` と `pull_request` があり、`cargo build` と `cargo test` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2

### Step 2: Linux でビルドとテストが通る
- [auto] s2-c1: Kantoku の `origin` の URL から GitHub の所有者とリポジトリの名前を取り、GitHub の公開の API（認証なし）で、`origin/dev` の先頭の commit（`git -C ~/Gekidan/Kantoku rev-parse origin/dev`）に対する `ci.yml` の push の run と、その job のステップを読む → その commit の run があって `conclusion` が `success` で、kantoku-cli のビルド、見張り、デーモンの起動・確認・停止、kantoku-cli・kantoku-core・kantoku-judge のテストのステップがどれも `success`（`skipped` は無い）
  - covers: r3
- [auto] s2-c2: Daihon でも同じく、`origin/dev` の先頭の commit に対する `ci.yml` の push の run と、その job のステップを読む → その commit の run があって `conclusion` が `success` で、ワークスペースのビルドとテストのステップがどちらも `success`（`skipped` は無い）
  - covers: r4
- [auto] s2-c3: Sakka でも同じく、`origin/main` の先頭の commit に対する `ci.yml` の push の run と、その job のステップを読む → その commit の run があって `conclusion` が `success` で、ビルドとテストのステップがどちらも `success`（`skipped` は無い）
  - covers: r4

### Step 3: README の印で分かる
- [auto] s3-c1: `git -C ~/Gekidan/Kantoku show origin/dev:README.md`、`git -C ~/Gekidan/Daihon show origin/dev:README.md`、`git -C ~/Gekidan/Sakka show origin/main:README.md` を実行する → 3 つとも最初の 10 行の中に、自分のリポジトリの `actions/workflows/ci.yml/badge.svg` を指す画像があり、Kantoku と Daihon は `branch=dev`、Sakka は `branch=main` が付いている
  - covers: r5
- [auto] s3-c2: 続けて、その 3 つの印の画像を `curl -sL` で取る → 3 つとも、返る SVG の中に `passing` がある
  - covers: r5

## メモ
- 範囲（「全部」がどこまでか）は、とりまとめ役の代理回答の案で書いた（3 つのリポジトリの CI がビルドとテストまで Linux で通り、push と pull request で走り、README の印で分かる、まで）。オーナーにまだ確かめていない。
- 範囲の外: Kantoku のデスクトップのアプリ（`src-tauri`）の Linux でのビルド、Gekidan 自身の台本の再実行用スクリプト 87 個を Linux で回すこと（うち 19 個は `textutil`、20 個は `$HOME/Gekidan` の置き場所を前提にしている）、`daemon install`・`uninstall`（macOS の launchd 専用）、実機の Ubuntu での確認（watch-on-linux）。
- 2026-12-03 時点で、3 つのリポジトリの `ci.yml` は試し用のブランチで ubuntu-latest で成功しているが、まだ dev・main には入っていない。Kantoku のクレートのテストは Linux では一度も回しておらず、ここで落ちる所が出たら直すのがこのシナリオの中心になる。Linux で落ちるテストは、飛ばさずに直す。launchd のように Linux で意味の無いものだけを Linux で走らせないようにする。
- Step 2・Step 3 は GitHub の上の状態を読むので、外の状態に頼る（12/2 の sakka-auto-commit の s1-c2 は、変わりうる外の状態に頼って落ちた）。そのため、run は「いま手元から見える `origin` の先頭の commit」に対するものに絞った。API が読めないとき・その commit の run がまだ終わっていないときは、再実行用スクリプトは落ちたにせず終了コード 77 で返す。
- 印の画像の文言（`passing`）は GitHub の印の画像の表示に頼る。
- Gekidan 自身のリポジトリには CI を足していない（とりまとめ役が確かめた事実では CI は 3 つのリポジトリ）。
