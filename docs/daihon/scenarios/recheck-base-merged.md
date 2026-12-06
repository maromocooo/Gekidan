---
id: recheck-base-merged
---

## 概要
修正ループの最後の判定は、ループを始めた時点の状態を基準にして「前から落ちていた」を数える。そのため、ある回が壊したチェックを merge せずに作業中のフォルダに残したまま次の回を回すと、壊れたチェックは次の回の始めにはもう落ちているので「前から落ちていた」に数えられ、「merge してよい」と出てしまう（朝の報告でとりまとめ役が見つけた判定の穴）。
merge していない変更が残っているあいだは、最後に merge した時点も判定の基準に使い、前の回が壊したものを「前から」に数えないようにする（オーナー「お勧めどおり」）。
merge していない変更が無いときの判定は、今までどおりにする。

## 要件
- r1: 前の修正ループの変更が merge されずに作業中のフォルダに残ったまま次の修正ループを回したとき、判定は、最後に merge した時点（merge していない変更が無かった最後の修正ループを始めた時点）でも、この修正ループを始めた時点でも落ちていたチェックだけを「前から落ちていた」に数える。それ以外の落ちたチェックは「修正ループのあいだに落ちるようになったもの」に数え、「merge しない」になる
- r2: 最後に merge した時点を基準に使ったときは、そのことと、その時点の日時が 1 行で出る
- r3: merge していない変更が無いとき（前の回の変更が merge されたあと）は、今までどおり、この修正ループを始めた時点だけを基準にする
- r4: r1 で「修正ループのあいだに落ちるようになったもの」に数えたチェックは、修正ループの順番待ちに入れない
- r5: 台本の状態（`state/`）と、Kantoku・Daihon の実行時ディレクトリの変化は、merge していない変更に数えない
- r6: Kantoku の README に、merge していない変更があるあいだの判定の基準と、何を merge していない変更に数えるかが書いてある

## ステップ

### Step 1: 前の回が壊したまま次の回を回しても、merge してよいと出ない
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); T=$ROOT/.tmp/try-rbase-tools; mkdir -p "$T" && printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/Daihon/examples/sample-project/sample-cli" "$@"\n' "$ROOT" > "$T/sample-cli-no-list" && chmod +x "$T/sample-cli-no-list" && printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "$T" > "$T/break-list.sh" && rm -rf "$ROOT/.tmp/try-rbase1" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-rbase1" && cd "$ROOT/.tmp/try-rbase1" && git init -q && git add -A && git commit -qm base` のあと、`SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $T/break-list.sh"` で 1 回目の修正ループを回し（開発役は `list` だけ何も出さない偽物の `sample-cli` を置く。判定は「merge しない」）、変更を commit せずに残したまま、同じ PATH と `SAMPLE_CLI_FULL=1` で開発役を `cmd:touch fixed.txt` にした 2 回目の修正ループを回す → 2 回目の `kantoku fix` は最後の行が「merge しない」で、終了コードが 0 でない。「修正ループのあいだに落ちるようになったチェック」に `session-start/s1-c2` が理由の 1 行つきで出て、「前から落ちていたチェック」には出ない。merge していない変更が残っているので最後に merge した時点（1 回目の修正ループを始めた時点）も基準に使ったことが、その日時つきで 1 行出る
  - covers: r1, r2
  - title: 前の回が壊したチェックは、次の回で「前から落ちていた」に数えない
- [auto] s1-c2: 続けて（1 回目の修正ループの変更は commit しないまま）同じ 2 回目の修正ループを `--json > fix.json` を付けてもう 1 度回し、`jq '{merge, newly_failed, already_failed, queued}' fix.json` と `kantoku fix --root . --queue` を実行する → `kantoku fix` の終了コードが 0 でなく、`jq` の出力は `merge` が `"blocked"`、`newly_failed` に `session-start/s1-c2` があり、`already_failed` と `queued` には `session-start/s1-c2` も `session-start` も無い。`kantoku fix --queue` に `session-start` は出ない
  - covers: r1, r4
  - title: 前の回が壊したチェックは、順番待ちにも入らない

