---
id: gekidan-answer-stdin
---

## 概要
入口の「答える」は、答えの文を引数か答えのファイルでしか受け取れない。ファイルを書かない決まりのエージェントから答えを渡すときは、引数に文を載せるしかなく、文の中の記号や引用符の扱いを、打つ側が気をつけないといけない。頼むほうは、文を標準入力で渡せる。
オーナーの言葉（12/11、とりまとめ役が取り次いだもの）「2: お勧めのとおり（Gekidan に、答えの文を標準入力で受ける口を足し、入ってから dev-relay の机の指示を直す）。行にして作ってください。」
この行では、答えの文を標準入力から読む口を足す。頼むときの標準入力の渡し方と同じ書き方で、文はそのまま答えになり、記号を気にしなくてよい。ほかの答え方は変えない。

## 要件
- r1: `gekidan answer <プロジェクトの名前> --id <質問の id> --text -`（`--text=-` も同じ）で、答えの文を標準入力から読む。読んだ文の末尾の改行は除き、途中の改行と、記号・引用符・バッククォートは手を加えずにそのまま答えの文として Sakka に渡す（文をシェルに通さない）。`-` の 1 文字を答えとして送ることはしない
- r2: 標準入力から読んだ答えも、引数の `--text <文>` と同じに扱う。`--by`・`--session`・`--json`、目印 `DAIHON_AGENT` があるときの代理の答えの記録（answer-by-agent）、答えの記録と様子を見るの「代理が答えた質問」、質問が残らなければ順番待ちに入ること（gekidan-answer の r3）は、今までどおり
- r3: 標準入力が空、または空白と改行だけのとき、`--text -` とほかの答えの印（`--yes`・`--no`・`--text <文>`）を一緒に付けたときは、Sakka のエージェントを起動せず、何も書き換えずに、理由（空のときは `標準入力` を含む文）を出して 0 でない終了コードで断る
- r4: デーモンが回しているあいだに預かった答え（gekidan-answer の r6）は、標準入力から読んだ文ごと預かり、空いたときに同じ文で書かせる
- r5: 答えのファイルで答える口（`gekidan answer <プロジェクトの名前> <答えのファイル>`）と、引数の `--text <文>` は変えない
- r6: `gekidan answer --help` と、Gekidan の README（英語と日本語）の入口の「答える」の節に、`--text -` で標準入力から読むことと、引用符つきのヒアドキュメント（`<<'EOF'`）で渡す例がある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 答えの文を標準入力で渡すと、そのまま答えになる
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで gekidan-answer の s1-c1 と同じく頼むところまで済ませて（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）質問の id を Q とし、同じ `$D/agent2.sh` を作る。`cd "$D"` のあと、`DAIHON_AGENT=caller-x SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --text - --json > "$D/out2.json"` に、引用符つきのヒアドキュメント（`<<'EOF'`）で次の 2 行を標準入力として渡して実行し、`echo "exit=$?"` を出す。1 行め: ``名前は 40 文字までにする $(touch pwned-a) `touch pwned-b` "二重" '一重'``、2 行め: `2 行め stdin-7d1`。続けて `"$G" status --json > "$D/st.json"` を実行する → `exit=0`。`out2.json` の `.ok` が `true`、`.enqueued` が `["session-rename"]`、`.answered_by.by` が `proxy`、`.answered_by.agent` が `caller-x`。`$D/prompt2.txt` に、`$(touch pwned-a)`・`` `touch pwned-b` ``・`"二重"`・`'一重'` がそのままの形であり、`stdin-7d1` もある。`名前は 40 文字までにする` を含む行に `代理` と `caller-x` がある。`$D` と `$D/app` に `pwned-a` と `pwned-b` は無い。`st.json` の `app` の要素の `proxy_answers` の `answer` に `$(touch pwned-a)` と `stdin-7d1` があり、その値は改行で終わらない
  - covers: r1, r2
  - title: 標準入力で渡した答えの文は、記号も引用符もそのまま代理の答えとして届く
