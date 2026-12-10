#!/usr/bin/env bash
# 試し用のプロジェクトを $HOME/Gekidan/.tmp/arpf/<name>/ に作る。
#   make-fixture.sh <name>          見本の台本（Daihon/examples/v2）を写して commit を 1 つ作る
#   make-fixture.sh <name> --empty  `daihon init --v2` だけの空の台本で commit を 1 つ作る
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
BASE="${ARPF_BASE:-$HOME/Gekidan/.tmp/arpf}"
name="$1"; kind="${2:-}"
dir="$BASE/$name"
mkdir -p "$BASE"
rm -rf "$dir"
if [ "$kind" = "--empty" ]; then
  mkdir -p "$dir"
  (cd "$dir" && daihon init --v2 --no-gitignore --project empty-proj >/dev/null)
else
  cp -R "$ROOT/Daihon/examples/v2" "$dir"
fi
cd "$dir"
git init -q
git add -A
git -c user.name=arpf -c user.email=arpf@example.invalid commit -q -m "fixture"
echo "$dir"
