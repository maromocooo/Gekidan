---
id: decision-merged-by-hand
---

## 概要
デーモンの判断待ちは、ページのカードで選ばれるまで、そのまま残る（daemon-auto-merge）。ところが、人が判断待ちのブランチを手で dev に入れても、デーモンは「入った」と分からず、判断待ちが残る。判断待ちの発見を仕分けると、ページからカードが消えるので、選ぶ口がなくなり、判断待ちを外せなくなる（GitHub の Issue #95）。判断待ちのあいだ、その行は回らず、その行を待つ行も回し始めない（auto-fix-branches-merge）。
オーナーの自律の線（12/11）では、オーナーの手が要るのは、ペルソナとシナリオを決める所、外に出る操作と戻せない操作、最後に実物を触る所の 3 つだけ。
この行では、判断待ちのブランチがもう dev に入っていたら、デーモンが自分で判断待ちを外し、入ったものとして扱う。仕分けてカードが消えた判断待ちは、デーモンの様子にそう出て、止めを外すコマンドで外せる。

## 要件
- r1: デーモンは見るたびに、判断待ちのブランチの先頭が、いまの `dev` の先頭の祖先かを確かめる。祖先なら（人が手で `dev` に入れた）、その判断待ちを外し、その行をまた回す対象にも止めた行にもせず、`dev` に入ったものとして扱う。知らせ（`.kantoku/notifications.jsonl` の `kind` が `auto_fix` の行）に、`data.reason` が `merged_by_hand`、`data.branch` にブランチの名前、`data.scenario` にシナリオがあり、本文に `手で dev に入った` の語がある行が 1 回だけ書かれる。`kantoku daemon status --json` の `.auto_fix.repos[].last.outcome` が `merged` になる。デーモンはこのとき git を書き換えない
- r2: 判断待ちの発見が台本の `triage.md` で仕分けられていて（`applied` でも `declined` でも）、ページで選ばれた記録が無いときは、`kantoku daemon status --json` の `.auto_fix.repos[].decisions[]` の `triaged` が `true` になり、人が読む `kantoku daemon status` の判断待ちの行に、カードがページに出ないことと、外すコマンド `kantoku auto-fix --release <シナリオ>` が出る。それ以外の判断待ちの `triaged` は `false`
- r3: `kantoku auto-fix --release <シナリオ>` は、今までのこと（入れられずに終わった回を 0 に戻し、止めを外す）に加えて、そのシナリオの判断待ちを外し（ブランチは残す）、また回す対象に戻す。判断待ちを外したときは、出力に `判断待ちを外しました` の語とブランチの名前が出る
- r4: Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、手で `dev` に入れた判断待ちはデーモンが外すこと、仕分けてカードが消えた判断待ちは `kantoku daemon status` に出て `kantoku auto-fix --release` で外せることが書いてある。英語の README のコードブロックの外にひらがなとカタカナを書かない
- r5: 作る側への決まり: Kantoku の 2f6e6a0（2026-12-11 の Gekidan の `dev` が指す commit）にあったテストのコード（`tests/` の下のファイル、`#[cfg(test)]` の `mod` の中、`#[test]` の関数の中）の行を、消さない・書き換えない。前からあるテストが通らなくなる作りになりそうなら、書き換えずに止まって、テストの名前を作業の報告に書く

## ステップ

### Step 1: 手で dev に入れた判断待ちは、デーモンが外す
- [auto] s1-c1: リポジトリのルートで、daemon-auto-merge の s2-c1 と同じ準備（fix-verdict-all-auto の準備 H で `session-handoff/s1-c1` を除くこと、`notes.md`、写しの `.daihon.toml` の `doc_edits = false`、偽の開発役 `$T/doc.sh` を含む）と流れで判断待ちを置かせる（デーモンは止めない）。`$T/w` で `git merge --no-ff --no-edit auto-fix/session-handoff` を打ち（人が手で入れた、に見立てる）、`M=$(git -C "$T/w" rev-parse dev)` を控える。`.auto_fix.repos[0].decisions` が空になるまで（最大 20 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める → 20 秒のうちに `decisions` が空になる。`git rev-parse dev` が `M` と同じ（デーモンは git を書き換えていない）。`.kantoku/notifications.jsonl` に、`data.reason` が `merged_by_hand` で、`data.branch` が `auto-fix/session-handoff`、本文に `手で dev に入った` がある行がちょうど 1 つある。`st.json` の `.auto_fix.repos[0].last.outcome` が `merged` で、`session-handoff` の `stopped` が `false`。`$T/calls` は 1 行のまま
  - covers: r1
  - title: 判断待ちのブランチを手で dev に入れると、デーモンがそれに気づいて判断待ちを外す

