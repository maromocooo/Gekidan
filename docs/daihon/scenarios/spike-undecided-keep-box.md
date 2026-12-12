---
id: spike-undecided-keep-box
---

## 概要
合格条件が「人が実機で見る」だけの先行調査では、強いモデルは試作の箱と人が見る手順を作っても、自分では見られないので「決められず」と答える。それが正しい答えなのに、いまは決められなかった回の試作の箱が作業中のフォルダに戻らず、人は試すものが無い（Gekidan の Issue #94。3 本続けてそうなった）。
オーナーの言葉（12/11、とりまとめ役が取り次いだもの）「4: (a) と (c) でお願いします。(b) は、しません。」（(a) は「道具を直す（『決められず』でも箱を残す。Gekidan の行にする）」、(c) は「文書は、とりまとめ役が読んで、事実として Sakka に渡す」、(b) は「先行調査のモデルに、決めた文書のサイトだけ読む許可を付ける」）
この行では、決められなかった回も試作の箱を作業中のフォルダに残し、箱の場所と、人が箱を見て自分で結果を記録するやり方を出す。結果は今までどおり記録しない（記録するのは、箱を見た人）。箱が残ったことが、終わり方でも分かるようにする。

## 要件
- r1: `kantoku spike run` で強いモデルが決められなかった（`undecided`）とき、強いモデルが写しの中に試作の箱 `prototypes/<id>/` を作っていれば、結果を記録したときと同じく、その箱を作業中のフォルダに写し戻す。先行調査の結果（`<台本>/state/spikes/<id>.json`）は記録せず、発見も知らせも置かない（先行調査は未決のまま）
- r2: 箱を残したときの締めの文に、決められなかったことと結果を記録していないこと、強いモデルの根拠の行、残した箱の場所、人が箱を見て自分の端末で記録するコマンド（`daihon check spike <id> --go|--conditional <条件>|--no-go --reason <根拠>` に箱の場所を `--box` で付けたもの）が出て、終了コードは 0。箱が無いときは、今までどおり終了コード 1 で、締めの文に `試作の箱はありません` が出る
- r3: `--json` の出力は、`outcome` が `undecided` のまま、`box`（残した箱のパス。無ければ `null`）と `next`（人が記録するコマンドの並び。箱が無ければ空）を持つ。箱を残したときは `commit` も持つ（形は spike-run-commit の r7 と同じ）
- r4: `.daihon.toml` の `[commit]` の表に `spikes = true` があるプロジェクトでは、残した箱の中のファイルだけを、spike-run-commit と同じ決まり（いま checkout されているブランチに、名義はその機械の git の設定、無視に当たるファイルは入れない、ほかの積んだもの・変更は巻き込まない、push しない、修正ループが回っているあいだやブランチでないときは commit しない、失敗しても index と作業中のフォルダを元のまま残す）で commit する。commit の文の題名に `kantoku spike run <id>` と `undecided` がある。台本ディレクトリのファイルは commit に入らない。設定が無効のときと commit しない・できないときは、spike-run-commit の r4 と同じく、理由と自分で commit するコマンドを出す
- r5: 強いモデルが写しで台本ディレクトリを変えたときは、決められなかった回でも今までどおり結果を使わず、箱も作業中のフォルダに持ち込まない（終了コードと文は今までどおり）
- r6: 強いモデルが写しで試作の箱の外のファイルを変えたときは、決められなかった回でも、結果を記録したときと同じく、それを作業中のフォルダに持ち込まず、締めの文に `試作の箱の外のファイルが変わりました（戻していません）` とその場所を出す
- r7: Kantoku の README（英語と日本語）の `kantoku spike run` の説明に、決められなかったときも試作の箱が残ること、結果は記録されず人が箱を見て `daihon check spike` で記録すること、設定が有効なら箱だけが commit されること（題名に `undecided`）が書かれている。英語の README のコードブロックの外にひらがなとカタカナを書かない
- r8: 作る側への決まり: 前からあるテストのコード（`tests/` の下のファイル、`#[cfg(test)]` の `mod` の中、`#[test]` の関数の中）の行を、消さない・書き換えない（この行では、オーナーはどの行の書き換えも認めていない）。新しい動きは新しいテストで確かめる。前からあるテストが作っている値の型を変えずに済む作りにする（たとえば `SpikeWrites` の `state_file` は `String` のままにして、決められなかった回は別の口〔別の関数や別の欄〕で扱う。形は作る側が決める）。守りとして example-deadline-steady の s2-c3 と script-start-busy-retry の s3-c2 も見るが、この行の開発役に作り直しを渡すため、この行のチェック（s4-c1）でも見る

