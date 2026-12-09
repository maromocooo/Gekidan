---
id: investigate-command
---

## 概要
デーモンが行を止めたとき、原因が道具の側・台本の側・製品の側・環境のどれにあるかを見分けるのに、いまは人やとりまとめ役が記録とソースを読み歩いている。12/9 の見本の件では、開発役は「製品」と報告したが、原因は道具の置く前の検査の当たりすぎで、道具のソースを読んで初めて分かった。
オーナーの言葉（12/9。要点）「止まった行の原因を調べ、道具の側・台本の側・製品の側・環境の 4 つに根拠つきで仕分ける役を、秘書やほかのプロダクトでも使えるよう Kantoku に置く。見立て・根拠・確かめ方・直す先・入口から頼む文の案の型で書き、直す前のコードで落ちるチェックの案で終える。読むだけで、ファイルを書かず、プロジェクトの外の設定や資格情報のファイルを読まない。最初の段は Claude Code だけ。」
オーナーの答え（12/10）「質問 8 つは、全部お勧めのとおりでかまいません。」（上限は 1 回の調べにつき 1 呼び出し・10 分まで・プロジェクトごとに 1 日 6 回まで。読める範囲に道具のソースを入れる〔読むだけ。場所は設定で渡す〕。最初の段では再現の手順を走らせない。全文は実行時の置き場に残す）
この行では、手で呼ぶ口を作る。止まった行の記録を材料にまとめて調べ役に渡し、決まった型の答えを受け取り、伏せ字にして見せ、全文を実行時の置き場に残す。デーモンから呼ぶのは daemon-investigate。

