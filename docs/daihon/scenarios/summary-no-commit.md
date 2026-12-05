---
id: summary-no-commit
---

## 概要
新しいプロジェクトを始めた直後は、リポジトリに commit がまだ 1 つも無い。そこで Sakka に台本を書かせると、締めで今回の差分を出すところで比べる相手が見つからず、Sakka（エージェント）が回り道を 3 回試して、やっと空の状態と比べた（GitHub の Issue #33）。結果は正しかったが、時間と使用量がかかり、エージェントが回り道に気づくかどうかに頼っていた。
この行では、道具の側で片づける。commit がまだ無いリポジトリでは、差分を出すコマンドが自分で空の状態と比べ、台本にあるものを全部「足した」として 1 回で出す。空の状態と比べたことは 1 行で分かる。ただし、名前をまちがえた比べる相手を黙って空とみなすことはしない。

## 要件
- r1: commit が 1 つも無い git のリポジトリで `sakka summary` を `--since` なしで打つと、落ちずに空の台本と比べ、台本の稼働中のシナリオが全部「足した」（`+` の行）として出る。終了コードは 0
- r2: 同じリポジトリで `sakka summary --since HEAD`（スキルの締めが打つ形）も、r1 と同じに出る
- r3: 同じリポジトリで `daihon diff` を `--since` なしで打っても、`--since HEAD` で打っても、空の台本と比べて全部を「足した」と出す。終了コードは 0
- r4: 空の状態と比べたことが、出力の 1 行で分かる（commit がまだ無いので、空の状態と比べた）。`daihon diff --json` の標準出力は JSON のまま読め、その 1 行は混ざらない
- r5: 空とみなすのは、commit が無いときの `HEAD` だけ。無い名前の比べる相手（`no-such-ref` など）を `--since` に渡したときは、commit の有無によらず、今までどおりエラーで終わる（終了コードは 0 でなく、`+` の行を出さない）

## ステップ

