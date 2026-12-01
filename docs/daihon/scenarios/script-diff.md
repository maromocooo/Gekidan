---
id: script-diff
---

## 概要
Sakka が台本を書き足すたびに全部を読み直さなくて済むように、前回から足した・変えた・見送ったシナリオだけを 1 行ずつ見られるようにする。
比べる相手は、前回読んだときの版（git のコミット）。変わっていなければ、変わっていないと分かる。

## 要件
- r1: 足したシナリオが、優先度・ペルソナ・1 行の説明つきで出る
- r2: 手順を変えたシナリオが、変えたチェックの id つきで出る
- r3: 見送りに移したシナリオが、見送った理由つきで出る
- r4: 変わったところがなければ、変更なしと分かる

## ステップ

### Step 1: 変わっていないときと、足したとき
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-diff && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-diff && cd ~/Gekidan/.tmp/try-diff && git init -q && git add -A && git commit -qm base && daihon diff --since HEAD` を実行する → 終了コード 0 で、変更なしと出る
  - covers: r4
- [auto] s1-c2: 続けて `perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md && daihon diff --since HEAD` を実行する → `+ session-rename [P3] @solo-dev: セッションの名前を後から変える` の 1 行が出る
  - covers: r1

### Step 2: 手順を変えたときと、見送ったとき
- [auto] s2-c1: 続けて `perl -pi -e 's/出力の行に/出力の 1 行目に/' daihon/scenarios/session-start.md && daihon diff --since HEAD` を実行する → `~ session-start: チェック変更 s1-c2` の 1 行が出る
  - covers: r2
- [auto] s2-c2: 続けて `perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md && daihon diff --since HEAD` を実行する → `- session-archive → 見送り: 片づけるほどセッションを溜める人がいない` の 1 行が出る
  - covers: r3
