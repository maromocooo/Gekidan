# 朝の報告（2026-12-02 の夜間作業）

設計メモの全部を、一通り動く形で作りました。Daihon と Kantoku は `dev`、Gekidan と Sakka は `main` に入っていて、すべて push 済みです。`main`（Daihon・Kantoku）には触っていません。

- Gekidan 自身の台本（`docs/daihon/`）は、シナリオ 30 本、見送り 6 本、先行調査 2 本、ペルソナ 1 人です。
- P0 の 9 本（チェック 45 個）は、Kantoku の見張りが本物のモデルで手順を踏み、すべて通りました。結果と再実行用スクリプトは `docs/daihon/state/` にあります。
- P1〜P3 は、打てるチェックを書いて試し打ちしただけです。見張りにはまだかけていないので、`daihon status` では「未検証」と出ます。

## 1. 何ができるようになったか

「動く」は、台本のチェックを実際に打って通ったもの。「一部」は、モデルを呼ばない部分だけ確かめたもの。「まだ」は、確かめられていないものです。

### 台本の形式と進み具合（Daihon）

| シナリオ | 状況 | 補足 |
|---|---|---|
| `validate-script` 形式チェックで、使う人のいない機能やテストがあるだけの確認が止まる | 動く | 見張りで 8/8 |
| `progress-status` どこまで通ったか、誰が何を根拠に付けたかを一覧で見る | 動く | 見張りで 5/5 |
| `script-diff` 前回から足した・変えた・見送ったシナリオだけを見る | 動く | 見張りで 4/4 |
| `stale-on-edit` 手順を書き換えたチェックは検証待ちに戻る | 動く | 見張りで 4/4 |
| `persona-approve` ペルソナを承認する。書き換わったら未承認に戻る | 動く | 見張りで 4/4 |
| `v1-read` v1 の台本も、移さずにそのまま回せる | 動く | 見張りで 5/5 |
| `v1-migrate` v1 の台本を v2 に移し、Sakka に書き直してもらう | 一部 | 移すところまで 4/4。Sakka が書き直す部分は未確認 |
| `tui-view` TUI で台本と進み具合を見て、確かめた結果を記録する | まだ | v2 の表示は作ったが、TUI を一度も起動していない |

### 見張りとデーモン（Kantoku）

| シナリオ | 状況 | 補足 |
|---|---|---|
| `watch-once` アプリを開かずに見張りを 1 回走らせ、結果が根拠つきで残る | 動く | 見張りで 5/5 |
| `watch-rerun` 2 回目からは、モデルを使わずに再実行だけで済む | 動く | 見張りで 3/3。45 個の再実行が 2 分半、モデル 0 回 |
| `daemon-control` デーモン 1 本を起動・停止・確認でき、定期の見張りが走る | 動く | 見張りで 7/7 |
| `first-verify` 初めて確かめるチェックは、強いモデルが手順を踏んでスクリプトを残す | 動く | P0 の 45 個はこの流れで記録した |
| `agent-cannot-check` 作業エージェントが自分で「通った」を付けた変更は取り込まれない | 一部 | 台本を書き換える偽の開発役で確認。本物の開発役は台本を書き換えなかったので、止める場面は出ていない |
| `watch-on-linux` Linux の機械でも画面なしで見張りを走らせる | まだ | この Mac では試せない。先行調査 `headless-linux` の結果待ち |

### 台本を書く（Sakka）

| シナリオ | 状況 | 補足 |
|---|---|---|
| `write-script` Sakka と対話して、仕様・ペルソナ・シナリオ一覧を書く | 一部 | プロンプトの中身と、対話のあとの形式チェック・差分は確認。本物の対話は未確認 |
| `review-changes` 今回の差分と、ペルソナとシナリオの 1 行だけを読む | 動く | 3/3。読みやすさは人の確認が 1 件残る |
| `detail-soon` 着手が近いシナリオだけ、手順とチェックを書かせる | 一部 | 2 個は確認、2 個は本物の対話が要る |
| `sakka-in-agent` いつものコーディングエージェントの中で Sakka を呼ぶ | まだ | スキルを入れるところまで。先行調査 `agent-skill-load` の結果待ち |
| `agent-context` 作業エージェントに、担当シナリオの仕様と手順だけを渡す | 動く | 4/4 |

