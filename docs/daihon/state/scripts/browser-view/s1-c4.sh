#!/usr/bin/env bash
# daihon-check: browser-view/s1-c4
# def-hash: sha256:df214ea80b3ec51311e022ff479c6ac8ba7e9b80cc7473e1acdaad333e079287
# daihon view --help に --out・--serve・--port（既定 8787）・--since（省くと前回ページを見た時点と比べる）・--visit-gap（既定 30 分）の説明が出るか
set -u

if ! command -v daihon >/dev/null 2>&1; then
  if [ -x "${HOME}/Gekidan/.tools/bin/daihon" ]; then
    PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
  else
    echo "NG: daihon が見つからない"
    exit 1
  fi
fi

ROOT="$(pwd)"
mkdir -p "${ROOT}/.tmp"
d="$(mktemp -d "${ROOT}/.tmp/try-view-help.XXXXXX")"
trap 'rm -rf "${d}"' EXIT

cd "${d}" || exit 1
daihon view --help > help.txt 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon view --help が終了コード ${code} で終わった"
  exit 1
fi

# オプションの説明の塊（その行から次のオプションの行の手前まで）を取り出す
block() {
  awk -v opt="$1" '
    /^[[:space:]]+(-[a-zA-Z], )?--[a-z]/ {
      inblk = 0
      line = $0
      sub(/^[[:space:]]+(-[a-zA-Z], )?/, "", line)
      split(line, a, /[ =<]/)
      if (a[1] == opt) inblk = 1
    }
    /^[^[:space:]]/ { inblk = 0 }
    inblk { print }
  ' help.txt
}

ng=0
for opt in --out --serve --port --since --visit-gap; do
  b="$(block "${opt}")"
  n="$(printf '%s\n' "${b}" | grep -c '[^[:space:]]')"
  if [ -z "${b}" ] || [ "${n}" -lt 2 ]; then
    echo "NG: ${opt} の説明が出ない"
    ng=1
  fi
done

if ! block --port | grep -Eq '(既定|default:?)[^0-9]*8787'; then
  echo "NG: --port の説明に既定 8787 が出ない"
  ng=1
fi
if ! block --since | grep -q '省くと' || ! block --since | grep -q '前回ページを見た'; then
  echo "NG: --since の説明に、省くと前回ページを見た時点と比べることが出ない"
  ng=1
fi
if ! block --visit-gap | grep -Eq '既定 ?30 ?分|default:? *30m'; then
  echo "NG: --visit-gap の説明に既定 30 分が出ない"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: daihon view --help に 5 つのオプションの説明が出た"
exit 0
