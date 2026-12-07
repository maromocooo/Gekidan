---
id: fix-queue-request
---

## 概要
いまの修正ループの順番待ちには、見張り直しで「前から落ちていた」と分かったシナリオしか入らない。作ってほしいシナリオを修正ループに回すには、シナリオを名指しして自分で打つしかない。
この行では、作ってほしいシナリオを「作る」として順番待ちに入れる口と、外す口を Kantoku に足し、順番待ちを見ると、どちらの理由で入ったかが分かるようにする。シナリオを名指ししない修正ループは、「作る」の項目も古い順に拾う。あとで作るデーモン（daemon-auto-fix）は、この順番待ちを 1 本ずつ回し、入口の「頼む」（gekidan-ask）は、この口を呼ぶ。
入れられるのは、詳細があり、依存を満たし、使うペルソナが承認済みのシナリオだけで（オーナーの答え Q20）、合わなければ理由を出して断る。作っている途中のエージェントが自分で次の仕事を増やせないように、目印のある所からは受け付けない。

## 要件
- r1: `kantoku fix --enqueue <シナリオ>` で、そのシナリオを入った理由「作る」（`reason` が `build`）と日時つきで順番待ちに入れる。入れたことが 1 行で出る。もう入っているシナリオは 2 度入らず、もう入っていることが出る（終了コードは 0）
- r2: 次のシナリオは入らず、理由を全部出して 0 でない終了コードで終わり、順番待ちは変わらない: 一覧に無い、見送り、詳細が無い、依存を満たさない（満たさない依存を出す）、使うペルソナが承認されていない（そのペルソナを出す）、もう作り終わっている（通った、人の確認待ち）
- r3: `kantoku fix --dequeue <シナリオ>` で、そのシナリオを順番待ちから外す（理由によらない）。入っていないシナリオなら、そう出して 0 でない終了コードで終わる
- r4: `kantoku fix --queue` の各行に、入った理由（「作る」か「前から落ちていた」）が出る。`--json` の各項目に `reason`（`build` か `failing`）がある
- r5: 「作る」で入れたシナリオは、見張り（`kantoku watch`）のあとも、作り終わるか外すまで順番待ちに残る
- r6: `kantoku fix`（`--scenario` なし）は、「作る」の項目も含めて、順番待ちのいちばん古いシナリオを選ぶ。順番待ちが空のときは今までどおり
- r7: 環境に目印 `DAIHON_AGENT`（空でない値）があるときは、`--enqueue` も `--dequeue` も受け付けず、`DAIHON_AGENT` を含む理由を出して 0 でない終了コードで終わり、順番待ちは変わらない。inside-run-mark で、断るのは中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときだけに変わる（12/7 のオーナーの答え）
- r8: Kantoku と Sakka の `daihon-core` を、fix-queue-reason を入れた Daihon の `dev` の commit に付け替える。2 つの `rev` は同じ（version-set-pin を壊さない）
- r9: Kantoku の README（英語と日本語）の `kantoku fix` の説明に、`--enqueue`・`--dequeue` と、目印のある所からは受け付けないことが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 作るとして入れる・断る
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); cp -R Daihon/examples/v2 "$D/w" && cd "$D/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、目印の無いシェルで `PATH="$ROOT/.tools/bin:$PATH"` にして、`kantoku fix --enqueue session-start; echo "exit=$?"`・`kantoku fix --enqueue session-start; echo "exit=$?"`・`kantoku fix --queue`・`kantoku fix --queue --json` を順に実行し、`daihon/state/fix-queue.json` を読む（見本の `session-start` は詳細があり、依存が無く、ペルソナ `solo-dev` は承認済みで、作業中） → 2 回とも `exit=0`。1 回目の出力に `session-start` と `作る` があり、2 回目の出力に `session-start` がある。`kantoku fix --queue` の出力に、`session-start` と `作る` をどちらも含む行がある。`--json` の出力に、`scenario` が `session-start` で `reason` が `build` の項目が 1 つだけある。`fix-queue.json` の `entries` の `session-start` の項目は 1 つで、`reason` が `build`
  - covers: r1, r4
  - title: 作ってほしいシナリオを、作るとして 1 回だけ順番待ちに入れられる
