---
id: own-scripts-no-mac-tools
---

## 概要
Gekidan 自身の台本には、ページを文字にするのに macOS にしかない道具を使うチェックの文と再実行用スクリプトが残っていて、Linux の機械や Linux の CI ではそのまま回らない。残っているのは、ブラウザで台本を読むページを確かめるシナリオ（browser-view）だけ。12/9 にオーナーが決めた「OS に依存するコマンドは避ける」に合わせて、そこから macOS にしかない道具を外す。
外すのは、チェックの文を書く Sakka と、スクリプトを書き直す見張りの強いモデルの仕事で、開発役が直すコードは無い。だからこの行は修正ループでは回さない。
人が実機で確かめた記録（人の確認）は検証待ちに戻さない。
同じ回で、browser-view のチェックの文とスクリプトから、Gekidan を決まった置き場所（ホームの下の Gekidan）に置いている前提も外す（オーナーの答え「まとめる」）。どちらもスクリプトを作り直すので、1 回の作り直しで済む。
これが入ると、上の portable-scripts（Linux でも回ることを見張りだけで確かめる行）が通る見込み。

## 要件
- r1: browser-view のチェックの文（操作）に、macOS にしかない道具（ページを文字にする `textutil` など）が出てこない
- r2: browser-view の再実行用スクリプトに `textutil` が無く、どのスクリプトもいまのチェックの定義で書かれている（古いスクリプトが残っていない）
- r3: browser-view の再実行用スクリプトで、macOS にしかないコマンドを実際に打つものは、そのコマンドより前に OS を確かめ、macOS でないときは理由を標準エラーに 1 行出して終了コード 77 で抜ける
- r4: 置き換えたあとも、手元の macOS で、browser-view の自動の確認がモデルなしの見張りで通る
- r5: browser-view の人の確認の文は変えず、その記録は検証待ちに戻らない
- r6: browser-view の自動の確認の文（操作と期待）と再実行用スクリプトが、`~/Gekidan`・`$HOME/Gekidan` を直接指さず、リポジトリのルート（再実行用スクリプトのカレントディレクトリ）から辿る。作業用のフォルダは、リポジトリのルートの `.tmp/` の下に `mktemp -d` で作るか、`mktemp -d` だけで作る

## ステップ

### Step 1: チェックの文とスクリプトから macOS の道具が外れている
- [auto] s1-c1: リポジトリのルートで、`docs/daihon/scenarios/browser-view.md` のうちチェックの行（`- [auto]` か `- [manual` で始まる行）だけを対象に、`textutil` の語を探す → 当たる行が 1 つも無い
  - covers: r1
  - title: browser-view のチェックの文に、ページを文字にする macOS の道具が無い
- [auto] s1-c2: リポジトリのルートで、`grep -rl textutil docs/daihon/state/scripts/browser-view` と `daihon validate` を実行する → `grep` は何も出さずに終了コード 1 で終わり、`daihon validate` の出力に `docs/daihon/state/scripts/browser-view/` を含む `V2-STATE-SCRIPT` の行が無い
  - covers: r2
  - title: browser-view のスクリプトに textutil が無く、どれもいまの定義で書かれている
- [auto] s1-c3: リポジトリのルートで `grep -rlE 'osascript|pbcopy|pbpaste|sw_vers|plutil|launchctl|mdfind|ditto|textutil|date -j|stat -f' docs/daihon/state/scripts/browser-view` を実行し、出たスクリプトを 1 つずつ読む → 出たスクリプトのうち、macOS にしかないコマンドを実際に打つもの（コメントの中に名前があるだけのもの、別の OS でも動く書き方へ落ちる形を持つもの、名前を文字列として探すだけのものを除く）はどれも、`uname -s` などで OS を確かめて macOS でないときに理由を標準エラーに 1 行出して `exit 77` する行を、そのコマンドより前に持っている（出たスクリプトが無ければ、それで通る）
  - covers: r3
  - title: macOS の道具を打つスクリプトが残るなら、別の OS では 77 で抜ける
