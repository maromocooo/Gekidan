---
id: real-check-once
---

## 概要
土台の印のある人の確認を、作り終えた製品でオーナーが確かめて通したのに、土台確認は別の記録なので、人の確認リストとページの「あなたがやること」に同じ操作が土台の確認としてもう一度出た（2026-12-02 の browser-view）。製品で人の確認そのものを通したら、土台確認も済んだことにして、同じ操作を 2 回頼まない。土台確認だけではチェックは通ったにならない決まりは残す。
また、条件つき可の先行調査は、条件が満たされたあとも条件つき可のまま「判断」に残っていた。可に上げる記録のしかたは前からあるが、ページに案内が無かった。承認と人の確認はページのボタンで記録できるのに、これだけコマンドになる。条件が満たされたら、オーナーが根拠を 1 行書いてページのボタンで可に上げられるようにし、ページを開かない日にも気づけるよう、人の確認のリストにも条件つき可の先行調査と可に上げる打ち方を出す。
さらに、先行調査の残りの条件が人の確認そのもので確かめられるとき（2026-12-03 の browser-view では、Air でページを開く 1 回で、人の確認・土台の確認・先行調査の残りの条件がすべて済む）は、判断・土台の確認・人の確認を別々に出さず、1 枚のカードに「この 1 回で済むもの」を添えて出し、通ったら先行調査も可に上げる。どの人の確認がどの先行調査の条件を確かめるかは、条件を受け入れたときに Sakka が台本に書く。

## 要件
- r1: 自動のチェックが全部通ったシナリオの土台の人の確認は、人の確認リストにもページの「あなたがやること」にも 1 回だけ載り、記録の打ち方は土台確認の印の無い、ふつうの人の確認の形になる
- r2: 土台の人の確認を製品で通ったと記録すると（コマンドでもページのボタンでも）、チェックが通ったになるのと同時に、土台確認も製品で済んだと記録され、土台確認待ちにもリストにも残らない
- r3: 土台確認だけを記録したときは、今までどおりチェックは通ったにならない
- r4: 人の確認につながっていない条件つき可の先行調査は、ページの「判断」に、条件の文（「くわしく」の中）と、条件が満たされたときに可に上げる手だてが出る。`--serve` で出したページでは根拠を 1 行書いて押す「可に上げる」のボタン、`--out` で書き出したページでは記録の打ち方（根拠を 1 行つける形）
- r5: 可に上げると、先行調査の結果が人の記録の可になって根拠が残り、前の条件つき可は履歴に残り、ページの「判断」から消える
- r6: 「可に上げる」のボタンは `daihon check spike <id> --go --reason <根拠>` と同じ記録（`by: human`）になり、ほかの記録のボタンと同じく合言葉があるときだけ受け付け、根拠が空なら断って状態を変えない。書くのは先行調査の状態だけで、台本の中身を書き換えない
- r7: `kantoku manual` に、条件つき可の先行調査が、条件の文と可に上げる打ち方つきで、人の確認とは別の欄に出る（人の確認の件数には数えない）。可に上げると出なくなる
- r8: 人の確認のチェックに、そのチェックを人が通せば満たされる条件つき可の先行調査を、補助行 `spike` で書ける。定義のハッシュに入らず、書けるのは `manual` のチェックだけで、先行調査が存在しなければ形式エラーになる。形式の仕様に書かれ、Sakka のスキルの相談のモードの「条件を受け入れて続行」にも書かれている
- r9: `spike` の補助行のある人の確認を人が通ったと記録すると（コマンドでもページのボタンでも）、その先行調査が条件つき可なら、同じ記録で人の記録の可に上がり（根拠にどのシナリオのどのチェックを通したかが残る）、前の条件つき可は履歴に残る。落ちたと記録したときは先行調査を変えない
- r10: つながった人の確認がまだのあいだは、その先行調査をページの「判断」にも `kantoku manual` の条件つき可の欄にも出さず、人の確認のカード（とリストの項目）に「この 1 回で済むもの」として土台の確認と先行調査の問いを添える。つながった人の確認がもう人の記録で通っているのに先行調査が条件つき可のままなら、そのことと、通った記録を根拠にした可に上げる手だて（ページでは根拠を書き込んだ「可に上げる」、`--out` と `kantoku manual` では打ち方）を 1 つだけ出す

## ステップ

