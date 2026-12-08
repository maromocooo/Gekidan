---
id: gekidan-status
---

## 概要
いまは、いくつものプロジェクトで何が進んでいて、何が自分待ちかを知るのに、プロジェクトごとに Daihon・Kantoku・Sakka のコマンドを打ち分けるか、ページを開くしかない。この行では、Gekidan のリポジトリに入口の道具を置き、登録したプロジェクトをまたいで、進んでいることと自分待ち（承認・人の確認・判断・質問）を 1 か所で見られるようにする。
入口は 3 つの道具の上に載せる薄い扉で、それぞれのコマンドの機械向けの出力を読むだけにし、台本の形式を自分では読まない。3 つの道具のコマンドは今までどおり使える。人もエージェントも使え（人が読む形と機械向けの形）、承認と人の確認を記録する口は持たない。頼んで足した行・変えた行も 1 行ずつ出し、あとから読んで止められるようにする（オーナーの答え Q33）。

## 要件
- r1: Gekidan のリポジトリに入口のクレート `gekidan` があり、`scripts/build-gekidan.sh` で、ほかの 3 つの道具と同じ置き場（`scripts/tools-dir.sh` が返すフォルダ）に実行ファイル `gekidan` ができる。クレートは自分の `[workspace]` を持ち、`Cargo.lock` を追跡し、`--locked` でビルドできる
- r2: Gekidan のルートに `Cargo.toml` を置かない（サブモジュールのビルドが上のフォルダのワークスペースを拾わないように）。README の Quick start の最初のコードブロックと、`scripts/build-tools.sh` がビルドする 3 つの道具は、今回は変えない
- r3: `gekidan project add <パス> --name <名前>`・`gekidan project remove <名前>`・`gekidan project list [--json]` で、プロジェクトを登録し、外し、一覧で見られる。登録のパスは絶対パスで残る。同じ名前の 2 回目の登録と、無いパスの登録は、理由を出して 0 でない終了コードで断る
- r4: 登録の置き場は、環境変数 `GEKIDAN_HOME` のフォルダ。無ければ利用者ごとの設定のフォルダ（`XDG_CONFIG_HOME` があればその下の `gekidan`、無ければ `~/.config/gekidan`）。`GEKIDAN_HOME` があるときは、そのほかの場所に何も書かない
- r5: `gekidan status` で、登録したプロジェクトごとに、名前と場所、進んでいること（シナリオの状態ごとの数、修正ループの順番待ちと入った理由、見張りの状態）、自分待ち、頼んで足した行と変えた行、ページを開くコマンド（`daihon view`）が 1 画面に並ぶ。`--json` に同じ中身が出る（`projects` の配列。1 つずつ `name`・`path`・`progress`・`waiting`・`changes`・`page`・`error`）
- r6: 自分待ちは、1 つずつ `kind`（`approval`＝承認／`manual`＝人の確認／`decision`＝判断／`question`＝質問）・`id`・`summary`・`next`（次にすること）を持つ。出どころと次にすることは、承認は `daihon status --json` の承認されていないペルソナで `daihon approve persona <id>`（自分の端末で打つ、と添える）、人の確認は `kantoku manual --json` で `kantoku manual` か `daihon view` のコマンド、判断は `daihon status --json` の未仕分けの発見のうち詰まり（`kind` が `stuck`）で `sakka consult --finding <id>`、質問は `sakka sessions --json` の残っている質問で、問答の id つきの `sakka answer` のコマンド
- r7: 頼んで足した行と変えた行は、`sakka sessions --json` の直近 7 日の問答の差分の行（仮決め）を、プロジェクトごとに 1 行ずつ出す
- r8: 入口は、3 つの道具を `PATH` から呼び、その `--json` を読むだけで、台本のファイルを自分で読まず、どのファイルも書き換えない（登録の置き場を除く）
- r9: 台本が読めない・道具が見つからない・コマンドが失敗するプロジェクトがあっても、ほかのプロジェクトは出る。そのプロジェクトには `error`（何が読めなかったか）が出て、読めた分は出る。終了コードは 0
- r10: 目印 `DAIHON_AGENT` がある所からも、同じように使える。入口には、承認と人の確認を記録するサブコマンドが無い
- r11: Gekidan の README（英語と日本語）に、入口の節があり、`scripts/build-gekidan.sh`・`gekidan project add`・`gekidan status` と `--json` が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 入口をビルドし、プロジェクトを登録する
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"` で gekidan のビルドの置き場を自分用の場所に決めてから `scripts/build-gekidan.sh; echo "exit=$?"` を実行し、`G="$(scripts/tools-dir.sh)/gekidan"` とする。`D=$(mktemp -d)` に見本を 2 つ写し（`cp -R Daihon/examples/v2 "$D/a"`、同じく `"$D/b"`）、`export GEKIDAN_HOME="$D/home" HOME="$D/fakehome"; mkdir -p "$D/fakehome"` のあと、`"$G" project add "$D/a" --name app-a`・`"$G" project add "$D/b" --name app-b`・`"$G" project list --json`・`"$G" project remove app-b`・`"$G" project list --json` を順に実行する。続けて `"$G" project add "$D/a" --name app-a` と `"$G" project add "$D/nothing" --name app-x` を実行する（`echo "exit=$?"` も） → `exit=0` で、`$G` が実行できる。1 つ目の `project list --json` に `app-a` と `app-b` があり、それぞれの場所が `$D/a`・`$D/b` の絶対パス。2 つ目には `app-a` だけがある。最後の 2 つのコマンドは、どちらも `exit=` のあとが 0 でない。`$D/home` の下にファイルがあり、`$D/fakehome` の下には何も無い
  - covers: r1, r3, r4
  - title: 入口をビルドし、プロジェクトを登録・一覧・外すことができる
