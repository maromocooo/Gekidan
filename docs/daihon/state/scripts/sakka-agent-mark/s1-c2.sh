#!/usr/bin/env bash
# daihon-check: sakka-agent-mark/s1-c2
# def-hash: sha256:1aa43408d632d1144da8759668be29e55a8bbb034bcefb359f1a4235bc3d71f9
# sakka add が起動するエージェント（SAKKA_AGENT_ONESHOT_CMD）に、目印 DAIHON_AGENT=sakka-agent が付く。
set -u

# 目印（DAIHON_AGENT）があるときは、外さずに何も変えないまま終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
BIN="${ROOT}/.tools/bin"
if [ ! -x "${BIN}/sakka" ]; then
  echo "NG: sakka の実行ファイルが ${BIN} に無いので、この環境では確かめられない"
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "NG: git が無いので、この環境では確かめられない"
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ]; then
  echo "NG: Daihon/examples/v2 が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

W="${d}/w"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" && cd "${W}/app" \
  && git init -q && git add -A \
  && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base
if [ $? -ne 0 ]; then
  echo "NG: 試験用の写しの準備に失敗した"
  exit 1
fi

LOG="${W}/agent.log"
# 受け取った DAIHON_AGENT の値を 1 行足すだけの偽のエージェント
export SAKKA_AGENT_ONESHOT_CMD="sh -c 'printf \"%s\\n\" \"\${DAIHON_AGENT:-}\" >> ${LOG}'"

# 終了コードは問わない
PATH="${BIN}:${PATH}" sakka add "終わったセッションを片づける" --yes --no-commit --root . > "${W}/add.txt" 2>&1
add_code=$?

ok=1
if [ ! -s "${LOG}" ]; then
  echo "NG: sakka add で偽のエージェントが起動していない（sakka add の終了コード ${add_code}）"
  ok=0
else
  v="$(head -n 1 "${LOG}")"
  if [ "${v}" != "sakka-agent" ]; then
    echo "NG: sakka add が起動したエージェントが受け取った DAIHON_AGENT が sakka-agent でない（「${v}」）"
    ok=0
  fi
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- add.txt"; cat "${W}/add.txt"
  exit 1
fi
echo "OK: sakka add で偽のエージェントが起動し、受け取った DAIHON_AGENT は sakka-agent"
exit 0
