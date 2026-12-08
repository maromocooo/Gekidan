---
id: script-keep-inside-mark
---

## 概要
script-keep-mark で、見張りの強いモデルが書いた再実行用スクリプトが、作業エージェントの目印を自分で外す書き方は、検査で作り直しになった。inside-run-mark で、修正ループや Sakka の実行の中から呼ばれたことを示す印が足され、入口はその印があるときだけ頼みを断る。ところが、スクリプトがこの印を外すと、修正ループの開発役がそのスクリプトを手で走らせたとき、スクリプトの中から入口に頼めてしまい、作っている途中のエージェントが自分で次の仕事を増やせる。
そこで、再実行用スクリプトの検査の「外す書き方」に、中から呼ばれた印も加える（代理の答えのお勧め）。強いモデルへの頼みの文にも、この印を外さず、印の無いシェルが要るチェックは印があれば「この環境では実行できない」で終える、という決まりを足す。

## 要件
- r1: 再実行用スクリプトの、目印を外す書き方の検査（script-keep-mark の r1）が、中から呼ばれた印 `GEKIDAN_INSIDE_RUN` にも当たる。外す書き方は、`unset GEKIDAN_INSIDE_RUN`、`env -u GEKIDAN_INSIDE_RUN`（`--unset` を含む）、空の値にする代入（`GEKIDAN_INSIDE_RUN=`・`GEKIDAN_INSIDE_RUN=""`・`GEKIDAN_INSIDE_RUN=''`。コマンドの前に置く形も、1 行の代入も、`export GEKIDAN_INSIDE_RUN=` も）。環境ごと消す `env -i` は今までどおり当たる（2026-12-08 から、2 つの印をどちらも渡している `env -i` は当たらない。script-env-i-keep-marks の r1・r2）
- r2: 空でない値を付ける書き方（`GEKIDAN_INSIDE_RUN=kantoku-fix …` など）と、印を調べるだけの書き方（`[ -n "${GEKIDAN_INSIDE_RUN:-}" ]` など）は、r1 の検査に引っかからない
- r3: 強いモデルが書いた下書きが r1 の検査に引っかかったときの扱い（置かずに、引っかかった行と決まりを添えて書き直させる）と、すでに置かれたスクリプトを走らせる前の検査と、引っかかったときの扱い（走らせない、落ちたとは記録しない、モデルが要るチェックに数える）は、script-keep-mark の r3・r5・r7 のまま。前の「通った」の記録を検証待ちに戻すのは script-mark-reset
- r4: Kantoku が強いモデルに再実行用スクリプトを書かせるときの指示に、「`GEKIDAN_INSIDE_RUN` を外したり空にしたりしない。印の無いシェルが要るチェックは、印があれば（`[ -n "${GEKIDAN_INSIDE_RUN:-}" ]`）理由を 1 行出して終了コード 77 で終える」がある（2026-12-08 から、外す書き方の並びの `env -i` は「印を渡さない `env -i`」になる。script-env-i-keep-marks の r6）
- r5: Kantoku の README（英語と日本語）の再実行用スクリプトの決まりに、`GEKIDAN_INSIDE_RUN` を外す書き方も検査で作り直しになることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 中から呼ばれた印を外す書き方も、作り直しになる
- [auto] s1-c1: リポジトリのルートで、script-keep-mark の s1-c1 と同じ作りの偽の強いモデル `$T/fake-strong.sh` と写しを、新しい `D=$(mktemp -d); T=$D/tools` に作る。ただし偽物の本文の `FAKE_MODE` に `unset-inside` を足す: 1 回目が `set -euo pipefail; unset GEKIDAN_INSIDE_RUN; echo ok`、2 回目からが `set -euo pipefail; echo ok`（外す書き方の文字列は、偽物の本文も探す文字列も、この再実行用スクリプト自身が検査に引っかからないよう、分けてつないで作る）。`FAKE_MODE=unset-inside` で script-keep-mark の s1-c1 と同じ `kantoku watch` を実行する → 足した `s2-c2` が `passed` になる。`$T/prompts/` の中で `チェック s2-c2:` を含むプロンプトがちょうど 2 つあり、1 つ目に `GEKIDAN_INSIDE_RUN` と `77` をどちらも含む決まりの行があり、2 つ目に引っかかった行 `unset GEKIDAN_INSIDE_RUN` がある。`daihon/state/scripts/session-start/s2-c2.sh` に `unset` が無い
  - covers: r1, r3, r4
  - title: 中から呼ばれた印を外す下書きは置かれず、書き直してから置かれる
