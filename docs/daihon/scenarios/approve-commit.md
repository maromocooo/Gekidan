---
id: approve-commit
---

## 概要
デーモンだけが回すプロジェクトでは、人がペルソナを承認して書かれた承認の記録を、だれも commit しない（Issue #69）。デーモンは自分が回した分しか commit せず、Sakka は台本の中身しか commit しないので、承認の記録はいつまでも作業中のフォルダに残り、ほかの場所に clone するとペルソナが未承認と出る。
この行では、台本の設定で有効にしたプロジェクトに限って、承認を書いたその場で、承認した人の機械と名義で、承認の記録のファイルだけを commit するようにする。ほかのファイルは巻き込まない。commit しない・できないときは、承認は今までどおり記録し、commit しなかったことと、自分で打つコマンドを出す。承認そのものは失敗にしない。
設定の無いプロジェクト（Gekidan 自身のように、状態を人やとりまとめ役がまとめて commit しているもの）の動きは変えない。直すのは Daihon の CLI だけで、Kantoku と Sakka が使う共通の部品は変えない。

## 要件
- r1: `.daihon.toml` に `[commit]` の表の `approvals = true` があるプロジェクトでは、`daihon approve persona <id>` が承認を記録したあと、台本の `state/approvals.json` だけを、いま checkout されているブランチに commit する。index に積んであるほかのファイルや、commit していないほかの変更は commit に入れず、そのまま残す。ファイルがまだ git に無いとき（最初の承認）も同じように入れる
- r2: commit の名義はその機械の git の設定のまま（承認した人）。commit の文の題名に `daihon approve persona <id>` があり、人が承認した記録だと分かる。push はしない。出力に、作った commit の id と承認の記録のパスが出る
- r3: 設定が無い（既定）・`false`・真偽値でない値のときは commit しない。真偽値でない値でも、ほかのコマンドは今までどおり動く
- r4: commit しない・できないとき（設定が無効、git のリポジトリの中でない、承認の記録が `.gitignore` に当たる、HEAD がブランチを指していない、git の名義が無くて commit に失敗した）は、承認を今までどおり記録して終了コード 0 で終わり、commit しなかったことと、自分で commit するコマンド（承認の記録のパスと `git commit` を含む）を出す。commit を試して失敗したときに、index や作業中のフォルダをほかの形に変えたまま残さない
- r5: 修正ループが回っているあいだ（リポジトリのルートにデーモンの印 `.kantoku/auto-fix-running.json` があってその `pid` のプロセスが動いている、または Kantoku の修正ループの錠 `.kantoku/fix/running.lock` がほかのプロセスに握られている）は commit せず、r4 と同じく承認だけ記録して、回し終わってから打つコマンドを出す。デーモンの印が古い（`pid` のプロセスが動いていない）ときは回していないとみなして commit する
- r6: 目印 `DAIHON_AGENT` があるときは、設定が有効でも今までどおり断り、承認の記録も git も変えない
- r7: 承認の記録を commit する処理は Daihon の CLI の側（`Daihon/src/approve_commit.rs`）に置き、共通の部品 `crates/daihon-core` には置かない。設定の書き方は Daihon の README（英語と日本語）に書く。英語の README のコードブロックの外にひらがなとカタカナを書かない

## ステップ

