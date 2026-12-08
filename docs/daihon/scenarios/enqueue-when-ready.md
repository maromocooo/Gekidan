---
id: enqueue-when-ready
---

## 概要
入口が修正ループの順番待ちに行を入れるのは、頼んだとき・答えたとき・預かった頼みを書かせたときだけで、そのときに入れられなかった行は、返事に理由が出るだけで、あとから入れる役がいない。本物での試し（12/7）では、ペルソナの承認待ちで入らなかった行も、依存先がまだ通っていなくて断られた行も、承認のあと・依存先が通ったあとに、秘書の役が様子を見てコマンドを打つまで入らなかった。秘書に任せる形では、承認のたび・依存先が通るたびに、だれかが様子を見てコマンドを打つ必要がある。
オーナーの言葉（12/7）「承認したら自動で入る形は、tag のあとの Issue にしてください。」（12/8 朝。順の案「#67: 承認や依存先が済んだら、入口が自分で順番待ちに入れる」に）「順の 3〜9: 案のとおりでかまいません。」
この行では、入口が、あとで解ける理由（ペルソナの承認待ち、Kantoku が断った）で入れなかった行を、入口の待つ役に覚えさせ、入れられるようになったら待つ役が順番待ちに入れるようにする。入れられるかは今までどおり Kantoku の確かめる口で決め、「読んでから入れる」設定には従い、承認は今までどおり人だけが記録する。様子を見るには、待っている行と、入口が入れた行が出る。

