---
id: fix-unplaced-not-failed
---

## 概要
デーモンだけで回す本物のプロジェクトで、最初の行の再実行用スクリプトの 1 つが、置く前の検査に当たって置かれなかった（GitHub の Issue #82）。製品は作られていたのに、そのチェックは確かめられないまま、修正ループの判定は「merge しない」になり、次の一手は「強いモデルを使える打ち方で打ち直す」と出た。デーモンはこれを入れられずに終わった回に数え、同じ理由のまま 3 回回して、その行を止めた。
スクリプトが置かれなかったのは、製品が落ちたからではない。チェックの文がその書き方を誘ったのか、検査が当たりすぎたのか、どちらにしても台本か道具の側の話で、開発役が製品を直しても通らない。同じことを 3 回くり返しても、時間と使用量を使うだけになる。
オーナーの言葉（12/9）「#82（置かれなかった下書きと、どの行が当たったかが残らない）は、#81 の次でかまいません。」
この行では、置かれなかったので確かめられなかったことを、修正ループの判定とデーモンの知らせで「落ちた」と分けて言う。デーモンは、その回を 3 回の数に入れず、台本の側の詰まりとして 1 回だけ知らせて、仕分けを待つ。数に入れるかは設定で切り替えられる（既定は入れない。仮の答え）。

