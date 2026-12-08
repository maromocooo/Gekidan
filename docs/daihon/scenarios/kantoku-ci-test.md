---
id: kantoku-ci-test
---

## 概要
Kantoku の CI は、Linux で CLI のビルド、見本の台本での見張り 1 回、デーモンの起動と停止までを走らせているが、Kantoku のクレートのテストは走らせていない。Kantoku のテストは Linux で一度も回したことがなく、Linux でだけ落ちる所があっても気づけない。
この行では、Kantoku の CI に、3 つのクレート（CLI・中心の部品・判定の部品）のテストを Linux で走らせる手順を足す。前からある手順はそのまま残す。
この行は linux-ci-pass から分けた、push の前に作業中のフォルダで確かめられる分。push したあとの CI の run でテストが通ったかは、linux-ci-pass が見張りだけで確かめる。

## 要件
- r1: Kantoku の CI の設定に、Linux（ubuntu-latest）で kantoku-cli・kantoku-core・kantoku-judge のテストを走らせる手順があり、テストが落ちたら CI も落ちる（落ちても続ける書き方をしない）。管理者の権限を使わない（`sudo`・`apt` を使わない）
- r2: 前からある手順（kantoku-cli のビルド、見本の台本でのモデルなしの見張り 1 回、デーモンの起動・確認・停止、宣言した Rust 1.89 でのビルド）と、走るきっかけ（`dev` と `main` への push、pull request）と、権限・使う外の部品の絞り方は残っている
- r3: 手元で、CI と同じテストのコマンドを打つと通る

## ステップ

### Step 1: CI の設定に、3 つのクレートのテストがある
- [auto] s1-c1: リポジトリのルートで `Kantoku/.github/workflows/ci.yml` を読む → `runs-on: ubuntu-latest` の job のどれかに `cargo test` を走らせる手順があり、その手順（1 つでも複数でもよい）の `cargo test` のコマンドに、`-p kantoku-cli`・`-p kantoku-core`・`-p kantoku-judge` がそろって出ている。`cargo test` を走らせる手順に `continue-on-error` が無く、`cargo test` の行に `|| true` が無い。ファイルのどこにも `sudo` と `apt` が無い
  - covers: r1
  - title: Kantoku の CI に、3 つのクレートのテストを Linux で走らせる手順がある
- [auto] s1-c2: 続けて同じファイルを読む → `on:` に `dev` と `main` への `push` と `pull_request` があり、`pull_request_target` は無く、`permissions:` は `contents: read` だけで、`uses:` は `actions/checkout` と `actions/cache` だけ。`cargo build -p kantoku-cli --release`、`watch --root . --once --scenario session-start --force --no-model`、`daemon start`・`daemon status`・`daemon stop`、`cargo +1.89 build -p kantoku-core -p kantoku-judge -p kantoku-cli` を走らせる手順が残っている
  - covers: r2
  - title: 前からある CI の手順と、走るきっかけは残っている

### Step 2: 手元でも同じテストが通る
- [auto] s2-c1: s1-c1 の手順の `cargo test` で始まるコマンドを、ファイルからそのまま読み出し、`Kantoku/` の中で同じコマンドを打って、出力を一時ファイルに残す → どのコマンドも終了コード 0 で、出力に `test result: ok` の行が 3 行以上あり、`FAILED` の行と `test result: FAILED` の行が無い
  - covers: r3
  - title: 手元でも、CI と同じテストのコマンドが通る

## メモ
- 2026-12-09: linux-ci-pass から分けた行（とりまとめ役の依頼。分け方は**代理の答え**: とりまとめ役の読み。オーナーの言葉ではない）。要件はオーナーが 12/3 に決めた linux-ci-pass の r3 のうち、Kantoku のテストを CI で走らせる所を、push の前に確かめられる形に書いたもの。中身は変えていない。
- **push のあとの確かめは、この行に入れない**: 修正ループの開発役は push しない（push は判定が「merge してよい」のあとで、とりまとめ役がする）。`origin/dev` や push した commit の CI の run を見るチェックをこの行に入れると、修正ループの中では通らず、門（担当のシナリオの自動のチェックが 1 つでも残れば「merge しない」）でこの行が入れられなくなる。push のあとの確かめ（`origin/dev` の設定と、run でテストのステップが成功していること）は、linux-ci-pass の s1-c1・s2-c1（定義は 12/3 のまま）が受け持つ。
- **Linux でだけ落ちたとき**（仮決め。代理の答えのとおり）: 手元は macOS だけで、Linux で試す道具は無い。Linux で落ちるテストが分かるのは、この行を入れて push し、CI が回ったあと。落ちたら、とりまとめ役が落ちたテストの名前と CI のログの要点（run の URL つき）を Sakka に渡す。Sakka は、手元の macOS でも同じ落ち方を再現できるチェック（パスの区切り、ファイルの並び順、OS ごとに違う置き場所など）が書けるかを見て、書けるならこの行に足す。書けないものは、落ちたテストと run の URL をこのメモに書き、この行を名指しして修正ループをもう一度回す（そのときの判定は手元の結果で出るので、Linux で直ったかは、push のあとに linux-ci-pass の s2-c1 で見る）。
- **作る側への決まり**:
  - Linux で落ちるテストは、飛ばさずに直す。Linux で意味の無いもの（macOS の launchd に載せる口など）だけを、Linux で走らせないようにする（オーナー、12/3。linux-ci-pass のメモ）。飛ばしたテストと、その理由は、とりまとめ役が締めの一覧と差分で読む（チェックにはしていない。決まった commit と比べる形にすると、あとでテストをわざと直したときに落ちるため）。
  - テストは本物のモデルを呼ばない（今までのとおり）。
  - Linux で試すための道具（Docker など）を手元に入れることは、プロジェクトの外を変えることに当たるので、開発役はしない。要るときは止まって聞く（オーナー、12/9）。
  - デスクトップのアプリ（`src-tauri`）は、Linux でビルドもテストもしない（範囲の外。linux-ci-pass のメモ）。
  - 台本（`docs/daihon/`）と、再実行用スクリプトは変えない。Gekidan の README の「`linux-ci-pass` は、まだ通っていない」の文（readme-ci-facts の s1-c3 が見ている）も、この行では変えない。
- **直す前のコードで落ちるか**（オーナー、12/8 の決まり）: s1-c1 は、いまの設定に `cargo test` の手順が無いので落ちる。s2-c1 も、読み出すコマンドが無いので落ちる（コマンドが入ったあとは、手元の macOS でテストが通ることを見る守りのチェックになる）。s1-c2 は、前からある手順を壊さないことを見る**守りのチェック**で、直す前でも通るのが正しい。
- `third-party-app` は、CI を GitHub Actions に頼るため（gekidan-ci と同じ。この行のチェックは手元のファイルとコマンドだけを見るが、作るものは GitHub Actions の設定）。先行調査は、GitHub Actions の Linux で kantoku のビルドと見張りが回ることを確かめた headless-linux（可）を共有する。
- P1 は linux-ci-pass と同じ。作る順は、分けた 3 本のうち最初（Linux でだけ落ちる所が出たら、直すのに時間がかかるので先に出す。Sakka の案）。
- Gekidan の決まり（Gekidan の `dev` のサブモジュールが指してよいのは、CI が通った commit だけ）により、push のあと Linux でテストが落ちたら、その Kantoku の commit は Gekidan の `dev` から指せない。直るまで、Kantoku の `dev` だけが先に進む。

## 変更の要約
- 2026-12-09: Kantoku の CI でテストを回す所を linux-ci-pass から分けて書いた
