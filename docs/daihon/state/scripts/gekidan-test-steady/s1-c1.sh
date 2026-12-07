#!/usr/bin/env bash
# daihon-check: gekidan-test-steady/s1-c1
# def-hash: sha256:f96274d4fc6fd2dddc719f42d8bc3650319b34048d654fc1bbaff3220769cc35
# gekidan の cargo test --locked を並列のまま 3 回続けて回し、全部通るかを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため実行できない"
  exit 77
fi

# 環境に RUST_TEST_THREADS が無い状態で走らせる
unset RUST_TEST_THREADS

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

ok=1
for i in 1 2 3; do
  (cd gekidan && CARGO_TARGET_DIR="${T}" cargo test --locked > "${T}/test-${i}.txt" 2>&1)
  code=$?
  echo "test${i}=${code}"
  if [ "${code}" -ne 0 ]; then
    echo "NG: ${i} 回目の cargo test --locked の終了コードが ${code}（0 でない）"
    tail -n 30 "${T}/test-${i}.txt"
    ok=0
    continue
  fi
done

for i in 1 2 3; do
  f="${T}/test-${i}.txt"
  [ -f "${f}" ] || { echo "NG: ${i} 回目の出力ファイルが無い"; ok=0; continue; }
  if grep -n 'FAILED' "${f}"; then
    echo "NG: ${i} 回目の出力に FAILED の行がある"
    ok=0
  fi
  res="$(grep 'test result: ok\.' "${f}" | awk '
    {
      for (k = 1; k <= NF; k++) {
        if ($k ~ /^passed/) { p += $(k-1) }
        if ($k ~ /^ignored/) { if ($(k-1) + 0 != 0) bad++ }
      }
      n++
    }
    END { printf "%d %d %d\n", n + 0, p + 0, bad + 0 }')"
  set -- ${res}
  lines="$1"; passed="$2"; ignored_bad="$3"
  echo "run${i}: test result 行=${lines} passed 合計=${passed} ignored が 0 でない行=${ignored_bad}"
  if [ "${lines}" -eq 0 ]; then
    echo "NG: ${i} 回目の出力に test result: ok. の行が無い"
    ok=0
  fi
  if [ "${passed}" -lt 45 ]; then
    echo "NG: ${i} 回目の passed の合計が ${passed}（45 未満）"
    ok=0
  fi
  if [ "${ignored_bad}" -ne 0 ]; then
    echo "NG: ${i} 回目に ignored が 0 でない test result 行が ${ignored_bad} 行ある"
    ok=0
  fi
done

if [ "${ok}" -ne 1 ]; then
  exit 1
fi
exit 0
