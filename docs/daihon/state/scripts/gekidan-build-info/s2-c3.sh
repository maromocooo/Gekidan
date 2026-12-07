#!/usr/bin/env bash
# daihon-check: gekidan-build-info/s2-c3
# def-hash: sha256:5a4a519fc59e5f6cd300a1720bceed161b780458ef5868a08861c4835c75d5b3
# s2-c1 と同じ準備（見本 v2 の写し + tools/daihon-src + gekidan/lib.rs、偽の daihon・sakka は source がルートの外）に、
# commit の前に準備 H（session-handoff/s1-c1 を除く）をする。偽の gekidan も source を $D/outside（ルートの外）にし、source_check は different。
# kantoku fix を --json 付きで回し、終了コード 0・JSON の tools=[]・rechecked=true を確かめる。
set -u

export PATH="${HOME}/Gekidan/.tools/bin:${HOME}/.cargo/bin:${PATH}"

root="$(pwd)"
src="${root}/Daihon/examples/v2"
sample="${root}/Daihon/examples/sample-project"
if ! command -v kantoku >/dev/null 2>&1; then echo "kantoku が見つからない"; exit 77; fi
if ! command -v git >/dev/null 2>&1; then echo "git が見つからない"; exit 77; fi
if ! command -v jq >/dev/null 2>&1; then echo "jq が見つからない"; exit 77; fi
if [ ! -d "${src}" ]; then echo "Daihon/examples/v2 が見つからない"; exit 77; fi
if [ ! -x "${sample}/sample-cli" ]; then echo "Daihon/examples/sample-project/sample-cli が見つからない"; exit 77; fi

fail=0
ng() { echo "NG: $1"; fail=1; }

d="$(mktemp -d)"
trap 'rm -rf "${d}"' EXIT

w="${d}/w"
prepare() {
  cp -R "${src}" "${w}" || return 1
  mkdir -p "${w}/tools/daihon-src" "${w}/gekidan" || return 1
  echo x > "${w}/tools/daihon-src/lib.rs" || return 1
  echo x > "${w}/gekidan/lib.rs" || return 1
  # 準備 H（fix-verdict-all-auto の s2-c1）: 写しの session-handoff から s1-c1 を、定義・記録・再実行用スクリプトの 3 つとも除く
  local h="${d}/h"
  mkdir -p "${h}" || return 1
  ( cd "${w}" \
    && awk '/^- \[auto\] s1-c1:/{skip=1;next} skip&&/^  - /{next} {skip=0;print}' daihon/scenarios/session-handoff.md > "${h}/sh.md" \
    && cp "${h}/sh.md" daihon/scenarios/session-handoff.md \
    && jq 'del(.checks["s1-c1"])' daihon/state/scenarios/session-handoff.json > "${h}/sh.json" \
    && cp "${h}/sh.json" daihon/state/scenarios/session-handoff.json \
    && rm -f daihon/state/scripts/session-handoff/s1-c1.sh ) || return 1
  ( cd "${w}" && git init -q && git add -A && git -c user.name=t -c user.email=t@example.invalid commit -qm base ) || return 1
  local a64 b64 name
  a64="$(printf 'a%.0s' $(seq 1 64))"
  b64="$(printf 'b%.0s' $(seq 1 64))"
  mkdir -p "${d}/bin" || return 1
  for name in daihon sakka gekidan; do
    cat > "${d}/bin/${name}" <<EOF
#!/bin/sh
if [ "\$#" -eq 2 ] && [ "\$1" = "build-info" ] && [ "\$2" = "--json" ]; then
  printf '%s\n' '{"name":"${name}","version":"0.1.0","commit":"abcdef0123456789abcdef0123456789abcdef01","source":"${d}/outside","source_hash":"sha256:${a64}","source_hash_now":"sha256:${b64}","source_check":"different"}'
  exit 0
fi
exit 2
EOF
    chmod +x "${d}/bin/${name}" || return 1
  done
}

prepare || { echo "NG: 準備に失敗"; exit 1; }

( cd "${w}" && SAMPLE_CLI_FULL=1 PATH="${d}/bin:${sample}:${PATH}" kantoku fix --scenario session-handoff --yes --no-model --max-retries 1 --worker "cmd:touch fixed.txt" --json > "${d}/out.json" 2> "${d}/err.txt" )
code=$?
echo "kantoku fix --json の終了コード: ${code}"

# 1. 終了コード 0
[ "${code}" -eq 0 ] || ng "終了コードが 0 でない（${code}）"

# 2. JSON の tools が [] で、rechecked が true
if ! jq -e . "${d}/out.json" >/dev/null 2>&1; then
  ng "--json の出力が JSON として読めない"
else
  tools="$(jq -c '.tools' "${d}/out.json")"
  [ "${tools}" = "[]" ] || ng "JSON の tools が [] でない: ${tools}"
  rechecked="$(jq -c '.rechecked' "${d}/out.json")"
  [ "${rechecked}" = "true" ] || ng "JSON の rechecked が true でない: ${rechecked}"
fi

if [ "${fail}" -ne 0 ]; then
  echo "--- 標準出力（--json 付き）"
  sed -n '1,60p' "${d}/out.json"
  echo "--- 標準エラー"
  sed -n '1,10p' "${d}/err.txt"
  exit 1
fi
echo "ok: 終了コード ${code}、JSON は tools=${tools}・rechecked=${rechecked}"
exit 0
