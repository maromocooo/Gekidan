#!/usr/bin/env bash
# daihon-check: linux-ci-pass/s4-c1
# def-hash: sha256:2e481b212b8cc0dbef3169b22811729e2a9ece5e0066246479e9f50943c8ec4b
# 先行調査 headless-linux の記録が CI の結果として残り、daihon validate がエラー 0 件かを確かめる
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

if ! command -v jq >/dev/null 2>&1; then
  echo "jq がないのでこの環境では確かめられない"
  exit 77
fi
if ! command -v daihon >/dev/null 2>&1; then
  echo "daihon がないのでこの環境では確かめられない"
  exit 77
fi

f="docs/daihon/state/spikes/headless-linux.json"
if [ ! -f "${f}" ]; then
  echo "NG: ${f} がない"
  exit 1
fi

ok=0

if ! jq '{result, by, actor, evidence}' "${f}" >/dev/null 2>&1; then
  echo "NG: ${f} を jq で読めない"
  exit 1
fi

result="$(jq -r '.result // ""' "${f}")"
by="$(jq -r '.by // ""' "${f}")"

if [ "${result}" != "go" ]; then
  echo "NG: result が go ではない（result=${result}）"
  ok=1
fi

case "${by}" in
  ""|null)
    echo "NG: by が空"
    ok=1 ;;
  human|model)
    echo "NG: by が ${by} で、CI の結果と分かる値になっていない"
    ok=1 ;;
  *)
    if ! printf '%s' "${by}" | grep -qiE 'ci'; then
      echo "NG: by が CI の結果と分かる値ではない（by=${by}）"
      ok=1
    fi ;;
esac

urls="$(jq -r '.evidence | .. | strings' "${f}" 2>/dev/null | grep -oE 'https://github\.com/[A-Za-z0-9._-]+/[A-Za-z0-9._-]+/actions/runs/[0-9]+' || true)"
if ! printf '%s\n' "${urls}" | grep -qE '^https://github\.com/[A-Za-z0-9._-]+/Kantoku/actions/runs/[0-9]+'; then
  echo "NG: evidence に Kantoku の CI の run の URL（https://github.com/…/Kantoku/actions/runs/…）がない"
  ok=1
fi

vout="$(daihon validate 2>&1)"
vcode=$?
if ! printf '%s\n' "${vout}" | grep -qE 'エラー 0 件'; then
  echo "NG: daihon validate がエラー 0 件ではない（終了コード ${vcode}）"
  printf '%s\n' "${vout}" | grep -vE '警告' | tail -n 20
  ok=1
elif [ "${vcode}" -ne 0 ]; then
  echo "NG: daihon validate の終了コードが ${vcode}"
  ok=1
fi

exit "${ok}"
