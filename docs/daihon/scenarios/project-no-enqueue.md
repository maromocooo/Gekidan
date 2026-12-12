---
id: project-no-enqueue
---

## 概要
入口に頼むと、Sakka が行を書き、質問や承認待ちが無ければ、入口がその行を修正ループの順番待ちに入れる。入れられなかった行は、入口の待つ役が、入れられるようになるのを待って入れる。入口に「入れない」を選ぶ設定はあるが、機械の全部のプロジェクトに効くものだけで、プロジェクトごとには選べない。
2026-12-12 の 3 時台に、とりまとめ役があるプロジェクトの行を別の作業場所で回して自分で dev に入れていたところ、入口とその待つ役が同じ行を順番待ちに入れ、デーモンが同じ行を登録したフォルダで回し始めた。とりまとめ役は、順番待ちを 20 秒ごとに見て外す見張りでしのいでいる。
この行では、登録したプロジェクトごとに「入口は順番待ちに入れない」を選べるようにする。選んだプロジェクトでは、頼みや答えや待つ役が行を順番待ちに入れず、入れなかったことと、入れるときのコマンドが返る。選んでいないプロジェクトは、今までどおりすぐ入る。

## 要件
- r1: `gekidan project set <プロジェクトの名前> --enqueue <値>` で、登録したプロジェクトごとに入口の入れ方を選べる。値は `now`（すぐ入れる）・`review`（入れない。入れるときのコマンドを返す）・`default`（プロジェクトの設定を消し、全体の設定に従う）。設定は登録の置き場の `projects.json` のそのプロジェクトの項目の `enqueue` に残り、ほかのプロジェクトを登録したり外したりしても消えない。`gekidan project list --json` の各項目に `enqueue`（設定が無ければ `null`）が出て、人が読む形ではその行に値が出る。`gekidan --help` と `gekidan project --help` に `project set` と `--enqueue` が出る
- r2: 効く順は、プロジェクトの `enqueue`、全体の設定（`config.json` の `enqueue`）、既定の `now` の順。どちらの設定も無ければ今までどおりすぐ入る。`gekidan ask`・`gekidan answer` の `--json` に、効いている値 `enqueue_mode` と、その出どころ `enqueue_source`（`project`・`config`・`default` のどれか）が出る
- r3: `review` のプロジェクトでは、`gekidan ask`・`gekidan answer`・預かりの頼みを書いたあとのどれでも、行を順番待ちに入れず、待ち合わせにも足さない（`enqueue_wait` は `null`）。`not_enqueued` の各行に、`scenario`、`reason`（プロジェクトの設定で入れていないことと、戻すコマンド `gekidan project set <名前> --enqueue now`）、`command`（`kantoku fix --enqueue <行> --root <場所>`）がある。人が読む形にも、行ごとに `kantoku fix --enqueue <行>` を含む行が出る
- r4: 入口の待つ役は、確かめるたびにプロジェクトの設定を読み直し、`review` のあいだは待っている行を入れずに待ち続ける。期限のうちに `now`（か `default` で全体の設定が入れる形）に戻すと、待っていた行を入れる
- r5: `gekidan status --json` の各プロジェクトの要素に `enqueue_mode` と `enqueue_source` が出る。人が読む形では、`review` のプロジェクトに、入口が順番待ちに入れないことと `gekidan project set <名前> --enqueue now` を含む 1 行が出る
- r6: 登録していない名前・`now`・`review`・`default` 以外の値・`--enqueue` の無い形は、`projects.json` を変えずに、理由（名前か値を含む）を出して終了コード 2 で終わる。中から呼ばれた印 `GEKIDAN_INSIDE_RUN`（空でない値）があるときは、`GEKIDAN_INSIDE_RUN` を含む理由を出して 0 でない終了コードで断り、何も変えない。目印 `DAIHON_AGENT` だけなら受け付ける
- r7: Gekidan の README（英語と日本語）の入口の節に、`gekidan project set` と `--enqueue` の 3 つの値、効く順（プロジェクトの設定が `config.json` より先に効く）、`review` のときは `not_enqueued` の `command` で入れられることが書いてある。Quick start の最初のコードブロックは変えない。英語の README のコードブロックの外にひらがなとカタカナを書かない

