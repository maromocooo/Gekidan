---
id: gekidan-outside-source
---

## 概要
修正ループは、判定の前に、道具の実行ファイルがいまのソースと同じかを比べる（fix-tool-fresh・gekidan-build-info）。比べるのは、道具を作ったときのソースが修正ループのリポジトリの中にあるときだけで、外にあるときは何も言わずに外す。これは、ほかのプロジェクトで、Gekidan のリポジトリで作った道具を使うときに要る決まり。
ところが Gekidan 自身では、台本全体の見張りが、リポジトリの写しの中で入口の gekidan を作り直し、その写しのビルドが本物の gekidan を上書きする。上書きされた gekidan は「作ったときのソース」が写しの場所（もう無い場所）になるので、次の修正ループの判定では、gekidan が何も言わずに外され、締めの道具の行から消える。12/7 と 12/8 の判定は、どれも gekidan を確かめないまま「merge してよい」と出て、とりまとめ役が判定のあとに手で比べていた（GitHub の Issue #66）。
オーナーの決めた直す形は「比べられなかった道具は、何も言わずに外さず、『比べられなかった』と締めに出す」。この行では、リポジトリが gekidan のソースを持っているのに、gekidan が外の場所のソースから作られているとき、外さずに「比べられない」と締めに出す。gekidan のソースを持たないプロジェクトの締めは、今までどおり。「比べられない」と出たときの判定とデーモンの扱いは、前からある決まりのまま変えない。写しの中のビルドが本物を上書きすること自体は、この行では直さない（copy-link-build-only の話）。

## 要件
- r1: 修正ループの判定の前の道具の比べで、修正ループのリポジトリのルートに `gekidan/Cargo.toml` があり、`PATH` の `gekidan` が `build-info --json` に答えて、その `source`（作ったときのソースの場所。実体の場所にしてから比べる）がルートの外にあるときは、`gekidan` を外さずに「比べられない」として出す。締めの行は、前からある「比べられない」の 1 行（gekidan-build-info の r7 で、答えない `gekidan` に出すものと同じ行）に `gekidan` の名前が入る
- r2: r1 のとき、`--json` の `tools` に `gekidan` の要素が 1 つ入り、`source_check` は `unknown`、`source` は `gekidan` が答えた文字のまま。`gekidan` が答えた `source_check` が `same` や `different` でも、`unknown` として扱い、「同じ」「違う」の行には入れない
- r3: r1 のときの判定は、前からある「比べられない」の決まり（fix-tool-fresh の r9）のとおり。2026-12-11 からは、違うときと同じく、台本全体を見張り直さずに「merge しない」になる（fix-tool-unknown-blocks。前は、比べたほかの道具がどれも `different` でなければ見張り直して判定を出していた）。デーモンの扱い（締めの一覧に「比べられない」道具を数えること）は変えない
- r4: ルートに `gekidan/Cargo.toml` が無いときは、`gekidan` の `source` がルートの外でも、今までどおり `gekidan` について何も出さず、`tools` にも入れない
- r5: ルートに `gekidan/Cargo.toml` があって、`gekidan` の `source` がルートの中にあるときは、今までどおり比べる（`same` なら「同じ」の行に commit の頭 7 桁つきで入り、`different` なら見張り直さずに「merge しない」）
- r6: `kantoku`・`daihon`・`sakka` の扱いは変えない（`source` がルートの外なら、今までどおり何も出さない）
- r7: Kantoku の README（英語と日本語）の、`gekidan` が比べられないことを出す決まりを書いた文（`gekidan/Cargo.toml` を含む文）に、作ったときのソースがルートの外にある `gekidan` も比べられないと出ることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 外の場所で作られた gekidan を、比べられないと出す
- [auto] s1-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、fix-tool-fresh の s2-c1 と同じ準備を新しい `D=$(mktemp -d)` に作る。ただし、commit の前に `$W/gekidan/Cargo.toml`（`[package]` と `name = "gekidan"` の 2 行）を足し、偽の `daihon` と偽の `sakka` はどちらも `source` を `$D/outside`（ルートの外）にし、`$D/bin` に偽の `gekidan` を足す。偽の `gekidan` は引数が `build-info --json` なら、fix-tool-fresh の s2-c1 の偽の `daihon` と同じ形で、`name` が `gekidan`、`source` が `$D/outside/gekidan`（ルートの外。作らない場所）、`source_check` が `same` の JSON を出して終了コード 0、ほかの引数では終了コード 2。fix-tool-fresh の s2-c1 と同じ修正ループを、`--json` なしと `--json > "$D/out.json"` 付きで（別の写しで）実行する → どちらの終了コードも 0 でない。標準出力の最後の空でない行が `判定: merge しない` で始まって `gekidan` を含み、それより前に `gekidan` と `比べられない` をどちらも含む行がある。`gekidan` と `同じ` をどちらも含む行は無い。JSON の `merge` が `blocked`、`rechecked` が `false` で、`[.tools[] | {name, source_check, source}]` が `[{"name":"gekidan","source_check":"unknown","source":"<偽の gekidan が答えた $D/outside/gekidan の文字のまま>"}]`
  - covers: r1, r2, r3, r6
  - title: gekidan のソースを持つリポジトリで、外の場所で作られた gekidan は比べられないと出て、merge しない
