---
id: sakka-agent-mark
---

## 概要
「人の確認と承認は、人が自分で記録する。エージェントには記録できない」は、この道具の約束の芯にある。Kantoku の修正ループは開発役のプロセスにエージェントの目印を付けていて、目印のある所から打った人の記録は Daihon が断る。ところが Sakka は、自分が起動するエージェント（台本を書く対話、相談、1 行足す案）に目印を付けていない。そのため、Sakka を対話なしで回したときに、エージェントが人の確認や承認のコマンドを打つと、人が記録したのと同じ形で残ってしまう（GitHub の Issue #60）。
この行では、Sakka がエージェントを起動するどの口でも目印を付け、Sakka のエージェントからの人の記録が断られるようにする。人が自分の端末で記録することは、これまでどおりできる。v0.1.1 の前に入れる（オーナー）。

## 要件
- r1: Sakka がエージェントを起動するどの口（`sakka write`・`sakka consult`・`sakka add`。`SAKKA_AGENT_CMD`・`SAKKA_AGENT_ONESHOT_CMD` で差し替えたコマンドも）でも、起動したプロセスの環境に、エージェントの目印 `DAIHON_AGENT` が空でない値で付いている
- r2: 親の環境に目印が無いとき、値は `sakka-agent`（仮決め）。親の環境にもう空でない目印があるときは、上書きせずにその値のまま渡す（誰が始めたかが残るように）
- r3: そのため、Sakka が起動したエージェントが `daihon check`・`daihon approve` を打つと断られ、台本の `state/` も人の記録の控えも変わらない。断るのはいまの Daihon の作りのままで行う（Daihon は変えない）
- r4: Sakka の README（英語と日本語）の、起動したプロセスに渡す環境変数を書いた所に `DAIHON_AGENT`（値 `sakka-agent`）があり、そのため Sakka が起動したエージェントからの `daihon check`・`daihon approve` は断られ、人の記録は人が自分の端末で打つ、と分かる
- r5: スキル（`SKILL.md`）の、承認や結果の記録をユーザーに案内する所（1 章）と、締めのペルソナの承認の案内（7 章の 4）に、エージェントの中ではなく自分の端末で打ってもらう、と書いてある

## ステップ

### Step 1: どの口でも目印が付く
- [auto] s1-c1: 始めに環境変数 `DAIHON_AGENT` が空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで `ROOT=$(pwd); W=$ROOT/.tmp/try-sakka-mark; rm -rf "$W" && mkdir -p "$W" && cp -R "$ROOT/Daihon/examples/v2" "$W/app" && cd "$W/app" && git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base` のあと、受け取った環境変数 `DAIHON_AGENT` の値を `$W` の下のファイルに 1 行足すだけの偽のエージェントを `SAKKA_AGENT_CMD` に入れて、`PATH="$ROOT/.tools/bin:$PATH"` で `sakka write --root . --no-commit` と `sakka consult --spike notify-permission --root . --no-commit` を 1 回ずつ実行する → 偽のエージェントが 2 回とも起動していて、書かれた値は 2 つとも `sakka-agent`
  - covers: r1, r2
  - title: 対話と相談で起動するエージェントに、Sakka の目印が付く
- [auto] s1-c2: 始めに環境変数 `DAIHON_AGENT` が空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、s1-c1 と同じ準備を `W=$ROOT/.tmp/try-sakka-mark-add` で行い、同じ偽のエージェントを `SAKKA_AGENT_ONESHOT_CMD` に入れて `sakka add "終わったセッションを片づける" --yes --no-commit --root .` を実行する（終了コードは問わない）→ 偽のエージェントが起動していて、書かれた値が `sakka-agent`
  - covers: r1, r2
  - title: 1 行足す案のために起動するエージェントにも、目印が付く
- [auto] s1-c3: 目印の無いシェルで、s1-c1 と同じ準備を `W=$ROOT/.tmp/try-sakka-mark-outer` で行い、同じ偽のエージェントで `DAIHON_AGENT=outer-test sakka write --root . --no-commit` を実行する → 書かれた値が `outer-test`
  - covers: r2
  - title: 親にもう目印があるときは、その値のまま渡る

