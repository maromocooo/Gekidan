#!/usr/bin/env bash
# daihon-check: approve-commit/s2-c4
# def-hash: sha256:ae964e4921c1654a5b34ffa2ee96e54101ec69d132515082ea4ad88008f21848
# デーモンの印の pid が動いているあいだは commit せずコマンドを出し、印が古ければ commit する

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が付いているので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT

fail=0
ng() { echo "NG: $*"; fail=1; }

# 準備 A
cp -R "${ROOT}/Daihon/examples/v2" "${D}/app" || { echo "NG: 見本を写せない"; exit 1; }
cd "${D}/app" || { echo "NG: 写した先に入れない"; exit 1; }
printf '\n[commit]\napprovals = true\n' >> .daihon.toml
git init -q -b dev && git add -A \
  && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 準備の commit に失敗した"; exit 1; }
export PATH="${ROOT}/.tools/bin:${PATH}" GIT_AUTHOR_NAME=approver GIT_AUTHOR_EMAIL=approver@example.invalid GIT_COMMITTER_NAME=approver GIT_COMMITTER_EMAIL=approver@example.invalid

# 動いているプロセス（このシェル）の印を置く
mkdir -p .kantoku && printf '{"pid":%s,"scenario":"x","started_at":"2026-12-08T00:00:00+09:00","ends_by":"2099-01-01T00:00:00+09:00"}\n' $$ > .kantoku/auto-fix-running.json

daihon approve persona two-machine-dev > "${D}/out1.txt" 2>&1
code1=$?
echo "exit1=${code1}"
[ "${code1}" -eq 0 ] || ng "1 回目の daihon approve の終了コードが ${code1}"

cnt1="$(git rev-list --count HEAD 2>/dev/null)"
[ "${cnt1}" = "1" ] || ng "1 回目のあとの commit の数が 1 でない（${cnt1}）"

grep -qF 'kantoku' "${D}/out1.txt" || ng "out1.txt に kantoku が無い"
grep -qF 'git commit' "${D}/out1.txt" || ng "out1.txt に git commit が無い"
grep -qF 'daihon/state/approvals.json' "${D}/out1.txt" || ng "out1.txt に daihon/state/approvals.json が無い"

# 終わったプロセスの番号に印を書き換える
sh -c 'exit 0' & wait $!; DEAD=$!
printf '{"pid":%s,"scenario":"x","started_at":"2026-12-08T00:00:00+09:00","ends_by":"2099-01-01T00:00:00+09:00"}\n' "${DEAD}" > .kantoku/auto-fix-running.json

daihon approve persona two-machine-dev > "${D}/out2.txt" 2>&1
code2=$?
echo "exit2=${code2}"
[ "${code2}" -eq 0 ] || ng "2 回目の daihon approve の終了コードが ${code2}"

cnt2="$(git rev-list --count HEAD 2>/dev/null)"
[ "${cnt2}" = "2" ] || ng "2 回目のあとの commit の数が 2 でない（${cnt2}）"

files="$(git show --name-only --format= HEAD 2>/dev/null | sed '/^$/d')"
[ "${files}" = "daihon/state/approvals.json" ] \
  || ng "HEAD の commit のファイルが daihon/state/approvals.json の 1 つだけでない（$(printf '%s' "${files}" | head -3 | tr '\n' ' ')）"

if [ "${fail}" -ne 0 ]; then
  echo "--- out1.txt ---"; cat "${D}/out1.txt"
  echo "--- out2.txt ---"; cat "${D}/out2.txt"
  exit 1
fi
echo "OK"
exit 0
