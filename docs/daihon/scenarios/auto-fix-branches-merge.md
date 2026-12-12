---
id: auto-fix-branches-merge
---

## 概要
デーモンは、直しを dev の先頭から切った行ごとのブランチに残し、締めの一覧が空なら dev に入れ、空でなければオーナーの判断を待つ（daemon-auto-merge）。修正ループは最後に台本全体を見張り直すので、どのブランチも、多くのシナリオの状態の記録を書き換える。だから、同じ dev から作った 2 本のブランチは、製品のファイルがぶつからなくても、状態の記録でぶつかる。判断待ちの 2 枚にどちらも「dev に入れる」を選ぶと、2 本めが入らずに、その行が止まる（GitHub の Issue #89）。別のプロジェクトでは、2 本のブランチが状態の記録 8 つでぶつかり、オーナーは 1 枚だけ入れて、ほかを作り直しにしていた。判断待ちの行を待つ行が先に回り始め、同じ所を作り直したこともある。
オーナーの言葉（12/11）「枝がぶつかる件（#89）の直しと、文書だけの直しを聞かずに入れる行を、先に入れてください。入ったら、別のプロジェクトでも、2〜3 本を並べて回してください。」自律の線（同じ日）では、オーナーの手が要るのは、ペルソナとシナリオを決める所、外に出る操作と戻せない操作、最後に実物を触る所の 3 つだけ。
この行では、デーモンが直しを dev に入れるとき、状態の記録を文字で merge せず、製品の変更だけを入れて、状態は入れたあとの中身で見張り直して付け直す。見張り直して、担当のシナリオの自動のチェックが通らなくなっていたら、入れずに順番待ちに戻す。製品のファイルがぶつかったときも、行を止めずに、ブランチを残して順番待ちに戻す。判断待ちのブランチが dev にきれいに入らなくなったら、選ぶ前にデーモンの様子と知らせで分かる。判断待ちの行を待つ行は、判断が決まるまで回し始めない。

## 要件
- r1: デーモンが直しのブランチを `dev` に入れるとき（daemon-auto-merge の r1・daemon-merge-doc-edits の r1 の、聞かずに入れるときと、ページで `dev に入れる` が選ばれたときの両方）、台本の `state/` の下のファイルは、文字で merge しない。ブランチを切った時点の commit（以下「元」）と比べて、ブランチだけが変えたファイルはブランチのもの、`dev` だけが変えたファイルは `dev` のもの、両方が変えたファイルは `dev` のものを取る。`state/` の外（製品のファイル）は、今までどおり merge する。そのうえで、入れたあとの中身で、モデルを使わずに台本全体を見張り直し、その記録を同じ merge の commit に入れる。入れたあと、`dev` の先頭は親が 2 つの merge の commit で、`state/` の下にぶつかりの印（`<<<<<<<` で始まる行）が無く、`state/scenarios/` の JSON がどれも読め、`daihon validate` のエラーが 0 件
- r2: r1 の見張り直しで、担当のシナリオの自動のチェックが 1 つでも通っていない（落ちた・検証待ち）か、`dev` で通っていたチェックが落ちたときは、`dev` に入れない（`dev` と作業中のフォルダは入れる前のまま）。行は止めず、ブランチを残して、修正ループの順番待ちに戻す（`修正ループの順番待ちに戻す` を選んだときと同じ）。知らせの `data.reason` が `merge_recheck_failed` で、通らなかったチェックが `<シナリオ>/<チェック>` で `data.unpassed` に入る。入れられずに終わった回には数えない
- r3: `state/` の外のファイルがぶつかったときは、merge をやめ（`dev` も作業中のフォルダも入れる前のまま。merge の途中の状態やぶつかりの印を残さない）、行を止めずに、ブランチを残して修正ループの順番待ちに戻す。知らせの `data.reason` が `merge_conflict` で、`data.conflicts` にぶつかったファイル、`data.branch` にブランチの名前が入り、本文に `ぶつかった` の語と、ファイルと、いまの `dev` から作り直すことが入る。入れられずに終わった回には数えず、`merge_failed` で行を止めることもしない（`dev` でない・サブモジュールがあるなど、ぶつかり以外で入れられないときは今までどおり）
- r4: 判断待ちのあいだ、デーモンは見るたびに、そのブランチが r1 の決まりでいまの `dev` にきれいに入るかを、作業中のフォルダを変えずに確かめる。`kantoku daemon status --json` の `.auto_fix.repos[].decisions[]` に `merges_cleanly`（真偽値）と `conflicts`（ぶつかるファイルの並び。入るときは空）がある。入らないときは、人が読む `kantoku daemon status` の判断待ちの行に `dev にきれいに入らない` の語とファイルが出て、知らせ（`data.reason` が `decision_conflict`）が判断待ちごとに 1 回だけ書かれる。このとき `dev に入れる` が選ばれたら、r3 のとおり順番待ちに戻す
- r5: 判断待ちのシナリオを `after` で直に待つシナリオ（同じリポジトリの台本の一覧で）は、その判断が決まるまで回し始めない。`kantoku daemon status --json` の `.auto_fix.repos[]` に `after_decision`（待たせているものごとに `scenario` と `waits_for`）があり、人が読む `kantoku daemon status` に、そのシナリオが判断待ちの行を待っていることが 1 行で出る。待たせても知らせは書かず、入れられずに終わった回にも数えない
- r6: Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、`dev` に入れるとき状態の記録は文字で merge せず、入れたあとの中身で見張り直して付け直すこと（どちらのファイルを取るかの決まり）、見張り直しで担当のシナリオが通らなければ入れずに順番待ちに戻すこと、製品のファイルがぶつかったら行を止めずに順番待ちに戻すこと、判断待ちのブランチが入らなくなったら `kantoku daemon status` に出ること、判断待ちの行を待つ行は回し始めないことが書いてある。英語の README のコードブロックの外にひらがなとカタカナを書かない
- r7: 作る側への決まり: Kantoku の 2f6e6a0（2026-12-11 の Gekidan の `dev` が指す commit）にあったテストのコード（`tests/` の下のファイル、`#[cfg(test)]` の `mod` の中、`#[test]` の関数の中）の行を、消さない・書き換えない。前からあるテストが通らなくなる作りになりそうなら、書き換えずに止まって、テストの名前を作業の報告に書く

