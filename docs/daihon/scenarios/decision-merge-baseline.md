---
id: decision-merge-baseline
---

## 概要
デーモンだけで回す本物のプロジェクトで、修正ループが「merge してよい」で終わったが、締めの一覧に出たものがあり、オーナーの判断を待った。オーナーがページで「dev に入れる」を選び、デーモンが直しのブランチを dev に入れた。同じ行に足されたチェックがあったので、デーモンはすぐもう 1 回回したが、その回もまた判断待ちになった（GitHub の Issue #84）。締めの一覧の「今回足した・変えたチェックのうち着手前から通っていたもの」に、前の回で通ったチェックが全部出たため。どれも、そのあと足しても変えてもいなかった。
締めの一覧は、通っているチェックのうち、いまの定義での最初の記録が「最後に merge した時点の控え」の日時より新しいものを、今回足した・変えたものと数える。ところが、直しのブランチを dev に入れても、その控えは新しくならない。そのため、次の回は、前の回より前の時点と比べて、前の回で通ったチェックを今回足したものと数える。
オーナーの今夜の進め方の決まり（12/9）「詰まったときは、読むだけで原因を調べ、道具の側なら Gekidan の Issue と直しの行に、台本の側なら Sakka への頼みにする。」（この行は、その決まりで道具の側の直しの行にした）
この行では、直しのブランチを dev に入れたら控えを新しくし、オーナーが受け入れた直しのあと、実のない理由でまた判断待ちにならないようにする。

## 要件
- r1: 修正ループの直しのブランチを dev に入れたとき（ページの判断の「dev に入れる」で入れたときも、締めの一覧が空でデーモンが自分で入れたときも）、最後に merge した時点の控え（`.kantoku/merged-baseline.json`）を、入れた時点のものに新しくする
- r2: dev に入れたあとの、同じリポジトリの次の修正ループの締めの一覧の「今回足した・変えたチェックのうち着手前から通っていたもの」に、入れた時点までに通ったチェック（入れたあとに足しても変えてもいないもの）は出ない。そのチェックだけが理由で判断待ちにならない
- r3: 入れたあとに足した・変えたチェックで、次の回の着手前に通っていたものは、今までどおりその欄に出る（fix-hints-new-and-inline の印は変わらない）

## ステップ

