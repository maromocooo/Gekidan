---
id: watch-while-editing
---

## 概要
見張りは、強いモデルにチェックを確かめさせる前後でリポジトリの変更を比べ、変わっていたら誰が変えたかを見分けずに、そのチェックの結果を捨てている。先行調査と通し稽古にも同じ見方がある。そのため、見張りの最中に人が人の確認を記録したり、Sakka が台本を書いたり、とりまとめ役が報告を書いたり commit したりするだけで結果が捨てられ、作業が何度も待ちになった（2026-12-03 だけで見張りのチェックが 5 個エラーになり、とりまとめ役は見張りを 4 回止めた）。
見張り・先行調査・通し稽古は、始めた時点の作業中のフォルダの中身（commit していない変更を含む）を別の場所に写して確かめ、作業中のフォルダは最中に変えてよいようにする。結果は作業中のフォルダに書き戻し、人の記録は消さない。最中に変わった分は、次の見張りで確かめ直す。
一方で、強いモデルや Yakusha が自分で製品や台本を変えて「通った」にすることは、今までどおり防ぐ。

## 要件
- r1: 見張り（`kantoku watch`）・先行調査（`kantoku spike run`）・通し稽古（`kantoku rehearse`）は、始めた時点の作業中のフォルダの中身（commit していない変更を含む）を作業中のフォルダとは別の場所に写して確かめる。最中に作業中のフォルダのコードが変わっても、結果は始めた時点の中身を確かめたものになる
- r2: 見張りの最中に作業中のフォルダが変わっても（コードや報告のファイル、台本の中身、人の記録）、強いモデルが確かめたチェックの結果を捨てずに記録する。最中に書かれた人の記録も消えない
- r3: 見張りの最中に作業中のフォルダが変わったときは、見張りの出力に、最中に作業中のフォルダが変わったことと、結果は始めた時点の中身を確かめたものであることと、次の見張りで確かめ直すことが 1 行で出る
- r4: 見張りの最中に作業中のフォルダが変わったら、次の見張りはそれを「変わっていない」として飛ばさず、今の中身を確かめる
- r5: 見張りの最中に定義が変わったチェックは、始めた時点の定義で記録され、「通った」ではなく検証待ちとして出る
- r6: 結果（チェックの記録、再実行用スクリプト、先行調査の結果と試作の箱、通し稽古の記録）は、作業中のフォルダに書かれる
- r7: 強いモデルや Yakusha が自分の確かめている場所でファイルを変えたときは、今までどおり結果を使わない（見張りはリポジトリのファイル、先行調査と通し稽古は台本ディレクトリ）。その変更は作業中のフォルダに持ち込まれない
- r8: 先行調査と通し稽古でも、最中に作業中のフォルダが変わったことで、結果を捨てたり、試作の箱の外のファイルが変わったと注意したりしない
- r9: 写しは、見張りが終われば片づく（落ちたり止められたりしたときは、遅くとも次の見張りで片づく）。作業中のフォルダの git の worktree の一覧とブランチを増やしたまま残さない
- r10: Kantoku の README に、見張り・先行調査・通し稽古が始めた時点の中身（commit していない変更を含む）の写しで走ること、最中に作業中のフォルダを変えてよいこと、結果は作業中のフォルダに書かれること、最中に変わった分は次の見張りで確かめ直すこと、強いモデルや Yakusha が自分で変えたときは今までどおり結果を使わないこと、写しを置く場所とその片づけ方が書かれている

## ステップ

