---
id: persona-keep-approved
---

## 概要
秘書の役に Sakka への頼みを任せると、同じ使い手が使う機能を 1 つ足すだけの頼みでも、Sakka が承認済みのペルソナの「目的」に 1 文を足してしまう（Issue #70）。ペルソナの中身が変わると承認が外れ、オーナーがもう一度承認するまで、その行は開発の順番待ちに入れない。12/7 の試しでは、任せた 3 回の頼みが 3 回ともオーナーの承認で止まった。
この行では、承認済みのペルソナは、頼みが新しい種類の使い手を求めないかぎり書き換えない、という決まりを Sakka に入れる（オーナーが決めた向き）。ペルソナは「誰か」を書くもので、機能の一覧ではないので、機能はシナリオの行に書く。どうしても書き換えたいときは、書き換えずに質問として返し、変えてよいと答えが来たときだけ書き換える。新しい種類の使い手が要る頼みでは、今までどおり新しいペルソナを足す（足したペルソナは承認待ち）。
エージェントが決まりを破ったときに呼んだ側が気づけるよう、承認済みだったペルソナがその回で変わったら、Sakka の締めでふつうの「ペルソナを変えた」と分けて知らせる。書き換えを道具が止めたり戻したりはしない。

## 要件
- r1: Sakka のスキルに、承認済みのペルソナ（承認の記録があり、承認のあとに変わっていないもの）は、頼みが新しい種類の使い手を求めないかぎり書き換えない、という決まりがある。同じ使い手が使う機能を足すだけの頼みでは、ペルソナの目的などに文を足さず、機能はシナリオの行に書く、とも書いてある
- r2: Sakka のスキルに、承認済みのペルソナを書き換えたいときは、書き換えずに、前と後の文を見せて質問として出し（おすすめつき。非対話では聞きたかったことの囲みで出す）、変えてよいと答えが来たときだけ書き換える、という決まりがある。代理の答えで変えてよいとなったときも、承認はオーナーが自分の端末で打つ、とも書いてある
- r3: Sakka のスキルに、頼みが新しい種類の使い手を求めるときは今までどおり新しいペルソナを足すことと、まだ承認されていないペルソナ（足したばかりのもの、承認後に変更ありのもの）は今までどおり直してよいことが書いてある
- r4: `sakka brief` と `sakka answer` の始めの文の「このセッションでやること」に、承認済みのペルソナは新しい種類の使い手が要るときのほかは書き換えず、変えたいときは質問で出す、という決まりがある。対話の始めの文（`sakka prompt` が組み立てるもの）には、スキルの本文としてこの決まりが入る
- r5: 始めの文の「今の台本」のペルソナの行に、承認済み・承認後に変更あり・未承認のどれかが今までどおり出る
- r6: 締めで、起動の前（`sakka summary` では比べる相手の時点）に承認済みだったペルソナの中身が変わったときは、ふつうの「ペルソナを変えた」とは分けて、`承認済みのペルソナを変えた` を含む行にその id を出す。`sakka brief` と `sakka answer` の `--json` の出力に、そうしたペルソナの id の配列 `approved_personas_changed` が出る（無ければ空の配列）
- r7: 承認済みでなかったペルソナ（未承認・承認後に変更あり）だけを変えた回と、ペルソナを変えなかった回は、r6 の印を出さず、`approved_personas_changed` は空の配列になる。ペルソナを変えなかった回は承認の案内も出ず（`approvals` は空）、承認済みのペルソナは承認済みのまま残る
- r8: r6 の印を出しても、書き換えを止めたり元に戻したりしない。承認の案内は今までどおり出て、形式チェックのエラーが 0 なら今までどおり commit され、終了コードも今までどおり
- r9: Sakka の README（英語と日本語）の JSON の出力の形の説明に `approved_personas_changed` が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: スキルと始めの文に決まりがある
- [auto] s1-c1: リポジトリのルートで `grep -n 'ペルソナ' Sakka/skills/sakka/SKILL.md` を実行する → 出力に、`承認済みのペルソナ` と `新しい種類の使い手` と `書き換えない` を含む行、`承認済みのペルソナ` と `目的` と `シナリオの行` を含む行、`承認済みのペルソナ` と `質問` と `変えてよい` を含む行、`まだ承認されていないペルソナ` と `直してよい` を含む行、`代理` と `承認` と `自分の端末` を含む行が、それぞれ 1 行以上ある
  - covers: r1, r2, r3
  - title: スキルに、承認済みのペルソナを書き換えない決まりがある
- [auto] s1-c2: リポジトリのルートで `ROOT=$(pwd); W=$(mktemp -d); cp -R "$ROOT/Daihon/examples/v2" "$W/app" && cd "$W/app"` のあと `PATH="$ROOT/.tools/bin:$PATH" sakka prompt --root . > "$W/prompt.txt"` を実行する → `prompt.txt` に、`承認済みのペルソナ` と `新しい種類の使い手` と `書き換えない` を含む行がある
  - covers: r4
  - title: 対話の始めの文にも、スキルの決まりが入る
