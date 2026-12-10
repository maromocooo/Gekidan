---
id: write-no-leftovers
---

## 概要
初めての人が空のリポジトリで Sakka を入れて台本を書くと、台本の変更は自動で commit されるが、台本の準備で一緒にできた無視の設定のファイルと、入れた Sakka のスキルのフォルダが、commit されないまま残る（オーナー。GitHub の Issue #27）。オーナーは「README に 1 行書くか、無視の設定は一緒に commit するかを決めたい」と言っていて、まだ決めていない。
この行では、とりまとめ役のお勧めを仮に採る。台本の準備の一部である無視の設定のファイルは、台本の変更と同じ commit に入れる。ただし、利用者がまだ commit していない変更をそのファイルに持っているときは、利用者の変更まで commit しない。スキルのフォルダは commit に入れず、どうするか（チームで同じスキルを使うなら commit する、各自で入れるなら無視する）を、まだ決まっていないあいだだけ、台本を書いたあとの締めに 1 行で知らせる。

## 要件
- r1: 台本も `.gitignore` も無い git のリポジトリで `sakka write` を打ち、その回に `.gitignore` ができたときは、`.gitignore` も台本の変更と同じ commit に入る
- r2: 対話の前から `.gitignore` があり、commit していない変更が無かったときは、その回に足された行（`.daihon/` など）ごと、`.gitignore` が台本の変更と同じ commit に入る
- r3: 対話の前から `.gitignore` に commit していない変更があったときは、`.gitignore` を commit に入れない（利用者の変更を commit しない）
- r4: そのほかの台本ディレクトリの外のファイルと `state/` は、今までどおり commit に入らない（`.daihon.toml` は sakka-auto-commit の r10 のまま）
- r5: 締めのとき、Sakka のスキルのフォルダ（`.claude/skills/sakka/` か `.agents/skills/sakka/`）が git で追跡も無視もされていなければ、締めに 1 行で、そのフォルダの場所と、どうするか（チームで同じスキルを使うなら commit する、各自で入れるなら `.gitignore` に足す）が出る
- r6: スキルのフォルダが commit 済みか、`.gitignore` で無視されていれば、r5 の行は出ない
- r7: `SAKKA_AGENT_CMD` に `{prompt}` も `{prompt_file}` も無いとき、`sakka write` が起動するコマンドの最後の引数に、指示のファイルを読むように言う短い文（`{kickoff}` と同じ文）が 1 つだけ足され、指示の全文は `SAKKA_PROMPT_FILE` の指すファイルにある（2026-12-10 にオーナーが案 X で決まりを変えた。sakka-prompt-in-file）

## ステップ

### Step 1: 空のリポジトリで書いたあと、残るのはスキルのフォルダだけ
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); W=$ROOT/.tmp/try-leftover; rm -rf "$W" && mkdir -p "$W/app" && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$W/gitconfig" && printf 'daihon init --v2 --project app > /dev/null && cp -R "%s/Daihon/examples/v2/daihon/." daihon/ && rm -rf daihon/state\n' "$ROOT" > "$W/agent.sh" && cd "$W/app" && git init -q` のあと、`PATH="$ROOT/.tools/bin:$PATH" sakka install --target claude --root .` と、`PATH="$ROOT/.tools/bin:$PATH" GIT_CONFIG_GLOBAL="$W/gitconfig" SAKKA_AGENT_CMD="sh $W/agent.sh" sakka write --root . > "$W/out1.txt" 2>&1` を順に実行する（偽の Sakka は、台本の準備のコマンドで `.daihon.toml`・`.gitignore`・雛形を作ってから、見本の台本を写す） → `sakka write` の終了コードが 0。`git ls-tree -r --name-only HEAD` に `.gitignore`・`.daihon.toml`・`daihon/spec.md` があり、`.claude/` で始まるものと `daihon/state/` で始まるものは無い。`git status --short --untracked-files=all` に出る行は、どれも `.claude/` で始まるファイル。`out1.txt` に、`.claude/skills/sakka` と `commit` と `.gitignore` を 1 行に含む行がある
  - covers: r1, r4, r5
  - title: 空のリポジトリで書いたあと、無視の設定も commit され、スキルのフォルダの扱いが出る
