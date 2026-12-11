---
id: daemon-parallel
---

## 概要
デーモンは、機械の全部のリポジトリを合わせて、修正ループを 1 本ずつ回す。1 本は 40 分ほどかかることがあり、順番待ちが何本もあると、夜のあいだに進む数が少ない。しかも、デーモンは登録したフォルダ（人も作業するフォルダ）そのもので回すので、回しているあいだに人が同じフォルダの dev に別の直しを入れると、締めの一覧に、人が入れた分の文書が開発役の変更として出た（2026-12-11、別のプロジェクト）。
オーナーの言葉（12/3）「修正ループを並列で回せるようにしたい。いまは 1 本ずつ順番なので、1 本 40 分でも進みが遅い」。（12/11）「枝がぶつかる件（#89）の直しと、文書だけの直しを聞かずに入れる行を、先に入れてください。入ったら、別のプロジェクトでも、2〜3 本を並べて回してください。」「1 日の本数の上限（16）は、足りなければ上げます。」12/6 にデーモンは並列にしないと決めていた（Q37）が、この言葉で変わった。
この行では、デーモンが、互いに待ち合わない行の修正ループを、機械に 1 つの設定で決めた本数まで同時に回す。回すのは、行ごとに dev の先頭から切った別の作業場所で、登録したフォルダには触らない。直しを dev に入れるのは 1 本ずつで、入れ方とぶつかったときの扱いは auto-fix-branches-merge のとおり。1 日の本数の上限、1 本あたりの時間、使用量の上限での止まり方は今までどおりで、止まるときは回している全部が止まる。開発役を作業フォルダの中に閉じ込める設定（worker-confine-project）は、行ごとの作業場所に合わせて効く。