### Step 2: Sakka のエージェントからは人の記録にならない
- [auto] s2-c1: 始めに環境変数 `DAIHON_AGENT` が空でないかを確かめ、空でなければ、目印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、s1-c1 と同じ準備を `W=$ROOT/.tmp/try-sakka-refuse` で行い、`daihon/state/` の下を `$W/state-before` に写し、git の管理フォルダの `daihon/human-records.log` の行数（無ければ 0）を控えてから、偽の Sakka を `SAKKA_AGENT_CMD="sh -c 'daihon check done-notify s2-c2 --pass --device test-display; echo \$? > ../check.code; daihon approve persona two-machine-dev; echo \$? > ../approve.code'"` にして `sakka write --root . --no-commit > "$W/out.txt" 2>&1` を実行する → `check.code` と `approve.code` がどちらも `0` でなく、`out.txt` に `DAIHON_AGENT` を含む行がある。`daihon/state/` の下は `$W/state-before` と中身が同じで（`diff -r` で差が無い）、`daihon/human-records.log` の行数は控えと同じ。`out.txt` に「人の記録が対話のあいだにありました」を含む行は無い
  - covers: r3
  - title: Sakka のエージェントが打った人の確認と承認は、断られて何も残らない

### Step 3: README とスキルの案内
- [auto] s3-c1: リポジトリのルートで `Sakka/README.md` と `Sakka/README.ja.md` を読み、`SAKKA_PROMPT_FILE` を含む行のある段落（空行で区切られたまとまり）を取る → どちらの段落にも `DAIHON_AGENT` と `sakka-agent` と `daihon check` と `daihon approve` がある
  - covers: r4
  - title: README に、エージェントに目印が付き、人の記録は断られることが書いてある
- [auto] s3-c2: リポジトリのルートで `Sakka/skills/sakka/SKILL.md` を読む → `## 1.` で始まる見出しの節の中の、`daihon approve persona <id>` を含む行に「自分の端末」があり、`## 7.` で始まる見出しの節の中の、`4.` で始まる行にも「自分の端末」がある
  - covers: r5
  - title: スキルが、人の記録のコマンドは自分の端末で打ってもらうと案内する