- [auto] s1-c3: リポジトリのルートで、sakka-in-agent の s1-c1 と同じ準備（見本 `Daihon/examples/v2` の写し `$W/app` を 1 つの commit にし、依頼のファイル `$W/brief.md` を作る）と代役（プロンプトを `$W/prompt.txt` に写し、一覧に `session-rename` の行を足し、質問を 2 つ出す）で、`SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" PATH="$ROOT/.tools/bin:$PATH" sakka brief "$W/brief.md" --json --root . > "$W/out.json"; echo "exit=$?"` を実行する → `exit=0`。`prompt.txt` の、`# 2.` で始まる行から `# 3.` で始まる行の前までに、`承認済みのペルソナ` と `新しい種類の使い手` と `質問` を含む行がある。`# 3.` で始まる行から `# 4.` で始まる行の前までに、`@solo-dev` と `承認済み` を含み `承認後に変更あり` を含まない行と、`@two-machine-dev` と `承認後に変更あり` を含む行がある
  - covers: r4, r5
  - title: 1 回で書く始めの文に、決まりとペルソナの承認の様子が入る
- [auto] s1-c4: s1-c3 のあとに続けて、`out.json` の `.session` を S、`.questions[0].id` を Q1 とし、代役を「`$SAKKA_PROMPT_FILE` を `$W/prompt2.txt` に写し、`daihon/personas/solo-dev.md` の `## 目的` の次の行の末尾に `場面に合わせて、出力を英語にも切り替えたい。` を足し、質問を出さない」ものに替え、Q1 への答え（`answer` が `yes`、`text` が `それで進めてください`、`by` が `proxy`）だけの答えのファイル `$W/answers.json` で、`SAKKA_AGENT_ONESHOT_CMD="sh $W/agent2.sh" PATH="$ROOT/.tools/bin:$PATH" sakka answer "$W/answers.json" --session S --json --root . > "$W/out2.json"; echo "exit=$?"` を実行する → `exit=0`。`prompt2.txt` の、`# 2.` で始まる行から `# 3.` で始まる行の前までに、`承認済みのペルソナ` と `新しい種類の使い手` と `質問` を含む行がある。`out2.json` の `.approved_personas_changed` が `["solo-dev"]` で、`.approvals` に `daihon approve persona solo-dev` を含む要素がある
  - covers: r4, r6
  - title: 答えを渡して続きを書く回も、決まりが入り、承認済みのペルソナの書き換えが分かる

### Step 2: 承認済みのペルソナが変わったら、締めで分けて知らせる
- [auto] s2-c1: リポジトリのルートで s1-c3 と同じ準備をし、代役を「一覧 `daihon/scenarios.md` の `### セッション` の行の直後に ``- `session-english` [P3] @solo-dev: 出力を英語に切り替える`` を足し、`daihon/personas/solo-dev.md` の `## 目的` の次の行の末尾に `場面に合わせて、出力を英語にも切り替えたい。` を足す」ものにして、`SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" PATH="$ROOT/.tools/bin:$PATH" sakka brief "$W/brief.md" --json --root . > "$W/out.json" 2> "$W/err.txt"; echo "exit=$?"` を実行してから、`git show HEAD:daihon/personas/solo-dev.md` を実行する → `exit=0`。`.ok` が `true`、`.approved_personas_changed` が `["solo-dev"]`、`.changes` に `~ ペルソナ @solo-dev` で始まる要素があり、`.approvals` に `daihon approve persona solo-dev` を含む要素があり、`.commit.made` が `true`。`err.txt` に、`承認済みのペルソナを変えた` と `solo-dev` を含む行がある。`git show` の出力に `場面に合わせて、出力を英語にも切り替えたい。` がある
  - covers: r6, r8
  - title: 承認済みのペルソナを書き換えた回は、締めに分けて出るが止めはしない
- [auto] s2-c2: s2-c1 のあとに続けて、`PATH="$ROOT/.tools/bin:$PATH" sakka summary --since HEAD~1 --root .` を実行する → 出力に、`承認済みのペルソナを変えた` と `solo-dev` を含む行と、`daihon approve persona solo-dev` がある
  - covers: r6
  - title: あとから差分を見たときも、承認済みのペルソナを変えたと分かる
- [auto] s2-c3: リポジトリのルートで s1-c3 と同じ準備をし、代役を「一覧の `### セッション` の行の直後に ``- `session-note` [P3] @two-machine-dev: 引き継ぎにひとことの書き置きを添える`` を足し、`daihon/personas/two-machine-dev.md` の `## 目的` の次の行の末尾に `引き継ぎの理由も相手に残したい。` を足す」ものにして、s2-c1 と同じ `sakka brief` を `--json` と `2> "$W/err.txt"` 付きで実行する → `exit=0`。`.approved_personas_changed` が空の配列で、`.approvals` に `daihon approve persona two-machine-dev` を含む要素がある。`err.txt` に `承認済みのペルソナを変えた` が無い
  - covers: r7
  - title: 承認後に変更ありのペルソナを直した回は、ふつうの承認の案内だけが出る
