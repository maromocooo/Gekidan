---
id: fix-stop-on-script
---

## 概要
修正ループの開発役は、チェックと製品や試験台が食い違っていたら、自分で合わせずに詰まりとして報告する決まりになっている。ところが今は、報告は自由な文の 1 行だけで、修正ループは見張り直しで落ちているかぎり上限まで次の試行に進む。2026-12-03 には 2 回、開発役が 2 回目の試行で「製品ではなく台本の側の食い違い」と報告したのに、3 回目の試行まで回り、修正ループ 1 本ぶんの時間を使い切ってから止まった。
開発役の報告に「原因は製品か、台本か、分からないか」の欄を持たせ、「台本」なら残りの試行を回さずにその時点で修正ループを止めて、詰まりとして Sakka に渡す。
ただし、開発役が「台本」と書けば必ず止まるので、難しい直しを台本のせいにして逃げる道にもなる。そこで、止まったものは Sakka がオーナーと仕分け、台本の側ではないと決めたら、その理由を添えて修正ループに戻す。台本の側だったら、Sakka が台本を直し、そのときも修正ループに戻す。戻ったあとも開発役が「台本」と報告し続けて Sakka と開発役のあいだを回り続けないよう、Sakka が一度台本の側ではないと仕分けたのにまた「台本」と報告したときは、Sakka ではなくオーナーの判断に回す。

## 要件
- r1: 開発役に渡すタスクに、報告に原因の欄を必ず書くことと、その書き方と、3 つの値の意味（製品: 製品を直せば通る／台本: チェックの定義・再実行用スクリプト・試験台の原本と製品が食い違っていて、製品を直しても通らない／分からない）が書かれている
- r2: 開発役の報告の原因が「台本」なら、Kantoku はその試行のあとの見張り直しも残りの試行も回さずに修正ループを止め、開発役が台本の側の食い違いと報告したので止めたことを出して、「merge しない」で終える（終了コードは 0 でない）
- r3: r2 で止めたとき、Kantoku は詰まりの知らせ（stuck-notify と同じ形で、同じ試験用の出力先）を 1 つ書き、同じ中身を Sakka への発見（`kind: stuck`）として置く。知らせと発見には、シナリオ、開発役が台本の側と報告したこと、開発役が書いたどこがどう食い違うか（報告の文）、`sakka consult --finding <id>` の打ち方が入る。知らせの設定を足さなくても出る
- r4: 原因が「製品」か「分からない」の報告と、原因の欄の無い報告（「分からない」と同じに扱う）は、今までどおり見張り直し、落ちていれば上限まで次の試行に進む
- r5: r2 で止まったシナリオは、Sakka が `triage.md` でその発見を `[declined]`（台本に反映しない＝台本の側ではない）と仕分けても、`[applied]`（台本を直した）と仕分けても、修正ループの順番待ちに入る。`kantoku fix --queue` に、そのシナリオと、戻った理由（Sakka が台本の側ではないと仕分けたこと、または Sakka が台本を直したことと、発見の id）が出る
- r6: r2 で止まり、Sakka がまだ仕分けていないシナリオは、`--scenario` を付けない修正ループに選ばれず、選ばなかった理由（Sakka の仕分け待ちと発見の id）が出る
- r7: r5 で戻ったシナリオの次の修正ループのタスクに、前の試行で開発役が台本の側と報告したことと、その報告の文と、Sakka の仕分け（台本の側ではないと仕分けた理由、または台本をどう直したか。`triage.md` のその行の説明）が書かれている。`[declined]` で戻ったときは、また「台本」と報告するとオーナーの判断待ちになること（r10）も書かれている
- r8: Kantoku の README に、原因の欄の書き方と 3 つの値、「台本」なら止まること、Sakka の仕分け（`[declined]` でも `[applied]` でも）で戻ること、`[declined]` で戻ったあとにまた「台本」と報告するとオーナーの判断待ちになること、仕分け待ちやオーナーの判断待ちのシナリオも `--scenario` で名指しすれば回せることが書かれている
- r9: Sakka のスキルの相談のモードに、開発役が「台本」と報告して止まった詰まりの仕分け方（台本の側なら台本を直して `[applied]`、台本の側ではないなら `[declined]` に理由を書くこと。どちらでも修正ループの順番待ちに戻ること。`[declined]` のあとにまた「台本」と報告されて止まったものはオーナーの判断待ちで、`[declined]` と仕分けても順番待ちに戻らないこと）が書かれている
- r10: r5 で `[declined]` によって戻ったあと、そのシナリオが通る前に回した修正ループで、開発役がまた原因を「台本」と報告したら、Kantoku は r2 と同じく止めて「merge しない」で終え、r3 と同じ形の詰まりの知らせと発見（`kind: stuck`）を置く。知らせと発見には、r3 の中身に加えて、Sakka が前に台本の側ではないと仕分けたのにまた「台本」と報告されたことと、前の発見の id と、Sakka の理由と、オーナーの判断が要ることが入る
- r11: r10 で止まったシナリオは、Sakka がその新しい発見を `[declined]` と仕分けても順番待ちに入らず、`--scenario` を付けない修正ループに選ばれない。選ばなかった理由として、オーナーの判断待ちであることと発見の id が出る（Sakka が台本を直して `[applied]` と仕分けたときは、r5 のとおり順番待ちに入る）
- r12: r6・r11 で選ばれないシナリオも、`--scenario` で名指しすれば、止めずに修正ループを回す

