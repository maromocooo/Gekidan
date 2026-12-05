---
id: view-example
---

## 概要
README の Quick start で見本の台本を 1 回見張ると、見張りは次の一手としてページを開くコマンドを出す。ところがそのコマンドは、見本の写しのフォルダの中で、道具をコマンドの探し先に置いたときにしか動かない。初めての人には、見本のページを見る 1 手の方法が無い（GitHub の Issue #45）。
Quick start の続きとして、1 つのコマンドで見本の写しのページを見られるようにする。既定は、ページを 1 枚のファイルに書き出して場所を出して終わる形にする（終わるコマンドなので、ポートも使わず、CI でも止まらない）。ボタンで記録できるページを出したい人は、付け足しの指定でサーバの形にもできる。見張りの最後の案内と README の Quick start で、このコマンドを知らせる。

## 要件
- r1: `scripts/view-example.sh` を何も付けずに打つと、見本の写し（`.quick-start/example/`）のページを、`scripts/build-tools.sh` がビルドした道具（`scripts/tools-dir.sh` が出すフォルダのもの。`PATH` には頼らない）で、`.quick-start/` の下の 1 枚の HTML のファイルに書き出し、その場所を 1 行で出して、終了コード 0 で終わる。ポートは使わない
- r2: `scripts/view-example.sh --serve` を打つと、見本の写しのページを、ボタンで記録できるページ（`daihon view --serve`）として 127.0.0.1 で出す。`--port <番号>` を付けるとその番号で出す。打ったときのプロセス番号を止めれば、ページも止まる
- r3: 見本の写しがまだ無いとき（`scripts/watch-example.sh` を打っていないとき）は、先に `scripts/watch-example.sh` を打つよう 1 行で言い、0 でない終了コードで終わる。HTML のファイルは作らない
- r4: `scripts/watch-example.sh` の最後の案内に、見本のページは `scripts/view-example.sh` で見られることが 1 行で出る
- r5: 英語と日本語の README の Quick start の節に、コマンドのコードブロックの外の文で、見本のページは `scripts/view-example.sh` で見られることが書いてある。Quick start のコマンドのコードブロックは今までどおり 1 つで、そこに `view-example` は足さない。英語の README のその文にはひらがなとカタカナを書かない

## ステップ

### Step 1: 1 つのコマンドで見本のページを見る
- [auto] s1-c1: リポジトリのルートで `ROOT=$(pwd); W=$(mktemp -d "$ROOT/.tmp/try-viewex.XXXXXX"); B=$(mktemp -d "$ROOT/.tmp/try-viewex-target.XXXXXX")` のあと、`$W` に `scripts/` と、`Daihon/examples/v2`・`Daihon/examples/sample-project` を同じ場所関係で写し（`mkdir -p "$W/Daihon/examples" && cp -R scripts "$W/" && cp -R Daihon/examples/v2 Daihon/examples/sample-project "$W/Daihon/examples/"`）、`$B/release/` に `daihon`・`kantoku`・`sakka` の実行ファイル（`PATH` にあるもの）へのリンクを置いて、`CARGO_TARGET_DIR="$B" "$W/scripts/watch-example.sh" > "$W/watch-out.txt" 2>&1` を実行し、続けて `CARGO_TARGET_DIR="$B" "$W/scripts/view-example.sh" > "$W/view-out.txt" 2>&1; echo "exit=$?"` と `find "$W/.quick-start" -name '*.html'` を実行する → `exit=0`。`find` はちょうど 1 つのファイルを出し、そのファイルに `session-start` と `session-handoff` がどちらもある。`view-out.txt` に、そのファイルの `.quick-start/` からの場所（`.quick-start/` で始まる部分）を含む行がある。`watch-out.txt` の最後の案内（`==> 見張りが止まったチェック:` の行から最後まで）に `scripts/view-example.sh` を含む行がある
  - covers: r1, r4
  - title: 見本を見張ったあと、1 つのコマンドで見本のページがファイルに書き出され、見張りの案内にもそのコマンドが出る
- [auto] s1-c2: リポジトリのルートで、s1-c1 と同じやり方で新しい `W` と `B` を作り、`scripts/` と見本を写してリンクを置いたうえで、`scripts/watch-example.sh` は打たずに `CARGO_TARGET_DIR="$B" "$W/scripts/view-example.sh" > "$W/view-out.txt" 2>&1; echo "exit=$?"` と `find "$W" -name '*.html'` を実行する → `exit=` のあとは 0 でない数。`view-out.txt` に `scripts/watch-example.sh` を含む行がある。`find` は何も出さない
  - covers: r3
  - title: 見本をまだ見張っていないときは、先に打つコマンドを言って終わる
- [auto] s1-c3: リポジトリのルートで、s1-c1 と同じ準備と `scripts/watch-example.sh` を新しい `W` と `B` で行い、`P=$(python3 -c 'import socket; s=socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')` で空いている番号を取ってから（8787 番はオーナーのページなので使わない。取れた番号が 8787 なら取り直す）、`CARGO_TARGET_DIR="$B" "$W/scripts/view-example.sh" --serve --port "$P" > "$W/serve-out.txt" 2>&1 &` で起動して `pid=$!` を控え、20 秒まで 1 秒おきに `curl -s "http://127.0.0.1:$P/"` を打ってページが返るのを待ち、返ったページを `$W/page.html` に残してから `kill "$pid"` を実行し、5 秒まで 1 秒おきに `curl -s -o /dev/null "http://127.0.0.1:$P/"` を打つ → 20 秒のうちにページが返り、`page.html` に `session-start` と `session-handoff` がどちらもある。`kill` のあと 5 秒のうちに、`curl` がつながらなくなる（終了コードが 0 でない）
  - covers: r2
  - title: サーバの形でも見本のページを出せ、起動したプロセスを止めればページも止まる