## 要件
- r1: 機械に 1 つの設定ファイル `<デーモンの状態のフォルダ>/auto-fix.json` の `parallel`（1 以上の整数）で、同時に回す修正ループの本数の上限（機械の全部のリポジトリを合わせて）を決める。無いときは 1（今までどおり 1 本ずつ）。整数でない・1 より小さい値は 1 と同じに扱う。書き換えたら、デーモンを起こし直さなくても、次に見るときから効く
- r2: デーモンは、上限まで、今までと同じ選ぶ順で次の 1 本を始める。ただし、いま回している行と、判断待ちの行（auto-fix-branches-merge の r5）のどれかと、台本の一覧の `after` で直につながっている行（どちらの向きでも）は、そのあいだ始めない。同じ行は 2 本同時に回さない
- r3: 作業中のブランチが `dev` で、サブモジュールの無いリポジトリでは、上限が 1 のときも含めて、修正ループを登録したフォルダではなく、その行のための作業場所（git の worktree）で回す。作業場所は、回し始めた時点の `dev` の先頭（以下「元」）から切ったブランチ `auto-fix/<シナリオ>`（名前があれば `-2` などを足す。daemon-auto-merge の r6）にし、登録したフォルダの作業中のファイル・`HEAD`・索引には、回しているあいだ触らない。回し終えたら、直しの扱い（`dev` に入れる・ブランチに残す・判断待ち）は今までどおりで、`dev` に入れるのは登録したフォルダで 1 本ずつ、auto-fix-branches-merge の r1〜r3 のとおり。作業場所は回し終えたら消し（`git worktree list` が登録したフォルダの 1 行に戻る）、ブランチは残す。知らせは、今までどおり登録したフォルダの `.kantoku/notifications.jsonl` に書く
- r4: 作業中のブランチが `dev` でないリポジトリと、サブモジュールのあるリポジトリでは、今までどおり登録したフォルダで回し、そのリポジトリで同時に回すのは 1 本だけ（daemon-auto-merge の r8 のとおり git を書き換えず、`fix_left` で待つ）
- r5: 回しているあいだに `dev` が動いても（人が登録したフォルダで commit や merge をした、ほかの行の直しが入った）、その回の締めの一覧と判定は、元から作業場所への変更だけで決まり、人やほかの行が入れた分は開発役の変更として出ない。`dev` に入れたときと、ブランチに残したときの知らせに、`data.base`（元の commit の id）と `data.dev_moved`（回し始めたあとに `dev` が動いたか）が入る
- r6: 1 日の本数（`runs_per_day`）は、始めた本数を今までどおり数え、上限に来たら新しく始めず、回している回は最後まで回す。1 本あたりの時間（`run_time`）は回ごとに数え、超えた回だけを止める（daemon-auto-fix の r7・r8）
- r7: デーモン全体を止める理由（`worker_failed`・`agent_limit`・`tool_stale`）が 1 本で起きたら、今までどおりデーモン全体を止め（`kantoku auto-fix --resume` まで回さない）、ほかに回している回も、`kantoku daemon stop` で止めたときと同じく、子のプロセスを残さずに止める。止めた回は入れられずに終わった回に数えず、その行は順番待ちに残る。作業場所は消し、ブランチに何も残さない
- r8: そのリポジトリで 1 本以上回しているあいだ、`.kantoku/auto-fix-running.json` があり、今までのキー（`pid`・`scenario`・`started_at`・`ends_by`）には一番早く始めた回のものが入り、`runs` に回している回ごとの `pid`・`scenario`・`started_at`・`ends_by` がある。全部回し終えたら消える（Sakka と入口が、回しているかを今までどおり読めるように）
- r9: `kantoku daemon status --json` の `.auto_fix.limits.parallel` に効いている本数があり、`.auto_fix.repos[]` に `runs`（回している回ごとに `scenario`・`started_at`・`ends_by`・`worktree`〔作業場所の場所。登録したフォルダで回しているときは `null`〕・`base`）がある。`running` には今までどおり一番早く始めた回が入る（無ければ `null`）。人が読む `kantoku daemon status` に、同時に回す本数と、回している回ごとのシナリオが出る
- r10: プロジェクトの `.daihon.toml` の `[confine]` の `mode` が `off` でないとき、作業場所で回す開発役の閉じ込め（worker-confine-project）は、その作業場所を作業フォルダとして付ける（`--add-dir` も、`files+shell` の設定の読める・書ける一覧も、登録したフォルダではなく作業場所）。`files+shell` では、作業場所から `git status` などが打てるように、リポジトリの git のフォルダ（`git rev-parse --git-common-dir`）を読める一覧に足す（書ける一覧には足さない）
- r11: Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、`parallel`（既定 1、機械の全部のリポジトリを合わせた本数）、行ごとの作業場所で回すことと、登録したフォルダには触らないこと、`after` でつながった行は同時に回さないこと、`dev` に入れるのは 1 本ずつであること、1 日の本数と使用量の上限の数え方・止まり方、`auto-fix-running.json` の `runs`、`kantoku daemon status` の `runs`、`dev` でないリポジトリとサブモジュールのあるリポジトリでは今までどおり 1 本ずつ登録したフォルダで回すこと、閉じ込めが作業場所に付くことが書いてある。英語の README のコードブロックの外にひらがなとカタカナを書かない
- r12: 作る側への決まり: Kantoku の 2f6e6a0（2026-12-11 の Gekidan の `dev` が指す commit）にあったテストのコード（`tests/` の下のファイル、`#[cfg(test)]` の `mod` の中、`#[test]` の関数の中）の行を、消さない・書き換えない。前からあるテストが通らなくなる作りになりそうなら、書き換えずに止まって、テストの名前を作業の報告に書く

## ステップ