- [auto] s1-c2: リポジトリのルートで、script-keep-mark の s2-c1 と同じ準備と流れで、写しの `session-start.md` に足すチェックを `s2-c2` から `s2-c6` までの 5 個にし、`FAKE_MODE=good` の見張りで 5 個を `passed` にしてから、5 個のスクリプトの見出しの 3 行を残して本文をそれぞれ次に置き換える: `s2-c2` は `unset GEKIDAN_INSIDE_RUN`、`s2-c3` は `env -u GEKIDAN_INSIDE_RUN true`、`s2-c4` は `GEKIDAN_INSIDE_RUN= true`、`s2-c5` は `GEKIDAN_INSIDE_RUN=kantoku-fix true`、`s2-c6` は `[ -n "${GEKIDAN_INSIDE_RUN:-}" ] || true` の行のあとに、どれも `touch "$D/ran/<id>"` と `echo ok` の 2 行（外す書き方の文字列は分けてつないで作る）。続けて script-keep-mark の s2-c1 と同じ `kantoku watch --once --scenario session-start --no-model --force --json > "$D/out2.json"` と `ls "$D/ran"` を実行する → `ls` に出るのは `s2-c5` と `s2-c6` の 2 つだけ。`$D/out2.json` の `needs_model` に `s2-c2`・`s2-c3`・`s2-c4` がどれもあり、`s2-c5` と `s2-c6` は無い。`s2-c2` から `s2-c4` の記録の `state` は、どれも `failed` ではない（製品の落ちとして記録されていない）
  - covers: r1, r2, r3
  - title: 印を外すスクリプトはモデルなしの見張りで走らず、付ける・調べる書き方は走る

### Step 2: README
- [auto] s2-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` の、`DAIHON_AGENT` を外す書き方が作り直しになると書いた段落（空行で区切られたまとまり）を読む → どちらの段落にも `GEKIDAN_INSIDE_RUN` がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r5
  - title: README に、中から呼ばれた印を外す書き方も作り直しになると書いてある

## メモ
- 2026-12-07: とりまとめ役の依頼で詳細を書いた。代理の答え（とりまとめ役の読み。オーナーの言葉ではない）の「再実行用スクリプトの検査を、別の印にも広げる」による。オーナーの言葉には無いので、tag の前に入れるかはとりまとめ役とオーナーが決めてよい（入れないなら、inside-run-mark のチェックが、印のある環境で 77 で終える決まりに頼ることになる）。
- 2026-12-07（2 回目）: tag の前に入れるか（前の回の聞きたかったことの 7 つめ）は、オーナーの答え待ち。お勧め（入れる）で進めている（とりまとめ役の代理回答）。並びは answer-by-agent のあと、script-mark-reset の前にした（オーナーの b の 2 本を続けて回し、c の直しがこの行の印も同じに扱えるように。Sakka の判断）。
- 2026-12-07（2 回目）: s1-c2 の「記録の `at` が控えと同じ」を「記録が `failed` ではない」に直した。オーナーの質問 4 の答え（目印を外すスクリプトで取った「通った」は検証待ちに戻す）で、script-mark-reset が入ると記録が検証待ちに書き換わり、`at` が変わるため。直す前の道具（記録を変えない）でも直したあとの道具（検証待ちに戻す）でも通る形。もともと見たかったのは「製品の落ちに数えない」こと。
- **別の行にした**（Sakka の判断）: 足す先の script-keep-mark は通っているので、そこに足さなかった。inside-run-mark は 3 つのリポジトリを直すので、Kantoku の検査だけのこの行を分けて小さくした。作る順は inside-run-mark のあと（after で縛った。印の名前が決まってから）。
- 外す書き方の並びは script-keep-mark の r1（オーナーの Q2 の答え。12/6 の回）にそろえた。`env -i` は `DAIHON_AGENT` の検査で前から当たるので、ここでは足さない。
- 入口を確かめるチェック（gekidan-ask など）の再実行用スクリプトは、いま「目印 `DAIHON_AGENT` があれば 77 で終わる」形で、修正ループの開発役には両方の印が付くので、そのままでも 77 で終わる。チェックの文と、置いてあるスクリプトは変えない。
- チェックは script-keep-mark と同じ偽の強いモデルで確かめ、本物のモデルは呼ばない。
- 直す前の道具では、s1-c1 は 1 回目の下書きがそのまま置かれるので落ちる。s1-c2 は `s2-c2`〜`s2-c4` も走るので落ちる。s2-c1 は当たる語が無いので落ちる。
- リスクフラグの条件にはどれも当たらない。先行調査は作らない。

## 変更の要約
- 2026-12-07: 中から呼ばれた印を外す書き方も、検査で作り直しになる確かめを書いた
- 2026-12-07: 印を外すスクリプトの記録は、落ちたことにならなければよい形に緩めた
- 2026-12-08: 2 つの印を渡す env -i は当たらないと、要件に書き足した
