---
id: fix-tool-fresh
---

## 概要
修正ループの判定は、道具（Kantoku・Daihon・Sakka）の実行ファイルで台本全体を見張り直して決まる。実行ファイルがソースより古いまま見張り直すと、直したはずのものを確かめていない判定になる。いまは、とりまとめ役がファイルの時刻で古いかを見ているが、merge やブランチの切り替え、stash で中身は同じまま時刻だけが変わり、そのたびに作り直しと判定の出し直しが要った（2026-12-05 に 2 回。GitHub の Issue #52）。
オーナーの決めた方向は、時刻ではなく中身で比べること。実行ファイルに、作ったときの commit とソースのハッシュを持たせ、判定の前にいまのソースと比べる。このシナリオは Kantoku の分で、Kantoku が自分のビルドの情報を持って出すことと、修正ループが判定の前に道具を比べることを扱う。Daihon と Sakka が同じ形で答える分は tool-build-info で扱う。
比べるのは、道具のソースが修正ループのリポジトリの中にあるとき（その道具自身を作っているとき）だけ。ふつうのプロジェクトで道具を使っているだけのときは、今までどおり何も言わない。違っていたら、自分で作り直さずに「merge しない」で止め、作り直してから出し直すよう言う。

## 要件
- r1: `kantoku build-info` は、実行ファイルを作ったときの commit（git が無ければ分からないと出す）、作ったときのソースの場所、作ったときのソースのハッシュ、いまのソースのハッシュ、いまのソースと同じか（同じ／違う／比べられない）を出す。`--json` では、キーがちょうど `name`・`version`・`commit`・`source`・`source_hash`・`source_hash_now`・`source_check` の 1 つのオブジェクトを出す。`name` は `kantoku`、`commit` は 40 桁の 16 進数か `null`、`source` はソースの場所（絶対の場所）、`source_hash` は `sha256:` と 64 桁の 16 進数、`source_hash_now` は同じ形か `null`、`source_check` は `same`・`different`・`unknown` のどれか。終了コードは 0
- r2: `kantoku --version` の出力は今までどおり `kantoku <版>` の 1 行で、版は `build-info` の `version` と同じ
- r3: ソースのハッシュは、ソースの場所の中のファイルのうち、`.git` と `target/` と git が無視するものを除いた全部（`.rs` 以外の、実行ファイルに入るファイルを含む）の、場所（ソースの場所からの相対の場所）と中身から作る。ファイルの時刻と権限は入らない。git の管理下にないソースの場所では、`.git` と `target/` を除いた全部から作る。実行ファイルを作るときと、いまのソースと比べるときで、同じ決まりを使う
- r4: 作り直すたびに、そのときのソースのハッシュが実行ファイルに入る（`.rs` 以外のファイルだけが変わったときも）
- r5: 環境変数 `KANTOKU_BUILD_SOURCE` に場所を渡すと、そこをいまのソースとして比べ、`source` にもその場所が出る。その場所が無いときは `source_check` が `unknown`、`source_hash_now` が `null` で、終了コードは 0
- r6: 修正ループは、判定のための台本全体の見張り直しの前に、自分（いま動いている `kantoku`）のビルドの情報と、`PATH` にある `daihon`・`sakka` に `build-info --json` で聞いた答えを見る。比べるのは、道具の `source` が修正ループのリポジトリのルートの中にあるときだけ（場所は実体の場所にしてから比べる）。ルートの外にある道具と、`PATH` に無い道具は、何も出さず判定にも数えない
- r7: 比べた道具が 1 つでも `different` なら、台本全体の見張り直しを走らせず、どの道具がいまのソースと違うかを 1 行で出し、判定を「merge しない」にする。判定の行に違う道具の名前が入り、判定の直前の次の一手の行は、作り直してから `kantoku fix --scenario <id> --yes` を打つこと。道具を自分で作り直さない
- r8: 比べた道具がどれも `same` なら、判定の行と次の一手の行より前に、道具がいまのソースと同じことが、道具の名前と commit の頭 7 桁つきで 1 行に出る。判定は変わらない
- r9: `PATH` にあるのに `build-info --json` に答えない（口を持たない古い版など）道具と、ルートの中にソースがあって `source_check` が `unknown` の道具は、比べられないことが道具の名前つきで 1 行に出る。判定は、違うとき（r7）と同じく「merge しない」になる（2026-12-11 に fix-tool-unknown-blocks で変えた。前は「判定は変わらない」）
- r10: `--json` の出力に `tools` が並ぶ。r6 で比べた道具と r9 の道具ごとに `name`・`commit`・`source`・`source_check`（答えない道具は `commit` と `source` が `null`、`source_check` が `unknown`）。当たる道具が無ければ空の配列。判定のための見張り直しを走らせなかったときは、今までどおり `rechecked` が `false`
- r11: ファイルの時刻は見ない。中身が同じなら、merge・ブランチの切り替え・stash で時刻だけが変わっても `same` になる
- r12: Kantoku の README（英語と日本語）に、`build-info` と `KANTOKU_BUILD_SOURCE` と、修正ループが判定の前に道具をいまのソースと比べること（ソースがリポジトリのルートの中にある道具だけ）が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: kantoku が自分のビルドの情報を出す
- [auto] s1-c1: リポジトリのルートで `kantoku --version`、`kantoku build-info --json`、`kantoku build-info` を実行する → `--version` の出力は `kantoku ` で始まる 1 行だけ。`build-info --json` は終了コード 0 で、出力に `jq -c 'keys'` を当てると `["commit","name","source","source_check","source_hash","source_hash_now","version"]`。`name` が `kantoku`、`version` が `--version` の版と同じ、`commit` が 40 桁の 16 進数か `null`、`source_hash` が `sha256:` と 64 桁の 16 進数、`source` が `Cargo.toml` のあるフォルダ、`source_check` が `same`。`build-info`（`--json` なし）は終了コード 0 で、出力に `source_hash` と同じ文字の並びと `同じ` がある
  - covers: r1, r2
  - title: kantoku が、作ったときの commit とソースのハッシュと、いまのソースと同じことを出す
