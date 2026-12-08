---
id: new-approve-commit
---

## 概要
入口で新しく作ったプロジェクトはデーモンだけが回すことが多く、人がペルソナを承認して書かれた承認の記録が、だれにも commit されずに残る（Issue #69）。いまの README は「承認の記録は自分で commit する」と案内している。
この行では、入口が新しいプロジェクトを作るときに、承認の記録をその場で commit する設定（approve-commit）を有効にして書き、最初の承認から承認の記録が commit されるようにする。README の案内も、直したあとの振る舞いに書き直す（オーナーの順の案「README の『自分で commit する』が消せる」）。

## 要件
- r1: `gekidan new` が作るプロジェクトの `.daihon.toml` に、`[commit]` の表の `approvals = true` が書かれ、最初の commit に入る。作り終えたとき、作業中のフォルダに commit していない変更が残らず、`daihon validate` が通る
- r2: `gekidan new` で作ったプロジェクトで、人が自分の端末で打った `daihon approve persona <id>` は、承認の記録 `daihon/state/approvals.json` だけを `dev` に commit し、作業中のフォルダに承認の記録の変更が残らない。そのプロジェクトをほかの場所に clone すると、そのペルソナが承認済みと出る
- r3: Gekidan の README（英語と日本語）の `gekidan status` を含む節の #69 の項目が、直したあとの振る舞いに書き直されている: `gekidan new` で作ったプロジェクトでは `daihon approve persona` が `daihon/state/approvals.json` を commit するので clone した先でも承認済みと出ること、commit しないとき（デーモンが修正ループを回しているあいだなど）は打つコマンドが出ること、ほかのプロジェクトでは `.daihon.toml` の `approvals = true` で有効にできること。「いまは道具が commit しないので自分で commit する」という案内は残さない
- r4: README の Quick start の最初のコードブロック（`scripts/build-tools.sh` を含むもの）は変わらず、英語の `README.md` のコードブロックの外にひらがなとカタカナが無い

## ステップ

### Step 1: 新しいプロジェクトに、承認の記録を commit する設定が入る
- [auto] s1-c1: リポジトリのルートで、gekidan のビルドの置き場をリポジトリのルートの `.tmp/gekidan-target` に決めてからビルドする準備、`ROOT=$(pwd); export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"; scripts/build-gekidan.sh && G="$(scripts/tools-dir.sh)/gekidan"; D=$(mktemp -d); export GEKIDAN_HOME="$D/home" KANTOKU_STATE_DIR="$D/ks" KANTOKU_DB_PATH="$D/k.db" PATH="$ROOT/.tools/bin:$PATH" GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid`（gekidan-new-project の「準備 N」と同じ）のあと、目印の無いシェルで `"$G" new "$D/app" --name app > "$D/out.txt"; echo "exit=$?"` を実行する。続けて `cd "$D/app"` で、`git show HEAD:.daihon.toml`・`git status --porcelain`・`daihon validate; echo "v=$?"` を実行する → `exit=0`。`git show HEAD:.daihon.toml` の出力に `[commit]` の行があり、その表の中に `approvals = true` の行がある（TOML として読んで `commit.approvals` が真）。`git status --porcelain` の出力が空、`v=0`
  - covers: r1
  - title: 新しく作ったプロジェクトの設定に、承認の記録を commit する設定が入っている

### Step 2: 最初の承認から、承認の記録が commit される
- [auto] s2-c1: 始めに環境変数 `DAIHON_AGENT` が空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、s1-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と `"$G" new "$D/app" --name app` のあと、`cd "$D/app"` で、Sakka が書いた形のペルソナ `daihon/personas/plugin-user.md`（front matter に `id: plugin-user` と `name: プラグインを使う人`、`## 人物像`・`## 目的`・`## 前提知識` に 1 行ずつ）を作り、一覧 `daihon/scenarios.md` の `## シナリオ` の下に ``- `pane-list` [P1] @plugin-user: 開いているペインの一覧を見る`` を足して、`git add -A && git commit -qm persona` で commit する。そのあと `daihon approve persona plugin-user > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-list --count HEAD`・`git branch --show-current`・`git show --name-only --format= HEAD`・`git status --porcelain` を実行する。最後に `git clone -q "$D/app" "$D/clone" && cd "$D/clone" && daihon status` を実行する → `exit=0`。commit の数が 3、ブランチが `dev`、HEAD の commit のファイルは `daihon/state/approvals.json` の 1 つだけ、`git status --porcelain` の出力が空。clone した先の `daihon status` で `plugin-user` が「承認済み」
  - covers: r2
  - title: 作ったプロジェクトで承認すると、承認の記録が commit され、clone した先でも承認済み

