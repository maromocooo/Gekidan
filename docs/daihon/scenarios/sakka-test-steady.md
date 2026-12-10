---
id: sakka-test-steady
---

## 概要
Sakka のテストは、続けて回すとときどき 1 本だけ落ちる（Issue #73。とりまとめ役が数えて 3% ほど）。落ちるテストは毎回違い、落ち方はどれも同じで、Sakka が commit を作らず「git の名前とメールが設定されていない」と出す。製品の不具合ではなく、テストどうしの干渉と見ている。全部のテストが同じ 1 つの git の設定ファイルを使い、テストが始まるたびにそれを書き直すので、並列に走るほかのテストが書き直しの途中の空のファイルを読むと、名義が無いように見える。
Gekidan 自身の台本には Sakka のテストを回すチェックがあるので、この落ちは、Sakka を何も変えていない修正ループの判定まで「merge しない」にしてしまう（12/8 に 1 回起きた）。merge の前の手元のテストと CI でも同じ割合で落ちうる。たまにしか落ちないテストが残ると、赤が本当の壊れなのか偶然なのか分からなくなる。
オーナーの言葉（12/8 昼）「#73 と #74: お勧めのとおり、#73 を次の最初に…」「main と tag は、今回も動かしません。dev にためてください。」
この行では、Sakka のテストを、並列のまま、何度回しても同じ結果になるようにする。tag v0.2.0 のあとの直しで、版の番号は上げない。

## 要件
- r1: Sakka のテストが、全部のテストで共有するファイル（いまは git の設定ファイル `sakka-test.gitconfig`）を、テストが走っているあいだに書き直さない。テストが起動する `sakka` や `git` が読む git の設定は、いつも名義の入った完全な中身として読める。共有のファイルを書き直す同じ作りの所がほかにあれば、それも対象
- r2: 使う人の `~/.gitconfig` を拾わない作り（`GIT_CONFIG_GLOBAL` にテスト用の設定を指定し、`GIT_CONFIG_NOSYSTEM=1` を付ける）と、名義なしを試すテストが `GIT_CONFIG_GLOBAL=/dev/null` で上書きする作りは残す
- r3: 手元で、並列のまま Sakka のテストを続けて何度回しても、全部通る
- r4: テストを飛ばす・減らす・1 本ずつ走らせる・確かめる中身を弱める形で通すのではない。いまのテスト（`tests/cli.rs` の 46 個を含む全部で 86 個）がそのまま並列で走る。CI の仕事（`Sakka/.github/workflows/ci.yml`）は変えない

## ステップ

### Step 1: Sakka のテストが、並列でもたまに落ちない
- [auto] s1-c1: リポジトリのルートで、環境に `RUST_TEST_THREADS` が無い状態で `T=$(mktemp -d)` のあと、`cd Sakka && for i in $(seq 1 40); do CARGO_TARGET_DIR="$T" cargo test --offline --locked --test cli > "$T/cli-$i.txt" 2>&1; echo "cli$i=$?"; done` を実行し、続けて `CARGO_TARGET_DIR="$T" cargo test --offline --locked > "$T/all.txt" 2>&1; echo "all=$?"` を実行する → `cli1=0` から `cli40=0` までの 40 行と `all=0` が出る。41 個の出力のどれにも `FAILED` の行と「git の名前とメールが設定されていない」「git のメールが設定されていない」の文が無い。どの `$T/cli-<n>.txt` も `test result: ok.` の行の passed が 46 以上で、`$T/all.txt` は `test result: ok.` の行の passed を足すと 86 以上。どの `test result:` の行も ignored が 0
  - covers: r3, r4
  - title: Sakka のテストを並列のまま 40 回続けて回し、全部通る
- [auto] s1-c2: `Sakka/tests/cli.rs` と `Sakka/tests/readme.rs` を全部読み、テストの中でファイルを書く・消す・名前を変える所を全部洗い出す（`fs::write`・`File::create`・`fs::remove_file`・`fs::rename`・`fs::copy` などを起点に、補助の関数の中も含める）→ どの所も、書く先が「そのテストだけの一時フォルダの中」か、「全部のテストで共有するが、テストが走っているあいだに中身が空や書きかけに見えることが起こりえない形」になっている。たとえば、共有のファイルを最初の 1 回だけ書いてから使う、別の名前で書き終えてから名前を変えて置く、テストごとに別のファイルにする、のどれか、または同じ効果のある別のやり方。`sakka` と `git` を起動する補助の関数は、今も `GIT_CONFIG_GLOBAL` にテスト用の設定（名義の入ったもの）を指定して `GIT_CONFIG_NOSYSTEM=1` を付け、名義なしを試すテストは今も `GIT_CONFIG_GLOBAL` を `/dev/null` にしている。漏れた所が無い
  - covers: r1, r2
  - title: 共有のファイルをテストの最中に書き直して、ほかのテストが空の中身を読みうる所が無い
