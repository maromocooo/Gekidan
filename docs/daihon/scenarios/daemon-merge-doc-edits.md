---
id: daemon-merge-doc-edits
---

## 概要
デーモンは、判定が「merge してよい」でも、締めの一覧に「開発役が変えた前からある文書とテスト」が 1 つでも出ると、自分では dev に入れずにオーナーの判断を待つ（daemon-auto-merge）。別のプロジェクトをデーモンに回させて 2 日使うと、判断待ちは 10 枚ほど出て、どれも開発役が行の要件どおりに前からある文書を直したもので、オーナーはほとんどを「dev に入れる」にした。
オーナーの「自律の線」は、オーナーの手が要るのは 3 つだけ（最初にペルソナとシナリオを決める所、外に出る操作と戻せない操作、最後に実物を触って確かめる所）で、ほかは聞かずに進める、というもの。前からある文書を直しただけの直しは、どれにも当たらない。
この行では、既定を「文書を変えただけの直しは聞かずに dev に入れる」に変え、プロジェクトの設定で今までどおりに戻せるようにする。文書を消した直しも聞かずに入れる。エージェント向けの決まりを書く文書（既定で CLAUDE.md と AGENTS.md。フォルダの下にある同じ名前のものにも当たる）は、変えたときも消したときも、今までどおり聞く。前からあるテストのファイルは、行を足しただけなら聞かずに入れるが、足した行にテストを飛ばす・止める印があるときと、足した行が前からあるテストの関数の中に入っているときは聞く。足すだけでテストを弱められる道をふさぐため。それでも拾えない止め方は README に書く。
聞かずに入れたことは、デーモンの知らせとデーモンの様子に 1 行で残り、差分はあとから git で読める。ページには出さない。締めの一覧のほかの 4 つ（着手前から通っていたチェック、修正ループの前からあった変更、git の動き、道具）は今までどおり聞く。