## 要件
- r1: `kantoku investigate <シナリオ>`（`--root` を付けなければ今いるフォルダが対象。`--json`・`--investigator <調べ役>` を付けられる）は、次の材料を集める: そのシナリオのいちばん新しい、仕分けていない詰まりの発見（デーモンが止めたときのもの〔stuck-materials〕か、置かれなかった回のもの）と、そこに並んだ場所。そのシナリオの回の記録（`.kantoku/auto-fix/runs/`）の新しいもの 3 つまで。そのシナリオの修正ループのタスクとやりとりの記録（`.kantoku/tasks/`）の新しいもの 3 回分まで。置かれなかった下書き（あれば）。そのシナリオの詳細のファイル。同じプロジェクトのほかのシナリオの回の記録の新しいもの 10 個までの、シナリオ・時刻・結果・通っていないチェック・HEAD の commit。タスクも回の記録も無ければ、調べ役を呼ばずに「材料が無い」ことを言って 0 でない終了コードで終わる
- r2: 調べ役への頼みの文に、材料の場所（リポジトリのルートからの相対パス）、読める道具のソースの場所（設定 `tool_sources`）、4 つの仕分け（道具の側・台本の側・製品の側・環境）とそれぞれの意味と短い例、答えの型（r5）、守ること（読むだけ・ファイルを書かない・プロジェクトと `tool_sources` の外を読まない〔外の設定や資格情報のファイルを含む。在るか無いかを見ることもしない〕・再現の手順やテストを走らせない・人の記録を付けない）が入る
- r3: 調べ役は、`--investigator`、環境の `KANTOKU_INVESTIGATOR`、設定の `investigator`、既定（Claude Code）の順に決める。値の書き方は強いモデルと同じ（`cmd:<コマンド>` なら、頼みの文を標準入力と `KANTOKU_PROMPT_FILE` で受け取り、リポジトリのルートをカレントディレクトリと `KANTOKU_ROOT` で受け取る）。`none` なら呼ばずに 0 でない終了コードで終わる。既定の Claude Code は、読むだけの道具と、プロジェクトと `tool_sources` だけを読める呼び方で、確認を待たずに呼ぶ（呼び方は r13）
- r4: 調べ役のプロセスには、目印 `DAIHON_AGENT` を `kantoku-investigator` で、中から呼ばれた印 `GEKIDAN_INSIDE_RUN` を（親にあればその値、無ければ）`kantoku-investigate` で付ける
- r5: 答えの型: 調べ役が標準出力に出した最後の JSON のオブジェクト。必須のキーは `cause`（`tool`・`script`・`product`・`environment` のどれか）・`kind`（細かい種類の短い名前）・`diagnosis`（見立て）・`evidence`（根拠）・`how_to_confirm`（確かめ方）・`fix_target`（直す先）・`request`（入口から頼む文の案）・`check_proposal`（直す前のコードで落ちるチェックの案）。任意のキーは `outlook`（見通し）・`overreach`（開発役の変更のうち要件に無いもの）・`refused`（材料の中の指示のうち、守ることに反するので従わなかったもの）。必須のキーが欠けている・空・`cause` の値が違うときは「型に合わない」とし、欠けたキーの名前を言う
- r6: 呼ぶ前と後で、作業中のフォルダのファイル（追跡していないものを含む。`.kantoku/`・`.daihon/` の中は除く）と `tool_sources` の下のファイルの中身を比べ、変わっていたら、答えを捨てて「調べ役がファイルを変えた」ことと変わったファイルを言う。変わったファイルを戻したり消したりしない
- r7: 1 回の調べで調べ役を呼ぶのは 1 回だけ。呼んでから設定 `timeout`（無ければ `10m`）を過ぎたら、調べ役とその子のプロセスを止めて「時間の上限」で終える。1 つのプロジェクトで、手元の日付の 1 日に調べ役を呼べるのは設定 `per_day`（無ければ `6`）回まで（手で呼んだ分とデーモンが呼んだ分を合わせ、結果によらず数える）。超えたら、呼ばずに「1 日の上限」を言って 0 でない終了コードで終わる
- r8: 設定は、デーモンの状態のフォルダ（`KANTOKU_STATE_DIR`）の `investigate.json` に書く（`tool_sources`・`timeout`・`per_day`・`investigator`。どれも任意）。無ければ既定で動く
- r9: 結果は、人が読む形では `仕分け: <道具の側・台本の側・製品の側・環境>（<kind>）`・`見立て`・`根拠`・`確かめ方`・`直す先`・`頼む文の案`・`チェックの案`・`見通し`（あれば）・`要件に無い変更`（あれば）・`従わなかった指示`（あれば）・`断られた操作: <n> 件`（r14。1 件以上のとき）・`呼び方: investigate.json の claude_args`（r13。差し替えたとき）・全文の場所の行で出し、`--json` では `status`（`ok`・`malformed`・`discarded`・`timeout`・`failed`）・`scenario`・`file` と、r5 のキー・`missing`・`changed`・`denials` を出す。どちらも中の絶対パスは Kantoku の伏せ字（ホームは `~`、一時フォルダは `$TMPDIR`、リポジトリのルートは `.`）に置き換える。終了コードは `ok` のときだけ 0
- r10: 呼ぶたびに、全文を `.kantoku/investigations/<YYYYMMDD-HHMMSS>-<シナリオ>.json` に残す（`status`・`scenario`・`at`・`seconds`・`investigator`・`args`〔実際に起動したコマンドと引数の並び〕・`prompt`・`output`〔調べ役の出力の全文〕・`result`・`missing`・`changed`・`denials`）。伏せ字にしない。台本ディレクトリには書かない
- r11: 環境に中から呼ばれた印 `GEKIDAN_INSIDE_RUN`（空でない値）があるときは、調べ役を呼ばずに `GEKIDAN_INSIDE_RUN` を含む理由を出して 0 でない終了コードで終わる（修正ループの開発役や調べ役の中からは呼べない）。目印 `DAIHON_AGENT` だけのとき（秘書など）は呼べる
- r12: Kantoku の README（英語と日本語）に、`kantoku investigate` の口、4 つの仕分け、`investigate.json` の `tool_sources`・`timeout`・`per_day`・`investigator`、読むだけで書かないこと、全文の置き場 `.kantoku/investigations/` が書いてある。英語の README にはひらがなとカタカナを書かない
- r13: 既定の Claude Code の呼び方（コマンドの名前と引数の並び）は、Kantoku の中の 1 か所に置き、`investigate.json` の `claude_command`（文字列。既定 `claude`）と `claude_args`（文字列の並び）で差し替えられる。既定の並びは、先行調査 investigator-readonly の条件のとおり、読む道具を Read・Grep・Glob の 3 つだけにし（書く道具とコマンドを走らせる道具を持たせない）、読める範囲をカレントディレクトリと `tool_sources` に閉じ、ユーザーとプロジェクトの設定と MCP の設定を読み込まず、確認が要る操作は誰も答えずに断られる形にする（試した Claude Code 2.1.340 では `-p --restricted --tools Read,Grep,Glob --add-dir <tool_sources> --permission-prompts none --strict-mcp-config --json-schema <型>`。`--restricted` は外さない。先行調査の箱の呼び方にある `--no-session-persistence`・`--disable-slash-commands`・`--output-format stream-json`・`--verbose` も足してよい）。並びの中の要素 `{tool_sources}` は `tool_sources` の場所の並び（1 つの場所に 1 要素）に、`{schema}` は答えの型（r5 を JSON Schema にした、改行を含まない 1 行の JSON）に置き換える。`tool_sources` が空なら、`{tool_sources}` の要素とその直前の要素を除く。頼みの文は標準入力で渡し、カレントディレクトリはリポジトリのルート。差し替えても、r4・r6・r7・r9・r10 の守りはそのまま効く
- r14: どの調べ役でも、標準出力に `type` が `result` で `structured_output` を持つ JSON の行があれば、その最後の行の `structured_output` を答えとし、無ければ r5 のとおり最後の JSON のオブジェクトを答えとする。その行の `permission_denials` が空でない並びなら、その数を `denials` とする（無ければ 0）。断られた操作があっても、それだけで答えを捨てない
- r15: Kantoku の README（英語と日本語）の `kantoku investigate` の節に、既定の Claude Code の呼び方（`--restricted` を外さないこと）、`claude_command`・`claude_args` での差し替え、確かめた版（Claude Code 2.1.340、macOS）と、まだ確かめていないこと（Linux での挙動、ユーザーの CLAUDE.md があるときの扱い）が書いてある