### Step 1: 見張りの最中に作業中のフォルダを変えても、結果が捨てられない
- [auto] s1-c1: 準備として、`~/Gekidan/.tmp/try-wwe-tools/make.sh` に、渡したフォルダへ小さな v2 の台本を作るスクリプトを作る。台本は、ペルソナ `dev`、シナリオ `hello`（詳細に、`cat greeting.txt` で `hi` と出るかを見る自動のチェック `s1-c1`（期待の文は「と出る」で行が終わる）と、見出しつきの見た目の人の確認 `s1-c2`）、先行調査 `hello-box`（期限 2999-12-31、合格条件 `p1`）、`scenarios.md` の `## メモ` からなり、`greeting.txt`（中身は `hi`）と `notes.txt` を置いて `git init` し、全部を commit する。続けて `~/Gekidan/.tmp/try-wwe-tools/fake.sh` に、Kantoku の README の `cmd:` の書き方に従う偽の強いモデルを作る。偽物は、見張りでは `test "$(cat greeting.txt)" = hi` だけの再実行用スクリプトを書いて「通った」と答え、先行調査では自分の場所に `prototypes/hello-box/note.txt` を書いて可（`p1` は満たした）と答え、通し稽古では「辿り着けた」と答える。`WWE_HOLD` にフォルダが渡されたら、答える前にそこへ `started` を作り、同じフォルダに `go` ができるまで（60 秒まで）待つ。`WWE_SELF=1` なら、答える前に自分の場所の `notes.txt` と `daihon/scenarios.md` の末尾に `fake` の行を足す。最後にいつも `WWE_HOLD` のフォルダ（あれば）へ `done` を作る。そのうえで `T=~/Gekidan/.tmp/try-wwe-tools; H=$T/hold1; rm -rf ~/Gekidan/.tmp/try-wwe1 "$H" && mkdir -p "$H" && sh $T/make.sh ~/Gekidan/.tmp/try-wwe1 && cd ~/Gekidan/.tmp/try-wwe1 && (WWE_HOLD=$H KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku watch --root . --once --scenario hello --force > $T/watch1.out 2>&1; echo "exit=$?" >> $T/watch1.out) & pid=$!; until [ -f "$H/started" ]; do sleep 0.2; done; printf 'bye\n' > greeting.txt; echo '報告を追記' >> notes.txt; echo '- 見張りの最中に足したメモ' >> daihon/scenarios.md; daihon check hello s1-c2 --pass; touch "$H/go"; wait $pid` のあと、`cat $T/watch1.out`、`jq -c '.checks | {c1: .["s1-c1"].result | {state, by}, c2: .["s1-c2"].result | {state, by}}' daihon/state/scenarios/hello.json`、`ls daihon/state/scripts/hello`、`cat greeting.txt`、`tail -n 1 notes.txt daihon/scenarios.md` を実行する → `watch1.out` に「結果を使いません」は無く、最中に作業中のフォルダが変わったことと、結果は始めた時点の中身を確かめたものであることと、次の見張りで確かめ直すことが 1 行で出ていて、最後の行は `exit=0`。`jq` は `s1-c1` が `passed`（作業中のフォルダの `greeting.txt` は `bye` に変わったが、始めた時点の `hi` を確かめた）、`s1-c2` が `passed` で `by` が `human` と出る。`ls` に `s1-c1.sh` がある。`greeting.txt` は `bye`、`notes.txt` と `scenarios.md` の最後の行は最中に足した行のまま
  - covers: r1, r2, r3, r6
- [auto] s1-c2: 続けて `git worktree list | wc -l`、`git branch | wc -l`、`git status --porcelain` を実行し、Kantoku の README に書かれた写しを置く場所を見る → `git worktree list` と `git branch` はどちらも `1`。`git status --porcelain` には、最中に変えた `greeting.txt`・`notes.txt`・`daihon/scenarios.md` と、`daihon/state/` と `.kantoku/` の下のほかは出ない。README の写しを置く場所に、この見張りの写しは残っていない
  - covers: r9
- [auto] s1-c3: 続けて `kantoku watch --root . --once --scenario hello --no-model --json` を（`--force` を付けずに）実行し、`jq -r '.checks["s1-c1"].result.state' daihon/state/scenarios/hello.json` を実行する → 見張りは変わっていないとして飛ばさずに走り（出力の `outcome` は `skipped_unchanged` ではない）、`jq` は `failed`（今の `greeting.txt` の `bye` を確かめた）
  - covers: r4

### Step 2: 見張りの最中に定義が変わったチェックは、検証待ちになる
- [auto] s2-c1: s1-c1 で作った `make.sh` と `fake.sh` を使い、`T=~/Gekidan/.tmp/try-wwe-tools; H=$T/hold2; rm -rf ~/Gekidan/.tmp/try-wwe2 "$H" && mkdir -p "$H" && sh $T/make.sh ~/Gekidan/.tmp/try-wwe2 && cd ~/Gekidan/.tmp/try-wwe2 && (WWE_HOLD=$H KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku watch --root . --once --scenario hello --force > $T/watch2.out 2>&1) & pid=$!; until [ -f "$H/started" ]; do sleep 0.2; done; sed -i.bak '/s1-c1:/s/と出る$/と 1 行だけ出る/' daihon/scenarios/hello.md && rm daihon/scenarios/hello.md.bak; touch "$H/go"; wait $pid` のあと、`cat $T/watch2.out` と `daihon status --json` を実行する → `watch2.out` に「結果を使いません」は無い。`daihon status --json` の `hello` で、`s1-c1` は「通った」に数えられず、`stale_checks` に `s1-c1` がある（始めた時点の定義で記録され、今の定義とは違うので検証待ち）
  - covers: r5

