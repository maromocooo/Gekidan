---
id: script-keep-mark
---

## 概要
v0.1.1 から、Sakka が起動したエージェントと修正ループの開発役には目印（環境変数 DAIHON_AGENT）が付き、目印のある所からの人の確認の記録と承認は断られる。ところが、あるチェックの手順に「目印の無いシェルで」とあったとき、見張りの強いモデルが書いた再実行用スクリプトは、止まる代わりに先頭で目印を外していた。目印の付いた開発役がそのスクリプトを走らせると、スクリプトの中では人として記録できてしまう（GitHub の Issue #62）。
そこで、再実行用スクリプトの検査に「目印を外す書き方」を足す。外す書き方には、目印を消す・空の値にする・環境ごと消す書き方を含める（オーナーの Q2 の答え）。空でない値を付ける書き方と、目印を調べるだけの書き方は通す。検査は、強いモデルが書いた下書きを置く前だけでなく、すでに置いてあるスクリプトを走らせる前にも行う（Q3）。強いモデルへの頼みの文にも、目印を外さず、目印の無いシェルが要るチェックは目印があれば「この環境では実行できない」で終える、という決まりを足す。

## 要件
- r1: 再実行用スクリプトの検査（script-lint の r2）に、目印 `DAIHON_AGENT` を外す書き方の検査が加わる。外す書き方は、`unset DAIHON_AGENT`、`env -u DAIHON_AGENT`（`--unset` を含む）、空の値にする代入（`DAIHON_AGENT=`・`DAIHON_AGENT=""`・`DAIHON_AGENT=''`。コマンドの前に置く形も、1 行の代入も、`export DAIHON_AGENT=` も）、環境ごと消す `env -i`（`--ignore-environment` を含む）。2026-12-08 から、2 つの印（この目印と、中から呼ばれた印 `GEKIDAN_INSIDE_RUN`）をどちらも渡している `env -i` は外す書き方に数えない（script-env-i-keep-marks の r1・r2）
- r2: 空でない値を付ける書き方（`DAIHON_AGENT=outer-test sakka write …`、`export DAIHON_AGENT=outer-test` など）と、目印を調べるだけの書き方（`[ -n "${DAIHON_AGENT:-}" ]` など）は、r1 の検査に引っかからない
- r3: 強いモデルが書いた下書きが r1 の検査に引っかかったら置かず、引っかかった行と、目印を外さない決まりを添えて、同じ見張りの中で強いモデルに書き直させる。見張りの出力に、そのチェックの id と、目印を外す書き方だったので書き直させたことが出る。書き直しの回数と、打ち切ったときの詰まりの知らせは script-lint の r5・r7 のまま
- r4: Kantoku が強いモデルに再実行用スクリプトを書かせるときの指示（初めて確かめる・作り直す・切り分けのどれでも）に、「目印 `DAIHON_AGENT` を外したり空にしたりしない（`unset`・`env -u`・空の値・`env -i` を書かない）。目印の無いシェルが要るチェックは、目印があれば（`[ -n "${DAIHON_AGENT:-}" ]`）理由を 1 行出して終了コード 77 で終える」がある。2026-12-08 から、「`env -i` を書かない」は「印を渡さない `env -i` を書かない」になり、環境を空にしたいときの形が足される（script-env-i-keep-marks の r6）
- r5: すでに置かれた再実行用スクリプトも、走らせる前に r1 の目印の検査を通す。見張り（修正ループの中の見張り直しを含む）でも、記録を変えずに走らせる口（`--no-record`。rerun-before-done の r3）でも同じ。引っかかったスクリプトは走らせない。走らせる前の検査は目印の分だけで、文法と ASCII でない文字の検査は今までどおり置く前だけ
- r6: r5 で引っかかったとき、強いモデルが使える見張りでは、同じ見張りの中で強いモデルに作り直させる（r3 と同じものを添える）。作り直したスクリプトが置く前の検査を通れば置いて、それで確かめる
- r7: 強いモデルが使えないとき（`--no-model`、強いモデルの設定が無い）は、r5 で引っかかったチェックを走らせずに、落ちたとは記録せず（前の「通った」を検証待ちに戻すのは script-mark-reset）、モデルが要るチェックに数える（`--json` の `needs_model` に入る）。見張りの出力に、そのチェックの id と、目印を外す書き方なので走らせなかったことと、引っかかった行が出る。`--no-record` の口では、そのチェックは「走らせられない」に、同じ理由つきで出る
- r8: Kantoku の README（英語と日本語）の再実行用スクリプトの決まりに、目印 `DAIHON_AGENT` を外す書き方（r1 の 4 つ）は検査で作り直しになることと、目印の無いシェルが要るチェックは目印があれば 77 で終えることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 下書きを置く前に、目印を外す書き方を見つける
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); T=$D/tools; mkdir -p "$T"` に、Kantoku の README の最小の `fake-model.sh` と同じやり方で偽の強いモデル `$T/fake-strong.sh` を作る。偽物は、標準入力で受けたプロンプトを `$T/prompts/` に通し番号のファイルで残し、プロンプトの `チェック <id>:` の行で同じチェックについて何回目かを数え、プロンプトに書かれた下書きの場所に、見出しの 2 行（`# daihon-check:`・`# def-hash:`）と本文を書いて、`KANTOKU_VERIFY_RESULT: passed` を出す。本文は `FAKE_MODE` で変わる: `unset` は 1 回目が `set -euo pipefail; unset DAIHON_AGENT; echo ok`、2 回目からが `set -euo pipefail; echo ok`。`outer` は毎回 `set -euo pipefail; DAIHON_AGENT=outer-test true; [ -n "${DAIHON_AGENT:-}" ] || true; echo ok`。`good` は毎回 `set -euo pipefail; echo ok`（目印を外す書き方の文字列は、偽物の本文も探す文字列も、この再実行用スクリプト自身が検査に引っかからないよう、分けてつないで作る）。続けて `cp -R Daihon/examples/v2 "$D/w" && cd "$D/w" && printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`FAKE_MODE=unset KANTOKU_STRONG_MODEL="cmd:sh $T/fake-strong.sh" PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-start --force --json > "$D/out.json"` を実行する → 足した `s2-c2` が `passed` になる。`$T/prompts/` の中で `チェック s2-c2:` を含むプロンプトがちょうど 2 つあり、1 つ目に `DAIHON_AGENT` と `77` をどちらも含む決まりの行があり、2 つ目に引っかかった行 `unset DAIHON_AGENT` がある。`$D/out.json` に、`s2-c2` と、目印を外す書き方だったので書き直させたことが出る。`daihon/state/scripts/session-start/s2-c2.sh` に `unset` が無い
  - covers: r1, r3, r4
  - title: 目印を外す下書きは置かれず、書き直してから置かれる
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ偽物と準備を新しい `D=$(mktemp -d)` に作り、`FAKE_MODE=outer` で s1-c1 と同じ `kantoku watch` を実行する → `s2-c2` が `passed` になり、`チェック s2-c2:` を含むプロンプトはちょうど 1 つ（書き直しは頼まれていない）。`daihon/state/scripts/session-start/s2-c2.sh` に `DAIHON_AGENT=outer-test` と `[ -n "${DAIHON_AGENT:-}" ]` がある
  - covers: r2
  - title: 空でない値を付ける書き方と、調べるだけの書き方は、そのまま置かれる

