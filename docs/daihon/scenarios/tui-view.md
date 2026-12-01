---
id: tui-view
---

## 概要
1 行ずつの一覧では追いにくいとき、端末の中の画面で台本と進み具合を眺め、シナリオを選んで中身を確かめる。
実機で確かめた人の確認の結果も、同じ画面から記録できるようにする。記録できるのは人の確認だけで、見張りが付ける印には触れない。

## 要件
- r1: 稼働中のシナリオの状態と、見送りが、端末の画面の一覧で見分けられる
- r2: シナリオを選ぶと、チェックごとの状態と根拠が読める
- r3: 人の確認のチェックを画面の中で通った・落ちたとして記録でき、`daihon status` にも人の記録として出る
- r4: 自動のチェックは画面から記録できない

## ステップ

### Step 1: 一覧と中身を見る
- [manual:visual] s1-c1: `rm -rf ~/Gekidan/.tmp/try-tui && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-tui && cd ~/Gekidan/.tmp/try-tui && daihon tui` を実行して一覧を見る → `session-start` が作業中、`session-handoff` が止まっている、`done-notify` が人の確認待ちと見分けられ、`cloud-sync` と `session-share-link` は見送りとして稼働中の行と混ざらずに、崩れずに読める
  - covers: r1
- [manual:visual] s1-c2: 続けて `done-notify` を選び、`Tab` で詳細に移る → チェックごとに区分（auto・manual と理由）・状態・根拠（script・judge など）が読める大きさで出ている
  - covers: r2

### Step 2: 人の確認を記録する
- [auto] s2-c1: 続けて詳細で `done-notify` の `s2-c2` を選んで `x` を押し、`q` で閉じてから `daihon status --json` を実行する → `done-notify` の `s2-c2` が `passed` で、記録の `by` が `human` になっている
  - covers: r3
- [auto] s2-c2: 続けて `daihon tui` を開き、`done-notify` の詳細で自動のチェック `s1-c2` を選んで `!` を押し、`q` で閉じてから `daihon status --json` を実行する → `s1-c2` の記録は `by: script` の `passed` のまま変わらない
  - covers: r4
