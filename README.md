# Gekidan

Gekidan（劇団）は、シナリオ駆動で開発するための道具をまとめたエコシステムです。
「ユーザーがこう使う」という台本を先に書き、開発がその台本どおりに進んでいるかを見張ります。

| 名前 | 役割 | 置き場所 |
|---|---|---|
| [Daihon](https://github.com/maromocooo/Daihon)（台本） | 台本の形式と、読み書き・形式チェックの共通クレート | `Daihon/` |
| [Sakka](https://github.com/maromocooo/Sakka)（作家） | ユーザーと対話しながら台本を書くエージェント | `Sakka/` |
| [Kantoku](https://github.com/maromocooo/Kantoku)（監督） | 開発を動かし、見張る。デーモンと通知もここ | `Kantoku/` |
| Yakusha（役者） | ペルソナとして使ってみる AI ユーザー。Kantoku の見張り役のモード | `Kantoku/` の中 |

このリポジトリは親で、3 つをサブモジュールとして束ねています。

## このリポジトリにあるもの

- `docs/gekidan-design.md` — 全体の設計メモ。【方針】【合意】【仮決め】のラベルつき
- `docs/morning-report.md` — 夜間作業の報告（何が動くか、試す手順、仮決めの一覧）
- `docs/daihon/` — Gekidan 自身の台本（Daihon v2 形式。macOS では `daihon/` がサブモジュールの `Daihon/` とぶつかるので `docs/` の下に置き、`.daihon.toml` で指す）。Gekidan を使う人の使い方をシナリオにしたもので、開発の受け入れ条件
- `CLAUDE.md`／`AGENTS.md` — エージェントが作業するときの決まり（中身は同じ）

## 取得

```bash
git clone --recurse-submodules git@github.com:maromocooo/Gekidan.git
cd Gekidan
git submodule update --remote   # Daihon と Kantoku は dev、Sakka は main の先頭に合わせる
```

## 書き込める範囲

台本に書き込めるのは、役割ごとに決まっています。

| | 台本に書き込める範囲 |
|---|---|
| Sakka | 中身（仕様・シナリオ・要件・手順・ペルソナ） |
| Kantoku | 状態（チェックと検証結果）だけ |
| Yakusha | 書き込めない（発見は Sakka に渡す） |
| 作業エージェント | 書き込めない |
| 人 | 実機で確かめた結果の記録と、ペルソナの承認 |

使い方は `docs/morning-report.md` の「試す手順」を見てください。
