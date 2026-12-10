#!/usr/bin/env bash
# daihon-check: readme-v021-note/s1-c4
# def-hash: sha256:003769bca530f424b4fdd0d2a5ce1b04db996d2991c6d03a83e4e5a2e723846c
# README.ja.md の「## いまの段階」の節で、コードブロックの外の「- 」で始まらない空でない行のどれか 1 行に
# v0.2.0・v0.2.1・Sakka・Linux・エージェント が全部あるかを確かめる。
set -u
export LC_ALL=C

f="README.ja.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 節の行を取り出す（見出しの次の行から、次の「## 」見出しの手前まで）
awk '
  found == 0 && /^## いまの段階[ \t]*$/ { found = 1; next }
  found == 1 && /^## / { exit }
  found == 1 { print }
  END { if (found == 0) exit 3 }
' "${f}" > "${d}/section.txt"
rc=$?
if [ "${rc}" -ne 0 ]; then
  echo "NG: ${f} に「## いまの段階」の見出しが無い"
  exit 1
fi

# コードブロックの外で、「- 」で始まらない空でない行を集める
awk '
  /^[ \t]*(```|~~~)/ { inblock = !inblock; next }
  inblock { next }
  /^[ \t]*$/ { next }
  /^- / { next }
  { print }
' "${d}/section.txt" > "${d}/lines.txt"

found_line=0
while IFS= read -r line || [ -n "${line}" ]; do
  case "${line}" in *v0.2.0*) ;; *) continue ;; esac
  case "${line}" in *v0.2.1*) ;; *) continue ;; esac
  case "${line}" in *Sakka*) ;; *) continue ;; esac
  case "${line}" in *Linux*) ;; *) continue ;; esac
  case "${line}" in *エージェント*) ;; *) continue ;; esac
  found_line=1
  break
done < "${d}/lines.txt"

if [ "${found_line}" -ne 1 ]; then
  echo "NG: ${f} の「## いまの段階」の節に、v0.2.0・v0.2.1・Sakka・Linux・エージェント が全部ある 1 行（箇条書きとコードブロックの外）が無い"
  exit 1
fi

echo "OK: ${f} の「## いまの段階」の節に、v0.2.0・v0.2.1・Sakka・Linux・エージェント が全部ある 1 行がある"
exit 0
