---
id: example-deadline-steady
---

## 概要
Daihon の見本の台本には、まだ結果の出ていない先行調査が 1 つあり、その期限が 2026-12-09 になっていた。同じ見本の写しが、Kantoku と Sakka のテストの土台にもある。日付が 2026-12-10 に変わった日から、その先行調査は「期限を過ぎて未決」と扱われるようになった。これは製品としては正しい動きだが、見本の先行調査が期限内であることを前提にしていたテストが落ち始め、そのテストを回す Gekidan 自身の台本のチェックも落ちた。
そのため、修正ループの判定はどの行でも「merge しない」になり、Daihon と Kantoku は次の push で CI が赤くなり、公開した版を clone して 12/10 より後にテストを回した人も同じ所で落ちる。日付が進むだけで落ちるテストは、壊れたのか時間が過ぎただけなのかを見分けられなくし、門の判定を信じられなくする。
この行では、日付が進んでもテストとチェックが見本の期限で落ちないようにし、次に同じ落ち方をする前に気づけるようにする。期限を過ぎた未決の先行調査の動き（ページの「期限を延ばす」、先行調査を回すのを断る、一覧の「期限切れ」）は変えず、わざと過ぎた日付にした写しで確かめ続ける。
直し方は、オーナーが案 C（見本と写しの期限を遠い日付にする ＋ 近い期限を書いたら落ちるテストを足す）に決めた（2026-12-10）。試験台の原本と、前からあるテストの土台は、この件に限って、日付の値だけを書き換えてよい（オーナー）。原本の 2 つの期限は、修正ループを回す前にとりまとめ役がオーナーの指示で書き換え、開発役は写し・テスト・形式チェックのテストの日付を直す。直しは v0.2.1 として出す。

## 要件
- r1: 今日の日付が 2026-12-10 より後でも、Daihon・Kantoku・Sakka のそれぞれで `cargo test --locked` が、見本の先行調査の期限のせいで落ちない。見本をそのまま写した台本で、先行調査が「期限切れ」と扱われない。道具に、今日の日付を差し替える口は作らない（案 C）
- r2: 見本の原本 `Daihon/examples/v2/daihon/spikes/` と、その写し 3 か所（`Kantoku/crates/kantoku-cli/tests/fixtures/daihon-v2/daihon/spikes/`・`Kantoku/crates/kantoku-core/tests/fixtures/daihon/v2-example/daihon/spikes/`・`Sakka/tests/fixtures/example-v2/daihon/spikes/`）の先行調査の期限（`global-hotkey.md` と `notify-permission.md` の `deadline:`）を、8 つとも同じ遠い日付 `2099-12-31` にそろえる。原本の 2 つは、修正ループを回す前に、とりまとめ役がオーナーの指示で書き換える（修正ループは開発役が原本の場所を変えた試行を失格にするため）。開発役は原本を変えず、写し 3 か所の 6 つを直す。期限のほかの中身（問い・合格条件・状態のファイル・ほかの見本のファイル）は変えない
- r3: 期限を過ぎた未決の先行調査の動き（ページの判断のカードに「期限を延ばす」が出る、`kantoku spike run` が終了コード 5 で断る、`kantoku spike list` と `daihon status` に期限切れと出る）は変えない。それを確かめるテストは、テストの中で写しの期限を過ぎた日付に書き換えて持ち、書き換えが本当に効いている（置き換える元の文字列が見つからずに何も変わらない、にならない）。Daihon には、期限切れのときにページに「期限を延ばす」が出ることを確かめるテストが無い（いまあるのは、期限内なので出ないことの確かめだけ）ので、足す
- r4: 前からあるテストは消さない。書き換えてよいのは、見本の期限の日付に頼っている所の日付の値だけ。読んで分かっているのは 3 か所: Daihon の `crates/daihon-core/tests/examples_v2.rs` の「2026-12-10 には `global-hotkey` が期限切れ」の確かめ、Kantoku の `crates/kantoku-cli/tests/agent_runs_cli.rs` の「頼む文に `2026-12-09` が入る」の確かめと、「`deadline: 2026-12-09` を `2020-01-01` に置き換える」所。確かめる中身は弱めない。Daihon の `crates/daihon-core/tests/rules.rs` の `2026-12-31`（形式チェックのテストの先行調査の期限。定数の 1 か所と、その行を消して確かめる置き換えの 1 か所）も、この行で `2099-12-31` に直す（オーナー）。書き換えるのは日付の値だけ
- r5: 見本の原本と写しのどれかに、2090-01-01 より前の期限が書かれたら、そのファイルを持つリポジトリの `cargo test --locked` が落ち、落ちた出力に、そのファイルのリポジトリからのパスと「期限」の文字が出る。1 回の実行で、当たったファイルを全部並べる。3 つのリポジトリがそれぞれ、自分の持つ見本か写しを確かめる（境目の 2090-01-01 は仮決め）

