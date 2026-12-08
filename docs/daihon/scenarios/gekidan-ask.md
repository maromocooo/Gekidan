---
id: gekidan-ask
---

## 概要
いまは、やりたいことを開発に乗せるのに、Sakka で台本を書かせ、質問が残っていないか・ペルソナの承認が要らないかを読み、Kantoku の順番待ちに入れる、という 3 つの道具の打ち分けが要る。
オーナーの言葉（12/6 昼）「頼む: やりたいことを文で渡すと、台本が書かれ、開発の順番待ちに入り、作られる。足りない情報は質問として返ってくる。」「人もエージェントも使える（コマンドと --json）。」「sakka・kantoku・daihon のコマンドは、そのまま残す。入口は、その上に載せる薄い扉にする。」
この行では、入口の道具に「頼む」を足す。登録したプロジェクトとやりたいことの文を渡すと、Sakka が 1 回で 1 行と詳細まで書き（Q34）、質問が残らず、承認待ちのペルソナも無ければ、すぐ順番待ちに入る（Q33）。返事には、足した行と変えた行が 1 行ずつ必ず出て、あとから読んで止められる（Q33）。設定で「読んでから入れる」に切り替えられる。修正ループの中のエージェントが、自分で次の仕事を増やせないよう、目印のある所からは受け付けない（オーナーの足し）。
デーモンが回しているあいだに頼まれたときに預かる形は、次の gekidan-ask-hold で足す。

