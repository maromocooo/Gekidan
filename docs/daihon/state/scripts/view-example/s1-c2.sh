#!/usr/bin/env bash
# daihon-check: view-example/s1-c2
# def-hash: sha256:6942d26f818a8416c4d9495d5890db4ea38d5dde133f579a6cbd3095589dbdb2
# 見本の写しが無いまま scripts/view-example.sh を打つと、watch-example.sh を先に打つよう言って 0 でない終了コードで終わり、HTML を作らないことを確かめる。
set -u

ROOT="$(pwd)"
for t in daihon kantoku sakka; do
  if ! command -v "${t}" >/dev/null 2>&1; then
    echo "SKIP: ${t} が PATH に無い" >&2
    exit 77
  fi
done
if [ ! -d "${ROOT}/scripts" ] || [ ! -d "${ROOT}/Daihon/examples/v2" ] || [ ! -d "${ROOT}/Daihon/examples/sample-project" ]; then
  echo "FAIL: scripts/ か見本が無い" >&2
  exit 1
fi

mkdir -p "${ROOT}/.tmp"
W="$(mktemp -d "${ROOT}/.tmp/try-viewex.XXXXXX")"
B="$(mktemp -d "${ROOT}/.tmp/try-viewex-target.XXXXXX")"
trap 'rm -rf "${W}" "${B}"' EXIT

mkdir -p "${W}/Daihon/examples" && cp -R scripts "${W}/" && cp -R Daihon/examples/v2 Daihon/examples/sample-project "${W}/Daihon/examples/" || { echo "FAIL: 写しに失敗" >&2; exit 1; }
mkdir -p "${B}/release"
for t in daihon kantoku sakka; do
  ln -s "$(command -v "${t}")" "${B}/release/${t}"
done

CARGO_TARGET_DIR="${B}" "${W}/scripts/view-example.sh" > "${W}/view-out.txt" 2>&1
code=$?
echo "exit=${code}"
found="$(find "${W}" -name '*.html')"

fail=0
if [ "${code}" -eq 0 ]; then
  echo "FAIL: 終了コードが 0" >&2
  fail=1
fi
if ! grep -q 'scripts/watch-example.sh' "${W}/view-out.txt"; then
  echo "FAIL: view-out.txt に scripts/watch-example.sh を含む行が無い" >&2
  echo "--- view-out.txt ---" >&2
  head -n 20 "${W}/view-out.txt" | sed "s#${ROOT}#<root>#g" >&2
  fail=1
fi
if [ -n "${found}" ]; then
  echo "FAIL: HTML のファイルがある:" >&2
  printf '%s\n' "${found}" | sed "s#${ROOT}#<root>#g" >&2
  fail=1
fi
if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "OK"
exit 0
