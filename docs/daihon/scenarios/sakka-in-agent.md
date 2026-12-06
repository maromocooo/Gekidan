---
id: sakka-in-agent
---

## 概要
いまは、ほかのエージェント（とりまとめ役など）が Sakka に台本を書かせたいとき、手元の回避策で Sakka を非対話で回し、依頼の文を最初の依頼のあとに続けて渡している。返ってくるのは自由な文で、書けたかどうか・足した行・聞きたかったことを、呼んだ側が文を読んで拾うしかない。
この行では、依頼のファイルを渡すと Sakka が対話なしで 1 回だけ台本を書き、書けたか・今回足した行と変えた行・聞きたかったこと・commit を、決まった形（JSON）で返すようにする。聞きたかったことは、あとで答えを渡して続きを書かせる（sakka-answer）ために、問答の記録として git に入れない所に残す。あとで作る入口（gekidan-status・gekidan-ask）は、この形を読む。
呼ぶ側に目印があってもなくても動き、Sakka が起動するエージェントには今までどおり目印が付く（承認と人の確認は記録できない）。

## 要件
- r1: `sakka brief <依頼のファイル>` で、Sakka が対話なしで 1 回だけエージェントを起動して台本を書かせ、終わったら形式チェックと今回の差分（起動の前と比べる）を出して終わる。`--json` を付けると、標準出力は 1 つの JSON のオブジェクトだけになり、人が読む文は標準エラーに出る
- r2: 依頼のファイルは Markdown で、見出しの文に `やってほしいこと` を含む `## ` 見出しが要る（いまの「今回やってほしいこと」もこれに当たる）。ほかの見出し（頼んだ人の言葉、確かめた事実、代理の答えなど）は任意で、ファイルの中身はそのままエージェントへのプロンプトに入る。ファイルが無い・空・その見出しが無いときは、エージェントを起動せずに、理由を出して 0 でない終了コードで終わる
- r3: プロンプトには、Sakka のスキル・今の台本の要約・形式の仕様と、依頼の本文と、聞きたかったことの出し方（下の r4 の囲み）が入る
- r4: エージェントは、聞きたかったことを、出力の中の情報文字列が `sakka-questions` のコードの囲みに、JSON の配列（1 つずつ `question`・`recommend`・`reason`、任意で `choices`）で出す。Sakka はそれを読み、1 つずつ問答の中で重ならない `id` を付けて返す。囲みが無ければ質問は 0 個
- r5: JSON の出力には、`ok`（形式チェックのエラーが 0 か）、`validate`（`errors`・`warnings` の件数）、`changes`（今回足した・変えたシナリオとペルソナの 1 行ずつ。`sakka summary` と同じ形の行）、`questions`（`id`・`question`・`recommend`・`reason`・`choices`）、`approvals`（承認が要るペルソナごとに、人が自分の端末で打つ `daihon approve persona <id>`）、`commit`（`made` と `id`）、`session`（問答の id）、`session_dir`（問答の記録の場所）がある
- r6: 形式チェックのエラーが残ったら、`ok` が `false` で、commit せず、終了コードは 1 になる。エラーが 0 なら、質問が残っていても今までどおり台本の変更が commit され（`--no-commit` で止められる）、終了コードは 0 になる
- r7: 起動するコマンドは 1 回きりの口 `SAKKA_AGENT_ONESHOT_CMD` で差し替えられる。`SAKKA_AGENT_CMD` は使わず、その決まりは変えない。`SAKKA_AGENT_ONESHOT_CMD` が無いときの既定は、`sakka add` の既定（読むだけ）とは別の「書く 1 回きり」の形で、ファイルの編集を許し、許すコマンドに `daihon check`・`daihon approve` を入れず、許しの確認を全部飛ばす形（Claude Code の `bypassPermissions`・`--dangerously-skip-permissions` など）も使わない。`sakka add` の既定は変えない
- r8: 呼ぶ側の環境に目印 `DAIHON_AGENT` があってもなくても動く。起動したエージェントには目印が付く（sakka-agent-mark のまま。親にあればその値、無ければ `sakka-agent`）
- r9: 問答の記録（依頼の本文、出した質問、今回の差分の行、commit）は、リポジトリの実行時ディレクトリ（`.daihon.toml` の `state_dir`、既定 `.daihon/`）の下に置き、git に入れない
- r10: `sakka sessions` で、そのリポジトリの問答を新しい順に、残っている質問と今回の差分の行つきで見られる。`--json` に同じ中身（`sessions` の配列。1 つずつ `session`・`at`・`questions`・`changes`・`commit`）が出る
- r11: Sakka のスキル（`SKILL.md`）に、台本のメモに依頼や答えを写すときは、個人の情報（名前、連絡先、メールの中身など）を入れない、という決まりがある
- r12: Sakka の README（英語と日本語）に、`sakka brief` と `sakka sessions`、依頼のファイルの形、`sakka-questions` の囲み、JSON の出力の形、書く 1 回きりの既定のコマンドが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 依頼のファイルで 1 回書き、決まった形で返る
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); W=$(mktemp -d)` に見本を写して `cp -R "$ROOT/Daihon/examples/v2" "$W/app" && cd "$W/app" && git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base` とし、依頼のファイル `$W/brief.md`（`## やってほしいこと` の見出しと、その下に `目印の依頼: rename-7d3` の 1 行）と、代役のエージェント `$W/agent.sh` を作る。代役は、`$SAKKA_PROMPT_FILE` を `$W/prompt.txt` に写し、`DAIHON_AGENT` の値を `$W/mark.txt` に書き、一覧 `daihon/scenarios.md` の `### セッション` の行の直後に ``- `session-rename` [P3] @solo-dev: セッションの名前を後から変える`` の 1 行を足し、標準出力に情報文字列 `sakka-questions` のコードの囲みで、`question` が `名前に使える文字を絞りますか？` と `一覧に古い名前も出しますか？` の 2 つ（どちらも `recommend` と `reason` つき）の JSON の配列を出す。目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" PATH="$ROOT/.tools/bin:$PATH" sakka brief "$W/brief.md" --json --root . > "$W/out.json"; echo "exit=$?"` を実行する → `exit=0`。`out.json` は JSON として読め、`.ok` が `true`、`.validate.errors` が `0`。`.changes` に `+ session-rename` で始まる要素がある。`.questions` は 2 個で、`question` が代役の出した 2 つの問いと同じで、`id` は 2 つとも空でなく互いに違い、`recommend` と `reason` も代役の出したものと同じ。`$W/prompt.txt` に `目印の依頼: rename-7d3` と `sakka-questions` がある。`$W/mark.txt` が `sakka-agent`
  - covers: r1, r3, r4, r5, r8
  - title: 依頼のファイルで 1 回書かれ、差分と質問が JSON で返る
