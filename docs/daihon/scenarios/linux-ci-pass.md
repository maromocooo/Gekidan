---
id: linux-ci-pass
---

## 概要
オーナーのコードは Linux の機械にもあり、Gekidan は OSS として公開する。これまで Kantoku・Daihon・Sakka は macOS の機械でしかビルドもテストもしておらず、Linux で動くかは分からなかった。
Linux で落ちる所を、実機の Ubuntu で見張りを走らせる watch-on-linux まで待たずに見つけて直せるよう、3 つのリポジトリの CI を GitHub Actions の Linux で走らせ、ビルドに加えてテストまで通す。CI は普段のブランチへの push と pull request のたびに走り、結果は各リポジトリの README の印で、リポジトリを開いた人にも分かる。
Kantoku のデスクトップのアプリ（画面のライブラリが要り、管理者の権限なしでは入らない）、Gekidan 自身の台本の再実行用スクリプト（macOS にしかない道具や手元の置き場所を前提にしているものがある）、macOS の launchd に載せる口は、このシナリオの範囲の外にする。実機の Ubuntu での確認は watch-on-linux で扱う。
この行は、作る行ではなく、push したあとの状態を見張りだけで確かめる行にした。作るのは、Kantoku の CI でテストを回す行、README の印の行、CI の結果を記録する口の行と、Kantoku と Sakka がその口の入った Daihon を指す行で、それらが入って push され、CI が回り、とりまとめ役が CI のログのテストの数を読んで記録を残したあとに、この行のチェックが通る。
見張りは GitHub を見に行かない。CI が回っている最中や赤いあいだに、この行のチェックがほかの行の判定まで揺らさないように、残した CI の記録を読んで確かめる。

## 要件
- r1: Kantoku・Daihon・Sakka の 3 つのリポジトリに CI があり、GitHub Actions の Linux（ubuntu-latest）で、管理者の権限を使わずに走る
- r2: CI は普段のブランチ（3 つとも dev。12/6 からの決まり）への push と、そのブランチへの pull request のたびに走る
- r3: Kantoku の CI で、kantoku-cli のビルド、見本の台本でのモデルなしの見張り 1 回、デーモンの起動・確認・停止に加えて、kantoku-cli・kantoku-core・kantoku-judge のテストが Linux で通る。通ったことは、Gekidan の HEAD が指す Kantoku の commit の CI の記録（ci-result-record）で、ログで読んだテストの数（失敗 0）つきで分かる
- r4: Daihon の CI でワークスペース全体のビルドとテストが、Sakka の CI でビルドとテストが Linux で通る。通ったことは、r3 と同じく、Gekidan の HEAD が指す commit の CI の記録で、テストの数（失敗 0）つきで分かる
- r5: 3 つのリポジトリの README の先頭に CI の結果の印があり、印は `main`（公開して案内した状態）を明示して（オーナー、2026-12-09）、印の指すワークフローは `main` への push で走る
- r6: CI の run を根拠にした結果を記録する口（ci-result-record）で、先行調査 headless-linux の結果が `by: ci` で、run の URL と commit つきで残り、`daihon status` とページで「CI の記録」と「道具は run を確かめていない」と出て、人の確認とは見分けがつく
- r7: Kantoku と Gekidan の README に「デスクトップのアプリは macOS のみ。見張りと CLI は Linux でも動く」ことがはっきり書いてある
- r8: この行のチェックは、見張りの最中に外（GitHub）に出ない。作業中のフォルダの文字と、台本に残した CI の記録だけを読む

## ステップ

### Step 1: CI が普段のブランチで Linux で走るようになっている
- [auto] s1-c1: リポジトリのルートで、作業中のフォルダの `Kantoku/.github/workflows/ci.yml` を読む → `runs-on: ubuntu-latest` で、`on:` に `dev` への `push` と `pull_request` があり、`cargo build -p kantoku-cli --release`、`kantoku watch --root . --once --scenario session-start --force --no-model`、`kantoku daemon start`・`status`・`stop`、kantoku-cli・kantoku-core・kantoku-judge の `cargo test` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2
  - title: Kantoku の CI が dev で Linux で走り、テストまで回す設定になっている
