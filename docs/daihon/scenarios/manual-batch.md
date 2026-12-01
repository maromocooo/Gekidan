---
id: manual-batch
---

## 概要
人が実機で確かめないと危ないところだけを、短いリストにまとめて 1 回で頼む。依頼がばらばらに何度も届くと、人の確認が細切れになるからだ。
リストには、何を・なぜ人が・どう操作して何が見えればよいか・結果をどう記録するかが揃っていて、記録したものはリストから消える。まだ頼む段階でないもの（自動のチェックが通っていない、先行調査の結果待ち）は載せない。

## 要件
- r1: 人の確認が要る項目が、シナリオごとに理由・操作・期待と、結果を記録するコマンドつきの 1 つのリストで出る
- r2: 自動のチェックが通っていないシナリオの項目や、先行調査の結果待ちの土台確認は、まだリストに載らない
- r3: リストの知らせは、中身が変わったときだけ出る
- r4: 記録した結果は人の記録として残り、その項目はリストから消える

## ステップ

### Step 1: リストを受け取る
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-manual && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-manual && cd ~/Gekidan/.tmp/try-manual && git init -q && git add -A && git commit -qm base && kantoku manual --root .` を実行する → 「人の確認リスト（2 件、仮想テストの穴 1 件）」と出て、`done-notify` の `s1-c1`（理由: OS のダイアログ）と `s2-c2`（理由: 見た目）が操作・期待と `daihon check done-notify … --pass` / `--fail` のコマンドつきで並ぶ
  - covers: r1
- [auto] s1-c2: 続けて `kantoku manual --root . --json` を実行する → `hotkey-resume`（自動のチェックが未検証で、先行調査 `global-hotkey` の結果待ち）の項目が `groups` に 1 つもない
  - covers: r2
- [auto] s1-c3: 続けて `kantoku manual --root . --notify` を 2 回実行し、`wc -l < .kantoku/notifications.jsonl` を実行する → 1 回目は「知らせを出しました」、2 回目は「前回の知らせ（…）から変わっていないので、出していません」と出て、知らせは `1` 行だけ
  - covers: r3

### Step 2: 結果を記録する
- [auto] s2-c1: 続けて `daihon check done-notify s2-c2 --pass --device '内蔵ディスプレイ'` のあと `kantoku manual --root .` を実行する → `daihon check` は終了コード 0 で、リストは「1 件」になって `s2-c2` が消え、`daihon/state/scenarios/done-notify.json` の `s2-c2` が `by: human`・`device: 内蔵ディスプレイ` で `passed` になっている
  - covers: r4
- [auto] s2-c2: 続けて `kantoku manual --root . --notify` のあと `wc -l < .kantoku/notifications.jsonl` を実行する → 中身が変わったので「知らせを出しました」と出て、知らせが `2` 行になる
  - covers: r3
