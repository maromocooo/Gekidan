---
id: gekidan-ask-hold
---

## 概要
デーモンが修正ループを回しているあいだは、Sakka は台本を書き始めずに断る（sakka-busy-refuse）。開発役が読んでいるチェックと、締めに見張り直すチェックが食い違わないようにするためである。
オーナーの答え（Q16）「入口の「頼む」は断らずに預かり、空いたときに Sakka が書く形にしてください。頼んだ側には、預かったことと、書き始める見込みを返します。」
この行では、gekidan-ask の「頼む」が、Sakka に断られたときに頼みを預かり、預かったことと書き始める見込みを返すようにする。預かった頼みは、入口が起こした待つ役が、修正ループが終わったのを見て Sakka に書かせ、頼むときと同じ条件で順番待ちに入れる。預かっている頼みは「様子を見る」に出る。

## 要件
- r1: gekidan-ask の頼みで `sakka brief` が終了コード 75（デーモンが回している）で断ったら、入口は頼みの文を登録の置き場の下（`<登録の置き場>/held/`）に預かり、0 の終了コードで終わる。返事（人が読む文と `--json`）に、預かったこと、預かりの id、回しているシナリオ、書き始める見込み（`sakka brief` が返した `ends_by`）が出る。`--json` では `held` に `id`・`scenario`・`ends_by`・`waiter_pid` があり、`enqueued` は空の配列
- r2: 預けたとき、入口は待つ役のプロセスを 1 つ起こして終わる（頼んだ側を待たせない）。待つ役は、プロジェクトの `.kantoku/auto-fix-running.json` が無くなるか古くなる（`pid` のプロセスが動いていない）のを見て、預かった頼みを預かった順に、頼むときと同じ流れ（gekidan-ask の r2〜r5）で Sakka に書かせて順番待ちに入れ、預かりを消して終わる。見る間隔は、環境の `GEKIDAN_HOLD_POLL`（`1s` の形）で変えられる（無ければ 10 秒）
- r3: 預かりを書かせたときに、`sakka brief` がまた 75 で断ったら、預かりを残して待ち続ける。75 でない失敗（書けなかった、道具が見つからない）のときは、預かりを残し、失敗の理由を預かりに書いて、その預かりを書くのをやめる
- r4: `gekidan status` に、プロジェクトごとの預かっている頼み（`--json` では `progress.held` の配列。1 つずつ `id`・`at`・`summary`〔頼みの文の最初の行〕・`error`〔無ければ `null`〕）が出る
- r5: 待つ役がいない預かり（待つ役のプロセスが終わっている。機械を起こし直したときなど）があり、失敗の理由も無ければ、`gekidan status` と `gekidan ask` が、待つ役を起こし直す。`gekidan status` は待つ役を起こすだけで、自分では台本も預かりも書き換えない
- r6: Gekidan の README（英語と日本語）の入口の節に、デーモンが回しているあいだの頼みは預かられ、空いたときに書かれること、預かりの置き場、`gekidan status` に出ることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 回しているあいだの頼みを預かり、空いたら書く
- [auto] s1-c1: リポジトリのルートで gekidan-ask の s1-c1 の準備 G をし、同じ代役 `$D/agent.sh` を作る。`sleep 60 & P=$!` で動いているプロセスを 1 つ作り、`$D/app/.kantoku/auto-fix-running.json` を `{"pid":<$P>,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}` にする。目印の無いシェルで `GEKIDAN_HOLD_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい held-6a1" --json > "$D/out.json"; echo "exit=$?"` を実行し、`sleep 3` のあと `"$G" status --json > "$D/st1.json"` を実行する。続けて `kill $P` で止め、`$D/calls` ができるまで（最大 30 秒）待ってから、`"$G" status --json > "$D/st2.json"` が `held` を空と出すまで（最大 30 秒）待ち、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する → `exit=0`。`out.json` の `.held.id` が空でなく、`.held.scenario` が `session-handoff`、`.held.ends_by` に `23:59` があり、`.enqueued` が空の配列。`st1.json` の `app` の `progress.held` が 1 個で、`id` が `.held.id` と同じ、`summary` に `held-6a1` がある。`kill` の前に `$D/calls` は無い。`kill` のあと `$D/calls` が 1 行になり、`$D/prompt.txt` に `held-6a1` がある。`st2.json` の `app` の `progress.held` が空の配列。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）。最後に `kill -0 <out.json の .held.waiter_pid>` が 0 でない（待つ役は終わっている）
  - covers: r1, r2, r4
  - title: 回しているあいだの頼みは預かられ、空いたら書かれて順番待ちに入る
