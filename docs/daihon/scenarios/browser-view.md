---
id: browser-view
---

## 概要
オーナーが毎日見るのは、自分が何をすればよいかと、ペルソナとシナリオの 1 行と、前回からの変更までなので、それを人が読む形の 1 枚のページにまとめ、台本とコードのある Mac Studio ではなく、手元の別の Mac のブラウザから見られるようにする。
ページの一番上には、承認・人の確認・判断を「あなたがやること」として 1 か所に集める。そこが空になれば、その日の確認は終わり。承認と人の確認はページのボタンでその場で記録できるが、記録するのは状態だけで、台本の中身は書き換えない（中身は Sakka、状態は Kantoku と人の記録、の決まりはそのまま）。
「前回からの変更」は、オーナーが前回このページを見た時点と比べる。
ページは LAN には出さず、Studio の中だけで出して、手元の Mac からは ssh の転送ごしに見る。ほかのサイトから記録を送り込まれないよう、記録はページごとの合言葉があるときだけ受け付ける。
最初の作りは見た目の確認で「データを並べただけで、人が読む形になっていない」と落ちたので、オーナーが置いた見本 docs/design/viewer-mock.html の構成と見た目に沿って作り直す。見本の数字と中身は 12/2 時点の例で、ボタンは押した感じを試せるだけ。写すのは構成と見た目。
同じページを Kantoku のアプリでも出せるように、ページを作る所と記録を受け付ける口は台本を読む共通の部品に置く（アプリの画面を作り替える話は app-view で別に扱う）。

## 要件
- r4: ページは 1 枚で完結し、外部の URL を読み込まない（切り替えや開閉のためのスクリプトはページの中に持つ）
- r5: ページを出すときは 127.0.0.1 だけで待ち受け、開き直すたびに台本を読み直し、Ctrl-C で止まる
- r7: 使い方（書き出す・出す・ポート・比べる版・見た回の区切り）と、別の Mac から見るときの転送のしかたが、コマンドの出力から分かる
- r8: ページを作る所と記録を受け付ける口は共通クレート daihon-core にあり、Kantoku のアプリから同じものを呼べる
- r9: 別の Mac のブラウザで、転送ごしにページが開ける
- r10: 一番上の「あなたがやること」に、承認待ちのペルソナ（承認）、結果のない人の確認と土台の確認（人の確認）、落ちた人の確認・条件つき可と不可と期限切れの先行調査・詰まりの知らせ（判断）が件数つきで 1 か所に集まり、空になれば今日の確認が終わったと分かる。先行調査の結果待ちのシナリオの人の確認と土台の確認は、まだできないので出さず、そのシナリオの行に先行調査の結果待ちと書くだけにする。自動のチェックが落ちているシナリオの、結果のない人の確認も、修正ループで直るまで確かめても無駄になりうるので出さない
- r11: `--serve` で出したページでは、承認と人の確認（通った／落ちた。落ちたときは理由を 1 行）をボタンで記録でき、`daihon approve persona`・`daihon check` と同じ記録（人の確認は `by: human`）になる。落ちた人の確認の「作り直しを頼む」は発見を 1 件足すだけで、「あとで」は何も記録しない。詰まりの判断にはボタンを付けず、`sakka consult` の打ち方を出す。先行調査の判断にも `sakka consult` の打ち方を出す（条件つき可を可に上げるボタンは real-check-once で扱う）
- r12: ページのボタンが書くのは状態（承認・チェックの記録・先行調査の結果・発見）だけで、台本の中身（仕様・ペルソナ・一覧・詳細・先行調査・仕分け）を書き換える口が無い
- r13: 記録の送信は、ページを出すときに埋め込んだ合言葉が付いているときだけ受け付け、無い・違うときは HTTP の 403 で断って状態を変えない。GET では何も記録しない
- r14: `--out` で書き出したページには記録のボタンが無く、代わりに記録のコマンド（`daihon check …`・`daihon approve persona …`）が出る。落ちた人の確認には「作り直しを頼む」のボタンを出さず、「作り直しを頼むときは `daihon view --serve` のページで」と 1 行出す
- r15: 「前回からの変更」は既定で、前回ページを見た回の最後に出した時点の台本と状態と比べる。見た回は、前にページを出してから 30 分以上あいたら区切る（`--visit-gap` で変えられる）。同じ回の中で開き直しても印は消えない。はじめてのときは比べる相手が無いと出す。`--since <版>` を付けたときは、今までどおりその版と比べる。見た時点は手元の `.daihon/` にだけ覚え、台本ディレクトリには書かない
- r16: 「前回からの変更」には、足した・変えた・見送ったシナリオと、状態の変化（先行調査の結果、落ちた確認）が、commit していない変更も含めて出て、一覧の該当する行に文字の印（追加・変更）が付く
- r17: 進み具合は 1 本のバーと状態ごとの数で出る。シナリオは状態ごと（手が要る → 作業中 → まだ → 通った）に分かれて出て、通ったものは畳まれる。「手が要る」は人の確認待ち・人の確認が落ちた・詰まりの知らせ（未仕分けの `kind: stuck` の発見）が出たシナリオだけで、自動のチェックが落ちているだけのシナリオは修正ループが直せるので「作業中」に入る。部品ごと（一覧の見出しの区切り）と優先度ごとの並びにも切り替えられる。見送りは理由つきで別に出る
- r18: 1 行の主役は日本語の説明で、優先度・ID は小さく添える。ペルソナは、台本のペルソナが 2 人以上のときだけ小さく添え、1 人のときは添えない。依存待ちは ID ではなく、待っているシナリオの説明（先行調査なら問い）で書く
- r19: 行を開くと、要件と、各チェックの結果と根拠（誰が何で付けたか、落ちた理由）が見える
- r20: ペルソナは人物像と「我慢できないこと」が上に出て、残りは開いて読む。承認待ちのペルソナは印つきで承認済みより上に出て、承認したときから変わった見出しに印が付く
- r21: 最初の画面で「あなたがやること」が読め、全体が見本 docs/design/viewer-mock.html の構成と見た目に沿っていて、人が読む形になっている

