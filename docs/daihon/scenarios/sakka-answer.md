---
id: sakka-answer
---

## 概要
sakka-in-agent で Sakka を 1 回回すと、書けた分と聞きたかったことが返る。この行では、その質問に答えを渡すと、前の問答を踏まえて台本の続きが書かれるようにする。
続けるときは、エージェントの CLI の会話を続ける機能に頼らず、問答の記録（依頼、前の質問、答え）と今の台本を材料に、新しく 1 回回す（オーナーの答え Q27）。答えには、だれの答えか（本人か、代理か）を持たせ、台本のメモでも区別できるようにする。答えていない質問は残り、質問が全部なくなったことが決まった形で分かる（あとで作る入口が、順番待ちに入れてよいかを決める材料になる）。

## 要件
- r1: `sakka answer <答えのファイル> --session <問答の id>` で、答えた質問と答えを問答の記録に足し、新しく 1 回だけエージェントを起動して台本の続きを書かせる。起動の口・目印・形式チェック・commit・`--json` の出力の形は `sakka brief` と同じ（sakka-in-agent の r5〜r8）
- r2: 答えのファイルは JSON で、`answers` の配列に、1 つずつ `id`（質問の id）・`answer`（`yes`＝はい／`no`＝いいえ／`other`＝別の形）・`text`（文。`other` のときは必須）・`by`（`owner`＝本人／`proxy`＝代理）を持つ
- r3: プロンプトには、前の依頼の本文、前に出した質問の全部、今回の答え（だれの答えかつき）、答えていない質問、今の台本の要約が入る。代理の答えには、プロンプトの中で代理と分かる印（`代理`）が付き、本人の答えには付かない
- r4: エージェントの会話を続ける機能（Claude Code の `--resume`・`--continue` など）を使わない
- r5: 出力の `questions` には、答えていない前の質問（前と同じ id と問い）と、今回エージェントが出した新しい質問（前の id と重ならない id）だけが出る。答えた質問は出ない。質問が残らなければ `questions` は空の配列になる
- r6: `sakka sessions` に、答えた質問は残らず、残っている質問だけが出る。答えも問答の記録（実行時ディレクトリの下。git に入れない）に残る
- r7: 答えのファイルに、その問答に無い id・もう答えた id・形の合わない答え（`answer` が 3 つのどれでもない、`other` に `text` が無い、`by` が 2 つのどれでもない）があれば、エージェントを起動せず、何も書き換えずに、その id か理由を出して 0 でない終了コードで終わる。無い問答の id を渡したときも同じ
- r8: Sakka のスキルの、依頼や答えを台本のメモに写す決まりに、本人の答えと代理の答えを書き分けることがある
- r9: Sakka の README（英語と日本語）に、`sakka answer` と答えのファイルの形が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 答えを渡すと続きが書かれる
- [auto] s1-c1: リポジトリのルートで、sakka-in-agent の s1-c1 と同じ準備・依頼のファイル・代役で `sakka brief` を `--json > "$W/out1.json"` 付きで実行し、`.session` を S、`.questions[0].id` を Q1、`.questions[1].id` を Q2 とする。次に、代役を「`$SAKKA_PROMPT_FILE` を `$W/prompt2.txt` に写し、起動のたびに `$W/calls2` に 1 行足し、一覧の `### セッション` の行の直後に ``- `session-tag` [P3] @solo-dev: セッションにタグを付けて探す`` を足し、`sakka-questions` の囲みで `question` が `タグの色を選べるようにしますか？` の 1 つを出す」ものに替え、答えのファイル `$W/answers.json` に Q1 への答え（`answer` が `other`、`text` が `名前は 40 文字までにする`、`by` が `proxy`）だけを書いて、目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $W/agent2.sh" PATH="$ROOT/.tools/bin:$PATH" sakka answer "$W/answers.json" --session S --json --root . > "$W/out2.json"; echo "exit=$?"` を実行する → `exit=0`。`$W/calls2` は 1 行。`.ok` が `true`、`.changes` に `+ session-tag` で始まる要素がある。`.questions` は 2 個で、1 つは `id` が Q2 で問いが `一覧に古い名前も出しますか？`、もう 1 つは問いが `タグの色を選べるようにしますか？` で `id` が Q1 とも Q2 とも違う。Q1 の `id` の要素は無い。`$W/prompt2.txt` に `目印の依頼: rename-7d3` と `名前に使える文字を絞りますか？` と `一覧に古い名前も出しますか？` があり、`名前は 40 文字までにする` を含む行に `代理` がある
  - covers: r1, r2, r3, r5
  - title: 答えを渡すと前の問答を踏まえて続きが書かれ、答えていない質問は残る
- [auto] s1-c2: s1-c1 のあとに続けて、`$W/out2.json` に残っている 2 つの質問の両方に答えるファイル `$W/answers2.json`（どちらも `answer` が `yes`、`text` が `それで進めてください`、`by` が `owner`）を作り、代役を「`$SAKKA_PROMPT_FILE` を `$W/prompt3.txt` に写し、質問を出さない」ものに替えて、同じく `sakka answer "$W/answers2.json" --session S --json --root . > "$W/out3.json"` を実行してから、`sakka sessions --json --root .` を実行する → `out3.json` の `.questions` が空の配列で、`.ok` が `true`。`sakka sessions --json` の、`session` が S の要素の `questions` が空の配列。`$W/prompt3.txt` の `それで進めてください` を含む行のどれにも `代理` が無い。`.session_dir` の下のファイルに `名前は 40 文字までにする` と `それで進めてください` がある
  - covers: r3, r5, r6
  - title: 全部答えると質問が空になり、だれの答えかも残る

