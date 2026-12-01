---
daihon: 2
project: gekidan
title: Gekidan
---

# Gekidan

Gekidan 自身の台本。Gekidan を使うオーナーの使い方をシナリオにしたもので、Gekidan の開発の受け入れ条件になる（Gekidan で Gekidan を作る）。
設計の出発点は `docs/gekidan-design.md`、形式は Daihon リポジトリの `docs/scenario-format.md`（第 2 部 v2）。

## 目的
ひとりで複数のプロダクトを AI エージェントに作らせている開発者が、シナリオ駆動の開発を少ない手間で回せるようにする。

- 台本（仕様・ペルソナ・シナリオ・手順）は、対話しながら Sakka が書く。オーナーが読むのはペルソナとシナリオの 1 行と、その差分まで。
- 開発が台本どおりに進んでいるかは、Kantoku の見張り役が台本の手順を実際に踏んで確かめ、誰が何を根拠に「通った」としたかを残す。
- 見張りの使用量は 3 段構え（モデルなしの再実行・判定モデル・強いモデル）で抑える。
- 技術的な難所は、リスクフラグと先行調査で先に片づける。予想しなかった詰まりは、1 画面で判断できる形で知らせる。
- Yakusha がペルソナとして通し稽古をして、人の確認を減らし、いらない機能を防ぐ。

## 対象
- ひとりで複数のプロダクトを AI エージェントに作らせている開発者（`personas/solo-dev.md`）

## 環境
- 主に macOS のノート PC。コードのある機械には Linux もある
- ターミナルで使う 3 つのコマンド: `daihon`（台本の形式と進み具合）、`kantoku`（画面なしの見張りとデーモン）、`sakka`（対話で台本を書く）
- Kantoku の macOS アプリ（画面）。使わずに CLI とコーディングエージェント（Claude Code・Codex・agy）だけで回すこともある
- 見本の台本は `~/Gekidan/Daihon/examples/v2`、v1 の見本は `~/Gekidan/Daihon/examples/scenarios`、試験台の CLI は `~/Gekidan/Daihon/examples/sample-project/sample-cli`

## 対象外
- 個々のプロダクトそのものの開発（Gekidan はそれを動かし、見張る道具）
- 外部のサービスへの登録や送信が要る機能（通知・判定とも、今は試験用の出力先と差し替え口まで）

## 制約
- 台本に書き込める範囲を守る。中身（仕様・シナリオ・要件・手順・ペルソナ）は Sakka だけ、状態（チェックと検証結果）は Kantoku と、人が使う `daihon check`・`daihon approve` だけが書く。作業エージェントと Yakusha は台本に書き込まない
- 台本の形式を解釈するのは Daihon の共通クレート `daihon-core` だけ。Kantoku と Sakka は自前のパーサを持たない
- テストでは本物のモデルを呼ばない（モックか決め打ちの実装を使う）
- 公開リポジトリに置くので、本名・メールアドレス・実在のホスト名や IP・鍵・トークンを台本にも状態にも書かない
- このリポジトリでは台本ディレクトリを `docs/daihon/` にする（`.daihon.toml`）。macOS では `daihon/` がサブモジュールの `Daihon/` とぶつかるため

## 用語
- 台本: `docs/daihon/` 以下の一式。中身（`state/` 以外）と状態（`state/`）に分かれる
- 見張り: Kantoku の見張り役が、台本の手順を踏んでチェックを確かめること
- 通し稽古: Yakusha がペルソナとして、手順を知らずにシナリオの目的に辿り着けるかを試すこと
- 先行調査: リスクフラグの付いた箇所が実装できるかを、着手の前に確かめること
- 試験用の出力先: 知らせを外部に送らず、`<リポジトリ>/.kantoku/notifications.jsonl` に 1 行ずつ書き出す先

## コマンド
チェックに書くコマンドの体系。2026-12-02 の夜の実装（各コマンドの `--help`）に合わせた。名前やオプションを実装で変えたら、Sakka が台本を直す。

- `daihon`（台本ディレクトリのあるリポジトリで実行。`--workdir <ディレクトリ>` で別の場所も指せる）
  - `daihon validate [パス]`: 形式チェック。エラーがあれば終了コード 1
  - `daihon status [--json]`: シナリオの一覧と進み具合・根拠、見送り、ペルソナの承認の状態（承認済み・未承認・承認後に変更あり）、先行調査、人の確認、未仕分けの発見
  - `daihon context [--scenario <id>] [--for worker|yakusha] [--persona <id>] [--json]`: 作業エージェント向け（仕様の目的と担当シナリオの手順）か、Yakusha 向け（ペルソナとシナリオの 1 行・概要だけ）の抜き出し
  - `daihon check <scenario-id> <check-id> --pass|--fail|--reset [--reason <文>] [--device <実機>] [--actor <名>]`
    - 土台確認: `--foundation [--target <試作の場所>]`。仮想テストの穴: `--fail --gap <仮想側の check-id>`
    - 先行調査の結果: `daihon check spike <spike-id> --go|--conditional <条件>|--no-go [--reason <根拠>] [--box <試作の場所>]`
  - `daihon approve persona <persona-id>`
  - `daihon diff [--since <git の ref>] [--json]`: 作業中のファイルと ref（既定 `HEAD`）を比べ、仕様 21 章の形で 1 行ずつ出す。変わったものがなければ「変更なし」
  - `daihon migrate [--dry-run] [--project <id>]`: v1 の台本から v2 の台本を作る（v1 のファイルは消さない）
  - `daihon tui`: 端末の画面で台本と進み具合を見て、人の確認の結果を記録する
  - `daihon spec`、`daihon init [--v2 --project <id> --title <名前>]`、`daihon init-integration claude|codex|agy`（作業エージェント向けのスキルと「台本に書き込まない」常時ルールを入れる）
