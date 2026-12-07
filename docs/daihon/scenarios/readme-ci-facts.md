---
id: readme-ci-facts
---

## 概要
tag（0.2.0）の前に、Gekidan の README の「まだ確かめていない所」を、事実どおりに 2 か所直す（オーナー）。
1 つは、Linux の CI で確かめている範囲。いまの README は、ビルドとテストと Quick start が CI の Linux で通っているとまとめて書いているが、Kantoku の CI はテストを走らせていない。README を読んだ人が、リポジトリごとに CI が Linux で何を確かめているかを正しく読めるようにする。
もう 1 つは、12/7 の本物での試しでまだ見ていない所に、1 本の時間の上限で打ち切られる所を足す（試しの 2 本は、どちらも上限よりずっと早く終わった）。
直すのはこの 2 項目だけで、ほかは変えない（オーナー）。

## 要件
- r1: `README.md` の `## Project status` の節の 3 つ目の箇条書きの並びの、`watch-on-linux` を含む項目に、Linux の CI が走らせているものがリポジトリごとに書いてある（Daihon と Sakka はビルドとテスト、Gekidan は `gekidan` のビルドとテストと Quick start、Kantoku は CLI のビルドとモデルなしの見張り 1 回とデーモンの起動・停止までで、テストは CI で走らせていない）。同じ項目に、CI の結果を確かめる行 `linux-ci-pass` が印として添えてある。テストまで含めて全部が CI の Linux で通っているとまとめて言う、いまの文は残っていない
- r2: 同じ並びの `2026-12-07` の項目に、1 本の時間の上限（`run_time`）で打ち切られる所も、本物ではまだ見ていないこととして足してある
- r3: `README.ja.md` の `## いまの段階` の節の同じ 2 項目にも、r1・r2 と同じことが、同じ印（コードの名前、日付）で書いてある

## ステップ

### Step 1: Linux の CI が確かめる範囲を、リポジトリごとに事実どおりに書く
- [auto] s1-c1: リポジトリのルートで `README.md` の `## Project status` の節（次の `## ` 見出しの手前まで）を読み、コードブロックの外の箇条書きの並びを readme-own-project の s1-c1 と同じ数え方（空行か文で区切られたひとまとまり。入れ子の項目と続きの行は親の項目に含める）で数え、3 つ目の並びの、`watch-on-linux` をインラインコードとして含む項目を見る → その項目が 1 つあり、`linux-ci-pass`・`gekidan`・`cargo test` がどれもインラインコードとして出ていて、`Daihon`・`Sakka`・`Kantoku`・`Quick start` の語がある。その項目に `builds, tests and the Quick start do pass` の文字列が無い（言い回しでは探さず、コードの名前と道具の名前で見る）
  - covers: r1
  - title: 英語の README に、Linux の CI が確かめる範囲がリポジトリごとに書いてある
- [auto] s1-c2: リポジトリのルートで `README.ja.md` の `## いまの段階` の節を、s1-c1 と同じ数え方で読み、3 つ目の並びの、`watch-on-linux` をインラインコードとして含む項目を見る → その項目が 1 つあり、`linux-ci-pass`・`gekidan`・`cargo test` がどれもインラインコードとして出ていて、`Daihon`・`Sakka`・`Kantoku`・`Quick start` の語がある。その項目に `ビルドとテストと Quick start は CI の Linux で通っている` の文字列が無い
  - covers: r3
  - title: 日本語の README にも、同じ範囲が同じ印で書いてある

### Step 2: まだ見ていない所に、1 本の時間の上限を足す
- [auto] s2-c1: リポジトリのルートで、`README.md` の `## Project status` の節と `README.ja.md` の `## いまの段階` の節を s1-c1 と同じ数え方で読み、それぞれの 3 つ目の並びの、`2026-12-07` の文字列を含む項目を見る → どちらの README にもその項目が 1 つあり、`run_time`・`owner_decision`・`agent_limit`・`runs_per_day` がどれもインラインコードとして出ている
  - covers: r2, r3
  - title: まだ見ていない所に、1 本の時間の上限（run_time）が足してある

## メモ
- 2026-12-08: tag（0.2.0）の前に足した（とりまとめ役の依頼）。オーナーの言葉（そのまま）:
  - 「同じ流れで README を 2 か所:
    - Project status の『builds, tests and the Quick start do pass on Linux in CI』は、Kantoku には当てはまりません（Kantoku の CI は cargo test を走らせていません。linux-ci-pass の記録のとおりです）。事実どおりの書き方に直してください。
    - 『Not seen for real』の項目に、1 本の時間の上限で打ち切られる所を足してください。
    そのままでよいもの:
    - 落ちた 16 個（まだ作っていない行 5 本）は、事実どおりなので、そのままでかまいません。
    ……ここに書いたもの以外の変更は、混ぜないでください。」
- 書く中身の材料（とりまとめ役が 12/8 に 4 つの `dev` のワークフローを読んで確かめた事実。README はこれに合わせる）:
  - Daihon: Linux（ubuntu-latest）で `cargo build --workspace` と `cargo test --workspace`。宣言した Rust（1.89）でのビルド。
  - Sakka: `cargo build` と `cargo test`。1.89 でのビルド。
  - Kantoku: `cargo build -p kantoku-cli --release`、見本の台本でのモデルなしの見張り 1 回、デーモンの起動・確認・停止。1.89 でのビルド。`cargo test` は走らせていない（linux-ci-pass の r3 は Kantoku のテストも求めているが、その行はまだ作っていない。だから linux-ci-pass は止まっている）。デスクトップのアプリもビルドしていない（オーナーの言葉に無いので、README に足さなくてよい）。
  - Gekidan: `gekidan` の `cargo build --locked` と `cargo test --locked`、それと Quick start（README の最初のコードブロック）。
  - 12/7 の試しでは、1 本の時間の上限（30 分）で打ち切られる所は見ていない（2 本とも 5 分以内に終わった）。Kantoku の README はこの上限を `run_time` と呼んでいる（上限のファイル `auto-fix.json` の項目の名前で、打ち切られたときの知らせの理由の名前でもある）。