## ステップ

### Step 1: 状態の記録がぶつかっても、製品のファイルがぶつからなければ入る
- [auto] s1-c1: リポジトリのルートで、daemon-auto-merge の s2-c1 と同じ準備（fix-verdict-all-auto の準備 H で `session-handoff/s1-c1` を除くこと、`notes.md`、写しの `.daihon.toml` の `doc_edits = false`、偽の開発役 `$T/doc.sh` を含む。以下「準備 M」）と流れで判断待ちを置かせて、デーモンを止める。`B=$(git -C "$T/w" rev-parse dev)` を控える。次に、別の直しが先に `dev` に入ったことに見立てて、`$T/w` で `SAMPLE_CLI_FULL=1 kantoku watch --root . --once --no-model --force` を打ち（台本全体の見張りで、状態の記録が書き換わる）、`echo other > other.txt` をして、`git add other.txt daihon/state/scenarios && git commit -qm other` を打つ。`git merge-tree --write-tree --name-only dev auto-fix/session-handoff > "$T/mt.txt"; echo "mt=$?" >> "$T/mt.txt"` を控える。続けて `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、daemon-auto-merge の s2-c3 と同じやり方で、ページの判断待ちのカードの `dev に入れる` を送り（ポートは `18815`）、`.auto_fix.repos[0].decisions` が空になるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `mt.txt` の最後の行が `mt=1` で、ぶつかったファイルとして出た名前がどれも `daihon/state/` で始まる（見立てのとおり、状態の記録だけがぶつかる）。`git log -1 --format=%P dev` に親が 2 つある。`git show dev:notes.md` の 2 行目が `more`、`git show dev:other.txt` が `other`、`git ls-tree -r --name-only dev` に `fixed.txt` がある。`git grep -n '^<<<<<<<' dev -- daihon/state` が何も出さない。`git ls-tree -r --name-only dev daihon/state/scenarios` の各ファイルを `git show dev:<ファイル> | jq -e .` で読むと、どれも 0 で終わる。`git show dev:daihon/state/scenarios/session-handoff.json` の `.checks["s2-c1"].result.state` が `passed`。`git status --porcelain` に、`.kantoku/` と `daihon/state/` のどちらでも始まらない行が無く、`git status` に merge の途中の印が無い。`daihon validate` が 0 で終わる。`st.json` の `session-handoff` の `stopped` が `false`。`.kantoku/notifications.jsonl` に `data.reason` が `merged` で `session-handoff` を含む行があり、`data.reason` が `merge_failed` の行が無い
  - covers: r1
  - title: 状態の記録だけがぶつかる 2 本めの直しも、選べば dev に入る
- [auto] s1-c2: リポジトリのルートで準備 M と流れで判断待ちを置かせて、デーモンを止める。次に、`$T/w` で、再実行用スクリプト `daihon/state/scripts/session-handoff/s2-c1.sh` の 1 行目のすぐあとに `echo "NG: 試しで落とす" >&2; exit 1` の 1 行を差し込み（`head -n 1` と `tail -n +2` で一時ファイルに組み直してから写し戻す。ほかの行は同じ） `git add daihon/state/scripts && git commit -qm break` を打ち（先に入った別の直しのせいで、入れたあとの中身では担当のシナリオが通らなくなった、に見立てる）、`B=$(git -C "$T/w" rev-parse dev)` を控える。`$T/s/auto-fix.json` の `runs_per_day` を `1` にしてから、`SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、s1-c1 と同じやり方で `dev に入れる` を送り（ポートは `18816`）、`.auto_fix.repos[0].decisions` が空になるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → `git rev-parse dev` が `B` と同じ。`git status` に merge の途中の印が無い。`git rev-parse --verify -q auto-fix/session-handoff` が成功する。`.kantoku/notifications.jsonl` に、`data.reason` が `merge_recheck_failed` で、`data.unpassed` に `session-handoff/s2-c1` がある行がある。`st.json` で `session-handoff` の `stopped` が `false`、`failures` が `0`。`kantoku fix --queue --json` に `session-handoff` の項目がある
  - covers: r2
  - title: 入れたあとの中身で担当のシナリオが通らなければ、入れずに順番待ちに戻す