- [auto] s1-c2: リポジトリのルートで、作業中のフォルダの `Daihon/.github/workflows/ci.yml` を読む → `runs-on: ubuntu-latest` で、`on:` に `dev` への `push` と `pull_request` があり、`cargo build --workspace` と `cargo test --workspace` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2
  - title: Daihon の CI が dev で Linux で走り、テストまで回す設定になっている
- [auto] s1-c3: リポジトリのルートで、作業中のフォルダの `Sakka/.github/workflows/ci.yml` を読む → `runs-on: ubuntu-latest` で、`on:` に `dev` への `push` と `pull_request` があり、`cargo build` と `cargo test` を走らせる手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1, r2
  - title: Sakka の CI が dev で Linux で走り、テストまで回す設定になっている

### Step 2: Linux でビルドとテストが通ったことが、CI の記録で分かる
- [auto] s2-c1: リポジトリのルートで `git ls-tree HEAD Kantoku` を実行してサブモジュールの commit を K とし、`daihon ci list --all --json` を実行する → `repo` が `maromocooo/Kantoku` で `workflow` が `ci.yml` の記録のうち、`commit` が K（短い形なら K の頭と一致）のものが 1 件以上あり、そのうち一番新しい記録の `conclusion` が `success`、`tests` があって通過が 1 以上・失敗が 0、`run_url` が `https://github.com/maromocooo/Kantoku/actions/runs/` で始まる
  - covers: r3, r8
  - title: Gekidan が指す Kantoku の commit で、Linux の CI のテストが通った記録がある
- [auto] s2-c2: s2-c1 と同じく、`git ls-tree HEAD Daihon` の commit を K として `daihon ci list --all --json` を実行する → `repo` が `maromocooo/Daihon` で `workflow` が `ci.yml` の記録のうち、`commit` が K（短い形なら K の頭と一致）のものが 1 件以上あり、一番新しいものの `conclusion` が `success`、`tests` があって通過が 1 以上・失敗が 0、`run_url` が `https://github.com/maromocooo/Daihon/actions/runs/` で始まる
  - covers: r4, r8
  - title: Gekidan が指す Daihon の commit で、Linux の CI のテストが通った記録がある
- [auto] s2-c3: s2-c1 と同じく、`git ls-tree HEAD Sakka` の commit を K として `daihon ci list --all --json` を実行する → `repo` が `maromocooo/Sakka` で `workflow` が `ci.yml` の記録のうち、`commit` が K（短い形なら K の頭と一致）のものが 1 件以上あり、一番新しいものの `conclusion` が `success`、`tests` があって通過が 1 以上・失敗が 0、`run_url` が `https://github.com/maromocooo/Sakka/actions/runs/` で始まる
  - covers: r4, r8
  - title: Gekidan が指す Sakka の commit で、Linux の CI のテストが通った記録がある

### Step 3: README の印で分かる
- [auto] s3-c1: リポジトリのルートで、作業中のフォルダの `Kantoku/README.md`・`Daihon/README.md`・`Sakka/README.md` を読む → 3 つとも最初の 20 行の中に、自分のリポジトリの `actions/workflows/ci.yml/badge.svg` を指す画像があり、3 つとも `branch=main` が付いている。3 つのどこにも `badge.svg?branch=dev` が無い
  - covers: r5
  - title: 3 つの README の先頭に、main の CI の印がある
- [auto] s3-c2: 続けて、その 3 つの印のリンク先のワークフローを、作業中のフォルダの `Kantoku/.github/workflows/ci.yml`・`Daihon/.github/workflows/ci.yml`・`Sakka/.github/workflows/ci.yml` で読む → 3 つともあり、どれも `on:` の `push:` の `branches:` に `main` がある
  - covers: r5
  - title: 印の指すワークフローが、main への push で走る
- [auto] s3-c3: リポジトリのルートで、作業中のフォルダの `Kantoku/README.md`・`Kantoku/README.ja.md`・`README.md` を読む → 3 つとも、デスクトップのアプリは macOS のみで、見張りと CLI は Linux でも動くことが、一文ではっきり書いてある（英語の README では同じ意味の英文）
  - covers: r7

