---
id: daemon-investigate
---

## 概要
12/9 の見本の件では、デーモンが同じ理由で 3 回回してから行を止め、原因はそのあと人がソースを読んで見つけた。1 回めのあとに調べ役の見立てが出ていれば、2 回めと 3 回めの時間と使用量は使わずに済み、オーナーは詰まりのカードを読むだけで、だれに何を頼めばよいかが分かったはず。
オーナーの言葉（12/9。要点）「デーモンが行を止めたときに原因を調べ、結果を詰まりのカードに付ける。」オーナーの答え（12/10）「質問 8 つは、全部お勧めのとおりでかまいません。」（いつ呼ぶか: 行を止めたときと、入れられずに終わった 1 回め。同じ理由で 2 回めで止める。上限は 1 回の調べにつき 1 呼び出し・10 分まで・プロジェクトごとに 1 日 6 回まで。カードには伏せ字の見立てと原因の印）
この行では、デーモンが、行を止めたときと入れられずに終わった 1 回めに、手で呼ぶ口（investigate-command）と同じ調べ役を回し、見立てを知らせと詰まりのカードに付ける。呼ぶのは、オーナーが調べ役の設定を置いた機械だけ。

## 要件
- r1: デーモンが調べ役を呼ぶのは、デーモンの状態のフォルダに `investigate.json`（investigate-command の r8）があるときだけ。無ければ、環境に `KANTOKU_INVESTIGATOR` があっても呼ばず、今までどおりに動く
- r2: 呼ぶ時点は `investigate.json` の `on`（並び）で選ぶ。`stop`（シナリオを止めたとき。入れられずに終わった回が 3 回になったとき、stuck-same-reason の同じ理由で 2 回めのとき、置かれなかったので詰まりの発見を置いたとき〔fix-unplaced-not-failed〕）と `first_failure`（入れられずに終わった回が、数えが 0 に戻ってから 1 回めのとき）。キーが無ければ両方。空の並びなら呼ばない。判断待ち・`merge してよい` で入れた回・デーモン全体を止める理由（`worker_failed`・`agent_limit`・`tool_stale`）・途中で止めた回では呼ばない
- r3: 調べ役の決め方・材料・頼みの文・答えの型・書き換えの守り・時間の上限・1 日の上限・全文の置き場は、investigate-command と同じ（デーモンが呼んだ分も、手で呼んだ分と合わせて 1 日の上限に数える）。デーモンが呼ぶときの調べ役は、デーモンの環境の `KANTOKU_INVESTIGATOR`、設定の `investigator`、既定（Claude Code）の順に決める。既定の Claude Code の呼び方と設定での差し替え（`claude_command`・`claude_args`）、答えの読み方と断られた操作の数も、investigate-command の r13・r14 と同じ部品を使う
- r4: `first_failure` のときは、その回の知らせ（`merge_blocked` か `run_time`）を、調べ終えてから書く。本文に `調べ役:` で始まる節があり、仕分け（道具の側・台本の側・製品の側・環境）と細かい種類・見立て・直す先・頼む文の案・全文の場所が入る。`data.investigation` に `status`・`cause`・`kind`・`file` が入る
- r5: `stop` のときは、詰まりの発見（stuck-materials の止めたときの発見、または置かれなかったときの発見）を、調べ終えてから置く。詳しい説明に r4 と同じ節が入り、発見の `suggestion` が頼む文の案になる。発見に定義していないキー `kantoku_investigation` があり、`status`・`cause`・`kind`・`file` を持つ
- r6: 同じ理由で 2 回めで止めたとき、1 回めの調べ（`first_failure`）が `ok` で終わっていれば、調べ役を呼び直さず、1 回めの調べの結果をそのまま発見に入れる（`kantoku_investigation.file` は 1 回めの全文の場所）
- r7: 調べが `ok` で終わらなかったとき（型に合わない・ファイルを変えた・時間の上限・呼べなかった・1 日の上限）は、調べの結果なしで、今までどおりに知らせを書き、発見を置く。そのとき本文と詳しい説明に `調べ役: 結果なし（<理由>）` の 1 行が入り、`data.investigation.status`（と `kantoku_investigation.status`）に `malformed`・`discarded`・`timeout`・`failed`・`limit` のどれかが入る。調べが終わらなかったことで、デーモン全体を止めたり、入れられずに終わった回の数を変えたりしない
- r8: 知らせと発見に入れる見立てなどは、Kantoku の伏せ字（ホームは `~`、一時フォルダは `$TMPDIR`、リポジトリのルートは `.`）に置き換える。全文は `.kantoku/investigations/` に伏せ字にせずに残る
- r9: 調べているあいだは、次の修正ループを始めない。調べにかかった時間は、1 本の時間の上限（`run_time`）に数えない。`kantoku daemon stop` は、調べている調べ役も止め（子のプロセスを残さない）、その回の知らせと発見は調べの結果なしで書く
- r10: Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、`investigate.json` を置いた機械だけでデーモンが調べ役を回すこと、`on` の `stop`・`first_failure`、結果が知らせと詰まりのカードに付くことが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 1 回めと、止めたときに調べる
- [auto] s1-c1: リポジトリのルートで daemon-auto-fix の s1-c1 の準備 A をし、`$T/s/auto-fix.json` の `runs_per_day` を `2` にする。`$T/s/investigate.json` を `{"timeout":"30s"}` にし、investigate-command の s1-c1 と同じ偽の調べ役 `$T/inv.sh` を作る（ただし `ok` の JSON の `cause` を `product`、`kind` を `test-bed-default` にする）。`kantoku fix --enqueue session-start` のあと、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `KANTOKU_INVESTIGATOR="cmd:sh $T/inv.sh" kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 90 秒）待ち、デーモンを止める（`session-handoff` と `session-start` が 1 回ずつ「merge しない」になる） → `$T/inv.calls` はちょうど 2 行。`.kantoku/notifications.jsonl` の `data.reason` が `merge_blocked` の 2 行は、どちらも `data.investigation.status` が `ok`、`data.investigation.cause` が `product`、`data.investigation.kind` が `test-bed-default` で、`data.investigation.file` の場所のファイルがあり、本文に `調べ役:`・`製品の側`・`INV-DIAG-3e1`・`REQ-7a2`・`~/inv-x-9` があって、`<$HOME の値>/inv-x-9` の文字列が無い。2 つめの頼みの文 `$T/inv.prompt.2` に、`.kantoku/auto-fix/runs/` で始まり `session-handoff` を含む場所がある（ほかのシナリオの回の記録も材料に入る）。`.kantoku/investigations/` のファイルはちょうど 2 つ
  - covers: r1, r2, r3, r4, r8
  - title: 入れられずに終わった 1 回めに調べ役が回り、見立てが知らせに付く
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ準備をする（`runs_per_day` は `10`、`kantoku fix --enqueue session-start` はしない）。s1-c1 と同じ `kantoku auto-fix --enable` と `kantoku daemon start` を実行し、`.auto_fix.repos[0].scenarios` の `session-handoff` の `stopped` が `true` になるまで（最大 90 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める（同じ理由で 2 回めに止まる） → `st.json` で `session-handoff` の `failures` が `2`。`$T/inv.calls` はちょうど 1 行（止めたときは呼び直していない）。`kind` が `stuck` で `scenario` が `session-handoff` の発見がちょうど 1 つあり、`.kantoku_investigation.status` が `ok`、`.kantoku_investigation.cause` が `product`、`.kantoku_investigation.file` が 1 つめの `merge_blocked` の行の `data.investigation.file` と同じ。発見の `.detail` に `調べ役:`・`製品の側`・`INV-DIAG-3e1`・`~/inv-x-9` があり、`.suggestion` に `REQ-7a2` がある
  - covers: r2, r5, r6, r8
  - title: 同じ理由で止めたときは、1 回めの見立てが詰まりのカードに付く
- [auto] s1-c3: リポジトリのルートで fix-unplaced-not-failed の s2-c1 と同じ準備をし、`$T/s/investigate.json` を `{"timeout":"30s"}` にして、investigate-command の s1-c1 と同じ偽の調べ役 `$T/inv.sh` を作る。fix-unplaced-not-failed の s2-c1 と同じ `kantoku auto-fix --enable` のあと、`FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/strong/fake-strong.sh" KANTOKU_INVESTIGATOR="cmd:sh $T/inv.sh" kantoku daemon start` を実行し、`.kantoku/notifications.jsonl` に `data.reason` が `script_unplaced` の行ができるまで（最大 120 秒）待って、デーモンを止める → `kind` が `stuck` で `scenario` が `session-start` の発見がちょうど 1 つあり、`.kantoku_investigation.cause` が `tool`、`.kantoku_investigation.kind` が `lint-overmatch`、`.detail` に `道具の側` と `再実行用スクリプトが置かれなかった` がある。`$T/inv.calls` はちょうど 1 行で、`$T/inv.prompt.1` に `.kantoku/verify/unplaced/` で始まる場所がある
  - covers: r2, r5
  - title: 置かれなかったので詰まりの発見を置くときも、調べ役の見立てが付く

