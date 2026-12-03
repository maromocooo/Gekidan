---
id: view-choices-undo
---

## 概要
browser-view のページで、オーナーが判断のカードを読んで、その場で選ぶだけで済むようにする。先行調査の結果や詰まりの知らせの判断では、選べる道（「不可のとき」の案、発見の案、Sakka と相談する）がボタンで並び、押せば選んだことが記録されて、次の Sakka の回がそれを拾って台本に書く。
ボタンは押しまちがえることがあるので、押した直後に右上に出る知らせから、その押下で付いた記録を押す前の形に戻せるようにする。
どちらも見本 v3 のときのオーナーの 7 点の 3（判断のカードの選択肢のボタン）と 7 の「取り消す」で、browser-view の作り直しが長引いたときは次の回に分けてよいとオーナーが言ったもの（2026-12-03）。ページ、合言葉、裏で送る記録の口、右上の知らせは browser-view が作り、ここではその上に足す。

## 要件
- r1: 先行調査と詰まりの知らせの判断のカードに、選択肢のボタンが、選ぶとどうなるかの 1 行ずつつきで並ぶ。先行調査なら「不可のとき」の各項目と「Sakka と相談する」（期限切れなら「期限を延ばす」も。条件つき可の「可に上げる」は real-check-once が持つ）、詰まりの知らせなら発見の案と「Sakka と相談する」
- r2: 選択肢を押すと、選んだ選択肢の文と元の先行調査（または発見）の id を持つ発見（`from: human`）が 1 件置かれ、台本の中身は変わらない。「Sakka と相談する」も同じく発見を置く。押したカードはその場で消える
- r3: 同じ先行調査の同じ結果、または同じ発見に、オーナーが選んだ発見があれば、その判断はもう「あなたがやること」に出さない
- r4: 記録の口の応答に、知らせに出す文に加えて取り消しに使う印が入り、右上の知らせに「取り消す」が出る
- r5: 「取り消す」を押すと、その押下で付いた記録が押す前の形に戻る（チェックは前の結果に、承認は前の承認に、同じ押下で付いた土台の確認と先行調査の結果も前に）。ボタンが置いた発見は、まだ仕分けられていなければ消える。カードと件数も戻る
- r6: 取り消しの送信も、ほかの記録と同じく、ページに埋め込んだ合言葉が付いているときだけ受け付け、無い・違うときは HTTP の 403 で断って状態を変えない
- r7: 形式の仕様の 18.5 に、ボタンが置いたまだ仕分けられていない発見は取り消しで消してよい、という例外が書かれている

## ステップ

### Step 1: 判断を選択肢のボタンで決める
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-choices && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-choices && cd ~/Gekidan/.tmp/try-choices && jq '.id = "f-20261202-session-handoff-9" | .kind = "stuck"' daihon/state/findings/f-20261202-session-handoff-1.json > daihon/state/findings/f-20261202-session-handoff-9.json && git init -q && git add -A && git commit -qm base` のあと `daihon view --serve --port 18789` を起動したまま `curl -s --max-time 5 http://127.0.0.1:18789/ > page.html` を実行して読み、サーバのプロセスに `kill -INT` を送る（見本の写しに、見本の発見を写して詰まりの知らせにしたものを置いてから） → 「あなたがやること」の判断の、詰まりの知らせ `f-20261202-session-handoff-9` のカードに、発見の案（「要件 r2 の」で始まる文）の選択肢と「Sakka と相談する」の選択肢のボタンがあり、先行調査 `notify-permission`（条件つき可）のカードに、「不可のとき」の 2 つ（「通知の代わりに、端末のベルとウィンドウの題名の変更で知らせる」「done-notify を見送る」）と「Sakka と相談する」の選択肢のボタンがあり、どのボタンにも選ぶとどうなるかの 1 行が添えられている。サーバは 5 秒以内に終わる
  - covers: r1
