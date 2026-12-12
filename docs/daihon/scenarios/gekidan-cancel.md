---
id: gekidan-cancel
---

## 概要
入口に頼むと、Sakka が行を書いて commit し、質問や承認待ちが無ければ、その行を修正ループの順番待ちに入れる。入れられなかった行は、入口の待つ役が、入れられるようになるのを待って入れる。デーモンが回しているあいだの頼みは預かられ、空いたら書かれる。けれども、頼んだあとで「やめた」と思っても、入口には取り消す口が無い。順番待ちから行を外す口は Kantoku にあるが、待つ役の待ち合わせや預かりは外せず、外しても待つ役があとで入れ直しうる。
オーナーの言葉（12/11。別のプロジェクトの、会話から開発を頼む形について）「開発の依頼を送る前の OK（gekidan ask の許可の確認）は外す。代わりに、送った文をすぐ画面に見せ、順番待ちのあいだは取り消せるようにする。開発役がプロジェクトの外に出られないこと（#88）を、この形の前提にする。」別のプロジェクトでは、人でないプログラムが問答の id を指して取り消し、取り消せたか・取り消せなかったかを出力と終了コードで見分ける。
この行では、入口に「取り消す」を足す。問答の id か預かりの id を指すと、修正ループが回り始める前の行を、順番待ち・待ち合わせ・預かりから外し、その問答をあとで入れ直さないようにする。Sakka が書いた行は台本に残す。もう回り始めた行は取り消さず、そうと分かる形で返す。

## 要件
- r1: `gekidan cancel <プロジェクトの名前> --session <問答の id> [--json]` と `gekidan cancel <プロジェクトの名前> --held <預かりの id> [--json]` で取り消せる。`--session` と `--held` のどちらか 1 つだけを付ける。問答の id は `gekidan ask`・`gekidan answer` の `--json` の `session`、預かりの id は `held.id`。`gekidan --help` に `cancel` の口が出る
- r2: `--session` では、その問答で入口が足した・変えた行（入口の控えにある行）を 1 つずつ見て、回し始めていない行を取り消す。修正ループの順番待ちに入っている行は順番待ちから外し（`kantoku fix --dequeue` と同じ）、入口の待つ役が待っている行は待ち合わせから外す。質問が残っていて、まだどこにも入っていない行も取り消せる。取り消した問答は入口の置き場に取り消した印が残り、待つ役はその問答の行を入れず、`gekidan status` の「順番待ちに入れられる行」（`enqueue_ready`）にもその問答の行は出ない。その問答に `gekidan answer` で答えると、Sakka を呼ばずに、取り消したことを含む理由を出して 0 でない終了コードで断る
- r3: `--held` では、まだ Sakka が書いていない預かりの頼みを外し、預かりの待つ役はそれを Sakka に渡さない
- r4: 回し始めた行は取り消さない。いまデーモンが回している行（そのプロジェクトの `.kantoku/auto-fix-running.json` の `scenario` か `runs` にある行）は、理由 `running` で取り消せなかったものとして返し、順番待ちからも外さない。順番待ちにも待ち合わせにも無く、質問も残っていない行（回し終えた・外された）は、理由 `not_waiting` で返す
- r5: `--json` を付けると、標準出力は 1 つの JSON のオブジェクトだけで、`ok`・`project`・`session`（`--held` のときは `null`）・`held`（`--held` のときは `id` と、外したかの `cancelled`。`--session` のときは `null`）・`cancelled`（取り消した行ごとに `scenario` と、どこから外したかの `from`〔`queue`・`wait`・`questions` のどれか〕）・`not_cancelled`（取り消せなかった行ごとに `scenario` と `reason`〔`running`・`not_waiting`〕）・`error`（無ければ `null`）がある。人が読む形では、取り消した行と取り消せなかった行が理由つきで 1 行ずつ出る
- r6: 終了コード: 取り消せなかった行が 1 つも無ければ 0。取り消せなかった行が 1 つ以上あれば 3（取り消せる行は取り消す）。登録していないプロジェクトの名前・入口の控えに無い問答の id・無い預かりの id・口の使い方の誤り（`--session` と `--held` の両方か、どちらも無い）は、何も取り消さず、理由（名前か id を含む）を出して 2 で終わり、`--json` では `ok` が `false`
- r7: 取り消しても、Sakka が書いた行と commit はそのまま残す（台本のファイルを読み書きせず、commit も戻さない）。回している修正ループは止めない。中から呼ばれた印 `GEKIDAN_INSIDE_RUN`（空でない値）があるときは、`GEKIDAN_INSIDE_RUN` を含む理由を出して 0 でない終了コードで断り、何も取り消さない。目印 `DAIHON_AGENT` だけなら受け付ける（`gekidan ask` と同じ）
- r8: `gekidan status --json` に、プロジェクトごとに、直近 7 日に取り消した問答（`progress.cancelled` の配列。1 つずつ `session`・`scenarios`・`at`）が出る。人が読む形では `取り消した` の語で出る
- r9: Gekidan の README（英語と日本語）の入口の節に、`gekidan cancel` の 2 つの形、取り消せる行と取り消せない行（回し始めた行は取り消さない）、終了コード（0・2・3）、`--json` のキー、Sakka が書いた行は台本に残ることが書いてある。Quick start の最初のコードブロックは変えない。英語の README のコードブロックの外にひらがなとカタカナを書かない

