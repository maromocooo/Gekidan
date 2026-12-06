#!/usr/bin/env bash
# daihon-check: sakka-agent-mark/s1-c1
# def-hash: sha256:3ecbdb08e25e1c4f5d29a037a5a530462cc11ce75e61e529d94e7e6d989fd205
# sakka write と sakka consult が起動するエージェント（SAKKA_AGENT_CMD）に、目印 DAIHON_AGENT=sakka-agent が付く。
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
export SAKKA_AGENT_CMD="sh -c 'printf \"%s\\n\" \"\${DAIHON_AGENT:-}\" >> ${LOG}'"

PATH="${BIN}:${PATH}" sakka write --root . --no-commit > "${W}/write.txt" 2>&1
write_code=$?
PATH="${BIN}:${PATH}" sakka consult --spike notify-permission --root . --no-commit > "${W}/consult.txt" 2>&1
consult_code=$?

ok=1
if [ ! -f "${LOG}" ]; then
  n=0
else
  n="$(wc -l < "${LOG}" | tr -d '[:space:]')"
fi
if [ "${n}" != "2" ]; then
  echo "NG: 偽のエージェントの起動が 2 回でない（${n} 回。write の終了コード ${write_code}、consult の終了コード ${consult_code}）"
  ok=0
else
  i=0
  while IFS= read -r v; do
    i=$((i+1))
    if [ "${i}" -eq 1 ]; then which="sakka write"; else which="sakka consult"; fi
    if [ "${v}" != "sakka-agent" ]; then
      echo "NG: ${which} が起動したエージェントが受け取った DAIHON_AGENT が sakka-agent でない（「${v}」）"
      ok=0
    fi
  done < "${LOG}"
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- write.txt"; cat "${W}/write.txt"
  echo "--- consult.txt"; cat "${W}/consult.txt"
  exit 1
fi
echo "OK: 偽のエージェントは 2 回起動し、受け取った DAIHON_AGENT は 2 回とも sakka-agent"
exit 0
