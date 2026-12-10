---
id: ci-result-record
---

## 概要
CI の run を読んで分かったことを、人の確認とは見分けがつく形で、根拠つきで台本の状態に残す口を作る。12/3 には、先行調査 headless-linux の結果が、CI の run を読んだだけなのに人が確かめた記録として残り、オーナーがページで確かめたものと見分けがつかなくなった。エージェントは人として記録しない決まりなので、CI の結果を残す別の口が要る。
口の形はオーナーが選んだ（2026-12-09）: run の URL を渡して、コマンドで記録する。条件は 2 つ。記録には run の URL と commit を残す。道具が run を確かめていない記録だと、見た人に分かる出し方にする。run を読んで確かめる機能は、あとで先行調査から別の行にする。
12/10 には、CI の結論が成功でもテストが通ったとは言えないことがあった（テストが落ちても成功になっていた）。そこで、記録にはログで読んだテストの数（通過と失敗）を残せるようにし、数が無い記録は「テストの数は読んでいない」と出して、結論の成功をテストが通ったとは言わない。
この口ができると、見張りが GitHub を見に行かずに、残した記録を読んで CI の結果を確かめられる（linux-ci-pass）。CI を見に行くチェックが、CI が回っている最中や赤いあいだに、ほかの行の判定まで揺らすのを止めるため。
記録の形を解釈するのは Daihon の共通の部品だけで、この行で直すのは Daihon だけ。Kantoku と Sakka が指す Daihon を合わせ直すのは ci-record-pin で行う。

## 要件
- r1: `daihon ci record --run <URL> --workflow <ファイル名> --commit <commit> --conclusion <結論> [--tests <通過>,<失敗>]` で、CI の run の記録を台本の `state/ci-runs.json` に足せる。1 件の記録には、リポジトリ（run の URL から読む `<所有者>/<名前>`）・ワークフローのファイル名・run の URL・commit・結論・テストの数（渡したときだけ）・`by: ci`・打った人（`actor`）・日時・`run_checked: false` が残る。前の記録は消さずに後ろに足す
- r2: 次の入力は、0 でない終了コードで断り、何も書かない: run の URL が `https://github.com/<所有者>/<名前>/actions/runs/<数字>` の形でない、commit が 7〜40 桁の 16 進でない、テストの数が `<0 以上の整数>,<0 以上の整数>` の形でない、結論が `success` なのにテストの失敗が 1 以上
- r3: 先行調査の結果も、`daihon check spike <id> --go|--conditional <条件>|--no-go --reason <根拠> --ci-run <URL> --commit <commit> [--tests <通過>,<失敗>]` で `by: ci` として記録できる。根拠（`evidence`）に `summary`（根拠の文）・`run_url`・`commit`・`tests`（渡したときだけ）・`run_checked: false` が残り、前の結果は履歴に残る。r2 と同じ入力は同じく断る
- r4: CI の記録（r1・r3）は、人（目印なし）も、目印 `DAIHON_AGENT` のあるエージェントも打てる。`actor` は目印の値、目印が無ければ `owner`。中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときは、`GEKIDAN_INSIDE_RUN` の語を含む理由を出して断り、何も書かない。`--ci-run` の無い `daihon check` を目印つきで打ったときは今までどおり断る。CI の記録は、人の記録の控え（`human-records.log`）に足さない
- r5: `daihon ci list [--all] [--json]` で記録を読める。既定はリポジトリとワークフローの組ごとに最新の 1 件、`--all` は全部を古い順に。人が読む出力の各行に「CI の記録」・run の URL・commit の頭 7 文字・結論・テストの数（無ければ「テストの数は読んでいない」）・「道具は run を確かめていない」が出る。`--json` は r1 の欄（`repo`・`workflow`・`run_url`・`commit`・`conclusion`・`tests`・`by`・`actor`・`at`・`run_checked`）を持つ配列を出す
- r6: `daihon status` とページ（`daihon view`）で、`by: ci` の先行調査の結果と CI の記録は、「CI の記録」と「道具は run を確かめていない」の語と、run の URL と commit の頭 7 文字つきで出て、人の記録の言葉（「人の記録」「人が確かめた」）では出ない。テストの通過と失敗の数は、記録に数があるときだけ出て、無いときは「テストの数は読んでいない」と出る
- r7: 形式: `by` の値に `ci` が足され（形式の仕様の 18.1 と 18.3）、`by: ci` の記録は `evidence.run_url`・`evidence.commit`・`evidence.run_checked` が無ければ `V2-STATE-RECORD` のエラーになる。`state/ci-runs.json` は仕様に載り、`V2-LAYOUT-UNKNOWN` にならない。人の確認（`manual`）を `ci` が「通った」にはできない（今までどおり `V2-STATE-MANUAL-PASS`）。形式の仕様（`docs/scenario-format.md`）と `daihon spec` の出力にもこれが書いてある
- r8: 記録の形・読み書き・形式チェックのコードは共通の部品 `crates/daihon-core` に置く。Daihon の README（英語と日本語）に、CI の記録の口と、道具は run を確かめないので打つ人がログの `test result:` を読んで数を渡すこと、が書いてある。英語の README のコードブロックの外にかなを書かない