- [auto] s1-c2: リポジトリのルートで gekidan-answer の s1-c1 と同じく頼むところまで済ませ（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）、質問の id を Q とし、同じ `$D/agent2.sh` を作る。目印の無いシェルで `printf '名前は 40 文字までにする pipe-9c3\n' | SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --text=- --json > "$D/out2.json"; echo "exit=$?"` を実行し、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `exit=0`。`out2.json` の `.answered_by.by` が `owner`、`.enqueued` が `["session-rename"]`。`$D/prompt2.txt` の `pipe-9c3` を含む行に `代理` が無い。その行に、`pipe-9c3` のあとに `-` の 1 文字だけの答えは無く、`$D/prompt2.txt` に、答えが `-` の 1 文字だけの行も無い。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）
  - covers: r1, r2
  - title: 目印なしでパイプから渡した答えは本人の答えになり、順番待ちに入る

### Step 2: 断るときと、回しているあいだの答え
- [auto] s2-c1: リポジトリのルートで gekidan-answer の s1-c1 と同じく頼むところまで済ませ（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）、質問の id を Q とし、`git -C "$D/app" rev-parse HEAD` と `"$G" status --json` の `app` の `waiting` を控える。代役を「起動のたびに `$D/calls-bad` に 1 行足す」ものにして、次の 3 つをそれぞれ `echo "exit=$?"` つきで、出力を `$D/bad-a.txt`・`$D/bad-b.txt`・`$D/bad-c.txt` に取って実行する: (a) `: | "$G" answer app --id Q --text -`（標準入力が空）、(b) `printf '  \n\n' | "$G" answer app --id Q --text -`（空白と改行だけ）、(c) `printf 'x\n' | "$G" answer app --id Q --text - --yes`。続けて `"$G" answer --help > "$D/help.txt" 2>&1` を実行する → 3 回とも `exit=` のあとが 0 でない。`bad-a.txt` と `bad-b.txt` に `標準入力` がある。`$D/calls-bad` はできていない。`git -C "$D/app" rev-parse HEAD` と、`"$G" status --json` の `app` の `waiting` は控えと同じ。`help.txt` に `--text -` がある
  - covers: r3, r6
  - title: 空の標準入力や、ほかの答えとの重ねは、起動せずに断る
- [auto] s2-c2: リポジトリのルートで gekidan-answer の s2-c2 と同じ準備をし（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする。`sleep 60 & P=$!` のプロセスでデーモンの印を置き、gekidan-answer の s1-c1 の `$D/agent2.sh` を使う）、`printf '名前は 40 文字までにする hold-4a2\n' | GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --text - --json > "$D/out2.json"; echo "exit=$?"` を実行する。`sleep 3` のあと `$D/calls2` が無いことを確かめ、`kill $P` で止めて、`$D/calls2` ができるまで（最大 30 秒）待ち、`"$G" status --json` が `held` を空と出すまで（最大 30 秒）待って、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `exit=0`。`out2.json` の `.held.id` が空でない。`kill` の前に `$D/calls2` は無く、`kill` のあと 1 行になる。`$D/prompt2.txt` に `hold-4a2` がある。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）
  - covers: r4
  - title: 回しているあいだに標準入力で渡した答えは、文ごと預かられて空いたら書かれる
- [auto] s2-c3: リポジトリのルートで gekidan-answer の s1-c2 と s1-c1 を、それぞれの準備でそのまま行う（答えのファイルの口と、引数の `--text` を使わない `--yes` の口。gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）。続けて s1-c1 と同じく頼むところまで済ませて Q を取り、同じ `$D/agent2.sh` で、目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --text "名前は 40 文字までにする arg-2f8" --json > "$D/out3.json" < /dev/null; echo "exit=$?"` を実行する → gekidan-answer の s1-c2 と s1-c1 の期待がどちらも成り立つ。`exit=0` で、`out3.json` の `.ok` が `true`。`$D/prompt2.txt` に `arg-2f8` がある
  - covers: r5
  - title: 答えのファイルの口と、引数の --text の口は、今までどおり使える

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → どちらにも、`gekidan answer` を見出しに含む節（`## ` か `### ` の見出しの範囲）に `--text -` と `<<'EOF'` がある。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r6
  - title: README に、答えの文を標準入力で渡す書き方がある

