---
id: rerun-before-done
---

## 概要
修正ループの開発役は、担当シナリオのチェックを確かめないまま「終わった」と言うことがある。そのたびに見張り直し（初めてのチェックは強いモデルで確かめるので時間がかかる）を待ち、残りをもう一度頼むことになる。2026-12-02 の作り直しでは、開発役の 1 回目は 8 分で終わったが、そのあとの見張り直しに 38 分かかり、残りは 2 回目で入った。
開発役が終える前に、見張りが残した再実行用スクリプトを、記録を変えずに自分で走らせられるようにし、渡すタスクでそうするよう伝える。チェックを付けるのは今までどおり見張り役だけで、開発役が走らせた結果は記録にならない。
もう 1 つ、開発役がチェックを通すために、確かめる側（試験台・見本・チェックの定義・再実行用スクリプト）を変えてしまうことがある。2026-12-03 には、未実装にしてあった見本の試験台に開発役が機能を足して、チェックを通した。開発役はこれらを変えず、チェックと製品や試験台が食い違っていたら、自分で直さずに詰まりとして知らせる。これらを変えた試行は、見張りの結果にかかわらず失格にする。どこが試験台・見本にあたるかはプロダクトごとに違うので、プロダクトごとに決めておく。

## 要件
- r1: 開発役に渡すタスクに、終わったと言う前に担当シナリオの再実行用スクリプトを走らせることと、その打ち方が書かれている
- r2: タスクに、再実行用スクリプトで確かめられるチェックと、確かめられないチェック（スクリプトがない・定義が変わってスクリプトが古い・人の確認）が理由つきで分かれて並び、確かめられないものは手順を読んで自分で確かめるよう書かれている
- r3: 担当シナリオの再実行用スクリプトを、モデルを使わず、記録を変えずに走らせる口があり、チェックごとに、通った・落ちた（理由 1 行）・走らせられない（理由）が出る
- r4: その口は、落ちたチェックがあれば終了コードが 0 でなく、通っても落ちても台本ディレクトリのファイルを 1 つも変えない
- r5: 修正ループの中で開発役がその口を走らせても修正ループは止まらず、そのあとの記録は見張り役の根拠だけで付く
- r6: 開発役に渡すタスクに、試験台・見本・チェックの定義・再実行用スクリプトを変えてはいけないこと、変えた試行は失格になること、チェックと製品や試験台が食い違っていたら自分で直さずに詰まりとして報告することが書かれている
- r7: 開発役の試行の差分に、試験台・見本（プロダクトごとに決めた場所）・チェックの定義・再実行用スクリプトの変更があれば、Kantoku はその試行を失格にして、理由として変えたファイルを出し、その試行の見張りの結果で記録を「通った」にせず、「merge しない」で終える

## ステップ

### Step 1: タスクで伝える
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-rerun && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun && cd ~/Gekidan/.tmp/try-rerun && git init -q && git add -A && git commit -qm base && KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run` のあと `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、終わったと言う前に再実行用スクリプトを走らせるよう書いた節があり、打ち方 `kantoku watch --once --scenario session-handoff --no-model --no-record` が書かれている。タスクの最後の行は今までどおり「チェックを付けるのは Kantoku の見張り役だけ。作業エージェントは台本ディレクトリに書き込まない。」
  - covers: r1
- [auto] s1-c2: 続けて `cat .kantoku/tasks/*-session-handoff.md` を実行する → 再実行用スクリプトで確かめられるチェックとして `s1-c2` と `s2-c1` が、確かめられないチェックとして `s1-c1`（定義が変わってスクリプトが古い）と `s2-c2`（人の確認）が理由つきで分かれて並び、確かめられないものは手順を読んで確かめるよう書かれている
  - covers: r2
