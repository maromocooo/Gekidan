---
id: kantoku-test-no-git-name
---

## 概要
Kantoku のテストの中には、一時フォルダに git のリポジトリを作って commit するものがある。linux-leftover-check を入れて push したところ、前に落ちていた 2 本は通ったが、Kantoku の CI（Linux）で別のテストが 2 本落ちた。落ちたテストは、commit するときに名義を渡しておらず、動かす機械に git の名義が設定されていることに頼っていた。CI の機械には名義の設定が無いので commit が失敗し、手元（オーナーの機械）には設定があるので通っていた。製品の不具合ではなく、テストの作りの問題。
この行では、Kantoku のテストが、使う人の git の設定に頼らず、名義の設定の無い機械でも通るようにする。CI の設定に名義を足して隠すのではなく、テストの側を直して、ほかの人の機械でも通るようにする。
この行のチェックは push の前に作業中のフォルダで確かめられる分で、push したあとの CI の run が通ったかは linux-ci-pass が見る。

## 要件
- r1: Kantoku の 3 つのクレート（kantoku-cli・kantoku-core・kantoku-judge）のテストは、動かす機械に git の名義（`user.name`・`user.email`）が設定されていなくても、名義の環境変数が無くても、git に名義を推し量らせない設定でも、全部通る
- r2: テストのコードが自分で起こす git の commit は、使う人の git の設定（名義・署名など。`~/.gitconfig` やシステムの設定）を読まなくても通る形にする。名義なしで commit しているテストの全部の箇所が対象（いま分かっているのは `crates/kantoku-cli/tests/watch_cli.rs` の補助の関数 `git`）。直し方は縛らない（名義を `-c` で渡す、名義の環境変数を渡す、テスト用の git の設定ファイルを指す、など）
- r3: テストを飛ばす・減らす・確かめる中身を弱める形で通さない。CI の設定（`.github/workflows/`）に名義を足して通す形にもしない（テストの側を直す）
- r4: 名義の設定のある手元（macOS）のいつもの環境でも、今までどおり通る

## ステップ

### Step 1: 名義の無い環境でも、テストが通る
- [auto] s1-c1: `Kantoku/` の中で `env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL -u EMAIL GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.useConfigOnly GIT_CONFIG_VALUE_0=true cargo test -p kantoku-cli --test watch_cli` を打つ → 終了コード 0 で、出力に `watch_ignore_dependencies_verifies_blocked_scenarios_too ... ok` と `watch_v2_no_model_json_reports_checks_and_skips_unchanged_code ... ok` の行と `test result: ok.` の行があり、`FAILED` の行が無い
  - covers: r1
  - title: git の名義が無い環境で、Linux で落ちた 2 本を含む watch_cli のテストが全部通る
- [auto] s1-c2: `Kantoku/` の中で `env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL -u EMAIL GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=user.useConfigOnly GIT_CONFIG_VALUE_0=true cargo test -p kantoku-cli -p kantoku-core -p kantoku-judge --no-fail-fast` を打つ → 終了コード 0 で、出力の `test result:` の行がどれも `test result: ok.` で始まり、`FAILED` の行が無い
  - covers: r1, r2
  - title: git の名義が無い環境で、Kantoku のテストが全部通る
- [auto] s1-c3: `Kantoku/` の中で、環境を変えずに `cargo test -p kantoku-cli --test watch_cli` を打つ → 終了コード 0 で、出力に `test result: ok.` の行があり、`FAILED` の行が無い
  - covers: r4
  - title: いつもの手元の環境でも、watch_cli のテストが今までどおり通る

