---
id: stuck-once-until-triaged
---

## 概要
見張りは、同じチェックが一定の時間より長く落ち続けると、そのシナリオに「止まっている」の知らせを出し、同じ中身を Sakka への発見として置く。同じ詰まりでは 1 回だけのはずだった。
ところが 2026-12-08 には、まだ作っていない 5 本の行が落ち続けているだけなのに、台本全体を見張り直すたびに、5 本のそれぞれに発見がもう 1 つずつ足され、仕分けていない発見が 70 件をこえた。中身の違いはたった時間と直近の試行だけで、決めることは 5 つのまま。進み具合の表示と Sakka の始めの知らせがこの数で埋まり、本当に新しい詰まりが埋もれる。
仕分けていない「止まっている」の発見がそのシナリオにもうあるあいだは、見張りは同じシナリオに発見を足さず、知らせも出さない。ただし黙っては抑えず、抑えたことと、どの発見が仕分け待ちかを、見張りの結果に 1 行で出す。仕分けたあとも落ち続けていれば、また 1 つ出してよい。修正ループとデーモンが出す詰まりは、今までどおり出る。

## 要件
- r1: 見張りが落ち続けるシナリオに「止まっている」の発見（`from` が `watcher`、`kind` が `stuck`）を置いたら、その発見が `triage.md` で仕分けられるまで、見張りは同じシナリオに「止まっている」の発見を足さず、詰まりの知らせも出さない。落ちた記録の並びが記録の上限（20 件）を超えて、並びのいちばん古い記録が見張りのたびに入れ替わり、入れ替わった先の記録もしきい値（`unresolved_minutes`）より古いときも同じ
- r2: その発見が仕分けられたあとは、まだ落ち続けていて知らせの条件を満たせば、見張りは同じシナリオにまた発見を置いてよい。置くのは、仕分けのあとで多くて 1 つ（それもまた仕分けるまで増えない）
- r3: 修正ループとデーモンが出す詰まり（試行が全敗、開発役が台本の側と報告した、判断待ち）の知らせと発見は、今までどおり出る。そのシナリオに仕分けていない見張りの「止まっている」の発見があっても止めない
- r4: r1 で知らせを抑えたときは、見張りの出力のそのシナリオの所に、抑えたことと仕分け待ちの発見の id が分かる 1 行を出す（見張り 1 回につき、シナリオごとに 1 行）。`--json` の出力にも、抑えたことが分かる形でその発見の id を出す

## ステップ

### Step 1: 古い記録が入れ替わっても、仕分けるまでは 1 つのまま
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-stuck-once && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stuck-once && cd ~/Gekidan/.tmp/try-stuck-once && git init -q && git add -A && git commit -qm base && mkdir -p .kantoku ~/Gekidan/.tmp/stuck-once-bin && printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 0}}' > .kantoku/notices.json && printf '#!/bin/sh\nexit 1\n' > ~/Gekidan/.tmp/stuck-once-bin/sample-cli && chmod +x ~/Gekidan/.tmp/stuck-once-bin/sample-cli` のあと（しきい値は 0 分。落ちた記録はどれも、できたときからしきい値より古い）、`PATH="$HOME/Gekidan/.tmp/stuck-once-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を、待たずに 25 回続けて実行し、`jq '.checks["s1-c1"].history | length' daihon/state/scenarios/session-start.json` と `ls daihon/state/findings | grep -c 'session-start-stuck'` と `jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l` を実行する → `jq` の history の数は `20`（落ちた記録が上限に達し、22 回目からは見張りのたびに並びのいちばん古い記録が、しきい値より古い記録に入れ替わった）。`grep -c` は `1`、`wc -l` は `1`（入れ替わりが 4 回起きても、session-start の「止まっている」の発見と詰まりの知らせは 1 つだけ）
  - covers: r1
  - title: 古い記録が入れ替わっても、止まっているの発見は 1 つだけ
