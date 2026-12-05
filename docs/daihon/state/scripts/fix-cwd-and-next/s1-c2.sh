#!/usr/bin/env bash
# daihon-check: fix-cwd-and-next/s1-c2
# def-hash: sha256:08078433b336453b7023426feae1ca6d02fbda5d7f964939c7d55aec99d47bf1
# 見本の台本を一時フォルダに写してそこへ移り、kantoku spike list / manual を --root の有る無しで打ち、
# 2 組とも終了コードと標準出力が同じか、spike list が終了コード 0 で global-hotkey と notify-permission を出すかを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if [ ! -d "${src}" ]; then echo "Daihon/examples/v2 が見つからない"; exit 77; fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-rootless"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1

kantoku spike list > "${d}/spike-a.out" 2> "${d}/spike-a.err"; spike_a=$?
kantoku spike list --root . > "${d}/spike-b.out" 2> "${d}/spike-b.err"; spike_b=$?
kantoku manual > "${d}/manual-a.out" 2> "${d}/manual-a.err"; manual_a=$?
kantoku manual --root . > "${d}/manual-b.out" 2> "${d}/manual-b.err"; manual_b=$?

echo "spike list: 終了コード ${spike_a}（--root なし） / ${spike_b}（--root .）"
echo "manual: 終了コード ${manual_a}（--root なし） / ${manual_b}（--root .）"

fail=0
ng() { echo "NG: $1"; fail=1; }

# 1. spike list: --root の有る無しで終了コードと標準出力が同じ
if [ "${spike_a}" -ne "${spike_b}" ]; then
  ng "spike list の終了コードが違う（なし ${spike_a} / あり ${spike_b}）"
  sed -n '1,5p' "${d}/spike-a.err"
fi
if ! cmp -s "${d}/spike-a.out" "${d}/spike-b.out"; then
  ng "spike list の標準出力が --root の有る無しで違う"
  diff "${d}/spike-a.out" "${d}/spike-b.out" | sed -n '1,20p'
fi

# 2. manual: --root の有る無しで終了コードと標準出力が同じ
if [ "${manual_a}" -ne "${manual_b}" ]; then
  ng "manual の終了コードが違う（なし ${manual_a} / あり ${manual_b}）"
  sed -n '1,5p' "${d}/manual-a.err"
fi
if ! cmp -s "${d}/manual-a.out" "${d}/manual-b.out"; then
  ng "manual の標準出力が --root の有る無しで違う"
  diff "${d}/manual-a.out" "${d}/manual-b.out" | sed -n '1,20p'
fi

# 3. kantoku spike list（--root なし）は終了コード 0 で、標準出力に global-hotkey と notify-permission がある
if [ "${spike_a}" -ne 0 ]; then
  ng "kantoku spike list の終了コードが ${spike_a}"
fi
grep -q 'global-hotkey' "${d}/spike-a.out" || ng "kantoku spike list の標準出力に global-hotkey が無い"
grep -q 'notify-permission' "${d}/spike-a.out" || ng "kantoku spike list の標準出力に notify-permission が無い"

if [ "${fail}" -ne 0 ]; then exit 1; fi
echo "ok: 2 組とも --root の有る無しで同じで、spike list は終了コード 0 で global-hotkey と notify-permission を出す"
exit 0