### 判定モデル・難所と詰まり・人の確認・通し稽古・画面

| シナリオ | 状況 | 補足 |
|---|---|---|
| `judge-select` 判定モデルが確かめ直すチェックを選び、自信がないときだけ強いモデルに回す | 一部 | 3/4。本物の見張りで「確かめ直さない」と判定する動きは確認 |
| `judge-swap` 判定モデルを設定で差し替え、判定ログで比べる | 動く | 5/5。外部コマンドとして差し込む形 |
| `spike-first` リスクのあるシナリオは先行調査が先に回り、結果が出るまで着手されない | 一部 | 4/5。先行調査の実行そのものは未確認 |
| `spike-no-go` 先行調査が不可なら、Sakka と代替案か見送りを決める | 一部 | 記録と案内は確認。Sakka との相談は未確認 |
| `spike-overdue` 期限を過ぎた先行調査は、続けるか変えるか縮めるかを聞かれる | 動く | 試し打ちで見つかった順番の不具合は直した |
| `stuck-notify` 詰まったら、1 画面で判断できる決まった形の知らせが届く | 動く | 5/5。本物の修正ループでも知らせが出た。出力先は試験用のファイルだけ |
| `manual-batch` 人の確認が要る項目が短いリストで 1 回だけ届き、結果を記録する | 動く | 5/5 |
| `foundation-check` 土台になる項目は、先行調査で動いた時点で 1 回だけ実機で確かめる | 動く | 4/4 |
| `virtual-gap` 仮想で通って実機で落ちたものが、仮想テストの穴として残る | 動く | 試し打ちで 1 個落ち、直して確認 |
| `rehearsal` auto が全部通ったら Yakusha が 1 回通し稽古をし、発見が Sakka に渡る | 動く | 本物のモデルで 1 回通した。目的に辿り着き、発見 6 件が Sakka 向けに置かれた |
| `app-view` Kantoku のアプリの画面で、v2 の台本と進み具合を見る | まだ | 画面は作り、`.app` もできたが、一度も起動していない |

## 2. 朝に試す手順

コマンドは `~/Gekidan/.tools/bin` にビルドしてあります（`daihon`・`kantoku`・`sakka`）。最初の 4 行は、試すあいだオーナーの普段の Kantoku に触らないための設定です。

### 準備

```bash
export PATH="$HOME/Gekidan/.tools/bin:$HOME/Gekidan/Daihon/examples/sample-project:$PATH"
export KANTOKU_LAUNCHCTL=none
export KANTOKU_STATE_DIR="$HOME/Gekidan/.tmp/morning-state"
export KANTOKU_DB_PATH="$HOME/Gekidan/.tmp/morning-state/kantoku.db"
```

### Gekidan 自身の台本を見る（モデルを使わない）

```bash
cd ~/Gekidan
daihon validate
daihon status
cat docs/daihon/personas/solo-dev.md
daihon approve persona solo-dev
kantoku watch --root ~/Gekidan --once --force --no-model
daihon status --json | less
```

- `daihon approve persona solo-dev` は、ペルソナを読んで問題なければ打ってください。承認は `docs/daihon/state/approvals.json` に入ります。
- `kantoku watch … --no-model` は 2 分半ほどかかり、「通った 45・モデル待ち 47（モデル呼び出し 0 回）」と出ます。

### 見本の台本で、知らせ・確認リスト・先行調査・修正の起票を見る（モデルを使わない）

```bash
rm -rf ~/Gekidan/.tmp/try-morning
cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-morning
cd ~/Gekidan/.tmp/try-morning
git init -q
git add -A
git commit -qm base
daihon status
kantoku notify --root . --test
kantoku manual --root .
kantoku spike list --root .
kantoku judge --root .
kantoku fix --root . --dry-run
kantoku rehearse --root . session-start
daihon context --scenario session-start --for yakusha
sakka prompt --root . | less
sakka install --target claude --root .
```

### 本物のモデルを使う（使用量がかかる）

見張り → 修正ループ → 通し稽古を、見本の台本で通す流れです。夜のうちに同じ手順で 1 回通してあり、結果は `~/Gekidan/.tmp/try-e2e` に残っています（やり直すと消えます）。4 分ほどで、モデルを 6 回ほど呼びます。

