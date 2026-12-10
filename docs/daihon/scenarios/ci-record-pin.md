---
id: ci-record-pin
---

## 概要
ci-result-record で、Daihon の共通の部品が CI の記録（先行調査の結果の CI の記録と、CI の run の記録の置き場）を読めるようになる。Kantoku と Sakka は共通の部品を Daihon の決まった commit で指しているので、指す先が古いままだと、台本に CI の記録が入ったときに、Kantoku の見張りや Sakka の要約がそれを読めないおそれがある。
この行では、Kantoku と Sakka が指す Daihon を、CI の記録の入ったあとの commit に合わせ直し、CI の記録のある台本を、2 つとも今までどおり読めるようにする。ほかの依存は動かさず、2 つは今までどおりネットなしでビルドでき、いまある確かめが落ちない。
Gekidan の台本に CI の記録を書くのは、この行が入ってから（とりまとめ役）。

## 要件
- r1: Kantoku と Sakka が `daihon-core` で指す Daihon の commit（`rev`）は 2 つで同じで、Daihon の履歴にあり、その commit の `crates/daihon-core` に CI の記録の形がある（`run_checked` を含む）
- r2: CI の記録（`by: ci` の先行調査の結果と、CI の run の記録）のある台本を、Kantoku の先行調査の一覧と Sakka のプロンプトの組み立てが、形式のエラーにせずに読む。`by: ci` の可は、可として出る
- r3: Sakka は `Cargo.lock` を書き換えずにネットなしでビルドでき、いまある確かめがどれも落ちない
- r4: Kantoku は、デスクトップのアプリを含めて `Cargo.lock` を書き換えずにネットなしでビルドでき、`kantoku-core` にいまある確かめがどれも落ちない

## ステップ

### Step 1: CI の記録の入った Daihon を指す
- [auto] s1-c1: リポジトリのルートで、`Sakka/Cargo.toml` と `Kantoku/crates/kantoku-core/Cargo.toml` の `daihon-core` で始まる行の `rev` の値を読み、Sakka のほうを R として `git -C Daihon cat-file -e "R^{commit}"`・`git -C Daihon merge-base --is-ancestor R HEAD`・`git -C Daihon grep -q run_checked R -- crates/daihon-core` を実行する → 2 つの `rev` が同じで、3 つのコマンドの終了コードがどれも 0
  - covers: r1
  - title: Kantoku と Sakka が、CI の記録の入った Daihon を指している

### Step 2: CI の記録のある台本を、Kantoku と Sakka が読める
- [auto] s2-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さず（`unset` も `env -u` も使わず）に何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、ci-result-record の準備 C（`Daihon/examples/v2` を一時フォルダに写して git に入れ、`PATH` の頭に `$ROOT/.tools/bin` を足す）のあと、`DAIHON_AGENT=ci-test` を付けて ci-result-record の s2-c1 の `notify-permission` のコマンドと s1-c1 の 1 つめの記録のコマンドを実行してから、`kantoku spike list --root . --json > "$D/spikes.json"; echo "k=$?"` と `sakka prompt --root . > "$D/prompt.txt"; echo "s=$?"` を実行する → `k=0` で、`spikes.json` の `notify-permission` の結果が可（`go`）。`s=0` で、`prompt.txt` の `spike:notify-permission` を含む行に「可」がある。`spikes.json` の全体と、`prompt.txt` のうち今の台本の要約の章（`# 3. 今の台本` の行から `# 4. 形式の仕様` で始まる行の手前まで）のどちらにも、`V2-STATE-RECORD` と `V2-LAYOUT-UNKNOWN` が無い
  - covers: r2
  - title: CI の記録のある台本を、Kantoku と Sakka がエラーにせずに読む

### Step 3: 合わせ直したあとも、今までどおりビルドでき、確かめが落ちない
- [auto] s3-c1: リポジトリのルートで `Sakka/Cargo.lock` を一時フォルダに写してから、`Sakka` に入って `cargo build --offline --locked` を実行し、続けて `cargo test --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Sakka/Cargo.lock` は写しと中身が同じ
  - covers: r3
  - title: Sakka が Cargo.lock を書き換えずにビルドでき、確かめが全部通る
