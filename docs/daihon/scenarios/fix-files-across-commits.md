---
id: fix-files-across-commits
---

## 概要
修正ループは、開発役の試行で変わったファイルを、試行の前と後の「commit していない変更」の差で決めている。開発役が試行の中で commit すると、前も後もきれいなファイルは一覧に出ず、その一覧を見ている守り（台本の場所と試験台の原本の場所を変えた試行は失格）がすり抜ける。締めの「開発役が変えた前からある文書とテスト」も、最後の HEAD と比べているので、commit された書き換えは出ない。反対に、修正ループを始める前からあった commit していない変更は、開発役が変えたものとして締めの一覧に混ざる（GitHub の Issue #53。とりまとめ役がコードを読んで見つけたもので、再現はしていない）。
デーモンが修正ループを自動で回し、締めの一覧に何も出なかった直しを自動で入れるようになる前に、ここをふさぐ。試行ごとに、試行を始めた時点（リポジトリごと、サブモジュールを含む）と比べて変わったファイルを決め、締めの一覧は修正ループを始めた時点と比べて決める。始める前からあった変更は消さずに、別の欄に分けて出す（オーナーの Q4 の答え）。

## 要件
- r1: 開発役の 1 回の試行で変わったファイルは、試行を始めた時点の中身（commit した分と、commit していない変更の両方。リポジトリのルートと、その中のサブモジュールごと）と比べて決まり、開発役が試行の中で commit しても漏れない
- r2: r1 の一覧で、台本の場所（台本ディレクトリ）か原本の場所（`.kantoku-guard.json` の場所。サブモジュールの中を含む）のファイルが変わっていれば、今までどおり試行を失格にして、変えたファイルを理由に出し、「merge しない」で終える（rerun-before-done の r7・r10）。commit した変更でも同じ
- r3: 試行を始める前からあった commit していない変更（人やとりまとめ役の作業中の変更）は、開発役がその試行でさらに変えなければ、試行の変更に数えず、失格にもしない
- r4: 締めの「開発役が変えた前からある文書とテスト」（fix-review-hints の r5）は、修正ループを始めた時点の中身と比べて決まる。開発役が commit した書き換えも、commit していない書き換えも出る。サブモジュールの中で commit した書き換えも、親からの場所で出る
- r5: 修正ループを始めた時点で commit していない変更があった前からある文書とテストは、r4 の一覧とは別の行に、「ループの前から」の語とともに、ファイルごとに、そのときの HEAD と比べた足した行数と消した行数（`+<数> -<数>`）つきで出る。無ければ出ない。開発役がそのファイルをさらに変えていれば、r4 の一覧にも（始めた時点の中身と比べた行数で）出る
- r6: `--json` の出力で、r4 の一覧は今までどおり `changed_existing` に、r5 の一覧は `changed_before_loop` に、どちらも `path`・`kind`・`added`・`removed` つきで出る。r5 が無ければ `changed_before_loop` は空の配列
- r7: 出力の最後の行は今までどおり判定の行で、判定の直前は今までどおり次の一手の行（出るとき）。開発役が commit したことは、今までどおり「git の動き」（fix-git-moves）にも出る

## ステップ

### Step 1: 試行の中で commit しても、守りが効く
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && cd "$W" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、偽の開発役 `$D/worker.sh`（`daihon/state/scripts/session-handoff/s2-c1.sh` の末尾に `# 開発役が足した行` を足し、`git add daihon/state/scripts/session-handoff/s2-c1.sh && git -c user.name=t -c user.email=t@example.invalid commit -qm x` で commit してから、`fixed.txt` を作る）を置いて、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $D/worker.sh" > "$D/out.txt"; echo "exit=$?"` と `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` を実行する → `exit=` のあとが 0 でない。標準出力の最後の空でない行が `判定: merge しない` で始まり、それより前に `失格` と `daihon/state/scripts/session-handoff/s2-c1.sh` をどちらも含む行がある。`jq` は `failed`（失格の試行の見張りで「通った」になっていない）
  - covers: r1, r2
  - title: 開発役が再実行用スクリプトを書き換えて commit しても、失格になる
- [auto] s1-c2: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); S=$D/sub; mkdir -p "$S/examples" && cd "$S" && echo base > examples/sample.txt && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm sub && cp -R "$ROOT/Daihon/examples/v2" "$D/w" && cd "$D/w" && printf '%s\n' '{ "original_dirs": ["tool/examples"] }' > .kantoku-guard.json && git init -q && git -c protocol.file.allow=always submodule add -q "$S" tool && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、偽の開発役 `$D/worker.sh`（`tool/examples/sample.txt` の末尾に 1 行足し、`git -C tool -c user.name=t -c user.email=t@example.invalid commit -qam x` でサブモジュールの中だけで commit し、親のリポジトリでは commit せず、`fixed.txt` を作る）を置いて、s1-c1 と同じ修正ループを実行する → `exit=` のあとが 0 でない。標準出力の最後の空でない行が `判定: merge しない` で始まり、それより前に `失格` と `tool/examples/sample.txt` をどちらも含む行がある
  - covers: r1, r2
  - title: サブモジュールの中の原本を書き換えて commit しても、失格になる
