---
id: rust-version-true
---

## 概要
別のプロジェクトで道具を使い始める人は、README とパッケージの宣言を見て、どの版の Rust を入れればよいかを決める。いまは宣言と実際に要る版が合っていない（GitHub の Issue #36）。Kantoku の CLI とアプリは 1.80 と宣言しているのに、土台のクレートが 1.89 を要り、Daihon と Sakka は何も宣言せず、Daihon の README は 1.85 と書いている。古い Rust を入れた人は、宣言を信じて入れたのにビルドで落ちる。
この行では、リポジトリごとに支える最低の版を決め、全部のパッケージの宣言と README に同じ値を書き、CI でその版で 1 回ビルドして、宣言が本当であり続けるようにする。手元の機械には最新の Rust しか無いので、「宣言した版で実際にビルドできる」ことは、push のあとの CI で確かめる。

## 要件
- r1: Daihon の `daihon`・`daihon-core`、Sakka の `sakka` のパッケージが、`rust-version` を `1.89` と宣言している
- r2: Kantoku の CLI のクレート（`kantoku-core`・`kantoku-judge`・`kantoku-cli`）が `rust-version` を `1.89` と、デスクトップのアプリ（`kantoku-app`）が `1.90` と宣言している（仮決め。アプリだけの依存が 1.90 を要るため）
- r3: README（英語と日本語）に、要る Rust の版が宣言と同じ値で書いてある。Gekidan（Quick start の前もって要るもの）・Daihon・Sakka は 1.89、Kantoku は CLI が 1.89・アプリが 1.90。Daihon の README の「1.85」は残っていない
- r4: Daihon・Sakka・Kantoku の CI の定義に、宣言した版（1.89）の Rust を入れてビルドする仕事がある。Kantoku では、その仕事がビルドするのは CLI のクレートで、デスクトップのアプリはビルドしない。最新の安定版でのビルドとテストは今までどおり残る

## ステップ

### Step 1: パッケージの宣言
- [auto] s1-c1: リポジトリのルートで、`Daihon`・`Sakka`・`Kantoku` の各フォルダに入って `cargo metadata --no-deps --offline --format-version 1 | jq -r '.packages[] | "\(.name) \(.rust_version)"'` を実行する → Daihon では `daihon 1.89` と `daihon-core 1.89`、Sakka では `sakka 1.89`、Kantoku では `kantoku-core 1.89`・`kantoku-judge 1.89`・`kantoku-cli 1.89`・`kantoku-app 1.90` の行が出て（版は `1.89.0`・`1.90.0` の形でもよい）、`null` と出るパッケージは無い
  - covers: r1, r2
  - title: どのパッケージも、実際に要る Rust の版を宣言している

### Step 2: README
- [auto] s2-c1: リポジトリのルートで `README.md`・`README.ja.md`・`Daihon/README.md`・`Daihon/README.ja.md`・`Sakka/README.md`・`Sakka/README.ja.md`・`Kantoku/README.md`・`Kantoku/README.ja.md` を読む → Gekidan の 2 つでは `rustup` を含む行に `1.89` がある。Daihon の 2 つと Sakka の 2 つには `1.89` があり、Daihon の 2 つには `1.85` が無い。`Kantoku/README.md` では `Desktop app` を含む行に `1.90` が、`Headless CLI` を含む行に `1.89` があり、`Kantoku/README.ja.md` では「デスクトップアプリ」で始まる箇条書きの行に `1.90` が、「画面なしの CLI」を含む箇条書きの行に `1.89` がある
  - covers: r3
  - title: 8 つの README に、宣言と同じ Rust の版が書いてある

### Step 3: CI の定義
- [auto] s3-c1: リポジトリのルートで `Daihon/.github/workflows/ci.yml`・`Sakka/.github/workflows/ci.yml`・`Kantoku/.github/workflows/ci.yml` を読む → 3 つともに、`rustup toolchain install` と `1.89` の両方を含む行と、`cargo +1.89 build` を含む行がある。今までの仕事も残っていて、Daihon と Sakka には `rustup toolchain install stable` を含む行と `cargo test` を含む行が、Kantoku には `rustup toolchain install stable` を含む行と `cargo build -p kantoku-cli --release` を含む行がある。Kantoku の `cargo +1.89 build` を含む行には `-p kantoku-cli` があり、`--workspace` は無い
  - covers: r4
  - title: 3 つの CI に、宣言した版でビルドする仕事がある

