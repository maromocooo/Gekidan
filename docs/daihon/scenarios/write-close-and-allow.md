---
id: write-close-and-allow
---

## 概要
Sakka と台本を書いているあいだに、オーナーが別の端末やページで人の確認を記録したり、ペルソナを承認したりすることがある。いまは、それも Sakka の締めで「Sakka が書かない場所が変わった、意図しない変更なら元に戻して」と注意され、正しい記録を戻すべきか迷わせる（GitHub の Issue #30）。人の記録は注意から外して「人の記録があった」と知らせ、それ以外の変更だけを今までどおり注意する。人の記録かどうかは、記録の中身ではなく、人の口が残す控えで見分ける（中身は誰でも書けるため）。
もう 1 つ、Sakka を対話なしで 1 回だけ回すとき（許すコマンドを決めて起動するエージェント）に、エージェントが形式チェックや差分のコマンドを許されておらず、来ない承認を待って止まったことがある（GitHub の Issue #29）。Sakka の README に、対話なしで回すときにエージェントに許しておくコマンドと、許してはいけない人の記録のコマンドを書く。一覧はスキルが打たせるコマンドとずれないようにする。

## 要件
- r1: `sakka write` の対話のあいだに、`state/` が人の口（`daihon check`・`daihon approve`・ページのボタン）の記録だけで変わったときは、締めに「Sakka が書かない場所（state/）が対話のあいだに変わりました」の注意を出さず、代わりに、人の記録があったと分かる 1 行（「人の記録」の語を含む）と、そのファイルの場所を出す
- r2: 人の記録かどうかは、記録の中身（`by: human` など）ではなく、人の口が書くたびに残す控え（人の記録の控え）で見分ける。控えに無い書き換えは、中身に `by: human` があっても人の記録とみなさない。人が記録したあとに同じファイルがほかに書き換えられたら、そのファイルは人の記録とみなさない
- r3: 人の記録とそれ以外が混ざったときは、今までどおりの注意を、それ以外のファイルだけについて出す（人の記録のファイルは注意の一覧に入れず、r1 の 1 行に出す）
- r4: 注意の文（「注意: Sakka が書かない場所（state/）が対話のあいだに変わりました。意図しない変更なら元に戻してください:」）と、`sakka write` の終了コードは変えない
- r5: Sakka の README（英語と日本語）の、エージェントを差し替える節に、対話なしで回すときにエージェントに許しておくコマンドの一覧がある。スキルとプロンプトが打たせるもの（`daihon status`・`daihon validate`・`daihon diff`・`daihon spec`・`daihon init`・`sakka validate`・`sakka summary`・`sakka prompt`・`kantoku spike list`・`kantoku manual`）と、読むだけの `git status`・`git diff`・`git log`。許しが無いと、エージェントは来ない承認を待って止まることも書く
- r6: 同じ節に、`daihon check` と `daihon approve` はエージェントに許さない（人だけが打つ）ことが書いてあり、Claude Code での許し方の例（`--allowedTools` を使う形）が 1 つある。例には `daihon check`・`daihon approve` も、`daihon` のコマンドを全部許す書き方も入っていない
- r7: スキル（`SKILL.md`）の 2 章と 7 章がエージェントに打たせるコマンドが、どれも r5 の一覧にある（一覧がスキルとずれない）

## ステップ

### Step 1: 人の記録は注意に入れない
- [auto] s1-c1: 始めに環境変数 `DAIHON_AGENT` が空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで `ROOT=$(pwd); W=$ROOT/.tmp/try-write-human; rm -rf "$W" && mkdir -p "$W" && cp -R "$ROOT/Daihon/examples/v2" "$W/app" && cd "$W/app" && git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base` のあと、人が別の端末で記録する代わりに、目印の無い裏のシェルを 1 つ動かしておく（`$W/go` ができるのを最長 60 秒待ち、できたら `$W/app` で `PATH="$ROOT/.tools/bin:$PATH" daihon check done-notify s2-c2 --pass --device test-display && PATH="$ROOT/.tools/bin:$PATH" daihon approve persona two-machine-dev` を打って、その終了コードを `$W/done` に書く）。偽の Sakka を `SAKKA_AGENT_CMD="sh -c 'touch $W/go; i=0; until [ -e $W/done ] || [ \$i -ge 300 ]; do sleep 0.2; i=\$((i+1)); done'"`（合図を置いて、裏のシェルが済むのを待つだけ）にして、`PATH="$ROOT/.tools/bin:$PATH" sakka write --root . --no-commit > "$W/out1.txt" 2>&1; echo $? > "$W/out1.code"` を実行する → `done` と `out1.code` の中身がどちらも `0` で、`out1.txt` に「Sakka が書かない場所」を含む行が無く、「人の記録」を含む行があり、`daihon/state/scenarios/done-notify.json` と `daihon/state/approvals.json` がどちらも出ている
  - covers: r1
  - title: 対話の最中の人の記録と承認は、注意でなく「人の記録」として出る
