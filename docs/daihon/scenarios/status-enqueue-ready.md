---
id: status-enqueue-ready
---

## 概要
入口が修正ループの順番待ちに行を入れるのは、頼んだときと答えたときだけ。本物での試し（12/7）では、頼んだときにペルソナが承認待ちだったので行が入らず（決まりどおり）、オーナーがペルソナを承認したあとも、様子を見るには「順番待ち: なし」「自分待ち: なし」としか出ず、次に何をすればよいかがどこにも出なかった。依存のある行も、依存先が通ったあとに、だれも入れない。
オーナーの言葉（12/7）「承認のあとにだれも順番待ちに入れない件は、お勧めの形（gekidan status に、入れられる行を、入れるコマンドつきで出す）を tag の前に入れてください。承認したら自動で入る形は、tag のあとの Issue にしてください。」
この行では、様子を見るに、プロジェクトごとに「いま順番待ちに入れられる行」を、入れるコマンドつきで出す。入れられるかは Kantoku の確かめる口（enqueue-check）で決め、入口は自分では入れない。

## 要件
- r1: `gekidan status` に、プロジェクトごとに「順番待ちに入れられる行」の欄が、「自分待ち」とは別に出る。1 つずつ、シナリオと、入れるコマンド（`kantoku fix --enqueue <シナリオ> --root <場所>`）が出る。`--json` では各プロジェクトの `enqueue_ready`（配列。1 つずつ `scenario`・`session`（その行を足した・変えた問答の id）・`next`（入れるコマンド））。自分待ち（`waiting`）には入れない
- r2: 候補は「頼んで足した行・変えた行」（proxy-answer-choice の r4 の範囲）で足した・変えた行のシナリオ。そのうち、その行を足した・変えた問答に質問が残っていないもの、修正ループの順番待ちにまだ入っていないもの、`kantoku fix --enqueue <シナリオ> --check` が入れられる（`would_add`）と答えたものだけを出す。ペルソナが承認されていない、依存が通っていない、作り終わった、などの行は出ない
- r3: 入れられないうちは出ず、ペルソナの承認や依存先が通ったことなどで入れられるようになると、次の `gekidan status` で出る。入れたあとは出ない
- r4: 入口は `gekidan status` で行を順番待ちに入れず、どのファイルも書き換えない（gekidan-status の r8 のまま）
- r5: Gekidan の README（英語と日本語）の入口の節に、`enqueue_ready` と、そこに出る `kantoku fix --enqueue` のコマンドを人か秘書が打って入れることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 入れられる行が、入れるコマンドつきで出る
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで gekidan-ask の s1-c1 の準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、`mkdir -p "$GEKIDAN_HOME" && printf '{"enqueue":"review"}\n' > "$GEKIDAN_HOME/config.json"` を書く（入口が自分では入れない設定）。gekidan-ask の s2-c1 の代役（行 `session-rename` と詳細を足し、質問を 1 つ出す）で `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent.sh" "$G" ask app "セッションの名前を後から変えたい" --json > "$D/out1.json"` を実行して `.questions[0].id` を Q とし、`"$G" status --json > "$D/st1.json"` を実行する。次に gekidan-answer の s1-c1 の `$D/agent2.sh` で、目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent2.sh" "$G" answer app --id Q --yes --json > "$D/out2.json"` を実行し、`git -C "$D/app" status --porcelain > "$D/g1.txt"` のあと、`"$G" status --json > "$D/st2.json"` と `"$G" status > "$D/st2.txt"` を実行して、`git -C "$D/app" status --porcelain > "$D/g2.txt"` と `kantoku fix --queue --json --root "$D/app" > "$D/q1.json"` を実行する → `st1.json` の `app` の要素の `enqueue_ready` は配列で、`scenario` が `session-rename` の要素が無い（質問が残っている）。`out2.json` の `.enqueued` が空の配列。`st2.json` の `app` の要素の `enqueue_ready` に、`scenario` が `session-rename` の要素がちょうど 1 つあり、その `next` に `kantoku fix --enqueue session-rename --root` と `$D/app` の場所がある。`st2.json` の `waiting` に、`id` か `summary` に `session-rename` を含む要素は無い。`st2.txt` に `kantoku fix --enqueue session-rename` がある。`g1.txt` と `g2.txt` が同じで、`q1.json` に `session-rename` の項目が無い
  - covers: r1, r2, r4
  - title: 質問に答えて入れられるようになった行が、入れるコマンドつきで出て、入口は自分では入れない
- [auto] s1-c2: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、s1-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）と答えまで済ませて `"$G" status --json > "$D/st2.json"` を実行し、`app` の要素の `enqueue_ready` の `session-rename` の要素の `next` を、そのまま `sh -c "$NEXT"; echo "exit=$?"` で実行する。続けて `"$G" status --json > "$D/st3.json"` と `kantoku fix --queue --json --root "$D/app" > "$D/q2.json"` を実行する → `exit=0`。`q2.json` に `session-rename` の項目があり、入った理由が「作る」（`build`）。`st3.json` の `app` の要素の `enqueue_ready` に、`scenario` が `session-rename` の要素が無く、`progress` の修正ループの順番待ちに `session-rename` がある
  - covers: r1, r3
  - title: 出たコマンドをそのまま打つと順番待ちに入り、そのあとは欄から消える
