---
id: own-check-gekidan-target
---

## 概要
Gekidan 自身の台本には、入口の gekidan をビルドしてから確かめるチェックが多い。台本全体の見張りは、作業中のフォルダの写しの中でチェックを走らせ、写しはビルドの置き場を作業中のフォルダと共有する（copy-link-build-only。ビルド済みのものを作り直さずに使えるように）。そのため、写しの中で gekidan をビルドすると、作業中のフォルダの gekidan の実行ファイルが、写しのソースから作ったもので上書きされる。写しが消えたあと、その実行ファイルは自分のソースを読めず、修正ループの判定の締めに「道具をいまのソースと比べられない」と出て、その判定では merge できない。とりまとめ役は判定のたびに gekidan を作り直していて、12/8〜12/9 だけでこの理由の出し直しが 4 回あった（GitHub の Issue #66 のもとの原因）。
オーナーの言葉（12/8 夜）「copy-link-build-only の訂正は受け取りました。お勧めのとおり、順の 7 のあとに 1 本足してください。」（訂正とお勧めは、とりまとめ役の言葉で詳細のメモに写した）
この行では、gekidan をビルドするチェックが、作業中のフォルダと共有する置き場ではなく、自分用の置き場でビルドするようにする。台本全体を見張り直しても、作業中のフォルダの gekidan はそのままで、いまのソースと同じと言える状態が続く。

## 要件
- r1: Gekidan 自身の台本のチェックの文のうち、gekidan をビルドするもの（`scripts/build-gekidan.sh` を打つもの。それを打つ準備を名前で呼ぶものを含む）は、ビルドする前に、ビルドの置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `target` でない自分用の場所に決める書き方になっている
- r2: そのチェックの再実行用スクリプトも、`scripts/build-gekidan.sh` を打つ前に `CARGO_TARGET_DIR` をリポジトリのルートの `target` でない場所に決めて渡している。どれも今のチェックの定義で書かれている（古くない）
- r3: ビルドの置き場を作業中のフォルダと共有する別の場所（見張りの写しと同じ形）で、gekidan をビルドするチェックの再実行用スクリプトを走らせても、作業中のフォルダの `target/release/gekidan` の中身は変わらず、`gekidan build-info` の最後の行は「いまのソースと: 同じ」のまま
- r4: `scripts/build-gekidan.sh` と `scripts/tools-dir.sh` の振る舞いは今のまま。`CARGO_TARGET_DIR` が無ければ clone の一番上の `target` に作り（gekidan-status の r1、README の案内）、あればそこに作る

## ステップ

### Step 1: チェックの文とスクリプトが自分用の置き場でビルドする
- [auto] s1-c1: リポジトリのルートで `grep -rnE 'build-gekidan\.sh|準備 G|準備 N' docs/daihon/scenarios` を実行し、出た行のうち、このシナリオの詳細を除くチェックの行（`- [auto]` か `- [manual` で始まる行）で gekidan をビルドするもの（`scripts/build-gekidan.sh` を打つもの、それを打つ準備 G・準備 N をするもの。README の文字を探すだけのものは除く）を 1 つずつ読む → そうした行が 1 つ以上あり、どの行も、`scripts/build-gekidan.sh` を打つ前に `CARGO_TARGET_DIR` をリポジトリのルートの `target` でない自分用の場所に決める書き方になっているか、その書き方の準備をすると読める（準備 G・準備 N を呼ぶ行は、準備を決めた行がその書き方で、呼ぶ行にも自分用の置き場でビルドすることが書いてある）
  - covers: r1
  - title: gekidan をビルドするチェックの文が、どれも自分用の置き場を使う
- [auto] s1-c2: リポジトリのルートで `grep -lE 'scripts/build-gekidan\.sh' docs/daihon/state/scripts/*/*.sh` を実行し、出たスクリプトのうち、このシナリオのものを除き、`scripts/build-gekidan.sh` を実際に打つもの（README の文字を探すだけのものは除く）を 1 つずつ読み、続けて `daihon validate` を実行する → そうしたスクリプトが 1 つ以上あり、どれも、`scripts/build-gekidan.sh` を打つより前に `CARGO_TARGET_DIR` をリポジトリのルートの `target` でない場所に決めて渡している。`daihon validate` の出力に、それらのスクリプトの `V2-STATE-SCRIPT` が無い
  - covers: r2
  - title: gekidan をビルドする再実行用スクリプトが、どれも自分用の置き場を使い、古くない

