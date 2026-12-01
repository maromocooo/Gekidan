---
id: virtual-gap
---

## 概要
仮想の見張りで通ったのに、人が実機で確かめたら落ちた。この食い違いは、ただの失敗として埋もれさせず、仮想テストの穴として残す。
どの仮想のチェックが通っていて、実機のどのチェックが何の理由で落ちたかを対で残し、同じ穴を次の仮想テストでふさぐ材料として Sakka に渡す。

## 要件
- r1: 実機で落ちた結果を、仮想で通ったチェックと対にして記録できる
- r2: 仮想テストの穴は、人の確認リストと進み具合の一覧に出る
- r3: 仮想テストの穴は、Sakka が台本を直す材料として渡る

## ステップ

### Step 1: 穴として記録する
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-gap && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-gap && cd ~/Gekidan/.tmp/try-gap && daihon check done-notify s1-c1 --fail --reason '許可したのに通知が出ない' --gap s1-c2` のあと `cat daihon/state/scenarios/done-notify.json` を実行する → `daihon check` は終了コード 0 で、`virtual_gaps` に仮想側 `s1-c2`（`by: script`）と実機側 `s1-c1`（`by: human`、理由「許可したのに通知が出ない」）の対が 1 つ増えている
  - covers: r1
- [auto] s1-c2: 続けて `kantoku manual --root .` と `daihon status` を実行する → `kantoku manual` の `done-notify` に「仮想テストの穴: 仮想では s1-c2 が通った（script、…）のに、実機の s1-c1 が落ちた（許可したのに通知が出ない）」と出て、`daihon status` の `done-notify` が「止まっている」で `仮想テストの穴 1` と出る
  - covers: r2

### Step 2: Sakka に渡る
- [auto] s2-c1: 続けて `sakka prompt --root .` を実行する → 「今の台本の要約」に、`done-notify` の仮想テストの穴（`s1-c2` が通って `s1-c1` が実機で落ちた）が、仕分けの要るものとして出る
  - covers: r3
