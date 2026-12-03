#!/usr/bin/env bash
# daihon-check: fix-stop-on-script/s4-c3
# def-hash: sha256:9f0fe9351f0648b34f9bb5806d498406094c68873f8b50b52361b0725ae898d0
# Sakka の相談のモード（consult.md）に、開発役が「台本」と報告して止まった詰まりの仕分け方が書かれているか確かめる。
set -u

f="Sakka/skills/sakka/reference/consult.md"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# 「台本」と報告して止まった詰まりを扱う節を取り出す（見出しから次の見出しの手前まで）
awk '
  /^#+ / {
    if (insec) { exit }
    if (index($0, "台本") > 0 && index($0, "報告") > 0 && index($0, "止ま") > 0) { insec = 1 }
  }
  insec { print }
' "${f}" > "${d}/sec.md"

if [ ! -s "${d}/sec.md" ]; then
  echo "NG: 開発役が「台本」と報告して止まった詰まりの節が見つからない"
  exit 1
fi

fail=0

# 行の中に、渡した語がすべて入っている行があるか（固定文字列で探す）
has_line() {
  local label="$1"; shift
  local cur="${d}/sec.md"
  local i=0
  local w
  for w in "$@"; do
    i=$((i + 1))
    grep -F -- "${w}" "${cur}" > "${d}/step${i}" || true
    cur="${d}/step${i}"
  done
  if [ -s "${cur}" ]; then
    echo "OK: ${label}"
  else
    echo "NG: ${label} が書かれていない"
    fail=1
  fi
}

# 台本の側なら台本を直して [applied] と書く
has_line "台本の側なら台本を直して [applied] と書く" "台本の側なら" "直" "[applied]"
# 台本の側ではないなら [declined] に理由を書く
has_line "台本の側ではないなら [declined] に理由を書く" "台本の側ではないなら" "[declined]" "理由"
# どちらでも修正ループの順番待ちに戻る
has_line "どちらでも修正ループの順番待ちに戻る" "どちらでも" "修正ループ" "順番待ちに戻"
# [declined] のあとにまた「台本」と報告されて止まったものはオーナーの判断待ちで、[declined] と仕分けても順番待ちに戻らない
has_line "[declined] のあとにまた「台本」と報告されて止まったものはオーナーの判断待ち" "[declined]" "また「台本」と報告" "止ま" "オーナーの判断待ち"
if grep -F -- "オーナーの判断待ち" "${d}/sec.md" | grep -F -- "[declined]" | grep -E -q -- "仕分けても(、)?(修正ループの)?順番待ちに戻(りません|らない)"; then
  echo "OK: オーナーの判断待ちのものは [declined] と仕分けても順番待ちに戻らない"
else
  echo "NG: オーナーの判断待ちのものは [declined] と仕分けても順番待ちに戻らないことが書かれていない"
  fail=1
fi

exit "${fail}"