## ステップ

### Step 1: プロジェクトごとに選ぶと、頼みが入らない・入る
- [auto] s1-c1: gekidan-cancel の s1-c1 と同じく、始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで gekidan-ask の s1-c1 の準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と同じ代役 `$D/agent.sh` を作る。`"$G" project set app --enqueue review; echo "exit=$?" > "$D/set.exit"`、`"$G" project list --json > "$D/list.json"`、`"$G" project list > "$D/list.txt"` を実行し、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` と `kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する。続けて `git -C "$D/app" reset -q --hard HEAD~1` で戻し、同じ代役で `--json` なしの `"$G" ask app "セッションの名前を後から変えたい" > "$D/out.txt"` を実行する → `set.exit` が `exit=0`。`list.json` の `.projects` の `name` が `app` の要素の `.enqueue` が `review` で、`list.txt` の `app` の行に `review` がある。`out.json` の `.ok` が `true`、`.enqueue_mode` が `review`、`.enqueue_source` が `project`、`.enqueued` が空の配列、`.enqueue_wait` が `null`。`.not_enqueued` に `scenario` が `session-rename` の要素があり、その `reason` に `gekidan project set app --enqueue now` があり、`command` が `kantoku fix --enqueue session-rename --root` と展開した `$D/app` をつないだもの。`q.json` に `session-rename` の項目が無い。`out.txt` に `kantoku fix --enqueue session-rename` を含む行がある
  - covers: r1, r2, r3
  - title: 入れないと選んだプロジェクトでは、頼んだ行が入らず、入れるコマンドが返る
- [auto] s1-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、s1-c1 と同じ準備と代役で、`printf '{"enqueue":"review"}\n' > "$GEKIDAN_HOME/config.json"` で全体の設定を「入れない」にし、`"$G" project set app --enqueue now` を実行してから、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` と `kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する。続けて `"$G" project set app --enqueue default; echo "exit=$?" > "$D/def.exit"`、`"$G" project list --json > "$D/list.json"`、`"$G" status --json > "$D/st.json"` を実行する → `out.json` の `.enqueued` が `["session-rename"]`、`.enqueue_mode` が `now`、`.enqueue_source` が `project`。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）。`def.exit` が `exit=0`。`list.json` の `app` の要素の `.enqueue` が `null`。`st.json` の `app` の要素の `.enqueue_mode` が `review`、`.enqueue_source` が `config`
  - covers: r1, r2, r5
  - title: プロジェクトの設定は全体の設定より先に効き、消すと全体の設定に戻る

### Step 2: 答え・待つ役・預かりも入れない
- [auto] s2-c1: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、enqueue-when-ready の s1-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と代役 `$D/agent-p.sh` で、`GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent-p.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` を実行する。`"$G" project set app --enqueue review` を実行してから、enqueue-when-ready の s1-c1 と同じくペルソナを承認したときの中身に戻して commit し、`sleep 5` のあと `kantoku fix --queue --json --root "$D/app" > "$D/q1.json"`、`"$G" status --json > "$D/st1.json"`、`"$G" status > "$D/st1.txt"` を実行する。続けて `"$G" project set app --enqueue now` を実行し、`kantoku fix --queue --json --root "$D/app"` に `session-rename` の項目が出るまで（最大 30 秒）待ち、`kill -0 <out.json の .enqueue_wait.waiter_pid>` が 0 でなくなるまで（最大 30 秒）待つ → `out.json` の `.enqueue_wait.scenarios` が `["session-rename"]`。`q1.json` に `session-rename` の項目が無い（承認できる形に戻っても、待つ役は入れない）。`st1.json` の `app` の要素の `.enqueue_mode` が `review`、`.enqueue_source` が `project` で、`progress.enqueue_waiting` に `session-rename` の要素がある。`st1.txt` に `gekidan project set app --enqueue now` を含む行がある。`now` に戻したあと 30 秒のうちに順番待ちに `session-rename` が入り、入った理由が「作る」（`build`）。待つ役は 30 秒のうちに終わる
  - covers: r4, r5
  - title: 入れないあいだは待つ役も入れず、戻すと待っていた行が入る