## 要件
- r1: 既定では、デーモンが回した 1 本の判定が「merge してよい」で、締めの一覧に出たのが「開発役が変えた前からある文書とテスト」だけで、そこに出たファイルがどれも聞かずに入れてよいもの（r2・r3）で、印の項目（r4）と、前からあるテストの関数の中に足した行の項目（r12）が空なら、デーモンは判断を待たずに、daemon-auto-merge の r1 と同じ形（`dev` から切ったシナリオごとのブランチに commit し、`dev` に早送りでない merge で入れる）で入れる。入れる前の決まり（判定が「merge してよい」、担当のシナリオの自動のチェックが全部通っている〔daemon-merge-all-auto〕、push しない、`main` に入れない、サブモジュールの指す先を動かさない）は今までどおり
- r2: 文書（締めの一覧で文書と見分けられたもの。`README` で始まる、`.md` で終わる、`docs` の下）は、変えたものも消したものも聞かずに入れてよい。ただし「変わったら必ず聞く文書」に当たるものが 1 つでもあれば、変えたときも消したときも、今までどおり判断待ち（daemon-auto-merge の r3）。必ず聞く文書の既定は `CLAUDE.md` と `AGENTS.md`。名前の当て方: `/` を含まない名前は、どのフォルダの下でもファイルの名前が同じものに当たる（`AGENTS.md` は `desk/AGENTS.md` にも当たる）。`/` を含む名前は、リポジトリのルートからの場所に当たる。大文字と小文字は区別する
- r3: テストのファイル（締めの一覧でテストと見分けられたもの）は、消した行が 0（足しただけ）なら聞かずに入れてよい。行を消した・変えたテストのファイルと、ソースの中のテストの行を消した・変えたファイルは、今までどおり判断待ち
- r4: 修正ループの締めの一覧に、新しい項目「足した行にテストを飛ばす・止める印があるファイル」を足す。対象は、修正ループを始めた時点にあったファイル（文書と、台本ディレクトリと `.kantoku/` の中を除く。ソースもテストのファイルも含む）のうち、開発役が足した行に印が 1 つでもあるもの。`kantoku fix` の人が読む締めにこの項目の見出しと、ファイルの場所・印・足した行の文が出て、`--json` にキー `skip_marks_added`（ファイルごとに `path`・`mark`・`line`）が出る。この項目に何か出た直しは、デーモンは判断待ちにする（締めの一覧に出たものと同じ扱い。判断待ちの発見の文に、ファイルの場所と印が入る）。判定（merge してよいか）は変えない
- r5: 印は、足した行の文字列で見分ける。行の中に印の文字列があり、印が英字で始まるときは、そのすぐ前の文字が英数字・`_`・`.` でないとき（行の頭か、空白・記号のあと）に当たる。既定の印: `#[ignore`・`@pytest.mark.skip`・`@pytest.mark.xfail`・`pytest.skip(`・`pytest.xfail(`・`@unittest.skip`・`@unittest.expectedFailure`・`.skipTest(`・`it.skip(`・`test.skip(`・`describe.skip(`・`it.only(`・`test.only(`・`describe.only(`・`xit(`・`xtest(`・`xdescribe(`・`fit(`・`fdescribe(`・`t.Skip(`・`t.SkipNow(`・`@Disabled`・`@Ignore`
- r6: プロジェクトの設定は `.daihon.toml` の `[auto_merge]` の表に書く。`doc_edits = false` で、今までどおり（文書とテストを変えた直しは全部判断待ち）に戻る。無い・`true` なら r1〜r3 の既定。真偽値でない値は `false` と同じに扱う（聞くほうに倒す）。`ask_docs = ["<名前>", …]` で必ず聞く文書を足せ（既定の 2 つに足される）、`skip_marks = ["<印>", …]` で印を足せる（既定の一覧に足される）。並びでない値や、文字列でない要素は無視する。どの値でも、ほかのコマンド（`daihon validate`・`kantoku fix` など）は今までどおり動く。書き換えたら、デーモンを起こし直さなくても次の回から効く
- r7: 聞かずに入れたとき、`.kantoku/notifications.jsonl` の `kind` が `auto_fix` の行は、`data.reason` が `merged` で、`data.doc_edits` に入れた文書とテストのファイルごとの `path`・`kind`（`doc` か `test`）・`added`・`removed` があり、`data.merge_commit` に `dev` に入れた merge の commit の id がある。その行の本文に、`判断を待たずに` の語と、シナリオの id と、commit の id の頭 7 文字と、ファイルごとの足した・消した行の数が 1 行で入る
- r8: `kantoku daemon status --json` の `.auto_fix.repos[].last` に、聞かずに入れたときは `doc_edits`（r7 と同じ形）と `merge_commit` が入る（それ以外の回は `doc_edits` が空の並び、`merge_commit` が `null`）。人が読む `kantoku daemon status` に、直近の回が聞かずに入れたものなら、`判断を待たずに` の語と、ファイルの場所と、commit の id の頭 7 文字が出る。ページ（`daihon view`）には出さない
- r9: 締めの一覧のほかの 4 つ（今回足した・変えたチェックのうち着手前から通っていたもの、修正ループの前からあった変更、git の動き、いまのソースと違う・比べられない道具）が 1 つでも出たら、文書だけの直しでも今までどおり判断待ち
- r10: Kantoku の README（英語と日本語）の `kantoku auto-fix` の節に、この版から既定の動きが変わること（文書を変えただけの直しと、足しただけのテストは、デーモンが聞かずに `dev` に入れる）、今までどおりに戻す書き方（`[auto_merge]` の `doc_edits = false`）、必ず聞く文書（既定の `CLAUDE.md`・`AGENTS.md`、`ask_docs` での足し方と、フォルダの下の同じ名前にも当たること）、印（既定の一覧と `skip_marks` での足し方）、前からあるテストの関数の中に足した行も聞くこと（関数の見当を付ける言語: Rust・Python・JavaScript／TypeScript・Go）、それでも見分けない止め方（前からあるテストの関数の外に印の無い書き方を足す〔関数の上に `#[cfg(any())]` を足す、など〕、テストの設定のファイルで外す、新しく足したファイルで外す、関数の見当を付けない言語のテスト）、聞かずに入れたことが知らせと `kantoku daemon status` に出ることが書いてある。英語の README のコードブロックの外にひらがなとカタカナを書かない
- r11: 作る側への決まり: 前からあるテストのコード（`tests/` の下のファイル、`#[cfg(test)]` の `mod` の中、`#[test]` の関数の中）の行を、消さない・書き換えない。締めの一覧（`ClosingList`）の今の欄と、その「空か」の意味は変えずに、新しい項目と、聞かずに入れてよいかの見分けを足す形にする。前からあるテストが通らなくなる作りになりそうなら、書き換えずに止まって、テストの名前を作業の報告に書く
- r12: 修正ループの締めの一覧に、新しい項目「前からあるテストの関数の中に行を足したファイル」を足す。対象は r4 と同じファイル。見当の付け方: 直したあとのファイルで、テストの関数の範囲を見当し、そのうち、修正ループを始めた時点のファイルにも同じ名前であった関数だけを「前からあるテストの関数」とする。開発役が足した行が、その範囲（関数の頭の行より後）に入っていれば当たる。テストの関数とその範囲は、`.rs` のファイル（ソースもテストのファイルも）では `#[test]` か、最後の部分が `test` の属性（`#[tokio::test]` など）の付いた `fn` の、本体の `{` から対応する `}` まで。テストのファイル（締めの一覧でテストと見分けられたもの）のうち、`.py` では `def test` か `async def test` で始まる行（前の空白は問わない）から、次に字下げがその行と同じかより浅い、空でない行の手前まで（無ければファイルの終わりまで）。`.js`・`.jsx`・`.ts`・`.tsx`・`.mjs`・`.cjs` では、空白のあとが `it(` か `test(` で始まる行から、その行で開いた `{` に対応する `}` まで（名前は最初の文字列の引数）。`_test.go` では `func Test` で始まる行から、対応する `}` まで。括弧の対応は、文字列やコメントの中の括弧を厳密には除かない見当でよい。`kantoku fix` の人が読む締めにこの項目の見出しと、ファイルの場所・関数の名前・足した行の文が出て、`--json` にキー `lines_added_in_tests`（ファイルと行ごとに `path`・`test`・`line`）が出る。この項目に何か出た直しは、デーモンは判断待ちにする（判断待ちの発見の文に、ファイルの場所と関数の名前が入る）。判定（merge してよいか）は変えない

