---
id: fix-verify-pending
---

## 概要
修正ループが開発役の「原因は台本」の報告で止まると、Sakka がチェックを直す。直したチェックは、落ちたではなく検証待ちに戻る。ところが今の修正ループは、落ちているチェックのあるシナリオだけを選ぶので、そのシナリオを名指しして打ち直しても「落ちているチェックはない」の 1 行で終わり、直したチェックは黙って確かめられないまま残る（GitHub の Issue #38）。2026-12-05 には、とりまとめ役がそのたびに手で強いモデルの見張りを回してから、修正ループを打ち直した。まだ一度も見張っていない新しいシナリオでも同じだった。
そこで、名指しされたシナリオに落ちているチェックが無くても検証待ちのチェックがあれば、修正ループが先にそれを確かめてから決める。確かめられないとき（モデルを使わない打ち方など）は、検証待ちが残っていることを言う。
もう 1 つ、1 回きりの見張りで名指ししたシナリオを、依存先が通っていないために 1 つも確かめなかったとき、結果の行が「合格」で始まり、確かめたように読める。理由の行は出ているが、依存先のどこが通っていないのかと、次に何をすればよいかが出ない。結果の行で確かめていないことが分かるようにし、通っていない所と次の一手を出す。

## 要件
- r1: `kantoku fix --scenario <id>` で、そのシナリオに落ちている自動のチェックが無く、検証待ち（記録が無い、または定義が変わって記録が古い）の自動のチェックがあるときは、開発役を呼ぶ前に、そのシナリオの検証待ちのチェックを強いモデルで確かめる（依存が満たされていなくても確かめる）。確かめたチェックが、「検証待ち」の語とともに `<シナリオ>/<チェック>` の形で出る
- r2: r1 で確かめて落ちたチェックがあれば、そのまま修正ループ（開発役の作業と見張り直し）に入る
- r3: r1 で確かめて全部通ったら、開発役を呼ばずに、今までの修正ループの締めと同じく台本全体をモデルなしで見張り直して判定を出す。出力の最後の行は判定の行
- r4: `--no-model` のとき、または強いモデルが使えないときは、r1 の検証待ちのチェックを確かめず、開発役も呼ばずに、今までどおり台本全体をモデルなしで見張り直して判定を出す（recheck-before-merge の r2 のとおり。出力の最後の行は判定の行で、終了コードも今までどおり判定で決まる）。判定の行より前に、名指ししたシナリオの確かめられずに残ったチェックが「検証待ち」の語とともに `<シナリオ>/<チェック>` の形で出る。判定の行は頭（`判定: merge してよい`・`判定: merge しない`）を変えずに、その行の中で、名指ししたシナリオの検証待ちを確かめていないことを「検証待ち」と「確かめていない」の語で言う
- r5: `--scenario` を付けない `kantoku fix` の選び方は変えない（検証待ちのチェックしかないシナリオは選ばない）。落ちているチェックのあるシナリオが無く、検証待ちの自動のチェックのあるシナリオがあるときは、そのシナリオの id を並べた 1 行が、「検証待ち」の語と `kantoku fix --scenario` の打ち方つきで出る
- r6: `kantoku watch --once --scenario <id>` で名指ししたシナリオを、依存が満たされていないために 1 つも確かめなかったときは、結果の行（最初の `[` で始まる行）が `合格` でも `不合格` でも始まらず、その行に「確かめていない」の語がある。終了コードは今までどおり 0
- r7: r6 のとき、満たされていない依存ごとに、通っていないもの（依存先のシナリオの、通っていない自動のチェックを `<シナリオ>/<チェック>` の形で。先行調査なら `spike:<id>`）と、次の一手として、依存を無視して確かめる `kantoku watch --once --scenario <id> --ignore-dependencies` の行が出る。その行の `kantoku watch` から行末までは、見張りを打ったのと同じフォルダでそのまま打てる
- r8: 名指ししない見張りで、依存が満たされていないために確かめなかったシナリオの行（「確かめていない — 依存が満たされていない: …」）に、r7 と同じ形で、通っていないチェックの id（先行調査なら `spike:<id>`）が出る。見張りの結果の行と終了コードは今までどおり
- r9: Kantoku の README（英語と日本語）の `kantoku fix` の説明に、名指ししたシナリオの検証待ちのチェックを先に確かめることと、`--no-model`・`--dry-run` では確かめずに検証待ちが残ったと出ることが書いてある。英語の README にはひらがなとカタカナを書かない
- r10: `--dry-run` のときは r1 の検証待ちのチェックを確かめず、開発役を呼ばず、タスクも作らず、判定も出さない（今までどおり）。出力は「落ちている auto のチェックはありません」の 1 行だけで終わらず、確かめずに残ったチェックが「検証待ち」の語とともに `<シナリオ>/<チェック>` の形で出る。終了コードは今までどおり 0

