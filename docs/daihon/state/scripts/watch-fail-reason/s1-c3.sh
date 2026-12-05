#!/usr/bin/env bash
# daihon-check: watch-fail-reason/s1-c3
# def-hash: sha256:572ed89e5bd8762419d63270e80d0d139726e8b19c03e113869365ebfa6a2eb4
# 出力が OK の行だけで落ちたとき、理由に「失敗らしい行」が無かったことが分かる文が出て、OK の行をそのまま理由にしないことを確かめる。
set -u

ROOT="$(pwd)"
export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for t in kantoku git; do
  command -v "${t}" >/dev/null 2>&1 || { echo "SKIP: ${t} が見つからない"; exit 77; }
done
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "SKIP: Daihon/examples/v2 が無い"; exit 77; }
[ -d "${ROOT}/Daihon/examples/sample-project" ] || { echo "SKIP: Daihon/examples/sample-project が無い"; exit 77; }

if [ -d "${ROOT}/.tmp" ]; then
  d="$(mktemp -d "${ROOT}/.tmp/try-failreason3.XXXXXX")"
else
  d="$(mktemp -d)"
fi
trap 'rm -rf "${d}"' EXIT

work="${d}/try-failreason3"
out="${d}/try-failreason3-out.txt"
cp -R "${ROOT}/Daihon/examples/v2" "${work}" || { echo "NG: 見本を写せない"; exit 1; }
cd "${work}" || exit 1

f="daihon/state/scripts/session-start/s1-c1.sh"
[ -f "${f}" ] || { echo "NG: ${f} が無い"; exit 1; }
{
  head -n 3 "${f}"
  printf '%s\n' "echo 'OK: はじめの確認'; echo 'OK: おわりの確認'; exit 1"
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

if [ -z "${lines}" ]; then
  ng "標準出力に session-start/s1-c1 を含む行が無い"
elif printf '%s\n' "${lines}" | grep -qF '失敗らしい行'; then
  echo "OK: 標準出力の s1-c1 の行に「失敗らしい行」がある"
else
  ng "標準出力の s1-c1 の行に「失敗らしい行」が無い"
fi

if grep -qF '終了コード 1 で落ちた: OK: おわりの確認' "${out}"; then
  ng "標準出力に「終了コード 1 で落ちた: OK: おわりの確認」がある"
else
  echo "OK: 標準出力に「終了コード 1 で落ちた: OK: おわりの確認」は無い"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 見張りの標準出力 ---"
  cat "${out}"
  exit 1
fi
exit 0