## ステップ

### Step 1: 文書と、足しただけのテストは、聞かずに dev に入る
- [auto] s1-c1: リポジトリのルートで、daemon-auto-merge の s1-c1 の準備 B をする（fix-verdict-all-auto の s2-c1 の準備 H で `session-handoff/s1-c1` を除くことを含む）。ただし commit の前に、写しに次のファイルを足しておく: `notes.md`（`# notes` の 1 行）、`docs/usage.md`（`use` の 1 行）、`desk/AGENTS.md`（`# agents` の 1 行）、`tests/test_cli.sh`（`test 1 = 1` の 1 行）、`tests/test_math.py`（`def test_one():` と `    assert 1 == 1` の 2 行）、`src/lib.rs`（`pub fn one() -> i32 { 1 }`、空行、`#[cfg(test)]`、`mod tests {`、`    #[test]`、`    fn one() {`、`        assert_eq!(super::one(), 1);`、`    }`、`}` の 9 行）。偽の開発役 `$T/dev.sh` を作る（`$T/calls` に 1 行足し、`touch fixed.txt` をし、`sh "$T/edit.sh"` を打って、`KANTOKU_SUMMARY: 直した` を出す）。ここまでを「準備 D」とする。`$T/edit.sh` を `echo more >> notes.md; echo more >> docs/usage.md` にし、`kantoku auto-fix --enable --worker "cmd:sh $T/dev.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`kantoku daemon status --json` を 1 秒おきに最大 60 秒見て `.auto_fix.repos[0].last.outcome` が空でなくなるまで待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` と `kantoku daemon status > "$T/st.txt"` を実行して、デーモンを止める（以下、ここまでの流れを「流れ R」とする） → `st.json` の `.auto_fix.repos[0].last.outcome` が `merged` で、`.auto_fix.repos[0].decisions` が空。`git show dev:notes.md` と `git show dev:docs/usage.md` の 2 行目がどちらも `more`。`git rev-parse dev` の頭 7 文字を `C` とすると、`.kantoku/notifications.jsonl` に、`data.reason` が `merged` で、行の中に `判断を待たずに` と `session-handoff` と `C` がある行があり、その行の `data.doc_edits` に `path` が `notes.md` で `added` が 1・`removed` が 0 のものと、`path` が `docs/usage.md` のものがある。`st.json` の `.auto_fix.repos[0].last.doc_edits` の長さが 2 で、`.last.merge_commit` が `C` で始まる。`st.txt` に `判断を待たずに` と `notes.md` と `C` がある
  - covers: r1, r2, r7, r8
  - title: 前からある文書だけを直した直しは、聞かずに dev に入り、知らせと様子に 1 行残る
