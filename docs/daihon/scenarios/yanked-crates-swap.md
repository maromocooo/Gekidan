---
id: yanked-crates-swap
---

## 概要
v0.2.1 を出す前に、4 つ（Daihon・Kantoku・Sakka・入口の gekidan）の固定の控えに入っている依存の部品のうち、公開元で「取り下げられた版」と出ているものを、取り下げられていない版に入れ替える（オーナー）。対象は、Issue #71 の pin-project-lite と、Kantoku の sha2、それに今日から取り下げられた版と出ている serde の 3 つ組（serde・serde_core・serde_derive）。
入れ替えるのは対象の部品だけで、ほかの依存は動かさない（オーナー）。入れ替えたあとも、4 つは今までどおりネットなしでビルドでき、いまある確かめが落ちない。
使う人が固定の控えのとおりに取ってビルドしたとき、取り下げられた版を引いて警告が出たり、取れなくなったりしないようにするため。

## 要件
- r1: 4 つの `Cargo.lock`（`Daihon`・`Kantoku`・`Sakka`・`gekidan`）のそれぞれに `serde`・`serde_core`・`serde_derive` があり、どれも `1.0.229` でなく、同じ `Cargo.lock` の中の 3 つは同じ版
- r2: `Daihon`・`Kantoku`・`Sakka` の `Cargo.lock` に `pin-project-lite` があり、どれも `0.2.18` でない。`Kantoku/Cargo.lock` に `sha2` があり、`0.11.2` の `sha2` は無い
- r3: Daihon は、`Cargo.lock` を書き換えずにネットなしでワークスペース全体をビルドでき、Daihon にいまある確かめがどれも落ちない
- r4: Sakka は、`Cargo.lock` を書き換えずにネットなしでビルドでき、Sakka にいまある確かめがどれも落ちない
- r5: Kantoku は、デスクトップのアプリ本体を含めて `Cargo.lock` を書き換えずにネットなしでビルドでき、`kantoku-core` にいまある確かめがどれも落ちない
- r6: gekidan は、`Cargo.lock` を書き換えずにネットなしでビルドでき、gekidan にいまある確かめがどれも落ちない

## ステップ

### Step 1: 取り下げられた版が控えから無くなる
- [auto] s1-c1: リポジトリのルートで `Daihon/Cargo.lock`・`Kantoku/Cargo.lock`・`Sakka/Cargo.lock`・`gekidan/Cargo.lock` の、`name = "serde"`・`name = "serde_core"`・`name = "serde_derive"` の `[[package]]` の `version` を全部読む → 4 つの `Cargo.lock` のどれにも 3 つの名前が 1 つ以上ずつあり、読めた版に `1.0.229` は無く、同じ `Cargo.lock` の中では 3 つの名前の版がどれも同じ
  - covers: r1
  - title: 4 つの控えの serde の 3 つ組が、取り下げられた 1.0.229 でなくなる
- [auto] s1-c2: リポジトリのルートで `Daihon/Cargo.lock`・`Kantoku/Cargo.lock`・`Sakka/Cargo.lock` の `name = "pin-project-lite"` の `[[package]]` の `version` と、`Kantoku/Cargo.lock` の `name = "sha2"` の `[[package]]` の `version` を全部読む → 3 つの `Cargo.lock` のどれにも `pin-project-lite` が 1 つ以上あり、どれも `0.2.18` でない。`Kantoku/Cargo.lock` に `sha2` が 1 つ以上あり、`0.11.2` は無い
  - covers: r2
  - title: pin-project-lite と Kantoku の sha2 が、取り下げられた版でなくなる

### Step 2: 入れ替えたあとも、今までどおりビルドでき、確かめが落ちない
- [auto] s2-c1: リポジトリのルートで `Daihon/Cargo.lock` を一時フォルダに写してから、`Daihon` に入って `cargo build --workspace --offline --locked` を実行し、続けて `cargo test --workspace --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Daihon/Cargo.lock` は写しと中身が同じ
  - covers: r3
  - title: Daihon が Cargo.lock を書き換えずにビルドでき、確かめが全部通る
