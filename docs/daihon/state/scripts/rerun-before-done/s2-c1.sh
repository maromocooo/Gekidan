#!/usr/bin/env bash
# daihon-check: rerun-before-done/s2-c1
# def-hash: sha256:a62d146c3000142c0abde174fb4bb08da679c3140849e8d9767a746b3d0eb9ea
# 見本 v2 を一時フォルダに写して kantoku fix --dry-run で起票した状態（s1-c1 の続き）で、
# 見本の試験台を全部ある状態にして `kantoku watch --once --scenario session-handoff
# --no-model --no-record` を走らせ、終了コード 0、s1-c2 と s2-c1 が通った、
# s1-c1 はスクリプトが古いので走らせていない、s2-c2 は人の確認なので走らせていない、
# 最後に記録は変えていないと出ること、台本ディレクトリの shasum の diff が空であることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

command -v kantoku >/dev/null 2>&1 || { echo "kantoku が見つからない" >&2; exit 77; }
command -v git >/dev/null 2>&1 || { echo "git が見つからない" >&2; exit 77; }
command -v shasum >/dev/null 2>&1 || { echo "shasum が見つからない" >&2; exit 77; }
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 がない" >&2; exit 77; }
SAMPLE="$HOME/Gekidan/Daihon/examples/sample-project"
[ -x "$SAMPLE/sample-cli" ] || { echo "見本の sample-cli がない" >&2; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-rerun-s2c1.XXXXXX")" || exit 77
trap 'rm -rf "$WORK"' EXIT

# 前のチェック（s1-c1）までの状態を作る
TRY="$WORK/try-rerun"
cp -R "$ROOT/Daihon/examples/v2" "$TRY" || exit 77
cd "$TRY" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77
if ! KANTOKU_WORKER=none kantoku fix --root . --scenario session-handoff --dry-run >"$WORK/fix.log" 2>&1; then
  echo "前の手順の kantoku fix --dry-run が失敗した" >&2
  tail -n 5 "$WORK/fix.log" >&2
  exit 1
fi

# 操作
(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-before.txt || exit 1
SAMPLE_CLI_FULL=1 PATH="$SAMPLE:$PATH" \
  kantoku watch --once --scenario session-handoff --no-model --no-record >"$WORK/watch.log" 2>&1
code=$?
(cd daihon && find . -type f -exec shasum {} + | sort) > rerun-after.txt || exit 1
diff rerun-before.txt rerun-after.txt >"$WORK/diff.out" 2>&1

log="$WORK/watch.log"
fail=0

# 1) 終了コード 0
if [ "$code" -ne 0 ]; then
  echo "kantoku watch の終了コードが 0 でない: $code" >&2
  fail=1
fi

# id を含み、さらに条件の正規表現に合う行の行番号（最初のもの）
line_of() {
  grep -nE "(^|[^a-z0-9-])$1([^0-9]|$)" "$log" | grep -E "$2" | head -n 1 | cut -d: -f1
}

PASS_RE='通った|通過|passed|PASS'
SKIP_RE='走らせていない|走らせない|走らせられない|実行していない|skip'

# 2) s1-c2 と s2-c1 が通った
last=0
for id in s1-c2 s2-c1; do
  ln="$(line_of "$id" "$PASS_RE")"
  if [ -z "$ln" ]; then
    echo "$id が通ったと出ていない" >&2; fail=1
  else
    [ "$ln" -gt "$last" ] && last="$ln"
  fi
done

# 3) s1-c1 はスクリプトが古いので走らせていない
ln="$(line_of s1-c1 "$SKIP_RE")"
if [ -z "$ln" ]; then
  echo "s1-c1 を走らせていないと出ていない" >&2; fail=1
else
  [ "$ln" -gt "$last" ] && last="$ln"
  if ! sed -n "${ln}p" "$log" | grep -qE '古い|古く|stale|定義.*変わ'; then
    echo "s1-c1 の理由（スクリプトが古い）が出ていない: $(sed -n "${ln}p" "$log")" >&2; fail=1
  fi
fi

# 4) s2-c2 は人の確認なので走らせていない
ln="$(line_of s2-c2 "$SKIP_RE")"
if [ -z "$ln" ]; then
  echo "s2-c2 を走らせていないと出ていない" >&2; fail=1
else
  [ "$ln" -gt "$last" ] && last="$ln"
  if ! sed -n "${ln}p" "$log" | grep -qE '人の確認|人が確か|manual'; then
    echo "s2-c2 の理由（人の確認）が出ていない: $(sed -n "${ln}p" "$log")" >&2; fail=1
  fi
fi

# 5) 最後に記録は変えていないと出る（チェックごとの結果の行より後に出ている）
rec="$(grep -nE '記録(は|を)?変え(て)?(い)?(ない|ません)|記録しない|記録していない|no-record' "$log" \
  | grep -E '変え|記録しない|記録していない' | tail -n 1 | cut -d: -f1)"
if [ -z "$rec" ]; then
  echo "記録は変えていない、と出ていない" >&2; fail=1
elif [ "$rec" -le "$last" ]; then
  echo "記録は変えていない、がチェックの結果より後（最後）に出ていない" >&2; fail=1
fi

# 6) diff は何も出さない
if [ -s "$WORK/diff.out" ]; then
  echo "台本ディレクトリのファイルが変わった:" >&2
  head -n 10 "$WORK/diff.out" >&2
  fail=1
fi

if [ "$fail" -ne 0 ]; then
  echo "kantoku watch の出力の最後:" >&2
  tail -n 8 "$log" >&2
fi
exit "$fail"
