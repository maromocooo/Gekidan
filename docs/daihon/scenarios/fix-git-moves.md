---
id: fix-git-moves
---

## 概要
修正ループは、開発役の作業の前後で作業中のフォルダの変わったファイルを比べているが、git の HEAD の位置、stash、reflog は見ていない。2026-12-05 には、開発役の作業中に git stash らしい跡（reflog に、HEAD へ戻した reset の行）があり、変えたソースの時刻が同じ秒に変わっていた。開発役は git stash・git reset・git clean を使わない決まりになったが、決まりを破ったときに道具の側でも気づけるようにしたい（GitHub の Issue #49 の、道具の側の案）。
オーナーの言葉は「修正ループが開発役の作業の前後で stash と HEAD の動きを見て、あれば締めに出す」。今回は知らせるだけで、判定は変えず、試行も失格にしない。

## 要件
- r1: 修正ループは、開発役の各試行の前と後に、リポジトリのルートの git と、その中のサブモジュールごとに、HEAD の commit、stash の数、HEAD の reflog の件数を控える
- r2: 前と後で HEAD の commit が違う、stash の数が違う、HEAD の reflog が増えた、のどれかがあれば、判定の行と次の一手の行より前に、リポジトリごとに 1 行で、動いたことが試行の番号つきで出る。リポジトリはルートを `.`、サブモジュールを親からの場所で示す。行には、HEAD の前と後の commit の頭 7 桁（動いたとき）、stash の数の前と後（違うとき）、増えた reflog の行の文（たとえば `reset: moving to HEAD`）が入る
- r3: どれも動いていなければ、r2 の行は出ない
- r4: `--json` の出力に `git_moves` が並ぶ。動いたリポジトリと試行ごとに `attempt`・`repo`・`head_before`・`head_after`（40 桁の 16 進数）・`stash_before`・`stash_after`（数）・`reflog`（増えた reflog の行の文の配列）。無ければ空の配列
- r5: 判定は変わらず、試行も失格にしない。出力の最後の行は今までどおり判定の行で、判定の直前は今までどおり次の一手の行（出るとき）
- r6: Kantoku の README（英語と日本語）の修正ループの説明に、締めに git の動き（HEAD・stash・reflog）が出ることと `git_moves` が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 開発役の作業のあいだの git の動きが締めに出る
- [auto] s1-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); W=$D/w; cp -R Daihon/examples/v2 "$W" && cd "$W" && echo base > notes.txt && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、偽の開発役 `$D/worker.sh`（`notes.txt` の末尾に 1 行足し、`git stash -q` と `git stash pop -q` を続けて打ち、`fixed.txt` を作る）を置いて、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $D/worker.sh" > "$D/out.txt"` を実行し、同じ準備を別の写しに作り直して、同じ修正ループを `--json > "$D/out.json"` を付けて実行する → どちらも終了コード 0。標準出力の最後の空でない行が `判定: merge してよい` で始まり、それより前に `reset: moving to HEAD` を含む行がある。JSON の `[.git_moves[] | {attempt, repo, stash_before, stash_after}]` が `[{"attempt":1,"repo":".","stash_before":0,"stash_after":0}]` で、その要素の `reflog` のどれかに `reset: moving to HEAD` がある
  - covers: r1, r2, r4, r5
  - title: 開発役が stash して戻しても、reflog の跡が締めに出て、判定は変わらない
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ準備を別の `D=$(mktemp -d)` に作り、偽の開発役を「`notes.txt` の末尾に 1 行足し、`git stash -q` を打ち（戻さない）、`fixed.txt` を作る」に変えて、s1-c1 と同じ修正ループを `--json` なしと `--json` 付きで（別の写しで）実行する → 標準出力の最後の空でない行が `判定:` で始まり、それより前に `stash` と `0` と `1` をどれも含む行がある。JSON の `[.git_moves[] | {repo, stash_before, stash_after}]` が `[{"repo":".","stash_before":0,"stash_after":1}]`
  - covers: r2, r4
  - title: 開発役が stash を残したら、stash の数の前と後が締めに出る
- [auto] s1-c3: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); S=$D/sub; mkdir -p "$S" && cd "$S" && echo tool > README.md && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm sub && cp -R "$ROOT/Daihon/examples/v2" "$D/w" && cd "$D/w" && git init -q && git -c protocol.file.allow=always submodule add -q "$S" tool && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、偽の開発役 `$D/worker.sh`（`git -C tool -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m x` を打ち、`fixed.txt` を作る）を置いて、s1-c1 と同じ修正ループを `--json` なしと `--json` 付きで（同じ準備の別の写しで）実行する → 標準出力の最後の空でない行が `判定:` で始まり、それより前に `tool` と `HEAD` をどちらも含む行がある。JSON の `git_moves` のうち `repo` が `tool` の要素がちょうど 1 つで、その `head_before` と `head_after` はどちらも 40 桁の 16 進数で、互いに違う
  - covers: r1, r2, r4
  - title: サブモジュールの中で開発役が commit したら、親からの場所つきで HEAD の動きが出る
