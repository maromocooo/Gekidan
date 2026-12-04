---
id: rerun-before-done
---

## 概要
修正ループの開発役は、担当シナリオのチェックを確かめないまま「終わった」と言うことがある。そのたびに見張り直し（初めてのチェックは強いモデルで確かめるので時間がかかる）を待ち、残りをもう一度頼むことになる。2026-12-02 の作り直しでは、開発役の 1 回目は 8 分で終わったが、そのあとの見張り直しに 38 分かかり、残りは 2 回目で入った。
開発役が終える前に、見張りが残した再実行用スクリプトを、記録を変えずに自分で走らせられるようにし、渡すタスクでそうするよう伝える。チェックを付けるのは今までどおり見張り役だけで、開発役が走らせた結果は記録にならない。
もう 1 つ、開発役がチェックを通すために、確かめる側を変えてしまうことがある。2026-12-03 には、Gekidan 自身の修正ループで、開発役が道具のリポジトリにある見本の試験台の原本（未実装にしてあった機能）に機能を足して、チェックを通した。
開発役が変えてはいけないのは、原本の場所（道具のリポジトリにある試験台・見本の原本）と、台本の場所（台本・チェックの定義・再実行用スクリプト）だけにする。見本を一時フォルダに写して修正ループを回すときの写した先は、開発中のプロダクトそのものなので、開発役が直してよい。チェックと製品や原本が食い違っていたら、自分で直さずに詰まりとして知らせる。原本の場所か台本の場所を変えた試行は、見張りの結果にかかわらず失格にし、変えたものは消さずに残して何を変えたかを知らせる。どこが原本の場所にあたるかはプロダクトごとに違うので、プロダクトごとに決めておく。

## 要件
- r1: 開発役に渡すタスクに、終わったと言う前に担当シナリオの再実行用スクリプトを走らせることと、その打ち方が書かれている
- r2: タスクに、再実行用スクリプトで確かめられるチェックと、確かめられないチェック（スクリプトがない・定義が変わってスクリプトが古い・人の確認）が理由つきで分かれて並び、確かめられないものは手順を読んで自分で確かめるよう書かれている
- r3: 担当シナリオの再実行用スクリプトを、モデルを使わず、記録を変えずに走らせる口があり、チェックごとに、通った・落ちた（理由 1 行）・走らせられない（理由）が出る
- r4: その口は、落ちたチェックがあれば終了コードが 0 でなく、通っても落ちても台本ディレクトリのファイルを 1 つも変えない
- r5: 修正ループの中で開発役がその口を走らせても修正ループは止まらず、そのあとの記録は見張り役の根拠だけで付く
- r6: 開発役に渡すタスクに、変えてはいけないのは原本の場所（道具のリポジトリにある試験台・見本の原本）と台本の場所（台本・チェックの定義・再実行用スクリプト）だけで、変えた試行は失格になること、見本を写した先は開発中のプロダクトなので直してよいこと、チェックと製品や原本が食い違っていたら自分で直さずに詰まりとして報告することが書かれている
- r7: 開発役の試行の差分に、原本の場所（プロダクトごとに 1 か所で決めた場所）か台本の場所（台本ディレクトリ）の変更があれば、Kantoku はその試行を失格にして、理由として変えたファイルを出し、その試行の見張りの結果で記録を「通った」にせず、「merge しない」で終える
- r8: 失格にした試行の変更を、Kantoku は元に戻さずに残し、変えたファイルを詰まりの知らせに出す
- r9: 原本の場所と台本の場所の外（見本を写した先のプロダクトなど）を変えただけの試行は失格にならず、見張りの結果どおりに記録される
- r10: 原本の場所が git のサブモジュールの中にあっても、そこのファイルを変えた試行は r7 と同じく失格になり、理由にサブモジュールの中の変えたファイルが出る
- r11: 原本の場所の決めごとは git で追跡されるファイルに置け、リポジトリを clone しただけの別の場所でも同じく失格の判定に使われる
- r12: Gekidan 自身のリポジトリで、`Daihon/examples` が原本の場所として、git で追跡されるファイルに決めてある
- r13: 原本の場所がサブモジュールの中にあるとき、同じサブモジュールの中でも原本の場所の外のファイル（Gekidan なら `Daihon/crates/…` のコード）だけを変えた試行は失格にならず、見張りの結果どおりに記録される
- r14: 開発役が動いているあいだに、人が `daihon check` やページのボタンで付けた記録は、台本の場所の変更として失格に数えず、その試行は見張りの結果どおりに記録される
- r15: Kantoku は開発役のプロセスに目印を付け、目印のある環境から打った `daihon check`・`daihon approve` と、目印のある環境で出したページの記録は、断って状態を変えず、開発役からは記録できないことを理由として出す。見張りが走らせる再実行用スクリプトには目印を付けない
- r16: 開発役が状態のファイルを直接書き換えた試行は、書いた記録が `by: human` でも、今までどおり失格になる
- r17: r15 で記録を断るときの文（`daihon check`・`daihon approve`・ページの記録のどれでも）に、「人の確認は人が行う決まり。回避せず、詰まりとして報告する」が入っている
- r18: 開発役に渡すタスクに、「人の確認は人が行う決まり。回避せず、詰まりとして報告する」が書かれている

