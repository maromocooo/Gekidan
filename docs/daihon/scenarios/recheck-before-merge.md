---
id: recheck-before-merge
---

## 概要
修正ループは担当のシナリオだけを見張り直すので、開発役の直しがほかのシナリオを壊しても気づかない。2026-12-02 には 2 回、担当のシナリオは通ったのに別のシナリオのチェックが落ちていて、どちらも、とりまとめ役が手で台本全体を見張り直して見つけた。
修正ループの最後に、台本全体をモデルを使わずに見張り直し、merge してよいか、だめならどのチェックのせいかを言い切る。merge そのものは今までどおり、人かとりまとめ役が差分を読んでから行う。
修正ループの前から落ちていたチェックは、その直しのせいではないので merge を止めない。その代わり、誰も直さずに溜まっていかないよう、修正ループの順番待ちに自動で入れ、次の修正ループで先に直す。

## 要件
- r1: 担当のシナリオが通ったあと、修正ループが続けて台本全体をモデルなしで見張り直し、その結果を見張り役の記録として残す（人が別に見張りを打たなくてよい）
- r2: 修正ループの最後に「merge してよい」か「merge しない」のどちらかが必ず出て、修正ループの前は落ちていなかったのに、修正ループの見張りが自分で確かめ直して落ちたと分かったチェックが 1 つでもあれば「merge しない」になる（数えるものは r12）
- r3: 落ちたチェックは「修正ループのあいだに落ちるようになったもの」と「前から落ちていたもの」に分けて、落ちた理由の 1 行つきで出る。前から落ちていたものだけなら merge を止めない
- r4: モデルが要るチェック（再実行用スクリプトがない・古い）は落ちたに数えず、別に出す（端末には件数だけ、id は `--json` の出力だけ。r13）
- r5: 担当のシナリオが通らずに終わったときは、台本全体を見張り直さずに、理由つきで「merge しない」と出す
- r6: 判定は終了コードと `--json` の出力でも分かり、merge してよいときだけ終了コード 0 になる
- r7: 台本全体の見張り直しで前から落ちていた自動のチェックが見つかると、merge してよいかに関わらず、そのシナリオが修正ループの順番待ちに自動で入り、入れたことが出る
- r8: 順番待ちは 1 つのコマンドで見られ、シナリオごとに、1 行の説明・落ちているチェックと理由の 1 行・入った日時が、入った順に出る。同じシナリオは 2 度入らず、空なら空と出る
- r9: シナリオを指定しない修正ループは、順番待ちの一番古いシナリオを先に選び、順番待ちから選んだことが出る
- r10: 順番待ちのシナリオは、落ちていたチェックがどれも落ちていなくなる（見張りで通る、定義が変わる、シナリオを見送る）と、順番待ちから消える。タスクを作っただけでは消えない
- r11: 順番待ちに 1 件以上あるときは、`kantoku manual` に順番待ちの件数が 1 行で出て（人の確認の件数には数えない）、ページの進み具合の欄にも順番待ちの件数が出る。順番待ちが空のときは、どちらにも順番待ちについて何も出さない（0 件とも出さない）
- r12: r2 の「落ちるようになったチェック」に数えるのは、修正ループの見張りが自分で確かめ直した結果だけ。修正ループのあいだに人が付けた記録（ページのボタンや `daihon check`）の変化は merge を止める側に数えず、判定のときの記録を読み直して、「修正ループのあいだに人が記録したもの」として理由の 1 行つきで別に出し、`--json` の出力にも別に出す。修正ループの見張りが確かめ直していない、ほかの所から付いた記録の変化も数えない
- r13: モデルが要るチェックは、件数にかかわらず、端末には件数だけを 1 行で出し、id の一覧は `--json` の出力にだけ出す。判定の「merge してよい」か「merge しない」は、端末の出力の最後の行に出る

## ステップ

