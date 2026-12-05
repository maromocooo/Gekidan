#!/usr/bin/env bash
# daihon-check: fix-git-moves/s1-c4
# def-hash: sha256:9946a2f02222caaad279755f8a4d5f3583171b652afcb2bdd30466e34ba49394
# git を動かさない開発役（touch fixed.txt）で修正ループを --json 付きで回し、
# 終了コード 0、merge が ok、git_moves が [] であることを確かめる。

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
for t in git jq; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからない" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "Daihon/examples の見本が見つからない" >&2
  exit 77
fi

D="$(mktemp -d)"
trap 'rm -rf "${D}"' EXIT
W="${D}/w"

if ! (cp -R "${ROOT}/Daihon/examples/v2" "${W}" && cd "${W}" && echo base > notes.txt &&
  git init -q && git add -A &&
  git -c user.name=t -c user.email=t@example.invalid commit -qm base); then
  echo "準備に失敗した" >&2
  exit 1
fi

code=0
(cd "${W}" && SAMPLE_CLI_FULL=1 PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" \
  "${KANTOKU}" fix --scenario session-handoff --yes --no-model --max-retries 1 \
  --worker "cmd:touch fixed.txt" --json) >"${D}/out.json" 2>"${D}/err.txt" || code=$?

fail=0
if [ "${code}" -eq 0 ]; then
  echo "OK: 終了コード 0"
else
  echo "NG: 終了コードが ${code}" >&2
  tail -n 20 "${D}/err.txt" >&2
  fail=1
fi

if ! jq -e . "${D}/out.json" >/dev/null 2>&1; then
  echo "NG: --json の出力が JSON として読めない" >&2
  exit 1
fi

merge="$(jq -r '.merge // "（merge が無い）"' "${D}/out.json")"
if [ "${merge}" = "ok" ]; then
  echo "OK: merge が ok"
else
  echo "NG: merge が ok ではない: ${merge}" >&2
  fail=1
fi

moves="$(jq -c 'if has("git_moves") then .git_moves else "（git_moves が無い）" end' "${D}/out.json")"
if [ "${moves}" = "[]" ]; then
  echo "OK: git_moves が []"
else
  echo "NG: git_moves が [] ではない: ${moves}" >&2
  fail=1
fi

exit "${fail}"
