---
id: deps-vuln-bump
---

## 概要
4 つのリポジトリを公開したあと、オーナーが別の場所で依存のクレートを調べたところ、直った版がある指摘が 2 つ見つかった。Daihon の端末の画面が使う部品の中の lru（unsound）と、Kantoku のデータベースの部品の中の libsqlite3-sys（脆弱性 1 件）である。公開したリポジトリには GitHub から脆弱性の知らせが出るので、版を上げるだけで済むこの 2 つを、公開のあとの最初の修正ループで片づける（GitHub の Issue #19）。
上げたあとも、Daihon の端末の画面は今までどおり開いて一覧を描き、Kantoku は前の版で作ったデータベースをそのまま読み書きできなければならない。Kantoku のデータベースにはオーナーのふだんの記録が入っているので、確かめるときはふだんのデータベースに触らず、一時フォルダの写しで試す。
YAML の部品の入れ替え（Issue #20）と、保守されていないという警告（chrono・paste）は、次の回で扱うので、ここには入れない。

## 要件
- r1: Daihon・Kantoku・Sakka のどの `Cargo.lock` にも、`lru` は 0.18.2 以上の版しか無い（無くてもよい）
- r2: Daihon・Kantoku・Sakka のどの `Cargo.lock` にも、`libsqlite3-sys` は 0.39.0 以上の版しか無い
- r3: 3 つのリポジトリで、`Cargo.lock` が `Cargo.toml` と食い違っておらず、ネットワークなしで依存がそろう
- r4: パッケージの `rust-version` を、決めた値（rust-version-true で直したあとの値）から変えていない
- r5: Daihon が `Cargo.lock` を書き換えずにビルドでき、Daihon にいまある確かめがどれも落ちない
- r6: 作り直した `daihon tui` が、見本の台本で一覧を描き、`q` で閉じられる
- r7: Kantoku が、デスクトップのアプリ本体を含めて `Cargo.lock` を書き換えずにビルドでき、`kantoku-core` にいまある確かめがどれも落ちない
- r8: 上げる前の版の Kantoku で作ったデータベースを、作り直した Kantoku がそのまま開き、入っていた記録を失わずに読み書きできる
- r9: 上げる前の版で作ったデータベースの見本に、実在のパス・ユーザー名・ホスト名・メールアドレスが入っていない

## ステップ

### Step 1: 指摘された版が残っていない
- [auto] s1-c1: リポジトリのルートで、`Daihon`・`Kantoku`・`Sakka` の下にある `Cargo.lock`（`target/` と `node_modules/` の中を除く）を全部探し、それぞれの `[[package]]` のうち `name` が `lru` と `libsqlite3-sys` のものの `version` を並べる → 見つかる `Cargo.lock` に `Daihon/Cargo.lock`・`Kantoku/Cargo.lock`・`Sakka/Cargo.lock` があり、`lru` の版はどれも 0.18.2 以上、`libsqlite3-sys` の版はどれも 0.39.0 以上で、`Kantoku/Cargo.lock` には `libsqlite3-sys` がちょうど 1 つある
  - covers: r1, r2
  - title: どの Cargo.lock にも、指摘された古い版の lru と libsqlite3-sys が無い
- [auto] s1-c2: `Daihon`・`Kantoku`・`Sakka` のそれぞれのフォルダで `cargo metadata --format-version 1 --locked --offline` を実行する → 3 つとも終了コード 0 で、どの `Cargo.lock` も書き換わらない（実行の前後で `git status --porcelain -- Cargo.lock` の出力が同じ）
  - covers: r3
  - title: Cargo.lock が Cargo.toml と合っていて、ネットワークなしで依存がそろう
- [auto] s1-c3: `Daihon` と `Kantoku` のそれぞれのフォルダで `cargo metadata --no-deps --offline --format-version 1` を実行し、`packages` の `name` と `rust_version` を並べる → Kantoku では `kantoku-core`・`kantoku-judge`・`kantoku-cli` が `1.89`、デスクトップのアプリ本体（`kantoku-app`）が `1.90` で、Daihon の 2 つのパッケージ（`daihon`・`daihon-core`）はどちらも `1.89`（版は `1.89.0`・`1.90.0` の形でもよい）
  - covers: r4
  - title: rust-version を決めた値から変えていない

### Step 2: Daihon の端末の画面が今までどおり描ける
- [auto] s2-c1: `Daihon` のフォルダで `cargo build --workspace --offline --locked` を実行し、続けて `cargo test --workspace --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`
  - covers: r5
  - title: Daihon がビルドでき、いまある確かめがどれも落ちない
