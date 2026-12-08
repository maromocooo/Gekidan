---
id: linux-leftover-check
---

## 概要
強いモデルが初めて書いた再実行用スクリプトは、置く前に一度走らせ、スクリプト本体が終わったあとも裏にプロセスが残っていたら置かない。Kantoku のテストを Linux の CI で初めて回したところ、裏に何も残さないスクリプトまで「残った」と見なされ、初めての確かめが置かれずにエラーになった（macOS では起きない）。Linux では、強いモデルによる初めての確かめが全部エラーになる、製品の不具合の見込み。
この行では、残っているかの見分けを macOS でも Linux でも同じに働くようにし、あわせて Kantoku の CI のテストが、落ちたテストがあっても最後まで走って、Linux で落ちるものを 1 回の run で全部見せるようにする。
手元は macOS だけで、Linux の動きは手元で再現できない。この行のチェックは push の前に作業中のフォルダで確かめられる分で、push したあとの CI の run が通ったかは linux-ci-pass が見る。

## 要件
- r1: 裏にプロセスを残していないスクリプトを「残した」と言わない。見分けの答えが、外のコマンド `kill` の答え方に左右されない（いつも成功を返す `kill` が先に見つかる環境でも、残していないスクリプトは「残していない」と出る）
- r2: 裏にプロセスを残したスクリプトは、今までどおり「残した」と言い、残ったものを止める
- r3: 残っているかの見分けに、OS ごとに引数の読み方が違う外のコマンドを起こさない（OS の口を直接呼ぶ、など。作り方は縛らないが、外のコマンド `kill` を起こして確かめる形は残さない）
- r4: Kantoku の CI のテストの job は、落ちたテストがあっても残りのテストのファイルを最後まで走らせ、落ちたものを全部見せる。落ちたら job が落ちるのは変えない。3 つのクレートのテストを走らせるのも変えない
- r5: Linux の CI で落ちた 2 本のテストは、手元（macOS）でも今までどおり通る

## ステップ

### Step 1: 残していないスクリプトを「残した」と言わない
- [auto] s1-c1: 一時フォルダに、引数によらず何もせずに終了コード 0 で終わる `kill` という名の実行ファイルを置き、そのフォルダを `PATH` の先頭に足して、`Kantoku/` の中で `cargo test -p kantoku-core --lib no_leftovers_when_the_background_child_was_waited_for` を打つ → 終了コード 0 で、出力に `no_leftovers_when_the_background_child_was_waited_for ... ok` の行と `test result: ok. 1 passed` があり、`FAILED` の行が無い
  - covers: r1
  - title: いつも成功を返す kill があっても、残していないスクリプトは「残していない」と出る
- [auto] s1-c2: `Kantoku/crates/kantoku-core/src/process.rs` の、`#[cfg(test)]` の行より前の部分を読む → `"-0"` という文字列が無い。`let leftovers` の行で、裏にプロセスが残っているかを見るために呼んでいる関数の本体に、`Command::new` が無い
  - covers: r3
  - title: 残っているかの見分けで、外のコマンド kill を起こしていない

### Step 2: 残したスクリプトは今までどおり見分けられる
- [auto] s2-c1: `Kantoku/` の中で `cargo test -p kantoku-core --lib process::tests` を打つ（`PATH` は変えない）→ 終了コード 0 で、出力に `kill_leftovers_ends_the_run_when_the_program_exits ... ok` と `no_leftovers_when_the_background_child_was_waited_for ... ok` の行があり、`FAILED` の行が無い
  - covers: r2
  - title: 残したスクリプトは「残した」と出て、残ったものが止まる
- [auto] s2-c2: `Kantoku/` の中で、`cargo test -p kantoku-cli --test agent_runs_cli` に `fix_checks_the_pending_checks_of_the_named_scenario_first_and_judges_without_the_developer` と `fix_goes_into_the_loop_when_a_pending_check_of_the_named_scenario_fails` を 1 本ずつ名指しして打つ → どちらも終了コード 0 で、名指ししたテストの `... ok` の行があり、`FAILED` の行が無い
  - covers: r5
  - title: Linux で落ちた 2 本が、手元でも通る

### Step 3: CI のテストが最後まで走る
- [auto] s3-c1: リポジトリのルートで `Kantoku/.github/workflows/ci.yml` を読む → `runs-on: ubuntu-latest` の job で `cargo test` を走らせる手順の `cargo test` のコマンドに `--no-fail-fast` があり、同じコマンド（1 つでも複数でもよい）に `-p kantoku-cli`・`-p kantoku-core`・`-p kantoku-judge` がそろって出ている。その手順に `continue-on-error` が無く、`cargo test` の行に `|| true` が無い
  - covers: r4
  - title: CI のテストが、落ちたものがあっても最後まで走り、落ちたら job が落ちる