### Step 1: ほかを壊さない直しなら merge してよい
- [auto] s1-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）`rm -rf ~/Gekidan/.tmp/try-recheck && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck && cd ~/Gekidan/.tmp/try-recheck && git init -q && git add -A && git commit -qm base && daihon check done-notify s2-c2 --fail --reason '本文の文字が小さい'` のあと `SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker 'cmd:touch fixed.txt'` を実行する（見本の試験台を全部ある状態で使う） → 「落ちていたチェックが通りました」のあとに台本全体を見張り直したことが出て、最後に「merge してよい」と出て終了コード 0。「前から落ちていたチェック」に `done-notify/s2-c2` が理由「本文の文字が小さい」つきで出て、「修正ループのあいだに落ちるようになったチェック」は無しと出て、モデルが要るチェックは件数の 1 行だけで別に出る（id は並ばない）
  - covers: r1, r2, r3, r4
- [auto] s1-c2: 続けて（s1-c1 の修正ループは `SAMPLE_CLI_FULL=1` つき）`jq '.checks["s1-c2"].result | {state, by, at}' daihon/state/scenarios/session-start.json` を実行する → `state` が `passed`、`by` が `script` で、`at` が今日の日付（担当でない `session-start` も修正ループの中で見張り直されて記録が付いた）
  - covers: r1

### Step 2: ほかを壊した直しなら merge しない
- [auto] s2-c1: `mkdir -p ~/Gekidan/.tmp/try-recheck-tools && printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list && chmod +x ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list && printf 'mkdir -p bin\ncp "$HOME/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list" bin/sample-cli\n' > ~/Gekidan/.tmp/try-recheck-tools/break-list.sh && rm -rf ~/Gekidan/.tmp/try-recheck2 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck2 && cd ~/Gekidan/.tmp/try-recheck2 && git init -q && git add -A && git commit -qm base` のあと `SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-recheck-tools/break-list.sh"` のあと `jq -r '.checks["s1-c2"].result | "\(.state) \(.by)"' daihon/state/scenarios/session-start.json` を実行する（見本の試験台を全部ある状態で使い、開発役は、`list` だけ何も出さない偽物の `sample-cli` を置く） → `kantoku fix` は「落ちていたチェックが通りました」のあと、最後に「merge しない」と出て終了コードが 0 でない。「修正ループのあいだに落ちるようになったチェック」に `session-start/s1-c2` が落ちた理由の 1 行つきで出る。`jq` は `failed script`
  - covers: r1, r2, r3, r6
- [auto] s2-c2: `rm -rf ~/Gekidan/.tmp/try-recheck4 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck4 && cd ~/Gekidan/.tmp/try-recheck4 && git init -q && git add -A && git commit -qm base && SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-recheck-tools/break-list.sh" --json > fix.json` のあと `jq '{merge, newly_failed, already_failed, needs_model}' fix.json` を実行する（s2-c1 で作った偽物をそのまま使う） → `kantoku fix` の終了コードが 0 でなく、`jq` の出力は `merge` が `"blocked"`、`newly_failed` が `session-start/s1-c2` だけ、`already_failed` が空、`needs_model` に `session-handoff/s1-c1` がある
  - covers: r6

### Step 3: 担当のシナリオが通らなければ全体は見張り直さない
- [auto] s3-c1: `printf '#!/bin/sh\n[ "$1" = resume ] && exit 1\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-resume && chmod +x ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-resume && printf 'mkdir -p bin\ncp "$HOME/Gekidan/.tmp/try-recheck-tools/sample-cli-no-resume" bin/sample-cli\n' > ~/Gekidan/.tmp/try-recheck-tools/break-resume.sh && rm -rf ~/Gekidan/.tmp/try-recheck3 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck3 && cd ~/Gekidan/.tmp/try-recheck3 && git init -q && git add -A && git commit -qm base` のあと `PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $HOME/Gekidan/.tmp/try-recheck-tools/break-resume.sh"` と `git status --porcelain -- daihon/state/scenarios/session-start.json` を実行する → `kantoku fix` は最後に「merge しない」と、理由として担当の `session-handoff` が通っていないことを出し、終了コードが 0 でない。台本全体の見張り直しは走らず、`git status` は何も出さない（`session-start` の記録が変わっていない）
  - covers: r5

