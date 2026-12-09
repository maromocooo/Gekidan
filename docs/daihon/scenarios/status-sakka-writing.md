---
id: status-sakka-writing
---

## 概要
Issue #81。デーモンが Sakka の書き終わりを待つようになると（daemon-wait-sakka）、頼んだあとに修正ループがすぐ始まらないことがある。オーナーがいつも見る 1 か所（様子を見る）で、どのプロジェクトで Sakka が書いている最中かが分かるようにする。
オーナーの言葉（2026-12-09）「#81（Sakka が書いている最中に、デーモンが次の 1 本を始める）は、秘書に開発を頼む使い方で日常的に起きるので、早めに直してください。順は、readme-ci-badge と ci-result-record の前にしてください。」
入口は、Sakka が置く「書いている」印（sakka-writing-mark）を読むだけで、消したり書き換えたりしない。

## 要件
- r1: `gekidan status` で、登録したプロジェクトに `.kantoku/sakka-writing.json` があり、その `pid` のプロセスが動いていれば、そのプロジェクトに「Sakka が台本を書いている」ことが、印の `command` と `started_at` つきで出る。`--json` では、そのプロジェクトの `sakka_writing` が `command` と `started_at` を持つオブジェクト
- r2: 印が無い、読めない、`pid` のプロセスが動いていない（古い印）ときは出ない。`--json` の `sakka_writing` は `null`
- r3: 入口は印のファイルを読むだけで、消さない・書き換えない

## ステップ

### Step 1: 様子を見るに、書いている最中が出る
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"` で gekidan のビルドの置き場を自分用の場所に決めてから `scripts/build-gekidan.sh; echo "exit=$?"` を実行し、`G="$(scripts/tools-dir.sh)/gekidan"` とする。`D=$(mktemp -d); export GEKIDAN_HOME="$D/home"` とし、見本を 2 つ写して（`cp -R Daihon/examples/v2 "$D/a"`、同じく `"$D/b"`）、それぞれ `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` とする。`"$G" project add "$D/a" --name app-a` と `"$G" project add "$D/b" --name app-b` を実行する。`sleep 60 & P=$!` で動いているプロセスを 1 つ作り、`sh -c 'exit 0' & Q=$!; wait $Q` で終わらせたプロセスの番号 `$Q` を控える。`$D/a/.kantoku/sakka-writing.json` を `{"pid":<$P>,"command":"brief","started_at":"2026-12-09T10:00:00+09:00"}`、`$D/b/.kantoku/sakka-writing.json` を `{"pid":<$Q>,"command":"answer","started_at":"2026-12-09T09:00:00+09:00"}` にする（`.kantoku` が無ければ作る）。`PATH="$ROOT/.tools/bin:$PATH" "$G" status --json > "$D/st.json"; echo "exit=$?"` と `PATH="$ROOT/.tools/bin:$PATH" "$G" status > "$D/st.txt"` を実行し、最後に `kill $P` で止める → どちらも `exit=0`（ビルドを含む）。`st.json` の `.projects` で `name` が `app-a` の要素の `.sakka_writing.command` が `brief`、`.sakka_writing.started_at` に `10:00` がある。`name` が `app-b` の要素の `.sakka_writing` が `null`。`st.txt` に `Sakka が台本を書いている` を含む行がちょうど 1 つあり、その行に `brief` がある。2 つの印のファイルはどちらも残っていて、中身は書いたときのまま
  - covers: r1, r2, r3
  - title: Sakka が書いている最中のプロジェクトが、様子を見るに出る

## メモ
- 2026-12-09: Issue #81 から作った行（とりまとめ役の依頼。オーナーの言葉は概要に写した）。直すのは Gekidan の入口 `gekidan` だけ。分け方と作る順は sakka-writing-mark のメモ。
- 入口は、ほかの道具の `--json` を読む決まり（gekidan-status）だが、印のファイルを直接読むのは入口の預かり（gekidan-ask-hold）がデーモンの印 `.kantoku/auto-fix-running.json` を読むのと同じ扱いにした（Sakka の判断）。`kantoku daemon status --json` から読む形にすると、デーモンを有効にしていないプロジェクトでは出なくなるため。
- 「デーモンが Sakka を待っている」まで出すか（デーモンの状況を読む）は、この行に入れていない。書いている最中が出れば、修正ループが始まらない理由は読めるため（Sakka の判断）。
- 直す前の入口には `sakka_writing` が無いので、s1-c1 は落ちる。
- `gekidan` をビルドするチェックは、12/9 の決まりのとおり自分用のビルドの置き場（`.tmp/gekidan-target`）を使う。本物のモデルは呼ばない（`gekidan status` は道具の `--json` と印を読むだけ）。チェックの文の道具は POSIX のものだけで、OS で分けるところは無い。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中でファイルを読むだけ）。after: gekidan-status（様子を見るの上に足す）、sakka-writing-mark。

## 変更の要約
- 2026-12-09: 様子を見るに Sakka が書いている最中が出る確かめを書いた
