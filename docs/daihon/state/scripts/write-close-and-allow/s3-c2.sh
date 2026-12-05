#!/usr/bin/env bash
# daihon-check: write-close-and-allow/s3-c2
# def-hash: sha256:756ad6a5e0aa818aa86a0b3e5f531fe01b82d5c15294d7470c3b2c70e2e05ba3
# SKILL.md の 2 章・7 章がエージェントに打たせる daihon/sakka/kantoku のコマンド（approve・check を除く）の
# 最初の 2 語が、README（英語・日本語）のエージェント差し替えの節の両方にインラインコードとしてあるかを確かめる。
set -u

skill="Sakka/skills/sakka/SKILL.md"
readme_en="Sakka/README.md"
readme_ja="Sakka/README.ja.md"

for f in "${skill}" "${readme_en}" "${readme_ja}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 見出しの接頭辞で始まる ## 節（その下の ### を含み、次の "## " 見出しの前まで）を出す
section() {
  awk -v pfx="$2" '
    /^## / { if (inside) exit; if (index($0, pfx) == 1) { inside = 1 } }
    inside { print }
  ' "$1"
}

# フェンスの外のインラインコードを 1 行に 1 つ出す
inline_codes() {
  awk '
    /^[ \t]*```/ { fence = !fence; next }
    fence { next }
    {
      s = $0
      while (match(s, /`[^`]+`/)) {
        print substr(s, RSTART + 1, RLENGTH - 2)
        s = substr(s, RSTART + RLENGTH)
      }
    }
  '
}

{ section "${skill}" "## 2."; section "${skill}" "## 7."; } > "${d}/skill_sec.md"
if [ ! -s "${d}/skill_sec.md" ]; then
  echo "NG: ${skill} に ## 2. か ## 7. で始まる見出しの節が見つからない"
  exit 1
fi

section "${readme_en}" "## Replacing the agent" > "${d}/en_sec.md"
section "${readme_ja}" "## エージェントの差し替え" > "${d}/ja_sec.md"
if [ ! -s "${d}/en_sec.md" ]; then
  echo "NG: ${readme_en} に ## Replacing the agent の節が無い"
  exit 1
fi
if [ ! -s "${d}/ja_sec.md" ]; then
  echo "NG: ${readme_ja} に ## エージェントの差し替え の節が無い"
  exit 1
fi

inline_codes < "${d}/skill_sec.md" \
  | grep -E '^(daihon|sakka|kantoku) ' \
  | grep -v 'approve' | grep -v 'check' \
  | awk '{ print $1 " " $2 }' | sort -u > "${d}/pairs.txt"

inline_codes < "${d}/en_sec.md" > "${d}/en_codes.txt"
inline_codes < "${d}/ja_sec.md" > "${d}/ja_codes.txt"

n="$(grep -c . "${d}/pairs.txt" || true)"
if [ "${n}" -lt 1 ]; then
  echo "NG: SKILL.md の 2 章・7 章から daihon/sakka/kantoku のコマンドが 1 つも集まらない"
  exit 1
fi

# その 2 語で始まる（2 語のあとが行末か空白の）インラインコードがあるか
has_prefix() {
  awk -v p="$1" '$0 == p || index($0, p " ") == 1 { found = 1 } END { exit found ? 0 : 1 }' "$2"
}

fail=0
while IFS= read -r p; do
  [ -n "${p}" ] || continue
  if ! has_prefix "${p}" "${d}/en_codes.txt"; then
    echo "NG: ${readme_en} の Replacing the agent の節に「${p}」で始まるインラインコードが無い"
    fail=1
  fi
  if ! has_prefix "${p}" "${d}/ja_codes.txt"; then
    echo "NG: ${readme_ja} のエージェントの差し替えの節に「${p}」で始まるインラインコードが無い"
    fail=1
  fi
done < "${d}/pairs.txt"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi

echo "OK: ${n} 個（$(tr '\n' ',' < "${d}/pairs.txt" | sed 's/,$//')）がどちらの README の節にもある"
exit 0
