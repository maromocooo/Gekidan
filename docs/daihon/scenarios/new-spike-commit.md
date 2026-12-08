---
id: new-spike-commit
---

## 概要
入口で新しく作ったプロジェクトはデーモンだけが回すことが多い。先行調査を回すと、結果と試作の箱が commit されずに残り、デーモンが「commit していない変更がある」と見て待ち続ける（Issue #77）。
この行では、入口が新しいプロジェクトを作るときに、先行調査の結果と試作の箱をその場で commit する設定（spike-run-commit）を有効にして書き、最初の先行調査から結果と箱が commit されるようにする。README には、入口で作ったプロジェクトでの振る舞いと、すでにあるプロジェクトで有効にする書き方を足す。

## 要件
- r1: `gekidan new` が作るプロジェクトの `.daihon.toml` の `[commit]` の表に、`approvals = true` と並んで `spikes = true` が書かれ、最初の commit に入る。作り終えたとき、作業中のフォルダに commit していない変更が残らず、`daihon validate` が通る
- r2: `gekidan new` で作ったプロジェクトで、`kantoku spike run <id>` が結果を記録すると、結果と試作の箱（と、置いたときは発見）だけが `dev` に commit され、作業中のフォルダに `.kantoku/`・`.daihon/` の外の変更が残らない（デーモンが待つ理由 `dirty` にならない）。そのプロジェクトをほかの場所に clone すると、その先行調査の結果と箱がある
- r3: Gekidan の README（英語と日本語）の `gekidan status` を含む節に、#77 の項目がある: `gekidan new` で作ったプロジェクトでは `kantoku spike run` が結果と試作の箱（`prototypes/`）を commit すること、commit しないとき（デーモンが修正ループを回しているあいだなど）は打つコマンドが出ること、すでにあるプロジェクトでは `.daihon.toml` の `[commit]` の表に `spikes = true` を 1 行足せば有効になること
- r4: README の Quick start の最初のコードブロック（`scripts/build-tools.sh` を含むもの）は変わらず、英語の `README.md` のコードブロックの外にひらがなとカタカナが無い

## ステップ

### Step 1: 新しいプロジェクトに、先行調査の結果を commit する設定が入る
- [auto] s1-c1: リポジトリのルートで、gekidan のビルドの置き場をリポジトリのルートの `.tmp/gekidan-target` に決めてからビルドする準備、`ROOT=$(pwd); export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"; scripts/build-gekidan.sh && G="$(scripts/tools-dir.sh)/gekidan"; D=$(mktemp -d); export GEKIDAN_HOME="$D/home" KANTOKU_STATE_DIR="$D/ks" KANTOKU_DB_PATH="$D/k.db" PATH="$ROOT/.tools/bin:$PATH" GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.invalid GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.invalid`（gekidan-new-project の「準備 N」と同じ）のあと、目印の無いシェルで `"$G" new "$D/app" --name app > "$D/out.txt"; echo "exit=$?"` を実行する。続けて `cd "$D/app"` で、`git show HEAD:.daihon.toml`・`git status --porcelain`・`daihon validate; echo "v=$?"` を実行する → `exit=0`。`git show HEAD:.daihon.toml` を TOML として読むと `commit.approvals` と `commit.spikes` がどちらも真。`git status --porcelain` の出力が空、`v=0`
  - covers: r1
  - title: 新しく作ったプロジェクトの設定に、先行調査の結果を commit する設定が入っている