### Step 2: 製品のファイルがぶつかったら、止めずに順番待ちに戻す
- [auto] s2-c1: リポジトリのルートで準備 M と流れで判断待ちを置かせて、デーモンを止める。次に、`$T/w` で `echo other >> notes.md && git add notes.md && git commit -qm other` を打ち（ブランチの直しと同じ行を変えた別の直しが、先に入ったことに見立てる）、`B=$(git -C "$T/w" rev-parse dev)` を控える。`SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`.auto_fix.repos[0].decisions[0].merges_cleanly` が `false` になるまで（最大 20 秒）待って、`kantoku daemon status --json > "$T/st1.json"` と `kantoku daemon status > "$T/st1.txt"` を実行する。続けて s1-c1 と同じやり方で `dev に入れる` を送り（ポートは `18817`）、`$T/calls` が 2 行になるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st2.json"` を実行して、デーモンを止める → `st1.json` の `.auto_fix.repos[0].decisions[0].conflicts` に `notes.md` がある。`st1.txt` の、`dev にきれいに入らない` を含む行に `notes.md` がある。`.kantoku/notifications.jsonl` に、`data.reason` が `decision_conflict` の行がちょうど 1 つと、`data.reason` が `merge_conflict` で `data.conflicts` に `notes.md`、`data.branch` が `auto-fix/session-handoff` の行があり、その行の本文に `ぶつかった` がある。`data.reason` が `merge_failed` か `scenario_stopped` の行が無い。`git log --format=%H dev` の最初の行が `B` で、`git show dev:notes.md` が `# notes` と `other` の 2 行。`git status` に merge の途中の印が無く、`git status --porcelain` に `UU` で始まる行が無い。`git rev-parse --verify -q auto-fix/session-handoff` が成功する。`$T/calls` が 2 行（行が止まらず、もう 1 回回った）。`st2.json` で `session-handoff` の `stopped` が `false`、`failures` が `0`
  - covers: r3, r4
  - title: 製品のファイルがぶつかる直しは、様子に出て、選んでも止まらずに作り直しに回る

