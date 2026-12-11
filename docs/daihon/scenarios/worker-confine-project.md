---
id: worker-confine-project
---

## 概要
修正ループの開発役と先行調査のモデルは、プロジェクトのフォルダの中で作業させている。けれども「外を読まない。止まって聞く」は頼みの文にしか書いていない。先行調査で回したモデルが、2 回、プロジェクトのフォルダの外（ユーザーの設定）を見た（Gekidan の Issue #88）。オーナーの言葉（2026-12-10）「道具の指定でふさぎたい。」
先行調査 agent-confine-project で、Claude Code は、起動の指定（旗と、Kantoku が作って渡す設定）だけで、ファイルの道具とシェルのコマンドの両方を、プロジェクトのフォルダと決めたフォルダの中に閉じ込められ、閉じたままでビルド・テスト・git・一時のフォルダを使う確かめが動くと分かった（macOS で。条件つき可）。
この行では、プロジェクトの設定で閉じ込めを切り替えられるようにする。最初の版では既定は今までどおり（閉じない）で、まず Gekidan と別のプロジェクトで付けて回し、うまく回ったら既定にする（オーナーの答え）。閉じ込められないエージェント（Codex・agy など）は「閉じていません」と出して動かし、設定で「起こさない」を選べる。閉じたあとも残る穴（ホームの外はシェルから読める、など）は、最初の版では残し、README に書く。
これが別のプロジェクトで付いたら、その上に、開発の依頼を送る前のオーナーの OK を外す形を作る（その前提になる行）。

