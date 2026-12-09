#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s3-c1
# def-hash: sha256:c5973740b66e2b9507cd00daf54a84762840d262bb1b4d71a249f266e677ebce
# Daihon を target を除いて写し、見本の global-hotkey.md の期限を近い日付にしてから
# cargo test --locked を回し、落ちることと、落ちた出力にそのファイルのパスと「期限」が同じ行に出ることを確かめる。
set -u

export PATH="$HOME/.cargo/bin:$PATH"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので実行できない" >&2
  exit 77
fi
if [ ! -f Daihon/Cargo.toml ]; then
  echo "NG: Daihon/Cargo.toml が無い"
  exit 1
fi

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

(cd Daihon && tar cf - --exclude=./target .) | (mkdir -p "${T}/d" && cd "${T}/d" && tar xf -)

f="${T}/d/examples/v2/daihon/spikes/global-hotkey.md"
if [ ! -f "${f}" ]; then
  echo "NG: 写しに examples/v2/daihon/spikes/global-hotkey.md が無い"
  exit 1
fi
if ! grep -q '^deadline:' "${f}"; then
  echo "NG: 写しの global-hotkey.md に deadline: の行が無い"
  exit 1
fi
sed 's/^deadline:.*/deadline: 2027-06-30/' "${f}" > "${f}.new" && mv "${f}.new" "${f}"
if ! grep -q '^deadline: 2027-06-30$' "${f}"; then
  echo "NG: 写しの deadline: の行を書き換えられなかった"
  exit 1
fi

(cd "${T}/d" && CARGO_TARGET_DIR="${T}/t" cargo test --locked > "${T}/out.txt" 2>&1)
code=$?
echo "test=${code}"

ok=1
if [ "${code}" -eq 0 ]; then
  echo "NG: 近い期限を書いても cargo test --locked が test=0 で通った"
  ok=0
fi
if ! grep -F 'examples/v2/daihon/spikes/global-hotkey.md' "${T}/out.txt" | grep -q '期限'; then
  echo "NG: 出力に examples/v2/daihon/spikes/global-hotkey.md と 期限 の両方を含む行が無い"
  ok=0
else
  grep -F 'examples/v2/daihon/spikes/global-hotkey.md' "${T}/out.txt" | grep '期限' | head -3
fi

[ "${ok}" -eq 1 ] || exit 1
exit 0
