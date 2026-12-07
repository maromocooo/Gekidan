---
id: serde-json-pin
---

## 概要
tag（0.2.0）の前に、JSON の部品（serde_json）の版を、警告 2 件の直った版に上げる直しの、Kantoku と Sakka の分。Daihon と gekidan の分（serde-json-bump）を Daihon に入れたあとで回す。
Kantoku と Sakka は、Daihon の共通の部品を Daihon の決まった commit で指している。Daihon の直しで commit が変わるので、2 つが指す先も、その直しのあとの commit に合わせ直す。0.1.1 と同じく、指している commit と、tag を打つ commit を同じにするため（オーナー）。
上げるのは JSON の部品と、指す先の 1 か所だけで、ほかの依存は動かさない（オーナー）。上げたあとも、2 つは今までどおりネットなしでビルドでき、いまある確かめが落ちない。

## 要件
- r1: `Kantoku/Cargo.lock` と `Sakka/Cargo.lock` にある `serde_json` は、どれも版の番号として比べて `1.0.157` 以上（`serde_json` が無くならない）
- r2: Kantoku と Sakka が `daihon-core` で指す Daihon の commit（`rev`）は、Daihon の履歴にあり、その commit の `Cargo.lock` の `serde_json` も、どれも版の番号として比べて `1.0.157` 以上（serde-json-bump を入れたあとの Daihon を指している）
- r3: Sakka は、`Cargo.lock` を書き換えずにネットなしでビルドでき、Sakka にいまある確かめがどれも落ちない
- r4: Kantoku は、デスクトップのアプリ本体を含めて `Cargo.lock` を書き換えずにネットなしでビルドでき、`kantoku-core` にいまある確かめがどれも落ちない

## ステップ

### Step 1: serde_json が直った版になり、直したあとの Daihon を指す
- [auto] s1-c1: リポジトリのルートで `Kantoku/Cargo.lock` と `Sakka/Cargo.lock` の、`name = "serde_json"` の `[[package]]` の `version` を全部読む → どちらの `Cargo.lock` にも 1 つ以上あり、読めた版はどれも、版の番号として比べて `1.0.157` 以上
  - covers: r1
  - title: Kantoku と Sakka の serde_json が 1.0.157 以上
- [auto] s1-c2: リポジトリのルートで、`Sakka/Cargo.toml` の `daihon-core` で始まる行の `rev` の値を R として `git -C Daihon cat-file -e "R^{commit}"` と `git -C Daihon merge-base --is-ancestor R HEAD` を実行し、`git -C Daihon show R:Cargo.lock` の `name = "serde_json"` の `[[package]]` の `version` を全部読む → 2 つのコマンドの終了コードがどちらも 0 で、読めた版が 1 つ以上あり、どれも版の番号として比べて `1.0.157` 以上
  - covers: r2
  - title: 指している Daihon の commit も、serde_json を直したあとのもの

### Step 2: 上げたあとも、今までどおりビルドでき、確かめが落ちない
- [auto] s2-c1: リポジトリのルートで `Sakka/Cargo.lock` を一時フォルダに写してから、`Sakka` に入って `cargo build --offline --locked` を実行し、続けて `cargo test --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Sakka/Cargo.lock` は写しと中身が同じ
  - covers: r3
  - title: Sakka が Cargo.lock を書き換えずにビルドでき、確かめが全部通る
- [auto] s2-c2: リポジトリのルートで `Kantoku/Cargo.lock` を一時フォルダに写してから、`Kantoku` に入って `cargo build --workspace --offline --locked` を実行し、続けて `cargo test -p kantoku-core --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Kantoku/Cargo.lock` は写しと中身が同じ
  - covers: r4
  - title: Kantoku がアプリも含めて Cargo.lock を書き換えずにビルドでき、確かめが通る

