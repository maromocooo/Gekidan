---
id: spike-run-commit
---

## 概要
デーモンだけが回すプロジェクトでは、先行調査を回して書かれた結果・発見・試作の箱を、だれも commit しない（Issue #77）。デーモンは自分が回した修正ループの分しか commit せず、Sakka は台本の中身しか commit しない。試作の箱は台本の状態の外にあるので、デーモンは「commit していない変更がある」と見て、だれかが箱を commit するまで何も回さない。
この行では、台本の設定で有効にしたプロジェクトに限って、先行調査を回し終えたその場で、Kantoku が自分で書いたもの（結果、発見、試作の箱。箱の中の無視するファイルは除く）だけを commit するようにする。ほかのファイルは巻き込まない。commit しない・できないときは、結果は今までどおり記録し、commit しなかったことと、自分で打つコマンドを出す。
設定の無いプロジェクト（Gekidan 自身のように、状態と箱をとりまとめ役がまとめて commit しているもの）では commit しない。形は承認の記録を commit する直し（approve-commit）に合わせる。

## 要件
- r1: `.daihon.toml` に `[commit]` の表の `spikes = true` があるプロジェクトでは、`kantoku spike run` が結果を記録したあと、そのとき Kantoku が書いたものだけを、いま checkout されているブランチに commit する。入れるのは、先行調査の結果 `<台本>/state/spikes/<id>.json`、置いた発見 `<台本>/state/findings/<発見の id>.json`（不可・条件つき可のとき）、試作の箱 `prototypes/<id>/` の中のファイル（箱の `.gitignore` などの無視に当たるものは入れない。`git add -f` で無理に入れない）。index に積んであるほかのファイルや、commit していないほかの変更は commit に入れず、そのまま残す。ファイルがまだ git に無いときも同じように入れる
- r2: commit の名義はその機械の git の設定のまま。commit の文の題名に `kantoku spike run <id>` と結果の値（`go`・`conditional`・`no_go` のどれか）がある。push はしない。締めの行に、作った commit の id（先頭 7 文字以上）が出る
- r3: 設定が無い（既定）・`false`・真偽値でない値のときは commit しない。真偽値でない値でも、ほかのコマンド（`daihon validate`・`daihon status`・`daihon approve` など）は今までどおり動く
- r4: commit しない・できないとき（設定が無効、git のリポジトリの中でない、HEAD がブランチを指していない、git の名義が無くて commit に失敗した）は、結果を今までどおり記録して今までと同じ終了コードで終わり、締めの行に、commit していないことと、その理由と、自分で commit するコマンド（commit していないファイルのパスと `git commit` を含む）を出す。設定が無効のときは、有効にする書き方（`[commit]` の表の `spikes = true`）も出す。commit を試して失敗したときに、index や作業中のフォルダをほかの形に変えたまま残さない
- r5: 修正ループが回っているあいだ（リポジトリのルートにデーモンの印 `.kantoku/auto-fix-running.json` があってその `pid` のプロセスが動いている、または修正ループの錠 `.kantoku/fix/running.lock` がほかのプロセスに握られている）は commit せず、r4 と同じく結果だけ記録して、修正ループが回っているので commit しなかったことと、回し終わってから打つコマンドを出す。デーモンの印が古い（`pid` のプロセスが動いていない）ときは回していないとみなして commit する
- r6: 結果を記録しないとき（強いモデルが決められなかった、強いモデルが台本ディレクトリを変えた、答えに結果や根拠の行が無い、もう結果がある・期限切れで走らせなかった、など）は、結果も発見も commit せず、台本ディレクトリを含む commit を作らず、index を変えない。強いモデルが決められなかった回に残した試作の箱だけは spike-undecided-keep-box のとおり扱う（ほかの、記録しないときは commit せず、HEAD も変えない）
- r7: `kantoku spike run --json` の出力に `commit` があり、`made`（真偽値）と、作ったときは `id`、作らなかったときは `reason` と `command` を持つ
- r8: Kantoku の README（英語と日本語）に、設定の書き方（`.daihon.toml` の `[commit]` の表の `spikes = true`）、commit するもの（結果・発見・試作の箱。無視に当たるファイルは入れない）、commit しないときにコマンドが出ること、すでにあるプロジェクトでは 1 行足せば有効になることが書かれている。英語の README のコードブロックの外にひらがなとカタカナを書かない

