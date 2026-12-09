---
id: daemon-auto-fix
---

## 概要
いまの修正ループは、とりまとめ役が手で 1 本ずつ起動している。順番待ちに入ったシナリオがあっても、だれかが打たなければ進まない。
オーナーの言葉（12/6 昼）「とりまとめ役が手で起動しなくても、順番待ちの修正ループが自動で回ってほしい。」「使う量の上限は私が決める。上限に来たら止まって知らせる。」「「merge しない」、詰まり、台本の食い違いは、止めて知らせる。同じシナリオで出し直しが 3 回になったら、そのシナリオは止める。」
この行では、機械に 1 つのデーモンが、設定で有効にしたリポジトリの順番待ちを、オーナーが決めた上限の中で 1 本ずつ回すようにする。止まるべき所では、そのシナリオだけ、またはデーモン全体を止めて、決まった形で知らせ、いまの様子をデーモンの状況の表示で読めるようにする。
この行の時点では、デーモンは直しを入れない（commit も merge もしない）。直しが残ったら、次を始めずに、人が入れるか戻すかを待つ。自動で入れるのは、あとの daemon-auto-merge。

## 要件
- r1: 有効にしていないリポジトリでは、順番待ちがあっても、デーモンは修正ループを回さない（既定は回さない。Q37）
- r2: `kantoku auto-fix --enable` で、そのリポジトリを有効にし、`--disable` で無効にする。`--root` を付けなければ今いるフォルダが対象。`--worker <開発役>`（無ければデーモンの環境の `KANTOKU_WORKER`、それも無ければ今までの既定）と `--max-retries <回数>` を、そのリポジトリの修正ループに渡せる。登録はデーモンの状態のフォルダに残り、デーモンが動いていなくてもでき、デーモンを止めて起こし直しても続く
- r3: 使う量の上限は、機械に 1 つの設定ファイル `<デーモンの状態のフォルダ>/auto-fix.json` に書く（Q7）。`runs_per_day`（1 日に始める修正ループの本数。機械の全部のリポジトリを合わせて数える）・`run_time`（1 本あたりの時間）・`poll`（順番待ちを見る間隔。無ければ 5 分）。時間は `40s`・`20m`・`1h` の形で書く。ファイルが無い、または `runs_per_day` か `run_time` が無いときは、有効なリポジトリでも回さずに待つ（理由 `no_limits`。上限はオーナーが決める）。ファイルを書き換えたら、デーモンを起こし直さなくても、次に見るときから効く
- r4: デーモンは、有効なリポジトリの順番待ち（`state/fix-queue.json`。「作る」と「前から落ちていた」の両方）から 1 本ずつ修正ループを回し、機械の中で同時に回すのは 1 本だけ。選ぶのは、止めたシナリオと、台本の側の仕分けを待っているシナリオ（fix-stop-on-script）を除いたもののうち、このデーモンがまだ回していないものを順番待ちの古い順に先に、回したことのあるものは前に回した時刻の古い順に（入れられずに終わったシナリオは、ほかのシナリオのあとに回る）。順番待ちが空なら何もしない（落ちているチェックを自分で探して回さない）
- r5: 始める前に、作業中のフォルダに commit していない変更（追跡していないファイルを含む。台本の `state/` と、`.kantoku/`・`.daihon/` の中は除く）があれば、回さずに待つ（理由 `dirty`。Q11）。その変更を戻したり消したりしない
- r6: デーモンは commit も merge も push もせず、ブランチも切り替えない。回した 1 本が作業中のフォルダに変更を残して終わったら、判定によらず、次を始めずに待つ（理由 `fix_left`）。知らせには、判定、シナリオ、残っている変更のファイル、入れるか戻すかは人がすることが書かれる。待ちの理由（`dirty`・`fix_left`）が無くなれば（commit されたか戻されたら）、次に見るときから自動で続く
- r7: その日に始めた本数が `runs_per_day` に来たら、次を始めずに待ち（理由 `daily_limit`）、手元の時刻の 0 時を過ぎたら自動で続く。動いている 1 本は最後まで回す（Q8）
- r8: 1 本が `run_time` を超えたら、その回の開発役と修正ループを止め（子のプロセスを残さない）、その回を時間の上限（`run_time`）で終える。この回は、入れられずに終わった回に数える
- r9: 判定が「merge しない」（詰まりと台本の側の食い違いを含む）か、時間の上限で終わった回は、そのシナリオの「入れられずに終わった回」に 1 を足して知らせ、次のシナリオに進む（Q9）。同じシナリオが 3 回になったら、そのシナリオを止め、もう選ばない（Q10。同じ理由で 2 回めのときは、既定ではその場で止める。stuck-same-reason）。数は、そのシナリオの詳細のチェックの定義が、数えたときと変わったとき（Sakka かオーナーが手を入れた）と、`kantoku auto-fix --release <シナリオ>` を打ったときに 0 に戻り、止めも外れる。数と止めは、デーモンを起こし直しても残る
- r10: どのシナリオでも同じになるもの、つまり開発役の CLI が 0 でない終了コードで終わったとき（理由 `worker_failed`）と、道具がいまのソースと違うと出たとき（理由 `tool_stale`）は、入れられずに終わった回に数えず、デーモン全体（機械の全部のリポジトリ）を止める。開発役の出力が、設定ファイルの `agent_limit_patterns`（文の一覧）のどれかを含むときは、理由をエージェントの使用量の上限（`agent_limit`）にする（Q9。オーナー）。止まったら、`kantoku auto-fix --resume` を打つまで回さない。知らせには、開発役の出力の最後の数行か、違う道具の名前が入る（終了コードが 0 のときの上限の見分けと、`agent_limit_patterns` の既定の文は daemon-limit-any-exit）
- r11: 待ち、止まり、入れられずに終わった回ごとに、そのリポジトリの `.kantoku/notifications.jsonl` に、`kind` が `auto_fix` の知らせを 1 行書く。`data.reason` に理由（`no_limits`・`dirty`・`fix_left`・`daily_limit`・`merge_blocked`・`run_time`・`scenario_stopped`・`worker_failed`・`agent_limit`・`tool_stale` のどれか）、`data.scenario` にシナリオ（あれば）が入る。同じ待ちが続くあいだは 1 回だけ書く。外部には送らない
- r12: `kantoku daemon status --json` に `auto_fix` がある。中身は、`limits`（設定。無ければ `null`）、`day`（手元の日付 `YYYY-MM-DD`）、`runs_today`（その日に始めた本数）、`stopped`（デーモン全体の止まり。`reason`・`at`・`detail`。無ければ `null`）、`repos`（有効なリポジトリごとに、`root`・`state`〔`idle`・`running`・`waiting` のどれか〕・`reason`〔待ちの理由。無ければ `null`〕・`running`〔`scenario`・`started_at`・`ends_by`。無ければ `null`〕・`last`〔前の回の `scenario`・`outcome`。無ければ `null`〕・`scenarios`〔回したシナリオごとに `scenario`・`failures`・`stopped`〕）。`--json` を付けなくても、同じ中身が日本語で読める
- r13: 回しているあいだは、そのリポジトリに `.kantoku/auto-fix-running.json` があり、`pid`（修正ループのプロセス）・`scenario`・`started_at`・`ends_by`（始めた時刻に `run_time` を足した時刻）を持つ。回し終えたら消える（Sakka と入口の「頼む」が、デーモンが回しているかを `kantoku` を呼ばずに知るため）
- r14: `kantoku daemon stop` は、回している修正ループと開発役も止める（子のプロセスを残さない）。止めた回は、入れられずに終わった回に数えない
- r15: 環境に目印 `DAIHON_AGENT`（空でない値）があるときは、`kantoku auto-fix` の書き換え（`--enable`・`--disable`・`--release`・`--resume`）を受け付けず、`DAIHON_AGENT` を含む理由を出して 0 でない終了コードで終わる。デーモンが起こす開発役は、今までどおり目印 `kantoku-developer` つきで動く
- r16: Kantoku の README（英語と日本語）に、`kantoku auto-fix` の口、設定ファイル `auto-fix.json` の `runs_per_day`・`run_time`・`poll`・`agent_limit_patterns`、既定は回さないこと、デーモンは直しを入れずに待つこと、止まり方と戻し方（`--release`・`--resume`）が書いてある。英語の README にはひらがなとカタカナを書かない
- r17: デーモンが、修正ループを回していないあいだ（待っているあいだ、順番待ちと commit していない変更を見るとき）に打つ git は、リポジトリの錠（索引の `index.lock` など）を取らない（`--no-optional-locks` か、環境の `GIT_OPTIONAL_LOCKS=0` を付ける）。人が同じリポジトリで打つ git（`git add`・`git checkout`・`git commit` など）は、デーモンが動いていても、錠のせいで失敗しない

