#!/usr/bin/env bash
# daihon-check: daemon-auto-fix/s4-c1
# def-hash: sha256:1eb9d127735b3d199d610374d6a7c826ec15c7c46aa9e449522c2415159c8942
# 目印 DAIHON_AGENT があると auto-fix の書き換えを受け付けず、登録はデーモンを起こし直しても続く
set -u

ROOT="$(pwd)"
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT のあるシェルなので、目印の無いシェルの手順を確かめられない"
  exit 77
fi
if ! command -v jq >/dev/null 2>&1; then
  echo "jq が無いので確かめられない"
  exit 77
fi
if [ ! -x "${ROOT}/.tools/bin/kantoku" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "kantoku か Daihon/examples/v2 が無いので確かめられない"
  exit 77
fi

T="$(mktemp -d)"
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

cleanup() {
  kantoku daemon stop >/dev/null 2>&1 || true
  cd / || true
  rm -rf "${T}"
}
trap cleanup EXIT

# 準備 A
mkdir -p "${T}/s"
cp -R "${ROOT}/Daihon/examples/v2" "${T}/w"
printf '%s\n' '{"daihon":2,"entries":[{"scenario":"session-handoff","checks":["s2-c1"],"at":"2026-12-06T00:00:00+09:00"}]}' > "${T}/w/daihon/state/fix-queue.json"
cd "${T}/w" || { echo "NG: 作業フォルダに入れない"; exit 1; }
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: 準備の commit ができない"; exit 1; }

cat > "${T}/fix.sh" <<FIX
#!/bin/sh
echo call >> "${T}/calls"
echo "\${DAIHON_AGENT:-}" >> "${T}/marks"
touch fixed.txt
echo "KANTOKU_SUMMARY: fixed.txt を足した"
FIX
cat > "${T}/noop.sh" <<NOOP
#!/bin/sh
echo call >> "${T}/calls"
echo "KANTOKU_SUMMARY: 何も変えていない"
NOOP
printf '%s\n' '{"runs_per_day":5,"run_time":"40s","poll":"1s"}' > "${T}/s/auto-fix.json"

# 何も回らないように上限の設定を消す
rm "${T}/s/auto-fix.json"

if ! kantoku daemon start >"${T}/start.out" 2>&1; then
  echo "NG: kantoku daemon start が失敗した: $(tail -n 3 "${T}/start.out" | tr '\n' ' ')"
  exit 1
fi

fail=0

# 目印つきの書き換えは受け付けない、目印の無い書き換えは通る
check_marked() {
  # $1: 名前, $2: 終了コード, $3: 出力のファイル
  if [ "$2" = "0" ]; then
    echo "NG: 目印つきの $1 が exit=0 で終わった"
    fail=1
  fi
  if ! grep -q 'DAIHON_AGENT' "$3"; then
    echo "NG: 目印つきの $1 の出力に DAIHON_AGENT が無い: $(tail -n 3 "$3" | tr '\n' ' ')"
    fail=1
  fi
}
check_plain() {
  if [ "$2" != "0" ]; then
    echo "NG: 目印の無い $1 が exit=$2 で終わった: $(tail -n 3 "$3" | tr '\n' ' ')"
    fail=1
  fi
}

DAIHON_AGENT=caller-x kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" >"${T}/m1.out" 2>&1
check_marked "--enable" "$?" "${T}/m1.out"
kantoku daemon status --json > "${T}/st1.json" 2>/dev/null

kantoku auto-fix --enable --worker "cmd:sh ${T}/noop.sh" >"${T}/p1.out" 2>&1
check_plain "--enable" "$?" "${T}/p1.out"

kantoku daemon stop >/dev/null 2>&1
if ! kantoku daemon start >"${T}/start2.out" 2>&1; then
  echo "NG: 2 回目の kantoku daemon start が失敗した: $(tail -n 3 "${T}/start2.out" | tr '\n' ' ')"
  exit 1
fi
kantoku daemon status --json > "${T}/st2.json" 2>/dev/null

DAIHON_AGENT=caller-x kantoku auto-fix --disable >"${T}/m2.out" 2>&1
check_marked "--disable" "$?" "${T}/m2.out"
DAIHON_AGENT=caller-x kantoku auto-fix --resume >"${T}/m3.out" 2>&1
check_marked "--resume" "$?" "${T}/m3.out"
DAIHON_AGENT=caller-x kantoku auto-fix --release session-handoff >"${T}/m4.out" 2>&1
check_marked "--release" "$?" "${T}/m4.out"
kantoku daemon status --json > "${T}/st3.json" 2>/dev/null

kantoku auto-fix --disable >"${T}/p2.out" 2>&1
check_plain "--disable" "$?" "${T}/p2.out"
kantoku daemon status --json > "${T}/st4.json" 2>/dev/null

kantoku daemon stop >/dev/null 2>&1

w_real="$(cd "${T}/w" && pwd -P)"

r1="$(jq -c '.auto_fix.repos' "${T}/st1.json" 2>/dev/null)"
if [ "${r1}" != "[]" ]; then
  echo "NG: st1.json の .auto_fix.repos が [] でない（${r1}）"
  fail=1
fi
for n in 2 3; do
  f="${T}/st${n}.json"
  len="$(jq '.auto_fix.repos | length' "${f}" 2>/dev/null)"
  root="$(jq -r '.auto_fix.repos[0].root' "${f}" 2>/dev/null)"
  if [ "${len}" != "1" ]; then
    echo "NG: st${n}.json の .auto_fix.repos が 1 つでない（$(jq -c '.auto_fix.repos' "${f}" 2>/dev/null)）"
    fail=1
  elif [ "${root}" != "${w_real}" ]; then
    echo "NG: st${n}.json の .auto_fix.repos[0].root が作業フォルダと違う（${root}）"
    fail=1
  fi
done
r4="$(jq -c '.auto_fix.repos' "${T}/st4.json" 2>/dev/null)"
if [ "${r4}" != "[]" ]; then
  echo "NG: st4.json の .auto_fix.repos が [] でない（${r4}）"
  fail=1
fi

exit "${fail}"
