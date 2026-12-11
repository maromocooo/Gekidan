---
id: status-spike-decisions
---

## 概要
入口の「様子を見る」は、プロジェクトをまたいで自分待ち（承認・人の確認・判断・質問）を 1 か所に並べる。ところが「判断」に出るのは詰まりの知らせだけで、先行調査が不可・条件つき可・期限切れになったものは出ない。ページの「あなたがやること」では判断のカードになっているのに、様子を見るだけを見ていると気づかない。条件つき可のものは「人の確認」に混ざって出ていて、人が実機で確かめることなのか、続け方を選ぶことなのかが分からない（2026-12-11 の時点で、Gekidan には人が選んでいない条件つき可が 4 つある）。
オーナーの答え（12/7 の 24 個の質問の 11 番）は「はい」。新しい行は tag のあとでよい。
この行では、ページで判断のカードになる先行調査と同じものを、様子を見るの「判断」にも、続け方を相談するコマンドつきで並べる。どれをカードにするかの決まりは台本を読む共通の部品に 1 か所だけ置き、ページと入口が同じ答えを使う。ページで選び終えたものと、人の確認 1 回で済むものは、判断に出さない。

## 要件
- r1: `daihon status --json` の先行調査（`spikes` の各要素）に、キー `decision` がある。値は、ページの「あなたがやること」にその先行調査の判断のカードが出るときは理由（不可なら `no_go`、条件つき可なら `conditional`、結果が無く期限を過ぎていれば `overdue`）、出ないときは `null`。決め方はページのカードと同じ 1 つの関数で、ページの出方は変えない
- r2: 条件つき可でも、`spike:` でつながった人の確認がまだ人の記録で通っていない（人の確認 1 回で済む）ものと、ページでオーナーが今の結果（期限切れなら今の期限）に選び終えたものは、`decision` が `null`
- r3: `gekidan status` の自分待ちに、`decision` が `null` でない先行調査が、`kind` が `decision`、`id` が `spike:<先行調査の id>` の要素として 1 つずつ並ぶ。`summary` に先行調査の id と、理由の言葉（`不可`・`条件つき可`・`期限切れ`）と、問いがある。`next` は、そのプロジェクトの場所に移って打つ `sakka consult --spike <id>`
- r4: 条件つき可の先行調査は、自分待ちの「人の確認」（`kind` が `manual`）には出さない（同じものを 2 回並べない）。人の確認の項目（チェックの人の確認）の出方は変えない
- r5: 入口は今までどおり `daihon status --json` を読むだけで、台本のファイルを自分で読まない。人が読む形の出力にも、判断として `[判断]` の行と次に打つコマンドが出る
- r6: Gekidan の README（英語と日本語）の、様子を見る（`gekidan status`）の節に、判断に先行調査の不可・条件つき可・期限切れも出ることと `sakka consult --spike` が書いてある。英語の README のコードブロックの外にひらがなとカタカナを書かない

## ステップ