## 要件
- r1: `gekidan ask <プロジェクトの名前> <文>` で頼める。文は、引数の代わりに `--file <ファイル>` か、`-`（標準入力）でも渡せる。登録していない名前、空の文は、理由を出して 0 でない終了コードで断る
- r2: 入口は、文を依頼のファイル（見出しに `やってほしいこと` を含む `## ` 見出しの下に文）にして、`sakka brief --json` を登録した場所で 1 回呼ぶ。依頼のファイルには、1 行のあとに詳細（要件・手順・チェック）まで書くよう頼む文が入る（Q34）
- r3: `sakka brief` の結果で、質問が残らず（`questions` が空）、承認が要るペルソナも無い（`approvals` が空）なら、今回の差分のうち足した・変えたシナリオ（`changes` の行のうち `+ ` か `~ ` で始まり、次の語がシナリオの id のもの）を、1 つずつ `kantoku fix --enqueue <シナリオ> --root <場所>` で順番待ちに入れる（Q33）
- r4: 質問が残ったとき、承認が要るペルソナがあるとき、`kantoku fix --enqueue` が断ったときは、そのシナリオを入れず、入れなかった理由（質問が残っている、承認待ちのペルソナ、`kantoku` が出した理由）を返す
- r5: 設定ファイル `<登録の置き場>/config.json` の `enqueue` が `review` のときは、r3 に当たっても順番待ちに入れず、「読んでから入れる」設定であることと、入れるときに打つ `kantoku fix --enqueue <シナリオ> --root <場所>` を返す。`enqueue` が無い・`now` のときは r3 のとおり入れる（既定は「すぐ入れる」。Q33）
- r6: 返事に、足した行と変えた行（`sakka brief` の `changes`）が 1 行ずつ必ず出る。あわせて、質問（id・問い・お勧め）と答えるコマンド（`gekidan answer` と問答の id）、承認が要るペルソナと人が自分の端末で打つ `daihon approve persona <id>`、順番待ちに入れたものと入れなかったもの（理由つき）、そのプロジェクトをデーモンが回しているか（回していなければ、回すコマンド `kantoku auto-fix --enable --root <場所>` か、手で回すコマンド `kantoku fix --root <場所>`）が出る
- r7: `--json` を付けると、標準出力は 1 つの JSON のオブジェクトだけで、`ok`・`project`・`session`・`changes`・`questions`・`approvals`・`enqueued`（入れたシナリオの id の配列）・`not_enqueued`（1 つずつ `scenario`・`reason`）・`commit`・`daemon`（`auto_fix`: デーモンがそのプロジェクトを回しているか）がある。`sakka brief` が書けなかった（`ok` が `false`）ときは、入口の `ok` も `false` で、何も順番待ちに入れず、0 でない終了コードで終わる
- r8: 環境に目印 `DAIHON_AGENT`（空でない値）があるときは、`sakka` も `kantoku` も呼ばずに、`DAIHON_AGENT` を含む理由を出して 0 でない終了コードで断る（オーナーの足し。作っている途中のエージェントが自分で次の仕事を増やせないように）。inside-run-mark で、断るのは中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときだけに変わる（12/7 のオーナーの答え）
- r9: 入口は台本のファイルを自分で読み書きしない（3 つの道具のコマンドを呼ぶだけ。gekidan-status の r8 と同じ）。承認と人の確認を記録する口は持たない
- r10: Gekidan の README（英語と日本語）の入口の節に、`gekidan ask`、文の渡し方（`--file`・`-`）、すぐ順番待ちに入る条件、`config.json` の `enqueue`（`now`・`review`）、目印のある所からは断ることが書いてある。Quick start の最初のコードブロックは変えない。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 頼むと 1 行と詳細が書かれ、順番待ちに入る
- [auto] s1-c1: リポジトリのルートで、次の準備（以下「準備 G」）をする。gekidan は、ビルドする前に置き場をリポジトリのルートの `.tmp/gekidan-target` に決めて、そこでビルドする（ルートの `target` には書かない）。`ROOT=$(pwd); export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"; scripts/build-gekidan.sh && G="$(scripts/tools-dir.sh)/gekidan"; D=$(mktemp -d); export GEKIDAN_HOME="$D/home" KANTOKU_STATE_DIR="$D/ks" KANTOKU_DB_PATH="$D/k.db" PATH="$ROOT/.tools/bin:$PATH"`。`cp -R Daihon/examples/v2 "$D/app" && cd "$D/app" && git init -q -b dev && git config user.name t && git config user.email t@example.invalid && printf '.daihon/\n.kantoku/\n' > .gitignore && git add -A && git commit -qm base` のあと、`"$G" project add "$D/app" --name app` を実行する。代役のエージェント `$D/agent.sh` を作る。代役は、起動のたびに `$D/calls` に 1 行足し、`$SAKKA_PROMPT_FILE` を `$D/prompt.txt` に写し、`DAIHON_AGENT` の値を `$D/mark.txt` に書き、一覧 `daihon/scenarios.md` の `### セッション` の行の直後に ``- `session-rename` [P3] @solo-dev: セッションの名前を後から変える`` を足し、詳細 `daihon/scenarios/session-rename.md`（`## 概要` に 1 行、`## 要件` に `r1` を 1 つ、`## ステップ` に `r1` を覆う `[auto]` のチェック 1 つ。形式チェックが通るもの）を書く。準備 G のあと、目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい rename-5b2" --json > "$D/out.json"; echo "exit=$?"` を実行し、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `exit=0`。`out.json` は JSON として読め、`.ok` が `true`、`.project` が `app`、`.changes` に `+ session-rename` で始まる要素があり、`.questions` と `.approvals` が空の配列、`.enqueued` が `["session-rename"]`、`.daemon.auto_fix` が `false`。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）。`$D/calls` は 1 行。`$D/prompt.txt` に `rename-5b2` と `やってほしいこと` と `詳細` がある。`$D/mark.txt` が `sakka-agent`
  - covers: r1, r2, r3, r7
  - title: 頼むと台本が書かれ、質問が残らなければすぐ順番待ちに入る
- [auto] s1-c2: リポジトリのルートで、準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と s1-c1 の代役で、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい rename-5b2" > "$D/out.txt"; echo "exit=$?"` を `--json` なしで実行する → `exit=0`。`out.txt` に `+ session-rename` で始まる行と、`session-rename` を順番待ちに入れたことと、`kantoku auto-fix --enable` がある
  - covers: r6
  - title: 人が読む返事に、足した行と、入れたことと、デーモンを回すコマンドが出る
