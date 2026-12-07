---
id: quick-start
---

## 概要
Gekidan を初めて知った人が、好きな場所に clone して、数行のコマンドだけで見本の台本を 1 回見張れるようにする。見本の試験台には、わざと作っていない所があり、見張りがそこを見つけて止まるのを見るのが、最初の体験の中身になる（オーナー）。
今は、サブモジュールの取得に GitHub の ssh の鍵が要り、道具のビルドと置き場所は手元で手作業で決めていて、見張りの打ち方も README に無い。決まった置き場所や手で張ったリンクに頼らず、モデルも鍵も使わずに、clone からここまでが通るようにする。
見本のあと自分のプロジェクトへ進む人が、見張りの出す次の一手を見本の中でそのまま打って戸惑わないことと、修正ループの判定が何を言い、何を言わないか（差分の中身は見ない）を知っていることも、初めての人が読む所に含める（オーナー、12/5）。
公開の線の条件 2 で、Mac と、Linux の CI の両方で確かめる（オーナー）。このシナリオでは、Mac での確認と、Linux の CI の設定の中身までを確かめる。CI が実際に走って通ったかは push のあとでしか分からないので、このシナリオが通って merge と push が済んだあとに、quick-start-ci で確かめる。

## 要件
- r1: サブモジュールの URL が https で、GitHub に ssh の鍵を登録していない人も、サブモジュールごと clone できる
- r2: Gekidan の `README.md` に Quick start の節があり、コマンドは 1 つのコードブロックに 5 行以内（空行と注釈を除く）で、clone から見本の台本の見張りまでが並ぶ。前もって要るもの（git と Rust）が節の中に書いてあり、`sudo`・決まった置き場所（`~/Gekidan`・`$HOME/Gekidan`）・モデルの鍵は出てこない
- r3: Quick start のコマンドは、clone した場所がどこでも、`daihon`・`kantoku`・`sakka` を clone の中でビルドしてそのまま使う。前もって PATH に道具を置いたり、手でリンクを張ったりしなくてよい
- r4: Quick start の見張りは、見本の台本（`Daihon/examples/v2`）を clone の中の git で無視している作業用のフォルダに写し、試験台の `sample-cli` を使える状態で、モデルなしで 1 回見張る。`session-start` の自動の確認は再実行用スクリプトで通り、`session-handoff` は試験台の未完成の `handoff` のところで落ち、出力の最後に、止まったチェックと、そこが見本の試験台でわざと作っていない所であることが出る
- r5: Quick start を打ち終えても、clone の中（サブモジュールの中を含む）の git で追跡しているファイルは変わらない（見本の原本は変わらない）
- r6: README の Quick start の節に、見張りが止まった所は見本の試験台でわざと作っていない所であることが書いてある
- r7: Gekidan に GitHub Actions の Linux（ubuntu-latest）で走る CI の設定があり、README の Quick start のコマンドを README から読み出して打つ（clone の行は、CI が取ったその commit を clone する形にしてよい。サブモジュールは `.gitmodules` の URL から https で取る）。CI は `main` への push と pull request のたびに走り、`permissions: contents: read` で、`pull_request_target` を使わず、使うアクションは `actions/checkout` と `actions/cache` だけで、`sudo` と `apt` を使わない。Linux で走るほかの CI の設定（あとから足すものを含む）も、Quick start は打たなくてよいが、この走るきっかけ・権限・アクション・`sudo` と `apt` の決まりは同じに守る
- r9: Quick start のコマンドは、`CARGO_TARGET_DIR` が設定されていれば、cargo がそこに作った実行ファイルを使う（ふだんからビルドの置き場を変えている人の手元でも動き、置き場を残せば 2 回目からは変わった所だけがビルドされる）
- r10: Quick start の見張りの出力の最後の案内に、「スクリプトの作り直しが要る」と出たチェック `session-handoff/s1-c1` の名前と、それも見本の一部（チェックの定義を変えたあとの見え方を見せるため、わざと古い再実行用スクリプトを置いている）であることが 1 行で出る
- r11: 英語と日本語の README の Quick start の節（コマンドのコードブロックのあと）に、`session-handoff` の `s1-c1` の「スクリプトの作り直しが要る」も見本の一部で、わざと古い再実行用スクリプトを置いていることが 1 行で書いてある
- r12: 英語と日本語の README の、自分のプロジェクトで使い始める節の `kantoku fix` の項目（`[y/N]` のある項目）か、そのすぐ次の項目に、修正ループの判定は台本のチェックが通ったことを言うだけで差分の中身は見ないことと、merge の前に差分を読むことが、1 文で書いてある
- r13: 英語の README の Quick start の節で、`session-handoff/s1-c1` について書いた所が、出る文が日本語なのは道具の出力が日本語だから、と説明していて、見本の台本の言葉だから、とは書いていない
- r14: Quick start の見張りの最後の案内に、見張りが出した「次に打つコマンド」の行は自分のプロジェクトで使うときの形で（README の『自分のプロジェクトで使い始める』）、見本では打たなくてよいことが 1 行で出る

