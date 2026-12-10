---
id: sakka-prompt-in-file
---

## 概要
Sakka は、エージェントを起こすとき、指示の全文（スキル・今の台本の要約・形式の仕様・頼みの文）を 1 つの引数で渡している。Linux は大きすぎる引数 1 つを断るので、見本の台本でもエージェントを起こせず、Sakka のテストも Linux で 29 個落ちていた（Gekidan の Issue #91）。macOS にはこの上限が無いので、手元では気づけなかった。
この行では、指示の全文をプロジェクトの中のファイルに置き、引数には「そのファイルを最後まで読んで従う」ように言う短い文だけを載せる形を、claude・codex・agy の既定の起動（対話と 1 回きりの両方）に共通の考え方として入れる。台本が大きくなっても、引数は大きくならない。
自分で起動のコマンドを決めている人の決まりは変えない。ただし、全文が大きすぎて Linux では起こせない大きさになるときは、どの OS でも起動する前に止めて、ファイルで渡す書き方を案内する。

## 要件
- r1: 既定のテンプレート 9 つ（claude・codex・agy のそれぞれの、対話・読むだけの 1 回きり・書く 1 回きり）は、指示の全文を引数にも環境変数にも載せない。引数に載せるのは、指示のファイルを読んで従うように言う短い文だけ。エージェントごとに違う近道（エージェント固有の、ファイルや標準入力から指示を読む口）に頼らない
- r2: 指示のファイルは、そのリポジトリの実行時ディレクトリ（`.daihon.toml` の `state_dir`、既定 `.daihon/`）の下の `sakka/prompts/` に置き、中身は今までの全文と同じ。エージェントが終わったら（失敗の終了コードでも）消す。`{prompt_file}` と `SAKKA_PROMPT_FILE` は、このファイルを指す
- r3: 短い文（`{kickoff}`）には指示のファイルの場所があり、長ければ分けて最後まで読んでから従うように言う。1 回きりの起動でも空にしない。`daihon check`・`daihon approve` の文字列を入れない
- r4: 既定のテンプレートのどれでも、渡す引数 1 つの大きさは 16384 バイト以下で、台本が大きくなっても（指示の全文が 131072 バイトを大きく超えても）変わらない
- r5: 自分で決めたテンプレート（`SAKKA_AGENT_CMD`・`SAKKA_AGENT_ONESHOT_CMD`）の決まりは変えない。`{prompt}` を使うテンプレートと、差し込みの無いテンプレート（全文を最後の引数に足す）は、引数のどれもが 131072 バイト未満なら、今までどおり全文を引数にして起動する
- r6: 自分で決めたテンプレートで、引数のどれかが 131072 バイト以上になるときは、どの OS でも起動する前に止め、0 でない終了コードで終わり、`{prompt_file}` と `{kickoff}` を使う書き方を 1 行で案内する（オーナーが追認した。2026-12-10）
- r7: 指示のファイルの置き場は、今の決まりとぶつからない。書いている印（`.kantoku/sakka-writing.json`）は今までどおり置かれて消え、`sakka sessions` に指示のファイルが問答として出ず、形式チェックの指摘が増えず、自動の commit に `.daihon/` の下のファイルが入らない
- r8: Sakka の `cargo test` に、名前に `arg_size` を含むテストがあり、既定のテンプレート 9 つで大きな指示を渡したときの引数 1 つずつの大きさを、テストの中で決めた線（16384 バイト）と比べて、超えると落ちる。テストは `tests/` の下に置き、どの OS でも同じに回る
- r9: Sakka の README（英語と日本語）に、指示はファイルで渡すことと置き場、`{prompt}` を使うテンプレートの大きさの上限（131072 バイト）と止まること、codex と agy の既定の起動は本物で確かめていないことが書いてある。英語の README にはひらがなとカタカナを書かない
- r10: Sakka が途中で止められて（kill されて）指示のファイルが残っても、次の `sakka write`・`sakka brief` は止まらず、自動の commit に `.daihon/` の下のファイルは入らない。残ったファイルは、次の回の Sakka が終わるまでに消える。ただし、動いている別の Sakka の回の指示のファイルは消さない

## ステップ

