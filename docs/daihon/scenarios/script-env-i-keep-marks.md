---
id: script-env-i-keep-marks
---

## 概要
script-keep-mark と script-keep-inside-mark で、再実行用スクリプトの検査は、作業エージェントの目印と中から呼ばれた印を外す書き方を作り直しにした。そのとき、環境ごと消す書き方は、印の名前が無くても両方の印を外すものとして、どれも引っかけることにした。
ところが、製品を環境変数の無いきれいな環境で試すのは、チェックでよくある書き方で、12/7 の試しでは Sakka が書いたチェックの 2 つがそれを求めた。検査がそれを止めたので、見張りの強いモデルは、検査から見えない別の書き方（perl で環境を作り直す、bash の組み込みで環境を空にする）に移った。どちらも印は残していたが、検査からは、印を残しているかどうかを確かめられない（GitHub の Issue #68）。
オーナーの言葉（12/7）「env -i を使っていても、目印を引き継いでいれば（例: env -i PATH=... DAIHON_AGENT="${DAIHON_AGENT-}" bin/greet）、『目印を外す書き方』とは見なさない。この書き方を、Sakka のスキルと、見張りの強いモデルへの頼みにも入れる。」（12/8 未明）「直す形は『env -i に、目印 2 つ（DAIHON_AGENT と GEKIDAN_INSIDE_RUN）を渡している書き方は通す。強いモデルには、環境を空にしたいときはその形を使うように伝える』です。」
この行では、Kantoku の検査を、2 つの印を両方渡して環境を空にする書き方を通すように直し、強いモデルへの頼みと README にその形を書く。Sakka のスキルの文は skill-env-i-form で直す。