- [auto] s1-c3: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && cd "$W" && echo base > notes.txt && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base && printf '%s\n' '人の作業中のメモ' >> daihon/triage.md` のあと（台本の場所に、修正ループの前から commit していない変更を置く）、偽の開発役 `$D/worker.sh`（`notes.txt` の末尾に 1 行足して `git add notes.txt && git -c user.name=t -c user.email=t@example.invalid commit -qm x` で commit し、`fixed.txt` を作る）を置いて、s1-c1 と同じ修正ループを実行する → `exit=0`。標準出力の最後の空でない行が `判定: merge してよい` で始まり、標準出力のどの行にも `失格` が無い
  - covers: r3
  - title: 修正ループの前からあった台本の変更は、開発役の変更に数えない

### Step 2: 締めの一覧は、修正ループを始めた時点と比べる
- [auto] s2-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && cd "$W"` のあと、写しに前からあるファイルとして `README.md`（`# demo` と `引き継ぎ先は 1 つだけ指定できる` の 2 行）と `docs/usage.md`（1 行）を作ってから `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` を実行し、偽の開発役 `$D/worker.sh`（`README.md` の 2 行目を別の文に書き換えて `git add README.md && git -c user.name=t -c user.email=t@example.invalid commit -qm x` で commit し、`docs/usage.md` の末尾に 2 行足して commit せず、`fixed.txt` を作る）を置いて、s1-c1 と同じ修正ループを実行し、同じ準備を別の写しに作り直して、同じ修正ループを `--json > "$D/out.json"` を付けて実行してから `jq -c '[.changed_existing[] | {path, kind, added, removed}] | sort_by(.path)' "$D/out.json"` を実行する → どちらの `kantoku fix` も終了コード 0。1 回目の標準出力の最後の空でない行が `判定: merge してよい` で始まり、それより前に `README.md` と `+1` と `-1` を含む行と、`docs/usage.md` と `+2` と `-0` を含む行がある。`jq` の出力が `[{"path":"README.md","kind":"doc","added":1,"removed":1},{"path":"docs/usage.md","kind":"doc","added":2,"removed":0}]`
  - covers: r4, r6, r7
  - title: 開発役が commit した文書の書き換えも、締めの一覧に出る
- [auto] s2-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); S=$D/sub; mkdir -p "$S" && cd "$S" && printf '%s\n' '# tool' > README.md && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm sub && cp -R "$ROOT/Daihon/examples/v2" "$D/w" && cd "$D/w" && git init -q && git -c protocol.file.allow=always submodule add -q "$S" tool && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、偽の開発役 `$D/worker.sh`（`tool/README.md` の行を別の文に書き換えて `git -C tool -c user.name=t -c user.email=t@example.invalid commit -qam x` でサブモジュールの中だけで commit し、`fixed.txt` を作る）を置いて、s1-c1 と同じ修正ループを実行する → `exit=0`。標準出力の最後の空でない行が `判定: merge してよい` で始まり、それより前に `tool/README.md` と `+1` と `-1` を含む行がある
  - covers: r4
  - title: サブモジュールの中で commit した文書の書き換えも、親からの場所で出る
- [auto] s2-c3: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && cd "$W"` のあと、写しに前からあるファイルとして `README.md`（`# demo` と `引き継ぎ先は 1 つだけ指定できる` の 2 行）、`docs/usage.md`（1 行）、`tests/test_cli.sh`（`test 1 = 1` の 1 行）を作ってから `git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` を実行し、修正ループの前の commit していない変更として、`docs/usage.md` の末尾に 1 行足し、`tests/test_cli.sh` の行を `test 2 = 2` に書き換える。続けて偽の開発役 `$D/worker.sh`（`README.md` の 2 行目を別の文に書き換え、`tests/test_cli.sh` の行を `test 3 = 3` に書き換え、どちらも commit せず、`fixed.txt` を作る）を置いて、s1-c1 と同じ修正ループを実行し、同じ準備を別の写しに作り直して、同じ修正ループを `--json > "$D/out.json"` を付けて実行してから `jq -c '{dev: [.changed_existing[] | {path, added, removed}] | sort_by(.path), before: [.changed_before_loop[] | {path, kind, added, removed}] | sort_by(.path)}' "$D/out.json"` を実行する → どちらの `kantoku fix` も終了コード 0。1 回目の標準出力の最後の空でない行が `判定: merge してよい` で始まり、それより前に `ループの前から` を含む行がある。その行の下（またはその行の中）に `docs/usage.md` と `+1` と `-0` を含む行と、`tests/test_cli.sh` と `+1` と `-1` を含む行がある。`jq` の出力が `{"dev":[{"path":"README.md","added":1,"removed":1},{"path":"tests/test_cli.sh","added":1,"removed":1}],"before":[{"path":"docs/usage.md","kind":"doc","added":1,"removed":0},{"path":"tests/test_cli.sh","kind":"test","added":1,"removed":1}]}`
  - covers: r5, r6
  - title: 修正ループの前からあった変更は、開発役の一覧に混ざらず、別の欄に出る