### Step 1: ページの判断で入れたあとの次の回
- [auto] s1-c1: （この確認で作る見本の写しは、commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで daemon-auto-merge の s2-c1 と同じ準備（写しの `.daihon.toml` に `[auto_merge]` と `doc_edits = false` を足して、文書だけの直しを今までどおり判断待ちにすることを含む）をする。ただし偽の開発役は 1 つ `$T/two.sh` にし、呼ばれたとき `$T/calls` がまだ無ければ daemon-auto-merge の s2-c1 の `$T/doc.sh` と同じこと（`touch fixed.txt` と `echo more >> notes.md`）を、あれば `touch fixed2.txt` だけをして（どちらも、そのあと `$T/calls` に 1 行足す）、`KANTOKU_SUMMARY:` の行を出す。準備のうち commit の前に、写しの `daihon/scenarios/session-handoff.md` の末尾に `- [auto] s2-c3: 空の SAMPLE_CLI_HOME で sample-cli init alpha を実行する → 終了コード 0 で終わる` を足す。base の commit のあと、script-keep-mark の s1-c1 の偽の強いモデル（`FAKE_MODE=good`）を `$T/fake-strong.sh` に作り、写しで `FAKE_MODE=good KANTOKU_STRONG_MODEL="cmd:sh $T/fake-strong.sh" kantoku watch --once --scenario session-handoff --ignore-dependencies > /dev/null 2>&1`（`SAMPLE_CLI_FULL` は付けない。見本の `session-handoff` は検証待ちの `session-start/s1-c3` に依存しているので、依存を無視させる）を打って `s2-c3` の再実行用スクリプトを置かせ、`jq 'del(.checks["s2-c3"])'` で写しの `daihon/state/scenarios/session-handoff.json` から `s2-c3` の記録だけを除き、`git add daihon && git commit -qm placed` を打つ（`.kantoku/` は commit しない）（スクリプトは置いたまま、`s2-c3` の初めての「通った」が 1 回目の修正ループの中で付くようにする）。daemon-auto-merge の s2-c3 と同じ流れで、1 回目の判断待ちを、ページの `dev に入れる` で受け入れ（ポートは `18821`）、`.auto_fix.repos[0].decisions` が空になるまで待ち、そのときの `.auto_fix.repos[0].last.at` を `$T/at1` に控えて、デーモンを止める。続けて写しの `session-handoff.md` の末尾に `- [auto] s2-c4: 空の SAMPLE_CLI_HOME で sample-cli init beta を実行する → 終了コード 0 で終わる` を足し、さっきと同じ偽の強いモデルの見張り（`--ignore-dependencies` つき）を `SAMPLE_CLI_FULL=1` を付けて打って `s2-c4` のスクリプトを置かせ、写しの `daihon/state/scenarios/session-handoff.json` の `s2-c4` の記録を、`jq '.checks["s2-c4"].result |= (.state = "failed" | .evidence.summary = "準備で落ちたことにした")'` で落ちたものに書き換え（スクリプトは置いたまま。2 回目は、落ちているチェックとして開発役が呼ばれ、そのあとの確かめでスクリプトが通る）、写しの `daihon/state/fix-queue.json` を `{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c4"],"at":"2026-12-09T00:00:00+09:00"}]}` にして（daemon-auto-fix の準備 A と同じ、前から落ちていた形。`kantoku fix --enqueue` は見本の依存と未承認のペルソナ `two-machine-dev` で断るので使わない）、`git add daihon && git commit -qm second` を打つ。`SAMPLE_CLI_FULL=1 kantoku daemon start` を実行して、`$T/calls` が 2 行になり、さらに `.auto_fix.repos[0].last.at` が `$T/at1` と違い、`last.outcome` が `merged` か `decision` になるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st2.json"` を実行して、デーモンを止める → 1 回目のあと、写しの `daihon/state/scenarios/session-handoff.json` で `s2-c3` が `passed` だった（2 回目を始める前に控えて確かめる）。`st2.json` の `.auto_fix.repos[0].last.outcome` が `merged` で、`.auto_fix.repos[0].decisions` が空。`git ls-tree -r --name-only dev` に `fixed2.txt` がある。`.kantoku/notifications.jsonl` の `data.reason` が `owner_decision` の行はちょうど 1 つ（1 回目の分だけ）。`daihon/state/findings/` の、`kind` が `stuck` で `summary` と `detail` をつないだ文に `今回足した・変えたチェックのうち着手前から通っていたもの` があるファイルのどれにも、`s2-c3` が無い
  - covers: r1, r2
  - title: ページで受け入れた直しのあと、次の回は前の回で通ったチェックで判断待ちにならない

