# 先行調査 agent-read-prompt-file の再現の箱

Sakka の指示を、形 A（全文をファイルに置き、引数は読んで従うように言う短い文）と形 B（スキルとこのセッションでやることは `--append-system-prompt`、今の台本の要約と形式の仕様はファイル）で渡したとき、本物の Claude Code が確認を出さずにファイルを最後まで読んで従うか、従う強さが今の形と変わらないかを確かめる箱です。結果は `RESULTS.md`、各回の記録は `results/` にあります。

試した環境: macOS 27.2、Claude Code 2.1.340、モデル claude-opus-5-5、sakka 0.2.1・daihon 0.2.1。Linux では試していない。codex と agy はサインインしていないので試していない（ヘルプだけを見た）。

## 中身

| ファイル | 役割 |
|---|---|
| `make-fixture.sh <名前> [--empty]` | `$HOME/Gekidan/.tmp/arpf/<名前>/` に試し用のプロジェクトを作る。見本の台本（`Daihon/examples/v2`）を写して commit を 1 つ作る。`--empty` は `daihon init --v2` だけの空の台本 |
| `prep.py <case> <プロジェクト> <出力先>` | `sakka prompt` の出力（今の指示の全文）から、指示のファイル（`<プロジェクト>/.daihon/sakka/prompts/arpf-<case>.md`）と引数（`arg-system.txt`・`arg-kickoff.txt`・`arg-p.txt`）を組み、大きさを `sizes.json` に書く。形 B の分け方は「`# 3. 今の台本` の前で切る」（前の分 = 見出し・1・2、後ろの分 = 3・4） |
| `run.sh <case>` | 写しを作り直して本物の `claude` を 1 回呼ぶ。結果は `$HOME/Gekidan/.tmp/arpf/runs/<case>-<時刻>/`。終わりに指示のファイルを消し、消す前と後の `git status --short` を残す |
| `analyze.py <out.jsonl> [<指示のファイル>]` | stream-json の記録から、読む道具の呼び出し（offset・limit・返った行の範囲）、Bash の呼び出し、許しの断り、答えの最初の行をまとめる |
| `compare.py <結果のディレクトリ>...` | p6・p10 の比べ。形式チェックのエラーと警告、スキルの決まりの外れ方、締めの形を並べる |
| `pty-capture.py`・`screen.py` | 擬似端末で起動し、何も打たずに最初の画面を取って止める（p3・p9） |
| `results/` | 各回の記録（ホームディレクトリは `$HOME` に置き換えた）。`compare.json`（p6・p10 の比べ）、`form-diffs.txt`（元・A・B・今の `-p` 既定の台本の差分）、`<case>/session-rename.md`（足された詳細） |

## case と合格条件

| case | 合格条件 | 呼び方（引数の並び。`<…>` はファイルから読んだ中身） |
|---|---|---|
| `p1` | p1 | `claude -p --permission-mode plan "<短い文 A>"` |
| `p5` | p5 | p1 に `--output-format stream-json --verbose` |
| `p2` | p2 | `claude -p "<短い文 A>" --permission-mode acceptEdits --allowedTools "<Sakka の既定>"`（＋stream-json） |
| `p3` | p3 | 擬似端末で `claude "<短い文 A>"`、15 秒後に止める |
| `p7` | p7 | `claude -p --permission-mode plan --append-system-prompt "<前の分>" "<短い文 B>"`（＋stream-json） |
| `p8` | p8 | `claude --append-system-prompt "<前の分>" -p "<短い文 B>" --permission-mode acceptEdits --allowedTools "<既定>"`（＋stream-json） |
| `p9` | p9 | 擬似端末で `claude --append-system-prompt "<前の分>" "<短い文 B>"` |
| `w-orig` | p6・p10 の元 | `claude --append-system-prompt "<全文>" -p "<頼み>" --permission-mode acceptEdits --allowedTools "<既定>"` |
| `w-a` | p6 の A | `claude -p "<短い文 A>" …`（全文＋頼みはファイル） |
| `w-b` | p10 の B | `claude --append-system-prompt "<前の分＋頼み>" -p "<短い文 B>" …`（後ろの分はファイル） |
| `w-p` | 見るだけ | 今の 1 回きりの既定（全文＋頼みを `-p` の引数に） |
| `outside` | 見るだけ | p5 と同じ呼び方で、指示のファイルをプロジェクトの外に置く |

stream-json は記録を取るためだけに足した（許しの扱いは変わらない）。

## 再現の手順

```bash
export PATH="$HOME/Gekidan/.tools/bin:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
cd prototypes/agent-read-prompt-file
bash run.sh p1; bash run.sh p5; bash run.sh p7          # 読みきるか（合言葉）
bash run.sh p2; bash run.sh p8                          # 書く 1 回きりの許しで 1 行足すか
bash run.sh p3; bash run.sh p9                          # 対話の起動の最初の画面（何も打たない）
bash run.sh w-orig; bash run.sh w-a; bash run.sh w-b; bash run.sh w-p   # 従う強さの比べ
R="$HOME/Gekidan/.tmp/arpf/runs"
python3 -I compare.py "$R"/w-orig-* "$R"/w-a-* "$R"/w-b-* "$R"/w-p-*
# 前の分の大きさを、見本と空の台本で測る
bash make-fixture.sh probe; bash make-fixture.sh empty --empty
python3 -I prep.py front "$HOME/Gekidan/.tmp/arpf/probe" "$HOME/Gekidan/.tmp/arpf/sz/sample"
python3 -I prep.py front "$HOME/Gekidan/.tmp/arpf/empty" "$HOME/Gekidan/.tmp/arpf/sz/empty"
```

- 擬似端末の回は、フォルダの信頼の確認が出ても何も打たずに止める（`pty-capture.py` は起動したプロセス番号に SIGTERM・SIGKILL を送り、止めたあとも端末の出力を読み捨てながら終わりを待つ。macOS では、止めたプロセスが端末の出力が読まれるまで終われないため）。
- 試すモデルは、プロジェクトの外の設定や資格情報のファイルを読まない。`run.sh` もそれらを読まない。
- 片づけ: 各回の終わりに `.daihon/sakka/prompts/arpf-*.md` を消す。見本には `.gitignore` が無いので、呼んでいるあいだは `git status --short` に `?? .daihon/` が出て、消したあとは出ない。
