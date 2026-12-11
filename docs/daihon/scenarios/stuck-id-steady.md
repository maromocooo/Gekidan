---
id: stuck-id-steady
---

## 概要
見張りは、同じチェックが一定の時間より長く落ち続けると、詰まりの知らせを出し、同じ中身を Sakka への発見として置く。同じ詰まりでは 1 回だけのはずで、知らせの id で「同じ詰まり」を見分けている。ところがその id は、落ちた記録の並びのいちばん古い記録の時刻から作っていて、1 つのチェックが持つ記録は 20 件までなので、長く落ち続けると見張りのたびに id が変わり、新しい詰まりに数えられた（GitHub の Issue #74）。
仕分けていない「止まっている」の発見があるあいだは足さない、という守りは入った（stuck-once-until-triaged）。残っているのは 2 つ。仕分けたあとは id がまた動くので、同じ落ち続けでも知らせがもう 1 つ出る。もう 1 つは、抑えたときの 1 行が見張りの結果にしか出ず、修正ループの中の台本全体の見張り直しには出ないこと。
オーナーの言葉（12/8 夕。#74 について）「『id が動くこと自体を直す』は順の 8 と一緒。」
この行では、知らせの id を、同じチェックが同じ定義のまま落ち続けているあいだは動かない形にし、落ち続けが途切れてからまた落ちたときだけ新しい id にする。あわせて、修正ループの見張り直しでも、抑えたことを 1 行出す。

## 要件
- r1: 見張りの詰まりの知らせの id（知らせの `data.id` と、送ったものの控えの鍵）は、同じシナリオで、同じチェックが同じ定義のまま落ち続けているあいだ、落ちた記録の並びが記録の上限（20 件）を超えて並びのいちばん古い記録が見張りのたびに入れ替わっても変わらない
- r2: そのため、その詰まりの発見を `triage.md` で仕分けたあとも、同じ落ち続けのあいだは、見張りは新しい知らせも発見も足さない（stuck-notify の r3「同じ詰まりの知らせは 1 回だけ」）
- r3: 落ち続けが途切れた（そのチェックが通った、または定義が変わって記録が古くなった）あとに、また知らせの条件を満たすまで落ち続けたら、前と違う id の新しい詰まりとして、知らせと発見が 1 つずつ出る
- r4: 修正ループ（`kantoku fix`）の最後の台本全体の見張り直しでも、仕分けていない「止まっている」の発見があって知らせを抑えたときは、進み具合の行に、`kantoku watch` と同じ 1 行（シナリオの id、仕分け待ちの発見の id、「新しい知らせは出していない」）が出る（見張り直し 1 回につき、シナリオごとに 1 行）。`--json` の出力にも、抑えたことが分かる形でその発見の id が出る
- r5: 修正ループとデーモンが出す詰まり（試行が全敗、開発役が台本の側と報告した、判断待ち）の知らせと発見の出方は変えない。stuck-once-until-triaged の守り（仕分けるまで足さない、抑えた 1 行）も変えない

## ステップ

### Step 1: 仕分けたあとも、同じ落ち続けでは知らせが増えない
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-stuck-id && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stuck-id && cd ~/Gekidan/.tmp/try-stuck-id && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base && mkdir -p .kantoku ~/Gekidan/.tmp/stuck-id-bin && printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 0}}' > .kantoku/notices.json && printf '#!/bin/sh\nexit 1\n' > ~/Gekidan/.tmp/stuck-id-bin/sample-cli && chmod +x ~/Gekidan/.tmp/stuck-id-bin/sample-cli` のあと、`PATH="$HOME/Gekidan/.tmp/stuck-id-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を待たずに 25 回続けて実行する（しきい値は 0 分。22 回目からは見張りのたびに並びのいちばん古い記録が入れ替わる）。`jq -r 'select(.kind == "stuck") | .data.id' .kantoku/notifications.jsonl` で知らせの id を控え、`ls daihon/state/findings | grep 'session-start-stuck'` で発見を 1 つ得て、`daihon/triage.md` にその発見を `[declined]` と仕分けた 1 行（理由は「試しの仕分け」）を足す。続けて同じ見張りを待たずに 5 回続けて実行し、`ls daihon/state/findings | grep -c 'session-start-stuck'` と `jq -c 'select(.kind == "stuck")' .kantoku/notifications.jsonl | wc -l` を実行する → 控えた知らせの id は 1 つで、`watch/session-start` を含む。仕分けたあとの 5 回で、`grep -c` は `1` のまま、`wc -l` は `1` のまま（同じ落ち続けなので、新しい発見も知らせも出ない）
  - covers: r1, r2
  - title: 古い記録が入れ替わり、仕分けたあとも、同じ落ち続けでは知らせが増えない
