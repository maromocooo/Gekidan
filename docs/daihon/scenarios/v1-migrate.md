---
id: v1-migrate
---

## 概要
v1 の台本で回してきたプロダクトを、オーナーが決めたときに v2 へ移す。移すのは人が明示したときだけで、v1 のファイルは消さずに残し、戻れるようにする。
移した直後の台本は仮置き（仮のペルソナ、目的の書き残し、「操作 → 期待」になっていないチェック）なので、どこを書き直せばよいかが分かり、書き直しは Sakka に任せられる。v1 で付いていた結果は引き継ぎ、書き直したチェックだけが確かめ直しになる。

## 要件
- r1: 書く前に、作るファイルと注意だけを確かめられる
- r2: 1 回の操作で v2 の台本ができ、v1 のファイルは消えない
- r3: v1 で付いていた結果は引き継がれ、仮のペルソナは承認されていないと分かる
- r4: 書き直しが要るところ（区切りのないチェック、書き残し）が形式チェックで分かり、Sakka を開くと先にそれを片づけるかを聞かれる
- r5: Sakka が書き直すと形式チェックがエラー 0 件になり、書き直したチェックは検証待ちに戻る

## ステップ

### Step 1: 移す
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-migrate && mkdir ~/Gekidan/.tmp/try-migrate && cp -R ~/Gekidan/Daihon/examples/scenarios ~/Gekidan/.tmp/try-migrate/ && cd ~/Gekidan/.tmp/try-migrate && git init -q && git add -A && git commit -qm base && daihon migrate --dry-run` のあと `git status --porcelain` を実行する → `daihon migrate --dry-run` は終了コード 0 で、`作る予定: daihon/spec.md`・`作る予定: daihon/personas/owner.md` などの行と、区切りのないチェックが `V2-CHECK-ARROW` になるという注意を出し、`git status --porcelain` は何も出さない
  - covers: r1
- [auto] s1-c2: 続けて `daihon migrate` のあと `git status --porcelain scenarios` を実行する → `daihon migrate` は終了コード 0 で `作成: daihon/scenarios.md` などを出し、`git status --porcelain scenarios` は何も出さない（v1 のファイルはそのまま）
  - covers: r2
- [auto] s1-c3: 続けて `daihon status` を実行する → `rio-herdr-cross-machine` が「止まっている」で `legacy 3` の通過と `s2-c2` の失敗の理由が出て、ペルソナの欄に `@owner` が「未承認」と出る
  - covers: r3

### Step 2: 書き直す
- [auto] s2-c1: 続けて `daihon validate` を実行し、`sakka prompt --root .` を実行する → `daihon validate` は終了コード 1 で `V2-CHECK-ARROW` のエラー、`V2-CONTENT-TODO` と `V2-LAYOUT-V1-LEFTOVER` の警告を出し、`sakka prompt` の「このセッションでやること」に、移行の書き直しが残っている（書き残し 2 件、区切りのないチェック 14 件）ので先に片づけるかを聞く、と出る
  - covers: r4
- [auto] s2-c2: 続けて `sakka write --root .` で Sakka（`SAKKA_AGENT=claude`）を起動し、移行の書き直しを頼んで、区切りのないチェックをすべて操作と期待の形に書き直してもらう → 締めに `形式チェック（v2）: エラー 0 件` と `~ rio-herdr-cross-machine: チェック変更 …` が出て、`daihon status --json` で `rio-herdr-cross-machine` の v1 で通っていたチェック（`s1-c1` など）が `stale` になり、前の `legacy` の記録が残っている
  - covers: r5