- [auto] s1-c3: リポジトリのルートで `git -C Sakka diff --quiet 8316fc6 -- .github/workflows/ci.yml; echo "ci=$?"` と `grep -rn -e '#\[ignore' -e 'test-threads' -e 'RUST_TEST_THREADS' Sakka/src Sakka/tests Sakka/Cargo.toml Sakka/.github/workflows; echo "grep=$?"` と `ls -a Sakka` を実行する → `ci=0`、grep は 1 行も出さずに `grep=1`、`ls -a Sakka` に `.cargo` が無い
  - covers: r4
  - title: CI の仕事は変えず、テストを飛ばしたり 1 本ずつ走らせたりしていない
- [auto] s1-c4: リポジトリのルートで `git -C Sakka diff ea2ac44 8316fc6 -- tests` を読み、`git -C Sakka show ea2ac44:tests/cli.rs` と `git -C Sakka show ea2ac44:tests/readme.rs` の `#[test]` の付いた関数の名前と、今の `Sakka/tests/cli.rs`・`Sakka/tests/readme.rs` のそれを比べる → ea2ac44 にあったテストの名前が全部今も残っている。差分（ea2ac44 から 8316fc6 まで）に、テストの中の `assert` の行を消す・期待を緩める（比べる値を広げる、commit ができたかの確かめを外す、落ちても通るようにする など）変更が無い
  - covers: r4
  - title: 前からあるテストは全部残り、確かめる中身は弱まっていない

## メモ
- 2026-12-08: とりまとめ役の依頼で書いた（Issue #73）。オーナーの言葉は概要に写したもの。このメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **とりまとめ役が確かめた事実**（12/8）: Sakka で `cargo test --offline --locked --test cli` を続けて回すと、v0.2.0 の commit `22b6f95` の写しで 60 回中 2 回、そのあとの作業中のフォルダで 20 回中 1 回、1 本だけ落ちた。落ちたテストは毎回違った（`brief_writes_once_and_returns_the_fixed_shape`、`write_in_empty_repo_commits_gitignore_and_tells_about_skill_dir`、`ignored_folder_gets_its_own_repo_and_tracked_subfolder_commits_to_parent`、`add_and_consult_commit_too`）。どれも Sakka が commit を作らず、名義が設定されていないと出した。原因は `tests/cli.rs` の補助の関数 `test_gitconfig()` が、`CARGO_TARGET_TMPDIR` の下の共有のファイル `sakka-test.gitconfig` を呼ばれるたびに `fs::write` で書き直すこと（テストのコードを読んだ見立て）。12/8 に `persona-keep-approved` の修正ループの台本全体の見張り直しで、Sakka のテストを回すチェック（`serde-json-pin` の s2-c1 など）が落ち、判定が「merge しない」になった。
- **新しい行にした**: gekidan-test-steady と同じ種類の直しで、形もそれに合わせた。after は sakka-auto-commit（落ちるのは commit を確かめるテストで、共有の git の設定はそのために置かれたもの）。
- **リスクフラグは立てない**（Sakka の判断）: gekidan-test-steady は直ったかの最後の確かめが GitHub Actions の run だったので `third-party-app` を立てたが、この落ちは手元の macOS で数えられていて、チェックも手元だけで確かめる。14.4 の条件のどれにも当たらない。
- **直すのはテストのコードだけ**（代理の答え）: 製品の側（`Sakka/src/`）は変えない見込み。ただし、これをチェックにはしていない。`ea2ac44` との差分で `src` が変わらないことを確かめるチェックにすると、このあとの行（#72 など）が Sakka の `src` を直したときに、台本全体の見張り直しで落ちてしまうため。`src` に変更が出たら、修正ループの締めの変えたファイルの一覧で、とりまとめ役がレビューで止める。
- **直し方は作る側に任せる**（代理の答え）: s1-c2 は直し方を言い回しで縛らず、代理の答えの 3 つの例（1 回だけ書く・別の名前で書いてから名前を変えて置く・テストごとに別のファイル）を並べ、同じ効果なら別のやり方でもよい形にした。
- **チェックの形**（代理の答えのとおり）: 直す前に落ちる見込みがはっきりあるのは、強いモデルがソースを読んで判断する s1-c2 だけ。s1-c1 は 40 回回すが、直す前でも 40 回全部通る見込みが 3 割ほどあり、それだけでは見分けきれないので s1-c2 と組にした。s1-c3・s1-c4 は直す前でも通る（逃げ道で通していないことを見る）。s1-c1 はビルドの置き場を一時フォルダにした（gekidan-test-steady の s1-c1 と同じ。最初のビルドに時間がかかるが、作業中のフォルダの置き場の古い共有ファイルや、見張りの写しとの取り合いに左右されない）。`--test cli` を 40 回回したあとに、全部（86 個）を 1 回回して、テストの数が減っていないことも見る。
- **比べる元の commit**: `ea2ac44` は、この台本を書いたときの Sakka の `dev` の先頭（とりまとめ役が確かめた事実）。s1-c3・s1-c4 はこれと比べる。このあとの行が Sakka のテストを足すのは構わないが、前からあるテストの名前を消す・assert を外す行が来たら、s1-c4 が落ちる。そのときはこの行の比べ方を Sakka が直す。
- **CI の run の結果はチェックにしない**（gekidan-test-steady と同じ理由）: run は push のあとにしか出ず、修正ループの開発役は commit も push もしないため。とりまとめ役が merge して push したあとに Sakka の CI の run を見て、run の URL を添えて報告する（人の確認として記録しない）。
- **Kantoku と Daihon のテストは調べていない**（代理の答え。聞きたかったこととして出した）: 同じ作り（共有のファイルをテストのたびに書き直す）があるかは、この行の範囲に入れていない。
- 気づいたこと（確かめていない）: Sakka のテストも、偽のエージェントのシェルスクリプトを書いてすぐ `sakka` に起動させている（`write_script`）。gekidan-test-steady で見当をつけた Linux の「Text file busy」と同じ作りかもしれないが、今回の落ち方（名義が無い）とは別で、まだ見ていないので、この行には入れていない。
- **テストの数を直した**（12/8。とりまとめ役が確かめた事実）: 最初に書いた「`tests/cli.rs` に 49 個」はとりまとめ役の数え違いで、`ea2ac44` の `tests/cli.rs` の `#[test]` は 46 個（ほかに `tests/readme.rs` が 2 個、`src/` の中が 38 個で、全部で 86 個）。修正ループの開発役が台本の側の食い違いと報告して止まった（発見 `f-20261208-sakka-test-steady-stuck-1`）。r4 の数と s1-c1 の `--test cli` の passed の下限を 46 に直した。全部で 86 個はそのまま。ほかの期待とチェックは変えていない。