- [auto] s1-c4: リポジトリのルートで、`docs/daihon/scenarios/browser-view.md` のうち自動の確認の行（`- [auto]` で始まる行）だけを対象に、`~/Gekidan` と `$HOME/Gekidan` の語を探し、`grep -rlE '~/Gekidan|\$HOME/Gekidan' docs/daihon/state/scripts/browser-view` を実行する → チェックの行に当たる行が 1 つも無く、`grep` は何も出さずに終了コード 1 で終わる
  - covers: r6
  - title: browser-view のチェックとスクリプトが、決まった置き場所の Gekidan を指さない

### Step 2: 手元の macOS でも通ったまま
- [auto] s2-c1: リポジトリのルートで `daihon status --json` を実行し、`browser-view` を読む → 自動の確認がどれも「通った」で記録の `by` が `script`、検証待ち（定義が変わった）のチェックが無く、人の確認（`s4-c1`・`s4-c2`・`s4-c3`）も検証待ちでない
  - covers: r4, r5
  - title: browser-view が、手元の macOS でモデルなしで通ったまま

## メモ
- 2026-12-11（3 時台）: 詳細を書いた（とりまとめ役の依頼。作る順の見込みは readme-linux-ci-passed → gekidan-answer-stdin → spike-undecided-keep-box → この行）。中身は 12/9 の portable-scripts のメモ「own-scripts-no-mac-tools のやり方」（Sakka の案）をもとにした。12/9 のオーナーの決まりは「OS に依存するコマンドは避ける」。
- **数え直した事実**（Sakka が 12/11 に台本を読んで数えた）: `textutil` は、browser-view のチェックの行 8 つ（`s1-c1`・`s1-c14`・`s2-c1`・`s2-c2`・`s2-c3`・`s2-c5`・`s2-c6`・`s2-c7`）に 1 か所ずつと、browser-view の再実行用スクリプト 22 個に 123 か所。合わせて 131 か所（とりまとめ役の数と同じ）。22 個のうち、チェックの行に `textutil` が無いのにスクリプトが使っているのは 14 個（`s1-c2`・`s1-c3`・`s1-c6`・`s1-c8`・`s1-c9`・`s1-c10`・`s1-c13`・`s1-c15`・`s2-c4`・`s3-c1`・`s3-c2`・`s3-c3`・`s3-c4`・`s3-c10`）。ほかのシナリオのチェックの行と再実行用スクリプトには `textutil` は無い（portable-scripts 自身のものを除く。メモや概要の経緯の文にはある）。browser-view の人の確認（`s4-c1`〜`s4-c3`）の行には無い。
- **作り方**（作るのは Sakka と見張り。修正ループの順番待ちには入れない。入れると開発役は何も直せずに「台本」と報告して止まる。見張り直しで「前から落ちていた」として入ったら、とりまとめ役が外す口で外す）:
  1. とりまとめ役が、検証待ちに戻る数（browser-view の自動の確認 22 個。12/11 の答え (1) で 29 個になった。数は下の「(2) の数」）と、強いモデルで確かめ直す時間の見積もりをオーナーに出す（12/9 のメモのとおり。fix-in-parallel のときと同じ）。
  2. Sakka が browser-view のチェックの文を直す（この行の番が来たときの Sakka の回。今回はまだ直していない）。8 つの行の `textutil -convert txt -stdout X > Y` を、どの OS にもある `sed -e 's/<[^>]*>/ /g' X > Y` に置き換える（12/3 に real-check-once で使った書き方）。14 個の行には、操作の終わりに「（ページは `sed -e 's/<[^>]*>/ /g'` で文字にして読む）」の一言を足して定義を変える（いまの作りでは、スクリプトが作り直されるのは定義のハッシュが変わったときだけのため。Kantoku に作り直す口を足す案は、使うのがこの 1 回なので勧めない。12/9 の Sakka の案のまま）。人の確認の行は変えない。チェックの id は変えない。
  3. 2 の直後に、とりまとめ役が、強いモデルを使える見張りを `--scenario browser-view` で回す。作り直すスクリプトは script-os-rule と script-lint の決まりで書かれる。
  4. 修正ループなしで `kantoku watch --scenario own-scripts-no-mac-tools` を走らせ、続けて portable-scripts も同じく見張る。
