---
id: sakka-writing-mark
---

## 概要
Issue #81。入口の「頼む」で Sakka が台本を書いている最中に、デーモンが同じ作業中のフォルダで次の修正ループを始めてしまう。いまの守りは片方向で、Sakka はデーモンが回しているあいだは書き始めずに断る（sakka-busy-refuse）が、デーモンは Sakka が書いているかを知る手だてを持たない。
オーナーの言葉（2026-12-09）「#81（Sakka が書いている最中に、デーモンが次の 1 本を始める）は、秘書に開発を頼む使い方で日常的に起きるので、早めに直してください。順は、readme-ci-badge と ci-result-record の前にしてください。」
この行では、Sakka が台本を書いているあいだ、プロジェクトに「書いている」印を置き、書き終えたら消すようにする。デーモンがこの印を見て待つのは daemon-wait-sakka、様子を見るに出すのは status-sakka-writing。印の場所と形はこの行（Sakka）で決め、ほかの 2 本はそれを読むだけにする。

## 要件
- r1: 台本を書くコマンド（`sakka write`・`sakka add`・`sakka consult`・`sakka brief`・`sakka answer`）は、エージェントを起動する前に、リポジトリの `.kantoku/sakka-writing.json` に印を置く。中身は `pid`（その `sakka` 自身のプロセス番号）・`command`（`write`・`add`・`consult`・`brief`・`answer` のどれか）・`started_at`（始めた時刻。RFC 3339）の JSON のオブジェクト。`.kantoku/` が無ければ作る。印は一時ファイルに書いてから名前を変えて置き、読む側が書きかけを読まないようにする。エージェントが動いているあいだ、印はある
- r2: 終わるとき（書き終えて自動の commit を済ませたあと、エージェントが失敗したとき、形式チェックなどで止まったとき）は、終了コードによらず印を消す。消すのは、印の `pid` が自分のプロセス番号のときだけ（ほかの `sakka` が置き直した印は消さない）
- r3: デーモンが回していて断るとき（sakka-busy-refuse）は、印を置かない
- r4: Sakka の自動の commit に、印のファイルは入らない
- r5: Sakka の README（英語と日本語）に、台本を書くコマンドが書いているあいだ `.kantoku/sakka-writing.json`（`pid`・`command`・`started_at`）を置き、終わったら消すこと、デーモンがこれを見て待つことが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 書いているあいだだけ印がある
- [auto] s1-c1: リポジトリのルートで、次の準備（以下「準備 C」）をする。`ROOT=$(pwd); W=$(mktemp -d); cp -R "$ROOT/Daihon/examples/v2" "$W/app" && cd "$W/app" && git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base`。依頼のファイル `$W/brief.md`（`## やってほしいこと` の見出しと、その下に 1 行）を作る。代役のエージェント `$W/agent.sh` を作る: `.kantoku/sakka-writing.json` があれば `$W/seen.json` に写し、その中の `"pid"` のあとの数（`grep -o '"pid" *: *[0-9]*' .kantoku/sakka-writing.json | grep -o '[0-9]*$'`）に `kill -0` が通れば `$W/alive` を作る。続けて一覧 `daihon/scenarios.md` の `### セッション` の行の直後に ``- `session-rename` [P3] @solo-dev: セッションの名前を後から変える`` の 1 行を足す。準備 C のあと、目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" PATH="$ROOT/.tools/bin:$PATH" sakka brief "$W/brief.md" --json --root . > "$W/out.json"; echo "exit=$?"` を実行する → `exit=0`。`$W/seen.json` は JSON として読め、`.command` が `brief`、`.pid` が 0 より大きい整数、`.started_at` が空でない。`$W/alive` がある。終わったあと `.kantoku/sakka-writing.json` は無い。`out.json` の `.changes` に `+ session-rename` で始まる要素がある。`git show --name-only --format= HEAD` の出力に `.kantoku/` で始まる行が無い
  - covers: r1, r2, r4
  - title: 頼まれて書いているあいだ印があり、書き終えると消える
- [auto] s1-c2: リポジトリのルートで準備 C をするが、代役のエージェント `$W/agent.sh` は、印を `$W/seen.json` に写したあと台本を変えずに `exit 3` で終わるものにする。目印の無いシェルで `SAKKA_AGENT_CMD="sh $W/agent.sh" PATH="$ROOT/.tools/bin:$PATH" sakka write --root . > "$W/write.txt" 2>&1; echo "exit=$?"` を実行する → `exit=` のあとの数によらず、`$W/seen.json` は JSON として読め、`.command` が `write`。終わったあと `.kantoku/sakka-writing.json` は無い
  - covers: r1, r2
  - title: エージェントが失敗して終わっても、印は残らない