## ステップ

### Step 1: 既定は回さない。有効にすると 1 本回して待つ
- [auto] s1-c1: リポジトリのルートで、次の準備（以下「準備 A」）をする。`ROOT=$(pwd); T=$(mktemp -d); export KANTOKU_STATE_DIR="$T/s" KANTOKU_DB_PATH="$T/k.db" KANTOKU_STRONG_MODEL=none PATH="$ROOT/Daihon/examples/sample-project:$ROOT/.tools/bin:$PATH"`。`cp -R Daihon/examples/v2 "$T/w"` のあと、`$T/w/daihon/state/fix-queue.json` を `{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}` にして、`cd "$T/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base`。偽の開発役を 2 つ作る: `$T/fix.sh`（`$T/calls` に 1 行足し、`$DAIHON_AGENT` の値を `$T/marks` に 1 行足し、`touch fixed.txt` をして、`KANTOKU_SUMMARY: fixed.txt を足した` を出す）と `$T/noop.sh`（`$T/calls` に 1 行足し、何も変えずに `KANTOKU_SUMMARY: 何も変えていない` を出す）。上限の設定 `$T/s/auto-fix.json` を `{"runs_per_day":5,"run_time":"40s","poll":"1s"}` にする。スクリプトの終わりには必ず `kantoku daemon stop` を打つ。準備 A のあと、有効にせずに `kantoku daemon start` を実行し、`sleep 5` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `jq -c '.auto_fix.repos' "$T/st.json"` が `[]` で、`jq '.auto_fix.limits.runs_per_day' "$T/st.json"` が `5`。`$T/calls` は無い。`git status --porcelain` の出力に、`.kantoku/` で始まらない行が無い
  - covers: r1, r12
  - title: 有効にしていないリポジトリでは、順番待ちがあっても回さない
