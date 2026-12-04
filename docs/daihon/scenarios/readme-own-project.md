---
id: readme-own-project
---

## 概要
Gekidan の README を読んだ人が、どこまで実際に使い込まれていて、どこがまだ確かめられていないかを具体的に知り、Quick start で見本を見張ったあと、自分のプロジェクトで何をすればよいかを 1 か所で読めるようにする。
今は、確かめ済みの範囲は「確かめ済みの所と、まだの所がある」という 1 文だけで、Quick start のあとに何をすればよいかは各リポジトリの README に分かれていて、1 か所で読めない（オーナー）。
道具の出す文がほとんど日本語であることも、公開のときにはっきり伝える。公開を案内する前に作る（オーナー）。

## 要件
- r1: Gekidan の `README.md` の Project status の節に、実際に使い込んだ所の並びと、まだ確かめていない所の並びが、この順に箇条書きで 1 つずつあり、どちらも 2〜3 項目で、どの項目にも道具・コマンド・シナリオの id のような具体的な名前がコードとして出ている
- r2: 使い込んだ所の並びに出てくるシナリオの id は 1 つ以上あり、どれも Gekidan 自身の台本で通っている（台本の状態の事実に合う）
- r3: まだ確かめていない所の並びに、Sakka・見張り・修正ループを Claude Code 以外のエージェント（Codex・agy）では動かしていないことが書いてある
- r4: Project status の節に、道具の出す文（`daihon`・`kantoku`・`sakka` の出力と、Sakka のスキルの文）はほとんどが日本語であることが、一文で書いてある
- r5: Project status のいまの 2 文（まだ若いプロジェクトであること、確かめ済みの所とまだの所があること）と、進み具合を見るコードブロックは残す
- r6: Gekidan の `README.md` の Quick start の節のすぐ次に、自分のプロジェクトで使い始める節があり、コマンドは 1 つのコードブロックに 5 行以内（空行と注釈を除く）で、道具を PATH に入れる行（`scripts/tools-dir.sh` を使う）のあとに、Sakka を入れる・台本を書く・見張る・ページを見る、の順に並ぶ。`sudo`・決まった置き場所（`~/Gekidan`・`$HOME/Gekidan`）・モデルの鍵は出てこない
- r7: その節に、要るエージェントの CLI（既定は Claude Code の `claude`）と、Codex・agy に替える口（Sakka の `--target`・`--agent`、見張りの `KANTOKU_STRONG_MODEL`）と、人が自分で行うこと（ペルソナの承認 `daihon approve persona`、人の確認）が書いてあり、人が対話で台本を書く所と、Claude Code 以外のエージェントは、まだ確かめていないことが書いてある
- r8: その節のコマンドを上から順に打つと、台本の無い空のプロジェクトに Sakka のスキルが入り、形式チェックの通る台本ができて台本の変更が commit され、見張りが台本を見つけて 1 回走り、進み具合のページが出る
- r9: `README.ja.md` にも同じ 2 つ（いまの段階の 2 つの並び、自分のプロジェクトで使い始める節）が、`README.md` と同じコマンドと同じ名前で書いてある

## ステップ

### Step 1: Project status に、使い込んだ所とまだの所を具体的に書く
- [auto] s1-c1: リポジトリのルートで `README.md` の `## Project status` の節（次の `## ` 見出しの手前まで）を読む → 節の最初のコードブロックに `daihon status` の行があり、節に `docs/daihon/` が書いてある。コードブロックの外に、`- ` で始まる箇条書きの並び（空行か文で区切られたひとまとまり。入れ子の項目は数えない）がちょうど 2 つあり、どちらも 2〜3 項目で、どの項目にもインラインコードが 1 つ以上ある。2 つ目の並びに `codex` と `agy` がどちらもインラインコードとして出ている。節のコードブロックの外に `Japanese` の語がある（言い回しでは探さず、並びの形とコードの名前で見る）
  - covers: r1, r3, r4, r5
  - title: Project status に、使い込んだ所とまだの所が 2〜3 項目ずつ具体的に並ぶ