### Step 3: README を直したあとの振る舞いに書き直す
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` の、`gekidan status` を含む節（`## ` 見出しの範囲。その下の `### ` の節を含む）を読み、コードブロックの外の箇条書きの項目（入れ子の項目と続きの行は親の項目に含める）を見る → どちらの節にも、`#69` の文字列（Issue へのリンクの文字でもよい）を含む項目が 1 つ以上あり、その項目に `gekidan new`・`daihon approve persona`・`daihon/state/approvals.json`・`approvals = true` がどれもインラインコードとして出ていて、`commit` と `clone` の語がある（言い回しでは探さず、コードの名前と番号と語で見る）
  - covers: r3
  - title: 入口の説明の #69 の項目が、承認の記録を道具が commit する形に書き直されている
- [auto] s3-c2: リポジトリのルートで、`git show be63a50:README.md` と `git show be63a50:README.ja.md` の、`scripts/build-tools.sh` を含む最初のコードブロックの中身と、今の `README.md`・`README.ja.md` の同じコードブロックの中身を比べ、今の `README.md` のコードブロック（行頭のバッククォート 3 つで囲まれた所）の外の文字を調べる → 2 つの README とも、そのコードブロックの中身が同じ。`README.md` のコードブロックの外に、ひらがなとカタカナが 1 文字も無い
  - covers: r4
  - title: Quick start のコードブロックは変わらず、英語の README にかなが無い

## メモ
- 2026-12-08（7 回目。とりまとめ役の依頼）: tag v0.2.0 のあとの直し（オーナーの順の 5、Issue #69）。Daihon の側（`daihon approve` が設定で承認の記録を commit する）は approve-commit、この行は Gekidan の側（`gekidan new` と README）。リポジトリごとに 2 本に分けたのは依頼のとおり。作る順は approve-commit →（とりまとめ役が Daihon の dev に入れて push、CI が通り、`daihon` を作り直す）→ この行（after で縛った。s2-c1 は直したあとの `daihon` で打つため）。
- `gekidan new` のプロジェクトで設定を有効にする（r1）のは代理の答えのお勧め（聞きたかったこと）。設定の書き方は `gekidan new` が `daihon init --v2` のあとに足しても、`daihon init` に口を足してもよい（作り方は縛らない）。ただし `daihon init` に口を足すなら approve-commit の範囲（Daihon の CLI だけ）に入れる。
- README の #69 の項目は、readme-tag-notes の s2-c1（`#69`・`daihon/state/approvals.json`・`commit`・`clone` を含む項目）と食い違わない形で書き直す（s3-c1 はそれに `gekidan new`・`daihon approve persona`・`approvals = true` を足して見る）。readme-tag-notes の s2-c1 の文は変えない（直す前も直したあとも通る）。readme-tag-notes の r3 の文は、いまの振る舞いを書くと決めていたので、直したあとの文はこの行が決めると書き足した（要件の文はハッシュに入らないので、そのチェックは検証待ちに戻らない）。
- 前からある行とのつながり（Sakka が確かめた事実）:
  - gekidan-new-project の s1-c1 は、作ったあと `git status --porcelain` が空で `daihon validate` が通り、`.daihon.toml` があることを見る。設定を最初の commit に入れれば崩れない。`.daihon.toml` の中身の行は見ていない。
  - gekidan-new-project の s3-c1（最初の頼みで承認待ちが出る）は、承認しないので変わらない。
  - README の `gekidan status` を含む節を見る前からのチェック（gekidan-status・gekidan-ask・gekidan-new-project・enqueue-when-ready など）は語やコードの名前を見るだけで、#69 の項目の言い回しは見ていない。enqueue-when-ready の項目の「待つ役は commit しない」は、待つ役のことなので変えない。
  - 英語の README のコードブロックの外（インラインコードの中も含む）にひらがなとカタカナを書かない（readme-english の s1-c1 ほか）。
- 直す前の入口は設定を書かないので s1-c1 は落ち、s2-c1 は承認の記録が commit されずに落ちる。s3-c1 は #69 の項目に `daihon approve persona` と `approvals = true` が無いので落ちる。s3-c2 は直す前でも通る（約束を崩さないためのチェック）。
- チェックは代役も本物のモデルも呼ばない（承認は人が打つ形を、目印の無いシェルで打つ）。`GEKIDAN_HOME`・`KANTOKU_STATE_DIR`・`KANTOKU_DB_PATH` と git の名義を一時の値にして、オーナーの登録と git の設定に触らない（gekidan-new-project と同じ）。
- `gekidan status` に commit されていない承認の記録を出すかは、代理の答えで任された。この行では出さない（設定が有効なら、残るのは回しているあいだに承認したときだけで、そのときはコマンドが出るため。Sakka の判断）。
- リスクフラグの条件にはどれも当たらない。P1 は、オーナーが順の 5 に置いたため。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: s1-c1 の準備（準備 N と同じもの）を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にし、それを呼ぶ s2-c1 には「自分用の置き場でビルドする」の一言を足して定義を変えた。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-08: 新しいプロジェクトで承認の記録が commit される確かめと、README の書き直しを書いた
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
