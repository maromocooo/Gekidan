---
id: daemon-wait-sakka
---

## 概要
Issue #81。入口の「頼む」で Sakka が台本を書いている最中に、デーモンが同じ作業中のフォルダで次の修正ループを始め、開発役が読んでいるチェックと、締めに見張り直すチェックが食い違うおそれがある（sakka-busy-refuse が防いでいることの、逆の順）。
オーナーの言葉（2026-12-09）「#81（Sakka が書いている最中に、デーモンが次の 1 本を始める）は、秘書に開発を頼む使い方で日常的に起きるので、早めに直してください。順は、readme-ci-badge と ci-result-record の前にしてください。」
この行では、デーモンが Sakka の「書いている」印（sakka-writing-mark で Sakka が置く）を見て、生きているあいだは次の修正ループを始めずに待ち、待っていることをデーモンの状況の表示で読めるようにする。手で打つ修正ループは断らず、注意だけを出す。

## 要件
- r1: 有効なリポジトリに `.kantoku/sakka-writing.json`（`pid`・`command`・`started_at`。形は Sakka が決める。sakka-writing-mark の r1）があり、その `pid` のプロセスが動いているあいだ、デーモンはそのリポジトリで修正ループを始めずに待つ（待ちの理由 `sakka_writing`）。次に見るとき（`poll`）にまた見て、印が無くなるか古くなれば、人が何もしなくても続ける
- r2: 印が無い、読めない、`pid` のプロセスが動いていない（古い印）ときは、今までどおり回す。デーモンは Sakka の印を消さず、書き換えない
- r3: `kantoku daemon status` の文に、そのリポジトリについて「Sakka が台本を書き終えるのを待っている」が出る。`--json` では、そのリポジトリの `state` が `waiting`、`reason` が `sakka_writing`
- r4: この待ちでは、知らせ（`.kantoku/notifications.jsonl`）を書かず、その日に始めた本数にも、入れられずに終わった回にも数えない
- r5: 手で打つ `kantoku fix` は、生きている印があっても断らずに回す。始める前に、Sakka が台本を書いている最中であることと、印の `command`・`started_at` を含む注意を、標準エラーに 1 行出す
- r6: Kantoku の README（英語と日本語）に、デーモンが `.kantoku/sakka-writing.json` を見て Sakka が書き終えるまで修正ループを始めないことが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: Sakka が書いているあいだは待つ
- [auto] s1-c1: リポジトリのルートで、次の準備（以下「準備 B」）をする。`ROOT=$(pwd); T=$(mktemp -d); export KANTOKU_STATE_DIR="$T/s" KANTOKU_DB_PATH="$T/k.db" KANTOKU_STRONG_MODEL=none PATH="$ROOT/Daihon/examples/sample-project:$ROOT/.tools/bin:$PATH"`。`cp -R Daihon/examples/v2 "$T/w"` のあと、`$T/w/daihon/state/fix-queue.json` を `{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-09T00:00:00+09:00"}]}` にして、`cd "$T/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base`。偽の開発役 `$T/noop.sh`（`$T/calls` に 1 行足し、何も変えずに `KANTOKU_SUMMARY: 何も変えていない` を出す）を作る。上限の設定 `$T/s/auto-fix.json` を `{"runs_per_day":5,"run_time":"40s","poll":"1s"}` にする。スクリプトの終わりには必ず `kantoku daemon stop` を打つ。準備 B のあと、`sleep 60 & P=$!` で動いているプロセスを 1 つ作り、`mkdir -p .kantoku` のあと `.kantoku/sakka-writing.json` を `{"pid":<$P>,"command":"brief","started_at":"2026-12-09T10:00:00+09:00"}` にする。`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start` を実行し、`.auto_fix.repos[0].state` が `waiting` になるまで（最大 15 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st1.json"` と `kantoku daemon status > "$T/st1.txt"` を実行する。続けて `kill $P; wait $P 2>/dev/null` で止め、`$T/calls` ができるまで（最大 20 秒）待って、デーモンを止める → `st1.json` の `.auto_fix.repos[0].reason` が `sakka_writing` で、`.auto_fix.runs_today` が `0`。`st1.txt` に `Sakka が台本を書き終えるのを待っている` がある。止める前に `$T/calls` は無く、止めたあと `$T/calls` ができる。`.kantoku/notifications.jsonl` に `sakka_writing` を含む行が無い（ファイルが無くてもよい）。最後まで `.kantoku/sakka-writing.json` があり、中身は書いたときのまま
  - covers: r1, r2, r3, r4
  - title: Sakka が書いているあいだはループを始めず、書き終えたら続ける