- [auto] s1-c2: 続けて `W=$ROOT/.tmp/try-leftover` の `app` で、`printf '.claude/\n' >> .gitignore && git add .gitignore && GIT_CONFIG_GLOBAL="$W/gitconfig" git commit -qm ignore-skill` と `perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > "$W/new.md"` のあと、`PATH="$ROOT/.tools/bin:$PATH" GIT_CONFIG_GLOBAL="$W/gitconfig" SAKKA_AGENT_CMD="sh -c 'cp $W/new.md daihon/scenarios.md'" sakka write --root . > "$W/out2.txt" 2>&1` を実行する（スキルのフォルダを無視に足してから、一覧に 1 行足すだけの偽の Sakka） → `sakka write` の終了コードが 0 で、`git log -1 --format=%s` が `sakka:` で始まって `session-rename` を含み、`out2.txt` に `.claude/skills/sakka` を含む行が無い
  - covers: r6
  - title: スキルのフォルダの扱いを決めたあとは、その行が出ない

### Step 2: もとからある無視の設定
- [auto] s2-c1: リポジトリのルートで `ROOT=$(pwd); W=$ROOT/.tmp/try-leftover-dirty; rm -rf "$W" && mkdir -p "$W/app" && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > "$W/gitconfig" && printf 'daihon init --v2 --project app > /dev/null && cp -R "%s/Daihon/examples/v2/daihon/." daihon/ && rm -rf daihon/state\n' "$ROOT" > "$W/agent.sh" && cd "$W/app" && git init -q && printf 'target/\n' > .gitignore && git add .gitignore && GIT_CONFIG_GLOBAL="$W/gitconfig" git commit -qm base && printf '*.log\n' >> .gitignore` のあと（最後の 1 行は、利用者がまだ commit していない変更）、`PATH="$ROOT/.tools/bin:$PATH" GIT_CONFIG_GLOBAL="$W/gitconfig" SAKKA_AGENT_CMD="sh $W/agent.sh" sakka write --root .` を実行し、続けて `git show --name-only --format= HEAD` と `git diff .gitignore` を実行する → `sakka write` の終了コードが 0 で、`git show` の出力に `daihon/spec.md` があり、`.gitignore` が無い。`git diff` の出力に `+*.log` の行がある（利用者の変更は commit されずに残っている）
  - covers: r3
  - title: 無視の設定に利用者の変更があれば、それは commit しない
- [auto] s2-c2: リポジトリのルートで、s2-c1 と同じ手順を `W=$ROOT/.tmp/try-leftover-clean` で、最後の `printf '*.log\n' >> .gitignore` を除いて行い（無視の設定は commit 済みで、変更は無い）、同じ `sakka write` を実行し、続けて `git show --name-only --format= HEAD`・`git show HEAD:.gitignore`・`git status --short .gitignore` を実行する → `sakka write` の終了コードが 0 で、1 つ目の出力に `.gitignore` と `daihon/spec.md` があり、2 つ目の出力に `target/` と `.daihon/` の行があり、3 つ目は何も出さない
  - covers: r2
  - title: 無視の設定に利用者の変更が無ければ、足した行ごと commit される

### Step 3: エージェントのコマンドの差し込み方は変わらない
- [auto] s3-c1: リポジトリのルートで `ROOT=$(pwd); W=$ROOT/.tmp/try-agent-args; rm -rf "$W" && mkdir -p "$W/app" && printf '%s\n' 'echo "$#" > ../argc.txt' 'for a; do last=$a; done' 'printf %s "$last" > ../last.txt' 'printf %s "$SAKKA_PROMPT_FILE" > ../path.txt' 'cp "$SAKKA_PROMPT_FILE" ../prompt.txt' > "$W/args.sh" && cd "$W/app" && git init -q` のあと、`PATH="$ROOT/.tools/bin:$PATH" SAKKA_AGENT_CMD="sh $W/args.sh" sakka write --root . > "$W/out.txt" 2>&1` を実行する（`{prompt}` も `{prompt_file}` も無いコマンドで、受け取った引数の数と最後の引数と、プロンプトのファイルの場所と中身を書き出すだけの偽の Sakka） → `$W/argc.txt` の中身が `1` で、`$W/last.txt` は空でなく 16384 バイト以下で、`$W/path.txt` の文字列を含む。`$W/prompt.txt` は 100000 バイトより大きい（全文はファイルにある）
  - covers: r7
  - title: 差し込みの無いコマンドの最後の引数に、指示のファイルを読むように言う短い文が渡る