## ステップ

### Step 1: 名指ししたシナリオの検証待ちを、修正ループが先に確かめる
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); T=$(mktemp -d "$ROOT/.tmp/try-fixpending-tools.XXXXXX")` に、Kantoku の README の最小の `fake-model.sh` と同じやり方で偽の強いモデル `fake-strong.sh` を作る。偽物は、標準入力で受けたプロンプトを `$T/prompts/` に通し番号のファイルで残し、プロンプトに書かれた下書きの場所に、見出しの 2 行（`# daihon-check:`・`# def-hash:`）と本文を書く。本文と答えは `FAKE_MODE` で変わる: 既定は本文 `set -euo pipefail; echo ok` で `KANTOKU_VERIFY_RESULT: passed`、`fail` は本文 `set -euo pipefail; echo 'NG: まだ作っていない'; exit 1` で `KANTOKU_VERIFY_RESULT: failed` と `KANTOKU_VERIFY_CAUSE: product`。あわせて、呼ばれるたびに `$T/calls` に 1 行足し、何も変えずに `KANTOKU_SUMMARY: 何も変えていない` を出す偽の開発役 `worker.sh` を作る。続けて `rm -rf "$ROOT/.tmp/try-fixpending1" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixpending1" && cd "$ROOT/.tmp/try-fixpending1" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/fake-strong.sh" PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh $T/worker.sh" > "$ROOT/.tmp/try-fixpending1-out.txt"` を実行する（見本の `session-start` は、`s1-c1`・`s1-c2` が通っていて、`s1-c3` は記録も再実行用スクリプトも無い検証待ちで、落ちているチェックが無い） → 終了コード 0 で、標準出力の最後の空でない行が `判定: merge してよい` で始まり、それより前に `検証待ち` と `session-start/s1-c3` をどちらも含む行がある。標準出力に `落ちている auto のチェックはありません` が無い。`$T/prompts/` に `チェック s1-c3:` を含むファイルが 1 つ以上あり、`$T/calls` は無い（開発役は呼ばれていない）。`jq -r '.checks["s1-c3"].result.state' daihon/state/scenarios/session-start.json` は `passed`
  - covers: r1, r3
  - title: 落ちていなくても検証待ちがあれば先に確かめ、全部通れば判定まで出る
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じ偽物を新しい `T=$(mktemp -d "$ROOT/.tmp/try-fixpending-tools.XXXXXX")` に作り、s1-c1 と同じ準備を `$ROOT/.tmp/try-fixpending2` で行って、偽の強いモデルを `FAKE_MODE=fail` で使って s1-c1 と同じ `kantoku fix` を実行する（標準出力は `$ROOT/.tmp/try-fixpending2-out.txt` へ） → 標準出力の最後の空でない行が `判定: merge しない` で始まり、それより前に `検証待ち` と `session-start/s1-c3` をどちらも含む行と、`session-start/s1-c3` が落ちたと出る行がある。`wc -l < "$T/calls"` は `1`（確かめて落ちたので、開発役が 1 回呼ばれた）
  - covers: r1, r2
  - title: 先に確かめて落ちたら、そのまま修正ループに入る
