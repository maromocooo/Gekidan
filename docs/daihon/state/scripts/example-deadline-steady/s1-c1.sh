#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s1-c1
# def-hash: sha256:4dc25d734fa4b20d84e5f4e41f5bde0317b658f78af65f52e3544901ee1944a0
# Daihon で cargo test --locked を新しい target で回し、終了コード・FAILED の行・
# decide_cards_have_choice_buttons ... ok の行を確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからない" >&2
  exit 77
fi
if [ ! -d Daihon ]; then
  echo "NG: Daihon フォルダが無い"
  exit 1
fi

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

(cd Daihon && CARGO_TARGET_DIR="${T}" cargo test --locked > "${T}/daihon-test.txt" 2>&1; echo "test=$?") > "${T}/result.txt"
res="$(cat "${T}/result.txt")"
echo "${res}"

ng=0
if [ "${res}" != "test=0" ]; then
  echo "NG: cargo test の結果が ${res} で、test=0 ではない"
  ng=1
fi
if grep -q 'FAILED' "${T}/daihon-test.txt"; then
  line="$(grep -m1 'FAILED' "${T}/daihon-test.txt")"
  echo "NG: 出力に FAILED の行がある: ${line}"
  ng=1
fi
if ! grep -q 'decide_cards_have_choice_buttons \.\.\. ok' "${T}/daihon-test.txt"; then
  echo "NG: 出力に decide_cards_have_choice_buttons ... ok の行が無い"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
exit 0
