#!/usr/bin/env bash
# daihon-check: linux-leftover-check/s1-c1
# def-hash: sha256:8fd1c2035b8820ecea04c29acb6658142df58e860109eaf4248eef1ce40e1bda
# 何もせず 0 で終わる偽の kill を PATH の先頭に置いて、
# no_leftovers_when_the_background_child_was_waited_for のテストが通るかを見る。
set -u

if ! command -v cargo >/dev/null 2>&1; then
  if [ -x "${HOME}/.cargo/bin/cargo" ]; then
    PATH="${HOME}/.cargo/bin:${PATH}"
  else
    echo "cargo が見つからないため、この環境では実行できない"
    exit 77
  fi
fi

if [ ! -d Kantoku ]; then
  echo "NG: Kantoku/ が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

mkdir -p "${d}/bin"
cat > "${d}/bin/kill" <<'EOF'
#!/bin/sh
exit 0
EOF
chmod +x "${d}/bin/kill"

# cargo の場所を先に決めてから、偽の kill を PATH の先頭に足す
cargo_bin="$(command -v cargo)"
out="${d}/out.txt"
(
  cd Kantoku || exit 1
  PATH="${d}/bin:${PATH}" "${cargo_bin}" test -p kantoku-core --lib no_leftovers_when_the_background_child_was_waited_for
) > "${out}" 2>&1
code=$?

cat "${out}"

ng=0
if [ "${code}" -ne 0 ]; then
  echo "NG: cargo test の終了コードが 0 でない（${code}）"
  ng=1
fi
if ! grep -Eq 'no_leftovers_when_the_background_child_was_waited_for \.\.\. ok' "${out}"; then
  echo "NG: 「no_leftovers_when_the_background_child_was_waited_for ... ok」の行が無い"
  ng=1
fi
if ! grep -Fq 'test result: ok. 1 passed' "${out}"; then
  echo "NG: 「test result: ok. 1 passed」が無い"
  ng=1
fi
if grep -q 'FAILED' "${out}"; then
  echo "NG: 出力に FAILED の行がある"
  ng=1
fi

exit "${ng}"