- [auto] s1-c2: 始めに環境変数 `DAIHON_AGENT` が空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで、s1-c1 と同じ準備と裏のシェルを `W=$ROOT/.tmp/try-write-mixed` で用意し、裏のシェルが打つコマンドを `daihon check done-notify s2-c2 --pass --device test-display` だけにする。偽の Sakka は、s1-c1 と同じく合図を置いて裏のシェルが済むのを待ったあと、`echo >> daihon/state/approvals.json` を打つ。同じ `sakka write` を実行し、出力を `$W/out2.txt` に受ける → `done` の中身が `0` で、`sakka write` の終了コードが 0 で、`out2.txt` に「注意: Sakka が書かない場所（state/）が対話のあいだに変わりました。意図しない変更なら元に戻してください:」の行があり、そのすぐ後に続く、半角空白 2 つで始まる行の中に `daihon/state/approvals.json` があって `done-notify.json` は無い。`done-notify.json` は、「人の記録」を含む行か、そのすぐ後に続く行に出ている
  - covers: r3, r4
  - title: 人の記録とそれ以外が混ざると、それ以外だけが注意に出る

### Step 2: 見分けは控えで行う
- [auto] s2-c1: リポジトリのルートで、s1-c1 と同じ準備を `W=$ROOT/.tmp/try-write-forged` で行い、さらに `cp -R "$ROOT/Daihon/examples/v2" "$W/other" && cd "$W/other" && git init -q && PATH="$ROOT/.tools/bin:$PATH" daihon check done-notify s2-c2 --pass --device test-display && cd "$W/app"` で、別の写しに人の記録を作っておく。そのあと偽の Sakka を `SAKKA_AGENT_CMD="sh -c 'cp ../other/daihon/state/scenarios/done-notify.json daihon/state/scenarios/done-notify.json'"`（`by: human` の入った記録を、人の口を通さずに写すだけ）にして同じ `sakka write` を実行し、出力を `$W/out3.txt` に受ける → 終了コードが 0 で、`out3.txt` に「注意: Sakka が書かない場所（state/）」の行があり、そのすぐ後に続く、半角空白 2 つで始まる行の中に `daihon/state/scenarios/done-notify.json` がある
  - covers: r2
  - title: 中身に by: human があっても、人の口を通らない書き換えは注意に出る
- [auto] s2-c2: 始めに環境変数 `DAIHON_AGENT` が空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで、s1-c1 と同じ準備と裏のシェルを `W=$ROOT/.tmp/try-write-after-human` で用意し、裏のシェルが打つコマンドを `daihon check done-notify s2-c2 --pass --device test-display` だけにする。偽の Sakka は、s1-c1 と同じく合図を置いて裏のシェルが済むのを待ったあと、`echo >> daihon/state/scenarios/done-notify.json` を打つ（人が記録したあとに、同じファイルをほかが書き換える）。同じ `sakka write` を実行し、出力を `$W/out4.txt` に受ける → `done` の中身が `0` で、`sakka write` の終了コードが 0 で、`out4.txt` に「注意: Sakka が書かない場所（state/）」の行があり、そのすぐ後に続く、半角空白 2 つで始まる行の中に `daihon/state/scenarios/done-notify.json` がある
  - covers: r2
  - title: 人の記録のあとにほかが書き換えたファイルは、注意に出る

### Step 3: 対話なしで回すときに許すコマンド
- [auto] s3-c1: リポジトリのルートで `Sakka/README.md` の `## Replacing the agent` の節と、`Sakka/README.ja.md` の `## エージェントの差し替え` の節（どちらも、その下の `###` を含み、次の `## ` 見出しの前まで）を読む → どちらの節にも、`daihon status`・`daihon validate`・`daihon diff`・`daihon spec`・`daihon init`・`sakka validate`・`sakka summary`・`sakka prompt`・`kantoku spike list`・`kantoku manual`・`git status`・`git diff`・`git log` のそれぞれで始まるインラインコードがあり、`daihon check` と `daihon approve` で始まるインラインコードもある。どちらの節にも `--allowedTools` を含むコードブロックが 1 つ以上あり、そのコードブロックの中には `daihon check`・`daihon approve`・`Bash(daihon:*)`・`Bash(daihon *)`・`Bash(daihon)` のどれも無い
  - covers: r5, r6
  - title: README に、エージェントに許すコマンドと許さないコマンド、許し方の例がある
