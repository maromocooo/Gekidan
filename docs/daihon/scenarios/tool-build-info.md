---
id: tool-build-info
---

## 概要
修正ループが判定の前に道具の実行ファイルをいまのソースと中身で比べる（fix-tool-fresh）には、Kantoku だけでなく、再実行用スクリプトが打つ Daihon と Sakka の実行ファイルも、作ったときの commit とソースのハッシュを持ち、聞かれたら同じ形で答える必要がある（GitHub の Issue #52 の、Daihon と Sakka の分）。
いまは 3 つの道具とも、版の 1 行しか出さず、作ったときの commit を持っていない。Sakka はスキルの文を実行ファイルの中に入れているので、Rust のソース以外のファイルが変わっただけでも実行ファイルの中身は変わる。それを見落として「同じ」と出ると、古いのに判定が出る。

## 要件
- r1: `daihon build-info` と `sakka build-info` は、`kantoku build-info`（fix-tool-fresh の r1）と同じ形で出す。`--json` では、キーがちょうど `name`・`version`・`commit`・`source`・`source_hash`・`source_hash_now`・`source_check` の 1 つのオブジェクトを出す。`name` はそれぞれ `daihon`・`sakka`、`commit` は 40 桁の 16 進数か `null`、`source` はソースの場所（絶対の場所）、`source_hash` は `sha256:` と 64 桁の 16 進数、`source_hash_now` は同じ形か `null`、`source_check` は `same`・`different`・`unknown` のどれか。終了コードは 0。`--json` なしでは、commit・ソースの場所・ソースのハッシュと、いまのソースと同じか（同じ／違う／比べられない）を出す
- r2: `daihon --version`・`sakka --version` の出力は今までどおり `<名前> <版>` の 1 行で、版は `build-info` の `version` と同じ
- r3: ソースのハッシュの決まりは fix-tool-fresh の r3 と同じ（ソースの場所の中の、`.git` と `target/` と git が無視するものを除いた全部のファイルの、相対の場所と中身から作る。時刻と権限は入らない。git の管理下になければ `.git` と `target/` を除いた全部）。ソースの場所は、Daihon は `daihon-core` を含むリポジトリ全体、Sakka はスキルの文（`skills/`）を含むリポジトリ全体
- r4: 作り直すたびに、そのときのソースのハッシュが実行ファイルに入る（`.rs` 以外のファイル、たとえば Sakka のスキルの文だけが変わったときも）
- r5: 環境変数 `DAIHON_BUILD_SOURCE`・`SAKKA_BUILD_SOURCE` に場所を渡すと、そこをいまのソースとして比べ、`source` にもその場所が出る。その場所が無いときは `source_check` が `unknown`、`source_hash_now` が `null` で、終了コードは 0
- r6: ファイルの時刻は見ない。中身が同じなら、時刻だけが変わっても `same` になる
- r7: Daihon と Sakka の README（英語と日本語）に、`build-info` と、それぞれの環境変数（`DAIHON_BUILD_SOURCE`・`SAKKA_BUILD_SOURCE`）が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: daihon と sakka がビルドの情報を出す
- [auto] s1-c1: リポジトリのルートで、`daihon` と `sakka` のそれぞれについて `<道具> --version`、`<道具> build-info --json`、`<道具> build-info` を実行する → どちらの道具も、`--version` の出力は `<道具> ` で始まる 1 行だけ。`build-info --json` は終了コード 0 で、出力に `jq -c 'keys'` を当てると `["commit","name","source","source_check","source_hash","source_hash_now","version"]`。`name` が道具の名前、`version` が `--version` の版と同じ、`commit` が 40 桁の 16 進数か `null`、`source_hash` が `sha256:` と 64 桁の 16 進数、`source` が `Cargo.toml` のあるフォルダ、`source_check` が `same`。`build-info`（`--json` なし）は終了コード 0 で、出力に `source_hash` と同じ文字の並びと `同じ` がある
  - covers: r1, r2
  - title: daihon と sakka が、kantoku と同じ形でビルドの情報を出す
- [auto] s1-c2: リポジトリのルートで `S=$(daihon build-info --json | jq -r .source); D=$(mktemp -d)` のあと、`$S` の中の git が無視していないファイル（`git -C "$S" ls-files -co --exclude-standard` の出るもの）だけを `$D/src` に写し、`DAIHON_BUILD_SOURCE="$D/src" daihon build-info --json` を実行する。続けて `$D/src` の中の全部のファイルの時刻を 1 日先にして同じものを実行し、続けて `$D/src` の中の `.rs` のファイルを 1 つ選んで末尾に `// changed` の 1 行を足して同じものを実行し、続けてその 1 行を消して同じものを実行し、最後に `DAIHON_BUILD_SOURCE="$D/none" daihon build-info --json` を実行する → 5 回とも終了コード 0。`source_check` は順に `same`・`same`・`different`・`same`・`unknown`。1 回目と 2 回目の `source_hash_now` は `source_hash` と同じで、5 回目の `source_hash_now` は `null`
  - covers: r3, r4, r5, r6
  - title: daihon のソースを写して時刻だけ変えても同じで、中身を 1 行変えると違うと出る