- 2 と 3 を離さない: 2 で 22 個が検証待ちに戻ると、browser-view は「作業中」になり、browser-view に after で依存する行に `blocked_by` が出る。ほかの行の修正ループの見張り直しにも検証待ちが並ぶ。だから、今回の回では browser-view のチェックの文を直していない（Sakka の判断。作る順の見込みでは、まだ前に 3 本ある）。
- `sed` で文字にすると、`textutil` と違って `<style>`・`<script>` の中身も文字として残る（12/9 のメモ）。「1 回だけ出る」のような数を見るチェックで数え違いが出たら、強いモデルが作り直すときに落ちたと出る。そのときは、ページの側で文字だけの書き出しを足す行を、Sakka がオーナーと相談して足す（この行の範囲には入れていない）。
- **直す前で落ちるか**（オーナーの決まり）: s1-c4 は、browser-view のチェックの行 10 行と s1-c4 のスクリプトに `~/Gekidan` があるので落ちる。s1-c1 は 8 つの行に `textutil` があるので落ちる。s1-c2 は 22 個のスクリプトに `textutil` があるので落ちる。s1-c3 も、いまは `textutil` を打つ 22 個が OS を確かめていないので落ちる（作り直しで `textutil` が消えれば、出るスクリプトが無くなって通る）。s2-c1 は、いまの browser-view が全部通っているので、いまも通る**守りのチェック**（作り直しのあとも通ったままかを見る）。
- portable-scripts の s2-c1・s2-c2 は、この行の詳細と再実行用スクリプトを探す範囲から外している。この行の s1-c3 は、道具の名前を探す文字列を持つので、自分のスクリプトに当たらないよう browser-view のスクリプトだけを見る。
- リスクフラグの条件にはどれも当たらない（手元の台本を読むだけ。Linux で実際に回すことは own-ci-linux で見る）。
- **オーナーの答え**（2026-12-11 の 18 時ごろ。本人の言葉を、とりまとめ役が取り次いだもの）: 「(1) は、まとめる。(2) は、Sakka に数を出してもらってから決めます。回すのは、急ぎません。」
  - (1) を受けて、r6 と s1-c4 を足し、s2-c1 の `cd ~/Gekidan` を「リポジトリのルートで」に直した。作り方の 2 で、browser-view のチェックの文から `~/Gekidan` も外す（下の「(2) の数」の「この行だけ」の 6 個と 1 個）。今回の回では、browser-view のチェックの文はまだ直していない（オーナーが (2) を決めてから回すため。とりまとめ役の頼み）。
  - 書き換え方（作り方の 2 で Sakka がする）: `~/Gekidan/.tmp/try-view…` の決まった名前の作業用フォルダは、`ROOT=$(pwd)` のあと `mkdir -p "$ROOT/.tmp"; D=$(mktemp -d "$ROOT/.tmp/try-view.XXXXXX")` の形に、`~/Gekidan/Daihon/examples/v2` は `"$ROOT/Daihon/examples/v2"` に、`~/Gekidan/Daihon/src` のような道具のソースは `"$ROOT/Daihon/src"` にする。`cd ~/Gekidan` は「リポジトリのルートで」にする。スクリプトにだけ `~/Gekidan` がある s1-c4 は、操作の終わりに「（作業用のフォルダはリポジトリのルートの `.tmp/` の下に作る）」の一言を足して定義を変える。
