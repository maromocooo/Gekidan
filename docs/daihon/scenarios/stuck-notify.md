---
id: stuck-notify
---

## 概要
リスクフラグで防げなかった予想外の詰まりで、何時間も黙って止まっていないようにする。解けない詰まりは、早めに、決まった形の知らせで届く。
知らせは 1 画面で判断できる形（止まっている「できること」、試したことと駄目だった理由、原因の見立てと確からしさ、選択肢とその影響、止まっている間も進んでいる作業）に固め、同じ詰まりで何度も鳴らさない。決めるための相談は Sakka に渡る。今は外部には送らず、試験用の出力先に書く。

## 要件
- r1: 知らせは決まった形で、外部に送らずに試験用の出力先に書かれる
- r2: 見張りで同じチェックが設定した時間より長く落ち続けたら、詰まりの知らせが出る
- r3: 同じ詰まりの知らせは 1 回だけで、見張りを繰り返しても増えない
- r4: 知らせと同じ中身が Sakka への発見として残り、本文に相談のコマンドが入る

## ステップ

### Step 1: 知らせの形
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-stuck && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stuck && cd ~/Gekidan/.tmp/try-stuck && git init -q && git add -A && git commit -qm base && kantoku notify --root . --test` を実行する → 終了コード 0 で、出した先が `.kantoku/notifications.jsonl`（`test-file`）と出て、本文に「■ 止まっている」「■ 試したこと」（各 1 行の `→ だめ:` つき）「■ 原因の見立て」（確からしさの % つき）「■ 選択肢」（A〜C と影響）「■ 止まっている間も進んでいる作業」が順に並ぶ
  - covers: r1

### Step 2: 見張りで落ち続けたら知らせる
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-stuck && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stuck && cd ~/Gekidan/.tmp/try-stuck && git init -q && git add -A && git commit -qm base && mkdir -p .kantoku ~/Gekidan/.tmp/fake-bin && printf '%s\n' '{"stuck": {"enabled": true, "unresolved_minutes": 1}}' > .kantoku/notices.json && printf '#!/bin/sh\nexit 1\n' > ~/Gekidan/.tmp/fake-bin/sample-cli && chmod +x ~/Gekidan/.tmp/fake-bin/sample-cli` のあと `PATH="$HOME/Gekidan/.tmp/fake-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` と `ls .kantoku` を実行する → `s1-c1` と `s1-c2` が落ちるが、まだ `notifications.jsonl` はない
  - covers: r2
- [auto] s2-c2: 続けて `sleep 70` のあと `PATH="$HOME/Gekidan/.tmp/fake-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を実行し、`cat .kantoku/notifications.jsonl` を実行する → 見張りの出力に「落ち続けているため詰まりの知らせを出した」と出て、`notifications.jsonl` に `kind` が `stuck` で、きっかけが「1 分たっても解けていない」、試したことに 2 回の見張りの結果が並ぶ知らせがある
  - covers: r2
- [auto] s2-c3: 続けて `ls daihon/state/findings` を実行し、できた `f-…-session-start-stuck-1.json` を読む → `from` が `watcher`、`kind` が `stuck` で、`detail` が知らせの本文と同じで、最後に `sakka consult --finding f-…-session-start-stuck-1` がある
  - covers: r4
- [auto] s2-c4: 続けて `wc -l < .kantoku/notifications.jsonl` を控えてから `PATH="$HOME/Gekidan/.tmp/fake-bin:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model` を実行し、もう一度 `wc -l < .kantoku/notifications.jsonl` を実行する → 行の数が変わらない
  - covers: r3
