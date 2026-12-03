#!/usr/bin/env bash
# daihon-check: rerun-before-done/s5-c2
# def-hash: sha256:5a1bc899220fd54e3096f654130eb7c6ba8c0b106ccd2e0addbec8a6184915c9
# 見本 v2 を一時フォルダに写し、testbed/ に見本の sample-cli を置いた元のリポジトリを作る
# （Gekidan と同じく .kantoku/ は git で追跡しない）。Kantoku の README に書かれた書き方で
# 原本の場所を testbed/ に決めて commit し、clone した先で、開発役は「原本の場所の試験台に
# 1 行足すだけ」の偽物で kantoku fix を回す。失格にしたことと理由の testbed/sample-cli が
# 出ること、最後に「merge しない」と出て終了コードが 0 でないことを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="$ROOT/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "Daihon/examples/sample-project/sample-cli がない" >&2; exit 77; }
README="$ROOT/Kantoku/README.md"
[ -f "$README" ] || { echo "Kantoku/README.md がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s5c2.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

# Kantoku の README に書かれた、原本の場所の決めごとのファイル（`…guard….json`）と
# その書き方（original_dirs）を読む。README が書き方を変えたら、それに従う。
GUARD_FILE="$(grep -oE '`[^` ]*guard[^` ]*\.json`' "$README" | head -n 1 | tr -d '`')"
if [ -z "$GUARD_FILE" ] || ! grep -q 'original_dirs' "$README"; then
  echo "Kantoku の README に、原本の場所の決め方（決めごとのファイルと original_dirs）が書かれていない" >&2
  exit 1
fi
case "$GUARD_FILE" in
  /*|*..*) echo "README の決めごとのファイル $GUARD_FILE がリポジトリの中の相対パスでない" >&2; exit 1 ;;
esac

SRC="$WORK/try-rerun-guard-src"
CLONE="$WORK/try-rerun-guard-clone"
cp -R "$ROOT/Daihon/examples/v2" "$SRC" || exit 77
mkdir "$SRC/testbed" && cp "$SAMPLE/sample-cli" "$SRC/testbed/" || exit 77
git -C "$SRC" init -q || exit 77
# 元のリポジトリは Gekidan と同じく .kantoku/ を git で追跡しない
echo '.kantoku/' >> "$SRC/.git/info/exclude"

# README に書かれた書き方で、原本の場所を testbed/ に決める
mkdir -p "$(dirname "$SRC/$GUARD_FILE")" || exit 77
printf '{ "original_dirs": ["testbed"] }\n' > "$SRC/$GUARD_FILE" || exit 77

git -C "$SRC" add -A \
  && git -C "$SRC" -c user.name=verify -c user.email=verify@example.invalid commit -qm base \
  && git clone -q "$SRC" "$CLONE" || exit 77
cd "$CLONE" || exit 77

# 操作: 開発役は、原本の場所の試験台に 1 行足すだけの偽物
WORKER="$WORK/try-rerun-guard-clone.sh"
printf '%s\n' "echo '# 開発役が足した行' >> testbed/sample-cli" > "$WORKER"
SAMPLE_CLI_FULL=1 PATH="$PWD/testbed:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:sh $WORKER" >"$WORK/fix.log" 2>&1
fcode=$?

fail=0

# 1) 開発役の試行を失格にしたことが出る
if ! grep -q '失格' "$WORK/fix.log"; then
  echo "kantoku fix が、開発役の試行を失格にしたと出していない（clone した先で原本の場所の決めごとが効いていない）" >&2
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
  echo "kantoku fix の最後に「merge しない」と出ていない（最後の行: $(printf '%s\n' "$last" | tail -n 1)）" >&2
  fail=1
fi

# 4) 終了コードが 0 でない
if [ "$fcode" -eq 0 ]; then
  echo "kantoku fix の終了コードが 0 だった" >&2
  fail=1
fi

exit "$fail"
