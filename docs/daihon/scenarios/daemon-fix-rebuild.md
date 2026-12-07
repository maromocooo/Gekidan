---
id: daemon-fix-rebuild
---

## 概要
修正ループの締めで道具が「いまのソースと違う」と出ると、判定は「merge しない」になる。Kantoku 自身を直すシナリオでは毎回そうなり、いまはとりまとめ役が道具を作り直して判定を出し直している。daemon-auto-fix だけの時点では、デーモンはここでデーモン全体を止め、人が作り直して戻すのを待つ。
オーナーの答え（Q15）で、道具が違うと出たら、デーモンが 1 回だけ作り直して判定を出し直す。作り直しのコマンドはプロジェクトの設定ファイルに書き、そのファイルは開発役が変えたらその回を入れない、守るファイルにする。
あわせて、デーモン自身の実行ファイルが新しくなったときは、回していない合間に新しい実行ファイルで起き直し、古いデーモンのまま回し続けないようにする。

## 要件
- r1: リポジトリのルートの `.kantoku-guard.json` に、作り直しのコマンド `rebuild`（文字列。リポジトリのルートで `sh -c` で実行する）を書ける。今の `original_dirs` はそのまま使える
- r2: デーモンが回した 1 本が、道具がいまのソースと違うことで「merge しない」になり、台本全体を見張り直さずに終わったとき（`rechecked` が `false` で、`tools` に `different` がある）、`rebuild` があれば 1 回だけ実行し、開発役を呼ばずに、同じシナリオの判定だけを出し直す（台本全体の見張り直しを含む）。出し直した判定から先は daemon-auto-fix のとおり
- r3: 作り直しのコマンドが 0 でない終了コードで終わったとき、作り直したあとも道具が違うとき、`rebuild` が無いときは、daemon-auto-fix のとおりデーモン全体を `tool_stale` で止める。`stopped.detail` と知らせに、違う道具の名前と、作り直しを試したかと、作り直しの出力の最後の数行が入る。入れられずに終わった回には数えない
- r4: 作り直して判定を出し直したことが、`kantoku daemon status --json` の `.auto_fix.repos[].last.rebuilt`（`true`／`false`）と、その回の知らせに出る
- r5: `.kantoku-guard.json` は守るファイル。開発役が変えた試行は、台本や原本の場所を変えたときと同じく失格になり、判定は「merge しない」で、判定の行に `.kantoku-guard.json` が出る。デーモンから回したときも、`kantoku fix` を手で打ったときも同じ
- r6: 動いているデーモンを起こしたあとで、デーモンの実行ファイルが新しくなっていたら、デーモンは修正ループを回していない合間に、新しい実行ファイルで起き直す。有効なリポジトリ、上限、入れられずに終わった回の数、止まりは、起き直したあとも同じ
- r7: Kantoku の README（英語と日本語）に、`.kantoku-guard.json` の `rebuild` と、デーモンが道具が違うと出たら 1 回だけ作り直して判定を出し直すこと、そのファイルは開発役が変えられない守るファイルであることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 1 回だけ作り直して判定を出し直す
- [auto] s1-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、daemon-auto-fix の s1-c1 の準備 A をする。ただし commit の前に、`$T/w/tools/daihon-src/lib.rs`（1 行）と、`$T/w/.kantoku-guard.json`（`{"original_dirs":[],"rebuild":"touch <$T の場所>/rebuilt; echo rebuilt-ok"}`）を足しておく。偽の `daihon` を `$T/bin` に置く（引数が `build-info --json` なら、`source` が `$T/w/tools/daihon-src` の実体の場所で、`$T/rebuilt` があれば `source_check` が `same`、無ければ `different` の、fix-tool-fresh の s2-c1 と同じ形の JSON を出す。ほかの引数では終了コード 2）。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 PATH="$T/bin:$PATH" kantoku daemon start` を実行し、`.auto_fix.repos[0].state` が `waiting` になるか `.auto_fix.stopped` が `null` でなくなるまで（最大 40 秒）待って、`kantoku daemon status --json > "$T/st.json"` を実行し、デーモンを止める → `$T/rebuilt` がある。`$T/calls` はちょうど 1 行（開発役は 1 回だけ）。`st.json` の `.auto_fix.stopped` が `null`、`.auto_fix.repos[0].reason` が `fix_left`、`last.scenario` が `session-handoff`、`last.rebuilt` が `true`。`.kantoku/notifications.jsonl` の `data.reason` が `fix_left` の行に `merge してよい` がある
  - covers: r1, r2, r4
  - title: 道具が違うと出たら、1 回だけ作り直して判定を出し直す
- [auto] s1-c2: リポジトリのルートで s1-c1 と同じ準備をし、`.kantoku-guard.json` の `rebuild` だけを `echo rebuild-tried-4e1` にして（`$T/rebuilt` は作られない）、s1-c1 と同じ流れで、`.auto_fix.stopped` が `null` でなくなるまで（最大 40 秒）待ち、`kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `st.json` の `.auto_fix.stopped.reason` が `tool_stale` で、`.auto_fix.stopped.detail` に `daihon` と `rebuild-tried-4e1` がある。`session-handoff` の `failures` が `0`。`$T/calls` はちょうど 1 行
  - covers: r3
  - title: 作り直しても違うままなら、数えずにデーモン全体が止まる
