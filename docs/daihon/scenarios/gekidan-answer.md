---
id: gekidan-answer
---

## 概要
gekidan-ask で頼むと、足りない情報は質問として返り、そのシナリオは順番待ちに入らない。いまは答えるのに、問答の id を調べて Sakka の答えのファイルを書き、続きを書かせたあとで、質問が残っていないかを読んで順番待ちに入れる必要がある。
オーナーの言葉（12/6 昼）「答える: 返ってきた質問に答えられる。」
この行では、入口の道具に「答える」を足す。質問の id ごとに答えを渡すと、Sakka が前の問答を踏まえて続きを書き（sakka-answer）、質問が残らず承認待ちのペルソナも無ければ、その問答で足した・変えたシナリオが、頼むときと同じ条件で順番待ちに入る。答えが本人のものか代理のものかは、呼ぶ側が言う。

## 要件
- r1: `gekidan answer <プロジェクトの名前> --id <質問の id> --yes|--no|--text <文> [--by owner|proxy]` で、1 つの質問に答えられる。`--by` を省くと `owner`（本人）。`--session` を省くと、残っている質問にその id を持つ問答（`sakka sessions --json`）を使い、当たる問答が 2 つ以上あれば、理由と問答の id を出して 0 でない終了コードで断る
- r2: `gekidan answer <プロジェクトの名前> <答えのファイル> [--session <問答の id>]` で、sakka-answer の答えのファイル（`answers` の配列）をそのまま渡して、いくつもの質問にまとめて答えられる。`--session` を省いたときは r1 と同じに決める
- r3: 入口は答えを `sakka answer --session <問答の id> --json` に渡し、結果で質問が残らず（`questions` が空）、承認が要るペルソナも無い（`approvals` が空）なら、その問答で足した・変えたシナリオ（前の回の差分を含む。`sakka sessions --json` のその問答の `changes` と、今回の `changes`）を、gekidan-ask の r3 と同じく順番待ちに入れる。設定 `enqueue` が `review` なら入れない（gekidan-ask の r5）
- r4: 返事（人が読む文と `--json`）は gekidan-ask と同じ形（r6・r7）。足した行と変えた行が 1 行ずつ必ず出る。質問が残れば、残った質問と答えるコマンドが出る
- r5: 知らない質問の id、知らない問答、知らないプロジェクト、形の合わない答え（`--yes`・`--no`・`--text` のどれも無い、2 つ以上ある、`--by` が 2 つのどれでもない）は、Sakka のエージェントを起動せず、何も書き換えずに、理由を出して 0 でない終了コードで断る。目印 `DAIHON_AGENT`（空でない値）があるときは、`sakka` も `kantoku` も呼ばずに断る（gekidan-ask の r8 と同じ）。inside-run-mark と answer-by-agent で、断るのは中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときだけになり、目印だけの答えは代理の答えとして目印の値つきで記録される（12/7 のオーナーの答え）
- r6: `sakka answer` が終了コード 75（デーモンが回している）で断ったら、gekidan-ask-hold と同じく答えを預かり、空いたときに書かせて、r3 と同じ条件で順番待ちに入れる
- r7: Gekidan の README（英語と日本語）の入口の節に、`gekidan answer`、`--id`・`--yes`・`--no`・`--text`・`--by`、答えのファイルでまとめて答える形が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 答えると続きが書かれ、質問が残らなければ順番待ちに入る
- [auto] s1-c1: リポジトリのルートで gekidan-ask の s1-c1 の準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をする。gekidan-ask の s2-c1 の代役（`session-rename` の行と詳細を足し、質問 `名前に使える文字を絞りますか？` を 1 つ出す）で `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out1.json"` を実行し、`.questions[0].id` を Q とする。次に、代役を「起動のたびに `$D/calls2` に 1 行足し、`$SAKKA_PROMPT_FILE` を `$D/prompt2.txt` に写し、台本は変えず、質問を出さない」もの `$D/agent2.sh` に替えて、目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --yes --json > "$D/out2.json"; echo "exit=$?"` を実行し（`--session` は付けない）、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `exit=0`。`$D/calls2` は 1 行。`out2.json` の `.ok` が `true`、`.questions` が空の配列、`.enqueued` が `["session-rename"]`（今回の差分は無いが、同じ問答の前の回で足したシナリオ）。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）。`$D/prompt2.txt` に `名前に使える文字を絞りますか？` があり、その答えを書いた行に `代理` が無い
  - covers: r1, r3, r4
  - title: 質問の id で答えると続きが書かれ、前の回で足したシナリオが順番待ちに入る
- [auto] s1-c2: リポジトリのルートで s1-c1 と同じく頼むところまで済ませ（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）、`.session` を S とする。答えのファイル `$D/answers.json` に Q への答え（`answer` が `other`、`text` が `名前は 40 文字までにする`、`by` が `proxy`）を書く。代役を「`$SAKKA_PROMPT_FILE` を `$D/prompt2.txt` に写し、質問 `一覧に古い名前も出しますか？` を 1 つ出す」もの `$D/agent3.sh` に替えて、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent3.sh" "$G" answer app "$D/answers.json" --session S --json > "$D/out2.json"` と、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する。続けて `"$G" status > "$D/st.txt"` を実行する → `out2.json` の `.questions` が 1 個で、問いが `一覧に古い名前も出しますか？`。`.enqueued` が空の配列で、`.not_enqueued` に `scenario` が `session-rename` で `reason` に `質問` がある要素がある。`q.json` に `session-rename` の項目が無い。`$D/prompt2.txt` の `名前は 40 文字までにする` を含む行に `代理` がある。`st.txt` に `一覧に古い名前も出しますか？` がある
  - covers: r2, r3, r4
  - title: 答えのファイルで代理として答えられ、質問が残れば順番待ちに入らない

