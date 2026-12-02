#!/usr/bin/env bash
# daihon-check: browser-view/s1-c4
# def-hash: sha256:f94d2e8f5cad0f5e87f9bdf43f8a80bff6ce503e8758e4750431541a0f42ed9f
# 確かめること: `daihon view --help` に --out・--serve・--port（既定 8787）・--since（省くと HEAD と比べる）の説明が出る
set -u

export PATH="$PWD/.tools/bin:$HOME/Gekidan/.tools/bin:$HOME/.cargo/bin:$PATH"
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからない" >&2
  exit 77
fi

tmp="$(mktemp -d "${TMPDIR:-/tmp}/s1-c4.XXXXXX")"
trap 'rm -rf "$tmp"' EXIT

daihon view --help >"$tmp/help.txt" 2>&1
rc=$?
cat "$tmp/help.txt"
if [ "$rc" -ne 0 ]; then
  echo "FAIL: daihon view --help の終了コードが $rc" >&2
  exit 1
fi

# オプションの説明のかたまり（その行から、次のオプションの行の手前まで）を取り出す
block() {
  awk -v opt="$1" '
    found && /^[[:space:]]*-/ { exit }
    index($0, opt) && $0 ~ /^[[:space:]]*-/ { found = 1 }
    found { print }
  ' "$tmp/help.txt"
}

fail=0
for opt in --out --serve --port --since; do
  b="$(block "$opt")"
  if [ -z "$b" ]; then
    echo "FAIL: $opt の説明が無い" >&2
    fail=1
    continue
  fi
  case "$opt" in
    --port)
      if ! printf '%s\n' "$b" | grep -q '8787'; then
        echo "FAIL: --port の説明に既定 8787 が無い" >&2
        fail=1
      fi
      ;;
    --since)
      if ! printf '%s\n' "$b" | grep -q 'HEAD'; then
        echo "FAIL: --since の説明に「省くと HEAD と比べる」旨が無い" >&2
        fail=1
      fi
      ;;
  esac
done

exit "$fail"