### Step 2: 調べが終わらないとき・呼ばないとき
- [auto] s2-c1: リポジトリのルートで s1-c1 と同じ準備をし（`runs_per_day` は `1`、`kantoku fix --enqueue session-start` はしない）、`FAKE_INV=noreq` を付けて s1-c1 と同じ `kantoku auto-fix --enable` と `kantoku daemon start` を実行する。`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 60 秒）待ち、`kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `data.reason` が `merge_blocked` の行がちょうど 1 つあり、本文に `調べ役: 結果なし` があって、`data.investigation.status` が `malformed`。`st.json` の `.auto_fix.stopped` が `null` で、`session-handoff` の `failures` が `1`
  - covers: r7
  - title: 調べ役の答えが型に合わなくても、知らせは今までどおり書かれ、デーモンは止まらない
- [auto] s2-c2: リポジトリのルートで s2-c1 と同じ準備をし、`$T/s/investigate.json` を `{"timeout":"3s"}` にして、`FAKE_INV=slow` を付けて s2-c1 と同じ `kantoku auto-fix --enable` と `kantoku daemon start` を実行する。`data.reason` が `merge_blocked` の行ができるまで（最大 60 秒）待ち、`sleep 1` のあと `kill -0 "$(cat "$T/inv.pid")"; echo "alive=$?"` を実行して、デーモンを止める → その行の `data.investigation.status` が `timeout` で、本文に `調べ役: 結果なし` がある。`alive=` のあとが 0 でない
  - covers: r7, r9
  - title: 調べ役が時間の上限を過ぎたら止め、知らせは結果なしで書かれる
