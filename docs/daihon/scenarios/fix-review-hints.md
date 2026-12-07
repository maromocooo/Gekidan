---
id: fix-review-hints
---

## 概要
修正ループの判定「merge してよい」は、台本のチェックが落ちていないことだけを言う。2026-12-05 には 2 回、判定は「merge してよい」だったのに、とりまとめ役が merge を止めた。
1 回目は、新しいチェックのうち 2 個が直す前の道具でも通っていて、直しの証拠になっていなかった（GitHub の Issue #37 の回）。2 回目は、開発役がチェックと食い違う公開済みの決まりのほうを変えて通していた。README の決まりの文と、ソースの中の単体テストの期待値を書き換えていて、差分を読まないと見つからなかった（Issue #27 の回）。
どちらも判定そのものは決まりどおりで、足りなかったのは読む人への手がかり。そこで、修正ループの締めに、開発役が着手する前から通っていたチェック（Issue #42）と、開発役が変えた既存の README・仕様書・テストの一覧を出す。あわせて、開発役への依頼文に、要件が求めていないのに決まりや既存のテストの期待値を変えないと通らないときは、変えずに台本の側の食い違いとして報告する、と 1 文足す。判定は変えない。

## 要件
- r1: 修正ループの締めの、判定の行と次の一手の行より前に、担当のシナリオの自動のチェックのうち、修正ループを始めた時点で通っていた（通った記録があり、定義も変わっていない）ものが、`<シナリオ>/<チェック>` の形で 1 行に並ぶ。無ければ「無し」と出る
- r2: r1 とは別の行に、修正ループを始めた時点で確かめていなかった（記録が無い、または検証待ちの）のに、開発役の作業のあとの見張りで初めて通ったチェックが並ぶ。無ければ「無し」と出る
- r3: 始めた時点で落ちていて、作業のあとで通ったチェックは、r1 にも r2 にも出ない。定義が変わって検証待ちのチェックは、古い記録が「通った」でも r1 に出ない
- r4: `--json` の出力にも、r1 と r2 の一覧が別々の項目で出る
- r5: 締めの、判定の行と次の一手の行より前に、作業中のフォルダの commit していない変更のうち、前からあった文書とテストのファイルが、ファイルごとに 1 行で、足した行数と消した行数（`+<数> -<数>` の形）つきで出る。無ければ「無し」と出る
- r6: 文書は、名前が `README` で始まるファイル、台本ディレクトリの外の `.md` のファイル、`docs/` の下のファイル。テストは、`tests/`・`test/` の下のファイルと、名前に `_test.`・`.test.`・`_spec.` を含むか `test_` で始まるファイル。名前と場所で見分ける（ソースの中に書いたテストの書き換えは、fix-hints-new-and-inline で別に「ソースの中のテスト」として拾う）
- r7: 新しく足したファイル、文書でもテストでもないファイル、台本ディレクトリ（`state/` を含む）と `.kantoku/` の中のファイルは、r5 の一覧に出ない
- r8: サブモジュールの中で変わったファイルも、親のリポジトリからの場所（`Sakka/README.md` の形）で、ファイルごとに r5 の一覧に出る
- r9: `--json` の出力にも r5 の一覧が、場所・文書かテストか・足した行数・消した行数つきで出る
- r10: 出力の最後の行は今までどおり判定の行で、判定の直前は今までどおり次の一手の行（出るとき）。r1〜r9 の一覧があっても、判定は変わらない
- r11: 開発役への依頼文の「変えてはいけないもの」の節に、「シナリオの要件が求めていないのに、README や仕様書に書いてある決まり、既存のテストの期待値を変えないと通らないときは、変えずに、原因を『台本』として報告する」の 1 文が、1 つの項目として入る
- r12: Kantoku の README（英語と日本語）の修正ループの説明に、締めに出る 2 つの一覧と、文書とテストの見分けが名前と場所によること（ソースの中のテストの見分け方は fix-hints-new-and-inline）と、「判定は、台本のチェックが通ったことを言うだけで、差分の中身は見ない。merge の前に差分を読む」の 1 文が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 着手前から通っていたチェックが出る
- [auto] s1-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-fixhints1" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixhints1" && cd "$ROOT/.tmp/try-fixhints1" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "$ROOT/.tmp/try-fixhints1-out.txt"` を実行する（見本の台本の `session-handoff` は、修正ループを始める時点で、`s1-c2` に通った記録、`s2-c1` に落ちた記録、`s1-c1` に定義が変わる前の「通った」記録を持つ） → 終了コード 0 で、標準出力の最後の空でない行が `判定: merge してよい` で始まり、その直前の空でない行に `commit` と `git status` がどちらもある。それより前に、`通っていた` と `session-handoff/s1-c2` をどちらも含む行が 1 行あり、その行には `session-handoff/s2-c1` も `session-handoff/s1-c1` も無い
  - covers: r1, r3, r10
  - title: 着手前から通っていたチェックが判定より前に出て、落ちていたものは混ざらない
- [auto] s1-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-fixhints2" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixhints2" && cd "$ROOT/.tmp/try-fixhints2" && jq 'del(.checks["s1-c2"])' daihon/state/scenarios/session-handoff.json > s.json && mv s.json daihon/state/scenarios/session-handoff.json && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" > "$ROOT/.tmp/try-fixhints2-out.txt"` を実行する（写しの `s1-c2` の記録を消して、確かめていないまま修正ループに入る。`s1-c2` の再実行用スクリプトは今の定義に合っているので、作業のあとの見張りで初めて通る） → 終了コード 0 で、標準出力の最後の空でない行が `判定: merge してよい` で始まる。それより前に、`確かめていなかった` と `session-handoff/s1-c2` をどちらも含む行が 1 行あり、その行には `通っていた` も `session-handoff/s2-c1` も無い。`通っていた` を含むどの行にも `session-handoff/s1-c2` が無い
  - covers: r2, r3
  - title: 着手前に確かめていなかったチェックは、別の行に出る