- [auto] s1-c2: 続けて、s1-c1 の 1 つ目の並びのインラインコードのうち、`docs/daihon/scenarios.md` の `## シナリオ` にあるシナリオの id と同じものを集め、リポジトリのルートで `daihon status --json` を実行する → 集めた id が 1 つ以上あり、どれも `daihon status --json` で状態が `passed`。2 つ目の並びに出てくる id の状態は問わない
  - covers: r2
  - title: 使い込んだと書いたシナリオが、どれも台本で通っている

### Step 2: Quick start の次に、自分のプロジェクトで使い始める節
- [auto] s2-c1: リポジトリのルートで `README.md` を読み、`## Quick start` の次の `## ` 見出しの節を読む → その見出しは `Quick start` で始まらない。節のコマンドのコードブロックは 1 つで、空行と `#` で始まる注釈を除いて 5 行以内。`scripts/tools-dir.sh` を含む `PATH` の行があり、そのあとに `sakka install`（`--target claude` つき）・`sakka write`・`kantoku watch`・`daihon view` で始まる行がこの順にある。`sudo`・`~/Gekidan`・`$HOME/Gekidan`・`ANTHROPIC`・`OPENAI` は節のどこにも無い。節のコードブロックの外に、`claude`・`codex`・`agy`・`--agent`・`KANTOKU_STRONG_MODEL`・`daihon approve persona`・`write-script` がどれもインラインコードとして出ている（言い回しでは探さず、コードの名前で見る）
  - covers: r6, r7
  - title: Quick start の次に、自分のプロジェクトで使い始める数行の節がある
- [auto] s2-c2: リポジトリのルートで、前の作業用フォルダ `.tmp/own-project/` を消してから、その下に空の git のフォルダ `app` を作り（`git init -q`。commit の名義は `app` の中だけで設定する）、同じ `.tmp/own-project/` の下に、呼ばれたら記録ファイルに 1 行足して終了コード 1 で終わるにせの `claude`・`codex`・`agy` と、台本ディレクトリに仕様・ペルソナ 1 人・シナリオ 1 本（id `hello-own`。自動の確認 1 つの詳細つき）を書くにせのエージェントを作る。PATH の先頭ににせの 3 つ、その次にリポジトリのルートの `.tools/bin` を置き、`SAKKA_AGENT_CMD` をにせのエージェントに、`KANTOKU_STRONG_MODEL` を `none` にして、s2-c1 の節のコマンドのうち PATH の行を除いた残りを `app` の中で上から順に打つ（`daihon view` の行は、待ち受けを始めずに `daihon view --out .tmp/own-project/page.html` に当たる形で書き出すものに置き換える） → `app/.claude/skills/sakka/SKILL.md` ができる。`sakka write` のあと `app` で `daihon validate` を打つとエラー 0 件で、`git log` の最新の commit が変えたファイルは台本ディレクトリの中と `.daihon.toml` だけ（`.claude/` は含まない）。見張りが最後まで走り、出力に `hello-own/` が出る。`.tmp/own-project/page.html` ができていて `hello-own` を含む。にせの `claude`・`codex`・`agy` の記録ファイルは空
  - covers: r8
  - title: 空のプロジェクトで節のコマンドを打つと、台本ができ、見張りが走り、ページが出る

### Step 3: 日本語の README にも同じことを書く
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → `README.ja.md` の `## Quick start` の次の `## ` 見出しの節のコードブロックが、`README.md` の同じ位置の節のコードブロックと、空白に続く `#` から行末までの注釈と行末の空白を除いて、同じ行の並び。`README.ja.md` の `## いまの段階` の節にも、コードブロックの外に箇条書きの並びが 2 つあり、項目の数とインラインコードの名前の集まりが、`README.md` の `## Project status` の 2 つの並びと、それぞれ同じ
  - covers: r9
  - title: 日本語の README にも、同じコマンドと同じ名前で書いてある