## 要件
- r1: `gekidan ask`・`gekidan answer`・預かりの待つ役が、頼んだ回の行を順番待ちに入れなかったとき、その理由がペルソナの承認待ちか、`kantoku fix --enqueue` が断ったことなら、その行（シナリオと問答の id）を待つ行として登録の置き場の下に覚え、入れる待つ役のプロセスを起こす（そのプロジェクトの待つ役がもう動いていれば起こさない）。質問が残って入れなかった行は、待つ行にしない。その回に「読んでから入れる」設定（`enqueue` が `review`）だったときは、承認待ちのペルソナがあっても、どの行も待つ行にしない。`--json` の返事に `enqueue_wait`（待つ行が無ければ `null`。あれば `scenarios`〔待つ行のシナリオの配列〕・`waiter_pid`・`until`〔待つのをやめる日時〕）が出て、人が読む返事には、待つ行ごとに「入れられるようになったら入口が入れる」ことが出る
- r2: 入れる待つ役は、決まった間隔で待つ行を確かめる。待つ行は、`gekidan status` の「順番待ちに入れられる行」（status-enqueue-ready の r2）と同じ絞り方で、その問答に質問が残っておらず、順番待ちにまだ入っておらず、`kantoku fix --enqueue <シナリオ> --check --json` が `would_add` と答えたときだけ、`kantoku fix --enqueue <シナリオ> --root <場所> --json` で入れる（入った理由は「作る」）。`already` なら入れずに待つのをやめ、`refused` なら待ち続ける。見る間隔は環境の `GEKIDAN_ENQUEUE_POLL`（`1s`・`2m` の形）で変えられ、無ければ 1 分
- r3: 入れる待つ役は、設定ファイル `<登録の置き場>/config.json` を見るたびに読み直し、`enqueue` が `review` のあいだは入れずに待ち、`now` に戻る（または `enqueue` が無くなる）と入れる
- r4: 待つ行は、待ち始めてから決まった長さ（環境の `GEKIDAN_ENQUEUE_MAX_WAIT`。`2s`・`3h`・`7d` の形。無ければ 7 日）が過ぎたら、入れずに待つのをやめる。待つのをやめた行は、今までどおり `gekidan status` の「順番待ちに入れられる行」に、入れられるようになれば入れるコマンドつきで出る。待つ役は、待つ行が無くなったら終わる。そのプロジェクトの登録が無くなったとき、登録の置き場が無くなったときも終わる
- r5: 入れる待つ役は、順番待ちに入れるだけで、承認（`daihon approve`）も人の確認も記録せず、Sakka も呼ばず、台本のファイルを読み書きせず、commit もしない。自分の記録（待つ行、入れた行、待つのをやめた行）は登録の置き場の下にだけ書く
- r6: `gekidan status` に、プロジェクトごとに、待つ行（`--json` では `progress.enqueue_waiting` の配列。1 つずつ `scenario`・`session`・`since`・`until`）と、入れる待つ役のプロセス（`progress.enqueue_waiter`。いなければ `null`）と、直近 7 日に入口の待つ役が入れた行（`progress.auto_enqueued` の配列。1 つずつ `scenario`・`session`・`at`）が出る。人が読む形では、待つ行は「入れられるようになったら入口が入れる」、入れた行は「入口が入れた」の言葉で出る。「順番待ちに入れられる行」（`enqueue_ready`）は今までどおり出る
- r7: 待つ行があるのに入れる待つ役がいない（機械を起こし直したときなど）ときは、`gekidan status` と `gekidan ask` が待つ役を起こし直す（預かりの待つ役と同じ。gekidan-ask-hold の r5）。`gekidan status` は待つ役を起こすだけで、自分では順番待ちに入れず、プロジェクトのどのファイルも書き換えない。中から呼ばれた印 `GEKIDAN_INSIDE_RUN`（空でない値）がある所から呼ばれた `gekidan status` は、待つ役を起こさない。待つ役は、その印があると、何も入れずに終わる
- r8: Gekidan の README（英語と日本語）の入口の節に、あとで解ける理由で入れなかった行は入口の待つ役が待ち、承認や依存先が済むと入れること、`GEKIDAN_ENQUEUE_POLL` と `GEKIDAN_ENQUEUE_MAX_WAIT`、「読んでから入れる」設定のあいだは入れないこと、承認は今までどおり人が自分の端末で打つこと、`gekidan status` の `enqueue_waiting` と `auto_enqueued` が書いてある。Quick start の最初のコードブロックは変えない。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: ペルソナを承認できる形に戻ると、待つ役が入れる
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで gekidan-ask の s1-c1 の準備 G をし、`B=$(git -C "$D/app" rev-parse HEAD)` を控える。代役 `$D/agent-p.sh` を作る。代役は gekidan-ask の s1-c1 の代役と同じことをし（`$D/calls` に 1 行足す、行 `session-rename`〔`@solo-dev`〕と詳細を足す）、加えて `daihon/personas/solo-dev.md` の末尾に `- 試しで足した 1 行` の 1 行を足す（承認済みのペルソナが承認のあとで変わった形になる）。`GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent-p.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out.json"; echo "exit=$?"` を実行し、`sleep 3` のあと `"$G" status --json > "$D/st1.json"` と `kantoku fix --queue --json --root "$D/app" > "$D/q1.json"` を実行する。次に `git -C "$D/app" checkout "$B" -- daihon/personas/solo-dev.md && git -C "$D/app" commit -qm restore` でペルソナを承認したときの中身に戻し（承認の記録には触らない）、`H=$(git -C "$D/app" rev-parse HEAD)` を控えて、`kantoku fix --queue --json --root "$D/app"` に `session-rename` の項目が出るまで（最大 30 秒）待ち、`"$G" status --json > "$D/st2.json"` を実行して、`kill -0 <out.json の .enqueue_wait.waiter_pid>` が 0 でなくなるまで（最大 30 秒）待つ → `exit=0`。`out.json` の `.approvals` に `daihon approve persona solo-dev` を含む要素があり、`.enqueued` が空の配列、`.not_enqueued` に `scenario` が `session-rename` の要素があり、`.enqueue_wait.scenarios` が `["session-rename"]` で、`.enqueue_wait.waiter_pid` が数。`st1.json` の `app` の要素の `progress.enqueue_waiting` に `scenario` が `session-rename` の要素がちょうど 1 つあり、`q1.json` に `session-rename` の項目が無い。戻したあと 30 秒のうちに順番待ちに `session-rename` が入り、入った理由が「作る」（`build`）。`st2.json` の `app` の要素の `progress.enqueue_waiting` に `session-rename` の要素が無く、`progress.auto_enqueued` に `scenario` が `session-rename` の要素がある。待つ役は 30 秒のうちに終わる。`$D/calls` は 1 行のまま。`git -C "$D/app" rev-parse HEAD` が `H` と同じ。`$D/app/daihon/state/approvals.json` の中身が `Daihon/examples/v2/daihon/state/approvals.json` と同じ
  - covers: r1, r2, r5, r6
  - title: 承認待ちで入らなかった行が、承認できる形に戻ると、だれも打たずに順番待ちに入る
