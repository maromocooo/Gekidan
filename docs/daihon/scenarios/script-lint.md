---
id: script-lint
---

## 概要
再実行用スクリプトは、Kantoku の見張りが呼ぶ強いモデルが書く（初めて確かめるとき、定義が変わったとき、落ちた理由を切り分けて作り直すとき）。12/2 と 12/3 に、強いモデルが変数のすぐ後ろに全角のかっこやかぎかっこを続けて書いたスクリプトが、macOS の bash 3.2 で変数名を読み違えて落ちた。製品は直っていたのに、通るはずのチェックが 6 個落ち、修正ループの開発役が試行を使い切って詰まりになった。
これを 2 つの直しで防ぐ。1 つ目は、書き方の決まりを強いモデルに伝えるだけでなく、書いた直後にモデルを使わない機械的な検査（文法の検査と、変数のすぐ後ろに ASCII でない文字が続く書き方の検査）を通し、引っかかったら使わずに書き直させること。2 つ目は、見張りが「前回と同じ失敗」を終了コードだけでなく落ちた理由でも見分け、理由が変わったら切り分けに回すこと。今は、作っていないための落ちとスクリプトの書き方の落ちが、終了コードが同じなので同じ失敗と見なされ、作り直しに回らない。
いまある Gekidan の台本のスクリプトは、12/3 にオーナーの指示で置き換え済み。このシナリオが確かめるのは、これから強いモデルが書くスクリプトが検査を通ってから使われることと、落ちた理由の見分け方。

## 要件
- r1: Kantoku が強いモデルに再実行用スクリプトを書かせるときの指示（初めて確かめる・作り直す・切り分けのどれでも）に、「変数は `${code}` のように波かっこで囲んで書く。とくに変数のすぐ後ろに日本語などの文字が続くときは必ず囲む」がある
- r2: 強いモデルが書いたスクリプトは、置く前（今のスクリプトを置き換える前）に、モデルを使わずに 2 つの検査を通す: (a) `bash -n` の文法の検査、(b) `$名前` のすぐ後ろに ASCII でない文字が続く書き方の検査。初めて確かめるときも、切り分けで作り直すときも同じ
- r3: 検査に引っかかったスクリプトは置かず、引っかかった行と直し方を添えて、同じ見張りの中で強いモデルに書き直させる（次の見張りに回さない）。見張りの出力にも、検査に引っかかって書き直させたことが出る
- r4: 強いモデルに返す直し方は言語で分ける: bash と Perl の中は `${名前}` に直す。awk や jq の中は `${…}` と書けないので、変数と日本語のあいだを区切る書き方に直す。検査そのものは言語を見分けない単純な形のままでよい
- r5: 書き直させるのは、1 つのチェックにつき同じ見張りの中で 2 回まで（最初に書かせた分と合わせて、強いモデルに書かせるのは 3 回まで）。2 回書き直しても検査に引っかかるときは、そこで打ち切ってスクリプトを置かず、そのチェックは検査に通らなかったことと引っかかった行を理由に出し、「通った」にしない
- r6: 見張りが「前回と同じ失敗」として切り分けを飛ばすのは、前回の記録がスクリプトでの落ちで、終了コードに加えて落ちた理由（出力の最後の 1 行）も同じときだけ。理由が違えば、終了コードが同じでも切り分けに回す
- r7: r5 で書き直しを打ち切ったチェックは、詰まりとして知らせる（stuck-notify と同じ形で、同じ試験用の出力先に書き、同じ中身を Sakka への発見として残す）。書き直しが止まらずに使用量が減り続けるのを防ぐため

## ステップ