### Step 1: 設定が有効なら、承認の記録だけがその場で commit される
- [auto] s1-c1: 始めに環境変数 `DAIHON_AGENT` が空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); cp -R "$ROOT/Daihon/examples/v2" "$D/app" && cd "$D/app" && printf '\n[commit]\napprovals = true\n' >> .daihon.toml && git init -q -b dev && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base; export PATH="$ROOT/.tools/bin:$PATH" GIT_AUTHOR_NAME=approver GIT_AUTHOR_EMAIL=approver@example.invalid GIT_COMMITTER_NAME=approver GIT_COMMITTER_EMAIL=approver@example.invalid`（以下「準備 A」）のあと、`echo x > notes.txt && git add notes.txt && printf 'memo\n' >> daihon/triage.md` で index に積んだファイルと commit していない変更を作ってから、`daihon approve persona two-machine-dev > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-list --count HEAD`・`git log -1 --format='%an|%s'`・`git show --name-only --format= HEAD`・`git status --porcelain`・`git rev-parse --short=7 HEAD`・`daihon status` を実行する → `exit=0`。commit の数が 2。HEAD の名義が `approver` で、題名に `daihon approve persona two-machine-dev` がある。HEAD の commit のファイルは `daihon/state/approvals.json` の 1 つだけ。`git status --porcelain` に `A  notes.txt` と ` M daihon/triage.md` の行があり、`daihon/state/approvals.json` の行は無い。`out.txt` に HEAD の commit の先頭 7 文字と `daihon/state/approvals.json` がある。`daihon status` で `two-machine-dev` が「承認済み」
  - covers: r1, r2
  - title: 設定が有効なら、承認の記録だけがその場で commit され、ほかの変更は残る
- [auto] s1-c2: s1-c1 と同じく、始めに `DAIHON_AGENT` が空でないかを確かめ、空でなければ目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま終了コード 77 で終わる。空のときだけ、準備 A の `git add -A` の前に `rm daihon/state/approvals.json` を足した準備（承認の記録がまだ git に無い状態）をしてから、`daihon approve persona solo-dev > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git ls-files daihon/state/approvals.json`・`git show --name-only --format= HEAD`・`git status --porcelain`・`git branch --show-current` を実行する → `exit=0`。`git ls-files` の出力が `daihon/state/approvals.json`。HEAD の commit のファイルは `daihon/state/approvals.json` の 1 つだけ。`git status --porcelain` の出力が空。ブランチが `dev`
  - covers: r1
  - title: 最初の承認で、まだ git に無い承認の記録も commit に入る

### Step 2: commit しない・できないときは、承認だけ記録してコマンドを出す
- [auto] s2-c1: s1-c1 と同じく、始めに `DAIHON_AGENT` が空でないかを確かめ、空でなければ目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま終了コード 77 で終わる。空のときだけ、次の 2 つをそれぞれ別の準備で行う: (a) 準備 A から `printf` で設定を足す所を除いた準備（設定なし）、(b) 準備 A の `approvals = true` を `approvals = "yes"` にした準備。どちらでも `daihon approve persona two-machine-dev > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-list --count HEAD`・`git status --porcelain`・`daihon status; echo "st=$?"` を実行する → (a)(b) とも `exit=0`、commit の数が 1 のまま、`git status --porcelain` に `daihon/state/approvals.json` の行があり、`st=0` で `two-machine-dev` が「承認済み」。`out.txt` に `daihon/state/approvals.json` と `git commit` がある
  - covers: r3, r4
  - title: 設定が無い・値が違うときは commit せず、承認は記録されてコマンドが出る
- [auto] s2-c2: s1-c1 と同じく、始めに `DAIHON_AGENT` が空でないかを確かめ、空でなければ目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま終了コード 77 で終わる。空のときだけ、次の 3 つをそれぞれ別の準備で行う: (a) 準備 A から `git init` 以降の git の操作を除いた準備（git のリポジトリでない。`$D` は mktemp の場所なので、上のフォルダにもリポジトリは無い）、(b) 準備 A のあとで `printf 'daihon/state/approvals.json\n' > .gitignore && git add .gitignore && git -c user.name=t -c user.email=t@example.invalid commit -qm ignore && git rm -q --cached daihon/state/approvals.json && git -c user.name=t -c user.email=t@example.invalid commit -qm untrack`（承認の記録が `.gitignore` に当たる）、(c) 準備 A のあとで `git checkout -q --detach`（HEAD がブランチを指していない）。どれでも `daihon approve persona two-machine-dev > "$D/out.txt" 2>&1; echo "exit=$?"` と `daihon status` を実行し、(b)(c) では前後の `git rev-parse HEAD` と `git status --porcelain` を比べる → 3 つとも `exit=0` で、`two-machine-dev` が「承認済み」、`out.txt` に `daihon/state/approvals.json` と `commit` がある。(b)(c) では HEAD が変わらず、(b) の `git status --porcelain` は前後で同じ（承認の記録が `git add -f` で積まれていない）
  - covers: r4
  - title: git の外・.gitignore に当たる・ブランチでないときは、commit せずに承認だけ残る
- [auto] s2-c3: s1-c1 と同じく、始めに `DAIHON_AGENT` が空でないかを確かめ、空でなければ目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま終了コード 77 で終わる。空のときだけ、準備 A から名義の `export` を除いた準備をし、`GIT_AUTHOR_NAME` などの 4 つと `EMAIL` を `unset` して、`git config user.useConfigOnly true; : > "$D/empty-gitconfig"; export GIT_CONFIG_GLOBAL="$D/empty-gitconfig" GIT_CONFIG_NOSYSTEM=1` で git の名義が無い状態にしてから、`git status --porcelain > "$D/before.txt"` のあと `daihon approve persona two-machine-dev > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-list --count HEAD` と `git diff --cached --name-only` と `daihon status` を実行する → `exit=0`、commit の数が 1 のまま、`git diff --cached --name-only` の出力が空（承認の記録が index に積まれたまま残っていない）、`two-machine-dev` が「承認済み」。`out.txt` に `git config` と `git commit` と `daihon/state/approvals.json` がある
  - covers: r2, r4
  - title: git の名義が無くて commit できなくても、承認は残り、index は元のまま
- [auto] s2-c4: s1-c1 と同じく、始めに `DAIHON_AGENT` が空でないかを確かめ、空でなければ目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま終了コード 77 で終わる。空のときだけ、準備 A のあと `mkdir -p .kantoku && printf '{"pid":%s,"scenario":"x","started_at":"2026-12-08T00:00:00+09:00","ends_by":"2099-01-01T00:00:00+09:00"}\n' $$ > .kantoku/auto-fix-running.json` で、動いているプロセス（このシェル）の印を置いてから `daihon approve persona two-machine-dev > "$D/out1.txt" 2>&1; echo "exit1=$?"` と `git rev-list --count HEAD` を実行する。続けて `sh -c 'exit 0' & wait $!; DEAD=$!` で終わったプロセスの番号を取り、印の `pid` をその番号に書き換えてから `daihon approve persona two-machine-dev > "$D/out2.txt" 2>&1; echo "exit2=$?"` と `git rev-list --count HEAD`・`git show --name-only --format= HEAD` を実行する → `exit1=0` で、1 回目のあとの commit の数は 1 のまま、`out1.txt` に `kantoku` と `git commit` と `daihon/state/approvals.json` がある。`exit2=0` で、2 回目のあとの commit の数は 2、HEAD の commit のファイルは `daihon/state/approvals.json` の 1 つだけ
  - covers: r5
  - title: デーモンが修正ループを回しているあいだは commit せず、印が古ければ commit する

### Step 3: 前からの約束を崩さない
- [auto] s3-c1: リポジトリのルートで準備 A をし、`git rev-parse HEAD > "$D/head.txt"; cp daihon/state/approvals.json "$D/appr.json"` のあと `DAIHON_AGENT=caller-x daihon approve persona two-machine-dev > "$D/out.txt" 2>&1; echo "exit=$?"` を実行する（目印を自分で付けて打つので、どの環境でも打てる）→ `exit=` のあとが 0 でなく、`out.txt` に `DAIHON_AGENT` がある。`git rev-parse HEAD` が `head.txt` と同じで、`daihon/state/approvals.json` が `appr.json` と同じ（`cmp` で差が無い）
  - covers: r6
  - title: 目印があると、設定が有効でも承認も commit もしない
- [auto] s3-c2: リポジトリのルートで、`grep -c 'fn commit_approval' Daihon/src/approve_commit.rs; echo "cli=$?"` と `grep -rln -e 'commit_approval' -e 'approve_commit' Daihon/crates/daihon-core; echo "core=$?"` を実行し、`Daihon/README.md` と `Daihon/README.ja.md` を読む → 1 つ目は 1 以上の数を出して `cli=0`。2 つ目は 1 行も出さずに `core=1`。どちらの README にも `[commit]`・`approvals = true`・`daihon approve` がある。`Daihon/README.md` のコードブロック（行頭のバッククォート 3 つで囲まれた所）の外に、ひらがなとカタカナが 1 文字も無い
  - covers: r7
  - title: commit の処理は daihon の CLI の側にあり、設定の書き方が Daihon の README にある

## メモ
- 2026-12-08（7 回目。とりまとめ役の依頼）: tag v0.2.0 のあとの直し（オーナーの順の 5、Issue #69）。オーナーの言葉は 12/8 未明の README の文（「承認の記録 daihon/state/approvals.json は、いまは道具が commit しないので、自分で commit すること（#69）」）と、12/8 朝の「順の 3〜9: 案のとおりでかまいません」（案は「#69: 承認の記録 approvals.json を道具が commit する（README の『自分で commit する』が消せる）」）。ここで「代理の答え」と書いたものは、とりまとめ役の読み（オーナーの言葉ではない）。
- だれが commit するか（`daihon approve` 自身がその場で、承認の記録のファイルだけ）は代理の答えのお勧めで仮に決めた（聞きたかったこと）。理由は代理の答えのまま: 承認した人の機械と名義で承認した時点に残る。デーモンの commit に混ぜると入らなかったブランチに乗ったままになることがあり、デーモンを使わないプロジェクトでは commit されない。
- 既定で commit せず、設定で有効にしたプロジェクトだけ commit する（r1・r3）のも代理の答えのお勧めで仮に決めた（聞きたかったこと）。設定の名前 `[commit]` の表の `approvals` は Sakka が決めた（代理の答えで任された）。同じ表に `checks`（`daihon check` の記録）や `page`（ページのボタンの記録）を並べて広げられる形にした。今回は承認だけ（オーナーの名指し。広げるかは聞きたかったこと）。
- 設定は Daihon の CLI の側（`daihon` の実行ファイル）だけで読む。共通の部品 `daihon-core` の設定（`CoreConfig`）も CLI の設定（`HarnessConfig`）も知らないキーを無視するので、Kantoku と Sakka は新しいキーで崩れない。承認の記録を commit する所も CLI の側だけで済むので、`daihon-core` に口を足さない（r7）。Kantoku と Sakka の指す `rev` は動かさない（代理の答えの前提）。そのため形式の仕様（`docs/scenario-format.md` の 9.1）には今回は書かない（仕様は `daihon-core` に埋め込まれているため）。書き方は Daihon の README に置く。仕様に足すのは、次に `rev` を指し直すときでよい（聞きたかったこと）。
- ページ（`daihon view --serve`）の承認のボタンは `daihon-core` の中で承認を書くので、この行では commit しない（r7 の制約のため）。ページで承認した記録は、今までどおり残る。ページも commit させるなら、`daihon-core` に口を足して `rev` を指し直す別の行になる（聞きたかったこと）。
- 回しているあいだは commit しない（r5）のは代理の答えのお勧め（聞きたかったこと）。commit すると HEAD が動き、デーモンが「修正ループのあいだに git が動いた」と見て、その回をオーナーの判断待ちにするおそれがあるため（fix-git-moves・daemon-auto-merge）。デーモンの印の読み方は Sakka の sakka-busy-refuse と同じ（ファイルがあり、`pid` のプロセスが動いているときだけ「回している」）。人が打った `kantoku fix` でも締めに git の動きが出るので、修正ループの錠も見る。Daihon はもう、人の記録の控えのために Kantoku の錠（`.kantoku/fix/running.lock`・`.kantoku/watch/watch.lock`）を `daihon-core` の `statelock::agent_running` で読んでいる（Sakka が確かめた事実）。錠を見るのはこの公開の関数を CLI から呼べば済み、`daihon-core` は変えなくてよい。チェック（s2-c4）はデーモンの印だけで見る（macOS のシェルで錠を握るのは手間がかかるため）。Daihon が Kantoku のデーモンの印のファイルも読んでよいかは聞きたかったこと（お勧め: 読んでよい。読むだけで、Kantoku を呼ばない。錠はもう読んでいる）。見張りが動いているあいだは commit を止めない（見張りは写しで回り、締めに git の動きを出さないため。Sakka の判断）。
- HEAD がブランチを指していないときに commit しない（r4）は Sakka の判断。代理の答えの「普段のブランチでない」は、普段のブランチを知る手だてが台本の側に無いので、いま checkout されているブランチに commit し、ブランチでないときだけ止める形にした（gekidan new のプロジェクトは `dev` で作られる。gekidan-new-project の r1）。
- `.gitignore` に当たるとき（r4）は、`git add -f` で無理に入れない（s2-c2 の (b)）。Gekidan の `.tmp/` の下に写した台本（persona-approve の s1-c1 など）は Gekidan のリポジトリの中にあるが、設定が無いので commit しない。この行のチェックは、Gekidan のリポジトリの外（`mktemp -d`）で打つ。
- commit の文の題名の形（`daihon approve persona <id>` を含む）は Sakka が決めた。続きの文（人が承認した記録だと書く）は作る側に任せる。
- 前からある行とのつながり（Sakka が確かめた事実）:
  - persona-approve の 4 つのチェックは、設定の無い見本の写しで打つので、承認の記録と終了コードは今までどおり。出力に「commit しなかった」行が足されても、期待は出力の文を見ていない（s2-c2 の「`nobody` というペルソナがない」は、承認しないので変わらない）。
  - sakka-agent-mark の s2-c1 は、目印のある偽の Sakka から `daihon approve` が断られることを見ている。r6 で変わらない。
  - daemon-auto-fix の r5（作業中のフォルダの変更を数えるとき台本の `state/` を数えない）と daemon-auto-merge（回し始める時点で commit していなかった変更を残す）は変えない。回していないときに承認の記録が commit されると、次の回は commit されたものの上で始まるだけ。
  - 前からあるチェックの文は変えていない。
- チェックの作り方: 本物のモデルは呼ばない。名義は環境の `GIT_AUTHOR_NAME` などの一時の値で、オーナーの git の設定に触らない。s2-c3 は gekidan-new-project の s2-c2 と同じ形で名義の無い状態を作り、自動で名義を推し量らないように `user.useConfigOnly` を足した。目印の扱いは sakka-agent-mark と同じ（目印のある環境では外さずに 77 で終わる。s3-c1 は自分で付けて打つ）。
- 直す前の `daihon` は commit しないので、s1-c1・s1-c2・s2-c4 は落ちる。s2-c1〜s2-c3 は出力に `git commit` などが無いので落ちる。s3-c1 は直す前でも通る（断る決まりを守るためのチェック）。s3-c2 は README に設定の書き方が無いので落ちる。
- 2026-12-08（13 回目。とりまとめ役の依頼）: r7 と s3-c2 の「Kantoku と Sakka の指す `rev` から `daihon-core` と `docs/scenario-format.md` を変えない」を外した。stale-on-testbed の修正ループで、開発役が `daihon-core` を正しく直したのに s3-c2 が落ち、判定が「merge しない」になったため（とりまとめ役が確かめた事実）。s3-c2 は作業中のフォルダを `rev` と比べる形だったので、`daihon-core` を変える行はどれも、push して `rev` を指し直すまで（同じ修正ループの中ではできない）s3-c2 を通せなかった。この条件は、この行を作るときの条件で、いつまでも守る決まりではない（代理の答え。仕分けも代理の答えのとおり台本の側）。残したいこと（commit の処理が共通の部品の外、`daihon` の CLI の側にあること）は、`Daihon/src/approve_commit.rs` に `commit_approval` があり、`crates/daihon-core` の中に `commit_approval`・`approve_commit` の名前が無いことで、ずっと通る形で見る（代理の答えの例のとおり）。README の確かめは変えていない。上のメモの「`daihon-core` に口を足さない（r7）」「`rev` は動かさない」は、この行を作ったときのことで、消していない。同じ形（`rev` から `daihon-core` を変えない、を作業中のフォルダで見る）のチェックは、ほかの行には無かった（Sakka が確かめた事実。new-approve-commit にも無い）。
- リスクフラグの条件にはどれも当たらない（手元の git と台本だけ。外のサービスに頼らない）。P1 は、オーナーが順の 5 に置いたため。
- 前提（after）: persona-approve（承認を記録する口の上に足すため）。

## 変更の要約
- 2026-12-08: 設定で有効なら、承認の記録だけをその場で commit する確かめを書いた
- 2026-12-08: 共通の部品を変えない確かめを外し、commit の処理が CLI の側にあるかで見る形にした
