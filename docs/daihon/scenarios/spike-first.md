---
id: spike-first
---

## 概要
リスクフラグの付いたシナリオは、その上に作ったものがやり直しにならないように、先行調査で実装できるかを先に確かめる。先行調査の結果が出るまで、そのシナリオには見張りも作業も始めず、ほかの着手できるシナリオを進める。
先行調査は強いモデルができるだけ本物の条件で試し、可・条件つき可・不可を根拠と再現できる試作の場所つきで残す。

## 要件
- r1: どの先行調査を先に片づけるか、どのシナリオがその結果を待っているか、次に着手できるシナリオはどれかが分かる
- r2: 先行調査の結果が出るまで、待っているシナリオは見張りも修正ループも始まらない
- r3: 先行調査が可になると、待っていたシナリオが依存待ちでなくなる
- r4: 強いモデルが先行調査を走らせると、結果が根拠と試作の場所つきで残る

## ステップ

### Step 1: 先に片づけるものが分かる
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-spike-first && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-spike-first && cd ~/Gekidan/.tmp/try-spike-first && git init -q && git add -A && git commit -qm base && kantoku spike list --root .` を実行する → `global-hotkey` が「未決」で待っているシナリオに `hotkey-resume` と出て、`先に片づける先行調査: global-hotkey`、`次に着手できるシナリオ: session-start` と出る
  - covers: r1
- [auto] s1-c2: 続けて `KANTOKU_STRONG_MODEL=none PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --force --no-model --json` を実行する → 結果のチェックに `hotkey-resume` のものが 1 つもない
  - covers: r2
- [auto] s1-c3: 続けて `daihon context --scenario hotkey-resume` を実行する → `依存待ち: spike:global-hotkey（結果が出るまで着手しない）` と出る
  - covers: r2

### Step 2: 結果が出たら着手できる
- [auto] s2-c1: 続けて `daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/` のあと `daihon status` を実行する → 先行調査の欄で `global-hotkey` が「可」になり、`hotkey-resume` の行から `依存待ち: spike:global-hotkey` が消えている
  - covers: r3
- [auto] s2-c2: `rm -rf ~/Gekidan/.tmp/try-spike-run && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-spike-run && cd ~/Gekidan/.tmp/try-spike-run && git init -q && git add -A && git commit -qm base && KANTOKU_STRONG_MODEL=claude kantoku spike run --root .` のあと `cat daihon/state/spikes/global-hotkey.json` と `ls prototypes/global-hotkey` を実行する → 先に片づける `global-hotkey` が走り、状態のファイルに結果（`go`・`conditional`・`no_go` のどれか）と根拠（`evidence`）と試作の場所（`box`）が記録され、`prototypes/global-hotkey` に試作が残っている
  - covers: r4
