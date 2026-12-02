#!/usr/bin/env bash
# daihon-check: browser-view/s2-c4
# def-hash: sha256:d1549f445df4e2ef81732b61205ccc6fa76d37f652ccfb9605f665059304e8f9
#
# s1-c1 の下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html`）と、s2-c1・s2-c3・s2-c2 の操作を台本の定義どおりに踏んでから、
# s2-c4 の操作（台本ディレクトリの shasum を控え → `daihon view --out view4.html` → もう一度控えて diff → ls -A .daihon）を行う。
# 確かめること: diff が何も出さない（ページを出しても台本ディレクトリは変わらない）、
# `.daihon` の下に見た時点の記録がある（`.daihon` が在り、中に何か置かれている）。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for cmd in git textutil daihon perl shasum diff find; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "SKIP: $cmd が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "$ROOT/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s2-c4.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

G="git -c user.name=kantoku -c user.email=kantoku@example.invalid -c commit.gpgsign=false"

# 下ごしらえ（s1-c1）
(
  git init -q &&
  $G add -A &&
  $G commit -qm base &&
  daihon view --out view.html &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s1-c1 の daihon view --out view.html と textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c1 の操作。台本の定義どおり。commit はしない）
(
  sleep 3 &&
  perl -pi -e 's/^## 見送り/- \x60session-rename\x60 [P3] \@solo-dev: セッションの名前を後から変える\n\n## 見送り/' daihon/scenarios.md &&
  perl -pi -e 's/一覧で確かめる/一覧で名前を確かめる/' daihon/scenarios.md &&
  perl -0pi -e 's/- \x60session-archive\x60.*?\n  - after: session-start\n//s; s/(## 見送り\n)/$1- \x60session-archive\x60 [P3] \@solo-dev: 終わったセッションを片づける\n  - reason: 片づけるほどセッションを溜める人がいない\n/' daihon/scenarios.md &&
  daihon check done-notify s2-c2 --fail --reason '本文の字が小さい' &&
  daihon view --out view.html --visit-gap 2s &&
  textutil -convert txt -stdout view.html > view.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c1 の perl・daihon check・daihon view --visit-gap 2s・textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c3 の操作）
(
  daihon view --out view2.html --visit-gap 2s &&
  textutil -convert txt -stdout view2.html > view2.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c3 の daihon view --out view2.html --visit-gap 2s と textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# 下ごしらえ（s2-c2 の操作）
(
  sleep 3 &&
  daihon view --out view3.html --visit-gap 2s &&
  daihon view --since HEAD --out since.html &&
  textutil -convert txt -stdout view3.html > view3.txt &&
  textutil -convert txt -stdout since.html > since.txt
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（s2-c2 の daihon view --visit-gap 2s・daihon view --since HEAD・textutil）の終了コードが ${rc}" >&2
  exit 1
fi

# s2-c4 の操作（台本の定義どおり。diff の出力と ls -A .daihon の出力を別に受け取る）
(cd daihon && find . -type f -exec shasum {} + | sort) > before.txt
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 台本ディレクトリの shasum（前）を取れない（終了コード ${rc}）" >&2
  exit 1
fi
daihon view --out view4.html
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: daihon view --out view4.html の終了コードが ${rc}" >&2
  exit 1
fi
(cd daihon && find . -type f -exec shasum {} + | sort) > after.txt
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 台本ディレクトリの shasum（後）を取れない（終了コード ${rc}）" >&2
  exit 1
fi

fail=0

diff_out="$(diff before.txt after.txt)"
diff_rc=$?
if [ "$diff_rc" -eq 0 ] && [ -z "$diff_out" ]; then
  echo "OK: diff が何も出さない（ページを出しても台本ディレクトリは変わらない）"
else
  echo "FAIL: ページを出す前後で台本ディレクトリが変わった（diff の終了コード ${diff_rc}）:" >&2
  printf '%s\n' "$diff_out" | head -20 >&2
  fail=1
fi

if [ ! -d .daihon ]; then
  echo "FAIL: .daihon が無く、見た時点の記録が無い" >&2
  fail=1
else
  ls_out="$(ls -A .daihon)"
  if [ -z "$ls_out" ]; then
    echo "FAIL: .daihon が空で、見た時点の記録が無い" >&2
    fail=1
  elif [ -z "$(find .daihon -type f -size +0c -print -quit)" ]; then
    echo "FAIL: .daihon の下に中身のあるファイルが無く、見た時点の記録が無い（ls -A: $(printf '%s' "$ls_out" | tr '\n' ' ')）" >&2
    fail=1
  else
    echo "OK: .daihon の下に見た時点の記録がある（ls -A: $(printf '%s' "$ls_out" | tr '\n' ' ')）"
  fi
fi

exit "$fail"