### Step 1: 待ち合わない 2 本が、別々の作業場所で同時に回る
- [auto] s1-c1: リポジトリのルートで、daemon-auto-merge の s1-c1 の準備 B をする（fix-verdict-all-auto の準備 H で `session-handoff/s1-c1` を除くことを含む）。ただし commit の前に、写しの一覧 `daihon/scenarios.md` の `### セッション` の行の直後に ``- `archive-note` [P2] @solo-dev: 片づけたセッションにひとことを残す``（補助行は無し）を足し、詳細 `daihon/scenarios/archive-note.md`（`## 概要` に 1 行、`## 要件` に `r1` を 1 つ、`## ステップ` に `r1` を覆う `[auto]` のチェック 1 つ。形式チェックが通るもの）を書き、`daihon/state/fix-queue.json` の `entries` の末尾に `{"scenario":"archive-note","checks":[],"at":"2026-12-06T00:01:00+09:00","reason":"build"}` を足す（以下「準備 P」）。偽の開発役 `$T/slow.sh` を作る（`$T/calls` に `start <date +%s の値> <pwd -P の値>` の 1 行を足し、`sleep 8` をし、`touch "fixed-$$.txt"` をして、`$T/calls` に `end <date +%s の値> <pwd -P の値>` の 1 行を足し、`KANTOKU_SUMMARY: 直した` を出す）。偽の強いモデル `$T/strong/fake-strong.sh` を、fix-verify-pending の s1-c1 と同じやり方で作り、本文と答えはいつもその `fail` のもの（本文 `set -euo pipefail; echo 'NG: まだ作っていない'; exit 1`、答え `KANTOKU_VERIFY_RESULT: failed` と `KANTOKU_VERIFY_CAUSE: product`）にする（以下「s1-c1 の偽の強いモデル」。検証待ちのチェックだけの行でも、デーモンが打つ `kantoku fix --scenario` が確かめて落ちたとし、開発役を呼ぶようにするため。fix-unplaced-not-failed の s3-c2 と同じ形）。`$T/s/auto-fix.json` を `{"runs_per_day":5,"run_time":"60s","poll":"1s","parallel":2}` にする。`H0=$(git -C "$T/w" rev-parse HEAD)` を控え、`kantoku auto-fix --enable --worker "cmd:sh $T/slow.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/strong/fake-strong.sh" kantoku daemon start` を実行する。`.auto_fix.repos[0].runs` の長さが 2 になるまで（最大 20 秒）待って、`kantoku daemon status --json > "$T/st1.json"`、`cp "$T/w/.kantoku/auto-fix-running.json" "$T/run.json"`、`git -C "$T/w" status --porcelain > "$T/g1.txt"`、`git -C "$T/w" rev-parse HEAD > "$T/h1.txt"` を実行する。続けて `$T/calls` の `end` の行が 2 つになり、`.auto_fix.repos[0].runs` が空になるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st2.json"` と `git -C "$T/w" worktree list > "$T/wt.txt"` を実行して、デーモンを止める → `$T/calls` の `start` の行が 2 つで、2 つの道（`pwd -P` の値）は互いに違い、どちらも `cd "$T/w" && pwd -P` と違う。2 つめの `start` の時刻が、1 つめの `end` の時刻より前（同時に回った）。`st1.json` の `.auto_fix.limits.parallel` が `2`、`.auto_fix.repos[0].runs` の `scenario` を並べると `archive-note` と `session-handoff`（順は問わない）で、どちらの `worktree` も `null` でない。`run.json` の `.runs` の長さが 2 で、`.scenario` が 2 つのどちらか。`g1.txt` に `.kantoku/` で始まらない行が無く、`h1.txt` が `H0` と同じ（回しているあいだ登録したフォルダは変わらない）。`st2.json` の `.auto_fix.runs_today` が `2`。`wt.txt` が 1 行。`git rev-parse --verify -q auto-fix/archive-note` が成功する。`.kantoku/notifications.jsonl` に `archive-note` を含む行と `session-handoff` を含む行がある
  - covers: r1, r2, r3, r8, r9
  - title: 待ち合わない 2 本が、別々の作業場所で同時に回り、登録したフォルダは変わらない
- [auto] s1-c2: リポジトリのルートで準備 P と s1-c1 の偽の開発役と s1-c1 の偽の強いモデルをし、`$T/s/auto-fix.json` を `{"runs_per_day":5,"run_time":"60s","poll":"1s"}`（`parallel` 無し）にして、s1-c1 と同じく有効にして（偽の強いモデルを付けて）起こし、`$T/calls` の `end` の行が 2 つになるまで（最大 90 秒）待って、デーモンを止める → `$T/calls` の `start` の行が 2 つで、2 つめの `start` の時刻が 1 つめの `end` の時刻と同じかあと（1 本ずつ回った）。2 つの `start` の道は、どちらも `cd "$T/w" && pwd -P` と違う（上限が 1 でも作業場所で回る）
  - covers: r1, r3
  - title: 本数を決めなければ今までどおり 1 本ずつで、それでも作業場所で回る
