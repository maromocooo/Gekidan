---
id: dev-everywhere
---

## 概要
Daihon と Kantoku は dev のブランチで作業し、main のブランチは公開して案内した状態を指している。Sakka と Gekidan は、まだ main で作業している。これから作る行の多くは Sakka と Gekidan に入り、前の直しが次の直しの土台になる。main で作業していると、直しを入れるたびに、初めての人が clone する入口（Gekidan の main）が動いてしまう。
そこで、4 つのリポジトリを同じ決まりにそろえる。どれも dev で作業し、デーモンが自動で入れるのも dev まで。main は公開した状態のまま残し、main に入れるのはオーナーの OK をもらったときだけにする（オーナーの言葉。12/6）。
サブモジュールの追う先、CI が走るブランチ、作業の決まりの文書（CLAUDE.md と AGENTS.md）を、この決まりに合わせる。

## 要件
- r1: Gekidan・Daihon・Kantoku・Sakka の 4 つとも `dev` のブランチがあり、GitHub に push されている（手元に `origin/dev` がある）
- r2: Gekidan の `.gitmodules` で、Daihon・Kantoku・Sakka の 3 つのサブモジュールの `branch` がどれも `dev`
- r3: Gekidan のいまの commit が指す 3 つのサブモジュールの commit は、どれもそのサブモジュールの `dev` に入っている
- r4: 4 つのワークフロー（Gekidan の Quick start、Daihon・Kantoku・Sakka の CI）は、どれも `dev` と `main` の両方への push で走る。pull request は、対象のブランチを書かないか、書くなら `dev` と `main` の両方。`main` は初めての人の入口なので外さない
- r5: `CLAUDE.md` と `AGENTS.md` は、同じ中身のまま
- r6: 2 つの文書の「リポジトリとブランチ」の節で、表の「普段のブランチ」が 4 つとも `dev` になっている
- r7: 同じ節に、次の 4 つが読める。(a) 4 つのリポジトリとも `dev` で作業し、`main` は公開して案内した状態を指す。`main` に入れるのは区切りごとで、毎回オーナーの OK をもらう（とりまとめ役もデーモンも、自分の判断では入れない）。入れ方は早送りだけで、履歴は書き換えない。(b) 作業ブランチは、どのリポジトリでも `dev` から切って `dev` に merge する。(c) Gekidan の `main` は初めての人が clone する入口で、Quick start の CI が落ちたら次の作業より先に直す。Gekidan の `main` のサブモジュールは、それぞれの `main`（公開した状態）と同じ commit を指す。(d) Gekidan の `dev` のサブモジュールは、ほかの 3 つの `dev` の先頭を指してよい。ただし指してよいのは、修正ループの判定が「merge してよい」で、CI も通った commit だけ。サブモジュールを push したら、CI が通るのを確かめてから Gekidan の `dev` に入れる
- r8: 2 つの文書に、「Sakka と Gekidan は `main` で作業する」ことと、「`main` から切って `main` に merge する」ことを言う文が残っていない

## ステップ

### Step 1: 4 つのリポジトリに dev があり、サブモジュールが dev を追う
- [auto] s1-c1: リポジトリのルートで、`.`・`Daihon`・`Kantoku`・`Sakka` のそれぞれについて `git -C <そのフォルダ> rev-parse --verify --quiet origin/dev` を実行する → 4 つとも終了コード 0 で、40 桁の 16 進数を 1 行出す
  - covers: r1
  - title: 4 つのリポジトリとも、GitHub に dev がある
- [auto] s1-c2: リポジトリのルートで `git config -f .gitmodules --get-regexp '^submodule\..*\.branch$'` を実行する → ちょうど 3 行出て、`submodule.Daihon.branch`・`submodule.Kantoku.branch`・`submodule.Sakka.branch` の値がどれも `dev`
  - covers: r2
  - title: 3 つのサブモジュールが、どれも dev を追う
- [auto] s1-c3: リポジトリのルートで `git ls-tree HEAD Daihon Kantoku Sakka` を実行して、3 つのサブモジュールの commit を取り、それぞれ `git -C <そのサブモジュール> merge-base --is-ancestor <その commit> origin/dev` を実行する → 3 つとも終了コード 0（指している commit は、どれもそのサブモジュールの dev に入っている）
  - covers: r3
  - title: Gekidan が指すサブモジュールの commit は、どれも dev に入っている

### Step 2: CI が dev と main の両方で走る
- [auto] s2-c1: リポジトリのルートで、`.github/workflows/quick-start.yml`・`Daihon/.github/workflows/ci.yml`・`Kantoku/.github/workflows/ci.yml`・`Sakka/.github/workflows/ci.yml` を作業中のフォルダのまま読む（`origin` や `git show` は使わない。commit していない変更を含む） → 4 つとも `on:` の `push` の `branches` に `dev` と `main` の両方があって、ほかのブランチは無い。`pull_request` は `branches` が無いか、あれば `dev` と `main` の両方がある
  - covers: r4
  - title: 4 つの CI が、dev と main の両方への push で走る

### Step 3: 作業の決まりの文書が、4 つとも dev の決まりになる
- [auto] s3-c1: リポジトリのルートで `cmp CLAUDE.md AGENTS.md` を実行する → 終了コード 0（同じ中身）
  - covers: r5
  - title: CLAUDE.md と AGENTS.md が同じ中身のまま
