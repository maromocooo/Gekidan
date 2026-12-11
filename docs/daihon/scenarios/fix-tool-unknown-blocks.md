---
id: fix-tool-unknown-blocks
---

## 概要
修正ループは、判定の前に道具の実行ファイルがいまのソースと同じかを比べ、違えば台本全体を見張り直さずに「merge しない」と出す（fix-tool-fresh）。ところが比べられない（作ったときのソースが読めない、比べる口に答えない）ときは、締めにそう 1 行出るだけで、判定は「merge してよい」になりうる。2026-12-08 には、締めに「gekidan を比べられない」と出たのに判定が「merge してよい」だった（GitHub の Issue #75）。いまは、とりまとめ役が手で守っている（締めに「比べられない」と出た判定では merge しない）。
オーナーの言葉（12/8。Issue に写してある）「道具を比べられないときは、道具がソースと違うときと同じ扱いにする。判定の最後の行は『merge しない』（作り直してから、判定を出し直す）。」
この行では、比べられない道具が 1 つでもあれば、違うときと同じく、台本全体を見張り直さずに「merge しない」と出し、作り直してから出し直すよう言う。デーモンも、違うときと同じく 1 回だけ作り直して判定を出し直す。道具のソースを持たないふつうのプロジェクトでは、どの道具も比べる対象にならないので、判定は今までどおり止まらない。

## 要件
- r1: 修正ループの判定の前の道具の比べで、比べた道具（fix-tool-fresh の r6・r9、gekidan-build-info の r7、gekidan-outside-source の r1 で並ぶもの）のうち 1 つでも `source_check` が `unknown` なら、`different` のとき（fix-tool-fresh の r7）と同じく、台本全体の見張り直しを走らせず、判定を「merge しない」にする。判定の行に比べられない道具の名前が入り、判定の直前の次の一手の行は、作り直してから `kantoku fix --scenario <id> --yes` を打つこと。道具を自分で作り直さない
- r2: 締めの「比べられない」の行（道具の名前と理由つき）と、「同じ」「違う」の行は、今までどおり判定の行より前に出る
- r3: `--json` の出力は、`merge` が `blocked`、`rechecked` が `false`、`tools` は今までどおり（比べられない道具は `source_check` が `unknown`）。終了コードは 0 でない
- r4: 道具のソースを持たないふつうのプロジェクト（`gekidan new` で作ったものや見本の写し。動いている `kantoku` と `PATH` の `daihon`・`sakka` がどれも比べる口に答え、作ったときのソースがルートの外にあり、ルートに `gekidan/Cargo.toml` が無い）では、`tools` が空で、判定の決まりは今までどおり（比べられないことで止まらない）
- r5: デーモンは、判定が r1 で「merge しない」になった回を、道具が違うときと同じに扱う。守るファイルに作り直しのコマンドがあれば 1 回だけ作り直して判定を出し直し（daemon-fix-rebuild の r1）、作り直しのコマンドが無い・失敗した・作り直したあとも違うか比べられないときは、デーモン全体を `tool_stale` で止める（daemon-fix-rebuild の r3）。入れられずに終わった回には数えない
- r6: Kantoku の README（英語と日本語）の、修正ループが判定の前に道具を比べることを書いた所に、比べられない道具があるときも判定が「merge しない」になる（作り直してから出し直す）ことが書いてある。「判定は変えない」「does not change the verdict」の向きの文は残らない。英語の README のコードブロックの外にひらがなとカタカナを書かない

## ステップ