```bash
rm -rf ~/Gekidan/.tmp/try-e2e
cp -R ~/Gekidan/Daihon/examples/v2 ~/Gekidan/.tmp/try-e2e
cd ~/Gekidan/.tmp/try-e2e
mkdir bin
cp ~/Gekidan/Daihon/examples/sample-project/sample-cli bin/
git init -q
git add -A
git commit -qm base
export PATH="$PWD/bin:$PATH"
KANTOKU_STRONG_MODEL=claude kantoku watch --root . --once --scenario session-start --force
KANTOKU_WORKER=claude KANTOKU_STRONG_MODEL=claude kantoku fix --root . --scenario session-start --yes --max-retries 3
daihon status
KANTOKU_STRONG_MODEL=claude kantoku rehearse --root . session-start
kantoku manual --root .
```

- 見張り: `s1-c3`（一覧に作成日時が出る）が「落ちた」になります。見本の試験台 CLI に本当にその機能が無いので、正しい検出です。
- 修正ループ: 開発役が `bin/sample-cli` に機能を足し、4 個とも通ります。途中で、定義より厳しく書かれていた再実行用スクリプトを強いモデルが見分けて作り直します。
- 通し稽古: Yakusha がペルソナとして試し、発見（`--help` が使えない、など）を置きます。出た発見は `sakka consult --finding <発見の id>` で相談できます（Claude Code が起動します）。

Sakka との対話（本物では一度も動かしていません）:

```bash
mkdir -p ~/Gekidan/.tmp/try-sakka
cd ~/Gekidan/.tmp/try-sakka
git init -q
sakka write
```

- Claude Code が Sakka として起動します。終わると、形式チェックの結果と「今回足した・変えたシナリオ」が出ます。

Gekidan の P1〜P3 のシナリオを見張りにかける例（1 本ずつ）:

```bash
KANTOKU_STRONG_MODEL=claude kantoku watch --root ~/Gekidan --once --scenario judge-swap
```

- 全部をまとめてかける（`--scenario` を外す）と、モデルを 70 回以上呼びます。

### アプリと TUI（一度も起動していない。見た目は未確認）

```bash
mkdir -p ~/Gekidan/.tmp/app-try
KANTOKU_DB_PATH="$HOME/Gekidan/.tmp/app-try/kantoku.db" "$HOME/Gekidan/.worktrees/Kantoku/headless-core/target/release/bundle/macos/Kantoku.app/Contents/MacOS/kantoku-app"
cd ~/Gekidan
daihon tui
```

- アプリは、普段のデータベースとは別の場所で起動する形にしてあります。プロジェクトに `~/Gekidan/.tmp/try-morning` を登録すると、v2 の台本が見られます。

## 3. 【仮決め】の一覧

設計メモの【提案】は、すべて【仮決め】に書き換えました（理由は設計メモの各項目に 1 行ずつ）。覆した場合に変わることを書きます。

### 役割分担と形式

1. 中身は Sakka、状態は Kantoku だけが書く。→ 覆すと、Kantoku の「作業エージェントの変更に台本が入っていたら取り込まない」判定を外す。
2. Yakusha は Kantoku のモードにする。→ 覆すと、`kantoku rehearse` を別のリポジトリに切り出す（中身は 1 ファイル）。
3. Sakka はスキルと CLI から始める。→ 覆すと、アプリを作る。スキルはそのまま使える。
4. チェックは「操作 → 期待」で書く。→ 覆すと、形式チェックの規則 2 つの重さを変える（1 か所の表）。
5. 一覧は 1 行ずつ広く、詳細は着手が近いものだけ。→ 覆すと、詳細を必須にする規則を足す。
6. オーナーが読むのはペルソナとシナリオの 1 行まで。→ 覆すと、Sakka の締めの文言を変えるだけ。
7. 使うペルソナを答えられない機能は入れない。→ 覆すと、規則 `V2-LIST-PERSONA` をエラーから警告に下げる。
8. 中身と状態を別ファイルに分ける。→ 覆すと、影響がいちばん大きい。v1 の形（本文に書き戻す）は読み書きとも残してあるので、v1 のまま使うことはできる。
9. 「通った」は、誰が何を根拠に付けたかを区別して記録する。→ 覆すと、状態の `by` を見ないだけ。
10. 見送った機能は理由つきで残す。→ 覆すと、`## 見送り` を使わない運用にする。
11. v1 は作り直さず拡張する。→ 覆す余地は小さい（v1 の読み書きは残っている）。
12. v2 のファイル構成とキー名（`spec.md`・`personas/`・`scenarios.md`・`scenarios/`・`spikes/`・`triage.md`・`state/`）。→ 覆すと、名前は daihon-core の中で変えられるが、見本・Gekidan の台本・状態ファイルの書き直しが要る。早いほど安い。
13. 状態（`state/`）も git に入れる。→ 覆すと、`.gitignore` に足すだけ。進み具合が GitHub で見えなくなる。

