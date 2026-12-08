---
id: inside-run-mark
---

## 概要
いまは、エージェントの目印が 1 つしかなく、入口の「頼む・答える・作る」と、修正ループの順番待ちに入れる口・外す口は、目印があれば値によらず断る。修正ループの開発役や Sakka が起動したエージェントが、自分で次の仕事を増やせないようにするためだが、外から呼ぶエージェント（あとで作る秘書など）にも同じ目印を付けると、何も頼めなくなる。秘書を目印なしで動かすと、今度は承認や人の確認を記録できてしまう。
オーナーの言葉（12/7）「秘書のエージェントには、目印を付けます。目印が無いと、秘書が承認や人の確認を記録できてしまうためです。形は、質問 2・12・22・23 への答えのとおりです。」「2・12・22: 断る条件を変えてください。『修正ループや Sakka の実行の中から呼ばれた』ことを示す別の印を足し、Kantoku が開発役を起動するときと、Sakka がエージェントを起動するときに付けます。入口の『頼む・答える・作る』と、kantoku fix --enqueue・--dequeue が断るのは、その別の印があるときだけにします。DAIHON_AGENT があるだけ（秘書など、外から呼ぶエージェント）なら受け付けます。daihon check と daihon approve は、今までどおり DAIHON_AGENT があれば断ります。」
この行では、中から呼ばれたことを示す印を足し、Kantoku の開発役と Sakka が起動するエージェントに付ける。入口と、入口が中で使う順番待ちの口は、その印があるときだけ断り、目印だけの秘書の頼みは最後まで通る。人の記録を断る決まりは変えない。答えるときの、答えた側の記録は次の answer-by-agent で入れる。

## 要件
- r1: Kantoku が修正ループの開発役を起動するとき（手で打つ修正ループでも、デーモンが回す修正ループでも）、開発役のプロセスの環境に、目印 `DAIHON_AGENT`（今までどおり）に加えて、中から呼ばれた印 `GEKIDAN_INSIDE_RUN` が空でない値で付く。親の環境にもう空でない値があればその値のまま、無ければ `kantoku-fix`
- r2: Sakka がエージェントを起動するどの口（`sakka write`・`sakka consult`・`sakka add`・`sakka brief`・`sakka answer`。`SAKKA_AGENT_CMD`・`SAKKA_AGENT_ONESHOT_CMD` で差し替えたコマンドも）でも、起動したプロセスに `GEKIDAN_INSIDE_RUN` が空でない値で付く。親にもう空でない値があればその値のまま、無ければ `sakka`。`DAIHON_AGENT` の付け方は今までどおり（sakka-agent-mark）
- r3: 入口の `gekidan ask` と `gekidan new` は、`GEKIDAN_INSIDE_RUN`（空でない値）があるときだけ、`sakka` も `kantoku` も呼ばず、何も作らずに、`GEKIDAN_INSIDE_RUN` を含み、修正ループや Sakka の実行の中からは頼めないと分かる理由（`中から` の語を含む）を出して、0 でない終了コードで断る。`DAIHON_AGENT` だけがあるとき（秘書など外から呼ぶエージェント）は、目印の無いときと同じに受け付ける
- r4: `gekidan answer` は、`GEKIDAN_INSIDE_RUN` があれば、`sakka` も `kantoku` も呼ばずに r3 と同じく断る（どの質問かを調べる前に断る）。`DAIHON_AGENT` だけのときの受け付けと、答えた側の記録は answer-by-agent で入れる（この行では、`DAIHON_AGENT` だけのときは今までどおり断る）
- r5: `kantoku fix --enqueue` と `--dequeue` は、`GEKIDAN_INSIDE_RUN` があるときだけ、`GEKIDAN_INSIDE_RUN` を含む理由を出して 0 でない終了コードで終わり、順番待ちは変わらない。`DAIHON_AGENT` だけのときは受け付ける
- r6: 目印 `DAIHON_AGENT` を付けた秘書が `gekidan ask` を打つと、入口が中で呼ぶ `sakka brief` と `kantoku fix --enqueue` が断られずに通り、質問と承認待ちが無ければ順番待ちに入る。デーモンが回しているあいだに預かった頼み（gekidan-ask-hold）を、待つ役のプロセスが空いたあとで書かせるときも同じ
- r7: 変えないもの: `daihon check`・`daihon approve`・ページの記録のボタンは、今までどおり `DAIHON_AGENT` があれば断る。`kantoku auto-fix` の書き換え（`--enable`・`--disable`・`--release`・`--resume`）も、今までどおり `DAIHON_AGENT` があれば断る（仮決め）
- r8: README に書いてある: Gekidan の README（英語と日本語）の入口の節に `GEKIDAN_INSIDE_RUN` と `DAIHON_AGENT` があり、`DAIHON_AGENT` だけの呼び手は頼めて、`GEKIDAN_INSIDE_RUN` があると断ることが分かる。Kantoku の README（英語と日本語）の `--enqueue` を含む段落に `GEKIDAN_INSIDE_RUN` と `DAIHON_AGENT` がある。Sakka の README（英語と日本語）の、起動したプロセスに渡す環境変数を書いた段落（`SAKKA_PROMPT_FILE` を含む段落）に `GEKIDAN_INSIDE_RUN` がある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 中から呼ばれた印が付く
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d)` に、受け取った環境の `GEKIDAN_INSIDE_RUN` と `DAIHON_AGENT` の値を `inside=<値> agent=<値>` の 1 行で `$D/env.txt` に足し、`touch fixed.txt` をして `KANTOKU_SUMMARY: fixed.txt を足した` を出す偽の開発役 `$D/env.sh` を作る。見本を 2 つ写して（`cp -R Daihon/examples/v2 "$D/w1"`、同じく `"$D/w2"`）それぞれ `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` とし、`$D/w1` で `SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $D/env.sh"` を、`$D/w2` で同じものに `GEKIDAN_INSIDE_RUN=outer-x` を付けて実行する（判定は問わない） → `$D/env.txt` が 2 行で、1 行目に `inside=kantoku-fix` があり、2 行目に `inside=outer-x` がある。どちらの行も `agent=` のあとが空でない
  - covers: r1
  - title: 修正ループの開発役に、中から呼ばれた印が付く
