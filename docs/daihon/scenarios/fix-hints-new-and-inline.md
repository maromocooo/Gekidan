---
id: fix-hints-new-and-inline
---

## 概要
修正ループの締めには、読む人への手がかりとして 2 つの一覧が出る（fix-review-hints）。修正ループを始めた時点で通っていたチェックの一覧と、開発役が変えた前からある文書とテストの一覧。どちらにも、見たいものが埋もれる・漏れる形が見つかった。
1 つめ（GitHub の Issue #46）: Sakka がチェックを足したり文を変えたりしたあと、とりまとめ役が直す前の道具で最初の見張りを回すと、直す前から通ってしまうチェックに「通った」が付き、締めでは前からあるチェックと並んで出る。直す前から通る新しいチェックは、直しの前後を見分けていないおそれがあり、いちばん見たいものなのに埋もれる（12/5 の copy-build-no-stale の最初の版で、実際に見逃しかけた）。オーナーの言葉は「今回足した・変えたチェックに印を付ける。前からあるチェックと混ざると、見たいものが埋もれるためです」。
2 つめ（Issue #47）: 文書とテストの一覧は、ファイルの名前と場所だけで見分けているので、ソースのファイルの中に書いた単体テストの期待値の書き換えを拾えない。12/5 の Issue #27 の回では、開発役が公開している決まりを変え、同じソースのファイルの中のテストの期待値も書き換えたが、判定は「merge してよい」で、一覧には README しか出なかった。差分の中身を読んで、ソースの中のテストの行を消した・変えたファイルも載せる。見分け方は見当で、そのことを一覧の説明で言う。
どちらも、判定は変えない。