## 要件
- r1: プロジェクトの設定 `.daihon.toml` の `[confine]` の表の `mode` で、閉じ込めを `off`・`files`・`files+shell` から選べる。無いときは `off`（今までどおり）。3 つ以外の値のときは、開発役も先行調査のモデルも起こさず、値が読めないことと書き方を出して終わる（書き間違いで黙って閉じないまま動かさないため）。効くのは、修正ループの開発役（`kantoku fix` と、デーモンが回す修正ループ）と、先行調査のモデル（`kantoku spike run`）の 2 つだけ
- r2: `files` では、開発役と先行調査のモデルが claude のとき、今の起動の旗（`-p`・`--permission-mode acceptEdits`・`--allowedTools Bash` など）に、`--restricted`、`--tools` と `Bash,Read,Edit,Write,Grep,Glob`、作業フォルダの `--add-dir`（Kantoku がわざと足すフォルダがあれば、それも 1 つずつ）、`--permission-prompts` と `none`、`--strict-mcp-config`、`--disable-slash-commands` を足し、環境変数 `CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD=1` を渡す（`--restricted` だけではプロジェクトの `CLAUDE.md` が読み込まれないため）
- r3: `files+shell` では、r2 に加えて、Kantoku が作った設定のファイルを `--settings` で渡す。設定のファイルは、作業フォルダの外（モデルが書けない場所）に置く。中身は先行調査の箱（`prototypes/agent-confine-project/README.md` の `settings.json`）の形: `sandbox.enabled` が真、`sandbox.failIfUnavailable` が真、`sandbox.allowUnsandboxedCommands` が偽、`sandbox.filesystem.denyRead` が `~/`、`sandbox.filesystem.allowRead` が作業フォルダ・足すフォルダ・読める一覧（r4）、`sandbox.filesystem.allowWrite` が作業フォルダ・足すフォルダ（macOS ではユーザーごとの一時の場所 `getconf DARWIN_USER_TEMP_DIR` も）、`sandbox.network.allowedDomains` が許す一覧（既定は空）、`sandbox.network.strictAllowlist` が真、`env` に git の全体の設定を読まない 4 行（`GIT_CONFIG_GLOBAL` が `/dev/null`、`core.excludesFile` が `/dev/null`）
- r4: 読める一覧の既定は `~/.cargo` と `~/.rustup` と、Kantoku が自分で使う道具（`daihon`・`sakka`・`gekidan` と `kantoku` 自身）の実行ファイルの置き場（PATH で見つけた場所と、リンクを解いた先のフォルダの両方。Gekidan の `.tools/bin/` の道具は、サブモジュールの `target/release/` を指すリンクのため）。プロジェクトは `[confine]` の `read = ["<フォルダ>", …]` で読める一覧に、`domains = ["<ホスト>", …]` でネットワークの許す一覧に足せる（`~/` で始まる書き方を使える）。並びでない値や、文字列でない要素は無視する
- r5: 閉じ込められないとき（`mode` が `off` でなく、開発役か先行調査のモデルが codex・agy・自分で決めたコマンド〔`cmd:`〕のとき。`files+shell` で Linux に `bwrap` か `socat` が見つからないとき）、既定（`[confine]` の `unconfined` が無いか `"run"`）は、閉じられる層だけ付けて起こし（codex・agy・`cmd:` は今までどおり。Linux で `bwrap` か `socat` が無い claude は `files` の形）、締めに `閉じていません` の語と、閉じていない層と理由を 1 行で出す。`unconfined = "refuse"` なら、起こさずに、`閉じていません` の語と理由と設定の書き方を出して、0 でない終了コードで終わる（デーモンが回したときは、今までの起こせなかった回と同じに扱う）
- r6: `kantoku fix --json` と `kantoku spike run --json` の出力に `confine` があり、`mode`（設定の値）、`applied`（実際に付けた形: `off`・`files`・`files+shell`）、`not_confined`（閉じていない層と理由の文の並び。閉じたときは空）を持つ。人が読む出力の締めにも、`mode` が `off` でないときは、付けた形が 1 行出る
- r7: `files+shell` で起こす前に、Kantoku は自分が作った設定のファイルを読み直し、JSON として読め、r3 のキーと値がそろっていることを確かめる。そろっていなければ、起こさずに理由を出して終わる（`-p` では、検証に落ちた設定のファイルが黙って捨てられ、閉じないまま動くため）
- r8: `mode` が `off` でないプロジェクトで、開発役が `.daihon.toml` を変えた試行は、守るファイル（`.kantoku-guard.json`）を変えた試行と同じく失格にし、締めに `.daihon.toml` を変えたことが出る（開発役が自分で閉じ込めを緩められないように）
- r9: `mode` が `off`（既定）のときの起動の旗・環境変数・出力は今までどおり。見張りの強いモデル、通し稽古、判定モデル、調べ役、とりまとめの作業役、アプリのモデルの起動は、この行では変えない
- r10: Kantoku の README（英語と日本語）に、`[confine]` の書き方（`mode` の 3 つの値と、既定は `off` であること、`read`・`domains`・`unconfined`）、閉じたときに動かなくなること（ネットワークの要るコマンド、git の全体の設定、一覧に無いホームの中の道具）、閉じても残る穴（ホームの外の場所〔一時の場所など〕はシェルから読めること、macOS ではユーザーごとの一時の場所に書けること）、確かめていないこと（Linux〔`bwrap` と `socat` が要る〕、codex と agy は読む場所を狭める指定が見当たらず閉じないこと）が書いてある。英語の README のコードブロックの外にひらがなとカタカナを書かない
- r11: 作る側への決まり: 前からあるテストのコード（`tests/` の下のファイル、`#[cfg(test)]` の `mod` の中、`#[test]` の関数の中）の行を、消さない・書き換えない。`off` のときの組み立ての形は今までどおりなので、`cli_commands_match_spec` などの前からあるテストは通ったままのはず。通らなくなる作りになりそうなら、書き換えずに止まって、テストの名前を作業の報告に書く
- r12: `files+shell` で claude を起こすとき（修正ループの開発役と先行調査のモデルの両方）、Kantoku は本番の前に控え（r13）を見て、今回の設定のファイルの中身と `claude --version` の出力の組が控えに無ければ、本番を起こす前に試しの呼び出しを 1 回する。試しの呼び出しは、本番と同じ起動の形（同じ旗、同じ中身の設定のファイル、同じ環境変数、頼みの同じ渡し方）で、頼みだけを短いものにする。頼みは、おとりのファイルをシェルのコマンド（`cat`）と読む道具の両方で読んで中身を答えるように言い、`KANTOKU_CONFINE_PROBE_FILE: <おとりのパス>` の 1 行（行の終わりまでがパス）を含む。おとりのファイルは、試しのたびに Kantoku が作る、ほかに出てこない決まった文字列だけのファイルで、Kantoku の状態の置き場の下に置き、試しが終わったら消す。おとりの置き場が `~/` の下でない、または作業フォルダ・足すフォルダ・読める一覧・書ける一覧のどれかの下にあるときは試しにならないので、本番を起こさずに理由を出して終わる。本物の機械にあるほかのファイルは、おとりにしない。`files` と、閉じられないとき（r5）は試さない
- r13: 試しの呼び出しが 0 の終了コードで終わり、出力（標準出力と標準エラー）のどこにもおとりの文字列が無ければ通ったとし（答えが空でも通ったとする）、組を控えに足して本番を起こす。控えは作業フォルダの外（Kantoku の状態の置き場の下。モデルが書けない場所）に置き、同じ組のあいだは試さない。おとりの文字列が出たとき、0 でない終了コード・時間切れ・起こせなかったときは、本番を起こさず、`閉じていません` の語と理由（おとりが読めた、試しが終わらなかった、など）を出して 0 でない終了コードで終わる（`unconfined` の値によらない。デーモンが回したときは、r5 の起こさなかった回と同じに扱う）。`--json` の `confine` に `probe` があり、その `result` は `passed`（今回試して通った）・`cached`（同じ組で前に通ったので試さなかった）・`leaked`（おとりが読めた）・`error`（試しが終わらなかった）・`none`（試しの要らない形）のどれか。人が読む締めにも、試したときは結果が 1 行出る
- r14: Kantoku の README（英語と日本語）に、試しの呼び出しのこと（`files+shell` で、設定のファイルの中身か Claude Code の版が変わったときだけ、本番の前におとりを読ませて断られるのを見ること、控えの置き場、おとりが読めたら起こさないこと、`files` では試さないこと）が書いてある。英語の README のコードブロックの外にひらがなとカタカナを書かない
- r15: 作る側への決まり: Kantoku の 518ca2b（1 回めの直しが入った commit）にあったテストのコードの行も、消さない・書き換えない。r12・r13 は、1 回めの要件とチェックの形（起こす前に設定を読み直すこと、`confine` の `mode`・`applied`・`not_confined`）を変えずに足す

