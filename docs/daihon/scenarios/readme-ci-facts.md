---
id: readme-ci-facts
---

## 概要
tag（0.2.0）の前に、Gekidan の README の「まだ確かめていない所」を、事実どおりに 2 か所直す（オーナー）。
1 つは、Linux の CI で確かめている範囲。いまの README は、ビルドとテストと Quick start が CI の Linux で通っているとまとめて書いているが、Kantoku の CI はテストを走らせていない。README を読んだ人が、リポジトリごとに CI が Linux で何を確かめているかを正しく読めるようにする。
もう 1 つは、12/7 の本物での試しでまだ見ていない所に、1 本の時間の上限で打ち切られる所を足す（試しの 2 本は、どちらも上限よりずっと早く終わった）。
直すのはこの 2 項目だけで、ほかは変えない（オーナー）。
その後（12/9）、Kantoku の CI でもテストが Linux で走るようになったので、Linux の CI の範囲の項目を、また事実どおりに直す。dev の README は dev の先頭の状態を書く（次に main に入れるときに、そのまま公開される）。

## 要件
- r1: `README.md` の `## Project status` の節の 3 つ目の箇条書きの並びの、`watch-on-linux` を含む項目に、Linux の CI が走らせているものがリポジトリごとに書いてある（Daihon と Sakka はビルドとテスト、Gekidan は `gekidan` のビルドとテストと Quick start、Kantoku は CLI のビルドとモデルなしの見張り 1 回とデーモンの起動・停止に加えて、3 つのクレート `kantoku-cli`・`kantoku-core`・`kantoku-judge` のテスト。Kantoku のデスクトップのアプリは CI でビルドもテストもしていない）。同じ項目に、CI の結果を確かめる行 `linux-ci-pass` が印として添えてある。テストまで含めて全部が CI の Linux で通っているとまとめて言う、いまの文は残っていない
- r2: 同じ並びの `2026-12-07` の項目に、1 本の時間の上限（`run_time`）で打ち切られる所も、本物ではまだ見ていないこととして足してある
- r3: `README.ja.md` の `## いまの段階` の節の同じ 2 項目にも、r1・r2 と同じことが、同じ印（コードの名前、日付）で書いてある
- r4: 両方の README の `watch-on-linux` を含む項目で、`linux-ci-pass` を挙げる文は、その行が CI の結果を確かめる行で、もう通ったと読める（12/11 から）。まだ通っていないと言う文（英語の `not pass yet`、日本語の `まだ通っていない`）と、前の残りの括弧（README の CI の印と、CI の結果を記録する口）は残っていない
- r5: 両方の README の `watch-on-linux` を含む項目に、Kantoku のテストを CI で走らせていないと言う文と、`linux-ci-pass` が通らない理由を Kantoku のテストとする文が残っていない（12/9 から事実でない）

## ステップ

### Step 1: Linux の CI が確かめる範囲を、リポジトリごとに事実どおりに書く
- [auto] s1-c1: リポジトリのルートで `README.md` の `## Project status` の節（次の `## ` 見出しの手前まで）を読み、コードブロックの外の箇条書きの並びを readme-own-project の s1-c1 と同じ数え方（空行か文で区切られたひとまとまり。入れ子の項目と続きの行は親の項目に含める）で数え、3 つ目の並びの、`watch-on-linux` をインラインコードとして含む項目を見る → その項目が 1 つあり、`linux-ci-pass`・`gekidan`・`cargo test` がどれもインラインコードとして出ていて、`Daihon`・`Sakka`・`Kantoku`・`Quick start` の語がある。その項目に `builds, tests and the Quick start do pass` の文字列が無い（言い回しでは探さず、コードの名前と道具の名前で見る）
  - covers: r1
  - title: 英語の README に、Linux の CI が確かめる範囲がリポジトリごとに書いてある
