#!/usr/bin/env bash
# daihon-check: gekidan-test-steady/s1-c4
# def-hash: sha256:7fa802cbe8098edcc0782f100ce3fa701d0e3f23d582c2dd150a02352e93b76d
# 3a3fd16 の gekidan/src にあった #[test] の関数名が今も全部あり、
# 差分に assert の行の削除や unwrap/expect を外す変更（期待を緩める変更）が無いかを確かめる。
set -u

base=3a3fd16
if ! git rev-parse --verify --quiet "${base}^{commit}" >/dev/null; then
  echo "この環境では ${base} が見つからない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# #[test] の付いた関数の名前を出す（属性が続いても、次の fn の名前をとる）
test_names() {
  awk '
    /^[[:space:]]*#\[test\]/ { want = 1; next }
    want && /^[[:space:]]*(pub[^ ]* +)?(async +)?fn +[A-Za-z_][A-Za-z0-9_]*/ {
      s = $0
      sub(/^.*fn +/, "", s)
      sub(/[^A-Za-z0-9_].*$/, "", s)
      print s
      want = 0
    }
  '
}

: > "${d}/old.txt"
git ls-tree -r --name-only "${base}" -- gekidan/src | grep '\.rs$' > "${d}/oldfiles.txt"
while IFS= read -r f; do
  git show "${base}:${f}" | test_names | sed "s|^|${f}::|" >> "${d}/old.txt"
done < "${d}/oldfiles.txt"

: > "${d}/new.txt"
for f in $(find gekidan/src -name '*.rs' | sort); do
  test_names < "${f}" | sed "s|^|${f}::|" >> "${d}/new.txt"
done

if [ ! -s "${d}/old.txt" ]; then
  echo "NG: ${base} の gekidan/src から #[test] の関数名を 1 つも読めない"
  exit 1
fi

# 名前だけで比べる（ファイルを移した場合も残っていれば良い）
sed 's|^.*::||' "${d}/old.txt" | sort -u > "${d}/old-names.txt"
sed 's|^.*::||' "${d}/new.txt" | sort -u > "${d}/new-names.txt"
missing="$(comm -23 "${d}/old-names.txt" "${d}/new-names.txt" | tr '\n' ' ')"
if [ -n "${missing}" ]; then
  echo "NG: ${base} にあったテストが今の gekidan/src に無い: ${missing}"
  exit 1
fi

# 差分を読む
git diff "${base}" -- gekidan/src > "${d}/diff.txt" || {
  echo "NG: git diff ${base} -- gekidan/src が失敗した"
  exit 1
}

# 消された行（-）と足された行（+）を、前後の空白を落として集める
grep '^-' "${d}/diff.txt" | grep -v '^---' | sed 's/^-//; s/^[[:space:]]*//; s/[[:space:]]*$//' > "${d}/removed.txt" || true
grep '^+' "${d}/diff.txt" | grep -v '^+++' | sed 's/^+//; s/^[[:space:]]*//; s/[[:space:]]*$//' | sort -u > "${d}/added.txt" || true

# assert の行・unwrap/expect のある行が消され、同じ行が足されていない（＝消した・書き換えた）ものを探す
grep -E 'assert|\.unwrap\(\)|\.expect\(' "${d}/removed.txt" | sort -u > "${d}/removed-key.txt" || true
weakened="$(comm -23 "${d}/removed-key.txt" "${d}/added.txt" | head -n 3 | tr '\n' ' ')"
if [ -n "${weakened}" ]; then
  echo "NG: 差分で assert か unwrap/expect のある行が消された・書き換えられた: ${weakened}"
  exit 1
fi

old_count="$(wc -l < "${d}/old-names.txt" | tr -d ' ')"
new_count="$(wc -l < "${d}/new-names.txt" | tr -d ' ')"
echo "ok: ${base} のテスト ${old_count} 個が全部残っている（今 ${new_count} 個）。assert や unwrap を外す変更は無い"
exit 0
