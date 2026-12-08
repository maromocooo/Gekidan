#!/usr/bin/env bash
# daihon-check: kantoku-test-no-git-name/s1-c1
# def-hash: sha256:76be90d92eb5497fc7bc3488f5dc8216c2458f03aa9b52be94f8952e540e65fa
# 名義の無い環境で kantoku-cli の watch_cli テストが通るかを確かめる。
set -u

if ! command -v cargo >/dev/null 2>&1 && [ -x "${HOME}/.cargo/bin/cargo" ]; then
  PATH="${HOME}/.cargo/bin:${PATH}"
fi
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないので、この環境では実行できない"
  exit 77
fi
if [ ! -d Kantoku ]; then
  echo "NG: Kantoku/ が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT
out="${d}/out.log"

(
  cd Kantoku && env -u GIT_AUTHOR_NAME -u GIT_AUTHOR_EMAIL -u GIT_COMMITTER_NAME -u GIT_COMMITTER_EMAIL -u EMAIL \
    GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=1 \
    GIT_CONFIG_KEY_0=user.useConfigOnly GIT_CONFIG_VALUE_0=true \
    cargo test -p kantoku-cli --test watch_cli
) >"${out}" 2>&1
code=$?

ng=0
if [ "${code}" -ne 0 ]; then
  echo "NG: cargo test の終了コードが ${code}（0 でない）"
  ng=1
fi
if ! grep -qF 'watch_ignore_dependencies_verifies_blocked_scenarios_too ... ok' "${out}"; then
  echo "NG: watch_ignore_dependencies_verifies_blocked_scenarios_too ... ok の行が無い"
  ng=1
fi
if ! grep -qF 'watch_v2_no_model_json_reports_checks_and_skips_unchanged_code ... ok' "${out}"; then
  echo "NG: watch_v2_no_model_json_reports_checks_and_skips_unchanged_code ... ok の行が無い"
  ng=1
fi
if ! grep -qF 'test result: ok.' "${out}"; then
  echo "NG: test result: ok. の行が無い"
  ng=1
fi
if grep -qF 'FAILED' "${out}"; then
  echo "NG: FAILED の行がある: $(grep -F 'FAILED' "${out}" | head -n 3 | tr '\n' ' ')"
  ng=1
fi

if [ "${ng}" -ne 0 ]; then
  tail -n 20 "${out}"
  exit 1
fi
echo "OK: 名義の無い環境で watch_cli のテストが通った"
exit 0
