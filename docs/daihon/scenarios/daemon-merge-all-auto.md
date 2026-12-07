---
id: daemon-merge-all-auto
---

## 概要
daemon-auto-merge のデーモンは、修正ループの判定が「merge してよい」で、締めの一覧に何も出なかった直しを、作業用のブランチ dev に自動で入れる。担当のシナリオのチェックが全部通っているかは、判定の中身に任せていて、入れる条件としては見ていない。判定に穴があると（Issue #65）、確かめていないチェックを抱えた直しが、人の目を通らずに dev に入る。
オーナーの言葉（12/7）「デーモンが自動で dev に入れる条件にも、『担当のシナリオのチェックが全部通っている』をはっきり入れてください。」
この行では、判定とは別に、修正ループの終わりの台本の状態から、担当のシナリオの自動のチェックが全部通っているかをデーモン自身が数え、通っていないものが 1 つでもあれば入れない。入れなかったときは、どのチェックが通っていなかったかを知らせと状態に出す。

## 要件
- r1: デーモンが直しを `dev` に入れる条件に、判定と締めの一覧とは別の条件として、担当のシナリオの自動のチェックが全部通っていること（修正ループの終わりの台本の状態から数える。判定の文は読まない）が加わる
- r2: r1 を満たさないときは、判定によらず `dev` に入れず、判定が「merge しない」のとき（daemon-auto-merge の r2）と同じく、直しをシナリオごとのブランチに commit して残し、作業中のフォルダを `dev` の先頭に戻して、入れられずに終わった回に数える
- r3: r1 を満たさなかったときの知らせ（`.kantoku/notifications.jsonl` の `kind` が `auto_fix` で、`data.reason` が `merge_blocked` の行）に、通っていないチェックが `<シナリオ>/<チェック>` の形で入る。`kantoku daemon status --json` の `.auto_fix.repos[].last` に `unpassed`（担当のシナリオの、通っていない自動のチェックの `<シナリオ>/<チェック>` の配列。全部通っていれば空の配列）がある
- r4: 人の確認（manual）のチェックは数えない（fix-verdict-all-auto の r6 と同じ）
- r5: 修正ループの締めの「確かめられなかったチェック」（fix-verdict-all-auto の r4）のうち、担当のシナリオの外のものは、入れない理由にしない（仮決め）
- r6: Kantoku の README（英語と日本語）の、デーモンが `dev` に入れる条件を書いた所に、担当のシナリオの自動のチェックが全部通っていることが書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 担当のシナリオの自動のチェックが全部通っていなければ入れない
- [auto] s1-c1: リポジトリのルートで daemon-auto-merge の s1-c1 の準備 B をし、`$T/s/auto-fix.json` の `runs_per_day` を `1` にする。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`kantoku daemon status --json` を 1 秒おきに最大 60 秒見て `.auto_fix.repos[0].reason` が `daily_limit` になるまで待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める（見本の `session-handoff` は、開発役が直すと `s2-c1` は通るが、強いモデルを使わないので検証待ちの `s1-c1` が確かめられない） → `st.json` の `.auto_fix.repos[0].last` は、`scenario` が `session-handoff`、`outcome` が `kept`、`branch` が `auto-fix/session-handoff` で、`unpassed` に `session-handoff/s1-c1` がある。`session-handoff` の `failures` が `1`。`git branch --show-current` が `dev` で、`git log --oneline dev | wc -l` が `1`。作業中のフォルダに `fixed.txt` が無く、`git ls-tree -r --name-only auto-fix/session-handoff` に `fixed.txt` がある。`.kantoku/notifications.jsonl` に、`data.reason` が `merge_blocked` で `session-handoff/s1-c1` を含む行がある
  - covers: r1, r2, r3
  - title: 担当のシナリオに確かめられないチェックが残った直しは、dev に入れずにブランチに残す
- [auto] s1-c2: リポジトリのルートで準備 B をする。ただし commit の前に fix-verdict-all-auto の s2-c1 の準備 H（写しの `session-handoff` から `s1-c1` を除く）をする。`kantoku auto-fix --enable --worker "cmd:sh $T/fix.sh" --max-retries 1` と `SAMPLE_CLI_FULL=1 kantoku daemon start` を実行し、`.auto_fix.repos[0].last.outcome` が空でなくなるまで（最大 60 秒）待ち、`sleep 3` のあと `kantoku daemon status --json > "$T/st.json"` を実行して、デーモンを止める（`session-handoff` に残るのは人の確認 `s2-c2` だけ。担当でない `session-start` には、強いモデルが無いので確かめられない検証待ちの `s1-c3` が残る） → `st.json` の `.auto_fix.repos[0].last` は、`outcome` が `merged`、`unpassed` が空の配列。`git log -1 --format=%P dev` に親が 2 つあり、`git ls-tree -r --name-only dev` に `fixed.txt` がある
  - covers: r1, r3, r4, r5
  - title: 自動のチェックが全部通った直しは、人の確認やほかのシナリオの検証待ちが残っていても dev に入る

