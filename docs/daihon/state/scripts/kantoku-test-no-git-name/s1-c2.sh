#!/usr/bin/env bash
# daihon-check: kantoku-test-no-git-name/s1-c2
# def-hash: sha256:9a437cea37da0e2b85185f83011dfbb2b0dae8905f0c6dee3682e03500bf16a7
# 名義の無い git の環境で、Kantoku の 3 つのクレートのテストが全部通るかを確かめる。
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"

if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので、この環境では実行できない"
  exit 77
fi
if [ ! -d Kantoku/crates ]; then
  echo "Kantoku/crates が無いので、この環境では実行できない"
  exit 77
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
out="${d}/out.txt"

(
  cd Kantoku || exit 2
  env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL -u EMAIL \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=1 \
    GIT_CONFIG_KEY_0=user.useConfigOnly GIT_CONFIG_VALUE_0=true \
    cargo test -p kantoku-cli -p kantoku-core -p kantoku-judge --no-fail-fast
) >"${out}" 2>&1
code=$?

ng=0
if [ "${code}" -ne 0 ]; then
  echo "NG: cargo test の終了コードが 0 でない（${code}）"
  ng=1
fi

bad_results="$(grep 'test result:' "${out}" | grep -v '^test result: ok\.' || true)"
if [ -n "${bad_results}" ]; then
  first="$(printf '%s\n' "${bad_results}" | head -n 1)"
  echo "NG: test result: ok. で始まらない test result: の行がある（${first}）"
  ng=1
fi

failed_lines="$(grep 'FAILED' "${out}" || true)"
if [ -n "${failed_lines}" ]; then
  first="$(printf '%s\n' "${failed_lines}" | head -n 1)"
  echo "NG: FAILED の行がある（${first}）"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: 終了コード 0、test result: の行はどれも ok.、FAILED の行は無い"
exit 0
