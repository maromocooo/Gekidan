---
id: judge-select
---

## 概要
見張りの使用量を抑えるため、強いモデルを呼ぶ前に、軽い判定モデルが「このチェックは確かめ直すべきか」「結果は期待に合っているか」を判定する。判定モデルが自信を持てないときだけ、強いモデルに回す。
判定はすべてログに残し、あとで判定モデルを比べたり差し替えたりする材料にする。当面の判定モデルはモデルを使わない決め打ちで動く。

## 要件
- r1: 再実行用スクリプトのあるチェックはスクリプトで確かめ、ないチェックは判定モデルが確かめ直すかどうかを選ぶ
- r2: 判定モデルが決められないときだけ強いモデルに回り、強いモデルがなければモデル待ちと分かる
- r3: 判定はすべてログに残り、判定器ごとの件数と問いの種類で要約できる

## ステップ

### Step 1: 判定モデルが選ぶ
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-judge-select && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-judge-select && cd ~/Gekidan/.tmp/try-judge-select && git init -q && git add -A && git commit -qm base` のあと `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行する → `s1-c1` と `s1-c2` がスクリプトで `passed`、スクリプトのない `s2-c1` が判定モデルの判断で確かめ直さない（`kept`、`via: judge`）として出て、`model_calls` が `0`
  - covers: r1
- [auto] s1-c2: 続けて `kantoku judge --root . --use off` のあと `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行する → `s2-c1` が「判定が決められず、強いモデルが要る」として `needs_model` になり、`model_calls` は `0` のまま
  - covers: r2
- [auto] s1-c3: 続けて `kantoku judge --root . --use local` のあと `kantoku judge log --root .` と `kantoku judge log --root . --json` を実行する → `heuristic` の判定の件数が出て、JSON の `by_kind` に `log_matches` と `needs_reverify` がある
  - covers: r3

### Step 2: 自信がないときは強いモデルが確かめる
- [auto] s2-c1: 続けて、本物のモデルの代わりに、一時フォルダ `$F` に偽の `claude` を置く（実行権限つき。Kantoku が渡す頼みの全文を標準入力から読む〔Kantoku は組み込みのエージェントへの頼みを引数に載せず、標準入力で渡す。引数からは頼みを読まない〕。頼みの中の `チェック <id>:` の行から、どのチェックで呼ばれたかを 1 行ずつ記録し、通ったという所見だけを答えて 0 で終わる。スクリプトは書かない）。`kantoku judge --root . --use off` のあと `KANTOKU_STRONG_MODEL=claude PATH="$F:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行し、`kantoku judge --root . --use local` で戻す → `s2-c1` が強いモデルで確かめられ（`recorded_by: model`）、`model_calls` が 1 以上で、スクリプトのある `s1-c1` と `s1-c2` には強いモデルを使っていない（偽の `claude` の記録に `s2-c1` があり、`s1-c1` も `s1-c2` も無い）
  - covers: r2
  - title: 判定が決められないときだけ、強いモデルが確かめる

## メモ
- **偽の `claude` の読み方を文に書いた**（2026-12-12 の 18 時台。とりまとめ役の依頼。事実はとりまとめ役が確かめたもの）: kantoku-prompt-not-arg の修正ループで、Kantoku は強いモデル（claude）への頼みを引数に載せず、標準入力で渡すようになった。前の再実行用スクリプトは、見張りが書いたときに、偽の `claude` が頼みを最後の引数から読む形にしていた（前の文には読み方の決まりが無かった）ので、どのチェックで呼ばれたかを読めずに s2-c1 が落ちた。製品は台本（kantoku-prompt-not-arg の r1・r2）どおりで、食い違いは台本の側（再実行用スクリプトの前提）と仕分けた。s2-c1 に偽の `claude` の読み方を書いた（定義が変わるので、次の見張りでスクリプトが作り直される）。確かめていること（判定が決められないときだけ強いモデルに回り、スクリプトのあるチェックには使わない）は変えていない。期待の括弧の中は、前のスクリプトが見ていた見方を文にしたもの。
- 偽の `claude` を使うのは、テストで本物のモデルを呼ばない決まりのため。直す前の Kantoku（頼みを引数に載せる）では、偽の `claude` がどのチェックかを読めないので s2-c1 は落ちる。

## 変更の要約
- 2026-12-12: 強いモデルの代わりの偽物が、頼みを標準入力から読むと書いた