## ステップ

### Step 1: 設定が有効なら、自分が書いたものだけがその場で commit される
- [auto] s1-c1: リポジトリのルートで、`ROOT=$(pwd); D=$(mktemp -d); cp -R "$ROOT/Daihon/examples/v2" "$D/app" && cd "$D/app" && printf '\n[commit]\nspikes = true\n' >> .daihon.toml && echo base > memo.txt && git init -q -b dev && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base; export PATH="$ROOT/.tools/bin:$PATH" KANTOKU_STATE_DIR="$D/ks" KANTOKU_DB_PATH="$D/k.db" KANTOKU_STRONG_MODEL="cmd:sh $D/fake.sh" GIT_AUTHOR_NAME=runner GIT_AUTHOR_EMAIL=runner@example.invalid GIT_COMMITTER_NAME=runner GIT_COMMITTER_EMAIL=runner@example.invalid` のあと、`$D/fake.sh` に偽の強いモデル（標準入力を読み捨て、今いるフォルダに `prototypes/global-hotkey/README.md`・中身が `out/` の `prototypes/global-hotkey/.gitignore`・`prototypes/global-hotkey/out/big.bin` を書き、環境変数 `FAKE_RESULT`（既定 `go`）の値を `KANTOKU_SPIKE_RESULT:` の行に出し、`KANTOKU_SPIKE_CRITERION: p1 met`（`no_go` のときは `p1 unmet`）と `KANTOKU_SPIKE_EVIDENCE: 偽の強いモデルで試した` の行を出すもの）を置く（以下「準備 S」）。続けて `echo x > notes.txt && git add notes.txt && echo edit >> memo.txt` で index に積んだファイルと commit していない変更を作ってから、`FAKE_RESULT=no_go kantoku spike run global-hotkey --force > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-list --count HEAD`・`git log -1 --format='%an|%s'`・`git show --name-only --format= HEAD`・`git status --porcelain`・`git rev-parse --short=7 HEAD` を実行する → `exit=0`。commit の数が 2。HEAD の名義が `runner` で、題名に `kantoku spike run global-hotkey` と `no_go` がある。HEAD の commit のファイルは、`daihon/state/spikes/global-hotkey.json`、`daihon/state/findings/f-` で始まり `-global-hotkey-1.json` で終わるもの 1 つ、`prototypes/global-hotkey/.gitignore`、`prototypes/global-hotkey/README.md` の 4 つだけで、`out/` の下のファイルは無い。`git status --porcelain` に `A  notes.txt` と ` M memo.txt` の行があり、`daihon/` と `prototypes/` で始まるパスの行は無い。`out.txt` に HEAD の commit の先頭 7 文字がある
  - covers: r1, r2
  - title: 不可の結果では、結果・発見・試作の箱だけが commit され、ほかの変更は残る
- [auto] s1-c2: リポジトリのルートで準備 S をし、`kantoku spike run global-hotkey --force --json > "$D/out.json"; echo "exit=$?"` を実行し、`git show --name-only --format= HEAD`・`git rev-parse HEAD`・`git status --porcelain`・`jq -c .commit "$D/out.json"`・`daihon status` を実行する → `exit=0`。HEAD の commit のファイルは `daihon/state/spikes/global-hotkey.json`・`prototypes/global-hotkey/.gitignore`・`prototypes/global-hotkey/README.md` の 3 つだけ（発見は置かれない）。`git status --porcelain` に `.kantoku/` と `.daihon/` で始まるパスのほかの行が無い。`jq` の出力で `made` が `true`、`id` が `git rev-parse HEAD` の先頭と一致する。`daihon status` で `global-hotkey` が「可」
  - covers: r1, r7
  - title: 可の結果では、結果と試作の箱だけが commit され、作業中のフォルダに残らない