### Step 1: 書き方の検査に引っかかったスクリプトは、書き直させてから使う
- [auto] s1-c1: `~/Gekidan/.tmp/try-lint-tools/fake-strong.sh` に偽の強いモデルを作る。偽物は、標準入力で受けたプロンプトを `~/Gekidan/.tmp/try-lint-tools/prompts/` に通し番号のファイルで残し、プロンプトの `チェック <id>:` の行で同じチェックについて何回目かを数え、プロンプトに書かれた下書きの場所（`.kantoku/` の下）に bash の本文を書いて、`KANTOKU_VERIFY_RESULT: passed` と `KANTOKU_VERIFY_CAUSE: script` を出す。書く本文は `FAKE_MODE` で変わる: 既定は 1 回目が `set -euo pipefail; x=ok; echo "「$x」"`（悪い書き方）、2 回目からが `set -euo pipefail; x=ok; echo "「${x}」"`。`syntax` は 1 回目が `set -euo pipefail; if true; then echo ok`（`fi` が無い）、2 回目からが同じよい本文。`always-bad` は毎回悪い書き方。`diagnose-unknown` は下書きを書かずに `KANTOKU_VERIFY_RESULT: failed` と `KANTOKU_VERIFY_CAUSE: unknown` を出す。`diagnose-script` は既定と同じ（悪い書き方の文字列は、偽物の本文も探す文字列も、この再実行用スクリプト自身が検査に引っかからないよう、`$` を別の変数に入れてつないで作る）。続けて `rm -rf ~/Gekidan/.tmp/try-lint ~/Gekidan/.tmp/try-lint-tools/prompts && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-lint && cd ~/Gekidan/.tmp/try-lint && printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md && git init -q && git add -A && git commit -qm base` のあと `KANTOKU_STRONG_MODEL="cmd:sh $HOME/Gekidan/.tmp/try-lint-tools/fake-strong.sh" PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行する → 足した `s2-c2` が `passed` になり、`prompts/` の中で `チェック s2-c2:` を含むプロンプトが 2 つあり、見張りの出力に `s2-c2` の 1 回目のスクリプトが検査に引っかかって書き直させたことが出る。`daihon/state/scripts/session-start/s2-c2.sh` は `bash -n` を通り、`echo "「${x}」"` があり、`$x」` は無い
  - covers: r2, r3
- [auto] s1-c2: 続けて `prompts/` の、`チェック s2-c2:` を含むプロンプトを番号の順に 2 つ読む → 1 つ目に、変数は `${code}` のように波かっこで囲み、とくに変数のすぐ後ろに日本語などの文字が続くときは必ず囲む、という決まりがある。2 つ目に、検査に引っかかった行（`echo "「$x」"`）と、言語で分けた直し方（bash と Perl の中は `${名前}` に直す、awk と jq の中は変数と日本語のあいだを区切る書き方に直す）がある
  - covers: r1, r3, r4

### Step 2: 文法の検査と、書き直しの打ち切り
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-lint2 ~/Gekidan/.tmp/try-lint-tools/prompts && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-lint2 && cd ~/Gekidan/.tmp/try-lint2 && printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md && git init -q && git add -A && git commit -qm base` のあと、s1-c1 で作った偽の強いモデルを `FAKE_MODE=syntax` で使って `FAKE_MODE=syntax KANTOKU_STRONG_MODEL="cmd:sh $HOME/Gekidan/.tmp/try-lint-tools/fake-strong.sh" PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --force --json` を実行する → `s2-c2` が `passed` になり、`チェック s2-c2:` を含むプロンプトが 2 つあって、2 つ目に `bash -n` が出した文法の誤りの知らせがある。`daihon/state/scripts/session-start/s2-c2.sh` は `bash -n` を通る
  - covers: r2, r3
- [auto] s2-c2: `rm -rf ~/Gekidan/.tmp/try-lint3 ~/Gekidan/.tmp/try-lint-tools/prompts && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-lint3 && cd ~/Gekidan/.tmp/try-lint3 && printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md && git init -q && git add -A && git commit -qm base` のあと、s1-c1 で作った偽の強いモデルを `FAKE_MODE=always-bad` で使って同じ `kantoku watch` を 1 回実行し、`ls daihon/state/scripts/session-start`、`jq -r '.checks["s2-c2"].result.state // "なし"' daihon/state/scenarios/session-start.json`、`cat .kantoku/notifications.jsonl`、`ls daihon/state/findings` を実行する → 見張りは終わり、`prompts/` の中で `チェック s2-c2:` を含むプロンプトはちょうど 3 つ（最初に書かせた 1 つと、書き直しの 2 つ）。見張りの出力の `s2-c2` に、検査に通らなかったことと引っかかった行 `echo "「$x」"` が出る。`ls` に `s2-c2.sh` は無く、`jq` は `passed` ではない。`notifications.jsonl` に、`kind` が `stuck` で、本文に `s2-c2` と、2 回書き直しても検査に通らなかったことと、引っかかった行がある知らせがある。`daihon/state/findings` に、`kind` が `stuck` で `check` が `s2-c2` の発見がある
  - covers: r5, r7