## ステップ

### Step 1: いまの日付で、テストと見本の写しが期限で落ちない
- [auto] s1-c1: リポジトリのルートで `T=$(mktemp -d)` のあと `cd Daihon && CARGO_TARGET_DIR="$T" cargo test --locked > "$T/daihon-test.txt" 2>&1; echo "test=$?"` を実行する → `test=0`。`$T/daihon-test.txt` に `FAILED` の行が無く、`decide_cards_have_choice_buttons ... ok` の行がある
  - covers: r1
  - title: Daihon のテストが今日の日付で全部通る
- [auto] s1-c2: リポジトリのルートで `T=$(mktemp -d)` のあと `(cd Kantoku && CARGO_TARGET_DIR="$T/k" cargo test --locked > "$T/kantoku-test.txt" 2>&1; echo "kantoku=$?")` と `(cd Sakka && CARGO_TARGET_DIR="$T/s" cargo test --locked > "$T/sakka-test.txt" 2>&1; echo "sakka=$?")` を実行する → `kantoku=0`・`sakka=0`。2 つの出力のどちらにも `FAILED` の行が無く、`$T/kantoku-test.txt` に `spike_run_records_no_go_with_evidence_a_finding_and_a_notice ... ok` の行がある
  - covers: r1
  - title: Kantoku と Sakka のテストが今日の日付で全部通る
- [auto] s1-c3: `T=$(mktemp -d)` のあと `cp -R Daihon/examples/v2/. "$T/w"` で見本をそのまま写し、`cd "$T/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと `kantoku spike list --root .` と `daihon status` を実行する → どちらも終了コード 0。`kantoku spike list` の `global-hotkey` の行に `[未決]` があり、どちらの出力にも `期限切れ` が無い
  - covers: r1
  - title: 見本をそのまま写した台本で、先行調査が期限切れにならない
- [auto] s1-c4: リポジトリのルートで `grep -n '^deadline:' Daihon/examples/v2/daihon/spikes/*.md Kantoku/crates/kantoku-cli/tests/fixtures/daihon-v2/daihon/spikes/*.md Kantoku/crates/kantoku-core/tests/fixtures/daihon/v2-example/daihon/spikes/*.md Sakka/tests/fixtures/example-v2/daihon/spikes/*.md` を実行し、続けて `git -C Daihon diff bed8a4a -- examples/v2`・`git -C Kantoku diff 72cceec -- crates/kantoku-cli/tests/fixtures crates/kantoku-core/tests/fixtures`・`git -C Sakka diff 6cd81b0 -- tests/fixtures` を読む → grep の出力はちょうど 8 行で、8 行とも同じ日付、その日付は 2090-01-01 以降。3 つの差分で変わった行は、`spikes/` の下の `deadline:` の行だけ
  - covers: r2
  - title: 見本と写しの 8 つの期限が同じ遠い日付になり、ほかは変わっていない

### Step 2: 期限切れの動きは、過ぎた日付の写しで確かめ続ける
- [auto] s2-c1: `T=$(mktemp -d)` のあと `cp -R Daihon/examples/v2/. "$T/w"` で見本を写し、写しの `daihon/spikes/global-hotkey.md` の `deadline:` の行を `sed 's/^deadline: .*/deadline: 2020-01-01/' daihon/spikes/global-hotkey.md > g.tmp && mv g.tmp daihon/spikes/global-hotkey.md` で書き換え、`git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと `kantoku spike list --root .` と `kantoku spike run global-hotkey --root .; echo "run=$?"` を実行する → `kantoku spike list` の `global-hotkey` の行に `期限切れ` がある。`spike run` はモデルを呼ばずに `run=5` で終わり、出力に `2020-01-01` と `過ぎて未決` がある。写しの `daihon/state/spikes/global-hotkey.json` はできていない
  - covers: r3
  - title: 期限を過ぎた先行調査は、今までどおり期限切れと出て、回すのを断られる