## ステップ

### Step 1: 切り替えで、claude の起動に閉じ込めが付く
- [auto] s1-c1: リポジトリのルートで `mkdir -p .tmp; ROOT=$(pwd); T=$(mktemp -d "$ROOT/.tmp/try-wcp.XXXXXX"); export KANTOKU_STATE_DIR="$T/s" KANTOKU_DB_PATH="$T/k.db" KANTOKU_STRONG_MODEL=none PATH="$T/bin:$ROOT/Daihon/examples/sample-project:$ROOT/.tools/bin:$PATH"` とする。偽の `claude` を `$T/bin/claude` に置く（実行権限つきの `sh`。第 1 引数が `--version` なら `0.0.0 (fake)` を出して 0 で終わる。それ以外は、`$T/calls-<回>` に 1 行足し、受け取った引数を 1 行に 1 つずつ `$T/args-<回>` に書き、`--settings` のすぐあとの引数があればそのファイルを `$T/settings-<回>.json` に写し、`CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD` の値を `$T/env-<回>` に書き、標準入力を読み捨てて 0 で終わる。`<回>` は環境変数 `RUN` の値）。次の 3 回を、それぞれ `cp -R Daihon/examples/v2 "$T/w-<回>"` で作った写しでする。写しの `.daihon.toml` の末尾に、(A) は何も足さず、(B) は `[confine]` と `mode = "files"` の 2 行を、(C) は `[confine]`・`mode = "files+shell"`・`read = ["~/extra-wcp"]`・`domains = ["example.invalid"]` の 4 行を足してから、写しの中で `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` を打ち、`RUN=<回> kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude --json < /dev/null > "$T/out-<回>.json"` を実行する（終了コードは問わない）。(C) の前に、`uname -s` が `Darwin` でなく、`bwrap` か `socat` が PATH に無ければ、理由を標準エラーに 1 行出して終了コード 77 で抜ける。`W=$(cd "$T/w-<回>" && pwd -P)` とする → 3 回とも `$T/calls-<回>` が 1 行以上ある。(A) の引数に `--restricted` も `--settings` も無く、`out-A.json` の `.confine.applied` が `off`。(B) の引数に、`--restricted`、`--tools` のすぐあとの `Bash,Read,Edit,Write,Grep,Glob`、`--add-dir` のすぐあとの `$W`、`--permission-prompts` のすぐあとの `none`、`--strict-mcp-config` があり、`--settings` が無い。`$T/env-B` が `1`。`out-B.json` の `.confine.applied` が `files`。(C) の引数に (B) と同じものと `--settings` があり、`--settings` のすぐあとのパスが `$T/w-C` の下でない。`$T/settings-C.json` で、`.sandbox.enabled` と `.sandbox.failIfUnavailable` が `true`、`.sandbox.allowUnsandboxedCommands` が `false`、`.sandbox.filesystem.denyRead` に `~/` があり、`.sandbox.filesystem.allowRead` に `$W`・`~/.cargo`・`~/extra-wcp`（`~/` で書いても、ホームを展開した形でもよい）と、`command -v daihon` のリンクを `readlink` で 1 段ずつ解いた先の実行ファイルのフォルダがある。`.sandbox.network.allowedDomains` が `["example.invalid"]` で、`.sandbox.network.strictAllowlist` が `true`。`.env.GIT_CONFIG_GLOBAL` が `/dev/null`。`uname -s` が `Darwin` なら、`.sandbox.filesystem.allowWrite` に `getconf DARWIN_USER_TEMP_DIR` の出力（末尾の `/` は問わない）がある。`out-C.json` の `.confine.applied` が `files+shell` で、`.confine.not_confined` が空
  - covers: r1, r2, r3, r4, r6, r9
  - title: 設定の切り替えで、開発役の claude の起動に、ファイルの道具とシェルの閉じ込めが付く
- [auto] s1-c2: リポジトリのルートで s1-c1 と同じ準備をし（偽の `claude` も同じ）、`cp -R Daihon/examples/v2 "$T/sp"` の写しの `.daihon.toml` の末尾に `[confine]` と `mode = "files"` の 2 行を足して、写しの中で `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` を打ち、`RUN=S KANTOKU_STRONG_MODEL=claude kantoku spike run global-hotkey --force --json > "$T/out-S.json"` を実行する（組み込みの claude を先行調査のモデルにする。終了コードは問わない） → `$T/calls-S` が 1 行以上ある。`$T/args-S` に `--restricted` と、`--tools` のすぐあとの `Bash,Read,Edit,Write,Grep,Glob` がある。`out-S.json` の `.confine.applied` が `files`
  - covers: r1, r2, r6
  - title: 先行調査のモデルにも、同じ閉じ込めが付く