- [auto] s1-c2: リポジトリのルートで s1-c1 と同じ準備をし、同じ頼みを `--json` なしで `> "$D/out.txt"` に実行して、`kill $P` で止め、`$D/calls` ができるまで（最大 30 秒）待つ → `out.txt` に、預かったことと、`session-handoff` と `23:59` がある
  - covers: r1
  - title: 人が読む返事に、預かったことと書き始める見込みが出る

### Step 2: 待つ役がいないとき・書けなかったとき
- [auto] s2-c1: リポジトリのルートで s1-c1 と同じ準備をし、同じ頼みを `--json` 付きで実行して、`kill <out.json の .held.waiter_pid>` で待つ役を止めてから、`kill $P` で回している役も止める。`sleep 5` のあと `$D/calls` が無いことを確かめ、`git -C "$D/app" status --porcelain` を控えて、`GEKIDAN_HOLD_POLL=1s "$G" status --json > "$D/st1.json"` を実行し、すぐにもう一度 `git -C "$D/app" status --porcelain` を実行する。続けて `$D/calls` ができるまで（最大 30 秒）待ち、`"$G" status --json` が `held` を空と出すまで（最大 30 秒）待つ → 待つ役を止めたあとの `sleep 5` のあいだ `$D/calls` は無い。`st1.json` の `app` の `progress.held` は 1 個。`gekidan status` の直前と直後の `git status --porcelain` の出力が同じ。そのあと `$D/calls` が 1 行になり、`held` が空になる
  - covers: r4, r5
  - title: 待つ役がいない預かりは、様子を見たときに待つ役が起こし直される
- [auto] s2-c2: リポジトリのルートで s1-c1 と同じ準備をし、代役を、起動のたびに `$D/calls` に 1 行足し、一覧の `### セッション` の行の直後に ``- `session-broken` P1 solo-dev セッションを壊す`` という形の合わない 1 行を足すだけのものにして、同じ頼みを `--json` 付きで実行し、`kill $P` で止める。`$D/calls` ができるまで（最大 30 秒）待ち、`sleep 5` のあと `"$G" status --json > "$D/st.json"` を実行する → `$D/calls` は 1 行のまま（書けなかった預かりを何度も書かない）。`st.json` の `app` の `progress.held` が 1 個で、`error` が空でない文字列。`kantoku fix --queue --json --root "$D/app"` に `session-broken` の項目が無い
  - covers: r3, r4
  - title: 預かりが書けなかったら、預かりと理由が残り、くり返さない
- [auto] s2-c3: リポジトリのルートで s1-c1 と同じ準備をし、同じ頼みを `--json` 付きで実行してから、`sleep 3` のあと、`.kantoku/auto-fix-running.json` の `pid` を、`sleep 60 & P2=$!` で作った別の動いているプロセスに書き換えて、`kill $P` で最初のプロセスを止める。`sleep 5` のあと `$D/calls` が無いことと、`"$G" status --json` の `held` が 1 個であることを確かめ、`kill $P2` で止めて、`$D/calls` ができるまで（最大 30 秒）待つ → 印が残っているあいだ（`P2` が動いているあいだ）`$D/calls` は無く、`held` は 1 個。`P2` を止めたあと `$D/calls` が 1 行になる
  - covers: r2, r3
  - title: 次の修正ループが始まっていたら、預かりは残って次に空くのを待つ

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → どちらにも、`gekidan status` を含む節（`## ` 見出しの範囲）に `held` と `auto-fix-running.json` がある。日本語の節に `預か` があり、英語の節に `hold` がある。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r6
  - title: README に、回しているあいだの頼みは預かられることが書いてある

