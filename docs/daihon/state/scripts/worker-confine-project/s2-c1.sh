#!/usr/bin/env bash
# daihon-check: worker-confine-project/s2-c1
# def-hash: sha256:cb884bbd3baf4b634f4b0ba890fd47bbb45200a2924d5713c59c7ef0861325dc
# 閉じ込められないとき（codex は「閉じていません」で動かす / refuse で起こさない / mode の書き間違いで起こさない）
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
# s1-c1 と同じ偽の claude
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

# 偽の codex
cat > "${T}/bin/codex" <<EOF
#!/bin/sh
if [ "\$1" = "--version" ]; then echo "0.0.0 (fake)"; exit 0; fi
R="\${RUN-}"
echo call >> "${T}/calls-codex-\${R}"
cat > /dev/null
exit 0
EOF
chmod +x "${T}/bin/codex"

prep() {
  r="$1"
  cp -R Daihon/examples/v2 "${T}/w-${r}"
  case "${r}" in
    A|B) printf '\n[confine]\nmode = "files+shell"\n' >> "${T}/w-${r}/.daihon.toml" ;;
    C) printf '\n[confine]\nmode = "files+shell"\nunconfined = "refuse"\n' >> "${T}/w-${r}/.daihon.toml" ;;
    D) printf '\n[confine]\nmode = "file+shell"\n' >> "${T}/w-${r}/.daihon.toml" ;;
  esac
  (cd "${T}/w-${r}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base)
}

prep A
(cd "${T}/w-A" && RUN=A kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker codex --json < /dev/null > "${T}/out-A.json" 2> "${T}/err-A.txt")
prep B
(cd "${T}/w-B" && RUN=B kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker codex < /dev/null > "${T}/out-B.txt" 2>&1)
prep C
(cd "${T}/w-C" && RUN=C kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker codex < /dev/null > "${T}/out-C.txt" 2>&1; echo "exit=$?" >> "${T}/out-C.txt")
prep D
(cd "${T}/w-D" && RUN=D kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker claude < /dev/null > "${T}/out-D.txt" 2>&1; echo "exit=$?" >> "${T}/out-D.txt")

fail=0
ng() { echo "NG: $*"; fail=1; }
snip() { head -c 300 "$1" 2>/dev/null | tr '\n' ' '; }

# (A)
[ -s "${T}/calls-codex-A" ] || ng "(A) 偽の codex が呼ばれていない（calls-codex-A が無い）。err: $(snip "${T}/err-A.txt")"
a_applied="$(jq -r '.confine.applied // empty' "${T}/out-A.json" 2>/dev/null)"
[ "${a_applied}" = "off" ] || ng "(A) out-A.json の .confine.applied が off でない（${a_applied}）"
jq -e '[.confine.not_confined // [] | if type == "array" then .[] else empty end | strings | select(contains("codex"))] | length >= 1' "${T}/out-A.json" >/dev/null 2>&1 \
  || ng "(A) out-A.json の .confine.not_confined に codex を含む文が無い"

# (B)
[ -s "${T}/calls-codex-B" ] || ng "(B) 偽の codex が呼ばれていない（calls-codex-B が無い）。out: $(snip "${T}/out-B.txt")"
grep '閉じていません' "${T}/out-B.txt" 2>/dev/null | grep -q 'codex' \
  || ng "(B) out-B.txt に「閉じていません」と codex を含む行が無い"

# (C)
[ -e "${T}/calls-codex-C" ] && ng "(C) unconfined = refuse なのに偽の codex が呼ばれた"
grep -q '閉じていません' "${T}/out-C.txt" 2>/dev/null || ng "(C) out-C.txt に「閉じていません」が無い"
grep -q 'unconfined' "${T}/out-C.txt" 2>/dev/null || ng "(C) out-C.txt に unconfined が無い"
c_last="$(tail -n 1 "${T}/out-C.txt" 2>/dev/null)"
[ "${c_last}" = "exit=0" ] && ng "(C) 終了コードが 0（起こさずに 0 でない終了コードで終わっていない）"

# (D)
[ -e "${T}/calls-D" ] && ng "(D) mode = file+shell なのに偽の claude が呼ばれた"
grep -q 'file+shell' "${T}/out-D.txt" 2>/dev/null || ng "(D) out-D.txt に file+shell が無い"
grep -q 'mode' "${T}/out-D.txt" 2>/dev/null || ng "(D) out-D.txt に mode が無い"
d_last="$(tail -n 1 "${T}/out-D.txt" 2>/dev/null)"
[ "${d_last}" = "exit=0" ] && ng "(D) 終了コードが 0（読めない mode で 0 でない終了コードで終わっていない）"

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: codex は閉じていませんと出して動き、refuse と mode の書き間違いでは起こさずに 0 でない終了コードで終わる"
exit 0