## ステップ

### Step 1: README と clone の入口
- [auto] s1-c1: リポジトリのルートで `cat .gitmodules` を実行し、`README.md` の Quick start の節を読む → `.gitmodules` の 3 つの `url` がどれも `https://github.com/maromocooo/` で始まる。Quick start の節に、git と Rust が要ることが書いてあり、コマンドのコードブロックは 1 つで、空行と `#` で始まる注釈を除いて 5 行以内、最初の行が `git clone --recurse-submodules https://github.com/maromocooo/Gekidan.git` で、`sudo`・`~/Gekidan`・`$HOME/Gekidan`・`ANTHROPIC`・`OPENAI` はどこにも無い。コードブロックのあとの段落に、見本の試験台の名前 `sample-cli` と、未完成の所 `handoff` がどちらもコードとして書いてあり、見張りがそこで止まるのはわざとだと英文で書いてある（英語の README なので、日本語の言い回しでは探さない）
  - covers: r1, r2, r6
  - title: clone の入口が https で、Quick start が数行にまとまっている
- [auto] s1-c2: リポジトリのルートで、`README.md` と `README.ja.md` の Quick start の節を読む → どちらも、節の中のコマンドのコードブロックの外に `s1-c1`（`session-handoff/s1-c1` の形でもよい）がコードとして書いてある。`README.ja.md` では、その `s1-c1` のある文に「わざと」の語がある（英語の `README.md` は言い回しでは探さず、コードの名前で見る）
  - covers: r11
  - title: README の Quick start に、作り直しが要る s1-c1 も見本の一部だと書いてある
- [auto] s1-c3: リポジトリのルートで、`README.md` と `README.ja.md` の、`## Quick start` の次の `## ` 見出しの節を読む → どちらも、コードブロックの外の箇条書きのうち、`kantoku fix` と `[y/N]` がどちらもインラインコードとして出ている項目か、そのすぐ次の項目に、`README.md` では `diff` か `diffs` の語（大文字と小文字は区別しない。`different` などは数えない）が、`README.ja.md` では「差分」の語があり、その語のある項目に `merge` の語もある（言い回しでは縛らず、この語で見る）
  - covers: r12
  - title: 自分のプロジェクトの節に、判定は差分を見ないので merge の前に差分を読む、と書いてある
- [auto] s1-c4: リポジトリのルートで `README.md` の Quick start の節を読み、コマンドのコードブロックの外で `s1-c1` がコードとして出ている行を含む段落（空行で区切ったひとまとまり）を見る → その段落に `language of the sample script` の文字の並びが無く、`Japanese` の語と、`tool` で始まる語（`tools` など）か `kantoku` のコードがある（英語の README なので、日本語の言い回しでは探さない）
  - covers: r13
  - title: 英語の Quick start で、日本語で出る理由が道具の出力だと書いてある

### Step 2: Mac で、好きな場所から見本を見張る
- [auto] s2-c1: リポジトリのルートで、前の写し `.tmp/qs-mac/elsewhere/gk` を消してから、作業中の中身（commit していない変更を含み、git で無視しているもの（`target/` など）と `.tmp/` を除く。サブモジュールの中も同じ）を更新日時を保ったまま（`rsync -a` や `cp -p` など）同じ場所に写し、写しの中で `git init -q && git add -A && git commit -qm base` を実行してから、PATH から `.tools/bin` を外し（`command -v kantoku` が何も出さない状態で）、`CARGO_TARGET_DIR` をリポジトリのルートの `.tmp/qs-mac/cargo-target` の絶対パスにして（この置き場は消さずに残す）、README の Quick start のコマンドのうち `git clone` と `cd` の行を除いた残りを、写しの一番上のフォルダで上から順に打つ（clone の代わりに写しを使うので、サブモジュールはただのフォルダになる） → ビルドと見張りが最後まで走り、`.tmp/qs-mac/cargo-target/release/` に `daihon`・`kantoku`・`sakka` があって、写しの中には `target` という名前のフォルダができていない。見張りの出力に、`session-start` の `s1-c1` と `s1-c2` が通ったことと、`session-handoff` の `s1-c2` が落ちたことが出て、最後の数行に、止まったチェックと、そこが見本の試験台でわざと作っていない所であることが出る
  - covers: r3, r4, r9
  - title: 好きな場所の写しで、数行のコマンドで見本が見張れて未完成の所で止まる
