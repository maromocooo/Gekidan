#!/usr/bin/env bash
# daihon-check: fix-queue-request/s1-c2
# def-hash: sha256:2b51fe7026f13eddfb6b1183940ea559383557c2d6e9771b6b456176285fb5e5
# 作るとして入れられないシナリオ 6 つに --enqueue を打ち、断られ方と順番待ちのファイルができないことを確かめる。
set -u

if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "目印 DAIHON_AGENT がある環境では、目印の無いシェルが要るこのチェックは実行できない"
  exit 77
fi

ROOT="$(pwd)"
if [ ! -x "${ROOT}/.tools/bin/kantoku" ]; then
  echo "kantoku の実行ファイルが .tools/bin に無い"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

cp -R "${ROOT}/Daihon/examples/v2" "${d}/w" || { echo "NG: 見本 Daihon/examples/v2 を写せない"; exit 1; }
cd "${d}/w" || exit 1
git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base \
  || { echo "NG: 写した見本で git commit できない"; exit 1; }

export PATH="${ROOT}/.tools/bin:${PATH}"
fail=0

run_enqueue() {
  kantoku fix --enqueue "$1" 2>&1
  echo "exit=$?"
}

o_archive="$(run_enqueue session-archive)"
o_hotkey="$(run_enqueue hotkey-resume)"
o_handoff="$(run_enqueue session-handoff)"
o_done="$(run_enqueue done-notify)"
o_cloud="$(run_enqueue cloud-sync)"
o_nosuch="$(run_enqueue no-such-scenario)"

for name in archive hotkey handoff done cloud nosuch; do
  eval "out=\"\${o_${name}}\""
  echo "--- ${name} ---"
  printf '%s\n' "${out}"
done

check_nonzero() {
  # $1: シナリオ名, $2: 出力
  local code
  code="$(printf '%s\n' "$2" | grep '^exit=' | tail -n 1 | sed 's/^exit=//')"
  if [ -z "${code}" ] || [ "${code}" = "0" ]; then
    echo "NG: $1 の --enqueue が exit=0 で終わった（0 でない終了コードを期待）"
    fail=1
  fi
}

check_nonzero session-archive "${o_archive}"
check_nonzero hotkey-resume "${o_hotkey}"
check_nonzero session-handoff "${o_handoff}"
check_nonzero done-notify "${o_done}"
check_nonzero cloud-sync "${o_cloud}"
check_nonzero no-such-scenario "${o_nosuch}"

printf '%s\n' "${o_archive}" | grep -q '詳細' \
  || { echo "NG: session-archive の出力に「詳細」が無い"; fail=1; }
printf '%s\n' "${o_hotkey}" | grep -q 'spike:global-hotkey' \
  || { echo "NG: hotkey-resume の出力に spike:global-hotkey が無い"; fail=1; }
printf '%s\n' "${o_handoff}" | grep -q 'session-start' \
  || { echo "NG: session-handoff の出力に session-start が無い"; fail=1; }
printf '%s\n' "${o_handoff}" | grep -q 'two-machine-dev' \
  || { echo "NG: session-handoff の出力に two-machine-dev が無い"; fail=1; }
printf '%s\n' "${o_handoff}" | grep -q '承認' \
  || { echo "NG: session-handoff の出力に「承認」が無い"; fail=1; }
printf '%s\n' "${o_cloud}" | grep -q '見送り' \
  || { echo "NG: cloud-sync の出力に「見送り」が無い"; fail=1; }

if [ -e "daihon/state/fix-queue.json" ]; then
  echo "NG: daihon/state/fix-queue.json ができている"
  fail=1
fi

exit "${fail}"
