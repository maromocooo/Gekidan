#!/usr/bin/env bash
# daihon-check: recheck-before-merge/s1-c1
# def-hash: sha256:d9e4356ed664e73b5833dc48e7177b8167281fec71fb31f2ed9b122f23d7e888
# 見本の台本（Daihon/examples/v2）の写しで、前から落ちたチェックを 1 つ記録してから
# session-handoff の修正ループを回し、台本全体の見張り直しと「merge してよい」を確かめる。
# モデルが要るチェックは、件数の 1 行だけで別に出て、id が並ばないことも確かめる。
set -u

ROOT="$PWD"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for c in daihon kantoku git awk grep; do
  command -v "$c" >/dev/null 2>&1 || { echo "必要な道具がない: ${c}"; exit 77; }
done
[ -d "$ROOT/Daihon/examples/v2" ] || { echo "見本の台本がない"; exit 77; }
[ -x "$ROOT/Daihon/examples/sample-project/sample-cli" ] || { echo "見本の試験台がない"; exit 77; }

WORK="$(mktemp -d "${TMPDIR:-/tmp}/recheck-s1c1.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

OUT="$WORK/out.txt"
fail() { echo "落ちた: $*"; echo "--- kantoku fix の出力 ---"; cat "$OUT" 2>/dev/null; exit 1; }

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try" || exit 77
cd "$WORK/try" || exit 77
git init -q && git add -A \
  && git -c user.name=check -c user.email=check@example.invalid commit -qm base || exit 77
daihon check done-notify s2-c2 --fail --reason '本文の文字が小さい' >/dev/null 2>&1 \
  || fail "daihon check で前からの落ちを記録できない"

SAMPLE_CLI_FULL=1 PATH="$ROOT/Daihon/examples/sample-project:$PATH" \
  kantoku fix --root . --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker 'cmd:touch fixed.txt' >"$OUT" 2>&1
rc=$?

[ "${rc}" -eq 0 ] || fail "終了コードが 0 でない（${rc}）"

# 「落ちていたチェックが通りました」のあとに、台本全体を見張り直したことが出る
pass_line=$(grep -n '落ちていたチェックが通りました' "$OUT" | head -1 | cut -d: -f1)
[ -n "${pass_line}" ] || fail "「落ちていたチェックが通りました」が出ない"
tail -n +"$((pass_line + 1))" "$OUT" | grep -q '台本全体.*見張り直' \
  || fail "「落ちていたチェックが通りました」のあとに台本全体の見張り直しが出ない"

# 最後に「merge してよい」
last=$(grep -v '^[[:space:]]*$' "$OUT" | tail -1)
case "${last}" in
  *'merge してよい'*) ;;
  *) fail "最後の行が「merge してよい」でない: ${last}" ;;
esac

# 途中経過の行（「│」で始まる行）を除いた、まとめの部分
SUMMARY="$WORK/summary.txt"
grep -v '^[[:space:]]*│' "$OUT" >"$SUMMARY"

# 指定の見出しの下（字下げされた「- 」の行）を取り出す
section() {
  awk -v h="$1" '
    index($0, h) { on = 1; next }
    on && /^[[:space:]]+- / { print; next }
    on { exit }
  ' "$SUMMARY"
}

# 「前から落ちていたチェック」に done-notify/s2-c2 が理由つきで出る
section '前から落ちていたチェック' | grep 'done-notify/s2-c2' | grep -q '本文の文字が小さい' \
  || fail "「前から落ちていたチェック」に done-notify/s2-c2（本文の文字が小さい）が出ない"

# 「修正ループのあいだに落ちるようになったチェック」は無し
grep -q '修正ループのあいだに落ちるようになったチェック[:：][[:space:]]*無し' "$SUMMARY" \
  || fail "「修正ループのあいだに落ちるようになったチェック」が無しと出ない"

# モデルが要るチェックが、件数の 1 行で別に出る
count_lines=$(grep 'モデルが要る' "$SUMMARY" | grep '[0-9]')
[ -n "${count_lines}" ] || fail "モデルが要るチェックの件数の行が出ない"

# id は並ばない: モデルが要るチェックの見出しの下に「- id」の一覧が無い
listed=$(section 'モデルが要るチェック')
[ -z "${listed}" ] || fail "モデルが要るチェックの id が一覧で並んでいる: $(echo "${listed}" | tr '\n' ' ')"

# 途中経過でモデル待ち・作り直しが要るとされた id が、まとめの部分に出ない
need_ids=$(grep '^[[:space:]]*│' "$OUT" \
  | grep -E 'モデル待ち|作り直しが要る' \
  | sed -E 's/^[[:space:]]*│[[:space:]]*([A-Za-z0-9_.-]+\/[A-Za-z0-9_-]+):.*/\1/' | sort -u)
for id in ${need_ids}; do
  if grep -qF "${id}" "$SUMMARY"; then
    fail "モデルが要るチェックの id（${id}）がまとめに出ている"
  fi
done

echo "通った: 全体の見張り直しのあと merge してよい（前からの落ち done-notify/s2-c2、新しい落ちは無し、モデルが要るチェックは件数だけ）"
exit 0
