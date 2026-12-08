#!/usr/bin/env bash
# daihon-check: linux-leftover-check/s2-c1
# def-hash: sha256:433ac217df1ff454aff037a126678333bfd6452e1f960b0518194f7ba8aba550
# Kantoku/ の中で process::tests を走らせ、2 本のテストが ok で FAILED が無いことを確かめる（PATH は変えない）
set -u

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が PATH に無いので、この環境では実行できない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

out="${d}/out.txt"
( cd Kantoku && cargo test -p kantoku-core --lib process::tests ) >"${out}" 2>&1
code=$?

ng=0
if [ "${code}" -ne 0 ]; then
  echo "NG: cargo test の終了コードが ${code}（0 でない）"
  tail -n 40 "${out}"
  ng=1
fi
if ! grep -q 'kill_leftovers_ends_the_run_when_the_program_exits \.\.\. ok' "${out}"; then
  echo "NG: 出力に kill_leftovers_ends_the_run_when_the_program_exits ... ok の行が無い"
  ng=1
fi
if ! grep -q 'no_leftovers_when_the_background_child_was_waited_for \.\.\. ok' "${out}"; then
  echo "NG: 出力に no_leftovers_when_the_background_child_was_waited_for ... ok の行が無い"
  ng=1
fi
if grep -q 'FAILED' "${out}"; then
  line="$(grep -m1 'FAILED' "${out}")"
  echo "NG: 出力に FAILED の行がある: ${line}"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "ok: 終了コード 0、2 本のテストが ok、FAILED の行なし"
exit 0
