---
id: foundation-check
---

## 概要
多くのシナリオが乗る土台（実キーボードの入力が届く、OS の許可が通る、など）が、リリースの直前に初めて実機で落ちると、その上に作ったものが全部やり直しになる。だから土台の項目は、先行調査で動いた時点で 1 回だけ、人が実機で確かめる。
この土台確認は、リリース前の最終確認とは別に残し、チェックを「通った」にはしない。
逆に、作り終えた製品で人の確認そのものを通したときは、土台確認も済んだものとして扱い、同じ操作を土台の確認としてもう一度頼まない（real-check-once）。

## 要件
- r1: 土台の印のある人の確認は、先行調査の結果が出るまでは頼まれず、土台確認待ちと分かる
- r2: 先行調査の結果が出ると、土台確認として 1 回だけリストに載り、記録のコマンドに土台確認の印と試作の場所が入っている
- r3: 土台確認の記録は、チェックの結果とは別に残り、チェックは通ったにならない
- r4: 土台確認を記録したら、リストから消える

## ステップ

### Step 1: 先行調査が終わるまでは頼まれない
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-foundation && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-foundation && cd ~/Gekidan/.tmp/try-foundation && kantoku manual --root .` のあと `daihon status` を実行する → `kantoku manual` に `hotkey-resume` が出ず、`daihon status` の人の確認の欄に `hotkey-resume/s2-c2 [manual:physical-input] [foundation] 土台確認待ち` と出る
  - covers: r1
- [auto] s1-c2: 続けて `daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/` のあと `kantoku manual --root .` を実行する → `hotkey-resume` の `s2-c2` が「土台確認（1 回だけ実機で）・理由: 物理入力」として載り、記録のコマンドが `daihon check hotkey-resume s2-c2 --foundation --pass --target prototypes/global-hotkey/ --device '<実機>'` になっている
  - covers: r2

### Step 2: 土台確認を記録する
- [auto] s2-c1: 続けて `daihon check hotkey-resume s2-c2 --pass --foundation --target prototypes/global-hotkey/ --device '内蔵キーボード'` のあと `daihon status --json` を実行する → `hotkey-resume` の `s2-c2` に `foundation`（`by: human`、`target: prototypes/global-hotkey/`）が記録され、`record` は空のままで、`counts` の `passed` は `0`、`foundation_pending` は空
  - covers: r3
- [auto] s2-c2: 続けて `kantoku manual --root .` を実行する → `hotkey-resume` が出ない
  - covers: r4
