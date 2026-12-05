#!/usr/bin/env bash
# daihon-check: skill-ask-example/s1-c2
# def-hash: sha256:ee99f509c0c690aae7b94ea434a64226305565ffb944801cc82d837c3df6d5bb
# questions.md の決まりと、最初の問いの答えの例を確かめる
set -u
f="Sakka/skills/sakka/reference/questions.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi
rc=0
if ! grep '選択肢' "${f}" | grep '例' | grep -q -e '出せない' -e '無い' -e 'ない'; then
  echo "NG: 「選択肢」と「例」の両方を含み、「出せない」「無い」「ない」のどれかを含む行が無い"
  rc=1
fi
q='一言でいうと、誰が何をできるようにするものですか？'
if ! grep -qF "${q}" "${f}"; then
  echo "NG: 「${q}」を含む行が無い"
  rc=1
else
  if ! awk -v q="${q}" '
    found == 1 { if (index($0, "例") > 0) ok = 1; found = 0 }
    index($0, q) > 0 { if (index($0, "例") > 0) ok = 1; found = 1 }
    END { exit(ok ? 0 : 1) }
  ' "${f}"; then
    echo "NG: 「${q}」の行にも、すぐ次の行にも「例」が無い"
    rc=1
  fi
fi
exit "${rc}"
