---
id: write-script
---

## 概要
新しいプロダクトの台本を、オーナーが自分で書かずに、Sakka との対話で作る。何を作りたいか、誰が使うかから始め、仕様・ペルソナ・シナリオ一覧が対話で決まったとおりに台本になる。
対話を終えると、形式チェックの結果と、今回できたものの 1 行ずつの差分が出て、オーナーは読むべき範囲（ペルソナとシナリオの 1 行）だけを読めばよい。Sakka は台本の状態には書き込まず、書き込まれていたら知らせる。

## 要件
- r1: 台本のないリポジトリで Sakka を起動すると、新規作成として始まる
- r2: 対話を終えると、形式チェックの結果と今回の差分が必ず出る
- r3: 対話で決めたことが、仕様・ペルソナ・シナリオ一覧として、形式チェックを通る形で台本になる
- r4: 問いかけは一度に 1〜2 問で、選択肢とおすすめが添えられ、ペルソナから決めていく
- r5: 対話のあいだに台本の状態（`state/`）が変わったら、締めで知らされる

## ステップ

### Step 1: 新しく書き始める
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-write && mkdir ~/Gekidan/.tmp/try-write && cd ~/Gekidan/.tmp/try-write && git init -q && sakka prompt --root .` を実行する → 「このセッションでやること」のモードが「新規作成（台本はまだありません）」で、`daihon init --v2 --project <id>` で雛形を作る案内が入っている
  - covers: r1
- [auto] s1-c2: 続けて `SAKKA_AGENT_CMD="sh -c 'daihon init --v2 --project demo --title demo'" sakka write --root .` を実行する（何も聞かずに雛形だけ作る偽の Sakka）→ 終了コード 0 で、エージェントが終わったあとに「── Sakka の締め ──」と `形式チェック（v2）: エラー 0 件、警告 2 件`（`V2-LIST-EMPTY`・`V2-CONTENT-TODO`）と、今回の差分の行（シナリオはまだないので「今回足した・変えたシナリオ: 変更なし」）が出て、`.daihon.toml`・`daihon/spec.md`・`daihon/scenarios.md` ができている
  - covers: r2
- [auto] s1-c3: `rm -rf ~/Gekidan/.tmp/try-write && mkdir ~/Gekidan/.tmp/try-write && cd ~/Gekidan/.tmp/try-write && git init -q && SAKKA_AGENT=claude sakka write --root .` で Sakka と対話し、「名前を渡すと挨拶を表示する CLI」の台本を頼んで、問いにはおすすめで答えて終える → `daihon/spec.md` の `## 目的` が書かれ、`daihon/personas/` にペルソナが 1 人以上、`daihon/scenarios.md` に稼働中の行が 3 行以上でき、締めに `形式チェック（v2）: エラー 0 件` と、足したシナリオの `+ …` の行と、ペルソナの承認の案内（`daihon approve persona <id>`）が出る
  - covers: r3
- [manual:feel] s1-c4: s1-c3 の対話をする → 最初にペルソナ（使う人）についての問いから始まり、一度に聞かれるのは 1〜2 問で、各問いに 2〜4 個の選択肢とおすすめの理由が付いていて、長い質問票を読まされたと感じない
  - covers: r4
  - title: Sakka の問いかけが、ペルソナから始まり少しずつ聞かれるか
  - steps: 台本のないリポジトリで Sakka に挨拶の CLI の台本を頼む, 問いにおすすめで答えて終える
  - ok: 最初の問いが使う人について、一度に 1〜2 問で、各問いに 2〜4 個の選択肢とおすすめの理由が付き、長い質問票を読まされたと感じない

### Step 2: 状態に書き込んだら知らせる
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-write && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-write && cd ~/Gekidan/.tmp/try-write && git init -q && git add -A && git commit -qm base && SAKKA_AGENT_CMD="sh -c 'echo >> daihon/state/approvals.json'" sakka write --root .` を実行する（状態に書き込む偽の Sakka）→ 締めに「注意: Sakka が書かない場所（state/）が対話のあいだに変わりました」と、`daihon/state/approvals.json` が出る
  - covers: r5

## メモ
- 2026-12-04（未明。とりまとめ役の依頼）: 人の確認 s1-c4 に `title`・`steps`・`ok` を足した（形式の警告 `V2-CHECK-TITLE` を消すため。人の記録は無いので、確かめ直しの手間は増えない）。仮決め（12/4 未明。オーナーの確認待ち）: 文は Sakka が書いた。