- [auto] s1-c3: リポジトリのルートで `S=$(sakka build-info --json | jq -r .source); D=$(mktemp -d)` のあと、`$S` の中の git が無視していないファイルだけを `$D/src` に写し、`SAKKA_BUILD_SOURCE="$D/src" sakka build-info --json` を実行する。続けて `$D/src` の中の全部のファイルの時刻を 1 日先にして同じものを実行し、続けて `$D/src/skills/sakka/SKILL.md` の末尾に 1 行足して同じものを実行し、続けてその 1 行を消して同じものを実行し、最後に `SAKKA_BUILD_SOURCE="$D/none" sakka build-info --json` を実行する → 5 回とも終了コード 0。`source_check` は順に `same`・`same`・`different`・`same`・`unknown`。5 回目の `source_hash_now` は `null`
  - covers: r3, r4, r5, r6
  - title: sakka はスキルの文だけを変えても違うと出て、時刻だけなら同じ

### Step 2: README に書く
- [auto] s2-c1: リポジトリのルートで `grep -n 'build-info' Daihon/README.ja.md Daihon/README.md Sakka/README.ja.md Sakka/README.md`、`grep -n 'DAIHON_BUILD_SOURCE' Daihon/README.ja.md Daihon/README.md`、`grep -n 'SAKKA_BUILD_SOURCE' Sakka/README.ja.md Sakka/README.md` を実行する → どのファイルにも、`build-info` の行と、そのリポジトリの環境変数の行が 1 行以上ある。`Daihon/README.md` と `Sakka/README.md` の出た行に、ひらがなとカタカナが無い
  - covers: r7
  - title: Daihon と Sakka の README に、build-info と環境変数が書いてある

## メモ
- 2026-12-05（23 時）: とりまとめ役の依頼で書いた。オーナーの言葉は fix-tool-fresh のメモと同じ（#52）。P1 はオーナーの名指しのため。
- fix-tool-fresh と分けた理由も、そちらのメモのとおり（3 つのリポジトリを 1 回の修正ループで直さない）。このシナリオは Daihon と Sakka の 2 つを直すので、修正ループは 2 つのサブモジュールにまたがる。重いと分かったら、Daihon と Sakka でさらに 2 本に分ける（Sakka の分は新しいシナリオに新しい id のチェックとして書き、ここの id は使い回さない）。
- `after` は付けない。fix-tool-fresh が通っていなくても、`daihon` と `sakka` が自分で答えられることは確かめられる（前のシナリオが通っていないと見張られない形にはしない、の指示どおり）。修正ループが本物の `daihon`・`sakka` に聞いて比べる形は、Gekidan の中で打つ `kantoku fix` で毎回起きる（2 本とも通ったあと）。
- 共通の関数を `daihon-core` に置かない理由は fix-tool-fresh のメモと同じ。決まり（r3）は 3 つの道具で同じものを書く。作る側への注意（`build.rs` の走り直し、git の無い所でも落とさない、場所は実体の場所）も fix-tool-fresh のメモと同じ。
- Daihon のソースの場所は、`daihon` の実行ファイルを作るワークスペースの一番上（`daihon-core` を含む）。Daihon のリポジトリには見本（`examples/`）や形式の説明もあり、それも範囲に入る（広めに。`daihon spec` は形式の説明を実行ファイルに入れている見込み）。
- s1-c3 は、Sakka が `include_str!` で入れているスキルの文（`skills/sakka/SKILL.md`）だけを変える。`.rs` しか見ない作りだと「同じ」と出て落ちる（とりまとめ役の事実のとおり、いちばん害の大きい入れ忘れ）。
- s1-c1 の `source_check` が `same` は、いまの実行ファイルがいまのソースから作られていることに頼る（`CLAUDE.md` の、判定の前にビルドし直す決まり）。古いまま見張ると落ちる。それは意図した動き。
- 直す前の道具では、s1-c1〜s1-c3 は `build-info` が無いので落ちる。s2-c1 は README に `build-info` が無いので落ちる。
- リスクフラグの条件にはどれも当たらない。先行調査は作らない。

## 変更の要約
- 2026-12-05: daihon と sakka が同じ形でビルドの情報を出す確かめを書いた