## ステップ

### Step 1: 順番待ちと待ち合わせから取り消す
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで gekidan-ask の s1-c1 の準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と同じ代役 `$D/agent.sh` を作り、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` を実行して、`S=$(jq -r .session "$D/out.json")` と `H=$(git -C "$D/app" rev-parse HEAD)` を控え、`kantoku fix --queue --json --root "$D/app" > "$D/q1.json"` を実行する。続けて `"$G" cancel app --session "$S" --json > "$D/c.json"; echo "exit=$?" > "$D/c.exit"`、`kantoku fix --queue --json --root "$D/app" > "$D/q2.json"`、`"$G" status --json > "$D/st.json"`、`"$G" status > "$D/st.txt"` を実行する → `q1.json` に `session-rename` の項目がある。`c.exit` が `exit=0`。`c.json` は JSON として読め、`.ok` が `true`、`.session` が `S`、`.cancelled` に `scenario` が `session-rename` で `from` が `queue` の要素があり、`.not_cancelled` が空の配列。`q2.json` に `session-rename` の項目が無い。`st.json` の `app` の要素の `progress.cancelled` に `session` が `S` で `scenarios` に `session-rename` がある要素があり、`enqueue_ready` に `session-rename` の要素が無い。`st.txt` に `取り消した` と `session-rename` を含む行がある。`git -C "$D/app" rev-parse HEAD` が `H` と同じで、`$D/app/daihon/scenarios.md` に `session-rename` の行が残っている。`$D/calls` は 1 行
  - covers: r1, r2, r5, r6, r7, r8
  - title: 順番待ちに入った頼みを、問答の id で取り消せ、書いた行は台本に残る
- [auto] s1-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、enqueue-when-ready の s1-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と代役 `$D/agent-p.sh` で、`GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent-p.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` を実行し、`S=$(jq -r .session "$D/out.json")` を控える。`"$G" cancel app --session "$S" --json > "$D/c.json"; echo "exit=$?" > "$D/c.exit"` を実行してから、enqueue-when-ready の s1-c1 と同じくペルソナを承認したときの中身に戻して commit し、`sleep 5` のあと `kantoku fix --queue --json --root "$D/app" > "$D/q.json"` と `"$G" status --json > "$D/st.json"` を実行して、`kill -0 <out.json の .enqueue_wait.waiter_pid>` が 0 でなくなるまで（最大 30 秒）待つ → `out.json` の `.enqueue_wait.scenarios` が `["session-rename"]`。`c.exit` が `exit=0` で、`c.json` の `.cancelled` に `scenario` が `session-rename` で `from` が `wait` の要素がある。`q.json` に `session-rename` の項目が無い（承認できる形に戻っても、待つ役は入れない）。`st.json` の `app` の要素の `progress.enqueue_waiting` に `session-rename` の要素が無く、`enqueue_ready` にも `session-rename` の要素が無い。待つ役は 30 秒のうちに終わる
  - covers: r2, r5
  - title: 待ち合わせ中の頼みを取り消すと、承認できる形に戻っても入れ直されない

### Step 2: 取り消せないときと、断るとき
- [auto] s2-c1: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、s1-c1 と同じ準備と代役で頼み、`S` を控える。`sleep 60 & P=$!` で動いているプロセスを 1 つ作り、`$D/app/.kantoku/auto-fix-running.json` を `{"pid":<$P>,"scenario":"session-rename","started_at":"2026-12-11T23:00:00+09:00","ends_by":"2026-12-11T23:59:00+09:00"}` にする（デーモンが `session-rename` を回している、に見立てる）。`"$G" cancel app --session "$S" --json > "$D/c.json"; echo "exit=$?" > "$D/c.exit"` と `"$G" cancel app --session "$S" > "$D/c.txt" 2>&1` を実行し、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行して、`kill $P` で止める → `c.exit` が `exit=3`。`c.json` の `.cancelled` が空の配列で、`.not_cancelled` に `scenario` が `session-rename` で `reason` が `running` の要素がある。`c.txt` に、`session-rename` を含む行がある。`q.json` に `session-rename` の項目が残っている
  - covers: r4, r5, r6
  - title: もう回り始めた行は取り消さず、出力と終了コードでそうと分かる
- [auto] s2-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、s1-c1 と同じ準備と代役で頼み、`S` を控えて、`kantoku fix --queue --json --root "$D/app" > "$D/q1.json"` を実行する。続けて次の 4 つを、それぞれ `--json` 付きで、出力をファイルに、終了コードを `echo "exit=$?"` で控えて実行する: (A) `"$G" cancel nope --session "$S"`、(B) `"$G" cancel app --session no-such-session`、(C) `"$G" cancel app --session "$S" --held h-1`、(D) `GEKIDAN_INSIDE_RUN=kantoku-fix "$G" cancel app --session "$S"`。最後に `kantoku fix --queue --json --root "$D/app" > "$D/q2.json"` を実行する → (A)・(B)・(C) は `exit=2` で、出力は JSON として読め、`.ok` が `false`、`.cancelled` が空の配列、`.error` に (A) では `nope`、(B) では `no-such-session` がある。(D) は 0 でない終了コードで、出力か標準エラーに `GEKIDAN_INSIDE_RUN` がある。`q2.json` が `q1.json` と同じ（何も取り消されていない）
  - covers: r1, r6, r7
  - title: 無い名前や無い id、中から呼ばれたときは、何も取り消さずに理由と終了コードで断る

### Step 3: 質問が残った問答と、預かりの頼み
- [auto] s3-c1: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで gekidan-ask の s1-c1 の準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、gekidan-ask の s2-c1 の代役（行 `session-rename` と詳細を足し、質問を 1 つ出す）で `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` を実行し、`S=$(jq -r .session "$D/out.json")` と `Q=$(jq -r '.questions[0].id' "$D/out.json")` を控える。`"$G" cancel app --session "$S" --json > "$D/c.json"; echo "exit=$?" > "$D/c.exit"` を実行し、続けて `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" answer app --id "$Q" --yes --session "$S" --json > "$D/a.json" 2> "$D/a.err"; echo "exit=$?" > "$D/a.exit"` を実行して、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `c.exit` が `exit=0` で、`c.json` の `.cancelled` に `scenario` が `session-rename` で `from` が `questions` の要素がある。`a.exit` が `exit=0` でなく、`a.json` か `a.err` に `取り消し` がある。`$D/calls` は 1 行のまま（答えても Sakka を呼ばない）。`q.json` に `session-rename` の項目が無い
  - covers: r2
  - title: 質問が残った問答も取り消せ、そのあと答えても続きは書かれない