- [auto] s2-c2: 一時フォルダ（`mktemp -d`）に `Daihon/examples/v2` を写してそこに移り、幅 120・高さ 40 の疑似端末の中で、作り直した `daihon` の `daihon tui` を開き、一覧が出たら `q` を押す → `daihon tui` が終了コード 0 で閉じ、閉じるまでに疑似端末に描かれた画面に `session-start`・`session-handoff`・`done-notify` が出ている
  - covers: r6
  - title: 作り直した daihon tui が一覧を描き、q で閉じられる

### Step 3: Kantoku が前の版のデータベースを読み書きできる
- [auto] s3-c1: `Kantoku` のフォルダで `cargo build --workspace --offline --locked` を実行し、続けて `cargo test -p kantoku-core --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`
  - covers: r7
  - title: Kantoku がアプリ本体を含めてビルドでき、kantoku-core の確かめがどれも落ちない
- [auto] s3-c2: 一時フォルダ（`mktemp -d`）に、上げる前の版（`rusqlite 0.32`）の Kantoku で作ったデータベースの見本 `Kantoku/crates/kantoku-core/tests/data/before-rusqlite-upgrade.db` を写し、`KANTOKU_DB_PATH` をその写しに、`KANTOKU_STATE_DIR` を同じ一時フォルダの `state` に向けて、作り直した `kantoku` で `kantoku daemon start`・`kantoku daemon status --json`・`kantoku daemon stop` を順に実行し、写しの中身を読む → 3 つとも終了コード 0 で、`status` に動いていることが出て、写しの `PRAGMA user_version` は 2 のまま、見本に入っていた行が表ごとに同じ数だけ残っている
  - covers: r8
  - title: 前の版で作ったデータベースを、新しい版のデーモンがそのまま開ける
- [auto] s3-c3: 続けて同じ写しと状態のフォルダのまま、一時フォルダに `Daihon/examples/v2` を写して `git init` と最初の commit をし、`kantoku daemon start` のあと `kantoku watch --root <写した見本> --interval 1m --no-model` と `kantoku status --root <写した見本> --json` を実行し、`kantoku watch --root <写した見本> --stop` と `kantoku daemon stop` で片づける → 定期の見張りが登録されて間隔 `1m` が出て、止めたあとも写しの中の見本の行は表ごとに同じ数だけ残っている
  - covers: r8
  - title: 前の版で作ったデータベースに、新しい版が記録を書き足せる
- [auto] s3-c4: 一時フォルダ（`mktemp -d`）に `Kantoku/crates/kantoku-core/tests/data/before-rusqlite-upgrade.db` を写し、その写しを `python3` の `sqlite3` モジュールで読み取り専用（`mode=ro`）に開いて、`sqlite_master` の `sql` の文と、全部の表の全部の行の文字列の値を読む → 読めた文と値のどれにも `/Users/`・`/home/`・`@` が出てこない
  - covers: r9
  - title: データベースの見本に、実在のパスやメールアドレスが入っていない

