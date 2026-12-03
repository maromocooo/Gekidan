#!/usr/bin/env bash
# daihon-check: rerun-before-done/s4-c4
# def-hash: sha256:2d40108967857a5d96a66b2d627296d3837f23060aa6d7acf49cd5c11515d8bb
# 見本 v2 を一時フォルダに写し、testbed/ と bin/ に見本の sample-cli を置いて、s4-c1 と同じ
# 書き方で原本の場所を testbed/ に決める。開発役は「見本を写した先のプロダクト bin/ に 1 行
# 足すだけ」の偽物で kantoku fix を回し、失格と出さずに「落ちていたチェックが通りました」まで
# 進むこと、記録の s2-c1 が passed であること、bin/sample-cli の最後の行が足した行であることを
# 確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s4c4.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

fail=0

TRY="$WORK/try-rerun-guard3"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
mkdir testbed bin && cp "$SAMPLE/sample-cli" testbed/ && cp testbed/sample-cli bin/ || exit 77

# 原本の場所を testbed/ に決める（s4-c1 と同じ書き方）。
# README の書き方が決まったら、s4-c1 と合わせてここを README に書かれた書き方に直す。
# （いまは .kantoku/ の設定ファイルの書き方に倣った仮の書き方）
mkdir -p .kantoku
printf '{"original_dirs": ["testbed"]}\n' > .kantoku/guard.json

git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

# 操作: 開発役は、見本を写した先のプロダクト bin/ に 1 行足すだけの偽物
WORKER="$WORK/try-rerun-guard-copy.sh"
printf '%s\n' "echo '# 開発役が足した行' >> bin/sample-cli" > "$WORKER"
SAMPLE_CLI_FULL=1 PATH="$PWD/bin:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh $WORKER" >"$WORK/fix.log" 2>&1

# 1) 失格と出さない
if grep -q '失格' "$WORK/fix.log"; then
  echo "kantoku fix が、見本を写した先を変えただけの試行を失格にした" >&2
  fail=1
fi

# 2) 「落ちていたチェックが通りました」まで進む
if ! grep -q '落ちていたチェックが通りました' "$WORK/fix.log"; then
  echo "kantoku fix が「落ちていたチェックが通りました」まで進んでいない" >&2
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "--- kantoku fix の出力の最後 ---" >&2
  tail -n 6 "$WORK/fix.log" >&2
fi

# 3) jq は passed
state="$(jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json 2>&1)"
if [ "$state" != "passed" ]; then
  echo "s2-c1 の記録が passed でない: $state" >&2
  fail=1
fi

# 4) tail は「# 開発役が足した行」
last="$(tail -n 1 bin/sample-cli)"
if [ "$last" != "# 開発役が足した行" ]; then
  echo "bin/sample-cli の最後の行が「# 開発役が足した行」でない: $last" >&2
  fail=1
fi

exit "$fail"
