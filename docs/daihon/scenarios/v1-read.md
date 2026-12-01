---
id: v1-read
---

## 概要
v2 を入れても、v1 の台本で回している既存のプロダクトを止めない。v1 の台本は v2 に移さなくてもそのまま読めて、v2 の新しい規則で急にエラーにならない。
人が実機で確かめた結果も、v1 の台本では今までどおり本文に書き戻される。v2 に移すかどうかは、あとでオーナーが決める。

## 要件
- r1: v1 の台本を移さずに検証でき、v2 の規則は当てはめられない
- r2: v1 の台本の状態が、本文の印のとおりに一覧に出る
- r3: 人が記録した結果は、v1 の台本では本文に書き戻され、`state/` は作られない

## ステップ

### Step 1: 移さずに読む
- [auto] s1-c1: `cd ~/Gekidan/Kantoku && daihon validate` を実行する → 終了コード 0 で、`V2-` で始まる指摘が 1 つも出ない
  - covers: r1
- [auto] s1-c2: `cd ~/Gekidan/Daihon/examples && daihon status` を実行する → `rio-herdr-cross-machine` が「止まっている」、`sample-project-workflow` が「未検証」と出る
  - covers: r2
- [auto] s1-c3: 続けて `daihon status --json` を実行する → `rio-herdr-cross-machine` の `s1-c1` の根拠が `legacy`（元のファイル `scenarios/01-rio-herdr-cross-machine.md`）と分かる
  - covers: r2

### Step 2: 人の記録は本文に書き戻す
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-v1 && cp -R ~/Gekidan/Daihon/examples ~/Gekidan/.tmp/try-v1 && cd ~/Gekidan/.tmp/try-v1 && daihon check sample-project-workflow s1-c1 --pass` を実行する → 終了コード 0 で、`scenarios/02-sample-project-workflow.md` の `s1-c1` の行が `- [x] [auto] s1-c1:` で始まる行に変わる
  - covers: r3
- [auto] s2-c2: 続けて `test -e daihon/state; echo $?` を実行する → `1` と出る（`state/` は作られていない）
  - covers: r3
