---
id: gekidan-new-project
---

## 概要
いま新しいプロジェクトを始めるには、フォルダを作って Git のリポジトリにし、台本の雛形を置き、Sakka のスキルを入れ、入口に登録する、という手順を README を読みながら順に打つ必要がある。
オーナーの言葉（12/6 昼）「新しいプロジェクトを作って始められる（例: herdr のプラグイン。Gekidan とは別のリポジトリ）。」答え（Q29・Q35）では、置き場は必ず指定し、Git のリポジトリにするところから、台本の雛形・スキル・入口への登録までを済ませ、GitHub のリポジトリは作らない。新しく作ったものは自動で登録する。
この行では、入口の道具に「新しいプロジェクトを作る」を足し、作ったらすぐ gekidan-ask の「頼む」から始められるようにする。最初の頼みでペルソナが足されると、オーナーの承認待ちになることが、返事と「様子を見る」に出る。

## 要件
- r1: `gekidan new <置き場> --name <名前> [--title <表示名>] [--agent claude|codex|agy]` で、置き場のフォルダを作り、`dev` のブランチで Git のリポジトリにし（`git init`）、`daihon init --v2 --project <名前>`（`--title` があれば渡す）で台本の雛形を置き、`sakka install --target <エージェント>`（無ければ `claude`）でスキルを入れ、入口に `<名前>` で登録する。置き場は必ず指定する（Q35）
- r2: 作ったものは最初の commit に入り、作り終えたとき、作業中のフォルダに commit していない変更が残らない（スキルのフォルダは、Sakka の決まりどおり、commit するか `.gitignore` に入れるかのどちらか）。commit の名義はその機械の git の設定のまま。名義が無くて commit できないときは、作ったものを残し、commit できなかったことと打つコマンドを出す
- r3: GitHub のリポジトリを作らず、リモートも足さず、外に送らない（Q35）
- r4: 置き場にもうファイルがあるとき（空のフォルダは除く）は、何も作らず、登録だけする口（`gekidan project add <置き場> --name <名前>`）を案内して、0 でない終了コードで断る。名前がもう登録されているとき、名前がプロジェクトの id の形（小文字・数字・`-`）でないときも、何も作らずに理由を出して断る
- r5: 返事（人が読む文と `--json`）に、作った場所、登録した名前、最初の commit、次にすること（`gekidan ask <名前> "<やりたいこと>"`）が出る。`--json` では `ok`・`name`・`path`・`commit`・`registered`・`next` がある
- r6: 作ったプロジェクトに `gekidan ask` で頼める。最初の頼みでペルソナが足されると、承認が要るペルソナと人が自分の端末で打つ `daihon approve persona <id>` が返り、そのシナリオは順番待ちに入らず、`gekidan status` の自分待ちに承認として出る
- r7: 目印 `DAIHON_AGENT`（空でない値）があるときは、何も作らずに、`DAIHON_AGENT` を含む理由を出して 0 でない終了コードで断る。inside-run-mark で、断るのは中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときだけに変わる（12/7 のオーナーの答え）
- r8: Gekidan の README（英語と日本語）の入口の節に、`gekidan new`、`--name`・`--title`・`--agent`、作るもの（Git のリポジトリ、台本の雛形、スキル、登録）、GitHub のリポジトリは作らないことが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 新しいプロジェクトを作って登録する
- [auto] s1-c1: リポジトリのルートで、gekidan のビルドの置き場をリポジトリのルートの `.tmp/gekidan-target` に決めてからビルドする次の準備、`ROOT=$(pwd); export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"; scripts/build-gekidan.sh && G="$(scripts/tools-dir.sh)/gekidan"; D=$(mktemp -d); export GEKIDAN_HOME="$D/home" KANTOKU_STATE_DIR="$D/ks" KANTOKU_DB_PATH="$D/k.db" PATH="$ROOT/.tools/bin:$PATH" GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid`（以下「準備 N」）のあと、目印の無いシェルで `"$G" new "$D/herd-plugin" --name herd-plugin --title "群れのプラグイン" --json > "$D/out.json"; echo "exit=$?"` を実行する。続けて `cd "$D/herd-plugin"` で、`git branch --show-current`・`git log --oneline | wc -l`・`git status --porcelain`・`git remote`・`daihon validate; echo "v=$?"` を実行し、`"$G" project list --json > "$D/list.json"` を実行する → `exit=0`。`out.json` の `.ok` が `true`、`.name` が `herd-plugin`、`.path` が `$D/herd-plugin` の絶対パス、`.registered` が `true`、`.commit` が `git rev-parse HEAD` と同じ、`.next` に `gekidan ask herd-plugin` がある。ブランチが `dev`、commit が 1 つ、`git status --porcelain` の出力が空、`git remote` の出力が空、`v=0`。`.daihon.toml` があり、`daihon/spec.md` に `project: herd-plugin` と `title: 群れのプラグイン` がある。`.claude/skills/sakka/SKILL.md` がある。`list.json` に `herd-plugin` があり、場所が `$D/herd-plugin` の絶対パス
  - covers: r1, r2, r3, r5
  - title: 1 つのコマンドで、Git のリポジトリ・台本の雛形・スキル・登録までが済む