## ステップ

### Step 1: タスクと README で原因の欄を伝える
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-fixstop1 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-fixstop1 && cd ~/Gekidan/.tmp/try-fixstop1 && git init -q && git add -A && git commit -qm base && KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run` のあと `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、報告に原因の欄を必ず書くことと、その書き方と、製品・台本・分からないの 3 つの値の意味（台本は、チェックの定義・再実行用スクリプト・試験台の原本と製品が食い違っていて、製品を直しても通らないとき）が書かれている
  - covers: r1
- [auto] s1-c2: `~/Gekidan/Kantoku/README.md` を読む → 開発役の報告の原因の欄の書き方と 3 つの値、原因が「台本」なら残りの試行を回さずに修正ループが止まって詰まりとして Sakka に渡ること、Sakka が `triage.md` で `[declined]` と仕分けても `[applied]` と仕分けても修正ループの順番待ちに戻ること、`[declined]` で戻ったあとにまた「台本」と報告されるとオーナーの判断待ちになること、仕分け待ちやオーナーの判断待ちのシナリオも `--scenario` で名指しすれば回せることが書かれている
  - covers: r8

### Step 2: 「台本」と報告したら、その時点で止まる
- [auto] s2-c1: `~/Gekidan/.tmp/try-fixstop-tools/worker.sh` に偽の開発役を作る。偽物は、呼ばれるたびに `~/Gekidan/.tmp/try-fixstop-tools/calls` に 1 行足し、製品は何も変えず、`KANTOKU_SUMMARY: s2-c1 の期待が試験台の sample-cli と食い違う` の行と、Kantoku の README に書かれた書き方の原因の行を出す。原因は `FAKE_CAUSE` で変わる: 既定は台本、`product` は製品、`none` は原因の行を出さない。続けて `rm -rf ~/Gekidan/.tmp/try-fixstop2 && rm -f ~/Gekidan/.tmp/try-fixstop-tools/calls && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-fixstop2 && cd ~/Gekidan/.tmp/try-fixstop2 && git init -q && git add -A && git commit -qm base && PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 --worker "cmd:sh $HOME/Gekidan/.tmp/try-fixstop-tools/worker.sh"; echo "exit=$?"` のあと、`wc -l < ~/Gekidan/.tmp/try-fixstop-tools/calls` と `git status --porcelain -- daihon/state/scenarios/session-handoff.json` を実行する（見本の試験台は既定のまま `handoff` が未実装なので、見張り直せば落ち続ける） → `kantoku fix` は、開発役が台本の側の食い違いと報告したので、残りの試行を回さずに止めたことを出し、最後の行が「merge しない」で、`exit=` のあとは 0 でない数。`wc -l` は `1`（開発役は 1 回だけ呼ばれた）。`git status` は何も出さない（止めたあとに見張り直していない）
  - covers: r2