## ステップ

### Step 1: 決められなかった回も、試作の箱が残る
- [auto] s1-c1: リポジトリのルートで spike-run-commit の s1-c1 の準備 S（`spikes = true` のある写しと、偽の強いモデル `$D/fake.sh`）をする。`echo x > notes.txt && git add notes.txt && echo edit >> memo.txt` で index に積んだファイルと commit していない変更を作り、`ls daihon/state/findings | wc -l > "$D/nf.txt"` で発見の数を控えてから、`FAKE_RESULT=undecided kantoku spike run global-hotkey --force > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-list --count HEAD`・`git log -1 --format=%s`・`git show --name-only --format= HEAD`・`git status --porcelain`・`git rev-parse --short=7 HEAD`・`ls daihon/state/spikes/global-hotkey.json; echo "ls=$?"`・`ls daihon/state/findings | wc -l` を実行する → `exit=0`。commit の数が 2。HEAD の題名に `kantoku spike run global-hotkey` と `undecided` がある。HEAD の commit のファイルは `prototypes/global-hotkey/.gitignore` と `prototypes/global-hotkey/README.md` の 2 つだけで、`daihon/` で始まるものと `out/` の下のものは無い。`git status --porcelain` に `A  notes.txt` と ` M memo.txt` の行があり、`daihon/` と `prototypes/` で始まるパスの行は無い。`ls=` のあとが 0 でない。発見の数が `nf.txt` と同じ。`out.txt` に `記録していません`・`prototypes/global-hotkey/`・`daihon check spike global-hotkey`・`--box` と、HEAD の commit の先頭 7 文字がある
  - covers: r1, r2, r4
  - title: 決められなかった回も箱が残り、設定があれば箱だけが commit される
- [auto] s1-c2: リポジトリのルートで、準備 S から `printf` で設定を足す所を除いた準備（設定なし）をし、`FAKE_RESULT=undecided kantoku spike run global-hotkey --force --json > "$D/out.json"; echo "exit=$?"` を実行して、`jq -r .outcome "$D/out.json"`・`jq -r .box "$D/out.json"`・`jq -r '.next | join(" ")' "$D/out.json"`・`jq -c .commit "$D/out.json"`・`git rev-list --count HEAD`・`git status --porcelain`・`ls prototypes/global-hotkey/README.md; echo "ls=$?"`・`daihon status` を実行する → `exit=0`。`outcome` が `undecided`、`box` が `prototypes/global-hotkey/`、`next` に `daihon check spike global-hotkey` と `--box` がある。`commit` の `made` が `false`、`command` に `git commit` と `prototypes/global-hotkey/` がある。commit の数が 1 のまま。`git status --porcelain` に `prototypes/` を含む行がある。`ls=0`。`daihon status` で `global-hotkey` が「未決」のまま
  - covers: r1, r3, r4
  - title: 設定が無ければ箱は作業中のフォルダに残り、記録と commit のコマンドが返る

### Step 2: 箱が無いとき・持ち込まないものは、今までどおり
- [auto] s2-c1: リポジトリのルートで準備 S をし、偽の強いモデルを、標準入力を読み捨てて `KANTOKU_SPIKE_RESULT: undecided` と `KANTOKU_SPIKE_EVIDENCE: 見られないので決められない` の 2 行だけを出し、ファイルを何も書かないもの `$D/fake-nobox.sh` に替える。`git rev-parse HEAD > "$D/head.txt"` のあと、`KANTOKU_STRONG_MODEL="cmd:sh $D/fake-nobox.sh" kantoku spike run global-hotkey --force > "$D/out.txt" 2>&1; echo "exit=$?"` と、同じ偽物で `--json` を付けた `> "$D/out.json"` を実行し、`git rev-parse HEAD`・`git diff --cached --name-only`・`ls prototypes/global-hotkey; echo "ls=$?"`・`jq -r .box "$D/out.json"` を実行する → 1 回目の `exit=1`。`out.txt` に `記録していません` と `試作の箱はありません` がある。HEAD が `head.txt` と同じ。`git diff --cached --name-only` の出力が空。`ls=` のあとが 0 でない。`jq` の出力が `null`
  - covers: r2, r3
  - title: 箱を作らずに決められなかったときは、今までどおり失敗で終わり、箱が無いと分かる