### Step 2: commit しない・できないときは、結果だけ記録してコマンドを出す
- [auto] s2-c1: リポジトリのルートで、次の 2 つをそれぞれ別の準備で行う: (a) 準備 S から `printf` で設定を足す所を除いた準備（設定なし）、(b) 準備 S の `spikes = true` を `spikes = "yes"` にした準備。どちらでも `kantoku spike run global-hotkey --force > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-list --count HEAD`・`git status --porcelain`・`jq -r .result daihon/state/spikes/global-hotkey.json`・`daihon status > /dev/null; echo "st=$?"` を実行する。(a) では続けて `kantoku spike run global-hotkey --force --json > "$D/out.json"` と `jq -c .commit "$D/out.json"` を実行する → (a)(b) とも `exit=0`、commit の数が 1 のまま、`git status --porcelain` に `daihon/state/spikes/global-hotkey.json` を含む行と `prototypes/` を含む行があり、`jq` は `go`、`st=0`。`out.txt` に `git commit`・`daihon/state/spikes/global-hotkey.json`・`prototypes/global-hotkey/`・`spikes = true` がある。(a) の `jq` の出力で `made` が `false`、`reason` が空でない文字列、`command` に `git commit` がある
  - covers: r3, r4, r7
  - title: 設定が無い・値が違うときは commit せず、結果は記録されてコマンドが出る
- [auto] s2-c2: リポジトリのルートで、次の 2 つをそれぞれ別の準備で行う: (a) 準備 S のあとで `git checkout -q --detach`（HEAD がブランチを指していない）、(b) 準備 S から名義の 4 つを除いた準備をし、`GIT_AUTHOR_NAME` などの 4 つと `EMAIL` を `unset` して、`git config user.useConfigOnly true; : > "$D/empty-gitconfig"; export GIT_CONFIG_GLOBAL="$D/empty-gitconfig" GIT_CONFIG_NOSYSTEM=1` で git の名義が無い状態にする。どちらでも `git rev-parse HEAD > "$D/head.txt"` のあと `kantoku spike run global-hotkey --force > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git rev-parse HEAD`・`git diff --cached --name-only`・`jq -r .result daihon/state/spikes/global-hotkey.json` を実行する → (a)(b) とも `exit=0`、HEAD が `head.txt` と同じ、`git diff --cached --name-only` の出力が空（index に積まれたまま残っていない）、`jq` は `go`。`out.txt` に `git commit` と `daihon/state/spikes/global-hotkey.json` がある。(b) の `out.txt` には `git config` もある
  - covers: r2, r4
  - title: ブランチでない・git の名義が無いときは、commit せずに結果だけ残り、index は元のまま
- [auto] s2-c3: リポジトリのルートで準備 S をし、`mkdir -p .kantoku && printf '{"pid":%s,"scenario":"x","started_at":"2026-12-08T00:00:00+09:00","ends_by":"2099-01-01T00:00:00+09:00"}\n' $$ > .kantoku/auto-fix-running.json` で、動いているプロセス（このシェル）の印を置いてから `kantoku spike run global-hotkey --force > "$D/out1.txt" 2>&1; echo "exit1=$?"` と `git rev-list --count HEAD` を実行する。続けて `sh -c 'exit 0' & wait $!; DEAD=$!` で終わったプロセスの番号を取り、印の `pid` をその番号に書き換えてから `kantoku spike run global-hotkey --force > "$D/out2.txt" 2>&1; echo "exit2=$?"` と `git rev-list --count HEAD`・`git show --name-only --format= HEAD` を実行する → `exit1=0` で、1 回目のあとの commit の数は 1 のまま、`out1.txt` に `修正ループ` と `git commit` と `daihon/state/spikes/global-hotkey.json` がある。`exit2=0` で、2 回目のあとの commit の数は 2、HEAD の commit のファイルに `daihon/state/spikes/global-hotkey.json` があり、`daihon/` と `prototypes/global-hotkey/` の外のファイルは無い
  - covers: r5
  - title: デーモンが修正ループを回しているあいだは commit せず、印が古ければ commit する

### Step 3: 前からの約束を崩さない
- [auto] s3-c1: リポジトリのルートで準備 S をし、`git rev-parse HEAD > "$D/head.txt"` のあと、`FAKE_RESULT=undecided kantoku spike run global-hotkey --force > "$D/out.txt" 2>&1; echo "exit=$?"` を実行し、`git log --format=%H "$(cat "$D/head.txt")..HEAD" -- daihon/`・`git diff --cached --name-only`・`ls daihon/state/spikes/global-hotkey.json; echo "ls=$?"` を実行する → `git log` の出力が空（台本ディレクトリを含む commit は無い）、`git diff --cached --name-only` の出力が空、`ls=` のあとが 0 でない（結果は記録されていない）
  - covers: r6
  - title: 強いモデルが決められなかったときは、結果を記録せず、台本ディレクトリを commit しない