### Step 1: 台本を読む部品が、判断のカードになる先行調査を答える
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); cp -R Daihon/examples/v2 "$D/a"` とし、写しの中で次の準備（以下「準備 P」）をする: `daihon/spikes/global-hotkey.md` の front matter の `deadline:` を `2000-01-01` にする。`daihon/spikes/notify-permission.md` を `daihon/spikes/notify-permission-b.md` に写して front matter の `id` を `notify-permission-b` にし、`daihon/state/spikes/notify-permission.json` に `jq '.spike="notify-permission-b" | .result="no_go" | del(.conditions) | .criteria.p1="unmet"'` を当てたものを `daihon/state/spikes/notify-permission-b.json` に書く（問いと合格条件は元と同じなので、定義のハッシュはそのまま合う）。`cd "$D/a"` で `PATH="$ROOT/.tools/bin:$PATH" daihon status --json > "$D/s1.json"; echo "exit=$?"` を実行する → `exit=0`。`jq -c '[.spikes[] | {id, decision}] | sort_by(.id)' "$D/s1.json"` が `[{"id":"global-hotkey","decision":"overdue"},{"id":"notify-permission","decision":"conditional"},{"id":"notify-permission-b","decision":"no_go"}]`
  - covers: r1
  - title: 不可・条件つき可・期限切れの先行調査に、判断のカードになる理由が付く
- [auto] s1-c2: リポジトリのルートで準備 P をした写しを 2 つ（`$D/a`・`$D/b`）作る。(a) では `daihon/scenarios/done-notify.md` の人の確認 `s1-c1` の補助行の並びの最後（`  - title:` の行の直後）に `  - spike: notify-permission` の 1 行を足す。(b) では `daihon/state/findings/` に、`{"daihon":2,"id":"f-20261211-pick-1","at":"2026-12-11T09:00:00+09:00","from":"human","kind":"other","summary":"続け方を選んだ","spike":"notify-permission","choice":"done-notify を見送る","spike_result":"2026-12-01T15:00:00+09:00"}` と、`{"daihon":2,"id":"f-20261211-pick-2","at":"2026-12-11T09:01:00+09:00","from":"human","kind":"other","summary":"期限を延ばす","spike":"global-hotkey","choice":"期限を延ばす","spike_result":"deadline:2000-01-01"}` の 2 つの発見を、id と同じ名前の `.json` で置く。それぞれのフォルダで `PATH="$ROOT/.tools/bin:$PATH" daihon status --json` を実行する → (a) の `notify-permission` の `decision` が `null` で、`global-hotkey` は `overdue`、`notify-permission-b` は `no_go` のまま。(b) の `notify-permission` と `global-hotkey` の `decision` がどちらも `null` で、`notify-permission-b` は `no_go` のまま
  - covers: r1, r2
  - title: 人の確認 1 回で済むものと、ページで選び終えたものは判断にならない

### Step 2: 様子を見るの判断に並ぶ
- [auto] s2-c1: リポジトリのルートで、gekidan-status の s2-c1 と同じく自分用の置き場 `.tmp/gekidan-target` で gekidan をビルドして `G` を決め、`ROOT=$(pwd); D=$(mktemp -d); export GEKIDAN_HOME="$D/home"` とする。見本を `"$D/a"` に写して準備 P をし、`cd "$D/a" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`"$G" project add "$D/a" --name app-a` と `PATH="$ROOT/.tools/bin:$PATH" "$G" status --json > "$D/st.json"; echo "exit=$?"` と `PATH="$ROOT/.tools/bin:$PATH" "$G" status > "$D/st.txt"` を実行する → `exit=0`。`app-a` の `waiting` のうち `kind` が `decision` で `id` が `spike:` で始まる要素が、`id` で並べて `spike:global-hotkey`・`spike:notify-permission`・`spike:notify-permission-b` の 3 つ。それぞれの `summary` に、順に `期限切れ`・`条件つき可`・`不可` と先行調査の id があり、`next` に `sakka consult --spike <その id>` がある。`kind` が `manual` で `id` に `notify-permission` を含む要素は無い。`kind` が `manual` で `done-notify` を含む要素はある。`st.txt` に `[判断]` を含み `notify-permission-b` を含む行があり、`sakka consult --spike notify-permission-b` もある
  - covers: r3, r4, r5
  - title: 様子を見るの判断に、先行調査が相談のコマンドつきで並ぶ
