#!/usr/bin/env bash
# daihon-check: linux-leftover-check/s2-c2
# def-hash: sha256:f58a8dd7684f2a53217cbdcbe07ee5d66204a9a757e8d437fc0caa8db4a4b536
set -u

export PATH="${HOME}/.cargo/bin:${PATH}"
if ! command -v cargo >/dev/null 2>&1; then
  echo "cargo が見つからないため、この環境では実行できない"
  exit 77
fi
if [ ! -d Kantoku ]; then
  echo "NG: Kantoku/ が無い"
  exit 1
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

fail=0
for t in \
  fix_checks_the_pending_checks_of_the_named_scenario_first_and_judges_without_the_developer \
  fix_goes_into_the_loop_when_a_pending_check_of_the_named_scenario_fails; do
  out="${d}/${t}.log"
  (cd Kantoku && cargo test -p kantoku-cli --test agent_runs_cli "${t}") >"${out}" 2>&1
  code=$?
  if [ "${code}" -ne 0 ]; then
    echo "NG: ${t} の終了コードが ${code}（0 でない）"
    tail -n 20 "${out}"
    fail=1
  fi
  if ! grep -q "^test ${t} \.\.\. ok" "${out}"; then
    echo "NG: 出力に ${t} ... ok の行が無い"
    fail=1
  fi
  if grep -q "FAILED" "${out}"; then
    echo "NG: ${t} の出力に FAILED の行がある"
    fail=1
  fi
done

exit "${fail}"