### Step 2: 置いてあるスクリプトも、走らせる前に調べる
- [auto] s2-c1: リポジトリのルートで、s1-c1 と同じ偽物を新しい `D=$(mktemp -d)` に作り、`mkdir -p "$D/ran"` のあと、`cp -R Daihon/examples/v2 "$D/w" && cd "$D/w"` で写しを作って、`session-start.md` の末尾に s1-c1 と同じ形の自動のチェックを `s2-c2` から `s2-c10` まで 9 個足し（操作と期待は 9 個とも `空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる` に、それぞれ違う語を 1 つ足したもの）、`git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` を実行する。`FAKE_MODE=good` で s1-c1 と同じ `kantoku watch` を実行して 9 個を `passed` にし、そのときの 9 個の記録の `at` を控えてから、`daihon/state/scripts/session-start/` の 9 個のスクリプトの先頭の 3 行（見出しの行）を残して、本文をそれぞれ次に置き換える（`<id>` はそのチェックの id）: `s2-c2` は `unset DAIHON_AGENT`、`s2-c3` は `env -u DAIHON_AGENT true`、`s2-c4` は `DAIHON_AGENT= true`、`s2-c5` は `DAIHON_AGENT="" true`、`s2-c6` は `DAIHON_AGENT='' true`、`s2-c7` は `export DAIHON_AGENT=`、`s2-c8` は `env -i PATH="${PATH}" true`、`s2-c9` は `DAIHON_AGENT=outer-test true`、`s2-c10` は `[ -n "${DAIHON_AGENT:-}" ] || true` の行のあとに、どれも `touch "$D/ran/<id>"` と `echo ok` の 2 行（`$D` は絶対パスで書く。外す書き方の文字列は s1-c1 と同じく分けてつないで作る）。続けて `PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-start --no-model --force --json > "$D/out2.json"` と `ls "$D/ran"` を実行する → `ls` に出るのは `s2-c10` と `s2-c9` の 2 つだけ（目印を外す 7 個は走っていない）。`$D/out2.json` の `needs_model` に `s2-c2` から `s2-c8` の 7 個がどれもあり、`s2-c9` と `s2-c10` は無い。`$D/out2.json` に、`s2-c2` から `s2-c8` のそれぞれについて、目印を外す書き方なので走らせなかったことが出る。`s2-c2` から `s2-c8` の記録の `state` は、どれも `failed` ではない（製品の落ちとして記録されていない）
  - covers: r1, r2, r5, r7
  - title: 目印を外すスクリプトはモデルなしの見張りで走らず、付ける・調べる書き方は走る