## ステップ

### Step 1: 書き出したページで、やることと全体が分かる
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-view && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-view && cd ~/Gekidan/.tmp/try-view && git init -q && git add -A && git commit -qm base && daihon view --out view.html && textutil -convert txt -stdout view.html > view.txt` を実行する → 終了コード 0 で、`view.txt` のペルソナの欄に、承認待ちの `two-machine-dev`（「前回の承認から書き換わった」の印つき）が承認済みの `solo-dev` より上に出て、どちらも人物像と「我慢できないこと」（`two-machine-dev` なら「引き継いだはずの作業が、もう片方のマシンで見つからないこと」）が読め、目的・前提知識・環境・しないことは `view.html` で開いて読む形（`<details>` の中）に入っている
  - covers: r20
- [auto] s1-c6: 続けて `view.txt` を読む → 最初の欄が件数つきの「あなたがやること」で、承認（`two-machine-dev`）、人の確認（`done-notify` の「題名に `demo`、本文に「失敗」と終了コードが、読める大きさで出ている」が、することと期待に分けて出る）、判断（先行調査 `notify-permission` が条件つき可で、`sakka consult --spike notify-permission` の打ち方つき）が出る
  - covers: r10
- [auto] s1-c13: 続けて `view.txt` を読む → 「あなたがやること」に、先行調査 `global-hotkey` の結果待ちの `hotkey-resume` の確認（「実キーボードで ctrl+alt+r を押す」ものと「OS の確認で入力の監視を許可する」もの）が 1 つも出ず、シナリオの一覧の `hotkey-resume` の行に先行調査の結果待ちであることが出る
  - covers: r10
- [auto] s1-c15: 続けて `view.txt` を読む → 「あなたがやること」に、自動のチェック `s2-c1` が落ちている `session-handoff` の人の確認（「ノート PC で pull してから `sample-cli resume demo` を実行する」もの）が出ない
  - covers: r10
- [auto] s1-c3: 続けて `grep -Eci 'https?://' view.html; grep -Eci '<form|<button[^>]*>[^<]*(承認する|通った|落ちた|作り直しを頼む)' view.html` を実行する → どちらも `0` と出て（外部の URL も、記録のボタンも無い）、`view.txt` の「あなたがやること」には代わりに `daihon approve persona two-machine-dev` と `daihon check done-notify s2-c2 --pass` が出ている
  - covers: r4, r14
- [auto] s1-c8: 続けて `view.txt` を読む → 「前回見たときからの変更」に、はじめて開いたので比べる相手が無いことが出て、一覧には変更の印の付いた行が無い
  - covers: r15
- [auto] s1-c2: 続けて `view.txt` を読む → 進み具合に「手が要る 1・作業中 2・まだ 2（うち詳細なし 1）・通った 0」と見送り 2 本の数が出て、シナリオが「手が要る」（人の確認待ちの `done-notify`）、「作業中」（`session-start` と、自動のチェックが落ちているだけの `session-handoff`）、「まだ」（`hotkey-resume`・`session-archive`）の順に分かれて並び、見送りの `cloud-sync` と `session-share-link` が理由つきで別に出る
  - covers: r17
- [auto] s1-c9: 続けて `view.txt` の各行を読む → どの行も日本語の説明が先に出て、そのあとに優先度・ID・ペルソナが添えられ（`session-handoff` なら `P0`・`session-handoff`・`@two-machine-dev`）、`session-archive` の行の待ちは ID の `session-start` ではなく「作業セッションを作り、一覧で確かめる」が通るのを待っている、と書かれ、`hotkey-resume` の行には先行調査の問い「端末を前に出していなくても、常駐させた sample-cli のプロセスがグローバルなキーボードショートカットを受け取れるか？」の結果を待っていることが出る
  - covers: r18
- [auto] s1-c14: `rm -rf ~/Gekidan/.tmp/try-view-one && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-view-one && cd ~/Gekidan/.tmp/try-view-one && rm daihon/personas/two-machine-dev.md && perl -pi -e 's/\@two-machine-dev/\@solo-dev/g; s/\@solo-dev \@solo-dev/\@solo-dev/g' daihon/scenarios.md && git init -q && git add -A && git commit -qm base && daihon view --out view.html && textutil -convert txt -stdout view.html > view.txt` を実行する（ペルソナが `solo-dev` の 1 人だけの台本にしてから） → 終了コード 0 で、`view.txt` のシナリオの行（見送りの行を含む）には優先度と ID が添えられていて、`@solo-dev` は 1 つも添えられていない。ペルソナの欄には `solo-dev` が出る
  - covers: r18
- [auto] s1-c10: 続けて `view.txt` の `session-handoff` の行の中身を読む → 要件 r1〜r3 の文と、チェックごとの結果と根拠が出る（`s2-c1` は「落ちた」で、強いモデル（`claude`）が付けたことと理由「実機の 2 台では SAMPLE_CLI_HOME がホームの下にあり、push しても引き継ぎの記録がもう 1 台に届かない」、`s1-c2` は「通った」でスクリプトの再実行で確かめたこと、`s2-c2` は人の確認がまだであること）
  - covers: r19
- [auto] s1-c11: 続けて `view.html` を読む → 状態ごと・部品ごと（「セッション」「知らせと呼び出し」）・優先度ごと（`P0`〜`P3`）の並びに切り替える口があり、最初は状態ごとの並びが出ていて、各行は開閉でき（`<details>`）、切り替えと開閉のスクリプトはページの中にだけある（`<script src=` が無い）
  - covers: r17, r4
- [auto] s1-c4: `daihon view --help` を実行する → `--out`・`--serve`・`--port`（既定 8787）・`--since`（省くと前回ページを見た時点と比べる）・`--visit-gap`（既定 30 分）の説明が出る
  - covers: r7
- [auto] s1-c5: `grep -rlE '<!(doctype|DOCTYPE) html' ~/Gekidan/Daihon/src ~/Gekidan/Daihon/crates/daihon-core/src` を実行する → ページの雛形を持つファイルが `crates/daihon-core/src` の下にだけあり、`Daihon/src` の下には無い
  - covers: r8
- [auto] s1-c12: `~/Gekidan/Daihon/src` の中の `daihon view` の処理を読む → ページの組み立て、合言葉の確かめ、記録の書き込みは daihon-core の公開された関数を呼んでいるだけで、CLI 側には HTML の組み立ても状態の書き込みも無い
  - covers: r8

### Step 2: 前回見たときからの変更を目立たせる
- [auto] s2-c1: 続けて `sleep 3 && perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md && perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md && perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md && daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' && daihon view --out view.html --visit-gap 2s && textutil -convert txt -stdout view.html > view.txt` を実行する → `view.txt` の「前回見たときからの変更」に、足した `session-rename`・変えた `session-start`・見送った `session-archive`（理由つき）と、落ちた確認 `done-notify` の `s2-c2`（理由「本文の字が小さい」）の 4 件が、どれも commit していないのに出て、シナリオの一覧で `session-rename` の行に「追加」、`session-start` の行に「変更」の文字の印が付く
  - covers: r15, r16