### Step 1: 既定の起動では、引数は小さく、全文はファイルにある
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); W=$(mktemp -d)` とし、見本を `cp -R "$ROOT/Daihon/examples/v2" "$W/app"` で写して git の commit を 1 つ作り、写しの一覧 `daihon/scenarios.md` の `### セッション` の行の直後に ``- `pad-0001` [P3] @solo-dev: ふくらませるための行 0001`` の形の行を `pad-0001` から `pad-2000` まで足して commit する。受け取った引数を 1 つずつ別のファイルに書き、そのバイト数と `SAKKA_PROMPT_FILE` の値も書き、`$SAKKA_PROMPT_FILE` の中身を写して 0 で終わる偽の `claude`・`codex`・`agy` を `$W/fakebin` に置き、依頼のファイル `$W/brief.md`（`## やってほしいこと` の見出しと 1 行）を作る。`SAKKA_AGENT_CMD`・`SAKKA_AGENT_ONESHOT_CMD`・`SAKKA_AGENT` を空にし、`PATH="$W/fakebin:$ROOT/.tools/bin:$PATH"` で、3 つのエージェントのそれぞれについて `sakka write --agent <名前> --no-commit --root . < /dev/null`・`sakka add "セッションに色を付ける" --agent <名前> --yes --no-commit --root .`・`sakka brief "$W/brief.md" --agent <名前> --json --no-commit --root .` を 1 回ずつ実行する（終了コードは問わない） → 偽のエージェントが合わせて 9 回起動している。どの回も、引数 1 つのバイト数は 16384 以下で、`SAKKA_PROMPT_FILE` の値は写しの `.daihon/sakka/prompts/` の下を指し、その値がその回の引数のどれかの中にある。`write` と `brief` の回に写した指示のファイルは、131072 バイトより大きく、`pad-2000` がある。どの回の引数にも `daihon check` と `daihon approve` が無い。9 回のあと、写しの `.daihon/sakka/prompts/` の下にファイルが残っていない
  - covers: r1, r2, r3, r4
  - title: 台本が大きくても、既定の起動の引数は小さく、全文はファイルで渡る

### Step 2: 自分で決めたテンプレートは今までどおりで、大きすぎるときは止まる
- [auto] s2-c1: リポジトリのルートで s1-c1 と同じふくらませた写しを作り、`$W/started.txt` に 1 行書くだけの代役 `$W/agent.sh` を作る。`PATH="$ROOT/.tools/bin:$PATH"` で、`SAKKA_AGENT_CMD="sh $W/agent.sh {prompt}" sakka write --no-commit --root . < /dev/null`、`SAKKA_AGENT_CMD="sh $W/agent.sh" sakka write --no-commit --root . < /dev/null`（差し込みの無いテンプレート）、`SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh {prompt}" sakka brief "$W/brief.md" --json --no-commit --root .` を 1 回ずつ実行し、それぞれ `echo "exit=$?"` と出力（標準出力と標準エラー）を残す → 3 回とも `exit=` のあとが 0 でなく、`$W/started.txt` ができていない（代役は起動していない）。3 回の出力のどれにも、`{prompt_file}` と `{kickoff}` が同じ 1 行の中にある
  - covers: r6
  - title: 自分で決めた起動で全文が大きすぎるときは、どの OS でも起動する前に止まって書き方が出る
- [auto] s2-c2: リポジトリのルートで、ふくらませない見本の写し（git の commit を 1 つ作ったもの）を `$W/app` に作り、受け取った引数の数と最後の引数を `$W/argc-<回>.txt`・`$W/last-<回>.txt` に書き、`$SAKKA_PROMPT_FILE` の中身を `$W/prompt-<回>.txt` に写す代役 `$W/agent.sh` を作る。`PATH="$ROOT/.tools/bin:$PATH"` で、`SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh {prompt}" sakka add "セッションに色を付ける" --yes --no-commit --root .` と、`SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" sakka add "セッションに色を付ける" --yes --no-commit --root .`（差し込みの無いテンプレート）を 1 回ずつ実行する（終了コードは問わない） → 代役が 2 回起動している。どちらの回も、受け取った引数の数が 1 で、最後の引数が 200 バイト以上あり、`cmp` で比べると最後の引数がその回に写した指示のファイルの中身と同じ
  - covers: r5
  - title: 自分で決めた起動は、大きすぎなければ今までどおり全文を引数で受け取れる

