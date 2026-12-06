---
id: fix-queue-reason
---

## 概要
修正ループの順番待ち（台本の状態のファイル）には、いまは「修正ループの前から落ちていた」シナリオしか入らない。読み手は、入れたチェックがどれも落ちていない項目を捨て、見張りのあとの片づけでもファイルから消す。そのため、これから作るシナリオ（チェックがまだ確かめられていない、落ちていないもの）を「作る」として入れても、すぐに消えてしまう。
この行では、順番待ちの項目が入った理由（作る／前から落ちていた）を持てるようにし、「作る」の項目は、落ちたチェックが無くても、作り終わる（通った・人の確認待ちになる）まで残るようにする。形式は Daihon の共通の部品が持つので、ここで先に直し、Kantoku から入れる口（fix-queue-request）はそのあとで足す（オーナーの答え Q19）。

## 要件
- r1: 順番待ちの項目は、入った理由 `reason` を持てる。値は `build`（作る）か `failing`（前から落ちていた）。`reason` の無い今までの項目は `failing` として読む（今までのファイルがそのまま読める）
- r2: `build` の項目は、落ちている自動のチェックが無くても、いま有効な順番待ちとして読まれ、ページの順番待ちの件数に数えられる。見張りのあとの片づけでも消えない
- r3: `build` の項目が順番待ちから外れるのは、そのシナリオが依存を満たす状態（通った、人の確認待ち）になったとき、見送ったとき、一覧から消えたときと、外す口で外したとき
- r4: `failing` の項目の扱い（入れたチェックがどれも落ちていなくなったら外れる）は今までどおり
- r5: `daihon validate` は、`reason` の付いた順番待ちのファイルでもエラーを出さない
- r6: 形式の仕様（`docs/scenario-format.md` の 18.7）に、`reason` の値と意味、`build` の項目がいつ外れるかが書いてある

## ステップ

### Step 1: 作るの項目が順番待ちに残る
- [auto] s1-c1: リポジトリのルートで `D=$(mktemp -d); cp -R Daihon/examples/v2 "$D/w"` とし、`"$D/w/daihon/state/fix-queue.json"` に `{"daihon":2,"entries":[{"scenario":"session-start","checks":[],"at":"2026-12-06T10:00:00+09:00","reason":"build"}]}` を書いてから、`ROOT=$(pwd); cd "$D/w"` に入って `PATH="$ROOT/.tools/bin:$PATH" daihon view --out "$D/page.html"` と `daihon validate; echo "exit=$?"` を実行する（見本の `session-start` は作業中で、落ちているチェックが無い） → `$D/page.html` に `修正ループの順番待ち <b>1</b> 件` がある。`exit=0` で、出力に `fix-queue` を含むエラーの行が無い
  - covers: r1, r2, r5
  - title: 落ちたチェックの無い「作る」の項目も、順番待ちに数えられる
- [auto] s1-c2: s1-c1 と同じく写し、`fix-queue.json` に `reason` が `build` で `checks` が空の項目を 2 つ（`done-notify` と `cloud-sync`）だけ書いてから、同じく `"$D/w"` に入って `daihon view --out "$D/page.html"` を実行する（見本の `done-notify` は人の確認待ちで、`cloud-sync` は見送り） → `$D/page.html` に `修正ループの順番待ち` が無い
  - covers: r3
  - title: 作り終わった・見送ったシナリオの「作る」の項目は数えない
- [auto] s1-c3: s1-c1 と同じく写し、`fix-queue.json` に `reason` の無い項目を 2 つ（`session-handoff` で `checks` が `["s2-c1"]`、`session-start` で `checks` が `["s1-c1"]`）だけ書いてから、同じく `"$D/w"` に入って `daihon view --out "$D/page.html"` を実行する（見本の `session-handoff/s2-c1` は落ちていて、`session-start/s1-c1` は通っている） → `$D/page.html` に `修正ループの順番待ち <b>1</b> 件` がある
  - covers: r1, r4
  - title: 理由の無い今までの項目は、今までどおり落ちているものだけ数える

### Step 2: 仕様に書く
- [auto] s2-c1: リポジトリのルートで `Daihon/docs/scenario-format.md` を読み、`### 18.7` で始まる見出しから次の `### ` 見出しの前までを取る → その範囲に `reason`・`build`・`failing` があり、`build` を含む行のどれかに `通った` か `人の確認待ち` がある
  - covers: r6
  - title: 形式の仕様に、入った理由と作るの項目の外れ方が書いてある

## メモ
- 2026-12-06（15:45 のあと）: fix-queue-request を書くときに分けた行（Sakka の判断。とりまとめ役の依頼の (b)）。
- **分けた理由**（とりまとめ役の (a) が取れないと Sakka が確かめた事実。Daihon `dev` の `crates/daihon-core/src/fix_queue.rs` を読んだ）: 順番待ちの項目は知らない項目（`extra`）を消さずに持つが、いま有効な順番待ちを返す関数は、入れたチェックのうち落ちているものが無い項目を捨て、見張りのあとの片づけ（Kantoku の見張りが呼ぶ）は、それをもとにファイルを書き直す。入れる関数も、落ちているチェックが無いと断る。そのため、Kantoku の側だけで `reason` を足しても、「作る」の項目は次の見張りで消える。Kantoku が台本の形式を自分で書く形は、台本の形式を解釈するコードは `daihon-core` だけに置く決まりに反する。開発役は push しないので、Kantoku が新しい `daihon-core` を指すには、この行を先に `dev` に入れて push する必要がある（daihon-version-up・version-set-pin と同じ理由）。
- この行は Daihon の中で閉じる（Kantoku と Sakka は変えない）。チェックは `daihon view` と `daihon validate` で見る（入れる口・外す口は Kantoku の仕事なので、ここでは状態のファイルを手で書いて確かめる。写しは一時フォルダ）。
- 作る側への注意: Kantoku から使う、「作る」で入れる関数と外す関数、入れられる条件（詳細がある、依存を満たす、使うペルソナが承認済み、まだ作り終わっていない、見送りでない。Q20）を判定して理由を返す関数を `daihon-core` に置いておくと、fix-queue-request が Kantoku の中で閉じる。外から確かめられないので要件にはしていない。
- `checks` の欄は、`build` の項目では空の配列にした（s1-c1）。欄を省けるようにするかは作る側に任せる。
- r3 の「作り終わる」は、依存の判定（仕様 19.5）と同じく、通った・人の確認待ち。人の確認は開発役の仕事でないため。
- 版は 0.1.1 のまま（version-set-pin の s1-c2 が、Kantoku と Sakka が指す Daihon の commit の版と、Kantoku・Sakka の版が同じことを見るため。上げると 3 つとも上げることになる）。
- 直す前の Daihon では、s1-c1 は件数が出ず落ちる。s2-c1 は当たる文が無いので落ちる。s1-c2・s1-c3 は直す前でも通る（壊さないことを見るチェック）。
- after は付けない（ほかに土台が要らない）。fix-queue-request をこの行に after で縛った。P1 は fix-queue-request と同じ（作る順でその前に置いた）。リスクフラグの条件にはどれも当たらない。

## 変更の要約
- 2026-12-06: 順番待ちの入った理由と、作るの項目が残る確かめを書いた
