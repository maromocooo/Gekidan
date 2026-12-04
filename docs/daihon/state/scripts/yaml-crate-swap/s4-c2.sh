#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s4-c2
# def-hash: sha256:2e970c38be1c13ccf0848e878bf94263a5342a40dc1966c10c64ebc5e71f21dd
# Daihon/examples を一時フォルダに写し、scenarios/02-sample-project-workflow.md の
# title: の行を `title: [試験台` に書き換えてから daihon validate を実行し、
# 落ちずに「YAML front matter の構文エラー」の指摘になることを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if [ ! -d "Daihon/examples/scenarios" ]; then
  echo "NG: Daihon/examples/scenarios が見つからない"
  exit 1
fi
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が無いので daihon を作り直せない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# daihon を作り直す（いまのコードで確かめる）
(cd Daihon && cargo build --release --offline --locked --bin daihon) >"${d}/build.log" 2>&1
bc=$?
if [ "${bc}" -ne 0 ]; then
  echo "NG: daihon の作り直し（cargo build）の終了コードが ${bc}"
  tail -20 "${d}/build.log"
  exit 1
fi
daihon="$(pwd)/Daihon/target/release/daihon"
if [ ! -x "${daihon}" ]; then
  echo "NG: 作り直した daihon が見つからない"
  exit 1
fi

w="${d}/work"
cp -R Daihon/examples "${w}"

f="${w}/scenarios/02-sample-project-workflow.md"
if [ ! -f "${f}" ]; then
  echo "NG: 写しに scenarios/02-sample-project-workflow.md が無い"
  exit 1
fi

# title: の行を `title: [試験台` に書き換える
awk '/^title:/ && !c { print "title: [試験台"; c = 1; next } { print } END { exit (c ? 0 : 1) }' \
  "${f}" >"${d}/tmp" || { echo "NG: 02-sample-project-workflow.md に title: の行が無い"; exit 1; }
mv "${d}/tmp" "${f}"

(cd "${w}" && "${daihon}" validate) >"${d}/out" 2>"${d}/err"
code=$?

echo "--- daihon validate の終了コード: ${code}"
echo "--- 標準出力"
cat "${d}/out"
echo "--- 標準エラー"
cat "${d}/err"
echo "---"

fail=0
if [ "${code}" -ne 1 ]; then
  echo "NG: 終了コードが 1 ではない（${code}）"
  fail=1
fi
if grep -q 'panicked' "${d}/err"; then
  echo "NG: 標準エラーに panicked がある"
  fail=1
fi

cat "${d}/out" "${d}/err" >"${d}/all"
if ! grep -F '02-sample-project-workflow.md' "${d}/all" | grep -qF 'YAML front matter の構文エラー'; then
  echo "NG: 02-sample-project-workflow.md に「YAML front matter の構文エラー」の指摘が無い"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 終了コード 1、標準エラーに panicked なし、02-sample-project-workflow.md に「YAML front matter の構文エラー」の指摘あり"
exit 0
