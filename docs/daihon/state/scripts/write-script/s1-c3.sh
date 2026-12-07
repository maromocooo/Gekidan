#!/usr/bin/env bash
# daihon-check: write-script/s1-c3
# def-hash: sha256:dd6717ddba8f1d82593a61aa42875bbf87f46d218d0fe086c5b6e6565e4a590e
# 台本のない新しいリポジトリで `SAKKA_AGENT=claude sakka write --root .` を動かし、
# 「名前を渡すと挨拶を表示する CLI」の台本ができて、締めに形式チェック・足したシナリオ・ペルソナの承認の案内が出ることを確かめる。
# 初回は本物の Claude と対話して確かめた（問いにはおすすめで答えた）。この再実行ではモデルを呼ばず、
# その対話でエージェントが書いた台本（daihon init の雛形＋spec・ペルソナ・シナリオ一覧・詳細 2 本）を
# そのまま書き戻す偽のエージェントを SAKKA_AGENT_CMD で差し込み、sakka 側の締めとできた台本を確かめる。
set -u

if [ -d "${HOME}/Gekidan/.tools/bin" ]; then
  PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
fi
for t in sakka daihon git; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないため、この環境では実行できません"
    exit 77
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# sakka が締めで commit するため、git の名義が無い環境でも動くように仮の名義を渡す
export GIT_AUTHOR_NAME="verify" GIT_AUTHOR_EMAIL="verify@example.invalid"
export GIT_COMMITTER_NAME="verify" GIT_COMMITTER_EMAIL="verify@example.invalid"

# ---- 初回の対話でエージェントが書いた台本（記録） ----
rec="${d}/rec"
mkdir -p "${rec}/daihon/personas" "${rec}/daihon/scenarios"
cat >"${rec}/daihon/spec.md" <<'DAIHON_REC_EOF'
---
daihon: 2
project: greet-cli
title: 挨拶 CLI
---

# 挨拶 CLI

## 目的
ターミナルで名前を 1 つ渡すと、その人への挨拶を 1 行で表示する小さな CLI。画面でそのまま読むことも、シェルスクリプトの中で取り込んで使うこともできるようにする。

## 対象
ターミナルで作業する人（`personas/terminal-user.md`）。

## 環境
- macOS と Linux のターミナル（文字コードは UTF-8）
- コマンド名は `greet`

## 対象外
- 時間帯や言語によって挨拶の文を変える機能
- 設定ファイルや、挨拶の文の差し替え
- GUI と、Windows のコマンドプロンプト
- ネットワークへの接続

## 制約
- 外部のサービスに何も送らない。オフラインで動く
- 標準出力に出すのは挨拶の 1 行だけ。案内やエラーは標準エラーに出す

## 用語
- 挨拶: 「こんにちは、<名前>さん！」の 1 行
- 案内: 名前の渡し方を間違えたときに標準エラーに出す、直し方つきのメッセージ
DAIHON_REC_EOF
cat >"${rec}/daihon/scenarios.md" <<'DAIHON_REC_EOF'
# シナリオ一覧

ペルソナが何をするかを 1 行ずつ並べる。詳細（要件と手順）は着手が近いものだけ `scenarios/<id>.md` に書く。

## シナリオ

### 挨拶する
- `greet-name` [P0] @terminal-user: 名前を 1 つ渡して、その人への挨拶を 1 行で表示する
- `name-mistake` [P1] @terminal-user: 名前を渡し忘れたり 2 つに分けて渡したりしたとき、正しい渡し方の案内を見る
- `show-help` [P2] @terminal-user: 使い方を忘れたとき、ヘルプで名前の渡し方を確かめる

### 入れる・片づける
- `install-cli` [P1] @terminal-user: 手元のターミナルに入れて、どのフォルダからでも呼べるようにする
- `uninstall-cli` [P3] @terminal-user: 要らなくなったら手元から消し、何も残さない
  - after: install-cli

## 見送り

## メモ
- 優先度の理由: `greet-name` はこれが無いと使い始められない（P0）。`name-mistake` は初めて使う人が一度は通る（P1）。`install-cli` は毎日使うのに要る。ただし、作った場所からなら入れなくても試せる（P1）。`show-help` は渡し間違いの案内で足りることが多く、あると助かる程度（P2）。`uninstall-cli` はいつかでよい（P3）。
- リスクフラグ: 14.4 の条件を 1 つずつ当てはめ、今はどの行にも当たらない。`install-cli` と `uninstall-cli` は、入れ方（配り方）が決まったらフラグを当て直す。パッケージ管理の道具に頼る入れ方なら、`third-party-app` に当たるかもしれない。
DAIHON_REC_EOF
cat >"${rec}/daihon/personas/terminal-user.md" <<'DAIHON_REC_EOF'
---
id: terminal-user
name: ターミナルで作業する人
---

## 人物像
仕事の大半をターミナルで過ごし、ちょっとした作業はシェルスクリプトにまとめている。新しい小さな道具は、説明を読むより先にまず打ってみて覚える。

