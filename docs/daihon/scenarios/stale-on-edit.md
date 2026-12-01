---
id: stale-on-edit
---

## 概要
Sakka が手順や期待を書き換えたら、以前の「通った」をそのまま信じない。書き換えたチェックだけが検証待ちに戻り、見張り役が次の見張りで確かめ直す。
書き換えていないチェックの結果や、ステップの題名を変えただけの整理では戻らないので、見張りの手間が無駄に増えない。

## 要件
- r1: 操作か期待を書き換えたチェックは、検証待ち（定義が変わった）に戻る
- r2: 書き換えていないチェックの結果は、そのまま残る
- r3: ステップの題名を変えただけでは、検証待ちに戻らない
- r4: 書き換える前に作った再実行用のスクリプトは、古いものとして示される

## ステップ

### Step 1: 期待を書き換えたチェックだけが戻る
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-stale && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stale && cd ~/Gekidan/.tmp/try-stale && perl -pi -e 's/1 行増える/1 行だけ増える/ if /s1-c2:/' daihon/scenarios/done-notify.md && daihon status --json` を実行する → `done-notify` の `s1-c2` が `stale` になり、`s1-c3` と `s2-c1` は `passed` のまま
  - covers: r1, r2
- [auto] s1-c2: 続けて `daihon status` を実行する → `done-notify` が「人の確認待ち」から「作業中」に変わり、検証待ちのチェックとして `s1-c2` が出る
  - covers: r1
- [auto] s1-c3: 続けて `daihon validate` を実行する → 終了コード 0 のまま、`daihon/state/scripts/done-notify/s1-c2.sh` が古いという `V2-STATE-SCRIPT` の警告が出る
  - covers: r4

### Step 2: 題名を変えただけでは戻らない
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-stale && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stale && cd ~/Gekidan/.tmp/try-stale && perl -pi -e 's/^### Step 1: 初めて通知を出す/### Step 1: 通知を初めて出す/' daihon/scenarios/done-notify.md && daihon status` を実行する → `done-notify` は「人の確認待ち」のままで、検証待ちのチェックは出ない
  - covers: r3