- [auto] s2-c2: 続けて `cat .kantoku/notifications.jsonl` と `jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "\(.id) \(.summary) \(.detail // "")"' daihon/state/findings/*.json` を実行する → `notifications.jsonl` に、`kind` が `stuck` で、本文に `session-handoff` と、開発役が台本の側と報告したことと、「s2-c1 の期待が試験台の sample-cli と食い違う」と、`sakka consult --finding <id>` の打ち方がある知らせが 1 つある。`jq` は 1 行だけ出し、要約か詳しい説明に、開発役が台本の側と報告したことと「s2-c1 の期待が試験台の sample-cli と食い違う」がある
  - covers: r3
- [auto] s2-c3: 続けて `KANTOKU_WORKER=none kantoku fix --root . --dry-run` を（`--scenario` を付けずに）実行し、`kantoku fix --root . --queue` を実行する → `kantoku fix` は `session-handoff` を選ばず、選ばなかった理由として Sakka の仕分け待ちであることと、s2-c2 の発見の id が出る。`kantoku fix --queue` に `session-handoff` は出ない
  - covers: r6
- [auto] s2-c4: 続けて `before=$(ls .kantoku/tasks/*-session-handoff.md | wc -l)` のあと、`KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run` を（`--scenario` で名指しして）実行し、`after=$(ls .kantoku/tasks/*-session-handoff.md | wc -l); echo "$((after - before))"` を実行する → `kantoku fix` は Sakka の仕分け待ちを理由に断らず、`session-handoff` を回すと出す。`echo` は `1`（タスクが 1 つ増えた）
  - covers: r12

### Step 3: 「製品」「分からない」は今までどおり上限まで回る
- [auto] s3-c1: s2-c1 と同じ準備を `~/Gekidan/.tmp/try-fixstop3` で（`try-fixstop2` を `try-fixstop3` に読み替え、`calls` も消して）行い、s2-c1 で作った偽の開発役を `FAKE_CAUSE=product` で使って、`--max-retries 2` で同じ `kantoku fix` を実行し、`wc -l < ~/Gekidan/.tmp/try-fixstop-tools/calls` を実行する → `kantoku fix` は台本の側の報告で止めたとは出さず、2 回の試行を使い切ってから最後の行に「merge しない」と出る。`wc -l` は `2`
  - covers: r4
- [auto] s3-c2: s2-c1 と同じ準備を `~/Gekidan/.tmp/try-fixstop4` で（`try-fixstop2` を `try-fixstop4` に読み替え、`calls` も消して）行い、s2-c1 で作った偽の開発役を `FAKE_CAUSE=none`（原因の行を出さない）で使って、`--max-retries 2` で同じ `kantoku fix` を実行し、`wc -l < ~/Gekidan/.tmp/try-fixstop-tools/calls` を実行する → `kantoku fix` は台本の側の報告で止めたとは出さず、2 回の試行を使い切ってから最後の行に「merge しない」と出る。`wc -l` は `2`
  - covers: r4

### Step 4: Sakka が台本の側ではないと仕分けたら、修正ループに戻る
- [auto] s4-c1: s2-c1 と同じ準備と修正ループを `~/Gekidan/.tmp/try-fixstop5` で（`try-fixstop2` を `try-fixstop5` に読み替え、`calls` も消して）行い、`id=$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json)` で置かれた発見の id を取ってから、`printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md` で Sakka の仕分けに当たる 1 行を足し、`daihon validate` と `kantoku fix --root . --queue` を実行する → `daihon validate` はエラー 0 件。`kantoku fix --queue` に `session-handoff` が出て、戻った理由として、Sakka が台本の側ではないと仕分けたことと、その発見の id が出る
  - covers: r5