- [auto] s1-c2: s1-c1 と同じ準備（`try-choices` を作り直し、サーバを起動してページを取る）のあと、中身（`spec.md`・`personas/`・`scenarios.md`・`scenarios/`・`spikes/`・`triage.md`）の shasum を控えて、詰まりの知らせ `f-20261202-session-handoff-9` の発見の案の選択肢を `page.html` に埋め込まれた合言葉つきで `curl` で送り、ページを取り直してから、サーバのプロセスに `kill -INT` を送る → `2` で始まる番号が返り、`daihon/state/findings/` に、`from` が `human` で、選んだ選択肢の文を持ち、`f-20261202-session-handoff-9` を指す発見が 1 件増え、控えた中身の shasum は変わらず、取り直したページの判断に `f-20261202-session-handoff-9` の詰まりの知らせが出ない
  - covers: r2, r3
- [auto] s1-c3: s1-c1 と同じ準備のあと、`daihon/state/spikes/notify-permission.json` の shasum を控えて、先行調査 `notify-permission` の「Sakka と相談する」を合言葉つきで `curl` で送り、ページを取り直して、`daihon validate` を実行してから、サーバのプロセスに `kill -INT` を送る → `2` で始まる番号が返り、`daihon/state/findings/` に、`from` が `human` で `notify-permission` を指す発見が 1 件増え、`notify-permission.json` の shasum は変わらず、取り直したページの判断に `notify-permission` が出ず、`daihon validate` のエラーが 0 件
  - covers: r2, r3

### Step 2: 押しまちがえた記録を取り消す
- [auto] s2-c1: s1-c1 と同じ準備のあと、`daihon/state/approvals.json` の shasum と、`done-notify.json` の `s2-c2` の `result`（見本では無い）を控えてから、`two-machine-dev` の「承認する」を合言葉つきで `curl -s` で送り、その応答の取り消しの印を、違う合言葉をつけて取り消しとして送り、次に正しい合言葉をつけて送る。続けて `done-notify` の `s2-c2` の「落ちた」を理由「押しまちがい」をつけて送り、その応答の印で取り消してから、サーバのプロセスに `kill -INT` を送る → 承認の応答は JSON で、知らせに出す文と取り消しの印が入っている。違う合言葉の取り消しは `403` で断られ、そのとき `two-machine-dev` は承認済みのまま。正しい取り消しのあとは `daihon status` で `two-machine-dev` が承認後に変更ありに戻り、`approvals.json` の shasum が控えたものと同じ。`s2-c2` は取り消したあと、`result` が控えたものと同じ（記録が無い）形に戻る
  - covers: r4, r5, r6
- [auto] s2-c2: s1-c1 と同じ準備のあと、`done-notify` の `s1-c1` の「落ちた」を理由「許可の確認が出なかった」をつけて合言葉つきで送り、`daihon/state/findings/` のファイルの一覧を控えてから、`s1-c1` の「作り直しを頼む」を送ってその応答の印で取り消し、次に詰まりの知らせ `f-20261202-session-handoff-9` の「Sakka と相談する」を送ってその応答の印で取り消し、ページを取り直してから、サーバのプロセスに `kill -INT` を送る → 「作り直しを頼む」と「Sakka と相談する」を送った直後はそれぞれ発見が 1 件増え、取り消したあとはどちらもファイルの一覧が控えたものと同じに戻り、取り直したページの判断に `f-20261202-session-handoff-9` の詰まりの知らせがまた出る
  - covers: r5
- [auto] s2-c3: `rm -rf ~/Gekidan/.tmp/try-choices-link && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-choices-link && cd ~/Gekidan/.tmp/try-choices-link && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json && perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md` のあと、`daihon/state/` の下のファイルの shasum を控えて `daihon view --serve --port 18789` を起動したまま、ページを取って埋め込まれた合言葉をつけて `done-notify` の `s1-c1` の「通った」と同じ送信を `curl` で送り、応答の取り消しの印で取り消しを送ってから、サーバのプロセスに `kill -INT` を送る（real-check-once の s6-c4 と同じ準備で、`s1-c1` を条件つき可の先行調査 `notify-permission` につないでから） → 「通った」と取り消しの送信にはどちらも `2` で始まる番号が返り、取り消したあとは `daihon/state/` の下のファイルの shasum が控えたものとすべて同じに戻る（チェックの結果も、土台の確認も、先行調査の可も、1 回の取り消しで戻る）。サーバは 5 秒以内に終わる
  - covers: r5
