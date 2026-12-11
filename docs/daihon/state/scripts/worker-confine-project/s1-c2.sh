#!/usr/bin/env bash
# daihon-check: worker-confine-project/s1-c2
# def-hash: sha256:55168404720e368c5d6b8aeafb988a35d8e3eb564b5d0536603ea8e400a0636a
# 先行調査のモデル（組み込みの claude）の起動にも、mode = "files" の閉じ込めが付く
set -u

if ! command -v jq >/dev/null 2>&1; then
  echo "skip: jq が無い" >&2
  exit 77
fi

mkdir -p .tmp
ROOT="$(pwd)"
T="$(mktemp -d "${ROOT}/.tmp/try-wcp.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${T}"' EXIT
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

mkdir -p "${T}/bin"
cat > "${T}/bin/claude" <<EOF
#!/bin/sh
if [ "\$1" = "--version" ]; then echo "0.0.0 (fake)"; exit 0; fi
R="\${RUN-}"
echo call >> "${T}/calls-\${R}"
prev=""
for a in "\$@"; do
  printf '%s\n' "\$a" >> "${T}/args-\${R}"
  if [ "\$prev" = "--settings" ] && [ -f "\$a" ]; then cp "\$a" "${T}/settings-\${R}.json"; fi
  prev="\$a"
done
printf '%s\n' "\${CLAUDE_CODE_ADDITIONAL_DIRECTORIES_CLAUDE_MD-}" > "${T}/env-\${R}"
cat > /dev/null
exit 0
EOF
chmod +x "${T}/bin/claude"

cp -R Daihon/examples/v2 "${T}/sp" || { echo "NG: Daihon/examples/v2 を写せない"; exit 1; }
printf '\n[confine]\nmode = "files"\n' >> "${T}/sp/.daihon.toml"
(
  cd "${T}/sp" || exit 1
  git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base
  RUN=S KANTOKU_STRONG_MODEL=claude kantoku spike run global-hotkey --force --json > "${T}/out-S.json" 2> "${T}/err-S.txt"
)

fail=0
ng() { echo "NG: $*"; fail=1; }

# 引数の並びで、$2 のすぐあとに $3 があるか
has_pair() {
  [ -f "$1" ] || return 1
  awk -v k="$2" -v v="$3" 'p == k && $0 == v { f = 1 } { p = $0 } END { exit f ? 0 : 1 }' "$1"
}
has_arg() {
  [ -f "$1" ] || return 1
  grep -qxF -- "$2" "$1"
}

if [ ! -s "${T}/calls-S" ]; then
  ng "偽の claude が呼ばれていない（calls-S が無い）。err: $(head -c 300 "${T}/err-S.txt" 2>/dev/null | tr '\n' ' ')"
fi
has_arg "${T}/args-S" --restricted || ng "先行調査の claude の引数に --restricted が無い"
has_pair "${T}/args-S" --tools "Bash,Read,Edit,Write,Grep,Glob" || ng "先行調査の claude の引数で --tools のすぐあとに Bash,Read,Edit,Write,Grep,Glob が無い"
applied="$(jq -r '.confine.applied // empty' "${T}/out-S.json" 2>/dev/null)"
[ "${applied}" = "files" ] || ng "out-S.json の .confine.applied が files でない（${applied}）。err: $(head -c 200 "${T}/err-S.txt" 2>/dev/null | tr '\n' ' ')"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: 先行調査の claude の起動に --restricted と --tools が付き、confine.applied が files"
exit 0
