---
id: agent-context
---

## 概要
作業エージェントに台本の全部を渡すと、関係のない手順に引きずられ、使用量も増える。渡すのは、プロジェクトの目的と担当シナリオの概要・要件・手順（今の状態つき）だけにする。
渡す文脈には、作業エージェントは台本に書き込まないという決まりも入れる。担当を決めていなければ、次に着手するシナリオが選ばれる。

## 要件
- r1: 担当シナリオを指定すると、プロジェクトの目的と、そのシナリオの概要・要件・手順とチェックの状態だけが出る
- r2: ほかのシナリオの手順は入らない
- r3: 担当を決めていなければ、次に着手するシナリオの文脈が出る
- r4: 同じ中身を機械が読める形でも出せ、一覧にないシナリオは断られる

## ステップ

### Step 1: 担当シナリオの文脈を受け取る
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-context && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-context && cd ~/Gekidan/.tmp/try-context && daihon context --scenario done-notify --for worker` を実行する → 終了コード 0 で、「担当シナリオ: done-notify」、優先度・ペルソナ・状態（人の確認待ち）、「プロジェクトの目的」、`done-notify` の概要と要件 `r1`・`r2`、各チェックの操作と期待と状態（通過・未検証）が出て、最後に作業エージェントは台本ディレクトリに書き込まないという決まりが出る
  - covers: r1
- [auto] s1-c2: 続けて `daihon context --scenario done-notify --for worker | grep -c 'sample-cli init\|sample-cli handoff'` を実行する → `0` と出る（`session-start` と `session-handoff` の手順は入っていない）
  - covers: r2
- [auto] s1-c3: 続けて `daihon context` を実行する → 「担当シナリオ: session-start」と出る（最優先で待っているもののない `session-start` が選ばれる）
  - covers: r3
- [auto] s1-c4: 続けて `daihon context --scenario done-notify --json` と `daihon context --scenario nobody` を実行する → 1 つ目は `purpose`・`overview`・`requirements`・`steps` を持つ JSON が出る。2 つ目は終了コード 1 で、シナリオ `nobody` がないと出る
  - covers: r4