- [auto] s2-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、gekidan-answer の s1-c1 と同じ準備と 2 つの代役（質問を 1 つ出す `$D/agent.sh` と、台本を変えず質問を出さない `$D/agent2.sh`）で、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out1.json"` を実行し、`Q=$(jq -r '.questions[0].id' "$D/out1.json")` を控える。`"$G" project set app --enqueue review` を実行してから、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id "$Q" --yes --json > "$D/out2.json"` と `kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `out2.json` の `.ok` が `true`、`.questions` が空の配列、`.enqueued` が空の配列、`.enqueue_mode` が `review`、`.enqueue_source` が `project`、`.enqueue_wait` が `null`。`.not_enqueued` に `scenario` が `session-rename` の要素があり、`command` に `kantoku fix --enqueue session-rename` がある。`q.json` に `session-rename` の項目が無い
  - covers: r2, r3
  - title: 入れないプロジェクトでは、質問に答えても行が入らない
- [auto] s2-c3: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、gekidan-ask-hold の s1-c1 と同じ準備と流れで、`"$G" project set app --enqueue review` を実行してから、デーモンが回していることに見立てたまま預かりを作り（`GEKIDAN_HOLD_POLL=1s` を付け、頼みは `"$G" ask app "セッションの名前を後から変えたい held-6a1" --json > "$D/out.json"`）、`kill $P` で止めて、`$D/calls` ができるまで（最大 30 秒）待ち、`"$G" status --json` が `app` の `progress.held` を空と出すまで（最大 30 秒）待って、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行し、`kill -0 <out.json の .held.waiter_pid>` が 0 でなくなるまで（最大 30 秒）待つ → `out.json` の `.held.id` が空でない。`kill` のあと `$D/calls` が 1 行になる（預かりの頼みは書かれる）。`q.json` に `session-rename` の項目が無い。待つ役は 30 秒のうちに終わる
  - covers: r3
  - title: 入れないプロジェクトでは、預かった頼みが書かれても行は入らない

### Step 3: 断るときと、ほかの登録で消えないこと
- [auto] s3-c1: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで gekidan-ask の s1-c1 の準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をして `cp "$GEKIDAN_HOME/projects.json" "$D/p0.json"` で控える。次の 4 つを、それぞれ出力と標準エラーを 1 つのファイルに、終了コードを `echo "exit=$?"` で控えて実行する: (A) `"$G" project set nope --enqueue review`、(B) `"$G" project set app --enqueue later`、(C) `"$G" project set app`、(D) `GEKIDAN_INSIDE_RUN=kantoku-fix "$G" project set app --enqueue review`。`cp "$GEKIDAN_HOME/projects.json" "$D/p1.json"` で控えてから、(E) `DAIHON_AGENT=t "$G" project set app --enqueue review` を実行し、`mkdir "$D/other" && "$G" project add "$D/other" --name other` のあと `"$G" project list --json > "$D/list.json"` を実行する → (A)・(B)・(C) は `exit=2` で、(A) の出力に `nope`、(B) の出力に `later` と `now`・`review`・`default` がある。(D) は 0 でない終了コードで、出力に `GEKIDAN_INSIDE_RUN` がある。`p1.json` が `p0.json` と同じ（(A)〜(D) は何も変えていない）。(E) は `exit=0`。`list.json` の `app` の要素の `.enqueue` が `review`（ほかのプロジェクトを登録しても消えない）で、`other` の要素の `.enqueue` が `null`
  - covers: r1, r6
  - title: 無い名前や値、中から呼ばれたときは何も変えずに断り、設定はほかの登録で消えない

