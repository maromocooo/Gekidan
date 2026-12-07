---
id: gekidan-ci
---

## 概要
Gekidan のリポジトリには、入口の道具 gekidan のクレートがある。Gekidan の CI は README の Quick start をそのまま打つだけで、gekidan はビルドもテストもしない。gekidan を変えて壊しても、手元で気づかなければ、そのまま公開の入口に入ってしまう。
オーナーの言葉（12/7）「8・9: tag の前に入れてください。gekidan を CI でビルドしてテストすること、gekidan に build-info を持たせて『道具がいまのソースと同じか』に入れること、の 2 つです。Quick start の 4 行には入れなくて構いません。」
この行では、Gekidan の CI に、gekidan をビルドしてテストする仕事を、Quick start とは別に足す。README の Quick start の最初のコードブロックと、それを打つ仕事は変えない。

## 要件
- r1: Gekidan の CI に、`gekidan/` のクレートを `--locked` でビルドし、テストを全部走らせる仕事がある。Linux（ubuntu-latest）で、`dev` と `main` への push と pull request で走る
- r2: その仕事は、Quick start を打つ仕事とは別のワークフローのファイルに置き、`.github/workflows/quick-start.yml` は変えない（仮決め）
- r3: README（英語と日本語）の Quick start の最初のコードブロックは変えない
- r4: その仕事は、管理者の権限を使わず、OS に部品を足さず（`sudo`・`apt` を使わない）、権限は `contents: read` だけで、鍵を渡さない。`pull_request_target` で走らない。使う外の部品（`uses:`）は `actions/checkout` と `actions/cache` だけ
- r5: 手元で、仕事と同じコマンドを打つと、ビルドとテストが通る

## ステップ

### Step 1: CI に gekidan のビルドとテストがある
- [auto] s1-c1: リポジトリのルートで `ls .github/workflows/` を実行し、`quick-start.yml` でないファイルのうち `gekidan` を含むものを読む。続けて `git diff --quiet af219e4 -- .github/workflows/quick-start.yml; echo "qs=$?"` を実行する → そのファイルが 1 つ以上あり、そのどれかが、`runs-on: ubuntu-latest` で、`on:` に `dev` と `main` への `push` と `pull_request` があり、`pull_request_target` が無く、`permissions:` が `contents: read` だけで、`uses:` が `actions/checkout` と `actions/cache` だけで、`cargo build` と `cargo test` を、どちらも `--locked` つきで、`gekidan` のクレート（作業のフォルダが `gekidan` か、`--manifest-path gekidan/Cargo.toml`）について走らせる。そのファイルに `sudo` と `apt` が無い。`qs=0`
  - covers: r1, r2, r4
  - title: Quick start とは別の CI の仕事で、gekidan をビルドしてテストする
- [auto] s1-c2: リポジトリのルートで、`git show af219e4:README.md` と `git show af219e4:README.ja.md` の、`scripts/build-tools.sh` を含む最初のコードブロックの中身と、今の `README.md`・`README.ja.md` の同じコードブロックの中身を比べる → 2 つの README とも同じ
  - covers: r3
  - title: README の Quick start の最初のコードブロックは変わらない
- [auto] s1-c3: リポジトリのルートで `T=$(mktemp -d)` のあと、`cd gekidan && CARGO_TARGET_DIR="$T" cargo build --locked; echo "build=$?"` と `CARGO_TARGET_DIR="$T" cargo test --locked > "$T/test.txt" 2>&1; echo "test=$?"` を実行する → `build=0`、`test=0`。`$T/test.txt` に `test result: ok` の行が 1 行以上あり、`FAILED` の行が無い
  - covers: r5
  - title: 手元で同じコマンドを打つと、gekidan のビルドとテストが通る

## メモ
- 2026-12-07（2 回目）: とりまとめ役の依頼で詳細を書いた。オーナーの言葉は概要に写したもの（終わりのまとめの質問 8・9 への答え。お勧めは「今回は入れず、別の行で足す」だったが、答えは「tag の前に入れる」）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **2 本に分けた**: CI（この行）と `build-info`（gekidan-build-info）。代理の答えのとおり。作る順はオーナーの d のとおり、この行が先。互いに after で縛らない（どちらが先でも確かめられる）。
- **別のワークフローのファイル**（r2）: 代理の答えは「Quick start の仕事とは別の仕事にして、Quick start の 4 行は変えない」。Sakka は、同じファイルに仕事を足すより、別のファイルにして `quick-start.yml` を 1 文字も変えない形にした（Quick start の CI は、初めての人が clone する入口の守りなので、触らないほうが戻しやすい。チェックも `git diff` だけで済む）。覆すなら r2 と s1-c1 の `qs` を直す。比べる元の commit `af219e4` は、この台本を書いたときの Gekidan の `dev` の先頭（`quick-start.yml` と README の Quick start はそのとき今のまま）。
- **CI の run の結果**: run が通ったかは、push しないと分からず、修正ループの中では確かめられない（デーモンも修正ループも push しない）。この行のチェックにすると、名指ししたシナリオの自動のチェックが通らないので修正ループが「merge しない」になる（fix-verdict-all-auto）。そのため、run の結果はチェックにせず、とりまとめ役が push のあとに run を見て、run の URL を添えて報告する（`CLAUDE.md` の「サブモジュールを push したら CI が通るのを確かめてから」と同じ扱い。人の確認として記録しない）。
- **`third-party-app`**: CI を GitHub Actions に頼るので立てた。先行調査は、GitHub Actions の Linux で Rust のビルドが回ることを確かめた headless-linux を共有する（linux-ci-pass・quick-start-ci と同じ）。
- ビルドの置き場は、actions/cache で残してよい（Quick start の仕事と同じやり方）。テストは本物のモデルを呼ばない（いまの 35 個のテストのまま）。
- 直す前のリポジトリでは、s1-c1 は当たるファイルが無いので落ちる。s1-c2・s1-c3 は直す前でも通る（壊さないことを見る）。

## 変更の要約
- 2026-12-07: CI で gekidan をビルドしてテストし、Quick start は変えない確かめを書いた