- [auto] s1-c3: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-fixhints3" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixhints3" && cd "$ROOT/.tmp/try-fixhints3" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "$ROOT/.tmp/try-fixhints3.json"` と `jq -c '{passed_before, unchecked_before}' "$ROOT/.tmp/try-fixhints3.json"` を実行する → `kantoku fix` の終了コードが 0 で、`jq` の出力が `{"passed_before":["session-handoff/s1-c2"],"unchecked_before":[]}`
  - covers: r4
  - title: JSON にも、着手前の 2 つの一覧が出る

### Step 2: 開発役が変えた既存の文書とテストが出る
- [auto] s2-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-fixhints4" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixhints4" && cd "$ROOT/.tmp/try-fixhints4"` のあと、写しに前からあるファイルとして `README.md`（`# demo` と `引き継ぎ先は 1 つだけ指定できる` の 2 行）、`docs/usage.md`（1 行）、`tests/test_cli.sh`（1 行）、`src/app.sh`（1 行）を作ってから `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` を実行し、にせの開発役 `$ROOT/.tmp/try-fixhints-tools/worker.sh`（`README.md` の 2 行目を別の文に書き換え、`docs/usage.md` の末尾に 2 行足し、`tests/test_cli.sh` の行を書き換え、`src/app.sh` の行を書き換え、`tests/test_new.sh` と `fixed.txt` を新しく作る）を置いて、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $ROOT/.tmp/try-fixhints-tools/worker.sh" > "$ROOT/.tmp/try-fixhints4-out.txt"` を実行する → 終了コード 0 で、標準出力の最後の空でない行が `判定: merge してよい` で始まり、その直前の空でない行に `commit` と `git status` がどちらもある。それより前に、`README.md` と `+1` と `-1` を含む行、`docs/usage.md` と `+2` と `-0` を含む行、`tests/test_cli.sh` と `+1` と `-1` を含む行が 1 行ずつある。標準出力のどの行にも `tests/test_new.sh`・`src/app.sh`・`fixed.txt` が無い
  - covers: r5, r6, r7, r10
  - title: 書き換えた既存の README・文書・テストが行数つきで出て、新しいファイルとソースは出ない
