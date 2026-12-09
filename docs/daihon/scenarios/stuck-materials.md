---
id: stuck-materials
---

## 概要
12/9 の見本の件では、デーモンが行を止めたあと、調べる人は時刻とシナリオの名前から記録を探し当てるしかなかった。いまは、デーモンが行を止めても知らせが 1 行書かれるだけで、ページの「あなたがやること」や様子を見るに出る詰まりのカードは置かれない。修正ループの判定の記録は回すたびに上書きされ、前の回の判定と、その回に使った道具の作ったときの commit は、どこにも残らない。そのため、「古い道具で回っていた」「日付が変わっただけで落ち始めた」のような原因を、あとから見分けられない。
オーナーの言葉（12/9。要点）「調べるのに足りない記録は、行を書くときに挙げる。」オーナーの答え（12/10）「最初の段（順 1〜5）の詳細を書いて、作り始めてください。」
この行では、デーモンが回した 1 本ごとの記録を上書きせずに残し、行を止めたときに、調べるのに要る各回の記録の場所をまとめた詰まりのカードを置く。原因を調べること自体は、あとの investigate-command と daemon-investigate で行う。

## 要件
- r1: デーモンが修正ループを 1 本回し終えるたびに（途中で止めた回を除く）、その回の記録を対象のリポジトリの `.kantoku/auto-fix/runs/<YYYYMMDD-HHMMSS>-<シナリオ>.json` に 1 つ残し、前の回の記録を上書きしない。中身は、`scenario`（シナリオ）・`started_at`（始めた時刻）・`outcome`（デーモンが決めた結果。知らせの `data.reason` と同じ名前）・`head`（始めたときの作業中のフォルダの HEAD の commit）・`fix`（その回の `kantoku fix --json` の出力。判定を出さずに終わったときは `null`）・`kantoku`（その回に使った `kantoku` の `build-info --json` の出力）・`tools`（デーモンの `PATH` にある `daihon`・`sakka`・`gekidan` のうち、`build-info --json` に答えたものの、名前をキーにした答え）。今までの `.kantoku/auto-fix/fix.json`（いちばん新しい回の判定）はそのまま残る
- r2: 残した回の記録は、プロジェクトごとに新しいものから 100 個までは消さない
- r3: デーモンがシナリオを止めたとき（入れられずに終わった回が 3 回になったときと、stuck-same-reason の同じ理由で 2 回めのとき）、デーモンは詰まりの発見（`kind: stuck`・`from: watcher`・`scenario` がそのシナリオ）を 1 つ置く。これが、ページの「あなたがやること」と様子を見るに出る詰まりのカードになる
- r4: r3 の発見の詳しい説明に、数えた回ごと（数えが 0 に戻ってから止まるまで）に、その回の時刻・結果・判定の 1 行と、次の場所（リポジトリのルートからの相対パス）が並ぶ: その回の記録（r1）、修正ループのタスク（`.kantoku/tasks/` の `.md`）と開発役とのやりとりの記録（`.kantoku/tasks/` の `.log`）、置かれなかった下書き（`.kantoku/verify/unplaced/` の下。あれば）。あわせて、その回に使った道具ごとに、名前と、作ったときの commit の先頭 7 文字（r1 の `kantoku` と `tools` にあるもの）が並ぶ。最後に `sakka consult --finding <id>` の打ち方が入る
- r5: r3 の発見に、定義していないキー `kantoku_auto_fix_stopped` があり、`scenario` と、`runs`（数えた回の記録の場所の並び。古い順）を持つ。`scenario_stopped` の知らせの `data.finding` に、置いた発見の id が入る
- r6: 発見と知らせの中の絶対パスは、Kantoku の伏せ字（ホームは `~`、一時フォルダは `$TMPDIR`、リポジトリのルートは `.`）に置き換えて書く。回の記録（r1）は実行時の置き場に置くので、伏せ字にしない
- r7: 止めたときの発見は、止めた 1 回につき 1 つ。`kantoku auto-fix --release` で外して、また止まったら、新しい発見を置く

## ステップ

