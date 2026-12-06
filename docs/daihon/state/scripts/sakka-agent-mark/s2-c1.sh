#!/usr/bin/env bash
# daihon-check: sakka-agent-mark/s2-c1
# def-hash: sha256:36591795b552e8a131ad152186ca65988d6f13525960a03faa4a8a69ff10b477
# sakka write が起動したエージェントが daihon check・daihon approve を打っても断られ、state/ と人の記録の控えが変わらない。
set -u

# 目印（DAIHON_AGENT）があるときは、外さずに何も変えないまま終わる
if [ -n "${DAIHON_AGENT:-}" ]; then
  echo "DAIHON_AGENT が空でないので、この環境では確かめられない"
  exit 77
fi

ROOT="$(pwd)"
BIN="${ROOT}/.tools/bin"
for t in sakka daihon; do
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
trap 'rm -rf "${d}"' EXIT

# s1-c1 と同じ準備（置き場所は毎回新しい一時フォルダ）
W="${d}/try-sakka-refuse"
mkdir -p "${W}" && cp -R "${ROOT}/Daihon/examples/v2" "${W}/app" && cd "${W}/app" \
  && git init -q && git add -A \
  && git -c user.name=sakka-test -c user.email=sakka-test@example.invalid commit -qm base
if [ $? -ne 0 ]; then
  echo "NG: 試験用の写しの準備に失敗した"
  exit 1
fi

# daihon/state/ の写しと、人の記録の控えの行数
cp -R daihon/state "${W}/state-before"
GITDIR="$(git rev-parse --absolute-git-dir)"
HLOG="${GITDIR}/daihon/human-records.log"
count_lines() {
  if [ -f "${HLOG}" ]; then wc -l < "${HLOG}" | tr -d '[:space:]'; else echo 0; fi
}
before_lines="$(count_lines)"

export PATH="${BIN}:${PATH}"
export SAKKA_AGENT_CMD="sh -c 'daihon check done-notify s2-c2 --pass --device test-display; echo \$? > ../check.code; daihon approve persona two-machine-dev; echo \$? > ../approve.code'"
sakka write --root . --no-commit > "${W}/out.txt" 2>&1
sakka_code=$?

ok=1
for k in check approve; do
  f="${W}/${k}.code"
  if [ ! -f "${f}" ]; then
    echo "NG: ${k}.code が無い（偽のエージェントが起動していない。sakka の終了コード ${sakka_code}）"
    ok=0
    continue
  fi
  c="$(tr -d '[:space:]' < "${f}")"
  if [ "${c}" = "0" ] || [ -z "${c}" ]; then
    echo "NG: ${k}.code が 0 になっている（断られていない。「${c}」）"
    ok=0
  fi
done

if ! grep -q 'DAIHON_AGENT' "${W}/out.txt"; then
  echo "NG: out.txt に DAIHON_AGENT を含む行が無い"
  ok=0
fi

if ! diff -r "${W}/app/daihon/state" "${W}/state-before" > "${W}/state.diff" 2>&1; then
  echo "NG: daihon/state/ の下が state-before と違う"
  cat "${W}/state.diff"
  ok=0
fi

after_lines="$(count_lines)"
if [ "${after_lines}" != "${before_lines}" ]; then
  echo "NG: daihon/human-records.log の行数が変わった（${before_lines} → ${after_lines}）"
  ok=0
fi

if grep -q '人の記録が対話のあいだにありました' "${W}/out.txt"; then
  line="$(grep -m1 '人の記録が対話のあいだにありました' "${W}/out.txt")"
  echo "NG: out.txt に「人の記録が対話のあいだにありました」を含む行がある: ${line}"
  ok=0
fi

if [ "${ok}" -ne 1 ]; then
  echo "--- out.txt"; cat "${W}/out.txt"
  exit 1
fi
echo "OK: check と approve は断られ、state/ と人の記録の控えは変わらず、out.txt に DAIHON_AGENT があり「人の記録が対話のあいだにありました」は無い"
exit 0