## ステップ

### Step 1: CI の run の記録を残し、読める
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); cp -R "$ROOT/Daihon/examples/v2" "$D/app" && cd "$D/app" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base; export PATH="$ROOT/.tools/bin:$PATH"`（以下「準備 C」）のあと、`DAIHON_AGENT=ci-test` を付けて、`daihon ci record --run https://github.com/example/sample-cli/actions/runs/1001 --workflow ci.yml --commit 0123456789abcdef0123456789abcdef01234567 --conclusion success --tests 96,0`、`daihon ci record --run https://github.com/example/sample-cli/actions/runs/1002 --workflow ci.yml --commit 89abcdef0123456789abcdef0123456789abcdef --conclusion failure --tests 95,1`、`daihon ci record --run https://github.com/example/sample-cli/actions/runs/1003 --workflow quick-start.yml --commit 0123456 --conclusion success` を順に実行し、続けて `daihon ci list --all --json`・`daihon ci list --json`・`daihon ci list`・`daihon validate` を実行する → 記録の 3 つはどれも終了コード 0。`--all --json` は 3 件の配列で、どれも `repo` が `example/sample-cli`、`by` が `ci`、`actor` が `ci-test`、`run_checked` が `false`。1 件めの `tests` は通過 96・失敗 0、3 件めには `tests` が無い（または null）。`--json` は 2 件で、`ci.yml` は `runs/1002` の記録、`quick-start.yml` は `runs/1003` の記録。`daihon ci list` の出力の 2 行とも「CI の記録」と「道具は run を確かめていない」があり、`runs/1002` の行に `89abcde`、`runs/1003` の行に「テストの数は読んでいない」がある。`daihon validate` はエラーが 0 件で、`V2-LAYOUT-UNKNOWN` を含む行が無い
  - covers: r1, r5
  - title: CI の run を記録でき、組ごとの最新とすべてを読める
- [auto] s1-c2: s1-c1 と同じく、始めに `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ印を外さずに何も変えないまま終了コード 77 で終わる。空のときだけ、準備 C のあと `DAIHON_AGENT=ci-test` を付けて、s1-c1 の 1 つめの記録のコマンドの一か所だけを変えた 4 つ、(a) `--run https://example.com/runs/1001`、(b) `--commit xyz`、(c) `--tests 96`、(d) `--tests 95,1`（結論は `success` のまま）を、それぞれ実行する → 4 つとも終了コードが 0 でなく、4 つのあとも `daihon/state/ci-runs.json` が無い
  - covers: r2
  - title: 形の違う URL・commit・テストの数と、失敗のある成功は断られる

