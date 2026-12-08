#!/usr/bin/env bash
# daihon-check: sakka-test-steady/s1-c1
# def-hash: sha256:d54af2c27d74aa9018f79049a1f3c6ab6efadd1099d839f77b0910fea8e99a6e
#
# Sakka の --test cli を 40 回と、全部のテストを 1 回、新しい一時の CARGO_TARGET_DIR で回して確かめる。
# 時間の上限に収めるため、(1) ビルドは 1 回だけにして --test cli の実行ファイルを直接 40 回走らせる
# （cargo test --test cli が走らせるのと同じ実行ファイル・同じカレントディレクトリ）、
# (2) /usr/bin/git の取り次ぎ（xcrun）を通さず、それが指す本物の git を PATH の先頭に置く、
# (3) 40 回を 2 本の列に分けて並べて走らせる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
unset RUST_TEST_THREADS

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため、この環境では実行できない"
  exit 77
fi
if [ ! -f Sakka/Cargo.toml ]; then
  echo "NG: Sakka/Cargo.toml が無い"
  exit 1
fi

# /usr/bin/git が xcrun の取り次ぎなら、取り次ぎ先の本物の git のフォルダを先に置く（中身は同じ git）。
if command -v xcrun >/dev/null 2>&1; then
  real_git="$(xcrun -f git 2>/dev/null || true)"
  if [ -n "${real_git}" ] && [ -x "${real_git}" ]; then
    PATH="$(dirname "${real_git}"):${PATH}"
    export PATH
  fi
fi

T="$(mktemp -d)"
pids=""
cleanup() {
  for p in ${pids}; do
    kill "${p}" 2>/dev/null || true
  done
  wait 2>/dev/null || true
  rm -rf "${T}"
}
trap cleanup EXIT

cd Sakka || { echo "NG: Sakka に入れない"; exit 1; }

# ビルドを 1 回だけ行い、--test cli の実行ファイルの場所を得る。
if ! CARGO_TARGET_DIR="${T}" cargo test --offline --locked --test cli --no-run > "${T}/build.txt" 2>&1; then
  echo "NG: --test cli のビルドに失敗した: $(tail -n 3 "${T}/build.txt" | tr '\n' ' ')"
  exit 1
fi
bin="$(sed -n 's/.*Executable tests\/cli\.rs (\(.*\))$/\1/p' "${T}/build.txt" | tail -n 1)"
if [ -z "${bin}" ] || [ ! -x "${bin}" ]; then
  echo "NG: --test cli の実行ファイルが見つからない"
  exit 1
fi

# 40 回を 2 本の列で走らせる（1 列の中は順番どおり）。
lanes=2
for lane in $(seq 0 $((lanes - 1))); do
  (
    i=$((lane + 1))
    while [ "${i}" -le 40 ]; do
      "${bin}" > "${T}/cli-${i}.txt" 2>&1
      echo "$?" > "${T}/code-${i}"
      i=$((i + lanes))
    done
  ) &
  pids="${pids} $!"
done
for p in ${pids}; do
  wait "${p}" 2>/dev/null || true
done
pids=""

ng=0
for i in $(seq 1 40); do
  code="$(cat "${T}/code-${i}" 2>/dev/null || echo missing)"
  echo "cli${i}=${code}"
  if [ "${code}" != "0" ]; then
    echo "NG: ${i} 回目の --test cli の終了コードが 0 でない（${code}）: $(grep -m 3 -e '^---- ' -e 'panicked' "${T}/cli-${i}.txt" | tr '\n' ' ')"
    ng=1
  fi
done

CARGO_TARGET_DIR="${T}" cargo test --offline --locked > "${T}/all.txt" 2>&1
all_code=$?
echo "all=${all_code}"
if [ "${all_code}" != "0" ]; then
  echo "NG: 全部のテストの終了コードが 0 でない（${all_code}）: $(grep -m 3 -e '^---- ' -e 'panicked' -e '^error' "${T}/all.txt" | tr '\n' ' ')"
  ng=1
fi

files="${T}/all.txt"
for i in $(seq 1 40); do
  files="${files} ${T}/cli-${i}.txt"
done

for f in ${files}; do
  name="$(basename "${f}")"
  if grep -q 'FAILED' "${f}"; then
    echo "NG: ${name} に FAILED の行がある: $(grep -m 1 'FAILED' "${f}")"
    ng=1
  fi
  if grep -q -F -e 'git の名前とメールが設定されていない' -e 'git のメールが設定されていない' "${f}"; then
    echo "NG: ${name} に git の名義が無いという文がある"
    ng=1
  fi
  if ! grep -q '^test result:' "${f}"; then
    echo "NG: ${name} に test result: の行が無い"
    ng=1
  fi
  bad_ignored="$(grep '^test result:' "${f}" | grep -v -E '[^0-9]0 ignored' || true)"
  if [ -n "${bad_ignored}" ]; then
    echo "NG: ${name} に ignored が 0 でない test result: の行がある: ${bad_ignored}"
    ng=1
  fi
done

for i in $(seq 1 40); do
  f="${T}/cli-${i}.txt"
  [ -f "${f}" ] || continue
  passed="$(grep '^test result: ok\.' "${f}" | sed -n 's/.* \([0-9][0-9]*\) passed.*/\1/p' | head -n 1)"
  if [ -z "${passed}" ] || [ "${passed}" -lt 46 ]; then
    echo "NG: cli-${i}.txt の test result: ok. の行の passed が 46 未満（${passed:-無し}）"
    ng=1
  fi
done

total="$(grep '^test result: ok\.' "${T}/all.txt" | sed -n 's/.* \([0-9][0-9]*\) passed.*/\1/p' | awk '{ s += $1 } END { print s + 0 }')"
if [ "${total}" -lt 86 ]; then
  echo "NG: all.txt の test result: ok. の行の passed の合計が 86 未満（${total}）"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: 40 回の --test cli と全部のテストが通り、passed（cli は各 46 以上、全部は合計 ${total}）と ignored も期待どおり"
exit 0