### Step 2: README で知らせる
- [auto] s2-c1: リポジトリのルートで、`README.md` と `README.ja.md` の `## Quick start` の節（次の `## ` 見出しの前まで）を読む → どちらも、コードブロックの外に `scripts/view-example.sh` がインラインコードとして出ている。節の中のコードブロックはどちらも 1 つだけで、その中に `view-example` は無い。`README.md` の `scripts/view-example.sh` のある行には、コードの外にひらがなとカタカナが無い
  - covers: r5
  - title: README の Quick start に、見本のページを見るコマンドが書いてある

## メモ
- 2026-12-05（夕方）: とりまとめ役の依頼で書いた。オーナーの言葉「次は、お勧めの順（#38、#44、#45）で進めてください。」と、もとになった 11 時ごろの言葉「見本のページを 1 コマンドで見られるようにする案（例: scripts/view-example.sh）は、Issue に積んでください。」。quick-start のメモの「見本のページを 1 コマンドで見る案は Issue #45 に積んだ（この台本には書かない）」は、そのときの扱い。今回オーナーが進めると決めたので、別の行として書いた（quick-start のチェックとメモは変えていない）。
- P1 はオーナーの名指しのため。`after` は通っている quick-start だけ。
- 既定を「ファイルに書き出す」にしたのは、とりまとめ役の代理回答のお勧めどおり（Sakka の仮決め）。終わるコマンドなので CI でも止まらず、ポートも使わない。オーナーに確かめる（聞きたかったこと）。既定をサーバにするなら、r1・r2 と s1-c1・s1-c3 を入れ替える。
- 書き出したファイルの名前と置き場（`.quick-start/` の下のどこか）は作る側に任せる。`.quick-start/` は git で無視しているフォルダ。ファイルの場所は、打った場所から開けるように出すのを勧める（絶対パスでも、clone の一番上からの場所でもよい。s1-c1 は `.quick-start/` で始まる部分だけを見る）。
- サーバの形（r2）は `daihon view --serve` にそのまま渡す（`--workdir` で写しを指す）。打ったときのプロセス番号を止めればページも止まるようにするのは、オーナーの決まり「自分が起動したプロセスの終わりは、起動したときのプロセス番号で確かめる」に合わせるため（`exec` で daihon に置き換える、など。作り方は作る側に任せる）。
- この Mac の 8787 番は、オーナーが自分のページを出すのに使っている（とりまとめ役が確かめた事実）。s1-c3 は空いている番号を OS に選ばせ、8787 番を使わない・止めない。`kill` するのは自分が起動したプロセス番号だけ。
- チェックは、clone の中の `.quick-start/` を触らないよう、`scripts/` と見本だけを一時フォルダ（リポジトリのルートの `.tmp/` の下に `mktemp -d`）に写して打つ。`scripts/watch-example.sh` と `scripts/view-example.sh` は、自分の置き場所から clone の一番上を決めるので、写した先で動く。道具は `CARGO_TARGET_DIR` に置いたリンクで渡し、ビルドしない（`scripts/tools-dir.sh` の決まりのまま。重いビルドは quick-start の s2-c1 が確かめる）。`~/Gekidan` を文に書かない（own-script-anywhere の向き）。
- README の Quick start の最初のコードブロックは、CI（`.github/workflows/quick-start.yml`）が上から順に打つ。終わらないコマンドを足すと CI が止まらなくなり、quick-start の s1-c1 は「コマンドのコードブロックは 1 つ」を見ているので、コードブロックを足しても落ちる。だから r5 で、コードブロックの外の文に書くと決めた（Sakka の判断）。
- 作る側へ: README の Quick start の文は、コードブロックのあとの箇条書き（写しと記録の場所の項目の近く）に 1 項目足すのを勧める。`s1-c1` のある段落（quick-start の s1-c4 が見る）と、`sample-cli`・`handoff` の段落（quick-start の s1-c1 が見る）は変えない。英語の README のコードブロックの外にひらがなとカタカナを書かない（readme-english の s1-c1）。`scripts/watch-example.sh` の最後の案内の 1 行は、「次に打つコマンド」の行の近くに足し、`session-handoff/s1-c1` の行のすぐ下には入れない（quick-start の s2-c3 が、その行か、すぐ下の行に「見本」か「わざと」を探すため。どちらの語を含めても害は無い）。quick-start の s2-c3・s2-c4 は最後の案内に行が増えても通る見込み（Sakka が確かめた）。
- 見張りが出す次の一手の `daihon view --serve` の行は変えない（watch-next-step のとおり。見本でも同じ行が出て、最後の案内が「見本では打たなくてかまいません」と言う）。今回の 1 行で、見本のページは別のコマンドで見られることを補う。
- 直す前は `scripts/view-example.sh` が無いので、s1-c1〜s1-c3 は落ちる（s1-c2 は、無いスクリプトを打つと終了コードは 0 でないが、出力に `scripts/watch-example.sh` を含む行が無いので落ちる）。s2-c1 は README に `scripts/view-example.sh` が無いので落ちる。
- リスクフラグの条件にはどれも当たらない（1 台の機械の中。127.0.0.1 だけで待ち受け、別の機械からは見ない。ブラウザで開くことは確かめない）。先行調査は作らない。

## 変更の要約
- 2026-12-05: 1 つのコマンドで見本のページを見ることと、案内と README の確かめを書いた
