---
id: enqueue-check
---

## 概要
本物での試し（12/7）で、ペルソナを承認したあと、だれも行を修正ループの順番待ちに入れず、様子を見るにも次に何をすればよいかが出なかった。入口がいま入れられる行を出すには（status-enqueue-ready）、その行を順番待ちに入れられるかを知る口が要る。
いまは、順番待ちに入れる口は、入れられるときは入れてしまい、入れられないときに理由を出して断るだけで、入れずに確かめる形が無い。入口は台本のファイルを自分では読まない決まりなので、入れられるかの規則を入口に写すと、Kantoku の規則とずれていく。
この行では、Kantoku の順番待ちに入れる口に、入れずに確かめる形を足す。答えは、そのとき実際に入れようとした場合と同じ規則で決まり、順番待ちは変わらない。

## 要件
- r1: `kantoku fix --enqueue <シナリオ> --check [--json]` で、そのシナリオを順番待ちに入れられるかを、入れずに確かめられる。順番待ちのファイル（`state/fix-queue.json`）は作りも変えもしない
- r2: 答えは、そのとき `--enqueue` を打った場合と同じ規則で決まる。入れられるなら、入れられることが出て終了コード 0（`--json` の `outcome` が `would_add`）。もう入っているなら、`--enqueue` と同じくもう入っていることが出て終了コード 0（`outcome` が `already`）。入れられないなら、`--enqueue` と同じ理由を全部出し、`--enqueue` が断るときと同じ 0 でない終了コードで終わる（`outcome` が `refused`、理由は `reasons`）
- r3: 中から呼ばれた印 `GEKIDAN_INSIDE_RUN` があるときは、`--enqueue` と同じく入れられないと答える（理由に `GEKIDAN_INSIDE_RUN` がある）。目印 `DAIHON_AGENT` だけのときは、印の無いときと同じ答えになる
- r4: `--check` を `--enqueue` なしで打つと、使い方の誤りとして 0 でない終了コードで終わる
- r5: Kantoku の README（英語と日本語）の `--enqueue` を含む段落に、`--check` が書いてある。英語の README にはひらがなとカタカナを書かない

## ステップ

### Step 1: 入れずに確かめる
- [auto] s1-c1: 始めに環境変数 `GEKIDAN_INSIDE_RUN` が空でないかを確かめ、空でなければ、印を外さずに（`unset`・`env -u`・空の値・`env -i` を使わずに）何も変えないまま「この環境では確かめられない」（終了コード 77）で終わる。空のときだけ、リポジトリのルートで fix-queue-request の s1-c1 と同じ準備をし、目印の無いシェルで `PATH="$ROOT/.tools/bin:$PATH"` にして、`kantoku fix --enqueue session-start --check > "$D/t1.txt"; echo "exit=$?"`・`kantoku fix --enqueue session-start --check --json > "$D/c1.json"; echo "exit=$?"`・`test -e daihon/state/fix-queue.json; echo "q=$?"` を順に実行する。続けて `kantoku fix --enqueue session-start` のあと、`kantoku fix --enqueue session-start --check --json > "$D/c2.json"; echo "exit=$?"` と `kantoku fix --queue --json > "$D/q.json"` を実行する → 最初の 2 回は `exit=0` で、`t1.txt` に `session-start` があり、`c1.json` の `.outcome` が `would_add`、`.scenario` が `session-start`。`q=1`（確かめただけでは順番待ちのファイルができない）。入れたあとの確かめは `exit=0` で、`c2.json` の `.outcome` が `already`。`q.json` の、`scenario` が `session-start` の項目は 1 つだけ
  - covers: r1, r2
  - title: 入れられるかを入れずに確かめられ、入れたあとはもう入っていると出る
- [auto] s1-c2: リポジトリのルートで fix-queue-request の s1-c1 と同じ準備をし、目印の無いシェルで、`session-archive`・`hotkey-resume`・`session-handoff`・`done-notify`・`cloud-sync` のそれぞれについて、`kantoku fix --enqueue <シナリオ> --check --json > "$D/c-<シナリオ>.json"; echo "check=$?"` と `kantoku fix --enqueue <シナリオ> --json > "$D/e-<シナリオ>.json"; echo "enqueue=$?"` を順に実行する（見本では、どれも fix-queue-request の s1-c2 のとおり入れられない） → 5 つとも、`check=` のあとが 0 でなく、`enqueue=` のあとと同じ数。`c-<シナリオ>.json` の `.outcome` が `refused` で、`.reasons` が `e-<シナリオ>.json` の `.reasons` と同じ。`c-session-handoff.json` の `.reasons` に `session-start` と `two-machine-dev` がある。`daihon/state/fix-queue.json` はできていない
  - covers: r1, r2
  - title: 入れられない行は、入れる口と同じ理由と終了コードで、入れられないと出る
