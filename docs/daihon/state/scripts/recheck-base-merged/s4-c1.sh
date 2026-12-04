#!/usr/bin/env bash
# daihon-check: recheck-base-merged/s4-c1
# def-hash: sha256:ed510b7403a7851a51faf947e0a93d9d870a64845e32bb5b7fdf018eedc86481
# Kantoku/README.md に、merge していない変更が残っているあいだの「前から落ちていた」の基準と、
# 何を merge していない変更に数えるか（台本の状態と実行時ディレクトリは数えない）が書いてあるか確かめる。
set -u
f="Kantoku/README.md"
[ -f "${f}" ] || { echo "NG: ${f} が無い"; exit 1; }

# merge していない変更について書いた段落（行）だけを取り出す
para="$(grep -i -E 'unmerged|merge していない|未 ?merge' "${f}")"
[ -n "${para}" ] || { echo "NG: merge していない変更についての記述が無い"; exit 1; }

has() { printf '%s\n' "${para}" | grep -i -q -E "$1"; }
fail=0
ng() { echo "NG: $1"; fail=1; }

# 1. 両方の時点で落ちていたチェックだけを「前から落ちていた」に数える
has 'last merge|最後に merge' || ng '最後に merge した時点が基準として書かれていない'
has 'start of this fix loop|この修正ループを始めた時点' || ng 'この修正ループを始めた時点が基準として書かれていない'
has 'already failing|前から落ちていた' || ng '「前から落ちていた」の数え方が書かれていない'
has '(failing|failed) at both|both points|両方' || ng '両方の時点で落ちていたものだけを数えることが書かれていない'

# 2. 何を merge していない変更に数えるか（台本の状態と実行時ディレクトリは数えない）
has 'unmerged changes are|merge していない変更(と|に)は?' || ng '何を merge していない変更に数えるかが書かれていない'
has "except|exclud|not count|数えない|除" || ng '数えないものが書かれていない'
has "state/|script'?s state|台本の状態" || ng '台本の状態を数えないことが書かれていない'
has 'runtime director|実行時ディレクトリ' || ng '実行時ディレクトリを数えないことが書かれていない'
has '\.kantoku/' || ng 'Kantoku の実行時ディレクトリ（.kantoku/）が書かれていない'
has '\.daihon/' || ng 'Daihon の実行時ディレクトリ（.daihon/）が書かれていない'

[ "${fail}" -eq 0 ] || exit 1
echo "OK: README に merge していない変更があるあいだの判定の基準と、数えない変更が書いてある"
exit 0
