---
id: watch-copy-fresh-records
---

## 概要
見張りは、始めた時点の作業中のフォルダの写しを 1 つ作り、全部のチェックをその中で走らせる。チェックの結果は作業中のフォルダの記録にだけ書かれ、写しの中の記録は見張りのあいだ始めた時点のままになっている。そのため、ほかのシナリオの記録を読むチェックは、同じ見張りがさっき付けた結果ではなく、始めた時点の古い記録を読む（GitHub の Issue #48）。
2026-12-05 には、修正ループが「merge しない」で終わってシナリオに「落ちた」の記録が残り、次の修正ループの台本全体の見張り直しでそのシナリオは通り直したのに、同じ見張り直しの後ろのシナリオのチェックが写しの中の古い「落ちた」を読んで落ち、「修正ループのあいだに落ちるようになったチェック」に数えられて、判定がもう一度「merge しない」になった。何も変えずに判定を出し直すと「merge してよい」になった。
見張りが記録を書くたびに、写しの中の同じ記録にも同じものを入れ、写しの中のチェックが同じ見張りのそこまでの結果を読めるようにする。見張りを始めたあとに作業中のフォルダで起きたほかの変更は、今までどおり写しに入れない。

## 要件
- r1: 見張りがチェックの記録を作業中のフォルダの台本の `state/` に書くたびに、その見張りの写しの中の同じ記録にも同じ内容が入る。あとから写しの中で走るチェック（再実行用スクリプト・強いモデル）は、同じ見張りのそこまでの記録を読む
- r2: 見張りを始めたあとに作業中のフォルダで起きた、ほかの変更（人の編集、ほかのファイル）は、今までどおり写しに入らない
- r3: 修正ループの中の見張り（試行ごとの見張り、検証待ちの確認、台本全体の見張り直し）も r1 と同じ。前の回の「落ちた」の記録が残るシナリオが見張り直しで通り直したとき、後ろのシナリオの、その記録を読むチェックは通り直した記録を読み、「修正ループのあいだに落ちるようになったチェック」に数えられない
- r4: 作業中のフォルダに書く記録は今までどおり（1 個確かめるごとにすぐ書かれる）
- r5: Kantoku の README（英語と日本語）の写しの説明に、同じ見張りが付けた記録は写しの中にも入ることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 見張り 1 回の中で、後ろのチェックが前の結果を読む
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && cd "$W"` のあと、写しを次のように変えてから `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` を実行する。(a) `notes.txt` に `base` の 1 行を書く。(b) `daihon/state/scenarios/session-start.json` の `s1-c1` の記録を、定義のハッシュはそのままで `state` を `failed`、`evidence.summary` を `前の回で落ちた` にする（`jq` で）。(c) `daihon/state/scripts/session-start/s1-c1.sh` の先頭の 3 行（見出しの行）を残して、本文を「`$W/notes.txt`（作業中のフォルダ。絶対の場所を書き込んでおく）に `edited-during-watch` の行がまだ無いときだけ末尾にその 1 行を足し（何度走っても足されるのは 1 行だけ）、`OK: いまは通る` と出して終了コード 0」に置き換える。(d) `daihon/state/scripts/done-notify/s1-c2.sh` の先頭の 3 行を残して、本文を「カレントディレクトリ（写し）の `daihon/state/scenarios/session-start.json` の `s1-c1` の `result.state` が `passed` で、カレントディレクトリの `notes.txt` に `edited-during-watch` が無ければ `OK: 前の結果を読めた` と出して終了コード 0、そうでなければ読んだ値を添えた `NG: ` で始まる 1 行を出して終了コード 1」に置き換える。続けて `SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --no-model --force > "$D/out.txt"` を実行し、`jq -r '.checks["s1-c1"].result.state' daihon/state/scenarios/session-start.json`・`jq -r '.checks["s1-c2"].result.state, .checks["s1-c2"].result.evidence.summary' daihon/state/scenarios/done-notify.json`・`cat notes.txt` を実行する → 1 つ目の `jq` の出力は `passed`。2 つ目の `jq` の出力の 1 行目は `passed` で、どの行にも `NG:` が無い。`notes.txt` は `base` と `edited-during-watch` の 2 行（作業中のフォルダには書かれている）。見張りの標準出力の `done-notify/s1-c2` を含む行に `落ちた` が無い
  - covers: r1, r2, r4
  - title: 後ろのチェックが同じ見張りの前の結果を読み、最中のほかの編集は写しに入らない

### Step 2: 修正ループの見張り直しで、判定が誤って「merge しない」にならない
- [auto] s2-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s1-c1 と同じ準備（(a)〜(d)）を別の `D=$(mktemp -d)` の `$D/w` に作って commit し（`done-notify` の `s1-c2` の記録は見本のまま「通った」）、そのフォルダで `SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "$D/out.json"` を実行し、`jq -c '{merge, newly_failed}' "$D/out.json"` と `jq -r '.checks["s1-c2"].result.state' daihon/state/scenarios/done-notify.json` を実行する（修正ループを始める時点で `session-start/s1-c1` には前の回の「落ちた」が残り、台本全体の見張り直しで通り直す。`done-notify/s1-c2` はその記録を読む） → `kantoku fix` の終了コードは 0。1 つ目の `jq` の出力は `{"merge":"ok","newly_failed":[]}`。2 つ目の `jq` の出力は `passed`
  - covers: r3
  - title: 前の回の「落ちた」が通り直した見張り直しで、後ろのチェックが落ちず、判定は merge してよい

### Step 3: README に書く
- [auto] s3-c1: リポジトリのルートで `grep -n '同じ見張り' Kantoku/README.ja.md` と `grep -n 'same watch' Kantoku/README.md` を実行する → どちらも 1 行以上出る。`同じ見張り` の行のどれかに `写し` と `記録` があり、`same watch` の行のどれかに `copy` と `record` があって、その行にひらがなとカタカナが無い
  - covers: r5
  - title: README に、同じ見張りの記録は写しにも入ることが書いてある

## メモ
- 2026-12-05（23 時）: とりまとめ役の依頼で書いた。オーナーの言葉「v0.1.0 のあとの直しとして、次の Issue を上から順に修正ループで直してください。判定の信頼に効くもの 1. #48（見張り直しの写しの記録が古く、1 回だけ誤って落ちる）…」。P1 はオーナーの名指しのため。`after` は通っている watch-while-editing だけ（前のシナリオが通っていないと見張られない形にはしない、の指示どおり）。
- 直し方は、とりまとめ役のお勧め（記録を書くたびに写しの中の同じ記録にも反映する）を要件にした。写しを作り直す・記録を写しの外から読ませる形は、ほかの変更が入る（r2 に反する）か、スクリプトの書き方を変える必要があるので選ばなかった。
- 写しの中に反映するのは、同じ見張りが書いた記録だけ。最中に作業中のフォルダに書かれた人の記録（`daihon check`）は写しに入れない（r2。人の記録を消さない決まりは作業中のフォルダの側の話で、今までどおり）。
- s1-c1 と s2-c1 は、見本の 2 つのチェックの再実行用スクリプトの本文を置き換えて形を作る（watch-fail-reason と同じやり方。見出しの 3 行を残すので、見張りはそのスクリプトを今の定義のものとして使う）。前のシナリオは一覧の上の `session-start`（依存なし）、後ろは `done-notify`（先行調査 notify-permission が条件つき可なので着手できる）。見張りは一覧の順に確かめるので、`session-start/s1-c1` が先に走る。
- 後ろのチェックは、`daihon status --json` の形に頼らないよう、写しの中の状態のファイルを `jq` で直接読む（12/5 の `readme-own-project/s1-c2` は `daihon status --json` を読んだが、読む先は同じ状態のファイル）。
- s1-c1 の (c) は、前のスクリプトが写しの外の作業中のフォルダの `notes.txt` に書き、(d) が写しの `notes.txt` にそれが無いことを見る。見張りの最中の人の編集の代わり（r2）。
- s2-c1 の「merge してよい」までの回し方は fix-review-hints の s1-c1 と同じ（`SAMPLE_CLI_FULL=1` と `touch fixed.txt` の開発役）。`done-notify/s1-c2` は修正ループの前に「通った」なので、直す前の道具では見張り直しで落ちて `newly_failed` に入り「merge しない」になる（12/5 の形）。`session-start/s1-c1` は前から落ちていたチェックが通り直すだけなので、判定には効かない。
- 直す前の道具では、s1-c1 は `done-notify/s1-c2` が写しの古い「落ちた」を読んで落ち、s2-c1 は `merge` が `blocked` になるので落ちる。s3-c1 は README に `同じ見張り` が無いので落ちる。
- 依存（`after`）が満たされているかが見張りの最初に 1 回だけ決まる件（見張りの途中で依存先が通っても、同じ見張りでは後ろのシナリオを確かめない）は、とりまとめ役の事実のとおり今回の範囲ではない（別の Issue に積む）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の見張りの直し）。先行調査は作らない。
- 2026-12-05（24 時）: 修正ループが開発役の「原因は台本」の報告で止まった。前の記録が「落ちた」の `session-start/s1-c1` は、通ったあと script-lint の決まり（初めて通ったらすぐもう 1 回走らせる）でもう 1 回走り、元の (c) では `notes.txt` が 3 行になって期待の 2 行と食い違っていた。(c) を何度走っても 1 行だけ足す形に直した（期待の 2 行はそのまま。直す前の道具では今までどおり `done-notify/s1-c2` が写しの古い「落ちた」を読んで落ちる）。s2-c1 は「s1-c1 と同じ準備」を指すが `notes.txt` の行数を見ないので、文は変えていない。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s2-c1 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、`session-handoff` を強いモデルなしで回す修正ループは、この検証待ちのせいで「merge しない」になり、`"merge":"ok"` と終了コード 0 の期待が成り立たなくなるため。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-05: 写しの中のチェックが、同じ見張りのそこまでの記録を読む確かめを書いた
- 2026-12-05: 最中の編集の代わりに足す行を、何度走っても 1 行だけにした
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