- [auto] s3-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、gekidan-ask-hold の s1-c1 と同じ準備と流れで、デーモンが回していることに見立てたまま預かりを作り（`GEKIDAN_HOLD_POLL=1s` を付け、頼みは `"$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"`）、`I=$(jq -r .held.id "$D/out.json")` を控える。`"$G" cancel app --held "$I" --json > "$D/c.json"; echo "exit=$?" > "$D/c.exit"` を実行し、`kill $P` で回していることに見立てたプロセスを止めて、`sleep 5` のあと `"$G" status --json > "$D/st.json"` を実行し、`kill -0 <out.json の .held.waiter_pid>` が 0 でなくなるまで（最大 30 秒）待つ → `c.exit` が `exit=0` で、`c.json` の `.held.id` が `I`、`.held.cancelled` が `true`、`.session` が `null`。`$D/calls` が無い（Sakka に渡されていない）。`st.json` の `app` の要素の `progress.held` が空の配列。待つ役は 30 秒のうちに終わる
  - covers: r1, r3, r5
  - title: デーモンが回しているあいだに預けた頼みも、書かれる前に取り消せる

### Step 4: 使い方の表示と README
- [auto] s4-c1: リポジトリのルートで準備 G のうち gekidan のビルドまでをして（自分用の置き場 `.tmp/gekidan-target`）、`"$G" --help > "$D/help.txt"` を実行し、`README.md` と `README.ja.md` を読んで、`git show 896c60b:README.md` と `git show 896c60b:README.ja.md` の、`scripts/build-tools.sh` を含む最初のコードブロックの中身と、今の 2 つの README の同じコードブロックの中身を比べ、`README.md` のコードブロックの外の行に `grep -nP '[\x{3040}-\x{30FF}]'` を当てる → `help.txt` に `cancel` と `--session` と `--held` を含む行がある。2 つの README のどちらにも `gekidan cancel` と `--session`・`--held`・`not_cancelled`・`running` があり、終了コードの `0`・`2`・`3` の意味と、Sakka が書いた行は台本に残ることが書いてある（英語の README では英語で）。コードブロックの中身が 896c60b のものと同じ。grep は 1 行も出さない
  - covers: r1, r9
  - title: 使い方の表示と README で、取り消す口と終了コードが読める

