---
id: fix-cwd-and-next
---

## 概要
初めての人が README を上から通したとき、見張りは台本の場所を省いても今いるフォルダで動くのに、修正ループは台本の場所を省くと動かなかった。どちらも、省いたら今いるフォルダ、にそろえる（オーナー。GitHub の Issue #23）。修正ループのほかにも、台本の場所を必ず求めるサブコマンドがあるので、同じにそろえる。台本の場所を付けた今までの打ち方は、そのまま動く。
また、修正ループの判定が「merge してよい」と出たあと、何をすればよいかが出ない。修正ループは commit も push もしないので、作業ブランチを切らずに回した人には、開発役が作ったファイルや台本の状態が commit されないまま残っているように見える（オーナー。Issue #28）。「merge してよい」のときは、変更がまだ commit されていないことと次の一手を 1 行で知らせる。出力の最後の行が判定である、という今の約束は変えない。

## 要件
- r1: `kantoku fix` を `--root` なしで打つと、今いるフォルダを台本のあるリポジトリとして扱い、`--root .` を付けたときと同じに動く
- r2: `--root` を取るほかのサブコマンド（`status`・`manual`・`rehearse`・`spike run`・`spike list`・`notify`・`judge log`）も `--root` を省けて、省いたら今いるフォルダを使う。`--root <DIR>` を付けた打ち方は今までどおり動く
- r3: 修正ループの判定が「merge してよい」で、作業中のフォルダに commit していない変更（開発役が作ったファイルや台本の状態）があるとき、判定の行の直前に、変更がまだ commit されていないことと次の一手（`git status` で変わったものを見て commit する。作業ブランチで回したなら、そのあと merge する）が 1 行で出る
- r4: 修正ループの出力の最後の行は、今までどおり判定の行
- r5: 判定が「merge しない」のときは、r3 の行を出さない

## ステップ

### Step 1: 台本の場所を省いたら今いるフォルダ
- [auto] s1-c1: リポジトリのルートで `kantoku fix --help`・`kantoku status --help`・`kantoku manual --help`・`kantoku rehearse --help`・`kantoku spike run --help`・`kantoku spike list --help`・`kantoku notify --help`・`kantoku judge log --help` を 1 つずつ実行する → どれも終了コード 0 で、`Usage:` で始まる行に `--root` が無い（必ず渡す引数として並んでいない）
  - covers: r2
  - title: 台本の場所を求めていたサブコマンドが、どれも省ける
- [auto] s1-c2: リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-rootless" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-rootless" && cd "$ROOT/.tmp/try-rootless"` のあと、`kantoku spike list` と `kantoku spike list --root .`、`kantoku manual` と `kantoku manual --root .` を順に実行する → 2 組とも、`--root` の有る無しで終了コードと標準出力が同じ。`kantoku spike list` は終了コード 0 で、標準出力に `global-hotkey` と `notify-permission` がある
  - covers: r2
  - title: 台本の場所を省いても、付けたときと同じ結果が出る

### Step 2: merge してよいのあと、次の一手が出る
- [auto] s2-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-fixnext1" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixnext1" && cd "$ROOT/.tmp/try-fixnext1" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`--root` を付けずに `SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "$ROOT/.tmp/try-fixnext1-out.txt"` を実行し、続けて `git status --short` を実行する（見本の台本の `session-handoff` には落ちた記録があるので開発役が呼ばれ、`SAMPLE_CLI_FULL=1` で試験台の `handoff` が使えるので通る） → `kantoku fix` の終了コードが 0 で、標準出力の最後の空でない行が `判定: merge してよい` で始まり、その直前の空でない行に `commit` と `git status` がどちらもある。`git status --short` に `fixed.txt` が出る
  - covers: r1, r3, r4
  - title: merge してよいのあと、まだ commit していないことと次の一手が判定の直前に出る
- [auto] s2-c2: リポジトリのルートで `ROOT=$(pwd); T=$ROOT/.tmp/try-fixnext-tools; mkdir -p "$T" && printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "%s/Daihon/examples/sample-project/sample-cli" "$@"\n' "$ROOT" > "$T/sample-cli-no-list" && chmod +x "$T/sample-cli-no-list" && printf 'mkdir -p bin\ncp "%s/sample-cli-no-list" bin/sample-cli\n' "$T" > "$T/break-list.sh" && rm -rf "$ROOT/.tmp/try-fixnext2" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixnext2" && cd "$ROOT/.tmp/try-fixnext2" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $T/break-list.sh" > "$ROOT/.tmp/try-fixnext2-out.txt"` を実行し、続けて `git status --short` を実行する（開発役は `list` だけ何も出さない偽物の `sample-cli` を置き、`session-start` を壊す） → `kantoku fix` の終了コードが 0 でなく、標準出力の最後の空でない行が `判定: merge しない` で始まり、標準出力のどの行にも `git status` が無い。`git status --short` に `bin/` が出る（commit していない変更はある）
  - covers: r4, r5
  - title: merge しないのときは、次の一手の行を出さない

