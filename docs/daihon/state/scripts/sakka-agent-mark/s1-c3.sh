#!/usr/bin/env bash
# daihon-check: sakka-agent-mark/s1-c3
# def-hash: sha256:7cb71e3d9170da5a83a136353db87c7dfadcc60c7f5214f66b85b6c1bd8adb21
# 親の環境に目印 DAIHON_AGENT=outer-test があるとき、sakka write が起動するエージェントには outer-test のまま渡る。
set -u

ROOT="$(pwd)"
BIN="${ROOT}/.tools/bin"
if [ ! -x "${BIN}/sakka" ]; then
  echo "sakka の実行ファイルが ${BIN} に無いので、この環境では確かめられない"
  exit 77
fi
if ! command -v git >/dev/null 2>&1; then
  echo "git が無いので、この環境では確かめられない"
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
# 受け取った DAIHON_AGENT の値を 1 行足すだけの偽のエージェント（s1-c1 と同じ）
export SAKKA_AGENT_CMD="sh -c 'printf \"%s\\n\" \"\${DAIHON_AGENT:-}\" >> ${LOG}'"

DAIHON_AGENT=outer-test PATH="${BIN}:${PATH}" sakka write --root . --no-commit > "${W}/write.txt" 2>&1
write_code=$?

if [ ! -s "${LOG}" ]; then
  echo "NG: 偽のエージェントが起動していない（sakka write の終了コード ${write_code}）"
  echo "--- write.txt"; cat "${W}/write.txt"
  exit 1
fi
v="$(head -n 1 "${LOG}")"
if [ "${v}" != "outer-test" ]; then
  echo "NG: sakka write が起動したエージェントが受け取った DAIHON_AGENT が outer-test でない（「${v}」）"
  echo "--- write.txt"; cat "${W}/write.txt"
  exit 1
fi
echo "OK: 書かれた値は outer-test"
exit 0