### Step 4: CI の結果が、人の確認と見分けがつく形で残る
- [auto] s4-c1: リポジトリのルートで `jq '{result, by, actor, evidence}' docs/daihon/state/spikes/headless-linux.json` と `daihon validate` を実行する → `result` が `go` で、`by` が `ci`。`evidence` の `run_url` が `https://github.com/` で始まり `/actions/runs/` を含み、`commit` が 7〜40 桁の 16 進で、`run_checked` が `false`。`daihon validate` はエラーが 0 件
  - covers: r6
  - title: 先行調査 headless-linux の結果が、run の URL と commit つきの CI の記録になっている
- [auto] s4-c2: 続けて `daihon status` と `daihon view --out .tmp/ci-view.html && sed -e 's/<[^>]*>/ /g' .tmp/ci-view.html > .tmp/ci-view.txt` を実行する → `daihon status` と `.tmp/ci-view.txt` のどちらにも、先行調査 `headless-linux` の可が、「CI の記録」と「道具は run を確かめていない」の語と、s4-c1 の run の URL つきで出ていて、`headless-linux` を含む行に「人の記録」と「人が確かめた」が無い
  - covers: r6
  - title: 様子とページで、headless-linux の可が CI の記録として出る

## メモ
- 範囲（「全部」がどこまでか）は、2026-12-03 にオーナーが確かめた: 3 つのリポジトリで Kantoku のクレートのテストまで。デスクトップのアプリと Gekidan 自身の台本は外（Gekidan 自身の台本は portable-scripts と own-ci-watch で扱う）。
- 2026-12-03（オーナー）: README に「アプリは macOS のみ。見張りと CLI は Linux でも動く」とはっきり書く（r7、s3-c3）。書く README は、アプリのある Kantoku（`README.md` と `README.ja.md`）と、全体を束ねる Gekidan の `README.md`（とりまとめ役の案。Daihon と Sakka にはアプリが無いので書かない）。README を英語を主にする作業は別の段でオーナーが予定しているので、ここでは文の意味だけを確かめる。
- 2026-12-03（オーナーの回答）: 書く README は上のとりまとめ役の案のまま（Kantoku の `README.md`・`README.ja.md` と、Gekidan の `README.md`）とオーナーが決めた。
- 2026-12-03（オーナー）: Sakka の README の印も `branch=main` を明示する（r5 に書き足した。s3-c1 はもともと `branch=main` を確かめているので変えていない）。
- 2026-12-03（オーナー）: 先行調査 headless-linux の結果が、CI の run を読んだのに `by: human`・名義「とりまとめ役」で記録されていた。人の確認でないものが「人」として残ると、オーナーがページで確かめたものと見分けがつかなくなる。そこで、CI の run を根拠に記録する口を r6 として足した（Step 4）。
  - 口の形（`by: ci` にするか別の持ち方にするか、どのコマンドで記録するか）は、オーナーの例（`by: ci` に run の URL を添える）を出発点に作る側が決める。`by` の値を足すなら形式の仕様（Daihon の `docs/scenario-format.md` 18.1・18.3）と形式チェックも合わせて直す。
  - 今の headless-linux の記録は、とりまとめ役が仮に `by: model`・名義「claude（とりまとめ役。CI の run を読んで記録）」・根拠の頭に「人の確認ではない。」と run の URL、に直したもの。口ができたら、その口で記録し直す（s4-c1 は、記録し直すまで `by` が `model` なので落ちる）。
  - エージェントは `by: human` で記録しない決まりは、CLAUDE.md と AGENTS.md に入った（台本の外）。
