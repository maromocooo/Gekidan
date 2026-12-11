---
id: daemon-auto-merge
---

## 概要
daemon-auto-fix のデーモンは、順番待ちを 1 本ずつ回すが、直しを自分では入れない。回した 1 本が直しを残すと、判定によらず次を始めずに待ち、人が入れるか戻すまで止まっている。夜のあいだに 1 本しか進まない。
オーナーの言葉（12/6 昼）「自動で入れてよいのは、作業用のブランチまで。公開の状態（main）に入れるのは、今までどおり私の OK。」「デーモンには差分を読む役がいない。締めの一覧（今回足したチェックが着手前から通っていた、開発役が前からある文書やテストを変えた、git の動きがあった、道具がいまのソースと違う）に 1 つでも出たら、自動では入れず、私の判断としてページに出す。」
この行では、判定が「merge してよい」で締めの一覧に何も出なかった直しを、デーモンが作業用のブランチ dev に入れる。入れなかった直しは、シナリオごとのブランチに残して作業中のフォルダを dev の先頭に戻し、次のシナリオに進めるようにする（オーナーの答え Q11）。締めの一覧に何か出たものは、オーナーの判断として、ページの「あなたがやること」に 3 つの選択肢つきで出し、選ばれたらデーモンが次に見るときに反映する（Q17）。デーモンは push せず、公開の状態（main）にも入れず、サブモジュールの指す先も動かさない（Q13・Q14）。

