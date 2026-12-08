---
id: answer-by-agent
---

## 概要
inside-run-mark で、秘書など外から呼ぶエージェントは、目印を付けたまま頼めるようになる。答えるほうは、目印だけの呼び手から受け付けると、いまの入口の「答える」も Sakka の「答える」も、答えた側の既定が本人なので、エージェントの答えが本人の答えとして残ってしまう（Sakka の分は GitHub の Issue #64）。オーナーは、代理が答えた質問を、あとで読んで直したい。
オーナーの言葉（12/7）「既定が本人（owner）なのは OK です。ただし、DAIHON_AGENT があるときは、--by の指定によらず必ず代理の答え（proxy。目印の値つき）として記録し、--by owner は断ってください。sakka answer も同じ形にして、#64 を一緒に直してください。gekidan status には、『代理が答えた質問』を出してください。私があとで読んで直せるようにするためです。」「入口の『頼む・答える・作る』と、kantoku fix --enqueue・--dequeue が断るのは、その別の印があるときだけにします。DAIHON_AGENT があるだけ（秘書など、外から呼ぶエージェント）なら受け付けます。」
この行では、目印だけの呼び手からの答えを入口でも Sakka でも受け付け、その答えを目印の値つきの代理の答えとして記録する。目印のある呼び手が本人の答えとして渡すことはできない。様子を見るに、代理が答えた質問を、直すときに打つコマンドつきで出す。

## 要件
- r1: `gekidan answer` は、中から呼ばれた印 `GEKIDAN_INSIDE_RUN` が無く、目印 `DAIHON_AGENT`（空でない値）だけがあるとき、断らずに受け付ける（inside-run-mark で残した断りを外す）。`GEKIDAN_INSIDE_RUN` があるときは今までどおり断る
- r2: `gekidan answer` は、目印があるときの答えを、`--by` を省いても `--by proxy` を付けても、代理の答え（`proxy`）として、目印の値つきで記録し、Sakka にも代理の答えとして渡す（答えのファイルの `by` は `proxy`）
- r3: `gekidan answer` は、目印があるときに、`--by owner` をはっきり付けたとき、または答えのファイルに `by` が `owner` の答えが 1 つでもあるときは、Sakka を呼ばず、何も書き換えずに、`DAIHON_AGENT` を含む理由（目印のある呼び手は本人の答えを渡せないと分かる文）を出して、0 でない終了コードで断る
- r4: 目印が無いときは今までどおり（`--by` の既定は `owner`。答えのファイルの `by` もそのまま）。`sakka answer` も同じ
- r5: `sakka answer` は、目印 `DAIHON_AGENT`（空でない値）があるとき、答えのファイルに `by` が `owner` の答えが 1 つでもあれば、エージェントを起動せず、何も書き換えずに、`DAIHON_AGENT` を含む理由を出して 0 でない終了コードで断る。`by` が `proxy` の答えは受け付け、プロンプトの代理の答えの行に `代理` と目印の値が出て、問答の記録にも目印の値が残る。`--json` の出力に `answered_by`（`by` と `agent`。目印が無ければ `agent` は `null`）が出る（GitHub の Issue #64）
- r6: 入口は、答えるたびに、登録の置き場（`GEKIDAN_HOME`）に答えの記録を残す。1 つずつ、プロジェクト・問答の id・質問の id・問い・答え（はい／いいえ／文）・答えた側（`owner`＝本人／`proxy`＝代理）・目印の値（目印があったときだけ。ほかは無し）・日時を持つ。`gekidan answer --json` の出力に `answered_by`（`by` と `agent`。目印が無ければ `agent` は `null`）が出る
- r7: `gekidan status` に、プロジェクトごとに「代理が答えた質問」が出る（答えた側が `proxy` の記録のうち、直近 7 日のもの。仮決め）。目印つきで答えたものも、目印なしで `--by proxy` を付けて答えたもの（目印の値は無し）も出る。1 つずつ、問い・答え・目印の値（あれば）・日時と、答えを直したいときに打つコマンド（`gekidan ask <プロジェクトの名前> <文>` で直しを頼む形）が出る。`--json` では、各プロジェクトの `proxy_answers`（1 つずつ `session`・`id`・`summary`（問い）・`answer`・`agent`（目印の値。無ければ `null`）・`at`・`next`）。自分待ち（`waiting`）には入れない
- r8: 本人の答え（`owner`）は、「代理が答えた質問」に出ない
- r9: Gekidan の README（英語と日本語）の入口の節に、目印のある呼び手の答えは目印の値つきの代理の答えとして記録され、本人の答えとしては渡せないこと、`gekidan status` の `proxy_answers`（代理が答えた質問）と直し方が書いてある。Sakka の README（英語と日本語）の `sakka answer` の説明に、目印があるときは `by` が `owner` の答えを断ることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 秘書の答えは、目印の値つきの代理の答えとして残り、様子を見るに出る
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで gekidan-answer の s1-c1 と同じく頼むところまで済ませて（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）質問の id を Q とし、同じ `$D/agent2.sh` を作る。`DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --yes --json > "$D/out2.json"; echo "exit=$?"` を実行し（`--by` は付けない）、続けて `"$G" status --json > "$D/st.json"` と `"$G" status > "$D/st.txt"` を実行する → `exit=0`。`out2.json` の `.answered_by.by` が `proxy`、`.answered_by.agent` が `secretary-x`、`.enqueued` が `["session-rename"]`。`$D/prompt2.txt` の、`名前に使える文字を絞りますか？` への答えを書いた行に `代理` と `secretary-x` がある。`st.json` の `app` の要素の `proxy_answers` が 1 個で、`summary` が `名前に使える文字を絞りますか？`、`agent` が `secretary-x`、`next` に `gekidan ask app` がある。`waiting` に、`summary` が `名前に使える文字を絞りますか？` の要素は無い。`st.txt` に `secretary-x` と `名前に使える文字を絞りますか？` と `gekidan ask app` がある
  - covers: r1, r2, r6, r7
  - title: 秘書が答えた質問は、目印の値つきの代理の答えとして残り、様子を見るに直し方つきで出る
