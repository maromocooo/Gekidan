---
id: stuck-same-reason
---

## 概要
デーモンだけで回すプロジェクトで、ある行が 3 回とも同じ理由で入れられずに終わり、デーモンはその行を止めた（12/9 の見本の件）。1 回めと 2 回めで理由がまったく同じなら、3 回めも同じになる見込みが高く、使った時間と使用量はほとんど無駄になる。いまの知らせは、前の回と理由が同じかどうかを言わないので、知らせを読んだ人も、同じことのくり返しだと気づきにくい。
オーナーの答え（12/10）「質問 8 つは、全部お勧めのとおりでかまいません。」（質問 2 のお勧め: 同じ理由で 2 回めなら、3 回を待たずにその行を止める）
この行では、デーモンが入れられずに終わった回の理由を前の回と比べ、同じなら知らせに「同じ理由で 2 回め」と出して、その行を止める。止めずに今までどおり 3 回まで数える形にも、設定で戻せる。

## 要件
- r1: デーモンが数える「入れられずに終わった回」（`merge_blocked`・`run_time`）のたびに、デーモンはその回の理由を、同じシナリオの前に数えた回の理由と比べる。理由は、`merge_blocked` なら、終わりの台本の状態で担当のシナリオの通っていない自動のチェック（知らせの `data.unpassed`）の集まり、`run_time` なら時間の上限で終わったことそのもの。結果の種類と、通っていないチェックの集まりが同じとき（並びは問わない）に「同じ理由」とする。数えない回（`script_unplaced`・途中で止めた回・デーモン全体を止める理由・`merge してよい` で入れた回）は比べず、前の回の理由の控えも変えない
- r2: 同じ理由のとき、その回の知らせ（`kind` が `auto_fix`）の本文に `同じ理由で <n> 回め`（`<n>` は同じ理由が続いた回の数。2 から）と、前の回の時刻が入る。`data.same_reason` が `true`、`data.previous_at` に前の回の時刻（RFC 3339）が入る。理由が違うとき、または前に数えた回が無いときは、本文に `同じ理由` を書かず、`data.same_reason` は無いか `false`
- r3: 上限の設定ファイル `auto-fix.json` に `same_reason_stop`（真偽値）を書ける。無ければ `true`。`true` のとき、同じ理由で 2 回めになったら、3 回を待たずにその場でそのシナリオを止める（`stopped` を `true` にし、もう選ばない）。そのときの `scenario_stopped` の知らせの本文に `同じ理由で 2 回め` が入り、`data.same_reason` が `true`。`false` なら止めずに今までどおり 3 回まで数え、知らせの本文の言い分け（r2）だけを行う。書き換えたら、デーモンを起こし直さなくても次に見るときから効く
- r4: 前の回の理由の控えは、入れられずに終わった回の数と同じときに消える（そのシナリオの詳細のチェックの定義が変わったとき、`kantoku auto-fix --release <シナリオ>` を打ったとき）。消えたあとの最初の回は、同じ理由と言わない。控えはデーモンを起こし直しても残る
- r5: Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、同じ理由で 2 回めならその場で止めることと、`same_reason_stop` で今までどおり 3 回まで数える形に戻せることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 同じ理由で 2 回めなら止まる
- [auto] s1-c1: リポジトリのルートで daemon-auto-fix の s1-c1 の準備 A をし、`$T/s/auto-fix.json` の `runs_per_day` を `10` にして、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`kantoku daemon status --json` を 1 秒おきに最大 60 秒見て、`.auto_fix.repos[0].scenarios` の `session-handoff` の `stopped` が `true` になるまで待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st1.json"` を実行する。続けて `kantoku daemon stop` のあと `kantoku auto-fix --release session-handoff` を実行し、`kantoku daemon start` を実行して、`.kantoku/notifications.jsonl` の `data.reason` が `merge_blocked` の行が 3 つになるまで（最大 40 秒）待ち、デーモンを止める（見本の `session-handoff` は既定の試験台では毎回同じチェックが通らない） → `st1.json` で `session-handoff` の `failures` が `2`、`stopped` が `true`。止まるまでの `data.reason` が `merge_blocked` の行は 2 つで、1 つめの行に `同じ理由` が無く、`data.same_reason` が `true` ではない。2 つめの行に `同じ理由で 2 回め` があり、`data.same_reason` が `true` で、`data.previous_at` が時差つきの RFC 3339 の時刻（1 つめの回の時刻）。`data.reason` が `scenario_stopped` の行がちょうど 1 つあり、その行に `同じ理由で 2 回め` と `session-handoff` があって、`data.same_reason` が `true`。止まったあと起こし直すまで `$T/calls` は 2 行。`--release` のあとの 3 つめの `merge_blocked` の行には `同じ理由` が無い
  - covers: r1, r2, r3, r4
  - title: 同じ理由で 2 回めになると、知らせにそう出て、その行が止まる