### 各コンポーネント

14. Daihon に、読み書きと形式チェックの共通クレート（`daihon-core`）を残す。→ 覆す余地は小さい。
15. Daihon から、登録（→ Sakka）と、見張り・修正ループ・通知・エージェントの呼び出し（→ Kantoku）を外す。→ 覆すと、Daihon の `feat/slim` の merge を取り消す（コミットを 3 つに分けてある）。
16. Daihon の TUI は Daihon に残す（表示と、人が確かめた結果の記録だけ）。→ 覆すと、`src/tui` を Kantoku に移す。
17. Daihon を単体で使う入口は、形式に関わるコマンドだけ。見張りの入口は `kantoku`。→ 覆すと、15 と同じ。
18. Kantoku は自前のパーサをやめ、`daihon-core` を使う。画面なしでも動く。→ 覆す余地は小さい。
19. Gekidan リポジトリには、全体設計・Gekidan 自身の台本・サブモジュール・朝の報告を置く。→ 覆すと、ファイルを移すだけ。

### 検証

20. 実装したエージェント自身にはチェックを付けさせない。→ 覆すと、1 と同じ判定を外す。
21. Yakusha には手順を見せない（ペルソナと目的だけ）。→ 覆すと、渡すものを決めている関数 1 つを変える。
22. ペルソナはオーナーが承認する。→ 覆すと、通し稽古の前の「承認済みか」の条件を外す。
23. 通し稽古は、auto が全部通ったときに 1 回。今は自動では走らず、`kantoku watch --rehearse` か設定で入れる。→ 覆すと、設定の既定を変える。
24. 土台の項目は、先行調査で動いた時点で 1 回だけ人が実機で確かめる（`[foundation]` の印）。→ 覆すと、印を使わない。
25. 仮想はできるだけ低い層で入れる。→ 今夜は道具を作っていない。Sakka が書くときの指針だけ。
26. 人が要る条件は 4 つ（物理入力・OS のダイアログ・体感・見た目）。→ 覆すと、仕様の一覧を変える。
27. 人の確認は短いリストにまとめ、揃ったときに 1 回だけ知らせる。→ 覆すと、`kantoku manual --notify` を使わない。
28. 仮想で通って実機で落ちたら、仮想テストの穴として記録する。→ 覆すと、`daihon check --gap` を使わない。
29. 軽い判定は、戻すのは広く、通すのは慎重に（しきい値: 通す 0.95、戻す 0.6、確かめ直す 0.3、強いモデルに回す 0.7）。→ 覆すと、`.kantoku/judge.toml` の数字を変える。
30. 判定モデルは差し替え口にして、当面はモデルを使わないローカルの判定で動かす。→ 覆すと、`kantoku judge --use cmd:<コマンド>` で差し替える。Jev かローカルかは未決定のまま。

### 難所と詰まり

31. リスクフラグは機械的な条件 7 つで立てる。→ 覆すと、仕様の一覧を変える。
32. 先行調査は、問い・合格条件・期限を先に書き、結果は「可・条件つき可・不可」。→ 覆すと、仕様 16 章を変える。
33. できるだけ本物の条件で試し、試作は再現できる箱として残す（置き場所は `prototypes/<先行調査の id>/`）。→ 覆すと、置き場所の既定を変える。
34. フラグつきを先に片づけ、依存するシナリオは結果が出るまで着手しない。→ 覆すと、一覧の `after:` を外す。
35. 詰まりの知らせは形を固定する（止まっていること・試したこと・原因の見立て・選択肢・進んでいる作業）。→ 覆すと、本文を作る関数 1 つを変える。
36. 知らせを出すのは、試行が全敗したとき、または未解決のまま 120 分たったとき。→ 覆すと、`.kantoku/notices.json` の数字を変える。