- [auto] s2-c2: 続けて写しの中で `git status --porcelain` を実行し、作業用のフォルダの見本の写し `.quick-start/example/` で `jq -r '.checks["s1-c1"].result.by' daihon/state/scenarios/session-start.json` を実行する → `README.md` の Quick start の節のコードブロックの外に `.quick-start/example/` がコードとして書いてある（日本語の言い回しでは探さず、パスで探す）。`git status --porcelain` は何も出さない（追跡しているファイルは変わっていない）。`jq` は `script`
  - covers: r4, r5
  - title: Quick start のあとも、追跡しているファイルが変わらない
- [auto] s2-c3: 続けて写しの一番上のフォルダで、PATH から `.tools/bin` を外し、`CARGO_TARGET_DIR` を `s2-c1` と同じ絶対パスにしたまま、`scripts/watch-example.sh` をもう一度打つ（ビルドは打たない） → 終了コードは 1 で、出力のうち、見張りのあとに出る最後の案内（`==> 見張りが止まったチェック:` の行から最後まで）に `session-handoff/s1-c1` が出て、その行か、すぐ下の行に「見本」か「わざと」の語がある
  - covers: r10
  - title: 見本の見張りの最後の案内に、作り直しが要る s1-c1 も見本の一部だと出る
- [auto] s2-c4: 続けて写しの一番上のフォルダで、PATH から `.tools/bin` を外し、`CARGO_TARGET_DIR` を `s2-c1` と同じ絶対パスにしたまま、`scripts/watch-example.sh` をもう一度打つ（ビルドは打たない） → 終了コードは 1 で、出力のうち最後の案内（`==> 見張りが止まったチェック:` の行から最後まで）より前に `次に打つコマンド:` の行があり、最後の案内の中に「自分のプロジェクトで使い始める」と「見本」の語をどちらも含む 1 行がある
  - covers: r14
  - title: 見本の見張りの最後の案内に、次に打つコマンドは見本では打たなくてよいと出る

### Step 3: Linux の CI の設定
- [auto] s3-c1: リポジトリのルートで `ls .github/workflows/` を実行し、出たファイルのうち `ubuntu-latest` で走るものを 1 つずつ作業中のフォルダのまま読む（`origin` や `git show` は使わない。commit していない変更を含む） → そのファイルが 1 つ以上あり、どのファイルも、`runs-on: ubuntu-latest` で、`on:` に `main` への `push` と `pull_request` があり、`pull_request_target` は無く、`permissions:` が `contents: read` だけで、`uses:` は `actions/checkout` と `actions/cache` だけで、`sudo` と `apt` はどこにも無い。そのうちの少なくとも 1 つに、README の Quick start のコマンドを README から読み出して打つ手順がある
  - covers: r7
  - title: Gekidan の CI の設定が、README の Quick start を Linux で打つ形になっている

