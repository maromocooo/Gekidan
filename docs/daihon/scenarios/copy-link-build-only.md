---
id: copy-link-build-only
---

## 概要
見張り・先行調査・通し稽古は、始めた時点の作業中のフォルダの中身を別の場所に写して確かめる（watch-while-editing）。今の写しは、git で無視しているフォルダを写さずに、作業中のフォルダへのリンクにしている。そのため、写しの中でそうしたフォルダ（作業用の一時フォルダなど）に書いたものが、作業中のフォルダにそのまま現れる。
リンクにするのは、写すと重く、作り直すと時間のかかるビルドの置き場だけに絞る（オーナー「お勧めどおり」）。ほかの git で無視しているフォルダは写しに持ち込まず、写しの中で書いたものが作業中のフォルダに漏れないようにする。写しを置く場所は今のままにする（オーナー）。

## 要件
- r1: 見張り・先行調査・通し稽古の写しでリンクにするのは、git で無視しているフォルダのうちビルドの置き場（`target/`・`node_modules/`・`.tools/`）だけ。ほかの git で無視しているフォルダ（`.tmp/` など）は、写しに写さず、リンクも張らない
- r2: 写しの中で、リンクにしていない git で無視しているフォルダに書いたものは、作業中のフォルダに現れない
- r3: 写しの中でも、ビルドの置き場の中身（ビルドした実行ファイルなど）はそのまま使える
- r4: Kantoku の README に、写しでリンクにするフォルダと、ほかの git で無視しているフォルダは写しに無いことが書いてある

## ステップ

### Step 1: リンクはビルドの置き場だけで、写しの中で書いたものは漏れない
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); T=$ROOT/.tmp/try-links-tools` に、Kantoku の README の `cmd:` の書き方に従う偽の強いモデル `fake.sh` を作る。偽物は見張りで呼ばれたら、自分の場所の `target`・`node_modules`・`.tools`・`.tmp`・`out` のそれぞれについて、シンボリックリンクなら `link`、ただのフォルダなら `dir`、無ければ `none` を、`名前 種類` の形で `$T/seen.txt` に 1 行ずつ書き、`target/release/hello` を実行した出力を `$T/seen.txt` に足し、自分の場所に `.tmp/from-copy` と `out/from-copy` を書いてから、「通った」と答える。続けて `rm -rf "$ROOT/.tmp/try-links" "$T/seen.txt"` のあと、`$ROOT/.tmp/try-links` に小さな v2 の台本（ペルソナ `dev`、シナリオ `hello` と、`target/release/hello` を実行して `hi` と出るかを見る自動のチェック `s1-c1`）を作り、`.gitignore` に `target/`・`node_modules/`・`/.tools/`・`/.tmp/`・`/out/` を書き、`target/release/hello`（`hi` と出す実行できるスクリプト）・`node_modules/pkg/index.js`・`.tools/bin/tool`・`.tmp/keep.txt`・`out/keep.txt` を置いて `git init` し、全部を commit してから、そのフォルダで `KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku watch --root . --once --scenario hello --force` を実行し、`cat "$T/seen.txt"` と `ls -A .tmp out` を実行する → `seen.txt` は `target link`・`node_modules link`・`.tools link`・`.tmp none`・`out none` の 5 行と `hi` の行。作業中のフォルダの `.tmp` と `out` には `keep.txt` だけがあり、`from-copy` は無い
  - covers: r1, r2, r3
  - title: 写しでリンクにするのはビルドの置き場だけで、写しの中で書いたものは漏れない

### Step 2: README で伝える
- [auto] s2-c1: リポジトリのルートで `Kantoku/README.md` を読む → 見張り・先行調査・通し稽古の写しでリンクにするのは `target/`・`node_modules/`・`.tools/` だけで、ほかの git で無視しているフォルダは写しに無い（写しの中で書いたものは作業中のフォルダに現れない）ことが書いてある
  - covers: r4
  - title: 写しでリンクにするフォルダが README にある

## メモ
- 2026-12-04（昼）: オーナーが朝の報告の 4 に「写しの置き場は今のままで OK です。リンクにするフォルダは、お勧めどおりビルドの置き場（target/・node_modules/・.tools/）に絞ってください」と答えた。
- 今の写しは、git で無視しているフォルダ（`target/`・`.tmp/`・`.tools/` など）を写さずにリンクにしている（とりまとめ役が確かめた事実）。
- watch-while-editing に足さず別のシナリオにしたのは、watch-while-editing は全部のチェックが通っていて、チェックを足すと「通った」でなくなるため（view-jump-to-todo と同じ扱い）。watch-while-editing のチェックの定義は変えていない。
- 仮決め（Sakka）: リンクにしないフォルダは、写しに写さない（無い）ことにした。写すと、`.tmp/` のように大きくなりうるフォルダを毎回写すことになり、`~/Gekidan/.tmp/` にはオーナーが使っている別の台本があって、読むことも避ける決まりがあるため（CLAUDE.md）。写しの中で要るなら、スクリプトが自分で作る（`mkdir -p`）。
- Gekidan 自身の台本の再実行用スクリプトのうち、`~/Gekidan/.tmp/` を元の場所のまま使うもの（とりまとめ役が確かめた事実）は、この直しのあとも元の `.tmp/` を使う。リポジトリのルートからの `.tmp/` で書いたもの（quick-start などの新しいチェック）は、写しの中では写しの `.tmp/` を使う。
- `.tools/` はリポジトリの直下だけ、`target/` と `node_modules/` はどの深さでもビルドの置き場として扱う（Sakka の読み。Gekidan では `Daihon/target/` などサブモジュールの中にある）。s1-c1 は直下のものだけを見る。
- このシナリオのチェックは、`~/Gekidan` を文に書かず、リポジトリのルートからの場所で書いた（quick-start のメモと同じ）。偽物が自分の場所でファイルを書くので、見張りがその結果を使うかどうか（watch-while-editing の r7）は、このチェックでは見ていない。
- リスクフラグの条件にはどれも当たらない。P1 は watch-while-editing と同じ（Sakka の案）。いつ作るかは、とりまとめ役がオーナーに聞いている。