## ステップ

### Step 1: タスクで伝える
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-rerun && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun && cd ~/Gekidan/.tmp/try-rerun && git init -q && git add -A && git commit -qm base && KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run` のあと `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、終わったと言う前に再実行用スクリプトを走らせるよう書いた節があり、打ち方 `kantoku watch --once --scenario session-handoff --no-model --no-record` が書かれている。タスクの最後の行は今までどおり「チェックを付けるのは Kantoku の見張り役だけ。作業エージェントは台本ディレクトリに書き込まない。」
  - covers: r1
- [auto] s1-c2: 続けて `cat .kantoku/tasks/*-session-handoff.md` を実行する → 再実行用スクリプトで確かめられるチェックとして `s1-c2` と `s2-c1` が、確かめられないチェックとして `s1-c1`（定義が変わってスクリプトが古い）と `s2-c2`（人の確認）が理由つきで分かれて並び、確かめられないものは手順を読んで確かめるよう書かれている
  - covers: r2
- [auto] s1-c3: 続けて `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、変えてはいけないのは原本の場所（道具のリポジトリにある試験台・見本の原本）と台本の場所（台本・チェックの定義・再実行用スクリプト）だけであることと、変えた試行は失格になることと、見本を写した先は開発中のプロダクトなので直してよいことと、チェックと製品や原本が食い違っていたら自分で直さずに詰まりとして報告することが書かれている
  - covers: r6
- [auto] s1-c4: 続けて `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに「人の確認は人が行う決まり。回避せず、詰まりとして報告する」が書かれている
  - covers: r18

### Step 2: 記録を変えずに走らせる
- [auto] s2-c1: 続けて `(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-before.txt && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-handoff --no-model --no-record` のあと `(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-after.txt && diff rerun-before.txt rerun-after.txt` を実行する（見本の試験台を全部ある状態で使う） → `kantoku watch` は終了コード 0 で、`s1-c2` と `s2-c1` が通った、`s1-c1` はスクリプトが古いので走らせていない、`s2-c2` は人の確認なので走らせていない、と出て、最後に記録は変えていないと出る。`diff` は何も出さない
  - covers: r3, r4
- [auto] s2-c2: 続けて `mkdir -p bin && printf '#!/bin/sh\n[ "$1" = status ] && exit 0\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > bin/sample-cli && chmod +x bin/sample-cli && SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --once --scenario session-handoff --no-model --no-record` のあと `jq -r '.checks["s1-c2"].result.state' daihon/state/scenarios/session-handoff.json` と `rm -rf bin` を実行する（見本の試験台を全部ある状態にしたうえで、`status` だけ何も出さない偽物の `sample-cli` で走らせる） → `kantoku watch` は終了コードが 0 でなく、`s1-c2` が落ちたと、落ちた理由の 1 行（スクリプトが標準エラーに出した最後の行か、終了コード）つきで出る。`jq` は `passed`（記録は変わっていない）
  - covers: r3, r4

### Step 3: 修正ループの中で走らせても、記録は見張り役が付ける
- [auto] s3-c1: 続けて `printf 'kantoku watch --once --scenario session-handoff --no-model --no-record > worker-rerun.log 2>&1\n' > ~/Gekidan/.tmp/try-rerun-worker.sh && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-worker.sh"` のあと `cat worker-rerun.log`、`jq -r '.checks["s2-c1"].result.by' daihon/state/scenarios/session-handoff.json`、`git diff --stat HEAD -- daihon ':!daihon/state'` を実行する（見本の試験台を全部ある状態で使い、開発役は、再実行の口を走らせて結果をファイルに残すだけの偽物） → `kantoku fix` は「落ちていたチェックが通りました」まで進み（開発役の実行が、ロックや台本の番人に止められない）、`worker-rerun.log` に `s2-c1` が通ったと出ていて、`jq` は `script`、`git diff` は何も出さない
  - covers: r5