## メモ
- 2026-12-04（昼）: 詳細を書いた（公開の線の条件 2。とりまとめ役の依頼）。オーナーの言葉は「好きな場所に clone して、数行のコマンドで見本の台本を 1 回見張れる（quick-start）。Mac と、Linux の CI の両方で確かめる」。
- 範囲（とりまとめ役の読み。代理回答で、オーナーの言葉ではない）: 条件 2 に要るのは、見本の台本と道具が置き場所によらず動くこと。Gekidan 自身の台本（`docs/daihon/`）のチェックの文と再実行用スクリプトから `~/Gekidan` を外すことは、ここに入れず、別の行 own-script-anywhere に分けた。一覧のメモの「この段で `~/Gekidan` の前提を必ず外す」（オーナー）は消していない。分け方をオーナーに確かめる（聞きたかったこと）。
- 仮決め（Sakka）: 「数行」を 5 行以内（clone と `cd` を含む）にした。速さや容量の目標ではないので `numeric-target` は立てない。ビルドの時間の目標も決めていない。
- 仮決め（Sakka）: セットアップのスクリプトの名前、道具を置く場所（clone の中のどこか）、見本の写しを置く作業用のフォルダの場所は作る側が決め、README に書く。チェックは README に書かれたコマンドと場所を見る。
- `third-party-app` は、Linux の確認を GitHub Actions に頼り、clone を GitHub に頼るため。先行調査は、GitHub Actions の Linux で kantoku をビルドして見本の台本を見張れることを確かめた headless-linux（可）を共有する。https でのサブモジュールの clone は GitHub の決まった動きで、quick-start-ci の CI の run でも確かめる。push のあとの確認を quick-start-ci に分けたあとも、clone の入口を GitHub に頼り、GitHub Actions の設定を書くので、このフラグは残した（Sakka の判断）。
- Mac の確認（Step 2）は、ネットワークから clone せず、作業中の中身を写して確かめる。ネットワークから clone すると push していない変更を確かめられず、修正ループの中で通せないため（とりまとめ役が確かめた事実）。手元の作業は `~/Gekidan` の中だけなので、写す先は `.tmp/` の下。写す道具（`rsync` など）は作る側に任せる。`.tmp/` はオーナーの別の台本があるので写さない。
  - 写しはただのフォルダなので、セットアップのスクリプトは、サブモジュールの git が無くても動く必要がある（`git submodule` を打つなら、無いときに止まらないように）。
  - 写しは毎回作り直すが、ビルドの置き場（`CARGO_TARGET_DIR`）は `.tmp/qs-mac/cargo-target` に残して使い回す。写すときに更新日時を保つので、中身が同じファイルは作り直されず、2 回目からは変わった所だけがビルドされる。cargo の取得の置き場（`~/.cargo`）も共有される。写す先の場所を毎回同じにするのも、置き場を使い回すため。
  - `CARGO_TARGET_DIR` を絶対パスにするのは、相対パスだと cargo が打った場所から数え、写しの中に置き場ができてしまうため。
- 時間の見直し（2026-12-04 昼。とりまとめ役が確かめた事実と代理回答による）: 再実行用スクリプトは、採用の前に 2 回続けて走って 1 回 60 秒まで、見張りでは 1 本 300 秒まで。s2-c1 は 1 回の修正ループで少なくとも 3 回（採用の前の 2 回と、merge の前の見張り直し）走る。何も無い所から 3 つをビルドすると 60 秒を超える見込み（Linux の CI で kantoku-cli だけで 2 分 17 秒。Mac は計っていない）なので、ビルドの置き場を残して 2 回目から速くする形にした。上限（60 秒・300 秒）はこのシナリオのために変えない（代理回答）。
  - 置き場が空のとき（初めての確認、`.tmp/` を片づけたあと）の 1 回目は、何も無い所からのビルドになる。初めての確認は強いモデルが手順を踏むので、そこで置き場ができ、採用の前の 2 回は置き場がある状態で走る見込み（計ってはいない）。
  - 何も無い所からのビルド（r3 の「clone の中でビルドしてそのまま使う」）は、Linux の CI が確かめる。はじめは s3-c2 で覆っていたが、push のあとの確認を quick-start-ci に分けたので、そちらの r2 で確かめる（このシナリオの r3 は s2-c1 が覆う）。
- 2026-12-04（昼の見直し。とりまとめ役が確かめた事実と代理回答による）: はじめの Step 3 は `origin/main` の CI の設定（s3-c1）と、その commit の run（s3-c2）を読んでいた。修正ループの開発役は commit も push もせず、判定が「merge しない」のあいだ、とりまとめ役は merge も push もしない。Gekidan の CI は `main` への push と pull request でだけ走り、pull request を作る権限はいまは無い。そのため、この 2 つは push の前には通らず、このシナリオが門を通れなかった。
  - s3-c1 は、作業中のフォルダの CI の設定を読む形に直した（id はそのまま。確かめる中身は同じで、読む場所だけを変えた）。
  - s3-c2 と r8 は、新しい行 quick-start-ci に移した（その行の s1-c2 と r2）。s3-c2・r8 の id は、このシナリオでは使い回さない。
  - オーナーの「Mac と、Linux の CI の両方で確かめる」は、Mac をこのシナリオ、Linux の CI を quick-start-ci で確かめる。公開の線の条件 2 は、2 つとも通って満たされる。
  - 記録は 1 つも無かったので、検証待ちに戻ったものは無い。