- [auto] s3-c2: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらの README にも `[commit]`・`spikes = true`・`kantoku spike run`・`prototypes/` がある。`Kantoku/README.md` のコードブロック（行頭のバッククォート 3 つで囲まれた所）の外に、ひらがなとカタカナが 1 文字も無い
  - covers: r8
  - title: 設定の書き方と commit するものが Kantoku の README にある

## メモ
- 2026-12-09（とりまとめ役の依頼）: tag v0.2.0 のあとの直し（Issue #77）。`dev` にためる。版の番号は上げない。オーナーの言葉は 12/8 夜の「#77（spike run が結果を commit しない）は、デーモンだけで回すプロジェクトで必ずつまずくので、残りの 4 本より先に入れてください」。ここで「代理の答え」と書いたものは、とりまとめ役の読み（オーナーの言葉ではない）。
- 事実（とりまとめ役が 12/8〜12/9 に確かめた）: `gekidan new` で作ってデーモンだけが回す本物のプロジェクトで `kantoku spike run` を 3 回回し、そのたびに結果・発見・試作の箱（箱の `.gitignore` つき）が commit されずに残った。デーモンは回す前の commit していない変更を数えるとき台本の `state/`・`.kantoku/`・`.daihon/` を除くが、`prototypes/` は数えるので、理由 `dirty` で待ち続けた（Sakka が `auto_fix.rs` の `dirty_files` を読んで、`prototypes/` を除いていないことを確かめた）。
- だれが commit するか（`kantoku spike run` 自身が回し終えたその場で、自分が書いたものだけ）は代理の答えのお勧めで仮に決めた（聞きたかったこと）。デーモンの「数えない場所」に `prototypes/` を足す案は取らない（箱が commit されないまま残り、clone した先に箱が無いので、Sakka の相談の材料が手元にしか無いことになる。Sakka の判断）。
- 既定で commit せず、設定で有効にしたプロジェクトだけ commit する（r1・r3）のも代理の答えのお勧めで仮に決めた（聞きたかったこと）。Gekidan 自身は設定が無いので動きが変わらない（締めの行に「commit していない」とコマンドが足されるだけ）。設定の名前 `[commit]` の表の `spikes` は Sakka が決めた（代理の答えで任された。approve-commit が同じ表に `checks` などを並べられる形にしていたのに合わせた）。
- 設定は Kantoku の側で読む。共通の部品 `daihon-core` は変えない形を勧める（代理の答えのお勧め）。Kantoku の `kantoku-core` は `kantoku-judge` を通して `toml` の部品をもう使っているので、`.daihon.toml` の `[commit]` の表を自分で読める（Sakka が `Cargo.toml` を読んで確かめた事実）。`daihon-core` の設定（`CoreConfig`）と Daihon の CLI の設定は知らないキーを無視し、Daihon の `approve_commit.rs` も `[commit]` の表から `approvals` だけを拾うので、`spikes` を足しても Daihon は崩れない（Sakka がコードを読んで確かめた）。ただし、作り方は縛らない。approve-commit の 13 回目の経緯から、「共通の部品を変えない」ことを `rev` と比べるチェックは書かない。
- commit の作り方は approve-commit に合わせる（代理の答え）: 一時の index を使うなどして、積んであるものやほかの変更を巻き込まない。push しない。名義はその機械の git の設定。試作の箱はフォルダごと入れるが、無視に当たるファイルは入れない（`git add` の通常の扱い）。強いモデルが写しで箱の外を変えたものは、今までどおり作業中のフォルダに持ち込まれないので、commit にも入らない。
- 回しているあいだは commit しない（r5）のは approve-commit の r5 と同じ理由（HEAD が動くと、デーモンが「修正ループのあいだに git が動いた」と見て、その回をオーナーの判断待ちにするおそれがある。fix-git-moves・daemon-auto-merge）。デーモンの印の読み方も同じ。
- 目印 `DAIHON_AGENT` があっても commit の扱いは変えない（先行調査の結果は Kantoku の強いモデルの記録で、人の記録ではないため。Sakka の判断）。この行のチェックが見張りの中で目印つきで打たれても通る形にしてある。
- 人が `daihon check spike` で記録する結果を commit することは、この行に入れない（#76 と一緒に考える。代理の答え）。
- 設定が無効のときも締めの行に「commit していないもの」とコマンドを出す（代理の答え）。r4 の「今までと同じ終了コード」は、結果を記録できたときの終了コード（0）を変えないこと。
- 前からある行とのつながり（Sakka が確かめた事実）:
  - spike-first の s2-c2（本物の強いモデル）と watch-while-editing の s4-c1・s4-c3 は、設定の無い写しで打つので commit しない。s4-c1 は出力に「結果を使いません」「試作の箱の外のファイルが変わりました」が無いことを見るので、締めに足す行にこの 2 つの言い回しを使わない。
  - spike-overdue（期限切れで走らせない）と fix-cwd-and-next（`--help` の形）は変わらない。期限切れで走らせないときは記録しないので commit もしない（r6）。
  - daemon-auto-fix の r5（台本の `state/` を数えない）と daemon-auto-merge（回し始める時点で commit していなかった変更を残す）は変えない。設定が有効なら、先行調査のあとに箱が残らないので、デーモンは待たない。
  - approve-commit の設定と書き方（`[commit]` の表）を共有する。`approvals` の扱いは変えない。
  - 前からあるチェックの文は変えていない。