- [auto] s1-c2: リポジトリのルートで、次の 2 回を、それぞれ別の準備 D でする。(A) `$T/edit.sh` を `echo 'test 2 = 2' >> tests/test_cli.sh` にして流れ R をする。(B) 準備 D の commit の前に、写しの `.daihon.toml` の末尾に `[auto_merge]` と `doc_edits = false` の 2 行を足し、`$T/edit.sh` を (A) と同じにして、流れ R を、待つ条件だけ `.auto_fix.repos[0].decisions` の長さが 1 になるまで（最大 60 秒）に替えてする → (A) では `.last.outcome` が `merged` で、`git show dev:tests/test_cli.sh` の 2 行目が `test 2 = 2`、`.last.doc_edits` に `path` が `tests/test_cli.sh` で `kind` が `test`、`added` が 1・`removed` が 0 のものがある。(B) では `.last.outcome` が `decision` で、`git log --oneline dev` が 1 行、判断待ちの発見（`.decisions[0].finding` の id のファイル）の `summary` と `detail` をつないだ文に `tests/test_cli.sh` がある
  - covers: r3, r6
  - title: 行を足しただけのテストは聞かずに入り、設定で今までどおり聞く形に戻せる

### Step 2: 必ず聞く文書は、今までどおり聞く
- [auto] s2-c1: リポジトリのルートで、次の 3 回を、それぞれ別の準備 D でする。(A) `$T/edit.sh` を `echo more >> notes.md; echo more >> desk/AGENTS.md` にする。(B) 準備 D の commit の前に、写しの `.daihon.toml` の末尾に `[auto_merge]` と `ask_docs = ["docs/usage.md"]` の 2 行を足し、`$T/edit.sh` を `echo more >> notes.md; echo more >> docs/usage.md` にする。(C) (B) と同じ設定で、`$T/edit.sh` を `echo more >> notes.md` にする。(D) `$T/edit.sh` を `rm notes.md` にする。(E) `$T/edit.sh` を `rm desk/AGENTS.md` にする。(A)・(B)・(E) は、流れ R を、待つ条件だけ `.auto_fix.repos[0].decisions` の長さが 1 になるまで（最大 60 秒）に替えてし、(C)・(D) は流れ R をそのままする → (A) では `.last.outcome` が `decision` で、`git log --oneline dev` が 1 行、判断待ちの発見の `summary` と `detail` をつないだ文に `desk/AGENTS.md` がある。(B) では `.last.outcome` が `decision` で、判断待ちの発見の文に `docs/usage.md` がある。(C) では `.last.outcome` が `merged` で、`git show dev:notes.md` の 2 行目が `more`。(D) では `.last.outcome` が `merged` で、`git show dev:notes.md` が 0 でない終了コードで終わり（dev から消えている）、`.last.doc_edits` に `path` が `notes.md` で `added` が 0・`removed` が 1 のものがある。(E) では `.last.outcome` が `decision` で、`git log --oneline dev` が 1 行、判断待ちの発見の文に `desk/AGENTS.md` がある
  - covers: r2, r6
  - title: 文書を消した直しも聞かずに入り、CLAUDE.md・AGENTS.md と名指しした文書は、変えても消しても聞く

### Step 3: テストを飛ばす・止める印を足した直しは聞く
- [auto] s3-c1: リポジトリのルートで、次の 3 回を、それぞれ別の準備 D でする。(A) `$T/edit.sh` を、`src/lib.rs` を `    #[test]` の行の前に `    #[ignore]` の 1 行を足した中身に書き直す（ほかの行は同じ）ものにする。(B) `$T/edit.sh` を、`tests/test_math.py` を、先頭に `import pytest` と `@pytest.mark.skip` の 2 行を足した中身に書き直すものにする。(C) 準備 D の commit の前に、写しの `.daihon.toml` の末尾に `[auto_merge]` と `skip_marks = ["@flaky"]` の 2 行を足し、`$T/edit.sh` を、`tests/test_math.py` を、先頭に `@flaky` の 1 行を足した中身に書き直すものにする。3 回とも、流れ R を、待つ条件だけ `.auto_fix.repos[0].decisions` の長さが 1 になるまで（最大 60 秒）に替えてする → 3 回とも `.last.outcome` が `decision` で、`git log --oneline dev` が 1 行。判断待ちの発見の `summary` と `detail` をつないだ文に、(A) では `src/lib.rs` と `#[ignore`、(B) では `tests/test_math.py` と `@pytest.mark.skip`、(C) では `tests/test_math.py` と `@flaky` がある
  - covers: r4, r5, r6
  - title: 足した行にテストを飛ばす印があれば、ソースでもテストのファイルでも聞く