- [auto] s1-c3: リポジトリのルートで、s1-c1 と同じ偽物を新しい `T=$(mktemp -d "$ROOT/.tmp/try-fixpending-tools.XXXXXX")` に作り、s1-c1 と同じ準備を `$ROOT/.tmp/try-fixpending3` で行って、偽の強いモデルを既定の `FAKE_MODE` のまま環境に置いたうえで、`SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL="cmd:sh $T/fake-strong.sh" PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-start --yes --no-model --max-retries 1 --worker "cmd:sh $T/worker.sh" > "$ROOT/.tmp/try-fixpending3-a.txt"; echo "a=$?"` と `KANTOKU_WORKER=none KANTOKU_STRONG_MODEL="cmd:sh $T/fake-strong.sh" kantoku fix --scenario session-start --dry-run > "$ROOT/.tmp/try-fixpending3-b.txt"; echo "b=$?"` を実行し、`ls .kantoku/tasks/ 2>/dev/null` を実行する → `b=0`（`a=` のあとは問わない）。2 つの標準出力のどちらにも、`検証待ち` と `session-start/s1-c3` をどちらも含む行がある。`try-fixpending3-a.txt` は、最後の空でない行が `判定: ` で始まってその行に `検証待ち` と `確かめていない` もあり（判定の頭は問わない。fix-verdict-unverified で見る）、`検証待ち` と `session-start/s1-c3` をどちらも含む行はそれより前にある（モデルを使わない打ち方でも判定は出る）。`try-fixpending3-b.txt` には `判定: ` で始まる行が無い（`--dry-run` は判定を出さない）。`$T/prompts/` は無いか空で（強いモデルは呼ばれていない）、`$T/calls` は無い。`ls` の出力に `session-start` を含む名前は無い（`--dry-run` でタスクを作っていない）
  - covers: r4, r10
  - title: モデルを使わない打ち方では確かめず、検証待ちが残ったと添えて判定を出す（下見は判定なし）
- [auto] s1-c4: リポジトリのルートで、s1-c1 と同じ偽物を新しい `T=$(mktemp -d "$ROOT/.tmp/try-fixpending-tools.XXXXXX")` に作り、s1-c1 と同じ準備を `$ROOT/.tmp/try-fixpending4` で行って、`SAMPLE_CLI_FULL=1 KANTOKU_STRONG_MODEL=none PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku fix --scenario session-start --yes --max-retries 1 --worker "cmd:sh $T/worker.sh" > "$ROOT/.tmp/try-fixpending4-out.txt"; echo "exit=$?"` を実行する（強いモデルを設定していない） → 標準出力の最後の空でない行が `判定: ` で始まってその行に `検証待ち` と `確かめていない` もあり（`exit=` のあとと判定の頭は問わない。fix-verdict-unverified で見る）、それより前に `検証待ち` と `session-start/s1-c3` をどちらも含む行がある。`$T/calls` は無い
  - covers: r4
  - title: 強いモデルが使えないときも、検証待ちが残ったと添えて判定を出す
- [auto] s1-c5: リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-fixpending5" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-fixpending5" && cd "$ROOT/.tmp/try-fixpending5" && jq 'del(.checks["s2-c1"])' daihon/state/scenarios/session-handoff.json > s.json && mv s.json daihon/state/scenarios/session-handoff.json && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`KANTOKU_WORKER=none kantoku fix --dry-run > "$ROOT/.tmp/try-fixpending5-out.txt"; echo "exit=$?"` を（`--scenario` を付けずに）実行する（写しの `session-handoff` の落ちた記録を消して、どのシナリオにも落ちたチェックが無い形にする。`session-start` の `s1-c3` と `session-handoff` の `s1-c1`・`s2-c1` は検証待ち） → `exit=0`。標準出力に `落ちている auto のチェックはありません` がある。`検証待ち` と `session-start` と `session-handoff` と `kantoku fix --scenario` をどれも含む行が 1 行ある。`ls .kantoku/tasks/ 2>/dev/null` の出力は空（どのシナリオも選んでいない）
  - covers: r5
  - title: 名指ししないときは選ばずに、検証待ちのあるシナリオを 1 行で知らせる

### Step 2: 依存のせいで確かめなかったことが分かる
- [auto] s2-c1: リポジトリのルートで `ROOT=$(pwd); rm -rf "$ROOT/.tmp/try-depskip" && cp -R Daihon/examples/v2 "$ROOT/.tmp/try-depskip" && cd "$ROOT/.tmp/try-depskip" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base` のあと、`PATH="$ROOT/Daihon/examples/sample-project:$PATH" kantoku watch --once --no-model --force --scenario session-handoff > "$ROOT/.tmp/try-depskip-out.txt"; echo "exit=$?"` を実行する（見本の `session-handoff` は `after: session-start` で、`session-start` は `s1-c3` が検証待ちなので通っていない） → `exit=0`。標準出力の最初の `[` で始まる行は、`]` のあとが `合格` でも `不合格` でも始まらず、その行に `確かめていない` がある。標準出力に `session-start/s1-c3` を含む行と、`kantoku watch` と `--scenario session-handoff` と `--ignore-dependencies` をどれも含む行がある
  - covers: r6, r7
  - title: 名指ししたシナリオを依存のせいで確かめなかったら、結果の行で分かり、通っていない所と次の一手が出る
