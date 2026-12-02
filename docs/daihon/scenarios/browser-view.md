---
id: browser-view
---

## 概要
オーナーが読むのはペルソナの定義とシナリオの 1 行までなので、そこだけを 1 枚のページにまとめ、台本とコードのある Mac Studio ではなく、手元の別の Mac のブラウザから見られるようにする。
承認待ちのペルソナと、前回から足した・変えた・見送ったシナリオが、ひと目で分かるようにする。ページは見るためだけのもので、承認や記録は今までどおりターミナルで行う。
ページは LAN には出さず、Studio の中だけで出して、手元の Mac からは ssh の転送ごしに見る。
同じページを、あとで Kantoku のアプリでも出せるように、ページを作る所は台本を読む共通の部品に置く（アプリの画面とまとめる話は app-view で別に扱う）。

## 要件
- r1: ペルソナが定義まで読める形で、承認済みか承認待ちかつきで出て、承認待ち（承認後に変わったものを含む）は承認済みより上に、目立つ形でまとまって出る
- r2: 稼働中のシナリオが 1 行ずつ、優先度・ペルソナ・説明・進み具合つきで出て、見送りは理由つきで別に出る
- r3: 比べる版から足した・変えた・見送ったシナリオが変更の一覧に出て、一覧の該当する行に文字の印が付く。比べる版を省くと HEAD と比べる
- r4: ページは 1 枚で完結し、外部の URL を読み込まない
- r5: ページを出すときは 127.0.0.1 だけで待ち受け、開き直すたびに台本を読み直し、Ctrl-C で止まる
- r6: ブラウザからは見るだけで、承認や記録をする操作が無い
- r7: 使い方（書き出す・出す・ポート・比べる版）と、別の Mac から見るときの転送のしかたが、コマンドの出力から分かる
- r8: ページを作る所は共通クレート daihon-core にあり、Kantoku のアプリから同じものを呼べる
- r9: 別の Mac のブラウザで、転送ごしにページが開ける

## ステップ

### Step 1: 1 枚の HTML に書き出す
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-view && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-view && cd ~/Gekidan/.tmp/try-view && git init -q && git add -A && git commit -qm base && daihon view --out view.html && textutil -convert txt -stdout view.html > view.txt` を実行する → 終了コード 0 で、`view.txt` の「承認待ち」の下に `two-machine-dev`（承認後に変更あり）がその人物像「家の Linux のデスクトップと、持ち歩く macOS のノート PC を使い分けて開発している」とともに出て、そのあとの「承認済み」の下に `solo-dev` が出る
  - covers: r1
- [auto] s1-c2: 続けて `view.txt` を読む → 稼働中の 5 本が優先度・ペルソナ・説明・進み具合つきで並び（`session-handoff` は「止まっている」、`done-notify` は「人の確認待ち」、`session-archive` は「詳細なし」）、「見送り」の下に `cloud-sync` と `session-share-link` が理由つきで出る
  - covers: r2
- [auto] s1-c3: 続けて `grep -Eci 'https?://|<form|<button' view.html` を実行する → `0` と出る（外部の URL も、承認や記録をするフォームやボタンも無い）
  - covers: r4, r6
- [auto] s1-c4: `daihon view --help` を実行する → `--out`・`--serve`・`--port`（既定 8787）・`--since`（省くと HEAD と比べる）の説明が出る
  - covers: r7
- [auto] s1-c5: `grep -rlE '<!(doctype|DOCTYPE) html' ~/Gekidan/Daihon/src ~/Gekidan/Daihon/crates/daihon-core/src` を実行する → ページの雛形を持つファイルが `crates/daihon-core/src` の下にだけあり、`Daihon/src` の下には無い
  - covers: r8

### Step 2: 前回からの変更を目立たせる
- [auto] s2-c1: 続けて `perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md && perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md && perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md && daihon view --out view.html && textutil -convert txt -stdout view.html > view.txt` を実行する → `view.txt` の「前回からの変更」（HEAD と比較）に、足した `session-rename`・変えた `session-start`・見送った `session-archive`（理由つき）の 3 件が出て、シナリオの一覧で `session-rename` の行に「追加」、`session-start` の行に「変更」の文字の印が付く
  - covers: r3
- [auto] s2-c2: 続けて `git add -A && git commit -qm next && daihon view --out now.html && daihon view --since HEAD~1 --out prev.html && textutil -convert txt -stdout now.html > now.txt && textutil -convert txt -stdout prev.html > prev.txt` を実行する → `now.txt` は「前回からの変更」が変更なしで、印の付いた行が無く、`prev.txt` には s2-c1 と同じ 3 件と印が出る
  - covers: r3

### Step 3: ページを出す
- [auto] s3-c1: 続けて `daihon view --serve --port 18787` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18787/ > served.html && lsof -nP -iTCP:18787 -sTCP:LISTEN` を実行する → サーバの起動時の出力に `http://127.0.0.1:18787/` と、別の Mac から見るときの `ssh -N -L` の打ち方が出て、`served.html` に `session-rename` があり、待ち受けは `127.0.0.1:18787` の 1 行だけ（`*:18787` も LAN の IP も無い）
  - covers: r5, r7
