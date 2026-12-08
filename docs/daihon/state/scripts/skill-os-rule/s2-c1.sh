#!/usr/bin/env bash
# daihon-check: skill-os-rule/s2-c1
# def-hash: sha256:e564f0c34cd0321c1b6b86e08710e087761f855ff2c4aad94dbfd0373025bd74
# sakka prompt の出力に、スキル 5 章の「OS に依存」と「77」を含む行がそのまま入り、
# sakka install で入れたスキルが原本と同じであることを確かめる。
set -u

ROOT="$(pwd)"
SKILL="${ROOT}/Sakka/skills/sakka/SKILL.md"
if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "NG: .tools/bin/sakka が実行できない"
  exit 1
fi
if [ ! -f "${SKILL}" ]; then
  echo "NG: Sakka/skills/sakka/SKILL.md がない"
  exit 1
fi

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

# s1-c1 で見つける行: 5 章の中で「OS に依存」と「77」をどちらも含む行
awk '
  /^## 5\./ { f = 1; next }
  f && /^## / { f = 0 }
  f && index($0, "OS に依存") > 0 && index($0, "77") > 0 { print }
' "${SKILL}" > "${W}/lines.txt"
if [ ! -s "${W}/lines.txt" ]; then
  echo "NG: SKILL.md の 5 章に「OS に依存」と「77」を含む行がない（比べる行が見つからない）"
  exit 1
fi

mkdir -p "${W}/app" && cd "${W}/app" && git init -q || { echo "NG: 一時フォルダの準備に失敗した"; exit 1; }

if ! PATH="${ROOT}/.tools/bin:${PATH}" sakka prompt --root . > "${W}/prompt.txt"; then
  echo "NG: sakka prompt が失敗した"
  exit 1
fi
if ! PATH="${ROOT}/.tools/bin:${PATH}" sakka install --target claude --root . > "${W}/install.log" 2>&1; then
  echo "NG: sakka install --target claude が失敗した"
  cat "${W}/install.log" >&2
  exit 1
fi

fail=0
while IFS= read -r line; do
  if ! grep -qF -- "${line}" "${W}/prompt.txt"; then
    echo "NG: prompt.txt に SKILL.md 5 章の行がそのままの文で入っていない: ${line}"
    fail=1
  fi
done < "${W}/lines.txt"

cmp .claude/skills/sakka/SKILL.md "${SKILL}" > /dev/null 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: cmp .claude/skills/sakka/SKILL.md と Sakka/skills/sakka/SKILL.md の終了コードが ${code}（0 でない）"
  fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK: prompt.txt に 5 章の行が入り、入れたスキルは原本と同じ"
exit 0