### Step 2: 最初の先行調査から、結果と箱が commit される
- [auto] s2-c1: s1-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と `"$G" new "$D/app" --name app` のあと、`cd "$D/app"` で、Sakka が書いた形のペルソナ `daihon/personas/plugin-user.md`（front matter に `id: plugin-user` と `name: プラグインを使う人`、`## 人物像`・`## 目的`・`## 前提知識` に 1 行ずつ）と、先行調査 `daihon/spikes/pane-api.md`（front matter に `id: pane-api` と `deadline: 2999-12-31`、`## 問い` に「ペインの一覧を読めるか？」の 1 行、`## 合格条件` に `- p1: 一覧を読む → ペインの名前が出る`）を作り、一覧 `daihon/scenarios.md` の `## シナリオ` の下に ``- `pane-list` [P1] @plugin-user: 開いているペインの一覧を見る`` と、その下に `  - risk: third-party-app` と `  - after: spike:pane-api` を足して、`daihon validate` が通ることを確かめてから `git add -A && git commit -qm spike` で commit する。`$D/fake.sh` に偽の強いモデル（標準入力を読み捨て、今いるフォルダに `prototypes/pane-api/README.md`・中身が `out/` の `prototypes/pane-api/.gitignore`・`prototypes/pane-api/out/big.bin` を書き、`KANTOKU_SPIKE_RESULT: go`・`KANTOKU_SPIKE_CRITERION: p1 met`・`KANTOKU_SPIKE_EVIDENCE: 偽の強いモデルで試した` の行を出すもの）を置き、`KANTOKU_STRONG_MODEL="cmd:sh $D/fake.sh" kantoku spike run pane-api > "$D/spike.txt" 2>&1; echo "exit=$?"` を実行する。続けて `git rev-list --count HEAD`・`git branch --show-current`・`git show --name-only --format= HEAD`・`git status --porcelain` を実行し、最後に `git clone -q "$D/app" "$D/clone" && cd "$D/clone" && daihon status && ls -a prototypes/pane-api` を実行する → `exit=0`。commit の数が 3、ブランチが `dev`、HEAD の commit のファイルは `daihon/state/spikes/pane-api.json`・`prototypes/pane-api/.gitignore`・`prototypes/pane-api/README.md` の 3 つだけ。`git status --porcelain` に `.kantoku/` と `.daihon/` で始まるパスのほかの行が無い。clone した先の `daihon status` で `pane-api` が「可」、`ls` に `README.md` と `.gitignore` があり、`out` は無い
  - covers: r2
  - title: 作ったプロジェクトで先行調査を回すと、結果と箱が commit され、clone した先にもある

### Step 3: README に振る舞いと有効にする書き方を足す
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` の、`gekidan status` を含む節（`## ` 見出しの範囲。その下の `### ` の節を含む）を読み、コードブロックの外の箇条書きの項目（入れ子の項目と続きの行は親の項目に含める）を見る → どちらの節にも、`#77` の文字列（Issue へのリンクの文字でもよい）を含む項目が 1 つ以上あり、その項目に `gekidan new`・`kantoku spike run`・`prototypes/`・`spikes = true`・`.daihon.toml` がどれもインラインコードとして出ていて、`commit` の語がある（言い回しでは探さず、コードの名前と番号と語で見る）
  - covers: r3
  - title: 入口の説明に、先行調査の結果を道具が commit する #77 の項目がある
- [auto] s3-c2: リポジトリのルートで、`git show f3ab30a:README.md` と `git show f3ab30a:README.ja.md` の、`scripts/build-tools.sh` を含む最初のコードブロックの中身と、今の `README.md`・`README.ja.md` の同じコードブロックの中身を比べ、今の `README.md` のコードブロック（行頭のバッククォート 3 つで囲まれた所）の外の文字を調べる → 2 つの README とも、そのコードブロックの中身が同じ。`README.md` のコードブロックの外に、ひらがなとカタカナが 1 文字も無い
  - covers: r4
  - title: Quick start のコードブロックは変わらず、英語の README にかなが無い