- [auto] s1-c3: s1-c1 と同じく `GEKIDAN_INSIDE_RUN` を確かめ、空でなければ印を外さずに終了コード 77 で終わる。空のときだけ、リポジトリのルートで fix-queue-request の s1-c1 と同じ準備をし、`GEKIDAN_INSIDE_RUN=kantoku-fix kantoku fix --enqueue session-start --check --json > "$D/c3.json"; echo "exit=$?"`・`DAIHON_AGENT=caller-x kantoku fix --enqueue session-start --check --json > "$D/c4.json"; echo "exit=$?"`・`kantoku fix --check; echo "exit=$?"` を順に実行する → 1 回目は `exit=` のあとが 0 でなく、`c3.json` の `.outcome` が `refused` で、`.reasons` に `GEKIDAN_INSIDE_RUN` がある。2 回目は `exit=0` で、`c4.json` の `.outcome` が `would_add`。3 回目は `exit=` のあとが 0 でない。`daihon/state/fix-queue.json` はできていない
  - covers: r3, r4
  - title: 中から呼ばれた所では入れられないと答え、目印だけなら同じ答えになる

### Step 2: README
- [auto] s2-c1: リポジトリのルートで `Kantoku/README.md` と `Kantoku/README.ja.md` を読む → どちらにも、`--enqueue` を含む段落（空行で区切られたまとまり）のうち 1 つに `--check` がある。`Kantoku/README.md` のコードブロックの外にひらがなとカタカナが無い
  - covers: r5
  - title: README に、入れずに確かめる口が書いてある

## メモ
- 2026-12-07（夜）: とりまとめ役の依頼で詳細を書いた。依頼の 2（承認のあと、だれも順番待ちに入れない）のうち、入れられるかを入れずに確かめる Kantoku の口だけをこの行にした。様子を見るに出すのは status-enqueue-ready。この詳細のメモで「代理の答え」と書いたものは、とりまとめ役の読み（本人の言葉ではない）。
- **Kantoku の口を足した理由**（Sakka の判断）: 入口は 3 つの道具の機械向けの出力を読むだけで、台本を自分では読まない（gekidan-status の r8）。`daihon status --json` の依存と承認から入口が自分で決める形もあるが、それだと Kantoku の入れる口の規則（詳細がある、見送りでない、作り終わっていない、中から呼ばれた印など）を入口に写すことになり、片方だけ直したときにずれる。入れる口と同じ規則で答える口なら、入口が「入れられる」と出した行は、そのコマンドを打てば必ず入る。代理の答えの「要るなら、Kantoku の側に、書き込まずに確かめる口を足す行にしてよい」のとおり。
- **口の形**（Sakka の仮決め）: `--enqueue` に `--check` を足す形にした（入れる口と同じ規則であることが名前で分かるため）。`--dry-run` は「タスクのファイルを置いて止まる」意味でもう使っているので使わない。JSON の `outcome` は入れる口（`added`・`already`・`refused`）にそろえ、入れたことの代わりに `would_add` とした。
- **中から呼ばれた印**（r3）: 確かめるだけの口でも、入れる口と同じ答え（入れられない）を返す（同じ規則で答えるため）。中から呼ばれたエージェントが「入れられる」と読んで入れようとしても断られるので、答えを合わせたほうが迷わない（Sakka の判断）。
- 前からあるチェックの文は変えていない。fix-queue-request の確かめ（`--enqueue`・`--dequeue`・`--queue`）は、この口を足しても変わらない。
- 直す前の道具では、`--check` が無いので s1-c1〜s1-c3 は落ちる（s1-c3 の 3 回目は使い方の誤りで 0 でなくなるが、1・2 回目で落ちる）。s2-c1 は当たる語が無いので落ちる。
- リスクフラグの条件にはどれも当たらない。

## 変更の要約
- 2026-12-07: 順番待ちに入れられるかを、入れずに確かめる口の確かめを書いた