### Step 2: README
- [auto] s2-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` の、`kantoku auto-fix` を含む節（`## ` か `### ` の見出しの範囲）を読む → 日本語の節に、`dev` に入れる条件として、担当のシナリオの自動のチェックが全部通っていることが書いてある。英語の節に、同じことを言う文（`automated checks` か `auto checks` と、`pass` を含む）がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r6
  - title: README に、自動のチェックが全部通っていることが入れる条件だと書いてある

## メモ
- 2026-12-07: とりまとめ役の依頼で詳細を書いた。オーナーの言葉は概要に写したもの（12/7、終わりのまとめの確認への答え）。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **別の行にした**（Sakka の判断）: 足す先の daemon-auto-merge は通っているので、そこに足さなかった。代理の答えは「判定の行と 1 本にしてもよい」だったが、1 本を小さくするほうを勧められたので分けた。作る順は fix-verdict-all-auto のあと（after で縛った）。判定が直ったあとは、r1 を満たさない直しは判定も「merge しない」になるので、この行の条件は、判定に穴があったときの二重の守りになる。
- **満たさないときの扱い**（r2）: 代理の答えは「ほかの条件と同じく、ブランチに残してページに判断として出す」だったが、Sakka は「merge しない」と同じ扱い（ブランチに残し、入れられずに終わった回に数える）にした。判定が直ったあとは、この条件を満たさない回は判定も「merge しない」になり、同じ回が判定では数えられ、この条件では判断待ちになるという食い違いが出るため。人の判断を待たせるより、あとでもう一度回して 3 回で止まるほうが、強いモデルが一時的に使えなかった回を拾える。前の回の聞きたかったことの 2 つめ。オーナーの答え待ち。お勧めで進めている（とりまとめ役の代理回答）。
- 2026-12-07（2 回目）: オーナーのくわしい答え（確認 2）が届いた。前の回の形が言葉と合っていたので、要件とチェックは変えていない。確認 4「Gekidan 自身は、デーモンに自動で入れさせない形で OK です」により、Gekidan 自身では、この条件を満たしても入れない（daemon-auto-merge の r8 のまま）。
- **数え方**（r1）: 状態から数える（判定の文を読まない）のは代理の答えのとおり。数えるのは、修正ループの終わりの台本全体の見張り直しのあとの、担当のシナリオの自動のチェックの状態（通った以外は全部、通っていないに数える）。
- **人の確認**（r4）: fix-verdict-all-auto の r6 と同じく数えない（オーナーの答え待ち。お勧めで進めている）。
- **対象の外の確かめられなかったチェック**（r5）: 入れない理由にしない（Sakka の仮決め）。オーナーの言葉は「担当のシナリオのチェックが全部通っている」なので。対象の外で前から落ちていたものは、今までどおり順番待ちに入る。
- **強いモデルの無いデーモン**: この行が入ると、強いモデルの設定が無いデーモンは、新しく足したチェック（記録もスクリプトも無い）を確かめられないので、作るとして入れたシナリオ（`build`）を `dev` に入れられなくなる（3 回で止まって知らせる）。デーモンで新しいシナリオを作らせるには、強いモデルの設定が要る。本物で試すとき（オーナーの順の 2 つめ）に気をつけること。
- s1-c1 は `runs_per_day` を 1 にして、2 回目が回らないようにした（入れられずに終わった回のあと、あとでもう一度回すため、数えた回数がぶれないように）。s1-c2 は準備 H で、見本のいつもの検証待ちを写しから除き、入る形を見る。
- チェックは daemon-auto-merge と同じ形（デーモンの状態のフォルダとデータベースを一時フォルダに、launchd は使わない、終わりに必ず `kantoku daemon stop`、待つ所は「最大 n 秒、1 秒おきに見る」、決まった長さの `sleep` は 5 秒まで）。偽の開発役で、本物のモデルは呼ばない。
- 直す前の道具では、s1-c1 は `merged` になって落ちる。s1-c2 は `unpassed` が無いので落ちる。s2-c1 は当たる文が無いので落ちる。
- daemon-auto-merge・daemon-auto-fix・daemon-fix-rebuild の前からあるチェックで、見本の `session-handoff` を回して入る形（`merged`）や判定が「merge してよい」を前提にしたものは、準備 H を足して直した（一覧のメモの「v0.2.0 の前に」）。
- リスクフラグの条件にはどれも当たらない（ページの判断は使わない。1 台の機械の中）。先行調査は作らない。

## 変更の要約
- 2026-12-07: 担当のシナリオの自動のチェックが全部通っていなければ dev に入れない確かめを書いた
