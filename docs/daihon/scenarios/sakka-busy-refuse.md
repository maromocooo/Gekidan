---
id: sakka-busy-refuse
---

## 概要
デーモンが修正ループを回しているあいだに台本が書き換わると、開発役が読んでいるチェックと、締めに見張り直すチェックが食い違う。
オーナーの答え（Q16）で、デーモンが回しているあいだに Sakka を直接打ったら、書き始めずに断り、終わる見込みを出す。Sakka は Kantoku を呼ばずに、デーモンがリポジトリに置く「回している」の印を読んで分かるようにする。
とりまとめ役が手で打つ修正ループのあいだは、今までどおり断らない（台本を書く対話を並べて進めているため）。入口の「頼む」は断らずに預かる形で、あとの gekidan-ask で作る（この行の断りの終了コードを見て預かる）。

## 要件
- r1: リポジトリに `.kantoku/auto-fix-running.json`（daemon-auto-fix の r13。`pid`・`scenario`・`started_at`・`ends_by`）があり、その `pid` のプロセスが動いているとき、台本を書くコマンド（`sakka write`・`sakka add`・`sakka consult`・`sakka brief`・`sakka answer`）は、エージェントを起動せず、台本も問答の記録も変えずに、回しているシナリオと終わる見込み（`ends_by`）を含む理由を出して、終了コード 75 で終わる
- r2: `--json` を付けた `sakka brief`・`sakka answer` では、r1 のとき標準出力が 1 つの JSON のオブジェクトだけで、`ok` が `false`、`busy` に `scenario` と `ends_by` がある
- r3: 印のファイルが無いとき、読めないとき、`pid` のプロセスが動いていないとき（古い印）は、今までどおり動く
- r4: 読むだけのコマンド（`sakka summary`・`sakka sessions`・`sakka validate`・`sakka prompt`）は、印があっても今までどおり動く
- r5: Sakka は、デーモンが回しているかを知るのに `kantoku` を呼ばない（印のファイルを読むだけ）
- r6: Sakka の README（英語と日本語）に、デーモンが修正ループを回しているあいだは台本を書くコマンドが終了コード 75 で断ることと、印のファイルの場所が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 回しているあいだは断る
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); W=$(mktemp -d); cp -R "$ROOT/Daihon/examples/v2" "$W/app" && cd "$W/app" && git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base` のあと、`sleep 60 & P=$!` で動いているプロセスを 1 つ作り、`.kantoku/auto-fix-running.json` を `{"pid":<$P>,"scenario":"session-handoff","started_at":"2026-12-06T23:00:00+09:00","ends_by":"2026-12-06T23:59:00+09:00"}` にする。依頼のファイル `$W/brief.md`（`## やってほしいこと` の見出しと 1 行）と、呼ばれたら `$W/called` を作る代役のエージェント `$W/agent.sh` を作る。偽の `kantoku`（呼ばれたら `$W/kantoku-called` を作る）を `$W/bin` に置き、目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" PATH="$W/bin:$ROOT/.tools/bin:$PATH" sakka brief "$W/brief.md" --json --root . > "$W/out.json"; echo "exit=$?"` と `SAKKA_AGENT_CMD="sh $W/agent.sh" PATH="$W/bin:$ROOT/.tools/bin:$PATH" sakka write --root . > "$W/write.txt" 2>&1; echo "exit=$?"` を実行し、最後に `kill $P` で止める → 2 回とも `exit=75`。`out.json` は JSON として読め、`.ok` が `false`、`.busy.scenario` が `session-handoff`、`.busy.ends_by` に `23:59` がある。`write.txt` に `session-handoff` と `23:59` がある。`$W/called` と `$W/kantoku-called` は無い。`git status --porcelain` の出力に `.kantoku/` で始まらない行が無く、`git rev-list --count HEAD` は `1`
  - covers: r1, r2, r5
  - title: デーモンが回しているあいだは、台本を書き始めずに終わる見込みを出して断る
- [auto] s1-c2: リポジトリのルートで s1-c1 と同じ準備をし、印のファイルはそのままで、目印の無いシェルで `sakka summary --root .`・`sakka sessions --json --root .`・`sakka validate --root .` をそれぞれ `echo "exit=$?"` つきで実行し、最後に `kill $P` で止める → 3 回とも `exit=0`
  - covers: r4
  - title: 読むだけのコマンドは、回しているあいだも使える

### Step 2: 古い印では断らない
- [auto] s2-c1: リポジトリのルートで s1-c1 と同じ準備をするが、印の `pid` には `sh -c 'exit 0' & Q=$!; wait $Q` で終わらせたプロセスの番号 `$Q` を入れる。代役のエージェント `$W/agent.sh` は `$W/called` を作り、一覧 `daihon/scenarios.md` の `### セッション` の行の直後に ``- `session-rename` [P3] @solo-dev: セッションの名前を後から変える`` の 1 行を足すものにして、s1-c1 と同じ `sakka brief … --json` を実行する → `exit=0`。`$W/called` がある。`out.json` の `.ok` が `true` で、`.changes` に `+ session-rename` で始まる要素がある
  - covers: r3
  - title: 印が古い（プロセスが終わっている）ときは、今までどおり書ける

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Sakka/README.md` と `Sakka/README.ja.md` を読む → どちらにも `auto-fix-running.json` と `75` をどちらも含む段落（空行で区切られたまとまり）がある。`Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r6
  - title: README に、デーモンが回しているあいだは断ることが書いてある

## メモ
- 2026-12-06（夕）: daemon-auto-fix から分けた行（Sakka の判断。Sakka のリポジトリの直しのため）。オーナーの答え Q16「はい（デーモンが回しているあいだ、Sakka を直接打ったら断って終わる見込みを出す）。ただし、入口の「頼む」は断らずに預かり、空いたときに Sakka が書く。」sakka-in-agent の要件の案から外した「デーモンが修正ループを回しているリポジトリでは断る」を、ここで入れた。
- デーモンが回しているかを知る口は、Kantoku がリポジトリの `.kantoku/` に置く印のファイル（daemon-auto-fix の r13）にした（とりまとめ役の代理の答えの「Sakka は `kantoku` を呼ばなくても分かる形が望ましい」のとおり）。台本の形式ではなく道具どうしの約束なので、`daihon-core` には入れない。
- 断るのはデーモンが回しているときだけ（Sakka の判断）。とりまとめ役が手で打つ `kantoku fix` は印を置かない（daemon-auto-fix の r13 は、デーモンが回しているあいだの印）。今、修正ループの最中に Sakka で台本を書く進め方をしているため、手で打つ修正ループまで断ると止まる。
- 終了コード 75（`EX_TEMPFAIL`。あとでやり直せばよい、の意味）は Sakka の案。入口の「頼む」（gekidan-ask）は、この終了コードを見て預かる見込み。
- 印の古さは `pid` のプロセスが動いているかだけで見る（Sakka の判断）。`ends_by` を過ぎても動いていれば断る（デーモンは `run_time` を超えたら止めるので、長くは残らない）。
- 直す前の Sakka では、印を読まないので s1-c1 は代役が呼ばれて落ちる。s1-c2・s2-c1 は直す前でも通る見込み（壊さないことを見る）。s3-c1 は当たる段落が無いので落ちる。
- 代役のエージェントと偽の `kantoku` で確かめ、本物のモデルは呼ばない。`sleep 60` のプロセスはスクリプトの終わりまでに止める。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中でファイルを読むだけ）。after: daemon-auto-fix（印のファイルを置く側）。

## 変更の要約
- 2026-12-06: デーモンが回しているあいだは Sakka が台本を書かずに断る確かめを書いた
