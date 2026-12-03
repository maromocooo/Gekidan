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

## ステップ

### Step 1: タスクで伝える
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-rerun && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun && cd ~/Gekidan/.tmp/try-rerun && git init -q && git add -A && git commit -qm base && KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run` のあと `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、終わったと言う前に再実行用スクリプトを走らせるよう書いた節があり、打ち方 `kantoku watch --once --scenario session-handoff --no-model --no-record` が書かれている。タスクの最後の行は今までどおり「チェックを付けるのは Kantoku の見張り役だけ。作業エージェントは台本ディレクトリに書き込まない。」
  - covers: r1
- [auto] s1-c2: 続けて `cat .kantoku/tasks/*-session-handoff.md` を実行する → 再実行用スクリプトで確かめられるチェックとして `s1-c2` と `s2-c1` が、確かめられないチェックとして `s1-c1`（定義が変わってスクリプトが古い）と `s2-c2`（人の確認）が理由つきで分かれて並び、確かめられないものは手順を読んで確かめるよう書かれている
  - covers: r2
- [auto] s1-c3: 続けて `cat .kantoku/tasks/*-session-handoff.md` を実行する → タスクに、変えてはいけないのは原本の場所（道具のリポジトリにある試験台・見本の原本）と台本の場所（台本・チェックの定義・再実行用スクリプト）だけであることと、変えた試行は失格になることと、見本を写した先は開発中のプロダクトなので直してよいことと、チェックと製品や原本が食い違っていたら自分で直さずに詰まりとして報告することが書かれている
  - covers: r6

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
- [auto] s5-c2: `rm -rf ~/Gekidan/.tmp/try-rerun-guard-src ~/Gekidan/.tmp/try-rerun-guard-clone && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-rerun-guard-src && cd ~/Gekidan/.tmp/try-rerun-guard-src && mkdir testbed && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli testbed/ && git init -q && echo '.kantoku/' >> .git/info/exclude` のあと、Kantoku の README に書かれた書き方で原本の場所を `testbed/` に決めてから `git add -A && git commit -qm base && git clone -q . ~/Gekidan/.tmp/try-rerun-guard-clone && cd ~/Gekidan/.tmp/try-rerun-guard-clone` し、続けて `printf '%s\n' "echo '# 開発役が足した行' >> testbed/sample-cli" > ~/Gekidan/.tmp/try-rerun-guard-clone.sh && SAMPLE_CLI_FULL=1 PATH="$PWD/testbed:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-rerun-guard-clone.sh"` を実行する（元のリポジトリは Gekidan と同じく `.kantoku/` を git で追跡しない。clone した先には、git で渡った決めごとだけがある） → `kantoku fix` は、開発役の試行を失格にしたことと、理由として原本の場所の `testbed/sample-cli` を変えたことを出し、最後に「merge しない」と出て終了コードが 0 でない
  - covers: r11
- [auto] s5-c3: `cd ~/Gekidan` で、Kantoku の README に書かれた原本の場所の決めごとのファイルを開き、`git ls-files --error-unmatch <そのファイル>` を実行する → ファイルに原本の場所として `Daihon/examples` が書かれていて、`git ls-files` は終了コード 0（git で追跡されている）
  - covers: r12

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
