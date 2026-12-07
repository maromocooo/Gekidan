#!/usr/bin/env bash
# daihon-check: fix-review-hints/s1-c3
# def-hash: sha256:d6f0c47fd1f24dad10fa6d473f719ade848930f395e99fb590c72c3e3d728d99
# 見本の台本 v2 を一時フォルダに写し、commit の前に準備 H（session-handoff/s1-c1 の
# チェックの行・状態の記録・再実行用スクリプトを写しから除く）をしてから git に入れ、
# session-handoff の修正ループをモデルなし・決め打ちの開発役（touch fixed.txt）で --json 付きで回す。
# kantoku fix の終了コードが 0 で、jq -c '{passed_before, unchecked_before}' の出力が
# {"passed_before":["session-handoff/s1-c2"],"unchecked_before":[]} であることを確かめる。

ROOT="$(pwd)"

KANTOKU=""
if command -v kantoku >/dev/null 2>&1; then
  KANTOKU="$(command -v kantoku)"
elif [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
  KANTOKU="${HOME}/Gekidan/.tools/bin/kantoku"
elif [ -x "${ROOT}/Kantoku/target/release/kantoku" ]; then
  KANTOKU="${ROOT}/Kantoku/target/release/kantoku"
else
  echo "kantoku の実行ファイルが見つからない" >&2
  exit 77
fi
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "見本（Daihon/examples/v2 か sample-project）が見つからない" >&2
  exit 77
fi
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
command -v jq >/dev/null 2>&1 || { echo "jq が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/try-fixhints3"
out="${d}/try-fixhints3.json"
H="${d}/h"
mkdir -p "${H}"
cp -R "${ROOT}/Daihon/examples/v2" "${w}" || { echo "NG: 見本の写しに失敗"; exit 1; }
(
  cd "${w}" &&
    awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md >"${H}/sh.md" &&
    cp "${H}/sh.md" daihon/scenarios/session-handoff.md &&
    jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json >"${H}/sh.json" &&
    cp "${H}/sh.json" daihon/state/scenarios/session-handoff.json &&
    rm -f daihon/state/scripts/session-handoff/s1-c1.sh &&
    git init -q &&
    git add -A &&
    git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "NG: 写しの準備（準備 H と commit）に失敗"; exit 1; }

code=0
(
  cd "${w}" &&
    SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
      "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
      --worker "cmd:touch fixed.txt" --json >"${out}" 2>"${d}/err.txt"
) || code=$?

fail=0
if [ "${code}" -ne 0 ]; then
  echo "NG: kantoku fix の終了コードが ${code}"
  fail=1
else
  echo "OK: kantoku fix の終了コードが 0"
fi

expected='{"passed_before":["session-handoff/s1-c2"],"unchecked_before":[]}'
got="$(jq -c '{passed_before, unchecked_before}' "${out}" 2>"${d}/jqerr.txt")"
if [ "${got}" = "${expected}" ]; then
  echo "OK: jq の出力が ${expected}"
else
  echo "NG: jq の出力が期待と違う: ${got}"
  cat "${d}/jqerr.txt" >&2
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準エラー ---" >&2
  tail -n 40 "${d}/err.txt" >&2
fi
exit "${fail}"