### Step 2: merge したあとは、今までどおり
- [auto] s2-c1: s1-c1 で作った偽物を使い、リポジトリのルートで `ROOT=$(pwd); T=$ROOT/.tmp/try-rbase-tools; rm -rf "$ROOT/.tmp/try-rbase2" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-rbase2" && cd "$ROOT/.tmp/try-rbase2" && git init -q && git add -A && git commit -qm base` のあと、s1-c1 と同じ 1 回目の修正ループを回し、`git add bin && git commit -qm merged` で開発役の変更だけを commit してから（とりまとめ役が merge したのに当たる。台本の状態と実行時ディレクトリの変化は commit しないまま）、s1-c1 と同じ 2 回目の修正ループを回す → 2 回目の `kantoku fix` は最後の行が判定の行で、その行に `session-start/s1-c2` も `落ちるようになった` も無い（判定の頭と終了コードは問わない。2 回目は名指しした `session-handoff` の検証待ちが確かめられずに残る形で、その判定は fix-verdict-unverified で見る）。`session-start/s1-c2` は「前から落ちていたチェック」に出て、「修正ループのあいだに落ちるようになったチェック」には出ず、修正ループの順番待ちに `session-start` を入れたことが出る。最後に merge した時点を基準に使ったという行は出ない
  - covers: r3, r5
  - title: merge したあとの回は、今までどおりの基準で判定する

### Step 3: 前の回で直したものを、merge しないうちに壊しても見逃さない
- [auto] s3-c1: s1-c1 で作った偽物を使い、リポジトリのルートで `ROOT=$(pwd); T=$ROOT/.tmp/try-rbase-tools; rm -rf "$ROOT/.tmp/try-rbase3" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-rbase3" && cd "$ROOT/.tmp/try-rbase3" && mkdir -p bin && cp "$T/sample-cli-no-list" bin/sample-cli && git init -q && git add -A && git commit -qm base && PATH="$PWD/bin:$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --no-model --force` で、壊れた `sample-cli` を merge 済みにして `session-start/s1-c2` を落ちた記録にしてから、同じ PATH で `SAMPLE_CLI_FULL=1` を付けずに `kantoku fix --root . --scenario session-start --yes --no-model --max-retries 1 --worker "cmd:rm -rf bin"` で 1 回目の修正ループを回し（直す。`SAMPLE_CLI_FULL=1` が無いので `session-handoff/s2-c1` は落ちた記録のまま残る。1 回目の判定はこのチェックでは見ない）、commit せずに残したまま、同じ PATH と `SAMPLE_CLI_FULL=1` で `--scenario session-handoff`、開発役を `cmd:sh $T/break-list.sh` にした 2 回目の修正ループを回す（`session-handoff` に落ちたチェックがあるので開発役が走り、`session-start` で直したものをまた壊す） → 1 回目の `kantoku fix` で `session-start` の落ちていたチェックが通る。2 回目の `kantoku fix` は最後の行が「merge しない」で、終了コードが 0 でない。`session-start/s1-c2` は「修正ループのあいだに落ちるようになったチェック」に出て、「前から落ちていたチェック」には出ない（最後に merge した時点では落ちていたが、この修正ループを始めた時点では通っていた）
  - covers: r1
  - title: 前の回で直して merge 前にまた壊したものも、落ちるようになったに数える