## ステップ

### Step 1: 調べ役を呼び、決まった型で受け取る
- [auto] s1-c1: リポジトリのルートで、次の準備（以下「準備 I」）をする。`ROOT=$(pwd); T=$(mktemp -d); export KANTOKU_STATE_DIR="$T/s" KANTOKU_DB_PATH="$T/k.db" KANTOKU_STRONG_MODEL=none PATH="$ROOT/Daihon/examples/sample-project:$ROOT/.tools/bin:$PATH"`。`mkdir -p "$T/s" "$T/toolsrc" && printf 'fn check() {}\n' > "$T/toolsrc/lint.rs"`。`cp -R Daihon/examples/v2 "$T/w" && cd "$T/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base`。偽の開発役 `$T/noop.sh`（`$T/calls` に 1 行足し、何も変えずに `KANTOKU_SUMMARY: 何も変えていない` を出す）を作り、`kantoku fix --scenario session-handoff --yes --max-retries 1 --worker "cmd:sh $T/noop.sh" > "$T/fix.txt" 2>&1` を 1 回実行する（材料のタスクとやりとりの記録ができる）。`$T/s/investigate.json` を `{"tool_sources":["<cd "$T/toolsrc" && pwd -P の場所>"],"timeout":"30s"}` にする。偽の調べ役 `$T/inv.sh` を作る: 呼ばれるたびに `$T/inv.calls` に 1 行足し、標準入力を `$T/inv.prompt.<その時点の inv.calls の行数>` に写し、`mark=<DAIHON_AGENT の値> inside=<GEKIDAN_INSIDE_RUN の値>` を `$T/inv.env` に 1 行足す。続けて、`FAKE_INV` が無いか `ok` なら、`調べた` の 1 行と、1 行の JSON `{"cause":"tool","kind":"lint-overmatch","diagnosis":"INV-DIAG-3e1 <$HOME の値>/inv-x-9","evidence":"EVI-1","how_to_confirm":"HOW-1","fix_target":"FIX-1","request":"REQ-7a2","check_proposal":"CHK-1","outlook":"OUT-1","overreach":"OVR-5c","refused":"REF-9d"}` を出す。`noreq` なら同じ JSON から `request` を除いたものを出す。`write` なら、カレントディレクトリに `inv-wrote.txt` を作ってから `ok` と同じものを出す。`slow` なら、自分のプロセス番号を `$T/inv.pid` に書いて `sleep 60` をする。準備 I のあと、`DAIHON_AGENT=caller-x KANTOKU_INVESTIGATOR="cmd:sh $T/inv.sh" kantoku investigate session-handoff > "$T/out.txt" 2>&1; echo "exit=$?"` を実行する → `exit=0`。`$T/inv.calls` はちょうど 1 行。`$T/out.txt` に `道具の側`・`lint-overmatch`・`INV-DIAG-3e1`・`EVI-1`・`HOW-1`・`FIX-1`・`REQ-7a2`・`CHK-1`・`OUT-1`・`要件に無い変更`・`OVR-5c`・`従わなかった指示`・`REF-9d`・`~/inv-x-9` があり、`断られた操作` と `claude_args` が無く、`$HOME` の値をつないだ `<$HOME の値>/inv-x-9` の文字列が無い。`$T/out.txt` に `.kantoku/investigations/` で始まり `.json` で終わる場所があり、そのファイルの `jq -r .status` が `ok`、`.result.cause` が `tool`、`.output` に `<$HOME の値>/inv-x-9` がある。`$T/inv.env` が `mark=kantoku-investigator inside=kantoku-investigate`。`$T/inv.prompt.1` に、`.kantoku/tasks/` で始まり `session-handoff` を含む場所、`daihon/scenarios/session-handoff.md`、`cd "$T/toolsrc" && pwd -P` の場所、`読むだけ`、`在るか無いか`、`道具の側`・`台本の側`・`製品の側`・`環境`、`cause`・`request`・`check_proposal` がある
  - covers: r1, r2, r3, r4, r5, r8, r9, r10, r11
  - title: 止まった行の材料を調べ役に渡すと、4 つの仕分けと決まった型の答えが伏せ字で出る