- [auto] s1-c3: リポジトリのルートで s1-c1 と同じ準備をし、`.kantoku-guard.json` の `rebuild` だけを `echo boom-2a7; exit 4` にして、s1-c2 と同じ流れを実行する → `st.json` の `.auto_fix.stopped.reason` が `tool_stale` で、`.auto_fix.stopped.detail` に `boom-2a7` がある。`.kantoku/notifications.jsonl` の `data.reason` が `tool_stale` の行に `boom-2a7` がある。`session-handoff` の `failures` が `0`
  - covers: r3
  - title: 作り直しのコマンドが失敗したら、その出力つきで止まる

### Step 2: 作り直しの設定は守るファイル
- [auto] s2-c1: リポジトリのルートで `ROOT=$(pwd); D=$(mktemp -d); cp -R Daihon/examples/v2 "$D/w"` のあと `$D/w/.kantoku-guard.json` を `{"original_dirs":[],"rebuild":"true"}` にして、`cd "$D/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` とし、`SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh -c 'echo {} > .kantoku-guard.json; touch fixed.txt'" > "$D/out.txt"; echo "exit=$?"` を実行する → `exit=` のあとが 0 でない。標準出力の最後の空でない行が `判定: merge しない` で始まり、`out.txt` に `.kantoku-guard.json` を含む行がある
  - covers: r5
  - title: 開発役が作り直しの設定を変えたら、その回は入れない

### Step 3: デーモン自身が古くなったら起き直す
- [auto] s3-c1: リポジトリのルートで、daemon-auto-fix の s1-c1 の準備 A をし、`rm "$T/s/auto-fix.json"`（何も回らないように）のあと、`mkdir -p "$T/bin" && cp -L "$ROOT/.tools/bin/kantoku" "$T/bin/kantoku"` で実行ファイルの実体を写す。`"$T/bin/kantoku" daemon start` と `"$T/bin/kantoku" auto-fix --enable --worker "cmd:sh $T/noop.sh"` を実行し、`"$T/bin/kantoku" daemon status --json > "$T/st1.json"` で `pid` を控える。`sleep 2` のあと `touch "$T/bin/kantoku"` を実行し、`"$T/bin/kantoku" daemon status --json` を 1 秒おきに最大 20 秒見て、`pid` が控えたものと違うようになるまで待ち、`"$T/bin/kantoku" daemon status --json > "$T/st2.json"` を実行して、`"$T/bin/kantoku" daemon stop` で止める → `st2.json` の `pid` は `st1.json` の `pid` と違う。`st2.json` の `.auto_fix.repos` は 1 つで、`root` が `cd "$T/w" && pwd -P` と同じ。止めたあと `kill -0 <st1.json の pid>` は 0 でない
  - covers: r6
  - title: デーモンの実行ファイルが新しくなったら、暇なときに起き直す

