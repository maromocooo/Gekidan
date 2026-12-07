---
id: daihon-version-up
---

## 概要
v0.2.0 を出す前に、Daihon の版の番号を 0.2.0 に上げる（オーナー「版は 0.2.0 にしてください。」「版上げ（0.2.0。Daihon を先に上げ、Kantoku・Sakka・gekidan をそろえる）」）。Kantoku と Sakka は Daihon の共通の部品を GitHub から取るので、Daihon の版を上げた commit が先に公開されていないと、Kantoku と Sakka がその commit を指せない。そのため、版を上げる直しを Daihon の分と、Kantoku と Sakka の分に分け、この行では Daihon の分だけを行う。0.1.1 に上げたときも同じ分け方をした。
使う人は、道具の版の表示を見て、どの組み合わせを入れたかを確かめる。

## 要件
- r1: Daihon の `daihon` と `daihon-core` のパッケージの版が `0.2.0` で、2 つは同じ値。`Cargo.lock` の 2 つの版も同じ値
- r2: `daihon --version` と `daihon build-info` の 1 行めが、パッケージの版と同じ `daihon 0.2.0`
- r3: Daihon の `Cargo.toml` と `Cargo.lock` が食い違っておらず、`Cargo.lock` を書き換えずに依存を解決できる

## ステップ

### Step 1: 版の番号
- [auto] s1-c1: リポジトリのルートで `Daihon` に入って `cargo metadata --no-deps --offline --format-version 1 | jq -r '.packages[] | "\(.name) \(.version)"'` を実行し、`Daihon/Cargo.lock` の `name = "daihon"` と `name = "daihon-core"` の `[[package]]` の `version` を読む → `daihon` と `daihon-core` の 4 つの版がどれも同じ値で、その値は版の番号として比べて `0.2.0` 以上
  - covers: r1
  - title: Daihon の 2 つのパッケージと Cargo.lock の版が、0.2.0 以上の同じ値
- [auto] s1-c2: リポジトリのルートで `.tools/bin/daihon --version` と `.tools/bin/daihon build-info` を実行する → どちらも 1 行めが `daihon <版>` で、`<版>` は `Daihon/Cargo.toml` の `[package]` の `version` と同じ
  - covers: r2
  - title: daihon の版の表示が、パッケージの版と同じ

### Step 2: Cargo.lock とそろっている
- [auto] s2-c1: リポジトリのルートで `Daihon/Cargo.lock` を一時フォルダに写してから、`Daihon` に入って `cargo metadata --locked --offline --format-version 1 > /dev/null` を実行する → 終了コードが 0 で、`Daihon/Cargo.lock` は写しと中身が同じ
  - covers: r3
  - title: 版を上げても、Cargo.lock を書き換えずに依存が解決できる

## メモ
- 2026-12-06: オーナーの言葉（12/6 朝）から書いた（とりまとめ役の依頼）。「版の番号上げの修正ループを 1 本。Daihon を 0.1.1 にしてから、Kantoku と Sakka を 0.1.1 にし、daihon-core をその Daihon の commit に固定する（#21 の b と、3 つの組み合わせをそろえることを、この回で一緒に）。」「版は 0.1.1 に上げてください。」
- **2 本に分けた**（Sakka の判断。とりまとめ役の代理回答どおり）: Kantoku と Sakka が Daihon の commit を `rev` で指すには、その commit が GitHub に push 済みでなければならず、修正ループの開発役は commit も push もしない。そのため 1 本の修正ループでは両方を済ませられない。この行（Daihon の分）を先に通して `dev` に入れ、そのあとで version-set-pin（Kantoku と Sakka の分）を回す。オーナーの言葉は「修正ループを 1 本」だが、同じ言葉の中の「Daihon を 0.1.1 にしてから」の順を守るために分けた。2 本に分けたことは、とりまとめ役がまとめに書く。
- 2 本のあいだに after を付けていない（オーナーの指示）。作る順は一覧の並び（sakka-agent-mark → daihon-version-up → version-set-pin。どれも P1）で守られる。
- チェックは `0.1.1` と決め打たず、「`0.1.1` 以上で、パッケージ・`Cargo.lock`・版の表示が同じ値」を見る（Sakka の判断）。前回（#36）は古い版の値を期待に書いたチェックが次の変更で落ちたので、次に版を上げたときにこの行が落ちない形にした。0.1.1 に上げたことは、r1 の文と、直す前（0.1.0）では s1-c1 が落ちることで分かる。0.1.1 を飛ばして 0.2.0 などにしても通るが、それは要件の外の変更なので、とりまとめ役が差分のレビューで止める。
- 版の表示（s1-c2）は、修正ループが判定の前に道具を作り直す（fix-tool-fresh）ので、`.tools/bin/daihon` で見る。
- s2-c1 は、Daihon には git から取る依存が無いので、ネットにつながずに打てる見込み（クレートが手元のキャッシュに無いと `--offline` で落ちる。そのときは「この環境では確かめられない」として終了コード 77 にし、`--locked` の食い違いの文〔lock file needs to be updated〕が出たときだけ落ちたとする）。
- tag（`v0.1.1`）を打つことは、チェックにしない。merge してよいと CI が通ったのを確かめたあとに、とりまとめ役が打つ（オーナーの言葉）。
- README とテストの中に、本物の版として `0.1.0` を書いている所は、とりまとめ役が探した範囲では無い。前からあるチェックで本物の版を期待に書いているものも無い（とりまとめ役が確かめた事実）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、版の番号を書き換えるだけ）。P1 はオーナーの名指しで、v0.1.1 の前に入れるため。
- 2026-12-08: 0.2.0 に上げるために書き直した（とりまとめ役の依頼。オーナーの言葉「版は 0.2.0 にしてください。」「f. 版上げ（0.2.0。Daihon を先に上げ、Kantoku・Sakka・gekidan をそろえる）→ main に早送り → tag。」）。新しい行を足さず、この行を書き直した（同じことを確かめる行を 2 組持たないため。とりまとめ役の代理の答えのとおり）。上の 0.1.1 のときのメモは経緯として残す。
  - 変えたのは r1・r2 の文と、s1-c1 の下限（`0.1.1` 以上 → `0.2.0` 以上）と見出しだけ。s1-c2 と s2-c1 は版の数字を持たないので変えていない。直す前（0.1.1）では s1-c1 が落ち、0.2.0 に上げると通る。次に版を上げたときにも落ちないよう、決め打ちでなく「0.2.0 以上で同じ値」の形を続けた。
  - 作る順: この行 → gekidan-version-up → version-set-pin（一覧の並び。どれも P1）。この行の直しを、とりまとめ役が Daihon の `dev` に入れて push し、CI が通ってから version-set-pin を回す。after は 0.1.1 のときと同じく付けていない（前回のオーナーの指示に合わせた。Sakka の判断）。
  - Daihon の `dev` の先頭は、Kantoku と Sakka がいま指す commit（`cdd0648`）より新しい（とりまとめ役が確かめた事実）。この行は Daihon の版を変えるだけで、Kantoku と Sakka への影響は version-set-pin で受ける。
  - `main` への早送りと tag（`v0.2.0`）は台本に書かない（オーナーの OK をもらって、とりまとめ役が行う）。
  - リスクフラグの条件には、0.1.1 のときと同じくどれも当たらない。

## 変更の要約
- 2026-12-06: Daihon の版を 0.1.1 に上げる確かめを書いた
- 2026-12-08: 確かめる版を 0.1.1 から 0.2.0 に上げた