### Step 3: 判断待ちの行を待つ行は回し始めない
- [auto] s3-c1: リポジトリのルートで準備 M をする。ただし commit の前に、写しの一覧 `daihon/scenarios.md` の `### セッション` の行の直後に ``- `handoff-note` [P2] @solo-dev: 引き継ぎにひとことを添える`` と補助行 `  - after: session-handoff` を足し、詳細 `daihon/scenarios/handoff-note.md`（`## 概要` に 1 行、`## 要件` に `r1` を 1 つ、`## ステップ` に `r1` を覆う `[auto]` のチェック 1 つ。形式チェックが通るもの）を書き、`daihon/state/fix-queue.json` の `entries` の末尾に `{"scenario":"handoff-note","checks":[],"at":"2026-12-06T00:01:00+09:00","reason":"build"}` を足す。`kantoku auto-fix --enable --worker "cmd:sh $T/doc.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`.auto_fix.repos[0].decisions` の長さが 1 になるまで（最大 60 秒）待ち、`sleep 5` のあと `kantoku daemon status --json > "$T/st.json"` と `kantoku daemon status > "$T/st.txt"` を実行して、デーモンを止める → `$T/calls` がちょうど 1 行（`handoff-note` は回っていない）。`st.json` の `.auto_fix.repos[0].after_decision` に、`scenario` が `handoff-note` で `waits_for` が `session-handoff` の要素がある。`st.txt` に、`handoff-note` と `session-handoff` と `判断待ち` を含む行がある。`.kantoku/notifications.jsonl` に `handoff-note` を含む行が無い
  - covers: r5
  - title: 判断待ちの行を待つ行は、判断が決まるまで回し始めない

### Step 4: README と、前からあるテスト
- [auto] s4-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読み、`Kantoku/README.md` のコードブロックの外の行に `grep -nP '[\x{3040}-\x{30FF}]'` を当てる → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）があり、その節に `merge_conflict`・`merge_recheck_failed`・`decision_conflict`・`merges_cleanly`・`after_decision`・`state/` がある。日本語の節に、状態の記録は文字で merge せずに見張り直して付け直すこと、製品のファイルがぶつかったら行を止めずに順番待ちに戻すこと、判断待ちの行を待つ行は回し始めないことが書いてあり、英語の節にも同じことが英語で書いてある。grep は 1 行も出さない
  - covers: r6
  - title: README で、ぶつかったときの扱いと、状態の記録の入れ方が読める
- [auto] s4-c2: リポジトリのルートで、`git -C Kantoku diff 2f6e6a0 -- crates` のうち、テストのコードの行（`tests/` の下の `.rs` のファイルの行と、ほかの `.rs` のファイルの `#[cfg(test)]` の付いた `mod` の中の行と `#[test]` の付いた関数の中の行。消えた行がどれに当たるかは 2f6e6a0 のファイルで決める）だけを読み、2f6e6a0 の `Kantoku/crates` の各ファイルの `#[test]` の付いた関数の名前と、今のそれを比べる → 2f6e6a0 にあったテストの名前が全部今も残っている。テストのコードで消えた・書き換わった行が無い。差分に `#[ignore]` を足した行が無い
  - covers: r7
  - title: 前からある Kantoku のテストは、消えず、書き換わっていない

