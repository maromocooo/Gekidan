#!/usr/bin/env bash
# daihon-check: rust-version-true/s3-c1
# def-hash: sha256:2b91e03801442aa9aa214526ed761a8fe95818e259d84544ef009fff4f359755
# CI の定義 3 つに、1.89 を入れてビルドする仕事と、今までの仕事が残っているかを読む。
set -u

ng=0
fail() { echo "NG: $*"; ng=1; }

# has_line FILE A [B]: FILE に A（と B）を両方含む行があるか（固定文字列）
has_line() {
  local f="$1" a="$2" b="${3:-}"
  if [ -n "${b}" ]; then
    grep -F -- "${a}" "${f}" | grep -F -q -- "${b}"
  else
    grep -F -q -- "${a}" "${f}"
  fi
}

for repo in Daihon Sakka Kantoku; do
  f="${repo}/.github/workflows/ci.yml"
  if [ ! -f "${f}" ]; then
    fail "${f} が無い"
    continue
  fi
  has_line "${f}" "rustup toolchain install" "1.89" \
    || fail "${f} に rustup toolchain install と 1.89 の両方を含む行が無い"
  has_line "${f}" "cargo +1.89 build" \
    || fail "${f} に cargo +1.89 build を含む行が無い"
  has_line "${f}" "rustup toolchain install stable" \
    || fail "${f} に rustup toolchain install stable を含む行が無い"
  case "${repo}" in
    Daihon|Sakka)
      has_line "${f}" "cargo test" \
        || fail "${f} に cargo test を含む行が無い"
      ;;
    Kantoku)
      has_line "${f}" "cargo build -p kantoku-cli --release" \
        || fail "${f} に cargo build -p kantoku-cli --release を含む行が無い"
      # cargo +1.89 build を含む行はどれも -p kantoku-cli を含み、--workspace を含まない
      while IFS= read -r line; do
        case " ${line} " in
          *"-p kantoku-cli "*|*"-p kantoku-cli)"*) : ;;
          *) fail "${f} の cargo +1.89 build の行に -p kantoku-cli が無い: ${line}" ;;
        esac
        case "${line}" in
          *--workspace*) fail "${f} の cargo +1.89 build の行に --workspace がある: ${line}" ;;
        esac
      done < <(grep -F -- "cargo +1.89 build" "${f}")
      ;;
  esac
done

if [ "${ng}" -ne 0 ]; then
  exit 1
fi
echo "OK: 3 つの CI の定義に 1.89 のビルドと今までの仕事がある"
exit 0
