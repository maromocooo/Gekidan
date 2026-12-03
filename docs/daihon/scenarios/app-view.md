---
id: app-view
---

## 概要
Kantoku のアプリを開いているときは、ターミナルに切り替えずに、同じ画面で v2 の台本と進み具合を見る。どのシナリオがどこまで通ったか、何を根拠に通ったか、何を待っているか、見送ったものとその理由が分かるようにする。
人の確認の結果もアプリから記録でき、ターミナルで見る進み具合と食い違わない。

## 要件
- r1: v2 の台本のシナリオが、1 行の説明・優先度・ペルソナ・進み具合つきで出て、見送りは理由つきで別に出る
- r2: シナリオを選ぶと、チェックごとの根拠と、依存待ちが分かる
- r3: 人の確認の結果をアプリから記録でき、`daihon status` にも人の記録として出る

## ステップ

### Step 1: 台本と進み具合を見る
- [manual:visual] s1-c1: `rm -rf ~/Gekidan/.tmp/try-app && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-app && git -C ~/Gekidan/.tmp/try-app init -q && git -C ~/Gekidan/.tmp/try-app add -A && git -C ~/Gekidan/.tmp/try-app commit -qm base` のあと、Kantoku のアプリで `~/Gekidan/.tmp/try-app` をプロジェクトとして登録し、「Daihon＆作業状況」を開く → 稼働中の 5 本が 1 行の説明・優先度・ペルソナ・チェックの進み具合つきで並び、`cloud-sync` と `session-share-link` は見送りとして理由つきで別に出て、文字が崩れずに読める
  - covers: r1
  - title: アプリの画面で、シナリオの一覧と見送りが崩れずに読めるか
  - steps: 見本の台本を写してアプリにプロジェクトとして登録する, 「Daihon＆作業状況」を開く
  - ok: 稼働中の 5 本が説明・優先度・ペルソナ・進み具合つきで並び、見送りの 2 本は理由つきで別に出て、文字が崩れていない
- [manual:visual] s1-c2: 続けて `done-notify` と `hotkey-resume` を順に選ぶ → `done-notify` のチェックごとに根拠（script・judge・人）が読め、`hotkey-resume` には `spike:global-hotkey` を待っていることが出ている
  - covers: r2
  - title: シナリオを選ぶと、確認ごとの根拠と依存待ちが読めるか
  - steps: done-notify を選ぶ, hotkey-resume を選ぶ
  - ok: done-notify は確認ごとに何を根拠に付けたかが読め、hotkey-resume は先行調査を待っていると出ている

### Step 2: 人の確認を記録する
- [manual:visual] s2-c1: 続けて `done-notify` の `s2-c2` で確認OK を押し、ターミナルで `cd ~/Gekidan/.tmp/try-app && daihon status --json` を実行する → アプリの画面で `s2-c2` が通ったに変わり、`daihon status --json` でも `s2-c2` が `by: human` の `passed` になっている
  - covers: r3
  - title: アプリで押した確認OK が、人の記録として残るか
  - steps: done-notify の s2-c2 で確認OK を押す, ターミナルで進み具合を JSON で出す
  - ok: アプリの画面でも進み具合の JSON でも、s2-c2 が人の記録の「通った」になっている

## メモ
- 2026-12-04（未明。とりまとめ役の依頼）: 人の確認 s1-c1・s1-c2・s2-c1 に `title`・`steps`・`ok` を足した（形式の警告 `V2-CHECK-TITLE` を消すため。人の記録は無いので、確かめ直しの手間は増えない）。仮決め（12/4 未明。オーナーの確認待ち）: 文は Sakka が書いた。