### Step 3: 大きさを見るテストが、上限に近づくと落ちる
- [auto] s3-c1: リポジトリのルートで `Sakka/` の中で `cargo test --locked arg_size` を実行し、続けて `W=$(mktemp -d)` に `Sakka/` を `target/` を除いて写し、写しの `src/agent.rs` の中の `{kickoff}` を全部 `{prompt}` に置き換えてから、写しの中で `CARGO_TARGET_DIR="$W/target" cargo test --locked arg_size` を実行する → 1 つ目は終了コード 0 で、出力の `test result: ok` の行のどれかが 1 以上の `passed` を持つ。2 つ目は終了コードが 0 でなく、出力に名前に `arg_size` を含むテストの `FAILED` の行がある
  - covers: r8
  - title: Sakka のテストに、引数が大きくなると落ちる確かめがある

### Step 4: 置き場が今の決まりとぶつからない
- [auto] s4-c1: リポジトリのルートで、ふくらませない見本の写し（git の commit を 1 つ作ったもの）を `$W/app` に作り、`PATH="$ROOT/.tools/bin:$PATH" daihon validate` の警告の件数を控える。起動されたときに、`.kantoku/sakka-writing.json` が在るかと `SAKKA_PROMPT_FILE` の値を `$W/seen.txt` に書き、一覧の `### セッション` の行の直後に ``- `session-rename` [P3] @solo-dev: セッションの名前を後から変える`` を足して 0 で終わる偽の `claude` を `$W/fakebin` に置く。`SAKKA_AGENT_ONESHOT_CMD` を空にして `PATH="$W/fakebin:$ROOT/.tools/bin:$PATH" sakka brief "$W/brief.md" --agent claude --json --root . > "$W/out.json"` を実行し、続けて `sakka sessions --json --root .`・`daihon validate`・`git show --name-only --format= HEAD`・`git ls-files .daihon` を実行する → `$W/seen.txt` に、印が在ったことと、写しの `.daihon/sakka/prompts/` の下のファイルの場所がある。`.kantoku/sakka-writing.json` は終わったあと無い。`sakka sessions --json` の `.sessions` は 1 個で、その `session` が `out.json` の `.session` と同じ。`daihon validate` のエラーは 0 で、警告の件数は控えと同じ。HEAD の変えたファイルに `.daihon/` で始まるものが無く、`git ls-files .daihon` の出力は空。写しの `.daihon/sakka/prompts/` の下にファイルが残っていない
  - covers: r2, r7
  - title: 指示のファイルの置き場は、書いている印・問答の記録・形式チェック・commit とぶつからない
- [auto] s4-c2: リポジトリのルートで、ふくらませない見本の写し（git の commit を 1 つ作ったもの）を `$W/app` に作り、依頼のファイル `$W/brief.md` を作る。偽の `claude` を `$W/fakebin` に置く: 環境変数 `FAKE_ROLE` が `hang` なら、`SAKKA_PROMPT_FILE` の値を `$W/left-path` に、自分のプロセス番号を `$W/agent-pid` に書いて `sleep 120` する。`noop` なら何もせず 0 で終わる。それ以外なら、一覧の `### セッション` の行の直後に ``- `session-rename` [P3] @solo-dev: セッションの名前を後から変える`` を足して 0 で終わる。`SAKKA_AGENT_CMD`・`SAKKA_AGENT_ONESHOT_CMD`・`SAKKA_AGENT` を空にし、`PATH="$W/fakebin:$ROOT/.tools/bin:$PATH"` で `FAKE_ROLE=hang sakka brief "$W/brief.md" --agent claude --json --root . > /dev/null 2>&1 & S=$!` と起動し、`$W/left-path` ができるまで 30 秒まで待ってから、`kill -9 $S` と `kill -9 "$(cat "$W/agent-pid")"` で止め、`$W/left-path` の指すファイルが在るかを控える。続けて `FAKE_ROLE=noop sakka write --agent claude --no-commit --root . < /dev/null` と `sakka brief "$W/brief.md" --agent claude --json --root . > "$W/out.json"` を 1 回ずつ実行して、それぞれ `echo "exit=$?"` を残し、`git show --name-only --format= HEAD` と `git ls-files .daihon` を実行する → `$W/left-path` の値は写しの `.daihon/sakka/prompts/` の下を指し、止めた直後はそのファイルが在った。続けた 2 回は、どちらも `exit=0`。HEAD の変えたファイルに `daihon/scenarios.md` があり、`.daihon/` で始まるものが無く、`git ls-files .daihon` の出力は空。2 回のあと、`$W/left-path` の指すファイルは無く、写しの `.daihon/sakka/prompts/` の下にファイルが残っていない
  - covers: r10
  - title: 途中で止められた回の指示のファイルは、次の回を止めず、commit に入らず、片づく
