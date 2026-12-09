---
id: yaml-crate-swap
---

## 概要
台本のファイルの先頭にある front matter（id や期限などを書く部分）は、Daihon の共通クレートが YAML として読んでいる。その YAML の部品 serde_yml と、その下の libyml は、unsound で保守されておらず、直った版も無いという指摘が出ている（GitHub の Issue #20）。共通クレートは Kantoku と Sakka も使うので、3 つのリポジトリ全部に同じ指摘が残っている。公開のあとの最初の修正ループ（deps-vuln-bump）で版を上げるだけで済むものを片づけたので、その次の回で、この部品を保守されている別の YAML の部品に替える。
替えたあとも、オーナーがいま回している台本（Gekidan 自身の台本、v2 の見本、v1 の台本）は、替える前と同じに読めなければならない。front matter が壊れた台本を渡したときも、今までどおり形式チェックの指摘として知らされ、道具が落ちてはいけない。どの部品に替えるかは作る側が選び、選んだ理由を報告に書く。
保守されていないという警告がもう 1 つある日時の部品（chrono）は、使っている所が多いので別の回（Issue #35）で扱い、ここには入れない。

## 要件
- r1: Daihon の `Cargo.lock` に `serde_yml` と `libyml` が無く、`daihon-core` の `Cargo.toml` の依存にも `serde_yml` が無い
- r2: 替えた先の YAML の部品は、unsound や保守されていないという指摘が出ていないもの。作者が deprecated と付けた `serde_yaml` や、保守の止まった `yaml-rust` には替えない
- r3: Daihon の `Cargo.lock` が `Cargo.toml` と食い違っておらず、ネットワークなしで依存がそろい、Daihon のパッケージの `rust-version` を決めた値（rust-version-true で直したあとの `1.89`）から変えていない
- r4: Daihon が `Cargo.lock` を書き換えずにビルドでき、Daihon にいまある確かめがどれも落ちない
- r5: Gekidan 自身の台本が、替える前と同じに読める（形式チェックのエラーが無く、front matter の値が書かれたとおりに出る）
- r6: v2 の見本の台本で、形式チェックの結果と各シナリオの状態が、替える前と同じになる
- r7: v1 の台本（見本と Kantoku の台本）が、替える前と同じに読める（状態、日時の値、ト書きの依存）
- r8: 読めない front matter を渡しても道具は落ちず、今までどおり形式チェックの指摘になる（v1 と v2 の両方）
- r9: 雛形を書く口（`daihon init --v2` と `daihon migrate`）が、今までどおり読める front matter を書き、v1 の front matter の入れ子の値もそのまま移る
- r10: `daihon-core` の README の依存の一覧に、もう使っていない `serde_yml` の名前が残っていない

## ステップ

### Step 1: 古い YAML の部品が依存から消えている
- [auto] s1-c1: `Daihon/Cargo.lock` の `[[package]]` の `name` を全部並べ、`Daihon/crates/daihon-core/Cargo.toml` の `[dependencies]` のキーを並べる → `Cargo.lock` に `serde_yml`・`libyml`・`serde_yaml`・`yaml-rust` のどれも無く、`daihon-core` の依存のキーにも `serde_yml` が無い
  - covers: r1, r2
  - title: Daihon の依存から serde_yml と libyml が消え、古い YAML の部品にも替えていない
- [auto] s1-c2: `Daihon` のフォルダで `cargo metadata --format-version 1 --locked --offline` を実行し、続けて `cargo metadata --no-deps --offline --format-version 1` の `packages` の `name` と `rust_version` を並べる → 1 つ目が終了コード 0 で、実行の前後で `git status --porcelain -- Cargo.lock` の出力が同じで、Daihon の 2 つのパッケージ（`daihon`・`daihon-core`）の `rust_version` はどちらも `1.89`（`1.89.0` の形でもよい）
  - covers: r3
  - title: Cargo.lock が Cargo.toml と合っていて、rust-version を決めた値から変えていない
- [auto] s1-c3: `Daihon/crates/daihon-core/README.md` を読む → `serde_yml` の文字がどこにも出てこない
  - covers: r10
  - title: daihon-core の README に古い部品の名前が残っていない

### Step 2: Daihon がビルドでき、いまある確かめが落ちない
- [auto] s2-c1: `Daihon` のフォルダで `cargo build --workspace --offline --locked` を実行し、続けて `cargo test --workspace --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`
  - covers: r4
  - title: Daihon がビルドでき、いまある確かめがどれも落ちない

