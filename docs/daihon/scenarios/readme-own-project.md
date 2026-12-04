---
id: readme-own-project
---

## 概要
Gekidan の README を読んだ人が、どこまで実際に使い込まれていて、どこがまだ確かめられていないかを具体的に知り、Quick start で見本を見張ったあと、自分のプロジェクトで何をすればよいかを 1 か所で読めるようにする。
今は、確かめ済みの範囲は「確かめ済みの所と、まだの所がある」という 1 文だけで、Quick start のあとに何をすればよいかは各リポジトリの README に分かれていて、1 か所で読めない（オーナー）。
道具の出す文がほとんど日本語であることも、公開のときにはっきり伝える。公開を案内する前に作る（オーナー）。
見張って落ちたあとに何をすれば作らせられるかも、同じ節で読めるようにする。まだ確かめていない所は、オーナーが空のプロジェクトで手で通した事実と、Gekidan 自身の台本のチェックとしては未検証であることを、書き分ける（オーナー）。

## 要件
- r1: Gekidan の `README.md` の Project status の節に、実際に使い込んだ所の並びと、まだ確かめていない所の並びが、この順に箇条書きで 1 つずつあり、どちらも 2〜3 項目で、どの項目にも道具・コマンド・シナリオの id のような具体的な名前がコードとして出ている
- r2: 使い込んだ所の並びに出てくるシナリオの id は 1 つ以上あり、どれも Gekidan 自身の台本で通っている（台本の状態の事実に合う）
- r3: まだ確かめていない所の並びに、Sakka・見張り・修正ループを Claude Code 以外のエージェント（Codex・agy）では動かしていないことが書いてある
- r4: Project status の節に、道具の出す文（`daihon`・`kantoku`・`sakka` の出力と、Sakka のスキルの文）はほとんどが日本語であることが、一文で書いてある
- r5: Project status のいまの 2 文（まだ若いプロジェクトであること、確かめ済みの所とまだの所があること）と、進み具合を見るコードブロックは残す
- r6: Gekidan の `README.md` の Quick start の節のすぐ次に、自分のプロジェクトで使い始める節があり、コマンドは 1 つのコードブロックに 6 行以内（空行と注釈を除く）で、道具を PATH に入れる行（`scripts/tools-dir.sh` を使う）のあとに、Sakka を入れる・台本を書く・見張る・作らせる（`kantoku fix --root . --scenario <id>`）・ページを見る、の順に並ぶ。`sudo`・決まった置き場所（`~/Gekidan`・`$HOME/Gekidan`）・モデルの鍵は出てこない
- r7: その節に、要るエージェントの CLI（既定は Claude Code の `claude`）と、Codex・agy に替える口（Sakka の `--target`・`--agent`、見張りの `KANTOKU_STRONG_MODEL`）と、人が自分で行うこと（ペルソナの承認 `daihon approve persona`、人の確認）が書いてあり、Claude Code 以外のエージェントはまだ確かめていないことが書いてある
- r8: その節のコマンドを上から順に打つと、台本の無い空のプロジェクトに Sakka のスキルが入り、形式チェックの通る台本ができて台本の変更が commit され、見張りが台本を見つけて 1 回走り、進み具合のページが出る
- r9: `README.ja.md` にも同じ 2 つ（いまの段階の 2 つの並び、自分のプロジェクトで使い始める節）が、`README.md` と同じコマンドと同じ名前で書いてある
- r10: その節のコードブロックの外に、作らせる行（`kantoku fix`）について、開発役に着手させる前に確認を聞かれることと、最後に merge してよいかの判定が出ることが、1 つの項目で書いてある
- r11: Project status のまだ確かめていない所の並びと、その節の終わりの項目の両方に、人が空のプロジェクトで Sakka と対話して台本を書き、見張り、修正ループで通す所までを、macOS と Claude Code で 1 回、手で通した（2026-12-04）ことと、Gekidan 自身の台本のチェック（`write-script`・`review-changes`）としては未検証のままであることが、両方書いてある。にせのエージェントでしか通していない、という文は無い
- r12: その節の作らせる行を、見張りで落ちたあとに打つと、開発役に着手させる前に確認を聞かれ、`y` と答えると開発役が呼ばれ、出力の最後の行に判定が出る