- [auto] s2-c2: 続けて、s2-c1 の標準出力の `--ignore-dependencies` を含む行の `kantoku watch` から行末までを取り出し（末尾の空白は除く）、`try-depskip` のフォルダで、その後ろに ` --no-model` を足して、`KANTOKU_STRONG_MODEL=none` と s2-c1 と同じ PATH を付けて実行する → 標準出力に `session-handoff/s1-c2` が落ちたと出る行がある（依存を無視して `session-handoff` を確かめた。試験台は既定では `handoff` が未実装なので落ちる）
  - covers: r7
  - title: 出てきた次の一手の行を、そのまま打てる
- [auto] s2-c3: 続けて `try-depskip` のフォルダで、s2-c1 と同じ PATH を付けて `kantoku watch --once --no-model --force > "$ROOT/.tmp/try-depskip-all.txt"; echo "exit=$?"` を（`--scenario` を付けずに）実行する → `exit=1` で、標準出力の最初の `[` で始まる行は `[<日時>] 不合格: ` の形で始まる（今までどおり）。`session-handoff` と `確かめていない` をどちらも含む行に `session-start/s1-c3` があり、`hotkey-resume` と `確かめていない` をどちらも含む行に `spike:global-hotkey` がある
  - covers: r8
  - title: 台本全体の見張りでも、飛ばしたシナリオの行に通っていないチェックが出る

### Step 3: README で伝える
- [auto] s3-c1: リポジトリのルートで `grep -n -- '--dry-run' Kantoku/README.ja.md | grep '検証待ち'` と `grep -n -- '--dry-run' Kantoku/README.md | grep -i 'pending'` を実行する → どちらも 1 行以上出る。日本語の行には `--scenario` と `--no-model` もある。英語の行には `--scenario` と `--no-model` もあり、ひらがなとカタカナが無い
  - covers: r9
  - title: Kantoku の README に、修正ループが検証待ちを先に確かめることが書いてある

## メモ
- 2026-12-05（夕方）: とりまとめ役の依頼で書いた。オーナーの言葉「次は、お勧めの順（#38、#44、#45）で進めてください。」。お勧めの理由（とりまとめ役のまとめ。オーナーの言葉ではない）: 「どちらも修正ループの出力を読み違えやすい所で、今日も一度ずつ手で補いました。#38 は、直したチェックが黙って見張られないこと…」。
- Issue #38 の 2 つ（修正ループが検証待ちを拾わない／依存のせいで飛ばしたことが読みにくい）を 1 本にまとめた。どちらも Kantoku の出力の読み違いで、同じ修正ループで直せるため（Sakka の判断）。P1 はオーナーの名指しのため。`after` は通っている recheck-before-merge だけで、着手は止まらない。
- Issue の「silently skipped」は言いすぎで、理由の行はもう出ている（とりまとめ役が確かめた事実）。読み違えやすいのは、1 行目が「合格」で始まること、依存先のどこが通っていないかが出ないこと、次の一手が出ないこと。r6〜r8 はその 3 つに絞った。
- 決めたこと（Sakka。とりまとめ役の代理回答のお勧めどおり）:
  - 検証待ちを先に確かめるのは `--scenario` を付けたときだけ（r1）。付けないときは選び方を変えず、1 行知らせるだけ（r5）。Gekidan 自身の台本には検証待ちのチェックが多く、名指ししない修正ループが強いモデルを大量に使い始めないようにするため。
  - 先に確かめて全部通ったら、開発役を呼ばずに判定まで出す（r3）。12/5 は判定の打ち直しも手でやったため。どちらが小さい変更かは分からない（作る側が決める範囲ではないので要件にした）。
  - 名指しして依存のせいで確かめなかったときの終了コードは 0 のまま（r6）。CI や `scripts/watch-example.sh` が終了コードを読んでいるかもしれないため。名指ししない見張りの結果の行と終了コードは変えない（r8・s2-c3）。
  - `--no-model`・`--dry-run`・強いモデルが使えないときの終了コードも 0 のまま（r4）。何もしていないので、今までの「何もしなかった」と同じ扱いにした。→ 同じ日の夜に覆した（下の「2026-12-05（夜）」）。`--dry-run` の終了コード 0 だけが残る（r10）。