### 進め方と、今夜の作業で決めたこと

37. Seguito ではなく、Gekidan 自身の台本で縦に通した。→ 次は Seguito のシナリオを Sakka で v2 に書く。
38. Gekidan の台本の置き場所は `docs/daihon/`（macOS では `daihon/` がサブモジュールの `Daihon/` と同じ場所になるため）。→ 覆すと、`.daihon.toml` の 1 行とフォルダの移動。
39. Kantoku と Sakka は、`daihon-core` を GitHub の `dev` ブランチから取り込む。→ `dev` を `main` に入れるとき、`branch = "dev"` を `main` に直す（Kantoku と Sakka の `Cargo.toml` の各 1 行）。
40. 画面なしのコマンドは `kantoku`、アプリのバイナリは `kantoku-app`。→ 覆すと、名前を戻す。以前に登録した launchd は古いバイナリを指すので、どちらにしても登録し直しが要る。
41. 強いモデルの既定は claude（`KANTOKU_STRONG_MODEL` で変える）。→ 覆すと、環境変数か設定を変える。
42. 再実行用スクリプトが「この環境では実行できない」（終了コード 77）と返したとき、強いモデルには回さない。→ 覆すと、設定 1 つ。使用量が増える。
43. 状態と知らせに書く前に、ホームなどの絶対パスを伏せる。→ 覆す理由は思い当たらない（公開リポジトリのため）。
44. アプリの「プラン承認時の台本への自動登録」は、v2 の台本には書かない（中身は Sakka だけが書くため）。→ 覆すと、アプリが v2 の一覧に行を足すようにする。
45. Daihon から外したコマンドは、移動先を案内する。古いフックから呼ばれても失敗しない。→ 覆すと、15 と同じ。
46. Sakka の既定のエージェントは claude。スキルと仕様の全文（約 11 万字）を毎回渡す。→ 覆すと、仕様を要約して渡すようにする。1 回の対話の使用量が減る。
47. サブモジュールの URL は ssh にした。→ 覆すと、`.gitmodules` を https に変える。
48. コミットに `Co-Authored-By: Claude …` の行を付けた（名義は maromocooo）。→ 不要なら、今後は付けない。過去の分は履歴の書き換えになるので残る。
49. 再実行用スクリプトの作り直しは、同じ定義のままなら見張り 3 回で 1 度まで。超えたら詰まりとして知らせる。→ 覆すと、上限の数字を変える（今はコードの中の既定値）。

## 4. 作れなかったものと、詰まった理由

### 確かめられなかったもの

- **Linux で動くか**: この Mac では試せません。依存と書き方で対応し、先行調査 `headless-linux`（期限 12/9）として台本に残しました。
- **本物のモデルで動かしていない流れ**: 先行調査の実行（`kantoku spike run`）と、Sakka の対話（`sakka write`・`add`・`consult`）。偽のモデルを差したテストだけです。見張り・修正ループ・通し稽古は本物で動かしました。
- **アプリと TUI の画面**: オーナーの普段の Kantoku に触らないため、一度も起動していません。テストとビルドは通っています。
- **本物の launchd への登録**: 一度も呼んでいません。

### 作っていないもの

- 画面を操作する通し稽古。Yakusha はコマンドを打って試す形までです。
- Yakusha に台本を読ませない仕組み。プロンプトで頼んでいるだけで、答えが台本を変えていたら使わない、という確認までです。
- OS に仮想デバイスとして見せる入力（uinput など）。
- 外部の判定サービス（Jev）と、外部への知らせ。知らせは試験用のファイルにだけ出ます。
- Kantoku 自身の台本（`Kantoku/scenarios/`、v1）と、Kantoku の `CLAUDE.md`・フックの古い運用ルールの書き換え。
- 状態ファイルを同時に書くときのロック。
- モデルなしの見張りで先に落ちて記録されたスクリプトの作り直し。同じ落ち方のままでは、強いモデルは診断し直しません。

### 詰まったことと、途中で起きたこと