## 目的
名前を渡すだけで、その人への挨拶をすぐに出したい。画面でそのまま読むことも、スクリプトの中で取り込んでほかの出力とつなげることもある。

## 前提知識
- 知っていること: シェルの基本操作、引数の渡し方と引用符、終了コード、`$(...)` での出力の取り込み
- 知らないこと: この CLI への名前の渡し方やオプション。覚えていないので、迷ったら引数なしで打ってみるか、`--help` を付けて確かめる

## 環境
- macOS か Linux のターミナル。文字コードは UTF-8
- 名前には日本語も英字も使う

## 我慢できないこと
- 打ってすぐに挨拶が出ない（待たされる）
- 挨拶の前後に余計な行や飾りが付いて、スクリプトに取り込むと邪魔になる
- 間違えたときに、何が悪いのか・どう直すのかが書かれていないエラー
- 日本語の名前が文字化けする

## しないこと
- 説明書（README）を最初から読む
- 設定ファイルを用意する
DAIHON_REC_EOF
cat >"${rec}/daihon/scenarios/greet-name.md" <<'DAIHON_REC_EOF'
---
id: greet-name
---

## 概要
ターミナルで作業している人が、名前を 1 つ渡すだけで、その人への挨拶をすぐに 1 行で受け取れるようにする。挨拶は画面でそのまま読むこともあれば、スクリプトの中で取り込んでほかの出力とつなげることもあるので、挨拶のほかには何も混ぜない。

## 要件
- r1: 名前を 1 つ渡すと、「こんにちは、<名前>さん！」の 1 行が出る
- r2: 日本語や空白を含む名前も、渡したとおりの文字で挨拶に出る
- r3: 標準出力は挨拶の 1 行だけで、標準エラーには何も出さず、終了コードは 0 にする

## ステップ

### Step 1: 名前を渡して挨拶を出す
- [auto] s1-c1: `greet 太郎` を実行する → 標準出力に `こんにちは、太郎さん！` の 1 行だけが出て、終了コードは 0
  - covers: r1, r3
  - title: 名前を渡すと挨拶が 1 行出る
- [auto] s1-c2: `greet Alice` を実行する → 標準出力に `こんにちは、Aliceさん！` の 1 行が出る
  - covers: r1
  - title: 英字の名前でも挨拶が出る
- [auto] s1-c3: `greet "山田 太郎"` を実行する → 標準出力に `こんにちは、山田 太郎さん！` の 1 行が出る（名前の中の空白はそのまま残る）
  - covers: r2
  - title: 空白を含む名前もそのまま出る

### Step 2: スクリプトの中で使う
- [auto] s2-c1: `msg="$(greet 花子)"; printf '[%s]\n' "$msg"` を実行する → `[こんにちは、花子さん！]` の 1 行だけが出る（挨拶の前後に余分な行や空白が付かない）
  - covers: r3
  - title: スクリプトに取り込んでもそのまま使える
- [auto] s2-c2: `greet 太郎 2>&1 >/dev/null` を実行する → 何も出ず、終了コードは 0（標準エラーには何も出ていない）
  - covers: r3
  - title: うまくいったときは標準エラーに何も出ない

## 変更の要約
- 2026-12-07: 挨拶の出し方と、スクリプトでの使い方の確認を書いた
DAIHON_REC_EOF
cat >"${rec}/daihon/scenarios/name-mistake.md" <<'DAIHON_REC_EOF'
---
id: name-mistake
---

## 概要
使い方を覚えていない人が、名前を渡し忘れたり、空白を含む名前を引用符で囲み忘れて 2 つに分かれてしまったりしたときに、何をどう渡せばよいかがその場で分かるようにする。説明書を開かずに、次の 1 回で正しく打ち直せることが目的。スクリプトの中で間違えたときも、失敗したことに気づけるようにする。

## 要件
- r1: 名前を渡さずに実行すると、名前を 1 つ渡すようにという案内と、渡し方の例が出る
- r2: 名前が 2 つ以上に分かれて渡されると、名前は 1 つだけであることと、空白を含む名前を引用符で囲む例が出る
- r3: 空の名前を渡したときは、渡し忘れたときと同じ案内が出る
- r4: 案内は標準エラーに出し、標準出力には何も出さず、終了コードは 2 にする
- r5: 案内に出た例をそのまま打てば、挨拶が出る

## ステップ

### Step 1: 名前を渡し忘れる
- [auto] s1-c1: `greet` を引数なしで実行する → 標準エラーに `名前を 1 つ渡してください` と例の `greet 太郎` が出て、標準出力は空、終了コードは 2
  - covers: r1, r4
  - title: 渡し忘れると、渡し方の例が出る
- [auto] s1-c2: `greet ""` を実行する → 標準エラーに `名前を 1 つ渡してください` と例の `greet 太郎` が出て、標準出力は空、終了コードは 2
  - covers: r3, r4
  - title: 空の名前は渡し忘れと同じ案内になる