- [auto] s2-c2: Daihon の `crates/daihon-core/src`・`crates/daihon-core/tests` と Kantoku の `crates/kantoku-cli/tests`・`crates/kantoku-core/tests` と Sakka の `tests` のテストを `grep -rn -e 'deadline' -e 'overdue' -e 'extend' -e '期限'` を起点に読む → Daihon に、見本の写しの `global-hotkey` の期限をテストの中で過ぎた日付に書き換えてから、ページの「あなたがやること」に `data-pick="extend"` が出ることを確かめるテストがある。Kantoku の「期限を過ぎた先行調査は回す前に断る」テスト（`spike_run_asks_what_to_do_with_an_overdue_spike_before_running`）と「期限切れを 1 回だけ知らせる」テスト（`overdue_spike_prompts_and_notifies_once`）が残っている。期限を過ぎた日付に書き換えるテストはどれも、書き換える元を今の写しにある文字列（または `deadline:` で始まる行）で探していて、見つからなければ何も変えずに進む形になっていない
  - covers: r3
  - title: 期限切れの動きを確かめるテストが、過ぎた日付の写しで 3 つのリポジトリにそろっている
- [auto] s2-c3: `git -C Daihon diff bed8a4a -- crates`・`git -C Kantoku diff 72cceec -- crates`・`git -C Sakka diff b23339f -- src tests` のうち、テストのコードの行だけを読み、比べる元の commit にあった `#[test]` の付いた関数の名前と、今のそれを比べる。テストのコードとは、`tests/` の下の `.rs` のファイルの行と、ほかの `.rs` のファイルの `#[cfg(test)]` の付いた `mod` の中の行と `#[test]` の付いた関数の中の行（消えた行がどれに当たるかは比べる元の commit のファイルで決める）。それ以外の製品のコードの行が消えた・書き換わったことは、このチェックでは見ない → 比べる元にあったテストの名前が全部今も残っている。テストのコードで消えた・書き換わった行は、見本と形式チェックのテストの期限の日付の値だけを変えた行だけで、前からあるテストの `assert` の行を消す・期待を緩める変更が無い。差分に `#[ignore]` を足した行が無い。Kantoku の差分のうち、script-start-busy-retry の直し（書いたばかりのスクリプトの起動のやり直し）がテストのコードを変えた分は、この確かめから除く。また、オーナーが kantoku-prompt-not-arg の Q-e で名指しで認めた、偽のエージェントが頼みを読む 8 行の書き換えも、消えた・書き換わったに数えない。8 行とは、Kantoku の `crates/kantoku-core/tests/common/e2e.rs`・`crates/kantoku-core/tests/parallel_parts.rs`・`crates/kantoku-core/tests/clarify_and_notify.rs` で消えた行が `for a in "$@"; do last="$a"; done` か `prompt="${{last#--print=}}"` のもの（前後の空白を除いて比べる）と、`crates/kantoku-core/tests/phase1_capabilities.rs` で消えた行が `let worker_script = r##"for a in "$@"; do last="$a"; done` か `prompt="${last#--print=}"` のもの。どれも、そのファイルで 1 回だけ数えない（代わりに足した行は、kantoku-prompt-not-arg の s2-c3 が見る）。ほかの行の消し・書き換えは、今までどおり落とす
  - covers: r4
  - title: 前からあるテストは残り、変えたのは期限の日付の値だけ
- [auto] s2-c4: リポジトリのルートで `grep -c '2026-12-31' Daihon/crates/daihon-core/tests/rules.rs` と `grep -c 'deadline: 2099-12-31' Daihon/crates/daihon-core/tests/rules.rs` を実行し、`git -C Daihon diff bed8a4a -- crates/daihon-core/tests/rules.rs` を読む → 1 つめの数は `0`、2 つめの数は `2`。差分で変わった行は 2 行だけで、どちらも、変わる前の行の `2026-12-31` を `2099-12-31` に置き換えた行と同じ
  - covers: r4
  - title: 形式チェックのテストの期限も、日付の値だけが 2099-12-31 になる