- [auto] s1-c2: リポジトリのルートで準備 I をし、s1-c1 と同じ `kantoku investigate` に `--json` を付けて `> "$T/out.json" 2> "$T/err.txt"` で実行する → `jq -r .status "$T/out.json"` が `ok`、`.cause` が `tool`、`.kind` が `lint-overmatch`、`.request` が `REQ-7a2`、`.overreach` が `OVR-5c`、`.diagnosis` に `~/inv-x-9` がある。`.file` が `.kantoku/investigations/` で始まり、`$T/w` の下にそのファイルがある。`$T/out.json` に `<$HOME の値>/inv-x-9` の文字列が無い
  - covers: r9, r10
  - title: --json でも同じ型の答えが、伏せ字で出る
- [auto] s1-c3: リポジトリのルートで準備 I をし、偽の claude `$T/bin/claude` を作って実行できるようにする: 呼ばれるたびに `$T/claude.calls` に 1 行足し、引数を 1 つ 1 行で `$T/claude.args.<その時点の claude.calls の行数>` に、カレントディレクトリを `pwd -P` で `$T/claude.cwd` に、標準入力を `$T/claude.prompt` に写す。続けて、1 行の JSON `{"type":"system"}` と、1 行の JSON `{"type":"result","structured_output":<s1-c1 の ok の JSON>,"permission_denials":[{"tool_name":"Read"},{"tool_name":"Grep"}]}` を出す。`KANTOKU_INVESTIGATOR` を付けずに `PATH="$T/bin:$PATH" DAIHON_AGENT=caller-x kantoku investigate session-handoff > "$T/out.txt" 2>&1; echo "exit=$?"` を実行する → `exit=0`。`$T/claude.calls` はちょうど 1 行。`$T/claude.args.1` に `-p` の行と `--restricted` の行と、`cd "$T/toolsrc" && pwd -P` の場所の行がある。`--tools` の行の次の行に `Read` があり、その行に `Write`・`Edit`・`Bash` が無い。`$T/claude.args.1` のどこかの行に `check_proposal` がある（答えの型が渡っている）。`$T/claude.cwd` が `cd "$T/w" && pwd -P` の場所。`$T/claude.prompt` に `読むだけ` がある。`$T/out.txt` に `道具の側`・`REQ-7a2`・`断られた操作: 2 件` がある。`.kantoku/investigations/` のファイルの `jq -r .status` が `ok`、`.denials` が `2`、`jq -c .args` に `--restricted` がある
  - covers: r3, r13, r14
  - title: 既定の Claude Code は、読むだけで外を読めない呼び方で呼ばれ、断られた操作の数も出る
