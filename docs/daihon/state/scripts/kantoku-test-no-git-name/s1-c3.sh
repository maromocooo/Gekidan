#!/usr/bin/env bash
# daihon-check: kantoku-test-no-git-name/s1-c3
# def-hash: sha256:e1fc20fadad33eaeac4ea652f6efc26c21019347e6827eb02dbf19c7d2ab4055
# Kantoku/ の中で、環境を変えずに cargo test -p kantoku-cli --test watch_cli を打つ
set -u

if ! command -v cargo >/dev/null 2>&1; then
  if [ -x "${HOME}/.cargo/bin/cargo" ]; then
    PATH="${HOME}/.cargo/bin:${PATH}"
  else
    echo "cargo が見つからないので、この環境では実行できない"
    exit 77
  fi
fi

if [ ! -d Kantoku ]; then
  echo "NG: Kantoku/ が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
out="${d}/out.txt"

( cd Kantoku && cargo test -p kantoku-cli --test watch_cli ) >"${out}" 2>&1
code=$?
cat "${out}"

ng=0
if [ "${code}" -ne 0 ]; then
  echo "NG: cargo test の終了コードが ${code}（0 でない）"
  ng=1
fi
if ! grep -q '^test result: ok\.' "${out}"; then
  echo "NG: 出力に test result: ok. の行が無い"
  ng=1
fi
if grep -q 'FAILED' "${out}"; then
  echo "NG: 出力に FAILED の行がある"
  ng=1
fi
exit "${ng}"