- [auto] s1-c3: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで準備 G（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をし、`{"enqueue":"review"}` の設定を s1-c1 と同じく書く。代役 `$D/agent-x.sh` を作る。代役は gekidan-ask の s1-c1 の代役と同じく起動のたびに `$D/calls` に 1 行足し、質問は出さず、一覧 `daihon/scenarios.md` の `### セッション` の行の直後に、``- `session-rename` [P3] @two-machine-dev: セッションの名前を後から変える`` と、``- `session-tag` [P3] @solo-dev: セッションに目印の言葉を付ける``（補助行 `  - after: session-handoff`）の 2 行を足し、それぞれの詳細（`## 概要` に 1 行、`## 要件` に `r1`、`## ステップ` に `r1` を覆う `[auto]` のチェック 1 つ。形式チェックが通るもの）を書く。目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $D/agent-x.sh" "$G" ask app "セッションの名前と目印を扱いたい" --json > "$D/out1.json"` と `"$G" status --json > "$D/st.json"` を実行する（見本では、ペルソナ `two-machine-dev` は承認のあとで変わっていて、`session-handoff` は止まっている） → `st.json` の `app` の要素の `changes` に、`+ session-rename` で始まる要素と `+ session-tag` で始まる要素がある。`enqueue_ready` は配列で、`scenario` が `session-rename` の要素も `session-tag` の要素も無い。`waiting` に、`kind` が `approval` で `id` が `two-machine-dev` の要素がある
  - covers: r2, r3
  - title: ペルソナが承認されていない行と、依存が通っていない行は出ない

### Step 2: README
- [auto] s2-c1: リポジトリのルートで `README.md` と `README.ja.md` を読む → どちらにも、`gekidan status` を含む節（`## ` 見出しの範囲）に `enqueue_ready` と `kantoku fix --enqueue` がある。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r5
  - title: README に、入れられる行の欄と入れ方が書いてある

## メモ
- 2026-12-07（夜）: とりまとめ役の依頼で詳細を書いた。依頼の 2 のうち、様子を見るに出す分。入れられるかを確かめる Kantoku の口は enqueue-check（先に通す）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **出す行**（r2）: 代理の答えの読みのとおり、「入口が頼まれて足した・変えた行のうち、まだ順番待ちに入っておらず、まだ通っておらず、いまは入れられるもの」。候補を「頼んで足した行・変えた行」の欄にそろえたので、入口を通らずに Sakka で書いた問答の行も、その欄に出ていれば候補になる（Sakka の判断。欄が 2 つで食い違わないように）。答える前の回で足した行も候補にするため、proxy-answer-choice のあとにした。
- **出す場所**（r1）: 代理の答えのお勧めのとおり「自分待ち」とは別の欄にした（人でも秘書でも打てるコマンドなので、人だけが打つ承認と分けるため）。仮決め。聞きたかったことに出した。
- **入口は入れない**（r4）: オーナーの言葉どおり、承認したら自動で入る形は tag のあとの GitHub の Issue にする。この行の入口は、出すだけ。
- **確かめ方**: ペルソナを承認すると出る、という流れそのものは、再実行用スクリプトが目印 `DAIHON_AGENT` つきで回り、`daihon approve` が断られるので、チェックにできない。代わりに、質問が残って出ない → 答えると出る（s1-c1）と、承認されていない・依存が通っていない行は出ない（s1-c3）を見る。承認したあとに出ることは、enqueue-check の答えに任せる（承認されたペルソナの行は `would_add` になる）。とりまとめ役が試しのプロジェクトで承認のあとの様子を見るとよい（台本の行ではない）。
- s1-c1・s1-c2 は、入口が自分で入れる既定（`enqueue` が `now`）だと答えたときに入ってしまうので、設定を `review` にして確かめる（gekidan-ask の s3-c1 と同じ設定）。
- 前からあるチェックの文は変えていない。gekidan-status の s2-c4（`gekidan status` は何も書き換えない）と s2-c3（`kantoku` が見つからなくても、ほかは出る）は、この欄を足しても通る見込み。`kantoku` が見つからないときは、この欄は空にして `error` に出せばよい。
- 代役のエージェントで確かめ、本物のモデルは呼ばない。
- 直す前の道具では、`enqueue_ready` が無いので s1-c1〜s1-c3 は落ちる。s2-c1 は当たる語が無いので落ちる。
- リスクフラグの条件にはどれも当たらない。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: 準備 G を呼ぶチェックの文（s1-c1〜s1-c3）に「自分用の置き場でビルドする」の一言を足して定義を変えた。準備 G は、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方になった。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。直したチェックは検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-07: 様子を見るに、いま順番待ちに入れられる行を入れるコマンドつきで出す確かめを書いた
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