## メモ
- 2026-12-09（とりまとめ役の依頼）。要件とチェックの案は**代理の答え**（とりまとめ役の読み。オーナーの言葉ではない）。オーナーの決まり（新しいチェックは直す前のコードで落ちるのを修正ループの前に見る、守りのチェックはそうと書く、開発役を回すモデルは確認に自分で答えずプロジェクトの外を変えない）は、この行にもそのまま当てはまる。
- 落ちたときの事実（12/9、Kantoku 9c64f24 の CI、ubuntu-latest）: テストの job で `crates/kantoku-cli/tests/agent_runs_cli.rs` の 2 本が落ちた（s2-c2 の 2 本）。1 本めの出力は、偽の強いモデルが書いた本体 `echo ok` だけのスクリプトを「スクリプト本体が終わったあとも裏にプロセスが残っていた」として置かなかった、というもの。macOS では通る。見張り 1 回の job（前から置いてあるスクリプトの再実行）は通っている。
- 見立て（とりまとめ役。確かめていない）: 残っているかの見分けが、外のコマンド `kill -0 -<グループ>` を起こしていて、Linux の `kill` はこの引数を macOS と違うように読み、グループが無くても成功を返している。s1-c1 は、いつも成功を返す `kill` を `PATH` の先に置いて、その Linux の答え方を macOS の上でまねる。
- 直す前のコードで落ちる見込みのチェック: s1-c1（偽の `kill` が成功を返すので、残していないのに「残した」と出る）、s1-c2（`process.rs` に `"-0"` がある）、s3-c1（`--no-fail-fast` が無い）。修正ループの前に、とりまとめ役が直す前のコードで落ちるのを見る（Sakka は走らせていない）。
- **守りのチェック**（直す前のコードでも通るのが正しい）: s2-c1（前からある、残す・残さないの 2 本のテスト）と s2-c2（Linux で落ちた 2 本は macOS では通っている）。直したあとも macOS で壊れていないことを見る。
- s1-c1 に `kill_leftovers_ends_the_run_when_the_program_exits` を入れていないのは、このテストが最後に外のコマンド `kill -0 <pid>` で子が止まったかを見ているので、偽の `kill` の下では直したあとも正しく判定できないため。
- s1-c1 で、Linux で落ちた 2 本（s2-c2）を偽の `kill` の下で走らせる形にしなかったのは、そのテストが起こす `kantoku` に `PATH` がそのまま渡るかを確かめていないため。開発役が確かめて渡るなら、足してもよい（そのときは Sakka に頼む）。
- 止める所（裏に残ったものを止めるのに外のコマンド `kill -KILL -<グループ>` を起こしている所）は、この行では変えなくてよい（代理の答えは「見分け」だけを言っている）。Linux でそこも働いていないかは、s3-c1 で CI が最後まで走れば、`kill_leftovers_ends_the_run_when_the_program_exits` が Linux で通るかで分かる。
- `kantoku-core` は今、OS の口を呼ぶための部品（`libc` など）を直接の依存に持っていない（`Cargo.lock` には別の部品の依存として `libc` が入っている）。直し方は縛らない。
- 手元（macOS）で 3 つのクレートのテストが全部通ることは、kantoku-ci-test の s2-c1（CI の設定から `cargo test` のコマンドを読み出して手元で打つ）が見る。s3-c1 のあとはそのコマンドに `--no-fail-fast` が付くが、kantoku-ci-test の s1-c1・s1-c2 の期待とは食い違わない（どちらも `--no-fail-fast` を禁じていない）。
- push のあとの CI の run が success になったかは、linux-ci-pass の行のまま見る。この行の門には入れない（push の前に通るように）。
- 見立てが外れていて、入れて push しても CI が赤いままなら、そのときの CI の記録（`--no-fail-fast` で落ちたもの全部）を材料に、もう一度この行を回す。そのときはチェックを足す（代理の答え）。
- Linux でほかにも落ちるテストが見つかったら、この行に足すか別の行にするかは、そのときに決める（代理の答え）。

## 変更の要約
- 2026-12-09: Linux で残っていないプロセスを「残った」と見なす直しと、CI のテストを最後まで走らせる確認を書いた