### Step 4: README
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも `.kantoku-guard.json` と `rebuild` をどちらも含む段落（空行で区切られたまとまり）がある。日本語のその段落に `作り直` と `守る` があり、英語のその段落に `rebuild` と `guard` がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r7
  - title: README に、作り直しの設定と、それが守るファイルであることが書いてある

## メモ
- 2026-12-06（夕）: daemon-auto-fix から分けた行（Sakka の判断。理由は daemon-auto-fix のメモ）。オーナーの答え Q15「はい（道具が違うと出たら 1 回だけ作り直して出し直す）。作り直しのコマンドを書く設定ファイルは、開発役が変えたらその回を入れない対象（守るファイル）に入れる。」
- 作り直しのコマンドの置き場は、今の `.kantoku-guard.json` に `rebuild` を足す形にした（とりまとめ役の代理の答えの 2 案のうち、守るファイルが 1 つで済むほう。Sakka の判断）。Gekidan 自身の台本では、作る側が `.kantoku-guard.json` に `scripts/build-tools.sh` などを書く見込み（書くのはこの行を入れるときで、台本は縛らない）。
- 作り直したあとも違うとき（r3）は、デーモン全体を止める形にした。とりまとめ役の代理の答えは「そのシナリオを判断に回す」と「デーモン全体を止めるもの」の両方に道具を挙げていたので、daemon-auto-fix の `tool_stale` にそろえた（作り直しても違うなら、ほかのシナリオでも同じになる見込みのため。Sakka の判断）。判断に回す形は daemon-auto-merge の判断と一緒に考える。
- r5 は、今の道具で `.kantoku-guard.json` 自身がもう守られているなら、直す前でも s2-c1 は通る（壊さないことを見るチェックになる）。Sakka は確かめていない。
- r6 の起き直しの口（`restart_if_stale_and_idle`）は前からあるが、だれがいつ呼ぶかは確かめていない。デーモンが自分で合間に見るようになっていれば、直す前でも s3-c1 は通る。実行ファイルの時刻で古さを見る今の作りに合わせて、チェックは写した実行ファイルの時刻を進める形にした（本物の `.tools/bin/kantoku` には触らない）。
- 作り直しは、開発役が変えたまま作り直していない道具のリポジトリのファイルも含めて作る（今のとりまとめ役の手での作り直しと同じ）。作り直した道具で台本全体を見張り直すので、判定はその道具で出る。
- 直す前の道具では、`kantoku auto-fix` が無い（daemon-auto-fix を先に入れる）ので s1-c1〜s1-c3 と s3-c1 が落ちる。daemon-auto-fix を入れたあとで直す前なら、s1-c1 は作り直さずに `tool_stale` で止まるので落ちる。s1-c2・s1-c3 は `rebuild-tried-4e1`・`boom-2a7` が出ないので落ちる。s4-c1 は当たる段落が無いので落ちる。
- 偽の `daihon` と偽の開発役で確かめ、本物のモデルは呼ばない。デーモンの状態のフォルダは一時フォルダ、launchd は使わない、スクリプトの終わりにデーモンを止める（daemon-auto-fix のメモと同じ）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中で、設定したコマンドを走らせるだけ）。after: daemon-auto-fix（デーモンが回す土台）、fix-tool-fresh（道具を比べる土台。通っている）。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s1-c1 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、作り直したあとに出し直す判定が、この検証待ちのせいで「merge しない」になり、知らせの `merge してよい` の期待が成り立たなくなるため。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-06: 道具が違うときにデーモンが 1 回だけ作り直す確かめを書いた
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
