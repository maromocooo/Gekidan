#!/usr/bin/env bash
# daihon-check: app-separate-db/s1-c1
# def-hash: sha256:0a5126c8c205e4971635b154999fd1b0308cc84ea6d1e215a125ba44e67dfe6f
# Kantoku/README.md と Kantoku/README.ja.md の両方に、
# (1) KANTOKU_DB_PATH= で別のデータベースを指定してデスクトップのアプリを起動するコマンド
#     （npm run tauri dev か、ビルドしたアプリ）があること
# (2) そのとき、ふだんのデータベース（~/Library/Application Support/com.kantoku.desktop/kantoku.db）
#     には触らないことが書いてあること を確かめる。
set -u

fail=0

check_file() {
  f="$1"
  lang="$2"
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} がない"
    fail=1
    return
  fi

  # (1) KANTOKU_DB_PATH= を含む行と、その前後 3 行以内に起動コマンド
  #     （tauri dev か、ビルドしたアプリ kantoku-app / Kantoku.app）がある
  if awk '
    { line[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (index(line[i], "KANTOKU_DB_PATH=") > 0) {
          lo = i - 3; if (lo < 1) lo = 1
          hi = i + 3; if (hi > NR) hi = NR
          for (j = lo; j <= hi; j++) {
            if (line[j] ~ /tauri[ \t]+dev/ || line[j] ~ /kantoku-app/ || line[j] ~ /Kantoku\.app/) { found = 1 }
          }
        }
      }
      exit(found ? 0 : 1)
    }' "${f}"; then
    echo "OK: ${f}: KANTOKU_DB_PATH= を指定してアプリを起動するコマンドがある"
  else
    echo "NG: ${f}: KANTOKU_DB_PATH= を指定してアプリを起動するコマンド（npm run tauri dev かビルドしたアプリ）が見つからない"
    fail=1
  fi

  # (2) ふだんのデータベースの場所が書いてある
  if grep -q 'com\.kantoku\.desktop/kantoku\.db' "${f}"; then
    echo "OK: ${f}: ふだんのデータベースの場所が書いてある"
  else
    echo "NG: ${f}: ふだんのデータベース（com.kantoku.desktop/kantoku.db）の記述がない"
    fail=1
  fi

  # (2) そのときふだんのデータベースには触らないことが書いてある
  #     （KANTOKU_DB_PATH= で起動するコマンドの行の前後 5 行以内に）
  if [ "${lang}" = "ja" ]; then
    pat='触ら|触れ|触りません|変更しません|書き換えません|書き換えられません|変わりません|使いません|使われません|そのまま'
  else
    pat="(not|never|n't|without)[^.]{0,40}(touch|modif|chang|writ|us(e|ed|ing)[^a-z])|untouched|left alone|leaves?[^.]{0,30}alone|unchanged|intact"
  fi
  near="$(awk '
    { line[NR] = $0 }
    END {
      for (i = 1; i <= NR; i++) {
        if (index(line[i], "KANTOKU_DB_PATH=") > 0) {
          lo = i - 5; if (lo < 1) lo = 1
          hi = i + 5; if (hi > NR) hi = NR
          for (j = lo; j <= hi; j++) { keep[j] = 1 }
        }
      }
      for (j = 1; j <= NR; j++) { if (keep[j]) print line[j] }
    }' "${f}")"
  if printf '%s\n' "${near}" | grep -Eiq "${pat}"; then
    echo "OK: ${f}: ふだんのデータベースに触らないことが書いてある"
  else
    echo "NG: ${f}: ふだんのデータベースに触らないことが書いていない"
    fail=1
  fi
}

check_file "Kantoku/README.md" "en"
check_file "Kantoku/README.ja.md" "ja"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
exit 0