### Step 3: いまの台本が替える前と同じに読める
- [auto] s3-c1: リポジトリのルートで、作り直した `daihon` の `daihon validate` と `daihon status --json` を実行する → `validate` は終了コード 0 で「エラー 0 件」と出て、`V2-LAYOUT-VERSION`・`V2-PERSONA-FM`・`V2-DETAIL-FM`・`V2-SPIKE-FM` の指摘が 1 つも無い。`status` の `project` が `gekidan`、`title` が `Gekidan`、`personas` の `solo-dev` の `name` が `docs/daihon/personas/solo-dev.md` の `name:` と同じ文字で、`spikes` は `docs/daihon/spikes/` のファイルと同じ数あり、どれも `deadline` が各ファイルの `deadline:` と同じ `YYYY-MM-DD` の文字。`scenarios` の `id` の集まりは `docs/daihon/scenarios.md` の `## シナリオ` と `## 見送り` の行の id の集まりと同じ
  - covers: r5
  - title: Gekidan 自身の台本が、front matter の値を書かれたとおりに読める
- [auto] s3-c2: 一時フォルダ（`mktemp -d`）に `Daihon/examples/v2` を写してそこに移り、`daihon validate` と `daihon status --json` を実行する → `validate` は終了コード 0 で、エラー 0 件・警告 2 件（`V2-LIST-RISK-NOSPIKE` と `V2-STATE-SCRIPT`）。`status` では `session-start` が `in_progress`、`session-handoff` が `failed`、`done-notify` が `ready_for_manual`、`hotkey-resume` が `pending`、`session-archive` が `undetailed`、`cloud-sync` と `session-share-link` が `declined`。ペルソナの `solo-dev` が `approved`、`two-machine-dev` が `changed` で、先行調査の `deadline` は `notify-permission`・`global-hotkey` とも、写した見本の `daihon/spikes/` のその id のファイルの `deadline:` と同じ `YYYY-MM-DD` の文字
  - covers: r6
  - title: v2 の見本の形式チェックの結果と状態が、替える前と同じ
- [auto] s3-c3: 一時フォルダ（`mktemp -d`）に `Daihon/examples` を写してそこに移り、`daihon status --json` を実行する → 3 本のシナリオの `title` と `priority` が、`scenarios/` の各ファイルの front matter の `title`・`priority` と同じ文字で、`rio-herdr-cross-machine` が `failed`、その `s1-c1` の記録が `by` `legacy`・`actor` `codex`・`at` `2026-11-25T09:30:00+09:00`、`sample-project-workflow` が `pending`、`rio-herdr-reconnect-latency` の依存に `rio-herdr-cross-machine` が出る
  - covers: r7
  - title: v1 の見本が、日時やト書きの依存まで替える前と同じに読める
- [auto] s3-c4: `Kantoku` のフォルダで `daihon validate` を実行する → 終了コード 0 で、`V2-` で始まる指摘も「YAML front matter の構文エラー」も 1 つも出ない
  - covers: r7
  - title: Kantoku の v1 の台本が今までどおり通る

### Step 4: 読めない front matter は指摘になり、落ちない
- [auto] s4-c1: 一時フォルダ（`mktemp -d`）に `Daihon/examples/v2` を写し、写しの `daihon/scenarios/session-start.md` の `id: session-start` の行を `id: [session-start` に、`daihon/personas/solo-dev.md` の `id: solo-dev` の行を `id: [solo-dev` に、`daihon/scenarios/done-notify.md` の front matter の中身を `- done-notify` の 1 行に書き換えてから、写しで `daihon validate` を実行する → 終了コードが 1 で（101 などの落ちた終了コードではない）、標準エラーに `panicked` が無く、`session-start.md` と `done-notify.md` に `V2-DETAIL-FM`、`solo-dev.md` に `V2-PERSONA-FM` の指摘が出て、最後に件数の行が出る
  - covers: r8
  - title: v2 の台本の壊れた front matter が、落ちずに指摘になる
- [auto] s4-c2: 一時フォルダ（`mktemp -d`）に `Daihon/examples` を写し、写しの `scenarios/02-sample-project-workflow.md` の `title:` の行を `title: [試験台` に書き換えてから、写しで `daihon validate` を実行する → 終了コードが 1 で（101 などの落ちた終了コードではない）、標準エラーに `panicked` が無く、`02-sample-project-workflow.md` に「YAML front matter の構文エラー」の指摘が出る
  - covers: r8
  - title: v1 の台本の壊れた front matter が、落ちずに指摘になる

### Step 5: 雛形が今までどおり読める front matter を書く
- [auto] s5-c1: 空の一時フォルダ（`mktemp -d`）に移り、`daihon init --v2 --project try-yaml` を実行してから `daihon validate` を実行する → `init` が終了コード 0 で、`validate` は終了コード 0 で「エラー 0 件」と出る
  - covers: r9
  - title: daihon init --v2 の雛形が形式チェックを通る