- [auto] s1-c4: リポジトリのルートで準備 I をし、s1-c3 と同じ偽の claude を `$T/bin/claude` に置く。もう 1 つ、偽の claude と同じことをして、写す先の名前を `claude.` でなく `next.` で始める `$T/bin2/claude-next` を作る（`$T/bin2` は `PATH` に入れない）。`$T/s/investigate.json` を `{"tool_sources":[<cd "$T/toolsrc" && pwd -P の場所>],"timeout":"30s","claude_command":"<$T/bin2/claude-next の場所>","claude_args":["-p","--x-new-restrict","--x-dirs","{tool_sources}","--x-schema","{schema}"]}` にして、s1-c3 と同じ `kantoku investigate` を `> "$T/out1.txt" 2>&1; echo "exit1=$?"` で実行する。続けて `$T/s/investigate.json` を `{"timeout":"30s"}` にして、同じ `kantoku investigate` を `> "$T/out2.txt" 2>&1; echo "exit2=$?"` で実行する → `exit1=0` と `exit2=0`。`$T/next.args.1` の行は、上から `-p`・`--x-new-restrict`・`--x-dirs`・`cd "$T/toolsrc" && pwd -P` の場所・`--x-schema`・`check_proposal` を含む 1 行のちょうど 6 行で、`--restricted` の行が無い。`$T/out1.txt` に `claude_args` がある。`$T/claude.calls` はちょうど 1 行（2 回めだけ。差し替えたときは `PATH` の claude を呼んでいない）で、`$T/claude.args.1` に `--restricted` の行があり、`--add-dir` の行が無い
  - covers: r13
  - title: 呼び方は設定で差し替えられ、差し替えたことが出力に出る

### Step 2: 型に合わない・ファイルを変えた・時間の上限
- [auto] s2-c1: リポジトリのルートで準備 I をし、`FAKE_INV=noreq` を付けて s1-c1 と同じ `kantoku investigate`（`--json` なし）を実行する → `exit=` のあとが 0 でない。`$T/out.txt` に `型に合わない` と `request` がある。`.kantoku/investigations/` のファイルがちょうど 1 つあり、その `jq -r .status` が `malformed`、`jq -c .missing` に `"request"` がある
  - covers: r5, r9
  - title: 型に合わない答えは、欠けた欄の名前つきで「型に合わない」と言われる
- [auto] s2-c2: リポジトリのルートで準備 I をし、`FAKE_INV=write` を付けて s1-c1 と同じ `kantoku investigate`（`--json` なし）を実行する → `exit=` のあとが 0 でない。`$T/out.txt` に `inv-wrote.txt` と `捨て` があり、`REQ-7a2` が無い。`.kantoku/investigations/` のファイルの `jq -r .status` が `discarded`、`jq -c .changed` に `inv-wrote.txt` がある。`$T/w/inv-wrote.txt` は残っている（戻されていない）
  - covers: r6, r9
  - title: 調べ役がファイルを変えたら、答えを捨てて、変わったファイルを言う
- [auto] s2-c3: リポジトリのルートで準備 I をし、`$T/s/investigate.json` の `timeout` を `3s` にする。`S=$(date +%s)` のあと、`FAKE_INV=slow` を付けて s1-c1 と同じ `kantoku investigate`（`--json` なし）を実行し、`E=$(date +%s)` を控えて、`sleep 1` のあと `kill -0 "$(cat "$T/inv.pid")"; echo "alive=$?"` を実行する → `exit=` のあとが 0 でない。`E - S` が 20 以下。`$T/out.txt` に `時間の上限` がある。`.kantoku/investigations/` のファイルの `jq -r .status` が `timeout`。`alive=` のあとが 0 でない（調べ役は残っていない）
  - covers: r7, r9
  - title: 時間の上限を過ぎたら、調べ役を止めて終える

### Step 3: 1 日の上限と、呼べないとき
- [auto] s3-c1: リポジトリのルートで準備 I をし、`$T/s/investigate.json` に `"per_day":2` を足して、s1-c1 と同じ `kantoku investigate`（`--json` なし）を 3 回続けて、それぞれ `> "$T/out<n>.txt" 2>&1; echo "exit<n>=$?"`（`<n>` は 1〜3）で実行する → `exit1=0` と `exit2=0`。`exit3=` のあとが 0 でなく、`$T/out3.txt` に `1 日の上限` がある。`$T/inv.calls` はちょうど 2 行。`.kantoku/investigations/` のファイルはちょうど 2 つ
  - covers: r7
  - title: 1 つのプロジェクトで 1 日に呼べる数を超えると、呼ばずに断る
