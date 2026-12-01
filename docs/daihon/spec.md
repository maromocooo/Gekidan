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
チェックに書くコマンドの体系。印のないものは実装済みか、Daihon v2 の仕様（`docs/scenario-format.md`）にあるもの。【台本で決めた】は、この台本が仕様になるもの（名前は仮。実装で直したら Sakka が台本を直す）。

- `daihon`（台本ディレクトリのあるリポジトリで実行）
  - `daihon validate [パス]`、`daihon status [--json]`、`daihon context`、`daihon spec`、`daihon init`、`daihon migrate`
  - `daihon check <scenario-id> <check-id> --pass|--fail|--reset [--reason <文>]`、`daihon check spike <spike-id> --go|--conditional <条件>|--no-go --reason <文>`
  - `daihon approve persona <persona-id>`
  - `daihon diff [--since <git の ref>]`（作業中のファイルと ref を比べる。21 章の形で 1 行ずつ出す。変わったシナリオがなければ「変更なし」）
  - 【台本で決めた】`daihon status` は、シナリオの一覧のあとにペルソナの承認の状態（承認済み・未承認・承認後に変更あり）を出す
- `kantoku`（画面なしの CLI）
  - `kantoku daemon run|start|stop|status [--json] [--db P] [--state-dir D]`
  - `kantoku watch --root <リポジトリ> [--once | --interval <間隔>] [--scenario <id>] [--force] [--json]`、`kantoku watch --root <リポジトリ> --stop`、`kantoku status --root <リポジトリ> [--json]`
  - 【台本で決めた】`kantoku watch … --no-model`: モデル（判定モデルと強いモデル）を呼ばない。再実行用スクリプトと決め打ちの判定だけで確かめ、モデルが要るチェックは「モデル待ち」として報告して状態を変えない
  - 【台本で決めた】`kantoku watch … --json` の出力に、チェックごとの結果（`passed`・`failed`・`skipped`（この環境では実行できない）・`needs_model`・`stale_script`）と、モデルを呼んだ回数 `model_calls` を出す。コードが前回の見張りから変わっていないときは `skipped_run: true`（`state/` と `.kantoku/` の変化は数えない）
  - 【台本で決めた】`--interval` は `1m` 以上を受け付ける
  - 【台本で決めた】`kantoku spike run --root <リポジトリ> [<spike-id>]`、`kantoku spike list --root <リポジトリ> [--json]`: 先行調査を走らせる・結果と期限を見る
  - 【台本で決めた】`kantoku rehearse --root <リポジトリ> <scenario-id> [--persona <id>]`: Yakusha の通し稽古を 1 回走らせる
  - 【台本で決めた】`kantoku manual --root <リポジトリ> [--json]`: 人の確認が要る項目のリストを出す
  - 【台本で決めた】`kantoku notify --root <リポジトリ> --test`: 決まった形の知らせを試験用の出力先（`.kantoku/notifications.jsonl`）に 1 件出す
  - 【台本で決めた】`kantoku judge --root <リポジトリ> [--use local|cmd:<コマンド>]`、`kantoku judge log --root <リポジトリ> [--json]`: 判定モデルの設定と判定ログ
- `sakka`
  - `sakka write [--root <リポジトリ>]`（既定のコマンド）、`sakka prompt`、`sakka install --target claude|codex|agy`、`sakka summary [--since <git の ref>]`、`sakka consult --spike <id>`、`sakka consult --finding <id>`
