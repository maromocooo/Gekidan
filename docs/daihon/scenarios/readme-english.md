---
id: readme-english
---

## 概要
Gekidan を OSS として公開するので、初めて来た人が README を英語で読んで、Gekidan が何で、4 つのリポジトリがそれぞれ何をし、どう始めればよいかが分かるようにする。日本語の README も残し、互いに行き来できるようにする（公開の線の条件 3。オーナー）。
今は、Kantoku と Daihon は英語の README と日本語の README があるが、中身が今の作りに合っているかは確かめていない。Gekidan と Sakka は日本語の README しかない。
デスクトップのアプリは macOS だけで、見張りと CLI は Linux でも動くことも、公開のときにはっきり伝える。

## 要件
- r1: Gekidan・Daihon・Sakka・Kantoku の 4 つのリポジトリに、英語の `README.md` と日本語の `README.ja.md` があり、どちらも先頭の近く（最初の 15 行の中）に、もう片方へのリンクがある
- r2: 英語の `README.md` の本文（コードブロックの外）に、ひらがなとカタカナが無い
- r3: Gekidan の `README.md` に、Gekidan が何かと、Daihon・Sakka・Kantoku・Yakusha の役割が英語で書いてあり、3 つのリポジトリへのリンクと Quick start の節がある。Daihon・Sakka・Kantoku の `README.md` には Gekidan のリポジトリへのリンクがある
- r4: 8 つの README のコードブロックに書かれた `daihon`・`kantoku`・`sakka` のサブコマンドが、どれも今の道具に有る（README が今の作りと食い違わない）
- r5: Kantoku と Gekidan の `README.md` と `README.ja.md` に、デスクトップのアプリは macOS のみで、見張りと CLI は Linux でも動くことが、一文ではっきり書いてある
- r6: Gekidan の `README.md` に、まだ若いプロジェクトで、確かめ済みの所とまだ確かめていない所があることと、今の進み具合を Gekidan 自身の台本で見る方法（`daihon status` か `daihon view`）が書いてある

## ステップ

### Step 1: 英語と日本語の README がそろい、互いに行き来できる
- [auto] s1-c1: リポジトリのルートで、`README.md`・`README.ja.md`・`Daihon/README.md`・`Daihon/README.ja.md`・`Sakka/README.md`・`Sakka/README.ja.md`・`Kantoku/README.md`・`Kantoku/README.ja.md` を読む → 8 つともあり、どの `README.md` も最初の 15 行の中に同じフォルダの `README.ja.md` へのリンクがあり、どの `README.ja.md` も最初の 15 行の中に同じフォルダの `README.md` へのリンクがある。どの `README.ja.md` にもひらがながある。どの `README.md` も、コードブロック（行頭のバッククォート 3 つで囲まれた所）の外に、ひらがなとカタカナが 1 文字も無い
  - covers: r1, r2
  - title: 4 つのリポジトリに英語と日本語の README があり、互いにリンクしている
- [auto] s1-c2: リポジトリのルートで `README.md` を読み、`Daihon/README.md`・`Sakka/README.md`・`Kantoku/README.md` の中で `https://github.com/maromocooo/Gekidan` へのリンクを探す → Gekidan の `README.md` に、Gekidan が何かと、Daihon・Sakka・Kantoku・Yakusha のそれぞれの役割が英語で書いてあり、`https://github.com/maromocooo/Daihon`・`https://github.com/maromocooo/Sakka`・`https://github.com/maromocooo/Kantoku` へのリンクと、Quick start の節がある。3 つの `README.md` のどれにも Gekidan へのリンクがある
  - covers: r3
  - title: Gekidan の README から全体が分かり、ほかの 3 つから Gekidan に戻れる

### Step 2: README が今の作りと食い違わない
- [auto] s2-c1: リポジトリのルートで、s1-c1 の 8 つの README のコードブロックから、`daihon`・`kantoku`・`sakka` で始まるコマンドの行（行頭の `$ ` や `VAR=値` の環境変数の指定は飛ばす）を取り出し、道具の名前のすぐあとの、`-` で始まらない最初の語を集め、それぞれの道具の `--help` の出力に有るかを調べる → 集めた語がどれも、その道具の `--help` の出力にサブコマンドとして出ていて、無いものは 0 個
  - covers: r4
  - title: README に書いたコマンドが、どれも今の道具に有る

