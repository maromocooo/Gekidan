---
id: originals-one-place
---

## 概要
stale-on-testbed で、見張りが「通った」を記録するときに試験台・見本の原本の場所の指紋を残し、台本を読むときに今のファイルと比べて、変わっていれば検証待ちと出せるようになった。ところが、指紋を作る所が 2 か所ある。比べる側は Daihon の共通の部品にあり、残す側の見張りは Kantoku の中に同じ形を自分で書いている。Kantoku と Sakka が指す Daihon の commit が、指紋の口ができる前のままだったためである。
同じ形を 2 か所で持つと、片方だけが変わったときに、試験台が変わっていないのに検証待ちと出たり、変わったのに「通った」のまま出たりする。この行では、Kantoku と Sakka が指す Daihon の commit を指紋の口がある commit に合わせ、見張りが残す指紋も Daihon の共通の部品で作る。見分ける所を 1 か所にする。使う人から見た動きは、今までと変わらない。

## 要件
- r1: Kantoku と Sakka が `daihon-core` で指す Daihon の commit（`rev`）は同じで、Daihon の履歴にあり、その commit の共通の部品に原本の場所の指紋の口（`crates/daihon-core/src/originals.rs` と、`lib.rs` の `pub mod originals;`）がある
- r2: Kantoku の見張りが記録に残す指紋は、Daihon の共通の部品の口（`daihon_core::originals` の `OriginalsStamp::capture`）で作る。`kantoku-core` のソースに、原本の場所のファイルの SHA-256 を自分で計算する所が無く、Kantoku の `Cargo.toml` のどれにも `sha2` の依存が無い
- r3: 見張りが残す指紋の形は今までどおり（`evidence.originals` の `dirs` と `files`、値は `sha256:` と中身の SHA-256）で、原本の場所の中の下のフォルダのファイルやファイルへのリンクを含めて、変わっていないのに検証待ちと出ず、変わったファイルだけが理由に出る
- r4: Kantoku と Sakka は、`Cargo.lock` を書き換えずにネットなしでビルドでき、Sakka のいまある確かめと `kantoku-core` のいまある確かめがどれも落ちない

## ステップ

### Step 1: 指紋の口がある Daihon を指し、Kantoku は自分で指紋を作らない
- [auto] s1-c1: リポジトリのルートで `Sakka/Cargo.toml` と `Kantoku/crates/kantoku-core/Cargo.toml` の `daihon-core` で始まる行の `rev` を読み、その値を R として `git -C Daihon cat-file -e "R^{commit}"`・`git -C Daihon merge-base --is-ancestor R HEAD`・`git -C Daihon cat-file -e "R:crates/daihon-core/src/originals.rs"` を実行し、`git -C Daihon show R:crates/daihon-core/src/lib.rs` を読む → 2 つの `rev` の値は同じで、3 つのコマンドの終了コードがどれも 0 で、`lib.rs` に `pub mod originals;` の行がある
  - covers: r1
  - title: Kantoku と Sakka が、指紋の口がある Daihon の commit を指している
- [auto] s1-c2: リポジトリのルートで `grep -rn -w -e 'sha2' -e 'Sha256' Kantoku/crates/kantoku-core/src; echo "own=$?"` と `grep -n -w 'sha2' Kantoku/Cargo.toml Kantoku/crates/*/Cargo.toml Kantoku/src-tauri/Cargo.toml; echo "dep=$?"` と `grep -rn 'OriginalsStamp::capture' Kantoku/crates/kantoku-core/src; echo "use=$?"` を実行する → 1 つ目と 2 つ目は 1 行も出さずに `own=1`・`dep=1`。3 つ目は 1 行以上出して `use=0`
  - covers: r2
  - title: Kantoku の見張りは、指紋を Daihon の共通の部品で作り、自分で計算しない