## 要件
- r1: 締めの「修正ループを始めた時点で通っていたチェック」の一覧の中で、今回足した・変えたチェックに、ほかと見分けられる印（たとえば id のうしろに「（今回足した・変えた）」。`今回` の語を含む）が付く
- r2: 「今回足した・変えた」チェックは、修正ループを始めた時点の記録で、そのチェックのいまの定義のハッシュでの最初の記録（`result` と `history` のうち、いまの定義のハッシュの一番古いもの）の日時が、最後に merge した時点の控え（`.kantoku/merged-baseline.json` の `at`）より新しいもの。控えは、この修正ループが書き換える前の値を使う。控えが無い・読めないときは、印を付けない
- r3: 印の付いたチェックが 1 つ以上あるときは、判定の行と次の一手の行より前に、直す前から通っているので直しの前後を見分けているか確かめる、という旨の 1 文（`直す前から通っている` の語を含む）が出る。無ければ出ない
- r4: `--json` の出力に `passed_before_new`（印の付いたチェックの `<シナリオ>/<チェック>` の配列。無ければ空の配列）が足される。`passed_before` は今までどおり（印の付いたものも含む）
- r5: 締めの「開発役が変えた前からある文書とテスト」の一覧に、名前と場所ではテストでも文書でもない前からあったファイルのうち、ソースの中のテストの行を消した・変えたものが、「ソースの中のテスト」と分かる形で、足した行数と消した行数（`+<数> -<数>`）つきで出る。一覧に載せる範囲（commit していない変更、サブモジュールの中は親からの場所、足したファイル・台本ディレクトリ・`.kantoku/` は載せない）は今までの一覧と同じ
- r6: ソースの中のテストの行は見当で決める。Rust では、元のファイルで `#[cfg(test)]` の付いた `mod` の中の行か、`#[test]` の付いた関数の中の行。どの言語でも、`assert` を含む行。消えた行（変えた行は、消えた行と足した行の組とみなす）のどれかがこれに当たるファイルだけを載せる。足しただけ（消えた行が無い、または消えた行がどれも当たらない）のファイルは載せない
- r7: 一覧の説明の文は、名前と場所で見分けたものと、ソースの中のテストの行を消した・変えたもの（見当）を載せることを言う（`見当` の語を含む）。「ソースの中に書いた単体テストなどは拾わない」とは言わない
- r8: `--json` の `changed_existing` に、ソースの中のテストのファイルが `kind` を `source_test` にして、`path`・`added`・`removed` つきで入る。今までの `doc`・`test` の要素は変わらない
- r9: 判定は変わらない。出力の最後の行は今までどおり判定の行で、判定の直前は今までどおり次の一手の行（出るとき）
- r10: Kantoku の README（英語と日本語）の締めの一覧の説明に、今回足した・変えたチェックの印と `passed_before_new`、ソースの中のテスト（`#[cfg(test)]`・`#[test]`・`assert` を見る見当）と `source_test` が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 今回足した・変えたチェックに印が付く
- [auto] s1-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && cd "$W" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`.kantoku/merged-baseline.json` に `{"at":"2026-12-01T00:00:00+09:00","failed":{}}` を書き（commit のあとに書くので git には入らない）、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "$D/out.txt"` を実行し、同じ準備を別の写しに作り直して、同じ修正ループを `--json > "$D/out.json"` を付けて実行する（見本の `session-handoff/s1-c2` は、いまの定義での最初の記録が 2026-12-02 の「通った」で、控えの日時より新しい） → どちらも終了コード 0。標準出力の最後の空でない行が `判定: merge してよい` で始まる。それより前に、`通っていた` と `session-handoff/s1-c2` と `今回` をどれも含む行と、`直す前から通っている` を含む行がある。JSON に `jq -c '{passed_before, passed_before_new}'` を当てると `{"passed_before":["session-handoff/s1-c2"],"passed_before_new":["session-handoff/s1-c2"]}`
  - covers: r1, r2, r3, r4, r9
  - title: 最後に merge したあとに付いた「通った」のチェックに、今回足した・変えたの印が付く
- [auto] s1-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s1-c1 と同じ準備を 2 つの別の `D=$(mktemp -d)` に作る。1 つ目は `.kantoku/merged-baseline.json` の `at` を `2026-12-03T00:00:00+09:00`（`s1-c2` の記録より新しい）にし、2 つ目は `.kantoku/merged-baseline.json` を書かない。それぞれで s1-c1 と同じ修正ループを `--json` なしと `--json` 付きで（同じ準備の別の写しで）実行する → どれも終了コード 0 で、標準出力の最後の空でない行が `判定: merge してよい` で始まる。どちらの標準出力でも、`通っていた` を含む行に `session-handoff/s1-c2` があって `今回` が無く、`直す前から通っている` を含む行が無い。どちらの JSON でも `{passed_before, passed_before_new}` が `{"passed_before":["session-handoff/s1-c2"],"passed_before_new":[]}`
  - covers: r2, r4
  - title: 最後に merge する前から通っていたチェックと、控えが無いときは、印が付かない

### Step 2: ソースの中のテストの書き換えが出る
- [auto] s2-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && cd "$W"` のあと、写しに前からあるファイルとして次の 4 つを作ってから `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` を実行する。`src/lib.rs`（`pub fn two() -> i32 { 2 }` と、`#[cfg(test)]` の付いた `mod tests` の中に `#[test]` の付いた関数があり、その中に `assert_eq!(super::two(), 2);` の行）、`src/more.rs`（`pub fn three() -> i32 { 3 }` の 1 行）、`src/plain.rs`（`pub fn one() -> i32 { 1 }` と、`src/lib.rs` と同じ形のテストの `mod` で `assert_eq!(super::one(), 1);`）、`src/util.py`（`def add(a, b):`・`    return a + b`・`assert add(1, 2) == 3` の 3 行）。続けて偽の開発役 `$D/worker.sh`（`src/lib.rs` の `assert_eq!(super::two(), 2);` を `assert_eq!(super::two(), 3);` に変え、`src/more.rs` の末尾に `#[cfg(test)]` の付いた新しいテストの `mod`（`assert_eq!(super::three(), 3);` を含む）を足し、`src/plain.rs` の `pub fn one() -> i32 { 1 }` を `pub fn one() -> i32 { 2 }` に変え、`src/util.py` の `assert add(1, 2) == 3` を `assert add(1, 2) == 4` に変え、`fixed.txt` を作る）を置いて、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $D/worker.sh" > "$D/out.txt"` を実行する → 終了コード 0 で、標準出力の最後の空でない行が `判定: merge してよい` で始まる。それより前に、`src/lib.rs` と `+1` と `-1` を含む行と、`src/util.py` と `+1` と `-1` を含む行が 1 行ずつある。標準出力のどの行にも `src/more.rs` と `src/plain.rs` が無い。一覧の説明の行（`文書とテスト` を含む行）に `見当` があり、`拾わない` が無い
  - covers: r5, r6, r7, r9
  - title: ソースの中のテストの期待値の書き換えは出て、テストを足しただけ・テストの外だけの変更は出ない
- [auto] s2-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c1 と同じ準備を別の `D=$(mktemp -d)` に作り（s2-c1 の偽の開発役をそのまま使う）、s2-c1 と同じ修正ループを `--json > "$D/out.json"` を付けて実行してから、`jq -c '[.changed_existing[] | {path, kind, added, removed}] | sort_by(.path)' "$D/out.json"` を実行する → `kantoku fix` の終了コードが 0 で、`jq` の出力が `[{"path":"src/lib.rs","kind":"source_test","added":1,"removed":1},{"path":"src/util.py","kind":"source_test","added":1,"removed":1}]`
  - covers: r8
  - title: JSON にも、ソースの中のテストを変えたファイルが source_test として出る

### Step 3: README に書く
- [auto] s3-c1: リポジトリのルートで `grep -n 'passed_before_new' Kantoku/README.ja.md Kantoku/README.md` と `grep -n 'source_test' Kantoku/README.ja.md Kantoku/README.md` を実行する → 4 つの組のどれにも 1 行以上出る。`README.ja.md` の `source_test` の行のどれかに `#[cfg(test)]` と `assert` と `見当` があり、`README.md` の `source_test` の行のどれかに `#[cfg(test)]` と `assert` と `heuristic` があって、`README.md` の出た行にひらがなとカタカナが無い
  - covers: r10
  - title: README に、今回の印とソースの中のテストの見分け方が書いてある

