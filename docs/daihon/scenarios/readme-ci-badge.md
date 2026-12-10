---
id: readme-ci-badge
---

## 概要
リポジトリを開いた人が、README の先頭の印で、公開して案内した状態（main）の CI が通っているかを一目で分かるようにする。
印が指すブランチは、4 つのリポジトリとも main にそろえる（オーナー、2026-12-09）。作業は dev にためているが、README を読む人が手に取るのは main なので、dev の CI の様子は README には出さない。
Daihon・Kantoku・Sakka の 3 つは、英語と日本語の README に、もう main を指す印がある。残っているのは Gekidan の README で、Gekidan には CI が 2 つ（Quick start と、入口の gekidan のビルドとテスト）あるので、2 つとも印を付ける。
印の直しそのものは dev に入り、main に入るのはオーナーが次に OK したとき。ここでは README の文字だけを手元で確かめ、main の CI が実際に通っているかを外へ見に行かない。

## 要件
- r1: Daihon・Kantoku・Sakka の英語と日本語の README（6 つ）の最初の 20 行の中に、自分のリポジトリの `ci.yml` の印の画像があり、画像の URL に `branch=main` が付き、印はそのワークフローの画面へのリンクになっている。6 つのどこにも `branch=dev` の印は無い
- r2: Gekidan の英語と日本語の README の最初の 10 行の中に、`quick-start.yml` と `gekidan.yml` の 2 つの印の画像があり、どちらも `branch=main` が付き、それぞれのワークフローの画面へのリンクになっている。どこにも `branch=dev` の印は無い
- r3: 印が指すワークフローのファイルは、それぞれのリポジトリの `.github/workflows/` にあり、`push` で走るブランチに `main` が入っている（印が、main で実際に走る CI を指している）

## ステップ

### Step 1: 4 つのリポジトリの README の先頭に、main の CI の印がある
- [auto] s1-c1: リポジトリのルートで `Daihon/README.md`・`Daihon/README.ja.md`・`Kantoku/README.md`・`Kantoku/README.ja.md`・`Sakka/README.md`・`Sakka/README.ja.md` を読む → 6 つとも最初の 20 行の中に、`https://github.com/maromocooo/<自分のリポジトリ>/actions/workflows/ci.yml/badge.svg?branch=main` を画像にして `https://github.com/maromocooo/<自分のリポジトリ>/actions/workflows/ci.yml` へリンクした行がある（`<自分のリポジトリ>` は `Daihon`・`Kantoku`・`Sakka` のうち、そのフォルダのもの）。6 つのどこにも `badge.svg?branch=dev` が無い
  - covers: r1
  - title: 3 つの道具の README に、main の CI の印がある
- [auto] s1-c2: リポジトリのルートで `README.md` と `README.ja.md` を読む → どちらも最初の 10 行の中に、`https://github.com/maromocooo/Gekidan/actions/workflows/quick-start.yml/badge.svg?branch=main` を画像にして `https://github.com/maromocooo/Gekidan/actions/workflows/quick-start.yml` へリンクしたものと、`https://github.com/maromocooo/Gekidan/actions/workflows/gekidan.yml/badge.svg?branch=main` を画像にして `https://github.com/maromocooo/Gekidan/actions/workflows/gekidan.yml` へリンクしたものがある。どちらのどこにも `badge.svg?branch=dev` が無い
  - covers: r2
  - title: Gekidan の README に、2 つの CI の印がある

### Step 2: 印が、main で走る CI を指している
- [auto] s2-c1: リポジトリのルートで `Daihon/.github/workflows/ci.yml`・`Kantoku/.github/workflows/ci.yml`・`Sakka/.github/workflows/ci.yml`・`.github/workflows/quick-start.yml`・`.github/workflows/gekidan.yml` を読む → 5 つともあり、どれも `on:` の `push:` の `branches:` に `main` がある
  - covers: r3
  - title: 印の指すワークフローがあり、main への push で走る

## メモ
- 2026-12-11: オーナーの答え（12/9 の朝）「1. README の CI の印のブランチ: a（3 つとも main）にしてください。」から詳細を書いた。依頼はとりまとめ役から（Sakka が台本に書いた）。
- **行の説明を直した**: 前の 1 行は「Kantoku と Daihon の README の先頭にも、Sakka と同じく CI の結果の印が付く」だった。とりまとめ役が 12/11 に確かめた作業中のフォルダ（`dev`）では、Daihon と Kantoku の英語と日本語の README に、もう `branch=main` の印がある（ロゴと言葉の切り替えの下、15 行め。英語の README を作る readme-english のときに入ったと見られる）。そこで、残っている Gekidan の 2 つの印を足す行として、説明を「4 つのリポジトリ」に直した。
- **Gekidan の印は Sakka の判断（仮決め）**: オーナーの答えは「3 つとも main」で、Gekidan の README に印を付けるかは直には聞いていない。とりまとめ役の「Gekidan の CI は 2 つある。README の印や記録を考えるときは、2 つとも」を受けて、2 つとも `branch=main` で足す形にした。オーナーが Gekidan には要らないとしたら、r2 と s1-c2 を消す（そのときはこの行に作るものが残らず、s1-c1・s2-c1 だけの守りの行になる）。聞きたかったことに出した。
- **「先頭」の幅**: 前の linux-ci-pass の s3-c1 は「最初の 10 行」で見ていたが、Daihon と Kantoku の README は先頭にロゴ（11 行）があり、印は題名のすぐ下の 15 行めにある。読む人にとっては先頭なので、3 つの道具は「最初の 20 行」にした（Sakka の判断）。Gekidan の README は先頭にロゴが無く、own-ci-watch の s4-c1 も「最初の 10 行」で見ているので、10 行のままにした。
- **直す前のコードで落ちるか**（12/8 の決まり）: s1-c2 は、いまの Gekidan の README に印が無いので落ちる。s1-c1・s2-c1 は直す前でも通る（印とワークフローを壊さないための守りのチェック）。
- 作る側への注意: Gekidan の README の印は、言葉の切り替えのリンク（3 行め）の下に置けば、readme-english の s1-c1（最初の 15 行の中にもう片方へのリンク）にも、inside-run-mark などの README の節を見るチェックにも触らない見込み。英語の README のコードブロックの外にかなを書かない（readme-english の s1-c1）。own-ci-watch が入ると、macOS で見張るワークフローの印が 3 つめとして並ぶ（そのときも最初の 10 行に収まるように並べる）。
- チェックは作業中のフォルダの README とワークフローの文字だけを読み、GitHub には見に行かない（オーナーの答えに添えた事実と 12/9 の決まり。テストでも見張りでも外に出ない）。印の画像が実際に「通った」と出るかは、とりまとめ役が push のあとにブラウザで見る（台本のチェックにはしない）。
- `third-party-app` は、印の表示を GitHub に頼るため（前のまま）。先行調査は headless-linux（可）を共有する。P1 は前のまま。
- 2026-12-11（1 時台。とりまとめ役の取り次ぎ）: 上の仮決めの「Gekidan の印」（2 つとも `branch=main` で足す）は、オーナーが「7 つとも、そのままでかまいません」と追認した（追認済み）。

## 変更の要約
- 2026-12-11: 印を 4 つのリポジトリとも main にそろえ、Gekidan の 2 つの CI の印を足す確かめを書いた