- [auto] s1-c3: リポジトリのルートで、準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と s1-c1 の代役で、`printf 'セッションの名前を後から変えたい stdin-8e4\n' | SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app - --json > "$D/out1.json"` を実行する。続けて `git -C "$D/app" reset -q --hard HEAD~1` で 1 つ前に戻してから、`printf 'セッションの名前を後から変えたい file-3c9\n' > "$D/ask.txt"` を作り、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app --file "$D/ask.txt" --json > "$D/out2.json"` を実行する（`$D/prompt.txt` は 2 回目のもの。1 回目のあとに `cp "$D/prompt.txt" "$D/prompt1.txt"` で控える） → `prompt1.txt` に `stdin-8e4` があり、`$D/prompt.txt` に `file-3c9` がある。`out1.json` と `out2.json` の `.ok` がどちらも `true`
  - covers: r1
  - title: 文は標準入力やファイルからも渡せる

### Step 2: 入れないときは、理由と次にすることが返る
- [auto] s2-c1: リポジトリのルートで準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、代役を s1-c1 の動きに加えて、標準出力に情報文字列 `sakka-questions` のコードの囲みで、`question` が `名前に使える文字を絞りますか？`（`recommend` と `reason` つき）の 1 つを出すものにして、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` と、同じ代役で `--json` なしの `"$G" ask app "セッションの名前を後から変えたい" > "$D/out.txt"` を実行する（2 回目の前に `git -C "$D/app" reset -q --hard HEAD~1` で戻す）。`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `out.json` の `.questions` が 1 個で、問いが `名前に使える文字を絞りますか？`。`.enqueued` が空の配列。`.not_enqueued` に、`scenario` が `session-rename` で、`reason` に `質問` がある要素がある。`q.json` に `session-rename` の項目が無い。`out.txt` に `名前に使える文字を絞りますか？` と `gekidan answer app` があり、その行か次の行に問答の id がある
  - covers: r4, r6
  - title: 質問が残ったら順番待ちに入れず、質問と答えるコマンドが返る
- [auto] s2-c2: リポジトリのルートで準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、代役を、`daihon/personas/night-dev.md`（front matter に `id: night-dev` と `name: 夜に作業する人`、`## 人物像`・`## 目的`・`## 前提知識` に 1 行ずつ）を作り、一覧の `### セッション` の行の直後に ``- `night-backup` [P2] @night-dev: 夜のうちにセッションを書き出しておく`` を足し、その詳細（s1-c1 と同じ形）を書くものにして、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "夜のうちに書き出したい" --json > "$D/out.json"` と `kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `.approvals` に `daihon approve persona night-dev` を含む要素がある。`.enqueued` が空の配列で、`.not_enqueued` に `scenario` が `night-backup` で `reason` に `night-dev` がある要素がある。`q.json` に `night-backup` の項目が無い
  - covers: r4, r6
  - title: 承認の要るペルソナがあれば入れず、人が打つ承認のコマンドが返る
- [auto] s2-c3: リポジトリのルートで準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、代役を s1-c1 と同じにするが、足す行の直下に補助行 `  - after: session-handoff`（見本の状態で落ちているシナリオ）を付けるものにして、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` を実行する → `.ok` が `true`、`.questions` と `.approvals` は空。`.enqueued` が空の配列で、`.not_enqueued` に `scenario` が `session-rename` で `reason` に `session-handoff` がある要素がある
  - covers: r4
  - title: kantoku が順番待ちに入れられないと断ったら、その理由が返る
- [auto] s2-c4: リポジトリのルートで準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、代役を、一覧の `### セッション` の行の直後に ``- `session-broken` P1 solo-dev セッションを壊す`` という形の合わない 1 行を足すだけのものにして、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "壊れた行を書く" --json > "$D/out.json"; echo "exit=$?"` と `kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `exit=` のあとが 0 でない。`.ok` が `false`、`.enqueued` が空の配列。`q.json` に `session-broken` の項目が無い
  - covers: r7
  - title: 台本が書けなかったら、何も順番待ちに入れずに失敗と分かる

### Step 3: 読んでから入れる設定
- [auto] s3-c1: リポジトリのルートで準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、`mkdir -p "$GEKIDAN_HOME" && printf '{"enqueue":"review"}\n' > "$GEKIDAN_HOME/config.json"` を書いてから、s1-c1 の代役で `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"` と、`git -C "$D/app" reset -q --hard HEAD~1` で戻したあと `--json` なしの同じ頼み `> "$D/out.txt"` と、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `out.json` の `.changes` に `+ session-rename` で始まる要素があり、`.enqueued` が空の配列、`.not_enqueued` に `scenario` が `session-rename` で `reason` に `読んで` がある要素がある。`q.json` に `session-rename` の項目が無い。`out.txt` に `+ session-rename` で始まる行と `kantoku fix --enqueue session-rename` がある
  - covers: r5, r6
  - title: 「読んでから入れる」設定では、足した行と入れるコマンドだけが返る

