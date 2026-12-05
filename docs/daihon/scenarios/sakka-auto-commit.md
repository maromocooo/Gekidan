---
id: sakka-auto-commit
---

## 概要
「前回から足した・変えたもの」は git の版と比べて出すので、台本が commit されていないと出せない。オーナーは Seguito の台本（親のリポジトリの無視されたフォルダに置いたもの）でこれに当たり、変わったものを手で並べることになった。
そこで Sakka は、書き終えて形式チェックが通るたびに、台本の中身の変更だけを自動で commit する。台本のフォルダが git の管理下になければ、そのフォルダで git を始める。状態（Kantoku と人が書く所）と台本の外のファイルは commit に入れない。名義は git の設定のままで、push はしない。
commit が残るので、対話のあとからでも、直前の対話で足した・変えたものを見直せる。その回だけ commit したくないときは止められる。

## 要件
- r1: 台本のあるフォルダ（`.daihon.toml` のあるフォルダ）が git の管理下にない、または親のリポジトリで無視されているときは、そのフォルダで `git init` してから commit する
- r2: `sakka write`・`sakka consult`・`sakka add` の締めで、エージェントが終わり、形式チェックのエラーが 0 件のときに commit する
- r3: 形式チェックにエラーがあるときは commit せず、commit しなかったことを締めに出す
- r4: commit に入るのは台本ディレクトリの中身（仕様・ペルソナ・一覧・詳細・先行調査・仕分け）だけで、`state/` と台本ディレクトリの外のファイルは、変わっていても `git add` 済みでも入らない（例外は r10 の `.daihon.toml` と、write-no-leftovers の `.gitignore` だけ）
- r5: 名義は git の設定のまま。名前かメールが設定されていないときは、r1 の `git init` だけを先にして commit はせず、設定のしかたを出す。push はしない
- r6: commit のメッセージは 1 行目が `sakka:` で始まり、足した・変えたシナリオの id が入る。台本の中身が変わっていなければ commit しない（空の commit を作らない）
- r7: commit したら、締めに commit の短い番号と、今回足した・変えたもの（対話の前と比べた 1 行ずつ）が出る
- r8: `sakka summary` を `--since` なしで打つと、いちばん新しい `sakka:` の commit の 1 つ前の版と比べる。`sakka:` の commit が 1 つもなければ HEAD と比べる
- r9: `--no-commit` を付けた回は commit しない
- r10: `.daihon.toml` は、Sakka がその回にそのフォルダで新しく作ったときだけ commit に入る。対話の前からあったときは、変わっていても入れない（触らない）

## ステップ

### Step 1: git でないフォルダで書いて commit される
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-autocommit ~/Gekidan/.tmp/try-autocommit-new.md && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-autocommit && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > ~/Gekidan/.tmp/try-autocommit.gitconfig && cd ~/Gekidan/.tmp/try-autocommit && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > ~/Gekidan/.tmp/try-autocommit-new.md` のあと `GIT_CONFIG_GLOBAL=~/Gekidan/.tmp/try-autocommit.gitconfig SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" sakka write --root .` を実行する（親の Gekidan で無視されたフォルダで、一覧に 1 行足すだけの偽の Sakka）→ 終了コード 0 で、`~/Gekidan/.tmp/try-autocommit/.git` ができ（`git rev-parse --show-toplevel` がそのフォルダを指す）、締めに `形式チェック（v2）: エラー 0 件、警告 2 件` と `+ session-rename [P3] @solo-dev: セッションの名前を後から変える` と、`git rev-parse --short HEAD` と同じ短い番号が出る
  - covers: r1, r2, r7
- [auto] s1-c2: 続けて `git log -1 --format='%s / %an <%ae>'`、`git ls-tree -r --name-only HEAD`、`git -C ~/Gekidan log --all --format=%h -- .tmp/try-autocommit` を実行する → 1 つ目は `sakka:` で始まって `session-rename` を含み、`/ sakka-test <sakka-test@example.invalid>` で終わる。2 つ目は `daihon/` の下のファイルだけで、`daihon/state/` の下のファイルと `.daihon.toml` が無い。3 つ目は何も出さない（親の Gekidan のどの commit にも、この一時フォルダのファイルが入っていない。親の Gekidan の先頭が Gekidan 自身の台本の `sakka:` の commit でも結果は変わらない）
  - covers: r1, r4, r5, r6