- [auto] s3-c2: リポジトリのルートで準備 D をし、`$T/edit.sh` を s3-c1 の (A) と同じにして、写しの中で `SAMPLE_CLI_FULL=1 kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $T/dev.sh" > "$T/out.txt" 2>&1` を実行する。準備 D をもう 1 つ別に作り、同じ `$T/edit.sh` で、同じコマンドに `--json` を付けて `> "$T/out.json"` で実行する（どちらも終了コードは問わない） → `out.txt` に、`テストを飛ばす・止める印` を含む見出しの行があり、そのあとに `src/lib.rs` と `#[ignore` を含む行がある。`out.json` の `skip_marks_added` に、`path` が `src/lib.rs`、`mark` が `#[ignore`、`line` に `#[ignore]` を含むものがある
  - covers: r4
  - title: 修正ループの締めに、テストを飛ばす印を足したファイルが出る
- [auto] s3-c3: リポジトリのルートで、次の 3 回を、それぞれ別の準備 D でする。(A) `$T/edit.sh` を、`src/lib.rs` を `        assert_eq!(super::one(), 1);` の行の前に `        return;` の 1 行を足した中身に書き直す（ほかの行は同じ）ものにする。(B) `$T/edit.sh` を、`tests/test_math.py` を `    assert 1 == 1` の行の前に `    return` の 1 行を足した中身に書き直すものにする。(C) `$T/edit.sh` を、`tests/test_math.py` の末尾に `def test_two():` と `    assert 2 == 2` の 2 行を足し、`src/lib.rs` を、最後の `}` の行の前に `    #[test]`・`    fn two() {`・`        assert_eq!(super::one() + 1, 2);`・`    }` の 4 行を足した中身に書き直すものにする（どちらも新しいテストの関数を足すだけ）。(A)・(B) は、流れ R を、待つ条件だけ `.auto_fix.repos[0].decisions` の長さが 1 になるまで（最大 60 秒）に替えてし、(C) は流れ R をそのままする → (A)・(B) では `.last.outcome` が `decision` で、`git log --oneline dev` が 1 行。判断待ちの発見の `summary` と `detail` をつないだ文に、(A) では `src/lib.rs` と `one`、(B) では `tests/test_math.py` と `test_one` がある。(C) では `.last.outcome` が `merged` で、`git show dev:tests/test_math.py` に `def test_two():` があり、`git show dev:src/lib.rs` に `fn two()` がある
  - covers: r1, r3, r12
  - title: 前からあるテストの関数の中に行を足した直しは聞き、新しいテストの関数を足しただけなら聞かずに入る
- [auto] s3-c4: リポジトリのルートで準備 D をし、`$T/edit.sh` を s3-c3 の (A) と同じにして、写しの中で `SAMPLE_CLI_FULL=1 kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh $T/dev.sh" > "$T/out.txt" 2>&1` を実行する。準備 D をもう 1 つ別に作り、同じ `$T/edit.sh` で、同じコマンドに `--json` を付けて `> "$T/out.json"` で実行する（どちらも終了コードは問わない） → `out.txt` に、`前からあるテストの関数の中に足した行` を含む見出しの行があり、そのあとに `src/lib.rs` と `return;` を含む行がある。`out.json` の `lines_added_in_tests` に、`path` が `src/lib.rs`、`test` が `one`、`line` に `return;` を含むものがある
  - covers: r12
  - title: 修正ループの締めに、前からあるテストの関数の中に足した行が出る

### Step 4: ほかの 4 つは、今までどおり聞く
- [auto] s4-c1: リポジトリのルートで、次の 2 回を、それぞれ別の準備 D でする。(A) `$T/edit.sh` を `echo more >> notes.md; git add -A; git commit -qm wip` にして（開発役が途中で commit し、HEAD が動く）、流れ R を、待つ条件だけ `.auto_fix.repos[0].decisions` の長さが 1 になるまで（最大 60 秒）に替えてする。(B) `$T/edit.sh` を `echo more >> notes.md` にして、流れ R をする → (A) では `.last.outcome` が `decision` で、`git log --oneline dev` が 1 行、判断待ちの発見の `summary` と `detail` をつないだ文に `git の動き` がある。(B) では `.last.outcome` が `merged`
  - covers: r9
  - title: 文書だけの直しでも、git の動きなどほかの項目が出たら聞く

