---
id: worker-error-text
---

## 概要
デーモンは、開発役の CLI が使用量の上限に当たったことを、修正ループの試行の記録に残った文から見分ける。ところが、いまの記録には CLI の「ふつうの返事の文」しか残らない。Claude Code が結果をエラーとして返したこと（とその文）は記録の上で区別がつかず、Codex がエラーの行で出した文は進み具合の表示に出るだけで、記録には残らない（Issue #72 の穴 2）。
オーナーの言葉（12/8 昼）「デーモンを人が見ていない所で回すので、上限で正しく止まることは先に固めたいためです。」
この行では、修正ループの試行の記録とログに、開発役の CLI がエラーとして出した文を、返事の文とは別に残す。返事の文の作り方と、修正ループの判定は変えない。この文を使ってデーモンが止まるのは、次の daemon-limit-any-exit。

## 要件
- r1: 修正ループの結果（`kantoku fix --json`）の `attempts` の各試行に、開発役の CLI がエラーとして出した文の欄 `worker_error_text`（文字列。無ければ空の文字列）がある。Claude Code と Codex 以外の開発役（`cmd:` など）では空
- r2: Claude Code の開発役では、`result` の行の `is_error` が `true` のとき、その行の `result` の文と、あれば `api_error` と `api_error_status` の値を、この欄に入れる。`is_error` が `true` でなければ空（終了コードによらない）
- r3: Codex の開発役では、`error` の行の `message` と、`turn.failed` の行の `error.message` を、出た順にこの欄に入れる（同じ文が続けて出たら 1 つにしてよい）。その前に返事の文が出ていても入れる
- r4: 試行のログ（`.kantoku/tasks/…-attempt<N>.log`）に、見出し `## CLI のエラー` を「## 標準出力」の見出しより後ろに毎回置き、その下に r2・r3 の文を書く（無ければ本文は空）
- r5: 「## 標準出力」に残す返事の文の作り方、修正ループの判定、開発役が失敗したときに次の試行に進むことは変えない（欄と節が足されるだけ）

## ステップ

### Step 1: Claude Code がエラーとして返した文が残る
- [auto] s1-c1: リポジトリのルートで、次の準備（以下「準備 E」）をする。`ROOT=$(pwd); T=$(mktemp -d "$ROOT/.tmp/try-wet.XXXXXX"); export KANTOKU_STATE_DIR="$T/s" KANTOKU_DB_PATH="$T/k.db" KANTOKU_STRONG_MODEL=none PATH="$T/bin:$ROOT/Daihon/examples/sample-project:$ROOT/.tools/bin:$PATH"`。`cp -R Daihon/examples/v2 "$T/w"` のあと `cd "$T/w" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base`。偽の `claude` を `$T/bin/claude` に、偽の `codex` を `$T/bin/codex` に置く（どちらも実行権限つきの `sh`。第 1 引数が `--version` なら `0.0.0 (fake)` を出して 0 で終わる。それ以外は、`$T/calls` に 1 行足し、`$T/<名前>.out` の中身をそのまま標準出力に、`$T/<名前>.err` があればその中身を標準エラーに出し、`$T/<名前>.exit` があればその数を、無ければ 0 を終了コードにする。`<名前>` は `claude` か `codex`）。準備 E のあと、`$T/claude.out` を次の 3 行にする: `{"type":"system","subtype":"init","model":"fake"}`・`{"type":"assistant","message":{"content":[{"type":"text","text":"FAKE-MID-2e6 を始めます"}]}}`・`{"type":"result","subtype":"success","is_error":true,"api_error_status":429,"api_error":"usage_limit_reached","result":"FAKE-ERR-41a: hit your session limit"}`。`kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude --json > "$T/out.json"` を実行し（終了コードは問わない）、`L="$T/w/$(jq -r '.attempts[0].transcript' "$T/out.json")"` のログを読む → `$T/calls` は 1 行。`jq '.attempts[0].worker_exit_code' "$T/out.json"` が `0`。`jq -r '.attempts[0].worker_error_text' "$T/out.json"` に `FAKE-ERR-41a`・`usage_limit_reached`・`429` がどれもある。ログに `## CLI のエラー` で始まる行がちょうど 1 つあり、`## 標準出力` で始まる行より後ろにある。`## CLI のエラー` の行から次の `## ` で始まる行の手前まで（無ければ終わりまで）に `FAKE-ERR-41a` と `usage_limit_reached` がある。`## 標準出力` の行から次の `## ` で始まる行の手前までに `FAKE-ERR-41a` がある（返事の文の作り方は今までどおり）
  - covers: r1, r2, r4
  - title: Claude Code がエラーとして返した文が、試行の記録とログに別に残る
- [auto] s1-c2: リポジトリのルートで準備 E を 2 回して（`T` を 2 つ。`T1`・`T2` と呼ぶ）、`$T1/claude.out` は s1-c1 と同じ 3 行に、`$T2/claude.out` は 3 行めだけを `{"type":"result","subtype":"success","is_error":false,"result":"FAKE-OK-5d2: hit your session limit の話を README に書いた"}` に替えたものにする。それぞれの写しで、それぞれの準備の環境のまま s1-c1 と同じ `kantoku fix … --json` を実行し、`$T1/out.json`・`$T2/out.json` に残す → `jq -r '.attempts[0].worker_error_text' "$T2/out.json"` が空の文字列。`$T2` のログの `## CLI のエラー` の行から次の `## ` で始まる行の手前まで（無ければ終わりまで）に、空白でない行が無い。`$T2` のログの `## 標準出力` の節に `FAKE-OK-5d2` がある。`jq -c '[.merge, .rechecked]'` の出力が `$T1/out.json` と `$T2/out.json` で同じ（エラーの文があっても判定は変わらない）
  - covers: r2, r5
  - title: エラーでない返事では欄は空のままで、修正ループの判定も変わらない