## 要件
- r1: デーモンが回した 1 本が、判定が「merge してよい」で、締めの一覧（今回足した・変えたチェックのうち着手前から通っていたもの、開発役が変えた前からある文書とテスト、修正ループの前からあった変更、git の動き、道具がいまのソースと「違う」か「比べられない」）がどれも空なら、デーモンは直しを `dev` から切ったシナリオごとのブランチ `auto-fix/<シナリオ>` に commit し、`dev` に早送りでない merge で入れる。入れたあと、作業中のフォルダは `dev` の先頭で、commit していない変更が残らない
- r2: 判定が「merge しない」で、作業中のフォルダに直しが残ったときは、直しをシナリオごとのブランチに commit して残し、作業中のフォルダを `dev` の先頭に戻して、次のシナリオに進む（Q11）。入れられずに終わった回の数え方と 3 回での止まりは daemon-auto-fix の r9 のまま
- r3: 判定が「merge してよい」でも締めの一覧に 1 つでも出たら、入れずに、直しをシナリオごとのブランチに残し、作業中のフォルダを `dev` の先頭に戻して、オーナーの判断待ちにする。判断待ちは、台本の `state/findings/` に詰まりの発見（`kind` が `stuck`）として置き、要約か詳しい説明に、締めの一覧のどれが出たか（ファイルの名前やチェックの id）と、直しの残っているブランチの名前が入る。判断待ちのシナリオは、決まるまで回さない。この回は入れられずに終わった回に数えない
- r4: 判断待ちの発見は、定義していないキー `choices` に、`dev に入れる`・`修正ループの順番待ちに戻す`・`このシナリオを止める` の 3 つの選択肢を、選ぶとどうなるかの 1 行（`hint`）つきで持つ。ページ（`daihon view --serve`）の「あなたがやること」の判断に、そのカードが 3 つのボタンつきで出る
- r5: ページで選ばれた記録（`from` が `human` で、`answers` が判断待ちの発見の id、`choice` が選択肢の文の発見）を、デーモンが次に見るときに反映する。`dev に入れる` なら残したブランチを `dev` に早送りでない merge で入れる。`修正ループの順番待ちに戻す` なら、ブランチを残したまま、そのシナリオをまた回す対象に戻す。`このシナリオを止める` なら、そのシナリオを止め（daemon-auto-fix の r9 の止まりと同じ。`kantoku auto-fix --release` で外れる）、ブランチは残す。反映したことが知らせに出る
- r6: シナリオごとのブランチの名前が既にあれば、上書きせずに番号を足した名前（`auto-fix/<シナリオ>-2` など）にする。デーモンはブランチを消さない
- r7: 回し始める時点で commit していなかった台本の `state/` の変更（ページで人が押した記録など）は、デーモンの commit に入らず、作業中のフォルダを戻したあとも、そのまま残る
- r8: 作業中のフォルダのブランチが `dev` でないリポジトリと、サブモジュールのあるリポジトリでは、デーモンは git を書き換えず、daemon-auto-fix の r6 のとおり `fix_left` で待つ。知らせに、入れなかったわけ（`dev` でない、またはサブモジュールがある）が書かれる
- r9: デーモンは push せず、`main` には入れず、サブモジュールの指す先を動かさない（Q12〜Q14）
- r10: 知らせ（`.kantoku/notifications.jsonl` の `kind` が `auto_fix` の行）の `data.reason` に、入れたとき `merged`、判断待ちにしたとき `owner_decision` が加わり、ブランチを残したときは `data.branch` にその名前が入る。`kantoku daemon status --json` の `.auto_fix.repos[].last` に `outcome`（`merged`・`kept`・`decision`・`left` のどれか）と `branch`（無ければ `null`）が、`.auto_fix.repos[]` に `decisions`（判断待ちごとに `scenario`・`finding`・`branch`）がある
- r11: Kantoku の README（英語と日本語）に、デーモンが `dev` に入れる条件、入れなかった直しはシナリオごとのブランチに残ること、判断待ちの 3 つの選択肢、push も `main` への merge もしないこと、`dev` でないリポジトリとサブモジュールのあるリポジトリでは今までどおり待つことが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 締めの一覧が空なら dev に入れ、入れられなければブランチに残す
- [auto] s1-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、daemon-auto-fix の s1-c1 の準備 A をする。ただし `git init -q` を `git init -q -b dev` にし、commit の前に `git config user.name t && git config user.email t@example.invalid` を打つ（以下「準備 B」）。`REAL_GIT=$(command -v git)` を控え、偽の `git` を `$T/gitbin/git` に置く（daemon-auto-fix の s6-c1 と同じ形で、呼ばれるたびに `cwd=<pwd -P の結果> args=<引数を空白でつないだもの>` を `$T/git.log` に 1 行足し、`exec "$REAL_GIT" "$@"` で本物に渡す）。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 PATH="$T/gitbin:$PATH" kantoku daemon start` を実行し、`kantoku daemon status --json` を 1 秒おきに最大 60 秒見て `.auto_fix.repos[0].last.outcome` が空でなくなるまで待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.repos[0].last` は `scenario` が `session-handoff`、`outcome` が `merged`、`branch` が `auto-fix/session-handoff`。`git branch --show-current` が `dev`。`git log -1 --format=%P dev` に親が 2 つある。`git ls-tree -r --name-only dev` に `fixed.txt` がある。`git status --porcelain` に `.kantoku/` で始まらない行が無い。`git rev-parse --verify -q auto-fix/session-handoff` が成功する。`.kantoku/notifications.jsonl` に、`data.reason` が `merged` で、`session-handoff` と `auto-fix/session-handoff` を含む行がある。`$T/calls` はちょうど 1 行。`$T/git.log` の、`args=` のあとに語 `push` がある行のうち、`cwd=` が対象の写し `$T/w`（`pwd -P` で解いた道）かその下のもの、または `args=` のあとに `$T/w`（解く前か解いた道）を含むものが 1 行も無い（見本の再実行用スクリプトが自分の一時フォルダで打つ push は数えない）
  - covers: r1, r9, r10
  - title: 締めの一覧が空の直しは、シナリオごとのブランチを経て dev に入る
