#!/usr/bin/env bash
# daihon-check: quick-start/s1-c1
# def-hash: sha256:988ec32c134fd3feb2ba4c7089ef691db98e35e9dc262c8fac69bd8999ede9c2
# .gitmodules の URL と README の Quick start の節を確かめる（読むだけ。何も書かない）
set -u

fail() { echo "FAIL: ${1}" >&2; exit 1; }

[ -f .gitmodules ] || fail ".gitmodules が無い"
[ -f README.md ] || fail "README.md が無い"
cat .gitmodules

# 1. .gitmodules の url が 3 つで、どれも https://github.com/maromocooo/ で始まる
urls="$(sed -n 's/^[[:space:]]*url[[:space:]]*=[[:space:]]*//p' .gitmodules)"
n_urls="$(printf '%s\n' "${urls}" | grep -c .)"
[ "${n_urls}" -eq 3 ] || fail "url が 3 つではない (${n_urls})"
while IFS= read -r u; do
  case "${u}" in
    https://github.com/maromocooo/*) ;;
    *) fail "url が https://github.com/maromocooo/ で始まらない: ${u}" ;;
  esac
done <<< "${urls}"

# 2. Quick start の節を取り出す（次の ## 見出しまで。コードブロックの中の # は見出しと見なさない）
section="$(awk '
  /^```/ { if (p) infence = !infence }
  !infence && /^## / { if (p) exit; if ($0 ~ /^## +Quick start/) p = 1 }
  p { print }
' README.md)"
[ -n "${section}" ] || fail "README.md に Quick start の節が無い"

# 3. git と Rust が要ることが書いてある
printf '%s\n' "${section}" | grep -qiw 'git' || fail "Quick start に git が書いてない"
printf '%s\n' "${section}" | grep -qiw 'rust' || fail "Quick start に Rust が書いてない"

# 4. コードブロックは 1 つ
n_fence="$(printf '%s\n' "${section}" | grep -c '^```')"
[ "${n_fence}" -eq 2 ] || fail "コードブロックが 1 つではない（フェンスの行数 ${n_fence}）"

code="$(printf '%s\n' "${section}" | awk '/^```/{f++; next} f==1{print}')"
cmds="$(printf '%s\n' "${code}" | grep -v '^[[:space:]]*$' | grep -v '^[[:space:]]*#')"
n_cmds="$(printf '%s\n' "${cmds}" | grep -c .)"
[ "${n_cmds}" -ge 1 ] || fail "コードブロックにコマンドが無い"
[ "${n_cmds}" -le 5 ] || fail "コマンドが 5 行を超える (${n_cmds})"

first="$(printf '%s\n' "${cmds}" | head -n 1 | sed 's/^[[:space:]]*//; s/[[:space:]]*$//')"
want='git clone --recurse-submodules https://github.com/maromocooo/Gekidan.git'
case "${first}" in
  "${want}"|"${want} "*|"${want}	"*) ;;
  *) fail "最初の行が違う: ${first}" ;;
esac

# 5. 禁止の語がどこにも無い（節の全体）
for w in 'sudo' '~/Gekidan' '$HOME/Gekidan' 'ANTHROPIC' 'OPENAI'; do
  if printf '%s\n' "${section}" | grep -qF -- "${w}"; then
    fail "Quick start に ${w} がある"
  fi
done

# 6. コードブロックのあとの段落に `sample-cli` と `handoff` がコードとして書いてあり、わざとだと英文で書いてある
after="$(printf '%s\n' "${section}" | awk '/^```/{f++; next} f>=2{print}')"
ok="$(printf '%s\n' "${after}" | awk -v RS= '
  index($0, "`sample-cli`") && index($0, "`handoff`") {
    s = tolower($0)
    if (s ~ /on purpose|intentional|deliberate|by design|purposely|purposefully/) { print "yes"; exit }
  }')"
[ "${ok}" = "yes" ] || fail "コードブロックのあとに、\`sample-cli\` と \`handoff\` とわざとであることを書いた段落が無い"

echo "OK: .gitmodules の url 3 つは https://github.com/maromocooo/、Quick start はコマンド ${n_cmds} 行で条件を満たす"
exit 0