- [auto] s1-c2: リポジトリのルートで `README.ja.md` の `## いまの段階` の節を、s1-c1 と同じ数え方で読み、3 つ目の並びの、`watch-on-linux` をインラインコードとして含む項目を見る → その項目が 1 つあり、`linux-ci-pass`・`gekidan`・`cargo test` がどれもインラインコードとして出ていて、`Daihon`・`Sakka`・`Kantoku`・`Quick start` の語がある。その項目に `ビルドとテストと Quick start は CI の Linux で通っている` の文字列が無い
  - covers: r3
  - title: 日本語の README にも、同じ範囲が同じ印で書いてある
- [auto] s1-c3: リポジトリのルートで、`README.md` の `## Project status` の節と `README.ja.md` の `## いまの段階` の節を s1-c1 と同じ数え方で読み、それぞれの 3 つ目の並びの、`watch-on-linux` をインラインコードとして含む項目を、インラインコードの外の文の区切り（英語は `.` のあとに空白か項目の終わりが続く所、日本語は `。`）で文に分け、`linux-ci-pass` をインラインコードとして含む文を見る → どちらの README にもその文が 1 つ以上あり、そのどの文にも、英語では `not pass yet`、日本語では `まだ通っていない` の文字列が無い。英語の項目に `what remains is the CI badge` の文字列が無く、日本語の項目に `残っているのは、README の CI の印と` の文字列が無い
  - covers: r4
  - title: 両方の README で、linux-ci-pass がまだ通っていないという文が残っていない
- [auto] s1-c4: リポジトリのルートで、`README.md` の `## Project status` の節と `README.ja.md` の `## いまの段階` の節を s1-c1 と同じ数え方で読み、それぞれの 3 つ目の並びの、`watch-on-linux` をインラインコードとして含む項目を見る → どちらの項目にも `kantoku-cli`・`kantoku-core`・`kantoku-judge` がどれもインラインコードとして出ている。英語の項目に `its tests are not run in CI` と `asks for Kantoku's tests to run in CI` の文字列が無く、日本語の項目に `テストは CI で走らせていない` と `Kantoku のテストも CI で走らせることを求めている` の文字列が無い
  - covers: r1, r3, r5
  - title: 両方の README で、Kantoku のテストも CI で走っていると書いてある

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
- 2026-12-08（2 回目）: 修正ループで作って `dev` に入れたあと（判定「merge してよい」、3/3）、とりまとめ役が差分を読んで、1 文だけ事実どおりでない読み方ができる所を見つけた。その 1 文を直すために r4 と s1-c3 を足した（とりまとめ役の依頼）。もとの指示はこの行の最初のオーナーの言葉の 1 つめ（「Project status の『builds, tests and the Quick start do pass on Linux in CI』は、Kantoku には当てはまりません（……linux-ci-pass の記録のとおりです）。事実どおりの書き方に直してください。」）。
  - 見つかった所（とりまとめ役が 12/8 に確かめた事実）: `watch-on-linux` の項目の終わりの文「The CI results are checked by the scenario `linux-ci-pass`.」「CI の結果はシナリオ `linux-ci-pass` で確かめる。」だけだと、その行が通っている（CI の結果が台本で確かめ済み）と読める。事実は、`linux-ci-pass` はまだ通っていない（12/8 の時点でチェック 11 個のうち通った 6・落ちた 5。Kantoku のテストを CI で走らせることを求めていて、そこはまだ作っていない）。
  - 直したあとの文の読み方は「`linux-ci-pass` は CI の結果を確かめる行だが、まだ通っていない（Kantoku のテストも CI で走らせることを求めているため）」（**代理の答え**: とりまとめ役の読み。オーナーの言葉ではない）。言い方は `Tried once by hand:` の並びの前からある項目（「(`write-script` and `review-changes` do not pass yet)」「（`write-script` と `review-changes` はまだ通っていない）」）に合わせる。
  - s1-c3 は言い回しを見るチェックにした（**代理の答え**: とりまとめ役の勧め。ここは「通っていないと書いてあるか」そのものを見たいので、やむを得ない）。`linux-ci-pass` を含む文が複数あるときは、どの文にも通っていないことを言わせる（1 文だけに書いて、別の文で確かめ済みと読める形を残さないため。Sakka の判断）。理由の括弧（Kantoku のテストも求めている）はチェックにしていない。中身が事実どおりかは、とりまとめ役が差分で読む。
  - **作る側への決まり**（オーナーの「ここに書いたもの以外の変更は、混ぜないでください」から）: 直すのは、`README.md` と `README.ja.md` の `watch-on-linux` の項目の、`linux-ci-pass` を挙げる 1 文ずつ（合わせて 2 文）だけ。リポジトリごとに CI が走らせているものの文と、`run_time` の項目は事実どおりなので変えない。項目の途中に空行や文の行を入れない（並びが増えて readme-own-project の s1-c1 が落ちる）。新しいインラインコードの名前は作らない（作るなら両方の README に同じに書く。readme-own-project の s3-c1）。英語の README にかなを入れない（readme-english）。s1-c1・s1-c2・s2-c1 の定義は変えていないので、記録は古くならない。
  - **`linux-ci-pass` があとで通るようになったら**、この文（「まだ通っていない」）は事実でなくなり、s1-c3 もそのままでは直した README で落ちる。そのときは、r4・s1-c3 と両方の README の文を一緒に直す（Sakka に頼む）。linux-ci-pass を作る修正ループの開発役は、この README の文と s1-c3 を自分で変えない（台本と、ほかの行が見ている所のため）。