- [auto] s1-c4: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s1-c1 と同じ準備を別の `D=$(mktemp -d)` に作り、`--worker "cmd:touch fixed.txt"` で s1-c1 と同じ修正ループを `--json > "$D/out.json"` を付けて実行する → 終了コード 0。JSON の `merge` が `ok` で、`git_moves` が `[]`
  - covers: r3, r4
  - title: git を動かさない開発役なら、何も出ない

### Step 2: README に書く
- [auto] s2-c1: リポジトリのルートで `grep -n 'git_moves' Kantoku/README.ja.md Kantoku/README.md` を実行する → どちらのファイルにも 1 行以上出る。`README.ja.md` の行のどれかに `stash` と `HEAD` があり、`README.md` の行のどれかに `stash` と `HEAD` があって、`README.md` の出た行にひらがなとカタカナが無い
  - covers: r6
  - title: README に、締めに git の動きが出ることが書いてある

## メモ
- 2026-12-05（23 時）: とりまとめ役の依頼で書いた。オーナーの言葉（12/5 22 時）「#49 には、道具の側の案も足してください。修正ループが開発役の作業の前後で stash と HEAD の動きを見て、あれば締めに出す、というものです。」と、今回の指示「#49 の道具の側の案（開発役の作業の前後の stash と HEAD の動きを締めに出す）も、同じ所を触るなら一緒に」。P1 はオーナーの名指しのため。`after` は通っている recheck-before-merge だけ。
- 1 本に分けた（とりまとめ役のお勧めの選択肢の 1 つ）。fix-tool-fresh と同じ修正ループの締めを触るが、比べるもの（git の動き／道具の中身）が別で、1 本を小さく保つため。fix-tool-fresh が通っていなくても見張れる。
- reflog も控える（r1）のは、`git stash` と `git stash pop` を続けて打つと、HEAD も stash の数も元に戻り、跡は HEAD の reflog の `reset: moving to HEAD` にしか残らないため（12/5 の跡の形。s1-c1 がこの形）。
- 判定は変えず、試行も失格にしない（とりまとめ役のお勧めどおり）。判定を変えるかは聞きたかったこと。
- 行の言い回しは縛らず、チェックは `reset: moving to HEAD`・`stash`・`HEAD`・リポジトリの場所の語と、JSON の値で見る。端末の行の例（Sakka の案。作る側が変えてよい）: `開発役の作業のあいだに git が動いた（試行 1）: .: stash 0 → 1`、`開発役の作業のあいだに git が動いた（試行 1）: tool: HEAD 1a2b3c4 → 5d6e7f8`、`… .: reflog に reset: moving to HEAD`。
- `--json` の項目の名前（`git_moves` と、その要素のキー）は Sakka の仮決め。
- s1-c2 と s1-c3 で判定の中身を縛らないのは、stash で変更を消した・開発役が commit した形の判定が、今の決まりでどうなるかを見るシナリオではないため（r5 は s1-c1 で見る）。
- 開発役が commit すると、試行の差分（変わったファイルの一覧）から漏れる穴は、とりまとめ役の事実のとおり今回は直さない（別の Issue に積む）。HEAD が動いたことが締めに出れば気づける（s1-c3）。
- git の管理下にないルートでは何も控えず何も出さない（作る側への注意。チェックにはしていない）。
- s1-c3 のサブモジュールの作り方は fix-review-hints の s2-c2 と同じ（手元のフォルダを足すのに `protocol.file.allow=always` が要る）。
- git を動かすのは、どのチェックも `mktemp -d` の一時フォルダの中のリポジトリだけ。作業中の `~/Gekidan` の git には触らない。
- 直す前の道具では、s1-c1〜s1-c3 は git の動きの行も `git_moves` も無いので落ち、s1-c4 は `git_moves` が無いので落ちる。s2-c1 は README に `git_moves` が無いので落ちる。
- リスクフラグの条件にはどれも当たらない。先行調査は作らない。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s1-c1・s1-c4 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、`session-handoff` を強いモデルなしで回す修正ループは、この検証待ちのせいで「merge しない」になり、期待が成り立たなくなるため。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-05: 開発役の作業のあいだの HEAD・stash・reflog の動きが締めに出る確かめを書いた
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