### Step 3: 強いモデルが自分で変えたときは、今までどおり結果を使わない
- [auto] s3-c1: s1-c1 で作った `make.sh` と `fake.sh` を使い、`T=~/Gekidan/.tmp/try-wwe-tools; rm -rf ~/Gekidan/.tmp/try-wwe3 && sh $T/make.sh ~/Gekidan/.tmp/try-wwe3 && cd ~/Gekidan/.tmp/try-wwe3 && WWE_SELF=1 KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku watch --root . --once --scenario hello --force` のあと、`jq -r '.checks["s1-c1"].result.state // "none"' daihon/state/scenarios/hello.json 2>/dev/null || echo none`、`grep -c '^fake$' notes.txt daihon/scenarios.md`、`git status --porcelain` を実行する → 見張りの出力に「強いモデル（cmd:fake.sh）がリポジトリのファイルを変えたため、結果を使いません」と出る。`jq` は `passed` ではない。`grep` はどちらのファイルも `0`（偽物が自分の場所で足した行は、作業中のフォルダに持ち込まれていない）。`git status --porcelain` には `daihon/state/` と `.kantoku/` の下のほかは出ない
  - covers: r7

### Step 4: 先行調査と通し稽古も、最中の変更で結果が捨てられない
- [auto] s4-c1: s1-c1 で作った `make.sh` と `fake.sh` を使い、`T=~/Gekidan/.tmp/try-wwe-tools; H=$T/hold4; rm -rf ~/Gekidan/.tmp/try-wwe4 "$H" && mkdir -p "$H" && sh $T/make.sh ~/Gekidan/.tmp/try-wwe4 && cd ~/Gekidan/.tmp/try-wwe4 && (WWE_HOLD=$H KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku spike run --root . hello-box > $T/spike4.out 2>&1) & pid=$!; until [ -f "$H/started" ]; do sleep 0.2; done; echo '報告を追記' >> notes.txt; echo '- 先行調査の最中に足したメモ' >> daihon/scenarios.md; touch "$H/go"; wait $pid` のあと、`cat $T/spike4.out`、`jq -r .result daihon/state/spikes/hello-box.json`、`ls prototypes/hello-box`、`tail -n 1 notes.txt daihon/scenarios.md` を実行する → `spike4.out` に「結果を使いません」も「試作の箱の外のファイルが変わりました」も無い。`jq` は `go`。`ls` に `note.txt` がある（試作の箱が作業中のフォルダに書かれた）。`notes.txt` と `scenarios.md` の最後の行は最中に足した行のまま
  - covers: r6, r8
- [auto] s4-c2: s1-c1 で作った `make.sh` と `fake.sh` を使い、`T=~/Gekidan/.tmp/try-wwe-tools; H=$T/hold5; rm -rf ~/Gekidan/.tmp/try-wwe5 "$H" && mkdir -p "$H" && sh $T/make.sh ~/Gekidan/.tmp/try-wwe5 && cd ~/Gekidan/.tmp/try-wwe5 && (WWE_HOLD=$H KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku rehearse --root . hello --force > $T/rehearse5.out 2>&1) & pid=$!; until [ -f "$H/started" ]; do sleep 0.2; done; echo '報告を追記' >> notes.txt; echo '- 通し稽古の最中に足したメモ' >> daihon/scenarios.md; touch "$H/go"; wait $pid` のあと、`cat $T/rehearse5.out`、`jq -c '.rehearsals[-1] | {outcome, transcript}' daihon/state/scenarios/hello.json`、`tail -n 1 notes.txt daihon/scenarios.md` を実行する → `rehearse5.out` に「結果を使いません」は無い。`jq` の `outcome` は `reached` で、`transcript` があればそのファイルが作業中のフォルダから開ける。`notes.txt` と `scenarios.md` の最後の行は最中に足した行のまま
  - covers: r6, r8