- [auto] s1-c2: リポジトリのルートで `S=$(kantoku build-info --json | jq -r .source); D=$(mktemp -d)` のあと、`$S` の中の git が無視していないファイル（`git -C "$S" ls-files -co --exclude-standard` の出るもの）だけを `$D/src` に写し（写した先のファイルの時刻は写した時刻になる）、`KANTOKU_BUILD_SOURCE="$D/src" kantoku build-info --json` を実行する。続けて `$D/src` の中の全部のファイルの時刻を 1 日先にして（`touch`）同じものを実行し、続けて `$D/src` の中の `.rs` のファイルを 1 つ選んで末尾に `// changed` の 1 行を足して同じものを実行し、続けてその 1 行を消して同じものを実行する → 4 回とも終了コード 0 で、`source` は `$D/src`（実体の場所で同じ）。`source_check` は順に `same`・`same`・`different`・`same`。1 回目と 2 回目の `source_hash_now` は `source_hash` と同じで、3 回目は違う
  - covers: r3, r4, r5, r11
  - title: ソースを写して時刻だけ変えても同じで、中身を 1 行変えると違うと出る
- [auto] s1-c3: リポジトリのルートで `D=$(mktemp -d)` のあと、`KANTOKU_BUILD_SOURCE="$D/none" kantoku build-info --json` と `KANTOKU_BUILD_SOURCE="$D/none" kantoku build-info` を実行する → どちらも終了コード 0。JSON の `source_check` が `unknown` で `source_hash_now` が `null`。`--json` なしの出力に `比べられない` がある
  - covers: r5
  - title: 比べるソースが無いときは、比べられないと出て落ちない