### Step 1: 1 回だけ頼まれる
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-realonce && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce && cd ~/Gekidan/.tmp/try-realonce && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json && kantoku manual --root .` を実行する（見本の `done-notify` の `s1-c1` から、土台確認の記録を外してから） → `done-notify` の `s1-c1` が 1 回だけ載り（「土台確認」と「人の確認」の 2 つに分かれない）、土台の確認も兼ねることが分かる印が付き、記録のコマンドは `--foundation` の無い `daihon check done-notify s1-c1 --pass` の形
  - covers: r1
- [auto] s1-c2: 続けて `daihon view --out page.html && sed -e 's/<[^>]*>/ /g' page.html > page.txt` を実行し、`page.txt` を読む → 「あなたがやること」の人の確認に、`done-notify` の `s1-c1` のカード（見出しは見本の台本の `s1-c1` の `title` の文）が 1 枚だけ出て、同じ操作が土台の確認としてもう一度出ていない
  - covers: r1

### Step 2: コマンド 1 回の記録で両方済む
- [auto] s2-c1: 続けて `daihon check done-notify s1-c1 --pass --device 'macOS のノート PC'` のあと `jq '.checks["s1-c1"]' daihon/state/scenarios/done-notify.json` と `daihon status --json` を実行する → `s1-c1` に、`result`（`by: human` の `passed`）と `foundation`（`by: human` の `passed`、`evidence.target` が `product`）の両方が入り、`daihon status --json` の `done-notify` の `foundation_pending` は空
  - covers: r2
- [auto] s2-c2: 続けて `kantoku manual --root .` と `daihon view --out page2.html && sed -e 's/<[^>]*>/ /g' page2.html > page2.txt` を実行する → `kantoku manual` の人の確認に `done-notify` の `s1-c1` が出ず（人の確認として残るのは `s2-c2` だけ）、`page2.txt` の「あなたがやること」にも `s1-c1` の操作が出ない
  - covers: r2
- [auto] s2-c3: 続けて `daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/ && daihon check hotkey-resume s2-c2 --pass --foundation --target prototypes/global-hotkey/ --device '内蔵キーボード'` のあと `jq '.checks["s2-c2"]' daihon/state/scenarios/hotkey-resume.json` を実行する → `s2-c2` には `foundation`（`target: prototypes/global-hotkey/`）だけが入り、`result` は無い（チェックは通ったにならない）
  - covers: r3

### Step 3: ページのボタンでも同じ
- [auto] s3-c1: `rm -rf ~/Gekidan/.tmp/try-realonce-page && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce-page && cd ~/Gekidan/.tmp/try-realonce-page && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json` のあと `daihon view --serve --port 18797` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18797/ > page.html` でページを取り、ページの `done-notify` の `s1-c1` のカードの「通った」が送るのと同じ記録（何を記録するかとシナリオとチェック）を、ページに埋め込まれた合言葉をつけて `curl -s -i` で送り、`jq '.checks["s1-c1"]' daihon/state/scenarios/done-notify.json` を実行してから、サーバのプロセスに `kill -INT` を送る → 送信には `2` で始まる番号が返り、`s1-c1` に `result`（`by: human` の `passed`）と `foundation`（`by: human` の `passed`、`evidence.target` が `product`）の両方が入っていて、サーバは 5 秒以内に終わる
  - covers: r2

### Step 4: 条件つき可の先行調査を可に上げる
- [auto] s4-c1: `cd ~/Gekidan/.tmp/try-realonce && daihon view --out page3.html && sed -e 's/<[^>]*>/ /g' page3.html > page3.txt` を実行し、`page3.txt` を読む → 「判断」に先行調査 `notify-permission` の条件つき可が、条件の文「端末アプリごとに 1 回ずつ通知の許可が要る」と、今までの `sakka consult --spike notify-permission` の打ち方に加えて、条件が満たされたときの `daihon check spike notify-permission --go --reason '<根拠>'` の打ち方つきで出る
  - covers: r4
- [auto] s4-c3: 続けて `kantoku manual --root .` を実行する → 人の確認とは別の欄に、条件つき可の先行調査 `notify-permission` が、条件の文「端末アプリごとに 1 回ずつ通知の許可が要る」と `daihon check spike notify-permission --go --reason '<根拠>'` の打ち方つきで出て、人の確認の件数には数えられていない
  - covers: r7
- [auto] s4-c2: 続けて `daihon check spike notify-permission --go --reason '2 つの端末アプリで許可したあと通知が出た'` のあと `jq '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json` と `daihon view --out page4.html && sed -e 's/<[^>]*>/ /g' page4.html > page4.txt` を実行する → `jq` の出力は `result` が `go`、`by` が `human`、`summary` が「2 つの端末アプリで許可したあと通知が出た」、`history` の最後が `conditional`。`page4.txt` の「判断」に `notify-permission` が出ない
  - covers: r5