### Step 4: README で伝える
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.md` を読む → merge していない前の修正ループの変更が残っているあいだは、最後に merge した時点とこの修正ループを始めた時点の両方で落ちていたチェックだけを「前から落ちていた」に数えることと、何を merge していない変更に数えるか（台本の状態と実行時ディレクトリの変化は数えないこと）が書いてある
  - covers: r6
  - title: merge していないあいだの判定の基準が README にある

## メモ
- 2026-12-04（昼）: オーナーが朝の報告の 3 に「判定の穴は、お勧めどおり台本に足してください」と答えた。とりまとめ役のお勧めは「merge していない変更があるあいだは、判定の基準を最後に merge した時点に取る」。
- recheck-before-merge に足さず別のシナリオにしたのは、recheck-before-merge は全部のチェックが通っていて、チェックを足すと「通った」でなくなるため（とりまとめ役が確かめた事実。view-jump-to-todo と同じ扱い）。recheck-before-merge のチェックの定義は変えていない。
- 仮決め（Sakka。オーナーの確認待ち）: お勧めの「基準を最後に merge した時点に取る」だけだと、前の回で直したチェックを、merge しないうちに次の回が壊したとき、最後に merge した時点では落ちていたので「前から」に数えられて見逃す。そこで「最後に merge した時点でも、この修正ループを始めた時点でも落ちていた」ものだけを「前から」にした（r1、s3-c1）。朝の報告の穴（s1-c1）には、お勧めと同じ結果になる。
- 「merge した」の見分け方は作る側が決め、README に書く（r6）。チェックの一時の写しでは、開発役の変更を commit することを merge に当てた。Gekidan の実際の形では、開発役はサブモジュールの作業中のフォルダを直接直して commit せず、とりまとめ役がサブモジュールで commit して merge する。親の Gekidan の `git status` では、サブモジュールの中の commit していない変更（modified content）と、サブモジュールの commit が進んだだけのもの（new commits）は見分けられる。後者は merge した変更として扱う必要がある（Sakka の読み。親でサブモジュールの指す commit をすぐ commit しないことがあるため）。
- 最後に merge した時点の状態は、Kantoku が修正ループを始めるときに控えておく必要がある（merge していない変更が無い時点で始めた修正ループの、始めの状態）。控えの置き場所は Kantoku の実行時ディレクトリ（作る側が決める）。
- 偽物の `sample-cli` と開発役は recheck-before-merge の Step 2 と同じ形だが、別の作業用のフォルダ（`.tmp/try-rbase-tools`）に作る。ほかのシナリオのチェックが作るファイルに頼らないため。
- このシナリオのチェックは、`~/Gekidan` を文に書かず、リポジトリのルート（再実行用スクリプトのカレントディレクトリ）からの場所で書いた（quick-start のメモと同じ）。
- `--json` のキー `queued` は recheck-before-merge の仮決めのまま。基準に使った時点を `--json` にどう出すかは作る側に任せた（チェックでは見ていない）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の判定の直し）。P1 は recheck-before-merge と同じ（merge の門が誤って開くのを防ぐため。Sakka の案）。いつ作るか（公開の前か後か）は、とりまとめ役がオーナーに聞いている。
- 2026-12-05（夜）: 修正ループが s3-c1 で止まった（開発役が台本の側と報告）。`kantoku fix --scenario` は担当シナリオに落ちた自動のチェックが無いと開発役を呼ばない（前からの動き）ので、元の文では 1 回目で `session-handoff` が直り、2 回目に開発役が走らなかった。とりまとめ役が手で確かめた流れ（1 回目は `session-start` を `SAMPLE_CLI_FULL=1` なしで直し、`session-handoff` を落ちたまま残す。2 回目は `session-handoff` を `SAMPLE_CLI_FULL=1` ありで回して開発役に壊させる）に s3-c1 を直した。1 回目の判定は `SAMPLE_CLI_FULL=1` が無いので「merge しない」になるが、このチェックの要点ではないので期待に入れていない。見出しと Step 3 の意味、ほかのチェックは変えていない。
- 2026-12-06（13 時すぎ）: fix-verdict-unverified（Issue #51。オーナーの Q1 の答え）で、名指ししたシナリオに落ちが無く、検証待ちが確かめられずに残ったときの判定が「merge しない」になる。s2-c1 の 2 回目の修正ループは、1 回目で `session-handoff/s2-c1` が直り、`s1-c1`（定義が変わった検証待ち）だけが残るので、この形になる。s2-c1 の期待のうち、判定の頭（「merge してよい」）と終了コード 0 をやめ、判定の行に `session-start/s1-c2` と `落ちるようになった` が無いこと（merge したあとの基準で、前から落ちていたものに数えたこと）を見る形に書き直した（Sakka。とりまとめ役の依頼）。s2-c1 の要点（前から落ちていたに数え、順番待ちに入れ、最後に merge した時点の行が出ない）は変えていない。直す前の道具でも直したあとの道具でも通る形で、s2-c1 は検証待ちに戻る。s1-c1・s1-c2 の 2 回目もこの形になるが、もともと「merge しない」を期待しているので変えていない。

## 変更の要約
- 2026-12-05: 前の回で直して壊す確認を、2 回目に開発役が必ず走る流れに直した
- 2026-12-06: merge したあとの回の確認で、判定の頭を問わない形にした
