---
id: gekidan-build-info
---

## 概要
修正ループは、判定の締めに、道具の実行ファイルがいまのソースと同じかを比べる（fix-tool-fresh・tool-build-info）。比べるのは kantoku・daihon・sakka の 3 つで、入口の gekidan は入っていない。Gekidan 自身の修正ループで gekidan を直したあと、古い gekidan のまま見張ると、古い入口で「通った」と判定が出てしまう。
オーナーの言葉（12/7）「8・9: tag の前に入れてください。gekidan を CI でビルドしてテストすること、gekidan に build-info を持たせて『道具がいまのソースと同じか』に入れること、の 2 つです。」
この行では、gekidan にも、ほかの 3 つと同じ形のビルドの情報を持たせ、修正ループの締めの比べに gekidan を足す。gekidan のソースが無いプロジェクトでは、締めの出方は今までと変わらない。

## 要件
- r1: `gekidan build-info` は、`kantoku build-info`・`daihon build-info`・`sakka build-info` と同じ形で出す。`--json` では、キーがちょうど `name`・`version`・`commit`・`source`・`source_hash`・`source_hash_now`・`source_check` の 1 つのオブジェクトで、`name` は `gekidan`。値の形と終了コードは tool-build-info の r1 と同じ。`--json` なしでは、commit・ソースの場所・ソースのハッシュと、いまのソースと同じか（同じ／違う／比べられない）を出す
- r2: `gekidan --version` は `gekidan <版>` の 1 行で、版は `build-info` の `version` と同じ
- r3: ソースのハッシュの決まりは tool-build-info の r3 と同じ。ソースの場所は、`gekidan` のクレートのフォルダ（Gekidan のリポジトリの `gekidan/`）
- r4: 作り直すたびに、そのときのソースのハッシュが実行ファイルに入る。ファイルの時刻は見ない
- r5: 環境変数 `GEKIDAN_BUILD_SOURCE` に場所を渡すと、そこをいまのソースとして比べ、`source` にもその場所が出る。その場所が無いときは `source_check` が `unknown`、`source_hash_now` が `null` で、終了コードは 0
- r6: 修正ループの判定の前の道具の比べ（fix-tool-fresh）が、`PATH` の `gekidan` にも `build-info --json` で聞く。並びは `kantoku`・`daihon`・`sakka`・`gekidan`。比べ方（ソースが修正ループのリポジトリの中にあるときだけ比べる、`違う` なら見張り直さずに「merge しない」、締めの行と `--json` の `tools`）は、ほかの 3 つと同じ
- r7: `gekidan` のソースが無いプロジェクトでは、締めの出方は今までどおり。`PATH` の `gekidan` が答えない（`build-info` を持たない古い `gekidan` など）か `PATH` に無いときに `比べられない` を出すのは、修正ループのリポジトリのルートに `gekidan/Cargo.toml` があるときだけ。それ以外のときは、`gekidan` について何も出さない
- r8: Gekidan の README（英語と日本語）の入口の節に、`gekidan build-info` と `GEKIDAN_BUILD_SOURCE` が書いてある。Kantoku の README（英語と日本語）の、判定の前に道具を比べることを書いた所（`build-info` を含む段落）に `gekidan` がある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: gekidan がビルドの情報を出す
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"` で gekidan のビルドの置き場を自分用の場所に決めてから `scripts/build-gekidan.sh` を実行し、`G="$(scripts/tools-dir.sh)/gekidan"` として、`"$G" --version`・`"$G" build-info --json`・`"$G" build-info` を実行する → `--version` の出力は `gekidan ` で始まる 1 行だけ。`build-info --json` は終了コード 0 で、出力に `jq -c 'keys'` を当てると `["commit","name","source","source_check","source_hash","source_hash_now","version"]`。`name` が `gekidan`、`version` が `--version` の版と同じ、`commit` が 40 桁の 16 進数か `null`、`source_hash` が `sha256:` と 64 桁の 16 進数、`source` がリポジトリのルートの `gekidan` フォルダの実体の場所、`source_check` が `same`。`build-info`（`--json` なし）は終了コード 0 で、出力に `source_hash` と同じ文字の並びと `同じ` がある
  - covers: r1, r2, r3
  - title: gekidan が、ほかの 3 つと同じ形でビルドの情報を出す