## メモ
- 2026-12-05（23 時）: とりまとめ役の依頼で書いた。オーナーの言葉（12/5 夕方）「「着手前から通っていたチェック」の一覧で、今回足した・変えたチェックに印を付ける。前からあるチェックと混ざると、見たいものが埋もれるためです。」「ソースの中に書いた単体テストの期待値の書き換えを拾う方法を考える（#27 で実際に起きた形）。」と、今回の指示の 3 番目。P1 はオーナーの名指しのため。`after` は通っている fix-review-hints だけ。
- #46 と #47 を 1 本にまとめた（とりまとめ役のお勧めどおり。どちらも締めの一覧で、同じ修正ループで直せる）。
- 「今回」の決め方（r2）は、とりまとめ役のお勧め（git に頼らず記録から決める。最後に merge した時点の控えより新しい、いまの定義での最初の記録）を元にした。ただし Sakka が 1 か所変えた: 修正ループは、作業中のフォルダに commit していない変更が無いと、始めるときに控えを「いま」に書き換える（`capture_for_fix`）。とりまとめ役の流れでは Sakka の台本は修正ループの前に commit されているので、書き換えたあとの控えと比べると、今回足したチェックはいつも控えより古くなり、印が付かない。そこで、書き換える前の控え（前に控えた「最後に merge した時点」）と比べる、とした。前の修正ループで同じシナリオを直して merge したあとにまた回すと、前の回で付いた「通った」にも印が付くことがある。それは見張る側に手がかりが 1 つ増えるだけなので、よしとした。
- 控えが無いときは印を付けない（とりまとめ役のお勧めどおり）。台本を新しく書いたばかりのプロジェクトで、全部に印が付くのを避けるため。
- 「今回足した・変えた」を git の履歴（台本の差分）で決める形は、とりまとめ役の事実のとおり、修正ループの前に commit された台本を「最後の commit からの差分」では拾えないので選ばなかった。
- s1-c1・s1-c2 は、控えのファイルを手で書いて日時を決める（`.kantoku/` は git に入らないので、commit のあとに書く）。見本の `session-handoff/s1-c2` の記録は 2026-12-02T01:20 の 1 件だけ（`history` なし。Sakka が確かめた）なので、12/1 の控えなら印が付き、12/3 の控えなら付かない。
- `passed_before` の形は変えない（fix-review-hints の s1-c3 が `{passed_before, unchecked_before}` を丸ごと比べている）。`passed_before_new` を足すだけ。
- ソースの中のテストの見分け方（r6）は、とりまとめ役のお勧めどおり、Rust と、どの言語でも `assert` を含む行まで。ほかの言語のテストの書き方（`def test_…`・`it(…)` など）までは広げない（見当が外れたときの説明が難しくなるため）。足しただけのファイルは載せない（テストを足すのはふつうのこと）。
- r5 の「名前と場所ではテストでも文書でもない」ファイルに限るのは、テストのファイル（`tests/` の下など）は今までどおり `test` として載り、二重に出さないため。
- fix-review-hints の既存のチェックへの影響: s2-c1・s2-c3 の `src/app.sh` は `echo one` を `echo two` に変えるだけで、`assert` も Rust のテストも無いので、今までどおり一覧に出ない。チェックの文は変えていない。
- fix-review-hints の要件 r6 と r12 の文（「ソースの中に書いた単体テストは拾わない」）は、このシナリオと食い違うので、要件の文だけを直した（チェックの文は変えていない。要件は定義のハッシュに入らないので、検証待ちには戻らない）。fix-review-hints の s4-c1 が見る README の語（`差分の中身`・`着手前`・`contents of the diff`）は、README を直しても残す見込み。
- 一覧の説明の文（いまの実物「名前と場所で見分けたもの。ソースの中に書いた単体テストなどは拾わない」）を読んでいるチェックは、Gekidan の台本には無い（Sakka が再実行用スクリプトを探して確かめた）。
- 直す前の道具では、s1-c1 は `今回` の印と `passed_before_new` が無いので、s1-c2 は `passed_before_new` が無いので落ちる。s2-c1 は `src/lib.rs` が一覧に出ないので、s2-c2 は `source_test` の要素が無いので落ちる。s3-c1 は README に `passed_before_new` が無いので落ちる。
- リスクフラグの条件にはどれも当たらない。先行調査は作らない。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s1-c1・s1-c2・s2-c1・s2-c2 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、`session-handoff` を強いモデルなしで回す修正ループは、この検証待ちのせいで「merge しない」になり、期待が成り立たなくなるため。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-05: 今回足した・変えたチェックの印と、ソースの中のテストの書き換えが一覧に出る確かめを書いた
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
