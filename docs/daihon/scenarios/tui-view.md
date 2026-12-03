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
  - title: 端末の一覧で、シナリオの状態と見送りが見分けられるか
  - steps: 見本の台本を写して Daihon の TUI を開く, 一覧を見る
  - ok: 作業中・止まっている・人の確認待ちが見分けられ、見送りの 2 本は稼働中の行と混ざらずに、崩れずに読める
- [manual:visual] s1-c2: 続けて `done-notify` を選び、`Tab` で詳細に移る → チェックごとに区分（auto・manual と理由）・状態・根拠（script・judge など）が読める大きさで出ている
  - covers: r2
  - title: 詳細で、確認ごとの区分・状態・根拠が読めるか
  - steps: done-notify を選ぶ, Tab で詳細に移る
  - ok: 確認ごとに区分（自動か人か、人なら理由）・状態・根拠が読める大きさで出ている

### Step 2: 人の確認を記録する
- [auto] s2-c1: 続けて詳細で `done-notify` の `s2-c2` を選んで `x` を押し、`q` で閉じてから `daihon status --json` を実行する → `done-notify` の `s2-c2` が `passed` で、記録の `by` が `human` になっている
  - covers: r3
- [auto] s2-c2: 続けて `daihon tui` を開き、`done-notify` の詳細で自動のチェック `s1-c2` を選んで `!` を押し、`q` で閉じてから `daihon status --json` を実行する → `s1-c2` の記録は `by: script` の `passed` のまま変わらない
  - covers: r4

## メモ
- 2026-12-04（未明。とりまとめ役の依頼）: 人の確認 s1-c1・s1-c2 に `title`・`steps`・`ok` を足した（形式の警告 `V2-CHECK-TITLE` を消すため。人の記録は無いので、確かめ直しの手間は増えない）。仮決め（12/4 未明。オーナーの確認待ち）: 文は Sakka が書いた。