### Step 2: 設定で今までどおりに戻す・理由が違えば言わない
- [auto] s2-c1: リポジトリのルートで、s1-c1 と同じ準備をし、`$T/s/auto-fix.json` に `"same_reason_stop":false` を足して、s1-c1 と同じ `kantoku auto-fix --enable` と `kantoku daemon start` を実行する。`session-handoff` の `stopped` が `true` になるまで（最大 80 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` で `session-handoff` の `failures` が `3`、`stopped` が `true`。`data.reason` が `merge_blocked` の行が 3 つあり、1 つめに `同じ理由` が無く、2 つめに `同じ理由で 2 回め`、3 つめに `同じ理由で 3 回め` がある。`data.reason` が `scenario_stopped` の行はちょうど 1 つ
  - covers: r2, r3
  - title: 設定で止めないようにすると、3 回まで数え、知らせの言い分けだけが残る
- [auto] s2-c2: リポジトリのルートで daemon-auto-fix の s1-c1 の準備 A をし、`$T/s/auto-fix.json` を `{"runs_per_day":10,"run_time":"30s","poll":"1s"}` にする。偽の開発役 `$T/alt.sh`（`$T/calls` に 1 行足し、足したあと `$T/calls` が 2 行なら何も変えずに `KANTOKU_SUMMARY: 何も変えていない` を出し、それ以外（1 行、または 3 行以上）なら `sleep 60` をする）を作り、`kantoku auto-fix --enable --worker "cmd:sh $T/alt.sh" --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.kantoku/notifications.jsonl` に `data.reason` が `merge_blocked` の行ができるまで（最大 120 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` と `cp .kantoku/notifications.jsonl "$T/n.jsonl"` を実行して、デーモンを止める（1 回めは時間の上限、2 回めは「merge しない」で、理由が違う。3 回めは時間の上限まで待つので、状態を見る時点ではまだ終わっていない） → `$T/n.jsonl` に `data.reason` が `run_time` の行がちょうど 1 つと `merge_blocked` の行がちょうど 1 つあり（`run_time` の行が先）、どちらにも `同じ理由` が無く、`data.same_reason` が `true` の行が無い。`$T/n.jsonl` に `data.reason` が `scenario_stopped` の行が無い。`st.json` で `session-handoff` の `failures` が `2`、`stopped` が `false`
  - covers: r1, r2
  - title: 理由が違う 2 回では、同じ理由と言わず、止まらない

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）に `same_reason_stop` がある。日本語の節に `同じ理由` がある。英語の節に `same reason`（大文字小文字は問わない）がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r5
  - title: README に、同じ理由で止まることと戻し方が書いてある