- [auto] s2-c2: リポジトリのルートで準備 S をし、偽の強いモデルを、準備 S の偽物の動きに加えて `daihon/spec.md` の末尾に 1 行足すもの `$D/fake-script.sh` に替える。`git rev-parse HEAD > "$D/head.txt"` のあと、`FAKE_RESULT=undecided KANTOKU_STRONG_MODEL="cmd:sh $D/fake-script.sh" kantoku spike run global-hotkey --force > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-parse HEAD`・`git status --porcelain`・`ls prototypes/global-hotkey; echo "ls=$?"` を実行する → `exit=` のあとが 0 でない。`out.txt` に `台本ディレクトリを変えた` がある。HEAD が `head.txt` と同じ。`git status --porcelain` に `daihon/` と `prototypes/` で始まるパスの行が無い。`ls=` のあとが 0 でない
  - covers: r5
  - title: 強いモデルが台本を変えた回は、決められなくても箱を持ち込まない
- [auto] s2-c3: リポジトリのルートで、準備 S から設定を足す所を除いた準備をし、偽の強いモデルを、準備 S の偽物の動きに加えて、今いるフォルダの直下に `outside.txt` を書くもの `$D/fake-outside.sh` に替える。`FAKE_RESULT=undecided KANTOKU_STRONG_MODEL="cmd:sh $D/fake-outside.sh" kantoku spike run global-hotkey --force > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`ls outside.txt; echo "lo=$?"`・`ls prototypes/global-hotkey/README.md; echo "lb=$?"` を実行する → `exit=0`。`lo=` のあとが 0 でなく、`lb=0`。`out.txt` に `試作の箱の外のファイルが変わりました（戻していません）` と `outside.txt` がある
  - covers: r6
  - title: 決められなかった回も、箱の外の変更は持ち込まず、そのことを出す

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも、`kantoku spike run` を含む段落のどれかに `undecided` と `daihon check spike` と `prototypes/` がある。`Kantoku/README.md` のコードブロック（行頭のバッククォート 3 つで囲まれた所）の外に、ひらがなとカタカナが 1 文字も無い
  - covers: r7
  - title: 決められなかったときも箱が残ることが、Kantoku の README にある

### Step 4: 前からあるテストの行が残っている
- [auto] s4-c1: リポジトリのルートで `git -C Kantoku diff --no-renames ee302b1 -- crates` を読み（作業中のフォルダの、まだ commit していない変更も比べる）、消えた行（`-` で始まる行）のうち、ee302b1 のファイルでテストのコードに当たる行を数える。テストのコードとは、`tests/` の下の `.rs` のファイルの行と、ほかの `.rs` のファイルの `#[cfg(test)]` の付いた `mod` の中の行と `#[test]` の付いた関数の中の行。書き換えた行は、消えた行と足した行の組として数える → テストのコードで消えた行が 0 行（足した行はいくつあってもよい。製品のコードの行の変化は見ない。ただし、オーナーが kantoku-prompt-not-arg の Q-e で名指しで認めた、偽のエージェントが頼みを読む 8 行の書き換えは数えない。8 行とは、`crates/kantoku-core/tests/common/e2e.rs`・`crates/kantoku-core/tests/parallel_parts.rs`・`crates/kantoku-core/tests/clarify_and_notify.rs` で消えた行が `for a in "$@"; do last="$a"; done` か `prompt="${{last#--print=}}"` のもの（前後の空白を除いて比べる）と、`crates/kantoku-core/tests/phase1_capabilities.rs` で消えた行が `let worker_script = r##"for a in "$@"; do last="$a"; done` か `prompt="${last#--print=}"` のもの。どれも、そのファイルで 1 回だけ数えない。ほかの行は今までどおり数える）
  - covers: r8
  - title: Kantoku の前からあるテストの行が、1 行も消えず書き換わっていない

