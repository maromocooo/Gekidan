---
id: serde-json-bump
---

## 概要
tag（0.2.0）の前に、オーナーが「もう 1 つ直してから」と決めたもの。Daihon・Kantoku・Sakka・入口の gekidan の 4 つが使う JSON の部品（serde_json）の版が、12/6 に出た警告 2 件に当たっていて、直った版が出ている。この行では、そのうち Daihon と gekidan の 2 つを、直った版に上げる。
上げるのはその部品だけで、ほかの依存は動かさない（オーナー）。上げたあとも、2 つは今までどおりネットなしでビルドでき、いまある確かめが落ちない。
Kantoku と Sakka の分は、この直しを Daihon に入れたあとの別の行（serde-json-pin）で上げる。2 つは Daihon の commit を指していて、指す先もこの直しのあとの commit にそろえるため。

## 要件
- r1: `Daihon/Cargo.lock` と `gekidan/Cargo.lock` にある `serde_json` は、どれも版の番号として比べて `1.0.157` 以上（`serde_json` が無くならない）
- r2: Daihon は、`Cargo.lock` を書き換えずにネットなしでワークスペース全体をビルドでき、Daihon にいまある確かめがどれも落ちない
- r3: gekidan は、`Cargo.lock` を書き換えずにネットなしでビルドでき、gekidan にいまある確かめがどれも落ちない

## ステップ

### Step 1: 2 つの Cargo.lock の serde_json が直った版になる
- [auto] s1-c1: リポジトリのルートで `Daihon/Cargo.lock` と `gekidan/Cargo.lock` の、`name = "serde_json"` の `[[package]]` の `version` を全部読む → どちらの `Cargo.lock` にも 1 つ以上あり、読めた版はどれも、版の番号として比べて `1.0.157` 以上
  - covers: r1
  - title: Daihon と gekidan の serde_json が 1.0.157 以上

### Step 2: 上げたあとも、今までどおりビルドでき、確かめが落ちない
- [auto] s2-c1: リポジトリのルートで `Daihon/Cargo.lock` を一時フォルダに写してから、`Daihon` に入って `cargo build --workspace --offline --locked` を実行し、続けて `cargo test --workspace --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Daihon/Cargo.lock` は写しと中身が同じ
  - covers: r2
  - title: Daihon が Cargo.lock を書き換えずにビルドでき、確かめが全部通る
- [auto] s2-c2: リポジトリのルートで `gekidan/Cargo.lock` を一時フォルダ `T`（`mktemp -d`）に写してから、`gekidan` に入って `CARGO_TARGET_DIR="$T/target" cargo build --offline --locked` を実行し、続けて `CARGO_TARGET_DIR="$T/target" cargo test --offline --locked` を実行する → どちらも終了コード 0 で、出力に `test result: ok` の行が 1 行以上あり、`FAILED` の行が無い。`gekidan/Cargo.lock` は写しと中身が同じ
  - covers: r3
  - title: gekidan が Cargo.lock を書き換えずにビルドでき、確かめが全部通る

## メモ
- 2026-12-08: tag（0.2.0）の前に足した（とりまとめ役の依頼）。オーナーの言葉（そのまま）:
  - 「main と tag の OK は、もう 1 つ直してからにさせてください。ほかは全部そろっています。
    直してほしいもの: serde_json の版
    - 4 つの Cargo.lock（Daihon、Kantoku、Sakka、gekidan）の serde_json が 1.0.154 で、12/6 に出た警告 2 件（RUSTSEC-2026-0650、RUSTSEC-2026-0649）に当たります。直った版は 1.0.157 以上です。
    - cargo update -p serde_json だけで上げてください。ほかの依存は動かさないでください。
    - Daihon の commit が変わるので、Kantoku と Sakka が指す Daihon の commit と、Gekidan のサブモジュールも合わせ直してください（v0.1.1 と同じく、指している commit と tag の commit が同じになる形）。
    - 上げたあとに、4 つで cargo audit を回して、serde_json の 2 件が消えたことを報告に書いてください。
    ……ここに書いたもの以外の変更は、混ぜないでください。」