### Step 4: 使い方の表示と README
- [auto] s4-c1: リポジトリのルートで準備 G のうち gekidan のビルドまでをして（自分用の置き場 `.tmp/gekidan-target`）、`"$G" --help > "$D/help.txt"` と `"$G" project --help > "$D/phelp.txt"` を実行し、`README.md` と `README.ja.md` を読んで、`git show 896c60b:README.md` と `git show 896c60b:README.ja.md` の、`scripts/build-tools.sh` を含む最初のコードブロックの中身と、今の 2 つの README の同じコードブロックの中身を比べ、`README.md` のコードブロックの外の行に `grep -nP '[\x{3040}-\x{30FF}]'` を当てる。日本語の語は、バイトでなく UTF-8 の文字どうしで当てる（`grep -F` で足りれば `grep -F`、perl なら語を書いたスクリプトに `use utf8` を付けるか `-CSA` を付けるなど、語と読んだ文の両方を文字にする） → `help.txt` と `phelp.txt` のどちらにも `project set` と `--enqueue` を含む行がある。2 つの README のどちらにも `gekidan project set` と `--enqueue`・`now`・`review`・`default`・`config.json`・`not_enqueued` があり、プロジェクトの設定が `config.json` より先に効くことが書いてある（英語の README では英語で。`README.ja.md` では、`config.json` と「プロジェクトの設定」と「先に効」を同じ行に含む行がある）。コードブロックの中身が 896c60b のものと同じ。grep は 1 行も出さない
  - covers: r1, r7
  - title: 使い方の表示と README で、プロジェクトごとの入れ方の設定が読める