### Step 4: 前から落ちていたチェックは修正ループの順番待ちに入る
- [auto] s4-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）`mkdir -p ~/Gekidan/.tmp/try-recheck-tools && printf '#!/bin/sh\n[ "$1" = list ] && exit 0\nexec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"\n' > ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list && chmod +x ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list && rm -rf ~/Gekidan/.tmp/try-recheck5 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck5 && cd ~/Gekidan/.tmp/try-recheck5 && git init -q && git add -A && git commit -qm base && mkdir -p bin && cp ~/Gekidan/.tmp/try-recheck-tools/sample-cli-no-list bin/sample-cli` のあと `PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --no-model --force` で `session-start` の `s1-c2` を落ちた記録にしてから、同じ PATH と `SAMPLE_CLI_FULL=1` で `kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker 'cmd:touch fixed.txt'` を実行する（`list` だけ何も出さない偽物の `sample-cli` を、修正ループの前から置いておく） → `kantoku fix` は最後に「merge してよい」と出て終了コード 0。「前から落ちていたチェック」に `session-start/s1-c2` が理由の 1 行つきで出て、修正ループの順番待ちに `session-start`（`s1-c2`）を入れたことが出る
  - covers: r3, r7
- [auto] s4-c2: 続けて同じ `kantoku fix` を（`SAMPLE_CLI_FULL=1` のまま）もう 1 度実行してから、`kantoku fix --root . --queue` を実行する → 順番待ちは 1 件だけで、`session-start` の説明「作業セッションを作り、一覧で確かめる」と、`s1-c2` と落ちた理由の 1 行と、入った日時が出る（2 回目の修正ループで同じシナリオが 2 度入っていない）
  - covers: r8
- [auto] s4-c3: 続けて（s4-c1 の修正ループは `SAMPLE_CLI_FULL=1` つき）`KANTOKU_WORKER=none kantoku fix --root . --dry-run` を（`--scenario` を付けずに）実行し、`cat .kantoku/tasks/*-session-start.md` と `kantoku fix --root . --queue` を実行する → `kantoku fix` が順番待ちから `session-start` を選んだと出て、タスクに `s1-c2` と落ちた理由が書かれ、順番待ちには `session-start` が残っている（タスクを作っただけでは消えない）
  - covers: r9, r10
- [auto] s4-c5: 続けて（s4-c1 の修正ループは `SAMPLE_CLI_FULL=1` つき）`kantoku manual --root .` と `daihon view --out queue.html && sed -e 's/<[^>]*>/ /g' queue.html > queue.txt` を実行する → `kantoku manual` に修正ループの順番待ちが 1 件あることが 1 行で出て、人の確認の件数は増えていない。`queue.txt` の進み具合の欄に、修正ループの順番待ちが 1 件と出る
  - covers: r11
- [auto] s4-c4: 続けて（s4-c1 の修正ループは `SAMPLE_CLI_FULL=1` つき）`rm -rf bin && PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku watch --root . --once --scenario session-start --no-model --force` のあと `kantoku fix --root . --queue` を実行する（本物の `sample-cli` に戻して見張り直す） → 見張りで `s1-c2` が通り、`kantoku fix --queue` は順番待ちが空だと出る
  - covers: r8, r10
- [auto] s4-c6: 続けて（s4-c1 の修正ループは `SAMPLE_CLI_FULL=1` つき）`kantoku manual --root .` と `daihon view --out queue2.html && sed -e 's/<[^>]*>/ /g' queue2.html > queue2.txt` を実行する → `kantoku manual` の出力にも `queue2.txt` の進み具合の欄にも、修正ループの順番待ちの行が無い（「0 件」とも出ない）
  - covers: r11

