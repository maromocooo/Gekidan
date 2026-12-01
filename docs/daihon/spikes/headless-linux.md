---
id: headless-linux
deadline: 2026-12-09
risk:
  - real-device
---

## 問い
画面なしの kantoku を Linux の機械でビルドし、見本の台本で見張りを 1 回走らせて状態に記録できるか？

## 背景
見張りはコードのある機械で走る必要があり、オーナーのコードは Linux の機械にもある。`kantoku-cli` は Tauri に依存しない作りだが、2026-12-02 の夜は macOS の機械でしか確かめられなかった。デーモンは macOS では launchd に載せられるが、Linux では launchd がない。

## 合格条件
- p1: Linux の機械で Kantoku のリポジトリの `cargo build -p kantoku-cli --release` を実行する → 終了コード 0 で `kantoku` ができる
- p2: 見本の台本（`Daihon/examples/v2`）のコピーを git のリポジトリにして、試験台の CLI を `PATH` に入れて `kantoku watch --root . --once --scenario session-start --force --no-model` を実行する → `daihon/state/scenarios/session-start.json` に `by: script` の記録が増える
- p3: `kantoku daemon start` のあと `kantoku daemon status` を実行する → 終了コード 0 で、動いていると出る
- p4: 続けて `kantoku daemon stop` のあと `kantoku daemon status` を実行する → 終了コード 3 で、止まっていると出る

## 試し方
オーナーが普段コードを置いている Linux の機械で試す（先にコンテナで試してもよいが、結果は実機で付ける）。管理者の権限は使わず、利用者の権限だけで動かす。

## 不可のとき
- 見張りは macOS の機械だけで走らせ、Linux の機械のコードは git で受け取って見張る（範囲を縮める）
- デーモンをやめ、`kantoku watch --once` を OS の定期実行（cron や systemd のユーザータイマー）から呼ぶ（別方式）
- watch-on-linux を見送る
