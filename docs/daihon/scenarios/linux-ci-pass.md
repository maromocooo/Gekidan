---
id: linux-ci-pass
---

## 概要
オーナーのコードは Linux の機械にもあり、Gekidan は OSS として公開する。これまで Kantoku・Daihon・Sakka は macOS の機械でしかビルドもテストもしておらず、Linux で動くかは分からなかった。
Linux で落ちる所を、実機の Ubuntu で見張りを走らせる watch-on-linux まで待たずに見つけて直せるよう、3 つのリポジトリの CI を GitHub Actions の Linux で走らせ、ビルドに加えてテストまで通す。CI は普段のブランチへの push と pull request のたびに走り、結果は各リポジトリの README の印で、リポジトリを開いた人にも分かる。
Kantoku のデスクトップのアプリ（画面のライブラリが要り、管理者の権限なしでは入らない）、Gekidan 自身の台本の再実行用スクリプト（macOS にしかない道具や手元の置き場所を前提にしているものがある）、macOS の launchd に載せる口は、このシナリオの範囲の外にする。実機の Ubuntu での確認は watch-on-linux で扱う。
この行は、作る行ではなく、push したあとの状態を見張りだけで確かめる行にした。作るのは、Kantoku の CI でテストを回す行、README の印の行、CI の結果を記録する口の行の 3 本で、それらが入って push され、CI が回ったあとに、この行のチェックが通る。

## 要件
- r1: Kantoku・Daihon・Sakka の 3 つのリポジトリに CI があり、GitHub Actions の Linux（ubuntu-latest）で、管理者の権限を使わずに走る
- r2: CI は普段のブランチ（3 つとも dev。12/6 からの決まり）への push と、そのブランチへの pull request のたびに走る
- r3: Kantoku の CI で、kantoku-cli のビルド、見本の台本でのモデルなしの見張り 1 回、デーモンの起動・確認・停止に加えて、kantoku-cli・kantoku-core・kantoku-judge のテストが Linux で通る
- r4: Daihon の CI でワークスペース全体のビルドとテストが、Sakka の CI でビルドとテストが Linux で通る
- r5: 3 つのリポジトリの README の先頭に CI の結果の印があり、印はブランチを明示して（12/3 の決めは Kantoku と Daihon が dev、Sakka が main。どのブランチにするかを 12/9 にオーナーに聞いている）、そのブランチの最新の結果（通った・落ちた）が分かる
- r6: CI の run を根拠にした結果を状態に記録する口があり、記録は人の確認とも強いモデルの確認とも見分けがつく形（例: `by: ci`）で run の URL つきで残り、`daihon status` とページでも人の確認と見分けがつく
- r7: Kantoku と Gekidan の README に「デスクトップのアプリは macOS のみ。見張りと CLI は Linux でも動く」ことがはっきり書いてある

## ステップ

### Step 1: CI が普段のブランチで Linux で走るようになっている
- [auto] s1-c1: `git -C ~/Gekidan/Kantoku fetch -q origin && git -C ~/Gekidan/Kantoku show origin/dev:.github/workflows/ci.yml` を実行する → `runs-on: ubuntu-latest` で、`on:` に `dev` への `push` と `pull_request` があり、`cargo build -p kantoku-cli --release`、`kantoku watch --root . --once --scenario session-start --force --no-model`、`kantoku daemon start`・`status`・`stop`、kantoku-cli・kantoku-core・kantoku-judge の `cargo test` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2
- [auto] s1-c2: `git -C ~/Gekidan/Daihon fetch -q origin && git -C ~/Gekidan/Daihon show origin/dev:.github/workflows/ci.yml` を実行する → `runs-on: ubuntu-latest` で、`on:` に `dev` への `push` と `pull_request` があり、`cargo build --workspace` と `cargo test --workspace` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2
- [auto] s1-c3: `git -C ~/Gekidan/Sakka fetch -q origin && git -C ~/Gekidan/Sakka show origin/dev:.github/workflows/ci.yml` を実行する → `runs-on: ubuntu-latest` で、`on:` に `dev` への `push` と `pull_request` があり、`cargo build` と `cargo test` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2

### Step 2: Linux でビルドとテストが通る
- [auto] s2-c1: Kantoku の `origin` の URL から GitHub の所有者とリポジトリの名前を取り、GitHub の公開の API（認証なし）で、`origin/dev` の先頭の commit（`git -C ~/Gekidan/Kantoku rev-parse origin/dev`）に対する `ci.yml` の push の run と、その job のステップを読む → その commit の run があって `conclusion` が `success` で、kantoku-cli のビルド、見張り、デーモンの起動・確認・停止、kantoku-cli・kantoku-core・kantoku-judge のテストのステップがどれも `success`（`skipped` は無い）
  - covers: r3
- [auto] s2-c2: Daihon でも同じく、`origin/dev` の先頭の commit に対する `ci.yml` の push の run と、その job のステップを読む → その commit の run があって `conclusion` が `success` で、ワークスペースのビルドとテストのステップがどちらも `success`（`skipped` は無い）
  - covers: r4
- [auto] s2-c3: Sakka でも同じく、`origin/dev` の先頭の commit に対する `ci.yml` の push の run と、その job のステップを読む → その commit の run があって `conclusion` が `success` で、ビルドとテストのステップがどちらも `success`（`skipped` は無い）
  - covers: r4