## メモ
- 2026-12-05（朝）: オーナーの 12/4 21 時半ごろの報告（初めての人として README を上から通したあと）と、12/5 8 時 50 分ごろの「次に作るものは、初めての人が触る出力まわりの Issue（#23〜#28）にしてください。何本のシナリオにまとめるかは任せます」から書いた（とりまとめ役の依頼）。オーナーの言葉:
  - 「kantoku fix は --root が必須なのに、kantoku watch --once は無しで動く。どちらも、省いたら今いるフォルダ、にそろえたい。」
  - 「修正ループの判定「merge してよい」のあと、何をすればよいかが出ない。ブランチを切らずに main で回した人には、作られたファイル（bin/add や台本の状態）が commit されないまま残るように見える。「変更はまだ commit されていません」と、次の一手を 1 行出したい。」
- 6 つの Issue を 3 本に分けた（とりまとめ役のお勧めどおり。道具と直す場所が分かれるため）。この行（#23・#28。Kantoku の修正ループの入口と締め）、watch-next-step（#24・#25・#26。Kantoku の見張りの出力）、write-no-leftovers（#27。Sakka）。
- 作る順は、この行 → watch-next-step → write-no-leftovers を勧める（Sakka の判断。とりまとめ役のお勧めの 1 → 2 → 3 から、1 と 2 を入れ替えた）。理由: watch-next-step で出す次の一手の行（`kantoku fix --scenario <id>`）は、この行が先に入っていれば `--root` 無しの短い形で出せ、その行を見張りと同じフォルダでそのまま打てることを watch-next-step の s1-c2 で確かめるため。3 本のあいだに `after` は付けない（前のものが落ちていると後ろが見張られない。Issue #38）。
- `--root` をそろえる範囲は、`--help` で必須と分かったもの（`status`・`manual`・`rehearse`・`spike run`・`spike list`・`notify`。とりまとめ役が確かめた事実）に、Kantoku のコードで同じく必須になっている `judge log` を足した（Sakka がコードを読んで確かめた）。
- s1-c1 は、clap の `--help` の `Usage:` の行に、必ず渡す引数だけが並ぶことで見る（省ける引数は `[OPTIONS]` にまとまる）。直す前の道具では、どの行にも `--root <DIR>` が並ぶので落ちる。
- s1-c2 は、直す前の道具では `--root` 無しの打ち方が引数の誤りで終わり、`--root .` を付けたものと終了コードが違うので落ちる。`kantoku manual` の終了コードが 0 かどうかは見ない（人の確認が残っているときの終了コードは作りに依るため）。
- s2-c1 は `--root` を付けずに打つので、r1 も同じチェックで見る。直す前の道具では引数の誤りで終わり、判定の行が出ないので落ちる。
- 判定の行の直前の 1 行は、言い回しで縛らず、`commit` と `git status` の 2 つで見る（とりまとめ役の代理回答。コマンドの名前で見る）。`git status` を次の一手の書き出しにしたのは、何が変わったかを見てから commit するのが、作業ブランチで回した人にも main で回した人にも同じ一手だから（Sakka の案）。
- 作業中のフォルダに commit していない変更が無いとき（すでに commit 済み）は、r3 の行を出さない（とりまとめ役のお勧めどおり。うその案内にならないように）。ただし、修正ループは台本の状態（`state/`）をいつも書くので、この場面は小さな見本では作りにくく、チェックにはしていない（作る側が、変更が無いときに出さないことを Kantoku のテストで確かめる）。何を commit していない変更に数えるか（git で無視しているものは数えない、など）は作る側に任せる。
- `--json` の出力は今までどおり JSON だけ（次の一手を JSON に出すかは作る側に任せる。チェックでは見ない）。
- 「出力の最後の行が判定」は、recheck-base-merged の s1-c1・s2-c1・s3-c1、readme-own-project の s2-c3、README の文が頼っている。次の一手の行を判定の直前に置くのはそのため（とりまとめ役の代理回答どおり）。
- Gekidan の README の「自分のプロジェクトで使い始める」の行（`kantoku fix --root . --scenario <id>`）は、今回は変えない（とりまとめ役のお勧め。readme-own-project の s2-c1〜s2-c3・s3-c1 がコマンドの行を見ていて、変えると通っている重いチェックが検証待ちに戻るため）。`--root .` を付けた形は直したあとも動く。変えるなら、Issue #22 などで README を触るときに一緒に（オーナーに確かめる。聞きたかったこと）。
- Gekidan 自身の台本のチェックの文の `kantoku fix --root …` は変えない（r2 で `--root` を付けた打ち方は今までどおり動く）。
- s2-c1・s2-c2 の見本と偽物の作り方は recheck-base-merged の Step 1・2 と同じ形だが、別の作業用のフォルダ（`.tmp/try-fixnext-tools`・`.tmp/try-fixnext1`・`.tmp/try-fixnext2`）に作る（ほかのシナリオのチェックが作るファイルに頼らないため）。s2-c1 の判定が「merge してよい」になるのは、recheck-base-merged の s2-c1 の 2 回目と同じ理由（`SAMPLE_CLI_FULL=1` で落ちるようになるチェックが無い）を見込んでいる。にせのものだけでは「merge してよい」に届かないと分かったら、自分で合わせずに詰まりとして報告してもらう。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の出力と引数の直し。git は手元の道具で `third-party-app` に数えない）。先行調査は作らない。P1 は、オーナーが「次に作るもの」と名指ししたため（とりまとめ役のお勧めどおり）。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s2-c1 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、`session-handoff` を強いモデルなしで回す修正ループは、この検証待ちのせいで「merge しない」になり、期待が成り立たなくなるため。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-05: 台本の場所を省けることと、merge してよいのあとの次の一手の確かめを書いた
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