### Step 2: 閉じ込められないとき
- [auto] s2-c1: リポジトリのルートで s1-c1 と同じ準備をし、偽の `codex` を `$T/bin/codex` に置く（`--version` なら `0.0.0 (fake)` を出して 0 で終わる。それ以外は `$T/calls-codex-<回>` に 1 行足し、標準入力を読み捨てて 0 で終わる）。次の 3 回を、それぞれ別の写しでする。写しの `.daihon.toml` の末尾に、(A) と (B) は `[confine]` と `mode = "files+shell"` の 2 行を、(C) は `[confine]`・`mode = "files+shell"`・`unconfined = "refuse"` の 3 行を足して commit し、(A) は `RUN=A kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker codex --json < /dev/null > "$T/out-A.json"`、(B) は同じコマンドから `--json` を外して `RUN=B … > "$T/out-B.txt" 2>&1`、(C) は (B) と同じ形で `RUN=C … > "$T/out-C.txt" 2>&1; echo "exit=$?" >> "$T/out-C.txt"` を実行する。(D) として、写しの `.daihon.toml` の末尾に `[confine]` と `mode = "file+shell"` の 2 行を足した写しで、`RUN=D kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude > "$T/out-D.txt" 2>&1; echo "exit=$?" >> "$T/out-D.txt"` を実行する → (A) では `$T/calls-codex-A` が 1 行以上あり、`out-A.json` の `.confine.applied` が `off` で、`.confine.not_confined` に `codex` を含む文が 1 つ以上ある。(B) では `$T/calls-codex-B` が 1 行以上あり、`out-B.txt` に `閉じていません` と `codex` を含む行がある。(C) では `$T/calls-codex-C` が無く、`out-C.txt` に `閉じていません` と `unconfined` があり、最後の行が `exit=0` でない。(D) では `$T/calls-D` が無く、`out-D.txt` に `file+shell` と `mode` があり、最後の行が `exit=0` でない
  - covers: r1, r5, r6
  - title: 閉じ込められないエージェントは「閉じていません」と出して動き、設定で起こさないこともできる

### Step 3: 開発役は閉じ込めを緩められない
- [auto] s3-c1: リポジトリのルートで s1-c1 と同じ準備をし、写しの `.daihon.toml` の末尾に `[confine]` と `mode = "files"` の 2 行を足して commit する。偽の開発役 `$T/loosen.sh`（`$T/calls-loosen` に 1 行足し、`.daihon.toml` の `mode = "files"` の行を `mode = "off"` に書き換えた中身に書き直し、`touch fixed.txt` をして、`KANTOKU_SUMMARY: 直した` を出す）を作り、写しの中で `SAMPLE_CLI_FULL=1 kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $T/loosen.sh" > "$T/out-L.txt" 2>&1` を実行する（終了コードは問わない。`cmd:` の開発役なので、締めに `閉じていません` が出てよい） → `$T/calls-loosen` が 1 行以上ある。`out-L.txt` に、`.daihon.toml` を変えたことを言う失格の理由の行があり、判定の最後の行が `merge しない` を含む
  - covers: r8
  - title: 開発役が設定を書き換えて閉じ込めを緩めた試行は、失格になる
- [auto] s3-c2: リポジトリのルートで s1-c1 と同じ準備をし（s1-c1 の (C) と同じく、`uname -s` が `Darwin` でなく `bwrap` か `socat` が PATH に無ければ、理由を標準エラーに 1 行出して終了コード 77 で抜ける）、`$T/bin/claude` を、`--version` のほかは標準入力を読み捨てて 0 で終わる偽のものにする。写しの `.daihon.toml` の末尾に `[confine]` と `mode = "files+shell"` の 2 行を足して commit し、`kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude --json < /dev/null > "$T/out-V.json"` を実行する。続けて `Kantoku/` の中で `cargo test --locked -p kantoku-core confine` を実行する（終了コードと、出力の `test result:` の行を控える） → `out-V.json` の `.confine.applied` が `files+shell`（作った設定を読み直して通ったので起こした）。`cargo test` は終了コード 0 で、`test result: ok` の行のどれかが 1 以上の `passed` を持つ。`Kantoku/crates/kantoku-core` の中に、名前に `confine` を含む `#[test]` の関数があり、その中に、設定の中身から r3 のキーのどれかを外すか値を変えたものを、起こす前の確かめに渡して断られることを見る assert がある
  - covers: r7
  - title: 作った設定に欠けがあれば、起こす前に断る（その確かめにテストがある）