### Step 2: 仕分けて消えたカードの判断待ちを外せる
- [auto] s2-c1: リポジトリのルートで s1-c1 と同じ準備と流れで判断待ちを置かせ、`F=$(kantoku daemon status --json | jq -r '.auto_fix.repos[0].decisions[0].finding')` を控える。写しの `daihon/triage.md` の末尾に ``- `<F の値>` [declined]: 試しの仕分け`` の 1 行を足し（無ければ作る）、`$T/w` で `git add daihon/triage.md` と `git -c user.name=t -c user.email=t@example.invalid commit -q -m 試しの仕分け` を打って commit する（Sakka が仕分けを書いて commit する、ふだんの流れに見立てる。commit していない変更があるとデーモンは `dirty` で待つため）。`sleep 3` のあと `kantoku daemon status --json > "$T/st1.json"` と `kantoku daemon status > "$T/st1.txt"` を実行する。続けて `$T/w` で `kantoku auto-fix --release session-handoff > "$T/rel.txt"; echo "exit=$?" >> "$T/rel.txt"` を実行し、`$T/calls` が 2 行になるまで（最大 30 秒）待って、デーモンを止める → `st1.json` の `.auto_fix.repos[0].decisions[0].triaged` が `true`。`st1.txt` に、`session-handoff` と `kantoku auto-fix --release session-handoff` を含む行がある。`rel.txt` に `exit=0` と `判断待ちを外しました` と `auto-fix/session-handoff` がある。`$T/calls` が 30 秒のうちに 2 行になる（また回った）。`git rev-parse --verify -q auto-fix/session-handoff` が成功する（ブランチは残っている）
  - covers: r2, r3
  - title: 仕分けてカードが消えた判断待ちは、様子に出て、止めを外すコマンドで外れる

### Step 3: README と、前からあるテスト
- [auto] s3-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読み、`Kantoku/README.md` のコードブロックの外の行に `grep -nP '[\x{3040}-\x{30FF}]'` を当てる → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）があり、その節に `merged_by_hand`・`triaged`・`--release` がある。日本語の節に、手で `dev` に入れた判断待ちはデーモンが外すことと、仕分けてカードが消えた判断待ちは `--release` で外せることが書いてあり、英語の節にも同じことが英語で書いてある。grep は 1 行も出さない
  - covers: r4
  - title: README で、手で入れた判断待ちと、仕分けた判断待ちの外し方が読める
- [auto] s3-c2: リポジトリのルートで、`git -C Kantoku diff 2f6e6a0 -- crates` のうち、テストのコードの行（`tests/` の下の `.rs` のファイルの行と、ほかの `.rs` のファイルの `#[cfg(test)]` の付いた `mod` の中の行と `#[test]` の付いた関数の中の行。消えた行がどれに当たるかは 2f6e6a0 のファイルで決める）だけを読み、2f6e6a0 の `Kantoku/crates` の各ファイルの `#[test]` の付いた関数の名前と、今のそれを比べる → 2f6e6a0 にあったテストの名前が全部今も残っている。テストのコードで消えた・書き換わった行が無い（ただし、オーナーが kantoku-prompt-not-arg の Q-e で名指しで認めた、偽のエージェントが頼みを読む 8 行の書き換えは数えない。8 行とは、`crates/kantoku-core/tests/common/e2e.rs`・`crates/kantoku-core/tests/parallel_parts.rs`・`crates/kantoku-core/tests/clarify_and_notify.rs` で消えた行が `for a in "$@"; do last="$a"; done` か `prompt="${{last#--print=}}"` のもの（前後の空白を除いて比べる）と、`crates/kantoku-core/tests/phase1_capabilities.rs` で消えた行が `let worker_script = r##"for a in "$@"; do last="$a"; done` か `prompt="${last#--print=}"` のもの。どれも、そのファイルで 1 回だけ数えない。ほかの行は今までどおり数える）。差分に `#[ignore]` を足した行が無い
  - covers: r5
  - title: 前からある Kantoku のテストは、消えず、書き換わっていない

