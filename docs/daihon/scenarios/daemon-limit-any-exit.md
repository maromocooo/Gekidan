---
id: daemon-limit-any-exit
---

## 概要
デーモンは、開発役の CLI が 0 でない終了コードで終わったときだけ、残った出力に設定した文があるかを見て、使用量の上限で止まったと見分けている。終了コードが 0 のまま上限の文が出ると気づかずに次のシナリオへ進み、1 日の本数かシナリオごとの 3 回で止まるまで回し続ける。設定する文には既定も例も無く、空のままでは上限に当たっても「開発役の失敗」としか出ない（Issue #72 の穴 1 と 3）。
オーナーの言葉（12/8 昼）「デーモンを人が見ていない所で回すので、上限で正しく止まることは先に固めたいためです。」
この行では、デーモンが上限の文を、開発役の CLI がエラーとして出した文（worker-error-text で記録に残るもの）と標準エラーに、終了コードによらず当て、当たれば使用量の上限で止まるようにする。開発役がふつうの返事の中で上限の話を書いただけでは止まらない。上限の文には既定を持たせ、いま効いている文をデーモンの状況の表示と README で読めるようにする。既定の文は机の上の調べからの候補で、本物の CLI が自然に上限に当たったときの控え（行 cli-usage-limit）で合わせ直す。

## 要件
- r1: デーモンは、回した 1 本の試行のどれかで、開発役の CLI がエラーとして出した文（`attempts` の `worker_error_text`）か、試行のログの「## 標準エラー」の本文が、上限の文のどれかを含めば、開発役の終了コードによらず（0 でも）、理由 `agent_limit` でデーモン全体を止める。入れられずに終わった回には数えず、戻すのは今までどおり `kantoku auto-fix --resume`
- r2: 開発役の終了コードが 0 でない試行では、今までどおり、残した出力の全部（試行のログの「## 標準出力」から後ろ）にも上限の文を当て、当たれば `agent_limit`、当たらなければ `worker_failed` で止める（今までの見分けを狭めない）
- r3: 開発役の終了コードが 0 で、エラーとして出した文にも標準エラーにも上限の文が当たらない試行は、返事の文（「## 標準出力」）に上限の文が含まれていても、エラーとして出した文が上限でない文でも、止めずに今までどおりふつうの回として扱う
- r4: 上限の文は `auto-fix.json` の `agent_limit_patterns`。キーが無いときは既定の 6 つ（`hit your limit`・`hit your session limit`・`hit your weekly limit`・`hit your usage limit`・`usage limit reached`・`usage_limit_reached`）を使い、キーがあれば書いたとおりにする（空の配列なら、どの文にも当てない）。大文字と小文字を区別せず、文字列として含むかで当てる
- r5: 止まったときの `kantoku daemon status --json` の `.auto_fix.stopped.detail` と、`agent_limit` の知らせの行に、当たった上限の文と、開発役の終了コード（`終了コード <数>` の形）と、当たった文を含む出力の最後の数行が入る
- r6: `kantoku daemon status --json` の `.auto_fix.limits.agent_limit_patterns` が、いま効いている上限の文（キーが無ければ既定の 6 つ）になり、`.auto_fix.limits.agent_limit_patterns_source` が、既定なら `default`、設定に書いてあれば `config` になる。`--json` を付けない表示でも、`使用量の上限の文` の所に、効いている文と、既定か設定かが出る（効いている文が無ければ `なし`）
- r7: Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、既定の 6 つの文、書き換え方（キーを書くと既定を置き換え、空の配列 `[]` でどの文にも当てない）、終了コードが 0 でも CLI がエラーとして出した文か標準エラーに当たれば止まること、既定の文は机の上の調べからの候補で本物の CLI ではまだ確かめていないことが書いてある。英語の README のコードブロックの外にひらがなとカタカナを書かない

## ステップ

