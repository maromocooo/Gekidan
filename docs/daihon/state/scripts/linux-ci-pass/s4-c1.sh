#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s4-c1
# def-hash: sha256:dad8b27851c14df4cc065ffbbf15cc1922ccfe80bc60a625f2e7f1f46de6f74a
# 先行調査 headless-linux の結果が CI の記録（by: ci、run の URL と commit つき、run_checked: false）で残り、
# daihon validate がエラー 0 件であることを確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

for t in jq daihon; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "${t} が見つからないので実行できない" >&2
    exit 77
  fi
done

f="docs/daihon/state/spikes/headless-linux.json"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

if ! jq '{result, by, actor, evidence}' "${f}" > "${d}/out.json" 2> "${d}/jq.err"; then
  echo "NG: jq が ${f} を読めない: $(head -n 1 "${d}/jq.err")"
  exit 1
fi

ng=0

result="$(jq -r '.result // ""' "${d}/out.json")"
if [ "${result}" != "go" ]; then
  echo "NG: result が go でない（${result}）"
  ng=1
fi

by="$(jq -r '.by // ""' "${d}/out.json")"
if [ "${by}" != "ci" ]; then
  echo "NG: by が ci でない（${by}）"
  ng=1
fi

run_url="$(jq -r '.evidence.run_url // ""' "${d}/out.json")"
case "${run_url}" in
  https://github.com/*/actions/runs/*) ;;
  *)
    echo "NG: evidence.run_url が https://github.com/ で始まり /actions/runs/ を含む形でない（${run_url}）"
    ng=1
    ;;
esac

commit="$(jq -r '.evidence.commit // ""' "${d}/out.json")"
if ! printf '%s\n' "${commit}" | grep -Eq '^[0-9a-fA-F]{7,40}$'; then
  echo "NG: evidence.commit が 7〜40 桁の 16 進でない（${commit}）"
  ng=1
fi

run_checked="$(jq -r 'if (.evidence | type) == "object" and (.evidence | has("run_checked")) then (.evidence.run_checked | tostring) else "（無い）" end' "${d}/out.json")"
if [ "${run_checked}" != "false" ]; then
  echo "NG: evidence.run_checked が false でない（${run_checked}）"
  ng=1
fi

daihon validate > "${d}/validate.out" 2>&1
vcode=$?
if grep -Eq 'エラー 0 件' "${d}/validate.out"; then
  :
else
  line="$(grep -E 'エラー [0-9]+ 件' "${d}/validate.out" | head -n 1)"
  echo "NG: daihon validate のエラーが 0 件でない（終了コード ${vcode}、${line:-件数の行が無い}）"
  ng=1
fi
if [ "${vcode}" -ne 0 ] && [ "${ng}" -eq 0 ]; then
  echo "NG: daihon validate が終了コード ${vcode} で終わった"
  ng=1
fi

exit "${ng}"
