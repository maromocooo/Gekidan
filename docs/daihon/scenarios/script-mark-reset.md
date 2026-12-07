---
id: script-mark-reset
---

## 概要
script-keep-mark と script-keep-inside-mark で、目印や中から呼ばれた印を外す書き方の再実行用スクリプトは、置いてあっても走らせず、強いモデルが使えれば作り直すようになる。ところが、強いモデルが使えない見張りでは、そのチェックの前の「通った」の記録がそのまま残る。印を外す書き方のスクリプトで付いた「通った」は、人として記録できてしまう所で付いたかもしれず、当てにならない。
オーナーの言葉（12/7）「4: いいえ。目印を外すスクリプトで取った『通った』は当てにしないので、検証待ちに戻してください。」
この行では、印を外す書き方のスクリプトが置いてあるチェックは、走らせないだけでなく、「通った」の記録を、理由が分かる形で検証待ちに戻す。落ちたことにはしない。次に強いモデルを使える見張りで、スクリプトが書き直されて確かめ直される。

## 要件
- r1: 見張り（モデルなしの見張りと、修正ループの中の見張り直しを含む）で、置いてある再実行用スクリプトが目印 `DAIHON_AGENT` を外す書き方（script-keep-mark の r1）か、中から呼ばれた印 `GEKIDAN_INSIDE_RUN` を外す書き方（script-keep-inside-mark の r1）に当たり、そのチェックの今の記録が「通った」なら、走らせずに、記録を検証待ち（`pending`）に戻す。前の「通った」は履歴に残る
- r2: 戻した記録の根拠の 1 行に、印を外す書き方のスクリプトなので前の「通った」を当てにしないことと、スクリプトの場所が出る。記録は落ちた（`failed`）にしない
- r3: 今の記録が「通った」でない（記録が無い・検証待ち・落ちている）ときは、記録を変えない。同じ見張りを何度回しても、戻した記録は 1 つだけで増えない
- r4: 強いモデルが使える見張りでは、今までどおり同じ見張りの中で作り直して確かめる（script-keep-mark の r6）。確かめた結果が記録になる。強いモデルが使えないときは、戻したチェックをモデルが要るチェックに数える（`--json` の `needs_model`）
- r5: 記録を変えずに走らせる口（`--no-record`）では、今までどおり記録を変えない（走らせられないと理由つきで出るだけ）
- r6: 戻した記録の形は、形式チェック（`daihon validate`）のエラーにならない
- r7: 見張りの出力（人が読む形と `--json`）に、検証待ちに戻したチェックの id と、印を外す書き方なので戻したことが出る
- r8: Kantoku の README（英語と日本語）の再実行用スクリプトの決まりに、印を外す書き方のスクリプトが置いてあるチェックは、前の「通った」が検証待ちに戻ることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 印を外すスクリプトの「通った」は、検証待ちに戻る
- [auto] s1-c1: リポジトリのルートで、script-keep-mark の s2-c1 と同じ偽物と準備で、写しの `session-start.md` に足すチェックを `s2-c2` から `s2-c4` までの 3 個にし、`FAKE_MODE=good` の見張りで 3 個を `passed` にしてから、3 個のスクリプトの見出しの 3 行を残して本文をそれぞれ次に置き換える: `s2-c2` は `unset DAIHON_AGENT`、`s2-c3` は `unset GEKIDAN_INSIDE_RUN`、`s2-c4` は `DAIHON_AGENT=outer-test true` の行のあとに、どれも `touch "$D/ran/<id>"` と `echo ok` の 2 行（外す書き方の文字列は、script-keep-mark の s1-c1 と同じく分けてつないで作る）。続けて `PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-start --no-model --force --json > "$D/out2.json"` と `ls "$D/ran"` を実行し、`daihon/state/scenarios/session-start.json` を `$D/st1.json` に写す。同じ見張りをもう 1 回 `--json > "$D/out3.json"` で実行し、`daihon/state/scenarios/session-start.json` を `$D/st2.json` に写してから、写しのフォルダで `daihon validate; echo "exit=$?"` を実行する → `ls` に出るのは `s2-c4` だけ。`$D/st1.json` で、`s2-c2` と `s2-c3` の `result.state` が `pending` で、`result.evidence.summary` に `外す` があり、`history` の最後の要素の `state` が `passed`。`s2-c4` の `result.state` は `passed`。`$D/out2.json` の `needs_model` に `s2-c2` と `s2-c3` があり、`$D/out2.json` に `検証待ち` がある。`$D/st2.json` の `s2-c2` と `s2-c3` の `result` と `history` の要素の数は、`$D/st1.json` と同じ。`daihon validate` は `exit=0`
  - covers: r1, r2, r3, r4, r6, r7
  - title: 印を外すスクリプトで付いた「通った」は、落ちたことにせず検証待ちに戻る
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ準備（3 個のスクリプトの本文を置き換えるところまで）を新しい `D=$(mktemp -d)` に作り、`daihon/state/scenarios/session-start.json` を `$D/st0.json` に写してから、`DAIHON_AGENT=outer-test PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-start --no-model --no-record > "$D/out.txt"` を実行し、`daihon/state/scenarios/session-start.json` を `$D/st1.json` に写す（目印の付いた所から、記録を変えずに走らせる口を打つ） → `$D/st0.json` と `$D/st1.json` の中身が同じ。`$D/out.txt` で、`s2-c2` と `s2-c3` が走らせられないと出る
  - covers: r5
  - title: 記録を変えずに走らせる口では、検証待ちに戻さない

