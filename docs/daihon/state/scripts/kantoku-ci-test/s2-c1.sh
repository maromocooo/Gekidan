#!/usr/bin/env bash
# daihon-check: kantoku-ci-test/s2-c1
# def-hash: sha256:fb7765c7d2fd5cf129017ae2946505d808dd38ae0d11e87856d8c0cf1bdb6094
# Read the `cargo test` commands of Kantoku/.github/workflows/ci.yml as written,
# run each of them inside Kantoku/, keep the output in a temp file, and check:
# every exit code is 0, >= 3 `test result: ok` lines, no `FAILED` line, no `test result: FAILED` line.
set -u

ci="Kantoku/.github/workflows/ci.yml"
if [ ! -f "${ci}" ]; then
  echo "NG: ${ci} が無い"
  exit 1
fi
if ! command -v cargo >/dev/null 2>&1; then
  if [ -x "${HOME}/.cargo/bin/cargo" ]; then
    PATH="${HOME}/.cargo/bin:${PATH}"
  else
    echo "cargo が見つからないので、この環境では実行できない"
    exit 77
  fi
fi

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

# Commands that start with `cargo test`: at the start of a line (after `- `, `run:`),
# or right after `if !` / `&&` / `;`. Comment lines and `name:` lines are skipped.
# The command ends before a pipe, `;`, `&&`, `||` or `2>&1`.
awk '
  {
    line = $0
    sub(/^[ \t]*/, "", line)
    if (line ~ /^#/) next
    if (line ~ /^-?[ \t]*name:/) next
    sub(/^-[ \t]*/, "", line)
    sub(/^run:[ \t]*\|?[ \t]*/, "", line)
    sub(/^if[ \t]+![ \t]+/, "", line)
    while (1) {
      if (line ~ /^cargo[ \t]+test([ \t]|$)/) {
        cmd = line
        sub(/[ \t]*(2>&1|\||;|&&).*$/, "", cmd)
        print cmd
        break
      }
      p = match(line, /(&&|;)[ \t]*/)
      if (p == 0) break
      line = substr(line, RSTART + RLENGTH)
      sub(/^if[ \t]+![ \t]+/, "", line)
    }
  }
' "${ci}" > "${d}/commands.txt"

if [ ! -s "${d}/commands.txt" ]; then
  echo "NG: ${ci} に cargo test で始まるコマンドが無い"
  exit 1
fi

out="${d}/test-output.log"
: > "${out}"
fail=0
n=0
while IFS= read -r cmd; do
  [ -n "${cmd}" ] || continue
  n=$((n + 1))
  echo "\$ ${cmd}"
  (cd Kantoku && CARGO_TERM_COLOR=never bash -c "${cmd}") >> "${out}" 2>&1
  code=$?
  echo "終了コード: ${code}"
  if [ "${code}" -ne 0 ]; then
    echo "NG: 「${cmd}」の終了コードが ${code}"
    fail=1
  fi
done < "${d}/commands.txt"

ok_lines="$(grep -c 'test result: ok' "${out}" || true)"
echo "コマンド ${n} 個、test result: ok の行 ${ok_lines} 行"

if [ "${ok_lines}" -lt 3 ]; then
  echo "NG: test result: ok の行が ${ok_lines} 行しかない（3 行以上が要る）"
  fail=1
fi
if grep -q 'test result: FAILED' "${out}"; then
  echo "NG: 出力に test result: FAILED の行がある"
  grep 'test result: FAILED' "${out}" | head -n 5
  fail=1
fi
if grep -q 'FAILED' "${out}"; then
  echo "NG: 出力に FAILED の行がある"
  grep 'FAILED' "${out}" | head -n 5
  fail=1
fi

if [ "${fail}" -ne 0 ]; then
  tail -n 30 "${out}"
  exit 1
fi
exit 0