## メモ
- 2026-12-04（15 時ごろ）: オーナーが `cargo audit` の結果を渡し、版を上げるだけで済む `lru`・`libsqlite3-sys` を公開のあとの最初の修正ループに、`serde_yml`／`libyml` の入れ替えをその次にすると決めた（オーナー）。22 時半ごろ、「#19 は 2 の直しのあとに始め、通ったら main に入れる確認を出す」（オーナー）。
- 版のつながり（とりまとめ役が確かめた事実。12/4 22:50）: `lru 0.12.5` は `Daihon/Cargo.toml` の `ratatui = "0.29"` から入る。0.18.2 以上にするには `ratatui` を 0.30 の系列に上げることになり、`crossterm`（いま 0.28）と `Daihon/src/tui/` の直しが要るかもしれない。`libsqlite3-sys 0.30.1` は `kantoku-core` の `rusqlite = "0.32"`（`bundled`）から入る。0.39.0 以上にするには `rusqlite` を 0.41 以上に上げることになり、`kantoku-core` のデータベースのコードの直しが要るかもしれない。`bundled` なので SQLite 本体の版も上がる。
- どの版の `ratatui`・`rusqlite` にするかは、要件では決めず作る側に任せる。お勧めは、その時点の最新の安定版のうち `rust-version` を上げずに済む範囲（とりまとめ役の代理回答）。`rust-version` を上げないと上げられない、と分かったら、上げずに止めて詰まりとして知らせる（r4。Sakka の判断）。
- 確かめ方は `cargo audit` に頼らず、`Cargo.lock` の版を読む形にした（この Mac に `cargo audit` が無く、ネットワークも使うため。とりまとめ役の代理回答）。チェックの `cargo` はどれも `--offline` を付けた。新しい版のクレートを取るのは、作る側が `cargo update` やビルドをする時の 1 回だけで、見張りはネットワークを使わない。
- 前の版のデータベースの見本（s3-c2〜s3-c4）は、**`rusqlite` を上げる前に**、上げる前の Kantoku で一時フォルダに作る。ふだんのデータベースは写さない（オーナーのふだんの記録が入っているため）。中身は、デーモンを登録したときにできる行など、いまのスキーマ（`user_version` 2）の表に 1 行以上ずつ入っているものがよい（作る側に任せる）。置き場所 `Kantoku/crates/kantoku-core/tests/data/before-rusqlite-upgrade.db` は Sakka の仮決め（聞きたかったこと）。一度置いたら試験台の原本になるので、あとの修正ループの開発役は書き換えない（CLAUDE.md）。
- s3-c3 は daemon-control と同じ手順を、前の版の見本の写しで行うもの。一時フォルダは `mktemp -d` にした（`~/Gekidan` の置き場所に頼るチェックを増やさないため。own-script-anywhere）。
- `kantoku-cli` の確かめ（`cargo test -p kantoku-cli`）と Sakka の `cargo test` と、3 つのリポジトリの全体のテストは、1 回の実行 300 秒の上限に収まるか分からないので、台本のチェックにはしない。とりまとめ役が merge の前に 1 回走らせる（とりまとめ役の代理回答・CLAUDE.md の夜間作業の体制）。
- tui-view は状態の記録が無い（未検証）。人の確認（tui-view の s1-c1・s1-c2）は、このシナリオでは見ない。端末の画面が今までどおり描けることは、Daihon にいまある描き方の確かめ（s2-c1）と、疑似端末で開いて閉じる（s2-c2）で見る。
- Kantoku のデスクトップのアプリが開くか（app-separate-db の人の確認）は、このシナリオでは見ない。アプリ本体のビルドが通ることだけを s3-c1 で見る。
- `daihon-core` は `ratatui` を使わないので、Kantoku と Sakka が取る `daihon-core` は変わらない見込み（とりまとめ役が確かめた事実）。
- リスクフラグの条件にはどれも当たらない（手元のファイルとビルドとネットワークなしの実行だけ。crates.io から版を取るのは作る側の作業で、製品が他社のサービスに頼るわけではない）。先行調査は作らない。P1 は、公開したリポジトリに GitHub から脆弱性の知らせが出るため（とりまとめ役のお勧めを採った）。
- `after` は付けていない。オーナーの言う「2 の直し」がどのシナリオに当たるか、台本の材料からは分からなかった（聞きたかったこと）。
- いま通っている他のシナリオのチェックの文は変えていない。
- 「2 の直し」（オーナーの言葉）は README の直し（readme-own-project）のことで、12/4 22:45 に merge 済み。なので `after` は要らない（とりまとめ役が確かめた事実。12/4 23:00）。
- 前の版のデータベースの見本をリポジトリに置くこと、`rust-version` を上げずに詰まりとして知らせること、優先度 P1 は、Sakka のお勧めのまま進める（とりまとめ役の仮決め。オーナーにはまとめで知らせる）。
- 2026-12-06: rust-version-true（Issue #36）で、実態と合っていなかった `rust-version` の宣言を直した。s1-c3 は直す前の値（Kantoku の CLI とアプリが `1.80`、Daihon が `null`）を期待に書いていて、#36 の修正ループの見張り直しで落ちた。s1-c3 の期待の値だけを直したあとの値に合わせ、r4 を「決めた値から変えていない」と読み替えた（Sakka の判断。チェックから外して rust-version-true だけで見る案もあったが、このシナリオの見張りを弱めないほうを採った）。今後また宣言を直すときは、このチェックの値も合わせる。

## 変更の要約
- 2026-12-04: 指摘された依存の版上げと、上げたあとも動くことの確かめを書いた
- 2026-12-04: 見本に個人の情報が無いかを、データベースとして開いて文字の値だけで確かめる形に直した
- 2026-12-06: 要る Rust の版の確かめを、宣言を直したあとの値に合わせた