- [auto] s1-c2: リポジトリのルートで準備 B をし、`$T/s/auto-fix.json` の `runs_per_day` を `2` にし、`"same_reason_stop":false` を足す。commit のあとで、台本の外から人の記録が置かれたことに見立てて `$T/w/daihon/state/findings/f-20261206-human-keep-1.json` を `{"daihon":2,"id":"f-20261206-human-keep-1","at":"2026-12-06T09:00:00+09:00","from":"human","kind":"other","summary":"人が置いた記録"}` で置く（commit しない）。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行し、`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `git branch --show-current` が `dev` で、`git log --oneline dev | wc -l` が `1`。作業中のフォルダに `fixed.txt` が無い。`git status --porcelain` の行は、`.kantoku/` で始まるものと `f-20261206-human-keep-1.json` を含むものだけ。`git ls-tree -r --name-only auto-fix/session-handoff` と `git ls-tree -r --name-only auto-fix/session-handoff-2` のどちらにも `fixed.txt` があり、どちらにも `f-20261206-human-keep-1.json` が無い。`st.json` で `session-handoff` の `failures` が `2`、`.auto_fix.repos[0].last.outcome` が `kept`、`last.branch` が `auto-fix/session-handoff-2`。`.kantoku/notifications.jsonl` の `data.reason` が `merge_blocked` の 2 行の `data.branch` が、順に `auto-fix/session-handoff`・`auto-fix/session-handoff-2`
  - covers: r2, r6, r7, r10
  - title: 入れられなかった直しはブランチに残り、作業中のフォルダは dev に戻る

### Step 2: 締めの一覧に出たものは、オーナーの判断を待つ
- [auto] s2-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで準備 B をする。ただし commit の前に `$T/w/notes.md`（`# notes` の 1 行）を足し、写しの `.daihon.toml` の末尾に `[auto_merge]` と `doc_edits = false` の 2 行を足し（文書だけの直しを、今までどおり判断待ちにする。daemon-merge-doc-edits）、偽の開発役 `$T/doc.sh`（`$T/calls` に 1 行足し、`touch fixed.txt` と `echo more >> notes.md` をして、`KANTOKU_SUMMARY: notes.md を書き足した` を出す）を作る。`kantoku auto-fix --enable --worker "cmd:sh $T/doc.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`.auto_fix.repos[0].decisions` の長さが 1 になるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める。`F=$(jq -r '.auto_fix.repos[0].decisions[0].finding' "$T/st.json")` とする → `st.json` の `.auto_fix.repos[0].decisions[0]` の `scenario` が `session-handoff`、`branch` が `auto-fix/session-handoff`。`last.outcome` が `decision`。`session-handoff` の `failures` が `0`。`git log --oneline dev | wc -l` が `1` で、`notes.md` は `# notes` の 1 行のまま、`git status --porcelain` に `.kantoku/` と `daihon/state/` のどちらでも始まらない行が無い。`daihon/state/findings/$F.json` があり、`kind` が `stuck`、`scenario` が `session-handoff`、`summary` と `detail` をつないだ文に `notes.md` と `auto-fix/session-handoff` がある。その `choices` の `label` を順に並べると `dev に入れる`・`修正ループの順番待ちに戻す`・`このシナリオを止める` で、3 つとも `hint` が空でない。`.kantoku/notifications.jsonl` に `data.reason` が `owner_decision` で `session-handoff` を含む行がある。`$T/calls` はちょうど 1 行（判断待ちのあいだ回さない）
  - covers: r3, r4, r10
  - title: 開発役が前からある文書を変えた直しは入れず、判断待ちが 3 つの選択肢つきで置かれる
- [auto] s2-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c1 と同じ準備（`.daihon.toml` の `doc_edits = false` を含む）と流れで判断待ちを置かせてデーモンを止めてから、`$T/w` で `daihon view --serve --port 18811` を起動したまま `curl -s --max-time 5 http://127.0.0.1:18811/ > "$T/page.html"` を実行し、サーバのプロセスに `kill -INT` を送る → `page.html` の「あなたがやること」の判断に、`$F` と `session-handoff` を含むカードがあり、そのカードに `dev に入れる`・`修正ループの順番待ちに戻す`・`このシナリオを止める` の 3 つのボタンが並ぶ。サーバは 5 秒以内に終わる
  - covers: r4
  - title: 判断待ちが、ページの「あなたがやること」に 3 つのボタンつきで出る