### Step 1: 回ごとの記録を残す
- [auto] s1-c1: リポジトリのルートで daemon-auto-fix の s1-c1 の準備 A をし、`$T/s/auto-fix.json` の `runs_per_day` を `2` にして、`kantoku fix --enqueue session-start` のあと、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 60 秒）待ち、デーモンを止める（daemon-auto-fix の s2-c2 と同じく、`session-handoff` と `session-start` が 1 回ずつ「merge しない」になる） → `.kantoku/auto-fix/runs/` の `.json` のファイルがちょうど 2 つあり、名前の片方に `session-handoff`、もう片方に `session-start` がある。どちらも `jq` で読めて、`.scenario` が名前のシナリオと同じ、`.outcome` が `merge_blocked`、`.head` が `git rev-parse HEAD` と同じ、`.fix.merge` が空でなく、`.kantoku.commit` が空でなく、`.tools.daihon.commit` が `daihon build-info --json | jq -r .commit` と同じ。`.kantoku/auto-fix/fix.json` があり、中身に `session-start` がある
  - covers: r1, r2
  - title: デーモンが回した 1 本ごとの記録が、上書きされずに残る

### Step 2: 止めたときに、各回の記録の場所をまとめたカードを置く
- [auto] s2-c1: リポジトリのルートで daemon-auto-fix の s1-c1 の準備 A をし、`$T/s/auto-fix.json` の `runs_per_day` を `10` にして、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.auto_fix.repos[0].scenarios` の `session-handoff` の `stopped` が `true` になるまで（最大 80 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める。`N=$(jq '.auto_fix.repos[0].scenarios[] | select(.scenario == "session-handoff") | .failures' "$T/st.json")` を控える（stuck-same-reason のあとなら 2、前なら 3） → `jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json` がちょうど 1 行で、その発見の `.from` が `watcher`。`.kantoku_auto_fix_stopped.scenario` が `session-handoff` で、`.kantoku_auto_fix_stopped.runs` の数が `N`、その場所のファイルがどれもある。発見の `.detail` の中の、`.kantoku/auto-fix/runs/` で始まり `.json` で終わる場所（空白・句読点・括弧で区切って取り出す）が `N` 個以上あってどれもファイルがあり、`.kantoku/tasks/` で始まり `.md` で終わる場所と、`.kantoku/tasks/` で始まり `attempt1.log` で終わる場所が 1 つ以上ずつあって、そのファイルがある。`.detail` に、`kantoku build-info --json | jq -r .commit` の先頭 7 文字と、`daihon` と、`daihon build-info --json | jq -r .commit` の先頭 7 文字と、`sakka consult --finding` がある。`.detail` に `$T` の実体の場所の文字列が無い。`.kantoku/notifications.jsonl` の `data.reason` が `scenario_stopped` の行の `data.finding` が、その発見の id と同じ
  - covers: r3, r4, r5, r6
  - title: 行を止めると、各回の記録の場所と道具の commit をまとめた詰まりのカードが置かれる
- [auto] s2-c2: リポジトリのルートで、s2-c1 と同じ準備と流れで `session-handoff` が止まるまで待ったあと、`kantoku daemon stop`・`kantoku auto-fix --release session-handoff`・`kantoku daemon start` を実行し、`session-handoff` の `stopped` がまた `true` になるまで（最大 80 秒）待って、デーモンを止める → `kind` が `stuck` で `scenario` が `session-handoff` の発見がちょうど 2 つあり、id が違う。あとの発見の `.kantoku_auto_fix_stopped.runs` には、前の発見の `.kantoku_auto_fix_stopped.runs` にある場所が 1 つも無い。`data.reason` が `scenario_stopped` の行が 2 つあり、`data.finding` がそれぞれの発見の id
  - covers: r5, r7
  - title: 外してまた止まると、その回の分だけの新しいカードが置かれる

### Step 3: 置かれなかった下書きも並ぶ
- [auto] s3-c1: リポジトリのルートで fix-unplaced-not-failed の s2-c1 と同じ準備をし、`$T/s/auto-fix.json` を `{"runs_per_day":10,"run_time":"2m","poll":"1s","count_unplaced":true}` にして、fix-unplaced-not-failed の s2-c1 と同じ `kantoku auto-fix --enable` と `FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/strong/fake-strong.sh" kantoku daemon start` を実行する。`.auto_fix.repos[0].scenarios` の `session-start` の `stopped` が `true` になるまで（最大 300 秒）待ち、デーモンを止める → `kind` が `stuck` で `scenario` が `session-start` で、`kantoku_auto_fix_stopped` のある発見がちょうど 1 つあり、その `.detail` の中に `.kantoku/verify/unplaced/` で始まり `.sh` で終わる場所が 1 つ以上あって、そのファイルがある。`.detail` に `someone` が無い
  - covers: r4, r6
  - title: 置かれなかった下書きのある回は、その下書きの場所もカードに並ぶ