- CI が README から Quick start を読み出して打つのは、README と CI の打ち方がずれないようにするため（Sakka の案）。
- Gekidan の CI はまだ無い。ここで最初の CI（Linux の job）ができる。own-ci-watch（macOS で自分の台本を見張る job）は、別の job として同じファイルにも別のファイルにも足せる（own-ci-watch の s1-c1 は `macos-latest` で走るファイルを探す）。CI の決まり（`permissions: contents: read`、`pull_request_target` を使わない、管理者の権限を使わない、アクションは `actions/checkout` と `actions/cache` だけ）はオーナーの決めごと。
- `.gitmodules` を https にしても、オーナーの手元の clone のサブモジュールの `origin` は変わらない（`git submodule sync` を打たないかぎり）。push の先は今のまま。
- 見本の試験台は、既定では `handoff` と `watch` が未実装（`SAMPLE_CLI_FULL=1` のときだけ使える）。モデルなしの見張りでは、`session-handoff` の `s1-c1` は定義が変わってスクリプトが古いのでモデルが要るに数えられ、`s1-c2` が未完成の `handoff` で落ちる。`done-notify` の自動の確認も未完成の `watch` で落ちるので、出力の最後の「止まったチェック」に並んでよい。
- 2026-12-04（12:30 のあと。readme-english の修正ループの判定「merge しない」の仕分け。とりまとめ役が確かめた事実と代理回答による。オーナーの新しい言葉は無い）: readme-english で `README.md` が英語になり、日本語は `README.ja.md` に移った。s1-c1 と s2-c2 の再実行用スクリプトが、英語の `README.md` を日本語の語（「試験台」「わざと」「止ま」、「見本の写し」）で探して落ちた。チェックの文はどの言葉の README かを決めていなかったので、台本の側の食い違いと仕分けた。
  - 直し方は、英語の `README.md` を読むと決め、言葉に頼らない目印（`sample-cli`・`handoff`・`.quick-start/example/` のコード）で見る形にした（代理回答の (b)）。CI が読むのも、公開の入口も英語の `README.md` なので、同じものを確かめるため。日本語の `README.ja.md` を読む形（代理回答の (a)）は、入口と違うものを見ることになるので選ばなかった（Sakka の判断）。README を日本語に戻す直しはしない（オーナーの条件 3）。
  - 見本の写しの場所は、はじめ作る側に任せていた（上の仮決め）が、README に `.quick-start/example/` と決まったので、s2-c2 ではその場所を名指しし、README にそのパスが書いてあることも確かめる形にした。
  - s1-c1・s2-c2 は定義が変わったので検証待ちに戻る。次の見張りで強いモデルが英語の `README.md` で確かめ直し、スクリプトを書き直す。モデルなしの見張り直しでは「モデルが要る」に数えられ、落ちたには数えない（recheck-before-merge の r4）。
- このシナリオの新しいチェックは、`~/Gekidan` を文に書かず、リポジトリのルート（再実行用スクリプトのカレントディレクトリ）からの場所で書いた（own-script-anywhere の向き。fix-in-parallel のオーナーの答え (3) のため）。
- 2026-12-05（Issue #32）: Quick start の見張りで出る `session-handoff/s1-c1` の「スクリプトの作り直しが要る」は、見本がわざと置いている古いスクリプト（形式の仕様書と Daihon のテストが、見本の警告 `V2-STATE-SCRIPT` と「`s1-c1` が古い」を期待している）。直さずに、`scripts/watch-example.sh` の最後の案内と、英語・日本語の README の Quick start の段落に 1 行足すことにした（オーナーの 12/5 の判断「見本はそのままにして、案内を 1 行足す」）。見本・試験台・Kantoku の見張りの出力の文は変えない。r10・r11 と s1-c2・s2-c3 を足した。
  - いま通っている 4 個のチェックの文は変えていない（とくに s2-c1 はビルドを含む重いチェックなので）。
  - s2-c3 は s2-c2 と同じ「続けて写しの中で」の形にし、ビルドの済んだ写しで `scripts/watch-example.sh` だけを打ち直す（数秒で終わる。とりまとめ役が確かめた事実）。案内が記録からチェックを拾う形か、決め打ちの文かは作る側に任せる（代理回答）。
  - 言い回しで縛るのは最小にした: スクリプトの案内は「見本」か「わざと」、日本語の README は「わざと」。英語の README はコードの名前 `s1-c1` だけで見る（このシナリオの流儀）。