### Step 3: 近い期限を書いたら、テストが落ちて気づける
- [auto] s3-c1: `T=$(mktemp -d)` のあと `(cd Daihon && tar cf - --exclude=./target .) | (mkdir -p "$T/d" && cd "$T/d" && tar xf -)` で Daihon を target を除いて写し、写しの `examples/v2/daihon/spikes/global-hotkey.md` の `deadline:` の行を `sed` で `deadline: 2027-06-30` に書き換えた別のファイルを作って置き換えてから、`cd "$T/d" && CARGO_TARGET_DIR="$T/t" cargo test --locked > "$T/out.txt" 2>&1; echo "test=$?"` を実行する → `test=0` ではない。`$T/out.txt` に `examples/v2/daihon/spikes/global-hotkey.md` と `期限` の両方を含む行がある
  - covers: r5
  - title: Daihon の見本に近い期限を書くと、Daihon のテストが落ちてそのファイルを名指しする
- [auto] s3-c2: s3-c1 と同じやり方で Kantoku と Sakka をそれぞれ target を除いて一時フォルダに写し、Kantoku の写しでは `crates/kantoku-cli/tests/fixtures/daihon-v2/daihon/spikes/global-hotkey.md` と `crates/kantoku-core/tests/fixtures/daihon/v2-example/daihon/spikes/notify-permission.md` の、Sakka の写しでは `tests/fixtures/example-v2/daihon/spikes/global-hotkey.md` の `deadline:` の行を `deadline: 2027-06-30` に書き換えてから、それぞれの写しで `cargo test --locked`（`CARGO_TARGET_DIR` は一時フォルダ）を実行する → どちらも終了コード 0 ではない。Kantoku の出力に、書き換えた 2 つのファイルのパスが両方とも `期限` の文字と同じ行に出る。Sakka の出力に、書き換えたファイルのパスが `期限` の文字と同じ行に出る
  - covers: r5
  - title: Kantoku と Sakka の写しに近い期限を書くと、それぞれのテストが落ちてファイルを名指しする

## メモ
- 2026-12-10（2 回目）: **オーナーの答え**（本人の答え。とりまとめ役が依頼にそのまま写したもの）:
  - 「Q1: 案 C で直してください。試験台の原本（見本）と、前からあるテストの土台を、この件に限って書き換えてよいです。書き換えるのは、日付の値だけにしてください。rules.rs の 2026-12-31 も、同じ行で直してください。」
  - 「Q2: 直しを main に入れて、v0.2.1 として出します。main と tag は、いつものとおり、4 つの dev の CI が通った所で表を出して、私の OK を待ってください。」
  - 仮に決めていた期限 `2099-12-31` と境目 `2090-01-01` は「そのままでかまいません」。
  - これで作り始めてよい（すぐ作る。P0 のまま）。下の「オーナーが選ぶまで作り始めない」は経緯として残す。
