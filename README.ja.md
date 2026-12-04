# Gekidan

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
どこまで確かめ済みかは、Gekidan 自身の台本（`docs/daihon/`）で見られます。下の Quick start で道具をビルドしたあと、リポジトリのルートで次を打ちます。

```bash
export PATH="$(scripts/tools-dir.sh):$PATH"            # scripts/build-tools.sh でビルドした道具を使う
daihon status                                          # シナリオごとに、どこまで通ったか・誰が何を根拠に付けたか
daihon view --out "${TMPDIR:-/tmp}/gekidan-view.html"  # 同じ進み具合を 1 枚の HTML で見る
```

## このリポジトリにあるもの

- `docs/gekidan-design.md` — 全体の設計メモ。【方針】【合意】【仮決め】のラベルつき
- `docs/daihon/` — Gekidan 自身の台本（Daihon v2 形式。macOS では `daihon/` がサブモジュールの `Daihon/` とぶつかるので `docs/` の下に置き、`.daihon.toml` で指す）。Gekidan を使う人の使い方をシナリオにしたもので、開発の受け入れ条件
- `CLAUDE.md`／`AGENTS.md` — エージェントが作業するときの決まり（中身は同じ）

## Quick start

前もって要るのは git と Rust（`cargo`。[rustup](https://rustup.rs) で入ります）と、見本の試験台を動かす python3 だけです。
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

- 見本の写しと見張りの記録は `.quick-start/example/` にあります（git で無視しているフォルダ。記録は `.quick-start/example/daihon/state/`）。見本の原本（`Daihon/examples/v2`）と、clone の中の追跡しているファイルは変わりません。
- ビルドしたものは `CARGO_TARGET_DIR` があればそこ、なければ clone の一番上の `target/` の `release/` にあります（`scripts/tools-dir.sh` で場所が出ます）。置き場を残せば、2 回目からは変わった所だけがビルドされます。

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
