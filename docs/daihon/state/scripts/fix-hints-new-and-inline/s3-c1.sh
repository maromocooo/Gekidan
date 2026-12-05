#!/usr/bin/env bash
# daihon-check: fix-hints-new-and-inline/s3-c1
# def-hash: sha256:2c038f611fb2fab6ab7e23cce3c88f1965a0512062c5eaca0c2d960abe4aff87
# README（英語と日本語）に passed_before_new と source_test の説明があるかを確かめる
set -u

ja="Kantoku/README.ja.md"
en="Kantoku/README.md"
for f in "${ja}" "${en}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: ${f} が無い"
    exit 1
  fi
done
if ! command -v perl >/dev/null 2>&1; then
  echo "perl が無いので確かめられない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# チェックの操作どおりに実行する
grep -n 'passed_before_new' "${ja}" "${en}" > "${d}/pbn.txt"
grep -n 'source_test' "${ja}" "${en}" > "${d}/st.txt"
echo "--- passed_before_new ---"; cat "${d}/pbn.txt"
echo "--- source_test ---"; cat "${d}/st.txt"

fail=0

# 4 つの組（語 × ファイル）のどれにも 1 行以上出る
for pair in "pbn.txt:${ja}" "pbn.txt:${en}" "st.txt:${ja}" "st.txt:${en}"; do
  out="${pair%%:*}"
  file="${pair#*:}"
  if ! grep -F -q "${file}:" "${d}/${out}"; then
    echo "NG: ${out} の結果に ${file} の行が無い"
    fail=1
  fi
done

# README.ja.md の source_test の行のどれかに #[cfg(test)] と assert と 見当
grep -F "${ja}:" "${d}/st.txt" > "${d}/st_ja.txt"
if ! grep -F '#[cfg(test)]' "${d}/st_ja.txt" | grep -F 'assert' | grep -F -q '見当'; then
  echo "NG: ${ja} の source_test の行に #[cfg(test)] と assert と 見当 をそろって含む行が無い"
  fail=1
fi

# README.md の source_test の行のどれかに #[cfg(test)] と assert と heuristic
grep -F "${en}:" "${d}/st.txt" > "${d}/st_en.txt"
if ! grep -F '#[cfg(test)]' "${d}/st_en.txt" | grep -F 'assert' | grep -F -q 'heuristic'; then
  echo "NG: ${en} の source_test の行に #[cfg(test)] と assert と heuristic をそろって含む行が無い"
  fail=1
fi

# README.md の出た行（両方の grep）にひらがなとカタカナが無い
cat "${d}/pbn.txt" "${d}/st.txt" | grep -F "${en}:" > "${d}/en_all.txt"
if ! perl -CSD -ne 'if (/[\x{3041}-\x{309F}\x{30A0}-\x{30FF}\x{31F0}-\x{31FF}\x{FF66}-\x{FF9D}]/) { print "かな: $_"; $bad = 1 } END { exit($bad ? 1 : 0) }' "${d}/en_all.txt"; then
  echo "NG: ${en} の出た行にひらがなかカタカナがある"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