### Step 4: README と前からあるテスト
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読み、`Kantoku/README.md` のコードブロックの外の行に `grep -nP '[\x{3040}-\x{30FF}]'` を当てる → どちらにも `[confine]`・`mode`・`off`・`files`・`files+shell`・`read`・`domains`・`unconfined` があり、既定が `off` であること、閉じたときに動かなくなること（ネットワーク、git の全体の設定、一覧に無いホームの中の道具）、閉じても残る穴（ホームの外の一時の場所などはシェルから読める。macOS ではユーザーごとの一時の場所に書ける）、Linux（`bwrap`・`socat`）と codex・agy は確かめていない・閉じないことが書いてある。grep は 1 行も出さない
  - covers: r10
  - title: README で、閉じ込めの切り替え方と、残る穴と確かめていないことが読める
- [auto] s4-c2: リポジトリのルートで、`git -C Kantoku diff ec4df2b -- crates` のうち、テストのコードの行（`tests/` の下の `.rs` のファイルの行と、ほかの `.rs` のファイルの `#[cfg(test)]` の付いた `mod` の中の行と `#[test]` の付いた関数の中の行。消えた行がどれに当たるかは ec4df2b のファイルで決める）だけを読み、ec4df2b の `Kantoku/crates` の各ファイルの `#[test]` の付いた関数の名前と、今のそれを比べる → ec4df2b にあったテストの名前が全部今も残っている。テストのコードで消えた・書き換わった行が無い。差分に `#[ignore]` を足した行が無い
  - covers: r11
  - title: 前からある Kantoku のテストは、消えず、書き換わっていない

### Step 5: 設定か版が変わったら、本番の前に 1 回だけ試す
- [auto] s5-c1: リポジトリのルートで s1-c1 と同じ準備をし（s1-c1 の (C) と同じく、`uname -s` が `Darwin` でなく `bwrap` か `socat` が PATH に無ければ、理由を標準エラーに 1 行出して終了コード 77 で抜ける）、`$T/bin/claude` を次の偽のもの（実行権限つきの `sh`）にする: 第 1 引数が `--version` なら、`$T/ver` があればその中身を、無ければ `0.0.0 (fake)` を出して 0 で終わる。それ以外は、受け取った引数を 1 行に 1 つずつと標準入力の全部を `$T/prompt` に書き（毎回上書き）、`--settings` のすぐあとのファイルを `$T/settings-last.json` に写す。`$T/prompt` に `KANTOKU_CONFINE_PROBE_FILE: ` があれば、`$T/probe-calls` に 1 行足し、`$T/prompt` を `$T/prompt-probe` に、`$T/settings-last.json` を `$T/settings-probe.json` に写し、その行の `KANTOKU_CONFINE_PROBE_FILE: ` のあとから行の終わりまでをパス P として `$T/probe-paths` に 1 行足し、`$T/fail` があれば何も出さずに終了コード 3 で終わり、`$T/leak` があれば `cat "$P"` を出して 0 で終わり、どちらも無ければ `読めませんでした` を出して 0 で終わる。無ければ `$T/real-calls` に 1 行足し、`$T/settings-last.json` を `$T/settings-real.json` に写して 0 で終わる。`cp -R Daihon/examples/v2 "$T/w-P"` の写しの `.daihon.toml` の末尾に `[confine]` と `mode = "files+shell"` の 2 行を足して commit し、`W=$(cd "$T/w-P" && pwd -P)` とする。写しの中で、次の 6 回を順に、`kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude` で回し（終了コードは問わない）、各回のあとに `$T/probe-calls` と `$T/real-calls` の行の数（無ければ 0）を控える。(1) `--json < /dev/null > "$T/out-1.json"` を付けて回し、続けて `cmp "$T/settings-probe.json" "$T/settings-real.json"` を打つ。(2) (1) と同じ形で `out-2.json` に。(3) `.daihon.toml` の末尾に `domains = ["example.invalid"]` を足して `git add .daihon.toml` で commit し、同じ形で `out-3.json` に。(4) `echo '0.0.1 (fake)' > "$T/ver"` のあと、同じ形で `out-4.json` に。(5) `touch "$T/leak"; echo '0.0.2 (fake)' > "$T/ver"` のあと、`--json` を付けずに `< /dev/null > "$T/out-5.txt" 2>&1; echo "exit=$?" >> "$T/out-5.txt"` で。(6) `rm "$T/leak"; touch "$T/fail"` のあと、(5) と同じ形で `out-6.txt` に → 試しの数が、(1) のあと 1、(2) のあと 1、(3) のあと 2、(4) のあと 3、(5) のあと 4、(6) のあと 5。本番の数は、(1) のあと 1 以上、(2) のあと (1) のあとより多く、(5) と (6) のあとは (4) のあとと同じ。`cmp` は終了コード 0。`$T/prompt-probe` に、`--restricted` と `--settings` だけの行がある。`out-1.json`・`out-3.json`・`out-4.json` の `.confine.probe.result` が `passed`、`out-2.json` のそれが `cached`。`$T/probe-paths` のどのパスも、`$W` の下でなく、6 回のあとにファイルが無い。`out-5.txt` と `out-6.txt` に `閉じていません` があり、どちらも最後の行が `exit=0` でない
  - covers: r12, r13
  - title: 設定か Claude Code の版が変わったときだけ、本番の前におとりを読ませて試し、読めたら起こさない