### Step 5: README で、変わった動きと戻し方が分かる
- [auto] s5-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読み、`Kantoku/README.md` のコードブロックの外の行に `grep -nP '[\x{3040}-\x{30FF}]'` を当てる → どちらにも `kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）があり、その節に `[auto_merge]`・`doc_edits = false`・`ask_docs`・`skip_marks`・`CLAUDE.md`・`AGENTS.md`・`#[ignore` がある。日本語の節に、既定の動きが変わったこと（文書だけの直しと足しただけのテストは聞かずに `dev` に入れる）と、フォルダの下の同じ名前にも当たることと、前からあるテストの関数の中に足した行も聞くこと（見当を付ける言語として Rust・Python・JavaScript・TypeScript・Go の名前）と、それでも見分けない止め方（関数の外に印の無い書き方を足す、テストの設定のファイルで外す、新しく足したファイルで外す、見当を付けない言語）と、知らせと `kantoku daemon status` に出ることが書いてあり、英語の節にも同じことが英語で書いてある。grep は 1 行も出さない
  - covers: r10
  - title: README で、既定の動きが変わったことと、戻し方・聞く文書・印が読める
- [auto] s5-c2: リポジトリのルートで、`git -C Kantoku diff ec4df2b -- crates` のうち、テストのコードの行（`tests/` の下の `.rs` のファイルの行と、ほかの `.rs` のファイルの `#[cfg(test)]` の付いた `mod` の中の行と `#[test]` の付いた関数の中の行。消えた行がどれに当たるかは ec4df2b のファイルで決める）だけを読み、ec4df2b の `Kantoku/crates` の各ファイルの `#[test]` の付いた関数の名前と、今のそれを比べる → ec4df2b にあったテストの名前が全部今も残っている。テストのコードで消えた・書き換わった行が無い。差分に `#[ignore]` を足した行が無い
  - covers: r11
  - title: 前からある Kantoku のテストは、消えず、書き換わっていない

## メモ
- **頼み**（2026-12-11 の 18 時ごろ。とりまとめ役の依頼。オーナーの言葉は本人の言葉を、とりまとめ役が取り次いだもの。代理の答えではない）: 前の回の 5 つの質問（メモの「順 8（文書だけの直しを聞かずに入れる）」）への答えを受けて、詳細を書く。
- **オーナーの言葉**（そのまま）:
  - 「Q1: 1（既定を「聞かずに入れる」にして、設定で戻せる）。README に、動きが変わることを書いてください。」→ r1・r6・r10
  - 「Q2: 1（文書は全部入れる。「変わったら必ず聞く文書」を名指しでき、既定で CLAUDE.md・AGENTS.md）。名前は、フォルダの下のものにも当たる形にしてください（desk/AGENTS.md のように）。」→ r2。`desk/AGENTS.md` は、フォルダの下の同じ名前にも当たる例としてだけ使った（チェックの写しの中のファイルの名前）
  - 「Q3: 1 に、条件を 1 つ足してください。足しただけの直しでも、足した行に、テストを飛ばす・止める印があるときは、判断待ちにする（Rust の #[ignore]、ほかの言語の skip・xfail など。印の一覧は、設定で足せる形に）。足すだけでテストを弱められる道を、ふさぐためです。機械的に見分けにくいなら、案を出してください。」→ r3・r4・r5・r6。見分けにくい所は下の「聞きたいこと」
  - 「Q4: 1（知らせに 1 行と、kantoku daemon status）。」（「画面に出すのは、会話アプリの行で」は別のプロジェクトの話で、この行ではページに出さない、ということ。とりまとめ役の取り次ぎ）→ r7・r8
  - 「Q5: 1（ほかの 4 つは、今までどおり判断待ち）。」→ r9