- [auto] s1-c2: 続けて（s1-c1 の写しのまま）、偽の `sample-cli` を前に置かずに `PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を 1 回実行して `jq -r '.checks["s1-c1"].result.state' daihon/state/scenarios/session-start.json` を読み、そのあと偽の `sample-cli` を前に置いた見張り（`PATH="$HOME/Gekidan/.tmp/stuck-id-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model`）を待たずに 2 回続けて実行して、`jq -r 'select(.kind == "stuck") | .data.id' .kantoku/notifications.jsonl` と `ls daihon/state/findings | grep -c 'session-start-stuck'` を実行する → 1 回目のあとの `state` は `passed`。知らせの id は 2 つで、2 つ目は s1-c1 で控えた id と違い、`watch/session-start` を含む。発見は 2 つ
  - covers: r3
  - title: 一度通ってからまた落ち続けると、新しい詰まりとして 1 つ出る

### Step 2: 修正ループの見張り直しでも、抑えたことが出る
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-stuck-id-fix && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stuck-id-fix && cd ~/Gekidan/.tmp/try-stuck-id-fix` で写しを作り、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いてから、`git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base && mkdir -p .kantoku ~/Gekidan/.tmp/stuck-id-bin2 && printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 0}}' > .kantoku/notices.json` とする。偽の `sample-cli` を `~/Gekidan/.tmp/stuck-id-bin2/sample-cli` に置く（最初の引数が `list` なら終了コード 1 で終わり、ほかは `exec ~/Gekidan/Daihon/examples/sample-project/sample-cli "$@"` で本物に渡す。見本で `list` を打つのは session-start の `s1-c2` だけ）。`PATH="$HOME/Gekidan/.tmp/stuck-id-bin2:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を待たずに 2 回続けて実行し（session-start に仕分けていない見張りの「止まっている」の発見が 1 つできる）、その発見の id を F とする。続けて `SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/.tmp/stuck-id-bin2:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > out.txt 2> err.txt` を実行し、同じ修正ループに `--json` を足して `> out.json 2> err2.txt` を付けてもう 1 回実行してから、`ls daihon/state/findings | grep -c 'session-start-stuck'` を実行する → `err.txt` に、F を含む行がちょうど 1 行あり、その行に `session-start` と「新しい知らせは出していない」がある。`out.json` に F がある。`grep -c` は `1`（修正ループの見張り直しで、発見は増えていない）
  - covers: r4, r5
  - title: 修正ループの見張り直しでも、抑えたことが仕分け待ちの発見の id つきで 1 行出る

## メモ
- 2026-12-11（9 時台。とりまとめ役の依頼で行と詳細を書いた）。オーナーの言葉は概要に写した（12/8 夕、#74 について。本人の言葉を、とりまとめ役が取り次いだもの）。#74 の残りの (a)（知らせの id そのものを動かない形にする）と (b)（抑えたときの 1 行が `kantoku fix` の見張り直しには出ない）を 1 本にした（どちらも Kantoku の見張りの詰まりの所で、確かめ方も同じ写しで済むため。Sakka の判断）。ほかの行（小さな 3 本、#75）と直す所は重ならない。
- 事実（Sakka がコードを読んで確かめたもの）:
  - 知らせの id は Kantoku の `crates/kantoku-core/src/agent_runs/stuck_link.rs` の `raise_for_watch` で `watch/<シナリオ>/<落ちた記録の並びの最初の時刻>` として作られ、送ったものの控え（`.kantoku/notices/sent.json`）の鍵は `stuck:<その id>`。並びは、今の結果と、同じ定義の落ちた履歴を続けたもの（`failing_chain`）。履歴は `daihon-core` の上限（`HISTORY_LIMIT`、20 件）で古いものから落ちる。
  - 発見の id（`f-<日付>-<シナリオ>-stuck-<n>`）は記録の時刻から作っていない（`notice/stuck.rs` の `next_finding_id`）。動くのは知らせの id。
  - 抑えたときの 1 行は、`crates/kantoku-cli/src/lib.rs` の `stuck_held_line`（`<シナリオ>: 仕分けていない「止まっている」の発見（<id>）があるので、新しい知らせは出していない（triage.md で仕分けるまで増やさない）`）で、`kantoku watch` の結果を出す所からだけ出る。修正ループの見張り直しは、進み具合の行（標準エラーの `  │ `）を `watch/verify.rs` の `note` で出すが、抑えたときの分かれ道は `note` を呼ばない。修正ループの `--json`（判定の報告）にも、抑えたことの項目が無い。