- [auto] s3-c2: リポジトリのルートで `Sakka/skills/sakka/SKILL.md` の `## 2.` と `## 7.` で始まる見出しの節を読み、その中のインラインコードのうち、`daihon `・`sakka `・`kantoku `（後ろに半角空白）で始まり、`approve` も `check` も含まないものを集め、それぞれの最初の 2 語を取る → 1 つ以上集まり、そのどれについても、s3-c1 の 2 つの節の両方に、その 2 語で始まるインラインコードがある
  - covers: r7
  - title: スキルが打たせるコマンドが、README の一覧に全部ある

## メモ
- 2026-12-06（未明）: GitHub の Issue #30 と #29 から書いた（とりまとめ役の依頼）。オーナーの言葉（12/5 23 時）:「6. #30（sakka write の締めが、人の記録を「想定外の変更」と出す）と #29（対話なしの Sakka が daihon validate を打てなかった）」。オーナーが 1 つの番号にまとめたので 1 行にした（どちらも Sakka のリポジトリの中で閉じる。Sakka の判断）。作る順は 6 番目。
- **開発役への注意**: Kantoku と Sakka は `daihon-core` を GitHub の Daihon の `dev` の決まった commit から取る（`Cargo.lock` に固定）。1 回の修正ループの中で `daihon-core` に足したものを Sakka から使うことはできない。人の記録の控えを読む口（`daihon-core` の `human_log`）は、いまの固定の commit にもうある（とりまとめ役が確かめた事実）ので、Sakka の中だけで直せる見込み。
- #30 の決め方（Sakka の判断。とりまとめ役のお勧めどおり）:
  - 人の記録だけのときは、注意を出さずに 1 行で知らせる（黙って出さないより、対話のあいだに何が起きたかが締めで分かるほうがよいため）。言い回しは縛らず、「人の記録」の語とファイルの場所で見る。
  - 見分けは人の記録の控え（git の管理フォルダの `daihon/human-records.log`。人の口が書くたびに、書いたあとのファイルのハッシュと場所が 1 行足される）で行う。`by: human` の項目は誰でも書けるため（s2-c1 で確かめる）。
  - git のリポジトリでなく控えを読めないときは、見分けられないので、今までどおり全部を注意に出す。チェックにはしていない（作業用のフォルダは親のリポジトリの中の `.tmp` に置く決まりで、git の外のフォルダを作れないため）。
  - 対話のあいだに Kantoku（見張り・修正ループ）が書いた分（`by: script` の記録、スクリプト、順番待ち）は、今回は注意のまま（それ以外のファイル）にした。Kantoku が動いているあいだに Sakka で書くのは勧めていない使い方のため（とりまとめ役のお勧めどおり）。チェックにはしていない。
  - 注意の文と終了コードは変えない（r4）。write-script の s2-c1 と Sakka のテスト（`write_warns_when_agent_touches_state`）がこの文を見ていて、どちらも「それ以外」の形なので、直したあとも通る見込み。
- s1-c1・s1-c2・s2-c2 の偽の Sakka は、人が別の端末で記録する場面の代わりに、人の口のコマンド（`daihon check`・`daihon approve`）を打つ。いまの `sakka write` は、起動したエージェントのプロセスにエージェントの目印（`DAIHON_AGENT`）を付けないので、一時フォルダの台本の中で人の記録として残る（とりまとめ役が確かめた事実。real-check-once の s2-c1 などと同じく、人の記録を作るのは一時フォルダの台本の中だけ）。Sakka が自分のエージェントに目印を付けるようになったら、この 3 つのチェックの作り方を見直す（聞きたかったこと）。
- 2026-12-06: sakka-agent-mark（Issue #60。Sakka が起動するエージェントに目印 `DAIHON_AGENT` を付ける）を書いたので、s1-c1・s1-c2・s2-c2 の 3 つを書き換えた（とりまとめ役が再実行用スクリプトを読んで、代役のエージェントが人の口のコマンドを打つ形はこの 3 つだけと確かめた。s2-c1 は `cp` だけなので変えていない）。
  - 理由: 目印が付くと、代役のエージェントが打つ `daihon check`・`daihon approve` は断られ、3 つとも落ちるため。
  - 新しい形: `sakka write` を打つ前に、目印の無い裏のシェルを 1 つ動かしておく。偽の Sakka（代役のエージェント）は合図のファイルを置いて待つだけで、裏のシェルが合図を見て人の口のコマンドを打ち、済んだ印（終了コード）を置く。偽の Sakka はその印を見てから、ほかの書き換え（s1-c2・s2-c2）をして終わる。人が別の端末で打ったのと同じ形になり、直す前の Sakka でも直したあとの Sakka でも同じ結果になる（#30 の振る舞いは変わらない）。人の記録が、偽の Sakka の書き換えより先に済んでいる順も、今までと同じ。
  - 偽の Sakka の中で目印を外して打つ形（`env -u DAIHON_AGENT …`）は使わない（目印を外す抜け道をチェックに書くことになるため。とりまとめ役のお勧めどおり）。
  - 期待は変えていない。足したのは、裏のシェルの記録が終了コード 0 で済んだこと（`done` の中身）だけ。待つのは最長 60 秒にして、裏のシェルが動かなくても止まらないようにした。
  - 3 つとも、打つ環境に目印があると裏のシェルの記録が断られる。そのときは「この環境では確かめられない」（終了コード 77）として、目印を外して打たない。見張りの再実行用スクリプトには、Kantoku が目印を付けない（Kantoku の README）。
  - 3 つは定義が変わるので検証待ちに戻る（とりまとめ役の依頼の範囲）。再実行用スクリプトは作り直しになる。
