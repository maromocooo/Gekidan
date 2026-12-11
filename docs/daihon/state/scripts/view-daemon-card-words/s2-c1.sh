#!/usr/bin/env bash
# daihon-check: view-daemon-card-words/s2-c1
# def-hash: sha256:ad7bfbbd125a3d163905892f76b9d774565614f49df5f01a26d98e793815af27
# 18.5 の見出しから次の ### の見出しまでに kantoku_auto_fix_decision があり、
# 同じ段落（空行で区切られたまとまり）に branch と 判断待ち があるかを確かめる。
set -u

f="Daihon/docs/scenario-format.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 18.5 の範囲を切り出す
awk '
  /^### 18\.5/ { inside = 1; print; next }
  inside && /^### / { exit }
  inside { print }
' "${f}" > "${d}/sec.md"

if [ ! -s "${d}/sec.md" ]; then
  echo "NG: ${f} に「### 18.5」の見出しが無い"
  exit 1
fi

if ! grep -q 'kantoku_auto_fix_decision' "${d}/sec.md"; then
  echo "NG: 18.5 の範囲に kantoku_auto_fix_decision が無い"
  exit 1
fi

# 段落ごとに、kantoku_auto_fix_decision・branch・判断待ち が揃うものがあるか
k1="kantoku_auto_fix_decision"
k2="branch"
k3="判断待ち"
found="$(awk -v k1="${k1}" -v k2="${k2}" -v k3="${k3}" '
  function chk() {
    if (para != "" && index(para, k1) && index(para, k2) && index(para, k3)) ok = 1
    para = ""
  }
  /^[ \t]*$/ { chk(); next }
  { para = para "\n" $0 }
  END { chk(); print (ok ? "yes" : "no") }
' "${d}/sec.md")"

if [ "${found}" != "yes" ]; then
  echo "NG: 18.5 の kantoku_auto_fix_decision と同じ段落に branch と 判断待ち が揃っていない"
  exit 1
fi

exit 0
