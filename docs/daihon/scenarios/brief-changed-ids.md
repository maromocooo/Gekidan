---
id: brief-changed-ids
---

## 概要
ほかのエージェント（とりまとめ役や秘書）が Sakka を 1 回回すと、結果の JSON に今回の差分が 1 行ずつの文で返る。呼んだ側が「どの行を足した・変えたか」を知るには、その文を読み解くか、commit の題と差分を読むしかない。入口の「頼む」「答える」は文を自前で読み解いて順番待ちに入れる行を拾っているが、文の形が変わると黙って拾えなくなる。
オーナーの答え（12/7 の 24 個の質問の 24 番）は「はい」。新しい行は tag のあとでよい。
この行では、1 回回した結果の JSON と問答の一覧に、足した・変えた・見送った・消したシナリオの id を、文とは別の並びで出す。並びは差分を作った元の中身から作り、文を読み解かない。今までの差分の文はそのまま残す。

## 要件
- r1: `sakka brief --json` と `sakka answer --json` の出力に、キー `changed_ids` がある。値はキーがちょうど `added`・`changed`・`declined`・`removed` のオブジェクトで、どれもシナリオの id の配列（並びは差分の行の順、同じ id は 1 回だけ）
- r2: `added` は今回の回で一覧に足したシナリオ、`changed` は 1 行の欄（説明・優先度・ペルソナ・`risk`・`after`・`tags`）を変えた・詳細を書いた・チェックを足した／変えた／消した・見送りから戻したシナリオ、`declined` は見送りに移したシナリオ、`removed` は見送りを通さずに一覧から消したシナリオ。ペルソナと先行調査は入れない
- r3: 並びは、今回の差分を作った元の中身（`daihon-core` の差分の項目）から作り、差分の文（`changes`）を読み解かない。`changes` の中身と形は今までどおり
- r4: 何も変えなかった回は、4 つとも空の配列。形式チェックのエラーで書けなかった回（`ok` が `false`）も、キーと形は同じ
- r5: `sakka sessions --json` の各問答にも、その回の `changed_ids` が同じ形である
- r6: Sakka の README（英語と日本語）の、1 回回す口の JSON の例と説明に `changed_ids` と 4 つのキーがある。英語の README のコードブロックの外にひらがなとカタカナを書かない

## ステップ

### Step 1: 1 回回した結果に、変えたシナリオの id が並ぶ
- [auto] s1-c1: リポジトリのルートで、sakka-in-agent の s1-c1 と同じ準備と依頼のファイルを作る。代役は、sakka-in-agent の s1-c1 の代役の動き（`session-rename` の行を足し、質問の囲みを出す）に加えて、一覧の `session-archive` の行の説明の `一覧を短く保つ` を `一覧を短く保ち、あとで探せる` に変え、`hotkey-resume` の行とその補助行 3 行を `## シナリオ` から消して、`## 見送り` の見出しの直後に ``- `hotkey-resume` [P2] @solo-dev: キーボードショートカット 1 つで、直前のセッションの状態を呼び出す`` と `  - reason: 試しの見送り` の 2 行を足すものにする。目印の無いシェルで `SAKKA_AGENT_ONESHOT_CMD="sh $W/agent.sh" PATH="$ROOT/.tools/bin:$PATH" sakka brief "$W/brief.md" --json --root . > "$W/out.json"; echo "exit=$?"` を実行し、続けて `PATH="$ROOT/.tools/bin:$PATH" sakka sessions --json --root . > "$W/ss.json"` を実行する → `exit=0`。`jq -c '.changed_ids' "$W/out.json"` が `{"added":["session-rename"],"changed":["session-archive"],"declined":["hotkey-resume"],"removed":[]}`。`.changes` に `+ session-rename` で始まる要素と、`- hotkey-resume → 見送り` で始まる要素がある。`jq -c '.sessions[0].changed_ids' "$W/ss.json"` が `out.json` の `.changed_ids` と同じ
  - covers: r1, r2, r3, r5
  - title: 足した・変えた・見送った行の id が、文とは別の並びで返る
- [auto] s1-c2: リポジトリのルートで、sakka-answer の s1-c1 と同じ流れ（`sakka brief` のあと、`session-tag` の行を足す代役で `sakka answer` を打つ）を実行し、`out1.json` と `out2.json` を読む → `jq -c '.changed_ids' "$W/out2.json"` が `{"added":["session-tag"],"changed":[],"declined":[],"removed":[]}` で、`jq -c '.changed_ids.added' "$W/out1.json"` が `["session-rename"]`
  - covers: r1, r2
  - title: 答えて続きを書いた回も、その回の id が同じ形で返る
