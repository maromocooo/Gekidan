---
id: recheck-before-merge
---

## 概要
修正ループは担当のシナリオだけを見張り直すので、開発役の直しがほかのシナリオを壊しても気づかない。2026-12-02 には 2 回、担当のシナリオは通ったのに別のシナリオのチェックが落ちていて、どちらも、とりまとめ役が手で台本全体を見張り直して見つけた。
修正ループの最後に、台本全体をモデルを使わずに見張り直し、merge してよいか、だめならどのチェックのせいかを言い切る。merge そのものは今までどおり、人かとりまとめ役が差分を読んでから行う。

## 要件
- r1: 担当のシナリオが通ったあと、修正ループが続けて台本全体をモデルなしで見張り直し、その結果を見張り役の記録として残す（人が別に見張りを打たなくてよい）
- r2: 修正ループの最後に「merge してよい」か「merge しない」のどちらかが必ず出て、修正ループの前は落ちていなかったのに落ちるようになったチェックが 1 つでもあれば「merge しない」になる
- r3: 落ちたチェックは「修正ループのあいだに落ちるようになったもの」と「前から落ちていたもの」に分けて、落ちた理由の 1 行つきで出る。前から落ちていたものだけなら merge を止めない
- r4: モデルが要るチェック（再実行用スクリプトがない・古い）は落ちたに数えず、件数と id を別に出す
- r5: 担当のシナリオが通らずに終わったときは、台本全体を見張り直さずに、理由つきで「merge しない」と出す
- r6: 判定は終了コードと `--json` の出力でも分かり、merge してよいときだけ終了コード 0 になる

## ステップ

### Step 1: ほかを壊さない直しなら merge してよい
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-recheck && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck && cd ~/Gekidan/.tmp/try-recheck && git init -q && git add -A && git commit -qm base && daihon check done-notify s2-c2 --fail --reason '本文の文字が小さい'` のあと `PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker 'cmd:touch fixed.txt'` を実行する → 「落ちていたチェックが通りました」のあとに台本全体を見張り直したことが出て、最後に「merge してよい」と出て終了コード 0。「前から落ちていたチェック」に `done-notify/s2-c2` が理由「本文の文字が小さい」つきで出て、「修正ループのあいだに落ちるようになったチェック」は無しと出て、モデルが要るチェックは件数つきで別に出て `session-handoff/s1-c1` を含む
  - covers: r1, r2, r3, r4
- [auto] s1-c2: 続けて `jq '.checks["s1-c2"].result | {state, by, at}' daihon/state/scenarios/session-start.json` を実行する → `state` が `passed`、`by` が `script` で、`at` が今日の日付（担当でない `session-start` も修正ループの中で見張り直されて記録が付いた）
  - covers: r1

### Step 2: ほかを壊した直しなら merge しない
- [auto] s2-c1: `mkdir -p ~/Gekidan/.tmp/try-recheck-tools && printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list && chmod +x ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list && printf 'mkdir -p bin\ncp "$HOME/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list" bin/sample-cli\n' > ~/Gekidan/.tmp/try-recheck-tools/break-list.sh && rm -rf ~/Gekidan/.tmp/try-recheck2 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck2 && cd ~/Gekidan/.tmp/try-recheck2 && git init -q && git add -A && git commit -qm base` のあと `PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-recheck-tools/break-list.sh"` のあと `jq -r '.checks["s1-c2"].result | "\(.state) \(.by)"' daihon/state/scenarios/session-start.json` を実行する（開発役は、`list` だけ何も出さない偽物の `sample-cli` を置く） → `kantoku fix` は「落ちていたチェックが通りました」のあと、最後に「merge しない」と出て終了コードが 0 でない。「修正ループのあいだに落ちるようになったチェック」に `session-start/s1-c2` が落ちた理由の 1 行つきで出る。`jq` は `failed script`
  - covers: r1, r2, r3, r6
- [auto] s2-c2: `rm -rf ~/Gekidan/.tmp/try-recheck4 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck4 && cd ~/Gekidan/.tmp/try-recheck4 && git init -q && git add -A && git commit -qm base && PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-recheck-tools/break-list.sh" --json > fix.json` のあと `jq '{merge, newly_failed, already_failed, needs_model}' fix.json` を実行する（s2-c1 で作った偽物をそのまま使う） → `kantoku fix` の終了コードが 0 でなく、`jq` の出力は `merge` が `"blocked"`、`newly_failed` が `session-start/s1-c2` だけ、`already_failed` が空、`needs_model` に `session-handoff/s1-c1` がある
  - covers: r6

### Step 3: 担当のシナリオが通らなければ全体は見張り直さない
- [auto] s3-c1: `printf '#!/bin/sh\n[ "$1" = resume ] && exit 1\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-resume && chmod +x ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-resume && printf 'mkdir -p bin\ncp "$HOME/Gekidan/.tmp/try-recheck-tools/sample-cli-no-resume" bin/sample-cli\n' > ~/Gekidan/.tmp/try-recheck-tools/break-resume.sh && rm -rf ~/Gekidan/.tmp/try-recheck3 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck3 && cd ~/Gekidan/.tmp/try-recheck3 && git init -q && git add -A && git commit -qm base` のあと `PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-recheck-tools/break-resume.sh"` と `git status --porcelain -- daihon/state/scenarios/session-start.json` を実行する → `kantoku fix` は最後に「merge しない」と、理由として担当の `session-handoff` が通っていないことを出し、終了コードが 0 でない。台本全体の見張り直しは走らず、`git status` は何も出さない（`session-start` の記録が変わっていない）
  - covers: r5

## メモ
- 前から落ちていたチェックだけなら merge を止めない、としたのは、とりまとめ役の代理回答による仮決め。オーナーの「落ちたら merge しない」を字どおりに読むと前からの落ちも止める側になるので、オーナーに確かめる。
- 「前から」は、修正ループを始めた時点の状態で落ちていたかで決める。
- 台本全体のモデルなしの見張り直しは、Gekidan の台本（auto 約 170 個）で 3 分ほど（2026-12-02 の実測）。数値の目標ではないので、リスクフラグは立てない。
- `--json` のキーの名前（`merge`・`newly_failed`・`already_failed`・`needs_model`）は Sakka の仮決め。
