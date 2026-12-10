---
id: ci-catch-failure
---

## 概要
Daihon・Sakka・Kantoku の CI は、ビルドとテストの出力をログのファイルにも残すために、別のコマンドに流している。GitHub Actions は、使うシェルを指定しないステップを、パイプの途中の失敗を拾わない形で回すので、流した先のコマンドが成功すると、ビルドやテストが落ちてもステップは成功になる。実際に、Sakka の CI はテストが 29 個落ちているのに「成功」と出ていた（Gekidan の Issue #90）。
この行では、3 つの道具の CI の、出力を流している所の全部を、ビルドやテストが落ちたらステップも落ちる形に直す。あわせて、4 つのリポジトリの CI の設定に、失敗を拾えない流し方が残っていないことを、見張りがいつでも確かめられるようにする（再発を止める）。CI の緑を、テストが通った印として読めるようにするための行。

## 要件
- r1: Daihon・Sakka・Kantoku の `.github/workflows/ci.yml` で、ビルドかテストの出力を別のコマンドに流しているステップは、どれも、流した元のコマンドが落ちたらステップも 0 でない終了コードで落ちる
- r2: Gekidan・Daihon・Sakka・Kantoku の `.github/workflows/` の、どの設定のファイルにも、失敗を拾えない流し方（パイプの途中の失敗を拾う手だての無いステップで、出力を流している所）が残っていない
- r3: 前からある手順（ビルド、テスト、決めた版の Rust でのビルド、ログの要点を注釈に出すこと）は残っていて、テストを外す・飛ばす・落ちても続ける書き方を足していない

## ステップ

### Step 1: CI の設定に、失敗を拾えない流し方が無い
- [auto] s1-c1: リポジトリのルートで、`.github/workflows/`・`Daihon/.github/workflows/`・`Sakka/.github/workflows/`・`Kantoku/.github/workflows/` の下の `.yml` と `.yaml` を全部読み、ステップの `run:` の中で、コメントの行を除き、引用符の外の単独の `|`（`||` は数えない）で `tee` に流している行と、`cargo` の出力を単独の `|` で流している行を「流している行」として集める。流している行ごとに、次のどれかに当たれば「拾える」とする: そのステップの `shell:` が `bash` そのもの（GitHub Actions では `-eo pipefail` が付く）か `pipefail` を含む／そのステップに `shell:` が無く、job か workflow の `defaults` の `run` の `shell` が同じく当たる／同じ `run:` の中で、その行より前に `pipefail` を含む `set` の行がある／その行のすぐ次の空でない行に `PIPESTATUS` がある。拾えない行は、ファイルとステップの名前と行の番号を `NG:` で始まる行で出す → 拾えない行が 0 件で、終了コード 0。拾えると数えた行に、Gekidan の `quick-start.yml` の `tee` の行と、Kantoku の `cargo test` の行がある（正しい書き方を落としていない）
  - covers: r2
  - title: 4 つのリポジトリの CI の設定に、失敗を拾えない流し方が無い

### Step 2: ビルドやテストが落ちたら、ステップも落ちる
- [auto] s2-c1: リポジトリのルートで `W=$(mktemp -d)` とし、引数と `test result: FAILED. 0 passed; 1 failed` を出して終了コード 101 で終わる偽の `cargo` を `$W/fakebin` に置く。`Daihon/`・`Sakka/`・`Kantoku/` の `.github/workflows/ci.yml` から、`cargo` の出力を流しているステップの `run:` の中身を全部取り出し、それぞれをそのリポジトリのフォルダで、`RUNNER_TEMP`・`GITHUB_ENV`・`GITHUB_STEP_SUMMARY`・`GITHUB_OUTPUT` を `$W` の下に向け、`PATH="$W/fakebin:$PATH"` で走らせる。シェルは、ステップに `shell:` が無ければ GitHub Actions の既定と同じ `bash --noprofile --norc -e`、`shell: bash` なら `bash --noprofile --norc -eo pipefail`、ほかの指定ならその形にする。同じ job の前のステップが `$RUNNER_TEMP` に道具のファイル（`ci-lib.sh` など）を書いていれば、そのステップを先に同じ形で走らせる → 取り出したステップが 3 つのファイルで合わせて 7 つ以上あり、どれも 0 でない終了コードで終わり、どれの出力にも `::error` で始まる行がある（落ちたことをステップ自身が拾って注釈を出した）
  - covers: r1
  - title: 3 つの道具の CI で、ビルドやテストが落ちたらステップも落ちる
- [auto] s2-c2: リポジトリのルートで `Daihon/`・`Sakka/`・`Kantoku/` の `.github/workflows/ci.yml` を読む → Daihon に `cargo build --workspace`・`cargo test --workspace`・`cargo +1.89 build --workspace`、Sakka に `cargo build`・`cargo test`・`cargo +1.89 build`、Kantoku に `cargo build -p kantoku-cli --release`・`cargo test --no-fail-fast -p kantoku-cli -p kantoku-core -p kantoku-judge`・`cargo +1.89 build -p kantoku-core -p kantoku-judge -p kantoku-cli` を走らせる行が残っている。3 つのファイルのどこにも `continue-on-error` が無く、`cargo` を含む行に `|| true` と `--skip` が無く、`::error` を出す行が、それぞれ前と同じく 3 つ以上ある
  - covers: r3
  - title: 前からあるビルドとテストの手順と、落ちたときの注釈は残っている

