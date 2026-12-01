---
id: detail-soon
---

## 概要
全部のシナリオに手順を書くと、画面やコマンドが決まる前に書いた手順が実装ですぐ古くなり、台本も読み切れない量に膨らむ。だから、操作手順とチェックは着手が近いシナリオにだけ、Sakka に書かせる。
Sakka は、詳細がなく、待っているものがないシナリオを候補として示し、オーナーが選んだものの要件と「操作 → 期待」のチェックを書く。書いた詳細は形式チェックを通り、今回の差分に出て、そのまま作業エージェントに渡せる。

## 要件
- r1: 詳細を書く候補として、詳細がなく依存を満たしている行だけが、優先度の高い順に示される
- r2: 対象のシナリオを指定して詳細を書かせられ、一覧にない id は断られる
- r3: Sakka が書いた詳細は、概要に操作手順を書かず、要件をすべてチェックで覆い、形式チェックを通る
- r4: 詳細を書いたことが今回の差分に出て、作業エージェント向けの文脈にその手順が入る

## ステップ

### Step 1: 書く対象を選ぶ
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-detail && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-detail && cd ~/Gekidan/.tmp/try-detail && perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md && git init -q && git add -A && git commit -qm base && sakka prompt --root . --mode detail` を実行する → 「このセッションでやること」の候補に `session-rename` だけが出て、依存待ちの `session-archive` と、詳細のある `hotkey-resume` は候補に出ない
  - covers: r1
- [auto] s1-c2: 続けて `sakka prompt --root . --mode detail --scenario session-archive` と `sakka prompt --root . --mode detail --scenario nobody` を実行する → 1 つ目は対象のシナリオに `session-archive` の行が出て「詳細はまだありません（`daihon/scenarios/session-archive.md` に作る）」と出る。2 つ目は終了コード 2 で「シナリオ `nobody` は一覧にありません」と出る
  - covers: r2

### Step 2: 詳細を書かせる
- [auto] s2-c1: 続けて `SAKKA_AGENT=claude sakka write --root .` で Sakka と対話し、`session-rename` の詳細を頼んで、問いにはおすすめで答えて終える → `daihon/scenarios/session-rename.md` ができ、締めに `形式チェック（v2）: エラー 0 件` と `~ session-rename: 詳細（要件と手順）を書いた` が出て、`daihon validate` に `session-rename.md` についての `V2-DETAIL-OVERVIEW-CODE`・`V2-REQ-UNCOVERED`・`V2-CHECK-TESTONLY` の警告がない
  - covers: r3, r4
- [auto] s2-c2: 続けて `daihon context --scenario session-rename --for worker` を実行する → s2-c1 で書いた要件とステップ（チェックの操作と期待）が出る
  - covers: r4