- [auto] s1-c2: s1-c1 と同じ準備と代役で、同じ `sakka brief` を `--json` 付きで実行し、`git rev-parse HEAD` と `git show --name-only --format=%s HEAD` と `git ls-files .daihon` を実行する → `.commit.made` が `true` で、`.commit.id` が `git rev-parse HEAD` の出力と同じ。HEAD の題が `sakka:` で始まり、変えたファイルに `daihon/scenarios.md` があり、`daihon/` の外のファイルは `.gitignore` のほかに無い。`git ls-files .daihon` の出力は空。`.session_dir` が写しの `.daihon/` の下のフォルダを指していて、その下のファイルに `目印の依頼: rename-7d3` と `名前に使える文字を絞りますか？` がある
  - covers: r6, r9
  - title: 質問が残っても書けた分は commit され、問答の記録は git の外に残る
- [auto] s1-c3: s1-c1 と同じ準備をし、代役を、一覧の `### セッション` の行の直後に ``- `session-broken` P1 solo-dev セッションを壊す`` という形の合わない 1 行を足すだけのものにして、`git rev-parse HEAD` を控えてから同じ `sakka brief` を `--json` 付きで実行する（`echo "exit=$?"` も） → `exit=1`。`.ok` が `false`、`.validate.errors` が 1 以上、`.commit.made` が `false`。`git rev-parse HEAD` は控えと同じ
  - covers: r6
  - title: 形式チェックのエラーが残ったら、書けなかったと分かり commit されない
- [auto] s1-c4: s1-c1 と同じ準備と代役で、依頼のファイルを `## メモ` の見出しと 1 行だけのもの（`やってほしいこと` を含む見出しが無い）にして同じ `sakka brief` を実行し（`echo "exit=$?"` も）、続けて存在しないファイル `$W/nothing.md` を渡して同じく実行する → どちらも `exit=` のあとが 0 でなく、`$W/mark.txt` も `$W/prompt.txt` もできていない（代役は起動していない）。1 つ目の出力（標準出力か標準エラー）に `やってほしいこと` がある
  - covers: r2
  - title: 依頼のファイルが無い・形が違うときは、エージェントを起動せずに断る

