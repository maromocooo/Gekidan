---
id: own-ci-watch
---

## 概要
Gekidan 自身の台本の見張りは、今は手元の Mac Studio でしか回っていない。Gekidan は OSS として公開するので、リポジトリを開いた人にも、オーナーが手元にいないときにも、Gekidan 自身の台本が今どこまで通っているかが分かるようにしたい。
Gekidan のリポジトリに、GitHub Actions の macOS の環境で、Daihon・Kantoku・Sakka をビルドして Gekidan 自身の台本全体をモデルなしで見張る CI を足し、結果を README の印で見せる。モデルの鍵は CI に渡さず、強いモデルが要るチェックは CI では確かめない。見張りの結果は CI の中だけのもので、台本の状態として commit しない。

## 要件
- r1: Gekidan のリポジトリに CI があり、GitHub Actions の macOS（macos-latest）で、管理者の権限を使わずに走る
- r2: CI は main への push と、main への pull request のたびに走る
- r3: CI はサブモジュール（Daihon・Kantoku・Sakka）ごと取り、3 つの道具をビルドして、Gekidan 自身の台本全体をモデルなしで 1 回見張る。モデルの鍵は使わない
- r4: 見張りで落ちたチェックが 1 つでもあれば CI は落ちる。モデルが要るチェック（再実行用スクリプトがない・古い）と人の確認は、落ちたに数えない
- r5: CI は台本の状態を commit も push もしない
- r6: Gekidan の README の先頭に CI の結果の印があり、印は `branch=main` を明示して、main の最新の結果（通った・落ちた）が分かる

## ステップ

### Step 1: CI が main で macOS で走るようになっている
- [auto] s1-c1: `git -C ~/Gekidan fetch -q origin && git -C ~/Gekidan ls-tree --name-only origin/main .github/workflows/` を実行し、出たファイルのうち `macos-latest` で走るものを `git -C ~/Gekidan show origin/main:<そのファイル>` で読む → `runs-on: macos-latest` で、`on:` に `main` への `push` と `pull_request` があり、サブモジュールごと取る設定と、Daihon・Kantoku・Sakka のビルドと、`kantoku watch` を `--no-model` つきで台本全体に走らせる手順がある。`sudo`、`git commit`、`git push` はどこにも無く、モデルの鍵（`ANTHROPIC`・`OPENAI` などを名前に含む secrets）を読んでいない
  - covers: r1, r2, r3, r5

### Step 2: main の最新の commit で見張りが通っている
- [auto] s2-c1: Gekidan の `origin` の URL から GitHub の所有者とリポジトリの名前を取り、GitHub の公開の API（認証なし）で、`origin/main` の先頭の commit（`git -C ~/Gekidan rev-parse origin/main`）に対する、s1-c1 のファイルの push の run と、その job のステップを読む → その commit の run があって `conclusion` が `success` で、3 つの道具のビルドと見張りのステップがどれも `success`（`skipped` は無い）
  - covers: r3
- [auto] s2-c2: 続けて `gh run view <その run の id> --log` で見張りのステップのログを読む → モデルを呼ばずに走ったことと、通った・落ちた・モデルが要るの件数の集計が出ていて、落ちたが 0 件
  - covers: r3, r4

### Step 3: 落ちたチェックがあれば CI が落ちる
- [auto] s3-c1: `rm -rf ~/Gekidan/.tmp/try-ownci && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-ownci && cd ~/Gekidan/.tmp/try-ownci && git init -q && git add -A && git commit -qm base && mkdir -p bin && printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > bin/sample-cli && chmod +x bin/sample-cli` のあと、s1-c1 の CI と同じ引数の `kantoku watch` を、`SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH"` で実行して終了コードを控え、続けて `rm -rf bin` のあと同じ `kantoku watch` を `SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH"` で実行する（1 回目は `list` だけ何も出さない偽物の `sample-cli` を置く。どちらも見本の試験台を全部ある状態で使う） → 1 回目は `session-start` の `s1-c2` が落ちて終了コードが 0 でない。2 回目は、スクリプトの古い `session-handoff/s1-c1` と人の確認が残っていても終了コード 0
  - covers: r4