### Step 4: 目印のある所からは受け付けない
- [auto] s4-c1: リポジトリのルートで準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と s1-c1 の代役で、`git -C "$D/app" rev-parse HEAD` を控え、偽の `kantoku` と偽の `sakka`（呼ばれたら `$D/tool-called` に 1 行足して終了コード 3 で終わる）を `$D/bin` に置いて、`PATH="$D/bin:$PATH"` で `DAIHON_AGENT=kantoku-developer GEKIDAN_INSIDE_RUN=kantoku-fix "$G" ask app "頼み"`・`DAIHON_AGENT=sakka-agent GEKIDAN_INSIDE_RUN=sakka "$G" ask app "頼み"`・`DAIHON_AGENT=caller-x GEKIDAN_INSIDE_RUN=sakka "$G" ask app "頼み" --json` をそれぞれ `echo "exit=$?"` つきで実行する（目印と、中から呼ばれた印の両方を付ける）。続けて目印の無いシェルで `"$G" ask nope "頼み"; echo "exit=$?"` と `"$G" ask app ""; echo "exit=$?"` を実行する → 5 回とも `exit=` のあとが 0 でない。印つきの 3 回の出力に、どれも `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` がある。`nope` の回の出力に `nope` がある。`$D/tool-called` と `$D/calls` は無い。`git -C "$D/app" rev-parse HEAD` は控えと同じ
  - covers: r1, r8
  - title: 目印のある所や、知らない名前・空の文の頼みは、道具を呼ばずに断る
- [auto] s4-c2: リポジトリのルートで準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、`git -C "$D/app" status --porcelain` を控え、`"$G" --help` を実行する。代役を、何も変えずに終わるものにして、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "何もしない" --json > "$D/out.json"` を実行し、もう一度 `git -C "$D/app" status --porcelain` を実行する → `--help` のサブコマンドの一覧に `ask` があり、`approve` も `check` も無い。`out.json` の `.changes` と `.enqueued` が空の配列。2 回の `git status --porcelain` の出力が同じ
  - covers: r9
  - title: 変えるものが無い頼みでは何も書き換わらず、入口に記録の口は無い

### Step 5: README
- [auto] s5-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → どちらにも、`gekidan status` を含む節（`## ` 見出しの範囲）に `gekidan ask`・`--file`・`config.json`・`enqueue`・`review`・`DAIHON_AGENT` がある。gekidan-status の s1-c2 と同じく、`scripts/build-tools.sh` を含む最初のコードブロックの中身が commit `0d73000` のものと同じ。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r10
  - title: README に、頼み方と、すぐ入れる・読んでから入れるの設定が書いてある