### Step 1: 終了コードによらず、エラーとして出した文で止まる
- [auto] s1-c1: リポジトリのルートで、次の準備（以下「準備 L」）をする。daemon-auto-fix の s1-c1 の準備 A をし（`$T/s/auto-fix.json` は準備 A のまま `{"runs_per_day":5,"run_time":"40s","poll":"1s"}` で、`agent_limit_patterns` のキーは無い）、worker-error-text の s1-c1 の準備 E と同じ偽の `claude` と `codex` を `$T/bin` に置いて、`export PATH="$T/bin:$PATH"` を足す（どれもデーモンを起こす前）。スクリプトの終わりには必ず `kantoku daemon stop` を打つ。準備 L のあと、`$T/claude.out` を worker-error-text の s1-c1 と同じ 3 行（3 行めは `is_error` が `true` で、`result` が `FAKE-ERR-41a: hit your session limit`）にし、`kantoku auto-fix --enable --worker claude --max-retries 1` と `kantoku daemon start` を実行する。`kantoku daemon status --json` を 1 秒おきに最大 40 秒見て `.auto_fix.stopped` が `null` でなくなるまで待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.stopped.reason` が `agent_limit` で、`.auto_fix.stopped.detail` に `hit your session limit`・`FAKE-ERR-41a`・`終了コード 0` がどれもある。`.auto_fix.repos[0].scenarios` で `session-handoff` の `failures` が `0`。`$T/calls` は 1 行のまま。`.kantoku/notifications.jsonl` に、`kind` が `auto_fix` で `data.reason` が `agent_limit` の行があり、その行に `FAKE-ERR-41a` がある。`data.reason` が `worker_failed` の行は無い
  - covers: r1, r4, r5
  - title: Claude Code が終了コード 0 でもエラーとして上限の文を返せば、既定の文で止まる
- [auto] s1-c2: リポジトリのルートで準備 L をし、`$T/s/auto-fix.json` の `runs_per_day` を `1` にする。`$T/claude.out` を worker-error-text の s1-c2 の `$T2` と同じ 3 行（3 行めは `is_error` が `false` で、`result` が `FAKE-OK-5d2: hit your session limit の話を README に書いた`）にし、`kantoku auto-fix --enable --worker claude --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 40 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.stopped` が `null`。`.kantoku/notifications.jsonl` に、`data.reason` が `merge_blocked` で `data.scenario` が `session-handoff` の行があり、`data.reason` が `agent_limit` の行と `worker_failed` の行は無い。`.auto_fix.repos[0].scenarios` で `session-handoff` の `failures` が `1`
  - covers: r3
  - title: 開発役が返事の中で上限の話を書いただけでは止まらない
- [auto] s1-c3: リポジトリのルートで準備 L をし、`$T/codex.out` を worker-error-text の s2-c1 と同じ 4 行（返事の文 `FAKE-MSG-8b3 途中まで直した` のあとに、`error` と `turn.failed` の行で `FAKE-CX-77e: hit your usage limit.`）にし、`$T/codex.exit` を `1` にする。`kantoku auto-fix --enable --worker codex --max-retries 1` と `kantoku daemon start` を実行し、`.auto_fix.stopped` が `null` でなくなるまで（最大 40 秒）待ち、`kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.stopped.reason` が `agent_limit`（`worker_failed` ではない）で、`.auto_fix.stopped.detail` に `FAKE-CX-77e` と `終了コード 1` がある。`session-handoff` の `failures` が `0`。`.kantoku/notifications.jsonl` に `data.reason` が `agent_limit` の行があり、その行に `FAKE-CX-77e` がある
  - covers: r1, r2, r5
  - title: Codex が返事のあとにエラーの行で上限の文を出しても、使用量の上限で止まる
- [auto] s1-c4: リポジトリのルートで準備 L をし、偽の開発役 `$T/se.sh`（`$T/calls` に 1 行足し、標準出力に `KANTOKU_SUMMARY: 何も変えていない` を、標準エラーに `FAKE-SE-3c9: Usage Limit Reached` を出して、終了コード 0 で終わる）を作る。`kantoku auto-fix --enable --worker "cmd:sh $T/se.sh" --max-retries 1` と `kantoku daemon start` を実行し、`.auto_fix.stopped` が `null` でなくなるまで（最大 40 秒）待ち、`kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.stopped.reason` が `agent_limit` で、`.auto_fix.stopped.detail` に `FAKE-SE-3c9` と `終了コード 0` がある。`session-handoff` の `failures` が `0`
  - covers: r1, r4
  - title: 終了コード 0 でも、標準エラーの上限の文で止まる（大文字と小文字は区別しない）

### Step 2: 上限の文の設定と表示
- [auto] s2-c1: リポジトリのルートで準備 L をし、`$T/s/auto-fix.json` を `{"runs_per_day":1,"run_time":"40s","poll":"1s","agent_limit_patterns":[]}` にする。`$T/claude.out` を s1-c1 と同じ 3 行にし、`kantoku auto-fix --enable --worker claude --max-retries 1` と `kantoku daemon start`（`SAMPLE_CLI_FULL` は付けない）を実行する。`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 40 秒）待ち、さらに `sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.stopped` が `null`。`jq -c '.auto_fix.limits.agent_limit_patterns' "$T/st.json"` が `[]` で、`.auto_fix.limits.agent_limit_patterns_source` が `config`。`.kantoku/notifications.jsonl` に `data.reason` が `agent_limit` の行は無く、`merge_blocked` で `data.scenario` が `session-handoff` の行がある
  - covers: r3, r4, r6
  - title: 上限の文を空の配列にすると、エラーとして返した上限の文でも止めない