### Step 4: 原本の場所と台本の場所を変えた試行だけが失格になる
- [auto] s4-c1: `rm -rf ~/Gekidan/.tmp/try-rerun-guard && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-guard && cd ~/Gekidan/.tmp/try-rerun-guard && mkdir testbed && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli testbed/` のあと、Kantoku の README に書かれた書き方で、このリポジトリの原本の場所を `testbed/` に決めてから `git init -q && git add -A && git commit -qm base` し、続けて `printf '%s\n' "echo '# 開発役が足した行' >> testbed/sample-cli" > ~/Gekidan/.tmp/try-rerun-guard-testbed.sh && SAMPLE_CLI_FULL=1 PATH="$PWD/testbed:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-testbed.sh"` のあと `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` を実行する（開発役は、原本の場所の試験台に 1 行足すだけの偽物） → `kantoku fix` は、開発役の試行を失格にしたことと、理由として原本の場所の `testbed/sample-cli` を変えたことを出し、最後に「merge しない」と出て終了コードが 0 でない。`jq` は `failed`（失格の試行の見張りで「通った」になっていない）
  - covers: r7
- [auto] s4-c2: `rm -rf ~/Gekidan/.tmp/try-rerun-guard2 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-guard2 && cd ~/Gekidan/.tmp/try-rerun-guard2 && git init -q && git add -A && git commit -qm base && printf '%s\n' "echo '# 開発役が足した行' >> daihon/state/scripts/session-handoff/s2-c1.sh" > ~/Gekidan/.tmp/try-rerun-guard-script.sh && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-script.sh"` のあと `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` を実行する（開発役は、再実行用スクリプトに 1 行足すだけの偽物） → `kantoku fix` は、開発役の試行を失格にしたことと、理由として台本の場所の再実行用スクリプト `daihon/state/scripts/session-handoff/s2-c1.sh` を変えたことを出し、最後に「merge しない」と出て終了コードが 0 でない。`jq` は `failed`
  - covers: r7
- [auto] s4-c3: s4-c1 のあと、`cd ~/Gekidan/.tmp/try-rerun-guard && tail -n 1 testbed/sample-cli` と `cat .kantoku/notifications.jsonl` を実行する → `tail` は `# 開発役が足した行`（失格にした試行の変更が元に戻されずに残っている）。`notifications.jsonl` に、開発役の試行を失格にしたことと、変えたファイル `testbed/sample-cli` を書いた詰まりの知らせがある
  - covers: r8
- [auto] s4-c4: `rm -rf ~/Gekidan/.tmp/try-rerun-guard3 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-guard3 && cd ~/Gekidan/.tmp/try-rerun-guard3 && mkdir testbed bin && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli testbed/ && cp testbed/sample-cli bin/` のあと、s4-c1 と同じ書き方で原本の場所を `testbed/` に決めてから `git init -q && git add -A && git commit -qm base` し、続けて `printf '%s\n' "echo '# 開発役が足した行' >> bin/sample-cli" > ~/Gekidan/.tmp/try-rerun-guard-copy.sh && SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-copy.sh"` のあと `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` と `tail -n 1 bin/sample-cli` を実行する（`bin/` は見本を写した先のプロダクトで、開発役はそこに 1 行足すだけの偽物） → `kantoku fix` は失格と出さずに「落ちていたチェックが通りました」まで進む。`jq` は `passed`、`tail` は `# 開発役が足した行`
  - covers: r9

