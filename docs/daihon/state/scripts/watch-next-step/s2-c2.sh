#!/usr/bin/env bash
# daihon-check: watch-next-step/s2-c2
# def-hash: sha256:5ee3f0ccb9c64341fd54043806f1e2326461542530d30366a90f096dc88cbb8b
# 見本（Daihon/examples/v2）を一時フォルダに写し、--json で 1 回だけ見張って、JSON だけが出て runner が残り、次の一手の行が出ないことを確かめる。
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
command -v jq >/dev/null 2>&1 || { echo "jq が無い" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/v2" ] || { echo "Daihon/examples/v2 が無い" >&2; exit 77; }
[ -d "${ROOT}/Daihon/examples/sample-project" ] || { echo "Daihon/examples/sample-project が無い" >&2; exit 77; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

work="${d}/try-watchnext"
out="${d}/try-watchnext-json.txt"
err="${d}/try-watchnext-json-err.txt"

# s1-c1 の準備（見本を写して git にする）
cp -R "${ROOT}/Daihon/examples/v2" "${work}" || { echo "見本を写せなかった" >&2; exit 1; }
(
  cd "${work}" &&
  git init -q &&
  git add -A &&
  git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "一時フォルダの git の準備に失敗した" >&2; exit 1; }

(
  cd "${work}" &&
  PATH="${ROOT}/Daihon/examples/sample-project:${PATH}" kantoku watch --once --no-model --force --json > "${out}" 2> "${err}"
)
code=$?

fail=0
ng() { echo "NG: $*" >&2; fail=1; }

# 1. 見張りの終了コードは 1
[ "${code}" -eq 1 ] || ng "見張りの終了コードが 1 でない: ${code}"

# 2. 標準出力の全体が 1 つの JSON として読める
jq -e . "${out}" >/dev/null 2>&1 || ng "標準出力が JSON として読めない（jq -e . が失敗した）"

# 3. runner の項目がある（jq が true を出す）
r="$(jq -e '[.. | objects | select(has("runner"))] | length > 0' "${out}" 2>/dev/null)"
[ "${r}" = "true" ] || ng "runner を持つ項目を数える jq が true を出さない: ${r}"

# 4. 標準出力に「kantoku fix --scenario」の並びが無い
grep -Fq -- 'kantoku fix --scenario' "${out}" && ng "標準出力に kantoku fix --scenario がある"

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力（先頭） ---" >&2
  head -c 4000 "${out}" >&2
  echo >&2
  echo "--- 標準エラー（末尾） ---" >&2
  tail -n 20 "${err}" >&2
  exit 1
fi
echo "OK: 終了コード ${code}、標準出力は JSON、runner あり、kantoku fix --scenario なし"
exit 0
