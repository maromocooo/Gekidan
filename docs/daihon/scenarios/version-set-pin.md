---
id: version-set-pin
---

## 概要
Daihon を 0.2.0 にしたあとで、Kantoku と Sakka も 0.2.0 にし、2 つが使う Daihon の共通の部品を、その Daihon の決まった commit に固定する（GitHub の Issue #21 の b。オーナー「お勧めの b（Cargo.toml で commit を固定する）にしてください」）。
いまは、Kantoku と Sakka が Daihon の開発用の枝を指している。手元で clone してビルドするときは前から固定されているが、固定の控えを使わずに GitHub から直接入れると、その時点の枝の先頭が使われ、3 つの道具の組み合わせがずれることがある。commit で指せば、どう入れても同じ組み合わせになる。3 つの版の番号もそろえ、使う人が版の表示でどの組み合わせかを確かめられるようにする。
2026-12-10 からは、v0.2.1 を出すために Kantoku と Sakka も 0.2.1 にし、0.2.1 にした Daihon の commit に指し直す（オーナー「直しを main に入れて、v0.2.1 として出します。」）。

## 要件
- r1: `Sakka/Cargo.toml` と `Kantoku/crates/kantoku-core/Cargo.toml` の `daihon-core` は、GitHub の Daihon を 40 桁の commit（`rev`）で指し、`branch` も `tag` も書かない。2 つの `rev` は同じ
- r2: その commit は Daihon の `dev` に入った commit（Gekidan の中の Daihon の履歴にある）で、その commit の `daihon` と `daihon-core` の版が、Kantoku と Sakka の版と同じ（3 つの組み合わせがそろう）
- r3: Sakka と Kantoku の `Cargo.lock` の `daihon-core` は、その commit をその版で指していて、`branch=dev` を指すものは残っていない
- r4: Kantoku の版が書いてある所（`crates/kantoku-cli`・`crates/kantoku-core`・`crates/kantoku-judge`・`src-tauri` の `Cargo.toml`、`Cargo.lock` のそれらの版、`package.json`、`package-lock.json`、`src-tauri/tauri.conf.json`）と、Sakka の版（`Cargo.toml`、`Cargo.lock`）が、全部同じ `0.2.1`
- r5: `kantoku --version`・`kantoku build-info`・`sakka --version`・`sakka build-info` の 1 行めが、それぞれ `kantoku 0.2.1`・`sakka 0.2.1`
- r6: Sakka と Kantoku で `Cargo.toml` と `Cargo.lock` が食い違っておらず、`Cargo.lock` を書き換えずに依存を解決できる
- r7: Kantoku と Sakka の README（英語と日本語）に、`daihon-core` を Daihon の commit で固定していることと、Daihon を上げるときは `Cargo.toml` の `rev` の 1 行を直して `Cargo.lock` を更新することが書いてある

## ステップ

### Step 1: daihon-core を commit で指す
- [auto] s1-c1: リポジトリのルートで `Sakka/Cargo.toml` と `Kantoku/crates/kantoku-core/Cargo.toml` の `daihon-core` で始まる行を読む → どちらの行にも `git = "https://github.com/maromocooo/Daihon"` と、小文字の 16 進 40 桁の `rev = "…"` があり、`branch` と `tag` は無い。2 つの `rev` の値は同じ
  - covers: r1
  - title: Kantoku と Sakka が、Daihon の同じ commit を指している
- [auto] s1-c2: リポジトリのルートで、s1-c1 の `rev` の値を R として `git -C Daihon cat-file -e "R^{commit}"` と `git -C Daihon merge-base --is-ancestor R HEAD` を実行し、`git -C Daihon show R:Cargo.toml` と `git -C Daihon show R:crates/daihon-core/Cargo.toml` の `[package]` の `version` を読む → 2 つのコマンドの終了コードがどちらも 0 で、2 つの版は同じ値で、`Sakka/Cargo.toml` の `[package]` の `version` とも `Kantoku/crates/kantoku-cli/Cargo.toml` の `[package]` の `version` とも同じ
  - covers: r2
  - title: 指している Daihon の commit の版が、Kantoku と Sakka の版と同じ