- [auto] s4-c2: 続けて `KANTOKU_WORKER=none kantoku fix --root . --dry-run` を（`--scenario` を付けずに）実行し、`cat "$(ls -t .kantoku/tasks/*-session-handoff.md | head -n 1)"` で新しいほうのタスクを読む → `kantoku fix` が順番待ちから `session-handoff` を選んだと出て、タスクに、前の試行で開発役が台本の側と報告したことと、その文「s2-c1 の期待が試験台の sample-cli と食い違う」と、Sakka が台本の側ではないと仕分けた理由「s2-c1 の期待どおりに handoff を作れば通る」と、また「台本」と報告するとオーナーの判断待ちになることが書かれている
  - covers: r7
- [auto] s4-c3: `~/Gekidan/Sakka/skills/sakka/reference/consult.md` を読む → 開発役が原因を「台本」と報告して修正ループが止まった詰まりの仕分け方として、台本の側なら台本を直して `[applied]` と書くこと、台本の側ではないなら `[declined]` に理由を書くこと、どちらでも修正ループの順番待ちに戻ること、`[declined]` のあとにまた「台本」と報告されて止まったものはオーナーの判断待ちで、`[declined]` と仕分けても順番待ちに戻らないことが書かれている
  - covers: r9
- [auto] s4-c4: s2-c1 と同じ準備と修正ループを `~/Gekidan/.tmp/try-fixstop6` で（`try-fixstop2` を `try-fixstop6` に読み替え、`calls` も消して）行い、s4-c1 と同じやり方で置かれた発見の id を取ってから、`printf -- '- \x60%s\x60 [applied] session-handoff: s2-c1 の期待を試験台に合わせて直した\n' "${id}" >> daihon/triage.md` で Sakka が台本を直した仕分けに当たる 1 行を足し、`daihon validate` と `kantoku fix --root . --queue` を実行し、続けて `KANTOKU_WORKER=none kantoku fix --root . --dry-run` を（`--scenario` を付けずに）実行して、`cat "$(ls -t .kantoku/tasks/*-session-handoff.md | head -n 1)"` で新しいほうのタスクを読む → `daihon validate` はエラー 0 件。`kantoku fix --queue` に `session-handoff` が出て、戻った理由として、Sakka が台本を直したことと、その発見の id が出る。`kantoku fix` が順番待ちから `session-handoff` を選んだと出て、タスクに、前の試行で開発役が台本の側と報告したことと、その文「s2-c1 の期待が試験台の sample-cli と食い違う」と、Sakka がどう直したか「s2-c1 の期待を試験台に合わせて直した」が書かれている
  - covers: r5, r7

### Step 5: 台本の側ではないと仕分けられたあとにまた「台本」と報告したら、オーナーの判断に回る
- [auto] s5-c1: s4-c1 と同じ準備・修正ループ・`[declined]` の 1 行を `~/Gekidan/.tmp/try-fixstop7` で（`try-fixstop5` を `try-fixstop7` に読み替えて）行ったあと、`rm -f ~/Gekidan/.tmp/try-fixstop-tools/calls` で数を消し、s2-c1 で作った偽の開発役を既定（原因は台本）のまま使って、`PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --yes --no-model --max-retries 3 --worker "cmd:sh $HOME/Gekidan/.tmp/try-fixstop-tools/worker.sh"; echo "exit=$?"` を（`--scenario` を付けずに）実行し、`wc -l < ~/Gekidan/.tmp/try-fixstop-tools/calls` と `cat .kantoku/notifications.jsonl` と `jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "\(.at) \(.id) \(.summary) \(.detail // "")"' daihon/state/findings/*.json` を実行する → `kantoku fix` は順番待ちから `session-handoff` を選び、Sakka が台本の側ではないと仕分けたのに開発役がまた台本の側と報告したので止めたことを出し、最後の行が「merge しない」で、`exit=` のあとは 0 でない数。`wc -l` は `1`。`notifications.jsonl` に `kind` が `stuck` の知らせが 2 つあり、新しいほうの本文に、Sakka が前に台本の側ではないと仕分けたのにまた台本の側と報告されたことと、前の発見の id と、Sakka の理由「s2-c1 の期待どおりに handoff を作れば通る」と、オーナーの判断が要ることがある。`jq` は 2 行出し、新しいほう（`at` が後のもの）の要約か詳しい説明に、また台本の側と報告されたことと、オーナーの判断が要ることがある
  - covers: r10
