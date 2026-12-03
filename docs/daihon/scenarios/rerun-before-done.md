---
id: rerun-before-done
---

## 概要
修正ループの開発役は、担当シナリオのチェックを確かめないまま「終わった」と言うことがある。そのたびに見張り直し（初めてのチェックは強いモデルで確かめるので時間がかかる）を待ち、残りをもう一度頼むことになる。2026-12-02 の作り直しでは、開発役の 1 回目は 8 分で終わったが、そのあとの見張り直しに 38 分かかり、残りは 2 回目で入った。
開発役が終える前に、見張りが残した再実行用スクリプトを、記録を変えずに自分で走らせられるようにし、渡すタスクでそうするよう伝える。チェックを付けるのは今までどおり見張り役だけで、開発役が走らせた結果は記録にならない。

## 要件
- r1: 開発役に渡すタスクに、終わったと言う前に担当シナリオの再実行用スクリプトを走らせることと、その打ち方が書かれている
- r2: タスクに、再実行用スクリプトで確かめられるチェックと、確かめられないチェック（スクリプトがない・定義が変わってスクリプトが古い・人の確認）が理由つきで分かれて並び、確かめられないものは手順を読んで自分で確かめるよう書かれている
- r3: 担当シナリオの再実行用スクリプトを、モデルを使わず、記録を変えずに走らせる口があり、チェックごとに、通った・落ちた（理由 1 行）・走らせられない（理由）が出る
- r4: その口は、落ちたチェックがあれば終了コードが 0 でなく、通っても落ちても台本ディレクトリのファイルを 1 つも変えない
- r5: 修正ループの中で開発役がその口を走らせても修正ループは止まらず、そのあとの記録は見張り役の根拠だけで付く

## ステップ

### Step 1: タスクで伝える
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-rerun && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun && cd ~/Gekidan/.tmp/try-rerun && git init -q && git add -A && git commit -qm base && KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run` のあと `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、終わったと言う前に再実行用スクリプトを走らせるよう書いた節があり、打ち方 `kantoku watch --once --scenario session-handoff --no-model --no-record` が書かれている。タスクの最後の行は今までどおり「チェックを付けるのは Kantoku の見張り役だけ。作業エージェントは台本ディレクトリに書き込まない。」
  - covers: r1
- [auto] s1-c2: 続けて `cat .kantoku/tasks/*-session-handoff.md` を実行する → 再実行用スクリプトで確かめられるチェックとして `s1-c2` と `s2-c1` が、確かめられないチェックとして `s1-c1`（定義が変わってスクリプトが古い）と `s2-c2`（人の確認）が理由つきで分かれて並び、確かめられないものは手順を読んで確かめるよう書かれている
  - covers: r2

### Step 2: 記録を変えずに走らせる
- [auto] s2-c1: 続けて `(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-before.txt && PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-handoff --no-model --no-record` のあと `(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-after.txt && diff rerun-before.txt rerun-after.txt` を実行する → `kantoku watch` は終了コード 0 で、`s1-c2` と `s2-c1` が通った、`s1-c1` はスクリプトが古いので走らせていない、`s2-c2` は人の確認なので走らせていない、と出て、最後に記録は変えていないと出る。`diff` は何も出さない
  - covers: r3, r4
- [auto] s2-c2: 続けて `mkdir -p bin && printf '#!/bin/sh\n[ "$1" = status ] && exit 0\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > bin/sample-cli && chmod +x bin/sample-cli && PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-handoff --no-model --no-record` のあと `jq -r '.checks["s1-c2"].result.state' daihon/state/scenarios/session-handoff.json` と `rm -rf bin` を実行する（`status` だけ何も出さない偽物の `sample-cli` で走らせる） → `kantoku watch` は終了コードが 0 でなく、`s1-c2` が落ちたと、落ちた理由の 1 行（スクリプトが標準エラーに出した最後の行か、終了コード）つきで出る。`jq` は `passed`（記録は変わっていない）
  - covers: r3, r4

### Step 3: 修正ループの中で走らせても、記録は見張り役が付ける
- [auto] s3-c1: 続けて `printf 'kantoku watch --once --scenario session-handoff --no-model --no-record > worker-rerun.log 2>&1\n' > ~/Gekidan/.tmp/try-rerun-worker.sh && PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-worker.sh"` のあと `cat worker-rerun.log`、`jq -r '.checks["s2-c1"].result.by' daihon/state/scenarios/session-handoff.json`、`git diff --stat HEAD -- daihon ':!daihon/state'` を実行する（開発役は、再実行の口を走らせて結果をファイルに残すだけの偽物） → `kantoku fix` は「落ちていたチェックが通りました」まで進み（開発役の実行が、ロックや台本の番人に止められない）、`worker-rerun.log` に `s2-c1` が通ったと出ていて、`jq` は `script`、`git diff` は何も出さない
  - covers: r5

## メモ
- 記録を変えずに走らせる口は、`kantoku watch` に `--no-record` を足す形（`kantoku watch --no-model --no-record`）にした。いまの `--no-model` は結果を記録するので、それとは別の口が要る。2026-12-03 にオーナーがこの形のままでよいと決めた（とりまとめ役のお勧めどおり）。
- 作業エージェントが自分で「通った」を付けた変更は取り込まれない決まり（agent-cannot-check）は変えない。この口は記録を書かないので、その決まりとぶつからない。
- まだ一度も見張りで確かめていないチェックには再実行用スクリプトが無い。そのことはタスクの「確かめられないチェック」で分かる（とりまとめ役の代理回答）。