- [auto] s2-c2: リポジトリのルートで、s2-c1 と同じ準備（gekidan は自分用の置き場 `.tmp/gekidan-target` でビルドする）をする。ただし commit の前に、s1-c2 の (b) と同じ 2 つの発見を写しに置く。s2-c1 と同じ `"$G" status --json` を実行し、続けて `git -C "$D/a" status --porcelain` を実行する → `app-a` の `waiting` のうち `id` が `spike:` で始まる要素は `spike:notify-permission-b` の 1 つだけ（`kind` は `decision`）。`git status --porcelain` の出力が空
  - covers: r2, r3, r5
  - title: ページで選び終えた先行調査は、様子を見るの判断にも出ない

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `README.md` と `README.ja.md` の、`gekidan status` を見出しに含む節（`## ` 見出しの範囲）を読む → どちらの節にも `sakka consult --spike` がある。日本語の節に `先行調査` があり、英語の節に `spike` がある。`README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r6
  - title: README に、様子を見るの判断に先行調査も出ることが書いてある

## メモ
- 2026-12-11（9 時台。とりまとめ役の依頼で詳細を書いた）。材料は、オーナーの 12/7 の答え（24 個の質問の 11 番「はい。新しい行は tag のあとでよい」。一覧のメモ「v0.2.0 の前に」）と、12/8 昼のオーナーの順「(8) 小さな 3 本 と #75」（本人の言葉を、とりまとめ役が取り次いだもの）。質問の元の文は台本に残っていない。gekidan-status のメモの「先行調査の不可・条件つき可・期限切れはページの『判断』には出るが、Q31 の答えに無いので、ここには入れていない（入れるかは聞きたかったこと）」が、その問いに当たると Sakka は読んだ。
- **直す所は 2 つのリポジトリ**（Sakka の判断）: どれをカードにするかの決まり（r1・r2）は、台本の形式を読む部品 `daihon-core` の page の決まり（`page.rs` の先行調査のカード、`choice.rs` の `spike_answered`、`derive.rs` のつながった人の確認の見分け）と同じものなので、Daihon の `daihon status --json` に `decision` を足す。入口は台本を自分で読まない決まり（gekidan-status の r8）なので、入口が同じ決まりを写すと、ページと食い違う元になる。入口（`gekidan/src/status.rs`）はその値を読むだけ。
  - 1 本の行にした: 入口は `PATH` の `daihon` のコマンドを呼ぶだけで、Kantoku と Sakka は `daihon-core` の決まった commit を指しているが、この新しいキーを読まないので、指し直しは要らない。修正ループの中では Daihon を直すと道具の比べで「違う」と出るので、作り直して判定を出し直す（いつもの流れ）。入れるときは Daihon の `dev` を先に入れて push し、CI が通ってから Gekidan の `dev` に入れる（CLAUDE.md の決まりのまま）。分けたほうが入れやすければ、Daihon の分（r1・r2、s1-c1・s1-c2）を別の行にしてよい。
- **仮決め（オーナーの追認待ち）**:
  - 条件つき可の先行調査を、様子を見るの「人の確認」から「判断」に移す（r4）。ページでは判断のカードで、人の確認のリストの条件つき可の欄（`kantoku manual`）と同じものだが、選ぶのは続け方なので、ページの呼び名にそろえた。2 回並べないために、人の確認からは外す。
  - 「決められず」で箱だけが残ったものは、判断に足さない（要件にはしていない。期限を過ぎていれば、期限切れとして並ぶ）。結果の記録が無く、`daihon status` からは「未決」としか見えない（箱の場所も、結果の記録から読んでいる）。箱が残ったことを読むには、Kantoku の `kantoku spike run` の記録か `prototypes/<id>/` を見ることになり、入口が台本の外のファイルを読む形になる。Issue #94 の 2 つめの案（人が見る合格条件を言えるようにして、待っているものの一覧に出す）は、まだどの行にも入っていない（そちらで扱う）。
  - 判断の `next` は `sakka consult --spike <id>`（ページのカードの「Sakka と相談する」と同じ行き先）。ページのボタンで選ぶこともでき、ページの場所は今までどおりプロジェクトの `page` の欄に出る。
- `decision` の値の名前（`no_go`・`conditional`・`overdue`）は Sakka の仮決め。条件つき可で、つながった人の確認がもう人の記録で通っているもの（ページの「残りの条件は確かめ済み」のカード）も `conditional` にする（ページでカードになるため）。
- 準備 P は一時フォルダの写しだけを変える（見本の原本は変えない）。`notify-permission-b` はどの行の `after` からも指されないので、写しの形式チェックに `V2-SPIKE-UNUSED` の警告が出るが、`daihon status` は止まらない。結果の記録を手で置くのは試験の準備で、状態の書き手の決まりには当たらない（写しは一時フォルダ。gekidan-status の s2-c1 で詰まりの発見を置くのと同じ）。
- s1-c2 の (b) の 2 つの発見は、ページで選んだときに置かれる発見と同じ形（`from` が `human`、`choice`、`spike`、`spike_result`。仕様 18.5）。`spike_result` は、結果があればその記録の `at`、無ければ `deadline:<期限>`（`choice.rs` の `spike_result_key`）。
- 入口のビルドは own-check-gekidan-target のあとの書き方（自分用の置き場 `.tmp/gekidan-target`）。`daihon` は `$ROOT/.tools/bin` から取るので、Daihon を直したら作り直してから確かめる。
- 直す前の道具で落ちるか: s1-c1・s1-c2 は `decision` のキーが無いので落ちる。s2-c1 は判断に先行調査が無く、条件つき可が `manual` に出ているので落ちる。s2-c2 は `spike:` の要素が無いので落ちる（`spike:notify-permission-b` が無い）。s3-c1 は README に `sakka consult --spike` が無いので落ちる。
- 前からある行とのつながり（Sakka が確かめた事実）: gekidan-status の s2-c1 は `kind` が `manual` で `done-notify` を含む要素を見るだけで、条件つき可の先行調査が人の確認から外れても崩れない。ほかのチェックで、様子を見るの `spike:` の人の確認を見ているものは無かった（台本の全部のチェックの行を探した）。そのため前からあるチェックの文は変えていない。
- 作る側への決まり: 前からあるテストのコードの行は、消さない・書き換えない（守りのチェック 3 つが見ている）。入口のテストに、条件つき可の先行調査を `manual` として組むものがあれば、書き換えずに、とりまとめ役に名前を伝える（Sakka はテストのコードまでは読んでいない）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、台本と 3 つの道具のコマンドだけ）。先行調査は作らない。v0.2.1 には入れない。
- 前提（after）は前のまま gekidan-status（通っている）。

## 変更の要約
- 2026-12-11: 様子を見るの判断に、先行調査の不可・条件つき可・期限切れを並べる確かめを書いた
