---
id: readme-linux-ci-passed
---

## 概要
Gekidan の README の「まだ確かめていない所」には、Linux の CI を確かめる行がまだ通っていないという文が残っている。12/11 に、その行（Gekidan 自身の台本の linux-ci-pass）は通った。Daihon・Sakka・Kantoku の 3 つの道具は、CI の Linux でビルドとテストまで通っている。
README を読んだ人が、ここまでが確かめ済みだと読めるように、その文をいまの事実に合わせて直す。あわせて、通ったと言う根拠が何か（CI の run の記録で、人の確認ではなく、道具は run そのものを確かめていない）も同じ所に書く。
言い過ぎない。確かめたのは CI の Linux でのビルドとテストまでで、人が実機の Linux で Sakka との対話や修正ループまで使ったわけではない。そこは「まだ確かめていない所」に残る。
dev の README は dev の先頭の状態を書く（次に main に入れるときに、そのまま公開される）。

## 要件
- r1: 両方の README の、`watch-on-linux` を含む項目で、通ったと言う根拠が、CI の run の記録（`daihon ci record` で残したもの）だと書いてある
- r2: 同じ項目に、その根拠は人の確認ではないことと、道具は run そのものを確かめていないことが書いてある
- r3: 同じ項目で、確かめ済みと言うのは CI の Linux でのビルドとテストまでで、人が実機の Linux で Sakka との対話や修正ループまで使ったことはまだ無いと読める。`watch-on-linux` は、まだ確かめていない所として残っている

## ステップ

### Step 1: linux-ci-pass が通ったことを、根拠と範囲つきで書く
- [auto] s1-c1: リポジトリのルートで、`README.md` の `## Project status` の節と `README.ja.md` の `## いまの段階` の節を、readme-own-project の s1-c1 と同じ数え方（空行か文で区切られたひとまとまり。入れ子の項目と続きの行は親の項目に含める）で読み、それぞれの 3 つ目の並びの、`watch-on-linux` をインラインコードとして含む項目を見る → どちらの README にもその項目が 1 つあり、`linux-ci-pass` と `daihon ci record` がどちらもインラインコードとして出ている
  - covers: r1
  - title: 両方の README に、通った根拠が CI の記録だと書いてある
- [auto] s1-c2: 続けて、同じ 2 つの項目の、インラインコードの外の文を読む → 英語の項目に `not a check by a person` と `does not check the runs` の文字列があり、日本語の項目に `人の確認ではない` と `道具は run を確かめていない` の文字列がある
  - covers: r2
  - title: 根拠は人の確認ではなく、道具は run を確かめていないと書いてある
- [auto] s1-c3: 続けて、同じ 2 つの項目を読む → どちらの項目も `watch-on-linux` をインラインコードとして含んだままで、英語の項目に `real Linux machine` と `fix loop` の文字列があり、日本語の項目に `実機の Linux` と `修正ループ` の文字列がある
  - covers: r3
  - title: 人が実機の Linux で使ったことはまだ無いと読める

## メモ
- 2026-12-11（3 時台）: linux-ci-pass が通ったので足した（とりまとめ役の依頼。12/9 の linux-ci-pass のメモの宿題）。事実（とりまとめ役が 12/11 に確かめた）:
  - readme-ci-badge・ci-result-record・ci-record-pin が入った（Daihon の `dev` は 1591b3a、Kantoku は ee302b1、Sakka は 7b4504e。Gekidan は c534b8d）。3 つの CI はどれも成功で、ログの `test result:` は Daihon 138 passed、Kantoku 570 passed、Sakka 96 passed、どれも 0 failed。
  - とりまとめ役が 3 つの CI の run を、ログで読んだテストの数つきで `daihon ci record` で記録した（`by: ci`、打った者は `orchestrator`、`run_checked: false`）。先行調査 headless-linux も `--ci-run` で記録し直した（前は仮に `by: model`）。
  - そのあと修正ループなしで `kantoku watch --scenario linux-ci-pass` を 1 回走らせ、11 個とも通った（どれも強いモデルの確かめ）。
  - 人が実機の Linux で、Sakka との対話や修正ループまで使ったことは無い（watch-on-linux は未詳細のまま）。
