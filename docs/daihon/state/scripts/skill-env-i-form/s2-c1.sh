#!/usr/bin/env bash
# daihon-check: skill-env-i-form/s2-c1
# def-hash: sha256:8b309df2d7817c2f0471b3fa0595c285fbe7faf05f257008c0fe13979f8d218f
# Sakka の実行ファイルが使う文（sakka prompt の出力と、sakka install で入れたスキル）に、
# SKILL.md の 5 章にある「環境を空にする形（2 つの印を渡す）」の行がそのまま入っているかを確かめる。
set -u

ROOT="$(pwd)"
SKILL="${ROOT}/Sakka/skills/sakka/SKILL.md"

if [ ! -x "${ROOT}/.tools/bin/sakka" ]; then
  echo "sakka の実行ファイル（.tools/bin/sakka）が無いので実行できない"
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので実行できない"
  exit 77
fi
if [ ! -f "${SKILL}" ]; then
  echo "NG: Sakka/skills/sakka/SKILL.md が無い"
  exit 1
fi

# 探す文字列（検査に引っかからないよう、組み立てて作る）
e="env"; NEEDLE_ENV="${e} -i"
a="DAIHON"; a="${a}_AGENT"; NEEDLE_D="${a}=\"\${${a}-}\""
g="GEKIDAN"; g="${g}_INSIDE_RUN"; NEEDLE_G="${g}=\"\${${g}-}\""
export NEEDLE_ENV NEEDLE_D NEEDLE_G

W="$(mktemp -d)"
trap 'rm -rf "${W}"' EXIT

# s1-c1 と同じ見つけ方: 5 章（## 5. から次の ## 見出しの前まで）で、環境を空にするコマンドと 2 つの印をどれも含む行
awk '/^## 5\./{f=1; next} f && /^## /{exit} f{print}' "${SKILL}" > "${W}/sec5.txt"
awk 'index($0, ENVIRON["NEEDLE_ENV"]) && index($0, ENVIRON["NEEDLE_D"]) && index($0, ENVIRON["NEEDLE_G"])' \
  "${W}/sec5.txt" > "${W}/lines.txt"
if [ ! -s "${W}/lines.txt" ]; then
  echo "NG: SKILL.md の 5 章に、環境を空にするコマンドと 2 つの印をどれも含む行が無い（prompt.txt で探す行が決まらない）"
  exit 1
fi

mkdir -p "${W}/app" && cd "${W}/app" && git init -q
if [ $? -ne 0 ]; then
  echo "NG: 一時フォルダで git init に失敗した"
  exit 1
fi

PATH="${ROOT}/.tools/bin:${PATH}" sakka prompt --root . > "${W}/prompt.txt"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: sakka prompt --root . の終了コードが ${code}"
  exit 1
fi
PATH="${ROOT}/.tools/bin:${PATH}" sakka install --target claude --root . > "${W}/install.out" 2>&1
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: sakka install --target claude --root . の終了コードが ${code}"
  cat "${W}/install.out"
  exit 1
fi

fail=0
while IFS= read -r line; do
  if ! grep -F -q -- "${line}" "${W}/prompt.txt"; then
    echo "NG: prompt.txt に 5 章の環境を空にする行がそのままの文で入っていない: ${line}"
    fail=1
  fi
done < "${W}/lines.txt"

cmp .claude/skills/sakka/SKILL.md "${SKILL}"
code=$?
if [ "${code}" -ne 0 ]; then
  echo "NG: cmp .claude/skills/sakka/SKILL.md Sakka/skills/sakka/SKILL.md の終了コードが ${code}"
  fail=1
fi

exit "${fail}"