### Step 2: 先行調査の結果を CI の記録として残し、打てる人を分ける
- [auto] s2-c1: s1-c1 と同じく、始めに `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ印を外さずに何も変えないまま終了コード 77 で終わる。空のときだけ、準備 C のあと、git の管理フォルダの `daihon/human-records.log` の行数（無ければ 0）を控え、`DAIHON_AGENT=ci-test` を付けて `daihon check spike notify-permission --go --reason "CI の run で確かめた" --ci-run https://github.com/example/sample-cli/actions/runs/1001 --commit 0123456789abcdef0123456789abcdef01234567 --tests 96,0; echo "exit1=$?"` と `daihon check spike global-hotkey --go --reason x; echo "exit2=$?"` を実行し、`jq '{result, by, actor, evidence, last: .history[-1].result}' daihon/state/spikes/notify-permission.json` と `daihon validate` を実行する → `exit1=0` で、`result` が `go`、`by` が `ci`、`actor` が `ci-test`、`evidence` の `run_url` が `https://github.com/example/sample-cli/actions/runs/1001`、`commit` が `0123456789abcdef0123456789abcdef01234567`、`tests` が通過 96・失敗 0、`run_checked` が `false`、`summary` が「CI の run で確かめた」、`last` が `conditional`。`exit2` は 0 でなく、`daihon/state/spikes/global-hotkey.json` は無い。`daihon validate` はエラーが 0 件。`human-records.log` の行数は控えと同じ
  - covers: r3, r4
  - title: 目印のあるエージェントが、先行調査の結果を CI の記録として残せる
- [auto] s2-c2: s1-c1 と同じく、始めに `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ印を外さずに何も変えないまま終了コード 77 で終わる。空のときだけ、準備 C のあと `daihon/state/` の下を `$D/state-before` に写し、`DAIHON_AGENT=ci-test GEKIDAN_INSIDE_RUN=ci-test-inside` を付けて、s1-c1 の 1 つめの記録のコマンドと、s2-c1 の `notify-permission` のコマンドを、出力を `$D/inside.txt` に足しながら 1 回ずつ実行する → 2 つとも終了コードが 0 でなく、`$D/inside.txt` に `GEKIDAN_INSIDE_RUN` を含む行がある。`daihon/state/` の下は `$D/state-before` と中身が同じ（`diff -r` で差が無い）
  - covers: r4
  - title: 修正ループや Sakka の中からは、CI の記録も断られる
- [auto] s2-c3: 始めに環境変数 `DAIHON_AGENT` と `GEKIDAN_INSIDE_RUN` のどちらかが空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、準備 C のあと、印を付けずに s1-c1 の 1 つめの記録のコマンドを実行し、`daihon ci list --json` を実行する → 記録のコマンドは終了コード 0 で、その記録の `actor` が `owner`、`by` が `ci`
  - covers: r4
  - title: 人が打った CI の記録は、打った人が owner で、by は ci のまま

### Step 3: 道具が run を確かめていないことが、見た人に分かる
- [auto] s3-c1: s1-c1 と同じく、始めに `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ印を外さずに何も変えないまま終了コード 77 で終わる。空のときだけ、準備 C のあと、`DAIHON_AGENT=ci-test` を付けて s2-c1 の `notify-permission` のコマンドと、s1-c1 の 3 つめ（`runs/1003`、テストの数なし）の記録のコマンドを実行し、`daihon status > "$D/status.txt"` と `daihon view --out "$D/view.html" && sed -e 's/<[^>]*>/ /g' "$D/view.html" > "$D/view.txt"` を実行する → `status.txt` と `view.txt` のどちらにも、「CI の記録」・「道具は run を確かめていない」・`https://github.com/example/sample-cli/actions/runs/1001`・`0123456` がある。どちらにも `runs/1003` があり、`runs/1003` を含む行かその次の行に「テストの数は読んでいない」がある。どちらも、`notify-permission` を含む行に「人の記録」と「人が確かめた」が無い
  - covers: r6
  - title: 様子とページで、CI の記録は道具が run を確かめていないと分かる