- [auto] s3-c2: 続けてサーバを止めずに `perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md && curl -s --max-time 5 http://127.0.0.1:18787/` を実行する → 起動し直さなくても、返る HTML に「セッションの名前をあとで付け直す」がある
  - covers: r5
- [auto] s3-c3: 続けて `curl -s -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:18787/` を実行する → `2` で始まらない番号（例: `405`）が出て、`daihon/state/` の中身が変わっていない
  - covers: r6
- [auto] s3-c4: 続けてサーバのプロセスに Ctrl-C（`kill -INT`）を送る → 5 秒以内にサーバが終わり、`lsof -nP -iTCP:18787 -sTCP:LISTEN` が何も出さない
  - covers: r5

### Step 4: 別の Mac のブラウザで見る
- [manual:x-other-machine] [foundation] s4-c1: Studio で `daihon view --serve`（先行調査の段階では箱の試作のサーバ）を動かし、Air で `ssh -N -L 8787:127.0.0.1:8787 <Studio>` を張って、Air のブラウザで `http://localhost:8787/` を開く → Studio のページが出る。Air から `http://<Studio の LAN の IP>:8787/` を開くと、つながらない
  - covers: r9
- [manual:visual] s4-c2: 続けて Gekidan の台本（`~/Gekidan`）で `daihon view --serve` を動かし、Air のブラウザで開く → 承認待ちのペルソナと、前回から変わった行の印が、スクロールしなくても最初の画面で目に入り、ペルソナの定義とシナリオの 1 行が崩れずに読める
  - covers: r1, r3
- [manual:feel] s4-c3: 続けて Studio で台本の 1 行を書き換え、Air のブラウザでページを開き直す → 待たされたと感じずに（目安 2 秒以内）、書き換えた行が出る
  - covers: r5

## メモ
- 2026-12-02: 先行調査 browser-view-access は条件つき可だった（Studio から自分自身への ssh は公開鍵が無く、転送を試せなかった）。条件を受け入れてこの方式で進める。別の Mac から見る方法はまず ssh -L の転送にする（オーナー）。scp で写す別方式と見送りは採らない（とりまとめ役の仮決め。オーナーは普段から Air から Studio に ssh しているので、転送を張れない見込みは小さい）。
- 条件「Air から ssh -L を張り、Air のブラウザで開ける」は、要件 r9 と土台のチェック s4-c1 で覆われているので、チェックは足さず、定義も変えない。
- 土台確認の時期: 本来は先行調査で動いた時点で 1 回行うが、「人の確認は確認リストにまとめて 1 回だけ出す」というオーナーの指示を優先し、実装が済んでから s4-c1・s4-c2・s4-c3 を 1 つの確認リストにまとめて 1 回で確かめる（とりまとめ役の仮決め）。s4-c1 が落ちたら、先行調査の「不可のとき」の案から選び直す。