- [auto] s1-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで準備 A をし、`git -C "$T/w" branch --show-current` を控える。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1; echo "exit=$?"` を実行し、`SAMPLE_CLI_FULL=1 kantoku daemon start` を実行する。`kantoku daemon status --json` を 1 秒おきに最大 40 秒見て、`.auto_fix.repos[0].state` が `waiting` になるまで待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める（見本の `session-handoff/s2-c1` は前から落ちていて、`SAMPLE_CLI_FULL=1` の試験台では通る） → `exit=0`。`$T/calls` はちょうど 1 行で、`$T/marks` が `kantoku-developer`。`st.json` の `.auto_fix.repos[0]` は、`root` が `cd "$T/w" && pwd -P` と同じ、`state` が `waiting`、`reason` が `fix_left`、`last.scenario` が `session-handoff`。`.auto_fix.runs_today` が `1`。`git status --porcelain` に `fixed.txt` があり、`git log --oneline | wc -l` が `1`、`git branch --show-current` は控えたものと同じ。`.kantoku/notifications.jsonl` に、`kind` が `auto_fix` で `data.reason` が `fix_left` の行がちょうど 1 つあり、その行に `session-handoff` と `fixed.txt` と `merge してよい` がある
  - covers: r2, r4, r6, r11, r12, r15
  - title: 有効にすると順番待ちを 1 本回し、直しが残ったら入れずに待つ
- [auto] s1-c3: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s1-c2 と同じ準備と流れで `fix_left` の待ちになるまで待ったあと、`rm fixed.txt` を実行し、`kantoku daemon status --json` を 1 秒おきに最大 15 秒見て `.auto_fix.repos[0].state` が `idle` になるまで待ち、デーモンを止める → `idle` になる。`reason` が `null`。`$T/calls` は 1 行のまま（`session-handoff/s2-c1` は通ったので順番待ちは空になり、次は回らない）
  - covers: r6
  - title: 残った直しを片づけると、待ちが解けて次から続く
- [auto] s1-c4: リポジトリのルートで準備 A をし、`printf '# local edit\n' >> .daihon.toml` を実行してから、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start` を実行する。`.auto_fix.repos[0].state` が `waiting` になるまで（最大 15 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st1.json"` を実行する。続けて `git checkout -- .daihon.toml` を実行し、`$T/calls` ができるまで（最大 20 秒）待って、デーモンを止める → `st1.json` の `.auto_fix.repos[0].reason` が `dirty`。待っているあいだ `$T/calls` は無く、`.daihon.toml` の最後の行は `# local edit` のまま（戻されていない）。`.kantoku/notifications.jsonl` の `data.reason` が `dirty` の行はちょうど 1 つ。戻したあと `$T/calls` ができる
  - covers: r5, r11
  - title: commit していない変更があれば回さずに待ち、戻せば続く

### Step 2: 上限
- [auto] s2-c1: リポジトリのルートで準備 A をし、`rm "$T/s/auto-fix.json"` のあと、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start` を実行する。`.auto_fix.repos[0].state` が `waiting` になるまで（最大 15 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st1.json"` を実行する。続けて `$T/s/auto-fix.json` を準備 A と同じ中身で書き、デーモンを起こし直さずに `$T/calls` ができるまで（最大 20 秒）待って、デーモンを止める → `st1.json` の `.auto_fix.limits` が `null` で、`.auto_fix.repos[0].reason` が `no_limits`。待っているあいだ `$T/calls` は無い。`.kantoku/notifications.jsonl` に `data.reason` が `no_limits` の行がある。設定を書いたあと `$T/calls` ができる
  - covers: r3, r11
  - title: 上限を決めていなければ回さず、決めると起こし直さずに回り出す