- 先に確かめるのは、落ちているチェックが無いときだけ。落ちているチェックと検証待ちのチェックが両方あるときは今までどおり（開発役のあとの見張り直しで、強いモデルが使えれば検証待ちも確かめられる）。fix-review-hints の「着手前に確かめていなかったチェック」（r2）は、この形のときの話なので意味は変わらない。
- r1 の「強いモデルで確かめる」は、今の見張りの初回の検証と同じ（first-verify・script-lint の決まりどおり、置く前の検査と 2 回の走らせを通ったスクリプトだけを置く）。修正ループの中の見張り直しと同じく、依存が満たされていなくても確かめる（`ignore_dependencies`）。
- r7 の「通っていないもの」は、依存先のシナリオの自動のチェックのうち、通った記録が無いもの（落ちた・記録が無い・定義が変わって古い）。人の確認だけが残っている依存先は「人の確認待ち」で依存を満たすので、ここには出ない。言い回しと並べ方は作る側に任せ、チェックは id と語で見る。端末の行の例（Sakka の案）: `[<日時>] 確かめていない: session-handoff は依存（session-start）が通っていないので確かめませんでした`、`    session-handoff: 確かめていない — 依存が満たされていない: session-start（通っていない: session-start/s1-c3）`、`    依存を無視して確かめる: kantoku watch --once --scenario session-handoff --ignore-dependencies`。
- s2-c2 は、出てきた行に ` --no-model` と `KANTOKU_STRONG_MODEL=none` を足して打つ（出てきた行にモデルの指定が無いと本物のモデルが呼ばれるため）。`--root` を足さずに打てることは fix-cwd-and-next の決まりの上に立つ。
- 偽の強いモデルの答え方（`KANTOKU_VERIFY_RESULT`・`KANTOKU_VERIFY_CAUSE`・下書きの場所の行）は Kantoku の README のとおり。偽物と偽の開発役の置き場は `mktemp -d` で毎回新しく作り、呼ばれた数をリポジトリの外で数える（fix-stop-on-script と同じ流儀）。本物のモデルは呼ばない。
- 見本の写しの `session-start` の `s1-c3` は、記録も再実行用スクリプトも無い（見本の形式の仕様 23 章「`s1-c3` が未検証」）。s1-c1 は `SAMPLE_CLI_FULL=1` で、台本全体の見張り直しに落ちるようになるチェックが無い形にした（fix-review-hints の s1-c1 と同じ）。偽物が書くスクリプトは `echo ok` なので、`s1-c3` の手順を本当には踏まない（判定の流れだけを見る）。
- s1-c5 は、写しの `session-handoff` の `s2-c1` の落ちた記録を `jq` で消して、落ちたチェックの無い台本を作る（`daihon check --reset` は `by: human` の記録を付けるので使わない）。
- s2-c3 で `hotkey-resume` の行に `spike:global-hotkey` が出ることは、今の道具でも出ているかもしれない（今の理由の行が依存の名前を並べるため）。直す前の道具で落ちるのは、`session-handoff` の行の `session-start/s1-c3`。
- 直す前の道具では、s1-c1〜s1-c4 は「`session-start` に落ちている auto のチェックはありません」で終わって `検証待ち` の行が無いので落ちる。s1-c5 は `検証待ち` の行が無いので落ちる。s2-c1 は結果の行が `合格` で始まるので落ちる。s2-c2 は s2-c1 の行が無いので落ちる。s2-c3 は `session-start/s1-c3` が無いので落ちる。s3-c1 は README に当たる行が無いので落ちる（12/5 に Sakka が確かめた）。
- 作る側への注意: Kantoku の単体テスト（`agent_runs_cli.rs` の「落ちている auto のチェックはありません」を見るもの）は、検証待ちの無い形なら今のまま通るはず。Gekidan 自身の台本の再実行用スクリプトで、この 1 行や「確かめる [auto] のチェックがありませんでした」を見ているものは無い（Sakka が確かめた）。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中の出力と選び方の直し）。先行調査は作らない。
- 2026-12-05（夜）: 前の r4 の「判定は出さない」が recheck-before-merge の r2（判定は必ず出る）と食い違っていた。r4 どおりに作った修正ループの見張り直しで、`recheck-base-merged/s1-c1`・`recheck-base-merged/s1-c2`・`recheck-base-merged/s2-c1`・`recheck-before-merge/s6-c1` が落ちるようになり、判定は「merge しない」で止まった（とりまとめ役は merge していない。とりまとめ役が手で再現した事実）。落ちていない回の判定も、前の回が壊したものを見逃さない仕事をしている。
  - 決めたこと（Sakka。とりまとめ役の代理回答のお勧めどおり。元に戻しやすいほう）: 前からある決まりを残し、`--no-model` と強いモデルが使えないときは今までどおり判定を出す（r4）。`--dry-run` は前の道具でも判定を出さないので、今のまま r10 に分けた。前からあるシナリオのチェックの文は変えていない。
  - 判定の行は頭を変えず、括弧の中で言う（例: `判定: merge してよい（担当の session-start は検証待ちの s1-c3 を確かめていない。ほかに落ちているチェックはない）`）。すぐ上の行にしなかったのは、上にはモデルが要るチェックの件数の行（recheck-before-merge の r13）があり、並び順の決まりがぶつかるため。前からあるチェックは判定の行の頭と `tail -n 1` を見るだけで、括弧の中は見ていない（Sakka が再実行用スクリプトを読んで確かめた）。
  - r4 で id を出すのは名指ししたシナリオの検証待ちだけ。r13（モデルが要るチェックは端末に件数だけ）の例外になるが、r1 の「確かめたチェックを id で出す」と同じ数の少ない一覧で、recheck-before-merge/s6-c1 が見る `session-start/s3-c*` は名指ししたシナリオでないので出ない。
  - s1-c3 の 1 回目と s1-c4 には `SAMPLE_CLI_FULL=1` を足した。s1-c1 と同じ準備で、違いは s1-c3 が確かめられずに残る（モデルが要るチェックで、落ちるようになったものには数えない）ことだけなので、判定は s1-c1 と同じ「merge してよい」になるはず。とりまとめ役もこの組み合わせそのものは打っていない。
  - 前の道具（Kantoku の c1dbe75）では、判定は出るが `検証待ち` と `session-start/s1-c3` を含む行が無く、判定の行に `確かめていない` も無いので、s1-c3・s1-c4 は落ちる。今の作業中のコードでは、判定が出ないので落ちる。
  - r9 と s3-c1 は変えていない（「`--no-model`・`--dry-run` では確かめずに検証待ちが残ったと出る」は今の決まりでも正しい）。作る側への注意: README に「`--no-model` では判定を出さない」と書いていたら直す。