### Step 1: 比べられない道具があれば、merge しないと出る
- [auto] s1-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、fix-tool-fresh の s2-c1 と同じ準備を新しい `D=$(mktemp -d)` に作る。ただし偽の `daihon` の答えは `source` を `$W/tools/daihon-src` の実体の場所のまま `"source_check":"unknown"` と `"source_hash_now":null` にし、偽の `sakka` は `source` を `$D/outside`（ルートの外）にする。fix-tool-fresh の s2-c1 と同じ修正ループを、`--json` なしで `> "$D/out.txt"`、別の写しで `--json > "$D/out.json"` を付けて実行する → どちらの終了コードも 0 でない。`out.txt` の最後の空でない行は `判定: merge しない` で始まって `daihon` を含み、その直前の空でない行に `kantoku fix --scenario session-handoff --yes` がある。それより前に `daihon` と `比べられない` をどちらも含む行がある。`台本全体をモデルなしで見張り直します` を含む行は標準出力にも標準エラーにも無い。`out.json` の `merge` が `blocked`、`rechecked` が `false`、`[.tools[] | {name, source_check}]` が `[{"name":"daihon","source_check":"unknown"}]`
  - covers: r1, r2, r3
  - title: ソースが読めない道具があると、見張り直さずに merge しないと出る
- [auto] s1-c2: （準備 H は s1-c1 と同じ）リポジトリのルートで、gekidan-outside-source の s1-c1 と同じ準備（`$W/gekidan/Cargo.toml` があり、偽の `gekidan` の作ったときのソースがルートの外）を新しい `D=$(mktemp -d)` に作り、同じ修正ループを `--json > "$D/out.json"` を付けて実行し、続けて同じ準備を別の写しに作り直して `--json` なしで `> "$D/out.txt"` を付けて実行する → どちらの終了コードも 0 でない。`out.txt` の最後の空でない行は `判定: merge しない` で始まって `gekidan` を含む。`out.json` の `merge` が `blocked`、`rechecked` が `false`、`[.tools[] | {name, source_check}]` が `[{"name":"gekidan","source_check":"unknown"}]`
  - covers: r1, r3
  - title: 外の場所で作られた gekidan があると、merge しないと出る

### Step 2: ふつうのプロジェクトでは止まらない
- [auto] s2-c1: （準備 H は s1-c1 と同じ）リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W"` とし、準備 H のあと `cd "$W" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` とする（道具のソースも `gekidan/` も足さない）。偽の道具は置かず、`SAMPLE_CLI_FULL=1 PATH="$ROOT/.tools/bin:$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "$D/out.json"; echo "exit=$?"` を実行し、`PATH="$ROOT/.tools/bin:$PATH" daihon build-info --json` と `PATH="$ROOT/.tools/bin:$PATH" sakka build-info --json` と `kantoku build-info --json` の `source` を読む → 3 つの道具の `source` はどれも `$W` の外。`exit=0` で、`out.json` の `tools` が `[]`、`rechecked` が `true`、`merge` が `ok`
  - covers: r4
  - title: 道具のソースを持たないプロジェクトでは、比べるものが無く判定は止まらない

### Step 3: デーモンも、違うときと同じに作り直す
- [auto] s3-c1: リポジトリのルートで、daemon-fix-rebuild の s1-c1 と同じ準備と流れを実行する。ただし偽の `daihon` は、`$T/rebuilt` が無ければ `"source_check":"unknown"` と `"source_hash_now":null`、あれば `"source_check":"same"` を答えるものにする → `$T/rebuilt` がある。`$T/calls` はちょうど 1 行。`st.json` の `.auto_fix.stopped` が `null`、`last.scenario` が `session-handoff`、`last.rebuilt` が `true`
  - covers: r5
  - title: デーモンは、比べられない道具を 1 回だけ作り直して判定を出し直す
- [auto] s3-c2: リポジトリのルートで、daemon-fix-rebuild の s1-c2 と同じ準備と流れ（`rebuild` が `echo rebuild-tried-4e1` で、`$T/rebuilt` は作られない）を実行する。ただし偽の `daihon` は s3-c1 と同じもの（`$T/rebuilt` が無いので、いつも `unknown`）にする → `st.json` の `.auto_fix.stopped.reason` が `tool_stale` で、`.auto_fix.stopped.detail` に `daihon` と `rebuild-tried-4e1` がある。`session-handoff` の `failures` が `0`。`$T/calls` はちょうど 1 行
  - covers: r5
  - title: 作り直しても比べられなければ、デーモン全体が止まって知らせる

### Step 4: README
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.ja.md` と `Kantoku/README.md` の、`build-info` を含む段落（空行で区切られたまとまり）を読む → 日本語の段落のどれかに `比べられない` と `merge しない` がどちらもあり、`判定は変えません` はどの段落にも無い。英語の段落のどれかに `cannot be compared`（か `unknown`）と `not merge`（か `blocked`）がどちらもあり、`Neither changes the verdict` はどの段落にも無い。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r6
  - title: README に、比べられない道具があっても merge しないと書いてある