### Step 2: 状態と台本の外は入らない
- [auto] s2-c1: 続けて `perl -pe 's/^## 見送り/- \x60session-tag\x60 [P3] \@solo-dev: セッションに目印を付ける\n\n## 見送り/' daihon/scenarios.md > ~/Gekidan/.tmp/try-autocommit-new.md` のあと `GIT_CONFIG_GLOBAL=~/Gekidan/.tmp/try-autocommit.gitconfig SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md && echo >> daihon/state/approvals.json && echo >> .daihon.toml && git add daihon/state/approvals.json .daihon.toml'" sakka write --root .` を実行する（一覧に 1 行足し、状態と設定も書き換えて `git add` までする偽の Sakka）→ commit が 2 つになり（`git rev-list --count HEAD` が 2）、`git show --name-only --format= HEAD` は `daihon/scenarios.md` だけを出し、`git log -1 --format=%s` は `sakka:` で始まって `session-tag` を含み、`git status --short` には `daihon/state/approvals.json` と `.daihon.toml` が commit されずに残っている
  - covers: r4, r6, r10

### Step 3: あとから直前の対話の差分を見る
- [auto] s3-c1: 続けて `sakka summary --root .` を実行する → 「今回足した・変えたシナリオ」の見出しのあとに `+ session-tag [P3] @solo-dev: セッションに目印を付ける` が出て、`session-rename` の行は出ない（いちばん新しい `sakka:` の commit の 1 つ前と比べている）
  - covers: r8
- [auto] s3-c2: `rm -rf ~/Gekidan/.tmp/try-autocommit-plain && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-autocommit-plain && cd ~/Gekidan/.tmp/try-autocommit-plain && git init -q && git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base && perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md && sakka summary --root .` を実行する（`sakka:` の commit が 1 つもない）→ 「今回足した・変えたシナリオ（HEAD と比べて）:」のあとに `+ session-rename [P3] @solo-dev: セッションの名前を後から変える` が出る
  - covers: r8

### Step 4: commit しないとき
- [auto] s4-c1: `cd ~/Gekidan/.tmp/try-autocommit && GIT_CONFIG_GLOBAL=~/Gekidan/.tmp/try-autocommit.gitconfig SAKKA_AGENT_CMD="sh -c 'echo - broken >> daihon/scenarios.md'" sakka write --root .` を実行する（一覧を壊す偽の Sakka）→ 終了コード 1 で、締めにエラーが 1 件以上の形式チェックの結果と、形式チェックにエラーがあるので commit しなかったことを伝える行が出て、`git rev-list --count HEAD` は 2 のまま
  - covers: r3
- [auto] s4-c2: 続けて `perl -0777 -pi -e 's/^- broken\n\z//m' daihon/scenarios.md`（s4-c1 で末尾に足した 1 行だけを消して戻す）のあと `GIT_CONFIG_GLOBAL=~/Gekidan/.tmp/try-autocommit.gitconfig SAKKA_AGENT_CMD=true sakka write --root .` を実行する（何も書かない偽の Sakka）→ 終了コード 0 で、締めに「今回足した・変えたシナリオ: 変更なし」が出て、`git rev-list --count HEAD` は 2 のまま
  - covers: r6
- [auto] s4-c3: 続けて `perl -pe 's/^## 見送り/- \x60session-color\x60 [P3] \@solo-dev: セッションに色を付けて見分ける\n\n## 見送り/' daihon/scenarios.md > ~/Gekidan/.tmp/try-autocommit-new.md` のあと `GIT_CONFIG_GLOBAL=~/Gekidan/.tmp/try-autocommit.gitconfig SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" sakka write --root . --no-commit` を実行する → 終了コード 0 で、締めに `+ session-color [P3] @solo-dev: セッションに色を付けて見分ける` が出て、`git rev-list --count HEAD` は 2 のまま、`git status --short daihon/scenarios.md` が ` M daihon/scenarios.md` を出す
  - covers: r9