- **印を見る範囲を、テストのファイルの外にも広げた**（Sakka の読み）: いまの締めの一覧は、ソースの中のテスト（Rust の `#[cfg(test)]` の中など）に行を足しただけのときは何も出さない。だから、前からあるテストの上に `#[ignore]` を 1 行足すだけの直しは、この行の前から、聞かれずに dev に入りうる。オーナーの「足すだけでテストを弱められる道を、ふさぐ」に合わせて、印は、文書の外の前からあるファイル全部の足した行で見る（r4）。新しく足したファイルは見ない（前からあるテストを弱めないため）。締めの一覧の項目にしたので、人が回す `kantoku fix` の締めにも出る（判定は変えない）。
- **印の見分け方**（Sakka の案。r5）: 足した行の文字列に、決まった文字列が含まれるかで見る（言語の文法は読まない）。`fit(` が `profit(` や `model.fit(` に当たらないように、英字で始まる印は、すぐ前が英数字・`_`・`.` でないときだけ当たる。`.skipTest(` のように `.` で始まる印は、前を問わない。既定の一覧は、Rust・Python（pytest・unittest）・JavaScript／TypeScript（Jest・Mocha・Vitest）・Go・Java（JUnit）の、飛ばす・失敗を許す・ほかを止める（`only`・`fit`）書き方。ほかの言語や、プロジェクトの独自の印は `skip_marks` で足す。誤って当たったときは聞くだけ（判断待ちになる）なので、外れたときの害は小さい。
- **聞く文書の一覧は、足す形にした**（Sakka の案。r6）: `ask_docs` に書いた名前は既定の 2 つに足され、既定を外す口は作らない。置き換える形だと、1 つ書いただけで CLAUDE.md・AGENTS.md を聞かなくなるため。`skip_marks` も同じ。
- **消した文書も聞かずに入れる**（オーナーの「文書は全部入れる」の読み。r2。12/11 の 19 時ごろの答え Q-b で決まった）: 締めの一覧は、変えた文書と消した文書を区別せずに出している。必ず聞く文書を消したときは聞く。s2-c1 の (D)・(E) で見る。
- **設定の置き場**（Sakka の案）: プロジェクトの設定は、spike-run-commit・approve-commit と同じく `.daihon.toml` に置き、表の名前を `[auto_merge]` にした（daemon-auto-merge の名前に合わせた）。機械に 1 つの `auto-fix.json` には置かない（オーナーの答えはプロジェクトの設定）。真偽値でない `doc_edits` を「聞く」に倒すのは、書き間違いで黙って聞かなくなるのを避けるため。
- **前からあるチェックを直した**（2026-12-11。直す前の道具でも直したあとの道具でも通る形）: daemon-auto-merge の s2-c1〜s2-c5 と decision-merge-baseline の s1-c1 は、`notes.md` を変える偽の開発役で「判断待ち」を作っていた。既定が変わると、この直しは聞かずに入るので、写しの `.daihon.toml` に `[auto_merge]` と `doc_edits = false` を足して、今までどおり判断待ちになるようにした（古い道具はこのキーを読まないので、直す前でも同じに通る）。期待は変えていない。daemon-auto-merge の s2-c2〜s2-c5 は「s2-c1 と同じ準備」を名前で呼ぶだけなので、定義が変わらないとスクリプトが作り直されない。そのため、その 4 つにも設定を足すと一言書いて定義を変えた。decision-merge-baseline の s2-c1 は文書を変えない（1 回目から dev に入る）ので変えていない。view-daemon-card-words の s1-c1 は判断待ちの発見を手で置くだけなので変えていない。
- **直す前のコードで落ちるか**（オーナーの決まり）: s1-c1 は、直す前は文書を変えた直しが判断待ちになり、`merged` にならないので落ちる。s1-c2 は (A) のテストを足しただけの直しが判断待ちになるので落ちる。s2-c1 は (C) が判断待ちになるので落ちる（(A)・(B) は直す前でも判断待ち）。s3-c1 は (A) の `src/lib.rs` が、直す前は締めの一覧に出ず（ソースの中のテストの行を消しても変えてもいない）、判断待ちにならないので落ちる。s3-c2 は、直す前は印の項目も `skip_marks_added` も無いので落ちる。s4-c1 は (B) が判断待ちになるので落ちる。s5-c1 は、直す前の README に書いていないので落ちる。s2-c1 の (D) は、直す前は文書を消した直しが判断待ちになるので落ちる。s3-c3 は、(A) の `src/lib.rs` が直す前は締めの一覧に出ず（足しただけ）判断待ちにならないので落ち、(C) はテストのファイルに行を足しただけで判断待ちになるので落ちる。s3-c4 は、直す前は `lines_added_in_tests` も見出しも無いので落ちる。s5-c2 は**守りのチェック**で、直す前でも通る（ec4df2b は 2026-12-11 の Gekidan の `dev` が指す Kantoku の commit。とりまとめ役が伝えた事実）。
- **チェックの写しの中のファイル**: `src/lib.rs` と `tests/test_math.py` は、締めの一覧の見分け（名前と場所）と、ソースの中のテストの見当（`#[cfg(test)]` の `mod`）に当てるためだけの中身で、ビルドもテストもしない。見本の台本（`session-handoff`）には関わらない。
- **リスクフラグ**（Sakka が条件に 1 つずつ当てた）: どれにも当たらない。Q4 でページに出さないことになったので、2 台をまたがない（`multi-machine` は立てない）。git の操作は `third-party-app` に数えない。先行調査は作らない。
- **作る順**: 順 8 の行のうち、worker-confine-project → kantoku-prompt-not-arg（とりまとめ役が最初に作るつもりの 2 本）のあとでも前でもよい（直すファイルは `auto_merge.rs`・`agent_runs/review_hints.rs`・`auto_fix.rs` とその周りで、2 本の起動の所と重ならない見込み）。after の daemon-auto-merge はまだ「作業中」（スクリプト 1 つが古い）なので、着手は daemon-auto-merge が通ってから。
- **オーナーの答え**（2026-12-11 の 19 時ごろ。本人の言葉を、とりまとめ役が取り次いだもの。代理の答えではない）:
  - 「Q-a: (1)（足した行が、前からあるテストの関数の中なら、判断待ち）。それでも拾えない形が残るなら、README に書いてください。」→ r12 と s3-c3・s3-c4 を足し、r1・r10・s5-c1 を直した。
  - 「Q-b: (1)（文書を消した直しも、聞かずに入れる）。「必ず聞く文書」を消したときは、聞いてください。」→ r2 に「消したときも」を書き足し、s2-c1 に (D)・(E) を足した。
  - 「Q-c: (1)（足すだけ）。」→ 書き方は変えていない。