- **原本の書き換えの分け方**（とりまとめ役が確かめた事実にもとづく）: 修正ループは、開発役が原本の場所（このリポジトリでは `Daihon/examples/`）を変えると、その試行を失格にして止める（Kantoku の修正ループの作り）。そこで、原本の 2 つ（`Daihon/examples/v2/daihon/spikes/global-hotkey.md` と `notify-permission.md`）の `deadline:` の値だけは、**修正ループを回す前に、とりまとめ役がオーナーの指示で** `2099-12-31` に書き換える（日付の値だけ。ほかの行は変えない）。開発役が直すのは、写し 3 か所の 6 つの `deadline:`、前からあるテストの日付の値（r4 の 3 か所と `rules.rs` の 2 か所）、足すテスト（r3 の Daihon のページのテストと、r5 の近い期限で落ちるテストを 3 つのリポジトリに）。開発役は原本を変えない。
- **直す前に落ちるもの**（最初の見張りは、原本の 2 つの日付だけが変わった状態で回る。Sakka が読んだ見込み）:
  - 落ちる: s1-c1（Daihon の `examples_v2.rs` が、2026-12-10 に `global-hotkey` が期限切れになることを決め打ちで確かめていて、原本が `2099-12-31` になると落ちる）、s1-c2（Kantoku の写しがまだ `2026-12-09` で、今日の日付で落ちる）、s1-c4（写しの 6 つがまだ古い）、s2-c2（Daihon にページの「期限を延ばす」のテストがまだ無い。Kantoku の置き換えが、元の文字列が無くなったときに何も変えずに進む形のまま）、s2-c4（`rules.rs` がまだ `2026-12-31`）、s3-c1・s3-c2（近い期限で落ちて名指しするテストがまだ無い。Daihon は前からのテストでも落ちるが、パスと「期限」が同じ行に出ない）。
  - 守りのチェック（直す前でも通るのが正しいもの）: s1-c3（原本だけを写すので、とりまとめ役が原本を書き換えた時点で通る）、s2-c1（期限切れの動きは変えないことを見る）、s2-c3（前からあるテストを消していないことを見る）。この 3 つが最初の見張りで通っても、チェックの不具合ではない。
- 原本を変えると、原本の指紋を持つチェックの記録が古くなり、見張り直しで走り直す（stale-on-testbed の作り）。それでよい（依頼のとおり）。
- `rules.rs` の値は `2099-12-31` にした（Sakka の判断。見本と写しにそろえた）。定数と、その行を消して確かめる置き換えの文字列は同じ値でないと、消す確かめが何も消さずに落ちるので、2 か所をそろえて直す（s2-c4）。`rules.rs` は見本でも写しでもないので、r5 の近い期限で落ちるテストの対象には入れない。
- 2026-12-10: とりまとめ役の依頼で書いた。依頼にあった事実（12/10 の 0 時台に確かめたもの）は概要と下に写した。直し方はオーナーが選ぶ。**オーナーが選ぶまで作り始めない。修正ループの順番待ちにも入れない**（依頼のとおり。オーナーの決まり「試験台の原本を変えるのはオーナーの指示があるときだけ」「前からあるテストを消したり書き換えたりする直しはオーナーを待つ」）。
- **Sakka が読んで確かめたこと**（12/10）:
  - 案 A でも、前からあるテストの書き換えは避けられない。見本の期限の日付そのものに頼っているテストが 3 か所ある（r4 に並べた）。とくに Daihon の `examples_v2.rs` は、日付を 2026-12-10 に決め打ちして「期限切れ」を確かめているので、期限を遠い日付にすると落ちる。Kantoku の `agent_runs_cli.rs` の置き換えは、元の文字列 `deadline: 2026-12-09` が無くなると何も変えずに進むので、期限切れの確かめが黙って効かなくなる（s2-c2 で見る）。直し方は、Kantoku の `notices_cli.rs` の `set_deadline`（`deadline:` で始まる行を探して書き換える）と同じ形がよい。
  - 期限切れの動きを確かめるテストは、Kantoku にはある（`agent_runs_cli.rs` の `spike_run_asks_what_to_do_with_an_overdue_spike_before_running` は `2020-01-01`、`notices_cli.rs` の `overdue_spike_prompts_and_notifies_once` は `2026-01-01` に書き換えて確かめる）。Kantoku の `2020-01-01` は、わざと過ぎた日付にしたもの。Daihon にはページに「期限を延ばす」が出ることの確かめが無く（`choice.rs` の `spike_choices` は期限切れのときに足すが、テストは出ないことの確かめだけ）、`examples_v2.rs` の決め打ちの日付の確かめだけがある。だから r3 で足す。
  - `rules.rs` の `2026-12-31` は、形式チェックの見本の先行調査の期限で、`rules.rs` には期限切れの判定（`status_report`・`overdue`）を使う所が無い。形式チェックは期限切れを指摘にしない（仕様 16 章）。読んだ限り、2027-01-01 からも落ちない（日付を進めて回しては確かめていない）。→ オーナーの答えで、この行で `2099-12-31` に直すことになった（上の 2 回目のメモ）。
  - `notify-permission` の期限（2026-12-05）は、結果（条件つき可）があるので今は期限切れにならない。ただ、先行調査の定義が変わって結果が古くなると期限切れになるので、r2 で一緒に遠い日付にする。期限は定義のハッシュに入らないので、記録した結果は古くならない。
