#!/usr/bin/env bash
# daihon-check: watch-next-step/s2-c1
# def-hash: sha256:329a4db6e673eddce3ccc40fc1f499487b84f9e69f7efffb71f5ad1db69fc8b8
# 見本（Daihon/examples/v2）を一時フォルダに写し、s1-c1 と同じ見張りのあとで、
# session-start だけを 1 回見張って、落ちていないときの出力を確かめる。
set -u

ROOT="$(pwd)"

if ! command -v kantoku >/dev/null 2>&1; then
  if [ -x "${HOME}/Gekidan/.tools/bin/kantoku" ]; then
    PATH="${HOME}/Gekidan/.tools/bin:${PATH}"
  else
    echo "kantoku が見つからない" >&2
    exit 77
  fi
fi
command -v git >/dev/null 2>&1 || { echo "git が無い" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/sample-project" ] || { echo "Daihon/examples/sample-project が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

work="${d}/try-watchnext"
out1="${d}/try-watchnext-out.txt"
ok="${d}/try-watchnext-ok.txt"

cp -R "${ROOT}/Daihon/examples/v2" "${work}" || { echo "見本を写せなかった" >&2; exit 1; }
(
  cd "${work}" &&
  git init -q &&
  git add -A &&
  git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "一時フォルダの git の準備に失敗した" >&2; exit 1; }

# s1-c1 と同じ見張り（「続けて」の前段。結果はここでは見ない）
(
  cd "${work}" &&
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" kantoku watch --once --no-model --force > "${out1}" 2>/dev/null
)

# s2-c1 の操作
(
  cd "${work}" &&
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" kantoku watch --once --no-model --force --scenario session-start > "${ok}"
)
code=$?

fail=0
ng() { echo "NG: $*" >&2; fail=1; }

# 1. チェックごとの行（「    <シナリオ>/<チェック>: …」）に「落ちた」が無い
if grep -E '^[[:space:]]+[^[:space:]/]+/[^[:space:]:]+: ' "${ok}" | grep -q '落ちた'; then
  ng "チェックごとの行に「落ちた」がある"
fi

# 2. kantoku fix を含む行が無い
grep -Fq 'kantoku fix' "${ok}" && ng "kantoku fix を含む行がある"

# 3. daihon view を含む行が無い
grep -Fq 'daihon view' "${ok}" && ng "daihon view を含む行がある"

# 4. 最初の [ で始まる行に daihon-core が無い
first="$(grep -m1 '^\[' "${ok}" || true)"
if [ -z "${first}" ]; then
  ng "[ で始まる行が無い"
else
  case "${first}" in
    *daihon-core*) ng "最初の [ の行に daihon-core がある: ${first}" ;;
  esac
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力（見張りの終了コード ${code}） ---" >&2
  cat "${ok}" >&2
  exit 1
fi
echo "OK"
exit 0
