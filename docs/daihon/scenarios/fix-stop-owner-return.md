---
id: fix-stop-owner-return
---

## 概要
修正ループの開発役が「台本の側の食い違い」と報告すると、修正ループは止まり、Sakka の仕分けを待つ（fix-stop-on-script）。Sakka が台本の側ではないと仕分けて戻したあとにまた「台本」と報告されたときは、Sakka と開発役のあいだを回り続けないよう、オーナーの判断に回る。
ところが今は、前とは違う食い違いを報告されたときもオーナーに回る。違う食い違いなら、まず Sakka が仕分ければ足り、オーナーの手を煩わせなくてよい。また、オーナーの判断待ちになったシナリオを、ページから修正ループの順番待ちに戻す口が無い（朝の報告でとりまとめ役が見つけた 2 つ）。
違う食い違いは Sakka に回し、オーナーの判断待ちのものは、ページの判断のカードの選択肢から順番待ちに戻せるようにする（オーナー「お勧めどおり」）。

## 要件
- r1: 開発役は、原因が「台本」の行に、食い違うチェックの id を書ける。書き方は Kantoku の README と、開発役に渡すタスクに書いてある。書いたチェックは、止めたときの詰まりの知らせと発見に出る
- r2: `[declined]` で戻ったあと、そのシナリオが通る前に開発役がまた原因を「台本」と報告したとき、書かれた食い違うチェックが前の発見のものと 1 つも重ならなければ、違う食い違いとして扱う。fix-stop-on-script の r2・r3 と同じく止めて知らせと発見を置き、Sakka の仕分け待ちにする（オーナーの判断待ちにしない）。知らせと発見には、前の発見とは違う食い違いであることと、前の発見の id が入る
- r3: 食い違うチェックが前の発見と 1 つでも重なるとき、またはどちらかの報告に食い違うチェックが書かれていないときは、今までどおり同じ食い違いとして、オーナーの判断待ちにする（fix-stop-on-script の r10・r11）
- r4: オーナーの判断待ちの詰まりの知らせの、ページの判断のカードに、「修正ループの順番待ちに戻す」の選択肢のボタンが、選ぶとどうなるかの 1 行つきで並ぶ。押すと、ほかの選択肢と同じく、選んだ選択肢の文と元の発見の id を持つ発見（`from: human`）が 1 件置かれ、台本の中身は変わらず、押したカードは消える
- r5: r4 で戻したシナリオは修正ループの順番待ちに入り、`kantoku fix --queue` に、戻った理由（オーナーがページで順番待ちに戻したことと、発見の id）が出る。`--scenario` を付けない修正ループに選ばれ、そのタスクに、オーナーがページで戻したことが書いてある
- r6: Kantoku の README に、食い違うチェックの書き方と、違う食い違いなら Sakka に、同じ食い違い（重なる、または書かれていない）ならオーナーに回ることと、オーナーの判断待ちのものはページの判断のカードから順番待ちに戻せることが書いてある

## ステップ