- [auto] s4-c4: 続けて `kantoku manual --root .` を実行する → 条件つき可の先行調査の欄に `notify-permission` が出ない
  - covers: r7

### Step 5: ページのボタンで可に上げる
- [auto] s5-c1: `rm -rf ~/Gekidan/.tmp/try-realonce-spike && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce-spike && cd ~/Gekidan/.tmp/try-realonce-spike && git init -q && git add -A && git commit -qm base` のあと `daihon view --serve --port 18798` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18798/ > page.html` でページを取り、ページの「判断」の `notify-permission` のカードの「可に上げる」が送るのと同じ記録（先行調査を可に上げる・`notify-permission`・根拠）を、根拠「2 つの端末アプリで許可したあと通知が出た」をつけて合言葉なしで、違う合言葉で、またページに埋め込まれた合言葉つきで根拠を空にして `curl -s -i` で送る → `page.html` の「判断」の `notify-permission` のカードに、根拠を 1 行書く入力の欄と「可に上げる」のボタンがあり、合言葉の無い送信と違う送信は `403`、根拠が空の送信は `2` で始まらない番号で断られ、送る前後で `daihon/state/` の下のファイルの shasum が 1 つも変わらない
  - covers: r4, r6
- [auto] s5-c2: 続けて、中身（`spec.md`・`personas/`・`scenarios.md`・`scenarios/`・`spikes/`・`triage.md`）の shasum を控えてから、ページの「可に上げる」が送るのと同じ `notify-permission` を可に上げる記録を、根拠「2 つの端末アプリで許可したあと通知が出た」とページに埋め込まれた合言葉をつけて `curl -s -i` で送り、`jq '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json` を実行し、ページを取り直してから、サーバのプロセスに `kill -INT` を送る → 送信には `2` で始まる番号が返り、`jq` の出力は `result` が `go`、`by` が `human`、`summary` が「2 つの端末アプリで許可したあと通知が出た」、`history` の最後が `conditional`。控えた中身の shasum は 1 つも変わらず、取り直したページの「判断」に `notify-permission` が出ず、サーバは 5 秒以内に終わる
  - covers: r5, r6

### Step 6: 人の確認 1 回で、先行調査の残りの条件も済む
- [auto] s6-c1: `rm -rf ~/Gekidan/.tmp/try-realonce-link && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce-link && cd ~/Gekidan/.tmp/try-realonce-link && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json && perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md && daihon validate && kantoku manual --root . > manual.txt && daihon view --out page.html && sed -e 's/<[^>]*>/ /g' page.html > page.txt` を実行する（`done-notify` の土台の人の確認 `s1-c1` を、条件つき可の先行調査 `notify-permission` につないでから） → `daihon validate` はエラー 0 件・警告 2 件。`manual.txt` と `page.txt` の人の確認に `done-notify` の `s1-c1` が 1 回だけ載り、「この 1 回で済むもの」として土台の確認と、先行調査の問い「macOS で、端末から起動した CLI がデスクトップ通知を出し、初回の許可のあとも確実に表示されるか？」の残りの条件が添えられ、`manual.txt` の条件つき可の先行調査の欄にも `page.txt` の「判断」にも `notify-permission` が出ない
  - covers: r8, r10
- [auto] s6-c2: 続けて `shasum daihon/state/spikes/notify-permission.json` を控えてから `daihon check done-notify s1-c1 --fail --reason '許可の確認が出なかった'` を実行し、もう一度 `shasum` を取る → 先行調査の状態ファイルの shasum が変わらない（落ちたときは先行調査を変えない）
  - covers: r9
- [auto] s6-c3: 続けて `daihon check done-notify s1-c1 --pass --device 'macOS のノート PC'` のあと `jq '.checks["s1-c1"] | {result: .result.state, by: .result.by, foundation: .foundation.state, target: .foundation.evidence.target}' daihon/state/scenarios/done-notify.json` と `jq '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json` と `kantoku manual --root .` を実行する → `s1-c1` は `passed`・`human`・土台の確認 `passed`・`product`。先行調査は `result` が `go`、`by` が `human`、`summary` に `done-notify` と `s1-c1` があり、`history` の最後が `conditional`。`kantoku manual` には `s1-c1` も `notify-permission` も出ない
  - covers: r9