## 要件
- r1: 修正ループ（`kantoku fix`）の中の見張りで、強いモデルを使ったのに、担当のシナリオの自動のチェックの再実行用スクリプトが置かれなかった（絶対パスのため、または書き直しの上限まで書き直させても検査などを通らなかったため）とき、締めのそのチェックの所に、「確かめられなかった」と「再実行用スクリプトが置かれなかった」が、残した下書きの場所（script-reject-keep-draft）つきで出る。そのチェックを「検証待ち」とも「落ちた」とも言わない
- r2: r1 のチェックが担当のシナリオに残った回の判定は、今までどおり「merge しない」。締めの次の一手は、強いモデルを使える打ち方で打ち直すことではなく、残した下書きを見て、チェックの文（台本）と置く前の検査（道具）のどちらを直すかを決めることを言い、下書きの場所が入る
- r3: `kantoku fix --json` の締めの `unverified` の、r1 のチェックの項目に、`unplaced` が `true` で、`draft` に残した下書きの場所（リポジトリのルートからの相対パス）が入る。ほかの理由で確かめられなかった項目には `unplaced` が無いか `false`
- r4: デーモンが回した 1 本で、担当のシナリオの自動のチェックのうち通っていないものが、どれも r1 のチェック（置かれなかったので確かめられなかったもの）だけだったとき、その回は入れられずに終わった回に数えない（既定）。知らせは `kind` が `auto_fix` で `data.reason` が `script_unplaced` の 1 行で、シナリオ、置かれなかったチェック（`<シナリオ>/<チェック>`）、残した下書きの場所、「確かめられなかった」と「再実行用スクリプトが置かれなかった」が入る。入れられずに終わった回の数（`n/3`）は書かない
- r5: r4 のとき、デーモンは同じ中身の詰まりの発見（`kind: stuck`。`from: watcher`）を 1 つ置く。発見の要約に「再実行用スクリプトが置かれなかった」が入り、詳しい説明に、置かれなかったチェック、残した下書きの場所、絶対パスで置かれなかったときは当たった行（伏せ字。元の絶対パスは書かない）、`sakka consult --finding <id>` の打ち方が入る
- r6: r5 の発見を Sakka が `triage.md` で仕分けるまで、デーモンはそのシナリオを選ばず、知らせも足さない。仕分けたら（`[declined]` でも `[applied]` でも）、次に見るときから、またそのシナリオを選ぶ。オーナーの判断待ちには回さない
- r7: 担当のシナリオに、置かれなかったチェックのほかに、落ちている・検証待ち（強いモデルを使わなかったなど）の自動のチェックがあれば、その回は今までどおり `merge_blocked` で、入れられずに終わった回に数える（発見は置かない）
- r8: 上限の設定ファイル `auto-fix.json` に `count_unplaced`（真偽値）を書ける。無ければ `false`（r4〜r6 のとおり）。`true` なら、r4 の回も今までどおり `merge_blocked` として入れられずに終わった回に数え、発見は置かない。そのときも知らせの本文に「確かめられなかった」と「再実行用スクリプトが置かれなかった」が入る。書き換えたら、デーモンを起こし直さなくても次に見るときから効く
- r9: Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、再実行用スクリプトが置かれなかった回は既定で数えず、台本の側の詰まりとして発見を置いて仕分けを待つことと、`count_unplaced` で数えるように変えられることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 修正ループの判定で「置かれなかった」と言い分ける
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); T=$D/tools; mkdir -p "$T"` に、script-reject-keep-draft の s1-c1 と同じ偽の強いモデル `$T/fake-strong.sh`（`FAKE_MODE=abspath` で毎回絶対パスの本文を書く）と、fix-verify-pending の s1-c1 と同じ偽の開発役 `$T/worker.sh`（`$T/calls` に 1 行足し、何も変えない）を作る。`cp -R Daihon/examples/v2 "$D/w" && cd "$D/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/fake-strong.sh" PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh $T/worker.sh" > "$D/out.txt" 2>&1` を実行する（見本の `session-start` の `s1-c3` は記録も再実行用スクリプトも無い検証待ち） → `$D/out.txt` の最後の空でない行が `判定: merge しない` で始まる。`session-start/s1-c3` を含む行のどれかに `確かめられなかった` と `再実行用スクリプトが置かれなかった` と、`.kantoku/verify/` で始まり `.sh` で終わる場所があり、その場所のファイルがある。最後の空でない行（判定の行）を `。` で区切った文のうち、`session-start/s1-c3` を含む文のどれにも `落ち` も `検証待ち` も無く、そのどれかに `確かめられなかった` がある（判定の行のほかの文が、ほかのチェックについて「落ちている…はなく」と言うのはよい）。判定の行のほかの、`session-start/s1-c3` を含む行には `落ち` が無く、そのうち `確かめられなかった` を含む行には `検証待ち` も無い。`次の一手:` で始まる行に `.kantoku/verify/` があり、`強いモデルを使える打ち方` が無い。`$D/out.txt` に `someone` が無い
  - covers: r1, r2
  - title: 置かれなかったチェックは、判定で「確かめられなかった」と言われ、次の一手が下書きを指す
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ偽物と写しを新しい `D=$(mktemp -d); T=$D/tools` に作り、s1-c1 と同じ `kantoku fix` に `--json` を付けて `> "$D/out.json" 2> "$D/err.txt"` で実行する → `jq -r '.unverified[] | select(.check == "session-start/s1-c3") | .unplaced' "$D/out.json"` が `true`。`jq -r '.unverified[] | select(.check == "session-start/s1-c3") | .draft' "$D/out.json"` が `.kantoku/verify/` で始まり `.sh` で終わり、`$D/w` の下にそのファイルがある
  - covers: r3
  - title: --json の確かめられなかった一覧に、置かれなかった印と下書きの場所が入る