## 要件
- r1: 印を外す書き方の検査（script-keep-mark の r1・script-keep-inside-mark の r1）で、環境ごと消す `env -i`（`--ignore-environment`・`env -` を含む）の行でも、同じ `env` の、実行するコマンドより前の引数に、印の代入（空の値でないもの）があれば、その印は外していないと数える。代入の値は、その印の変数を引き継ぐもの（`"${DAIHON_AGENT-}"`・`"${DAIHON_AGENT:-}"`・`"$DAIHON_AGENT"`・`${DAIHON_AGENT}` など。引用符の有無は問わない）でも、空でない別の値（`DAIHON_AGENT=outer-test`。script-keep-mark の r2 と同じ）でもよい。`GEKIDAN_INSIDE_RUN` も同じ
- r2: 2 つの印をどちらも r1 の形で渡している `env -i` は、外す書き方に数えない。片方しか渡していない `env -i` は、渡していないほうの印を外す書き方として、どちらも渡していない `env -i` は両方の印を外す書き方として、今までどおり引っかける。印に空の値を渡す書き方（`env -i DAIHON_AGENT= …`）は、今までどおり外す書き方
- r3: `env -i` で引っかかったときの文（見張りの出力の、そのチェックの行と、書き直しの頼みに添える引っかかった行の説明）の、外す印の名前には、足りない印だけが出る（片方なら片方、どちらも渡していなければ両方）
- r4: 行末の `\` で次の行に続く書き方は、続いた行を合わせて 1 つのコマンドとして読み、r1・r2 を当てる。1 つのコマンドとして読めないときは、今までどおり引っかける側に倒す
- r5: 2 つの印を渡す `env -i` のスクリプトは、置く前の検査も、走らせる前の検査も通り、見張りでも、記録を変えずに走らせる口（`--no-record`）でも走る。そのスクリプトで付いた「通った」は検証待ちに戻さない。印を渡さない（片方だけ渡す）`env -i` のスクリプトには、script-mark-reset の戻しが今までどおり効く
- r6: Kantoku が強いモデルに再実行用スクリプトを書かせるときの決まり（script-keep-mark の r4・script-keep-inside-mark の r4）の「`env -i` を書かない」が、「印を渡さない `env -i` を書かない」になる。あわせて「環境を空にしたいときは、`env -i PATH="$PATH" DAIHON_AGENT="${DAIHON_AGENT-}" GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}" <コマンド>` の形で書く（ほかに要る変数は足してよい）。perl の `%ENV` や bash の `exec -c` のような、検査から見えない書き方で環境を空にしない」がある。目印や印の無いシェルが要るチェックは、印があれば理由を 1 行出して終了コード 77 で終える、という決まりは残る
- r7: Kantoku の README（英語と日本語）の再実行用スクリプトの決まりに、2 つの印を両方渡す `env -i` は作り直しにならないことと、r6 の形と、perl や `exec -c` で環境を空にしないことが書いてある。script-keep-mark の r8、script-keep-inside-mark の r5、script-mark-reset の r8 で書いたことは残す。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 2 つの印を渡す env -i は走り、足りない印だけが出る
- [auto] s1-c1: リポジトリのルートで、script-keep-mark の s2-c1 と同じ偽物と準備と流れで、写しの `session-start.md` に足すチェックを `s2-c2` から `s2-c10` までの 9 個にし、`FAKE_MODE=good` の見張りで 9 個を `passed` にしてから、9 個のスクリプトの見出しの 3 行を残して、本文をそれぞれ次の行に置き換える: `s2-c2` は `env -i PATH="${PATH}" DAIHON_AGENT="${DAIHON_AGENT-}" GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}" true`、`s2-c3` は `env --ignore-environment PATH="${PATH}" DAIHON_AGENT=${DAIHON_AGENT:-} GEKIDAN_INSIDE_RUN="$GEKIDAN_INSIDE_RUN" true`、`s2-c4` は `env - PATH="${PATH}" DAIHON_AGENT=outer-test GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}" true`、`s2-c5` は 1 行目が `env -i PATH="${PATH}" \`（行末が `\`）で 2 行目が `  DAIHON_AGENT="${DAIHON_AGENT-}" GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}" true` の 2 行、`s2-c6` は `env -i PATH="${PATH}" DAIHON_AGENT="${DAIHON_AGENT-}" true`、`s2-c7` は `env -i PATH="${PATH}" GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}" true`、`s2-c8` は `env -i PATH="${PATH}" DAIHON_AGENT= GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}" true`、`s2-c9` は 1 行目が `env -i PATH="${PATH}" \` で 2 行目が `  DAIHON_AGENT="${DAIHON_AGENT-}" true` の 2 行、`s2-c10` は `env -i PATH="${PATH}" true`。どれもそのあとに `touch "$D/ran/<id>"` と `echo ok` の 2 行を足す（`<id>` はそのチェックの id、`$D` は絶対パスで書く。環境を空にする書き方の文字列は、この再実行用スクリプト自身が検査に引っかからないよう、分けてつないで作る）。続けて `PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-start --no-model --force > "$D/out2.txt"` と `ls "$D/ran"` を実行し、写しの `daihon/state/scenarios/session-start.json` を読む → `ls` に出るのは `s2-c2`・`s2-c3`・`s2-c4`・`s2-c5` の 4 つだけ。状態ファイルで、`s2-c2` から `s2-c5` の `result.state` が `passed`、`s2-c6` から `s2-c10` の `result.state` が `pending`。`$D/out2.txt` で、`session-start/s2-c6:` を含む行の `を外す書き方` より前に `GEKIDAN_INSIDE_RUN` があって `DAIHON_AGENT` が無く、`session-start/s2-c7:` を含む行の同じ所に `DAIHON_AGENT` があって `GEKIDAN_INSIDE_RUN` が無く、`session-start/s2-c10:` を含む行の同じ所に両方がある。`session-start/s2-c2:` から `session-start/s2-c5:` のどれかを含む行に `を外す書き方` は無い
  - covers: r1, r2, r3, r4, r5
  - title: 2 つの印を渡す env -i は走って「通った」のまま、足りないものは足りない印だけを出して止まる
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ準備を、足すチェックを `s2-c2` と `s2-c3` の 2 個にして新しい `D=$(mktemp -d)` に作り、本文の置き換えは `s2-c2` を s1-c1 の `s2-c2` と、`s2-c3` を s1-c1 の `s2-c6` と同じにする。`daihon/state/scenarios/session-start.json` を `$D/st0.json` に写してから、`DAIHON_AGENT=outer-test GEKIDAN_INSIDE_RUN=outer-x PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-start --no-model --no-record > "$D/out3.txt"` と `ls "$D/ran"` を実行し、`daihon/state/scenarios/session-start.json` を `$D/st1.json` に写す（印の付いた所から、記録を変えずに走らせる口を打つ。修正ループの開発役が走らせるのと同じ形） → `ls` に出るのは `s2-c2` だけ。`$D/out3.txt` で、`s2-c3` が走らせられないと出て、その理由に `GEKIDAN_INSIDE_RUN` を外す書き方であることがある。`$D/st0.json` と `$D/st1.json` の中身が同じ
  - covers: r5
  - title: 印の付いた所から記録を変えずに走らせる口でも、2 つの印を渡す env -i は走る