### Step 4: README の印で分かる
- [auto] s4-c1: `git -C ~/Gekidan show origin/main:README.md` を実行する → 最初の 10 行の中に、Gekidan のリポジトリの s1-c1 のファイルの `badge.svg` を指す画像があり、`branch=main` が付いている
  - covers: r6
- [auto] s4-c2: 続けて、その印の画像を `curl -sL` で取る → 返る SVG の中に `passing` がある
  - covers: r6

## メモ
- 2026-12-03（オーナー）: Gekidan のリポジトリに、GitHub Actions の macOS で Gekidan 自身の台本をモデルなしで見張る CI を足し、README に結果の印を付ける。前回 Sakka が聞いた「Gekidan 自身の CI」も、このシナリオとして足した（オーナーがお勧めどおりとした）。作る順は portable-scripts のあと（オーナー）。after では縛っていない。
- 先行調査 own-script-macos-ci を先に回す（`third-party-app` の決まり）。CI の macOS で、手元の置き場所や道具を前提にしたスクリプトがどれだけ落ちるかを先に知るため。期限 2026-12-10 は Sakka の案（1 週間後）。
- Sakka の仮決め:
  - CI を落とすのは、見張りで落ちたチェックがあるときだけ。モデルが要るチェックと人の確認は落ちたに数えない（recheck-before-merge の r4 と同じ考え）。確かめられない（終了コード 77）チェックも落ちたに数えない。
  - 見張りの結果は CI の中だけのもので、台本の状態として commit しない（状態を書くのは手元の Kantoku で、CI が main に書き込むと作業ブランチと衝突するため）。
  - 再実行用スクリプトの 20 個前後とチェックの文が `~/Gekidan` を前提にしているので、CI の中で、取ってきたリポジトリを `~/Gekidan` に置く（リンクを張る）ことで回す。道具も `~/Gekidan/.tools/bin` から見えるようにする。どうするかは作る側が決める。
  - CI のファイルの名前は作る側が決める（s1-c1・s2-c1・s4-c1 は名前に頼らない書き方にした）。
- GitHub の公開の API は、CI の中から呼ぶと共有の IP で回数の上限に当たりやすい。CI の中では `GITHUB_TOKEN` を使ってよい（モデルの鍵ではない）。
- Step 2・Step 4 は GitHub の上の状態を読むので、linux-ci-pass と同じく「いま手元から見える `origin` の先頭の commit」の run に絞った。API が読めないとき・run がまだ終わっていないときは、再実行用スクリプトは終了コード 77 で返す。s2-c2 のログは、Studio の `gh`（オーナーが読むだけの鍵でログイン済み）で読む。
- 手元の台本全体のモデルなしの見張りは 3 分ほど（2026-12-02 の実測）。CI の時間の目標は決めていないので `numeric-target` は立てない。
- 2026-12-03（オーナーの回答。どれもとりまとめ役のお勧めどおり）:
  - 上の仮決めのうち「CI を落とすのは、見張りで落ちたチェックがあるときだけ」と、先行調査を挟んで期限を 2026-12-10 にすることは、オーナーが決めた。portable-scripts とは after で縛らない（作る順だけ portable-scripts が先）。
  - Linux（ubuntu-latest）の job は、このシナリオが通ったあとで同じ CI に足す。そのため別の行 own-ci-linux にし、after で own-ci-watch に縛った。このシナリオの要件とチェックは macOS のままで、Linux の job が無くても通る。
  - `~/Gekidan` にリンクを張って回すのは、それまでの仮決め。置き場所の前提は、最初の 10 分の体験の段（行 quick-start）で**必ず外す**（オーナー）。外したら、s3-c1 の `~/Gekidan` もその段で書き直す。
- 2026-12-03: 見本の試験台 `sample-cli` の既定が「`handoff` と `watch` は未実装」に戻った（オーナー。全部ある状態は `SAMPLE_CLI_FULL=1` を付けたときだけ）。s3-c1 は 2 回目に見本の台本全体が通ることを見るので、2 回とも `SAMPLE_CLI_FULL=1` を付けた。まだ記録が無いので、確かめ直しの手間は増えない。