- [auto] s2-c4: `daihon spec` を実行する → 18.5 に、ページのボタンが置いた発見は、まだ仕分けられていなければ取り消しで消してよい、という例外が書かれている
  - covers: r7

### Step 3: 別の Mac のブラウザで押して確かめる
- [manual:visual] s3-c1: Gekidan の台本（`~/Gekidan`）で `daihon view --serve` を動かし、Air のブラウザで開いて、少し下までスクロールした状態で、判断のカードの選択肢を 1 つ押し（判断のカードが無ければ、ほかの記録のボタンを 1 つ押し）、右上の知らせの「取り消す」を押す → 押したときはページが切り替わらずにカードが消えて件数が減り、知らせに「取り消す」が出る。取り消すと、スクロールの位置はそのままで、カードが元の場所に戻って件数も戻る
  - covers: r1, r4, r5
  - title: 押した記録を右上の知らせから取り消すと、元に戻るか
  - steps: Air のブラウザで Gekidan の台本のページを開いて少し下までスクロールする, 判断の選択肢を 1 つ押す（判断が無ければほかの記録のボタン）, 右上の知らせの「取り消す」を押す
  - ok: 押すとページが切り替わらずにカードが消えて件数が減り、取り消すとスクロールはそのままでカードと件数が元に戻る

## メモ
- 2026-12-03（12 回目。オーナー）: browser-view の作り直しが長引くようなら「取り消す」と「判断の選択肢のボタン」は次の回に分ける、という言葉を受けて、browser-view から分けた（別のシナリオにしたのは Sakka の判断。理由は browser-view のメモ）。
  - browser-view から移したもの: 要件 r24 → r2・r3、r27 → r4・r5・r7、r23 の先行調査と詰まりの知らせの選択肢 → r1。チェック s3-c18 → s1-c2、s3-c14 → s2-c1、s3-c15 → s2-c2、s1-c18 の 18.5 の例外 → s2-c4、s3-c10 の選択肢のボタン → s1-c1。real-check-once の s6-c4 の取り消しの部分 → s2-c3。どれも記録が無かったので、移しても確かめ直す手間は増えない。
  - browser-view は「続けて…」で 1 つのサーバを使い続ける形だったが、このシナリオのチェックは、どれも自分で試験台を作り直してサーバを起動し、最後に止める形にした（script-lint の r8 と同じく、続けて何度走らせても同じ結果になるように）。r6 は browser-view の r13 の決まりを取り消しにも当てはめたもので、移す前は書いていなかった（Sakka が足した）。
  - after: browser-view は、ページと記録の口と右上の知らせの上に足すため。after: real-check-once は、s2-c3 が real-check-once のチェックの補助行 `spike` と、1 回の押下で先行調査も可に上げる作りを使うため。
  - multi-machine は、browser-view と同じく、Studio のページを Air のブラウザで使うため。先行調査は browser-view-access を共有する（条件つき可で、条件は browser-view の土台の確認 s4-c1 で確かめる）。P2 は browser-view と同じ（Sakka の案）。
  - Gekidan 自身の台本の人の確認 s3-c1 の見出し・すること・こうなれば OK は、形式が足されてから、browser-view の人の確認と一緒に書く。
- 2026-12-04（未明。とりまとめ役の依頼）: 上のとおり、s3-c1 に `title`・`steps`・`ok` を足した（人の記録は無いので、確かめ直しの手間は増えない）。仮決め（12/4 未明。オーナーの確認待ち）: 文は Sakka が書いた。