### Step 2: 写しの中でビルドしても、手元の gekidan は変わらない
- [auto] s2-c1: リポジトリのルートで `ROOT=$(pwd); R="$ROOT/target/release/gekidan"` とし、`"$R" build-info` の最後の行に「同じ」が無ければ（`R` が無いときも）、理由を標準エラーに 1 行出して終了コード 77 で抜ける。続けて `cksum "$R"` の出力を控え、`mkdir -p "$ROOT/.tmp"; C=$(mktemp -d "$ROOT/.tmp/try-own-target.XXXXXX")` に、`scripts/` と `gekidan/`（`gekidan/target` を除く）を同じ場所関係で写し、`ln -s "$ROOT/target" "$C/target"` でビルドの置き場を作業中のフォルダと共有させてから、`C` をカレントにして `bash "$ROOT/docs/daihon/state/scripts/gekidan-build-info/s1-c1.sh"` を実行し（終了コードは問わない）、`rm -rf "$C"` のあと、もう一度 `cksum "$R"` と `"$R" build-info` を実行する → `cksum` の出力が走らせる前と同じで、`build-info` の最後の行が `いまのソースと: 同じ`
  - covers: r3
  - title: ビルドの置き場を共有する写しで gekidan のチェックを走らせても、手元の gekidan は同じまま

### Step 3: ビルドの口は今のまま
- [auto] s3-c1: リポジトリのルートで `T=$(mktemp -d)` のあと、`(unset CARGO_TARGET_DIR; scripts/tools-dir.sh --target; scripts/tools-dir.sh)` と、`CARGO_TARGET_DIR="$T" scripts/build-gekidan.sh > "$T/build.txt" 2>&1; echo "build=$?"` と `"$T/release/gekidan" --version` を実行する → 1 行目がリポジトリのルートの `target` の絶対パス、2 行目がその下の `release`。`build=0` で、`$T/build.txt` の最後の行が `==> できました: $T/release/gekidan`（`$T` は実際のパス）。`--version` の出力が `gekidan ` で始まる
  - covers: r4
  - title: ビルドの口は、置き場の指定が無ければ一番上の target に、あればそこに作る

## メモ
- 2026-12-09: とりまとめ役の依頼で詳細を書いた。オーナーの言葉は概要に写した。そのもとになった、とりまとめ役の訂正とお勧め（オーナーの言葉ではない）:「`copy-link-build-only` は、#66 のもとの原因を消さない。`target/` は、この行のあとも写しと共有するので、チェックが写しの中で `gekidan` をビルドすると、本物の実行ファイルは今までどおり上書きされる。もとの原因を消す直し（`gekidan` をビルドするチェックが、自分用のビルドの置き場を使う）は、まだ行になっていない。お勧めは、順の 7 の 5 本のあとに 1 本足す形。」
- 要件とチェックの向きは**代理の答え**（とりまとめ役の読み）をもとにした。代理の答えは直す所を 2 つ挙げていた: (a) `scripts/build-gekidan.sh`（と `scripts/tools-dir.sh`）がビルドの置き場を環境変数で変えられるようにする、(b) チェックの文を自分用の置き場でビルドする形に直す。
  - **(a) はもうできている**（Sakka が作業中のフォルダで読んで確かめた事実）: `scripts/build-gekidan.sh` は置き場を `scripts/tools-dir.sh --target` で決め、`scripts/tools-dir.sh` は `CARGO_TARGET_DIR` があればそれを、無ければ clone の一番上の `target` を返す。チェックの文の `G="$(scripts/tools-dir.sh)/gekidan"` も、同じ `CARGO_TARGET_DIR` を見て、作った場所を返す。gekidan-version-up の s1-c2 のスクリプトは、もう一時フォルダを置き場にしている（文には書いていないが、強いモデルがそう書いた）。
  - そのため直すのは (b) だけで、**開発役が直すコードは無い**。r4（ビルドの口が今のまま）は、(b) が頼る振る舞いを壊さないための守りの要件にした。
- **作り方**（Sakka の案）: 修正ループでは作らない。**修正ループの順番待ちには入れない**（入れると、開発役は何も直せずに「台本」と報告して止まる）。
  1. とりまとめ役が、強いモデルを使える見張りで、この行の 4 つのチェックを初めて確かめる（スクリプトが作られる）。直す前なので、s1-c1・s1-c2・s2-c1 は落ち、s3-c1 は通るはず（下の「直す前のコードで落ちるか」）。
  2. Sakka が、gekidan をビルドするチェックの文を直す（次の項）。
  3. とりまとめ役が、強いモデルを使える見張りで、文を直したシナリオを回す。定義の変わったチェックのスクリプトが作り直され、確かめ直される。
  4. この行をモデルなしの見張りで回し、4 つとも通ることを見る。