## メモ
- 2026-12-05（朝）: オーナーの 12/4 21 時半ごろの報告から書いた（とりまとめ役の依頼。6 つの Issue の分け方は fix-cwd-and-next のメモ）。オーナーの言葉:
  - 「sakka write のあと、.claude/ と .gitignore が未追跡で残る。README に 1 行書くか、.gitignore は一緒に commit するかを決めたい。」
- 仮決め（オーナーに確かめる。聞きたかったこと）: `.gitignore` は commit に入れ（r1〜r3）、`.claude/` は入れずに締めに 1 行で知らせる（r5・r6）。とりまとめ役のお勧めの 2 つを両方採った形。オーナーが「README に 1 行書く」だけを選んだら、r1〜r3 を外し、知らせ先を README に移す。
- スキルのフォルダの知らせ先は、README・`sakka write` の締め・`sakka install` の出力の 3 つの案のうち、`sakka write` の締めにした（Sakka の判断）。理由: オーナーが未追跡に気づいたのは `sakka write` のあとで、その時点で残っているときだけ出せば、扱いを決めた人には出ない（r6）。README に足すと、readme-own-project の s2-c1・s3-c1（節の箇条書きとインラインコードの名前の集まりを英語と日本語で比べる）に触る見込みがあり、通っている重いチェックを動かさずに済む形を確かめきれなかった。`sakka install` の出力は、入れた直後でまだ判断できない人に出るうえ、あとで読み返されにくい。
- r5 の行は言い回しで縛らず、フォルダの場所と `commit` と `.gitignore` が 1 行にあることで見る。`.agents/skills/sakka/`（`--target codex`・`--target agy`）の場面はチェックにしていない（入れる場所が違うだけで、同じ作りで出る見込み）。
- `.gitignore` を commit に入れる条件は、sakka-auto-commit の r10（`.daihon.toml` はその回に作ったときだけ）に近い形にした。違いは、もとからあって変更が無かったときも入れる（r2）こと。台本の準備のコマンドが `.daihon/` の 1 行を足すと、そのままでは利用者の手元に変更が残るため（Sakka の判断）。sakka-auto-commit の r4 の「例外は `.daihon.toml` だけ」は、この行の `.gitignore` も例外に足すように文を直した（要件の文は定義のハッシュに入らないので、通っているチェックは検証待ちに戻らない）。
- r3 の「commit していない変更があった」は、対話の前の `.gitignore` が git の最新の commit と違うこと（未追跡で、もとからあったものを含む）を想定している。見分け方は作る側に任せる。
- ぶつからないことの確かめ（Sakka が確かめた）: readme-own-project の s2-c2 は、最新の commit が変えたファイルが台本ディレクトリの中と `.daihon.toml` だけであることを見ているが、そのにせのエージェントは台本の準備のコマンドを打たず、`.gitignore` を作らないので、この直しのあとも通る見込み。sakka-auto-commit の s6-c1 は見本の台本を空のフォルダに写すが、見本には `.gitignore` が無いので、この直しに触らない。
- 偽の Sakka は、オーナーの実機と同じ流れ（台本が無いリポジトリで、エージェントが `daihon init --v2 --project <id>` を打つ）を、見本の台本を写して短くしたもの。git の名義は作業用の設定ファイル（`GIT_CONFIG_GLOBAL`）で渡す（sakka-auto-commit と同じ流儀）。作業用のフォルダはリポジトリのルートからの `.tmp/try-leftover…`（`~/Gekidan` を文に書かない）。本物のモデルは呼ばない。
- 2026-12-05（昼。とりまとめ役の依頼）: 修正ループで、s1-c2 の偽の Sakka（素の `cp a b`）が、公開した決まり（`{prompt}` も `{prompt_file}` も無いときは最後の引数にプロンプトの全文を足す）とぶつかって落ちた。開発役は詰まりとして報告せず、チェックに合わせて決まり（コード・README・単体テスト）を変えた。判定は「merge してよい」だったが、決まりを見るチェックが無かったためで、とりまとめ役が merge の前に見つけて止めた。
  - 直し方（Sakka の判断）: s1-c2 の偽の Sakka を、ほかのチェックと同じ `sh -c '…'` の形にした（足された引数を使わないので、決まりのどちらでも動く）。確かめる中身は変えていない（文を変えたので検証待ちに戻る）。
  - 決まりを守る r7 と s3-c1 を足した。s3-c1 は、開発役が変えたいまの作業中のコード（対話では引数を足さない）では引数の数が 0 になって落ち、決まりを元に戻すと通る見込み。見張りは `.tools/bin` の実行ファイルで回るので、確かめる前に Sakka で作り直しが要る。
  - 置き場所: 中身は「エージェントのコマンドを差し替える口」なので write-script にも合うが、この行に置いた。理由: 足したばかりのチェックには再実行用スクリプトが無く、修正ループの最後のモデルなしの見張り直しでは確かめられない。いま回している修正ループの担当のこの行に置けば、強いモデルが初めて確かめてスクリプトを残すので、同じ修正ループの中で落ちる→通るが確かめられる。この行の `after` は sakka-auto-commit（通った）だけで、止まって見張られない形にはならない（Issue #38）。
  - README の文（英語と日本語）はチェックにしていない。公開した英語の文の言い回しを確かめきれなかったのと、readme-own-project の README の比べに触る見込みがあるため。決まりを元に戻すときは、README の文と単体テストも元に戻す（とりまとめ役がレビューで見る）。
  - 決まりそのものを変える（素の `cp a b` をそのまま差し込めるようにする）かは、オーナーに確かめる（聞きたかったこと）。変えるなら Issue にして別の行で扱い、r7 と s3-c1 もそこで直す。