- [auto] s1-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、s1-c1 と同じ準備と代役で、同じ頼みを `--json` なしで `GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent-p.sh" "$G" ask app "セッションの名前を後から変えたい" > "$D/out.txt"` で実行し、`"$G" status > "$D/st1.txt"` を実行する。s1-c1 と同じくペルソナを戻して commit し、順番待ちに `session-rename` が出るまで（最大 30 秒）待ってから、`"$G" status > "$D/st2.txt"` を実行する。最後に `"$G" status --json` の `app` の要素の `progress.enqueue_waiter` が `null` になるまで（最大 30 秒）待つ → `out.txt` と `st1.txt` に、`session-rename` と `入れられるようになったら入口が入れる` をどちらも含む行がある。`st2.txt` に、`session-rename` と `入口が入れた` をどちらも含む行がある。`progress.enqueue_waiter` は 30 秒のうちに `null` になる
  - covers: r1, r6
  - title: 人が読む返事と様子に、入口が待っていることと、入口が入れたことが出る

### Step 2: 依存先が通ったとき、読んでから入れる設定、待つ期限
- [auto] s2-c1: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで準備 G をする。代役 `$D/agent-d.sh` を作る。代役は gekidan-ask の s1-c1 の代役と同じだが、足す行を ``- `session-tag` [P3] @solo-dev: セッションに目印の言葉を付ける``（補助行 `  - after: session-start`）にし、その詳細（`## 概要` に 1 行、`## 要件` に `r1`、`## ステップ` に `r1` を覆う `[auto]` のチェック 1 つ。形式チェックが通るもの）を書く（見本では `session-start` は `s1-c3` が未検証で通っていない）。`GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent-d.sh" "$G" ask app "セッションに目印を付けたい" --json > "$D/out.json"` を実行し、`sleep 3` のあと `kantoku fix --queue --json --root "$D/app" > "$D/q1.json"` を実行する。次に `$D/app/daihon/scenarios/session-start.md` から、`s1-c3` のチェックの行と、そのすぐ下の `  - covers: r3` の行と、`- r3:` で始まる要件の行の 3 行を消して（一時ファイルに書いてから置き換える）commit し（`session-start` が通った形になる）、`kantoku fix --queue --json --root "$D/app"` に `session-tag` の項目が出るまで（最大 30 秒）待って、`kill -0 <out.json の .enqueue_wait.waiter_pid>` が 0 でなくなるまで（最大 30 秒）待つ → `out.json` の `.approvals` が空の配列、`.not_enqueued` に `scenario` が `session-tag` で `reason` に `session-start` がある要素があり、`.enqueue_wait.scenarios` が `["session-tag"]`。`q1.json` に `session-tag` の項目が無い。消して commit したあと 30 秒のうちに順番待ちに `session-tag` が入り、入った理由が「作る」（`build`）。待つ役は 30 秒のうちに終わる
  - covers: r1, r2, r4
  - title: 依存先が通っていなくて断られた行が、依存先が通ると順番待ちに入る
