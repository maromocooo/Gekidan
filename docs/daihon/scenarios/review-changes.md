---
id: review-changes
---

## 概要
Sakka が台本を書き足すたびに全部を読み直すのでは続かない。オーナーが読むのは、Sakka が締めに見せる今回の差分と、ペルソナとシナリオの 1 行までにする。
締めには、形式チェックの結果、今回足した・変えたものの 1 行ずつ、読んでほしい範囲、ペルソナを変えたときの承認の案内が、毎回同じ形で出る。あとから、前回読んだ時点と比べ直すこともできる。

## 要件
- r1: 対話を終えると、形式チェックの結果と、足した・変えたシナリオの 1 行ずつと、読んでほしい範囲が出る
- r2: ペルソナを足した・変えたときは、そのことと承認のコマンドが出る
- r3: 対話のあとからでも、前回読んだ時点（git の ref）と比べて同じ形で見直せる
- r4: 締めの差分だけを読んで、何が変わったかを判断できる

## ステップ

### Step 1: 締めで差分を読む
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-review ~/Gekidan/.tmp/try-review-new.md && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-review && cd ~/Gekidan/.tmp/try-review && git init -q && git add -A && git commit -qm base && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > ~/Gekidan/.tmp/try-review-new.md` のあと `SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-review-new.md daihon/scenarios.md'" sakka write --root .` を実行する（一覧に 1 行足すだけの偽の Sakka）→ 締めに `形式チェック（v2）: エラー 0 件、警告 2 件`、`+ session-rename [P3] @solo-dev: セッションの名前を後から変える`、「読んでほしいのは、ペルソナの定義と、上のシナリオの 1 行までです。」が順に出る
  - covers: r1
- [auto] s1-c2: 続けて `git checkout -q -- daihon` のあと `SAKKA_AGENT_CMD="sh -c 'echo - 長い説明は読まない >> daihon/personas/solo-dev.md'" sakka write --root .` を実行する（ペルソナを書き換える偽の Sakka）→ 締めに `~ ペルソナ @solo-dev: 中身が変わった（承認し直す）` と、`daihon approve persona solo-dev` で承認するよう案内する行が出る
  - covers: r2

### Step 2: あとから見直す
- [auto] s2-c1: 続けて `git checkout -q -- daihon && cp ~/Gekidan/.tmp/try-review-new.md daihon/scenarios.md` のあと `sakka summary --root . --since HEAD` を実行する → 「今回足した・変えたシナリオ（HEAD と比べて）:」のあとに `+ session-rename [P3] @solo-dev: セッションの名前を後から変える` が出る
  - covers: r3
- [manual:feel] s2-c2: Sakka と対話してシナリオを 2〜3 本足し、締めだけを読む → 台本のファイルを開かずに、何が足され何が変わったかを 1 分以内に判断でき、読む量が多すぎると感じない
  - covers: r4
  - title: 締めだけを読んで、何が変わったかを 1 分以内に判断できるか
  - steps: Sakka と対話してシナリオを 2〜3 本足す, 締めだけを読む
  - ok: 台本のファイルを開かずに、足されたものと変わったものが 1 分以内に分かり、読む量が多すぎると感じない

## メモ
- 2026-12-04（未明。とりまとめ役の依頼）: 人の確認 s2-c2 に `title`・`steps`・`ok` を足した（形式の警告 `V2-CHECK-TITLE` を消すため。人の記録は無いので、確かめ直しの手間は増えない）。仮決め（12/4 未明。オーナーの確認待ち）: 文は Sakka が書いた。