- [auto] s1-c2: リポジトリのルートで `test -e Cargo.toml; echo "root=$?"` を実行し、`Sakka` に入って `cargo metadata --locked --offline --format-version 1 > /dev/null; echo "sakka=$?"` を実行する。今の dev の commit `0d73000` の `README.md` と `README.ja.md` を `git show 0d73000:README.md` などで読み、今の `README.md`・`README.ja.md` と、`scripts/build-tools.sh` を含む最初のコードブロックの中身を比べる → `root=1`、`sakka=0`。2 つの README とも、そのコードブロックの中身が `0d73000` のものと同じ
  - covers: r2
  - title: 入口を足しても、ルートにワークスペースを置かず Quick start も変わらない

### Step 2: 様子を見る
- [auto] s2-c1: リポジトリのルートで s1-c1 と同じく自分用の置き場 `.tmp/gekidan-target` でビルドして `G` を決め、`ROOT=$(pwd); D=$(mktemp -d); export GEKIDAN_HOME="$D/home"` とする。見本を `"$D/a"` に写し、詰まりの発見 `daihon/state/findings/f-20261206-session-start-stuck-1.json`（`{"daihon":2,"id":"f-20261206-session-start-stuck-1","at":"2026-12-06T10:00:00+09:00","from":"watcher","kind":"stuck","scenario":"session-start","summary":"見本の詰まり"}`）を置いてから `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` とする。sakka-in-agent の s1-c1 と同じ依頼のファイルと代役で `"$D/a"` に `sakka brief` を 1 回実行し（目印の無いシェルで）、`"$G" project add "$D/a" --name app-a` のあと、`PATH="$ROOT/.tools/bin:$PATH" "$G" status --json > "$D/st.json"; echo "exit=$?"` を実行する → `exit=0`。`.projects` が 1 個で、`name` が `app-a`。`waiting` に、`kind` が `approval` で `id` が `two-machine-dev`、`next` に `daihon approve persona two-machine-dev` がある要素、`kind` が `manual` で `done-notify` を含み `next` が空でない要素、`kind` が `decision` で `id` が `f-20261206-session-start-stuck-1`、`next` に `sakka consult --finding f-20261206-session-start-stuck-1` がある要素、`kind` が `question` で `summary` に `名前に使える文字を絞りますか？`、`next` に `sakka answer` と `sakka brief` の返した問答の id がある要素がある。`changes` に `+ session-rename` で始まる要素がある。`progress` に、シナリオの状態ごとの数（`failed` が 1）と、修正ループの順番待ちの配列がある。`page` に `daihon view` がある。`error` は空か `null`
  - covers: r5, r6, r7
  - title: 進んでいることと自分待ち 4 つ、足した行が JSON で 1 か所に出る