- [auto] s5-c2: 一時フォルダ（`mktemp -d`）に `Daihon/examples` を写し、写しの `scenarios/02-sample-project-workflow.md` の front matter に、`owner: testbed` と `labels`（`a`・`b` の並び）を入れ子に持つキー `extra` を足してから、写しで `daihon migrate --project try-yaml` を実行し、続けて `daihon validate` を実行する → `migrate` が終了コード 0 で、できた `daihon/scenarios/sample-project-workflow.md` の front matter の `extra:` の下に、字下げされて `owner: testbed` と `a`・`b` の並びが出ている。`validate` の指摘に `V2-LAYOUT-VERSION`・`V2-PERSONA-FM`・`V2-DETAIL-FM` が 1 つも無い
  - covers: r9
  - title: daihon migrate が、入れ子の値を読める形のまま移す

## メモ
- 2026-12-04（15 時ごろ）: オーナーが `cargo audit` の結果を渡し、版を上げるだけで済む `lru`・`libsqlite3-sys` を公開のあとの最初の修正ループ（deps-vuln-bump）に、`serde_yml`／`libyml` の入れ替えをその次にすると決めた（オーナー）。
- 使っている所（とりまとめ役が確かめた事実。12/4 23:40）: `daihon-core` の `src/md.rs`（v2 の front matter を読む）、`src/model/parser.rs`（v1 の front matter を読み、読めなければ「YAML front matter の構文エラー: …」の指摘）、`src/scaffold.rs`（`daihon migrate` が v1 の front matter の入れ子の値を YAML の文にする）の 3 つ。Kantoku と Sakka は `daihon-core` 経由でだけ使う。Sakka は `scaffold` を直接は呼ばない。Kantoku の `render_v1_scenario` は YAML の部品を使わない。だから雛形の確かめは `daihon init --v2` と `daihon migrate` の 2 つにした（Sakka の判断）。
- どの部品に替えるかは要件で決めない（とりまとめ役の代理回答）。選ぶときの向き: 保守が続いていること、`unsafe` の少なさ、いまの台本が同じに読めること。候補（12/4 に crates.io で見たもの）は `serde-saphyr`・`serde_norway`・`serde_yaml_ng`・`yaml-rust2`（serde の口なし）。選んだ部品が Rust 1.89 より新しい版を求めるなら、合わせて上げずに詰まりとして知らせる。1.89 以下で足りるなら、そのまま進めてよい（とりまとめ役の代理回答。12/4 23:45）。1.89 を線にするのは、Kantoku をビルドするのにいま実際に要るのが 1.89 だから（`kantoku-cli` とアプリ本体はどちらも `kantoku-core` に依存していて、その `rust-version` と、それが使う `rusqlite 0.43` が 1.89 を求める）。`kantoku-cli` とアプリ本体に書かれた 1.80 は実態と合っておらず、別の Issue にする。Daihon の 2 つのパッケージと Sakka には `rust-version` が無く（Daihon の `ratatui 0.30.2` は 1.88 を求める）、CI は 3 つとも stable でビルドしている。Daihon の `rust-version` を書き足さないことは r3 と s1-c2 で見る。
- r2 の「指摘が出ていない」ことは、`cargo audit` がネットワークを使うので台本のチェックにしていない。s1-c1 は名前で分かる古い部品が無いことだけを見る。指摘が出ていないことは、とりまとめ役が merge のときに `cargo audit`（`~/Gekidan/.tools/bin/cargo-audit`）で確かめる。
- Kantoku と Sakka の `Cargo.lock` は、修正ループの中では前の `daihon-core` を指したまま（`serde_yml` が残る）なので、台本のチェックにしない（push のあとでないと通らないチェックになるため。Issue #6）。Daihon を `dev` に push したあと、とりまとめ役が Kantoku と Sakka で `cargo update -p daihon-core` を打ち、`cargo audit` で `serde_yml`・`libyml` の指摘が消えたことと、`cargo test -p kantoku-cli -p kantoku-core`（いま 400 個）と Sakka の `cargo test`（いま 36 個）が通ることを確かめる（とりまとめ役の代理回答）。
- 「替える前と同じに読める」の比べる相手は、替える前の出力を見本としてリポジトリに置かず、決まった値で見る形にした（Sakka の判断）。置かない理由: 新しい見本を置くと試験台の原本が増え、あとの修正ループの開発役が書き換えられないものが増える。また `daihon status --json` には期限切れなど今日の日付で変わる値と、台本の進み具合で変わる値が入るので、出力を丸ごと比べると替えたこと以外で落ちる。決まった値は、12/4 の時点の出力と仕様 23 章の見本の表、validate-script と v1-read のチェックで通っている値から取った。
- YAML 1.1 と 1.2 の読み方の違い（`yes`・`no`・`on`・`off` を真偽値として読むか、日付や数の読み方）で、いまの台本の読み方が変わる所があるかは、作る側が調べる。いまの台本と見本（s3-c1〜s3-c4）が同じに読めればよしとする（とりまとめ役の代理回答）。変わる所があれば、自分で台本や見本を合わせずに、詰まりとして報告する。日付（spike の `deadline`、v1 の `last_checked_at`）は、文字のまま読めることを s3-c1〜s3-c3 で見る。
- 読めない front matter のときのエラーの文そのものは問わない（部品で変わるため）。v1 の「YAML front matter の構文エラー:」の前置きは `daihon-core` が付ける文なので、s4-c2 で見る。
- s3-c2〜s5-c2 の一時フォルダは `mktemp -d` にした（`~/Gekidan` の置き場所に頼るチェックを増やさないため。own-script-anywhere）。見本の原本（`Daihon/examples/`）は写して使い、書き換えるのは写しだけ（CLAUDE.md の開発役の決まり）。
- s3-c1 は Gekidan 自身の台本をその場で読むだけで、書き換えない。台本の中身が増えても通るように、数ではなくファイルとの突き合わせで書いた。
- Kantoku の `cargo test` と Sakka の `cargo test` と、3 つのリポジトリの全体のテストは、1 回の実行 300 秒の上限に収まるか分からないので、台本のチェックにはしない。とりまとめ役が merge の前に 1 回走らせる（deps-vuln-bump と同じ）。
- リスクフラグの条件にはどれも当たらない（手元のファイルとビルドとネットワークなしの実行だけ。YAML の部品はライブラリで、製品が他社のアプリやサービスに頼るわけではない）。先行調査は作らない。
- 優先度 P1 は、オーナーが deps-vuln-bump の次の修正ループと決めたため（聞きたかったこと）。`after: deps-vuln-bump` は、同じ `Cargo.lock` を触るので、前の回が `dev` に入ってから始めるため。
- `chrono` は入れない（Issue #35）。`paste` は deps-vuln-bump で依存から消えた。
- いま通っている他のシナリオのチェックの文は変えていない。
- 2026-12-04（23 時ごろ）: 修正ループが開発役の「台本」の報告で止まった（発見 `f-20261204-yaml-crate-swap-stuck-1`）。s3-c3 が v1 の `daihon status --json` に無い `summary` の項目を求めていた。v1 の行（`Daihon/src/main.rs` の `StatusSummaryRow`）は入れ替えの前から `title` を出し、`summary` は無い（とりまとめ役が確かめた事実。12/4 23:58。見本の写しで打った出力でも同じ）。12/4 の昼に Sakka は見本に `daihon` を打てず、項目の名前を確かめずに書いていた。s3-c3 の `summary` を `title` に直しただけで、ほかの期待（`failed`、記録の `legacy`・`codex`・日時、`pending`、依存）は強いモデルの所見で合っていたので変えていない。通っている 11 個のチェックの文も変えていない。
- 2026-12-06: rust-version-true（Issue #36。上のメモの「別の Issue」）で、Daihon の 2 つのパッケージに `rust-version` を `1.89` と書き足した。s1-c2 は直す前の値（`null`）を期待に書いていて、#36 の修正ループの見張り直しで落ちた。s1-c2 の後半の期待の値だけを `1.89` に合わせ、r3 を「決めた値から変えていない」と読み替えた（Sakka の判断）。前半の `Cargo.lock` の所は変えていない。上のメモの「Daihon の `rust-version` を書き足さないことは r3 と s1-c2 で見る」は、この日から当てはまらない。
- 2026-12-10（とりまとめ役の依頼。オーナーの今夜の決まり「チェックの文や再実行用スクリプトの手直しで、要件の意味を変えないものは、Sakka に頼んで進める」による）: example-deadline-steady（案 C）で、とりまとめ役がオーナーの指示で見本の原本の先行調査の期限 2 つを `2099-12-31` に書き換え、s3-c2 が「先行調査 notify-permission の deadline が 2099-12-31（期待は 2026-12-05）」で落ちた。s3-c2 が見ているのは、YAML の部品を替えても期限の日付が書かれたとおりの文字で読めること（r6）なので、決め打ちの日付をやめ、写した見本のファイルの `deadline:` の行と突き合わせる書き方にした（s3-c1 と同じ形。Sakka の判断）。いまはどちらも `2099-12-31` になる。ほかの期待（validate の件数と警告、シナリオとペルソナの状態）は変えていない（期限は状態にも警告にも効かない）。定義が変わったので s3-c2 は検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-04: YAML の部品の入れ替えと、替えたあとも台本が同じに読めることの確かめを書いた
- 2026-12-04: v1 の見本の確かめで、見る項目の名前を実際の出力（題名）に直した
- 2026-12-06: 要る Rust の版の確かめを、宣言を直したあとの値（1.89）に合わせた
- 2026-12-10: 見本の期限の確かめを、決め打ちの日付でなく見本のファイルとの突き合わせにした