- [auto] s1-c3: リポジトリのルートで `Sakka/Cargo.lock` と `Kantoku/Cargo.lock` の `name = "daihon-core"` の `[[package]]` を読む → どちらも `source` が `git+https://github.com/maromocooo/Daihon?rev=R#R`（R は s1-c1 の値）で、`version` が s1-c2 で読んだ Daihon の版と同じ。2 つの `Cargo.lock` のどこにも `branch=dev` は無い
  - covers: r3
  - title: 2 つの Cargo.lock も、同じ commit を同じ版で指している

### Step 2: 3 つの版がそろう
- [auto] s2-c1: リポジトリのルートで、`Kantoku` の `crates/kantoku-cli/Cargo.toml`・`crates/kantoku-core/Cargo.toml`・`crates/kantoku-judge/Cargo.toml`・`src-tauri/Cargo.toml` の `[package]` の `version`、`Kantoku/Cargo.lock` の `kantoku-cli`・`kantoku-core`・`kantoku-judge`・`kantoku-app` の `version`、`Kantoku/package.json` の `.version`、`Kantoku/package-lock.json` の `.version` と `.packages[""].version`、`Kantoku/src-tauri/tauri.conf.json` の `.version`、`Sakka/Cargo.toml` の `[package]` の `version`、`Sakka/Cargo.lock` の `sakka` の `version` を読む → どれも同じ値で、その値は版の番号として比べて `0.2.1` 以上
  - covers: r4
  - title: Kantoku と Sakka の版が書いてある所が、全部 0.2.1 以上の同じ値
- [auto] s2-c2: リポジトリのルートで `.tools/bin/kantoku --version`・`.tools/bin/kantoku build-info`・`.tools/bin/sakka --version`・`.tools/bin/sakka build-info` を実行する → 1 行めがそれぞれ `kantoku <版>`・`kantoku <版>`・`sakka <版>`・`sakka <版>` で、`<版>` は s2-c1 で読んだ値と同じ
  - covers: r5
  - title: kantoku と sakka の版の表示が、そろえた版と同じ

### Step 3: Cargo.lock とそろっている
- [auto] s3-c1: リポジトリのルートで `Sakka/Cargo.lock` と `Kantoku/Cargo.lock` を一時フォルダに写してから、`Sakka` と `Kantoku` のそれぞれに入って `cargo metadata --locked --offline --format-version 1 > /dev/null` を実行する → 2 つとも終了コードが 0 で、2 つの `Cargo.lock` はどちらも写しと中身が同じ
  - covers: r6
  - title: commit で指しても、Cargo.lock を書き換えずに依存が解決できる