- 範囲の外: Kantoku のデスクトップのアプリ（`src-tauri`）の Linux でのビルド、Gekidan 自身の台本の再実行用スクリプト 87 個を Linux で回すこと（うち 19 個は `textutil`、20 個は `$HOME/Gekidan` の置き場所を前提にしている）、`daemon install`・`uninstall`（macOS の launchd 専用）、実機の Ubuntu での確認（watch-on-linux）。
- 2026-12-03 時点で、3 つのリポジトリの `ci.yml` は試し用のブランチで ubuntu-latest で成功しているが、まだ dev・main には入っていない。Kantoku のクレートのテストは Linux では一度も回しておらず、ここで落ちる所が出たら直すのがこのシナリオの中心になる。Linux で落ちるテストは、飛ばさずに直す。launchd のように Linux で意味の無いものだけを Linux で走らせないようにする。
- Step 2・Step 3 は GitHub の上の状態を読むので、外の状態に頼る（12/2 の sakka-auto-commit の s1-c2 は、変わりうる外の状態に頼って落ちた）。そのため、run は「いま手元から見える `origin` の先頭の commit」に対するものに絞った。API が読めないとき・その commit の run がまだ終わっていないときは、再実行用スクリプトは落ちたにせず終了コード 77 で返す。
- 印の画像の文言（`passing`）は GitHub の印の画像の表示に頼る。
- Gekidan 自身のリポジトリの CI は、own-ci-watch として別のシナリオにした（2026-12-03、オーナーがお勧めどおりとした）。
- s3-c3・s4-c2 は portable-scripts の決まりに合わせ、macOS にしかないコマンドを使わずに書いた。
- 2026-12-04（昼）: r7 の README の一文は、公開の線の readme-english の r5 でも受け持つ（このシナリオを線の外に出しても、公開に要るため）。同じ文で両方を満たせる。dev を main に入れて README の印を `branch=main` に書き換えるときは、s3-c1 の文も直す。
- 2026-12-09: 修正ループで作れる形に組み直した（とりまとめ役の依頼。分け方とブランチは**代理の答え**: とりまとめ役の読み。オーナーの言葉ではない）。要件の中身（12/3 にオーナーが決めたこと）は変えていない。
  - **組み直した理由**（とりまとめ役が 12/9 に確かめた事実）: s1-c1・s2-c1・s3-c1 は `origin/dev` や push した commit の CI の run を見ていて、修正ループの開発役は push しないので、修正ループの中では通らない。門（担当のシナリオの自動のチェックが 1 つでも残れば「merge しない」）と組み合わさって、この行はいまの形のままでは入れられなかった。また r6（CI の結果を記録する口）は Daihon の共通の部品に足す新しい機能で、ほかの要件とは直す所も大きさも違う。
  - **分け方**: 作る所を 3 本の行に分け、この行のすぐ上に作る順に並べた。kantoku-ci-test（r3 のうち、Kantoku の CI にテストの手順を足し、手元でも通る所。push の前に確かめられる）→ readme-ci-badge（r5 のうち、Kantoku と Daihon の README に印を足す所）→ ci-result-record（r6 の口）。この行は、3 本に after で縛り、**修正ループでは回さない。開発役に作らせるものは無い**。3 本が入ってとりまとめ役が push し、CI が回ったあとに、修正ループなしで `kantoku watch --scenario linux-ci-pass` を走らせて確かめる（quick-start-ci と同じ扱い）。
  - チェックの id と、落ちている 5 個（s1-c1・s2-c1・s3-c1・s4-c1・s4-c2）の定義は変えていない。s1-c1・s2-c1 が、kantoku-ci-test の push のあとの確かめ（`origin/dev` の設定と、run でテストのステップが成功していること）にあたる。s4-c1・s4-c2 は、ci-result-record ができて、先行調査 headless-linux の結果をその口で記録し直したあとに通る。
  - **ブランチ**: 12/6 から 4 つのリポジトリとも `dev` で作業する（dev-everywhere）ので、Sakka も `dev` を見る形にした（r2、s1-c3、s2-c3）。3 つの `ci.yml` は、どれも `dev` と `main` への push と pull request で走る（とりまとめ役が確かめた事実）。
  - **印（r5、s3-c1）は、まだ直していない**: 印にどのブランチを付けるか（3 つとも公開した状態の `main` か、作業の枝の `dev` か、12/3 の決めのまま Kantoku と Daihon は `dev`、Sakka は `main` か）をオーナーに聞いている。答えが来たら、r5 と s3-c1（README を読む場所を Sakka も `origin/dev` にすることと、印の `branch=`）を一緒に直し、readme-ci-badge の詳細を書く。s3-c1 はいまも落ちているので、直しても失われる記録は無い。
  - **s3-c3（r7）は作業中のフォルダを読む形にした**: README の一文は push を待たずに確かめられ、`origin` を見るとほかの行の修正ループの見張り直しを止めうるため。読むファイルは前と同じ 3 つ（Kantoku の `README.md`・`README.ja.md` と Gekidan の `README.md`）。
  - **直す前のコードで落ちるか**（オーナー、12/8 の決まり）: 定義を変えた s1-c3・s2-c3・s3-c3 は、見る場所を変えただけの**守りのチェック**で、いまの状態でも通るのが正しい（Sakka の `dev` の `ci.yml` と run、3 つの README の一文は、もうある）。新しく落ちることを見るチェックは、この行には足していない（落ちることは、定義を変えていない 5 個が見る）。
  - **CI が Linux で落ちたとき**: この行で修正ループを回しても push の前には通らない。落ちた理由を材料に、作る側の行（Kantoku のテストなら kantoku-ci-test）で直す（kantoku-ci-test のメモ）。
  - **Gekidan の README の「`linux-ci-pass` は、まだ通っていない」の文**（readme-ci-facts の r4・s1-c3 が見ている）: 今回は行を足していない。s2-c1（Kantoku のテストが CI で通る）が通ったら、とりまとめ役が Sakka に頼み、Sakka がそのときの事実（この行のどこまでが通ったか）に合わせて、README の文と readme-ci-facts の r4・s1-c3 を一緒に直す小さな行を書く（Sakka の判断。書く文が、r6 まで済んでいるかで変わるため）。作る側の 3 本の開発役は、この文と s1-c3 を変えない。
  - Gekidan の決まり（Gekidan の `dev` のサブモジュールが指してよいのは、CI が通った commit だけ）により、Kantoku の CI にテストを足して push し、Linux で落ちたら、その commit は Gekidan の `dev` から指せない。直るまで、Kantoku の `dev` だけが先に進む。

