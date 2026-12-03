#!/usr/bin/env bash
# daihon-check: rerun-before-done/s5-c3
# def-hash: sha256:b8a2d6eba74783b027e462f3b5de8fea0daea1622b655bc998db0cf769fc4a60
# Kantoku の README に書かれた原本の場所の決めごとのファイルに Daihon/examples が書かれていて、
# そのファイルが git で追跡されている（git ls-files --error-unmatch が 0）ことを確かめる。
set -u

readme="Kantoku/README.md"
[ -f "$readme" ] || { echo "Kantoku の README がない（サブモジュールが checkout されていない）" >&2; exit 77; }

# README の「原本の場所」の段落から、リポジトリのルートに置く決めごとのファイル名を読む
# （`.kantoku/` の下のローカル専用のファイルは除く）
guard_file=$(grep '原本の場所' "$readme" | grep -o '`[^`]*\.json`' | tr -d '`' | grep -v '^\.kantoku/' | head -n 1)
[ -n "$guard_file" ] || { echo "README に原本の場所の決めごとのファイルが書かれていない" >&2; exit 1; }
echo "決めごとのファイル: $guard_file"

[ -f "$guard_file" ] || { echo "$guard_file がない" >&2; exit 1; }

if command -v jq >/dev/null 2>&1; then
  jq -e '[.. | strings] | index("Daihon/examples") != null' "$guard_file" >/dev/null \
    || { echo "$guard_file に原本の場所として Daihon/examples が書かれていない" >&2; exit 1; }
else
  grep -q '"Daihon/examples/\{0,1\}"' "$guard_file" \
    || { echo "$guard_file に原本の場所として Daihon/examples が書かれていない" >&2; exit 1; }
fi
echo "$guard_file に Daihon/examples が書かれている"

git ls-files --error-unmatch "$guard_file" >/dev/null 2>&1
rc=$?
[ "$rc" -eq 0 ] || { echo "git ls-files --error-unmatch $guard_file の終了コードが ${rc}（git で追跡されていない）" >&2; exit 1; }
echo "git ls-files --error-unmatch $guard_file の終了コードは 0"
exit 0
