---
id: license-dual
---

## 概要
Gekidan・Daihon・Kantoku・Sakka の 4 つのリポジトリは公開しているが、どれにもライセンスが書かれていない。このままでは、来た人が使ってよいのか、どの条件で使えるのかが分からない。
4 つとも、使う人が MIT と Apache-2.0 のどちらかを選べる形（両方のライセンス）にする。名義はオーナーの公開の名前だけにし、実名やメールアドレスは入れない。ライセンスのファイルを置くだけでなく、Rust のパッケージの記載と README にも同じことを書き、どこから見ても食い違わないようにする。
これが済むことは、Daihon と Kantoku の dev を main に入れる条件の 1 つ（オーナー、12/4）。

## 要件
- r1: 4 つのリポジトリの一番上に `LICENSE-MIT` と `LICENSE-APACHE` があり、同じ名前のファイルは 4 つのリポジトリで中身がそろっている
- r2: `LICENSE-APACHE` は Apache License 2.0 の正本の文そのままで、名前や年を書き入れていない
- r3: `LICENSE-MIT` は MIT ライセンスの文で、著作権の行は `Copyright (c) 2026 maromocooo` の 1 行だけ
- r4: ライセンスのファイルに、実名もメールアドレスも入っていない
- r5: `[package]` を持つ 7 つの `Cargo.toml` と `Kantoku/package.json` の license が、どれも `MIT OR Apache-2.0`
- r6: 4 つのリポジトリの `README.md` と `README.ja.md` の終わりにライセンスの節があり、MIT と Apache-2.0 のどちらかを選べることと、`LICENSE-MIT`・`LICENSE-APACHE` へのリンクがあり、リンク先のファイルがある

## ステップ

### Step 1: ライセンスのファイルがそろう
- [auto] s1-c1: リポジトリのルートで、`LICENSE-MIT`・`LICENSE-APACHE`・`Daihon/LICENSE-MIT`・`Daihon/LICENSE-APACHE`・`Kantoku/LICENSE-MIT`・`Kantoku/LICENSE-APACHE`・`Sakka/LICENSE-MIT`・`Sakka/LICENSE-APACHE` を `cmp` で比べる → 8 つともあり、4 つの `LICENSE-MIT` はバイト単位で同じ、4 つの `LICENSE-APACHE` もバイト単位で同じ
  - covers: r1
  - title: 4 つのリポジトリに 2 つのライセンスのファイルがあり、中身がそろっている
- [auto] s1-c2: リポジトリのルートで `LICENSE-APACHE` を読む → 行の数（`wc -l`）が 202 で、前後の空白を除くと `Apache License`・`Version 2.0, January 2004`・`TERMS AND CONDITIONS FOR USE, REPRODUCTION, AND DISTRIBUTION`・`END OF TERMS AND CONDITIONS`・`Copyright [yyyy] [name of copyright owner]` にちょうど合う行がこの順にあり、`maromocooo` と `@` はどこにも無い
  - covers: r2, r4
  - title: Apache のファイルが正本の文のままで、名前を書き入れていない
- [auto] s1-c3: リポジトリのルートで `LICENSE-MIT` を読む → `Copyright` で始まる行がちょうど 1 行で、その行は `Copyright (c) 2026 maromocooo` そのもの。`Permission is hereby granted, free of charge, to any person obtaining a copy` と `THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND` を含み、`@` はどこにも無い
  - covers: r3, r4
  - title: MIT のファイルの名義が maromocooo だけで、メールアドレスが無い

### Step 2: パッケージの記載がそろう
- [auto] s2-c1: `Daihon`・`Kantoku`・`Sakka` のそれぞれのフォルダで `cargo metadata --no-deps --offline --format-version 1` を実行し、`packages` の `name` と `license` と `license_file` を並べる → パッケージが合わせて 7 つ（Daihon 2 つ、Kantoku 4 つ、Sakka 1 つ）出て、どれも `license` が `MIT OR Apache-2.0`、`license_file` が `null`
  - covers: r5
  - title: Rust の 7 つのパッケージのライセンスが MIT OR Apache-2.0
- [auto] s2-c2: リポジトリのルートで `Kantoku/package.json` を JSON として読む → 一番上の `license` の値が `MIT OR Apache-2.0`
  - covers: r5
  - title: アプリの画面の側のパッケージにも同じライセンスが書いてある

### Step 3: README から分かる
- [auto] s3-c1: リポジトリのルートで、`README.md`・`README.ja.md`・`Daihon/README.md`・`Daihon/README.ja.md`・`Kantoku/README.md`・`Kantoku/README.ja.md`・`Sakka/README.md`・`Sakka/README.ja.md` の、コードブロックの外にある最後の `## ` 見出しから終わりまでを読む → 8 つとも、その見出しが `README.md` では `## License`、`README.ja.md` では `## ライセンス` で、節の中に `MIT` と `Apache` の語があり、同じフォルダの `LICENSE-MIT` と `LICENSE-APACHE` への相対リンクがあり、リンク先のファイルが README と同じフォルダにある
  - covers: r6
  - title: 8 つの README の終わりに、ライセンスの節と 2 つのファイルへのリンクがある

## メモ
- 2026-12-04（15 時ごろ）: オーナーが、Daihon と Kantoku の dev を main に入れる条件にライセンスを加えた。種類は「MIT と Apache-2.0 の両方」（とりまとめ役の質問への答え）。名義は maromocooo で、実名は入れない（オーナー）。ファイル・`Cargo.toml` の license・README に書く（オーナー）。
- 置き方（一番上に `LICENSE-MIT` と `LICENSE-APACHE`、著作権の行は `Copyright (c) 2026 maromocooo`）、`Kantoku/package.json` にも同じ値を書くこと、README の節の置き場所は、とりまとめ役の代理回答で決めた（オーナーの言葉ではない）。
- 正本の文との一致は、`.tmp/` の写しに頼らず、行の数と決まった行で見る（写しが消えても落ちないように。とりまとめ役の案）。`Copyright [yyyy] [name of copyright owner]` の行は Apache の文の付録のひな形で、書き換えないのが決まりの形。
- 実名が無いことは、実名を台本やスクリプトに書かずに確かめるため、「著作権の行が maromocooo の 1 行だけ」「`@` が無い（メールアドレスが無い）」で見る。
- README の節は、英語の `README.md` にひらがなとカタカナを入れない（readme-english の s1-c1）。節の中にコマンドのコードブロックを置かない（readme-english の s2-c1 がサブコマンドを数えるため）。
- GitHub がリポジトリのライセンスとして表示するかは見ない（他社のサービスの挙動になり `third-party-app` が立つため。ファイルの名前は GitHub が読む形にしてある）。
- 依存しているクレートのライセンス（Kantoku のアプリの側の MPL-2.0 など）は、このシナリオでは見ない。
- Daihon の `Cargo.toml` を直したあと、Kantoku と Sakka で `cargo update -p daihon-core` を打つと `Cargo.lock` が変わる。このシナリオのチェックは `--no-deps` で各リポジトリ自身のパッケージだけを見るので、`Cargo.lock` の更新はチェックの条件にしていない。
- リスクフラグの条件にはどれも当たらない（手元のファイルと `cargo metadata --offline` を読むだけ）。P1 は、dev を main に入れる条件で、公開の入口になるため（Sakka の案）。
- after: readme-english は、ライセンスの節を足す英語と日本語の README が、そのシナリオでそろうため。

## 変更の要約
- 2026-12-04: ライセンスのファイル・パッケージ・README を確かめる形で詳細を書いた