- [auto] s3-c2: リポジトリのルートで `CLAUDE.md` の `## リポジトリとブランチ` の節を読む → 表の「普段のブランチ」の列が、Gekidan・Daihon・Sakka・Kantoku の 4 行とも `dev`。節の箇条書きに、4 つのリポジトリとも `dev` で作業して `main` は公開して案内した状態を指すこと、`main` に入れるのは区切りごとで毎回オーナーの OK をもらい、とりまとめ役もデーモンも自分の判断では入れないこと、入れ方は早送りだけであること、作業ブランチはどのリポジトリでも `dev` から切って `dev` に merge すること、Gekidan の `main` は初めての人が clone する入口で、そのサブモジュールはそれぞれの `main` と同じ commit を指すこと、Gekidan の `dev` のサブモジュールはほかの 3 つの `dev` の先頭を指してよく、指してよいのは判定が「merge してよい」で CI も通った commit だけであること、が読める
  - covers: r6, r7
  - title: 決まりの文書に、4 つとも dev で作業し main はオーナーの OK で入れる、が書いてある
- [auto] s3-c3: リポジトリのルートで `grep -n '今までどおり.*main.*で作業する' CLAUDE.md AGENTS.md` と `grep -n 'main.*から切って.*main.*に merge' CLAUDE.md AGENTS.md` を実行する → どちらも 1 行も出ない
  - covers: r8
  - title: Sakka と Gekidan だけ main で作業する、という古い文が残っていない

## メモ
- 2026-12-06（13 時すぎ）: オーナーの Q12 の答えで足した行。オーナーの言葉「いいえ。Sakka と Gekidan にも dev を作り、4 つのリポジトリを同じ決まりにしてください（dev で作業し、デーモンが自動で入れるのも dev まで。main は公開した状態で、入れるのは私の OK）。…作る順の最初（1 の前）に、この切り替えを入れてください。.gitmodules、CI の対象のブランチ、CLAUDE.md と AGENTS.md の決まりも合わせて直してください。」
- P1 で、グループ「次の版」の先頭に置いた（作る順の最初。オーナー）。fix-files-across-commits・script-keep-mark・fix-verdict-unverified とは after で縛らない（オーナー「互いに after で縛らないでほしい」）。リスクフラグの条件にはどれも当たらない（ブランチとファイルの直し。GitHub に push されたかは手元の `origin/dev` で見て、GitHub の API は読まない。git は手元の道具で `third-party-app` に数えない）。先行調査は作らない。
- 役割の分け方（とりまとめ役が確かめた事実）: Sakka と Gekidan の `dev` を `main` と同じ commit から作って push し、手元の checkout を `dev` にするのは、とりまとめ役が修正ループの **前** に行う（開発役はブランチを作らず、push もしない）。そのため s1-c1 と s1-c3 は、修正ループを始める前から通る見込み（直しの証拠にはならない。fix-review-hints の「着手前から通っていた」に出てよい）。開発役が直すのは `.gitmodules`、Sakka と Gekidan のワークフロー、`CLAUDE.md`・`AGENTS.md` の 4 つ（Daihon と Kantoku の CI は、もう `[dev, main]`）。
- 決まりの文の言い回しは開発役に任せる。中身はとりまとめ役の案の 4 つ（r7 の (a)〜(d)）に、オーナーの「デーモンが自動で入れるのも dev まで」を (a) の括弧として足した（Sakka の判断）。s3-c2 は文を読んで中身で見る。
- 決めずに残したこと（とりまとめ役の読みのまま）: README の先頭の CI の印は `branch=main` のまま（公開した状態を見せる）。この行では変えない。変えるなら聞きたかったこと。
- Gekidan の `.github/workflows/quick-start.yml` の `pull_request:` には今 `branches` が無く、どの pull request でも走る。r4 はそれを許す（書くなら `dev` と `main` の両方）。Quick start の CI の中身（`runs-on`・`permissions`・`uses`）は quick-start の s3-c1 が見ているので、ここでは見ない。
- 前からあるチェックへの影響（とりまとめ役が探した事実を Sakka が読んだ）:
  - quick-start-ci（通っている）は触らない。`origin/main` はこの行のあとも `v0.1.1` のままで、`dev` を `main` に入れたあとも対象のブランチに `main` が残るので、通り続ける見込み。
  - quick-start の s3-c1（作業中のフォルダの CI の設定に `main` への push と pull request があること）は、r4 で `main` を外さないので通り続ける。
  - 検証待ちの linux-ci-pass（s1-c3・s2-c3・s3-c1・s3-c3）、own-ci-watch（s1-c1・s2-c1・s4-c1）、portable-scripts（s1-c1）は、Sakka や Gekidan の `origin/main` を名指ししている。今回は文を変えず、それぞれの行に着手するときに `origin/dev` か `origin/main` かを見直す（とりまとめ役の代理回答のとおり）。linux-ci-pass の s3-c1 は、印が 3 つとも `branch=main` の今でも合っていない。
- 直す前（今）の作りでは、s1-c2（Sakka が `main`）、s2-c1（Sakka と Gekidan が `[main]`）、s3-c2・s3-c3（古い文）が落ちる。s1-c1 は、とりまとめ役が Sakka と Gekidan の `dev` を push する前は落ちる。

## 変更の要約
- 2026-12-06: 4 つのリポジトリを dev で作業する決まりにそろえる確かめを書いた
