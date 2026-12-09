#!/usr/bin/env bash
# daihon-check: own-check-gekidan-target/s3-c1
# def-hash: sha256:be8c4e11d14a49a1d467622b00391a6c5870b355a5fa3f46b805d740726cf4d7
# ビルドの口は今のまま: tools-dir.sh の既定の置き場と、CARGO_TARGET_DIR を渡したときの build-gekidan.sh
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が無いので、この環境ではビルドを確かめられない" >&2
  exit 77
fi

root="$(pwd)"
T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

fail=0

out="$(unset CARGO_TARGET_DIR; scripts/tools-dir.sh --target; scripts/tools-dir.sh)"
line1="$(printf '%s\n' "${out}" | sed -n '1p')"
line2="$(printf '%s\n' "${out}" | sed -n '2p')"
if [ "${line1}" != "${root}/target" ]; then
  echo "NG: tools-dir.sh --target の出力が ${root}/target でない（${line1}）"
  fail=1
fi
if [ "${line2}" != "${root}/target/release" ]; then
  echo "NG: tools-dir.sh の出力が ${root}/target/release でない（${line2}）"
  fail=1
fi

CARGO_TARGET_DIR="${T}" scripts/build-gekidan.sh > "${T}/build.txt" 2>&1
code=$?
echo "build=${code}"
if [ "${code}" -ne 0 ]; then
  echo "NG: build-gekidan.sh の終了コードが 0 でない（build=${code}）"
  fail=1
fi

last="$(tail -n 1 "${T}/build.txt")"
want="==> できました: ${T}/release/gekidan"
if [ "${last}" != "${want}" ]; then
  echo "NG: build.txt の最後の行が「${want}」でない（${last}）"
  fail=1
fi

ver="$("${T}/release/gekidan" --version 2>&1)"
case "${ver}" in
  "gekidan "*) ;;
  *)
    echo "NG: gekidan --version の出力が「gekidan 」で始まらない（${ver}）"
    fail=1
    ;;
esac

exit "${fail}"