- [auto] s3-c2: リポジトリのルートで `Kantoku/Cargo.lock` を一時フォルダに写してから、`Kantoku` に入って `cargo build --workspace --offline --locked` を実行し、続けて `cargo test -p kantoku-core --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Kantoku/Cargo.lock` は写しと中身が同じ
  - covers: r4
  - title: Kantoku がアプリも含めて Cargo.lock を書き換えずにビルドでき、確かめが通る

## メモ
- 2026-12-11: ci-result-record を書くときに、Sakka の判断で足した行（とりまとめ役の「Kantoku と Sakka が指す Daihon の commit を上げる直しが要るかも、書いてほしい」を受けた）。作る順は readme-ci-badge → ci-result-record → この行 → linux-ci-pass の確かめ。オーナーの言った順（readme-ci-badge → ci-result-record → linux-ci-pass）の間に入れたので、聞きたかったことに出した。
- **作る順**: ci-result-record を回す → とりまとめ役が Daihon の `dev` に入れて push し、CI が通る → この行を回す。Daihon を push する前は、開発役が `Cargo.lock` の `daihon-core` を更新できない（cargo は GitHub から取る。serde-json-pin と同じ）。
- **作る側への決まり**（serde-json-pin に合わせた。Sakka の判断）: `Sakka/Cargo.toml` と `Kantoku/crates/kantoku-core/Cargo.toml` の `daihon-core` の行の `rev` の値だけを、ci-result-record を入れたあとの Daihon の `dev` の先頭の commit に書き換え、2 つの `Cargo.lock` の `daihon-core` の指す先を更新する（`cargo update -p daihon-core` など）。ほかの `cargo update` は打たない。版の番号もほかのソースも変えない見込み。新しい Daihon に合わせて Kantoku か Sakka のソースを直さないと通らないとき（新しい `by` の値を網羅する `match` など）は、その分だけ直し、作業の報告に書く。
- 指している commit を決め打たず、`run_checked` の語がその commit の共通の部品にあるかで見る（次に Daihon を上げても落ちないように）。2 つの `rev` が同じことは version-set-pin の s1-c1 も見ている。
- s1-c1 は Gekidan の中の Daihon の git の履歴を読む。見張りの写しで Daihon の git の管理フォルダが読めないときは「この環境では確かめられない」（終了コード 77）として、読めた上で合わないときだけ落ちたとする（serde-json-pin の s1-c2 と同じ扱い）。
- s2-c1 は、`.tools/bin/` の `kantoku` と `sakka` が、合わせ直したあとのソースで作り直されていることが前提（修正ループの道具の比べ fix-tool-fresh が見る）。古い `daihon-core` が `by: ci` をどう扱うか（エラーにするか、読み飛ばすか）は確かめていない。読み飛ばして通ってしまう場合でも、s1-c1 が直す前は落ちる。
- s3-c1・s3-c2 は serde-json-pin の s2-c1・s2-c2 と同じ形（直す前でも通る、今までどおり動くことを守るチェック）。`--offline` で新しい commit の Daihon が手元の cargo のキャッシュに無くて落ちたときは「この環境では確かめられない」（終了コード 77）として、`--locked` の食い違いの文が出たときと、ビルドか確かめが落ちたときだけ落ちたとする。
- Gekidan の `dev` のサブモジュールの指し直しは、とりまとめ役が行う（CI が通った commit だけ。CLAUDE.md）。
- 2026-12-11: s2-c1 の「コードの名前が無い」を、`prompt.txt` の全体から、今の台本の要約の章（形式チェックのエラーと警告が出る所）だけに絞った（発見 f-20261211-ci-record-pin-stuck-1。`sakka prompt` の出力には形式の仕様の全文が入り、コードの表に 2 つの名前がいつもあるため。とりまとめ役の依頼）。`spikes.json` は形式の仕様を含まないので、全体を見るままにした。同じ形（`sakka prompt` の出力の全体にコードの名前が無いことを見る）のチェックは、ほかの行には無かった（v1-migrate の s2-c1 は、あることを見る）。
- リスクフラグの条件にはどれも当たらない（指す先を合わせ直すだけ。GitHub から取ることは、前の serde-json-pin と同じく `third-party-app` に数えない）。P1 は、linux-ci-pass の残りが待つため。

## 変更の要約
- 2026-12-11: Kantoku と Sakka が CI の記録の入った Daihon を指し、その台本を読める確かめを書いた
- 2026-12-11: Sakka の出力でエラーの名前が無いかを見る所を、台本の要約の章だけに絞った