- [auto] s1-c2: 続けて同じ見張り（`PATH="$HOME/Gekidan/.tmp/stuck-once-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model`）をもう 1 回実行して出力を受け取り、同じ見張りに `--json` を足してもう 1 回実行して出力を受け取ってから、`ls daihon/state/findings | grep 'session-start-stuck'` を実行する → `ls` の出す発見は s1-c1 と同じ 1 つ（`f-…-session-start-stuck-1`）のまま。1 回目の出力では、その発見の id を含む行がちょうど 1 行で、その行に `session-start` と「新しい知らせは出していない」がある。`--json` の出力にもその発見の id がある
  - covers: r1, r4
  - title: 抑えたことが、仕分け待ちの発見の id つきで見張りの出力に 1 行出る

### Step 2: 仕分けたあとも、増えるのは多くて 1 つ
- [auto] s2-c1: 続けて `ls daihon/state/findings | grep -c 'session-start-stuck'` と `jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l` で今の数を控え、`daihon/triage.md` に、s1-c1 でできた `f-…-session-start-stuck-1` を `[declined]` と仕分けた 1 行（理由は「試しの仕分け」）を足し、`PATH="$HOME/Gekidan/.tmp/stuck-once-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を待たずに 5 回続けて実行してから（しきい値は 0 分のままで、記録は上限に達しているので、見張りのたびに並びのいちばん古い記録が入れ替わる）、同じ 2 つの数をもう一度数え、`ls daihon/state/findings | grep 'session-start-stuck'` を実行する → 控えた数から増えた発見は 1 つ以下、増えた知らせも 1 つ以下。`ls` の出す発見のうち `triage.md` に無い（仕分けていない）ものは 1 つ以下
  - covers: r2
  - title: 仕分けたあとに増えるのは多くて 1 つ

### Step 3: 修正ループの詰まりは止めない
- [auto] s3-c1: `rm -rf ~/Gekidan/.tmp/try-stuck-once-fix && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stuck-once-fix && cd ~/Gekidan/.tmp/try-stuck-once-fix && git init -q && git add -A && git commit -qm base && mkdir -p .kantoku && printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 0}}' > .kantoku/notices.json` のあと、s1-c1 と同じ偽の `sample-cli` を前に置いて `kantoku watch --root . --once --scenario session-start --force --no-model` を待たずに 2 回続けて実行する（session-start に仕分けていない見張りの「止まっている」の発見が 1 つできる）。続けて `~/Gekidan/.tmp/stuck-once-bin/worker.sh` に偽の開発役（製品は何も変えず、`KANTOKU_SUMMARY: s1-c1 の期待が試験台の sample-cli と食い違う` の行と、Kantoku の README に書かれた書き方で原因を台本とする行を出す）を作り、`PATH="$HOME/Gekidan/.tmp/stuck-once-bin:$PATH" kantoku fix --root . --scenario session-start --yes --no-model --max-retries 3 --worker "cmd:sh $HOME/Gekidan/.tmp/stuck-once-bin/worker.sh"` を実行してから、`jq -r 'select(.kind == "stuck" and .scenario == "session-start") | "\(.id) \(.from) \(has("kantoku_fix_stop"))"' daihon/state/findings/*.json` と `jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l` を実行する → `kantoku fix` は、開発役が台本の側の食い違いと報告したので止めたことを出し、最後の行が「merge しない」。`jq` は 2 行で、1 行は `watcher` で `false`、もう 1 行は `true`（修正ループが止まったときの発見）。`wc -l` は `2`（見張りの知らせと、修正ループの知らせ）
  - covers: r3
  - title: 見張りの発見が残っていても、修正ループの詰まりは出る

