---
id: session-rename
---

## 概要
作業を始めるときに付けた名前が、作業が進むうちに中身と合わなくなることがある。
セッションを作り直さずに名前だけを変え、あとで一覧から今の名前で見つけられるようにする。
名前を変えても、作成日時などそれまでの状態はそのまま残す。変えられないときは、何も変えずに理由を知らせる。

## 要件
- r1: 今の名前と新しい名前を渡すだけで、セッションの名前を変えられる
- r2: サブコマンドを覚えていなくても、ヘルプから名前を変える方法に辿り着ける
- r3: 名前を変えたあと、一覧には新しい名前で出て、古い名前では出ない
- r4: 名前を変えても、作成日時などそれまでの状態は変わらない
- r5: 新しい名前がほかのセッションで使われているときは、どちらのセッションも変えずに理由を出す
- r6: 無いセッションの名前を指定したときは、何も変えずに理由を出す

## ステップ

### Step 1: 名前を変えて、一覧で確かめる
- [auto] s1-c1: `sample-cli --help` を実行する → 出力に `rename` の行があり、その行に今の名前と新しい名前を順に渡すことが書かれている
  - covers: r2
  - title: ヘルプに名前の変え方が出る
- [auto] s1-c2: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` のあと `sample-cli rename demo notify-fix` を実行する → 終了コード 0 で `renamed session: demo -> notify-fix` と出る
  - covers: r1
  - title: 名前を 1 回のコマンドで変えられる
- [auto] s1-c3: 続けて `sample-cli list` を実行する → 出力に `notify-fix` の行が 1 つあり、`demo` の行は無い
  - covers: r3
  - title: 一覧に新しい名前だけが出る
- [auto] s1-c4: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` のあと `sample-cli list` で `demo` の作成日時を控え、`sample-cli rename demo notify-fix` のあともう一度 `sample-cli list` を実行する → `notify-fix` の行の作成日時が、控えた `demo` の作成日時と同じ
  - covers: r4
  - title: 名前を変えても作成日時が変わらない

### Step 2: 変えられないときは何も変えない
- [auto] s2-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` と `sample-cli init notes` のあと `sample-cli rename demo notes` を実行する → 終了コード 1 で `already exists: notes` と出て、続けて `sample-cli list` を実行すると `demo` と `notes` の行が 1 つずつ残っている
  - covers: r5
  - title: 使われている名前には変えない
- [auto] s2-c2: 空の `SAMPLE_CLI_HOME` で `sample-cli rename ghost notes` を実行する → 終了コード 1 で `session not found: ghost` と出て、続けて `sample-cli list` を実行しても `ghost` の行も `notes` の行も出ない
  - covers: r6
  - title: 無いセッションを指定したら何も変えない

## メモ
- コマンドの形（`sample-cli rename <今の名前> <新しい名前>`）と成功の文言は、既存のサブコマンド（`init`・`handoff`）の形に合わせて仮で決めた。失敗の文言は、今の製品が出している `already exists:`・`session not found:` に揃えた。
- 引き継ぎ中のセッション（session-handoff）の名前を変えたときの扱いは決めていない。引き継ぎの記録の置き場所が決まってから、要件を足すか見送るかを決める。

## 変更の要約
- 2026-12-10: 名前を後から変える詳細を新しく書いた
