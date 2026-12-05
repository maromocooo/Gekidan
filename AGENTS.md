# Gekidan で作業するときの決まり

Gekidan は、Daihon・Sakka・Kantoku（と Yakusha）からなるエコシステムの親リポジトリです。
設計の出発点は `docs/gekidan-design.md`、受け入れ条件は `docs/daihon/`（Gekidan 自身の台本。`.daihon.toml` の `script_dir`）です。
このファイルと `AGENTS.md` は同じ中身です。直すときは両方を直します。

## リポジトリとブランチ

| フォルダ | 役割 | 普段のブランチ |
|---|---|---|
| `.`（Gekidan） | 全体設計、Gekidan 自身の台本 | `main` |
| `Daihon/` | 台本の形式と、読み書き・形式チェックの共通クレート | `dev` |
| `Sakka/` | 対話で台本を書くスキルと CLI | `main` |
| `Kantoku/` | 開発を動かす・見張る・デーモン・通知・Yakusha モード | `dev` |

- Daihon と Kantoku は `dev` で作業する。`main` は、公開して案内した状態を指す。`main` に入れるのは区切りごとで、毎回オーナーの OK をもらう。入れ方は早送りだけで、履歴は書き換えない。Sakka と Gekidan は、今までどおり `main` で作業する。
- 作業ブランチは、Daihon と Kantoku では `dev` から切って `dev` に、Gekidan と Sakka では `main` から切って `main` に merge する。
- Gekidan の `main` は、初めての人が clone する入口。Quick start の CI が落ちたら、次の作業より先に直す。
- Gekidan の `main` のサブモジュールは、Daihon と Kantoku の `dev` の先頭を指してよい。ただし、指してよいのは、修正ループの判定が「merge してよい」で、CI も通った commit だけ。サブモジュールを push したら、CI が通るのを確かめてから、Gekidan の `main` に入れる。
- 作業ブランチは git worktree で分ける。worktree は親の Gekidan ではなく、各サブモジュールのリポジトリ側で切り、置き場所は `~/Gekidan/.worktrees/<リポジトリ>/<ブランチ名>` にする。
- テストとビルドが通り、とりまとめ役がレビューしてから merge する。
- 判定のための見張り直しの前に、道具を必ずビルドし直す。実行ファイルがソースより古いまま出た判定では、merge しない。
- 修正ループ（`kantoku fix`）の最後の判定が「merge しない」のとき、とりまとめ役は自分の判断だけで merge しない。判定が誤りだと思っても、merge せずに止めて、判定の行・落ちたとされたチェック・自分の見立てを添えてオーナーに知らせる（詰まりの知らせと同じ扱い）。門を通る側が門を開けない。
- force push、履歴の書き換え、他人のブランチやタグの削除はしない。
- 4 つとも公開リポジトリ。push の前に、鍵・トークン・個人の情報（本名、メールアドレス、自宅の IP アドレスやホスト名など）が入っていないか確かめる。
- コミットの名義は `maromocooo <3402352+maromocooo@users.noreply.github.com>`。コミットや PR に Claude のセッションのリンクを入れない。

## 夜間作業の体制（2026-12-02 の指示）

- とりまとめ役は自分では実装しない。計画、割り振り、差分のレビュー、merge、報告だけを行う。
- 実装はサブエージェント（Opus 5.5）に任せる。同時に動かすのは 2 本まで。effort は high が基本で、xhigh は「Daihon v2 の共通クレートの設計」と「Kantoku の見張りとデーモンの一本化」の 2 つだけ。
- テストは、変更したクレートやパッケージだけを走らせる。全体のテストは merge の前に 1 回だけ。

## 守ること

- 作業は `~/Gekidan` の中だけで行う。ほかのフォルダ、ほかのユーザーのアカウント、Seguito 関係のファイルやプロセスには触らない。
- `~/Gekidan/.tmp/seguito-script` は、オーナーが使っている Seguito の台本。読み書きも、掃除（`.tmp` の片づけを含む）もしない。そこで動いている `sakka` などのプロセスにも触らず、待たない。自分が起動したプロセスの終わりは、プロセスの一覧ではなく、起動したときのプロセス番号か出力で確かめる。
- 作業記録（報告、改善点、作業ログ）は `docs/reports/` に置き、commit しない（`.gitignore` に入っている）。設計メモ（`docs/gekidan-design.md`）、台本（`docs/daihon/`）、`docs/design/` の見本は、これまでどおり追跡する。push 済みの履歴は書き換えない。
- `sudo` は使わない。Homebrew は入っていない。足りない道具は `~/Gekidan/.tools/` に入れる（Node は `~/Gekidan/.tools/node/bin`）。Rust は `~/.cargo/bin`。
- 外部への送信（通知、API キーが要るサービスへの登録など）はしない。通知は試験用の出力先（ファイル）だけにする。GitHub への push は除く。
- テストでは本物のモデルを呼ばない。モックか決め打ちの実装を使う。

## 設計の決まり

- 台本に書き込める範囲を守る。中身（仕様・シナリオ・要件・手順・ペルソナ）は Sakka だけ、状態（チェックと検証結果）は Kantoku だけ。作業エージェントと Yakusha は台本に書き込まない。人が実機で確かめた結果は `daihon check` で記録する。
- エージェント（とりまとめ役、開発役、サブエージェント）は `by: human` で記録しない。`daihon check` と、ページ（`daihon view --serve`）の記録のボタンは、人が自分で確かめたときだけ使う。人の確認でない結果（CI の run など）は、それと分かる形で、根拠（run の URL など）を添えて残す。
- 台本の形式を解釈するコードは Daihon の共通クレート `daihon-core` だけに置く。Kantoku と Sakka は自前のパーサを持たない。
- 設計メモのラベル（【方針】【合意】【仮決め】【提案】）を尊重する。【仮決め】はオーナーが朝に覆すことがある。覆しやすいように、設定や差し替え口で切り替えられる作りにする。
- 迷ったら止まらずに、より元に戻しやすいほうを選んで進め、報告に書く。

## 道具の使い方

```bash
export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/.tools/node/bin:$HOME/.cargo/bin:$PATH"
```

- `~/Gekidan/.tools/bin/` の `daihon`・`kantoku`・`sakka` は、各サブモジュールの `target/release/` を指すリンク。見張り（`kantoku watch`）はこの実行ファイルで確かめるので、サブモジュールのコードを変えたら、そのフォルダで `cargo build --release` を打って作り直す。
- Kantoku の修正ループ（`kantoku fix`）の開発役として呼ばれたときは、`~/Gekidan` の中のサブモジュールのフォルダ（`Daihon/` など）を、いま checkout されているブランチのまま直接直す。worktree は作らない。ブランチの切り替え、commit、push はしない（とりまとめ役がレビューして行う）。台本（`docs/daihon/`）は書き換えない。
- 開発役は git stash・git reset・git clean を使わない。前からあった失敗かどうかを確かめたいときは、作業中のフォルダを触らずに、別の写し（git worktree）で確かめる。
- 修正ループの開発役が変えてはいけないのは、試験台の原本（`Daihon/examples/` など、道具のリポジトリにある見本）と、台本・チェックの定義・再実行用スクリプト（台本の `state/scripts/`）。チェックと製品や試験台が食い違っていたら、自分で合わせずに、詰まりとして報告する（どこがどう食い違うかを書く）。見本を一時フォルダに写して修正ループを回すときの、写した先（`bin/sample-cli` など）は、開発中のプロダクトそのものなので、開発役が直してよい。原本を変えるのは、オーナーの指示があるときだけ。
- 一時ファイルは `~/Gekidan/.tmp/` の下に作る。
