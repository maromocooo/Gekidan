#!/usr/bin/env bash
# daihon-check: skill-ask-example/s2-c1
# def-hash: sha256:88a6336e9f3a7e22626ab216827a725a71862cf3b74fbb8fe44c38677df44631
# sakka prompt の出力にスキルの文（8 章と 4.1 の行）がそのまま入り、
# sakka install で入れたスキルのファイルが Sakka/skills/sakka と同じか確かめる。
set -u

ROOT="$(pwd)"
f="${ROOT}/Sakka/skills/sakka/SKILL.md"
q="${ROOT}/Sakka/skills/sakka/reference/questions.md"
sakka_bin="${ROOT}/.tools/bin/sakka"

if [ ! -x "${sakka_bin}" ]; then
  echo "NG: .tools/bin/sakka が無い（この環境では実行できない）"
  exit 77
fi
if [ ! -f "${f}" ] || [ ! -f "${q}" ]; then
  echo "NG: Sakka/skills/sakka の SKILL.md か reference/questions.md が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
W="${d}/try-skill-ask"
mkdir -p "${W}/app"

# 見出し（prefix で始まる行）から、次の "### " か "## " 見出しの前までを取り出す（s1-c1 と同じ）
section() {
  awk -v p="$1" '
    started && (/^### / || /^## /) { exit }
    index($0, p) == 1 { started = 1; print; next }
    started { print }
  ' "${f}"
}
section "## 8." > "${d}/s8.txt"
section "### 4.1" > "${d}/s41.txt"

grep -F '選択肢' "${d}/s8.txt" | grep -F '例' | grep -E '出せない|無い|ない' > "${d}/l8.txt" || true
grep -F 'ペルソナ' "${d}/s41.txt" | grep -F '案' | grep -F '承認' > "${d}/l41.txt" || true

rc=0
if [ ! -s "${d}/l8.txt" ]; then
  echo "NG: SKILL.md の 8 章に「選択肢」と「例」と（「出せない」「無い」「ない」のどれか）を含む行が無い"
  rc=1
fi
if [ ! -s "${d}/l41.txt" ]; then
  echo "NG: SKILL.md の 4.1 に「ペルソナ」と「案」と「承認」を含む行が無い"
  rc=1
fi

(
  cd "${W}/app" || exit 1
  git init -q || exit 1
  PATH="${ROOT}/.tools/bin:${PATH}" sakka prompt --root . > "${W}/prompt.txt" || exit 2
  PATH="${ROOT}/.tools/bin:${PATH}" sakka install --target claude --root . > "${d}/install.log" 2>&1 || exit 3
  exit 0
)
sub=$?
case "${sub}" in
  0) ;;
  2) echo "NG: sakka prompt --root . が失敗した"; exit 1 ;;
  3) echo "NG: sakka install --target claude --root . が失敗した: $(tr '\n' ' ' < "${d}/install.log")"; exit 1 ;;
  *) echo "NG: 作業フォルダの準備（git init）に失敗した"; exit 1 ;;
esac

while IFS= read -r line; do
  if ! grep -qF -- "${line}" "${W}/prompt.txt"; then
    echo "NG: prompt.txt に 8 章の行がそのままの文で入っていない: ${line}"
    rc=1
  fi
done < "${d}/l8.txt"
while IFS= read -r line; do
  if ! grep -qF -- "${line}" "${W}/prompt.txt"; then
    echo "NG: prompt.txt に 4.1 の行がそのままの文で入っていない: ${line}"
    rc=1
  fi
done < "${d}/l41.txt"

if ! cmp -s "${W}/app/.claude/skills/sakka/SKILL.md" "${f}"; then
  echo "NG: cmp .claude/skills/sakka/SKILL.md Sakka/skills/sakka/SKILL.md の終了コードが 0 でない"
  rc=1
fi
if ! cmp -s "${W}/app/.claude/skills/sakka/reference/questions.md" "${q}"; then
  echo "NG: cmp .claude/skills/sakka/reference/questions.md Sakka/skills/sakka/reference/questions.md の終了コードが 0 でない"
  rc=1
fi

exit "${rc}"