### Step 2: 起動するコマンドの口
- [auto] s2-c1: s1-c1 と同じ準備と代役で、`SAKKA_AGENT_CMD` に「`$W/which.txt` に `interactive` と 1 行書くだけ」のコマンドを、`SAKKA_AGENT_ONESHOT_CMD` に「`$W/which.txt` に `oneshot` と 1 行書いてから `sh $W/agent.sh` を走らせる」コマンドを入れて、同じ `sakka brief` を実行する → `$W/which.txt` は `oneshot` の 1 行だけ
  - covers: r7
  - title: 1 回で書く起動は、1 回きりの口のコマンドを使う
- [auto] s2-c2: s1-c1 と同じ準備をし、`SAKKA_AGENT_CMD`・`SAKKA_AGENT_ONESHOT_CMD`・`SAKKA_AGENT` を空にしたうえで、受け取った引数を 1 つずつ `$W/args-<回>.txt` に 1 行ずつ書いて 0 で終わる偽の `claude` を `$W/fakebin` に置き、`PATH="$W/fakebin:$ROOT/.tools/bin:$PATH"` で `sakka brief "$W/brief.md" --agent claude --json --no-commit --root .` と `sakka add "セッションに色を付ける" --agent claude --yes --no-commit --root .` を 1 回ずつ実行する（どちらも終了コードは問わない）。それぞれの引数から、2000 文字を超える引数（プロンプトの本文）を除いて見る → 偽の `claude` が 2 回起動している。`sakka brief` の引数には `-p` と `acceptEdits` があり、`plan`・`bypassPermissions`・`dangerously`・`daihon check`・`daihon approve` を含む引数は無い。`sakka add` の引数には今までどおり `plan` がある
  - covers: r7
  - title: 既定の 1 回きりの起動は、編集を許すが人の記録のコマンドは許さない

### Step 3: 目印、承認、問答の一覧
- [auto] s3-c1: s1-c1 と同じ準備をし、代役を s1-c1 の動きに加えて、`daihon/personas/night-dev.md`（front matter に `id: night-dev` と `name: 夜に作業する人`、`## 人物像`・`## 目的`・`## 前提知識` に 1 行ずつ）を作り、一覧の `### セッション` の行の直後に ``- `night-backup` [P2] @night-dev: 夜のうちにセッションを書き出しておく`` も足すものにして、`DAIHON_AGENT=caller-x SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" PATH="$ROOT/.tools/bin:$PATH" sakka brief "$W/brief.md" --json --root . > "$W/out.json"; echo "exit=$?"` を実行する → `exit=0`。`$W/mark.txt` が `caller-x`。`.approvals` に `daihon approve persona night-dev` を含む要素がある。`.changes` に `night-dev` を含む要素がある
  - covers: r5, r8
  - title: 呼ぶ側に目印があっても動き、承認が要るペルソナは打つコマンドで返る
- [auto] s3-c2: s1-c1 と同じ準備と代役で同じ `sakka brief` を `--json` 付きで実行してから、`PATH="$ROOT/.tools/bin:$PATH" sakka sessions --json --root .` と `sakka sessions --root .` を実行する → 1 つ目の出力の `.sessions` が 1 個で、その `session` が `sakka brief` の `.session` と同じ。その `questions` が 2 個で、`id` と `question` が `sakka brief` の `.questions` と同じ。`changes` に `+ session-rename` で始まる要素がある。2 つ目の出力に `名前に使える文字を絞りますか？` と `session-rename` がある
  - covers: r10
  - title: 問答と残っている質問を、あとから一覧で読める

### Step 4: スキルと README
- [auto] s4-c1: リポジトリのルートで `grep -n '個人の情報' Sakka/skills/sakka/SKILL.md` を実行する → 1 行以上出て、そのうちの 1 行に `メモ` と `名前` と `連絡先` と `メール` がある
  - covers: r11
  - title: スキルに、メモに個人の情報を写さない決まりがある
