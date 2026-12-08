---
id: stuck-once-until-triaged
---

## 概要
見張りは、同じチェックが一定の時間より長く落ち続けると、そのシナリオに「止まっている」の知らせを出し、同じ中身を Sakka への発見として置く。同じ詰まりでは 1 回だけのはずだった。
ところが 2026-12-08 には、まだ作っていない 5 本の行が落ち続けているだけなのに、台本全体を見張り直すたびに、5 本のそれぞれに発見がもう 1 つずつ足され、仕分けていない発見が 70 件をこえた。中身の違いはたった時間と直近の試行だけで、決めることは 5 つのまま。進み具合の表示と Sakka の始めの知らせがこの数で埋まり、本当に新しい詰まりが埋もれる。
仕分けていない「止まっている」の発見がそのシナリオにもうあるあいだは、見張りは同じシナリオに発見を足さず、知らせも出さない。仕分けたあとも落ち続けていれば、また 1 つ出してよい。修正ループとデーモンが出す詰まりは、今までどおり出る。

## 要件
- r1: 見張りが落ち続けるシナリオに「止まっている」の発見（`from` が `watcher`、`kind` が `stuck`）を置いたら、その発見が `triage.md` で仕分けられるまで、見張りは同じシナリオに「止まっている」の発見を足さず、詰まりの知らせも出さない。落ちた記録の並びが記録の上限（20 件）を超えて、並びのいちばん古い記録が見張りのたびに入れ替わっても同じ
- r2: その発見が仕分けられたあとは、まだ落ち続けていて知らせの条件を満たせば、見張りは同じシナリオにまた発見を置いてよい。置くのは、仕分けのあとで多くて 1 つ（それもまた仕分けるまで増えない）
- r3: 修正ループとデーモンが出す詰まり（試行が全敗、開発役が台本の側と報告した、判断待ち）の知らせと発見は、今までどおり出る。そのシナリオに仕分けていない見張りの「止まっている」の発見があっても止めない

## ステップ

### Step 1: 見張りを繰り返しても、仕分けるまでは 1 つのまま
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-stuck-once && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stuck-once && cd ~/Gekidan/.tmp/try-stuck-once && git init -q && git add -A && git commit -qm base && mkdir -p .kantoku ~/Gekidan/.tmp/stuck-once-bin && printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 1}}' > .kantoku/notices.json && printf '#!/bin/sh\nexit 1\n' > ~/Gekidan/.tmp/stuck-once-bin/sample-cli && chmod +x ~/Gekidan/.tmp/stuck-once-bin/sample-cli` のあと、`PATH="$HOME/Gekidan/.tmp/stuck-once-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を 1 回、`sleep 70` のあと同じ見張りを 24 回続けて実行し、`jq '.checks["s1-c1"].history | length' daihon/state/scenarios/session-start.json` と `ls daihon/state/findings | grep -c 'session-start-stuck'` と `jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l` を実行する → `jq` の history の数は `20`（落ちた記録が上限に達し、並びのいちばん古い記録が入れ替わった）。`grep -c` は `1`、`wc -l` は `1`（見張りを 25 回回しても、session-start の「止まっている」の発見と詰まりの知らせは 1 つだけ）
  - covers: r1
  - title: 25 回見張っても、止まっているの発見は 1 つだけ