- [auto] s2-c3: 続けて、間をあけずに `daihon view --out view2.html --visit-gap 2s && textutil -convert txt -stdout view2.html > view2.txt` を実行する → `view2.txt` にも s2-c1 と同じ 4 件と印が出る（同じ回の中で開き直しても消えない）
  - covers: r15
- [auto] s2-c2: 続けて `sleep 3 && daihon view --out view3.html --visit-gap 2s && daihon view --since HEAD --out since.html && textutil -convert txt -stdout view3.html > view3.txt && textutil -convert txt -stdout since.html > since.txt` を実行する → `view3.txt` は「前回見たときからの変更」が変更なしで印の付いた行が無く、`since.txt` には HEAD と比べた変更として `session-rename`・`session-start`・`session-archive` の 3 件と印が出る
  - covers: r15
- [auto] s2-c4: 続けて `(cd daihon && find . -type f -exec shasum {} + | sort) > before.txt && daihon view --out view4.html && (cd daihon && find . -type f -exec shasum {} + | sort) > after.txt && diff before.txt after.txt && ls -A .daihon` を実行する → `diff` が何も出さず（ページを出しても台本ディレクトリは変わらない）、`.daihon` の下に見た時点の記録がある
  - covers: r15
- [auto] s2-c5: 続けて `textutil -convert txt -stdout view4.html > view4.txt && grep -Eci '<button[^>]*>[^<]*(作り直しを頼む|あとで)' view4.html` を実行する → `grep` が `0` と出て、`view4.txt` の「あなたがやること」の判断に、落ちた `done-notify` の `s2-c2` が理由「本文の字が小さい」つきで、`daihon check done-notify s2-c2 --pass` の打ち方と「作り直しを頼むときは `daihon view --serve` のページで」の 1 行とともに出る
  - covers: r14

