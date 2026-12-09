---
id: gekidan-version-up
---

## 概要
v0.2.0 を出す前に、入口の gekidan（親の Gekidan のリポジトリにあるクレート）の版の番号も 0.2.0 にして、Daihon・Kantoku・Sakka とそろえる（オーナー「版上げ（0.2.0。Daihon を先に上げ、Kantoku・Sakka・gekidan をそろえる）」）。
使う人は、gekidan の版の表示を見て、ほかの 3 つの道具と同じ組の版を入れたかを確かめる。
2026-12-10 からは、v0.2.1 を出すために 0.2.1 に上げて、Daihon とそろえる（オーナー「直しを main に入れて、v0.2.1 として出します。」）。

## 要件
- r1: `gekidan/Cargo.toml` の `gekidan` のパッケージの版と、`gekidan/Cargo.lock` の `gekidan` の版が同じ `0.2.1` で、Daihon の `daihon` のパッケージの版とも同じ
- r2: `gekidan --version` と `gekidan build-info` の 1 行めが、パッケージの版と同じ `gekidan 0.2.1` で、`gekidan build-info --json` の `version` も同じ
- r3: gekidan の `Cargo.toml` と `Cargo.lock` が食い違っておらず、`Cargo.lock` を書き換えずに依存を解決できる

## ステップ

### Step 1: 版の番号と表示
- [auto] s1-c1: リポジトリのルートで `gekidan/Cargo.toml` の `[package]` の `version`、`gekidan/Cargo.lock` の `name = "gekidan"` の `[[package]]` の `version`、`Daihon/Cargo.toml` の `[package]` の `version` を読む → 3 つの版がどれも同じ値で、その値は版の番号として比べて `0.2.1` 以上
  - covers: r1
  - title: gekidan の版が 0.2.1 以上で、Daihon の版と同じ
- [auto] s1-c2: リポジトリのルートで `ROOT=$(pwd); export CARGO_TARGET_DIR="$ROOT/.tmp/gekidan-target"` で gekidan のビルドの置き場を自分用の場所に決めてから `scripts/build-gekidan.sh` を実行し、`G="$(scripts/tools-dir.sh)/gekidan"` として `"$G" --version`・`"$G" build-info`・`"$G" build-info --json` を実行する → ビルドの終了コードが 0。`--version` と `build-info` の 1 行めがどちらも `gekidan <版>` で、`build-info --json` の `version` が `<版>` と同じ。`<版>` は `gekidan/Cargo.toml` の `[package]` の `version` と同じ
  - covers: r2
  - title: gekidan の版の表示が、パッケージの版と同じ

### Step 2: Cargo.lock とそろっている
- [auto] s2-c1: リポジトリのルートで `gekidan/Cargo.lock` を一時フォルダに写してから、`gekidan` に入って `cargo metadata --locked --offline --format-version 1 > /dev/null` を実行する → 終了コードが 0 で、`gekidan/Cargo.lock` は写しと中身が同じ
  - covers: r3
  - title: 版を上げても、Cargo.lock を書き換えずに依存が解決できる