## メモ
- 2026-12-11（9 時台。とりまとめ役の依頼で行と詳細を書いた）。オーナーの言葉は概要に写した（12/8、#75 について。Issue に写してあるもの。本人の言葉を、とりまとめ役が取り次いだ）。順は 12/8 昼の「(8) 小さな 3 本 と #75」。P1 は、門（判定）が道具を確かめないまま「merge してよい」と出ているため（gekidan-outside-source と同じ理由）。
- 事実（Sakka がコードを読んで確かめたもの）:
  - 判定を決めるのは Kantoku の `crates/kantoku-core/src/agent_runs/recheck.rs` の `judge_merge_inner`。`source_check` が `different` の道具だけを拾い、あれば見張り直さずに「merge しない」を返す。`unknown` には分かれ道が無く、そのまま見張り直しに進み、判定は `tools` を見ない。締めの「比べられない」の行は同じファイルの `render_tool_lines`（`道具の実行ファイルをいまのソースと比べられない: <名前>（<理由>）`）。
  - 比べる道具を決めるのは `crates/kantoku-cli/src/build_info.rs` の `tool_checks`。比べるかは、道具が答えた作ったときのソースの場所が修正ループのルートの中にあるかだけで決まり（設定のキーは無い）、`gekidan` だけは `gekidan/Cargo.toml` のあるルートで外の場所も「比べられない」にする（gekidan-outside-source）。
  - ふつうのプロジェクトでは、`kantoku`・`daihon`・`sakka` はソースがルートの外なので外れ、`gekidan` は `gekidan/Cargo.toml` が無いので外れる。`tools` は空で、「比べられない」は出ない（とりまとめ役の確かめた事実と同じ）。**ただし**、`PATH` の `daihon`・`sakka` が比べる口（`build-info --json`）に答えない古い版だと、どのプロジェクトでも「比べられない」と出る（fix-tool-fresh の r9。いまの 4 つの道具はどれも答える）。
- **デーモンの条件**（とりまとめ役の依頼の「同じ線が要るか」）: dev に入れる条件には、もう同じ線がある。`crates/kantoku-core/src/auto_merge.rs` の締めの一覧は、`source_check` が `same` でない道具を全部（違う・比べられない）数え、1 つでもあれば入れずに判断待ちにする（daemon-auto-merge の r1）。この行でも変えない（要件にはせず、作る側への決まりとしてここに書く）。変わるのは、判定が「merge しない」になるので、比べられない回が判断待ちではなく、判定が「merge しない」の回の扱いに入ること。そのままだと、作り直しは `different` のときだけ（`auto_fix.rs` の `needs_rebuild`・`stale_tools`）なので、比べられない回は作り直されずに「入れられずに終わった回」に数えられ、オーナーの言葉の「作り直してから、判定を出し直す」にならない。そこで、作り直しと `tool_stale` の止まりも、違うときと同じにした（r5。#65 の直しのときにデーモンの条件にも入れた前例に合わせた）。
- **仮決め（オーナーの追認待ち）**:
  - 比べる口に答えない古い `daihon`・`sakka` も「比べられない」として「merge しない」になる（ふつうのプロジェクトでも）。オーナーの言葉は「比べられないときは違うときと同じ」なので、答えないものだけを外すことはしなかった。直し方は、その道具を作り直すこと（次の一手の行のとおり）。外す形にするなら、r1 に「答えない道具は、ソースのあるプロジェクトでだけ数える」を足す（gekidan-build-info の r7 と同じ形）。
  - 比べられないときも見張り直しを省く（r1）。古いかもしれない道具で見張り直しても判定の根拠にならないため（fix-tool-fresh の r7 と同じ理由）。
  - デーモンの作り直しを比べられないときにも広げる（r5）。
