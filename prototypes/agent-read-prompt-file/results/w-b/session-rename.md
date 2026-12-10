---
id: session-rename
---

## 概要
作業を始めたときに付けた仮の名前を、やることがはっきりしてから分かりやすい名前に変え、あとで一覧から迷わず見つけられるようにする。
名前を変えても、それまでの記録（作った日時など）はそのまま残す。
変えられないときは、黙って終わらずに理由が分かるようにする。

## 要件
- r1: 今の名前と新しい名前を渡すだけで、セッションの名前を変えられる
- r2: 名前を変えても、作った日時と一覧での並び順は変わらない
- r3: 名前を変えたあとは、一覧に新しい名前だけが出て、古い名前は出ない
- r4: すでにある名前に変えようとしたときや、ないセッションを指したときは、何も変えずに理由を出す
- r5: サブコマンドを覚えていなくても、案内から名前の変え方が分かる

## ステップ

### Step 1: 名前を変えて、一覧で確かめる
- [auto] s1-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` のあと `sample-cli rename demo feature-x` を実行する → 終了コード 0 で `renamed session: demo -> feature-x` と出る
  - covers: r1
  - title: 名前を変えると、変えたことが 1 行で出る
- [auto] s1-c2: 続けて `sample-cli list` を実行する → 出力の行に `feature-x` があり、`demo` の行は無い
  - covers: r3
  - title: 一覧には新しい名前だけが出る
- [auto] s1-c3: 空の `SAMPLE_CLI_HOME` で `sample-cli init older` のあと `sample-cli init newer` を実行し、`sample-cli list` の `older` の行の作成日時を控えてから `sample-cli rename older renamed` を実行し、もう一度 `sample-cli list` を実行する → `renamed` の行に控えた作成日時がそのまま出て、`newer` が `renamed` より上に並ぶ
  - covers: r2
  - title: 名前を変えても、作った日時と並び順はそのまま

### Step 2: 変えられないときは理由を出す
- [auto] s2-c1: 空の `SAMPLE_CLI_HOME` で `sample-cli init demo` と `sample-cli init other` のあと `sample-cli rename demo other` を実行する → 終了コード 1 で `already exists: other` と出て、続けて実行した `sample-cli list` に `demo` と `other` が 1 行ずつ残っている
  - covers: r4
  - title: 使われている名前には変えず、理由を出す
- [auto] s2-c2: 空の `SAMPLE_CLI_HOME` で `sample-cli rename ghost new-name` を実行する → 終了コード 1 で `no such session: ghost` と出て、続けて実行した `sample-cli list` に `new-name` が出ない
  - covers: r4
  - title: ないセッションを指すと、理由を出して何も作らない

### Step 3: 名前の変え方に辿り着ける
- [auto] s3-c1: `sample-cli --help` を実行する → 出力に `rename <current> <new>` を含む行がある
  - covers: r5
  - title: ヘルプに名前の変え方が出る
- [auto] s3-c2: `sample-cli init demo` のあと、新しい名前を付け忘れて `sample-cli rename demo` を実行する → 終了コード 2 で標準エラーに `usage: sample-cli rename <current> <new>` と出て、`sample-cli list` には `demo` がそのまま残る
  - covers: r4, r5
  - title: 新しい名前を付け忘れると、使い方が出る

## 変更の要約
- 2026-12-10: 名前を後から変えるシナリオの詳細を新しく書いた
