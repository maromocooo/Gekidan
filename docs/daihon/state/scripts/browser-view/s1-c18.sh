#!/usr/bin/env bash
# daihon-check: browser-view/s1-c18
# def-hash: sha256:0d77d9d5a3e8c9235d3aac80e84a96923fb6c14901df33071fb3de7a6051a373
# daihon spec の 15.6・11.7・20 章と Sakka のスキルに、チェックの補助行 title・steps・ok の決まりがあるかを確かめる
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"
command -v daihon >/dev/null 2>&1 || { echo "SKIP: daihon が無い"; exit 77; }
skill="${HOME}/Gekidan/Sakka/skills/sakka/SKILL.md"
[ -f "${skill}" ] || { echo "SKIP: Sakka のスキルが無い"; exit 77; }

d="$(mktemp -d)"; trap 'rm -rf "${d}"' EXIT
daihon spec > "${d}/spec.txt" 2>&1 || { echo "FAIL: daihon spec が失敗した"; exit 1; }

# 節を切り出す（見出しから次の同じ深さ以上の見出しまで）
sect() { awk -v start="$1" -v stop="$2" '
  index($0, start) == 1 { on = 1; print; next }
  on && $0 ~ stop { exit }
  on { print }' "${d}/spec.txt"; }
sect '### 15.6' '^##+ ' > "${d}/s156.txt"
sect '### 11.7' '^##+ ' > "${d}/s117.txt"
sect '## 20.' '^## ' > "${d}/s20.txt"
fail=0
ng() { echo "FAIL: $1"; fail=1; }
has() { grep -Eq -- "$2" "$1"; }

# 15.6: 補助行 title・steps・ok の書き方
for k in title steps ok; do
  has "${d}/s156.txt" "^ *(- )?\`? *(- )?${k}:|\`${k}\`|  - ${k}: " || ng "15.6 に補助行 ${k} の書き方が無い"
done
has "${d}/s156.txt" '見出し' || ng "15.6 に title（短い見出し）の説明が無い"
has "${d}/s156.txt" '3 ?手' || ng "15.6 に steps（すること 3 手まで）の説明が無い"
has "${d}/s156.txt" 'こうなれば ?OK' || ng "15.6 に ok（こうなれば OK）の説明が無い"
has "${d}/s156.txt" '(steps|ok).*(人の確認|manual)|(人の確認|manual).*(steps|ok)' || ng "15.6 に steps・ok は人の確認にだけ書けることが無い"
grep -E 'title' "${d}/s156.txt" | grep -Eq 'ハッシュ' || ng "15.6 に title が定義のハッシュに入らないことが無い"
grep -E 'steps|\bok\b' "${d}/s156.txt" | grep -Eq 'ハッシュ' || ng "15.6 に人の確認の steps・ok がハッシュに入ることが無い"

# 11.7: steps・ok を書いた人の確認のときだけ正準文字列に行が足される
has "${d}/s117.txt" 'steps' || ng "11.7 の正準文字列に steps が無い"
has "${d}/s117.txt" '\bok\b' || ng "11.7 の正準文字列に ok が無い"
grep -E 'steps|\bok\b' "${d}/s117.txt" | grep -Eq '人の確認|manual|だけ|ときだけ|書いた' || ng "11.7 に steps・ok を書いた人の確認のときだけ行が足されることが無い"
has "${d}/s117.txt" '(書いていない|ない|無い)(チェック)?.*ハッシュ.*変わらない|変わらない' || ng "11.7 に書いていないチェックのハッシュは変わらないことが無い"

# 20 章: 見出しの無い人の確認の警告、自動の確認に steps・ok を書いたときのエラー
grep -E '見出し|title' "${d}/s20.txt" | grep -E '人の確認|manual' | grep -Eq '警告' || ng "20 章に見出しの無い人の確認の警告が無い"
grep -E 'steps|\bok\b' "${d}/s20.txt" | grep -E '自動|auto' | grep -Eq 'エラー' || ng "20 章に自動の確認に steps・ok を書いたときのエラーが無い"

# Sakka のスキル: 人の確認には 3 つとも、自動の確認には見出しだけ（任意）
for k in title steps ok; do
  has "${skill}" "${k}" || ng "Sakka のスキルに ${k} が無い"
done
has "${skill}" '人の確認' || ng "Sakka のスキルに人の確認への書き方が無い"
grep -E 'title|見出し' "${skill}" | grep -Eq '自動|auto' || ng "Sakka のスキルに自動の確認には見出しだけを書く決まりが無い"

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