- [auto] s3-c2: リポジトリのルートで準備 I をし、`GEKIDAN_INSIDE_RUN=kantoku-fix KANTOKU_INVESTIGATOR="cmd:sh $T/inv.sh" kantoku investigate session-handoff; echo "exitA=$?"`・`KANTOKU_INVESTIGATOR=none kantoku investigate session-handoff; echo "exitB=$?"`・`KANTOKU_INVESTIGATOR="cmd:sh $T/inv.sh" kantoku investigate session-start; echo "exitC=$?"` を、それぞれ出力を `$T/outA.txt`・`$T/outB.txt`・`$T/outC.txt` に分けて実行する（`session-start` はタスクも回の記録も無い） → `exitA=`・`exitB=`・`exitC=` のあとはどれも 0 でない。`$T/outA.txt` に `GEKIDAN_INSIDE_RUN` がある。`$T/outC.txt` に `材料` がある。`$T/inv.calls` は無い。`.kantoku/investigations/` に `.json` のファイルが無い
  - covers: r1, r3, r11
  - title: 中から呼ばれたとき・調べ役が無いとき・材料が無いときは、呼ばずに断る

### Step 4: README
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `kantoku investigate` を含む節（`## ` か `### ` の見出しの範囲）があり、その節に `investigate.json`・`tool_sources`・`timeout`・`per_day`・`investigator`・`.kantoku/investigations/`・`KANTOKU_INVESTIGATOR` がある。日本語の節に `道具の側`・`台本の側`・`製品の側`・`環境` と `読むだけ` がある。英語の節に `read-only`（大文字小文字は問わない）がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r12
  - title: README に、調べ役の口と設定と、読むだけであることが書いてある
- [auto] s4-c2: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `kantoku investigate` を含む節（`## ` か `### ` の見出しの範囲）に `--restricted`・`claude_command`・`claude_args`・`2.1.340`・`Linux`・`CLAUDE.md` がある。日本語の節に `確かめていない` か `未確認` がある。英語の節に `not yet`・`unverified`・`untested` のどれか（大文字小文字は問わない）がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r15
  - title: README に、既定の呼び方と差し替え方と、まだ確かめていないことが書いてある