- [auto] s2-c2: リポジトリのルートで `Sakka/Cargo.lock` を一時フォルダに写してから、`Sakka` に入って `cargo build --offline --locked` を実行し、続けて `cargo test --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Sakka/Cargo.lock` は写しと中身が同じ
  - covers: r4
  - title: Sakka が Cargo.lock を書き換えずにビルドでき、確かめが全部通る
- [auto] s2-c3: リポジトリのルートで `Kantoku/Cargo.lock` を一時フォルダに写してから、`Kantoku` に入って `cargo build --workspace --offline --locked` を実行し、続けて `cargo test -p kantoku-core --offline --locked` を実行する → どちらも終了コード 0 で、出力のどの `test result:` の行も `0 failed`。`Kantoku/Cargo.lock` は写しと中身が同じ
  - covers: r5
  - title: Kantoku がアプリも含めて Cargo.lock を書き換えずにビルドでき、確かめが通る
- [auto] s2-c4: リポジトリのルートで `gekidan/Cargo.lock` を一時フォルダ `T`（`mktemp -d`）に写してから、`gekidan` に入って `CARGO_TARGET_DIR="$T/target" cargo build --offline --locked` を実行し、続けて `CARGO_TARGET_DIR="$T/target" cargo test --offline --locked` を実行する → どちらも終了コード 0 で、出力に `test result: ok` の行が 1 行以上あり、`FAILED` の行が無い。`gekidan/Cargo.lock` は写しと中身が同じ
  - covers: r6
  - title: gekidan が自分用の置き場で Cargo.lock を書き換えずにビルドでき、確かめが全部通る

## メモ
- 2026-12-10: v0.2.1 を出すために足した（とりまとめ役の依頼）。オーナーの言葉（本人の答え。依頼にそのまま写されたもの）: 「v0.2.1 に一緒に入れるもの: #85 の直しと、取り下げられた版の入れ替え（#71 の pin-project-lite と sha2。加えて、serde・serde_core・serde_derive の 1.0.229 が、今日から「取り下げられた版」と出ています）。cargo update で上げるだけにして、ほかの依存は動かさないでください。上げたあと、4 つで cargo audit を回して、結果を報告に書いてください。」
- **Sakka が `Cargo.lock` を読んで確かめたこと**（12/10。ネットは見ていない）:
  - `serde`・`serde_core`・`serde_derive` は、4 つの `Cargo.lock` のどれも `1.0.229`。
  - `pin-project-lite` は、Daihon・Kantoku・Sakka の `Cargo.lock` に `0.2.18` が 1 つずつ。gekidan には無い。
  - `sha2` は、Daihon と Sakka に `0.10.9`、Kantoku に `0.10.9` と `0.11.2` の 2 つ。オーナーの言葉の「Kantoku の sha2」は、Kantoku にだけある `0.11.2` と読んだ（Sakka の読み。`0.10.9` は Daihon と Sakka にもあるので、それが取り下げられていれば「Kantoku の」とは言わないはず）。s1-c2 はこの読みで書いた。
- **作る側への決まり**（オーナーの「cargo update で上げるだけ」「ほかの依存は動かさない」から）:
  - 最初に、4 つのフォルダで `cargo audit`（ネットにつなぐ）を打ち、取り下げられた版として出る部品と版が、上の読み（serde の 3 つ組の `1.0.229`、`pin-project-lite` の `0.2.18`、Kantoku の `sha2` の `0.11.2`）と同じかを確かめる。違っていたら（とくに、取り下げられた `sha2` が `0.10.9` だったら）、自分で合わせずに、台本の側の食い違いとして報告して止まる（どの部品のどの版が出たかを書く）。
  - 打つのは `cargo update -p <名前>` だけ（ネットにつなぐ）。Daihon・Sakka は `serde`・`serde_core`・`serde_derive`・`pin-project-lite`、Kantoku はそれに加えて `sha2@0.11.2`（版が 2 つあるので版つきで名指しする）、gekidan は `serde`・`serde_core`・`serde_derive`。名前を付けない `cargo update` は打たない。
  - 新しい部品（`Cargo.lock` に無かった名前）が増えないこと。対象の部品の新しい版が、ほかの部品の版を動かすことを求めるときだけ、その分が動いてよい。動いたものは、作業の報告に名前と版を書く。
  - `Cargo.toml` は、`cargo update -p` だけでは入れ替えられないとき（取り下げられていない版が、いまの版の指定の外にしか無いなど）だけ直す。直したら、作業の報告に理由を書く。版の番号（0.2.0）も、ソースも変えない。
  - 変わるのは 4 つの `Cargo.lock` だけの見込み。それ以外のファイルが変わったら、作業の報告に理由を書く。
  - 「対象の部品だけが変わった」「新しい部品が増えない」はチェックにしていない（serde-json-bump と同じ。とりまとめ役が merge の前に差分を読んで確かめる）。決まった commit の `Cargo.lock` と比べるチェックにすると、版上げ（`Cargo.lock` の自分の版が変わる）や、次に依存をわざと上げたときに落ちて、その修正ループの判定を止めてしまうため。
