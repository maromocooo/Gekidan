---
id: own-scripts-no-mac-tools
---

## 概要
Gekidan 自身の台本には、ページを文字にするのに macOS にしかない道具を使うチェックの文と再実行用スクリプトが残っていて、Linux の機械や Linux の CI ではそのまま回らない。残っているのは、ブラウザで台本を読むページを確かめるシナリオ（browser-view）だけ。12/9 にオーナーが決めた「OS に依存するコマンドは避ける」に合わせて、そこから macOS にしかない道具を外す。
外すのは、チェックの文を書く Sakka と、スクリプトを書き直す見張りの強いモデルの仕事で、開発役が直すコードは無い。だからこの行は修正ループでは回さない。
人が実機で確かめた記録（人の確認）は検証待ちに戻さない。
これが入ると、上の portable-scripts（Linux でも回ることを見張りだけで確かめる行）が通る見込み。

## 要件
- r1: browser-view のチェックの文（操作）に、macOS にしかない道具（ページを文字にする `textutil` など）が出てこない
- r2: browser-view の再実行用スクリプトに `textutil` が無く、どのスクリプトもいまのチェックの定義で書かれている（古いスクリプトが残っていない）
- r3: browser-view の再実行用スクリプトで、macOS にしかないコマンドを実際に打つものは、そのコマンドより前に OS を確かめ、macOS でないときは理由を標準エラーに 1 行出して終了コード 77 で抜ける
- r4: 置き換えたあとも、手元の macOS で、browser-view の自動の確認がモデルなしの見張りで通る
- r5: browser-view の人の確認の文は変えず、その記録は検証待ちに戻らない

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

### Step 2: 手元の macOS でも通ったまま
- [auto] s2-c1: `cd ~/Gekidan && daihon status --json` を実行し、`browser-view` を読む → 自動の確認がどれも「通った」で記録の `by` が `script`、検証待ち（定義が変わった）のチェックが無く、人の確認（`s4-c1`・`s4-c2`・`s4-c3`）も検証待ちでない
  - covers: r4, r5
  - title: browser-view が、手元の macOS でモデルなしで通ったまま

## メモ
- 2026-12-11（3 時台）: 詳細を書いた（とりまとめ役の依頼。作る順の見込みは readme-linux-ci-passed → gekidan-answer-stdin → spike-undecided-keep-box → この行）。中身は 12/9 の portable-scripts のメモ「own-scripts-no-mac-tools のやり方」（Sakka の案）をもとにした。12/9 のオーナーの決まりは「OS に依存するコマンドは避ける」。
- **数え直した事実**（Sakka が 12/11 に台本を読んで数えた）: `textutil` は、browser-view のチェックの行 8 つ（`s1-c1`・`s1-c14`・`s2-c1`・`s2-c2`・`s2-c3`・`s2-c5`・`s2-c6`・`s2-c7`）に 1 か所ずつと、browser-view の再実行用スクリプト 22 個に 123 か所。合わせて 131 か所（とりまとめ役の数と同じ）。22 個のうち、チェックの行に `textutil` が無いのにスクリプトが使っているのは 14 個（`s1-c2`・`s1-c3`・`s1-c6`・`s1-c8`・`s1-c9`・`s1-c10`・`s1-c13`・`s1-c15`・`s2-c4`・`s3-c1`・`s3-c2`・`s3-c3`・`s3-c4`・`s3-c10`）。ほかのシナリオのチェックの行と再実行用スクリプトには `textutil` は無い（portable-scripts 自身のものを除く。メモや概要の経緯の文にはある）。browser-view の人の確認（`s4-c1`〜`s4-c3`）の行には無い。
- **作り方**（作るのは Sakka と見張り。修正ループの順番待ちには入れない。入れると開発役は何も直せずに「台本」と報告して止まる。見張り直しで「前から落ちていた」として入ったら、とりまとめ役が外す口で外す）:
  1. とりまとめ役が、検証待ちに戻る数（browser-view の自動の確認 22 個）と、強いモデルで確かめ直す時間の見積もりをオーナーに出す（12/9 のメモのとおり。fix-in-parallel のときと同じ）。
  2. Sakka が browser-view のチェックの文を直す（この行の番が来たときの Sakka の回。今回はまだ直していない）。8 つの行の `textutil -convert txt -stdout X > Y` を、どの OS にもある `sed -e 's/<[^>]*>/ /g' X > Y` に置き換える（12/3 に real-check-once で使った書き方）。14 個の行には、操作の終わりに「（ページは `sed -e 's/<[^>]*>/ /g'` で文字にして読む）」の一言を足して定義を変える（いまの作りでは、スクリプトが作り直されるのは定義のハッシュが変わったときだけのため。Kantoku に作り直す口を足す案は、使うのがこの 1 回なので勧めない。12/9 の Sakka の案のまま）。人の確認の行は変えない。チェックの id は変えない。
  3. 2 の直後に、とりまとめ役が、強いモデルを使える見張りを `--scenario browser-view` で回す。作り直すスクリプトは script-os-rule と script-lint の決まりで書かれる。
  4. 修正ループなしで `kantoku watch --scenario own-scripts-no-mac-tools` を走らせ、続けて portable-scripts も同じく見張る。