## メモ
- 2026-12-10: Gekidan の Issue #90 を直す行（とりまとめ役の依頼。オーナーの言葉は本人の言葉で、とりまとめ役が取り次いだ）。オーナーの言葉:「(2) Daihon と Sakka の CI は、テストが落ちても成功になります。`if ! cargo test 2>&1 | tee "$log"; then` の形で、pipefail が付いていません。GitHub Actions は、shell を指定しないステップを bash -e で回すので、パイプの終了コードは tee のものになります。」「1) CI が、テストと build の失敗を拾う形に直す（Daihon・Sakka・Kantoku の、tee に流している所の全部）。直したあと、Sakka の CI が赤くなるのを見てください（直す前のコードで落ちるのを見る決まりと同じ）。Daihon は緑のままのはずです。」「3) 再発を止めるチェックを足す: CI の設定に、失敗を拾えないパイプが残っていないこと。」
- 直す所（とりまとめ役が 12/10 に読んだ事実。Sakka もファイルを読んで同じだった）: Daihon の 59・68・103 行め、Sakka の 60・69・104 行め、Kantoku の 70・298 行め。Kantoku の 262 行め（テスト）は、ステップの頭に `set -o pipefail` があって正しい。Gekidan の `gekidan.yml` は流していない。`quick-start.yml` は、流した次の行で `PIPESTATUS` を見ていて正しい。
- **直し方は作る側に任せる**（ステップに `set -o pipefail` を足す、`shell: bash` を指定する、など）。チェックはどれでも通る。
- **再発を止めるチェック**（s1-c1）を、別の行にせずこの行に入れた（Sakka の判断。直すものと守るものが同じ設定のファイルで、見張りが毎回モデルなしで見直すので、あとで誰かが流し方を足しても、ここで落ちる）。見分ける「流している行」は、`tee` に流す行と `cargo` の出力を流す行に絞った（当たりすぎないため。ログの要点を注釈にする `sed … | awk …` や `grep … | tail …` は、途中の失敗を拾わなくても困らないので数えない）。オーナーの「失敗を拾えないパイプ」のうち、ビルドとテストの結果を左右する所はこれで全部覆う。ほかの道具（`kantoku` など）の出力を流す書き方が増えたら、このチェックの見分けを広げる。
- **Sakka の CI が赤くなるのを見ること**は、チェックにしない（オーナーの言葉。とりまとめ役が push のあとで CI を見て確かめる）。Daihon と Kantoku は緑のままのはず。
- **オーナーは、この行を CI が赤いあいだに入れることを認めている**（判定が「merge しない」でも、担当のチェックが全部通り、消した確かめが無く、テストを消す・飛ばす印を付ける・CI の設定からテストを外す直しでなければ、入れてよい）。この行のチェックは手元のファイルと偽の `cargo` だけを見るので、ほかの行の CI の結果で縛らない。
- **直す前のコードで落ちるか**（オーナーの決まり）: s1-c1 は上の 8 か所が拾えないので落ちる。s2-c1 は、Daihon・Sakka の 6 つと Kantoku の 70・298 行めのステップが、偽の `cargo` が落ちても 0 で終わる（`if !` が `tee` の終了コードを見る）ので落ちる（Kantoku のテストのステップは今でも落ちる）。s2-c2 は前からある手順を壊さないことを見る守りのチェックで、直す前でも通るのが正しい。
- s2-c1 の「7 つ以上」は、今ある 9 つ（Daihon 3、Sakka 3、Kantoku 3）から、作る側が手順をまとめても減りすぎないための線。偽の `cargo` は、`cargo +1.89 …` の形でも同じに動けばよい。Kantoku の build のステップは、`cargo` のあとに実行ファイルが在るかも見ているが、偽の `cargo` が落ちれば、その前に `if !` の中で `::error` を出して終わる。
- 再実行用スクリプトは macOS にしかないコマンドに頼らない（portable-scripts の決まり）。YAML は、使える道具（`python3` など。足りなければ字下げで読む）で読む。
- **Daihon の CI の設定だけが変わることについて**（とりまとめ役の問い）: Kantoku と Sakka が指す Daihon の commit（8ed1f12）は、指し直さない（Sakka の判断。とりまとめ役の読みと同じ）。指しているのは `daihon-core` の中身で、CI の設定は道具の中身ではない。version-set-pin のチェックも、指す commit の版（0.2.1）を見ているので、指し直さなくても通る。Gekidan の `dev` のサブモジュールの指し直しは、今までの決まり（CI が通った commit だけ）のまま、とりまとめ役がする。
- **linux-ci-pass への影響**（とりまとめ役の問い）: linux-ci-pass の s2-c1〜s2-c3 は、CI の run の `conclusion` と、ビルドとテストのステップの結果が `success` かを見ている。この行が入る前は、テストのステップの `success` が、テストが通ったことを示していなかった（Sakka の s2-c3 は、テストが落ちていても通りえた）。この行が入ったあとは、ステップの `success` がテストの通過を示すので、チェックの文は今回は変えない。この行が入る前の run を根拠にした結果は当てにしない（linux-ci-pass は今「止まっている」なので、当てにしている「通った」は無い）。ログの `test result:` まで見るかは、ci-result-record の行のときにまとめて見る。
- `third-party-app` は、CI を GitHub Actions に頼るため（kantoku-ci-test と同じ）。先行調査は headless-linux（可）を共有する。この行のチェックは手元のファイルと偽の `cargo` だけを見る。
- P1 は、オーナーが v0.2.1 に入れると決めたため。作る順は sakka-prompt-in-file の前（オーナーの順）。Daihon・Sakka・Kantoku の 3 つのリポジトリを 1 本の修正ループで直せる。

## 変更の要約
- 2026-12-10: 3 つの CI がビルドとテストの失敗を拾うことと、拾えない流し方が無いことの確かめを書いた