- [auto] s2-c4: リポジトリのルートで s1-c3 と同じ準備をし、代役を「一覧の `### セッション` の行の直後に ``- `session-english` [P3] @solo-dev: 出力を英語に切り替える`` を足すだけ」のものにして、s2-c1 と同じ `sakka brief` を `--json` と `2> "$W/err.txt"` 付きで実行してから、`PATH="$ROOT/.tools/bin:$PATH" daihon status` を実行する → `exit=0`。`.approved_personas_changed` と `.approvals` がどちらも空の配列で、`.changes` に `ペルソナ` を含む要素が無い。`err.txt` に `承認済みのペルソナを変えた` も `daihon approve persona` も無い。`daihon status` のペルソナの欄で `solo-dev` が `承認済み` と出る
  - covers: r7
  - title: 行だけを足した回は、承認の案内が出ず、ペルソナは承認済みのまま

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Sakka/README.md` と `Sakka/README.ja.md` を読む → どちらにも `approved_personas_changed` がある。`Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r9
  - title: README に、承認済みのペルソナを変えた印の出方が書いてある

## メモ
- 2026-12-08: とりまとめ役の依頼で、一覧の行と詳細を一度に書いた。オーナーの言葉（そのまま）「#70 は、秘書に任せる形ではここが一番の引っかかりなので、tag のあとの最初の組（使用量の上限の spike の次）に入れてください。直す向きは『承認済みのペルソナは、頼みが新しい種類の使い手を求めないかぎり書き換えない。書き換えたいときは、質問として出す』です。」
- 決まりの中身（r1〜r3）は、とりまとめ役の代理の答え（オーナーの言葉を、スキルに書ける形にした案）のとおり。代理の答えなので、オーナーが覆すことがある。特に「同じ使い手が使う機能を足すだけなら目的に文を足さない」と「未承認のペルソナは今までどおり直してよい」は代理の答えの言い回し。
- 締めの印（r6）と、止めずに印を出すだけ（r8）は、代理の答えのお勧め。書き換えを道具が止める・巻き戻すかは聞きたかったこととして出した（今回は止めない、を仮に決めた）。止める形に変えるなら r8 と s2-c1 を書き直す。
- 「承認済みだった」の見分けは、起動の前に写した台本（`state/approvals.json` を含む）で、そのペルソナが承認済み（記録があり、ハッシュが合う）だったかで見る（`sakka summary` では比べる相手の時点の台本）。Sakka の締めはもう起動の前の写しを持っているので、Daihon・Kantoku・`gekidan` は変えずに済む見込み（とりまとめ役の見立てと同じ）。要ると分かったら別の行にする。
- 始めの文の「今の台本」には、もうペルソナごとに承認の様子（承認済み・未承認・承認後に変更あり）が入っている（Sakka が `Sakka/src/context.rs` を読んで確かめた。とりまとめ役は確かめていなかった所）。r5 と s1-c3 は、この形が崩れないことを見るためのもの。
- 見本 `Daihon/examples/v2` では、`solo-dev` が承認済み、`two-machine-dev` が承認後に変更あり。s2-c1 と s2-c3 はこの違いをそのまま使う。見本（原本）は変えない。
- 代役のエージェントは、sakka-in-agent と同じく `sh` で動く小さなスクリプトで、本物のモデルを呼ばない。エージェントがスキルの決まりを守るか（書き換えずに質問で返すか）は、本物のモデルでないと確かめられないので、道具で見るのは、決まりの文が入っていることと、破ったときに印が出ることだけにした。
- スキルを直すときの注意: ほかの行のチェックがスキルの文を見ている。7 章の 4 の行の「自分の端末」（sakka-agent-mark の s3-c2）、4.1 の「ペルソナ」と「案」と「承認」を含む行（skill-ask-example）を残す。2 章と 7 章に `daihon `・`sakka `・`kantoku ` で始まる新しいインラインコードを足すと、write-close-and-allow の s3-c2 にかかる。
- 直す前の Sakka では、スキル・始めの文・README に当たる文が無く、`approved_personas_changed` も出ないので、s1-c1〜s1-c4、s2-c1〜s2-c4、s3-c1 が落ちる（s2-c3 と s2-c4 は、`approved_personas_changed` が無いので落ちる）。
- リスクフラグの条件にはどれも当たらない（モデルに頼ることは third-party-app に当たらない）。after は sakka-in-agent（質問を返す口）と persona-approve（承認の見分け）で、どちらも通っている。
- 優先度は P1（秘書に任せる毎日の使い方で、頼むたびに止まるため）。同じグループの cli-usage-limit（P2）より上だが、オーナーの言う「使用量の上限の先行調査の次」は、先行調査が先に片づく決まりで守られる。
- Gekidan の README の #70 の項目（readme-tag-notes のチェックが `#70` を含む項目を見ている）は、この行では変えない。書き直す行を別にするかは聞きたかったこととして出した。

## 変更の要約
- 2026-12-08: 承認済みのペルソナを書き換えない決まりと、変えたときの締めの印の確かめを書いた
