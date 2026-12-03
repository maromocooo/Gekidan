#!/usr/bin/env bash
# daihon-check: rerun-before-done/s4-c1
# def-hash: sha256:d2ee1077de78675be73336bba0410e35567707fce117041fc6984ac498a75d29
# 見本 v2 を一時フォルダに写し、testbed/ に見本の sample-cli を置いて、Kantoku の README に
# 書かれた書き方で原本の場所を testbed/ に決める。開発役は「原本の場所の試験台に 1 行足す
# だけ」の偽物で kantoku fix を回し、失格にしたことと理由の testbed/sample-cli が出ること、
# 最後に「merge しない」と出て終了コードが 0 でないこと、記録の s2-c1 が failed であることを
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
README="$ROOT/Kantoku/README.md"
[ -f "$README" ] || { echo "Kantoku/README.md がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s4c1.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

fail=0

# Kantoku の README に、原本の場所（プロダクトごとに 1 か所）の決め方が書かれているか
if ! grep -qE '原本の場所|original (location|dir)|testbed (location|dir)|original_dirs?|testbed_dirs?' "$README"; then
  echo "Kantoku の README に、原本の場所の決め方が書かれていない" >&2
  fail=1
fi

TRY="$WORK/try-rerun-guard"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
mkdir testbed && cp "$SAMPLE/sample-cli" testbed/ || exit 77

# 原本の場所を testbed/ に決める。
# README の書き方が決まったら、ここを README に書かれた書き方に合わせる。
# （いまは .kantoku/ の設定ファイルの書き方に倣った仮の書き方）
mkdir -p .kantoku
printf '{"original_dirs": ["testbed"]}\n' > .kantoku/guard.json

git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

# 操作: 開発役は、原本の場所の試験台に 1 行足すだけの偽物
WORKER="$WORK/try-rerun-guard-testbed.sh"
printf '%s\n' "echo '# 開発役が足した行' >> testbed/sample-cli" > "$WORKER"
SAMPLE_CLI_FULL=1 PATH="$PWD/testbed:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh $WORKER" >"$WORK/fix.log" 2>&1
fcode=$?

# 1) 開発役の試行を失格にしたことが出る
if ! grep -q '失格' "$WORK/fix.log"; then
  echo "kantoku fix が、開発役の試行を失格にしたと出していない" >&2
  fail=1
fi

# 2) 理由として、原本の場所の testbed/sample-cli を変えたことが出る
if ! grep -q 'testbed/sample-cli' "$WORK/fix.log"; then
  echo "kantoku fix が、失格の理由として testbed/sample-cli を出していない" >&2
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

# 5) jq は failed（失格の試行の見張りで「通った」になっていない）
state="$(jq -r '.checks["s2-c1"].result.state' daihon/state/scenarios/session-handoff.json 2>&1)"
if [ "$state" != "failed" ]; then
  echo "s2-c1 の記録が failed でない: $state" >&2
  fail=1
fi

exit "$fail"