## ステップ

### Step 1: Project status に、使い込んだ所とまだの所を具体的に書く
- [auto] s1-c1: リポジトリのルートで `README.md` の `## Project status` の節（次の `## ` 見出しの手前まで）を読む → 節の最初のコードブロックに `daihon status` の行があり、節に `docs/daihon/` が書いてある。コードブロックの外に、`- ` で始まる箇条書きの並び（空行か文で区切られたひとまとまり。入れ子の項目は数えない）がちょうど 2 つあり、どちらも 2〜3 項目で、どの項目にもインラインコードが 1 つ以上ある。2 つ目の並びに `codex` と `agy` がどちらもインラインコードとして出ている。2 つ目の並びのどれか 1 項目に、`write-script` と `review-changes` がどちらもインラインコードとして出ていて、同じ項目に `2026-12-04` の文字列と、`macOS`・`Claude Code` の語がある。節のコードブロックの外に `Japanese` の語がある（言い回しでは探さず、並びの形とコードの名前と日付で見る）
  - covers: r1, r3, r4, r5, r11
  - title: Project status に、使い込んだ所とまだの所が 2〜3 項目ずつ具体的に並ぶ
- [auto] s1-c2: 続けて、s1-c1 の 1 つ目の並びのインラインコードのうち、`docs/daihon/scenarios.md` の `## シナリオ` にあるシナリオの id と同じものを集め、リポジトリのルートで `daihon status --json` を実行する → 集めた id が 1 つ以上あり、どれも `daihon status --json` で状態が `passed`。2 つ目の並びに出てくる id の状態は問わない
  - covers: r2
  - title: 使い込んだと書いたシナリオが、どれも台本で通っている

### Step 2: Quick start の次に、自分のプロジェクトで使い始める節
- [auto] s2-c1: リポジトリのルートで `README.md` を読み、`## Quick start` の次の `## ` 見出しの節を読む → その見出しは `Quick start` で始まらない。節のコマンドのコードブロックは 1 つで、空行と `#` で始まる注釈を除いて 6 行以内。`scripts/tools-dir.sh` を含む `PATH` の行があり、そのあとに `sakka install`（`--target claude` つき）・`sakka write`・`kantoku watch`・`kantoku fix`（`--root .` と `--scenario` つき）・`daihon view` で始まる行がこの順にある。`sudo`・`~/Gekidan`・`$HOME/Gekidan`・`ANTHROPIC`・`OPENAI`・`stand-in` は節のどこにも無い。節のコードブロックの外に、`claude`・`codex`・`agy`・`--agent`・`KANTOKU_STRONG_MODEL`・`daihon approve persona`・`write-script`・`review-changes` がどれもインラインコードとして出ている。コードブロックの外の箇条書きのどれか 1 項目に `kantoku fix` と `[y/N]` がどちらもインラインコードとして出ていて、同じ項目に `merge` の語がある。箇条書きの最後の項目に `write-script` と `review-changes` がどちらもインラインコードとして出ていて、同じ項目に `2026-12-04` の文字列と、`macOS`・`Claude Code` の語がある（言い回しでは探さず、コードの名前と日付と行の並びで見る）
  - covers: r6, r7, r10, r11
  - title: Quick start の次に、自分のプロジェクトで使い始める数行の節がある
- [auto] s2-c2: リポジトリのルートで、前の作業用フォルダ `.tmp/own-project/` を消してから、その下に空の git のフォルダ `app` を作り（`git init -q`。commit の名義は `app` の中だけで設定する）、同じ `.tmp/own-project/` の下に、呼ばれたら記録ファイルに 1 行足して終了コード 1 で終わるにせの `claude`・`codex`・`agy` と、台本ディレクトリに仕様・ペルソナ 1 人・シナリオ 1 本（id `hello-own`。自動の確認 1 つの詳細つき）を書くにせのエージェントを作る。PATH の先頭ににせの 3 つ、その次にリポジトリのルートの `.tools/bin` を置き、`SAKKA_AGENT_CMD` をにせのエージェントに、`KANTOKU_STRONG_MODEL` を `none` にして、s2-c1 の節のコマンドのうち PATH の行と `kantoku fix` の行を除いた残りを `app` の中で上から順に打つ（作らせる行は s2-c3 で確かめる。`daihon view` の行は、待ち受けを始めずに `daihon view --out .tmp/own-project/page.html` に当たる形で書き出すものに置き換える） → `app/.claude/skills/sakka/SKILL.md` ができる。`sakka write` のあと `app` で `daihon validate` を打つとエラー 0 件で、`git log` の最新の commit が変えたファイルは台本ディレクトリの中と `.daihon.toml` だけ（`.claude/` は含まない）。見張りが最後まで走り、出力に `hello-own/` が出る。`.tmp/own-project/page.html` ができていて `hello-own` を含む。にせの `claude`・`codex`・`agy` の記録ファイルは空
  - covers: r8
  - title: 空のプロジェクトで節のコマンドを打つと、台本ができ、見張りが走り、ページが出る