- [auto] s2-c3: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c1 と同じ準備（`.daihon.toml` の `doc_edits = false` を含む）と流れで判断待ちを置かせる（デーモンは止めない）。`$T/w` で `daihon view --serve --port 18812` を起動し、ページを取って、判断待ちのカードの `dev に入れる` を、ページに埋め込まれた合言葉つきで `curl` で送り（fix-stop-owner-return の s2-c2 と同じやり方）、サーバのプロセスに `kill -INT` を送る。続けて `.auto_fix.repos[0].decisions` が空になるまで（最大 20 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st2.json"` を実行して、デーモンを止める → 送ったときに `2` で始まる番号が返る。`git log -1 --format=%P dev` に親が 2 つあり、`git show dev:notes.md` の 2 行目が `more` で、`git ls-tree -r --name-only dev` に `fixed.txt` がある。`git rev-parse --verify -q auto-fix/session-handoff` が成功する（ブランチは消えていない）。`git branch --show-current` が `dev`。`.kantoku/notifications.jsonl` に `data.reason` が `merged` で `session-handoff` を含む行がある。`$T/calls` はちょうど 1 行
  - covers: r5, r6, r9
  - title: ページで「dev に入れる」を選ぶと、残したブランチが dev に入る
- [auto] s2-c4: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c3 と同じ準備（`.daihon.toml` の `doc_edits = false` を含む）と流れで、送る選択肢だけを `修正ループの順番待ちに戻す` にし（ポートは `18813`）、`$T/calls` が 2 行になるまで（最大 30 秒）待って、`.auto_fix.repos[0].decisions` の長さがまた 1 になるまで（最大 60 秒）待ち、`kantoku daemon status --json > "$T/st2.json"` を実行して、デーモンを止める → `$T/calls` が 2 行。`git log --oneline dev | wc -l` が `1`。`auto-fix/session-handoff` と `auto-fix/session-handoff-2` の両方のブランチがある。`st2.json` で `session-handoff` の `failures` が `0`、`stopped` が `false`
  - covers: r5, r6
  - title: 「順番待ちに戻す」を選ぶと、ブランチを残したまま、そのシナリオがまた回る
- [auto] s2-c5: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s2-c3 と同じ準備（`.daihon.toml` の `doc_edits = false` を含む）と流れで、送る選択肢だけを `このシナリオを止める` にし（ポートは `18814`）、`.auto_fix.repos[0].scenarios` の `session-handoff` の `stopped` が `true` になるまで（最大 20 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st2.json"` を実行して、デーモンを止める → `st2.json` の `.auto_fix.repos[0].decisions` が空。`$T/calls` は 1 行のまま。`git log --oneline dev | wc -l` が `1` で、`auto-fix/session-handoff` のブランチがある。`.kantoku/notifications.jsonl` に `session-handoff` を含み、`data.reason` が `scenario_stopped` の行がある
  - covers: r5
  - title: 「このシナリオを止める」を選ぶと、そのシナリオは回らなくなる

### Step 3: dev でない・サブモジュールのあるリポジトリでは今までどおり待つ
- [auto] s3-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで準備 B をする。ただし `git init -q -b dev` を `git init -q -b main` にする。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`.auto_fix.repos[0].reason` が `fix_left` になるまで（最大 60 秒）待って、デーモンを止める → `git branch --show-current` が `main` で、`git log --oneline | wc -l` が `1`。作業中のフォルダに `fixed.txt` が残っている。`git branch --list 'auto-fix/*'` の出力が空。`.kantoku/notifications.jsonl` の `data.reason` が `fix_left` の行に `dev` がある
  - covers: r8
  - title: dev でないブランチのリポジトリでは、git を書き換えずに今までどおり待つ