- **前からあるチェックで直したもの**（この行で期待が成り立たなくなる 3 つ。どれも、比べられない道具があるのに「merge してよい」か終了コード 0 を見ていた）:
  - fix-tool-fresh の s2-c2（答えない `sakka` が「比べられない」のとき「merge してよい」）→ 最後の行が `判定: merge しない` で `sakka` を含み、直前に次の一手、JSON の `merge` が `blocked`・`rechecked` が `false` に直した。要件 r9 の「判定は変わらない」も直した。
  - gekidan-outside-source の s1-c1（外の場所で作られた `gekidan` が「比べられない」のとき「merge してよい」）→ 同じ向きに直した。要件 r3 も直した。
  - gekidan-build-info の s2-c2 の (b)（答えない `gekidan` と `gekidan/Cargo.toml`）→ 終了コードを「0 でない」に、JSON の `merge` が `blocked` を足した。(a) は変えていない。
  - 3 つとも、直す前の道具では落ち、直したあとの道具で通る形。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。この 3 つはこの行の外のシナリオなので、この行の修正ループの見張り直しでは「確かめられない」（モデルが要る）と出うる。**この行を入れたあと、強いモデルを使える見張りを 1 回回して、3 つを確かめ直す**のがよい（前の回の 41 個と同じ扱い）。
  - そのあいだ fix-tool-fresh・gekidan-outside-source・gekidan-build-info は「通った」でなくなる。この 3 つに `after` で縛られた行（daemon-fix-rebuild・gekidan-build-info・gekidan-outside-source・own-check-gekidan-target など）は通っているので、着手の待ちにはならない。この行の `after` には、そのため 3 つを入れず、判定の作りの fix-verdict-all-auto と、作り直しの作りの daemon-fix-rebuild（どちらも通っていて、この回で変えない）にした。
- 前からある Rust のテストで、変える動きそのものを見ているものは見当たらなかった（Sakka が読んだ範囲）。近いもの: `tool_lines_come_before_the_next_step_and_the_verdict`（Kantoku の `recheck.rs`。比べられない `sakka` の行と「merge してよい」の最後の行を見るが、判定を手で組んだ報告で、判定の決め方を通らない）と、`rebuild_only_when_a_tool_differs_and_nothing_was_rechecked`（`auto_fix.rs`。`unknown` の例を持たないので、作り直しを広げても崩れない見込み）。もし直すときにこれらの行の書き換えが要ると分かったら、書き換えずに止まって、とりまとめ役に名前を伝える（オーナーに聞く）。作る側への決まり: 前からあるテストのコードの行は、消さない・書き換えない（守りのチェック 3 つが見ている）。新しい動きは新しいテストで確かめる。
- CLAUDE.md の決まり（「比べられない」と出たら、先に道具をビルドし直してから判定を出す）は、この行が入ると道具が自分で止めるようになる。CLAUDE.md を直すかはオーナーが決めること（台本には書かない）。
- チェックの回し方は fix-tool-fresh の s2-c1・gekidan-outside-source の s1-c1・daemon-fix-rebuild の s1-c1 と同じ（偽の道具を `PATH` の先頭に置く。本物のモデルは呼ばない）。s2-c1 だけは、偽の道具を置かずに手元の本物の道具（`.tools/bin` と、いま動いている `kantoku`）で、ふつうのプロジェクトを見る。
- 直す前の道具で落ちるか: s1-c1・s1-c2 は見張り直して「merge してよい」になるので落ちる。s3-c1 は作り直さずに判定が「merge してよい」のまま進むので `$T/rebuilt` ができず落ちる。s3-c2 は止まらずに判断待ちになるので落ちる。s4-c1 は README に「判定は変えません」が残っているので落ちる。**s2-c1 は直す前でも通る守りのチェック**（ふつうのプロジェクトが止まらないことを見る。オーナーの「同じ直しで確かめること」）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の直し）。先行調査は作らない。v0.2.1 には入れない。

## 変更の要約
- 2026-12-11: 道具を比べられないときも merge しないと出し、デーモンが作り直す確かめを書いた