## メモ
- 2026-12-08: tag（0.2.0）の前に足した（とりまとめ役の依頼）。オーナーの言葉は serde-json-bump のメモにそのまま写した。この行に当たるのは「Daihon の commit が変わるので、Kantoku と Sakka が指す Daihon の commit と、Gekidan のサブモジュールも合わせ直してください（v0.1.1 と同じく、指している commit と tag の commit が同じになる形）。」と「cargo update -p serde_json だけで上げてください。ほかの依存は動かさないでください。」。
- **作る順**: serde-json-bump を回す → とりまとめ役が Daihon の `dev` に入れて push し、CI が通る → この行を回す（一覧の並び）。after は付けていない（版上げのときの version-set-pin に合わせた）。Daihon を push する前は、開発役が `Cargo.lock` の `daihon-core` を更新できない（cargo は GitHub から取る）。先に回すと s1-c2 が落ちる（いまの `86956ef` の `Cargo.lock` の `serde_json` は `1.0.154`）。
- **作る側への決まり**（オーナーの「cargo update -p serde_json だけで」「ほかの依存は動かさない」「ここに書いたもの以外の変更は混ぜない」から。代理の答えのとおり）:
  - `Sakka/Cargo.toml` と `Kantoku/crates/kantoku-core/Cargo.toml` の `daihon-core` の行の `rev` の値だけを、serde-json-bump を入れたあとの Daihon の `dev` の先頭の commit に書き換える（`git`・ほかのキー、ほかの行は変えない）。
  - そのあと、`Kantoku` と `Sakka` のそれぞれで、`Cargo.lock` の `daihon-core` の指す先を更新し（`cargo update -p daihon-core` など。ネットにつなぐ）、`cargo update -p serde_json` を打つ。ほかの `cargo update` は打たない。版の番号（0.2.0）も、ソースも変えない。
  - `serde_json` の新しい版が、ほかの部品の版を上げることを求めるときだけ、その分が `Cargo.lock` で動いてよい。新しい Daihon の commit が求める分（`daihon-core` の依存）も同じ。動いたものは作業の報告に名前と版を書く。
  - 変わるのは、2 つの `Cargo.toml` の `rev` の 1 行ずつと、2 つの `Cargo.lock` だけの見込み。それ以外のファイルが変わったら、作業の報告に理由を書く。
  - これはチェックにしていない（とりまとめ役が merge の前に差分を読んで確かめる）。決まった commit と比べるチェックにすると、次に依存をわざと上げたときに落ちるため。
- **前からあるチェックとの関わり**（定義は変えていない。代理の答えのとおり）: version-set-pin の s1-c1（2 つの `rev` が 40 桁で同じ）・s1-c2（その commit が Daihon の履歴にあり、版が Kantoku と Sakka と同じ）・s1-c3（2 つの `Cargo.lock` の `daihon-core` がその commit を指す）・s3-c1（`--locked --offline` で食い違わない）は、この行の直しのあとも今の定義のまま通る見込み。指す commit が変わっても、Daihon の版は 0.2.0 のままなので s1-c2 も通る。片方の `rev` だけを直すと version-set-pin の s1-c1 が落ちるので、2 つをそろえて直す。s1-c2 は `Sakka/Cargo.toml` の `rev` を読むが、Kantoku と同じであることは version-set-pin の s1-c1 が見る。
- s1-c2 は Gekidan の中の Daihon の git の履歴を読む。見張りの写しで Daihon の git の管理フォルダが読めないときは「この環境では確かめられない」（終了コード 77）として、読めた上で合わないときだけ落ちたとする（version-set-pin の s1-c2 と同じ扱い）。commit の番号は決め打たない（代理の答えのとおり）。
- s1-c1・s1-c2 は、直った版を `1.0.157` と決め打たず、「版の番号として比べて以上」で見る。直す前は s1-c1・s1-c2 が落ちる。s2-c1・s2-c2 は直す前でも通る（今までどおり動くことを守るチェック）。
- s2-c1・s2-c2 の `--offline` は、新しい `serde_json` と、新しい commit の Daihon が手元の cargo のキャッシュに無いと落ちる。開発役が `Cargo.lock` を更新したときに取り込まれるので、ふつうはある見込み。キャッシュに無くて落ちたときは「この環境では確かめられない」（終了コード 77）として、`--locked` の食い違いの文（lock file needs to be updated）が出たときと、ビルドか確かめが落ちたときだけ落ちたとする。Kantoku のワークスペースはデスクトップのアプリ（`src-tauri`）を含むので、その依存もキャッシュに要る（deps-vuln-bump の s3-c1 と同じ形）。
- Kantoku の確かめは `kantoku-core` だけにした（deps-vuln-bump の s3-c1 と同じ範囲。Sakka の判断）。修正ループの最後の見張り直しで、台本全体の自動のチェックが回るので、ほかの所が崩れればそこで見つかる。
- Gekidan の `dev` のサブモジュールの指し直し、`main` への早送り、tag、4 つの `cargo audit` の報告は、とりまとめ役が行う（台本には書かない）。サブモジュールが指してよいのは、修正ループの判定が「merge してよい」で CI も通った commit だけ（CLAUDE.md の決まり）。
- リスクフラグの条件にはどれも当たらない（依存の版と指し方を書き換えるだけ。GitHub から取ることは、前の version-set-pin と同じく `third-party-app` に数えない）。P1 は、オーナーが tag の前に入れると決めたため。

## 変更の要約
- 2026-12-08: Kantoku と Sakka の serde_json を上げ、直したあとの Daihon を指す確かめを書いた