- [auto] s2-c3: リポジトリのルートで s2-c1 と同じ準備をし、`rm "$T/s/investigate.json"` のあと s2-c1 と同じ（`FAKE_INV` は付けない）`kantoku auto-fix --enable` と `kantoku daemon start` を実行して、`daily_limit` になるまで（最大 60 秒）待ち、デーモンを止める。続けて同じ準備を新しい `$T` でし、`$T/s/investigate.json` を `{"timeout":"30s","on":[]}` にして同じことをする → どちらも `$T/inv.calls` が無い。どちらも `data.reason` が `merge_blocked` の行がちょうど 1 つあり、`調べ役` も `data.investigation` も無い
  - covers: r1, r2
  - title: 調べ役の設定が無い機械や、呼ぶ時点を空にした機械では、調べ役を呼ばない
- [auto] s2-c4: リポジトリのルートで s1-c2 と同じ準備をし、`$T/s/auto-fix.json` に `"same_reason_stop":false` を、`$T/s/investigate.json` に `"per_day":1` を足して、s1-c2 と同じ `kantoku auto-fix --enable` と `kantoku daemon start` を実行する。`session-handoff` の `stopped` が `true` になるまで（最大 120 秒）待って、デーモンを止める（3 回めで止まる。1 回めで 1 日の上限を使い切る） → `$T/inv.calls` はちょうど 1 行。`kind` が `stuck` で `scenario` が `session-handoff` の発見がちょうど 1 つあり、`.kantoku_investigation.status` が `limit`、`.detail` に `調べ役: 結果なし` と `1 日の上限` がある
  - covers: r3, r7
  - title: 1 日の上限を使い切ったあとに止めたときは、調べずにカードを置き、そのことを書く

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）に `investigate.json`・`first_failure`・`stop` がある。日本語の節に `調べ役` がある。英語の節に `investigat`（大文字小文字は問わない）で始まる語がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r10
  - title: README に、デーモンが調べ役を回す条件と時点が書いてある