- [auto] s2-c2: リポジトリのルートで準備 A をし、`$T/s/auto-fix.json` の `runs_per_day` を `2` にする。`kantoku fix --enqueue session-start` のあと、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 50 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める（順番待ちは古い順に `session-handoff`〔前から落ちていた。試験台が既定なので直らない〕と `session-start`〔作る。検証待ちの `s1-c3` を強いモデルなしでは確かめられない〕） → `st.json` の `.auto_fix.runs_today` が `2`、`.auto_fix.day` が `date +%F` と同じ。`.kantoku/notifications.jsonl` の `kind` が `auto_fix` の行の `data.reason` を順に並べると `merge_blocked`・`merge_blocked`・`daily_limit` で、2 つの `merge_blocked` の `data.scenario` は順に `session-handoff`・`session-start`。`.auto_fix.repos[0].scenarios` で、2 つのシナリオの `failures` はどちらも `1`
  - covers: r4, r7, r9, r12
  - title: 1 日の本数に来たら次を始めず、入れられなかったシナリオは後ろに回る
- [auto] s2-c3: リポジトリのルートで準備 A をし、`$T/s/auto-fix.json` の `run_time` を `3s` にする。偽の開発役 `$T/slow.sh`（自分のプロセス番号を `$T/worker.pids` に 1 行足し、`sleep 30` のあとで `touch fixed.txt`）を作り、`kantoku auto-fix --enable --worker "cmd:sh $T/slow.sh" --max-retries 1` と `kantoku daemon start` を実行する。`$T/worker.pids` ができるまで待って、`kantoku daemon status --json > "$T/st1.json"` と `cat .kantoku/auto-fix-running.json > "$T/run.json"` を実行する。続けて `.kantoku/notifications.jsonl` に `data.reason` が `run_time` の行ができるまで（最大 20 秒）待ち、`kill -0 "$(sed -n 1p "$T/worker.pids")"; echo "alive=$?"` を実行する。次に、2 回目の回の開発役が `$T/worker.pids` の 2 行目を書くまで（最大 15 秒）待ってから、`kantoku daemon stop` を実行し、`sleep 1` のあと `kill -0 "$(sed -n 2p "$T/worker.pids")"; echo "alive2=$?"` と `ls .kantoku` を実行する → `st1.json` の `.auto_fix.repos[0].state` が `running`、`running.scenario` が `session-handoff`、`running.ends_by` がある。`run.json` に `pid`・`scenario`（`session-handoff`）・`started_at`・`ends_by` がある。`run_time` の知らせの行に `session-handoff` がある。`alive=` と `alive2=` のあとはどちらも 0 でない（開発役は残っていない）。`fixed.txt` は無い。最後の `ls .kantoku` に `auto-fix-running.json` が無い
  - covers: r8, r12, r13, r14
  - title: 1 本の時間を超えたら開発役を止め、デーモンを止めても開発役は残らない

### Step 3: 止まり方
- [auto] s3-c1: リポジトリのルートで準備 A をし、`$T/s/auto-fix.json` の `runs_per_day` を `10` にし、`"same_reason_stop":false` を足して、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.auto_fix.repos[0].scenarios` の `session-handoff` の `stopped` が `true` になるまで（最大 45 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st1.json"` を実行する。続けて `kantoku daemon stop` のあと `kantoku auto-fix --release session-handoff; echo "exit=$?"` を実行し、`kantoku daemon start` を実行して、`$T/calls` が 4 行になるまで（最大 20 秒）待ち、デーモンを止める → `st1.json` で `session-handoff` の `failures` が `3`、`stopped` が `true`、`.auto_fix.runs_today` が `3`、`.auto_fix.repos[0].state` が `idle`。`$T/calls` は止まったあと 3 行のまま。`.kantoku/notifications.jsonl` に `data.reason` が `merge_blocked` の行が 3 つと、`scenario_stopped` の行が 1 つあり、どれも `data.scenario` が `session-handoff`。`--release` は `exit=0` で、出力に `session-handoff` がある。起こし直したあと `$T/calls` が 4 行になる
  - covers: r9, r11
  - title: 同じシナリオが 3 回入れられなかったら止まり、外す口で戻せる
- [auto] s3-c2: リポジトリのルートで準備 A をし、`$T/s/auto-fix.json` の `runs_per_day` を `1` にして、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 30 秒）待ち、`kantoku daemon status --json > "$T/st1.json"` を実行する。続けて `daihon/scenarios/session-handoff.md` の `s2-c1:` で始まるチェックの行の末尾に `（確認）` を足して commit し、`sleep 3` のあと `kantoku daemon status --json > "$T/st2.json"` を実行して、デーモンを止める → `st1.json` で `session-handoff` の `failures` が `1`。`st2.json` で `session-handoff` の `failures` が `0`、`stopped` が `false`
  - covers: r9
  - title: 台本のそのシナリオに手が入ると、入れられなかった回の数が 0 に戻る