- [auto] s1-c2: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで gekidan-answer の s1-c1 と同じく頼むところまで済ませて（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）質問の id を Q とし、同じ `$D/agent2.sh` を作って、目印を付けずに `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --yes --by proxy --json > "$D/out4.json"` を実行し、`"$G" status --json > "$D/st.json"` を実行する（目印の無い呼び手が代理として答える） → `out4.json` の `.answered_by.by` が `proxy`、`.answered_by.agent` が `null`。`st.json` の `app` の要素の `proxy_answers` が 1 個で、`summary` が `名前に使える文字を絞りますか？`、`agent` が `null`
  - covers: r6, r7
  - title: 目印なしで代理と付けた答えも、目印の値なしで代理が答えた質問に出る

### Step 2: 目印のある呼び手は、本人の答えを渡せない
- [auto] s2-c1: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで gekidan-answer の s1-c1 と同じく頼むところまで済ませて（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）、質問の id を Q、問答の id を S とし、`git -C "$D/app" rev-parse HEAD` を控える。代役を「起動のたびに `$D/calls-bad` に 1 行足す」もの `$D/agent-bad.sh` にし、答えのファイル `$D/answers.json` に Q への答え（`answer` が `yes`、`by` が `owner`）を書いて、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent-bad.sh"` で次の 2 つをそれぞれ `echo "exit=$?"` つきで実行する: (a) `DAIHON_AGENT=secretary-x "$G" answer app --id Q --yes --by owner`、(b) `DAIHON_AGENT=secretary-x "$G" answer app "$D/answers.json" --session S`。続けて、代役を gekidan-answer の s1-c1 の `$D/agent2.sh` に戻して、目印を付けずに `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --yes --json > "$D/out3.json"` を実行し、`"$G" status --json > "$D/st.json"` を実行する → (a) と (b) は `exit=` のあとが 0 でなく、どちらの出力にも `DAIHON_AGENT` がある。そのあいだ `$D/calls-bad` はできず、`git -C "$D/app" rev-parse HEAD` は控えと同じ。`out3.json` の `.answered_by.by` が `owner` で、`.answered_by.agent` が `null`。`st.json` の `app` の要素の `proxy_answers` が空の配列
  - covers: r3, r4, r8
  - title: 入口では、目印のある呼び手は本人の答えを渡せず、本人の答えは代理が答えた質問に出ない