- 2026-12-11: オーナーの答え（12/9 の朝）が出たので、チェックを見直した（依頼はとりまとめ役から）。オーナーの言葉は「1. README の CI の印のブランチ: a（3 つとも main）にしてください。」「2. CI の結果を記録する口: a（run の URL を渡して、コマンドで記録する）にしてください。条件を 2 つ付けます。記録には run の URL と commit を残す。道具が run を確かめていない記録だと、見た人に分かる出し方にする。run を読んで確かめる機能は、あとで別の行にします（先行調査から）。」。12/10 のオーナーの頼み（取り次ぎ）「CI のログの test result も、読んでください。」と「CI を見に行くチェックの形を変える案」も受けた。
  - **見張りは外に出ない形にした**（r8。12/10 の頼み）: 前の s1-c1〜s1-c3 は `git fetch`、s2-c1〜s2-c3 は GitHub の公開の API、s3-c2 は印の画像を取りに、見張りの最中に外へ出ていた。CI が回っている最中や赤いあいだは、この行のチェックの落ちが、修正ループの見張り直しで「修正ループのあいだに落ちるようになった」に数えられ、ほかの行の判定まで揺らした（とりまとめ役が確かめた事実）。いまは、ワークフローと README は作業中のフォルダの文字を読み、CI が通ったことは ci-result-record で残した記録を読む。
  - **「いまの commit」の基準**（Sakka の判断）: s2-c1〜s2-c3 は、Gekidan の HEAD がサブモジュールで指している commit の記録を見る。Gekidan の `dev` のサブモジュールが指してよいのは CI が通った commit だけ（CLAUDE.md）なので、とりまとめ役が CI のログを読んで記録を残し、それからサブモジュールを指し直す、という順に合う。サブモジュールの `dev` が先に進んでも、Gekidan が指し直すまではこの行は落ちない。修正ループの開発役は commit しないので、修正ループの最中に基準は動かない。Gekidan の git が読めない見張りの写しでは「この環境では確かめられない」（終了コード 77）とする。
  - **テストの数で見る**（12/10 の頼み）: s2-c1〜s2-c3 は、記録の結論が `success` なだけでは通らず、ログで読んだテストの数（通過 1 以上・失敗 0）が要る。CI のステップごとの結果（前の s2-c1 の「どのステップも success」）は見なくなった。どのステップを走らせるかは s1-c1〜s1-c3 で設定を見て、テストまで通ったかはテストの数で見る。
  - **印は main**（r5。オーナーの答え）: s3-c1 は 3 つとも `branch=main` を見る。README を読む場所は作業中のフォルダ（`dev`）にした（印を main に向ける直しは `dev` に入り、`main` に入るのはオーナーが次に OK したとき）。「先頭」は最初の 20 行にした（Daihon と Kantoku は先頭にロゴがあり、印は 15 行め。readme-ci-badge のメモ）。
  - **s3-c2 は、印の画像を取りに行く形から、印の指すワークフローが main で走ることを手元で見る形に変えた**。id は同じ（印が実際に動くかを見る、という意味は同じで、確かめ方を外に出ない形にした）。印が「通った」と出るかは、とりまとめ役が push のあとにブラウザで見る。
  - **s4-c1・s4-c2 は、ci-result-record の形に合わせた**: `by` は `ci`、根拠に run の URL・commit・`run_checked: false`。様子とページには「CI の記録」と「道具は run を確かめていない」の語で出る。とりまとめ役が、ci-record-pin が入ったあとに `daihon check spike headless-linux --go --reason <根拠> --ci-run <run の URL> --commit <commit>` で記録し直すと通る。
  - after に ci-record-pin を足した（Kantoku と Sakka が `by: ci` の記録を読めるようになってから記録するため）。
  - **直す前に落ちるか**: s2-c1〜s2-c3・s4-c1・s4-c2 は、いまの Daihon（`daihon ci` が無い、`by` が `model`）で落ちる。s1-c1〜s1-c3・s3-c1〜s3-c3 は、いまの作業中のフォルダでも通る見込み（Daihon と Kantoku と Sakka の README には、もう `branch=main` の印がある）。定義を変えたので、どれも検証待ちに戻る。
  - **確かめる手順**（前と同じく修正ループでは回さない）: readme-ci-badge → ci-result-record → ci-record-pin が入り、とりまとめ役が push して CI が回ったら、3 つの CI のログの `test result:` を読んで `daihon ci record … --tests <通過>,<失敗>` で記録し、headless-linux も記録し直し、Gekidan のサブモジュールを指し直してから、`kantoku watch --scenario linux-ci-pass` を走らせる。
  - Gekidan の README の「`linux-ci-pass` は、まだ通っていない（残りは README の CI の印と、CI の結果を記録する口）」の文（readme-ci-facts の r4・s1-c3）は、この行が通ってから、Sakka が事実に合わせて直す行を書く（12/9 のメモのとおり）。作る側の行の開発役は、この文を変えない。