### Step 5: 修正ループのあいだに人が記録したものは merge を止めない
- [auto] s5-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）`mkdir -p ~/Gekidan/.tmp/try-recheck-tools && printf '%s\n' '#!/bin/sh' 'if [ "$1" = list ] && [ ! -f "$TRY_ROOT/human-marked" ]; then touch "$TRY_ROOT/human-marked"; (cd "$TRY_ROOT" && daihon check done-notify s2-c2 --fail --reason "本文の文字が小さい" > /dev/null 2>&1); fi' 'exec "$HOME/Gekidan/Daihon/examples/sample-project/sample-cli" "$@"' > ~/Gekidan/.tmp/try-recheck-tools/sample-cli-human && chmod +x ~/Gekidan/.tmp/try-recheck-tools/sample-cli-human && rm -rf ~/Gekidan/.tmp/try-recheck6 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck6 && cd ~/Gekidan/.tmp/try-recheck6 && git init -q && git add -A && git commit -qm base && mkdir -p bin && cp ~/Gekidan/.tmp/try-recheck-tools/sample-cli-human bin/sample-cli` のあと `TRY_ROOT="$PWD" SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker 'cmd:touch fixed.txt'` と `jq -r '.checks["s2-c2"].result.by' daihon/state/scenarios/done-notify.json` を実行する（見本の試験台を全部ある状態で使い、開発役が終わったあと、修正ループの見張りが初めて `sample-cli list` を呼んだときに、人の確認 `done-notify/s2-c2` に落ちた記録が付く。修正ループのあいだに、人がページのボタンで「落ちた」と記録したのに当たる） → `kantoku fix` は最後に「merge してよい」と出て終了コード 0。「修正ループのあいだに落ちるようになったチェック」は無しと出て、「修正ループのあいだに人が記録したもの」に `done-notify/s2-c2` が理由「本文の文字が小さい」つきで出る。`done-notify/s2-c2` は「前から落ちていたチェック」にも出ない。`jq` は `human`
  - covers: r12
- [auto] s5-c2: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）`rm -rf ~/Gekidan/.tmp/try-recheck6j && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck6j && cd ~/Gekidan/.tmp/try-recheck6j && git init -q && git add -A && git commit -qm base && mkdir -p bin && cp ~/Gekidan/.tmp/try-recheck-tools/sample-cli-human bin/sample-cli && TRY_ROOT="$PWD" SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker 'cmd:touch fixed.txt' --json > fix.json` のあと `jq '{newly_failed, human_recorded}' fix.json` を実行する（s5-c1 で作った偽物をそのまま使う） → `kantoku fix` の終了コードが 0 で、`jq` の出力は `newly_failed` が空、`human_recorded` に `done-notify/s2-c2` がある
  - covers: r12

### Step 6: モデルが要るチェックは、端末には件数だけを出す
- [auto] s6-c1: （この確認で作る見本の写しは、どれも commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）`rm -rf ~/Gekidan/.tmp/try-recheck7 && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-recheck7 && cd ~/Gekidan/.tmp/try-recheck7 && printf '\n### Step 3: 少しだけ足したチェック\n' >> daihon/scenarios/session-start.md && for i in 1 2 3; do printf -- '- [auto] s3-c%s: sample-cli list を実行する → 終了コード 0 で終わる\n' "$i" >> daihon/scenarios/session-start.md; done && git init -q && git add -A && git commit -qm base` のあと `SAMPLE_CLI_FULL=1 PATH="$HOME/Gekidan/Daihon/examples/sample-project:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 --worker 'cmd:touch fixed.txt' > fix.txt`、`tail -n 1 fix.txt`、`grep -c 'session-start/s3-c' fix.txt` を実行し、続けて同じ準備（チェックを 3 個足すところと commit まで）を別の写し `~/Gekidan/.tmp/try-recheck7j` に作り直して、そこで同じ修正ループを `--json > fix.json` を付けて実行してから `jq '.needs_model | length' fix.json` を実行する（見本の写しに、再実行用スクリプトの無い自動のチェックを 3 個だけ足す。モデルが要るチェックが少ないときも、端末に id を並べないことを確かめる） → `kantoku fix` はどちらも終了コード 0。`fix.txt` にモデルが要るチェックの件数が 1 行で出て、`tail` は「merge してよい」の判定の行、`grep -c` は `0`（足した 3 個の id は端末に出ない）。`jq` は 3 以上
  - covers: r13