## メモ
- 2026-12-06（夜。とりまとめ役の依頼で gekidan-ask から分けた行。Sakka の判断）。オーナーの答え Q16 の後半「入口の「頼む」は断らずに預かり、空いたときに Sakka が書く形にしてください。頼んだ側には、預かったことと、書き始める見込みを返します。」
- **だれが「空いた」ことを見て書くか**（とりまとめ役の確かめた事実の候補 (a)〜(c)）: 入口が預けたときに待つ役のプロセスを起こし、待つ役が印のファイルを見て書く形にした（Sakka の案。候補のどれとも少し違う）。理由: オーナーの言葉は「空いたときに Sakka が書く」で、(b)（入口のコマンドが打たれたときだけ書く）だと、だれも `gekidan` を打たないあいだは書かれない。(a)（デーモンが合間に書く）だと、Kantoku が入口の「頼む」の決まり（順番待ちに入れる条件、読んでから入れる設定）を持つことになり、層が逆になる。待つ役なら入口だけで閉じ、Kantoku と Sakka を変えずに済む。機械を起こし直して待つ役が消えたときのために、`gekidan status` と `gekidan ask` が待つ役を起こし直す（r5）。どれにするかは聞きたかったこと。
- 待つ役が書いた結果（足した行・変えた行、質問、順番待ちに入れたもの）は、頼んだ側に直接は返らない。足した行と質問は `sakka sessions` から「様子を見る」に出る（gekidan-status の r6・r7）。順番待ちは `kantoku fix --queue` に出る。返す形を足すか（たとえば知らせのファイル）は、使ってみてから決める（Sakka の判断）。
- 「Sakka が書いているあいだ」（とりまとめ役の要件の案）は、いまの Sakka に「書いている」の印が無いので、この行では扱わない。75 で断られたときだけ預かる。
- 預かりの置き場は登録の置き場（`GEKIDAN_HOME`）の下にした（台本にも実行時ディレクトリにも書かない。入口は台本のファイルを書かない決まり。gekidan-status の r8）。
- r5 の「`gekidan status` は待つ役を起こすだけ」は、gekidan-status の r8（どのファイルも書き換えない）に合わせた。待つ役が書くのは、頼むと同じ流れ（Sakka の commit と `kantoku fix --enqueue`）。gekidan-status の要件とチェックの文は変えていない（そのチェックには預かりが無いので、待つ役は起きない）。
- 待つ役の見る間隔の既定 10 秒は Sakka の仮決め。チェックは `GEKIDAN_HOLD_POLL=1s` にして、待つ所は「最大 n 秒」で書いた。`sleep 60` のプロセスと待つ役は、スクリプトの終わりまでに必ず止める（`trap` を勧める）。
- gekidan-answer の答えも、この行の預かりの仕組みで預かる（gekidan-answer の r6）。
- チェックはデーモンを立てず、`.kantoku/auto-fix-running.json` を手で置いて、デーモンが回しているのに見立てる（sakka-busy-refuse の s1-c1 と同じ形）。写しの中で印を置くのは試験の準備。代役のエージェントで確かめ、本物のモデルは呼ばない。
- 直す前の入口では、`sakka brief` が 75 で断ると頼みが失敗に終わる（預からない）ので、s1-c1〜s2-c3 は落ちる。s3-c1 は当たる文が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、ファイルを見てコマンドを呼ぶだけ）。
- 前提（after）: gekidan-ask（頼む流れ）・sakka-busy-refuse（75 で断る口）。

## 変更の要約
- 2026-12-06: 回しているあいだの頼みを預かり、空いたら書く確かめを書いた