### Step 3: 公開のときに伝えること
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md`・`Kantoku/README.ja.md`・`README.md`・`README.ja.md` を読む → 4 つとも、デスクトップのアプリは macOS のみで、見張りと CLI は Linux でも動くことが、一文ではっきり書いてある（英語の README では同じ意味の英文）
  - covers: r5
  - title: アプリは macOS だけで、見張りと CLI は Linux でも動くと書いてある
- [auto] s3-c2: リポジトリのルートで `README.md` を読む → まだ若いプロジェクトであることと、確かめ済みの所とまだ確かめていない所があることが英語で書いてあり、今の進み具合を Gekidan 自身の台本（`docs/daihon/`）で見るコマンド（`daihon status` か `daihon view`）が書いてある
  - covers: r6
  - title: Gekidan の README に、確かめ済みの範囲を正直に書いてある

## メモ
- 2026-12-04（昼）: 公開の線の条件 3（オーナー「README が英語を主にして読める（4 つのリポジトリ）」）のために足した。詳細も書いた（とりまとめ役の依頼）。
- after: quick-start は、Gekidan の README の Quick start の節を quick-start が作るため（README は quick-start の打ち方が決まってからのほうが書きやすい、というとりまとめ役の読みにも合う）。
- r5 は linux-ci-pass の r7 と同じ文。linux-ci-pass を線の外に出しても、この文は公開に要るので、ここでも入れる（とりまとめ役の案）。書く README は、linux-ci-pass の決まり（アプリのある Kantoku と、全体を束ねる Gekidan）に、Gekidan の日本語の README を足した。同じ文で両方のチェックを満たせる。
- 仮決め（とりまとめ役の案。オーナーの言葉ではない）: r6（確かめ済みの範囲を正直に書く）。台本の「未検証」のシナリオが 20 本ほどあるため。数は日によって変わるので、チェックでは数を見ず、書いてあることと見る方法だけを見る。要らなければ r6 と s3-c2 を外す（聞きたかったこと）。
- 「読める」は、チェックでは英語であること・リンク・中身が今の作りと食い違わないことで見る。英語の文の質や GitHub での見た目は、人が要る理由（物理デバイスの入力、OS のダイアログ、体感、見た目の崩れ）に当たらず、GitHub での表示を確かめると `third-party-app` も立つので、人の確認は置かなかった（Sakka の判断）。オーナーが読んで変だと思ったら、発見として渡してもらう。
- README の先頭の CI の印は今は `?branch=dev`（Sakka は `main`）。dev を main に入れるときに `main` に書き換える（オーナーの決めごと）ので、このシナリオでは印を見ない。書き換えると、linux-ci-pass の s3-c1（Kantoku と Daihon の `branch=dev` を見ている）の文も直す必要がある。
- s2-c1 の `--help` は、`.tools/bin` の道具（作業中のコードをビルドしたもの）を使う。サブコマンドの一覧の出し方は道具ごとに違ってよい。
- 2026-12-04（12:30 のあと）: この行の修正ループで `README.md` が英語になり、英語の `README.md` を日本語の語で読んでいたほかのシナリオのチェック 3 個（quick-start の s1-c1・s2-c2、rerun-before-done の s5-c3）が落ちて、判定が「merge しない」になった。台本の側の食い違いと仕分け、3 個を英語の `README.md` を言葉に頼らない目印（コードの名前やパス）で見る形に直した。このシナリオのチェックは変えていない。これからほかのシナリオで `README.md` を読むチェックを書くときも、英語の `README.md` を読み、日本語の言い回しでは探さない形にする（Sakka の決め）。
- リスクフラグの条件にはどれも当たらない（手元のファイルと道具の `--help` を読むだけ）。P1 は、公開の線の条件で、OSS として来た人の入口になるため（Sakka の案）。
