#!/usr/bin/env bash
# daihon-check: browser-view/s1-c18
# def-hash: sha256:44b0e34281e1de0183606157822e388e5af8974490c468be06c447e62f7e9f2d
# daihon spec の 15.6・11.7・20 章と、Sakka のスキルに、チェックの補助行 title・steps・ok の決まりが書かれているか確かめる。

export PATH="$HOME/Gekidan/.tools/bin:$HOME/.cargo/bin:$PATH"

if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon が見つからないので確かめられない" >&2
  exit 77
fi

skill="Sakka/skills/sakka/SKILL.md"
if [ ! -f "${skill}" ]; then
  echo "NG: ${skill} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! daihon spec > "${d}/spec.txt" 2> "${d}/spec.err"; then
  echo "NG: daihon spec が失敗した: $(head -n 1 "${d}/spec.err")"
  exit 1
fi

# 章を切り出す
awk '/^### 15\.6 /{f=1; print; next} f && /^##+ /{exit} f{print}' "${d}/spec.txt" > "${d}/s156.txt"
awk '/^### 11\.7 /{f=1; print; next} f && /^##+ /{exit} f{print}' "${d}/spec.txt" > "${d}/s117.txt"
awk '/^## 20\. /{f=1; print; next} f && /^## /{exit} f{print}' "${d}/spec.txt" > "${d}/s20.txt"

for s in s156 s117 s20; do
  if [ ! -s "${d}/${s}.txt" ]; then
    echo "NG: 仕様に ${s} の章が見つからない"
    exit 1
  fi
done

fail=0
ng() { echo "NG: $1"; fail=1; }

# 固定文字列を含むか
has() { grep -qF -- "$2" "$1"; }
# 1 行の中に、渡した固定文字列がすべてあるか
line_has_all() {
  local f="$1"; shift
  local tmp="${d}/lha.txt" next="${d}/lha2.txt"
  cp "${f}" "${tmp}"
  local p
  for p in "$@"; do
    grep -F -- "${p}" "${tmp}" > "${next}" || true
    mv "${next}" "${tmp}"
  done
  [ -s "${tmp}" ]
}

# --- 15.6: 書き方 ---
has "${d}/s156.txt" '- title: <短い見出し>' || ng "15.6 に title の補助行の書き方（短い見出し）が無い"
line_has_all "${d}/s156.txt" '- steps:' 'すること' || ng "15.6 に steps の補助行の書き方（すること）が無い"
has "${d}/s156.txt" '- ok: <こうなれば OK>' || ng "15.6 に ok の補助行の書き方（こうなれば OK）が無い"
line_has_all "${d}/s156.txt" 'steps:' '3 手まで' || ng "15.6 に steps が 3 手までであることが無い"

# --- 15.6: steps・ok は人の確認にだけ ---
line_has_all "${d}/s156.txt" 'steps:' 'ok:' '人の確認' 'にだけ書ける' || ng "15.6 に steps・ok は人の確認にだけ書けることが無い"

# --- 15.6: title はハッシュに入らない、人の確認の steps・ok は入る ---
line_has_all "${d}/s156.txt" 'title:' 'ハッシュ' '入らない' || ng "15.6 に title が定義のハッシュに入らないことが無い"
line_has_all "${d}/s156.txt" '人の確認' 'steps:' 'ok:' 'ハッシュ' '入る' || ng "15.6 に人の確認の steps・ok が定義のハッシュに入ることが無い"

# --- 11.7: 正準文字列 ---
line_has_all "${d}/s117.txt" 'steps:' 'ok:' '人の確認のときだけ' || ng "11.7 に steps・ok を書いた人の確認のときだけ正準文字列に行が足されることが無い"
line_has_all "${d}/s117.txt" '書いていないチェックのハッシュは変わらない' || ng "11.7 に書いていないチェックのハッシュは変わらないことが無い"

# --- 20 章: 警告とエラー ---
line_has_all "${d}/s20.txt" '警告' '見出し' 'manual' || line_has_all "${d}/s20.txt" '警告' '見出し' '人の確認' \
  || ng "20 章に見出しの無い人の確認の警告が無い"
line_has_all "${d}/s20.txt" 'エラー' '自動の確認' 'steps:' 'ok:' || ng "20 章に自動の確認に steps・ok を書いたときのエラーが無い"

# --- Sakka のスキル ---
line_has_all "${skill}" '人の確認' '3 つとも書く' || ng "Sakka のスキルに、人の確認には title・steps・ok の 3 つとも書く決まりが無い"
line_has_all "${skill}" '自動の確認' '`title` だけ' || ng "Sakka のスキルに、自動の確認には見出しだけを書く決まりが無い"
if ! line_has_all "${skill}" '自動の確認' '`title` だけ' '任意' && ! line_has_all "${skill}" '自動の確認' '`title` だけ' '書かなくてもよい'; then
  ng "Sakka のスキルに、自動の確認の見出しは任意であることが無い"
fi
line_has_all "${skill}" '自動の確認' '`steps`・`ok` は書かない' || ng "Sakka のスキルに、自動の確認には steps・ok を書かない決まりが無い"

exit "${fail}"
