#!/usr/bin/env bash
# daihon-check: watch-next-step/s1-c1
# def-hash: sha256:f9876a183210e55e97b821f1164c132004b24ce9ba834af59f509679245d6c81
# 見本（Daihon/examples/v2）を一時フォルダに写して 1 回だけ見張り、落ちたときの出力を確かめる。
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
out="${d}/try-watchnext-out.txt"
err="${d}/try-watchnext-err.txt"

cp -R "${ROOT}/Daihon/examples/v2" "${work}" || { echo "見本を写せなかった" >&2; exit 1; }
(
  cd "${work}" &&
  git init -q &&
  git add -A &&
  git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "一時フォルダの git の準備に失敗した" >&2; exit 1; }

(
  cd "${work}" &&
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" kantoku watch --once --no-model --force > "${out}" 2> "${err}"
)
code=$?

fail=0
ng() { echo "NG: $*" >&2; fail=1; }

# 1. 終了コード 1
[ "${code}" -eq 1 ] || ng "終了コードが 1 でない: ${code}"

# 2. 最初の [ で始まる行
first="$(grep -m1 '^\[' "${out}" || true)"
if [ -z "${first}" ]; then
  ng "[ で始まる行が無い"
else
  printf '%s\n' "${first}" | grep -Eq '^\[[^]]+\] 不合格: ' || ng "最初の [ の行が「[<日時>] 不合格: 」で始まらない: ${first}"
  case "${first}" in
    *daihon-core*) ng "最初の [ の行に daihon-core がある: ${first}" ;;
  esac
fi

# 3. real-model も「本物のモデル」も無い
grep -q 'real-model' "${out}" && ng "標準出力に real-model がある"
grep -q '本物のモデル' "${out}" && ng "標準出力に「本物のモデル」がある"

# 4. 最後の 3 行（空行を除く）
id="$(grep -E '^[[:space:]]+[^[:space:]/]+/[^[:space:]:]+: 落ちた' "${out}" | head -n 1 | sed -E 's#^[[:space:]]+([^[:space:]/]+)/.*#\1#')"
last3="$(grep -v '^[[:space:]]*$' "${out}" | tail -n 3)"
if [ -z "${id}" ]; then
  ng "チェックごとの行に「落ちた」が無い"
else
  printf '%s\n' "${last3}" | grep -F 'kantoku fix' | grep -Eq -- "--scenario ${id}([^A-Za-z0-9_.-]|\$)" \
    || ng "最後の 3 行に kantoku fix と --scenario ${id} を含む行が無い"
fi
printf '%s\n' "${last3}" | grep -Fq 'daihon view' || ng "最後の 3 行に daihon view を含む行が無い"

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力 ---" >&2
  cat "${out}" >&2
  exit 1
fi
echo "OK"
exit 0