- **直し方の案**（とりまとめ役の案。オーナーが 2026-12-10 に C に決めた。下は経緯として残す）。案ごとに変わる所:
  - 案 A（見本と写しの期限を書き換えるだけ）: r5 と Step 3 を消す。ほかは C と同じ。
  - 案 C（A ＋ 近い期限で落ちるテスト）: いま書いてある形。境目 2090-01-01 と期限 2099-12-31 は Sakka の仮決め。
  - 案 B（道具が今日を読む所を差し替えられるようにして、テストとチェックは決まった日付で回す）: 見本は変えないので r2 と s1-c4 を消し、r5 と Step 3 も消す。r1 は「Daihon と Kantoku が今日の日付を環境変数（名前は作る側が決める）で受け取り、テストはその口で決まった日付（たとえば 2026-12-02）で回す」に変える。s1-c3 は見本を写した台本で、その環境変数を付けたときに期限切れと出ないことを見る形に変える。前からあるテストのうち、見本を写して回すものはどれも、決まった日付を渡すように書き換えが要る（数が多い）。Gekidan 自身の台本で見本を写して `kantoku spike run` を回す spike-first/s2-c2 も、その環境変数を付けるように Sakka が書き直す。製品に「今日を差し替える口」が増えるので、使い方を README に書くかも決める。
  - Sakka の案 D（参考）: 見本の原本は変えず、見本を写して回すテストの側で、写しの期限をテストの中で遠い日付に書き換える（Kantoku の `set_deadline` の形）。原本は変わらないが、前からあるテストの書き換えは B と同じくらい多く、見本のページ（view-example）を開いた初めての人には、先行調査が「期限切れ」と出る。お勧めしない。
