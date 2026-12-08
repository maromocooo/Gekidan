#!/usr/bin/env bash
# daihon-check: kantoku-test-no-git-name/s2-c2
# def-hash: sha256:a39b7978a0b3faaa3f094e3d434541a8b97c73b9de174b5f49e1fd91844ac6ab
# Kantoku の 0701893 からの差分で、CI の設定に名義を足しておらず、テストに #[ignore] を足していないことを確かめる。

if ! git -C Kantoku rev-parse --verify --quiet 0701893^{commit} >/dev/null; then
  echo "Kantoku に 0701893 の commit が無く、比べられない"
  exit 77
fi

ci_out="$(git -C Kantoku diff 0701893 -- .github | grep '^+' | grep -n -e 'user\.name' -e 'user\.email' -e 'GIT_AUTHOR' -e 'GIT_COMMITTER' -e 'EMAIL'; echo "ci=$?")"
ignore_out="$(git -C Kantoku diff 0701893 -- crates | grep -n '^+.*#\[ignore'; echo "ignore=$?")"
printf '%s\n' "${ci_out}" "${ignore_out}"

fail=0
if [ "${ci_out}" != "ci=1" ]; then
  echo "NG: .github の差分の grep が 1 行も出さずに ci=1 を出す、になっていない（出力: $(printf '%s' "${ci_out}" | tr '\n' ' ')）"
  fail=1
fi
if [ "${ignore_out}" != "ignore=1" ]; then
  echo "NG: crates の差分の grep が 1 行も出さずに ignore=1 を出す、になっていない（出力: $(printf '%s' "${ignore_out}" | tr '\n' ' ')）"
  fail=1
fi
exit "${fail}"
