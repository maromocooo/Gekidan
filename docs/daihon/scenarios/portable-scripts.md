---
id: portable-scripts
---

## 概要
Gekidan は OSS として公開し、オーナーのコードは Linux の機械にもある。ところが Gekidan 自身の台本の再実行用スクリプトには、ページを文字にするのに macOS にしかない道具を使うものがあり、Linux の機械や Linux の CI ではそのまま回らない。その道具は、Sakka が書いたチェックの文そのものにも入っている。
macOS にしかない道具を、どの OS にもある道具に置き換えて、同じスクリプトが Linux でも回るようにする。あわせて、これから書くチェックの文とスクリプトに OS に依存するコマンドが入り込まないよう、書くときの決まりを、チェックの文を書く Sakka と、スクリプトを書く強いモデルへの指示の両方に入れる。OS に依存するコマンドをどうしても使うときは、別の OS では落ちたにせず、確かめられないこととして抜ける。

## 要件
- r1: Gekidan 自身の台本の再実行用スクリプトが、macOS にしかない道具（ページを文字にする `textutil` など）を使わない
- r2: Gekidan 自身の台本のチェックの文（操作）にも、macOS にしかない道具が出てこない
- r3: macOS にしかないコマンドをどうしても使う再実行用スクリプトは、OS を確かめて、macOS でないときは理由を 1 行出して終了コード 77 で抜ける
- r4: Sakka のスキルの、チェックの文を書くときの決まりに「OS に依存するコマンドは避け、使うときは別の OS では終了コード 77 で抜ける」がある
- r5: Kantoku が強いモデルに再実行用スクリプトを書かせるときの指示に「OS に依存するコマンドは避け、使うときは別の OS では終了コード 77 で抜ける」がある
- r6: 置き換えたあとも、手元の macOS で、置き換えたチェックがモデルなしの見張りで通る

## ステップ

### Step 1: 書くときの決まりがある
- [auto] s1-c1: `git -C ~/Gekidan/Sakka fetch -q origin && git -C ~/Gekidan/Sakka show origin/main:skills/sakka/SKILL.md` を実行して、チェックの書き方の決まりを読む → OS に依存するコマンドを避けることと、使うときは別の OS では終了コード 77 で抜けることが書いてある
  - covers: r4
- [auto] s1-c2: `git -C ~/Gekidan/Kantoku fetch -q origin && git -C ~/Gekidan/Kantoku show origin/dev:crates/kantoku-core/src/watch/strong.rs` を実行して、強いモデルに再実行用スクリプトを書かせる指示の文を読む（指示の文が別のファイルに移っていれば、そのファイルを読む） → OS に依存するコマンドを避けることと、使うときは別の OS では終了コード 77 で抜けることが書いてある
  - covers: r5

### Step 2: macOS にしかない道具が残っていない
- [auto] s2-c1: `cd ~/Gekidan && grep -rn 'textutil' docs/daihon/scenarios docs/daihon/state/scripts` を実行する → 何も出ず、終了コードが 1（チェックの文にも再実行用スクリプトにも `textutil` が無い）
  - covers: r1, r2
- [auto] s2-c2: `cd ~/Gekidan && grep -rlE 'osascript|pbcopy|pbpaste|sw_vers|plutil|launchctl|mdfind|ditto|date -j|stat -f' docs/daihon/state/scripts` を実行し、出たスクリプトを 1 つずつ読む → 出たスクリプトはどれも、OS を確かめて macOS でないときに理由を標準エラーに 1 行出して `exit 77` する行を、そのコマンドより前に持っている
  - covers: r3

### Step 3: 手元の macOS でも通ったまま
- [auto] s3-c1: `cd ~/Gekidan && daihon status --json` を実行し、ページを文字にする道具を置き換えたチェックのあるシナリオ（`browser-view`・`real-check-once`・`recheck-before-merge`）を読む → 置き換えたチェックがどれも「通った」で、記録の `by` が `script`、検証待ち（定義が変わった）のチェックが無い
  - covers: r6

## メモ
- 2026-12-03（オーナー）: textutil など macOS にしかないコマンドを置き換える。決まり「OS に依存するコマンドは避け、使うときは別の OS では終了コード 77 で抜ける」は、Sakka のスキルと、Kantoku が強いモデルにスクリプトを書かせるときの指示の両方に入れる（オーナーが「両方に入れる形で OK」）。
- 終了コード 77 は今も「前提が足りないので確かめられない」の意味で使っている（形式の仕様 18.6）。別の OS で確かめられないのも同じ扱いにする。
- 置き換える範囲と順（Sakka の考え。とりまとめ役の代理回答で Sakka に任された）:
  - まだ記録の無い real-check-once（s1-c2・s2-c2・s4-c1・s4-c2）と recheck-before-merge（s4-c5）のチェックの文は、2026-12-03 にもう置き換えた。確かめ直しの手間が増えないため。
  - browser-view のチェックの文（`textutil` を含む 6 個: s1-c1・s1-c14・s2-c1・s2-c2・s2-c3・s2-c5）は、通った記録があるので今は変えない。browser-view を作り終えたあと、このシナリオに着手する直前に Sakka が置き換える。置き換えるとその 6 個は検証待ちに戻り、強いモデルで確かめ直す。
  - browser-view の再実行用スクリプトで `textutil` を使うのは 20 個あり、うち 14 個はチェックの文に `textutil` が無い（「続けて view.txt を読む」のように前のチェックの結果を読むもの）。チェックの文を変えないので定義ハッシュも変わらず、今の作りでは作り直されない。どう作り直すか（Kantoku に作り直す口を足す、など）は作る側が決める。
- ページを文字にする道具は `sed -e 's/<[^>]*>/ /g'` にした（どの OS にもある）。`textutil` と違って `<style>`・`<script>` の中身も文字として残るので、「1 回だけ出る」のようなチェックで数え違いが出たら、ページの側で文字だけの書き出しを足すことも考える。
- 置き場所 `$HOME/Gekidan` を前提にしたスクリプト（20 個前後）と、チェックの文の `~/Gekidan` は、このシナリオでは変えない（チェックの文を変えると大量に検証待ちに戻るため）。Linux の機械や CI では、そこに Gekidan を置く（リンクを張る）ことで回す（Sakka の仮決め）。
- 手元は macOS で Linux が無いので、Linux で実際に回すことはこのシナリオのチェックでは確かめていない（スクリプトの文字列と、手元の macOS での見張りで確かめる）。そのためリスクフラグは立てていない。
- 2026-12-02 に強いモデルが書いた `"$code）"` が macOS の bash 3.2 で落ちた件（変数は `${code}` と書く）は、同じ決まりに入れられるが、オーナーにまだ確かめていないので要件にしていない。
- 作る順は linux-ci-pass のあと、own-ci-watch の前（オーナー）。after では縛っていない。