## メモ
- 2026-12-11（1 時台。とりまとめ役の依頼で行と詳細を書いた）。オーナーの言葉は上の概要にそのまま写した（本人の言葉を、とりまとめ役が取り次いだもの）。Gekidan の Issue #94 に同じ事実がある。(c)（文書はとりまとめ役が読んで事実として Sakka に渡す）は運用の決まりで、道具の直しは無いので、この行に要件として入れていない。(b) はしない（オーナー）。
- 事実（とりまとめ役が確かめたもの）: 強いモデルは写しの中で箱を作ったあと、`KANTOKU_SPIKE_RESULT: undecided`（合格条件は全部 `untested`）と答えた。見られないので、正しい答え。いまの `kantoku spike run` は「強いモデルは決められませんでした（記録していません）」と出して終了コード 1 で終わり、箱を写し戻さない（`crates/kantoku-core/src/agent_runs/spike.rs` の `run_spike` で、結果が無いとき、箱を写し戻す所より前で返る。Sakka もコードを読んで確かめた）。同じ日、Gekidan の先行調査 investigator-user-memory も決められずに終わり、箱が残らなかった。
- 決めたこと（とりまとめ役から「決めてほしい」と任されたもの。Sakka の判断）:
  - **Issue の 2 つの案のうち、1 つめ**（決められなくても箱を写し戻して場所を出す。結果は記録しない）にした。オーナーの (a) の言葉「『決められず』でも箱を残す」がこれに当たる。2 つめ（カードで「人が見る」合格条件を言えるようにして、待っているものの一覧に出す）は、形式の仕様（Daihon）の直しになり、オーナーの言葉より広いので入れていない。人が見る先行調査が待っているものの一覧に出ないことは、残したこと。
  - **commit する**（設定が有効なプロジェクトだけ。r4）。しないと、デーモンだけが回すプロジェクトでは、残った箱を「commit していない変更」と見て、だれかが commit するまで何も回さない（spike-run-commit を作った理由の Issue #77 と同じ）。入れるのは箱だけで、結果も発見も無いので台本ディレクトリは入らない。題名に `undecided` を入れて、結果の commit と見分けられるようにした。設定が無いプロジェクト（Gekidan 自身）では commit しない。
  - **台本ディレクトリを変えていないことの確かめと、箱の外の扱いは今までどおり**（r5・r6）。台本ディレクトリを変えた回は箱ごと捨てる（その変更は作業中のフォルダに来ない）。箱の外の変更は持ち込まず、結果を記録したときと同じ言い回しで締めに出す。
  - **終了コード**: 箱を残したら 0、箱が無ければ今までどおり 1（r2）。箱を残した回は、頼んだこと（箱と人が見る手順を作る）が済んで人の番になったので、失敗として終わらせない。結果を記録していないことは文と `--json` の `outcome`（`undecided`）で分かる。デーモンは `kantoku spike run` を回さないので、終了コードを見ている所は手で打つ人だけ（Sakka が `run_spike` を呼ぶ所を探して確かめた事実）。
  - 箱を残したときも、発見（`spike-result`）と知らせは置かない（r1）。結果が出ていないので、相談の材料が無い。人は締めの文で次にすることを読む。
- 前からある行とのつながり（Sakka が確かめた事実）:
  - spike-run-commit の r6（決められなかったら commit しない）と s3-c1 は、この行と食い違うので、同じ回に直した: r6 を「結果も発見も commit しない。決められなかった回の箱はこの行のとおり」に、s3-c1 の期待を「HEAD が同じ」から「台本ディレクトリを含む commit が無い」に直した（直す前の道具でも直したあとの道具でも通る）。直した s3-c1 は検証待ちに戻る。
  - Kantoku の README の英語版には、今「When no result is recorded (undecided, …), nothing is committed.」があり、直すときに書き換えが要る（r7）。
  - watch-while-editing の s4-c1 は、結果を記録した回の出力に「試作の箱の外のファイルが変わりました」が無いことを見るもので、決められなかった回は打たないので重ならない。
  - spike-first・spike-overdue・new-spike-commit のチェックは、決められなかった回を打たないので変わらない。