- [auto] s3-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで準備 B をする。ただし commit の前に、小さなリポジトリ `$T/sub`（`git init -q -b dev` と、1 行のファイル 1 つの commit）を作り、`$T/w` で `git -c protocol.file.allow=always submodule add -q "$T/sub" sub` を打っておく。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`.auto_fix.repos[0].reason` が `fix_left` になるまで（最大 60 秒）待って、デーモンを止める → `git log --oneline dev | wc -l` が `1`。作業中のフォルダに `fixed.txt` が残っている。`git branch --list 'auto-fix/*'` の出力が空。`git -C sub rev-parse HEAD` は `$T/sub` の commit と同じ。`.kantoku/notifications.jsonl` の `data.reason` が `fix_left` の行に `サブモジュール` がある
  - covers: r8, r9
  - title: サブモジュールのあるリポジトリでは、git を書き換えずに今までどおり待つ

### Step 4: README
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）があり、その節に `auto-fix/`・`dev`・`main`・`push` と、3 つの選択肢 `dev に入れる`・`修正ループの順番待ちに戻す`・`このシナリオを止める`（英語の README では、その 3 つに当たる英語の文と、ページのボタンの文が日本語で出ること）がある。日本語の節に `サブモジュール` があり、英語の節に `submodule` がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い（ボタンの文はコードの中に書く）
  - covers: r11
  - title: README に、デーモンが入れる条件と判断待ちの選択肢が書いてある

## メモ
- 2026-12-06（夜。とりまとめ役の依頼で詳細を書いた）。オーナーの言葉は 12/6 昼の依頼と、13 時すぎの答え（Q11・Q12・Q13・Q14・Q15・Q17・Q18）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **Kantoku だけの行にした**（Sakka の判断）。判断待ちを `kind: stuck` の発見として置けば、Daihon の `daihon-core`（fix-stop-owner-return で入った、発見の `choices`）とページをそのまま使えるため。いまの `daihon-core` の口（定義していないキーは保持される）で読み書きできるので、`rev` の付け替えも要らない（とりまとめ役の確かめた事実）。別の `kind` にするとページの直しが要り、Daihon の行を先に通すことになる。
  - そのかわり、いまのページのカードには、詰まりの知らせと同じ決まり文句（「詰まりの知らせ：」の見出し、「次の Sakka の回が台本に書きます」の 1 行、「Sakka と相談する」のボタン）が付く。デーモンの判断待ちには少し合わない。直すなら Daihon の行を足す（聞きたかったこと）。
  - `kind: stuck` の未仕分けの発見なので、gekidan-status の「判断」にもそのまま出る（`next` は `sakka consult --finding …` のまま。ページの場所も同じ欄に出ている）。この行では `gekidan` を変えない。
- **入れる条件**（r1）: 締めの一覧は、修正ループの `--json` の `passed_before_new`・`changed_existing`・`changed_before_loop`・`git_moves`・`tools`（`source_check` が `same` でないもの）。`passed_before`（着手前から通っていたが今回足していないチェック）と `unchecked_before` は、今の締めでも「直しの証拠でない」印にとどまるので、入れない理由にしていない（オーナーの言葉の「今回足したチェックが着手前から通っていた」に合わせた。代理の答えのとおり）。`changed_before_loop` は、始める時点で commit していない変更があれば回さない（daemon-auto-fix の r5）のでふつうは空だが、出たら判断に回す（代理の答え）。守るファイル（`.kantoku-guard.json` など）を開発役が変えた回は、判定が「merge しない」になる（daemon-fix-rebuild の r5）ので、r2 の扱いになる。
- **入れ方**（代理の答えのまま）: `dev` から切ったシナリオごとのブランチに commit し、`dev` に早送りでない merge で入れる。commit の名義はリポジトリの git の設定のまま（デーモンが名義を決めない）。チェックは写しの中で `git config user.name` を打つ。名義が無いなどで commit できないときは、何も消さずに `fix_left` で待つ形を勧める（チェックは置いていない。作る側に任せる）。commit に入れるのは、修正ループの変更（追跡していないファイルを含む）と、修正ループが書いた台本の `state/` の記録。`.kantoku/`・`.daihon/` は入れない。
- **戻し方**（r2・r3・r7。Q11）: 直しをブランチに commit してから `dev` に戻るので、作業中のフォルダは `dev` の先頭になる。始める時点で commit していない変更があれば回さない（daemon-auto-fix の r5）ので、人の作業中の変更は消えない。ただし r5 は台本の `state/` を除いて数えるので、ページで人が押した記録などが commit されずに残っていることがある。それをデーモンの commit に入れず、戻したあとも残すのが r7（Sakka が足した要件。人の記録をデーモンが別のブランチに持ち去ったり消したりしないため）。同じ `state/` のファイルを人と修正ループの両方が書き換えたときは、入れずに `fix_left` で待つ形を勧める（チェックは置いていない）。
  - 入れなかった回の `state/` の記録（台本全体の見張り直しで見つかった「前から落ちていた」の順番待ちを含む）は、ブランチに残り、`dev` には残らない（Sakka の仮決め）。前から落ちていたものは次の見張りでまた見つかる。