- 2 と 3 を離さない: 2 で 22 個が検証待ちに戻ると、browser-view は「作業中」になり、browser-view に after で依存する行に `blocked_by` が出る。ほかの行の修正ループの見張り直しにも検証待ちが並ぶ。だから、今回の回では browser-view のチェックの文を直していない（Sakka の判断。作る順の見込みでは、まだ前に 3 本ある）。
- `sed` で文字にすると、`textutil` と違って `<style>`・`<script>` の中身も文字として残る（12/9 のメモ）。「1 回だけ出る」のような数を見るチェックで数え違いが出たら、強いモデルが作り直すときに落ちたと出る。そのときは、ページの側で文字だけの書き出しを足す行を、Sakka がオーナーと相談して足す（この行の範囲には入れていない）。
- **直す前で落ちるか**（オーナーの決まり）: s1-c1 は 8 つの行に `textutil` があるので落ちる。s1-c2 は 22 個のスクリプトに `textutil` があるので落ちる。s1-c3 も、いまは `textutil` を打つ 22 個が OS を確かめていないので落ちる（作り直しで `textutil` が消えれば、出るスクリプトが無くなって通る）。s2-c1 は、いまの browser-view が全部通っているので、いまも通る**守りのチェック**（作り直しのあとも通ったままかを見る）。
- portable-scripts の s2-c1・s2-c2 は、この行の詳細と再実行用スクリプトを探す範囲から外している。この行の s1-c3 は、道具の名前を探す文字列を持つので、自分のスクリプトに当たらないよう browser-view のスクリプトだけを見る。
- リスクフラグの条件にはどれも当たらない（手元の台本を読むだけ。Linux で実際に回すことは own-ci-linux で見る）。
- **聞きたいこと**（この行を書くのには要らないが、2 の前に決めておくと確かめ直しが 1 回で済む。決まるまでは、どちらも入れない）:
  - `~/Gekidan` の置き場所の前提を外す書き換え（own-script-anywhere のメモの A。12/4 にオーナーが「A は portable-scripts と一緒にやる形で OK」とした）を、この行の 2 にまとめるか。browser-view の 8 つの行は `~/Gekidan/.tmp/…` と `~/Gekidan/Daihon/examples/v2` を打っているので、まとめると同じ 22 個の作り直しで済む。まとめないなら、own-script-anywhere のときにもう一度作り直しになる。
  - own-check-gekidan-target（チェックの文を直して強いモデルに作り直させる回）も同じ回にまとめるか。

## 変更の要約
- 2026-12-11: browser-view からページを文字にする macOS の道具を外し、作り直したスクリプトで通ったままかを見る確かめを書いた
