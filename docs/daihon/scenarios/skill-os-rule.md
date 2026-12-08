---
id: skill-os-rule
---

## 概要
Gekidan 自身の台本には、Sakka が書いたチェックの文そのものに macOS にしかない道具が入っているものがある（portable-scripts の概要）。チェックの文に入っていると、強いモデルはそのとおりにスクリプトを書くので、スクリプトの側の決まりだけでは防げない。
オーナーの言葉（12/3）: 決まり「OS に依存するコマンドは避け、使うときは別の OS では終了コード 77 で抜ける」は、Sakka のスキルと、Kantoku が強いモデルにスクリプトを書かせるときの指示の両方に入れる（「両方に入れる形で OK」）。
この行では、Sakka の側（スキルの、チェックの文を書くときの決まり）にその決まりを入れる。Kantoku の側は script-os-rule で入れる。Sakka が実際に使う文（実行ファイルに入ってプロンプトになる文と、エージェントに入れるスキル）にも、同じ文が入る。

## 要件
- r1: Sakka のスキルの `SKILL.md` の、チェックの文を書くときの決まり（詳細を書く章、5 章）に「OS に依存するコマンドは避け、使うときは別の OS では終了コード 77 で抜ける」がある（portable-scripts の r4）
- r2: `sakka` の実行ファイルが使う文（`sakka prompt` の出力と、`sakka install` でエージェントに入れたスキルのファイル）が、r1 を直したあとのスキルの文と同じになっている

## ステップ

### Step 1: スキルの文
- [auto] s1-c1: リポジトリのルートで `Sakka/skills/sakka/SKILL.md` の `## 5.` で始まる見出しの節（次の `## ` 見出しの前まで）を読む → 節の中に、`OS に依存` と `77` をどちらも含む行がある
  - covers: r1
  - title: スキルの文に、OS に依存するコマンドを避ける決まりがある

### Step 2: 実行ファイルが使う文
- [auto] s2-c1: リポジトリのルートで `ROOT=$(pwd); W=$(mktemp -d); mkdir -p "$W/app" && cd "$W/app" && git init -q` のあと、`PATH="$ROOT/.tools/bin:$PATH" sakka prompt --root . > "$W/prompt.txt"` と `PATH="$ROOT/.tools/bin:$PATH" sakka install --target claude --root .` を実行する → `prompt.txt` に、s1-c1 で見つけた `OS に依存` と `77` を含む行が、そのままの文で入っている。`cmp .claude/skills/sakka/SKILL.md "$ROOT/Sakka/skills/sakka/SKILL.md"` の終了コードが 0
  - covers: r2
  - title: プロンプトとエージェントに入れたスキルにも、直した文が入る

## メモ
- 2026-12-09: portable-scripts から分けた行（とりまとめ役の依頼。分け方は代理の答えをもとにした Sakka の判断）。r1 は portable-scripts の r4 と同じ中身。要件の中身（12/3 にオーナーが決めたこと）は変えていない。portable-scripts の r4 は残っていて、portable-scripts の s1-c1 が、この行が入ったあとに確かめ直す。
- 形は skill-env-i-form にそろえた（チェックの 2 つとも同じ見方）。スキルの文の言い回しはチェックで縛りきれないので、キーワードが同じ行にあることで見る。文は開発役が書き、とりまとめ役が r1 の中身になっているかをレビューで読む。
- スキルは Gekidan 以外のプロダクトのリポジトリにも入る。どの OS でも回る台本を書くことは、どのプロジェクトでも同じ決まりでよい（Sakka の読み）。
- s2-c1 は、実行ファイルを作り直さないと落ちる（スキルの文は実行ファイルに入るため）。確かめる前に Sakka で `cargo build --release` が要る（skill-env-i-form と同じ）。
- **直す前のコードで落ちるか**（オーナーの決まり）: いまの `SKILL.md` には `77` の語が無い（Sakka が作業中のフォルダで確かめた）ので、s1-c1 は落ちる。s2-c1 も、s1-c1 で見つける行が無いので落ちる。修正ループの前に、とりまとめ役が直す前の道具で落ちることを見る。
- 決まりの文に、macOS にしかない道具の例（`textutil` など）を書くかは任せる（スキルは Gekidan の台本の外なので、portable-scripts の s2-c1 には当たらない）。
- リスクフラグの条件にはどれも当たらない（スキルの文の直し）。先行調査は作らない。P2 は portable-scripts に合わせた。

## 変更の要約
- 2026-12-09: portable-scripts から分け、スキルに OS の決まりが入ることの確かめを書いた
