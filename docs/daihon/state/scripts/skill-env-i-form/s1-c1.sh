#!/usr/bin/env bash
# daihon-check: skill-env-i-form/s1-c1
# def-hash: sha256:1846668a8c22025b9610d97cde847d0f379ab2b026c133e95826ad7a1ca0b013
# Sakka/skills/sakka/SKILL.md の「## 5.」の節に、2 つの印を渡す env -i の行と、perl と exec -c を含む行があるか確かめる。
# 探す文字列は、印を外す書き方の検査に誤って数えられないよう、部品をつないで作る。
set -u

f="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w_env="env"
w_i="-i"
p_envi="${w_env} ${w_i}"
p_agent='DAIHON_AGENT="${DAIHON_AGENT-}"'
p_inside='GEKIDAN_INSIDE_RUN="${GEKIDAN_INSIDE_RUN-}"'
p_perl="perl"
w_exec="exec"
w_c="-c"
p_execc="${w_exec} ${w_c}"

# 「## 5.」で始まる見出しから、次の「## 」見出しの前まで
awk '/^## /{p=($0 ~ /^## 5\./)} p' "${f}" > "${d}/sec.txt"

if [ ! -s "${d}/sec.txt" ]; then
  echo "NG: ${f} に「## 5.」で始まる見出しの節が無い"
  exit 1
fi

rc=0
grep -F -e "${p_envi}" "${d}/sec.txt" \
  | grep -F -e "${p_agent}" \
  | grep -F -e "${p_inside}" > "${d}/envi.txt" || true
if [ ! -s "${d}/envi.txt" ]; then
  echo "NG: 5 章の節に、「${p_envi}」と「${p_agent}」と「${p_inside}」をどれも含む行が無い"
  rc=1
fi

grep -F -e "${p_perl}" "${d}/sec.txt" | grep -F -e "${p_execc}" > "${d}/perl.txt" || true
if [ ! -s "${d}/perl.txt" ]; then
  echo "NG: 5 章の節に、「${p_perl}」と「${p_execc}」をどちらも含む行が無い"
  rc=1
fi

exit "${rc}"
