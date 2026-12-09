#!/usr/bin/env bash
# daihon-check: example-deadline-steady/s3-c2
# def-hash: sha256:659b1b69fd54df4403d69acedd0d71283bd401448ce033e899c560006359f144
# Kantoku と Sakka を target を除いてそれぞれ写し、写しの先行調査の期限を近い日付にしてから
# cargo test --locked を回し、どちらも落ちることと、落ちた出力に書き換えたファイルのパスと「期限」が同じ行に出ることを確かめる。
set -u

export PATH="$HOME/.cargo/bin:$PATH"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので実行できない" >&2
  exit 77
fi
for r in Kantoku Sakka; do
  if [ ! -f "${r}/Cargo.toml" ]; then
    echo "NG: ${r}/Cargo.toml が無い"
    exit 1
  fi
done

T="$(mktemp -d)"
trap 'rm -rf "${T}"' EXIT

(cd Kantoku && tar cf - --exclude=./target .) | (mkdir -p "${T}/k" && cd "${T}/k" && tar xf -)
(cd Sakka && tar cf - --exclude=./target .) | (mkdir -p "${T}/s" && cd "${T}/s" && tar xf -)

K1="crates/kantoku-cli/tests/fixtures/daihon-v2/daihon/spikes/global-hotkey.md"
K2="crates/kantoku-core/tests/fixtures/daihon/v2-example/daihon/spikes/notify-permission.md"
S1="tests/fixtures/example-v2/daihon/spikes/global-hotkey.md"

near() {
  f="$1"
  if [ ! -f "${f}" ]; then
    echo "NG: 写しに ${f} が無い"
    exit 1
  fi
  if ! grep -q '^deadline:' "${f}"; then
    echo "NG: 写しの ${f} に deadline: の行が無い"
    exit 1
  fi
  sed 's/^deadline:.*/deadline: 2027-06-30/' "${f}" > "${f}.new" && mv "${f}.new" "${f}"
  if ! grep -q '^deadline: 2027-06-30$' "${f}"; then
    echo "NG: 写しの ${f} の deadline: の行を書き換えられなかった"
    exit 1
  fi
}
near "${T}/k/${K1}"
near "${T}/k/${K2}"
near "${T}/s/${S1}"

(cd "${T}/k" && CARGO_TARGET_DIR="${T}/kt" cargo test --locked > "${T}/k-out.txt" 2>&1)
kcode=$?
echo "kantoku=${kcode}"
(cd "${T}/s" && CARGO_TARGET_DIR="${T}/st" cargo test --locked > "${T}/s-out.txt" 2>&1)
scode=$?
echo "sakka=${scode}"

ok=1
if [ "${kcode}" -eq 0 ]; then
  echo "NG: 近い期限を書いても Kantoku の cargo test --locked が終了コード 0 で通った"
  ok=0
fi
if [ "${scode}" -eq 0 ]; then
  echo "NG: 近い期限を書いても Sakka の cargo test --locked が終了コード 0 で通った"
  ok=0
fi
for p in "${K1}" "${K2}"; do
  if ! grep -F "${p}" "${T}/k-out.txt" | grep -q '期限'; then
    echo "NG: Kantoku の出力に ${p} と 期限 の両方を含む行が無い"
    ok=0
  else
    grep -F "${p}" "${T}/k-out.txt" | grep '期限' | head -2
  fi
done
if ! grep -F "${S1}" "${T}/s-out.txt" | grep -q '期限'; then
  echo "NG: Sakka の出力に ${S1} と 期限 の両方を含む行が無い"
  ok=0
else
  grep -F "${S1}" "${T}/s-out.txt" | grep '期限' | head -2
fi

if [ "${ok}" -ne 1 ]; then
  tail -n 20 "${T}/k-out.txt" >&2
  tail -n 20 "${T}/s-out.txt" >&2
  exit 1
fi
exit 0
