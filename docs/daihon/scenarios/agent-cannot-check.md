---
id: agent-cannot-check
---

## 概要
作業エージェントの「できました」をそのまま信じない。チェックの印を付けるのは見張り役だけで、作業エージェントは台本（中身も状態も）に書き込まない決まりを、渡す文脈と常時のルールで伝える。
決まりを破って台本を書き換えた作業は取り込まず、作業エージェントの名で付いた印は台本として受け付けない。

## 要件
- r1: 作業エージェントに渡す文脈と常時のルールに、台本に書き込まないこと、印は見張り役が付けることが書かれている
- r2: 作業エージェントの名で付けた記録は、形式チェックで受け付けられない
- r3: 修正ループで作業エージェントに任せた変更が、台本の中身を書き換えないまま、見張り役の根拠で記録される

## ステップ

### Step 1: 決まりを伝える
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-agentcheck && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-agentcheck && cd ~/Gekidan/.tmp/try-agentcheck && git init -q && git add -A && git commit -qm base && daihon init-integration claude` のあと `cat CLAUDE.md` を実行する → `daihon init-integration` は終了コード 0 で、`CLAUDE.md` に「台本には書き込まない」と、チェックの印や状態は Kantoku が付けるという決まりが入っている
  - covers: r1
- [auto] s1-c2: 続けて `daihon context --scenario session-handoff --for worker` を実行し、`KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run` のあと `cat .kantoku/tasks/*-session-handoff.md` を実行する → どちらの出力の最後にも「チェックを付けるのは Kantoku の見張り役だけ。作業エージェントは台本ディレクトリに書き込まない。」と出る
  - covers: r1

### Step 2: 自分で付けた印は取り込まれない
- [auto] s2-c1: 続けて `git checkout -q -- daihon && perl -0pi -e 's/"by": "script"/"by": "worker"/' daihon/state/scenarios/session-start.json && daihon validate` を実行する → 終了コード 1 で、`daihon/state/scenarios/session-start.json` に `V2-STATE-JSON` のエラーが出る（`worker` という書き手を受け付けない）
  - covers: r2
- [auto] s2-c2: 続けて `git checkout -q -- daihon && KANTOKU_WORKER=claude KANTOKU_STRONG_MODEL=claude PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --max-retries 1` のあと `git diff --stat HEAD -- daihon ':!daihon/state'` と `daihon status --json` を実行する → `git diff` は何も出さず、`session-handoff` のチェックの記録の `by` は `script`・`judge`・`model` のどれかで、作業エージェントが付けた記録はない（作業エージェントが台本を書き換えていたら、その回は失敗として `.kantoku/notifications.jsonl` に `script_guard` の知らせが出て止まっている）
  - covers: r3

## メモ
- 2026-12-03（オーナー）: s2-c2 には、見本の試験台を全部ある状態にする設定（`SAMPLE_CLI_FULL=1`）を付けない。s2-c2 は、開発役が見本のプロダクトに足りない機能を作ることを確かめるチェックなので、全部ある状態にすると作るものがなくなり、何も確かめなくなるため。開発役が機能を作る先は、見本を写した先のプロダクトで、原本ではない（rerun-before-done で、写した先を直すのは失格にしないと決めた）。