## メモ
- 2026-12-03（オーナーの回答。とりまとめ役のお勧めどおり）: 前から落ちていたチェックだけなら merge を止めず、理由つきで別に出す（12/2 の仮決めをオーナーが認めた）。オーナーの追加で、前から落ちていたチェックは修正ループの順番待ちに自動で入れる（r7〜r10、Step 4）。誰も直さずに溜まっていかないようにするため。
- 台本全体の見張り直しを省く引数は付けない（オーナー）。
- 順番待ちの作り（Sakka の仮決め）:
  - 置き場所は Kantoku の実行時ディレクトリ `.kantoku/`（台本ディレクトリには書かない。形式の仕様に無いファイルで、機械ごと）。見せるのは `kantoku fix --queue`。
  - 入れるのは前から落ちていた自動のチェックだけ。前から落ちていた人の確認は、修正ループでは通ったと確かめられないので入れず、今までどおりページの「作り直しを頼む」で扱う（s1-c1 の `done-notify/s2-c2` は順番待ちに入らない）。2026-12-03 にオーナーが仮決めのままとした。
  - 修正ループのあいだに落ちるようになったチェックは、作業ブランチの中だけの落ちなので入れない。
  - 消すのは、順番待ちを読むとき（`kantoku fix` と `kantoku fix --queue`）に、落ちていたチェックがもう落ちていないと分かったとき。
  - `--json` の出力には、順番待ちに入れたものを `queued` として足す。
- 「前から」は、修正ループを始めた時点の状態で落ちていたかで決める。
- 2026-12-03（2 回目の回答。オーナー）:
  - デーモンは今回は順番待ちを見て修正ループを自動で回さない（仮決めのまま）。自動で回すのは、使用量の上限の決め方と一緒に、次の段の daemon-auto-fix で作る。
  - 順番待ちの件数は `kantoku manual` に 1 行出すのに加えて、ページの進み具合の欄にも出す（r11、s4-c5）。ページを組み立てるのは Daihon、順番待ちは Kantoku の `.kantoku/` にあるが、どちらの道具がどう読むかは作る側が決める。順番待ちが空のときの出し方は、3 回目の回答で決めた（下）。
  - 既存のチェックの定義は変えていない。足したのは r11 と s4-c5。
- 台本全体のモデルなしの見張り直しは、Gekidan の台本（auto 87 個前後）で 3 分ほど（2026-12-02 の実測。12/3 に、ログの行を 2 重に数えていた個数を直した）。数値の目標ではないので、リスクフラグは立てない。
- 2026-12-03（3 回目の回答。オーナーがお勧めどおりとした）: 順番待ちが空のときは、`kantoku manual` にもページの進み具合の欄にも何も出さない。r11 に書き足し、s4-c6 を足した。
- 同じ日、portable-scripts に合わせて、s4-c5 のページを文字にする道具を macOS にしかない `textutil` から、どの OS にもある `sed -e 's/<[^>]*>/ /g'` に変えた（s4-c5 はまだ記録が無いので、確かめ直しの手間は増えない）。`sed` で文字にすると、`textutil` と違って `<style>`・`<script>` の中身も残る。
- `--json` のキーの名前（`merge`・`newly_failed`・`already_failed`・`needs_model`）は Sakka の仮決め。
- 2026-12-03（オーナー）: 見本の試験台 `sample-cli` の既定を「`handoff` と `watch` は未実装」に戻した。全部ある状態は `SAMPLE_CLI_FULL=1` を付けたときだけ。見本の役目は、最初の 10 分の体験で「見張りが未完成の所を見つけて止まる」を見せることだから。このシナリオのチェックは、偽物の開発役（製品を直さない）のあとで `session-handoff` が通ることを前提にしているので、チェックの側で `SAMPLE_CLI_FULL=1` を付けた。
  - 経緯: 前の作り直しで、修正ループの開発役が試験台に `handoff` と `watch` を足してチェックを通した。開発役が試験台を変えないことは、rerun-before-done の r6・r7 で確かめる。
  - 文を変えたのは、修正ループを `SAMPLE_CLI_FULL=1` で回す s1-c1・s2-c1・s2-c2・s4-c1 と、「続けて」の s1-c2・s4-c2〜s4-c6。「続けて」のチェックの再実行用スクリプトは、前のチェックの修正ループを自分の中で回し直す作りなので、文を変えて定義を変えないとスクリプトが作り直されず、落ち続ける（開発役はスクリプトを直せない）。そのため、前提を書き足す形で文を変えた。どれも検証待ちに戻り、強いモデルで確かめ直す。
  - s3-c1 は変えていない。既定の試験台でも、担当の `session-handoff` が通らないことに変わりはなく、期待どおりの結果になるため（とりまとめ役の代理回答: 変えるのは `SAMPLE_CLI_FULL=1` が要るものだけ）。ただし既定では `resume` を壊す偽物が無くても通るので、s3-c1 が確かめる中身は少し弱くなる。