- 2026-12-11（3 時台）: この行が通った（とりまとめ役の知らせ。事実）。readme-ci-badge・ci-result-record・ci-record-pin が入り（Daihon の `dev` は 1591b3a、Kantoku は ee302b1、Sakka は 7b4504e、Gekidan は c534b8d）、3 つの CI はどれも成功で、ログの `test result:` は Daihon 138・Kantoku 570・Sakka 96 passed、どれも 0 failed。とりまとめ役が 3 つの run をテストの数つきで `daihon ci record` で記録し（`by: ci`、打った者は `orchestrator`、`run_checked: false`）、headless-linux も `--ci-run` で記録し直した（前は仮に `by: model`）。そのあと修正ループなしで `kantoku watch --scenario linux-ci-pass` を 1 回走らせ、11 個とも通った（どれも強いモデルの確かめ）。チェックの定義は変えていない。
  - 上の宿題の行（Gekidan の README の文）は、readme-linux-ci-passed として足し、readme-ci-facts の r4・s1-c3 を直した。
  - **これからの運び**（事実。とりまとめ役の知らせ）: Gekidan の `dev` のサブモジュールの指す先を動かすたびに、とりまとめ役が、その commit の CI のログを読んで `daihon ci record` で記録してから、Gekidan に入れる（s2-c1〜s2-c3 は、Gekidan が指している commit の記録を見るため。記録が無い commit を指すと、この行は落ちる）。
  - オーナーの言葉（12/11。取り次ぎ）: 「E（CI の記録を、目印のあるエージェントも打てる）は、それでかまいません。ただ、main とタグの前は、今までどおり、ログを読んで表に書いてください。」（main とタグの前は、`daihon ci record` に加えて、今までどおりログを読んで表に書く。）
  - quick-start-ci は、まだ GitHub を見に行くチェックのまま。CI の記録を読む形にするかは、あとで相談する（今回は直していない。Gekidan 自身の CI は「Quick start」と「gekidan のビルドとテスト」の 2 つ）。

## 変更の要約
- 2026-12-09: push のあとに見張りだけで確かめる行にし、Sakka も dev を見て、README の一文は手元で見る形にした
- 2026-12-11: 見張りが GitHub に出ず CI の記録を読む形にし、印は 3 つとも main、テストの数まで見るようにした