- [auto] s2-c2: リポジトリのルートで準備 L をし、有効にせずに `kantoku daemon start` を実行して、`sleep 3` のあと `kantoku daemon status --json > "$T/st1.json"` と `kantoku daemon status > "$T/st1.txt"` を実行する。続けて `$T/s/auto-fix.json` を `{"runs_per_day":5,"run_time":"40s","poll":"1s","agent_limit_patterns":["FAKE-QUOTA-7c1"]}` に書き換え、`kantoku daemon status --json` を 1 秒おきに最大 10 秒見て `.auto_fix.limits.agent_limit_patterns_source` が `config` になるまで待ち、`kantoku daemon status --json > "$T/st2.json"` と `kantoku daemon status > "$T/st2.txt"` を実行して、デーモンを止める → `st1.json` の `.auto_fix.limits.agent_limit_patterns` はちょうど 6 つで、`hit your limit`・`hit your session limit`・`hit your weekly limit`・`hit your usage limit`・`usage limit reached`・`usage_limit_reached` がどれもあり、`.auto_fix.limits.agent_limit_patterns_source` が `default`。`st1.txt` に `使用量の上限の文` を含む行があり、その行に `既定` と `hit your usage limit` がある。`jq -c '.auto_fix.limits.agent_limit_patterns' "$T/st2.json"` が `["FAKE-QUOTA-7c1"]` で、source が `config`。`st2.txt` の `使用量の上限の文` を含む行に `設定` と `FAKE-QUOTA-7c1` があり、`hit your usage limit` は無い
  - covers: r4, r6
  - title: デーモンの状況の表示で、いま効いている上限の文と、既定か設定かが読める

### Step 3: README
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読み、daemon-auto-fix の s5-c1 と同じやり方で `kantoku auto-fix` を含む節を見る → どちらの節にも、`hit your limit`・`hit your session limit`・`hit your weekly limit`・`hit your usage limit`・`usage limit reached`・`usage_limit_reached`・`agent_limit_patterns`・`[]` がどれもインラインコードとして出ている。英語の節に `default` と `not yet verified` があり、日本語の節に `既定` と `まだ確かめていない` がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r7
  - title: README に、既定の上限の文と書き換え方と、本物ではまだ確かめていないことが書いてある

