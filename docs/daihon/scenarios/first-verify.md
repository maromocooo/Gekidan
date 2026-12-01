---
id: first-verify
---

## 概要
まだ一度も確かめていないチェックは、再実行するスクリプトがないので、強いモデルが台本の手順を実際に踏んで確かめる。そのとき、次からモデルなしで確かめ直せるように、再実行用のスクリプトを残す。
強いモデルの「できました」をそのまま信じず、残したスクリプトを Kantoku 自身が走らせた結果で記録する。強いモデルが使えない環境では、勝手に通ったにせず、モデル待ちとして分かるようにする。

## 要件
- r1: スクリプトのないチェックは、強いモデルが使えないとき、状態を変えずにモデル待ちと報告される
- r2: 強いモデルが使えるとき、初めてのチェックは強いモデルが確かめ、再実行用スクリプトが台本の状態に残る
- r3: 記録は、残したスクリプトを Kantoku が走らせた結果を根拠にし、強いモデルが付けたと分かる
- r4: 次の見張りからは、残したスクリプトの再実行だけで、モデルを呼ばずに確かめられる

## ステップ

### Step 1: 強いモデルがないとき
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-first && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-first && cd ~/Gekidan/.tmp/try-first && printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha と sample-cli init beta を実行し、sample-cli list を実行する → alpha と beta が 1 行ずつ出る' >> daihon/scenarios/session-start.md && git init -q && git add -A && git commit -qm base` のあと `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` と `ls daihon/state/scripts/session-start` を実行する → 足した `s2-c2` が `needs_model`（再実行用スクリプトがなく、強いモデルが設定されていない）として出て、`model_calls` が `0`、`ls` の出力に `s2-c2.sh` はない
  - covers: r1

### Step 2: 強いモデルが初回を確かめる
- [auto] s2-c1: 続けて `KANTOKU_STRONG_MODEL=claude PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行する → `s2-c2` が `passed` になり、`model_calls` が 1 以上で、`daihon/state/scripts/session-start/s2-c2.sh` ができている
  - covers: r2
- [auto] s2-c2: 続けて `daihon status --json` を実行する → `session-start` の `s2-c2` の記録が `by: model`（`actor` に `claude`）で、根拠に `daihon/state/scripts/session-start/s2-c2.sh` と終了コード `0` がある
  - covers: r3
- [auto] s2-c3: 続けて `PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --no-model --json` を実行する → `s2-c2` がスクリプトの再実行で `passed` になり、`model_calls` が `0`
  - covers: r4