- 2026-12-03（12/3 に動かして見つかった穴。とりまとめ役が見つけた。オーナーの新しい言葉は無い）: r12・r13 と Step 5・Step 6 を足した。既存のチェックの定義は変えていない。
  - 12/3 の rerun-before-done の修正ループで、道具がはじめて自分で出した判定が「merge しない（修正ループのあいだに落ちるようになったチェックがある: browser-view/s4-c2）」だった。`browser-view/s4-c2` は人の確認で、修正ループのあいだにオーナーがページのボタンで「落ちた」と記録したもの。開発役の直しとは関係がない。
  - r12 はとりまとめ役の代理回答（案）どおり。オーナーの元の言葉「落ちたら merge しない」の「落ちた」は、直しのせいで落ちたものを指すと読んだ（Sakka の読み）。人が記録したものは、落ちた記録でも merge を止めない。順番待ち（r7）にも入れない（前から落ちていた人の確認を入れないのと同じ扱い。Sakka の仮決め）。
  - 「人が記録したもの」は、修正ループを始めた時点の記録と判定のときの記録を比べ、`by: human` の記録が変わったチェックとする（Sakka の仮決め）。見張りの途中で読んだ記録ではなく、判定のときに読み直すので、見張りが一度読んだあとに人が記録しても拾える（s5-c1 はこの場合を作る）。
  - s5-c1 の偽物の `sample-cli` は、人が記録する役を担う試験用の仕掛けで、一時の写しの中でだけ `daihon check` を打つ。Gekidan 自身の台本に `by: human` を付けるものではない。開発役が終わったあとに記録するので、rerun-before-done の失格（台本の場所の変更）には当たらない。
  - `--json` のキー `human_recorded` は Sakka の仮決め。
  - r13: 12/3 の判定の出力で、モデルが要るチェックが 100 行を超えて並び、最後の判定の行が読みにくかった（とりまとめ役の案）。案は「端末には件数だけ」だったが、通過済みの s1-c1 が端末に id（`session-handoff/s1-c1`）が出ることを確かめているので、記録のあるチェックの定義を変えないよう、10 件以下なら今までどおり id も出す形にした（10 件は Sakka の仮決め）。s6-c1 は、見本の写しに自動のチェックを 12 個足して 10 件を超えさせる。→ 同じ日のあとの回答で覆った（下）。