- [auto] s2-c2: リポジトリのルートで、s1-c1 と同じ偽物と準備（`s2-c2` を 1 個だけ足す）を新しい `D=$(mktemp -d)` に作り、`mkdir -p "$D/ran"` のあと、`FAKE_MODE=good` で s1-c1 と同じ `kantoku watch` を実行して `s2-c2` を `passed` にしてから、`s2-c2.sh` の先頭の 3 行を残して、本文を s2-c1 の `s2-c2` と同じ 3 行（`unset DAIHON_AGENT`・`touch "$D/ran/s2-c2"`・`echo ok`）に置き換える。続けて `DAIHON_AGENT=outer-test PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-start --no-model --no-record > "$D/out3.txt"` と `ls "$D/ran"` を実行する（目印の付いた所から、記録を変えずに走らせる口を打つ。修正ループの開発役が走らせるのと同じ形） → `ls` の出力は空。`$D/out3.txt` で、`s2-c2` が走らせられないと出て、その理由に目印を外す書き方であることと `unset DAIHON_AGENT` がある
  - covers: r5, r7
  - title: 目印の付いた所から記録を変えずに走らせる口でも、目印を外すスクリプトは走らない
- [auto] s2-c3: リポジトリのルートで、s2-c2 と同じ準備（`s2-c2.sh` の本文を置き換えるところまで）を新しい `D=$(mktemp -d)` に作り、`rm -rf "$T/prompts"` のあと、`FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh $T/fake-strong.sh" PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-start --force --json > "$D/out4.json"` と `ls "$D/ran"` を実行する（強いモデルが使える見張り） → `ls` の出力は空（置いてあった目印を外すスクリプトは走っていない）。`$T/prompts/` の中で `チェック s2-c2:` を含むプロンプトが 1 つ以上あり、そのどれかに `unset DAIHON_AGENT` の行と、`DAIHON_AGENT` と `77` をどちらも含む決まりの行がある。`s2-c2` は `passed` で、`daihon/state/scripts/session-start/s2-c2.sh` に `unset` が無い
  - covers: r6
  - title: 強いモデルが使える見張りでは、置いてあった目印を外すスクリプトが作り直される

### Step 3: README に書く
- [auto] s3-c1: リポジトリのルートで `grep -n 'DAIHON_AGENT' Kantoku/README.ja.md Kantoku/README.md` を実行する → どちらのファイルにも、`unset` と `env -i` をどちらも含む行と、`77` を含む行がある。`README.md` の出た行に、ひらがなとカタカナが無い
  - covers: r8
  - title: Kantoku の README に、目印を外すスクリプトは作り直しになることが書いてある

