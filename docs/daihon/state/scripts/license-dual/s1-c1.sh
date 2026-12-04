#!/usr/bin/env bash
# daihon-check: license-dual/s1-c1
# def-hash: sha256:66cd5ff4681921e72aa5b51f22fbedd6d40cde8a73e04f556096c4abac269116
# 8 つのライセンスのファイルがあり、LICENSE-MIT 同士・LICENSE-APACHE 同士がバイト単位で同じかを cmp で確かめる。
set -u

if ! command -v cmp >/dev/null 2>&1; then
  echo "cmp が無い"
  exit 77
fi

fail=0
for name in LICENSE-MIT LICENSE-APACHE; do
  for f in "${name}" "Daihon/${name}" "Kantoku/${name}" "Sakka/${name}"; do
    if [ ! -f "${f}" ]; then
      echo "無い: ${f}"
      fail=1
    fi
  done
done
if [ "${fail}" -ne 0 ]; then
  exit 1
fi

for name in LICENSE-MIT LICENSE-APACHE; do
  for repo in Daihon Kantoku Sakka; do
    if ! cmp "${name}" "${repo}/${name}"; then
      echo "食い違い: ${name} と ${repo}/${name}"
      fail=1
    fi
  done
done
if [ "${fail}" -ne 0 ]; then
  exit 1
fi

echo "8 つともあり、LICENSE-MIT 4 つ・LICENSE-APACHE 4 つがそれぞれバイト単位で同じ"
exit 0