- [auto] s1-c3: 案内に出た例の `greet 太郎` をそのまま実行する → 標準出力に `こんにちは、太郎さん！` が出て、終了コードは 0
  - covers: r5
  - title: 案内の例を打てば挨拶が出る

### Step 2: 名前が 2 つに分かれる
- [auto] s2-c1: `greet 山田 太郎` を実行する → 標準エラーに `名前は 1 つだけ渡してください` と、引用符で囲む例の `greet "山田 太郎"` が出て、標準出力は空、終了コードは 2
  - covers: r2, r4
  - title: 2 つに分かれると、引用符で囲む例が出る
- [auto] s2-c2: 案内に出た例の `greet "山田 太郎"` をそのまま実行する → 標準出力に `こんにちは、山田 太郎さん！` が出て、終了コードは 0
  - covers: r5
  - title: 引用符で囲んで打ち直せば挨拶が出る

## 変更の要約
- 2026-12-07: 渡し忘れと、名前が 2 つに分かれたときの案内の確認を書いた
DAIHON_REC_EOF

# 偽のエージェント: 初回と同じく daihon init で雛形を作り、記録した台本を書き戻す
cat >"${d}/agent.sh" <<'AGENT_EOF'
set -e
daihon init --v2 --project greet-cli --title '挨拶 CLI'
cp -R "${SAKKA_REPLAY_DIR}/daihon/." daihon/
AGENT_EOF

mkdir "${d}/try-write"
cd "${d}/try-write" || { echo "NG: 一時フォルダに移れない"; exit 1; }
git init -q || { echo "NG: git init に失敗した"; exit 1; }

out="${d}/out.txt"
SAKKA_REPLAY_DIR="${rec}" SAKKA_AGENT=claude SAKKA_AGENT_CMD="sh ${d}/agent.sh" sakka write --root . >"${out}" 2>&1
code=$?
cat "${out}"

fail=0
ng() { echo "NG: $1"; fail=1; }

# daihon/spec.md の「## 目的」が書かれている（空でも TODO のままでもない）
if [ ! -f daihon/spec.md ]; then
  ng "daihon/spec.md ができていない（sakka write の終了コード ${code}）"
else
  purpose="$(awk '/^## /{f=($0 ~ /^## 目的[[:space:]]*$/); next} f' daihon/spec.md | grep -v '^[[:space:]]*$' || true)"
  if [ -z "${purpose}" ]; then
    ng "daihon/spec.md の「## 目的」が空か、見出しがない"
  elif printf '%s\n' "${purpose}" | grep -q 'TODO'; then
    ng "daihon/spec.md の「## 目的」が雛形の TODO のまま"
  fi
fi

# daihon/personas/ にペルソナが 1 人以上
personas="$(ls daihon/personas/*.md 2>/dev/null | wc -l | tr -d ' ')"
[ "${personas}" -ge 1 ] || ng "daihon/personas/ にペルソナがない"

# daihon/scenarios.md の稼働中（「## シナリオ」の節）の行が 3 行以上
if [ ! -f daihon/scenarios.md ]; then
  ng "daihon/scenarios.md ができていない"
else
  active="$(awk '/^## /{f=($0 ~ /^## シナリオ[[:space:]]*$/); next} f && /^- `[^`]+`/' daihon/scenarios.md | wc -l | tr -d ' ')"
  [ "${active}" -ge 3 ] || ng "daihon/scenarios.md の稼働中の行が 3 行未満（${active} 行）"
fi

# 締めの出力
close_line="$(grep -n -F -- '── Sakka の締め ──' "${out}" | head -n 1 | cut -d: -f1)"
if [ -z "${close_line}" ]; then
  after="$(cat "${out}")"
else
  after="$(tail -n "+${close_line}" "${out}")"
fi
printf '%s\n' "${after}" | grep -q -F -- '形式チェック（v2）: エラー 0 件' \
  || ng "締めに「形式チェック（v2）: エラー 0 件」が出ない"
printf '%s\n' "${after}" | grep -E -q -- '^\+ [`]?[a-z0-9][a-z0-9-]*[`]? ' \
  || ng "締めに足したシナリオの「+ …」の行が出ない"
pid_line="$(printf '%s\n' "${after}" | grep -o -E -- 'daihon approve persona [A-Za-z0-9_-]+' | head -n 1)"
if [ -z "${pid_line}" ]; then
  ng "締めにペルソナの承認の案内（daihon approve persona <id>）が出ない"
else
  pid="${pid_line##* }"
  [ -f "daihon/personas/${pid}.md" ] || ng "承認の案内のペルソナ ${pid} が daihon/personas/ にない"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 目的・ペルソナ ${personas} 人・稼働中のシナリオ ${active} 行ができ、締めに形式チェック（エラー 0 件）・足したシナリオの + 行・daihon approve persona ${pid} の案内が出た"
exit 0