### Step 2: 仕分けたあとも、増えるのは多くて 1 つ
- [auto] s2-c1: 続けて `daihon/triage.md` に、s1-c1 でできた `f-…-session-start-stuck-1` を `[declined]` と仕分けた 1 行（理由は「試しの仕分け」）を足し、`PATH="$HOME/Gekidan/.tmp/stuck-once-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を 5 回続けて実行してから、`ls daihon/state/findings | grep 'session-start-stuck'` と `jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l` を実行する → `ls` の出す発見は 2 つ以下で、そのうち `triage.md` に無い（仕分けていない）ものは 1 つ以下。`wc -l` は 2 以下
  - covers: r2
  - title: 仕分けたあとに増えるのは多くて 1 つ

### Step 3: 修正ループの詰まりは止めない
- [auto] s3-c1: `rm -rf ~/Gekidan/.tmp/try-stuck-once-fix && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stuck-once-fix && cd ~/Gekidan/.tmp/try-stuck-once-fix && git init -q && git add -A && git commit -qm base && mkdir -p .kantoku && printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 1}}' > .kantoku/notices.json` のあと、s1-c1 と同じ偽の `sample-cli` を前に置いて `kantoku watch --root . --once --scenario session-start --force --no-model` を 1 回、`sleep 70` のあともう 1 回実行する（session-start に仕分けていない見張りの「止まっている」の発見が 1 つできる）。続けて `~/Gekidan/.tmp/stuck-once-bin/worker.sh` に偽の開発役（製品は何も変えず、`KANTOKU_SUMMARY: s1-c1 の期待が試験台の sample-cli と食い違う` の行と、Kantoku の README に書かれた書き方で原因を台本とする行を出す）を作り、`PATH="$HOME/Gekidan/.tmp/stuck-once-bin:$PATH" kantoku fix --root . --scenario session-start --yes --no-model --max-retries 3 --worker "cmd:sh $HOME/Gekidan/.tmp/stuck-once-bin/worker.sh"` を実行してから、`jq -r 'select(.kind == "stuck" and .scenario == "session-start") | "\(.id) \(.from) \(has("kantoku_fix_stop"))"' daihon/state/findings/*.json` と `jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l` を実行する → `kantoku fix` は、開発役が台本の側の食い違いと報告したので止めたことを出し、最後の行が「merge しない」。`jq` は 2 行で、1 行は `watcher` で `false`、もう 1 行は `true`（修正ループが止まったときの発見）。`wc -l` は `2`（見張りの知らせと、修正ループの知らせ）
  - covers: r3
  - title: 見張りの発見が残っていても、修正ループの詰まりは出る

## メモ
- 直すのは Kantoku だけ（`Kantoku/crates/kantoku-core/src/agent_runs/stuck_link.rs` のあたり）。直し方の向き（仕分けていない発見があるあいだは足さない、修正ループとデーモンの詰まりの扱いは変えない）は代理の答え（とりまとめ役の読み。オーナーの言葉ではない）のとおり。
- 原因の見当（Sakka が読んだ。確かめは開発役に任せる）: 見張りの知らせの id は `watch/<シナリオ>/<落ちた記録の並びの最初の時刻>` で、並びはチェックの今の結果と履歴から作る。履歴は daihon-core の上限（`HISTORY_LIMIT`、20 件）で古いものから落ちるので、21 回より長く落ち続けると、見張りのたびに並びの最初が入れ替わり、id が変わって「同じ詰まり」と見なされない。Gekidan の台本の linux-ci-pass の状態は、11 のチェックのどれも今の結果 1 つと履歴 20 件で、上限に達している。12/7 の控えの id の時刻は、知らせを出した時刻ではなく並びの最初の時刻なので、12/7 のうちから増えているように見えるだけだと読んだ。
- id が動くこと自体を直す（並びの最初の時刻を履歴の上限に左右されないようにする）かは、開発役に任せる（代理の答え）。r1 を満たせば、どちらでもよい。s2-c1 で仕分けたあとに増えるのを「多くて 1 つ」にしたのは、id を直したときは増えず、直さないときは 1 つ増える、の両方を許すため。
- s1-c1 は、見張りを 25 回回して履歴の上限を超えさせる。上限に達しなければ前の作りでも通ってしまい、直した証拠にならないため。
- stuck-notify の r3（同じ詰まりの知らせは 1 回だけ）と s2-c4 とは食い違わないので、stuck-notify のチェックの文は変えていない。
- 偽の `sample-cli` と偽の開発役の置き場は `~/Gekidan/.tmp/stuck-once-bin` にした（stuck-notify の `~/Gekidan/.tmp/fake-bin` と取り合わないため）。
