#!/usr/bin/env bash
# daihon-check: write-close-and-allow/s1-c1
# def-hash: sha256:8b6a04e1a7d3892bea0163e186ba7db9ca8972d34153fd0b398b687ae51110b2
# 対話中の人の記録（daihon check・daihon approve）は、sakka write の締めで注意されず「人の記録」として出る。
set -u

# 目印（DAIHON_AGENT）があるときは、外さずに何も変えないまま終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
BIN="${ROOT}/.tools/bin"
for t in daihon sakka; do
  if [ ! -x "${BIN}/${t}" ]; then
    echo "NG: ${t} の実行ファイルが ${BIN} に無いので、この環境では確かめられない"
    exit 77
  fi
done
if ! command -v git >/dev/null 2>&1; then
  echo "NG: git が無いので、この環境では確かめられない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

d="$(mktemp -d)"
BG=""
cleanup() {
  if [ -n "${BG}" ]; then
    kill "${BG}" 2>/dev/null
    wait "${BG}" 2>/dev/null
  fi
  rm -rf "${d}"
}
trap cleanup EXIT

W="${d}/w"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" && cd "${W}/app" \
  && git init -q && git add -A \
  && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base
if [ $? -ne 0 ]; then
  echo "NG: 試験用の写しの準備に失敗した"
  exit 1
fi

# 人が別の端末で記録する代わりの、目印の無い裏のシェル
(
  i=0
  while [ ! -e "${W}/go" ] && [ "${i}" -lt 300 ]; do sleep 0.2; i=$((i+1)); done
  if [ -e "${W}/go" ]; then
    cd "${W}/app" \
      && PATH="${BIN}:${PATH}" daihon check done-notify s2-c2 --pass --device test-display \
      && PATH="${BIN}:${PATH}" daihon approve persona two-machine-dev
    echo $? > "${W}/done"
  fi
) > "${W}/bg.txt" 2>&1 &
BG=$!

SAKKA_AGENT_CMD="sh -c 'touch ${W}/go; i=0; until [ -e ${W}/done ] || [ \$i -ge 300 ]; do sleep 0.2; i=\$((i+1)); done'" \
  PATH="${BIN}:${PATH}" sakka write --root . --no-commit > "${W}/out1.txt" 2>&1
echo $? > "${W}/out1.code"

wait "${BG}" 2>/dev/null
BG=""

ok=1
done_v="$(cat "${W}/done" 2>/dev/null | tr -d '[:space:]')"
code_v="$(cat "${W}/out1.code" 2>/dev/null | tr -d '[:space:]')"
if [ "${done_v}" != "0" ]; then
  echo "NG: done の中身が 0 でない（${done_v:-無し}）: $(tr '\n' ' ' < "${W}/bg.txt" 2>/dev/null)"
  ok=0
fi
if [ "${code_v}" != "0" ]; then
  echo "NG: sakka write の終了コード（out1.code）が 0 でない（${code_v:-無し}）"
  ok=0
fi
if grep -q "Sakka が書かない場所" "${W}/out1.txt"; then
  echo "NG: out1.txt に「Sakka が書かない場所」を含む行がある"
  ok=0
fi
if ! grep -q "人の記録" "${W}/out1.txt"; then
  echo "NG: out1.txt に「人の記録」を含む行が無い"
  ok=0
fi
for f in daihon/state/scenarios/done-notify.json daihon/state/approvals.json; do
  if ! grep -qF "${f}" "${W}/out1.txt"; then
    echo "NG: out1.txt に ${f} が出ていない"
    ok=0
  fi
done

if [ "${ok}" -ne 1 ]; then
  echo "--- out1.txt"
  cat "${W}/out1.txt"
  exit 1
fi
echo "OK: 人の記録は注意に入らず、「人の記録」の行と done-notify.json・approvals.json が出た"
exit 0
