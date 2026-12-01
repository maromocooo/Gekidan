---
id: daemon-control
---

## 概要
見張りを定期的に回すデーモンは 1 本だけにする。ターミナルから起動・停止・状況の確認ができ、定期の見張りもそのデーモンに載る。
アプリとターミナルで別々のデーモンが二重に走ることはなく、止めれば定期の見張りも止まる。

## 要件
- r1: デーモンをコマンドで起動・停止でき、動いているかが分かる
- r2: 動いているときにもう一度起動しても、2 本目は立ち上がらない
- r3: 定期の見張りを登録すると、動いているデーモンが引き受けて走らせる
- r4: 定期の見張りの登録を外すと、走らなくなる

## ステップ

### Step 1: 起動する
- [auto] s1-c1: `export KANTOKU_STATE_DIR=$HOME/Gekidan/.tmp/try-daemon/state KANTOKU_DB_PATH=$HOME/Gekidan/.tmp/try-daemon/kantoku.db` のあと `kantoku daemon status` を実行する → 終了コード 3 で、止まっていると出る
  - covers: r1
- [auto] s1-c2: 続けて `kantoku daemon start` のあと `kantoku daemon status --json` を実行する → 終了コード 0 で、動いていることとプロセス番号が出る
  - covers: r1
- [auto] s1-c3: 続けて `kantoku daemon start` をもう一度実行し、`kantoku daemon status --json` を実行する → すでに動いていると出て、プロセス番号は直前と同じ
  - covers: r2

### Step 2: 定期の見張りを載せる
- [auto] s2-c1: 続けて `rm -rf ~/Gekidan/.tmp/try-daemon-repo && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-daemon-repo && git -C ~/Gekidan/.tmp/try-daemon-repo init -q && git -C ~/Gekidan/.tmp/try-daemon-repo add -A && git -C ~/Gekidan/.tmp/try-daemon-repo commit -qm base` のあと `kantoku watch --root ~/Gekidan/.tmp/try-daemon-repo --interval 1m --no-model` と `kantoku status --root ~/Gekidan/.tmp/try-daemon-repo --json` を実行する → 定期の見張りがデーモンに登録され、間隔 `1m` と次に走る時刻が出る
  - covers: r3
- [auto] s2-c2: 続けて `sleep 130` のあと `kantoku status --root ~/Gekidan/.tmp/try-daemon-repo --json` を実行する → 最後に見張りが走った時刻がこの 2 分ほどの間にあり、走らせたのがデーモンだと分かる
  - covers: r3
- [auto] s2-c3: 続けて `kantoku watch --root ~/Gekidan/.tmp/try-daemon-repo --stop` のあと `kantoku status --root ~/Gekidan/.tmp/try-daemon-repo --json` を実行する → 定期の見張りが登録されていないと出る
  - covers: r4

### Step 3: 止める
- [auto] s3-c1: 続けて `kantoku daemon stop` のあと `kantoku daemon status` を実行する → 終了コード 3 で、止まっていると出る
  - covers: r1
