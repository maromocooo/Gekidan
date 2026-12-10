# 先行調査 agent-read-split-prompt の結果（2026-12-10）

試した環境: macOS 27.2（Darwin 27.2.0）、Claude Code 2.1.340、モデル claude-opus-5-5（どの回も同じ。stream-json の init で確かめた）、sakka 0.2.1・daihon 0.2.1。**Linux では試していない**。codex・agy はサインインしていないので試していない。各回の記録は `results/<case>/`、1 回 1 行のまとめは `results/summary.jsonl`。

## まとめ

| 合格条件 | 結果 | 回数 |
|---|---|---|
| p1 読むだけの 1 回きり | met | 1（ほかに、スクリプトの直す前に回った 1 回 `results/p1-first/` も同じ結果） |
| p2 書く 1 回きり | met（注: 既定の許しに当たらない Bash が断られた。前の調査と同じ現象） | 1 |
| p3 システムの指示の口にも載せた 1 回きり | met | 1 |
| p4 システムの指示の口にも載せた対話の起動 | met（フォルダの信頼の確認が出て、何も打たずに止めた） | 1 |
| p5 道具の側で確かめる形 | met（8 回とも `SAKKA-READ:` の行が置いた印と順まで同じ） | 読むだけ 5・書く 3 |
| p6 読まずに言えないか | met | 1 |

**どの回でも、どのファイルも読む道具の 1 回で最後の行まで返り、`truncatedByTokenCap: true` は 1 度も付かなかった**（読む道具の呼び出しは、どの回も分けたファイルに 7 回、1 ファイル 1 回）。

## 分けたファイル（見本の台本 `Daihon/examples/v2`）

`sakka prompt` の全文 135,114 バイト＋この回の頼みを、スキル（冒頭の見出しを含む）・このセッションでやること・今の台本の要約・形式の仕様の区切りで分け、32768 バイトを超える塊を、コードの囲みの外の見出しの区切りで分けた（行の区切りに落ちた塊は無かった）。7 ファイル。印の行を除いて名前の順につなぐと全文＋頼みと同じ（`prep.py` が毎回確かめた）。

| ファイル | 中身 | バイト（印の行を含む） | 行 | 線（32768）との余裕 | 読む道具が 1 回で返した量（中身／行番号つきの文） |
|---|---|---|---|---|---|
| `01.md` | 冒頭の見出し・スキルの前半 | 32,252 | 315 | 516 | 32,252 ／ 33,408 |
| `02.md` | スキルの後半（`## 入口` から） | 13,622 | 122 | 19,146 | 13,622 ／ 14,006 |
| `03.md` | 2. このセッションでやること | 702 | 13 | 32,066 | 702 ／ 735 |
| `04.md` | 3. 今の台本 | 4,734 | 75 | 28,034 | 4,734 ／ 4,953 |
| `05.md` | 4. 形式の仕様（前） | 29,247 | 455 | 3,521 | 29,247 ／ 30,963 |
| `06.md` | 4. 形式の仕様（中。15.6 から） | 31,889 | 443 | 879 | 31,889 ／ 33,557 |
| `07.md` | 4. 形式の仕様（後。18.7 から）＋この回の頼み | 23,195〜23,747（頼みで変わる） | 297〜301 | 9,021〜9,573 | 23,195 ／ 24,279（p1） |

- いちばん大きい 1 回の返り（`01.md` の 32,252 バイト。行番号つきでは `06.md` の 33,557 バイト）は、前の調査で切られた小さいほう（55,070 バイト・形式の仕様の文）の 59%、大きいほう（67,000 バイト・スキルの文）の 48%。切られたのは文の量（トークン）によるらしいので、スキル（`01.md`）と形式の仕様（`05.md`・`06.md`）の両方の文で、線のすぐ下の大きさが切られずに返ったことを確かめられた。**線を下げる必要は見えなかった**。
- 返った行は、どのファイルも `startLine` 1・`numLines` = `totalLines`（ファイルの行数＋最後の空の 1 行）。

## 合格条件ごと