### Step 2: デーモンは数えずに 1 回だけ知らせ、仕分けを待つ
- [auto] s2-c1: リポジトリのルートで、daemon-auto-fix の s1-c1 の準備 A をする。ただし、commit の前に `$T/w/daihon/state/fix-queue.json` を `{"daihon":2,"entries":[{"scenario":"session-start","checks":[],"at":"2026-12-09T00:00:00+09:00","reason":"build"}]}` にし、`$T/s/auto-fix.json` を `{"runs_per_day":10,"run_time":"2m","poll":"1s"}` にする。s1-c1 と同じ偽の強いモデルを `$T/strong/fake-strong.sh` に作る。`kantoku auto-fix --enable --worker "cmd:sh $T/noop.sh" --max-retries 1` のあと、`FAKE_MODE=abspath SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/strong/fake-strong.sh" kantoku daemon start` を実行する。`.kantoku/notifications.jsonl` に `data.reason` が `script_unplaced` の行ができるまで（最大 90 秒、1 秒おき）待ち、さらに `sleep 5` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `kind` が `auto_fix` で `data.reason` が `script_unplaced` の行がちょうど 1 つあり、`data.scenario` が `session-start` で、その行に `session-start/s1-c3`・`確かめられなかった`・`再実行用スクリプトが置かれなかった`・`.kantoku/verify/` があって、`入れられずに終わった回` は無い。`data.reason` が `merge_blocked` か `scenario_stopped` の行は無い。`st.json` の `.auto_fix.repos[0].scenarios` で `session-start` の `failures` が `0`、`stopped` が `false`。`.auto_fix.runs_today` が `1`、`.auto_fix.stopped` が `null`。`jq -r 'select(.kind == "stuck" and .scenario == "session-start") | "\(.id) \(.summary) \(.detail // "")"' daihon/state/findings/*.json` がちょうど 1 行で、`再実行用スクリプトが置かれなかった`・`session-start/s1-c3`・`.kantoku/verify/`・`P=~/w`・`sakka consult --finding` があり、`someone` が無い
  - covers: r4, r5, r6
  - title: 置かれなかっただけの回は数えず、詰まりの発見を 1 つ置いて、そのシナリオを待たせる
- [auto] s2-c2: リポジトリのルートで、s2-c1 と同じ準備と流れで `script_unplaced` の行ができるまで待ち、`kantoku daemon status --json` の `.auto_fix.runs_today` が `1` のまま 10 秒たつのを見る。続けて s2-c1 と同じやり方で置かれた発見の id を取り、`printf -- '- \x60%s\x60 [declined]: 試し。チェックの文はこのままにする\n' "${id}" >> daihon/triage.md` のあと `git add -A daihon/triage.md && git -c user.name=t -c user.email=t@example.invalid commit -qm triage` を実行し、`.auto_fix.runs_today` が `2` になるまで（最大 90 秒、1 秒おき）待って、デーモンを止める → 仕分けるまでの 10 秒のあいだ `.auto_fix.runs_today` は `1` のまま。仕分けたあと `.auto_fix.runs_today` が `2` になる
  - covers: r6
  - title: 発見を仕分けると、そのシナリオがまた回る

### Step 3: 数え方の切り替えと、落ちたものが混ざった回
- [auto] s3-c1: リポジトリのルートで、s2-c1 と同じ準備をし、`$T/s/auto-fix.json` に `"count_unplaced":true` と `"same_reason_stop":false` を足して、s2-c1 と同じ `kantoku auto-fix --enable` と `kantoku daemon start` を実行する。`.kantoku/notifications.jsonl` に `kind` が `auto_fix` の行ができるまで（最大 90 秒、1 秒おき）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → 最初の `auto_fix` の行の `data.reason` が `merge_blocked` で、`data.scenario` が `session-start`、その行に `確かめられなかった` と `再実行用スクリプトが置かれなかった` がある。`data.reason` が `script_unplaced` の行は無い。`st.json` で `session-start` の `failures` が `1` 以上。`daihon/state/findings/` に、`kind` が `stuck` で `scenario` が `session-start` の発見は無い
  - covers: r8
  - title: 設定で数えるようにすると、今までどおり数え、言い方だけ分ける
- [auto] s3-c2: リポジトリのルートで、s2-c1 と同じ準備をし、`$T/s/auto-fix.json` に `"same_reason_stop":false` を足す。ただし、commit の前に script-keep-mark の s1-c1 と同じ `s2-c2` の行を `$T/w/daihon/scenarios/session-start.md` に足し、偽の強いモデルの本文の `FAKE_MODE` に `mixed` を足す: プロンプトに `チェック s2-c2:` があれば、fix-verify-pending の s1-c1 の `fail` と同じ本文と答え（`KANTOKU_VERIFY_RESULT: failed` と `KANTOKU_VERIFY_CAUSE: product`）、ほかは `abspath` と同じ本文。`FAKE_MODE=mixed` で s2-c1 と同じ `kantoku auto-fix --enable` と `kantoku daemon start` を実行し、`.kantoku/notifications.jsonl` に `kind` が `auto_fix` の行ができるまで（最大 90 秒、1 秒おき）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → 最初の `auto_fix` の行の `data.reason` が `merge_blocked` で、`data.scenario` が `session-start`。`data.reason` が `script_unplaced` の行は無い。`st.json` で `session-start` の `failures` が `1` 以上。`daihon/state/findings/` に、`kind` が `stuck` で `scenario` が `session-start` の発見は無い
  - covers: r7
  - title: 落ちたチェックが混ざった回は、今までどおり数える