## メモ
- 2026-12-09（とりまとめ役の依頼）: tag v0.2.0 のあとの直し（Issue #77）。Kantoku の側（`kantoku spike run` が設定で結果と箱を commit する）は spike-run-commit、この行は Gekidan の側（`gekidan new` と README）。リポジトリごとに 2 本に分けたのは依頼のとおり（合わせて 2 本まで）。作る順は spike-run-commit →（とりまとめ役が Kantoku の dev に入れて push、CI が通り、`kantoku` を作り直す）→ この行（after で縛った。s2-c1 は直したあとの `kantoku` で打つため）。`dev` にためる。版の番号は上げない。ここで「代理の答え」と書いたものは、とりまとめ役の読み（オーナーの言葉ではない）。
- `gekidan new` のプロジェクトで設定を有効にする（r1）のは代理の答えのお勧め（聞きたかったこと）。いまの `gekidan new` は `daihon init --v2` のあと `.daihon.toml` の末尾に `[commit]` と `approvals = true` を足している（Sakka が `gekidan/src/new.rs` を読んで確かめた事実）。同じ表に `spikes = true` を足せば済む。作り方は縛らない。`new.rs` の単体テストに、末尾が `[commit]\napprovals = true\n` で終わることを見るものがあり、書き換えが要る（締めの一覧に既存のテストの書き換えとして出る見込み。意図した書き換え）。
- README の #77 の項目は、#69 の項目（new-approve-commit の s3-c1 が見る）の近くに置く想定。#69 の項目と、それを見るチェックの文は変えない。r3 の「すでにあるプロジェクト」の書き方は代理の答えのとおり（`.daihon.toml` に 1 行足す）。
- 前からある行とのつながり（Sakka が確かめた事実）:
  - gekidan-new-project の s1-c1 と new-approve-commit の s1-c1 は、作ったあと `git status --porcelain` が空で `daihon validate` が通り、`[commit]` の表に `approvals = true` があることを見る。`spikes = true` を同じ表に足しても崩れない（`.daihon.toml` の中身全体を決め打つチェックは無い）。
  - new-approve-commit の s2-c1（承認の記録の commit）は、承認の commit を見るだけなので変わらない。
  - README の `gekidan status` を含む節を見る前からのチェック（gekidan-status・gekidan-ask・gekidan-new-project・enqueue-when-ready・new-approve-commit など）は語やコードの名前を見るだけで、項目が 1 つ増えても崩れない。
  - 英語の README のコードブロックの外（インラインコードの中も含む）にひらがなとカタカナを書かない（readme-english の s1-c1 ほか）。
  - 前からあるチェックの文は変えていない。
- チェックは本物のモデルを呼ばない（`KANTOKU_STRONG_MODEL` に `cmd:` の偽の強いモデル）。`GEKIDAN_HOME`・`KANTOKU_STATE_DIR`・`KANTOKU_DB_PATH` と git の名義を一時の値にして、オーナーの登録と git の設定に触らない（gekidan-new-project と同じ）。デーモンが実際に待たないことは、デーモンを起動して見るのでなく、デーモンが数える変更（`.kantoku/`・`.daihon/`・台本の `state/` の外）が残らないことで見る（デーモンを起動するチェックは時間がかかり、daemon-auto-fix がもう待つ理由を見ているため。Sakka の判断）。
- 直す前のコードで落ちるか（オーナーの決まり 12/8）: 直す前の入口は `spikes = true` を書かないので s1-c1 は落ちる。s2-c1 は設定が無いので結果と箱が commit されずに落ちる。s3-c1 は README に #77 の項目が無いので落ちる。**s3-c2 は直す前でも通る守りのチェック**（Quick start と英語の README の約束を崩さないため）。比べる相手 `f3ab30a` は、この行を書いた時点の Gekidan の `dev` の先頭。
- リスクフラグの条件にはどれも当たらない。P1 は、オーナーが残りの 4 本より先に置いたため。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: s1-c1 の準備（準備 N と同じもの）を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にし、それを呼ぶ s2-c1 には「自分用の置き場でビルドする」の一言を足して定義を変えた。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-09: 新しいプロジェクトで先行調査の結果と箱が commit される確かめと、README の項目を書いた
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
