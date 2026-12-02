#!/usr/bin/env bash
# daihon-check: browser-view/s1-c3
# def-hash: sha256:812a0cac09c47c91d9f3bf44f1ac9d6e8ca09a7b225210b222feb6801435d8a1
#
# s1-c1 と同じ下ごしらえ（Daihon/examples/v2 を一時ディレクトリに写して git に 1 回コミットし、
# `daihon view --out view.html`）をしてから、
# `grep -Eci 'https?://|<form|<button' view.html` を打ち、`0` と出るかを確かめる。
# 終了コード: 0 = 通った / 77 = この環境では実行できない / それ以外 = 落ちた
set -u

ROOT="$(pwd)"
export PATH="$ROOT/.tools/bin:$HOME/.cargo/bin:$PATH"

for cmd in git daihon grep; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "SKIP: $cmd が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "$ROOT/Daihon/examples/v2" ]; then
  echo "SKIP: Daihon/examples/v2 が無い" >&2
  exit 77
fi

WORK="$(mktemp -d "${TMPDIR:-/tmp}/kantoku-s1-c3.XXXXXX")" || exit 77
cleanup() { rm -rf "$WORK"; }
trap cleanup EXIT

cp -R "$ROOT/Daihon/examples/v2" "$WORK/try-view" || { echo "FAIL: 例のコピーに失敗" >&2; exit 1; }
cd "$WORK/try-view" || exit 1

(
  git init -q &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid add -A &&
  git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base &&
  daihon view --out view.html
)
rc=$?
if [ "$rc" -ne 0 ]; then
  echo "FAIL: 下ごしらえ（daihon view --out view.html）の終了コードが ${rc}" >&2
  exit 1
fi
if [ ! -f view.html ]; then
  echo "FAIL: view.html が作られていない" >&2
  exit 1
fi

# 一致が 0 件のとき grep -c は終了コード 1 を返すので、終了コードではなく出力を見る。
out="$(grep -Eci 'https?://|<form|<button' view.html 2>&1)"
out_trim="$(printf '%s' "$out" | tr -d '[:space:]')"
if [ "$out_trim" != "0" ]; then
  echo "FAIL: grep の出力が「${out}」（0 を期待）" >&2
  exit 1
fi

echo "OK: grep -Eci 'https?://|<form|<button' view.html が 0 を出した"
exit 0
