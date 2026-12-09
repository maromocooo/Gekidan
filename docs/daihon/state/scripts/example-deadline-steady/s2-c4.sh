#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s2-c4
# def-hash: sha256:3691d05d78880e98462f23bd23775cc5e97989e34847f53cca9df6f653b30603
# rules.rs の形式チェックのテストの期限が 2099-12-31 に直り、差分がその 2 行の日付の置き換えだけであることを確かめる
set -u

f="Daihon/crates/daihon-core/tests/rules.rs"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

n1="$(grep -c '2026-12-31' "${f}")"
n2="$(grep -c 'deadline: 2099-12-31' "${f}")"
echo "count 2026-12-31: ${n1}"
echo "count deadline: 2099-12-31: ${n2}"
if [ "${n1}" != "0" ]; then
  echo "NG: 2026-12-31 の数が 0 でなく ${n1} だった"
  exit 1
fi
if [ "${n2}" != "2" ]; then
  echo "NG: deadline: 2099-12-31 の数が 2 でなく ${n2} だった"
  exit 1
fi

if ! git -C Daihon diff --unified=0 bed8a4a -- crates/daihon-core/tests/rules.rs > "${d}/diff.txt" 2> "${d}/err.txt"; then
  echo "NG: git -C Daihon diff bed8a4a が失敗した: $(head -n 1 "${d}/err.txt")"
  exit 1
fi
cat "${d}/diff.txt"

grep '^-' "${d}/diff.txt" | grep -v '^--- ' | sed 's/^-//' > "${d}/old.txt"
grep '^+' "${d}/diff.txt" | grep -v '^+++ ' | sed 's/^+//' > "${d}/new.txt"
no="$(wc -l < "${d}/old.txt" | tr -d ' ')"
nn="$(wc -l < "${d}/new.txt" | tr -d ' ')"
if [ "${no}" != "2" ] || [ "${nn}" != "2" ]; then
  echo "NG: 差分で変わった行が 2 行でない（消えた行 ${no}・足された行 ${nn}）"
  exit 1
fi

if [ "$(grep -c '2026-12-31' "${d}/old.txt")" != "2" ]; then
  echo "NG: 変わる前の 2 行の両方に 2026-12-31 があるわけではない"
  exit 1
fi
sed 's/2026-12-31/2099-12-31/g' "${d}/old.txt" | sort > "${d}/expect.txt"
sort "${d}/new.txt" > "${d}/actual.txt"
if ! cmp -s "${d}/expect.txt" "${d}/actual.txt"; then
  echo "NG: 変わった行が、変わる前の行の 2026-12-31 を 2099-12-31 に置き換えた行と同じでない"
  exit 1
fi

echo "ok: 2026-12-31 は 0、deadline: 2099-12-31 は 2、差分は日付だけを置き換えた 2 行"
exit 0