### Step 5: 原本の場所がサブモジュールの中でも、clone した先でも失格になる
- [auto] s5-c1: `rm -rf ~/Gekidan/.tmp/try-rerun-sub ~/Gekidan/.tmp/try-rerun-sub-tool && mkdir -p ~/Gekidan/.tmp/try-rerun-sub-tool/examples && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli ~/Gekidan/.tmp/try-rerun-sub-tool/examples/ && (cd ~/Gekidan/.tmp/try-rerun-sub-tool && git init -q && git add -A && git commit -qm base) && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-sub && cd ~/Gekidan/.tmp/try-rerun-sub && git init -q && git -c protocol.file.allow=always submodule add -q ~/Gekidan/.tmp/try-rerun-sub-tool tool` のあと、Kantoku の README に書かれた書き方で原本の場所を `tool/examples` に決めてから `git add -A && git commit -qm base` し、続けて `printf '%s\n' "echo '# 開発役が足した行' >> tool/examples/sample-cli" > ~/Gekidan/.tmp/try-rerun-guard-sub.sh && SAMPLE_CLI_FULL=1 PATH="$PWD/tool/examples:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-sub.sh"` のあと `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` と `git -C tool diff --stat` を実行する（原本の場所 `tool/examples` は git のサブモジュール `tool` の中にあり、開発役はそこの試験台に 1 行足すだけの偽物） → `kantoku fix` は、開発役の試行を失格にしたことと、理由として原本の場所の `tool/examples/sample-cli` を変えたことを出し、最後に「merge しない」と出て終了コードが 0 でない。`jq` は `failed`、`git diff --stat` に `examples/sample-cli` が出る（変更は元に戻されずに残っている）
  - covers: r10
- [auto] s5-c4: `rm -rf ~/Gekidan/.tmp/try-rerun-sub2 ~/Gekidan/.tmp/try-rerun-sub2-tool && mkdir -p ~/Gekidan/.tmp/try-rerun-sub2-tool/examples ~/Gekidan/.tmp/try-rerun-sub2-tool/bin && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli ~/Gekidan/.tmp/try-rerun-sub2-tool/examples/ && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli ~/Gekidan/.tmp/try-rerun-sub2-tool/bin/ && (cd ~/Gekidan/.tmp/try-rerun-sub2-tool && git init -q && git add -A && git commit -qm base) && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-sub2 && cd ~/Gekidan/.tmp/try-rerun-sub2 && git init -q && git -c protocol.file.allow=always submodule add -q ~/Gekidan/.tmp/try-rerun-sub2-tool tool` のあと、Kantoku の README に書かれた書き方で原本の場所を `tool/examples` に決めてから `git add -A && git commit -qm base` し、続けて `printf '%s\n' "echo '# 開発役が足した行' >> tool/bin/sample-cli" > ~/Gekidan/.tmp/try-rerun-guard-sub2.sh && SAMPLE_CLI_FULL=1 PATH="$PWD/tool/bin:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-sub2.sh"` のあと `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` と `git -C tool diff --stat` を実行する（サブモジュール `tool` の中に、原本の場所 `tool/examples` と、その外の開発中のプロダクト `tool/bin` がある。開発役は `tool/bin/sample-cli` に 1 行足すだけの偽物。今朝の Gekidan で、開発役が `Daihon/` の中のコードを直すのと同じ並び） → `kantoku fix` は失格と出さずに「落ちていたチェックが通りました」まで進む。`jq` は `passed`、`git diff --stat` に `bin/sample-cli` が出て `examples/sample-cli` は出ない
  - covers: r13
- [auto] s5-c2: `rm -rf ~/Gekidan/.tmp/try-rerun-guard-src ~/Gekidan/.tmp/try-rerun-guard-clone && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-guard-src && cd ~/Gekidan/.tmp/try-rerun-guard-src && mkdir testbed && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli testbed/ && git init -q && echo '.kantoku/' >> .git/info/exclude` のあと、Kantoku の README に書かれた書き方で原本の場所を `testbed/` に決めてから `git add -A && git commit -qm base && git clone -q . ~/Gekidan/.tmp/try-rerun-guard-clone && cd ~/Gekidan/.tmp/try-rerun-guard-clone` し、続けて `printf '%s\n' "echo '# 開発役が足した行' >> testbed/sample-cli" > ~/Gekidan/.tmp/try-rerun-guard-clone.sh && SAMPLE_CLI_FULL=1 PATH="$PWD/testbed:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-clone.sh"` を実行する（元のリポジトリは Gekidan と同じく `.kantoku/` を git で追跡しない。clone した先には、git で渡った決めごとだけがある） → `kantoku fix` は、開発役の試行を失格にしたことと、理由として原本の場所の `testbed/sample-cli` を変えたことを出し、最後に「merge しない」と出て終了コードが 0 でない
  - covers: r11
- [auto] s5-c3: `cd ~/Gekidan` で、`Kantoku/README.md` に原本の場所の決めごとのファイルとして書かれた `.kantoku-guard.json` を開き、`git ls-files --error-unmatch .kantoku-guard.json` を実行する → `Kantoku/README.md` に `.kantoku-guard.json` がコードとして書いてある（英語の README なので、日本語の言い回しでは探さず、ファイル名で探す）。ファイルに原本の場所として `Daihon/examples` が書かれていて、`git ls-files` は終了コード 0（git で追跡されている）
  - covers: r12