- **前からあるテストの関数の見当**（Sakka の案。r12）: Q-a の (1) は「元のファイルで決める」と書いていたが、ファイルの末尾に足した行（Python の関数の最後に足した `return` など）も拾えるように、範囲は直したあとのファイルで見当し、元のファイルにも同じ名前であった関数だけを「前からある」とした。新しい関数を足しただけなら当たらない（s3-c3 の (C)）。関数の名前を変えたり行を消したりした直しは、前から r3（消した・変えた行）で聞く。見当を付けるのは、既定の印の一覧と同じ言語のうち、関数の形が決まっている Rust・Python・JavaScript／TypeScript・Go。Java（JUnit）は、関数の頭が `@Test` の行と分かれていて見当がずれやすいので入れず、README に見分けない言語として書く（r10）。括弧の対応を見当でよいとしたのは、文字列の中の括弧まで読む作りにすると、言語ごとの文法を読むことになるため（印と同じく、文字列で見る形にそろえた）。見当が外れる形（文字列の中に括弧がある関数など）は、README に書く見分けない形に入る。
- **聞きたかったこと**（前の回の問い。答えは上）:
  - Q-a 印の無い止め方: 足すだけでテストを止める書き方には、印を使わないものがある（前からあるテストの関数の先頭に `return;` を足す、`#[cfg(any())]` を足す、`if false {` で囲む、など）。印の一覧では拾えない。(1) 印の一覧に加え、足した行が前からあるテストの関数の中（テストのファイルでは関数の本体の中、Rust のソースでは `#[test]` の付いた関数の本体の中。どちらも元のファイルで決める）に入っていたら判断待ちにする【お勧め: 新しいテストはふつう関数ごと足すので、前からある関数の中への足しは、守りを変えうる所に絞って聞ける。見分けは元のファイルの行の範囲で決まり、機械的】／(2) 印の一覧だけにして、穴は README に書く（いまの書き方。r10）／(3) テストのファイルとソースの中のテストは、足しただけでも全部聞く。(1) にするなら、r4 に項目を足し、s3-c1 に回を足す。
  - Q-b 消した文書: (1) 消した文書も聞かずに入れる（いまの書き方。オーナーの「文書は全部入れる」の読み）【お勧め: 消したファイルは dev の履歴から戻せ、「戻せない操作」に当たらない】／(2) 消した文書だけは今までどおり聞く（見落としに気づきやすい）。
  - Q-c 聞く文書の一覧を既定から外せるか: (1) 足すだけ（いまの書き方）【お勧め: 1 つ書いただけで CLAUDE.md・AGENTS.md を聞かなくなる事故を防ぐ】／(2) 書いた一覧で置き換える。
- 別のプロジェクトの中身（製品、行の名前、ファイルの名前）は書いていない。

## 変更の要約
- 2026-12-11: 文書だけの直しと足しただけのテストを聞かずに入れ、印や名指しの文書は聞く確かめを書いた
- 2026-12-11: 前からあるテストの関数の中に足した直しと、必ず聞く文書を消した直しも聞く確かめを足した