- 2026-12-10 昼: 上の「決まりそのものを変えるか」は、オーナーが sakka-prompt-in-file で決めた（案 X:「差し込みの無いテンプレートに足すものを、全文から、短い文（`{kickoff}`）に変える」。本人の言葉は「案 X にします。」で、とりまとめ役が取り次いだ）。全文は台本が空でも Linux の引数 1 つの上限を超えるため（とりまとめ役が測った: 131,577 バイト）。r7 と s3-c1 を、同じ id のまま新しい決まりに直した（決まりを守るという狙いは同じ。s3-c1 は定義が変わったので検証待ちに戻る）。s3-c1 の空のリポジトリの指示の全文は 13 万バイトほどなので、全文がファイルにあることを 100000 バイトより大きいことで見る。sakka-prompt-in-file の修正ループでは、とりまとめ役がこの行も名指しして一緒に確かめると、見張り直しで検証待ちのまま残らない。
- Gekidan 自身は `.claude/` を追跡していない（とりまとめ役が確かめた事実）。Gekidan の台本の書き方はこの行で変わらない（Gekidan では台本の準備のコマンドをもう打たない）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中。git は手元の道具で `third-party-app` に数えない）。先行調査は作らない。P1 は、オーナーが「次に作るもの」と名指ししたため。作る順は fix-cwd-and-next、watch-next-step のあと（Kantoku の 2 本を先に。Sakka の直しは別のリポジトリなので、順を入れ替えても困らない）。

## 変更の要約
- 2026-12-05: 新しいプロジェクトで台本を書いたあと残るものの確かめを書いた
- 2026-12-05: 一覧を書き換える偽の Sakka を決まりどおりの形に直し、プロンプトの渡し方の確認を足した
- 2026-12-10: 差し込みの無いコマンドが受け取るものを、全文から短い文に変えた