- **判断待ちを数えない**（r3）: 判定は「merge してよい」で、入れるかを決めるのはオーナーのため。3 回で止まる数え方（daemon-auto-fix の r9）には入れない（Sakka の判断）。
- **選択肢の文**（r4）: `修正ループの順番待ちに戻す` は、fix-stop-owner-return の選択肢と同じ文にした（Q18「同じ口」）。ほかの 2 つの文は Sakka の案。チェックは文で見るので、変えるときはチェックも直す。
- **`dev に入れる` を選んだあとで `dev` が先に進んでいたとき**: merge がぶつかったら、merge をやめて（作業中のフォルダを元に戻し）、知らせを出して、そのシナリオを止める形を勧める（チェックは置いていない。作る側に任せる）。早送りでない merge なので、ぶつからなければそのまま入る。
- **`dev` でないリポジトリ・サブモジュールのあるリポジトリ**（r8）: 今までどおり `fix_left` で待つ（git に触らない）を初版にした（代理の答えの「サブモジュールのあるリポジトリでは、入れずに判断に回す」より、もっと戻しやすい今の振る舞いのまま。Sakka の判断）。Gekidan 自身はサブモジュールのあるリポジトリなので、この行のあとも、とりまとめ役が今の手順で入れる。どうするかは聞きたかったこと。
  - `dev` でないリポジトリで今までどおり待つのは、daemon-auto-fix・daemon-fix-rebuild のチェックが写しを `git init -q` で作っていて、既定のブランチ（`dev` ではない）のまま `fix_left` を見ているため。この行のチェックは `git init -q -b dev` で作る。手元の git の既定のブランチ（`init.defaultBranch`）が `dev` になっている機械では、前の 2 本のチェックが落ちうる（Sakka の読み。確かめていない）。
  - 前の一覧のメモにあった「`dev` が無いリポジトリでは、シナリオごとのブランチまでで止まる」は、この形に置き換えた（ブランチを切るとき元に戻す先が `dev` でなくなり、分かりにくいため）。
- push しないこと（r9）は、偽の `git` で引数を書き残して見る（s1-c1）。チェックの写しにはリモートが無いので、push を打っても失敗するだけで、偽の `git` が無いと見分けられない。
  - 2026-12-06 夜: 初めの形（`args=push` で始まる行が無い）は、偽の `git` が見張りの走らせる見本の再実行用スクリプト（session-handoff の s2-c1。自分の一時フォルダで push と pull を打つ）にも引き継がれ、製品を正しく作っても落ちた（修正ループが台本の側として止めた。発見 `f-20261206-daemon-auto-merge-stuck-1`）。偽の `git` に作業フォルダ（`cwd=`）も書かせ、対象の写しの中か `$T/w` を指して打たれた push だけを数える形に直した（代理の答えのお勧めのまま）。macOS の一時フォルダは `/private` を経るので、`pwd -P` で解いた道で比べる（Sakka の判断）。
  - 偽の `git` を使うのは s1-c1 だけで、ほかのチェックは push を見ていない。