- [auto] s2-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、s1-c1 と同じ準備と代役で、同じ頼みを `--json` 付きで `GEKIDAN_ENQUEUE_POLL=1s` を付けて実行する（設定ファイルは置かない）。続けて `mkdir -p "$GEKIDAN_HOME" && printf '{"enqueue":"review"}\n' > "$GEKIDAN_HOME/config.json"` を書いてから、s1-c1 と同じくペルソナを戻して commit する。`sleep 5` のあと `kantoku fix --queue --json --root "$D/app" > "$D/q1.json"` と `"$G" status --json > "$D/st1.json"` を実行する。次に `printf '{"enqueue":"now"}\n' > "$GEKIDAN_HOME/config.json"` に書き換え、`kantoku fix --queue --json --root "$D/app"` に `session-rename` の項目が出るまで（最大 30 秒）待ち、`kill -0 <out.json の .enqueue_wait.waiter_pid>` が 0 でなくなるまで（最大 30 秒）待つ → `q1.json` に `session-rename` の項目が無い。`st1.json` の `app` の要素の `enqueue_ready` に `scenario` が `session-rename` の要素があり、`progress.enqueue_waiting` にも `session-rename` の要素がある。`now` に書き換えたあと 30 秒のうちに順番待ちに `session-rename` が入り、入った理由が「作る」（`build`）。待つ役は 30 秒のうちに終わる
  - covers: r3, r6
  - title: 「読んでから入れる」設定のあいだは待つ役も入れず、戻すと入れる
- [auto] s2-c3: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、s1-c1 と同じ準備と代役で、同じ頼みを `--json` 付きで `GEKIDAN_ENQUEUE_POLL=1s GEKIDAN_ENQUEUE_MAX_WAIT=2s` を付けて実行する。`kill -0 <out.json の .enqueue_wait.waiter_pid>` が 0 でなくなるまで（最大 30 秒）待ってから、s1-c1 と同じくペルソナを戻して commit し、`sleep 5` のあと `kantoku fix --queue --json --root "$D/app" > "$D/q1.json"` と `"$G" status --json > "$D/st1.json"` を実行する → 待つ役は 30 秒のうちに終わる。`q1.json` に `session-rename` の項目が無い。`st1.json` の `app` の要素の `progress.enqueue_waiting` に `session-rename` の要素が無く、`progress.enqueue_waiter` が `null` で、`enqueue_ready` に `scenario` が `session-rename` の要素がある（入れるコマンドつきで今までどおり出る）
  - covers: r4, r6
  - title: 待つ期限が過ぎた行は入れず、様子を見るの入れられる行に今までどおり出る

### Step 3: 待つ役の起こし直しと、待たない行
- [auto] s3-c1: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、s1-c1 と同じ準備と代役で、同じ頼みを `--json` 付きで `GEKIDAN_ENQUEUE_POLL=1s` を付けて実行し、`kill <out.json の .enqueue_wait.waiter_pid>` で待つ役を止める。s1-c1 と同じくペルソナを戻して commit し、`sleep 3` のあと `kantoku fix --queue --json --root "$D/app" > "$D/q1.json"` を実行する。続けて `git -C "$D/app" status --porcelain > "$D/g1.txt"` を控え、`GEKIDAN_INSIDE_RUN=kantoku-fix GEKIDAN_ENQUEUE_POLL=1s "$G" status --json > "$D/st1.json"` を実行して、`sleep 3` のあと `kantoku fix --queue --json --root "$D/app" > "$D/q2.json"` を実行する。次に印を付けずに `GEKIDAN_ENQUEUE_POLL=1s "$G" status --json > "$D/st2.json"` を実行し、すぐに `git -C "$D/app" status --porcelain > "$D/g2.txt"` を実行して、`kantoku fix --queue --json --root "$D/app"` に `session-rename` の項目が出るまで（最大 30 秒）待ち、`"$G" status --json` の `app` の要素の `progress.enqueue_waiter` が `null` になるまで（最大 30 秒）待つ → `q1.json` と `q2.json` に `session-rename` の項目が無い（待つ役がいないあいだと、中から呼ばれた様子見のあとは入らない）。`st2.json` の `app` の要素の `progress.enqueue_waiting` に `session-rename` の要素がある。`g1.txt` と `g2.txt` が同じ。印を付けない様子見のあと 30 秒のうちに順番待ちに `session-rename` が入り、入った理由が「作る」（`build`）。`progress.enqueue_waiter` は 30 秒のうちに `null` になる
  - covers: r7
  - title: 待つ役がいなくても、様子を見たときに起こし直され、中から呼ばれた様子見では起きない