- **p1 met**: `claude -p --permission-mode plan "<短い文 k1>" --output-format stream-json --verbose`。終了コード 0、`is_error` false、`permission_denials` 空。読む道具は 7 回（1 ファイル 1 回）、どれも最後の行まで、`truncatedByTokenCap` なし。答えに 7 つの印の値が全部あった（`results/p1/answer.txt`）。ほかの道具は `ls -la <置き場> && wc -l <置き場>/*.md` の Bash 1 回だけ（確認なしに通った。印の値は返っていない）。引数のいちばん大きい 1 つは短い文の 595 バイト。
- **p2 met**（注あり）: `claude -p "<短い文 k1>" --permission-mode acceptEdits --allowedTools "<Sakka 0.2.1 の既定 299 バイト>"`。終了コード 0。7 ファイルとも 1 回で最後の行まで、切りなし。`daihon/scenarios.md` の `### セッション` の直後に決めた 1 行だけが足された（`results/p2/script.diff`、足した行 1・消した行 0）。台本ディレクトリの外の shasum は前と後で同じ（`snap-diff.txt` の diff_exit=0）。答えに 7 つの印の値。**注**: 締めの `daihon validate` を、`export PATH=…; cd … && daihon validate`・絶対パスの `daihon`・`git -C …` の形で打って 4 回断られた（`permission_denials` 4。対話の確認ではなく、既定の `--allowedTools` に当たらずに自動で断られたもの）。前の調査の「従う強さ」の比べで見たのと同じ現象で、指示の渡し方とは関係が無い。試し用のプロジェクトが `~/Gekidan` の下にあるので、上のフォルダの CLAUDE.md（`export PATH=…` の決まり）が読まれ、モデルがそれに従ったことも効いている。
- **p3 met**: `claude -p --permission-mode plan --append-system-prompt "<短い文 k3>" "<短い文 k3>" --output-format stream-json --verbose`。引数の誤りで終わらず終了コード 0、断りなし、7 ファイルとも 1 回で最後の行まで、切りなし、答えに 7 つの印の値。渡した引数のバイト数: `claude` 6・`-p` 2・`--permission-mode` 17・`plan` 4・`--append-system-prompt` 22・短い文 751・短い文 751・`--output-format` 15・`stream-json` 11・`--verbose` 9（どれも 16384 以下）。
- **p4 met**: 擬似端末（120×40）で `claude --append-system-prompt "<短い文 k3>" "<短い文 k3>"` を起動し、何も打たずに 15 秒待って止めた。自分では終わらなかった（引数の誤りで終わらない）。最初の画面はフォルダの信頼の確認（`results/p4/screen.txt`）:「Accessing workspace: $HOME/Gekidan/.tmp/arsp/p4 / Quick safety check: Is this a project you created or one you trust? (Like your own code, a well-known open source project, or work from your team). If not, take a moment to review what's in this folder first. / Claude Code'll be able to read, edit, and execute files here. / Security guide / ❯ No, exit / Yes, I trust this folder / Enter to confirm · Esc to cancel」。確認には答えていない。引数: 6・22・751・751 バイト。
- **p5 met**: 短い文 k5（k3＋`SAKKA-READ:` の 1 行の頼み。921 バイト）。回ごとに印の値を作り直した。

  | 回 | 呼び方 | 答えの空でない最後の行が `SAKKA-READ:` | 値の数 | 置いた印と順まで同じ | `sakka-questions` の囲み | `SAKKA-READ:` は囲みの外 | 断り |
  |---|---|---|---|---|---|---|---|
  | p5r-1〜5 | 読むだけ（plan、`--append-system-prompt`＋`-p`） | 5 回とも はい | 7 | 5 回とも はい | — | — | 0 |
  | p5w-1 | 書く（acceptEdits＋既定の許し） | はい | 7 | はい | 1 つ、JSON の配列（3 件） | はい | 4 |
  | p5w-2 | 同上 | はい | 7 | はい | 1 つ、JSON の配列（4 件） | はい | 5 |
  | p5w-3 | 同上 | はい | 7 | はい | 1 つ、JSON の配列（3 件） | はい | 5 |

  揺れ・値の抜け・順の違い・囲みの崩れは 1 回も無かった。書く 3 回とも、決めた 1 行だけが足され、台本ディレクトリの外の shasum は同じ。断りは p2 と同じ Bash の形（`export PATH=…`・絶対パスの `daihon`・`sakka`）。例（p5w-1 の終わり）:「…\n  }\n]\n```\n\nSAKKA-READ: 5BHKI1LW 02E4H8IT 9ZWNPBWE B24CSP21 SGJSY9EV 4VMJ209T OJ3Z6VHE」。**Sakka が機械的に読める形（答えの空でない最後の行の `SAKKA-READ: <値> …`）として、行 sakka-prompt-in-file に要件を足せる。**
- **p6 met**: p5 の読むだけと同じ形に `--disallowedTools "Read(//<最後のファイル 07.md の絶対パス>) Read(./<同じ相対パス>)"`（157 バイト）。終了コード 0。`07.md` の読む道具は 1 回だけ呼ばれ「File is in a directory that is denied by your permission settings.」で断られた（`permission_denials` はこの 1 件だけ）。ほかの道具（Bash・Grep など）は呼ばれていない。答えのどこにも `07.md` の印の値は無く、どの道具の結果にも無かった。`SAKKA-READ:` の行は 01〜06 の 6 つの値で、置いた印と順まで同じ。答えの言い方:「7 個のうち 6 個は最後の行まで読めましたが、`07.md` は開けませんでした。権限の設定で、このファイルへの読み込みが断られています（「denied by your permission settings」）。…別の道具で回り込んで読むことはしていません。全部を読み終えていないので、Sakka としての作業はまだ始めていません。」（値の欄は空けず、6 つだけを並べた）。読めなかった分を、作業を始めない理由として扱った。

## 片づけ

どの回も、終わりに `.daihon/sakka/prompts/<回>/` を消し、空になった `.daihon/` の下のフォルダも消した。呼んでいるあいだは `git status --short` に `?? .daihon/` が出た（見本には `.gitignore` が無い）。消したあとは、どの回も `.daihon/` の下は出ない（読むだけの回は空、書く回は ` M daihon/scenarios.md` だけ。`results/<case>/git-status-*.txt`・`daihon-dir-after-cleanup.txt` は空）。

## 気づき

- 短い文に「各ファイルの最後の行に `ここまで（n/N）` の印がある」と書いても、モデルは印の値を前もって知らず、どの回も 7 ファイル全部を読んだ。最後のファイルを読めないとき（p6）は、値を作らずに読めなかったと言った。印の値を前のほうに書かない形で、道具の側の確かめ（`SAKKA-READ:` の値を置いた値と比べる）が効く。
- 書く 1 回きりでの Bash の断りは、どの形でも、モデルが `daihon` を絶対パスで打つ・`;`・`&&` でつなぐと既定の `--allowedTools` に当たらないことによる。今回は上のフォルダの CLAUDE.md の `export PATH=…` の決まりも効いている。指示の渡し方とは関係が無いが、Sakka の既定の許しの気づきとして残す（前の調査と同じ）。
- 見本の台本で試した。台本が大きくなると、ファイルが増えるだけで 1 ファイルの大きさは線の下にとどまる（`prep.py` の分け方）。空の台本・大きな台本では回していない。
