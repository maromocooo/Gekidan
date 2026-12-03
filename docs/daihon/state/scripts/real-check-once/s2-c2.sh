#!/usr/bin/env bash
# daihon-check: real-check-once/s2-c2
# def-hash: sha256:1861fc5e65162234e3ef5ab6141d354d21e8b08c10829b2687bc1cd34c45ca39
# s1-c1・s1-c2・s2-c1 と同じ準備と操作（見本の done-notify の s1-c1 から土台確認の記録を外し、
# daihon check done-notify s1-c1 --pass --device 'macOS のノート PC' で記録する）のあと、
# kantoku manual の done-notify の人の確認に s1-c1 が出ず（残るのは s2-c2 だけ）、
# daihon view --out page2.html の「あなたがやること」にも s1-c1 の操作が出ないかを確かめる。
set -u
root="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/Gekidan/.tools/node/bin:${HOME}/.cargo/bin:${PATH}"
for t in daihon kantoku jq git sed awk; do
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
# s1-c1・s1-c2・s2-c1 の操作（続けて行う前の手順）
kantoku manual --root . >/dev/null 2>&1 || { echo "NG: kantoku manual が失敗した"; exit 1; }
daihon view --out page.html >/dev/null 2>&1 || { echo "NG: daihon view --out が失敗した"; exit 1; }
sed -e 's/<[^>]*>/ /g' page.html > page.txt || exit 1
daihon check done-notify s1-c1 --pass --device 'macOS のノート PC' >/dev/null 2>&1 || { echo "NG: daihon check done-notify s1-c1 --pass が失敗した"; exit 1; }

# このチェックの操作
out="$(kantoku manual --root . 2>&1)"
code=$?
echo "${out}"
[ "${code}" -eq 0 ] || { echo "NG: kantoku manual の終了コード ${code}"; exit 1; }
daihon view --out page2.html >/dev/null 2>&1 || { echo "NG: daihon view --out page2.html が失敗した"; exit 1; }
sed -e 's/<[^>]*>/ /g' page2.html > page2.txt || exit 1

fail=0
# kantoku manual の done-notify の欄
sec="$(printf '%s\n' "${out}" | awk '/^■ /{on=($2=="done-notify:")} on')"
if [ -n "${sec}" ]; then
  if printf '%s\n' "${sec}" | grep -q 's1-c1'; then
    echo "NG: kantoku manual の done-notify の欄に s1-c1 が出ている"; fail=1
  fi
  items="$(printf '%s\n' "${sec}" | grep -oE '^[[:space:]]*- [a-z0-9]+-c[0-9]+ ' | sed -e 's/^[[:space:]]*- //' -e 's/ $//' | sort -u | tr '\n' ' ')"
  echo "done-notify の人の確認: ${items}"
  [ "${items}" = "s2-c2 " ] || { echo "NG: done-notify の人の確認として残るのが s2-c2 だけでない（${items}）"; fail=1; }
else
  echo "NG: kantoku manual に done-notify の欄が無い（s2-c2 が残るはず）"; fail=1
fi
if printf '%s\n' "${out}" | grep -qF 'daihon check done-notify s1-c1'; then
  echo "NG: kantoku manual に done-notify の s1-c1 の記録コマンドが出ている"; fail=1
fi

# page2.txt の「あなたがやること」の欄（次の見出し「前回見たときからの変更」か「進み具合」まで）
todo="$(awk '
  /あなたがやること/ && !done { on=1 }
  on && /^[[:space:]]*(前回見たときからの変更|進み具合)[[:space:]]*$/ { on=0; done=1 }
  on { print }
' page2.txt)"
[ -n "${todo}" ] || { echo "NG: page2.txt に「あなたがやること」の欄が無い"; exit 1; }
if printf '%s\n' "${todo}" | grep -q '通知を許可していない状態で'; then
  echo "NG: 「あなたがやること」に s1-c1 の操作（通知を許可していない状態で…）が出ている"; fail=1
fi
if printf '%s\n' "${todo}" | grep -qF 'sample-cli watch demo -- sleep 1'; then
  echo "NG: 「あなたがやること」に s1-c1 の操作（sample-cli watch demo -- sleep 1）が出ている"; fail=1
fi
if printf '%s\n' "${todo}" | grep -q 'done-notify · s1-c1'; then
  echo "NG: 「あなたがやること」に done-notify の s1-c1 のカードが出ている"; fail=1
fi
if printf '%s\n' "${todo}" | grep -qF 'daihon check done-notify s1-c1'; then
  echo "NG: 「あなたがやること」に done-notify の s1-c1 の記録コマンドが出ている"; fail=1
fi

[ "${fail}" -eq 0 ] || exit 1
echo "OK"
exit 0