- [auto] s1-c3: リポジトリのルートで準備 P をする。ただし `archive-note` の代わりに ``- `handoff-note` [P2] @solo-dev: 引き継ぎにひとことを添える``（補助行 `  - after: session-handoff`）を足し、詳細と順番待ちの項目も `handoff-note` の名前で同じ形にする。s1-c1 の偽の開発役と s1-c1 の偽の強いモデルと設定（`"parallel":2`）で、s1-c1 と同じく有効にして（偽の強いモデルを付けて）起こし、`$T/calls` の `end` の行が 2 つになるまで（最大 90 秒）待って、デーモンを止める → `$T/calls` の `start` の行が 2 つで、2 つめの `start` の時刻が 1 つめの `end` の時刻と同じかあと（`after` でつながった行は同時に回らない）
  - covers: r2
  - title: after でつながった行は、本数に空きがあっても同時に回らない

### Step 2: 回しているあいだに dev が動いても、人の変更は開発役の変更に出ない
- [auto] s2-c1: リポジトリのルートで、daemon-auto-merge の s1-c1 の準備 B（準備 H を含む）と、s1-c1 の偽の開発役 `$T/slow.sh` を作り、`B=$(git -C "$T/w" rev-parse dev)` を控える。`kantoku auto-fix --enable --worker "cmd:sh $T/slow.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`$T/calls` に `start` の行ができるまで（最大 20 秒）待ってから、`$T/w` で `echo other > other.txt && git add other.txt && git commit -qm other` を打つ（人が登録したフォルダで dev に入れた、に見立てる）。`.auto_fix.repos[0].last.outcome` が空でなくなるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.repos[0].last.outcome` が `merged` で、`.auto_fix.repos[0].decisions` が空。`git log -1 --format=%P dev` に親が 2 つあり、`git ls-tree -r --name-only dev` に `other.txt` と、`fixed-` で始まる `.txt` のファイルがある。`.kantoku/notifications.jsonl` の、`data.reason` が `merged` で `session-handoff` を含む行の `data.base` が `B` で、`data.dev_moved` が `true`。その行にも判断待ちの発見にも `other.txt` が無い
  - covers: r3, r5
  - title: 回しているあいだに人が dev に入れても、人の変更は開発役の変更に出ず、直しは入る

### Step 3: 上限と止まり方
- [auto] s3-c1: リポジトリのルートで準備 P をし、偽の開発役 `$T/lim.sh` を作る（`mkdir "$T/first" 2>/dev/null` が通った 1 回めは、`$T/calls` に `start` の行を足し、`sleep 30` をして、`end` の行を足し、`KANTOKU_SUMMARY: 直した` を出す。通らなかった 2 回めからは、`$T/calls` に `start` の行を足し、標準エラーに `You've hit your usage limit` を出して終了コード 1 で終わる）。s1-c1 の偽の強いモデルを作る。`$T/s/auto-fix.json` を `{"runs_per_day":5,"run_time":"60s","poll":"1s","parallel":2}` にし、`kantoku auto-fix --enable --worker "cmd:sh $T/lim.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/strong/fake-strong.sh" kantoku daemon start` を実行する。`.auto_fix.stopped.reason` が空でなくなるまで（最大 20 秒）待ち、続けて `.auto_fix.repos[0].runs` が空になるまで（最大 10 秒）待って、`sleep 2` のあと `kantoku daemon status --json > "$T/st.json"` と `git -C "$T/w" worktree list > "$T/wt.txt"` を実行し、デーモンを止める → `.auto_fix.stopped.reason` は 20 秒のうちに `agent_limit` になり、そのあと 10 秒のうちに `runs` が空になる。`$T/calls` の `start` の行が 2 つで、`end` の行が無い（1 回めも止められた）。`st.json` の `.auto_fix.repos[0].scenarios` のどれも `failures` が `0`。`kantoku fix --queue --json` に `session-handoff` と `archive-note` の項目がある。`wt.txt` が 1 行
  - covers: r7
  - title: 使用量の上限で止まるときは、同時に回している回も止まり、数えずに順番待ちに残る
- [auto] s3-c2: リポジトリのルートで準備 P と s1-c1 の偽の開発役をし、`$T/s/auto-fix.json` を `{"runs_per_day":1,"run_time":"60s","poll":"1s","parallel":2}` にして、s1-c1 と同じく有効にして起こし、`.auto_fix.repos[0].reason` が `daily_limit` になるまで（最大 60 秒）待って、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `$T/calls` の `start` の行がちょうど 1 つ。`st.json` の `.auto_fix.runs_today` が `1`
  - covers: r6
  - title: 1 日の本数は、同時に回しても始めた本数で数える
