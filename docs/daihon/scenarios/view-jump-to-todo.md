---
id: view-jump-to-todo
---

## 概要
browser-view のページでは、シナリオの詳細を開くと要件ごとに状態が出て、残りが自分の人の確認だけの要件には「あなた待ち」と出る。ただ、詳細の中ではその確認を記録できないので、オーナーは一番上の「あなたがやること」まで戻って、同じ確認のカードを自分で探している。
「あなた待ち」を押せば、一番上の「あなたがやること」の、その確認のカードに飛べるようにする（オーナーの 12/4 朝の小さな直しの 1）。ページ、カード、要件ごとの状態は browser-view と real-check-once が作り、ここではその上に飛ぶ先をつなぐだけにする。
一覧の行に出る「人の確認 n 件があなた待ち」も、その場では何もできないので、押せばそのシナリオの一番上のカードに飛べるようにする（オーナー、12/4 午前）。

## 要件
- r1: シナリオの詳細で、要件の状態が「あなた待ち」のときは押せるリンクになっていて、押すと一番上の「あなたがやること」の、その要件の残りの人の確認のカードに飛ぶ。残りの人の確認が 2 枚以上のカードにまたがるときは、「あなたがやること」で一番上にあるカードに飛ぶ。1 回の操作でまとめた 1 枚（土台の確認や先行調査の残りの条件をまとめたもの）なら、その 1 枚に飛ぶ
- r2: 飛ぶのは `--out` で書き出したページでも、`--serve` で出したページでも同じで、行き先の無い「あなた待ち」のリンクを出さない
- r3: 一覧の行の「人の確認 n 件があなた待ち」も押せるリンクになっていて、押すと一番上の「あなたがやること」の、そのシナリオのカードのうち一番上のものに飛ぶ。1 回の操作でまとめた 1 枚がそのシナリオの一番上なら、その 1 枚に飛ぶ
- r4: 一覧の行のリンクも、`--out` で書き出したページと `--serve` で出したページで同じで、「あなたがやること」にそのシナリオのカードが 1 枚も無いときは、リンクにせず文字のままにする

## ステップ

### Step 1: 「あなた待ち」から、そのカードに飛ぶ
- [auto] s1-c1: `rm -rf ~/Gekidan/.tmp/try-jump && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-jump && cd ~/Gekidan/.tmp/try-jump && git init -q && git add -A && git commit -qm base && daihon view --out view.html` を実行し、`view.html` を読む → 終了コード 0 で、`done-notify` の行の中の要件 r1「コマンドが終わったら、成否と一緒に通知が出る」の状態「あなた待ち」が、ページの中の id を指すリンク（`<a href="#…">`）になっていて、その id を持つ要素はページに 1 つだけで、「あなたがやること」の中の、`done-notify` の人の確認のカードのうち一番上のものに付いている。ページの中の「あなた待ち」のリンクはどれも、ページにある id を指している
  - covers: r1, r2
  - title: 書き出したページの「あなた待ち」が、あなたがやることのカードを指す
- [auto] s1-c2: 続けて `daihon view --serve --port 18791` を起動したまま `curl -s --max-time 5 http://127.0.0.1:18791/ > served.html` を実行して読み、サーバのプロセスに `kill -INT` を送る → `served.html` でも、`done-notify` の要件 r1 の「あなた待ち」が、「あなたがやること」の `done-notify` の人の確認のカードのうち一番上のものの id を指すリンクになっていて、行き先の無い「あなた待ち」のリンクが無い。サーバは 5 秒以内に終わる
  - covers: r1, r2
  - title: 出したページでも、「あなた待ち」からカードに飛べる
- [auto] s1-c3: `rm -rf ~/Gekidan/.tmp/try-jump-one && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-jump-one && cd ~/Gekidan/.tmp/try-jump-one && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json && perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md && daihon view --out view.html` を実行し、`view.html` を読む（view-choices-undo の s2-c3 と同じく、`s1-c1` を条件つき可の先行調査 `notify-permission` につないでから） → 「あなたがやること」で `done-notify` の `s1-c1` と先行調査 `notify-permission` が 1 枚のカードにまとまっていて、そのカードにも id があり、`done-notify` の要件 r1 の「あなた待ち」のリンクは「あなたがやること」の `done-notify` のカードのうち一番上のものの id を指し、行き先の無い「あなた待ち」のリンクが無い
  - covers: r1, r2
  - title: まとめた 1 枚のカードにも、「あなた待ち」から飛べる

