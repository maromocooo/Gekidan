#!/usr/bin/env bash
# daihon-check: browser-view/s2-c5
# def-hash: sha256:a4bd9e70d39917119799d89dfe6716220e3d3296c866f4d19584294f93c6c9a0
#
# s1-c1 の下ごしらえと、s2-c1・s2-c3・s2-c2・s2-c4 の操作を台本の定義どおりに踏んでから、
# s2-c5 の操作（textutil で view4.txt を作り、view4.html を grep）を行う。
# 確かめること: grep が 0 と出る。view4.txt の「あなたがやること」の判断に、落ちた done-notify の s2-c2 が
# 理由「本文の字が小さい」つきで、`daihon check done-notify s2-c2 --pass` の打ち方と
# 「作り直しを頼むときは `daihon view --serve` のページで」の 1 行とともに出る。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for cmd in git textutil daihon perl shasum diff find grep awk; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "SKIP: $cmd が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "$ROOT/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c5.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

G() { git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false "$@"; }

# 下ごしらえ（s1-c1）
(
  git init -q &&
  G add -A &&
  G commit -qm base &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
) >/dev/null
rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL: 下ごしらえ（s1-c1）の終了コードが ${rc}" >&2; exit 1; }

# 下ごしらえ（s2-c1。commit はしない）
(
  sleep 3 &&
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' &&
  daihon view --out view.html --visit-gap 2s &&
  textutil -convert txt -stdout view.html > view.txt
) >/dev/null
rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL: 下ごしらえ（s2-c1）の終了コードが ${rc}" >&2; exit 1; }

# 下ごしらえ（s2-c3）
(
  daihon view --out view2.html --visit-gap 2s &&
  textutil -convert txt -stdout view2.html > view2.txt
) >/dev/null
rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL: 下ごしらえ（s2-c3）の終了コードが ${rc}" >&2; exit 1; }

# 下ごしらえ（s2-c2）
(
  sleep 3 &&
  daihon view --out view3.html --visit-gap 2s &&
  daihon view --since HEAD --out since.html &&
  textutil -convert txt -stdout view3.html > view3.txt &&
  textutil -convert txt -stdout since.html > since.txt
) >/dev/null
rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL: 下ごしらえ（s2-c2）の終了コードが ${rc}" >&2; exit 1; }

# 下ごしらえ（s2-c4）
(
  (cd daihon && find . -type f -exec shasum {} + | sort) > before.txt &&
  daihon view --out view4.html &&
  (cd daihon && find . -type f -exec shasum {} + | sort) > after.txt
) >/dev/null
rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL: 下ごしらえ（s2-c4）の終了コードが ${rc}" >&2; exit 1; }

# s2-c5 の操作
textutil -convert txt -stdout view4.html > view4.txt
rc=$?
[ "$rc" -eq 0 ] || { echo "FAIL: textutil -convert txt view4.html の終了コードが ${rc}" >&2; exit 1; }
grep_out="$(grep -Eci '<button[^>]*>[^<]*(作り直しを頼む|あとで)' view4.html)"

fail=0

if [ "$grep_out" = "0" ]; then
  echo "OK: grep が 0 と出る（作り直しを頼む・あとで のボタンが無い）"
else
  echo "FAIL: grep が「${grep_out}」と出た（0 ではない）" >&2
  fail=1
fi

# 「あなたがやること」の欄（次の「前回見たときからの変更」の見出しまで）を取り出す
todo="$(awk '
  /^[[:space:]]*あなたがやること/ { on = 1 }
  on && /^[[:space:]]*前回見たときからの変更/ { exit }
  on { print }
' view4.txt)"
if [ -z "$todo" ]; then
  echo "FAIL: view4.txt に「あなたがやること」の欄が見つからない" >&2
  exit 1
fi

# その中から、done-notify の s2-c2 を指す判断の項目を取り出す
# （「判断」で始まる行から、次の「判断」「承認」「人の確認」で始まる行の前まで）
item="$(printf '%s\n' "$todo" | awk '
  function flush() { if (blk != "" && hit && isjudge) { print blk; found = 1; exit } }
  /^[[:space:]]*(判断|承認|人の確認)/ { flush(); blk = ""; hit = 0; isjudge = ($0 ~ /^[[:space:]]*判断/) }
  { blk = blk $0 "\n"; t = $0; gsub(/[[:space:]]/, "", t); if (t ~ /done-notify/ && t ~ /s2-c2/) hit = 1 }
  END { if (!found) flush() }
')"
if [ -z "$item" ]; then
  echo "FAIL: 「あなたがやること」の判断に、done-notify の s2-c2 の項目が無い" >&2
  printf '%s\n' "$todo" | head -40 >&2
  exit 1
fi
echo "OK: 「あなたがやること」の判断に done-notify の s2-c2 が出る"

flat="$(printf '%s' "$item" | tr -d '[:space:]')"
check() {
  local label="$1" pat="$2"
  case "$flat" in
    *"$pat"*) echo "OK: その判断に ${label} が出る" ;;
    *) echo "FAIL: その判断に ${label} が出ていない" >&2; fail=1 ;;
  esac
}
check "理由「本文の字が小さい」" "本文の字が小さい"
check "\`daihon check done-notify s2-c2 --pass\` の打ち方" "daihoncheckdone-notifys2-c2--pass"
check "「作り直しを頼むときは \`daihon view --serve\` のページで」の 1 行" "作り直しを頼むときはdaihonview--serveのページで"

if [ "$fail" -ne 0 ]; then
  echo "--- 判断の項目 ---" >&2
  printf '%s' "$item" >&2
fi
exit "$fail"
