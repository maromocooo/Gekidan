#!/usr/bin/env bash
# daihon-check: readme-v021-note/s1-c6
# def-hash: sha256:1a9422c784fa7c277e8af523fa809469715cb85cf4a670a69342a6d85893eb1f
# README.ja.md の「## いまの段階」の節で、コードブロックの外の「- 」で始まらない空でない行のどれか 1 行に
# SAKKA_AGENT_CMD・最後の引数・ファイル が全部あるかを確かめる。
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
  case "${line}" in *SAKKA_AGENT_CMD*) ;; *) continue ;; esac
  case "${line}" in *最後の引数*) ;; *) continue ;; esac
  case "${line}" in *ファイル*) ;; *) continue ;; esac
  found_line=1
  break
done < "${d}/lines.txt"

if [ "${found_line}" -ne 1 ]; then
  echo "NG: ${f} の「## いまの段階」の節に、SAKKA_AGENT_CMD・最後の引数・ファイル が全部ある 1 行（箇条書きとコードブロックの外）が無い"
  exit 1
fi

echo "OK: ${f} の「## いまの段階」の節に、SAKKA_AGENT_CMD・最後の引数・ファイル が全部ある 1 行がある"
exit 0
