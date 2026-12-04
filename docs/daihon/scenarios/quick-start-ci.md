---
id: quick-start-ci
---

## 概要
quick-start で作った README の Quick start が、Linux でも何も無い所から最後まで通ることを、Gekidan の CI の実際の run で確かめる。公開の線の条件 2 の「Mac と、Linux の CI の両方で確かめる」（オーナー）のうち、Linux の CI の分を受け持つ。
CI は main への push と pull request でだけ走るので、この確認は quick-start が通って merge と push が済んだあとでしかできない。そのため quick-start から分けて、push のあとに確かめる小さなシナリオにした。

## 要件
- r1: `main` の先頭の commit（`origin/main`）に、quick-start の r7 の条件を満たす Linux（ubuntu-latest）の CI の設定がある
- r2: その commit に対する CI の push の run が成功していて、その run で README の Quick start のコマンド（clone の中でのビルドと見本の見張り）を打つステップも成功している（飛ばされていない）

## ステップ

### Step 1: push したあとの Linux の CI で通っている
- [auto] s1-c1: リポジトリのルートで `git fetch -q origin && git ls-tree --name-only origin/main .github/workflows/` を実行し、出たファイルのうち `ubuntu-latest` で走るものを `git show origin/main:<そのファイル>` で読む → `runs-on: ubuntu-latest` で、`on:` に `main` への `push` と `pull_request` があり、`pull_request_target` は無く、`permissions:` が `contents: read` だけで、`uses:` は `actions/checkout` と `actions/cache` だけ。README の Quick start のコマンドを README から読み出して打つ手順があり、`sudo` と `apt` はどこにも無い
  - covers: r1
  - title: push した main に、Quick start を Linux で打つ CI の設定がある
- [auto] s1-c2: Gekidan の `origin` の URL から GitHub の所有者とリポジトリの名前を取り、GitHub の公開の API（認証なし）で、`origin/main` の先頭の commit（`git rev-parse origin/main`）に対する、s1-c1 のファイルの push の run と、その job のステップを読む → その commit の run があって `conclusion` が `success` で、Quick start を打つステップが `success`（`skipped` ではない）
  - covers: r2
  - title: Linux の CI で、Quick start のステップが成功している

## メモ
- 2026-12-04（昼）: quick-start の見直しで分けた行（とりまとめ役の依頼と代理回答による）。s1-c1 と s1-c2 は quick-start のはじめの s3-c1 と s3-c2、r1 と r2 は quick-start の r7 の一部と r8 にあたる。quick-start には記録が無かったので、移しても失われる記録は無い。
- 確かめ方（とりまとめ役が確かめた事実）: このシナリオは修正ループで回さず、quick-start が通って merge と push が済んだあとに、`kantoku watch --scenario quick-start-ci` を修正ループなしで 1 回走らせて確かめる。12/3 の先行調査 headless-linux も、CI を push してから run を読んで確かめた。
- GitHub の上の状態を読むので、外の状態に頼る。linux-ci-pass と同じく、API が読めないとき・その commit の run がまだ終わっていないときは、再実行用スクリプトは落ちたにせず終了コード 77 で返す。
- 仮決め（Sakka）: この行のチェックが落ちたとき（CI の run が失敗したとき）は、この行で修正ループを回しても push の前には通らない。落ちた理由を発見として Sakka に渡し、Sakka が手元で同じ落ち方を再現できるチェックを quick-start に足してから、quick-start の修正ループで直す（quick-start の「通った」はそのとき外れる）。オーナーに確かめる。
- `third-party-app` は、確認を GitHub Actions と GitHub の公開の API に頼るため。先行調査は headless-linux（可）を共有する。after: quick-start は、push する中身を quick-start が作るため。P1 は公開の線の条件 2 のため（quick-start と同じ。Sakka の案）。
- このシナリオのチェックは、`~/Gekidan` を文に書かず、リポジトリのルートからの場所で書いた（quick-start のメモと同じ）。
