#!/usr/bin/env bash
# daihon-check: browser-view/s1-c19
# def-hash: sha256:502e9c1b0731eb851cecfbc5674829e910b7ad5b057eb740d9c4f507cfd925bc
# 人の確認 s2-c2 を通す → 見出しを書き換える → すること・こうなれば OK を足す、の各時点の stale_checks を確かめる
set -u
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for t in daihon jq perl git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "SKIP: ${t} が無い"; exit 77; }
done
src="$(pwd)/Daihon/examples/v2"
[ -d "${src}" ] || { echo "SKIP: Daihon/examples/v2 が無い"; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
w="${d}/try-view-hash"
cp -R "${src}" "${w}" || exit 1
cd "${w}" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "FAIL: git の準備に失敗"; exit 1; }

fail() { echo "FAIL: $*"; exit 1; }

daihon status --json > s0.json || fail "daihon status (s0) が失敗"
daihon check done-notify s2-c2 --pass || fail "daihon check done-notify s2-c2 --pass が失敗"
daihon status --json > s1.json || fail "daihon status (s1) が失敗"
perl -0pi -e 's/(s2-c2: [^\n]*\n(?:  - [^\n]*\n)*?  - title: )[^\n]*/${1}見出しを書き換えた/' daihon/scenarios/done-notify.md
n="$(grep -c '見出しを書き換えた' daihon/scenarios/done-notify.md)"
[ "${n}" = "1" ] || fail "grep -c が 1 ではなく ${n}（見本の s2-c2 に title の補助行が無い）"
daihon status --json > s2.json || fail "daihon status (s2) が失敗"
perl -0pi -e 's/(s2-c2: [^\n]*\n)/${1}  - steps: 失敗するコマンドを見張る, 通知センターを開く\n  - ok: 題名と本文に、失敗と終了コードが読める大きさで出ている\n/' daihon/scenarios/done-notify.md
daihon status --json > s3.json || fail "daihon status (s3) が失敗"

# s0: stale_checks があるのは session-handoff の s1-c1 だけ
s0="$(jq -c '[.scenarios[] | select((.stale_checks // []) | length > 0) | {id, s: (.stale_checks | sort)}]' s0.json)"
[ "${s0}" = '[{"id":"session-handoff","s":["s1-c1"]}]' ] || fail "s0.json の stale_checks が期待と違う: ${s0}"

dn() { jq -c '[.scenarios[] | select(.id == "done-notify") | (.stale_checks // []) | sort] | .[0]' "$1"; }
v="$(dn s1.json)"; [ "${v}" = "[]" ] || fail "s1.json の done-notify の stale_checks が空でない: ${v}"
v="$(dn s2.json)"; [ "${v}" = "[]" ] || fail "s2.json の done-notify の stale_checks が空でない: ${v}"
v="$(dn s3.json)"; [ "${v}" = '["s2-c2"]' ] || fail "s3.json の done-notify の stale_checks が s2-c2 だけでない: ${v}"

echo "OK"
exit 0