- **CI の run はチェックにしない**（gekidan-test-steady のメモと同じ理由。修正ループの開発役は push しないので、門を通れない）。merge して push したあと、とりまとめ役が Daihon と Kantoku の CI の run を見て、run の URL を添えて報告する（人の確認として記録しない）。Kantoku の `dev` の CI は、Issue #85（script-start-busy-retry）の分でも赤かった。#85 の直しは Kantoku の作業中のフォルダの `dev` に commit 済みで、まだ push していない（とりまとめ役が確かめた事実）。この行と一緒に push して、CI を 1 回で見る。
- **P0 にした**（Sakka の案）: 直るまで、修正ループの判定がどの行でも「merge しない」になり、ほかの行が入れられないため。リスクフラグの条件にはどれも当たらない（確かめは手元の macOS で済む。CI の run はチェックにしない）。
- Gekidan 自身の台本で 12/10 から落ちた 4 つ（deps-vuln-bump/s2-c1・serde-json-bump/s2-c1・yaml-crate-swap/s2-c1・spike-first/s2-c2）は、案 A か C なら台本を書き換えずに戻る見込み（どれも Daihon の `cargo test` か、見本の写しでの `kantoku spike run` を回していて、落ちた理由は見本の期限）。案 B なら spike-first/s2-c2 の書き直しが要る。
- 2026-12-10（3 回目。とりまとめ役の依頼）: この行の直しの締めの見張り直しで、ほかの行の守りのチェックが 3 つ、オーナーが許した日付の値の書き換えそのものに当たって落ちた（kantoku-test-no-git-name/s2-c3・script-start-busy-retry/s3-c2 は `agent_runs_cli.rs` の `2026-12-09` の assert の行、yaml-crate-swap/s3-c2 は見本の期限の決め打ち）。要件の意味は変えずに、その 3 つの文を今回の書き換えを通す形に直した（それぞれの行のメモ）。ほかに、見本の期限の値や `rules.rs` の `2026-12-31` を決め打ちで見るチェックと、決まった commit と比べて今回の書き換えに当たるチェックを、台本と再実行用スクリプトで探したが、この行自身のチェックのほかには無かった（Sakka が grep で確かめた）。この行のチェックは変えていない。
- 比べる元の commit（s1-c4・s2-c3）は、この台本を書いたときの各リポジトリの `dev` の先頭: Daihon `bed8a4a`、Kantoku `72cceec`、Sakka `6cd81b0`。Kantoku には `72cceec` のあとに script-start-busy-retry の直し（2026-12-10 に `dev` へ commit 済み）が入っているので、s2-c3 ではその分を除いて見る。s2-c4 も Daihon の `bed8a4a` と比べる。→ s2-c3 の Sakka の比べる元だけ、2026-12-10（4 回目）に `b23339f` に直した（下）。s1-c4 の Sakka は `6cd81b0` のまま。
- 2026-12-10（4 回目。とりまとめ役の依頼。15:35）: s2-c3 の Sakka の比べる元を `6cd81b0` から `b23339f`（Sakka の `dev` に入った sakka-prompt-in-file の merge の commit。とりまとめ役が伝えた事実）に直した。チェックは外さず、意味（前からあるテストが消えていない・名前が残っている、確かめを弱めていない）も変えていない。Daihon `bed8a4a` と Kantoku `72cceec` は、変える理由が無いのでそのまま。
  - **わけ**: sakka-prompt-in-file の修正ループで、開発役が `src/agent.rs` の前からあるテスト 2 本の名前と確かめを新しい動きに合わせて書き換えた（`expand_appends_prompt_when_template_has_none` → `expand_appends_kickoff_when_template_has_none`、`default_templates_carry_the_prompt` → `default_templates_carry_the_kickoff_not_the_prompt`）。s2-c3 が「比べる元にあったテストが今は無い」で落ち、判定が「merge しない」になった。
  - **オーナーの言葉**（本人の言葉。とりまとめ役が取り次いだ）:「A にします。4 と 5 の 2 本は、決めた動き（案 X と形 A2）そのものを見ていたテストなので、名前と確かめを新しい動きに合わせるのを、この 2 本に限って認めます。条件は 2 つです。新しい確かめが、新しい決まりを、前と同じ強さで見ていること（4: 最後の引数が短い文で、全文ではない。5: 既定の 9 つ全部に {kickoff} があり、{prompt} も {prompt_file} も無い）。守りのチェック example-deadline-steady/s2-c3 は、外さずに、比べる元を今回入る commit に直すこと。」
  - **認めたのは、この 2 本かぎり**。この先の行で、開発役が前からあるテストの名前や確かめを書き換えてよい、という意味ではない。前からあるテストの書き換えは、これまでどおり、行ごとにオーナーを待つ。
  - 直したあとは、比べる元の名前に新しい 2 つの名前が入り、前の 2 つの名前は入らない。代わりに、`6cd81b0` から `b23339f` までの Sakka のテストの変更（この行の写しの期限の直しと、sakka-prompt-in-file の直し）は、s2-c3 の確かめから外れる。この行の分は直したときの見張りで通っていて、sakka-prompt-in-file の分は、その行の s3-c2・s3-c3 と、とりまとめ役のレビュー（書き換えた 5 本の名前と中身）が見ている。
  - **同じ形の守りはほかに直していない**（Sakka が台本を探した）: Sakka を決まった commit と比べるチェックは、ほかに s1-c4（`tests/fixtures` だけを見るので、今回の書き換えに当たらない）、sakka-test-steady の s1-c3・s1-c4（CI の設定と、`tests/cli.rs`・`tests/readme.rs` の名前だけを見る。`tests/cli.rs` の書き換えたテストは名前が変わっていない）、sakka-prompt-in-file の s3-c2・s3-c3（この行の書き換えを見る守りそのもの）。とりまとめ役の見た判定でも、どれも通っている。
  - 定義が変わったので s2-c3 は検証待ちに戻り、再実行用スクリプトは作り直しになる。