- [auto] s5-c2: 続けて、s5-c1 で置かれた 2 つの発見のうち新しいほう（`at` が後のもの）の id を取り、`printf -- '- \x60%s\x60 [declined]: 台本の側ではない\n' "${id}" >> daihon/triage.md` で Sakka の仕分けに当たる 1 行を足してから、`daihon validate` と `kantoku fix --root . --queue` と `KANTOKU_WORKER=none kantoku fix --root . --dry-run`（`--scenario` を付けずに）を実行する → `daihon validate` はエラー 0 件。`kantoku fix --queue` に `session-handoff` は出ない。`kantoku fix` は `session-handoff` を選ばず、選ばなかった理由として、オーナーの判断待ちであることと新しいほうの発見の id が出る
  - covers: r11

## メモ
- 2026-12-03（15 回目。オーナー）: 上の概要のとおり。開発役が「台本」と書けば必ず止まる作りは、難しい直しを台本のせいにして逃げる道にもなる（とりまとめ役の気づき。オーナーの言葉には無い）。オーナーの言葉「Sakka が仕分けて、台本の側ではないと判断したときは、修正ループに戻す」を、戻すときに Sakka の理由を次のタスクに書く形（r7）にして、同じ言い逃れを繰り返しにくくした（Sakka の判断）。
- 仮決め（Sakka）: 「Sakka が台本の側ではないと判断した」は、`triage.md` でその発見を `[declined]` と書いたことで表す。Sakka は状態を書かないので、Kantoku が `triage.md` を読んで順番待ちに入れる（Sakka が状態の順番待ちに直接書く形にはしない）。
  - `[applied]`（台本を直した）のときも順番待ちに自動で入れることが、16 回目に決まった（下の 16 回目のメモ）。