- `cargo audit` はチェックにしていない（serde-json-bump と同じ。警告の一覧をネットから取るので、日がたつと別の警告で落ちる）。入れたあとに、とりまとめ役が 4 つのフォルダで打って、結果を報告に書く（オーナー）。チェックは、`Cargo.lock` の版の文字だけを見る（外を見に行かない）。
- s1-c1・s1-c2 は、入れ替えたあとの版を決め打たず、「取り下げられた版でない」で見る。取り下げられた版を外すと、新しい版に上がることも、1 つ前の版に下がることもあるため（cargo は取り下げられた版を選ばない）。serde の 3 つ組は、serde がほかの 2 つを同じ版で求めるので、同じ版かも見る。
- **直す前に落ちるもの**: s1-c1・s1-c2（いまの控えは取り下げられた版のまま）。s2-c1〜s2-c4 は守りのチェック（今までどおり動くことを見る）で、直す前でも通るのが正しい。ただし今は、Daihon・Kantoku・Sakka のテストが見本の期限で落ちているので、s2-c1〜s2-c3 は example-deadline-steady が入るまで落ちる。そのため after で縛った。
- s2-c1〜s2-c4 の `--offline` は、新しい版が手元の cargo のキャッシュに無いと落ちる。開発役が `cargo update` を打ったときに取り込まれるので、ふつうはある見込み。キャッシュに無くて落ちたときは「この環境では確かめられない」（終了コード 77）として、`--locked` の食い違いの文（lock file needs to be updated）が出たときと、ビルドか確かめが落ちたときだけ落ちたとする（作り方は縛らない。serde-json-bump と同じ扱い）。Kantoku のワークスペースはデスクトップのアプリ（`src-tauri`）を含むので、その依存もキャッシュに要る。
- s2-c4 は gekidan を、作業中のフォルダと共有しない自分用の置き場（一時フォルダ）でビルドする（own-check-gekidan-target の決まり）。Kantoku の確かめは `kantoku-core` だけ（serde-json-pin と同じ範囲）。Kantoku の全部のテストは、修正ループの最後の見張り直しで example-deadline-steady の s1-c2 が回す。
- **Kantoku と Sakka の指す Daihon の commit は、この行では動かさない**（Sakka の判断。依頼では「2 と 3 のどちらに入れるかは任せる」）。Daihon の `Cargo.lock` は Kantoku と Sakka のビルドに使われないので、この行のために指し直す必要は無い。指し直すのは version-set-pin で、0.2.1 にした Daihon の commit（example-deadline-steady とこの行の Daihon の分を含む）に 1 回だけ合わせる。ここで指し直すと、版上げでもう 1 回指し直すことになるため。
- 作る順: example-deadline-steady → この行 → 版上げ（一覧の並び）。この行の 4 つのリポジトリの分は 1 本の修正ループで作れる（指し直しが無いので、push を待つ所が無い）。Gekidan の `dev` のサブモジュールの指し直し、`main`、タグは台本に書かない（とりまとめ役が行う）。
- リスクフラグの条件にはどれも当たらない（依存の版を入れ替えるだけ。crates.io から取ることは、前の deps-vuln-bump・serde-json-bump と同じく `third-party-app` に数えない）。P1 は、オーナーが v0.2.1 に入れると決めたため。

## 変更の要約
- 2026-12-10: 4 つの控えの取り下げられた版を入れ替える確かめを書いた