### Step 4: 形式と仕様と README に載っている
- [auto] s4-c1: s1-c1 と同じく、始めに `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ印を外さずに何も変えないまま終了コード 77 で終わる。空のときだけ、`daihon spec > "$D/spec.txt"` を実行したあと、準備 C のあと `DAIHON_AGENT=ci-test` を付けて s2-c1 の `notify-permission` のコマンドを実行し、`jq 'del(.evidence.run_url)' daihon/state/spikes/notify-permission.json > "$D/x.json" && cp "$D/x.json" daihon/state/spikes/notify-permission.json` で `run_url` を消してから `daihon validate > "$D/val.txt" 2>&1; echo "exit=$?"` を実行する → `spec.txt` に `ci-runs.json` と `run_checked` がある。`exit=1` で、`val.txt` に `V2-STATE-RECORD` と `notify-permission` を含む行がある
  - covers: r7
  - title: 形式の仕様に CI の記録が載り、URL の無い CI の記録はエラーになる
- [auto] s4-c2: リポジトリのルートで `Daihon/README.md` と `Daihon/README.ja.md` を読み、`Daihon/crates/daihon-core/src` の下のファイルを読む → 2 つの README のどちらにも `daihon ci record`・`--ci-run`・`test result:` がある。`Daihon/README.md` のコードブロックの外にひらがなとカタカナが無い。`Daihon/crates/daihon-core/src` の下に `run_checked` を含むファイルがある
  - covers: r8
  - title: README に CI の記録の口があり、形は共通の部品にある

## メモ
- 2026-12-11: オーナーの答え（12/9 の朝）「2. CI の結果を記録する口: a（run の URL を渡して、コマンドで記録する）にしてください。条件を 2 つ付けます。記録には run の URL と commit を残す。道具が run を確かめていない記録だと、見た人に分かる出し方にする。run を読んで確かめる機能は、あとで別の行にします（先行調査から）。」から詳細を書いた。依頼はとりまとめ役から。12/10 のオーナーの頼み（取り次ぎ）「CI のログの test result も、読んでください。」と、「CI を見に行くチェックの形を変える案も入れてほしい」も受けた。
- **記録を 2 つの置き場にした理由**（Sakka の判断）: (1) CI の run そのものの記録は `state/ci-runs.json` に置く。見張りがチェックの中から読む材料で、チェックの結果ではない。チェックの結果に `by: ci` を付ける形にすると、見張りがそのチェックの再実行用スクリプトを走らせて上書きするので、外に出ない形にできない。(2) 先行調査の結果は、今までの置き場（`state/spikes/<id>.json`）のまま `by: ci` で残す（linux-ci-pass の s4-c1 が headless-linux の記録で見ている）。チェックの結果に `by: ci` で記録する口（`daihon check <シナリオ> <チェック> --ci-run`）は、今は使う所が無いので作らない。
- **打てる人**（とりまとめ役の案どおり。Sakka の仮決め）: 目印 `DAIHON_AGENT` のあるエージェントも打てる。CI の結果を記録するのはたいていエージェントで、`by` は人ではない `ci`、`actor` に目印の値が残るので、人の記録とは混ざらない。中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときは断る（修正ループの開発役や Sakka のエージェントが台本の状態を書くと、作業のブランチの差分に台本が入るため。inside-run-mark の入口の断りと同じ線）。聞きたかったことに出した。
- **「道具が run を確かめていない」の出し方**（オーナーの条件。Sakka の案）:
  - 記録の印: すべての `by: ci` の記録に `run_checked: false` を残す。あとで run を読んで確かめる機能（先行調査から作る別の行）ができたら、確かめた記録だけを `true` にする。
  - `daihon status`・ページ・`daihon ci list`: どの CI の記録にも「道具は run を確かめていない」と添え、run の URL と commit の頭 7 文字を並べる。先行調査の結果も同じ（人の記録の言葉では出さない）。
  - テストの数: 打つ人がログの `test result:` を読んで `--tests` で渡したときだけ、通過と失敗を出す。渡していないときは「テストの数は読んでいない」と出し、結論の success を「テストが通った」とは言わない。結論が `success` なのに失敗が 1 以上の数は、食い違いなので断る。
  - `kantoku fix` の締め: この行では出さない（お勧め）。締めは担当のシナリオのチェックのことを言う場所で、CI の記録は修正ループの中では書かれない（中から呼ばれた印で断る）。締めに出したくなったら、Kantoku の行として足す。聞きたかったことに出した。
- **CI を見に行くチェックの形を変える案**（12/10 のオーナーの頼み。Sakka の案）: 見張りは GitHub に出ず、この行で残した記録を `daihon ci list --all --json` で読む。記録が「いまの commit」のものかは、Gekidan の HEAD がサブモジュールで指している commit と比べる（Gekidan の `dev` のサブモジュールは、CI が通った commit だけを指してよい決まりなので、そこが「いま」の基準になる）。linux-ci-pass の Step 2 をこの形に書き直した。quick-start-ci など、ほかに GitHub を見に行くチェックの書き直しは、この行が入ってから別に相談する。
- **Kantoku と Sakka の指す Daihon**: Kantoku と Sakka は `daihon-core` を Daihon の決まった commit で指している。古い `daihon-core` は `by: ci` を知らないので、Gekidan の台本に `by: ci` の記録が入ると、Kantoku と Sakka がそれを形式のエラーとして読むおそれがある（確かめてはいない）。そこで、指す先を合わせ直す行 ci-record-pin を、この行のすぐ下に足した。Daihon を push してからでないと指し直せない（serde-json-pin と同じ）ので、別の行にした。とりまとめ役は、ci-record-pin が入るまで、Gekidan の台本に `by: ci` の記録を書かない。
- **直す前のコードで落ちるか**（12/8 の決まり）: どのチェックも、直す前の Daihon では落ちる（`daihon ci` が無い、`--ci-run` が無い、`by: ci` が形式のエラー、仕様と README に語が無い）。s2-c2 の断りも、直す前は `--ci-run` を知らないので終了コードは 0 でないが、出力に `GEKIDAN_INSIDE_RUN` が無いので落ちる。
- 準備 C の `Daihon/examples/v2` は写して使うだけで、原本は変えない（開発役が変えてはいけないもの）。run の URL と commit は架空のもので、どのチェックも外に出ない。
- 目印のある環境で打つことを前提にするチェックは、チェックの中で `DAIHON_AGENT=ci-test` を付けて打つので、外から目印が付いていても確かめられる。目印が無いことを前提にする s2-c3 だけ、目印があれば外さずに 77 で終わる（sakka-agent-mark と同じ書き出し）。
- リスクフラグの条件にはどれも当たらない（Daihon の中の記録と表示だけで、GitHub には出ない）。P1 は前のまま（linux-ci-pass の残りで、エージェントが人として記録しない決まりを支えるため）。after は付けていない。
- 2026-12-11（1 時台。とりまとめ役の取り次ぎ）: 上の仮決めの「打てる人」（目印のあるエージェントも打てる）と「`kantoku fix` の締めには出さない」は、オーナーが「7 つとも、そのままでかまいません」と追認した（追認済み）。あわせてオーナーの一言「main とタグの前は、今までどおり、ログを読んで表に書いてください。」（この口で記録するようになっても、`main` とタグの前の確かめは、とりまとめ役が CI のログを読んで表に書く運用を続ける。台本の要件は変えていない）。

## 変更の要約
- 2026-12-11: CI の run を URL と commit とテストの数で残す口と、道具が確かめていないことの出し方を書いた