## メモ
- 2026-12-04（夕）: オーナーの 12/4 15 時ごろの答えから足した（とりまとめ役の依頼）。オーナーの言葉:
  - 「お勧めどおり、Project status に 1 文足してください。あわせて、「確かめ済みの所と、まだの所がある」だけでなく、実際に使い込んだ所と、まだ確かめていない所（Sakka を Claude Code 以外で確かめていないなら、それも）を、それぞれ 2〜3 行で具体的に書いてください。中身は台本の状態の事実に合わせてください。出力の英語化は Issue に。」（「1 文」は、道具の出す文が日本語だけ、という文。r4）
  - 「Gekidan の README に、Quick start の次の節「自分のプロジェクトで使い始める」を足してください。Sakka を入れる、台本を書く、見張る、ページを見る、までを数行のコマンドで書き、必要なエージェントの CLI も書きます。いまは各リポジトリの README に分かれていて、Quick start のあとに何をすればよいかが 1 か所で読めません。dev を main に入れるのは待たなくて構いませんが、案内の前に入れたいです。」
- 1 本にまとめた理由（Sakka の判断。入れ方は任せる、とのとりまとめ役の依頼）: どちらも Gekidan の README を直すので、修正ループ 1 本で作れるようにした（オーナー）。readme-english は全部のチェックが通っているので、そこに足さず（足すと「通った」でなくなる）、定義も変えずに、新しい行にした。readme-english の r6（若いプロジェクトで、確かめ済みの所とまだの所がある）はそのまま残り、この行がそれを具体的にする。
- 書く中身の材料（とりまとめ役が 12/4 15:30 に確かめた事実。README には台本の状態に合わせて書く）:
  - 使い込んだ所（12/2 の夜から 12/4 まで、Gekidan 自身の開発で）: macOS で、エージェントは Claude Code だけ。見張り（初めてのチェックを強いモデルが確かめて再実行用スクリプトを残し、2 回目からモデルなしで再実行）を 226 個のチェックで回した（`watch-once`・`watch-rerun`・`script-lint`・`watch-while-editing`）。修正ループ `kantoku fix` を 20 本あまり回し、毎回最後の判定に従った（`recheck-before-merge`・`rerun-before-done`・`fix-stop-on-script`）。Gekidan の台本への書き込みは全部 Sakka（非対話の 1 回きりの呼び出し。`sakka-auto-commit`）。`daihon status`・`daihon validate`・`daihon view --serve` のページで、別の Mac のブラウザから人の確認・承認・先行調査の判断を記録した（`browser-view`・`view-choices-undo`・`real-check-once`）。3 つの道具のビルドとテストと Quick start は GitHub Actions の Linux で通っている（`quick-start-ci`）。
  - まだ確かめていない所: Codex と agy（`sakka install --target codex|agy`・`--agent codex|agy` の口はあるが動かしていない。agy の起動コマンドは仮）。人が対話で新しいプロダクトの台本を一から書く使い方（`write-script`）。Linux の実機での見張り（`watch-on-linux`）。通し稽古（Yakusha。`rehearsal`）はどのシナリオでもまだ走らせていない。デスクトップのアプリで台本を見る画面（`app-view`）、判定モデル（`judge-select`）。
  - 道具の出す文: `daihon`・`kantoku`・`sakka` の出力と Sakka のスキルの文は、ほとんどが日本語（`kantoku --help` は英語、`daihon --help` と `sakka --help` は日本語）。英語にすることは Issue に積む（オーナー。この台本には書かない）。
  - 自分のプロジェクトで使い始める流れ: 道具の置き場は `scripts/tools-dir.sh` が絶対パスで出すので、`export PATH="$(<clone>/scripts/tools-dir.sh):$PATH"` で PATH に入れる。`sakka install --target claude --root .` で `.claude/skills/sakka/` に入る（`--target codex`・`--target agy` は `.agents/skills/sakka/`）。`sakka write --root .` は台本が無ければ作り、既定では Claude Code を対話で起動し（`--agent codex|agy` か `SAKKA_AGENT` で替える）、終わると形式チェックと今回の差分を出して台本の変更を commit する。`kantoku watch --root . --once` は、初めてのチェックを強いモデル（`KANTOKU_STRONG_MODEL`、既定は `claude`）が確かめ、2 回目からはモデルなしで再実行する。ペルソナの承認は `daihon approve persona <id>`、人の確認は `daihon check` か、`daihon view --serve`（127.0.0.1 の 8787）のページのボタン。修正ループは `kantoku fix --root . --scenario <id>`（`--worker`）。