### Step 3: 前回と同じ失敗かを、落ちた理由まで比べて見分ける
- [auto] s3-c1: 続けて s1-c1 の `~/Gekidan/.tmp/try-lint` で、`daihon/state/scripts/session-start/s2-c2.sh` の先頭の 3 行（見出しの行）を残して本文を `echo 'まだ作っていない' >&2; exit 1` に置き換え、`rm -rf ~/Gekidan/.tmp/try-lint-tools/prompts` のあと、偽の強いモデルを `FAKE_MODE=diagnose-unknown` で使って同じ `kantoku watch` を 2 回実行する → 2 回とも `s2-c2` が `failed` で、理由に「まだ作っていない」があり、`prompts/` の中で `チェック s2-c2:` を含む切り分けのプロンプトは 1 つだけ（2 回目は、終了コードも理由も同じなので切り分けに回らない）
  - covers: r6
- [auto] s3-c2: 続けて `s2-c2.sh` の本文を、同じく先頭の 3 行を残して `echo 'x: unbound variable' >&2; exit 1` に置き換え、`rm -rf ~/Gekidan/.tmp/try-lint-tools/prompts` のあと、`FAKE_MODE=diagnose-unknown` で同じ `kantoku watch` を 1 回実行する → `s2-c2` が `failed` で、理由に `unbound variable` があり、`チェック s2-c2:` を含む切り分けのプロンプトが 1 つあって、その中のスクリプトの出力に `unbound variable` がある（終了コードは前回と同じ 1 だが、理由が違うので切り分けに回る）
  - covers: r6
- [auto] s3-c3: `rm -rf ~/Gekidan/.tmp/try-lint4 ~/Gekidan/.tmp/try-lint-tools/prompts && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-lint4 && cd ~/Gekidan/.tmp/try-lint4 && printf '%s\n' '- [auto] s2-c2: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる' >> daihon/scenarios/session-start.md && git init -q && git add -A && git commit -qm base` のあと、s1-c1 で作った偽の強いモデルを既定の `FAKE_MODE` で使って同じ `kantoku watch` を 1 回実行し、`s2-c2` を `passed` にする。続けて `daihon/state/scripts/session-start/s2-c2.sh` の先頭の 3 行（見出しの行）を残して本文を `echo 'もう一度落とす' >&2; exit 1` に置き換え、`rm -rf ~/Gekidan/.tmp/try-lint-tools/prompts` のあと、`FAKE_MODE=diagnose-script` で同じ `kantoku watch` を 1 回実行する（試験台を毎回作り直すので、このチェックだけを続けて何回走らせても同じになる。切り分けで、強いモデルが「スクリプトのせい」と答えて作り直しを出す。1 回目の作り直しは悪い書き方） → 2 回目の見張りのあと、`s2-c2` が `passed` になり、`s2-c2.sh` は `bash -n` を通って `echo "「${x}」"` があり `$x」` は無い。`チェック s2-c2:` を含むプロンプトが 2 つあり、1 つ目（切り分けの依頼）に `${code}` の決まりがあり、2 つ目に検査に引っかかった行 `echo "「$x」"` と言語で分けた直し方がある
  - covers: r1, r2, r3

