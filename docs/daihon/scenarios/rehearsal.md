---
id: rehearsal
---

## 概要
自動のチェックが全部通っても、手順を知らない人がシナリオの目的に辿り着けるとは限らない。そこで Yakusha がペルソナを演じ、手順を見せられないまま目的に辿り着けるかを 1 回通しで試し、人の確認を減らし、いらない機能を見つける。
画面操作を伴う通し稽古は使用量を一番食うので、走らせるのは自動のチェックが全部通り、オーナーがペルソナを承認したあとの 1 回だけにする。見つかった台本の穴や不満は、Sakka が仕分ける発見として渡る。

## 要件
- r1: 自動のチェックが全部通るまで、またペルソナが承認されるまでは通し稽古をせず、理由と次の一手が出る
- r2: Yakusha に渡すのはペルソナとシナリオの 1 行と概要だけで、手順・要件・チェックは渡さない
- r3: 通し稽古の結果はシナリオの状態に残り、見つかったことは Sakka への発見になって相談のコマンドが案内される
- r4: 見張りのあとの自動の通し稽古は、モデルを使わない見張りでは走らない

## ステップ

### Step 1: 条件を満たすまでは走らない
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-rehearse && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rehearse && cd ~/Gekidan/.tmp/try-rehearse && git init -q && git add -A && git commit -qm base && KANTOKU_STRONG_MODEL=none kantoku rehearse --root . session-start` を実行する → 終了コード 5 で「通し稽古をしません（session-start）」と、auto のチェックがまだ全部は通っていない（通った 3 / 4）ことと、次の一手 `kantoku watch --root … --once --scenario session-start` が出る
  - covers: r1
- [auto] s1-c2: 続けて `KANTOKU_STRONG_MODEL=none kantoku rehearse --root . session-handoff` を実行する → 終了コード 5 で、ペルソナ `two-machine-dev` が承認後に変更ありであることと、次の一手 `daihon approve persona two-machine-dev` が出る
  - covers: r1
- [auto] s1-c3: 続けて `daihon context --scenario session-start --for yakusha` を実行する → ペルソナ `solo-dev` の定義と、シナリオの 1 行「作業セッションを作り、一覧で確かめる」と概要が出て、`sample-cli init`・`s1-c1`・`## 要件` はどこにも出ない
  - covers: r2
- [auto] s1-c4: 続けて `kantoku watch --root . --once --scenario session-start --force --rehearse --no-model` を実行する → 終了コード 2 で、`--rehearse` と `--no-model` は一緒に使えないと出る
  - covers: r4

### Step 2: 通し稽古をする
- [auto] s2-c1: 続けて `KANTOKU_STRONG_MODEL=claude PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku rehearse --root . session-start --force` を実行する（見本の試験台 CLI は `s1-c3` の作成日時の表示を作っていないので、条件を飛ばす `--force` を付ける）→ 通し稽古の結果が出て、`daihon status` の `session-start` に今日の日時の通し稽古の結果が出る。発見があれば `daihon/state/findings/` に `from: yakusha` のファイルができ、出力に `sakka consult --finding <id>` が案内される
  - covers: r3
