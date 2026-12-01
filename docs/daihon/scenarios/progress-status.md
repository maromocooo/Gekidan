---
id: progress-status
---

## 概要
開発が台本からずれていないかを、ファイルを開かずに一目で確かめる。どのシナリオがどこまで通ったか、止まっているもの、人の確認を待っているもの、何かを待っていて着手できないものを見分けられるようにする。
「通った」の重みは根拠で違うので、各チェックの印が、スクリプト・判定モデル・強いモデル・Yakusha・人のどれを根拠に付いたのかまで辿れるようにする。

## 要件
- r1: 稼働中のシナリオごとに、状態（未検証・作業中・人の確認待ち・通った・止まっている・詳細なし）が 1 行で出る
- r2: 見送ったシナリオは「見送り」と出て、稼働中のものと混ざらない
- r3: 待っている依存（先行調査やほかのシナリオ）が出る
- r4: チェックごとに、誰が何を根拠に付けたかが分かる
- r5: 同じ内容を、機械が読める形（JSON）でも出せる

## ステップ

### Step 1: 一覧で見る
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-status && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-status && cd ~/Gekidan/.tmp/try-status && daihon status` を実行する → `session-start` が「作業中」、`session-handoff` が「止まっている」、`done-notify` が「人の確認待ち」、`hotkey-resume` が「未検証」、`session-archive` が「詳細なし」と、1 シナリオ 1 行で出る
  - covers: r1
- [auto] s1-c2: 続けて `daihon status` を実行する → `hotkey-resume` の行に `spike:global-hotkey` を待っていると出て、`cloud-sync` と `session-share-link` は稼働中のシナリオとは別に「見送り」としてまとまって出る
  - covers: r2, r3
- [auto] s1-c3: `cd ~/Gekidan && daihon status` を実行する → `docs/daihon/scenarios.md` の稼働中のシナリオがすべて 1 行ずつ出て、見送りの行は「見送り」としてまとまって出る
  - covers: r1, r2

### Step 2: 根拠を辿る
- [auto] s2-c1: `cd ~/Gekidan/.tmp/try-status && daihon status --json` を実行する → 終了コード 0 で JSON が出て、`done-notify` の `s1-c2` の根拠が `script`（`daihon/state/scripts/done-notify/s1-c2.sh`、終了コード 0）、`s1-c3` の根拠が `judge`（確率 `0.97`）と分かる
  - covers: r4, r5
- [auto] s2-c2: 続けて `daihon status --json` を実行する → `done-notify` の `s1-c1` が土台確認済み（`human`）、`session-start` の `s1-c1` の前の記録として `model`（`claude`）が残っていると分かる
  - covers: r4, r5