- [auto] s6-c4: `rm -rf ~/Gekidan/.tmp/try-realonce-linkpage && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce-linkpage && cd ~/Gekidan/.tmp/try-realonce-linkpage && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json && perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md` のあと、`daihon view --serve --port 18799` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18799/ > page.html` でページを取り、ページの `done-notify` の `s1-c1` のカードの「通った」が送るのと同じ記録（何を記録するかとシナリオとチェック）を、ページに埋め込まれた合言葉をつけて `curl -s -i` で送り、2 つの `jq`（s6-c3 と同じ）を実行してから、サーバのプロセスに `kill -INT` を送る → 「通った」の送信には `2` で始まる番号が返り、`jq` の出力は s6-c3 と同じ（チェック・土台の確認・先行調査の可が 1 回の送信で入る）。サーバは 5 秒以内に終わる
  - covers: r9
- [auto] s6-c5: `rm -rf ~/Gekidan/.tmp/try-realonce-done && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce-done && cd ~/Gekidan/.tmp/try-realonce-done && git init -q && git add -A && git commit -qm base && daihon check done-notify s1-c1 --pass && perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md && kantoku manual --root . > manual.txt && daihon view --out page.html && sed -e 's/<[^>]*>/ /g' page.html > page.txt` を実行する（`s1-c1` を通してから、あとで先行調査につないだとき） → `jq -r .result daihon/state/spikes/notify-permission.json` は `conditional` のまま。`page.txt` の「あなたがやること」と `manual.txt` に、`notify-permission` の残りの条件は `done-notify` の `s1-c1` でもう確かめたことと、根拠に `done-notify` と `s1-c1` を入れた `daihon check spike notify-permission --go --reason '…'` の打ち方が 1 回だけ出て、`page.txt` の「判断」に `sakka consult --spike notify-permission` が出ない
  - covers: r10
- [auto] s6-c6: 続けて `perl -0pi -e 's/(s1-c2: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/; s/(s2-c2: 実機で .*\n  - covers: r1\n)/$1  - spike: no-such-spike\n/' daihon/scenarios/done-notify.md && daihon validate; daihon spec` を実行し、`~/Gekidan/Sakka/skills/sakka/reference/consult.md` を読む → `daihon validate` は終了コード 1 で、`done-notify` の `s1-c2`（自動のチェックには書けない）と `s2-c2`（無い先行調査）を指すエラーが 1 件ずつ出る。`daihon spec` の 15.6 に `spike` の補助行の書き方と、定義のハッシュに入らないことが書かれ、`consult.md` の「条件を受け入れて続行」に、条件を確かめる人の確認へ `spike` の補助行を書くことが書かれている
  - covers: r8

## メモ
- 製品で人の確認を通したときに付ける土台確認の記録は、`evidence.target` を `product` にする（形式の仕様 18.1 の `target` がもともと許している値なので、形式は変えない）。
- 2026-12-03（オーナーの回答。とりまとめ役のお勧めどおり）: 可に上げるのは、`--serve` のページではボタンにする（承認と人の確認がボタンなのに、これだけコマンドになるから）。根拠を 1 行書いて押し、記録は人（`by: human`）。12/2 の「ボタンは付けず打ち方だけ」という Sakka の仮決めを覆した。`--out` のページは見るだけの決まりなので、打ち方を出す（s4-c1 は変えていない）。
- 同じく、`kantoku manual` にも条件つき可の先行調査と可に上げる打ち方を出す（ページを開かない日にも気づけるように）。人の確認の件数（manual-batch の「人の確認リスト（2 件、…）」）には数えないので、manual-batch と foundation-check のチェックは変えない。s2-c2 は、先行調査の欄が増えても読み違えないよう「人の確認として残るのは」と書き直した。
- ボタンを足す所は browser-view ではなくこのシナリオに置いた。browser-view（直す先は Daihon）を先に作って通し、そのあとこのシナリオを別の修正ループに渡せるようにするため。browser-view の s3-c10 は、ボタンが足されても落ちない書き方に直してある。
- 可に上げる送信は、ページの記録の口に 5 つ目の種類として足す（今は承認・通った・落ちた・作り直しの 4 つ）。名前は作る側に任せる。
- 可に上げるのは人（オーナー）で、根拠を 1 行残す（とりまとめ役の代理回答）。チェックが通ったら自動で可に上げることはしない。
- 根拠が空の「可に上げる」は断るだけにする（r6、s5-c1。12/3 にオーナーが仮決めのままとした）。チェックは変えていない。
- 2026-12-03（3 回目）: portable-scripts に合わせて、s1-c2・s2-c2・s4-c1・s4-c2 のページを文字にする道具を macOS にしかない `textutil` から `sed -e 's/<[^>]*>/ /g'` に変えた。どれもまだ記録が無いので、確かめ直しの手間は増えない。
- 先行調査の段階で試作を使って土台確認だけを先に済ませる流れ（foundation-check）は今までどおり。
- 2026-12-03（見本 v3。オーナー）: 「1 回の操作で済むものは 1 枚にまとめ、「この 1 回で済むもの」を添え、通ったら先行調査も可に上げる」。r8〜r10 と Step 6 を足した。12/3 の「チェックが通ったら自動で可に上げることはしない」（とりまとめ役の代理回答）を、オーナーの言葉で覆した。可に上げるのは人が「通った」を押した記録なので `by: human` のまま。
  - browser-view と同じカードを触るので、持ち分を分けた。このシナリオは「どの記録が 1 回で済むか」と「まとめた 1 枚」（土台の確認・先行調査の残りの条件）を持ち、カードの形（見出し・すること・こうなれば OK・くわしく）、判断の選択肢、押したときの動き（裏で送る・知らせ・取り消し）は browser-view が持つ。s6-c4 の取り消しは browser-view の r27 の口を使うので、2 本は一緒に作る（または real-check-once の直後に browser-view）。
  - 仮決め（Sakka）: どの人の確認がどの先行調査の条件を確かめるかは、チェックの補助行 `spike: <先行調査 id>` で書く（`covers` と同じく定義のハッシュに入らない）。条件の文に書いてあるだけでは機械が読めないため。条件を受け入れたときに Sakka が書く（相談のモードの決まり）。
  - 見本の台本には `spike` の補助行が無いので、見本のまま確かめる s1-c1〜s5-c2 と browser-view の s1-c6・s3-c10 では、`notify-permission` は今までどおり「判断」に出る。Step 6 のチェックは、写した先で補助行を足して確かめる（見本の原本は変えない）。
  - Gekidan 自身の台本では、形式が足されてから、次の Sakka の回で browser-view の s4-c1 に `spike: browser-view-access` を足す。s4-c1 は 12/2 に人が通しているので、そのときは r10 の後半（もう確かめたことと、可に上げる手だて）が出る。
- 2026-12-03（12 回目）: browser-view の「取り消す」と判断の選択肢のボタンを view-choices-undo に分けた（オーナー）ので、s6-c4 から取り消しの部分を外し、view-choices-undo の s2-c3 に移した（記録は無かった。Sakka の判断）。このシナリオは browser-view の作り直しと一緒に作っても、取り消しを待たずに通る。「可に上げる」のボタン（r4〜r6）は、このシナリオの持ち分なので移していない。
- 2026-12-04（未明。とりまとめ役の依頼）: browser-view の作り直し（見本 v3）で、ページから `<form>` が無くなり（記録のボタンをページの中のスクリプトが裏で送る）、人の確認のカードの見出しがチェックの `title` になって、チェックの文は閉じた「くわしく」の中に移った。台本全体の見張り直しで、前の作り（フォーム、カードの見出しがチェックの文）を読む再実行用スクリプトの s1-c2・s3-c1・s5-c1・s5-c2・s6-c4 が落ちたので、文を新しい作りで確かめられる形に直した。確かめる要件と期待は変えていない。
  - 送信は「ページの〜のボタンが送るのと同じ記録を、ページに埋め込まれた合言葉をつけて送る」と書き、フォームかボタンの `data-*` かには頼らない書き方にした。s1-c2 は、カードを見出し（見本の `title`）で探し、チェックの文は「くわしく」の中にあると書いた。定義が変わるので再実行用スクリプトは作り直される（どれも人の記録は無い）。
  - 仮決め（12/4 未明。オーナーの確認待ち）: 作業中の `page.rs` には「判断」の条件つき可のカードに根拠の欄と「可に上げる」のボタンがあった（Sakka が読んで確かめた）。s5-c1・s5-c2 が落ちたのは読み方が合わなかったためと見て、期待はそのまま残した。作りで消えていたら次の見張りで落ち、修正ループが製品を直す。
- 2026-12-04（とりまとめ役の依頼）: s1-c2 の「チェックの文はカードの『くわしく』の中」を外した。ページは、人の確認に `steps`・`ok` が無ければチェックの文をカードの本文（すること・期待）に出す作りで、見本の人の確認には `title` しか無いため、本文に出るのが作りどおりだった（12/4 01:06 の見張りで落ちた）。チェックの文がカードのどこに出るかは r1 に関係がないので、確かめるのは見出しのカードが 1 枚だけで、土台の確認としてもう一度出ていないことだけにした。