- 2026-12-09: Kantoku の CI でもテストが走るようになって、`watch-on-linux` の項目の 2 か所が事実と合わなくなったので、r1・r4 の中身を直し、r5 と s1-c4 を足した（とりまとめ役の依頼。tag `v0.2.0` のあとの直しで、`dev` にためる。版の番号は上げない）。
  - 事実（とりまとめ役が 12/9 に確かめた）: Kantoku の CI に、Linux（ubuntu-latest）で 3 つのクレート（`kantoku-cli`・`kantoku-core`・`kantoku-judge`）のテストを回す job が入り、Kantoku の `dev` の先頭で 3 つの job（ビルド、見張り 1 回とデーモンの起動・確認・停止、テスト）がどれも通った。入れた行は kantoku-ci-test・linux-leftover-check・kantoku-test-no-git-name。Gekidan の `dev` はこの Kantoku を指している。デスクトップのアプリは、今も CI でビルドもテストもしていない。`main`（tag `v0.2.0`）の Kantoku の CI はテストを走らせていないが、README は `dev` の先頭の状態を書く。
  - 合わなくなった所: 「Kantoku … but its tests are not run in CI」「テストは CI で走らせていない」と、`linux-ci-pass` が通らない理由の括弧「(it also asks for Kantoku's tests to run in CI)」「（Kantoku のテストも CI で走らせることを求めているため）」。`linux-ci-pass` そのものは、まだ通っていない（README の CI の印 readme-ci-badge と、CI の結果を記録する口 ci-result-record に当たるチェックが残っていて、オーナーの答え待ち）。だから s1-c3 の「まだ通っていない」は今も事実で、変えていない。
  - 直したあとの読み方（**代理の答え**: とりまとめ役の読み。オーナーの言葉ではない）: Kantoku も、CLI のビルド、モデルなしの見張り 1 回、デーモンの起動・停止に加えて、3 つのクレートのテストを CI で走らせている。デスクトップのアプリは CI でビルドもテストもしていない（「Kantoku のテストは全部 CI で通っている」と読めないように書く。代理の答えの勧めに Sakka も合わせた）。`linux-ci-pass` は、まだ通っていない（残っているのは、README の CI の印と、CI の結果を記録する口）。
  - s1-c4 は、事実と合わない文が残っていないことを見たいので、言い回し（前の文の文字列）が無いことを見る（**代理の答え**: とりまとめ役の勧め）。加えて、Kantoku のテストを走らせていることを、言い回しでなくクレートの名前（インラインコード）で見る（Sakka の判断。文を消すだけで済ませないため）。直す前の README では、前の文の文字列が両方にあり、クレートの名前はどちらにも無いので落ちる（Sakka が 12/9 に README を読んで確かめた。オーナーの決まりどおり、修正ループの前に落ちることを見ておく）。デスクトップのアプリのことはチェックにしていない（項目の前のほうに、もとから desktop app の語があって見分けられないため）。とりまとめ役が差分で読む。
  - **作る側への決まり**: 直すのは、`README.md` と `README.ja.md` の `watch-on-linux` の項目の、Kantoku の CI の範囲を言う所と、`linux-ci-pass` を挙げる文の括弧の理由だけ。ほかの項目、並びの数と項目の数、Quick start の最初のコードブロック（readme-tag-notes の s3-c1、gekidan-ci の s1-c2）、版の番号は変えない。項目の途中に空行や文の行を入れない（readme-own-project の s1-c1）。足すクレートの名前は、両方の README に同じインラインコードで書く（readme-own-project の s3-c1）。英語の README のコードブロックの外にかなを書かない（readme-english）。`linux-ci-pass` を挙げる文には、今までどおり `not pass yet`／`まだ通っていない` を残す（s1-c3）。日本語でデスクトップのアプリのことを書くときに「テストは CI で走らせていない」の文字列を作らない（s1-c4 が落ちる。例: 「デスクトップのアプリは CI でビルドもテストもしていない」）。
  - `linux-ci-pass` があとで通るようになったら、上の 12/8（2 回目）のメモのとおり、r4・s1-c3 と両方の README の文を一緒に直す。
- 2026-12-11（3 時台）: `linux-ci-pass` が通った（11/11）ので、r4 と s1-c3 を、通ったあとの事実に合わせて直した（とりまとめ役の依頼。12/8・12/9 のメモの宿題）。README を直すのは、新しい作る行 readme-linux-ci-passed（根拠と範囲の文もそちらで見る）。
  - 事実（とりまとめ役が 12/11 に確かめた）: 3 つの道具（Daihon・Sakka・Kantoku）は CI の Linux でビルドとテストまで通り（`test result:` は 138・570・96 passed、どれも 0 failed）、とりまとめ役が `daihon ci record` で記録したあと、修正ループなしの見張りで linux-ci-pass の 11 個が通った。根拠は CI の記録で、人の確認ではなく、道具は run を確かめていない。人が実機の Linux で対話や修正ループまで使ったことは無い。
  - s1-c3 は、前の「まだ通っていない」の言い方と、前の残りの括弧の文字列が無いことを見る形にした（逆向きにしただけで、文の分け方は前と同じ）。前の否定の文字列（12/8 の「The CI results are checked by …」）は、もう見ない（12/8 の直しで消えていて、通ったいまは事実と合う読み方でもあるため）。
  - **直す前の README で落ちるか**: いまの両方の README の `linux-ci-pass` の文には `not pass yet`／`まだ通っていない` と残りの括弧があるので、直した s1-c3 は落ちる（Sakka が 12/11 に README を読んで確かめた）。定義を変えたので、s1-c3 は検証待ちに戻る。readme-linux-ci-passed で README を直したあと、見張りで確かめ直す（強いモデルがスクリプトを作り直す）。s1-c1・s1-c2・s1-c4・s2-c1 の定義は変えていない。
  - linux-ci-pass が、指す commit が変わるなどでまた通らなくなったら、README の文はまた事実と合わなくなる。そのときは、この行と readme-linux-ci-passed を一緒に直す（Sakka に頼む）。

## 変更の要約
- 2026-12-08: README の Linux の CI の範囲と、時間の上限のまだ見ていない所の確かめを書いた
- 2026-12-08: linux-ci-pass がまだ通っていないと両方の README に書いてあるかの確認を足した
- 2026-12-09: Kantoku のテストも CI で走っていると両方の README に書いてあるかの確認を足した
- 2026-12-11: linux-ci-pass が通ったので、まだ通っていないという文が残っていないかを見る形に直した