### Step 4: README の案内
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.md`・`Kantoku/README.ja.md`・`Sakka/README.md`・`Sakka/README.ja.md` を読む → 4 つのどれにも、`daihon-core` と `rev` の両方を含む段落（空行で区切られたまとまり）があり、その段落に `Cargo.lock` もある
  - covers: r7
  - title: README に、Daihon の commit で固定していることと、上げ方が書いてある

## メモ
- 2026-12-06: オーナーの言葉（12/6 朝）から書いた（とりまとめ役の依頼）。「版の番号上げの修正ループを 1 本。Daihon を 0.1.1 にしてから、Kantoku と Sakka を 0.1.1 にし、daihon-core をその Daihon の commit に固定する（#21 の b と、3 つの組み合わせをそろえることを、この回で一緒に）。」「#21 は、お勧めの b（Cargo.toml で commit を固定する）にしてください。」「版は 0.1.1 に上げてください。」
- daihon-version-up（Daihon の分）を先に通して Daihon の `dev` に入れ、push したあとで、この行を回す。2 本に分けた理由は daihon-version-up のメモ。after は付けていない（オーナーの指示）。この行を先に回すと、指せる 0.1.1 の commit がまだ無いので s1-c2 で落ちる。
- **指す commit**: daihon-version-up を `dev` に入れたあとの `dev` の先頭（merge の commit）。それがそのまま Daihon の `main` に早送りされ、`v0.1.1` の tag が付く。台本を書く時点では番号が分からないので、チェックは commit の番号を決め打たず、「Daihon の履歴にあり、その commit の版が Kantoku と Sakka の版と同じ」で見る（s1-c2）。sakka-agent-mark が Daihon を変えた場合も、先に入るのでその commit に入っている（sakka-agent-mark は Daihon を変えない作りにしている）。
- その commit が GitHub に push 済みであることは、手元のチェックでは見ない（s1-c2 は手元の Daihon の履歴を見る）。push していないと、修正ループの開発役が `Cargo.lock` を更新できない（cargo は GitHub から取る）ので、着手の前にとりまとめ役が push する。merge のあとの Kantoku と Sakka の CI が、GitHub から取ってビルドできることを確かめる。
- s1-c2 は Gekidan の中の Daihon の git の履歴を読む。見張りの写しで Daihon の git の管理フォルダが読めないときは「この環境では確かめられない」（終了コード 77）として、読めた上で合わないときだけ落ちたとする（作り方は縛らない）。
- 版のチェック（s1-c2・s1-c3・s2-c1・s2-c2）は `0.1.1` と決め打たず、「0.1.1 以上で、全部が同じ値」と「Daihon の commit の版と同じ」を見る（Sakka の判断）。次に 3 つの版をそろえて上げたときにも落ちないようにするため（前回の #36 の反省。daihon-version-up のメモ）。直す前（0.1.0、`branch = "dev"`）では s1-c1・s1-c2・s1-c3・s2-c1・s2-c2・s4-c1 が落ちる。s3-c1 は直す前でも通る（食い違いが無いことを守るチェック）。
- s3-c1 の `--offline` は、R の Daihon が手元の cargo のキャッシュに無いと落ちる。開発役が `Cargo.lock` を更新したときに取り込まれるので、ふつうはある見込み。キャッシュに無くて落ちたときは「この環境では確かめられない」（終了コード 77）として、`--locked` の食い違いの文（lock file needs to be updated）が出たときだけ落ちたとする。Kantoku はワークスペースにデスクトップのアプリ（`src-tauri`）を含むので、その依存もキャッシュに要る（手元ではアプリを `npm run tauri dev` で起動したことがある）。
- Kantoku のアプリ（`src-tauri`）は CI でビルドしていない。版の数字をそろえるだけ（とりまとめ役の代理回答）。
- README の置き場所は任せる（とりまとめ役の代理回答）。英語の文には、コードブロックの外にひらがなとカタカナを書かない（readme-english の s1-c1）。`daihon-core` を指す行の書き方を README に載せるなら、コードブロックの中の `rev` の値は本物の commit でなく、置き換える印の形でもよい（チェックは値を見ない）。
- 前からあるチェックで、版や指し方の値を期待に書いているものは無い（とりまとめ役が確かめた事実。`copy-build-no-stale` と `fix-tool-fresh` の再実行用スクリプトの `0.1.0` は、試験用に作る偽の道具の版。`linux-ci-pass/s3-c1` の `branch=dev` は README の CI の印の話）。
- `--locked` なしで `cargo install --git` したときに本当に R が使われるかは、手元でネットにつながずには確かめられないので、チェックにしない（`Cargo.toml` が `rev` だけを書いていることを s1-c1 で見る）。
- リスクフラグの条件にはどれも当たらない（版の番号と依存の指し方を書き換えるだけ。git の依存を commit で指す形は Cargo の決まった使い方。GitHub から取ることは、前の yaml-crate-swap・deps-vuln-bump と同じく `third-party-app` に数えない）。P1 はオーナーの名指しで、v0.1.1 の前に入れるため。
- 2026-12-08: 0.2.0 に上げるために書き直した（とりまとめ役の依頼。オーナーの言葉「版は 0.2.0 にしてください。」「f. 版上げ（0.2.0。Daihon を先に上げ、Kantoku・Sakka・gekidan をそろえる）→ main に早送り → tag。」）。新しい行を足さず、この行を書き直した（同じことを確かめる行を 2 組持たないため。とりまとめ役の代理の答えのとおり）。上の 0.1.1 のときのメモは経緯として残す。
  - 変えたのは概要の版、r4・r5 の文、s2-c1 の下限（`0.1.1` 以上 → `0.2.0` 以上）と見出しだけ。ほかのチェックは版の数字を持たず、「同じ値」と「指す commit の版と同じ」を見るので変えていない。
  - **直す前に落ちるもの**: いま（Kantoku・Sakka とも 0.1.1、`cdd0648` を指す）は s2-c1 だけが落ちる（s1-c2 は、`cdd0648` の Daihon も 0.1.1 なので通る）。Kantoku と Sakka を 0.2.0 にして `rev` を古いままにすると、s1-c2 が落ちる（指す commit の版 0.1.1 と合わない）。0.2.0 に上げた Daihon の commit に `rev` と `Cargo.lock` を向けると、全部が通る。commit の番号は決め打たない（とりまとめ役の代理の答えのとおり。0.1.1 のときと同じ）。
  - **指す commit**: daihon-version-up の直しを Daihon の `dev` に入れたあとの commit（とりまとめ役が push し、CI が通ってから、この行を回す）。`cdd0648` から新しい commit に移ると、そのあいだの Daihon の直し（`dev` の先頭は `6352be5` で `cdd0648` より新しい）も Kantoku と Sakka に入る。共通の部品の使い方が変わっていてビルドやテストが落ちたら、合わせるのはこの行の開発役の仕事（Kantoku と Sakka の側で直す。Daihon は変えない）。
  - `gekidan` の版は、この行に足さず gekidan-version-up にした（gekidan は Daihon に依存せず、直すリポジトリも Gekidan で別なので、1 本を小さくするため。Sakka の判断）。
  - 作る順: daihon-version-up → gekidan-version-up → この行（一覧の並び）。after は付けていない（0.1.1 のときのオーナーの指示に合わせた）。
  - 前からあるチェックで、本物の版（`0.1.1`・gekidan の `0.1.0`）を期待に書いているものは、この行と daihon-version-up のほかに無かった（Sakka が台本の全部のチェックの行を探した。`fix-tool-fresh` などの `0.1.0` は試験用の偽の道具の版、`sakka-agent-mark`・`script-keep-mark`・`dev-everywhere`・`fix-queue-reason`・`fix-queue-request` の `0.1.1` は概要かメモの経緯なので直していない）。
- 2026-12-10: 0.2.1 に上げるために書き直した（とりまとめ役の依頼。オーナーの言葉は daihon-version-up のメモ）。新しい行を足さずにこの行を書き直した（daihon-version-up と同じ理由）。
  - 変えたのは概要に足した 1 文、r4・r5 の文、s2-c1 の下限（`0.2.0` 以上 → `0.2.1` 以上）と見出しだけ。ほかのチェックは版の数字を持たず、「同じ値」と「指す commit の版と同じ」を見るので変えていない。
  - **直す前に落ちるもの**: いま（Kantoku・Sakka とも 0.2.0、`bed8a4a` を指す）は s2-c1 が落ちる。Kantoku と Sakka を 0.2.1 にして `rev` を古いままにすると、s1-c2 も落ちる（指す commit の版 0.2.0 と合わない）。0.2.1 に上げた Daihon の commit に `rev` と `Cargo.lock` を向けると、全部が通る。commit の番号は決め打たない（前と同じ）。
  - **指す commit**: daihon-version-up の直しを Daihon の `dev` に入れたあとの commit（とりまとめ役が push し、CI が通ってから、この行を回す）。その commit には example-deadline-steady と yanked-crates-swap の Daihon の分も入っている。Kantoku と Sakka の指し直しはこの行の 1 回だけにした（yanked-crates-swap のメモ。依頼では「2 と 3 のどちらでもよい」）。
  - 指し直しで `Cargo.lock` が動くのは `daihon-core` の指す先と、Kantoku・Sakka の自分の版だけの見込み（Daihon の `Cargo.toml` の依存は 0.2.0 から変わらない）。ほかの部品が動いたら、作業の報告に名前と版を書く。yanked-crates-swap で入れ替えた版は戻さない（`cargo update -p daihon-core` だけを打つ）。

## 変更の要約
- 2026-12-06: Kantoku と Sakka を 0.1.1 にし、Daihon の commit に固定する確かめを書いた
- 2026-12-08: 確かめる版を 0.1.1 から 0.2.0 に上げた
- 2026-12-10: 確かめる版を 0.2.0 から 0.2.1 に上げた