- [auto] s2-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); S=$ROOT/.tmp/try-fixhints-sub; rm -rf "$S" "$ROOT/.tmp/try-fixhints5" && mkdir -p "$S/tests" && cd "$S" && printf '%s\n' '# tool' > README.md && printf '%s\n' 'test 1 = 1' > tests/tool_test.sh && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm sub && cp -R "$ROOT/Daihon/examples/v2" "$ROOT/.tmp/try-fixhints5" && cd "$ROOT/.tmp/try-fixhints5" && git init -q && git -c protocol.file.allow=always submodule add -q "$S" tool && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、にせの開発役 `$ROOT/.tmp/try-fixhints-tools/worker-sub.sh`（`tool/README.md` の行と `tool/tests/tool_test.sh` の行を書き換える。サブモジュールの中では commit しない）を置いて、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $ROOT/.tmp/try-fixhints-tools/worker-sub.sh" > "$ROOT/.tmp/try-fixhints5-out.txt"` を実行する（写しの中に、小さなサブモジュール `tool` を作っておく） → 終了コード 0 で、標準出力の最後の空でない行が `判定: merge してよい` で始まる。それより前に、`tool/README.md` と `+1` と `-1` を含む行と、`tool/tests/tool_test.sh` と `+1` と `-1` を含む行が 1 行ずつある
  - covers: r8
  - title: サブモジュールの中の書き換えも、親からの場所で出る
- [auto] s2-c3: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c1 と同じ準備を別の写し `$ROOT/.tmp/try-fixhints6` に作り（s2-c1 のにせの開発役をそのまま使う）、s2-c1 と同じ修正ループを `--json > "$ROOT/.tmp/try-fixhints6.json"` を付けて実行してから、`jq -c '[.changed_existing[] | {path, kind, added, removed}] | sort_by(.path)' "$ROOT/.tmp/try-fixhints6.json"` を実行する → `kantoku fix` の終了コードが 0 で、`jq` の出力が `[{"path":"README.md","kind":"doc","added":1,"removed":1},{"path":"docs/usage.md","kind":"doc","added":2,"removed":0},{"path":"tests/test_cli.sh","kind":"test","added":1,"removed":1}]`
  - covers: r9
  - title: JSON にも、変えた既存の文書とテストの一覧が出る

### Step 3: 開発役への依頼文に 1 文足す
- [auto] s3-c1: リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-fixhints7" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixhints7" && cd "$ROOT/.tmp/try-fixhints7" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base && KANTOKU_WORKER=none kantoku fix --scenario session-handoff --dry-run` のあと `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクの `## 変えてはいけないもの` の節に、`- ` で始まり、`要件`・`README`・`仕様書`・`テスト`・`台本` をどれも含む行が 1 行ある
  - covers: r11
  - title: 依頼文に、要件に無い決まりやテストの期待値は変えずに台本として報告する、の 1 文がある

### Step 4: Kantoku の README に限界を書く
- [auto] s4-c1: リポジトリのルートで `grep -n '差分の中身' Kantoku/README.ja.md`、`grep -n '着手前' Kantoku/README.ja.md`、`grep -n 'contents of the diff' Kantoku/README.md` を実行する → 3 つとも 1 行以上出る。`差分の中身` の行には `merge の前に` があり、`contents of the diff` の行には `before you merge` があって、ひらがなとカタカナが無い
  - covers: r12
  - title: Kantoku の README に、判定は差分の中身を見ないことと、着手前の一覧が書いてある