### Step 2: 断るときと、会話を続ける機能に頼らないこと
- [auto] s2-c1: s1-c1 と同じく `sakka brief` まで済ませ、`git rev-parse HEAD` と `sakka sessions --json --root .` の出力を控えてから、代役を「起動のたびに `$W/calls-bad` に 1 行足す」ものにして、`sakka answer` を次の 4 つの答えのファイルで 1 回ずつ実行する（どれも `--session S`。`echo "exit=$?"` も）: (a) `id` が `q-nope` の答え 1 つ、(b) Q1 への `answer` が `maybe` の答え、(c) Q1 への `answer` が `other` で `text` が無い答え、(d) Q1 への正しい答えを `--session no-such-session` で渡す → 4 回とも `exit=` のあとが 0 でない。(a) の出力（標準出力か標準エラー）に `q-nope` がある。`$W/calls-bad` はできていない。`git rev-parse HEAD` と `sakka sessions --json --root .` の出力は控えと同じ
  - covers: r7
  - title: 無い質問や形の違う答えは、エージェントを起動せずに断る
- [auto] s2-c2: s1-c1 と同じく `sakka brief` まで済ませてから、`SAKKA_AGENT_CMD`・`SAKKA_AGENT_ONESHOT_CMD`・`SAKKA_AGENT` を空にし、sakka-in-agent の s2-c2 と同じ偽の `claude`（引数を 1 つずつファイルに書いて 0 で終わる）を `PATH` の先頭に置いて、Q1 への正しい答えのファイルで `sakka answer "$W/answers.json" --session S --agent claude --json --no-commit --root .` を実行する（終了コードは問わない）。2000 文字を超える引数（プロンプトの本文）を除いて見る → 偽の `claude` が起動していて、`--resume`・`--continue`・`-c`・`-r` のどれとも同じ引数が無い
  - covers: r4
  - title: 続きを書くとき、エージェントの会話を続ける機能を使わない

### Step 3: スキルと README
- [auto] s3-c1: リポジトリのルートで `grep -n '代理' Sakka/skills/sakka/SKILL.md` を実行する → 出力に、`答え` と `メモ` をどちらも含む行が 1 行以上ある
  - covers: r8
  - title: スキルに、本人の答えと代理の答えを書き分ける決まりがある
- [auto] s3-c2: リポジトリのルートで `Sakka/README.md` と `Sakka/README.ja.md` を読む → どちらにも `sakka answer`・`"answers"`・`"by"`・`proxy` がある。`Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r9
  - title: README に、答えを渡す口と答えのファイルの形が書いてある

## メモ
- 2026-12-06（15:45 のあと）: とりまとめ役の依頼で詳細を書いた。オーナーの言葉（12/6 昼）「Sakka の質問は呼んだ側に返り、答えを渡すと続きが進む。」答えは Q24・Q25・Q27（一覧のメモ「次の版」）。
- 答えの `answer` は Q24 の「はい／いいえ／別の形」を `yes`・`no`・`other` にした。`by` は、いまの依頼文の「オーナーの言葉」「代理回答」の書き分けを決まった形にしたもの（`owner`・`proxy`）。Gekidan の中の呼び名に縛らないよう、プロンプトの印は「代理」の有無だけで見る（s1-c1・s1-c2）。台本のメモにどう書き分けるかはエージェント（スキル）の仕事なので、代役では見られない。スキルに決まりがあることを s3-c1 で見る。
- 問答の id は `--session` で渡す（sakka-in-agent の JSON の `session`）。省いたときにいちばん新しい問答を使うかは作る側に任せる（チェックは毎回渡す）。
- 答えていない質問は、エージェントがもう一度出さなくても Sakka が残す（r5）。エージェントが同じ問いを出し直したときに 2 つになるかは縛らない（s1-c1 の代役は出し直さない）。
- 質問が全部なくなったことは、`questions` が空の配列であることで分かる（別の印は足さない）。入口が順番待ちに入れるかを決めるときは、これと `approvals` が空であることを見る（gekidan-answer で書く）。
- s2-c1 の (b)〜(d) は、形の合わない答えでエージェントを無駄に起動しないためのチェック。(a) はとりまとめ役の代理回答の「知らない id の答えはエラー」。
- 前提: sakka-in-agent が通っていること（after）。`sakka brief` と問答の記録が無いと、答えを渡す先が無い。
- 直す前の Sakka では `sakka answer` が無いので、s1-c1〜s2-c2 が落ちる。s3-c1・s3-c2 は当たる文が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（会話を続ける機能に頼らず、新しく 1 回回すため。頼る形にしたら `third-party-app` と先行調査が要る）。

## 変更の要約
- 2026-12-06: 答えを渡すと続きが書かれ、残った質問だけが返る確かめを書いた