### Step 2: 断るときと、回しているあいだの答え
- [auto] s2-c1: リポジトリのルートで s1-c1 と同じく頼むところまで済ませ（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）、`git -C "$D/app" rev-parse HEAD` と `"$G" status --json` の `app` の `waiting` を控える。代役を「起動のたびに `$D/calls-bad` に 1 行足す」ものにして、次の 6 つをそれぞれ `echo "exit=$?"` つきで実行する: (a) `"$G" answer app --id q-nope --yes`、(b) `"$G" answer app --id Q`（答えの印が無い）、(c) `"$G" answer app --id Q --yes --no`、(d) `"$G" answer app --id Q --yes --by boss`、(e) `"$G" answer nope --id Q --yes`、(f) `DAIHON_AGENT=caller-x GEKIDAN_INSIDE_RUN=sakka "$G" answer app --id Q --yes`（目印と、中から呼ばれた印の両方を付ける） → 6 回とも `exit=` のあとが 0 でない。(a) の出力に `q-nope`、(e) の出力に `nope`、(f) の出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` がある。`$D/calls-bad` はできていない。`git -C "$D/app" rev-parse HEAD` と、`"$G" status --json` の `app` の `waiting` は控えと同じ
  - covers: r5
  - title: 知らない質問や形の違う答え、目印のある所からの答えは、起動せずに断る
- [auto] s2-c2: リポジトリのルートで s1-c1 と同じく頼むところまで済ませる（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）。gekidan-ask-hold の s1-c1 と同じく、`sleep 60 & P=$!` のプロセスで `$D/app/.kantoku/auto-fix-running.json` を置き、s1-c1 の `$D/agent2.sh` で `GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --yes --json > "$D/out2.json"; echo "exit=$?"` を実行する。`sleep 3` のあと `$D/calls2` が無いことを確かめ、`kill $P` で止めて、`$D/calls2` ができるまで（最大 30 秒）待ち、`"$G" status --json` が `held` を空と出すまで（最大 30 秒）待って、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `exit=0`。`out2.json` の `.held.id` が空でなく、`.held.ends_by` がある。`kill` の前に `$D/calls2` は無く、`kill` のあと 1 行になる。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）
  - covers: r6
  - title: 回しているあいだの答えは預かられ、空いたら書かれて順番待ちに入る

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → どちらにも、`gekidan status` を含む節（`## ` 見出しの範囲）に `gekidan answer`・`--id`・`--yes`・`--text`・`--by`・`proxy`・`answers` がある。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r7
  - title: README に、質問への答え方が書いてある

