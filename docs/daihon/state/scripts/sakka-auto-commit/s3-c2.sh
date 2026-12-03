#!/usr/bin/env bash
# daihon-check: sakka-auto-commit/s3-c2
# def-hash: sha256:9f8db80c08ce78eb14be8183cee287a74453ae35c82824d4c203cfeb6c6e93cd
# sakka: の commit が 1 つもない台本で `sakka summary` を打つと、HEAD と比べた差分が出ることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v sakka >/dev/null 2>&1 || { echo "sakka が見つからない"; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない"; exit 77; }
command -v perl >/dev/null 2>&1 || { echo "perl が見つからない"; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い"; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-s3-c2.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

DIR="$WORK/try-autocommit-plain"
cp -R "$ROOT/Daihon/examples/v2" "$DIR" || exit 77
cd "$DIR" || exit 77
git init -q || exit 77
git add -A || exit 77
git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base || exit 77
perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md || exit 1

OUT="$(sakka summary --root . 2>&1)"
echo "$OUT"

HEADING='今回足した・変えたシナリオ（HEAD と比べて）:'
LINE='+ session-rename [P3] @solo-dev: セッションの名前を後から変える'

H_NO="$(printf '%s\n' "$OUT" | grep -nF -- "$HEADING" | head -n1 | cut -d: -f1)"
if [ -z "$H_NO" ]; then
  echo "落ちた: 見出し「${HEADING}」が出ていない"
  exit 1
fi
if ! printf '%s\n' "$OUT" | tail -n +"$((H_NO + 1))" | grep -qF -- "$LINE"; then
  echo "落ちた: 見出しのあとに「${LINE}」が出ていない"
  exit 1
fi

echo "通った"
exit 0
