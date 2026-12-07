#!/usr/bin/env bash
# daihon-check: gekidan-test-steady/s1-c2
# def-hash: sha256:7bb376a3a662dd7c435cb09766630a333647fbebb103b95bfe695dff8fc92c3d
#
# gekidan/src のテストが書いて起動させる偽の道具（#!/bin/sh のスクリプト）が、
# Linux の並列テストで ETXTBSY（Text file busy）で落ちうる形のまま残っていないかを、
# ソースの形から確かめる。次のどれかがあれば、その箇所は対策ありとみなす:
#   A. 偽の道具が通る起動の関数（変数を渡す Command::new と run_tool のあるファイル）が、
#      ETXTBSY で失敗したら回数か時間に上限を付けてやり直す
#   B. 鍵（Mutex / RwLock）で、スクリプトを書いて閉じるあいだと、子プロセスを作る所
#      （Command::new のある全部のファイル）をまとめている
#   C. スクリプトを直接起動しない（実行の権限を付けない、または sh に読ませる）
set -u

src="gekidan/src"
if [ ! -d "${src}" ]; then
  echo "NG: ${src} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

grep -rln '#!/bin/sh' "${src}" > "${d}/writers.txt" 2>/dev/null
if [ ! -s "${d}/writers.txt" ]; then
  echo "NG: ${src} に #!/bin/sh を書く箇所が見つからない（偽の道具の場所が分からない）"
  exit 1
fi

# 変数を渡して子プロセスを作る所のうち、偽の道具が通る起動の関数（run_tool を持つファイルか、偽の道具を書くファイル）
: > "${d}/launchers.txt"
grep -rln -E 'Command::new\([^"]' "${src}" 2>/dev/null | while IFS= read -r f; do
  if grep -q 'fn run_tool' "${f}" || grep -qxF "${f}" "${d}/writers.txt"; then
    echo "${f}"
  fi
done > "${d}/launchers.txt"
# 子プロセスを作る所の全部
grep -rln 'Command::new(' "${src}" > "${d}/spawners.txt" 2>/dev/null

etx='ExecutableFileBusy|ETXTBSY|Text file busy|raw_os_error\(\) *== *Some\(26\)|Some\(26\)'
bound='for +[a-z_]+ +in +[0-9]+ *\.\.|attempt|tries|retries|retry|Instant|deadline|MAX_|max_'

# A. 起動側のやり直し（全部の起動する所に、上限つきのやり直しがある）
retry_ok=1
if [ ! -s "${d}/launchers.txt" ]; then
  retry_ok=0
else
  while IFS= read -r f; do
    if ! grep -Eq "${etx}" "${f}"; then
      retry_ok=0
      echo "info: ${f} の道具の起動に Text file busy のやり直しが無い"
    elif ! grep -Eqi "${bound}" "${f}"; then
      retry_ok=0
      echo "info: ${f} の Text file busy のやり直しに回数か時間の上限が見当たらない"
    fi
  done < "${d}/launchers.txt"
fi

# B. 鍵の名前（static な Mutex / RwLock）
grep -rhoE 'static +[A-Z_][A-Z0-9_]* *: *[^=]*(Mutex|RwLock)' "${src}" 2>/dev/null \
  | sed -E 's/^static +([A-Z_][A-Z0-9_]*).*/\1/' | sort -u > "${d}/locks.txt"

lock_covers() {
  # $1 = 書く側のファイル。どれかの鍵が、そのファイルと、子プロセスを作る全部のファイルで使われているか
  local w="$1" l s all
  while IFS= read -r l; do
    [ -n "${l}" ] || continue
    grep -q "${l}" "${w}" || continue
    all=1
    while IFS= read -r s; do
      if ! grep -q "${l}" "${s}"; then
        all=0
        break
      fi
    done < "${d}/spawners.txt"
    if [ "${all}" -eq 1 ]; then
      return 0
    fi
  done < "${d}/locks.txt"
  return 1
}

ng=0
while IFS= read -r w; do
  if [ "${retry_ok}" -eq 1 ]; then
    echo "ok: ${w} — 起動側で Text file busy をやり直す"
    continue
  fi
  if lock_covers "${w}"; then
    echo "ok: ${w} — 鍵で書き込みと子プロセスの作成をまとめている"
    continue
  fi
  # C. 直接起動しない: 実行の権限を付けていない、または sh に読ませている
  if ! grep -Eq 'from_mode\(0o[0-7]*[1357][0-7]*\)|from_mode\(0o7' "${w}"; then
    echo "ok: ${w} — 偽の道具に実行の権限を付けず、直接起動しない"
    continue
  fi
  if grep -Eq '"(/bin/)?sh"' "${w}"; then
    echo "ok: ${w} — 偽の道具を sh に読ませている"
    continue
  fi
  n="$(grep -n '#!/bin/sh' "${w}" | cut -d: -f1 | tr '\n' ',' | sed 's/,$//')"
  echo "NG: ${w}（${n} 行目）の偽の道具は、書いて実行の権限を付けたスクリプトを直接起動しており、Text file busy のやり直し・鍵・sh 経由のどれも無い"
  ng=1
done < "${d}/writers.txt"

exit "${ng}"
