---
id: spike-no-go
---

## 概要
先行調査で「不可」と分かったら、そのまま黙って止めず、オーナーが Sakka と相談して、別のやり方で続けるか、範囲を縮めるか、見送るかを決める。
相談には、問い・結果と根拠・先行調査に書いておいた代替案・待っているシナリオが揃っていて、決めた内容は台本に残り、次に読む差分に出る。

## 要件
- r1: 不可の結果が記録されると、待っているシナリオは着手されないまま、先行調査が不可だと分かる
- r2: Sakka を開くと、不可の先行調査が相談の要るものとして示される
- r3: 相談には、問い・結果と根拠・不可のときの代替案・待っているシナリオが入る
- r4: 決めた内容（見送り・範囲を縮める・別方式）が台本に残り、今回の差分に出る

## ステップ

### Step 1: 不可が分かる
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-nogo && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-nogo && cd ~/Gekidan/.tmp/try-nogo && git init -q && git add -A && git commit -qm base && daihon check spike global-hotkey --no-go --reason '常駐プロセスには実キーボードの入力が届かなかった'` のあと `daihon status` を実行する → 先行調査の欄に `global-hotkey  不可` と出て、`hotkey-resume` の行は `依存待ち: spike:global-hotkey` のまま
  - covers: r1
- [auto] s1-c2: 続けて `sakka prompt --root .` を実行する → 「今の台本の要約」の先行調査に `spike:global-hotkey` 不可と、その下に「相談が要る（代替案・範囲を縮める・見送りのどれにするか）」と出る
  - covers: r2

### Step 2: 相談して決める
- [auto] s2-c1: 続けて `sakka prompt --root . --spike global-hotkey` を実行する → モードが「相談」で、先行調査の問いと「不可のとき」の代替案（端末の中だけで効くショートカットにする・`hotkey-resume` を見送る）、結果の根拠「常駐プロセスには実キーボードの入力が届かなかった」、待っているシナリオ `hotkey-resume` が入っている
  - covers: r3
- [auto] s2-c2: 続けて `SAKKA_AGENT=claude sakka consult --root . --spike global-hotkey` で相談し、`hotkey-resume` を見送ると答えて終える → 締めに `形式チェック（v2）: エラー 0 件` と `- hotkey-resume → 見送り: …` の 1 行が出て、`daihon/scenarios.md` の `## 見送り` に `hotkey-resume` が理由つきで移っている
  - covers: r4
- [manual:feel] s2-c3: s2-c2 の相談の対話をする → 選択肢が 2〜4 つ、それぞれの影響つきで示され、1 画面を読むだけで迷わずに決められる
  - covers: r3
  - title: 不可の先行調査の相談が、1 画面で迷わず決められるか
  - steps: 不可になった先行調査について Sakka と相談する, 示された選択肢を読んで 1 つ選ぶ
  - ok: 選択肢が 2〜4 つ、それぞれの影響つきで出て、1 画面を読むだけで迷わずに決められる

## メモ
- 2026-12-04（未明。とりまとめ役の依頼）: 人の確認 s2-c3 に `title`・`steps`・`ok` を足した（形式の警告 `V2-CHECK-TITLE` を消すため。人の記録は無いので、確かめ直しの手間は増えない）。仮決め（12/4 未明。オーナーの確認待ち）: 文は Sakka が書いた。
