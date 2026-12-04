#!/usr/bin/env bash
# daihon-check: yaml-crate-swap/s4-c1
# def-hash: sha256:4961c04e2e676cc22bd89c41165b183bcf3d071b799b760f2db1ad45e5d2f8cf
# Daihon/examples/v2 を一時フォルダに写し、3 つのファイルの front matter を
# 読めない形に書き換えてから daihon validate を実行し、落ちずに指摘になることを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if [ ! -d "Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が見つからない"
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
cp -R Daihon/examples/v2 "${w}"

ss="${w}/daihon/scenarios/session-start.md"
sd="${w}/daihon/personas/solo-dev.md"
dn="${w}/daihon/scenarios/done-notify.md"
for f in "${ss}" "${sd}" "${dn}"; do
  if [ ! -f "${f}" ]; then
    echo "NG: 写しに ${f#"${w}"/} が無い"
    exit 1
  fi
done

# session-start.md の `id: session-start` の行を `id: [session-start` に
awk '$0 == "id: session-start" { print "id: [session-start"; c++; next } { print } END { exit (c > 0 ? 0 : 1) }' \
  "${ss}" >"${d}/tmp" || { echo "NG: session-start.md に id: session-start の行が無い"; exit 1; }
mv "${d}/tmp" "${ss}"

# solo-dev.md の `id: solo-dev` の行を `id: [solo-dev` に
awk '$0 == "id: solo-dev" { print "id: [solo-dev"; c++; next } { print } END { exit (c > 0 ? 0 : 1) }' \
  "${sd}" >"${d}/tmp" || { echo "NG: solo-dev.md に id: solo-dev の行が無い"; exit 1; }
mv "${d}/tmp" "${sd}"

# done-notify.md の front matter の中身を `- done-notify` の 1 行に
awk '
  NR == 1 && $0 == "---" { print; infm = 1; next }
  infm && $0 == "---" { print "- done-notify"; print; infm = 0; closed = 1; next }
  infm { next }
  { print }
  END { exit (closed ? 0 : 1) }
' "${dn}" >"${d}/tmp" || { echo "NG: done-notify.md の front matter を見つけられない"; exit 1; }
mv "${d}/tmp" "${dn}"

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
if ! grep -E 'session-start\.md' "${d}/all" | grep -qF '[V2-DETAIL-FM]'; then
  echo "NG: session-start.md に V2-DETAIL-FM の指摘が無い"
  fail=1
fi
if ! grep -E 'done-notify\.md' "${d}/all" | grep -qF '[V2-DETAIL-FM]'; then
  echo "NG: done-notify.md に V2-DETAIL-FM の指摘が無い"
  fail=1
fi
if ! grep -E 'solo-dev\.md' "${d}/all" | grep -qF '[V2-PERSONA-FM]'; then
  echo "NG: solo-dev.md に V2-PERSONA-FM の指摘が無い"
  fail=1
fi

# 最後に件数の行が出る（標準出力の最後の空でない行）
last="$(awk 'NF { l = $0 } END { print l }' "${d}/out")"
if ! printf '%s\n' "${last}" | grep -qE 'エラー [0-9]+ 件'; then
  echo "NG: 最後の行が件数の行ではない: ${last}"
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 終了コード 1、panicked なし、V2-DETAIL-FM（session-start.md・done-notify.md）と V2-PERSONA-FM（solo-dev.md）の指摘あり、最後に件数の行: ${last}"
exit 0