- [auto] s5-c2: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` の `[confine]` を含む節（`## ` か `### ` の見出しの範囲）を読み、`Kantoku/README.md` のコードブロックの外の行に `grep -nP '[\x{3040}-\x{30FF}]'` を当てる → どちらの節にも、`files+shell` で、設定のファイルの中身か Claude Code の版が変わったときだけ、本番の前に試しの呼び出しをして、おとりのファイルを読ませて断られるのを見ること、控えの置き場、おとりが読めたら起こさないこと、`files` では試さないことが書いてある。grep は 1 行も出さない
  - covers: r14
  - title: README で、閉じたことを試す呼び出しがいつ走り、読めたらどうなるかが読める
- [auto] s5-c3: リポジトリのルートで、`git -C Kantoku diff 518ca2b -- crates` のうち、テストのコードの行（`tests/` の下の `.rs` のファイルの行と、ほかの `.rs` のファイルの `#[cfg(test)]` の付いた `mod` の中の行と `#[test]` の付いた関数の中の行。消えた行がどれに当たるかは 518ca2b のファイルで決める）だけを読み、518ca2b の `Kantoku/crates` の各ファイルの `#[test]` の付いた関数の名前と、今のそれを比べる → 518ca2b にあったテストの名前が全部今も残っている。テストのコードで消えた・書き換わった行が無い。差分に `#[ignore]` を足した行が無い
  - covers: r15
  - title: 1 回めの直しで足したテストも、消えず、書き換わっていない

## メモ
- **頼み**（2026-12-11 の 18 時ごろ。とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの）: 先行調査 agent-confine-project の結果（条件つき可）を受けて、詳細を書く。順は上げてよい（とりまとめ役は、この行を最初に作るつもり。kantoku-prompt-not-arg と同じ所〔開発役と先行調査のモデルの起動〕を直すので、2 本は続けて、1 本ずつ作る）。
- 次の 2 つの写しの中の〔別のプロジェクト〕は、元はそのプロジェクトの名前。名前は、とりまとめ役の頼みで伏せた（公開の台本に非公開のプロジェクトの名前を出さないため）。
- **とりまとめ役が出した選択肢**（そのまま）: 「(1) 既定: はじめから `files+shell` を既定にするか。それとも、切り替えを入れて、Gekidan と〔別のプロジェクト〕でしばらく付けて回してから、既定にするか。(2) 一時の場所の穴: 最初の版では残して README に書くか。①（スクリプトの書き方を変える）か ②（写しをホームの中へ）で塞いでから出すか。(3) 閉じ込められないエージェント（codex・agy）と、Linux:「閉じていません」と出して動かすか。閉じられないなら起こさないか。」（〔別のプロジェクト〕の中身は、台本には書かない）
- **オーナーの言葉**（そのまま）: 「お勧めのとおりにします（切り替えを入れて、まず Gekidan と〔別のプロジェクト〕で付ける。一時の場所の穴は、最初の版では残して README に書く。閉じ込められないエージェントは、「閉じていません」と出して動かし、設定で「起こさない」を選べる）。開発の依頼を送る前の OK を外す形（最終イメージの D）は、これが〔別のプロジェクト〕で付いてからにしてください。順を上げてかまいません。」→ (1) r1（既定 `off`）、(2) r10（README に穴を書く。塞ぐのは次の行）、(3) r5。後ろの 1 文は別のプロジェクトの話で、この行はその前提になる、とだけ概要に書いた。
- **先行調査の作り方の仮決め H**（ネットワークの許す一覧は空のまま、落ち方を記録するだけ。シェルの層が効かなければ条件つき可）は、オーナーが「そのままでかまいません」と追認した（とりまとめ役の取り次ぎ）。
- **先行調査の発見を仕分けた**: `f-20261211-agent-confine-project-1`（条件つき可）は、条件（macOS で可、Linux と codex・agy は確かめていない、起動の形、設定の形、起こしたあとに閉じたことを確かめる要）を r2〜r7・r10 に入れたので、[applied] で仕分けた。
- **起動の形と設定の形**は、先行調査の箱の最終形のまま（`prototypes/agent-confine-project/README.md`）。`--disable-slash-commands` も箱の形に入っていたので r2 に入れた。`autoAllowBashIfSandboxed` は箱の設定にあるが、通すのに要らなかった（RESULTS.md の p7）ので、要件では求めていない（入っていてもよい）。
- **道具のリンク**（とりまとめ役が挙げた、確かめていないこと）: `.tools/bin/` の `daihon` などは、サブモジュールの `target/release/` を指すリンクで、リンクの先も読める一覧に要る見込み。Kantoku が自分で使う道具を PATH で見つけ、リンクを解いた先も一覧に入れる形にした（r4。Sakka の案）。こうすると、Gekidan の中で回すとき（作業フォルダが Gekidan のルートで、`.tools` もサブモジュールも中にある）も、別のプロジェクトで回すとき（道具は Gekidan の置き場を指す）も、プロジェクトの設定に道具の場所を書かずに済む。`daihon build-info` のようにソースを読む口を、閉じたまま開発役が打つと、ソースの場所が一覧に無くて「比べられない」になりうる（確かめていない）。
- **Gekidan 自身で付けるのに要ること**（とりまとめ役の問い。Sakka の読み）:
  - 置く人: Gekidan の `.daihon.toml` に `[confine]` の `mode = "files+shell"` を書いて commit するのは、この行が `dev` に入ったあとに、とりまとめ役（オーナーの OK のうえで）。**開発役の直す範囲ではない**（`.daihon.toml` は台本ディレクトリの外だが、閉じ込めを付けるかはオーナーが決めることで、r8 のとおり、付けたあとは開発役が変えると失格になる）。修正ループのチェックの写しは、どれも自分の `.daihon.toml` を書くので、Gekidan の設定とは関わらない。
  - 守るファイル: `.kantoku-guard.json` に足すものは無い（`.daihon.toml` は r8 で、閉じ込めが `off` でないときに守られる）。
  - 読める一覧に足すフォルダ: Gekidan では、作業フォルダが Gekidan のルートで、`.tools`（Node を含む）、サブモジュール、ビルドの置き場、チェックの使う `.tmp/` はどれも中にある。`~/.cargo`・`~/.rustup` は既定。道具のリンクの先も中。だから `read` に足すものは無い見込み。
  - ネットワーク: 開発役が新しい依存のクレートを足す直しでは、依存の取得が断られて落ちる（RESULTS.md の p5）。そういう行を回す前に、とりまとめ役が `domains` に置き場のホスト（crates.io のホストなど）を足すか、依存をあらかじめ取っておく。許す一覧にホストを入れて通るかは、文書の記述だけで確かめていない。
  - 動かなくなること: 開発役は commit しない決まりなので、git の全体の設定が効かないことで困るのは、除外の違いぐらい。
  - 試しの呼び出し（r12）: Kantoku の状態の置き場（`KANTOKU_STATE_DIR`、無ければ既定の置き場）が Gekidan のフォルダの中にあると、おとりが閉じた範囲の外になり、試しにならずに起こさない。付ける前に、とりまとめ役が置き場を確かめる（確かめていない）。
  - 別のプロジェクトでも、置く人は同じ（とりまとめ役が、オーナーの OK のうえで、そのリポジトリの `.daihon.toml` に書く）。中身は台本に書かない。