- 2026-12-06（13 時すぎ）: fix-verdict-unverified（Issue #51。オーナーの Q1 の答え）で、名指ししたシナリオの検証待ちが確かめられずに残ったときの判定が「merge しない」になる。s1-c3 の 1 回目と s1-c4 は、この形の判定の頭（`判定: merge してよい`）と終了コード 0 を期待していたので、判定の頭と終了コードを問わない形に書き直した（Sakka。とりまとめ役の依頼「書き直したチェックは、直したあとの道具で通る形に」）。見るのは、判定が出ること、判定の行に `検証待ち` と `確かめていない` があること、その前に確かめていないチェックの行があること（r4 のうち、判定の頭に関わらない部分）。判定が「merge しない」になることは fix-verdict-unverified の s1-c1・s1-c2 で見る。直す前の道具でも直したあとの道具でも通る形で、2 つは検証待ちに戻る。r4 の文は変えていない（判定の頭を 2 つから増やさない、の意味は今も正しい）。

## 変更の要約
- 2026-12-05: 修正ループが検証待ちを先に確かめることと、依存で飛ばしたことの見え方の確かめを書いた
- 2026-12-05: モデルなしの打ち方でも判定を出す形に戻し、確かめていない検証待ちを判定の行に添えた
- 2026-12-06: 検証待ちが残ったときの判定の頭を問わない形にした（判定は別のシナリオで見る）
