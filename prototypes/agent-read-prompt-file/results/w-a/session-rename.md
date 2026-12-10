---
id: session-rename
---

## 概要
作業を始めたときに付けた名前が、進めるうちに中身と合わなくなることがある。
セッションを作り直さずに名前だけを変え、あとで一覧から迷わず見つけられるようにする。
名前を変えても、作った日時や一覧での並びは失われない。

## 要件
- r1: サブコマンドを覚えていなくても、ヘルプから名前の変え方が分かる
- r2: 今の名前と新しい名前を渡すだけで、セッションの名前を変えられる
- r3: 名前を変えたあとは、一覧に新しい名前で出て、古い名前では出ない
- r4: 名前を変えても、作った日時と一覧での並びは変わらない
- r5: 新しい名前がほかのセッションと重なるときは、何も変えずに断る
- r6: 無いセッションの名前を変えようとしたときは、黙って終わらずに理由を出す

## ステップ

### Step 1: 名前の変え方を見つける
- [auto] s1-c1: `sample-cli --help` を実行する → 終了コード 0 で、出力に `rename` を含む行があり、その行から今の名前と新しい名前の 2 つを渡すと分かる
  - covers: r1
  - title: ヘルプに名前の変え方が出る

### Step 2: 名前を変えて一覧で確かめる
- [auto] s2-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` のあと `sample-cli rename demo login-fix` を実行する → 終了コード 0 で `renamed session: demo -> login-fix` と出る
  - covers: r2
  - title: 今の名前と新しい名前を渡すと、名前が変わる
- [auto] s2-c2: 続けて `sample-cli list` を実行する → 出力に `login-fix` の行があり、`demo` を含む行は無い
  - covers: r3
  - title: 一覧には新しい名前だけが出る
- [auto] s2-c3: 空の `SAMPLE_CLI_HOME` で `sample-cli init older` のあと `sample-cli init newer` を実行し、`sample-cli list` で `older` の行の作成日時を控えてから `sample-cli rename older first` を実行し、もう一度 `sample-cli list` を実行する → `first` の行に控えたのと同じ作成日時が出て、`newer` の行が `first` の行より上に並ぶ
  - covers: r4
  - title: 名前を変えても、作った日時と並びは変わらない

### Step 3: 名前を変えられないときは理由が出る
- [auto] s3-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` と `sample-cli init other` のあと `sample-cli rename demo other` を実行し、続けて `sample-cli list` を実行する → rename は終了コード 1 で `already exists: other` と出て、一覧には `demo` と `other` の行がどちらも残る
  - covers: r5
  - title: ほかと重なる名前には変えず、どちらのセッションも残る
- [auto] s3-c2: 空の `SAMPLE_CLI_HOME` で `sample-cli rename ghost login-fix` を実行し、続けて `sample-cli list` を実行する → rename は終了コード 1 で `no such session: ghost` と出て、一覧に `login-fix` の行は無い
  - covers: r6
  - title: 無いセッションを指すと、理由が出て何も作られない

## 変更の要約
- 2026-12-10: 名前を後から変える手順を新しく書いた
