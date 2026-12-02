---
id: browser-view-access
deadline: 2026-12-09
risk:
  - multi-machine
---

## 問い
Studio の 127.0.0.1 だけで待ち受けたページを、ssh -L の転送ごしに読め、LAN の IP からは読めないようにできるか？

## 背景
browser-view では、台本とコードのある Mac Studio（以下 Studio）で台本の画面を出し、手元の MacBook Air（以下 Air）のブラウザで見る。LAN には出したくないので、待ち受けは 127.0.0.1 だけにし、Air からは `ssh -N -L 8787:127.0.0.1:8787 <Studio>` の転送ごしに見る。
オーナーは普段から Air から Studio に ssh しているが、先行調査は Studio の上だけで回る。そのため、ここでは Studio から自分自身への ssh で転送を確かめ、Air のブラウザで実際に開く確認は、browser-view の土台の項目として人が 1 回だけ実機で確かめる。

## 合格条件
- p1: Studio で、127.0.0.1 の 18787 番だけで待ち受ける試作のサーバを起動し、`lsof -nP -iTCP:18787 -sTCP:LISTEN` を実行する → 待ち受けは `127.0.0.1:18787` の 1 行だけで、`*:18787` や LAN の IP の行が無い
- p2: 続けて `curl -s --max-time 5 http://127.0.0.1:18787/` を実行する → 試作のサーバの HTML が返る
- p3: 続けて Studio から自分自身へ `ssh -N -L 18788:127.0.0.1:18787 localhost` を張り、`curl -s --max-time 5 http://127.0.0.1:18788/` を実行する → p2 と同じ HTML が返る
- p4: 続けて `curl -s --max-time 5 http://$(ipconfig getifaddr en0):18787/` を実行する → 接続が拒否されて、HTML が返らない（有線のときは en0 を使っている口に読み替える）

## 試し方
- 試作のサーバは、`daihon view --serve` がまだ無ければ、箱 `prototypes/browser-view-access/` に置いた小さなサーバでよい（127.0.0.1 だけで待ち受け、決まった HTML を返すもの）。
- `~/Gekidan` の外のファイル（`~/.ssh` など）を書き換えない。sshd の設定を変えない。鍵を作らない。
- p3 の ssh は、今ある鍵と設定だけで、確認を求めずに通るかを試す。`-o BatchMode=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$HOME/Gekidan/.tmp/browser-view-access-known-hosts` を付け、`~/.ssh/known_hosts` に書き込まないようにする。
- 鍵なしで自分自身への ssh が通らないときは、p3 を `untested` にし、結果を条件つき可にして「Air から Studio への転送は、browser-view の土台確認で人が確かめる」と条件に書く。
- 試したあと、サーバと ssh を止め、使ったポートが残っていないことを確かめる。一時ファイルは `~/Gekidan/.tmp/` の下に作る。

## 不可のとき
- 転送をやめ、Studio で書き出した 1 枚の HTML を Air に `scp` で写してブラウザで開く（別方式。最新にするには写し直す）
- Studio の上のブラウザだけで見る（範囲を縮める。別の Mac から見ることはあきらめる）
- browser-view を見送る
