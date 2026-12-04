#!/usr/bin/env bash
# daihon-check: license-dual/s2-c2
# def-hash: sha256:12117bc3bd5b4b2c09ee0e8466de924e8e88e37b49ec68e4bf8ce96a70204b1c
# リポジトリのルートで Kantoku/package.json を JSON として読み、
# 一番上の license の値が "MIT OR Apache-2.0" であることを確かめる。
set -u

f="Kantoku/package.json"
want="MIT OR Apache-2.0"

if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

if command -v jq >/dev/null 2>&1; then
  if ! jq -e . "${f}" >/dev/null 2>&1; then
    echo "NG: ${f} を JSON として読めない"
    exit 1
  fi
  got="$(jq -r 'if (type == "object") and has("license") and ((.license | type) == "string") then .license else "(license の文字列が無い)" end' "${f}")"
elif command -v python3 >/dev/null 2>&1; then
  got="$(python3 -I -c '
import json, sys
try:
    with open(sys.argv[1], encoding="utf-8") as fh:
        d = json.load(fh)
except Exception:
    print("(JSON として読めない)")
    sys.exit(0)
v = d.get("license") if isinstance(d, dict) else None
print(v if isinstance(v, str) else "(license の文字列が無い)")
' "${f}")"
else
  echo "SKIP: jq も python3 も無いので JSON を読めない"
  exit 77
fi

if [ "${got}" = "${want}" ]; then
  echo "OK: ${f} の license は「${want}」"
  exit 0
fi

echo "NG: ${f} の一番上の license が「${want}」ではない（実際: ${got}）"
exit 1