- [auto] s3-c3: リポジトリのルートで準備 A をし、偽の開発役 `$T/fail.sh`（`$T/calls` に 1 行足し、標準エラーに `network down 9f2` を出して終了コード 3 で終わる）を作り、`kantoku auto-fix --enable --worker "cmd:sh $T/fail.sh" --max-retries 1` と `kantoku daemon start` を実行する。`.auto_fix.stopped.reason` が `worker_failed` になるまで（最大 30 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st1.json"` を実行する。続けて `kantoku auto-fix --resume; echo "exit=$?"` を実行し、`$T/calls` が 2 行になるまで（最大 20 秒）待って、デーモンを止める → `st1.json` の `.auto_fix.stopped.detail` に `network down 9f2` がある。`.auto_fix.repos[0].scenarios` で `session-handoff` の `failures` が `0`（数えない）。止まっているあいだ `$T/calls` は 1 行のまま。`.kantoku/notifications.jsonl` に `data.reason` が `worker_failed` の行があり、その行に `network down 9f2` がある。`--resume` は `exit=0` で、そのあと `$T/calls` が 2 行になる
  - covers: r10, r11
  - title: 開発役の CLI が失敗したら、数えずにデーモン全体が止まり、戻す口で続く
- [auto] s3-c4: リポジトリのルートで準備 A をし、`$T/s/auto-fix.json` に `"agent_limit_patterns":["FAKE-QUOTA-7c1"]` を足す。偽の開発役 `$T/quota.sh`（`$T/calls` に 1 行足し、標準出力に `FAKE-QUOTA-7c1: try again later` を出して終了コード 1 で終わる）を作り、`kantoku auto-fix --enable --worker "cmd:sh $T/quota.sh" --max-retries 1` と `kantoku daemon start` を実行する。`.auto_fix.stopped` が `null` でなくなるまで（最大 30 秒）待ち、`kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.stopped.reason` が `agent_limit`。`session-handoff` の `failures` が `0`。`.kantoku/notifications.jsonl` に `data.reason` が `agent_limit` の行がある
  - covers: r10
  - title: 開発役の出力が使用量の上限の文に当たったら、その理由で止まる
- [auto] s3-c5: リポジトリのルートで準備 A をし、fix-tool-fresh の s2-c1 と同じ形の偽の `daihon`（引数が `build-info --json` なら、`source` が `$T/w/tools/daihon-src` の実体の場所で `source_check` が `different` の JSON を出す。ほかの引数では終了コード 2）を `$T/bin` に置き、`$T/w/tools/daihon-src/lib.rs`（1 行）を足して commit する。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 PATH="$T/bin:$PATH" kantoku daemon start` を実行し、`.auto_fix.stopped` が `null` でなくなるまで（最大 30 秒）待ち、`kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.stopped.reason` が `tool_stale` で、`.auto_fix.stopped.detail` に `daihon` がある。`session-handoff` の `failures` が `0`。`.kantoku/notifications.jsonl` に `data.reason` が `tool_stale` の行があり、その行に `daihon` がある
  - covers: r10, r11
  - title: 道具がいまのソースと違うと出たら、数えずにデーモン全体が止まる

### Step 4: 登録と目印
- [auto] s4-c1: リポジトリのルートで準備 A をし、`rm "$T/s/auto-fix.json"`（何も回らないように）のあと `kantoku daemon start` を実行する。`DAIHON_AGENT=caller-x kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh"; echo "exit=$?"` と `kantoku daemon status --json > "$T/st1.json"` を実行し、続けて目印の無いシェルで `kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh"; echo "exit=$?"` を実行する。`kantoku daemon stop` と `kantoku daemon start` で起こし直してから `kantoku daemon status --json > "$T/st2.json"` を実行する。続けて `DAIHON_AGENT=caller-x kantoku auto-fix --disable`・`DAIHON_AGENT=caller-x kantoku auto-fix --resume`・`DAIHON_AGENT=caller-x kantoku auto-fix --release session-handoff` をそれぞれ `echo "exit=$?"` つきで実行し、`kantoku daemon status --json > "$T/st3.json"` を実行する。最後に目印の無いシェルで `kantoku auto-fix --disable; echo "exit=$?"` と `kantoku daemon status --json > "$T/st4.json"` を実行して、デーモンを止める → 目印つきの 4 回は、どれも `exit=` のあとが 0 でなく、出力に `DAIHON_AGENT` がある。目印の無い 2 回は `exit=0`。`st1.json` の `.auto_fix.repos` が `[]`。`st2.json` と `st3.json` の `.auto_fix.repos` はどちらも 1 つで、`root` が `cd "$T/w" && pwd -P` と同じ。`st4.json` の `.auto_fix.repos` が `[]`
  - covers: r2, r15
  - title: 登録は起こし直しても残り、目印のある所からは書き換えられない

### Step 5: README
- [auto] s5-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）があり、その節に `--enable`・`--release`・`--resume`・`auto-fix.json`・`runs_per_day`・`run_time`・`poll`・`agent_limit_patterns` がある。日本語の節に `既定` と `commit` があり、英語の節に `default` と `commit` がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r16
  - title: README に、自動で回す口と上限の書き方と止まり方が書いてある

### Step 6: 人の git とぶつからない
- [auto] s6-c1: リポジトリのルートで準備 A をし、`REAL_GIT=$(command -v git)` を控えて、偽の `git` を `$T/gitbin/git` に置く（実行権限つき。呼ばれるたびに `locks=<環境の GIT_OPTIONAL_LOCKS の値> args=<引数を空白でつないだもの>` を `$T/git.log` に 1 行足し、`exec "$REAL_GIT" "$@"` で本物の git に渡す）。`printf '# local edit\n' >> .daihon.toml` を実行してから、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` を実行し、`PATH="$T/gitbin:$PATH" kantoku daemon start` を実行する（偽の `git` はデーモンにだけ見せる）。`.auto_fix.repos[0].reason` が `dirty` になるまで（最大 15 秒）待ち、さらに `sleep 5` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.repos[0].reason` が `dirty` で、`$T/calls` は無い。`$T/git.log` に ` status` を含む行が 3 行以上ある（1 秒おきに見ている）。`$T/git.log` のどの行も、`args=` のあとに `--no-optional-locks` があるか、`locks=0` で始まる
  - covers: r17
  - title: 待っているあいだにデーモンが打つ git は、どれも錠を取らない指定つき
- [auto] s6-c2: リポジトリのルートで準備 A をし、`printf '# local edit\n' >> .daihon.toml` を実行してから、`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` と `kantoku daemon start` を実行する。`.auto_fix.repos[0].reason` が `dirty` になるまで（最大 15 秒）待ってから、20 秒のあいだ `git add .daihon.toml` と `git reset -q -- .daihon.toml` を交互にくり返し（標準エラーは `$T/git.err` に足す）、失敗した回数と、打った回数を数える。続けて `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → 失敗した回数が 0、打った回数が 100 以上。`$T/git.err` に `index.lock` が無い。`st.json` の `.auto_fix.repos[0].reason` が `dirty` のままで、`$T/calls` は無い。`.daihon.toml` の最後の行は `# local edit` のまま
  - covers: r17
  - title: デーモンが待っているあいだ、人の git add と git reset がくり返し打てる

