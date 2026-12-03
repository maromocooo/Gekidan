#!/usr/bin/env bash
# daihon-check: real-check-once/s1-c1
# def-hash: sha256:d3374ad64b6c940884223175c1e07369f92dc7e86fc1b2774721b23ce957facb
# 見本の done-notify の s1-c1 から土台確認の記録を外して kantoku manual を出し、
# s1-c1 が 1 回だけ（土台確認を兼ねる印つき、--foundation の無い記録の形）で載るかを確かめる。
set -u
root="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"
for t in kantoku jq git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "道具が無い: ${t}"; exit 77; }
done
[ -d "${root}/Daihon/examples/v2" ] || { echo "見本が無い: Daihon/examples/v2"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-realonce"
cp -R "${root}/Daihon/examples/v2" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || exit 1
jq 'del(.checks["s1-c1"])' daihon/state/scenarios/done-notify.json > dn.json && mv dn.json daihon/state/scenarios/done-notify.json || exit 1
out="$(kantoku manual --root . 2>&1)"
code=$?
echo "${out}"
[ "${code}" -eq 0 ] || { echo "NG: kantoku manual の終了コード ${code}"; exit 1; }

# done-notify の欄だけを取り出す
sec="$(printf '%s\n' "${out}" | awk '/^■ /{on=($2=="done-notify:")} on')"
[ -n "${sec}" ] || { echo "NG: done-notify の欄が無い"; exit 1; }

n="$(printf '%s\n' "${sec}" | grep -cE '^[[:space:]]*- s1-c1 ')"
[ "${n}" -eq 1 ] || { echo "NG: done-notify の s1-c1 が ${n} 回載っている（1 回であるべき）"; exit 1; }

# s1-c1 の項目（次の「- 」で始まる項目まで）に土台の印があるか
item="$(printf '%s\n' "${sec}" | awk '/^[[:space:]]*- s1-c1 /{on=1; print; next} on && /^[[:space:]]*- [a-z0-9]+-c[0-9]+ /{on=0} on')"
printf '%s\n' "${item}" | grep -q '土台' || { echo "NG: s1-c1 に土台の確認も兼ねる印が無い"; exit 1; }

printf '%s\n' "${sec}" | grep -qF 'daihon check done-notify s1-c1 --pass' || { echo "NG: daihon check done-notify s1-c1 --pass の形の記録コマンドが無い"; exit 1; }
if printf '%s\n' "${sec}" | grep -E 'daihon check done-notify s1-c1 ' | grep -q -- '--foundation'; then
  echo "NG: s1-c1 の記録コマンドに --foundation が付いている"; exit 1
fi
echo "OK"
exit 0