- [auto] s4-c2: リポジトリのルートで `Sakka/README.md` と `Sakka/README.ja.md` を読む → どちらにも `sakka brief`・`sakka sessions`・`sakka-questions`・`SAKKA_AGENT_ONESHOT_CMD`・`"questions"`・`"changes"`・`"commit"` がある。`Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r12
  - title: README に、1 回で書く口の入力と出力の形が書いてある

## メモ
- 2026-12-06（15:45 のあと）: とりまとめ役の依頼で詳細を書いた。オーナーの言葉（12/6 昼）「ほかのエージェントが Sakka を呼んで台本を書ける。Sakka の質問は呼んだ側に返り、答えを渡すと続きが進む。」「いま非対話で回している形（依頼文を渡して 1 回で書き、聞きたかったことを最後に出す）を、決まった入力と出力にする。」「呼ぶ側のエージェントは目印つきで動き、承認や人の確認は記録できない。」答えは Q21〜Q26（一覧のメモ「次の版」）。
- コマンドの形は Sakka の案（とりまとめ役の代理回答で任されたため）: 新しいサブコマンド `sakka brief`。`sakka write` は対話の口で `SAKKA_AGENT_CMD` を使うので、同じ名前に 1 回きりの意味を足すと、どちらの口を使うかが分かりにくくなるため。答えを渡す口は sakka-answer の `sakka answer`、問答の一覧は `sakka sessions`。
- 依頼のファイルの見出しは、Gekidan の中の呼び名（オーナー、とりまとめ役）に縛らず、`やってほしいこと` を含む見出しだけを必須にした（ほかのプロジェクトでも、いまの依頼文でもそのまま通るように）。ほかの見出しはそのままプロンプトに入るので、名前は自由。
- 質問の受け取り方は、エージェントの出力の中の決まったコードの囲み（情報文字列 `sakka-questions`）にした（Sakka の案）。ファイルに書かせる形だと、エージェントに台本の外へ書く許しが要り、置き場の場所もプロンプトで渡すことになるため。`sakka add` がもうエージェントの標準出力を受け取っているので、同じ受け取り方で済む見込み。`id` は Sakka が付ける（sakka-answer で続けて回したとき、前の回の id と重ならないようにするため）。
- 書く 1 回きりの既定（r7）: いまの手元の回避策が `SAKKA_AGENT_CMD` で「編集を許す・許すコマンドの一覧つき」の `claude -p` を起動していることを、既定に持ち込む形。s2-c2 は Claude Code の引数だけを偽の `claude` で見る（Codex と agy の既定は README で見る。作る側が決める）。引数の中のプロンプトの本文にはスキルの文（`daihon check`・`daihon approve` を含む）が入るので、2000 文字を超える引数は除いて見る。
- `SAKKA_AGENT_CMD` の決まりは変えない（前からのオーナーの言葉）。`sakka brief` は `SAKKA_AGENT_CMD` を使わない（s2-c1）。`{prompt}` などの差し込みも今までどおり。
- Q16 の「デーモンが修正ループを回しているリポジトリでは、書き始めずに断り、終わる見込みを出す」は、一覧のメモの要件の案にはあったが、この行から外した。Sakka がデーモンの様子を知る口がまだ無く、デーモンが修正ループを回す作り（daemon-auto-fix）と一緒に入れるほうが確かめやすいため（とりまとめ役の確かめた事実のとおり）。daemon-auto-fix の詳細を書くときに、`sakka brief` と `sakka write` の両方に入れる。
- Q25 のスキルへの足し（r11）は、依頼の文を受けて書く入口がこの行なので、ここに入れた（前の回の Sakka の判断のまま）。s4-c1 は、1 章・2 章・7 章のインラインコードを集めるほかのチェック（write-close-and-allow の s3-c2、skill-ask-example）に触らないよう、言葉だけで見る。
- 個人の情報（名前、連絡先、メールの中身など）は、この台本のメモにも写していない（オーナーの今回の言葉）。
- 代役のエージェントは、`sakka-agent-mark` と同じく、`sh` で動く小さなスクリプトで、本物のモデルを呼ばない。s1-c1・s1-c2・s3-c2 の `mark.txt` の値は、目印の無いシェルで打つことが前提（目印のある所では親の値が渡るので、`sakka-agent` にならない）。見張りの再実行用スクリプトには Kantoku が目印を付けないので、ふつうは目印の無いシェルになる。目印がある環境では、目印を外さずに「この環境では確かめられない」（終了コード 77）で終わる書き方を勧める（script-keep-mark の検査が、目印を外す書き方を作り直しに回すため）。
- 見本の写しには `.gitignore` が無いので、write-no-leftovers の r1 のとおり、`.gitignore` ができて同じ commit に入ることがある。s1-c2 はそれを許す。
- 直す前の Sakka では、`sakka brief` と `sakka sessions` が無いので s1-c1〜s3-c2 が落ちる。s4-c1・s4-c2 は、スキルと README に当たる文が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（前の回の判断のまま。起動するエージェントは今の `sakka add` と同じ差し替えの口で、続けるときもエージェントの CLI の会話を続ける機能に頼らない）。after は sakka-agent-mark と sakka-auto-commit（どちらも通っている）だけ。

## 変更の要約
- 2026-12-06: 依頼のファイルで 1 回書き、差分と質問を JSON で返す確かめを書いた
