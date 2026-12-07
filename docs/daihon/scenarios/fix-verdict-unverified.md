---
id: fix-verdict-unverified
---

## 概要
修正ループでシナリオを名指しし、そのシナリオに落ちているチェックが無く、検証待ちのチェックがあるとき、強いモデルを使わない打ち方（モデルを使わない指定、強いモデルの設定が無い）では、検証待ちを確かめないまま台本全体を見張り直し、判定は「merge してよい」になる。判定の行の括弧の中で「検証待ちは確かめていない」と添えるだけなので、判定の頭だけを読む機械（これから作るデーモンや秘書のエージェント）は入れてしまう（GitHub の Issue #51）。
オーナーの答え（Q1。お勧めどおり）で、この形の判定を「merge しない」にし、理由に検証待ちが残っていることを出す。台本全体の見張り直しと、前から落ちていたチェックを順番待ちに入れることは今までどおり行う。判定の頭を「merge してよい」「merge しない」の 2 つから増やさない。

## 要件
- r1: `kantoku fix --scenario <id>` で、名指ししたシナリオに落ちている自動のチェックが無く、検証待ち（記録が無い、または定義が変わって記録が古い）の自動のチェックが確かめられないまま残ったとき（`--no-model`、強いモデルが使えない）、判定は「merge しない」になる。判定の行に「検証待ち」と「確かめていない」の語と、確かめていないチェックが `<シナリオ>/<チェック>` の形で出る
- r2: r1 のときの終了コードは、ほかの「merge しない」と同じく 0 でない
- r3: r1 のとき、判定の直前の次の一手の行に、強いモデルを使える打ち方で名指ししたシナリオの修正ループを打ち直す `kantoku fix --scenario <id> --yes` が出る（`--no-model` は付かない）
- r4: r1 のときも、台本全体のモデルなしの見張り直しは今までどおり行い、修正ループの前から落ちていた自動のチェックは「前から落ちていた」に出て、今までどおり修正ループの順番待ちに入る
- r5: `--json` の出力で、r1 のときは `merge` が `blocked` で、`merge_reason` に「検証待ち」の語と `<シナリオ>/<チェック>` がある。`rechecked` は `true`
- r6: 名指ししたシナリオの検証待ちを強いモデルで確かめて全部通ったとき（fix-verify-pending の r3）と、名指ししたシナリオの外に検証待ちがあるときは、判定は今までどおり。開発役が落ちていたチェックを直した回で名指ししたシナリオの別のチェックが検証待ちのまま残ったときの判定は、fix-verdict-all-auto の r1 で決まる（「merge しない」）
- r7: Kantoku の README（英語と日本語）の `kantoku fix` の説明に、名指ししたシナリオの検証待ちが確かめられずに残ったときは、判定が「merge しない」になることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 名指ししたシナリオの検証待ちが残ったら、merge しない
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d)` に、呼ばれるたびに `$D/calls` に 1 行足し、何も変えずに `KANTOKU_SUMMARY: 何も変えていない` を出す偽の開発役 `$D/worker.sh` を作り、`cp -R Daihon/examples/v2 "$D/w" && cd "$D/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-start --yes --no-model --max-retries 1 --worker "cmd:sh $D/worker.sh" > "$D/out.txt"; echo "exit=$?"` を実行する（見本の `session-start` は、`s1-c1`・`s1-c2` が通っていて、`s1-c3` は記録も再実行用スクリプトも無い検証待ちで、落ちているチェックが無い） → `exit=` のあとが 0 でない。標準出力の最後の空でない行が `判定: merge しない` で始まり、その行に `検証待ち`・`確かめていない`・`session-start/s1-c3` がある。その直前の空でない行に `kantoku fix --scenario session-start --yes` があって、その行に `--no-model` は無い。`$D/calls` は無い（開発役は呼ばれていない）
  - covers: r1, r2, r3
  - title: モデルなしで名指ししたシナリオの検証待ちが残ったら、merge しないと出る
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ準備を新しい `D=$(mktemp -d)` に作り、`--no-model` を付けずに `KANTOKU_STRONG_MODEL=none` を付けて s1-c1 と同じ修正ループを `--json > "$D/out.json"` を付けて実行し（`echo "exit=$?"` も）、`jq -c '{merge, rechecked}' "$D/out.json"` と `jq -r '.merge_reason' "$D/out.json"` を実行する（強いモデルを設定していない） → `exit=` のあとが 0 でない。1 つ目の `jq` の出力が `{"merge":"blocked","rechecked":true}`。2 つ目の `jq` の出力に `検証待ち` と `session-start/s1-c3` がある
  - covers: r1, r2, r5
  - title: 強いモデルが使えないときも、JSON の判定が blocked になる