## メモ
- 2026-12-06（夜。とりまとめ役の依頼で詳細を書いた）。オーナーの言葉は 12/6 昼の依頼と、13 時すぎの答え（Q16・Q33・Q34 と、目印の足し）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **預かる形（Q16 の後半）は別の行 gekidan-ask-hold に分けた**（Sakka の判断）。この行は「頼むと書かれて順番待ちに入る」で閉じ、デーモンが回しているあいだの扱い（`sakka brief` が 75 で断ったとき）はこの行では縛らない。分けた理由: 預かったものを空いたときに書くには、入口が待つ仕組みが要り、確かめ方も別（印のファイルと、待つプロセス）になるため。どちらも Gekidan のリポジトリの直しで、作る順は gekidan-ask → gekidan-ask-hold。
- 入口の形は代理の答えのまま（`gekidan ask <名前> <文>`、`--file`・`-`）。依頼のファイルの見出しは `## 今回やってほしいこと` などを勧める（sakka-in-agent の r2 に合えばよい）。Q34 の「詳細まで書く」は、依頼のファイルに頼む文を入れる形にした（Sakka のスキルは「詳細は着手が近いものだけ」と言うが、頼んだものはすぐ順番待ちに入るので、着手が近いものに当たる。Sakka の読み）。
- 順番待ちに入れるシナリオの選び方（r3）: `sakka brief` の `changes` の行から、`+ ` か `~ ` で始まる行の次の語をシナリオの id として拾う（`+ ペルソナ @…` と、見送り・消した行は拾わない）。入口は台本を読まないので、行の形に頼る。行の形が変わると壊れるので、`sakka brief` の JSON にシナリオの id の配列を足すほうが確か（Sakka の直しになるので、この行では要件にしない。聞きたかったこと）。
- `~` の行（変えたシナリオ）も入れる対象にした。もう作り終わっているシナリオなら `kantoku fix --enqueue` が断り、理由が返る（r4）。
- 「読んでから入れる」の設定の置き場は、登録と同じ `GEKIDAN_HOME` の `config.json` にした（代理の答え）。プロジェクトごとに分けるかは作る側に任せる（チェックは全体の設定だけを見る）。
- **目印（r8）**: 目印があれば値によらず断る形を初版にした（Sakka の判断。代理の答えのお勧めは「`kantoku-developer` と `sakka-agent` の値だけ断り、ほかの値〔秘書など〕は受け付ける」）。理由: Sakka が起動したエージェントの目印は、親に目印があれば親の値を受け継ぐ（sakka-agent-mark）ので、目印を付けた秘書から回した Sakka の中のエージェントは、秘書と同じ値になり、値では見分けられない。断る範囲を広く取るほうが、あとで緩めやすい。秘書は目印なしで呼ぶことになる（オーナーの「エージェントが使うときは目印つき」と合わない。聞きたかったこと）。
- デーモンが回しているかは、`kantoku daemon status --json` の `.auto_fix.repos` に、そのプロジェクトの場所があるかで見る見込み（作る側に任せる）。チェックは、デーモンの状態のフォルダを一時フォルダに向けて、回していない形だけを見る（デーモンを立てない）。
- 入口が呼ぶ `kantoku fix --enqueue` は、目印のある所からは断る（fix-queue-request）が、入口が先に断るので重ならない。
- チェックは代役のエージェント（`sh` の小さなスクリプト）で確かめ、本物のモデルは呼ばない。見本は写して使い、`GEKIDAN_HOME`・`KANTOKU_STATE_DIR`・`KANTOKU_DB_PATH` を一時フォルダに向ける（オーナーの登録とデーモンに触らない）。入口はチェックの中でビルドしてから使う（gekidan-status のメモと同じ）。
- s1-c3・s2-c1・s3-c1 の `git reset --hard HEAD~1` は、一時フォルダの写しの中で、1 回目の頼みで Sakka が commit した台本を戻すため（`kantoku fix --enqueue` で入った順番待ちは `state/` にあり、追跡していないので残る。次の頼みは同じ行を足し直す）。
- 直す前の入口には `ask` が無いので、s1-c1〜s4-c2 は落ちる（s4-c1 は、知らない名前と空の文でも落ちるが、`DAIHON_AGENT` が出力に無いので落ちる）。s5-c1 は当たる文が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、3 つの道具のコマンドを呼ぶだけ）。
- 前提（after）: gekidan-status（入口のクレートと登録）・sakka-in-agent（`sakka brief`）・fix-queue-request（`kantoku fix --enqueue`）・daemon-auto-fix（デーモンが回しているかの表示）。前の一覧の after にあった sakka-busy-refuse は、預かる形を分けた gekidan-ask-hold に移した。
- ほかのシナリオのチェックの文は変えていない。
- 2026-12-07（とりまとめ役の依頼）: オーナーの答え（12/7）で、入口が断るのは「修正ループや Sakka の実行の中から呼ばれた」ことを示す別の印 `GEKIDAN_INSIDE_RUN` があるときだけになり、目印 `DAIHON_AGENT` だけ（秘書など）なら受け付ける（inside-run-mark）。上の「目印（r8）」の初版の形は覆った（終わりのまとめの質問 22 番の答え）。s4-c1 は、目印だけでは断られなくなるので、目印に加えて中から呼ばれた印も付けて打ち、出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` があることを見る形に直した。直す前の入口（目印で断る）でも直したあとの入口（中からの印で断る）でも通る。直した s4-c1 は検証待ちに戻る。上の「入口が呼ぶ `kantoku fix --enqueue` は、目印のある所からは断る」も、inside-run-mark で中からの印のときだけになる。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: 準備 G を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にし、準備 G を呼ぶ行（この詳細の 9 個と、ほかの詳細の行）には「自分用の置き場でビルドする」の一言を足して定義を変えた。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。`G="$(scripts/tools-dir.sh)/gekidan"` は同じ `CARGO_TARGET_DIR` を見るので、作った場所の gekidan を指す。置き場を決まった場所にしたのは、1 回の見張りの中で最初のチェックだけがビルドし、ほかは作り直さずに使えるようにするため（毎回 `mktemp -d` にすると、チェックの数だけビルドが走る）。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-06: 頼むと 1 行と詳細が書かれ、質問が残らなければ順番待ちに入る確かめを書いた
- 2026-12-07: 断られる確かめを、中から呼ばれた印も付けて打つ形にした
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