### Step 3: ページを出し、ボタンで記録する
- [auto] s3-c1: 続けて `daihon view --serve --port 18787` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18787/ > served.html && lsof -nP -iTCP:18787 -sTCP:LISTEN` を実行する → サーバの起動時の出力に `http://127.0.0.1:18787/` と、別の Mac から見るときの `ssh -N -L` の打ち方が出て、`served.html` に `session-rename` があり、待ち受けは `127.0.0.1:18787` の 1 行だけ（`*:18787` も LAN の IP も無い）
  - covers: r5, r7
- [auto] s3-c2: 続けてサーバを止めずに `perl -pi -e 's/セッションの名前を後から変える/セッションの名前をあとで付け直す/' daihon/scenarios.md && curl -s --max-time 5 http://127.0.0.1:18787/` を実行する → 起動し直さなくても、返る HTML に「セッションの名前をあとで付け直す」がある
  - covers: r5
- [auto] s3-c3: 続けて `curl -s -o /dev/null -w '%{http_code}' -X POST http://127.0.0.1:18787/` を実行する → `2` で始まらない番号（例: `405`）が出て、`daihon/state/` の中身が変わっていない
  - covers: r13
- [auto] s3-c5: 続けて `curl -s --max-time 5 http://127.0.0.1:18787/ > page.html` でページを取り、`two-machine-dev` の「承認する」と `done-notify` の `s1-c1` の「通った」と同じ送信を、合言葉を付けずに、また違う合言葉を付けて `curl` で送り、同じ中身を GET でも送る → 合言葉の無い送信と違う送信はどれも `403` で断られ、GET を含めて、送る前後で `daihon/state/` の下のファイルの shasum が 1 つも変わらない
  - covers: r13
- [auto] s3-c6: 続けて `page.html` に埋め込まれた合言葉を取り出し、`two-machine-dev` の「承認する」と同じ送信を合言葉つきで `curl` で送る → `2` で始まる番号が返り、`daihon status` で `two-machine-dev` が承認済みになり、`daihon/state/approvals.json` の `two-machine-dev` の記録が `daihon approve persona` と同じ形（`by` が `owner`）で入る
  - covers: r11