- [auto] s1-c3: リポジトリのルートで、s1-c1 と同じ準備を新しい `D=$(mktemp -d)` に作り、`SAMPLE_CLI_FULL=1` を付けずに s1-c1 と同じ修正ループを実行してから、`kantoku fix --queue` を実行する（見本の試験台は既定では `handoff` を作っていないので、`session-handoff/s2-c1` が修正ループの前から落ちている） → 修正ループの標準出力の最後の空でない行が `判定: merge しない` で始まり、その行に `検証待ち` があって `落ちるようになった` は無い。それより前に、`前から落ちていた` と `session-handoff/s2-c1` をどちらも含む行がある。`kantoku fix --queue` の出力に `session-handoff` がある
  - covers: r4
  - title: merge しないときも、台本全体は見張り直され、前からの落ちは順番待ちに入る

### Step 2: ほかの形の判定は変わらない
- [auto] s2-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); cp -R Daihon/examples/v2 "$D/w" && cd "$D/w"` のあと、commit の前に fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を写しから除き、`git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "$D/out.txt"; echo "exit=$?"` を実行する（見本の `session-handoff` は `s2-c1` が落ちていて、準備 H で除いたので検証待ちの自動のチェックは無い。名指ししない `session-start` には検証待ちの `s1-c3` がある） → `exit=0`。標準出力の最後の空でない行が `判定: merge してよい` で始まる
  - covers: r6
  - title: 落ちていたチェックを直した回は、名指ししないシナリオの検証待ちが残っても今までどおり
- [auto] s2-c2: リポジトリのルートで、fix-verify-pending の s1-c1 と同じ偽の強いモデル（既定の `FAKE_MODE`。本文 `set -euo pipefail; echo ok` を書き `KANTOKU_VERIFY_RESULT: passed` を出す）と偽の開発役を新しい `T=$(mktemp -d)` に作り、s1-c1 と同じ準備を新しい `D=$(mktemp -d)` に作って、`SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/fake-strong.sh" PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh $T/worker.sh" > "$D/out.txt"; echo "exit=$?"` を実行する（強いモデルが使える打ち方） → `exit=0`。標準出力の最後の空でない行が `判定: merge してよい` で始まる
  - covers: r6
  - title: 検証待ちを強いモデルで確かめて通れば、今までどおり merge してよい

### Step 3: README に書く
- [auto] s3-c1: リポジトリのルートで `grep -n -- '--no-model' Kantoku/README.ja.md | grep '検証待ち' | grep 'merge しない'` と `grep -n -- '--no-model' Kantoku/README.md | grep -i 'pending' | grep -i 'do not merge'` を実行する → どちらも 1 行以上出る。英語の行にひらがなとカタカナが無い
  - covers: r7
  - title: Kantoku の README に、検証待ちが残ったら merge しないと書いてある

## メモ
- 2026-12-06（13 時すぎ）: とりまとめ役の依頼で詳細を書いた。GitHub の Issue #51。オーナーの Q1 の答え（お勧めどおり）「判定を『merge しない』にし、理由に『検証待ちが残っている』と出す」。
- 足す先の recheck-before-merge・fix-verify-pending は通っているので、そこに足さず、別の行にした（前の回の案のまま）。after は通っている 2 つだけ。dev-everywhere・fix-files-across-commits・script-keep-mark とは縛らない（オーナー）。P1 はオーナーの名指しのため。リスクフラグの条件にはどれも当たらない（1 台の機械の中の判定の直し）。先行調査は作らない。
- 範囲の決めごと（Sakka）: 判定を変えるのは、今の道具で判定の行の括弧に「確かめていない」を添えている形（名指ししたシナリオに落ちが無く、検証待ちが確かめられずに残った形。Kantoku の `FixOutcome::PendingLeft`）だけにした（r1・r6）。Issue #51 の本文がこの形を書いていて、書き直しの要るチェックとして挙げた 2 つもこの形だったため。
  - 開発役が落ちていたチェックを直した回に、名指ししたシナリオの別のチェックが検証待ちのまま残る形（見本の `session-handoff` の `s1-c1` がいつもそう）まで「merge しない」にすると、`session-handoff` を名指しして `--no-model` で回し「merge してよい」を見る、通っているチェック 10 個ほど（fix-review-hints・fix-git-moves・fix-hints-new-and-inline・fix-tool-fresh・fix-cwd-and-next・recheck-before-merge など）の期待を書き直すことになる。今回はそこまで広げず、s2-c1 で今までどおりであることを見る。広げるかは聞きたかったこと。
- 前からあるチェックで、この形で「merge してよい」を期待していたもの（Sakka が読んで確かめた。とりまとめ役が挙げた 2 つに 1 つ足した）: recheck-base-merged の s2-c1（2 回目の修正ループ）、recheck-before-merge の s6-c1（`--json` を付けた 2 回目の修正ループ）、fix-verify-pending の s1-c3（1 回目）・s1-c4。どれも書き直した（くわしくは各詳細のメモ）。書き直したチェックは検証待ちに戻る。書き直した形は、直す前の道具でも直したあとの道具でも通る形にした（この行の判定の中身は、この行のチェックで見る）。recheck-before-merge の s4-c2 と recheck-base-merged の s1-c1・s1-c2 は、2 回目の修正ループがこの形になるが、判定の頭を見ないか「merge しない」を期待しているので、そのままにした。
- r3 の次の一手は、今の「次の一手:」の行の形にそろえる（fix-tool-fresh の r7 と同じく、判定の直前の 1 行）。`--root` は付けない（fix-cwd-and-next）。今の道具が判定より前に出している「開発役は呼んでいません（検証待ちを確かめるには、強いモデルを使える打ち方で kantoku fix --scenario …）」の行は、残してもよい。
- r4 で順番待ちに入れ続けるのは、今の `judge_merge` が判定によらず前から落ちていたものを入れていて、その仕事を変えないため（recheck-before-merge の r7）。s1-c3 は、見本の既定の試験台で落ちている `session-handoff/s2-c1` を使う。
- 言い回しは縛らず、チェックは判定の頭、`検証待ち`・`前から落ちていた`・`落ちるようになった` の語、チェックの id、JSON の値で見る。判定の行の例（Sakka の案。作る側が変えてよい）: `判定: merge しない（名指しした session-start の検証待ち（session-start/s1-c3）を確かめていない。ほかに落ちているチェックはない）`。
- 偽の開発役と偽の強いモデルは `mktemp -d` で毎回新しく作り、本物のモデルは呼ばない（fix-verify-pending と同じ流儀）。
- 直す前の道具では、s1-c1〜s1-c3 は判定が「merge してよい」なので落ちる。s3-c1 は README に当たる行が無いので落ちる。s2-c1・s2-c2 は直す前の道具でも通る見込み（壊さないことを見る）。
- Kantoku 自身を直すので、最初の判定は「道具がいまのソースと違う」で止まる見込み（Issue #61）。チェックの書き方には影響しない。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: オーナーの答え（12/7）「名指ししたシナリオのチェックが検証待ちのまま残ったら、理由によらず『merge しない』にします」で、上の「範囲の決めごと」（開発役が直した回で別のチェックが検証待ちのまま残る形は外す）は覆った（Sakka の質問 1 番の答え）。広げた形は新しい行 fix-verdict-all-auto に書き、この行の r6 から「開発役が直した回」を外して fix-verdict-all-auto に渡した。s2-c1 は、見本のいつもの検証待ち `session-handoff/s1-c1` を写しから除く準備 H を足し、「名指ししないシナリオの検証待ちが残っても今までどおり」を見る形に直した（期待の文は変えていない。直す前の道具でも直したあとの道具でも通る）。書き直した s2-c1 は検証待ちに戻る。
  - 上の「前からあるチェックで…書き直した」のうち recheck-before-merge の s6-c1 は、12/6 の書き直しのあとも `session-handoff` を名指しして終了コード 0 を見ていたので、fix-verdict-all-auto が入ると落ちる形だった。今回、準備 H を足して直した。

## 変更の要約
- 2026-12-06: 名指ししたシナリオの検証待ちが残ったら merge しないと出る確かめを書いた
- 2026-12-07: 直した回の扱いを新しい行に渡し、名指ししないシナリオの検証待ちだけを見る形にした