- [auto] s4-c3: リポジトリのルートで s4-c2 と同じ写しと偽の `claude` を作り、偽の `claude` に、`FAKE_ROLE` が `wait` なら `SAKKA_PROMPT_FILE` の値を `$W/a-path` に書き、`$W/go` ができるまで 60 秒まで待ってから、`$SAKKA_PROMPT_FILE` が在って空でなければ `$W/a-seen` に `present` と書いて 0 で終わる動きを足す。`FAKE_ROLE=wait sakka brief "$W/brief.md" --agent claude --json --no-commit --root . > /dev/null 2>&1 & A=$!` と起動し、`$W/a-path` ができるまで 30 秒まで待つ。そのあいだに `FAKE_ROLE=noop sakka write --agent claude --no-commit --root . < /dev/null` を終わりまで実行してから `touch "$W/go"` とし、`wait $A` で 1 つ目の終わりを待つ → `$W/a-path` の値は写しの `.daihon/sakka/prompts/` の下を指し、`$W/a-seen` の中身が `present`。1 つ目が終わったあと、写しの `.daihon/sakka/prompts/` の下にファイルが残っていない
  - covers: r10
  - title: 片づけは、動いている別の Sakka の指示のファイルを消さない

### Step 5: README と、本物のエージェントでの起動
- [auto] s5-c2: リポジトリのルートで `Sakka/README.md` と `Sakka/README.ja.md` を読む → どちらにも `{prompt_file}`・`{kickoff}`・`131072`・`.daihon/sakka/prompts` がある。`Sakka/README.md` に `codex` と `agy` と `not verified`（大文字と小文字は区別しない）がそろって出る行があり、`Sakka/README.ja.md` に `codex` と `agy` と `確かめていない` がそろって出る行がある。`Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r9
  - title: README に、指示をファイルで渡すことと、大きさの上限と、確かめていない所が書いてある
- [manual:x-real-agent] s5-c1: 本物の Claude Code にサインインした自分の端末で、見本を写した試し用のプロジェクトで `sakka write --agent claude` を打つ（フォルダの信頼の確認は自分で答える） → 指示のファイルを読むための許しの確認が出ずに、Claude Code が Sakka として、今の台本で先に知らせることを見せて、何をしたいかを聞いてくる
  - covers: r1, r3
  - spike: agent-read-prompt-file
  - title: 本物の Claude Code が、ファイルの指示を読んで Sakka として話し始める
  - steps: 見本を写したフォルダで sakka write --agent claude を打つ, フォルダの信頼の確認だけ自分で答える, 最初の返事を読む
  - ok: ほかの確認が出ずに、Sakka として台本の様子を知らせ、何をしたいかを聞いてくる

## メモ
- 2026-12-10: Gekidan の Issue #91 を直す行（とりまとめ役の依頼。オーナーの言葉は本人の言葉で、とりまとめ役が取り次いだ）。オーナーの言葉:「(1) Sakka が、Linux でエージェントを起こせません。」「理由: 「エージェントのコマンド `sh` を起動できません: Argument list too long (os error 7)」。Linux は、引数 1 つが 131072 バイト以上だと起動を断ります。Sakka は指示の全文を 1 つの引数で渡していて、見本の台本でも、dev で 135097 バイト、v0.2.0 で 131524 バイトあります」「2) Sakka の、指示の渡し方を直す。形は Sakka に書いてもらってください。希望は 3 つです。どの OS でも、指示の全文を 1 つの引数に載せない。エージェントごとに違う近道に頼らない（claude・codex・agy で同じ考え方）。台本が大きくなっても同じ形で動く。エージェントの CLI が実際にどう受け取れるかは、手元で確かめてから決めてください。」「3) 再発を止めるチェックを足す: …指示の大きさが上限に近づいたら落ちるテスト。」
- **形**（Sakka の判断。とりまとめ役の読みと同じ）: 全文はプロジェクトの中のファイル、引数は短い文。いまの `{prompt_file}`・`{kickoff}` の考え方を既定のテンプレートにする。標準入力にしなかったのは、対話の起動では標準入力が端末につながっていて使えず、agy では形が違う（1 行 1 つの JSON）ため（とりまとめ役が 12/10 にヘルプで確かめた事実）。claude の `--append-system-prompt` のような、エージェント固有の口にも頼らない（オーナーの 2 つ目の希望）。環境変数に全文を載せる形も、引数 1 つと同じ上限があるので取らない。
- **置き場をプロジェクトの中にした理由**: プロジェクトの外の一時の場所のファイルを読ませると、エージェントが許しの確認を出すことがある（とりまとめ役の気づき）。実行時ディレクトリ（`.daihon/`）は git に入れない置き場で、台本の準備で `.gitignore` に足される（write-no-leftovers）。中身には台本が入るが、台本はもともとリポジトリにあるもの。終わったら消すので、無視の設定が無いリポジトリでも残らない。
- **先行調査** agent-read-prompt-file を先に回す（`third-party-app`: claude・codex・agy の CLI が、ファイルを読んで従うかに頼るため）。長いファイルを読む道具に 1 回あたりの上限があるので、「最後まで読むか」を合言葉で確かめる。短い文の言い回しは、先行調査で通った文をもとに作る側が決める。
- **codex と agy は仮決め**（オーナーの答えの Q2。とりまとめ役がお勧めのとおりに仮に決め、オーナーが追認した。2026-12-10「そのままでかまいません」）: この機械ではサインインしていないので本物で試せない。claude で確かめたら条件つき可として作り始め、codex・agy の既定は同じ形（ファイルと短い文）にして、README に確かめていないと書く（r9）。サインインして試せたら、先行調査を出し直すか、この行に人の確認を足す。
- **大きすぎる自分のテンプレートは、どの OS でも止める**（r6。オーナーの答えの Q1。とりまとめ役がお勧めのとおりに仮に決め、オーナーが追認した。2026-12-10「そのままでかまいません」）。macOS では起動できる大きさでも止めるのは、同じ台本が Linux では動かない、を手元で先に知るため。線は Linux の引数 1 つの上限（終わりの 1 バイトを含めて 131072 バイト。文字列が 131072 バイト以上なら断られる）。あとで変えやすいように、線と止めるかどうかは 1 か所で持つ作りにする（たとえば、止めずに注意だけ出す形にも戻せるように）。引数と環境変数の合計の上限は、既定の起動では遠いので見ない。
- **`SAKKA_AGENT_CMD` の決まりは変えない**（前からのオーナーの言葉）。`{prompt}` の意味、差し込みの無いときに全文を最後に足すこと（write-no-leftovers の r7・s3-c1 が守っている）は今までのまま。変わるのは、`{prompt_file}` と `SAKKA_PROMPT_FILE` の指す場所（一時の場所から `.daihon/sakka/prompts/` へ）と、1 回きりでも `{kickoff}` が空でなくなること。どちらも決まりの文（ファイルの場所、最初に送る短い依頼）の中の変化と読む。とりまとめ役の `<スクリプト> {prompt_file} {kickoff}` の形は、そのまま動く。
- **前からあるチェックとの関わり**:
  - write-no-leftovers の s3-c1 は、台本の無いプロジェクトで、差し込みの無いテンプレートの `sakka write` を見る。台本の無いときの指示の全文は、スキルと形式の仕様だけで 13 万バイトに近く、131072 バイト以上なら r6 で止まって s3-c1 が落ちる。作る側は、s3-c1 に合わせて r6 を変えず、落ちたら詰まり（台本の側）として報告する（Sakka が s3-c1 の文を `sakka add` などの小さい指示で見る形に直す）。とりまとめ役が先に `sakka prompt` の大きさを測れると、修正ループの前に分かる。
  - sakka-in-agent の s2-c2 と sakka-answer の同じ形のチェックは、2000 文字を超える引数を除いて引数を見ている。既定の起動の引数が短くなっても、r3（短い文に `daihon check`・`daihon approve` を入れない）で通る。`plan` の語も短い文に入れない。
  - `SAKKA_PROMPT_FILE` の中身を写して見るチェック（gekidan-ask・gekidan-answer・inside-run-mark・persona-keep-approved・sakka-agent-mark・sakka-answer・sakka-in-agent）は、エージェントが動いているあいだファイルがあるので、置き場が変わっても通る。
- **大きさのテスト**（r8・s3-c1）: 上限をテストの中の決まった数で持つので、macOS でも落ちる。線は 16384 バイト（上限の 8 分の 1）。既定の起動は短い文とファイルの場所だけなので、ふつうは数百バイトで、線に近づくのは誤って全文を載せたときだけ。s3-c1 は、既定のテンプレートを `{prompt}` に戻した写しでテストが落ちることで、テストが本当に効くことを見る（テストを `tests/` に置くのは、`src/agent.rs` の置き換えでテスト自身が変わらないため）。
- **Kantoku にも同じ形がある**（とりまとめ役が調べた事実: 開発役・先行調査・稽古・強いモデル・調べ役の起動で、指示の全文を 1 つの引数で渡している）。この行では書かない（v0.2.1 に入れるかはオーナーが決める。とりまとめ役が別の Issue にする）。この行の考え方（全文は実行時ディレクトリの下のファイル、引数は短い文、終わったら消す）は、Kantoku でも同じに使える（置き場は `.kantoku/` の下など）。gekidan は、ファイルの場所で渡していて問題なし。
- **直す前のコードで落ちるか**（オーナーの決まり）: s1-c1 は全文が引数に載るので落ちる。s2-c1 は、今は起動してしまう（macOS では上限が無い）ので落ちる。s3-c1 は `arg_size` のテストが無いので落ちる。s4-c1 は、指示のファイルが一時の場所にあるので落ちる。s5-c2 は README に当たる文が無いので落ちる。s2-c2 は今までの決まりを壊さないことを見る守りのチェックで、直す前でも通るのが正しい。
- s5-c1 は人の確認（`x-real-agent`: 本物のエージェントにサインインした端末で、対話の中身まで見るため。試すモデルは信頼や許しの確認に答えないので、最後まで見られない）。先行調査の p4 と同じ操作なので `spike:` でつないだ。人が通せば、先行調査が条件つき可なら、同じ記録で可に上がる。
- 再実行用スクリプトは macOS にしかないコマンドに頼らない（portable-scripts の決まり）。バイト数は `wc -c` で数える。
- after は ci-catch-failure（オーナーの順）と先行調査。P1 はオーナーが v0.2.1 に入れると決めたため。
- 2026-12-10 昼: オーナーが確かめてほしいこと 3 つ（本人の言葉。とりまとめ役が取り次いだ）:「指示のファイルは約 135KB・1700 行あります。エージェントの「読む道具」には大きさの上限があるので、途中までしか読まれないおそれがあります。ファイルの最後のほうに置いた印を、エージェントが言えるかで確かめてください。読みきれないなら、分けて置く形（スキル、今回やること、形式の仕様）を案にしてください。」「スキルに従う強さが、今の形（システムの指示に足す）と変わらないか。同じ頼みで、台本の書き方が崩れないかを見てください。」「一時のファイルが、commit に入らないこと、終わったら消えること、途中で落ちても次の回の邪魔にならないこと。」振り分け:
  - 1 つ目と 2 つ目は、エージェントの CLI の挙動なので先行調査に足した（読みきれたかの記録は p5 と試し方、従う強さの比べは p6、分けて置く形とスキルだけシステムの指示に載せる形は「不可のとき」）。
  - 3 つ目は Sakka の作りなので、この行で見る。commit に入らない → r7（s4-c1）と r10（s4-c2）。終わったら消える → r2（s1-c1・s4-c1・s4-c3）。途中で落ちても → r10（s4-c2・s4-c3）。
  - r10 の「動いている別の Sakka の回のファイルは消さない」は、Sakka が同じプロジェクトで同時に動くことがあるため（sakka-writing-mark の r2 が、ほかの Sakka が置き直した印を消さないのと同じ考え）。どう見分けるか（ファイルの名前にプロセス番号を入れる、など）は作る側が決める。
  - s4-c2・s4-c3 は、直す前は指示のファイルが一時の場所にあるので、`.daihon/sakka/prompts/` を指すという期待で落ちる。

## 変更の要約
- 2026-12-10: 指示をファイルで渡し、引数を小さく保つことと、大きすぎる起動を止める確かめを書いた
- 2026-12-10: 途中で止められても指示のファイルが邪魔にならず片づく確かめを足した