- チェックの作り方: 本物のモデルは呼ばない（`KANTOKU_STRONG_MODEL` に `cmd:` の偽の強いモデル。spike-run-commit の準備 S をそのまま使う。準備 S の偽物は `FAKE_RESULT=undecided` で `KANTOKU_SPIKE_RESULT: undecided` と根拠の行を出す）。名義と `KANTOKU_STATE_DIR`・`KANTOKU_DB_PATH` は一時の値（準備 S）。チェックは Gekidan のリポジトリの外（`mktemp -d`）で打つ。
- 直す前の道具で落ちるか: s1-c1・s1-c2 は箱が作業中のフォルダに来ず、終了コードが 1 なので落ちる。s2-c1 は `試作の箱はありません` が直す前の文に無く、`--json` に `box` も無いので落ちる。s2-c3 は箱が来ず、締めの文も無いので落ちる。s3-c1 は README に当たる文が無いので落ちる。**s2-c2 は直す前でも通る守りのチェック**（台本を変えた回の今までの扱いを守るため）。
- リスクフラグの条件にはどれも当たらない（手元の git と台本だけ。偽の強いモデルで確かめ、外のサービスに頼らない）。P2 は、とりまとめ役の「急がない」に合わせた（人が見る先行調査は今は手で箱を作り直せば進められる）。
- 前提（after）: spike-run-commit（同じ commit の決まりに合わせ、その r6 を直したため）と watch-while-editing（写しから箱を写し戻す口）。どちらも通っている。v0.2.1 には入れない。
- 2026-12-11（6 時台。とりまとめ役の依頼。事実だけを受けた。質問は増やさない、守りのチェックは直さない、という依頼のとおりにした）: r8（前からあるテストの行を書き換えない作り方）を足した。チェックと要件 r1〜r7 は変えていない。
  - **1 回めの修正ループで起きたこと**（とりまとめ役が伝えた事実）: 担当のチェックは 6/6 で通った。Kantoku を作り直して判定を出し直すと「merge しない」で、入れていない。開発役は `SpikeWrites` の `state_file` を `String` から `Option<String>` に変えた（決められなかった回は結果を記録しないので、状態のファイルが無いため）。そのため、前からあるテスト `manual_command_names_the_paths_and_git_commit`（Kantoku の `crates/kantoku-core/src/agent_runs/spike_commit.rs` の中）で、テスト用の値を作る 1 行が `state_file: "daihon/state/spikes/x.json".into(),` から `state_file: Some("daihon/state/spikes/x.json".into()),` に変わった。`assert` の行は消えても変わってもおらず、テストの名前も全部残っている。
  - 落ちた守りは 2 つ: example-deadline-steady の s2-c3（前からあるテストのコードの行が、日付の値を変えただけではない形で書き換わった）と、script-start-busy-retry の s3-c2（同じテストの中の行を書き換えた）。どちらも文のとおりに働いている。前からあるテストの書き換えは行ごとにオーナーが決めること（12/10 に認めたのは Sakka の 2 本だけ）で、この行は認められていない。オーナーは端末の前にいない。守りの 2 つは直していない。
  - **作業中のフォルダには、1 回めの直し（Kantoku の 6 つのファイル）が commit されずに残っている**。回し直すと、開発役はそれを元に作り直す。作り直すときは、`state_file` の型の変更を元に戻し（前からあるテストの行が元の形に戻る）、決められなかった回を別の口で扱う形にする（r8）。1 回めの直しのほかの部分は、r8 に当たらなければ使ってよい。
  - チェックを足さなかったわけ: 守りの 2 つがもう見ているので、同じことを二重に見ない（依頼のとおり）。そのため r8 はこの行のどのチェックにも覆われず、形式チェックで `V2-REQ-UNCOVERED` の警告が 1 つ出る（意図したもの）。→ 7 時台に s4-c1 を足したので、この警告は出なくなった（下）。