### Step 1: 違う食い違いは Sakka に、同じ食い違いはオーナーに回る
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); T=$ROOT/.tmp/try-fsor-tools` に偽の開発役 `worker.sh` を作る。偽物は、呼ばれるたびに `$T/calls` に 1 行足し、製品は何も変えず、`KANTOKU_SUMMARY: <チェック> の期待が試験台の sample-cli と食い違う` の行と、Kantoku の README に書かれた書き方で、原因が台本で食い違うチェックが `<チェック>` の原因の行を出す。`<チェック>` は `FAKE_CHECK` で変わり、既定は `s2-c1`。`FAKE_CHECK` が `none` のときは、原因の行に食い違うチェックを書かない（要約の行は `s2-c1`）。続けて `rm -rf "$ROOT/.tmp/try-fsor1" && rm -f "$T/calls" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fsor1" && cd "$ROOT/.tmp/try-fsor1" && git init -q && git add -A && git commit -qm base && PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 3 --worker "cmd:sh $T/worker.sh"` で 1 回目を止め、`id=$(jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | .id' daihon/state/findings/*.json)` で置かれた発見の id を取って `printf -- '- \x60%s\x60 [declined]: 台本の側ではない。s2-c1 の期待どおりに handoff を作れば通る\n' "${id}" >> daihon/triage.md` を足し、`FAKE_CHECK=s1-c2` で同じ修正ループを `--scenario` を付けずに回してから、`jq -r 'select(.kind == "stuck" and .scenario == "session-handoff") | "\(.at) \(.id) \(.summary) \(.detail // "")"' daihon/state/findings/*.json` を実行する → 2 回目の `kantoku fix` は、開発役が台本の側と報告したので止めたことと、前に Sakka が仕分けたものとは違う食い違い（食い違うチェックが `s1-c2` で、前は `s2-c1`）なので Sakka に渡すことを出し、オーナーの判断が要るとは出さない。最後の行は「merge しない」。`jq` は 2 行出し、新しいほう（`at` が後のもの）の要約か詳しい説明に、`s1-c2` と、前の発見とは違う食い違いであることと、前の発見の id があり、オーナーの判断が要るとは書いていない
  - covers: r1, r2
  - title: 前と違う食い違いの報告は、Sakka の仕分けに回る
- [auto] s1-c2: 続けて `KANTOKU_WORKER=none kantoku fix --root . --dry-run` を（`--scenario` を付けずに）実行する → `kantoku fix` は `session-handoff` を選ばず、選ばなかった理由として Sakka の仕分け待ちであることと、s1-c1 の新しいほうの発見の id が出て、オーナーの判断待ちとは出ない
  - covers: r2
  - title: 違う食い違いで止まったものは、Sakka の仕分け待ちになる
- [auto] s1-c3: s1-c1 で作った偽の開発役を使い、s1-c1 と同じ準備・1 回目の修正ループ・`[declined]` の 1 行を `$ROOT/.tmp/try-fsor2` で（`try-fsor1` を `try-fsor2` に読み替え、`calls` も消して）行ってから、`FAKE_CHECK` を付けずに（食い違うチェックは前と同じ `s2-c1`）同じ修正ループを `--scenario` を付けずに回し、`KANTOKU_WORKER=none kantoku fix --root . --dry-run` を実行する → 修正ループは、Sakka が台本の側ではないと仕分けたのにまた台本の側と報告されたので止めたことと、オーナーの判断が要ることを出し、最後の行は「merge しない」。`--dry-run` は `session-handoff` を選ばず、選ばなかった理由としてオーナーの判断待ちであることと新しい発見の id が出る
  - covers: r3
  - title: 同じチェックの食い違いの報告は、今までどおりオーナーに回る
- [auto] s1-c4: s1-c1 で作った偽の開発役を使い、s1-c1 と同じ準備・1 回目の修正ループ・`[declined]` の 1 行を `$ROOT/.tmp/try-fsor5` で（`try-fsor1` を `try-fsor5` に読み替え、`calls` も消して）行ってから、`FAKE_CHECK=none` で（原因の行に食い違うチェックを書かずに）同じ修正ループを `--scenario` を付けずに回し、`KANTOKU_WORKER=none kantoku fix --root . --dry-run` を実行する → 修正ループは、また台本の側と報告されたので止めたことと、オーナーの判断が要ることを出す。`--dry-run` は `session-handoff` を選ばず、選ばなかった理由としてオーナーの判断待ちであることが出る
  - covers: r3
  - title: 食い違うチェックが書かれていない報告も、オーナーに回る

### Step 2: オーナーの判断待ちを、ページから順番待ちに戻す
- [auto] s2-c1: s1-c3 と同じ準備（オーナーの判断待ちになるまで）を `$ROOT/.tmp/try-fsor3` で行ってから、そのフォルダで `daihon view --serve --port 18794` を起動したまま `curl -s --max-time 5 http://127.0.0.1:18794/ > page.html` を実行して読み、サーバのプロセスに `kill -INT` を送る → 「あなたがやること」の判断に、オーナーの判断待ちの詰まりの知らせ（2 回目の修正ループで置かれた発見）のカードがあり、「修正ループの順番待ちに戻す」の選択肢のボタンが、選ぶとどうなるかの 1 行つきで並んでいる。サーバは 5 秒以内に終わる
  - covers: r4
  - title: オーナーの判断待ちのカードに「順番待ちに戻す」が並ぶ
- [auto] s2-c2: s1-c3 と同じ準備（オーナーの判断待ちになるまで）を `$ROOT/.tmp/try-fsor4` で行ってから、そのフォルダで中身（`spec.md`・`personas/`・`scenarios.md`・`scenarios/`・`spikes/`・`triage.md`）の shasum を控え、`daihon view --serve --port 18796` を起動したまま `curl -s --max-time 5 http://127.0.0.1:18796/ > page.html` でページを取り、オーナーの判断待ちのカードの「修正ループの順番待ちに戻す」を、`page.html` に埋め込まれた合言葉つきで `curl` で送り、ページを取り直してから、サーバのプロセスに `kill -INT` を送る → `2` で始まる番号が返り、`daihon/state/findings/` に、`from` が `human` で、選んだ選択肢の文を持ち、オーナーの判断待ちの発見を指す発見が 1 件増え、控えた中身の shasum は変わらず、取り直したページの判断にそのカードが出ない
  - covers: r4
  - title: 「順番待ちに戻す」を押すと記録が残り、カードが消える
- [auto] s2-c3: 続けて同じフォルダで `kantoku fix --root . --queue` を実行し、`KANTOKU_WORKER=none kantoku fix --root . --dry-run` を（`--scenario` を付けずに）実行して、`cat "$(ls -t .kantoku/tasks/*-session-handoff.md | head -n 1)"` で新しいタスクを読む → `kantoku fix --queue` に `session-handoff` が出て、戻った理由として、オーナーがページで順番待ちに戻したことと発見の id が出る。`kantoku fix` が順番待ちから `session-handoff` を選んだと出て、タスクに、オーナーがページで順番待ちに戻したことが書いてある
  - covers: r5
  - title: ページで戻したシナリオは、順番待ちから選ばれる

### Step 3: README とタスクで伝える
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` を読む → 原因が「台本」の行に食い違うチェックの id を書く書き方と、`[declined]` で戻ったあとの「台本」の報告は、食い違うチェックが前と 1 つも重ならなければ Sakka に、重なるか書かれていなければオーナーに回ることと、オーナーの判断待ちのものはページの判断のカードの「修正ループの順番待ちに戻す」で戻せることが書いてある
  - covers: r1, r6
  - title: 食い違うチェックの書き方と回り先が README にある
- [auto] s3-c2: リポジトリのルートで `rm -rf .tmp/try-fsor6 && cp -R Daihon/examples/v2 .tmp/try-fsor6 && cd .tmp/try-fsor6 && git init -q && git add -A && git commit -qm base && KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run` のあと `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、原因が「台本」の行に食い違うチェックの id を書く書き方がある
  - covers: r1
  - title: 開発役に渡すタスクに、食い違うチェックの書き方がある

## メモ
- 2026-12-04（昼）: オーナーが朝の報告の 5 に「fix-stop-on-script の 2 つは、お勧めどおりでお願いします」と答えた。とりまとめ役のお勧めは、1 つ目が「前とは違う食い違いを『台本』と報告されたら Sakka に回す」、2 つ目が「判断待ちのシナリオをページから順番待ちに戻す口を、判断のカードの選択肢に足す」。
- fix-stop-on-script に足さず別のシナリオにしたのは、fix-stop-on-script は全部のチェックが通っていて、チェックを足すと「通った」でなくなるため（とりまとめ役が確かめた事実）。fix-stop-on-script のチェックの定義は変えていない。fix-stop-on-script の r10 の「また原因を台本と報告したら」は、このシナリオの r2 で、違う食い違いのときを除く形に狭まる（r10 の文は変えていない）。
- 仮決め（Sakka。オーナーの確認待ち）: 「違う食い違い」は、開発役が原因の行に書いた食い違うチェックの id で決める。前の発見のものと 1 つも重ならなければ違う、1 つでも重なれば同じ。どちらかに書かれていなければ同じとして扱う（回り続けるのを防ぐ側に倒す）。fix-stop-on-script の 12/3 夜の仮決めのとおり、開発役の文は毎回言い回しが変わり、機械では同じかを決められないため、文ではなく id で比べる。書かれていなければ同じとするので、fix-stop-on-script の s5-c1（偽物が原因の行にチェックを書かない）は、今の書き方のままオーナーに回る。
- 仮決め（Sakka）: 食い違うチェックの書き方（原因の行の後ろに id を並べる、など）は作る側が決め、README とタスクに書く。チェックの偽の開発役は README の書き方に従う。
- 仮決め（Sakka）: 「順番待ちに戻す」の選択肢は、オーナーの判断待ちの詰まりの知らせのカードにだけ足す。Sakka の仕分け待ちのものは、Sakka が `triage.md` で仕分けて戻す（fix-stop-on-script の r5）。押したときは、ほかの選択肢と同じく発見（`from: human`）を置くだけで、Kantoku がそれを読んで順番待ちに入れる（ページは状態の順番待ちに直接書かない。fix-stop-on-script が `triage.md` を読んで戻すのと同じ形）。取り消すときは、view-choices-undo の右上の知らせの「取り消す」で、ほかの選択肢と同じく扱う（このシナリオでは取り消しを別に確かめていない）。
- オーナーがページで戻したあとに、開発役がまた「台本」と報告したときは、またオーナーの判断待ちになる（Sakka の読み。オーナーが決めて戻したものを Sakka に回さない）。チェックは置いていない。
- `multi-machine` は、オーナーが Air のブラウザから Studio のページのボタンを押すため（view-choices-undo と同じ。先行調査は browser-view-access（可）を共有する）。
- ポート 18794 と 18796 は、ほかのチェックが使っていない番号にした。
- このシナリオのチェックは、`~/Gekidan` を文に書かず、リポジトリのルートからの場所で書いた（quick-start のメモと同じ）。チェックの中の `triage.md` への 1 行は、試験用の一時の写しの中で Sakka の仕分けに当たるものを足すだけ（Gekidan 自身の台本の `triage.md` には書かない。fix-stop-on-script と同じ扱い）。
- P2 は、オーナーの手間を減らす直しで、修正ループそのものは今の形でも止まって知らせが届くため（Sakka の案）。いつ作るかは、とりまとめ役がオーナーに聞いている。
