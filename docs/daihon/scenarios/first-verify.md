---
id: first-verify
---

## 概要
まだ一度も確かめていないチェックは、再実行するスクリプトがないので、強いモデルが台本の手順を実際に踏んで確かめる。そのとき、次からモデルなしで確かめ直せるように、再実行用のスクリプトを残す。
強いモデルの「できました」をそのまま信じず、残したスクリプトを Kantoku 自身が走らせた結果で記録する。強いモデルが使えない環境では、勝手に通ったにせず、モデル待ちとして分かるようにする。

## 要件
- r1: スクリプトのないチェックは、強いモデルが使えないとき、状態を変えずにモデル待ちと報告される
- r2: 強いモデルが使えるとき、初めてのチェックは強いモデルが確かめ、再実行用スクリプトが台本の状態に残る
- r3: 記録は、残したスクリプトを Kantoku が走らせた結果を根拠にし、強いモデルが付けたと分かる
- r4: 次の見張りからは、残したスクリプトの再実行だけで、モデルを呼ばずに確かめられる

## ステップ

### Step 1: 強いモデルがないとき
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-first && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-first && cd ~/Gekidan/.tmp/try-first && printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha と sample-cli init beta を実行し、sample-cli list を実行する → alpha と beta が 1 行ずつ出る' >> daihon/scenarios/session-start.md && git init -q && git add -A && git commit -qm base` のあと `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` と `ls daihon/state/scripts/session-start` を実行する → 足した `s2-c2` が `needs_model`（再実行用スクリプトがなく、強いモデルが設定されていない）として出て、`model_calls` が `0`、`ls` の出力に `s2-c2.sh` はない
  - covers: r1

### Step 2: 強いモデルが初回を確かめる
- [auto] s2-c1: 続けて、本物のモデルの代わりに、一時フォルダ `$F` に偽の `claude` を置く（実行権限つき。Kantoku が渡す頼みの全文を標準入力から読む〔Kantoku は組み込みのエージェントへの頼みを引数に載せず、標準入力で渡す。引数からは頼みを読まない〕。頼みの中の `- 書く場所（リポジトリのルートから）: ` の行の場所に、頼みの中の `# daihon-check:` と `# def-hash:` の 2 行を先頭に持ち、`s2-c2` の手順を踏むスクリプトを書いて、`KANTOKU_VERIFY_RESULT: passed` と `KANTOKU_VERIFY_SUMMARY: <1 行>` の 2 行を答え、0 で終わる）。`KANTOKU_STRONG_MODEL=claude PATH="$F:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行する → `s2-c2` が `passed` になり、`model_calls` が 1 以上で、`daihon/state/scripts/session-start/s2-c2.sh` ができている
  - covers: r2
  - title: 初めてのチェックを強いモデルが確かめ、再実行用スクリプトが残る
- [auto] s2-c2: 続けて（s2-c1 の、頼みを標準入力から読む偽の `claude` での見張りのあと）`daihon status --json` を実行する → `session-start` の `s2-c2` の記録が `by: model`（`actor` に `claude`）で、根拠に `daihon/state/scripts/session-start/s2-c2.sh` と終了コード `0` がある
  - covers: r3
  - title: 記録は強いモデルが付けたと分かり、残したスクリプトの結果が根拠になる
- [auto] s2-c3: 続けて（s2-c1 の、頼みを標準入力から読む偽の `claude` での見張りのあと）`PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json` を実行する → `s2-c2` がスクリプトの再実行で `passed` になり、`model_calls` が `0`
  - covers: r4
  - title: 次の見張りは、残したスクリプトの再実行だけで済む

## メモ
- **偽の `claude` の読み方を文に書いた**（2026-12-12 の 18 時台。とりまとめ役の依頼。事実はとりまとめ役が確かめたもの）: kantoku-prompt-not-arg の修正ループで、Kantoku は強いモデル（claude）への頼みを引数に載せず、標準入力で渡すようになった。前の再実行用スクリプトは、見張りが書いたときに、偽の `claude` が頼みを最後の引数から読む形にしていた（前の文には読み方の決まりが無かった）ので、s2-c1〜s2-c3 が落ちた。製品は台本（kantoku-prompt-not-arg の r1・r2）どおりで、食い違いは台本の側（再実行用スクリプトの前提）と仕分けた。s2-c1 に、偽の `claude` が頼みを標準入力から読むことを書き、s2-c2・s2-c3 にも同じ前提を書いた（定義が変わるので、次の見張りでスクリプトが作り直される）。確かめていること（初めてのチェックを強いモデルが確かめてスクリプトを残す、記録の根拠、再実行だけで済む）は変えていない。
- 偽の `claude` を使うのは、テストで本物のモデルを呼ばない決まりのため。直す前の Kantoku（頼みを引数に載せる）では、偽の `claude` が頼みを読めないので s2-c1 は落ちる。

## 変更の要約
- 2026-12-12: 強いモデルの代わりの偽物が、頼みを標準入力から読むと書いた