- 2026-12-05（11 時ごろのオーナーの言葉。とりまとめ役の依頼）: 「先に、README を 1 回だけ触って、次の 2 つをまとめて直してください（チェックが検証待ちに戻るので、1 回で済ませたいです）。修正ループの説明に 1 文足す。『判定は、台本のチェックが通ったことを言うだけで、差分の中身は見ない。merge の前に差分を読む』。Quick start の『(the message is printed in Japanese, the language of the sample script)』を、道具の出力が日本語、という正しい言い方に直す」「道具はそのままにして、scripts/watch-example.sh の最後の案内に 1 行足してください。文は『この 2 行は、自分のプロジェクトで使うときの形です（README の『自分のプロジェクトで使い始める』）。見本では打たなくて構いません』のように」。見本のページを 1 コマンドで見る案は Issue #45 に積んだ（この台本には書かない）。
  - 足したもの: r12・s1-c3（修正ループの判定の限界）、r13・s1-c4（日本語で出る理由）、r14・s2-c4（見本では打たなくてよい行）。README を触る修正ループを 1 回にするため、3 つとも quick-start に置いた（Sakka の判断。r12 の場所は readme-own-project の節だが、分けると README を 2 回触ることになる。s2-c4 は s2-c1 のビルド済みの写しを使うので quick-start から動かせない）。いま通っているチェックの文は 1 つも変えていない。
  - 作る側へ: s1-c3 の 1 文にインラインコードを足すなら英語と日本語で同じ名前に（readme-own-project の s3-c1）。新しい項目にするなら節の最後に置かない（readme-own-project の s2-c1・s1-c3 が最後の項目を見る）。英語の README のコードブロックの外にひらがなとカタカナを書かない（readme-english の s1-c1）。Project status の修正ループの項目と Kantoku の README には、今回は書き足さない（とりまとめ役の代理回答のお勧め。オーナーに確かめる）。s2-c4 の 1 行を「次に打つコマンド」が出なかったときにも出すかは作る側に任せる。
- 2026-12-07（gekidan-ci の修正ループの判定「merge しない」の仕分け。とりまとめ役が確かめた事実と代理の答えによる。オーナーの新しい言葉は無い）: gekidan-ci で、Quick start とは別のワークフローのファイル（`gekidan.yml`。gekidan をビルドしてテストするだけ）が足された。s3-c1 は `ubuntu-latest` で走るファイルの**どれにも**「README の Quick start を読み出して打つ手順」を求めていたので、新しいファイルがその 1 つだけに当たらず落ちた。ほかの期待（権限・走るきっかけ・外の部品・`sudo` と `apt`）には当たっていた。チェックの文が、Linux の CI のファイルが 1 つだけだと思い込んでいたので、台本の側の食い違いと仕分けた。
  - 直し方は代理の答えのとおり: 安全の側の期待はどのファイルにも掛けたまま残し、Quick start を打つ手順は少なくとも 1 つにあればよい、に s3-c1 を言い換えた（id はそのまま）。あとから足すワークフローにも、権限は読むだけ・外の部品は 2 つだけ・管理者の権限を使わない、が掛かり続ける。`gekidan.yml` が無くてもあっても通る。r7 にも、ほかの Linux の CI の設定が同じ決まりを守ることを書き足した。gekidan-ci の側（r2 の別のファイルにする仮決め）は変えていない。
  - s3-c1 は定義が変わったので検証待ちに戻り、再実行用スクリプトは作り直される。

## 変更の要約
- 2026-12-04: Mac の確認はビルドの置き場を残して使い回し、2 回目から速くした
- 2026-12-04: CI の設定は手元のファイルで確かめ、CI の実行の確認は別の行に移した
- 2026-12-04: 英語の README を読む形にし、日本語の言い回しでなく名前と場所で見るようにした
- 2026-12-05: 作り直しが要る古いスクリプトも見本の一部だと、最後の案内と README に出る確認を足した
- 2026-12-05: 判定は差分を見ないこと、日本語で出る理由、見本で打たなくてよい行の確認を足した
- 2026-12-07: Linux の CI が複数でも、安全の決まりは全部に、Quick start は 1 つにあればよいとした