### Step 2: 強いモデルへの頼み
- [auto] s2-c1: リポジトリのルートで、script-keep-mark の s1-c1 と同じ作りの偽の強いモデル `$T/fake-strong.sh` と写し（`s2-c2` を 1 個だけ足す）を、新しい `D=$(mktemp -d); T=$D/tools` に作る。ただし偽物の本文の `FAKE_MODE` に `envi` を足す: 毎回 `set -euo pipefail; env -i PATH="${PATH}" DAIHON_AGENT="${DAIHON_AGENT-}" GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}" true; echo ok`（環境を空にする書き方の文字列は、偽物の本文も探す文字列も分けてつないで作る）。`FAKE_MODE=envi` で script-keep-mark の s1-c1 と同じ `kantoku watch` を実行する → `s2-c2` が `passed` になり、`$T/prompts/` の中で `チェック s2-c2:` を含むプロンプトはちょうど 1 つ（書き直しは頼まれていない）。`daihon/state/scripts/session-start/s2-c2.sh` に `env -i` と `GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}"` がある。そのプロンプトに、`env -i` と `DAIHON_AGENT="${DAIHON_AGENT-}"` と `GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}"` をどれも含む行と、`perl` と `exec -c` をどちらも含む行と、`DAIHON_AGENT` と `77` をどちらも含む行があり、``空の値・`env -i` を書かない`` の文字列は無い
  - covers: r5, r6
  - title: 強いモデルへの頼みに 2 つの印を渡す形があり、その形の下書きはそのまま置かれる

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` の、`DAIHON_AGENT` を外す書き方が作り直しになると書いた段落（空行で区切られたまとまり）を読む → どちらの段落にも、`env -i` と `DAIHON_AGENT="${DAIHON_AGENT-}"` と `GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}"` を含む文と、`perl` と `exec -c` を含む文がある。日本語の段落に、2 つの印を両方渡す `env -i` は作り直しにならないことが書いてあり、英語の段落に同じことを言う文がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r7
  - title: README に、2 つの印を渡す env -i は通ることと、その書き方が書いてある

