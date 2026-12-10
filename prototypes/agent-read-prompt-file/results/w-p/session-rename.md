---
id: session-rename
---

## 概要
仮の名前で始めたセッションや、途中でやることが変わったセッションを、作り直さずに名前だけ付け直す。
付け直したあとも、一覧から迷わず見つけて続きへ戻れるようにする。

## 要件
- r1: 今の名前と新しい名前を渡すだけで、セッションの名前を変えられる
- r2: 名前を変えても、作成日時などセッションの中身と一覧の並びは変わらない
- r3: 変えたあとは新しい名前で扱え、古い名前は一覧にも状態の表示にも残らない
- r4: 変えられないとき（新しい名前が使われている、元の名前のセッションがない）は、何も変えずに理由を出す

## ステップ

### Step 1: 名前を変えて、新しい名前で確かめる
- [auto] s1-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` のあと `sample-cli rename demo feature-x` を実行する → 終了コード 0 で `renamed session: demo -> feature-x` と出る
  - covers: r1
  - title: 名前を変えると、前と後の名前が 1 行で出る
- [auto] s1-c2: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` と `sample-cli init other` を実行して `sample-cli list` の出力を控え、`sample-cli rename demo feature-x` のあともう一度 `sample-cli list` を実行する → 行の並びと作成日時は控えた出力と同じで、`demo` だった行の名前だけが `feature-x` になり、`demo` の行はない
  - covers: r2, r3
  - title: 一覧では名前だけが変わり、並びと作成日時はそのまま
- [auto] s1-c3: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` と `sample-cli rename demo feature-x` のあと、`sample-cli status feature-x` と `sample-cli status demo` を順に実行する → `feature-x` は終了コード 0 で出力に `feature-x` があり、`demo` は終了コード 1 で `no such session: demo` と出る
  - covers: r3
  - title: 新しい名前で状態が見え、古い名前では見つからない

### Step 2: 変えられないときは、何も変えずに理由を出す
- [auto] s2-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` と `sample-cli init other` のあと `sample-cli rename demo other` を実行する → 終了コード 1 で `already exists: other` と出て、続けて実行した `sample-cli list` に `demo` と `other` が両方そのまま残る
  - covers: r4
  - title: 使われている名前には変えず、理由を出す
- [auto] s2-c2: 空の `SAMPLE_CLI_HOME` で `sample-cli rename ghost feature-x` を実行する → 終了コード 1 で `no such session: ghost` と出て、続けて実行した `sample-cli list` に `feature-x` は出ない
  - covers: r4
  - title: 無いセッションの名前は変えず、理由を出す

## メモ
- サブコマンドの名前と出力の文言は、init と handoff の書き方（`<動詞>: …`、`already exists: <名前>`）に合わせて仮に決めた。
- 別のマシン向けに引き継いだあとのセッションの名前を変えたときの扱いは、まだ決めていない。session-handoff の詳細が固まってから相談する。

## 変更の要約
- 2026-12-10: 名前を後から変える手順と、変えられないときの確認を書いた