- [auto] s3-c3: リポジトリのルートで準備 P をする。ただし `git init -q -b dev` を `git init -q -b main` にする（作業中のブランチが `dev` でないリポジトリ）。s1-c1 の偽の開発役と設定（`"parallel":2`）で、s1-c1 と同じく有効にして起こし、`.auto_fix.repos[0].reason` が `fix_left` になるまで（最大 60 秒）待ち、`sleep 3` のあと、デーモンを止める → `$T/calls` の `start` の行がちょうど 1 つで、その道が `cd "$T/w" && pwd -P` と同じ（登録したフォルダで回った）。`git -C "$T/w" worktree list` が 1 行。`git branch --list 'auto-fix/*'` の出力が空
  - covers: r4
  - title: dev でないリポジトリでは、本数に空きがあっても今までどおり 1 本を登録したフォルダで回す

### Step 4: 閉じ込めは作業場所に付く
- [auto] s4-c1: リポジトリのルートで準備 P をする。ただし commit の前に、写しの `.daihon.toml` の末尾に `[confine]` と `mode = "files"` の 2 行を足し、`fix-queue.json` を `session-handoff` の項目だけにする。偽の `claude` を `$T/bin/claude` に置き（worker-confine-project の s1-c1 の偽の `claude` と同じ形で、加えて、呼ばれるたびに `pwd -P` の値を `$T/claude-pwd` に 1 行足し、引数を 1 つずつ 1 行で `$T/claude-args` に書く）、`PATH="$T/bin:$PATH"` にして、`kantoku auto-fix --enable --worker claude --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`.auto_fix.repos[0].last.outcome` が空でなくなるまで（最大 60 秒）待って、デーモンを止める → `$T/claude-pwd` の最初の行が `cd "$T/w" && pwd -P` と違う。`$T/claude-args` の `--add-dir` のすぐ次の行のうち 1 つが、`$T/claude-pwd` の最初の行と（`pwd -P` で解いて）同じで、`cd "$T/w" && pwd -P` と同じ行は無い
  - covers: r10
  - title: 閉じ込めの作業フォルダは、登録したフォルダでなく作業場所になる

### Step 5: README と、前からあるテスト
- [auto] s5-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読み、`Kantoku/README.md` のコードブロックの外の行に `grep -nP '[\x{3040}-\x{30FF}]'` を当てる → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）があり、その節に `parallel`・`worktree`・`runs`・`auto-fix-running.json`・`after`・`[confine]` がある。日本語の節に、既定は 1 本ずつであること、行ごとの作業場所で回し登録したフォルダには触らないこと、`after` でつながった行は同時に回さないこと、`dev` に入れるのは 1 本ずつであること、使用量の上限で止まるときはほかの回も止まり数えないこと、`dev` でないリポジトリとサブモジュールのあるリポジトリでは今までどおりであることが書いてあり、英語の節にも同じことが英語で書いてある。grep は 1 行も出さない
  - covers: r11
  - title: README で、並べて回す設定と、作業場所・止まり方が読める
- [auto] s5-c2: リポジトリのルートで、`git -C Kantoku diff 2f6e6a0 -- crates` のうち、テストのコードの行（`tests/` の下の `.rs` のファイルの行と、ほかの `.rs` のファイルの `#[cfg(test)]` の付いた `mod` の中の行と `#[test]` の付いた関数の中の行。消えた行がどれに当たるかは 2f6e6a0 のファイルで決める）だけを読み、2f6e6a0 の `Kantoku/crates` の各ファイルの `#[test]` の付いた関数の名前と、今のそれを比べる → 2f6e6a0 にあったテストの名前が全部今も残っている。テストのコードで消えた・書き換わった行が無い。差分に `#[ignore]` を足した行が無い
  - covers: r12
  - title: 前からある Kantoku のテストは、消えず、書き換わっていない