- [auto] s1-c2: リポジトリのルートで `G="$(scripts/tools-dir.sh)/gekidan"; S=$("$G" build-info --json | jq -r .source); D=$(mktemp -d)` のあと、`$S` の中の git が無視していないファイル（`git -C "$S" ls-files -co --exclude-standard` の出るもの）だけを `$D/src` に写し、`GEKIDAN_BUILD_SOURCE="$D/src" "$G" build-info --json` を実行する。続けて `$D/src` の中の全部のファイルの時刻を 1 日先にして同じものを実行し、続けて `$D/src` の中の `.rs` のファイルを 1 つ選んで末尾に `// changed` の 1 行を足して同じものを実行し、続けてその 1 行を消して同じものを実行し、最後に `GEKIDAN_BUILD_SOURCE="$D/none" "$G" build-info --json` を実行する → 5 回とも終了コード 0。`source_check` は順に `same`・`same`・`different`・`same`・`unknown`。5 回目の `source_hash_now` は `null`
  - covers: r4, r5
  - title: gekidan のソースを写して時刻だけ変えても同じで、中身を 1 行変えると違うと出る

### Step 2: 修正ループが gekidan も比べる
- [auto] s2-c1: リポジトリのルートで、fix-tool-fresh の s2-c1 と同じ準備を新しい `D=$(mktemp -d)` に作る。ただし、commit の前に `$W/gekidan/` に 1 行のファイル `lib.rs` を足し、偽の `daihon` と偽の `sakka` はどちらも `source` を `$D/outside`（ルートの外）にし、`$D/bin` に偽の `gekidan` を足す。偽の `gekidan` は引数が `build-info --json` なら `name` が `gekidan`、`source` が `$W/gekidan` の実体の場所、`source_check` が `different` の、fix-tool-fresh の s2-c1 の偽の `daihon` と同じ形の JSON を出して終了コード 0、ほかの引数では終了コード 2。fix-tool-fresh の s2-c1 と同じ修正ループを、`--json` なしと `--json > "$D/out.json"` 付きで（別の写しで）実行する → どちらの終了コードも 0 でない。標準出力の最後の空でない行は `判定: merge しない` で始まって `gekidan` を含む。それより前に `gekidan` と `違う` をどちらも含む行がある。JSON の `merge` が `blocked`、`rechecked` が `false`、`[.tools[] | select(.name=="gekidan") | .source_check]` が `["different"]`
  - covers: r6
  - title: リポジトリの中にソースがある gekidan が違えば、見張り直さずに merge しないと出る
- [auto] s2-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c1 と同じ準備を新しい `D=$(mktemp -d)` に作る。ただし偽の `gekidan` は、どの引数でも何も出さずに終了コード 2 で終わるもの（`build-info` を持たない古い `gekidan`）にする。(a) `$W/gekidan/` を足さない写しと、(b) `$W/gekidan/Cargo.toml`（`[package]` と `name = "gekidan"` の 2 行）を足した写しの、それぞれで s2-c1 と同じ修正ループを `--json` 付きで実行し、(a) では `--json` なしでも（別の写しで）実行する → (a) はどれも終了コード 0 で、(b) は終了コードが 0 でない。(a) の JSON の `tools` が `[]` で、`--json` なしの標準出力に `gekidan` を含む行が無い。(b) の JSON の `[.tools[] | {name, source_check}]` が `[{"name":"gekidan","source_check":"unknown"}]` で、`merge` が `blocked`
  - covers: r7
  - title: 答えない古い gekidan は、gekidan のソースがあるプロジェクトでだけ比べられないと出る
