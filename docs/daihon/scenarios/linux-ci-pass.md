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
- r5: 3 つのリポジトリの README の先頭に CI の結果の印があり、印は普段のブランチを明示して（Sakka も main を明示する）、そのブランチの最新の結果（通った・落ちた）が分かる
- r6: CI の run を根拠にした結果を状態に記録する口があり、記録は人の確認とも強いモデルの確認とも見分けがつく形（例: `by: ci`）で run の URL つきで残り、`daihon status` とページでも人の確認と見分けがつく
- r7: Kantoku と Gekidan の README に「デスクトップのアプリは macOS のみ。見張りと CLI は Linux でも動く」ことがはっきり書いてある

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
- [auto] s3-c3: `git -C ~/Gekidan/Kantoku show origin/dev:README.md`、`git -C ~/Gekidan/Kantoku show origin/dev:README.ja.md`、`git -C ~/Gekidan fetch -q origin && git -C ~/Gekidan show origin/main:README.md` を実行する → 3 つとも、デスクトップのアプリは macOS のみで、見張りと CLI は Linux でも動くことが、一文ではっきり書いてある（英語の README では同じ意味の英文）
  - covers: r7

### Step 4: CI の結果が、人の確認と見分けがつく形で残る
- [auto] s4-c1: `cd ~/Gekidan && jq '{result, by, actor, evidence}' docs/daihon/state/spikes/headless-linux.json` と `daihon validate` を実行する → `result` が `go` で、`by` は `human` でも `model` でもない、CI の結果と分かる値（例: `ci`）。`evidence` に Kantoku の `ci.yml` の run の URL（`https://github.com/` で始まり `/actions/runs/` を含む）がある。`daihon validate` はエラーが 0 件
  - covers: r6
- [auto] s4-c2: 続けて `daihon status` と `daihon view --out .tmp/ci-view.html && sed -e 's/<[^>]*>/ /g' .tmp/ci-view.html > .tmp/ci-view.txt` を実行する → `daihon status` と `.tmp/ci-view.txt` のどちらにも、先行調査 `headless-linux` の可が、CI の結果だと分かる言葉と run の URL つきで出て、人が確かめた結果としては出ていない
  - covers: r6

## メモ
- 範囲（「全部」がどこまでか）は、2026-12-03 にオーナーが確かめた: 3 つのリポジトリで Kantoku のクレートのテストまで。デスクトップのアプリと Gekidan 自身の台本は外（Gekidan 自身の台本は portable-scripts と own-ci-watch で扱う）。
- 2026-12-03（オーナー）: README に「アプリは macOS のみ。見張りと CLI は Linux でも動く」とはっきり書く（r7、s3-c3）。書く README は、アプリのある Kantoku（`README.md` と `README.ja.md`）と、全体を束ねる Gekidan の `README.md`（とりまとめ役の案。Daihon と Sakka にはアプリが無いので書かない）。README を英語を主にする作業は別の段でオーナーが予定しているので、ここでは文の意味だけを確かめる。
- 2026-12-03（オーナーの回答）: 書く README は上のとりまとめ役の案のまま（Kantoku の `README.md`・`README.ja.md` と、Gekidan の `README.md`）とオーナーが決めた。
- 2026-12-03（オーナー）: Sakka の README の印も `branch=main` を明示する（r5 に書き足した。s3-c1 はもともと `branch=main` を確かめているので変えていない）。
- 2026-12-03（オーナー）: 先行調査 headless-linux の結果が、CI の run を読んだのに `by: human`・名義「とりまとめ役」で記録されていた。人の確認でないものが「人」として残ると、オーナーがページで確かめたものと見分けがつかなくなる。そこで、CI の run を根拠に記録する口を r6 として足した（Step 4）。
  - 口の形（`by: ci` にするか別の持ち方にするか、どのコマンドで記録するか）は、オーナーの例（`by: ci` に run の URL を添える）を出発点に作る側が決める。`by` の値を足すなら形式の仕様（Daihon の `docs/scenario-format.md` 18.1・18.3）と形式チェックも合わせて直す。
  - 今の headless-linux の記録は、とりまとめ役が仮に `by: model`・名義「claude（とりまとめ役。CI の run を読んで記録）」・根拠の頭に「人の確認ではない。」と run の URL、に直したもの。口ができたら、その口で記録し直す（s4-c1 は、記録し直すまで `by` が `model` なので落ちる）。
  - エージェントは `by: human` で記録しない決まりは、CLAUDE.md と AGENTS.md に入った（台本の外）。
- 範囲の外: Kantoku のデスクトップのアプリ（`src-tauri`）の Linux でのビルド、Gekidan 自身の台本の再実行用スクリプト 87 個を Linux で回すこと（うち 19 個は `textutil`、20 個は `$HOME/Gekidan` の置き場所を前提にしている）、`daemon install`・`uninstall`（macOS の launchd 専用）、実機の Ubuntu での確認（watch-on-linux）。
- 2026-12-03 時点で、3 つのリポジトリの `ci.yml` は試し用のブランチで ubuntu-latest で成功しているが、まだ dev・main には入っていない。Kantoku のクレートのテストは Linux では一度も回しておらず、ここで落ちる所が出たら直すのがこのシナリオの中心になる。Linux で落ちるテストは、飛ばさずに直す。launchd のように Linux で意味の無いものだけを Linux で走らせないようにする。
- Step 2・Step 3 は GitHub の上の状態を読むので、外の状態に頼る（12/2 の sakka-auto-commit の s1-c2 は、変わりうる外の状態に頼って落ちた）。そのため、run は「いま手元から見える `origin` の先頭の commit」に対するものに絞った。API が読めないとき・その commit の run がまだ終わっていないときは、再実行用スクリプトは落ちたにせず終了コード 77 で返す。
- 印の画像の文言（`passing`）は GitHub の印の画像の表示に頼る。
- Gekidan 自身のリポジトリの CI は、own-ci-watch として別のシナリオにした（2026-12-03、オーナーがお勧めどおりとした）。
- s3-c3・s4-c2 は portable-scripts の決まりに合わせ、macOS にしかないコマンドを使わずに書いた。
- 2026-12-04（昼）: r7 の README の一文は、公開の線の readme-english の r5 でも受け持つ（このシナリオを線の外に出しても、公開に要るため）。同じ文で両方を満たせる。dev を main に入れて README の印を `branch=main` に書き換えるときは、s3-c1 の文も直す。