### Step 4: README
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）に `count_unplaced` と `script_unplaced` がある。日本語の節に、置かれなかった回は既定で数えないことと、仕分けを待つことが書いてある。英語の節に `not counted`（大文字小文字は問わない）がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r9
  - title: README に、置かれなかった回の数え方と切り替えが書いてある

## メモ
- 2026-12-09: とりまとめ役の依頼で詳細を書いた。GitHub の Issue #82 の案 (c)。オーナーの言葉は概要に写した。
- **仮の答え（とりまとめ役の代理の答え。オーナーがあとで見直す）**: 前の回の聞きたかったこと「置かれなかったので確かめられなかった回を、デーモンの 3 回の数に入れるか」には、オーナーの今夜の決まり（2026-12-09「Sakka の質問: お勧めで進める。使い手に見える動きを決める質問も、今夜は仮にお勧めで進めてよい」）にもとづいて、とりまとめ役が「お勧めのとおり入れない。台本の側の詰まりとして 1 回だけ知らせる。覆しやすいよう、数に入れる・入れないを設定で切り替えられる作りにする（既定は入れない）」と答えた。本人の答えではない。r4〜r8 はこの仮の答えから書いた。覆すときは `count_unplaced` の既定を `true` にするか、r4〜r6 を外す。
- 調べ役の行の質問 2（調べ役の見立てで、3 回を待たずに止めるか）は、オーナーが調べ役の行を見てから決めるので、この行には入れていない。この行は、数え方と言い方の区別まで。同じ理由で 2 回めのときの言い方は stuck-same-reason。
- **「1 回だけ知らせる」の読み方**（Sakka の判断）: 置かれなかった回のあと、発見を仕分けるまでそのシナリオを選ばない（r6）ので、同じ理由の知らせが仕分けの前に重ならない。仕分けたあとにまた置かれなかったら、もう 1 回知らせて発見を置く（仕分けで台本を直したなら、たいてい起きない）。仕分けを待つ仕組みは fix-stop-on-script の「Sakka の仕分け待ち」と同じものを使う見込み（daemon-auto-fix の r4 で、デーモンはもうそのシナリオを選ばない）。ただし、開発役の報告ではないので、`[declined]` のあとにまた置かれなかったときもオーナーの判断待ちには回さない（r6）。
- **数えない回の条件**（r4・r7。Sakka の判断）: 担当のシナリオの通っていない自動のチェックが、置かれなかったものだけのとき。落ちているものや、強いモデルを使わずに残った検証待ちが混ざっていれば、製品の側の話もあるので今までどおり数える。開発役が台本の側と報告して止まった回（fix-stop-on-script）、時間の上限の回、デーモン全体を止める理由（`worker_failed`・`agent_limit`・`tool_stale`）は今までどおり。
- 直しが作業中のフォルダに残った回の持っていき方（daemon-auto-merge のブランチに残す・判断待ち）は変えない。数えないことと、発見を置くことだけが変わる。
- 知らせの理由の名前 `script_unplaced`、設定の名前 `count_unplaced`、`--json` の `unplaced`・`draft` は Sakka の案（チェックがキーと値で見るので決めた）。
- 名指ししない手打ちの `kantoku fix` では、発見を置かない（判定の言い分けと次の一手だけ。r1〜r3）。数えることと仕分けを待つことは、デーモンの話のため。
- 偽の強いモデルの `abspath` の本文は script-reject-keep-draft の s1-c1 のまま。script-path-retry のあとは、書き直しの上限まで書き直させてから置かれない。
- 直す前の道具では、s1-c1 は次の一手が「強いモデルを使える打ち方」なので落ちる。s1-c2 は `unplaced` が無いので落ちる。s2-c1 は `merge_blocked` で数えるので落ちる。s2-c2 は仕分けを待たずにまた回る（または `script_unplaced` が出ない）ので落ちる。s3-c1 は `count_unplaced` を読まないが今までどおり数えるので、本文の `再実行用スクリプトが置かれなかった` が無いことで落ちる。s3-c2 は今の振る舞いのままでも通る（直したあとも変わらないことの確かめで、直した証拠にはならない）。s4-c1 は README に書かれていないので落ちる。
- チェックの書き方は daemon-auto-fix のメモのとおり（状態のフォルダとデータベースを一時フォルダに向ける、launchd を使わない、スクリプトの終わりに `kantoku daemon stop` を打つ）。偽の強いモデルと偽の開発役で確かめ、本物のモデルは呼ばない。待つ所は「最大 n 秒、1 秒おき」で書いた。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の、修正ループの判定とデーモンの状態と知らせ）。先行調査は作らない。
- 2026-12-09（2 回目。とりまとめ役の依頼）: s1-c1 の「`session-start/s1-c3` と `落ち` を両方含む行は無い」が、前からある fix-verdict-all-auto の r2（判定の行に、通っていない自動のチェックの `<シナリオ>/<チェック>` が出る）とぶつかった。判定の行は、置かれなかったチェックを名前つきで「確かめられなかった」と言い、同じ行の別の文で「担当の session-start に落ちている auto のチェックはなく」と、ほかのチェックについて言う。そのチェックを「落ちた」とは言っていないのに、同じ行に並ぶので落ちた。チェックの見方が r1 より広かったので、台本の側の食い違い。
  - **直し方**（Sakka の判断。r1 の意味は変えていない）: 判定の行は `。` で区切った文ごとに見て、名前を含む文に `落ち`・`検証待ち` が無く `確かめられなかった` があることを見る。判定の行のほかの、名前を含む行は前と同じく `落ち` が無いことを見る。r1 の「検証待ちとも言わない」も見るよう、そのうち締めのそのチェックの所（`確かめられなかった` を含む行）に `検証待ち` が無いことも足した。見張りの途中の「検証待ちを確かめる」のような行は、締めのそのチェックの所ではないので見ない。
  - fix-verdict-all-auto の r2 と s1-c3 は変えていない（判定の行に名前が出る）。r1〜r3 の要件の文も変えていない。
  - 判定の行が 1 つの文で、名前と「落ちている…はなく」を `。` なしに続けて言う形にすると、この見方では落ちる。作る側は、置かれなかったチェックのことと、ほかに落ちているものが無いことを、別の文にする（今の作業中のフォルダの言い回しはそうなっている）。
- 2026-12-10（stuck-same-reason の s2-c2 を直したとき。とりまとめ役の依頼で、同じ形の揺れを直した）: s3-c1・s3-c2 は最初の `auto_fix` の行から `sleep 3` のあとに状態と発見を見る。stuck-same-reason で同じ理由の 2 回めにその場で止まるようになると、そのあいだに 2 回めが同じ理由で終わったとき、止まって（stuck-materials のあとは）詰まりの発見が置かれ、「発見は無い」が揺れる。2 つとも `"same_reason_stop":false` を足して、2 回めでは止まらないようにした。期待は変えていない。古い道具はこのキーを読まないので、直す前の道具でも結果は同じ。

## 変更の要約
- 2026-12-09: 置かれなかった回を判定と知らせで言い分け、デーモンは数えずに仕分けを待つ確認を書いた（数え方は仮の答え）
- 2026-12-09: 判定の行は名前を含む文だけを見て「落ちた」と言わないことを確かめる形にし、判定に名前を出す決まりとぶつからないようにした
- 2026-12-10: 数え方の切り替えの 2 つの確認で、同じ理由の 2 回めで止まらない設定にした