## メモ
- 2026-12-10: とりまとめ役の依頼で詳細を書いた。オーナーの言葉と答えは概要に写した（本人の言葉と答え。質問 1・2・3・6 の中身は、前の回に Sakka が出したお勧めのとおり）。
- **作る前に**: 先行調査 investigator-readonly を、とりまとめ役が `kantoku spike run` で回す（この行の after）。investigate-command が dev に入ってから作る（この行は、その口と同じ調べ役の部品を使う）。
- **呼ぶのは設定を置いた機械だけ**（r1。Sakka の判断）: 調べ役は本物のモデルを呼ぶので、上限の設定 `auto-fix.json` と同じく、オーナーが `investigate.json` を置いて初めて動く形にした。前からあるデーモンのチェックは、どれも一時フォルダの状態のフォルダで動き、このファイルを置かないので、振る舞いが変わらない（強いモデルの偽物を使うチェックでも、本物の Claude Code は呼ばれない）。
- **置かれなかったときも `stop` に入れた**（r2。Sakka の判断）: 置かれなかったときは、仕分けるまでそのシナリオを選ばないので、行を止めたのと同じ扱いになる。12/9 の見本の件は、まさにこの形（絶対パスの検査の当たりすぎ）だった。
- **1 回めの調べの使い回し**（r6）: 前の回のお勧めのとおり、同じ理由で 2 回めのときは材料がほとんど同じなので呼び直さない。3 回めまで数える設定（`same_reason_stop` が `false`）で、理由が変わって止まったときは、止めたときにもう一度呼ぶ。
- **一度置いた発見は書き換えない**ので、調べ終えてから知らせを書き、発見を置く（r4・r5）。調べている時間は `run_time` の外。デーモンは 1 本ずつしか回さないので、調べているあいだは次を始めない（r9）。
- 知らせの `data.investigation`、発見の `kantoku_investigation`、設定の `on`・`stop`・`first_failure`、状態の名前 `limit` は Sakka の案（チェックがキーと値で見るので決めた）。Daihon のページは、発見の説明と案をそのまま出すので、変えなくてよい見込み（原因の印をページで目立たせるかは、使ってみてから）。
- **質問 2 の「調べ役の見立てで 3 回を待たずに止めるか」**: オーナーの答えは「同じ理由で 2 回めで止める」（stuck-same-reason）。調べ役の見立て（たとえば `outlook`）で止めることは、この行に入れていない。
- 偽の調べ役は investigate-command の s1-c1 と同じもの。s1-c1 の見本の写しでは `session-handoff` は既定の試験台で落ちるので、偽物の仕分けは `product` にした（中身の正しさは見ていない。見ているのは、答えが知らせとカードに運ばれること）。
- 直す前の道具では、調べ役を呼ばないので、s1-c1・s1-c2・s1-c3・s2-c1・s2-c2・s2-c4 は落ちる。s2-c3 は呼ばないことの確かめで、直す前の道具でも通る（直した証拠にはならない）。s3-c1 は README に書かれていないので落ちる。
- チェックの書き方は daemon-auto-fix のメモのとおり（状態のフォルダとデータベースを一時フォルダに向ける、launchd を使わない、スクリプトの終わりに `kantoku daemon stop` を打つ）。偽の開発役・偽の強いモデル・偽の調べ役で確かめ、本物のモデルは呼ばない。
- リスクフラグ `third-party-app` と先行調査 investigator-readonly は一覧のとおり。
- **2026-12-10（あと）: 先行調査 investigator-readonly の結果を入れた**（とりまとめ役の依頼。条件つき可、p1〜p6 は全部満たした。条件の全文と、それを要件にした所は investigate-command のメモ）。デーモンが呼ぶ調べ役も、手で呼ぶ口と同じ呼び方の部品を使う形にした（r3）。呼ぶ前と後の中身の比べと伏せ字は、条件のとおり可でも入れる（investigate-command の r6、この行の r8）。チェックは変えていない（どのチェックも偽の調べ役を `KANTOKU_INVESTIGATOR` で渡すか、`investigate.json` を置かないので、本物の claude は呼ばれない）。条件つき可のカードを選ぶのはオーナー。
  - **新しい先行調査 investigator-user-memory を after に足した**（Sakka の判断）: 条件の「ユーザーの CLAUDE.md があるときの扱いは、作るときに確かめる」のため。この行の見立ては伏せ字にして詰まりの発見に入り、発見は台本の `state/` に commit されて公開される。伏せ字はパスしか置き換えないので、ユーザーの CLAUDE.md の中身が見立てに混ざると、そのまま公開されうる。だから、デーモンから呼ぶこの行だけをその結果で縛った（手で呼ぶ口は縛らない）。確かめは試し用の場所に作った偽物だけで行い、本物の `~/.claude/` は読まず、在るか無いかも見ない（とりまとめ役の決まり、12/10）。期限 2026-12-17 は Sakka の仮決め（1 週間後）。不可のときの案（見立てと根拠の文を発見に入れない、など）は先行調査に書いた。
- **前の回の質問への答え**（2026-12-10。とりまとめ役の**仮の答え**。代理の答え。オーナーの決まり「お勧めで仮に進めてよい」による。オーナーがあとで覆すことがある）: 質問 3「置かれなかったので詰まりの発見を置くときも、行を止めたときとして調べ役を回す」はお勧めのとおり。r2 と s1-c3 は前の回の案のまま変えていない。

## 変更の要約
- 2026-12-10: デーモンが 1 回めと止めたときに調べ役を回し、見立てを知らせとカードに付ける確かめを書いた
- 2026-12-10: 手で呼ぶ口と同じ呼び方の部品を使うことを足し、CLAUDE.md の扱いの先行調査を待つようにした