### Step 2: README
- [auto] s2-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` の、`DAIHON_AGENT` を外す書き方が作り直しになると書いた段落（空行で区切られたまとまり）と、その次の段落を読む → 日本語の段落に、印を外す書き方のスクリプトが置いてあるチェックの「通った」が `検証待ち` に戻ることが書いてある。英語の段落に、同じことを言う文（`pending` か `unverified` を含む）がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r8
  - title: README に、印を外すスクリプトの「通った」は検証待ちに戻ると書いてある

## メモ
- 2026-12-07（2 回目）: とりまとめ役の依頼で詳細を書いた。オーナーの答えは概要に写したもの（終わりのまとめの質問 4。お勧めは「はい（残す）」だったが、答えは「いいえ」）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **別の行にした**（Sakka の判断）: 足す先の script-keep-mark は通っているので、そこに足さなかった。script-keep-mark の r7 の「記録を変えず」と、s2-c1 の「記録の `at` が控えと同じ」は、この行で覆るので、直す前の道具でもこの行のあとの道具でも通る形（記録が `failed` ではない）に直した（script-keep-mark のメモ）。script-keep-inside-mark の s1-c2 も同じく直した。
- **中から呼ばれた印も同じ扱い**（r1）: 代理の答えのお勧めどおり、中から呼ばれた印を外す書き方も同じに扱う。そのため、並びと after を script-keep-inside-mark のあとにした（その検査があって初めて、中から呼ばれた印を外すスクリプトが見つかる）。script-keep-inside-mark を tag の前に入れないことになったら、この行の `s2-c3` の部分（中から呼ばれた印）を外し、after を script-keep-mark に替える。
- **戻すのは「通った」だけ**（r3）: 落ちている記録は、どのみち確かめ直しが要るので変えない（Sakka の判断）。何度回しても記録が増えないのは、見張りのたびに履歴が増えて読めなくならないようにするため。
- **記録の `by`**: 戻した記録の `by` と根拠の欄は、形式（仕様 18.1）の必須の根拠を満たすものを作る側が選んでよい（`by: script` なら `evidence.script` と `evidence.exit_code` が要るが、走らせていないので終了コードが無い。判定モデルが検証待ちに戻すときの形も参考になる）。チェックは `state` と `evidence.summary` と、形式チェックのエラーが無いことで見る。形式の側で決めるべきことと分かったら、Daihon の行に回す。
- **修正ループとの関係**: 修正ループの中の見張り直しで戻ったチェックが名指ししたシナリオにあれば、fix-verdict-all-auto の r1 で「merge しない」になる（検証待ちは通っていないに数える）。それで意図どおり（当てにならない「通った」で merge しない）。
- s1-c1 は、script-keep-mark の s2-c1 と同じく、見出しの 3 行を残して本文を置き換える（定義のハッシュは変わらないので、スクリプトは古くならない）。偽物の強いモデルで、本物のモデルは呼ばない。
- 直す前の道具では、s1-c1 は記録が `passed` のままなので落ちる。s1-c2 は直す前でも通る（壊さないことを見る）。s2-c1 は当たる文が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の、記録の扱いの直し）。先行調査は作らない。

## 変更の要約
- 2026-12-07: 印を外すスクリプトで付いた「通った」を検証待ちに戻す確かめを書いた
