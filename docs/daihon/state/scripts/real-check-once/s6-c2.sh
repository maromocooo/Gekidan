#!/usr/bin/env bash
# daihon-check: real-check-once/s6-c2
# def-hash: sha256:51e1606a920840b6969b3853f5c18dc2b77c934ae629fef9bf1a1e49711cfc4b
# s6-c1 と同じ下準備（done-notify の土台の人の確認 s1-c1 を先行調査 notify-permission につなぐ）のあと、
# s1-c1 を落ちたと記録しても、先行調査の状態ファイルの shasum が変わらないことを確かめる。
set -u

root="${PWD}"
export PATH="${root}/.tools/bin:${root}/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"

for t in daihon kantoku jq perl git sed shasum; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "SKIP: ${t} が見つからない"
    exit 77
  fi
done
src="${root}/Daihon/examples/v2"
if [ ! -d "${src}" ]; then
  echo "SKIP: Daihon/examples/v2 が無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-realonce-link"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1

# 下準備（s6-c1 と同じ）
git init -q && git add -A && git -c user.name=kantoku -c user.email=kantoku@example.invalid commit -qm base || { echo "NG: 下準備（git）に失敗"; exit 1; }
jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json || { echo "NG: 下準備（jq）に失敗"; exit 1; }
perl -0pi -e 's/(\[foundation\] s1-c1: .*\n  - covers: r1\n)/$1  - spike: notify-permission\n/' daihon/scenarios/done-notify.md || { echo "NG: 下準備（perl）に失敗"; exit 1; }
if ! grep -q -- '- spike: notify-permission' daihon/scenarios/done-notify.md; then
  echo "NG: 下準備で spike の補助行を入れられなかった"
  exit 1
fi
daihon validate >/dev/null 2>&1
kantoku manual --root . > manual.txt 2>&1
daihon view --out page.html >/dev/null 2>&1
sed -e 's/<[^>]*>/ /g' page.html > page.txt 2>/dev/null

spike_state="daihon/state/spikes/notify-permission.json"
if [ ! -f "${spike_state}" ]; then
  echo "NG: ${spike_state} が無い"
  exit 1
fi

before="$(shasum "${spike_state}" | awk '{print $1}')"
echo "前: ${before}"

out="$(daihon check done-notify s1-c1 --fail --reason '許可の確認が出なかった' 2>&1)"
code=$?
echo "${out}"
if [ "${code}" -ne 0 ]; then
  echo "NG: daihon check done-notify s1-c1 --fail が終了コード ${code} で失敗した（記録できていない）"
  exit 1
fi

after="$(shasum "${spike_state}" | awk '{print $1}')"
echo "後: ${after}"

if [ "${before}" != "${after}" ]; then
  echo "NG: 落ちたと記録したら先行調査の状態ファイルの shasum が変わった（${before} → ${after}）"
  cat "${spike_state}"
  exit 1
fi
echo "OK"
exit 0
