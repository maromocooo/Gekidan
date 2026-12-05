#!/usr/bin/env bash
# daihon-check: watch-fail-reason/s1-c2
# def-hash: sha256:8b043c142a6f33cc7fffc3b8be9f31c42d0aaece021e74307e3dccbe0edc0bd9
# 失敗らしい行が無く、成功らしくない行（grep: …）があるとき、記録する見張りと --no-record の見張りのどちらでも、その行が理由になることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for t in kantoku git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "SKIP: ${t} が見つからない"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "SKIP: Daihon/examples/v2 が無い"; exit 77; }
[ -d "${ROOT}/Daihon/examples/sample-project" ] || { echo "SKIP: Daihon/examples/sample-project が無い"; exit 77; }

if [ -d "${ROOT}/.tmp" ]; then
  d="$(mktemp -d "${ROOT}/.tmp/try-failreason2.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

work="${d}/try-failreason2"
out="${d}/try-failreason2-out.txt"
norec="${d}/try-failreason2-norec.txt"
cp -R "${ROOT}/Daihon/examples/v2" "${work}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${work}" || exit 1

f="daihon/state/scripts/session-start/s1-c1.sh"
[ -f "${f}" ] || { echo "NG: ${f} が無い"; exit 1; }
{
  head -n 3 "${f}"
  printf '%s\n' "echo 'OK: はじめの確認'; echo 'grep: docs/guide.md: No such file or directory'; echo 'OK: おわりの確認'; exit 2"
} > "${f}.new" && mv "${f}.new" "${f}" && chmod +x "${f}"

git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" kantoku watch --once --no-model --force --scenario session-start > "${out}"
code1=$?
PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" kantoku watch --once --no-model --no-record --scenario session-start > "${norec}"
code2=$?

fail=0
ng() { echo "NG: $*"; fail=1; }

# session-start/s1-c1 を含む行と、その次の行（次の行がほかのチェックの行でなければ）を集める
pick() {
  awk '
    pending { if ($0 !~ /[a-z0-9-]+\/s[0-9]+-c[0-9]+/) print; pending = 0 }
    index($0, "session-start/s1-c1") { print; pending = 1 }
  ' "$1"
}

check_one() {
  name="$1"; code="$2"; file="$3"
  if [ "${code}" -ne 0 ]; then
    echo "OK: ${name}の終了コードは 0 でない（${code}）"
  else
    ng "${name}の終了コードが 0"
  fi
  lines="$(pick "${file}")"
  if printf '%s\n' "${lines}" | grep -qF 'grep: docs/guide.md: No such file or directory'; then
    echo "OK: ${name}の s1-c1 の行に grep の行がある"
  else
    ng "${name}の s1-c1 の行に「grep: docs/guide.md: No such file or directory」が無い"
  fi
  if printf '%s\n' "${lines}" | grep -qF 'OK: おわりの確認'; then
    ng "${name}の s1-c1 の行に「OK: おわりの確認」がある"
  else
    echo "OK: ${name}の s1-c1 の行に OK: おわりの確認 は無い"
  fi
}

check_one "記録する見張り" "${code1}" "${out}"
check_one "記録を変えない見張り" "${code2}" "${norec}"

if [ "${fail}" -ne 0 ]; then
  echo "--- 記録する見張りの標準出力 ---"
  cat "${out}"
  echo "--- 記録を変えない見張りの標準出力 ---"
  cat "${norec}"
  exit 1
fi
exit 0