- [auto] s1-c3: リポジトリのルートで、sakka-in-agent の s1-c1 と同じ準備をし、代役を (a) 一覧を何も変えずに質問の囲みだけを出すもの、(b) sakka-in-agent の s1-c3 と同じく形の合わない 1 行を足すもの、の 2 通りにして、それぞれ別の写しで同じ `sakka brief` を `--json` 付きで実行する → (a) は `.ok` が `true` で、`jq -c '.changed_ids'` が `{"added":[],"changed":[],"declined":[],"removed":[]}`。(b) は `.ok` が `false` で、`jq -c '.changed_ids | keys'` が `["added","changed","declined","removed"]`
  - covers: r4
  - title: 何も変えなかった回と書けなかった回も、同じ形の並びが返る

### Step 2: README
- [auto] s2-c1: リポジトリのルートで `Sakka/README.md` と `Sakka/README.ja.md` の、`sakka brief` を見出しに含む節（`### ` 見出しの範囲）を読む → どちらの節にも `"changed_ids"` と、`added`・`changed`・`declined`・`removed` がある。`Sakka/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r6
  - title: README に、変えたシナリオの id の並びが書いてある

## メモ
- 2026-12-11（9 時台。とりまとめ役の依頼で詳細を書いた）。材料は、オーナーの 12/7 の答え（24 個の質問の 24 番「はい」。一覧のメモ「v0.2.0 の前に」）と、12/8 昼のオーナーの順「(8) 小さな 3 本 と #75」（本人の言葉を、とりまとめ役が取り次いだもの）。質問の元の文は台本に残っていないので、行の 1 行（「足した・変えたシナリオの id が並び、呼んだ側が拾える」）から書いた。
- 事実（とりまとめ役が確かめたもの）: 入口（`gekidan ask`・`gekidan answer`）は、Sakka が変えた行を、待つ行が入っていれば自分で順番待ちに入れる。1 回きりの Sakka（`sakka brief`・`sakka answer`）を、とりまとめ役が直接呼ぶときは、どの行が足された・変わったかを、commit の題と差分から読んでいる。
- 事実（Sakka がコードを読んで確かめたもの）: Sakka の結果の JSON は `Sakka/src/main.rs` の `finish_round` で組まれ、`changes` は `daihon-core` の差分の項目を文にしたもの（`render_diff`）だけ。入口は `gekidan/src/ask.rs` の `scenario_ids` で、`+ ` か `~ ` で始まる文から id を切り出している。
- **仮決め（オーナーの追認待ち）**: キーの名前 `changed_ids` と 4 つの並び（`added`・`changed`・`declined`・`removed`）。見送りから戻した行は `changed` に入れた（呼んだ側が順番待ちに入れる候補になるため）。ペルソナと先行調査は入れない（行の 1 行が「シナリオの id」のため。要るなら別に足す）。
- 入口が文を読み解くのをやめて `changed_ids` を読む形に変えるのは、この行に入れていない（直すリポジトリが違い、入口の前からあるテスト `scenario_ids` の行を書き換えることになるため）。変えるなら別の行にする。
- `sakka summary` と `daihon diff` の出力は変えない。
- チェックは sakka-in-agent・sakka-answer と同じ代役（`sh` の小さなスクリプト）で確かめ、本物のモデルは呼ばない。見本は写して使う。s1-c1 の代役が消す `hotkey-resume` は、どの行の `after` からも指されていないので、見送りに移しても写しの形式チェックはエラーにならない（`spike:global-hotkey` が使われなくなる警告だけ）。
- 直す前の道具で落ちるか: s1-c1〜s1-c3 は `changed_ids` のキーが無いので落ちる。s2-c1 は README に `"changed_ids"` が無いので落ちる。
- 作る側への決まり: 前からあるテストのコードの行は、消さない・書き換えない（守りのチェック 3 つが見ている）。新しい動きは新しいテストで確かめる。Sakka の前からあるテストで、結果の JSON のキーをちょうどの並びで見ているものがあれば、書き換えずに、とりまとめ役に名前を伝える（Sakka はテストのコードまでは読んでいない）。
- 前からある行とのつながり: sakka-in-agent の r5 は JSON にあるキーを並べた要件で、キーが増えても崩れない。sakka-in-agent・sakka-answer のチェックは、ある要素を見るだけで、キーの数を見ていない。そのため前からあるチェックの文は変えていない。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、代役のエージェントだけ）。先行調査は作らない。v0.2.1 には入れない。
- 前提（after）は前のまま sakka-in-agent（通っている）。

## 変更の要約
- 2026-12-11: 1 回回した結果に、変えたシナリオの id の並びが返る確かめを書いた