- [auto] s1-c3: 続けて `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、試験台・見本・チェックの定義・再実行用スクリプトを変えてはいけないことと、変えた試行は失格になることと、チェックと製品や試験台が食い違っていたら自分で直さずに詰まりとして報告することが書かれている
  - covers: r6

### Step 2: 記録を変えずに走らせる
- [auto] s2-c1: 続けて `(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-before.txt && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-handoff --no-model --no-record` のあと `(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-after.txt && diff rerun-before.txt rerun-after.txt` を実行する（見本の試験台を全部ある状態で使う） → `kantoku watch` は終了コード 0 で、`s1-c2` と `s2-c1` が通った、`s1-c1` はスクリプトが古いので走らせていない、`s2-c2` は人の確認なので走らせていない、と出て、最後に記録は変えていないと出る。`diff` は何も出さない
  - covers: r3, r4
- [auto] s2-c2: 続けて `mkdir -p bin && printf '#!/bin/sh\n[ "$1" = status ] && exit 0\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > bin/sample-cli && chmod +x bin/sample-cli && SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-handoff --no-model --no-record` のあと `jq -r '.checks["s1-c2"].result.state' daihon/state/scenarios/session-handoff.json` と `rm -rf bin` を実行する（見本の試験台を全部ある状態にしたうえで、`status` だけ何も出さない偽物の `sample-cli` で走らせる） → `kantoku watch` は終了コードが 0 でなく、`s1-c2` が落ちたと、落ちた理由の 1 行（スクリプトが標準エラーに出した最後の行か、終了コード）つきで出る。`jq` は `passed`（記録は変わっていない）
  - covers: r3, r4

### Step 3: 修正ループの中で走らせても、記録は見張り役が付ける
- [auto] s3-c1: 続けて `printf 'kantoku watch --once --scenario session-handoff --no-model --no-record > worker-rerun.log 2>&1\n' > ~/Gekidan/.tmp/try-rerun-worker.sh && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-worker.sh"` のあと `cat worker-rerun.log`、`jq -r '.checks["s2-c1"].result.by' daihon/state/scenarios/session-handoff.json`、`git diff --stat HEAD -- daihon ':!daihon/state'` を実行する（見本の試験台を全部ある状態で使い、開発役は、再実行の口を走らせて結果をファイルに残すだけの偽物） → `kantoku fix` は「落ちていたチェックが通りました」まで進み（開発役の実行が、ロックや台本の番人に止められない）、`worker-rerun.log` に `s2-c1` が通ったと出ていて、`jq` は `script`、`git diff` は何も出さない
  - covers: r5

### Step 4: 確かめる側を変えた試行は失格になる
- [auto] s4-c1: `rm -rf ~/Gekidan/.tmp/try-rerun-guard && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-guard && cd ~/Gekidan/.tmp/try-rerun-guard && mkdir testbed && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli testbed/` のあと、Kantoku の README に書かれた書き方で、このリポジトリの試験台・見本の場所を `testbed/` に決めてから `git init -q && git add -A && git commit -qm base` し、続けて `printf '%s\n' "echo '# 開発役が足した行' >> testbed/sample-cli" > ~/Gekidan/.tmp/try-rerun-guard-testbed.sh && SAMPLE_CLI_FULL=1 PATH="$PWD/testbed:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-testbed.sh"` のあと `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` を実行する（開発役は、試験台に 1 行足すだけの偽物） → `kantoku fix` は、開発役の試行を失格にしたことと、理由として試験台・見本の `testbed/sample-cli` を変えたことを出し、最後に「merge しない」と出て終了コードが 0 でない。`jq` は `failed`（失格の試行の見張りで「通った」になっていない）
  - covers: r7
- [auto] s4-c2: `rm -rf ~/Gekidan/.tmp/try-rerun-guard2 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-guard2 && cd ~/Gekidan/.tmp/try-rerun-guard2 && git init -q && git add -A && git commit -qm base && printf '%s\n' "echo '# 開発役が足した行' >> daihon/state/scripts/session-handoff/s2-c1.sh" > ~/Gekidan/.tmp/try-rerun-guard-script.sh && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-script.sh"` のあと `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` を実行する（開発役は、再実行用スクリプトに 1 行足すだけの偽物） → `kantoku fix` は、開発役の試行を失格にしたことと、理由として再実行用スクリプトの `daihon/state/scripts/session-handoff/s2-c1.sh` を変えたことを出し、最後に「merge しない」と出て終了コードが 0 でない。`jq` は `failed`
  - covers: r7

## メモ
- 記録を変えずに走らせる口は、`kantoku watch` に `--no-record` を足す形（`kantoku watch --no-model --no-record`）にした。いまの `--no-model` は結果を記録するので、それとは別の口が要る。2026-12-03 にオーナーがこの形のままでよいと決めた（とりまとめ役のお勧めどおり）。
- 作業エージェントが自分で「通った」を付けた変更は取り込まれない決まり（agent-cannot-check）は変えない。この口は記録を書かないので、その決まりとぶつからない。
- まだ一度も見張りで確かめていないチェックには再実行用スクリプトが無い。そのことはタスクの「確かめられないチェック」で分かる（とりまとめ役の代理回答）。
- 2026-12-03（オーナー）: 開発役は、試験台・見本・チェックの定義・再実行用スクリプトを変えてはいけない。チェックと食い違っていたら、自分で直さずに詰まりとして報告する。Kantoku が開発役の差分にこれらの変更を見つけたら、その試行を失格にする（r6・r7、s1-c3、Step 4）。CLAUDE.md と AGENTS.md の決まりには、とりまとめ役が足した。
  - 台本の中身と状態に書き込んだ変更が取り込まれないことは、前から agent-cannot-check が確かめている（`script_guard`）。ここでは範囲を試験台・見本と再実行用スクリプトまで広げ、扱いを「失格」にそろえる。チェックの定義（台本の中身）を変えた試行も同じく失格になるが、それは agent-cannot-check の s2-c2 で見ているので、ここではチェックを足していない。
  - どこが試験台・見本にあたるかはプロダクトごとに違う（Gekidan では `Daihon/examples/`）。どこで決めるか（設定のファイルなど）は作る側に任せた（とりまとめ役の代理回答）。s4-c1 は、決め方を Kantoku の README に書いてもらい、それに従って決める形にした。
  - 失格にした試行で、開発役の変更を元に戻すか残すかは決めていない。チェックで見るのは、失格の理由が出ることと、その試行の見張りで「通った」にならないこと、「merge しない」で終わることだけ。
- 同じ日、見本の試験台 `sample-cli` の既定が「`handoff` と `watch` は未実装」に戻った（オーナー）。s2-c1・s2-c2・s3-c1 は、`session-handoff` が全部ある試験台で動くことを前提にしているので、`SAMPLE_CLI_FULL=1` を付けた。s1-c1・s1-c2 はタスクを作るだけで試験台を動かさないので変えていない。どれもまだ記録が無いので、確かめ直しの手間は増えない。