- 判断待ちの発見を置くのはデーモン（Kantoku）なので、台本の状態の書き手の決まり（発見は Kantoku が置く）に合う。ページで選んだ記録は人の記録で、デーモンはそれを読むだけ。
- チェックは daemon-auto-fix と同じ形（デーモンの状態のフォルダとデータベースを一時フォルダに、launchd は使わない、終わりに必ず `kantoku daemon stop`、待つ所は「最大 n 秒、1 秒おきに見る」、決まった長さの `sleep` は 5 秒まで）。偽の開発役で、本物のモデルは呼ばない。見本は原本なので写して使う。ポート 18811〜18814 は、ほかのチェックが使っていない番号。
- 直す前の道具では、デーモンは直しを入れずに `fix_left` で待つので、s1-c1・s1-c2・s2-c1〜s2-c5 は落ちる（ブランチも判断待ちも無い）。s3-c1・s3-c2 は、知らせに `dev`・`サブモジュール` が出ないので落ちる見込み（Sakka の読み）。s4-c1 は当たる文が無いので落ちる。
- リスクフラグ: `multi-machine` は前のまま（判断のカードを Air のブラウザから押すため。先行調査は browser-view-access（可）を共有）。ほかは当たらない（前の回の判断のまま。git の操作は `third-party-app` に数えない）。
- 前提（after）は前のまま: spike:browser-view-access・daemon-auto-fix・daemon-fix-rebuild・fix-stop-owner-return・view-choices-undo・dev-everywhere。
- ほかのシナリオのチェックの文は変えていない。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s1-c1・s2-c1〜s2-c5・s3-c1・s3-c2 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto と daemon-merge-all-auto が入ると、デーモンが `session-handoff` を回した回は、この検証待ちのせいで判定が「merge しない」になり、入れる条件（担当のシナリオの自動のチェックが全部通っている）も満たさないので、`merged`（s1-c1）や判断待ち（s2-c1。判定が「merge してよい」であることが前提）が出ず、判断待ちに続く s2-c2〜s2-c5 も成り立たなくなるため。s3-c1・s3-c2 は判定が変わっても `fix_left` で待つ見込みだが、知らせの文が判定に引きずられないよう、同じ準備にそろえた。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。s1-c2（`SAMPLE_CLI_FULL` なしで、もともと入らない）は変えていない。書き直したチェックは検証待ちに戻る。
- 2026-12-10（stuck-same-reason を書いたとき）: s1-c2 の上限の設定に `"same_reason_stop":false` を足した。stuck-same-reason が入ると、既定では同じ理由で 2 回めにその場で止まり、回せるシナリオが無くなって `daily_limit` の待ちにならず、s1-c2 の待ちが終わらなくなるため。期待は変えていない。古い道具はこのキーを読まないので、直す前の道具でも通る。
- 2026-12-11（daemon-merge-doc-edits を書いたとき）: s2-c1 の準備で、写しの `.daihon.toml` に `[auto_merge]` と `doc_edits = false` を足し、s2-c2〜s2-c5 にも同じ準備だと一言足した。daemon-merge-doc-edits が入ると、既定では `notes.md` を書き足しただけの直しは聞かずに dev に入り、判断待ちにならないため（s2-c2〜s2-c5 は、名前で呼ぶだけでは定義が変わらず、スクリプトが作り直されないので一言足した）。期待は変えていない。古い道具はこのキーを読まないので、直す前の道具でも通る。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-06: デーモンが dev に入れる条件、ブランチに残す形、ページで決める判断待ちの確かめを書いた
- 2026-12-06: push しない確認が、見本の手順の push まで数えないよう直した
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
- 2026-12-10: 2 回入れられない確認を、同じ理由で 2 回めに止める設定を切った形にした
- 2026-12-11: 判断待ちの確認 5 つを、文書だけの直しを今までどおり聞く設定で回す形にした