- [auto] s1-c2: s1-c1 と同じ準備をし、目印の無いシェルで `kantoku fix --enqueue` を `session-archive`・`hotkey-resume`・`session-handoff`・`done-notify`・`cloud-sync`・`no-such-scenario` に 1 回ずつ実行し、それぞれの出力（標準出力と標準エラー）と `echo "exit=$?"` を控える（見本では、`session-archive` は詳細が無く、`hotkey-resume` は先行調査 `global-hotkey` の結果が無く、`session-handoff` は `session-start` が通っておらず、ペルソナ `two-machine-dev` は承認のあとで変わっていて、`done-notify` は人の確認待ちで、`cloud-sync` は見送り） → 6 回とも `exit=` のあとが 0 でない。`session-archive` の出力に `詳細`、`hotkey-resume` の出力に `spike:global-hotkey`、`session-handoff` の出力に `session-start` と `two-machine-dev` と `承認`、`cloud-sync` の出力に `見送り` がある。`daihon/state/fix-queue.json` はできていない
  - covers: r2
  - title: 入れられる条件に合わないシナリオは、理由を出して断る
- [auto] s1-c3: s1-c1 と同じ準備をし、`DAIHON_AGENT=caller-x GEKIDAN_INSIDE_RUN=kantoku-fix kantoku fix --enqueue session-start; echo "exit=$?"` を実行する（目印と、中から呼ばれた印の両方を付ける）。続けて目印の無いシェルで `kantoku fix --enqueue session-start` を実行してから、`DAIHON_AGENT=caller-x GEKIDAN_INSIDE_RUN=kantoku-fix kantoku fix --dequeue session-start; echo "exit=$?"` と `kantoku fix --queue --json` を実行する → 印つきの 2 回とも `exit=` のあとが 0 でなく、出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` がある。1 回目のあとには `daihon/state/fix-queue.json` ができていない。最後の `--json` の出力に、`scenario` が `session-start` の項目がまだある
  - covers: r7
  - title: 目印のある所からは、順番待ちに入れることも外すこともできない

### Step 2: 残り方、外し方、選ばれ方
- [auto] s2-c1: s1-c1 と同じ準備をし、目印の無いシェルで `kantoku fix --enqueue session-start` のあと、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$ROOT/.tools/bin:$PATH" kantoku watch --once --no-model` を実行してから `kantoku fix --queue --json` を実行する。続けて `kantoku fix --dequeue session-start; echo "exit=$?"`・`kantoku fix --queue --json`・`kantoku fix --dequeue session-start; echo "exit=$?"` を順に実行する → 見張りのあとの `--json` に、`scenario` が `session-start` で `reason` が `build` の項目がある。1 回目の `--dequeue` は `exit=0` で、そのあとの `--json` に `session-start` の項目が無い。2 回目の `--dequeue` は `exit=` のあとが 0 でない
  - covers: r3, r5, r8
  - title: 作るの項目は見張りのあとも残り、外す口で外せる
- [auto] s2-c2: s1-c1 と同じ準備をし、目印の無いシェルで `kantoku fix --dry-run > "$D/before.txt"` を実行して、できた `.kantoku/tasks/` のファイルを消す。次に `kantoku fix --enqueue session-start` のあと、`kantoku fix --dry-run > "$D/after.txt"` を実行し、`ls .kantoku/tasks/` を実行する（見本では `session-handoff/s2-c1` が落ちていて、順番待ちは空） → 1 回目の修正ループが選んだシナリオは `session-handoff` で、2 回目が選んだシナリオは `session-start`（標準出力の、対象のシナリオを示す行か、`.kantoku/tasks/` にできたファイルの名前で分かる）。2 回目に `session-handoff` を対象にしたタスクのファイルはできていない
  - covers: r6
  - title: シナリオを名指ししない修正ループは、作るの項目も古い順に拾う

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `--enqueue` と `--dequeue` があり、`--enqueue` を含む段落（空行で区切られたまとまり）に `DAIHON_AGENT` がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r9
  - title: README に、順番待ちに入れる口と外す口が書いてある