- 「台本」で止めたときは、その試行のあとの見張り直しもしない（16 回目にオーナーがお勧めどおりと答えて決まった。もとは Sakka の仮決め。オーナーの「その時点で止める」をそう読んだ。判定は担当のシナリオが通っていないので「merge しない」）。見張り直してから止める形にするなら、s2-c1 の `git status` の期待を外す。
- 仮決め（Sakka）: 原因の欄の名前と書き方（`KANTOKU_SUMMARY` と同じ形の 1 行にする、など）は作る側が決め、Kantoku の README に書く。チェックの偽の開発役は README の書き方に従う。
- 仕分け待ちのシナリオを `--scenario` で名指しして修正ループを回すこと（とりまとめ役やオーナーが、Sakka を待たずに回したいとき）は止めない。r6 は名指ししないときだけ（16 回目にオーナーがお勧めどおりと答えて決まった。r12・s2-c4 を足した）。
- 仮決め（Sakka）: 詰まりの知らせは、stuck-notify の「設定した時間より長く落ち続けたら」を待たずに、止めたその修正ループで出す。知らせの設定（`.kantoku/notices.json`）が無くても出す（script-lint の r7 と同じ扱い）。
- 戻ったシナリオで、開発役がまた「台本」と報告したときにどうするかは、16 回目に決まった（下の 16 回目のメモ。r10・r11）。
- 12/3 の 2 つの出来事（とりまとめ役が確かめた事実）: 昼の recheck-before-merge の s6-c1 は、開発役が 2 回目で「製品側の条件はすべて満たした。ただ…」、3 回目で「詰まり: …台本の側の不具合。…製品は変えていない」と報告し、3 回を使い切ってから止まった。夜の script-lint の s7-c1 は、2 回目で「定義と試験台の食い違いで詰まり」と報告し、3 回目も同じ報告だった。どちらも Sakka が台本（チェックの文）を直したあとの見張りで通った。
- 見本の写しの `session-handoff` は、既定の試験台では `handoff` が未実装なので落ち続け、偽の開発役が何も変えなくても見張り直せば落ちる。s3-c1・s3-c2 はそれで上限まで回ることを見る。`s1-c1` は定義が変わってスクリプトが古いのでモデルが要り、`--no-model` の修正ループでは通らない（これも落ち続ける側に働く）。
- 偽の開発役の呼ばれた回数は、リポジトリの外（`~/Gekidan/.tmp/try-fixstop-tools/calls`）に数える（リポジトリの中に書くと開発役の変更になるため。失格にはならないが、数え方を単純にする）。
- s4-c1 の `triage.md` への 1 行は、試験用の一時の写しの中で Sakka の仕分けに当たるものを足すだけ（Gekidan 自身の台本の `triage.md` には書かない）。s4-c4・s5-c1・s5-c2 の `triage.md` への 1 行も同じ。
- 2026-12-03（16 回目。オーナー「Sakka の 5 つの質問は、すべてお勧めどおり」）: 15 回目の Sakka の問いへの答え。このシナリオの 4 つと、script-lint の 1 つ（script-lint のメモ）。このシナリオのチェックにはまだ記録が無いので、定義を変えて失う「通った」は無い。
  - 1（戻ったあとにまた「台本」）: また止める。ただし、Sakka が一度台本の側ではないと仕分けたあとにまた「台本」と報告したら、詰まりとしてオーナーに知らせる（Sakka と開発役のあいだを回り続けるのを防ぐ）。r10・r11 と Step 5 を足し、r7・r8・r9 と s1-c2・s4-c2・s4-c3 に書き足した。
    - 仮決め（12/3 夜。オーナーの確認待ち）: 「同じ食い違いを繰り返した」は、報告の文が同じかでは比べず、「`[declined]` で戻ったあと、そのシナリオが通る前に回した修正ループで、また原因が台本」と読んだ（開発役の文は毎回言い回しが変わり、機械では同じかを決められないため）。違う食い違いでもオーナーに回るので、比べ方を変えるなら r10 を直す。
    - 仮決め（12/3 夜。オーナーの確認待ち）: 「オーナーに知らせる」は、r3 と同じ詰まりの知らせと発見に、オーナーの判断が要ることを書き足す形にした（知らせの出力先は増やさない）。オーナーの判断待ちのものは、Sakka が `[declined]` と仕分けても順番待ちに戻らない（戻すと回り続けるため）。オーナーが続けると決めたら `--scenario` で名指しして回す（r12）。Sakka が台本を直したら（`[applied]`）、r5 のとおり順番待ちに戻る。
  - 2（`[applied]` のときも戻す）: 自動で修正ループの順番待ちに戻す。r5・r7 を書き直し、s4-c4 を足した。概要と一覧の 1 行の「Sakka が違うと仕分けたら戻る」を「Sakka が仕分けたら戻る」にした。
  - 3（見張り直しをしない）: お勧めどおり、止めた試行のあとの見張り直しはしない（上の仮決めが決まった。要件とチェックは変えていない）。
  - 4（名指しのときは止めない）: お勧めどおり（上の仮決めが決まった）。r12・s2-c4 を足した。
  - 作る時期: script-lint の足した分 → fix-stop-on-script → real-check-once と browser-view の作り直し（オーナー）。
- 2026-12-04（昼）: 朝の報告でオーナーが「お勧めどおり」とした 2 つ（前と違う食い違いは Sakka に回す、判断待ちをページから順番待ちに戻す）は、このシナリオのチェックを変えずに、別のシナリオ fix-stop-owner-return に書いた。r10 は、そちらの r2 で「違う食い違い」のときを除く形に狭まる。
