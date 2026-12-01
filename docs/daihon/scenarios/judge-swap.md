---
id: judge-swap
---

## 概要
どの判定モデルを使うかは、使ってみないと決められない。外部のサービスに登録せずに、設定だけで判定モデルを差し替え、同じ問いへの答えを判定ログで比べてから決められるようにする。
ローカルの判定モデルや外部の判定サービスの包みは、決まった約束の小さなコマンドとして差し込む。いつでも既定の決め打ちに戻せる。

## 要件
- r1: 今の判定モデルと、設定とログの場所が分かる
- r2: 外部コマンドを判定モデルとして設定で差し込め、見張りがそれを使う
- r3: 同じ問いへの 2 つの判定器の答えを、判定ログで比べられる
- r4: 既定の判定モデルに戻せる

## ステップ

### Step 1: 差し替える
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-judge-swap && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-judge-swap && cd ~/Gekidan/.tmp/try-judge-swap && git init -q && git add -A && git commit -qm base && kantoku judge --root .` を実行する → `判定モデル: heuristic` と、設定 `.kantoku/judge.toml` がまだないこと（既定値: local）、判定ログ `.kantoku/judge/log.jsonl` の場所が出る
  - covers: r1
- [auto] s1-c2: 続けて `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force` のあと `kantoku judge --root . --use "cmd:sh $HOME/Gekidan/Kantoku/crates/kantoku-judge/tests/fixtures/judge_ok.sh"` を実行する → `判定モデルを切り替えました: cmd:sh` と出て、`.kantoku/judge.toml` に `kind = "command"` と、`program = "sh"` が書かれている
  - covers: r2

### Step 2: 同じ問いで比べて、戻す
- [auto] s2-c1: 続けて `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force` のあと `kantoku judge log --root .` を実行する → `cmd:sh: 3 total` と `heuristic: 3 total` の 2 行が出る
  - covers: r2, r3
- [auto] s2-c2: 続けて `kantoku judge log --root . --compare heuristic cmd:sh` を実行する → `common questions: 3` と、両方が答えた問いの一致の数（`agreement: 3 of 3`）が出る
  - covers: r3
- [auto] s2-c3: 続けて `kantoku judge --root . --use local` のあと `kantoku judge --root .` を実行する → `判定モデル: heuristic` に戻っている
  - covers: r4