- 2026-12-11（7 時台。とりまとめ役の依頼。事実だけを受けた。質問は増やさない、守りの 2 つ〔example-deadline-steady の s2-c3、script-start-busy-retry の s3-c2〕は直さない、という依頼のとおりにした）: r8 を覆うチェック s4-c1 を足し、r8 の「この行にはチェックを足さない」の文を直した（要件の中身は変えていない）。
  - **起きたこと**（とりまとめ役が伝えた事実）: r8 を足したあと修正ループを回し直したが、担当のチェック 6 つがもう全部通っていたので、修正ループは「直すものが無い」として開発役を呼ばず、見張り直しと判定に進んだ。判定は前と同じ「merge しない」（守りの 2 つが同じ行で落ちた）。作業中のフォルダは 1 回めの直しのまま。つまり、この行に今落ちるチェックが無いと、開発役に作り直しが渡らない。
  - **守りの 2 つと同じことを見るが、狙いが違う**: 守りはどの行の修正ループでも働く門（merge させない）。s4-c1 は、この行の修正ループで開発役に作り直しを渡すためのもの（落ちるチェックがあれば開発役が呼ばれる）。二重に見ることは承知のうえ。
  - 見る範囲: Kantoku の `crates` 全体の `.rs` のテストのコード（r8 は「前からあるテストのコード」全部が対象なので、名指しの 2 つのファイル〔`crates/kantoku-core/src/agent_runs/spike_commit.rs`・`crates/kantoku-cli/tests/agent_runs_cli.rs`〕に絞らなかった）。比べる元は、とりまとめ役が伝えた Kantoku の `dev` の先頭 ee302b1。script-start-busy-retry の直しや期限の日付の書き換えは ee302b1 より前に入っているので、守りの 2 つのような除外は要らない。`--no-renames` で、名前を変えたファイルは元のファイルの行が消えたと数える。
  - **直す前（今の作業中のフォルダ）で落ちるか**: 落ちる。1 回めの直しで、`spike_commit.rs` のテスト `manual_command_names_the_paths_and_git_commit` の中の `state_file: "daihon/state/spikes/x.json".into(),` が消えた行に数えられる（とりまとめ役が伝えた事実から。Sakka は Kantoku の差分を打って確かめていない）。r8 のとおり `state_file` を `String` に戻して作り直せば、その行は元の形に戻り、通る。
  - 3 回めの修正ループは、このチェックが入ってから回す（とりまとめ役）。
  - 比べる元の commit を決めているので、のちに別の行でオーナーが Kantoku のテストの書き換えを認めると、このチェックは落ちるようになる。そのときはこの行の比べる元を直す（守りの 2 つと同じ事情）。
- 2026-12-12（17 時台。とりまとめ役の依頼。オーナーの答えを、とりまとめ役が取り次いだもの）: s4-c1 に、kantoku-prompt-not-arg の Q-e でオーナーが認めた 8 行（Kantoku の `crates/kantoku-core/tests/` の `common/e2e.rs`・`parallel_parts.rs`・`clarify_and_notify.rs`・`phase1_capabilities.rs` の、偽のエージェントが頼みを最後の引数から読む 2 行ずつ）だけを、ファイルと行の中身で名指しして通す例外を足した。オーナーの言葉:「1 にします（偽のエージェントの読み方だけを変える。4 ファイルの 8 行。assert の行は変えない。守りのチェックには、この 8 行だけの名指しの例外）。」認めたのはこの 8 行かぎり。チェックは外さず、比べる元の commit も変えず、ほかの行の消し・書き換えは今までどおり落とす。代わりに足した行は kantoku-prompt-not-arg の s2-c3 が見る。定義が変わったので検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-11: 決められなかった回も試作の箱を残す確かめを書いた
- 2026-12-11: 前からあるテストの行を書き換えない作り方を決まりとして足した
- 2026-12-11: 前からあるテストの行が残っていることの確かめを足した
- 2026-12-12: 偽のエージェントが頼みを読む 8 行だけ、テストの書き換えとして通すようにした
