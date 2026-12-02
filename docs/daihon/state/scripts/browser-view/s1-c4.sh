#!/usr/bin/env bash
# daihon-check: browser-view/s1-c4
# def-hash: sha256:305bd49206bfbff4a93ea29de60a60e352dd7ccd7754332e3ee9d663f827d4f5
# 確かめること: `daihon view --help` に --out・--serve・--port（既定 8787）・
#   --since（省くと前回ページを見た時点と比べる）・--visit-gap（既定 30 分）の説明が出る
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

# オプションの説明のかたまり（そのオプションの行から、次のオプションの行の手前まで）を取り出す
block() {
  awk -v opt="$1" '
    found && /^[[:space:]]*-/ { exit }
    $0 ~ /^[[:space:]]*-/ && index($0, opt) { found = 1 }
    found { print }
  ' "$tmp/help.txt"
}

fail=0
for opt in --out --serve --port --since --visit-gap; do
  b="$(block "$opt")"
  # オプション名の行しか無い（説明の文が無い）ものも落とす
  desc="$(printf '%s\n' "$b" | sed "s/^[[:space:]]*\(-[a-zA-Z], \)\{0,1\}$opt\([ =][^ ]*\)\{0,1\}//" | tr -d '[:space:]')"
  if [ -z "$b" ] || [ -z "$desc" ]; then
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
      # 省いたときに「前回ページを見た時点」と比べる旨
      if ! printf '%s\n' "$b" | grep -q '省' || ! printf '%s\n' "$b" | grep -q '前回'; then
        echo "FAIL: --since の説明に「省くと前回ページを見た時点と比べる」旨が無い" >&2
        fail=1
      fi
      ;;
    --visit-gap)
      # 既定 30 分（「30 分」「30分」「30m」「30min」のどれか）
      if ! printf '%s\n' "$b" | grep -Eqi '30 ?(分|m\b|min)'; then
        echo "FAIL: --visit-gap の説明に既定 30 分が無い" >&2
        fail=1
      fi
      ;;
  esac
done

exit "$fail"