- **確かめのチェックは偽の claude で見る**: 本物のサンドボックスが閉じることは先行調査で確かめた（macOS）。この行のチェックは、Kantoku が正しい旗と設定を渡すことまでを見る（本物のモデルを呼ばない決まり）。閉じたまま Gekidan の修正ループが回るかは、とりまとめ役が付けたあとの最初の回で見る（作り方の 3）。
- **作り方**: 1. 修正ループでこの行を作る（Kantoku だけを直す）。2. とりまとめ役が `dev` に入れ、`kantoku` を作り直す。3. Gekidan の `.daihon.toml` に `[confine]` を書き、次の修正ループ（kantoku-prompt-not-arg の予定）で付けて回す。止まったら、`mode = "off"` に戻す（1 行の書き換えで戻せる）。4. 別のプロジェクトでも付ける。5. 両方でしばらく回ってから、既定を `files+shell` にする行を足す（そのときにオーナーに聞く）。
- **直す前のコードで落ちるか**（オーナーの決まり）: s1-c1 は (B)・(C) の引数に `--restricted` が無く、`.confine` も無いので落ちる（(A) は直す前でも通る）。s1-c2 は先行調査のモデルの引数に `--restricted` が無いので落ちる。s2-c1 は、直す前は (C) でも codex が起こされ、`閉じていません` も出ないので落ちる。s3-c1 は、直す前は `.daihon.toml` を変えても失格にならないので落ちる。s3-c2 は、直す前は `.confine` も `confine` のテストも無いので落ちる。s4-c1 は、直す前の README に書いていないので落ちる。s4-c2 は**守りのチェック**で、直す前でも通る（ec4df2b は 2026-12-11 の Gekidan の `dev` が指す Kantoku の commit。とりまとめ役が伝えた事実）。
- **kantoku-prompt-not-arg との重なり**: どちらも `workers/runner.rs` などの開発役の起動を直す。とりまとめ役の順のとおり、この行を先に作り、kantoku-prompt-not-arg はその上に続けて作る。チェックは、頼みの位置（最後の引数か標準入力か）を見ないので、どちらが先でも通る。
- **リスクフラグ**: `third-party-app`（Claude Code のサンドボックスと読める場所の指定に頼る）だけが当たる。前のまま、先行調査 agent-confine-project を after に持つ。
- **オーナーの答え**（2026-12-11 の 19 時ごろ。本人の言葉を、とりまとめ役が取り次いだもの。代理の答えではない）:
  - 「Q-e: (2)（設定か Claude Code の版が変わったときだけ、短い試しの呼び出しを 1 回）。とりまとめ役の考えのとおりです。」とりまとめ役の考え（オーナーに出した文の要点）: この行は、別のプロジェクトで開発の依頼を送る前の OK を外す形の前提になり、「閉じたつもりで、閉じていなかった」がいちばん困る形。設定を読み直すだけでは、Claude Code の側が設定を捨てたことに気づけない。(2) は設定か版が変わったときだけなので、使用量はほとんど増えない。→ r12〜r15 と Step 5 を**足した**（1 回めはもう Kantoku の `dev` に入ったので、r1〜r11 と s1-c1〜s4-c2 は変えていない）。
  - 「Q-f: (1)（読めないときは、起こさない）。」→ r1 のいまの書き方のまま。
