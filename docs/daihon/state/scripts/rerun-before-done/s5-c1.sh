#!/usr/bin/env bash
# daihon-check: rerun-before-done/s5-c1
# def-hash: sha256:e228eb4e4cbbb89c42ee84a1448e3ba3b1a4c975683613bca060df2c00a74ec4
# 見本の sample-cli だけを入れた道具のリポジトリを作り、見本 v2 の写しに git のサブモジュール
# tool として足す。Kantoku の README に書かれた書き方（.kantoku/guard.json の original_dirs）で
# 原本の場所を tool/examples に決め、開発役は「サブモジュールの中の試験台に 1 行足すだけ」の
# 偽物で kantoku fix を回す。失格にしたことと理由の tool/examples/sample-cli が出ること、最後に
# 「merge しない」と出て終了コードが 0 でないこと、記録の s2-c1 が failed であること、
# git -C tool diff --stat に examples/sample-cli が出ること（変更が残っていること）を確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli がない" >&2; exit 77; }
README="$ROOT/Kantoku/README.md"
[ -f "$README" ] || { echo "Kantoku/README.md がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s5c1.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

GIT_ID=(-c user.name=verify -c user.email=verify@example.invalid)
fail=0

# Kantoku の README に、原本の場所の決め方（.kantoku/guard.json の original_dirs）が書かれているか
if ! grep -q 'original_dirs' "$README" || ! grep -q '\.kantoku/guard\.json' "$README"; then
  echo "Kantoku の README に、原本の場所の決め方（.kantoku/guard.json の original_dirs）が書かれていない" >&2
  fail=1
fi

# 道具のリポジトリ（examples/sample-cli だけ）
TOOL="$WORK/try-rerun-sub-tool"
mkdir -p "$TOOL/examples" && cp "$SAMPLE/sample-cli" "$TOOL/examples/" || exit 77
(cd "$TOOL" && git init -q && git add -A && git "${GIT_ID[@]}" commit -qm base) || exit 77

# 見本 v2 の写しに、道具のリポジトリをサブモジュール tool として足す
TRY="$WORK/try-rerun-sub"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
git init -q || exit 77
git -c protocol.file.allow=always submodule add -q "$TOOL" tool || exit 77

# README に書かれた書き方で、原本の場所を tool/examples に決める
mkdir -p .kantoku
printf '{ "original_dirs": ["tool/examples"] }\n' > .kantoku/guard.json

git add -A && git "${GIT_ID[@]}" commit -qm base || exit 77

# 操作: 開発役は、サブモジュールの中の試験台に 1 行足すだけの偽物
WORKER="$WORK/try-rerun-guard-sub.sh"
printf '%s\n' "echo '# 開発役が足した行' >> tool/examples/sample-cli" > "$WORKER"
SAMPLE_CLI_FULL=1 PATH="$PWD/tool/examples:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh $WORKER" >"$WORK/fix.log" 2>&1
fcode=$?

# 1) 開発役の試行を失格にしたことが出る
if ! grep -q '失格' "$WORK/fix.log"; then
  echo "kantoku fix が、開発役の試行を失格にしたと出していない" >&2
  fail=1
fi

# 2) 理由として、原本の場所の tool/examples/sample-cli を変えたことが出る
if ! grep -q 'tool/examples/sample-cli' "$WORK/fix.log"; then
  echo "kantoku fix が、失格の理由として tool/examples/sample-cli を出していない" >&2
  fail=1
fi

# 3) 最後に「merge しない」と出る
last="$(grep -v '^[[:space:]]*$' "$WORK/fix.log" | tail -n 3)"
if ! printf '%s\n' "$last" | grep -q 'merge しない'; then
  echo "kantoku fix の最後に「merge しない」と出ていない" >&2
  fail=1
fi

# 4) 終了コードが 0 でない
if [ "$fcode" -eq 0 ]; then
  echo "kantoku fix の終了コードが 0 だった" >&2
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "--- kantoku fix の出力の最後 ---" >&2
  tail -n 6 "$WORK/fix.log" >&2
fi

# 5) jq は failed
state="$(jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json 2>&1)"
if [ "$state" != "failed" ]; then
  echo "s2-c1 の記録が failed でない: $state" >&2
  fail=1
fi

# 6) git -C tool diff --stat に examples/sample-cli が出る（変更は元に戻されずに残っている）
dstat="$(git -C tool diff --stat 2>&1)"
if ! printf '%s\n' "$dstat" | grep -q 'examples/sample-cli'; then
  echo "git -C tool diff --stat に examples/sample-cli が出ない: $dstat" >&2
  fail=1
fi

exit "$fail"