- [auto] s2-c2: s2-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）のあとに、`PATH="$ROOT/.tools/bin:$PATH" "$G" status` を `--json` なしで実行する → 出力に `app-a`、`daihon approve persona two-machine-dev`、`sakka consult --finding f-20261206-session-start-stuck-1`、`sakka answer`、`+ session-rename`、`daihon view` がある
  - covers: r5
  - title: 人が読む形でも、同じ中身と次に打つコマンドが出る
- [auto] s2-c3: s2-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）のあとに、空のフォルダ `"$D/empty"` を `app-c` の名前で登録し、`daihon` と `sakka` だけを指すリンクを置いたフォルダ `"$D/bin2"` を作って、`PATH="$D/bin2:/usr/bin:/bin" "$G" status --json > "$D/st2.json"; echo "exit=$?"` を実行する（`kantoku` が見つからない） → `exit=0`。`app-a` の要素の `waiting` に `kind` が `approval` の要素があり、`app-a` の `error` に `kantoku` がある。`app-c` の要素の `error` が空でない文字列
  - covers: r9
  - title: 読めないプロジェクトや見つからない道具があっても、ほかは出る
- [auto] s2-c4: s2-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）のあとに、`git -C "$D/a" status --porcelain` を控え、`DAIHON_AGENT=caller-x PATH="$ROOT/.tools/bin:$PATH" "$G" status --json > "$D/st3.json"; echo "exit=$?"` と `"$G" --help` を実行してから、もう一度 `git -C "$D/a" status --porcelain` を実行する → `exit=0` で、`st3.json` の `waiting` に `kind` が `approval` の要素がある。`--help` のサブコマンドの一覧に `approve` も `check` も無い。2 回の `git status --porcelain` の出力が同じ
  - covers: r8, r10
  - title: 目印がある所からも見られ、入口は記録も書き換えもしない

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → どちらにも、`gekidan status` を含む節（`## ` 見出しの範囲）があり、その節に `scripts/build-gekidan.sh`・`gekidan project add`・`--json` がある。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r11
  - title: README に、入口の作り方と様子の見方が書いてある