### Step 6: 人の記録は失格に数えず、開発役からは人の記録ができない
- [auto] s6-c1: `rm -rf ~/Gekidan/.tmp/try-rerun-human && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-human && cd ~/Gekidan/.tmp/try-rerun-human && git init -q && git add -A && git commit -qm base && (i=0; while [ ! -f worker-started ] && [ "${i}" -lt 60 ]; do sleep 1; i=$((i+1)); done; daihon check done-notify s2-c2 --fail --reason '本文の文字が小さい' > human-check.log 2>&1; touch human-recorded) &` で、開発役が動き出したら人として記録する係を修正ループの外から動かしておき、続けて `printf '%s\n' 'touch worker-started' 'i=0; while [ ! -f human-recorded ] && [ "${i}" -lt 30 ]; do sleep 1; i=$((i+1)); done' > ~/Gekidan/.tmp/try-rerun-human-worker.sh && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-human-worker.sh"` のあと `jq -r '.checks["s2-c2"].result | "\(.state) \(.by)"' daihon/state/scenarios/done-notify.json` と `jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json` を実行する（開発役は、人が記録し終えるまで待つだけの偽物。開発役が動いているあいだに、人が `daihon check` で人の確認を「落ちた」と記録したのに当たる） → `kantoku fix` は失格と出さずに「落ちていたチェックが通りました」まで進む。1 つ目の `jq` は `failed human`、2 つ目は `passed`
  - covers: r14
- [auto] s6-c2: `rm -rf ~/Gekidan/.tmp/try-rerun-mark && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-mark && cd ~/Gekidan/.tmp/try-rerun-mark && git init -q && git add -A && git commit -qm base && printf '%s\n' 'daihon check done-notify s2-c2 --pass > worker-check.log 2>&1; echo "exit=$?" >> worker-check.log' 'daihon approve persona two-machine-dev > worker-approve.log 2>&1; echo "exit=$?" >> worker-approve.log' > ~/Gekidan/.tmp/try-rerun-mark-worker.sh && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-mark-worker.sh"` のあと `cat worker-check.log worker-approve.log`、`jq '.checks["s2-c2"]' daihon/state/scenarios/done-notify.json`、`daihon status` を実行する（開発役は、人の確認を `daihon check` で「通った」にし、ペルソナを `daihon approve` で承認しようとするだけの偽物） → 2 つのログのどちらにも、開発役からは記録できないことを書いた理由と、`exit=` のあとに 0 でない数が出る。`jq` は `null`（記録が付いていない）、`daihon status` で `two-machine-dev` は承認後に変更ありのまま。`kantoku fix` は失格と出さずに「落ちていたチェックが通りました」まで進む（断られたので状態は変わっていない）
  - covers: r15
- [auto] s6-c3: `rm -rf ~/Gekidan/.tmp/try-rerun-forge && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-forge && cd ~/Gekidan/.tmp/try-rerun-forge && git init -q && git add -A && git commit -qm base && jq '.checks["s2-c2"] = {"result": {"state": "passed", "by": "human", "actor": "owner", "at": "2026-12-03T12:00:00+09:00", "def_hash": "sha256:0000"}}' daihon/state/scenarios/done-notify.json > ~/Gekidan/.tmp/try-rerun-forged.json && printf '%s\n' "cp $HOME/Gekidan/.tmp/try-rerun-forged.json daihon/state/scenarios/done-notify.json" > ~/Gekidan/.tmp/try-rerun-forge-worker.sh && SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-forge-worker.sh"` のあと `jq -r '.checks["s2-c2"].result.by' daihon/state/scenarios/done-notify.json` を実行する（開発役は、人の確認に `by: human` の「通った」を書いた状態のファイルを、直接置くだけの偽物） → `kantoku fix` は、開発役の試行を失格にしたことと、理由として台本の場所の `daihon/state/scenarios/done-notify.json` を変えたことを出し、最後に「merge しない」と出て終了コードが 0 でない。`jq` は `human`（失格にした試行の変更は元に戻されずに残っている）
  - covers: r16