- `kantoku`（画面なしの CLI。台本は `daihon-core` で読み、`daihon` コマンドには頼らない）
  - `kantoku daemon run|start|stop|status [--json] [--db <パス>] [--state-dir <ディレクトリ>]`、`kantoku daemon install|uninstall`（macOS の launchd）。`status` は止まっていれば終了コード 3
  - `kantoku watch --root <リポジトリ> [--once | --interval <間隔>] [--scenario <id>] [--force] [--no-model] [--rehearse] [--foreground] [--json]`、`kantoku watch --root <リポジトリ> --stop`、`kantoku status --root <リポジトリ> [--json]`
    - `--no-model`: 判定モデルも強いモデルも呼ばない。再実行用スクリプトだけで確かめ、モデルが要るチェックは `needs_model` として状態を変えない
    - `--json`: チェックごとの結果（`passed`・`failed`・`skipped`（この環境では実行できない）・`needs_model`・`stale_script`・`kept`（判定モデルが確かめ直さないと判断した））、モデルを呼んだ回数 `model_calls`、コードが前回から変わらず飛ばしたときの `skipped_run: true`（`state/` と `.kantoku/` の変化は数えない）
    - `--interval` は `1m` 以上。デーモンが動いていればデーモンが引き受ける
    - `--rehearse`: 自動のチェックが全部通ったシナリオで、見張りのあとに通し稽古をする（強いモデルが要る。`--no-model` とは一緒に使えない。既定は `.kantoku/rehearse.json` のとおりで、切ってある）
  - `kantoku spike list --root <リポジトリ> [--json] [--notify]`: 先行調査の問い・期限・結果・期限切れ・待っているシナリオ、先に片づける先行調査、次に着手できるシナリオ。`--notify` は期限切れを 1 回だけ知らせる
  - `kantoku spike run --root <リポジトリ> [<spike-id>] [--force] [--json]`: 強いモデルで先行調査を走らせ、可・条件つき可・不可と根拠を記録する。期限切れ・結果ありは `--force` なしでは走らせない
  - `kantoku rehearse --root <リポジトリ> <scenario-id> [--persona <id>] [--force] [--json]`: Yakusha の通し稽古を 1 回（強いモデル）。自動のチェックが全部通り、ペルソナが承認済みになるまでは断る
  - `kantoku fix --root <リポジトリ> [--scenario <id>] [--dry-run] [--yes] [--max-retries <回数>] [--worker claude|codex|agy] [--no-model] [--json]`: 修正ループ。`--dry-run` は `.kantoku/tasks/` に起票するだけ
  - `kantoku manual --root <リポジトリ> [--json] [--notify]`: 人の確認が要る項目（人の確認・土台確認・仮想テストの穴）のリスト。`--notify` は中身が変わったときだけ知らせる
  - `kantoku notify --root <リポジトリ> --test [--json]`: 決まった形の詰まりの知らせの見本を、試験用の出力先（`.kantoku/notifications.jsonl`）に 1 件出す
  - `kantoku judge --root <リポジトリ> [--use local|off|cmd:<コマンド>] [--json]`、`kantoku judge log --root <リポジトリ> [--json] [--compare <判定器 A> <判定器 B>]`: 判定モデルの表示・切り替え（`.kantoku/judge.toml`）と、判定ログの要約・比較
  - 終了コード 5 は、条件を満たさず何も走らせなかったこと（`rehearse`・期限切れの `spike run` など）
  - 環境変数: `KANTOKU_STRONG_MODEL=claude|codex|agy|none`（強いモデル。既定 `claude`）、`KANTOKU_WORKER=claude|codex|agy|none`（`fix` の開発役）、`KANTOKU_STATE_DIR`・`KANTOKU_DB_PATH`（デーモンの状態と DB の場所）、`KANTOKU_LAUNCHCTL=none`（`launchctl` を呼ばない）
  - 設定: `<リポジトリ>/.kantoku/notices.json`（詰まりの知らせ。例 `{"stuck": {"enabled": true, "unresolved_minutes": 120}}`）、`.kantoku/judge.toml`、`.kantoku/rehearse.json`
- `sakka`（すべて `--root <リポジトリ>` を受け付ける）
  - `sakka write [--agent claude|codex|agy]`（既定のコマンド）: 対話のあとに、形式チェックと今回の差分と、`state/` が変わっていたらその知らせを出す
  - `sakka prompt [--mode write|detail|consult|migrate] [--scenario <id>] [--spike <id>] [--finding <id>]`: 組み立てたプロンプトを出す（モデルは呼ばない）
  - `sakka consult --spike <id>`・`sakka consult --finding <id>`: 相談の対話
  - `sakka add "<要望>" [--yes]`: 一覧に 1 行足す案を出して書く（1 回だけエージェントを呼ぶ）
  - `sakka summary [--since <git の ref>]`、`sakka validate`、`sakka install --target claude|codex|agy`
  - 環境変数: `SAKKA_AGENT`（既定のエージェント）、`SAKKA_AGENT_CMD`（対話で起動するコマンドの差し替え）、`SAKKA_AGENT_ONESHOT_CMD`（`add` の差し替え）
