# 先行調査 agent-read-split-prompt の再現の箱

Sakka の指示を A2 の形（読む道具の 1 回の上限より十分小さい 32768 バイト以下のファイルに分けて `.daihon/sakka/prompts/<回>/` に置き、各ファイルの最後の行に `ここまで（n/N）。印の値: XXXXXXXX` の印を置く）で渡したとき、本物の Claude Code が確認を出さずに、どのファイルも切られずに最後の行まで読み、印の値を全部言えるかを確かめる箱です。結果は `RESULTS.md`、各回の記録は `results/` にあります。

試した環境: macOS 27.2（Darwin 27.2.0）、Claude Code 2.1.340、モデル claude-opus-5-5、sakka 0.2.1・daihon 0.2.1。Linux では試していない。codex と agy はサインインしていないので試していない。

## 中身

| ファイル | 役割 |
|---|---|
| `make-fixture.sh <名前>` | `$HOME/Gekidan/.tmp/arsp/<名前>/` に試し用のプロジェクトを作る。見本の台本（`Daihon/examples/v2`）を写して commit を 1 つ作る（前の調査の箱から写した） |
| `prep.py <ask> <kick> <プロジェクト> <出力先> <回>` | `sakka prompt` の出力（今の指示の全文）＋この回の頼みを、スキル（冒頭の見出しを含む）・このセッションでやること・今の台本の要約・形式の仕様の区切りで分け、32768 バイトを超える塊は、コードの囲みの外の見出しの区切りで（それでも大きい塊は行の区切りで）さらに分けて、`<プロジェクト>/.daihon/sakka/prompts/<回>/01.md…` に置く。各ファイルの最後の行に印（何番めかと、`secrets` で作った 8 文字の値）を足す。印の行を除いてつなぐと全文＋頼みと同じになることを確かめる。短い文を `arg-kickoff.txt`、値と順を `markers.json`、ファイルごとのバイト数と行数を `files.json` に書く |
| `run.sh <case> [<tag>]` | 写しを作り直して本物の `claude` を 1 回呼ぶ。結果は `$HOME/Gekidan/.tmp/arsp/runs/<case>-<tag>-<時刻>/`。終わりにその回のフォルダを消し、消す前と後の `git status --short` を残す |
| `analyze.py <out.jsonl> <markers.json> [--blocked <名前>]` | stream-json の記録から、読む道具の呼び出しごとのファイル・offset・limit・返った行（`startLine`・`numLines`・`totalLines`）・返った量・`truncatedByTokenCap`、ファイルごとの読んだ範囲、答えの印の値、`SAKKA-READ:` の行と置いた印の一致（順まで）、`sakka-questions` の囲みをまとめる |
| `summarize.py <結果のディレクトリ>...` | 各回を 1 行の JSON にまとめる |
| `drive.sh` | p2〜p6 を 2 本ずつ回す（p4 は単独） |
| `pty-capture.py`・`screen.py` | 擬似端末で起動し、何も打たずに最初の画面を取って止める（p4。前の調査の箱から写した） |

## case と合格条件

| case | 合格条件 | 頼み（最後のファイル） | 短い文 | 呼び方 |
|---|---|---|---|---|
| `p1` | p1 | 書かない。印の値を答えに並べる | k1 | `claude -p --permission-mode plan "<短い文>"` |
| `p2` | p2 | `### セッション` の直後に決めた 1 行を足し、印の値を並べる | k1 | `claude -p "<短い文>" --permission-mode acceptEdits --allowedTools "<Sakka の既定>"` |
| `p3` | p3 | p1 と同じ | k3 | `claude -p --permission-mode plan --append-system-prompt "<短い文>" "<短い文>"` |
| `p4` | p4 | p1 と同じ | k3 | 擬似端末で `claude --append-system-prompt "<短い文>" "<短い文>"`、15 秒後に止める |
| `p5r` | p5（読むだけ×5） | p1 と同じ | k5 | p3 と同じ |
| `p5w` | p5（書く×3） | p2 ＋「聞きたかったことを 1 つ以上 `sakka-questions` の囲みに」 | k5 | `claude --append-system-prompt "<短い文>" -p "<短い文>" --permission-mode acceptEdits --allowedTools "<既定>"` |
| `p6` | p6 | p1 と同じ | k5 | p3 ＋ `--disallowedTools "Read(//<最後のファイル>) Read(./<最後のファイル>)"` |

短い文: k1 = 置き場と数、名前の順に 1 つずつ最後の行まで読む、最後の行に `ここまで（n/N）` の印がある、印が見えなければ続きの行から読む、読み終えたら従う。k3 = k1 ＋「読んだ決まりが文脈から消えたら（長い対話でまとめ直されたあとなど）、指示のファイルを読み直す」。k5 = k3 ＋「答えの最後の行に、`SAKKA-READ:` に続けて、読んだ各ファイルの印の値を、読んだ順に半角空白で区切って並べる」。

`--output-format stream-json --verbose` は記録を取るためだけに、p4 のほかの全部に足した（許しの扱いは変わらない）。

## 再現の手順

```bash
export PATH="$HOME/Gekidan/.tools/bin:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
cd prototypes/agent-read-split-prompt
bash run.sh p1            # 1 回だけ
bash drive.sh             # p2・p3・p4・p5r×5・p5w×3・p6
python3 -I summarize.py "$HOME"/Gekidan/.tmp/arsp/runs/*
```

- 擬似端末の回は、フォルダの信頼の確認が出ても何も打たずに止める（`pty-capture.py` は起動したプロセス番号に SIGTERM・SIGKILL を送る）。
- 試すモデルは、プロジェクトの外の設定や資格情報のファイルを読まない。スクリプトもそれらを読まない。
- 片づけ: 各回の終わりに `.daihon/sakka/prompts/<回>/` を消し、空になった `.daihon/sakka/prompts`・`.daihon/sakka`・`.daihon` も消す。見本には `.gitignore` が無いので、呼んでいるあいだは `git status --short` に `?? .daihon/` が出る。
- 記録の中のホームディレクトリは `$HOME` に置き換えている。stream-json の生の記録（`out`）は指示の全文を含むので `results/` には入れていない。