## メモ
- 2026-12-06（夜。とりまとめ役の依頼で詳細を書いた）。オーナーの言葉は 12/6 昼の依頼「答える: 返ってきた質問に答えられる。」と、13 時すぎの答え（Q16・Q27・Q33）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- 答え方は 2 つにした（Sakka の案）: 1 つの質問に短く答える形（`--id` と `--yes`・`--no`・`--text`）と、sakka-answer の答えのファイルをそのまま渡す形。人は前の形、エージェントは後の形を使う見込み。
- `--by` の既定を `owner`（本人）にした（Sakka の仮決め）。目印のある所からは答えを受け付けない（r5）ので、目印のあるエージェントが本人の答えとして記録することは無い。目印の無いエージェント（秘書など）が `--by` を省くと本人の答えになってしまう（Issue #64 と同じ話）。既定を無くして `--by` を必ず書かせるかは、聞きたかったこと。
- 目印のある所から受け付けない（r5）のは、前の回の聞きたかったことの Sakka のお勧めのまま（答えはまだ）。gekidan-ask の目印の扱いと一緒に決まる。
- 順番待ちに入れるシナリオ（r3）は、今回の差分だけでなく、同じ問答の前の回の差分も含めた。頼んだときに質問が残って入れなかったシナリオは、答えた回では台本が変わらないことが多く、今回の差分だけだと入らないため（s1-c1）。前の回の差分は `sakka sessions --json` のその問答の `changes` から取る（入口は台本を読まない）。
- 回しているあいだの答えを預かる（r6）のは、gekidan-ask-hold の仕組みをそのまま使うため（Sakka の判断。オーナーの Q16 は「頼む」について言ったものだが、答えも Sakka に書かせるので同じ扱いにした）。
- チェックは代役のエージェントで確かめ、本物のモデルは呼ばない。`GEKIDAN_HOME`・`KANTOKU_STATE_DIR`・`KANTOKU_DB_PATH` は一時フォルダ（gekidan-ask の準備 G）。
- 直す前の入口には `answer` が無いので、s1-c1〜s2-c2 は落ちる。s3-c1 は当たる文が無いので落ちる。
- リスクフラグの条件にはどれも当たらない。
- 前提（after）: gekidan-ask-hold（頼む流れと預かりの仕組み。gekidan-ask の後ろ）と sakka-answer（`sakka answer`）。前の一覧の after の gekidan-ask は、gekidan-ask-hold に置き換えた（gekidan-ask-hold が gekidan-ask の後ろにあるため）。
- ほかのシナリオのチェックの文は変えていない。
- 2026-12-07（とりまとめ役の依頼）: オーナーの答え（12/7）で、上の「`--by` の既定」と「目印のある所から受け付けない（r5）」は決まった（終わりのまとめの質問 2 番・22 番・23 番の答え）。目印 `DAIHON_AGENT` だけの呼び手（秘書など）の答えは受け付け、答えたのが人かエージェントか（目印の値）を記録し、`gekidan status` に「エージェントが答えた質問」を出す（answer-by-agent）。断るのは中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときだけ（inside-run-mark）。目印つきで本人（`owner`）として答える形を断るのは、とりまとめ役の代理の答えのお勧め（answer-by-agent のメモ）。s2-c1 の (f) は、目印だけでは断られなくなるので、中から呼ばれた印も付けて打ち、出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` があることを見る形に直した。直す前の入口でも直したあとの入口でも通る。直した s2-c1 は検証待ちに戻る。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: gekidan をビルドするチェックの文を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にした（準備 G・準備 N を決めた行と自分でビルドする行は `export` で決め、準備を呼ぶ行には「自分用の置き場でビルドする」の一言を足して定義を変えた）。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-06: 質問に答えると続きが書かれ、質問が残らなければ順番待ちに入る確かめを書いた
- 2026-12-07: 断られる確かめを、中から呼ばれた印も付けて打つ形にした
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
