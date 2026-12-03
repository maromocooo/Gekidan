#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s1-c1
# def-hash: sha256:dda4b034ffff7fe0e30e76a8b8260e68935b66deb2bf86a6c367d12551c2a40d
#
# 修正ループ（kantoku fix）が担当のシナリオを通したあと、台本全体をモデルなしで見張り直し、
# 最後に「merge してよい」と言い切ることを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

EXAMPLE="$ROOT/Daihon/examples/v2"
SAMPLE="$ROOT/Daihon/examples/sample-project"
for t in git daihon kantoku awk grep; do
  command -v "$t" >/dev/null 2>&1 || { echo "必要な道具がありません: $t"; exit 77; }
done
[ -d "$EXAMPLE" ] || { echo "例の台本がありません: Daihon/examples/v2"; exit 77; }
[ -d "$SAMPLE" ] || { echo "例のプロジェクトがありません: Daihon/examples/sample-project"; exit 77; }

mkdir -p "$ROOT/.tmp"
WORK="$(mktemp -d "$ROOT/.tmp/verify-recheck-s1c1.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

fail() { echo "落ちた: $*"; echo "----- kantoku fix の出力 -----"; cat "$WORK/out.txt" 2>/dev/null; exit 1; }

PROJ="$WORK/try-recheck"
cp -R "$EXAMPLE" "$PROJ" || exit 77
cd "$PROJ" || exit 77
git init -q && git add -A \
  && git -c user.name=verify -c user.email=verify@example.invalid commit -qm base || exit 77

daihon check done-notify s2-c2 --fail --reason '本文の文字が小さい' >"$WORK/check.txt" 2>&1 \
  || { cat "$WORK/check.txt"; fail "daihon check done-notify s2-c2 --fail が失敗した"; }

PATH="$SAMPLE:$PATH" kantoku fix --root . --scenario session-handoff --yes --no-model \
  --max-retries 1 --worker 'cmd:touch fixed.txt' >"$WORK/out.txt" 2>&1
rc=$?
OUT="$WORK/out.txt"

# 1. 終了コード 0
[ "$rc" -eq 0 ] || fail "kantoku fix の終了コードが 0 でない（${rc}）"

# 2. 「落ちていたチェックが通りました」のあとに、台本全体を見張り直したことが出る
pass_ln=$(grep -n '落ちていたチェックが通りました' "$OUT" | head -1 | cut -d: -f1)
[ -n "$pass_ln" ] || fail "「落ちていたチェックが通りました」が出ていない"
whole_ln=$(awk -v s="$pass_ln" 'NR>s && /台本全体/ {print NR; exit}' "$OUT")
[ -n "$whole_ln" ] || fail "「落ちていたチェックが通りました」のあとに台本全体の見張り直しが出ていない"

# 3. 最後に「merge してよい」と出る（merge の判定の行のうち最後のものが「merge してよい」で、見張り直しより後）
last_merge=$(grep -n 'merge してよい\|merge しない' "$OUT" | tail -1)
case "$last_merge" in
  *'merge してよい'*) ;;
  *) fail "最後の判定が「merge してよい」でない: ${last_merge:-（判定の行がない）}" ;;
esac
[ "${last_merge%%:*}" -gt "$whole_ln" ] || fail "「merge してよい」が台本全体の見張り直しより前に出ている"

# 出力を節に分ける: already = 前から落ちていたチェック / newly = 修正ループのあいだに落ちるようになったチェック / model = モデルが要るチェック
sect() {
  awk -v want="$1" '
    /前から落ちていた/ { cur="already" }
    /修正ループのあいだに落ちるようになった/ { cur="newly" }
    /モデルが要る/ { cur="model" }
    /merge してよい|merge しない/ { cur="" }
    cur==want { print }
  ' "$OUT"
}

# 4. 「前から落ちていたチェック」に done-notify/s2-c2 が理由「本文の文字が小さい」つきで出る
ALREADY="$(sect already)"
[ -n "$ALREADY" ] || fail "「前から落ちていたチェック」が出ていない"
echo "$ALREADY" | grep -q 'done-notify/s2-c2' || fail "「前から落ちていたチェック」に done-notify/s2-c2 がない"
echo "$ALREADY" | grep -A2 'done-notify/s2-c2' | grep -q '本文の文字が小さい' \
  || fail "done-notify/s2-c2 に理由「本文の文字が小さい」が付いていない"

# 5. 「修正ループのあいだに落ちるようになったチェック」は無し
NEWLY="$(sect newly)"
[ -n "$NEWLY" ] || fail "「修正ループのあいだに落ちるようになったチェック」が出ていない"
echo "$NEWLY" | grep -v '^[[:space:]]*$' | head -2 | grep -q '無し\|なし\|ありません\|0 *件' \
  || fail "「修正ループのあいだに落ちるようになったチェック」が無しになっていない"
echo "$NEWLY" | grep -q '[a-z0-9-]*/s[0-9]*-c[0-9]*' \
  && fail "「修正ループのあいだに落ちるようになったチェック」にチェックが出ている"

# 6. モデルが要るチェックは件数つきで別に出て、session-handoff/s1-c1 を含む
MODEL="$(sect model)"
[ -n "$MODEL" ] || fail "モデルが要るチェックが別に出ていない"
echo "$MODEL" | grep -q '[0-9]' || fail "モデルが要るチェックに件数が出ていない"
echo "$MODEL" | grep -q 'session-handoff/s1-c1' || fail "モデルが要るチェックに session-handoff/s1-c1 がない"

echo "通った: 見張り直しのあと「merge してよい」、前から落ちていた done-notify/s2-c2、新しく落ちたもの無し、モデルが要るチェックに session-handoff/s1-c1"
exit 0