## メモ
- 2026-12-10: とりまとめ役の依頼で詳細を書いた。オーナーの答えは概要に写した（本人の答え。質問 2 は「お勧めのとおり」）。
- **「同じ理由」の見分け方**（r1。Sakka の判断）: 判定の文や落ちた理由の文は、時刻や一時フォルダの名前が入って毎回少しずつ違うので比べない。デーモンがもう持っている、通っていない自動のチェックの集まり（`data.unpassed`。daemon-merge-all-auto）と、結果の種類（`merge_blocked`・`run_time`）だけで比べる。開発役が一部を直して、通っていないチェックが減った・入れ替わったなら、理由が違うとみなして続ける。落ちた理由の文まで同じかを見たくなったら、別の行にする。
- **止める**（r3）: 質問 2 のお勧めのとおり、同じ理由で 2 回めならその場で止める。覆しやすいよう `same_reason_stop` で今までどおり 3 回まで数える形に戻せる（既定は止める）。止めたときに調べ役を回すか、1 回めの調べを使い回すかは daemon-investigate。止めたときに詰まりのカード（発見）を置くのは stuck-materials。
- **前からあるチェックとのぶつかり**: 既定で 2 回めに止まるので、同じシナリオを同じ理由で 3 回（または 2 回めのあとも）数えることを見ていた前からある 2 つのチェック（daemon-auto-fix の s3-c1、daemon-auto-merge の s1-c2）に、設定 `"same_reason_stop":false` を足した（期待は変えていない。古い道具はこのキーを読まないので、直す前の道具でも通る）。この 2 つは定義が変わるので検証待ちに戻る。daemon-auto-fix の r9 にも、同じ理由で 2 回めのときはこの行で止まることを書き足した。ほかの、デーモンを動かすチェック（1 日の本数が 1 本のもの、知らせの 1 行めまでしか待たないもの、デーモン全体を止めるもの）は、同じシナリオを 2 回数えないので変えていない。fix-unplaced-not-failed の s3-c1・s3-c2 は最初の知らせから 3 秒で止めるので、2 回めが終わる見込みは低い（もし 2 回めまで回って止まると、stuck-materials のカードが置かれて「発見は無い」が落ちる。そのときは台本の側の食い違いとして直す）。
- **前の回の質問への答え**（2026-12-10。とりまとめ役の**仮の答え**。代理の答え。オーナーの決まり「お勧めで仮に進めてよい」による。オーナーがあとで覆すことがある）: 質問 1「同じ理由は、結果の種類と、通っていないチェックの集まりが同じかどうかで見る」はお勧めのとおり。r1 は前の回の案のまま変えていない。
- 知らせの `data.same_reason`・`data.previous_at`、設定の名前 `same_reason_stop` は Sakka の案（チェックがキーと値で見るので決めた）。
- s2-c2 は、理由が違うと言わないことの確かめで、直す前の道具でも通る（直した証拠にはならない。証拠は s1-c1・s2-c1）。`run_time` を 30 秒にしたのは、何も変えない開発役の回が上限の中で終わるため（見本の写しの修正ループは数秒〜十数秒の見込み）。
- 2026-12-10: s2-c2 を直した（発見 `f-20261210-stuck-same-reason-stuck-1`。開発役の報告どおり台本の側の揺れ）。前の形では偽の開発役が 2 回め以降ずっと何も変えずに約 2 秒で終わるので、`merge_blocked` の行から `sleep 3` のあいだに 3 回めが同じ理由で終わり、`failures` が 3・止まる、になって、製品を直しても期待と合わなかった。3 回めを時間の上限まで待たせ（状態を見る時点では終わっていない）、知らせは状態を見たときの写しで数える形にした。狙い（理由が違う 2 回では同じ理由と言わず、止まらない）は変えていない。s1-c1・s2-c1 は止まるのを待ってから見るので揺れない。s3-c1 は README だけ。同じ形の揺れがあった fix-unplaced-not-failed の s3-c1・s3-c2 には `"same_reason_stop":false` を足した。
- 直す前の道具では、s1-c1 は 2 回めでは止まらず `同じ理由で 2 回め` も出ないので落ちる。s2-c1 は `同じ理由で 2 回め` が出ないので落ちる。s3-c1 は README に書かれていないので落ちる。
- チェックの書き方は daemon-auto-fix のメモのとおり（状態のフォルダとデータベースを一時フォルダに向ける、launchd を使わない、スクリプトの終わりに `kantoku daemon stop` を打つ、本物のモデルを呼ばない）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の、デーモンの数えと知らせ）。先行調査は作らない。

## 変更の要約
- 2026-12-10: 同じ理由で 2 回めなら知らせにそう出して止める確かめを書いた
- 2026-12-10: 理由が違う 2 回の確かめで、3 回めが割り込んで結果が揺れないようにした
