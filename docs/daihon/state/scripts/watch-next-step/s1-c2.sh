#!/usr/bin/env bash
# daihon-check: watch-next-step/s1-c2
# def-hash: sha256:1b2ea90117828358a147f29f059cc7899802a8df49825f36c62eba79ed23cc64
# s1-c1 と同じ手順で見張りを 1 回走らせ、標準出力の `kantoku fix` の行をそのまま打てるか確かめる。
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
fout="${d}/fix-out.txt"
ferr="${d}/fix-err.txt"
SAMPLE_PATH="${ROOT}/Daihon/examples/sample-project:${PATH}"

# s1-c1 の手順（見本を写して git にし、1 回だけ見張る）
cp -R "${ROOT}/Daihon/examples/v2" "${work}" || { echo "見本を写せなかった" >&2; exit 1; }
(
  cd "${work}" &&
  git init -q &&
  git add -A &&
  git -c user.name=t -c user.email=t@example.invalid commit -qm base
) || { echo "一時フォルダの git の準備に失敗した" >&2; exit 1; }

(
  cd "${work}" &&
  PATH="${SAMPLE_PATH}" kantoku watch --once --no-model --force > "${out}" 2> "${err}"
)

# `kantoku fix` を含む最初の行の、`kantoku fix` から行末まで（末尾の空白は除く）
cmd="$(awk 'index($0, "kantoku fix") > 0 { print substr($0, index($0, "kantoku fix")); exit }' "${out}" | sed -E 's/[[:space:]]+$//')"
if [ -z "${cmd}" ]; then
  echo "NG: s1-c1 の標準出力に kantoku fix を含む行が無い" >&2
  echo "--- s1-c1 の標準出力 ---" >&2
  cat "${out}" >&2
  exit 1
fi
echo "実行するコマンド: ${cmd} --yes --no-model --max-retries 1 --worker cmd:true" >&2

(
  cd "${work}" &&
  SAMPLE_CLI_FULL=1 PATH="${SAMPLE_PATH}" bash -c "${cmd} --yes --no-model --max-retries 1 --worker cmd:true" > "${fout}" 2> "${ferr}"
)
fcode=$?

last="$(grep -v '^[[:space:]]*$' "${fout}" | tail -n 1)"
case "${last}" in
  "判定: "*)
    echo "OK: ${last}"
    exit 0
    ;;
  *)
    echo "NG: 標準出力の最後の空でない行が「判定: 」で始まらない（終了コード ${fcode}）: ${last}" >&2
    echo "--- 標準出力 ---" >&2
    cat "${fout}" >&2
    echo "--- 標準エラー（末尾） ---" >&2
    tail -n 20 "${ferr}" >&2
    exit 1
    ;;
esac