- [auto] s4-c3: s1-c1 で作った `make.sh` と `fake.sh` を使い、`T=~/Gekidan/.tmp/try-wwe-tools; rm -rf ~/Gekidan/.tmp/try-wwe6 && sh $T/make.sh ~/Gekidan/.tmp/try-wwe6 && cd ~/Gekidan/.tmp/try-wwe6 && WWE_SELF=1 KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku spike run --root . hello-box` のあと、`ls daihon/state/spikes/hello-box.json` と `grep -c '^fake$' daihon/scenarios.md` を実行する → 先行調査の出力に「強いモデルが台本ディレクトリを変えたため、結果を使いません」と出る。`ls` はファイルが無いと出る（結果を記録していない）。`grep` は `0`
  - covers: r7
- [auto] s4-c4: s1-c1 で作った `make.sh` と `fake.sh` を使い、`T=~/Gekidan/.tmp/try-wwe-tools; rm -rf ~/Gekidan/.tmp/try-wwe7 && sh $T/make.sh ~/Gekidan/.tmp/try-wwe7 && cd ~/Gekidan/.tmp/try-wwe7 && WWE_SELF=1 KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku rehearse --root . hello --force` のあと、`jq '.rehearsals | length' daihon/state/scenarios/hello.json 2>/dev/null || echo 0` と `grep -c '^fake$' daihon/scenarios.md` を実行する → 通し稽古の出力に「Yakusha が台本ディレクトリを変えたため、結果を使いません」と出る。`jq` は `0`（通し稽古の記録が無い）。`grep` は `0`
  - covers: r7

### Step 5: 止めた見張りの写しも片づく
- [auto] s5-c1: s1-c1 で作った `make.sh` と `fake.sh` を使い、`T=~/Gekidan/.tmp/try-wwe-tools; H=$T/hold8; rm -rf ~/Gekidan/.tmp/try-wwe8 "$H" && mkdir -p "$H" && sh $T/make.sh ~/Gekidan/.tmp/try-wwe8 && cd ~/Gekidan/.tmp/try-wwe8 && WWE_HOLD=$H KANTOKU_STRONG_MODEL="cmd:$T/fake.sh" kantoku watch --root . --once --scenario hello --force > $T/watch8.out 2>&1 & pid=$!; until [ -f "$H/started" ]; do sleep 0.2; done; kill $pid; wait $pid; touch "$H/go"; for i in $(seq 50); do [ -f "$H/done" ] && break; sleep 0.2; done` のあと、`kantoku watch --root . --once --scenario hello --no-model --force` を実行し、`git worktree list | wc -l`、`git branch | wc -l`、`git status --porcelain` を実行して、Kantoku の README に書かれた写しを置く場所を見る → `git worktree list` と `git branch` はどちらも `1`。`git status --porcelain` には `daihon/state/` と `.kantoku/` の下のほかは出ない。README の写しを置く場所に、止めた見張りの写しも、あとの見張りの写しも残っていない
  - covers: r9

### Step 6: README で伝える
- [auto] s6-c1: `~/Gekidan/Kantoku/README.md` を読む → 見張り・先行調査・通し稽古が、始めた時点の作業中のフォルダの中身（commit していない変更を含む）の写しで走ること、最中に作業中のフォルダを変えてよいこと（人の記録や Sakka の書き換えや commit を待たなくてよい）、結果は作業中のフォルダに書かれること、最中に変わった分は次の見張りで確かめ直すこと、強いモデルや Yakusha が自分で変えたときは今までどおり結果を使わないこと、写しを置く場所と片づけ方（止めた見張りの写しは次の見張りで片づくこと）が書かれている
  - covers: r10