- 書き方の案（チェックは言い回しを見ないので、そのままでなくてよい）:
  - 1 か所め（英語）: 「…and watching on a real Linux machine (`watch-on-linux`). What CI runs on Linux differs by repository (`linux-ci-pass`): Daihon and Sakka build and run their tests (`cargo test`); Gekidan builds and tests `gekidan` and runs the Quick start; Kantoku builds the CLI, runs one watch without a model and starts and stops the daemon, but its tests are not run in CI yet.」。日本語も同じ中身と同じコードの名前で書く。
  - 2 か所め（英語）: 「…, not starting a third run once it has reached `runs_per_day` for the day, and stopping a run that goes over the time limit for one run (`run_time`).」。日本語は「…、1 本の時間の上限（`run_time`）を超えた回を打ち切る所」のように足す。括弧の「(both runs merged on the first try)」に、2 本とも上限よりずっと早く終わったことを添えてもよい（任せる）。
- **作る側への決まり**（オーナーの「ここに書いたもの以外の変更は、混ぜないでください」から）: 直すのは、`README.md` と `README.ja.md` の、この 2 項目ずつ（合わせて 4 項目）だけ。並びの数と項目の数、ほかの項目、Quick start のコードブロック、版の番号は変えない。これはチェックにしていない（とりまとめ役が merge の前に差分を読んで確かめる。決まった commit と比べるチェックにすると、次に README をわざと直したときに落ちるため）。
- 前からあるチェックとぶつからないように（Sakka が確かめた事実。どれも定義は変えていない）:
  - readme-own-project の s1-c1 は、Project status の並びがちょうど 3 つで、3 つ目は 2〜3 項目（いまは 3 項目）、どの項目にもインラインコードがあることを見る。項目を足さず、今ある 2 項目の中身を直す形なので崩れない。項目の途中に空行や文の行を入れると並びが増えて落ちるので、1 項目は 1 つの段落のまま書く。
  - readme-own-project の s3-c1 は、日本語の README のいまの段階の 3 つの並びが、英語と項目の数とインラインコードの名前の集まりで同じであることを見る。英語に足したコードの名前（`linux-ci-pass`・`gekidan`・`cargo test`・`run_time` など）は、日本語の同じ項目にも同じに書く。片方にだけあるコードの名前を作らない（例: 英語だけに `cargo build` を書かない）。
  - readme-tag-notes の s1-c1・s1-c2 は、3 つ目の並びのどれか 1 項目に `2026-12-07` と `owner_decision`・`agent_limit`・`runs_per_day` があることを見る。この 3 つは残す（s2-c1 でも見る）。`run_time` を足しても崩れない。s3-c1 は Quick start のコードブロックが `be63a50` と同じことと、英語の README のコードブロックの外にかなが無いことを見る。この行でも、Quick start のコードブロックは変えない（オーナー。CI がそのまま走らせる）。gekidan-ci の s1-c2 も同じコードブロックを見る。
  - readme-english の s1-c1 ほかは、英語の `README.md` のコードブロックの外（インラインコードの中も含む）に、ひらがなとカタカナが無いことを見る。s3-c2 の再実行用スクリプトは、節の初めの「まだ若いプロジェクト」「確かめ済みとまだの所がある」の言い回しと `Not verified yet` に当たる文を探している。その文も、並びの前の `Not verified yet:` の行も変えない。
  - linux-ci-pass は、Kantoku・Daihon・Sakka の README の CI の印と、Gekidan の `main` の README の「デスクトップのアプリは macOS のみ」の文を見る。この行が直す項目とは別の所なので、ぶつからない。この行は linux-ci-pass を通すものではない（Kantoku の CI にテストを足すのは linux-ci-pass の仕事）。
- s1-c1 の否定の文字列は、いまの文のうち「テストまで通っている」とまとめて言う部分（`builds, tests and the Quick start do pass`）にした（代理の答えの「tests … do pass on Linux in CI をそのまま残さない」）。言い回しを少し変えただけの同じ意味の文は、チェックでは見つけられないので、とりまとめ役が差分で読む。
- 「Kantoku はテストを CI で走らせていない」ことは、言い回しを見ないチェックでは確かめにくいので、項目に Kantoku の名前と `cargo test`・`linux-ci-pass` があることまでを見る（Sakka の判断）。中身が事実どおりかは、とりまとめ役が差分で読む。
- この行は README を書き換えるだけなので、readme-tag-notes・readme-own-project に要件を足さず、新しい行にした（通っているチェックの定義を変えると検証待ちに戻るため）。after は、直す 2 つめの項目を足した readme-tag-notes。
- リスクフラグの条件にはどれも当たらない（手元の README を読むだけ）。P1 は、オーナーが tag の前に入れると決めたため。

## 変更の要約
- 2026-12-08: README の Linux の CI の範囲と、時間の上限のまだ見ていない所の確かめを書いた