## メモ
- 2026-12-05（昼）: とりまとめ役の依頼で書いた。もとはオーナーの 3 つの言葉:
  - （12/5 8 時 50 分ごろ）「#37 で、「merge してよい」が出ても入れずに、直す前は落ちることを確かめ直したのは、とても良い判断でした。同じことに道具でも気づけるよう、Issue を 1 つお願いします。「修正ループの締めに、開発役が着手する前から通っていたチェックを出す（直しの証拠になっていないチェックに気づけるように）」。」（Issue #42）
  - （12/5 11 時ごろ）「今日の #27 の形にも気づけるよう、次の 2 つを足してください（別のシナリオに分けても構いません）。修正ループの締めに、開発役が変えた既存のテストと、README・仕様書の一覧を出す。差分を読まないと見つからなかったためです。開発役への依頼文に 1 文足す。「シナリオの要件が求めていないのに、README や仕様書に書いてある決まり、既存のテストの期待値を変えないと通らないときは、変えずに、原因を『台本』として報告する」。」
  - （同じ返事。README について）「修正ループの説明に 1 文足す。「判定は、台本のチェックが通ったことを言うだけで、差分の中身は見ない。merge の前に差分を読む」。今日の 2 回のとおり、使う人が知っておくべき限界です。」
- 3 つを 1 本にまとめた（とりまとめ役のお勧めどおり。どれも Kantoku の修正ループの締めと依頼文で、同じ修正ループで直せる）。P1 はオーナーの名指しのため。既存のシナリオのチェックの文は変えていない。
- 判定は変えない（オーナーは「出す」とだけ言っている。Issue #42 にも「判定を変えるかは未定。まず一覧を出す」と書いた）。r10 で、出力の最後の行が判定、その直前が次の一手、という今の約束を守る（recheck-before-merge の r13、recheck-base-merged、fix-cwd-and-next の r4・s2-c1、readme-own-project の s2-c3 が頼っている）。新しい行はこの 2 つより前に置く。
- 着手前の姿は 3 通り（落ちていた／通っていた／確かめていなかった）。r1 と r2 を別の行にしたのは意味が違うため（とりまとめ役のお勧めどおり）。r1 は「直す前に落ちていない」と道具が見たもの、r2 は「直す前に落ちたかどうかを道具が見ていない」もの。どちらも直しの証拠になっていない。作業のあとも通っていない確かめていなかったチェック（モデルが要るまま）は、r2 には出さない（今までどおりモデルが要るチェックの件数に入る）。
- 見本の `session-handoff` の `s1-c1` は、定義が変わる前の「通った」記録を持ち、再実行用スクリプトも古い。s1-c1 はこれが r1 に混ざらないこと（r3 の後半）も見る。s1-c2 は、写しの記録を `jq` で消して「確かめていなかった」を作る（`daihon check --reset` は `by: human` の記録を付けるので使わない）。
- 行の見分けは、言い回しで縛らず、`通っていた`・`確かめていなかった` の語と、チェックの id・ファイルの名前・`+<数> -<数>` で見る。端末の行の例（Sakka の案。作る側が変えてよい）: `開発役の着手前から通っていたチェック（直しの証拠になっていない）: session-handoff/s1-c2`、`着手前に確かめていなかったチェック（作業のあとで初めて通った）: 無し`、`開発役が変えた既存の文書とテスト（足した・消した行数）:` に続けて `  README.md +1 -1` の形で 1 ファイル 1 行。
- 当たるものが無いときに「無し」と出すのは、今の締めの「落ちるようになったチェック: 無し」などとそろえるため（Sakka の仮決め。とりまとめ役はどちらでもよいとした）。
- `--json` の項目の名前（`passed_before`・`unchecked_before`・`changed_existing`。`changed_existing` の各要素は `path`・`kind`（`doc` か `test`）・`added`・`removed`）は Sakka の仮決め。
- r5 の範囲は、作業中のフォルダの commit していない変更全部（前の修正ループの merge していない変更を含む）。merge の前に人が読む差分と同じ範囲になるため（とりまとめ役の読み。今回の開発役の分だけに絞るかは聞きたかったこと）。
- 新しく足したファイルは、r5 の一覧に出さない（Sakka の仮決め）。要件どおりの追加が多く、一覧を短く保つため。前からあったファイルに行を足しただけのもの（#27 の正しい直しの README の 2 行）は出るが、消した行数が 0 なので、書き換え（#27 の決まりの文は「1 行消して 1 行足す」）と見分けられる。
- 何を文書・テストと見るか（r6）は、とりまとめ役のお勧めをそのまま要件にした。ソースの中の単体テスト（#27 の `Sakka/src/agent.rs` の `mod tests`）は名前と場所では分からないので、今回は拾わない。開発役への 1 文（r11）と、人が差分を読むこと（README の 1 文、r12）で補い、拾えない形があることを Kantoku の README に書く（聞きたかったこと）。
- 台本ディレクトリと `.kantoku/` が r5 の一覧に出ないこと（r7 の後半）は、見本の修正ループではどちらも `.md` を書かない見込みでチェックにしにくいので、作る側が Kantoku のテストで確かめる。
- s2-c2 は、写しの中に小さなサブモジュールを作って見る（Gekidan 自身の開発では、開発役はいつもサブモジュールの中を直し、親からは ` m Sakka` の 1 行にしか見えないため）。手元のフォルダをサブモジュールに足すのに `protocol.file.allow=always` が要る。重すぎて 60 秒に収まらないと分かったら、自分で合わせずに詰まりとして報告してもらう。
- r11 の 1 文は、開発役が README や既存のテストを変えること自体を禁じない（要件が求めていれば変えてよい）。原本・台本の場所のような失格の仕組みでは止めない（とりまとめ役の読み）。開発役がこの 1 文に従って `KANTOKU_CAUSE: 台本` と報告すると、fix-stop-on-script のとおり修正ループが止まり、Sakka の仕分けに回る。置き場所は、今の「チェックと製品や原本が食い違っていたら…」の項目の近く（とりまとめ役のお勧め）。
- r12（Kantoku の README）は Sakka の仮決め。オーナーは Gekidan の README に同じ 1 文を足すことは決めたが、Kantoku の README に書くかはまだ答えていない。Sakka は前の回に「Issue #42 で修正ループの説明を触るときに一緒に書く」を勧めた。s4-c1 の英語の言い回し（`contents of the diff`・`before you merge`）は、Gekidan の README の英語の文に合わせた。
- s1-c1・s2-c1・s2-c2 の「merge してよい」までの回し方は、fix-cwd-and-next の s2-c1 と同じ（`SAMPLE_CLI_FULL=1` で落ちるようになるチェックが無い）。作業用のフォルダは `.tmp/try-fixhints*` に分け、ほかのシナリオのチェックが作るファイルに頼らない。
- 直す前の道具では、s1-c1〜s1-c3 は着手前の一覧の行・項目が無いので落ちる。s2-c1〜s2-c3 はファイルの一覧が無いので落ちる。s3-c1 は今のタスクに `README` を含む行が無いので落ちる。s4-c1 は Kantoku の README に `差分の中身` が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の出力と依頼文の直し。git は手元の道具で `third-party-app` に数えない）。先行調査は作らない。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s1-c1〜s1-c3・s2-c1〜s2-c3 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、`session-handoff` を強いモデルなしで回す修正ループは、この検証待ちのせいで「merge しない」になり、期待が成り立たなくなるため。期待は変えていないので、直す前の道具でも直したあとの道具でも通る（s1-c1 の「その行に `session-handoff/s1-c1` が無い」もそのまま成り立つ）。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-05: 着手前から通っていたチェックと、変えた既存の文書・テストの一覧、依頼文の 1 文の確かめを書いた
- 2026-12-05: ソースの中のテストは別のシナリオで拾うので、要件の文をそれに合わせた
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