## メモ
- **頼み**（2026-12-11 の夜。とりまとめ役の依頼）: Issue #95 の「枝がもう `dev` に入っていたら、判断待ちを自分で外す」を、Issue #89 の行に入れるか別の行にするかは任せる、とのこと。auto-fix-branches-merge が大きくなるので、別の行にした（Sakka の判断）。直すファイルが重なる（`auto_fix.rs`・`auto_merge.rs`）ので、after で auto-fix-branches-merge に縛った。daemon-parallel とは縛っていない（どちらが先でもよい。とりまとめ役が順を決める）。
- **事実**（Sakka が Kantoku のコードを読んで確かめたもの）: デーモンは、判断待ちのブランチが `dev` に入ったかを確かめていない。判断待ちを外すのは、ページで選ばれた記録（`from` が `human` で `answers` と `choice` のある発見）を読んだときだけ。`kantoku auto-fix --release` は、入れられずに終わった回と止めを戻すが、判断待ちには触らない。ページのカードは、選んだ記録か `triage.md` の仕分けがあると出なくなる（Daihon の `choice.rs`）。
- **仕分けた判断待ちの扱い**（r2・r3）: デーモンが仕分けを見て自分で何かを選ぶ形にはせず、様子に出して、オーナー（かとりまとめ役）が `--release` で外す形にした（Q-8。お勧めのとおりに書き、12/12 の 11 時台にオーナーがお勧めのままで決めた）。仕分けの `declined`・`applied` は Sakka が台本をどう扱ったかの記録で、直しを入れるかの答えではないため。`--release` は目印 `DAIHON_AGENT` のある所からは今までどおり断る（daemon-auto-fix の r15）。
- **手で入れたときの扱い**（r1）: `merged` として扱うので、行は順番待ちの決まり（daemon-auto-fix）どおりに外れるか残る。チェックは、デーモンが git を書き換えず、また回さないことを見る。
- **確かめ方**: daemon-auto-merge の s2-c1 の準備で判断待ちを作り、s1-c1 は写しの中で人が手で merge したことに、s2-c1 は写しの `triage.md` に仕分けの 1 行を足して commit したことに見立てる（一時フォルダの写しの中の試験の準備。台本の書き手の決まりには当たらない）。どちらも、ほかのチェックと同じく目印 `DAIHON_AGENT` があると `kantoku auto-fix --enable` が断られるので、再実行用スクリプトは目印があるときは 77 で抜ける形になる（前からある daemon のチェックと同じ）。
- **直す前のコードで落ちるか**（オーナーの決まり）: s1-c1 は、直す前は判断待ちが外れない（`decisions` が空にならない）ので落ちる。s2-c1 は、直す前は `triaged` が無く、`--release` が判断待ちを外さない（仕分けの 1 行を commit したあとで `dirty` の待ちは無くても、また回らない）ので落ちる。s3-c1 は、直す前の README に語が無いので落ちる。s3-c2 は**守りのチェック**で、直す前でも通る。
- **リスクフラグ**（Sakka が条件に 1 つずつ当てた）: どれにも当たらない（1 台の機械の中で、デーモンと git の振る舞い。ページの見た目は変えないので 2 台をまたがない）。先行調査は作らない。
- **仕分けの 1 行の commit**（2026-12-12。発見 `f-20261212-decision-merged-by-hand-stuck-1` の仕分け）: s2-c1 は写しの `triage.md` を書き換えたまま commit していなかったので、前からある決まり（commit していない変更があればデーモンは `dirty` で待つ。台本の `state/`・`.kantoku/`・`.daihon/` だけは数えない）どおりにデーモンが待ち、`--release` のあとも回らなかった。決まりは変えず、チェックの中で足した 1 行を commit してから先へ進む形にした（ふだんは Sakka が仕分けを書いて commit する）。見ることは変えていない。s1-c1 は `git merge` で commit するので同じ当たり方は無い。
- 別のプロジェクトの中身は書いていない。
- 2026-12-12（17 時台。とりまとめ役の依頼。オーナーの答えを、とりまとめ役が取り次いだもの）: s3-c2 に、kantoku-prompt-not-arg の Q-e でオーナーが認めた 8 行（Kantoku の `crates/kantoku-core/tests/` の `common/e2e.rs`・`parallel_parts.rs`・`clarify_and_notify.rs`・`phase1_capabilities.rs` の、偽のエージェントが頼みを最後の引数から読む 2 行ずつ）だけを、ファイルと行の中身で名指しして通す例外を足した。オーナーの言葉:「1 にします（偽のエージェントの読み方だけを変える。4 ファイルの 8 行。assert の行は変えない。守りのチェックには、この 8 行だけの名指しの例外）。」認めたのはこの 8 行かぎり。チェックは外さず、比べる元の commit も変えず、ほかの行の消し・書き換えは今までどおり落とす。代わりに足した行は kantoku-prompt-not-arg の s2-c3 が見る。定義が変わったので検証待ちに戻り、再実行用スクリプトは作り直しになる。

## 変更の要約
- 2026-12-12: 手で入れた判断待ちをデーモンが外し、仕分けた判断待ちを止めを外すコマンドで外す確かめを書いた
- 2026-12-12: 仕分けた判断待ちの確かめで、足した仕分けの 1 行を commit してから進むようにした
- 2026-12-12: 偽のエージェントが頼みを読む 8 行だけ、テストの書き換えとして通すようにした