### Step 2: 一覧の行の「あなた待ち」から、そのシナリオの一番上のカードに飛ぶ
- [auto] s2-c1: `rm -rf ~/Gekidan/.tmp/try-jump-row && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-jump-row && cd ~/Gekidan/.tmp/try-jump-row && git init -q && git add -A && git commit -qm base && daihon view --out view.html` を実行し、`view.html` を読む → 終了コード 0 で、一覧の `done-notify` の行の「人の確認 n 件があなた待ち」が、ページの中の id を指すリンク（`<a href="#…">`）になっていて、その id は「あなたがやること」の中の、`done-notify` のカードのうち一番上のものに付いている。一覧の行の「人の確認 n 件があなた待ち」のうち、「あなたがやること」にそのシナリオのカードが 1 枚も無いものはリンクになっておらず、ページの中の「あなた待ち」のリンクはどれも、ページにある id を指している
  - covers: r3, r4
  - title: 一覧の行の「あなた待ち」が、そのシナリオの一番上のカードを指す
- [auto] s2-c2: `rm -rf ~/Gekidan/.tmp/try-jump-row-one && cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-jump-row-one && cd ~/Gekidan/.tmp/try-jump-row-one && git init -q && git add -A && git commit -qm base && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json && perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md` のあと、`daihon view --serve --port 18793` を起動したまま `curl -s --max-time 5 http://127.0.0.1:18793/ > served.html` を実行して読み、サーバのプロセスに `kill -INT` を送る（s1-c3 と同じく、`s1-c1` を条件つき可の先行調査 `notify-permission` につないでから） → `served.html` で、`done-notify` の `s1-c1` と先行調査 `notify-permission` をまとめた 1 枚のカードにも id があり、一覧の `done-notify` の行の「人の確認 n 件があなた待ち」が「あなたがやること」の `done-notify` のカードのうち一番上のものの id を指すリンクになっていて、行き先の無い「あなた待ち」のリンクが無い。サーバは 5 秒以内に終わる
  - covers: r3, r4
  - title: 出したページでも、一覧の行からまとめた 1 枚を含むカードに飛べる

## メモ
- 2026-12-04（朝。オーナー）: 「シナリオの詳細の『あなた待ち』は、押すと一番上の『あなたがやること』のそのカードに飛ぶようにする。詳細の中では何もできないためです」（公開の線に入れなくてよい小さな直しの 1）。
- browser-view に足さず別のシナリオにしたのは、browser-view と view-choices-undo は全部のチェックが人の記録まで通っていて、チェックを足すと「通った」でなくなり、定義を変えると 12/4 朝のオーナーの記録が検証待ちに戻るため。直し 2（view-change-summary）とも分けたのは、直し 2 は形式・Sakka・見本にまたがって大きくなりうるので、こちらを先に通せるように（とりまとめ役の代理回答のとおり）。
- after: browser-view は要件ごとの状態とカードの上に足すため、after: real-check-once は 1 回の操作でまとめた 1 枚のカード（s1-c3）を使うため。どちらも通っている。
- 人の確認は置かなかった。ページの中のリンクで飛ぶのはブラウザの決まった動きで、行き先がページにあることは書き出したページを読めば確かめられるため（Sakka の判断）。オーナーが使って変だと思ったら、発見として渡してもらう。
- 仮決め（Sakka）: 飛び先はページの中の目印（`href="#…"` と `id`）にした。スクリプトなしで動き、サーバの無い `--out` のページでも飛べるため。飛んだ先のカードを目立たせるか（枠の色など）は作る側に任せた。
- 一覧の行の「人の確認待ち · 人の確認 n 件があなた待ち」も今は押せないが、オーナーの言葉は詳細の「あなた待ち」だけなので、この回では入れていない（聞きたかったことに挙げた）。
- 2026-12-04（午前。オーナー）: 「入れてください。飛び先は、そのシナリオのカードのうち一番上のものです。いま回っている修正ループは止めず、通ったあとに Sakka が足して、もう 1 回回してください」。最初の修正ループで s1-c1〜s1-c3 が通ったあとに、r3・r4 と Step 2（s2-c1・s2-c2）を足した。s1-c1〜s1-c3 の文は変えていない（通った記録を検証待ちに戻さないため）。
  - 一覧の行の文字は、今は `Daihon/crates/daihon-core/src/page.rs` が出している（とりまとめ役が確かめた事実）。一覧の行は開閉する見出し（`<summary>`）の中にあるので、押したときに行が開くか閉じるかは作る側に任せた（チェックでは見ていない）。
  - 飛び先は、詳細の要件ごとの「あなた待ち」（その要件の残りの人の確認のカードのうち一番上）と違い、そのシナリオのカードのうち一番上のもの（オーナーの言葉どおり）。done-notify の見本では残りの要件が r1 だけなので、両方が同じカードを指すこともある。
  - s2-c2 のポート 18793 は、ほかのチェックが使っていない番号にした。
- ページのボタンで記録してカードが消えたあとも、開いている詳細の「あなた待ち」は開き直すまで残る。押すと消えたカードを指すことになるが、この回では扱わない（Sakka の判断。ページを開き直せば消える）。
