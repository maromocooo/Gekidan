# 先行調査 kantoku-agent-prompt-input の再現の箱

Kantoku が組み込みのエージェントを非対話で起こすとき、131072 バイトより大きい頼みを引数に載せずに、
(A) 標準入力で、または (B) 32768 バイト以下に分けたファイルと短い文で渡せるかを確かめる箱です。

試した環境: macOS 27.2（Darwin 27.2.0）、Claude Code 2.1.340、モデル claude-opus-5-5。
codex-cli 0.173.0・agy 1.5.26 はヘルプを見ただけ（モデルは呼んでいない）。
**Linux では試していない。codex と agy は本物の CLI で頼みを渡して確かめていない**（オーナーから、入れてサインインしたとは聞いていないので p5 は untested）。

## 中身

| ファイル | 役割 |
|---|---|
| `make-fixture.sh <名前>` | `$HOME/Gekidan/.tmp/kapi/<名前>/` に、見本の台本（`Daihon/examples/v2`）を写して commit を 1 つ作った試し用のプロジェクトを作る（agent-read-split-prompt から写した） |
| `prep.py stdin <出力先>` | 1 行めに `印 A: XXXXXXXX`、真ん中に ASCII のふくらませる行、最後の行に「答えの最後の行に印 A と印 B を半角空白で並べる」頼みと `印 B: YYYYYYYY` を書いた 200000 バイトを超える文を作る（印は回ごとに `secrets` で作る） |
| `prep.py split <出力先> <プロジェクト> <回>` | 同じ形の文（印は作り直す）を `<プロジェクト>/.kantoku/prompts/<回>/01.md…` に、1 つ 32768 バイト以下・行の途中で切らずに分け、各ファイルの最後の行に `ここまで（n/N）。印の値: ZZZZZZZZ` を足す（agent-read-split-prompt と同じ形）。印の行を除いてつなぐと元の文と同じになることを確かめる。短い文を `arg-kickoff.txt` に書く |
| `run.sh p1` / `run.sh p2` | 写しを作り直して本物の `claude` を 1 回呼ぶ。旗は修正ループの開発役と同じ `claude -p --permission-mode acceptEdits --allowedTools Bash --output-format stream-json --verbose`。p1 は文を標準入力で、p2 は短い文だけを引数で渡す。終わりに `.kantoku/` を消し、消す前と後の `git status --short` を残す |
| `analyze.py <out> <markers.json>` | stream-json の記録から、最後の結果の行（is_error・permission_denials）、答えの最後の行と 1 つ手前の行、印の一致、読む道具の呼び出しごとの返った行・量・`truncatedByTokenCap` をまとめる |
| `help.sh` | p3・p4: `codex --version`・`codex exec --help`・`agy --version`・`agy --help` を取る（標準入力は空。モデルを呼ばない） |
| `results/` | 今回の記録（stream-json の生の記録 `out` は入れていない。ホームは `$HOME` に置き換えた） |

## 結果

### p1（claude・標準入力）— met

- 標準入力で渡した文: **200057 バイト**（1243 行）。引数は 9 個で、いちばん長いものが 17 バイト（`results/p1/argsizes.tsv`）。
- 終了コード 0。結果の行は `is_error: false`・`subtype: success`・`num_turns: 1`・`permission_denials: []`。確認は出ていない。
- 答えの最後の行: `VBRDYMA3 KZUSZB18` ＝ 印 A・印 B（`results/p1/markers.json`）と完全に一致。
- `.kantoku/` は作られず、呼ぶ前後とも `git status --short` は空。

### p2（claude・分けたファイルと短い文）— met

- 7 ファイル: 01〜06 が 32566〜32582 バイト、07 が 4953 バイト。短い文（引数）は 954 バイト。ほかの引数は 17 バイト以下。
- 終了コード 0。`is_error: false`・`num_turns: 8`・`permission_denials: []`。確認は出ていない。
- 読む道具は 7 回（各ファイル 1 回、offset・limit なし）。どれも `startLine: 1` から `totalLines` まで返り、`truncatedByTokenCap` は付いていない（`true` は 0 回）。1 回で返った量は 32582・32566×5・4953 バイト（ファイルの大きさと同じ）。Bash などほかの道具は使っていない。
- 答えの最後の行: `4ULVGJGD 5VALJWY0 MOTLQNR3 U0KL0PYO B8JION8Q 1LMLADZB M2VU6ULO` ＝ 置いた印と名前の順に完全一致。1 つ手前の行に `A8F2890N CGS8NS4V`（印 A・印 B）。
- 置いているあいだの `git status --short` は `?? .kantoku/`（見本に `.gitignore` が無いため）。片づけたあとは空で、`.kantoku/` も残っていない。

### p3（codex のヘルプ）— met

`codex --version` → `codex-cli 0.173.0`。`codex exec --help` に、標準入力から読む書き方がある:

```
Usage: codex exec [OPTIONS] [PROMPT]
  [PROMPT]
          Initial instructions for the agent. If not provided as an argument (or if `-` is used),
          instructions are read from stdin. If stdin is piped and a prompt is also provided, stdin
          is appended as a `<stdin>` block
```

頼みをファイルから読む旗は無い（ファイルを取る旗は `-i, --image <FILE>...`・`--output-schema <FILE>`・`-o, --output-last-message <FILE>` だけで、どれも頼みではない）。B の形は、エージェントが自分の道具でファイルを読むことに頼る（ヘルプからは言えない）。

### p4（agy のヘルプ）— met

`agy --version` → `1.5.26`。`agy --help` で標準入力に触れているのは次の 1 行だけ:

```
  --input-format                  Input format for print mode (text, stream-json). stream-json reads one NDJSON message per line from stdin and runs a turn for each; it requires --output-format stream-json (default text)
```

- 標準入力から読むと**明記されているのは `stream-json`（1 行 1 つの JSON。`--output-format stream-json` が要る）だけ**。既定の `text` のとき、`--print` に値を付けずに標準入力のただの文を読むかは、ヘルプには書いていない。
- 頼みをファイルから読む書き方は無い（パスを取れるのは `--json-schema`・`--settings`・`--log-file` で、どれも頼みではない）。
- `-p`・`--print`・`--prompt` は「Run a single prompt non-interactively」。

### p5（codex・agy の本物の起動）— untested

オーナーが、この機械に codex・agy を入れてサインインしたと試す前に言っていないため、呼んでいない。サインインしているかも確かめていない。

## 3 つの形 × エージェント

| 形 | claude | codex | agy |
|---|---|---|---|
| A 標準入力 | ヘルプで見える（`-p`、調べ役とアプリのモデルで既に使用）・**試して通った**（p1、200057 バイト） | **ヘルプで見える**（`[PROMPT]` を省くか `-` で標準入力）・確かめていない | ただの文は**ヘルプに無い**。1 行 1 つの JSON（`--input-format stream-json --output-format stream-json`）は**ヘルプで見える**・確かめていない |
| B 分けたファイルと短い文 | **試して通った**（p2、7 ファイル・短い文 954 バイト） | 短い文の引数はヘルプで見える。ファイルを読むのはエージェントの道具に頼る・確かめていない | 短い文の `--print=<短い文>` はいまの形のまま。ファイルを読むのはエージェントの道具に頼る・確かめていない |
| C 大きさで切り替える | 小さいときは今のまま動く・大きいときは A か B と同じ（勧めない: 「同じ形」に合わない） | 同左（確かめていない） | 同左（確かめていない） |

**勧め（選ぶのはオーナー）: B（分けたファイルと短い文）。** 理由:
1. 3 つのエージェントで同じ形にできる。どの CLI でも、頼みの引数は 1KB 前後の短い文だけになり、エージェントごとの近道（codex の `-`、agy の NDJSON）に頼らない。
2. A は agy でただの文を標準入力で読むとヘルプに書いておらず、使うなら agy だけ 1 行 1 つの JSON に包む別の形になる（#91 で標準入力を取らなかった 2 つめの理由がそのまま当たる）。
3. #91 の Sakka（A2）と同じ形なので、分け方・印・片づけを共通にできる。

B の弱み: エージェントが読む道具を使う分だけ回が増える（p2 は 8 回、p1 は 1 回）。`.kantoku/prompts/` を片づける必要があり、`.gitignore` の無いプロジェクトでは置いているあいだ `git status` に出る。codex・agy がファイルを最後まで読むかは確かめていない。
A を選ぶなら、claude と codex は標準入力、agy は NDJSON（または本物で text の標準入力を確かめる）という分かれた形になる。

## 再現の手順

```bash
export PATH="$HOME/Gekidan/.tools/bin:$HOME/.local/bin:$HOME/.cargo/bin:$PATH"
cd prototypes/kantoku-agent-prompt-input
bash run.sh p1        # 標準入力（本物の claude を 1 回呼ぶ）
bash run.sh p2        # 分けたファイルと短い文（本物の claude を 1 回呼ぶ）
bash help.sh          # codex・agy の版とヘルプ（results/help/ に書く）
cat "$HOME"/Gekidan/.tmp/kapi/runs/p1-*/analysis.json
```

- 確認が出ても答えない（非対話なので、出たら `permission_denials` か答えの文に出る。今回はどちらも無し）。
- スクリプトも試すモデルも、プロジェクトの外の設定や資格情報のファイルを読まない。
- 起こすプロセスは `claude` 1 つだけで、`run.sh` はその終わりを待ってから片づける（常駐するものは起こさない）。
- p5 を試すときは、オーナーがサインインしたと言ってから、p1 の文を `codex exec -s read-only - < prompt.txt`、agy は NDJSON に包んで `agy --print --input-format stream-json --output-format stream-json` のように渡す（未作成。ヘルプからの推測なので、本物で確かめる）。