- [auto] s2-c3: リポジトリのルートで、前の作業用フォルダ `.tmp/own-project-fix/` を消してから、その下に s2-c2 と同じ形で、空の git のフォルダ `app`、にせの `claude`・`codex`・`agy`、台本を書くにせのエージェントを作る（台本のシナリオは id `hello-own` の 1 本で、自動の確認 1 つは「`bin/hello` を実行すると `hello` と出る」を見るもの）。加えて、呼ばれたら記録ファイルに 1 行足し、`app/bin/hello`（実行すると `hello` と出す）を作って終了コード 0 で終わるにせの開発役を作る。PATH と `SAKKA_AGENT_CMD` は s2-c2 と同じにし、`KANTOKU_WORKER` をにせの開発役（`cmd:…`）に、`KANTOKU_STRONG_MODEL` を `none` かにせの強いモデル（`cmd:…`）にして、s2-c1 の節のコマンドを `app` の中で `kantoku fix` の行まで上から順に打つ（`kantoku fix` の行は `<id>` を `hello-own` に置き換え、標準入力に `y` を渡す） → `kantoku fix` の出力（標準出力か標準エラー）に `[y/N]` が出る。にせの開発役の記録ファイルが 1 行以上で、`app/bin/hello` ができている。`kantoku fix` の標準出力の最後の空でない行が `判定: ` で始まる。にせの `claude`・`codex`・`agy` の記録ファイルは空
  - covers: r12
  - title: 見張りで落ちたあと作らせる行を打つと、確認を聞かれ、開発役が呼ばれ、最後に判定が出る

### Step 3: 日本語の README にも同じことを書く
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → `README.ja.md` の `## Quick start` の次の `## ` 見出しの節のコードブロックが、`README.md` の同じ位置の節のコードブロックと、空白に続く `#` から行末までの注釈と行末の空白を除いて、同じ行の並び。`README.ja.md` の `## いまの段階` の節にも、コードブロックの外に箇条書きの並びが 2 つあり、項目の数とインラインコードの名前の集まりが、`README.md` の `## Project status` の 2 つの並びと、それぞれ同じ。`README.ja.md` の `## Quick start` の次の節のコードブロックの外のインラインコードの名前の集まりが、`README.md` の同じ位置の節のものと同じで、その節の箇条書きの最後の項目に `2026-12-04` の文字列がある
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
- 2026-12-04（夜）: オーナーの 12/4 21 時ごろの言葉から直した（とりまとめ役の依頼）。オーナーの言葉:
  - 「README を上から、Air で初めての人としてやってみました。新しく clone して、本物の Claude Code で通しています。結果は、全部通りました。」
  - 「自分のプロジェクト（空のリポジトリ。題材は「2 つの整数を足す add コマンド」）: sakka install --target claude、sakka write: 質問 2 つで台本ができました（シナリオ 1 本、自動の確認 4 つ）。形式チェックは 0 件で、空のリポジトリへの最初の commit も通りました。daihon approve persona: 通りました。kantoku watch --once: 強いモデルが 4 つとも確かめ、「落ちた 4」でした（add が無いので正しい結果）。kantoku fix --root . --scenario add-two-integers: 試行 1 回で開発役が bin/add を作り、4 つとも通って、判定は「merge してよい」でした。ページも開けました。」
  - 「1. 「自分のプロジェクトで使い始める」に、作らせる一歩を足してください（kantoku fix --root . --scenario <id>。確認を聞かれること、最後に判定が出ることも 1 行で）。見張って落ちたあとに何を打つかが、いまの節にはありません。」
  - 「2. 「まだ確かめていない所」の書き方を、事実に合わせて直してください。空のプロジェクトで、人が Sakka と対話して台本を書き、見張り、修正ループで通す所までを、オーナーが macOS と Claude Code で 1 回通しました（12/4）。Gekidan 自身の台本のチェックとしては未検証のまま、という書き分けでお願いします。」
