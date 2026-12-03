---
id: real-check-once
---

## 概要
土台の印のある人の確認を、作り終えた製品でオーナーが確かめて通したのに、土台確認は別の記録なので、人の確認リストとページの「あなたがやること」に同じ操作が土台の確認としてもう一度出た（2026-12-02 の browser-view）。製品で人の確認そのものを通したら、土台確認も済んだことにして、同じ操作を 2 回頼まない。土台確認だけではチェックは通ったにならない決まりは残す。
また、条件つき可の先行調査は、条件が満たされたあとも条件つき可のまま「判断」に残っていた。可に上げる記録のしかたは前からあるが、ページに案内が無かった。承認と人の確認はページのボタンで記録できるのに、これだけコマンドになる。条件が満たされたら、オーナーが根拠を 1 行書いてページのボタンで可に上げられるようにし、ページを開かない日にも気づけるよう、人の確認のリストにも条件つき可の先行調査と可に上げる打ち方を出す。

## 要件
- r1: 自動のチェックが全部通ったシナリオの土台の人の確認は、人の確認リストにもページの「あなたがやること」にも 1 回だけ載り、記録の打ち方は土台確認の印の無い、ふつうの人の確認の形になる
- r2: 土台の人の確認を製品で通ったと記録すると（コマンドでもページのボタンでも）、チェックが通ったになるのと同時に、土台確認も製品で済んだと記録され、土台確認待ちにもリストにも残らない
- r3: 土台確認だけを記録したときは、今までどおりチェックは通ったにならない
- r4: 条件つき可の先行調査は、ページの「判断」に、条件の文と、条件が満たされたときに可に上げる手だてが出る。`--serve` で出したページでは根拠を 1 行書いて押す「可に上げる」のボタン、`--out` で書き出したページでは記録の打ち方（根拠を 1 行つける形）
- r5: 可に上げると、先行調査の結果が人の記録の可になって根拠が残り、前の条件つき可は履歴に残り、ページの「判断」から消える
- r6: 「可に上げる」のボタンは `daihon check spike <id> --go --reason <根拠>` と同じ記録（`by: human`）になり、ほかの記録のボタンと同じく合言葉があるときだけ受け付け、根拠が空なら断って状態を変えない。書くのは先行調査の状態だけで、台本の中身を書き換えない
- r7: `kantoku manual` に、条件つき可の先行調査が、条件の文と可に上げる打ち方つきで、人の確認とは別の欄に出る（人の確認の件数には数えない）。可に上げると出なくなる

## ステップ

### Step 1: 1 回だけ頼まれる
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-realonce && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce && cd ~/Gekidan/.tmp/try-realonce && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json && kantoku manual --root .` を実行する（見本の `done-notify` の `s1-c1` から、土台確認の記録を外してから） → `done-notify` の `s1-c1` が 1 回だけ載り（「土台確認」と「人の確認」の 2 つに分かれない）、土台の確認も兼ねることが分かる印が付き、記録のコマンドは `--foundation` の無い `daihon check done-notify s1-c1 --pass` の形
  - covers: r1
- [auto] s1-c2: 続けて `daihon view --out page.html && sed -e 's/<[^>]*>/ /g' page.html > page.txt` を実行し、`page.txt` を読む → 「あなたがやること」の人の確認に、`done-notify` の「通知を許可していない状態で」で始まる確認が 1 回だけ出て、同じ操作が土台の確認としてもう一度出ていない
  - covers: r1

### Step 2: コマンド 1 回の記録で両方済む
- [auto] s2-c1: 続けて `daihon check done-notify s1-c1 --pass --device 'macOS のノート PC'` のあと `jq '.checks["s1-c1"]' daihon/state/scenarios/done-notify.json` と `daihon status --json` を実行する → `s1-c1` に、`result`（`by: human` の `passed`）と `foundation`（`by: human` の `passed`、`evidence.target` が `product`）の両方が入り、`daihon status --json` の `done-notify` の `foundation_pending` は空
  - covers: r2
- [auto] s2-c2: 続けて `kantoku manual --root .` と `daihon view --out page2.html && sed -e 's/<[^>]*>/ /g' page2.html > page2.txt` を実行する → `kantoku manual` の人の確認に `done-notify` の `s1-c1` が出ず（人の確認として残るのは `s2-c2` だけ）、`page2.txt` の「あなたがやること」にも `s1-c1` の操作が出ない
  - covers: r2
- [auto] s2-c3: 続けて `daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/ && daihon check hotkey-resume s2-c2 --pass --foundation --target prototypes/global-hotkey/ --device '内蔵キーボード'` のあと `jq '.checks["s2-c2"]' daihon/state/scenarios/hotkey-resume.json` を実行する → `s2-c2` には `foundation`（`target: prototypes/global-hotkey/`）だけが入り、`result` は無い（チェックは通ったにならない）
  - covers: r3

### Step 3: ページのボタンでも同じ
- [auto] s3-c1: `rm -rf ~/Gekidan/.tmp/try-realonce-page && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce-page && cd ~/Gekidan/.tmp/try-realonce-page && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json` のあと `daihon view --serve --port 18797` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18797/ > page.html` でページを取り、埋め込まれた合言葉をつけて `done-notify` の `s1-c1` の「通った」と同じ送信を `curl` で送り、`jq '.checks["s1-c1"]' daihon/state/scenarios/done-notify.json` を実行してから、サーバのプロセスに `kill -INT` を送る → 送信には `2` で始まる番号が返り、`s1-c1` に `result`（`by: human` の `passed`）と `foundation`（`by: human` の `passed`、`evidence.target` が `product`）の両方が入っていて、サーバは 5 秒以内に終わる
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
- [auto] s5-c1: `rm -rf ~/Gekidan/.tmp/try-realonce-spike && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce-spike && cd ~/Gekidan/.tmp/try-realonce-spike && git init -q && git add -A && git commit -qm base` のあと `daihon view --serve --port 18798` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18798/ > page.html` でページを取り、`notify-permission` の「可に上げる」と同じ送信を、根拠「2 つの端末アプリで許可したあと通知が出た」をつけて合言葉なしで、違う合言葉で、また埋め込まれた合言葉つきで根拠を空にして `curl` で送る → `page.html` の「判断」の `notify-permission` に、根拠を書く欄と「可に上げる」のボタンがあり、合言葉の無い送信と違う送信は `403`、根拠が空の送信は `2` で始まらない番号で断られ、送る前後で `daihon/state/` の下のファイルの shasum が 1 つも変わらない
  - covers: r4, r6
- [auto] s5-c2: 続けて、中身（`spec.md`・`personas/`・`scenarios.md`・`scenarios/`・`spikes/`・`triage.md`）の shasum を控えてから、`notify-permission` の「可に上げる」を、根拠「2 つの端末アプリで許可したあと通知が出た」と埋め込まれた合言葉つきで `curl` で送り、`jq '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json` を実行し、ページを取り直してから、サーバのプロセスに `kill -INT` を送る → 送信には `2` で始まる番号が返り、`jq` の出力は `result` が `go`、`by` が `human`、`summary` が「2 つの端末アプリで許可したあと通知が出た」、`history` の最後が `conditional`。控えた中身の shasum は 1 つも変わらず、取り直したページの「判断」に `notify-permission` が出ず、サーバは 5 秒以内に終わる
  - covers: r5, r6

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