## メモ
- 2026-12-08: とりまとめ役の依頼で書いた。オーナーの言葉「版は 0.2.0 にしてください。」「f. 版上げ（0.2.0。Daihon を先に上げ、Kantoku・Sakka・gekidan をそろえる）→ main に早送り → tag。」
- **別の行にした**（Sakka の判断。とりまとめ役の代理の答えは「version-set-pin に足すか、小さな別の行にするか、任せる」）: gekidan は Daihon に依存しておらず、直すのは Gekidan のリポジトリ（version-set-pin は Kantoku と Sakka）なので、1 本を小さくした。いまの版は `gekidan/Cargo.toml` も `gekidan/Cargo.lock` も 0.1.0（とりまとめ役が確かめた事実）。
- **Daihon の版と同じかを見る**（s1-c1。Sakka の判断）: 4 つの道具の版がそろっていることを確かめるため、gekidan の版を、先に上げる Daihon の版（`Daihon/Cargo.toml`）と比べる。Kantoku と Sakka は version-set-pin で、指す Daihon の commit の版と同じかを見るので、これで 4 つがそろう。そのため、この行は daihon-version-up の直しが Daihon の `dev` に入って、Gekidan の中の Daihon がその commit になったあとで回す（push や CI を待たなくてよい。gekidan は GitHub から Daihon を取らないため）。作る順は一覧の並び（daihon-version-up → この行 → version-set-pin）。after は 0.1.1 のときと同じく付けていない。
- 直す前（gekidan 0.1.0、Daihon 0.1.1）では s1-c1 が落ち、s1-c2 は通る（表示はパッケージの版と同じ）。s2-c1 は食い違いが無いことを守るチェックで、直す前でも通る。`Cargo.toml` だけ上げて `Cargo.lock` を直し忘れると、s1-c1 と s2-c1、`--locked` でビルドする s1-c2 が落ちる。
- 版の表示（s1-c2）は、gekidan-build-info の s1-c1 と同じく `scripts/build-gekidan.sh` でビルドし直してから見る（`.tools/bin/` に gekidan のリンクは無い）。
- s2-c1 の `--offline` は、gekidan の依存のクレートが手元の cargo のキャッシュに無いと落ちる。そのときは「この環境では確かめられない」（終了コード 77）として、`--locked` の食い違いの文（lock file needs to be updated）が出たときだけ落ちたとする（daihon-version-up の s2-c1 と同じ扱い）。
- 前からあるチェックで、gekidan の本物の版（`0.1.0`）を期待に書いているものは無い（Sakka が台本の全部のチェックの行を探した。gekidan-build-info などの再実行用スクリプトの `0.1.0` は、試験用に作る偽の道具の版）。README にも版の数字は無い。
- `main` への早送りと tag は台本に書かない（オーナーの OK をもらって、とりまとめ役が行う）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、版の番号を書き換えるだけ）。P1 はオーナーの名指しで、v0.2.0 の前に入れるため。
- 2026-12-09（own-check-gekidan-target の作り方の 2。とりまとめ役の依頼）: s1-c2 を、ビルドする前に置き場（`CARGO_TARGET_DIR`）をリポジトリのルートの `.tmp/gekidan-target` に決める書き方にした（いまのスクリプトはもう一時フォルダを置き場にしていたが、文には書いていなかった）。見張りの写しの中でビルドしても、作業中のフォルダと共有する `target` の gekidan を上書きしないため。期待・要件・行の説明は変えていない。直す前の道具でも直したあとの道具でも通る（置き場が変わるだけ）。s1-c2 は検証待ちに戻り、再実行用スクリプトは作り直しになる。
- 2026-12-10: 0.2.1 に上げるために書き直した（とりまとめ役の依頼。オーナーの言葉は daihon-version-up のメモ）。新しい行を足さずにこの行を書き直した（daihon-version-up と同じ理由）。
  - 変えたのは概要に足した 1 文、r1・r2 の文、s1-c1 の下限（`0.2.0` 以上 → `0.2.1` 以上）と見出しだけ。s1-c2・s2-c1 は版の数字を持たない守りのチェックで、変えていない。
  - 直す前（gekidan 0.2.0）は s1-c1 が落ちる（下限に届かないうえ、daihon-version-up のあとは Daihon の 0.2.1 とも合わない）。この行は、daihon-version-up の直しが Gekidan の中の Daihon に入ってから回す（gekidan は GitHub から Daihon を取らないので、push を待たなくてよい）。
  - 前からあるチェックで、gekidan の本物の版（`0.2.0`）を期待に書いているものは、この行のほかに無い（Sakka が台本の全部のチェックの行を探した）。README にも版の数字は無い。

## 変更の要約
- 2026-12-08: gekidan の版を 0.2.0 にそろえる確かめを書いた
- 2026-12-09: gekidan を、手元と共有しない自分用の置き場でビルドする書き方にした
- 2026-12-10: 確かめる版を 0.2.0 から 0.2.1 に上げた