- [auto] s1-c2: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで `ROOT=$(pwd); W=$(mktemp -d); cp -R "$ROOT/Daihon/examples/v2" "$W/app" && cd "$W/app" && git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base` のあと、受け取った `GEKIDAN_INSIDE_RUN` と `DAIHON_AGENT` の値を `inside=<値> agent=<値>` の 1 行で `$W/env.txt` に足すだけの偽のエージェント `$W/agent.sh` と、依頼のファイル `$W/brief.md`（`## やってほしいこと` の見出しと、その下に 1 行）を作る。`PATH="$ROOT/.tools/bin:$PATH"` で、`SAKKA_AGENT_CMD="sh $W/agent.sh" sakka write --root . --no-commit`・`SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" sakka add "終わったセッションを片づける" --yes --no-commit --root .`・`SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" sakka brief "$W/brief.md" --json --root .`・`GEKIDAN_INSIDE_RUN=outer-x SAKKA_AGENT_CMD="sh $W/agent.sh" sakka write --root . --no-commit` を順に実行する（終了コードは問わない） → `$W/env.txt` が 4 行で、1〜3 行目にどれも `inside=sakka` があり、4 行目に `inside=outer-x` がある。4 行とも `agent=` のあとが空でない
  - covers: r2
  - title: Sakka が起動するエージェントに、中から呼ばれた印が付く

### Step 2: 入口と順番待ちの口は、中から呼ばれたときだけ断る
- [auto] s2-c1: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで gekidan-ask の s1-c1 の準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と代役 `$D/agent.sh` を作る。ただし代役は、`GEKIDAN_INSIDE_RUN` の値も `$D/inside.txt` に書く。`DAIHON_AGENT=secretary-x SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい sec-3c8" --json > "$D/out.json"; echo "exit=$?"` を実行し、`kantoku fix --queue --json --root "$D/app" > "$D/q.json"` を実行する（目印だけを付けた秘書が頼む） → `exit=0`。`out.json` の `.ok` が `true`、`.enqueued` が `["session-rename"]`。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）。`$D/mark.txt` が `secretary-x`、`$D/inside.txt` が `sakka`。`$D/calls` は 1 行
  - covers: r2, r3, r5, r6
  - title: 目印だけを付けた秘書の頼みは、台本が書かれて順番待ちに入る