## メモ
- **頼み**（2026-12-12 の 11 時台。とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの。代理の答えではない）: オーナー「全部、お勧めのままで。本数が 1 のときも、作業場所で回す形でかまいません。写しを入れ替える前に、git に入れていないファイルに頼るチェックが無いかを、見てください。」→ 12/11 の夜の回の聞きたかったこと Q-3 の (1)「要る。プロジェクトの登録に `enqueue` を持たせ、全体の設定より先に効かせる行を足す」に決まったので、この行を書いた。最後の 1 文（git に入れていないファイルに頼るチェック）は、とりまとめ役が道具の写しを入れ替える前に見る仕事で、台本には入れていない。
- **事実**（Sakka が入口のコードを読んで確かめたもの）: 入口の入れ方の設定は、登録の置き場の `config.json` の `enqueue`（`now`・`review`）だけで、`ask`・`answer`・預かりを書く役・待つ役の 4 か所が読む。`review` のとき、`ask`・`answer` は入れず、待ち合わせにも足さない。待つ役は、確かめるたびに設定を読み直し、`review` のあいだは入れずに待つ。登録 `projects.json` の項目は `name` と `path` だけで、書き直すとほかのキーは落ちる。`gekidan project` の口は `add`・`remove`・`list` だけ。
- **設定の置き場とキー**（仮決め。Sakka の判断）: プロジェクトの `.daihon.toml` ではなく、入口の登録 `projects.json` の項目の `enqueue` にした。値は全体の設定と同じ `now`・`review` に、消す `default` を足した。理由: 入れるかどうかは、その機械でだれがそのプロジェクトを回しているかの話で、プロジェクトのリポジトリ（公開して clone されうる）に入れる話ではないため。`.daihon.toml` に置くと、とりまとめ役の都合が commit に残り、別の機械の clone にも効いてしまう。切り替える口は `gekidan project set <名前> --enqueue <値>`（Sakka の案）。
- **すでに待っている行**（r4。Sakka の判断）: `review` に切り替えたとき待ち合わせに残っている行は、消さずに入れずに待つ（全体の `review` と同じ動き）。`now` に戻せば入る。外したいときは `gekidan cancel` で取り消す。
- **中から呼ばれたとき**（r6。Sakka の判断）: 修正ループや Sakka の中のエージェントが、入口の入れ方を変えられないように断る。とりまとめ役は目印 `DAIHON_AGENT` を付けて打つので、目印だけなら受け付ける（`gekidan ask` と同じ線）。
- **出どころ `enqueue_source`**（r2・r5。Sakka の案）: とりまとめ役やプログラムが「なぜ入らなかったか（入ったか）」を、どの設定が効いたかで見分けられるように足した。値は `project`・`config`・`default`。
- **確かめ方**: gekidan-ask・gekidan-answer・enqueue-when-ready・gekidan-ask-hold のチェックと同じ準備（準備 G、代役のエージェント、`GEKIDAN_HOME` などを一時フォルダに）。どれも一時フォルダの写しの中だけで、見本の原本は変えない。既定（どちらの設定も無い）で今までどおりすぐ入ることは、前からある gekidan-ask の s1-c1 が守りのチェックとして見ている。
- **直す前のコードで落ちるか**（オーナーの決まり）: 直す前の入口には `project set` の口が無い（`知らない project のサブコマンド` で 2 で終わる）。s1-c1 は `set.exit` が 2 で、`enqueue` も無く、頼んだ行が入るので落ちる。s1-c2 は、全体の `review` が効いて行が入らず、`enqueue_source` も無いので落ちる。s2-c1 は、待つ役が承認のあと 5 秒のうちに入れるので `q1.json` で落ちる。s2-c2 は、答えたあとに行が入るので落ちる。s2-c3 は、預かりの頼みを書いたあとに行が入るので落ちる。s3-c1 は、(E) が 2 で終わり `enqueue` も無いので落ちる。s4-c1 は、使い方の表示と README に語が無いので落ちる。
- **リスクフラグ**（Sakka が条件に 1 つずつ当てた）: どれにも当たらない（1 台の機械の中で、入口が自分の登録と 3 つの道具のコマンドを扱うだけ）。先行調査は作らない。
- **作る順**: 入口だけを直す。gekidan-cancel（通った）と同じファイル（待つ役・預かり）に触るので、after で縛った。enqueue-when-ready と gekidan-ask-hold（どちらも通った）にも縛った（待つ役と預かりの上に乗せるため）。
- 別のプロジェクトの名前と中身は書いていない。
- **s4-c1 の当て方**（2026-12-12 の 11 時台。発見 `f-20261212-project-no-enqueue-stuck-1` の仕分け。とりまとめ役の頼み）: 見張りが作ったスクリプトの perl に `use utf8` が無く、日本語の語がバイトのままで、文字として読んだ README に当たらなかった（worker-confine-project の s5-c2 と同じ当たり方）。チェックの操作に文字どうしで当てることを足し、日本語の README で当てる語（「プロジェクトの設定」「先に効」）を決めた（Sakka の判断）。見ることは変えていない。
- **s3-c1 のビルドの置き場**（2026-12-12 の 12 時台。とりまとめ役の頼み）: 台本全体の見張り直しで、守りのチェック own-check-gekidan-target の s1-c1 に「準備を呼ぶが、自分用の置き場でビルドすることが書いていない」と当たった（gekidan-cancel の s3-c1 と同じ当たり方）。s1-c1・s4-c1 と同じく、自分用の置き場 `.tmp/gekidan-target` でビルドすると書いた。準備 G を呼ぶチェックの行は、ほかに s1-c1・s4-c1 だけで、どちらもすでにその書き方。見ることは変えていない。

## 変更の要約
- 2026-12-12: プロジェクトごとに入口が順番待ちに入れない設定を選ぶ確かめを書いた
- 2026-12-12: README の効く順の確かめで、日本語の語を文字どうしで当て、当てる語を決めた
- 2026-12-12: 設定の誤りを断る確かめで、gekidan を自分用の置き場でビルドすると書いた