## メモ
- 2026-12-06（夕。とりまとめ役の依頼で詳細を書いた）。オーナーの言葉は 12/6 昼の依頼と、12/6 13 時すぎの答え（Q5〜Q11、Q13〜Q16、Q37。一覧のメモ「次の版」）。この詳細のメモに写したオーナーの言葉は、本人の言葉。「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **3 本に分けた**（Sakka の判断。とりまとめ役の例に近い形）。作る順は一覧の並びのとおり、daemon-auto-fix → daemon-fix-rebuild → sakka-busy-refuse の順に 1 本ずつ修正ループを回す。
  - この行: 回す・既定は回さない・上限・止まり方・状態の表示・知らせ・目印。上限と止まり方を回すことから分けなかったのは、上限と止まり方のないデーモンは夜に任せられず、別々に出せないため（前の回の Q5 の理由のまま）。
  - daemon-fix-rebuild: 道具が違うときに 1 回だけ作り直して判定を出し直す（Q15）と、デーモン自身が古いときの起き直し。この行だけの時点では、道具が違えばデーモン全体を `tool_stale` で止める（人が作り直して `--resume` を打つ）。止めるだけなら安全で、作り直しは道具のチェックの写しが要って重いので、あとに分けた。
  - sakka-busy-refuse: デーモンが回しているあいだに Sakka を直接打つと断る（Q16 の前半）。Sakka のリポジトリの直しなので行を分けた。Sakka が読む `.kantoku/auto-fix-running.json` は、この行で Kantoku が置く（r13）。