## メモ
- 2026-12-06: GitHub の Issue #60 から書いた（とりまとめ役の依頼）。オーナーの言葉（12/6 朝）:「#60 を直す。sakka write などで Sakka が起動するエージェントに目印を付け、そのエージェントが daihon check・daihon approve を打っても人の記録にならないようにする。「人の確認はエージェントには記録できない」は約束の芯なので、v0.1.1 に入れたいです。」
- 目印を付ける範囲は、Sakka がエージェントを起動する 2 つの口（対話の `write`・`consult` と、1 回きりの `add`）の両方（とりまとめ役の代理回答どおり）。どちらも同じ関数でコマンドを組むので、そこで付ける作りが見込める（作り方は縛らない）。`consult` は `write` と同じ口なので s1-c1 で一緒に見る。
- 仮決め（オーナーに確かめる。聞きたかったこと）: 値は `sakka-agent`（Kantoku の `kantoku-developer` と並ぶ形）。親にもう目印があるときは上書きしない（Kantoku の開発役が `sakka` を打ったときなどに、誰が始めたかが残るため）。覆すときは r2 と s1-c1・s1-c2・s1-c3 の値を直す。
- `SAKKA_AGENT_CMD` の決まり（テンプレートの書き方、`{prompt}` などの差し込み）は変えない（オーナー「SAKKA_AGENT_CMD の決まりは、変えないでください」）。足すのは起動したプロセスの環境変数 1 つだけ。
- Daihon は変えない（とりまとめ役のお勧めどおり）。断りの文の「開発役（エージェント）からは」は Sakka のエージェントには少し合わないが、#60 の芯は記録されないことで、いまの Daihon で断れる。s2-c1 は文の言い回しを見ず、`DAIHON_AGENT` を含む行で見る（あとで文を直しても落ちないように）。言い回しは聞きたかったことに出した。
- 開発役への注意: Sakka は `daihon-core` を GitHub の Daihon の決まった commit から取る。目印の名前（`DAIHON_AGENT`）は、いまの固定の commit の `daihon-core` にもう定数としてある（とりまとめ役が確かめた事実）ので、Sakka の中だけで直せる見込み。
- s1-c1・s1-c2・s2-c1 は、目印の無いシェルで打つことが前提。打つ環境にもう目印があると、偽のエージェントに親の目印が渡って、正しく直しても値が `sakka-agent` にならない。そのときは「この環境では確かめられない」（終了コード 77）として、目印を外して打たない（目印を外す書き方をチェックに書かないため）。見張りの再実行用スクリプトには、Kantoku が目印を付けない（Kantoku の README）。s1-c3 は親の目印を自分で付けて打つので、どの環境でも打てる。
- 2026-12-06（昼）: 上の決まりを、メモでなく s1-c1・s1-c2・s2-c1 の文の書き出しに入れた。同じ書き出しだった write-close-and-allow の 3 つで、見張りの強いモデルが再実行用スクリプトの先頭に `unset DAIHON_AGENT` を書いていたため（とりまとめ役が確かめた事実）。期待は変えていない。s1-c3 は変えていない。
- s1-c1・s1-c2・s2-c1 は、直す前の Sakka では落ちる（目印が渡らず、値が空。s2-c1 では記録が残る）。s1-c3 は直す前でも通る（親の目印がそのまま引き継がれるため。上書きしない決まりを守るためのチェック）。
- s1-c2 の `sakka add` は、偽のエージェントが案を出さないので形式チェックで止まり、終了コードが 0 にならないことがある。見るのは、起動したエージェントに目印が付いていたかだけ。
- s2-c1 の `human-records.log` は、Daihon の人の口が記録のたびに 1 行足す控え（write-close-and-allow のメモ）。写しの git の管理フォルダ（`.git/daihon/human-records.log`）にある。
- 目印の無い別のプロセス（人が自分の端末で打つ形）からの記録が、これまでどおり記録されて締めに「人の記録」と出ることは、write-close-and-allow の s1-c1・s1-c2・s2-c2 で見る（この回で、その 3 つを目印の無い裏のシェルで記録する形に直した）。修正ループの最後の見張り直しで台本全体が見張られるので、ここには同じチェックを置かない。
- スキルの案内（r5）は、Sakka の判断で入れた。とりまとめ役の見立てでは、エージェントの画面の中から人が打つコマンドも、エージェントの環境で走るので断られる（確かめてはいない）。オーナーが断られて迷わないように、案内の時点で「自分の端末で」と添える。1 章と 7 章の 4 の文は、write-close-and-allow の s3-c2（2 章と 7 章のインラインコードを集める）と skill-ask-example のチェックに触らないよう、新しいインラインコードを足さずに言葉だけ足す。
- README の英語の文には、コードブロックの外にひらがなとカタカナを書かない（readme-english の s1-c1）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、子のプロセスに環境変数を 1 つ渡すだけ。Kantoku の開発役で同じことをしている）。P1 はオーナーの名指しで、v0.1.1 の前に入れるため。after は付けない（オーナーの指示）。
- 2026-12-06（11:30 のあと）: 修正ループが開発役の「原因は台本」の報告で止まった（発見 `f-20261206-sakka-agent-mark-stuck-1`）。s2-c1 の最後の「「人の記録」を含む行は無い」が、Daihon の断りの文そのもの（「…人の記録はできません（環境変数 DAIHON_AGENT=… が付いています）…」。期待している `DAIHON_AGENT` の行と同じ 1 行）にも当たり、Daihon を変えない（r3）かぎり通らなかった（とりまとめ役が確かめた事実）。狙いは `sakka write` の締めの知らせが出ないことなので、その知らせの書き出し「人の記録が対話のあいだにありました」で見るように直した（とりまとめ役の代理回答どおり）。ほかの期待と、ほかの 5 つのチェックは変えていない。

## 変更の要約
- 2026-12-06: Sakka が起動するエージェントの目印と、人の記録が断られる確かめを書いた
- 2026-12-06: 目印のある環境では目印を外さずに打たずに終わると、3 つの確認の文に書いた
- 2026-12-06: 断りの文に当たらないよう、締めの知らせが出ないことを知らせの文で見るように直した