- r5 で今の 2 文を残すのは、readme-english の s3-c2 の再実行用スクリプトが、今の英語の言い回し（若いプロジェクト、確かめ済み・まだの所）を探しているため。文を変えると readme-english が落ち、この行の修正ループの最後の見張り直しで判定が「merge しない」になる。
- ほかのシナリオのチェックとぶつからないように（とりまとめ役が確かめた事実）:
  - 英語の `README.md` のコードブロックの外に、ひらがなとカタカナを書かない（readme-english の s1-c1）。節のコマンドのサブコマンドは今の道具に有るものだけにする（readme-english の s2-c1）。
  - Gekidan の CI（`.github/workflows/quick-start.yml`）と quick-start の s1-c1 は、`Quick start` で始まる見出しから、同じか上の階層の次の見出しまでを Quick start の節として読む。新しい節は `## ` の見出しにし、見出しを `Quick start` で始めない。Quick start の節の見出しとコードブロックは変えない。
- 確認の作り方（とりまとめ役の代理回答に沿った Sakka の判断）:
  - 言い回しを探さず、並びの形・インラインコードの名前・シナリオの id・コマンドの並びで見る（今日の readme-english の詰まりから）。`Japanese` の語だけは、英語の README で一文があることを見る目印として使う。
  - 台本の状態との突き合わせは、使い込んだと書いたシナリオが通っていること（片方向、s1-c2）にとどめた。まだ確かめていないと書いたシナリオがあとで通っても、このチェックは落ちない（そのときは README を直す。発見として渡してもらう）。
  - s2-c2 は本物のモデルを呼ばない（決まり）。`SAKKA_AGENT_CMD` と `KANTOKU_STRONG_MODEL=none` で差し込み、にせの `claude`・`codex`・`agy` の記録が空であることで確かめる。にせのエージェントにどの引数が渡るかと、台本をどう書くかは作る側に任せる。見張りがふだんの Kantoku のデータベースや設定に書く作りなら、作業用フォルダの下に向ける。
  - 道具は、リポジトリのルートの `.tools/bin`（作業中のコードをビルドしたもの）を使う。文には `~/Gekidan` を書かず、ルートからの場所で書いた（own-script-anywhere の向き）。
  - 「数行」は quick-start と同じく 5 行以内にした（オーナーの仮決め）。PATH・Sakka を入れる・台本を書く・見張る・ページを見るで 5 行になる。承認と人の確認は、コードブロックの外の文にインラインコードで書く。
- 人が対話で台本を書く所（`write-script`）と、Claude Code 以外のエージェント（先行調査 agent-skill-load と `sakka-in-agent`）は、この行では確かめず、README に「まだ確かめていない」と書く形にした。どちらも公開のあとに確かめる。
- リスクフラグの条件にはどれも当たらない（手元のファイルを読み、手元の道具をにせのエージェントで動かすだけ。エージェントの CLI はモデルの口で、`third-party-app` に数えない。write-script と同じ扱い。5 行は速さや容量の目標ではないので `numeric-target` も立てない）。P1 は、公開の案内の前に要り、OSS として来た人が Quick start の次に読む所になるため（Sakka の案）。