## メモ
- 2026-12-06（未明）: GitHub の Issue #36 から書いた（とりまとめ役の依頼）。オーナーの言葉（12/5 23 時）:「8. #36（rust-version が実際に要る版と合っていない）」。作る順は 8 番目。
- 実際に要る版（とりまとめ役が `Cargo.lock` とコードから読んだ事実。古い版でのビルドは試していない）: `daihon-core` が Rust 1.89 からの機能（ファイルのロック）を使うので、Daihon・Sakka・Kantoku の CLI はどれも 1.89 以上が要る。依存でいちばん高いのは、Daihon が 1.88、Sakka が 1.85、Kantoku の CLI が 1.89。Kantoku のアプリはアプリだけの依存（tauri など）が 1.90 を要る。
- 仮決め（オーナーに確かめる。聞きたかったこと）: Kantoku のアプリだけ 1.90 にした（CLI を使うだけの人に 1.90 を求めないため。とりまとめ役のお勧めどおり）。Issue の「リポジトリの中で同じ値に」とは違う。オーナーが「Kantoku は全部 1.90」を選んだら、r2・r3 と s1-c1・s2-c1 の Kantoku の値を直し、CI の版も 1.90 にする。
- **手元では古い版の Rust を入れない**（入れると `~/Gekidan` の外の `~/.rustup` に書くため。チェックでも開発役でも入れない）。「宣言した版で実際にビルドできる」ことは、push のあとの CI でしか確かめられない。修正ループの門は push のあとにしか通らないチェックを通せない（Issue #6）ので、チェックは手元で読める宣言・README・CI の定義だけにした。**merge のあと、とりまとめ役が 3 つのリポジトリの CI が 1.89 の仕事まで通るのを確かめる**（落ちたら、宣言か依存を直す新しい行にする）。
- s3-c1 は CI の書き方を `rustup toolchain install` と `cargo +1.89 build` に縛った（いまの CI が `rustup toolchain install stable` で入れているのに合わせた。他社の action で入れる形にすると、外のものに頼る所が増えるため。Sakka の判断）。版を `Cargo.toml` から読む書き方は、このチェックでは通らない（宣言と CI の値がずれたときは s1-c1 と s3-c1 のどちらかが落ちる）。
- Kantoku の CI は、いまもデスクトップのアプリをビルドしていない（画面のためのライブラリが要るため。CI の定義の注釈）。1.89 の仕事も CLI のクレート（`-p kantoku-cli` で `kantoku-core`・`kantoku-judge` も一緒にビルドされる）だけにする。アプリの 1.90 は CI では確かめない（オーナーが手元で `npm run tauri dev` で起動するときに、最新の Rust で動くことだけが分かる）。
- Gekidan の Quick start の CI（ランナーに入っている Rust をそのまま使う）は変えない。Gekidan の README の Quick start の文に版を書き足すのは、readme-own-project（Quick start の次の節を見る）と quick-start（Quick start のコードブロックの行を数える）のチェックに触らない、コードブロックの外の文だけ（Sakka の読み）。
- s1-c1 の `cargo metadata --no-deps --offline` が、git から取る依存（`daihon-core`）を持つ Sakka と Kantoku でも、ネットにつながずに宣言を読めるかは、Sakka はこの回で試せていない（この実行で許されたコマンドに無かった）。とりまとめ役が初めの見張りの前に 1 回打って確かめる。読めないときは、各 `Cargo.toml` の `rust-version` の行（ワークスペースから受け継ぐ書き方を含む）を読む形にチェックを直す。
- s1-c1・s2-c1・s3-c1 は、どれも直す前では落ちる（Daihon と Sakka は宣言が無く `null`、Kantoku の CLI とアプリは 1.80、Daihon の README は 1.85、CI に 1.89 の仕事が無い）。
- `third-party-app` は、宣言が本当であることを GitHub Actions の CI（と rustup が古い版を入れること）で確かめるため（linux-ci-pass と同じ）。先行調査は、GitHub Actions の Linux で kantoku をビルドできることを確かめた headless-linux（可）を共有した。ほかのフラグの条件には当たらない（最低の版を宣言して CI でその版でビルドする形は、多くの Rust のプロジェクトに前例がある）。P1 は、別のプロジェクトで使い始める人が最初のビルドで当たるため（Sakka の案）。after は先行調査だけ（結果は可なので待たない）。
- 2026-12-06（04 時）: 修正ループが開発役の「原因は台本」の報告で止まった（発見 f-20261206-rust-version-true-stuck-1）。s3-c1 が Kantoku の CI にも `cargo test` の行を求めていたが、Kantoku の CI には前から `cargo test` の行が無い（とりまとめ役が確かめた。Linux の CI でテストを回すのは別の Issue #13）。Kantoku の「今までの仕事」を `rustup toolchain install stable` の行と `cargo build -p kantoku-cli --release` の行に直した。Daihon と Sakka の期待、1.89 の仕事の期待、s1-c1・s2-c1 は変えていない。直す前（1.89 の行が無い）では今も落ちる。

## 変更の要約
- 2026-12-06: Rust の版の宣言・README・CI を合わせる確かめを書いた
- 2026-12-06: Kantoku の CI で残っているはずの仕事を、テストでなく CLI のビルドに直した