- **Sakka が直すチェックの文**（12/9 の数。直すときに数え直す）: gekidan をビルドするか、準備 G（gekidan-ask の s1-c1 で決めたもの）・準備 N（gekidan-new-project の s1-c1 で決めたもの）を呼ぶチェックの行は、13 のシナリオに 32 行ある（enqueue-when-ready 3、gekidan-answer 1、gekidan-ask-hold 1、gekidan-ask 10、gekidan-build-info 1、gekidan-new-project 5、gekidan-status 2（うち s3-c1 は README を読むだけなので直さない）、gekidan-version-up 1、inside-run-mark 2、new-approve-commit 1、new-spike-commit 1、proxy-answer-choice 2、status-enqueue-ready 2）。再実行用スクリプトで `scripts/build-gekidan.sh` の語を含むものは 57 個あり、answer-by-agent のように、チェックの文には出てこないのにスクリプトがビルドしているものもある。そうした行も探して直す。
  - 書き方の案: `scripts/build-gekidan.sh` を打つ所の前で `export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"` のように、リポジトリのルートの `.tmp/` の下の決まった場所を置き場にする。見張りの写しの `.tmp/` は写しごとにあって作業中のフォルダには漏れない（copy-link-build-only の r1・r2）ので、作業中のフォルダの `target` には書かない。1 回の見張りの中では、最初のチェックだけがビルドし、ほかのチェックは作り直さずに使える（gekidan の依存は serde_json だけなので、写しごとに 1 回のビルドは短い見込み）。`mktemp -d` を毎回使う書き方でもよいが、チェックの数だけビルドが走る。
  - 準備 G・準備 N を呼ぶ行は、準備を決めた行を直しても、呼ぶ行の定義（のハッシュ）は変わらず、スクリプトが作り直されない。そこで、呼ぶ行にも「（gekidan は自分用の置き場でビルドする）」のような短い一言を足して、定義を変える。
  - 直したチェックは検証待ちに戻る（30 個前後）。どれも、直す前の道具でも直したあとの道具でも通る形のまま（置き場が変わるだけ）にする。回す前に、検証待ちに戻る数と確かめ直しの時間の見積もりをオーナーに出す。
- **直す前のコードで落ちるか**（オーナーの決まり）: s1-c1 は、いまのチェックの文が `CARGO_TARGET_DIR` を決めずに `scripts/build-gekidan.sh` を打つので落ちる。s1-c2 は、多くのスクリプト（gekidan-build-info の s1-c1 など）が置き場を決めずに打つので落ちる。s2-c1 は、いまの gekidan-build-info の s1-c1 のスクリプトが、カレントの `target`（作業中のフォルダと共有したもの）でビルドし、ソースの場所が違うので作り直して上書きし、写しを消したあとは「比べられない」になるので落ちる。この 3 つは、1 の初めての確かめで落ちることを見る。s3-c1 は**守りのチェック**で、いまも通るのが正しい（ビルドの口はもう `CARGO_TARGET_DIR` を受ける）。
- s2-c1 は、作業中のフォルダの gekidan が、いまのソースと同じでないと確かめられない（77 で抜ける）。とりまとめ役が判定の前に作り直しているので、ふだんは同じのはず。s2-c1 自身はビルドの口を打たない（打つと、写しの中では、それ自身が作業中のフォルダの gekidan を上書きするため）。
- s2-c1 は、見張りの写しの形（ビルドの置き場の共有）を手で作って、1 つのスクリプトで確かめる。台本全体を見張り直すことは、チェックの中では行わない（見張りの中から同じ台本の見張りを呼ぶことになるため）。台本全体にわたることは、s1-c1・s1-c2 がチェックの文とスクリプトを全部読んで見る。写しの中のビルドの置き場が、作業中のフォルダと共有のリンクでなく写しごとのものになっても、s2-c1 は手で作った写しで見るので、見方は変わらない。
- 写しを `.tmp/` の下に作るのは、チェックが作業用のフォルダをリポジトリのルートからの場所で作る決まり（quick-start のメモ）に合わせたため。`.tmp/` のほかのもの（オーナーが使っている別の台本など）には触らない。
- 中身の比べに `cksum` を使うのは、portable-scripts の決まり（どの OS にもある道具を使う）に合わせたため。
- copy-link-build-only の行の説明・要件・チェックは変えていない（r3 のとおり、ビルドの置き場は今までどおり写しと共有する）。gekidan-outside-source のメモの「この行を入れたあとの Gekidan での動き」（締めに毎回「比べられない」が出る）は、この行が入ると、gekidan をビルドするチェックについては出なくなる見込み。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の、チェックの文とスクリプトの直し）。先行調査は作らない。P1 は代理の答えのお勧めのまま。

## 変更の要約
- 2026-12-09: gekidan をビルドするチェックが自分用の置き場を使うことの確かめを書いた