- [auto] s2-c3: （この確認で作る見本の写しは、commit の前に準備 H をしておく）リポジトリのルートで、s2-c1 と同じ準備を新しい `D=$(mktemp -d)` に作る。ただし偽の `gekidan` の `source` を `$D/outside`（ルートの外）にする（`source_check` は `different` のまま）。s2-c1 と同じ修正ループを `--json` 付きで実行する → 終了コード 0。JSON の `tools` が `[]` で、`rechecked` が `true`
  - covers: r6, r7
  - title: ソースがリポジトリの外にある gekidan は、違っていても何も言わない

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `grep -n 'build-info' README.md README.ja.md`・`grep -n 'GEKIDAN_BUILD_SOURCE' README.md README.ja.md` を実行し、`Kantoku/README.md` と `Kantoku/README.ja.md` の `build-info` を含む段落（空行で区切られたまとまり）を読む → Gekidan のどちらの README にも、`gekidan build-info` を含む行と `GEKIDAN_BUILD_SOURCE` を含む行がある。Kantoku のどちらの README の段落にも `gekidan` がある。`README.md` と `Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r8
  - title: README に、gekidan の build-info と、修正ループが gekidan も比べることが書いてある

## メモ
- 2026-12-07（2 回目）: とりまとめ役の依頼で詳細を書いた。オーナーの言葉は概要に写したもの（終わりのまとめの質問 8・9 への答え）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **比べる道具の決め方**（r6）: Kantoku は、比べる道具を決め打ちで持っている（`kantoku` 自身と、`PATH` の `daihon`・`sakka`。とりまとめ役の依頼のとおり、ほかの 3 つの作りに合わせるため、Sakka が `Kantoku/crates/kantoku-cli/src/build_info.rs` を読んで確かめた）。`gekidan` も同じく決め打ちの並びに足す形にした。比べるのはソースが修正ループのリポジトリの中にあるときだけなので、Gekidan でないプロジェクトでは、`PATH` の `gekidan` が答えても何も出ない。
- **答えない `gekidan`**（r7）: いまの作りでは、`PATH` の道具が `build-info` に答えないと `比べられない` の 1 行が出る。`gekidan` をそのまま並びに足すと、古い `gekidan` を `PATH` に置いた人の、Gekidan でないプロジェクトでも 1 行増えてしまう（代理の答えの「Gekidan でないプロジェクトでは、今までどおりの出方のままにする」に合わない）。そこで、答えないときに 1 行出すのは、ルートに `gekidan/Cargo.toml` があるときだけにした（Sakka の判断）。前からある fix-tool-fresh の s2-c2・s2-c3 は、写しに `gekidan/` が無いので、`PATH` に古い `gekidan` があっても崩れない。
- **ソースの場所**（r3）: Gekidan のリポジトリ全体ではなく、`gekidan/` のクレートのフォルダにした（Sakka の仮決め）。リポジトリ全体にすると、台本や設計メモ、サブモジュールの指す先が変わるたびに「違う」と出て、作り直しが無駄に増えるため。`gekidan` は `serde_json` のほかに Gekidan の中のファイルを実行ファイルに入れていない見込み。入れているものがあれば、その場所も範囲に入れる。
- **作り直し**: 「違う」と出たときに作り直すのは `scripts/build-gekidan.sh`。デーモンが作り直すとき（daemon-fix-rebuild）の作り直しのコマンドは、プロジェクトの設定に書く形のまま。Gekidan 自身の設定を使うなら、そこに `scripts/build-gekidan.sh` も足す（台本の行ではなく、設定の話。とりまとめ役への申し送り）。
- 作る順はオーナーの d のとおり、gekidan-ci のあと。互いに after で縛らない。after は、比べの作りを持つ tool-build-info と fix-tool-fresh（fix-tool-fresh は前の回に直したチェックの確かめ直しが済めば通る見込み）。
- Gekidan と Kantoku の 2 つのリポジトリを直す（開発役は commit も push もしないので、1 本の修正ループでよい）。Kantoku を直すので、最初の判定は「道具がいまのソースと違う」で止まる見込み（Issue #61）。
- 直す前の道具では、s1-c1・s1-c2 は `build-info` が無いので落ちる。s2-c1 は `gekidan` を比べないので落ちる。s2-c2 は (b) で `tools` が空なので落ちる。s2-c3 は直す前でも通る（壊さないことを見る）。s3-c1 は当たる行が無いので落ちる。
- 偽の道具で確かめ、本物のモデルは呼ばない。リスクフラグの条件にはどれも当たらない。先行調査は作らない。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: s1-c1 を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にした。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。s1-c1 は検証待ちに戻り、再実行用スクリプトは作り直しになる。
  - s1-c2 は gekidan をビルドせず、`scripts/tools-dir.sh` の置き場（作業中のフォルダと共有する `target`）の gekidan を読むだけなので、変えていない。いままでは同じ見張りで s1-c1 がそこに作り直したものを読んでいたが、これからは手元で作った gekidan を読む（中身は変えないので上書きの心配は無い）。手元に gekidan が無い所では落ちるので、s1-c2 も自分用の置き場でビルドしてから読む形にするかは聞きたかったこと。
- 2026-12-11（fix-tool-unknown-blocks を書いたとき。オーナーの言葉は Issue #75「道具を比べられないときは、道具がソースと違うときと同じ扱いにする。判定の最後の行は『merge しない』」）: s2-c2 の (b)（`gekidan/Cargo.toml` があって、答えない `gekidan`）の期待を、終了コードが 0 でなく JSON の `merge` が `blocked` の形に直した。(a) は変えていない。直す前の道具では (b) の終了コードが 0 なので落ち、fix-tool-unknown-blocks を入れたあとの道具で通る。直した s2-c2 は検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-07: gekidan がビルドの情報を出し、修正ループが gekidan も比べる確かめを書いた
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
- 2026-12-11: 答えない gekidan があれば merge しないと出る形に、期待を直した
