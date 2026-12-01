---
id: watch-rerun
---

## 概要
見張りを回すたびに使用量が増えないように、一度確かめた手順は、2 回目からはモデルを使わずに再実行だけで確かめる。前回の見張りからコードが変わっていなければ、見張りそのものを飛ばす。
手順が書き換わったチェックは、古いスクリプトで「通った」にせず、作り直しが要ると分かるようにする。

## 要件
- r1: 再実行用のスクリプトがあるチェックは、モデルを呼ばずに確かめられる
- r2: 見張りの結果に、モデルを呼んだ回数と、モデルが要るチェックが出る
- r3: 前回の見張りからコードが変わっていなければ、見張りを飛ばしたと分かる（状態ファイルの変化は数えない）
- r4: 定義が変わったチェックの古いスクリプトは再実行に使われず、作り直しが要ると報告される

## ステップ

### Step 1: モデルを使わずに確かめ直す
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-rerun && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun && cd ~/Gekidan/.tmp/try-rerun && git init -q && git add -A && git commit -qm base` のあと `PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json` を実行する → `s1-c1` と `s1-c2` がスクリプトの再実行で `passed` になり、出力の `model_calls` が `0` で、スクリプトのない `s1-c3` と `s2-c1` が `needs_model` として出る
  - covers: r1, r2
- [auto] s1-c2: 続けて `PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --json` を実行する → 前回からコードが変わっていないので見張りを飛ばしたと出て（`skipped_run: true`）、`daihon/state/scenarios/session-start.json` は変わらない
  - covers: r3

### Step 2: 書き換わったチェックは古いスクリプトを使わない
- [auto] s2-c1: 続けて `perl -pi -e 's/出力の行に/出力の 1 行目に/' daihon/scenarios/session-start.md` のあと `PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json` を実行する → `s1-c2` が `stale_script`（作り直しが要る）として出て再実行されず、`s1-c1` は再実行で `passed` のまま、`daihon status --json` で `s1-c2` が `stale` と分かる
  - covers: r4