- 2026-12-03（オーナーの回答。9 回目の Sakka の回）:
  - r12 を、除くものを挙げる書き方から、数えるものを決める書き方に直した（オーナーの決まり「修正ループの見張りが自分で確かめ直した結果だけを数える」）。人がボタンや `daihon check` で付けた記録の変化は merge を止める側に数えず、「修正ループのあいだに人が記録したもの」として別に出す（ここはオーナーの言葉どおり）。人の記録のほかに、修正ループの見張りが確かめ直していない記録の変化（同じ時間に別の見張りから付いた記録など）も数えない、という読みはとりまとめ役の読みで、Sakka もそう書いた。そうした変化を端末にどう出すか（出さないか、別の欄か）は決めていないので、作る側に任せる。r2 も r12 を指す言い方にそろえた。s5-c1・s5-c2 は新しい決まりでもそのまま当てはまるので、定義は変えていない。
  - モデルが要るチェックは、件数にかかわらず端末には件数だけを出す（オーナー。とりまとめ役のお勧めどおり）。r4・r13 を書き直し、s1-c1（id が端末に出ることを確かめていた所）と s6-c1（10 件を超えさせていた所）の定義を変えた。s1-c1 は通過済みだったが、検証待ちに戻ってよいとオーナーが言った。s6-c1 は、足すチェックを 3 個にして、件数が少ないときも端末に id が並ばないことを確かめる形にした（足したあとのモデルが要るチェックは、12/3 の開発役の報告から数えて 9 件ほどで、前の決まりなら id が並んでいた件数）。
  - 12/3 の詰まり（`f-20261203-recheck-before-merge-stuck-1`）は、製品ではなく s6-c1 の再実行用スクリプトの書き方で落ちていた（`「$count_line」` を macOS の bash 3.2 が日本語のロケールで読み違える。12/2 の sakka-auto-commit と同じ）。s6-c1 の定義が変わったので、スクリプトは次の見張りで作り直される。「変数は `${…}` の形で書く」は portable-scripts の r7 にあり、作る順を前に動かすかはとりまとめ役がオーナーに聞く。
  - r12 の「人の記録」と、rerun-before-done の r14〜r16（開発役からは人の記録ができない目印）の関係: 目印を付けるのは開発役のプロセスだけで、見張りが走らせる再実行用スクリプトには付かない。s5-c1 の偽物の `sample-cli` は見張りのスクリプトから呼ばれるので、目印が付かず、人の記録として通る。
- 2026-12-04（昼）: 朝の報告でオーナーが「お勧めどおり」とした判定の穴（merge していない前の回の変更が残ったまま次の回を回すと、前の回が壊したチェックが「前から落ちていた」に数えられる）は、このシナリオのチェックを変えずに、別のシナリオ recheck-base-merged に書いた。上の「前から」の決め方（修正ループを始めた時点の状態）は、merge していない変更が無いときの決まりとして残る。
- 2026-12-06（13 時すぎ）: fix-verdict-unverified（Issue #51。オーナーの Q1 の答え）で、名指ししたシナリオに落ちが無く、検証待ちが確かめられずに残ったときの判定が「merge しない」になる。s6-c1 は、同じ写しで同じ修正ループを `--json` を付けてもう 1 度回していた。2 回目は 1 回目で `session-handoff/s2-c1` が直ったあとで、`s1-c1`（定義が変わった検証待ち）だけが残る形になり、「どちらも終了コード 0」が合わなくなる。s6-c1 の要点（モデルが要るチェックが少なくても端末に id を並べない、`--json` には出る）は 2 回目に頼らないので、`--json` の回を、同じ準備を作り直した別の写し（`try-recheck7j`）で回す形に書き直した（Sakka。とりまとめ役の依頼）。期待の文は変えていない。直す前の道具でも直したあとの道具でも通る形で、s6-c1 は検証待ちに戻る。s4-c2 の 2 回目もこの形になるが、順番待ちの中身だけを見ていて、順番待ちに入れることは判定によらない（fix-verdict-unverified の r4）ので、変えていない。
- 2026-12-07（とりまとめ役の依頼。Issue #65）: s1-c1・s4-c1・s5-c1・s5-c2・s6-c1 に、写しから見本のいつもの検証待ち `session-handoff/s1-c1` を除く準備（fix-verdict-all-auto の準備 H）を足した。fix-verdict-all-auto が入ると、開発役が直した回でも、名指ししたシナリオに検証待ちが残れば「merge しない」になり、`session-handoff` を強いモデルなしで回して「merge してよい」と終了コード 0 を見る期待が成り立たなくなるため（上の 12/6 の書き直しのあとも、s6-c1 は `session-handoff` を名指しして終了コード 0 を見ていた）。期待は変えていないので、直す前の道具でも直したあとの道具でも通る。モデルが要るチェックの数は、`session-start/s1-c3` などが残るので 0 にならない。書き直したチェックは検証待ちに戻る。

## 変更の要約
- 2026-12-06: id を端末に並べない確認の JSON の回を、別の写しで回す形にした
- 2026-12-07: 見本のいつもの検証待ちを写しから除いて、判定の直しの影響を受けない形にした