### Step 2: 自動で入れたあとの次の回と、入れたあとに足したチェック
- [auto] s2-c1: （この確認で作る見本の写しは、commit の前に、fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除いておく）リポジトリのルートで、s1-c1 と同じ準備をする。ただし `notes.md` は足さず、偽の開発役 `$T/two.sh` は、1 回目は `touch fixed.txt` だけを、2 回目からは `touch fixed2.txt` だけをする。1 回目は判断待ちにならずにデーモンが自分で dev に入れるので、`.auto_fix.repos[0].last.outcome` が `merged` になるまで（最大 60 秒）待ってデーモンを止める。続けて写しの `session-handoff.md` の末尾に、s1-c1 の `s2-c4` と、`- [auto] s2-c5: 空の SAMPLE_CLI_HOME で sample-cli init gamma を実行する → 終了コード 0 で終わる` の 2 行を足し、s1-c1 と同じ偽の強いモデルの見張り（`--ignore-dependencies` つき）を `SAMPLE_CLI_FULL=1` を付けて打って 2 つのスクリプトを置かせ、`s2-c5` の記録だけを s1-c1 と同じ `jq` で落ちたものに書き換え（`s2-c4` は「通った」のまま残す）、写しの `daihon/state/fix-queue.json` を s1-c1 と同じ形で `checks` だけを `["s2-c5"]` にして、`git add daihon && git commit -qm second` を打つ。s1-c1 と同じくデーモンを起動して、`$T/calls` が 2 行になり、さらに `.auto_fix.repos[0].decisions` の長さが 1 になるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st2.json"` を実行して、デーモンを止める → `st2.json` の `.auto_fix.repos[0].decisions` の長さが 1 で、その `finding` の発見ファイルの `summary` と `detail` をつないだ文に、`今回足した・変えたチェックのうち着手前から通っていたもの` と `s2-c4` を含む行があり、その行に `s2-c3` も `s2-c5` も無い
  - covers: r1, r2, r3
  - title: 自動で入れたあとも前の回のチェックは出ず、入れたあとに足して通ったものは出る