### Step 1: Sakka の差分
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); W=$ROOT/.tmp/try-nocommit; rm -rf "$W" && mkdir -p "$W" && cp -R "$ROOT/Daihon/examples/v2/." "$W/" && cd "$W" && git init -q` のあと（commit はしない）、`PATH="$ROOT/.tools/bin:$PATH" sakka summary --root . > "$W/s1.txt" 2>&1; echo $? > "$W/s1.code"` を実行する → `s1.code` の中身が `0` で、`s1.txt` に、行頭が `+ session-start `・`+ session-handoff `・`+ done-notify `・`+ hotkey-resume `・`+ session-archive ` の行がどれもあり、`commit` と「空」を 1 行に含む行があり、「エラー」を含む行は無い
  - covers: r1, r4
  - title: commit の無いリポジトリで、Sakka の差分が空の状態と比べて全部「足した」と出る
- [auto] s1-c2: 続けて同じ `$W` で `PATH="$ROOT/.tools/bin:$PATH" sakka summary --root . --since HEAD > "$W/s2.txt" 2>&1; echo $? > "$W/s2.code"` を実行する → `s2.code` の中身が `0` で、`s2.txt` に、行頭が `+ session-start `・`+ session-archive ` の行があり、`commit` と「空」を 1 行に含む行があり、「エラー」を含む行は無い
  - covers: r2, r4
  - title: スキルの締めが打つ --since HEAD でも、同じに出る

### Step 2: Daihon の差分
- [auto] s2-c1: 続けて同じ `$W` で `PATH="$ROOT/.tools/bin:$PATH" daihon diff > "$W/d1.txt" 2>&1; echo $? > "$W/d1.code"` と `PATH="$ROOT/.tools/bin:$PATH" daihon diff --since HEAD > "$W/d2.txt" 2>&1; echo $? > "$W/d2.code"` を実行する → `d1.code` と `d2.code` の中身がどちらも `0` で、`d1.txt` と `d2.txt` のどちらにも、行頭が `+ session-start `・`+ session-handoff `・`+ done-notify `・`+ hotkey-resume `・`+ session-archive ` の行と、`commit` と「空」を 1 行に含む行があり、「エラー」を含む行は無い
  - covers: r3, r4
  - title: commit の無いリポジトリで、Daihon の差分も空の状態と比べて出る
- [auto] s2-c2: 続けて同じ `$W` で `PATH="$ROOT/.tools/bin:$PATH" daihon diff --json > "$W/d.json" 2> "$W/d.err"; echo $? > "$W/dj.code"` のあと `jq -e 'type == "array" and length >= 5' "$W/d.json"` を実行する → `dj.code` の中身が `0` で、`jq` の終了コードが 0 で、`d.json` に `session-start` と `session-archive` の文字列がある
  - covers: r4
  - title: JSON の出力は、案内の行が混ざらず JSON のまま読める

### Step 3: 無い名前の比べる相手は今までどおりエラー
- [auto] s3-c1: 続けて同じ `$W`（commit はまだ無い）で `PATH="$ROOT/.tools/bin:$PATH" sakka summary --root . --since no-such-ref > "$W/n1.txt" 2>&1; echo $? > "$W/n1.code"` と `PATH="$ROOT/.tools/bin:$PATH" daihon diff --since no-such-ref > "$W/n2.txt" 2>&1; echo $? > "$W/n2.code"` を実行する → `n1.code` と `n2.code` の中身がどちらも `0` でなく、`n1.txt` と `n2.txt` のどちらにも `no-such-ref` を含む行があり、行頭が `+ ` の行は無い
  - covers: r5
  - title: commit が無くても、無い名前を渡したら黙って空と比べない
- [auto] s3-c2: 続けて同じ `$W` で `git add -A && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base` のあと、s3-c1 と同じ 2 つのコマンドを、出力の先を `n3.txt`・`n3.code` と `n4.txt`・`n4.code` に変えて実行する → `n3.code` と `n4.code` の中身がどちらも `0` でなく、`n3.txt` と `n4.txt` のどちらにも `no-such-ref` を含む行があり、行頭が `+ ` の行は無い
  - covers: r5
  - title: commit があるときも、無い名前を渡したら今までどおりエラー

## メモ
- 2026-12-06（未明）: GitHub の Issue #33 から書いた（とりまとめ役の依頼）。オーナーの言葉（12/5 23 時）:「別のプロジェクトで使い始めると効くもの 5. #33（commit が 1 つも無いリポジトリでの変更のまとめ）」。作る順は 5 番目（この行 → write-close-and-allow → skill-ask-example → rust-version-true）。
- いまの作り（とりまとめ役が確かめた事実。Sakka は main 8cc23cb、Daihon は dev c8d0233）: どちらのコマンドも、比べる相手の台本を `daihon-core` の、git の版から台本を読む口で読む。commit が無いと「台本が見つかりません: git ls-tree HEAD に失敗しました」で落ちる（終了コードは `sakka` が 2、`daihon` が 1）。空の台本を作る口は、いまの `daihon-core` にもうある（`sakka summary` が、`sakka:` の最初の commit より前と比べるときに使っている）。
- **開発役への注意**: Kantoku と Sakka は `daihon-core` を GitHub の Daihon の `dev` の決まった commit から取る（`Cargo.lock` に固定。手元の `Daihon/` は見ない）。だから 1 回の修正ループの中で「`daihon-core` に足したものを Sakka から使う」ことはできない。Sakka の直し（`sakka summary`）は Sakka の中、Daihon の直し（`daihon diff`）は Daihon の中で閉じる形にする。
- 1 行の案内は言い回しで縛らず、`commit` と「空」が 1 行にあることで見る。`daihon diff --json` では案内を標準出力に混ぜない（標準エラーに出すか、出さないかは作る側に任せる）。JSON の中に印を足すかも任せる（足しても r4 のチェックは通る）。
- r5 のチェック s3-c1・s3-c2 は、直す前の道具でも通る（いまの決まりを守るためのチェック）。「`ls-tree` が落ちたら何でも空と比べる」という直し方を止めるために置いた。
- git の管理下に無いフォルダでの動き（`sakka summary` は「台本のフォルダが git の管理下にないので、比べる相手がありません」、`daihon diff` は git の文つきのエラー）は、今回は変えない（とりまとめ役の代理回答）。チェックにはしていない。作業用のフォルダはリポジトリの中の `.tmp` に置く決まりで、そこは親のリポジトリ（Gekidan）の中なので、git の管理下に無いフォルダを作れないため。
- スキルの締めの文（`sakka summary --since HEAD`、無ければ `daihon diff --since HEAD`）は変えない。commit が無くても、この 2 つが 1 回で通るようにするのがこの行。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中。git は手元の道具で `third-party-app` に数えない）。P1 は、新しいプロジェクトで Sakka を使うたびに最初の締めで当たるため（Sakka の案）。after は付けない（修正ループを 1 本ずつ回すとき、前の行が通っていないと見張られない形にしないため。オーナーの指示）。

## 変更の要約
- 2026-12-06: commit の無いリポジトリで差分を出す確かめを書いた