- [auto] s3-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで準備 G をし、gekidan-ask の s2-c1 の代役（行 `session-rename` と詳細を足し、質問を 1 つ出す）で `GEKIDAN_ENQUEUE_POLL=1s SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out1.json"` を実行する。次に設定 `{"enqueue":"review"}` を s2-c2 と同じく書き、`git -C "$D/app" reset -q --hard HEAD~1` で戻してから、s1-c1 の代役 `$D/agent-p.sh` で同じ頼みを `--json` 付きで `GEKIDAN_ENQUEUE_POLL=1s` を付けて `> "$D/out2.json"` に実行し、`sleep 2` のあと `"$G" status --json > "$D/st.json"` を実行する → `out1.json` の `.questions` が 1 個で、`.enqueue_wait` が `null`。`out2.json` の `.not_enqueued` に `scenario` が `session-rename` の要素があり、`.enqueue_wait` が `null`。`st.json` の `app` の要素の `progress.enqueue_waiting` が空の配列で、`progress.enqueue_waiter` が `null`
  - covers: r1
  - title: 質問が残った行と、読んでから入れる設定の行は、待つ役が待たない

### Step 4: README
- [auto] s4-c1: リポジトリのルートで `README.md` と `README.ja.md` を読み、`git show be63a50:README.md` と `git show be63a50:README.ja.md` の、`scripts/build-tools.sh` を含む最初のコードブロックの中身と、今の 2 つの README の同じコードブロックの中身を比べる → どちらにも、`gekidan status` を含む節（`## ` 見出しの範囲。その下の `### ` の節を含む）に `GEKIDAN_ENQUEUE_POLL`・`GEKIDAN_ENQUEUE_MAX_WAIT`・`enqueue_waiting`・`auto_enqueued`・`review`・`daihon approve persona` がある。2 つの README とも、そのコードブロックの中身が `be63a50` のものと同じ。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r8
  - title: README に、入口の待つ役が承認や依存先のあとで入れることが書いてある