- **(2) の数**（Sakka が 2026-12-11 の 18 時台に台本を読んで数えた。時間は 12/4 のとりまとめ役の数〔強いモデルの確かめ直しは 1 個あたり中央値 79 秒、平均 121 秒〕で見積もった）:
  - この行だけ（(1) をまとめた形）: 対象は browser-view の 1 シナリオ。自動の確認 42 個のうち、検証待ちに戻って作り直すのは 29 個（`textutil` を使う 22 個、チェックの文に `~/Gekidan` があって 22 個に入らない 6 個〔`s1-c5`・`s1-c12`・`s1-c16`・`s1-c18`・`s1-c19`・`s1-c20`〕、スクリプトにだけ `~/Gekidan` がある 1 個〔`s1-c4`〕）。作り直すスクリプトも 29 個。確かめ直しは 40 分〜1 時間ほど。人の確認 3 個は戻らない。
  - (2) を own-check-gekidan-target のとおりに読むと、足す数は 0: own-check-gekidan-target はもう「通った」で、12/9 に gekidan をビルドするチェックの文 54 個を直し、スクリプトも作り直し済み（いまの形式チェックで、それらのスクリプトに古いものは無い）。まとめる作業が残っていない。
  - (2) を「`~/Gekidan` の前提を外す書き換え（own-script-anywhere のメモの A）を台本全体でも同じ回にする」と読むなら: 自動の確認の行のうち `~/Gekidan`・`$HOME/Gekidan` を含むのは 47 のシナリオに 180 行（browser-view の 10 行とこの行の 1 行を含む。12/4 の「通っているもの 124 個」は、そのあと行が増えた分だけ多くなった）。browser-view とこの行を除くと、46 のシナリオに 169 行で、この分が検証待ちに戻る。再実行用スクリプトで `~/Gekidan` を含むのは 58 個（browser-view は 1 個）。チェックの文に無くてスクリプトにだけあるものは、文に一言足して定義を変える（数は書き換えるときに数える。多くは 169 行の中に入っている見込み）。確かめ直しは 169 個で 3 時間 40 分〜5 時間 40 分ほど。合わせると、この行の 29 個と足して 198 個、4 時間 20 分〜6 時間 40 分ほど。
  - どちらに読むかで答えが変わるので、聞きたいことに入れた（下の Q-g）。
- **聞きたいこと**（答えが来るまで、browser-view のチェックの文は直さない）:
  - Q-g (2) で決めること: (1) この行だけで回す（browser-view の 29 個。40 分〜1 時間）。ほかのシナリオの `~/Gekidan` は own-script-anywhere のときに外す【お勧め: 一度に検証待ちに戻る数が少なく、ほかの行の修正ループの見張り直しに検証待ちが並ばない。own-check-gekidan-target は済んでいて、まとめるものが残っていない】／(2) 台本全体の `~/Gekidan` もこの回で外す（198 個。4 時間 20 分〜6 時間 40 分。own-script-anywhere の A をここで済ませる。夜のあいだに回す形）。
- **聞きたかったこと**（前の回の問い。答えは上）:
  - `~/Gekidan` の置き場所の前提を外す書き換え（own-script-anywhere のメモの A。12/4 にオーナーが「A は portable-scripts と一緒にやる形で OK」とした）を、この行の 2 にまとめるか。browser-view の 8 つの行は `~/Gekidan/.tmp/…` と `~/Gekidan/Daihon/examples/v2` を打っているので、まとめると同じ 22 個の作り直しで済む。まとめないなら、own-script-anywhere のときにもう一度作り直しになる。
  - own-check-gekidan-target（チェックの文を直して強いモデルに作り直させる回）も同じ回にまとめるか。

## 変更の要約
- 2026-12-11: browser-view からページを文字にする macOS の道具を外し、作り直したスクリプトで通ったままかを見る確かめを書いた
- 2026-12-11: 同じ回で、browser-view が決まった置き場所の Gekidan を指さないことの確かめを足した