## メモ
- 2026-12-06（13 時すぎ）: とりまとめ役の依頼で詳細を書いた。GitHub の Issue #62。オーナーの言葉（12/6 昼）「#62（再実行用スクリプトが自分で目印を外す）を直す。…スクリプトの検査で、目印を外す・書き換える書き方があれば作り直しにする形を考えています。」と、Q2 の答え「はい（外す書き方だけ）。ただし、空の値にする書き方（DAIHON_AGENT= など）と、環境ごと消す書き方（env -i など）も、『外す』に含めてください。」、Q3 の答え（お勧めどおり。置いてあるスクリプトも、次の再実行の前に作り直しに回す）。
- 足す先の script-lint・sakka-agent-mark は通っているので、そこに足さず、定義も変えずに別の行にした（前の回の案のまま）。after は通っている 2 つだけ。dev-everywhere・fix-files-across-commits・fix-verdict-unverified とは縛らない（オーナー）。P1 はオーナーの名指しのため。リスクフラグの条件にはどれも当たらない（1 台の機械の中の、スクリプトの文字列の検査）。先行調査は作らない。
- 前からあるスクリプトとの関係（とりまとめ役が数えた事実）: Gekidan の台本の再実行用スクリプトで目印を外しているものは、いま 0 本。空でない値で付けるもの（sakka-agent-mark の s1-c3、rerun-before-done の s6-c4〜s6-c6、view-choices-undo の s2-c1・s2-c2）と、調べるだけのもの（write-close-and-allow、sakka-agent-mark）はあり、r2 でどれも通る。s1-c2・s2-c1 がその 2 つの形を見る。
- このシナリオ自身の再実行用スクリプトは、目印を外す書き方の文字列（偽物の本文と、探す文字列）を中に持つ。そのままだと、この行ができたあと、走らせる前の検査（r5）に自分が引っかかって走らなくなる。script-lint の s1-c1 と同じく、文字列は分けてつないで作る（チェックの文に書いた）。検査が、分けてつないだ形まで見破ろうとしないこと（r1 の 4 つの書き方を文字どおりに探すこと）は、作る側への注意。
- r5 の「走らせる前の検査は目印の分だけ」は Sakka の判断。文法と ASCII でない文字の検査まで走らせる前に足すと、12/3 より前の書き方のスクリプトが急に走らなくなるおそれがあり、Q3 の答えの範囲（目印）を超えるため。
- r7 で記録を変えないのは、今のモデルが要るチェック（定義が変わってスクリプトが古いなど）と同じ扱いにするため（Sakka の判断）。前に付いた「通った」は、目印の無い見張りで走ったもので、外しても何も変わらない所で付いたので、そのまま残してよいと見た。目印の付いた所で走らせる口（`--no-record`）でだけ、走らせないことが守りになる（s2-c2）。
  - 2026-12-07: オーナーの答え（終わりのまとめの質問 4）「いいえ。目印を外すスクリプトで取った『通った』は当てにしないので、検証待ちに戻してください。」で覆った。戻す直しは新しい行 script-mark-reset に書いた（この行は通っているので、要件を足さない）。r7 の「記録を変えず」を「落ちたとは記録せず」に直し、s2-c1 の「記録の `at` が控えと同じ」を「記録が `failed` ではない」に直した（直す前の道具でも、script-mark-reset のあとの道具でも通る形。直したので s2-c1 は検証待ちに戻る）。
- 強いモデルへの決まりの言い回し（r4）は、とりまとめ役が添えた案の「目印のある所では 77 で理由を出して終える」をそのまま入れた。manual-batch の s2-c1 のように手順の中で `daihon check` を打つチェックは、この決まりで、目印のある所では 77 で終わる書き方になる見込み（manual-batch のチェックの文は変えていない）。
- s2-c1 で足す 9 個のチェックの操作と期待は、定義のハッシュが重ならないよう、1 語ずつ変えてよい（中身は見ない。偽物は `echo ok` を書くだけ）。見出しの 3 行を残して本文を置き換える形は script-lint の s3-c1 と同じ（定義のハッシュは変わらないので、スクリプトは古くならない）。
- `needs_model` の中の id の書き方（`s2-c2` か `session-start/s2-c2` か）は今の `--json` のままでよく、チェックは id を含むかで見る。
- 偽物の強いモデルの答え方（`KANTOKU_VERIFY_RESULT`・下書きの場所の行）は Kantoku の README のとおり。偽物の置き場は `mktemp -d` で毎回新しく作り、本物のモデルは呼ばない。
- 直す前の道具では、s1-c1 は 1 回目の下書きがそのまま置かれて落ちる。s1-c2 は直す前の道具でも通る見込み（壊さないことを見る）。s2-c1 は 7 個が走って `ran` に出るので落ちる。s2-c2 は `s2-c2` が走るので落ちる。s2-c3 は置いてあったスクリプトがそのまま走るので落ちる。s3-c1 は README に当たる行が無いので落ちる。

## 変更の要約
- 2026-12-06: 目印を外す書き方を、置く前と走らせる前に見つけて作り直す確かめを書いた
- 2026-12-07: 目印を外すスクリプトの記録は、落ちたことにならなければよい形に緩めた
- 2026-12-08: 2 つの印を渡す env -i は外す書き方に数えないと、要件に書き足した
