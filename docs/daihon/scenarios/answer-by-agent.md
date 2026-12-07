---
id: answer-by-agent
---

## 概要
inside-run-mark で、秘書など外から呼ぶエージェントは、目印を付けたまま頼めるようになる。答えるほうは、目印だけの呼び手から受け付けると、いまの入口の「答える」は答えた側の既定が本人なので、エージェントの答えが本人の答えとして残ってしまう。オーナーは、エージェントが代わりに答えた質問を、あとで読んで直したい。
オーナーの言葉（12/7）「gekidan answer の記録に、答えたのが人かエージェントか（目印の値）を残し、gekidan status に『エージェントが答えた質問』を出す。私があとで読んで直せるようにするためです。」「入口（頼む・答える・作る）が断るのは、その別の印があるときだけにする。DAIHON_AGENT があるだけ（秘書など、外から呼ぶエージェント）なら受け付ける。」
この行では、目印だけの呼び手からの答えを受け付け、その答えを代理の答えとして Sakka に渡し、答えた側（目印の値）を入口の記録に残す。様子を見るに、エージェントが答えた質問を、直すときに打つコマンドつきで出す。目印のある呼び手が本人の答えとして渡すことはできない。

## 要件
- r1: `gekidan answer` は、中から呼ばれた印 `GEKIDAN_INSIDE_RUN` が無く、目印 `DAIHON_AGENT`（空でない値）だけがあるとき、断らずに受け付ける（inside-run-mark で残した断りを外す）。`GEKIDAN_INSIDE_RUN` があるときは今までどおり断る
- r2: 目印があるときの答えは、`--by` を省いても `--by proxy` を付けても、代理の答えとして Sakka に渡し（答えのファイルの `by` は `proxy`）、答えた側をエージェント（`agent`）と、目印の値として記録する
- r3: 目印があるときに、`--by owner` をはっきり付けたとき、または答えのファイルに `by` が `owner` の答えが 1 つでもあるときは、Sakka のエージェントを起動せず、何も書き換えずに、`DAIHON_AGENT` を含む理由（目印のある呼び手は本人の答えを渡せないと分かる文）を出して、0 でない終了コードで断る
- r4: 目印が無いときは今までどおり（`--by` の既定は `owner`。答えのファイルの `by` もそのまま）
- r5: 入口は、答えるたびに、登録の置き場（`GEKIDAN_HOME`）に答えの記録を残す。1 つずつ、プロジェクト・問答の id・質問の id・問い・答え（はい／いいえ／文）・答えた側（`owner`＝本人／`proxy`＝代理／`agent`＝エージェント）・目印の値（エージェントのときだけ。ほかは無し）・日時を持つ。`gekidan answer --json` の出力に `answered_by`（`by` と `agent`。目印が無ければ `agent` は `null`）が出る
- r6: `gekidan status` に、プロジェクトごとに「エージェントが答えた質問」が出る（答えた側が `agent` の記録のうち、直近 7 日のもの。仮決め）。1 つずつ、問い・答え・目印の値・日時と、答えを直したいときに打つコマンド（`gekidan ask <プロジェクトの名前> <文>` で直しを頼む形）が出る。`--json` では、各プロジェクトの `agent_answers`（1 つずつ `session`・`id`・`summary`（問い）・`answer`・`agent`・`at`・`next`）。自分待ち（`waiting`）には入れない
- r7: 本人や代理（目印の無い呼び手）の答えは、「エージェントが答えた質問」に出ない
- r8: Gekidan の README（英語と日本語）の入口の節に、目印のある呼び手の答えは代理の答えとして記録され、本人の答えとしては渡せないこと、`gekidan status` の `agent_answers`（エージェントが答えた質問）と直し方が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: エージェントの答えは、目印の値つきで残り、様子を見るに出る
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで gekidan-answer の s1-c1 と同じく頼むところまで済ませて質問の id を Q とし、同じ `$D/agent2.sh` を作る。`DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --yes --json > "$D/out2.json"; echo "exit=$?"` を実行し（`--by` は付けない）、続けて `"$G" status --json > "$D/st.json"` と `"$G" status > "$D/st.txt"` を実行する → `exit=0`。`out2.json` の `.answered_by.by` が `agent`、`.answered_by.agent` が `secretary-x`、`.enqueued` が `["session-rename"]`。`$D/prompt2.txt` の、`名前に使える文字を絞りますか？` への答えを書いた行に `代理` がある。`st.json` の `app` の要素の `agent_answers` が 1 個で、`summary` が `名前に使える文字を絞りますか？`、`agent` が `secretary-x`、`next` に `gekidan ask app` がある。`waiting` に、`summary` が `名前に使える文字を絞りますか？` の要素は無い。`st.txt` に `secretary-x` と `名前に使える文字を絞りますか？` と `gekidan ask app` がある
  - covers: r1, r2, r5, r6
  - title: 秘書が答えた質問は、代理の答えとして目印の値つきで残り、様子を見るに直し方つきで出る