- 書き方の案（チェックが見るのは決めた文字列とコードの名前だけなので、ほかの言い回しは任せる）。`watch-on-linux` の項目の終わりの、`linux-ci-pass` を挙げる文（いまの「…, does not pass yet (what remains is …).」「…は、まだ通っていない（残っているのは、…）。」）を、次のように置き換える:
  - 英語: 「The scenario that checks the CI results, `linux-ci-pass`, passes: the three tools build and pass their tests on Linux in CI. This rests on CI records (the run URL, commit and test counts saved with `daihon ci record`), not a check by a person, and the tool does not check the runs itself. No one has yet used the tools on a real Linux machine for conversations with Sakka or a fix loop.」
  - 日本語: 「CI の結果を確かめるシナリオ `linux-ci-pass` は通った（3 つの道具は、CI の Linux でビルドとテストまで通っている）。根拠は CI の記録（`daihon ci record` で残した run の URL と commit とテストの数）で、人の確認ではない。道具は run を確かめていない。人が実機の Linux で、Sakka との対話や修正ループまで使ったことは、まだ無い。」
- **作る側への決まり**（readme-ci-facts の決まりを引き継ぐ。チェックにはしていない。とりまとめ役が merge の前に差分を読んで確かめる）:
  - 直すのは、`README.md` と `README.ja.md` の `watch-on-linux` の項目の、`linux-ci-pass` を挙げる文（と、それに続けて足す根拠と範囲の文）だけ。リポジトリごとに CI が走らせているものの文、ほかの項目、並びの数と項目の数、Quick start の最初のコードブロック（readme-tag-notes の s3-c1、gekidan-ci の s1-c2）、版の番号は変えない。
  - 項目の途中に空行や文の行を入れない（並びが増えて readme-own-project の s1-c1 が落ちる）。1 項目は 1 つの段落のまま。
  - 足すインラインコード（`daihon ci record`）は、両方の README に同じに書く（readme-own-project の s3-c1）。片方にだけあるコードの名前を作らない。
  - 英語の README のコードブロックの外（インラインコードの中も含む）に、ひらがなとカタカナを書かない（readme-english）。
  - `linux-ci-pass` を挙げる文に、`not pass yet`／`まだ通っていない` と、前の残りの括弧（README の CI の印と、CI の結果を記録する口）を残さない（readme-ci-facts の s1-c3）。
  - 言い過ぎない: 「Linux で動くことを確かめた」「Linux に対応した」のように、CI の Linux より広く読める言い方をしない。Gekidan 自身の CI（Quick start と gekidan のビルドとテスト）のことは、もとからある文のまま変えない。
- **直す前の README で落ちるか**（オーナーの決まり）: いまの両方の README の項目には `daihon ci record` も、s1-c2 の文字列も、`fix loop`／`修正ループ` も無いので、s1-c1〜s1-c3 は落ちる（Sakka が 12/11 に README を読んで確かめた）。`watch-on-linux` と `real Linux machine`／`実機の Linux` は、もとからある。
- s1-c2・s1-c3 は言い回しを見る（根拠と範囲を書いたかそのものを見たいため。Sakka の判断）。日本語の `道具は run を確かめていない` は、形式の仕様 18.8 で `daihon ci list`・`daihon status`・ページが出すのと同じ言葉にした。中身が言い過ぎていないかは、チェックでは見きれないので、とりまとめ役が差分で読む。
- quick-start-ci は、まだ GitHub を見に行くチェックのまま。CI の記録を読む形にするかは、前の回の残したことのとおり、あとで相談する（今回は直していない。Sakka の判断: この行とは別の所で、直すと通っている記録が検証待ちに戻るため。直すなら、Gekidan 自身の 2 つの CI「Quick start」と「gekidan のビルドとテスト」の記録を、指している commit ごとに `daihon ci record` で残す運びが要る）。

## 変更の要約
- 2026-12-11: linux-ci-pass が通ったことを、CI の記録が根拠で、実機の Linux はまだと README に書く確かめを書いた