### Step 2: 指紋の形と見分け方が今までどおり
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-originals-one && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-originals-one && cd ~/Gekidan/.tmp/try-originals-one && mkdir -p testbed/sub && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli testbed/ && echo メモ > testbed/sub/notes.txt && ln -s sample-cli testbed/link && printf '{ "original_dirs": ["testbed"] }\n' > .kantoku-guard.json && git init -q && git add -A && git commit -qm base && PATH="$PWD/testbed:$PATH" kantoku watch --once --force --no-model --scenario session-start` のあと `daihon status` を実行し、`daihon/state/scenarios/session-start.json` の `s1-c1` の記録の `evidence.originals` を読む → `kantoku watch` で `s1-c1` と `s1-c2` が通ったと出て、`daihon status` には `session-start` の検証待ちのチェックとして `s1-c1`・`s1-c2` が出ない。`evidence.originals` の `dirs` は `testbed` の 1 つだけで、`files` のキーは `testbed/link`・`testbed/sample-cli`・`testbed/sub/notes.txt` のちょうど 3 つ。それぞれの値は `sha256:` のあとに、そのファイル（`testbed/link` は指す先の `testbed/sample-cli`）の中身の SHA-256 の小文字 16 進 64 桁
  - covers: r3
  - title: 見張りが残す指紋の形が今までどおりで、変わっていなければ検証待ちと出ない
- [auto] s2-c2: 続けて `echo 足した >> testbed/sub/notes.txt && daihon status` を実行する（`kantoku watch` は走らせない） → `session-start` の検証待ちのチェックとして `s1-c1` と `s1-c2` が出て、理由として `testbed/sub/notes.txt` が出る。理由に `testbed/sample-cli` と `testbed/link` は出ない
  - covers: r3
  - title: 下のフォルダのファイルを変えると、そのファイルだけを理由に検証待ちと出る

### Step 3: 指し直しても、今までどおりビルドでき、確かめが落ちない
- [auto] s3-c1: リポジトリのルートで `Sakka/Cargo.lock` を一時フォルダに写してから、`Sakka` に入って `cargo build --offline --locked` を実行し、続けて `cargo test --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Sakka/Cargo.lock` は写しと中身が同じ
  - covers: r4
  - title: Sakka が Cargo.lock を書き換えずにビルドでき、確かめが全部通る
- [auto] s3-c2: リポジトリのルートで `Kantoku/Cargo.lock` を一時フォルダに写してから、`Kantoku` に入って `cargo build --workspace --offline --locked` を実行し、続けて `cargo test -p kantoku-core --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Kantoku/Cargo.lock` は写しと中身が同じ
  - covers: r4
  - title: Kantoku がアプリも含めて Cargo.lock を書き換えずにビルドでき、確かめが通る

## メモ
- 2026-12-08: とりまとめ役の依頼で詳細を書いた。要件の 4 つは、とりまとめ役の代理の答え（オーナーの言葉ではない）の案のとおり。事実（Daihon の `dev` の先頭が `bed8a4a` で push 済み・CI 成功、Kantoku と Sakka の `rev` はまだ `d6348aa`、Kantoku の `sha2` は指紋のためだけに足した）は、とりまとめ役が確かめたもの。Sakka も `kantoku-core` の中で `sha2` を使うのは `watch/originals.rs` だけであることを読んで確かめた。
- **commit の番号を決め打たない**（代理の答えのとおり）。s1-c1 は「2 つの `rev` が同じで、その commit に指紋の口がある」で見る。作業中のフォルダと決まった commit を比べる形（前の approve-commit の s3-c2 で、ほかの行を止めた形）にはしていない。次に Daihon をわざと上げて `rev` を動かしても、指紋の口が残っていれば落ちない。
- s1-c1 は Gekidan の中の Daihon の git の履歴を読む。見張りの写しで Daihon の git の管理フォルダが読めないときは「この環境では確かめられない」（終了コード 77）として、読めた上で合わないときだけ落ちたとする（version-set-pin の s1-c2 と同じ扱い）。
- s1-c2 は `kantoku-core` だけを見る。`kantoku-cli` の `source_hash.rs` にある自前の SHA-256 は、ビルドの情報（ソースのハッシュ）のためのもので、原本の場所の指紋とは別なので対象にしない。`-w` を付けているので、`sha256:` の文字列（テストの期待の値など）には当たらない。`kantoku-core` の `watch/originals.rs` を、Daihon の口を呼ぶ薄い所として残すのはよい（原本の場所を `.kantoku-guard.json` の `original_dirs` から決めるのは Kantoku の仕事のまま）。原本の場所が無いプロダクトでは今までどおり指紋を残さないこと、記録の根拠のキーが `originals` のままであることも変えない。
- **作る側への決まり**（serde-json-pin と同じ形）: `Sakka/Cargo.toml` と `Kantoku/crates/kantoku-core/Cargo.toml` の `daihon-core` の行の `rev` の値だけを、stale-on-testbed を入れたあとの Daihon の `dev` の先頭の commit（いまは `bed8a4a`。push 済み）に書き換え、それぞれで `cargo update -p daihon-core`（ネットにつなぐ）を打つ。ほかの `cargo update` は打たない。Kantoku の `sha2` を外したぶん `Cargo.lock` が動くのはよい。新しい Daihon の commit が求めるぶんも同じ。動いた部品は作業の報告に名前と版を書く。Daihon は変えない。Daihon の共通の部品の使い方が `d6348aa` から変わっていてビルドやテストが落ちたら、Kantoku と Sakka の側で合わせる。これはチェックにしていない（とりまとめ役が merge の前に差分を読む）。
- 指し直すと、Sakka の中の共通の部品も新しくなる。Sakka は指紋の口を使わない（状態を書かない）が、2 つの `rev` を同じにする決まり（version-set-pin の r1）のため指し直す。`sakka` が台本を読む所の動きが変わっていないことは s3-c1（Sakka のいまある確かめ）で見る。
- **直す前に落ちるもの**: s1-c1（`d6348aa` に `originals.rs` が無い）と s1-c2（`sha2` の依存と `use sha2` があり、`OriginalsStamp::capture` が無い）。s2-c1・s2-c2・s3-c1・s3-c2 は直す前でも通る見込み（今までどおり動くことを守るチェック。Kantoku の側の写しが今は Daihon と同じ読み方をしているため）。s2-c1・s2-c2 は、stale-on-testbed の s1-c1〜s3-c2 が見ない、下のフォルダのファイルとファイルへのリンクを入れて、2 か所の読み方がずれていないかを見る。
- s3-c1・s3-c2 の `--offline` は、新しい commit の Daihon が手元の cargo のキャッシュに無いと落ちる。開発役が `Cargo.lock` を更新したときに取り込まれるので、ふつうはある見込み。キャッシュに無くて落ちたときは「この環境では確かめられない」（終了コード 77）として、`--locked` の食い違いの文（lock file needs to be updated）が出たときと、ビルドか確かめが落ちたときだけ落ちたとする（serde-json-pin の s2-c1・s2-c2 と同じ形。Kantoku のワークスペースはデスクトップのアプリを含むので、その依存もキャッシュに要る）。
- **前からある行との関わり**（定義は変えていない）: version-set-pin の s1-c1〜s1-c3・s3-c1 と、serde-json-pin の s1-c2・s2-c1・s2-c2 は、指し直したあとも今の定義のまま通る見込み（`bed8a4a` の Daihon も 0.2.0 で、その `Cargo.lock` の `serde_json` も 1.0.157 以上。とりまとめ役の見込み）。stale-on-testbed の 7 個も今の定義のまま通る見込みで、修正ループの最後の台本全体の見張り直しで確かめられる。片方の `rev` だけを直すと version-set-pin の s1-c1 が落ちるので、2 つをそろえて直す。
- 形式の仕様（`docs/scenario-format.md`）に記録の根拠の `originals` を書くことは、今回はしない（代理の答えのお勧め）。仕様は共通の部品に埋め込まれているので、書くと Daihon がまた変わり、指し直しの前に入れる 2 段になるため。聞きたかったことに残した。
- リスクフラグの条件にはどれも当たらない（依存の指し方を書き換え、同じ形の処理を共通の部品の呼び出しに替えるだけ。GitHub から取ることは、version-set-pin・serde-json-pin と同じく `third-party-app` に数えない）。after は stale-on-testbed（一覧のまま）。stale-on-testbed はもう通っている。

## 変更の要約
- 2026-12-08: 指紋の口がある Daihon を指し、見張りの指紋を共通の部品で作る確かめを書いた