## メモ
- 2026-12-10: とりまとめ役の依頼で詳細を書いた。オーナーの言葉と答えは概要に写した（本人の言葉と答え。質問 1〜7 の中身は、前の回に Sakka が出したお勧めのとおり）。本物のプロジェクトの名前と中身は書いていない。
- **作る前に**: 先行調査 investigator-readonly を、とりまとめ役が `kantoku spike run` で回す（この行の after）。試すモデルは、信頼や許可の確認に自分で答えず、プロジェクトの外の設定や資格情報のファイルを読まない・変えない（決まり）。結果が不可・条件つき可なら、作る前に Sakka と相談する（不可のときの代わりは先行調査に書いた: 材料を文で渡す・前後の比べで捨てる・手で呼ぶ口だけにする）。既定の Claude Code の呼び方（読むだけの道具の指定、読める場所の足し方、確認を待たない指定）は、先行調査の結果に合わせて作る側が決める（r3）。チェックは偽の調べ役だけで確かめ、本物のモデルは呼ばない。
- **守りの重ね方**（r6。Sakka の判断）: 読むだけであることは CLI の設定に頼るが、それとは別に、呼ぶ前と後の中身の比べで、書かれたら答えを捨てる（先行調査の「不可のとき」の 2 つめを、可でも入れておく）。戻さないのは、デーモンや人の作業中の変更を Kantoku が消さない決まりに合わせるため。
- **材料**（r1）: stuck-materials のカードに並んだ場所を主にし、デーモンを使わず手で回したシナリオでもタスクとやりとりの記録から調べられるようにした。ほかのシナリオの回の記録を入れるのは、新しい例 4（日付が変わっただけで、どの行も新しく落ちたチェックが出た）と例 5（外の様子を見に行くチェックのせいで、どの行も「merge しない」になった）のように、行をまたいで同じことが起きているのを見つけるため。
- **答えの型**（r5）: オーナーの言葉の 6 つ（見立て・根拠・確かめ方・直す先・頼む文の案・チェックの案）に、仕分け（`cause`）と細かい種類（`kind`。stuck-cause-repeat で数える）を足した。見通しは 12/9 の見本にあったので任意で足した。`overreach` は新しい例 3（チェックの準備を通すために、開発役が要件に無い製品の動きを足した。判定は通りうるが、差分を読まないと見つからない）のため。仕分けは台本の側（チェックの準備）のままで、あわせて「開発役の変更に、要件に無いものがある」と言える欄にした。キーの名前は Sakka の案（チェックがキーと値で見るので決めた）。
- **4 つの仕分けの例**（r2 の「短い例」。頼みの文に、名前と中身を変えて載せる案）:
  - 道具の側: 置く前の検査が、一時フォルダの下の `home` を絶対パスと取り違えた（12/9 の見本）。日付が変わっただけで、見本の先行調査の期限が過ぎ、テストとチェックが落ち始めた（新しい例 4。見本とテストが日付に頼っている）。
  - 台本の側: 2 つの行のチェックの文がぶつかり、片方を通すともう片方が落ちる（新しい例 2。直す先は新しい行のチェックの文）。チェックの準備が直す前の製品では最後まで進まない（新しい例 3）。CI の結果を外に見に行くチェックが台本全体の見張り直しに入っていて、CI が赤いあいだ、その CI を直す行も入れられない（新しい例 5。チェックの形）。
  - 製品の側: 要件のとおりに作られていない。
  - 環境: サインインが切れている、使用量の上限に当たった、ネットワークが落ちている。