- **id の作り方は決めない**: 動かないことと、途切れたら変わることだけを要件にした（r1・r3）。作り方の見当（作る側への申し送り。要件にしていない）: 落ち続けの始まりを、上限で消える履歴ではなく、Kantoku の控えか状態に残して使う、など。
- **仕分けたあとは 0 にした**（r2）: stuck-once-until-triaged の r2 は「仕分けたあとは、また 1 つ出してよい（多くて 1 つ）」で、0 も含む。オーナーの言葉の「id が動くこと自体を直す」を、同じ落ち続けは仕分けても同じ詰まり、と読んだ（Sakka の判断）。仕分けで台本を直した（`[applied]`。チェックの定義が変わる）ときは、記録が古くなって落ち続けが途切れるので、また落ちれば新しい詰まりとして出る（r3）。`[declined]`（台本を直さない）と仕分けたものを、同じ落ち続けのあいだにもう一度鳴らしたいなら、r2 を直す。仮決め（オーナーの追認待ち）。
- `--json` の項目の名前は決めず、発見の id が入っていることだけを見る（stuck-once-until-triaged の r4 と同じ）。修正ループの `--json` は、標準出力に 1 つの JSON を出す形を変えない。
- 前からある行とのつながり（Sakka が確かめた事実）:
  - stuck-once-until-triaged の s2-c1（仕分けたあとに増えるのは多くて 1 つ）は、0 で通るので崩れない。s1-c1・s1-c2・s3-c1 も変わらない。
  - stuck-notify の s2-c2〜s2-c4（1 分待ってから知らせ、同じ詰まりは増えない）は、落ち続けの始まりが変わらないので崩れない。
  - そのため前からあるチェックの文は変えていない。
- 前からあるテストのコードとの関わり: 知らせの id の形（`watch/<シナリオ>/<時刻>`）をそのまま見ているテストがあれば、この行の動きそのものを見ているテストになる。Sakka はテストのコードまでは読んでいないので、作る側が見つけたら、書き換えずに止まって、とりまとめ役に名前を伝える（オーナーに聞く）。作る側への決まり: 前からあるテストのコードの行は、消さない・書き換えない（守りのチェック 3 つが見ている）。新しい動きは新しいテストで確かめる。
- チェックの作り方: stuck-once-until-triaged と同じ（しきい値 0 分、偽の `sample-cli`、本物のモデルは呼ばない）。偽の `sample-cli` の置き場は `~/Gekidan/.tmp/stuck-id-bin`・`~/Gekidan/.tmp/stuck-id-bin2` にした（stuck-notify・stuck-once-until-triaged の置き場と取り合わないため）。s1-c2 の通る見張りは、見本の試験台の本物の `sample-cli`（`Daihon/examples/sample-project`）を使う（session-start の `s1-c1`・`s1-c2` は本物で通る。`s1-c3` は再実行用スクリプトが無く、モデルなしでは確かめられないので、落ちた記録にならない）。s2-c1 の修正ループの回し方は fix-tool-fresh の s2-c1 と同じ（`SAMPLE_CLI_FULL=1` の試験台で session-handoff の `s2-c1` が通り、台本全体の見張り直しまで進む）。
- 直す前の道具で落ちるか: s1-c1 は、仕分けたあとの 1 回目で id が変わって知らせと発見が 1 つずつ足されるので、`grep -c` も `wc -l` も `2` になり落ちる（Sakka がコードを読んで立てた見込み。直す前のコードで実際に落ちることは、開発役かとりまとめ役が確かめる）。s2-c1 は、修正ループの標準エラーに抑えた 1 行が無いので落ちる。**s1-c2 は直す前でも通る守りのチェック**（途切れたあとは新しい詰まりとして出ることを見る。id を動かなくしすぎて、本当に新しい詰まりまで止めていないかを見る）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の直し）。先行調査は作らない。v0.2.1 には入れない。
- 前提（after）: stuck-once-until-triaged（抑える守りと 1 行。通っている）。

## 変更の要約
- 2026-12-11: 詰まりの知らせの id を動かなくし、修正ループの見張り直しにも抑えた 1 行を出す確かめを書いた