## メモ
- 2026-12-06（15:45 のあと）: とりまとめ役の依頼で詳細を書いた。オーナーの言葉（12/6 昼）「様子を見る: いま何が進んでいて、何が私待ち（承認・人の確認・判断・質問）かが、1 か所で分かる。複数のプロジェクトをまたいで見られる。」「人もエージェントも使える（コマンドと --json）。エージェントが使うときは目印つきで、承認や人の確認は記録できない。」「sakka・kantoku・daihon のコマンドは、そのまま残す。入口は、その上に載せる薄い扉にする。」答えは Q28〜Q33（一覧のメモ「次の版」）。
- プロジェクトの登録（足す・外す・一覧）は、この行に入れた（とりまとめ役の代理回答どおり。様子を見るには登録が要るため）。gekidan-new-project は、あとで「作って登録する」を足す。
- ビルドの口を `scripts/build-gekidan.sh` にしたのは Sakka の判断。`scripts/build-tools.sh` に足すと、README の Quick start の最初のコードブロックのコメント（3 つの道具をビルドする、と書いてある）と合わなくなり、そのブロックを変えることになるため（とりまとめ役の代理の答えの「今回は変えない」。オーナーの言葉ではない）。できる場所は `scripts/tools-dir.sh` のフォルダにそろえ、チェックはそこから `gekidan` を取る（クレートの置き場は作る側に任せられる）。Quick start に入れるかは聞きたかったこと。
- ルートに `Cargo.toml` を置かない（r2）のは、とりまとめ役の見立て（`Sakka/Cargo.toml` に `[workspace]` が無いので、上のワークスペースを拾って止まりうる）による。s1-c2 は直す前でも通る（壊さないことを見るチェック）。`--offline` で依存がキャッシュに無いときは「この環境では確かめられない」（終了コード 77）として、`--locked` の食い違いや、ワークスペースの文（`current package believes it's in a workspace`）が出たときだけ落ちたとする書き方を勧める。比べる相手の commit `0d73000` は、この詳細を書いた時点の Gekidan の `dev` の先頭（変わらない）。
- 自分待ちの出どころ（r6）は、前の回の「A とのつながり」のとおり（Q31）。判断は、いまは詰まりの発見だけで、デーモンの判断待ちは daemon-auto-merge で足す。先行調査の不可・条件つき可・期限切れはページの「判断」には出るが、Q31 の答えに無いので、ここには入れていない（入れるかは聞きたかったこと）。
- 頼んで足した行（r7）の「直近 7 日」は Sakka の仮決め（Q33 の「あとから読んで止められる」に足りる長さとして）。覆すときは r7 を直す（チェックは今日の問答だけを見るので、直さなくても通る）。
- 見張りの状態は `kantoku status --json`、順番待ちは `kantoku fix --queue --json` から出す見込み。チェックは、見本の写しでいつも決まる値（`failed` の数、順番待ちが配列であること）だけを見る。順番待ちに入った理由（作る／前から落ちていた）は fix-queue-request で足されるので、出せる形になっていればよい（ここでは縛らない）。
- 見本の写しで、承認は `two-machine-dev`（承認したあとで変わった）、人の確認は `done-notify`（人の確認待ち）、判断はチェックの中で置く詰まりの発見、質問は sakka-in-agent の代役が出す質問で、4 つとも出る。詰まりの発見は、写しを commit する前に置く（s2-c4 で、入口が何も書き換えないことを `git status` で見るため）。写しの中で発見を手で置くのは試験の準備で、台本の状態の書き手の決まりには当たらない（写しは一時フォルダ）。
- 入口のコマンドはチェックの中でビルドしてから使う（`.tools/bin/gekidan` のリンクはまだ無いため）。3 つの道具は今までどおり `"$ROOT/.tools/bin"` から取り、無ければ「この環境では確かめられない」（終了コード 77）でよい。ただし `scripts/build-gekidan.sh` が無い・ビルドが落ちるときは、落ちたとする（直す前の道具で 77 にならないように）。
- 入口の `build-info`（修正ループの「道具がいまのソースと同じか」に入れること）は、今回は要件にしていない（とりまとめ役の代理回答どおり）。聞きたかったことに出した。
- 前提（after）: sakka-in-agent（質問の出どころ `sakka sessions --json`）と、stuck-notify・manual-batch（前の回のまま。どちらも通っている）。
- 直す前の道具では、入口が無いので s1-c1・s2-c1〜s2-c4・s3-c1 が落ちる。s1-c2 は通る。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、3 つの道具のコマンドを呼ぶだけ）。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: gekidan をビルドするチェックの文を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にした（s1-c1 は `export` で決め、s1-c1 の準備を呼ぶ s2-c1〜s2-c4 には「自分用の置き場でビルドする」の一言を足して定義を変えた）。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない（r1 の「ほかの 3 つの道具と同じ置き場」は、ビルドの口が置き場の指定の無いときに作る場所の話で、ビルドの口は変えていない）。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。s3-c1 は README の文字を探すだけなので変えていない。

## 変更の要約
- 2026-12-06: 入口の道具で、プロジェクトをまたいで進み具合と自分待ちを見る確かめを書いた
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