- [auto] s1-c2: リポジトリのルートで準備 N（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、`"$G" new "$D/codex-app" --name codex-app --agent codex > "$D/out.txt"; echo "exit=$?"` を実行する → `exit=0`。`$D/codex-app/.agents/skills/sakka/SKILL.md` があり、`$D/codex-app/.claude` は無い。`out.txt` に `gekidan ask codex-app` がある
  - covers: r1, r5
  - title: エージェントを選ぶと、そのエージェントの置き場にスキルが入る

### Step 2: 作らずに断るとき
- [auto] s2-c1: リポジトリのルートで準備 N（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、`mkdir -p "$D/used" && touch "$D/used/a.txt"` と `"$G" new "$D/first" --name first` を済ませてから、次の 4 つをそれぞれ `echo "exit=$?"` つきで実行する: (a) `"$G" new "$D/used" --name used`、(b) `"$G" new "$D/second" --name first`、(c) `"$G" new "$D/third" --name Third_App`、(d) `DAIHON_AGENT=caller-x GEKIDAN_INSIDE_RUN=sakka "$G" new "$D/fourth" --name fourth`（目印と、中から呼ばれた印の両方を付ける）。最後に `"$G" project list --json > "$D/list.json"` を実行する → 4 回とも `exit=` のあとが 0 でない。(a) の出力に `gekidan project add` があり、`$D/used/.git` は無く、`$D/used` の中は `a.txt` だけ。(d) の出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` がある。`$D/second`・`$D/third`・`$D/fourth` は無い。`list.json` の名前は `first` だけ
  - covers: r4, r7
  - title: ファイルのある置き場、登録済みの名前、形の違う名前、目印のある所では作らない
- [auto] s2-c2: リポジトリのルートで準備 N（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、`GIT_AUTHOR_NAME` などの 4 つを `unset` して、`export GIT_CONFIG_GLOBAL="$D/empty-gitconfig" GIT_CONFIG_NOSYSTEM=1; : > "$D/empty-gitconfig"` で git の名義が無い状態にしてから、`"$G" new "$D/noname" --name noname > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git -C "$D/noname" rev-parse --verify -q HEAD; echo "head=$?"` を実行する → `$D/noname/.daihon.toml` と `$D/noname/daihon/spec.md` がある（作ったものは残る）。`head=` のあとが 0 でない。`out.txt` に `commit` と `git config` がある
  - covers: r2
  - title: git の名義が無くて commit できなくても、作ったものは残り、打つコマンドが出る

### Step 3: 作ったら、頼むところから始める
- [auto] s3-c1: リポジトリのルートで準備 N（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、`"$G" new "$D/herd-plugin" --name herd-plugin` を実行する。代役のエージェント `$D/agent.sh` を作る。代役は、`daihon/personas/plugin-user.md`（front matter に `id: plugin-user` と `name: プラグインを使う人`、`## 人物像`・`## 目的`・`## 前提知識` に 1 行ずつ）を作り、一覧 `daihon/scenarios.md` の `## シナリオ` の下に ``- `pane-list` [P1] @plugin-user: 開いているペインの一覧を見る`` を足し、その詳細 `daihon/scenarios/pane-list.md`（`## 概要` に 1 行、`## 要件` に `r1` を 1 つ、`## ステップ` に `r1` を覆う `[auto]` のチェック 1 つ。形式チェックが通るもの）を書く。目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask herd-plugin "ペインの一覧を見たい" --json > "$D/ask.json"` と `"$G" status --json > "$D/st.json"` と `kantoku fix --queue --json --root "$D/herd-plugin" > "$D/q.json"` を実行する → `ask.json` の `.ok` が `true`、`.changes` に `+ pane-list` で始まる要素があり、`.approvals` に `daihon approve persona plugin-user` を含む要素がある。`.enqueued` が空の配列。`q.json` に `pane-list` の項目が無い。`st.json` の、`name` が `herd-plugin` の要素の `waiting` に、`kind` が `approval` で `id` が `plugin-user` の要素がある
  - covers: r6
  - title: 作ったプロジェクトに頼むと台本が書かれ、ペルソナの承認待ちが自分待ちに出る