- 材料（とりまとめ役が 12/8 に確かめた事実）: 4 つの `Cargo.lock` の `serde_json` は、どれも `1.0.154`。`Cargo.toml` は `serde_json = "1.0"` か `"1"`（gekidan は `features = ["preserve_order"]` つき）なので、`Cargo.toml` は直さなくてよく、`Cargo.lock` だけが変わる見込み。gekidan は Daihon に依存していない。
- **作る側への決まり**（オーナーの「cargo update -p serde_json だけで」「ほかの依存は動かさない」「ここに書いたもの以外の変更は混ぜない」から）:
  - `Daihon` と `gekidan` のそれぞれで `cargo update -p serde_json` だけを打つ（ネットにつなぐ）。ほかの `cargo update` は打たない。`Cargo.toml` も、版の番号（0.2.0）も、ソースも変えない。
  - `serde_json` の新しい版が、ほかの部品の版を上げることを求めるときだけ、その分が `Cargo.lock` で動いてよい。動いたものは作業の報告に名前と版を書く。
  - 変わるのは 2 つの `Cargo.lock` だけの見込み。それ以外のファイルが変わったら、作業の報告に理由を書く。
  - これはチェックにしていない（代理の答えのとおり。とりまとめ役が merge の前に差分を読んで確かめる）。決まった commit の `Cargo.lock` と比べるチェックにすると、次に依存をわざと上げたときに落ちて、その修正ループの判定を止めてしまうため。
- `cargo audit` はチェックにしていない（代理の答えのとおり）。警告の一覧をネットから取るので、日がたつと別の警告で落ちる。入れたあとに、とりまとめ役が 4 つのフォルダで打って、`serde_json` の 2 件が消えたことを報告に書く。今は触らない警告（chrono・pin-project-lite など、エラーでないもの）は、そのまま残ってよい。
- s1-c1 は、直った版を `1.0.157` と決め打たず、「版の番号として比べて以上」で見る（代理の答えのとおり。あとでさらに上がっても落ちない）。直す前（`1.0.154`）では s1-c1 が落ちる。s2-c1・s2-c2 は直す前でも通る（今までどおり動くことを守るチェック）。
- s2-c1・s2-c2 の `--offline` は、新しい `serde_json` が手元の cargo のキャッシュに無いと落ちる。開発役が `cargo update` を打ったときに取り込まれるので、ふつうはある見込み。キャッシュに無くて落ちたときは「この環境では確かめられない」（終了コード 77）として、`--locked` の食い違いの文（lock file needs to be updated）が出たときと、ビルドか確かめが落ちたときだけ落ちたとする（作り方は縛らない）。
- 版の番号は 0.2.0 のまま（とりまとめ役の依頼）。版がそろっていることは、前からある daihon-version-up と gekidan-version-up のチェックが見る（直したあとも、定義を変えずに通る）。daihon-version-up/s2-c1・gekidan-version-up/s2-c1（`Cargo.lock` を書き換えずに依存が解決できる）も、直したあとにそのまま通る見込み。
- この直しを Daihon の `dev` に入れたあとの `dev` の先頭が、serde-json-pin で Kantoku と Sakka が指す commit になり、そのまま Daihon の `main` に早送りされて `v0.2.0` の tag が付く（とりまとめ役が、オーナーの OK をもらって行う。台本には書かない）。gekidan の直しは Gekidan の `dev` に入る。
- リスクフラグの条件にはどれも当たらない（依存の版を上げるだけ。GitHub や crates.io から取ることは、前の deps-vuln-bump・version-set-pin と同じく `third-party-app` に数えない）。P1 は、オーナーが tag の前に入れると決めたため。

## 変更の要約
- 2026-12-08: Daihon と gekidan の serde_json を直った版に上げる確かめを書いた
