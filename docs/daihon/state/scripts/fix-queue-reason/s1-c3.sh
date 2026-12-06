#!/usr/bin/env bash
# daihon-check: fix-queue-reason/s1-c3
# def-hash: sha256:b1ecb9e1d152f782100f17ad7cd7b28ade121e8672d61eee5fdb3ca2a4fe9f65
# reason の無い項目 2 つ（落ちている session-handoff/s2-c1 と、通っている session-start/s1-c1）
# のうち、落ちているほうだけが順番待ちに数えられることを確かめる。

ROOT="$(pwd)"

if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "見本 Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/daihon" ]; then
  echo "daihon の実行ファイル .tools/bin/daihon が無いので確かめられない"
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

if ! cp -R "${ROOT}/Daihon/examples/v2" "${D}/w"; then
  echo "NG: 見本を一時フォルダに写せない"
  exit 1
fi

cat > "${D}/w/daihon/state/fix-queue.json" <<'EOF'
{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T10:00:00+09:00"},{"scenario":"session-start","checks":["s1-c1"],"at":"2026-12-06T10:00:00+09:00"}]}
EOF

out="$(cd "${D}/w" && PATH="${ROOT}/.tools/bin:${PATH}" daihon view --out "${D}/page.html" 2>&1)"
code=$?
printf '%s\n' "${out}"
echo "daihon view exit=${code}"

if [ ! -f "${D}/page.html" ]; then
  echo "NG: daihon view で page.html が書き出されない（exit=${code}）"
  exit 1
fi

if ! grep -qF '修正ループの順番待ち <b>1</b> 件' "${D}/page.html"; then
  found="$(grep -o '修正ループの順番待ち[^件]*件' "${D}/page.html" | head -n 1)"
  echo "NG: page.html に「修正ループの順番待ち <b>1</b> 件」が無い（見つかったもの: ${found:-なし}）"
  exit 1
fi

echo "OK: page.html に「修正ループの順番待ち <b>1</b> 件」がある"
exit 0
