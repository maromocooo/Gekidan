---
id: headless-linux
deadline: 2026-12-09
risk:
  - third-party-app
---

## 問い
画面なしの kantoku を CI の Linux（GitHub Actions の ubuntu-latest）でビルドし、見本の台本で見張りを 1 回走らせて状態に記録し、デーモンを起動・停止できるか？

## 背景
見張りはコードのある機械で走る必要があり、オーナーのコードは Linux の機械にもある。`kantoku-cli` は Tauri に依存しない作りだが、2026-12-02 の夜は macOS の機械でしか確かめられなかった。デーモンは macOS では launchd に載せられるが、Linux では launchd がない。
手元の Mac Studio には Linux もコンテナも無く、Studio から Ubuntu の機械への ssh は設定しない（オーナー）。OSS として公開することを優先し、まず GitHub Actions の Linux で確かめる。実機の Ubuntu での確認は、watch-on-linux に着手するときに行う。

## 合格条件
- p1: Linux の機械で Kantoku のリポジトリの `cargo build -p kantoku-cli --release` を実行する → 終了コード 0 で `kantoku` ができる
- p2: 見本の台本（`Daihon/examples/v2`）のコピーを git のリポジトリにして、試験台の CLI を `PATH` に入れて `kantoku watch --root . --once --scenario session-start --force --no-model` を実行する → `daihon/state/scenarios/session-start.json` に `by: script` の記録が増える
- p3: `kantoku daemon start` のあと `kantoku daemon status` を実行する → 終了コード 0 で、動いていると出る
- p4: 続けて `kantoku daemon stop` のあと `kantoku daemon status` を実行する → 終了コード 3 で、止まっていると出る

## 試し方
Kantoku のリポジトリの CI（`.github/workflows/ci.yml`）で、GitHub Actions の ubuntu-latest の上で p1〜p4 をそれぞれ別のステップとして走らせ、run のステップごとの結果で合格条件を付ける。管理者の権限（`sudo`・`apt`）は使わず、利用者の権限だけで動かす。
結果は「CI の Linux で」の可・条件つき可・不可として記録し、根拠に run とステップを書く。実機の Ubuntu では確かめない（watch-on-linux に着手するときに回す）。
同じ CI で Daihon と Sakka も Linux でビルドとテストを走らせるが、この先行調査の合否には入れない（linux-ci-pass で扱う）。

## 不可のとき
- Linux で落ちた所を linux-ci-pass で直してから、試し直す
- 見張りは macOS の機械だけで走らせ、Linux の機械のコードは git で受け取って見張る（範囲を縮める）
- デーモンをやめ、`kantoku watch --once` を OS の定期実行（cron や systemd のユーザータイマー）から呼ぶ（別方式）
- watch-on-linux を見送る