- チェックの作り方: 本物のモデルは呼ばない（`KANTOKU_STRONG_MODEL` に `cmd:` の偽の強いモデル。watch-while-editing と同じ口）。名義は環境の一時の値で、オーナーの git の設定に触らない。`KANTOKU_STATE_DIR`・`KANTOKU_DB_PATH` も一時の場所にする。チェックは Gekidan のリポジトリの外（`mktemp -d`）で打つので、Gekidan の修正ループの錠やデーモンの印とはぶつからない。git のリポジトリの外のとき（r4）は、チェックでは見ない（写しを作れないときの動きがチェックの都合で変わりやすいため。Sakka の判断）。
- 直す前のコードで落ちるか（オーナーの決まり 12/8）: 直す前の `kantoku spike run` は commit しないので、s1-c1・s1-c2・s2-c3 は落ちる。s2-c1・s2-c2 は締めの行に `git commit` が無いので落ちる（s2-c1 は `--json` に `commit` も無い）。s3-c2 は README に `spikes = true` が無いので落ちる。**s3-c1 は直す前でも通る守りのチェック**（記録しないときに commit しない決まりを守るため）。
- リスクフラグの条件にはどれも当たらない（手元の git と台本だけ。偽の強いモデルで確かめ、外のサービスに頼らない）。P1 は、オーナーが残りの 4 本より先に置いたため。
- 前提（after）: spike-first（先行調査を回す口の上に足すため）、approve-commit（同じ設定の表と commit の決まりに合わせるため）、daemon-auto-fix（デーモンが待つ理由を消すための直しのため）。どれも通っている。
- 2026-12-11（とりまとめ役の依頼。spike-undecided-keep-box を足した回）: オーナーの答え（12/11）で、強いモデルが決められなかった回も試作の箱を残すことになり、設定が有効なら箱だけを commit する形にした（Sakka の判断。理由は spike-undecided-keep-box のメモ）。それと食い違う r6 を「結果も発見も commit せず、台本ディレクトリを含む commit を作らない」に直し、s3-c1 の期待を「HEAD が同じ」から「台本ディレクトリを含む commit が無い」に直した。直す前の道具（commit しない）でも直したあとの道具（箱だけ commit する）でも通る。直した s3-c1 は検証待ちに戻り、再実行用スクリプトは作り直しになる。ほかのチェックの文は変えていない。

## 変更の要約
- 2026-12-09: 設定で有効なら、先行調査の結果と試作の箱だけをその場で commit する確かめを書いた
- 2026-12-11: 決められなかった回の確かめを、箱だけの commit を許す形にした