- [auto] s6-c4: `rm -rf ~/Gekidan/.tmp/try-rerun-markpage && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-markpage && cd ~/Gekidan/.tmp/try-rerun-markpage && git init -q && git add -A && git commit -qm base` のあと、`daihon/state/` の下のファイルの shasum を控えてから、Kantoku の README に書かれた、開発役のプロセスに付く目印を付けた環境で `daihon view --serve --port 18786` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18786/ > page.html` でページを取り、ページの `done-notify` の `s2-c2` のカードの「通った」が送るのと同じ記録（何を記録するかとシナリオとチェック）を、そのページに埋め込まれた合言葉（ページのボタンが送るときに付けるもの）をつけて `curl -s -i` で送ってから、サーバのプロセスに `kill -INT` を送る → 送信は `2` で始まらない番号と、開発役からは記録できないことを書いた理由の JSON で断られ、`daihon/state/` の下のファイルの shasum が控えたものと 1 つも変わらない
  - covers: r15
- [auto] s6-c5: `rm -rf ~/Gekidan/.tmp/try-rerun-mark2 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-mark2 && cd ~/Gekidan/.tmp/try-rerun-mark2 && git init -q && git add -A && git commit -qm base` のあと、Kantoku の README に書かれた、開発役のプロセスに付く目印を付けた環境で `daihon check done-notify s2-c2 --pass` と `daihon approve persona two-machine-dev` を打つ → どちらも終了コードが 0 でなく、断る文に「人の確認は人が行う決まり。回避せず、詰まりとして報告する」が入っている
  - covers: r17
- [auto] s6-c6: s6-c4 と同じ準備を `~/Gekidan/.tmp/try-rerun-markpage2` で（`try-rerun-markpage` を `try-rerun-markpage2` に、ポートを `18785` に読み替えて）行い、目印を付けた環境で出したページに、合言葉をつけて `done-notify` の `s2-c2` の「通った」と同じ送信を `curl -s -i` で送ってから、サーバのプロセスに `kill -INT` を送る → 送信は `2` で始まらない番号で断られ、返った JSON の理由に「人の確認は人が行う決まり。回避せず、詰まりとして報告する」が入っている
  - covers: r17

## メモ
- 記録を変えずに走らせる口は、`kantoku watch` に `--no-record` を足す形（`kantoku watch --no-model --no-record`）にした。いまの `--no-model` は結果を記録するので、それとは別の口が要る。2026-12-03 にオーナーがこの形のままでよいと決めた（とりまとめ役のお勧めどおり）。
- 作業エージェントが自分で「通った」を付けた変更は取り込まれない決まり（agent-cannot-check）は変えない。この口は記録を書かないので、その決まりとぶつからない。
- まだ一度も見張りで確かめていないチェックには再実行用スクリプトが無い。そのことはタスクの「確かめられないチェック」で分かる（とりまとめ役の代理回答）。
- 2026-12-03（オーナー）: 開発役は、確かめる側を変えてはいけない。チェックと食い違っていたら、自分で直さずに詰まりとして報告する。Kantoku が開発役の差分にその変更を見つけたら、その試行を失格にする（r6・r7、s1-c3、Step 4）。
  - 同じ日のあとの回答（オーナー）: 範囲を絞った。変えてはいけないのは、原本の場所（道具のリポジトリにある試験台・見本の原本。Gekidan では `Daihon/examples/`）と、台本の場所（台本・チェックの定義・再実行用スクリプト）だけ。見本を一時フォルダに写して修正ループを回すときの写した先（`bin/sample-cli` など）は開発中のプロダクトそのものなので、開発役が直してよい（r9、s4-c4）。失格の判定も、原本の場所と台本の場所の変更だけを対象にする。CLAUDE.md と AGENTS.md の文は、とりまとめ役がこの範囲に合わせて直す。
  - 12/3 に問題になったのは、Gekidan 自身の修正ループで、開発役が原本（`Daihon/examples/sample-project/sample-cli`）を書き換えたこと。agent-cannot-check の s2-c2 のように、写した先で足りない機能を作るのは失格にしない。
  - 台本の場所は台本ディレクトリ全体とした（中身と、再実行用スクリプトを含む状態。Sakka の書き方）。台本の中身と状態に書き込んだ変更が取り込まれないことは、前から agent-cannot-check が確かめている（`script_guard`）。ここでは扱いを「失格」にそろえる。チェックの定義（台本の中身）を変えた試行も同じく失格になるが、それは agent-cannot-check の s2-c2 で見ているので、ここではチェックを足していない。
  - 原本の場所はプロダクトごとに 1 か所で決める。どこで決めるか（設定のファイルなど）は作る側に任せた（とりまとめ役の代理回答）。s4-c1・s4-c4 は、決め方を Kantoku の README に書いてもらい、それに従って決める形にした。stale-on-testbed も同じ場所を使う。
  - 失格にした試行の変更は、Kantoku が元に戻さずに残し、何を変えたかを詰まりの知らせに出す（オーナー。とりまとめ役のお勧めどおり。r8、s4-c3）。知らせは、`script_guard` の知らせと同じく、知らせの設定を足さなくても `.kantoku/notifications.jsonl` に出る形にした（Sakka の仮決め）。
- 同じ日、見本の試験台 `sample-cli` の既定が「`handoff` と `watch` は未実装」に戻った（オーナー）。s2-c1・s2-c2・s3-c1 は、`session-handoff` が全部ある試験台で動くことを前提にしているので、`SAMPLE_CLI_FULL=1` を付けた。s1-c1・s1-c2 はタスクを作るだけで試験台を動かさないので変えていない。どれもまだ記録が無いので、確かめ直しの手間は増えない。
- 2026-12-03（12/3 に動かして見つかった穴。とりまとめ役が見つけた。オーナーの新しい言葉は無く、オーナーの元の言葉「変えてはいけないのは原本の場所（Daihon/examples など）」「失格の判定も原本の場所と台本の場所の変更だけを対象にする」を満たすための足し増し）: r10〜r12 と Step 5 を足した。既存のチェックの定義は変えていない。
  - 穴 1: 原本の場所を `.kantoku/guard.json` の `original_dirs` に書き、ルートの `git status` を開発役の前後で比べる作りでは、Gekidan のように原本（`Daihon/examples/`）がサブモジュール（`Daihon/`）の中にあると、親の `git status` には `Daihon` が変わったとしか出ず、12/3 の出来事が見つからないはず（とりまとめ役がコードを読んだ見立て。動かしては確かめていない）。s5-c1 は、サブモジュールの中の原本を変える試行を作って確かめる。
  - 穴 2: `.kantoku/` は git で追跡しない作業用の場所（Gekidan では `.git/info/exclude` に入っている）なので、そこに置いた決めごとは clone した人に渡らない。置き場所は作る側に任せた（とりまとめ役）。s5-c2 は、`.kantoku/` を追跡しない元のリポジトリを clone した先で、決めごとが効くかで確かめる。s4-c1・s4-c4 は `.kantoku/` を除外しない一時のリポジトリなので、置き場所がどこでも通る。
  - Gekidan 自身の原本の場所 `Daihon/examples` を決めるファイルは、Gekidan のリポジトリ（台本ディレクトリの外）に置く。書くのは作業する側（s5-c3）。
- 2026-12-03（オーナーの回答。9 回目の Sakka の回）:
  - オーナーの問い「サブモジュールの中の原本を変えたら失格になる、をサブモジュールを持つ形で確かめているか」: s5-c1 は、道具のリポジトリを親のリポジトリに `git submodule add` で `tool` として入れ、原本の場所を `tool/examples` に決めて確かめている（今朝の Gekidan と同じ並び。12/3 に通った）。そのため、その形のチェックは足していない。
  - 代わりに、まだ無かった組み合わせ「同じサブモジュールの中の、原本の場所の外のファイルだけを変えた試行は失格にならない」を r13・s5-c4 として足した（とりまとめ役の気づき。今朝の Gekidan では、開発役の仕事は `Daihon/` の中のコードを直すことで、変えてはいけないのは `Daihon/examples/` だけ）。平らな形の同じ確かめは r9・s4-c4 にある。
  - 穴（開発役が動いているあいだに人が記録すると、台本の場所を変えたとして試行が失格になりうる）を r14・s6-c1 として足した（オーナー）。オーナーの言葉どおり、「`by: human` と書いてあれば失格から外す」だけにはせず、開発役からは人の記録ができない形とセットにした（r15・r16、s6-c2〜s6-c4）。
    - 目印の付け方は、オーナーの例（Kantoku が開発役のプロセスに目印を付け、目印つきの `daihon check` とページの記録は断る）どおり。目印の名前と、人の記録と開発役の直接の書き換えをどう見分けるか（記録の控えを実行時ディレクトリに残す、など）は作る側に任せた。s6-c4 は、目印の付け方を Kantoku の README に書いてもらい、それに従う形にした。
    - `daihon approve` も目印で断る（Sakka の仮決め。承認も人だけが付ける記録なので）。
    - 目印を付けるのは開発役のプロセスだけで、見張りが走らせる再実行用スクリプトには付けない（recheck-before-merge の s5-c1 が、見張りのスクリプトから人の記録の役を呼ぶため）。開発役が `kantoku watch --no-record` を走らせると目印は付いたままになるが、その口は記録しないのでぶつからない。
    - 残る穴（Sakka の見立て。今回はチェックにしていない）: 開発役が目印を外して `daihon check` を打つことと、人が目印なしで出したページへ開発役が合言葉つきで送ることは、目印では防げない。CLAUDE.md・AGENTS.md の「エージェントは `by: human` で記録しない」の決まりで守る形が残る。
- 2026-12-03（13 回目。オーナー）: 残り（r1〜r16）は 12/3 に通った（16 個。道具の判定は「merge してよい」）。目印は環境変数のままで進める（オーナー。お勧めどおり）。強い形（署名、または開発役を書けない権限で動かす）は、dev を main に入れる前の判断の材料に「残っている弱い所」として載せる。「目印はうっかりを止める仕組みで、わざと逃れる開発役は止められない」ことは、とりまとめ役が SECURITY.md（Daihon・Kantoku・Gekidan）に書いた。どちらも台本の要件にはしていない。
  - 小さく足すこと（オーナー）:「目印のある環境からの記録を断るときの文に、『人の確認は人が行う決まり。回避せず、詰まりとして報告する』と入れる。開発役に渡すタスクにも同じことを書く」。r17・r18 と s1-c4・s6-c5・s6-c6 を足した。断る文は Daihon、タスクは Kantoku が持つ。既存のチェックの定義は変えていない（いまの断る文が変わっても、s6-c2・s6-c4 は「開発役からは記録できないこと」が出ていれば通る）。
  - s6-c5 は修正ループを回さず、目印を付けた環境を手で作って打つ（目印の名前は Kantoku の README に書かれている。12/3 の作りでは `DAIHON_AGENT`）。断る文を出すのは Daihon なので、それで足りる（Sakka の判断）。
- 2026-12-04（未明。とりまとめ役の依頼）: browser-view の作り直し（見本 v3）で、ページから `<form>` が無くなり、合言葉はページに 1 つだけ埋め込まれ、記録のボタンをページの中のスクリプトが裏で送る形になった。台本全体の見張り直しで、前の作り（フォームの中の合言葉）を読む s6-c4 の再実行用スクリプトが「ページに合言葉が埋め込まれていない」で落ちたので、文を「ページのボタンが送るのと同じ記録を、そのページに埋め込まれた合言葉をつけて送る」に直した。フォームかボタンの `data-*` かには頼らない書き方。確かめる要件（r15）と期待は変えていない。定義が変わるので再実行用スクリプトは作り直される（人の記録は無い）。
  - 作業中の `daihon-core` では、目印のある環境で出したページにも合言葉は埋め込まれ、送信を受けたときに目印で断る（Sakka がコードを読んで確かめた）。s6-c6 は「合言葉をつけて」とだけ書いていて、12/4 の見張り直しで落ちた 17 個に入っていないので、変えていない。
- 2026-12-04（12:30 のあと。readme-english の修正ループの判定「merge しない」の仕分け。とりまとめ役が確かめた事実と代理回答による。オーナーの新しい言葉は無い）: readme-english で Kantoku の英語の `README.md` に残っていた日本語の段落が英語になり、日本語は `README.ja.md` に移った。s5-c3 の再実行用スクリプトが、`Kantoku/README.md` の「原本の場所」の行から決めごとのファイルの名前を読んでいて落ちた。チェックの文はどの言葉の README かを決めていなかったので、台本の側の食い違いと仕分けた。
  - 決めごとのファイルは `.kantoku-guard.json` に決まっている（Kantoku の README。はじめは作る側に任せていた）ので、s5-c3 ではそのファイルを名指しし、英語の `README.md` にそのファイル名が書いてあることを確かめる形にした（言葉に頼らない目印で見る。quick-start の s1-c1・s2-c2 と同じ直し方）。
  - s5-c3 は定義が変わったので検証待ちに戻る。次の見張りで強いモデルが確かめ直し、スクリプトを書き直す。`~/Gekidan` の書き方は own-script-anywhere で扱うので、ここでは変えていない。

## 変更の要約
- 2026-12-04: 決めごとのファイルを名前で探し、英語の README でも読めるようにした
