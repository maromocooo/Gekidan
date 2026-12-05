#!/usr/bin/env bash
# daihon-check: watch-fail-reason/s1-c1
# def-hash: sha256:8daac1aab2c4cdceba323c965a3c0419bac90bfcd18ff8df8082af4ea81acbdd
# 失敗らしい行（ng: …）が、見張りの出力と記録の理由になり、記録の抜粋には出力の終わりが残ることを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for t in kantoku jq git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "SKIP: ${t} が見つからない"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "SKIP: Daihon/examples/v2 が無い"; exit 77; }
[ -d "${ROOT}/Daihon/examples/sample-project" ] || { echo "SKIP: Daihon/examples/sample-project が無い"; exit 77; }

if [ -d "${ROOT}/.tmp" ]; then
  d="$(mktemp -d "${ROOT}/.tmp/try-failreason1.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

work="${d}/try-failreason1"
out="${d}/try-failreason1-out.txt"
cp -R "${ROOT}/Daihon/examples/v2" "${work}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${work}" || exit 1

f="daihon/state/scripts/session-start/s1-c1.sh"
[ -f "${f}" ] || { echo "NG: ${f} が無い"; exit 1; }
{
  head -n 3 "${f}"
  printf '%s\n' "echo 'OK: はじめの確認'; echo 'ng: README.md に日本語がある'; echo 'OK: なかの確認'; echo 'FAIL: 2 つ目の失敗'; echo 'OK: おわりの確認'; exit 1"
} > "${f}.new" && mv "${f}.new" "${f}" && chmod +x "${f}"

git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base || { echo "NG: git の準備に失敗"; exit 1; }

PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" kantoku watch --once --no-model --force --scenario session-start > "${out}"
code=$?

fail=0
ng() { echo "NG: $*"; fail=1; }

if [ "${code}" -eq 1 ]; then
  echo "OK: 見張りの終了コードは 1"
else
  ng "見張りの終了コードが ${code}（期待は 1）"
fi

# session-start/s1-c1 を含む行と、その次の行（次の行がほかのチェックの行でなければ）を集める
lines="$(awk '
  pending { if ($0 !~ /[a-z0-9-]+\/s[0-9]+-c[0-9]+/) print; pending = 0 }
  index($0, "session-start/s1-c1") { print; pending = 1 }
' "${out}")"

if printf '%s\n' "${lines}" | grep -qF 'ng: README.md に日本語がある'; then
  echo "OK: 標準出力の s1-c1 の行に ng の行がある"
else
  ng "標準出力の s1-c1 の行に「ng: README.md に日本語がある」が無い"
fi
if printf '%s\n' "${lines}" | grep -qF 'OK: おわりの確認'; then
  ng "標準出力の s1-c1 の行に「OK: おわりの確認」がある"
else
  echo "OK: 標準出力の s1-c1 の行に OK: おわりの確認 は無い"
fi
if printf '%s\n' "${lines}" | grep -qF 'FAIL: 2 つ目の失敗'; then
  ng "標準出力の s1-c1 の行に「FAIL: 2 つ目の失敗」がある"
else
  echo "OK: 標準出力の s1-c1 の行に FAIL: 2 つ目の失敗 は無い"
fi

state="daihon/state/scenarios/session-start.json"
if [ ! -f "${state}" ]; then
  ng "${state} が無い"
else
  summary="$(jq -r '.checks["s1-c1"].result.evidence.summary' "${state}")"
  log="$(jq -r '.checks["s1-c1"].result.evidence.log' "${state}")"

  if printf '%s\n' "${summary}" | grep -qF 'ng: README.md に日本語がある'; then
    echo "OK: 記録の理由に ng の行がある"
  else
    ng "記録の理由に「ng: README.md に日本語がある」が無い（理由: ${summary}）"
  fi
  if printf '%s\n' "${summary}" | grep -qF 'OK: おわりの確認'; then
    ng "記録の理由に「OK: おわりの確認」がある（理由: ${summary}）"
  else
    echo "OK: 記録の理由に OK: おわりの確認 は無い"
  fi
  if printf '%s\n' "${log}" | grep -qF 'FAIL: 2 つ目の失敗'; then
    echo "OK: 記録の抜粋に FAIL: 2 つ目の失敗 がある"
  else
    ng "記録の抜粋に「FAIL: 2 つ目の失敗」が無い"
  fi
  if printf '%s\n' "${log}" | grep -qF 'OK: おわりの確認'; then
    echo "OK: 記録の抜粋に OK: おわりの確認 がある"
  else
    ng "記録の抜粋に「OK: おわりの確認」が無い"
  fi
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 見張りの標準出力 ---"
  cat "${out}"
  exit 1
fi
exit 0
