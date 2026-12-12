#!/usr/bin/env bash
# daihon-check: kantoku-prompt-not-arg/s3-c1
# def-hash: sha256:3f947b01a0808b5f4892f7f021e2c901dd7d5cb2251f250f5d09e2323efa0a3b
# README（英語と日本語）に、組み込みのエージェントへの頼みを標準入力で渡すこと、
# agy は 1 行の JSON（stream-json）に包むこと、codex と agy は本物の CLI で確かめていないことが書いてあり、
# 英語の README のコードブロックの外にひらがな・カタカナが無いことを確かめる。
set -u

en="Kantoku/README.md"
ja="Kantoku/README.ja.md"
for f in "${en}" "${ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない" >&2
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
ng() { echo "NG: $1"; fail=1; }

# --- 英語の README ---
# 組み込みのエージェント（claude・codex・agy）への頼みは引数で渡さず、stdin / standard input で渡す
if ! grep -iE 'claude' "${en}" | grep -iE 'codex' | grep -iE 'agy' \
     | grep -iE 'not (be )?(passed|given|put) as (an |a )?argument|not (passed|given) (in|on|via) (an |the )?argument|instead of (an |as an )?argument' \
     | grep -qiE 'stdin|standard input'; then
  ng "英語の README に、claude・codex・agy への頼みを引数で渡さず stdin / standard input で渡すことが書いていない"
fi
# agy は 1 行の JSON に包む（stream-json の語）
if ! grep -E 'agy' "${en}" | grep -E 'stream-json' \
     | grep -qiE '(single|one)[- ]line JSON|one NDJSON line|NDJSON'; then
  ng "英語の README に、agy では頼みを 1 行の JSON（stream-json）に包むことが書いていない"
fi
# codex と agy の起動は本物の CLI で確かめていない
if ! grep -iE 'codex' "${en}" | grep -iE 'agy' \
     | grep -iE 'not (been )?(yet )?(verified|tested|checked)|unverified|untested' \
     | grep -qiE 'real|actual'; then
  ng "英語の README に、codex と agy の起動は本物の CLI で確かめていないことが書いていない"
fi

# --- 日本語の README ---
if ! grep -E 'claude' "${ja}" | grep -E 'codex' | grep -E 'agy' \
     | grep -E '引数で渡さ(ず|ない)|引数に載せ(ず|ない)' \
     | grep -qE '標準入力'; then
  ng "日本語の README に、claude・codex・agy への頼みを引数で渡さず標準入力で渡すことが書いていない"
fi
if ! grep -E 'agy' "${ja}" | grep -E 'stream-json' \
     | grep -qE '1 ?行の JSON|NDJSON'; then
  ng "日本語の README に、agy では頼みを 1 行の JSON（stream-json）に包むことが書いていない"
fi
if ! grep -E 'codex' "${ja}" | grep -E 'agy' \
     | grep -E '確かめていない|確かめてい?ません|未確認' \
     | grep -qE '本物'; then
  ng "日本語の README に、codex と agy の起動は本物の CLI で確かめていないことが書いていない"
fi

# --- 英語の README のコードブロックの外にひらがな・カタカナが無い ---
awk '/^[[:space:]]*```/ { inb = !inb; next } !inb' "${en}" > "${d}/outside.md"
perl -CSD -ne 'print "$.:$_" if /[\x{3040}-\x{30FF}]/' "${d}/outside.md" > "${d}/kana.txt"
if [ -s "${d}/kana.txt" ]; then
  n="$(wc -l < "${d}/kana.txt" | tr -d ' ')"
  first="$(head -n 1 "${d}/kana.txt" | cut -c1-80)"
  ng "英語の README のコードブロックの外に、ひらがなかカタカナを含む行が ${n} 行ある（最初: ${first}）"
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 両方の README に標準入力での渡し方・agy の stream-json の 1 行の JSON・codex と agy が本物で未確認であることが書いてあり、英語の README のコードブロックの外にかなが無い"
exit 0
