---
id: judge-select
---

## 概要
見張りの使用量を抑えるため、強いモデルを呼ぶ前に、軽い判定モデルが「このチェックは確かめ直すべきか」「結果は期待に合っているか」を判定する。判定モデルが自信を持てないときだけ、強いモデルに回す。
判定はすべてログに残し、あとで判定モデルを比べたり差し替えたりする材料にする。当面の判定モデルはモデルを使わない決め打ちで動く。

## 要件
- r1: 再実行用スクリプトのあるチェックはスクリプトで確かめ、ないチェックは判定モデルが確かめ直すかどうかを選ぶ
- r2: 判定モデルが決められないときだけ強いモデルに回り、強いモデルがなければモデル待ちと分かる
- r3: 判定はすべてログに残り、判定器ごとの件数と問いの種類で要約できる

## ステップ

### Step 1: 判定モデルが選ぶ
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-judge-select && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-judge-select && cd ~/Gekidan/.tmp/try-judge-select && git init -q && git add -A && git commit -qm base` のあと `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行する → `s1-c1` と `s1-c2` がスクリプトで `passed`、スクリプトのない `s2-c1` が判定モデルの判断で確かめ直さない（`kept`、`via: judge`）として出て、`model_calls` が `0`
  - covers: r1
- [auto] s1-c2: 続けて `kantoku judge --root . --use off` のあと `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行する → `s2-c1` が「判定が決められず、強いモデルが要る」として `needs_model` になり、`model_calls` は `0` のまま
  - covers: r2
- [auto] s1-c3: 続けて `kantoku judge --root . --use local` のあと `kantoku judge log --root .` と `kantoku judge log --root . --json` を実行する → `heuristic` の判定の件数が出て、JSON の `by_kind` に `log_matches` と `needs_reverify` がある
  - covers: r3

### Step 2: 自信がないときは強いモデルが確かめる
- [auto] s2-c1: 続けて `kantoku judge --root . --use off` のあと `KANTOKU_STRONG_MODEL=claude PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行し、`kantoku judge --root . --use local` で戻す → `s2-c1` が強いモデルで確かめられ（`recorded_by: model`）、`model_calls` が 1 以上で、スクリプトのある `s1-c1` と `s1-c2` には強いモデルを使っていない
  - covers: r2