## メモ
- 2026-12-08（6 回目）: とりまとめ役の依頼で詳細を書いた。GitHub の Issue #67。tag `v0.2.0` のあとの直しで、`dev` にためる（版の番号は上げない）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **だれが入れるか**（Issue の「決まっていないこと」）: 代理の答えのお勧めのとおり、入口の側の待つ役にした（仮決め。聞きたかったこと）。理由は代理の答えのまま: どの行が「頼まれて足した・変えた行」かを知っているのは入口の控えだけ。Kantoku のデーモンが入口を呼ぶ形は、3 つの道具が入口に依存する（入口は薄い扉、の決まりに反する）。`gekidan status` を呼んだときだけ入れる形は、見るコマンドが書き込むことになり、だれも呼ばなければ入らない。
- **待つ行にする理由**（r1）: ペルソナの承認待ちと、`kantoku fix --enqueue` が断ったとき。Kantoku の断る理由（依存先が通っていない、など）を入口が文で見分けると、Kantoku の言い回しに縛られるので、断った行は全部待つ行にし、`--check` が `would_add` になったときだけ入れる（Sakka の判断）。作り終わった行など、ずっと入れられない行も待つことになるが、待つ期限（r4）で終わる。
- **入れる条件**（r2）: `gekidan status` の「順番待ちに入れられる行」と同じ絞り方にした（代理の答え）。様子を見るに入れられると出る行と、待つ役が入れる行が食い違わないようにするため。
- **待つ期限**（r4）: 代理の答えのお勧めのとおり、付けて 7 日にした（仮決め。聞きたかったこと）。期限は、待ち始めてから行ごとに数える。チェックで確かめられるように、長さを環境の `GEKIDAN_ENQUEUE_MAX_WAIT` で変えられるようにした（Sakka の判断）。
- **見る間隔**（r2）: 預かりの `GEKIDAN_HOLD_POLL`（既定 10 秒）とは別の変数 `GEKIDAN_ENQUEUE_POLL` にし、既定を 1 分にした（代理の答えの案。承認は何時間も先のことがあるため）。預かりの待つ役と同じプロセスにするか別のプロセスにするかは、作る側に任せる（チェックは `enqueue_wait.waiter_pid` と `progress.enqueue_waiter` だけを見る）。
- **目印**（r7）: 待つ役は入口から起きるので、中から呼ばれた印 `GEKIDAN_INSIDE_RUN` がある所から呼ばれた `gekidan ask`・`gekidan answer` は今までどおり断り、待つ役も起きない。`gekidan status` は印があっても見られる（今までどおり）が、待つ役は起こさない（Sakka の判断。中から呼ばれた様子見が、外で動き続けるプロセスを残さないように）。目印 `DAIHON_AGENT` は、預かりの待つ役と同じく頼んだ側のものを引き継いでよい（代理の答え。`kantoku fix --enqueue` は目印だけなら受け付ける）。
- **承認は記録しない**（r5）: エージェントは承認を記録しない、の線は変えない。待つ役は入れるだけ。入れたあとに回すかどうかは、今までどおりデーモンの上限（1 日の本数など）が決める。入口が入れた行を人が `kantoku fix --dequeue` で外したら、待つ役はもう入れ直さない（待つ行から消えているため）。
- **確かめ方**: 再実行用スクリプトは目印 `DAIHON_AGENT` つきで回り、`daihon approve` は断られるので、本物の承認はチェックにできない（status-enqueue-ready のメモと同じ）。代わりに、代役が承認済みのペルソナ `solo-dev` を書き足して承認後に変更ありの形にし、あとでペルソナのファイルを承認したときの中身に戻して、承認済みの形に戻す（s1-c1）。承認の記録 `approvals.json` には触らず、変わらないことも見る。依存先が通ったことは、写しの中で `session-start` の未検証のチェックを消して通った形にする（s2-c1。見本の `s1-c1`・`s1-c2`・`s2-c1` は通った記録がある）。どちらも一時フォルダの写しの中の試験の準備で、台本の書き手の決まりには当たらない。
- 待つ役は自分のプロセスグループで動き、チェックのプロセスのまとまりから外れるので、チェックはどれも、待つ役が終わるのを見てから終わる（`kill -0` か `progress.enqueue_waiter`）か、自分で止める。`GEKIDAN_HOME` は一時フォルダなので、消えたあとに残った待つ役も r4 のとおり終わる。
- 前からあるチェックの文は変えていない。gekidan-ask の s2-c2（ペルソナ `night-dev` が承認されない）と s2-c3（依存先 `session-handoff` が落ちている）は、直したあと待つ役が起きるが、入れられるようにならないので、期待（順番待ちに入らない）は変わらない。そのとき起きた待つ役は、一時フォルダの `GEKIDAN_HOME` が消えたあとに終わる。status-enqueue-ready のチェックは「読んでから入れる」設定で回すので、待つ役は起きない。status-enqueue-ready の r4（`gekidan status` は自分では入れない）と gekidan-status の r8（どのファイルも書き換えない）は、r7 のとおり守る。readme-tag-notes の #70 の項目（承認し直すまで入らない）は、直したあとも正しい（承認したあとに入口が入れる）。
- 直す前の入口には `enqueue_wait` も待つ役も無いので、s1-c1〜s3-c2 は落ちる（s3-c2 は `.enqueue_wait` が無いので落ちる）。s4-c1 は当たる語が無いので落ちる。
- `gekidan answer` と預かりの待つ役から待つ行ができる道（r1）は、`gekidan ask` と同じ流れ（入れなかった行を返す所）に足す見込みで、チェックは `gekidan ask` だけで見る（Sakka の判断。answer の道まで見ると、チェックが答えの準備の分だけ長くなるため）。
- 直すのは Gekidan のリポジトリの入口 `gekidan` だけ（代理の答えの見立て）。Kantoku の確かめる口（enqueue-check）と入れる口はそのまま使う。Kantoku の側に足す口が要ると分かったら、別の行にする。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、3 つの道具のコマンドを呼ぶだけ）。
- 前提（after）: status-enqueue-ready（入れられる行の絞り方と `--check` の使い方。enqueue-check を含む）と gekidan-ask-hold（待つ役の作りと、起こし直し）。

## 変更の要約
- 2026-12-08: 承認や依存先が済んだら、入口の待つ役が順番待ちに入れる確かめを書いた
