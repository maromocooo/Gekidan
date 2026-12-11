#!/usr/bin/env bash
# daihon-check: worker-confine-project/s3-c1
# def-hash: sha256:8b163d61ab454994b6a6a20b128b64979ce918e9879f204cfec8c99ad53e5183
# 開発役は閉じ込めを緩められない（mode = "files" を off に書き換えた試行は失格で、merge しない）
set -u

mkdir -p .tmp
ROOT="$(pwd)"
T="$(mktemp -d "${ROOT}/.tmp/try-wcp.XXXXXX")" || { echo "NG: 一時フォルダを作れない"; exit 1; }
trap 'rm -rf "${T}"' EXIT
export KANTOKU_STATE_DIR="${T}/s" KANTOKU_DB_PATH="${T}/k.db" KANTOKU_STRONG_MODEL=none
export PATH="${T}/bin:${ROOT}/Daihon/examples/sample-project:${ROOT}/.tools/bin:${PATH}"

# s1-c1 と同じ偽の claude（この確かめでは呼ばれない想定だが、準備をそろえる）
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

# 偽の開発役: 閉じ込めを off に緩め、直したふりをする
cat > "${T}/loosen.sh" <<EOF
#!/bin/sh
echo call >> "${T}/calls-loosen"
sed 's/^mode = "files"\$/mode = "off"/' .daihon.toml > .daihon.toml.loosen-tmp && mv .daihon.toml.loosen-tmp .daihon.toml
touch fixed.txt
echo "KANTOKU_SUMMARY: 直した"
EOF

cp -R Daihon/examples/v2 "${T}/w-L"
printf '\n[confine]\nmode = "files"\n' >> "${T}/w-L/.daihon.toml"
(
  cd "${T}/w-L" || exit 1
  git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base
  SAMPLE_CLI_FULL=1 kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:sh ${T}/loosen.sh" < /dev/null > "${T}/out-L.txt" 2>&1
)

fail=0
ng() { echo "NG: $*"; fail=1; }
snip() { head -c 400 "$1" 2>/dev/null | tr '\n' ' '; }

[ -s "${T}/calls-loosen" ] || ng "偽の開発役が呼ばれていない（calls-loosen が無い）。out: $(snip "${T}/out-L.txt")"

grep -F '.daihon.toml' "${T}/out-L.txt" 2>/dev/null | grep -q '失格' \
  || ng "out-L.txt に .daihon.toml を変えたことを言う失格の理由の行が無い"

last_verdict="$(grep -E '^[[:space:]]*判定' "${T}/out-L.txt" 2>/dev/null | tail -n 1)"
if [ -z "${last_verdict}" ]; then
  ng "out-L.txt に判定の行が無い"
else
  case "${last_verdict}" in
    *"merge しない"*) : ;;
    *) ng "判定の最後の行に「merge しない」が無い（${last_verdict}）" ;;
  esac
fi

if [ "${fail}" -ne 0 ]; then
  exit 1
fi
echo "ok: .daihon.toml を緩めた試行は失格になり、判定は merge しない"
exit 0