- 2026-12-06（昼）: 上の「目印があれば終了コード 77 で終わり、目印を外さない」決まりを、メモでなく s1-c1・s1-c2・s2-c2 の文の書き出しに入れた。見張りの強いモデルが書いた再実行用スクリプトが、3 つとも先頭で `unset DAIHON_AGENT` を打っていたため（とりまとめ役が確かめた事実。スクリプトはチェックの文から書かれる）。期待は変えていない。3 つはまた検証待ちに戻る。
- s2-c1・s2-c2 は、直す前の道具でも通る（いまの決まりを守るためのチェック）。「`by: human` の項目で見分ける」「場所だけで見分けてハッシュを見ない」直し方を止めるために置いた。s1-c1・s1-c2 は、直す前の道具では注意に人の記録のファイルが出るので落ちる。
- #29 の決め方（とりまとめ役のお勧めどおり）: README に書くだけにした。`sakka write` が対応しているエージェントに自分で許しを付ける案は入れない（`SAKKA_AGENT_CMD` の決まりは変えない。オーナー「SAKKA_AGENT_CMD の決まりは、変えないでください」）。README で足りるかを先に見る。
  - 一覧には、スキルとプロンプトが打たせるコマンドに、プロンプトに中身が入っていて打たなくてよい `daihon spec` と、スキルを直接読み込んだときに打つ `sakka prompt` と、新しいプロジェクトで同意をもらって打つ `daihon init` も入れた（どれも打たせることがあるため）。読むだけの `git status`・`git diff`・`git log` は、スキルは打たせないが、12/3 の実行でエージェントが自分の判断で打とうとして止まったので入れた。
  - `daihon check` と `daihon approve` を許さないと書く（r6）のは、`daihon` を丸ごと許すと、エージェントが人の記録を書けてしまうため（CLAUDE.md「エージェントは `by: human` で記録しない」）。Sakka の決まり（1 章）でも、承認や結果の記録はユーザーに案内するだけで、自分では打たない。
  - Claude Code の例は、とりまとめ役がいま止まらずに回しているラッパーの形（`claude -p --permission-mode acceptEdits --allowedTools "Read,Glob,Grep,Edit,Write,Bash(daihon validate:*),…"`）を元にするとよい（この実行もその形で終わっている）。Codex と agy の例は求めない（確かめていないため）。
  - s3-c2 は、一覧がスキルとずれないためのチェック。スキルの 2 章（形式の仕様の読み方。始めに打つもの）と 7 章（締め）のインラインコードから、人の記録のコマンド（`approve`・`check` を含むもの）を除いて集める。1 語だけの `sakka` は「後ろに半角空白」の条件で集まらない。
  - README の英語の節には、コードブロックの外にひらがなとカタカナを書かない（readme-english の s1-c1）。コードブロックの中の `daihon`・`kantoku`・`sakka` のサブコマンドは、どれも今の道具にあるものにする（readme-english の r4）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中。README の例が Claude Code の許し方の書き方に頼る点は、write-script が既定で Claude Code を起動するのと同じく、モデルを動かすエージェントの CLI に頼ることで、`third-party-app` に数えない。Sakka の読み）。P1 は、別のプロジェクトで Sakka を使うたびに締めで当たり、対話なしで回すと止まるため（Sakka の案）。after は付けない（write-script はまだ通っていないので、縛ると見張られないため）。

## 変更の要約
- 2026-12-06: 人の記録を注意から分ける確かめと、対話なしで許すコマンドの確かめを書いた
- 2026-12-06: 人の記録を、Sakka のエージェントでなく別の裏のシェルで作る形に直した
- 2026-12-06: 目印のある環境では目印を外さずに打たずに終わると、3 つの確認の文に書いた