- [auto] s1-c2: （準備 H は s1-c1 と同じ）リポジトリのルートで、s1-c1 と同じ準備を新しい `D=$(mktemp -d)` に作る。ただし `$W/gekidan/` を足さない。s1-c1 と同じ修正ループを、`--json` なしと `--json` 付きで（別の写しで）実行する → どちらも終了コード 0。標準出力の最後の空でない行が `判定: merge してよい` で始まり、標準出力に `gekidan` を含む行が無い。JSON の `tools` が `[]` で、`rechecked` が `true`
  - covers: r4
  - title: gekidan のソースを持たないリポジトリでは、今までどおり何も言わない

### Step 2: リポジトリの中で作られた gekidan は今までどおり比べる
- [auto] s2-c1: （準備 H は s1-c1 と同じ）リポジトリのルートで、s1-c1 と同じ準備（`$W/gekidan/Cargo.toml` あり）を新しい `D=$(mktemp -d)` に 3 つ作る。ただし偽の `gekidan` の `source` は、それぞれの写しの `$W/gekidan` の実体の場所にする。(a) 偽の `gekidan` の `source_check` を `same` にした写しで、s1-c1 と同じ修正ループを `--json` なしで、(b) 同じく `same` にした別の写しで `--json` 付きで、(c) `source_check` を `different` にした写しで `--json` 付きで実行する → (a) と (b) は終了コード 0。(a) の標準出力の最後の空でない行が `判定: merge してよい` で始まり、それより前に `gekidan` と `同じ` と `abcdef0` をどれも含む行がある。`gekidan` と `比べられない` をどちらも含む行は無い。(b) の JSON の `[.tools[] | {name, source_check}]` が `[{"name":"gekidan","source_check":"same"}]`。(c) は終了コードが 0 でなく、JSON の `merge` が `blocked`、`rechecked` が `false`、`[.tools[] | select(.name=="gekidan") | .source_check]` が `["different"]`
  - covers: r5
  - title: リポジトリの中で作られた gekidan は、今までどおり同じ・違うと出る

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.ja.md` と `Kantoku/README.md` の、`gekidan/Cargo.toml` を含む行を読む → 日本語の README のその行を句点「。」で区切った文のうち、`gekidan/Cargo.toml` を含む文に `外` がある。英語の README のその行をピリオドと空白（`. `）で区切った文のうち、`gekidan/Cargo.toml` を含む文に `outside` がある。`Kantoku/README.md` のその行にひらがなとカタカナが無い
  - covers: r7
  - title: README に、外の場所で作られた gekidan も比べられないと出ることが書いてある

## メモ
- 2026-12-08（5 回目）: とりまとめ役の依頼で書いた。オーナーの言葉は「#66 の続き: それまでは、Gekidan に入れるたびに、判定のあとでハッシュを比べて、結果を報告に書いてください。Issue には、直す形として『比べられなかった道具は、何も言わずに外さず、「比べられなかった」と締めに出す』を書いてください。」と、12/8 朝の「順の 3〜9: 案のとおりでかまいません。」（この行は順の 3）。P1 は、門（判定）が gekidan を確かめないまま「merge してよい」と出ているため。`after` は、比べの作りを持つ gekidan-build-info だけ（通っている）。
- **代理の答え**（とりまとめ役の読み。オーナーの言葉ではない）: 直す所は Kantoku（`Kantoku/crates/kantoku-cli/src/build_info.rs` の `tool_checks`）だけ。範囲はまず `gekidan` だけ。「比べられない」ときの判定とデーモンの扱いは変えない。もとの原因（写しの中のビルドの上書き）は copy-link-build-only（順の 7）で扱う。チェックは偽の `gekidan` で確かめる。この行はどれも代理の答えのとおりに書いた。
- `daihon`・`sakka`・`kantoku` に広げるか（Gekidan ではサブモジュールのフォルダ `Daihon/`・`Sakka/`・`Kantoku/` にソースがある）は、オーナーに聞く（聞きたかったこと）。この行では r6 で「変えない」とした。広げると決まったら別の行にする。
- `source` の見分けは、前からある gekidan-build-info の r7 と同じ `gekidan/Cargo.toml`（`holds_gekidan_source`）を使う。今の作りでは、`source` がルートの外の道具は、`gekidan` でも `continue` で外れている（とりまとめ役の事実）。
- 締めの行に、比べられない理由（作ったときのソースがルートの外）を足すかは求めない（前からある行のままの形）。理由を足す形にするなら、前からある行の期待（`比べられない` と名前を含む）を壊さないように、名前のあとに括弧で足す形がよい（作る側への申し送り。要件にしていない）。
- **前からあるチェックとの関わり**（Sakka が詳細を読んで確かめた）:
  - fix-tool-fresh の s2-c1〜s2-c4 は、写しに `gekidan/` が無いので変わらない。
  - gekidan-build-info の s2-c1・s2-c3 は、写しの `gekidan/` に `lib.rs` だけがあり `Cargo.toml` が無いので変わらない（s2-c3 の「ルートの外の gekidan は何も言わない」は、この行の r4 と同じ形）。s2-c2 の (b)（`Cargo.toml` あり、答えない `gekidan`）は、今までどおり `unknown` で変わらない。
  - そのため、前からあるチェックの定義は変えていない。要件の文も変えていない（fix-tool-fresh の r6「ルートの外にある道具は何も出さない」は、gekidan-build-info の r7 と同じく、`gekidan` についてはこの行が例外を足す形）。
- **この行を入れたあとの Gekidan での動き**（決まりは変えないが、出方が変わる）: 台本全体の見張りが本物の `gekidan` を上書きしたあとの修正ループでは、締めに毎回「比べられない: gekidan」が出る。CLAUDE.md の決まり（「比べられない」と出たら、先に道具をビルドし直してから判定を出す）のとおり、とりまとめ役が `scripts/build-gekidan.sh` で作り直してから判定を出し直す。デーモンは、締めの一覧に「比べられない」道具があるので dev に入れず、ページで判断を待つ（daemon-auto-merge の r1）。デーモンの作り直し（daemon-fix-rebuild）は「違う」のときだけなので、「比べられない」では作り直さない。copy-link-build-only が入るまでは、Gekidan のデーモンの回はどれも判断待ちになる見込み（聞きたかったこと）。
- チェックの回し方は fix-tool-fresh の s2-c1・gekidan-build-info の s2-c1 と同じ（偽の道具を `PATH` の先頭に置く。本物のモデルは呼ばない）。「merge してよい」を期待するチェックは、fix-verdict-all-auto の準備 H を足した。
- 直す前の道具では、s1-c1 は `gekidan` が外れて「比べられない」の行が出ず `tools` が `[]` なので落ちる。s1-c2・s2-c1 は直す前でも通る（壊さないことを見る）。s3-c1 は当たる文が無いので落ちる。
- tag `v0.2.0` のあとの直しで、`dev` にためる。版の番号は上げない。リスクフラグの条件にはどれも当たらない（1 台の機械の中の直し）。先行調査は作らない。

- 2026-12-11（fix-tool-unknown-blocks を書いたとき。オーナーの言葉は Issue #75「道具を比べられないときは、道具がソースと違うときと同じ扱いにする。判定の最後の行は『merge しない』」）: r3 と s1-c1 の期待を、比べられない `gekidan` があれば「merge しない」（見張り直さない）を見る形に直した。直す前の道具では落ち、fix-tool-unknown-blocks を入れたあとの道具で通る。直した s1-c1 は検証待ちに戻り、再実行用スクリプトは作り直しになる。s1-c2・s2-c1・s3-c1 は変えていない（s2-c1 の (c) はもとから「merge しない」）。

## 変更の要約
- 2026-12-08: 外の場所で作られた gekidan を、黙って外さず比べられないと出す確かめを書いた
- 2026-12-11: 比べられない gekidan があれば merge しないと出る形に、期待を直した