### Step 3: README の印で分かる
- [auto] s3-c1: `git -C ~/Gekidan/Kantoku show origin/dev:README.md`、`git -C ~/Gekidan/Daihon show origin/dev:README.md`、`git -C ~/Gekidan/Sakka show origin/main:README.md` を実行する → 3 つとも最初の 10 行の中に、自分のリポジトリの `actions/workflows/ci.yml/badge.svg` を指す画像があり、Kantoku と Daihon は `branch=dev`、Sakka は `branch=main` が付いている
  - covers: r5
- [auto] s3-c2: 続けて、その 3 つの印の画像を `curl -sL` で取る → 3 つとも、返る SVG の中に `passing` がある
  - covers: r5
- [auto] s3-c3: リポジトリのルートで、作業中のフォルダの `Kantoku/README.md`・`Kantoku/README.ja.md`・`README.md` を読む → 3 つとも、デスクトップのアプリは macOS のみで、見張りと CLI は Linux でも動くことが、一文ではっきり書いてある（英語の README では同じ意味の英文）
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
- 2026-12-09: 修正ループで作れる形に組み直した（とりまとめ役の依頼。分け方とブランチは**代理の答え**: とりまとめ役の読み。オーナーの言葉ではない）。要件の中身（12/3 にオーナーが決めたこと）は変えていない。
  - **組み直した理由**（とりまとめ役が 12/9 に確かめた事実）: s1-c1・s2-c1・s3-c1 は `origin/dev` や push した commit の CI の run を見ていて、修正ループの開発役は push しないので、修正ループの中では通らない。門（担当のシナリオの自動のチェックが 1 つでも残れば「merge しない」）と組み合わさって、この行はいまの形のままでは入れられなかった。また r6（CI の結果を記録する口）は Daihon の共通の部品に足す新しい機能で、ほかの要件とは直す所も大きさも違う。
  - **分け方**: 作る所を 3 本の行に分け、この行のすぐ上に作る順に並べた。kantoku-ci-test（r3 のうち、Kantoku の CI にテストの手順を足し、手元でも通る所。push の前に確かめられる）→ readme-ci-badge（r5 のうち、Kantoku と Daihon の README に印を足す所）→ ci-result-record（r6 の口）。この行は、3 本に after で縛り、**修正ループでは回さない。開発役に作らせるものは無い**。3 本が入ってとりまとめ役が push し、CI が回ったあとに、修正ループなしで `kantoku watch --scenario linux-ci-pass` を走らせて確かめる（quick-start-ci と同じ扱い）。
  - チェックの id と、落ちている 5 個（s1-c1・s2-c1・s3-c1・s4-c1・s4-c2）の定義は変えていない。s1-c1・s2-c1 が、kantoku-ci-test の push のあとの確かめ（`origin/dev` の設定と、run でテストのステップが成功していること）にあたる。s4-c1・s4-c2 は、ci-result-record ができて、先行調査 headless-linux の結果をその口で記録し直したあとに通る。
  - **ブランチ**: 12/6 から 4 つのリポジトリとも `dev` で作業する（dev-everywhere）ので、Sakka も `dev` を見る形にした（r2、s1-c3、s2-c3）。3 つの `ci.yml` は、どれも `dev` と `main` への push と pull request で走る（とりまとめ役が確かめた事実）。
  - **印（r5、s3-c1）は、まだ直していない**: 印にどのブランチを付けるか（3 つとも公開した状態の `main` か、作業の枝の `dev` か、12/3 の決めのまま Kantoku と Daihon は `dev`、Sakka は `main` か）をオーナーに聞いている。答えが来たら、r5 と s3-c1（README を読む場所を Sakka も `origin/dev` にすることと、印の `branch=`）を一緒に直し、readme-ci-badge の詳細を書く。s3-c1 はいまも落ちているので、直しても失われる記録は無い。
  - **s3-c3（r7）は作業中のフォルダを読む形にした**: README の一文は push を待たずに確かめられ、`origin` を見るとほかの行の修正ループの見張り直しを止めうるため。読むファイルは前と同じ 3 つ（Kantoku の `README.md`・`README.ja.md` と Gekidan の `README.md`）。
  - **直す前のコードで落ちるか**（オーナー、12/8 の決まり）: 定義を変えた s1-c3・s2-c3・s3-c3 は、見る場所を変えただけの**守りのチェック**で、いまの状態でも通るのが正しい（Sakka の `dev` の `ci.yml` と run、3 つの README の一文は、もうある）。新しく落ちることを見るチェックは、この行には足していない（落ちることは、定義を変えていない 5 個が見る）。
  - **CI が Linux で落ちたとき**: この行で修正ループを回しても push の前には通らない。落ちた理由を材料に、作る側の行（Kantoku のテストなら kantoku-ci-test）で直す（kantoku-ci-test のメモ）。
  - **Gekidan の README の「`linux-ci-pass` は、まだ通っていない」の文**（readme-ci-facts の r4・s1-c3 が見ている）: 今回は行を足していない。s2-c1（Kantoku のテストが CI で通る）が通ったら、とりまとめ役が Sakka に頼み、Sakka がそのときの事実（この行のどこまでが通ったか）に合わせて、README の文と readme-ci-facts の r4・s1-c3 を一緒に直す小さな行を書く（Sakka の判断。書く文が、r6 まで済んでいるかで変わるため）。作る側の 3 本の開発役は、この文と s1-c3 を変えない。
  - Gekidan の決まり（Gekidan の `dev` のサブモジュールが指してよいのは、CI が通った commit だけ）により、Kantoku の CI にテストを足して push し、Linux で落ちたら、その commit は Gekidan の `dev` から指せない。直るまで、Kantoku の `dev` だけが先に進む。

## 変更の要約
- 2026-12-09: push のあとに見張りだけで確かめる行にし、Sakka も dev を見て、README の一文は手元で見る形にした
