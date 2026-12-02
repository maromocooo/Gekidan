# browser-view-access（先行調査の箱）

問い: Studio の 127.0.0.1 だけで待ち受けたページを、`ssh -L` の転送ごしに読め、LAN の IP からは読めないようにできるか。

## 中身

- `server.py` … 127.0.0.1 だけで待ち受け、決まった HTML（目印 `BVA-PROTOTYPE-OK`）を返す小さなサーバ。Python 3 の標準ライブラリだけを使う。
- `run.sh` … p1〜p4 を順に試し、`RESULT <p> met|unmet|untested` を出す。終わりにサーバと ssh を止め、18787・18788 番が空いたことを確かめる。

## 再現の手順

リポジトリのルートで:

```bash
bash prototypes/browser-view-access/run.sh
```

- p1: `lsof -nP -iTCP:18787 -sTCP:LISTEN` の待ち受けが `127.0.0.1:18787` の 1 行だけか。
- p2: `curl http://127.0.0.1:18787/` で HTML が返るか。
- p3: `ssh -N -L 18788:127.0.0.1:18787 localhost` を `-o BatchMode=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$HOME/Gekidan/.tmp/browser-view-access-known-hosts` 付きで張り、`curl http://127.0.0.1:18788/` が p2 と同じ HTML を返すか。鍵なしで ssh が通らなければ `untested`。
- p4: IP を持つすべての口（en0・en1 など、127.* を除く）の IP の 18787 番へ `curl` し、接続拒否（curl の終了コード 7）で何も返らないか。

`~/.ssh` と sshd の設定は書き換えない。鍵も作らない。ログは `$HOME/Gekidan/.tmp/browser-view-access/` に出る。

## 2026-12-02 の結果（Studio）

| 条件 | 結果 | 何が起きたか |
|---|---|---|
| p1 | met | `Python ... TCP 127.0.0.1:18787 (LISTEN)` の 1 行だけ。`*:18787` も LAN の IP も IPv6 の行も無い |
| p2 | met | 試作の HTML が返った |
| p3 | untested | sshd は応答したが、自分自身への公開鍵が登録されておらず `Permission denied (publickey,password,keyboard-interactive)`。BatchMode なのでパスワードは試さない |
| p4 | met | 有線・無線の両方の口の IP で curl の終了コード 7（接続拒否）、本文 0 バイト |

後始末: サーバと ssh を起動したときのプロセス番号で止め、18787・18788 番が空いたことを確かめた。

## 残り（browser-view の土台確認で人が確かめる）

Air から Studio へ `ssh -N -L 8787:127.0.0.1:8787 <Studio>` を張り、Air のブラウザで `http://127.0.0.1:8787/` を開く。
Studio の上で自分自身への転送も試したい場合は、`~/.ssh/authorized_keys` に自分の公開鍵を入れてから `run.sh` を流し直す（この先行調査ではそこを変えない）。

## メモ

- Python の `HTTPServer(("127.0.0.1", port))` は IPv4 のループバックだけに bind する。`daihon view --serve` を作るときも、既定の bind 先を `127.0.0.1` にし、`0.0.0.0` や `::` を既定にしないこと。
- `ssh -L 8787:127.0.0.1:8787` の転送先は Studio の側で解決される `127.0.0.1` なので、サーバが 127.0.0.1 だけで待ち受けていても転送ごしに届く（`localhost` と書くと `::1` に向かうことがあるので、`127.0.0.1` と明記するほうがよい）。