### Step 2: 目印のある呼び手は、本人の答えを渡せない
- [auto] s2-c1: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで gekidan-answer の s1-c1 と同じく頼むところまで済ませて、質問の id を Q、問答の id を S とし、`git -C "$D/app" rev-parse HEAD` を控える。代役を「起動のたびに `$D/calls-bad` に 1 行足す」もの `$D/agent-bad.sh` にし、答えのファイル `$D/answers.json` に Q への答え（`answer` が `yes`、`by` が `owner`）を書いて、`SAKKA_AGENT_ONESHOT_CMD="sh $D/agent-bad.sh"` で次の 2 つをそれぞれ `echo "exit=$?"` つきで実行する: (a) `DAIHON_AGENT=secretary-x "$G" answer app --id Q --yes --by owner`、(b) `DAIHON_AGENT=secretary-x "$G" answer app "$D/answers.json" --session S`。続けて、代役を gekidan-answer の s1-c1 の `$D/agent2.sh` に戻して、目印を付けずに `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --yes --json > "$D/out3.json"` を実行し、`"$G" status --json > "$D/st.json"` を実行する → (a) と (b) は `exit=` のあとが 0 でなく、どちらの出力にも `DAIHON_AGENT` がある。そのあいだ `$D/calls-bad` はできず、`git -C "$D/app" rev-parse HEAD` は控えと同じ。`out3.json` の `.answered_by.by` が `owner` で、`.answered_by.agent` が `null`。`st.json` の `app` の要素の `agent_answers` が空の配列
  - covers: r3, r4, r7
  - title: 目印のある呼び手は本人の答えを渡せず、本人の答えはエージェントの答えに出ない

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` の、`gekidan status` を含む節（`## ` 見出しの範囲）を読む → どちらの節にも `gekidan answer` と `DAIHON_AGENT` と `agent_answers` がある。日本語の節に `エージェントが答えた` がある。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r8
  - title: README に、エージェントの答えの記録と、様子を見るでの読み方が書いてある

## メモ
- 2026-12-07: とりまとめ役の依頼で詳細を書いた。オーナーの言葉は概要に写したもの（12/7、終わりのまとめの確認 3 への答え）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **inside-run-mark のあとにした**（Sakka の判断）: 目印だけの呼び手の答えを受け付けるのは、答えた側を記録するこの行と同時にする。inside-run-mark だけが入った時点では、目印だけの呼び手の答えは今までどおり断る（本人の答えとして残らないように）。
- **答えた側の決め方**（r2・r3）: オーナーの言葉は「答えたのが人かエージェントか（目印の値）を残す」。目印があれば `--by` によらずエージェントとして記録し、目印つきで `--by owner` をはっきり付けたら断る、は代理の答えのお勧めどおり。Sakka には `owner`・`proxy` の 2 つしか渡せない（sakka-answer の r2）ので、エージェントの答えは `proxy`（代理）として渡し、「エージェントだった」ことと目印の値は入口の記録に残す。終わりのまとめの質問 23 番の答え（一覧のメモ「v0.2.0 の前に」）。
- **Issue #64**（`sakka answer` を目印の付いた所から打つと、本人の答えとして渡せる）は、この行に入れていない。入口を通る答えはこの行で守られるが、`sakka answer` を直接打つ形は残る。直すなら Sakka の小さな行を別に足す（聞きたかったこと）。
- **記録の置き場**（r5）: 入口は台本のファイルを読み書きしない（gekidan-status の r8）ので、答えの記録は登録の置き場（`GEKIDAN_HOME`）に置く。形（ファイルの名前と中身）は作る側に任せ、チェックは `gekidan answer --json` と `gekidan status --json` で見る。個人の情報は入れない（目印の値と、問い・答えの文だけ）。
- **様子を見るに出す長さ**（r6）: 直近 7 日は Sakka の仮決め（頼んで足した行の 7 日にそろえた）。オーナーが「読んだ」とするまで出す形もある（そのときは「読んだ」を記録する口が要る）。聞きたかったこと。自分待ち（`waiting`）に入れないのは、待っているのではなく、あとで読めばよいものなので（Sakka の判断）。
- **直し方**（r6）: 答えた質問は Sakka の問答に残らない（sakka-answer）ので、同じ質問にもう一度答える口は無い。直しは `gekidan ask` で新しく頼む形にした（Sakka の判断）。答え直しの口が要るかは、使ってみてから。
- **前からあるチェック**: gekidan-answer の s2-c1 の (f)（目印だけで断られる）は、この行が入ると断られなくなって落ちるので、inside-run-mark と一緒に、中から呼ばれた印も付けて打つ形に直した（inside-run-mark のメモ）。gekidan-answer の s1-c1・s1-c2 は目印の無いシェルで打つので、答えた側は今までどおり（`owner`・`proxy`）。gekidan-answer の s1-c2 の `by: proxy` の答え（目印なし）は、「エージェントが答えた質問」に出ない（r7）。
- 代役のエージェントで確かめ、本物のモデルは呼ばない。
- 直す前の道具では、s1-c1 は目印で断られるので落ちる。s2-c1 は `answered_by` も `agent_answers` も無いので落ちる。s3-c1 は当たる語が無いので落ちる。
- Gekidan のリポジトリの入口 `gekidan` だけを直す。リスクフラグの条件にはどれも当たらない。先行調査は作らない。

## 変更の要約
- 2026-12-07: エージェントが答えた質問を目印の値つきで残し、様子を見るに出す確かめを書いた