### Step 2: 修正ループが判定の前に道具を比べる
- [auto] s2-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && mkdir -p "$W/tools/daihon-src" && echo x > "$W/tools/daihon-src/lib.rs" && cd "$W" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`$D/bin` に偽の `daihon` と偽の `sakka`（どちらもシェルスクリプト）を置く。偽の `daihon` は引数が `build-info --json` なら `{"name":"daihon","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"<$W/tools/daihon-src の実体の場所>","source_hash":"sha256:<a を 64 個>","source_hash_now":"sha256:<b を 64 個>","source_check":"different"}` を出して終了コード 0、ほかの引数では終了コード 2。偽の `sakka` は同じ形で `name` が `sakka`、`source` が `$D/outside`（ルートの外）、`source_check` が `different`。そのフォルダで `SAMPLE_CLI_FULL=1 PATH="$D/bin:$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "$D/out.txt"` を実行し、同じ準備を別の写しに作り直して、同じ修正ループを `--json > "$D/out.json"` を付けて実行する → どちらの終了コードも 0 でない。標準出力の最後の空でない行は `判定: merge しない` で始まって `daihon` を含み、その直前の空でない行に `kantoku fix --scenario session-handoff --yes` がある。それより前に `daihon` と `違う` をどちらも含む行があり、`sakka` と `違う` をどちらも含む行は無い。JSON の `merge` が `blocked`、`rechecked` が `false`、`[.tools[] | select(.name=="daihon") | .source_check]` が `["different"]` で、`tools` に `name` が `sakka` の要素が無い
  - covers: r6, r7, r10
  - title: リポジトリの中にソースがある道具が違えば、見張り直さずに merge しないと出る
- [auto] s2-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c1 と同じ準備を別の `D=$(mktemp -d)` に作り、偽の `daihon` の答えだけを `"source_check":"same"` に変え、偽の `sakka` はどの引数でも何も出さずに終了コード 2 で終わるものにして、s2-c1 と同じ修正ループを `--json` なしと `--json` 付きで（別の写しで）実行する → どちらの終了コードも 0 でない。標準出力の最後の空でない行は `判定: merge しない` で始まって `sakka` を含み、その直前の空でない行に `kantoku fix --scenario session-handoff --yes` がある。それより前に `daihon` と `同じ` と `abcdef0` をどれも含む行と、`sakka` と `比べられない` をどちらも含む行がある。JSON の `merge` が `blocked`、`rechecked` が `false` で、`[.tools[] | {name, source_check}] | sort_by(.name)` が `[{"name":"daihon","source_check":"same"},{"name":"sakka","source_check":"unknown"}]`
  - covers: r8, r9, r10
  - title: 同じなら commit つきで 1 行出て、答えない古い道具は比べられないと出て、merge しない
- [auto] s2-c3: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c1 と同じ準備を別の `D=$(mktemp -d)` に作り、偽の `daihon` の `source` も `$D/outside`（ルートの外）にして（`source_check` は 2 つとも `different` のまま）、s2-c1 と同じ修正ループを `--json` なしと `--json` 付きで（別の写しで）実行する → どちらも終了コード 0。標準出力の最後の空でない行が `判定: merge してよい` で始まり、`違う` と、`daihon` か `sakka` をどちらも含む行は無い。JSON の `tools` が `[]` で、`rechecked` が `true`
  - covers: r6, r10
  - title: ソースがリポジトリの外にある道具は、違っていても何も言わない
- [auto] s2-c4: リポジトリのルートで、s2-c1 と同じ準備を別の `D=$(mktemp -d)` に作り、`$W/tools/kantoku-src` に 1 行のファイル `lib.rs` を足して commit し、偽の `daihon` と偽の `sakka` はどちらも `source` を `$D/outside` にして、`KANTOKU_BUILD_SOURCE="$W/tools/kantoku-src"` を付けて s2-c1 と同じ修正ループを `--json` なしと `--json` 付きで（別の写しで。`KANTOKU_BUILD_SOURCE` はそれぞれの写しの中を指す）実行する → どちらの終了コードも 0 でない。標準出力の最後の空でない行は `判定: merge しない` で始まって `kantoku` を含み、その直前の空でない行に `kantoku fix --scenario session-handoff --yes` がある。JSON の `merge` が `blocked`、`rechecked` が `false`、`[.tools[] | select(.name=="kantoku") | .source_check]` が `["different"]`
  - covers: r6, r7
  - title: 動いている kantoku 自身がリポジトリの中のソースと違っても、merge しないと出る