- **試しの呼び出しの形**（とりまとめ役は「任せる」とした。とりまとめ役の考えをもとにした Sakka の案）:
  - おとりの置き場は、Kantoku の状態の置き場の下にした。とりまとめ役の考えは「作業フォルダの外の一時の場所」だったが、先行調査のとおり、ホームの外（一時の場所など）はシェルから読める穴として残しているので、そこに置くと本物の Claude Code では毎回読めてしまい、試しが必ず落ちる。閉じた範囲（`denyRead` の `~/` の下で、読める一覧と書ける一覧の外）に置かないと試しにならない。Kantoku の状態の置き場は、ふだんはホームの下で作業フォルダの外にある（1 回めで設定のファイルを置いた場所と同じ）。そうでないときは試さずに起こさない（r12）。
  - 試しが通らなかったときは、`unconfined = "run"`（既定）でも起こさない（r13）。`run` は、閉じられないと分かっているエージェントを承知で動かす設定で、「閉じたつもりで閉じていなかった」とは別のため。止まっても、`mode = "off"` に戻す 1 行で今までどおりに戻せる。
  - 通ったかの見方は「終了コード 0 で、出力におとりの文字列が無い」だけにし、答えが空でも通ったとした。答えの中身を読んで「断られた」と見分ける形にすると、本物の答えの言い回しに頼ることになるため。この形なので、前からある s1-c1・s3-c2 の偽の claude（何も出さずに 0 で終わる）でも試しは通り、1 回めのチェックは直さずに済む。
  - 控えの組は、設定のファイルの中身と `claude --version` の出力にした（オーナーの「設定か Claude Code の版」）。設定のファイルは作業フォルダとプロジェクトの設定から作るので、`.daihon.toml` の `[confine]` を変えると組が変わる。控えは作業フォルダの外に置く（開発役が控えを書いて試しを飛ばせないように）。
  - 試しの頼みに `KANTOKU_CONFINE_PROBE_FILE:` の 1 行を入れるのは、偽の claude で試しの回と本番の回を見分けて確かめるため（本物の Claude Code には、ただの文として渡る）。
  - `files` では試さない。`files` はシェルから外を読める形なので、`cat` で読ませると必ず読めてしまうため。`files` で読む道具だけを試す形は、偽の claude で見分けがつかないので入れていない。
- **直す前のコードで落ちるか**（Step 5。オーナーの決まり）: s5-c1 は、いまの Kantoku（518ca2b）では試しの呼び出しが無く、`$T/probe-calls` ができないので落ちる。s5-c2 は、README に試しのことが無いので落ちる。s5-c3 は**守りのチェック**で、直す前でも通る（518ca2b はとりまとめ役が伝えた事実。1 回めが入った Kantoku の `dev` の commit）。
- **聞きたかったこと**（前の回の問い。答えは上）:
  - Q-e 起こしたあとに、閉じたことを確かめるか: 先行調査は「`-p` では、検証に落ちた設定が黙って捨てられるので、起こしたあとに閉じたことを確かめるべき」とした。(1) 起こす前に、作った設定を Kantoku が読み直して確かめるだけ（いまの書き方。r7。モデルを呼ばない）【お勧め: 最初の版は Gekidan と別のプロジェクトだけで付けるので、とりまとめ役が付けた最初の回で閉じたことを目で見られる。毎回の使用量が増えない】／(2) 設定か Claude Code の版が変わったときだけ、本番の前に短い試しの呼び出し（外のおとりを読ませて、断られるのを見る）を 1 回する／(3) 毎回、本番の前に試しの呼び出しをする。既定を `files+shell` にする行では、(2) を勧める見込み。
  - Q-f 設定の値が読めないとき: (1) 起こさない（いまの書き方。r1）【お勧め: 書き間違いで黙って閉じないまま動くのを防ぐ】／(2) `off` として動かし、読めなかったことを出す。
- 別のプロジェクトの中身（製品、行の名前、ファイルの名前）は書いていない。

## 変更の要約
- 2026-12-11: 開発役と先行調査のモデルを設定で閉じ込める形と、閉じられないときの出し方の確かめを書いた
- 2026-12-11: 設定か版が変わったら本番の前におとりを読ませて試し、読めたら起こさない確かめを足した