- 2026-12-10（5 回目。とりまとめ役の依頼。18:10）: s2-c3 の文を、見るのはテストのコードだけと読める形に直した。要件 r4 の意味（前からあるテストを消さない・弱めない）は変えていない。比べる元（Daihon `bed8a4a`、Kantoku `72cceec`、Sakka `b23339f`）も変えていない。
  - **わけ**（とりまとめ役が伝えた事実）: stuck-same-reason の修正ループで、担当のチェックは 4/4 で通ったが、s2-c3 が Kantoku の `crates/kantoku-core/src/auto_fix.rs` の製品のコードの行（設定を読む所。テストのモジュールより前）が書き換わったことで落ち、判定が「merge しない」になった。前の再実行用スクリプトは `.rs` の消えた行の全部を見ていたので、比べる元が固定されている限り、Daihon と Kantoku の製品のコードを 1 行でも変える直しは、どの行でもこのチェックで落ちる形だった。
  - 残したこと: 比べる元にあった `#[test]` の関数の名前が全部残る、前からあるテストの `assert` を消す・期待を緩める変更が無い（日付の値だけはよい）、`#[ignore]` を足していない（前の文では「期待を緩める」に含めて読んでいたものを、はっきり書いた）。
  - 876a9fc（script-start-busy-retry の直し）を除く文は残し、「テストのコードを変えた分」と範囲を合わせた（Sakka の判断）。876a9fc がテストのコードを変えていなければ何も除かないだけで害が無く、変えていれば今までどおり除く要がある。
  - 同じ形の守りは gekidan-test-steady の s1-c4 にもあった（文は「テストの中の」だが、再実行用スクリプトは `gekidan/src` の消えた行のうち `unwrap`・`expect` のある行を全部見ていた）ので、同じように直した。kantoku-test-no-git-name/s2-c3・script-start-busy-retry/s3-c2・sakka-test-steady/s1-c4 は、文もスクリプトもテストの中（またはテストのファイル）だけを見ているので変えていない。
  - 定義が変わったので s2-c3 は検証待ちに戻り、再実行用スクリプトは作り直しになる。
- **v0.2.1 の行との関わり**: 作る順はこの行 → yanked-crates-swap → 版上げ（daihon-version-up → gekidan-version-up → readme-v021-note → version-set-pin）。Kantoku と Sakka の指す Daihon の commit は、この行では動かさない（Kantoku と Sakka のテストは自分の写しを使い、`daihon-core` の中身はこの行で変わらないため）。0.2.1 にした Daihon の commit に合わせるのは version-set-pin。`main` とタグは行にしない（とりまとめ役が 4 つの `dev` の CI が通ったところで表を出し、オーナーの OK を待つ）。
- 2026-12-11（1 時台。とりまとめ役の取り次ぎ）: 12/10 の夜に仮に決めた、守りのチェックをテストのコードだけにする形（上の 5 回目の s2-c3 の直し）は、オーナーが「7 つとも、そのままでかまいません」と追認した（追認済み）。
- 2026-12-12（17 時台。とりまとめ役の依頼。オーナーの答えを、とりまとめ役が取り次いだもの）: s2-c3 に、kantoku-prompt-not-arg の Q-e でオーナーが認めた 8 行（Kantoku の `crates/kantoku-core/tests/` の `common/e2e.rs`・`parallel_parts.rs`・`clarify_and_notify.rs`・`phase1_capabilities.rs` の、偽のエージェントが頼みを最後の引数から読む 2 行ずつ）だけを、ファイルと行の中身で名指しして通す例外を足した。オーナーの言葉:「1 にします（偽のエージェントの読み方だけを変える。4 ファイルの 8 行。assert の行は変えない。守りのチェックには、この 8 行だけの名指しの例外）。」認めたのはこの 8 行かぎり。チェックは外さず、比べる元の commit も変えず、ほかの行の消し・書き換えは今までどおり落とす。代わりに足した行は kantoku-prompt-not-arg の s2-c3 が見る。定義が変わったので検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-10: 見本の期限切れで落ちたテストの直しを、お勧めの案で書いた
- 2026-12-10: 案 C に決まり、原本の期限はとりまとめ役が直す形にし、形式チェックのテストの日付の確認を足した
- 2026-12-10: 前からあるテストが残る確認で、Sakka の比べる元を今回入った版にした
- 2026-12-10: 前からあるテストが残る確認を、テストのコードだけを見る形にした
- 2026-12-12: 偽のエージェントが頼みを読む 8 行だけ、テストの書き換えとして通すようにした