### Step 2: Codex がエラーの行で出した文が残る
- [auto] s2-c1: リポジトリのルートで準備 E をし、`$T/codex.out` を次の 4 行にし、`$T/codex.exit` を `1` にする: `{"type":"thread.started","thread_id":"fake"}`・`{"type":"item.completed","item":{"id":"i1","type":"agent_message","text":"FAKE-MSG-8b3 途中まで直した"}}`・`{"type":"error","message":"FAKE-CX-77e: hit your usage limit."}`・`{"type":"turn.failed","error":{"message":"FAKE-CX-77e: hit your usage limit."}}`。`kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker codex --json > "$T/out.json"` を実行し（終了コードは問わない）、s1-c1 と同じやり方でログを読む → `jq '.attempts[0].worker_exit_code' "$T/out.json"` が `1`。`jq -r '.attempts[0].worker_error_text' "$T/out.json"` に `FAKE-CX-77e` があり、`FAKE-MSG-8b3` は無い。ログの `## CLI のエラー` の節に `FAKE-CX-77e` があり、`FAKE-MSG-8b3` は無い。ログの `## 標準出力` の節に `FAKE-MSG-8b3` があり、`FAKE-CX-77e` は無い（返事の文の作り方は今までどおり）
  - covers: r1, r3, r4, r5
  - title: Codex が返事のあとにエラーの行で出した文も、別に残る

## メモ
- 2026-12-08（とりまとめ役の依頼。Issue #72）。オーナーの言葉は概要に写した 12/8 昼のもの（本人の言葉）。形の案は、とりまとめ役がオーナーに知らせた 3 行（返事はまだ無い）と、とりまとめ役の読み（代理の答え。本人の言葉ではない）から取った。
- **2 本に分けた**（Sakka の判断。依頼の「1 本を小さく」）: この行は記録に欄を足すだけ（Kantoku の出力の読み取りと記録）。デーモンの止める判断・既定の文・状況の表示・README は daemon-limit-any-exit。作る順は worker-error-text → daemon-limit-any-exit（after で縛った）。この行だけが入った時点でも、デーモンの振る舞いは変わらない（ただし、終了コードが 0 でないときデーモンは「## 標準出力」から後ろを全部読むので、`## CLI のエラー` を「## 標準出力」より後ろに置けば、Codex の穴 2 はこの行だけで塞がる見込み。r4 で置き場所を決めたのはそのため）。
- 欄の名前 `worker_error_text` と見出し `## CLI のエラー` は Sakka の案（代理の答えは「名前と形は任せる」）。
- Claude Code の `api_error`・`api_error_status` も欄に入れるのは、公開の報告で、使用量の上限のとき `result` の文より `api_error` の値（`usage_limit_reached`）のほうが確かに出ていたため（机の上の調べ。本物では見ていない）。
- `is_error` が `true` でない `result` の文は、終了コードが 0 でなくても欄に入れない（r2）。終了コードが 0 でないときの見分けは、デーモンが今までどおり残した出力の全部を読むので、狭まらない（daemon-limit-any-exit の r2）。
- `cmd:` の開発役（偽の開発役やローカルのモデル）には、CLI のエラーの行という決まった形が無いので、欄は空にした（r1。Sakka の判断）。標準エラーはログの「## 標準エラー」に今までどおり残る。
- 偽の `claude`・`codex` は、本物の CLI の出力の形（`--output-format stream-json` の行と、`codex exec --json` の行）を、Kantoku の今の読み取り（`llm/stream.rs`）が読む形に合わせて書いた。偽物が `--version` に答えるのは、Kantoku が開発役を呼ぶ前に CLI の有無を確かめる場合に備えたもの（確かめないなら呼ばれないだけ）。本物のモデルは呼ばない。
- 見本の写しで回すので、判定は「merge しない」になる見込み（`SAMPLE_CLI_FULL` を付けず、偽の開発役は何も直さない）。s1-c2 は判定の値そのものではなく、エラーの文の有無で判定が変わらないことを見る。
- 直す前の道具では、`worker_error_text` も `## CLI のエラー` も無いので、s1-c1・s1-c2・s2-c1 はどれも落ちる。
- リスクフラグ（Sakka が条件に 1 つずつ当てた）: どれも立てない。この行が頼るのは、Kantoku がすでに読んでいる CLI の出力の形（`result` の行、`error`・`turn.failed` の行）で、偽の CLI で確かめられる。本物の CLI が上限のときに実際に何を出すかに頼る確かめは、`third-party-app` と先行調査 cli-usage-limit-exit の付いた行 cli-usage-limit のまま（依頼のとおり、この行は先行調査を待たない）。
- 前からあるチェックで `attempts` の中身や試行のログの見出しを見るものは無かった（Sakka が全部の詳細を探した）。前からあるチェックの文は変えていない。
- 前提（after）: daemon-auto-fix（`attempts` の `worker_exit_code` が入った行）。

## 変更の要約
- 2026-12-08: 開発役の CLI がエラーとして出した文を、記録とログに別に残す確かめを書いた