## メモ
- 2026-12-09: とりまとめ役の依頼で詳細を書いた。GitHub の Issue #84。事実と原因はとりまとめ役がソースを読んで確かめたもの（`crates/kantoku-core/src/agent_runs/review_hints.rs` の `ChecksBefore::capture_with_merged_at`、`crates/kantoku-core/src/auto_fix.rs` の `apply_decisions` → `auto_merge::merge_into_dev`）。本物のプロジェクトの名前と中身は書いていない。
- **自動で入れる道も控えを新しくしていない見込み**（Sakka がソースを読んだ見立て。とりまとめ役の事実とは違う所）: 控え（`.kantoku/merged-baseline.json`）を書くのは、`crates/kantoku-core/src/agent_runs/recheck.rs` の `Baseline::capture_for_fix`（修正ループを始めるときに、merge していない変更が無ければ書く）だけで、`merge_into_dev` は、自動で入れる道（`auto_fix.rs` の 1830 行あたり）と判断で入れる道の両方から呼ばれ、どちらも控えに触らない。次の回の締めは、控えを書き換える前の日時（前の回を始めた時点）を読むので、自動で入れたあとも同じことが起きるはず。そのため r1 は両方の道で控えを新しくすると書き、s2-c1 で自動で入れる道も見る。**もし直す前の道具で s2-c1 が通ったら**（自動で入れる道は別の仕組みで守られていた）、足した確認が直す前に通ったことになるので、merge せずに Sakka に戻してほしい（s2-c1 を、r3 だけを見る形に直す）。
- 控えの「落ちていたチェック」（`failed`）を入れた時点で取り直すかは、作る側に任せた（recheck-base-merged の「前から落ちていた」の見分けに使う）。dev に入れた時点の作業中のフォルダは入れた中身なので、その時点の落ちを控えるのが自然、という見当だけ書いておく。
- 判断待ちを「修正ループの順番待ちに戻す」「このシナリオを止める」で扱ったとき（dev に入れなかったとき）は控えを変えない見込みだが、確かめる確認は書いていない（直す前の道具でも通ってしまうため）。
- s1-c1 の準備で `s2-c3` のスクリプトを先に置き、記録だけを除くのは、デーモンの修正ループが本物の強いモデルを使わない（`KANTOKU_STRONG_MODEL=none`）まま、1 回目の中で `s2-c3` の初めての「通った」を付けさせるため。記録を除くのは一時フォルダの写しの中の準備で、人の記録ではない。2 回目で `s2-c4` を足して順番待ちに入れるのは、本物の流れ（同じ行に足されたチェックがあって、もう 1 回回した）に合わせたもの。`s2-c4` は 2 回目の着手前には落ちた記録なので、s1-c1 では「着手前から通っていた」に出ない（下の「2026-12-09 夜（2 回め）」）。
- s2-c1 は、入れたあとに足した `s2-c4` を 2 回目の前に通しておくことで、入れたあとに足して着手前から通っていたチェックが今までどおり出ること（r3）を見る。2 回目は `s2-c4` が出るので判断待ちになる（これは正しい振る舞い）。`s2-c5` を落ちた記録で足すのは、2 回目に開発役を呼ばせるため（下の「2026-12-09 夜（2 回め）」）。
- 本物のモデルは呼ばない（偽の開発役、偽の強いモデル、デーモンは試し用の状態フォルダ。daemon-auto-fix の準備 A の `KANTOKU_STATE_DIR`）。
- 直す前の道具では、s1-c1 は 2 回目の締めの一覧に `s2-c3` が出て、また判断待ちになる（`owner_decision` が 2 つ、`last.outcome` が `decision`）ので落ちる。s2-c1 は 2 回目の欄に `s2-c3` も出るので落ちる見込み（上の見立て）。
- 2026-12-09 夜: 最初の形では、準備の見張り `kantoku watch --once --scenario session-handoff` が、見本の依存（`session-handoff` は `session-start` に依存し、`session-start/s1-c3` は記録もスクリプトも無い検証待ち）で「依存が満たされていない」と断った。そのため `s2-c3` のスクリプトが置かれず、直す前の道具でも準備の所で落ちていた。確かめたい中身（次の回の締めの一覧）まで届いていなかった（修正ループが台本の側として止めた。発見 `f-20261209-decision-merge-baseline-stuck-1`）。とりまとめ役の依頼（オーナーの今夜の決まり「要件の意味を変えないチェックの手直しは Sakka に頼んで進める」による。代理の答え）を受けて、準備だけを次のように直した。要件と期待は変えていない。
  - 準備の見張りには `--ignore-dependencies` を付ける（Sakka がソースを読んで確かめた: `kantoku watch` のこの指定は、`--scenario` と一緒に使え、依存が満たされていない行も確かめる。デーモンの修正ループとその最後の見張り直しは、もともと依存を無視している）。
  - 2 回目の順番待ちは `kantoku fix --enqueue` で入れず、写しの `fix-queue.json` に `reason` が `build` の項目を書いて commit する。`--enqueue` は依存と、使うペルソナ `two-machine-dev` が未承認であることで断る。一方、デーモンが順番待ちから選ぶ条件は、止めたシナリオ・判断待ち・置かれなかった回の発見だけで、依存も承認も見ない（Sakka の読み）。daemon-auto-fix の準備 A と同じく、順番待ちを手で書く形にした。`reason` を書かない項目は「前から落ちていた」と読まれ、落ちたチェックが無いと順番待ちから外れるので、`build` は必ず書く（開発役の診断で、手で書いた順番待ちをデーモンが回し始めなかったのは、これが理由の見込み）。
  - ペルソナの承認や依存先の記録を写しで補う形はとらなかった。承認は人だけが打つ決まりで、記録を作るのは「通った」をこしらえることになるため。
  - 直す前の道具では、2 回目の締めの一覧の「今回足した・変えたチェックのうち着手前から通っていたもの」に `s2-c3` が出て判断待ちになるので、s1-c1 も s2-c1 も期待の所で落ちる見込み（準備の途中では止まらない）。