## メモ
- 2026-12-04 未明: 詳細を書いた（とりまとめ役の依頼。次に作るシナリオ）。オーナーの新しい言葉は無く、これまでの言葉（一覧のメモ）と、とりまとめ役が確かめた事実から書いた。
- 12/3〜12/4 にできたもの（とりまとめ役が確かめた事実）: 状態のファイルを書く瞬間だけのロック（`.daihon/state.lock`）、見張りが記録を書く前に状態をディスクから読み直すこと、人の記録の控え（git の管理フォルダの `daihon/human-records.log`）とエージェントの目印（`DAIHON_AGENT`）、修正ループが動いている印（`.kantoku/fix/running.lock`）、再実行用スクリプトを Kantoku が自分のプロセスのまとまりで走らせること。いまも残っているのは、強いモデルの前後でリポジトリの変更を比べて捨てる見方と、先行調査・通し稽古の同じ見方（この行で直す）。「誰が変えたか」を見分ける材料は人の記録の控えだけなので、見分けて許す形ではなく、写しで確かめて作業中のフォルダの変更を比べる相手から外す形にした（Sakka の読み。どう作るかは作る側に任せる、という前の回のとりまとめ役の言葉は変えていない）。
- 仮決め（12/4 未明。オーナーの確認待ち）: 強いモデルや Yakusha が自分の確かめている場所で変えたときは、今までどおり結果を使わない（r7）。オーナーの言葉は「作業中のフォルダを変えても結果が捨てられない」だけで、この見方を外すとは言っていない。外すと、強いモデルが製品を直して「通った」にする道が開くので残した。
- 仮決め（12/4 未明。オーナーの確認待ち）: 最中に作業中のフォルダが変わったときは、捨てずに 1 行知らせる（r3）。黙って記録すると、最中に直したコードを確かめたと思い込みやすいため（Sakka の案）。
- 仮決め（12/4 未明。オーナーの確認待ち）: 写しで先行調査をしたときの試作の箱（`prototypes/<id>/`）は、作業中のフォルダに書き戻す（r6）。試作は捨てずに箱として残す決まり（形式の仕様 16 章）のため。
- 仮決め（12/4 未明。オーナーの確認待ち）: 写しを置く場所（作業中のフォルダの外か、`.kantoku/` の下か）と、git の worktree を使うかは作る側が決め、Kantoku の README に書く。チェックは README に書かれた場所を見る（s1-c2・s5-c1）。worktree を使ったときも、見張りのあとに作業中のフォルダの worktree の一覧とブランチが増えたまま残らないこと（r9）を見る。
- 仮決め（12/4 未明。オーナーの確認待ち）: デーモンの定期の見張りと、修正ループの最後の見張り直しは、`kantoku watch --once` と同じ見張りの作りを通るので、別のチェックを置かない。修正ループの見張り直しは commit していない開発役の変更を確かめているので、写しは commit していない変更を含める（r1）。
- Gekidan 自身の台本の再実行用スクリプトは、`~/Gekidan/.tools/bin` の実行ファイルと `$HOME/Gekidan` という置き場所を直接使う（とりまとめ役が確かめた事実）。そのため、Gekidan 自身の台本の見張りを写しで走らせても、スクリプトは作業中のフォルダを読む（結果は捨てられなくなるが、「始めた時点の中身」にはならない。Sakka の読み）。置き場所の前提は quick-start の段で外す予定なので、この行のチェックは一時フォルダの小さな台本で確かめる。
- チェックの中の `daihon check hello s1-c2 --pass`（s1-c1）は、一時の写しの中で人の記録に当たるものを作るだけ（Gekidan 自身の台本には書かない。foundation-check や fix-stop-on-script の一時の写しと同じ扱い）。偽の強いモデルの中からは人の記録を打たない（目印のある環境から打つことになりうるため）。最中の変更は、偽物が `WWE_HOLD` で待っているあいだに、チェックの操作の側（作業中のフォルダ）で行う。
- 偽物の待ち合わせ（`started`・`go`・`done`）は、時間で待たずに印のファイルで待つ（見張りの速さで結果が変わらないように）。s5-c1 の `done` を待つのは、止めた見張りの偽物が、あとの見張りの片づけと重ならないようにするため（Kantoku が止めたときに偽物も止めていれば `done` はできないので、10 秒で待つのをやめる）。
- 2026-12-04（昼）: 写しでリンクにするフォルダをビルドの置き場（`target/`・`node_modules/`・`.tools/`）に絞ること（オーナー「お勧めどおり」）は、このシナリオのチェックを変えずに、別のシナリオ copy-link-build-only に書いた。写しを置く場所は今のまま（オーナー）。
- s1-c3 は `--force` を付けずに走らせ、最中に変わった分を次の見張りが飛ばさないことを見る。s1-c1 の見張りが始めた時点の中身で「変わっていない」の目印を残していれば、今の中身とは違うので飛ばされない。