- [auto] s4-c4: `rm -rf ~/Gekidan/.tmp/try-autocommit-noname && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-autocommit-noname && cd ~/Gekidan/.tmp/try-autocommit-noname && perl -pe 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md > ~/Gekidan/.tmp/try-autocommit-noname-new.md` のあと `GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-noname-new.md daihon/scenarios.md'" sakka write --root .` を実行する（git の名義が設定されていない）→ 締めに、名前かメールが設定されていないので commit しなかったことと、設定のしかた（`git config user.name` と `git config user.email`）が出て、`test -d .git && test -z "$(git rev-list --all)"` が成功する（`.git` ができていて、commit は 1 つもない）
  - covers: r5

### Step 5: 相談と 1 行の追加でも commit される
- [auto] s5-c1: `cd ~/Gekidan/.tmp/try-autocommit && perl -0777 -pi -e 's/^- \x60session-color\x60 [^\n]*\n\n//m' daihon/scenarios.md && perl -pe 's/^## 見送り/- \x60session-pin\x60 [P3] \@solo-dev: よく使うセッションを一覧の上に留める\n\n## 見送り/' daihon/scenarios.md > ~/Gekidan/.tmp/try-autocommit-new.md && GIT_CONFIG_GLOBAL=~/Gekidan/.tmp/try-autocommit.gitconfig SAKKA_AGENT_CMD="sh -c 'cp ~/Gekidan/.tmp/try-autocommit-new.md daihon/scenarios.md'" sakka consult --spike notify-permission --root .` を実行する（はじめの置き換えは、s4-c3 で足して commit しなかった行だけを消して戻す）→ 終了コード 0 で、締めに `+ session-pin [P3] @solo-dev: よく使うセッションを一覧の上に留める` と `git rev-parse --short HEAD` と同じ短い番号が出て、`git log -1 --format=%s` は `sakka:` で始まって `session-pin` を含む
  - covers: r2, r6, r7
- [auto] s5-c2: 続けて `printf '%s\n' '{"id": "session-note", "priority": "P3", "personas": ["solo-dev"], "summary": "セッションにひとことメモを残す", "group": "セッション", "risk": [], "after": [], "tags": [], "declined": false, "reason": null, "priority_rationale": "あると助かる程度", "overlaps": []}' > ~/Gekidan/.tmp/try-autocommit-add.json` のあと `GIT_CONFIG_GLOBAL=~/Gekidan/.tmp/try-autocommit.gitconfig SAKKA_AGENT_ONESHOT_CMD="sh -c 'cat ~/Gekidan/.tmp/try-autocommit-add.json'" sakka add "セッションにメモを残したい" --yes --root .` を実行する（決まった案を返す偽のエージェント）→ 終了コード 0 で、`+ session-note [P3] @solo-dev: セッションにひとことメモを残す` と `git rev-parse --short HEAD` と同じ短い番号が出て、`git log -1 --format=%s` は `sakka:` で始まって `session-note` を含む
  - covers: r2, r6, r7

### Step 6: Sakka がその回に作った設定は commit に入る
- [auto] s6-c1: `rm -rf ~/Gekidan/.tmp/try-autocommit-init && mkdir ~/Gekidan/.tmp/try-autocommit-init && printf '[user]\n\tname = sakka-test\n\temail = sakka-test@example.invalid\n' > ~/Gekidan/.tmp/try-autocommit.gitconfig && cd ~/Gekidan/.tmp/try-autocommit-init` のあと `GIT_CONFIG_GLOBAL=~/Gekidan/.tmp/try-autocommit.gitconfig SAKKA_AGENT_CMD="sh -c 'cp -R ~/Gekidan/Daihon/examples/v2/. . && rm -rf daihon/state'" sakka write --root .` を実行する（`.daihon.toml` も台本も無い空のフォルダで、`.daihon.toml` と台本を新しく作る偽の Sakka）→ 終了コード 0 で、`git rev-parse --show-toplevel` がそのフォルダを指し、`git ls-tree -r --name-only HEAD` に `.daihon.toml` と `daihon/spec.md` と `daihon/scenarios.md` があり、`git status --short` は何も出さない（作った `.daihon.toml` が commit されずに残っていない）
  - covers: r1, r10

## メモ
- 2026-12-05: r4 の例外に、write-no-leftovers の `.gitignore` を足した（オーナーの Issue #27。仮決めで、オーナーに確かめる）。チェックの文は変えていない。

## 変更の要約
- 2026-12-05: 台本の外で commit に入る例外に、無視の設定のファイルを足した
