---
id: watch-once
---

## 概要
アプリを開かず、コードのある機械のターミナルから見張りを 1 回だけ走らせる。見張り役は台本の手順を実際に踏み、結果を、誰が何を根拠に付けたかと一緒に状態に残す。
落ちたチェックは理由の 1 行とともに残り、その環境で確かめられないものは確かめられなかったと分かる。見張りは台本の中身や作業中のコードを書き換えない。

## 要件
- r1: 画面なしのコマンド 1 つで、指定したリポジトリの見張りを 1 回走らせられる
- r2: 通ったチェックは、根拠（スクリプトと終了コード）と日時つきで状態に記録され、前の結果は履歴に残る
- r3: 落ちたチェックは、落ちた理由の 1 行つきで記録され、シナリオが「止まっている」と分かる
- r4: その環境で確かめられないチェックは、状態を変えずに、確かめられなかったと報告される
- r5: 見張りが書き換えるのは状態（`state/`）と作業用の場所（`.kantoku/`）だけで、台本の中身とコードは変わらない

## ステップ

### Step 1: 通ったチェックを根拠つきで残す
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-watch && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-watch && cd ~/Gekidan/.tmp/try-watch && git init -q && git add -A && git commit -qm base` のあと `PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json` を実行する → 終了コード 0 で、`daihon/state/scenarios/session-start.json` の `s1-c1` と `s1-c2` が `by: script`・`exit_code: 0`・今回の日時で記録され、前の結果は `history` に移っている
  - covers: r1, r2
- [auto] s1-c2: 続けて `git status --porcelain` を実行する → 変わったファイルとして出るのは `daihon/state/` の下だけ（`.kantoku/` は出ない）
  - covers: r5

### Step 2: 落ちたチェックと、確かめられないチェック
- [auto] s2-c1: 続けて `mkdir -p ~/Gekidan/.tmp/fake-bin && printf '#!/bin/sh\nexit 1\n' > ~/Gekidan/.tmp/fake-bin/sample-cli && chmod +x ~/Gekidan/.tmp/fake-bin/sample-cli` のあと `PATH="$HOME/Gekidan/.tmp/fake-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を実行し、`daihon status` を実行する → `session-start.json` の `s1-c1` が `failed` で、`evidence` に `exit_code: 1` と理由の 1 行が残り、`daihon status` で `session-start` が「止まっている」と出る
  - covers: r3
- [auto] s2-c2: 続けて `env PATH=/usr/bin:/bin "$(command -v kantoku)" watch --root . --once --scenario session-start --force --no-model --json` を実行する → `s1-c1` と `s1-c2` が「この環境では実行できない」（`skipped`）と報告され、`session-start.json` のそれぞれの結果は直前のまま変わらない
  - covers: r4
- [auto] s2-c3: 続けて `git diff --stat -- . ':!daihon/state'` を実行する → 何も出ない
  - covers: r5