- **最初の修正ループは「詰まり」で終わった**: 本物の開発役が機能を足したあと、別のチェックの再実行用スクリプトが落ちました。スクリプトが台本の定義より厳しく書かれていたためです。強いモデルが「プロダクトのせいか、スクリプトのせいか」を見分け、スクリプトのせいなら作り直す流れを足しました。やり直すと 1 回で通りました。
- **状態ファイルにホームの絶対パスが入った**: 2 つのファイルで見つけ、commit する前に止めました。伏せる処理を入れてから記録し直しています。
- **設計メモの姓を「オーナー」に置き換えた**: 4 つのリポジトリがどれも公開だったためです。最初の push の前だったので、まだ手元にしか無かった最初のコミットを 1 回作り直しました。push 済みの履歴は書き換えていません。
- **`~/Gekidan` の外に書いたもの**: Node は `~/Gekidan/.tools` に入れました。cargo のキャッシュ（`~/.cargo`）と、テストや再実行用スクリプトが使う OS の一時フォルダには書いています。サブエージェントが 2 回、一時フォルダに見本の写しを作り、すぐ消しました。
- **本物のモデルを呼んだ回数**: 合わせて 60 回ほどです（Opus 5.5。P0 の 45 個の最初の検証が大半）。P0 の記録と、動くことの確認のために使いました。
- **テスト用のデーモンが 1 本残っていた**: 見張りの途中でモデルが試しに起動したものです。`~/Gekidan/.tmp` の中のものと確かめて止めました。
- **Kantoku のテストが、親の Gekidan リポジトリに作業用のブランチを 1 本作っていた**: 一時フォルダを `~/Gekidan` の中に置いたため、テストが親のリポジトリを拾いました。手元だけにあり（push されていない）、新しいコミットも無かったので消しました。以降のテストは親を拾わない設定で流しています。
- **Kantoku の `npm ci` が、もとの `main` の時点で失敗していた**: `package-lock.json` だけを直すコミットを入れています。
- **作業ブランチが GitHub に残っている**: すべて merge 済みです（Daihon 3 本、Kantoku 9 本、Sakka 2 本、Gekidan 2 本）。消してよければ消します。

## 5. 決める必要があること

1. **Daihon と Kantoku の `dev` を `main` に入れるか。** 判断の材料:
   - 大きさ: Daihon は 13 コミット（102 ファイル）、Kantoku は 39 コミット（206 ファイル）。
   - テスト: Daihon 60 件、Kantoku 397 件とフロントエンド 133 件、Sakka 30 件が通過。Kantoku は、そのあとの最後の直しについて、変更した 2 クレートの 341 件とアプリの 2 件だけを流しています。
   - v1 から使っている人にとって変わること（Daihon）: `register`・`togaki`・`watch`・`fix`・`notify`・`hook` がなくなり、案内が出る。`validate`・`status`・`check`・TUI は v1 でもそのまま。チェックを記録したときの通知は Daihon からは出なくなる。
   - Kantoku で変わること: `daihon` コマンドが要らなくなる。アプリのバイナリ名が変わる。以前に登録した launchd は登録し直しが要る。アプリは既存のデータベースをそのまま使う。
   - お勧め: 入れる前に、アプリを別のデータベースで起動して画面を見ること、Seguito など v1 のプロジェクトで `daihon status` と `kantoku watch` を試すこと、先行調査の実行と Sakka の対話を本物のモデルで 1 回ずつ動かすこと。入れる順番は Daihon が先です（3 章の 39）。
2. **ペルソナ `solo-dev` を承認するか。** 読んで問題なければ `daihon approve persona solo-dev`。
3. **【仮決め】のうち覆すもの。** とくに 8・12・13（形式）は、台本が増える前に決めるほど安く済みます。
4. **先行調査 2 本をいつやるか。** `headless-linux`（期限 12/9）と `agent-skill-load`（期限 12/16）。
5. **判定モデルを Jev にするか、ローカルにするか。** 判定ログが溜まってから比べられます。
6. **Gekidan と Sakka も公開のままでよいか。**（今は 4 つとも公開です。）
7. **コミットの `Co-Authored-By` の行を今後も付けるか。**
8. **Seguito と Kantoku 自身の台本を、いつ v2 に移すか。**
