---
id: spike-overdue
---

## 概要
先行調査には期限がある。期限を過ぎても結果が出ないまま調べ続けると、使用量と時間だけが溶けていく。期限を過ぎたら、続けるか、方式を変えるか、範囲を縮めるかをオーナーに聞く。
聞くのは 1 回だけにし、決めるまでは先行調査を勝手に走らせ続けない。

## 要件
- r1: 期限を過ぎて未決の先行調査は期限切れと分かり、続ける・方式を変える・範囲を縮めるの判断と、相談のしかたが示される
- r2: 期限切れは試験用の出力先に 1 回だけ知らせる
- r3: 期限切れの先行調査は、判断なしには走らせない
- r4: Sakka を開くと、期限切れの先行調査が分かる

## ステップ

### Step 1: 期限切れを知る
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-overdue && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-overdue && cd ~/Gekidan/.tmp/try-overdue && git init -q && perl -pi -e 's/^deadline: .*/deadline: 2026-11-30/' daihon/spikes/global-hotkey.md && git add -A && git commit -qm base && kantoku spike list --root .` のあと `daihon status` を実行する → `kantoku spike list` に `global-hotkey [未決・期限切れ]` と、続ける・方式を変える・範囲を縮めるのどれにするかを決めるよう促す行（`sakka consult --spike global-hotkey`）が出て、`daihon status` の先行調査の欄に「期限切れ（続行・別方式・範囲を縮める を決める）」と出る
  - covers: r1
- [auto] s1-c2: 続けて `kantoku spike list --root . --notify` を 2 回実行し、`wc -l < .kantoku/notifications.jsonl` を実行する → 1 回目は「期限切れを知らせました」、2 回目は「知らせ済みです」と出て、知らせは `1` 行だけ（`kind` が `spike_overdue`）
  - covers: r2
- [auto] s1-c3: 続けて `sakka prompt --root .` を実行する → 「今の台本の要約」の先行調査に `spike:global-hotkey` 未決（期限 2026-11-30、期限切れ）と出る
  - covers: r4

### Step 2: 判断するまで走らせない
- [auto] s2-c1: 続けて `KANTOKU_STRONG_MODEL=claude kantoku spike run --root . global-hotkey` を実行する → 終了コード 5 で「先行調査 global-hotkey は走らせていません」と、続ける・方式を変える・範囲を縮めるの選択肢が出て、強いモデルは呼ばれず、`daihon/state/spikes/global-hotkey.json` はできていない
  - covers: r3