- 2026-12-10 昼: s1-c3 と s1-c4 の比べる先を直した（とりまとめ役の依頼）。
  - **s1-c3**: ci-catch-failure が、3 つの道具の CI の設定に `set -o pipefail` を足した（Sakka は 3 行。ビルドやテストが落ちたら CI が赤くなるようにする、正しい直し）。そのため ea2ac44 と比べる s1-c3 が「NG: ci=1」で落ち、ci-catch-failure の判定が「merge しない」になった（とりまとめ役は、オーナーの条件に当たるとして 3 つのリポジトリに入れた: Sakka 8316fc6）。このチェックの狙いは、開発役が CI の設定をゆるめてテストを通さないこと。比べる先を、ci-catch-failure が入った Sakka の commit `8316fc6` に変えた（いまの正しい CI の設定。Sakka の `dev` の先頭であることを、Sakka が実行時ディレクトリの記録で確かめた）。意味は変えていない。テストを飛ばす・1 本ずつ走らせる印の grep と `.cargo` の確かめはそのまま。
  - **同じ形の守りはほかに無い**（Sakka が台本を探した）: CI の設定を決まった commit と比べるのは、ほかに gekidan-test-steady の s1-c3（Gekidan の `.github/workflows/gekidan.yml` と 3a3fd16）と gekidan-ci の s1-c1（`quick-start.yml` と af219e4）だけで、どちらも Gekidan のファイル。ci-catch-failure は Daihon・Kantoku・Sakka の CI だけを変え、Gekidan のワークフローには `set -o pipefail` が無い（Sakka が読んだ）ので、直さない。Daihon と Kantoku の CI の設定を commit と比べる守りは無い。
  - **s1-c4**: sakka-prompt-in-file で、オーナーが前からある Sakka のテストの書き換えを、条件つきでその行に限って認めた（偽のエージェントの起こし方と指示の読み方だけ。そこの r11）。s1-c4 は ea2ac44 から今までのテストの差分で、assert の行が消える・書き換わることを見るので、その書き換えで落ちる。assert を見る差分を、この行の直しが入ったあとの `8316fc6` までに区切った。テストの名前が全部残っていることは、今までどおり今の中身と比べる。8316fc6 よりあとのテストの書き換えは、それを認めた行の守り（sakka-prompt-in-file の s3-c2・s3-c3）が見る。
  - s1-c3・s1-c4 は定義が変わったので、検証待ちに戻り、スクリプトは作り直される。

## 変更の要約
- 2026-12-08: Sakka のテストがテストどうしの干渉でたまに落ちない直しの確かめを書いた
- 2026-12-08: 結合テストの数の数え違いを直した（49 個でなく 46 個。全部で 86 個は同じ）
- 2026-12-10: CI の設定を比べる先を、落ちを見つける直しが入ったあとの版にした
- 2026-12-10: assert を見る範囲を、テストの書き換えを認めた行の前までに区切った