- [auto] s1-c2: リポジトリのルートで s1-c1 の準備 B をし、`sh -c 'exit 0' & Q=$!; wait $Q` で終わらせたプロセスの番号 `$Q` を `pid` に入れて、`.kantoku/sakka-writing.json` を `{"pid":<$Q>,"command":"brief","started_at":"2026-12-09T10:00:00+09:00"}` にする。s1-c1 と同じく有効にしてデーモンを起こし、`$T/calls` ができるまで（最大 20 秒）待って、デーモンを止める → `$T/calls` ができる。`.kantoku/sakka-writing.json` があり、中身は書いたときのまま
  - covers: r2
  - title: 古い印（プロセスが終わっている）では待たない

### Step 2: 手で打つ修正ループは注意だけ
- [auto] s2-c1: リポジトリのルートで s1-c1 の準備 B と、`sleep 60 & P=$!` の動いているプロセスと、s1-c1 と同じ `.kantoku/sakka-writing.json` を作る。デーモンは起こさずに、そのフォルダで `kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $T/noop.sh" > "$T/out.txt" 2> "$T/err.txt"; echo "exit=$?"` を実行し、最後に `kill $P` で止める → `exit=` のあとが 75 でない。`$T/calls` がある（開発役が呼ばれた）。`$T/err.txt` に、`Sakka` と `書いている` と `brief` と `10:00` をどれも含む行がちょうど 1 つある
  - covers: r5
  - title: 手で打つ修正ループは断らず、Sakka が書いている注意を 1 行出す

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `sakka-writing.json` を含み、`daemon` か `デーモン` を含む段落（空行で区切られたまとまり）がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r6
  - title: README に、デーモンが Sakka の書き終わりを待つことが書いてある

## メモ
- 2026-12-09: Issue #81 から作った行（とりまとめ役の依頼。オーナーの言葉は概要に写した）。直すのは Kantoku だけ。分け方と作る順は sakka-writing-mark のメモ。印の場所と形は sakka-writing-mark で Sakka が決め、Kantoku は読むだけ（`daihon-core` には入れない）。
- 印は、作る順で先の sakka-writing-mark が置くが、この行のチェックは手で置いた印で確かめるので、Sakka の直しを待たずに通せる。after に sakka-writing-mark を付けたのは、作る順を一覧で縛るため。
- 待ちの理由の名前 `sakka_writing` と、表示の文「Sakka が台本を書き終えるのを待っている」は Sakka の案。
- 知らせを書かないのは Sakka の判断（仮決め）。秘書に頼む使い方では毎日のように起き、待てば自分で解けるので、知らせにすると読まずに流す知らせが増える。様子は `kantoku daemon status` と、status-sakka-writing の `gekidan status` で読める。聞きたかったことにも出した。
- 手で打つ `kantoku fix` を断らないのは Sakka の判断（仮決め）。sakka-busy-refuse は、とりまとめ役が手で打つ修正ループのあいだは Sakka を断らないと決めた（修正ループの最中に台本を書く対話を並べて進めているため）。逆の向きもそろえ、断らずに注意を 1 行出すだけにした。聞きたかったことにも出した。
- 作る側への決まり（チェックにはしない。外から順を作れないため）: Sakka の印は、待ちの理由のうち `dirty` より先に見る（Sakka が台本を書き換えた途中では両方が当たるので、本当の理由を出すため）。修正ループを始める直前、自分の印（`.kantoku/auto-fix-running.json`）を置いたあとに Sakka の印をもう一度見て、生きていれば自分の印を消して待ちに戻る（Sakka の側も置いてから相手を見る。sakka-writing-mark のメモ）。
- 直す前の Kantoku は Sakka の印を見ないので、s1-c1 は止める前に `$T/calls` ができて落ち、s2-c1 は注意の行が無くて落ち、s3-c1 は当たる段落が無くて落ちる。s1-c2 は直す前でも通る見込み（壊さないことを見る）。
- 偽の開発役で確かめ、本物のモデルは呼ばない。`sleep 60` のプロセスとデーモンはスクリプトの終わりまでに止める。チェックの文の道具は POSIX のものだけで、OS で分けるところは無い。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中でファイルを読むだけ）。after: daemon-auto-fix（待ちの理由と状況の表示の上に足す）、sakka-writing-mark。

## 変更の要約
- 2026-12-09: Sakka が書いているあいだデーモンが待つ確かめを書いた