## メモ
- **頼み**（2026-12-11 の夜。とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの。代理の答えではない）: デーモンが修正ループを並べて回す行を、詳細つきで書く。同時に回す数は設定で（オーナーは 2〜3 本）、1 日の本数の上限は今までどおり数え、使用量の上限に当たったときの止まり方は今までどおり。
- **fix-in-parallel とは別の行にした**（Sakka の判断）: fix-in-parallel は、とりまとめ役が起こす修正ループと Gekidan 自身の台本（サブモジュールあり、`~/Gekidan` の置き場所の前提を外す own-script-anywhere の上に乗る）の並列で、12/4 の答え（直す見込みの場所を順番待ちの項目に書く、など）もそこに残っている。デーモンは、サブモジュールのあるリポジトリでは git を書き換えない（r4）ので、この行はサブモジュールの無いリポジトリ（別のプロジェクトの形）だけで並べる。Gekidan 自身の台本は own-script-anywhere を待たずにこの行を作れる。fix-in-parallel の行と要件の案は消していない。
- **12/6 の Q37（デーモンは並列にしない）**: 今回のオーナーの言葉で変わった。既定は 1 のままなので、設定を書かなければ今までどおり（Sakka の判断。仮決めを覆しやすくするため）。オーナーが言った「2〜3 本」は、機械の `auto-fix.json` に書く値で、この行の既定にはしない。
- **事実**（Sakka が Kantoku のコードを読んで確かめたもの）: デーモンは、登録したフォルダで `kantoku fix --root <フォルダ> --scenario <行> --yes --json` を回し、回し終えたあとに、変わったファイルを `dev` の先頭から切ったブランチに commit してから、作業中のフォルダを `dev` の先頭に戻す。回し始めたあとに `HEAD` が動くと、開発役が動かしたものとして扱い（人の commit と見分けない）、締めの一覧の「git の動き」に出して判断待ちにする。1 日の本数は、1 本を始めるときに数える。`1 日の本数の上限（16）` は、コードの既定ではなく、オーナーの機械の `auto-fix.json` の値（コードに `runs_per_day` の既定は無い）。
- **どの行を同時に回すか**（r2。Sakka の判断）: fix-in-parallel のメモにある「直す見込みの場所が重ならない組だけ」は、デーモンには見込みを書く役がいないので入れず、`after` で直につながっていないことだけで選ぶ。2026-12-04 のオーナーの言葉「見込みは無駄なループを減らすための目安で、本当の守りは、あとから入るほうは先に入った分を取り込んでから台本全体を見張り直す」に合わせ、本当の守りは auto-fix-branches-merge の r1〜r3（入れたあとの中身で見張り直す、ぶつかったら作り直し）にした。同じ所を直す 2 本が同時に回ると、あとのほうがぶつかって作り直しになる（使用量の無駄が出うる）。
- **作業場所**（r3）: 上限が 1 のときも作業場所で回す（12/11 の別のプロジェクトの、回しているあいだに人が dev に入れた件を、並べなくても直すため。聞きたかったこと Q-6）。作業場所の置き場は作る側に任せる（登録したフォルダの追跡するファイルの中に置かない、回し終えたら消す、の 2 つだけを決めた）。`dirty`（始める前に登録したフォルダに commit していない変更があれば待つ）と、Sakka が書いているあいだ待つのは、今までどおり登録したフォルダで見る（`dev` に入れるのが登録したフォルダのため）。
- **開発役の commit**（r10）: 閉じ込めたとき、git のフォルダは読めるが書けないので、作業場所で開発役が commit しようとすると断られる。開発役は commit しない決まりなので、それでよいとした（Sakka の判断）。閉じ込めないときは、開発役の commit は作業場所のブランチに入り、今までどおり「git の動き」として締めの一覧に出る。
- **人の記録と状態**: 人（ページのボタン・`daihon check`・承認）は、今までどおり登録したフォルダの台本に書く。作業場所の見張りの結果は、ブランチを `dev` に入れるとき auto-fix-branches-merge の r1 の決まりで取り込み、両方が変えた状態のファイルは `dev` の側（人の記録のある側）を取って見張り直すので、人の記録は消えない。
- **確かめ方**: どのチェックも daemon-auto-fix・daemon-auto-merge と同じ形（デーモンの状態のフォルダとデータベースを一時フォルダに、launchd は使わない、終わりに必ず `kantoku daemon stop`、待つ所は「最大 n 秒、1 秒おきに見る」、決まった長さの `sleep` は 5 秒まで。偽の開発役の中の `sleep` は除く）。偽の開発役は、作業場所の違いを `pwd -P` で、同時に回ったかを始めと終わりの時刻で書き残す。同時に回せる 2 本の行が見本に無いので、写しの一覧に、`after` の無い行 `archive-note`（s1-c1）か、`session-handoff` を待つ行 `handoff-note`（s1-c3）を足す（一時フォルダの写しの中の試験の準備で、見本の原本は変えない）。`archive-note`・`handoff-note` は検証待ちのチェックだけの行なので、強いモデルが使えないと、デーモンが打つ `kantoku fix --scenario` は確かめず開発役も呼ばない（fix-verify-pending の r4）。そこで、s1-c1・s1-c2・s1-c3・s3-c1 は、いつも「落ちた」と答える偽の強いモデルを付けて起こし、確かめて落ちた行として開発役を呼ばせる（fix-unplaced-not-failed の s3-c2 と同じ形）。そのあとも置いたスクリプトが落ちるので「merge しない」で終わり、ブランチに残る（同時に回ったかには関わらない）。`session-handoff` は準備 H のあと自動のチェックが全部スクリプトで確かめられるので、偽の強いモデルは呼ばれない見込み。s3-c2・s3-c3 は文を変えていない（強いモデルが無くても先に回る `session-handoff` だけで見ることが決まるため。今ある再実行用スクリプトはそのまま使える）。
- **2026-12-12 の詰まり**（発見 f-20261212-daemon-parallel-stuck-1。とりまとめ役の依頼。事実だけ）: 最初の見張りで s1-c3 も「start の行が 2 つでない（1 個）」で落ちた。開発役が「台本の側」と報告した中身（`KANTOKU_STRONG_MODEL=none` だと検証待ちだけの行で開発役が呼ばれない）は fix-verify-pending の r4 のとおりで、台本の側と仕分けた。見ることは変えず、準備に偽の強いモデルを足した（Sakka の判断）。偽の強いモデルで 4 つとも通るという開発役の確かめは、とりまとめ役も Sakka も回していない。
- **直す前のコードで落ちるか**（オーナーの決まり）: s1-c1 は、直す前は 1 本ずつ登録したフォルダで回る（`runs` も `parallel` も無い）ので落ちる。s1-c2 は、直す前は登録したフォルダで回るので落ちる（1 本ずつであることは直す前でも通る）。s1-c3 は**守りのチェック**のままにした。偽の強いモデルを付けた形では、直す前は 1 本ずつ登録したフォルダで回り、`session-handoff` のあとに `handoff-note` でも開発役が呼ばれるので、2 つの `start` が重ならずに通る見込み（12/12 の最初の見張りで落ちたのは、強いモデルが無くて `handoff-note` で開発役が呼ばれなかったため）。s2-c1 は、直す前は人の commit が「git の動き」に出て判断待ちになるので落ちる。s3-c1 は、直す前は 1 本ずつで、1 回めの `sleep 30` のあいだ止まりが来ないので 20 秒の待ちで落ちる。s3-c2 と s3-c3 は**守りのチェック**で、直す前でも通る。s4-c1 は、直す前は登録したフォルダで回るので落ちる。s5-c1 は、直す前の README に語が無いので落ちる。s5-c2 は**守りのチェック**で、直す前でも通る。
- **リスクフラグ**（Sakka が条件に 1 つずつ当てた）: どれにも当たらない（1 台の機械の中で回す。git の worktree に頼るのは watch-while-editing と同じく `third-party-app` に数えない。変更を 1 本ずつ取り込んで確かめ直す形には merge queue などの前例がある。同時に回す数は設定で、速さの目標ではないので `numeric-target` も立てない）。先行調査は作らない。
- **作る順**: auto-fix-branches-merge のあと（after で縛った。入れ方の決まりの上に乗せるため）。worker-confine-project（通った）にも after で縛った（閉じ込めを作業場所に合わせるため）。
- 別のプロジェクトの中身（製品、行の名前、ファイルの名前）は書いていない。

## 変更の要約
- 2026-12-12: デーモンが待ち合わない行を作業場所で並べて回し、止まるときは全部止まる確かめを書いた
- 2026-12-12: 足した行でも開発役が呼ばれるよう、4 つの確かめに偽の強いモデルを足した
