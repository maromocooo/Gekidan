#!/usr/bin/env bash
# daihon-check: sakka-agent-mark/s3-c2
# def-hash: sha256:552823c59af49a4a280ee5d600f23729c204c91330731f8c2570c125502d44e6
# SKILL.md の 1 章と 7 章の 4 に「自分の端末」があるかを確かめる
set -u

f="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 見出し "## <num>." で始まる節を取り出す（次の "## " 見出しの手前まで）
extract() {
  awk -v pfx="## $1." '
    /^## / { insec = (index($0, pfx) == 1) ; if (insec) next }
    insec { print }
  ' "${f}"
}

extract 1 > "${d}/sec1.txt"
extract 7 > "${d}/sec7.txt"

if [ ! -s "${d}/sec1.txt" ]; then
  echo "NG: ## 1. で始まる見出しの節が見つからない"
  exit 1
fi
if [ ! -s "${d}/sec7.txt" ]; then
  echo "NG: ## 7. で始まる見出しの節が見つからない"
  exit 1
fi

grep -F 'daihon approve persona <id>' "${d}/sec1.txt" > "${d}/l1.txt" || true
if [ ! -s "${d}/l1.txt" ]; then
  echo "NG: 1 章に daihon approve persona <id> を含む行が無い"
  exit 1
fi
if ! grep -qF '自分の端末' "${d}/l1.txt"; then
  echo "NG: 1 章の daihon approve persona <id> を含む行に「自分の端末」が無い"
  exit 1
fi

grep -E '^4\.' "${d}/sec7.txt" > "${d}/l7.txt" || true
if [ ! -s "${d}/l7.txt" ]; then
  echo "NG: 7 章に 4. で始まる行が無い"
  exit 1
fi
if ! grep -qF '自分の端末' "${d}/l7.txt"; then
  echo "NG: 7 章の 4. で始まる行に「自分の端末」が無い"
  exit 1
fi

exit 0