### Step 2: テストの側で直していて、逃げ道で通していない
- [auto] s2-c1: `Kantoku/crates` の中の、テストのコード（各クレートの `tests/` の下と、ソースの `#[cfg(test)]` の部分）で、テストが自分で git を起こして commit している箇所を全部読む（`"commit"` を起点に探す。`kantoku` の実行ファイルに commit させている所は除く）→ どの箇所も、名義を `-c user.name=…`・`-c user.email=…` で渡す、名義の環境変数（`GIT_AUTHOR_NAME` など 4 つ）を渡す、テスト用の git の設定ファイルを `GIT_CONFIG_GLOBAL` に指す、のどれか（または同じ効果のある別のやり方）で、使う人の git の設定を読まなくても commit できる。`crates/kantoku-cli/tests/watch_cli.rs` の補助の関数 `git` もそうなっている。漏れた箇所が無い
  - covers: r2
  - title: テストが自分でする commit は、どれも使う人の git の設定に頼らない
- [auto] s2-c2: リポジトリのルートで `git -C Kantoku diff 0701893 -- .github | grep '^+' | grep -n -e 'user\.name' -e 'user\.email' -e 'GIT_AUTHOR' -e 'GIT_COMMITTER' -e 'EMAIL'; echo "ci=$?"` と `git -C Kantoku diff 0701893 -- crates | grep -n '^+.*#\[ignore'; echo "ignore=$?"` を実行する → どちらの grep も 1 行も出さずに `ci=1` と `ignore=1` が出る
  - covers: r3
  - title: CI の設定に名義を足しておらず、テストを飛ばす印も足していない
- [auto] s2-c3: リポジトリのルートで `git -C Kantoku diff 0701893 -- crates` を読み、0701893 の `Kantoku/crates` の各ファイルの `#[test]` の付いた関数の名前と、今のそれを比べる → 0701893 にあったテストの名前が全部今も残っている。差分に、テストの中の `assert` の行を消す・期待を緩める（比べる値を広げる、落ちても通るようにする など）変更が無い。ただし、オーナーが example-deadline-steady で名指しで許した、見本の期限の日付の値だけの書き換え 2 つは、消した・書き換えたに数えない。2 つとは、`crates/kantoku-cli/tests/agent_runs_cli.rs` で消えた行が (a) `assert!(p.contains("2026-12-09"), "{p}");` で、同じファイルの差分の足した行に、その日付だけを替えた `assert!(p.contains("2099-12-31"), "{p}");` があるもの、(b) `let text = std::fs::read_to_string(&path).unwrap().replace("deadline: 2026-12-09", "deadline: 2020-01-01");` で、同じファイルの差分の足した行に、その日付だけを替えた `let text = std::fs::read_to_string(&path).unwrap().replace("deadline: 2099-12-31", "deadline: 2020-01-01");` があるもの。どちらも 1 回だけ数えない。また、オーナーが kantoku-prompt-not-arg の Q-e で名指しで認めた、偽のエージェントが頼みを読む 8 行の書き換えも、消した・書き換えたに数えない。8 行とは、`crates/kantoku-core/tests/common/e2e.rs`・`crates/kantoku-core/tests/parallel_parts.rs`・`crates/kantoku-core/tests/clarify_and_notify.rs` で消えた行が `for a in "$@"; do last="$a"; done` か `prompt="${{last#--print=}}"` のもの（前後の空白を除いて比べる）と、`crates/kantoku-core/tests/phase1_capabilities.rs` で消えた行が `let worker_script = r##"for a in "$@"; do last="$a"; done` か `prompt="${last#--print=}"` のもの。どれも、そのファイルで 1 回だけ数えない（代わりに足した行は、kantoku-prompt-not-arg の s2-c3 が見る）。ほかの行の消し・書き換えは、日付の書き換えや偽のエージェントの行に見えても今までどおり落とす
  - covers: r3
  - title: 前からあるテストは全部残り、確かめる中身は弱まっていない

