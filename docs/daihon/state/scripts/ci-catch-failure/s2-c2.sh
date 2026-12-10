#!/usr/bin/env bash
# daihon-check: ci-catch-failure/s2-c2
# def-hash: sha256:9d1f4ecfa069b821b6262931da7e8d0730a54d13398f847034381363692bd9d9
# Daihon・Sakka・Kantoku の ci.yml に、ビルド・テスト・決めた版の Rust でのビルドの行が残り、
# continue-on-error が無く、cargo の行に `|| true` と `--skip` が無く、::error を出す行が 3 つ以上あるかを確かめる。
set -u

fail=0
ng() { echo "NG: $*"; fail=1; }

# コメントの行と name: の行と echo の行を除いて、コマンドを走らせる行に CMD があるかを調べる
has_run_line() {
  local file="$1" cmd="$2"
  awk -v cmd="${cmd}" '
    {
      line = $0
      sub(/^[ \t]+/, "", line)
      if (line ~ /^#/) next
      if (line ~ /^-?[ \t]*name:/) next
      if (line ~ /^echo[ \t]/) next
      n = length(cmd)
      s = line
      while ((i = index(s, cmd)) > 0) {
        before = (i == 1) ? "" : substr(s, i - 1, 1)
        after = substr(s, i + n, 1)
        if ((before == "" || before ~ /[ \t;&|!(]/) && (after == "" || after ~ /[ \t;&|>)]/)) { found = 1; exit }
        s = substr(s, i + 1)
      }
    }
    END { exit(found ? 0 : 1) }
  ' "${file}"
}

check_file() {
  local repo="$1"; shift
  local f="${repo}/.github/workflows/ci.yml"
  if [ ! -f "${f}" ]; then
    ng "${f} が無い"
    return
  fi
  local cmd
  for cmd in "$@"; do
    if ! has_run_line "${f}" "${cmd}"; then
      ng "${f} に「${cmd}」を走らせる行が無い"
    fi
  done

  local hits
  hits="$(grep -n 'continue-on-error' "${f}" || true)"
  if [ -n "${hits}" ]; then
    ng "${f} に continue-on-error がある: $(echo "${hits}" | head -n 1)"
  fi

  hits="$(grep -n 'cargo' "${f}" | grep -E '\|\|[[:space:]]*true' || true)"
  if [ -n "${hits}" ]; then
    ng "${f} の cargo を含む行に || true がある: $(echo "${hits}" | head -n 1)"
  fi

  hits="$(grep -n 'cargo' "${f}" | grep -e '--skip' || true)"
  if [ -n "${hits}" ]; then
    ng "${f} の cargo を含む行に --skip がある: $(echo "${hits}" | head -n 1)"
  fi

  local count
  count="$(grep -v -E '^[[:space:]]*#' "${f}" | grep -c '::error' || true)"
  count="${count:-0}"
  if [ "${count}" -lt 3 ]; then
    ng "${f} の ::error を出す行が ${count} 個しかない（3 つ以上のはず）"
  fi
}

check_file Daihon "cargo build --workspace" "cargo test --workspace" "cargo +1.89 build --workspace"
check_file Sakka "cargo build" "cargo test" "cargo +1.89 build"
check_file Kantoku "cargo build -p kantoku-cli --release" \
  "cargo test --no-fail-fast -p kantoku-cli -p kantoku-core -p kantoku-judge" \
  "cargo +1.89 build -p kantoku-core -p kantoku-judge -p kantoku-cli"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK: 3 つの ci.yml にビルド・テスト・1.89 のビルドの行があり、continue-on-error・|| true・--skip が無く、::error の行が 3 つ以上ある"
exit 0