- 今回の直し方（とりまとめ役の代理回答に沿った Sakka の判断）:
  - コードブロックは 1 つのまま 6 行以内に広げた（PATH・Sakka を入れる・台本を書く・見張る・作らせる・ページを見る。オーナーが打った順で、ページは前回の仮決めどおり最後）。上の「5 行以内」は、この日の夜に 6 行以内へ改めた（オーナーの仮決めを広げたので、締めで確かめる）。
  - 作らせる行は `kantoku fix --root . --scenario <id>`（`<id>` は置き換える印。`--root` は `kantoku fix` では省けない）。`--yes` は付けない（オーナーの書いたとおり。確認を聞かれることを説明の項目に書く）。説明の項目は、`kantoku fix`・`[y/N]` のコードと `merge` の語で見る（`[y/N]` は道具が聞くときに出す印。英語の README のコードブロックの外にひらがなとカタカナを書かない決まりがあるので、判定の行の文そのもの（`判定: merge してよい`）は英語の README には写さず、merge してよいかの判定が出る、と英語で書く想定）。
  - 書き分けは、言い回しでなく `write-script`・`review-changes` のコードと `2026-12-04` の日付の形と、`macOS`・`Claude Code` の語で見る。Project status では、いまの 1 項目め（`write-script` と `review-changes` が通っていない、という項目）を書き分けた項目に書き直す想定（並びは 2〜3 項目のまま）。節の終わりの項目の「にせのエージェントでしか通していない」文は消す。いまの英語の README の言い回しから、`stand-in` の語が節に無いことで見る。
  - オーナーの今回の確認は、Gekidan 自身の台本のチェックの記録ではない（エージェントは `by: human` で記録しない決まり。オーナーが通したのも別のプロジェクトの台本）。だから `write-script`・`review-changes` は未検証のまま書き、使い込んだ所の並び（s1-c2 で通っていることを見る）には入れない。
  - 英語の README でのオーナーの呼び方は、とりまとめ役の読みどおり「the maintainer」を仮に勧める（人の名前は書かない）。チェックでは呼び方を見ない。
  - 作らせる行の確かめは s2-c2 に入れず、別のチェック s2-c3 に分けた。理由: にせのエージェントだけで `kantoku fix` を判定の行まで走らせられるかは、まだ誰も確かめていない（Kantoku のテストは `cmd:` の開発役と `--no-model` で回している）。s2-c2 に入れると、作らせる所で詰まったときに、いま通っている「台本ができ、見張りが走り、ページが出る」の確かめまで落ちる。分ければ、詰まりが作らせる所だけに出る。節のコマンドを上から打つ形は s2-c3 で保つ（`kantoku fix` の行まで上から打つ）。README の行に `--yes` が無いので、標準入力に `y` を渡す。
  - s2-c3 の判定は、`判定: ` で始まることだけを見る（merge してよい・しないのどちらでもよい）。README が約束するのは「最後に判定が出る」ことで、にせの強いモデルでどちらになるかは作りに依るため。強いモデルを `none` にするか、にせのもの（`cmd:…`）にするかと、にせの開発役・強いモデルにどの引数が渡るかは作る側に任せる。にせのものだけでは判定の行まで届かないと分かったら、自分で合わせずに詰まりとして報告してもらい、相談する（時間の上限に収まらないときも同じ）。
  - 修正ループが commit も push もせず、開発役が作ったファイルが commit されないまま残ることを知らせる 1 行は、オーナーが Issue に積むと決めたので、この台本には入れない。

## 変更の要約
- 2026-12-04: 作らせる一歩の行と説明を足し、まだの所を手で通した事実と書き分けた