- [auto] s2-c2: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで gekidan-ask の s1-c1 の準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と代役で、`git -C "$D/app" rev-parse HEAD` を控え、偽の `kantoku` と偽の `sakka`（呼ばれたら `$D/tool-called` に 1 行足して終了コード 3 で終わる）を `$D/bin` に置いて、`PATH="$D/bin:$PATH"` で次の 4 つをそれぞれ出力を別のファイルに取り `echo "exit=$?"` つきで実行する: (a) `GEKIDAN_INSIDE_RUN=kantoku-fix "$G" ask app "頼み"`、(b) `DAIHON_AGENT=sakka-agent GEKIDAN_INSIDE_RUN=sakka "$G" ask app "頼み" --json`、(c) `GEKIDAN_INSIDE_RUN=sakka "$G" answer app --id q1 --yes`、(d) `GEKIDAN_INSIDE_RUN=kantoku-fix "$G" new "$D/fresh" --name fresh` → 4 回とも `exit=` のあとが 0 でない。4 つの出力のどれにも `GEKIDAN_INSIDE_RUN` があり、(a) の出力に `中から` がある。`$D/tool-called` と `$D/calls` は無い。`$D/fresh` は無い。`git -C "$D/app" rev-parse HEAD` は控えと同じ
  - covers: r3, r4
  - title: 修正ループや Sakka の中からの頼み・答え・作るは、道具を呼ばずに断る
- [auto] s2-c3: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); cp -R Daihon/examples/v2 "$D/w" && cd "$D/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`PATH="$ROOT/.tools/bin:$PATH"` で次の 4 つをそれぞれ `echo "exit=$?"` つきで順に実行し、4 つ目のあとに `kantoku fix --queue --json` を実行する: (a) `DAIHON_AGENT=secretary-x kantoku fix --enqueue session-start`、(b) `GEKIDAN_INSIDE_RUN=kantoku-fix kantoku fix --dequeue session-start`、(c) `DAIHON_AGENT=secretary-x kantoku fix --dequeue session-start`、(d) `DAIHON_AGENT=kantoku-developer GEKIDAN_INSIDE_RUN=kantoku-fix kantoku fix --enqueue session-start` → (a) と (c) は `exit=0`、(b) と (d) は `exit=` のあとが 0 でなく、出力に `GEKIDAN_INSIDE_RUN` がある。最後の `--json` に `session-start` の項目が無く、`daihon/state/fix-queue.json` も無い
  - covers: r5
  - title: 順番待ちに入れる口と外す口は、目印だけなら通り、中から呼ばれたときは断る