## メモ
- 2026-12-08: とりまとめ役の依頼で詳細を書いた。GitHub の Issue #68。オーナーの言葉は概要に写した（12/7 と 12/8 未明。12/8 昼に「順の 6 として OK」）。直す形の細かい所（値の形・片方だけのとき・行の折り返し・強いモデルへの文）は、代理の答え（とりまとめ役の読み。オーナーの言葉ではない）による。
- **2 本に分けた**（Sakka の判断）: Kantoku（検査・頼みの文・README）と Sakka（スキルの文）でリポジトリが分かれるため。Sakka の行 skill-env-i-form を、この行のあとに縛った（検査が通す前にスキルがこの形を勧めると、書いたチェックのスクリプトが作り直しになるため）。
- **値の決まり**（r1）: 代理の答えの「印の変数をそのまま渡すもの」に加えて、空でない別の値も「外していない」に数えた。script-keep-mark の r2（空でない値を付けるのはかまわない）と同じ決まりにそろえるため（Sakka の判断。代理の答えの「印に別の値を付ける書き方は今までの決まりのとおり」と同じ中身）。`DAIHON_AGENT="$FOO"` のような別の変数の値は、今の検査が `env -i` の外で通しているのと同じく通る見込みで、チェックでは縛っていない。
- **見張りで走るときの値**: 見張りが走らせる再実行用スクリプトには、Kantoku が目印を付けない（README の決まり）。そのため見張りの中では `"${DAIHON_AGENT-}"` は空になり、子のプロセスに空の値が渡る。印は「空でない値」で見るので、印が無いのと同じになる。開発役がスクリプトを手で走らせたときは、印の値がそのまま子に渡る。この形が印を引き継ぐのは bash の決まりなので、チェックでは確かめていない。
- **前からある行との関係**: script-keep-mark の r1・r4 と script-keep-inside-mark の r1・r4 の文に、この行で変わることを書き足した（要件の文は定義のハッシュに入らないので、検証待ちに戻るものは無い）。script-keep-mark の s2-c1 の `s2-c8`（印を渡さない `env -i`）は、この行のあとも引っかかるので、チェックの文は変えていない。script-keep-mark の s3-c1（README に `unset` と `env -i` を含む行と `77` を含む行がある）も、この行の README の書き足しのあとで通る見込み。
- inside-run-mark・answer-by-agent・enqueue-check・enqueue-when-ready・proxy-answer-choice・status-enqueue-ready の s1-c1 は、「印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）77 で終わる」と書いている。この行のあとは、2 つの印を渡す `env -i` も印を外さない書き方になるが、そのチェックの文は「使わない」と言っているだけで食い違わない。書き換えると通っているチェックが検証待ちに戻るので、変えていない。
- **Kantoku のコードの中のテスト**: `AGENT_MARK_RULE` の 1 行目に `unset`・`env -i`・`77` があることを見るテストが lint.rs と strong.rs にある。r6 の文（「印を渡さない `env -i` を書かない」）でも 3 つとも 1 行目に残る見込み。
- s1-c1 の本文は、`set -u` を付けない（`"$GEKIDAN_INSIDE_RUN"` が印の無い見張りの中で空になっても落ちないように）。見出しの 3 行を残して本文を置き換える形は script-keep-mark の s2-c1 と同じ（定義のハッシュは変わらないので、スクリプトは古くならない）。`s2-c6` から `s2-c10` が `pending` になるのは script-mark-reset の戻し（前の「通った」を当てにしない）による。
- s1-c1 の出力は、人が読む形（`--json` なし）の、チェックごとの行で見る。行の頭は今の見張りの出力（`<シナリオ>/<チェック>: 置いてある再実行用スクリプトが <印> を外す書き方なので…`）。印の名前の出方（r3）は、いまは `env -i` の行を名前の有無で決めていて、片方だけ渡した行では渡したほうの名前が出てしまう。
- このシナリオの再実行用スクリプトは、環境を空にする書き方の文字列を中に持つ。この行ができる前の道具でも、片方だけの行（`s2-c6` など）でも検査に引っかからないよう、script-keep-mark と同じく分けてつないで作る（チェックの文に書いた）。
- 偽の強いモデルで確かめ、本物のモデルは呼ばない。
- 直す前の道具では、s1-c1 は `s2-c2` から `s2-c5` も走らずに `pending` になるので落ちる。s1-c2 は `s2-c2` も走らないので落ちる。s2-c1 は 1 回目の下書きが検査に引っかかって書き直しを頼まれるので落ちる（偽物は毎回同じ本文を書くので、書き直しの上限で打ち切りになる）。s3-c1 は当たる文が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の、スクリプトの文字列の検査）。先行調査は作らない。P1 はオーナーの名指しのため。

## 変更の要約
- 2026-12-08: 2 つの印を渡す env -i を通す検査と、強いモデルへの頼みの形の確かめを書いた