- [auto] s2-c2: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで sakka-answer の s1-c1 と同じく `sakka brief` まで済ませて S・Q1 を取り、`git rev-parse HEAD` と `sakka sessions --json --root .` の出力を控える。代役を「起動のたびに `$W/calls-bad` に 1 行足す」ものにして、Q1 への答え（`answer` が `yes`、`by` が `owner`）のファイル `$W/a-owner.json` で `DAIHON_AGENT=secretary-x sakka answer "$W/a-owner.json" --session S --json --root .; echo "exit=$?"` を実行する。続けて、代役を sakka-answer の s1-c1 の `$W/agent2.sh` に替え、Q1 への答え（`answer` が `other`、`text` が `名前は 40 文字までにする`、`by` が `proxy`）のファイル `$W/a-proxy.json` で `DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh $W/agent2.sh" sakka answer "$W/a-proxy.json" --session S --json --root . > "$W/out-p.json"; echo "exit=$?"` を実行する → 1 回目は `exit=` のあとが 0 でなく、出力（標準出力か標準エラー）に `DAIHON_AGENT` がある。そのあいだ `$W/calls-bad` はできず、`git rev-parse HEAD` と `sakka sessions --json --root .` の出力は控えと同じ。2 回目は `exit=0` で、`out-p.json` の `.answered_by.by` が `proxy`、`.answered_by.agent` が `secretary-x`。`$W/prompt2.txt` の `名前は 40 文字までにする` を含む行に `代理` と `secretary-x` がある。`.session_dir` の下のファイルに `secretary-x` がある
  - covers: r5
  - title: sakka answer も、目印があれば本人の答えを断り、代理の答えを目印の値つきで受け付ける

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` の、`gekidan status` を含む節（`## ` 見出しの範囲）と、`Sakka/README.md` と `Sakka/README.ja.md` の `sakka answer` を含む節（`## ` か `### ` の見出しの範囲）を読む → Gekidan のどちらの節にも `gekidan answer` と `DAIHON_AGENT` と `proxy_answers` がある。日本語の節に `代理が答えた` がある。Sakka のどちらの節にも `DAIHON_AGENT` と `owner` がある。`README.md` と `Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r9
  - title: README に、代理の答えの記録と、様子を見るでの読み方が書いてある

## メモ
- 2026-12-07: とりまとめ役の依頼で詳細を書いた。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- 2026-12-07（2 回目）: オーナーのくわしい答え（確認 3 と質問 23）が届いたので、言葉に合わせて書き直した。変えたのは次の 4 つ。概要のオーナーの言葉は、届いた言葉そのものに替えた。
  - 答えた側の記録を「エージェント（`agent`）」から「代理（`proxy`）と目印の値」に替えた（オーナーの言葉「必ず代理の答え（proxy。目印の値つき）として記録し」）。答えた側の値は `owner`・`proxy` の 2 つだけになる。
  - 様子を見るの呼び名を「代理が答えた質問」にし、`--json` のキーを `proxy_answers` にした（オーナーの言葉。行の id は変えない）。目印なしで `--by proxy` を付けた答えも出す（代理の答えのお勧め。オーナーの「代理が答えた質問」には両方が当たると Sakka も読んだ）。s1-c2 を足した。
  - Issue #64（`sakka answer` を目印の付いた所から打つと本人の答えとして渡せる）を、この行に入れた（オーナーの言葉「sakka answer も同じ形にして、#64 を一緒に直してください」）。r5 と s2-c2 を足した。この行は Gekidan と Sakka の 2 つのリポジトリを直す（開発役は commit も push もしないので、1 本の修正ループでよい）。
  - 前の回の r7（本人や代理の答えは出さない）は、r8（本人の答えは出さない）に替えた。