- [auto] s2-c4: 始めに s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで gekidan-ask-hold の s1-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と流れで頼みを預けさせる。ただし代役は s2-c1 のもの（`GEKIDAN_INSIDE_RUN` の値も `$D/inside.txt` に書く）にし、頼むコマンドに `DAIHON_AGENT=secretary-x` を付け、文の末尾の語を `held-sec-9d4` にする → 頼んだときは `exit=0` で、`out.json` の `.held.id` が空でない。`kill` のあと `$D/calls` が 1 行になり、`$D/prompt.txt` に `held-sec-9d4` がある。`$D/mark.txt` が `secretary-x`、`$D/inside.txt` が `sakka`。`q.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）
  - covers: r6
  - title: 秘書の頼みを預かったときも、空いたあとで書かれて順番待ちに入る

### Step 3: 人の記録を断る決まりは変わらない
- [auto] s3-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); cp -R Daihon/examples/v2 "$D/w" && cd "$D/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`daihon/state/` を `$D/state-before` に写し、`PATH="$ROOT/.tools/bin:$PATH"` で `DAIHON_AGENT=secretary-x daihon check done-notify s2-c2 --pass --device test-display; echo "exit=$?"` と `DAIHON_AGENT=secretary-x daihon approve persona two-machine-dev; echo "exit=$?"` を実行してから、`diff -r "$D/state-before" daihon/state; echo "diff=$?"` を実行する（中から呼ばれた印の無い、目印だけの秘書が人の記録を打つ） → 2 回とも `exit=` のあとが 0 でなく、どちらの出力にも `DAIHON_AGENT` がある。`diff=0`
  - covers: r7
  - title: 目印だけの秘書でも、人の確認と承認は記録できない

### Step 4: README
- [auto] s4-c1: リポジトリのルートで、`README.md` と `README.ja.md` の `gekidan status` を含む節（`## ` 見出しの範囲）、`Kantoku/README.md` と `Kantoku/README.ja.md` の `--enqueue` を含む段落（空行で区切られたまとまり）、`Sakka/README.md` と `Sakka/README.ja.md` の `SAKKA_PROMPT_FILE` を含む段落を読む → Gekidan の 2 つの節と Kantoku の 2 つの段落に、どれも `GEKIDAN_INSIDE_RUN` と `DAIHON_AGENT` がある。Sakka の 2 つの段落に `GEKIDAN_INSIDE_RUN` がある。`README.md`・`Kantoku/README.md`・`Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r8
  - title: 3 つの README に、中から呼ばれた印と目印の違いが書いてある

## メモ
- 2026-12-07: とりまとめ役の依頼で詳細を書いた。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- 2026-12-07（2 回目）: オーナーのくわしい答え（確認 3 と質問 2・12・22）が届いた。概要のオーナーの言葉を届いた言葉そのものに替えた。要件とチェックは、前の回の形が言葉と合っていたので変えていない。前の回に代理の答えで書いた「`--enqueue`・`--dequeue` も中から呼ばれた印のときだけ断る」（r5）は、オーナーの言葉で答えが出た。
- **印の名前と値**（Sakka の仮決め。代理の答えのお勧めどおり）: 環境変数 `GEKIDAN_INSIDE_RUN`。値は Kantoku の開発役が `kantoku-fix`、Sakka が起動したエージェントが `sakka`。親にもう値があれば上書きしない（`DAIHON_AGENT` と同じく、誰が始めたかが残るように）。判断に使うのは「空でない値があるか」だけで、値の中身では分けない。覆すときは r1・r2 と s1-c1・s1-c2 の値を直す。
  - 名前の定数を `daihon-core` に置くと、Kantoku と Sakka が Daihon の新しい commit を指す必要が出て、Daihon の行を先に通すことになる。今回は 3 つ（Kantoku・Sakka・`gekidan`）がそれぞれ同じ文字列を持つ形でよい（代理の答えの「`daihon-core` の新しい口は要らない見込み」に合わせた。Sakka の判断）。