- [auto] s1-c3: リポジトリのルートで準備 C をし、`sleep 60 & P=$!` で動いているプロセスを 1 つ作って、その番号を `$W/p` に書く。代役のエージェント `$W/agent.sh` は、`.kantoku/sakka-writing.json` を `{"pid":<$W/p の番号>,"command":"brief","started_at":"2026-12-09T10:00:00+09:00"}` に書き直してから、s1-c1 と同じく 1 行を足すものにする。s1-c1 と同じ `sakka brief … --json` を実行し、最後に `kill $P` で止める → `exit=0`。終わったあと `.kantoku/sakka-writing.json` があり、JSON として読めて `.pid` が `$P`、`.started_at` が `2026-12-09T10:00:00+09:00`
  - covers: r2
  - title: ほかの Sakka が置き直した印は消さない

### Step 2: 断るときは印を置かない
- [auto] s2-c1: リポジトリのルートで準備 C をし、`sleep 60 & P=$!` で動いているプロセスを 1 つ作って、`.kantoku/auto-fix-running.json` を `{"pid":<$P>,"scenario":"session-handoff","started_at":"2026-12-09T10:00:00+09:00","ends_by":"2026-12-09T10:40:00+09:00"}` にする。s1-c1 と同じ `sakka brief … --json` を実行し、最後に `kill $P` で止める → `exit=75`。`.kantoku/sakka-writing.json` は無い。`$W/seen.json` は無い
  - covers: r3
  - title: デーモンが回していて断るときは、書いている印を置かない

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Sakka/README.md` と `Sakka/README.ja.md` を読む → どちらにも `sakka-writing.json` と `pid` と `started_at` をどれも含む段落（空行で区切られたまとまり）がある。`Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r5
  - title: README に、書いているあいだ印を置くことが書いてある

## メモ
- 2026-12-09: Issue #81 から作った行（とりまとめ役の依頼。オーナーの言葉は概要に写した）。直すのは Sakka だけ。3 本に分けたのは Sakka の判断で、直すリポジトリごとに 1 本ずつ修正ループを回すため（sakka-busy-refuse と daemon-auto-fix を分けたのと同じ理由）。作る順は sakka-writing-mark → daemon-wait-sakka → status-sakka-writing。
- 印の場所を `.kantoku/sakka-writing.json` にしたのは Sakka の判断（仮決め）。理由: (1) デーモンの「commit していない変更」の見分けは `.kantoku/` の中を除くので、印そのものがデーモンを `dirty` で待たせない。(2) Sakka・Kantoku・入口がもう `.kantoku/auto-fix-running.json` を読み書きしていて、同じ場所に対になる印を置くと探しやすい。(3) `.daihon.toml` の `state_dir` で場所が変わらないので、読む側が設定を読まなくてよい。案は聞きたかったことにも出した（`.daihon/` に置く案もある）。
- 印の形を決めるのは書く側の Sakka で、Kantoku と入口は読むだけ（デーモンの印を Kantoku が決めて Sakka が読むのと対になる形）。台本の形式ではなく道具どうしの約束なので、`daihon-core` には入れない（sakka-busy-refuse と同じ判断）。
- `pid` は代役や本物のエージェントではなく `sakka` 自身のプロセス番号。`sakka` が異常終了して印が残っても、そのプロセスはもういないので、読む側は古い印として無視する（sakka-busy-refuse の古い印と同じ見分け方）。
- 印を消すのは自動の commit のあと（書き終えてから commit するまでのあいだも、作業中のフォルダは書きかけのため）。
- 作る側への決まり（チェックにはしない。外から順を作れないため）: 自分の印を置いたあとに、デーモンの印（`.kantoku/auto-fix-running.json`）をもう一度見て、生きていれば自分の印を消して sakka-busy-refuse と同じく 75 で断る。デーモンの側も、自分の印を置いたあとに Sakka の印を見直す（daemon-wait-sakka のメモ）。両方が「置いてから相手を見る」ので、行き違いで両方が始まることが無い。
- 同じプロジェクトで Sakka が 2 つ同時に書こうとしたとき、いまは断る仕組みが無い（Sakka のコードに錠が無いことを確かめた。実際にどうなるかは試していない）。この行では、あとから始めた方が印を置き直し、先に終わった方が人の印を消さない（r2）ところまでにした。2 つ目を断るかは聞きたかったこと。断ると入口の預かり（gekidan-ask-hold）がデーモンの印しか待たないので、入口の直しも要る見込み。
- 直す前の Sakka は印を置かないので、s1-c1・s1-c2 は `$W/seen.json` が無くて落ち、s3-c1 は当たる段落が無くて落ちる。s1-c3・s2-c1 は直す前でも通る見込み（壊さないことを見る）。
- 代役のエージェントで確かめ、本物のモデルは呼ばない。`sleep 60` のプロセスはスクリプトの終わりまでに止める。チェックの文の道具は POSIX のもの（`grep`・`kill -0`・`mktemp -d`）だけで、OS で分けるところは無い。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中でファイルを読み書きするだけ）。after: sakka-busy-refuse（断るときの形の上に足すため）。

## 変更の要約
- 2026-12-09: Sakka が書いているあいだ印を置き、終われば消す確かめを書いた