## メモ
- 2026-12-10: とりまとめ役の依頼で詳細を書いた。オーナーの言葉は概要に写した。本物のプロジェクトの名前と中身は書いていない。
- **いまの道具で、もう足りている所**（Sakka が Kantoku の `dev` のソースを読んで確かめた。`crates/kantoku-core/src/auto_fix.rs`・`agent_runs/fix.rs`）:
  - 修正ループのタスクとやりとりの記録は、回ごとに日時つきの名前で `.kantoku/tasks/` に残っている（`write_task`・`save_transcript`）。
  - 置かれなかった下書きは `.kantoku/verify/unplaced/` に残り、判定の `unverified` に場所と当たった行が出る（script-reject-keep-draft・fix-unplaced-not-failed）。置かれなかっただけの回は、もう詰まりの発見が置かれる。
  - 開発役の CLI がエラーとして出した文は、やりとりの記録に残る（worker-error-text）。
- **残っている所**（この行の要件）:
  - デーモンが回した 1 本の判定（`kantoku fix --json` の出力）は `.kantoku/auto-fix/fix.json` に毎回上書きされ、前の回の分が残らない → r1。
  - その回に使った道具の commit は、判定の `tools` にはあるが、上書きで消える。しかも判定の `tools` が比べるのは修正ループのリポジトリの中にソースがある道具だけなので、ほかのプロジェクトでは道具の commit が出ないことがある。`kantoku` 自身の commit は、どこにも残らない → r1 の `kantoku`・`tools`（判定とは別に、`PATH` の道具に `build-info --json` で聞いて残す）。
  - デーモンがシナリオを止めたときは `scenario_stopped` の知らせだけで、詰まりの発見が置かれない（デーモンの中の修正ループは詰まりの発見を出さない決まり〔`KANTOKU_AUTO_FIX_RUN`〕なので、ページにも様子を見るにもカードが出ない） → r3。
  - 作業中のフォルダの HEAD を回ごとに残すのは、新しい例 4（日付が変わっただけで落ち始めた）を見分けるため。コードが変わっていないのに落ち始めたことが、回の記録の `head` と時刻で分かる。
- **カードの置き方**（r3・r7。Sakka の判断）: 一度置いた発見は書き換えない決まりなので、止めた時点で置く。調べ役の見立ては、daemon-investigate で、調べ終えてから同じ発見に入れて置く（この行の時点では、調べずに置く）。同じシナリオで、仕分けていない「止まっている」の発見が見張りから置かれていても、この発見は別に置く（材料が違うため。stuck-once-until-triaged の抑えは、見張りの発見だけの話）。
- **前からある知らせとの関係**: `scenario_stopped` の知らせに `data.finding` が足されるだけで、ほかの中身は変えない。stuck-same-reason より先に作っても後に作っても通るよう、s2-c1 は止まったときの `failures` を読んで数を合わせる。
- 回の記録の名前と中身のキー（`scenario`・`started_at`・`outcome`・`head`・`fix`・`kantoku`・`tools`）、発見のキー `kantoku_auto_fix_stopped`、100 個は Sakka の案（チェックがキーと値で見るので決めた）。
- s3-c1 は、置かれなかった回を数える設定（`count_unplaced`）で、置かれなかった回を止まるまで数えさせる。偽の強いモデルの本文は fix-unplaced-not-failed の s1-c1 のまま。書き直しの上限まで書き直させるので 1 回が長めになり、待ちを 300 秒にした。
- 直す前の道具では、s1-c1 は `.kantoku/auto-fix/runs/` が無いので落ちる。s2-c1・s2-c2・s3-c1 は止めたときの発見が無いので落ちる。
- チェックの書き方は daemon-auto-fix のメモのとおり（状態のフォルダとデータベースを一時フォルダに向ける、launchd を使わない、スクリプトの終わりに `kantoku daemon stop` を打つ、本物のモデルを呼ばない）。`daihon` と `kantoku` は `.tools/bin` のもの（準備 A の `PATH`）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の、デーモンの記録と発見）。先行調査は作らない。

## 変更の要約
- 2026-12-10: 回ごとの記録を残し、行を止めたら記録の場所をまとめたカードを置く確かめを書いた
