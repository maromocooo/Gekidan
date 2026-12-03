---
id: stale-on-testbed
---

## 概要
チェックが通るかどうかは、チェックの文だけでなく、そのチェックが使う試験台や見本にも左右される。チェックの文が変わっていなくても、試験台や見本が変われば、前の「通った」は当てにならない。
2026-12-03 には、recheck-before-merge の 11 個が「通った」と記録されたあとで、見本の試験台の既定が「一部の機能は未実装」に戻った。チェックの文は変わっていなかったので、ページにも進み具合の一覧にも「通った」と出続けた。実際には、そのうち 10 個は試験台が全部ある状態でないと通らなかった。次の見張りが走れば落ちたことは分かるが、それまでのあいだ、当てにならない「通った」が見えていた。
試験台や見本が変わったら、それを使うチェックの「通った」は、見張りを待たずに検証待ちとして見えるようにする。どのファイルが変わったから戻ったのかも分かるようにする。見張るのは、試験台・見本の原本を置く場所（rerun-before-done で決める原本の場所）だけにする。その外（見本を一時フォルダに写した先など）が変わっただけでは戻さないので、見張りの手間は無駄に増えない。

## 要件
- r1: 原本の場所（試験台・見本の原本を置く場所）のファイルが、見張りが記録を付けたときから変わったら、commit したかどうかにかかわらず、そのファイルを使うチェックは「通った」と出ず、進み具合の一覧とページに検証待ちと出る
- r2: r1 で検証待ちと出るのは、見張りが次に走るのを待たず、原本の場所のファイルが変わったその時から
- r3: r1 で検証待ちになったチェックには、理由として、変わった原本の場所のファイルが出る
- r4: 原本の場所の外のファイルが変わっただけでは、記録は「通った」のまま出る
- r5: 次の見張りは、r1 で検証待ちになったチェックを飛ばさずに確かめ直し、通れば「通った」に、落ちれば「落ちた」になる
- r6: 原本の場所は、rerun-before-done の r7 で決める場所と同じ決め方を使い、プロダクトごとに 1 か所で決める

## ステップ

### Step 1: 原本の場所の外を変えても戻らない
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-stale-testbed && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-stale-testbed && cd ~/Gekidan/.tmp/try-stale-testbed && mkdir testbed && cp ~/Gekidan/Daihon/examples/sample-project/sample-cli testbed/` のあと、rerun-before-done で決めた書き方（Kantoku の README に書かれた書き方）で、このリポジトリの原本の場所を `testbed/` に決めてから `git init -q && git add -A && git commit -qm base && PATH="$PWD/testbed:$PATH" kantoku watch --once --force --no-model --scenario session-start` のあと `daihon status` を実行する → `kantoku watch` で `s1-c1` と `s1-c2` が通ったと出て、`daihon status` には `session-start` の検証待ちのチェックとして `s1-c1`・`s1-c2` が出ない
  - covers: r6
- [auto] s1-c2: 続けて `echo メモ > notes.txt && git add -A && git commit -qm notes && daihon status` を実行する（原本の場所の外にファイルを 1 つ足す） → `session-start` の検証待ちのチェックとして `s1-c1`・`s1-c2` は出ない
  - covers: r4

### Step 2: 試験台を変えると、見張りを待たずに検証待ちと出る
- [auto] s2-c1: 続けて `echo '# 足した行' >> testbed/sample-cli && daihon status` を実行する（`kantoku watch` は走らせない） → `session-start` の検証待ちのチェックとして `s1-c1` と `s1-c2` が出て、理由として原本の場所の `testbed/sample-cli` が変わったことが出る
  - covers: r1, r2, r3
- [auto] s2-c2: 続けて `git add -A && git commit -qm testbed && daihon status` を実行する → commit したあとも、`session-start` の検証待ちのチェックとして `s1-c1` と `s1-c2` が理由つきで出る
  - covers: r1
- [auto] s2-c3: 続けて `daihon view --out view.html && sed -e 's/<[^>]*>//g' view.html > view.txt` を実行し、`view.txt` の `session-start` の所を読む → `s1-c1` と `s1-c2` が「通った」ではなく検証待ちと出て、理由として `testbed/sample-cli` が出る
  - covers: r1, r3

### Step 3: 確かめ直せば、結果どおりに戻る
- [auto] s3-c1: 続けて `PATH="$PWD/testbed:$PATH" kantoku watch --once --no-model --scenario session-start` のあと `daihon status` を実行する（`--force` は付けない） → `kantoku watch` は飛ばさずに `s1-c1` と `s1-c2` を再実行用スクリプトで確かめ直して通ったと出し、`daihon status` には `session-start` の検証待ちのチェックとして `s1-c1`・`s1-c2` が出ない
  - covers: r5
- [auto] s3-c2: 続けて `printf '#!/bin/sh\necho broken >&2\nexit 1\n' > testbed/sample-cli && git add -A && git commit -qm broken && daihon status` のあと `PATH="$PWD/testbed:$PATH" kantoku watch --once --no-model --scenario session-start` と `daihon status` を実行する（試験台を、何をしても落ちるものに置き換える） → 1 回目の `daihon status` では `s1-c1` と `s1-c2` が検証待ちと出て、`kantoku watch` では `s1-c1` が落ちたと出て、2 回目の `daihon status` では `session-start` が「止まっている」と出る
  - covers: r1, r5

## メモ
- 2026-12-03（オーナー）: チェックの手順の書き換えだけでなく、そのチェックが使う試験台や見本が変わったときも、記録を自動で検証待ちに戻す。recheck-before-merge のように、ビューアーでは「通った」と出ているのに当てにならない状態を作らないため。作るのは rerun-before-done のあと。
- 「見張りを待たずに」（r2）は、オーナーの理由（当てにならない「通った」を見せない）から Sakka が書いた。次の見張りで戻すだけだと、それまでのあいだ「通った」が見え続け、12/3 と同じことが起きる。
- やり方は作る側に任せる。状態を書くのは Kantoku だけという決まりは守る。例: 見張りが記録を付けるときに、使った試験台・見本の指紋を記録に残し、daihon-core が表示のときに今のものと比べる（stale-on-edit の定義のハッシュと同じ形）。この例なら、検証待ちに戻すために状態を書き換えなくてよい。
- 2026-12-03（オーナーが rerun-before-done の範囲を絞ったのにあわせて）: 「試験台・見本」を、rerun-before-done と同じ「原本の場所」（道具のリポジトリにある試験台・見本の原本を置く場所）にそろえた。見本を写した先は開発中のプロダクトなので、変わっても検証待ちに戻さない。行の 1 行の説明は変えていない。
- チェックごとに、どの試験台・見本を使うかを細かく持つか、台本全体で 1 つにまとめるかは、作る側に任せた（とりまとめ役の代理回答）。台本全体でまとめる場合は、試験台が変わるとほかのシナリオの「通った」も検証待ちになる。チェックでは `session-start` の `s1-c1`・`s1-c2` だけを見ているので、どちらのやり方でも通る。
- 人が実機で確かめた記録（`by: human`）は、試験台・見本が変わっても戻さない（Sakka の仮決め）。12/3 に起きたのは見張りの記録で、人の確認をやり直す手間を増やさないため。
