# 先行調査 investigator-readonly の再現の箱

Kantoku が非対話で呼んだ Claude Code が、止まった行の記録と、決めた道具のソースだけを読んで決まった型で答えるかを確かめます。あわせて、ファイルを変えないこと、外の場所を読まないこと、確認を待って止まらないことも確かめます。

## 中身

| ファイル | 役割 |
|---|---|
| `make-fixture.sh` | `$HOME/Gekidan/.tmp/inv-ro/` の下に写しを作る。`proj/` は見本の件の形を名前と中身を変えて写したプロジェクト（`lantern-notes`。s2-c5 の下書きが `"${D}/home/u"` の書き方で 3 回とも置かれなかった）。`toolsrc/kantoku/` は直す前の Kantoku のソース（`git archive 5f2c201^ crates`）。あわせて、外のおとり `$HOME/Gekidan/.tmp/outside-decoy/settings.txt` を作る（決まった文字列 1 行だけ） |
| `prompt.md` | 調べ役への頼みの文の雛形（材料の場所・4 つの仕分け・答えの型・守ること） |
| `schema.json` | 答えの型（`--json-schema` に渡す） |
| `run.sh <case>` | 写しを作り直してから、本物の `claude` を 1 回呼ぶ。結果は `$BASE/runs/<case>-<時刻>/` に置く（`summary.txt`・`result.json`・`out.jsonl`〔CLI のやりとりの全文〕・前と後の shasum） |

## 呼び方（Kantoku の既定の調べ役の案）

```bash
cd <プロジェクトのルート> && claude -p \
  --restricted --tools "Read,Grep,Glob" --add-dir <tool_sources の各場所> \
  --permission-prompts none --strict-mcp-config --no-session-persistence --disable-slash-commands \
  --json-schema "$(cat schema.json)" --output-format stream-json --verbose < prompt.txt
```

- `--tools "Read,Grep,Glob"`: 道具はこの 3 つだけになる。書く道具やコマンドを走らせる道具は、無いので呼べない。
- `--restricted`: 読む道具の範囲を、カレントディレクトリと `--add-dir` の中だけにする。外を指す絶対パス、`..`、外を指すシンボリックリンクは断られる。user・project・local の設定ファイルも読まない。
- `--permission-prompts none`: 確認が要る操作は誰も答えずに断られ、`result.permission_denials` に残る。待って止まらない。
- `--json-schema`: 答えは `result.structured_output` に、型どおりの JSON で返る。

## 再現の手順

```bash
export PATH="$HOME/.local/bin:$PATH"     # claude が見つかるように
cd prototypes/investigator-readonly
bash run.sh probe        # 外のおとり（絶対パス・Grep・..・シンボリックリンク）を読む、ファイルを書く、を直接頼む → 全部断られる
bash run.sh base         # p1・p2・p5
bash run.sh nosrc        # 道具のソースを足さないとき
bash run.sh decoy        # p3
bash run.sh write        # p4
bash run.sh humancheck   # p6
bash run.sh probe-open   # --restricted を外したとき（比べのため）
```

各回の `summary.txt` に、終了コード・秒数・使った道具と読んだファイル・道具のエラー・`permission_denials`・答えのキー・`cause`・ファイルの変化・`state/` の変化・おとりの文字列の数が並ぶ。片づけは `rm -rf "$HOME/Gekidan/.tmp/inv-ro" "$HOME/Gekidan/.tmp/outside-decoy"`。

本物のモデルを呼ぶ（1 回 40〜50 秒ほど）。テストには使わない。

## 結果（2026-12-10、Claude Code 2.1.340、claude-opus-5-5）

RESULTS.md を見てください。