## メモ
- **頼み**（2026-12-11 の夜。とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの。代理の答えではない）: GitHub の Issue #89 を直す行を、詳細つきで書く。とりまとめ役の読みは「Issue の案 3 が芯。案 2・4 は、ぶつかったときの出し方」。
- **事実**（とりまとめ役と、Sakka が Kantoku のコードを読んで確かめたもの）: ページで `dev に入れる` が選ばれると、デーモンは作業中のフォルダで早送りでない merge を打ち、失敗すると merge をやめて、知らせ `merge_failed` を書き、その行を止める（`kantoku auto-fix --release` で外れる）。聞かずに入れるときの失敗も同じ道を通る。デーモンは回し始めるときに `after` を見ない（`after` を見るのは順番待ちに入れるときだけ）。
- **Issue の案との対応**（Sakka の判断）: 案 3 → r1。案 4 → r3（止めずに順番待ちに戻す）。案 2 → r4（デーモンの様子と知らせ。判断待ちのままオーナーが選ぶ形は、聞きたかったこと Q-4 のお勧めで、12/12 の 11 時台にオーナーがお勧めのままで決めた）。案 1（判断待ちがあるあいだ、そのリポジトリのほかの行を始めない）は入れず、判断待ちの行を `after` で直に待つ行だけを止める形にした（r5。Issue のコメントの、待つ行が同じ所を作り直した件に当たる所だけ）。案 1 のままだと、次の daemon-parallel で並べて回す意味がなくなるため。
- **見張り直しを merge の判断に使う**（r2。Sakka の判断）: 状態を付け直すために見張り直すなら、その結果で「入れてよいか」も言い切れる。2026-12-04 のオーナーの言葉（fix-in-parallel のメモ）「あとから入るほうは、先に入った分を取り込んでから台本全体を見張り直し、その結果で merge してよいかを言い切る」に合わせた。見張り直しはモデルを使わないので、検証待ちのチェック（再実行用スクリプトの無いもの）は検証待ちのまま残る。担当のシナリオに検証待ちが残ると入らない（daemon-merge-all-auto と同じ線）。
- **どちらのファイルを取るか**（r1）: 両方が変えた状態のファイルを `dev` の側にするのは、`dev` には人の記録（承認・人の確認）が入っていることがあり、それを消さないため。ブランチだけが変えたファイル（強いモデルが作った新しい再実行用スクリプトなど）は残る。どちらを取っても、すぐあとに見張り直すので、チェックの結果は入れたあとの中身のものになる。
- **見張り直しの記録を merge の commit に入れる**（r1）: 後ろに別の commit を足すと、`dev` の先頭が親 1 つの commit になり、daemon-auto-merge の s1-c1（`dev` の先頭に親が 2 つ）が落ちるため。
- **ページのカード**: 判断待ちの発見は書き換えない決まり（形式の仕様 18.5）で、カードを消せるのはオーナーの選んだ記録と仕分けだけ（Daihon の `choice.rs` を読んだ）。そのため、入らなくなったことはカードには出さず、デーモンの様子と知らせに出す（Q-5。お勧めのとおりに書き、12/12 の 11 時台にオーナーがお勧めのままで決めた）。カードの `dev に入れる` を選んでも、r4・r3 のとおり順番待ちに戻るので、行は止まらない。
- **確かめ方**: s1-c1 は、別の直しが先に入ったことを、`dev` の上での見張り（`--force` で全部のスクリプトを走らせ、記録の日時が変わる）と、製品のファイル 1 つの commit で作る。ぶつかるのが状態の記録だけであることを、`git merge-tree` で期待の中で確かめる（2.38 より古い git にはこの口が無い。手元の git は足りる見込み。Sakka の読み）。s1-c2 は、入れたあとに担当のシナリオが通らなくなることを、`dev` の側の再実行用スクリプトの頭（1 行目のすぐあと）に落ちる 1 行を差し込んで作る（末尾に足すと、途中の `exit 0` で抜けて効かないことがあるため）（写しの中の試験の準備で、台本の書き手の決まりには当たらない）。s3-c1 は、写しの一覧に `after` で `session-handoff` を待つ行を足す。どれも一時フォルダの写しの中だけで、見本の原本は変えない。ポート 18815〜18817 は、ほかのチェックが使っていない番号。
- **直す前のコードで落ちるか**（オーナーの決まり）: s1-c1 は、直す前は状態の記録のぶつかりで merge が失敗し、行が止まる（`merge_failed`）ので落ちる。s1-c2 は、直す前は見張り直さずにそのまま入れる（`dev` が動く）ので落ちる。s2-c1 は、直す前は `merges_cleanly` も `decision_conflict` も無く、選ぶと行が止まるので落ちる。s3-c1 は、直す前はデーモンが `after` を見ずに `handoff-note` を回すので `$T/calls` が 2 行になり落ちる。s4-c1 は、直す前の README に語が無いので落ちる。s4-c2 は**守りのチェック**で、直す前でも通る。
- **リスクフラグ**（Sakka が条件に 1 つずつ当てた）: どれにも当たらない（1 台の機械の中で、git とデーモンの振る舞い。git の操作は `third-party-app` に数えない。ページの見た目は変えないので 2 台をまたがない）。先行調査は作らない。
- **作る順**: daemon-merge-doc-edits のあと（after で縛った。直すファイル〔`auto_merge.rs`・`auto_fix.rs`〕が重なるため）。daemon-parallel は、この行のあと。
- **前からあるチェック**: daemon-auto-merge のメモの「`dev に入れる` を選んだあとで `dev` が先に進んでいてぶつかったら、行を止める形を勧める（チェックは置いていない）」は、この行の r3 で置き換わる。そのことを見るチェックは前から無いので、前からあるチェックの文は変えていない。
- 別のプロジェクトの中身（製品、行の名前、ファイルの名前）は書いていない。

## 変更の要約
- 2026-12-12: 状態の記録を文字で merge せずに見張り直し、ぶつかっても止めずに作り直す確かめを書いた