- **この行だけが入った時点の振る舞い**（とりまとめ役の代理の答えどおり。r6）: デーモンは直しを入れない。1 本回して作業中のフォルダに変更が残ったら（「merge してよい」でも「merge しない」でも）、次を始めずに `fix_left` で待ち、知らせる。人が commit するか戻すと、次に見るときから自動で続く。Q11 の後半（入れなかった直しをシナリオごとのブランチに commit して残し、作業中のフォルダを元に戻す）は、デーモンが git を書き換える話なので daemon-auto-merge に回す。開発役が何も変えずに終わった回（「merge しない」のうち、開発役が何も変えなかったもの）は変更が残らないので、そのまま次のシナリオに進む。
- **commit していない変更の数え方**（r5。Sakka の判断）: 台本の `state/` と `.kantoku/`・`.daihon/` を除いた。修正ループと見張りは毎回 `state/` に記録を書くので、除かないと 1 本目のあと必ず `dirty` になり、2 本目が回らないため。人が `state/` を手で書き換えることは無い（人の記録は `daihon check` が書く）ので、Q11 の「人の作業中の変更を消さない」は守れる。
- **3 回の数え方**（r9。オーナーの言葉「同じシナリオで出し直しが 3 回になったら、そのシナリオは止める」と Q9・Q10 から Sakka が読んだ形）: 入れられずに終わった回ごとに知らせて次のシナリオに進み、そのシナリオは順番待ちの後ろに回って、あとでまた回る。3 回目で止まる。「手を入れた」は、そのシナリオの詳細のチェックの定義（定義のハッシュ）が変わったとき（Sakka が書き直した）と、オーナーが `--release` を打ったときにした。ページから戻す口は daemon-auto-merge と fix-stop-owner-return で足す。「merge しない」が 1 回出たらすぐそのシナリオを止める読み方もできるので、聞きたかったことに出した。
- **上限**（r3・r7・r8。Q6〜Q8）: 置き場はデーモンの状態のフォルダの `auto-fix.json`（Sakka の案）。上限が書かれていなければ回さない（オーナー「使う量の上限は私が決める」から、既定の上限を持たない形にした。Sakka の判断）。1 本あたりの時間を超えたら、開発役を止めてその回を終える（とりまとめ役の代理の答えどおり。止めないと上限の意味が無いため）。1 日の本数は始めたときに数え、始めた 1 本は最後まで回す（Q8）。`poll` の既定 5 分は Sakka の仮決め。チェックは `poll` を `1s`、`run_time` を `3s`・`40s` にして、どれも数十秒で終わるようにした。
- **デーモン全体を止めるもの**（r10）: 開発役の CLI が 0 でない終了コードで終わったときは、理由が分からなくても環境の問題として止める（Sakka の判断）。エージェントの使用量の上限に当たったことを見分ける仕組みがいま無く、本物の CLI が上限のときに出す文と終了コードも確かめられていないため、まず終了コードで止め、文の一覧 `agent_limit_patterns` は理由の名前を `agent_limit` にするだけに使う。文の一覧の既定（空でもよい）は作る側に任せる。本物の CLI（Claude Code・Codex・agy）が上限のときに 0 でない終了コードで終わるか、どんな文を出すかは確かめられていないこと（下の「リスクフラグ」と聞きたかったこと）。
- **リスクフラグ**（Sakka が条件に 1 つずつ当てた）: どれも立てない。デーモンの振る舞いは開発役の終了コードと設定した文で決まり、偽の開発役で確かめられる（他社の CLI の挙動には頼らない）。本物の CLI の出力に合わせて見分けを足すなら、`third-party-app` と先行調査の要る別の行にする（聞きたかったこと）。使う量の上限はプロダクトが守る設定で、速さや容量の目標ではないので `numeric-target` は立てない（12/3 の仮決めのまま）。1 台の機械の中なので `multi-machine` でもない。
- **状態と知らせの名前**（r11・r12・r13）: `auto_fix` の中のキーと理由の名前は Sakka の案（あとで gekidan-status が `--json` を読むので、チェックはキーと値で見る）。知らせは今の知らせの形（`kind`・`title`・`body`・`data`）に、種類 `auto_fix` を足す形。`gekidan status` に載せるのは、この行では要件にしない（とりまとめ役の代理の答えどおり。`gekidan` は `--json` を読むだけなので、あとで足せる）。
- **回す対象の登録**（r2）: 定期の見張りの登録とは別の口 `kantoku auto-fix` にした（Sakka の判断。見張りの登録が無くても回せるようにし、無効にしても見張りが止まらないように）。名前は今の `kantoku fix` と並べた。
- **見張りとぶつからない**: 同じリポジトリで見張りと修正ループが重ならない錠が前からあるので、要件にしていない（デーモンが回す修正ループも今の `kantoku fix` と同じ錠を取る見込み）。
- **チェックの書き方**: どのチェックも、デーモンの状態のフォルダとデータベースを `mktemp -d` の一時フォルダに向け（オーナーの本物のデーモンに触らない）、launchd は使わず、スクリプトの終わりに `kantoku daemon stop` を打つ（`trap` を勧める）。デーモンは起こしたシェルの環境を修正ループと開発役に渡す見込みなので、`SAMPLE_CLI_FULL`・`PATH`・`KANTOKU_STRONG_MODEL` は `kantoku daemon start` の前に付ける。`KANTOKU_STRONG_MODEL=none` で本物のモデルを呼ばない。見本は原本なので写して使う。待つところは「最大 n 秒、1 秒おきに見る」で書き、決まった長さの `sleep` は 5 秒までにした。
- 見本での流れ（Sakka が読んだもの。確かめていない）: `session-handoff/s2-c1` は見本の状態で落ちていて、`SAMPLE_CLI_FULL=1` の試験台では通る（fix-verdict-unverified の s2-c1 と同じ形で「merge してよい」）。既定の試験台では通らないので「merge しない」。`session-start` は検証待ちの `s1-c3` があり、強いモデルが無いと「merge しない」（fix-verdict-unverified の r1）。見本の順番待ちは空なので、準備 A で `session-handoff` の「前から落ちていた」の項目を置く（写しの中の試験の準備で、台本の状態の書き手の決まりには当たらない）。
- 開発役の 0 でない終了コードや、時間の上限で止めた回を、修正ループの `--json` でどう伝えるかは作る側に任せる（デーモンが修正ループを自分の中で回すか、`kantoku fix` を子のプロセスとして起こすかも任せる）。
- 直す前の道具では、`kantoku auto-fix` も `auto_fix` の表示も無いので、どのチェックも落ちる（s1-c1 も `.auto_fix.repos` が無いので落ちる）。
- ほかのシナリオのチェックの文は変えていない。daemon-control のチェック（定期の見張り）は、`auto-fix.json` が無ければ今までどおり動く見込み。
- 前提（after）: daemon-control・fix-queue-request・fix-files-across-commits・script-keep-mark・fix-verdict-unverified（前の回のまま）。
- **人の git とぶつからない（r17。2026-12-06 夜に足した）**: 経緯: 12/6 22:00 の台本全体の見張り直しで、それまで通っていた s1-c4 が「`git checkout -- .daihon.toml` ができない」で初めて落ちた。デーモンは待っているあいだ 1 秒おき（既定 5 分）に `git status` で commit していない変更を調べていて、錠を取らない指定がどこにも無い。`git status` が索引の錠を一瞬取ったところに人の git が重なった見込み（とりまとめ役の見立て。確かめていない）。チェックの都合ではなく、デーモンを有効にしたリポジトリで作業する人の git がたまに失敗する話なので、要件にした。
  - 要件の形は、とりまとめ役の代理の答え（オーナーの言葉ではない）のまま。範囲は、デーモンが修正ループを回していないあいだに打つ git に絞った。回しているあいだ（開発役と見張りの最中）は「同じリポジトリに書かない」運用なので、この行では扱わない（代理の答え）。
  - s6-c1 を確かな形として勧める（偽の `git` をデーモンの PATH の先頭に置き、引数と環境を書き残して、錠を取らない指定が付いていることを見る）。直す前の道具では、指定が無いので必ず落ちる。デーモンが待っているあいだに打つ git は、`status` 以外（`rev-parse` など）にも指定を付ける形にした（錠を取らない git にも付けて害はなく、チェックを単純にするため。Sakka の判断）。
  - s6-c2 は、人から見た振る舞い（くり返し打っても失敗しない）を確かめる。当たるかどうかは時刻しだいなので、**直す前の道具で必ず落ちるとは言えない**（通っても、直った証拠にはならない。証拠は s6-c1）。たまたま通ることを減らすため、20 秒くり返す（`poll` が 1 秒なので、デーモンの `git status` 20 回ほどと重なる）。待っているあいだに `dirty` が解けないよう、`git checkout --` ではなく `git add` と `git reset` をくり返す形にした（どちらも索引の錠を取る）。
  - s1-c4 の文は変えていない（製品が直れば、今の文のままで安定して通る見込み）。
  - リスクフラグは足さない。git の錠の振る舞いに頼るが、git はこの台本のどのチェックでも前から使っている道具で、他社のアプリやサービスの挙動に頼る話ではないと読んだ（Sakka の判断）。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s1-c2・s1-c3 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、デーモンが `session-handoff` を回した判定は、この検証待ちのせいで「merge しない」になり、知らせの `merge してよい` の期待（s1-c2）と、入れられずに終わった回としてまた回されないこと（s1-c3 の `$T/calls` が 1 行のまま）が成り立たなくなるため。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。書き直したチェックは検証待ちに戻る。
- 2026-12-10（stuck-same-reason を書いたとき）: s3-c1 の上限の設定に `"same_reason_stop":false` を足した。stuck-same-reason が入ると、既定では同じ理由で 2 回めにその場で止まるので、同じ理由で 3 回数えることを見ていた s3-c1 が成り立たなくなるため。期待は変えていない。古い道具はこのキーを読まないので、直す前の道具でも通る。r9 にも、同じ理由で 2 回めのときは stuck-same-reason で止まることを書き足した（要件の意味の足し）。

## 変更の要約
- 2026-12-06: デーモンが順番待ちを上限の中で 1 本ずつ回し、止まるべき所で止まる確かめを書いた
- 2026-12-06: 待っているデーモンの git が人の git とぶつからない要件と確かめを足した
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
- 2026-12-08: 上限の見分けの続きは別の行で扱うと、要件に行き先を書き足した
- 2026-12-10: 3 回で止まる確認を、同じ理由で 2 回めに止める設定を切った形にした