### Step 3: README に書く
- [auto] s3-c1: リポジトリのルートで `grep -n 'build-info' Kantoku/README.ja.md Kantoku/README.md` と `grep -n 'KANTOKU_BUILD_SOURCE' Kantoku/README.ja.md Kantoku/README.md` を実行する → 4 つのファイルと語の組のどれにも 1 行以上出る。`README.ja.md` の `build-info` の行のどれかに `判定` と `ソース` があり、`README.md` の `build-info` の行のどれかに `verdict` と `source` があって、`README.md` の出た行にひらがなとカタカナが無い
  - covers: r12
  - title: README に、build-info と、判定の前に道具をいまのソースと比べることが書いてある

## メモ
- 2026-12-05（23 時）: とりまとめ役の依頼で書いた。オーナーの言葉（12/5 22 時）「実行ファイルが古いかどうかを、時刻ではなく中身で比べる。実行ファイルに、作ったときの commit とソースのハッシュを持たせ、判定の前に今のソースと比べる。merge や stash で時刻だけが変わる今の形だと、作り直しが毎回要るためです。」と、今回の指示の 2 番目。P1 はオーナーの名指しのため。`after` は通っている recheck-before-merge だけ。
- #52 を 2 本に分けた（とりまとめ役のお勧めどおり）。Kantoku の分（このシナリオ）と、Daihon と Sakka の分（tool-build-info）。1 本だと 3 つのリポジトリを 1 回の修正ループで直すことになるため。2 本は `after` でつながず、どちらも単独で見張れる（このシナリオは偽の `daihon`・`sakka` で、tool-build-info は本物の 2 つで確かめる）。答えの形は 2 本の r1 にそれぞれ書いた（同じ形）。
- 共通の関数を `daihon-core` に置く形は、とりまとめ役の事実（Kantoku と Sakka は `daihon-core` を GitHub の決まった commit から取るので、1 回の修正ループでは使えない）のとおり求めない。同じ決まり（r3）を 3 つの道具に書くことになる。
- 口の名前と形（`build-info`、`--json` のキー 7 つ、`source_check` の 3 つの値、`tools` の要素の形、環境変数 `KANTOKU_BUILD_SOURCE`）は Sakka の仮決め。`--version` の 1 行は変えない（r2。読んでいる人や道具があるかもしれないため）。
- ハッシュの範囲（r3）は、とりまとめ役のお勧めの「迷ったら広めに」に従って、リポジトリ（ソースの場所）の中の、git が無視していないファイル全部にした。README などを変えても「違う」になり作り直しが 1 回増えるが、害は小さい。入れ忘れ（`.rs` 以外で実行ファイルに入るもの）は古いのに「同じ」と出るので害が大きい。git が無視するもの（`target/` や依存の置き場など）を除くのは、ハッシュを作る時間を抑えるため。
- 作る側への注意（要件にしていない）:
  - ビルドのたびにハッシュを作り直すには、`build.rs` がソースの変更で走り直す必要がある（`cargo:rerun-if-changed` の付け方）。走り直さないと、作り直したのに古いハッシュが入り、ずっと「違う」と出る。s1-c2 の 1 回目（写した直後に `same`）は、いまの実行ファイルがいまのソースから作られていることに頼るので、走り直さない作りだと落ちる。
  - git が無い所（配った tarball など）でもビルドは落とさない。commit は `null` にする。CI と Quick start は checkout したソースからビルドするので、今までどおり。
  - `source` は作ったときのソースの場所。worktree で作ったなら、その worktree の場所になる。
  - 場所を比べるとき（r6）は実体の場所にする（macOS の `mktemp -d` は `/var/...` で、実体は `/private/var/...`）。
