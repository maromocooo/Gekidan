---
id: real-check-once
---

## 概要
土台の印のある人の確認を、作り終えた製品でオーナーが確かめて通したのに、土台確認は別の記録なので、人の確認リストとページの「あなたがやること」に同じ操作が土台の確認としてもう一度出た（2026-12-02 の browser-view）。製品で人の確認そのものを通したら、土台確認も済んだことにして、同じ操作を 2 回頼まない。土台確認だけではチェックは通ったにならない決まりは残す。
また、条件つき可の先行調査は、条件が満たされたあとも条件つき可のまま「判断」に残っていた。可に上げる記録のしかたは前からあるが、ページに案内が無かった。条件が満たされたら、オーナーが根拠を 1 行残して可に上げられるよう、「判断」に条件と記録のしかたを出す。

## 要件
- r1: 自動のチェックが全部通ったシナリオの土台の人の確認は、人の確認リストにもページの「あなたがやること」にも 1 回だけ載り、記録の打ち方は土台確認の印の無い、ふつうの人の確認の形になる
- r2: 土台の人の確認を製品で通ったと記録すると（コマンドでもページのボタンでも）、チェックが通ったになるのと同時に、土台確認も製品で済んだと記録され、土台確認待ちにもリストにも残らない
- r3: 土台確認だけを記録したときは、今までどおりチェックは通ったにならない
- r4: 条件つき可の先行調査は、ページの「判断」に、条件の文と、条件が満たされたときに可に上げる記録の打ち方（根拠を 1 行つける形）が出る
- r5: 可に上げると、先行調査の結果が人の記録の可になって根拠が残り、前の条件つき可は履歴に残り、ページの「判断」から消える

## ステップ

### Step 1: 1 回だけ頼まれる
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-realonce && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce && cd ~/Gekidan/.tmp/try-realonce && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json && kantoku manual --root .` を実行する（見本の `done-notify` の `s1-c1` から、土台確認の記録を外してから） → `done-notify` の `s1-c1` が 1 回だけ載り（「土台確認」と「人の確認」の 2 つに分かれない）、土台の確認も兼ねることが分かる印が付き、記録のコマンドは `--foundation` の無い `daihon check done-notify s1-c1 --pass` の形
  - covers: r1
- [auto] s1-c2: 続けて `daihon view --out page.html && textutil -convert txt -stdout page.html > page.txt` を実行し、`page.txt` を読む → 「あなたがやること」の人の確認に、`done-notify` の「通知を許可していない状態で」で始まる確認が 1 回だけ出て、同じ操作が土台の確認としてもう一度出ていない
  - covers: r1

### Step 2: コマンド 1 回の記録で両方済む
- [auto] s2-c1: 続けて `daihon check done-notify s1-c1 --pass --device 'macOS のノート PC'` のあと `jq '.checks["s1-c1"]' daihon/state/scenarios/done-notify.json` と `daihon status --json` を実行する → `s1-c1` に、`result`（`by: human` の `passed`）と `foundation`（`by: human` の `passed`、`evidence.target` が `product`）の両方が入り、`daihon status --json` の `done-notify` の `foundation_pending` は空
  - covers: r2
- [auto] s2-c2: 続けて `kantoku manual --root .` と `daihon view --out page2.html && textutil -convert txt -stdout page2.html > page2.txt` を実行する → `kantoku manual` に `done-notify` の `s1-c1` が出ず（残るのは `s2-c2` だけ）、`page2.txt` の「あなたがやること」にも `s1-c1` の操作が出ない
  - covers: r2
- [auto] s2-c3: 続けて `daihon check spike global-hotkey --go --reason '試作で ctrl+alt+r を受け取れた' --box prototypes/global-hotkey/ && daihon check hotkey-resume s2-c2 --pass --foundation --target prototypes/global-hotkey/ --device '内蔵キーボード'` のあと `jq '.checks["s2-c2"]' daihon/state/scenarios/hotkey-resume.json` を実行する → `s2-c2` には `foundation`（`target: prototypes/global-hotkey/`）だけが入り、`result` は無い（チェックは通ったにならない）
  - covers: r3

### Step 3: ページのボタンでも同じ
- [auto] s3-c1: `rm -rf ~/Gekidan/.tmp/try-realonce-page && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-realonce-page && cd ~/Gekidan/.tmp/try-realonce-page && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json` のあと `daihon view --serve --port 18797` を起動したまま、`curl -s --max-time 5 http://127.0.0.1:18797/ > page.html` でページを取り、埋め込まれた合言葉をつけて `done-notify` の `s1-c1` の「通った」と同じ送信を `curl` で送り、`jq '.checks["s1-c1"]' daihon/state/scenarios/done-notify.json` を実行してから、サーバのプロセスに `kill -INT` を送る → 送信には `2` で始まる番号が返り、`s1-c1` に `result`（`by: human` の `passed`）と `foundation`（`by: human` の `passed`、`evidence.target` が `product`）の両方が入っていて、サーバは 5 秒以内に終わる
  - covers: r2

### Step 4: 条件つき可の先行調査を可に上げる
- [auto] s4-c1: `cd ~/Gekidan/.tmp/try-realonce && daihon view --out page3.html && textutil -convert txt -stdout page3.html > page3.txt` を実行し、`page3.txt` を読む → 「判断」に先行調査 `notify-permission` の条件つき可が、条件の文「端末アプリごとに 1 回ずつ通知の許可が要る」と、今までの `sakka consult --spike notify-permission` の打ち方に加えて、条件が満たされたときの `daihon check spike notify-permission --go --reason '<根拠>'` の打ち方つきで出る
  - covers: r4
- [auto] s4-c2: 続けて `daihon check spike notify-permission --go --reason '2 つの端末アプリで許可したあと通知が出た'` のあと `jq '{result, by, summary: .evidence.summary, history: [.history[]?.result]}' daihon/state/spikes/notify-permission.json` と `daihon view --out page4.html && textutil -convert txt -stdout page4.html > page4.txt` を実行する → `jq` の出力は `result` が `go`、`by` が `human`、`summary` が「2 つの端末アプリで許可したあと通知が出た」、`history` の最後が `conditional`。`page4.txt` の「判断」に `notify-permission` が出ない
  - covers: r5

## メモ
- 製品で人の確認を通したときに付ける土台確認の記録は、`evidence.target` を `product` にする（形式の仕様 18.1 の `target` がもともと許している値なので、形式は変えない）。
- 可に上げるボタンはページに付けず、記録の打ち方を出すだけにした（Sakka の仮決め）。browser-view の r11（先行調査と詰まりの判断にはボタンを付けない）とチェック s3-c10 を変えずに済み、あとでボタンを足すのは簡単なため。
- 可に上げるのは人（オーナー）で、根拠を 1 行残す（とりまとめ役の代理回答）。チェックが通ったら自動で可に上げることはしない。
- 先行調査の段階で試作を使って土台確認だけを先に済ませる流れ（foundation-check）は今までどおり。