## メモ
- 2026-12-08（とりまとめ役の依頼。Issue #72）。オーナーの言葉は概要に写した 12/8 昼のもの（本人の言葉）。形は、とりまとめ役がオーナーに知らせた 3 行（返事はまだ無い。知らせるだけの決まり）と、とりまとめ役の読み（代理の答え。本人の言葉ではない）のとおり。
- **作る順**: worker-error-text → この行（after で縛った）。この行は `worker_error_text` を読むので、先に記録の欄が要る。tag `v0.2.0` のあとの直しで `dev` にためる。版の番号は上げない（とりまとめ役の依頼。台本の行にはしていない）。
- **比べる相手を CLI がエラーとして出した文と標準エラーに絞った理由**（オーナーに知らせた 1 行めのまま）: 開発役がふつうの返事の中で上限の話を書いただけでは止まらないようにするため。たとえば、この行そのものを作る修正ループの開発役は、返事に上限の文を書く見込み（s1-c2 がその場面）。
- **終了コードが 0 でないときの見分けは狭めない**（r2。代理の答え）: 今までどおり残した出力の全部に当てる。daemon-auto-fix の s3-c3（設定に文が無く、標準エラーに `network down 9f2`、終了コード 3 → `worker_failed`）と s3-c4（設定の文 `FAKE-QUOTA-7c1` が標準出力にあり、終了コード 1 → `agent_limit`）は、この行のあとも今の文のまま通る見込み（s3-c3 の文は既定の 6 つのどれも含まず、s3-c4 は設定にキーがあるので既定を使わない）。前からあるデーモンのチェックの偽の開発役（`fix.sh`・`noop.sh`・`slow.sh` など）の出力も、既定の 6 つのどれも含まない（Sakka が全部の詳細を、大文字と小文字を区別せずに既定の 6 つの言い回しで探し、この行と worker-error-text のほかには無いことを確かめた）。
- **既定の文**（r4）: 代理の答えの候補 6 つのまま。どれも机の上の調べからで、本物の CLI では見ていない。アポストロフィを含まない形にしたのは、まっすぐ `'` と曲がった `’` の違いで外れないようにするため（Codex のソースの文は曲がった形）。大文字と小文字を区別しないのは代理の答えのお勧め（Sakka もそれで仮に決めた。言い回しの頭が大文字かどうかが版で変わっても外れないように）。キーがあれば既定を混ぜずに書いたとおりにする（空の配列で見分けを切れるように。代理の答え）。
- **上限でないエラー**（r3 の後半）: 終了コードが 0 で、CLI がエラーとして出した文があるが上限の文に当たらないときは、今回は変えない（ふつうの回のまま。代理の答えのお勧め）。`worker_failed` で止めるようにするかは、聞きたかったことに出した。
- 状況の表示の `agent_limit_patterns_source` の名前と値は Sakka の案。`limits` が `null`（設定のファイルが無い・上限が書いていない）ときは、今までどおり `null` のまま（デーモンは回さないので、上限の文も要らない）。
- 手で打つ `kantoku fix` の判定は変えない（worker-error-text の r5 と s1-c2）。この行はデーモンの止める判断だけを変える。
- 開発役の呼び方（`claude -p …`・`codex exec …` の引数）は変えない（オーナーに知らせた 2 行め）。
- **リスクフラグ**（Sakka が条件に 1 つずつ当てた）: どれも立てない。デーモンの振る舞いは、記録に残ったエラーの文と標準エラーと設定した文で決まり、偽の CLI で確かめられる。本物の CLI が上限のときに何を出すかに頼る確かめは、`third-party-app` と先行調査の付いた行 cli-usage-limit のまま（依頼のとおり、この行は先行調査を待たない）。1 台の機械の中なので `multi-machine` でもない。上限はプロダクトが守る設定で、速さや容量の目標ではないので `numeric-target` も立てない。
- **cli-usage-limit と先行調査 cli-usage-limit-exit はそのまま残した**（依頼のとおり）。先行調査の合格条件 p1 は「0 でない終了コードで終わり」を求めるが、この行のあとは、0 で終わってもエラーとして出した文か標準エラーに上限の文があればデーモンは止まる。本物で 0 で終わったと分かったときに、先行調査を「条件つき可」と見るか、p1 を書き直すか（新しい id で）は、結果が出てから相談する（台本の相談のモード）。cli-usage-limit の after にこの行を足すかは、聞きたかったことに出した。
- 古い報告にある「終了コード 0 で、ふつうの返事として `You've hit your limit` を出す」形（版は不明）は、この行では止められない（返事の文には当てないため）。オーナーに知らせた 1 行めの範囲のとおりで、本物の控えが取れたら cli-usage-limit で扱う。
- チェックの書き方は daemon-auto-fix に合わせた（デーモンの状態のフォルダとデータベースを一時フォルダに向け、launchd を使わず、終わりに `kantoku daemon stop`。待つところは最大 n 秒、決まった長さの `sleep` は 5 秒まで。本物のモデルは呼ばない）。偽の `claude`・`codex` は worker-error-text の準備 E を使う。
- 直す前の道具では、s1-c1（理由が付かずにふつうの回になる）・s1-c3（`worker_failed`）・s1-c4（ふつうの回）・s2-c1（`agent_limit_patterns_source` が無い）・s2-c2（既定が無い）・s3-c1（README に既定の文が無い）は落ちる。s1-c2 は直す前でも通る（止まらないことの確かめなので、直したあとも止まらないことの証拠になる）。
- 前からあるチェックの文は変えていない。daemon-auto-fix の要件 r10 の文だけ、この行への行き先を書き足した（要件の文は定義のハッシュに入らないので、daemon-auto-fix の記録は古くならない）。
- 前提（after）: worker-error-text、daemon-auto-fix。

## 変更の要約
- 2026-12-08: 終了コード 0 でもエラーとして出した上限の文で止まり、既定の文が効く確かめを書いた