- **付ける所**（r1・r2）: オーナーの言葉のとおり、Kantoku が開発役を起動するときと、Sakka がエージェントを起動するとき。見張り（`kantoku watch`）の強いモデル（再実行用スクリプトを書く役）にも付けるかは、オーナーの言葉に無く、いま `DAIHON_AGENT` が付いているかも確かめていないので、この行では付けない（前の回の聞きたかったことの 4 つめ。オーナーの答え待ち。お勧めで進めている）。付けると、入口を確かめるチェック（gekidan-ask など）を強いモデルが初めて確かめるとき、入口に断られて確かめられなくなる。見張りが走らせる再実行用スクリプトには、今までどおりどちらの印も付けない。
- `sakka answer` は `sakka brief` と同じ口でエージェントを起動する（sakka-answer の r1）ので、s1-c2 では `sakka brief` で見て、`sakka answer` は打たない（問答を作る準備が重いため）。`sakka consult` は `sakka write` と同じ口（sakka-agent-mark のメモ）。
- **答える**（r4）: オーナーの言葉では、答えるも「別の印があるときだけ断る」側に入る。ただし、この行だけを先に入れると、目印だけの秘書が `--by` を省いて答えたとき本人の答え（`owner`）として記録されてしまう（いまの `--by` の既定が `owner` のため。Issue #64 と同じ話）。そこで、目印だけのときに答えを受け付けるのは、答えた側を記録する answer-by-agent で入れる（2 本を通して、オーナーの言葉の形になる。より戻しやすい順にした。Sakka の判断）。
- **順番待ちの口**（r5）: `--enqueue` と `--dequeue` も、中から呼ばれた印があるときだけ断る（オーナーの言葉。前の回は代理の答えのお勧めで書いた）。変えないと、目印つきの秘書の「頼む」が、入口の中の `kantoku fix --enqueue` で断られる（12/7 にとりまとめ役が確かめた事実）。終わりのまとめの質問 2 番・12 番の答え（一覧のメモ「v0.2.0 の前に」）。
- **答える**の、目印だけの呼び手の答えを代理の答えとして記録する形と、`sakka answer` の #64 は answer-by-agent（質問 23 の答え）。
- **変えないもの**（r7）: `daihon check`・`daihon approve`・ページのボタンはオーナーの言葉のとおり。`kantoku auto-fix` の書き換え（上限、止める・再開する）は、代理の答えのお勧めどおり、今までどおり `DAIHON_AGENT` があれば断る（上限はオーナーが決めるもの。より戻しやすいほう）。前の回の聞きたかったことの 3 つめ。オーナーの答え待ち。お勧めで進めている。ページのボタンと `kantoku auto-fix` は、前からあるチェック（view-choices-undo・daemon-auto-fix の s4-c1）が見ているので、ここには同じチェックを置かない。
- **前からあるチェックで直したもの**: 目印 `DAIHON_AGENT` だけで断られることを見ていた 4 つ（gekidan-ask の s4-c1、gekidan-answer の s2-c1 の (f)、gekidan-new-project の s2-c1 の (d)、fix-queue-request の s1-c3）は、この行（と answer-by-agent）が入ると断られなくなって落ちる。目印に加えて中から呼ばれた印も付けて打ち、出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` があることを見る形に直した。直す前の道具（目印で断る）でも直したあとの道具（中からの印で断る）でも通る。直したチェックは検証待ちに戻る。
- **印の無いシェルを前提にするチェック**（s1-c1〜s2-c4）は、始めに `GEKIDAN_INSIDE_RUN` を確かめ、あれば印を外さずに 77 で終わる（sakka-agent-mark と同じ書き出し）。修正ループの開発役が再実行用スクリプトを手で走らせると、開発役の印が入っているため。印を外す書き方は script-keep-inside-mark で作り直しになる。`DAIHON_AGENT` は、チェックの中で空でない値（`secretary-x` など）を付けて打つので、外から付いていても確かめられる。
- 断るときの文は言い回しで縛らず、`GEKIDAN_INSIDE_RUN` の語と、人が読む文の `中から` の語だけを見る。
- 代役のエージェントと偽の道具で確かめ、本物のモデルは呼ばない。
- 直す前の道具では、s1-c1・s1-c2 は値が空なので落ちる。s2-c1・s2-c4 は入口が目印で断るので落ちる。s2-c2 は出力に `GEKIDAN_INSIDE_RUN` が無い（(a)・(c)・(d) は目印が無いので断られもしない）ので落ちる。s2-c3 は (a)・(c) が目印で断られるので落ちる。s4-c1 は当たる語が無いので落ちる。s3-c1 は直す前でも通る（壊さないことを見る）。
- Kantoku・Sakka・Gekidan の 3 つのリポジトリを直す。開発役は commit も push もしないので、1 本の修正ループで直してよい（代理の答え）。最初の判定は「道具がいまのソースと違う」で止まる見込み（Issue #61）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の環境変数と断りの直し）。先行調査は作らない。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: gekidan をビルドするチェックの文（s2-c1・s2-c2・s2-c4。準備 G か gekidan-ask-hold の準備を呼ぶもの）に「自分用の置き場でビルドする」の一言を足して定義を変えた。準備 G は、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方になった。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。s1-c1・s1-c2・s2-c3 は gekidan をビルドしないので変えていない。

## 変更の要約
- 2026-12-07: 中から呼ばれた印を足し、入口と順番待ちの口がその印のときだけ断る確かめを書いた
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