## メモ
- 2026-12-03（オーナー）: 「2 つの直し」（スクリプトを書くときの決まり「変数は `${code}` の形で書く」と、「前回と同じ失敗か」を理由でも見分けること）を前に動かし、小さなシナリオとして切り出した。決まりを伝えるだけでなく、強いモデルが書いた直後にモデルなしの検査（`bash -n` と、`$名前` のすぐ後ろに ASCII でない文字が続く書き方）を通し、引っかかったら使わずに書き直させる（オーナー）。直し方は言語で分ける（bash と Perl は `${名前}`、awk と jq は区切る書き方）。検査は単純な形のままでよい（オーナー）。
- portable-scripts の r7（`${code}` の決まり）と s1-c3 は、このシナリオの r1 に移した（portable-scripts には記録が無かった）。二重に書かない。
- いまある Gekidan の台本のスクリプトに同じ検査をかけた結果（12/3、とりまとめ役が手で）: 114 個のうち `bash -n` で落ちるものは 0、書き方の検査に引っかかるのは 80 か所（50 個）。オーナーの指示で、とりまとめ役がモデルを使わずに機械的に `${名前}` に置き換えた（置き換えの時点で残っていたのは 76 か所・48 個。置き換えの前後で、台本全体のモデルなしの見張りの結果が同じ）。いまあるスクリプトを直すことはこのシナリオの要件にしていない。
- 偽の強いモデル（`KANTOKU_STRONG_MODEL` の `cmd:`）を使うのは、テストで本物のモデルを呼ばない決まりのため。偽物のプロンプトの控えは台本の写しの外（`~/Gekidan/.tmp/try-lint-tools/prompts/`）に置く（見張りは、強いモデルが下書きの場所の外のリポジトリを変えたら答えを使わないため）。
- このシナリオのチェックの文には悪い書き方（`$x」`）が出てくるが、このシナリオの再実行用スクリプトも検査を通らないと置かれない。スクリプトの中では、悪い書き方の文字列を `$` と残りをつないで作る（s1-c1 に書いた）。
- 見本の写しの `session-start` には、ほかに未検証の `s1-c3` があり、偽の強いモデルはそちらでも呼ばれる。チェックは `チェック s2-c2:` を含むプロンプトだけを数える。
- 書き直しを何回で打ち切るかは決めていない（作る側に任せる。r5 は「数回で」とだけ書いた）。書き直させるのを同じ見張りの中で行うか、次の見張りに回すかも作る側に任せる。どちらでも s1-c1 は 1 回の見張りで通ることを見ているので、次の見張りに回す作りなら s1-c1 の定義を直す。
  - 2026-12-03（11 回目。オーナー）: 書き直させるのは同じ見張りの中（お勧めどおり）。同じ見張りの中での書き直しは 2 回までにして、それでも検査を通らなければ、そのチェックは詰まりとして知らせる（書き直しが止まらずに使用量が減り続けるのを防ぐため）。上の「作る側に任せる」2 つは、これで決まった。r3・r5 を書き直し、r7 を足した。
  - 書き直しの 2 回は、最初に書かせた分を数えない（オーナーの「書き直しは 2 回まで」をそのまま読んだ。強いモデルに書かせるのは 1 つのチェックで 3 回まで）。s2-c2 はプロンプトがちょうど 3 つあることで確かめる。
  - 見張りに前からある「スクリプトの作り直し（切り分け）は見張り 3 回で 1 回」という上限とは別の数え方（とりまとめ役が確かめた事実）。こちらは、書かせたスクリプトが検査に引っかかったときの、同じ見張りの中での書き直しの回数。
  - 仮決め（Sakka）: 詰まりの知らせは stuck-notify の「設定した時間より長く落ち続けたら」を待たずに、打ち切ったその見張りで出す（書き直しの回数を使い切ったので、待っても解けないため）。`.kantoku/notices.json` で詰まりの知らせを有効にしていなくても出すかは決めていない。s2-c2 は設定を置かずに確かめるので、設定が要る作りにするなら s2-c2 の準備に `notices.json` を足す。
  - 定義を変えた記録のあるチェックは s2-c2 だけ（書き直しの上限と詰まりの知らせを足した。検証待ちに戻る）。s1-c1 は 1 回の見張りで通ることを前から見ているので変えていない。
- 落ちた理由は、今の見張りが記録の理由に使っている「出力の最後の 1 行」と同じものにした（Sakka の仮決め）。
- 2026-12-03（11 回目）: s3-c3 は、前は s3-c1・s3-c2 が残した試験台 `try-lint` を続けて使っていたので、作り直さずに s3-c3 だけを 2 回続けて走らせると、1 回目の作り直しが「見張り 3 回で 1 回」の数に残って 2 回目が落ちた（12/3 の修正ループで開発役が報告した食い違い。見張りのふつうの順では通る）。修正ループは落ちたチェックだけを走らせ直すので、s3-c3 は自分の試験台 `try-lint4` を毎回作り直す形に書き直した（Sakka の判断。定義が変わるので検証待ちに戻る）。確かめること（理由の違う落ちから切り分け → 作り直し → 検査 → 書き直し → 通る）は変えていない。前回の記録は「通った」になるが、通ったあとの落ちは r6 の「前回と同じ失敗」に当たらないので切り分けに回る。
  - s3-c1・s3-c2 も前のチェックが残した試験台と記録に頼っているので、同じように 2 回続けて走らせると落ちうる。実際に落ちてはいないので、今回は変えていない（変えるなら同じく自分の試験台を作る形にする）。
- P1 は、書き方の落ちで修正ループが詰まると毎日の作業が止まるため（12/2・12/3 に実害。Sakka の案）。リスクフラグの条件にはどれも当たらない（シェルのスクリプトの静的な検査には ShellCheck などの前例がある。手元の macOS の bash で確かめられる）。