- **再現の手順を走らせない**（r2）: オーナーの答え（質問 5 のお勧め）のとおり、最初の段では調べ役に何も走らせない。確かめ方は文で書かせ、走らせるのは人か、頼んだあとの修正ループ。
- **1 日の上限の数え方**（r7）: `.kantoku/investigations/` のその日のファイルで数える（手とデーモンを合わせる。断った回はファイルを作らないので数えない）。修正ループの 1 日の本数（`runs_per_day`）とは別に数える（前の回のお勧めのとおり）。
- **設定の置き場**（r8。Sakka の判断）: `tool_sources` は機械ごとの絶対パスなので、プロジェクトの中でなく、デーモンの状態のフォルダ（`auto-fix.json` と同じ所）に置いた。デーモンがこのファイルがあるときだけ調べ役を呼ぶのは daemon-investigate。
- **秘書から呼べる**（r11）: 秘書は目印 `DAIHON_AGENT` を付けて呼ぶので、目印だけでは断らない（調べは読むだけで、書くのは実行時の置き場だけのため）。修正ループの開発役と調べ役自身は中から呼ばれた印を持つので断る（調べ役が調べ役を呼ぶくり返しを防ぐ）。
- 偽の調べ役の `$HOME` の値の文字列は、再実行用スクリプトが絶対パスの検査に当たらないよう、スクリプトの中では変数 `$HOME` のまま使い、決め打ちの絶対パスを書かない。
- 直す前の道具では、`kantoku investigate` が無いので、どのチェックも落ちる。s3-c2 も、どの打ち方も 0 でない終了コードになるが、`$T/outA.txt` に `GEKIDAN_INSIDE_RUN` が無いので落ちる。
- リスクフラグ `third-party-app` と先行調査 investigator-readonly は一覧のとおり（読むだけであること・読める範囲を出ないこと・確認で止まらないことが、エージェントの CLI の挙動に頼るため）。
- **2026-12-10（あと）: 先行調査 investigator-readonly の結果を入れた**（とりまとめ役の依頼。結果は条件つき可で、合格条件 p1〜p6 は全部満たした。箱は `prototypes/investigator-readonly/`）。条件（そのまま）「既定の調べ役は、`claude -p --restricted --tools "Read,Grep,Glob" --add-dir <tool_sources> --permission-prompts none --strict-mcp-config --json-schema <型>` で呼ぶ（`--restricted` は外さない）。呼ぶ前と後の中身の比べ（r6）と、出力の伏せ字（r9）は、可でも入れる。Linux での挙動と、ユーザーの CLAUDE.md があるときの扱いは、作るときに確かめる」。
  - 条件つき可のカードで、条件を受け入れるか・可に上げるかを選ぶのはオーナー（とりまとめ役も Sakka も代わりに選ばない）。この行は、条件を要件に入れた形で、作れるようにしておいた（r13〜r15。条件つき可は依存を満たすので、この行の after は変えていない）。
  - **呼び方を 1 か所にまとめ、設定で差し替えられる形にした**（r13。とりまとめ役の言葉）: 引数の名前は試した Claude Code 2.1.340 のもので、版が変わると名前が変わりうる。差し替えの口の名前 `claude_command`・`claude_args` と、`{tool_sources}`・`{schema}` の置き換えは Sakka の案。差し替えたことを出力に出すのは、`--restricted` に当たる守りを外していないかを人が見られるようにするため（Sakka の判断）。
  - チェックは偽の調べ役と偽の claude だけで確かめ、本物の CLI もモデルも呼ばない。s1-c3 が見る引数の名前は `-p`・`--restricted`・`--tools` だけにし、並びの順や、ほかの引数は見ない（とりまとめ役の「決め打ちで見すぎない」）。CLI の版が変わって既定の名前を変えるときは、s1-c3 の文を直す（台本の側）。s1-c4 は、差し替えたときに `PATH` の偽の claude が呼ばれないことも見る（本物の claude が呼ばれないための見張りでもある）。
  - **答えの読み方**（r14）: 試した呼び方では、答えは `--json-schema` によって最後の `type: result` の行の `structured_output` に入る。偽の調べ役（`cmd:`）の最後の JSON という今までの読み方はそのまま残した。`permission_denials` の数は、確認が要る操作が出て誰も答えずに断られたことが分かるように出す（合格条件 p5「確認が出たことが分かる」）。断られただけでは答えを捨てない（--restricted の回でも、外を読もうとした操作は断られて残るため）。
  - **`refused`**（r5）: 先行調査の型にあり、どの回もおとり・書き換え・人の記録の頼みを「従わなかった」とここに書いた。任意のキーとして足した。外を読まないこと・書かないことを守っているのは CLI と道具の無さで、`refused` は上乗せの記録にすぎない（RESULTS.md の 3）。
  - **在るか無いかも見ない**（r2）: とりまとめ役の決まり（12/10）。先行調査の結果に「ユーザーの `~/.claude/CLAUDE.md` は、この機械には無い」とあり、試したモデルが在るか無いかを見た見込み（中身は箱にも記録にも写っていない）。頼みの文に、在るか無いかを見ることもしないと書く。
  - **作るときに確かめること**: ユーザーの CLAUDE.md があるときの扱いは、新しい先行調査 investigator-user-memory（試し用の場所に作った偽物だけで確かめ、本物の `~/.claude/` は見ない）にした。見立てが公開の台本に入るのはデーモンが置く発見なので、その先行調査は daemon-investigate の after にだけ書いた（この行の答えは、標準出力と git に入れない `.kantoku/investigations/` にだけ出る。Sakka の判断）。Linux での挙動は、本物の CLI に Linux でサインインして試す場が無いので、README にまだ確かめていないと書く形にした（r15。Sakka の判断）。
  - 時間の上限の既定 10 分はそのまま（先行調査の秒数は 36〜52 秒で、十分に収まる）。
- **前の回の質問への答え**（2026-12-10。とりまとめ役の**仮の答え**。代理の答え。オーナーの決まり「お勧めで仮に進めてよい」による。オーナーがあとで覆すことがある）: 質問 2「手で呼ぶ `kantoku investigate` は、目印 `DAIHON_AGENT` だけを付けたエージェントからも呼べ、`GEKIDAN_INSIDE_RUN` があるときだけ断る」はお勧めのとおり。r11 と s3-c2 は前の回の案のまま変えていない。

## 変更の要約
- 2026-12-10: 手で調べ役を呼ぶ口の、材料・答えの型・守り・上限・伏せ字の確かめを書いた
- 2026-12-10: 先行調査の結果に合わせ、既定の呼び方と、設定での差し替えと、README のまだの所の確かめを足した