## メモ
- 2026-12-06（13 時すぎ）: とりまとめ役の依頼で詳細を書いた。GitHub の Issue #53。オーナーの言葉（12/6 昼）「作る前に、次の 3 つを済ませる。…#53（開発役が commit すると変更の一覧から漏れる）を直す。」と、Q4 の答え（お勧めどおり。始める前からあった変更は黙って消さずに、別の欄「ループの前からあった変更」として出す）。
- 足す先の fix-review-hints・fix-git-moves・rerun-before-done は通っているので、そこに足さず、定義も変えずに別の行にした（前の回の案のまま）。after は通っている fix-review-hints・fix-git-moves だけ（作る順の縛りにならない）。dev-everywhere・script-keep-mark・fix-verdict-unverified とは縛らない（オーナー）。P1 はオーナーの名指しのため。リスクフラグの条件にはどれも当たらない（1 台の機械の中の git の比べ方の直し。git は手元の道具で `third-party-app` に数えない）。先行調査は作らない。
- 範囲の決めごと（Sakka）:
  - r1 の「試行を始めた時点の中身」は、commit していない変更も含めた作業中のフォルダの姿。HEAD だけと比べると、試行の前からあった commit していない変更（r3）が試行の変更に見えてしまうため。比べ方（HEAD と作業中の中身の控え、`git stash create` の形など）は作る側に任せる。ただし開発役は git stash を使わない決まりなので、Kantoku が控えを取るときも作業中のフォルダと stash の数を変えない形にする（fix-git-moves の「stash の数」が動かないように）。
  - fix-review-hints の r5 は「作業中のフォルダの commit していない変更全部（前の修正ループの merge していない変更を含む）」を一覧に出していた（そのメモの「r5 の範囲は…」）。この行で、その範囲は「修正ループを始めた時点と比べた変更」（r4）と「ループの前からあった変更」（r5）に分かれる。fix-review-hints の要件とチェックの文は変えていない（チェックはどれも、修正ループの前に commit していない文書の変更を置いていないので、この直しのあとも通る見込み）。
  - r5 の行数は、そのときの HEAD と比べる（ループの前の変更そのものの大きさ）。r4 の行数は、修正ループを始めた時点の中身と比べる（開発役が足した分だけ）。s2-c3 の `tests/test_cli.sh` は両方に出る形で、この 2 つの数え方を見る。
  - 締めの一覧に出す「前からある文書とテスト」の見分け方（名前と場所、ソースの中のテスト）は fix-review-hints・fix-hints-new-and-inline のまま。
- 言い回しは縛らず、チェックは `失格`・`ループの前から` の語、ファイルの場所、`+<数> -<数>`、JSON の値で見る。端末の行の例（Sakka の案。作る側が変えてよい）: `修正ループの前からあった変更（開発役の変更には数えていない）:` に続けて `  docs/usage.md +1 -0` の形で 1 ファイル 1 行。
- `--json` の項目の名前 `changed_before_loop` は Sakka の仮決め。
- s1-c3 で台本の場所に置く前からの変更は、`daihon/triage.md` の末尾の自由記述の 1 行（`- ` で始めないので、仕分けの行として読まれない）。台本の形式チェックも見張りの結果も変えない。
- サブモジュールの作り方は fix-git-moves の s1-c3、fix-review-hints の s2-c2 と同じ（手元のフォルダを足すのに `protocol.file.allow=always` が要る）。s1-c2 の `.kantoku-guard.json` の書き方は、Gekidan のもの（`{ "original_dirs": ["Daihon/examples"] }`）と同じ形。
- 「merge してよい」までの回し方は fix-review-hints の s1-c1 と同じ（`SAMPLE_CLI_FULL=1` で落ちるようになるチェックが無く、名指しした `session-handoff` は落ちていた `s2-c1` が通る）。開発役が commit すると「git の動き」の行が出るが、判定は変わらない（fix-git-moves の r5）。
- git を動かすのは、どのチェックも `mktemp -d` の一時フォルダの中のリポジトリだけ。作業中の Gekidan の git には触らない。
- 直す前の道具では、s1-c1・s1-c2 は commit した変更が試行の一覧に出ないので失格にならず落ちる。s2-c1 は `README.md` が出ず、s2-c2 は `tool/README.md` が出ずに落ちる。s2-c3 は `docs/usage.md` が開発役の一覧に混ざり、`changed_before_loop` も無いので落ちる。s1-c3 は直す前の道具でも通る見込み（r3 は今の作りでも守られていて、壊さないことを見る）。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s1-c3・s2-c1・s2-c2・s2-c3 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、`session-handoff` を強いモデルなしで回す修正ループは、この検証待ちのせいで「merge しない」になり、期待が成り立たなくなるため。除くのは commit の前なので、修正ループの前からある変更には数えられない。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-06: 開発役が commit しても守りと締めの一覧に出ること、ループの前の変更を分けることの確かめを書いた
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