### Step 4: README
- [auto] s4-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → どちらにも、`gekidan status` を含む節（`## ` 見出しの範囲）に `gekidan new`・`--name`・`--title`・`--agent`・`GitHub` がある。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r8
  - title: README に、新しいプロジェクトの作り方が書いてある

## メモ
- 2026-12-06（夜。とりまとめ役の依頼で詳細を書いた）。オーナーの言葉は 12/6 昼の依頼と、13 時すぎの答え（Q29・Q35。どちらもお勧めどおり）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。オーナーの例の題材の名前は、チェックではフォルダの名前に使っただけで、そのアプリの中身は台本に書いていない。
- コマンドの形は代理の答えのまま（`gekidan new <置き場> --name <名前> [--title <表示名>]`）。`--agent` は Sakka が足した（`sakka install --target` の 3 つに合わせる。既定の `claude` は README の今の手順に合わせた）。
- 最初の commit をする（r2）のは Sakka の判断（代理の答えで任された）。commit が無いと、デーモンの「commit していない変更」の見張り（daemon-auto-fix の r5）で、作ったファイルが全部 `dirty` に数えられ、デーモンが回らないため。`sakka summary`・`daihon diff` は commit が無くても動く（summary-no-commit）。名義が無い機械では commit せずに残す（作ったものを消さない側に倒した）。
- ブランチを `dev` にした（r1）のは、4 つのリポジトリの決まり（dev-everywhere。`dev` で作業し、デーモンが入れるのも `dev` まで）を新しいプロジェクトにも当てるため（Sakka の判断）。daemon-auto-merge は作業中のフォルダが `dev` のときだけ入れるので、`main` で作ると、デーモンが直しを入れられない。
- スキルのフォルダ（r2）は、Sakka の決まり（write-no-leftovers）どおり、commit するか `.gitignore` に入れるかを作る側が選ぶ。チェックは、作り終えたときに `git status --porcelain` が空であることだけを見る。
- 名前の形（r4）は、台本のプロジェクトの id の形（kebab-case）にそろえた（`daihon init --v2 --project` にそのまま渡すため）。
- 目印のある所から断る（r7）のは、前の回の聞きたかったことの Sakka のお勧めのまま（gekidan-ask の目印の扱いと一緒に決まる）。
- 最初の頼み（s3-c1）は gekidan-ask の流れそのもので、この行で足すのは、作ったプロジェクトがすぐ頼める状態になっていること（雛形・スキル・登録・commit）。ペルソナの承認は人が自分の端末で打つ（入口に承認の口は無い。gekidan-status の r10）。
- チェックは代役のエージェントで確かめ、本物のモデルは呼ばない。`GEKIDAN_HOME`・`KANTOKU_STATE_DIR`・`KANTOKU_DB_PATH` と git の名義（環境の `GIT_AUTHOR_NAME` など）を一時の値にして、オーナーの登録と git の設定に触らない。s2-c2 は `GIT_CONFIG_GLOBAL` を空のファイルに向けて名義の無い状態を作る。
- 直す前の入口には `new` が無いので、s1-c1〜s3-c1 は落ちる（s2-c1 は `DAIHON_AGENT` などが出力に無いので落ちる）。s4-c1 は当たる文が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（手元にフォルダを作るだけで、GitHub のリポジトリを作らない。前の回の判断のまま）。
- 前提（after）: gekidan-ask（作ったら頼むところから始めるため）。
- ほかのシナリオのチェックの文は変えていない。
- 2026-12-07（とりまとめ役の依頼）: オーナーの答え（12/7）で、入口が断るのは中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときだけになる（inside-run-mark。終わりのまとめの質問 2 番・22 番の答え）。s2-c1 の (d) は、目印だけでは断られなくなるので、中から呼ばれた印も付けて打ち、出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` があることを見る形に直した。直す前の入口でも直したあとの入口でも通る。直した s2-c1 は検証待ちに戻る。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: 準備 N を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にし、準備 N を呼ぶ行には「自分用の置き場でビルドする」の一言を足して定義を変えた。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-06: 新しいプロジェクトを作って登録し、頼むところから始める確かめを書いた
- 2026-12-07: 断られる確かめを、中から呼ばれた印も付けて打つ形にした
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