- **`--by owner` を断る読み方**（r3）: 代理の答え（とりまとめ役の読み）のとおり、目印があるときに `--by owner` をはっきり付けたら断り、付けなければ（既定のままなら）目印の値つきの代理の答えとして記録する。「既定のままでも断る」読み方は、同じ文の「--by の指定によらず必ず代理の答え…として記録し」と合わないので、Sakka は質問にしなかった。
- **`sakka answer` の形**（r5）: `sakka answer` には `--by` が無く、答えのファイルの答えごとに `by`（必須）を持つ（sakka-answer の r2）。そこで「同じ形」を、目印があるとき `by` が `owner` の答えがあれば断る、`proxy` なら目印の値つきで受け付ける、と読んだ（Sakka の読み）。`by` を省けるようにはしない（sakka-answer の r7 のまま）。入口は、目印のある呼び手の答えを `proxy` にしてから `sakka answer` に渡すので、入口を通る答えは断られない。
- **inside-run-mark のあとにした**（Sakka の判断）: 目印だけの呼び手の答えを受け付けるのは、答えた側を記録するこの行と同時にする。inside-run-mark だけが入った時点では、目印だけの呼び手の答えは今までどおり断る（本人の答えとして残らないように）。
- **記録の置き場**（r6）: 入口は台本のファイルを読み書きしない（gekidan-status の r8）ので、答えの記録は登録の置き場（`GEKIDAN_HOME`）に置く。形（ファイルの名前と中身）は作る側に任せ、チェックは `gekidan answer --json` と `gekidan status --json` で見る。個人の情報は入れない（目印の値と、問い・答えの文だけ）。
- **様子を見るに出す長さ**（r7）: 直近 7 日は Sakka の仮決め（頼んで足した行の 7 日にそろえた）。オーナーの答え待ち（前の回の聞きたかったことの 5 つめ）。お勧めで進めている（とりまとめ役の代理回答）。オーナーが「読んだ」とするまで出す形にするなら、「読んだ」を記録する口が要る。自分待ち（`waiting`）に入れないのは、待っているのではなく、あとで読めばよいものなので（Sakka の判断）。
- **直し方**（r7）: 答えた質問は Sakka の問答に残らない（sakka-answer）ので、同じ質問にもう一度答える口は無い。直しは `gekidan ask` で新しく頼む形にした（Sakka の判断）。答え直しの口が要るかは、使ってみてから。
- **本物での試し**（オーナーの順の e。台本の行ではない）: オーナーの言葉「あなたが秘書の役として、目印を付けて入口を呼ぶ（例: DAIHON_AGENT=secretary-trial）。頼めること、答えが代理として記録されること、承認は断られることを、一緒に確かめてください。」。この行の r2・r7 と inside-run-mark の r6・r7 がその 3 つに当たる。
- **前からあるチェック**: gekidan-answer の s2-c1 の (f)（目印だけで断られる）は、この行が入ると断られなくなって落ちるので、inside-run-mark と一緒に、中から呼ばれた印も付けて打つ形に直してある（inside-run-mark のメモ）。gekidan-answer の s1-c1・s1-c2 と sakka-answer のチェックは目印の無いシェルで打つので、答えた側は今までどおり（`owner`・`proxy`）。sakka-answer の s1-c2 の `by: owner` の答えは目印なしで打つので断られない。
- 代役のエージェントで確かめ、本物のモデルは呼ばない。
- 直す前の道具では、s1-c1 は目印で断られるので落ちる。s1-c2・s2-c1 は `answered_by` も `proxy_answers` も無いので落ちる。s2-c2 は 1 回目が受け付けられるので落ちる。s3-c1 は当たる語が無いので落ちる。
- リスクフラグの条件にはどれも当たらない。先行調査は作らない。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: gekidan をビルドするチェックの文を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にした（準備 G・準備 N を決めた行と自分でビルドする行は `export` で決め、準備を呼ぶ行には「自分用の置き場でビルドする」の一言を足して定義を変えた）。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。s1-c1・s1-c2・s2-c1 は、文には準備 G の名前が出ないが、スクリプトが gekidan をビルドしていたので、この一言を足した（s2-c2 は gekidan をビルドしないので変えていない）。

## 変更の要約
- 2026-12-07: エージェントが答えた質問を目印の値つきで残し、様子を見るに出す確かめを書いた
- 2026-12-07: 代理の答えとして記録する形に替え、sakka answer の断り（#64）と、目印なしの代理の答えの確かめを足した
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