## メモ
- 直すのは Kantoku だけ（`Kantoku/crates/kantoku-core/src/agent_runs/stuck_link.rs` のあたり）。直し方の向き（仕分けていない発見があるあいだは足さない、修正ループとデーモンの詰まりの扱いは変えない）は代理の答え（とりまとめ役の読み。オーナーの言葉ではない）のとおり。
- 原因の見当: 見張りの知らせの id は `watch/<シナリオ>/<落ちた記録の並びの最初の時刻>` で、並びはチェックの今の結果と履歴から作る。履歴は daihon-core の上限（`HISTORY_LIMIT`、20 件）で古いものから落ちるので、21 回より長く落ち続けると、見張りのたびに並びの最初が入れ替わり、id が変わって「同じ詰まり」と見なされない。入れ替わった先の記録もしきい値より古ければ、毎回知らせの条件を満たし、発見が 1 つ足される（とりまとめ役が 12/8 に本物の控え `.kantoku/notices/sent.json` で確かめた。linux-ci-pass では id の時刻が前の日の記録の時刻で進み、そのたびに発見が足された）。
- 2026-12-08（2 回目）: 最初のチェックは、修正ループで開発役が何も変えないうちに 3 つとも通った（判定「merge してよい」、差分なし、何も merge していない）。s1-c1 はしきい値 1 分で 70 秒待ってから 24 回回す形だったので、入れ替わった先の記録は数秒前の見張りの記録で、しきい値より新しく、直す前のコードでも知らせが出なかった。そこで、しきい値を 0 分にして（設定は 0 以上の整数で、0 なら落ちた記録はどれもすぐ条件を満たす。Sakka が `notice/stuck.rs` の `should_notify` を読んで確かめた）、入れ替わった先の記録もしきい値より古い形にした。直す前のコードなら、s1-c1 では 22 回目から 25 回目の 4 回で発見が 4 つ足されて 5 つになり、s1-c2 では出力に抑えた 1 行が無く、s2-c1 では仕分けのあとの 5 回で 5 つ足されるはず（この見込みは Sakka がコードを読んで立てた。直す前のコードで実際に落ちることは、開発役かとりまとめ役が確かめる）。
- s2-c1 は、仕分ける前の数を控えて「仕分けのあとで増えた数」を数える形にした。s1-c1 で増えた分に頼らず、このチェックだけで直す前後を見分けるため。「多くて 1 つ」にしたのは、id を直したときは増えず、直さないときは 1 つ増える、の両方を許すため。
- s3-c1 は、今までどおり出ることを守るチェックなので、直す前のコードでも通る（直したときに修正ループの詰まりまで止めていないかを見る）。70 秒待つのをやめて、しきい値 0 分で 2 回続けて回す形にしただけで、見ていることは変えていない。
- r4 と s1-c2（抑えたことを見張りの出力に 1 行出す）は、オーナーの言葉（12/8 夕:「黙って抑える形は残したくありません」）で、この行に足した。行の形（「新しい知らせは出していない」の文、発見の id を入れる、`--json` にも出す、見張り 1 回につきシナリオごとに 1 行）は代理の答え（とりまとめ役の読み）のとおり。`--json` の項目の名前は決めず、発見の id が入っていることだけを見る。
- 「id が動くこと自体を直す」は、この行には足さない（オーナーの言葉: 小さな 3 本＝順の 8 と一緒）。r1 を満たせば、id を直してもよい。
- stuck-notify の r3（同じ詰まりの知らせは 1 回だけ）と s2-c4 とは食い違わないので、stuck-notify のチェックの文は変えていない。
- 偽の `sample-cli` と偽の開発役の置き場は `~/Gekidan/.tmp/stuck-once-bin` にした（stuck-notify の `~/Gekidan/.tmp/fake-bin` と取り合わないため）。

## 変更の要約
- 2026-12-08: 直す前で落ちるよう、知らせのしきい値を 0 分にし、古い記録が入れ替わる形で見るようにした
- 2026-12-08: 知らせを抑えたとき、見張りの出力に 1 行出る確認を足した