- 自分自身（いま動いている `kantoku`）を比べるので、開発役が Kantoku のソースを変えた修正ループでは、動いている `kantoku` は必ず古く、判定は「merge しない」（作り直してから出し直す）になる。いまのとりまとめ役の流れ（作り直して判定を出し直す）と同じ。出し直しの `kantoku fix --scenario <id> --yes` は、担当のシナリオに落ちが無ければ開発役を呼ばずに台本全体の見張り直しと判定だけを行う（今の決まり）ので、開発役の作業はやり直さない。`PATH` の `kantoku` は聞かない（Gekidan では同じ実行ファイル。違う道具を見る口を増やすのは今回しない）。
- 違っていたときに見張り直しを省く（r7）のは、とりまとめ役のお勧めどおり（古い道具で見張り直しても判定の根拠にならない）。自動では作り直さない（作り方はプロジェクトごとに違い、勝手にビルドするより元に戻しやすい）。
- 答えない道具を「比べられない」と出す（r9）ので、tool-build-info が通るまでは、Gekidan の中で打つ `kantoku fix` の締めに「比べられない: daihon」「比べられない: sakka」の行が出る。判定の行と次の一手の行より前に置くので、ほかのシナリオのチェック（最後の行が判定、その直前が次の一手、を見るもの）は変わらない見込み。
- s2-c1〜s2-c4 の「merge してよい」までの回し方は fix-review-hints の s1-c1 と同じ。偽の `daihon`・`sakka` を `PATH` の先頭に置く。見本の再実行用スクリプトは `daihon`・`sakka` を打たないので、偽物に差し替えても見張りは変わらない（Kantoku 自身は `daihon` を起動しない。とりまとめ役の事実）。s2-c4 は `KANTOKU_BUILD_SOURCE` で自分の比べる先をルートの中の小さなフォルダにして、自分自身の比べ方を見る（ハッシュは必ず違う）。
- ほかのシナリオの既存のチェック（一時フォルダで `kantoku fix` を打つもの）と CI では、道具のソースが `--root` の外にあるので、何も出ず判定も変わらない（r6。s2-c3 がこの形を見る）。
- 直す前の道具では、s1-c1〜s1-c3 は `build-info` が無いので落ちる。s2-c1・s2-c4 は「merge してよい」になるので落ち、s2-c2・s2-c3 は JSON に `tools` が無いので落ちる。s3-c1 は README に `build-info` が無いので落ちる。
- `CLAUDE.md` の決まり（判定の前にビルドし直す）を変えるかは、オーナーが決めることなので台本には書かない（聞きたかったこと）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の直し。git と cargo は手元の道具で `third-party-app` に数えない）。先行調査は作らない。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s2-c2・s2-c3 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、`session-handoff` を強いモデルなしで回す修正ループは、この検証待ちのせいで「merge しない」になり、期待が成り立たなくなるため。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。書き直したチェックは検証待ちに戻る。

- 2026-12-11（fix-tool-unknown-blocks を書いたとき。とりまとめ役の依頼、オーナーの言葉は Issue #75「道具を比べられないときは、道具がソースと違うときと同じ扱いにする。判定の最後の行は『merge しない』」）: r9 の「判定は変わらない」を「merge しない」に直し、s2-c2 の期待を、答えない `sakka` があるときに「merge しない」（見張り直さない、直前に次の一手）を見る形に直した。直す前の道具では落ち、fix-tool-unknown-blocks を入れたあとの道具で通る。直した s2-c2 は検証待ちに戻り、再実行用スクリプトは作り直しになる。準備 H は残した（害は無い）。

## 変更の要約
- 2026-12-05: kantoku のビルドの情報と、判定の前に道具をいまのソースと比べる確かめを書いた
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
- 2026-12-11: 答えない古い道具があるときは merge しないと出る形に、期待を直した