## メモ
- 2026-12-06（15:45 のあと）: とりまとめ役の依頼で詳細を書いた。オーナーの答え Q19（「作る」理由の項目も、いまの `state/fix-queue.json` に並べる）・Q20（入れられるのは、詳細があり、依存を満たし、ペルソナが承認済みのシナリオだけ）。
- **2 本に分けた**（とりまとめ役の依頼の (b)。Daihon の分は fix-queue-reason。くわしい理由はそのメモ）。この行は fix-queue-reason のあと（after）で、Daihon の `dev` にそれが入って push されてから回す。fix-queue-reason を通す前にこの行を回すと、Kantoku が新しい `daihon-core` を指せず、s1-c1 などが落ちる。
- r8: Kantoku だけを付け替えると、version-set-pin の s1-c1（2 つの `rev` が同じ）が落ちるので、Sakka の `daihon-core` も同じ commit に付け替える（`Cargo.toml` の `rev` の 1 行と `Cargo.lock`）。Daihon の版は 0.1.1 のままなので、version-set-pin の s1-c2 はそのまま通る見込み。付け替えたことは、s2-c1（見張りのあとも「作る」の項目が残る。古い `daihon-core` では消える）で見る。修正ループの最後の見張り直しで version-set-pin も見張られる。
- 口は Kantoku の `kantoku fix` の下に置いた（とりまとめ役の代理回答どおり）。名前は Sakka の案で、今の `--queue`（見る）と並べて `--enqueue`（入れる）・`--dequeue`（外す）にした。入口の「頼む」（gekidan-ask）は、あとでこれを呼ぶ。
- 目印の付いた所から受け付けない（r7）のは、Sakka のお勧めの形での仮決め（前の回の聞きたかったことの「目印の付いた所から受け付けない範囲」への答えがまだ無いため。とりまとめ役もお勧めの形で進めている）。外す口も断るのは Sakka の仮決め（作っている途中のエージェントが、順番待ちを自分で動かせないように）。覆すときは r7 と s1-c3 を直す。Kantoku 自身が修正ループの最後に「前から落ちていた」を入れるのは今までどおり（この口を通らない）。
- 名指ししない `kantoku fix` が「作る」の項目も拾う（r6）のは、とりまとめ役の代理回答で「この行で決めてほしい」とあったため、お勧めどおり拾う・古い順にした（daemon-auto-fix の土台になるため）。「作る」のシナリオは落ちているチェックが無いことが多い（確かめていない検証待ちが多い）ので、選んだあとの修正ループは、fix-verify-pending のとおり検証待ちを先に確かめる流れになる見込み。
- s2-c2 は `--dry-run` で、開発役を呼ばずに、どのシナリオが選ばれたかだけを見る。選ばれたシナリオの見分け方（出力の行か、タスクのファイルの名前）は縛らない。今のタスクのファイルの名前には、シナリオの id が入る。
- 入れられる条件の「もう作り終わっている」（通った、人の確認待ち）は Sakka の判断（fix-queue-reason の r3 で、作り終わった「作る」の項目は外れるので、入れても数えられないため）。Q20 の 3 つの条件に足した。
- 断りの文は言い回しで縛らず、出す語（`詳細`・`spike:global-hotkey`・`session-start`・`two-machine-dev`・`承認`・`見送り`・`DAIHON_AGENT`）だけを見る。
- 直す前の Kantoku では、`--enqueue`・`--dequeue` が無いので s1-c1〜s2-c2 が落ちる（s1-c2・s1-c3 は終了コードが 0 でないだけでは通らないよう、出す語と、`fix-queue.json` を見る）。s3-c1 は当たる文が無いので落ちる。
- after: recheck-before-merge（通っている）と fix-queue-reason（形式の土台）。リスクフラグの条件にはどれも当たらない（1 台の機械の中の順番待ちの読み書き）。
- 2026-12-07（とりまとめ役の依頼）: 上の r7 の仮決めは、オーナーの答え（12/7）で覆った。入れる口も外す口も、断るのは中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときだけになり、目印 `DAIHON_AGENT` だけ（秘書など）なら受け付ける（inside-run-mark。目印つきの秘書の「頼む」が、入口の中のこの口で断られないように。終わりのまとめの質問 2 番・12 番の答え）。s1-c3 は、目印だけでは断られなくなるので、中から呼ばれた印も付けて打ち、出力に `DAIHON_AGENT` か `GEKIDAN_INSIDE_RUN` があることを見る形に直した。直す前の道具でも直したあとの道具でも通る。直した s1-c3 は検証待ちに戻る。s3-c1（README の段落に `DAIHON_AGENT`）はそのまま通る形で、inside-run-mark の s4-c1 が同じ段落に両方の名前があることを見る。

## 変更の要約
- 2026-12-06: 作ってほしいシナリオを順番待ちに入れる口・外す口の確かめを書いた
- 2026-12-07: 断られる確かめを、中から呼ばれた印も付けて打つ形にした