## メモ
- 2026-12-11（1 時台。とりまとめ役の依頼で行と詳細を書いた）。オーナーの言葉は上の概要にそのまま写した（本人の言葉を、とりまとめ役が取り次いだもの）。「お勧め」は、別のプロジェクトの Sakka が出した質問のお勧め（「Gekidan に標準入力の口を足してもらい、入ってから直す」。選択肢の例は「`--text -` で標準入力から読む」）。
- 使い方（とりまとめ役が確かめた事実）: ファイルを書かない決まりのエージェントが、頼みは `gekidan ask <名前> - --json` に引用符つきのヒアドキュメントで渡している。答えは引数しかなく、文の中の `$( )`・バッククォート・引用符を打つ側が気をつける必要がある。秘書のプロジェクトの中身は、オーナーの決まりで台本に書かない（「ファイルを書かないエージェントから、答えの文を標準入力で渡したい」という使い方として書いた）。
- 口の形は `--text -` にした（Sakka の判断。とりまとめ役から形を任された）。頼むほうの `gekidan ask <名前> -` と揃い、答えの印は今までどおり `--yes`・`--no`・`--text` の 3 つのままで、数え方（ちょうど 1 つ）も変わらない。`-` の 1 文字を答えにしたい人はいないと見た（いまの入口は `--text -` で `-` の 1 文字を送ってしまう。別のプロジェクトの Sakka が確かめた事実）。`--text=-` も同じにしたのは、`--text=<文>` の書き方が今もあるため。
- 末尾の改行を除く（r1）のは、ヒアドキュメントと `printf '…\n'` が必ず末尾に改行を付けるため（Sakka の判断）。途中の改行は答えの文の一部として残す。
- 答えのファイルを標準入力で渡す口（`gekidan answer <名前> -`）は足さない（頼まれていない。答えの文の口だけで足りる）。
- 入ったら、口の形（打ち方）をとりまとめ役が別のプロジェクトの Sakka に知らせる（とりまとめ役の事実）。v0.2.1 には入れない。
- チェックは代役のエージェントで確かめ、本物のモデルは呼ばない（gekidan-answer と同じ準備）。s1-c1 は目印つきで打つので、answer-by-agent の s1-c1 と同じく、中から呼ばれた印があるときは 77 で抜ける（見張りの中で印つきで打たれると入口が断るため。印は外さない）。s1-c2〜s2-c3 は目印も中からの印も付けずに打つ形にした（gekidan-answer と同じ）。s1-c1 の `$( )` とバッククォートは、引用符つきのヒアドキュメントの中なので、打つシェルでは展開されない。入口が文をシェルに通すと、`cd "$D"` の場所に `pwned-a`・`pwned-b` ができる。
- 直す前の入口で落ちるか: s1-c1・s1-c2・s2-c2 は、答えが `-` の 1 文字になり、`$D/prompt2.txt` に文が無いので落ちる。s2-c1 は (a)(b) が `-` の 1 文字の答えとして受け付けられて終了コード 0 になるので落ちる。s3-c1 は当たる文が無いので落ちる。**s2-c3 は直す前でも通る守りのチェック**（答えのファイルと引数の `--text` を変えない決まりを守るため）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、入口が標準入力を読むだけ）。P1 は、別のプロジェクトがこの口を待っているため（とりまとめ役の考え）。
- 前提（after）: gekidan-answer（答える口）と answer-by-agent（目印のある呼び手の代理の答え）。どちらも通っている。
- ほかのシナリオのチェックの文は変えていない。

## 変更の要約
- 2026-12-11: 答えの文を標準入力で渡す口の確かめを書いた