- 2026-12-09 夜（2 回め）: **開発役が要件に無い変更を足したので、とりまとめ役は入れなかった**。2 回目の修正ループで 2 つの確認は通ったが、開発役は r1 のほかに「`kantoku fix --scenario` で名指ししたシナリオが順番待ちに『作る』で入っていれば、検証待ちを確かめる前に開発役に作らせる」変更を足していた（デーモンは順番待ちから選んだシナリオを名指しして回すので、デーモンの全部の回に効く）。r1〜r3 のどれにも無い。原因は確認の準備: 2 回目に足したチェックを「記録なし（検証待ち）」で置いたので、名指しの修正ループは開発役を呼ぶ前に強いモデルで確かめようとし、強いモデルが無い（`KANTOKU_STRONG_MODEL=none`）ため確かめられずに `merge_blocked` で終わっていた（直す前の道具で落ちた理由が、確かめたい締めの一覧ではなかった）。とりまとめ役の依頼（代理の答え）を受けて、準備だけを次のように直した。要件と期待は変えていない。
  - 2 回目に足したチェック（s1-c1 の `s2-c4`、s2-c1 の `s2-c5`）は、スクリプトを置いたまま記録を「落ちた」に書き換える。名指しの修正ループは、落ちているチェックがあれば検証待ちを先に確かめずに開発役を呼ぶ（Sakka が `agent_runs/fix.rs` の `verify_pending_first` を読んで確かめた）。開発役のあとの確かめでスクリプト（`echo ok`）が通るので、強いモデルが無くても締めまで進む。見本の `session-handoff/s2-c1`（落ちた記録で、試験台では通る）を daemon-auto-fix の準備 A が使うのと同じ形。
  - 記録を書き換えるのは一時フォルダの写しの中の準備で、人の記録ではなく、「通った」をこしらえるものでもない。落ちた記録には `summary` が要るので、`準備で落ちたことにした` を入れる。
  - 順番待ちは、`reason` を書かない前から落ちていた形（`checks` に落ちたことにしたチェック）にした。デーモンが順番待ちから選ぶ条件は依存も承認も見ないので、前の「作る」の形でなくても選ばれる。前の夜のメモの「`build` は必ず書く」は、記録なしで置いていたときの話で、この形では当てはまらない。
  - s1-c1 は、1 回目のあとも `last.outcome` が `merged` のまま残るので、1 回目のあとの `last.at` を控え、それと違うものになるまで待つ形にした（1 回目の値を 2 回目の結果と取り違えないため）。
  - 落ちたことにしたチェックは着手前に通っていないので、「着手前から通っていたもの」に出ない。直す前の道具では `s2-c3`（1 回目の中で初めて通った）が出て判断待ちになり、s1-c1 も s2-c1 も期待の所で落ちる。直したあとは、s1-c1 は欄が空になって自動で dev に入り、s2-c1 は `s2-c4`（入れたあとに通した）だけが出る。
- ポートは `18821`。daemon-auto-merge の `18811`〜`18814` と重ならない。
- after は daemon-auto-merge（判断待ちと dev に入れる流れの上に足す）と fix-hints-new-and-inline（「今回足した・変えた」の印の上に足す）。Issue #82 の行とは直す所が重ならないので縛らない。作る順は一覧の並び（#82 の行のあと）。
- リスクフラグ: `multi-machine` は立てない。ページは使うが、確かめは同じ機械の `curl` で行い、別の機械のブラウザに頼らない（view-jump-to-todo と同じ扱い）。ほかの条件にも当たらない。
- 2026-12-11（daemon-merge-doc-edits を書いたとき）: s1-c1 の準備に、写しの `.daihon.toml` の `[auto_merge]` と `doc_edits = false` を足した（daemon-auto-merge の s2-c1 と同じ）。daemon-merge-doc-edits が入ると、1 回目の `notes.md` を書き足すだけの直しが聞かれずに dev に入り、1 回目の判断待ちが作れなくなるため。期待は変えていない。古い道具はこのキーを読まないので、直す前の道具でも通る。s2-c1 は文書を変えないので変えていない（準備を名前で呼ぶだけで、設定があっても結果は同じ）。

## 変更の要約
- 2026-12-09: 判断で dev に入れたあと、次の回が前の回のチェックで判断待ちにならない確認を書いた
- 2026-12-09: 2 つの確認の準備を、見本の依存と未承認のペルソナで止まらない形に直した
- 2026-12-09: 2 回目に足すチェックを落ちた記録で置き、強いモデルなしで締めまで進む形にした
- 2026-12-11: 1 回目の判断待ちを、文書だけの直しを今までどおり聞く設定で作る形にした