## メモ
- 2026-12-09（3 回目。とりまとめ役の依頼）。要件とチェックの案は**代理の答え**（とりまとめ役の読み。オーナーの言葉ではない）。オーナーの決まり（新しいチェックは直す前のコードで落ちるのを修正ループの前に見る、守りのチェックはそうと書く、開発役を回すモデルはプロジェクトの外を変えない。自分の機械の git の設定を書き換えて通す、などはしない）は、この行にもそのまま当てはまる。
- 落ちたときの事実（12/9、とりまとめ役が確かめた）: CI の run 48141529925（Kantoku 0701893、ubuntu-latest）。テストの job は `--no-fail-fast` で最後まで走り、落ちたのは `-p kantoku-cli --test watch_cli` だけ（4 本通って 2 本落ちた。s1-c1 の 2 本）。ほかのテストのファイルは全部通った。どちらも補助の関数 `git` の `assert`（42 行め）で、`git commit -qm base` が失敗している。Kantoku の `dev` の先頭 0701893 はまだ CI が赤く、Gekidan の `dev` は Kantoku の 3ae91b5（CI が通った commit）を指したまま。
- 比べる元の commit `0701893` は、この台本を書いたときの Kantoku の `dev` の先頭。
- 名義の無い環境の作り方（s1-c1・s1-c2）: 代理の答えの環境変数（`GIT_CONFIG_GLOBAL=/dev/null`・`GIT_CONFIG_NOSYSTEM=1`、名義の環境変数 4 つと `EMAIL` を外す）に、Sakka が `user.useConfigOnly=true` を git の環境変数の設定（`GIT_CONFIG_COUNT` など）で足した。git は名義の設定が無いと、機械の名前などから名義を推し量ることがあり、手元の macOS では推し量りが通って直す前でも落ちない見込みがあるため。CI の Linux で落ちた形を手元で確かに再現するための足し。Sakka の読みで、確かめていない（Sakka は走らせていない）。`-c` や名義の環境変数、テスト用の設定ファイルで名義を渡せば、この設定の下でも commit できる見込み。
- **直す前のコードで落ちる見込みのチェック**: s1-c1（補助の関数 `git` が名義を渡していないので、上の環境では 2 本が落ちる）、s2-c1（補助の関数 `git` が名義を渡していない）。修正ループの前に、とりまとめ役が直す前のコードで落ちるのを見る。s1-c1 が直す前に通ったら、名義の無い環境の作り方が足りていないので、修正ループに入れずに Sakka に戻す。
- s1-c2 は、直す前に落ちるかが分からない（代理の答えのとおり）。watch_cli が入るので直す前は落ちるはずだが、ほかのファイルに同じ作りが残っていないことと、名義のほかに使う人の git の設定（既定のブランチの名前など）に頼るテストが無いことも見る。落ちたものがあれば、同じ行で直す（r2 の「使う人の git の設定を読まなくても通る」に当たる）。
- **守りのチェック**（直す前のコードでも通るのが正しい）: s1-c3（いつもの環境の watch_cli）、s2-c2（CI の設定に名義を足していない・`#[ignore]` を足していない）、s2-c3（前からあるテストが残り、確かめる中身が弱まっていない）。直したあとも壊れていない・逃げ道で通していないことを見る。
- s2-c2 で CI の設定を「差分で足した行」で見るのは、Kantoku の `ci.yml` の見張り 1 回の job に、見本のスクリプトを commit する手順の名義（`-c user.name=ci` など）が前からあるため。そこは変えなくてよい。
- 環境を空にする書き方ではない（`env -u` で git の名義の変数だけを外す）。作業エージェントの目印と中から呼ばれた印は外さない。再実行用スクリプトの検査（script-keep-mark など）が `env -u` そのものを止めるかは確かめていない。止められたら、外す変数の書き方を Sakka に戻す。
- 製品のコードは直さなくてよい見込み（とりまとめ役の見立て）。テストが `kantoku` の実行ファイルを起こすとき（`common/mod.rs` の `Sandbox`）は `HOME` を一時フォルダにしているので、実行ファイルの側の commit は前から使う人の設定を読んでいない。
- r2 は「使う人の設定が無くても通る」を見る。使う人の設定に変わった値（署名を必ずする、など）があっても通るかまでは、この行のチェックでは見ない（1 本を小さくするため。Sakka の判断）。
- 手元（macOS）のいつもの環境で 3 つのクレートのテストが全部通ることは、kantoku-ci-test の s2-c1 が見る。
- push のあとの CI の run が success になったかは、linux-ci-pass の行のまま見る（代理の答え）。この行の門には入れない（push の前に通るように）。linux-ci-pass は、この行にも after で縛った。
- 入れて push しても CI が赤いままなら、そのときの CI の記録を材料に、この行を Sakka に戻す。
- 2026-12-10（とりまとめ役の依頼。オーナーの今夜の決まり「チェックの文や再実行用スクリプトの手直しで、要件の意味を変えないものは、Sakka に頼んで進める」による）: example-deadline-steady の直し（案 C）の締めの見張り直しで、s2-c3 が「差分で assert の行が消されている・書き換えられている: `assert!(p.contains("2026-12-09"), "{p}");`」で落ちた。これはオーナーが名指しで許した見本の期限の日付の値だけの書き換え（オーナーの言葉:「試験台の原本（見本）と、前からあるテストの土台を、この件に限って書き換えてよいです。書き換えるのは、日付の値だけにしてください。」本人の答え）。s2-c3 に、その 1 行だけを名指しで通す但し書きを足した。比べる元の commit（0701893）は進めていない（進めると、0701893 からあとの変更が守りから外れるため。Sakka の判断）。r3 の意味（確かめる中身を弱めて通さない）は変えていない。定義が変わったので s2-c3 は検証待ちに戻り、再実行用スクリプトは作り直しになる。
- 2026-12-10（2 回目。とりまとめ役の依頼。同じ決まりによる）: 作り直した s2-c3 は通った（今のスクリプトは assert の行だけを見るため）。ただ、script-start-busy-retry の s3-c2 が、同じファイルの期限を置き換える行（`.replace("deadline: 2026-12-09", "deadline: 2020-01-01")` の日付だけを `2099-12-31` に替えたもの。オーナーが名指しで許した日付の値だけの書き換え）に当たって落ちた。s2-c3 の文の「期待を緩める」をスクリプトが広く読めば同じ行に当たるので、但し書きを同じ 2 行の名指しにそろえた（とりまとめ役の依頼「同じ種類の守りのチェックはそろえる」。Sakka の判断で、通っている今のうちにそろえた）。r3 の意味は変えていない。定義が変わったので s2-c3 はまた検証待ちに戻り、再実行用スクリプトは作り直しになる。
- 2026-12-12（17 時台。とりまとめ役の依頼。オーナーの答えを、とりまとめ役が取り次いだもの）: s2-c3 に、kantoku-prompt-not-arg の Q-e でオーナーが認めた 8 行（Kantoku の `crates/kantoku-core/tests/` の `common/e2e.rs`・`parallel_parts.rs`・`clarify_and_notify.rs`・`phase1_capabilities.rs` の、偽のエージェントが頼みを最後の引数から読む 2 行ずつ）だけを、ファイルと行の中身で名指しして通す例外を足した。再実行用スクリプトは `tests/` の下の消えた行の、書いてある値が足した行に残っているかも見るので、この 8 行に当たると Sakka が読んで決めた。オーナーの言葉:「1 にします（偽のエージェントの読み方だけを変える。4 ファイルの 8 行。assert の行は変えない。守りのチェックには、この 8 行だけの名指しの例外）。」認めたのはこの 8 行かぎり。チェックは外さず、比べる元の commit も変えず、ほかの行の消し・書き換えは今までどおり落とす。代わりに足した行は kantoku-prompt-not-arg の s2-c3 が見る。定義が変わったので検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-09: git の名義の無い機械でも Kantoku のテストが通る直しの確かめを書いた
- 2026-12-10: 前からあるテストの守りで、オーナーが許した見本の期限の日付の書き換え 1 行だけを通すようにした
- 2026-12-10: 同じ守りで、期限を置き換える行の日付の書き換えも通し、許すのを 2 行にした
- 2026-12-12: 偽のエージェントが頼みを読む 8 行だけ、テストの書き換えとして通すようにした