- [auto] s3-c7: 続けて `done-notify` の `s1-c1` と `s2-c2` の「通った」を合言葉つきで送り、ページを取り直す → `daihon/state/scenarios/done-notify.json` の 2 つに `by: human` の `passed` が記録され、取り直したページでは `done-notify` が畳まれた「通った 1」の中に入り、「あなたがやること」から `two-machine-dev` の承認と `done-notify` の 2 件が消えている
  - covers: r11, r17
- [auto] s3-c8: 続けて `done-notify` の `s1-c1` の「落ちた」を、理由「許可の確認が出なかった」をつけて合言葉つきで送り、ページを取り直す → `done-notify.json` の `s1-c1` が `by: human` の `failed` で理由「許可の確認が出なかった」になり、「あなたがやること」に判断としてこの確認が「作り直しを頼む」「あとで」のボタンつきで出る
  - covers: r10, r11
- [auto] s3-c9: 続けて、中身（`spec.md`・`personas/`・`scenarios.md`・`scenarios/`・`spikes/`・`triage.md`）の shasum を控えてから、`s1-c1` の「作り直しを頼む」を合言葉つきで送り、`daihon validate` を実行する → `daihon/state/findings/` に `done-notify` と `s1-c1` を指す発見が 1 件だけ増え、控えた中身の shasum が 1 つも変わらず、`daihon validate` のエラーが 0 件
  - covers: r11, r12
- [auto] s3-c10: 続けて見本の発見 `daihon/state/findings/f-20261202-session-handoff-1.json` を写して、`id` を `f-20261202-session-handoff-9`、`kind` を `stuck` にしたもの（ファイル名も id に合わせる）を置き、ページを取り直す → 「あなたがやること」に判断として、詰まりの知らせ（`sakka consult --finding f-20261202-session-handoff-9` の打ち方つき）と、先行調査 `notify-permission` の条件つき可（`sakka consult --spike notify-permission` の打ち方つき）が出て、詰まりの知らせには記録のボタンが無く、シナリオの一覧で `session-handoff` が「作業中」から「手が要る」に移っている
  - covers: r10, r11, r17
- [auto] s3-c11: 続けて `git add -A && git commit -qm approved` のあと、`daihon/personas/two-machine-dev.md` の `## 環境` の下に `- 外出先ではタブレットも使う` を足し、ページを取り直す → 「あなたがやること」に `two-machine-dev` の承認が戻り、ペルソナのカードに「前回の承認から書き換わった」の印が、「環境」の見出しに変更の印が付き、ほかの見出しには印が付かない
  - covers: r20
- [auto] s3-c4: 続けてサーバのプロセスに Ctrl-C（`kill -INT`）を送る → 5 秒以内にサーバが終わり、`lsof -nP -iTCP:18787 -sTCP:LISTEN` が何も出さない
  - covers: r5

### Step 4: 別の Mac のブラウザで見る
- [manual:x-other-machine] [foundation] s4-c1: Studio で `daihon view --serve`（先行調査の段階では箱の試作のサーバ）を動かし、Air で `ssh -N -L 8787:127.0.0.1:8787 <Studio>` を張って、Air のブラウザで `http://localhost:8787/` を開く → Studio のページが出る。Air から `http://<Studio の LAN の IP>:8787/` を開くと、つながらない
  - covers: r9
- [manual:visual] s4-c2: Gekidan の台本（`~/Gekidan`）で `daihon view --serve` を動かし、Air のブラウザで開いて、「あなたがやること」にあるこの確認を、ページのボタンで記録する → 最初の画面で「あなたがやること」が読めて何をすればよいかが分かり、各行は日本語の説明が主役で、シナリオが状態ごとに分かれて通ったものは畳まれ、ペルソナは人物像と我慢できないことだけが上に出て、見本 docs/design/viewer-mock.html と同じくらい人が読む形になっている
  - covers: r10, r17, r18, r20, r21
- [manual:feel] s4-c3: 続けて Studio で台本の 1 行を書き換え、Air のブラウザでページを開き直す → 待たされたと感じずに（目安 2 秒以内）、書き換えた行が出る
  - covers: r5

