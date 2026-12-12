# Gekidan

[![Quick start](https://github.com/maromocooo/Gekidan/actions/workflows/quick-start.yml/badge.svg?branch=main)](https://github.com/maromocooo/Gekidan/actions/workflows/quick-start.yml)
[![gekidan](https://github.com/maromocooo/Gekidan/actions/workflows/gekidan.yml/badge.svg?branch=main)](https://github.com/maromocooo/Gekidan/actions/workflows/gekidan.yml)

[English](README.md) | **日本語**

Gekidan（劇団）は、シナリオ駆動で開発するための道具をまとめたエコシステムです。
「ユーザーがこう使う」という台本を先に書き、開発がその台本どおりに進んでいるかを見張ります。

| 名前 | 役割 | 置き場所 |
|---|---|---|
| [Daihon](https://github.com/maromocooo/Daihon)（台本） | 台本の形式と、読み書き・形式チェックの共通クレート | `Daihon/` |
| [Sakka](https://github.com/maromocooo/Sakka)（作家） | ユーザーと対話しながら台本を書くエージェント | `Sakka/` |
| [Kantoku](https://github.com/maromocooo/Kantoku)（監督） | 開発を動かし、見張る。デーモンと通知もここ | `Kantoku/` |
| Yakusha（役者） | ペルソナとして使ってみる AI ユーザー。Kantoku の見張り役のモード | `Kantoku/` の中 |

このリポジトリは親で、3 つをサブモジュールとして束ねています。

デスクトップのアプリ（Kantoku のアプリ）は macOS のみで、見張りと CLI（`daihon`・`kantoku`・`sakka`）は Linux でも動きます。

## いまの段階

Gekidan はまだ若いプロジェクトです。確かめ済みの所と、まだ確かめていない所があります。
v0.2.0 を clone してテストを回すと、2026-12-10 から、見本の先行調査の期限が過ぎたせいでテストが落ちますが、どこも壊れていません。v0.2.1 で直しました（`example-deadline-steady`）。
v0.2.0 の Sakka は、Linux ではエージェントを起こせませんでした。v0.2.1 で直しました（`sakka-prompt-in-file`）。
`SAKKA_AGENT_CMD` で起動のコマンドを自分で決めていて、`{prompt}` も `{prompt_file}` も入れていないときは、最後の引数が、指示の全文ではなく、指示のファイルを読むように言う短い文になりました。

どこまで確かめ済みかは、Gekidan 自身の台本（`docs/daihon/`）で見られます。下の Quick start で道具をビルドしたあと、リポジトリのルートで次を打ちます。

```bash
export PATH="$(scripts/tools-dir.sh):$PATH"            # scripts/build-tools.sh でビルドした道具を使う
daihon status                                          # シナリオごとに、どこまで通ったか・誰が何を根拠に付けたか
daihon view --out "${TMPDIR:-/tmp}/gekidan-view.html"  # 同じ進み具合を 1 枚の HTML で見る
```

Gekidan 自身の開発で（いまのところ macOS と Claude Code だけで）使い込んでいて、Gekidan の台本で通っている所:

- 見張り `kantoku watch` は、モデルなしでチェックを再実行し、誰が何を根拠に付けたかを残す（`watch-once`・`watch-rerun`）。
- 修正ループ `kantoku fix` は、Gekidan の開発でこれまでに 30 本ほど回した。毎回、最後に台本全体を見張り直して merge してよいかを言い切り、その判定に従った（`recheck-before-merge`・`rerun-before-done`）。
- `sakka write` は Gekidan 自身の台本を書いて台本の変更だけを commit し、`daihon view` のページで承認と人の確認を記録している（`sakka-auto-commit`・`browser-view`）。

手で 1 回通した所:

- 空のプロジェクトでメンテナが Sakka と対話して新しい台本を書き、見張り、修正ループで通す所までは、macOS と Claude Code で 1 回、手で通した（2026-12-04）。Gekidan 自身の台本のチェックとしては、まだ確かめていない（`write-script` と `review-changes` はまだ通っていない）。
- 入口とデーモンは、メンテナが macOS と Claude Code で 1 回、本物で試した（2026-12-07）。捨ててよい小さなプロジェクトを `gekidan new` で作り、秘書の役のエージェントが `gekidan ask` で頼み、ペルソナは人が承認し、デーモン `kantoku auto-fix`（上限は 1 日 2 本・1 本 30 分）が順番待ちの 2 本を 1 本ずつ回して、どちらも試行 1 回でそのプロジェクトの `dev` に入れた。

まだ確かめていない所:

- Sakka・見張り・修正ループは Claude Code（`claude`）でしか動かしておらず、`codex` や `agy` のようなほかのエージェントでは動かしていない。
- 機能としてはあるが、Gekidan の台本ではまだ確かめていない所: Yakusha の通し稽古（`rehearsal`。通し稽古はまだ一度も走らせていない）、判定モデル（`judge-select`）、デスクトップのアプリで台本を見る画面（`app-view`）、Linux の実機での見張り（`watch-on-linux`）。CI が Linux で確かめる範囲はリポジトリごとに違う。Daihon と Sakka はビルドとテスト（`cargo test`）、Gekidan は `gekidan` のビルドとテストと Quick start、Kantoku は CLI のビルドとモデルなしの見張り 1 回とデーモンの起動・停止と、3 つのクレート（`kantoku-cli`・`kantoku-core`・`kantoku-judge`）のテスト。Kantoku のデスクトップのアプリは、CI でビルドもテストもしていない。CI の結果を確かめるシナリオ `linux-ci-pass` は通った。Daihon・Sakka・Kantoku の 3 つの道具は、CI の Linux でビルドとテストまで通っている。通ったと言う根拠は、`daihon ci record` で残した CI の run の記録で、人の確認ではない。道具は run を確かめていない（run そのものは見ていない）。確かめ済みなのは CI の Linux でのビルドとテストまでで、人が実機の Linux で Sakka との対話や修正ループまで使ったことはまだ無い。そのため `watch-on-linux` は、まだ確かめていない所に残っている。
- 2026-12-07 の試しで本物ではまだ見ていない所（2 本とも 1 回で入った）: デーモンがオーナーの判断待ちで止まる道（`owner_decision`）、エージェントの使用量の上限で止まる道（`agent_limit`）、その日の本数が `runs_per_day` に達したあと 3 本めを始めない所、1 本の時間の上限（`run_time`）で打ち切られる所（2 本とも上限よりずっと早く終わった）。

道具の出す文（`daihon`・`kantoku`・`sakka` の出力と、Sakka のスキルの文）は、ほとんどが日本語です。

## このリポジトリにあるもの

- `docs/gekidan-design.md` — 全体の設計メモ。【方針】【合意】【仮決め】のラベルつき
- `docs/daihon/` — Gekidan 自身の台本（Daihon v2 形式。macOS では `daihon/` がサブモジュールの `Daihon/` とぶつかるので `docs/` の下に置き、`.daihon.toml` で指す）。Gekidan を使う人の使い方をシナリオにしたもので、開発の受け入れ条件
- `gekidan/` — 入口の道具 `gekidan`（自分のワークスペースを持つ Rust のクレート）。`scripts/build-gekidan.sh` でビルドする
- `CLAUDE.md`／`AGENTS.md` — エージェントが作業するときの決まり（中身は同じ）

## Quick start

前もって要るのは git と Rust 1.89 以上（`cargo`。[rustup](https://rustup.rs) で入ります）と、見本の試験台を動かす python3 だけです。
好きな場所で次を打つと、`daihon`・`kantoku`・`sakka` を clone の中でビルドし、見本の台本を 1 回見張ります。
モデルも API の鍵も GitHub の ssh の鍵も使いません。PATH に道具を置いたり、リンクを張ったりする必要もありません。

```bash
git clone --recurse-submodules https://github.com/maromocooo/Gekidan.git
cd Gekidan
scripts/build-tools.sh     # daihon・kantoku・sakka を clone の中でビルドする（CARGO_TARGET_DIR があればそこに）
scripts/watch-example.sh   # 見本の台本を .quick-start/example/ に写して、モデルなしで 1 回見張る
```

見張りは `session-start` の自動の確認を再実行用スクリプトで通し、`session-handoff` などのチェックで落ちて止まります。
止まった所は、見本の試験台（`sample-cli`）でわざと作っていない所（`handoff` と `watch`）です。
見張りが未完成の所を見つけて止まるのを見るのが、この見本の目的です。出力の最後に、止まったチェックが出ます。
`session-handoff/s1-c1` に「スクリプトの作り直しが要る」と出るのも見本の一部で、チェックの定義を変えたあとの見え方を見せるため、わざと古い再実行用スクリプトを置いています。
見本の台本のページは、見張りのあとに `scripts/view-example.sh` を打つと見られます。`.quick-start/` の下に 1 枚の HTML を書き出して、その場所を出します。`--serve`（と `--port <番号>`）を付けると、ボタンで記録できるページを 127.0.0.1 で出します。

- 見本の写しと見張りの記録は `.quick-start/example/` にあります（git で無視しているフォルダ。記録は `.quick-start/example/daihon/state/`）。見本の原本（`Daihon/examples/v2`）と、clone の中の追跡しているファイルは変わりません。
- ビルドしたものは `CARGO_TARGET_DIR` があればそこ、なければ clone の一番上の `target/` の `release/` にあります（`scripts/tools-dir.sh` で場所が出ます）。置き場を残せば、2 回目からは変わった所だけがビルドされます。

## 自分のプロジェクトで使い始める

Quick start のあと、ビルドした道具を自分のプロジェクトで使えます。
自分のプロジェクトの git のリポジトリ（台本がまだ無くてかまいません）で、次を打ちます。`/path/to/Gekidan` は、自分の clone のフォルダに置き換えます。

```bash
export PATH="$(/path/to/Gekidan/scripts/tools-dir.sh):$PATH"   # daihon・kantoku・sakka を PATH に入れる
sakka install --target claude          # Sakka のスキルを .claude/skills/sakka/ に入れる
sakka write                            # Sakka と対話して台本を書く。形式チェックが通ると台本の変更だけが commit される
kantoku watch --once                   # 台本を 1 回見張る
kantoku fix --root . --scenario <id>   # 落ちたシナリオに要るものを開発役に作らせ、見張り直す
daihon view --serve                    # 自分がやることと進み具合を http://127.0.0.1:8787 のページで見る
```

- エージェントの CLI が要ります。既定は Claude Code（`claude`）です。Sakka と見張りがこれを呼び、その CLI に自分でログインしたものを使うので、上のコマンドのために別の鍵は要りません。
- ほかのエージェントを使うときは `codex` か `agy` を選びます。Sakka は `sakka install` に `--target`、`sakka write` に `--agent` を付け（たとえば `sakka install --target codex` と `sakka write --agent codex`）、見張りの強いモデルは `KANTOKU_STRONG_MODEL` で選びます（たとえば `KANTOKU_STRONG_MODEL=codex`）。
- 見張りで落ちたあとに `kantoku fix` を打つと、シナリオの落ちたチェックからタスクを起こし、開発役に渡す前に `[y/N]` で確認を聞きます（開発役は既定で `claude`。`--worker` で替えられます）。最後に台本全体を見張り直し、出力の最後の行に merge してよいかの判定が出ます。判定は台本のチェックが通ったことを言うだけで差分の中身は見ないので、merge の前に差分を自分で読んでください。
- 人が自分で行うことがあります。ペルソナを読んで `daihon approve persona` に id を付けて承認すること（コマンドは Sakka が出します）と、`[manual]` のチェックを実機で自分で確かめることです。`daihon view --serve` のページには、どちらにもボタンがあります。
- まだ確かめていないこと: 上のコマンドは、メンテナが空のプロジェクトで Sakka と対話して台本を書き、見張り、修正ループで通す所までを、macOS と Claude Code で 1 回、手で通しました（2026-12-04）。ただし Gekidan 自身の台本のチェック（`write-script`・`review-changes`）としては、まだ確かめていません。Claude Code 以外のエージェントで Sakka・見張り・修正ループを動かすことも、まだ確かめていません。

## いくつものプロジェクトを 1 か所で見る（`gekidan status`）

入口の道具 `gekidan` は、3 つの道具の上に載せる薄い扉です。プロジェクトを 1 回登録しておくと、`gekidan status` で、プロジェクトごとに、進んでいることと自分待ちを 1 か所で見られます。

```bash
scripts/build-gekidan.sh                                     # gekidan を daihon・kantoku・sakka と同じ置き場にビルドする（場所は scripts/tools-dir.sh で出る）
export PATH="$(scripts/tools-dir.sh):$PATH"                  # gekidan は daihon・kantoku・sakka を PATH から呼ぶ
gekidan project add /path/to/your/project --name my-app      # プロジェクトを登録する（絶対パスで残る）
gekidan project list                                         # 登録の一覧。外すときは gekidan project remove my-app
gekidan status                                               # 登録したプロジェクトを 1 画面で見る
gekidan status --json                                        # 同じ中身を、エージェントやスクリプト向けの形で出す
```

- プロジェクトごとに、シナリオの状態ごとの数、修正ループの順番待ちと入った理由、見張りの状態、自分待ち、頼んで Sakka が足した行と変えた行（直近 7 日）、ページを開くコマンド（`daihon view`）が出ます。
- 自分待ちは 4 種類で、それぞれ次に打つコマンドが付きます。`approval`（承認。`daihon approve persona <id>` を自分の端末で打つ）、`manual`（人の確認。`kantoku manual` か `daihon view --serve` のページ）、`decision`（判断。詰まりの発見を `sakka consult --finding <id>` で仕分ける。先行調査が不可・条件つき可・期限切れになったものも、続け方を `sakka consult --spike <id>` で相談する。ページで判断のカードになる先行調査と同じもの）、`question`（質問。Sakka が聞いたことに `sakka answer` で答える）です。
- `--json` では、`projects` の配列を持つ 1 つのオブジェクトが出ます。1 つずつ `name`・`path`・`progress`・`waiting`・`changes`・`page`・`error` を持ちます。
- `daihon`・`kantoku`・`sakka` の `--json` を読むだけで、台本のファイルは自分で読まず、登録の置き場のほかはどのファイルも書き換えません。読めないプロジェクトや見つからない道具があっても、そのプロジェクトに `error` が出るだけで、ほかのプロジェクトは出ます（終了コードは 0）。
- 登録の置き場は、`GEKIDAN_HOME` があればそこ、無ければ `$XDG_CONFIG_HOME/gekidan` か `~/.config/gekidan` です。
- 承認と人の確認を記録するコマンドはありません。出てきたコマンドで、自分で記録します。目印 `DAIHON_AGENT` があるエージェントからも、同じように使えます。
- `gekidan build-info` は、`kantoku build-info`・`daihon build-info`・`sakka build-info` と同じ形で、実行ファイルを作ったときの commit、ソースの場所（このリポジトリの `gekidan/`）、作ったときといまのソースのハッシュ、いまのソースと同じか（同じ／違う／比べられない）を出します。`gekidan build-info --json` では、キーがちょうど `name`（`gekidan`）・`version`（`gekidan --version` の版と同じ）・`commit`・`source`・`source_hash`・`source_hash_now`・`source_check`（`same`・`different`・`unknown`）の 1 つのオブジェクトを出します。終了コードは 0 です。ハッシュはファイルの中身から作り、時刻は見ません。作り直すたびに、そのときのソースのハッシュが実行ファイルに入ります。
- 環境変数 `GEKIDAN_BUILD_SOURCE` に場所を渡すと、`gekidan build-info` はそこをいまのソースとして比べ、`source` にもその場所が出ます。その場所が無いときは `source_check` が `unknown`、`source_hash_now` が `null` で、終了コードは 0 のままです。`kantoku fix` は判定の前に、`PATH` の `gekidan` にも `build-info --json` で聞くので、Gekidan の修正ループが古い入口のまま判定を出すことはありません。

### 新しいプロジェクトを作って始める（`gekidan new`）

`gekidan new` は、新しいプロジェクトを別のリポジトリ（例: Gekidan の外に置くプラグイン）として作り、入口に登録します。作ったらすぐ `gekidan ask` で頼めます。

```bash
gekidan new ~/src/herd-plugin --name herd-plugin                          # 作って、雛形を置いて、登録する
gekidan new ~/src/herd-plugin --name herd-plugin --title "群れのプラグイン"  # 台本の表示名も付ける
gekidan new ~/src/codex-app --name codex-app --agent codex --json         # Codex 向けのスキルを入れる。1 つの JSON で返す
gekidan ask herd-plugin "ペインの一覧を見たい"                             # 続けて、最初の頼みを出す
```

- 置き場は必ず書きます。まだ無いフォルダか、空のフォルダにします。
- 作るものは順に、`dev` のブランチの Git のリポジトリ（`git init`）、台本の雛形（`daihon init --v2 --project <名前>`。`--title` があれば渡す。`.daihon.toml` に `[commit]` の表の `approvals = true` と `spikes = true` も足す）、Sakka のスキル（`sakka install --target <エージェント>`。`--agent` は `claude`・`codex`・`agy` のどれかで、既定は `claude`）、それらを全部入れた最初の commit（スキルのフォルダも入れるので、作業中のフォルダに変更は残りません）、`--name` での登録です。
- GitHub のリポジトリは作らず、リモートも足さず、外には何も送りません。リモートが要るときは自分で足します。
- commit の名義は、その機械の git の設定のままです（Gekidan が名義を推測することはありません）。`user.name`・`user.email` が無いときは、作ったものを残して登録し、commit はせずに終了コード 1 で終わり、打つコマンド（`git config` と `git commit`）を出します。
- 置き場にもうファイルがあるとき（`gekidan project add <置き場> --name <名前>` で登録だけする口を案内します）、名前がもう登録されているとき、名前がプロジェクトの id の形（小文字・数字・`-`）でないとき、中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるとき（修正ループや Sakka の実行の中から呼ばれたとき）は、何も作らずに 0 でない終了コードで断ります。
- 返事には、作った場所、登録した名前、最初の commit、次にすること（`gekidan ask <名前> "<やりたいこと>"`）が出ます。`--json` では `ok`・`name`・`path`・`commit`・`registered`・`next` があります。
- 最初の頼みでペルソナが足されると、`gekidan ask` は承認が要るペルソナと、自分の端末で打つ `daihon approve persona <id>` を返し、そのシナリオは順番待ちに入りません。`gekidan status` の自分待ちに承認として出ます。
- 承認の記録は道具が commit します（[#69](https://github.com/maromocooo/Gekidan/issues/69)）。`gekidan new` で作ったプロジェクトの `.daihon.toml` には `[commit]` の表の `approvals = true` が入っていて（最初の commit に入ります）、`daihon approve persona` は承認の記録 `daihon/state/approvals.json` だけを、その場でいまのブランチ（`dev`）に commit します。作業中のフォルダに承認の記録の変更は残らず、ほかの場所に clone しても、ペルソナは承認済みと出ます。commit しないとき（デーモンが修正ループを回しているあいだ、git の名義が無いとき、HEAD がブランチを指していないとき）も、承認そのものは済み、承認の記録を commit するために打つコマンドが出ます。ほかのプロジェクトでは、`.daihon.toml` の `[commit]` の表に `approvals = true` を書くと有効になります。
- 先行調査の結果と試作の箱も道具が commit します（[#77](https://github.com/maromocooo/Gekidan/issues/77)）。`gekidan new` で作ったプロジェクトの `.daihon.toml` には `[commit]` の表の `spikes = true` も入っていて（最初の commit に入ります）、`kantoku spike run` は結果を記録したその場で、先行調査の結果 `daihon/state/spikes/<id>.json`、置いた発見（不可・条件つき可のとき）、試作の箱（`prototypes/` の下の `prototypes/<id>/`）のファイル（箱が無視するファイルは入れません）だけを、いまのブランチ（`dev`）に commit します。作業中のフォルダに `.kantoku/`・`.daihon/` の外の変更は残らないので、デーモンが「commit していない変更がある」と見て待つことはなく、ほかの場所に clone しても結果と箱があります。commit しないとき（デーモンが修正ループを回しているあいだ、git の名義が無いとき、HEAD がブランチを指していないとき）も、結果は記録され、commit するために打つコマンドが出ます。すでにあるプロジェクトでは、`.daihon.toml` の `[commit]` の表に `spikes = true` を 1 行足すと有効になります（表が無ければ表も書きます）。
- 最初の頼みだけでなく、2 回めからの `gekidan ask` でもペルソナが書き足されることがあります。そのときは、`daihon approve persona` に id を付けてもう一度承認するまで、そのペルソナを使う行は順番待ちに入りません（[#70](https://github.com/maromocooo/Gekidan/issues/70)）。

### やりたいことを文で頼む（`gekidan ask`）

`gekidan ask` に、やりたいことを文で渡すと、Sakka が 1 回で一覧の 1 行と詳細（要件・手順・チェック）まで書き、質問が残らなければ、足した・変えたシナリオがそのまま修正ループの順番待ちに入ります。

```bash
gekidan ask my-app "セッションの名前を後から変えたい"          # 文を引数で渡す
gekidan ask my-app --file request.md                         # ファイルで渡す
echo "セッションの名前を後から変えたい" | gekidan ask my-app -  # 標準入力で渡す
gekidan ask my-app "セッションの名前を後から変えたい" --json   # エージェントやスクリプト向けに 1 つの JSON で返す
```

- 文を依頼のファイル（見出しに「やってほしいこと」を含む `## ` 見出しの下に文）にして、登録した場所で `sakka brief --json` を 1 回呼びます。依頼のファイルには、1 行のあとに詳細まで書くよう頼む文が入ります。
- すぐ順番待ちに入る（`kantoku fix --enqueue <シナリオ> --root <場所>`、入った理由は「作る」）のは、Sakka が形式チェックのエラーなしに書け、質問が残らず（`questions` が空）、承認が要るペルソナも無い（`approvals` が空）ときだけです。入れるのは、差分の `+ `・`~ ` の行のシナリオです。質問が残ったとき、承認待ちのペルソナがあるとき、`kantoku` が断ったとき（依存 `after` が通っていないなど）は入れず、理由を返します。
- 返事には、足した行と変えた行が 1 行ずつ必ず出ます。あとから読んで、止めたいものは `kantoku fix --dequeue <シナリオ>` で外せます。あわせて、質問と答えるコマンド（`gekidan answer` と問答の id）、自分の端末で承認するペルソナ、順番待ちに入れたものと入れなかったもの（理由つき）、そのプロジェクトをデーモンが回しているか（回していなければ、回すコマンド `kantoku auto-fix --enable --root <場所>` か、手で回すコマンド `kantoku fix --root <場所>`）が出ます。
- `--json` では、`ok`・`project`・`session`・`changes`・`questions`・`approvals`・`enqueued`・`not_enqueued`（1 つずつ `scenario`・`reason`）・`commit`・`daemon`（`auto_fix`）を持つ 1 つのオブジェクトが出ます。Sakka が書けなかったときは `ok` が `false` で、何も順番待ちに入れず、終了コードは 0 になりません。
- 読んでから入れたいときは、登録の置き場（`GEKIDAN_HOME` など）の `config.json` に `{"enqueue": "review"}` と書きます。`review` のときは順番待ちに入れず、読んでから打つ `kantoku fix --enqueue` のコマンドを返します。`enqueue` が無いか `now` のときは、すぐ入れます（既定）。
- プロジェクトごとに選ぶときは、`gekidan project set <プロジェクトの名前> --enqueue now|review|default` を打ちます。`now` はすぐ入れる、`review` は入れない、`default` はプロジェクトの設定を消して全体の設定に従います。値は `projects.json` のそのプロジェクトの項目の `enqueue` に残り、ほかのプロジェクトを登録したり外したりしても消えません。`gekidan project list --json` の各項目に `enqueue`（設定が無ければ `null`）が出ます。登録していない名前・ほかの値・`--enqueue` の無い形は、何も変えずに終了コード 2 で断ります。`GEKIDAN_INSIDE_RUN` があるときも断ります。
- 効く順は、プロジェクトの設定（`enqueue`）、`config.json` の `enqueue`、既定の `now` です。プロジェクトの設定が `config.json` より先に効きます。`gekidan ask`・`gekidan answer` の `--json` と `gekidan status --json` の各プロジェクトには、効いている値 `enqueue_mode` と、その出どころ `enqueue_source`（`project`・`config`・`default`）が出ます。
- プロジェクトの設定が `review` のときは、`gekidan ask`・`gekidan answer`・預かりの頼み・入口の待つ役のどれも順番待ちに入れず、`enqueue_wait` は `null` です。`not_enqueued` の各行には `scenario`、`reason`（戻すコマンド `gekidan project set <名前> --enqueue now` を含む）、`command`（`kantoku fix --enqueue <シナリオ> --root <場所>`）があり、読んでから `command` を打てば入ります。待つ役がもう待っている行は待ち続け、`now` に戻すと入ります。`gekidan status` には、そのプロジェクトに戻すコマンドを含む 1 行が出ます。
- デーモンがそのプロジェクトの修正ループを回しているあいだ（`.kantoku/auto-fix-running.json` があり、その `pid` のプロセスが動いている）は、Sakka は台本を書き始めずに断ります（`sakka brief` が終了コード 75）。そのとき `gekidan ask` は断らずに、頼みを登録の置き場の `held/`（`GEKIDAN_HOME/held/<プロジェクトの名前>/`）に預かり、終了コード 0 で終わります。返事には、預かったこと、預かりの id、回しているシナリオ、書き始める見込み（`ends_by`）が出ます。`--json` では `held`（`id`・`scenario`・`ends_by`・`waiter_pid`）があり、`enqueued` は空の配列です。
- 預けたとき、入口は待つ役のプロセスを 1 つ起こして終わります（頼んだ側は待ちません）。待つ役は、`.kantoku/auto-fix-running.json` が無くなるか古くなる（`pid` のプロセスが動いていない）のを見て、預かった頼みを預かった順に Sakka に書かせ、上と同じ条件で順番待ちに入れて、預かりを消します。見る間隔は 10 秒で、`GEKIDAN_HOLD_POLL`（`1s` の形）で変えられます。また 75 で断られたら預かりを残して待ち続け、ほかの理由で書けなかったときは、理由を預かりに書いて、その預かりはもう書かせません。
- 預かっている頼みは `gekidan status` に出ます（`--json` では `progress.held`。1 つずつ `id`・`at`・`summary`・`error`）。待つ役がいない預かり（機械を起こし直したときなど）があり、失敗の理由も無ければ、`gekidan status` と `gekidan ask` が待つ役を起こし直します。`gekidan status` は起こすだけで、自分では台本も預かりも書き換えません。
- 中から呼ばれた印 `GEKIDAN_INSIDE_RUN`（空でない値）がある所からは、`sakka` も `kantoku` も呼ばずに断ります。Kantoku は修正ループの開発役に、Sakka は起動するエージェントに、この印を付けます。修正ループや Sakka の実行の中から呼ばれたエージェントが、自分で次の仕事を増やせないようにするためです。目印 `DAIHON_AGENT` だけの呼び手（秘書など、外から呼ぶエージェント）は、目印の無いときと同じに頼めて、頼みは順番待ちまで通ります。`daihon check`・`daihon approve`・ページの記録のボタンは今までどおり `DAIHON_AGENT` があれば断るので、そうしたエージェントは承認や人の確認を記録できません。
- 台本のファイルは自分では読み書きせず、3 つの道具のコマンドを呼ぶだけです。

### 返ってきた質問に答える（`gekidan answer`）

`gekidan ask` で質問が返ってきたら、`gekidan answer` で答えます。Sakka が前の問答を踏まえて台本の続きを書き（`sakka answer`）、質問が残らなければ、その問答のシナリオが `gekidan ask` と同じ条件で修正ループの順番待ちに入ります。

```bash
gekidan answer my-app --id q1 --yes                          # 1 つの質問に「はい」で答える
gekidan answer my-app --id q1 --no                           # 「いいえ」で答える
gekidan answer my-app --id q1 --text "名前は 40 文字までにする"  # 文で答える
gekidan answer my-app --id q1 --yes --by proxy               # 本人の代わりに答える（代理）
gekidan answer my-app answers.json                           # 答えのファイルで、いくつもの質問にまとめて答える
gekidan answer my-app --id q1 --yes --session <問答の id> --json
```

答えの文は、`--text -`（`--text=-` も同じ）で標準入力から渡せます。引用符つきのヒアドキュメント（`<<'EOF'`）で渡すと、`$`・バッククォート・引用符がそのまま残るので、文の中の記号を気にしなくてかまいません。

```bash
gekidan answer my-app --id q1 --text - <<'EOF'
名前は 40 文字までにする。$HOME や `バッククォート`、"二重" や '一重' の引用符もそのまま
EOF
```

- 答えは `--yes`・`--no`・`--text <文>` のどれか 1 つです。`--by owner`（省いたとき）は本人の答え、`--by proxy` は代理の答えで、Sakka にもそのとおりに渡ります。
- `--text -` のときは、答えの文を標準入力から読みます。末尾の改行だけを除き、途中の改行と、記号・引用符・バッククォートは手を加えずにそのまま Sakka に渡します（文をシェルに通しません）。ほかは `--text <文>` と同じです（`--by`・`--session`・`--json`、`DAIHON_AGENT` があるときの代理の答え、順番待ち、デーモンが回しているあいだの預かり）。標準入力が空か空白と改行だけのとき、`--text -` と `--yes`・`--no`・`--text <文>` を一緒に付けたときは、Sakka のエージェントを起動せず、何も書き換えずに断ります（空のときの理由には「標準入力」が入ります）。
- 答えのファイルは `sakka answer` と同じ JSON です。`answers` の配列に、1 つずつ `id`（質問の id）・`answer`（`yes`・`no`・`other`）・`text`（`other` のときは必須）・`by`（`owner`・`proxy`）を書きます。中身はそのまま Sakka に渡ります。
- `--session` を省くと、残っている質問にその id を持つ問答（`sakka sessions --json`）を使います。当たる問答が 2 つ以上あれば、問答の id を出して断るので、`--session <問答の id>` で選びます。
- `sakka answer --session <問答の id> --json` を 1 回呼び、質問が残らず（`questions` が空）、承認が要るペルソナも無い（`approvals` が空）なら、その問答で足した・変えたシナリオ（前の回の差分を含む）を順番待ちに入れます（`kantoku fix --enqueue <シナリオ> --root <場所>`、入った理由は「作る」）。`config.json` の `enqueue` が `review` なら入れません。`sakka sessions` には最後の回の差分しか残らないので、入口は回ごとの差分を `GEKIDAN_HOME/sessions/<プロジェクトの名前>/<問答の id>.json` に控えます。
- 返事（人が読む文と `--json`）は `gekidan ask` と同じ形です。今回足した行・変えた行（前の回の分は `prior_changes`）、残った質問と答えるコマンド、順番待ちに入れたもの・入れなかったものが出ます。
- 知らない質問の id・問答・プロジェクト、形の合わない答え（`--yes`・`--no`・`--text` のどれも無い、2 つ以上ある、`--by` が `owner`・`proxy` のどちらでもない）は、Sakka のエージェントを起動せず、何も書き換えずに、理由を出して 0 でない終了コードで断ります。中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときは、どの質問かを調べる前に、`sakka` も `kantoku` も呼ばずに断ります。
- 目印 `DAIHON_AGENT` だけがある呼び手（秘書など、外から呼ぶエージェント）からの `gekidan answer` は受け付けます。その答えは、`--by` を省いても `--by proxy` を付けても、目印の値つきの代理の答えとして記録し、Sakka にも代理の答え（答えのファイルの `by` は `proxy`）として渡します。目印のある呼び手は本人の答えを渡せません。`--by owner` を付けたときや、答えのファイルに `by` が `owner` の答えが 1 つでもあるときは、`sakka` も `kantoku` も呼ばず、何も書き換えずに、`DAIHON_AGENT` を含む理由を出して 0 でない終了コードで断ります。目印が無いときは今までどおりです（`--by` の既定は `owner`、答えのファイルの `by` もそのまま渡します）。
- 答えるたびに、答えの記録を `GEKIDAN_HOME/answered/<プロジェクトの名前>.jsonl` に残します。1 つずつ、プロジェクト・問答の id・質問の id・問い・答え（`yes`・`no`・文）・答えた側（`owner`＝本人／`proxy`＝代理）・目印の値（目印があったときだけ）・日時を持ちます。`--json` の返事には `answered_by`（`by` と `agent`。目印が無ければ `agent` は `null`）が出ます。
- `gekidan status` には、プロジェクトごとに「代理が答えた質問」（直近 7 日。仮決めで、`config.json` の `"proxy_answer_days"` で変えられます）が出ます。あとで読んで直せるようにするためです。1 つずつ、問い・答え・目印の値（あれば）・日時と、直したいときに打つコマンド（`gekidan ask <プロジェクトの名前> <文>` で直しを頼む形）が出ます。`--json` では各プロジェクトの `proxy_answers`（1 つずつ `session`・`id`・`summary`（問い）・`answer`・`agent`（目印の値。無ければ `null`）・`at`・`next`）です。目印なしで `--by proxy` を付けて答えたもの（`agent` は `null`）も出ます。自分待ち（`waiting`）には入れず、本人の答えは出ません。
- `gekidan status` には、プロジェクトごとに「順番待ちに入れられる行」が、自分待ちとは別に出ます。`--json` では各プロジェクトの `enqueue_ready`（1 つずつ `scenario`・`session`（その行を足した・変えた問答の id）・`next`（入れるコマンド `kantoku fix --enqueue <シナリオ> --root <場所>`））です。候補は、直近の「頼んで足した行・変えた行」の `+ `・`~ ` の行のシナリオのうち、その問答に質問が残っておらず、順番待ちにまだ入っていないもので、`kantoku fix --enqueue <シナリオ> --check` が入れられる（`would_add`）と答えたものだけが出ます（ペルソナの承認待ち、依存 `after` が通っていない、作り終わった、などの行は出ません）。入れられるようになると（ペルソナを承認したあとなど）次の `gekidan status` で出て、入れたあとは出ません。`gekidan status` は自分では入れません。`next` に出る `kantoku fix --enqueue` のコマンドを、人か秘書が打って入れます。
- デーモンがそのプロジェクトの修正ループを回しているあいだ（`sakka answer` が終了コード 75）は、頼みと同じく答えを `GEKIDAN_HOME/held/<プロジェクトの名前>/` に預かり、回し終わったら待つ役が Sakka に書かせて、同じ条件で順番待ちに入れます。`--json` では `held`（`id`・`ends_by` など）が出ます。

### あとで入れられるようになる行（入口の待つ役）

`gekidan ask`・`gekidan answer`・預かりの待つ役が、あとで解ける理由で行を順番待ちに入れられなかったときは、入口がその行を覚えておき、入れられるようになったら自分で入れます。だれかが様子を見てコマンドを打つ必要はありません。

- あとで解ける理由は、ペルソナの承認待ちと、`kantoku fix --enqueue` が断ったこと（依存 `after` のシナリオがまだ通っていない、など）です。その行（シナリオと問答の id）を `GEKIDAN_HOME/enqueue-wait/<プロジェクトの名前>/waiting/` に待つ行として覚え、そのプロジェクトの待つ役（`gekidan __enqueue-wait <名前>`）が動いていなければ 1 つ起こします。質問が残って入れなかった行は待ちません。`config.json` が `{"enqueue": "review"}`（読んでから入れる）の回は、承認待ちのペルソナがあっても、どの行も待ちません。
- `--json` の返事には `enqueue_wait` が出ます。待つ行が無ければ `null`、あれば `scenarios`（待つ行のシナリオ）・`waiter_pid`・`until`（待つのをやめる日時）です。人が読む返事には、待つ行ごとに「入れられるようになったら入口が入れる」と出ます。
- 待つ役は 1 分ごとに待つ行を確かめます（`GEKIDAN_ENQUEUE_POLL` で変えられます。`1s`・`2m` の形）。`enqueue_ready` と同じ絞り方で、その問答に質問が残っておらず、順番待ちにまだ無く、`kantoku fix --enqueue <シナリオ> --check --json` が `would_add` と答えたときだけ、`kantoku fix --enqueue <シナリオ> --root <場所> --json` で入れます（入った理由は「作る」）。`already` なら入れずに待つのをやめ、`refused` なら待ち続けます。
- 設定 `config.json` は確かめるたびに読み直します。`enqueue` が `review` のあいだは入れずに待ち、`now` に戻る（または `enqueue` が無くなる）と入れます。
- 待つのは、待ち始めてから 7 日までです（`GEKIDAN_ENQUEUE_MAX_WAIT` で変えられます。`2s`・`3h`・`7d` の形）。過ぎたら入れずに待つのをやめます。やめた行も、入れられるようになれば、今までどおり `enqueue_ready` に入れるコマンドつきで出ます。待つ役は、待つ行が無くなったとき、そのプロジェクトの登録が無くなったとき、登録の置き場が無くなったときに終わります。
- 承認は今までどおり人が自分の端末で `daihon approve persona <id>` を打ちます。待つ役は順番待ちに入れるだけで、承認も人の確認も記録せず、Sakka も呼ばず、台本のファイルを読み書きせず、commit もしません。自分の記録（待つ行・入れた行・待つのをやめた行）は `GEKIDAN_HOME/enqueue-wait/` の下にだけ書きます。
- `gekidan status` には、プロジェクトごとに、待つ行（`--json` では `progress.enqueue_waiting`。1 つずつ `scenario`・`session`・`since`・`until`）、待つ役（`progress.enqueue_waiter`。pid、いなければ `null`）、直近 7 日に入口の待つ役が入れた行（`progress.auto_enqueued`。1 つずつ `scenario`・`session`・`at`）が出ます。人が読む形では、待つ行は「入れられるようになったら入口が入れる」、入れた行は「入口が入れた」と出ます。`enqueue_ready` は今までどおり出ます。
- 待つ行があるのに待つ役がいない（機械を起こし直したときなど）ときは、`gekidan status` と `gekidan ask` が待つ役を起こし直します。`gekidan status` は起こすだけで、自分では入れず、プロジェクトのどのファイルも書き換えません。`GEKIDAN_INSIDE_RUN` がある所から呼ばれた `gekidan status` は待つ役を起こさず、その印のある待つ役は何も入れずに終わります。

### 頼んだことを取り消す（`gekidan cancel`）

`gekidan ask` で頼んだあとで「やめた」と思ったら、修正ループが回り始める前なら、問答の id か預かりの id を指して取り消せます。

```bash
gekidan cancel my-app --session <問答の id> [--json]   # 問答の id は gekidan ask・gekidan answer の --json の session
gekidan cancel my-app --held <預かりの id> [--json]    # 預かりの id は gekidan ask の --json の held.id
```

- `--session` と `--held` は、どちらか 1 つだけを付けます。
- `--session` では、その問答で入口が足した・変えた行（入口の控えにある行）を 1 つずつ見て、回し始めていない行を取り消します。修正ループの順番待ちにある行は順番待ちから外し（`kantoku fix --dequeue` と同じ。`from` は `queue`）、入口の待つ役が待っている行は待ち合わせから外し（`from` は `wait`）、質問が残っていてまだどこにも入っていない行はそのまま取り消します（`from` は `questions`）。取り消した問答には `GEKIDAN_HOME/cancelled/<プロジェクトの名前>/` に印が残り、待つ役はその問答の行を入れず、`gekidan status` の `enqueue_ready` にも出ません。その問答に `gekidan answer` で答えると、Sakka を呼ばずに、取り消したことを理由に断ります。
- `--held` では、まだ Sakka が書いていない預かりの頼みを外します。預かりの待つ役は、それを Sakka に渡しません。
- 回し始めた行は取り消しません。いまデーモンが回している行（そのプロジェクトの `.kantoku/auto-fix-running.json` の `scenario` か `runs` にある行）は、理由 `running` で `not_cancelled` に出て、順番待ちにも残ります。順番待ちにも待ち合わせにも無く、質問も残っていない行（回し終えた・外された）は、理由 `not_waiting` で出ます。
- Sakka が書いた行と commit は台本に残ります。`gekidan cancel` は台本のファイルを読み書きせず、commit も戻しません。回している修正ループも止めません。行を消したいときは `gekidan ask` で頼みます。
- `--json` を付けると、出力は 1 つの JSON のオブジェクトだけで、`ok`・`project`・`session`（`--held` のときは `null`）・`held`（`--held` のときは `id` と外したかの `cancelled`。`--session` のときは `null`）・`cancelled`（取り消した行ごとに `scenario` と、どこから外したかの `from`〔`queue`・`wait`・`questions`〕）・`not_cancelled`（取り消せなかった行ごとに `scenario` と `reason`〔`running`・`not_waiting`〕）・`error`（無ければ `null`）があります。人が読む形では、取り消した行と取り消せなかった行が理由つきで 1 行ずつ出ます。
- 終了コード:
  - `0`: 取り消せなかった行が 1 つも無い。
  - `3`: 取り消せなかった行が 1 つ以上ある（取り消せる行は取り消す）。
  - `2`: 断った（何も取り消さない）。登録していないプロジェクトの名前、入口の控えに無い問答の id、無い預かりの id、口の使い方の誤り（`--session` と `--held` の両方か、どちらも無い）のとき。理由に名前か id が入り、`--json` では `ok` が `false` です。
- `gekidan status` には、プロジェクトごとに、直近 7 日に取り消した問答（`--json` では `progress.cancelled`。1 つずつ `session`・`scenarios`・`at`）が出ます。人が読む形では「取り消した」の語で出ます。
- `GEKIDAN_INSIDE_RUN` がある所（修正ループや Sakka の実行の中）から呼ばれたときは、`GEKIDAN_INSIDE_RUN` を含む理由で断り、何も取り消しません。目印 `DAIHON_AGENT` だけなら、`gekidan ask` と同じく受け付けます。

## 取得（開発する人向け）

```bash
git submodule update --remote   # Daihon と Kantoku は dev、Sakka は main の先頭に合わせる
```

サブモジュールの URL は https です。ssh で push したい人は、`git -C <名前> remote set-url --push origin git@github.com:maromocooo/<名前>.git` で、手元の push の先だけ ssh にできます。

## 書き込める範囲

台本に書き込めるのは、役割ごとに決まっています。

| | 台本に書き込める範囲 |
|---|---|
| Sakka | 中身（仕様・シナリオ・要件・手順・ペルソナ） |
| Kantoku | 状態（チェックと検証結果）だけ |
| Yakusha | 書き込めない（発見は Sakka に渡す） |
| 作業エージェント | 書き込めない |
| 人 | 実機で確かめた結果の記録と、ペルソナの承認 |

使い方は、各サブモジュールの README を見てください。

## ライセンス

次のどちらかのライセンスを選んで使えます。

- MIT License（[LICENSE-MIT](LICENSE-MIT)）
- Apache License, Version 2.0（[LICENSE-APACHE](LICENSE-APACHE)）

とくに断りがない限り、このプロジェクトに取り込まれることを意図して送られた貢献（Apache-2.0 のライセンスで定めるもの）は、追加の条件なしに、上の 2 つのライセンスの両方で提供されるものとします。