## メモ
- **頼み**（2026-12-11 の夜。とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの。代理の答えではない）: 入口に、順番待ちの頼みを取り消す口を足す行を、詳細つきで書く。別のプロジェクトが 12/18 までに使いたいので、早いほうがよい。別のプロジェクトの側で要るもの（とりまとめ役がその台本から読んだもの）: (a) 人でないプログラムが問答の id を指して取り消せる、(b) 取り消せたかが出力（`--json` も）と終了コードで分かる、(c) 無い名前のプロジェクトでは何も取り消さず理由と 0 でない終了コード、(d) `--help` に口が出る。→ r1・r5・r6・s2-c2・s4-c1。
- **事実**（Sakka が入口のコードを読んで確かめたもの）: 入口の口は `new`・`project`・`status`・`ask`・`answer`・`build-info`。問答の id は Sakka の `session` で、入口は問答ごとに足した・変えた行を登録の置き場の下（`sessions/<プロジェクト>/<問答の id>.json`）に控える。待つ役が待つ行は `enqueue-wait/<プロジェクト>/waiting/<行>.json` にあり、`session` を持つ。登録していない名前は、`ask`・`answer` とも 2 で終わる。Kantoku の `kantoku fix --dequeue` は、回しているかを見ずに順番待ちから外す。預かりの頼みは、Sakka がまだ書いていないので問答の id が無く、`held.id` だけがある。
- **Sakka が書いた行の扱い**（r7）: 残して、順番待ち・待ち合わせ・預かりから外すだけにした（Q-1。お勧めのとおりに書き、12/12 の 11 時台にオーナーがお勧めのままで決めた）。台本を書くのは Sakka だけの決まりで、入口が行を見送りに移すと、その決まりと「入口は台本を読み書きしない」（gekidan-ask の r9）に反するため。残した行は、`gekidan status` の入れられる行には出さない（r2）。あとで作りたくなったら、`kantoku fix --enqueue` で入れるか、頼み直す。
- **質問が残った問答**（r2・s3-c1）: 取り消せる形にした（Q-2。お勧めのとおりに書き、12/12 の 11 時台にオーナーがお勧めのままで決めた）。取り消したあとに答えると断る。
- **預かりの頼み**（r3）: 依頼の言葉は問答の id だけだったが、デーモンが回しているあいだの頼みは預かられて問答の id が無いので、`--held` を足した（Sakka の判断）。別のプロジェクトで「送った文をすぐ画面に見せ、順番待ちのあいだは取り消せる」には、預かりの頼みも取り消せる必要があるため。
- **回り始めたか**（r4）: デーモンが回しているかは、`.kantoku/auto-fix-running.json` で見る（デーモンを呼ばずに知る口。daemon-auto-fix の r13）。daemon-parallel が入ると `runs` にも行が並ぶので、両方を見る。とりまとめ役が手で打つ `kantoku fix` は、この印を置かないので見分けない（Sakka の読み。手で回すときは、とりまとめ役が順番待ちを見て決める）。
- **終了コード**（r6）: 登録していない名前を 2 にしたのは、`ask`・`answer` と同じにするため。取り消せない行があったときの 3 は、プログラムが「名前や id の誤り」と見分けられるように別の値にした（Sakka の案）。
- **確かめ方**: gekidan-ask・enqueue-when-ready・gekidan-ask-hold のチェックと同じ準備（準備 G、代役のエージェント、`GEKIDAN_HOME` などを一時フォルダに）。s2-c1 は、デーモンが回していることを、生きているプロセスの番号を書いた `.kantoku/auto-fix-running.json` で見立てる（gekidan-ask-hold と同じ）。どれも一時フォルダの写しの中だけで、見本の原本は変えない。
- **直す前のコードで落ちるか**（オーナーの決まり）: 直す前の入口には `cancel` の口が無いので、s1-c1〜s3-c2 はどれも落ちる（s2-c2 は終了コードが 2 でも `.ok` などの JSON が出ないか、(D) の理由に `GEKIDAN_INSIDE_RUN` が無いので落ちる見込み。Sakka の読み）。s4-c1 は、`--help` と README に語が無いので落ちる。
- **プロジェクトごとの「入口は順番待ちに入れない」設定**: 入口の設定は、登録の置き場の `config.json` の `enqueue`（`now`・`review`）で、機械の全部のプロジェクトに効く（`gekidan` の出力の `enqueue_mode` はこの値）。プロジェクトごとの設定は無い（Sakka がコードを読んで確かめた）。要るかは聞きたかったこと Q-3（この行には入れていない）。12/12 の 11 時台にオーナーが「要る」（お勧めのまま）と決めたので、行 project-no-enqueue で足す。
- **リスクフラグ**（Sakka が条件に 1 つずつ当てた）: どれにも当たらない（1 台の機械の中で、入口が 3 つの道具のコマンドと自分の控えを扱うだけ）。先行調査は作らない。
- **作る順**: ほかの 3 本と直すリポジトリが違う（入口だけ。Kantoku の `kantoku fix --dequeue` はそのまま使う）ので、どこに入れてもよい。別のプロジェクトが急ぐので、一覧ではこの回の行の先頭に置いた。after は enqueue-when-ready と gekidan-answer-stdin（どちらも通った。待つ役と答えの口の上に乗せるため）。
- 別のプロジェクトの名前と中身は書いていない。

## 変更の要約
- 2026-12-12: 問答の id と預かりの id で、回り始める前の頼みを取り消す確かめを書いた
- 2026-12-12: 質問の残る頼みを取り消す確かめで、gekidan を自分用の置き場でビルドすると書いた