## メモ
- 2026-12-02: 先行調査 browser-view-access は条件つき可だった（Studio から自分自身への ssh は公開鍵が無く、転送を試せなかった）。条件を受け入れてこの方式で進める。別の Mac から見る方法はまず ssh -L の転送にする（オーナー）。scp で写す別方式と見送りは採らない（とりまとめ役の仮決め。オーナーは普段から Air から Studio に ssh しているので、転送を張れない見込みは小さい）。
- 条件「Air から ssh -L を張り、Air のブラウザで開ける」は、要件 r9 と土台のチェック s4-c1 で覆われているので、チェックは足さず、定義も変えない。
- 土台確認の時期: 本来は先行調査で動いた時点で 1 回行うが、「人の確認は確認リストにまとめて 1 回だけ出す」というオーナーの指示を優先し、実装が済んでから s4-c1・s4-c2・s4-c3 を 1 つの確認リストにまとめて 1 回で確かめる（とりまとめ役の仮決め）。s4-c1 が落ちたら、先行調査の「不可のとき」の案から選び直す。
- 2026-12-02（作り直し）: 見た目の確認 s4-c2 が「ペルソナが長く、一覧の印がスクロールしないと見えない」「データを並べただけで、人が読む形になっていない」で落ちた。オーナーの見本 docs/design/viewer-mock.html に沿って、概要・要件・チェックを書き直した。
  - 見るだけのページから、承認と人の確認をボタンで記録できるページに変わった（オーナー）。コマンド、記録の中身、合言葉、「前回見た時点」の決め方は、とりまとめ役の仮決め。
  - オーナーがもう通した s4-c1・s4-c3 と、意味の変わらない s1-c5・s3-c1〜s3-c4 は定義を変えていない（s3-c3 は covers だけ変えた）。s1-c1〜s1-c4・s2-c1・s2-c2・s4-c2 は、同じ目的のまま新しい作りに合わせて定義を書き直したので、検証待ちに戻る。要件 r1・r2・r3・r6 は意味が変わったので消し、r10 以降を足した（消した id は使い回さない）。
  - 状態ごとの分け方は、手が要る = 止まっている・人の確認待ち、作業中 = 作業中、まだ = 未検証・詳細なし、通った = 通った、とした（Sakka の仮決め）。
  - s4-c2 は、作り直したページの「あなたがやること」からオーナーに出す（オーナー）。
- 2026-12-03（オーナーの回答。とりまとめ役のお勧めどおり）: Sakka の 5 つの質問への答えを入れた。
  - 「手が要る」は人の確認待ち・人の確認が落ちた・詰まりの知らせが出たシナリオだけにし、自動のチェックが落ちているだけのものは「作業中」にした（12/2 の Sakka の仮決めを覆した）。r17 を書き直し、s1-c2 の数と分け方を直し、s3-c10 に詰まりの知らせで「手が要る」に移ることを足した。
  - 先行調査の結果待ちのシナリオの人の確認は「あなたがやること」に出さない（r10、s1-c13）。manual-batch の r2・foundation-check の r1 と同じ決まり。
  - ペルソナは、ペルソナが 2 人以上の台本でだけ行に添える（r18、s1-c14）。見本はペルソナが 2 人なので s1-c9 は変えていない。
  - `--out` のページの落ちた人の確認には「作り直しを頼む」を出さず、`--serve` のページで頼む旨を 1 行出す（r14、s2-c5）。
  - ペルソナの「承認したときから変わった見出し」は今の作りのまま（手元の `.daihon/` の控えを先に見て、無ければ git の履歴から探す）。チェックは変えていない。
  - 条件つき可の先行調査を可に上げるボタンは real-check-once 側に置く。このシナリオだけを先に作っても通り、あとでボタンが足されても落ちないように、s3-c10 の「どちらにも記録のボタンが無い」を「詰まりの知らせには記録のボタンが無い」に直し、r11・r12 をボタンが足されても矛盾しない書き方にした。
  - 定義を変えたのは s1-c2・s3-c10 の 2 つ（検証待ちに戻る）。足したのは s1-c13・s1-c14・s2-c5。
- 2026-12-03（2 回目の回答。オーナー）: 自動のチェックが落ちているシナリオの、結果のない人の確認は「あなたがやること」に出さない（Sakka のお勧めどおり）。r10 に書き足し、s1-c15 を足した。今のページは状態が「人の確認待ち」のシナリオの人の確認だけを出すので、作りを変えずに通る見込み。既存のチェックの定義は変えていない。
- 修正ループの順番待ちの件数を進み具合の欄に出す件は、順番待ちを作る recheck-before-merge の側で確かめる（このシナリオを先に作っても通るように）。
